local PlayerComBack = {
    PlayerKey = 0,
}

local TimeUtils = require("Script.Common.Utils.TimeUtils")
local BackpackCapacityHelper = require("Script.Common.Utils.BackpackCapacityHelper") -- 【项5】背包容量统一守卫
local ControllerExitGame = require("Script.gamemode.ControllerExitGame") -- 玩家存档串行更新入口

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
    local PlayerController = UGCGameSystem.GetPlayerControllerByPlayerKey(self.PlayerKey) -- 当前登录玩家控制器
    local PlayerKey = self.PlayerKey -- 模式事件传入的玩家Key
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerKey(PlayerKey) -- 当前登录玩家Pawn
    local hasAuthority = PlayerController and PlayerController:HasAuthority() or false -- 当前是否为服务端权威控制器
    local NowTime = TimeUtils.GetCurrentTimeSec() -- 当前服务器时间戳
    local NowDateStr = os.date("%Y-%m-%d", NowTime) -- 当前服务器日期字符串
    local DaysOffline = 0 -- 本次登录计算出的离线天数
    local shouldGrantReward = false -- 存档成功后是否发放回归礼包
    ugcprint("【PlayerComBack+Execute】入口: self=" .. tostring(self) .. ", PlayerKey=" .. tostring(PlayerKey) .. ", PlayerController=" .. tostring(PlayerController) .. ", PlayerPawn=" .. tostring(PlayerPawn) .. ", HasAuthority=" .. tostring(hasAuthority))
    if not PlayerController or not PlayerPawn or not hasAuthority or NowTime <= 0 then
        ugcprint("【PlayerComBack+Execute】错误: 玩家对象、服务端权限或服务器时间无效")
        ugcprint("【PlayerComBack+Execute】出口: executeSucceeded=false")
        return false
    end

    -- 【项5】回归礼包前置容量拦截：背包满时提示并跳过本次登录日期更新，下次登录可重新判定发放
    local rewardBlocked, rewardTip = BackpackCapacityHelper.CheckGrantBlocked(PlayerPawn, 8310012)
    if rewardBlocked then
        ugcprint("【PlayerComBack+Execute】分支: 背包已满，本次跳过回归礼包与登录日期更新")
        BackpackCapacityHelper.NotifyTip(PlayerController, rewardTip)
        ugcprint("【PlayerComBack+Execute】出口: executeSucceeded=true(礼包延后)")
        return true
    end
    local updateOk, updateReason = ControllerExitGame.UpdatePlayerArchive(PlayerController, "PlayerComBackLogin", function(PlayerData, PlayerUID) -- 回归登录日期存档更新结果与原因
        local previousLoadTime = type(PlayerData.LoadTime) == "string" and PlayerData.LoadTime or nil -- 上次登录日期字符串
        if previousLoadTime then
            DaysOffline = DaysBetween(previousLoadTime, NowDateStr)
            shouldGrantReward = DaysOffline >= 7
        end
        PlayerData.LoadTime = NowDateStr
        ugcprint("【PlayerComBack+Execute】关键数据: UID=" .. tostring(PlayerUID) .. ", previousLoadTime=" .. tostring(previousLoadTime) .. ", NowDateStr=" .. tostring(NowDateStr) .. ", DaysOffline=" .. tostring(DaysOffline) .. ", shouldGrantReward=" .. tostring(shouldGrantReward))
        return true
    end)
    if not updateOk then
        ugcprint("【PlayerComBack+Execute】错误: 登录日期存档更新失败, reason=" .. tostring(updateReason))
        ugcprint("【PlayerComBack+Execute】出口: executeSucceeded=false")
        return false
    end
    if shouldGrantReward then
        BackpackCapacityHelper.TryAddItem(PlayerPawn, 8310012, 5, "PlayerComBack.Reward") -- 【项5】
        BackpackCapacityHelper.TryAddItem(PlayerPawn, 8310005, 3, "PlayerComBack.Reward") -- 【项5】
        BackpackCapacityHelper.TryAddItem(PlayerPawn, 8310007, 1, "PlayerComBack.Reward") -- 【项5】
        ugcprint("【PlayerComBack+Execute】分支: 回归礼包发放调用完成, DaysOffline=" .. tostring(DaysOffline))
    else
        ugcprint("【PlayerComBack+Execute】分支: 未达到回归礼包条件, DaysOffline=" .. tostring(DaysOffline))
    end
    ugcprint("【PlayerComBack+Execute】出口: executeSucceeded=true")
    return true
end

--[[
-- 需要勾选Action的EnableTick，才会执行Update
-- 触发器激活后，将在每个tick执行Action的Update，直到self.bEnableActionTick为false
function PlayerComBack:Update(DeltaSeconds)

end
]]

return PlayerComBack
