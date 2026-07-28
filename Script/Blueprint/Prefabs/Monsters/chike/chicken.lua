---@class chicken_C:Pet_C
---@field HitBox_0 UCapsuleComponent
--Edit Below--
---@class chicken_C:BP_UGC_GenericMobPawn_Base_C
---@field HitBox UCapsuleComponent
local Pet = require("Script.Blueprint.Prefabs.Monsters.Pet")
local chicken = {
    bInitDoOnce = false,
}


setmetatable(chicken, { __index = Pet })
function chicken:ReceiveBeginPlay()
    chicken.SuperClass.ReceiveBeginPlay(self)
end

function chicken:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
    return 0
end

function chicken:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

return chicken
