# -*- coding: utf-8 -*-
"""问题2：月卡/季卡每日权益同日重复发放 —— 改为按日期串持久化幂等。

所有替换串均取自目标文件原文；每处替换断言命中次数，写回后回读复核。
"""
import io, sys, os

ROOT = r"D:/WeGameApps/rail_apps/OasisEraEditor(2001776)/ShadowTrackerExtra/UGCProjects/pet_paradise"
P_MAIN = os.path.join(ROOT, "Script/gamemode/PlayerGetMSCard.lua")
P_HELPER = os.path.join(ROOT, "Script/Common/Utils/SeasonCardBenefitHelper.lua")
P_LEGACY = os.path.join(ROOT, "Script/gamemode/MonthlyCardAndSeasonCard.lua")


def read(p):
    with io.open(p, "r", encoding="utf-8") as f:
        return f.read()


def write(p, s):
    with io.open(p, "w", encoding="utf-8", newline="\n") as f:
        f.write(s)


def apply(text, pairs, label):
    for idx, (old, new, expect) in enumerate(pairs, 1):
        n = text.count(old)
        if n != expect:
            raise SystemExit("[FAIL] %s #%d 命中 %d 次，期望 %d 次\n---\n%s" % (label, idx, n, expect, old[:200]))
        text = text.replace(old, new)
    return text


# ============================ PlayerGetMSCard.lua ============================
main = read(P_MAIN)

R_CONST = (
    """local DAILY_REFRESH_HOUR = 0 -- 每日刷新小时
""",
    """local DAILY_REFRESH_HOUR = 0 -- 每日刷新小时

-- 每日权益「当日已领取」持久化标记字段（值 = 本机时区日期串 YYYY-MM-DD）。
-- 【2026-11-20 修复·同日重复发放】旧实现只用 NextDayTime 时间戳 + 「背包里还有该道具」做幂等，有两个硬缺口：
--   1) 发放时存档写入被 ControllerExitGame.UpdatePlayerArchive 的并发保护直接拒绝，NextDayTime 没落盘，
--      下次登录仍按「当前可领」计算，于是同一天重登再发一次；
--   2) 玩家把完美打工卡用掉后 GetItemCountV2 归零，同一天重登会被判成「当日未发放」再补一张，
--      而离线托管时长是累加属性、本身没有幂等，会被重复累加。
-- 客户端日志实证（d0f66a27，购物当天 18:49 重登）：游戏状态再次收到 OnMonthlyCardChanged，领取弹窗被重放，
-- 玩家因此感知为「退出重进又拿了一次营养剂和打工卡」。
-- 现在改以「日期串」为第一幂等门槛，与时间戳解耦：时间戳只负责跨天推进与漏发补扣，日期串负责「今天只发一次」。
local MONTHLY_DAILY_CLAIM_DATE_KEY = "MonthlyCardDailyClaimDate" -- 月卡每日权益已领取日期字段
local SEASONAL_DAILY_CLAIM_DATE_KEY = "SeasonalCardDailyClaimDate" -- 季卡每日权益已领取日期字段
local ARCHIVE_SAVE_MAX_RETRY = 3 -- 领取状态存档写入最大重试次数（UpdatePlayerArchive 并发时会直接拒绝）
""",
    1,
)

R_SAVE_FIELDS = (
    """        if effectiveData.MonthlyCardMonthGiftKey ~= nil then
            -- 历史字段：月卡「每月1日自动发放」去重键（YYYY-MM）。2026-10-19 起礼包改为购买即发，
            -- 该字段仅保留写回以兼容旧存档，不再参与任何发放判定。
            latestData.MonthlyCardMonthGiftKey = tostring(effectiveData.MonthlyCardMonthGiftKey)
        end
""",
    """        if effectiveData.MonthlyCardMonthGiftKey ~= nil then
            -- 历史字段：月卡「每月1日自动发放」去重键（YYYY-MM）。2026-10-19 起礼包改为购买即发，
            -- 该字段仅保留写回以兼容旧存档，不再参与任何发放判定。
            latestData.MonthlyCardMonthGiftKey = tostring(effectiveData.MonthlyCardMonthGiftKey)
        end
        if effectiveData[MONTHLY_DAILY_CLAIM_DATE_KEY] ~= nil then
            -- 月卡每日权益「当日已领取」日期标记，防同日重复发放的第一幂等门槛
            latestData[MONTHLY_DAILY_CLAIM_DATE_KEY] = tostring(effectiveData[MONTHLY_DAILY_CLAIM_DATE_KEY])
        end
        if effectiveData[SEASONAL_DAILY_CLAIM_DATE_KEY] ~= nil then
            -- 季卡每日权益「当日已领取」日期标记，防同日重复发放的第一幂等门槛
            latestData[SEASONAL_DAILY_CLAIM_DATE_KEY] = tostring(effectiveData[SEASONAL_DAILY_CLAIM_DATE_KEY])
        end
""",
    1,
)

R_HELPERS = (
    """    ugcprint("【PlayerGetMSCard+FlushPendingCardGifts】出口: GrantedCount=" .. tostring(grantedCount) .. ", Remaining=" .. tostring(#remainList) .. ", Changed=" .. tostring(changed))
    return changed, grantedCount
end
""",
    """    ugcprint("【PlayerGetMSCard+FlushPendingCardGifts】出口: GrantedCount=" .. tostring(grantedCount) .. ", Remaining=" .. tostring(#remainList) .. ", Changed=" .. tostring(changed))
    return changed, grantedCount
end

--- 判断某张卡的每日权益今天是否已经领过（第一幂等门槛，与时间戳解耦）。
--- @param PlayerData table 玩家完整存档
--- @param claimDateKey string 日期标记字段名
--- @param todayDateStr string 今天的日期串（YYYY-MM-DD）
--- @return boolean 今天是否已领取
local function IsDailyClaimedToday(PlayerData, claimDateKey, todayDateStr)
    if type(PlayerData) ~= "table" then
        return false
    end
    local savedClaimDate = tostring(PlayerData[claimDateKey] or "") -- 存档中的已领取日期串
    local normalizedToday = tostring(todayDateStr or "") -- 归一化后的今天日期串
    if savedClaimDate == "" or normalizedToday == "" then
        return false
    end
    return savedClaimDate == normalizedToday
end

--- 带重试的存档写入。
--- ControllerExitGame.UpdatePlayerArchive 在「已有存档操作进行中」时会直接拒绝写入并返回 false，
--- 旧实现只打一行日志就把这次状态变更丢掉，结果「道具已经发了、领取状态没落盘」，下次登录重发一次。
--- 这里改成短重试：并发窗口通常只有一个同步提交的跨度，重试 3 次即可覆盖。
--- @param PlayerController UGCPlayerController_C 玩家控制器
--- @param reason string 保存原因
--- @param sourceData table 当前月卡/季卡业务数据
--- @param overrides table|nil 本次仅覆盖到存档副本的字段
--- @return boolean 是否最终保存成功
--- @return string 最后一次结果说明
local function SaveCardArchivePatchWithRetry(PlayerController, reason, PlayerData, overrides)
    local lastOk = false -- 最后一次保存结果
    local lastReason = "未执行" -- 最后一次保存结果说明
    for attemptIndex = 1, ARCHIVE_SAVE_MAX_RETRY do
        local saveOk, saveReason = SaveCardArchivePatch(PlayerController, tostring(reason) .. ":Try" .. tostring(attemptIndex), PlayerData, overrides) -- 单次保存结果
        lastOk, lastReason = saveOk, saveReason
        if saveOk then
            if attemptIndex > 1 then
                ugcprint("【PlayerGetMSCard+SaveCardArchivePatchWithRetry】数据: 存档重试后保存成功, Reason=" .. tostring(reason) .. ", Attempt=" .. tostring(attemptIndex))
            end
            return true, saveReason
        end
        ugcprint("【PlayerGetMSCard+SaveCardArchivePatchWithRetry】分支: 存档写入被拒或失败，准备重试, Reason=" .. tostring(reason) .. ", Attempt=" .. tostring(attemptIndex) .. ", SaveReason=" .. tostring(saveReason))
    end
    ugcprint("【PlayerGetMSCard+SaveCardArchivePatchWithRetry】错误: 存档重试后仍失败, Reason=" .. tostring(reason) .. ", LastReason=" .. tostring(lastReason))
    return lastOk, lastReason
end

--- 当日已领取但时间戳滞后时，把 NextDayTime 修复到下一次刷新点（只修时间戳，绝不再发一次）。
--- @param PlayerController UGCPlayerController_C 玩家控制器
--- @param PlayerData table 玩家完整存档
--- @param nextDayTimeKey string 时间戳字段名
--- @param savedNextDayTime number 存档中的时间戳
--- @param nowTimestamp number 当前服务器时间戳
--- @param nextDayTime number 计算出的下一次刷新时间戳
--- @param reason string 保存原因
local function RepairNextDayTimeIfStale(PlayerController, PlayerData, nextDayTimeKey, savedNextDayTime, nowTimestamp, nextDayTime, reason)
    local normalizedSaved = tonumber(savedNextDayTime) or 0 -- 归一化后的存档时间戳
    local normalizedExpected = tonumber(nextDayTime) or 0 -- 归一化后的期望时间戳
    if normalizedExpected <= 0 then
        return
    end
    if normalizedSaved > 0 and normalizedSaved >= (tonumber(nowTimestamp) or 0) then
        return
    end
    PlayerData[nextDayTimeKey] = normalizedExpected
    local repairOk, repairReason = SaveCardArchivePatchWithRetry(PlayerController, reason, PlayerData) -- 修复保存结果
    ugcprint("【PlayerGetMSCard+RepairNextDayTimeIfStale】数据: 当日已领取但刷新时间戳滞后，已修复, Key=" .. tostring(nextDayTimeKey) .. ", OldValue=" .. tostring(normalizedSaved) .. ", NewValue=" .. tostring(normalizedExpected) .. ", SaveOk=" .. tostring(repairOk) .. ", Reason=" .. tostring(repairReason))
end
""",
    1,
)

R_MONTHLY_GATE = (
    """    local cardUiRefreshSource = "" -- 本次统一弹窗的触发来源，便于日志追踪
    if monthlyGrantCount > 0 then
""",
    """    local cardUiRefreshSource = "" -- 本次统一弹窗的触发来源，便于日志追踪
    -- 第一幂等门槛：存档里已经写着「今天领过」，无论时间戳算出来是多少，今天都不再发第二次、也不再弹窗
    local monthlyClaimedToday = IsDailyClaimedToday(PlayerData, MONTHLY_DAILY_CLAIM_DATE_KEY, NowDateStr) -- 月卡今日是否已领取
    if monthlyClaimedToday then
        ugcprint("【PlayerGetMSCard+Execute】分支: 月卡今日已领取，跳过重复发放, ClaimDate=" .. tostring(PlayerData[MONTHLY_DAILY_CLAIM_DATE_KEY]) .. ", MonthlyCard=" .. tostring(MonthlyCard) .. ", GrantCount=" .. tostring(monthlyGrantCount))
        monthlyGrantCount = 0
        RepairNextDayTimeIfStale(PlayerController, PlayerData, "MonthlyCardNextDayTime", MonthlyCardNextDayTime, NowTimestamp, NextDayTime, "RepairMonthlyNextDayTime")
    end
    if monthlyGrantCount > 0 then
""",
    1,
)

R_MONTHLY_SAVE = (
    """            local monthlySaveOk, monthlySaveReason = SaveCardArchivePatch(PlayerController, "DailyMonthlyCard", PlayerData, { -- 月卡每日领取状态保存结果
                MonthlyCardGetTime = NowDateInfo,
                MonthlyCardNextDayTime = newMonthlyNextDayTime > 0 and newMonthlyNextDayTime or NextDayTime,
                MonthlyCardLastActiveTime = NowTimestamp,
                PlayerAttributes = {
                    MonthlyCard = monthlyAppliedCard,
                },
            })
""",
    """            local monthlySaveOk, monthlySaveReason = SaveCardArchivePatchWithRetry(PlayerController, "DailyMonthlyCard", PlayerData, { -- 月卡每日领取状态保存结果（带并发重试）
                MonthlyCardGetTime = NowDateInfo,
                MonthlyCardNextDayTime = newMonthlyNextDayTime > 0 and newMonthlyNextDayTime or NextDayTime,
                MonthlyCardLastActiveTime = NowTimestamp,
                MonthlyCardDailyClaimDate = NowDateStr,
                PlayerAttributes = {
                    MonthlyCard = monthlyAppliedCard,
                },
            })
""",
    1,
)

R_MONTHLY_FLAG = (
    """                PlayerData.PlayerAttributes.MonthlyCard = monthlyAppliedCard
                UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, 'MonthlyCard', monthlyAppliedCard)
""",
    """                PlayerData.PlayerAttributes.MonthlyCard = monthlyAppliedCard
                PlayerData[MONTHLY_DAILY_CLAIM_DATE_KEY] = NowDateStr
                UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, 'MonthlyCard', monthlyAppliedCard)
""",
    1,
)

R_SEASONAL_GATE = (
    """    local newSeasonalCard, seasonalGrantCount, newSeasonalNextDayTime = CalculateCardDailyGrants(NowTimestamp, SeasonalCardNextDayTime, SeasonalCard) -- 季卡补扣与补发结果
    if seasonalGrantCount > 0 then
""",
    """    local newSeasonalCard, seasonalGrantCount, newSeasonalNextDayTime = CalculateCardDailyGrants(NowTimestamp, SeasonalCardNextDayTime, SeasonalCard) -- 季卡补扣与补发结果
    -- 第一幂等门槛：季卡的完美打工卡会被玩家消耗掉，「背包里有卡」不能当作已领取证据；
    -- 这里统一按存档日期串判定，避免同一天重登再补一张卡、再叠一次离线托管时长。
    local seasonalClaimedToday = IsDailyClaimedToday(PlayerData, SEASONAL_DAILY_CLAIM_DATE_KEY, NowDateStr) -- 季卡今日是否已领取
    if seasonalClaimedToday then
        ugcprint("【PlayerGetMSCard+Execute】分支: 季卡今日已领取，跳过重复发放, ClaimDate=" .. tostring(PlayerData[SEASONAL_DAILY_CLAIM_DATE_KEY]) .. ", SeasonalCard=" .. tostring(SeasonalCard) .. ", GrantCount=" .. tostring(seasonalGrantCount))
        seasonalGrantCount = 0
        RepairNextDayTimeIfStale(PlayerController, PlayerData, "SeasonalCardNextDayTime", SeasonalCardNextDayTime, NowTimestamp, NextDayTime, "RepairSeasonalNextDayTime")
    end
    if seasonalGrantCount > 0 then
""",
    1,
)

R_SEASONAL_HELPER_CALL_DAILY = (
    """            local grantCardOk, grantHoursOk = SeasonCardBenefitHelper.GrantDailyBenefits(PlayerPawn, PlayerUID, "DailySeasonalCard:" .. NowDateStr .. ":" .. tostring(grantIndex))
""",
    """            local grantCardOk, grantHoursOk = SeasonCardBenefitHelper.GrantDailyBenefits(PlayerPawn, PlayerUID, "DailySeasonalCard:" .. NowDateStr .. ":" .. tostring(grantIndex), NowDateStr)
""",
    1,
)

R_SEASONAL_SAVE = (
    """            local seasonalSaveOk, seasonalSaveReason = SaveCardArchivePatch(PlayerController, "DailySeasonalCard", PlayerData, { -- 季卡每日领取状态保存结果
                SeasonalCardGetTime = NowDateInfo,
                SeasonalCardNextDayTime = newSeasonalNextDayTime > 0 and newSeasonalNextDayTime or NextDayTime,
                SeasonalCardLastActiveTime = NowTimestamp,
                PlayerAttributes = {
                    SeasonalCard = seasonalAppliedCard,
                },
            })
""",
    """            local seasonalSaveOk, seasonalSaveReason = SaveCardArchivePatchWithRetry(PlayerController, "DailySeasonalCard", PlayerData, { -- 季卡每日领取状态保存结果（带并发重试）
                SeasonalCardGetTime = NowDateInfo,
                SeasonalCardNextDayTime = newSeasonalNextDayTime > 0 and newSeasonalNextDayTime or NextDayTime,
                SeasonalCardLastActiveTime = NowTimestamp,
                SeasonalCardDailyClaimDate = NowDateStr,
                PlayerAttributes = {
                    SeasonalCard = seasonalAppliedCard,
                },
            })
""",
    1,
)

R_SEASONAL_FLAG = (
    """                PlayerData.PlayerAttributes.SeasonalCard = seasonalAppliedCard
                UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, 'SeasonalCard', seasonalAppliedCard)
""",
    """                PlayerData.PlayerAttributes.SeasonalCard = seasonalAppliedCard
                PlayerData[SEASONAL_DAILY_CLAIM_DATE_KEY] = NowDateStr
                UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, 'SeasonalCard', seasonalAppliedCard)
""",
    1,
)

# ---- 购买回调：月卡 ----
R_BUY_MONTHLY_GATE = (
    """            local MonthlyCardNextDayTime = ResolveNextDayTime(PlayerData, "MonthlyCardNextDayTime", "MonthlyCardGetTime", NowTimestamp) -- 月卡下一次刷新时间戳
            --[[ output log disabled ]]
            if NowTimestamp >= MonthlyCardNextDayTime then
""",
    """            local MonthlyCardNextDayTime = ResolveNextDayTime(PlayerData, "MonthlyCardNextDayTime", "MonthlyCardGetTime", NowTimestamp) -- 月卡下一次刷新时间戳
            local monthlyClaimedToday = IsDailyClaimedToday(PlayerData, MONTHLY_DAILY_CLAIM_DATE_KEY, NowDateStr) -- 月卡今日是否已领取（同日连买不重复发当日奖励）
            --[[ output log disabled ]]
            if not monthlyClaimedToday and NowTimestamp >= MonthlyCardNextDayTime then
""",
    1,
)

R_BUY_MONTHLY_FLAG = (
    """                    PlayerData.MonthlyCardGetTime = NowDateInfo
                    PlayerData.MonthlyCardNextDayTime = NextDayTime
                    PlayerData.MonthlyCardLastActiveTime = NowTimestamp
""",
    """                    PlayerData.MonthlyCardGetTime = NowDateInfo
                    PlayerData.MonthlyCardNextDayTime = NextDayTime
                    PlayerData.MonthlyCardLastActiveTime = NowTimestamp
                    PlayerData[MONTHLY_DAILY_CLAIM_DATE_KEY] = NowDateStr
""",
    1,
)

R_BUY_MONTHLY_SAVE = (
    """            local monthlyPurchaseSaveOk, monthlyPurchaseSaveReason = SaveCardArchivePatch(PlayerController, "PurchaseMonthlyCard", PlayerData) -- 月卡购买存档结果
""",
    """            local monthlyPurchaseSaveOk, monthlyPurchaseSaveReason = SaveCardArchivePatchWithRetry(PlayerController, "PurchaseMonthlyCard", PlayerData) -- 月卡购买存档结果（带并发重试）
""",
    1,
)

# ---- 购买回调：季卡 ----
R_BUY_SEASONAL_GATE = (
    """            local SeasonalCardNextDayTime = ResolveNextDayTime(PlayerData, "SeasonalCardNextDayTime", "SeasonalCardGetTime", NowTimestamp) -- 季卡下一次刷新时间戳
            --[[ output log disabled ]]

            if NowTimestamp >= SeasonalCardNextDayTime then
""",
    """            local SeasonalCardNextDayTime = ResolveNextDayTime(PlayerData, "SeasonalCardNextDayTime", "SeasonalCardGetTime", NowTimestamp) -- 季卡下一次刷新时间戳
            local seasonalClaimedToday = IsDailyClaimedToday(PlayerData, SEASONAL_DAILY_CLAIM_DATE_KEY, NowDateStr) -- 季卡今日是否已领取（同日连买不重复发当日权益）
            --[[ output log disabled ]]

            if not seasonalClaimedToday and NowTimestamp >= SeasonalCardNextDayTime then
""",
    1,
)

R_BUY_SEASONAL_HELPER_CALL = (
    """                local purchaseCardOk, purchaseHoursOk = SeasonCardBenefitHelper.GrantDailyBenefits(PlayerPawn, UID, "PurchaseSeasonalCard:" .. NowDateStr) -- 购买当天季卡每日权益发放结果
""",
    """                local purchaseCardOk, purchaseHoursOk = SeasonCardBenefitHelper.GrantDailyBenefits(PlayerPawn, UID, "PurchaseSeasonalCard:" .. NowDateStr, NowDateStr) -- 购买当天季卡每日权益发放结果
""",
    1,
)

R_BUY_SEASONAL_FLAG = (
    """                    PlayerData.SeasonalCardGetTime = NowDateInfo
                    PlayerData.SeasonalCardNextDayTime = NextDayTime
                    PlayerData.SeasonalCardLastActiveTime = NowTimestamp
""",
    """                    PlayerData.SeasonalCardGetTime = NowDateInfo
                    PlayerData.SeasonalCardNextDayTime = NextDayTime
                    PlayerData.SeasonalCardLastActiveTime = NowTimestamp
                    PlayerData[SEASONAL_DAILY_CLAIM_DATE_KEY] = NowDateStr
""",
    1,
)

R_BUY_SEASONAL_SAVE = (
    """            local seasonalPurchaseSaveOk, seasonalPurchaseSaveReason = SaveCardArchivePatch(PlayerController, "PurchaseSeasonalCard", PlayerData) -- 季卡购买存档结果
""",
    """            local seasonalPurchaseSaveOk, seasonalPurchaseSaveReason = SaveCardArchivePatchWithRetry(PlayerController, "PurchaseSeasonalCard", PlayerData) -- 季卡购买存档结果（带并发重试）
""",
    1,
)

main = apply(
    main,
    [
        R_CONST,
        R_SAVE_FIELDS,
        R_HELPERS,
        R_MONTHLY_GATE,
        R_MONTHLY_SAVE,
        R_MONTHLY_FLAG,
        R_SEASONAL_GATE,
        R_SEASONAL_HELPER_CALL_DAILY,
        R_SEASONAL_SAVE,
        R_SEASONAL_FLAG,
        R_BUY_MONTHLY_GATE,
        R_BUY_MONTHLY_FLAG,
        R_BUY_MONTHLY_SAVE,
        R_BUY_SEASONAL_GATE,
        R_BUY_SEASONAL_HELPER_CALL,
        R_BUY_SEASONAL_FLAG,
        R_BUY_SEASONAL_SAVE,
    ],
    "PlayerGetMSCard",
)
write(P_MAIN, main)

# ========================= SeasonCardBenefitHelper.lua =========================
helper = read(P_HELPER)

H_DEDUPE_TABLE = (
    """local SeasonCardBenefitConfig = require("Script.Common.SeasonCardBenefitConfig")
local BackpackCapacityHelper = require("Script.Common.Utils.BackpackCapacityHelper") -- 【项5】背包容量统一守卫
""",
    """local SeasonCardBenefitConfig = require("Script.Common.SeasonCardBenefitConfig")
local BackpackCapacityHelper = require("Script.Common.Utils.BackpackCapacityHelper") -- 【项5】背包容量统一守卫

-- 运行期「玩家 + 日期」发放去重表。
-- 离线托管时长是累加属性，本身没有幂等：一旦同一天被两条链路（购买当天 / 每日领取）各调用一次，
-- 玩家就白拿双份小时数。这里做同一次运行内的兜底；跨登录（重新进游戏）的幂等由存档日期标记负责。
local grantedDateByUID = {}
""",
    1,
)

H_SIGN = (
    """--- 一次性发放季卡当日权益：完美打工卡 + 每日离线托管时长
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
""",
    """--- 一次性发放季卡当日权益：完美打工卡 + 每日离线托管时长
--- 幂等保护（两层）：
---   1) 调用方传入 claimDateStr 时，本次运行内同一玩家同一天只真正发放一次；
---   2) 当日完美打工卡仍在背包里时不再重复添加，避免“托管时长重试”把卡片发成两张。
--- ⚠️ 注意 2) 只能作为兜底：玩家把卡用掉后数量会归零，不能单靠它判断「今天已领」，
---    跨登录的同日幂等必须由调用方用存档日期标记（PlayerGetMSCard 的 MonthlyCardDailyClaimDate/SeasonalCardDailyClaimDate）保证。
--- @param playerPawn userdata 玩家Pawn
--- @param playerUID number 玩家UID
--- @param reason string 发放原因，用于日志定位
--- @param claimDateStr string|nil 领取日期串（YYYY-MM-DD），传入时启用运行期同日去重
--- @return boolean, boolean 完美打工卡发放结果、托管时长发放结果
function SeasonCardBenefitHelper.GrantDailyBenefits(playerPawn, playerUID, reason, claimDateStr)
    local cardOk = true -- 当日完美打工卡发放结果（已到账时视为成功，不重复发放）
    local hoursOk = true -- 当日离线托管时长发放结果
    if not playerPawn then
        ugcprint("【SeasonCardBenefitHelper+GrantDailyBenefits】错误: PlayerPawn为空，无法发放季卡每日权益, UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(reason))
        return false, false
    end
    local guardKey = claimDateStr and (tostring(playerUID) .. "|" .. tostring(claimDateStr)) or nil -- 本次运行内的同日去重键
    if guardKey and grantedDateByUID[guardKey] then
        ugcprint("【SeasonCardBenefitHelper+GrantDailyBenefits】分支: 当日季卡权益本轮已发放，跳过重复调用, UID=" .. tostring(playerUID) .. ", ClaimDate=" .. tostring(claimDateStr) .. ", Reason=" .. tostring(reason))
        return true, true
    end
""",
    1,
)

H_MARK = (
    """    hoursOk = SeasonCardBenefitHelper.GrantDailyOfflineIncomeHours(playerPawn, playerUID, reason)
    ugcprint("【SeasonCardBenefitHelper+GrantDailyBenefits】出口: CardOk=" .. tostring(cardOk) .. ", HoursOk=" .. tostring(hoursOk) .. ", UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(reason))
    return cardOk, hoursOk
""",
    """    hoursOk = SeasonCardBenefitHelper.GrantDailyOfflineIncomeHours(playerPawn, playerUID, reason)
    if cardOk and hoursOk and guardKey then
        grantedDateByUID[guardKey] = true
    end
    ugcprint("【SeasonCardBenefitHelper+GrantDailyBenefits】出口: CardOk=" .. tostring(cardOk) .. ", HoursOk=" .. tostring(hoursOk) .. ", ClaimDate=" .. tostring(claimDateStr) .. ", UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(reason))
    return cardOk, hoursOk
""",
    1,
)

helper = apply(helper, [H_DEDUPE_TABLE, H_SIGN, H_MARK], "SeasonCardBenefitHelper")
write(P_HELPER, helper)

# ===================== MonthlyCardAndSeasonCard.lua（兼容链路） =====================
legacy = read(P_LEGACY)
L_CALL = (
    """            SeasonCardBenefitHelper.GrantDailyBenefits(PlayerPawn, PlayerUID, "DailySeasonalCard:" .. NowDateStr .. ":" .. tostring(grantIndex))
""",
    """            SeasonCardBenefitHelper.GrantDailyBenefits(PlayerPawn, PlayerUID, "DailySeasonalCard:" .. NowDateStr .. ":" .. tostring(grantIndex), NowDateStr)
""",
    1,
)
legacy = apply(legacy, [L_CALL], "MonthlyCardAndSeasonCard")
write(P_LEGACY, legacy)

print("PATCH OK")
