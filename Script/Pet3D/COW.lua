---@class COW_C:AActor
---@field SpotLight4 USpotLightComponent
---@field SpotLight3 USpotLightComponent
---@field SpotLight1 USpotLightComponent
---@field SpotLight USpotLightComponent
---@field SpotLight2 USpotLightComponent
---@field SceneCaptureComponent2D USceneCaptureComponent2D
---@field SkeletalMesh USkeletalMeshComponent
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local COW = {}
 
--[[
function COW:ReceiveBeginPlay()
    COW.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function COW:ReceiveTick(DeltaTime)
    COW.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function COW:ReceiveEndPlay()
    COW.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function COW:GetReplicatedProperties()
    return
end
--]]

--[[
function COW:GetAvailableServerRPCs()
    return
end
--]]

return COW