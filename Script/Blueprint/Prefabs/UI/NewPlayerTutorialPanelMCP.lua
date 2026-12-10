---@class NewPlayerTutorialPanelMCP_C:UUserWidget
---@field background UImage
---@field Image_55 UImage
---@field NextButton UButton
---@field SkipButton UButton
---@field text UTextBlock
---@field TutorialProgress UProgressBar
---@field TutorialStep UTextBlock
---@field TutorialTitle UTextBlock
--Edit Below--

local NewPlayerTutorialPanelMCP = { -- 新手引导面板脚本实例
    bInitDoOnce = false, -- 是否已经完成事件绑定
    CurrentStep = 1, -- 当前引导步骤
    TotalSteps = 8, -- 引导总步骤数
    NextCallback = nil, -- 继续按钮业务回调
    SkipCallback = nil, -- 跳过按钮业务回调
    CanProceedCallback = nil, -- 强引导推进校验回调：返回 false 时点继续只提示、不推进
}
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）

local VISIBLE = 0 -- Slate可见状态
local COLLAPSED = 2 -- Slate折叠状态

--- 复位面板与背景的渲染透明度，避免动效残留把引导面板压成半透明。
--- @param widget NewPlayerTutorialPanelMCP_C 当前引导面板
--- @return boolean reset 是否完成复位
local function ResetPanelRender(widget)
    if not widget then
        return false
    end
    pcall(function()
        if widget.SetRenderOpacity then
            widget:SetRenderOpacity(1.0)
        end
        if widget.background and widget.background.SetRenderOpacity then
            widget.background:SetRenderOpacity(1.0)
        end
    end)
    return true
end

--- 校验控件所属控制器是否为客户端。
--- @param widget NewPlayerTutorialPanelMCP_C 当前引导面板
--- @param functionName string 当前函数名
--- @return boolean isClient 是否允许执行客户端UI逻辑
local function IsClientWidget(widget, functionName)
    local funcName = tostring(functionName or "IsClientWidget") -- 当前函数名
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if not widget then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: widget为空")
        return false
    end
    local ownerOk, owner = pcall(function() -- 获取所属控制器的结果及错误信息
        return widget:GetOwningPlayer()
    end)
    --[[ output log disabled ]]
    if not ownerOk or not owner then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: OwningPlayer不可用")
        return false
    end
    local authorityOk, hasAuthority = pcall(function() -- 读取控制器权限的结果及错误信息
        return owner:HasAuthority()
    end)
    --[[ output log disabled ]]
    if not authorityOk then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: HasAuthority调用失败")
        return false
    end
    if hasAuthority then
        --[[ output log disabled ]]
        return false
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    return true
end

--- 初始化继续和跳过按钮事件。
--- @return boolean initialized 是否完成初始化
function NewPlayerTutorialPanelMCP:LuaInit()
    local funcName = "LuaInit" -- 当前函数名
    --[[ output log disabled ]]
    if self.bInitDoOnce then
        --[[ output log disabled ]]
        return true
    end
    local bindOk, bindError = pcall(function() -- 按钮绑定保护结果及错误信息
        if self.NextButton and self.NextButton.OnClicked then
            self.NextButton.OnClicked:Add(self.NextButton_OnClicked, self)
            --[[ output log disabled ]]
        else
            ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: NextButton不可用")
        end
        if self.SkipButton and self.SkipButton.OnClicked then
            self.SkipButton.OnClicked:Add(self.SkipButton_OnClicked, self)
            --[[ output log disabled ]]
        else
            ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: SkipButton不可用")
        end
    end)
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】数据: bindOk=" .. tostring(bindOk) .. ", error=" .. tostring(bindError))
    if not bindOk then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 按钮事件绑定失败")
        return false
    end
    self.bInitDoOnce = true
    --[[ output log disabled ]]
    return true
end

--- 控件构造时初始化面板并默认隐藏。
--- @return boolean constructed 是否完成构造
function NewPlayerTutorialPanelMCP:Construct()
	self:InitMotion()
    local funcName = "Construct" -- 当前函数名
    --[[ output log disabled ]]
    if not IsClientWidget(self, funcName) then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 端侧校验未通过，未构造面板")
        return false
    end
    local initOk, initError = pcall(function() -- 面板初始化保护结果及错误信息
        self:LuaInit()
        self:UpdateStep("宠物乐园新手指南", "第 1 / 8 步", "欢迎来到宠物乐园！", 1, 8)
        self:SetVisibility(COLLAPSED)
    end)
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】数据: initOk=" .. tostring(initOk) .. ", error=" .. tostring(initError))
    if not initOk then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 面板构造失败")
        return false
    end
    --[[ output log disabled ]]
    return true
end

--- 设置继续和跳过按钮的业务回调。
--- @param nextCallback function|nil 继续按钮回调
--- @param skipCallback function|nil 跳过按钮回调
--- @param canProceedCallback function|nil 强引导推进校验回调，返回 false 表示当前步骤未完成
--- @return boolean bound 是否完成设置
function NewPlayerTutorialPanelMCP:SetCallbacks(nextCallback, skipCallback, canProceedCallback)
    local funcName = "SetCallbacks" -- 当前函数名
    --[[ output log disabled ]]
    if not IsClientWidget(self, funcName) then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 端侧校验未通过，未设置回调")
        return false
    end
    self.NextCallback = nextCallback -- 保存继续按钮回调
    self.SkipCallback = skipCallback -- 保存跳过按钮回调
    self.CanProceedCallback = canProceedCallback -- 保存强引导推进校验回调
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return true
end

--- 更新面板标题、步骤、说明和进度条。
--- @param title string 面板标题
--- @param stepText string 当前步骤文本
--- @param description string 任务说明
--- @param currentStep number 当前步骤序号
--- @param totalSteps number 总步骤数
--- @return boolean updated 是否完成更新
function NewPlayerTutorialPanelMCP:UpdateStep(title, stepText, description, currentStep, totalSteps)
    local funcName = "UpdateStep" -- 当前函数名
    local safeTitle = tostring(title or "宠物乐园新手指南") -- 归一化后的标题
    local safeStepText = tostring(stepText or "") -- 归一化后的步骤文本
    local safeDescription = tostring(description or "") -- 归一化后的任务说明
    local safeCurrentStep = math.max(math.floor(tonumber(currentStep) or 1), 1) -- 归一化后的当前步骤
    local safeTotalSteps = math.max(math.floor(tonumber(totalSteps) or self.TotalSteps or 8), 1) -- 归一化后的总步骤
    local percent = math.min(safeCurrentStep / safeTotalSteps, 1.0) -- 归一化后的进度百分比
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if not IsClientWidget(self, funcName) then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 端侧校验未通过，未更新面板")
        return false
    end
    local updateOk, updateError = pcall(function() -- 控件更新保护结果及错误信息
        if self.TutorialTitle and self.TutorialTitle.SetText then
            self.TutorialTitle:SetText(safeTitle)
        else
            ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: TutorialTitle不可用")
        end
        if self.TutorialStep and self.TutorialStep.SetText then
            self.TutorialStep:SetText(safeStepText)
        else
            ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: TutorialStep不可用")
        end
        if self.text and self.text.SetText then
            self.text:SetText(safeDescription)
        else
            ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: text不可用")
        end
        if self.TutorialProgress and self.TutorialProgress.SetPercent then
            self.TutorialProgress:SetPercent(percent)
        else
            ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: TutorialProgress不可用")
        end
        self.CurrentStep = safeCurrentStep -- 记录当前步骤
        self.TotalSteps = safeTotalSteps -- 记录总步骤数
    end)
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】数据: updateOk=" .. tostring(updateOk) .. ", error=" .. tostring(updateError))
    if not updateOk then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 面板控件更新失败")
        return false
    end
    --[[ output log disabled ]]
    return true
end

--- 显示新手引导面板。
--- @return boolean shown 是否完成显示
function NewPlayerTutorialPanelMCP:ShowTutorial()
    local funcName = "ShowTutorial" -- 当前函数名
    --[[ output log disabled ]]
    if not IsClientWidget(self, funcName) then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 端侧校验未通过，未显示面板")
        return false
    end
    local showOk, showError = pcall(function() -- 显示控件保护结果及错误信息
        ResetPanelRender(self)
        self:SetVisibility(VISIBLE)
    end)
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】数据: showOk=" .. tostring(showOk) .. ", error=" .. tostring(showError))
    return showOk
end

--- 隐藏新手引导面板。
--- @return boolean hidden 是否完成隐藏
function NewPlayerTutorialPanelMCP:HideTutorial()
    local funcName = "HideTutorial" -- 当前函数名
    --[[ output log disabled ]]
    if not IsClientWidget(self, funcName) then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 端侧校验未通过，未隐藏面板")
        return false
    end
    local hideOk, hideError = pcall(function() -- 隐藏控件保护结果及错误信息
        self:SetVisibility(COLLAPSED)
    end)
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】数据: hideOk=" .. tostring(hideOk) .. ", error=" .. tostring(hideError))
    return hideOk
end

--- 处理继续按钮点击并调用业务回调。
--- 强引导：先询问 CanProceedCallback 当前步骤是否允许推进；返回 false 时只弹提示、不隐藏面板。
--- 顺序保持「校验 → 隐藏 → 执行回调」，避免业务回调里显示的新面板又被隐藏掉。
--- @return boolean handled 是否完成处理
function NewPlayerTutorialPanelMCP:NextButton_OnClicked()
    local funcName = "NextButton_OnClicked" -- 当前函数名
    --[[ output log disabled ]]
    if not IsClientWidget(self, funcName) then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 端侧校验未通过，未处理按钮")
        return false
    end

    -- 1) 强引导校验：未完成当前步骤时不允许推进
    local allowProceed = true -- 是否允许推进
    if self.CanProceedCallback then
        local checkOk, checkResult = pcall(function() -- 推进校验保护结果及返回值
            return self.CanProceedCallback(self)
        end)
        if not checkOk then
            ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 推进校验异常, error=" .. tostring(checkResult))
            allowProceed = false
        elseif checkResult == false then
            allowProceed = false
        end
    end
    if not allowProceed then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】分支: 当前步骤未完成，保留引导面板")
        return true
    end

    -- 2) 隐藏旧面板并执行推进
    local hideOk = self:HideTutorial() -- 当前提示隐藏结果
    local callback = self.NextCallback -- 继续按钮回调
    if callback then
        local callbackOk, callbackError = pcall(function() -- 继续回调保护结果及错误信息
            callback(self)
        end)
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】数据: callbackOk=" .. tostring(callbackOk) .. ", error=" .. tostring(callbackError))
    else
        --[[ output log disabled ]]
    end
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】=== [处理继续按钮]完毕：" .. (hideOk and "成功" or "失败") .. " ===")
    return hideOk
end

--- 处理跳过按钮点击并调用业务回调。
--- @return boolean handled 是否完成处理
function NewPlayerTutorialPanelMCP:SkipButton_OnClicked()
    local funcName = "SkipButton_OnClicked" -- 当前函数名
    --[[ output log disabled ]]
    if not IsClientWidget(self, funcName) then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 端侧校验未通过，未处理按钮")
        return false
    end
    local hideOk = self:HideTutorial() -- 跳过后面板隐藏结果
    local callback = self.SkipCallback -- 跳过按钮回调
    if callback then
        local callbackOk, callbackError = pcall(function() -- 跳过回调保护结果及错误信息
            callback(self)
        end)
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】数据: callbackOk=" .. tostring(callbackOk) .. ", error=" .. tostring(callbackError))
    else
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 未配置跳过回调")
    end
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】=== [处理跳过按钮]完毕：" .. (hideOk and "成功" or "失败") .. " ===")
    return hideOk
end

--- 动效初始化：面板入场缓动 + 交互反馈绑定。
--- 仅做展示层反馈：BindButton 内部用事件追加（Add）而非覆盖，不影响既有点击逻辑；
--- 面板入场只改渲染属性（缩放/透明度），不触碰任何业务数据。
function NewPlayerTutorialPanelMCP:InitMotion()
	UIMotionKit.PlayPanelOpen(self, self)
	if self.NextButton then
		UIMotionKit.BindButton(self, self.NextButton, { ExtraKey = "nextbutton" })
	end
	if self.SkipButton then
		UIMotionKit.BindButton(self, self.SkipButton, { ExtraKey = "skipbutton" })
	end
	-- 引导光圈呼吸：不能把面板背景当遮罩（会把整个面板压成半透明），只保留光圈呼吸
	UIMotionKit.PlayGuideSpotlight(self, self.Image_55)
	-- 步骤文本与进度条完全由 UpdateStep 的业务数据驱动：
	-- 禁止用 PlayLoadingProgress 覆盖 TutorialStep（PlayNumberRoll 会把「第 x / 8 步」改写成「0%」）
	ResetPanelRender(self)
end

--- 销毁时释放本界面动效句柄，避免控件销毁后 Tween 回调悬挂。
function NewPlayerTutorialPanelMCP:Destruct()
	UIMotionKit.Release(self)
end

return NewPlayerTutorialPanelMCP
