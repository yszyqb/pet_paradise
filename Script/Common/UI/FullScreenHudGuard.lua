---@class FullScreenHudGuard
--- 全屏 UI 原生和平精英 HUD 显隐守卫（仅客户端生效，带引用计数防嵌套冲突）。
--- 规则：任何全屏独立界面打开时，必须隐藏全部和平精英原生 HUD（包括右上角设置/语音/聊天
--- 及右下角射击/跳跃/蹲/趴/开镜等）及底层大厅入口悬浮层；全部全屏界面关闭后恢复默认布局。

local FullScreenHudGuard = {}

local WidgetLayoutHelper = require("Script.Common.Utils.WidgetLayoutHelper")
local NativeHudHider = require("Script.Common.Utils.NativeHudHider")

local FULL_HIDE_LAYOUT_REL = "Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C"
local DEFAULT_LAYOUT_REL = "Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C"

local NATIVE_HUD_WIDGET_NAMES = {
    "MainUI_AimMode_16_C_0",
    "MainUI_BackPack_C_0",
    "MainUI_Bear_130_C_0",
    "MainUI_Chat_15_C_0",
    "MainUI_CountDown_54_C_0",
    "MainUI_Crawl_C_0",
    "MainUI_Crouch_C_0",
    "MainUI_Door_07_C_0",
    "MainUI_DrawBow_139_C_0",
    "MainUI_ElerDriver_09_C_0",
    "MainUI_Emoji_33_C_0",
    "MainUI_Extend_V169_C_0",
    "MainUI_FireLeft_C_0",
    "MainUI_FireRight_C_0",
    "MainUI_FirstAid_C_0",
    "MainUI_FPS_TPS_Switch_C_0",
    "MainUI_FriendsList_C_0",
    "MainUI_Getoff_Vehicle_25_C_0",
    "MainUI_Joystick_C_0",
    "MainUI_Jump_C_0",
    "MainUI_LeanSide_Left_22_C_0",
    "MainUI_LeanSide_Right_23_C_0",
    "MainUI_Like_124_C_0",
    "MainUI_LookAround_C_0",
    "MainUI_Map_C_0",
    "MainUI_Microphone_Btn_C_0",
    "MainUI_Navigator_C_0",
    "MainUI_Pickup_32_C_0",
    "MainUI_PickupBox_30_C_0",
    "MainUI_Pistol_C_0",
    "MainUI_PlayerInfo_C_0",
    "MainUI_ProjectCancle_35_C_0",
    "MainUI_Projectile_C_0",
    "MainUI_QuickSign_55_C_0",
    "MainUI_Reload_14_C_0",
    "MainUI_Rescue_08_C_0",
    "MainUI_Rush_C_0",
    "MainUI_Scope_29_C_0",
    "MainUI_ScopeList_42_C_0",
    "MainUI_ScopeSide_43_C_0",
    "MainUI_Setting_Btn_C_0",
    "MainUI_SurviveInfo_C_0",
    "MainUI_SutraIsland_Kill_184_C_0",
    "MainUI_Tandem_185_C_0",
    "MainUI_VehicleProbe_161_C_0",
    "MainUI_Voice_Btn_C_0",
    "MainUI_Weapon1_C_0",
    "MainUI_Weapon2_C_0",
    "MainUI_WinFlag_56_C_0",
}

FullScreenHudGuard.NATIVE_HUD_WIDGET_NAMES = NATIVE_HUD_WIDGET_NAMES

local _activeTags = {}
local _hidOpenShopByGuard = false
local _hiddenNativeExtras = {}

local MAIN_CONTROL_HIDE_PATHS = {
    { "MainControlBaseUI", "ChatAndChatPanelCanvas" },
    { "MainControlBaseUI", "CanvasEnterSetting" },
    { "MainControlBaseUI", "Canvas_Speaker" },
    { "MainControlBaseUI", "Canvas_Microphone" },
    { "MainControlBaseUI", "CanvasPanel_MiniMapAndSetting" },
    { "MainControlBaseUI", "CanvasPanel_BackpackPanel" },
}

local DYNAMIC_NATIVE_CLASSES = {
    "/Game/BluePrints/ControlInput/SwitchWeaponSlot_Mode2.SwitchWeaponSlot_Mode2_C",
    "/Game/UMG/UI_Logic/LobbyChat/LobbyChat_BP.LobbyChat_BP_C",
}

local function CollapseNativeExtra(w)
    if not IsValidWidget(w) then return end
    if _hiddenNativeExtras[w] == nil then
        local prev = nil
        pcall(function() prev = w:GetVisibility() end)
        _hiddenNativeExtras[w] = prev
    end
    NativeHudHider.Collapse(w)
end

local function CollapseDeepAndDynamicNativeHud()
    pcall(function()
        if UGCWidgetManagerSystem and UGCWidgetManagerSystem.GetMainControlUI then
            local mc = UGCWidgetManagerSystem.GetMainControlUI()
            if IsValidWidget(mc) then
                for _, path in ipairs(MAIN_CONTROL_HIDE_PATHS) do
                    local cur = mc
                    for _, seg in ipairs(path) do
                        if not cur then break end
                        cur = NativeHudHider.FindChild(cur, seg)
                    end
                    if cur then CollapseNativeExtra(cur) end
                end
            end
        end
    end)
    pcall(function()
        if GameplayStatics and GameplayStatics.GetAllWidgetsOfClass then
            for _, clsPath in ipairs(DYNAMIC_NATIVE_CLASSES) do
                local cls = UE and UE.LoadClass and UE.LoadClass(clsPath) or nil
                if cls then
                    local ok, list = pcall(GameplayStatics.GetAllWidgetsOfClass, nil, cls, false)
                    if ok and list then
                        for i = 1, #list do
                            CollapseNativeExtra(list[i])
                        end
                    end
                end
            end
        end
    end)
end

local function RestoreDeepAndDynamicNativeHud()
    for w, prevVis in pairs(_hiddenNativeExtras) do
        if IsValidWidget(w) then
            pcall(function()
                if UUGCBlueprintFunctionLibrary and UUGCBlueprintFunctionLibrary.AddAdvancedCollapsedCount then
                    UUGCBlueprintFunctionLibrary.AddAdvancedCollapsedCount(w, -1)
                end
            end)
            pcall(function() if w.SetAdvancedCollapsed then w:SetAdvancedCollapsed(false) end end)
            if prevVis ~= nil then
                pcall(function() w:SetVisibility(prevVis) end)
            end
        end
    end
    _hiddenNativeExtras = {}
end

local function IsValidWidget(w)
    if not w then
        return false
    end
    if UE and UE.IsValid then
        local ok, valid = pcall(UE.IsValid, w)
        if ok then
            return valid == true
        end
    end
    return true
end

local function CollapseLayoutRoot(layoutWidget)
    if not IsValidWidget(layoutWidget) then
        return 0
    end
    local count = 0
    for _, name in ipairs(NATIVE_HUD_WIDGET_NAMES) do
        local child = NativeHudHider.FindChild(layoutWidget, name)
        if child and NativeHudHider.Collapse(child) then
            count = count + 1
        end
    end
    return count
end

--- 对指定布局实例收起全部原生 MainUI_* 控件（供 ShanDianZhuUI 复用）
--- @param layoutWidget userdata|table|nil
--- @return number collapsedCount
function FullScreenHudGuard.CollapseAllNativeHudOnLayout(layoutWidget)
    return CollapseLayoutRoot(layoutWidget)
end

--- 进入全屏 UI 时调用：切换全隐藏布局 + 暂隐底层 OpenShop + 收起残留原生 HUD
--- @param tag string 唯一全屏界面标识（如 "WBP_PetWheel"）
function FullScreenHudGuard.Enter(tag)
    local key = tostring(tag or "FullScreenUI")
    local wasEmpty = (next(_activeTags) == nil)
    _activeTags[key] = true

    if wasEmpty then
        local fullHidePath = FULL_HIDE_LAYOUT_REL
        if UGCGameSystem and UGCGameSystem.GetUGCResourcesFullPath then
            local ok, p = pcall(UGCGameSystem.GetUGCResourcesFullPath, FULL_HIDE_LAYOUT_REL)
            if ok and type(p) == "string" and p ~= "" then
                fullHidePath = p
            end
        end
        WidgetLayoutHelper.ForceSetLayout(fullHidePath, "FullScreenEnter_" .. key)
        if _G and _G._UGCWidgetLayout then
            CollapseLayoutRoot(_G._UGCWidgetLayout)
        end
        CollapseDeepAndDynamicNativeHud()
        local openShop = _G and _G._OpenShopWidget or nil
        if IsValidWidget(openShop) and openShop.SetVisibility then
            local vis = ESlateVisibility and ESlateVisibility.Collapsed or (UE and UE.ESlateVisibility and UE.ESlateVisibility.Collapsed)
            if vis ~= nil then
                local ok = pcall(function() openShop:SetVisibility(vis) end)
                if ok then
                    _hidOpenShopByGuard = true
                end
            end
        end
        ugcprint("【FullScreenHudGuard+Enter】已切换全隐藏布局并收起原生HUD, tag=" .. key)
    end
end

--- 退出或销毁全屏 UI 时调用：当全部全屏界面关闭后恢复默认布局与 OpenShop
--- @param tag string 唯一全屏界面标识
function FullScreenHudGuard.Exit(tag)
    local key = tostring(tag or "FullScreenUI")
    if not _activeTags[key] then
        return
    end
    _activeTags[key] = nil

    if next(_activeTags) == nil then
        local defaultPath = DEFAULT_LAYOUT_REL
        if UGCGameSystem and UGCGameSystem.GetUGCResourcesFullPath then
            local ok, p = pcall(UGCGameSystem.GetUGCResourcesFullPath, DEFAULT_LAYOUT_REL)
            if ok and type(p) == "string" and p ~= "" then
                defaultPath = p
            end
        end
        WidgetLayoutHelper.ForceSetLayout(defaultPath, "FullScreenExit_" .. key)
        RestoreDeepAndDynamicNativeHud()
        if _hidOpenShopByGuard then
            local openShop = _G and _G._OpenShopWidget or nil
            if IsValidWidget(openShop) and openShop.SetVisibility then
                local vis = ESlateVisibility and ESlateVisibility.SelfHitTestInvisible or (UE and UE.ESlateVisibility and UE.ESlateVisibility.SelfHitTestInvisible)
                if vis ~= nil then
                    pcall(function() openShop:SetVisibility(vis) end)
                end
            end
            _hidOpenShopByGuard = false
        end
        ugcprint("【FullScreenHudGuard+Exit】已恢复默认布局与入口HUD, tag=" .. key)
    end
end

--- 查询当前是否有活跃的全屏 UI 锁定原生 HUD（供测试与诊断）
--- @return boolean
function FullScreenHudGuard.IsActive()
    return next(_activeTags) ~= nil
end

-- 仅允许由唯一持锁的任务页打开子页，不能穿过别的全屏弹层。
function FullScreenHudGuard.IsTaskOwner(tag)
    if type(tag)~="string" or not tag:match("^TaskCenter%.") or not _activeTags[tag] then return false end
    for key in pairs(_activeTags) do if key~=tag then return false end end
    return true
end

-- 回程票绑定具体页面；主菜单直接打开的实例没有票，重复析构也不会多次返回。
function FullScreenHudGuard.ReturnToTask(page)
    if not page then return end
    local ok,ticket=pcall(function() return page.TaskReturnTicket end)
    if not ok or not ticket then return end
    page.TaskReturnTicket=nil
    local resume=ticket.resume
    ticket.resume=nil
    if resume and not pcall(resume) then ugcprint('[TaskCenter] 返回任务页时回调异常') end
end

--- 供复用实例再次打开时幂等调用（防止重入漏藏原生 HUD）
function FullScreenHudGuard.EnsureHidden(tag)
    FullScreenHudGuard.Enter(tag)
    if _G and _G._UGCWidgetLayout then
        CollapseLayoutRoot(_G._UGCWidgetLayout)
    end
    CollapseDeepAndDynamicNativeHud()
end

--- 重置内部状态（仅离线单元测试使用）
function FullScreenHudGuard._ResetForTest()
    _activeTags = {}
    _hidOpenShopByGuard = false
    _hiddenNativeExtras = {}
end

return FullScreenHudGuard
