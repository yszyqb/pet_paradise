---@class AlpaceB_C:Pet_C
---@field HitBox_0 UCapsuleComponent
--Edit Below--
---@class AlpaceB_C:BP_UGC_GenericMobPawn_Base_C
---@field HitBox UCapsuleComponent
local Pet = require("Script.Blueprint.Prefabs.Monsters.Pet")
local AlpaceB = {
    bInitDoOnce = false,
}


setmetatable(AlpaceB, { __index = Pet })
function AlpaceB:ReceiveBeginPlay()
    AlpaceB.SuperClass.ReceiveBeginPlay(self)
end

function AlpaceB:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
    return 0
end

function AlpaceB:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

return AlpaceB
