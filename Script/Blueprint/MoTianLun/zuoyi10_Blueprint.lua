---@class zuoyi10_Blueprint_C:StaticMeshActor
---@field UGCMotion UUGCMotionComponent
--Edit Below--
local zuoyi10_Blueprint = {}
 
--[[
function zuoyi10_Blueprint:ReceiveBeginPlay()
    zuoyi10_Blueprint.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function zuoyi10_Blueprint:ReceiveTick(DeltaTime)
    zuoyi10_Blueprint.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function zuoyi10_Blueprint:ReceiveEndPlay()
    zuoyi10_Blueprint.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function zuoyi10_Blueprint:GetReplicatedProperties()
    return
end
--]]

--[[
function zuoyi10_Blueprint:GetAvailableServerRPCs()
    return
end
--]]

return zuoyi10_Blueprint