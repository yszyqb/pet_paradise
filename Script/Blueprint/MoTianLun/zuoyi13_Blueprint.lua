---@class zuoyi13_Blueprint_C:StaticMeshActor
---@field UGCMotion UUGCMotionComponent
--Edit Below--
local zuoyi13_Blueprint = {}
 
--[[
function zuoyi13_Blueprint:ReceiveBeginPlay()
    zuoyi13_Blueprint.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function zuoyi13_Blueprint:ReceiveTick(DeltaTime)
    zuoyi13_Blueprint.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function zuoyi13_Blueprint:ReceiveEndPlay()
    zuoyi13_Blueprint.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function zuoyi13_Blueprint:GetReplicatedProperties()
    return
end
--]]

--[[
function zuoyi13_Blueprint:GetAvailableServerRPCs()
    return
end
--]]

return zuoyi13_Blueprint