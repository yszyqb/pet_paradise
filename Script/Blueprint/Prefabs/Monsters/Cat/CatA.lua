---@class CatA_C:Pet_C
---@field HitBox_0 UCapsuleComponent
--Edit Below--
---@class CatA_C:BP_UGC_GenericMobPawn_Base_C
---@field HitBox UCapsuleComponent
local Pet = require("Script.Blueprint.Prefabs.Monsters.Pet")
local CatA = {
    bInitDoOnce = false,
}


setmetatable(CatA, { __index = Pet })
function CatA:ReceiveBeginPlay()
    CatA.SuperClass.ReceiveBeginPlay(self)
end

function CatA:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
    return 0
end

function CatA:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

return CatA
