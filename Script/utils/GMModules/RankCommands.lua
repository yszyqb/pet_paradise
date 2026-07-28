local Context = require("Script.utils.GMModules.Context")

UGCGameSystem.UGCRequire("ExtendResource.RankingList.OfficialPackage." .. "Script.RankingList.RankingListManager")
UGCGameSystem.UGCRequire("ExtendResource.RankingList.OfficialPackage." .. "Script.Common.Common")

local RankCommands = {}

local TARGET_RANK_IDS = { 1 }
local TEST_COUNT = 50
local TEST_UID_BASE = 98000000
local SCORE_STEP = 10
local RANK_SCORE_BASE = {
    [1] = 100,
    [2] = 200,
    [3] = 300,
}

function RankCommands.S_RankUpdateScore(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local GlobalActor = Context.GetGlobalActor()
    if not GlobalActor then
        ugcprint("[S_RankUpdateScore] 排行榜管理器未加载")
        return
    end

    local UID, RankID, Score, IsInc = string.match(param, "([^,]+),([^,]+),([^,]+),([^,]+)")
    UID = tonumber(UID)
    RankID = tonumber(RankID)
    Score = tonumber(Score)
    IsInc = tonumber(IsInc)
    if not UID or not RankID or not Score then
        ugcprint("[S_RankUpdateScore] 参数格式错误，期望: UID,RankID,Score,IsIncremental")
        return
    end

    local TargetPC = Context.GetPCByUID(UID)
    GlobalActor:UpdateScore(TargetPC, UID, RankID, Score, IsInc == 1)
    ugcprint(string.format("[S_RankUpdateScore] UID=%d RankID=%d Score=%d 累加=%s", UID, RankID, Score, tostring(IsInc == 1)))
end

function RankCommands.S_RankResetScore(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local GlobalActor = Context.GetGlobalActor()
    if not GlobalActor then
        ugcprint("[S_RankResetScore] 排行榜管理器未加载")
        return
    end

    local UID, RankID = string.match(param, "([^,]+),([^,]+)")
    UID = tonumber(UID)
    RankID = tonumber(RankID)
    if not UID or not RankID then
        ugcprint("[S_RankResetScore] 参数格式错误，期望: UID,RankID")
        return
    end

    local TargetPC = Context.GetPCByUID(UID)
    GlobalActor:UpdateScore(TargetPC, UID, RankID, 0, false)
    ugcprint(string.format("[S_RankResetScore] UID=%d RankID=%d 分数已重置为0", UID, RankID))
end

function RankCommands.S_RankViewRank(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local GlobalActor = Context.GetGlobalActor()
    if not GlobalActor then
        ugcprint("[S_RankViewRank] 排行榜管理器未加载")
        return
    end

    local UID, RankID, Cycles = string.match(param, "([^,]+),([^,]+),?([^,]*)$")
    UID = tonumber(UID)
    RankID = tonumber(RankID)
    Cycles = tonumber(Cycles) or 0
    if not UID or not RankID then
        ugcprint("[S_RankViewRank] 参数格式错误，期望: UID,RankID,RankingCycles")
        return
    end

    local PlayerRankData = GlobalActor:GetPlayerRankData(UID, RankID, Cycles)
    if PlayerRankData then
        ugcprint(string.format("[S_RankViewRank] UID=%d RankID=%d Cycles=%d | 排名=%d 分数=%d", UID, RankID, Cycles, PlayerRankData.Rank or -1, PlayerRankData.Score or 0))
    else
        ugcprint(string.format("[S_RankViewRank] UID=%d RankID=%d Cycles=%d | 无数据", UID, RankID, Cycles))
    end
end

function RankCommands.S_RankViewConfig(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local RankID = tonumber(param)
    if not RankID then
        ugcprint("[S_RankViewConfig] 参数格式错误，期望: RankID")
        return
    end

    local RankConfig = RankingListManager:GetRankConfigData(RankID)
    if not RankConfig then
        ugcprint(string.format("[S_RankViewConfig] RankID=%d 在配置表中未找到", RankID))
        return
    end

    ugcprint(string.format("[S_RankViewConfig] === RankID=%d ===", RankConfig.ID))
    ugcprint(string.format("  名称=%s 上榜人数=%d 周期=%d 排序=%d 分数格式=%d", RankConfig.TabName or "nil", RankConfig.PeopleNum or 0, RankConfig.PeriodType or 0, RankConfig.SortType or 0, RankConfig.ScoreFormatType or 0))
    ugcprint(string.format("  开始=%s 结束=%s 结算=%s", tostring(RankConfig.BeginDate), tostring(RankConfig.EndDate), tostring(RankConfig.SettleDate)))
    ugcprint(string.format("  说明: %s", RankConfig.Desc or ""))

    if RankConfig.RankAward and #RankConfig.RankAward > 0 then
        for _, AwardInfo in ipairs(RankConfig.RankAward) do
            local Items = {}
            for _, Item in ipairs(AwardInfo.AwardList or {}) do
                table.insert(Items, string.format("ID=%d x%d", Item.ItemID or 0, Item.ItemNum or 0))
            end
            ugcprint(string.format("  [%d-%d名]: %s", AwardInfo.BeginRanking or 0, AwardInfo.EndRanking or 0, table.concat(Items, ", ")))
        end
    else
        ugcprint("  无奖励配置")
    end
end

function RankCommands.S_RankQueryAll(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local GlobalActor = Context.GetGlobalActor()
    local RankListData = RankingListManager:GetLegalRankListTableData()
    if not RankListData or #RankListData == 0 then
        ugcprint("[S_RankQueryAll] 当前无激活的排行榜")
        return
    end

    ugcprint(string.format("[S_RankQueryAll] 激活排行榜数=%d", #RankListData))
    for _, Data in ipairs(RankListData) do
        local PlayerRankData = nil
        if GlobalActor then
            PlayerRankData = GlobalActor:GetPlayerRankData(0, Data.ID, 0)
        end
        ugcprint(string.format("  RankID=%d | %s | 上榜人数=%d | 周期=%d | 结束时间=%d", Data.ID, Data.TabName or "nil", Data.PeopleNum or 0, Data.PeriodType or 0, Data.EndTime or 0))
        if PlayerRankData then
            ugcprint(string.format("    排名=%d 分数=%d", PlayerRankData.Rank or -1, PlayerRankData.Score or 0))
        else
            ugcprint("    无个人数据")
        end
    end
end

function RankCommands.S_RankRequestData(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local GlobalActor = Context.GetGlobalActor()
    if not GlobalActor then
        ugcprint("[S_RankRequestData] 排行榜管理器未加载")
        return
    end

    local RankID, StartIdx, Count, Cycles = string.match(param, "([^,]+),([^,]+),([^,]+),([^,]+)")
    RankID = tonumber(RankID)
    StartIdx = tonumber(StartIdx) or 1
    Count = tonumber(Count) or 10
    Cycles = tonumber(Cycles) or 0
    if not RankID then
        ugcprint("[S_RankRequestData] 参数格式错误，期望: RankID,StartIdx,Count,RankingCycles")
        return
    end

    GlobalActor:RequestRankingListData(0, RankID, StartIdx, Count, Cycles)
    ugcprint(string.format("[S_RankRequestData] RankID=%d StartIdx=%d Count=%d Cycles=%d 已请求", RankID, StartIdx, Count, Cycles))
end

function RankCommands.S_RankClaimAward(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local GlobalActor = Context.GetGlobalActor()
    if not GlobalActor then
        ugcprint("[S_RankClaimAward] 排行榜管理器未加载")
        return
    end

    local UID, RankID = string.match(param, "([^,]+),([^,]+)")
    UID = tonumber(UID)
    RankID = tonumber(RankID)
    if not UID or not RankID then
        ugcprint("[S_RankClaimAward] 参数格式错误，期望: UID,RankID")
        return
    end

    local TargetPC = Context.GetPCByUID(UID)
    if not TargetPC then
        ugcprint(string.format("[S_RankClaimAward] 找不到玩家 UID=%d", UID))
        return
    end

    local PlayerRankData = GlobalActor:GetPlayerRankData(UID, RankID, 0)
    local Rank = PlayerRankData and (PlayerRankData.Rank or -1) or -1
    ugcprint(string.format("[S_RankClaimAward] UID=%d RankID=%d 当前排名=%d，尝试领取奖励...", UID, RankID, Rank))
    GlobalActor:ClaimRankListAward(TargetPC, RankID)
end

function RankCommands.S_RankClearAll(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local GlobalActor = Context.GetGlobalActor()
    if not GlobalActor then
        ugcprint("[S_RankClearAll] 排行榜管理器未加载")
        return
    end

    GlobalActor:PIEClearAllRankListData()
    ugcprint("[S_RankClearAll] 所有排行榜数据已清空（PIE专用）")
end

function RankCommands.S_RankAdd200TestPlayers(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local GlobalActor = Context.GetGlobalActor()
    if not GlobalActor then
        ugcprint("[S_RankAdd200TestPlayers] 排行榜管理器未加载")
        return
    end

    local TotalWriteCount = 0
    local SkippedRankIDs = {}

    for _, RankID in ipairs(TARGET_RANK_IDS) do
        local RankConfig = RankingListManager:GetRankConfigData(RankID)
        if not RankConfig then
            table.insert(SkippedRankIDs, RankID)
        else
            local BaseScore = RANK_SCORE_BASE[RankID] or (RankID * 100000)
            local RankWriteCount = 0

            for Index = 1, TEST_COUNT do
                local UID = TEST_UID_BASE + Index
                local Score = BaseScore + (TEST_COUNT - Index + 1) * SCORE_STEP
                GlobalActor:UpdateScore(PC, UID, RankID, Score, false)
                RankWriteCount = RankWriteCount + 1
            end

            TotalWriteCount = TotalWriteCount + RankWriteCount
            ugcprint(string.format("[S_RankAdd200TestPlayers] RankID=%d 注入完成，写入=%d，分数区间=[%d,%d]", RankID, RankWriteCount, BaseScore + SCORE_STEP, BaseScore + TEST_COUNT * SCORE_STEP))
        end
    end

    local SkipText = #SkippedRankIDs > 0 and table.concat(SkippedRankIDs, ",") or "无"
    ugcprint(string.format("[S_RankAdd200TestPlayers] 总写入=%d（目标榜=%d） 跳过榜ID=%s", TotalWriteCount, #TARGET_RANK_IDS, SkipText))
end

return RankCommands
