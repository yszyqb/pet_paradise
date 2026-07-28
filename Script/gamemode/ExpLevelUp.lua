local ExpLevelUp = {
    Pet = {},
    Number = 0.0,
    -- 可配置参数定义，参数将显示在Action配置面板
    -- 例：
    -- MyIntParameter = 0
   
}

EXPTable = {
    -- 1→2 至 9→10
    180, 200, 220, 240, 260, 280, 300, 320, 350,
    -- 10→11 (平均 350 和 400)
    375,
    -- 11→12 至 19→20
    400, 440, 480, 520, 560, 600, 640, 680, 720,
    -- 20→21 (平均 720 和 900)
    810,
    -- 21→22 至 29→30
    900, 980, 1060, 1140, 1220, 1300, 1380, 1460, 1540,
    -- 30→31 (平均 1540 和 1800)
    1670,
    -- 31→32 至 39→40
    1800, 1960, 2120, 2280, 2440, 2600, 2760, 2920, 3080,
    -- 40→41 (平均 3080 和 3600)
    3340,
    -- 41→42 至 49→50
    3600, 3900, 4200, 4500, 4800, 5100, 5400, 5700, 6000,
    -- 50→51 (平均 6000 和 8000)
    7000,
    -- 51→52 至 59→60
    8000, 8800, 9600, 10400, 11200, 12000, 12800, 13600, 14400,
    -- 60→61 (平均 14400 和 18000)
    16200,
    -- 61→62 至 69→70
    18000, 19800, 21600, 23400, 25200, 27000, 28800, 30600, 32400,
    -- 70→71 (平均 32400 和 40000)
    36200,
    -- 71→72 至 79→80
    40000, 44000, 48000, 52000, 56000, 60000, 64000, 68000, 72000,
    -- 80→81 (平均 72000 和 90000)
    81000,
    -- 81→82 至 89→90
    90000, 99000, 108000, 117000, 126000, 135000, 144000, 153000, 162000,
    -- 90→91 (平均 162000 和 200000)
    181000,
    -- 91→92 至 98→99，以及 99→100
    200000, 220000, 240000, 260000, 280000, 300000, 320000, 340000, 500000,
}

function ExpLevelUp:Execute(...)
    local pet = self.Pet
    ugcprint("[ExpLevelUp+Execute] pet = " .. tostring(pet))
    local Exp = UGCAttributeSystem.GetGameAttributeValue(pet, "Experience") + self.Number
    ugcprint("[ExpLevelUp+Execute] 当前经验+增加数 = " .. tostring(Exp))
    local Level = UGCAttributeSystem.GetGameAttributeValue(pet, "Level")
    local oldLevel = Level
    ugcprint("[ExpLevelUp+Execute] 当前等级 = " .. tostring(Level))
    local MaxExp = UGCAttributeSystem.GetGameAttributeValue(pet, "EXPMax")
    ugcprint("[ExpLevelUp+Execute] 当前等级所需最大经验 = " .. tostring(MaxExp))
    -- 多级升级循环（无上限，100级后每级固定100000经验）
    while Exp >= MaxExp do
        ugcprint("[ExpLevelUp+Execute] 升级中, 当前经验 = " .. tostring(Exp) .. ", 最大经验 = " .. tostring(MaxExp) .. ", 等级 = " .. tostring(Level))
        Exp = Exp - MaxExp
        Level = Level + 1
        ugcprint("[ExpLevelUp+Execute] 升级后, 剩余经验 = " .. tostring(Exp) .. ", 新等级 = " .. tostring(Level))
        -- 计算下一级所需经验，100级后每级固定100000
        if Level <= #EXPTable then
            MaxExp = EXPTable[Level]
        else
            MaxExp = 100000
        end
        UGCAttributeSystem.SetGameAttributeValue(pet, "EXPMax", MaxExp)
        ugcprint("[ExpLevelUp+Execute] 新等级所需最大经验已设置为 " .. tostring(MaxExp))
    end
    
    UGCAttributeSystem.SetGameAttributeValue(pet, "Experience", Exp)
    ugcprint("[ExpLevelUp+Execute] 升级完成, 经验 = " .. tostring(Exp))
    UGCAttributeSystem.SetGameAttributeValue(pet, "Level", Level)
    ugcprint("[ExpLevelUp+Execute] 升级完成, 等级 = " .. tostring(Level))
    local workingLevel = UGCAttributeSystem.GetGameAttributeValue(pet, "WorkingLevel")
    ugcprint("[ExpLevelUp+Execute] 工作等级 = " .. tostring(workingLevel))
    local newWorkingLevel = (math.floor((Level - 1) / 20) + 1) / 1.0
    ugcprint("[ExpLevelUp+Execute] 新工作等级 = " .. tostring(newWorkingLevel))
    if workingLevel < Level then
        UGCAttributeSystem.SetGameAttributeValue(pet, "WorkingLevel", newWorkingLevel)
        ugcprint("[ExpLevelUp+Execute] 工作等级已设置为 " .. tostring(newWorkingLevel))
    end

    if Level > oldLevel and pet and pet.BroadcastPetParticleEffect then
        pet:BroadcastPetParticleEffect("LevelUp")
    end

    local hunger = UGCAttributeSystem.GetGameAttributeValue(pet, "Hunger")
    ugcprint("[ExpLevelUp+Execute] 饥饿值 = " .. tostring(hunger))
    local cleanliness = UGCAttributeSystem.GetGameAttributeValue(pet, "Cleanliness")
    ugcprint("[ExpLevelUp+Execute] 清洁度 = " .. tostring(cleanliness))
    local health = UGCAttributeSystem.GetGameAttributeValue(pet, "HP")
    ugcprint("[ExpLevelUp+Execute] 健康值 = " .. tostring(health))
    local mood = UGCAttributeSystem.GetGameAttributeValue(pet, "Mood")
    ugcprint("[ExpLevelUp+Execute] 心情值 = " .. tostring(mood))

    local newSize = (math.floor((Level - 1) / 20) + 1) / 1.0
    UGCAttributeSystem.SetGameAttributeValue(pet, "Size", newSize)
    ugcprint("[ExpLevelUp+Execute] 新体型大小 = " .. tostring(newSize))

    -- 统一调用宠物体型流程，包含根组件缩放、显示网格处理和底部锚点校正
    local scaleOk, scaleError = pcall(function() -- 统一宠物缩放调用与异常保护
        pet:ApplyPetScale(newSize)
    end)
    if scaleOk then
        ugcprint("[ExpLevelUp+Execute] 统一宠物体型缩放已完成, newSize=" .. tostring(newSize))
    else
        ugcprint("[ExpLevelUp+Execute] 错误: 统一宠物体型缩放失败, error=" .. tostring(scaleError))
    end
    return true
end

--[[
-- 需要勾选Action的EnableTick，才会执行Update
-- 触发器激活后，将在每个tick执行Action的Update，直到self.bEnableActionTick为false
function ExpLevelUp:Update(DeltaSeconds)

end
]]

return ExpLevelUp
