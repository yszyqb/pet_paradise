---@class rabbitA_C:Pet_C
---@field HitBox_0 UCapsuleComponent
--Edit Below--
---@class rabbitA_C:BP_UGC_GenericMobPawn_Base_C
---@field HitBox UCapsuleComponent
local Pet = require("Script.Blueprint.Prefabs.Monsters.Pet")
local rabbitA = {
    bInitDoOnce = false,
}


setmetatable(rabbitA, { __index = Pet })
function rabbitA:ReceiveBeginPlay()
    rabbitA.SuperClass.ReceiveBeginPlay(self)
end

function rabbitA:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
    return 0
end

function rabbitA:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

return rabbitA
