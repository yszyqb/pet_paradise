---@class sheepC_C:AActor
---@field SpotLight4 USpotLightComponent
---@field SpotLight3 USpotLightComponent
---@field SpotLight1 USpotLightComponent
---@field SpotLight USpotLightComponent
---@field SpotLight2 USpotLightComponent
---@field SceneCaptureComponent2D USceneCaptureComponent2D
---@field SkeletalMesh USkeletalMeshComponent
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local sheepC = {}
 
--[[
function sheepC:ReceiveBeginPlay()
    sheepC.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function sheepC:ReceiveTick(DeltaTime)
    sheepC.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function sheepC:ReceiveEndPlay()
    sheepC.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function sheepC:GetReplicatedProperties()
    return
end
--]]

--[[
function sheepC:GetAvailableServerRPCs()
    return
end
--]]

return sheepC