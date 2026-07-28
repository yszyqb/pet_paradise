---@class QL_C:AActor
---@field SpotLight4 USpotLightComponent
---@field SpotLight3 USpotLightComponent
---@field SpotLight1 USpotLightComponent
---@field SpotLight USpotLightComponent
---@field SpotLight2 USpotLightComponent
---@field SceneCaptureComponent2D USceneCaptureComponent2D
---@field SkeletalMesh USkeletalMeshComponent
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local QL = {}
 
--[[
function QL:ReceiveBeginPlay()
    QL.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function QL:ReceiveTick(DeltaTime)
    QL.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function QL:ReceiveEndPlay()
    QL.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function QL:GetReplicatedProperties()
    return
end
--]]

--[[
function QL:GetAvailableServerRPCs()
    return
end
--]]

return QL