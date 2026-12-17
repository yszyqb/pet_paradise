local AttributeHelper = require("Script.Common.Attribute.AttributeHelper")
local WorkTimedCardHelper = require("Script.Common.Utils.WorkTimedCardHelper")

local WorkIncomeCalculator = {}

local PERFECT_CARD_ITEM_ID = 8310013

local function TryCall(callback, defaultValue)
    local ok, result = pcall(callback)
    if ok then
        return result
    end

    return defaultValue
end

local function GetAttr(owner, attrName, defaultValue)
    if not owner or not attrName then
        return defaultValue or 0
    end

    local value = TryCall(function()
        return UGCAttributeSystem.GetGameAttributeValue(owner, attrName)
    end, nil)
    if value == nil then
        return defaultValue or 0
    end

    return value
end

local function FirstPositiveNumberAttr(owner, attrNames)
    for _, attrName in ipairs(attrNames) do
        local value = tonumber(GetAttr(owner, attrName, nil))
        if value and value > 0 then
            return value
        end
    end

    return 0
end

local function GetWorkArea(targetPet)
    if not targetPet then
        return nil
    end

    return TryCall(function()
        return targetPet.WorkArea
    end, nil)
end

local function HasPerfectWorkCard(ownerPawn)
    return (tonumber(TryCall(function()
        return UGCBackpackSystemV2.GetItemCountV2(ownerPawn, PERFECT_CARD_ITEM_ID)
    end, 0)) or 0) > 0
end

local function TryConsumePerfectWorkCard(ownerPawn)
    if not ownerPawn then
        return false
    end

    if not HasPerfectWorkCard(ownerPawn) then
        AttributeHelper.setValue(ownerPawn, "WorkPerfectCard", 0)
        return false
    end

    local defineIDs = TryCall(function()
        return UGCBackpackSystemV2.GetItemDefineIDsByIDV2(ownerPawn, PERFECT_CARD_ITEM_ID)
    end, nil)
    if defineIDs and #defineIDs > 0 then
        TryCall(function()
            UGCBackpackSystemV2.UseItemV2(ownerPawn, defineIDs[1])
        end, nil)
        return true
    end

    AttributeHelper.setValue(ownerPawn, "WorkPerfectCard", 0)
    return false
end

function WorkIncomeCalculator.GetBaseWorkValues(targetPet, workArea)
    local resolvedWorkArea = workArea or GetWorkArea(targetPet)
    local baseGold = FirstPositiveNumberAttr(targetPet, { "BaseWorkGold", "baseGold", "BasicWorkGold" })
    local baseExp = FirstPositiveNumberAttr(targetPet, { "BaseWorkExp", "baseExp", "BasicWorkExp" })
    local isSupremeArea = GetAttr(targetPet, "IsSupremeArea", 0)

    if resolvedWorkArea then
        if baseGold <= 0 then
            baseGold = FirstPositiveNumberAttr(resolvedWorkArea, { "BaseWorkGold", "baseGold", "BasicWorkGold" })
        end
        if baseExp <= 0 then
            baseExp = FirstPositiveNumberAttr(resolvedWorkArea, { "BaseWorkExp", "baseExp", "BasicWorkExp" })
        end
        if isSupremeArea == 0 then
            isSupremeArea = GetAttr(resolvedWorkArea, "IsSupremeArea", 0)
        end
    end

    return baseGold, baseExp, isSupremeArea, resolvedWorkArea
end

function WorkIncomeCalculator.Calculate(ownerPawn, targetPet, options)
    if not ownerPawn or not targetPet then
        return nil
    end

    options = options or {}
    if options.refreshCards ~= false then
        WorkTimedCardHelper.RefreshAllWorkCardStates(ownerPawn)
    end

    local baseGold, baseExp, isSupremeArea = WorkIncomeCalculator.GetBaseWorkValues(targetPet, options.workArea)

    local monthlyCard = GetAttr(ownerPawn, "MonthlyCard", 0)
    local seasonalCard = GetAttr(ownerPawn, "SeasonalCard", 0)
    local advTrust = GetAttr(ownerPawn, "AdvTrust", 0)
    local permTrust = GetAttr(ownerPawn, "PermTrust", 0)
    local luxuryGiftBag = GetAttr(ownerPawn, "LuxuryGiftBag", 0)
    local topGiftBag = GetAttr(ownerPawn, "TopGiftBag", 0)
    local workIncome = GetAttr(ownerPawn, "WorkIncome", 0)
    local workDouble = GetAttr(ownerPawn, "WorkDouble", 0)
    local workPerfectCard = GetAttr(ownerPawn, "WorkPerfectCard", 0)

    local hunger = GetAttr(targetPet, "Hunger", 0)
    local cleanliness = GetAttr(targetPet, "Cleanliness", 0)
    local health = GetAttr(targetPet, "HP", 0)
    local mood = GetAttr(targetPet, "Mood", 0)
    local size = GetAttr(targetPet, "Size", 1)
    local level = GetAttr(targetPet, "Level", 1)
    local PetProgressionCalc = require("Script.Common.Utils.PetProgressionCalc")
    local reducing = PetProgressionCalc.ResolveReducing(level, size, GetAttr(targetPet, "Reducing", 0))

    local ownerCtrl = options.controller
        or TryCall(function() return targetPet.PlayerController end, nil)
        or TryCall(function()
            return UGCGameSystem and UGCGameSystem.GetPlayerControllerByPlayerPawn
                and UGCGameSystem.GetPlayerControllerByPlayerPawn(ownerPawn) or nil
        end, nil)
    local accPools = ownerCtrl and TryCall(function() return PetProgressionCalc.GetAccountPools(ownerCtrl) end, nil) or nil

    local isPerfect = (accPools and accPools.autoCarePermanent == true)
        or (hunger >= 90 and cleanliness >= 90 and health >= 90 and mood >= 90)
    if not isPerfect and workPerfectCard == 1 then
        if options.consumePerfectCard == true then
            isPerfect = TryConsumePerfectWorkCard(ownerPawn)
        else
            isPerfect = HasPerfectWorkCard(ownerPawn)
        end
    end

    -- 商业化测试用例「打工区核心规则-等级每提升1级，打工基础收益永久提升1%」：金币侧固定 0.01。
    -- 经验侧规范未约束，沿用既有 0.02，与 Pet:CalculateWorkRates 口径保持一致。
    local levelGoldBonusRate = math.max((tonumber(level) or 1) - 1, 0) * 0.01 -- 等级带来的基础收益加成率
    local levelExpBonusRate = math.max((tonumber(level) or 1) - 1, 0) * 0.02 -- 等级带来的经验加成率
    local levelGoldBonus = baseGold * levelGoldBonusRate

    local incomeCardBonus = 0
    if workIncome ~= 0 then
        incomeCardBonus = baseGold * 0.5
    end

    local monthSeasonBaseRate = 0
    if monthlyCard ~= 0 then
        monthSeasonBaseRate = monthSeasonBaseRate + 0.2
    end
    if seasonalCard ~= 0 then
        monthSeasonBaseRate = monthSeasonBaseRate + 0.5
    end
    local monthSeasonBaseBonus = baseGold * monthSeasonBaseRate

    local perfectGoldMul = 1.0
    local perfectGoldBonus = 0
    if isPerfect then
        perfectGoldMul = 1.5
        if seasonalCard ~= 0 then
            perfectGoldMul = math.max(perfectGoldMul, 2.5)
        end
        if topGiftBag == 1 and isSupremeArea ~= 0 then
            perfectGoldMul = math.max(perfectGoldMul, 3.0)
        end
        if size == 5 then
            perfectGoldMul = math.max(perfectGoldMul, 2.0)
        end
        local petPools = TryCall(function()
            return PetProgressionCalc.GetPetPools(ownerCtrl, targetPet, accPools and { ownedPets = accPools.ownedPets } or nil)
        end, nil)
        if petPools and (tonumber(petPools.perfectMulAdd) or 0) > 0 then
            perfectGoldMul = perfectGoldMul + petPools.perfectMulAdd
        end
        perfectGoldBonus = baseGold * (perfectGoldMul - 1)
    end

    local goldSubtotal = baseGold + levelGoldBonus + incomeCardBonus + monthSeasonBaseBonus + perfectGoldBonus
    local goldMultiplier = 1.0

    if size == 5 then
        goldMultiplier = goldMultiplier * 1.3
    end
    if luxuryGiftBag == 1 then
        goldMultiplier = goldMultiplier * 1.3
    end
    if permTrust == 1 then
        goldMultiplier = goldMultiplier * 1.2
    end
    if topGiftBag == 1 and isSupremeArea ~= 0 then
        goldMultiplier = goldMultiplier * 2.0
    end
    if workDouble and workDouble > 0 then
        goldMultiplier = goldMultiplier * (2 ^ workDouble)
    end
    if reducing == 1 then
        goldMultiplier = goldMultiplier * 0.5
    end

    local expRate = 1 + levelExpBonusRate
    if size == 4 then
        expRate = expRate * 1.2
    end
    if monthlyCard ~= 0 then
        expRate = expRate * 1.3
    end
    if seasonalCard ~= 0 then
        expRate = expRate * 1.6
    end
    if advTrust ~= 0 then
        expRate = expRate * 1.3
    end
    if workDouble and workDouble > 0 then
        expRate = expRate * (2 ^ workDouble)
    end
    if reducing == 1 then
        expRate = expRate * 0.5
    end

    local finalGold = math.floor(math.max(goldSubtotal, 0) * goldMultiplier)
    local finalExp = math.floor(math.max(baseExp, 0) * expRate)
    local effectiveGoldRate = 0
    if baseGold > 0 then
        effectiveGoldRate = finalGold / baseGold
    end

    return {
        baseGold = baseGold,
        baseExp = baseExp,
        isSupremeArea = isSupremeArea,
        monthlyCard = monthlyCard,
        seasonalCard = seasonalCard,
        workIncome = workIncome,
        workDouble = workDouble,
        isPerfect = isPerfect,
        levelGoldBonus = levelGoldBonus,
        incomeCardBonus = incomeCardBonus,
        monthSeasonBaseBonus = monthSeasonBaseBonus,
        perfectGoldMul = perfectGoldMul,
        perfectGoldBonus = perfectGoldBonus,
        goldSubtotal = goldSubtotal,
        goldMultiplier = goldMultiplier,
        goldRate = effectiveGoldRate,
        effectiveGoldRate = effectiveGoldRate,
        expRate = expRate,
        finalGold = finalGold,
        finalExp = finalExp,
    }
end

return WorkIncomeCalculator
