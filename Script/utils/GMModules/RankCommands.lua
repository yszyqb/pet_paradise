local Context = require("Script.utils.GMModules.Context")

-- PIE.CheckLua 校验阶段 UGCGameSystem.UGCRequire 尚未挂载，顶层直接调用会导致整个文件校验失败并弹框。
-- 这里包一层兼容：优先走引擎 UGCRequire，不可用时退回标准 require，仍失败则静默跳过（校验阶段不阻断）。
local function SafeUGCRequire(Path)
    if UGCGameSystem and UGCGameSystem.UGCRequire then
        return UGCGameSystem.UGCRequire(Path)
    end
    local LoadOk, Module = pcall(require, Path)
    return LoadOk and Module or nil
end
SafeUGCRequire("ExtendResource.RankingList.OfficialPackage." .. "Script.RankingList.RankingListManager")
SafeUGCRequire("ExtendResource.RankingList.OfficialPackage." .. "Script.Common.Common")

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
        --[[ output log disabled ]]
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
    --[[ output log disabled ]]
end

function RankCommands.S_RankResetScore(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local GlobalActor = Context.GetGlobalActor()
    if not GlobalActor then
        --[[ output log disabled ]]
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
    --[[ output log disabled ]]
end

function RankCommands.S_RankViewRank(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local GlobalActor = Context.GetGlobalActor()
    if not GlobalActor then
        --[[ output log disabled ]]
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
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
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
        --[[ output log disabled ]]
        return
    end

    --[[ output log disabled ]]
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    --[[ output log disabled ]]

    if RankConfig.RankAward and #RankConfig.RankAward > 0 then
        for _, AwardInfo in ipairs(RankConfig.RankAward) do
            local Items = {}
            for _, Item in ipairs(AwardInfo.AwardList or {}) do
                table.insert(Items, string.format("ID=%d x%d", Item.ItemID or 0, Item.ItemNum or 0))
            end
            --[[ output log disabled ]]
        end
    else
        --[[ output log disabled ]]
    end
end

function RankCommands.S_RankQueryAll(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local GlobalActor = Context.GetGlobalActor()
    local RankListData = RankingListManager:GetLegalRankListTableData()
    if not RankListData or #RankListData == 0 then
        --[[ output log disabled ]]
        return
    end

    --[[ output log disabled ]]
    for _, Data in ipairs(RankListData) do
        local PlayerRankData = nil
        if GlobalActor then
            PlayerRankData = GlobalActor:GetPlayerRankData(0, Data.ID, 0)
        end
        --[[ output log disabled ]]
        if PlayerRankData then
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
    end
end

function RankCommands.S_RankRequestData(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local GlobalActor = Context.GetGlobalActor()
    if not GlobalActor then
        --[[ output log disabled ]]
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
    --[[ output log disabled ]]
end

function RankCommands.S_RankClaimAward(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local GlobalActor = Context.GetGlobalActor()
    if not GlobalActor then
        --[[ output log disabled ]]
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
        --[[ output log disabled ]]
        return
    end

    local PlayerRankData = GlobalActor:GetPlayerRankData(UID, RankID, 0)
    local Rank = PlayerRankData and (PlayerRankData.Rank or -1) or -1
    --[[ output log disabled ]]
    GlobalActor:ClaimRankListAward(TargetPC, RankID)
end

function RankCommands.S_RankClearAll(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local GlobalActor = Context.GetGlobalActor()
    if not GlobalActor then
        --[[ output log disabled ]]
        return
    end

    GlobalActor:PIEClearAllRankListData()
    --[[ output log disabled ]]
end

function RankCommands.S_RankAdd200TestPlayers(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local GlobalActor = Context.GetGlobalActor()
    if not GlobalActor then
        --[[ output log disabled ]]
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
            --[[ output log disabled ]]
        end
    end

    local SkipText = #SkippedRankIDs > 0 and table.concat(SkippedRankIDs, ",") or "无"
    --[[ output log disabled ]]
end

return RankCommands
