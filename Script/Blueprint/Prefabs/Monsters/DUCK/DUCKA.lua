---@class DUCKA_C:Pet_C
---@field HitBox_0 UCapsuleComponent
--Edit Below--
---@class DUCKA_C:BP_UGC_GenericMobPawn_Base_C
---@field HitBox UCapsuleComponent
local Pet = require("Script.Blueprint.Prefabs.Monsters.Pet")
local DUCKA = {
    bInitDoOnce = false,
}


setmetatable(DUCKA, { __index = Pet })
function DUCKA:ReceiveBeginPlay()
    DUCKA.SuperClass.ReceiveBeginPlay(self)
end

function DUCKA:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
    return 0
end

function DUCKA:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

return DUCKA
