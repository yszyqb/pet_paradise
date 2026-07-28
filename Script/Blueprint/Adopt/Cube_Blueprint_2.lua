---@class Cube_Blueprint_C:StaticMeshActor
---@field Box UBoxComponent
---@field Sphere UStaticMeshComponent
---@field NewVar_0 bool
--Edit Below--
local Cube_Blueprint = {}
local PlayerState = nil
local AdoptUI = nil;
local UITrue = true;
local UIPath = "Asset/UI/CreateUI/TestButton.TestButton_c"
function Cube_Blueprint:ReceiveBeginPlay()
	self.Box.OnComponentBeginOverlap:Add(self.Box_OnComponentBeginOverlap, self);
	self.Box.OnComponentEndOverlap:Add(self.Box_OnComponentEndOverlap, self);
	if self:HasAuthority() == true then
	else
		PlayerState = UGCGameSystem.GetLocalPlayerState()
		--[[ output log disabled ]]
	end
	
end

function Cube_Blueprint:Box_OnComponentBeginOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex,
													bFromSweep, SweepResult)

	local Adopt = UGCAttributeSystem.GetGameAttributeValue(self, "Adopt")
	if Adopt ==0 then
		--[[ output log disabled ]]
		
	if self:HasAuthority() == true then
	else
		--[[ output log disabled ]]
		if UITrue then
			UITrue = false
			-- AdoptUI = PlayerState:UICreate(UIPath,"AdoptBtn")
			-- PlayerState:SetAdoptLocation({X = 21400.0, Y = 28470.0, Z = 120.0})
			PlayerState:UICreate(UIPath,"AdoptBtn")
			PlayerState:SetAdoptLocation(UGCActorComponentUtility.GetActorTransform(self).Translation)
		else
			UGCWidgetManagerSystem.ShowWidget(AdoptUI)
		end
	end
	else
			--[[ output log disabled ]]
	end
end

function Cube_Blueprint:Box_OnComponentEndOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex)
	if self:HasAuthority() == true then
	else
		--[[ output log disabled ]]
		UGCWidgetManagerSystem.HideWidget(UI)
	end
end

-- [Editor Generated Lua] function define End;

return Cube_Blueprint
