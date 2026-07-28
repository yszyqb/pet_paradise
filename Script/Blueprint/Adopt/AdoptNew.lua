---@class AdoptNew_C:StaticMeshActor
---@field Box UBoxComponent
---@field StaticMesh UStaticMeshComponent
--Edit Below--
local AdoptNew = {}
local PlayerState = nil
local AdoptUI = nil;
local UITrue = true;
local UIPath = "Asset/UI/CreateUI/AdoptBtn.AdoptBtn_c"

function AdoptNew:ReceiveBeginPlay()
    AdoptNew.SuperClass.ReceiveBeginPlay(self)
    if self:HasAuthority() == true then
	else
		PlayerState = UGCGameSystem.GetLocalPlayerState()
		--[[ output log disabled ]]
	end
end

--[[
function AdoptNew:ReceiveTick(DeltaTime)
    AdoptNew.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function AdoptNew:ReceiveEndPlay()
    AdoptNew.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function AdoptNew:GetReplicatedProperties()
    return
end
--]]

--[[
function AdoptNew:GetAvailableServerRPCs()
    return
end
--]]

-- [Editor Generated Lua] function define Begin:
function AdoptNew:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	self.Box.OnComponentBeginOverlap:Add(self.Box_OnComponentBeginOverlap, self);
	self.Box.OnComponentEndOverlap:Add(self.Box_OnComponentEndOverlap, self);
	-- [Editor Generated Lua] BindingEvent End;
end

function AdoptNew:Box_OnComponentBeginOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex, bFromSweep, SweepResult)
	return nil;
end

function AdoptNew:Box_OnComponentEndOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex)
	return nil;
end

-- [Editor Generated Lua] function define End;

return AdoptNew