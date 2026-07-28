---@class AlpaceA_C:AActor
---@field SpotLight4 USpotLightComponent
---@field SpotLight3 USpotLightComponent
---@field SpotLight1 USpotLightComponent
---@field SpotLight USpotLightComponent
---@field SpotLight2 USpotLightComponent
---@field SceneCaptureComponent2D USceneCaptureComponent2D
---@field SkeletalMesh USkeletalMeshComponent
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local AlpaceA = {}
 
--[[
function AlpaceA:ReceiveBeginPlay()
    AlpaceA.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function AlpaceA:ReceiveTick(DeltaTime)
    AlpaceA.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function AlpaceA:ReceiveEndPlay()
    AlpaceA.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function AlpaceA:GetReplicatedProperties()
    return
end
--]]

--[[
function AlpaceA:GetAvailableServerRPCs()
    return
end
--]]

return AlpaceA