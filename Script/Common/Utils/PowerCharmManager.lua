-- 助力系统数据管理模块
-- 管理每局工作中玩家对宠物的助力记录（单次打工结束后重置）
local PowerCharmManager = {}

-- 宠物归属在不同生成/恢复路径上可能分别保存在 Actor Owner 或 Player 字段。
-- 统一读取，避免传送/存档恢复后主人判定丢失。
local function GetPetOwnerPawn(petActor)
    if not petActor then
        return nil
    end
    local ownerPawn = nil
    pcall(function()
        ownerPawn = UGCActorComponentUtility.GetOwner(petActor)
    end)
    return ownerPawn or petActor.Player
end

--- 获取宠物的唯一标识键
function PowerCharmManager.GetPetKey(petActor)
    return tostring(petActor)
end

--- 获取玩家的唯一标识键
function PowerCharmManager.GetPlayerKey(playerController)
    return tostring(playerController)
end

--- 检查指定玩家是否已助力过指定宠物（本局内）
function PowerCharmManager.HasBoosted(petActor, playerController)
    if not petActor or not playerController then
        return false
    end
    local petKey = PowerCharmManager.GetPetKey(petActor)
    local playerKey = PowerCharmManager.GetPlayerKey(playerController)
    -- 检查服务端全局会话数据
    if _G._SessionBoostData and _G._SessionBoostData[petKey] and _G._SessionBoostData[petKey][playerKey] then
        return true
    end
    -- 检查客户端本地跟踪数据（用于客户端头顶显示）
    if _G._LocalBoostedPets and _G._LocalBoostedPets[petKey] then
        return true
    end
    return false
end

--- 检查该宠物是否已被任何玩家助力过（本局内）
function PowerCharmManager.IsBoosted(petActor)
    if not petActor then
        return false
    end
    local petKey = PowerCharmManager.GetPetKey(petActor)
    if _G._SessionBoostData and _G._SessionBoostData[petKey] and next(_G._SessionBoostData[petKey]) then
        ugcprint("[助力] IsBoosted=true pet=" .. petKey)
        return true
    end
    return false
end

--- 检查玩家是否可以助力指定宠物
-- 条件：不是宠物主人 + 该玩家对该宠物本次打工未助力过 + 玩家还有剩余助力次数(BoostNum > 0)
function PowerCharmManager.CanBoost(petActor, playerController)
    if not petActor or not playerController then
        return false
    end
    -- 助力只对当前正在打工的宠物开放，防止传送/旧按钮残留绕过区域状态。
    if petActor.IsWorking ~= true then
        return false
    end
    -- 检查该玩家是否已助力过该宠物（本次打工内）
    if PowerCharmManager.HasBoosted(petActor, playerController) then
        return false
    end
    -- 检查是否宠物拥有者本人（拥有者不能助力自己的宠物）
    local ownerPawn = GetPetOwnerPawn(petActor)
    if ownerPawn then
        local ownerPC = UGCGameSystem.GetPlayerControllerByPlayerPawn(ownerPawn)
        if ownerPC and ownerPC == playerController then
            return false
        end
    end
    -- 检查玩家剩余助力次数(BoostNum)
    local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(playerController)
    if playerPawn then
        local boostNum = UGCAttributeSystem.GetGameAttributeValue(playerPawn, "BoostNum") or 0
        if boostNum <= 0 then
            ugcprint("[助力] CanBoost=false 原因BoostNum=" .. tostring(boostNum) .. " <= 0")
            return false
        end
    end
    return true
end

--- 记录助力（服务端调用）
-- 1. 记录会话级助力数据（用于IsBoosted检查 ×1.5倍率）
-- 2. 扣除玩家助力次数(BoostNum - 1)
function PowerCharmManager.BoostPet(petActor, playerController)
    if not petActor or not playerController then
        return false
    end
    -- 二次校验
    if not PowerCharmManager.CanBoost(petActor, playerController) then
        return false
    end
    local petKey = PowerCharmManager.GetPetKey(petActor)
    local playerKey = PowerCharmManager.GetPlayerKey(playerController)

    -- 记录该玩家对该宠物的助力（本次打工内）
    if not _G._SessionBoostData then
        _G._SessionBoostData = {}
    end
    if not _G._SessionBoostData[petKey] then
        _G._SessionBoostData[petKey] = {}
    end
    _G._SessionBoostData[petKey][playerKey] = true

    -- 扣除玩家助力次数(BoostNum)
    local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(playerController)
    if playerPawn then
        local currentNum = UGCAttributeSystem.GetGameAttributeValue(playerPawn, "BoostNum") or 0
        ugcprint("[助力] BoostPet BoostNum扣除前=" .. tostring(currentNum))
        if currentNum > 0 then
            UGCAttributeSystem.SetGameAttributeValue(playerPawn, "BoostNum", currentNum - 1)
            -- 读取验证
            local verifyNum = UGCAttributeSystem.GetGameAttributeValue(playerPawn, "BoostNum") or -1
            ugcprint("[助力] BoostPet BoostNum设置后验证=" .. tostring(verifyNum))
        end
    end

    return true
end

--- 清空会话级助力数据（单次打工结束后调用）
function PowerCharmManager.ClearSessionBoosts()
    _G._SessionBoostData = {}
end

return PowerCharmManager
