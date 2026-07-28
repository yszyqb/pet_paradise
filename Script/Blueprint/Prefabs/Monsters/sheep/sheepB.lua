---@class sheepB_C:Pet_C
---@field HitBox_0 UCapsuleComponent
--Edit Below--
---@class sheepB_C:BP_UGC_GenericMobPawn_Base_C
---@field HitBox UCapsuleComponent
local Pet = require("Script.Blueprint.Prefabs.Monsters.Pet")
local sheepB = {
    bInitDoOnce = false,
}


setmetatable(sheepB, { __index = Pet })
function sheepB:ReceiveBeginPlay()
    sheepB.SuperClass.ReceiveBeginPlay(self)
end

function sheepB:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
    return 0
end

function sheepB:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

return sheepB
