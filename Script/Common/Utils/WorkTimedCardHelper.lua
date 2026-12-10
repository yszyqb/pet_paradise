local AttributeHelper = require("Script.Common.Attribute.AttributeHelper")
local TimeUtils = require("Script.Common.Utils.TimeUtils")
local ControllerExitGame = require("Script.gamemode.ControllerExitGame") -- 串行更新玩家完整存档的统一入口

local WorkTimedCardHelper = {}

WorkTimedCardHelper.CARD_DURATION_SEC = 24 * 60 * 60
WorkTimedCardHelper.WORK_INCOME_ARCHIVE_KEY = "WorkIncomeCardEndTime"
WorkTimedCardHelper.WORK_INCOME_ATTR = "WorkIncome"
-- 宠物清理卡：UGCBattleItem 8310014 描述为 1 小时内宠物拉屎自动清理、不扣金币、不降清洁度。
-- 商业化测试用例口径：宠物清理卡时长 1 小时（3600 秒），2026-09-18 由 24 小时订正为 1 小时。
-- 全工程统一显示名为“宠物清理卡”，旧显示名“粪便清理卡”仅作兼容别名保留。
-- 该卡尚未在属性系统中登记专用属性，因此只落存档结束时间，运行时通过 IsShitAutoCleanActive 查询。
WorkTimedCardHelper.SHIT_AUTO_CLEAN_ARCHIVE_KEY = "ShitAutoCleanCardEndTime"
WorkTimedCardHelper.SHIT_AUTO_CLEAN_ATTR = nil
-- 宠物清理卡对玩家展示的统一文案，所有使用入口必须引用以下常量，禁止各处另写一份文本。
WorkTimedCardHelper.PET_CLEAN_CARD_NAME = "宠物清理卡"
-- 清理卡默认续期秒数（兜底值）：与 BatchUseItemConfig.ShitAutoCleanSecondsPerItem 同口径，均为 1 小时。
-- 正式时长以 BatchUseItemConfig 为准，本常量仅在调用方未传秒数时兜底。
WorkTimedCardHelper.SHIT_AUTO_CLEAN_DEFAULT_DURATION_SEC = 3600
WorkTimedCardHelper.PET_CLEAN_CARD_ACTIVE_TIP = "宠物清理卡已生效，1 小时内宠物清洁度不会下降"
WorkTimedCardHelper.PET_CLEAN_CARD_FAIL_TIP = "宠物清理卡生效失败，请重试"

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
        return nil, nil, "NoUID"
    end

    local playerData, readCode = ControllerExitGame.ReadTrustedPlayerArchive(playerController, "WorkTimedCard", { UID = uid })
    if readCode == "TrustedArchive" and type(playerData) == "table" then
        return uid, playerData, readCode
    end
    -- 未知空引导、已知旧档坏读、异常与结构损坏都不得当空档清卡。
    return uid, nil, readCode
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

    local uid, playerData, readCode = LoadArchive(playerController)
    return ownerPawn, playerController, uid, playerData, readCode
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

    if type(attrName) == "string" and attrName ~= "" then
        AttributeHelper.setValue(ownerPawn, attrName, 1) -- 未登记属性的限时卡（如宠物清理卡）跳过属性写入，仅依赖存档结束时间
    end
    return true, nextEndTime
end

function WorkTimedCardHelper.RefreshTimedCardState(playerOwner, archiveKey, attrName)
    local ownerPawn, playerController, uid, playerData, readCode = WorkTimedCardHelper.GetArchiveData(playerOwner) -- 当前限时卡玩家Pawn、控制器、UID与最新存档
    if not ownerPawn then
        return false, 0, false
    end
    if readCode ~= "TrustedArchive" or type(playerData) ~= "table" then
        -- 未知空引导、已知旧档坏读、异常与结构损坏一律不清卡、不写运行时属性。
        ugcprint("【WorkTimedCardHelper+RefreshTimedCardState】分支: 存档读取不可信，跳过限时卡刷新, Key=" .. tostring(archiveKey) .. ", ReadCode=" .. tostring(readCode))
        return false, 0, false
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

    if type(attrName) == "string" and attrName ~= "" then
        AttributeHelper.setValue(ownerPawn, attrName, isActive and 1 or 0)
    end
    return isActive, endTime, true
end

function WorkTimedCardHelper.RefreshAllWorkCardStates(playerOwner)
    local workIncomeActive, workIncomeEndTime, workIncomeReadOk = WorkTimedCardHelper.RefreshTimedCardState(
        playerOwner,
        WorkTimedCardHelper.WORK_INCOME_ARCHIVE_KEY,
        WorkTimedCardHelper.WORK_INCOME_ATTR
    )

      -- 同步打工收益卡截止时间戳属性（过期时清0）；读取不可信时不得清零。
    local ownerPawn = WorkTimedCardHelper.ResolveOwnerPawn(playerOwner)
    if ownerPawn and workIncomeReadOk then
        UGCAttributeSystem.SetGameAttributeValue(ownerPawn, 'WorkIncomeTime', workIncomeActive and workIncomeEndTime or 0)
        --[[ output log disabled ]]
    elseif ownerPawn then
        ugcprint("【WorkTimedCardHelper+RefreshAllWorkCardStates】分支: 打工收益卡读取不可信，跳过属性清零")
    end

    -- 宠物清理卡与打工收益卡一起在登录/重进时刷新，避免过期状态残留
    local shitAutoCleanActive, shitAutoCleanEndTime, shitAutoCleanReadOk = WorkTimedCardHelper.RefreshShitAutoCleanState(playerOwner)
    ugcprint("【WorkTimedCardHelper+RefreshAllWorkCardStates】数据: shitAutoCleanActive=" .. tostring(shitAutoCleanActive) .. ", shitAutoCleanEndTime=" .. tostring(shitAutoCleanEndTime) .. ", shitAutoCleanReadOk=" .. tostring(shitAutoCleanReadOk))

    return {
        workIncomeActive = workIncomeActive,
        workIncomeEndTime = workIncomeEndTime,
        workIncomeReadOk = workIncomeReadOk,
        shitAutoCleanActive = shitAutoCleanActive,
        shitAutoCleanEndTime = shitAutoCleanEndTime,
        shitAutoCleanReadOk = shitAutoCleanReadOk,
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

--- 激活宠物清理卡：在服务端把结束时间续期指定秒数，未激活时从当前时间起算。
--- @param playerOwner userdata|table 玩家Pawn或控制器
--- @param durationSec number|nil 本次续期秒数，默认 1 小时（SHIT_AUTO_CLEAN_DEFAULT_DURATION_SEC）
--- @return boolean ok 是否续期成功
--- @return number nextEndTime 续期后的结束时间戳
function WorkTimedCardHelper.ActivateShitAutoCleanCard(playerOwner, durationSec)
    -- 清理卡与打工收益卡（24 小时）时长不同，不能复用 CARD_DURATION_SEC，必须用清理卡专用兜底常量。
    local duration = tonumber(durationSec) or WorkTimedCardHelper.SHIT_AUTO_CLEAN_DEFAULT_DURATION_SEC -- 本次续期秒数
    local ok, nextEndTime = WorkTimedCardHelper.ActivateTimedCard(
        playerOwner,
        WorkTimedCardHelper.SHIT_AUTO_CLEAN_ARCHIVE_KEY,
        WorkTimedCardHelper.SHIT_AUTO_CLEAN_ATTR,
        duration
    )
    ugcprint("【WorkTimedCardHelper+ActivateShitAutoCleanCard】出口: ok=" .. tostring(ok) .. ", nextEndTime=" .. tostring(nextEndTime) .. ", durationSec=" .. tostring(duration))
    return ok, nextEndTime
end

--- 刷新并清理过期的宠物清理卡状态。
--- @param playerOwner userdata|table 玩家Pawn或控制器
--- @return boolean isActive 当前是否处于有效期内
--- @return number endTime 结束时间戳，未激活为 0
function WorkTimedCardHelper.RefreshShitAutoCleanState(playerOwner)
    local isActive, endTime, readOk = WorkTimedCardHelper.RefreshTimedCardState(
        playerOwner,
        WorkTimedCardHelper.SHIT_AUTO_CLEAN_ARCHIVE_KEY,
        WorkTimedCardHelper.SHIT_AUTO_CLEAN_ATTR
    )
    return isActive, endTime, readOk
end

--- 查询玩家当前是否持有有效的宠物清理卡（只读存档，不做过期清理）。
--- 宠物清洁度下降逻辑（Pet:StatusChange 中 Cleanliness 为负）应在扣减前调用本接口。
--- @param playerOwner userdata|table 玩家Pawn或控制器
--- @return boolean isActive 有效期内返回 true
--- @return number endTime 结束时间戳
function WorkTimedCardHelper.IsShitAutoCleanActive(playerOwner)
    local ownerPawn, playerController, uid, playerData, readCode = WorkTimedCardHelper.GetArchiveData(playerOwner) -- 当前玩家Pawn、控制器、UID与最新存档
    if not ownerPawn or not uid or readCode ~= "TrustedArchive" or type(playerData) ~= "table" then
        return false, 0
    end
    local endTime = tonumber(playerData[WorkTimedCardHelper.SHIT_AUTO_CLEAN_ARCHIVE_KEY]) or 0 -- 宠物清理卡结束时间戳
    local isActive = endTime > WorkTimedCardHelper.GetCurrentTimeSec() -- 结束时间晚于当前时间即视为有效
    return isActive, endTime
end

return WorkTimedCardHelper
