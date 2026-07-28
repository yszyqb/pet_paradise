---@class sheepA_C:AActor
---@field SpotLight4 USpotLightComponent
---@field SpotLight3 USpotLightComponent
---@field SpotLight1 USpotLightComponent
---@field SpotLight USpotLightComponent
---@field SpotLight2 USpotLightComponent
---@field SceneCaptureComponent2D USceneCaptureComponent2D
---@field SkeletalMesh USkeletalMeshComponent
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local sheepA = {}
 
--[[
function sheepA:ReceiveBeginPlay()
    sheepA.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function sheepA:ReceiveTick(DeltaTime)
    sheepA.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function sheepA:ReceiveEndPlay()
    sheepA.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function sheepA:GetReplicatedProperties()
    return
end
--]]

--[[
function sheepA:GetAvailableServerRPCs()
    return
end
--]]

return sheepA