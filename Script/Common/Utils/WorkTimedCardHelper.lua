local AttributeHelper = require("Script.Common.Attribute.AttributeHelper")
local TimeUtils = require("Script.Common.Utils.TimeUtils")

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

local function SaveArchive(uid, playerData)
    if not uid or type(playerData) ~= "table" then
        return false
    end

    return TryCall(function()
        UGCPlayerStateSystem.SavePlayerArchiveData(uid, playerData)
        return true
    end, false)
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
    local ownerPawn, _, uid, playerData = WorkTimedCardHelper.GetArchiveData(playerOwner)
    if not ownerPawn or not uid or type(playerData) ~= "table" then
        return false, 0
    end

    local nowSec = WorkTimedCardHelper.GetCurrentTimeSec()
    local currentEndTime = tonumber(playerData[archiveKey]) or 0
    local baseTime = currentEndTime > nowSec and currentEndTime or nowSec
    local nextEndTime = baseTime + (tonumber(durationSec) or WorkTimedCardHelper.CARD_DURATION_SEC)

    playerData[archiveKey] = nextEndTime
    if not SaveArchive(uid, playerData) then
        return false, currentEndTime
    end

    AttributeHelper.setValue(ownerPawn, attrName, 1)
    return true, nextEndTime
end

function WorkTimedCardHelper.RefreshTimedCardState(playerOwner, archiveKey, attrName)
    local ownerPawn, _, uid, playerData = WorkTimedCardHelper.GetArchiveData(playerOwner)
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
            playerData[archiveKey] = 0
            SaveArchive(uid, playerData)
            endTime = 0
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
        ugcprint("RefreshAllWorkCardStates workIncomeActive=" .. tostring(workIncomeActive) .. ", workIncomeEndTime=" .. tostring(workIncomeEndTime))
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
            ugcprint("ActivateWorkIncomeCard nextEndTime=" .. tostring(nextEndTime))
        end
    end
    return ok, nextEndTime
end

return WorkTimedCardHelper
