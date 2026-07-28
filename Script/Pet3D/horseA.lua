---@class horseA_C:AActor
---@field SpotLight4 USpotLightComponent
---@field SpotLight3 USpotLightComponent
---@field SpotLight1 USpotLightComponent
---@field SpotLight USpotLightComponent
---@field SpotLight2 USpotLightComponent
---@field SceneCaptureComponent2D USceneCaptureComponent2D
---@field SkeletalMesh USkeletalMeshComponent
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local horseA = {}
 
--[[
function horseA:ReceiveBeginPlay()
    horseA.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function horseA:ReceiveTick(DeltaTime)
    horseA.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function horseA:ReceiveEndPlay()
    horseA.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function horseA:GetReplicatedProperties()
    return
end
--]]

--[[
function horseA:GetAvailableServerRPCs()
    return
end
--]]

return horseA