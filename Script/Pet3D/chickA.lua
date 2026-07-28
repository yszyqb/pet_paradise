---@class chickA_C:AActor
---@field SpotLight4 USpotLightComponent
---@field SpotLight3 USpotLightComponent
---@field SpotLight1 USpotLightComponent
---@field SpotLight USpotLightComponent
---@field SpotLight2 USpotLightComponent
---@field SceneCaptureComponent2D USceneCaptureComponent2D
---@field SkeletalMesh USkeletalMeshComponent
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local chickA = {}
 
--[[
function chickA:ReceiveBeginPlay()
    chickA.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function chickA:ReceiveTick(DeltaTime)
    chickA.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function chickA:ReceiveEndPlay()
    chickA.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function chickA:GetReplicatedProperties()
    return
end
--]]

--[[
function chickA:GetAvailableServerRPCs()
    return
end
--]]

return chickA