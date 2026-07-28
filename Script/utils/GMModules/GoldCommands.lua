local Context = require("Script.utils.GMModules.Context")
local AttributeHelper = require("Script.Common.Attribute.AttributeHelper")

local GoldCommands = {}

function GoldCommands.S_GoldSetValue(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local GoldValue = tonumber(param)
    if not GoldValue then
        ugcprint("[S_GoldSetValue] 参数格式错误，期望: GoldValue")
        return
    end

    local PlayerCharacter = Context.GetPlayerCharacterByPC(PC)
    if not PlayerCharacter then
        ugcprint(string.format("[S_GoldSetValue] 找不到玩家角色 PC=%s", tostring(PC)))
        return
    end

    local OldValue = AttributeHelper.getValue(PlayerCharacter, "Gold")
    AttributeHelper.setValue(PlayerCharacter, "Gold", GoldValue)
    ugcprint(string.format("[S_GoldSetValue] Gold已设置为 %s（旧值=%s）", GoldValue, OldValue))
end

function GoldCommands.S_GoldAddValue(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local Delta = tonumber(param)
    if not Delta then
        ugcprint("[S_GoldAddValue] 参数格式错误，期望: Delta")
        return
    end

    if Delta == 0 then
        ugcprint("[S_GoldAddValue] Delta=0，跳过")
        return
    end

    local PlayerCharacter = Context.GetPlayerCharacterByPC(PC)
    if not PlayerCharacter then
        ugcprint(string.format("[S_GoldAddValue] 找不到玩家角色 PC=%s", tostring(PC)))
        return
    end

    local OldValue = AttributeHelper.getValue(PlayerCharacter, "Gold")
    AttributeHelper.addValue(PlayerCharacter, "Gold", Delta)
    local NewValue = AttributeHelper.getValue(PlayerCharacter, "Gold")
    local DeltaStr = Delta > 0 and string.format("+%s", Delta) or tostring(Delta)
    ugcprint(string.format("[S_GoldAddValue] Delta=%s 当前Gold=%s（旧值=%s）", DeltaStr, NewValue, OldValue))
end

function GoldCommands.S_GoldViewValue(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local PlayerCharacter = Context.GetPlayerCharacterByPC(PC)
    local CurrentGold = AttributeHelper.getValue(PlayerCharacter, "Gold")
    ugcprint(string.format("[S_GoldViewValue] 当前Gold=%s", CurrentGold))
end

function GoldCommands.S_GoldTestAll(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local InitialGold, AddGold = string.match(param, "([^,]+),([^,]+)")
    InitialGold = tonumber(InitialGold)
    AddGold = tonumber(AddGold)
    if not InitialGold or not AddGold then
        ugcprint("[S_GoldTestAll] 参数格式错误，期望: InitialGold,AddGold")
        return
    end

    local PlayerCharacter = Context.GetPlayerCharacterByPC(PC)
    if not PlayerCharacter then
        ugcprint(string.format("[S_GoldTestAll] 找不到玩家角色 PC=%s", tostring(PC)))
        return
    end

    ugcprint("S_GoldTestAll 1")
    ugcprint("InitialGold: " .. tostring(InitialGold))
    AttributeHelper.setValue(PlayerCharacter, "Gold", InitialGold)

    ugcprint("S_GoldTestAll 2")

    AttributeHelper.addValue(PlayerCharacter, "Gold", AddGold)
    local FinalGold = AttributeHelper.getValue(PlayerCharacter, "Gold")
    local DeltaStr = AddGold > 0 and string.format("+%s", AddGold) or tostring(AddGold)
    ugcprint(string.format("[S_GoldTestAll] 基准=%s Delta=%s → 最终Gold=%s", InitialGold, DeltaStr, FinalGold))

    local GlobalActor = Context.GetGlobalActor()
    if GlobalActor then
        local CurrentUID = UGCGameSystem.GetUIDByPlayerController(PC)
        local RankNames = { [1] = "日榜", [2] = "周榜", [3] = "月榜" }
        for RankID = 1, 3 do
            local PlayerRankData = GlobalActor:GetPlayerRankData(CurrentUID, RankID, 0)
            if PlayerRankData then
                ugcprint(string.format("[S_GoldTestAll] %s(RankID=%d) 排名=%d 分数=%d", RankNames[RankID], RankID, PlayerRankData.Rank or -1, PlayerRankData.Score or 0))
            else
                ugcprint(string.format("[S_GoldTestAll] %s(RankID=%d) 无数据", RankNames[RankID], RankID))
            end
        end
    else
        ugcprint("[S_GoldTestAll] 排行榜管理器未加载，跳过三榜查询")
    end
end

return GoldCommands
