local PlayerGetMSCard = {
    -- 可配置参数定义，参数将显示在Action配置面板
    -- 例：
    -- MyIntParameter = 0
    PlayerKey = 0,
}

local TimeUtils = require("Script.Common.Utils.TimeUtils")
local ControllerExitGame = require("Script.gamemode.ControllerExitGame") -- 玩家完整存档的串行字段更新入口

--- 将月卡/季卡业务拥有的字段合并到接口返回的最新完整存档，避免旧快照覆盖其他系统数据。
--- @param PlayerController UGCPlayerController_C 玩家控制器
--- @param reason string 保存原因
--- @param sourceData table 当前月卡/季卡业务数据
--- @return boolean 是否完成保存调用
--- @return string 结果说明
local function SaveCardArchivePatch(PlayerController, reason, sourceData)
    local sourceIsTable = type(sourceData) == "table" -- 当前业务数据是否为有效table
    local hasAuthority = PlayerController and PlayerController:HasAuthority() or false -- 当前控制器是否为服务端权威实例
    ugcprint("【PlayerGetMSCard+SaveCardArchivePatch】入口: PlayerController=" .. tostring(PlayerController) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", Reason=" .. tostring(reason) .. ", SourceIsTable=" .. tostring(sourceIsTable))
    if not PlayerController or not hasAuthority or not sourceIsTable then
        ugcprint("【PlayerGetMSCard+SaveCardArchivePatch】错误: 控制器、端侧或业务数据无效")
        ugcprint("【PlayerGetMSCard+SaveCardArchivePatch】出口: saveSucceeded=false")
        return false, "控制器、端侧或业务数据无效"
    end
    local saveOk, saveReason = ControllerExitGame.UpdatePlayerArchive(PlayerController, reason, function(latestData, playerUID) -- 月卡/季卡字段更新结果与原因
        if type(sourceData.MonthlyCardGetTime) == "table" then
            latestData.MonthlyCardGetTime = sourceData.MonthlyCardGetTime
        end
        if type(sourceData.SeasonalCardGetTime) == "table" then
            latestData.SeasonalCardGetTime = sourceData.SeasonalCardGetTime
        end
        if sourceData.EverBoughtMonthlyCard ~= nil then
            latestData.EverBoughtMonthlyCard = sourceData.EverBoughtMonthlyCard == true
        end
        if sourceData.MonthlyBoostApplied ~= nil then
            latestData.MonthlyBoostApplied = sourceData.MonthlyBoostApplied == true
        end
        if type(sourceData.BoostRefreshDate) == "table" then
            latestData.BoostRefreshDate = sourceData.BoostRefreshDate
        end
        if type(sourceData.ChenHaoShuJu) == "table" and sourceData.ChenHaoShuJu.YueKa ~= nil then
            latestData.ChenHaoShuJu = type(latestData.ChenHaoShuJu) == "table" and latestData.ChenHaoShuJu or {}
            latestData.ChenHaoShuJu.YueKa = sourceData.ChenHaoShuJu.YueKa == true
        end
        local sourceAttributes = type(sourceData.PlayerAttributes) == "table" and sourceData.PlayerAttributes or {} -- 当前业务准备保存的玩家属性字段
        latestData.PlayerAttributes = type(latestData.PlayerAttributes) == "table" and latestData.PlayerAttributes or {}
        local cardAttributeNames = { "MonthlyCard", "SeasonalCard", "WorkMaxCount", "BoostLimit", "BoostNum" } -- 月卡季卡业务允许更新的玩家属性名单
        for _, attrName in ipairs(cardAttributeNames) do
            if sourceAttributes[attrName] ~= nil then
                latestData.PlayerAttributes[attrName] = sourceAttributes[attrName]
            end
        end
        ugcprint("【PlayerGetMSCard+SaveCardArchivePatch】关键数据: UID=" .. tostring(playerUID) .. ", MonthlyCard=" .. tostring(latestData.PlayerAttributes.MonthlyCard) .. ", SeasonalCard=" .. tostring(latestData.PlayerAttributes.SeasonalCard) .. ", BoostLimit=" .. tostring(latestData.PlayerAttributes.BoostLimit) .. ", BoostNum=" .. tostring(latestData.PlayerAttributes.BoostNum) .. ", MonthlyBoostApplied=" .. tostring(latestData.MonthlyBoostApplied) .. ", Reason=" .. tostring(reason))
        return true
    end)
    ugcprint("【PlayerGetMSCard+SaveCardArchivePatch】出口: saveSucceeded=" .. tostring(saveOk) .. ", saveReason=" .. tostring(saveReason))
    return saveOk, saveReason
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

local function GetCurrentDateInfo()
    -- 从时间戳通过数学公式计算UTC年/月/日（不依赖 os.date 或蓝图API）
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
    local crossedDay = savedBoostDateStr ~= NowDateStr -- 是否已经跨日，需要刷新剩余次数
    local dataChanged = false -- 本次是否产生属性或存档变化
    ugcprint("【PlayerGetMSCard+SyncMonthlyBoost】入口: PlayerController=" .. tostring(PlayerController) .. ", PlayerPawn=" .. tostring(PlayerPawn) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", MonthlyCard=" .. tostring(monthlyCardDays) .. ", MonthlyCardActive=" .. tostring(monthlyCardActive) .. ", MonthlyBoostApplied=" .. tostring(monthlyBoostApplied) .. ", BoostLimit=" .. tostring(currentBoostLimit) .. ", BoostNum=" .. tostring(currentBoostNum) .. ", SavedBoostDate=" .. tostring(savedBoostDateStr) .. ", NowDate=" .. tostring(NowDateStr))
    if not PlayerController or not PlayerPawn or not hasAuthority then
        ugcprint("【PlayerGetMSCard+SyncMonthlyBoost】错误: 玩家对象或服务端权限无效")
        ugcprint("【PlayerGetMSCard+SyncMonthlyBoost】出口: syncSucceeded=false, dataChanged=false")
        return false, false
    end
    if monthlyCardActive and not monthlyBoostApplied then
        newBoostLimit = currentBoostLimit + 15
        newBoostNum = math.min(currentBoostNum + 15, newBoostLimit)
        monthlyBoostApplied = true
        dataChanged = true
        ugcprint("【PlayerGetMSCard+SyncMonthlyBoost】分支: 月卡生效，助力上限与当天剩余助力次数同步提高15")
    elseif not monthlyCardActive and monthlyBoostApplied then
        newBoostLimit = math.max(currentBoostLimit - 15, 0)
        newBoostNum = math.min(currentBoostNum, newBoostLimit)
        monthlyBoostApplied = false
        dataChanged = true
        ugcprint("【PlayerGetMSCard+SyncMonthlyBoost】分支: 月卡失效，移除15点助力上限加成")
    else
        ugcprint("【PlayerGetMSCard+SyncMonthlyBoost】分支: 月卡助力上限状态无需变化")
    end
    if crossedDay then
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

-- 触发器激活时，将执行Action的Execute
function PlayerGetMSCard:Execute(...)
    local PlayerController = UGCGameSystem.GetPlayerControllerByPlayerKey(self.PlayerKey) -- 当前月卡季卡玩家控制器
    -- 监听月卡/季卡购买结果
    UGCCommoditySystem.BuyUGCCommodityResultDelegate:Add(self.OnBuyMonthOrSeasonCard, self)
    --监听购买宠物结果
    --UGCCommoditySystem.BuyUGCCommodityResultDelegate:Add(self.OnBuyPet, self)
    local PlayerKey = self.PlayerKey -- 当前玩家Key
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerKey(PlayerKey) -- 当前玩家Pawn
    local PlayerUID = UGCGameSystem.GetUIDByPlayerKey(PlayerKey) -- 当前玩家UID
    local hasAuthority = PlayerController and PlayerController:HasAuthority() or false -- 当前是否为服务端权威端
    ugcprint("【PlayerGetMSCard+Execute】入口: self=" .. tostring(self) .. ", PlayerController=" .. tostring(PlayerController) .. ", PlayerPawn=" .. tostring(PlayerPawn) .. ", PlayerUID=" .. tostring(PlayerUID) .. ", HasAuthority=" .. tostring(hasAuthority))
    if not hasAuthority then
        ugcprint("【PlayerGetMSCard+Execute】分支: 客户端仅注册购买结果监听，不执行存档和奖励逻辑")
        ugcprint("【PlayerGetMSCard+Execute】出口: executeSucceeded=true")
        return true
    elseif not PlayerPawn or not PlayerUID then
        ugcprint("【PlayerGetMSCard+Execute】错误: 服务端玩家Pawn或UID无效")
        ugcprint("【PlayerGetMSCard+Execute】出口: executeSucceeded=false")
        return false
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
    local NowDateInfo, NowDateStr = GetCurrentDateInfo() -- 当前UTC日期结构与字符串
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
    local MonthlyCardGetTime = PlayerData.MonthlyCardGetTime or { year = 0, month = 0, day = 0 }
    local SavedMonthlyDateStr = string.format("%04d-%02d-%02d", MonthlyCardGetTime.year, MonthlyCardGetTime.month,
        MonthlyCardGetTime.day)
    --[[ output log disabled ]]
    if SavedMonthlyDateStr ~= NowDateStr and MonthlyCard > 0 then
        MonthlyCard = MonthlyCard - 1 -- 今天已消耗1天
        PlayerData.MonthlyCardGetTime = NowDateInfo
        PlayerData.PlayerAttributes = type(PlayerData.PlayerAttributes) == "table" and PlayerData.PlayerAttributes or {} -- 本次保存的玩家属性表
        PlayerData.PlayerAttributes.MonthlyCard = MonthlyCard
        UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, 'MonthlyCard', MonthlyCard)
        local monthlySaveOk, monthlySaveReason = SaveCardArchivePatch(PlayerController, "DailyMonthlyCard", PlayerData) -- 月卡每日领取状态保存结果
        if monthlySaveOk then
            UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310012, 1)
            UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310005, 1)
            UnrealNetwork.CallUnrealRPC(PlayerController, GameState, "OnMonthlyCardChanged", MonthlyCard)
        else
            ugcprint("【PlayerGetMSCard+Execute】错误: 月卡每日领取存档失败，不发放奖励, reason=" .. tostring(monthlySaveReason))
        end
    end
    -- 季卡每日领取
    local SeasonalCard = tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, 'SeasonalCard')) or 0 -- 当前季卡剩余天数
    --[[ output log disabled ]]
    local SeasonalCardGetTime = PlayerData.SeasonalCardGetTime or { year = 0, month = 0, day = 0 }
    local SavedSeasonalDateStr = string.format("%04d-%02d-%02d", SeasonalCardGetTime.year, SeasonalCardGetTime.month,
        SeasonalCardGetTime.day)
    if SavedSeasonalDateStr ~= NowDateStr and SeasonalCard > 0 then
        SeasonalCard = SeasonalCard - 1 -- 今天已消耗1天
        PlayerData.SeasonalCardGetTime = NowDateInfo
        PlayerData.PlayerAttributes = type(PlayerData.PlayerAttributes) == "table" and PlayerData.PlayerAttributes or {} -- 本次保存的玩家属性表
        PlayerData.PlayerAttributes.SeasonalCard = SeasonalCard
        UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, 'SeasonalCard', SeasonalCard)
        local seasonalSaveOk, seasonalSaveReason = SaveCardArchivePatch(PlayerController, "DailySeasonalCard", PlayerData) -- 季卡每日领取状态保存结果
        if seasonalSaveOk then
            UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310013, 1)
            UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310015, 1)
            UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310003, 1)
            UnrealNetwork.CallUnrealRPC(PlayerController, GameState, "OnSeasonalCardChanged", SeasonalCard)
        else
            ugcprint("【PlayerGetMSCard+Execute】错误: 季卡每日领取存档失败，不发放奖励, reason=" .. tostring(seasonalSaveReason))
        end
    end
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
                local NowDateInfo, NowDateStr = GetCurrentDateInfo() -- 当前日期结构与格式化日期字符串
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
            local MonthlyCardGetTime = PlayerData.MonthlyCardGetTime or { year = 0, month = 0, day = 0 } -- 玩家上次领取月卡奖励的日期结构
            local SavedMonthlyDateStr = string.format("%04d-%02d-%02d", MonthlyCardGetTime.year, MonthlyCardGetTime
                .month, MonthlyCardGetTime.day) -- 格式化后的上次月卡领取日期
            --[[ output log disabled ]]
            if SavedMonthlyDateStr ~= NowDateStr then
                UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310012, Count)
                UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310005, Count)
                --[[ output log disabled ]]
                NewMonthlyCard = NewMonthlyCard - 1 -- 今天已消耗1天
                --[[ output log disabled ]]
                PlayerData.MonthlyCardGetTime = NowDateInfo
                -- 购买月卡成功，弹出TiShi提示
                UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "FWDRPC_Call", "ClientShowTiShi", "成功购买月卡")
            else
                UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "FWDRPC_Call", "ClientShowTiShi", "成功购买月卡")
            end
            -- 统一赋值，只触发一次回调
            UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, 'MonthlyCard', NewMonthlyCard)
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
            local monthlyPurchaseSaveOk, monthlyPurchaseSaveReason = SaveCardArchivePatch(PlayerController, "PurchaseMonthlyCard", PlayerData) -- 月卡购买存档结果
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
            local SeasonalCardGetTime = PlayerData.SeasonalCardGetTime or { year = 0, month = 0, day = 0 } -- 玩家上次领取季卡奖励的日期结构
            local SavedSeasonalDateStr = string.format("%04d-%02d-%02d", SeasonalCardGetTime.year,
                SeasonalCardGetTime.month, SeasonalCardGetTime.day) -- 格式化后的上次季卡领取日期
            --[[ output log disabled ]]

            if SavedSeasonalDateStr ~= NowDateStr then
                --[[ output log disabled ]]
                UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310013, 1)
                UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310015, 1)
                UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310003, 1)
                NewSeasonalCard = NewSeasonalCard - 1 -- 今天已消耗1天
                --[[ output log disabled ]]
                PlayerData.SeasonalCardGetTime = NowDateInfo
                -- 购买季卡成功，弹出TiShi提示
                UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "FWDRPC_Call", "ClientShowTiShi", "成功购买季卡")
            else
                UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "FWDRPC_Call", "ClientShowTiShi", "成功购买季卡")
            end
            -- 统一赋值，只触发一次回调
            UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, 'SeasonalCard', NewSeasonalCard)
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

            local seasonalPurchaseSaveOk, seasonalPurchaseSaveReason = SaveCardArchivePatch(PlayerController, "PurchaseSeasonalCard", PlayerData) -- 季卡购买存档结果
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
