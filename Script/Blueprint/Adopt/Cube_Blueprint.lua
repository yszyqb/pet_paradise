---@class Cube_Blueprint_C:StaticMeshActor
---@field SkeletalMesh USkeletalMeshComponent
---@field Widget UWidgetComponent
---@field Box UBoxComponent
---@field Sphere UStaticMeshComponent
---@field NewVar_0 bool
--Edit Below--
local Cube_Blueprint = {}
local PlayerState = nil
local PetStateUI = nil;
local UITrue = true;
local UIPath = "Asset/UI/CreateUI/AdoptBtn.AdoptBtn_c"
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
	if self:HasAuthority() == true then
	else
		--[[ output log disabled ]]
		if UITrue then
			UITrue = false
			-- AdoptUI = PlayerState:UICreate(UIPath,"AdoptBtn")
			-- PlayerState:SetAdoptLocation({X = 21400.0, Y = 28470.0, Z = 120.0})
			local PlayerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(OtherActor);
			local PetStateUIClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/linyanann.linyanann_C'));
			if not PetStateUIClass then
				ugcprint("[OpenWarehouse] 错误: 无法加载text1类")
				return nil;
			end
			PetStateUI = UserWidget.NewWidgetObjectBP(PlayerController, PetStateUIClass);
			if not PetStateUI then
				ugcprint("[OpenWarehouse] 错误: 无法创建text1实例")
				return nil;
			end
			PetStateUI:AddToViewport(1000);
		else
			UGCWidgetManagerSystem.ShowWidget(PetStateUI)
		end
	end
end

function Cube_Blueprint:Box_OnComponentEndOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex)
	if self:HasAuthority() == true then
	else
		--[[ output log disabled ]]
		UGCWidgetManagerSystem.HideWidget(PetStateUI)
	end
end

-- [Editor Generated Lua] function define End;

return Cube_Blueprint
