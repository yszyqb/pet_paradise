---@class chicken_C:AActor
---@field SpotLight4 USpotLightComponent
---@field SpotLight3 USpotLightComponent
---@field SpotLight1 USpotLightComponent
---@field SpotLight USpotLightComponent
---@field SpotLight2 USpotLightComponent
---@field SceneCaptureComponent2D USceneCaptureComponent2D
---@field SkeletalMesh USkeletalMeshComponent
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local chicke = {}
 
--[[
function chicke:ReceiveBeginPlay()
    chicke.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function chicke:ReceiveTick(DeltaTime)
    chicke.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function chicke:ReceiveEndPlay()
    chicke.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function chicke:GetReplicatedProperties()
    return
end
--]]

--[[
function chicke:GetAvailableServerRPCs()
    return
end
--]]

return chicke