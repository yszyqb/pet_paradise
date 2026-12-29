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
local _tagOwners = {}
local _tagSeenInViewport = {}
local _hidOpenShopByGuard = false
local _openShopRestoreVisibility = nil
local _hiddenNativeExtras = {}
local _layoutHideApplied = false
local _cachedDynamicClasses = {}

local MAIN_CONTROL_HIDE_NAMES = {
    "ChatAndChatPanelCanvas",
    "CanvasEnterSetting",
    "CanvasPanel_BackpackPanel",
}

local SHOOTING_PANEL_HIDE_NAMES = {
    "SwitchWeaponSlot_Mode2",
    "SwitchWeaponSlot_Mode2_C_0",
}

local DYNAMIC_NATIVE_CLASSES = {
    "/Game/BluePrints/ControlInput/SwitchWeaponSlot_Mode2.SwitchWeaponSlot_Mode2_C",
}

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

local function ForEachWidgetArray(list, fn)
    if not list then
        return
    end
    local okHasHelper, hasHelper = pcall(function()
        return type(list.Num) == "function" and type(list.Get) == "function"
    end)
    if okHasHelper and hasHelper then
        local okNum, num = pcall(function()
            return list:Num()
        end)
        if okNum and type(num) == "number" and num > 0 then
            for i = 1, num do
                local okGet, item = pcall(function()
                    return list:Get(i)
                end)
                if okGet and item then
                    fn(item)
                end
            end
        end
        return
    end
    if type(list) == "table" then
        for i = 1, #list do
            local item = list[i]
            if item then
                fn(item)
            end
        end
        return
    end
    local okLen, len = pcall(function()
        return #list
    end)
    if okLen and type(len) == "number" and len > 0 then
        for i = 1, len do
            local okIdx, item = pcall(function()
                return list[i]
            end)
            if okIdx and item then
                fn(item)
            end
        end
    end
end

local function SafeGetGlobal(key)
    if type(_G) ~= "table" then
        return nil
    end
    return rawget(_G, key)
end

local function IsTutorialGuideModeActive()
    local ok, tracker = pcall(require, "Script.Common.Utils.TutorialMissionTracker")
    if ok and tracker and tracker.Forced then
        local forcedOk, isForced = pcall(tracker.Forced)
        return forcedOk and isForced == true
    end
    return false
end

local function IsVisibilityHidden(vis)
    if vis == 1 or vis == 2 then
        return true
    end
    if ESlateVisibility then
        if vis == ESlateVisibility.Collapsed or vis == ESlateVisibility.Hidden then
            return true
        end
    end
    if UE and UE.ESlateVisibility then
        if vis == UE.ESlateVisibility.Collapsed or vis == UE.ESlateVisibility.Hidden then
            return true
        end
    end
    return false
end

local function RestoreOpenShopIfNeeded()
    if not _hidOpenShopByGuard then
        return
    end
    if IsTutorialGuideModeActive() then
        _hidOpenShopByGuard = false
        _openShopRestoreVisibility = nil
        return
    end
    local openShop = SafeGetGlobal("_OpenShopWidget")
    if IsValidWidget(openShop) and openShop.SetVisibility then
        local vis = _openShopRestoreVisibility
        if vis == nil or IsVisibilityHidden(vis) then
            vis = ESlateVisibility and ESlateVisibility.SelfHitTestInvisible or (UE and UE.ESlateVisibility and UE.ESlateVisibility.SelfHitTestInvisible)
        end
        if vis ~= nil then
            pcall(function() openShop:SetVisibility(vis) end)
        end
        if openShop.SyncMenuHits then
            pcall(openShop.SyncMenuHits, openShop)
        elseif openShop.RefreshMenuHits then
            pcall(openShop.RefreshMenuHits, openShop)
        end
    end
    _hidOpenShopByGuard = false
    _openShopRestoreVisibility = nil
end

local function IsWidgetLayoutManagedCustomizePanel(w)
    local ok, elemType = pcall(function()
        return w.ElemType
    end)
    return ok and elemType ~= nil
end

local function CollapseNativeExtra(w)
    if not IsValidWidget(w) then
        return
    end
    -- 带 ElemType 的 UAECustomizePanel（如 Canvas_Speaker=36 / Canvas_Microphone=37）由 WidgetLayout 按 uint8 计数托管，
    -- 脚本严禁手动介入 SetAdvancedCollapsed / HideWidget / SetVisibility，防止卸载布局时计数 0-1 下溢为 255 永久消失。
    if IsWidgetLayoutManagedCustomizePanel(w) then
        return
    end
    if _hiddenNativeExtras[w] == nil then
        local prev = nil
        pcall(function() prev = w:GetVisibility() end)
        _hiddenNativeExtras[w] = prev
    end
    NativeHudHider.CollapseTemporary(w)
end

local function GetDynamicNativeClass(clsPath)
    if _cachedDynamicClasses[clsPath] ~= nil then
        return _cachedDynamicClasses[clsPath] or nil
    end
    local cls = nil
    if UE and UE.LoadClass then
        local ok, loaded = pcall(UE.LoadClass, clsPath)
        if ok and loaded then
            cls = loaded
        end
    end
    _cachedDynamicClasses[clsPath] = cls or false
    return cls
end

local function GetAllWidgetsOfClassCompat(cls)
    if not cls then
        return nil
    end
    if UGCWidgetUtility and UGCWidgetUtility.GetAllWidgetsOfClass then
        local ok, list = pcall(UGCWidgetUtility.GetAllWidgetsOfClass, cls, false)
        if ok and list then
            return list
        end
    end
    if UGCWidgetManagerSystem and UGCWidgetManagerSystem.GetAllWidgetsOfClass then
        local ok, list = pcall(UGCWidgetManagerSystem.GetAllWidgetsOfClass, cls, false)
        if ok and list then
            return list
        end
    end
    return nil
end

local function CollapseDeepAndDynamicNativeHud()
    pcall(function()
        local mc = nil
        if UGCWidgetManagerSystem and UGCWidgetManagerSystem.GetMainControlUI then
            mc = UGCWidgetManagerSystem.GetMainControlUI()
        end
        if not IsValidWidget(mc) and UGCWidgetManagerSystem and UGCWidgetManagerSystem.GetMainUI then
            local mainUI = UGCWidgetManagerSystem.GetMainUI()
            if IsValidWidget(mainUI) then
                mc = NativeHudHider.FindChild(mainUI, "MainControlBaseUI")
            end
        end
        if IsValidWidget(mc) then
            for _, name in ipairs(MAIN_CONTROL_HIDE_NAMES) do
                local child = NativeHudHider.FindChild(mc, name)
                if child then
                    CollapseNativeExtra(child)
                end
            end
        end
    end)
    pcall(function()
        if UGCWidgetManagerSystem and UGCWidgetManagerSystem.GetShootingUIPanel then
            local shooting = UGCWidgetManagerSystem.GetShootingUIPanel()
            if IsValidWidget(shooting) then
                for _, name in ipairs(SHOOTING_PANEL_HIDE_NAMES) do
                    local child = NativeHudHider.FindChild(shooting, name)
                    if child then
                        CollapseNativeExtra(child)
                    end
                end
            end
        end
    end)
    pcall(function()
        for _, clsPath in ipairs(DYNAMIC_NATIVE_CLASSES) do
            local cls = GetDynamicNativeClass(clsPath)
            if cls then
                local list = GetAllWidgetsOfClassCompat(cls)
                ForEachWidgetArray(list, CollapseNativeExtra)
            end
        end
    end)
end

local function RestoreDeepAndDynamicNativeHud()
    for w, prevVis in pairs(_hiddenNativeExtras) do
        if IsValidWidget(w) then
            NativeHudHider.RestoreTemporary(w, prevVis)
        end
    end
    _hiddenNativeExtras = {}
end

local function RestoreDefaultHudState(reasonTag)
    _layoutHideApplied = false
    local defaultPath = DEFAULT_LAYOUT_REL
    if UGCGameSystem and UGCGameSystem.GetUGCResourcesFullPath then
        local ok, p = pcall(UGCGameSystem.GetUGCResourcesFullPath, DEFAULT_LAYOUT_REL)
        if ok and type(p) == "string" and p ~= "" then
            defaultPath = p
        end
    end
    WidgetLayoutHelper.ForceSetLayout(defaultPath, reasonTag or "FullScreenExit")
    RestoreDeepAndDynamicNativeHud()
    RestoreOpenShopIfNeeded()
    ugcprint("【FullScreenHudGuard+RestoreDefaultHudState】已恢复默认布局与入口HUD, reason=" .. tostring(reasonTag))
end

local function PruneStaleTags(excludeKey)
    local staleKeys = nil
    for k in pairs(_activeTags) do
        if k ~= excludeKey then
            local owner = _tagOwners[k]
            if owner ~= nil then
                local isStale = false
                if not IsValidWidget(owner) then
                    isStale = true
                elseif owner.IsInViewport then
                    local okVp, inVp = pcall(function()
                        return owner:IsInViewport()
                    end)
                    if okVp then
                        if inVp == true then
                            _tagSeenInViewport[k] = true
                        elseif inVp == false and _tagSeenInViewport[k] == true then
                            isStale = true
                        end
                    end
                end
                if isStale then
                    if not staleKeys then
                        staleKeys = {}
                    end
                    staleKeys[#staleKeys + 1] = k
                end
            end
        end
    end
    if staleKeys then
        for i = 1, #staleKeys do
            local k = staleKeys[i]
            _activeTags[k] = nil
            _tagOwners[k] = nil
            _tagSeenInViewport[k] = nil
            ugcprint("【FullScreenHudGuard+PruneStaleTags】回收失效宿主锁, tag=" .. tostring(k))
        end
        if next(_activeTags) == nil and (_layoutHideApplied or _hidOpenShopByGuard or next(_hiddenNativeExtras) ~= nil) then
            RestoreDefaultHudState("PruneStale")
        end
    end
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

local function ResolveFullHidePath()
    local fullHidePath = FULL_HIDE_LAYOUT_REL
    if UGCGameSystem and UGCGameSystem.GetUGCResourcesFullPath then
        local ok, p = pcall(UGCGameSystem.GetUGCResourcesFullPath, FULL_HIDE_LAYOUT_REL)
        if ok and type(p) == "string" and p ~= "" then
            fullHidePath = p
        end
    end
    return fullHidePath
end

local function ApplyFullScreenHide(reasonTag, forceLayout)
    local layoutRoot = SafeGetGlobal("_UGCWidgetLayout")
    if layoutRoot then
        CollapseLayoutRoot(layoutRoot)
    end
    CollapseDeepAndDynamicNativeHud()
    if forceLayout or not _layoutHideApplied then
        local fullHidePath = ResolveFullHidePath()
        local applied = WidgetLayoutHelper.ForceSetLayout(fullHidePath, "FullScreenEnter_" .. tostring(reasonTag))
        _layoutHideApplied = (applied == true)
    end
    local openShop = SafeGetGlobal("_OpenShopWidget")
    if IsValidWidget(openShop) and openShop.SetVisibility then
        local curVis = nil
        if openShop.GetVisibility then
            local okVis, v = pcall(function() return openShop:GetVisibility() end)
            if okVis then
                curVis = v
            end
        end
        if not IsTutorialGuideModeActive() and not IsVisibilityHidden(curVis) then
            _openShopRestoreVisibility = curVis
            _hidOpenShopByGuard = true
        end
        local vis = ESlateVisibility and ESlateVisibility.Collapsed or (UE and UE.ESlateVisibility and UE.ESlateVisibility.Collapsed)
        if vis ~= nil then
            pcall(function() openShop:SetVisibility(vis) end)
        end
    end
    return _layoutHideApplied
end

--- 对指定布局实例收起全部原生 MainUI_* 控件（供 ShanDianZhuUI 复用）
--- @param layoutWidget userdata|table|nil
--- @return number collapsedCount
function FullScreenHudGuard.CollapseAllNativeHudOnLayout(layoutWidget)
    return CollapseLayoutRoot(layoutWidget)
end

--- 进入全屏 UI 时调用：切换全隐藏布局 + 暂隐底层 OpenShop + 收起残留原生 HUD
--- @param tag string 唯一全屏界面标识（如 "WBP_PetWheel"）
--- @param ownerWidget userdata|table|nil 可选宿主控件，用于外部移除/销毁时自动回收锁
function FullScreenHudGuard.Enter(tag, ownerWidget)
    local key = tostring(tag or "FullScreenUI")
    PruneStaleTags(key)
    local wasEmpty = (next(_activeTags) == nil)
    _activeTags[key] = true
    if ownerWidget ~= nil then
        _tagOwners[key] = ownerWidget
        local seen = nil
        if ownerWidget.IsInViewport then
            local okVp, inVp = pcall(function()
                return ownerWidget:IsInViewport()
            end)
            if okVp and inVp == true then
                seen = true
            end
        end
        _tagSeenInViewport[key] = seen
    else
        _tagOwners[key] = nil
        _tagSeenInViewport[key] = nil
    end

    local shouldForceLayout = wasEmpty or (not _layoutHideApplied)
    local layoutApplied = ApplyFullScreenHide(key, shouldForceLayout)
    ugcprint("【FullScreenHudGuard+Enter】已执行隐藏, tag=" .. key .. ", wasEmpty=" .. tostring(wasEmpty) .. ", layoutApplied=" .. tostring(layoutApplied))
end

--- 在 GameState 就绪等时机检查：若当前存在活跃全屏 UI，补齐隐藏布局与深层控件折叠
--- @param reason string 调用来源
--- @return boolean applied
function FullScreenHudGuard.ReapplyIfActive(reason)
    PruneStaleTags(nil)
    if next(_activeTags) == nil then
        return false
    end
    local applied = ApplyFullScreenHide(reason or "Reapply", true)
    ugcprint("【FullScreenHudGuard+ReapplyIfActive】已补压隐藏, reason=" .. tostring(reason) .. ", layoutApplied=" .. tostring(applied))
    return applied
end

--- 退出或销毁全屏 UI 时调用：当全部全屏界面关闭后恢复默认布局与 OpenShop
--- @param tag string 唯一全屏界面标识
function FullScreenHudGuard.Exit(tag)
    local key = tostring(tag or "FullScreenUI")
    PruneStaleTags(key)
    if not _activeTags[key] then
        return
    end
    _activeTags[key] = nil
    _tagOwners[key] = nil
    _tagSeenInViewport[key] = nil

    if next(_activeTags) == nil then
        RestoreDefaultHudState("FullScreenExit_" .. key)
    end
end

--- 按宿主控件对象释放对应的全屏 HUD 锁
--- @param ownerWidget userdata|table|nil 登记过的宿主控件
--- @return boolean released 是否至少释放了一个 tag
function FullScreenHudGuard.ExitByOwner(ownerWidget)
    if ownerWidget == nil then
        return false
    end
    local matched = {}
    for k, owner in pairs(_tagOwners) do
        if owner == ownerWidget then
            matched[#matched + 1] = k
        end
    end
    for i = 1, #matched do
        FullScreenHudGuard.Exit(matched[i])
    end
    return #matched > 0
end

--- 引导结束时若仍有全屏 UI 活跃，将主菜单恢复权移交给守卫，待全屏 UI 关闭后统一恢复
--- @param preferredVisibility any 期望恢复的可见性
function FullScreenHudGuard.DeferOpenShopRestore(preferredVisibility)
    _hidOpenShopByGuard = true
    if preferredVisibility ~= nil and not IsVisibilityHidden(preferredVisibility) then
        _openShopRestoreVisibility = preferredVisibility
    end
end

--- 查询当前是否有活跃的全屏 UI 锁定原生 HUD（供测试与诊断）
--- @return boolean
function FullScreenHudGuard.IsActive()
    PruneStaleTags(nil)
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
function FullScreenHudGuard.EnsureHidden(tag, ownerWidget)
    FullScreenHudGuard.Enter(tag, ownerWidget)
end

--- 重置内部状态（仅离线单元测试使用）
function FullScreenHudGuard._ResetForTest()
    _activeTags = {}
    _tagOwners = {}
    _tagSeenInViewport = {}
    _hidOpenShopByGuard = false
    _openShopRestoreVisibility = nil
    _hiddenNativeExtras = {}
    _layoutHideApplied = false
    _cachedDynamicClasses = {}
end

return FullScreenHudGuard
