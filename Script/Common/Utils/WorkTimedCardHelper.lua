local AttributeHelper = require("Script.Common.Attribute.AttributeHelper")
local TimeUtils = require("Script.Common.Utils.TimeUtils")
local ControllerExitGame = require("Script.gamemode.ControllerExitGame") -- 串行更新玩家完整存档的统一入口

local WorkTimedCardHelper = {}

WorkTimedCardHelper.CARD_DURATION_SEC = 24 * 60 * 60
WorkTimedCardHelper.WORK_INCOME_ARCHIVE_KEY = "WorkIncomeCardEndTime"
WorkTimedCardHelper.WORK_INCOME_ATTR = "WorkIncome"

local function TryCall(callback, defaultValue)
    local ok, result = pcall(callback)
    if ok then
        return result
    end

    return defaultValue
end

local function NormalizeOwner(candidate)
    if not candidate then
        return nil
    end

    local ownerPawn = TryCall(function()
        return UGCGameSystem.GetPlayerPawnByPlayerController(candidate)
    end, nil)
    if ownerPawn then
        return ownerPawn
    end

    ownerPawn = TryCall(function()
        return UGCPlayerControllerSystem.GetPlayerCharacter(candidate)
    end, nil)
    if ownerPawn then
        return ownerPawn
    end

    return candidate
end

local function ResolveControllerByPawn(ownerPawn)
    if not ownerPawn then
        return nil
    end

    return TryCall(function()
        return UGCGameSystem.GetPlayerControllerByPlayerPawn(ownerPawn)
    end, nil)
end

local function GetUIDByController(playerController)
    if not playerController then
        return nil
    end

    local uid = TryCall(function()
        return UGCGameSystem.GetUIDByPlayerController(playerController)
    end, nil)
    if uid and uid > 0 then
        return uid
    end

    local playerKey = TryCall(function()
        return UGCGameSystem.GetPlayerKeyByPlayerController(playerController)
    end, nil)
    if not playerKey then
        return nil
    end

    uid = TryCall(function()
        return UGCGameSystem.GetUIDByPlayerKey(playerKey)
    end, nil)
    if uid and uid > 0 then
        return uid
    end

    return nil
end

local function LoadArchive(playerController)
    local uid = GetUIDByController(playerController)
    if not uid then
        return nil, nil
    end

    local playerData = TryCall(function()
        return UGCPlayerStateSystem.GetPlayerArchiveData(uid)
    end, nil)
    if type(playerData) ~= "table" then
        playerData = {}
    end

    return uid, playerData
end

function WorkTimedCardHelper.GetCurrentTimeSec()
    return TimeUtils.GetCurrentTimeSec()
end

function WorkTimedCardHelper.ResolveOwnerPawn(playerOwner)
    return NormalizeOwner(playerOwner)
end

function WorkTimedCardHelper.GetArchiveData(playerOwner)
    local ownerPawn = NormalizeOwner(playerOwner)
    if not ownerPawn then
        return nil, nil, nil, nil
    end

    local playerController = ResolveControllerByPawn(ownerPawn)
    if not playerController then
        return ownerPawn, nil, nil, nil
    end

    local uid, playerData = LoadArchive(playerController)
    return ownerPawn, playerController, uid, playerData
end

function WorkTimedCardHelper.ActivateTimedCard(playerOwner, archiveKey, attrName, durationSec)
    local ownerPawn = NormalizeOwner(playerOwner) -- 限时卡所属玩家Pawn
    local playerController = ResolveControllerByPawn(ownerPawn) -- 限时卡所属玩家控制器
    if not ownerPawn or not playerController or not playerController:HasAuthority() then
        ugcprint("【WorkTimedCardHelper+ActivateTimedCard】错误: 玩家Pawn、控制器或服务端权限无效, ownerPawn=" .. tostring(ownerPawn) .. ", playerController=" .. tostring(playerController))
        return false, 0
    end

    local nowSec = WorkTimedCardHelper.GetCurrentTimeSec() -- 当前服务器时间戳
    local currentEndTime = 0 -- 更新前的限时卡结束时间
    local nextEndTime = 0 -- 更新后的限时卡结束时间
    local updateOk, updateReason = ControllerExitGame.UpdatePlayerArchive(playerController, "ActivateTimedCard:" .. tostring(archiveKey), function(playerData, uid) -- 限时卡续期存档更新结果与原因
        currentEndTime = tonumber(playerData[archiveKey]) or 0
        local baseTime = currentEndTime > nowSec and currentEndTime or nowSec -- 续期使用的起算时间
        nextEndTime = baseTime + (tonumber(durationSec) or WorkTimedCardHelper.CARD_DURATION_SEC)
        playerData[archiveKey] = nextEndTime
        ugcprint("【WorkTimedCardHelper+ActivateTimedCard】关键数据: UID=" .. tostring(uid) .. ", archiveKey=" .. tostring(archiveKey) .. ", currentEndTime=" .. tostring(currentEndTime) .. ", nextEndTime=" .. tostring(nextEndTime))
        return true
    end)
    if not updateOk then
        ugcprint("【WorkTimedCardHelper+ActivateTimedCard】错误: 限时卡存档更新失败, reason=" .. tostring(updateReason))
        return false, currentEndTime
    end

    AttributeHelper.setValue(ownerPawn, attrName, 1)
    return true, nextEndTime
end

function WorkTimedCardHelper.RefreshTimedCardState(playerOwner, archiveKey, attrName)
    local ownerPawn, playerController, uid, playerData = WorkTimedCardHelper.GetArchiveData(playerOwner) -- 当前限时卡玩家Pawn、控制器、UID与最新存档
    if not ownerPawn then
        return false, 0
    end

    local nowSec = WorkTimedCardHelper.GetCurrentTimeSec()
    local endTime = 0
    local isActive = false

    if uid and type(playerData) == "table" then
        endTime = tonumber(playerData[archiveKey]) or 0
        isActive = endTime > nowSec

        if not isActive and endTime > 0 then
            local clearOk, clearReason = ControllerExitGame.UpdatePlayerArchive(playerController, "ExpireTimedCard:" .. tostring(archiveKey), function(latestData, latestUID) -- 限时卡过期清理存档更新结果与原因
                local latestEndTime = tonumber(latestData[archiveKey]) or 0 -- 提交前最新的限时卡结束时间
                if latestEndTime > nowSec then
                    endTime = latestEndTime
                    isActive = true
                    ugcprint("【WorkTimedCardHelper+RefreshTimedCardState】分支: 最新存档已续期，取消过期清零, UID=" .. tostring(latestUID) .. ", latestEndTime=" .. tostring(latestEndTime))
                    return false
                end
                latestData[archiveKey] = 0
                return true
            end)
            if clearOk then
                endTime = 0
            elseif not isActive then
                ugcprint("【WorkTimedCardHelper+RefreshTimedCardState】错误: 过期状态存档更新失败, reason=" .. tostring(clearReason))
            end
        end
    end

    AttributeHelper.setValue(ownerPawn, attrName, isActive and 1 or 0)
    return isActive, endTime
end

function WorkTimedCardHelper.RefreshAllWorkCardStates(playerOwner)
    local workIncomeActive, workIncomeEndTime = WorkTimedCardHelper.RefreshTimedCardState(
        playerOwner,
        WorkTimedCardHelper.WORK_INCOME_ARCHIVE_KEY,
        WorkTimedCardHelper.WORK_INCOME_ATTR
    )

      -- 同步打工收益卡截止时间戳属性（过期时清0）
    local ownerPawn = WorkTimedCardHelper.ResolveOwnerPawn(playerOwner)
    if ownerPawn then
        UGCAttributeSystem.SetGameAttributeValue(ownerPawn, 'WorkIncomeTime', workIncomeActive and workIncomeEndTime or 0)
        --[[ output log disabled ]]
    end

    return {
        workIncomeActive = workIncomeActive,
        workIncomeEndTime = workIncomeEndTime,
    }
end

function WorkTimedCardHelper.ActivateWorkIncomeCard(playerOwner)
    local ok, nextEndTime = WorkTimedCardHelper.ActivateTimedCard(
        playerOwner,
        WorkTimedCardHelper.WORK_INCOME_ARCHIVE_KEY,
        WorkTimedCardHelper.WORK_INCOME_ATTR,
        WorkTimedCardHelper.CARD_DURATION_SEC
    )
    if ok then
        local ownerPawn = WorkTimedCardHelper.ResolveOwnerPawn(playerOwner)
        if ownerPawn then
            UGCAttributeSystem.SetGameAttributeValue(ownerPawn, 'WorkIncomeTime', nextEndTime)
            --[[ output log disabled ]]
        end
    end
    return ok, nextEndTime
end

return WorkTimedCardHelper
