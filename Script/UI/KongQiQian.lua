---@class KongQiQian_C:AActor
---@field Box UBoxComponent
---@field DefaultSceneRoot1 USceneComponent
--Edit Below--
local KongQiQian = {}
 
--[[
function KongQiQian:ReceiveBeginPlay()
    KongQiQian.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function KongQiQian:ReceiveTick(DeltaTime)
    KongQiQian.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function KongQiQian:ReceiveEndPlay()
    KongQiQian.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function KongQiQian:GetReplicatedProperties()
    return
end
--]]

--[[
function KongQiQian:GetAvailableServerRPCs()
    return
end
--]]

return KongQiQian