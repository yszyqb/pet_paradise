---@class rabbitA_C:AActor
---@field SpotLight4 USpotLightComponent
---@field SpotLight3 USpotLightComponent
---@field SpotLight1 USpotLightComponent
---@field SpotLight USpotLightComponent
---@field SpotLight2 USpotLightComponent
---@field SceneCaptureComponent2D USceneCaptureComponent2D
---@field SkeletalMesh USkeletalMeshComponent
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local rabbitA = {}
 
--[[
function rabbitA:ReceiveBeginPlay()
    rabbitA.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function rabbitA:ReceiveTick(DeltaTime)
    rabbitA.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function rabbitA:ReceiveEndPlay()
    rabbitA.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function rabbitA:GetReplicatedProperties()
    return
end
--]]

--[[
function rabbitA:GetAvailableServerRPCs()
    return
end
--]]

return rabbitA