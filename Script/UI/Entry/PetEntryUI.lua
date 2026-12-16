-- PetEntryUI.lua - 宠物词条页（蓝图 PetEntryUI 的绑定脚本）
-- 基于既有 1920×1080 词条布局；四态交互：
--   ① 锁定档位高亮（0/1/2/3 条）  ② 行锁定/解锁
--   ③ 宠物格选中 + 中间换图       ④ 洗练确认弹窗
-- 数据：有宠物 Actor 时走 PetEntrySystem（真数据）；没有时用预览数据，便于单看界面。
-- 有 Actor 时先展示权威快照；点「进入测试」只在本页副本上试洗，不发送扣费或写档请求。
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
local PREVIEW_BASE_COST = PetEntryConfig.GetBasePolishCost(8)

-- 宠物名册直接取工程配置（当前 30 只），顺序即左侧列表顺序
local ROSTER = (PetMasterConfig and PetMasterConfig.Pets) or {}
local ROW_VALUE_HEX = { "#8A400C", "#774524", "#774524", "#774524" }
local CHIP_MULTIPLIER_FALLBACK = { 1, 4, 16, 64 }

local TextureCache = {}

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

local function LoadTexture(name)
    if TextureCache[name] ~= nil then
        return TextureCache[name]
    end
    local ok, texture = pcall(function()
        return UGCObjectUtility.LoadObject(TEXTURE_DIR .. name .. "." .. name)
    end)
    if ok and texture ~= nil then
        TextureCache[name] = texture
        return texture
    end
    return nil
end

local function SetImageTexture(widget, textureName)
    if widget == nil then
        return
    end
    local texture = LoadTexture(textureName)
    if texture == nil then
        return
    end
    pcall(function()
        widget:SetBrushFromTexture(texture, false)
    end)
end

--- 游戏内宠物头像：IconPath 走 GetUGCResourcesFullPath 解析（两种前缀都能用）
--- 缓存 false 表示已查过且失败，避免每次刷新重复加载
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
    IconTextureCache[iconPath] = false
    return nil
end

--- 列表里第 index 只宠物的头像贴图（越界返回 nil）
local function RosterIcon(index)
    local cfg = ROSTER[index]
    if cfg == nil then
        return nil
    end
    return LoadIconTexture(cfg.IconPath)
end

--- 取 CanvasPanelSlot：两种库名都试一遍，避免宿主版本差异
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
        return nil
    end
    local ok, slot = pcall(getter, widget)
    if ok then
        return slot
    end
    return nil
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
    if numberValue >= 1e8 then
        return string.format("%.1f亿", numberValue / 1e8)
    end
    return string.format("%d万", math.floor(numberValue / 1e4 + 0.5))
end

local function LockMultiplier(lockCount)
    local rule = PetEntryConfig.GetLockRule and PetEntryConfig.GetLockRule(lockCount) or nil
    if rule == nil then
        return CHIP_MULTIPLIER_FALLBACK[lockCount + 1] or 1
    end
    return tonumber(rule.GoldMultiplier) or 1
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

-- ============================ 预览数据 ============================

-- 非 Actor 模式：按 8 转示范四格；始终使用独立、有限的模拟材料。
local function BuildPreview()
    local pets={}
    for index,cfg in ipairs(ROSTER) do
        local entries={}
        for i=1,4 do
            local id=PetEntryConfig.ENTRY_ORDER[(index+i-2)%#PetEntryConfig.ENTRY_ORDER+1]
            local q=({5,3,4,2})[i]
            entries[i]={Id=id,Quality=q,Value=PetEntryConfig.RollTierValue(PetEntryConfig.GetEntry(id),q,function() return .5 end)}
        end
        pets[index]={Name=cfg.DisplayName, Entries=entries, Pity={NormalNoRed=20,NormalNoOrange=0,NormalNoPurple=0,MythNoRed=0}}
    end
    return pets
end

-- ============================ 视图装配 ============================

--- 组装统一的渲染视图（真数据 / 预览两条路）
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

local function OwnedList(wanted)
    local rows, byActor = {}, {}
    local ok, pc = pcall(function() return UGCGameSystem.GetLocalPlayerController() end)
    if not ok or not pc then return rows end
    local found, actors = pcall(PetTargets.GetPetActorList, pc)
    if not found or type(actors) ~= "table" then return rows end
    local slots = {}
    pcall(function()
        for slot, entry in pairs(pc.WarehouseData or {}) do
            local actor = SafeField(entry, "PetActor")
            if actor then slots[actor] = { index=slot, entry=entry } end
        end
    end)
    for _, actor in ipairs(actors) do
        if ValidPet(actor) and not byActor[actor] then
            local slot = slots[actor] or {}
            local entry = slot.entry
            local meta = slot.index and SafeField(SafeField(pc, "_ClientPetMetaBySlot"), slot.index)
            local key = NonEmpty(SafeField(meta, "petKey")) or NonEmpty(SafeField(entry, "PetKey")) or NonEmpty(SafeField(actor, "PetKey"))
            local path = NonEmpty(SafeField(actor, "PetPath")) or NonEmpty(SafeField(entry, "Path")) or NonEmpty(SafeField(entry, "PetPath"))
            local cfg = PetMasterConfig.ResolvePetConfig(path, key, SafeField(entry, "UI3D")) or {}
            local name = NonEmpty(SafeField(actor, "Name")) or NonEmpty(SafeField(entry, "Name")) or cfg.DisplayName or "未命名宠物"
            local icon = cfg.IconPath or SafeField(entry,"TexturePath")
            local data = {actor=actor,name=name,icon=icon,slot=tonumber(slot.index) or math.huge,order=#rows+1}
            rows[#rows+1], byActor[actor] = data, data
        end
    end
    table.sort(rows, function(a,b)
        if a.slot == b.slot then return a.order < b.order end
        return a.slot < b.slot
    end)
    -- 旧树只有 30 格。若打开的是第 31+ 只，至少保证当前目标在可见区。
    if #rows > CELL_MAX and byActor[wanted] then
        for i=CELL_MAX+1,#rows do
            if rows[i].actor == wanted then rows[CELL_MAX] = rows[i]; break end
        end
    end
    while #rows > CELL_MAX do table.remove(rows) end
    return rows
end

function PetEntryUI:ReceiveEntryView(pet, ok, err, reborn, entries, pity)
    if not self.RealMode or self.Pet~=pet or not ValidPet(pet) then return end
    self.EntrySnapshot=nil
    if ok==true and type(entries)=="table" and type(pity)=="table" and tonumber(reborn) then
        self.EntrySnapshot={Entries=entries,Pity=pity,Count=tonumber(reborn)}
        self.EntryStatus=nil
    else
        self.EntryStatus="查询失败"
    end
    self:Refresh()
end

-- 测试仅从当前宠物已同步的快照起步。基础价和槽位按配置计算；
-- 参与试洗的是新表，不把快照里的词条、保底和角色背包传给重摇函数。
local function CanStartTrial(self)
    local item=self.RealPets[self.PetIndex]
    local snap=self.EntrySnapshot
    return self.RealMode and self._PetEntryMode=="entry" and not self._PetPageLeaving
        and item and item.actor==self.Pet and ValidPet(self.Pet)
        and snap and snap.Count>=0 and snap.Count<=PetEntryConfig.MAX_REBORN
        and snap.Count==math.floor(snap.Count)
end

local function TrialRow(data,row)
    local e=data and data.Entries[row]
    return e and PetEntryConfig.GetEntry(e.Id) and PetEntryConfig.GetQualityByIndex(e.Quality)
end

local function TrialCap(data)
    local open,filled=0,0
    for i=1,PetEntryConfig.SLOT_COUNT do
        if data.Count>=PetEntryConfig.GetSlotUnlockReborn(i) then
            open=open+1
            if TrialRow(data,i) then filled=filled+1 end
        end
    end
    return math.max(0,math.min(PetEntryConfig.MAX_LOCK_COUNT,open-1,filled))
end

local function BeginTrial(self)
    if not CanStartTrial(self) or self.Trial or self.DialogOpen then return end
    local snap=self.EntrySnapshot
    local v={Count=snap.Count,Entries={},Pity={}}
    for i=1,PetEntryConfig.SLOT_COUNT do
        local row=snap.Entries[i] or snap.Entries[tostring(i)]
        if v.Count>=PetEntryConfig.GetSlotUnlockReborn(i) and type(row)=="table"
            and PetEntryConfig.GetEntry(row.Id) and PetEntryConfig.GetQualityByIndex(row.Quality) then
            v.Entries[i]={Id=row.Id,Quality=row.Quality,Value=row.Value}
        end
    end
    for _,k in ipairs({"NormalNoPurple","NormalNoOrange","NormalNoRed","MythNoRed"}) do
        v.Pity[k]=math.max(0,math.floor(tonumber(snap.Pity[k]) or 0))
    end
    self.Trial=v
    -- 模拟金至少覆盖当前转数的一次最高档测试；重选宠物不重复补给。
    local budget=PetEntryConfig.GetBasePolishCost(v.Count)*LockMultiplier(PetEntryConfig.MAX_LOCK_COUNT)
    if budget>self.TrialBudget then
        self.PreviewGold=self.PreviewGold+budget-self.TrialBudget
        self.TrialBudget=budget
    end
    self.LockCount=0
    self.Locked,self.LockOrder={},{}
    self:Refresh()
end

local function CanRoll(self)
    if self._PetPageLeaving then return false end
    if not self.RealMode then return self.Pet==nil end
    return self.Trial~=nil and CanStartTrial(self)
end

function PetEntryUI:BuildView()
    local item=self.RealMode and self.RealPets[self.PetIndex] or nil
    local v={Rows={},PetCount=self.PetCount}
    local data
    if self.RealMode then
        v.PetName=item and item.name or (self.PetCount==0 and "暂无宠物" or "等待选宠")
        if item and item.actor==self.Pet and ValidPet(self.Pet) then data=self.Trial or self.EntrySnapshot end
    else
        data=self.PreviewPets[self.PetIndex]
        v.PetName=data.Name
    end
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
        v.SoulOwned=(self.RealMode and not self.Trial) and (tonumber(pity.SoulLock) or 0) or self.PreviewSoul
    end
    return v
end
--- 单档费用（真数据只读；预览按基础价 × 倍率）
function PetEntryUI:CostOf(lockCount)
    if self.Trial then return PetEntryConfig.GetBasePolishCost(self.Trial.Count)*LockMultiplier(lockCount) end
    if self.RealMode then return 0 end
    return PREVIEW_BASE_COST * LockMultiplier(lockCount)
end

-- ============================ 列表 ============================

--- 列表可见格数（真数据模式由调用方 SetPetCount 给，预览模式 = 名册条数）
function PetEntryUI:VisiblePetCount()
    local count = tonumber(self.PetCount) or #ROSTER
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

local function PaintIcon(w, item, index, real)
    if not w then return end
    local texture
    if real then
        local path = item and item.icon
        if type(path)=="userdata" then texture=path
        elseif type(path)=="string" then texture=LoadIconTexture(path) end
    else
        texture=RosterIcon(index)
    end
    local painted = texture and pcall(function() w:SetBrushFromTexture(texture,false) end)
    SetShown(w,painted==true,true)
end

-- 未解锁时沿用原锁图；解锁后遮掉烘焙锁图，仅显示这一行的真实值。
local function Fourth(self,view)
    local open=view.Rows[4].Unlocked
    for _,k in ipairs({"Txt_Tilde","Txt_Reborn"}) do SetShown(Widget(self,k),not open,true) end
    for _,k in ipairs({"Img_Row4Bg","Txt_Slot4","Txt_Name4","Txt_Val4","Txt_Pow4"}) do SetShown(Widget(self,k),open,true) end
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
        SetText(Widget(self, "Txt_Pow" .. row), data.Power or 0)
        SetTextColor(Widget(self, "Txt_Name" .. row), data.Hex or "#856546")
        SetTextColor(Widget(self, "Txt_Val" .. row), ROW_VALUE_HEX[row])
        -- 行锁定黄卡：只认「已锁 + 档位内」的行
        SetVisible(Widget(self, "Img_RowLock" .. row), self.Locked[row] == true)
        total = total + (tonumber(data.Power) or 0)
    end
    SetText(Widget(self, "Txt_TotalPower"), view.Unavailable and "—" or view.Total or total)

    SetText(Widget(self, "Txt_NormalPity"), string.format("%d / %d", view.NormalCurrent or 0, view.NormalMax or 0))
    SetText(Widget(self, "Txt_MythPity"), string.format("%d 次", view.MythLeft or 0))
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

    local mayStart=CanStartTrial(self)
    local canRoll=CanRoll(self)
    if self.RealMode and not self.Trial then
        SetText(Widget(self,"Txt_Polish"),mayStart and "进入测试" or (view.Unavailable and "暂不可用" or "词条只读"))
        SetText(Widget(self,"Txt_Cost"),view.Unavailable and (self.EntryStatus or "未同步") or (mayStart and "不扣费" or "只读"))
        if not view.NormalMax then
            SetText(Widget(self,"Txt_NormalPity"),"—");SetText(Widget(self,"Txt_MythPity"),"—")
        end
        if not view.SoulOwned then SetText(Widget(self,"Txt_SoulCost"),"—") end
    else
        SetText(Widget(self,"Txt_Polish"),self.Trial and "测试洗练" or "模拟洗练")
    end
    SetShown(Widget(self,"Btn_Polish"),canRoll or mayStart,false)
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
            if show then PaintIcon(image,self.RealPets[i],i,self.RealMode) else SetShown(image,false,true) end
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
    PaintIcon(hero,self.RealPets[self.PetIndex],self.PetIndex,self.RealMode)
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
    if self.Trial and lockCount>TrialCap(self.Trial) then
        if not self.DialogOpen then SetText(Widget(self,"Txt_Polish"),"可锁"..TrialCap(self.Trial).."条") end
        return
    end
    if self.DialogOpen then
        return
    end
    self.LockCount = lockCount
    while #self.LockOrder>lockCount do self.Locked[table.remove(self.LockOrder)]=nil end
    self:Refresh()
end

--- ② 行锁定开关
function PetEntryUI:ToggleRow(row)
    if not CanRoll(self) then return end
    if not self.DialogOpen and self.Trial and not TrialRow(self.Trial,row) then
        SetText(Widget(self,"Txt_Polish"),"空槽不可锁");return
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
        ugcprint(string.format("[PetEntryUI] 当前档位最多锁 %d 条", self.LockCount))
        return
    end
    self.Locked[row] = true
    self.LockOrder[#self.LockOrder+1]=row
    self:Refresh()
end

--- ③ 选宠物：换宠时清掉档位与锁定（与网页稿一致）
function PetEntryUI:SelectPet(index)
    if self.DialogOpen or index < 1 or index > self:VisiblePetCount() then return end
    if self.RealMode then
        local candidate=self.RealPets[index]
        if not candidate then return end
        self:SetPet(candidate.actor)
        return
    end
    if index == self.PetIndex then
        self.PetSelected = true
        self:Refresh()
        return
    end
    self.PetIndex = index
    self.PetSelected = true
    self.ScrollTarget = index
    self.LockCount = -1
    self.Locked = {}; self.LockOrder = {}
    self:Refresh()
end

local function HideDialog(self)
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

--- ④ 打开洗练确认弹窗
function PetEntryUI:OpenPolishDialog()
    if self.RealMode and not self.Trial then BeginTrial(self);return end
    if not CanRoll(self) then return end
    if self.DialogOpen then
        return
    end
    if self.LockCount < 0 then
        ugcprint("[PetEntryUI] 请先选择锁定档位")
        return
    end
    if not self:AnyLocked() and self.LockCount > 0 then
        SetText(Widget(self,"Txt_Polish"),"请锁"..self.LockCount.."条")
        return
    end
    local lockedCount = 0
    for row = 1, PetEntryConfig.SLOT_COUNT do
        if self.Locked[row] then
            lockedCount = lockedCount + 1
        end
    end
    if lockedCount < self.LockCount then
        SetText(Widget(self,"Txt_Polish"),"请锁"..self.LockCount.."条")
        return
    end

    local soul=LockSoulCost(self.LockCount)
    if self.PreviewSoul<soul then SetText(Widget(self,"Txt_Polish"),"定魂锁不足");return end
    if self.PreviewGold<self:CostOf(self.LockCount) then SetText(Widget(self,"Txt_Polish"),"模拟金不足");return end
    SetText(Widget(self,"Txt_DlgTitle"),"模拟洗练 · 不影响游戏")
    local costText=string.format("模拟金币 %s",FormatCost(self:CostOf(self.LockCount)))
    if soul > 0 then
        costText = costText .. string.format(" · 定魂锁 ×%d", soul)
    end
    SetText(Widget(self, "Txt_DlgCost"), costText)

    self.DialogOpen = true
    SetVisible(Widget(self, "Img_Mask"), true)
    SetVisible(Widget(self, "Img_Dialog"), true)
    SetVisible(Widget(self, "Img_BtnCancel"), true)
    SetVisible(Widget(self, "Img_BtnOk"), true)
    SetVisible(Widget(self, "Txt_DlgTitle"), true)
    SetVisible(Widget(self, "Txt_DlgCost"), true)
    SetVisible(Widget(self, "Txt_DlgCancel"), true)
    SetVisible(Widget(self, "Txt_DlgConfirm"), true)
    SetVisible(Widget(self, "Btn_DlgCancel"), true)
    SetVisible(Widget(self, "Btn_DlgConfirm"), true)
end

--- 预览模式的本地重摇（只动未锁定行，保底 +1；公式与网页稿一致）
function PetEntryUI:ConfirmPolish()
    if not self.DialogOpen then return end
    HideDialog(self)
    if not CanRoll(self) then return end
    local preview=self.Trial or self.PreviewPets[self.PetIndex]
    local locks=self.LockCount
    if locks<0 or locks>3 or #self.LockOrder~=locks or not preview then return end
    local fee,soul=self:CostOf(locks),LockSoulCost(locks)
    if fee>self.PreviewGold or soul>self.PreviewSoul then return end
    -- 未解锁的行只在抽取掩码里跳过，不计入付费锁数。
    local skip,kept,rollable={},0,0
    for i=1,PetEntryConfig.SLOT_COUNT do
        if preview.Count and preview.Count<PetEntryConfig.GetSlotUnlockReborn(i) then
            skip[i]=true
        elseif self.Locked[i] then
            if not TrialRow(preview,i) then return end
            skip[i]=true
            kept=kept+1
        else rollable=rollable+1 end
    end
    if kept~=locks or rollable<1 then return end
    local rolled=PetEntrySystem.PreviewNormalRoll(preview.Pity,skip)
    for n,e in pairs(rolled) do preview.Entries[n]=e end
    self.PreviewGold=self.PreviewGold-fee
    self.PreviewSoul=self.PreviewSoul-soul
    self:Refresh()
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
    widget._PetEntryTarget=mode=="entry" and pet or nil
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

    -- 一次打开仅发放一次临时测试资源，离开页面即清空，不写入背包。
    self.PreviewGold=10000000000
    self.TrialBudget=self.PreviewGold
    self.PreviewSoul=4
    self.Trial=nil
    -- 名牌中心 (614,91)，保留原 280×42 和 Center/Middle；旧槽偏右 46、偏上 8。
    local nameSlot=CanvasSlot(Widget(self,"Txt_PetName"))
    if nameSlot then pcall(function() nameSlot:SetPosition({X=474,Y=70}) end) end
    self.RealMode=false
    self.RealPets={}
    self.PreviewPets = BuildPreview()
    self.PetIndex = 1
    self.PetSelected = false
    self.LockCount = -1
    self.Locked = {}; self.LockOrder = {}
    self.DialogOpen = false
    self.Pet = nil
    self.PetCount = #self.PreviewPets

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
            widget:ToggleRow(rowIndex)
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

    if self._PetEntryMode then
        PetEntryUI.SetPet(self,self._PetEntryTarget)
        self._PetEntryTarget=nil
    else
        self:Refresh()
    end
end

--- 外部打开时注入宠物 Actor（不传则用预览数据）
--- @param pet userdata|nil
function PetEntryUI:SetPet(pet)
    PetEntrySystem.DetachEntryView(self)
    self.EntrySnapshot=nil
    self.Trial=nil
    self.EntryStatus=nil
    if self._PetEntryMode=="polish" then pet=nil end
    self.RealMode = self._PetEntryMode=="entry" or pet ~= nil
    self.RealPets = self.RealMode and OwnedList(pet) or {}
    if self._PetEntryMode=="entry" then
        if not pet and self.RealPets[1] then pet=self.RealPets[1].actor end
        if #self.RealPets==0 then self.EntryStatus="无宠物" end
    end
    self.Pet=nil
    self.ShownCellCount=-1
    self.PetCount=self.RealMode and #self.RealPets or #self.PreviewPets
    self.PetIndex=self.RealMode and 0 or 1
    self.PetSelected=false
    self.ScrollTarget=nil
    for i,item in ipairs(self.RealPets) do
        if item.actor==pet then
            self.Pet=pet;self.PetIndex=i;self.PetSelected=true;self.ScrollTarget=i
            break
        end
    end
    self.LockCount = -1
    self.Locked = {}; self.LockOrder = {}
    if self.DialogOpen then
        HideDialog(self)
    end
    self:Refresh()
    if self.Pet then
        local ok,pc=pcall(UGCGameSystem.GetLocalPlayerController)
        if not ok or not PetEntrySystem.QueryEntryView(self,pc,self.Pet) then self.EntryStatus="查询失败";self:Refresh() end
    end
end

function PetEntryUI:Destruct()
    PetEntrySystem.DetachEntryView(self)
    self.Trial=nil
    self.PreviewGold,self.PreviewSoul=0,0
    self.EntrySnapshot=nil
    if self._PetEntryMode then
        self._PetPageLeaving=true
        ReturnToPetMenu(self)
    end
end

--- 外部设置宠物数量（真数据模式下由调用方给）
function PetEntryUI:SetPetCount(count)
    if self.RealMode then return end
    self.PetCount = tonumber(count) or self.PetCount
    self:Refresh()
end

--- 外部打开入口：照工程惯例（UGCPlayerState:UICreate）创建并加入视口
--- @param pet userdata|nil 不传则用预览数据
--- @return userdata|nil widget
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
    widget:AddToViewport()
    if widget.SetPet ~= nil then
        widget:SetPet(pet)
    end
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
