---@class TiShi_C:UUserWidget
---@field Image_51 UImage
---@field Image_230 UImage
---@field TextBlock_62 UTextBlock
--Edit Below--
local TiShi = { bInitDoOnce = false } 

local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- 统一 UI 动效库（令牌由 MotionConfigTable 驱动）

local TIPS_VISIBLE_DURATION = 2.0 -- 提示文本的默认可见时长。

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
	ClearCloseTimer(self)
	local closeGeneration = self._tipsGeneration -- 本次退场绑定的提示文本代次。
	-- 退场完成后的隐藏动作：若期间已弹出新提示（代次变化），则放弃隐藏，避免把新提示一起关掉。
	local function HideSelf()
		if self._tipsGeneration ~= closeGeneration then
			ugcprint("【TiShi+CloseSelf.HideSelf】分支: 退场回调已过期，跳过隐藏, self=" .. tostring(self) .. ", currentGeneration=" .. tostring(self._tipsGeneration) .. ", callbackGeneration=" .. tostring(closeGeneration))
			return
		end
		self:SetVisibility(ESlateVisibility.Collapsed)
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
	local releasedCount = UIMotionKit.Release(self) -- 停掉本宿主残留 Tween 并复位渲染状态，避免句柄悬挂。
	ugcprint("【TiShi+Destruct】出口: 已释放宿主动效资源, self=" .. tostring(self) .. ", releasedCount=" .. tostring(releasedCount))
end

-- 外部调用设置提示文本并显示
---@param TipText string 提示文本内容
function TiShi:InitUI(TipText)
	ugcprint(string.format("【TiShi+InitUI】=== 开始初始化, TipText: %s ===", TipText or ""))
	self.TipText = tostring(TipText or "") -- 当前提示文本，重复调用时覆盖旧文本。
	local textRefreshOk, textRefreshError = pcall(function() -- 重新绑定文本属性，确保复用控件时读取最新TipText。
		if self.TextBlock_62 then
			self.TextBlock_62:BindingProperty("Text", self.TextBlock_62_Text, self)
		else
			error("TextBlock_62为空")
		end
	end)
	ugcprint("【TiShi+InitUI】数据: self=" .. tostring(self) .. ", textRefreshOk=" .. tostring(textRefreshOk) .. ", textRefreshError=" .. tostring(textRefreshError) .. ", TipText=" .. tostring(self.TipText))
	if not textRefreshOk then
		ugcprint("【TiShi+InitUI】错误: 绑定最新提示文本失败, Error=" .. tostring(textRefreshError))
	end
	local timerStarted = RestartCloseTimer(self) -- 最新提示文本对应的关闭定时器启动结果。
	self:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
	-- 入场动效：只缩放可见气泡 Image_230；不碰透明点击区 Image_51，避免点击热区被缩放后点不到。
	-- 依据 UMG 控件树：Image_51 brush=TouMingDi（全屏点击区）、Image_230 brush=TiShi（可见气泡）。
	local motionOk, motionErr = pcall(function()
		UIMotionKit.PlayPanelOpen(self, self.Image_230)
	end)
	ugcprint("【TiShi+InitUI】数据: motionOk=" .. tostring(motionOk) .. ", motionErr=" .. tostring(motionErr))
	if not motionOk then
		ugcprint("【TiShi+InitUI】错误: 入场动效执行失败，提示仍按无动效显示, Error=" .. tostring(motionErr))
	end
	ugcprint("【TiShi+InitUI】=== 初始化完毕, timerStarted=" .. tostring(timerStarted) .. " ===")
end

return TiShi
