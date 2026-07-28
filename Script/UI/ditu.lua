---@class ditu_C:UUserWidget
---@field Button_93 UButton
---@field Button_162 UButton
---@field Button_260 UButton
---@field Button_353 UButton
---@field Button_413 UButton
---@field Image_0 UImage
---@field Image_264 UImage
--Edit Below--
local ditu = { bInitDoOnce = false } 
function ditu:Construct()
	self:LuaInit();
	local ShopLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C')
	UGCWidgetManagerSystem.SetWidgetLayout(ShopLayoutPath)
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
	UGCWidgetManagerSystem.SetWidgetLayout(DefaultLayoutPath)
    UGCWidgetManagerSystem.HideWidget(self)
    UGCWidgetManagerSystem.DestroyWidget(self)
	return nil;
end
function ditu:Button_162_OnClicked()
	UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "Map", 1);
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	UGCWidgetManagerSystem.SetWidgetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self) 
    UGCWidgetManagerSystem.DestroyWidget(self) 
	return nil;
end
function ditu:Button_260_OnClicked()
	UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "Map", 2);
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	UGCWidgetManagerSystem.SetWidgetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self) 
    UGCWidgetManagerSystem.DestroyWidget(self) 
	return nil;
end
function ditu:Button_353_OnClicked()
	UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "Map", 3);
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	UGCWidgetManagerSystem.SetWidgetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self) 
    UGCWidgetManagerSystem.DestroyWidget(self) 
	return nil;
end
function ditu:Button_413_OnClicked()
	UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "Map", 4);
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	UGCWidgetManagerSystem.SetWidgetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self) 
    UGCWidgetManagerSystem.DestroyWidget(self) 
	return nil;
end
-- [Editor Generated Lua] function define End;
return ditu