---@class RenWuLan_C:UUserWidget
---@field Image_122 UImage
---@field Image_123 UImage
---@field Image_124 UImage
---@field Image_125 UImage
---@field Image_126 UImage
---@field Image_144 UImage
---@field Image_DayWorkRedDot UImage
---@field Image_PerfectWorkRedDot UImage
--Edit Below--
local RenWuLan = { bInitDoOnce = false } 
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）

--- 任务红点配置。
--- WidgetField 为 UMG 控件名，AttributeName / TargetCount 必须与 RenWu_1（每日打工）、RenWu_2（每日完美打工）的领取条件保持一致，
--- 否则会出现"任务页可领取但列表没红点"的不一致。
local RED_DOT_TASKS = {
	{ Key = "DayWork", WidgetField = "Image_DayWorkRedDot", AttributeName = "DaylityWorkCount", TargetCount = 10 },
	{ Key = "PerfectWork", WidgetField = "Image_PerfectWorkRedDot", AttributeName = "DaylityPerfectWorkCount", TargetCount = 5 },
}

local CLAIMED_ATTRIBUTE_FLAG = 9999999 -- 服务端领取奖励后写入的哨兵值，与 RenWu_1 / RenWu_2 的已领取判定一致。
local RED_DOT_SHOW_AFTER_CLAIMED = false -- true：领取后红点也保留；false：只在"已达成但未领取"时提示（当前语义）。


function RenWuLan:Construct()
	self:InitMotion()
	self:LuaInit();
	self:InitRedDots();
end


-- function RenWuLan:Tick(MyGeometry, InDeltaTime)

-- end

-- function RenWuLan:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function RenWuLan:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.Image_122.OnMouseButtonDownEvent:Bind(self.Image_122_OnMouseButtonDownEvent, self);
	self.Image_123.OnMouseButtonDownEvent:Bind(self.Image_123_OnMouseButtonDownEvent, self);
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	-- [Editor Generated Lua] BindingEvent End;
end

--- 点击跳转到任务页面1 RenWu_1
function RenWuLan:Image_122_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	--[[ output log disabled ]]
	-- 关闭父UI（引用由RenWu_1/RenWu_2在LuaInit时注入）
	if self.ParentWidget then
		--[[ output log disabled ]]
		local unregisterOk, unregisterResult = pcall(function() -- 页签切换前当前任务页的委托解绑结果。
			if self.ParentWidget.UnregisterDayWorkCountChangedDelegate then
				return self.ParentWidget:UnregisterDayWorkCountChangedDelegate()
		elseif self.ParentWidget.UnregisterPerfectWorkCountChangedDelegate then
				return self.ParentWidget:UnregisterPerfectWorkCountChangedDelegate()
		end
			return true
		end)
		ugcprint("【RenWuLan+Image_122_OnMouseButtonDownEvent】关键数据: unregisterOk=" .. tostring(unregisterOk) .. ", unregisterResult=" .. tostring(unregisterResult))
		UGCWidgetManagerSystem.HideWidget(self.ParentWidget)
		UGCWidgetManagerSystem.DestroyWidget(self.ParentWidget)
		self.ParentWidget = nil
	end
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【RenWuLan+Image_122_OnMouseButtonDownEvent】错误: PlayerController为空")
		return nil
	end
	local RWClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/RenWu/RenWu_1.RenWu_1_C'))
	if not RWClass then
		ugcprint("【RenWuLan+Image_122_OnMouseButtonDownEvent】错误: 无法加载RenWu_1类")
		return nil
	end
	local RWUI = UserWidget.NewWidgetObjectBP(PlayerController, RWClass)
	if not RWUI then
		ugcprint("【RenWuLan+Image_122_OnMouseButtonDownEvent】错误: 无法创建RenWu_1实例")
		return nil
	end
	RWUI:AddToViewport(500)
	--[[ output log disabled ]]
	return nil
end

--- 点击跳转到任务页面2 RenWu_2
function RenWuLan:Image_123_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	--[[ output log disabled ]]
	-- 关闭父UI（引用由RenWu_1/RenWu_2在LuaInit时注入）
	if self.ParentWidget then
		--[[ output log disabled ]]
		local unregisterOk, unregisterResult = pcall(function() -- 页签切换前当前任务页的委托解绑结果。
			if self.ParentWidget.UnregisterDayWorkCountChangedDelegate then
				return self.ParentWidget:UnregisterDayWorkCountChangedDelegate()
			elseif self.ParentWidget.UnregisterPerfectWorkCountChangedDelegate then
				return self.ParentWidget:UnregisterPerfectWorkCountChangedDelegate()
			end
			return true
		end)
		ugcprint("【RenWuLan+Image_123_OnMouseButtonDownEvent】关键数据: unregisterOk=" .. tostring(unregisterOk) .. ", unregisterResult=" .. tostring(unregisterResult))
		UGCWidgetManagerSystem.HideWidget(self.ParentWidget)
		UGCWidgetManagerSystem.DestroyWidget(self.ParentWidget)
		self.ParentWidget = nil
	end
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【RenWuLan+Image_123_OnMouseButtonDownEvent】错误: PlayerController为空")
		return nil
	end
	local RWClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/RenWu/RenWu_2.RenWu_2_C'))
	if not RWClass then
		ugcprint("【RenWuLan+Image_123_OnMouseButtonDownEvent】错误: 无法加载RenWu_2类")
		return nil
	end
	local RWUI = UserWidget.NewWidgetObjectBP(PlayerController, RWClass)
	if not RWUI then
		ugcprint("【RenWuLan+Image_123_OnMouseButtonDownEvent】错误: 无法创建RenWu_2实例")
		return nil
	end
	RWUI:AddToViewport(500)
	--[[ output log disabled ]]
	return nil
end

-- [Editor Generated Lua] function define End;

--- 动效初始化：面板入场缓动 + 交互反馈绑定。
--- 仅做展示层反馈：BindButton 内部用事件追加（Add）而非覆盖，不影响既有点击逻辑；
--- 面板入场只改渲染属性（缩放/透明度），不触碰任何业务数据。
function RenWuLan:InitMotion()
	UIMotionKit.PlayPanelOpen(self, self)
	-- 任务条目错峰入场（淡入 + 上移）
	UIMotionKit.PlayListStagger(self, { self.Image_122, self.Image_123, self.Image_124, self.Image_125, self.Image_126 })
end

--- 取红点控件：优先用 UMG 变量字段，取不到时回退到按控件名查找。
--- 回退是为了避免"变量绑定还没生成 / 字段名与控件名不一致"时整块红点静默失效。
--- @param TaskConfig table 单条红点配置
--- @return UImage|nil 红点控件
function RenWuLan:ResolveRedDotWidget(TaskConfig)
	local Widget = self[TaskConfig.WidgetField] -- UMG 变量字段直接命中。
	if Widget then
		return Widget
	end
	if self.GetWidgetFromName then
		local queryOk, FoundWidget = pcall(function() -- 按控件名查找的结果，避免接口缺失直接抛错。
			return self:GetWidgetFromName(TaskConfig.WidgetField)
		end)
		if queryOk and FoundWidget then
			self[TaskConfig.WidgetField] = FoundWidget -- 缓存到字段，后续刷新不再重复查找。
			return FoundWidget
		end
	end
	return nil
end

--- 刷新任务列表条目右下角红点。
--- 覆盖两个时机：① 进入任务界面时识别到任务已完成 → 立刻亮红点；② 停留界面期间属性同步（打工计数变化 / 领取回写）→ 实时刷新。
--- 判定语义：计数达到任务阈值且尚未领取（领取后服务端写入 9999999 哨兵值）时显示红点。
--- @return nil
function RenWuLan:RefreshRedDots()
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self) -- 当前本地玩家控制器。
	if not PlayerController then
		return
	end
	local PlayerPawn = PlayerController:K2_GetPawn() -- 任务计数属性所在的角色。
	if not PlayerPawn then
		return
	end
	for _, TaskConfig in ipairs(RED_DOT_TASKS) do
		local Count = math.floor(tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, TaskConfig.AttributeName)) or 0) -- 当前任务计数。
		local bReached = Count >= TaskConfig.TargetCount -- 是否已达成任务条件。
		local bClaimed = Count >= CLAIMED_ATTRIBUTE_FLAG -- 是否已领取（服务端哨兵值）。
		local bVisible = bReached and (RED_DOT_SHOW_AFTER_CLAIMED or not bClaimed) -- 红点最终显隐。
		local RedDotWidget = self:ResolveRedDotWidget(TaskConfig) -- 该条目对应的红点控件。
		if RedDotWidget then
			-- 红点不参与点击命中，避免挡住条目本身的点击事件。
			RedDotWidget:SetVisibility(bVisible and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed)
		end
	end
end

--- 注册任务计数属性变化回调，让红点在界面停留期间跟随任务状态自动刷新。
--- @return boolean 是否注册成功（无角色或全部注册失败返回 false）
function RenWuLan:RegisterRedDotDelegates()
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self) -- 当前本地玩家控制器。
	local PlayerPawn = PlayerController and PlayerController:K2_GetPawn() or nil -- 属性宿主。
	if not PlayerPawn then
		return false
	end
	self.RedDotDelegateOwner = PlayerPawn -- 委托所属角色，销毁时用于解绑。
	self.RedDotDelegates = {} -- 属性名 → 代理句柄。
	local registeredCount = 0 -- 成功注册的委托数量。
	for _, TaskConfig in ipairs(RED_DOT_TASKS) do
		local registerOk, changedDelegate = pcall(function() -- 单条属性委托的注册结果。
			return UGCAttributeSystem.AddGameAttributeChangedDelegate(PlayerPawn, TaskConfig.AttributeName, function()
				self:RefreshRedDots()
			end)
		end)
		if registerOk and changedDelegate then
			self.RedDotDelegates[TaskConfig.AttributeName] = changedDelegate
			registeredCount = registeredCount + 1
		else
			ugcprint("【RenWuLan+RegisterRedDotDelegates】错误: 注册失败, Attribute=" .. tostring(TaskConfig.AttributeName) .. ", Error=" .. tostring(changedDelegate))
		end
	end
	return registeredCount > 0
end

--- 移除任务计数属性变化回调，供销毁路径复用。
--- @return nil
function RenWuLan:UnregisterRedDotDelegates()
	if not (self.RedDotDelegateOwner and self.RedDotDelegates) then
		return
	end
	for AttributeName, Delegate in pairs(self.RedDotDelegates) do
		local removeOk, removeError = pcall(function() -- 单条委托移除结果与错误信息。
			UGCAttributeSystem.RemoveGameAttributeChangedDelegate(self.RedDotDelegateOwner, AttributeName, Delegate)
		end)
		if not removeOk then
			ugcprint("【RenWuLan+UnregisterRedDotDelegates】错误: 移除委托失败, Attribute=" .. tostring(AttributeName) .. ", Error=" .. tostring(removeError))
		end
	end
	self.RedDotDelegateOwner = nil
	self.RedDotDelegates = nil
end

--- 红点初始化：进入界面先判定一次（识别已完成的任务），再挂上属性回调保持实时。
--- @return nil
function RenWuLan:InitRedDots()
	self:RefreshRedDots()
	self:RegisterRedDotDelegates()
end

--- 销毁时释放本界面动效句柄，避免控件销毁后 Tween 回调悬挂；同时解绑红点属性回调。
function RenWuLan:Destruct()
	UIMotionKit.Release(self)
	self:UnregisterRedDotDelegates()
end

return RenWuLan
