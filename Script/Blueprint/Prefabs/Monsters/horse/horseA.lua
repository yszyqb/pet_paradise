---@class horseA_C:Pet_C
---@field HitBox_0 UCapsuleComponent
--Edit Below--
---@class horseA_C:BP_UGC_GenericMobPawn_Base_C
---@field HitBox UCapsuleComponent
local Pet = require("Script.Blueprint.Prefabs.Monsters.Pet")
local horseA = {
    bInitDoOnce = false,
}


setmetatable(horseA, { __index = Pet })
function horseA:ReceiveBeginPlay()
    horseA.SuperClass.ReceiveBeginPlay(self)
end

function horseA:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
    return 0
end

function horseA:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

return horseA
