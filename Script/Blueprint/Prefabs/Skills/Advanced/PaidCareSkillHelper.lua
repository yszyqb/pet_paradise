local AttributeHelper = require("Script.Common.Attribute.AttributeHelper")
local PetSkillTargetHelper = require("Script.Common.Utils.PetSkillTargetHelper")

local PaidCareSkillHelper = {}
local NO_TARGET_TIP = "未选中宠物目标"
local DUPLICATE_TIP_SUPPRESS_WINDOW = 0.2
local PET_STATUS_MAX_ATTRIBUTE_MAP = { -- 宠物四项当前属性到宠物Actor上限属性的映射
    HP = "PetHealthMaxAdd",
    Hunger = "PetHungerMaxAdd",
    Mood = "PetMoodMaxAdd",
    Cleanliness = "PetCleanMaxAdd",
}

--- 读取宠物Actor四项状态对应的自定义上限。
---@param target AActor 目标宠物Actor
---@param attributeName string 当前状态属性名
---@return number maxValue 宠物状态上限
local function GetPetStatusMaxValue(target, attributeName)
    local maxAttributeName = PET_STATUS_MAX_ATTRIBUTE_MAP[attributeName] -- 当前状态对应的上限属性名
    if not maxAttributeName then
        return 0
    end

    local readOk, readResult = pcall(function()
        return UGCAttributeSystem.GetGameAttributeValue(target, maxAttributeName)
    end)
    local maxValue = readOk and tonumber(readResult) or nil -- 宠物Actor上记录的状态上限
    if maxValue == nil or maxValue <= 0 then
        ugcprint("【PaidCareSkillHelper+GetPetStatusMaxValue】分支: 上限无效，回退100, target=" .. tostring(target) .. ", Attribute=" .. tostring(attributeName) .. ", MaxAttribute=" .. tostring(maxAttributeName) .. ", RawValue=" .. tostring(readResult))
        return 100
    end

    ugcprint("【PaidCareSkillHelper+GetPetStatusMaxValue】数据: target=" .. tostring(target) .. ", Attribute=" .. tostring(attributeName) .. ", MaxAttribute=" .. tostring(maxAttributeName) .. ", MaxValue=" .. tostring(maxValue))
    return maxValue
end

-- buffPath 存储原始相对路径，使用时再通过 GetUGCResourcesFullPath 解析完整路径
local ADVANCED_CARE_CONFIGS = {
    Feed = {
        attributeName = "Hunger",
        targetField = "FeedTarget",
        targetValue = 100,
        cost = 50,
        ownerOnly = true,
        logPrefix = "[AdvancedFeed]",
        buffPath = "Asset/Blueprint/Prefabs/Buffs/Animals/Advanced/RestoreHunger.RestoreHunger_C",
    },
    Clean = {
        attributeName = "Cleanliness",
        targetField = "CleanTarget",
        targetValue = 100,
        cost = 30,
        ownerOnly = true,
        logPrefix = "[AdvancedClean]",
        buffPath = "Asset/Blueprint/Prefabs/Buffs/Animals/Advanced/RestoreCleanliness.RestoreCleanliness_C",
    },
    Interact = {
        attributeName = "Mood",
        targetField = "InteractTarget",
        targetValue = 100,
        cost = 20,
        ownerOnly = true,
        logPrefix = "[AdvancedInteract]",
        buffPath = "Asset/Blueprint/Prefabs/Buffs/Animals/Advanced/RestoreMood.RestoreMood_C",
    },
}

local BASIC_CARE_CONFIGS = {
    Feed = {
        attributeName = "Hunger",
        ownerOnly = false,
        logPrefix = "[BasicFeed]",
    },
    Clean = {
        attributeName = "Cleanliness",
        ownerOnly = false,
        logPrefix = "[BasicClean]",
    },
    Interact = {
        attributeName = "Mood",
        ownerOnly = false,
        logPrefix = "[BasicInteract]",
    },
}

local function GetCareConfig(careType, isAdvanced)
    if isAdvanced then
        return PaidCareSkillHelper.GetAdvancedCareConfig(careType)
    end

    return PaidCareSkillHelper.GetBasicCareConfig(careType)
end

local function TryCall(callback)
    local success, result = pcall(callback)
    if success and result then
        return result
    end
    return nil
end

local function NormalizeOwner(candidate)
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

function PaidCareSkillHelper.GetSkillOwner(skill)
    if not skill then
        return nil
    end

    local owner = nil

    if skill.GetNetOwnerActor then
        owner = NormalizeOwner(TryCall(function()
            return skill:GetNetOwnerActor()
        end))
        if owner then
            return owner
        end
    end

    if skill.GetOwnerActor then
        owner = NormalizeOwner(TryCall(function()
            return skill:GetOwnerActor()
        end))
        if owner then
            return owner
        end
    end

    if skill.GetOwner then
        owner = NormalizeOwner(TryCall(function()
            return skill:GetOwner()
        end))
        if owner then
            return owner
        end
    end

    owner = NormalizeOwner(TryCall(function()
        return UGCActorComponentUtility.GetOwner(skill)
    end))
    if owner then
        return owner
    end

    owner = NormalizeOwner(skill.Owner)
    if owner then
        return owner
    end

    return NormalizeOwner(skill.Pawn)
end

function PaidCareSkillHelper.GetRecoveryWindow(target, attributeName, desiredValue)
    local currentValue = AttributeHelper.getValue(target, attributeName) -- 当前宠物状态值
    local maxValue = PET_STATUS_MAX_ATTRIBUTE_MAP[attributeName] and GetPetStatusMaxValue(target, attributeName) or AttributeHelper.getMaxValue(target, attributeName) -- 当前属性的实际业务上限
    local targetValue = desiredValue

    if maxValue > 0 and maxValue < targetValue then
        targetValue = maxValue
    end

    return currentValue, targetValue, maxValue
end

function PaidCareSkillHelper.TrySpendGold(playerPawn, cost)
    if not playerPawn then
        return false, 0, 0
    end

    local currentGold = AttributeHelper.getValue(playerPawn, "Gold")
    if currentGold < cost then
        return false, currentGold, currentGold
    end

    AttributeHelper.addValue(playerPawn, "Gold", -cost)

    local newGold = AttributeHelper.getValue(playerPawn, "Gold")
    if playerPawn.ClientRPC then
        pcall(function()
            playerPawn:ClientRPC("SyncGold", newGold)
        end)
    end

    return true, currentGold, newGold
end

function PaidCareSkillHelper.RefundGold(playerPawn, amount)
    if not playerPawn or amount <= 0 then
        return 0
    end

    AttributeHelper.addValue(playerPawn, "Gold", amount)
    local newGold = AttributeHelper.getValue(playerPawn, "Gold")

    if playerPawn.ClientRPC then
        pcall(function()
            playerPawn:ClientRPC("SyncGold", newGold)
        end)
    end

    return newGold
end

function PaidCareSkillHelper.CanAffordGold(skill, cost)
    local ownerPawn = PaidCareSkillHelper.GetSkillOwner(skill)
    if not ownerPawn then
        return true, 0
    end

    local currentGold = AttributeHelper.getValue(ownerPawn, "Gold")
    return currentGold >= cost, currentGold
end

function PaidCareSkillHelper.ShowClientTip(message)
    if not message or message == "" or UGCGameSystem.IsServer() then
        return
    end

    pcall(function()
        UGCWidgetManagerSystem.ShowTipsUI(message)
    end)
end

function PaidCareSkillHelper.ShowClientSkillTip(skill, message)
    if not message or message == "" then
        return false
    end

    local nowSeconds = 0
    if skill then
        nowSeconds = TryCall(function()
            return UGCGameSystem.GetTimeSeconds(skill)
        end) or 0

        local lastMessage = skill.LastClientTipMessage
        local lastShowTime = skill.LastClientTipTime or 0
        if lastMessage == message and nowSeconds > 0 and (nowSeconds - lastShowTime) <= DUPLICATE_TIP_SUPPRESS_WINDOW then
            return false
        end

        skill.LastClientTipMessage = message
        skill.LastClientTipTime = nowSeconds
    end

    PaidCareSkillHelper.ShowClientTip(message)
    return true
end

function PaidCareSkillHelper.GetNoTargetTip()
    return NO_TARGET_TIP
end

function PaidCareSkillHelper.ResolveCareTarget(skill, careType, isAdvanced, persistResolvedTarget)
    local config = GetCareConfig(careType, isAdvanced)
    if not config then
        return nil, nil, nil
    end

    local target, ownerPawn = PaidCareSkillHelper.ResolveSkillTarget(skill, config.targetField, config)
    if config.targetField and persistResolvedTarget == true then
        skill[config.targetField] = target
    end

    return target, ownerPawn, config
end

function PaidCareSkillHelper.GetClientActivationTip(skill, careType, clientTip, options)
    options = options or {}
    if options.notEnoughGoldTip and options.cost then
        local canAfford = PaidCareSkillHelper.CanAffordGold(skill, options.cost)
        if not canAfford then
            return options.notEnoughGoldTip, false
        end
    end

    return clientTip, true
end

function PaidCareSkillHelper.ShowClientActivationTip(skill, careType, clientTip, options)
    local tipMessage, canProceed = PaidCareSkillHelper.GetClientActivationTip(skill, careType, clientTip, options)
    if tipMessage then
        PaidCareSkillHelper.ShowClientSkillTip(skill, tipMessage)
    end

    return canProceed
end

function PaidCareSkillHelper.ResolveCareTargetOrTip(skill, careType, options)
    options = options or {}
    if options.notEnoughGoldTip and options.cost then
        local canAfford = PaidCareSkillHelper.CanAffordGold(skill, options.cost)
        if not canAfford then
            PaidCareSkillHelper.ShowClientSkillTip(skill, options.notEnoughGoldTip)
            return nil, nil, nil
        end
    end

    local target, ownerPawn, config = PaidCareSkillHelper.ResolveCareTarget(
        skill,
        careType,
        options.isAdvanced,
        options.cacheResolvedTarget == true
    )
    if not target then
        PaidCareSkillHelper.ShowClientSkillTip(skill, NO_TARGET_TIP)
        return nil, ownerPawn, config
    end

    return target, ownerPawn, config
end

function PaidCareSkillHelper.GetAdvancedCareConfig(careType)
    return ADVANCED_CARE_CONFIGS[careType]
end

function PaidCareSkillHelper.GetBasicCareConfig(careType)
    return BASIC_CARE_CONFIGS[careType]
end

function PaidCareSkillHelper.RequestServerApplyAdvancedCare(skill, careType, targetActor)
    local config = PaidCareSkillHelper.GetAdvancedCareConfig(careType)
    if not config then
        ugcprint("[PaidCareSkill] unknown care type: " .. tostring(careType))
        return false
    end

    if UGCGameSystem.IsServer() then
        local ownerPawn = PaidCareSkillHelper.GetSkillOwner(skill)
        local target = targetActor
        if not target then
            target = PaidCareSkillHelper.ResolveSkillTarget(skill, config.targetField, config)
        end
        return PaidCareSkillHelper.TryApplyPaidRecoveryForTarget(ownerPawn, target, config)
    end

    local playerController = TryCall(function()
        return UGCGameSystem.GetLocalPlayerController()
    end)

    if not playerController then
        local ownerPawn = PaidCareSkillHelper.GetSkillOwner(skill)
        playerController = TryCall(function()
            return UGCGameSystem.GetPlayerControllerByPlayerPawn(ownerPawn)
        end)
    end

    if not playerController then
        ugcprint("[PaidCareSkill] failed to resolve local player controller for " .. tostring(careType))
        return false
    end

    UnrealNetwork.CallUnrealRPC(playerController, playerController, "KHDRPC_Call", "ServerRPC_ApplyAdvancedCare", careType, targetActor)
    return true
end

function PaidCareSkillHelper.RequestServerApplyBasicCare(skill, careType, targetActor)
    local config = PaidCareSkillHelper.GetBasicCareConfig(careType)
    if not config then
        ugcprint("[BasicCareSkill] unknown care type: " .. tostring(careType))
        return false
    end

    if UGCGameSystem.IsServer() then
        local target = targetActor
        if not target then
            target = PaidCareSkillHelper.ResolveSkillTarget(skill, nil, config)
        end
        return PaidCareSkillHelper.TryApplyBasicCareForTarget(target, config)
    end

    local playerController = TryCall(function()
        return UGCGameSystem.GetLocalPlayerController()
    end)

    if not playerController then
        local ownerPawn = PaidCareSkillHelper.GetSkillOwner(skill)
        playerController = TryCall(function()
            return UGCGameSystem.GetPlayerControllerByPlayerPawn(ownerPawn)
        end)
    end

    if not playerController then
        ugcprint("[BasicCareSkill] failed to resolve local player controller for " .. tostring(careType))
        return false
    end

    UnrealNetwork.CallUnrealRPC(playerController, playerController, "KHDRPC_Call", "ServerRPC_ApplyBasicCare", careType, targetActor)
    return true
end

function PaidCareSkillHelper.ResolveSkillTarget(skill, targetField, options)
    if not skill then
        return nil, nil
    end

    options = options or {}
    local ownerPawn = PaidCareSkillHelper.GetSkillOwner(skill)

    local candidates = {}
    candidates[#candidates + 1] = targetField and skill[targetField] or false
    candidates[#candidates + 1] = skill.CacheTarget or false
    candidates[#candidates + 1] = skill.TargetActor or false
    candidates[#candidates + 1] = skill.SelectTarget or false

    for _, candidate in ipairs(candidates) do
        if candidate and candidate ~= false then
            return candidate, ownerPawn
        end
    end

    local targetList = TryCall(function()
        return skill:GetSelectTargetActor(EPESkillSelectTarget.E_PESKILL_PickerType_AllTarget)
    end)
    if targetList and targetList[1] then
        return targetList[1], ownerPawn
    end

    local target, resolvedOwnerPawn = PetSkillTargetHelper.ResolveNearestPetForSkill(skill, {
        ownerOnly = options.ownerOnly ~= false,
        maxDistanceSqr = options.maxDistanceSqr,
    })

    return target, resolvedOwnerPawn or ownerPawn
end

function PaidCareSkillHelper.TryApplyBasicCareForTarget(target, config)
    if not target or not config then
        ugcprint("[BasicCareSkill] missing target or config, target=" .. tostring(target))
        return false
    end

    local attributeName = config.attributeName
    local currentValue = AttributeHelper.getValue(target, attributeName)
    local maxValue = PET_STATUS_MAX_ATTRIBUTE_MAP[attributeName] and GetPetStatusMaxValue(target, attributeName) or AttributeHelper.getMaxValue(target, attributeName) -- 基础护理使用宠物Actor记录的自定义上限
    local targetValue = config.targetValue or maxValue

    if maxValue > 0 and maxValue < targetValue then
        targetValue = maxValue
    end

    local newValue = targetValue
    if config.restoreAmount then
        newValue = currentValue + config.restoreAmount
        if targetValue > 0 and newValue > targetValue then
            newValue = targetValue
        end
        if maxValue > 0 and newValue > maxValue then
            newValue = maxValue
        end
    end

    if newValue < currentValue then
        newValue = currentValue
    end

    local success = false -- 基础护理写入结果
    if PET_STATUS_MAX_ATTRIBUTE_MAP[attributeName] then
        local restoreDelta = newValue - currentValue -- 基础护理通过StatusChange提交的增量
        if not target.StatusChange then
            ugcprint((config.logPrefix or "[BasicCareSkill]") .. " missing StatusChange, reject direct pet status write, attribute=" .. tostring(attributeName))
        else
            local changeOk, changeResult = pcall(function()
                return target:StatusChange(restoreDelta, attributeName)
            end)
            success = changeOk and changeResult ~= false
            ugcprint((config.logPrefix or "[BasicCareSkill]") .. " StatusChange result, attribute=" .. tostring(attributeName) .. ", delta=" .. tostring(restoreDelta) .. ", ok=" .. tostring(changeOk) .. ", result=" .. tostring(changeResult))
        end
    else
        success = AttributeHelper.setValue(target, attributeName, newValue)
    end
    if success then
        ugcprint((config.logPrefix or "[BasicCareSkill]") .. " applied, " ..
            tostring(attributeName) .. " " .. tostring(currentValue) .. " -> " .. tostring(newValue))
    else
        ugcprint((config.logPrefix or "[BasicCareSkill]") .. " failed, attribute=" ..
            tostring(attributeName) .. ", target=" .. tostring(target))
    end

    return success
end

function PaidCareSkillHelper.TryApplyPaidRecoveryForTarget(ownerPawn, target, config)
    if not config then
        return false
    end

    local logPrefix = config.logPrefix or "[PaidCareSkill]"
    if not target or not ownerPawn then
        ugcprint(logPrefix .. " missing target or owner, target=" .. tostring(target) ..
            ", owner=" .. tostring(ownerPawn))
        return false
    end

    local currentValue, targetValue = PaidCareSkillHelper.GetRecoveryWindow(
        target,
        config.attributeName,
        PET_STATUS_MAX_ATTRIBUTE_MAP[config.attributeName] and GetPetStatusMaxValue(target, config.attributeName) or config.targetValue or 100
    )

    local spent, oldGold, newGold = PaidCareSkillHelper.TrySpendGold(ownerPawn, config.cost or 0)
    if not spent then
        ugcprint(logPrefix .. " gold not enough, cost=" .. tostring(config.cost) ..
            ", currentGold=" .. tostring(oldGold))
        return false
    end

    local buffFullPath = UGCGameSystem.GetUGCResourcesFullPath(config.buffPath)
    if not buffFullPath then
        ugcprint(logPrefix .. " failed to resolve buff path: " .. tostring(config.buffPath))
        local rollbackGold = PaidCareSkillHelper.RefundGold(ownerPawn, config.cost or 0)
        return false, target, ownerPawn
    end
    local buffInstance = UGCPersistEffectSystem.AddBuffByClass(target, buffFullPath, nil, -1, 1)
    if buffInstance then
        ugcprint(logPrefix .. " applied recovery buff, " .. tostring(config.attributeName) ..
            " " .. tostring(currentValue) .. " -> " .. tostring(targetValue) ..
            ", Gold " .. tostring(oldGold) .. " -> " .. tostring(newGold))

        if buffInstance.ExternalOnApply then
            pcall(function()
                buffInstance:ExternalOnApply(target)
            end)
        end

        return true, target, ownerPawn
    end

    local rollbackGold = PaidCareSkillHelper.RefundGold(ownerPawn, config.cost or 0)
    ugcprint(logPrefix .. " failed to apply recovery buff, rolled back Gold to " ..
        tostring(rollbackGold) .. ", BuffPath=" .. tostring(config.buffPath))

    return false, target, ownerPawn
end

function PaidCareSkillHelper.TryApplyPaidRecovery(skill, config)
    if not skill or not config then
        return false
    end

    local target, ownerPawn = PaidCareSkillHelper.ResolveSkillTarget(skill, config.targetField, config)
    if config.targetField then
        skill[config.targetField] = target
    end

    return PaidCareSkillHelper.TryApplyPaidRecoveryForTarget(ownerPawn, target, config)
end

return PaidCareSkillHelper
