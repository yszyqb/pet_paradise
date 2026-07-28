---@class CatB_C:AActor
---@field SpotLight4 USpotLightComponent
---@field SpotLight3 USpotLightComponent
---@field SpotLight1 USpotLightComponent
---@field SpotLight USpotLightComponent
---@field SpotLight2 USpotLightComponent
---@field SceneCaptureComponent2D USceneCaptureComponent2D
---@field SkeletalMesh USkeletalMeshComponent
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local CatB = {}
 
--[[
function CatB:ReceiveBeginPlay()
    CatB.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function CatB:ReceiveTick(DeltaTime)
    CatB.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function CatB:ReceiveEndPlay()
    CatB.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function CatB:GetReplicatedProperties()
    return
end
--]]

--[[
function CatB:GetAvailableServerRPCs()
    return
end
--]]

return CatB