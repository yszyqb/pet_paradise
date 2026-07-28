---@class PIGA_C:Pet_C
---@field HitBox_0 UCapsuleComponent
--Edit Below--
---@class PIGA_C:BP_UGC_GenericMobPawn_Base_C
---@field HitBox UCapsuleComponent
local Pet = require("Script.Blueprint.Prefabs.Monsters.Pet")
local PIGA = {
    bInitDoOnce = false,
}


setmetatable(PIGA, { __index = Pet })
function PIGA:ReceiveBeginPlay()
    PIGA.SuperClass.ReceiveBeginPlay(self)
end

function PIGA:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
    return 0
end

function PIGA:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

return PIGA
