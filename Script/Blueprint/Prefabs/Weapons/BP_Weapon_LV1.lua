---@class BP_Weapon_LV1_C:BP_UGC_Pistol_P1911_C
--Edit Below--
local BP_Weapon_LV1 = {}
 
--[[
function BP_Weapon_LV1:ReceiveBeginPlay()
    BP_Weapon_LV1.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function BP_Weapon_LV1:ReceiveTick(DeltaTime)
    BP_Weapon_LV1.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function BP_Weapon_LV1:ReceiveEndPlay()
    BP_Weapon_LV1.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function BP_Weapon_LV1:GetReplicatedProperties()
    return
end
--]]

--[[
function BP_Weapon_LV1:GetAvailableServerRPCs()
    return
end
--]]

return BP_Weapon_LV1