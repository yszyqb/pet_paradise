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
        --[[ output log disabled ]]
        return
    end

    local OldValue = AttributeHelper.getValue(PlayerCharacter, "Gold")
    AttributeHelper.setValue(PlayerCharacter, "Gold", GoldValue)
    --[[ output log disabled ]]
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
        --[[ output log disabled ]]
        return
    end

    local PlayerCharacter = Context.GetPlayerCharacterByPC(PC)
    if not PlayerCharacter then
        --[[ output log disabled ]]
        return
    end

    local OldValue = AttributeHelper.getValue(PlayerCharacter, "Gold")
    AttributeHelper.addValue(PlayerCharacter, "Gold", Delta)
    local NewValue = AttributeHelper.getValue(PlayerCharacter, "Gold")
    local DeltaStr = Delta > 0 and string.format("+%s", Delta) or tostring(Delta)
    --[[ output log disabled ]]
end

function GoldCommands.S_GoldViewValue(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local PlayerCharacter = Context.GetPlayerCharacterByPC(PC)
    local CurrentGold = AttributeHelper.getValue(PlayerCharacter, "Gold")
    --[[ output log disabled ]]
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
        --[[ output log disabled ]]
        return
    end

    --[[ output log disabled ]]
    --[[ output log disabled ]]
    AttributeHelper.setValue(PlayerCharacter, "Gold", InitialGold)

    --[[ output log disabled ]]

    AttributeHelper.addValue(PlayerCharacter, "Gold", AddGold)
    local FinalGold = AttributeHelper.getValue(PlayerCharacter, "Gold")
    local DeltaStr = AddGold > 0 and string.format("+%s", AddGold) or tostring(AddGold)
    --[[ output log disabled ]]

    local GlobalActor = Context.GetGlobalActor()
    if GlobalActor then
        local CurrentUID = UGCGameSystem.GetUIDByPlayerController(PC)
        local RankNames = { [1] = "日榜", [2] = "周榜", [3] = "月榜" }
        for RankID = 1, 3 do
            local PlayerRankData = GlobalActor:GetPlayerRankData(CurrentUID, RankID, 0)
            if PlayerRankData then
                --[[ output log disabled ]]
            else
                --[[ output log disabled ]]
            end
        end
    else
        --[[ output log disabled ]]
    end
end

return GoldCommands
