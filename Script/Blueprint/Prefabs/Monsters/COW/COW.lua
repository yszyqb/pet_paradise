---@class COW_C:Pet_C
---@field HitBox_0 UCapsuleComponent
--Edit Below--
---@class COW_C:BP_UGC_GenericMobPawn_Base_C
---@field HitBox UCapsuleComponent
local Pet = require("Script.Blueprint.Prefabs.Monsters.Pet")
local COW = {
    bInitDoOnce = false,
}


setmetatable(COW, { __index = Pet })
function COW:ReceiveBeginPlay()
    COW.SuperClass.ReceiveBeginPlay(self)
end

function COW:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
    return 0
end

function COW:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

return COW
