---@class zuoyi12_Blueprint_C:StaticMeshActor
---@field UGCMotion UUGCMotionComponent
--Edit Below--
local zuoyi12_Blueprint = {}
 
--[[
function zuoyi12_Blueprint:ReceiveBeginPlay()
    zuoyi12_Blueprint.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function zuoyi12_Blueprint:ReceiveTick(DeltaTime)
    zuoyi12_Blueprint.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function zuoyi12_Blueprint:ReceiveEndPlay()
    zuoyi12_Blueprint.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function zuoyi12_Blueprint:GetReplicatedProperties()
    return
end
--]]

--[[
function zuoyi12_Blueprint:GetAvailableServerRPCs()
    return
end
--]]

return zuoyi12_Blueprint