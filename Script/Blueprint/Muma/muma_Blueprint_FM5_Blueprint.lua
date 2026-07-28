---@class muma_Blueprint_FM5_Blueprint_C:StaticMeshActor
--Edit Below--
local muma_Blueprint_FM5_Blueprint = {}
 
--[[
function muma_Blueprint_FM5_Blueprint:ReceiveBeginPlay()
    muma_Blueprint_FM5_Blueprint.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function muma_Blueprint_FM5_Blueprint:ReceiveTick(DeltaTime)
    muma_Blueprint_FM5_Blueprint.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function muma_Blueprint_FM5_Blueprint:ReceiveEndPlay()
    muma_Blueprint_FM5_Blueprint.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function muma_Blueprint_FM5_Blueprint:GetReplicatedProperties()
    return
end
--]]

--[[
function muma_Blueprint_FM5_Blueprint:GetAvailableServerRPCs()
    return
end
--]]

return muma_Blueprint_FM5_Blueprint