---@class horseB_C:Pet_C
---@field HitBox_0 UCapsuleComponent
--Edit Below--
---@class horseB_C:BP_UGC_GenericMobPawn_Base_C
---@field HitBox UCapsuleComponent
local Pet = require("Script.Blueprint.Prefabs.Monsters.Pet")
local horseB = {
    bInitDoOnce = false,
}


setmetatable(horseB, { __index = Pet })
function horseB:ReceiveBeginPlay()
    horseB.SuperClass.ReceiveBeginPlay(self)
end

function horseB:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
    return 0
end

function horseB:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

return horseB
