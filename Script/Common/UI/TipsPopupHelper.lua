local TipsPopupHelper = {}

local TIPS_CLASS_PATH = "Asset/Blueprint/Prefabs/UI/TipsUI.TipsUI_C"
local DEFAULT_ZORDER = 1000
local DEFAULT_DURATION = 1.8

local function IsObjectValid(object)
    if not object then
        return false
    end

    if UE and UE.IsValid then
        local ok, valid = pcall(function()
            return UE.IsValid(object)
        end)
        if ok then
            return valid == true
        end
    end

    return true
end

local function GetWidgetOwner(ownerPC)
    if UGCGameSystem.GetLocalPlayerController then
        local localPC = UGCGameSystem.GetLocalPlayerController()
        if IsObjectValid(localPC) then
            return localPC
        end
    end

    if IsObjectValid(ownerPC) then
        return ownerPC
    end

    return nil
end

local function LoadTipsClass()
    local fullPath = UGCGameSystem.GetUGCResourcesFullPath(TIPS_CLASS_PATH)
    if not fullPath then
        return nil
    end

    return UGCObjectUtility.LoadClass(fullPath)
end

local function ShowFallback(message)
    if UGCWidgetManagerSystem and UGCWidgetManagerSystem.ShowTipsUI then
        UGCWidgetManagerSystem.ShowTipsUI(tostring(message or ""))
    end
end

function TipsPopupHelper.Show(ownerPC, message, duration, callbackOwner, zOrder)
    local owner = GetWidgetOwner(ownerPC)
    if not owner then
        ugcprint("[TipsPopupHelper] local player controller is invalid")
        ShowFallback(message)
        return nil
    end

    local widgetClass = LoadTipsClass()
    if not widgetClass then
        ugcprint("[TipsPopupHelper] failed to load TipsUI class")
        ShowFallback(message)
        return nil
    end

    local widget = UserWidget.NewWidgetObjectBP(owner, widgetClass)
    if not widget then
        ugcprint("[TipsPopupHelper] failed to create TipsUI widget")
        ShowFallback(message)
        return nil
    end

    widget:AddToViewport(tonumber(zOrder) or DEFAULT_ZORDER)
    if widget.Show then
        widget:Show(message, tonumber(duration) or DEFAULT_DURATION, callbackOwner)
    elseif widget.SetVisibility then
        widget:SetVisibility(0)
    end

    return widget
end

return TipsPopupHelper
