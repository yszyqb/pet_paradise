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
    ugcprint("WorkingLevelUP: pet = " .. tostring(pet))
    local PlayerPawn = UGCActorComponentUtility.GetOwner(pet)
    ugcprint("WorkingLevelUP: player pawn = " .. tostring(PlayerPawn))
    local WorkingLevelUP = self.Number
    ugcprint("WorkingLevelUP: new working level up = " .. tostring(WorkingLevelUP))
    UGCAttributeSystem.SetGameAttributeValue(pet, "WorkingLevelUP", WorkingLevelUP)
    ugcprint("WorkingLevelUP: set pet working level up to " .. tostring(WorkingLevelUP))
    local WorkingLevel = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "WorkingLevel")
    ugcprint("WorkingLevelUP: current working level = " .. tostring(WorkingLevel))
    ugcprint( tostring(UGCAttributeSystem.GetGameAttributeValue(self, "WorkingLevel")))
    ugcprint("WorkingLevelUP: printed self working level")
    if WorkingLevel < WorkingLevelUP then
        ugcprint("WorkingLevelUP: working level < working level up, triggering event")
        UGCGameSystem.SendModeCustomEvent( "WorkingAreaGenenate", PlayerPawn, math.floor(OriginalValue))
        ugcprint("WorkingLevelUP: sent mode custom event WorkingAreaGenenate")
        ugcprint("WorkingLevelup")
    else
        ugcprint("WorkingLevelUP: no level up needed")
    end
    ugcprint("WorkingLevelUP: Execute finished, return true")
    return true
end

--[[
-- 需要勾选Action的EnableTick，才会执行Update
-- 触发器激活后，将在每个tick执行Action的Update，直到self.bEnableActionTick为false
function WorkingLevelUP:Update(DeltaSeconds)

end
]]

return WorkingLevelUP