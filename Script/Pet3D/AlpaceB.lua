---@class AlpaceB_C:AActor
---@field SpotLight4 USpotLightComponent
---@field SpotLight3 USpotLightComponent
---@field SpotLight1 USpotLightComponent
---@field SpotLight USpotLightComponent
---@field SpotLight2 USpotLightComponent
---@field SceneCaptureComponent2D USceneCaptureComponent2D
---@field SkeletalMesh USkeletalMeshComponent
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local AlpaceB = {}
 
--[[
function AlpaceB:ReceiveBeginPlay()
    AlpaceB.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function AlpaceB:ReceiveTick(DeltaTime)
    AlpaceB.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function AlpaceB:ReceiveEndPlay()
    AlpaceB.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function AlpaceB:GetReplicatedProperties()
    return
end
--]]

--[[
function AlpaceB:GetAvailableServerRPCs()
    return
end
--]]

return AlpaceB