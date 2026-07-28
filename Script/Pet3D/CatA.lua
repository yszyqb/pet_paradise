---@class CatA_C:AActor
---@field SpotLight4 USpotLightComponent
---@field SpotLight3 USpotLightComponent
---@field SpotLight1 USpotLightComponent
---@field SpotLight USpotLightComponent
---@field SpotLight2 USpotLightComponent
---@field SceneCaptureComponent2D USceneCaptureComponent2D
---@field SkeletalMesh USkeletalMeshComponent
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local CatA = {}
 
--[[
function CatA:ReceiveBeginPlay()
    CatA.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function CatA:ReceiveTick(DeltaTime)
    CatA.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function CatA:ReceiveEndPlay()
    CatA.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function CatA:GetReplicatedProperties()
    return
end
--]]

--[[
function CatA:GetAvailableServerRPCs()
    return
end
--]]

return CatA