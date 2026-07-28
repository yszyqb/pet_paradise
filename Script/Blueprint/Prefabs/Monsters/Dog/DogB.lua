---@class DogB_C:Pet_C
---@field HitBox_0 UCapsuleComponent
--Edit Below--
---@class DogB_C:BP_UGC_GenericMobPawn_Base_C
---@field HitBox UCapsuleComponent
local Pet = require("Script.Blueprint.Prefabs.Monsters.Pet")
local DogB = {
    bInitDoOnce = false,
}


setmetatable(DogB, { __index = Pet })
function DogB:ReceiveBeginPlay()
    DogB.SuperClass.ReceiveBeginPlay(self)
end

function DogB:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
    return 0
end

function DogB:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

return DogB
