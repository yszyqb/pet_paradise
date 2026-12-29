---@class WBP_PetTempleMain_C:UUserWidget
---@field Btn_Close UButton
---@field Btn_TempleBuy_1 UButton
---@field Btn_TempleBuy_2 UButton
---@field Btn_TempleBuy_3 UButton
---@field Btn_TempleBuy_4 UButton
---@field Btn_TempleBuy_5 UButton
---@field Btn_TempleBuy_6 UButton
---@field Img_Bg UImage
---@field Img_CardBg_1 UImage
---@field Img_CardBg_2 UImage
---@field Img_CardBg_3 UImage
---@field Img_CardBg_4 UImage
---@field Img_CardBg_5 UImage
---@field Img_CardBg_6 UImage
---@field Img_HeaderBar UImage
---@field Img_MaxBadge_1 UImage
---@field Img_MaxBadge_2 UImage
---@field Img_MaxBadge_3 UImage
---@field Img_MaxBadge_4 UImage
---@field Img_MaxBadge_5 UImage
---@field Img_MaxBadge_6 UImage
---@field Img_SummaryBg UImage
---@field Img_TempleIcon_1 UImage
---@field Img_TempleIcon_2 UImage
---@field Img_TempleIcon_3 UImage
---@field Img_TempleIcon_4 UImage
---@field Img_TempleIcon_5 UImage
---@field Img_TempleIcon_6 UImage
---@field Panel_Summary UCanvasPanel
---@field Panel_TempleCard_1 UCanvasPanel
---@field Panel_TempleCard_2 UCanvasPanel
---@field Panel_TempleCard_3 UCanvasPanel
---@field Panel_TempleCard_4 UCanvasPanel
---@field Panel_TempleCard_5 UCanvasPanel
---@field Panel_TempleCard_6 UCanvasPanel
---@field Text_CoinBalance UTextBlock
---@field Text_MaxBadge_1 UTextBlock
---@field Text_MaxBadge_2 UTextBlock
---@field Text_MaxBadge_3 UTextBlock
---@field Text_MaxBadge_4 UTextBlock
---@field Text_MaxBadge_5 UTextBlock
---@field Text_MaxBadge_6 UTextBlock
---@field Text_Sum_Combat UTextBlock
---@field Text_Sum_Exp UTextBlock
---@field Text_Sum_Gold UTextBlock
---@field Text_Sum_Nanny UTextBlock
---@field Text_Sum_Offline UTextBlock
---@field Text_Sum_Speed UTextBlock
---@field Text_Sum_Tip UTextBlock
---@field Text_SummaryHeader UTextBlock
---@field Text_TempleBuy_1 UTextBlock
---@field Text_TempleBuy_2 UTextBlock
---@field Text_TempleBuy_3 UTextBlock
---@field Text_TempleBuy_4 UTextBlock
---@field Text_TempleBuy_5 UTextBlock
---@field Text_TempleBuy_6 UTextBlock
---@field Text_TempleCur_1 UTextBlock
---@field Text_TempleCur_2 UTextBlock
---@field Text_TempleCur_3 UTextBlock
---@field Text_TempleCur_4 UTextBlock
---@field Text_TempleCur_5 UTextBlock
---@field Text_TempleCur_6 UTextBlock
---@field Text_TempleName_1 UTextBlock
---@field Text_TempleName_2 UTextBlock
---@field Text_TempleName_3 UTextBlock
---@field Text_TempleName_4 UTextBlock
---@field Text_TempleName_5 UTextBlock
---@field Text_TempleName_6 UTextBlock
---@field Text_TempleNext_1 UTextBlock
---@field Text_TempleNext_2 UTextBlock
---@field Text_TempleNext_3 UTextBlock
---@field Text_TempleNext_4 UTextBlock
---@field Text_TempleNext_5 UTextBlock
---@field Text_TempleNext_6 UTextBlock
---@field Text_TempleTier_1 UTextBlock
---@field Text_TempleTier_2 UTextBlock
---@field Text_TempleTier_3 UTextBlock
---@field Text_TempleTier_4 UTextBlock
---@field Text_TempleTier_5 UTextBlock
---@field Text_TempleTier_6 UTextBlock
---@field Text_Title UTextBlock
--Edit Below--
---@class WBP_PetTempleMain_C:UUserWidget
--- 神宠圣殿独立 UI：展示 6 座账号级永久圣殿阶梯、汇总永久加成，并支持逐阶永久限购直购（严格不可跳买）
local WBP_PetTempleMain = { bInitDoOnce = false }

local PetTempleService = require("Script.Common.PetTempleService")
local CommodityIconHelper = require("Script.Common.Utils.CommodityIconHelper")
local UGCEventSystem = require("Script.Common.Utils.UGCEventSystem")
local UIUtils = require("Script.Common.UI.UIUtils")
local UIMotionKit = require("Script.Common.UI.UIMotionKit")
local FullScreenHudGuard = require("Script.Common.UI.FullScreenHudGuard")

local HUD_GUARD_TAG = "WBP_PetTempleMain"
local BUY_BUSY_TIMEOUT_SEC = 2.5

local TEMPLE_SUMMARY_TEXT_KEYS = {
    [1] = "Text_Sum_Gold",
    [2] = "Text_Sum_Exp",
    [3] = "Text_Sum_Speed",
    [4] = "Text_Sum_Combat",
    [5] = "Text_Sum_Offline",
    [6] = "Text_Sum_Nanny",
}

local function ResolveWidget(self, name)
    if not self or not name then
        return nil
    end
    self._widgetCache = self._widgetCache or {}
    if self._widgetCache[name] then
        return self._widgetCache[name]
    end
    local w = self[name]
    if not w and self.GetWidgetFromName then
        local ok, found = pcall(function() return self:GetWidgetFromName(name) end)
        if ok and found then
            w = found
        end
    end
    if w then
        self._widgetCache[name] = w
    end
    return w
end

local function SafeNowSec()
    if os and os.clock then
        return os.clock()
    end
    return os.time()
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

local function SafeSetOpacity(widget, opacity)
    if widget and widget.SetRenderOpacity then
        pcall(function() widget:SetRenderOpacity(opacity) end)
    end
end

local function GetLocalPC()
    if UGCGameSystem and UGCGameSystem.GetLocalPlayerController then
        local ok, pc = pcall(UGCGameSystem.GetLocalPlayerController)
        if ok then return pc end
    end
    return nil
end

local function ReadCoinBalance(pc)
    if UGCCommoditySystem and UGCCommoditySystem.GetTicket then
        local pk = pc and pc.PlayerKey or nil
        if pk ~= nil then
            local okPk, cPk = pcall(UGCCommoditySystem.GetTicket, pk)
            if okPk and tonumber(cPk) then
                return math.max(0, math.floor(tonumber(cPk)))
            end
        end
        local ok, c = pcall(UGCCommoditySystem.GetTicket)
        if ok and tonumber(c) then
            return math.max(0, math.floor(tonumber(c)))
        end
    end
    return 0
end

function WBP_PetTempleMain:RefreshCoinBalance()
    if self._isClosing then return end
    local pc = GetLocalPC()
    local coinBalance = ReadCoinBalance(pc)
    local coinWidget = ResolveWidget(self, "Text_CoinBalance")
    local prevBalance = self._lastCoinBalance
    if prevBalance == coinBalance then
        return
    end
    self._lastCoinBalance = coinBalance
    if prevBalance ~= nil and coinWidget and UIMotionKit.PlayNumberRoll then
        local rollOk, rollGroup = pcall(function()
            return UIMotionKit.PlayNumberRoll(self, coinWidget, prevBalance, coinBalance, {
                Format = function(v)
                    return string.format("当前绿洲币：%d", math.floor(v + 0.5))
                end,
            })
        end)
        if not rollOk or not rollGroup then
            SafeSetText(coinWidget, string.format("当前绿洲币：%d", coinBalance))
        end
    else
        SafeSetText(coinWidget, string.format("当前绿洲币：%d", coinBalance))
    end
end

function WBP_PetTempleMain:ClearBalanceTimer()
    if self._balanceTimer and UGCGameSystem and UGCGameSystem.ClearTimer then
        pcall(UGCGameSystem.ClearTimer, self, self._balanceTimer)
    end
    self._balanceTimer = nil
end

function WBP_PetTempleMain:StartBalanceTimer()
    self:ClearBalanceTimer()
    if UGCGameSystem and UGCGameSystem.SetTimer then
        self._balanceTimer = UGCGameSystem.SetTimer(self, function()
            self:RefreshCoinBalance()
        end, 0.5, true)
    end
end

--- 确保和平精英原生 HUD 与底层入口栏隐藏（供首次构造及复用实例重开共用）
function WBP_PetTempleMain:EnsureHudHidden()
    pcall(function()
        FullScreenHudGuard.Enter(HUD_GUARD_TAG)
    end)
end

function WBP_PetTempleMain:ClearBuyBusy()
    self._buyBusy = false
    self._buyBusyUntil = 0
end

function WBP_PetTempleMain:OnCommodityBuyResult(bSucceeded, PlayerKey, CommodityID, Count, UID, ProductID)
    local pid = tonumber(ProductID) or 0
    local cid = tonumber(CommodityID) or 0
    if PetTempleService.GetProductSpec(pid, cid) ~= nil then
        self:ClearBuyBusy()
        self:RefreshAll()
        if bSucceeded then
            local pc = GetLocalPC()
            if pc then
                pcall(function()
                    UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_RequestPhase2Sync")
                end)
            end
        end
    end
end

function WBP_PetTempleMain:BindCommodityDelegate()
    if self._commodityDelegateBound then
        return
    end
    if UGCCommoditySystem and UGCCommoditySystem.BuyUGCCommodityResultDelegate and type(UGCCommoditySystem.BuyUGCCommodityResultDelegate.Add) == "function" then
        local ok = pcall(function()
            UGCCommoditySystem.BuyUGCCommodityResultDelegate:Add(self.OnCommodityBuyResult, self)
        end)
        if ok then
            self._commodityDelegateBound = true
        end
    end
end

function WBP_PetTempleMain:UnbindCommodityDelegate()
    if not self._commodityDelegateBound then
        return
    end
    self._commodityDelegateBound = false
    if UGCCommoditySystem and UGCCommoditySystem.BuyUGCCommodityResultDelegate and type(UGCCommoditySystem.BuyUGCCommodityResultDelegate.Remove) == "function" then
        pcall(function()
            UGCCommoditySystem.BuyUGCCommodityResultDelegate:Remove(self.OnCommodityBuyResult, self)
        end)
    end
end

function WBP_PetTempleMain:PlayEntranceMotion()
    self._isClosing = false
    pcall(function() UIMotionKit.PlayPanelOpen(self, self) end)
    local staggerTargets = {}
    local summaryPanel = ResolveWidget(self, "Panel_Summary")
    if summaryPanel then
        staggerTargets[#staggerTargets + 1] = summaryPanel
    end
    for i = 1, PetTempleService.TEMPLE_COUNT do
        local cardPanel = ResolveWidget(self, "Panel_TempleCard_" .. tostring(i))
        if cardPanel then
            staggerTargets[#staggerTargets + 1] = cardPanel
        end
    end
    if #staggerTargets > 0 and UIMotionKit.PlayListStagger then
        pcall(function()
            UIMotionKit.PlayListStagger(self, staggerTargets, { StaggerStep = 0.035, EnterOffset = 14 })
        end)
    end
end

function WBP_PetTempleMain:PlayTempleUpgradeEffect(templeId)
    local tid = math.floor(tonumber(templeId) or 0)
    if tid < 1 or tid > PetTempleService.TEMPLE_COUNT then
        return
    end
    local icon = ResolveWidget(self, "Img_TempleIcon_" .. tostring(tid))
    if icon and UIMotionKit.PlayNodeUnlock then
        pcall(function() UIMotionKit.PlayNodeUnlock(self, icon, { Overshoot = 1.18 }) end)
    end
    local sumKey = TEMPLE_SUMMARY_TEXT_KEYS[tid]
    local sumTxt = sumKey and ResolveWidget(self, sumKey) or nil
    if sumTxt and UIMotionKit.PlayScale then
        pcall(function()
            local scaleKey = "temple_sum_" .. tostring(tid)
            UIMotionKit.PlayScale(self, sumTxt, 1.08, "Fast", scaleKey, function()
                pcall(function()
                    UIMotionKit.PlayScale(self, sumTxt, 1.0, "Fast", scaleKey, nil, 1.08)
                end)
            end, 1.0)
        end)
    end
    local pc = GetLocalPC()
    local def = PetTempleService.TEMPLE_BY_ID[tid]
    local levels = PetTempleService.GetTempleLevels(pc)
    if def and (levels[tid] or 0) >= def.maxTier and UIMotionKit.PlayNodeUnlock then
        local maxBadge = ResolveWidget(self, "Img_MaxBadge_" .. tostring(tid))
        local maxBadgeText = ResolveWidget(self, "Text_MaxBadge_" .. tostring(tid))
        if maxBadge then
            pcall(function() UIMotionKit.PlayNodeUnlock(self, maxBadge, { Overshoot = 1.16 }) end)
        end
        if maxBadgeText then
            pcall(function() UIMotionKit.PlayNodeUnlock(self, maxBadgeText, { Overshoot = 1.16 }) end)
        end
    end
end

function WBP_PetTempleMain:Construct()
    self._widgetCache = {}
    self._lastCoinBalance = nil
    self._isClosing = false
    self:ClearBuyBusy()
    self:EnsureHudHidden()
    self:LuaInit()
    self:PlayEntranceMotion()

    UGCEventSystem:AddListener("Phase2StateSynced", self.OnPhase2Synced, self)
    UGCEventSystem:AddListener("TempleUpgraded", self.OnTempleUpgraded, self)
    UGCEventSystem:AddListener("TemplePurchaseConfirmed", self.OnTemplePurchaseConfirmed, self)
    self:BindCommodityDelegate()
    self:StartBalanceTimer()

    self:RefreshAll()
    local pc = GetLocalPC()
    if pc then
        pcall(function()
            UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_RequestPhase2Sync")
        end)
    end
end

function WBP_PetTempleMain:LuaInit()
    if self.bInitDoOnce then
        return
    end
    self.bInitDoOnce = true

    local closeBtn = ResolveWidget(self, "Btn_Close")
    if closeBtn then
        if UIMotionKit.BindButton then
            pcall(function() UIMotionKit.BindButton(self, closeBtn, { ExtraKey = "temple_close" }) end)
        end
        if closeBtn.OnClicked then
            closeBtn.OnClicked:Add(self.OnCloseClicked, self)
        end
    end
    for i = 1, PetTempleService.TEMPLE_COUNT do
        local idx = i
        local btn = ResolveWidget(self, "Btn_TempleBuy_" .. tostring(idx))
        if btn then
            if UIMotionKit.BindButton then
                pcall(function() UIMotionKit.BindButton(self, btn, { ExtraKey = "temple_buy_" .. tostring(idx) }) end)
            end
            if btn.OnClicked then
                btn.OnClicked:Add(function()
                    self:OnBuyTempleClicked(idx)
                end)
            end
        end
    end
end

function WBP_PetTempleMain:OnPhase2Synced()
    self:ClearBuyBusy()
    self:RefreshAll()
end

function WBP_PetTempleMain:OnTempleUpgraded(ev)
    self:ClearBuyBusy()
    self:RefreshAll()
    if type(ev) == "table" and tonumber(ev.templeId) then
        self:PlayTempleUpgradeEffect(ev.templeId)
    end
end

--- 收到服务端逐阶预检通过回执后拉起官方直购确认弹窗
function WBP_PetTempleMain:OnTemplePurchaseConfirmed(ev)
    self:ClearBuyBusy()
    if type(ev) ~= "table" then
        return
    end
    local pid = tonumber(ev.productId) or 0
    if pid <= 0 then
        return
    end
    if CommodityIconHelper and CommodityIconHelper.Buy then
        CommodityIconHelper.Buy(pid, ev.iconPath or "", ev.desc or "", 1)
    end
end

--- 玩家点击指定圣殿卡片的购买按钮（严格锁定只能请求 CurrentLevel + 1）
function WBP_PetTempleMain:OnBuyTempleClicked(templeId)
    local now = SafeNowSec()
    if self._buyBusy and now < (tonumber(self._buyBusyUntil) or 0) then
        return
    end
    local tid = math.floor(tonumber(templeId) or 0)
    local def = PetTempleService.TEMPLE_BY_ID[tid]
    if not def then
        return
    end
    local pc = GetLocalPC()
    if not pc then
        return
    end
    local levels = PetTempleService.GetTempleLevels(pc)
    local curLv = levels[tid] or 0
    if curLv >= def.maxTier then
        return
    end
    local nextTier = curLv + 1

    ugcprint("【WBP_PetTempleMain+OnBuyTempleClicked】请求预检: templeId=" .. tostring(tid) .. ", nextTier=" .. tostring(nextTier))
    -- 仅驱动独立圣殿图标轻缩放反馈，不与 BindButton 的按钮主体缩放键冲突
    local icon = ResolveWidget(self, "Img_TempleIcon_" .. tostring(tid))
    if icon and UIMotionKit.PlayScale then
        pcall(function()
            local iconKey = "temple_icon_tap_" .. tostring(tid)
            UIMotionKit.PlayScale(self, icon, 1.08, "Instant", iconKey, function()
                pcall(function() UIMotionKit.PlayScale(self, icon, 1.0, "Fast", iconKey, nil, 1.08) end)
            end, 1.0)
        end)
    end
    self._buyBusy = true
    self._buyBusyUntil = now + BUY_BUSY_TIMEOUT_SEC
    pcall(function()
        UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_RequestTempleBuyCheck", tid, nextTier)
    end)
end

function WBP_PetTempleMain:RefreshAll()
    local pc = GetLocalPC()
    self:RefreshCoinBalance()

    local summary = PetTempleService.BuildTempleSummary(pc)
    local levels = summary.levels

    SafeSetText(ResolveWidget(self, "Text_Sum_Gold"), string.format("1. 聚宝圣像：打工金币 +%d%%", summary.goldBonusPct))
    SafeSetText(ResolveWidget(self, "Text_Sum_Exp"), string.format("2. 启智圣像：打工经验 +%d%%", summary.expBonusPct))
    SafeSetText(ResolveWidget(self, "Text_Sum_Speed"), string.format("3. 时空沙漏：耗时 -%.1fs / 下限 %.1fs%s", summary.workTimeReduce or 0, summary.workMinLimit, summary.critChancePct > 0 and " (+10%双倍暴击)" or ""))
    SafeSetText(ResolveWidget(self, "Text_Sum_Combat"), string.format("4. 战神图腾：魅力&礼盒伤 +%d%%", summary.combatBonusPct))
    SafeSetText(ResolveWidget(self, "Text_Sum_Offline"), string.format("5. 离线倍增：离线收益 %d%%%s", summary.offlineMulPct, summary.offlineDropUnlocked and " (+离线掉材料)" or ""))
    SafeSetText(ResolveWidget(self, "Text_Sum_Nanny"), summary.autoCarePermanent and "6. 永恒保姆：已永久激活\n   (在线锁满四维+完美+自动续派)" or "6. 永恒保姆：未激活\n   (300绿洲币永久买断)")

    for _, def in ipairs(PetTempleService.TEMPLE_DEFINITIONS) do
        local idx = def.id
        local sIdx = tostring(idx)
        local curLv = levels[idx] or 0
        local isMax = curLv >= def.maxTier

        SafeSetText(ResolveWidget(self, "Text_TempleName_" .. sIdx), def.name)
        if def.maxTier == 1 then
            SafeSetText(ResolveWidget(self, "Text_TempleTier_" .. sIdx), isMax and "状态：已永久激活" or "状态：未激活 (买断制)")
        else
            SafeSetText(ResolveWidget(self, "Text_TempleTier_" .. sIdx), string.format("当前阶数：%d / %d 阶", curLv, def.maxTier))
        end

        local curDesc = "当前效果：未激活（0阶）"
        if curLv > 0 and def.tiers[curLv] then
            curDesc = "当前效果：" .. tostring(def.tiers[curLv].label)
        end
        SafeSetText(ResolveWidget(self, "Text_TempleCur_" .. sIdx), curDesc)

        local nextBtn = ResolveWidget(self, "Btn_TempleBuy_" .. sIdx)
        local nextBtnText = ResolveWidget(self, "Text_TempleBuy_" .. sIdx)
        local maxBadge = ResolveWidget(self, "Img_MaxBadge_" .. sIdx)
        local maxBadgeText = ResolveWidget(self, "Text_MaxBadge_" .. sIdx)

        if isMax then
            SafeSetText(ResolveWidget(self, "Text_TempleNext_" .. sIdx), "已全部解锁最高阶永久特权！")
            SafeSetVisibility(nextBtn, ESlateVisibility.Collapsed)
            SafeSetOpacity(nextBtn, 0.0)
            SafeSetVisibility(nextBtnText, ESlateVisibility.Collapsed)
            SafeSetOpacity(nextBtnText, 0.0)
            SafeSetVisibility(maxBadge, ESlateVisibility.HitTestInvisible)
            SafeSetOpacity(maxBadge, 1.0)
            SafeSetVisibility(maxBadgeText, ESlateVisibility.HitTestInvisible)
            SafeSetOpacity(maxBadgeText, 1.0)
            SafeSetText(maxBadgeText, "★ 已满阶 ★")
        else
            local nextCfg = def.tiers[curLv + 1]
            if def.maxTier == 1 then
                SafeSetText(ResolveWidget(self, "Text_TempleNext_" .. sIdx), "效果：" .. tostring(def.shortDesc))
                SafeSetText(nextBtnText, string.format("%d 绿洲币 永久买断", nextCfg.price))
            else
                SafeSetText(ResolveWidget(self, "Text_TempleNext_" .. sIdx), string.format("下一阶(%d阶)：%s", nextCfg.tier, nextCfg.label))
                SafeSetText(nextBtnText, string.format("%d 绿洲币 进阶%d阶", nextCfg.price, nextCfg.tier))
            end
            SafeSetVisibility(nextBtn, ESlateVisibility.Visible)
            SafeSetOpacity(nextBtn, 1.0)
            SafeSetVisibility(nextBtnText, ESlateVisibility.HitTestInvisible)
            SafeSetOpacity(nextBtnText, 1.0)
            SafeSetVisibility(maxBadge, ESlateVisibility.Collapsed)
            SafeSetOpacity(maxBadge, 0.0)
            SafeSetVisibility(maxBadgeText, ESlateVisibility.Collapsed)
            SafeSetOpacity(maxBadgeText, 0.0)
        end
    end
end

function WBP_PetTempleMain:OnCloseClicked()
    if self._isClosing then
        return
    end
    self._isClosing = true
    self:ClearBuyBusy()
    self:ClearBalanceTimer()
    self:UnbindCommodityDelegate()

    local finished = false
    local function FinishClose()
        if finished then
            return
        end
        finished = true
        pcall(function()
            FullScreenHudGuard.Exit(HUD_GUARD_TAG)
        end)
        if UIUtils.LoadedUIWidgets and UIUtils.LoadedUIWidgets["WBP_PetTemple"] == self then
            UIUtils.LoadedUIWidgets["WBP_PetTemple"] = nil
        end
        pcall(function() UIMotionKit.Release(self) end)
        pcall(function()
            if UGCWidgetManagerSystem and UGCWidgetManagerSystem.HideWidget then
                UGCWidgetManagerSystem.HideWidget(self)
            end
        end)
        pcall(function() self:RemoveFromParent() end)
        pcall(function()
            if UGCWidgetManagerSystem and UGCWidgetManagerSystem.DestroyWidget then
                UGCWidgetManagerSystem.DestroyWidget(self)
            end
        end)
    end

    local closeOk, closeGroup = pcall(function()
        if UIMotionKit and UIMotionKit.PlayPanelClose then
            return UIMotionKit.PlayPanelClose(self, self, { OnFinished = FinishClose })
        end
        return nil
    end)
    if not closeOk or (closeGroup == nil and not finished) then
        FinishClose()
    end
end

function WBP_PetTempleMain:Destruct()
    self._isClosing = false
    self:ClearBuyBusy()
    self:ClearBalanceTimer()
    self:UnbindCommodityDelegate()
    pcall(function()
        FullScreenHudGuard.Exit(HUD_GUARD_TAG)
    end)
    UGCEventSystem:RemoveListener("Phase2StateSynced", self.OnPhase2Synced, self)
    UGCEventSystem:RemoveListener("TempleUpgraded", self.OnTempleUpgraded, self)
    UGCEventSystem:RemoveListener("TemplePurchaseConfirmed", self.OnTemplePurchaseConfirmed, self)
    pcall(function() UIMotionKit.Release(self) end)
    if UIUtils.LoadedUIWidgets and UIUtils.LoadedUIWidgets["WBP_PetTemple"] == self then
        UIUtils.LoadedUIWidgets["WBP_PetTemple"] = nil
    end
end

return WBP_PetTempleMain
