local TipsPopupHelper = require("Script.Common.UI.TipsPopupHelper") -- 新手引导降级提示工具

local NewPlayerTutorial = {} -- 新手引导状态机模块
local CARE_TYPE_ORDER = { "Feed", "Clean", "Play" } -- 首轮引导要求完成的护理类型顺序
local CARE_TYPE_TEXT = { Feed = "食品区投喂", Clean = "清洁区清洁", Play = "摩天轮互动" } -- 护理类型显示文本
local CARE_NEXT_STEP = { Feed = 2, Clean = 3, Play = 4 } -- 护理完成后的下一步序号
local CARE_TYPE_AREA = { Feed = "Feed", Clean = "Clean", Play = "Play" } -- 护理类型对应的传送区域
local TUTORIAL_AREA_POSITIONS = { Feed = true, Clean = true, Play = true, Work = true } -- 服务端允许的新手引导传送区域
local TUTORIAL_TOTAL_STEPS = 8 -- 新手引导总步骤数
local TUTORIAL_MESSAGE_DURATION = 5.0 -- 降级Tips单条提示显示时长
local TUTORIAL_UI_CLASS_PATH = "Asset/Blueprint/Prefabs/UI/NewPlayerTutorialPanelMCP.NewPlayerTutorialPanelMCP_C" -- 新手引导UI类路径
local TUTORIAL_UI_ZORDER = 1100 -- 新手引导UI视口层级
local TUTORIAL_WIDGET_LAYOUT_PATH = "Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C" -- 新手引导期间使用的和平主界面布局路径
local DEFAULT_WIDGET_LAYOUT_PATH = "Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C" -- 引导结束后恢复的默认主界面布局路径

--- 校验调用对象是否为客户端控制器。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @param functionName string 当前调用函数名
--- @return boolean isClient 是否为可执行客户端逻辑的控制器
local function IsClientController(controller, functionName)
    local currentFunction = tostring(functionName or "IsClientController") -- 当前函数名
    ugcprint("【NewPlayerTutorial+" .. currentFunction .. "】=== 开始[校验客户端控制器] ===")
    ugcprint("【NewPlayerTutorial+" .. currentFunction .. "】数据: controller=" .. tostring(controller))
    if not controller then
        ugcprint("【NewPlayerTutorial+" .. currentFunction .. "】错误: controller为空，无法执行客户端引导")
        ugcprint("【NewPlayerTutorial+" .. currentFunction .. "】=== [校验客户端控制器]完毕：失败 ===")
        return false
    end

    local hasAuthorityOk, hasAuthority = pcall(function() -- 控制器权限读取结果及错误信息
        return controller:HasAuthority()
    end)
    ugcprint("【NewPlayerTutorial+" .. currentFunction .. "】数据: hasAuthorityOk=" .. tostring(hasAuthorityOk) .. ", HasAuthority=" .. tostring(hasAuthority))
    if not hasAuthorityOk then
        ugcprint("【NewPlayerTutorial+" .. currentFunction .. "】错误: HasAuthority调用失败，error=" .. tostring(hasAuthority))
        ugcprint("【NewPlayerTutorial+" .. currentFunction .. "】=== [校验客户端控制器]完毕：失败 ===")
        return false
    end
    if hasAuthority then
        ugcprint("【NewPlayerTutorial+" .. currentFunction .. "】分支: 当前为服务端，禁止访问客户端UI逻辑")
        ugcprint("【NewPlayerTutorial+" .. currentFunction .. "】=== [校验客户端控制器]完毕：服务端跳过 ===")
        return false
    else
        ugcprint("【NewPlayerTutorial+" .. currentFunction .. "】分支: 当前为客户端，允许执行引导UI逻辑")
    end

    ugcprint("【NewPlayerTutorial+" .. currentFunction .. "】=== [校验客户端控制器]完毕：成功 ===")
    return true
end

--- 在客户端切换新手引导期间使用的和平主界面布局。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return boolean switched 是否成功发起布局切换
local function SetTutorialWidgetLayout(controller)
    local funcName = "SetTutorialWidgetLayout" -- 当前函数名
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== 开始[切换新手引导主界面] ===")
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: controller=" .. tostring(controller) .. ", layout=" .. TUTORIAL_WIDGET_LAYOUT_PATH)
    if not IsClientController(controller, funcName) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 端侧校验未通过，未切换主界面布局")
        return false
    end

    local layoutOk, layoutError = pcall(function() -- 布局路径解析与异步设置保护
        local ShopLayoutPath = UGCGameSystem.GetUGCResourcesFullPath(TUTORIAL_WIDGET_LAYOUT_PATH) -- 闪电主界面完整路径
        if not ShopLayoutPath then
            error("UGCGameSystem.GetUGCResourcesFullPath返回空路径")
        end
        UGCWidgetManagerSystem.SetWidgetLayout(ShopLayoutPath)
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: ShopLayoutPath=" .. tostring(ShopLayoutPath))
    end)
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: layoutOk=" .. tostring(layoutOk) .. ", error=" .. tostring(layoutError))
    if not layoutOk then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 闪电主界面布局切换调用失败")
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [切换新手引导主界面]完毕：失败 ===")
        return false
    end
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [切换新手引导主界面]完毕：已发起 ===")
    return true
end

--- 在客户端卸载新手引导布局并恢复和平精英默认主界面。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return boolean restored 是否成功发起默认布局恢复
local function RestoreDefaultWidgetLayout(controller)
    local funcName = "RestoreDefaultWidgetLayout" -- 当前函数名
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== 开始[恢复默认主界面] ===")
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: controller=" .. tostring(controller) .. ", layout=" .. DEFAULT_WIDGET_LAYOUT_PATH)
    if not IsClientController(controller, funcName) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 端侧校验未通过，未恢复默认主界面")
        return false
    end

    local restoreOk, restoreError = pcall(function() -- 默认布局路径解析与恢复调用保护
        local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath(DEFAULT_WIDGET_LAYOUT_PATH) -- 默认主界面完整路径
        if not DefaultLayoutPath then
            error("UGCGameSystem.GetUGCResourcesFullPath返回默认布局空路径")
        end
        UGCWidgetManagerSystem.SetWidgetLayout(DefaultLayoutPath)
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: DefaultLayoutPath=" .. tostring(DefaultLayoutPath))
    end)
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: restoreOk=" .. tostring(restoreOk) .. ", error=" .. tostring(restoreError))
    if not restoreOk then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 默认主界面布局恢复调用失败")
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [恢复默认主界面]完毕：失败 ===")
        return false
    end
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [恢复默认主界面]完毕：已发起 ===")
    return true
end

--- 请求服务端将当前玩家传送到新手引导下一个任务区域。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @param areaName string 目标区域名称，支持 Feed、Clean、Play、Work
--- @return boolean requested 是否成功发出传送请求
local function RequestTutorialTeleport(controller, areaName)
    local funcName = "RequestTutorialTeleport" -- 当前函数名
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== 开始[请求新手引导传送] ===")
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: controller=" .. tostring(controller) .. ", areaName=" .. tostring(areaName))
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

    local callOk, callError = pcall(function() -- 客户端到服务端传送RPC保护
        UnrealNetwork.CallUnrealRPC(controller, controller, "KHDRPC_Call", "ServerRPC_TutorialTeleport", areaName)
    end)
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: callOk=" .. tostring(callOk) .. ", callError=" .. tostring(callError) .. ", areaName=" .. tostring(areaName))
    if not callOk then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 传送请求发送失败, error=" .. tostring(callError))
        return false
    end
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [请求新手引导传送]完毕：成功 ===")
    return true
end

--- 获取或初始化当前玩家的新手引导状态。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return table state 当前玩家的新手引导状态表
local function GetTutorialState(controller)
    ugcprint("【NewPlayerTutorial+GetTutorialState】=== 开始[获取引导状态] ===")
    local state = controller._NewPlayerTutorialState -- 当前玩家的本地引导状态
    if state == nil then
        state = { started = false, skipped = false, stage = "idle", care = {}, ui = nil } -- 新建本局引导状态
        controller._NewPlayerTutorialState = state
        ugcprint("【NewPlayerTutorial+GetTutorialState】分支: 已创建本局新手引导状态")
    else
        ugcprint("【NewPlayerTutorial+GetTutorialState】分支: 复用已有本局新手引导状态")
    end
    ugcprint("【NewPlayerTutorial+GetTutorialState】数据: controller=" .. tostring(controller) .. ", state=" .. tostring(state) .. ", stage=" .. tostring(state.stage) .. ", skipped=" .. tostring(state.skipped))
    ugcprint("【NewPlayerTutorial+GetTutorialState】=== [获取引导状态]完毕：成功 ===")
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
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== 开始[加载新手引导UI类] ===")
    local pathOk, fullPath = pcall(function() -- 资源完整路径获取结果及错误信息
        return UGCGameSystem.GetUGCResourcesFullPath(TUTORIAL_UI_CLASS_PATH)
    end)
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: pathOk=" .. tostring(pathOk) .. ", fullPath=" .. tostring(fullPath))
    if not pathOk or not fullPath then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 获取新手引导UI完整路径失败")
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [加载新手引导UI类]完毕：失败 ===")
        return nil
    end

    local loadOk, widgetClass = pcall(function() -- UI类加载结果及错误信息
        return UE.LoadClass(fullPath)
    end)
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: loadOk=" .. tostring(loadOk) .. ", widgetClass=" .. tostring(widgetClass))
    if not loadOk or not widgetClass then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 加载新手引导UI类失败")
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [加载新手引导UI类]完毕：失败 ===")
        return nil
    end

    ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [加载新手引导UI类]完毕：成功 ===")
    return widgetClass
end

--- 获取或创建当前玩家的新手引导面板。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return UUserWidget|nil tutorialUI 新手引导UI实例
local function EnsureTutorialUI(controller)
    local funcName = "EnsureTutorialUI" -- 当前函数名
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== 开始[获取新手引导UI] ===")
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: controller=" .. tostring(controller))
    if not IsClientController(controller, funcName) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 端侧校验未通过，未创建新手引导UI")
        return nil
    end

    local state = GetTutorialState(controller) -- 当前玩家的引导状态
    if IsWidgetValid(state.ui) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】分支: 复用已有新手引导UI实例")
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [获取新手引导UI]完毕：复用成功 ===")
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
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: createOk=" .. tostring(createOk) .. ", tutorialUI=" .. tostring(tutorialUI))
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
            end
        )
    end)
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: callbackOk=" .. tostring(callbackOk) .. ", error=" .. tostring(callbackError))
    if not callbackOk then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 新手引导UI业务回调绑定失败")
        return nil
    end

    state.ui = tutorialUI
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: state.ui=" .. tostring(state.ui))
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [获取新手引导UI]完毕：创建成功 ===")
    return tutorialUI
end

--- 使用旧TipsUI作为面板创建失败时的降级提示。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @param message string 提示内容
--- @param duration number 提示显示时长
--- @return boolean shown 是否完成降级提示调用
local function ShowTipsFallback(controller, message, duration)
    local funcName = "ShowTipsFallback" -- 当前函数名
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== 开始[显示降级Tips] ===")
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: controller=" .. tostring(controller) .. ", message=" .. tostring(message) .. ", duration=" .. tostring(duration))
    local showOk, showResult = pcall(function() -- TipsUI显示调用及错误信息
        return TipsPopupHelper.Show(controller, message, duration or TUTORIAL_MESSAGE_DURATION)
    end)
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: showOk=" .. tostring(showOk) .. ", widget=" .. tostring(showResult))
    if not showOk then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 降级Tips显示失败，error=" .. tostring(showResult))
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [显示降级Tips]完毕：失败 ===")
        return false
    end
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [显示降级Tips]完毕：成功 ===")
    return true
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
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== 开始[显示新手引导面板] ===")
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: controller=" .. tostring(controller)
        .. ", message=" .. tostring(message)
        .. ", title=" .. tostring(title)
        .. ", stepText=" .. tostring(stepText)
        .. ", currentStep=" .. tostring(currentStep)
        .. ", totalSteps=" .. tostring(totalSteps))
    if not IsClientController(controller, funcName) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 端侧校验未通过，未显示新手引导面板")
        return false
    end

    local layoutSwitched = SetTutorialWidgetLayout(controller) -- 新手引导展示前的主界面布局切换结果
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: layoutSwitched=" .. tostring(layoutSwitched))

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
            ugcprint("【NewPlayerTutorial+" .. funcName .. "】分支: 已显示完整新手引导面板")
            ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [显示新手引导面板]完毕：成功 ===")
            return true
        else
            ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 完整面板更新失败，准备降级到TipsUI")
        end
    else
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】分支: 完整面板不可用，准备降级到TipsUI")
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
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== 开始[隐藏新手引导UI] ===")
    if not IsClientController(controller, funcName) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】错误: 端侧校验未通过，未隐藏UI")
        return false
    end
    local state = GetTutorialState(controller) -- 当前玩家的引导状态
    if not IsWidgetValid(state.ui) then
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】分支: 当前没有有效的新手引导UI，仍恢复默认主界面")
        local layoutRestored = RestoreDefaultWidgetLayout(controller) -- UI失效时的默认主界面恢复结果
        ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: layoutRestored=" .. tostring(layoutRestored))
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
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】数据: layoutRestored=" .. tostring(layoutRestored))
    ugcprint("【NewPlayerTutorial+" .. funcName .. "】=== [隐藏新手引导UI]完毕：成功 ===")
    return layoutRestored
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
    ugcprint("【NewPlayerTutorial+GetNextCareType】=== 开始[查找下一项护理] ===")
    for _, careType in ipairs(CARE_TYPE_ORDER) do -- careType 当前遍历的护理类型
        local completed = state.care[careType] == true -- 当前护理是否已完成
        ugcprint("【NewPlayerTutorial+GetNextCareType】数据: careType=" .. tostring(careType) .. ", completed=" .. tostring(completed))
        if not completed then
            ugcprint("【NewPlayerTutorial+GetNextCareType】出口: nextCareType=" .. tostring(careType))
            return careType
        end
    end
    ugcprint("【NewPlayerTutorial+GetNextCareType】出口: 所有首轮护理均已完成")
    return nil
end

--- 标记首次领养弹窗已展示，作为本局新手引导候选标记。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return boolean marked 是否成功标记
function NewPlayerTutorial.MarkFirstAdoptPrompt(controller)
    ugcprint("【NewPlayerTutorial+MarkFirstAdoptPrompt】=== 开始[标记首次领养引导候选] ===")
    if not IsClientController(controller, "MarkFirstAdoptPrompt") then
        ugcprint("【NewPlayerTutorial+MarkFirstAdoptPrompt】错误: 端侧校验未通过，未标记引导候选")
        return false
    end
    controller._NewPlayerTutorialCandidate = true -- 当前控制器是否为首次领养引导候选
    ugcprint("【NewPlayerTutorial+MarkFirstAdoptPrompt】数据: candidate=" .. tostring(controller._NewPlayerTutorialCandidate))
    ugcprint("【NewPlayerTutorial+MarkFirstAdoptPrompt】=== [标记首次领养引导候选]完毕：成功 ===")
    return true
end

--- 在首次领养完成后启动首轮新手引导。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return boolean started 是否启动或已处于启动状态
function NewPlayerTutorial.BeginAfterAdopt(controller)
    ugcprint("【NewPlayerTutorial+BeginAfterAdopt】=== 开始[启动领养后新手引导] ===")
    if not IsClientController(controller, "BeginAfterAdopt") then
        ugcprint("【NewPlayerTutorial+BeginAfterAdopt】错误: 端侧校验未通过，未启动引导")
        return false
    end
    local candidate = controller._NewPlayerTutorialCandidate == true -- 当前玩家是否由首次领养流程进入
    ugcprint("【NewPlayerTutorial+BeginAfterAdopt】数据: candidate=" .. tostring(candidate))
    if not candidate then
        ugcprint("【NewPlayerTutorial+BeginAfterAdopt】分支: 当前不是首次领养流程，跳过新手引导")
        return false
    end

    local state = GetTutorialState(controller) -- 当前玩家的本局引导状态
    if state.skipped then
        ugcprint("【NewPlayerTutorial+BeginAfterAdopt】分支: 玩家已跳过引导，不重复启动")
        return true
    end
    if state.started then
        ugcprint("【NewPlayerTutorial+BeginAfterAdopt】分支: 引导已经启动，避免重复提示")
        return true
    end

    state.started = true
    state.stage = "intro"
    state.care = {}
    local message = "欢迎来到宠物乐园！第一步：进入食品区，完成一次投喂。" -- 首条引导内容
    local shown = ShowMessage(controller, message, TUTORIAL_MESSAGE_DURATION, "欢迎来到宠物乐园", BuildStepText(1), 1, TUTORIAL_TOTAL_STEPS) -- 首条面板显示结果
    ugcprint("【NewPlayerTutorial+BeginAfterAdopt】数据: stage=" .. tostring(state.stage) .. ", shown=" .. tostring(shown))
    ugcprint("【NewPlayerTutorial+BeginAfterAdopt】=== [启动领养后新手引导]完毕：" .. (shown and "成功" or "失败") .. " ===")
    return shown
end

--- 处理一次护理完成事件，并推动护理引导阶段。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @param careType string 护理类型，支持Feed、Clean、Play
--- @return boolean handled 是否被本次引导处理
function NewPlayerTutorial.OnCareCompleted(controller, careType)
    ugcprint("【NewPlayerTutorial+OnCareCompleted】=== 开始[处理护理完成] ===")
    ugcprint("【NewPlayerTutorial+OnCareCompleted】数据: controller=" .. tostring(controller) .. ", careType=" .. tostring(careType))
    if not IsClientController(controller, "OnCareCompleted") then
        ugcprint("【NewPlayerTutorial+OnCareCompleted】错误: 端侧校验未通过，未处理护理事件")
        return false
    end
    local state = GetTutorialState(controller) -- 当前玩家的本局引导状态
    if state.skipped then
        ugcprint("【NewPlayerTutorial+OnCareCompleted】分支: 引导已跳过，不再推动护理UI")
        return true
    end
    if not state.started then
        ugcprint("【NewPlayerTutorial+OnCareCompleted】分支: 引导尚未启动，忽略护理事件并记录原因")
        return false
    end
    if state.stage == "complete" then
        ugcprint("【NewPlayerTutorial+OnCareCompleted】分支: 引导已完成，不重复推进")
        return true
    end
    local careText = CARE_TYPE_TEXT[careType] -- 当前护理类型的显示文本
    if not careText then
        ugcprint("【NewPlayerTutorial+OnCareCompleted】错误: 未知护理类型，careType=" .. tostring(careType))
        return false
    end
    if state.care[careType] == true then
        ugcprint("【NewPlayerTutorial+OnCareCompleted】分支: 该护理已计入引导，避免重复推进")
        return true
    end

    state.care[careType] = true
    ugcprint("【NewPlayerTutorial+OnCareCompleted】分支: 已记录护理完成，careText=" .. tostring(careText))
    local nextCareType = GetNextCareType(state) -- 下一项未完成护理类型
    if nextCareType then
        local nextCareText = CARE_TYPE_TEXT[nextCareType] -- 下一项护理显示文本
        local nextStep = CARE_NEXT_STEP[careType] or 2 -- 下一项面板步骤
        local nextAreaName = CARE_TYPE_AREA[nextCareType] -- 下一项护理对应的传送区域
        local teleportRequested = RequestTutorialTeleport(controller, nextAreaName) -- 传送到下一项护理区域
        ugcprint("【NewPlayerTutorial+OnCareCompleted】数据: nextAreaName=" .. tostring(nextAreaName) .. ", teleportRequested=" .. tostring(teleportRequested))
        local message = "做得好！已完成" .. careText .. "。下一步：进入" .. nextCareText .. "。" -- 下一步引导内容
        local shown = ShowMessage(controller, message, TUTORIAL_MESSAGE_DURATION, "照料宠物", BuildStepText(nextStep), nextStep, TUTORIAL_TOTAL_STEPS) -- 下一步面板显示结果
        ugcprint("【NewPlayerTutorial+OnCareCompleted】数据: nextCareType=" .. tostring(nextCareType) .. ", nextStep=" .. tostring(nextStep) .. ", shown=" .. tostring(shown))
    else
        state.stage = "work"
        local teleportRequested = RequestTutorialTeleport(controller, "Work") -- 三项护理完成后传送到打工区
        ugcprint("【NewPlayerTutorial+OnCareCompleted】数据: nextAreaName=Work, teleportRequested=" .. tostring(teleportRequested))
        local message = "三项基础照料已完成！前往初级打工区，点击继续后选择宠物。" -- 打工准备阶段引导内容
        local shown = ShowMessage(controller, message, TUTORIAL_MESSAGE_DURATION, "准备开始打工", BuildStepText(4), 4, TUTORIAL_TOTAL_STEPS) -- 打工准备面板显示结果
        ugcprint("【NewPlayerTutorial+OnCareCompleted】数据: stage=" .. tostring(state.stage) .. ", shown=" .. tostring(shown))
    end
    ugcprint("【NewPlayerTutorial+OnCareCompleted】=== [处理护理完成]完毕：成功 ===")
    return true
end

--- 处理新手引导面板的继续按钮。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return boolean handled 是否完成处理
function NewPlayerTutorial.OnTutorialPanelNext(controller)
    ugcprint("【NewPlayerTutorial+OnTutorialPanelNext】=== 开始[处理引导继续] ===")
    if not IsClientController(controller, "OnTutorialPanelNext") then
        ugcprint("【NewPlayerTutorial+OnTutorialPanelNext】错误: 端侧校验未通过，未处理继续按钮")
        return false
    end
    local state = GetTutorialState(controller) -- 当前玩家的本局引导状态
    if state.skipped then
        ugcprint("【NewPlayerTutorial+OnTutorialPanelNext】分支: 引导已跳过，无需继续")
        return true
    end
    if not state.started then
        ugcprint("【NewPlayerTutorial+OnTutorialPanelNext】分支: 引导尚未启动，未处理继续按钮")
        return false
    end
    if state.stage == "intro" then
        local teleportRequested = RequestTutorialTeleport(controller, "Feed") -- 首条引导确认后传送到喂食区
        ugcprint("【NewPlayerTutorial+OnTutorialPanelNext】数据: nextAreaName=Feed, teleportRequested=" .. tostring(teleportRequested))
        if not teleportRequested then
            ugcprint("【NewPlayerTutorial+OnTutorialPanelNext】错误: 首条引导传送请求失败，保留当前阶段")
            return false
        end
        state.stage = "care"
        local hidden = HideTutorialUI(controller) -- 传送后隐藏首条引导面板
        ugcprint("【NewPlayerTutorial+OnTutorialPanelNext】分支: 已传送到喂食区，hidden=" .. tostring(hidden))
        return hidden
    elseif state.stage == "work" then
        state.stage = "work_ready"
        local message = "请在初级打工区选择一只宠物，并点击开始打工。" -- 选择宠物阶段引导内容
        local shown = ShowMessage(controller, message, TUTORIAL_MESSAGE_DURATION, "选择宠物", BuildStepText(5), 5, TUTORIAL_TOTAL_STEPS) -- 选择宠物面板显示结果
        ugcprint("【NewPlayerTutorial+OnTutorialPanelNext】数据: stage=" .. tostring(state.stage) .. ", shown=" .. tostring(shown))
        return shown
    elseif state.stage == "rewarded" then
        state.stage = "complete"
        local message = "首轮新手引导完成！继续照顾宠物，解锁更高收益的打工区吧！" -- 引导完成内容
        local shown = ShowMessage(controller, message, TUTORIAL_MESSAGE_DURATION, "新手引导完成", BuildStepText(8), 8, TUTORIAL_TOTAL_STEPS) -- 完成面板显示结果
        ugcprint("【NewPlayerTutorial+OnTutorialPanelNext】数据: stage=" .. tostring(state.stage) .. ", shown=" .. tostring(shown))
        return shown
    elseif state.stage == "complete" then
        local hidden = HideTutorialUI(controller) -- 完成面板隐藏结果
        ugcprint("【NewPlayerTutorial+OnTutorialPanelNext】分支: 引导已完成，隐藏完成面板，hidden=" .. tostring(hidden))
        return hidden
    else
        local hidden = HideTutorialUI(controller) -- 当前提示隐藏结果
        ugcprint("【NewPlayerTutorial+OnTutorialPanelNext】分支: 当前阶段无需推进状态，仅隐藏面板，hidden=" .. tostring(hidden))
        return hidden
    end
end

--- 处理跳过新手引导。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return boolean skipped 是否成功标记跳过
function NewPlayerTutorial.Skip(controller)
    ugcprint("【NewPlayerTutorial+Skip】=== 开始[跳过新手引导] ===")
    if not IsClientController(controller, "Skip") then
        ugcprint("【NewPlayerTutorial+Skip】错误: 端侧校验未通过，未跳过引导")
        return false
    end
    local state = GetTutorialState(controller) -- 当前玩家的本局引导状态
    state.started = true
    state.skipped = true
    state.stage = "skipped"
    local hidden = HideTutorialUI(controller) -- 跳过后面板隐藏结果
    ugcprint("【NewPlayerTutorial+Skip】数据: stage=" .. tostring(state.stage) .. ", hidden=" .. tostring(hidden))
    ugcprint("【NewPlayerTutorial+Skip】=== [跳过新手引导]完毕：" .. ((hidden and "成功") or "部分成功") .. " ===")
    return hidden
end

--- 处理一次打工开始事件。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @return boolean handled 是否被本次引导处理
function NewPlayerTutorial.OnWorkStarted(controller)
    ugcprint("【NewPlayerTutorial+OnWorkStarted】=== 开始[处理打工开始] ===")
    if not IsClientController(controller, "OnWorkStarted") then
        ugcprint("【NewPlayerTutorial+OnWorkStarted】错误: 端侧校验未通过，未处理打工事件")
        return false
    end
    local state = GetTutorialState(controller) -- 当前玩家的本局引导状态
    if state.skipped then
        ugcprint("【NewPlayerTutorial+OnWorkStarted】分支: 引导已跳过，不再显示打工提示")
        return true
    end
    if not state.started then
        ugcprint("【NewPlayerTutorial+OnWorkStarted】分支: 引导尚未启动，忽略打工事件并记录原因")
        return false
    end
    if state.stage == "complete" then
        ugcprint("【NewPlayerTutorial+OnWorkStarted】分支: 引导已完成，不重复显示打工提示")
        return true
    end

    state.stage = "working"
    local message = "打工已开始！等待本次打工收益到账。" -- 打工进行中引导内容
    local shown = ShowMessage(controller, message, TUTORIAL_MESSAGE_DURATION, "开始打工", BuildStepText(6), 6, TUTORIAL_TOTAL_STEPS) -- 打工进行中面板显示结果
    ugcprint("【NewPlayerTutorial+OnWorkStarted】数据: stage=" .. tostring(state.stage) .. ", shown=" .. tostring(shown))
    ugcprint("【NewPlayerTutorial+OnWorkStarted】=== [处理打工开始]完毕：" .. (shown and "成功" or "失败") .. " ===")
    return shown
end

--- 处理一次打工收益到账事件，先展示奖励步骤，等待玩家确认完成。
--- @param controller UGCPlayerController_C 当前玩家控制器
--- @param finalGold number 本次获得金币
--- @param finalExp number 本次获得经验
--- @return boolean handled 是否被本次引导处理
function NewPlayerTutorial.OnWorkRewardClaimed(controller, finalGold, finalExp)
    ugcprint("【NewPlayerTutorial+OnWorkRewardClaimed】=== 开始[处理打工收益] ===")
    ugcprint("【NewPlayerTutorial+OnWorkRewardClaimed】数据: controller=" .. tostring(controller) .. ", finalGold=" .. tostring(finalGold) .. ", finalExp=" .. tostring(finalExp))
    if not IsClientController(controller, "OnWorkRewardClaimed") then
        ugcprint("【NewPlayerTutorial+OnWorkRewardClaimed】错误: 端侧校验未通过，未处理收益事件")
        return false
    end
    local state = GetTutorialState(controller) -- 当前玩家的本局引导状态
    if state.skipped then
        ugcprint("【NewPlayerTutorial+OnWorkRewardClaimed】分支: 引导已跳过，不再显示收益提示")
        return true
    end
    if not state.started then
        ugcprint("【NewPlayerTutorial+OnWorkRewardClaimed】分支: 引导尚未启动，忽略收益事件并记录原因")
        return false
    end
    if state.stage == "complete" then
        ugcprint("【NewPlayerTutorial+OnWorkRewardClaimed】分支: 引导已完成，不重复显示完成提示")
        return true
    end

    state.stage = "rewarded"
    local goldValue = math.floor(tonumber(finalGold) or 0) -- 归一化后的金币奖励
    local expValue = math.floor(tonumber(finalExp) or 0) -- 归一化后的经验奖励
    local message = string.format("收益已到账：金币 +%d，打工经验 +%d。点击知道了完成本轮引导。", goldValue, expValue) -- 奖励到账引导内容
    local shown = ShowMessage(controller, message, TUTORIAL_MESSAGE_DURATION, "收益到账", BuildStepText(7), 7, TUTORIAL_TOTAL_STEPS) -- 奖励到账面板显示结果
    ugcprint("【NewPlayerTutorial+OnWorkRewardClaimed】数据: stage=" .. tostring(state.stage) .. ", goldValue=" .. tostring(goldValue) .. ", expValue=" .. tostring(expValue) .. ", shown=" .. tostring(shown))
    ugcprint("【NewPlayerTutorial+OnWorkRewardClaimed】=== [处理打工收益]完毕：" .. (shown and "成功" or "失败") .. " ===")
    return shown
end

return NewPlayerTutorial
