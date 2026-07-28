---@class Cylinder_Blueprint_C:StaticMeshActor
--Edit Below--
local Cylinder_Blueprint = {}

function Cylinder_Blueprint:ReceiveBeginPlay()
    -- 开启复制，使服务端对 Cylinder 的附着操作同步到客户端
    self:SetReplicates(true)
    self:SetReplicateMovement(true)
    ugcprint("Cylinder_Blueprint: ReceiveBeginPlay 完成")
end

--[[
function Cylinder_Blueprint:ReceiveTick(DeltaTime)
end
--]]

--[[
function Cylinder_Blueprint:ReceiveEndPlay()
end
--]]

--[[
function Cylinder_Blueprint:GetReplicatedProperties()
    return
end
--]]

--[[
function Cylinder_Blueprint:GetAvailableServerRPCs()
    return
end
--]]

return Cylinder_Blueprint
