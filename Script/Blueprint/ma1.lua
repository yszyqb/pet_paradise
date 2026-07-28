---@class ma1_C:StaticMeshActor
---@field UGCMotion UUGCMotionComponent
--Edit Below--
local ma1 = {}
 
--[[
function ma1:ReceiveBeginPlay()
    ma1.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function ma1:ReceiveTick(DeltaTime)
    ma1.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function ma1:ReceiveEndPlay()
    ma1.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function ma1:GetReplicatedProperties()
    return
end
--]]

--[[
function ma1:GetAvailableServerRPCs()
    return
end
--]]

return ma1