---@class GoatB_C:Pet_C
---@field HitBox_0 UCapsuleComponent
--Edit Below--
---@class GoatB_C:BP_UGC_GenericMobPawn_Base_C
---@field HitBox UCapsuleComponent
local Pet = require("Script.Blueprint.Prefabs.Monsters.Pet")
local GoatB = {
    bInitDoOnce = false,
}


setmetatable(GoatB, { __index = Pet })
function GoatB:ReceiveBeginPlay()
    GoatB.SuperClass.ReceiveBeginPlay(self)
end

function GoatB:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
    return 0
end

function GoatB:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

return GoatB
