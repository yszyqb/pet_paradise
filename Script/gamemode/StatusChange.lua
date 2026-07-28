local StatusChange = {
    -- 可配置参数定义，参数将显示在Action配置面板
    -- 例：
    Pet = {},
    Number = 0.0,
    Attribute = "",
}

-- 触发器激活时，将执行Action的Execute
function StatusChange:Execute(...)
    ugcprint("【StatusChange+Execute】=== 开始[执行宠物状态变化] === self=" .. tostring(self) .. ", Pet=" .. tostring(self.Pet) .. ", Attribute=" .. tostring(self.Attribute) .. ", Number=" .. tostring(self.Number) .. ", HasAuthority=" .. tostring(self.Pet and self.Pet:HasAuthority()))
    if not self.Pet then
        ugcprint("【StatusChange+Execute】错误: Pet为空，拒绝修改属性")
        return false
    end
    if not self.Pet.StatusChange then
        ugcprint("【StatusChange+Execute】错误: Pet缺少StatusChange，拒绝直接写入属性, Attribute=" .. tostring(self.Attribute))
        return false
    end
    local changeOk, changeResult = pcall(function()
        return self.Pet:StatusChange(self.Number, self.Attribute)
    end)
    if not changeOk or changeResult == false then
        ugcprint("【StatusChange+Execute】错误: Pet:StatusChange执行失败, Attribute=" .. tostring(self.Attribute) .. ", Error=" .. tostring(changeResult))
        return false
    end
    ugcprint("【StatusChange+Execute】出口: Pet:StatusChange执行成功, Attribute=" .. tostring(self.Attribute) .. ", Result=" .. tostring(changeResult))
    -- 宠物属性
    local hunger = UGCAttributeSystem.GetGameAttributeValue(self.Pet, "Hunger")
    local cleanliness = UGCAttributeSystem.GetGameAttributeValue(self.Pet, "Cleanliness")
    local health = UGCAttributeSystem.GetGameAttributeValue(self.Pet, "HP")
    local mood = UGCAttributeSystem.GetGameAttributeValue(self.Pet, "Mood")
    if hunger < 30 and cleanliness < 30 and health < 30 and mood < 30 then
        -- Pet:PreReduce(true)
    else
        --  Pet:PreReduce(false)
         if hunger < 60 or cleanliness < 60 or health < 60 or mood < 60 then
            UGCAttributeSystem.SetGameAttributeValue(self.Pet, "CanWork", 2)
         end
    end
    
    
    return true
end

--[[
-- 需要勾选Action的EnableTick，才会执行Update
-- 触发器激活后，将在每个tick执行Action的Update，直到self.bEnableActionTick为false
function StatusChange:Update(DeltaSeconds)

end
]]

return StatusChange
