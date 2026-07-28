---@class TestButton5_C:UUserWidget
---@field TestSpwanBtn UButton
---@field PetName FString
--Edit Below--
local TestButton5 = { bInitDoOnce = false } 


function TestButton5:Construct()
	self:LuaInit();
	
end


-- function TestButton5:Tick(MyGeometry, InDeltaTime)

-- end

-- function TestButton5:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function TestButton5:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	self.TestSpwanBtn.OnClicked:Add(self.TestSpwanBtn_OnClicked, self);
	-- [Editor Generated Lua] BindingEvent End;
end

function TestButton5:TestSpwanBtn_OnClicked()
	local PlayerController = UGCGameSystem.GetLocalPlayerController()
	--[[ output log disabled ]]
        -- PlayerState:SpawnPet("Asset/Blueprint/Prefabs/Monsters/Pet.Pet_C",{X = 0, Y = 0, Z = 0},
        --     {X = 1.0, Y = 1.0, Z = 1.0},self.PetName)
    UnrealNetwork.CallUnrealRPC(PlayerController,PlayerController, "KHDRPC_Call", "SpawnPetRPC", "Asset/Blueprint/Prefabs/Monsters/Goat/GoatA.GoatA_C",{X = 0, Y = 0, Z = 0},
        {X = 1.0, Y = 1.0, Z = 1.0},self.PetName,"Image/Pet/PiggyProfile")
    ugcprint("生成成功")	
	UGCWidgetManagerSystem:HideWidget(self)
    UGCWidgetManagerSystem:DestroyWidget(self)
	return nil;
end

-- [Editor Generated Lua] function define End;

return TestButton5
