-- PetEntryUI.lua - 宠物词条页（蓝图 PetEntryUI 的绑定脚本）
-- 基于既有 1920×1080 词条布局；四态交互：
--   ① 锁定档位高亮（0/1/2/3 条）  ② 行锁定/解锁
--   ③ 宠物格选中 + 中间换图       ④ 洗练确认弹窗
-- 只使用当前玩家的宠物和服务端报价，确认后提交锁定槽位和洗练方式。
---@class PetEntryUI_C:UUserWidget
--Edit Below--
local PetEntryUI = { bInitDoOnce = false }

local PetEntryConfig = require("Script.Common.Utils.PetEntryConfig")
local PetEntrySystem = require("Script.Common.Utils.PetEntrySystem")
local PetMasterConfig = require("Script.Common.PetMasterConfig")


local PetTargets = require("Script.Common.Utils.PetSkillTargetHelper")

local VIS_COLLAPSED = 1

local TEXTURE_DIR = "/pet_paradise/Asset/UI/Entry/Textures/"
-- 左侧宠物列表 = 滚动框（Scroll_Grid → Size_Grid → Canvas_Grid），下面是内容坐标系（相对 Canvas_Grid）
local CELL_COL_X = { 8, 150 }
local CELL_TOP = 6
local CELL_PITCH_Y = 138
local CELL_SIZE = 132
local CELL_MAX = 30
local RING_DX, RING_DY = -1.5, -1.5
local RING_SIZE_X, RING_SIZE_Y = 135, 127
local METER_TRACK_WIDTH = 394
local METER_TRACK_HEIGHT = 21
local CHIP_X = { 937.25, 1113.55, 1293.85, 1472.9 }
local CHIP_Y = 746
local ROW_VALUE_HEX = { "#8A400C", "#774524", "#774524", "#774524" }


-- ============================ 小工具 ============================

--- 控件取用：蓝图变量优先，退化到 GetWidgetFromName（兼容未勾变量的控件）
local function Widget(self, name)
    local w = self[name]
    if w ~= nil then
        return w
    end
    if self.GetWidgetFromName ~= nil then
        local ok, found = pcall(self.GetWidgetFromName, self, name)
        if ok then
            return found
        end
    end
    return nil
end

local function SetVisible(widget, visible)
    if widget == nil then
        return
    end
    pcall(function()
        widget:SetVisibility(visible and 0 or VIS_COLLAPSED)
    end)
end

--- 显示/隐藏（图片用 SelfHitTestInvisible，避免挡住上层按钮）
local function SetShown(widget, show, selfHitInvisible)
    if widget == nil then
        return
    end
    local vis = VIS_COLLAPSED
    if show then
        vis = selfHitInvisible and 3 or 0
    end
    pcall(function()
        widget:SetVisibility(vis)
    end)
end

local function SetText(widget, text)
    if widget == nil then
        return
    end
    pcall(function()
        widget:SetText(tostring(text or ""))
    end)
end

local function ParseHex(hex)
    local value = tostring(hex or ""):gsub("#", "")
    if #value ~= 6 then
        return 1, 1, 1
    end
    return tonumber(value:sub(1, 2), 16) / 255,
        tonumber(value:sub(3, 4), 16) / 255,
        tonumber(value:sub(5, 6), 16) / 255
end

local function ToLinear(channel)
    if channel <= 0.04045 then
        return channel / 12.92
    end
    return ((channel + 0.055) / 1.055) ^ 2.4
end

--- 文本改色（TextBlock 的 ColorAndOpacity 是 FSlateColor）
local function SetTextColor(widget, hex)
    if widget == nil then
        return
    end
    local r, g, b = ParseHex(hex)
    local color = {
        SpecifiedColor = { R = ToLinear(r), G = ToLinear(g), B = ToLinear(b), A = 1 },
        ColorUseRule = 0,
    }
    pcall(function()
        widget:SetColorAndOpacity(color)
    end)
end

local IconTextureCache = {}

local function LoadIconTexture(iconPath)
    if iconPath == nil or iconPath == "" then
        return nil
    end
    local cached = IconTextureCache[iconPath]
    if cached ~= nil then
        return cached or nil
    end
    local ok, texture = pcall(function()
        local fullPath = UGCGameSystem.GetUGCResourcesFullPath(iconPath)
        if fullPath == nil then
            return nil
        end
        return UGCObjectUtility.LoadObject(fullPath)
    end)
    if ok and texture ~= nil then
        IconTextureCache[iconPath] = texture
        return texture
    end
    -- 加载失败时允许下次刷新重试。
    return nil
end

--- 列表里第 index 只宠物的头像贴图（越界返回 nil）
local function CanvasSlot(widget)
    if widget == nil then
        return nil
    end
    local getter = WidgetLayoutLibrary and WidgetLayoutLibrary.SlotAsCanvasSlot
    if getter == nil and UGCWidgetUtility and type(UGCWidgetUtility.SlotAsCanvasSlot) == "function" then
        getter = function(target)
            return UGCWidgetUtility.SlotAsCanvasSlot(target)
        end
    end
    if getter == nil then
        return widget.Slot
    end
    local ok, slot = pcall(getter, widget)
    return (ok and slot) or widget.Slot
end

--- 进度条窗口宽度（裁剪窗口 = 灰槽宽度 × 比例）
local function SetMeterRatio(self, canvasName, ratio)
    local canvas = Widget(self, canvasName)
    if canvas == nil then
        return
    end
    local width = math.floor(METER_TRACK_WIDTH * math.max(0, math.min(1, ratio)) + 0.5)
    local slot = CanvasSlot(canvas)
    if slot == nil then
        return
    end
    local ok = pcall(function()
        slot:SetSize({ X = width, Y = METER_TRACK_HEIGHT })
    end)
    if not ok then
        pcall(function()
            slot:SetOffsets({ Left = 0, Top = 0, Right = width, Bottom = METER_TRACK_HEIGHT })
        end)
    end
end

--- 金币格式：≥1 亿按「N.N亿」，否则「N万」（与网页稿一致）
local function FormatCost(value)
    local numberValue = tonumber(value) or 0
    if numberValue>=1e8 then return string.format("%.2f亿",numberValue/1e8):gsub("%.00亿","亿") end
    if numberValue>=1e4 then return string.format("%.2f万",numberValue/1e4):gsub("%.00万","万") end
    return tostring(numberValue)
end

local function LockSoulCost(lockCount)
    local rule = PetEntryConfig.GetLockRule and PetEntryConfig.GetLockRule(lockCount) or nil
    if rule == nil then
        return 0
    end
    return tonumber(rule.SoulLockCost) or 0
end

--- 列表格在内容坐标系里的位置（2 列，行距 138）
local function CellPosition(index)
    local col = (index - 1) % 2
    local row = math.floor((index - 1) / 2)
    return CELL_COL_X[col + 1] or CELL_COL_X[1], CELL_TOP + row * CELL_PITCH_Y
end

-- UI 只关联本机控制器的有效 Actor，绝不用名册下标猜宠物。
local function SafeField(object, key)
    local ok, value = pcall(function() return object[key] end)
    if ok then return value end
end

local function NonEmpty(value)
    if type(value) == "string" and value ~= "" then return value end
end

local function ValidPet(pet)
    if not pet then return false end
    local ok, valid = pcall(function() return UGCObjectUtility.IsObjectValid(pet) end)
    return ok and valid == true
end

function PetEntryUI.OwnedList(wanted,all)
    local rows, byActor = {}, {}
    local ok, pc = pcall(function() return UGCGameSystem.GetLocalPlayerController() end)
    if not ok or not pc then return rows end
    local found, actors = pcall(PetTargets.GetPetActorList, pc)
    if not found or type(actors) ~= "table" then return rows end
    local slots = {}
    -- WarehouseData 是引擎结构体，只有 TexturePath、UI3D 等字段；路径来自宠物记录。
    local warehouse=pc.WarehouseData or {}
    for i=1,#warehouse do
        local entry=warehouse[i]
        local actor=entry and entry.PetActor
        if actor then slots[actor]={index=i,entry=entry} end
    end
    local records=pc.PetDataStrct or {}
    for i=1,#records do
        local record=records[i]
        local actor=record and record.PetActor
        if actor then
            slots[actor]=slots[actor] or {index=i}
            slots[actor].path=record.Path
            slots[actor].recordIndex=i
        end
    end
    for _, actor in ipairs(actors) do
        if ValidPet(actor) and not byActor[actor] then
            local slot = slots[actor] or {}
            local entry = slot.entry
            local id=slot.recordIndex or slot.index
            local meta=id and SafeField(SafeField(pc,"_ClientPetMetaBySlot"),id)
            local key=NonEmpty(SafeField(meta,"petKey")) or NonEmpty(SafeField(actor,"PetKey"))
            local path=NonEmpty(SafeField(actor,"PetPath")) or NonEmpty(slot.path)
            local cfg=PetMasterConfig.ResolvePetConfig(path,key,SafeField(entry,"UI3D")) or {}
            local name = NonEmpty(SafeField(actor, "Name")) or NonEmpty(SafeField(entry, "Name")) or cfg.DisplayName or "未命名宠物"
            local icon = NonEmpty(cfg.IconPath) or SafeField(entry,"TexturePath")
            local data = {actor=actor,name=name,icon=icon,slot=tonumber(slot.index) or math.huge,order=#rows+1}
            rows[#rows+1], byActor[actor] = data, data
        end
    end
    table.sort(rows, function(a,b)
        if a.slot == b.slot then return a.order < b.order end
        return a.slot < b.slot
    end)
    -- 旧树只有 30 格。若打开的是第 31+ 只，至少保证当前目标在可见区。
    if not all and #rows > CELL_MAX and byActor[wanted] then
        for i=CELL_MAX+1,#rows do
            if rows[i].actor == wanted then rows[CELL_MAX] = rows[i]; break end
        end
    end
    if all then return rows end
    while #rows > CELL_MAX do table.remove(rows) end
    return rows
end

local function FilledRow(data,row)
    local e=data and (data.Entries[row] or data.Entries[tostring(row)])
    return e and PetEntryConfig.GetEntry(e.Id) and PetEntryConfig.GetQualityByIndex(e.Quality)
end

local function LockCap(data)
    local open,filled=0,0
    for i=1,PetEntryConfig.SLOT_COUNT do
        if data.Count>=PetEntryConfig.GetSlotUnlockReborn(i) then
            open=open+1
            if FilledRow(data,i) then filled=filled+1 end
        end
    end
    return math.max(0,math.min(PetEntryConfig.MAX_LOCK_COUNT,open-1,filled))
end

local Supply=require("Script.Common.UI.PetSupplyPrompt")
local ShowNotice,OpenSupply,Request

function PetEntryUI:ReceiveEntryView(pet, ok, err, reborn, entries, pity)
    if self._PetPageLeaving or self.Pet~=pet then return end
    self.EntryPending=false
    self.EntrySnapshot=nil
    if ValidPet(pet) and ok==true and type(entries)=="table" and type(pity)=="table" and tonumber(reborn) then
        self.EntrySnapshot={Entries=entries,Pity=pity,Count=tonumber(reborn)}
        local pc=UGCGameSystem.GetLocalPlayerController()
        Supply.Observe(pc,PetEntryConfig.ITEMS.SoulLock,pity.SoulLock)
        Supply.Observe(pc,PetEntryConfig.ITEMS.MythStone,pity.MythStone)
        -- 报价变化时只保留仍已解锁且有词条的锁位。
        local snap=self.EntrySnapshot
        self.LockCount=math.min(self.LockCount,LockCap(snap))
        local order={}
        for _,row in ipairs(self.LockOrder) do
            if #order<self.LockCount and snap.Count>=PetEntryConfig.GetSlotUnlockReborn(row) and FilledRow(snap,row) then
                order[#order+1]=row
            else
                self.Locked[row]=nil
            end
        end
        self.LockOrder=order
        self.EntryStatus=nil
    else
        self.EntryStatus="点击重试"
    end
    self:Refresh()
    if err and err~="" then
        if self.EntrySnapshot and (err=="定魂锁不足" or err=="神话洗练石不足") and OpenSupply(self) then return end
        ShowNotice(self,err=="金币不足" and "金币不足，可通过打工获得" or err)
    end
end

local function CanRoll(self)
    return not self._PetPageLeaving and not self.EntryPending and self.EntrySnapshot~=nil
        and self.EntrySnapshot.Pity.Quote~=nil and ValidPet(self.Pet)
end

function PetEntryUI:BuildView()
    local item=self.RealPets[self.PetIndex]
    local v={Rows={},PetCount=self.PetCount}
    v.PetName=item and item.name or "暂无宠物"
    local data=item and item.actor==self.Pet and self.EntrySnapshot
    v.Unavailable=not data
    local turns=data and (data.Count or 8) or -1
    for i=1,PetEntryConfig.SLOT_COUNT do
        local need=PetEntryConfig.GetSlotUnlockReborn(i)
        local open=turns>=need
        local e=open and (data.Entries[i] or data.Entries[tostring(i)])
        local kind=e and PetEntryConfig.GetEntry(e.Id)
        local quality=kind and PetEntryConfig.GetQualityByIndex(e.Quality)
        local label=not data and (self.PetCount==0 and "—" or "待同步") or (open and "未洗练" or ("第 "..need.." 转解锁"))
        v.Rows[i]={Name=quality and kind.Name or label,Value=quality and PetEntryConfig.FormatValue(e.Id,e.Value) or "",
            Power=quality and quality.Power or 0,Unlocked=open,Hex=quality and quality.Index~=1 and quality.Hex or "#856546"}
    end
    if data then
        local pity=data.Pity
        v.NormalCurrent,v.NormalMax=tonumber(pity.NormalNoRed) or 0,PetEntryConfig.PITY.Normal.RedAt
        v.MythMax=PetEntryConfig.PITY.Myth.RedAt
        v.MythLeft=math.max(0,v.MythMax-(tonumber(pity.MythNoRed) or 0))
        v.SoulOwned=tonumber(pity.SoulLock) or 0
    end
    return v
end
function PetEntryUI:CostOf(lockCount)
    local snap=self.EntrySnapshot
    return snap and tonumber(snap.Pity["Cost"..lockCount]) or 0
end

function PetEntryUI:VisiblePetCount()
    local count = tonumber(self.PetCount) or 0
    if count < 0 then
        count = 0
    end
    if count > CELL_MAX then
        count = CELL_MAX
    end
    return count
end

--- 把指定格滚进可视区；引擎重载不匹配时退化成按行号算偏移
function PetEntryUI:ScrollToCell(index)
    local scroll = Widget(self, "Scroll_Grid")
    if scroll == nil then
        return
    end
    local cell = Widget(self, string.format("Btn_Cell%02d", index))
    if cell ~= nil then
        local ok = pcall(function()
            scroll:ScrollWidgetIntoView(cell, false)
        end)
        if ok then
            return
        end
    end
    local row = math.floor((index - 1) / 2)
    local offset = row * CELL_PITCH_Y - CELL_PITCH_Y
    pcall(function()
        scroll:SetScrollOffset(offset > 0 and offset or 0)
    end)
end

-- ============================ 渲染 ============================

function PetEntryUI.PaintIcon(w,item)
    if not w then return end
    local path=item and item.icon
    local tex=type(path)=="string" and LoadIconTexture(path) or (type(path)=="userdata" and path)
    local painted=tex and pcall(function() w:SetBrushFromTexture(tex,false) end)
    SetShown(w,painted==true,true)
    return painted==true
end

-- 未解锁时沿用原锁图；解锁后遮掉烘焙锁图，仅显示这一行的真实值。
local function Fourth(self,view)
    local open=view.Rows[4].Unlocked
    for _,k in ipairs({"Txt_Tilde","Txt_Reborn"}) do SetShown(Widget(self,k),not open,true) end
    for _,k in ipairs({"Img_Row4Bg","Txt_Slot4","Txt_Name4","Txt_Val4","Txt_Pow4"}) do SetShown(Widget(self,k),open,true) end
    SetText(Widget(self,"Txt_Tilde"),"未解锁")
    SetText(Widget(self,"Txt_Reborn"),view.Unavailable and (view.PetCount==0 and "—" or "待同步") or ("转生 "..PetEntryConfig.GetSlotUnlockReborn(4).." 次"))
    SetText(Widget(self,"Txt_Slot4"),"4")
    SetTextColor(Widget(self,"Txt_Slot4"),"#916641")
end

function PetEntryUI:Refresh()
    local view = self:BuildView()

    SetText(Widget(self, "Txt_PetName"), view.PetName)
    SetText(Widget(self, "Txt_PetCount"), view.PetCount or 0)
    Fourth(self,view)

    local total = 0
    for row = 1, PetEntryConfig.SLOT_COUNT do
        local data = view.Rows[row] or {}
        SetText(Widget(self, "Txt_Name" .. row), data.Name)
        SetText(Widget(self, "Txt_Val" .. row), data.Value)
        SetText(Widget(self, "Txt_Pow" .. row), data.Unlocked and (data.Power or 0) or "—")
        SetTextColor(Widget(self, "Txt_Name" .. row), data.Hex or "#856546")
        SetTextColor(Widget(self, "Txt_Val" .. row), ROW_VALUE_HEX[row])
        -- 行锁定黄卡：只认「已锁 + 档位内」的行
        SetVisible(Widget(self, "Img_RowLock" .. row), self.Locked[row] == true)
        total = total + (tonumber(data.Power) or 0)
    end
    SetText(Widget(self, "Txt_TotalPower"), view.Unavailable and "—" or view.Total or total)

    SetText(Widget(self, "Txt_NormalPity"), view.Unavailable and "—" or string.format("%d / %d", view.NormalCurrent, view.NormalMax))
    SetText(Widget(self, "Txt_MythPity"), view.Unavailable and "—" or string.format("%d 次", view.MythLeft))
    local normalRatio = 0
    if (view.NormalMax or 0) > 0 then
        normalRatio = (view.NormalCurrent or 0) / view.NormalMax
    end
    local mythRatio = 0
    if (view.MythMax or 0) > 0 then
        mythRatio = (view.MythLeft or 0) / view.MythMax
    end
    SetMeterRatio(self, "Canvas_MeterNormal", normalRatio)
    SetMeterRatio(self, "Canvas_MeterMyth", mythRatio)

    -- 档位：黄卡位置 + 文字颜色 + 洗练费用 / 定魂锁
    local chipSel = Widget(self, "Img_ChipSel")
    if self.LockCount >= 0 then
        SetVisible(chipSel, true)
        local index = self.LockCount + 1
        local chipSlot = CanvasSlot(chipSel)
        if chipSlot ~= nil then
            pcall(function()
                chipSlot:SetPosition({ X = CHIP_X[index] - 1.5, Y = CHIP_Y - 1.5 })
            end)
        end
    else
        SetVisible(chipSel, false)
    end
    for index = 1, 4 do
        local lockCount = index - 1
        local active = self.LockCount == lockCount
        SetTextColor(Widget(self, "Txt_ChipL" .. lockCount), active and "#D36007" or "#B5906A")
        SetTextColor(Widget(self, "Txt_ChipM" .. lockCount), active and "#D36007" or "#B5906A")
    end
    local effectiveLock = math.max(self.LockCount, 0)
    SetText(Widget(self, "Txt_Cost"), FormatCost(self:CostOf(effectiveLock)))
    SetText(Widget(self, "Txt_SoulCost"), string.format("×%d", tonumber(view.SoulOwned) or 0))

    local canRoll=CanRoll(self)
    SetText(Widget(self,"Txt_Polish"),self.EntryPending and "处理中" or canRoll and "洗练词条" or self.EntryStatus or "同步中")
    if not canRoll then
        SetText(Widget(self,"Txt_Cost"),"—")
        SetText(Widget(self,"Txt_SoulCost"),"—")
    end
    SetShown(Widget(self,"Btn_Polish"),not self.EntryPending and self.Pet~=nil,false)
    for i=0,3 do
        SetShown(Widget(self,"Btn_Chip"..i),canRoll,false)
        SetShown(Widget(self,"Btn_Row"..i),canRoll and view.Rows[i+1].Unlocked,false)
    end

    -- 宠物列表：只在可见数量变化时才动控件（首次必刷）
    local visibleCount = self:VisiblePetCount()
    local previousCount = self.ShownCellCount or -1
    if previousCount ~= visibleCount then
        for i = 1, CELL_MAX do
            local show = i <= visibleCount
            SetShown(Widget(self, string.format("Img_Cell%02d_Bg", i)), show, true)
            local image=Widget(self,string.format("Img_Cell%02d_Av",i))
            if show then PetEntryUI.PaintIcon(image,self.RealPets[i]) else SetShown(image,false,true) end
            SetShown(Widget(self, string.format("Btn_Cell%02d", i)), show, false)
        end
        self.ShownCellCount = visibleCount
    end

    local ring = Widget(self, "Img_SelRing")
    if self.PetSelected then
        local x, y = CellPosition(self.PetIndex)
        SetShown(ring, true, true)
        local ringSlot = CanvasSlot(ring)
        if ringSlot ~= nil then
            pcall(function()
                ringSlot:SetPosition({ X = x + RING_DX, Y = y + RING_DY })
                ringSlot:SetSize({ X = RING_SIZE_X, Y = RING_SIZE_Y })
            end)
        end
        if self.ScrollTarget ~= nil then
            self:ScrollToCell(self.ScrollTarget)
            self.ScrollTarget = nil
        end
    else
        SetShown(ring, false, true)
    end

    -- 中间展示图：用当前宠物的游戏头像
    local hero = Widget(self, "Img_Hero")
    PetEntryUI.PaintIcon(hero,self.RealPets[self.PetIndex])
end

-- ============================ 四态交互 ============================

function PetEntryUI:AnyLocked()
    for row = 1, PetEntryConfig.SLOT_COUNT do
        if self.Locked[row] then
            return true
        end
    end
    return false
end

--- ① 选档位：多余的行会被解掉（与网页稿一致：只保留前 N 条已锁）
function PetEntryUI:SelectLockCount(lockCount)
    if not CanRoll(self) or not PetEntryConfig.GetLockRule(lockCount) then return end
    if self.DialogOpen then return end
    local cap=LockCap(self.EntrySnapshot)
    if lockCount>cap then
        ShowNotice(self,"当前最多可锁定 "..cap.." 条词条")
        return
    end
    self.LockCount = lockCount
    while #self.LockOrder>lockCount do self.Locked[table.remove(self.LockOrder)]=nil end
    self:Refresh()
end

--- ② 行锁定开关
function PetEntryUI:ToggleRow(row)
    if not CanRoll(self) then return end
    if not self.DialogOpen and not FilledRow(self.EntrySnapshot,row) then
        ShowNotice(self,"空槽不可锁定");return
    end
    if self.DialogOpen then
        return
    end
    if self.LockCount < 0 then
        ugcprint("[PetEntryUI] 请先选择锁定档位")
        return
    end
    if self.Locked[row] then
        self.Locked[row] = nil
        for pos,key in ipairs(self.LockOrder) do if key==row then table.remove(self.LockOrder,pos);break end end
        self:Refresh()
        return
    end
    local count = 0
    for r = 1, PetEntryConfig.SLOT_COUNT do
        if self.Locked[r] then
            count = count + 1
        end
    end
    if count >= self.LockCount then
        ShowNotice(self,count==0 and "请先选择锁定条数" or "已达到所选锁定条数")
        return
    end
    self.Locked[row] = true
    self.LockOrder[#self.LockOrder+1]=row
    self:Refresh()
end

--- ③ 选宠物：换宠时清掉档位与锁定（与网页稿一致）
function PetEntryUI:SelectPet(index)
    if self.DialogOpen or self.EntryPending then return end
    local item=self.RealPets[index]
    if item then self:SetPet(item.actor) end
end

-- 弹窗期间借用第四行透明按钮作为方式切换热区，关闭后还原。
local function ModeButton(self,open)
    local button=Widget(self,"Btn_Row3")
    local slot=CanvasSlot(button)
    if not slot then return end
    slot:SetPosition(open and {X=650,Y=452} or {X=933,Y=531})
    slot:SetSize(open and {X=620,Y=108} or {X=900,Y=106})
    slot:SetZOrder(open and 15 or 6)
    SetShown(button,open or (CanRoll(self) and self.EntrySnapshot.Count>=PetEntryConfig.GetSlotUnlockReborn(4)),false)
end

-- 快购只补齐当前选择的缺口；两种都缺时一次只报价一件商品。
local function shortage(self)
    local pity=self.EntrySnapshot.Pity
    local locks=LockSoulCost(self.LockCount)
    if locks>0 and (tonumber(pity.SoulLock) or -1)<locks then
        return PetEntryConfig.ITEMS.SoulLock,"定魂锁",pity.SoulLock,locks
    end
    if self.UseMyth and (tonumber(pity.MythStone) or -1)<1 then
        return PetEntryConfig.ITEMS.MythStone,"神话洗练石",pity.MythStone,1
    end
end

local function DialogText(self)
    self.EntryOffer=nil
    local item,name,have,need=shortage(self)
    if item then
        local q=Supply.Quote(item,have,need)
        self.EntryOffer=q
        local tip=q.block or q.price
        local label=q.count and ("持有 "..q.have.."/"..q.need.."，补 "..q.count.." 个") or name
        local gold=tonumber(self.EntrySnapshot.Pity.Gold)
        local hint=gold and gold<self:CostOf(self.LockCount) and "金币也不足，打工可获得"
            or (self.UseMyth and "点此切回普通洗练" or "购买后需再次确认洗练")
        SetText(Widget(self,"Txt_DlgTitle"),name.."不足")
        SetText(Widget(self,"Txt_DlgCost"),label.." · "..tip.."\n"..hint)
        SetText(Widget(self,"Txt_DlgCancel"),"取消")
        SetText(Widget(self,"Txt_DlgConfirm"),q.block and "刷新" or "确认购买")
        return
    end
    local pity=self.EntrySnapshot.Pity
    local myth=self.UseMyth
    local fee=string.format("%.0f 金币",self:CostOf(self.LockCount))
    if self.LockCount>0 then fee=fee.." · 定魂锁 ×"..LockSoulCost(self.LockCount) end
    if myth then fee=fee.." · 神话石 ×1" end
    SetText(Widget(self,"Txt_DlgTitle"),myth and "神话洗练" or "普通洗练")
    SetText(Widget(self,"Txt_DlgCost"),fee.."\n点击切换方式 · 神话洗练石持有 "..tostring(pity.MythStone or 0))
    SetText(Widget(self,"Txt_DlgCancel"),"取消")
    SetText(Widget(self,"Txt_DlgConfirm"),"确认洗练")
end

local function HideDialog(self)
    if self.DialogOpen and not self.EntryNotice then ModeButton(self,false) end
    self.EntryOffer=nil
    self.EntryNotice=nil
    self.DialogOpen = false
    SetVisible(Widget(self, "Img_Mask"), false)
    SetVisible(Widget(self, "Img_Dialog"), false)
    SetVisible(Widget(self, "Img_BtnCancel"), false)
    SetVisible(Widget(self, "Img_BtnOk"), false)
    SetVisible(Widget(self, "Txt_DlgTitle"), false)
    SetVisible(Widget(self, "Txt_DlgCost"), false)
    SetVisible(Widget(self, "Txt_DlgCancel"), false)
    SetVisible(Widget(self, "Txt_DlgConfirm"), false)
    SetVisible(Widget(self, "Btn_DlgCancel"), false)
    SetVisible(Widget(self, "Btn_DlgConfirm"), false)
end

-- 结果提示与确认共用词条页底板。提示只有一个居中按钮，不能发起洗练。
local function ShowDialog(self,notice)
    self.DialogOpen=true
    for _,name in ipairs({"Img_Mask","Img_Dialog","Txt_DlgTitle","Txt_DlgCost"}) do
        SetVisible(Widget(self,name),true)
    end
    for _,name in ipairs({"Img_BtnCancel","Txt_DlgCancel","Btn_DlgCancel"}) do
        SetVisible(Widget(self,name),not notice)
    end
    for _,name in ipairs({"Img_BtnOk","Txt_DlgConfirm","Btn_DlgConfirm"}) do
        local w=Widget(self,name)
        local slot=CanvasSlot(w)
        if slot then slot:SetPosition({X=notice and 880 or 973,Y=598}) end
        SetVisible(w,true)
    end
end

ShowNotice=function(self,message)
    if self.DialogOpen or self._PetPageLeaving then return end
    local token={}
    self.EntryNotice=token
    SetText(Widget(self,"Txt_DlgTitle"),"词条")
    SetText(Widget(self,"Txt_DlgCost"),message)
    SetText(Widget(self,"Txt_DlgConfirm"),"知道了")
    ShowDialog(self,true)
    if message=="洗练成功" then
        UGCGameSystem.SetTimer(self,function()
            if self.EntryNotice==token then HideDialog(self) end
        end,1.2,false)
    end
end

OpenSupply=function(self)
    if self.DialogOpen or not CanRoll(self) or not shortage(self) then return false end
    DialogText(self)
    ModeButton(self,true)
    ShowDialog(self,false)
    return true
end

--- ④ 打开洗练确认弹窗
function PetEntryUI:OpenPolishDialog()
    if self.EntryPending or self.DialogOpen then return end
    if not CanRoll(self) then self:SetPet(self.Pet);return end
    if #self.LockOrder~=self.LockCount then
        ShowNotice(self,"请锁定 "..self.LockCount.." 条词条")
        return
    end
    if Supply.Busy(UGCGameSystem.GetLocalPlayerController()) then ShowNotice(self,"请等待本次购买结果");return end
    self.UseMyth=false
    DialogText(self)
    ModeButton(self,true)
    ShowDialog(self,false)
end

Request=function(self,choice)
    self.EntryPending=true
    self:Refresh()
    local pc=UGCGameSystem.GetLocalPlayerController()
    self.RequestIndex=(self.RequestIndex or 0)+1
    local index=self.RequestIndex
    local function failed()
        if self.RequestIndex~=index or not self.EntryPending or self._PetPageLeaving then return end
        PetEntrySystem.DetachEntryView(self)
        self.EntryPending=false
        self.EntrySnapshot=nil
        self.EntryStatus="刷新核对"
        self:Refresh()
        ShowNotice(self,choice and "未收到洗练结果，请刷新核对" or "词条同步失败，请点击重试")
    end
    if not PetEntrySystem.QueryEntryView(self,pc,self.Pet,choice) then failed()
    elseif self.EntryPending then UGCGameSystem.SetTimer(self,failed,10,false) end
end

function PetEntryUI:ConfirmPolish()
    if self.EntryNotice then HideDialog(self);return end
    if not self.DialogOpen or not CanRoll(self) then return end
    local pity=self.EntrySnapshot.Pity
    local q=self.EntryOffer
    if q then
        local pet=self.Pet
        local item,_,have,need=shortage(self)
        HideDialog(self)
        if q.block or item~=q.item or tonumber(have)~=q.have or need~=q.need then Request(self);return end
        local sent,why=Supply.Confirm(self,q,function(paid)
            if self._PetPageLeaving or self.Pet~=pet or self.EntryPending or self.DialogOpen then return end
            if paid==nil then ShowNotice(self,"订单状态未确认，请核对后再操作");return end
            if not paid then ShowNotice(self,"未完成购买");return end
            -- 只读刷新，保留已选锁位；晚到的背包变更再查一次，不提交洗练。
            Request(self)
            local seq=self.RequestIndex
            UGCGameSystem.SetTimer(self,function()
                if not self._PetPageLeaving and self.Pet==pet and self.RequestIndex==seq
                    and not self.EntryPending and not self.DialogOpen and self.EntrySnapshot
                    and shortage(self)==item then Request(self) end
            end,2,false)
        end)
        if not sent then ShowNotice(self,why) end
        return
    end
    if shortage(self) then DialogText(self);return end
    local mask=0
    for _,row in ipairs(self.LockOrder) do mask=mask+2^(row-1) end
    HideDialog(self)
    Request(self,{Quote=pity.Quote,Mask=mask,Myth=self.UseMyth==true})
end

-- ============================ 绑定 ============================

local function BindButton(self, name, handler)
    local button = Widget(self, name)
    if button == nil then
        ugcprint("[PetEntryUI] 缺按钮控件: " .. name)
        return
    end
    pcall(function()
        button.OnClicked:Add(handler, self)
    end)
end

-- 退出键与外部销毁可能在同一帧触发；只向原路由归还一次。
local function ReturnToPetMenu(widget)
    if widget._PetPageNotified then return end
    widget._PetPageNotified=true
    local ok=pcall(function() require("Script.Common.UI.PetMenuRouter").Returned(widget) end)
    if not ok then ugcprint("[PetMenu] 返回路由不可用") end
end

-- 主菜单在加入视口前指定页面。无宠物的词条页也不能回退成模拟洗练。
function PetEntryUI.SetMenuMode(widget,mode,pet)
    if not widget or (mode~="entry" and mode~="polish") or widget._PetPageLeaving then return false end
    if widget._PetEntryMode and widget._PetEntryMode~=mode then return false end
    widget._PetEntryMode=mode
    widget._PetEntryTarget=pet
    if widget.bInitDoOnce then
        PetEntryUI.SetPet(widget,widget._PetEntryTarget)
        widget._PetEntryTarget=nil
    end
    return true
end

function PetEntryUI:Construct()
    self:LuaInit()
end

function PetEntryUI:LuaInit()
    if self.bInitDoOnce then
        return
    end
    self.bInitDoOnce = true

    self.RealPets={}
    self.PetIndex=0
    self.LockCount=0
    self.Locked={}; self.LockOrder={}
    self.DialogOpen=false
    self.PetCount=0
    local function place(name,x,y,w,h)
        local slot=CanvasSlot(Widget(self,name))
        if slot then slot:SetPosition({X=x,Y=y});slot:SetSize({X=w,Y=h}) end
    end
    place("Txt_PetName",474,70,280,42)
    place("Img_Hero",469,339,280,280)
    place("Txt_DlgCost",650,454,620,106)
    place("Txt_Tilde",1046,554,260,52)
    place("Txt_Pow4",1695,554,132,48)
    for i=1,3 do place("Txt_Pow"..i,1695,206+(i-1)*116,132,48) end
    HideDialog(self)

    for i = 1, CELL_MAX do
        local index = i
        BindButton(self, string.format("Btn_Cell%02d", i), function(widget)
            widget:SelectPet(index)
        end)
    end
    for row = 1, PetEntryConfig.SLOT_COUNT do
        local rowIndex = row
        BindButton(self, "Btn_Row" .. (rowIndex - 1), function(widget)
            if rowIndex==4 and widget.DialogOpen and not widget.EntryNotice then
                widget.UseMyth=not widget.UseMyth
                DialogText(widget)
            else
                widget:ToggleRow(rowIndex)
            end
        end)
    end
    for index = 1, 4 do
        local lockCount = index - 1
        BindButton(self, "Btn_Chip" .. lockCount, function(widget)
            widget:SelectLockCount(lockCount)
        end)
    end
    BindButton(self, "Btn_Polish", function(widget)
        widget:OpenPolishDialog()
    end)
    BindButton(self, "Btn_Close", function(widget)
        if widget.DialogOpen then
            return
        end
        PetEntryUI.Close(widget)
    end)
    BindButton(self, "Btn_DlgCancel", function(widget)
        HideDialog(widget)
    end)
    BindButton(self, "Btn_DlgConfirm", function(widget)
        widget:ConfirmPolish()
    end)

    self:SetPet(self._PetEntryTarget)
    self._PetEntryTarget=nil
end

function PetEntryUI:SetPet(pet)
    if self.EntryPending or self.DialogOpen then return end
    PetEntrySystem.DetachEntryView(self)
    self.EntrySnapshot=nil
    self.EntryStatus=nil
    self.RealPets=PetEntryUI.OwnedList(pet)
    if not ValidPet(pet) and self.RealPets[1] then pet=self.RealPets[1].actor end
    if #self.RealPets==0 then self.EntryStatus="无宠物" end
    self.Pet=nil
    self.ShownCellCount=-1
    self.PetCount=#self.RealPets
    self.PetIndex=0
    self.PetSelected=false
    self.ScrollTarget=nil
    for i,item in ipairs(self.RealPets) do
        if item.actor==pet then
            self.Pet=pet;self.PetIndex=i;self.PetSelected=true;self.ScrollTarget=i
            break
        end
    end
    self.LockCount = 0
    self.Locked = {}; self.LockOrder = {}
    if self.DialogOpen then
        HideDialog(self)
    end
    if self.Pet then Request(self) else self:Refresh() end
end

function PetEntryUI:Destruct()
    Supply.Close(self)
    self.EntryOffer=nil
    self.EntryNotice=nil
    PetEntrySystem.DetachEntryView(self)
    self.EntryPending=false
    self.EntrySnapshot=nil
    if self._PetEntryMode then
        self._PetPageLeaving=true
        ReturnToPetMenu(self)
    end
end

function PetEntryUI.Show(pet)
    local resourcePath = "Asset/UI/Entry/PetEntryUI.PetEntryUI_C"
    local fullPath = UGCGameSystem.GetUGCResourcesFullPath(resourcePath)
    local class = UGCObjectUtility.LoadClass(fullPath)
    if class == nil then
        ugcprint("[PetEntryUI] 无法加载蓝图类: " .. tostring(fullPath))
        return nil
    end
    local widget = UGCWidgetManagerSystem.CreateWidget(class)
    if widget == nil then
        ugcprint("[PetEntryUI] 创建 UI 实例失败")
        return nil
    end
    widget._PetEntryTarget=pet
    widget:AddToViewport()
    return widget
end

--- 关闭入口
function PetEntryUI.Close(widget)
    if widget == nil then
        return
    end
    if widget._PetPageLeaving then return end
    PetEntrySystem.DetachEntryView(widget)
    if widget._PetEntryMode then
        widget._PetPageLeaving=true
        local ok,result=pcall(function() return widget:RemoveFromParent() end)
        if not ok or result==false then widget._PetPageLeaving=false;return end
        ReturnToPetMenu(widget)
        return
    end
    pcall(function()
        UGCWidgetManagerSystem:HideWidget(widget)
        UGCWidgetManagerSystem:DestroyWidget(widget)
    end)
end

return PetEntryUI
