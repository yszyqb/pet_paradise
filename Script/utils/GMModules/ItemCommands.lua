local Context = require("Script.utils.GMModules.Context")

local ItemCommands = {}

local PET_SKILL_ITEM_IDS = {
    Clean = 8310044,
    Interact = 8310046,
    Feed = 8310045,
    AdvancedClean = 8310053,
    AdvancedInteract = 8310054,
    AdvancedFeed = 8310052,
}

local PET_SKILL_ITEM_GRANT_ORDER = {
    { Key = "Clean", ActionName = "S_GrantCleanItem" },
    { Key = "Interact", ActionName = "S_GrantInteractItem" },
    { Key = "Feed", ActionName = "S_GrantFeedItem" },
    { Key = "AdvancedClean", ActionName = "S_GrantAdvancedCleanItem" },
    { Key = "AdvancedInteract", ActionName = "S_GrantAdvancedInteractItem" },
    { Key = "AdvancedFeed", ActionName = "S_GrantAdvancedFeedItem" },
}

local function GetArrayCount(arrayValue)
    if not arrayValue then
        return 0
    end

    local ok, count = pcall(function()
        return #arrayValue
    end)
    if ok and type(count) == "number" then
        return count
    end

    if arrayValue.Num then
        local numOk, num = pcall(function()
            return arrayValue:Num()
        end)
        if numOk and type(num) == "number" then
            return num
        end
    end

    return 0
end

local function GrantPetSkillItem(PC, ItemID, Count, ActionName)
    local PlayerPawn = Context.GetPlayerPawnByPC(PC)
    if not PlayerPawn then
        --[[ output log disabled ]]
        return false
    end

    UGCBackpackSystemV2.AddItemV2(PlayerPawn, ItemID, Count)

    local UID = UGCGameSystem.GetUIDByPlayerController(PC)
    --[[ output log disabled ]]
    return true
end

function ItemCommands.S_GrantAllPetSkillItems(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    for _, ItemConfig in ipairs(PET_SKILL_ITEM_GRANT_ORDER) do
        GrantPetSkillItem(PC, PET_SKILL_ITEM_IDS[ItemConfig.Key], 1, ItemConfig.ActionName)
    end

    --[[ output log disabled ]]
end

function ItemCommands.S_GrantCleanItem(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    GrantPetSkillItem(PC, PET_SKILL_ITEM_IDS.Clean, 1, "S_GrantCleanItem")
end

function ItemCommands.S_GrantInteractItem(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    GrantPetSkillItem(PC, PET_SKILL_ITEM_IDS.Interact, 1, "S_GrantInteractItem")
end

function ItemCommands.S_GrantFeedItem(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    GrantPetSkillItem(PC, PET_SKILL_ITEM_IDS.Feed, 1, "S_GrantFeedItem")
end

function ItemCommands.S_GrantAdvancedCleanItem(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    GrantPetSkillItem(PC, PET_SKILL_ITEM_IDS.AdvancedClean, 1, "S_GrantAdvancedCleanItem")
end

function ItemCommands.S_GrantAdvancedInteractItem(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    GrantPetSkillItem(PC, PET_SKILL_ITEM_IDS.AdvancedInteract, 1, "S_GrantAdvancedInteractItem")
end

function ItemCommands.S_GrantAdvancedFeedItem(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    GrantPetSkillItem(PC, PET_SKILL_ITEM_IDS.AdvancedFeed, 1, "S_GrantAdvancedFeedItem")
end

function ItemCommands.S_PrintEquipSlots(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local playerPawn = Context.GetPlayerPawnByPC(PC)
    if not playerPawn then
        --[[ output log disabled ]]
        return
    end

    local equipSlots = UGCBackpackSystemV2.GetEquipSlots(playerPawn)
    local slotCount = GetArrayCount(equipSlots)
    if slotCount <= 0 then
        --[[ output log disabled ]]
        return
    end

    local uid = UGCGameSystem.GetUIDByPlayerController(PC)
    --[[ output log disabled ]]

    for index = 1, slotCount do
        local slotName = tostring(equipSlots[index])
        local displayName = tostring(UGCBackpackSystemV2.GetSlotDisplayName(playerPawn, slotName))
        --[[ output log disabled ]]
    end
end

return ItemCommands
