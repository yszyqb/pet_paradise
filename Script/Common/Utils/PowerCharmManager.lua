-- 助力系统数据管理模块
-- 管理每局工作中玩家对宠物的助力记录（单次打工结束后重置）
local PowerCharmManager = {}

--- 将当前服务端权威的 BoostNum 与 BoostLimit 立即写回完整玩家存档。
--- 助力扣除只改 Pawn 属性，若不立即落盘，退出快照一旦取到旧值就会把本次扣除覆盖掉。
--- @param playerController UGCPlayerController_C 助力玩家控制器
--- @param currentBoostNum number 扣除后剩余助力次数
--- @return boolean 是否完成服务端整表更新
local function PersistBoostNum(playerController, currentBoostNum)
    if not playerController or not playerController:HasAuthority() then
        return false
    end
    local ControllerExitGame = require("Script.gamemode.ControllerExitGame") -- 玩家完整存档的串行字段更新入口
    local PlayerExitGame = require("Script.gamemode.PlayerExitGame") -- 玩家退出属性快照与缓存模块
    local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(playerController) -- 当前助力玩家 Pawn
    if not playerPawn then
        ugcprint("【PowerCharmManager+PersistBoostNum】错误: PlayerPawn为空，无法写回BoostNum")
        return false
    end
    local playerUID = UGCGameSystem.GetUIDByPlayerController(playerController) -- 当前助力玩家 UID
    local boostLimit = tonumber(UGCAttributeSystem.GetGameAttributeValue(playerPawn, "BoostLimit")) or 0 -- 当前助力次数上限
    local normalizedBoostNum = math.max(tonumber(currentBoostNum) or 0, 0) -- 归一化后的剩余助力次数
    if playerUID then
        PlayerExitGame.SetCachedPlayerAttribute(playerUID, "BoostNum", normalizedBoostNum)
        PlayerExitGame.SetCachedPlayerAttribute(playerUID, "BoostLimit", boostLimit)
    end
    local saveOk, saveReason = ControllerExitGame.UpdatePlayerArchive(playerController, "BoostPetConsume", function(archiveData, playerUID)
        if type(archiveData) ~= "table" then
            ugcprint("【PowerCharmManager+PersistBoostNum】错误: 存档表无效, UID=" .. tostring(playerUID))
            return false
        end
        archiveData.PlayerAttributes = type(archiveData.PlayerAttributes) == "table" and archiveData.PlayerAttributes or {}
        archiveData.PlayerAttributes.BoostNum = normalizedBoostNum
        archiveData.PlayerAttributes.BoostLimit = boostLimit
        -- 同步写入本机时区刷新日期，避免新号首局/跳过阶段2时助力扣次后退出重进被判定为跨日重置回满
        local nowSec = os.time()
        local okTime, TimeUtils = pcall(require, "Script.Common.Utils.TimeUtils")
        if okTime and TimeUtils and TimeUtils.GetCurrentTimeSec then
            local okS, s = pcall(TimeUtils.GetCurrentTimeSec)
            if okS and type(s) == "number" and s > 0 then nowSec = math.floor(s) end
        end
        archiveData.BoostRefreshDate = tostring(os.date("%Y-%m-%d", nowSec))
        ugcprint("【PowerCharmManager+PersistBoostNum】关键数据: UID=" .. tostring(playerUID) .. ", BoostNum=" .. tostring(normalizedBoostNum) .. ", BoostLimit=" .. tostring(boostLimit) .. ", BoostRefreshDate=" .. tostring(archiveData.BoostRefreshDate))
        return true
    end)
    ugcprint("【PowerCharmManager+PersistBoostNum】出口: saveOk=" .. tostring(saveOk) .. ", saveReason=" .. tostring(saveReason) .. ", BoostNum=" .. tostring(normalizedBoostNum))
    return saveOk == true
end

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

-- 商业化测试用例「单场打工叠加助力：最高叠加10次助力」
local MAX_BOOST_STACK_PER_WORK = 10 -- 单场打工对同一宠物的助力叠加次数上限

-- 商业化测试用例「帮助助力方：获得对方宠物当次打工同等金币奖励」
local BOOSTER_GOLD_RATE = 1.0 -- 助力方获得的金币相对被助力宠物当次打工金币的比例

--- 获取单场打工助力叠加次数上限
---@return number limit 单场打工允许的最大助力叠加次数
function PowerCharmManager.GetMaxBoostStackPerWork()
    return MAX_BOOST_STACK_PER_WORK
end

--- 获取助力方获得的金币比例（相对被助力宠物当次打工金币）
---@return number rate 助力方金币比例
function PowerCharmManager.GetBoosterGoldRate()
    return BOOSTER_GOLD_RATE
end

--- 获取宠物单场打工已累计的助力次数
function PowerCharmManager.GetBoostCount(petActor)
    if not petActor then
        return 0
    end
    local petKey = PowerCharmManager.GetPetKey(petActor)
    if not _G._SessionBoostData or not _G._SessionBoostData[petKey] then
        return 0
    end
    local boostCount = 0 -- 当前宠物已收到的助力次数
    for _ in pairs(_G._SessionBoostData[petKey]) do
        boostCount = boostCount + 1
    end
    return boostCount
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
        --[[ output log disabled ]]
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
    -- 单场打工助力叠加上限校验（商业化测试用例：最高叠加10次助力）
    local petKey = PowerCharmManager.GetPetKey(petActor)
    local currentBoostCount = PowerCharmManager.GetBoostCount(petActor)
    if currentBoostCount >= MAX_BOOST_STACK_PER_WORK then
        ugcprint("【PowerCharmManager+CanBoost】分支: 单场助力已达上限, PetKey=" .. tostring(petKey) .. ", BoostCount=" .. tostring(currentBoostCount) .. ", Limit=" .. tostring(MAX_BOOST_STACK_PER_WORK))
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
            --[[ output log disabled ]]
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
        --[[ output log disabled ]]
        if currentNum > 0 then
            local nextBoostNum = currentNum - 1 -- 本次扣除后的剩余助力次数
            UGCAttributeSystem.SetGameAttributeValue(playerPawn, "BoostNum", nextBoostNum)
            -- 读取验证
            local verifyNum = UGCAttributeSystem.GetGameAttributeValue(playerPawn, "BoostNum") or -1
            --[[ output log disabled ]]
            if verifyNum ~= nextBoostNum then
                ugcprint("【PowerCharmManager+BoostPet】错误: BoostNum写入校验失败, Expected=" .. tostring(nextBoostNum) .. ", Actual=" .. tostring(verifyNum))
                pcall(function()
                    UGCAttributeSystem.SetGameAttributeValue(playerPawn, "BoostNum", currentNum)
                end)
                _G._SessionBoostData[petKey][playerKey] = nil
                return false
            end
            local persistOk = PersistBoostNum(playerController, verifyNum) -- 本次扣除后的服务端存档写入结果
            if not persistOk then
                ugcprint("【PowerCharmManager+BoostPet】错误: BoostNum扣除后即时存档失败，回滚本次助力扣除")
                pcall(function()
                    UGCAttributeSystem.SetGameAttributeValue(playerPawn, "BoostNum", currentNum)
                end)
                local playerUID = UGCGameSystem.GetUIDByPlayerController(playerController)
                if playerUID then
                    local PlayerExitGame = require("Script.gamemode.PlayerExitGame")
                    PlayerExitGame.SetCachedPlayerAttribute(playerUID, "BoostNum", currentNum)
                end
                _G._SessionBoostData[petKey][playerKey] = nil
                return false
            end
        end
    end

    return true
end

--- 清空会话级助力数据（单次打工结束后调用）
function PowerCharmManager.ClearSessionBoosts()
    _G._SessionBoostData = {}
end

return PowerCharmManager
