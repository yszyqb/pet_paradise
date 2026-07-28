---@class DogA_C:Pet_C
---@field HitBox_0 UCapsuleComponent
--Edit Below--
---@class DogA_C:BP_UGC_GenericMobPawn_Base_C
---@field HitBox UCapsuleComponent
local Pet = require("Script.Blueprint.Prefabs.Monsters.Pet")
local DogA = {
    bInitDoOnce = false,
}


setmetatable(DogA, { __index = Pet })
function DogA:ReceiveBeginPlay()
    DogA.SuperClass.ReceiveBeginPlay(self)
end

function DogA:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
    return 0
end

function DogA:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

return DogA
