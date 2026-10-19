-- 季卡（打工季卡）权益发放统一入口：每日完美打工卡与每日离线托管时长。
-- 只被触发器版每日领取（MonthlyCardAndSeasonCard）与购买当天发放（PlayerGetMSCard）调用，避免多处各写一套。
local SeasonCardBenefitHelper = {}

local SeasonCardBenefitConfig = require("Script.Common.SeasonCardBenefitConfig")
local BackpackCapacityHelper = require("Script.Common.Utils.BackpackCapacityHelper") -- 【项5】背包容量统一守卫

--- 发放季卡每日完美打工卡
--- @param playerPawn userdata 玩家Pawn，背包发放目标
--- @param playerUID number 玩家UID，用于日志定位
--- @param reason string 发放原因，用于日志定位
--- @return boolean 是否发放成功
function SeasonCardBenefitHelper.GrantDailyPerfectWorkCard(playerPawn, playerUID, reason)
    if not playerPawn then
        ugcprint("【SeasonCardBenefitHelper+GrantDailyPerfectWorkCard】错误: PlayerPawn为空，无法发放完美打工卡, UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(reason))
        return false
    end
    local itemID = SeasonCardBenefitConfig.GetDailyPerfectWorkCardItemID() -- 配置中的完美打工卡物品ID
    if not itemID or itemID <= 0 then
        ugcprint("【SeasonCardBenefitHelper+GrantDailyPerfectWorkCard】错误: 完美打工卡物品ID配置无效, UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(reason) .. ", ItemID=" .. tostring(itemID))
        return false
    end
    -- 【项5】容量前置拦截：背包满时提示玩家且不发放（发放失败记录日志，每日权益顺延由领取日期逻辑约束）
    local addOk = BackpackCapacityHelper.TryAddItem(playerPawn, itemID, 1, "SeasonCardBenefit.DailyPerfectWorkCard")
    if not addOk then
        ugcprint("【SeasonCardBenefitHelper+GrantDailyPerfectWorkCard】错误: 完美打工卡发放失败(容量拦截或异常), UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(reason) .. ", ItemID=" .. tostring(itemID))
        return false
    end
    ugcprint("【SeasonCardBenefitHelper+GrantDailyPerfectWorkCard】关键数据: UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(reason) .. ", ItemID=" .. tostring(itemID) .. ", Count=1")
    return true
end

--- 发放季卡每日离线托管时长（小时），与托管卡充值叠加
--- @param playerPawn userdata 玩家Pawn，属性写入目标
--- @param playerUID number 玩家UID，用于日志定位
--- @param reason string 发放原因，用于日志定位
--- @return boolean 是否发放成功
function SeasonCardBenefitHelper.GrantDailyOfflineIncomeHours(playerPawn, playerUID, reason)
    local addHours = SeasonCardBenefitConfig.GetDailyOfflineIncomeHours() -- 配置中的季卡每日托管小时数
    if not playerPawn then
        ugcprint("【SeasonCardBenefitHelper+GrantDailyOfflineIncomeHours】错误: PlayerPawn为空，无法发放离线托管时长, UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(reason))
        return false
    end
    if not addHours or addHours <= 0 then
        ugcprint("【SeasonCardBenefitHelper+GrantDailyOfflineIncomeHours】错误: 每日托管小时数配置无效, UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(reason) .. ", AddHours=" .. tostring(addHours))
        return false
    end
    local readBeforeOk, beforeHours = pcall(function()
        return UGCAttributeSystem.GetGameAttributeValue(playerPawn, "OfflineIncomeTime")
    end)
    if not readBeforeOk then
        ugcprint("【SeasonCardBenefitHelper+GrantDailyOfflineIncomeHours】错误: 读取OfflineIncomeTime失败, UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(reason) .. ", Error=" .. tostring(beforeHours))
        return false
    end
    local addOk, addError = pcall(function()
        UGCAttributeSystem.AddGameAttributeValue(playerPawn, "OfflineIncomeTime", addHours)
    end)
    if not addOk then
        ugcprint("【SeasonCardBenefitHelper+GrantDailyOfflineIncomeHours】错误: 离线托管时长写入失败, UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(reason) .. ", AddHours=" .. tostring(addHours) .. ", Error=" .. tostring(addError))
        return false
    end
    local readAfterOk, afterHours = pcall(function()
        return UGCAttributeSystem.GetGameAttributeValue(playerPawn, "OfflineIncomeTime")
    end)
    local normalizedBefore = tonumber(beforeHours) or 0 -- 写入前的离线托管小时数
    local normalizedAfter = readAfterOk and tonumber(afterHours) or nil -- 写入后的离线托管小时数
    if normalizedAfter == nil or normalizedAfter < (normalizedBefore + addHours) then
        ugcprint("【SeasonCardBenefitHelper+GrantDailyOfflineIncomeHours】错误: 离线托管时长回读校验失败，视为未发放, UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(reason) .. ", AddHours=" .. tostring(addHours) .. ", BeforeHours=" .. tostring(normalizedBefore) .. ", AfterHours=" .. tostring(normalizedAfter))
        return false
    end
    ugcprint("【SeasonCardBenefitHelper+GrantDailyOfflineIncomeHours】关键数据: UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(reason) .. ", AddHours=" .. tostring(addHours) .. ", BeforeHours=" .. tostring(normalizedBefore) .. ", AfterHours=" .. tostring(normalizedAfter))
    return true
end

--- 一次性发放季卡当日权益：完美打工卡 + 每日离线托管时长
--- 幂等保护：当日完美打工卡已到账时不再重复添加，避免“托管时长失败重试”导致卡片重复发放
--- @param playerPawn userdata 玩家Pawn
--- @param playerUID number 玩家UID
--- @param reason string 发放原因，用于日志定位
--- @return boolean, boolean 完美打工卡发放结果、托管时长发放结果
function SeasonCardBenefitHelper.GrantDailyBenefits(playerPawn, playerUID, reason)
    local cardOk = true -- 当日完美打工卡发放结果（已到账时视为成功，不重复发放）
    local hoursOk = true -- 当日离线托管时长发放结果
    if not playerPawn then
        ugcprint("【SeasonCardBenefitHelper+GrantDailyBenefits】错误: PlayerPawn为空，无法发放季卡每日权益, UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(reason))
        return false, false
    end
    local itemID = SeasonCardBenefitConfig.GetDailyPerfectWorkCardItemID() -- 配置中的完美打工卡物品ID
    local countOk, currentCount = pcall(function()
        return UGCBackpackSystemV2.GetItemCountV2(playerPawn, itemID)
    end)
    if countOk and tonumber(currentCount) and tonumber(currentCount) > 0 then
        ugcprint("【SeasonCardBenefitHelper+GrantDailyBenefits】分支: 当日完美打工卡已到账，跳过重复发放, UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(reason) .. ", ItemID=" .. tostring(itemID) .. ", CurrentCount=" .. tostring(currentCount))
    else
        cardOk = SeasonCardBenefitHelper.GrantDailyPerfectWorkCard(playerPawn, playerUID, reason)
    end
    hoursOk = SeasonCardBenefitHelper.GrantDailyOfflineIncomeHours(playerPawn, playerUID, reason)
    ugcprint("【SeasonCardBenefitHelper+GrantDailyBenefits】出口: CardOk=" .. tostring(cardOk) .. ", HoursOk=" .. tostring(hoursOk) .. ", UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(reason))
    return cardOk, hoursOk
end

return SeasonCardBenefitHelper
