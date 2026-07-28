---@class HelloWorld_C:AActor
---@field Widget UWidgetComponent
---@field Box UBoxComponent
---@field Cube UStaticMeshComponent
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local HelloWorld = {}
 
--[[
function HelloWorld:ReceiveBeginPlay()
    HelloWorld.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function HelloWorld:ReceiveTick(DeltaTime)
    HelloWorld.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function HelloWorld:ReceiveEndPlay()
    HelloWorld.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function HelloWorld:GetReplicatedProperties()
    return
end
--]]

--[[
function HelloWorld:GetAvailableServerRPCs()
    return
end
--]]

return HelloWorld