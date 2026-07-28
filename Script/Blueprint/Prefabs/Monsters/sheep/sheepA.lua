---@class sheepA_C:Pet_C
---@field HitBox_0 UCapsuleComponent
--Edit Below--
---@class sheepA_C:BP_UGC_GenericMobPawn_Base_C
---@field HitBox UCapsuleComponent
local Pet = require("Script.Blueprint.Prefabs.Monsters.Pet")
local sheepA = {
    bInitDoOnce = false,
}


setmetatable(sheepA, { __index = Pet })
function sheepA:ReceiveBeginPlay()
    sheepA.SuperClass.ReceiveBeginPlay(self)
end

function sheepA:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
    return 0
end

function sheepA:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

return sheepA
