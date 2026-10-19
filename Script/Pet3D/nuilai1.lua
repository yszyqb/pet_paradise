---@class nuilai1_C:AActor
---@field SpotLight4 USpotLightComponent
---@field SpotLight3 USpotLightComponent
---@field SpotLight1 USpotLightComponent
---@field SpotLight USpotLightComponent
---@field SpotLight2 USpotLightComponent
---@field SceneCaptureComponent2D USceneCaptureComponent2D
---@field SkeletalMesh USkeletalMeshComponent
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local nuilai1 = {}
 
--[[
function nuilai1:ReceiveBeginPlay()
    nuilai1.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function nuilai1:ReceiveTick(DeltaTime)
    nuilai1.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function nuilai1:ReceiveEndPlay()
    nuilai1.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function nuilai1:GetReplicatedProperties()
    return
end
--]]

--[[
function nuilai1:GetAvailableServerRPCs()
    return
end
--]]

return nuilai1