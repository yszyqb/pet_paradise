---@class WBP_PetWheel_C:UUserWidget
---@field Bar_SsrPity UProgressBar
---@field Bar_UrPity UProgressBar
---@field Btn_Back UButton
---@field Btn_Close UButton
---@field Btn_CloseResult UButton
---@field Btn_SandBar UButton
---@field Btn_SandBuy_1 UButton
---@field Btn_SandBuy_2 UButton
---@field Btn_SandBuy_3 UButton
---@field Btn_SandBuy_4 UButton
---@field Btn_SkipAnim UButton
---@field Btn_SpinOne UButton
---@field Btn_SpinTen UButton
---@field Btn_TabPool UButton
---@field Btn_TabRules UButton
---@field Btn_TabSandShop UButton
---@field Content_SandShop UCanvasPanel
---@field Image_DailyBadge UImage
---@field Image_GachaMachineAnim UImage
---@field Image_GachaMachineIdle UImage
---@field Image_MainBg UImage
---@field Image_PityTipBg UImage
---@field Image_ResBg UImage
---@field Image_ResMask UImage
---@field Image_ResTitleBanner UImage
---@field Image_RightBody UImage
---@field Image_RightHeader UImage
---@field Image_RulesBg UImage
---@field Image_SandIcon UImage
---@field Image_TicketBarBg UImage
---@field Image_TicketIcon UImage
---@field MainPanel UCanvasPanel
---@field Panel_PoolPage UCanvasPanel
---@field Panel_ResultPopup UCanvasPanel
---@field Panel_RulesPage UCanvasPanel
---@field Panel_SandShopPage UCanvasPanel
---@field ResBg_1 UImage
---@field ResBg_2 UImage
---@field ResBg_3 UImage
---@field ResBg_4 UImage
---@field ResBg_5 UImage
---@field ResBg_6 UImage
---@field ResBg_7 UImage
---@field ResBg_8 UImage
---@field ResBg_9 UImage
---@field ResBg_10 UImage
---@field ResText_1 UTextBlock
---@field ResText_2 UTextBlock
---@field ResText_3 UTextBlock
---@field ResText_4 UTextBlock
---@field ResText_5 UTextBlock
---@field ResText_6 UTextBlock
---@field ResText_7 UTextBlock
---@field ResText_8 UTextBlock
---@field ResText_9 UTextBlock
---@field ResText_10 UTextBlock
---@field SandBg_1 UImage
---@field SandBg_2 UImage
---@field SandBg_3 UImage
---@field SandBg_4 UImage
---@field SandBtnText_1 UTextBlock
---@field SandBtnText_2 UTextBlock
---@field SandBtnText_3 UTextBlock
---@field SandBtnText_4 UTextBlock
---@field SandDesc_1 UTextBlock
---@field SandDesc_2 UTextBlock
---@field SandDesc_3 UTextBlock
---@field SandDesc_4 UTextBlock
---@field SandIcon_1 UImage
---@field SandIcon_2 UImage
---@field SandIcon_3 UImage
---@field SandIcon_4 UImage
---@field SandLimit_1 UTextBlock
---@field SandLimit_2 UTextBlock
---@field SandLimit_3 UTextBlock
---@field SandLimit_4 UTextBlock
---@field SandTitle_1 UTextBlock
---@field SandTitle_2 UTextBlock
---@field SandTitle_3 UTextBlock
---@field SandTitle_4 UTextBlock
---@field ScrollBox_Rules UScrollBox
---@field ScrollBox_SandShop UScrollBox
---@field SizeBox_SandShopContent USizeBox
---@field SlotBg_1 UImage
---@field SlotBg_2 UImage
---@field SlotBg_3 UImage
---@field SlotBg_4 UImage
---@field SlotBg_5 UImage
---@field SlotBg_6 UImage
---@field SlotBg_7 UImage
---@field SlotBg_8 UImage
---@field SlotProb_1 UTextBlock
---@field SlotProb_2 UTextBlock
---@field SlotProb_3 UTextBlock
---@field SlotProb_4 UTextBlock
---@field SlotProb_5 UTextBlock
---@field SlotProb_6 UTextBlock
---@field SlotProb_7 UTextBlock
---@field SlotProb_8 UTextBlock
---@field SlotSub_1 UTextBlock
---@field SlotSub_2 UTextBlock
---@field SlotSub_3 UTextBlock
---@field SlotSub_4 UTextBlock
---@field SlotSub_5 UTextBlock
---@field SlotSub_6 UTextBlock
---@field SlotSub_7 UTextBlock
---@field SlotSub_8 UTextBlock
---@field SlotTitle_1 UTextBlock
---@field SlotTitle_2 UTextBlock
---@field SlotTitle_3 UTextBlock
---@field SlotTitle_4 UTextBlock
---@field SlotTitle_5 UTextBlock
---@field SlotTitle_6 UTextBlock
---@field SlotTitle_7 UTextBlock
---@field SlotTitle_8 UTextBlock
---@field Text_CenterPity UTextBlock
---@field Text_CloseResult UTextBlock
---@field Text_DailyBadge UTextBlock
---@field Text_ProbContent UTextBlock
---@field Text_ResultTitle UTextBlock
---@field Text_RightPanelTitle UTextBlock
---@field Text_SandBalance UTextBlock
---@field Text_SandShopHeader UTextBlock
---@field Text_SkipAnim UTextBlock
---@field Text_SpinOne UTextBlock
---@field Text_SpinTen UTextBlock
---@field Text_SsrPity UTextBlock
---@field Text_TabPool UTextBlock
---@field Text_TabRules UTextBlock
---@field Text_TabSandShop UTextBlock
---@field Text_UrPity UTextBlock
---@field Text_VoucherInfo UTextBlock
---@field Text_WheelStatus UTextBlock
--Edit Below--
local WBP_PetWheel = { bInitDoOnce = false }

local PetMasterConfig = require("Script.Common.PetMasterConfig")
local PetWheelService = require("Script.Common.PetWheelService")
local CommodityIconHelper = require("Script.Common.Utils.CommodityIconHelper")
local UGCEventSystem = require("Script.Common.Utils.UGCEventSystem")
local UIUtils = require("Script.Common.UI.UIUtils")
local UIMotionKit = require("Script.Common.UI.UIMotionKit")
local FullScreenHudGuard = require("Script.Common.UI.FullScreenHudGuard")
local CF_FWDRPC = require("Script.Blueprint.CF_FWDRPC")

-- 欧式暖金奶油槽位微调色（作用于 T_PetWheel_SlotCard 白底卡片，保持清晰文字对比度）
local SLOT_BASE_COLORS = {
    [1] = { R = 1.00, G = 0.90, B = 0.85, A = 1.00 }, -- UR 暖红珊瑚奶油
    [2] = { R = 1.00, G = 0.94, B = 0.80, A = 1.00 }, -- SSR 暖金奶油
    [3] = { R = 1.00, G = 1.00, B = 1.00, A = 1.00 },
    [4] = { R = 1.00, G = 1.00, B = 1.00, A = 1.00 },
    [5] = { R = 1.00, G = 1.00, B = 1.00, A = 1.00 },
    [6] = { R = 1.00, G = 1.00, B = 1.00, A = 1.00 },
    [7] = { R = 1.00, G = 1.00, B = 1.00, A = 1.00 },
    [8] = { R = 0.92, G = 0.98, B = 0.94, A = 1.00 }, -- 8 万能碎片 淡青绿奶油
}
local SLOT_HIGHLIGHT_COLOR = { R = 1.00, G = 0.78, B = 0.28, A = 1.00 }
local WHITE_TINT = { R = 1.0, G = 1.0, B = 1.0, A = 1.0 }

local GACHA_ANIM_MAT_REL = "Asset/TuPian/Wheel/MI_PetWheel_GachaAnim.MI_PetWheel_GachaAnim"
local TAB_TEX_ACTIVE_REL = "Asset/TuPian/Wheel/T_PetWheel_TabActive.T_PetWheel_TabActive"
local TAB_TEX_NORMAL_REL = "Asset/TuPian/Wheel/T_PetWheel_TabNormal.T_PetWheel_TabNormal"
local GACHA_ANIM_DURATION_SEC = 1.25 -- 与 MI_PetWheel_GachaAnim (X=4, Y=4, AotoSpeed=0.8) 周期匹配

local function IsWidgetAlive(widget)
    if widget == nil then
        return false
    end
    if type(widget) == "table" then
        return true
    end
    if UE and UE.IsValid then
        local ok, valid = pcall(UE.IsValid, widget)
        if ok then
            return valid == true
        end
    end
    if UGCObjectUtility and UGCObjectUtility.IsObjectValid then
        local ok, valid = pcall(UGCObjectUtility.IsObjectValid, widget)
        if ok then
            return valid == true
        end
    end
    return true
end

local function SafeSetText(widget, text)
    if widget and widget.SetText then
        pcall(function() widget:SetText(tostring(text or "")) end)
    end
end

local function SafeSetVisibility(widget, vis)
    if widget and widget.SetVisibility then
        pcall(function() widget:SetVisibility(vis) end)
    end
end

local function SafeSetColor(widget, rgba)
    if widget and widget.SetColorAndOpacity and type(rgba) == "table" then
        pcall(function() widget:SetColorAndOpacity(rgba) end)
    end
end

local function SetCenterPivot(widget)
    if not widget or not widget.SetRenderTransformPivot then
        return
    end
    local pv = nil
    if UGCMathUtility and UGCMathUtility.MakeVector2D then
        local ok, v = pcall(UGCMathUtility.MakeVector2D, 0.5, 0.5)
        if ok and v then pv = v end
    end
    pv = pv or { X = 0.5, Y = 0.5 }
    pcall(function() widget:SetRenderTransformPivot(pv) end)
end

local function FormatIntNumber(value)
    return tostring(math.max(0, math.floor((tonumber(value) or 0) + 0.5)))
end

local function GetVisEnum(name)
    if ESlateVisibility and ESlateVisibility[name] ~= nil then
        return ESlateVisibility[name]
    end
    if UE and UE.ESlateVisibility and UE.ESlateVisibility[name] ~= nil then
        return UE.ESlateVisibility[name]
    end
    local fallback = { Visible = 0, Collapsed = 1, Hidden = 2, HitTestInvisible = 3, SelfHitTestInvisible = 4 }
    return fallback[name]
end

local function GetLocalPC()
    if UGCGameSystem and UGCGameSystem.GetLocalPlayerController then
        local ok, pc = pcall(UGCGameSystem.GetLocalPlayerController)
        if ok then return pc end
    end
    return nil
end

local function LoadRelObject(relPath)
    if not UGCGameSystem or not UGCGameSystem.GetUGCResourcesFullPath or not UGCObjectUtility or not UGCObjectUtility.LoadObject then
        return nil
    end
    local ok, obj = pcall(function()
        local fullPath = UGCGameSystem.GetUGCResourcesFullPath(relPath)
        return UGCObjectUtility.LoadObject(fullPath)
    end)
    if ok and obj then
        return obj
    end
    return nil
end

--- 统一样式切换按钮四态纹理（保留 WhiteTint，避免改坏设计态边框材质）
local function ApplyButtonTexture(btn, tex)
    if not btn or not tex then
        return
    end
    pcall(function()
        if btn.WidgetStyle then
            local style = btn.WidgetStyle
            if style.Normal then style.Normal.ResourceObject = tex end
            if style.Hovered then style.Hovered.ResourceObject = tex end
            if style.Pressed then style.Pressed.ResourceObject = tex end
            if style.Disabled then style.Disabled.ResourceObject = tex end
            if btn.SetStyle then
                btn:SetStyle(style)
            end
        end
    end)
end

local function ReadTicketCounts(pc)
    -- 优先读服务端随 Phase2StateSynced 下发的权威券数（消除扣券同帧 RPC 到达时客户端背包 V2 复制滞后）
    if pc and type(pc._ClientTicketCounts) == "table" then
        return math.max(0, math.floor(tonumber(pc._ClientTicketCounts.single) or 0)),
               math.max(0, math.floor(tonumber(pc._ClientTicketCounts.ten) or 0))
    end
    if not pc or not UGCBackpackSystemV2 or not UGCBackpackSystemV2.GetItemCountV2 then
        return 0, 0
    end
    local ok1, c1 = pcall(UGCBackpackSystemV2.GetItemCountV2, pc, PetWheelService.ITEM_TICKET_SINGLE)
    local ok2, c2 = pcall(UGCBackpackSystemV2.GetItemCountV2, pc, PetWheelService.ITEM_TICKET_TEN)
    return (ok1 and math.max(0, math.floor(tonumber(c1) or 0)) or 0),
           (ok2 and math.max(0, math.floor(tonumber(c2) or 0)) or 0)
end

--- 控件双保险查找：优先蓝图生成变量 self[name]，缺失时兜底 self:GetWidgetFromName(name)
--- @param name string
--- @return userdata|table|nil
function WBP_PetWheel:GetW(name)
    if type(name) ~= "string" or name == "" then
        return nil
    end
    self._wCache = self._wCache or {}
    if self._wCache[name] then
        return self._wCache[name]
    end
    local direct = nil
    local ok, v = pcall(function() return self[name] end)
    if ok and v then
        direct = v
    elseif self.GetWidgetFromName then
        local okFind, found = pcall(self.GetWidgetFromName, self, name)
        if okFind and found then
            direct = found
        end
    end
    if direct then
        self._wCache[name] = direct
    end
    return direct
end

--- 预加载抽奖帧序列动画材质与页签切图
function WBP_PetWheel:PreloadVisualAssets()
    self._gachaAnimMaterial = LoadRelObject(GACHA_ANIM_MAT_REL)
    self._tabActiveTex = LoadRelObject(TAB_TEX_ACTIVE_REL)
    self._tabNormalTex = LoadRelObject(TAB_TEX_NORMAL_REL)

    local imgAnim = self:GetW("Image_GachaMachineAnim")
    if self._gachaAnimMaterial and imgAnim and imgAnim.SetBrushFromMaterial then
        pcall(function()
            imgAnim:SetBrushFromMaterial(self._gachaAnimMaterial)
            imgAnim:SetColorAndOpacity(WHITE_TINT)
        end)
    elseif not self._gachaAnimMaterial then
        ugcprint("【WBP_PetWheel+PreloadVisualAssets】提示: 动态预加载 MI_PetWheel_GachaAnim 未命中，将依赖蓝图设计态直绑材质")
    end
end

--- 切换扭蛋机动画展示态：playing=true 隐藏静止机身、显示帧动画材质；false 还原静止机身
function WBP_PetWheel:SetMachineAnimPlaying(playing)
    local imgAnim = self:GetW("Image_GachaMachineAnim")
    local imgIdle = self:GetW("Image_GachaMachineIdle")
    local showAnim = (playing == true) and (imgAnim ~= nil)
    if showAnim then
        if self._gachaAnimMaterial and imgAnim.SetBrushFromMaterial then
            pcall(function()
                imgAnim:SetBrushFromMaterial(self._gachaAnimMaterial)
                imgAnim:SetColorAndOpacity(WHITE_TINT)
            end)
        end
        SetCenterPivot(imgAnim)
        pcall(function() UIMotionKit.PlayScale(self, imgAnim, 1.0, "Bounce", "machine_start", nil, 0.94) end)
        ugcprint("【WBP_PetWheel+SetMachineAnimPlaying】切换播放扭蛋机帧动画")
    elseif self._wasMachinePlaying == true and imgIdle then
        SetCenterPivot(imgIdle)
        pcall(function() UIMotionKit.PlayScale(self, imgIdle, 1.0, "Fast", "machine_idle", nil, 0.97) end)
    end
    self._wasMachinePlaying = showAnim
    SafeSetVisibility(imgIdle, showAnim and GetVisEnum("Collapsed") or GetVisEnum("SelfHitTestInvisible"))
    SafeSetVisibility(imgAnim, showAnim and GetVisEnum("SelfHitTestInvisible") or GetVisEnum("Collapsed"))
end

--- 绑定轮盘界面全部 14 个交互按钮的悬停/按下/释放物理反馈动效
function WBP_PetWheel:BindAllButtonMotions()
    local function BindOne(btnName, hoverScale, pressScale)
        local btn = self:GetW(btnName)
        if btn then
            SetCenterPivot(btn)
            pcall(function()
                UIMotionKit.BindButton(self, btn, {
                    HoverScale = hoverScale,
                    PressScale = pressScale,
                    ExtraKey = btnName,
                })
            end)
        end
    end

    BindOne("Btn_SpinOne", 1.06, 0.93)
    BindOne("Btn_SpinTen", 1.06, 0.93)
    BindOne("Btn_CloseResult", 1.06, 0.93)
    BindOne("Btn_TabPool", 1.04, 0.95)
    BindOne("Btn_TabSandShop", 1.04, 0.95)
    BindOne("Btn_TabRules", 1.04, 0.95)
    BindOne("Btn_Back", 1.05, 0.94)
    BindOne("Btn_Close", 1.05, 0.94)
    BindOne("Btn_SandBar", 1.05, 0.94)
    BindOne("Btn_SkipAnim", 1.05, 0.94)
    for i = 1, 4 do
        BindOne("Btn_SandBuy_" .. tostring(i), 1.05, 0.94)
    end
end

--- 开屏入场动效编排：舞台轻弹、扭蛋机上浮淡入、双抽奖按钮与 8 格卡片错峰亮相
function WBP_PetWheel:PlayEntranceMotion()
    pcall(function() UIMotionKit.PlayPanelOpen(self, self, { StartScale = 0.94 }) end)

    local machine = self:GetW("Image_GachaMachineIdle")
    if machine then
        pcall(function()
            UIMotionKit.PlaySlide(self, machine, 0, 18, 0, 0, "Base")
            UIMotionKit.PlayFade(self, machine, 0, 1, "Base")
        end)
    end

    local spinBtns = {}
    local b1, b10 = self:GetW("Btn_SpinOne"), self:GetW("Btn_SpinTen")
    if b1 then spinBtns[#spinBtns + 1] = b1 end
    if b10 then spinBtns[#spinBtns + 1] = b10 end
    if #spinBtns > 0 then
        pcall(function() UIMotionKit.PlayListStagger(self, spinBtns, { EnterOffset = 14, StaggerStep = 0.05 }) end)
    end

    local slotBgs = {}
    for i = 1, 8 do
        local bg = self:GetW("SlotBg_" .. tostring(i))
        if bg then
            SetCenterPivot(bg)
            slotBgs[#slotBgs + 1] = bg
        end
    end
    if #slotBgs > 0 then
        pcall(function() UIMotionKit.PlayListStagger(self, slotBgs, { EnterOffset = 10, StaggerStep = 0.025 }) end)
    end
end

function WBP_PetWheel:Construct()
    self._skipAnim = false
    self._isSpinning = false
    self._spinBusy = false
    self._isClosing = false
    self._closingResult = false
    self._wasMachinePlaying = false
    self._lastHighlightSlot = nil
    self._lastDisplayedSand = nil
    self._dailyPulsePlayed = false
    self._currentTab = "pool"
    self._pendingAutoSpin = nil
    self._pendingHatches = {}
    self._animTimer = nil
    self._animFinishTimer = nil
    self._spinGuardTimer = nil
    self._wCache = {}

    -- 规则：全屏 UI 必须隐藏全部和平精英原生 UI
    FullScreenHudGuard.Enter("WBP_PetWheel")

    self:LuaInit()
    self:PreloadVisualAssets()
    self:SetMachineAnimPlaying(false)

    UGCEventSystem:AddListener("Phase2StateSynced", WBP_PetWheel.OnPhase2Synced, self)
    UGCEventSystem:AddListener("WheelVoucherPurchased", WBP_PetWheel.OnVoucherPurchased, self)
    UGCEventSystem:AddListener("WheelNeedPurchase", WBP_PetWheel.OnNeedPurchase, self)
    UGCEventSystem:AddListener("WheelSpinResult", WBP_PetWheel.OnSpinResultReceived, self)
    self:BindBackpackDelegates()

    self:BuildStaticTexts()
    self:SwitchTab("pool", true)
    self:RefreshAll()
    self:PlayEntranceMotion()

    local pc = GetLocalPC()
    if pc then
        pcall(function()
            UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_RequestPhase2Sync")
        end)
    end
    ugcprint("【WBP_PetWheel+Construct】初始化完毕，已隐藏原生HUD并启动入场动效")
end

function WBP_PetWheel:LuaInit()
    if self.bInitDoOnce then
        return
    end
    self.bInitDoOnce = true

    local function BindClick(btnName, cb)
        local btn = self:GetW(btnName)
        if btn and btn.OnClicked then
            btn.OnClicked:Add(cb)
        end
    end

    BindClick("Btn_Close", function() self:OnCloseClicked() end)
    BindClick("Btn_Back", function() self:OnBackClicked() end)
    BindClick("Btn_SandBar", function() self:SwitchTab("sand") end)
    BindClick("Btn_TabPool", function() self:SwitchTab("pool") end)
    BindClick("Btn_TabSandShop", function() self:SwitchTab("sand") end)
    BindClick("Btn_TabRules", function() self:SwitchTab("rules") end)
    BindClick("Btn_CloseResult", function() self:OnCloseResultPopup() end)
    BindClick("Btn_SkipAnim", function() self:OnToggleSkipAnim() end)
    BindClick("Btn_SpinOne", function() self:OnSpinClicked(1) end)
    BindClick("Btn_SpinTen", function() self:OnSpinClicked(10) end)

    for i = 1, 4 do
        local idx = i
        BindClick("Btn_SandBuy_" .. tostring(idx), function() self:OnSandBuyClicked(idx) end)
    end

    self:BindAllButtonMotions()
end

local SLOT_ITEM_SUB_DESC = {
    [3] = "高级词条洗练材料",
    [4] = "结算全宠2小时打工",
    [5] = "提升宠物等级与经验",
    [6] = "词条洗练锁槽道具",
    [7] = "转生减免30%等级消耗",
}

function WBP_PetWheel:BuildStaticTexts()
    -- 8 格奖池文案按 PetWheelService.WHEEL_SLOTS 与 Phase2CompatConfig 开关动态同步
    for _, slotCfg in ipairs(PetWheelService.WHEEL_SLOTS) do
        local idx = slotCfg.slot
        local subText = ""
        if slotCfg.kind == "pet_pool" then
            subText = (slotCfg.pool == "UR") and "50抽大保底必出" or "10抽小保底必出"
        elseif slotCfg.kind == "universal_shard" then
            subText = "直接进虚拟账本"
        else
            local resolved = PetWheelService.ResolveSlotRewardItems(slotCfg)
            local isFallback = false
            if #resolved > 1 or (#resolved == 1 and tonumber(resolved[1].itemId) ~= tonumber(slotCfg.itemId)) then
                isFallback = true
            end
            if isFallback then
                local parts = {}
                for _, r in ipairs(resolved) do
                    local shortName = string.gsub(tostring(r.name), "^等级", "")
                    parts[#parts + 1] = string.format("%s×%d", shortName, tonumber(r.count) or 1)
                end
                subText = table.concat(parts, "+")
            else
                subText = SLOT_ITEM_SUB_DESC[idx] or "直接放入背包"
            end
        end
        SafeSetText(self:GetW("SlotTitle_" .. tostring(idx)), string.format("[%d] %s", idx, slotCfg.title))
        SafeSetText(self:GetW("SlotProb_" .. tostring(idx)), slotCfg.probText)
        SafeSetText(self:GetW("SlotSub_" .. tostring(idx)), subText)
    end

    -- 合规概率公示文书（严格与服务端权重 10000 保持 100% 一致）
    local probLines = {
        "【随机玩法概率公示（S1 宠物抽奖轮盘）】",
        "1. 每抽必得「幸运星砂×10」，并从以下 8 格中按公示权重随机抽取 1 格（总权重 10,000）：",
    }
    for _, slotCfg in ipairs(PetWheelService.WHEEL_SLOTS) do
        probLines[#probLines + 1] = string.format("   • 格%d（%s）：权重 %d / 10,000（%s）",
            slotCfg.slot, slotCfg.title, slotCfg.weight, slotCfg.probText)
    end
    probLines[#probLines + 1] = "2. 池内细分概率（优先未拥有等权，全拥有后全池等权）："
    probLines[#probLines + 1] = "   • UR 池（赤焰祥麟 / 瑞雪天马）：各 50.00%"
    probLines[#probLines + 1] = "   • SSR 池（6 只 S1 新宠）：各 16.67%"
    probLines[#probLines + 1] = "3. 大小保底与跨期继承："
    probLines[#probLines + 1] = "   • 小保底：连续 9 抽未出 SSR/UR，第 10 抽必出 SSR 新宠。"
    probLines[#probLines + 1] = "   • 大保底：连续 49 抽未出 UR，第 50 抽必出 UR 至尊神兽并重置两项保底。"
    probLines[#probLines + 1] = "4. 重复转化：已拥有 SSR 转专属碎片×50 + 星砂×30；UR 转碎片×100 + 星砂×100。"
    SafeSetText(self:GetW("Text_ProbContent"), table.concat(probLines, "\n"))
end

function WBP_PetWheel:SwitchTab(tabName, isInitial)
    local prevTab = self._currentTab
    local t = tostring(tabName or "pool")
    if t ~= "sand" and t ~= "rules" then
        t = "pool"
    end
    self._currentTab = t

    local isPool = (t == "pool")
    local isSand = (t == "sand")
    local isRules = (t == "rules")

    local poolPage = self:GetW("Panel_PoolPage")
    local sandPage = self:GetW("Panel_SandShopPage")
    local rulesPage = self:GetW("Panel_RulesPage")

    SafeSetVisibility(poolPage, isPool and GetVisEnum("SelfHitTestInvisible") or GetVisEnum("Collapsed"))
    SafeSetVisibility(sandPage, isSand and GetVisEnum("SelfHitTestInvisible") or GetVisEnum("Collapsed"))
    SafeSetVisibility(rulesPage, isRules and GetVisEnum("SelfHitTestInvisible") or GetVisEnum("Collapsed"))

    local activeTex = self._tabActiveTex
    local normalTex = self._tabNormalTex
    local btnPool = self:GetW("Btn_TabPool")
    local btnSand = self:GetW("Btn_TabSandShop")
    local btnRules = self:GetW("Btn_TabRules")

    if activeTex and normalTex then
        ApplyButtonTexture(btnPool, isPool and activeTex or normalTex)
        ApplyButtonTexture(btnSand, isSand and activeTex or normalTex)
        ApplyButtonTexture(btnRules, isRules and activeTex or normalTex)
    end
    SafeSetColor(btnPool, WHITE_TINT)
    SafeSetColor(btnSand, WHITE_TINT)
    SafeSetColor(btnRules, WHITE_TINT)

    local titleWidget = self:GetW("Text_RightPanelTitle")
    if isPool then
        SafeSetText(titleWidget, "S1 宠物奖池")
    elseif isSand then
        SafeSetText(titleWidget, "幸运星砂商店")
        self:RefreshSandShop()
    else
        SafeSetText(titleWidget, "合规概率公示")
    end

    -- 页签切换轻柔上滑淡入过渡（非首次构造时触发）
    if not isInitial and prevTab ~= t then
        local targetPage = isPool and poolPage or (isSand and sandPage or rulesPage)
        if targetPage then
            pcall(function()
                UIMotionKit.PlayFade(self, targetPage, 0, 1, "Fast")
                UIMotionKit.PlaySlide(self, targetPage, 0, 10, 0, 0, "Fast")
            end)
        end
        if titleWidget then
            SetCenterPivot(titleWidget)
            pcall(function() UIMotionKit.PlayScale(self, titleWidget, 1.0, "Fast", "right_title", nil, 0.92) end)
        end
        if isSand then
            local sandBgs = {}
            for i = 1, 4 do
                local bg = self:GetW("SandBg_" .. tostring(i))
                if bg then sandBgs[#sandBgs + 1] = bg end
            end
            if #sandBgs > 0 then
                pcall(function() UIMotionKit.PlayListStagger(self, sandBgs, { EnterOffset = 10, StaggerStep = 0.035 }) end)
            end
        end
    end
    ugcprint("【WBP_PetWheel+SwitchTab】切换页签=" .. t)
end

function WBP_PetWheel:ResetSlotHighlights(activeSlot, isFinalHit)
    local prevSlot = self._lastHighlightSlot
    if prevSlot and prevSlot ~= activeSlot then
        local prevBg = self:GetW("SlotBg_" .. tostring(prevSlot))
        if prevBg then
            pcall(function() UIMotionKit.ResetWidgetRender(prevBg) end)
        end
    end
    for i = 1, 8 do
        local bg = self:GetW("SlotBg_" .. tostring(i))
        local col = (i == activeSlot) and SLOT_HIGHLIGHT_COLOR or SLOT_BASE_COLORS[i]
        SafeSetColor(bg, col)
    end
    self._lastHighlightSlot = activeSlot
    if activeSlot then
        local activeBg = self:GetW("SlotBg_" .. tostring(activeSlot))
        if activeBg then
            SetCenterPivot(activeBg)
            if isFinalHit then
                pcall(function() UIMotionKit.PlayScale(self, activeBg, 1.0, "Bounce", "slot_hit_" .. tostring(activeSlot), nil, 1.09) end)
            else
                pcall(function() UIMotionKit.PlayScale(self, activeBg, 1.0, "Instant", "slot_step_" .. tostring(activeSlot), nil, 1.04) end)
            end
        end
    end
end

function WBP_PetWheel:RefreshAll()
    local pc = GetLocalPC()
    local singleCnt, tenCnt = ReadTicketCounts(pc)
    SafeSetText(self:GetW("Text_VoucherInfo"), string.format("单:%d  十:%d", singleCnt, tenCnt))

    local state = pc and pc._Phase2State or nil
    local sync = pc and pc._Phase2SyncSnapshot or nil
    local wp = state and state.WheelPity or {}
    local sw = state and state.SoulWallet or {}

    local ssr = math.min(PetWheelService.SSR_PITY_MAX, math.max(0, math.floor(tonumber(wp.ssr) or 0)))
    local ur = math.min(PetWheelService.UR_PITY_MAX, math.max(0, math.floor(tonumber(wp.ur) or 0)))
    local sand = math.max(0, math.floor(tonumber(sw.LuckyStarSand) or 0))

    local sandWidget = self:GetW("Text_SandBalance")
    if self._lastDisplayedSand ~= nil and self._lastDisplayedSand ~= sand and sandWidget then
        SetCenterPivot(sandWidget)
        local okRoll = pcall(function()
            UIMotionKit.PlayNumberRoll(self, sandWidget, self._lastDisplayedSand, sand, {
                Duration = 0.30,
                Format = FormatIntNumber,
                EmphasisScale = 1.14,
            })
        end)
        if not okRoll then
            SafeSetText(sandWidget, tostring(sand))
        end
    else
        SafeSetText(sandWidget, tostring(sand))
    end
    self._lastDisplayedSand = sand
    SafeSetText(self:GetW("Text_SsrPity"), string.format("SSR小保底：%d/10（差%d抽）", ssr, 10 - ssr))
    SafeSetText(self:GetW("Text_UrPity"), string.format("UR大保底：%d/50（差%d抽）", ur, 50 - ur))
    SafeSetText(self:GetW("Text_CenterPity"), string.format("再抽 %d 必出SSR｜再抽 %d 必出UR", 10 - ssr, 50 - ur))
    local barSsr = self:GetW("Bar_SsrPity")
    if barSsr and barSsr.SetPercent then
        pcall(function() barSsr:SetPercent(ssr / 10.0) end)
    end
    local barUr = self:GetW("Bar_UrPity")
    if barUr and barUr.SetPercent then
        pcall(function() barUr:SetPercent(ur / 50.0) end)
    end

    local dailyAvailable = true
    if type(sync) == "table" and sync.dailyDiscountAvailable ~= nil then
        dailyAvailable = sync.dailyDiscountAvailable == true
    elseif state then
        dailyAvailable = PetWheelService.IsDailyDiscountAvailable(state)
    end
    self._dailyAvailable = dailyAvailable

    local vp = PetWheelService.VOUCHER_PRODUCTS or {}
    local dailyPrice = (vp[PetWheelService.PRODUCT_DAILY_SINGLE] and vp[PetWheelService.PRODUCT_DAILY_SINGLE].price) or 30
    local singlePrice = (vp[PetWheelService.PRODUCT_SINGLE] and vp[PetWheelService.PRODUCT_SINGLE].price) or 100
    local tenPrice = (vp[PetWheelService.PRODUCT_TEN] and vp[PetWheelService.PRODUCT_TEN].price) or 900

    -- 当无单抽券且每日首抽可用时，左下角显示「首抽 30币」朱红角标并播一次脉冲呼吸
    local showDailyBadge = dailyAvailable and (singleCnt <= 0)
    local badgeImg = self:GetW("Image_DailyBadge")
    local badgeTxt = self:GetW("Text_DailyBadge")
    SafeSetText(badgeTxt, string.format("首抽 %d币", dailyPrice))
    SafeSetVisibility(badgeImg, showDailyBadge and GetVisEnum("SelfHitTestInvisible") or GetVisEnum("Collapsed"))
    SafeSetVisibility(badgeTxt, showDailyBadge and GetVisEnum("SelfHitTestInvisible") or GetVisEnum("Collapsed"))
    if showDailyBadge and not self._dailyPulsePlayed and badgeImg then
        self._dailyPulsePlayed = true
        SetCenterPivot(badgeImg)
        pcall(function()
            UIMotionKit.PlayAttention(self, badgeImg, { PeakScale = 1.12, RepeatCount = 3, ExtraKey = "daily_badge" })
        end)
    elseif not showDailyBadge then
        self._dailyPulsePlayed = false
    end

    if singleCnt >= 1 then
        SafeSetText(self:GetW("Text_SpinOne"), string.format("单抽\n消耗单抽券×1 (余%d)", singleCnt))
    elseif dailyAvailable then
        SafeSetText(self:GetW("Text_SpinOne"), string.format("单抽\n%d 绿洲币 (每日首抽)", dailyPrice))
    else
        SafeSetText(self:GetW("Text_SpinOne"), string.format("单抽\n%d 绿洲币", singlePrice))
    end

    if tenCnt >= 1 then
        SafeSetText(self:GetW("Text_SpinTen"), string.format("十连\n消耗十连券×1 (余%d)", tenCnt))
    elseif singleCnt >= 10 then
        SafeSetText(self:GetW("Text_SpinTen"), string.format("十连\n消耗单抽券×10 (余%d)", singleCnt))
    else
        SafeSetText(self:GetW("Text_SpinTen"), string.format("十连\n%d 绿洲币 (9折)", tenPrice))
    end

    SafeSetText(self:GetW("Text_SkipAnim"), self._skipAnim and "[√] 跳过抽奖动画" or "[ ] 跳过抽奖动画")
    self:RefreshSandShop()
end

function WBP_PetWheel:RefreshSandShop()
    local pc = GetLocalPC()
    local state = pc and pc._Phase2State or nil
    local wp = state and state.WheelPity or {}
    local sw = state and state.SoulWallet or {}
    local sand = math.max(0, math.floor(tonumber(sw.LuckyStarSand) or 0))
    local weeklyCounts = wp.sandWeeklyCounts or {}
    local periodCounts = wp.sandPeriodCounts or {}

    for i, item in ipairs(PetWheelService.SAND_SHOP_ITEMS) do
        local displayDesc = item.desc
        if item.kind == "phase3_item" then
            local resolved = PetMasterConfig.ResolveRewardItems(item.itemId, item.count)
            if #resolved > 0 then
                displayDesc = string.format("%s（实发 %s×%d）", item.desc, resolved[1].name, resolved[1].count)
            end
        end
        SafeSetText(self:GetW("SandTitle_" .. tostring(i)), string.format("%s (%d星砂)", item.name, item.costSand))
        SafeSetText(self:GetW("SandDesc_" .. tostring(i)), displayDesc)

        local limitText = "限购：不限购"
        local soldOut = false
        if item.limitType == "weekly" then
            local used = tonumber(weeklyCounts[item.id]) or 0
            limitText = string.format("本周限购：%d/%d（周一0点刷新）", used, item.limitCount)
            soldOut = used >= item.limitCount
        elseif item.limitType == "period" then
            local used = tonumber(periodCounts[item.id]) or 0
            limitText = string.format("每期限购：%d/%d", used, item.limitCount)
            soldOut = used >= item.limitCount
        end
        SafeSetText(self:GetW("SandLimit_" .. tostring(i)), limitText)

        local btn = self:GetW("Btn_SandBuy_" .. tostring(i))
        local btnTxt = self:GetW("SandBtnText_" .. tostring(i))
        if soldOut then
            SafeSetText(btnTxt, "已达限购")
            SafeSetColor(btn, { R = 0.65, G = 0.62, B = 0.58, A = 0.90 })
        elseif sand < item.costSand then
            SafeSetText(btnTxt, string.format("星砂不足(%d)", item.costSand))
            SafeSetColor(btn, { R = 0.88, G = 0.78, B = 0.74, A = 0.96 })
        else
            SafeSetText(btnTxt, string.format("兑换(%d)", item.costSand))
            SafeSetColor(btn, WHITE_TINT)
        end
    end
end

function WBP_PetWheel:BindBackpackDelegates()
    if self._bpDelegateBound then return end
    local pc = GetLocalPC()
    if not pc or not UGCBackpackSystemV2 or not UGCBackpackSystemV2.GetBackpackComponentV2 then return end
    local ok, bp = pcall(UGCBackpackSystemV2.GetBackpackComponentV2, pc)
    if not ok or not bp then return end
    self._bpComp = bp
    self._onBpChanged = function()
        if not IsWidgetAlive(self) or self._isClosing then return end
        local localPc = GetLocalPC()
        if localPc and UGCBackpackSystemV2 and UGCBackpackSystemV2.GetItemCountV2 then
            local ok1, c1 = pcall(UGCBackpackSystemV2.GetItemCountV2, localPc, PetWheelService.ITEM_TICKET_SINGLE)
            local ok2, c2 = pcall(UGCBackpackSystemV2.GetItemCountV2, localPc, PetWheelService.ITEM_TICKET_TEN)
            if ok1 and ok2 then
                localPc._ClientTicketCounts = {
                    single = math.max(0, math.floor(tonumber(c1) or 0)),
                    ten = math.max(0, math.floor(tonumber(c2) or 0)),
                }
            end
        end
        self:RefreshAll()
    end
    for _, dname in ipairs({ "ItemChangeDelegateV2", "ItemAddDelegateV2", "ItemRemoveDelegateV2" }) do
        pcall(function()
            local d = bp[dname]
            if d and d.Add then d:Add(self._onBpChanged, self) end
        end)
    end
    self._bpDelegateBound = true
end

function WBP_PetWheel:UnbindBackpackDelegates()
    if not self._bpDelegateBound then return end
    self._bpDelegateBound = false
    local bp, cb = self._bpComp, self._onBpChanged
    self._bpComp, self._onBpChanged = nil, nil
    if bp and cb then
        for _, dname in ipairs({ "ItemChangeDelegateV2", "ItemAddDelegateV2", "ItemRemoveDelegateV2" }) do
            pcall(function()
                local d = bp[dname]
                if d and d.Remove then d:Remove(cb, self) end
            end)
        end
    end
end

function WBP_PetWheel:UnbindEventListeners()
    self:UnbindBackpackDelegates()
    UGCEventSystem:RemoveListener("Phase2StateSynced", WBP_PetWheel.OnPhase2Synced, self)
    UGCEventSystem:RemoveListener("WheelVoucherPurchased", WBP_PetWheel.OnVoucherPurchased, self)
    UGCEventSystem:RemoveListener("WheelNeedPurchase", WBP_PetWheel.OnNeedPurchase, self)
    UGCEventSystem:RemoveListener("WheelSpinResult", WBP_PetWheel.OnSpinResultReceived, self)
end

local function CleanupDeadWheelListeners(widget)
    UGCEventSystem:RemoveListener("Phase2StateSynced", WBP_PetWheel.OnPhase2Synced, widget)
    UGCEventSystem:RemoveListener("WheelVoucherPurchased", WBP_PetWheel.OnVoucherPurchased, widget)
    UGCEventSystem:RemoveListener("WheelNeedPurchase", WBP_PetWheel.OnNeedPurchase, widget)
    UGCEventSystem:RemoveListener("WheelSpinResult", WBP_PetWheel.OnSpinResultReceived, widget)
    if UIUtils.LoadedUIWidgets and UIUtils.LoadedUIWidgets["WBP_PetWheel"] == widget then
        UIUtils.LoadedUIWidgets["WBP_PetWheel"] = nil
    end
end

function WBP_PetWheel:OnPhase2Synced()
    if not IsWidgetAlive(self) then
        CleanupDeadWheelListeners(self)
        return
    end
    if self._isClosing then return end
    self:RefreshAll()
end

function WBP_PetWheel:OnToggleSkipAnim()
    self._skipAnim = not self._skipAnim
    SafeSetText(self:GetW("Text_SkipAnim"), self._skipAnim and "[√] 跳过抽奖动画" or "[ ] 跳过抽奖动画")
    ugcprint("【WBP_PetWheel+OnToggleSkipAnim】skipAnim=" .. tostring(self._skipAnim))
end

function WBP_PetWheel:ClearSpinGuardTimer()
    if self._spinGuardTimer and UGCGameSystem and UGCGameSystem.ClearTimer then
        pcall(UGCGameSystem.ClearTimer, self, self._spinGuardTimer)
        self._spinGuardTimer = nil
    end
end

function WBP_PetWheel:BeginSpinBusyGuard()
    self._spinBusy = true
    self:ClearSpinGuardTimer()
    if UGCGameSystem and UGCGameSystem.SetTimer then
        self._spinGuardTimer = UGCGameSystem.SetTimer(self, function()
            if not IsWidgetAlive(self) or self._isClosing then return end
            self._spinGuardTimer = nil
            if self._spinBusy then
                self._spinBusy = false
                SafeSetText(self:GetW("Text_WheelStatus"), "抽奖响应超时，请稍后重试")
                ugcprint("【WBP_PetWheel+BeginSpinBusyGuard】6秒等待超时，自动解锁 _spinBusy")
            end
        end, 6.0, false)
    end
end

function WBP_PetWheel:TriggerBuyVoucher(productId, drawCountAfter)
    local spec = PetWheelService.VOUCHER_PRODUCTS[productId]
    if not spec then return end
    self._pendingAutoSpin = {
        productId = productId,
        itemId = spec.itemId,
        drawCount = drawCountAfter,
    }
    SafeSetText(self:GetW("Text_WheelStatus"), string.format("正在拉起【%s】(%d 绿洲币)，付款到账后将自动抽奖…", spec.name, spec.price))
    ugcprint(string.format("【WBP_PetWheel+TriggerBuyVoucher】拉起购券 ProductID=%s, DrawAfter=%s", tostring(productId), tostring(drawCountAfter)))
    CommodityIconHelper.Buy(productId, spec.icon, spec.desc, 1, "PetWheelVoucher")
end

function WBP_PetWheel:OnSpinClicked(drawCount)
    ugcprint("【WBP_PetWheel+OnSpinClicked】点击抽奖 drawCount=" .. tostring(drawCount) .. ", isSpinning=" .. tostring(self._isSpinning) .. ", spinBusy=" .. tostring(self._spinBusy))
    if self._isSpinning or self._spinBusy then return end
    local pc = GetLocalPC()
    if not pc then return end
    local singleCnt, tenCnt = ReadTicketCounts(pc)

    if drawCount == 1 then
        if singleCnt >= 1 then
            self:BeginSpinBusyGuard()
            SafeSetText(self:GetW("Text_WheelStatus"), "消耗单抽券 ×1，正在抽取…")
            UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_SpinPetWheel", 1)
            return
        end
        local pid = self._dailyAvailable and PetWheelService.PRODUCT_DAILY_SINGLE or PetWheelService.PRODUCT_SINGLE
        self:TriggerBuyVoucher(pid, 1)
    elseif drawCount == 10 then
        if tenCnt >= 1 or singleCnt >= 10 then
            self:BeginSpinBusyGuard()
            SafeSetText(self:GetW("Text_WheelStatus"), "消耗抽奖券执行十连抽，正在抽取…")
            UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_SpinPetWheel", 10)
            return
        end
        self:TriggerBuyVoucher(PetWheelService.PRODUCT_TEN, 10)
    end
end

function WBP_PetWheel:OnVoucherPurchased(evt)
    if not IsWidgetAlive(self) then
        CleanupDeadWheelListeners(self)
        return
    end
    if self._isClosing then return end
    ugcprint("【WBP_PetWheel+OnVoucherPurchased】收到购券回调 productId=" .. tostring(type(evt) == "table" and evt.productId or "nil") .. ", status=" .. tostring(type(evt) == "table" and evt.grantStatus or "nil"))
    self:RefreshAll()
    if type(evt) ~= "table" or type(self._pendingAutoSpin) ~= "table" then
        return
    end
    local pidMatched = (tonumber(evt.productId) == tonumber(self._pendingAutoSpin.productId))
    local itemMatched = (evt.itemId ~= nil and tonumber(evt.itemId) == tonumber(self._pendingAutoSpin.itemId))
    if not pidMatched and not itemMatched then
        return
    end
    local drawCount = self._pendingAutoSpin.drawCount
    self._pendingAutoSpin = nil
    if evt.grantStatus == "Granted" then
        local pc = GetLocalPC()
        if pc then
            self:BeginSpinBusyGuard()
            SafeSetText(self:GetW("Text_WheelStatus"), string.format("购券成功！正在自动发起 %d 连抽…", drawCount))
            UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_SpinPetWheel", drawCount)
        end
    else
        SafeSetText(self:GetW("Text_WheelStatus"), "购券已入待补发队列，请清理背包后重新打开领取。")
    end
end

function WBP_PetWheel:OnNeedPurchase(evt)
    if not IsWidgetAlive(self) then
        CleanupDeadWheelListeners(self)
        return
    end
    if self._isClosing then return end
    self._spinBusy = false
    self:ClearSpinGuardTimer()
    if type(evt) ~= "table" then return end
    self:TriggerBuyVoucher(evt.suggestedProductId, evt.drawCount)
end

function WBP_PetWheel:ClearAnimTimers()
    if self._animTimer and UGCGameSystem and UGCGameSystem.ClearTimer then
        pcall(UGCGameSystem.ClearTimer, self, self._animTimer)
        self._animTimer = nil
    end
    if self._animFinishTimer and UGCGameSystem and UGCGameSystem.ClearTimer then
        pcall(UGCGameSystem.ClearTimer, self, self._animFinishTimer)
        self._animFinishTimer = nil
    end
end

function WBP_PetWheel:OnSpinResultReceived(payload)
    if not IsWidgetAlive(self) then
        CleanupDeadWheelListeners(self)
        return
    end
    if self._isClosing then return end
    self._spinBusy = false
    self:ClearSpinGuardTimer()
    if type(payload) ~= "table" or type(payload.results) ~= "table" or #payload.results == 0 then
        return
    end
    ugcprint("【WBP_PetWheel+OnSpinResultReceived】收到抽奖结果, count=" .. tostring(#payload.results) .. ", skipAnim=" .. tostring(self._skipAnim))
    self._lastSpinPayload = payload
    self:RefreshAll()

    local results = payload.results
    local targetSlot = results[#results].slot or 1

    if self._skipAnim then
        self:SetMachineAnimPlaying(false)
        self:ResetSlotHighlights(targetSlot, true)
        self:ShowResultPopup(payload)
        return
    end

    self._isSpinning = true
    self:ClearAnimTimers()
    self:SetMachineAnimPlaying(true)
    SafeSetText(self:GetW("Text_WheelStatus"), "扭蛋机抽奖中，好运即将揭晓…")

    -- 右侧 8 格同步轻快跑马灯，与左侧 MI_PetWheel_GachaAnim (1.25s) 协调收束
    local totalTicks = 16
    local tickInterval = GACHA_ANIM_DURATION_SEC / totalTicks
    local step = 0
    if UGCGameSystem and UGCGameSystem.SetTimer then
        self._animTimer = UGCGameSystem.SetTimer(self, function()
            if not IsWidgetAlive(self) or self._isClosing then return end
            step = step + 1
            local isLast = (step >= totalTicks)
            local curSlot = (not isLast) and (((step - 1) % 8) + 1) or targetSlot
            self:ResetSlotHighlights(curSlot, isLast)
            if isLast then
                self:ClearAnimTimers()
                self._animFinishTimer = UGCGameSystem.SetTimer(self, function()
                    if not IsWidgetAlive(self) or self._isClosing then return end
                    self._animFinishTimer = nil
                    self._isSpinning = false
                    self:SetMachineAnimPlaying(false)
                    self:ResetSlotHighlights(targetSlot, true)
                    self:ShowResultPopup(payload)
                end, 0.22, false)
            end
        end, tickInterval, true)
    else
        self._isSpinning = false
        self:SetMachineAnimPlaying(false)
        self:ResetSlotHighlights(targetSlot, true)
        self:ShowResultPopup(payload)
    end
end

function WBP_PetWheel:ShowResultPopup(payload)
    local results = payload.results or {}
    local totalSand = 0
    local hatches = {}
    for _, r in ipairs(results) do
        totalSand = totalSand + (tonumber(r.baseSandGain) or 0) + (tonumber(r.bonusSandGain) or 0)
        if r.isNewPet and type(r.hatchInfo) == "table" then
            hatches[#hatches + 1] = r.hatchInfo
        end
    end
    self._pendingHatches = hatches
    self._closingResult = false
    self._resultPopupVisible = true

    local header = string.format("本次 %d 抽收获（幸运星砂×%d%s）",
        #results, totalSand, payload.queuedItemHint and " · 满包入待补发" or "")
    SafeSetText(self:GetW("Text_ResultTitle"), header)

    local resBgList = {}
    local rareCards = {}
    for i = 1, 10 do
        local bg = self:GetW("ResBg_" .. tostring(i))
        local txt = self:GetW("ResText_" .. tostring(i))
        local r = results[i]
        if r then
            SafeSetVisibility(bg, GetVisEnum("SelfHitTestInvisible"))
            SafeSetVisibility(txt, GetVisEnum("SelfHitTestInvisible"))
            local color = { R = 1.00, G = 1.00, B = 1.00, A = 1.00 }
            if r.rarity == "UR" then
                color = { R = 1.00, G = 0.88, B = 0.84, A = 1.00 }
            elseif r.rarity == "SSR" then
                color = { R = 1.00, G = 0.94, B = 0.78, A = 1.00 }
            end
            SafeSetColor(bg, color)
            if bg then
                SetCenterPivot(bg)
                resBgList[#resBgList + 1] = bg
                if r.rarity == "UR" or r.rarity == "SSR" then
                    rareCards[#rareCards + 1] = { idx = i, widget = bg }
                end
            end

            local line = (#results > 1)
                and string.format("%d. %s", i, tostring(r.title or ""))
                or tostring(r.title or "")
            if r.triggeredPity == "UR" then
                line = line .. " 【大保底】"
            elseif r.triggeredPity == "SSR" then
                line = line .. " 【小保底】"
            end
            if r.kind == "item" and type(r.grantedItems) == "table" and #r.grantedItems > 0 then
                local hasQueued = false
                for _, gi in ipairs(r.grantedItems) do
                    if gi.status == "Queued" or gi.status == "PartialQueued" then
                        hasQueued = true
                        break
                    end
                end
                if hasQueued then
                    line = line .. "（满包待补发）"
                end
            end
            SafeSetText(txt, line)
        else
            SafeSetVisibility(bg, GetVisEnum("Collapsed"))
            SafeSetVisibility(txt, GetVisEnum("Collapsed"))
        end
    end

    SafeSetText(self:GetW("Text_WheelStatus"), header)
    local popup = self:GetW("Panel_ResultPopup")
    SafeSetVisibility(popup, GetVisEnum("SelfHitTestInvisible"))
    if popup then
        pcall(function() UIMotionKit.PlayPanelOpen(self, popup, { StartScale = 0.88 }) end)
    end
    local banner = self:GetW("Image_ResTitleBanner")
    if banner then
        SetCenterPivot(banner)
        pcall(function() UIMotionKit.PlayScale(self, banner, 1.0, "Bounce", "res_banner", nil, 0.90) end)
    end
    if #results == 1 and resBgList[1] then
        pcall(function() UIMotionKit.PlayNodeUnlock(self, resBgList[1], { Overshoot = 1.12 }) end)
    elseif #resBgList > 1 then
        pcall(function() UIMotionKit.PlayListStagger(self, resBgList, { EnterOffset = 16, StaggerStep = 0.045 }) end)
    end
    for _, rare in ipairs(rareCards) do
        pcall(function()
            UIMotionKit.PlayAttention(self, rare.widget, {
                PeakScale = 1.06,
                RepeatCount = 2,
                ExtraKey = "rare_res_" .. tostring(rare.idx),
            })
        end)
    end
    ugcprint("【WBP_PetWheel+ShowResultPopup】展示抽奖结果弹窗与揭晓动效, items=" .. tostring(#results))
end

function WBP_PetWheel:OnCloseResultPopup()
    if self._closingResult or not self._resultPopupVisible then return end
    self._closingResult = true
    self._resultPopupVisible = false

    local done = false
    local function FinishClosePopup()
        if done then return end
        done = true
        self._closingResult = false
        SafeSetVisibility(self:GetW("Panel_ResultPopup"), GetVisEnum("Collapsed"))
        self:RefreshAll()
        local pc = GetLocalPC()
        if pc and type(self._pendingHatches) == "table" then
            for _, h in ipairs(self._pendingHatches) do
                CF_FWDRPC.ClientOpenChongWuChouQu(pc, h.modelName, h.petName, false)
            end
        end
        self._pendingHatches = {}
    end

    local popup = self:GetW("Panel_ResultPopup")
    if popup then
        local ok = pcall(function()
            UIMotionKit.PlayPanelClose(self, popup, { Duration = 0.16, OnFinished = FinishClosePopup })
        end)
        if not ok then
            FinishClosePopup()
        end
    else
        FinishClosePopup()
    end
end

function WBP_PetWheel:OnSandBuyClicked(idx)
    local item = PetWheelService.SAND_SHOP_ITEMS[idx]
    local pc = GetLocalPC()
    if not item or not pc then return end
    ugcprint("【WBP_PetWheel+OnSandBuyClicked】请求兑换 id=" .. tostring(item.id))
    UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_BuySandShopItem", item.id, 1)
end

function WBP_PetWheel:OnBackClicked()
    if self._currentTab ~= "pool" then
        self:SwitchTab("pool")
        return
    end
    self:OnCloseClicked()
end

function WBP_PetWheel:OnCloseClicked()
    if self._isClosing then return end
    self._isClosing = true
    self:UnbindEventListeners()
    self:ClearAnimTimers()
    self:ClearSpinGuardTimer()
    self:SetMachineAnimPlaying(false)

    local closedOnce = false
    local function FinishCloseWheel()
        if closedOnce then return end
        closedOnce = true
        self:UnbindEventListeners()
        if UIUtils.LoadedUIWidgets and UIUtils.LoadedUIWidgets["WBP_PetWheel"] == self then
            UIUtils.LoadedUIWidgets["WBP_PetWheel"] = nil
        end
        pcall(function() UIMotionKit.Release(self) end)
        FullScreenHudGuard.Exit("WBP_PetWheel")
        UGCWidgetManagerSystem.HideWidget(self)
        FullScreenHudGuard.ReturnToTask(self)
        UGCWidgetManagerSystem.DestroyWidget(self)
    end

    local ok = pcall(function()
        UIMotionKit.PlayPanelClose(self, self, { Duration = 0.16, OnFinished = FinishCloseWheel })
    end)
    if not ok then
        FinishCloseWheel()
    end
end

function WBP_PetWheel:Destruct()
    if not IsWidgetAlive(self) then
        CleanupDeadWheelListeners(self)
        return
    end
    self:ClearAnimTimers()
    self:ClearSpinGuardTimer()
    FullScreenHudGuard.Exit("WBP_PetWheel")
    FullScreenHudGuard.ReturnToTask(self)
    self:UnbindEventListeners()
    if UIUtils.LoadedUIWidgets and UIUtils.LoadedUIWidgets["WBP_PetWheel"] == self then
        UIUtils.LoadedUIWidgets["WBP_PetWheel"] = nil
    end
    pcall(function() UIMotionKit.Release(self) end)
end

return WBP_PetWheel
