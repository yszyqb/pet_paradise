---@class ditu_C:UUserWidget
---@field Button_93 UButton
---@field Button_162 UButton
---@field Button_260 UButton
---@field Button_353 UButton
---@field Button_413 UButton
---@field Image_0 UImage
---@field Image_264 UImage
--Edit Below--
local WidgetLayoutHelper = require("Script.Common.Utils.WidgetLayoutHelper") -- 主界面布局统一切换器（幂等 + 失败重试 + 延迟兜底）
local ditu = { bInitDoOnce = false } 
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）
function ditu:Construct()
	self:InitMotion()
	self:LuaInit();
	local ShopLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C')
	WidgetLayoutHelper.SetLayout(ShopLayoutPath)
	PlayerControllers = UGCGameSystem.GetLocalPlayerController()
end
-- function ditu:Tick(MyGeometry, InDeltaTime)
-- end
-- function ditu:Destruct()
-- end
-- [Editor Generated Lua] function define Begin:
function ditu:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	self.Button_93.OnClicked:Add(self.Button_93_OnClicked, self);
	self.Button_162.OnClicked:Add(self.Button_162_OnClicked, self);
	self.Button_260.OnClicked:Add(self.Button_260_OnClicked, self);
	self.Button_353.OnClicked:Add(self.Button_353_OnClicked, self);
	self.Button_413.OnClicked:Add(self.Button_413_OnClicked, self);
	-- [Editor Generated Lua] BindingEvent End;
end
function ditu:Button_93_OnClicked()
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	WidgetLayoutHelper.SetLayout(DefaultLayoutPath)
    UGCWidgetManagerSystem.HideWidget(self)
    UGCWidgetManagerSystem.DestroyWidget(self)
	return nil;
end
function ditu:Button_162_OnClicked()
	UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "Map", 1);
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	WidgetLayoutHelper.SetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self) 
    UGCWidgetManagerSystem.DestroyWidget(self) 
	return nil;
end
function ditu:Button_260_OnClicked()
	UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "Map", 2);
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	WidgetLayoutHelper.SetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self) 
    UGCWidgetManagerSystem.DestroyWidget(self) 
	return nil;
end
function ditu:Button_353_OnClicked()
	UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "Map", 3);
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	WidgetLayoutHelper.SetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self) 
    UGCWidgetManagerSystem.DestroyWidget(self) 
	return nil;
end
function ditu:Button_413_OnClicked()
	UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "Map", 4);
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	WidgetLayoutHelper.SetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self) 
    UGCWidgetManagerSystem.DestroyWidget(self) 
	return nil;
end
-- [Editor Generated Lua] function define End;
--- 动效初始化：面板入场缓动 + 交互反馈绑定。
--- 仅做展示层反馈：BindButton 内部用事件追加（Add）而非覆盖，不影响既有点击逻辑；
--- 面板入场只改渲染属性（缩放/透明度），不触碰任何业务数据。
function ditu:InitMotion()
	UIMotionKit.PlayPanelOpen(self, self)
	if self.Button_93 then
		UIMotionKit.BindButton(self, self.Button_93, { ExtraKey = "button_93" })
	end
	if self.Button_162 then
		UIMotionKit.BindButton(self, self.Button_162, { ExtraKey = "button_162" })
	end
	if self.Button_260 then
		UIMotionKit.BindButton(self, self.Button_260, { ExtraKey = "button_260" })
	end
	if self.Button_353 then
		UIMotionKit.BindButton(self, self.Button_353, { ExtraKey = "button_353" })
	end
	if self.Button_413 then
		UIMotionKit.BindButton(self, self.Button_413, { ExtraKey = "button_413" })
	end
	-- 地图节点解锁反馈（节点控件存在时才播）
	if self.Image_264 then
		UIMotionKit.PlayNodeUnlock(self, self.Image_264)
	end
end

--- 销毁时释放本界面动效句柄，避免控件销毁后 Tween 回调悬挂。
function ditu:Destruct()
	UIMotionKit.Release(self)
end

return ditu