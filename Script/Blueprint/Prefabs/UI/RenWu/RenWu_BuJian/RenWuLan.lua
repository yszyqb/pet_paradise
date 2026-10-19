---@class RenWuLan_C:UUserWidget
---@field Image_122 UImage
---@field Image_123 UImage
---@field Image_124 UImage
---@field Image_125 UImage
---@field Image_126 UImage
---@field Image_144 UImage
--Edit Below--
local RenWuLan = { bInitDoOnce = false } 
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）


function RenWuLan:Construct()
	self:InitMotion()
	self:LuaInit();
	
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

--- 销毁时释放本界面动效句柄，避免控件销毁后 Tween 回调悬挂。
function RenWuLan:Destruct()
	UIMotionKit.Release(self)
end

return RenWuLan
