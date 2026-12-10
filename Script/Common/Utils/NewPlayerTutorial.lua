local TipsPopupHelper = require("Script.Common.UI.TipsPopupHelper") -- 新手引导降级提示工具
local TutorialMissionTracker = require("Script.Common.Utils.TutorialMissionTracker") -- 主界面「当前任务」常驻提示（OpenShop.NowMisson）
local WidgetLayoutHelper = require("Script.Common.Utils.WidgetLayoutHelper") -- 主界面布局统一切换器（幂等 + 失败重试 + 延迟兜底）
local TutorialSceneGuide = require("Script.Common.Utils.TutorialSceneGuide") -- 场景指引（头顶标记 + 屏幕边缘导航箭头）

local NewPlayerTutorial = {} -- 新手引导状态机模块
local CARE_TYPE_ORDER = { "Feed", "Clean", "Play" } -- 首轮引导要求完成的护理类型顺序
local CARE_TYPE_TEXT = { Feed = "食品区投喂", Clean = "清洁区清洁", Play = "摩天轮互动" } -- 护理类型显示文本
local CARE_COMPLETE_MESSAGE = { -- 各项基础照料完成后的引导文案
    Feed = "投喂完成！小家伙吃得很开心！接下来前往清洁区，为宠物做好清洁护理吧！",
    Clean = "清洁完成！宠物变得干干净净、活力满满！下一站，前往摩天轮，陪宠物一起玩耍吧！",
} -- 各项基础照料完成后的引导文案
local CARE_COMPLETE_TITLE = { Feed = "投喂完成", Clean = "清洁完成" } -- 各项基础照料完成后的面板标题
local CARE_NEXT_STEP = { Feed = 2, Clean = 3, Play = 4 } -- 护理完成后的下一步序号
local CARE_TYPE_AREA = { Feed = "Feed", Clean = "Clean", Play = "Play" } -- 护理类型对应的传送区域
local TUTORIAL_AREA_POSITIONS = { Feed = true, Clean = true, Play = true, Work = true, SurpriseBox = true } -- 服务端允许的新手引导传送区域
local TUTORIAL_TOTAL_STEPS = 8 -- 新手引导总步骤数
local TUTORIAL_MESSAGE_DURATION = 5.0 -- 降级Tips单条提示显示时长
local TUTORIAL_COMPLETION_REWARD = 10000 -- 完成或跳过新手教程时发放的金币奖励
local TUTORIAL_MISSION_PREFIX = "当前任务：" -- 主界面常驻任务提示的前缀
local TUTORIAL_MISSION_TEXT = { -- 各步骤在主界面常驻显示的目标文本（短句，控制在 15 字内，避免在主界面折行）
    [1] = "前往食品区，完成宠物投喂",
    [2] = "前往清洁区，完成宠物清洁",
    [3] = "前往摩天轮，陪宠物玩一次",
    [4] = "前往初级打工区，挑选打工宠物",
    [5] = "点击【开始打工】赚取收益",
    [6] = "前往惊喜礼盒，攻击获得金币",
    [7] = "收益已到账，点击【继续】",
}
local TUTORIAL_MISSION_FALLBACK = "继续完成新手引导任务" -- 步骤未配置时的兜底提示
local TUTORIAL_SCENE_AREA = { -- 各步骤对应的场景指引区域（头顶标记 + 屏幕边缘箭头指向的实际目标）
    [1] = "Feed",
    [2] = "Clean",
    [3] = "Play",
    [4] = "Work",
    [5] = "Work",
    [6] = "SurpriseBox",
    [7] = "SurpriseBox",
}
local WORK_AREA_ARRIVE_POSITION = { X = -34971.035156, Y = -6508.415039 } -- 初级打工区传送点（与 CF_KHDRPC 保持一致）
local WORK_AREA_ARRIVE_RADIUS = 1200 -- 打工区到达判定半径（厘米）
local TUTORIAL_UI_CLASS_PATH = "Asset/Blueprint/Prefabs/UI/NewPlayerTutorialPanelMCP.NewPlayerTutorialPanelMCP_C" -- 新手引导UI类路径
local TUTORIAL_UI_ZORDER = 1100 -- 新手引导UI视口层级
local MAIN_HELP_UI_CLASS_PATH = "Asset/Blueprint/Prefabs/UI/HelpUI/MainHelpUI.MainHelpUI_C" -- 游戏百科UI类路径
local MAIN_HELP_UI_ZORDER = 1000 -- 游戏百科UI视口层级
local TUTORIAL_WIDGET_LAYOUT_PATH = "Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C" -- 新手引导期间使用的和平主界面布局路径
local DEFAULT_WIDGET_LAYOUT_PATH = "Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C" -- 引导结束后恢复的默认主界面布局路径

--- 校验调用对象是否为客户端控制器。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @param functionName string 当前调用函数名
--- @return boolean isClient 是否为可执行客户端逻辑的控制器
local function IsClientController(controller, functionName)
    local currentFunction = tostring(functionName or "IsClientController") -- 当前函数名
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if not controller then
        ugcprint("【NewPlayerTutorial+" .. currentFunction .. "】错误: controller为空，无法执行客户端引导")
        ugcprint("【NewPlayerTutorial+" .. currentFunction .. "】=== [校验客户端控制器]完毕：失败 ===")
        return false
    end

    local hasAuthorityOk, hasAuthority = pcall(function() -- 控制器权限读取结果及错误信息
        return controller:HasAuthority()
    end)
    --[[ output log disabled ]]
    if not hasAuthorityOk then
        ugcprint("【NewPlayerTutorial+" .. currentFunction .. "】错误: HasAuthority调用失败，error=" .. tostring(hasAuthority))
        ugcprint("【NewPlayerTutorial+" .. currentFunction .. "】=== [校验客户端控制器]完毕：失败 ===")
        return false
    end
    if hasAuthority then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return false
    else
        --[[ output log disabled ]]
    end

    --[[ output log disabled ]]
    return true
end

--- 判断玩家是否已经到达初级打工区附近。
--- 强引导第 4 步要求玩家真的走到打工区，避免传送还没完成时点继续就直接跳到第 5 步。
--- @param controller UGCPlayerController_C 玩家控制器
--- @return boolean arrived 是否到达
local function IsPlayerNearWorkArea(controller)
    local ok, pawn = pcall(function()
        return UGCGameSystem.GetPlayerPawnByPlayerController(controller)
    end)
    if not ok or not pawn then
        return false
    end
    local locOk, loc = pcall(function()
        return pawn:K2_GetActorLocation()
    end)
    if not locOk or not loc then
        return false
    end
    local dx = (tonumber(loc.X) or 0) - WORK_AREA_ARRIVE_POSITION.X -- 玩家与打工区传送点的 X 偏差
    local dy = (tonumber(loc.Y) or 0) - WORK_AREA_ARRIVE_POSITION.Y -- 玩家与打工区传送点的 Y 偏差
    return (dx * dx + dy * dy) <= WORK_AREA_ARRIVE_RADIUS * WORK_AREA_ARRIVE_RADIUS
end

--- 在客户端切换新手引导期间使用的和平主界面布局。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return boolean switched 是否成功发起布局切换
local function SetTutorialWidgetLayout(controller)
    local funcName = "SetTutorialWidgetLayout" -- 当前函数名
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if not IsClientController(controller, funcName) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 端侧校验未通过，未切换主界面布局")
        return false
    end

    local layoutOk, layoutError = WidgetLayoutHelper.SetLayout(TUTORIAL_WIDGET_LAYOUT_PATH, "NewPlayerTutorial:SetTutorialWidgetLayout") -- 布局切换结果及错误信息
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: layoutOk=" .. tostring(layoutOk) .. ", error=" .. tostring(layoutError))
    if not layoutOk then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 闪电主界面布局切换调用失败")
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [切换新手引导主界面]完毕：失败 ===")
        return false
    end
    --[[ output log disabled ]]
    return true
end

--- 在客户端卸载新手引导布局并恢复和平精英默认主界面。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return boolean restored 是否成功发起默认布局恢复
local function RestoreDefaultWidgetLayout(controller)
    local funcName = "RestoreDefaultWidgetLayout" -- 当前函数名
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if not IsClientController(controller, funcName) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 端侧校验未通过，未恢复默认主界面")
        return false
    end

    local restoreOk, restoreError = WidgetLayoutHelper.SetLayout(DEFAULT_WIDGET_LAYOUT_PATH, "NewPlayerTutorial:RestoreDefaultWidgetLayout") -- 默认布局恢复结果及错误信息
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: restoreOk=" .. tostring(restoreOk) .. ", error=" .. tostring(restoreError))
    if not restoreOk then
        -- 布局接口偶发失败（资源未就绪/引擎状态抖动）时不能再放任不管：
        -- 0.5 秒后强制卸载并重新加载默认布局，避免玩家永久停在教程布局（带攻击键的原生 HUD）。
        local retryScheduled = false -- 延迟重试是否成功登记
        local scheduleOk, scheduleError = pcall(function()
            local retryDelegate = ObjectExtend.CreateDelegate(controller, function()
                local retryOk, retryError = WidgetLayoutHelper.ForceRestoreDefault("NewPlayerTutorial:RestoreDefaultRetry")
                ugcprint("【NewPlayerTutorial+RestoreDefaultRetry】数据: retryOk=" .. tostring(retryOk) .. ", error=" .. tostring(retryError))
            end)
            KismetSystemLibrary.K2_SetTimerDelegateForLua(retryDelegate, controller, 0.5, false)
            retryScheduled = true
        end)
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 默认主界面布局恢复调用失败, retryScheduled=" .. tostring(retryScheduled) .. ", scheduleError=" .. tostring(scheduleError))
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [恢复默认主界面]完毕：失败 ===")
        return false
    end
    --[[ output log disabled ]]
    return true
end

--- 延迟强制恢复默认主界面布局。
--- SetWidgetLayout 发起的是异步加载：教程收尾同一帧里「隐藏面板 -> 打开百科（切 ShanDian）-> 恢复默认」
--- 三次请求的完成顺序不可控，偶发最终停在 ShanDian。这里在稍后强制再收敛一次最终态。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @param delay number 延迟秒数
--- @param reason string 调用来源，仅用于日志
--- @return boolean scheduled 是否成功登记定时器
local function ScheduleLayoutRestore(controller, delay, reason)
    local funcName = "ScheduleLayoutRestore" -- 当前函数名
    local scheduled = false -- 定时器是否登记成功
    local scheduleOk, scheduleError = pcall(function()
        local delegate = ObjectExtend.CreateDelegate(controller, function()
            local ok, err = WidgetLayoutHelper.ForceRestoreDefault(reason)
            ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: ok=" .. tostring(ok) .. ", error=" .. tostring(err) .. ", reason=" .. tostring(reason))
        end)
        KismetSystemLibrary.K2_SetTimerDelegateForLua(delegate, controller, delay, false)
        scheduled = true
    end)
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: scheduled=" .. tostring(scheduled) .. ", scheduleOk=" .. tostring(scheduleOk) .. ", scheduleError=" .. tostring(scheduleError) .. ", delay=" .. tostring(delay) .. ", reason=" .. tostring(reason))
    return scheduled
end

--- 请求服务端将当前玩家传送到新手引导下一个任务区域。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @param areaName string 目标区域名称，支持 Feed、Clean、Play、Work、SurpriseBox
--- @return boolean requested 是否成功发出传送请求
local function RequestTutorialTeleport(controller, areaName)
    local funcName = "RequestTutorialTeleport" -- 当前函数名
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if not IsClientController(controller, funcName) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 当前不是客户端控制器，未发送传送请求")
        return false
    end
    if not TUTORIAL_AREA_POSITIONS[areaName] then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 未知目标区域，areaName=" .. tostring(areaName))
        return false
    end
    if not UnrealNetwork or not UnrealNetwork.CallUnrealRPC then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: UnrealNetwork.CallUnrealRPC不可用")
        return false
    end

    -- 传送前兜底销毁客户端本地 3D 预览模型。
    -- 领养/开蛋/仓库预览都会在本地 spawn 一个预览 Actor + 逐帧 SceneCapture；一旦某条关闭路径
    -- 漏掉销毁（例如只隐藏 UI 未走 Destruct），预览 Actor 会滞留在旧区域。传送触发区域流式卸载后，
    -- 该 SceneCapture 仍会按帧提交绘制，引擎以空 Shader 绘制已失效的预览网格，表现为 D3D11
    -- ShaderResourceTable 断言（BufferLayout.GetHash() == ...）→ 客户端弹框卡死。
    -- 这里在离场前统一清一次，代价是一次空表查找，正常路径下无预览模型时直接返回 false。
    local previewCleanOk, previewCleanError = pcall(function() -- 预览模型兜底清理结果与异常信息
        local CF_FWDRPC = require("Script.Blueprint.CF_FWDRPC")
        return CF_FWDRPC.ClientDestroyPreviewModel(controller)
    end)
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: 传送前预览模型兜底清理, cleanOk=" .. tostring(previewCleanOk) .. ", cleanError=" .. tostring(previewCleanError))

    local callOk, callError = pcall(function() -- 客户端到服务端传送RPC保护
        UnrealNetwork.CallUnrealRPC(controller, controller, "KHDRPC_Call", "ServerRPC_TutorialTeleport", areaName)
    end)
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: callOk=" .. tostring(callOk) .. ", callError=" .. tostring(callError) .. ", areaName=" .. tostring(areaName))
    if not callOk then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 传送请求发送失败, error=" .. tostring(callError))
        return false
    end
    --[[ output log disabled ]]
    return true
end

--- 请求服务端发放一次性新手教程金币奖励。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @param claimReason string 领奖原因，支持complete或skip
--- @return boolean requested 是否成功发出领奖请求
local function RequestTutorialReward(controller, claimReason)
    local funcName = "RequestTutorialReward" -- 当前函数名
    local normalizedReason = tostring(claimReason or "") -- 归一化后的领奖原因
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [请求新手教程奖励]开始 ===")
    if not IsClientController(controller, funcName) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 当前不是客户端控制器，未发送领奖请求")
        return false
    end
    if normalizedReason ~= "complete" and normalizedReason ~= "skip" then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 非法领奖原因, claimReason=" .. tostring(normalizedReason))
        return false
    end
    if not UnrealNetwork or not UnrealNetwork.CallUnrealRPC then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: UnrealNetwork.CallUnrealRPC不可用")
        return false
    end

    local callOk, callError = pcall(function() -- 客户端到服务端教程领奖RPC结果
        UnrealNetwork.CallUnrealRPC(controller, controller, "KHDRPC_Call", "ServerRPC_ClaimTutorialReward", normalizedReason)
    end)
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: claimReason=" .. tostring(normalizedReason) .. ", rewardGold=" .. tostring(TUTORIAL_COMPLETION_REWARD) .. ", self=" .. tostring(controller) .. ", HasAuthority=false, callOk=" .. tostring(callOk) .. ", callError=" .. tostring(callError))
    if not callOk then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 新手教程领奖请求发送失败, error=" .. tostring(callError))
        return false
    end
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [请求新手教程奖励]完毕：成功 ===")
    return true
end

--- 在客户端打开游戏百科MainHelpUI，并避免重复创建实例。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @param openReason string 打开原因，支持complete或skip
--- @return boolean shown 是否成功显示游戏百科UI
local function OpenMainHelpUI(controller, openReason)
    local funcName = "OpenMainHelpUI" -- 当前函数名
    local normalizedReason = tostring(openReason or "") -- 归一化后的打开原因
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [打开游戏百科]开始 ===")
    if not IsClientController(controller, funcName) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 当前不是客户端控制器，未打开MainHelpUI")
        return false
    end
    if normalizedReason ~= "complete" and normalizedReason ~= "skip" then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 非法打开原因, openReason=" .. tostring(normalizedReason))
        return false
    end

    local existingHelpUI = controller._NewPlayerTutorialHelpUI -- 当前教程流程已经创建的游戏百科UI实例
    if existingHelpUI and UGCObjectUtility.IsObjectValid(existingHelpUI) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】分支: MainHelpUI已存在，不重复创建, existingHelpUI=" .. tostring(existingHelpUI))
        return true
    end

    local createOk, createResult = pcall(function() -- MainHelpUI类加载、实例创建和入视口结果
        local fullPath = UGCGameSystem.GetUGCResourcesFullPath(MAIN_HELP_UI_CLASS_PATH) -- MainHelpUI完整资源路径
        if not fullPath then
            error("MainHelpUI完整资源路径为空")
        end
        local helpUIClass = UE.LoadClass(fullPath) -- MainHelpUI蓝图类
        if not helpUIClass then
            error("MainHelpUI蓝图类加载失败")
        end
        local helpUI = UserWidget.NewWidgetObjectBP(controller, helpUIClass) -- 新创建的MainHelpUI实例
        if not helpUI then
            error("MainHelpUI实例创建失败")
        end
        helpUI:AddToViewport(MAIN_HELP_UI_ZORDER)
        controller._NewPlayerTutorialHelpUI = helpUI
        return helpUI
    end)
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: openReason=" .. tostring(normalizedReason) .. ", self=" .. tostring(controller) .. ", HasAuthority=false, createOk=" .. tostring(createOk) .. ", createResult=" .. tostring(createResult) .. ", zOrder=" .. tostring(MAIN_HELP_UI_ZORDER))
    if not createOk then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: MainHelpUI创建或显示失败, error=" .. tostring(createResult))
        return false
    end
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [打开游戏百科]完毕：成功 ===")
    return true
end

--- 获取或初始化当前玩家的新手引导状态。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return table state 当前玩家的新手引导状态表
local function GetTutorialState(controller)
    --[[ output log disabled ]]
    local state = controller._NewPlayerTutorialState -- 当前玩家的本地引导状态
    if state == nil then
        state = { started = false, skipped = false, stage = "idle", care = {}, ui = nil } -- 新建本局引导状态
        controller._NewPlayerTutorialState = state
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return state
end

--- 判断一个UI实例是否仍然有效。
--- @param widget UUserWidget 新手引导UI实例
--- @return boolean valid UI实例是否有效
local function IsWidgetValid(widget)
    local valid = widget ~= nil -- UI基础有效性结果
    if valid and UE and UE.IsValid then
        local validOk, validResult = pcall(function() -- UE.IsValid调用结果及错误信息
            return UE.IsValid(widget)
        end)
        if validOk then
            valid = validResult == true
        end
    end
    return valid
end

--- 加载新手引导UI蓝图类。
--- @return UClass|nil widgetClass 新手引导UI类
local function LoadTutorialUIClass()
    local funcName = "LoadTutorialUIClass" -- 当前函数名
    --[[ output log disabled ]]
    local pathOk, fullPath = pcall(function() -- 资源完整路径获取结果及错误信息
        return UGCGameSystem.GetUGCResourcesFullPath(TUTORIAL_UI_CLASS_PATH)
    end)
    --[[ output log disabled ]]
    if not pathOk or not fullPath then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 获取新手引导UI完整路径失败")
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [加载新手引导UI类]完毕：失败 ===")
        return nil
    end

    local loadOk, widgetClass = pcall(function() -- UI类加载结果及错误信息
        return UE.LoadClass(fullPath)
    end)
    --[[ output log disabled ]]
    if not loadOk or not widgetClass then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 加载新手引导UI类失败")
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [加载新手引导UI类]完毕：失败 ===")
        return nil
    end

    --[[ output log disabled ]]
    return widgetClass
end

--- 获取或创建当前玩家的新手引导面板。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return UUserWidget|nil tutorialUI 新手引导UI实例
local function EnsureTutorialUI(controller)
    local funcName = "EnsureTutorialUI" -- 当前函数名
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if not IsClientController(controller, funcName) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 端侧校验未通过，未创建新手引导UI")
        return nil
    end

    local state = GetTutorialState(controller) -- 当前玩家的引导状态
    if IsWidgetValid(state.ui) then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return state.ui
    elseif state.ui ~= nil then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 已有UI实例失效，准备重新创建")
        state.ui = nil
    end

    local widgetClass = LoadTutorialUIClass() -- 新手引导UI蓝图类
    if not widgetClass then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 新手引导UI类不可用，交由调用方降级")
        return nil
    end

    local createOk, tutorialUI = pcall(function() -- UI实例创建结果及错误信息
        return UserWidget.NewWidgetObjectBP(controller, widgetClass)
    end)
    --[[ output log disabled ]]
    if not createOk or not tutorialUI then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 新手引导UI实例创建失败")
        return nil
    end

    local addOk, addError = pcall(function() -- UI加入视口结果及错误信息
        tutorialUI:AddToViewport(TUTORIAL_UI_ZORDER)
    end)
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: addOk=" .. tostring(addOk) .. ", error=" .. tostring(addError) .. ", zOrder=" .. tostring(TUTORIAL_UI_ZORDER))
    if not addOk then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 新手引导UI加入视口失败")
        return nil
    end

    local callbackOk, callbackError = pcall(function() -- UI业务回调绑定结果及错误信息
        if not tutorialUI.SetCallbacks then
            error("NewPlayerTutorialUI.SetCallbacks不可用")
        end
        tutorialUI:SetCallbacks(
            function() -- 继续按钮回调
                NewPlayerTutorial.OnTutorialPanelNext(controller)
            end,
            function() -- 跳过按钮回调
                NewPlayerTutorial.Skip(controller)
            end,
            function() -- 强引导推进校验：当前步骤未完成时返回 false
                return NewPlayerTutorial.CanProceedFromPanel(controller)
            end
        )
    end)
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: callbackOk=" .. tostring(callbackOk) .. ", error=" .. tostring(callbackError))
    if not callbackOk then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 新手引导UI业务回调绑定失败")
        return nil
    end

    state.ui = tutorialUI
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return tutorialUI
end

--- 使用旧TipsUI作为面板创建失败时的降级提示。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @param message string 提示内容
--- @param duration number 提示显示时长
--- @return boolean shown 是否完成降级提示调用
local function ShowTipsFallback(controller, message, duration)
    local funcName = "ShowTipsFallback" -- 当前函数名
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    local showOk, showResult = pcall(function() -- TipsUI显示调用及错误信息
        return TipsPopupHelper.Show(controller, message, duration or TUTORIAL_MESSAGE_DURATION)
    end)
    --[[ output log disabled ]]
    if not showOk then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 降级Tips显示失败，error=" .. tostring(showResult))
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [显示降级Tips]完毕：失败 ===")
        return false
    end
    --[[ output log disabled ]]
    return true
end

--- 把当前步骤同步到主界面常驻任务提示（OpenShop.NowMisson）。
--- 引导未完成期间，即使引导弹窗被关闭、正在传送或暂时无法弹出，玩家也能看到当前目标；
--- 跳过/完成后由 TutorialMissionTracker.Finish() 永久收起，本次对局不再展示。
--- @param currentStep number 当前步骤序号
--- @return boolean updated 是否完成同步
local function UpdateMissionHint(currentStep)
    if TutorialMissionTracker.IsFinished() then
        return false
    end
    local step = math.max(math.floor(tonumber(currentStep) or 1), 1) -- 归一化后的当前步骤
    local hint = TUTORIAL_MISSION_TEXT[step] or TUTORIAL_MISSION_FALLBACK -- 当前步骤的目标文本
    local updated = TutorialMissionTracker.SetMission(TUTORIAL_MISSION_PREFIX .. hint) -- 常驻提示写入结果
    --[[ output log disabled ]]
    return updated
end

--- 更新并显示完整的新手引导面板，失败时降级到TipsUI。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @param message string 当前任务说明
--- @param duration number 降级Tips显示时长
--- @param title string 引导标题
--- @param stepText string 当前步骤文本
--- @param currentStep number 当前步骤序号
--- @param totalSteps number 总步骤数
--- @return boolean shown 是否完成引导内容显示
local function ShowMessage(controller, message, duration, title, stepText, currentStep, totalSteps)
    local funcName = "ShowMessage" -- 当前函数名
    --[[ output log disabled ]]
    --[[ output log disabled ]]





    if not IsClientController(controller, funcName) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 端侧校验未通过，未显示新手引导面板")
        return false
    end

    -- 先同步主界面常驻任务提示：弹窗后续即使降级成Tips或创建失败，提示条也已经显示当前目标
    UpdateMissionHint(currentStep)

    -- 场景指引：把当前步骤落到实际场景（目标头顶标记 + 屏幕边缘导航箭头）。
    -- 放在布局切换与面板创建之前，保证即使面板降级/创建失败，场景里也有可见指引。
    local sceneStep = math.max(math.floor(tonumber(currentStep) or 1), 1) -- 归一化后的步骤序号
    local sceneAreaKey = TUTORIAL_SCENE_AREA[sceneStep] -- 当前步骤对应的场景区域
    if sceneAreaKey then
        local guideOk, guideError = pcall(function() -- 场景指引显示保护结果
            TutorialSceneGuide.ShowStep(controller, sceneAreaKey)
        end)
        if not guideOk then
            ugcprint("【NewPlayerTutorial+ShowMessage】错误: 场景指引显示失败, error=" .. tostring(guideError))
        end
    end

    if controller._NewPlayerTutorialHatchActive == true then
        controller._NewPlayerTutorialPendingShow = {
            message = message,
            duration = duration,
            title = title,
            stepText = stepText,
            currentStep = currentStep,
            totalSteps = totalSteps,
        }
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】分支: 孵化序列进行中，延迟显示引导, title=" .. tostring(title) .. ", stepText=" .. tostring(stepText))
        return true
    end

    -- 教程已完成/已跳过（含直接跳过）时不再切回教程布局：
    -- 完成面板、惊喜礼盒收益到账、孵化结束后补弹等消息可能在收尾之后才到达，
    -- 若继续切教程布局，会把刚恢复的默认主界面 HUD 又盖回去，且之后没有任何地方再恢复
    -- （表现为「教程过完仍停在带攻击键的原生布局」）。
    local state = GetTutorialState(controller) -- 当前玩家的引导状态
    local tutorialEnded = state.skipped == true or state.stage == "complete" or state.stage == "skipped" -- 教程是否已收尾
    if not tutorialEnded then
        local layoutSwitched = SetTutorialWidgetLayout(controller) -- 新手引导展示前的主界面布局切换结果
        --[[ output log disabled ]]
    else
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】分支: 教程已收尾，不再切换教程布局, stage=" .. tostring(state.stage) .. ", skipped=" .. tostring(state.skipped))
    end

    local tutorialUI = EnsureTutorialUI(controller) -- 当前玩家的新手引导UI实例
    if tutorialUI then
        local panelOk, panelError = pcall(function() -- 面板更新与显示结果及错误信息
            local updateOk = tutorialUI:UpdateStep(title, stepText, message, currentStep, totalSteps)
            if not updateOk then
                error("NewPlayerTutorialUI.UpdateStep返回失败")
            end
            local showOk = tutorialUI:ShowTutorial()
            if not showOk then
                error("NewPlayerTutorialUI.ShowTutorial返回失败")
            end
        end)
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: panelOk=" .. tostring(panelOk) .. ", error=" .. tostring(panelError))
        if panelOk then
            --[[ output log disabled ]]
            --[[ output log disabled ]]
            return true
        else
            ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 完整面板更新失败，准备降级到TipsUI")
        end
    else
        --[[ output log disabled ]]
    end

    local fallbackShown = ShowTipsFallback(controller, message, duration) -- 降级Tips显示结果
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [显示新手引导面板]完毕：" .. (fallbackShown and "降级成功" or "失败") .. " ===")
    return fallbackShown
end

--- 隐藏当前玩家的新手引导面板。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return boolean hidden 是否完成隐藏
local function HideTutorialUI(controller)
    local funcName = "HideTutorialUI" -- 当前函数名
    --[[ output log disabled ]]
    if not IsClientController(controller, funcName) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 端侧校验未通过，未隐藏UI")
        return false
    end
    local state = GetTutorialState(controller) -- 当前玩家的引导状态
    if not IsWidgetValid(state.ui) then
        --[[ output log disabled ]]
        local layoutRestored = RestoreDefaultWidgetLayout(controller) -- UI失效时的默认主界面恢复结果
        --[[ output log disabled ]]
        return layoutRestored
    end

    local hideOk, hideError = pcall(function() -- UI隐藏调用结果及错误信息
        if state.ui.HideTutorial then
            local result = state.ui:HideTutorial()
            if result == false then
                error("NewPlayerTutorialUI.HideTutorial返回失败")
            end
        elseif state.ui.SetVisibility then
            state.ui:SetVisibility(2)
        else
            error("新手引导UI缺少隐藏接口")
        end
    end)
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: hideOk=" .. tostring(hideOk) .. ", error=" .. tostring(hideError))
    if not hideOk then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 隐藏新手引导UI失败")
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [隐藏新手引导UI]完毕：失败 ===")
        return false
    end
    local layoutRestored = RestoreDefaultWidgetLayout(controller) -- 引导UI消失后的默认主界面布局恢复结果
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return layoutRestored
end

--- 进入孵化序列：隐藏当前引导面板（避免遮挡开蛋动画），并延迟孵化期间产生的引导消息。
--- 注意：结束后不会自动把旧面板弹回来，见 EndHatchSequence。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @param reason string 孵化序列来源
--- @return boolean started 是否成功进入暂停状态
function NewPlayerTutorial.BeginHatchSequence(controller, reason)
    local funcName = "BeginHatchSequence" -- 当前函数名
    if not IsClientController(controller, funcName) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 端侧校验未通过，未暂停新手引导")
        return false
    end

    local state = GetTutorialState(controller) -- 当前玩家的引导状态
    local hatchReason = tostring(reason or "HatchSequence") -- 本次孵化序列来源
    controller._NewPlayerTutorialHatchActive = true
    controller._NewPlayerTutorialHatchReason = hatchReason
    controller._NewPlayerTutorialHatchSuspendedUI = false
    controller._NewPlayerTutorialPendingShow = nil

    local suspended = false -- 本次是否对引导面板执行了隐藏（仅用于日志，不再作为"结束后恢复"的依据）
    if IsWidgetValid(state.ui) then
        local hideOk, hideError = pcall(function() -- 孵化期间隐藏引导面板
            if state.ui.HideTutorial then
                local result = state.ui:HideTutorial()
                if result == false then
                    error("HideTutorial返回失败")
                end
            elseif state.ui.SetVisibility then
                state.ui:SetVisibility(2)
            else
                error("新手引导UI缺少隐藏接口")
            end
        end)
        suspended = hideOk == true
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: hideOk=" .. tostring(hideOk) .. ", error=" .. tostring(hideError) .. ", reason=" .. hatchReason)
    end

    -- 🔴 开蛋不再登记"待恢复的面板"：原先只判 UI 实例是否有效，跳过/完成后面板虽已隐藏、
    -- 实例仍活着，于是被标记 suspendedUI=true，关蛋后 EndHatchSequence 无条件 ShowTutorial，
    -- 表现为「商城买蛋确认后新手引导又弹出来」。现在开蛋只负责隐藏，结束后不再把旧面板弹回。
    controller._NewPlayerTutorialHatchSuspendedUI = false

    ugcprint("【NewPlayerTutorial+" .. funcName .. "】出口: hatchActive=true, hiddenUI=" .. tostring(suspended) .. ", 不登记待恢复面板, reason=" .. hatchReason)
    return true
end

--- 结束孵化序列：只显示孵化期间被延迟的引导消息（如首次领养后的欢迎引导），不再恢复开蛋前隐藏的旧面板。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @param reason string 孵化序列结束来源
--- @return boolean resumed 是否完成引导恢复处理
function NewPlayerTutorial.EndHatchSequence(controller, reason)
    local funcName = "EndHatchSequence" -- 当前函数名
    if not IsClientController(controller, funcName) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 端侧校验未通过，未恢复新手引导")
        return false
    end

    local pendingShow = controller._NewPlayerTutorialPendingShow -- 孵化期间被延迟的引导消息
    local hatchReason = tostring(controller._NewPlayerTutorialHatchReason or "Unknown") -- 本次孵化序列来源
    local endReason = tostring(reason or "HatchSequenceEnd") -- 本次结束来源

    -- 教程已收尾（完成/跳过）时，孵化期间攒下的旧引导一律丢弃：
    -- 关蛋后不再把已完成步骤的面板弹回来，也不再把主界面切回教程布局。
    local tutorialState = GetTutorialState(controller) -- 当前玩家的引导状态
    local tutorialEnded = tutorialState.skipped == true or tutorialState.stage == "complete" or tutorialState.stage == "skipped" -- 教程是否已收尾
    if tutorialEnded and pendingShow then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】分支: 教程已收尾，丢弃孵化期间延迟的旧引导, stage=" .. tostring(tutorialState.stage))
        pendingShow = nil
    end

    controller._NewPlayerTutorialHatchActive = false
    controller._NewPlayerTutorialHatchReason = nil
    controller._NewPlayerTutorialHatchSuspendedUI = false
    controller._NewPlayerTutorialPendingShow = nil

    if pendingShow then
        local shown = ShowMessage(
            controller,
            pendingShow.message,
            pendingShow.duration,
            pendingShow.title,
            pendingShow.stepText,
            pendingShow.currentStep,
            pendingShow.totalSteps
        )
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】出口: 已恢复延迟引导, shown=" .. tostring(shown) .. ", hatchReason=" .. hatchReason .. ", endReason=" .. endReason)
        return shown
    end

    ugcprint("【NewPlayerTutorial+" .. funcName .. "】出口: 无待显示引导，不回弹旧面板, hatchReason=" .. hatchReason .. ", endReason=" .. endReason)
    return true
end

--- 生成统一格式的步骤文本。
--- @param currentStep number 当前步骤序号
--- @return string stepText 步骤显示文本
local function BuildStepText(currentStep)
    local step = math.max(math.floor(tonumber(currentStep) or 1), 1) -- 归一化后的当前步骤
    return string.format("第 %d / %d 步", step, TUTORIAL_TOTAL_STEPS)
end

--- 获取下一项尚未完成的护理类型。
--- @param state table 当前玩家的新手引导状态
--- @return string|nil careType 下一项护理类型
local function GetNextCareType(state)
    --[[ output log disabled ]]
    for _, careType in ipairs(CARE_TYPE_ORDER) do -- careType 当前遍历的护理类型
        local completed = state.care[careType] == true -- 当前护理是否已完成
        --[[ output log disabled ]]
        if not completed then
            --[[ output log disabled ]]
            return careType
        end
    end
    --[[ output log disabled ]]
    return nil
end

--- 标记首次领养弹窗已展示，作为本局新手引导候选标记。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return boolean marked 是否成功标记
function NewPlayerTutorial.MarkFirstAdoptPrompt(controller)
    --[[ output log disabled ]]
    if not IsClientController(controller, "MarkFirstAdoptPrompt") then
        ugcprint("【NewPlayerTutorial+MarkFirstAdoptPrompt】错误: 端侧校验未通过，未标记引导候选")
        return false
    end
    controller._NewPlayerTutorialCandidate = true -- 当前控制器是否为首次领养引导候选
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return true
end

--- 在首次领养完成后启动首轮新手引导。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return boolean started 是否启动或已处于启动状态
function NewPlayerTutorial.BeginAfterAdopt(controller)
    --[[ output log disabled ]]
    if not IsClientController(controller, "BeginAfterAdopt") then
        ugcprint("【NewPlayerTutorial+BeginAfterAdopt】错误: 端侧校验未通过，未启动引导")
        return false
    end

    -- 🔴 只有「首次领养」那次开蛋的孵化结果关闭时才允许启动新手引导。
    -- 买蛋、道具兑换、教程奖励等开蛋共用同一条 ClientOpenChongWuChouQu → ChongWuChouQu → ChonWuFuHua 链路，
    -- 原先只靠 _NewPlayerTutorialCandidate（首次领养弹窗时置位、永不清除）判断，
    -- 一旦首次领养那次没把引导启动起来（例如抽到的宠物 modelName 为空、走了 ChongWuChouQu 无预览分支），
    -- 之后第一次买蛋关闭孵化界面就会凭空弹出「欢迎来到宠物乐园」。
    -- 来源标志由服务端开蛋 RPC 传入，每次开蛋都会重写，故这里直接一次性消费。
    if controller._NewPlayerTutorialEggIsFirstAdopt ~= true then
        ugcprint("【NewPlayerTutorial+BeginAfterAdopt】分支: 本次开蛋来源非首次领养，不启动新手引导")
        controller._NewPlayerTutorialEggIsFirstAdopt = false -- 清除遗留的来源标记
        return false
    end
    controller._NewPlayerTutorialEggIsFirstAdopt = false -- 一次性消费本次开蛋来源标记
    local candidate = controller._NewPlayerTutorialCandidate == true -- 当前玩家是否由首次领养流程进入
    --[[ output log disabled ]]
    if not candidate then
        --[[ output log disabled ]]
        return false
    end

    local state = GetTutorialState(controller) -- 当前玩家的本局引导状态
    if state.skipped then
        --[[ output log disabled ]]
        return true
    end
    if state.started then
        --[[ output log disabled ]]
        return true
    end

    state.started = true
    state.stage = "intro"
    state.care = {}
    TutorialMissionTracker.Reset() -- 新一局引导：解除上一次的跳过/完成封锁，允许重新显示常驻任务提示
    local message = "欢迎来到宠物乐园！完成入门挑战，学习照料宠物，成为一名合格的宠物管理员吧！第一步：前往食品区，完成一次宠物投喂。" -- 首条引导内容
    local shown = ShowMessage(controller, message, TUTORIAL_MESSAGE_DURATION, "欢迎来到宠物乐园", BuildStepText(1), 1, TUTORIAL_TOTAL_STEPS) -- 首条面板显示结果
    --[[ output log disabled ]]
    ugcprint("【NewPlayerTutorial+BeginAfterAdopt】=== [启动领养后新手引导]完毕：" .. (shown and "成功" or "失败") .. " ===")
    return shown
end

--- 处理一次护理完成事件，并推动护理引导阶段。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @param careType string 护理类型，支持Feed、Clean、Play
--- @return boolean handled 是否被本次引导处理
function NewPlayerTutorial.OnCareCompleted(controller, careType)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if not IsClientController(controller, "OnCareCompleted") then
        ugcprint("【NewPlayerTutorial+OnCareCompleted】错误: 端侧校验未通过，未处理护理事件")
        return false
    end
    local state = GetTutorialState(controller) -- 当前玩家的本局引导状态
    if state.skipped then
        --[[ output log disabled ]]
        return true
    end
    if not state.started then
        --[[ output log disabled ]]
        return false
    end
    if state.stage == "complete" then
        --[[ output log disabled ]]
        return true
    end
    local careText = CARE_TYPE_TEXT[careType] -- 当前护理类型的显示文本
    if not careText then
        ugcprint("【NewPlayerTutorial+OnCareCompleted】错误: 未知护理类型，careType=" .. tostring(careType))
        return false
    end
    if state.care[careType] == true then
        --[[ output log disabled ]]
        return true
    end

    state.care[careType] = true
    --[[ output log disabled ]]
    local nextCareType = GetNextCareType(state) -- 下一项未完成护理类型
    if nextCareType then
        local nextStep = CARE_NEXT_STEP[careType] or 2 -- 下一项面板步骤
        local nextAreaName = CARE_TYPE_AREA[nextCareType] -- 下一项护理对应的传送区域
        local teleportRequested = RequestTutorialTeleport(controller, nextAreaName) -- 传送到下一项护理区域
        --[[ output log disabled ]]
        local message = CARE_COMPLETE_MESSAGE[careType] or ("已完成" .. careText .. "，请前往下一处照料区域。") -- 下一步引导内容
        local title = CARE_COMPLETE_TITLE[careType] or "照料完成" -- 下一步面板标题
        local shown = ShowMessage(controller, message, TUTORIAL_MESSAGE_DURATION, title, BuildStepText(nextStep), nextStep, TUTORIAL_TOTAL_STEPS) -- 下一步面板显示结果
        --[[ output log disabled ]]
    else
        state.stage = "work"
        local teleportRequested = RequestTutorialTeleport(controller, "Work") -- 三项护理完成后传送到打工区
        --[[ output log disabled ]]
        local message = "互动完成！宠物收获了满满的快乐！三项基础照料已全部完成。接下来前往初级打工区，点击【继续】，挑选参与打工的宠物。" -- 打工准备阶段引导内容
        local shown = ShowMessage(controller, message, TUTORIAL_MESSAGE_DURATION, "互动完成", BuildStepText(4), 4, TUTORIAL_TOTAL_STEPS) -- 打工准备面板显示结果
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    return true
end

--- 强引导：校验当前步骤是否允许点「继续」推进。
--- 由面板在点击继续时先调用；返回 false 时面板只弹提示、不隐藏、不推进。
--- @param controller UGCPlayerController_C 玩家控制器
--- @return boolean allow 是否允许推进
function NewPlayerTutorial.CanProceedFromPanel(controller)
    local state = GetTutorialState(controller) -- 当前玩家的本局引导状态
    if state.skipped or not state.started then
        return true
    end
    if state.stage == "work" then
        -- 第 4 步：必须先走到初级打工区
        if not IsPlayerNearWorkArea(controller) then
            ShowTipsFallback(controller, "请先前往初级打工区，靠近打工台后再点继续", TUTORIAL_MESSAGE_DURATION)
            return false
        end
        return true
    end
    if state.stage == "work_ready" then
        -- 第 5 步：必须先点【开始打工】，由 OnWorkStarted 自动推进
        ShowTipsFallback(controller, "请先点击【开始打工】，完成后再点继续", TUTORIAL_MESSAGE_DURATION)
        return false
    end
    return true
end

--- 处理新手引导面板的继续按钮。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return boolean handled 是否完成处理
function NewPlayerTutorial.OnTutorialPanelNext(controller)
    --[[ output log disabled ]]
    if not IsClientController(controller, "OnTutorialPanelNext") then
        ugcprint("【NewPlayerTutorial+OnTutorialPanelNext】错误: 端侧校验未通过，未处理继续按钮")
        return false
    end
    local state = GetTutorialState(controller) -- 当前玩家的本局引导状态
    if state.skipped then
        --[[ output log disabled ]]
        return true
    end
    if not state.started then
        --[[ output log disabled ]]
        return false
    end
    if state.stage == "intro" then
        local teleportRequested = RequestTutorialTeleport(controller, "Feed") -- 首条引导确认后传送到喂食区
        --[[ output log disabled ]]
        if not teleportRequested then
            ugcprint("【NewPlayerTutorial+OnTutorialPanelNext】错误: 首条引导传送请求失败，保留当前阶段")
            return false
        end
        state.stage = "care"
        local hidden = HideTutorialUI(controller) -- 传送后隐藏首条引导面板
        --[[ output log disabled ]]
        return hidden
    elseif state.stage == "work" then
        -- 强引导：第 4 步要求玩家真的走到初级打工区，未到达时只提示，不推进也不关面板
        if not IsPlayerNearWorkArea(controller) then
            ShowTipsFallback(controller, "请先前往初级打工区，靠近打工台后再点继续", TUTORIAL_MESSAGE_DURATION)
            ugcprint("【NewPlayerTutorial+OnTutorialPanelNext】分支: 玩家尚未到达初级打工区，保留第 4 步面板")
            return false
        end
        state.stage = "work_ready"
        local message = "挑选一只心仪的宠物，点击【开始打工】，赚取乐园收益吧！" -- 选择宠物阶段引导内容
        local shown = ShowMessage(controller, message, TUTORIAL_MESSAGE_DURATION, "选择宠物", BuildStepText(5), 5, TUTORIAL_TOTAL_STEPS) -- 选择宠物面板显示结果
        --[[ output log disabled ]]
        return shown
    elseif state.stage == "rewarded" then
        state.stage = "complete"
        TutorialMissionTracker.Finish() -- 引导已完成：本次对局不再显示常驻任务提示（先于完成面板写入，避免第8步再置一次）
        local rewardRequested = RequestTutorialReward(controller, "complete") -- 完成教程后的金币奖励请求结果
        local message = rewardRequested
            and "入门挑战全部完成！10000金币奖励正在发放。继续照顾宠物、积累经验，向优秀宠物管理员迈进吧！"
            or "入门挑战全部完成！金币奖励请求发送失败，请稍后重试或查看日志。" -- 引导完成内容
        local shown = ShowMessage(controller, message, TUTORIAL_MESSAGE_DURATION, "新手引导完成", BuildStepText(8), 8, TUTORIAL_TOTAL_STEPS) -- 完成面板显示结果
        ugcprint("【NewPlayerTutorial+OnTutorialPanelNext】数据: rewardRequested=" .. tostring(rewardRequested) .. ", claimReason=complete")
        return shown
    elseif state.stage == "complete" then
        local hidden = HideTutorialUI(controller) -- 完成面板隐藏结果
        pcall(function()
            TutorialSceneGuide.Hide(controller) -- 引导收尾：清掉场景里的头顶标记与导航箭头
        end)
        local helpShown = OpenMainHelpUI(controller, "complete") -- 完成教程后游戏百科显示结果
        -- 游戏百科 Construct 会把主界面切到 ShanDian 布局，这里在最后再收敛一次，
        -- 保证关闭引导/百科后回到正常常态的主界面布局。
        local layoutRestored = RestoreDefaultWidgetLayout(controller) -- 收尾后强制回到默认主界面布局
        ScheduleLayoutRestore(controller, 0.3, "TutorialCompleteRecheck") -- 异步加载乱序兜底：稍后再收敛一次最终态
        ugcprint("【NewPlayerTutorial+OnTutorialPanelNext】数据: hidden=" .. tostring(hidden) .. ", helpShown=" .. tostring(helpShown) .. ", layoutRestored=" .. tostring(layoutRestored) .. ", openReason=complete")
        return hidden and helpShown
    elseif state.stage == "work_ready" then
        -- 强引导：第 5 步要求玩家真的点了【开始打工】，未完成时只提示，不关闭面板
        ShowTipsFallback(controller, "请先点击【开始打工】，完成后再点继续", TUTORIAL_MESSAGE_DURATION)
        ugcprint("【NewPlayerTutorial+OnTutorialPanelNext】分支: 第 5 步尚未开始打工，保留面板")
        return false
    else
        local hidden = HideTutorialUI(controller) -- 当前提示隐藏结果
        --[[ output log disabled ]]
        return hidden
    end
end

--- 处理跳过新手引导。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return boolean skipped 是否成功标记跳过
function NewPlayerTutorial.Skip(controller)
    --[[ output log disabled ]]
    if not IsClientController(controller, "Skip") then
        ugcprint("【NewPlayerTutorial+Skip】错误: 端侧校验未通过，未跳过引导")
        return false
    end
    local state = GetTutorialState(controller) -- 当前玩家的本局引导状态
    state.started = true
    state.skipped = true
    state.stage = "skipped"
    controller._NewPlayerTutorialPendingShow = nil -- 跳过时清掉孵化期间延迟的旧引导，避免关蛋后又把面板弹回来
    TutorialMissionTracker.Finish() -- 跳过引导：本次对局不再显示常驻任务提示
    pcall(function()
        TutorialSceneGuide.Hide(controller) -- 跳过引导：清掉场景里的头顶标记与导航箭头
    end)
    local rewardRequested = RequestTutorialReward(controller, "skip") -- 跳过教程后的金币奖励请求结果
    local hidden = HideTutorialUI(controller) -- 跳过后面板隐藏结果
    local helpShown = OpenMainHelpUI(controller, "skip") -- 跳过教程后游戏百科显示结果
    -- 游戏百科 Construct 会把主界面切到 ShanDian 布局，这里在最后再收敛一次，
    -- 保证关闭引导/百科后回到正常常态的主界面布局。
    local layoutRestored = RestoreDefaultWidgetLayout(controller) -- 跳过收尾后强制回到默认主界面布局
    ScheduleLayoutRestore(controller, 0.3, "TutorialSkipRecheck") -- 异步加载乱序兜底：稍后再收敛一次最终态
    ugcprint("【NewPlayerTutorial+Skip】数据: rewardRequested=" .. tostring(rewardRequested) .. ", hidden=" .. tostring(hidden) .. ", helpShown=" .. tostring(helpShown) .. ", layoutRestored=" .. tostring(layoutRestored) .. ", claimReason=skip, self=" .. tostring(controller) .. ", HasAuthority=false")
    ugcprint("【NewPlayerTutorial+Skip】=== [跳过新手引导]完毕：" .. (hidden and helpShown and "成功" or "失败") .. " ===")
    return hidden and helpShown
end

--- 处理一次打工开始事件。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return boolean handled 是否被本次引导处理
function NewPlayerTutorial.OnWorkStarted(controller)
    --[[ output log disabled ]]
    if not IsClientController(controller, "OnWorkStarted") then
        ugcprint("【NewPlayerTutorial+OnWorkStarted】错误: 端侧校验未通过，未处理打工事件")
        return false
    end
    local state = GetTutorialState(controller) -- 当前玩家的本局引导状态
    if state.skipped then
        --[[ output log disabled ]]
        return true
    end
    if not state.started then
        --[[ output log disabled ]]
        return false
    end
    if state.stage == "complete" then
        --[[ output log disabled ]]
        return true
    end

    state.stage = "surprise_box"
    local teleportRequested = RequestTutorialTeleport(controller, "SurpriseBox") -- 打工开始后传送到惊喜礼盒攻击区域
    ugcprint("【NewPlayerTutorial+OnWorkStarted】数据: self=" .. tostring(controller) .. ", HasAuthority=false, areaName=SurpriseBox, teleportRequested=" .. tostring(teleportRequested))
    if not teleportRequested then
        ugcprint("【NewPlayerTutorial+OnWorkStarted】错误: 惊喜礼盒区域传送请求失败，继续显示攻击引导")
    else
        ugcprint("【NewPlayerTutorial+OnWorkStarted】分支: 惊喜礼盒区域传送请求已发送")
    end
    local message = "打工已开始！宠物会自动完成工作。现在前往惊喜礼盒，使用武器攻击礼盒，即可按伤害获得金币收益！" -- 惊喜礼盒收益引导内容
    local shown = ShowMessage(controller, message, TUTORIAL_MESSAGE_DURATION, "攻击惊喜礼盒", BuildStepText(6), 6, TUTORIAL_TOTAL_STEPS) -- 惊喜礼盒引导面板显示结果
    --[[ output log disabled ]]
    ugcprint("【NewPlayerTutorial+OnWorkStarted】=== [处理打工开始]完毕：" .. (shown and "成功" or "失败") .. " ===")
    return shown
end

--- 处理一次惊喜礼盒金币到账事件，展示实际收益并等待玩家确认完成。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @param rewardGold number 本次从惊喜礼盒获得的金币
--- @return boolean handled 是否被本次引导处理
function NewPlayerTutorial.OnSurpriseBoxReward(controller, rewardGold)
    ugcprint("【NewPlayerTutorial+OnSurpriseBoxReward】=== [处理惊喜礼盒收益]开始 ===")
    if not IsClientController(controller, "OnSurpriseBoxReward") then
        ugcprint("【NewPlayerTutorial+OnSurpriseBoxReward】错误: 端侧校验未通过，未处理惊喜礼盒收益事件")
        return false
    end
    local state = GetTutorialState(controller) -- 当前玩家的本局引导状态
    if state.skipped then
        ugcprint("【NewPlayerTutorial+OnSurpriseBoxReward】分支: 玩家已跳过新手引导")
        return true
    end
    if not state.started then
        ugcprint("【NewPlayerTutorial+OnSurpriseBoxReward】分支: 新手引导尚未开始")
        return false
    end
    if state.stage == "rewarded" or state.stage == "complete" then
        ugcprint("【NewPlayerTutorial+OnSurpriseBoxReward】分支: 惊喜礼盒收益步骤已完成, stage=" .. tostring(state.stage))
        return true
    end
    if state.stage ~= "surprise_box" then
        ugcprint("【NewPlayerTutorial+OnSurpriseBoxReward】分支: 当前阶段不等待惊喜礼盒收益, stage=" .. tostring(state.stage))
        return false
    end

    state.stage = "rewarded"
    local goldValue = math.max(math.floor(tonumber(rewardGold) or 0), 0) -- 归一化后的惊喜礼盒金币奖励
    local message = string.format("攻击成功！本次从惊喜礼盒获得金币 +%d。持续提升战力，就能通过攻击礼盒获得更多收益！", goldValue) -- 惊喜礼盒收益到账内容
    local shown = ShowMessage(controller, message, TUTORIAL_MESSAGE_DURATION, "礼盒收益到账", BuildStepText(7), 7, TUTORIAL_TOTAL_STEPS) -- 惊喜礼盒收益面板显示结果
    ugcprint("【NewPlayerTutorial+OnSurpriseBoxReward】数据: rewardGold=" .. tostring(goldValue) .. ", self=" .. tostring(controller) .. ", HasAuthority=false")
    ugcprint("【NewPlayerTutorial+OnSurpriseBoxReward】=== [处理惊喜礼盒收益]完毕：" .. (shown and "成功" or "失败") .. " ===")
    return shown
end

--- 引导阶段推进顺序，用于把当前 stage 折算成"第几步已完成"
local MISSION_STAGE_ORDER = { idle = 0, intro = 1, care = 2, work = 3, work_ready = 4, surprise_box = 5, rewarded = 6, complete = 7, skipped = 7 } -- 阶段 → 进度序号

--- 查询新手引导 7 个步骤的完成状态，供任务列表「新手任务」页签展示。
--- 步骤口径与 TUTORIAL_MISSION_TEXT[1..7] 一一对应：前 3 步看 care 三项，
--- 第 4~7 步按 stage 推进判定；引导被跳过时视为全部完成（本局不再需要做）。
--- @param controller UGCPlayerController_C 玩家控制器
--- @return boolean[] 7 个布尔值，未开始引导时全部为 false
function NewPlayerTutorial.GetMissionProgress(controller)
    local result = {} -- 7 步完成状态
    for index = 1, 7 do
        result[index] = false
    end
    local state = controller and controller._NewPlayerTutorialState or nil -- 当前玩家的本局引导状态
    if not state then
        return result
    end
    if state.skipped then
        for index = 1, 7 do
            result[index] = true
        end
        return result
    end
    local care = state.care or {} -- 三项目常护理完成标记
    result[1] = care.Feed == true
    result[2] = care.Clean == true
    result[3] = care.Play == true
    local stageIndex = MISSION_STAGE_ORDER[tostring(state.stage or "idle")] or 0 -- 当前阶段在推进链上的位置
    -- 第 4 步「挑选宠物」在进入 work 阶段即算完成；第 5 步「开始打工」在 work_ready 算完成；
    -- 第 6 步「惊喜礼盒」只有推进到 rewarded 才算完成（surprise_box 表示正在进行第 6 步）；
    -- 第 7 步「领取收益」要等 complete 才算完成。
    result[4] = stageIndex >= 3
    result[5] = stageIndex >= 4
    result[6] = stageIndex >= 6
    result[7] = stageIndex >= 7
    return result
end

return NewPlayerTutorial
