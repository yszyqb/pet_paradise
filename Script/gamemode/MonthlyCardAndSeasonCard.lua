local MonthlyCardAndSeasonCard = {
    -- 可配置参数定义，参数将显示在Action配置面板
    -- 例：
    -- MyIntParameter = 0
    PlayerKey = 0,
}

local TimeUtils = require("Script.Common.Utils.TimeUtils")
-- 季卡权益统一发放入口：每日完美打工卡与离线托管时长
local SeasonCardBenefitHelper = require("Script.Common.Utils.SeasonCardBenefitHelper")
-- 与签到模板一致的每日刷新小时：当前模板实际按本机时区 0 点计算
local DAILY_REFRESH_HOUR = 0

local function GetCurrentDateInfo()
    -- 与 GetNextDayTime 统一使用本机时区口径，避免领取日期比 NextDayTime 早一天
    local nowTimeStamp = TimeUtils.GetCurrentTimeSec()
    local localDate = os.date("*t", nowTimeStamp) -- 本机时区日期结构
    local year = tonumber(localDate.year) or 0 -- 本机时区年份
    local month = tonumber(localDate.month) or 0 -- 本机时区月份
    local day = tonumber(localDate.day) or 0 -- 本机时区日期
    local dateInfo = { year = year, month = month, day = day }
    local dateStr = string.format("%04d-%02d-%02d", year, month, day)
    return dateInfo, dateStr
end

--- 按签到模板口径计算“下一次每日刷新时间戳”。
--- @param timestamp number 作为基准的服务器时间戳
--- @return number nextDayTime 下一次每日刷新时间戳
local function GetNextDayTime(timestamp)
    local normalizedTimestamp = tonumber(timestamp) or 0
    if normalizedTimestamp <= 0 then
        return 0
    end
    local currentDate = os.date("*t", normalizedTimestamp)
    local todayStart = os.time({
        year = currentDate.year,
        month = currentDate.month,
        day = currentDate.day,
        hour = DAILY_REFRESH_HOUR,
        min = 0,
        sec = 0,
    })
    if not todayStart then
        return 0
    end
    return todayStart + 24 * 60 * 60
end

--- 兼容旧存档：把旧的“上次领取日期”迁移为下一次每日刷新时间戳。
--- @param savedDate table|nil 旧字段中的上次领取日期结构
--- @param nowTimestamp number 当前服务器时间戳
--- @return number nextDayTime 迁移后的下一次刷新时间戳；无法迁移时为 0
local function MigrateLegacyDateToNextDayTime(savedDate, nowTimestamp)
    if type(savedDate) ~= "table" then
        return 0
    end
    local year = tonumber(savedDate.year) or 0
    local month = tonumber(savedDate.month) or 0
    local day = tonumber(savedDate.day) or 0
    if year <= 0 or month <= 0 or day <= 0 then
        return 0
    end
    local savedDayStart = os.time({ year = year, month = month, day = day, hour = DAILY_REFRESH_HOUR, min = 0, sec = 0 })
    if not savedDayStart then
        return 0
    end
    local savedNextDayTime = savedDayStart + 24 * 60 * 60
    if savedNextDayTime > (tonumber(nowTimestamp) or 0) then
        return savedNextDayTime
    end
    return 0
end

--- 解析季卡的下一次每日刷新时间戳，优先使用新字段并兼容旧日期字段。
--- @param playerData table 玩家完整存档
--- @param nowTimestamp number 当前服务器时间戳
--- @return number nextDayTime 下一次每日刷新时间戳
local function ResolveSeasonalCardNextDayTime(playerData, nowTimestamp)
    local savedNextDayTime = tonumber(playerData.SeasonalCardNextDayTime) or 0
    if savedNextDayTime > 0 then
        return savedNextDayTime
    end
    return MigrateLegacyDateToNextDayTime(playerData.SeasonalCardGetTime, nowTimestamp)
end

--- 计算季卡本次应补扣的天数与下一次刷新时间戳。
--- @param nowTimestamp number 当前服务器时间戳
--- @param nextDayTime number 存档中的下一次刷新时间戳
--- @param remainingDays number 当前季卡剩余天数
--- @return number newRemainingDays 补扣后的剩余天数
--- @return number grantCount 本次应补发的每日权益次数
--- @return number newNextDayTime 补扣后的下一次刷新时间戳
local function CalculateSeasonalCardDailyGrants(nowTimestamp, nextDayTime, remainingDays)
    local normalizedNow = tonumber(nowTimestamp) or 0
    local normalizedNextDayTime = tonumber(nextDayTime) or 0
    local normalizedRemainingDays = math.max(math.floor(tonumber(remainingDays) or 0), 0)
    if normalizedNow <= 0 or normalizedRemainingDays <= 0 or normalizedNow < normalizedNextDayTime then
        return normalizedRemainingDays, 0, normalizedNextDayTime
    end
    if normalizedNextDayTime <= 0 then
        return normalizedRemainingDays - 1, 1, 0
    end
    local grantCount = 0
    while normalizedNow >= normalizedNextDayTime and normalizedRemainingDays > 0 do
        normalizedRemainingDays = normalizedRemainingDays - 1
        grantCount = grantCount + 1
        normalizedNextDayTime = normalizedNextDayTime + 24 * 60 * 60
    end
    return normalizedRemainingDays, grantCount, normalizedNextDayTime
end
--[[
    ========== 每日登录时由触发器调用 ==========
    作用：
    1. 判断是否跨天
    2. 如果跨天，扣除月卡/季卡天数（扣除 DaysPassed 天）
    3. 扣除后，给玩家发放奖励物品
]]
--- 归一化月卡/季卡读取到的存档根表。
--- PIE 下 GetPlayerArchiveData 可能原样返回 {uid={seq={业务键}}} 或 {seq={业务键}}，
--- 也可能因接口抖动返回 nil；直接索引会抛错，嵌套形态下还会把季卡字段写到外壳层污染结构。
--- 逐层下钻：当前层无 PetData、恰好一个键、键为纯数字、值是 table 时下钻，最多 3 层。
--- @param rawPlayerData any 存档接口原样返回值
--- @return table 可读写的业务表；无法判定时返回空表（不持久化，但不崩溃）
local function ResolveMonthlyCardArchiveRoot(rawPlayerData)
    if type(rawPlayerData) ~= "table" then
        return {}
    end
    local current = rawPlayerData -- 当前层
    for depth = 1, 3 do
        if current.PetData ~= nil then
            break
        end
        local keyCount = 0 -- 当前层键数量
        local onlyKey = nil -- 当前层唯一的键
        local onlyValue = nil -- 唯一键对应的值
        for key, value in pairs(current) do
            keyCount = keyCount + 1
            onlyKey = key
            onlyValue = value
        end
        if keyCount ~= 1 or type(onlyValue) ~= "table" or not tostring(onlyKey):match("^%d+$") then
            break
        end
        current = onlyValue
    end
    return current
end

function MonthlyCardAndSeasonCard:Execute(...)
    -- 获取玩家相关信息
    --[[ output log disabled ]]
    local PlayerController = UGCGameSystem.GetPlayerControllerByPlayerKey(self.PlayerKey)
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerKey(self.PlayerKey)
    local PlayerUID = UGCGameSystem.GetUIDByPlayerKey(self.PlayerKey)
    local PlayerData = UGCPlayerStateSystem.GetPlayerArchiveData(PlayerUID)
    -- 读档可能返回 nil（接口抖动）或 PIE 下的嵌套档 {uid={seq={业务键}}}；
    -- 直接索引会在 :142 抛 nil 索引错误，嵌套档下还会把季卡字段写到外壳层造成结构污染。
    PlayerData = ResolveMonthlyCardArchiveRoot(PlayerData)
    local NowTimestamp = TimeUtils.GetCurrentTimeSec()
    local NowDateInfo, NowDateStr = GetCurrentDateInfo()
    local NextDayTime = GetNextDayTime(NowTimestamp)
    -- 月卡每日奖励与天数扣减统一由 PlayerGetMSCard 处理，本触发器不再重复扣减。
    -- 旧实现存在两个缺陷：条件写成 NowDateInfo.day == 1 导致每月只发一次；与 PlayerGetMSCard 同日各扣 1 天，使月卡实际持续时间减半。
    -- 2026-09-17：季卡每日权益与天数扣减同样已迁移到 PlayerGetMSCard:Execute。
    -- 本脚本在当前关卡未挂入动作表（全量日志 0 次 Execute），保留仅为兼容；
    -- 若将来启用本 Action，两处通过 SeasonalCardNextDayTime 互斥，不会重复发放与重复扣天。
    ugcprint("【MonthlyCardAndSeasonCard+Execute】分支: 月卡每日权益交由 PlayerGetMSCard 处理, UID=" .. tostring(PlayerUID) .. ", NowDate=" .. tostring(NowDateStr))
    local SeasonalCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, 'SeasonalCard')
    local SeasonalCardNextDayTime = ResolveSeasonalCardNextDayTime(PlayerData, NowTimestamp)
    local newSeasonalCard, seasonalGrantCount, newSeasonalNextDayTime = CalculateSeasonalCardDailyGrants(NowTimestamp, SeasonalCardNextDayTime, SeasonalCard)
    if seasonalGrantCount > 0 then
        for grantIndex = 1, seasonalGrantCount do
            SeasonCardBenefitHelper.GrantDailyBenefits(PlayerPawn, PlayerUID, "DailySeasonalCard:" .. NowDateStr .. ":" .. tostring(grantIndex), NowDateStr .. ":" .. tostring(grantIndex))
        end
        SeasonalCard = newSeasonalCard -- 补扣后的季卡剩余天数
        PlayerData.SeasonalCardGetTime = NowDateInfo
        PlayerData.SeasonalCardNextDayTime = newSeasonalNextDayTime > 0 and newSeasonalNextDayTime or NextDayTime
        PlayerData.SeasonalCardLastActiveTime = NowTimestamp
        UnrealNetwork.CallUnrealRPC(PlayerController, self, "OnSeasonalCardChanged", SeasonalCard)
    end
    return true
end

--[[
-- 需要勾选Action的EnableTick，才会执行Update
-- 触发器激活后，将在每个tick执行Action的Update，直到self.bEnableActionTick为false
function MonthlyCardAndSeasonCard:Update(DeltaSeconds)

end
]]

return MonthlyCardAndSeasonCard
