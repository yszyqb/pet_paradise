---@class sheepC_C:Pet_C
---@field HitBox_0 UCapsuleComponent
--Edit Below--
---@class sheepC_C:BP_UGC_GenericMobPawn_Base_C
---@field HitBox UCapsuleComponent
local Pet = require("Script.Blueprint.Prefabs.Monsters.Pet")
local sheepC = {
    bInitDoOnce = false,
}


setmetatable(sheepC, { __index = Pet })
function sheepC:ReceiveBeginPlay()
    sheepC.SuperClass.ReceiveBeginPlay(self)
end

function sheepC:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
    return 0
end

function sheepC:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

return sheepC
