-- 新手引导「实际场景指引」协调模块（纯 2D 版）。
-- 职责：按引导步骤找到目标区域，把目标世界坐标与文案交给屏幕方向指引层（TutorialArrow）。
-- 不再使用 3D 头顶 UI：实测 ObjectPositionWidget 里放 Image 会渲染成黑块，文字也容易跑出屏幕。
-- 与 NewPlayerTutorial 的分工：NewPlayerTutorial 管「什么时候进入哪一步」，本模块只管「这一步指向哪儿」。
local TutorialSceneGuide = {}

local ARROW_UI_PATH = "Asset/Blueprint/Prefabs/UI/Tutorial/TutorialArrow.TutorialArrow_C" -- 方向指引层 UI 类
local ARROW_ZORDER = 1050 -- 方向指引层视口层级，低于引导面板（1100）

-- 各引导区域的目标 Actor 与文案。
-- RequireLevel 用于从同类多个实例里挑出初级区。
local AREA_TARGETS = {
    Feed = {
        ClassPath = "Asset/Blueprint/WorkingArea/WSQY.WSQY_C",
        Label = "食品区",
    },
    Clean = {
        ClassPath = "Asset/Blueprint/WorkingArea/QLQY.QLQY_C",
        Label = "清洁区",
    },
    Play = {
        ClassPath = "Asset/Blueprint/WorkingArea/YLQY_MoTianLun.YLQY_MoTianLun_C",
        Label = "摩天轮",
    },
    Work = {
        ClassPath = "Asset/Blueprint/WorkingArea/WorkingArea.WorkingArea_C",
        Label = "初级打工区",
        RequireLevel = 1, -- 新手引导只带玩家去初级（Level=1）打工区
    },
    SurpriseBox = {
        ClassPath = "Asset/Blueprint/Prefabs/LevelEntities/TargetDummy.TargetDummy_C",
        Label = "惊喜礼盒",
    },
}

--- 获取或初始化某玩家的场景指引状态（挂在控制器上，按玩家隔离）。
--- @param controller UGCPlayerController_C 玩家控制器
--- @return table state 场景指引状态
local function GetState(controller)
    local state = controller._TutorialSceneGuideState
    if state == nil then
        state = {
            AreaKey = nil, -- 当前指引区域
            ArrowUI = nil, -- 方向指引层实例
        }
        controller._TutorialSceneGuideState = state
    end
    return state
end

--- 判断 UObject 是否仍然有效。
--- @param obj UObject|nil 待校验对象
--- @return boolean valid 是否有效
local function IsValid(obj)
    if not obj then
        return false
    end
    if UE and UE.IsValid then
        local ok, result = pcall(function()
            return UE.IsValid(obj)
        end)
        if ok then
            return result == true
        end
    end
    return true
end

--- 在同类 Actor 里挑出目标：有 RequireLevel 时按 Level 属性筛选，否则取第一个。
--- @param actors table Actor 数组
--- @param requireLevel number|nil 要求的 Level 属性
--- @return AActor|nil actor 选中的目标 Actor
local function PickActor(actors, requireLevel)
    if not actors then
        return nil
    end
    if requireLevel == nil then
        return actors[1]
    end
    for _, actor in ipairs(actors) do
        local ok, level = pcall(function()
            return UGCAttributeSystem.GetGameAttributeValue(actor, "Level")
        end)
        if ok and tonumber(level) == requireLevel then
            return actor
        end
        local okProp, propLevel = pcall(function()
            return actor.Level
        end)
        if okProp and tonumber(propLevel) == requireLevel then
            return actor
        end
    end
    return actors[1]
end

--- 按区域配置在场景里找到目标 Actor。
--- @param controller UGCPlayerController_C 玩家控制器
--- @param config table 区域配置
--- @return AActor|nil actor 目标 Actor
local function FindTargetActor(controller, config)
    local ok, actor = pcall(function()
        local fullPath = UGCMapInfoLib.GetRootLongPackagePath() .. config.ClassPath -- 目标类完整路径
        local targetClass = UGCObjectUtility.LoadClass(fullPath) -- 目标蓝图类
        if not targetClass then
            ugcprint("【TutorialSceneGuide+FindTargetActor】错误: 加载目标类失败, path=" .. tostring(fullPath))
            return nil
        end
        local actors = UGCActorComponentUtility.GetAllActorsOfClass(controller, targetClass) -- 场景内同类 Actor
        return PickActor(actors, config.RequireLevel)
    end)
    if not ok then
        ugcprint("【TutorialSceneGuide+FindTargetActor】错误: " .. tostring(actor))
        return nil
    end
    return actor
end

--- 创建或复用方向指引层。
--- @param controller UGCPlayerController_C 玩家控制器
--- @return UUserWidget|nil arrowUI 指引层实例
local function EnsureArrowUI(controller)
    local state = GetState(controller)
    if IsValid(state.ArrowUI) then
        return state.ArrowUI
    end
    local ok, arrowUI = pcall(function()
        local fullPath = UGCGameSystem.GetUGCResourcesFullPath(ARROW_UI_PATH)
        if not fullPath then
            error("方向指引 UI 路径为空")
        end
        local uiClass = UE.LoadClass(fullPath)
        if not uiClass then
            error("方向指引 UI 类加载失败")
        end
        local widget = UserWidget.NewWidgetObjectBP(controller, uiClass)
        if not widget then
            error("方向指引 UI 实例创建失败")
        end
        widget:AddToViewport(ARROW_ZORDER)
        return widget
    end)
    if not ok then
        ugcprint("【TutorialSceneGuide+EnsureArrowUI】错误: " .. tostring(arrowUI))
        return nil
    end
    state.ArrowUI = arrowUI
    return arrowUI
end

--- 显示某一步的场景指引。
--- @param controller UGCPlayerController_C 玩家控制器
--- @param areaKey string 区域名，支持 Feed、Clean、Play、Work、SurpriseBox
--- @return boolean shown 是否成功设置指引
function TutorialSceneGuide.ShowStep(controller, areaKey)
    local funcName = "ShowStep"
    local config = AREA_TARGETS[areaKey]
    if not config then
        ugcprint("【TutorialSceneGuide+" .. funcName .. "】错误: 未知区域, areaKey=" .. tostring(areaKey))
        return false
    end

    local state = GetState(controller)
    -- 同一步骤重复刷新：目标没变就不重建，只让定时器继续跟
    if state.AreaKey == areaKey and IsValid(state.ArrowUI) then
        return true
    end
    state.AreaKey = areaKey

    local actor = FindTargetActor(controller, config)
    if not actor then
        ugcprint("【TutorialSceneGuide+" .. funcName .. "】错误: 场景里找不到目标 Actor, areaKey=" .. tostring(areaKey))
        return false
    end

    local locOk, loc = pcall(function()
        return actor:K2_GetActorLocation()
    end)
    if not locOk or not loc then
        ugcprint("【TutorialSceneGuide+" .. funcName .. "】错误: 读取目标坐标失败, actor=" .. tostring(actor))
        return false
    end

    local arrowUI = EnsureArrowUI(controller)
    if not arrowUI or not arrowUI.SetTarget then
        ugcprint("【TutorialSceneGuide+" .. funcName .. "】错误: 方向指引层不可用")
        return false
    end

    pcall(function()
        arrowUI:SetTarget(tonumber(loc.X) or 0, tonumber(loc.Y) or 0, tonumber(loc.Z) or 0, config.Label)
    end)

    ugcprint("【TutorialSceneGuide+" .. funcName .. "】数据: areaKey=" .. tostring(areaKey) .. ", actor=" .. tostring(actor) .. ", loc=" .. tostring(loc.X) .. "," .. tostring(loc.Y) .. "," .. tostring(loc.Z))
    return true
end

--- 隐藏场景指引（切换步骤前 / 引导结束 / 跳过后调用）。
--- @param controller UGCPlayerController_C 玩家控制器
function TutorialSceneGuide.Hide(controller)
    local state = GetState(controller)
    if IsValid(state.ArrowUI) then
        pcall(function()
            state.ArrowUI:SetTarget(nil, nil, nil, nil)
            UGCWidgetManagerSystem.HideWidget(state.ArrowUI)
            UGCWidgetManagerSystem.DestroyWidget(state.ArrowUI)
        end)
    end
    state.ArrowUI = nil
    state.AreaKey = nil
    ugcprint("【TutorialSceneGuide+Hide】数据: 已清理场景指引")
end

return TutorialSceneGuide
