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

local function ReadCoinBalance()
    if UGCCommoditySystem and UGCCommoditySystem.GetTicket then
        local ok, c = pcall(UGCCommoditySystem.GetTicket)
        if ok and tonumber(c) then
            return math.max(0, math.floor(tonumber(c)))
        end
    end
    return 0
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

function WBP_PetTempleMain:Construct()
    self._widgetCache = {}
    self:ClearBuyBusy()
    self:EnsureHudHidden()
    pcall(function() UIMotionKit.PlayPanelOpen(self, self) end)
    self:LuaInit()

    UGCEventSystem:AddListener("Phase2StateSynced", self.OnPhase2Synced, self)
    UGCEventSystem:AddListener("TempleUpgraded", self.OnTempleUpgraded, self)
    UGCEventSystem:AddListener("TemplePurchaseConfirmed", self.OnTemplePurchaseConfirmed, self)
    self:BindCommodityDelegate()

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
    if closeBtn and closeBtn.OnClicked then
        closeBtn.OnClicked:Add(self.OnCloseClicked, self)
    end
    for i = 1, PetTempleService.TEMPLE_COUNT do
        local idx = i
        local btn = ResolveWidget(self, "Btn_TempleBuy_" .. tostring(idx))
        if btn and btn.OnClicked then
            btn.OnClicked:Add(function()
                self:OnBuyTempleClicked(idx)
            end)
        end
    end
end

function WBP_PetTempleMain:OnPhase2Synced()
    self:ClearBuyBusy()
    self:RefreshAll()
end

function WBP_PetTempleMain:OnTempleUpgraded()
    self:ClearBuyBusy()
    self:RefreshAll()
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

    local btn = ResolveWidget(self, "Btn_TempleBuy_" .. tostring(tid))
    if btn then
        pcall(function() UIMotionKit.PlayButtonTap(self, btn, "temple-buy-" .. tostring(tid)) end)
    end

    ugcprint("【WBP_PetTempleMain+OnBuyTempleClicked】请求预检: templeId=" .. tostring(tid) .. ", nextTier=" .. tostring(nextTier))
    self._buyBusy = true
    self._buyBusyUntil = now + BUY_BUSY_TIMEOUT_SEC
    pcall(function()
        UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_RequestTempleBuyCheck", tid, nextTier)
    end)
end

function WBP_PetTempleMain:RefreshAll()
    local pc = GetLocalPC()
    local coinBalance = ReadCoinBalance()
    SafeSetText(ResolveWidget(self, "Text_CoinBalance"), string.format("当前绿洲币：%d", coinBalance))

    local summary = PetTempleService.BuildTempleSummary(pc)
    local levels = summary.levels

    SafeSetText(ResolveWidget(self, "Text_Sum_Gold"), string.format("1. 聚宝圣像：打工金币 +%d%%", summary.goldBonusPct))
    SafeSetText(ResolveWidget(self, "Text_Sum_Exp"), string.format("2. 启智圣像：打工经验 +%d%%", summary.expBonusPct))
    SafeSetText(ResolveWidget(self, "Text_Sum_Speed"), string.format("3. 时空沙漏：耗时下限 %.1fs%s", summary.workMinLimit, summary.critChancePct > 0 and " (+10%双倍暴击)" or ""))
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
    self:ClearBuyBusy()
    self:UnbindCommodityDelegate()
    pcall(function()
        FullScreenHudGuard.Exit(HUD_GUARD_TAG)
    end)
    if UIUtils.LoadedUIWidgets and UIUtils.LoadedUIWidgets["WBP_PetTemple"] == self then
        UIUtils.LoadedUIWidgets["WBP_PetTemple"] = nil
    end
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

function WBP_PetTempleMain:Destruct()
    self:ClearBuyBusy()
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
