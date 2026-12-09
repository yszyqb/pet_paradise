---@class WBP_PetDex_C:UUserWidget
--Edit Below--
--- 宠物图鉴收集系统界面：单宠图鉴 / 羁绊总览 / 里程碑三页签，服务端权威领奖，客户端只读 PetDexService 缓存渲染
local WBP_PetDex = { bInitDoOnce = false }

local PetMasterConfig = require("Script.Common.PetMasterConfig")
local PetProgressionCalc = require("Script.Common.Utils.PetProgressionCalc")
local PetDexService = require("Script.Common.Service.PetDexService")
local UIUtils = require("Script.Common.UI.UIUtils")
local UIMotionKit = require("Script.Common.UI.UIMotionKit")

local PET_COUNT = 30
local BOND_COUNT = 6
local MILE_COUNT = 15
local LISTENER_KEY = "WBP_PetDexView"
local CLAIM_LOCK_SECONDS = 1.0

local TAB_ACTIVE_TEX = "Asset/TuPian/PetDex/UI_PetDex_TabActive.UI_PetDex_TabActive"
local TAB_NORMAL_TEX = "Asset/TuPian/PetDex/UI_PetDex_TabNormal.UI_PetDex_TabNormal"

local RARITY_COLORS = {
    N_R = { R = 1.0, G = 1.0, B = 1.0, A = 1.0 },
    SR = { R = 0.86, G = 0.94, B = 1.0, A = 1.0 },
    SSR = { R = 0.95, G = 0.85, B = 1.0, A = 1.0 },
    UR = { R = 1.0, G = 0.92, B = 0.72, A = 1.0 },
}
local RARITY_LABELS = { N_R = "普通", SR = "稀有", SSR = "史诗", UR = "传说" }
local COLOR_WHITE = { R = 1, G = 1, B = 1, A = 1 }
local COLOR_CLAIMABLE = { R = 1.0, G = 1.0, B = 1.0, A = 1.0 }
local COLOR_LOCKED = { R = 0.55, G = 0.55, B = 0.55, A = 1.0 }
local COLOR_CLAIMED = { R = 0.65, G = 0.82, B = 0.65, A = 1.0 }
local COLOR_TAB_ON = { R = 1.0, G = 0.92, B = 0.55, A = 1.0 }
local COLOR_TAB_OFF = { R = 0.7, G = 0.7, B = 0.7, A = 1.0 }
local COLOR_TAB_TEXT_ON = { R = 1.0, G = 0.99, B = 0.94, A = 1.0 }
local COLOR_TAB_TEXT_OFF = { R = 0.35, G = 0.20, B = 0.09, A = 1.0 }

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

local function GetLocalPC()
    if UGCGameSystem and UGCGameSystem.GetLocalPlayerController then
        local ok, pc = pcall(UGCGameSystem.GetLocalPlayerController)
        if ok then
            return pc
        end
    end
    return nil
end

--- 装载图标贴图到 Image 并设置显示尺寸，失败时返回 false
local function SetImageTexture(image, resourcePath, width, height)
    if not image or type(resourcePath) ~= "string" or resourcePath == "" then
        return false
    end
    local ok = pcall(function()
        local fullPath = UGCGameSystem.GetUGCResourcesFullPath(resourcePath)
        local texture = fullPath and UGCObjectUtility.LoadObject(fullPath) or nil
        if not texture then
            error("texture nil")
        end
        image:SetBrushFromTexture(texture, true)
        local brush = image:GetBrush()
        if brush then
            brush.ImageSize = { X = width, Y = height }
            image:SetBrush(brush)
        end
    end)
    return ok
end

function WBP_PetDex:LuaInit()
    if self.bInitDoOnce then
        return
    end
    self.bInitDoOnce = true

    if self.Btn_Close and self.Btn_Close.OnClicked then
        self.Btn_Close.OnClicked:Add(self.OnCloseClicked, self)
    end
    for i = 1, 3 do
        local idx = i
        local hit = self["TabHit_" .. idx]
        if hit and hit.OnMouseButtonDownEvent then
            hit.OnMouseButtonDownEvent:Bind(function() self:SwitchTab(idx) end)
        end
    end
    for i = 1, PET_COUNT do
        local idx = i
        local hit = self["CardHit_" .. idx]
        if hit and hit.OnMouseButtonDownEvent then
            hit.OnMouseButtonDownEvent:Bind(function() self:OnCardClicked(idx) end)
        end
    end
    for i = 1, BOND_COUNT do
        local idx = i
        local hit = self["BondHit_" .. idx]
        if hit and hit.OnMouseButtonDownEvent then
            hit.OnMouseButtonDownEvent:Bind(function() self:OnBondClaimClicked(idx) end)
        end
    end
    for i = 1, MILE_COUNT do
        local idx = i
        local hit = self["MileHit_" .. idx]
        if hit and hit.OnMouseButtonDownEvent then
            hit.OnMouseButtonDownEvent:Bind(function() self:OnMilestoneClaimClicked(idx) end)
        end
    end
end

function WBP_PetDex:Construct()
    self._tab = 1
    self._selectedCard = nil
    self._claimLocked = false
    self._claimTimer = nil
    pcall(function() UIMotionKit.PlayPanelOpen(self, self) end)
    self:LuaInit()
    self:BuildStaticTexts()
    self:SwitchTab(1)

    PetDexService.RegisterClientListener(LISTENER_KEY, function()
        self:RefreshAll()
    end)
    self:RefreshAll()

    -- 缓存缺失时向服务端请求一次同步，列表由监听回调刷新
    if PetDexService.GetClientState() == nil then
        local pc = GetLocalPC()
        if pc then
            pcall(function()
                UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_RequestPhase2Sync")
            end)
        end
    end
end

--- 固定文案：羁绊名称、卡牌名称（来自 PetMasterConfig 30 宠总表）
function WBP_PetDex:BuildStaticTexts()
    for i, bond in ipairs(PetProgressionCalc.DEX_BONDS) do
        SafeSetText(self["BondName_" .. i], bond.name)
        local mech = PetDexService.BOND_MECHANIC_TEXTS[bond.key] or ""
        local rewardText = PetDexService.FormatRewardList(PetDexService.BOND_REWARDS[i])
        SafeSetText(self["BondDesc_" .. i], mech .. "\n首次集齐奖励：" .. rewardText)
    end
    for i = 1, PET_COUNT do
        local cfg = PetMasterConfig.Pets[i]
        if cfg then
            SafeSetText(self["CardName_" .. i], cfg.DisplayName or cfg.PetKey)
            SetImageTexture(self["CardIcon_" .. i], cfg.IconPath, 96, 94)
            SafeSetColor(self["CardFrame_" .. i], RARITY_COLORS[cfg.RarityGroup] or RARITY_COLORS.N_R)
        else
            SafeSetVisibility(self["CardFrame_" .. i], ESlateVisibility.Collapsed)
            SafeSetVisibility(self["CardIcon_" .. i], ESlateVisibility.Collapsed)
            SafeSetVisibility(self["CardName_" .. i], ESlateVisibility.Collapsed)
            SafeSetVisibility(self["CardDim_" .. i], ESlateVisibility.Collapsed)
            SafeSetVisibility(self["CardHit_" .. i], ESlateVisibility.Collapsed)
        end
    end
    for i, ms in ipairs(PetProgressionCalc.DEX_MILESTONES) do
        local rewardText = PetDexService.FormatRewardList(PetDexService.MILESTONE_REWARDS[i])
        local text = string.format("Lv.%d  积分≥%d  金币/经验+%d%%  礼盒伤害+%d%%  战力+%d\n奖励：%s",
            ms.lv, ms.score, math.floor(ms.gold * 100 + 0.5), math.floor(ms.boxDmg * 100 + 0.5), ms.cp, rewardText)
        SafeSetText(self["MileText_" .. i], text)
    end
end

function WBP_PetDex:SwitchTab(idx)
    self._tab = idx
    SafeSetVisibility(self.Panel_Pets, idx == 1 and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed)
    SafeSetVisibility(self.Panel_Bonds, idx == 2 and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed)
    SafeSetVisibility(self.Panel_Mile, idx == 3 and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed)
    for i = 1, 3 do
        local active = (i == idx)
        local texOk = SetImageTexture(self["Tab_" .. i], active and TAB_ACTIVE_TEX or TAB_NORMAL_TEX, 312, 84)
        if texOk then
            SafeSetColor(self["Tab_" .. i], COLOR_WHITE)
        else
            SafeSetColor(self["Tab_" .. i], active and COLOR_TAB_ON or COLOR_TAB_OFF)
        end
        SafeSetColor(self["TabText_" .. i], active and COLOR_TAB_TEXT_ON or COLOR_TAB_TEXT_OFF)
    end
end

--- 全量刷新：读取客户端缓存并更新所有页签与红点
function WBP_PetDex:RefreshAll()
    local state = PetDexService.GetClientState()
    if type(state) ~= "table" or type(state.PetDexUnlocked) ~= "table" then
        SafeSetText(self.Text_Progress, "图鉴数据同步中…")
        SafeSetText(self.Text_Board, "正在从服务器同步图鉴数据，请稍候。")
        return
    end
    local dex = state.PetDexUnlocked
    local bonuses = PetProgressionCalc.ComputeDexBonuses(state)

    local unlocked = 0
    for i = 1, PET_COUNT do
        local cfg = PetMasterConfig.Pets[i]
        local rec = cfg and type(dex.pets) == "table" and dex.pets[cfg.PetKey] or nil
        local owned = type(rec) == "table" and rec.unlocked == true
        if owned then
            unlocked = unlocked + 1
        end
        SafeSetVisibility(self["CardDim_" .. i], owned and ESlateVisibility.Collapsed or ESlateVisibility.HitTestInvisible)
    end
    SafeSetText(self.Text_Progress, string.format("已点亮 %d/%d", unlocked, PET_COUNT))
    if self.Bar_Progress and self.Bar_Progress.SetPercent then
        pcall(function() self.Bar_Progress:SetPercent(unlocked / PET_COUNT) end)
    end

    self:RefreshBonds(dex, bonuses)
    self:RefreshMilestones(dex, bonuses)
    self:RefreshBoard(bonuses)
    if self._selectedCard then
        self:ShowDetail(self._selectedCard, dex)
    end

    local any, bondClaimable, mileClaimable = PetDexService.HasClaimableReward(state)
    SafeSetVisibility(self.TabDot_1, ESlateVisibility.Collapsed)
    SafeSetVisibility(self.TabDot_2, bondClaimable and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed)
    SafeSetVisibility(self.TabDot_3, mileClaimable and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed)
    self._anyClaimable = any
    self._claimLocked = false
end

local function CountOwned(dex, keys)
    local n = 0
    for _, k in ipairs(keys or {}) do
        local rec = dex.pets and dex.pets[k]
        if type(rec) == "table" and rec.unlocked == true then
            n = n + 1
        end
    end
    return n
end

function WBP_PetDex:RefreshBonds(dex, bonuses)
    for i, bond in ipairs(PetProgressionCalc.DEX_BONDS) do
        local active = bonuses.activeBonds[bond.key] == true
        local claimed = PetDexService.IsBitSet(dex.claimedBonds, i)
        local owned, need
        if bond.required then
            owned, need = CountOwned(dex, bond.required), #bond.required
        else
            owned = math.min(CountOwned(dex, bond.requiredAnyOf), bond.requiredMinCount or 1)
            need = bond.requiredMinCount or 1
        end
        SafeSetText(self["BondProg_" .. i], string.format("进度 %d/%d%s", owned, need, active and "（已激活）" or ""))
        local label, color
        if claimed then
            label, color = "已领取", COLOR_CLAIMED
        elseif active then
            label, color = "领取", COLOR_CLAIMABLE
        else
            label, color = "未达成", COLOR_LOCKED
        end
        SafeSetText(self["BondBtnText_" .. i], label)
        SafeSetColor(self["BondBtn_" .. i], color)
        SafeSetColor(self["BondName_" .. i], active and COLOR_TAB_ON or COLOR_WHITE)
    end
end

function WBP_PetDex:RefreshMilestones(dex, bonuses)
    for i, ms in ipairs(PetProgressionCalc.DEX_MILESTONES) do
        local reached = bonuses.totalScore >= ms.score
        local claimed = PetDexService.IsBitSet(dex.claimedMilestones, i)
        local label, color
        if claimed then
            label, color = "已领取", COLOR_CLAIMED
        elseif reached then
            label, color = "领取", COLOR_CLAIMABLE
        else
            label, color = "未达成", COLOR_LOCKED
        end
        SafeSetText(self["MileBtnText_" .. i], label)
        SafeSetColor(self["MileBtn_" .. i], color)
    end
end

function WBP_PetDex:RefreshBoard(bonuses)
    local activeCount = 0
    for _ in pairs(bonuses.activeBonds) do
        activeCount = activeCount + 1
    end
    local lines = {
        string.format("图鉴积分：%d", bonuses.totalScore),
        string.format("里程碑等级：%d/15", bonuses.milestoneLevel),
        string.format("激活羁绊：%d/6", activeCount),
        string.format("金币收益：+%.1f%%", bonuses.goldAdd * 100),
        string.format("经验收益：+%.1f%%", bonuses.expAdd * 100),
        string.format("礼盒伤害：+%.1f%%", bonuses.boxDmgAdd * 100),
        string.format("魅力加成：+%.1f%%", bonuses.charmAdd * 100),
        string.format("战力：+%d", bonuses.milestoneCP),
    }
    SafeSetText(self.Text_Board, table.concat(lines, "\n"))
end

function WBP_PetDex:OnCardClicked(idx)
    self._selectedCard = idx
    local state = PetDexService.GetClientState()
    self:ShowDetail(idx, state and state.PetDexUnlocked or nil)
end

function WBP_PetDex:ShowDetail(idx, dex)
    local cfg = PetMasterConfig.Pets[idx]
    if not cfg then
        return
    end
    local rec = dex and dex.pets and dex.pets[cfg.PetKey] or nil
    local owned = type(rec) == "table" and rec.unlocked == true
    local bondNames = {}
    for _, bondKey in ipairs(cfg.Bonds or {}) do
        for _, bond in ipairs(PetProgressionCalc.DEX_BONDS) do
            if bond.key == bondKey then
                bondNames[#bondNames + 1] = bond.name
            end
        end
    end
    local rarityLabel = RARITY_LABELS[cfg.RarityGroup] or tostring(cfg.RarityGroup)
    local line1 = string.format("%s  [%s]  %s", tostring(cfg.DisplayName), rarityLabel, owned and "已点亮" or "未获得")
    local line2 = owned
        and string.format("历史最高星级：%d★  历史最高转生：%d", tonumber(rec.maxStar) or 0, tonumber(rec.maxRebirth) or 0)
        or "获得该宠物后永久点亮，图鉴不会因宠物出售/消耗而消失"
    local line3 = "所属羁绊：" .. (#bondNames > 0 and table.concat(bondNames, "、") or "无")
    SafeSetText(self.Text_Detail, line1 .. "\n" .. line2 .. "\n" .. line3)
end

--- 领奖前统一防连点：1 秒内只发一次 RPC，状态回包（RefreshAll）会立即解锁
function WBP_PetDex:LockClaim()
    if self._claimLocked then
        return false
    end
    self._claimLocked = true
    local ok, handle = pcall(function()
        return UGCGameSystem.SetTimer(self, function() self._claimLocked = false end, CLAIM_LOCK_SECONDS, false)
    end)
    if ok then
        self._claimTimer = handle
    else
        self._claimLocked = false
    end
    return true
end

function WBP_PetDex:OnBondClaimClicked(idx)
    local state = PetDexService.GetClientState()
    if type(state) ~= "table" then
        return
    end
    local bonuses = PetProgressionCalc.ComputeDexBonuses(state)
    local bond = PetProgressionCalc.DEX_BONDS[idx]
    if not bond or bonuses.activeBonds[bond.key] ~= true or PetDexService.IsBitSet(state.PetDexUnlocked.claimedBonds, idx) then
        return
    end
    local pc = GetLocalPC()
    if pc and self:LockClaim() then
        pcall(function()
            UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_ClaimDexBondReward", idx)
        end)
    end
end

function WBP_PetDex:OnMilestoneClaimClicked(idx)
    local state = PetDexService.GetClientState()
    if type(state) ~= "table" then
        return
    end
    local bonuses = PetProgressionCalc.ComputeDexBonuses(state)
    local ms = PetProgressionCalc.DEX_MILESTONES[idx]
    if not ms or bonuses.totalScore < ms.score or PetDexService.IsBitSet(state.PetDexUnlocked.claimedMilestones, idx) then
        return
    end
    local pc = GetLocalPC()
    if pc and self:LockClaim() then
        pcall(function()
            UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_ClaimDexMilestone", idx)
        end)
    end
end

function WBP_PetDex:OnCloseClicked()
    UGCWidgetManagerSystem.HideWidget(self)
    UGCWidgetManagerSystem.DestroyWidget(self)
end

function WBP_PetDex:Destruct()
    PetDexService.UnregisterClientListener(LISTENER_KEY)
    if self._claimTimer then
        pcall(function() UGCGameSystem.ClearTimer(self, self._claimTimer) end)
        self._claimTimer = nil
    end
    if UIUtils.LoadedUIWidgets and UIUtils.LoadedUIWidgets["WBP_PetDex"] == self then
        UIUtils.LoadedUIWidgets["WBP_PetDex"] = nil
    end
    pcall(function() UIMotionKit.Release(self) end)
end

return WBP_PetDex
