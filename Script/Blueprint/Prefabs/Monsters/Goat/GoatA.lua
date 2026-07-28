---@class GoatA_C:Pet_C
---@field HitBox_0 UCapsuleComponent
--Edit Below--
---@class GoatA_C:BP_UGC_GenericMobPawn_Base_C
---@field HitBox UCapsuleComponent
local Pet = require("Script.Blueprint.Prefabs.Monsters.Pet")
local GoatA = {
    bInitDoOnce = false,
}


setmetatable(GoatA, { __index = Pet })
function GoatA:ReceiveBeginPlay()
    GoatA.SuperClass.ReceiveBeginPlay(self)
end

function GoatA:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
    return 0
end

function GoatA:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

return GoatA
