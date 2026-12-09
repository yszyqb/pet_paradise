---@class Xuanwu_C:AActor
---@field SpotLight4 USpotLightComponent
---@field SpotLight3 USpotLightComponent
---@field SpotLight2 USpotLightComponent
---@field SpotLight1 USpotLightComponent
---@field SpotLight USpotLightComponent
---@field SceneCaptureComponent2D USceneCaptureComponent2D
---@field SkeletalMesh USkeletalMeshComponent
---@field DefaultSceneRoot USceneComponent
--Edit Below--
---@type Xuanwu_C
local Xuanwu = {}
 
--[[
function Xuanwu:ReceiveBeginPlay()
    Xuanwu.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function Xuanwu:ReceiveTick(DeltaTime)
    Xuanwu.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function Xuanwu:ReceiveEndPlay()
    Xuanwu.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function Xuanwu:GetReplicatedProperties()
    return
end
--]]

--[[
function Xuanwu:GetAvailableServerRPCs()
    return
end
--]]

return Xuanwu