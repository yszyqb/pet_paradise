local MonthlyCardAndSeasonCard = {
    -- 可配置参数定义，参数将显示在Action配置面板
    -- 例：
    -- MyIntParameter = 0
    PlayerKey = 0,
}

local TimeUtils = require("Script.Common.Utils.TimeUtils")

local function GetCurrentDateInfo()
    -- 从时间戳通过数学公式计算UTC年/月/日
    local nowTimeStamp = TimeUtils.GetCurrentTimeSec()
    local z = math.floor(nowTimeStamp / 86400) + 719468  -- 从0000-03-01起的天数
    local era = math.floor(z / 146097)
    local doe = z - era * 146097  -- 纪元内天数 [0, 146096]
    local yoe = math.floor((doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365)
    local y = yoe + era * 400
    local doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100))  -- 年内天数 [0, 365]
    local mp = math.floor((5 * doy + 2) / 153)  -- 月偏移 [0, 11]
    local day = doy - math.floor((153 * mp + 2) / 5) + 1  -- 日 [1, 31]
    local month = mp + (mp < 10 and 3 or -9)  -- 月 [1, 12]
    local year = y + (month <= 2 and 1 or 0)  -- 年
    local dateInfo = { year = year, month = month, day = day }
    local dateStr = string.format("%04d-%02d-%02d", year, month, day)
    return dateInfo, dateStr
end
--[[
    ========== 每日登录时由触发器调用 ==========
    作用：
    1. 判断是否跨天
    2. 如果跨天，扣除月卡/季卡天数（扣除 DaysPassed 天）
    3. 扣除后，给玩家发放奖励物品
]]
function MonthlyCardAndSeasonCard:Execute(...)
    -- 获取玩家相关信息
    --[[ output log disabled ]]
    local PlayerController = UGCGameSystem.GetPlayerControllerByPlayerKey(self.PlayerKey)
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerKey(self.PlayerKey)
    local PlayerUID = UGCGameSystem.GetUIDByPlayerKey(self.PlayerKey)
    local PlayerData = UGCPlayerStateSystem.GetPlayerArchiveData(PlayerUID)
    local NowDateInfo, NowDateStr = GetCurrentDateInfo()
    local MonthlyCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, 'MonthlyCard')
    -- 获取月卡/季卡上次领取时间（独立字段，互不影响）
    local MonthlyCardGetTime = PlayerData.MonthlyCardGetTime or { year = 0, month = 0, day = 0 }
    local SavedMonthlyDateStr = string.format("%04d-%02d-%02d", MonthlyCardGetTime.year, MonthlyCardGetTime
        .month, MonthlyCardGetTime.day)
    if NowDateInfo.day == 1 and SavedMonthlyDateStr ~= NowDateStr and MonthlyCard > 0 then
        UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310009, 1)
        MonthlyCard = MonthlyCard - 1 -- 今天已消耗1天
        PlayerData.MonthlyCardGetTime = NowDateInfo
        UnrealNetwork.CallUnrealRPC(PlayerController, self, "OnMonthlyCardChanged", MonthlyCard)
    end
    local SeasonalCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, 'SeasonalCard')
    local SeasonalCardGetTime = PlayerData.SeasonalCardGetTime or { year = 0, month = 0, day = 0 }
    local SavedSeasonalDateStr = string.format("%04d-%02d-%02d", SeasonalCardGetTime.year, SeasonalCardGetTime
        .month, SeasonalCardGetTime.day)
    if SavedSeasonalDateStr ~= NowDateStr and SeasonalCard > 0 then
        UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310013, 1)
        SeasonalCard = SeasonalCard - 1 -- 今天已消耗1天
        PlayerData.SeasonalCardGetTime = NowDateInfo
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
