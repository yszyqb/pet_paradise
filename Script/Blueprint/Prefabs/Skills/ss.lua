local ss = {}
 
function ss:OnEnableSkill_BP()
    ss.SuperClass.OnEnableSkill_BP(self)
end

function ss:OnDisableSkill_BP()
    ss.SuperClass.OnDisableSkill_BP(self)
end

function ss:OnActivateSkill_BP()
    ss.SuperClass.OnActivateSkill_BP(self)
end

function ss:OnDeActivateSkill_BP()
    ss.SuperClass.OnDeActivateSkill_BP(self)
end

function ss:CanActivateSkill_BP()
    return ss.SuperClass.CanActivateSkill_BP(self)
end

return ss