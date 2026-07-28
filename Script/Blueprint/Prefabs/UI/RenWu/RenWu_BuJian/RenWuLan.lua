---@class RenWuLan_C:UUserWidget
---@field Image_122 UImage
---@field Image_123 UImage
---@field Image_124 UImage
---@field Image_125 UImage
---@field Image_126 UImage
---@field Image_144 UImage
--Edit Below--
local RenWuLan = { bInitDoOnce = false } 


function RenWuLan:Construct()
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

return RenWuLan
