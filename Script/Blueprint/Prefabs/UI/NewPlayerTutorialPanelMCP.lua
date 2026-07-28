---@class NewPlayerTutorialPanelMCP_C:UUserWidget
---@field background UImage
---@field NextButton UButton
---@field NextButtonText UTextBlock
---@field SkipButton UButton
---@field SkipButtonText UTextBlock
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
}

local VISIBLE = 0 -- Slate可见状态
local COLLAPSED = 2 -- Slate折叠状态

--- 校验控件所属控制器是否为客户端。
--- @param widget NewPlayerTutorialPanelMCP_C 当前引导面板
--- @param functionName string 当前函数名
--- @return boolean isClient 是否允许执行客户端UI逻辑
local function IsClientWidget(widget, functionName)
    local funcName = tostring(functionName or "IsClientWidget") -- 当前函数名
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】=== 开始[校验UI端侧] ===")
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】数据: self=" .. tostring(widget))
    if not widget then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: widget为空")
        return false
    end
    local ownerOk, owner = pcall(function() -- 获取所属控制器的结果及错误信息
        return widget:GetOwningPlayer()
    end)
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】数据: ownerOk=" .. tostring(ownerOk) .. ", owner=" .. tostring(owner))
    if not ownerOk or not owner then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: OwningPlayer不可用")
        return false
    end
    local authorityOk, hasAuthority = pcall(function() -- 读取控制器权限的结果及错误信息
        return owner:HasAuthority()
    end)
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】数据: authorityOk=" .. tostring(authorityOk) .. ", HasAuthority=" .. tostring(hasAuthority))
    if not authorityOk then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: HasAuthority调用失败")
        return false
    end
    if hasAuthority then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】分支: 当前为服务端，禁止执行客户端UI逻辑")
        return false
    else
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】分支: 当前为客户端，允许执行UI逻辑")
    end
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】=== [校验UI端侧]完毕：成功 ===")
    return true
end

--- 初始化继续和跳过按钮事件。
--- @return boolean initialized 是否完成初始化
function NewPlayerTutorialPanelMCP:LuaInit()
    local funcName = "LuaInit" -- 当前函数名
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】=== 开始[初始化按钮事件] ===")
    if self.bInitDoOnce then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】分支: 已初始化，避免重复绑定")
        return true
    end
    local bindOk, bindError = pcall(function() -- 按钮绑定保护结果及错误信息
        if self.NextButton and self.NextButton.OnClicked then
            self.NextButton.OnClicked:Add(self.NextButton_OnClicked, self)
            ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】分支: NextButton绑定成功")
        else
            ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: NextButton不可用")
        end
        if self.SkipButton and self.SkipButton.OnClicked then
            self.SkipButton.OnClicked:Add(self.SkipButton_OnClicked, self)
            ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】分支: SkipButton绑定成功")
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
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】=== [初始化按钮事件]完毕：成功 ===")
    return true
end

--- 控件构造时初始化面板并默认隐藏。
--- @return boolean constructed 是否完成构造
function NewPlayerTutorialPanelMCP:Construct()
    local funcName = "Construct" -- 当前函数名
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】=== 开始[构造新手引导面板] ===")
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
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】=== [构造新手引导面板]完毕：成功 ===")
    return true
end

--- 设置继续和跳过按钮的业务回调。
--- @param nextCallback function|nil 继续按钮回调
--- @param skipCallback function|nil 跳过按钮回调
--- @return boolean bound 是否完成设置
function NewPlayerTutorialPanelMCP:SetCallbacks(nextCallback, skipCallback)
    local funcName = "SetCallbacks" -- 当前函数名
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】=== 开始[设置面板回调] ===")
    if not IsClientWidget(self, funcName) then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 端侧校验未通过，未设置回调")
        return false
    end
    self.NextCallback = nextCallback -- 保存继续按钮回调
    self.SkipCallback = skipCallback -- 保存跳过按钮回调
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】数据: nextCallback=" .. tostring(nextCallback) .. ", skipCallback=" .. tostring(skipCallback))
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】=== [设置面板回调]完毕：成功 ===")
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
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】=== 开始[更新面板内容] ===")
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】数据: title=" .. safeTitle .. ", stepText=" .. safeStepText .. ", percent=" .. tostring(percent))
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
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】=== [更新面板内容]完毕：成功 ===")
    return true
end

--- 显示新手引导面板。
--- @return boolean shown 是否完成显示
function NewPlayerTutorialPanelMCP:ShowTutorial()
    local funcName = "ShowTutorial" -- 当前函数名
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】=== 开始[显示面板] ===")
    if not IsClientWidget(self, funcName) then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 端侧校验未通过，未显示面板")
        return false
    end
    local showOk, showError = pcall(function() -- 显示控件保护结果及错误信息
        self:SetVisibility(VISIBLE)
    end)
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】数据: showOk=" .. tostring(showOk) .. ", error=" .. tostring(showError))
    return showOk
end

--- 隐藏新手引导面板。
--- @return boolean hidden 是否完成隐藏
function NewPlayerTutorialPanelMCP:HideTutorial()
    local funcName = "HideTutorial" -- 当前函数名
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】=== 开始[隐藏面板] ===")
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
--- @return boolean handled 是否完成处理
function NewPlayerTutorialPanelMCP:NextButton_OnClicked()
    local funcName = "NextButton_OnClicked" -- 当前函数名
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】=== 开始[处理继续按钮] ===")
    if not IsClientWidget(self, funcName) then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 端侧校验未通过，未处理按钮")
        return false
    end
    local hideOk = self:HideTutorial() -- 当前提示隐藏结果
    local callback = self.NextCallback -- 继续按钮回调
    if callback then
        local callbackOk, callbackError = pcall(function() -- 继续回调保护结果及错误信息
            callback(self)
        end)
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】数据: callbackOk=" .. tostring(callbackOk) .. ", error=" .. tostring(callbackError))
    else
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】分支: 未配置继续回调")
    end
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】=== [处理继续按钮]完毕：" .. (hideOk and "成功" or "失败") .. " ===")
    return hideOk
end

--- 处理跳过按钮点击并调用业务回调。
--- @return boolean handled 是否完成处理
function NewPlayerTutorialPanelMCP:SkipButton_OnClicked()
    local funcName = "SkipButton_OnClicked" -- 当前函数名
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】=== 开始[处理跳过按钮] ===")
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

return NewPlayerTutorialPanelMCP
