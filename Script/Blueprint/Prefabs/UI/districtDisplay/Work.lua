---@class Work_C:ObjectPositionWidget
---@field TextBlock_101 UTextBlock
---@field TextBlock_227 UTextBlock
---@field TextBlock_228 UTextBlock
---@field UTRichTextBlock_34 UUTRichTextBlock
--Edit Below--
local Work_C = { bInitDoOnce = false, TargetWorkArea = nil }
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具

--- 打工区 3DUI 最大显示距离（厘米）
--- 必须写到 ParamInfo.MaxShowDistance，这是 ObjectPositionWidget 真正的显示距离字段
local WORK_UI_MAX_SHOW_DISTANCE = 3000

--- 安全设置引擎侧显示距离参数
--- @param self Work_C
local function ApplyShowDistanceParams(self)
	-- ugcprint("【Work+ApplyShowDistanceParams】=== 开始[设置显示距离] ===")
	-- ugcprint("【Work+ApplyShowDistanceParams】数据: targetDistance=" .. tostring(WORK_UI_MAX_SHOW_DISTANCE)
	-- 	.. ", self=" .. tostring(self))

	local ok, err = pcall(function()
		-- ObjectPositionWidget 官方参数：MaxShowDistance 控制超出距离后隐藏
		if self.ParamInfo then
			self.ParamInfo.MaxShowDistance = WORK_UI_MAX_SHOW_DISTANCE
			-- 关闭遮挡隐藏，避免站得很近却被建筑/碰撞误判为遮挡而消失
			self.ParamInfo.BBeOcclusionHide = true
			-- 关闭出屏隐藏，避免镜头轻微偏转就整组消失（由引擎 MaxShowDistance 管距离）
			self.ParamInfo.BOutScreenHide = false
			-- ugcprint("【Work+ApplyShowDistanceParams】分支: 已写 ParamInfo.MaxShowDistance="
			-- 	.. tostring(self.ParamInfo.MaxShowDistance)
			-- 	.. ", BBeOcclusionHide=" .. tostring(self.ParamInfo.BBeOcclusionHide)
			-- 	.. ", BOutScreenHide=" .. tostring(self.ParamInfo.BOutScreenHide))
		else
			-- ugcprint("【Work+ApplyShowDistanceParams】分支: ParamInfo 为空")
		end

		-- DistanceThreshold 仅用于跨阈值事件，保持与显示距离一致，避免误导
		self.DistanceThreshold = WORK_UI_MAX_SHOW_DISTANCE
		-- ugcprint("【Work+ApplyShowDistanceParams】分支: DistanceThreshold="
		-- 	.. tostring(self.DistanceThreshold))
	end)

	if not ok then
		-- ugcprint("【Work+ApplyShowDistanceParams】错误: " .. tostring(err))
		-- ugcprint("【Work+ApplyShowDistanceParams】=== [设置显示距离]完毕：失败 ===")
		return false
	end

	-- ugcprint("【Work+ApplyShowDistanceParams】=== [设置显示距离]完毕：成功 ===")
	return true
end

--- 从目标打工区读取并刷新三个文本控件
--- @param self Work_C
local function RefreshWorkTexts(self)
	-- ugcprint("【Work+RefreshWorkTexts】=== 开始[刷新打工区文本] ===")
	local targetActor = self.TargetWorkArea
	if not targetActor then
		local okGet, got = pcall(function()
			return self:GetTargetActor()
		end)
		if okGet then
			targetActor = got
			self.TargetWorkArea = got
		end
	end

	local dist = self.DistanceToPlayer
	local maxDist = self.ParamInfo and self.ParamInfo.MaxShowDistance or WORK_UI_MAX_SHOW_DISTANCE
	-- ugcprint("【Work+RefreshWorkTexts】数据: targetActor=" .. tostring(targetActor)
	-- 	.. ", DistanceToPlayer=" .. tostring(dist)
	-- 	.. ", MaxShowDistance=" .. tostring(maxDist)
	-- 	.. ", WidgetVisible=" .. tostring(self.WidgetVisible))

	-- 诊断：已挂载但超距时，引擎会隐藏 UI（不是挂载失败）
	if dist ~= nil and maxDist ~= nil and dist > maxDist then
		-- ugcprint("【Work+RefreshWorkTexts】分支: 超出显示距离，UI被引擎隐藏"
		-- 	.. " DistanceToPlayer=" .. tostring(dist)
		-- 	.. " > MaxShowDistance=" .. tostring(maxDist)
		-- 	.. "（走近该打工区即可显示）")
	end

	if not targetActor then
		-- ugcprint("【Work+RefreshWorkTexts】分支: targetActor 为空，写入默认文本")
		if self.TextBlock_228 then
			self.TextBlock_228:SetText("基础打工经验：0")
		end
		if self.TextBlock_227 then
			self.TextBlock_227:SetText("基础打工金币：0")
		end
		if self.TextBlock_101 then
			self.TextBlock_101:SetText("打工区等级：0")
		end
		-- ugcprint("【Work+RefreshWorkTexts】=== [刷新打工区文本]完毕：target为空 ===")
		return
	end

	local exp = targetActor.BaseWorkExp or 0
	local gold = targetActor.BaseWorkGold or 0
	-- 打工区等级优先使用 Actor 蓝图字段 WorkingLevel（用户指定）
	local level = targetActor.WorkingLevel
	--ugcprint("【Work+RefreshWorkTexts】数据: 字段 WorkingLevel=" .. tostring(level))

	-- 字段为空/0 时再尝试 GameAttribute（网络同步兜底），但 0 也可能是合法等级前的未初始化
	if level == nil then
		local okLevel, levelResult = pcall(function()
			return UGCAttributeSystem.GetGameAttributeValue(targetActor, "WorkingLevel")
		end)
		if okLevel and levelResult ~= nil then
			level = levelResult
			-- 回写到字段，后续 Tick 直接用变量
			targetActor.WorkingLevel = level
			-- ugcprint("【Work+RefreshWorkTexts】分支: 字段为空，使用属性 WorkingLevel=" .. tostring(level) .. " 并回写字段")
		else
			level = 0
			-- ugcprint("【Work+RefreshWorkTexts】分支: 字段与属性均不可用，level=0, err=" .. tostring(levelResult))
		end
	else
		-- ugcprint("【Work+RefreshWorkTexts】分支: 使用 Actor.WorkingLevel 字段=" .. tostring(level))
	end

	--ugcprint("【Work+RefreshWorkTexts】数据: BaseWorkExp=" .. tostring(exp).. ", BaseWorkGold=" .. tostring(gold).. ", WorkingLevel=" .. tostring(level))

	if self.TextBlock_228 then
		self.TextBlock_228:SetText("基础打工经验：" .. tostring(exp))
		--ugcprint("【Work+RefreshWorkTexts】分支: 已设置经验文本")
	else
		-- ugcprint("【Work+RefreshWorkTexts】分支: TextBlock_228 为空")
	end

	if self.TextBlock_227 then
		self.TextBlock_227:SetText("基础打工金币：" .. tostring(gold))
		--ugcprint("【Work+RefreshWorkTexts】分支: 已设置金币文本")
	else
		-- ugcprint("【Work+RefreshWorkTexts】分支: TextBlock_227 为空")
	end

	if self.TextBlock_101 then
		self.TextBlock_101:SetText("打工区等级：" .. tostring(level))
		--ugcprint("【Work+RefreshWorkTexts】分支: 已设置等级文本")
	else
		-- ugcprint("【Work+RefreshWorkTexts】分支: TextBlock_101 为空")
	end

	--ugcprint("【Work+RefreshWorkTexts】=== [刷新打工区文本]完毕：成功 ===")
end

function Work_C:Construct()
	-- ugcprint("【Work+Construct】=== 开始[Work 3DUI Construct] ===")
	-- ugcprint("【Work+Construct】数据: self=" .. tostring(self)
	-- 	.. ", 目标显示距离=" .. tostring(WORK_UI_MAX_SHOW_DISTANCE))

	local ok, err = pcall(function()
		ApplyShowDistanceParams(self)
		self:SetRenderTransformPivot({ X = 0.5, Y = 0.5 })
	end)
	if ok then
		-- ugcprint("【Work+Construct】分支: Construct 参数设置成功")
	else
		-- ugcprint("【Work+Construct】错误: " .. tostring(err))
	end
	-- ugcprint("【Work+Construct】=== [Work 3DUI Construct]完毕 ===")
end

--- ObjectPositionWidget 初始化完成回调：绑定目标打工区并刷新文本
--- 注意：不要在这里/Tick 里手动 SetVisibility，会与引擎 Event_UpdateVisibility 抢控制权，
--- 导致"镜头转过来闪一下全显示然后消失"或"靠近了也不显示"
function Work_C:Event_InitParamEnd()
	-- ugcprint("【Work+Event_InitParamEnd】=== 开始[初始化打工区3DUI文本] ===")
	-- ugcprint("【Work+Event_InitParamEnd】数据: self=" .. tostring(self))

	local ok, err = pcall(function()
		-- 再次确保显示距离写入（InitParam 后 ParamInfo 可能被引擎刷新）
		ApplyShowDistanceParams(self)

		local targetActor = self:GetTargetActor()
		self.TargetWorkArea = targetActor
		-- ugcprint("【Work+Event_InitParamEnd】数据: targetActor=" .. tostring(targetActor)
		-- 	.. ", MaxShowDistance=" .. tostring(self.ParamInfo and self.ParamInfo.MaxShowDistance)
		-- 	.. ", DistanceToPlayer=" .. tostring(self.DistanceToPlayer))
		RefreshWorkTexts(self)
	end)

	if not ok then
		-- ugcprint("【Work+Event_InitParamEnd】错误: " .. tostring(err))
	else
		-- ugcprint("【Work+Event_InitParamEnd】分支: 初始化成功")
	end
	-- ugcprint("【Work+Event_InitParamEnd】=== [初始化打工区3DUI文本]完毕 ===")
end

--- 仅做低频文本补刷，不做距离显隐（显隐交给引擎 MaxShowDistance）
function Work_C:Tick(MyGeometry, InDeltaTime)
	local logState = tostring(self.TargetWorkArea) -- 当前绑定打工区状态
	local ugcprint = LimitedLog.CreateStatePrinter(self, "Tick", logState) -- 状态不变最多输出三条，状态变化后重新放行
	if not self._WorkTextTickAccum then
		self._WorkTextTickAccum = 0
	end
	self._WorkTextTickAccum = self._WorkTextTickAccum + (InDeltaTime or 0)
	if self._WorkTextTickAccum < 1.0 then
		return
	end
	self._WorkTextTickAccum = 0

	local ok, err = pcall(function()
		if not self.TargetWorkArea then
			self.TargetWorkArea = self:GetTargetActor()
		end
		if self.TargetWorkArea then
			RefreshWorkTexts(self)
		else
			-- ugcprint("【Work+Tick】分支: TargetWorkArea 仍为空，等待下次")
		end
	end)
	if not ok then
		-- ugcprint("【Work+Tick】错误: " .. tostring(err))
	end
end

function Work_C:Destruct()
	-- ugcprint("【Work+Destruct】=== 开始[销毁Work 3DUI] ===")
	self.TargetWorkArea = nil
	-- ugcprint("【Work+Destruct】=== [销毁Work 3DUI]完毕 ===")
end

-- [Editor Generated Lua] function define Begin:
function Work_C:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- BindingProperty 对 ObjectPositionWidget 不可靠，文本改由 Event_InitParamEnd/Tick 直接 SetText
	-- ugcprint("【Work+LuaInit】=== 完成[跳过BindingProperty，改用SetText] ===")
end

-- [Editor Generated Lua] function define End;

return Work_C
