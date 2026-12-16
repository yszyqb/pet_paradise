---@class linyanann_C:UUserWidget
---@field Button_212 UButton
---@field Image_301 UImage
--Edit Below--
local linyanann = { bInitDoOnce = false } 


function linyanann:Construct()
	pcall(require("Script.Common.UI.UIMotionKit").BindHudButton, self, self.Button_212, self)
	self:LuaInit();
	
end


-- function linyanann:Tick(MyGeometry, InDeltaTime)

-- end

-- function linyanann:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function linyanann:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	self.Button_212.OnClicked:Add(self.Button_212_OnClicked, self);
	-- [Editor Generated Lua] BindingEvent End;
end

function linyanann:Button_212_OnClicked()
	local PetName = "咩棕棕"
	PlayerController = UGCGameSystem.GetLocalPlayerController()
	UnrealNetwork.CallUnrealRPC(PlayerController,PlayerController, "KHDRPC_Call", "SpawnPetRPC", "Asset/Blueprint/Prefabs/Monsters/Goat/GoatA.GoatA_C",{X = 0, Y = 0, Z = 0},{X = 1.0, Y = 1.0, Z = 1.0},"绵绵","Image/Pet/MilkFluff")
	UGCWidgetManagerSystem.HideWidget(self)
    UGCWidgetManagerSystem.DestroyWidget(self)
	return nil;
end

-- [Editor Generated Lua] function define End;

return linyanann