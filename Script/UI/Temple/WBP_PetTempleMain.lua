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

function WBP_PetTempleMain:Construct()
    self._buyBusy = false
    pcall(function() UIMotionKit.PlayPanelOpen(self, self) end)
    self:LuaInit()

    UGCEventSystem:AddListener("Phase2StateSynced", self.OnPhase2Synced, self)
    UGCEventSystem:AddListener("TempleUpgraded", self.OnTempleUpgraded, self)
    UGCEventSystem:AddListener("TemplePurchaseConfirmed", self.OnTemplePurchaseConfirmed, self)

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

    if self.Btn_Close and self.Btn_Close.OnClicked then
        self.Btn_Close.OnClicked:Add(self.OnCloseClicked, self)
    end
    for i = 1, PetTempleService.TEMPLE_COUNT do
        local idx = i
        local btn = self["Btn_TempleBuy_" .. tostring(idx)]
        if btn and btn.OnClicked then
            btn.OnClicked:Add(function()
                self:OnBuyTempleClicked(idx)
            end)
        end
    end
end

function WBP_PetTempleMain:OnPhase2Synced()
    self._buyBusy = false
    self:RefreshAll()
end

function WBP_PetTempleMain:OnTempleUpgraded()
    self._buyBusy = false
    self:RefreshAll()
end

--- 收到服务端逐阶预检通过回执后拉起官方直购确认弹窗
function WBP_PetTempleMain:OnTemplePurchaseConfirmed(ev)
    self._buyBusy = false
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
    if self._buyBusy then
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

    local btn = self["Btn_TempleBuy_" .. tostring(tid)]
    if btn then
        pcall(function() UIMotionKit.PlayButtonTap(self, btn, "temple-buy-" .. tostring(tid)) end)
    end

    self._buyBusy = true
    pcall(function()
        UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_RequestTempleBuyCheck", tid, nextTier)
    end)
end

function WBP_PetTempleMain:RefreshAll()
    local pc = GetLocalPC()
    local coinBalance = ReadCoinBalance()
    SafeSetText(self.Text_CoinBalance, string.format("当前绿洲币：%d", coinBalance))

    local summary = PetTempleService.BuildTempleSummary(pc)
    local levels = summary.levels

    SafeSetText(self.Text_Sum_Gold, string.format("1. 聚宝圣像：打工金币 +%d%%", summary.goldBonusPct))
    SafeSetText(self.Text_Sum_Exp, string.format("2. 启智圣像：打工经验 +%d%%", summary.expBonusPct))
    SafeSetText(self.Text_Sum_Speed, string.format("3. 时空沙漏：耗时下限 %.1fs%s", summary.workMinLimit, summary.critChancePct > 0 and " (+10%双倍暴击)" or ""))
    SafeSetText(self.Text_Sum_Combat, string.format("4. 战神图腾：魅力&礼盒伤 +%d%%", summary.combatBonusPct))
    SafeSetText(self.Text_Sum_Offline, string.format("5. 离线倍增：离线收益 %d%%%s", summary.offlineMulPct, summary.offlineDropUnlocked and " (+离线掉材料)" or ""))
    SafeSetText(self.Text_Sum_Nanny, summary.autoCarePermanent and "6. 永恒保姆：已永久激活\n   (在线锁满四维+完美+自动续派)" or "6. 永恒保姆：未激活\n   (300绿洲币永久买断)")

    for _, def in ipairs(PetTempleService.TEMPLE_DEFINITIONS) do
        local idx = def.id
        local sIdx = tostring(idx)
        local curLv = levels[idx] or 0
        local isMax = curLv >= def.maxTier

        SafeSetText(self["Text_TempleName_" .. sIdx], def.name)
        if def.maxTier == 1 then
            SafeSetText(self["Text_TempleTier_" .. sIdx], isMax and "状态：已永久激活" or "状态：未激活 (买断制)")
        else
            SafeSetText(self["Text_TempleTier_" .. sIdx], string.format("当前阶数：%d / %d 阶", curLv, def.maxTier))
        end

        local curDesc = "当前效果：未激活（0阶）"
        if curLv > 0 and def.tiers[curLv] then
            curDesc = "当前效果：" .. tostring(def.tiers[curLv].label)
        end
        SafeSetText(self["Text_TempleCur_" .. sIdx], curDesc)

        local nextBtn = self["Btn_TempleBuy_" .. sIdx]
        local nextBtnText = self["Text_TempleBuy_" .. sIdx]
        local maxBadge = self["Img_MaxBadge_" .. sIdx]
        local maxBadgeText = self["Text_MaxBadge_" .. sIdx]

        if isMax then
            SafeSetText(self["Text_TempleNext_" .. sIdx], "已全部解锁最高阶永久特权！")
            SafeSetVisibility(nextBtn, ESlateVisibility.Collapsed)
            SafeSetOpacity(nextBtn, 0.0)
            SafeSetVisibility(maxBadge, ESlateVisibility.HitTestInvisible)
            SafeSetOpacity(maxBadge, 1.0)
            SafeSetVisibility(maxBadgeText, ESlateVisibility.HitTestInvisible)
            SafeSetOpacity(maxBadgeText, 1.0)
            SafeSetText(maxBadgeText, "★ 已满阶 ★")
        else
            local nextCfg = def.tiers[curLv + 1]
            if def.maxTier == 1 then
                SafeSetText(self["Text_TempleNext_" .. sIdx], "效果：" .. tostring(def.shortDesc))
                SafeSetText(nextBtnText, string.format("%d 绿洲币 永久买断", nextCfg.price))
            else
                SafeSetText(self["Text_TempleNext_" .. sIdx], string.format("下一阶(%d阶)：%s", nextCfg.tier, nextCfg.label))
                SafeSetText(nextBtnText, string.format("%d 绿洲币 进阶%d阶", nextCfg.price, nextCfg.tier))
            end
            SafeSetVisibility(nextBtn, ESlateVisibility.Visible)
            SafeSetOpacity(nextBtn, 1.0)
            SafeSetVisibility(maxBadge, ESlateVisibility.Collapsed)
            SafeSetOpacity(maxBadge, 0.0)
            SafeSetVisibility(maxBadgeText, ESlateVisibility.Collapsed)
            SafeSetOpacity(maxBadgeText, 0.0)
        end
    end
end

function WBP_PetTempleMain:OnCloseClicked()
    if UIUtils.LoadedUIWidgets and UIUtils.LoadedUIWidgets["WBP_PetTemple"] == self then
        UIUtils.LoadedUIWidgets["WBP_PetTemple"] = nil
    end
    pcall(function() self:RemoveFromParent() end)
end

function WBP_PetTempleMain:Destruct()
    self._buyBusy = false
    UGCEventSystem:RemoveListener("Phase2StateSynced", self.OnPhase2Synced, self)
    UGCEventSystem:RemoveListener("TempleUpgraded", self.OnTempleUpgraded, self)
    UGCEventSystem:RemoveListener("TemplePurchaseConfirmed", self.OnTemplePurchaseConfirmed, self)
    UIMotionKit.Release(self)
    if UIUtils.LoadedUIWidgets and UIUtils.LoadedUIWidgets["WBP_PetTemple"] == self then
        UIUtils.LoadedUIWidgets["WBP_PetTemple"] = nil
    end
end

return WBP_PetTempleMain
