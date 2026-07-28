---@class CS_C:AActor
---@field SpotLight4 USpotLightComponent
---@field SpotLight3 USpotLightComponent
---@field SpotLight1 USpotLightComponent
---@field SpotLight USpotLightComponent
---@field SpotLight2 USpotLightComponent
---@field SceneCaptureComponent2D USceneCaptureComponent2D
---@field SkeletalMesh USkeletalMeshComponent
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local CS = {}
 
--[[
function CS:ReceiveBeginPlay()
    CS.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function CS:ReceiveTick(DeltaTime)
    CS.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function CS:ReceiveEndPlay()
    CS.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function CS:GetReplicatedProperties()
    return
end
--]]

--[[
function CS:GetAvailableServerRPCs()
    return
end
--]]

return CS