---@class Shark_C:AActor
---@field SpotLight4 USpotLightComponent
---@field SpotLight3 USpotLightComponent
---@field SpotLight2 USpotLightComponent
---@field SpotLight1 USpotLightComponent
---@field SpotLight USpotLightComponent
---@field SceneCaptureComponent2D USceneCaptureComponent2D
---@field SkeletalMesh USkeletalMeshComponent
---@field DefaultSceneRoot USceneComponent
--Edit Below--
---@type Shark_C
local Shark = {}
 
--[[
function Shark:ReceiveBeginPlay()
    Shark.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function Shark:ReceiveTick(DeltaTime)
    Shark.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function Shark:ReceiveEndPlay()
    Shark.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function Shark:GetReplicatedProperties()
    return
end
--]]

--[[
function Shark:GetAvailableServerRPCs()
    return
end
--]]

return Shark