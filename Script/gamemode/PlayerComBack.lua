local PlayerComBack = {
    PlayerKey = 0,
}

local TimeUtils = require("Script.Common.Utils.TimeUtils")

-- 计算两个日期字符串之间的天数差
-- @param dateStr1 string 格式 "YYYY-MM-DD"
-- @param dateStr2 string 格式 "YYYY-MM-DD"
-- @return number 天数差
local function DaysBetween(dateStr1, dateStr2)
    local y1, m1, d1 = string.match(dateStr1, "(%d+)-(%d+)-(%d+)")
    local y2, m2, d2 = string.match(dateStr2, "(%d+)-(%d+)-(%d+)")
    -- 将日期转换为时间戳（使用 os.time）
    local t1 = os.time({ year = tonumber(y1), month = tonumber(m1), day = tonumber(d1) })
    local t2 = os.time({ year = tonumber(y2), month = tonumber(m2), day = tonumber(d2) })
    -- 返回天数差（绝对值）
    return math.floor(math.abs(t2 - t1) / (24 * 60 * 60))
end

-- 触发器激活时，将执行Action的Execute
function PlayerComBack:Execute(...)
    local PlayerController = UGCGameSystem.GetPlayerControllerByPlayerKey(self.PlayerKey)
    local PlayerKey = self.PlayerKey
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerKey(PlayerKey)
    local PlayerUID = UGCGameSystem.GetUIDByPlayerKey(PlayerKey)
    local PlayerData = UGCPlayerStateSystem.GetPlayerArchiveData(PlayerUID)
    local NowTime = TimeUtils.GetCurrentTimeSec()
    local NowDateStr = os.date("%Y-%m-%d", NowTime)

    -- ========== 1. 首次登录：记录登录时间 ==========
    if not PlayerData.LoadTime then
        PlayerData.LoadTime = NowDateStr
        UGCPlayerStateSystem.SavePlayerArchiveData(PlayerUID, PlayerData)
        ugcprint("首次登录，记录登录时间：" .. NowDateStr)
        return true
    end

    -- ========== 2. 计算离线天数 ==========
    local DaysOffline = DaysBetween(PlayerData.LoadTime, NowDateStr)
    ugcprint("离线天数：" .. DaysOffline .. " 天")

    -- ========== 3. 离线>=7天，发放回归礼包 ==========
    if DaysOffline >= 7 then
        ugcprint("离线超过7天，发放回归礼包！")
        -- 打工翻倍卡 5张
        UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310012, 5)
        -- 托管卡 3张
        UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310005, 3)
        -- 经验卡 1张（使用后给5000经验）
        UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310007, 1)
        ugcprint("回归礼包已发放：翻倍卡5张 + 托管卡3张 + 经验卡1张")
    end

    -- ========== 4. 每次登录都更新登录时间 ==========
    PlayerData.LoadTime = NowDateStr
    UGCPlayerStateSystem.SavePlayerArchiveData(PlayerUID, PlayerData)

    return true
end

--[[
-- 需要勾选Action的EnableTick，才会执行Update
-- 触发器激活后，将在每个tick执行Action的Update，直到self.bEnableActionTick为false
function PlayerComBack:Update(DeltaSeconds)

end
]]

return PlayerComBack
