---@class DUCKB_C:Pet_C
---@field HitBox_0 UCapsuleComponent
--Edit Below--
---@class DUCKB_C:BP_UGC_GenericMobPawn_Base_C
---@field HitBox UCapsuleComponent
local Pet = require("Script.Blueprint.Prefabs.Monsters.Pet")
local DUCKB = {
    bInitDoOnce = false,
}


setmetatable(DUCKB, { __index = Pet })
function DUCKB:ReceiveBeginPlay()
    DUCKB.SuperClass.ReceiveBeginPlay(self)
end

function DUCKB:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
    return 0
end

function DUCKB:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

return DUCKB
