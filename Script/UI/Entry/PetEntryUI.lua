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
local CurrencyFormatter = require("Script.Common.Utils.CurrencyFormatter")


local PetTargets = require("Script.Common.Utils.PetSkillTargetHelper")

local VIS_COLLAPSED = 1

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
local RANK_INK = {"#795A3C","#237549","#2B6292","#79529C","#9D5311","#A63429"}
local RANK_ACCENT = {"#8C6036","#29704A","#2A73AA","#7744A5","#AB5E0A","#B93225"}
local RANK_HOLD = {0.65,0.80,1.00,1.25,1.65,2.10}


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

local AUTO_DELAY=1.8
local UI={}
local HideDialog
local function CountKnown(value)
    return type(value)=="number" and value>=0 and value<math.huge
end

local function Bit(mask,slot)
    return math.floor(mask/2^(slot-1))%2==1
end

local function LockMask(self)
    if #self.LockOrder~=self.LockCount then return nil end
    local set, mask={},0
    for _,i in ipairs(self.LockOrder) do
        if set[i] or not self.EntrySnapshot or self.EntrySnapshot.Count<PetEntryConfig.GetSlotUnlockReborn(i)
            or not FilledRow(self.EntrySnapshot,i) then return nil end
        set[i]=true;mask=mask+2^(i-1)
    end
    return mask
end

local function OwnEntry(entries,i)
    return entries and (entries[i] or entries[tostring(i)])
end

local function Identical(a,b)
    return a and b and a.Id==b.Id and a.Quality==b.Quality and a.Value==b.Value
end

local function ExistingRed(snap,mask)
    local found,red={},0
    for i=1,PetEntryConfig.SLOT_COUNT do
        local e=OwnEntry(snap.Entries,i)
        local kind=e and PetEntryConfig.GetEntry(e.Id)
        if not Bit(mask,i) and snap.Count>=PetEntryConfig.GetSlotUnlockReborn(i)
            and kind and e.Quality==PetEntryConfig.QUALITY_SP then
            found[#found+1]="第"..i.."槽「"..kind.Name.."」"
            red=red+2^(i-1)
        end
    end
    return #found>0 and found or nil,red
end

-- 仅认本笔已校验的回执，不把锁定旧红、其他宠或旧的最高品质算进结果。
local function NewRedSlots(p)
    local red={}
    for i=1,PetEntryConfig.SLOT_COUNT do
        if Bit(p.RolledSlots,i) and not Bit(p.RolledMask,i) and p["RolledTier"..i]==PetEntryConfig.QUALITY_SP then
            red[#red+1]=i
        end
    end
    return red
end

local function AutoCheck(self,plan)
    local snap=self.EntrySnapshot
    if self._PetPageLeaving or self.Pet~=plan.pet or not ValidPet(plan.pet) then return "宠物已切换" end
    if not snap or not CountKnown(snap.Pity.Quote) or snap.Pity.Quote==0 then return "报价未同步" end
    if snap.Count~=plan.reborn or LockMask(self)~=plan.mask then return "槽位已变化" end
    local cost=snap.Pity["Cost"..self.LockCount]
    if not CountKnown(cost) or cost~=plan.cost then return "费用已变化" end
    if snap.Pity.GoldKnown~=true or not CountKnown(snap.Pity.Gold) then return "金币未同步" end
    if snap.Pity.SoulLockKnown~=true or not CountKnown(snap.Pity.SoulLock) then return "定魂锁未同步" end
    if snap.Pity.Gold<cost then return "金币不足" end
    if snap.Pity.SoulLock<plan.locks then return "定魂锁不足" end
    if plan.myth then
        if snap.Pity.MythStoneKnown~=true or not CountKnown(snap.Pity.MythStone) then return "神话洗练石未同步" end
        if snap.Pity.MythStone<1 then return "神话洗练石不足" end
    end
    if Supply.Busy(UGCGameSystem.GetLocalPlayerController()) then return "购买订单未结束" end
end

local function EndAuto(self,reason)
    local plan=self.AutoRun
    if not plan then return end
    self.AutoRun=nil
    plan.stop=reason
    self.AutoStatus=reason
    local labels={["已洗出红色神话"]="出红已停",["金币不足"]="金币不足",["定魂锁不足"]="定魂锁不足",["神话洗练石不足"]="神话洗练石不足"}
    self.AutoFooter=labels[reason] or "自动已停止"
    local footerPlan={}
    self.AutoFooterToken=footerPlan
    pcall(UGCGameSystem.SetTimer,self,function()
        if not self._PetPageLeaving and self.AutoFooterToken==footerPlan then self.AutoFooter=nil;self:Refresh() end
    end,2.5,false)
end

local AutoStep,ReceiveAuto
local function MarkReceipt(self,action,snap)
    local p=snap and snap.Pity
    if not action or not action.choice or not p or p.RolledQuote~=action.choice.Quote
        or p.RolledMask~=action.choice.Mask or p.RolledMyth~=action.choice.Myth
        or p.RolledStone~=(action.choice.Myth and 1 or 0) then return false end
    local mask=p.RolledSlots
    if not CountKnown(mask) or mask==0 or mask>15 or mask~=math.floor(mask) then return false end
    local max=0
    for i=1,PetEntryConfig.SLOT_COUNT do
        if Bit(mask,i) then
            local row=OwnEntry(snap.Entries,i)
            local tier=p["RolledTier"..i]
            if Bit(p.RolledMask,i) or not row or row.Quality~=tier or not PetEntryConfig.GetQualityByIndex(tier)
                or not PetEntryConfig.GetEntry(row.Id) or not CountKnown(row.Value) then return false end
            max=math.max(max,tier)
        end
    end
    if max~=p.RolledQuality then return false end
    local accent, groups={}, {}
    for i=1,PetEntryConfig.SLOT_COUNT do
        local a,b=OwnEntry(action.before,i),OwnEntry(snap.Entries,i)
        local quality=b and PetEntryConfig.GetEntry(b.Id) and PetEntryConfig.GetQualityByIndex(b.Quality)
        if Bit(mask,i) and not Bit(p.RolledMask,i) and quality and not Identical(a,b) then
            local rank=quality.Index
            accent[i]=true
            groups[rank]=groups[rank] or {}
            groups[rank][#groups[rank]+1]=i
        end
    end
    self.EntryAccent=next(accent) and accent or nil
    for rank,slots in pairs(groups) do
        local changed=slots
        local function release()
            if not self._PetPageLeaving and self.EntryAccent==accent then
                for _,i in ipairs(changed) do accent[i]=nil end
                if not next(accent) then self.EntryAccent=nil end
                self:Refresh()
            end
        end
        local ok,timer=pcall(UGCGameSystem.SetTimer,self,release,RANK_HOLD[rank],false)
        if not ok or timer==false then release() end
    end
    return true
end

AutoStep=function(self,plan)
    if self.AutoRun~=plan or self.EntryPending or (self.DialogOpen and not self.ResultOpen) then return end
    local ended=AutoCheck(self,plan)
    if ended then EndAuto(self,ended);self:Refresh();UI.Result(self,plan);return end
    local quote=self.EntrySnapshot.Pity.Quote
    if quote==plan.lastQuote then EndAuto(self,"未收到新报价");self:Refresh();UI.Result(self,plan);return end
    plan.lastQuote=quote
    local choice={Quote=quote,Mask=plan.mask,Myth=plan.myth,Auto=true,ExpectedCost=plan.cost,
        AutoID=plan.id,AutoStart=plan.done==0}
    local a=plan.overwrite
    plan.overwrite=nil
    if a and choice.AutoStart and quote==a.quote then
        choice.OverwriteVersion=a.version
        choice.OverwriteQuote=a.quote
        choice.OverwriteMask=a.redMask
    end
    Request(self,choice,plan)
end

ReceiveAuto=function(self,action,receipt,err)
    local plan=action.plan
    local running=self.AutoRun==plan
    local snap=self.EntrySnapshot
    local p=snap and snap.Pity
    local quality=receipt and p.RolledQuality
    if receipt and p.RolledCost==plan.cost and p.RolledLocks==plan.locks
        and p.RolledStone==(plan.myth and 1 or 0) and type(quality)=="number"
        and PetEntryConfig.GetQualityByIndex(quality) and p.Quote~=action.choice.Quote then
        plan.done=plan.done+1
    else
        if running then EndAuto(self,err and err~="" and err~="洗练成功" and err or "本次结果未确认")
        else self.AutoStatus="已停止 · 本次结果待核对" end
        return false
    end
    if not running then self.AutoStatus=plan.stop or "已停止";return true end
    if #NewRedSlots(p)>0 then EndAuto(self,"已洗出红色神话");return true end
    local ended=AutoCheck(self,plan)
    if ended then EndAuto(self,ended);return true end
    if p.AutoContinue~=true then EndAuto(self,"下一笔报价未确认");return true end
    local ok, timer=pcall(UGCGameSystem.SetTimer,self,function() AutoStep(self,plan) end,AUTO_DELAY,false)
    if not ok or timer==false then EndAuto(self,"无法排入下一次") end
    return true
end

function PetEntryUI:ReceiveEntryView(pet, ok, err, reborn, entries, pity)
    if self._PetPageLeaving or self.Pet~=pet then return end
    local action=self.EntryAction
    local pending=type(pity)=="table" and pity.PendingQuote
    local resolved=type(pity)=="table" and pity.ResolvedQuote
    local saved=self.EntryRecovery
    if saved and saved.choice.Quote==resolved then
        if saved.pet==pet then action=saved end
        self.EntryRecovery=nil
    end
    self.EntryAction=nil
    self.EntryPending=false
    self.EntrySnapshot=nil
    if ValidPet(pet) and ok==true and type(entries)=="table" and type(pity)=="table" and tonumber(reborn) then
        self.EntrySnapshot={Entries=entries,Pity=pity,Count=tonumber(reborn)}
        local pc=UGCGameSystem.GetLocalPlayerController()
        if pity.SoulLockKnown==true then Supply.Observe(pc,PetEntryConfig.ITEMS.SoulLock,pity.SoulLock) end
        -- 旧试玩协议没有石头读回标记；只用于手动旧流程显示，不能开启自动神话。
        if pity.EntryUIProtocol~=2 and type(pity.MythStone)=="number" then pity.MythStoneKnown=true end
        if pity.MythStoneKnown==true then Supply.Observe(pc,PetEntryConfig.ITEMS.MythStone,pity.MythStone) end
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
    if pending and action and action.choice and pending==action.choice.Quote then
        self.EntryRecovery=action
        if action.plan then EndAuto(self,"本次结果待核对") end
        self.EntryStatus="刷新核对"
        HideDialog(self)
        self:Refresh()
        ShowNotice(self,"本次仍在确认，请刷新核对，不会重扣")
        return
    end
    -- 当前联机试玩 DS 可能仍用启动时的脚本快照。仅给旧版已确认回执补显示字段，
    -- 绝不赋予旧 DS 自动神话权限、重复结算、或从普通查询制造结果。
    local p=self.EntrySnapshot and self.EntrySnapshot.Pity
    if p and p.EntryUIProtocol~=2 and action and action.choice
        and p.ResolvedQuote==action.choice.Quote and p.RolledQuote==action.choice.Quote
        and p.RolledMask==action.choice.Mask and type(p.RolledSlots)=="number"
        and not (action.plan and action.choice.Myth) then
        p.RolledMyth=action.choice.Myth
        p.RolledStone=p.RolledMyth and 1 or 0
        local lockCount=0
        for i=1,PetEntryConfig.SLOT_COUNT do
            local row=OwnEntry(self.EntrySnapshot.Entries,i)
            if Bit(p.RolledSlots,i) and row then p["RolledTier"..i]=row.Quality end
            if Bit(p.RolledMask,i) then lockCount=lockCount+1 end
        end
        p.RolledLocks=LockSoulCost(lockCount)
        p.AutoContinue=false
    end
    local receipt=MarkReceipt(self,action,self.EntrySnapshot)
    if action and action.plan then
        local valid=ReceiveAuto(self,action,receipt,err)
        local switch=self.AutoSwitch
        self.AutoSwitch=nil
        if switch then HideDialog(self);self:SetPet(switch);return end
        self:Refresh()
        local description=err and err~="" and err~="洗练成功" and err or "本次未确认，请刷新核对"
        UI.Result(self,action.plan,valid and UI.Receipt(self,action,self.EntrySnapshot) or description)
        return
    end
    self:Refresh()
    if receipt then
        UI.Result(self,nil,UI.Receipt(self,action,self.EntrySnapshot),action.choice.Myth and "神话洗练结果" or "普通洗练结果")
        return
    end
    if err and err~="" then
        if self.EntrySnapshot and (err=="定魂锁不足" or err=="神话洗练石不足") and OpenSupply(self) then return end
        ShowNotice(self,err=="金币不足" and "金币不足，可通过打工获得" or err)
    end
end

local function EntryNeedsReview()
    return PetEntrySystem.HasPendingEntryCommit and
        PetEntrySystem.HasPendingEntryCommit(UGCGameSystem.GetLocalPlayerController())
end

local function CanRoll(self)
    return not EntryNeedsReview() and not self._PetPageLeaving and not self.EntryPending and self.EntrySnapshot~=nil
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
        local label=not data and (self.PetCount==0 and "—" or "待同步") or (open and "未洗练" or ("第"..need.."转解锁"))
        local value=quality and PetEntryConfig.FormatValue(e.Id,e.Value) or ""
        local effect=quality and (kind.EffectLabel.." "..value) or ""
        if quality and kind.Unit=="Decay" then
            effect="四维衰减减缓 "..value:gsub("^%-","")
        end
        if i==4 and not open and data then label="未解锁" end
        v.Rows[i]={Name=quality and kind.Name or label,Value=effect,Grade=quality and quality.Name or "",
            Category=quality and kind.Category,Rank=quality and quality.Index,Power=quality and quality.Power or 0,Unlocked=open}
    end
    if data then
        local pity=data.Pity
        v.NormalCurrent,v.NormalMax=tonumber(pity.NormalNoRed) or 0,PetEntryConfig.PITY.Normal.RedAt
        v.MythMax=PetEntryConfig.PITY.Myth.RedAt
        v.MythCurrent=math.max(0,math.min(v.MythMax,math.floor(tonumber(pity.MythNoRed) or 0)))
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

-- 第四格的解锁底图没有徽章。复用其上方的锁定图层，锁定时恢复整行高亮。
local ENTRY_BADGES={
    Gold={"Gold",1}, Exp={"Exp",2}, WorkTimeReduce={"WorkTimeReduce",3},
    PerfectMul={"PerfectMul",2}, BoxDamage={"BoxDamage",3}, Charm={"Charm",2},
    DecayReduce={"AttrCapAdd",2}, Offline={"Offline",1},
}
local function Fourth(self,view)
    local row=view.Rows[4]
    local open=row.Unlocked
    SetShown(Widget(self,"Txt_Tilde"),false,true)
    SetShown(Widget(self,"Txt_Reborn"),not open and not view.Unavailable,true)
    SetText(Widget(self,"Txt_Tilde"),"未解锁")
    SetText(Widget(self,"Txt_Reborn"),"转生 "..PetEntryConfig.GetSlotUnlockReborn(4).." 次后解锁")
    SetShown(Widget(self,"Txt_Slot4"),false,true)
    local white={R=1,G=1,B=1,A=1}
    local bg=Widget(self,"Img_Row4Bg")
    if open and bg and bg.SetColorAndOpacity then bg:SetColorAndOpacity(white) end
    SetShown(bg,open,true)
    local image=Widget(self,"Img_RowLock4")
    local badge=ENTRY_BADGES[row.Category]
    local slot=CanvasSlot(image)
    if not (open and badge and slot and image.SetBrushFromTexture) then
        SetShown(image,false,true)
        return
    end
    local locked=self.Locked[4]==true
    local name=locked and ("T_locked"..badge[2]) or ("TB_"..badge[1])
    local folder=locked and "Asset/UI/Entry/Textures/" or "Asset/PhotoUI/TitleBook/"
    slot:SetPosition(locked and {X=922,Y=523} or {X=944,Y=534})
    slot:SetSize(locked and {X=924,Y=116} or {X=96,Y=96})
    image:SetColorAndOpacity(not locked and row.Category=="Exp" and {R=0.27,G=1,B=1,A=1} or white)
    PetEntryUI.PaintIcon(image,{icon=folder..name.."."..name})
end

function PetEntryUI:Refresh()
    local view = self:BuildView()

    SetText(Widget(self, "Txt_PetName"), view.PetName)
    SetText(Widget(self, "Txt_PetCount"), view.PetCount or 0)
    Fourth(self,view)
    UI.Wallet(self)

    local total = 0
    for row = 1, PetEntryConfig.SLOT_COUNT do
        local data = view.Rows[row] or {}
        SetText(Widget(self, "Txt_Name" .. row), data.Name)
        SetText(Widget(self, "Txt_Val" .. row), data.Value)
        SetText(Widget(self, "Txt_Pow" .. row), data.Unlocked and (data.Power or 0) or "—")
        local rank=data.Rank
        local emphasis=rank and self.EntryAccent and self.EntryAccent[row]
        local grade=data.Grade or ""
        if emphasis then grade=grade.." · 新" end
        local ink=rank and (emphasis and RANK_ACCENT[rank] or RANK_INK[rank]) or "#856546"
        SetText(Widget(self,"Txt_Grade"..row),grade)
        SetShown(Widget(self,"Txt_Grade"..row),rank~=nil,true)
        SetShown(Widget(self,"Txt_Name"..row),true,true)
        SetShown(Widget(self,"Txt_Val"..row),true,true)
        SetShown(Widget(self,"Txt_Pow"..row),true,true)
        local label=Widget(self,"Txt_Grade"..row)
        if not label and emphasis then SetText(Widget(self,"Txt_Pow"..row),data.Grade) end
        SetTextColor(Widget(self,"Txt_Pow"..row),emphasis and ink or "#9F815E")
        SetTextColor(Widget(self,"Txt_Name"..row),rank and ink or "#67472C")
        SetTextColor(Widget(self,"Txt_Grade"..row),ink)
        SetTextColor(Widget(self,"Txt_Val"..row),(emphasis and rank>=3) and ink or "#774524")
        if row~=4 then
            SetShown(Widget(self,"Img_RowLock"..row),data.Unlocked and self.Locked[row]==true,true)
        end
        total = total + (tonumber(data.Power) or 0)
    end
    SetText(Widget(self, "Txt_TotalPower"), view.Unavailable and "—" or view.Total or total)

    SetText(Widget(self, "Txt_NormalPity"), view.Unavailable and "—" or string.format("%d / %d", view.NormalCurrent, view.NormalMax))
    SetText(Widget(self, "Txt_MythPity"), view.Unavailable and "—" or string.format("%d / %d", view.MythCurrent, view.MythMax))
    local normalRatio = 0
    if (view.NormalMax or 0) > 0 then
        normalRatio = (view.NormalCurrent or 0) / view.NormalMax
    end
    local mythRatio = 0
    if (view.MythMax or 0) > 0 then
        mythRatio = (view.MythCurrent or 0) / view.MythMax
    end
    SetMeterRatio(self, "Canvas_MeterNormal", normalRatio)
    SetMeterRatio(self, "Canvas_MeterMyth", mythRatio)

    -- 档位：黄卡位置 + 文字颜色 + 洗练费用 / 定魂锁
    local chipSel = Widget(self, "Img_ChipSel")
    if self.LockCount >= 0 then
        SetShown(chipSel, true, true)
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
        SetTextColor(Widget(self, "Txt_ChipL" .. lockCount), active and "#B25208" or "#845E38")
        if not self._ModeTabsOpen then
            SetTextColor(Widget(self, "Txt_ChipM" .. lockCount), active and "#B25208" or "#845E38")
        end
    end
    local effectiveLock = math.max(self.LockCount, 0)
    SetText(Widget(self, "Txt_Cost"), CurrencyFormatter.FormatGold(self:CostOf(effectiveLock)))
    SetText(Widget(self, "Txt_SoulCost"), self.EntrySnapshot and self.EntrySnapshot.Pity.SoulLockKnown and string.format("×%d",view.SoulOwned) or "—")

    local run=self.AutoRun
    local canRoll=CanRoll(self)
    local review=not self.EntryPending and EntryNeedsReview()
    SetShown(Widget(self,"Txt_AutoState"),false,true)
    SetShown(Widget(self,"Btn_Auto"),false,false)
    SetShown(Widget(self,"Img_AutoBg"),false,true)
    SetShown(Widget(self,"Txt_Auto"),false,true)
    SetText(Widget(self,"Txt_Polish"),run and "停止洗练"
        or self.EntryPending and "处理中" or review and "刷新核对" or self.AutoFooter
        or canRoll and "洗练词条" or self.EntryStatus or "同步中")
    if not canRoll then
        SetText(Widget(self,"Txt_Cost"),"—")
        SetText(Widget(self,"Txt_SoulCost"),"—")
    end
    SetShown(Widget(self,"Btn_Polish"),run~=nil or (not self.EntryPending and self.Pet~=nil),false)
    for i=0,3 do
        SetShown(Widget(self,"Btn_Chip"..i),self._ModeTabsOpen or (canRoll and not run),false)
        SetShown(Widget(self,"Btn_Row"..i),canRoll and not run and view.Rows[i+1].Unlocked,false)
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
    if self.AutoRun or not CanRoll(self) or not PetEntryConfig.GetLockRule(lockCount) then return end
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
    if self.AutoRun or not CanRoll(self) then return end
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
    if self.DialogOpen then return end
    local item=self.RealPets[index]
    if not item or item.actor==self.Pet then return end
    if self.AutoRun then EndAuto(self,"切换宠物") end
    if self.EntryPending then
        if self.EntryAction and self.EntryAction.plan then self.AutoSwitch=item.actor;self:Refresh() end
        return
    end
    self:SetPet(item.actor)
end

-- 复用蓝图的奶油色对话框和本项目的圆角按钮资源。
-- 同一 Canvas 的四枚原生透明按钮变成独立页签，关窗恢复，不借用词条行。
local MODES={"普通洗练","神话洗练","自动·普通","自动·神话"}
local WHITE={R=1,G=1,B=1,A=1}
local RED={R=0.76,G=0.115,B=0.115,A=1}
function UI.Place(w,x,y,width,height,z)
    local slot=CanvasSlot(w)
    if not slot then return end
    slot:SetPosition({X=x,Y=y})
    slot:SetSize({X=width,Y=height})
    if z then slot:SetZOrder(z) end
end

function UI.Font(w,size)
    if not w then return end
    pcall(function()
        local f=w.Font
        if f and f.Size~=size then f.Size=size; w:SetFont(f) end
    end)
end

-- 新控件只作视觉装饰，不能拦截点击。旧引擎不支持创建时仍保留原生文字与按钮。
function UI.Decor(self,key,sample)
    self._EntryDecor=self._EntryDecor or {}
    local cache=self._EntryDecor
    if cache[key]~=nil then return cache[key] or nil end
    local w
    local ok=pcall(function()
        local source=Widget(self,sample)
        local outer=UGCObjectUtility.GetObjectOuter(source)
        local cls=UGCObjectUtility.GetObjectClass(source)
        if not outer or not cls then return end
        w=UGCObjectUtility.NewObject(outer,cls,"")
        if not w then return end
        w:SetVisibility(VIS_COLLAPSED)
        if sample:sub(1,3)=="Txt" then
            w:SetFont(source.Font)
            w.Justification=1
            w.VerticalJustification=source.VerticalJustification
        else
            w:SetBrush(source.Brush)
        end
        assert(source:GetParent():AddChildToCanvas(w))
    end)
    if not ok and w then pcall(function() w:RemoveFromParent() end); w=nil end
    cache[key]=w or false
    return w
end

function UI.Edge(self,key,x,y,width,height,z,alpha)
    local w=UI.Decor(self,key,"Img_Mask")
    if w then
        UI.Place(w,x,y,width,height,z)
        w:SetColorAndOpacity({R=0.54,G=0.26,B=0.075,A=alpha})
        SetShown(w,true,true)
    end
end

-- 清晰的锁定档位边框，保留可切换的原始高亮，未选边框不挡按钮。
function UI.ChipBorders(self)
    for n=1,4 do
        local edge=UI.Decor(self,"chipEdge"..n,"Img_ChipSel")
        if edge then
            UI.Place(edge,math.floor(CHIP_X[n]+0.5),CHIP_Y,150,116,1)
            edge:SetColorAndOpacity({R=1,G=1,B=1,A=0.34})
            SetShown(edge,true,true)
        end
    end
end

function UI.Modes(self,selected)
    if not selected and not self._ModeTabsOpen then return end
    self._ModeTabsOpen=selected~=nil
    local snap=self.EntrySnapshot
    local upgraded=snap and snap.Pity.EntryUIProtocol==2
    for i,name in ipairs(MODES) do
        local base="Txt_ChipM"..(i-1)
        local label=UI.Decor(self,"tabLabel"..i,"Txt_DlgCancel")
        local borrowed=not label
        label=label or Widget(self,base)
        local button=Widget(self,"Btn_Chip"..(i-1))
        local bg=UI.Decor(self,"tabBg"..i,"Img_BtnCancel")
        local active=selected==i
        if selected and i==4 and not upgraded then
            SetShown(button,false,false)
            SetShown(label,false,true)
            SetShown(bg,false,true)
        elseif selected then
            local x=(upgraded and 505 or 622)+(i-1)*234
            UI.Place(button,x,375,208,74,16)
            SetShown(button,true,false)
            UI.Place(label,x,375,208,74,15)
            UI.Font(label,22)
            SetText(label,(not bg and active) and ("【"..name.."】") or name)
            SetTextColor(label,active and i>=3 and bg and "#FFF8ED" or (i>=3 and "#A82D27" or active and "#713606" or "#704927"))
            SetShown(label,true,true)
            if bg then
                UI.Place(bg,x,375,208,74,14)
                local src=Widget(self,active and "Img_BtnOk" or "Img_BtnCancel")
                if src and src.Brush then bg:SetBrush(src.Brush) end
                bg:SetColorAndOpacity(active and i>=3 and RED or WHITE)
                SetShown(bg,true,true)
            end
        else
            UI.Place(button,CHIP_X[i],CHIP_Y,150,116,6)
            SetShown(button,CanRoll(self) and not self.AutoRun,false)
            if borrowed then
                UI.Place(label,CHIP_X[i],809.5,150,38,3)
                UI.Font(label,29)
                SetText(label,"×"..tostring(PetEntryConfig.GetLockRule(i-1).GoldMultiplier))
                SetTextColor(label,self.LockCount==i-1 and "#B25208" or "#845E38")
            else SetShown(label,false,true) end
            SetShown(bg,false,true)
        end
    end
end

function UI.DialogFrame(self,kind)
    local notice=kind=="notice"
    local result=kind=="result"
    local y=notice and 358 or result and 240 or 241
    local w=notice and 720 or result and 976 or 980
    local h=1080-2*y
    local center=notice or result
    local by=notice and 596 or result and 729 or 688
    local title=Widget(self,"Txt_DlgTitle")
    local body=Widget(self,"Txt_DlgCost")
    UI.Place(Widget(self,"Img_Dialog"),960-w/2,y,w,h,11)
    UI.Place(title,990-w/2,y+36,w-60,56,13)
    UI.Font(title,32)
    SetTextColor(title,result and self.AutoRun and "#A12821" or "#6D3D1D")
    UI.Place(body,992-w/2,notice and 458 or result and 344 or 479,w-64,
        notice and 120 or result and 286 or 132,13)
    UI.Font(body,notice and 21 or result and 19 or 21)
    SetTextColor(body,"#644126")
    for _,name in ipairs({"Img_Mask","Img_Dialog","Txt_DlgTitle","Txt_DlgCost"}) do
        SetShown(Widget(self,name),true,name~="Img_Mask")
    end
    for _,prefix in ipairs({"Img_BtnCancel","Txt_DlgCancel","Btn_DlgCancel"}) do
        local el=Widget(self,prefix)
        UI.Place(el,732,by,210,80)
        SetShown(el,not center,prefix~="Btn_DlgCancel")
    end
    for _,prefix in ipairs({"Img_BtnOk","Txt_DlgConfirm","Btn_DlgConfirm"}) do
        local el=Widget(self,prefix)
        UI.Place(el,center and 836 or 978,by,center and 248 or 210,80)
        SetShown(el,true,prefix~="Btn_DlgConfirm")
    end
    local red=(result and self.AutoRun) or self.AutoConfig
    local ok=Widget(self,"Img_BtnOk")
    if ok and ok.SetColorAndOpacity then ok:SetColorAndOpacity(red and RED or WHITE) end
    UI.Font(Widget(self,"Txt_DlgCancel"),22)
    UI.Font(Widget(self,"Txt_DlgConfirm"),22)
    SetTextColor(Widget(self,"Txt_DlgConfirm"),red and "#FFF9ED" or "#69340D")
    UI.Edge(self,"line",986-w/2,by-22,w-52,2,12,0.38)
    local eyebrow=UI.Decor(self,"eyebrow","Txt_DlgCancel")
    if eyebrow then
        UI.Place(eyebrow,720,y+15,480,25,14)
        UI.Font(eyebrow,14)
        SetText(eyebrow,notice and "· 宠物词条提示 ·" or result and "· 洗练回执 ·" or "· 宠物词条 ·")
        SetTextColor(eyebrow,"#80562F")
        SetShown(eyebrow,true,true)
    end
end

-- 金币展示与主菜单同一格式；报价检查和提交仍使用原数。
function UI.Money(amount)
    if not CountKnown(amount) then return "—" end
    return CurrencyFormatter.FormatGold(amount)
end

local MATERIAL_STYLE={
    gold={name="金币",icon="TuPian/COIN/COINP.COINP",ink="#8C510D"},
    soul={name="定魂锁",icon="Asset/UI/ShopFull/T_ShopIcon22.T_ShopIcon22",ink="#745022"},
    myth={name="神话洗练石",icon="Asset/UI/ShopFull/T_ShopIcon23.T_ShopIcon23",ink="#9B342F"},
}
local function Material(key,value,note)
    local m=MATERIAL_STYLE[key]
    return {name=m.name,icon=m.icon,ink=m.ink,value=value,note=note}
end

-- 位于页签与关闭按钮之间，弹窗开合时保留服务端确认的余额。
function UI.Wallet(self)
    local p=self.EntrySnapshot and self.EntrySnapshot.Pity or {}
    for i,key in ipairs({"gold","soul","myth"}) do
        local m=MATERIAL_STYLE[key]
        local field=({"Gold","SoulLock","MythStone"})[i]
        local n=p[field]
        local known=p[field.."Known"]==true and CountKnown(n)
        local amount=known and (i==1 and string.format("%.0f",n) or tostring(n)) or "—"
        local x=1220+(i-1)*194
        local back=UI.Decor(self,"walletBack"..i,"Img_BtnCancel")
        local icon=UI.Decor(self,"walletIcon"..i,"Img_BtnCancel")
        local title=UI.Decor(self,"walletTitle"..i,"Txt_DlgCancel")
        local value=UI.Decor(self,"walletValue"..i,"Txt_DlgCancel")
        if title and value then
            if back then
                UI.Place(back,x,38,186,76,17)
                back:SetColorAndOpacity({R=1,G=.93,B=.81,A=.96})
                SetShown(back,true,true)
            end
            local tex=icon and LoadIconTexture(m.icon)
            local show=tex and pcall(function() icon:SetBrushFromTexture(tex,false);icon:SetColorAndOpacity(WHITE) end)
            if show then UI.Place(icon,x+12,48,28,28,18) end
            SetShown(icon,show,true)
            UI.Place(title,x+36,45,142,30,18)
            UI.Place(value,x+6,74,174,33,18)
            UI.Font(title,15)
            UI.Font(value,#amount>12 and 13 or #amount>9 and 16 or 20)
            SetText(title,i==1 and known and n>=10000 and ("金币 "..UI.Money(n)) or m.name)
            SetText(value,amount)
            SetTextColor(title,"#755334")
            SetTextColor(value,m.ink)
            SetShown(title,true,true)
            SetShown(value,true,true)
        end
    end
end

function UI.HideSpend(self)
    local c=self._EntryDecor or {}
    for i=1,3 do
        for _,prefix in ipairs({"spendBack","spendIcon","spendTitle","spendValue","spendNote"}) do
            SetShown(c[prefix..i] or nil,false,true)
        end
    end
end

function UI.DrawSpend(self,spec,receipt)
    if type(spec)~="table" or #spec<1 then UI.HideSpend(self);return false end
    local measured={}
    for i,item in ipairs(spec) do
        local card={data=item}
        card.back=UI.Decor(self,"spendBack"..i,"Img_BtnCancel")
        card.icon=UI.Decor(self,"spendIcon"..i,"Img_BtnCancel")
        card.title=UI.Decor(self,"spendTitle"..i,"Txt_DlgCancel")
        card.value=UI.Decor(self,"spendValue"..i,"Txt_DlgCancel")
        card.note=UI.Decor(self,"spendNote"..i,"Txt_DlgCancel")
        if not card.title or not card.value then UI.HideSpend(self);return false end
        measured[i]=card
    end
    local w=#measured==1 and 360 or #measured==2 and 300 or 278
    local gap=16
    local origin=960-(w*#measured+gap*(#measured-1))/2
    local top=receipt and 607 or 481
    local height=receipt and 84 or 122
    for i,item in ipairs(measured) do
        local x=origin+(i-1)*(w+gap)
        local d=item.data
        local tex=LoadIconTexture(d.icon)
        local haveIcon=false
        if item.icon and tex then
            haveIcon=pcall(function()item.icon:SetBrushFromTexture(tex,false);item.icon:SetColorAndOpacity(WHITE)end)
        end
        local margin=haveIcon and (receipt and 53 or 75) or 10
        if item.back then
            UI.Place(item.back,x,top,w,height,14)
            item.back:SetColorAndOpacity({R=1,G=0.91,B=0.77,A=0.83})
        end
        SetShown(item.back,true,true)
        if haveIcon then
            local size=receipt and 40 or 50
            UI.Place(item.icon,x+12,top+math.floor((height-size)/2),size,size,15)
        end
        SetShown(item.icon,haveIcon,true)
        UI.Place(item.title,x+margin,top+(receipt and 3 or 5),w-margin-12,receipt and 24 or 36,15)
        UI.Place(item.value,x+margin,top+(receipt and 27 or 38),w-margin-12,d.note and receipt and 30 or receipt and 34 or 48,15)
        UI.Font(item.title,receipt and 15 or 20)
        UI.Font(item.value,receipt and 19 or 26)
        SetText(item.title,d.name)
        SetText(item.value,d.value)
        SetTextColor(item.title,"#674221")
        SetTextColor(item.value,d.ink)
        SetShown(item.title,true,true)
        SetShown(item.value,true,true)
        if item.note then
            UI.Place(item.note,x+margin,top+(receipt and 57 or 81),w-margin-12,receipt and 24 or 30,15)
            UI.Font(item.note,receipt and 14 or 15)
            SetText(item.note,d.note or "")
            SetTextColor(item.note,"#755334")
            SetShown(item.note,d.note~=nil,true)
        end
    end
    local c=self._EntryDecor or {}
    for i=#measured+1,3 do
        for _,prefix in ipairs({"spendBack","spendIcon","spendTitle","spendValue","spendNote"}) do
            SetShown(c[prefix..i] or nil,false,true)
        end
    end
    return true
end

function UI.PaintSpend(self)
    local p=self.Spend
    if not p then UI.HideSpend(self);return end
    local shown=UI.DrawSpend(self,p.cards,false)
    local w=Widget(self,"Txt_DlgCost")
    if shown then
        UI.Place(w,530,616,860,38,13)
        UI.Font(w,17)
        SetText(w,p.rule)
    else
        UI.Place(w,527,478,866,150,13)
        UI.Font(w,21)
        SetText(w,p.plain)
    end
    SetShown(w,true,true)
end

local RED_SWEEP_TIME=.82

local function RedOpacity(w,value)
    local ok,actual=pcall(function() w.RenderOpacity=value;return w.RenderOpacity end)
    if ok and type(actual)=="number" and math.abs(actual-value)<.001 then return true end
    ok,actual=pcall(function() w:SetRenderOpacity(value);return w:GetRenderOpacity() end)
    return ok and type(actual)=="number" and math.abs(actual-value)<.001
end

function UI.StopRedMotion(self)
    local motion=self.RedReceiptMotion
    if not motion then return end
    self.RedReceiptMotion=nil
    for _,row in ipairs(motion.layers) do
        if row.glow then SetShown(row.glow,false,true) end
        RedOpacity(row.widget,0)
        SetShown(row.widget,false,true)
    end
    local tween=UGCTweenSystem
    if tween and motion.handle then
        if tween.ReleaseTweenDelegates then pcall(tween.ReleaseTweenDelegates,motion.handle) end
        if tween.IsTweenValid and tween.KillTween then
            local ok,valid=pcall(tween.IsTweenValid,motion.handle)
            if ok and valid then pcall(tween.KillTween,motion.handle) end
        end
    end
end

function UI.PlayRedMotion(self,view)
    if type(view)~="table" or view.redPlayed or not view.redLabel then return end
    view.redPlayed=true
    UI.StopRedMotion(self)
    local tween=UGCTweenSystem
    local enum=EEasingType or (UE and UE.EEasingType)
    local linear=enum and enum.Linear
    if not tween or type(tween.TweenFloatValue)~="function" or linear==nil then return end
    local motion={layers={}}
    for i,e in ipairs(view.entries) do
        if e.rank==PetEntryConfig.QUALITY_SP then
            -- 暖金线只能在该条红色评级自己的 190×50 区域内展开，不盖文字或按钮。
            local w=UI.Decor(self,"receiptRedMotion"..i,"Img_BtnCancel")
            if w and RedOpacity(w,0) then
                local y=365+(i-1)*58+41
                UI.Place(w,1265,y,20,3,16)
                w:SetColorAndOpacity({R=1,G=.64,B=.17,A=1})
                SetShown(w,true,true)
                local glow=UI.Decor(self,"receiptRedGlow"..i,"Img_BtnCancel")
                if glow and RedOpacity(glow,0) then
                    UI.Place(glow,1180,y-41,190,50,14)
                    glow:SetColorAndOpacity({R=1,G=.12,B=.045,A=1})
                    SetShown(glow,true,true)
                else
                    glow=nil
                end
                motion.layers[#motion.layers+1]={widget=w,y=y,glow=glow}
            end
        end
    end
    if #motion.layers==0 then return end
    self.RedReceiptMotion=motion
    local function finish()
        -- 自然完成时引擎还在遍历 Tween 表，超时兜底时句柄也可能已失效。
        -- 两者只清理显示，禁止释放委托、查询或销毁引擎正在回收的句柄。
        motion.handle=nil
        if self.RedReceiptMotion==motion then UI.StopRedMotion(self) end
    end
    local function frame(_,v)
        if self.RedReceiptMotion~=motion or not self.ResultOpen or self._PetPageLeaving or type(v)~="number" then return end
        v=math.max(0,math.min(1,v))
        local width=20+154*(1-(1-v)^3)
        local a=.84*(v<.26 and v/.26 or (1-v)/.74)
        for _,row in ipairs(motion.layers) do
            UI.Place(row.widget,1275-width/2,row.y,width,3,16)
            RedOpacity(row.widget,a)
            if row.glow then RedOpacity(row.glow,.38*a) end
        end
    end
    local ok,handle=pcall(function()
        local config=tween.MakeConfig and tween.MakeConfig(0,0,false,0) or nil
        return tween.TweenFloatValue(0,1,RED_SWEEP_TIME,linear,frame,config)
    end)
    if not ok or not handle then finish();return end
    if self.RedReceiptMotion~=motion then return end
    -- 仅提前关窗时允许取消仍在播放的动画。
    motion.handle=handle
    if tween.BindCompletedDelegate then pcall(tween.BindCompletedDelegate,handle,finish) end
    local timed,timer=pcall(UGCGameSystem.SetTimer,self,finish,RED_SWEEP_TIME+.1,false)
    if not timed or timer==false then finish() end
end

function UI.ClearRows(self,from)
    if not from then UI.StopRedMotion(self) end
    local d=self._EntryDecor or {}
    for i=from or 1,4 do
        for _,k in ipairs({"receiptBack","receiptName","receiptEffect","receiptTier"}) do
            SetShown(d[k..i] or nil,false,true)
        end
    end
end

function UI.DrawRows(self,receipt)
    if type(receipt)~="table" or #receipt.entries<1 then UI.ClearRows(self);return false end
    local rows={}
    for i,data in ipairs(receipt.entries) do
        local row={data=data}
        row.back=UI.Decor(self,"receiptBack"..i,"Img_BtnCancel")
        row.name=UI.Decor(self,"receiptName"..i,"Txt_DlgCancel")
        row.effect=UI.Decor(self,"receiptEffect"..i,"Txt_DlgCancel")
        row.tier=UI.Decor(self,"receiptTier"..i,"Txt_DlgCancel")
        if not row.name or not row.effect or not row.tier then UI.ClearRows(self);return false end
        rows[i]=row
    end
    for i,v in ipairs(rows) do
        local y=365+(i-1)*58
        local e=v.data
        local tint=RANK_INK[e.rank]
        if v.back then
            UI.Place(v.back,522,y,876,50,14)
            v.back:SetColorAndOpacity({R=1,G=0.94,B=0.86,A=0.78})
            SetShown(v.back,true,true)
        end
        for _,part in ipairs({
            {v.name,540,290,"槽 "..e.slot.."   "..e.name,"#613A23",22},
            {v.effect,832,343,e.effect,tint,21},
            {v.tier,1180,190,e.grade,tint,23},
        }) do
            UI.Place(part[1],part[2],y,part[3],50,15)
            UI.Font(part[1],part[6])
            SetText(part[1],part[4])
            SetTextColor(part[1],part[5])
            SetShown(part[1],true,true)
        end
    end
    UI.ClearRows(self,#rows+1)
    return true
end

function UI.ModeFee(self)
    local pity=self.EntrySnapshot.Pity
    local count=LockSoulCost(self.LockCount)
    local shown=pity.SoulLockKnown==true and CountKnown(pity.SoulLock)
    local start=shown and tostring(pity.SoulLock) or "—"
    local after=shown and count<=pity.SoulLock and tostring(pity.SoulLock-count) or "—"
    local locks="定魂锁 "..start.." → "..after
    local cost="金币 "..UI.Money(self:CostOf(self.LockCount)).."   ·   "..locks
    if self.UseMyth then
        local n=pity.MythStoneKnown==true and tonumber(pity.MythStone)
        local show=n and (n.." → "..math.max(0,n-1)) or "待同步"
        return cost.."\n神话洗练石 "..show.."   ·   必出稀有或更高品质"
    end
    return cost.."\n已锁定 "..self.LockCount.." 条   ·   只更新未锁定的词条"
end

-- 快购只补齐当前选择的缺口；两种都缺时一次只报价一件商品。
local function shortage(self)
    local pity=self.EntrySnapshot.Pity
    local locks=LockSoulCost(self.LockCount)
    if locks>0 and pity.SoulLockKnown==true and (tonumber(pity.SoulLock) or -1)<locks then
        return PetEntryConfig.ITEMS.SoulLock,"定魂锁",pity.SoulLock,locks
    end
    if self.UseMyth and pity.MythStoneKnown==true and (tonumber(pity.MythStone) or -1)<1 then
        return PetEntryConfig.ITEMS.MythStone,"神话洗练石",pity.MythStone,1
    end
end

local function DialogText(self)
    self.EntryOffer=nil
    local item,name,have,need=shortage(self)
    if item then
        local q=Supply.Quote(item,have,need)
        self.EntryOffer=q
        local tip=q.block or q.price or "价格待同步"
        local added=q.count and ("补足 ×"..q.count) or "数量待核对"
        local label="持有 "..tostring(q.have or "—").." / 需要 "..tostring(q.need or "—")
        local hint=q.block or "补充后返回本页，洗练需另行确认"
        self.Spend={cards={Material(item==PetEntryConfig.ITEMS.SoulLock and "soul" or "myth",added,label)},
            rule=tip.." · "..hint,plain=name.." · "..label.."\n"..added.." · "..tip.."\n"..hint}
        SetText(Widget(self,"Txt_DlgTitle"),name.."不足")
        SetText(Widget(self,"Txt_DlgCancel"),"取消")
        SetText(Widget(self,"Txt_DlgConfirm"),q.block and "刷新" or "确认购买")
        UI.PaintSpend(self)
        return
    end
    local p=self.EntrySnapshot.Pity
    local locks=LockSoulCost(self.LockCount)
    local cards={
        Material("gold",UI.Money(self:CostOf(self.LockCount)),p.GoldKnown and ("持有 "..UI.Money(p.Gold)) or "持有待同步"),
        Material("soul","消耗 ×"..locks,p.SoulLockKnown and ("持有 ×"..tostring(p.SoulLock)) or "持有待同步"),
    }
    if self.UseMyth then
        cards[#cards+1]=Material("myth","消耗 ×1",p.MythStoneKnown and ("持有 ×"..tostring(p.MythStone)) or "持有待同步")
    end
    self.Spend={cards=cards,rule=self.UseMyth and "仅出稀有及以上；锁定槽不会被覆盖" or "只更新未锁定的槽位",plain=UI.ModeFee(self)}
    SetText(Widget(self,"Txt_DlgTitle"),"洗练词条")
    SetText(Widget(self,"Txt_DlgCancel"),"取消")
    SetText(Widget(self,"Txt_DlgConfirm"),self.UseMyth and "神话洗练" or "普通洗练")
    UI.PaintSpend(self)
end

HideDialog=function(self)
    UI.Modes(self,nil)
    UI.HideSpend(self)
    UI.ClearRows(self)
    if self._EntryDecor then
        SetShown(self._EntryDecor.line or nil,false,true)
        SetShown(self._EntryDecor.eyebrow or nil,false,true)
    end
    self.Spend=nil
    self.ResultOpen=nil
    self.ResultPlan=nil
    self.ResultBody=nil
    self.EntryOffer=nil
    self.EntryNotice=nil
    self.OverwriteAsk=nil
    self.AutoConfig=nil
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

local function ShowDialog(self,notice)
    self.DialogOpen=true
    UI.DialogFrame(self,notice and "notice" or "select")
    if not notice then
        UI.Modes(self,self.AutoConfig and (self.AutoConfig.myth and 4 or 3) or self.UseMyth and 2 or 1)
        UI.PaintSpend(self)
    else
        UI.HideSpend(self)
        UI.ClearRows(self)
    end
end

-- 回执展示与下一轮计时相互独立；只有 Stop 或服务端结果能结束当前计划。
local function ResultEffect(kind,e)
    local value=PetEntryConfig.FormatValue(e.Id,e.Value)
    if kind.Unit=="Decay" then return "四维衰减减缓 "..value:gsub("^%-","") end
    return (kind.EffectLabel or kind.Name).." "..value
end

function UI.Receipt(self,action,snap)
    local p=snap.Pity
    local rows,lines={},{}
    for i=1,PetEntryConfig.SLOT_COUNT do
        if Bit(p.RolledSlots,i) and not Bit(action.choice.Mask,i) then
            local e=OwnEntry(snap.Entries,i)
            local grade=PetEntryConfig.GetQualityByIndex(p["RolledTier"..i])
            local kind=e and PetEntryConfig.GetEntry(e.Id)
            if not kind or not grade or e.Quality~=grade.Index then return "本次结果待核对" end
            local effect=ResultEffect(kind,e)
            local label=grade.Index==PetEntryConfig.QUALITY_SP and "红色神话" or grade.Name
            rows[#rows+1]={slot=i,rank=grade.Index,grade=label,name=kind.Name,effect=effect}
            lines[#lines+1]="槽 "..i.."   "..label.." · "..kind.Name.."   "..effect
        end
    end
    local soul="消耗 ×"..tostring(p.RolledLocks or 0)
    local soulLeft=p.SoulLockKnown and CountKnown(p.SoulLock) and ("剩余 "..p.SoulLock) or nil
    local coins="消耗 "..UI.Money(p.RolledCost)
    local goldLeft=p.GoldKnown and CountKnown(p.Gold) and ("剩余 "..UI.Money(p.Gold)) or "余额待同步"
    local costs={Material("gold",coins,goldLeft),Material("soul",soul,soulLeft)}
    if p.RolledMyth then
        local stoneLeft=p.MythStoneKnown and CountKnown(p.MythStone) and ("剩余 "..p.MythStone) or nil
        costs[#costs+1]=Material("myth","消耗 ×1",stoneLeft)
    end
    lines[#lines+1]="金币 "..coins.."  "..goldLeft.."  ·  定魂锁 "..soul..(soulLeft and ("  ·  "..soulLeft) or "")..
        (p.RolledMyth and "  ·  神话洗练石 消耗 ×1" or "")
    local red=NewRedSlots(p)
    local label
    if #red>0 then
        local slots={}
        for _,i in ipairs(red) do slots[#slots+1]=tostring(i) end
        label="本次洗出红色神话 ×"..#red.." · 槽 "..table.concat(slots,"、")
        table.insert(lines,1,label)
    end
    return {entries=rows,spend=costs,plain=table.concat(lines,"\n"),redLabel=label}
end

function UI.Result(self,plan,body,manualTitle)
    if self._PetPageLeaving then return end
    self.DialogOpen=true
    self.ResultPlan=plan
    self.ResultOpen=true
    if body and body~=self.ResultBody then
        UI.StopRedMotion(self)
        self.ResultBody=body
    end
    local running=plan and self.AutoRun==plan
    local waiting=plan and not running and self.EntryPending
    local mode=plan and (plan.myth and "神话" or "普通")
    local heading=manualTitle or (running and "自动洗练 · "..mode or (plan and plan.stop) or "洗练结果")
    UI.DialogFrame(self,"result")
    SetText(Widget(self,"Txt_DlgTitle"),heading)
    local view=self.ResultBody
    local cardOK,spendOK
    if type(view)=="table" and not waiting then
        cardOK=UI.DrawRows(self,view)
        spendOK=cardOK and UI.DrawSpend(self,view.spend,true)
    else
        UI.ClearRows(self)
    end
    if not spendOK then UI.HideSpend(self) end
    if cardOK and not spendOK then UI.ClearRows(self);cardOK=false end
    local w=Widget(self,"Txt_DlgCost")
    local text=type(view)=="table" and view.plain or view
    if cardOK then
        UI.Place(w,530,319,860,37,13)
        UI.Font(w,15)
        text=view.redLabel or (running and "本次未出红 · 只刷未锁槽 · 出红即停" or "显示已确认的洗练结果 · 锁定槽保留")
        if view.redLabel then UI.PlayRedMotion(self,view) end
    end
    SetText(w,waiting and "已停止后续洗练，正在确认本次结果" or text or "等待服务端洗练回执")
    SetText(Widget(self,"Txt_DlgConfirm"),running and "停止洗练" or waiting and "等待结果" or "知道了")
end

function UI.Stop(self)
    local plan=self.AutoRun
    if not plan then return end
    EndAuto(self,"已手动停止")
    self:Refresh()
    if self.ResultOpen then UI.Result(self,plan) end
end

function UI.Mode(self,mode)
    if not self.DialogOpen or self.EntryNotice or self.ResultOpen or self.OverwriteAsk or not CanRoll(self) then return end
    self.EntryOffer=nil
    self.AutoConfig=nil
    self.UseMyth=mode==2
    if mode>=3 then self:OpenAutoDialog(true,mode==4);return end
    DialogText(self)
    UI.DialogFrame(self,"select")
    UI.Modes(self,mode)
    UI.PaintSpend(self)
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
    ShowDialog(self,false)
    return true
end

local function PaintAutoDialog(self)
    local plan=self.AutoConfig
    if not plan then return end
    local blocked=AutoCheck(self,plan)
    local p=self.EntrySnapshot.Pity
    local cards={Material("gold","每笔 "..UI.Money(plan.cost),p.GoldKnown and ("持有 "..UI.Money(p.Gold)) or "持有待同步"),
        Material("soul","每笔 ×"..plan.locks,p.SoulLockKnown and ("持有 ×"..p.SoulLock) or "持有待同步")}
    local rule=blocked or "出红或材料不足时停止 · 可随时停止 · 不自动购买"
    if plan.myth then
        cards[#cards+1]=Material("myth","每笔 ×1",p.MythStoneKnown and ("持有 ×"..p.MythStone) or "持有待同步")
    end
    local text=rule
    for _,card in ipairs(cards) do
        text=text.."\n"..card.name.."  "..card.value.."  "..card.note
    end
    self.Spend={cards=cards,rule=rule,plain=text}
    SetText(Widget(self,"Txt_DlgTitle"),plan.myth and "自动洗练 · 神话" or "自动洗练 · 普通")
    SetText(Widget(self,"Txt_DlgCancel"),"取消")
    SetText(Widget(self,"Txt_DlgConfirm"),blocked and "不可开始" or "开始自动")
    UI.PaintSpend(self)
end

function PetEntryUI:OpenAutoDialog(embedded,myth)
    if self.AutoRun then UI.Stop(self);return end
    if self.ResultOpen or self.EntryNotice then return end
    if (self.DialogOpen and not embedded) or not CanRoll(self) then return end
    local snap=self.EntrySnapshot
    local mask=LockMask(self)
    if mask==nil then ShowNotice(self,"请先完成当前档位的锁定选择");return end
    if myth and snap.Pity.EntryUIProtocol~=2 then
        if embedded then HideDialog(self) end
        ShowNotice(self,"当前试玩使用旧版服务，重新试玩后可用自动神话")
        return
    end
    local plan={pet=self.Pet,mask=mask,cost=snap.Pity["Cost"..self.LockCount],
        locks=LockSoulCost(self.LockCount),reborn=snap.Count,done=0,target=PetEntryConfig.QUALITY_SP,myth=myth==true}
    local stopped=AutoCheck(self,plan)
    if stopped and not embedded then ShowNotice(self,stopped.."，未开始自动洗练");return end
    if not CountKnown(plan.cost) then
        if embedded then HideDialog(self) end
        ShowNotice(self,"费用未同步，未开始自动洗练");return
    end
    self.EntryOffer=nil
    self.UseMyth=false
    self.Spend=nil
    self.AutoConfig=plan
    ShowDialog(self,false)
    PaintAutoDialog(self)
end

local function BeginAuto(self,plan,approval)
    HideDialog(self)
    self.AutoStatus=nil
    self.AutoFooter=nil
    self.AutoFooterToken=nil
    plan.id=self.EntrySnapshot.Pity.Quote
    plan.overwrite=approval
    self.AutoRun=plan
    UI.Result(self,plan)
    AutoStep(self,plan)
end

local function OfferRedOverwrite(self,mask,myth,plan)
    local snap=self.EntrySnapshot
    local slots,red=ExistingRed(snap,mask)
    if not slots then return false end
    if snap.Pity.OverwriteVersion~=1 then
        HideDialog(self)
        ShowNotice(self,"当前试玩服务不支持覆盖确认；请先锁住红色词条，或在新版试玩里重试")
        return true
    end
    local cost=snap.Pity["Cost"..self.LockCount]
    if not CountKnown(cost) then
        HideDialog(self);ShowNotice(self,"费用未同步，请重新打开洗练");return true
    end
    local a={pet=self.Pet,snapshot=snap,quote=snap.Pity.Quote,version=snap.Pity.OverwriteVersion,
        redMask=red,mask=mask,myth=myth,plan=plan,reborn=snap.Count,cost=cost}
    self.OverwriteAsk=a
    self.Spend=nil
    UI.Modes(self,nil)
    UI.HideSpend(self)
    UI.ClearRows(self)
    UI.DialogFrame(self,"select")
    local title=Widget(self,"Txt_DlgTitle")
    local body=Widget(self,"Txt_DlgCost")
    UI.Place(Widget(self,"Img_Dialog"),511,298,898,486,11)
    UI.Place(title,549,328,822,55,13)
    UI.Place(body,565,401,790,173,13)
    UI.Font(body,22)
    SetText(title,"确认覆盖红色词条")
    SetTextColor(title,"#A12821")
    SetText(body,"未锁定的红色神话将被本次洗练替换：\n"..table.concat(slots,"\n")..
        (plan and "\n只授权首笔覆盖，新洗出红色神话就停。" or "\n覆盖后无法还原，已锁定的词条不变。"))
    local side=self._EntryDecor and self._EntryDecor.eyebrow
    SetText(side,"保留原词条可返回锁定  ·  金币 "..UI.Money(cost))
    UI.Place(side,650,580,620,28,14)
    UI.Edge(self,"line",549,621,822,2,12,.38)
    for _,name in ipairs({"Img_BtnCancel","Txt_DlgCancel","Btn_DlgCancel"}) do
        UI.Place(Widget(self,name),556,640,226,78)
    end
    for _,name in ipairs({"Img_BtnOk","Txt_DlgConfirm","Btn_DlgConfirm"}) do
        UI.Place(Widget(self,name),1104,640,263,78)
    end
    local ok=Widget(self,"Img_BtnOk")
    if ok and ok.SetColorAndOpacity then ok:SetColorAndOpacity(RED) end
    SetTextColor(Widget(self,"Txt_DlgConfirm"),"#FFF9ED")
    SetText(Widget(self,"Txt_DlgCancel"),"返回锁定")
    SetText(Widget(self,"Txt_DlgConfirm"),"确认覆盖并洗练")
    return true
end

local function ConfirmAuto(self)
    local plan=self.AutoConfig
    if not plan or not plan.target then return end
    local ended=AutoCheck(self,plan)
    if ended then HideDialog(self);ShowNotice(self,ended.."，未开始自动洗练");return end
    if OfferRedOverwrite(self,plan.mask,plan.myth,plan) then return end
    BeginAuto(self,plan)
end

--- ④ 打开洗练确认弹窗
function PetEntryUI:OpenPolishDialog()
    if self.AutoRun then self:OpenAutoDialog();return end
    if self.EntryPending or self.DialogOpen then return end
    if not CanRoll(self) then self:SetPet(self.Pet);return end
    if #self.LockOrder~=self.LockCount then
        ShowNotice(self,"请锁定 "..self.LockCount.." 条词条")
        return
    end
    if Supply.Busy(UGCGameSystem.GetLocalPlayerController()) then ShowNotice(self,"请等待本次购买结果");return end
    self.UseMyth=false
    DialogText(self)
    ShowDialog(self,false)
end

Request=function(self,choice,plan)
    if self.EntryPending or self._PetPageLeaving then return end
    local p=self.EntrySnapshot and self.EntrySnapshot.Pity
    self.EntryAction={choice=choice,pet=self.Pet,plan=plan,before=self.EntrySnapshot and self.EntrySnapshot.Entries,
        lockBefore=p and p.SoulLockKnown and p.SoulLock}
    self.EntryPending=true
    self:Refresh()
    local pc=UGCGameSystem.GetLocalPlayerController()
    self.RequestIndex=(self.RequestIndex or 0)+1
    local index=self.RequestIndex
    local function failed()
        if self.RequestIndex~=index or not self.EntryPending or self._PetPageLeaving then return end
        PetEntrySystem.DetachEntryView(self)
        self.EntryPending=false
        if choice and PetEntrySystem.HasPendingEntryCommit(pc) then self.EntryRecovery=self.EntryAction end
        self.EntryAction=nil
        self.EntrySnapshot=nil
        self.EntryStatus="刷新核对"
        if plan then
            EndAuto(self,"本次结果待核对")
            HideDialog(self)
            self.AutoStatus="已停止 · 本次结果待核对"
            local switch=self.AutoSwitch
            self.AutoSwitch=nil
            if switch then self:SetPet(switch);return end
        end
        self:Refresh()
        ShowNotice(self,choice and "未收到洗练结果，请刷新核对" or "词条同步失败，请点击重试")
    end
    if not PetEntrySystem.QueryEntryView(self,pc,self.Pet,choice) then failed()
    elseif self.EntryPending then
        local ok,timer=pcall(UGCGameSystem.SetTimer,self,failed,10,false)
        if not ok or timer==false then failed() end
    end
end

local function SubmitRedOverwrite(self)
    local a=self.OverwriteAsk
    local snap=self.EntrySnapshot
    local p=snap and snap.Pity
    local _,red
    if snap then _,red=ExistingRed(snap,a.mask) end
    if not p or snap~=a.snapshot or self.Pet~=a.pet or p.OverwriteVersion~=a.version or p.Quote~=a.quote
        or snap.Count~=a.reborn or LockMask(self)~=a.mask or red~=a.redMask
        or p["Cost"..self.LockCount]~=a.cost then
        HideDialog(self);ShowNotice(self,"报价或红色词条已变化，请重新确认");return
    end
    local why
    if a.plan then
        if self.AutoConfig~=a.plan then why="洗练方式已变化" else why=AutoCheck(self,a.plan) end
    elseif self.UseMyth~=a.myth then why="洗练方式已变化"
    elseif Supply.Busy(UGCGameSystem.GetLocalPlayerController()) then why="购买订单未结束"
    elseif (LockSoulCost(self.LockCount)>0 and p.SoulLockKnown~=true)
        or (a.myth and p.MythStoneKnown~=true) then why="材料未同步"
    elseif shortage(self) then why="材料不足"
    elseif p.GoldKnown~=true or not CountKnown(p.Gold) then why="金币未同步"
    elseif p.Gold<a.cost then why="金币不足" end
    if why then HideDialog(self);ShowNotice(self,why.."，未洗练");return end
    if a.plan then BeginAuto(self,a.plan,a);return end
    HideDialog(self)
    Request(self,{Quote=a.quote,Mask=a.mask,Myth=a.myth,ExpectedCost=a.cost,OverwriteQuote=a.quote,
        OverwriteVersion=a.version,OverwriteMask=a.redMask})
end

function PetEntryUI:ConfirmPolish()
    if self.ResultOpen then
        if self.AutoRun then UI.Stop(self)
        elseif not self.EntryPending then HideDialog(self) end
        return
    end
    if self.EntryNotice then HideDialog(self);return end
    if not self.DialogOpen or not CanRoll(self) then return end
    if self.OverwriteAsk then SubmitRedOverwrite(self);return end
    if self.AutoConfig then ConfirmAuto(self);return end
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
                if not self._PetPageLeaving and not self.AutoRun and not self.AutoConfig and self.Pet==pet and self.RequestIndex==seq
                    and not self.EntryPending and not self.DialogOpen and self.EntrySnapshot
                    and shortage(self)==item then Request(self) end
            end,2,false)
        end)
        if not sent then ShowNotice(self,why) end
        return
    end
    if (LockSoulCost(self.LockCount)>0 and pity.SoulLockKnown~=true)
        or (self.UseMyth and pity.MythStoneKnown~=true) then
        HideDialog(self);ShowNotice(self,"材料未同步，请刷新核对");return
    end
    if shortage(self) then DialogText(self);return end
    local mask=LockMask(self)
    if mask==nil then HideDialog(self);ShowNotice(self,"锁位已变化，请重新选择");return end
    if OfferRedOverwrite(self,mask,self.UseMyth==true) then return end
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
    place("Txt_NormalPity",643,775,200,52)
    place("Txt_MythPity",643,880,200,52)
    for i=1,4 do place("Txt_Pow"..i,1695,206+(i-1)*116,132,48) end
    HideDialog(self)
    UI.ChipBorders(self)
    SetTextColor(Widget(self,"Txt_SoulCost"),"#79512C")
    SetTextColor(Widget(self,"Txt_MythPity"),"#A6481D")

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
            if widget._ModeTabsOpen then UI.Mode(widget,lockCount+1)
            else widget:SelectLockCount(lockCount) end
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
        if widget.AutoRun then UI.Stop(widget) elseif not widget.EntryPending then HideDialog(widget) end
    end)
    BindButton(self, "Btn_DlgConfirm", function(widget)
        widget:ConfirmPolish()
    end)

    self:SetPet(self._PetEntryTarget)
    self._PetEntryTarget=nil
end

function PetEntryUI:SetPet(pet)
    if self.EntryPending or self.DialogOpen then return end
    EndAuto(self,"切换宠物")
    self.AutoStatus=nil
    self.AutoFooter=nil
    self.AutoFooterToken=nil
    self.EntryAccent=nil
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
    UI.StopRedMotion(self)
    self.OverwriteAsk=nil
    EndAuto(self,"已关闭")
    self.AutoSwitch=nil
    self.EntryAction=nil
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
    EndAuto(widget,"已关闭")
    widget.AutoSwitch=nil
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
