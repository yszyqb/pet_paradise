---@class FreeFallRide_C:StaticMeshActor
---@field UGCMotion UUGCMotionComponent
--Edit Below--
local FreeFallRide = {}
 
--[[
function FreeFallRide:ReceiveBeginPlay()
    FreeFallRide.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function FreeFallRide:ReceiveTick(DeltaTime)
    FreeFallRide.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function FreeFallRide:ReceiveEndPlay()
    FreeFallRide.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function FreeFallRide:GetReplicatedProperties()
    return
end
--]]

--[[
function FreeFallRide:GetAvailableServerRPCs()
    return
end
--]]

return FreeFallRide