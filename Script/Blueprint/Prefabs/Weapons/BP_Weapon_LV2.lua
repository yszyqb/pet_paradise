---@class BP_Weapon_LV2_C:BP_UGC_MachineGun_Uzi_C
--Edit Below--
local BP_Weapon_LV2 = {}
 
--[[
function BP_Weapon_LV2:ReceiveBeginPlay()
    BP_Weapon_LV2.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function BP_Weapon_LV2:ReceiveTick(DeltaTime)
    BP_Weapon_LV2.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function BP_Weapon_LV2:ReceiveEndPlay()
    BP_Weapon_LV2.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function BP_Weapon_LV2:GetReplicatedProperties()
    return
end
--]]

--[[
function BP_Weapon_LV2:GetAvailableServerRPCs()
    return
end
--]]

return BP_Weapon_LV2