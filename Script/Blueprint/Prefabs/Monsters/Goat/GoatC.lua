---@class GoatC_C:Pet_C
---@field HitBox_0 UCapsuleComponent
--Edit Below--
---@class GoatC_C:BP_UGC_GenericMobPawn_Base_C
---@field HitBox UCapsuleComponent
local Pet = require("Script.Blueprint.Prefabs.Monsters.Pet")
local GoatC = {
    bInitDoOnce = false,
}


setmetatable(GoatC, { __index = Pet })
function GoatC:ReceiveBeginPlay()
    GoatC.SuperClass.ReceiveBeginPlay(self)
end

function GoatC:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
    return 0
end

function GoatC:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

return GoatC
