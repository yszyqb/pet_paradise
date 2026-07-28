---@class CatB_C:Pet_C
---@field HitBox_0 UCapsuleComponent
--Edit Below--
---@class CatB_C:BP_UGC_GenericMobPawn_Base_C
---@field HitBox UCapsuleComponent
local Pet = require("Script.Blueprint.Prefabs.Monsters.Pet")
local CatB = {
    bInitDoOnce = false,
}


setmetatable(CatB, { __index = Pet })
function CatB:ReceiveBeginPlay()
    CatB.SuperClass.ReceiveBeginPlay(self)
end

function CatB:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
    return 0
end

function CatB:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

return CatB
