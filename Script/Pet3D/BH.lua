---@class BH_C:AActor
---@field SpotLight4 USpotLightComponent
---@field SpotLight3 USpotLightComponent
---@field SpotLight1 USpotLightComponent
---@field SpotLight USpotLightComponent
---@field SpotLight2 USpotLightComponent
---@field SceneCaptureComponent2D USceneCaptureComponent2D
---@field SkeletalMesh USkeletalMeshComponent
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local BH = {}
 
--[[
function BH:ReceiveBeginPlay()
    BH.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function BH:ReceiveTick(DeltaTime)
    BH.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function BH:ReceiveEndPlay()
    BH.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function BH:GetReplicatedProperties()
    return
end
--]]

--[[
function BH:GetAvailableServerRPCs()
    return
end
--]]

return BH