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
    --[[ output log disabled ]]
    local Exp = UGCAttributeSystem.GetGameAttributeValue(pet, "Experience") + self.Number
    --[[ output log disabled ]]
    local Level = UGCAttributeSystem.GetGameAttributeValue(pet, "Level")
    local oldLevel = Level
    --[[ output log disabled ]]
    local MaxExp = UGCAttributeSystem.GetGameAttributeValue(pet, "EXPMax")
    --[[ output log disabled ]]
    -- 多级升级循环（无上限，100级后每级固定100000经验）
    while Exp >= MaxExp do
        --[[ output log disabled ]]
        Exp = Exp - MaxExp
        Level = Level + 1
        --[[ output log disabled ]]
        -- 计算下一级所需经验，100级后每级固定100000
        if Level <= #EXPTable then
            MaxExp = EXPTable[Level]
        else
            MaxExp = 100000
        end
        UGCAttributeSystem.SetGameAttributeValue(pet, "EXPMax", MaxExp)
        --[[ output log disabled ]]
    end
    
    UGCAttributeSystem.SetGameAttributeValue(pet, "Experience", Exp)
    --[[ output log disabled ]]
    UGCAttributeSystem.SetGameAttributeValue(pet, "Level", Level)
    --[[ output log disabled ]]
    local workingLevel = tonumber(UGCAttributeSystem.GetGameAttributeValue(pet, "WorkingLevel")) or 0 -- 当前已记录的宠物打工等级
    --[[ output log disabled ]]
    local newWorkingLevel = (math.floor(Level / 10) + 1) / 1.0
    --[[ output log disabled ]]
    if workingLevel < newWorkingLevel then
        UGCAttributeSystem.SetGameAttributeValue(pet, "WorkingLevel", newWorkingLevel)
        --[[ output log disabled ]]
    end

    if Level > oldLevel and pet and pet.BroadcastPetParticleEffect then
        pet:BroadcastPetParticleEffect("LevelUp")
    end

    -- 【G0 钩子】升级通知：词条解锁（1/10/50/100 级）与转生进度都挂这里。
    -- 模块不存在、无该函数或执行报错时一律跳过，绝不阻断升级主流程。
    if Level > oldLevel then
        for _, hookModuleName in ipairs({ "Script.Common.Utils.PetEntrySystem", "Script.Common.Utils.RebornSystem" }) do
            local okRequire, hookModule = pcall(require, hookModuleName)
            if okRequire and type(hookModule) == "table" and type(hookModule.OnLevelUp) == "function" then
                local okCall, hookError = pcall(hookModule.OnLevelUp, pet, oldLevel, Level)
                if not okCall then
                    ugcprint("【ExpLevelUp+Execute】错误: 升级钩子执行失败, module=" .. tostring(hookModuleName) .. ", error=" .. tostring(hookError))
                end
            end
        end
    end

    local hunger = UGCAttributeSystem.GetGameAttributeValue(pet, "Hunger")
    --[[ output log disabled ]]
    local cleanliness = UGCAttributeSystem.GetGameAttributeValue(pet, "Cleanliness")
    --[[ output log disabled ]]
    local health = UGCAttributeSystem.GetGameAttributeValue(pet, "HP")
    --[[ output log disabled ]]
    local mood = UGCAttributeSystem.GetGameAttributeValue(pet, "Mood")
    --[[ output log disabled ]]

    -- 【G0 修复】转生会扣等级；体型必须按"历史最高等级"计算，否则转生后宠物会直接缩水，
    -- 与「转生后体型保留」的规则冲突。
    local sizeBaseLevel = Level
    local okPersist, PetPersist = pcall(require, "Script.Common.Utils.PetPersist")
    if okPersist and type(PetPersist) == "table" then
        local recordedMaxLevel = PetPersist.GetMaxLevel(pet)
        if recordedMaxLevel > sizeBaseLevel then
            sizeBaseLevel = recordedMaxLevel
        end
        PetPersist.SetMaxLevel(pet, Level)
    end
    local newSize = (math.floor((sizeBaseLevel - 1) / 20) + 1) / 1.0
    UGCAttributeSystem.SetGameAttributeValue(pet, "Size", newSize)
    --[[ output log disabled ]]

    -- 升级按等级重算体型，体型恢复后清除缩小标记，避免缩小惩罚(B7)继续生效
    if tonumber(UGCAttributeSystem.GetGameAttributeValue(pet, "Reducing")) == 1 then
        UGCAttributeSystem.SetGameAttributeValue(pet, "Reducing", 0)
    end

    -- 统一调用宠物体型流程，包含根组件缩放、显示网格处理和底部锚点校正
    local scaleOk, scaleError = pcall(function() -- 统一宠物缩放调用与异常保护
        pet:ApplyPetScale(newSize)
    end)
    if scaleOk then
        --[[ output log disabled ]]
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
