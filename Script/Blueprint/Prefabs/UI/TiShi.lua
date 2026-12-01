---@class TiShi_C:UUserWidget
---@field Image_51 UImage
---@field Image_230 UImage
---@field TextBlock_62 UTextBlock
--Edit Below--
local TiShi = { bInitDoOnce = false } 

local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- 统一 UI 动效库（令牌由 MotionConfigTable 驱动）

local TIPS_VISIBLE_DURATION = 2.0 -- 提示文本的默认可见时长。
local TIPS_MIN_VISIBLE_DURATION = 1.0 -- 单条提示的最短可见时长：不足该时长就到达的新提示改为排队，保证上一条至少完整展示1秒。

--- 清理「最短展示窗口」定时器。
---@param self TiShi_C 当前提示控件
---@return boolean cleared 是否完成清理
local function ClearMinVisibleTimer(self)
	local minVisibleTimer = self._tipsMinVisibleTimer -- 当前最短展示窗口定时器句柄。
	self._tipsMinVisibleTimer = nil
	if not minVisibleTimer then
		return true
	end
	local clearOk, clearError = pcall(function()
		UGCGameSystem.ClearTimer(self, minVisibleTimer)
	end)
	if not clearOk then
		ugcprint("【TiShi+ClearMinVisibleTimer】错误: 清理最短展示窗口定时器失败, Error=" .. tostring(clearError))
	end
	return clearOk
end

--- 启动「最短展示窗口」：窗口期内到达的新提示改为排队，窗口结束时再显示排队文本。
--- 用一次性定时器表达窗口，不依赖世界时间接口；窗口结束时若已有排队文本会立刻补显示。
---@param self TiShi_C 当前提示控件
---@return boolean started 是否成功创建窗口定时器
local function StartMinVisibleWindow(self)
	ClearMinVisibleTimer(self)
	self._tipsMinVisibleGeneration = (tonumber(self._tipsMinVisibleGeneration) or 0) + 1 -- 当前窗口代次。
	local minVisibleGeneration = self._tipsMinVisibleGeneration -- 本次窗口回调绑定的代次。
	self.bTipMinVisible = true -- 窗口期内到达的新提示统一排队。
	local timerOk, timerHandle = pcall(function()
		return UGCGameSystem.SetTimer(self, function()
			if self._tipsMinVisibleGeneration ~= minVisibleGeneration then
				ugcprint("【TiShi+StartMinVisibleWindow.Callback】分支: 旧最短展示窗口回调已失效, currentGeneration=" .. tostring(self._tipsMinVisibleGeneration) .. ", callbackGeneration=" .. tostring(minVisibleGeneration))
				return
			end
			self._tipsMinVisibleTimer = nil
			self.bTipMinVisible = false -- 窗口结束，后续提示可直接覆盖。
			local pendingTipText = self._pendingTipText -- 窗口期内排队的最新提示文本。
			self._pendingTipText = nil
			if pendingTipText ~= nil then
				self._pendingClose = false -- 有新提示要显示，作废窗口期内被拒绝的关闭请求。
				self:ShowTipNow(pendingTipText) -- 窗口结束后立即补显示排队提示。
			elseif self._pendingClose == true then
				self._pendingClose = false -- 补执行窗口期内被拒绝的关闭请求，避免提示永远不消失。
				self:CloseSelf()
			end
			ugcprint("【TiShi+StartMinVisibleWindow.Callback】出口: 最短展示窗口结束, self=" .. tostring(self) .. ", hasPendingTip=" .. tostring(pendingTipText ~= nil))
		end, TIPS_MIN_VISIBLE_DURATION, false)
	end)
	if not timerOk or not timerHandle then
		self.bTipMinVisible = false -- 定时器失败必须放开标志，否则后续提示会被永远排队。
		ugcprint("【TiShi+StartMinVisibleWindow】错误: 创建最短展示窗口定时器失败，本条提示不做最短展示保护, Error=" .. tostring(timerHandle))
		return false
	end
	self._tipsMinVisibleTimer = timerHandle
	ugcprint("【TiShi+StartMinVisibleWindow】出口: 已启动最短展示窗口, self=" .. tostring(self) .. ", duration=" .. tostring(TIPS_MIN_VISIBLE_DURATION) .. ", timerHandle=" .. tostring(timerHandle))
	return true
end

--- 清理当前提示的客户端定时器，避免旧提示回调影响新提示。
---@param self TiShi_C 当前提示控件
---@return boolean cleared 是否完成清理
local function ClearCloseTimer(self)
	local closeTimer = self.CloseTimer -- 当前提示关闭定时器句柄。
	self.CloseTimer = nil
	if not closeTimer then
		return true
	end

	local clearOk, clearError = pcall(function() -- 清理提示关闭定时器的保护结果。
		UGCGameSystem.ClearTimer(self, closeTimer)
	end)
	ugcprint("【TiShi+ClearCloseTimer】数据: self=" .. tostring(self) .. ", clearOk=" .. tostring(clearOk) .. ", clearError=" .. tostring(clearError))
	if not clearOk then
		ugcprint("【TiShi+ClearCloseTimer】错误: 清理旧提示关闭定时器失败, Error=" .. tostring(clearError))
	end
	return clearOk
end

--- 启动当前提示的关闭定时器，并使用代次保护最新文本。
---@param self TiShi_C 当前提示控件
---@return boolean started 是否成功创建定时器
local function RestartCloseTimer(self)
	self._tipsGeneration = (tonumber(self._tipsGeneration) or 0) + 1 -- 当前提示文本代次。
	local tipsGeneration = self._tipsGeneration -- 本次定时器绑定的提示文本代次。
	ClearCloseTimer(self)

	local timerOk, timerHandle = pcall(function() -- 创建提示关闭定时器的保护结果与句柄。
		return UGCGameSystem.SetTimer(self, function()
			if self._tipsGeneration ~= tipsGeneration then
				ugcprint("【TiShi+RestartCloseTimer.Callback】分支: 旧提示关闭回调已失效, self=" .. tostring(self) .. ", currentGeneration=" .. tostring(self._tipsGeneration) .. ", callbackGeneration=" .. tostring(tipsGeneration))
				return
			end
			self.CloseTimer = nil
			self:CloseSelf()
		end, TIPS_VISIBLE_DURATION, false)
	end)
	if not timerOk or not timerHandle then
		ugcprint("【TiShi+RestartCloseTimer】错误: 创建提示关闭定时器失败, self=" .. tostring(self) .. ", timerOk=" .. tostring(timerOk) .. ", timerError=" .. tostring(timerHandle))
		return false
	end

	self.CloseTimer = timerHandle
	ugcprint("【TiShi+RestartCloseTimer】出口: 已绑定最新提示关闭定时器, self=" .. tostring(self) .. ", generation=" .. tostring(tipsGeneration) .. ", timerHandle=" .. tostring(timerHandle))
	return true
end


function TiShi:Construct()
	ugcprint("【TiShi+Construct】=== 开始创建提示UI ===")
	self:LuaInit();
	ugcprint("【TiShi+Construct】=== 创建提示UI完毕 ===")
end


-- function TiShi:Tick(MyGeometry, InDeltaTime)

-- end

-- function TiShi:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function TiShi:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.Image_51.OnMouseButtonDownEvent:Bind(self.Image_51_OnMouseButtonDownEvent, self);
	self.TextBlock_62:BindingProperty("Text", self.TextBlock_62_Text, self);
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	-- [Editor Generated Lua] BindingEvent End;
end

function TiShi:Image_51_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	-- Image_51 是全屏透明点击区。喂食区点「确认投喂」后容易连点，第二次点击会直接命中这里，
	-- 把刚弹出的提示立刻关掉（表现为气泡只闪一下）。所以展示不足最短时长时忽略点击关闭。
	if self.bTipMinVisible == true then
		ugcprint("【TiShi+Image_51_OnMouseButtonDownEvent】分支: 提示展示不足" .. tostring(TIPS_MIN_VISIBLE_DURATION) .. "秒，忽略本次点击关闭, self=" .. tostring(self))
		return nil;
	end
	ugcprint("【TiShi+Image_51_OnMouseButtonDownEvent】=== 开始点击关闭自身 ===")
	self:CloseSelf()
	ugcprint("【TiShi+Image_51_OnMouseButtonDownEvent】=== 点击关闭自身完毕 ===")
	return nil;
end

function TiShi:TextBlock_62_Text(ReturnValue)
	return self.TipText or "";
end

-- [Editor Generated Lua] function define End;

-- 关闭自身UI（先播退场动效再隐藏；用提示代次防止过期退场回调误关新提示）
function TiShi:CloseSelf()
	--[[ output log disabled ]]
	-- 最短展示期内拒绝关闭：点击全屏区、连带关闭请求等任何路径都不许把刚弹出的提示立刻收掉。
	if self.bTipMinVisible == true then
		self._pendingClose = true -- 记下这次关闭请求，等最短展示窗口结束后补执行，避免提示永远不消失。
		ugcprint("【TiShi+CloseSelf】分支: 提示展示不足" .. tostring(TIPS_MIN_VISIBLE_DURATION) .. "秒，忽略本次关闭请求并延迟到窗口结束, self=" .. tostring(self))
		return
	end
	ClearCloseTimer(self)
	local closeGeneration = self._tipsGeneration -- 本次退场绑定的提示文本代次。
	-- 退场完成后的隐藏动作：若期间已弹出新提示（代次变化），则放弃隐藏，避免把新提示一起关掉。
	local function HideSelf()
		if self._tipsGeneration ~= closeGeneration then
			ugcprint("【TiShi+CloseSelf.HideSelf】分支: 退场回调已过期，跳过隐藏, self=" .. tostring(self) .. ", currentGeneration=" .. tostring(self._tipsGeneration) .. ", callbackGeneration=" .. tostring(closeGeneration))
			return
		end
		self:SetVisibility(ESlateVisibility.Collapsed)
		self.bTipMinVisible = false -- 提示已隐藏，最短展示窗口随之失效。
		self._pendingTipText = nil -- 提示已被关闭，不再补显示排队文本；新提示会重新走完整流程。
		ClearMinVisibleTimer(self)
		ugcprint("【TiShi+CloseSelf.HideSelf】出口: 提示已隐藏, self=" .. tostring(self))
	end
	local motionOk, motionErr = pcall(function()
		UIMotionKit.PlayPanelClose(self, self.Image_230, { OnFinished = HideSelf })
	end)
	ugcprint("【TiShi+CloseSelf】数据: self=" .. tostring(self) .. ", motionOk=" .. tostring(motionOk) .. ", motionErr=" .. tostring(motionErr))
	if not motionOk then
		ugcprint("【TiShi+CloseSelf】错误: 退场动效执行失败，改为直接隐藏, Error=" .. tostring(motionErr))
		HideSelf()
	end
	--[[ output log disabled ]]
end

--- 控件销毁时清理提示定时器并释放残留动效。
function TiShi:Destruct()
	ClearCloseTimer(self)
	ClearMinVisibleTimer(self)
	self.bTipMinVisible = false -- 控件销毁后最短展示窗口失效。
	self._pendingTipText = nil -- 控件销毁后排队文本不再有意义，一并丢弃。
	local releasedCount = UIMotionKit.Release(self) -- 停掉本宿主残留 Tween 并复位渲染状态，避免句柄悬挂。
	ugcprint("【TiShi+Destruct】出口: 已释放宿主动效资源, self=" .. tostring(self) .. ", releasedCount=" .. tostring(releasedCount))
end

--- 立即展示一条提示文本（刷新文本、重启关闭定时器、播放入场动效）。
--- 只由 InitUI 与排队定时器调用，外部统一走 InitUI。
---@param TipText string 提示文本内容
function TiShi:ShowTipNow(TipText)
	ugcprint(string.format("【TiShi+ShowTipNow】=== 开始立即展示, TipText: %s ===", TipText or ""))
	self.TipText = tostring(TipText or "") -- 当前提示文本，重复调用时覆盖旧文本。
	self._pendingClose = false -- 新提示开始展示，作废上一条残留的关闭请求。
	local textRefreshOk, textRefreshError = pcall(function() -- 重新绑定文本属性，确保复用控件时读取最新TipText。
		if self.TextBlock_62 then
			self.TextBlock_62:BindingProperty("Text", self.TextBlock_62_Text, self)
		else
			error("TextBlock_62为空")
		end
	end)
	ugcprint("【TiShi+ShowTipNow】数据: self=" .. tostring(self) .. ", textRefreshOk=" .. tostring(textRefreshOk) .. ", textRefreshError=" .. tostring(textRefreshError) .. ", TipText=" .. tostring(self.TipText))
	if not textRefreshOk then
		ugcprint("【TiShi+ShowTipNow】错误: 绑定最新提示文本失败, Error=" .. tostring(textRefreshError))
	end
	local timerStarted = RestartCloseTimer(self) -- 最新提示文本对应的关闭定时器启动结果。
	self:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
	-- 入场动效：只缩放可见气泡 Image_230；不碰透明点击区 Image_51，避免点击热区被缩放后点不到。
	-- 依据 UMG 控件树：Image_51 brush=TouMingDi（全屏点击区）、Image_230 brush=TiShi（可见气泡）。
	local motionOk, motionErr = pcall(function()
		UIMotionKit.PlayPanelOpen(self, self.Image_230)
	end)
	ugcprint("【TiShi+ShowTipNow】数据: motionOk=" .. tostring(motionOk) .. ", motionErr=" .. tostring(motionErr))
	if not motionOk then
		ugcprint("【TiShi+ShowTipNow】错误: 入场动效执行失败，提示仍按无动效显示, Error=" .. tostring(motionErr))
	end
	local windowStarted = StartMinVisibleWindow(self) -- 最短展示窗口启动结果：窗口期内到达的新提示会排队。
	ugcprint("【TiShi+ShowTipNow】=== 立即展示完毕, timerStarted=" .. tostring(timerStarted) .. ", windowStarted=" .. tostring(windowStarted) .. " ===")
end

-- 外部调用设置提示文本并显示
--- 展示提示文本。若当前提示展示不足 TIPS_MIN_VISIBLE_DURATION，
--- 本次文本改为排队（只保留最新一条），等当前提示满 1 秒后再显示，避免被瞬间覆盖看不清。
---@param TipText string 提示文本内容
function TiShi:InitUI(TipText)
	local newTipText = tostring(TipText or "") -- 本次请求显示的提示文本。
	local currentTipText = tostring(self.TipText or "") -- 当前正在展示的提示文本。
	if self.bTipMinVisible == true and newTipText ~= currentTipText then
		self._pendingTipText = newTipText -- 只保留最新一条排队文本，多次到达时后者覆盖前者。
		ugcprint("【TiShi+InitUI】分支: 当前提示展示不足" .. tostring(TIPS_MIN_VISIBLE_DURATION) .. "秒，本次提示排队显示, currentTipText=" .. currentTipText .. ", pendingTipText=" .. newTipText)
		return
	end
	self._pendingTipText = nil
	self:ShowTipNow(newTipText)
end

return TiShi
