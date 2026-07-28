---@class HL_C:AActor
---@field SpotLight4 USpotLightComponent
---@field SpotLight3 USpotLightComponent
---@field SpotLight1 USpotLightComponent
---@field SpotLight USpotLightComponent
---@field SpotLight2 USpotLightComponent
---@field SceneCaptureComponent2D USceneCaptureComponent2D
---@field SkeletalMesh USkeletalMeshComponent
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local HL = {}
 
--[[
function HL:ReceiveBeginPlay()
    HL.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function HL:ReceiveTick(DeltaTime)
    HL.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function HL:ReceiveEndPlay()
    HL.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function HL:GetReplicatedProperties()
    return
end
--]]

--[[
function HL:GetAvailableServerRPCs()
    return
end
--]]

return HL