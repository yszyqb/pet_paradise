---@class WBP_PetSelectBox_C:UUserWidget
---@field Btn_CancelBox UButton
---@field Btn_CloseTop UButton
---@field Btn_ConfirmBox UButton
---@field Btn_Opt_1 UButton
---@field Btn_Opt_2 UButton
---@field Btn_Opt_3 UButton
---@field Btn_Opt_4 UButton
---@field Btn_Opt_5 UButton
---@field Btn_Opt_6 UButton
---@field Image_BoxHeader UImage
---@field Image_BoxIcon UImage
---@field Image_MainBg UImage
---@field Image_Mask UImage
---@field MainPanel UCanvasPanel
---@field OptText_1 UTextBlock
---@field OptText_2 UTextBlock
---@field OptText_3 UTextBlock
---@field OptText_4 UTextBlock
---@field OptText_5 UTextBlock
---@field OptText_6 UTextBlock
---@field Text_BoxTip UTextBlock
---@field Text_BoxTitle UTextBlock
---@field Text_CancelBox UTextBlock
---@field Text_ConfirmBox UTextBlock
---@field Text_SelectedPreview UTextBlock
--Edit Below--
local WBP_PetSelectBox = { bInitDoOnce = false }

local PetMasterConfig = require("Script.Common.PetMasterConfig")
local PetWheelService = require("Script.Common.PetWheelService")
local UGCEventSystem = require("Script.Common.Utils.UGCEventSystem")
local UIUtils = require("Script.Common.UI.UIUtils")
local UIMotionKit = require("Script.Common.UI.UIMotionKit")
local FullScreenHudGuard = require("Script.Common.UI.FullScreenHudGuard")
local CF_FWDRPC = require("Script.Blueprint.CF_FWDRPC")

-- 作用于带 T_PetWheel_SlotCard 贴图的按钮：保持 WhiteTint 或柔和暖金高光
local COLOR_DEFAULT  = { R = 1.00, G = 1.00, B = 1.00, A = 1.00 }
local COLOR_SELECTED = { R = 1.00, G = 0.80, B = 0.34, A = 1.00 }

local BOX_TEX_SSR = "Asset/TuPian/Wheel/T_Box_SSR.T_Box_SSR"
local BOX_TEX_UR  = "Asset/TuPian/Wheel/T_Box_UR.T_Box_UR"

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

--- 控件双保险查找（未 Construct 前严禁调 GetWidgetFromName，避免空 WidgetTree 触发原生崩溃）
function WBP_PetSelectBox:GetW(name)
    if type(name) ~= "string" or name == "" then
        return nil
    end
    if not self._isConstructed then
        ugcprint("【WBP_PetSelectBox+GetW】警告: 控件尚未 Construct，跳过查找控件 " .. tostring(name))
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

--- 设置自选箱道具 ID；仅在 Construct 完成后立即刷新，未挂载时延迟到 Construct 统一刷新
function WBP_PetSelectBox:SetBoxItemId(boxItemId)
    local resolvedId = tonumber(boxItemId) or PetWheelService.ITEM_BOX_SSR
    self._boxItemId = resolvedId
    self._selectedPetKey = nil
    if not self._isConstructed then
        ugcprint("【WBP_PetSelectBox+SetBoxItemId】延迟刷新: 尚未 Construct, BoxItemId=" .. tostring(resolvedId))
        return
    end
    ugcprint("【WBP_PetSelectBox+SetBoxItemId】立即刷新: BoxItemId=" .. tostring(resolvedId))
    self:RefreshCandidates()
end

function WBP_PetSelectBox:Construct()
    self._isConstructed = true
    self._boxItemId = tonumber(self._boxItemId) or PetWheelService.ITEM_BOX_SSR
    self._selectedPetKey = nil
    self._submitted = false
    self._isClosing = false
    self._candidateKeys = {}
    self._wCache = {}
    ugcprint("【WBP_PetSelectBox+Construct】入口: BoxItemId=" .. tostring(self._boxItemId) .. ", isConstructed=true")

    -- 规则：全屏/大弹窗打开期间保持原生和平 HUD 隐藏
    FullScreenHudGuard.Enter("WBP_PetSelectBox")

    self:LuaInit()

    UGCEventSystem:AddListener("Phase2StateSynced", self.RefreshCandidates, self)
    UGCEventSystem:AddListener("PetSelectBoxResult", self.OnSelectBoxResult, self)

    self:RefreshCandidates()
    pcall(function() UIMotionKit.PlayPanelOpen(self, self, { StartScale = 0.90 }) end)
    local visibleCards = {}
    for i = 1, 6 do
        if self._candidateKeys and self._candidateKeys[i] then
            local btn = self:GetW("Btn_Opt_" .. tostring(i))
            if btn then visibleCards[#visibleCards + 1] = btn end
        end
    end
    if #visibleCards > 0 then
        pcall(function() UIMotionKit.PlayListStagger(self, visibleCards, { EnterOffset = 12, StaggerStep = 0.04 }) end)
    end

    local pc = GetLocalPC()
    if pc then
        pcall(function()
            UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_RequestPhase2Sync")
        end)
    end
end

function WBP_PetSelectBox:LuaInit()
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

    for i = 1, 6 do
        local idx = i
        local btnName = "Btn_Opt_" .. tostring(idx)
        BindClick(btnName, function() self:OnOptionClicked(idx) end)
        local cardBtn = self:GetW(btnName)
        if cardBtn then
            SetCenterPivot(cardBtn)
            pcall(function()
                UIMotionKit.BindCard(self, cardBtn, {
                    HoverScale = 1.03,
                    PressScale = 0.96,
                    ExtraKey = "opt_card_" .. tostring(idx),
                })
            end)
        end
    end
    BindClick("Btn_ConfirmBox", function() self:OnConfirmClicked() end)
    BindClick("Btn_CancelBox", function() self:OnCancelClicked() end)
    BindClick("Btn_CloseTop", function() self:OnCancelClicked() end)

    for _, btnName in ipairs({ "Btn_ConfirmBox", "Btn_CancelBox", "Btn_CloseTop" }) do
        local b = self:GetW(btnName)
        if b then
            SetCenterPivot(b)
            pcall(function()
                UIMotionKit.BindButton(self, b, { HoverScale = 1.05, PressScale = 0.94, ExtraKey = btnName })
            end)
        end
    end
end

function WBP_PetSelectBox:RefreshCandidates()
    local isUR = (self._boxItemId == PetWheelService.ITEM_BOX_UR)
    local pool = isUR and PetWheelService.POOL_UR_S1 or PetWheelService.POOL_SSR_S1
    local dupShard = isUR and PetWheelService.DUPLICATE_UR_SHARD or PetWheelService.DUPLICATE_SSR_SHARD
    self._candidateKeys = pool

    SafeSetText(self:GetW("Text_BoxTitle"), isUR and "UR 至尊神兽自选箱（2选1）" or "SSR 新宠自选箱（6选1）")
    SafeSetText(self:GetW("Text_BoxTip"), string.format("未拥有：直接获得整宠并孵化｜已拥有：自动转化为专属星魂碎片×%d", dupShard))

    local imgBox = self:GetW("Image_BoxIcon")
    if imgBox and imgBox.SetBrushFromTexture and UGCGameSystem and UGCGameSystem.GetUGCResourcesFullPath and UGCObjectUtility and UGCObjectUtility.LoadObject then
        pcall(function()
            local texPath = UGCGameSystem.GetUGCResourcesFullPath(isUR and BOX_TEX_UR or BOX_TEX_SSR)
            local tex = UGCObjectUtility.LoadObject(texPath)
            if tex then
                imgBox:SetBrushFromTexture(tex, true)
            end
        end)
    end

    local pc = GetLocalPC()
    local ownedSet = PetWheelService.CollectOwnedPetKeys(pc)
    if pc and type(pc._ClientOwnedPetKeys) == "table" then
        for k, v in pairs(pc._ClientOwnedPetKeys) do
            if v then ownedSet[k] = true end
        end
    end
    self._ownedSet = ownedSet

    for i = 1, 6 do
        local btn = self:GetW("Btn_Opt_" .. tostring(i))
        local txt = self:GetW("OptText_" .. tostring(i))
        local key = pool[i]
        if key then
            SafeSetVisibility(btn, GetVisEnum("Visible"))
            local cfg = PetMasterConfig.GetByPetKey(key)
            local name = cfg and cfg.DisplayName or key
            local passive = PetMasterConfig.FormatPassiveDescription(cfg)
            local owned = ownedSet[key] == true
            local statusTag = owned
                and string.format("【已拥有】转专属碎片×%d", dupShard)
                or "【未拥有】获得整宠"
            SafeSetText(txt, string.format("%s\n%s\n%s", name, statusTag, passive))
            SafeSetColor(btn, (self._selectedPetKey == key) and COLOR_SELECTED or COLOR_DEFAULT)
        else
            SafeSetVisibility(btn, GetVisEnum("Collapsed"))
        end
    end

    self:UpdateSelectedPreview()
end

function WBP_PetSelectBox:UpdateSelectedPreview()
    local preview = self:GetW("Text_SelectedPreview")
    if not self._selectedPetKey then
        SafeSetText(preview, "请点击上方卡片选择要兑换的宠物")
        return
    end
    local isUR = (self._boxItemId == PetWheelService.ITEM_BOX_UR)
    local dupShard = isUR and PetWheelService.DUPLICATE_UR_SHARD or PetWheelService.DUPLICATE_SSR_SHARD
    local cfg = PetMasterConfig.GetByPetKey(self._selectedPetKey)
    local name = cfg and cfg.DisplayName or self._selectedPetKey
    local owned = self._ownedSet and self._ownedSet[self._selectedPetKey] == true
    if owned then
        SafeSetText(preview, string.format("已选【%s】：您已拥有该宠，确认后将自动转化为专属星魂碎片×%d", name, dupShard))
    else
        SafeSetText(preview, string.format("已选【%s】：确认后将直接获得新宠物并播放孵化表现", name))
    end
end

function WBP_PetSelectBox:OnOptionClicked(idx)
    local key = self._candidateKeys and self._candidateKeys[idx]
    if not key then return end
    self._selectedPetKey = key
    for i = 1, 6 do
        local btn = self:GetW("Btn_Opt_" .. tostring(i))
        local k = self._candidateKeys[i]
        if k then
            SafeSetColor(btn, (k == key) and COLOR_SELECTED or COLOR_DEFAULT)
        end
    end
    local pickedBtn = self:GetW("Btn_Opt_" .. tostring(idx))
    if pickedBtn then
        SetCenterPivot(pickedBtn)
        pcall(function()
            UIMotionKit.PlayScale(self, pickedBtn, 1.0, "Bounce", "opt_pick_" .. tostring(idx), nil, 1.05)
        end)
    end
    self:UpdateSelectedPreview()
    local preview = self:GetW("Text_SelectedPreview")
    if preview then
        pcall(function() UIMotionKit.PlayFade(self, preview, 0.35, 1.0, "Fast") end)
    end
end

function WBP_PetSelectBox:OnConfirmClicked()
    if self._submitted then return end
    local pc = GetLocalPC()
    if not pc then return end
    if not self._selectedPetKey then
        CF_FWDRPC.ClientShowTiShi(pc, "请先选择一只宠物")
        return
    end
    self._submitted = true
    UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_OpenPetSelectBox", self._boxItemId, self._selectedPetKey)
end

function WBP_PetSelectBox:CloseWithMotion()
    if self._isClosing then return end
    self._isClosing = true

    local closedOnce = false
    local function FinishClose()
        if closedOnce then return end
        closedOnce = true
        pcall(function() UIMotionKit.Release(self) end)
        FullScreenHudGuard.Exit("WBP_PetSelectBox")
        UGCWidgetManagerSystem.HideWidget(self)
        UGCWidgetManagerSystem.DestroyWidget(self)
    end

    local ok = pcall(function()
        UIMotionKit.PlayPanelClose(self, self, { Duration = 0.16, OnFinished = FinishClose })
    end)
    if not ok then
        FinishClose()
    end
end

function WBP_PetSelectBox:OnSelectBoxResult(evt)
    if type(evt) == "table" and evt.ok then
        self:CloseWithMotion()
    else
        self._submitted = false
    end
end

function WBP_PetSelectBox:OnCancelClicked()
    self:CloseWithMotion()
end

function WBP_PetSelectBox:Destruct()
    self._isConstructed = false
    self._wCache = nil
    FullScreenHudGuard.Exit("WBP_PetSelectBox")
    UGCEventSystem:RemoveListener("Phase2StateSynced", self.RefreshCandidates, self)
    UGCEventSystem:RemoveListener("PetSelectBoxResult", self.OnSelectBoxResult, self)
    if UIUtils.LoadedUIWidgets and UIUtils.LoadedUIWidgets["WBP_PetSelectBox"] == self then
        UIUtils.LoadedUIWidgets["WBP_PetSelectBox"] = nil
    end
    pcall(function() UIMotionKit.Release(self) end)
end

return WBP_PetSelectBox
