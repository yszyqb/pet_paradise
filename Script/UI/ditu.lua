---@class ditu_C:UUserWidget
---@field Button_93 UButton
---@field Button_162 UButton
---@field Button_260 UButton
---@field Button_353 UButton
---@field Button_413 UButton
---@field Image_0 UImage
---@field Img_Carousel UImage
---@field Img_DropTower UImage
---@field Img_Ferris UImage
---@field Img_Island UImage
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
	self:BindPlayAreaDecor()
end

--- 游玩区（Button_413）悬停 / 按下时，让摩天轮与木马的装饰图整体等比放大，松开复原。
--- 比例取自 UIMotionKit 的量值表，与其余区域按钮的悬停放大保持同一档；
--- 只改渲染缩放，不动布局坐标、不碰传送逻辑（点击仍走 Button_413_OnClicked）。
function ditu:BindPlayAreaDecor()
	local Button = self.Button_413
	if not Button then
		return
	end

	local Decorations = {}
	if self.Img_Ferris then
		Decorations[#Decorations + 1] = self.Img_Ferris
	end
	if self.Img_Carousel then
		Decorations[#Decorations + 1] = self.Img_Carousel
	end
	if #Decorations == 0 then
		return
	end

	local Snapshot = UIMotionKit.GetSnapshot()
	local HoverScale = (Snapshot and Snapshot.Metrics and Snapshot.Metrics.HoverScale) or 1.06

	local function ApplyScale(Scale, TokenName)
		for Index, Widget in ipairs(Decorations) do
			UIMotionKit.PlayScale(self, Widget, Scale, TokenName, "playarea_decor_" .. Index)
		end
	end

	local Hovered = false
	if Button.OnHovered and Button.OnHovered.Add then
		Button.OnHovered:Add(function()
			Hovered = true
			ApplyScale(HoverScale, "Fast")
		end, self)
	end
	if Button.OnUnhovered and Button.OnUnhovered.Add then
		Button.OnUnhovered:Add(function()
			Hovered = false
			ApplyScale(1.0, "Fast")
		end, self)
	end
	if Button.OnPressed and Button.OnPressed.Add then
		Button.OnPressed:Add(function()
			ApplyScale(HoverScale, "Instant")
		end, self)
	end
	if Button.OnReleased and Button.OnReleased.Add then
		Button.OnReleased:Add(function()
			ApplyScale(Hovered and HoverScale or 1.0, "Fast")
		end, self)
	end
end

--- 销毁时释放本界面动效句柄，避免控件销毁后 Tween 回调悬挂。
function ditu:Destruct()
	UIMotionKit.Release(self)
end

return ditu