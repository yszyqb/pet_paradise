local PlayerGetMSCard = {
    -- 可配置参数定义，参数将显示在Action配置面板
    -- 例：
    -- MyIntParameter = 0
    PlayerKey = 0,
}

local TimeUtils = require("Script.Common.Utils.TimeUtils")
local BackpackCapacityHelper = require("Script.Common.Utils.BackpackCapacityHelper") -- 【项5】背包容量统一守卫
local ControllerExitGame = require("Script.gamemode.ControllerExitGame") -- 玩家完整存档的串行字段更新入口
-- 季卡权益统一发放入口：购买当天同步发放离线托管时长
local SeasonCardBenefitHelper = require("Script.Common.Utils.SeasonCardBenefitHelper")

-- 商业化测试用例：基础助力上限10次，月卡权益「打工助力上限永久提升至15次」，故增量固定为5。
local MONTHLY_BOOST_INCREMENT = 5 -- 月卡首次生效时增加的助力次数上限与当前次数（基础10 + 月卡5 = 15）
-- 商业化测试用例「打工月卡-商品内容」：每日可免费领取1次全能营养剂。
local MONTHLY_CARD_DAILY_ITEM_ID = 8310009 -- 月卡每日免费领取的奖励道具：全能营养剂×1
-- 商业化测试用例「打工月卡-商品内容」：购买后立即获得 打工翻倍卡×1 + 基础托管卡×1。
-- 2026-10-19 口径修正：原实现把该礼包绑死在「每月1日」发放，非1日购买月卡的玩家整单奖励不到账；
-- 现改为购买当次立即发放（每购买1张发1套），与季卡「购买即得」口径一致，每日检测不再发礼包。
local MONTHLY_CARD_PURCHASE_ITEMS = { { itemID = 8310012, count = 1 }, { itemID = 8310005, count = 1 } } -- 月卡购买礼包
-- 商业化测试用例「打工季卡-商品内容」：购买后立即获得 打工收益卡×1 + 高级托管卡×1。
local SEASON_CARD_PURCHASE_ITEMS = { { itemID = 8310015, count = 1 }, { itemID = 8310003, count = 1 } } -- 季卡购买礼包
-- 购买礼包未到账物品的待补发队列存档键。
-- 单件发放失败（背包满/背包未就绪/数量校验不通过）时写入，登录补检时自动重试，杜绝「只到一件、永久缺失」。
local PENDING_CARD_GIFT_KEY = "PendingCardGiftItems"
-- 月卡/季卡跨天统一采用签到模板口径：本机时区当日 0 点后刷新。
-- 官方签到模板文档写 5:00，但当前工程模板 Lua 实际以 0 点计算，这里以实际模板代码为准。
local DAILY_REFRESH_HOUR = 0 -- 每日刷新小时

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

-- 在线跨天检查：玩家保持在线时按固定间隔轮询刷新点，跨天后自动补扣天数并补发每日权益。
-- 对齐官方签到模板的“服务器侧定时刷新”模式（SignInEventComponent 的小时级 Timer + RefreshSignInData）。
local ONLINE_DAILY_CHECK_INTERVAL = 60 -- 在线跨天检查定时器间隔（秒）
local ONLINE_DAILY_CHECK_FALLBACK_INTERVAL = 3600 -- 无有效刷新点时的兜底全量检查间隔（秒）
local buyDelegateRegistered = false -- 购买结果监听是否已注册（本模块实例内的快速标记）
-- 购买结果监听注册标记必须放在进程级全局表：触发器的 Action_Lua 实例（self=userdata）与 require 实例（self=table）
-- 是两个独立 Lua 实例，模块级标记无法跨实例防重（2026-10-09 实机"购买月卡 +60 天/季卡 +180 天"即两实例各注册一次所致）。
local BUY_DELEGATE_REGISTERED_KEY = "__UGC_PlayerGetMSCard_BuyDelegateRegistered"

--- 按同一实际增量同步助力上限和当前剩余次数。
--- @param currentBoostLimit number 当前助力次数上限
--- @param currentBoostNum number 当前剩余助力次数
--- @param requestedDelta number 请求调整的助力次数
--- @return number newBoostLimit 调整后的助力次数上限
--- @return number newBoostNum 调整后的当前剩余助力次数
--- @return number actualDelta 实际应用到上限和当前次数的增量
local function ApplyBoostDelta(currentBoostLimit, currentBoostNum, requestedDelta)
    local normalizedLimit = math.max(tonumber(currentBoostLimit) or 0, 0) -- 归一化后的当前助力上限
    local normalizedNum = math.max(tonumber(currentBoostNum) or 0, 0) -- 归一化后的当前剩余助力次数
    local targetLimit = math.max(normalizedLimit + (tonumber(requestedDelta) or 0), 0) -- 调整后的助力上限
    local actualDelta = targetLimit - normalizedLimit -- 上限实际发生的增量
    local targetNum = math.max(normalizedNum + actualDelta, 0) -- 当前次数按同一实际增量同步调整
    return targetLimit, targetNum, actualDelta
end

--- 将月卡/季卡业务拥有的字段合并到接口返回的最新完整存档，避免旧快照覆盖其他系统数据。
--- @param PlayerController UGCPlayerController_C 玩家控制器
--- @param reason string 保存原因
--- @param sourceData table 当前月卡/季卡业务数据
--- @param overrides table|nil 本次仅覆盖到存档副本的字段（不改动业务内存表）
--- @return boolean 是否完成保存调用
--- @return string 结果说明
local function SaveCardArchivePatch(PlayerController, reason, sourceData, overrides)
    local sourceIsTable = type(sourceData) == "table" -- 当前业务数据是否为有效table
    local effectiveData = sourceIsTable and sourceData or {} -- 实际写入存档的数据来源（不修改业务内存表）
    if sourceIsTable and type(overrides) == "table" then
        local attributeOverrides = type(overrides.PlayerAttributes) == "table" and overrides.PlayerAttributes or nil -- 仅本次覆盖的玩家属性
        for fieldKey, fieldValue in pairs(overrides) do
            if fieldKey ~= "PlayerAttributes" then
                effectiveData[fieldKey] = fieldValue
            end
        end
        if attributeOverrides then
            effectiveData.PlayerAttributes = type(effectiveData.PlayerAttributes) == "table" and effectiveData.PlayerAttributes or {} -- 本次保存的玩家属性表
            for attributeKey, attributeValue in pairs(attributeOverrides) do
                effectiveData.PlayerAttributes[attributeKey] = attributeValue
            end
        end
    end
    local hasAuthority = PlayerController and PlayerController:HasAuthority() or false -- 当前控制器是否为服务端权威实例
    ugcprint("【PlayerGetMSCard+SaveCardArchivePatch】入口: PlayerController=" .. tostring(PlayerController) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", Reason=" .. tostring(reason) .. ", SourceIsTable=" .. tostring(sourceIsTable))
    if not PlayerController or not hasAuthority or not sourceIsTable then
        ugcprint("【PlayerGetMSCard+SaveCardArchivePatch】错误: 控制器、端侧或业务数据无效")
        ugcprint("【PlayerGetMSCard+SaveCardArchivePatch】出口: saveSucceeded=false")
        return false, "控制器、端侧或业务数据无效"
    end
    local saveOk, saveReason = ControllerExitGame.UpdatePlayerArchive(PlayerController, reason, function(latestData, playerUID) -- 月卡/季卡字段更新结果与原因
        if type(effectiveData.MonthlyCardGetTime) == "table" then
            latestData.MonthlyCardGetTime = effectiveData.MonthlyCardGetTime
        end
        if type(effectiveData.SeasonalCardGetTime) == "table" then
            latestData.SeasonalCardGetTime = effectiveData.SeasonalCardGetTime
        end
        if effectiveData.MonthlyCardNextDayTime ~= nil then
            latestData.MonthlyCardNextDayTime = tonumber(effectiveData.MonthlyCardNextDayTime) or 0
        end
        if effectiveData.SeasonalCardNextDayTime ~= nil then
            latestData.SeasonalCardNextDayTime = tonumber(effectiveData.SeasonalCardNextDayTime) or 0
        end
        if effectiveData.MonthlyCardLastActiveTime ~= nil then
            latestData.MonthlyCardLastActiveTime = tonumber(effectiveData.MonthlyCardLastActiveTime) or 0
        end
        if effectiveData.SeasonalCardLastActiveTime ~= nil then
            latestData.SeasonalCardLastActiveTime = tonumber(effectiveData.SeasonalCardLastActiveTime) or 0
        end
        if effectiveData.EverBoughtMonthlyCard ~= nil then
            latestData.EverBoughtMonthlyCard = effectiveData.EverBoughtMonthlyCard == true
        end
        if effectiveData.MonthlyBoostApplied ~= nil then
            latestData.MonthlyBoostApplied = effectiveData.MonthlyBoostApplied == true
        end
        if type(effectiveData.BoostRefreshDate) == "table" then
            latestData.BoostRefreshDate = effectiveData.BoostRefreshDate
        end
        if type(effectiveData.ChenHaoShuJu) == "table" and effectiveData.ChenHaoShuJu.YueKa ~= nil then
            latestData.ChenHaoShuJu = type(latestData.ChenHaoShuJu) == "table" and latestData.ChenHaoShuJu or {}
            latestData.ChenHaoShuJu.YueKa = effectiveData.ChenHaoShuJu.YueKa == true
        end
        if effectiveData.MonthlyCardMonthGiftKey ~= nil then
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
        if type(effectiveData[PENDING_CARD_GIFT_KEY]) == "table" then
            -- 购买礼包待补发队列，结构：{ { itemID = 8310012, count = 1, source = "MonthlyPurchase" }, ... }
            latestData[PENDING_CARD_GIFT_KEY] = effectiveData[PENDING_CARD_GIFT_KEY]
        end
        local sourceAttributes = type(effectiveData.PlayerAttributes) == "table" and effectiveData.PlayerAttributes or {} -- 当前业务准备保存的玩家属性字段
        latestData.PlayerAttributes = type(latestData.PlayerAttributes) == "table" and latestData.PlayerAttributes or {}
        local cardAttributeNames = { "MonthlyCard", "SeasonalCard", "WorkMaxCount", "BoostLimit", "BoostNum" } -- 月卡季卡业务允许更新的玩家属性名单
        for _, attrName in ipairs(cardAttributeNames) do
            if sourceAttributes[attrName] ~= nil then
                latestData.PlayerAttributes[attrName] = sourceAttributes[attrName]
            end
        end
        local monthlyGetTimeText = type(latestData.MonthlyCardGetTime) == "table" and string.format("%04d-%02d-%02d", tonumber(latestData.MonthlyCardGetTime.year) or 0, tonumber(latestData.MonthlyCardGetTime.month) or 0, tonumber(latestData.MonthlyCardGetTime.day) or 0) or "nil" -- 月卡领取日期日志文本
        local seasonalGetTimeText = type(latestData.SeasonalCardGetTime) == "table" and string.format("%04d-%02d-%02d", tonumber(latestData.SeasonalCardGetTime.year) or 0, tonumber(latestData.SeasonalCardGetTime.month) or 0, tonumber(latestData.SeasonalCardGetTime.day) or 0) or "nil" -- 季卡领取日期日志文本
        ugcprint("【PlayerGetMSCard+SaveCardArchivePatch】关键数据: UID=" .. tostring(playerUID) .. ", MonthlyCard=" .. tostring(latestData.PlayerAttributes.MonthlyCard) .. ", SeasonalCard=" .. tostring(latestData.PlayerAttributes.SeasonalCard) .. ", MonthlyCardGetTime=" .. monthlyGetTimeText .. ", SeasonalCardGetTime=" .. seasonalGetTimeText .. ", MonthlyCardNextDayTime=" .. tostring(latestData.MonthlyCardNextDayTime) .. ", SeasonalCardNextDayTime=" .. tostring(latestData.SeasonalCardNextDayTime) .. ", BoostLimit=" .. tostring(latestData.PlayerAttributes.BoostLimit) .. ", BoostNum=" .. tostring(latestData.PlayerAttributes.BoostNum) .. ", MonthlyBoostApplied=" .. tostring(latestData.MonthlyBoostApplied) .. ", Reason=" .. tostring(reason))
        return true
    end)
    ugcprint("【PlayerGetMSCard+SaveCardArchivePatch】出口: saveSucceeded=" .. tostring(saveOk) .. ", saveReason=" .. tostring(saveReason))
    return saveOk, saveReason
end

--- 归一化一条待补发记录，丢弃旧存档脏数据，避免队列里出现无效条目导致永久重试。
--- @param entry table|nil 原始待补发条目
--- @return table|nil 归一化后的条目；非法时返回 nil
local function NormalizePendingGiftEntry(entry)
    if type(entry) ~= "table" then
        return nil
    end
    local itemID = tonumber(entry.itemID) -- 待补发道具ID
    local itemCount = math.floor(tonumber(entry.count) or 0) -- 待补发数量
    if not itemID or itemID <= 0 or itemCount <= 0 then
        return nil
    end
    return { itemID = itemID, count = itemCount, source = tostring(entry.source or "PendingCardGift") }
end

--- 把未到账的礼包项追加到待补发队列（同来源同道具合并数量，避免重复购买时队列膨胀）。
--- @param PlayerData table 玩家完整存档
--- @param itemID number 未到账道具ID
--- @param itemCount number 未到账数量
--- @param source string 发放来源标签
local function AppendPendingGift(PlayerData, itemID, itemCount, source)
    local pendingList = type(PlayerData[PENDING_CARD_GIFT_KEY]) == "table" and PlayerData[PENDING_CARD_GIFT_KEY] or {} -- 当前待补发队列
    local normalizedSource = tostring(source or "PendingCardGift") -- 归一化后的来源标签
    for _, entry in ipairs(pendingList) do
        if tonumber(entry.itemID) == tonumber(itemID) and tostring(entry.source or "") == normalizedSource then
            entry.count = math.floor(tonumber(entry.count) or 0) + itemCount
            PlayerData[PENDING_CARD_GIFT_KEY] = pendingList
            return
        end
    end
    pendingList[#pendingList + 1] = { itemID = tonumber(itemID), count = itemCount, source = normalizedSource }
    PlayerData[PENDING_CARD_GIFT_KEY] = pendingList
end

--- 统一发放「购买礼包」：逐件独立发放并校验到账，失败项写入待补发队列。
--- 逐件独立是本次修复的关键：旧实现把多件物品放进一个循环、失败状态互相覆盖，
--- 单件失败时玩家只看到「到了一部分」，且月卡礼包绑在每月1日，跨到2日就再也没有补发机会。
--- @param PlayerController UGCPlayerController_C 玩家控制器（仅用于日志定位）
--- @param PlayerPawn UGCPlayerPawn_C 玩家Pawn
--- @param PlayerData table 玩家完整存档
--- @param itemList table 礼包列表 { { itemID = number, count = number }, ... }
--- @param multiplier number 购买份数（Count），每份各发 count 个
--- @param source string 发放来源标签，写入待补发队列
--- @return boolean allGranted 是否全部到账
--- @return number failedCount 未到账件数
local function GrantCardPurchaseItems(PlayerController, PlayerPawn, PlayerData, itemList, multiplier, source)
    local copies = math.max(math.floor(tonumber(multiplier) or 1), 1) -- 归一化后的购买份数
    local allGranted = true -- 本次礼包是否全部到账
    local failedCount = 0 -- 本次未到账件数
    for _, item in ipairs(itemList or {}) do
        local itemID = tonumber(item.itemID) -- 当前发放道具ID
        local itemCount = math.max(math.floor(tonumber(item.count) or 0), 0) * copies -- 当前发放总数量
        if itemID and itemCount > 0 then
            local addOk = BackpackCapacityHelper.TryAddItem(PlayerPawn, itemID, itemCount, "PlayerGetMSCard." .. tostring(source)) -- 单件到账校验结果
            if addOk then
                ugcprint("【PlayerGetMSCard+GrantCardPurchaseItems】数据: 购买礼包已到账, Source=" .. tostring(source) .. ", ItemID=" .. tostring(itemID) .. ", Count=" .. tostring(itemCount) .. ", Copies=" .. tostring(copies))
            else
                allGranted = false
                failedCount = failedCount + 1
                AppendPendingGift(PlayerData, itemID, itemCount, source)
                ugcprint("【PlayerGetMSCard+GrantCardPurchaseItems】错误: 购买礼包未到账，已写入待补发队列, Source=" .. tostring(source) .. ", ItemID=" .. tostring(itemID) .. ", Count=" .. tostring(itemCount) .. ", PlayerController=" .. tostring(PlayerController))
            end
        end
    end
    return allGranted, failedCount
end

--- 补发购买礼包中此前未到账的物品；登录补检（ArchiveReady）/在线跨天时调用。
--- @param PlayerController UGCPlayerController_C 玩家控制器
--- @param PlayerPawn UGCPlayerPawn_C 玩家Pawn
--- @param PlayerData table 玩家完整存档
--- @return boolean changed 队列是否发生变化（true 时需要存盘）
--- @return number grantedCount 本次补发成功的件数
local function FlushPendingCardGifts(PlayerController, PlayerPawn, PlayerData)
    local pendingList = type(PlayerData[PENDING_CARD_GIFT_KEY]) == "table" and PlayerData[PENDING_CARD_GIFT_KEY] or nil -- 当前待补发队列
    if not pendingList or #pendingList == 0 then
        return false, 0
    end
    local remainList = {} -- 本次补发后仍未到账的条目
    local grantedCount = 0 -- 本次补发成功件数
    for _, rawEntry in ipairs(pendingList) do
        local entry = NormalizePendingGiftEntry(rawEntry) -- 归一化后的待补发条目
        if entry then
            local addOk = BackpackCapacityHelper.TryAddItem(PlayerPawn, entry.itemID, entry.count, "PlayerGetMSCard.PendingGift") -- 补发到账校验结果
            if addOk then
                grantedCount = grantedCount + 1
                ugcprint("【PlayerGetMSCard+FlushPendingCardGifts】数据: 待补发礼包已到账, ItemID=" .. tostring(entry.itemID) .. ", Count=" .. tostring(entry.count) .. ", Source=" .. tostring(entry.source))
            else
                remainList[#remainList + 1] = entry
                ugcprint("【PlayerGetMSCard+FlushPendingCardGifts】分支: 待补发礼包仍未到账，保留队列等待下次重试, ItemID=" .. tostring(entry.itemID) .. ", Count=" .. tostring(entry.count))
            end
        end
    end
    PlayerData[PENDING_CARD_GIFT_KEY] = remainList
    local changed = grantedCount > 0 or #remainList ~= #pendingList -- 队列内容或长度发生变化才需要存盘
    ugcprint("【PlayerGetMSCard+FlushPendingCardGifts】出口: GrantedCount=" .. tostring(grantedCount) .. ", Remaining=" .. tostring(#remainList) .. ", Changed=" .. tostring(changed))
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

--- 解锁月卡对应的“打工皇帝”称号，并同步到当前存档表。
--- @param PlayerController UGCPlayerController_C 购买月卡的玩家控制器
--- @param PlayerData table 当前玩家完整存档表
--- @return boolean unlocked 是否成功写入运行时称号数据
local function UnlockMonthlyCardTitle(PlayerController, PlayerData)
    --[[ output log disabled ]]
    local hasAuthority = PlayerController and PlayerController:HasAuthority() or false -- 当前控制器是否处于服务端权威端
    local unlocked = false -- 本次是否成功写入控制器称号结构
    --[[ output log disabled ]]
    if PlayerController and hasAuthority then
        if PlayerController.ChenHaoShuJu then
            local writeOk, writeError = pcall(function() -- 写入蓝图称号结构的保护结果与错误信息
                PlayerController.ChenHaoShuJu.YueKa = true
            end)
            if writeOk then
                unlocked = PlayerController.ChenHaoShuJu.YueKa == true
                --[[ output log disabled ]]
            else
                ugcprint("【PlayerGetMSCard+UnlockMonthlyCardTitle】错误: 写入运行时称号失败, Error=" .. tostring(writeError))
            end
        else
            ugcprint("【PlayerGetMSCard+UnlockMonthlyCardTitle】错误: PlayerController.ChenHaoShuJu为空")
        end
        PlayerData.ChenHaoShuJu = PlayerData.ChenHaoShuJu or {} -- 当前存档中的称号解锁数据
        PlayerData.ChenHaoShuJu.YueKa = true
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    return unlocked
end

--- 从服务器时间戳计算本机时区年/月/日，供每日刷新与存档日期比对复用。
--- 必须与 GetNextDayTime 使用同一时区口径（本机时区），否则会出现“领取日期比 NextDayTime 早一天”的存档错位。
--- @param timestamp number 服务器时间戳
--- @return table dateInfo 年/月/日结构
--- @return string dateStr 格式化日期字符串
local function GetDateInfoFromTimestamp(timestamp)
    local normalizedTimestamp = tonumber(timestamp) or 0 -- 归一化后的时间戳
    if normalizedTimestamp <= 0 then
        return { year = 0, month = 0, day = 0 }, "0000-00-00"
    end
    -- 与 GetNextDayTime 统一使用 os.date 的本机时区口径，避免 UTC 与本机时区差一天
    local localDate = os.date("*t", normalizedTimestamp)
    local year = tonumber(localDate.year) or 0 -- 本机时区年份
    local month = tonumber(localDate.month) or 0 -- 本机时区月份
    local day = tonumber(localDate.day) or 0 -- 本机时区日期
    local dateInfo = { year = year, month = month, day = day }
    local dateStr = string.format("%04d-%02d-%02d", year, month, day)
    return dateInfo, dateStr
end

--- 获取当前本机时区日期结构与格式化日期字符串（与每日刷新口径一致）。
--- @return table dateInfo 年/月/日结构
--- @return string dateStr 格式化日期字符串
local function GetCurrentDateInfo()
    return GetDateInfoFromTimestamp(TimeUtils.GetCurrentTimeSec())
end

--- 按签到模板口径计算“下一次每日刷新时间戳”。
--- 当前工程签到模板实际使用本机时区当日 0 点 + 24 小时，不采用官方文档中的 5 点。
--- @param timestamp number 作为基准的服务器时间戳
--- @return number nextDayTime 下一次每日刷新时间戳
local function GetNextDayTime(timestamp)
    local normalizedTimestamp = tonumber(timestamp) or 0 -- 归一化后的基准时间戳
    if normalizedTimestamp <= 0 then
        return 0
    end
    local currentDate = os.date("*t", normalizedTimestamp) -- 本机时区下的当前日期
    local todayStart = os.time({
        year = currentDate.year,
        month = currentDate.month,
        day = currentDate.day,
        hour = DAILY_REFRESH_HOUR,
        min = 0,
        sec = 0,
    }) -- 本机时区当日刷新点
    if not todayStart then
        return 0
    end
    return todayStart + 24 * 60 * 60 -- 下一次每日刷新时间戳
end

--- 兼容旧存档：把旧的“上次领取日期”迁移为下一次每日刷新时间戳。
--- @param savedDate table|nil 旧字段中的上次领取日期结构
--- @param nowTimestamp number 当前服务器时间戳
--- @return number nextDayTime 迁移后的下一次刷新时间戳；无法迁移时为 0
local function MigrateLegacyDateToNextDayTime(savedDate, nowTimestamp)
    if type(savedDate) ~= "table" then
        return 0
    end
    local year = tonumber(savedDate.year) or 0 -- 旧存档年
    local month = tonumber(savedDate.month) or 0 -- 旧存档月
    local day = tonumber(savedDate.day) or 0 -- 旧存档日
    if year <= 0 or month <= 0 or day <= 0 then
        return 0
    end
    local savedDayStart = os.time({ year = year, month = month, day = day, hour = DAILY_REFRESH_HOUR, min = 0, sec = 0 }) -- 旧领取日刷新点
    if not savedDayStart then
        return 0
    end
    local savedNextDayTime = savedDayStart + 24 * 60 * 60 -- 旧领取日期对应的下一次刷新时间戳
    if savedNextDayTime > (tonumber(nowTimestamp) or 0) then
        return savedNextDayTime
    end
    return 0
end

--- 解析某个卡种的下一次每日刷新时间戳。
--- 优先使用新字段 NextDayTime；旧存档只在尚未跨天时迁移，避免把历史未领取误判为可立即领取。
--- @param playerData table 玩家完整存档
--- @param nextDayTimeKey string 新字段名
--- @param legacyDateKey string 旧日期字段名
--- @param nowTimestamp number 当前服务器时间戳
--- @return number nextDayTime 下一次每日刷新时间戳
--- @return boolean migrated 是否由旧日期字段迁移而来
local function ResolveNextDayTime(playerData, nextDayTimeKey, legacyDateKey, nowTimestamp)
    local savedNextDayTime = tonumber(playerData[nextDayTimeKey]) or 0 -- 新字段中的下一次刷新时间戳
    if savedNextDayTime > 0 then
        return savedNextDayTime, false
    end
    local migratedNextDayTime = MigrateLegacyDateToNextDayTime(playerData[legacyDateKey], nowTimestamp) -- 旧日期字段迁移结果
    return migratedNextDayTime, migratedNextDayTime > 0
end

--- 计算卡业务本次应补扣的天数与下一次刷新时间戳。
--- 新存档存在有效 NextDayTime 时按实际漏过天数补扣；旧存档或新玩家只补当前 1 天。
--- @param nowTimestamp number 当前服务器时间戳
--- @param nextDayTime number 存档中的下一次刷新时间戳
--- @param remainingDays number 当前卡剩余天数
--- @return number newRemainingDays 补扣后的剩余天数
--- @return number grantCount 本次应补发的每日奖励次数
--- @return number newNextDayTime 补扣后的下一次刷新时间戳
local function CalculateCardDailyGrants(nowTimestamp, nextDayTime, remainingDays)
    local normalizedNow = tonumber(nowTimestamp) or 0 -- 归一化后的当前时间戳
    local normalizedNextDayTime = tonumber(nextDayTime) or 0 -- 归一化后的下一次刷新时间戳
    local normalizedRemainingDays = math.max(math.floor(tonumber(remainingDays) or 0), 0) -- 归一化后的卡剩余天数
    if normalizedNow <= 0 or normalizedRemainingDays <= 0 or normalizedNow < normalizedNextDayTime then
        return normalizedRemainingDays, 0, normalizedNextDayTime
    end
    if normalizedNextDayTime <= 0 then
        -- 旧存档或新玩家没有可信 NextDayTime 时，仅补当前 1 天，避免历史日期被误判成大量漏发。
        return normalizedRemainingDays - 1, 1, 0
    end
    local grantCount = 0 -- 本次实际补发的每日奖励次数
    while normalizedNow >= normalizedNextDayTime and normalizedRemainingDays > 0 do
        normalizedRemainingDays = normalizedRemainingDays - 1
        grantCount = grantCount + 1
        normalizedNextDayTime = normalizedNextDayTime + 24 * 60 * 60
    end
    return normalizedRemainingDays, grantCount, normalizedNextDayTime
end

--- 根据月卡状态同步助力上限，并在跨日时把剩余助力次数刷新为当前上限。
--- @param PlayerController UGCPlayerController_C 玩家控制器
--- @param PlayerPawn UGCPlayerPawn_C 玩家Pawn
--- @param PlayerData table 玩家完整存档
--- @param MonthlyCard number 当前月卡剩余天数
--- @param NowDateInfo table 当前日期结构
--- @param NowDateStr string 当前日期字符串
--- @return boolean syncSucceeded 是否同步成功
--- @return boolean dataChanged 是否产生需要保存的数据变化
local function SyncMonthlyBoost(PlayerController, PlayerPawn, PlayerData, MonthlyCard, NowDateInfo, NowDateStr)
    local hasAuthority = PlayerController and PlayerController:HasAuthority() or false -- 当前控制器是否为服务端权威实例
    local monthlyCardDays = tonumber(MonthlyCard) or 0 -- 当前有效月卡剩余天数
    local monthlyCardActive = monthlyCardDays > 0 -- 当前玩家是否拥有有效月卡
    local monthlyBoostApplied = PlayerData.MonthlyBoostApplied == true -- 存档中是否已经应用月卡助力上限加成
    local currentBoostLimit = tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "BoostLimit")) or 0 -- 同步前助力上限
    local currentBoostNum = tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "BoostNum")) or 0 -- 同步前当日剩余助力次数
    local newBoostLimit = currentBoostLimit -- 同步后的助力上限
    local newBoostNum = currentBoostNum -- 同步后的当日剩余助力次数
    local savedBoostDate = type(PlayerData.BoostRefreshDate) == "table" and PlayerData.BoostRefreshDate or { year = 0, month = 0, day = 0 } -- 上次助力次数刷新日期
    local savedBoostDateStr = string.format("%04d-%02d-%02d", tonumber(savedBoostDate.year) or 0, tonumber(savedBoostDate.month) or 0, tonumber(savedBoostDate.day) or 0) -- 格式化后的上次刷新日期
    local cardLastActiveTime = math.max(tonumber(PlayerData.MonthlyCardLastActiveTime) or 0, tonumber(PlayerData.SeasonalCardLastActiveTime) or 0) -- 月卡/季卡业务自身的最近活跃时间戳
    local _, lastActiveDateStr = GetDateInfoFromTimestamp(cardLastActiveTime) -- 月卡/季卡业务最近活跃日期
    local hasValidLastActiveDate = cardLastActiveTime > 0 and lastActiveDateStr ~= "0000-00-00" -- 是否存在可信的卡业务最后活跃日期
    local crossedDay = hasValidLastActiveDate and lastActiveDateStr ~= NowDateStr or (not hasValidLastActiveDate and savedBoostDateStr ~= NowDateStr) -- 是否确实跨日，需要刷新剩余次数
    local staleBoostDate = savedBoostDateStr ~= NowDateStr and not crossedDay -- 日期标记滞后但最后活跃日期已是今天，仅补日期
    local dataChanged = false -- 本次是否产生属性或存档变化
    ugcprint("【PlayerGetMSCard+SyncMonthlyBoost】入口: PlayerController=" .. tostring(PlayerController) .. ", PlayerPawn=" .. tostring(PlayerPawn) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", MonthlyCard=" .. tostring(monthlyCardDays) .. ", MonthlyCardActive=" .. tostring(monthlyCardActive) .. ", MonthlyBoostApplied=" .. tostring(monthlyBoostApplied) .. ", BoostLimit=" .. tostring(currentBoostLimit) .. ", BoostNum=" .. tostring(currentBoostNum) .. ", SavedBoostDate=" .. tostring(savedBoostDateStr) .. ", CardLastActiveTime=" .. tostring(cardLastActiveTime) .. ", LastActiveDate=" .. tostring(lastActiveDateStr) .. ", NowDate=" .. tostring(NowDateStr))
    if not PlayerController or not PlayerPawn or not hasAuthority then
        ugcprint("【PlayerGetMSCard+SyncMonthlyBoost】错误: 玩家对象或服务端权限无效")
        ugcprint("【PlayerGetMSCard+SyncMonthlyBoost】出口: syncSucceeded=false, dataChanged=false")
        return false, false
    end
    if monthlyCardActive and not monthlyBoostApplied then
        local boostDelta = MONTHLY_BOOST_INCREMENT -- 月卡首次生效时的助力次数增量
        newBoostLimit, newBoostNum, boostDelta = ApplyBoostDelta(currentBoostLimit, currentBoostNum, boostDelta)
        monthlyBoostApplied = true
        dataChanged = true
        ugcprint("【PlayerGetMSCard+SyncMonthlyBoost】分支: 月卡生效，助力上限与当天剩余助力次数同步提高" .. tostring(boostDelta))
    elseif not monthlyCardActive and monthlyBoostApplied then
        local boostDelta = -MONTHLY_BOOST_INCREMENT -- 月卡失效时移除的助力次数增量
        newBoostLimit, newBoostNum, boostDelta = ApplyBoostDelta(currentBoostLimit, currentBoostNum, boostDelta)
        monthlyBoostApplied = false
        dataChanged = true
        ugcprint("【PlayerGetMSCard+SyncMonthlyBoost】分支: 月卡失效，助力上限与当天剩余助力次数同步减少" .. tostring(math.abs(boostDelta)))
    else
        ugcprint("【PlayerGetMSCard+SyncMonthlyBoost】分支: 月卡助力上限状态无需变化")
    end
    if staleBoostDate then
        PlayerData.BoostRefreshDate = NowDateInfo
        dataChanged = true
        ugcprint("【PlayerGetMSCard+SyncMonthlyBoost】分支: 刷新日期标记滞后但最后退出时间已是今天，只修正日期，不重置剩余助力次数")
    elseif crossedDay then
        newBoostNum = newBoostLimit
        PlayerData.BoostRefreshDate = NowDateInfo
        dataChanged = true
        ugcprint("【PlayerGetMSCard+SyncMonthlyBoost】分支: 检测到跨日，将剩余助力次数刷新为当前上限")
    else
        ugcprint("【PlayerGetMSCard+SyncMonthlyBoost】分支: 今日已经刷新，不重复恢复助力次数")
    end
    local writeOk, writeError = pcall(function() -- 助力上限与剩余次数写入结果及错误信息
        if newBoostLimit ~= currentBoostLimit then
            UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "BoostLimit", newBoostLimit)
        end
        if newBoostNum ~= currentBoostNum then
            UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "BoostNum", newBoostNum)
        end
    end)
    if not writeOk then
        ugcprint("【PlayerGetMSCard+SyncMonthlyBoost】错误: 属性写入失败, Error=" .. tostring(writeError))
        ugcprint("【PlayerGetMSCard+SyncMonthlyBoost】出口: syncSucceeded=false, dataChanged=" .. tostring(dataChanged))
        return false, dataChanged
    end
    PlayerData.MonthlyBoostApplied = monthlyBoostApplied
    PlayerData.PlayerAttributes = type(PlayerData.PlayerAttributes) == "table" and PlayerData.PlayerAttributes or {} -- 助力业务需要保存的玩家属性表
    PlayerData.PlayerAttributes.BoostLimit = newBoostLimit
    PlayerData.PlayerAttributes.BoostNum = newBoostNum
    ugcprint("【PlayerGetMSCard+SyncMonthlyBoost】关键数据: OldBoostLimit=" .. tostring(currentBoostLimit) .. ", NewBoostLimit=" .. tostring(newBoostLimit) .. ", OldBoostNum=" .. tostring(currentBoostNum) .. ", NewBoostNum=" .. tostring(newBoostNum) .. ", MonthlyBoostApplied=" .. tostring(monthlyBoostApplied) .. ", CrossedDay=" .. tostring(crossedDay))
    ugcprint("【PlayerGetMSCard+SyncMonthlyBoost】出口: syncSucceeded=true, dataChanged=" .. tostring(dataChanged))
    return true, dataChanged
end

--- 刷新控制器上缓存的“下一次月卡/季卡跨天检查时间”，供在线定时器低成本判断是否到点。
--- @param PlayerController UGCPlayerController_C 玩家控制器
--- @param monthlyNextDayTime number 月卡下一次刷新时间戳，0 表示无有效月卡
--- @param seasonalNextDayTime number 季卡下一次刷新时间戳，0 表示无有效季卡
local function RefreshOnlineNextCheckTime(PlayerController, monthlyNextDayTime, seasonalNextDayTime)
    if not PlayerController then
        return
    end
    local monthlyTime = tonumber(monthlyNextDayTime) or 0 -- 归一化后的月卡刷新时间戳
    local seasonalTime = tonumber(seasonalNextDayTime) or 0 -- 归一化后的季卡刷新时间戳
    local nextCheckTime = 0 -- 两种卡中最早的下一次刷新时间戳
    if monthlyTime > 0 then
        nextCheckTime = monthlyTime
    end
    if seasonalTime > 0 and (nextCheckTime == 0 or seasonalTime < nextCheckTime) then
        nextCheckTime = seasonalTime
    end
    PlayerController._MonthlySeasonCardNextCheckTime = nextCheckTime
    ugcprint("【PlayerGetMSCard+RefreshOnlineNextCheckTime】数据: PlayerController=" .. tostring(PlayerController) .. ", MonthlyNextDayTime=" .. tostring(monthlyTime) .. ", SeasonalNextDayTime=" .. tostring(seasonalTime) .. ", NextCheckTime=" .. tostring(nextCheckTime))
end

--- 在线跨天检查定时器回调：读档完成后按缓存刷新点判断是否到点，到点后复用 Execute 完成补扣与补发。
--- @param PlayerController UGCPlayerController_C 定时器绑定的玩家控制器
local function OnOnlineDailyCheckTick(PlayerController)
    if not PlayerController or not PlayerController:HasAuthority() then
        return
    end
    if PlayerController._PlayerArchiveLoaded ~= true then
        return
    end
    local nowTimestamp = TimeUtils.GetCurrentTimeSec() -- 当前服务器时间戳（含 GM 偏移）
    local nextCheckTime = tonumber(PlayerController._MonthlySeasonCardNextCheckTime) or 0 -- 缓存的最近跨天时间戳
    local lastFullCheckTime = tonumber(PlayerController._MonthlySeasonCardLastFullCheckTime) or 0 -- 上次完整检查时间戳
    local dueByBoundary = nextCheckTime > 0 and nowTimestamp >= nextCheckTime -- 已跨过已知刷新点
    local dueByFallback = nextCheckTime <= 0 and (nowTimestamp - lastFullCheckTime) >= ONLINE_DAILY_CHECK_FALLBACK_INTERVAL -- 无有效刷新点时的兜底检查
    if not dueByBoundary and not dueByFallback then
        return
    end
    local playerKey = UGCGameSystem.GetPlayerKeyByPlayerController(PlayerController) -- 当前玩家Key
    if not playerKey then
        ugcprint("【PlayerGetMSCard+OnOnlineDailyCheckTick】错误: 无法获取PlayerKey, PlayerController=" .. tostring(PlayerController))
        return
    end
    ugcprint("【PlayerGetMSCard+OnOnlineDailyCheckTick】数据: 在线跨天检查到点, PlayerKey=" .. tostring(playerKey) .. ", NowTimestamp=" .. tostring(nowTimestamp) .. ", NextCheckTime=" .. tostring(nextCheckTime) .. ", LastFullCheckTime=" .. tostring(lastFullCheckTime))
    PlayerGetMSCard.PlayerKey = playerKey
    PlayerGetMSCard:Execute("OnlineTimer")
end

--- 注册在线跨天检查定时器：每个玩家控制器仅注册一次，在线跨过刷新点后自动补扣与补发。
--- @param PlayerController UGCPlayerController_C 玩家控制器
--- @return boolean 是否已注册或注册成功
local function EnsureOnlineDailyCheckTimer(PlayerController)
    if not PlayerController or not PlayerController:HasAuthority() then
        return false
    end
    if PlayerController._MonthlySeasonCardDailyTimerRegistered == true then
        return true
    end
    PlayerController._MonthlySeasonCardDailyTimerRegistered = true
    local timerOk, timerResult = pcall(function() -- 定时器创建保护执行结果
        return UGCGameSystem.SetTimer(PlayerController, function() -- 在线跨天检查回调
            OnOnlineDailyCheckTick(PlayerController)
        end, ONLINE_DAILY_CHECK_INTERVAL, true)
    end)
    if not timerOk or not timerResult then
        PlayerController._MonthlySeasonCardDailyTimerRegistered = false
        ugcprint("【PlayerGetMSCard+EnsureOnlineDailyCheckTimer】错误: SetTimer创建失败, Error=" .. tostring(timerResult))
        return false
    end
    PlayerController._MonthlySeasonCardDailyTimer = timerResult
    ugcprint("【PlayerGetMSCard+EnsureOnlineDailyCheckTimer】数据: 在线跨天检查定时器已注册, 间隔=" .. tostring(ONLINE_DAILY_CHECK_INTERVAL) .. "秒, PlayerController=" .. tostring(PlayerController))
    return true
end

-- 触发器激活时，将执行Action的Execute
function PlayerGetMSCard:Execute(...)
    local PlayerController = UGCGameSystem.GetPlayerControllerByPlayerKey(self.PlayerKey) -- 当前月卡季卡玩家控制器
    -- 监听月卡/季卡购买结果
    local TriggerSource = select(1, ...) -- 触发来源（触发器传 PlayerKey(number)；读档钩子传 "ArchiveReady"；在线定时器传 "OnlineTimer"；GM 手动检测无参）
    local isTriggerLoginPath = type(TriggerSource) == "number" -- 触发器「登录领取月卡」路径（第一个变参是 PlayerKey）
    if type(TriggerSource) ~= "string" then
        TriggerSource = isTriggerLoginPath and "TriggerLogin" or "Execute"
    end
    if not buyDelegateRegistered and not _G[BUY_DELEGATE_REGISTERED_KEY] then -- 进程级只注册一次购买结果监听，跨模块实例防重
        buyDelegateRegistered = true
        _G[BUY_DELEGATE_REGISTERED_KEY] = true
        UGCCommoditySystem.BuyUGCCommodityResultDelegate:Add(self.OnBuyMonthOrSeasonCard, self)
        ugcprint("【PlayerGetMSCard+Execute】数据: 购买结果监听已注册, TriggerSource=" .. tostring(TriggerSource) .. ", self=" .. tostring(self))
    else
        ugcprint("【PlayerGetMSCard+Execute】分支: 购买结果监听已注册（进程级），跳过重复注册, TriggerSource=" .. tostring(TriggerSource) .. ", self=" .. tostring(self))
    end
    --监听购买宠物结果
    --UGCCommoditySystem.BuyUGCCommodityResultDelegate:Add(self.OnBuyPet, self)
    local PlayerKey = self.PlayerKey -- 当前玩家Key
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerKey(PlayerKey) -- 当前玩家Pawn
    local PlayerUID = UGCGameSystem.GetUIDByPlayerKey(PlayerKey) -- 当前玩家UID
    local hasAuthority = PlayerController and PlayerController:HasAuthority() or false -- 当前是否为服务端权威端
    ugcprint("【PlayerGetMSCard+Execute】入口: TriggerSource=" .. tostring(TriggerSource) .. ", self=" .. tostring(self) .. ", PlayerController=" .. tostring(PlayerController) .. ", PlayerPawn=" .. tostring(PlayerPawn) .. ", PlayerUID=" .. tostring(PlayerUID) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", ArchiveLoaded=" .. tostring(PlayerController and PlayerController._PlayerArchiveLoaded))
    if not hasAuthority then
        ugcprint("【PlayerGetMSCard+Execute】分支: 客户端仅注册购买结果监听，不执行存档和奖励逻辑")
        ugcprint("【PlayerGetMSCard+Execute】出口: executeSucceeded=true")
        return true
    elseif not PlayerPawn or not PlayerUID then
        ugcprint("【PlayerGetMSCard+Execute】错误: 服务端玩家Pawn或UID无效")
        ugcprint("【PlayerGetMSCard+Execute】出口: executeSucceeded=false")
        return false
    end
    -- 注册在线跨天检查定时器：在线跨过刷新点后由定时器补触发每日检测，不再依赖重新进入地图
    EnsureOnlineDailyCheckTimer(PlayerController)
    -- 登录期每日检测统一由「读档完成后补检」（ArchiveReady）执行：
    -- 触发器登录路径只负责注册购买监听与在线定时器，不再执行检测，避免两条登录路径重复扣发（2026-10-10 实机"每日奖励发放两次"反馈）。
    if isTriggerLoginPath then
        ugcprint("【PlayerGetMSCard+Execute】分支: 触发器登录路径不再执行每日检测，统一由读档完成后补检处理, TriggerSource=" .. tostring(TriggerSource))
        ugcprint("【PlayerGetMSCard+Execute】出口: executeSucceeded=true, deferredToArchiveReady=true")
        return true
    end
    -- 读档未完成时玩家属性尚未恢复，直接执行会读到 0 值并可能误判卡状态；交由在线定时器在读档完成后重试
    if PlayerController._PlayerArchiveLoaded ~= true then
        ugcprint("【PlayerGetMSCard+Execute】分支: 玩家存档尚未加载完成，跳过本轮每日检测，等待在线定时器重试, TriggerSource=" .. tostring(TriggerSource))
        ugcprint("【PlayerGetMSCard+Execute】出口: executeSucceeded=true, deferredToOnlineTimer=true")
        return true
    end
    local readOk, playerDataOrError = pcall(function() -- 玩家月卡季卡存档读取结果
        return UGCPlayerStateSystem.GetPlayerArchiveData(PlayerUID)
    end)
    local PlayerData = readOk and type(playerDataOrError) == "table" and playerDataOrError or {} -- 当前月卡季卡完整存档表
    if not readOk then
        ugcprint("【PlayerGetMSCard+Execute】错误: 读取玩家存档异常, Error=" .. tostring(playerDataOrError))
    elseif type(playerDataOrError) ~= "table" then
        ugcprint("【PlayerGetMSCard+Execute】分支: 新玩家或空存档，使用空表初始化")
    end
    -- 先补发此前购买礼包中未到账的物品（背包满/未就绪导致的单件漏发），让「只到一件」可以自愈
    local pendingFlushChanged, pendingGrantedCount = FlushPendingCardGifts(PlayerController, PlayerPawn, PlayerData) -- 待补发礼包处理结果
    if pendingFlushChanged then
        local pendingSaveOk, pendingSaveReason = SaveCardArchivePatch(PlayerController, "FlushPendingCardGift", PlayerData) -- 待补发队列变化保存结果
        ugcprint("【PlayerGetMSCard+Execute】数据: 待补发礼包队列已更新, GrantedCount=" .. tostring(pendingGrantedCount) .. ", SaveOk=" .. tostring(pendingSaveOk) .. ", Reason=" .. tostring(pendingSaveReason))
    end
    local NowTimestamp = TimeUtils.GetCurrentTimeSec() -- 当前服务器时间戳
    local NowDateInfo, NowDateStr = GetCurrentDateInfo() -- 当前UTC日期结构与字符串
    local NextDayTime = GetNextDayTime(NowTimestamp) -- 当前签到模板口径下的下一次刷新时间戳
    --[[ output log disabled ]]
    local GameState = UGCGameSystem.GetGameState()
    -- 月卡每日领取
    local MonthlyCard = tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, 'MonthlyCard')) or 0 -- 当前月卡剩余天数
    local boostSyncOk, boostDataChanged = SyncMonthlyBoost(PlayerController, PlayerPawn, PlayerData, MonthlyCard, NowDateInfo, NowDateStr) -- 本次登录月卡助力权益同步结果
    if boostSyncOk and boostDataChanged then
        local boostSaveOk, boostSaveReason = SaveCardArchivePatch(PlayerController, "DailyBoostRefresh", PlayerData) -- 助力上限与每日次数保存结果
        if not boostSaveOk then
            ugcprint("【PlayerGetMSCard+Execute】错误: 助力权益存档失败, reason=" .. tostring(boostSaveReason))
        end
    elseif not boostSyncOk then
        ugcprint("【PlayerGetMSCard+Execute】错误: 月卡助力权益同步失败")
    else
        ugcprint("【PlayerGetMSCard+Execute】分支: 月卡助力权益无变化，无需保存")
    end
    local MonthlyCardNextDayTime, monthlyMigrated = ResolveNextDayTime(PlayerData, "MonthlyCardNextDayTime", "MonthlyCardGetTime", NowTimestamp) -- 月卡下一次刷新时间戳
    --[[ output log disabled ]]
    local newMonthlyCard, monthlyGrantCount, newMonthlyNextDayTime = CalculateCardDailyGrants(NowTimestamp, MonthlyCardNextDayTime, MonthlyCard) -- 月卡补扣与补发结果
    local shouldRefreshCardUI = false -- 本次是否实际发放月卡/季卡每日权益，用于统一只弹一次窗
    local cardUiRefreshSource = "" -- 本次统一弹窗的触发来源，便于日志追踪
    -- 第一幂等门槛：存档里已经写着「今天领过」，无论时间戳算出来是多少，今天都不再发第二次、也不再弹窗
    local monthlyClaimedToday = IsDailyClaimedToday(PlayerData, MONTHLY_DAILY_CLAIM_DATE_KEY, NowDateStr) -- 月卡今日是否已领取
    if monthlyClaimedToday then
        ugcprint("【PlayerGetMSCard+Execute】分支: 月卡今日已领取，跳过重复发放, ClaimDate=" .. tostring(PlayerData[MONTHLY_DAILY_CLAIM_DATE_KEY]) .. ", MonthlyCard=" .. tostring(MonthlyCard) .. ", GrantCount=" .. tostring(monthlyGrantCount))
        monthlyGrantCount = 0
        RepairNextDayTimeIfStale(PlayerController, PlayerData, "MonthlyCardNextDayTime", MonthlyCardNextDayTime, NowTimestamp, NextDayTime, "RepairMonthlyNextDayTime")
    end
    if monthlyGrantCount > 0 then
        -- 发奖优先：只有物品真正到账才推进领取日期与 NextDayTime，失败保持原刷新点等待下次重试
        local monthlyAddOk = BackpackCapacityHelper.TryAddItem(PlayerPawn, MONTHLY_CARD_DAILY_ITEM_ID, monthlyGrantCount, "PlayerGetMSCard.MonthlyDaily") -- 【项5】容量前置拦截与到账校验
        if monthlyAddOk then
            local monthlyAppliedCard = newMonthlyCard -- 校验通过后再确认扣减后的月卡剩余天数
            local monthlySaveOk, monthlySaveReason = SaveCardArchivePatchWithRetry(PlayerController, "DailyMonthlyCard", PlayerData, { -- 月卡每日领取状态保存结果（带并发重试）
                MonthlyCardGetTime = NowDateInfo,
                MonthlyCardNextDayTime = newMonthlyNextDayTime > 0 and newMonthlyNextDayTime or NextDayTime,
                MonthlyCardLastActiveTime = NowTimestamp,
                MonthlyCardDailyClaimDate = NowDateStr,
                PlayerAttributes = {
                    MonthlyCard = monthlyAppliedCard,
                },
            })
            if monthlySaveOk then
                MonthlyCard = monthlyAppliedCard -- 存档成功后才提交内存中的月卡天数
                PlayerData.MonthlyCardGetTime = NowDateInfo
                PlayerData.MonthlyCardNextDayTime = newMonthlyNextDayTime > 0 and newMonthlyNextDayTime or NextDayTime
                PlayerData.MonthlyCardLastActiveTime = NowTimestamp
                PlayerData.PlayerAttributes = type(PlayerData.PlayerAttributes) == "table" and PlayerData.PlayerAttributes or {} -- 本次保存的玩家属性表
                PlayerData.PlayerAttributes.MonthlyCard = monthlyAppliedCard
                PlayerData[MONTHLY_DAILY_CLAIM_DATE_KEY] = NowDateStr
                UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, 'MonthlyCard', monthlyAppliedCard)
                ugcprint("【PlayerGetMSCard+Execute】分支: 月卡每日福利已发放全能营养剂, ItemID=" .. tostring(MONTHLY_CARD_DAILY_ITEM_ID) .. ", GrantCount=" .. tostring(monthlyGrantCount) .. ", RemainingDays=" .. tostring(MonthlyCard))
                -- 月卡购买礼包（打工翻倍卡+基础托管卡）自 2026-10-19 起改为「购买当次立即发放」，
                -- 每日检测不再承担礼包发放：既避免非1日购买永远不到账，也避免季卡玩家被误认为「买季卡送月卡奖励」。
                shouldRefreshCardUI = true
                cardUiRefreshSource = "MonthlyDaily"
            else
                ugcprint("【PlayerGetMSCard+Execute】错误: 月卡每日福利已发放但领取状态存档失败，保留原刷新点等待下次重试防漏发, reason=" .. tostring(monthlySaveReason))
            end
        else
            ugcprint("【PlayerGetMSCard+Execute】分支: 月卡每日福利发放失败(背包拦截/未就绪/数量校验失败)，保留原刷新点等待下次重试, ItemID=" .. tostring(MONTHLY_CARD_DAILY_ITEM_ID) .. ", GrantCount=" .. tostring(monthlyGrantCount))
        end
    elseif MonthlyCard > 0 then
        ugcprint("【PlayerGetMSCard+Execute】分支: 月卡未到下次刷新时间, MonthlyCard=" .. tostring(MonthlyCard) .. ", NextDayTime=" .. tostring(MonthlyCardNextDayTime) .. ", NowTimestamp=" .. tostring(NowTimestamp))
    end
    -- 季卡每日权益与天数扣减：与月卡同一条链路（本 Action 已注册并每日执行）。
    -- 原实现只在 Script/gamemode/MonthlyCardAndSeasonCard.lua 中，该 Action 未挂入关卡动作，
    -- 全量日志 0 次 Execute 打印，导致季卡天数永不按天递减（永不到期）且每日完美打工卡/离线托管时长永不发放。
    -- 与 MonthlyCardAndSeasonCard 通过 SeasonalCardNextDayTime 互斥，两处同时启用也不会重复发放。
    local SeasonalCard = tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, 'SeasonalCard')) or 0 -- 当前季卡剩余天数
    local SeasonalCardNextDayTime, seasonalMigrated = ResolveNextDayTime(PlayerData, "SeasonalCardNextDayTime", "SeasonalCardGetTime", NowTimestamp) -- 季卡下一次刷新时间戳
    local newSeasonalCard, seasonalGrantCount, newSeasonalNextDayTime = CalculateCardDailyGrants(NowTimestamp, SeasonalCardNextDayTime, SeasonalCard) -- 季卡补扣与补发结果
    -- 第一幂等门槛：季卡的完美打工卡会被玩家消耗掉，「背包里有卡」不能当作已领取证据；
    -- 这里统一按存档日期串判定，避免同一天重登再补一张卡、再叠一次离线托管时长。
    local seasonalClaimedToday = IsDailyClaimedToday(PlayerData, SEASONAL_DAILY_CLAIM_DATE_KEY, NowDateStr) -- 季卡今日是否已领取
    if seasonalClaimedToday then
        ugcprint("【PlayerGetMSCard+Execute】分支: 季卡今日已领取，跳过重复发放, ClaimDate=" .. tostring(PlayerData[SEASONAL_DAILY_CLAIM_DATE_KEY]) .. ", SeasonalCard=" .. tostring(SeasonalCard) .. ", GrantCount=" .. tostring(seasonalGrantCount))
        seasonalGrantCount = 0
        RepairNextDayTimeIfStale(PlayerController, PlayerData, "SeasonalCardNextDayTime", SeasonalCardNextDayTime, NowTimestamp, NextDayTime, "RepairSeasonalNextDayTime")
    end
    if seasonalGrantCount > 0 then
        -- 发奖优先：完美打工卡与离线托管时长都校验成功后才推进领取日期与 NextDayTime，失败保留原刷新点等待重试
        local dailyCardOk = true -- 全部补发日期的完美打工卡发放结果
        local dailyHoursOk = true -- 全部补发日期的离线托管时长发放结果
        for grantIndex = 1, seasonalGrantCount do
            local grantCardOk, grantHoursOk = SeasonCardBenefitHelper.GrantDailyBenefits(PlayerPawn, PlayerUID, "DailySeasonalCard:" .. NowDateStr .. ":" .. tostring(grantIndex), NowDateStr .. ":" .. tostring(grantIndex))
            dailyCardOk = dailyCardOk and grantCardOk
            dailyHoursOk = dailyHoursOk and grantHoursOk
        end
        if dailyCardOk and dailyHoursOk then
            local seasonalAppliedCard = newSeasonalCard -- 校验通过后再确认扣减后的季卡剩余天数
            local seasonalSaveOk, seasonalSaveReason = SaveCardArchivePatchWithRetry(PlayerController, "DailySeasonalCard", PlayerData, { -- 季卡每日领取状态保存结果（带并发重试）
                SeasonalCardGetTime = NowDateInfo,
                SeasonalCardNextDayTime = newSeasonalNextDayTime > 0 and newSeasonalNextDayTime or NextDayTime,
                SeasonalCardLastActiveTime = NowTimestamp,
                SeasonalCardDailyClaimDate = NowDateStr,
                PlayerAttributes = {
                    SeasonalCard = seasonalAppliedCard,
                },
            })
            if seasonalSaveOk then
                SeasonalCard = seasonalAppliedCard -- 存档成功后才提交内存中的季卡天数
                PlayerData.SeasonalCardGetTime = NowDateInfo
                PlayerData.SeasonalCardNextDayTime = newSeasonalNextDayTime > 0 and newSeasonalNextDayTime or NextDayTime
                PlayerData.SeasonalCardLastActiveTime = NowTimestamp
                PlayerData.PlayerAttributes = type(PlayerData.PlayerAttributes) == "table" and PlayerData.PlayerAttributes or {} -- 本次保存的玩家属性表
                PlayerData.PlayerAttributes.SeasonalCard = seasonalAppliedCard
                PlayerData[SEASONAL_DAILY_CLAIM_DATE_KEY] = NowDateStr
                UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, 'SeasonalCard', seasonalAppliedCard)
                ugcprint("【PlayerGetMSCard+Execute】分支: 季卡每日权益已发放, SeasonalCard=" .. tostring(SeasonalCard) .. ", GrantCount=" .. tostring(seasonalGrantCount) .. ", PerfectWorkCardOk=" .. tostring(dailyCardOk) .. ", OfflineHoursOk=" .. tostring(dailyHoursOk))
                shouldRefreshCardUI = true
                cardUiRefreshSource = cardUiRefreshSource == "" and "SeasonalDaily" or "MonthlyAndSeasonalDaily"
            else
                ugcprint("【PlayerGetMSCard+Execute】错误: 季卡每日权益已发放但领取状态存档失败，保留原刷新点等待下次重试防漏发, reason=" .. tostring(seasonalSaveReason))
            end
        else
            ugcprint("【PlayerGetMSCard+Execute】分支: 季卡每日权益发放失败(背包拦截/未就绪/属性写入失败/数量校验失败)，保留原刷新点等待下次重试, GrantCount=" .. tostring(seasonalGrantCount) .. ", PerfectWorkCardOk=" .. tostring(dailyCardOk) .. ", OfflineHoursOk=" .. tostring(dailyHoursOk))
        end
    elseif SeasonalCard > 0 then
        ugcprint("【PlayerGetMSCard+Execute】分支: 季卡无需发放每日权益, SeasonalCard=" .. tostring(SeasonalCard) .. ", NextDayTime=" .. tostring(SeasonalCardNextDayTime) .. ", NowTimestamp=" .. tostring(NowTimestamp))
    end
    -- 月卡/季卡每日权益统一 UI 刷新：两个分支都结算完后只创建一次 YueKa，避免双弹窗。
    if shouldRefreshCardUI then
        if GameState then
            local cardUiRpcOk, cardUiRpcErr = pcall(function()
                UnrealNetwork.CallUnrealRPC(PlayerController, GameState, "OnMonthlyCardChanged", MonthlyCard, SeasonalCard)
            end)
            if cardUiRpcOk then
                ugcprint("【PlayerGetMSCard+Execute】数据: 月卡/季卡每日权益统一弹窗已发送, Source=" .. tostring(cardUiRefreshSource) .. ", MonthlyCard=" .. tostring(MonthlyCard) .. ", SeasonalCard=" .. tostring(SeasonalCard))
            else
                ugcprint("【PlayerGetMSCard+Execute】错误: 月卡/季卡每日权益统一弹窗RPC失败, Source=" .. tostring(cardUiRefreshSource) .. ", Error=" .. tostring(cardUiRpcErr))
            end
        else
            ugcprint("【PlayerGetMSCard+Execute】警告: GameState为空，跳过月卡/季卡统一弹窗, Source=" .. tostring(cardUiRefreshSource))
        end
    else
        ugcprint("【PlayerGetMSCard+Execute】分支: 本次无月卡/季卡每日权益发放，不触发统一弹窗")
    end
    if monthlyMigrated or seasonalMigrated then
        ugcprint("【PlayerGetMSCard+Execute】数据: 已从旧领取日期迁移到 NextDayTime, MonthlyMigrated=" .. tostring(monthlyMigrated) .. ", SeasonalMigrated=" .. tostring(seasonalMigrated))
    end
    -- 在线跨天定时器缓存：记录两种卡中最早的下一次刷新时间与本次完整检查时间
    local effectiveMonthlyNextDayTime = MonthlyCard > 0 and (PlayerData.MonthlyCardNextDayTime or MonthlyCardNextDayTime) or 0 -- 月卡下一次刷新时间戳
    local effectiveSeasonalNextDayTime = SeasonalCard > 0 and (PlayerData.SeasonalCardNextDayTime or SeasonalCardNextDayTime) or 0 -- 季卡下一次刷新时间戳
    RefreshOnlineNextCheckTime(PlayerController, effectiveMonthlyNextDayTime, effectiveSeasonalNextDayTime)
    PlayerController._MonthlySeasonCardLastFullCheckTime = NowTimestamp -- 本次完整检查时间戳（供无有效刷新点时的兜底检查）
    ugcprint("【PlayerGetMSCard+Execute】出口: executeSucceeded=true")
    return true
end

--[[
-- 需要勾选Action的EnableTick，才会执行Update
-- 触发器激活后，将在每个tick执行Action的Update，直到self.bEnableActionTick为false
function PlayerGetMSCard:Update(DeltaSeconds)

end
]]


--[[
    ========== 购买月卡/季卡回调（服务端 + 客户端共用） ==========
    bSucceeded   : 购买是否成功
    PlayerKey     : 玩家标识
    CommodityID   : 商品ID（1020=月卡，1021=季卡）
    Count         : 购买数量
    UID           : 玩家UID
    ProductID     : 商品配置ID
]]
--- 处理月卡或季卡商品购买结果，并在服务端发放权益和保存领取状态
--- @param self PlayerGetMSCard 月卡季卡购买处理实例
--- @param bSucceeded boolean 商品购买是否成功
--- @param PlayerKey number 购买玩家Key
--- @param CommodityID number 商品ID，1020为月卡、1021为季卡
--- @param Count number 购买数量
--- @param UID number 玩家UID
--- @param ProductID number 商品配置ID
--- @return nil 无返回值
function PlayerGetMSCard:OnBuyMonthOrSeasonCard(bSucceeded, PlayerKey, CommodityID, Count, UID, ProductID)
    --[[ output log disabled ]]
    local PlayerController = UGCGameSystem.GetPlayerControllerByPlayerKey(PlayerKey) -- 本次购买结果所属玩家控制器
    local hasAuthority = PlayerController and PlayerController:HasAuthority() or false -- 本次回调是否运行在玩家服务端权威控制器
    --[[ output log disabled ]]

    if bSucceeded then
        --[[ output log disabled ]]
        if PlayerController and hasAuthority then
            --[[ output log disabled ]]
            local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController) -- 购买玩家Pawn，用于写入卡天数、上限与发放物品
            if PlayerPawn then
                --[[ output log disabled ]]
                local NowTimestamp = TimeUtils.GetCurrentTimeSec() -- 当前服务器时间戳
                local NowDateInfo, NowDateStr = GetCurrentDateInfo() -- 当前日期结构与格式化日期字符串
                local NextDayTime = GetNextDayTime(NowTimestamp) -- 当前签到模板口径下的下一次刷新时间戳
                --[[ output log disabled ]]

        -- 读取玩家存档（获取上次领取时间）
        local archiveReadOk, archiveDataOrError = pcall(function() -- 购买回调中的玩家存档读取结果
            return UGCPlayerStateSystem.GetPlayerArchiveData(UID)
        end)
        local PlayerData = archiveReadOk and type(archiveDataOrError) == "table" and archiveDataOrError or {} -- 当前玩家月卡/季卡领取与属性存档数据
        --[[ output log disabled ]]
        if not archiveReadOk then
            ugcprint("【PlayerGetMSCard+OnBuyMonthOrSeasonCard】错误: 读取购买玩家存档异常, Error=" .. tostring(archiveDataOrError))
        elseif type(archiveDataOrError) ~= "table" then
            ugcprint("【PlayerGetMSCard+OnBuyMonthOrSeasonCard】分支: 购买玩家无存档，使用空表初始化")
        end
        if CommodityID == 1020 then
            --[[ output log disabled ]]
            -- ========== 月卡：先判断是否发奖励，再统一赋值 ==========
            local MonthlyCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, 'MonthlyCard') or 0 -- 购买前玩家剩余月卡天数
            --[[ output log disabled ]]
            local NewMonthlyCard = MonthlyCard + 30 * Count -- 本次购买叠加后的月卡天数
            --[[ output log disabled ]]
            PlayerData.EverBoughtMonthlyCard = true
            -- 检查月卡今天是否已领取（只判断日期，不判断天数）
            local MonthlyCardNextDayTime = ResolveNextDayTime(PlayerData, "MonthlyCardNextDayTime", "MonthlyCardGetTime", NowTimestamp) -- 月卡下一次刷新时间戳
            local monthlyClaimedToday = IsDailyClaimedToday(PlayerData, MONTHLY_DAILY_CLAIM_DATE_KEY, NowDateStr) -- 月卡今日是否已领取（同日连买不重复发当日奖励）
            --[[ output log disabled ]]
            if not monthlyClaimedToday and NowTimestamp >= MonthlyCardNextDayTime then
                -- 购买当天按「每日」口径发放当日每日奖励（全能营养剂）；购买礼包不再参与此判断（修复「每日领取奖励不到账」）
                local monthlyDailyAddOk = BackpackCapacityHelper.TryAddItem(PlayerPawn, MONTHLY_CARD_DAILY_ITEM_ID, Count, "PlayerGetMSCard.BuyMonthly") -- 【项5】容量前置拦截
                ugcprint("【PlayerGetMSCard+OnBuyMonthOrSeasonCard】数据: 月卡购买当日每日奖励发放, ItemID=" .. tostring(MONTHLY_CARD_DAILY_ITEM_ID) .. ", Count=" .. tostring(Count) .. ", AddOk=" .. tostring(monthlyDailyAddOk))
                -- 月卡购买礼包不再绑定每月1日，统一在下方「统一赋值」之后按购买份数发放
                if monthlyDailyAddOk then
                    --[[ output log disabled ]]
                    -- 购买当天只标记「今日已领取」，不扣减天数：天数统一由每日跨日检测消耗，保证 30 天有效期完整（修复购买当天 30→29）
                    ugcprint("【PlayerGetMSCard+OnBuyMonthOrSeasonCard】关键数据: 月卡购买后剩余天数=" .. tostring(NewMonthlyCard) .. ", 今日已标记领取, 不扣减当天天数")
                    --[[ output log disabled ]]
                    PlayerData.MonthlyCardGetTime = NowDateInfo
                    PlayerData.MonthlyCardNextDayTime = NextDayTime
                    PlayerData.MonthlyCardLastActiveTime = NowTimestamp
                    PlayerData[MONTHLY_DAILY_CLAIM_DATE_KEY] = NowDateStr
                else
                    -- 当日奖励未到账时不标记领取，让读档补检按每日口径重新发放，避免永久漏发
                    ugcprint("【PlayerGetMSCard+OnBuyMonthOrSeasonCard】错误: 月卡购买当日每日奖励发放失败，暂不标记今日已领取, ItemID=" .. tostring(MONTHLY_CARD_DAILY_ITEM_ID) .. ", Count=" .. tostring(Count))
                end
                -- 购买月卡成功，弹出TiShi提示
                UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "FWDRPC_Call", "ClientShowTiShi", "成功购买月卡")
            else
                UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "FWDRPC_Call", "ClientShowTiShi", "成功购买月卡")
            end
            -- 购买后刷新在线跨天检查缓存：保证在线定时器在下一次刷新点触发每日检测
            local cachedMonthlyNextCheckTime = tonumber(PlayerController._MonthlySeasonCardNextCheckTime) or 0 -- 当前缓存的最近刷新时间戳
            if cachedMonthlyNextCheckTime == 0 or NextDayTime < cachedMonthlyNextCheckTime then
                PlayerController._MonthlySeasonCardNextCheckTime = NextDayTime
            end
            -- 统一赋值，只触发一次回调
            UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, 'MonthlyCard', NewMonthlyCard)
            -- 月卡商品内容：购买当次立即发放 打工翻倍卡×1 + 基础托管卡×1（每购买1张发1套，失败项进入待补发队列）
            local monthlyGiftOk, monthlyGiftFailed = GrantCardPurchaseItems(PlayerController, PlayerPawn, PlayerData, MONTHLY_CARD_PURCHASE_ITEMS, Count, "MonthlyPurchase") -- 月卡购买礼包发放结果
            ugcprint("【PlayerGetMSCard+OnBuyMonthOrSeasonCard】数据: 月卡购买礼包发放完成, AllGranted=" .. tostring(monthlyGiftOk) .. ", FailedCount=" .. tostring(monthlyGiftFailed))
            local boostSyncOk, boostDataChanged = SyncMonthlyBoost(PlayerController, PlayerPawn, PlayerData, NewMonthlyCard, NowDateInfo, NowDateStr) -- 购买后月卡助力上限同步结果
            if not boostSyncOk then
                ugcprint("【PlayerGetMSCard+OnBuyMonthOrSeasonCard】错误: 购买后月卡助力上限同步失败")
            elseif boostDataChanged then
                ugcprint("【PlayerGetMSCard+OnBuyMonthOrSeasonCard】关键数据: 购买后已同步月卡助力上限")
            else
                ugcprint("【PlayerGetMSCard+OnBuyMonthOrSeasonCard】分支: 玩家原本已有月卡，不重复增加助力上限")
            end
            --[[ output log disabled ]]
            local titleUnlocked = UnlockMonthlyCardTitle(PlayerController, PlayerData) -- 本次月卡购买对应称号解锁结果
            --[[ output log disabled ]]
            PlayerData.PlayerAttributes = type(PlayerData.PlayerAttributes) == "table" and PlayerData.PlayerAttributes or {} -- 购买月卡后立即保存的玩家属性表
            PlayerData.PlayerAttributes.MonthlyCard = NewMonthlyCard
            local monthlyPurchaseSaveOk, monthlyPurchaseSaveReason = SaveCardArchivePatchWithRetry(PlayerController, "PurchaseMonthlyCard", PlayerData) -- 月卡购买存档结果（带并发重试）
            if not monthlyPurchaseSaveOk then
                ugcprint("【PlayerGetMSCard+OnBuyMonthOrSeasonCard】错误: 月卡购买存档失败, reason=" .. tostring(monthlyPurchaseSaveReason) .. ", titleUnlocked=" .. tostring(titleUnlocked))
            end
        elseif CommodityID == 1021 then
            --[[ output log disabled ]]
            -- ========== 季卡：先判断是否发奖励，再统一赋值 ==========
            local SeasonalCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, 'SeasonalCard') or 0 -- 购买前玩家剩余季卡天数
            --[[ output log disabled ]]
            local NewSeasonalCard = SeasonalCard + 90 * Count -- 本次购买叠加后的季卡天数
            --[[ output log disabled ]]

            -- 检查季卡今天是否已领取
            local SeasonalCardNextDayTime = ResolveNextDayTime(PlayerData, "SeasonalCardNextDayTime", "SeasonalCardGetTime", NowTimestamp) -- 季卡下一次刷新时间戳
            local seasonalClaimedToday = IsDailyClaimedToday(PlayerData, SEASONAL_DAILY_CLAIM_DATE_KEY, NowDateStr) -- 季卡今日是否已领取（同日连买不重复发当日权益）
            --[[ output log disabled ]]

            if not seasonalClaimedToday and NowTimestamp >= SeasonalCardNextDayTime then
                --[[ output log disabled ]]
                -- 季卡购买礼包统一在下方「统一赋值」之后发放：每次购买都发，不受当日是否已领取每日权益影响
                -- 购买当天同步发放季卡权益：离线托管时长（与每日领取同口径，靠 SeasonalCardGetTime 互斥避免重复）
                -- 购买当天按「每日」口径发放当日全部季卡每日权益（完美打工卡 8310013 + 离线托管时长），修复购买当天漏发完美打工卡
                local purchaseCardOk, purchaseHoursOk = SeasonCardBenefitHelper.GrantDailyBenefits(PlayerPawn, UID, "PurchaseSeasonalCard:" .. NowDateStr, NowDateStr .. ":1") -- 购买当天季卡每日权益发放结果
                if purchaseCardOk and purchaseHoursOk then
                    -- 购买当天只标记「今日已领取」，不扣减天数：天数统一由每日跨日检测消耗，保证 90 天有效期完整（修复购买当天 90→89）
                    ugcprint("【PlayerGetMSCard+OnBuyMonthOrSeasonCard】关键数据: 季卡购买后剩余天数=" .. tostring(NewSeasonalCard) .. ", 今日已标记领取, 不扣减当天天数")
                    --[[ output log disabled ]]
                    PlayerData.SeasonalCardGetTime = NowDateInfo
                    PlayerData.SeasonalCardNextDayTime = NextDayTime
                    PlayerData.SeasonalCardLastActiveTime = NowTimestamp
                    PlayerData[SEASONAL_DAILY_CLAIM_DATE_KEY] = NowDateStr
                else
                    -- 当日权益未完整到账时不标记领取，让读档补检按每日口径重新发放，避免永久漏发
                    ugcprint("【PlayerGetMSCard+OnBuyMonthOrSeasonCard】错误: 季卡购买当日权益发放失败，暂不标记今日已领取, PerfectWorkCardOk=" .. tostring(purchaseCardOk) .. ", OfflineHoursOk=" .. tostring(purchaseHoursOk))
                end
                -- 购买季卡成功，弹出TiShi提示
                UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "FWDRPC_Call", "ClientShowTiShi", "成功购买季卡")
            else
                UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "FWDRPC_Call", "ClientShowTiShi", "成功购买季卡")
            end
            -- 购买后刷新在线跨天检查缓存：保证在线定时器在下一次刷新点触发每日检测
            local cachedSeasonalNextCheckTime = tonumber(PlayerController._MonthlySeasonCardNextCheckTime) or 0 -- 当前缓存的最近刷新时间戳
            if cachedSeasonalNextCheckTime == 0 or NextDayTime < cachedSeasonalNextCheckTime then
                PlayerController._MonthlySeasonCardNextCheckTime = NextDayTime
            end
            -- 统一赋值，只触发一次回调
            UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, 'SeasonalCard', NewSeasonalCard)
            -- 季卡商品内容：购买当次立即发放 打工收益卡×1 + 高级托管卡×1（每购买1张发1套，失败项进入待补发队列）
            local seasonalGiftOk, seasonalGiftFailed = GrantCardPurchaseItems(PlayerController, PlayerPawn, PlayerData, SEASON_CARD_PURCHASE_ITEMS, Count, "SeasonPurchase") -- 季卡购买礼包发放结果
            ugcprint("【PlayerGetMSCard+OnBuyMonthOrSeasonCard】数据: 季卡购买礼包发放完成, AllGranted=" .. tostring(seasonalGiftOk) .. ", FailedCount=" .. tostring(seasonalGiftFailed))
            --[[ output log disabled ]]
            local currentWorkMaxCount = tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "WorkMaxCount")) or 100 -- 购买前的打工次数上限，未初始化时按基础值100迁移
            if currentWorkMaxCount <= 0 then
                --[[ output log disabled ]]
                currentWorkMaxCount = 100
            else
                --[[ output log disabled ]]
            end
            local seasonWorkMaxCount = 500 -- 季卡生效时的固定打工次数上限，基础100加季卡权益400
            local newWorkMaxCount = math.max(currentWorkMaxCount, seasonWorkMaxCount) -- 购买后的打工次数上限，重复购买不重复叠加
            --[[ output log disabled ]]
            UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "WorkMaxCount", newWorkMaxCount)
            --[[ output log disabled ]]

            PlayerData.PlayerAttributes = PlayerData.PlayerAttributes or {} -- 本次立即保存使用的玩家属性存档表
            PlayerData.PlayerAttributes.WorkMaxCount = newWorkMaxCount
            PlayerData.PlayerAttributes.SeasonalCard = NewSeasonalCard
            --[[ output log disabled ]]

            local seasonalPurchaseSaveOk, seasonalPurchaseSaveReason = SaveCardArchivePatchWithRetry(PlayerController, "PurchaseSeasonalCard", PlayerData) -- 季卡购买存档结果（带并发重试）
            if not seasonalPurchaseSaveOk then
                ugcprint("【PlayerGetMSCard+OnBuyMonthOrSeasonCard】错误: 季卡购买存档失败, reason=" .. tostring(seasonalPurchaseSaveReason))
            end
        else
            --[[ output log disabled ]]
        end
            else
                ugcprint("【PlayerGetMSCard+OnBuyMonthOrSeasonCard】错误: PlayerPawn为空，无法发放卡权益")
            end
        else
            --[[ output log disabled ]]
        end
    else
        ugcprint("【PlayerGetMSCard+OnBuyMonthOrSeasonCard】分支: 商品购买失败，不发放任何权益")
    end
    --[[ output log disabled ]]
end

-- 商品ID(CommodityID) -> 宠物资产路径 映射表
local PetPathMap = {
    [1031] = { Path = "Asset/Blueprint/Prefabs/Monsters/rabbit/rabbitA/rabbitA_C", Icon = "Image/Pet/CloudBall", Name = "云球球" },
    [1032] = { Path = "Asset/Blueprint/Prefabs/Monsters/DUCK/DUCKA/DUCKA_C", Icon = "Image/Pet/CloudFluff", Name = "云绒绒" },
    [1033] = { Path = "Asset/Blueprint/Prefabs/Monsters/chike/chicken/chicken_C", Icon = "Image/Pet/CloudHop", Name = "云踏踏" },
    [1034] = { Path = "Asset/Blueprint/Prefabs/Monsters/Cat/CatB/CatB_C", Icon = "Image/Pet/BrownBall", Name = "咩棕棕" },
    [1035] = { Path = "Asset/Blueprint/Prefabs/Monsters/chike/chickA/chickA_C", Icon = "Image/Pet/InkBall", Name = "墨咩咩" },
    [1036] = { Path = "Asset/Blueprint/Prefabs/Monsters/Dog/DogB/DogB_C", Icon = "Image/Pet/InkLamb", Name = "墨坨坨" },
    [1037] = { Path = "Asset/Blueprint/Prefabs/Monsters/Goat/GoatB/GoatB_C", Icon = "Image/Pet/InkSheep", Name = "墨羊羊" },
    [1038] = { Path = "Asset/Blueprint/Prefabs/Monsters/DUCK/DUCKB/DUCKB_C", Icon = "Image/Pet/MilkBaby", Name = "奶嘟嘟" },
    [1039] = { Path = "Asset/Blueprint/Prefabs/Monsters/Goat/GoatA/GoatA_C", Icon = "Image/Pet/MilkFluff", Name = "奶绒绒" },
    [1040] = { Path = "Asset/Blueprint/Prefabs/Monsters/Goat/GoatC/GoatC_C", Icon = "Image/Pet/PiggyProfile", Name = "小猪" },
    [1041] = { Path = "Asset/Blueprint/Prefabs/Monsters/Alpaca/AlpaceB/AlpaceB_C", Icon = "Image/Pet/PeachFluff", Name = "桃绵绵" },
    [1042] = { Path = "Asset/Blueprint/Prefabs/Monsters/sheep/sheepC/sheepC_C", Icon = "Image/Pet/BrownLamb", Name = "棕团团" },
    [1043] = { Path = "Asset/Blueprint/Prefabs/Monsters/COW/COW/COW_C", Icon = "Image/Pet/BrownPony", Name = "棕小马" },
    [1044] = { Path = "Asset/Blueprint/Prefabs/Monsters/Cat/CatA/CatA_C", Icon = "Image/Pet/BrownCandy", Name = "棕糖糖" },
    [1045] = { Path = "Asset/Blueprint/Prefabs/Monsters/sheep/sheepA/sheepA_C", Icon = "Image/Pet/GrayGlutinous", Name = "灰糯仔" },
    [1046] = { Path = "Asset/Blueprint/Prefabs/Monsters/PIG/PIGA/PIGA_C", Icon = "Image/Pet/WhiteGlutinous", Name = "白糯糯" },
    [1047] = { Path = "Asset/Blueprint/Prefabs/Monsters/sheep/sheepB/sheepB_C", Icon = "Image/Pet/RedCuckoo", Name = "红咕咕" },
    [1048] = { Path = "Asset/Blueprint/Prefabs/Monsters/Alpaca/AlpaceA/AlpaceA_C", Icon = "Image/Pet/GreenSprout", Name = "绿丫丫" },
    [1049] = { Path = "Asset/Blueprint/Prefabs/Monsters/horse/horseB/horseB_C", Icon = "Image/Pet/FlowerGlutinous", Name = "花糯咪" },
    [1050] = { Path = "Asset/Blueprint/Prefabs/Monsters/rabbit/rabbitB/rabbitB_C", Icon = "Image/Pet/YolkYolk", Name = "蛋黄黄" },
    [1051] = { Path = "Asset/Blueprint/Prefabs/Monsters/Dog/DogA/DogA_C", Icon = "Image/Pet/HornSheep", Name = "角角羊" },
    [1052] = { Path = "Asset/Blueprint/Prefabs/Monsters/horse/horseA/horseA_C", Icon = "Image/Pet/YellowCuckoo", Name = "黄咕咕" },
}

-- bSucceeded   : 购买是否成功
-- PlayerKey     : 玩家标识
-- CommodityID   : 商品ID
-- Count         : 购买数量
-- UID           : 玩家UID
-- ProductID     : 商品配置ID（用于映射宠物路径）
function PlayerGetMSCard:OnBuyPet(bSucceeded, PlayerKey, CommodityID, Count, UID, ProductID)
    --[[ output log disabled ]]
    --[[ output log disabled ]]


    if not bSucceeded then
        ugcprint("购买失败，直接返回")
        return
    end
    if UGCGameSystem.IsServer() then
        local PlayerState = UGCGameSystem.GetPlayerStateByPlayerKey(PlayerKey)
        if not PlayerState then
            ugcprint("[OnBuyPet] 错误: 无法获取PlayerState")
            return
        end
        local PetInfo = PetPathMap[CommodityID]
        if not PetInfo then
            ugcprint("[OnBuyPet] 警告: CommodityID " .. tostring(CommodityID) .. " 未配置宠物路径，跳过生成")
            return
        end
        --[[ output log disabled ]]
        if PlayerKey ~= self.PlayerKey then
            return
        end
        local ItemData = UGCGameSystem.GetTableDataByRowName(
            UGCGameSystem.GetUGCResourcesFullPath('Asset/Data/Table/Customized/PetData.PetData'), tostring(CommodityID))
        --[[ output log disabled ]]
        PlayerState:SpawnPet(ItemData.PetPath, { X = 0, Y = 0, Z = 0 }, { X = 1.0, Y = 1.0, Z = 1.0 }, ItemData.Name,
            ItemData.IconPath)
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
end

return PlayerGetMSCard
