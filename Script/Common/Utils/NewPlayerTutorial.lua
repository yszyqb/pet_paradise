local TipsPopupHelper = require("Script.Common.UI.TipsPopupHelper") -- 新手引导降级提示工具
local TutorialMissionTracker = require("Script.Common.Utils.TutorialMissionTracker") -- 主界面「当前任务」常驻提示（OpenShop.NowMisson）
local WidgetLayoutHelper = require("Script.Common.Utils.WidgetLayoutHelper") -- 主界面布局统一切换器（幂等 + 失败重试 + 延迟兜底）

local NewPlayerTutorial = {} -- 新手引导状态机模块
local CARE_TYPE_ORDER = { "Feed", "Clean", "Play" } -- 首轮引导要求完成的护理类型顺序
local CARE_NEXT_STEP = { Feed = 2, Clean = 3, Play = 4 } -- 护理完成后的下一步序号
local TUTORIAL_AREA_POSITIONS = { Feed = true, Clean = true, Play = true, Work = true, SurpriseBox = true } -- 服务端允许的新手引导传送区域
local SceneGuide = require("Script.Common.Utils.TutorialSceneGuide")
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
local TUTORIAL_UI_CLASS_PATH = "Asset/Blueprint/Prefabs/UI/NewPlayerTutorialPanelMCP.NewPlayerTutorialPanelMCP_C" -- 新手引导UI类路径
local TUTORIAL_UI_ZORDER = 1100 -- 新手引导UI视口层级
local TUTORIAL_WIDGET_LAYOUT_PATH = "Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C" -- 新手引导期间使用的和平主界面布局路径
local DEFAULT_WIDGET_LAYOUT_PATH = "Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C" -- 非终态隐藏时恢复的默认主界面布局路径
local GAMEPLAY_WIDGET_LAYOUT_PATH = "Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C" -- 教程收尾后恢复的游玩布局（与开局 OBTimer / 全工程一致，保留操作按钮并隐藏开火键/武器/罗盘）
local LAYOUT_RETRY_DELAY = 0.5 -- 布局恢复失败后的单次延迟重试间隔（秒）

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

--- 递增教程本地布局纪元，使在途的失败重试回调失效。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return number epoch 新的布局纪元
local function BumpLayoutEpoch(controller)
    local epoch = (controller._NewPlayerTutorialLayoutEpoch or 0) + 1 -- 新的布局纪元
    controller._NewPlayerTutorialLayoutEpoch = epoch
    return epoch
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

    BumpLayoutEpoch(controller) -- 新教程布局动作：让更早的失败重试失效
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

--- 判断布局纪元是否仍有效（未被百科接管或新的教程布局动作取代）。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @param epoch number 发起动作时记录的布局纪元
--- @return boolean current 纪元是否仍有效
local function IsLayoutEpochCurrent(controller, epoch)
    return (controller._NewPlayerTutorialLayoutEpoch or 0) == epoch
end

--- 应用一个教程相关主界面布局，失败时单次延迟重试且受布局纪元约束。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @param layoutPath string 目标布局短路径
--- @param reason string 首次调用来源，仅用于日志
--- @param retryReason string 延迟重试来源，仅用于日志
--- @return boolean applied 是否成功发起布局应用
local function ApplyTutorialLayout(controller, layoutPath, reason, retryReason)
    local funcName = "ApplyTutorialLayout" -- 当前函数名
    if not IsClientController(controller, funcName) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 端侧校验未通过，未应用布局, path=" .. tostring(layoutPath))
        return false
    end

    local epoch = BumpLayoutEpoch(controller) -- 本次布局动作的纪元；新动作会让旧重试失效
    local applied, applyError = WidgetLayoutHelper.SetLayout(layoutPath, reason) -- 布局应用结果及错误信息
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: applied=" .. tostring(applied) .. ", error=" .. tostring(applyError) .. ", path=" .. tostring(layoutPath) .. ", epoch=" .. tostring(epoch))
    if applied then
        return true
    end

    -- 布局接口偶发失败（资源未就绪/引擎状态抖动）时做一次延迟重试；
    -- 若期间百科已接管布局或教程又发起了新的布局动作，纪元变化会让本次重试直接失效。
    local retryScheduled = false -- 延迟重试是否成功登记
    local scheduleOk, scheduleError = pcall(function()
        local retryDelegate = ObjectExtend.CreateDelegate(controller, function()
            if not IsLayoutEpochCurrent(controller, epoch) then
                ugcprint("【NewPlayerTutorial+" .. funcName .. "】分支: 布局重试已失效, path=" .. tostring(layoutPath) .. ", epoch=" .. tostring(epoch))
                return
            end
            local retryOk, retryError = WidgetLayoutHelper.ForceSetLayout(layoutPath, retryReason)
            ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: retryOk=" .. tostring(retryOk) .. ", retryError=" .. tostring(retryError) .. ", path=" .. tostring(layoutPath) .. ", epoch=" .. tostring(epoch))
        end)
        KismetSystemLibrary.K2_SetTimerDelegateForLua(retryDelegate, controller, LAYOUT_RETRY_DELAY, false)
        retryScheduled = true
    end)
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 布局应用调用失败, retryScheduled=" .. tostring(retryScheduled) .. ", scheduleOk=" .. tostring(scheduleOk) .. ", scheduleError=" .. tostring(scheduleError) .. ", path=" .. tostring(layoutPath))
    return false
end

--- 在客户端卸载新手引导布局并恢复和平精英默认主界面（非终态隐藏沿用）。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return boolean restored 是否成功发起默认布局恢复
local function RestoreDefaultWidgetLayout(controller)
    return ApplyTutorialLayout(controller, DEFAULT_WIDGET_LAYOUT_PATH, "NewPlayerTutorial:RestoreDefaultWidgetLayout", "NewPlayerTutorial:RestoreDefaultRetry")
end

--- 恢复 UGCPlayerController.MainUIClass 对应的游玩布局。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return boolean restored 是否成功发起游玩布局恢复
local function RestoreGameplayWidgetLayout(controller)
    local okGuard, FullScreenHudGuard = pcall(require, "Script.Common.UI.FullScreenHudGuard")
    if okGuard and FullScreenHudGuard and FullScreenHudGuard.IsActive and FullScreenHudGuard.IsActive() then
        ugcprint("【NewPlayerTutorial+RestoreGameplayWidgetLayout】分支: 当前存在活跃全屏UI，跳过恢复游玩布局")
        return true
    end
    return ApplyTutorialLayout(controller, GAMEPLAY_WIDGET_LAYOUT_PATH, "NewPlayerTutorial:RestoreGameplayWidgetLayout", "NewPlayerTutorial:RestoreGameplayRetry")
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

--- 控制器持有本局状态，跨局进度由服务端恢复。
local function GetTutorialState(controller)
    --[[ output log disabled ]]
    local state = controller._NewPlayerTutorialState -- 当前玩家的本地引导状态
    if state == nil then
        state = {
            started = false,
            skipped = false,
            stage = "idle",
            care = {},
            ui = nil,
            rewardPending = false,
            rewardConfirmed = false,
            pendingRewardReason = nil,
            handoffDone = false,
        } -- 新建本局引导状态（含服务端发奖回执状态与终态交接标记）
        controller._NewPlayerTutorialState = state
        --[[ output log disabled ]]
    else
        if state.rewardPending == nil then
            state.rewardPending = false
        end
        if state.rewardConfirmed == nil then
            state.rewardConfirmed = false
        end
        if state.handoffDone == nil then
            state.handoffDone = false
        end
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return state
end

--- 判断新手引导是否已真正完成终态交接或被跳过。
--- 注意：state.stage == "complete" 表示奖励已确认、正在展示第 8/8 步完成面板等待玩家点击继续，尚未交接前不算已关闭。
--- @param state table 新手引导状态表
--- @return boolean closed 是否已真正收尾
local function IsTutorialClosed(state)
    if type(state) ~= "table" then
        return false
    end
    return state.handoffDone == true or state.skipped == true or state.stage == "skipped"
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
            function(_,confirmed) -- 跳过按钮回调
                return NewPlayerTutorial.Skip(controller,confirmed)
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

local FinishTutorialHandoff -- 前向声明：供 ShowMessage 在完成面板降级为 Tips 时兜底终态交接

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

    -- 教程已真正收尾（终态交接已执行或已跳过）或处于第 8 步终态展示时不再切回教程布局：
    -- 避免把已恢复的游玩 HUD 盖回去；而未完成的第 1~7 步仍切为教程布局。
    local state = GetTutorialState(controller) -- 当前玩家的引导状态
    local tutorialEnded = IsTutorialClosed(state) or state.stage == "complete" -- 是否不再切回教程布局
    local compact = state.stage == "care" or state.stage == "work_ready" or state.stage == "surprise_box"
    TutorialMissionTracker.SetGuideMode(not state.handoffDone)
    TutorialMissionTracker.Focus(compact and state.guideArea or nil)
    if compact then
        RestoreGameplayWidgetLayout(controller)
    elseif not tutorialEnded then
        local layoutSwitched = SetTutorialWidgetLayout(controller) -- 新手引导展示前的主界面布局切换结果
        --[[ output log disabled ]]
    else
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】分支: 教程已收尾或进入终态展示，不再切换教程布局, stage=" .. tostring(state.stage) .. ", skipped=" .. tostring(state.skipped) .. ", handoffDone=" .. tostring(state.handoffDone))
    end

    local tutorialUI = EnsureTutorialUI(controller) -- 当前玩家的新手引导UI实例
    if tutorialUI then
        local panelOk, panelError = pcall(function() -- 面板更新与显示结果及错误信息
            tutorialUI.GuideOwner = controller
            tutorialUI.GuideCompact = compact
            tutorialUI.GuidePending = state.rewardPending
            tutorialUI.GuideSkipRetry = state.stage == "skipped_pending"
            tutorialUI.GuideCanSkip = state.started and not state.handoffDone and not state.rewardConfirmed
                and (not state.skipped or tutorialUI.GuideSkipRetry)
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
            controller._NewPlayerTutorialActivePrompt = {
                message = message,
                duration = duration,
                title = title,
                stepText = stepText,
                currentStep = currentStep,
                totalSteps = totalSteps,
            }
            --[[ output log disabled ]]
            --[[ output log disabled ]]
            return true
        else
            ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 完整面板更新失败，准备降级到TipsUI")
        end
    else
        --[[ output log disabled ]]
    end

    controller._NewPlayerTutorialActivePrompt = nil
    TutorialMissionTracker.SetGuideMode(false)
    RestoreGameplayWidgetLayout(controller)
    local fallbackShown = ShowTipsFallback(controller, message, duration) -- 降级Tips显示结果
    if state.stage == "complete" and state.handoffDone ~= true then
        -- 第 8/8 步完成面板创建/显示失败时没有可点击的【继续】按钮，必须直接完成终态交接以恢复原生游玩 UI。
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】分支: 完成面板降级为Tips，兜底执行终态交接以恢复主界面布局")
        FinishTutorialHandoff(controller, "complete")
    end
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [显示新手引导面板]完毕：" .. (fallbackShown and "降级成功" or "失败") .. " ===")
    return fallbackShown
end

--- 仅隐藏当前玩家的新手引导面板，不触碰主界面布局。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return boolean hidden 是否完成隐藏
local function HideTutorialPanelOnly(controller)
    local funcName = "HideTutorialPanelOnly" -- 当前函数名
    if not IsClientController(controller, funcName) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 端侧校验未通过，未隐藏UI")
        return false
    end
    controller._NewPlayerTutorialActivePrompt = nil
    local state = GetTutorialState(controller) -- 当前玩家的引导状态
    if not IsWidgetValid(state.ui) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】分支: 引导UI已失效，无需隐藏")
        return false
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
        return false
    end
    return true
end

--- 隐藏当前玩家的新手引导面板，并恢复默认主界面布局（非终态隐藏沿用）。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return boolean hidden 是否完成隐藏
local function HideTutorialUI(controller)
    local funcName = "HideTutorialUI" -- 当前函数名
    if not IsClientController(controller, funcName) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 端侧校验未通过，未隐藏UI")
        return false
    end
    local state = GetTutorialState(controller) -- 当前玩家的引导状态
    if not IsWidgetValid(state.ui) then
        local layoutRestored = RestoreDefaultWidgetLayout(controller) -- UI失效时的默认主界面恢复结果
        return layoutRestored
    end

    local hidden = HideTutorialPanelOnly(controller) -- 引导面板隐藏结果
    if not hidden then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [隐藏新手引导UI]完毕：失败 ===")
        return false
    end
    local layoutRestored = RestoreDefaultWidgetLayout(controller) -- 引导UI消失后的默认主界面布局恢复结果
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [隐藏新手引导UI]完毕：成功 ===")
    return layoutRestored
end

--- 教程终态交接：只隐藏引导面板，恢复游玩布局。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @param openReason string 教程结束原因，支持complete或skip
--- @return boolean handedOff 是否完成教程收尾
FinishTutorialHandoff = function(controller, openReason)
    local funcName = "FinishTutorialHandoff" -- 当前函数名
    local state = GetTutorialState(controller) -- 当前玩家的引导状态
    state.handoffDone = true
    TutorialMissionTracker.Focus(nil)
    TutorialMissionTracker.SetGuideMode(false)
    SceneGuide.Hide(controller)
    controller._NewPlayerTutorialActivePrompt = nil
    controller._NewPlayerTutorialPendingShow = nil
    controller._NewPlayerTutorialHatchSuspendedPrompt = nil
    local hidden = HideTutorialPanelOnly(controller) -- 终态只隐藏面板，不先恢复布局
    local layoutRestored = RestoreGameplayWidgetLayout(controller) -- 直接恢复游玩布局
    -- 兜底检查：若无活跃全屏守卫且 OpenShop 仍处于隐藏态，强制恢复可见并同步点击区。
    pcall(function()
        local guardOk, guard = pcall(require, "Script.Common.UI.FullScreenHudGuard")
        if guardOk and guard and guard.IsActive and guard.IsActive() then
            return
        end
        local openShop = type(_G) == "table" and rawget(_G, "_OpenShopWidget") or nil
        if IsWidgetValid(openShop) and openShop.GetVisibility and openShop.SetVisibility then
            local curVis = openShop:GetVisibility()
            local isHidden = (curVis == 1 or curVis == 2)
                or (ESlateVisibility and (curVis == ESlateVisibility.Collapsed or curVis == ESlateVisibility.Hidden))
            if isHidden then
                local restoreVis = (ESlateVisibility and ESlateVisibility.SelfHitTestInvisible) or 4
                openShop:SetVisibility(restoreVis)
                if openShop.SyncMenuHits then
                    pcall(openShop.SyncMenuHits, openShop)
                end
                ugcprint("【NewPlayerTutorial+FinishTutorialHandoff】兜底恢复 OpenShop 可见性, prev=" .. tostring(curVis) .. ", new=" .. tostring(restoreVis))
            end
        end
    end)
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】分支: 恢复游玩布局, Hidden=" .. tostring(hidden) .. ", Layout=" .. tostring(layoutRestored) .. ", openReason=" .. tostring(openReason))
    return hidden and layoutRestored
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
    local activePrompt = controller._NewPlayerTutorialActivePrompt -- 开蛋前正在展示且未主动关闭的引导面板内容
    local shouldSuspendPrompt = not IsTutorialClosed(state) and type(activePrompt) == "table" and IsWidgetValid(state.ui)
    controller._NewPlayerTutorialHatchActive = true
    controller._NewPlayerTutorialHatchReason = hatchReason
    controller._NewPlayerTutorialHatchSuspendedUI = false
    controller._NewPlayerTutorialPendingShow = nil
    controller._NewPlayerTutorialHatchSuspendedPrompt = shouldSuspendPrompt and activePrompt or nil
    controller._NewPlayerTutorialActivePrompt = nil

    local suspended = false -- 本次是否对引导面板执行了隐藏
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

    -- 只有开蛋前确实有未关闭的活跃面板（_NewPlayerTutorialActivePrompt），才登记 _NewPlayerTutorialHatchSuspendedPrompt；
    -- 已跳过或已完成终态交接的实例即使仍活着，因 activePrompt 已清空，不会在买蛋关闭后回弹。
    controller._NewPlayerTutorialHatchSuspendedUI = false

    ugcprint("【NewPlayerTutorial+" .. funcName .. "】出口: hatchActive=true, hiddenUI=" .. tostring(suspended) .. ", suspendedPrompt=" .. tostring(controller._NewPlayerTutorialHatchSuspendedPrompt ~= nil) .. ", reason=" .. hatchReason)
    return true
end

--- 结束孵化序列：只显示孵化期间被延迟或被开蛋临时压住的未关闭引导消息（含第 8/8 步完成面板），
--- 已完成终态交接或已跳过的旧引导一律丢弃。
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
    local suspendedPrompt = controller._NewPlayerTutorialHatchSuspendedPrompt -- 开蛋前正在展示但尚未收尾的面板内容
    local resumePrompt = pendingShow or suspendedPrompt -- 关蛋后需要补弹的引导消息
    local hatchReason = tostring(controller._NewPlayerTutorialHatchReason or "Unknown") -- 本次孵化序列来源
    local endReason = tostring(reason or "HatchSequenceEnd") -- 本次结束来源

    -- 只有真正执行过终态交接（handoffDone）或已跳过（skipped）才算教程已收尾；
    -- state.stage == "complete" 时玩家还没看到/点击第 8/8 步【继续】按钮，不得丢弃。
    local tutorialState = GetTutorialState(controller) -- 当前玩家的引导状态
    local tutorialClosed = IsTutorialClosed(tutorialState) -- 教程是否已真正收尾
    if tutorialClosed and tutorialState.stage ~= "skipped_pending" and resumePrompt then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】分支: 教程已收尾，丢弃孵化期间延迟的旧引导, stage=" .. tostring(tutorialState.stage) .. ", handoffDone=" .. tostring(tutorialState.handoffDone) .. ", skipped=" .. tostring(tutorialState.skipped))
        resumePrompt = nil
    end

    controller._NewPlayerTutorialHatchActive = false
    controller._NewPlayerTutorialHatchReason = nil
    controller._NewPlayerTutorialHatchSuspendedUI = false
    controller._NewPlayerTutorialPendingShow = nil
    controller._NewPlayerTutorialHatchSuspendedPrompt = nil

    if resumePrompt then
        local shown = ShowMessage(
            controller,
            resumePrompt.message,
            resumePrompt.duration,
            resumePrompt.title,
            resumePrompt.stepText,
            resumePrompt.currentStep,
            resumePrompt.totalSteps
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
    local message = "先去食品区，给宠物喂一顿美餐吧！" -- 首条引导内容
    local shown = ShowMessage(controller, message, TUTORIAL_MESSAGE_DURATION, "欢迎来到宠物乐园", BuildStepText(1), 1, TUTORIAL_TOTAL_STEPS) -- 首条面板显示结果
    --[[ output log disabled ]]
    ugcprint("【NewPlayerTutorial+BeginAfterAdopt】=== [启动领养后新手引导]完毕：" .. (shown and "成功" or "失败") .. " ===")
    return shown
end

--- 登录恢复：首次领养已完成但教程尚未结束时，重新展示教程入口。
--- 与 BeginAfterAdopt 不同，不依赖本次开蛋来源标记，也不会重复启动已开始/已收尾的教程。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return boolean started 是否已恢复或本来就处于已启动状态
local function GuideArea(controller, step, travel)
    local state = GetTutorialState(controller)
    local area = ({ "Feed", "Clean", "Play", "Work", "Work", "SurpriseBox" })[step]
    if not area then return false end
    state.stage = step <= 3 and "care" or (step <= 5 and "work_ready" or "surprise_box")
    state.guideStep = step
    state.guideArea = area
    if travel then RequestTutorialTeleport(controller, area) end
    local shown = ShowMessage(controller, TUTORIAL_MISSION_TEXT[step], TUTORIAL_MESSAGE_DURATION,
        "入门挑战", BuildStepText(step), step, TUTORIAL_TOTAL_STEPS)
    return shown
end

function NewPlayerTutorial.ResumeAfterAdopt(controller, savedStep, income)
    local funcName = "ResumeAfterAdopt" -- 当前函数名
    if not IsClientController(controller, funcName) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 端侧校验未通过，未恢复教程")
        return false
    end
    local state = GetTutorialState(controller) -- 当前玩家的本局引导状态
    if state.skipped == true or state.stage == "complete" or state.stage == "skipped" then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】分支: 教程已收尾，不再恢复, Stage=" .. tostring(state.stage))
        return false
    end
    if state.started == true then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】分支: 教程已在本局启动，保持现状, Stage=" .. tostring(state.stage))
        return true
    end
    state.started = true
    state.stage = "intro"
    state.care = {}
    TutorialMissionTracker.Reset()
    local step = math.max(0, math.min(7, math.floor(tonumber(savedStep) or 0)))
    for i, name in ipairs(CARE_TYPE_ORDER) do state.care[name] = i < step end
    if step == 7 then
        state.stage = "surprise_box"
        return NewPlayerTutorial.OnSurpriseBoxReward(controller, income)
    elseif step > 0 then
        return GuideArea(controller, step, true)
    end -- 登录恢复视为新一轮引导：解除上一次的跳过/完成封锁
    local message = "先去食品区，给宠物喂一顿美餐吧！" -- 恢复后的首条引导内容
    local shown = ShowMessage(controller, message, TUTORIAL_MESSAGE_DURATION, "欢迎来到宠物乐园", BuildStepText(1), 1, TUTORIAL_TOTAL_STEPS) -- 恢复后的首条面板显示结果
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】出口: 已恢复教程入口, Shown=" .. tostring(shown))
    return shown
end

--- 处理服务端教程奖励回执：成功才收尾，失败保留当前阶段供玩家重试。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @param success boolean 服务端是否确认宠物与金币都已结算
--- @param reason string 结果说明
--- @param petStatus string 宠物状态
--- @param goldStatus string 金币状态
--- @return boolean handled 是否完成处理
function NewPlayerTutorial.OnRewardResult(controller, success, reason, petStatus, goldStatus)
    local funcName = "OnRewardResult" -- 当前函数名
    if not IsClientController(controller, funcName) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 端侧校验未通过，未处理奖励回执")
        return false
    end
    local state = GetTutorialState(controller) -- 当前玩家的本局引导状态
    if state.handoffDone or state.rewardConfirmed then return true end
    local pendingReason = tostring(state.pendingRewardReason or (state.skipped and "skip" or "")) -- 本次等待回执的领奖来源
    state.rewardPending = false
    state.pendingRewardReason = nil
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: Success=" .. tostring(success) .. ", Reason=" .. tostring(reason) .. ", Pet=" .. tostring(petStatus) .. ", Gold=" .. tostring(goldStatus) .. ", PendingReason=" .. pendingReason .. ", Started=" .. tostring(state.started))

    if success == true then
        state.rewardConfirmed = true
        if pendingReason == "skip" then
            state.skipped = true
            state.stage = "skipped"
            controller._NewPlayerTutorialPendingShow = nil -- 跳过已确认：丢弃孵化期间延迟的旧引导
            controller._NewPlayerTutorialHatchSuspendedPrompt = nil
            controller._NewPlayerTutorialActivePrompt = nil
            TutorialMissionTracker.Finish()
            local handedOff = FinishTutorialHandoff(controller, "skip") -- 终态交接：隐藏面板并恢复游玩布局
            ugcprint("【NewPlayerTutorial+" .. funcName .. "】出口: 跳过回执成功, Handoff=" .. tostring(handedOff))
            return handedOff
        end
        if state.started ~= true then
            ShowTipsFallback(controller, "新手教程奖励已到账", TUTORIAL_MESSAGE_DURATION)
            return true
        end
        state.stage = "complete"
        TutorialMissionTracker.Finish()
        local message = "10,000 金币和宠物「牛来」已到账！" -- 回执成功后的完成面板内容
        local shown = ShowMessage(controller, message, TUTORIAL_MESSAGE_DURATION, "新手引导完成", BuildStepText(8), 8, TUTORIAL_TOTAL_STEPS) -- 完成面板显示结果
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】出口: 完成回执成功, Shown=" .. tostring(shown))
        return shown
    end

    -- 未完成：保留教程阶段与面板，让玩家再次点继续/跳过重发同一请求；服务端不会重复发奖。
    if pendingReason == "skip" then
        state.skipped = true
        state.stage = "skipped_pending"
        local message = "跳过已提交，但奖励尚未确认到账。请稍后点击【重试跳过】。" -- 跳过回执失败提示
        local shown = ShowMessage(controller, message, TUTORIAL_MESSAGE_DURATION, "奖励发放未完成", BuildStepText(8), 8, TUTORIAL_TOTAL_STEPS)
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】分支: 跳过回执未完成，保留重试入口, Shown=" .. tostring(shown) .. ", Reason=" .. tostring(reason))
        return false
    end
    if state.started == true then
        state.stage = "rewarded"
        local message = "奖励发放未完成，请再次点击【继续】重试；重复领取不会重复发奖。" -- 完成回执失败提示
        local shown = ShowMessage(controller, message, TUTORIAL_MESSAGE_DURATION, "奖励发放未完成", BuildStepText(8), 8, TUTORIAL_TOTAL_STEPS)
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】分支: 完成回执未完成，保留重试入口, Shown=" .. tostring(shown) .. ", Reason=" .. tostring(reason))
        return false
    end
    ShowTipsFallback(controller, "新手教程奖励发放未完成，请稍后重试", TUTORIAL_MESSAGE_DURATION)
    return false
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
    if state.stage ~= "care" or GetNextCareType(state) ~= careType then return false end
    state.care[careType] = true
    return GuideArea(controller, CARE_NEXT_STEP[careType], true)
end

-- 回执丢失时只开放手动重试，迟到的成功回执仍可收尾。
local function WatchReward(controller, state)
    state.rewardEpoch = (state.rewardEpoch or 0) + 1
    local epoch = state.rewardEpoch
    UGCGameSystem.SetTimer(controller, function()
        if state.rewardPending and state.rewardEpoch == epoch and not state.handoffDone then
            NewPlayerTutorial.OnRewardResult(controller, false, "Timeout")
        end
    end, 12, false)
end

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
        return GuideArea(controller, 1, true)
    elseif state.stage == "rewarded" then
        if state.rewardPending == true then
            ugcprint("【NewPlayerTutorial+OnTutorialPanelNext】分支: 奖励回执等待中，忽略重复点击")
            return true
        end
        state.pendingRewardReason = "complete"
        local rewardRequested = RequestTutorialReward(controller, "complete") -- 完成教程后的奖励请求结果
        state.rewardPending = rewardRequested == true
        if not rewardRequested then
            state.pendingRewardReason = nil
            local failedMessage = "奖励请求发送失败，请检查网络后再次点击【继续】重试。" -- 请求发送失败提示
            local failedShown = ShowMessage(controller, failedMessage, TUTORIAL_MESSAGE_DURATION, "奖励发放未完成", BuildStepText(8), 8, TUTORIAL_TOTAL_STEPS)
            ugcprint("【NewPlayerTutorial+OnTutorialPanelNext】错误: 完成奖励请求发送失败，保留当前阶段")
            return failedShown
        end
        WatchReward(controller, state)
        local message = "正在确认奖励到账，请稍候。" -- 等待回执期间的引导内容
        local shown = ShowMessage(controller, message, TUTORIAL_MESSAGE_DURATION, "新手引导完成", BuildStepText(8), 8, TUTORIAL_TOTAL_STEPS) -- 等待回执面板显示结果
        ugcprint("【NewPlayerTutorial+OnTutorialPanelNext】数据: rewardRequested=" .. tostring(rewardRequested) .. ", claimReason=complete, 等待服务端回执")
        return shown
    elseif state.stage == "complete" then
        local handedOff = FinishTutorialHandoff(controller, "complete") -- 终态交接：隐藏面板并恢复游玩布局
        ugcprint("【NewPlayerTutorial+OnTutorialPanelNext】数据: Handoff=" .. tostring(handedOff) .. ", openReason=complete")
        return handedOff
    else
        return false
    end
end

--- 处理跳过新手引导。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return boolean skipped 是否成功标记跳过
function NewPlayerTutorial.Skip(controller, confirmed)
    if confirmed~=true or not IsClientController(controller,"Skip") then return false end
    local state=GetTutorialState(controller)
    if not state.started or state.handoffDone or state.rewardConfirmed or state.rewardPending
        or (state.skipped and state.stage~="skipped_pending") then return false end

    -- 先设占用，快速重复点击也只发送一次；等待原服务端幂等发奖回执。
    local previousStage=state.stage
    state.stage="skipping"
    state.pendingRewardReason="skip"
    state.rewardPending=true
    if not RequestTutorialReward(controller,"skip") then
        state.stage=previousStage
        state.pendingRewardReason=nil
        state.rewardPending=false
        return false
    end
    if not state.handoffDone and state.rewardPending then
        WatchReward(controller,state)
        ShowMessage(controller,"正在确认新手奖励，请稍候。",TUTORIAL_MESSAGE_DURATION,
            "正在结束新手教程",BuildStepText(8),8,TUTORIAL_TOTAL_STEPS)
    end
    return true
end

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

    if state.stage ~= "work_ready" then return false end
    return GuideArea(controller, 6, true)
end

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
    local message = string.format("本次获得金币 +%d", goldValue) -- 惊喜礼盒收益到账内容
    local shown = ShowMessage(controller, message, TUTORIAL_MESSAGE_DURATION, "礼盒收益到账", BuildStepText(7), 7, TUTORIAL_TOTAL_STEPS) -- 惊喜礼盒收益面板显示结果
    ugcprint("【NewPlayerTutorial+OnSurpriseBoxReward】数据: rewardGold=" .. tostring(goldValue) .. ", self=" .. tostring(controller) .. ", HasAuthority=false")
    ugcprint("【NewPlayerTutorial+OnSurpriseBoxReward】=== [处理惊喜礼盒收益]完毕：" .. (shown and "成功" or "失败") .. " ===")
    return shown
end

return NewPlayerTutorial
