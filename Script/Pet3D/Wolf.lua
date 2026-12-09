---@class Wolf_C:AActor
---@field SpotLight4 USpotLightComponent
---@field SpotLight3 USpotLightComponent
---@field SpotLight2 USpotLightComponent
---@field SpotLight1 USpotLightComponent
---@field SpotLight USpotLightComponent
---@field SceneCaptureComponent2D USceneCaptureComponent2D
---@field SkeletalMesh USkeletalMeshComponent
---@field DefaultSceneRoot USceneComponent
--Edit Below--
---@type Wolf_C
local Wolf = {}
 
--[[
function Wolf:ReceiveBeginPlay()
    Wolf.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function Wolf:ReceiveTick(DeltaTime)
    Wolf.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function Wolf:ReceiveEndPlay()
    Wolf.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function Wolf:GetReplicatedProperties()
    return
end
--]]

--[[
function Wolf:GetAvailableServerRPCs()
    return
end
--]]

return Wolf