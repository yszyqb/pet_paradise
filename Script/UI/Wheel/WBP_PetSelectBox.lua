---@class WBP_PetSelectBox_C:UUserWidget
--Edit Below--
local WBP_PetSelectBox = { bInitDoOnce = false }

local PetMasterConfig = require("Script.Common.PetMasterConfig")
local PetWheelService = require("Script.Common.PetWheelService")
local UGCEventSystem = require("Script.Common.Utils.UGCEventSystem")
local UIUtils = require("Script.Common.UI.UIUtils")
local UIMotionKit = require("Script.Common.UI.UIMotionKit")
local CF_FWDRPC = require("Script.Blueprint.CF_FWDRPC")

-- 欧式暖金奶油配色（与主抽奖界面保持一致）
local COLOR_DEFAULT  = { R = 0.97, G = 0.92, B = 0.80, A = 0.98 }
local COLOR_SELECTED = { R = 1.00, G = 0.78, B = 0.26, A = 1.00 }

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

local function SafeSetBtnBg(btn, rgba)
    if btn and btn.SetBackgroundColor and type(rgba) == "table" then
        pcall(function() btn:SetBackgroundColor(rgba) end)
    end
end

local function GetLocalPC()
    if UGCGameSystem and UGCGameSystem.GetLocalPlayerController then
        local ok, pc = pcall(UGCGameSystem.GetLocalPlayerController)
        if ok then return pc end
    end
    return nil
end

function WBP_PetSelectBox:SetBoxItemId(boxItemId)
    self._boxItemId = tonumber(boxItemId) or PetWheelService.ITEM_BOX_SSR
    self._selectedPetKey = nil
    self:RefreshCandidates()
end

function WBP_PetSelectBox:Construct()
    self._boxItemId = self._boxItemId or PetWheelService.ITEM_BOX_SSR
    self._selectedPetKey = nil
    self._submitted = false
    self._candidateKeys = {}

    pcall(function() UIMotionKit.PlayPanelOpen(self, self) end)
    self:LuaInit()

    UGCEventSystem:AddListener("Phase2StateSynced", self.RefreshCandidates, self)
    UGCEventSystem:AddListener("PetSelectBoxResult", self.OnSelectBoxResult, self)

    self:RefreshCandidates()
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

    for i = 1, 6 do
        local idx = i
        local btn = self["Btn_Opt_" .. tostring(idx)]
        if btn and btn.OnClicked then
            btn.OnClicked:Add(function() self:OnOptionClicked(idx) end)
        end
    end
    if self.Btn_ConfirmBox and self.Btn_ConfirmBox.OnClicked then
        self.Btn_ConfirmBox.OnClicked:Add(self.OnConfirmClicked, self)
    end
    if self.Btn_CancelBox and self.Btn_CancelBox.OnClicked then
        self.Btn_CancelBox.OnClicked:Add(self.OnCancelClicked, self)
    end
    if self.Btn_CloseTop and self.Btn_CloseTop.OnClicked then
        self.Btn_CloseTop.OnClicked:Add(self.OnCancelClicked, self)
    end
end

function WBP_PetSelectBox:RefreshCandidates()
    local isUR = (self._boxItemId == PetWheelService.ITEM_BOX_UR)
    local pool = isUR and PetWheelService.POOL_UR_S1 or PetWheelService.POOL_SSR_S1
    local dupShard = isUR and PetWheelService.DUPLICATE_UR_SHARD or PetWheelService.DUPLICATE_SSR_SHARD
    self._candidateKeys = pool

    SafeSetText(self.Text_BoxTitle, isUR and "UR 至尊神兽自选箱（2选1）" or "SSR 新宠自选箱（6选1）")
    SafeSetText(self.Text_BoxTip, string.format("未拥有：直接获得整宠并孵化｜已拥有：自动转化为专属星魂碎片×%d", dupShard))

    if self.Image_BoxIcon and self.Image_BoxIcon.SetBrushFromTexture and UGCGameSystem and UGCGameSystem.GetUGCResourcesFullPath and UGCObjectUtility and UGCObjectUtility.LoadObject then
        pcall(function()
            local texPath = UGCGameSystem.GetUGCResourcesFullPath(isUR and BOX_TEX_UR or BOX_TEX_SSR)
            local tex = UGCObjectUtility.LoadObject(texPath)
            if tex then
                self.Image_BoxIcon:SetBrushFromTexture(tex, true)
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
        local btn = self["Btn_Opt_" .. tostring(i)]
        local txt = self["OptText_" .. tostring(i)]
        local key = pool[i]
        if key then
            SafeSetVisibility(btn, ESlateVisibility.Visible)
            local cfg = PetMasterConfig.GetByPetKey(key)
            local name = cfg and cfg.DisplayName or key
            local passive = PetMasterConfig.FormatPassiveDescription(cfg)
            local owned = ownedSet[key] == true
            local statusTag = owned
                and string.format("【已拥有】转专属碎片×%d", dupShard)
                or "【未拥有】获得整宠"
            SafeSetText(txt, string.format("%s\n%s\n%s", name, statusTag, passive))
            SafeSetBtnBg(btn, (self._selectedPetKey == key) and COLOR_SELECTED or COLOR_DEFAULT)
        else
            SafeSetVisibility(btn, ESlateVisibility.Collapsed)
        end
    end

    self:UpdateSelectedPreview()
end

function WBP_PetSelectBox:UpdateSelectedPreview()
    if not self._selectedPetKey then
        SafeSetText(self.Text_SelectedPreview, "请点击上方卡片选择要兑换的宠物")
        return
    end
    local isUR = (self._boxItemId == PetWheelService.ITEM_BOX_UR)
    local dupShard = isUR and PetWheelService.DUPLICATE_UR_SHARD or PetWheelService.DUPLICATE_SSR_SHARD
    local cfg = PetMasterConfig.GetByPetKey(self._selectedPetKey)
    local name = cfg and cfg.DisplayName or self._selectedPetKey
    local owned = self._ownedSet and self._ownedSet[self._selectedPetKey] == true
    if owned then
        SafeSetText(self.Text_SelectedPreview, string.format("已选【%s】：您已拥有该宠，确认后将自动转化为专属星魂碎片×%d", name, dupShard))
    else
        SafeSetText(self.Text_SelectedPreview, string.format("已选【%s】：确认后将直接获得新宠物并播放孵化表现", name))
    end
end

function WBP_PetSelectBox:OnOptionClicked(idx)
    local key = self._candidateKeys and self._candidateKeys[idx]
    if not key then return end
    self._selectedPetKey = key
    for i = 1, 6 do
        local btn = self["Btn_Opt_" .. tostring(i)]
        local k = self._candidateKeys[i]
        if k then
            SafeSetBtnBg(btn, (k == key) and COLOR_SELECTED or COLOR_DEFAULT)
        end
    end
    self:UpdateSelectedPreview()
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

function WBP_PetSelectBox:OnSelectBoxResult(evt)
    if type(evt) == "table" and evt.ok then
        UGCWidgetManagerSystem.HideWidget(self)
        UGCWidgetManagerSystem.DestroyWidget(self)
    else
        self._submitted = false
    end
end

function WBP_PetSelectBox:OnCancelClicked()
    UGCWidgetManagerSystem.HideWidget(self)
    UGCWidgetManagerSystem.DestroyWidget(self)
end

function WBP_PetSelectBox:Destruct()
    UGCEventSystem:RemoveListener("Phase2StateSynced", self.RefreshCandidates, self)
    UGCEventSystem:RemoveListener("PetSelectBoxResult", self.OnSelectBoxResult, self)
    if UIUtils.LoadedUIWidgets and UIUtils.LoadedUIWidgets["WBP_PetSelectBox"] == self then
        UIUtils.LoadedUIWidgets["WBP_PetSelectBox"] = nil
    end
    pcall(function() UIMotionKit.Release(self) end)
end

return WBP_PetSelectBox