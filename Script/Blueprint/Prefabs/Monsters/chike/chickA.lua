---@class chickA_C:Pet_C
---@field HitBox_0 UCapsuleComponent
--Edit Below--
---@class chickA_C:BP_UGC_GenericMobPawn_Base_C
---@field HitBox UCapsuleComponent
local Pet = require("Script.Blueprint.Prefabs.Monsters.Pet")
local chickA = {
    bInitDoOnce = false,
}


setmetatable(chickA, { __index = Pet })
function chickA:ReceiveBeginPlay()
    chickA.SuperClass.ReceiveBeginPlay(self)
end

function chickA:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
    return 0
end

function chickA:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

return chickA
