local CareZoneSkillHelper = {}

CareZoneSkillHelper.CARE_TYPES = {
    Feed = "Feed",
    Clean = "Clean",
    Interact = "Interact",
}

CareZoneSkillHelper.CARE_TYPE_ORDER = {
    CareZoneSkillHelper.CARE_TYPES.Feed,
    CareZoneSkillHelper.CARE_TYPES.Clean,
    CareZoneSkillHelper.CARE_TYPES.Interact,
}

CareZoneSkillHelper.EQUIP_SLOT = "Item.Equipment.Accessory"

-- 存储原始相对路径，使用时再通过 GetUGCResourcesFullPath 解析完整路径
local CARE_CONFIGS = {
    Feed = {
        basicSkillPath = "Asset/Blueprint/Prefabs/Skills/Feed.Feed_C",
        advancedSkillPath = "Asset/Blueprint/Prefabs/Skills/Advanced/Feed.Feed_C",
        advancedItemId = 8310052,
    },
    Clean = {
        basicSkillPath = "Asset/Blueprint/Prefabs/Skills/Clean.Clean_C",
        advancedSkillPath = "Asset/Blueprint/Prefabs/Skills/Advanced/Clean.Clean_C",
        advancedItemId = 8310053,
    },
    Interact = {
        basicSkillPath = "Asset/Blueprint/Prefabs/Skills/Interact.Interact_C",
        advancedSkillPath = "Asset/Blueprint/Prefabs/Skills/Advanced/Interact.Interact_C",
        advancedItemId = 8310054,
    },
}

local function TryCall(callback)
    local ok, result = pcall(callback)
    if ok then
        return result
    end

    return nil
end

local function NormalizePlayerPawn(candidate)
    if not candidate then
        return nil
    end

    local playerPawn = TryCall(function()
        return UGCGameSystem.GetPlayerPawnByPlayerController(candidate)
    end)
    if playerPawn then
        return playerPawn
    end

    playerPawn = TryCall(function()
        return UGCPlayerControllerSystem.GetPlayerCharacter(candidate)
    end)
    if playerPawn then
        return playerPawn
    end

    return candidate
end

function CareZoneSkillHelper.GetCareConfig(careType)
    return CARE_CONFIGS[careType]
end

function CareZoneSkillHelper.GetCareSkillPath(careType, isAdvanced)
    local config = CARE_CONFIGS[careType]
    if not config then
        return nil
    end

    local rawPath
    if isAdvanced then
        rawPath = config.advancedSkillPath
    else
        rawPath = config.basicSkillPath
    end

    if not rawPath then
        return nil
    end

    return UGCGameSystem.GetUGCResourcesFullPath(rawPath)
end

function CareZoneSkillHelper.GetAdvancedCareItemId(careType)
    local config = CARE_CONFIGS[careType]
    if not config then
        return nil
    end

    return config.advancedItemId
end

function CareZoneSkillHelper.GetCareTypeByAdvancedItemId(itemId)
    local normalizedItemId = tonumber(itemId)
    if not normalizedItemId then
        return nil
    end

    for careType, config in pairs(CARE_CONFIGS) do
        if config.advancedItemId == normalizedItemId then
            return careType
        end
    end

    return nil
end

function CareZoneSkillHelper.ResolveCurrentActiveCareZone(controllerState)
    if not controllerState then
        return nil
    end

    local activeCounts = controllerState.ActiveCareZoneCounts or {}
    local lastEnteredCareZone = controllerState.LastEnteredCareZone
    local careZoneEnterSerials = controllerState.CareZoneEnterSerials or {}

    if lastEnteredCareZone and (activeCounts[lastEnteredCareZone] or 0) > 0 then
        return lastEnteredCareZone
    end

    local newestCareType = nil
    local newestSerial = nil
    for _, careType in ipairs(CareZoneSkillHelper.CARE_TYPE_ORDER) do
        if (activeCounts[careType] or 0) > 0 then
            local enterSerial = tonumber(careZoneEnterSerials[careType]) or 0
            if newestSerial == nil or enterSerial > newestSerial then
                newestCareType = careType
                newestSerial = enterSerial
            end
        end
    end

    if newestCareType then
        return newestCareType
    end

    for _, careType in ipairs(CareZoneSkillHelper.CARE_TYPE_ORDER) do
        if (activeCounts[careType] or 0) > 0 then
            return careType
        end
    end

    return nil
end

function CareZoneSkillHelper.ClearSkillInstance(ownerPawn, skillInstance)
    if not ownerPawn or not skillInstance then
        return
    end

    pcall(function()
        UGCPersistEffectSystem.RemoveSkillInstance(ownerPawn, skillInstance)
    end)
end

function CareZoneSkillHelper.ResolvePlayerContextByActor(otherActor, actionName)
    if not otherActor then
        return nil
    end

    local playerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(otherActor)
    if not playerController then
        if actionName then
            ugcprint(string.format("[%s] player resolve failed actor=%s", actionName, tostring(otherActor)))
        end
        return nil
    end

    local playerPawn = NormalizePlayerPawn(playerController)
    local uid = UGCGameSystem.GetUIDByPlayerController(playerController)
    if not playerPawn or not uid or uid <= 0 then
        if actionName then
            ugcprint(string.format("[%s] player context invalid uid=%s pawn=%s", actionName, tostring(uid),
                tostring(playerPawn)))
        end
        return nil
    end

    return playerController, playerPawn, uid
end

function CareZoneSkillHelper.ResolvePlayerControllerFromBackpackOwner(ownerCandidate)
    if not ownerCandidate then
        return nil
    end

    local playerPawn = NormalizePlayerPawn(ownerCandidate)
    if not playerPawn then
        return nil
    end

    local playerController = TryCall(function()
        return UGCGameSystem.GetPlayerControllerByPlayerPawn(playerPawn)
    end)
    if playerController then
        return playerController, playerPawn
    end

    local normalizedPawn = TryCall(function()
        return UGCGameSystem.GetPlayerPawnByPlayerController(ownerCandidate)
    end)
    if normalizedPawn then
        return ownerCandidate, normalizedPawn
    end

    return nil
end

function CareZoneSkillHelper.ResolveItemOwnerController(itemHandle)
    if not itemHandle then
        return nil
    end

    local backpackComponent = TryCall(function()
        return UGCItemSystemV2.GetOwnBackpackComponent(itemHandle)
    end)
    if not backpackComponent then
        return nil
    end

    local owner = TryCall(function()
        return backpackComponent:GetOwner()
    end)
    if not owner then
        return nil
    end

    return CareZoneSkillHelper.ResolvePlayerControllerFromBackpackOwner(owner)
end

function CareZoneSkillHelper.TryGetEquippedItemIdBySlot(playerPawn, slotName)
    if not playerPawn or not slotName or slotName == "" then
        return nil
    end

    local candidateCalls = {
        function()
            return UGCBackpackSystemV2.GetItemDefineIDBySlot(playerPawn, slotName)
        end,
        function()
            return UGCBackpackSystemV2.GetItemDefineIDBySlotV2(playerPawn, slotName)
        end,
        function()
            return UGCBackpackSystemV2.GetEquipItemDefineIDBySlot(playerPawn, slotName)
        end,
        function()
            return UGCBackpackSystemV2.GetEquipItemDefineIDBySlotV2(playerPawn, slotName)
        end,
        function()
            return UGCBackpackSystemV2.GetSlotItemDefineID(playerPawn, slotName)
        end,
        function()
            return UGCBackpackSystemV2.GetSlotItemDefineIDV2(playerPawn, slotName)
        end,
        function()
            return UGCBackpackSystemV2.GetAttachedItemDefineIDBySlot(playerPawn, slotName)
        end,
        function()
            return UGCBackpackSystemV2.GetAttachedItemDefineIDBySlotV2(playerPawn, slotName)
        end,
    }

    for _, candidateCall in ipairs(candidateCalls) do
        local itemId = TryCall(candidateCall)
        if itemId and tonumber(itemId) and tonumber(itemId) > 0 then
            return tonumber(itemId)
        end
    end

    return nil
end

function CareZoneSkillHelper.TryGetEquippedAdvancedCareType(playerPawn)
    local equippedItemId = CareZoneSkillHelper.TryGetEquippedItemIdBySlot(playerPawn, CareZoneSkillHelper.EQUIP_SLOT)
    if not equippedItemId then
        return nil, nil
    end

    return CareZoneSkillHelper.GetCareTypeByAdvancedItemId(equippedItemId), equippedItemId
end

return CareZoneSkillHelper
