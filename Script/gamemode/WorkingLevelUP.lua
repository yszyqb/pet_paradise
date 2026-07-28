local WorkingLevelUP = {
    -- 可配置参数定义，参数将显示在Action配置面板
    -- 例：
    -- MyIntParameter = 0
    Pet = {},
    Number = 0.0,
}

-- 触发器激活时，将执行Action的Execute
function WorkingLevelUP:Execute(...)
    local pet = self.Pet
    --[[ output log disabled ]]
    local PlayerPawn = UGCActorComponentUtility.GetOwner(pet)
    --[[ output log disabled ]]
    local WorkingLevelUP = self.Number
    --[[ output log disabled ]]
    UGCAttributeSystem.SetGameAttributeValue(pet, "WorkingLevelUP", WorkingLevelUP)
    --[[ output log disabled ]]
    local WorkingLevel = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "WorkingLevel")
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if WorkingLevel < WorkingLevelUP then
        --[[ output log disabled ]]
        UGCGameSystem.SendModeCustomEvent( "WorkingAreaGenenate", PlayerPawn, math.floor(OriginalValue))
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    return true
end

--[[
-- 需要勾选Action的EnableTick，才会执行Update
-- 触发器激活后，将在每个tick执行Action的Update，直到self.bEnableActionTick为false
function WorkingLevelUP:Update(DeltaSeconds)

end
]]

return WorkingLevelUP