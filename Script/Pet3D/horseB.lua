---@class horseB_C:AActor
---@field SpotLight4 USpotLightComponent
---@field SpotLight3 USpotLightComponent
---@field SpotLight1 USpotLightComponent
---@field SpotLight USpotLightComponent
---@field SpotLight2 USpotLightComponent
---@field SceneCaptureComponent2D USceneCaptureComponent2D
---@field SkeletalMesh USkeletalMeshComponent
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local horseB = {}
 
--[[
function horseB:ReceiveBeginPlay()
    horseB.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function horseB:ReceiveTick(DeltaTime)
    horseB.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function horseB:ReceiveEndPlay()
    horseB.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function horseB:GetReplicatedProperties()
    return
end
--]]

--[[
function horseB:GetAvailableServerRPCs()
    return
end
--]]

return horseB