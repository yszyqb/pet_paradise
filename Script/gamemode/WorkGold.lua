-- local WorkingArea = require("Script.Blueprint.WorkingArea.WorkingArea")
local WorkGold = { -- 玩家实体
    Pet = {},      -- 宠物实体
}
local PlayerController = nil
local TimeUtils = require("Script.Common.Utils.TimeUtils")
local PowerCharmManager = require("Script.Common.Utils.PowerCharmManager")
-- 等级掉落配置：1~10 级，每个等级对应一组物品
-- 物品格式：{物品ID, 最小数量, 最大数量}  ID为字符串"random_rare"表示随机稀有道具
local level_rewards = {
    [1] = { { 8310016, 1, 2, 10 } },                        -- 基础干粮碎片 1-2个，概率10%
    [2] = { { 8310017, 1, 2, 10 } },                        -- 便捷毛刷碎片 1-2个，概率10%
    [3] = { { 8310016, 1, 2, 15 } },                        -- 基础干粮碎片 1-2个，概率15%
    [4] = { { 8310017, 1, 1, 15 } },                        -- 便捷毛刷碎片 1个，概率15%
    [5] = { { 8310028, 1, 1, 3 }, { 8310018, 1, 2, 5 } },   -- 精致罐头碎片 1-2个,概率5%.和经验卡小碎片 1个,概率5%
    [6] = { { 8310025, 1, 1, 6 }, { 8310018, 1, 2, 7 } },   -- 精致罐头碎片 1-2个,概率7%,和打工翻倍卡碎片 1个,概率6%
    [7] = { { 8310025, 1, 2, 9 }, { 8310018, 1, 2, 10 } },  -- 精致罐头碎片 1-2个,概率10%,和打工翻倍卡碎片 1-2个,概率9%
    [8] = { { 8310025, 1, 2, 12 }, { 8310028, 1, 2, 13 } }, -- 经验卡小碎片 1-2个,概率13%,和打工翻倍卡碎片 1-2个,概率12%
    [9] = { { 8310024, 1, 2, 15 }, { 8310028, 1, 2, 16 } }, -- 经验卡小碎片 1-2个,概率16%,和基础托管卡碎片 1-2个,概率15%
    [10] = {                                                -- 基础托管卡碎片 2个,概率15%，和打工翻倍卡碎片 2个,概率16%
        { 8310024, 2, 2, 15 }, { 8310025, 2, 2, 16 }
    }
}

-- 随机稀有道具池（请替换为实际ID）
local rare_pool = { 10001, 10002, 10003, 10004, 10005 }

function WorkGold:get_random_rare_id()
    return rare_pool[math.random(#rare_pool)]
end

-- 根据等级生成道具（带概率掉落）
function WorkGold:RandomGenenate(level)
    --ugcprint("掉落等级: " .. tostring(level))
    if type(level) ~= "number" or level < 1 or level > 10 then
        return
    end
    local items = level_rewards[level]
    if not items then
        return
    end
    for _, item in ipairs(items) do
        local id, min_q, max_q, prob = item[1], item[2], item[3], item[4]
        -- 概率判定（默认为100%）
        local rate = prob
        if math.random(1, 100) <= rate then
            local count = math.random(min_q, max_q)
            local item_id = id
            -- if item_id == "random_rare" then
            --     item_id = self:get_random_rare_id()
            -- end
            -- ugcprint("掉落物品ID: " .. item_id .. ", 数量: " .. count .. ", 概率: " .. rate .. "%")
            UGCBackpackSystemV2.AddItemV2(PlayerController, item_id, count)
        -- else
            -- ugcprint("物品 " .. tostring(id) .. " 未命中概率 " .. rate .. "%")
        end
    end
end

function WorkGold:Execute(...)
    --ugcprint("[WorkGold] Execute函数开始执行")
    -- 通知客户端显示可助力头顶UI
    UGCGameSystem.SendModeCustomEvent("ShowPetPowerUI", self.Pet)

    -- 检查宠物是否有效
    if not self.Pet then
        --ugcprint("[WorkGold] 错误: 宠物Actor无效")
        return false
    end
    --ugcprint("[WorkGold] 宠物Actor有效: "..tostring(self.Pet))

    -- 获取玩家对象
    local player = UGCActorComponentUtility.GetOwner(self.Pet)
    if not player then
        --ugcprint("[WorkGold] 错误: 无法获取宠物主人")
        return false
    end
    --ugcprint("[WorkGold] 成功获取宠物主人: "..tostring(player))

    PlayerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(player)
    if not PlayerController then
        --ugcprint("[WorkGold] 错误: 无法获取玩家控制器")
        return false
    end
    --ugcprint("[WorkGold] 成功获取玩家控制器: "..tostring(PlayerController))

    WorkingLevel = UGCAttributeSystem.GetGameAttributeValue(self, "WorkingLevel")
    if WorkingLevel == nil then
        --ugcprint("[WorkGold] 警告: 无法获取WorkingLevel属性")
    else
        --ugcprint("[WorkGold] 成功获取WorkingLevel属性: "..tostring(WorkingLevel))
    end

    --ugcprint("[WorkGold] 开始生成道具")
    self:RandomGenenate(1)
    --ugcprint("[WorkGold] 道具生成完成")

    -- 玩家属性（所有局部变量）
    --ugcprint("[WorkGold] 开始获取玩家属性")

    local gold = UGCAttributeSystem.GetGameAttributeValue(player, "Gold")
    if gold == nil then
        --ugcprint("[WorkGold] 警告: 无法获取Gold属性")
        gold = 0
    else
        --ugcprint("[WorkGold] 成功获取Gold属性: "..tostring(gold))
    end

    local monthlyCard = UGCAttributeSystem.GetGameAttributeValue(player, "MonthlyCard")
    if monthlyCard == nil then
        --ugcprint("[WorkGold] 警告: 无法获取MonthlyCard属性")
        monthlyCard = 0
    else
        --ugcprint("[WorkGold] 成功获取MonthlyCard属性: "..tostring(monthlyCard))
    end

    local seasonalCard = UGCAttributeSystem.GetGameAttributeValue(player, "SeasonalCard")
    if seasonalCard == nil then
        --ugcprint("[WorkGold] 警告: 无法获取SeasonalCard属性")
        seasonalCard = 0
    else
        --ugcprint("[WorkGold] 成功获取SeasonalCard属性: "..tostring(seasonalCard))
    end

    local advTrust = UGCAttributeSystem.GetGameAttributeValue(player, "AdvTrust")
    if advTrust == nil then
        --ugcprint("[WorkGold] 警告: 无法获取AdvTrust属性")
        advTrust = 0
    else
        --ugcprint("[WorkGold] 成功获取AdvTrust属性: "..tostring(advTrust))
    end

    local permTrust = UGCAttributeSystem.GetGameAttributeValue(player, "PermTrust")
    if permTrust == nil then
        --ugcprint("[WorkGold] 警告: 无法获取PermTrust属性")
        permTrust = 0
    else
        --ugcprint("[WorkGold] 成功获取PermTrust属性: "..tostring(permTrust))
    end

    local luxuryGiftBag = UGCAttributeSystem.GetGameAttributeValue(player, "LuxuryGiftBag")
    if luxuryGiftBag == nil then
        --ugcprint("[WorkGold] 警告: 无法获取LuxuryGiftBag属性")
        luxuryGiftBag = 0
    else
        --ugcprint("[WorkGold] 成功获取LuxuryGiftBag属性: "..tostring(luxuryGiftBag))
    end

    local topGiftBag = UGCAttributeSystem.GetGameAttributeValue(player, "TopGiftBag")
    if topGiftBag == nil then
        --ugcprint("[WorkGold] 警告: 无法获取TopGiftBag属性")
        topGiftBag = 0
    else
        --ugcprint("[WorkGold] 成功获取TopGiftBag属性: "..tostring(topGiftBag))
    end

    local workIncome = UGCAttributeSystem.GetGameAttributeValue(player, "WorkIncome")
    if workIncome == nil then
        --ugcprint("[WorkGold] 警告: 无法获取WorkIncome属性")
        workIncome = 0
    else
        --ugcprint("[WorkGold] 成功获取WorkIncome属性: "..tostring(workIncome))
    end

    local workDouble = UGCAttributeSystem.GetGameAttributeValue(player, "WorkDouble")
    if workDouble == nil then
        --ugcprint("[WorkGold] 警告: 无法获取WorkDouble属性")
        workDouble = 0
    else
        --ugcprint("[WorkGold] 成功获取WorkDouble属性: "..tostring(workDouble))
    end

    local workPerfectCard = UGCAttributeSystem.GetGameAttributeValue(player, "WorkPerfectCard")
    if workPerfectCard == nil then
        --ugcprint("[WorkGold] 警告: 无法获取WorkPerfectCard属性")
        workPerfectCard = 0
    else
        --ugcprint("[WorkGold] 成功获取WorkPerfectCard属性: "..tostring(workPerfectCard))
    end

    -- 宠物属性
    --ugcprint("[WorkGold] 开始获取宠物属性")

    local hunger = UGCAttributeSystem.GetGameAttributeValue(self.Pet, "Hunger")
    if hunger == nil then
        --ugcprint("[WorkGold] 警告: 无法获取Hunger属性")
        hunger = 0
    else
        --ugcprint("[WorkGold] 成功获取Hunger属性: "..tostring(hunger))
    end

    local cleanliness = UGCAttributeSystem.GetGameAttributeValue(self.Pet, "Cleanliness")
    if cleanliness == nil then
        --ugcprint("[WorkGold] 警告: 无法获取Cleanliness属性")
        cleanliness = 0
    else
        --ugcprint("[WorkGold] 成功获取Cleanliness属性: "..tostring(cleanliness))
    end

    local health = UGCAttributeSystem.GetGameAttributeValue(self.Pet, "HP")
    if health == nil then
        --ugcprint("[WorkGold] 警告: 无法获取HP属性")
        health = 0
    else
        --ugcprint("[WorkGold] 成功获取HP属性: "..tostring(health))
    end

    local mood = UGCAttributeSystem.GetGameAttributeValue(self.Pet, "Mood")
    if mood == nil then
        --ugcprint("[WorkGold] 警告: 无法获取Mood属性")
        mood = 0
    else
        --ugcprint("[WorkGold] 成功获取Mood属性: "..tostring(mood))
    end

    local size = UGCAttributeSystem.GetGameAttributeValue(self.Pet, "Size")
    if size == nil then
        --ugcprint("[WorkGold] 警告: 无法获取Size属性")
        size = 1
    else
        --ugcprint("[WorkGold] 成功获取Size属性: "..tostring(size))
    end

    local level = UGCAttributeSystem.GetGameAttributeValue(self.Pet, "Level")
    if level == nil then
        --ugcprint("[WorkGold] 警告: 无法获取Level属性")
        level = 1
    else
        --ugcprint("[WorkGold] 成功获取Level属性: "..tostring(level))
    end

    local reducing = UGCAttributeSystem.GetGameAttributeValue(self.Pet, "Reducing")
    if reducing == nil then
        --ugcprint("[WorkGold] 警告: 无法获取Reducing属性")
        reducing = 0
    else
        --ugcprint("[WorkGold] 成功获取Reducing属性: "..tostring(reducing))
    end

    -- 打工区域基础数据（从宠物身上读取，因为宠物当前所在的打工区域决定）
    --ugcprint("[WorkGold] 开始获取打工区域基础数据")

    local baseGold = UGCAttributeSystem.GetGameAttributeValue(self.Pet, "BaseWorkGold")
    if not baseGold then
        --ugcprint("[WorkGold] 警告: 无法获取BaseWorkGold属性")
        baseGold = 0
    else
        --ugcprint("[WorkGold] 成功获取BaseWorkGold属性: "..tostring(baseGold))
    end

    local baseExp = UGCAttributeSystem.GetGameAttributeValue(self.Pet, "BaseWorkExp")
    if not baseExp then
        --ugcprint("[WorkGold] 警告: 无法获取BaseWorkExp属性")
        baseExp = 0
    else
        --ugcprint("[WorkGold] 成功获取BaseWorkExp属性: "..tostring(baseExp))
    end

    local isSupremeArea = UGCAttributeSystem.GetGameAttributeValue(self.Pet, "IsSupremeArea")
    if isSupremeArea == nil then
        --ugcprint("[WorkGold] 警告: 无法获取IsSupremeArea属性")
        isSupremeArea = false
    else
        --ugcprint("[WorkGold] 成功获取IsSupremeArea属性: "..tostring(isSupremeArea))
    end

    -- ==================== 乘区初始化 ====================
    -- 乘区A：永久特权加成（月卡/季卡/豪华礼包/永久特权/顶级礼包）
    local permGoldRate = 1.0
    local permExpRate = 1.0
    -- 乘区B：其他收益加成（等级/完美/体型/收益卡/托管卡/翻倍/缩小）
    local otherGoldRate = 1.0
    local otherExpRate = 1.0
    -- ugcprint("[WorkGold] 乘区初始化: permGoldRate=" .. tostring(permGoldRate) .. ", otherGoldRate=" .. tostring(otherGoldRate))

    -- ==================== 乘区A：永久特权加成 ====================
    -- ugcprint("[WorkGold] 开始计算乘区A-永久特权加成")
    if monthlyCard ~= 0 then
        permGoldRate = permGoldRate + 0.2
        permExpRate = permExpRate + 0.3
        -- ugcprint("[WorkGold] 乘区A-月卡加成: permGoldRate=" .. tostring(permGoldRate) .. ", permExpRate=" .. tostring(permExpRate))
    end
    if seasonalCard ~= 0 then
        permGoldRate = permGoldRate + 0.5
        permExpRate = permExpRate + 0.6
        -- ugcprint("[WorkGold] 乘区A-季卡加成: permGoldRate=" .. tostring(permGoldRate) .. ", permExpRate=" .. tostring(permExpRate))
    end
    if luxuryGiftBag == 1 then
        permGoldRate = permGoldRate + 0.3
        -- ugcprint("[WorkGold] 乘区A-豪华礼包加成: permGoldRate=" .. tostring(permGoldRate))
    end
    if permTrust == 1 then
        permGoldRate = permGoldRate + 0.2
        -- ugcprint("[WorkGold] 乘区A-永久特权加成: permGoldRate=" .. tostring(permGoldRate))
    end
    if topGiftBag == 1 and isSupremeArea then
        permGoldRate = permGoldRate + 0.0
        -- ugcprint("[WorkGold] 乘区A-顶级礼包+高级区域加成: permGoldRate=" .. tostring(permGoldRate))
    end
    -- ugcprint("[WorkGold] 乘区A计算完成: permGoldRate=" .. tostring(permGoldRate) .. ", permExpRate=" .. tostring(permExpRate))

    -- ==================== 乘区B：其他收益加成 ====================

    -- B1. 等级加成
    -- ugcprint("[WorkGold] 开始计算乘区B1-等级加成")
    local levelBonus = (level - 1) * 0.01
    otherGoldRate = otherGoldRate + levelBonus
    otherExpRate = otherExpRate + levelBonus
    -- ugcprint("[WorkGold] 乘区B1-等级加成: levelBonus=" .. tostring(levelBonus) .. ", otherGoldRate=" .. tostring(otherGoldRate))

    -- B2. 完美打工
    -- ugcprint("[WorkGold] 开始计算乘区B2-完美打工")
    local isPerfect = (hunger >= 90 and cleanliness >= 90 and health >= 90 and mood >= 90)

    -- if not isPerfect and workPerfectCard == 1 then
    --     local perfectCardCount = UGCBackpackSystemV2.GetItemCountV2(player, 8310013)
    --     if perfectCardCount > 0 then
    --         local defineIDs = UGCBackpackSystemV2.GetItemDefineIDsByIDV2(player, 8310013)
    --         if defineIDs and #defineIDs > 0 then
    --             UGCBackpackSystemV2.UseItemV2(player, defineIDs[1])
    --             isPerfect = true
    --             ugcprint("[WorkGold] 乘区B2-完美卡触发, 完美打工状态=true")
    --         else
    --             UGCAttributeSystem.SetGameAttributeValue(player, "WorkPerfectCard", 0)
    --         end
    --     else
    --         UGCAttributeSystem.SetGameAttributeValue(player, "WorkPerfectCard", 0)
    --     end
    -- end

    if isPerfect then
        local perfectGoldMul = 0.5
        local dayWorkCount = UGCAttributeSystem.GetGameAttributeValue(player, "DaylityPerfectWorkCount") or 0
        UGCAttributeSystem.SetGameAttributeValue(player, "DaylityPerfectWorkCount", dayWorkCount + 1)
        if seasonalCard ~= 0 then
            perfectGoldMul = math.max(perfectGoldMul, 1.5)
        end
        if topGiftBag == 1 and isSupremeArea then
            perfectGoldMul = math.max(perfectGoldMul, 2.0)
        end
        if size == 5 then
            perfectGoldMul = math.max(perfectGoldMul, 1.0)
        end
        otherGoldRate = otherGoldRate + perfectGoldMul
        -- ugcprint("[WorkGold] 乘区B2-完美打工加成: perfectGoldMul=" .. tostring(perfectGoldMul) .. ", otherGoldRate=" .. tostring(otherGoldRate))
    end

    -- B3. 体型加成
    -- ugcprint("[WorkGold] 开始计算乘区B3-体型加成")
    if size == 4 then
        otherExpRate = otherExpRate + 0.2
        -- ugcprint("[WorkGold] 乘区B3-体型4经验加成: otherExpRate=" .. tostring(otherExpRate))
    end
    if size == 5 then
        otherGoldRate = otherGoldRate + 0.3
        -- ugcprint("[WorkGold] 乘区B3-体型5金币加成: otherGoldRate=" .. tostring(otherGoldRate))
    end
    local nowSec = TimeUtils.GetCurrentTimeSec()
    if not nowSec or nowSec <= 0 then
    end
    local incomeDeadline = UGCAttributeSystem.GetGameAttributeValue(player, "WorkIncomeTime")
    -- B4. 打工收益卡
    if nowSec <= incomeDeadline then
        otherGoldRate = otherGoldRate + 0.5
        otherExpRate = otherExpRate + 0.5
        -- ugcprint("[Pet+CalculateWorkRates] 打工收益卡加成: otherGoldRate=" .. otherGoldRate .. ", otherExpRate=" .. otherExpRate)
    end
    -- -- B4. 打工收益卡
    -- ugcprint("[WorkGold] 开始计算乘区B4-打工收益卡")
    -- if workIncome ~= 0 then
    --     otherGoldRate = otherGoldRate + 0.5
    --     otherExpRate = otherExpRate + 0.5
    --     ugcprint("[WorkGold] 乘区B4-收益卡加成: otherGoldRate=" .. tostring(otherGoldRate) .. ", otherExpRate=" .. tostring(otherExpRate))
    -- end

    -- B5. 高级托管卡（经验加法加成）
    -- ugcprint("[WorkGold] 开始计算乘区B5-高级托管卡")
    if advTrust ~= 0 then
        otherExpRate = otherExpRate + 0.3
        -- ugcprint("[WorkGold] 乘区B5-托管卡加成: otherExpRate=" .. tostring(otherExpRate))
    end

    -- B6. 翻倍卡
    -- ugcprint("[WorkGold] 开始计算乘区B6-翻倍卡")
    if workDouble and workDouble > 0 then
        local doubleFactor = 1
        otherGoldRate = otherGoldRate + doubleFactor
        otherExpRate = otherExpRate + doubleFactor
        -- ugcprint("[WorkGold] 乘区B6-翻倍卡加成: doubleFactor=" .. tostring(doubleFactor) .. ", otherGoldRate=" .. tostring(otherGoldRate))
        UGCAttributeSystem.SetGameAttributeValue(player, "WorkDouble", workDouble - 1)
        -- ugcprint("[WorkGold] 玩家消耗翻倍卡: " .. tostring(workDouble - 1) .. "，剩余: " .. tostring(workDouble - 1))
    end

    -- B7. 体型缩小惩罚
    -- ugcprint("[WorkGold] 开始计算乘区B7-体型缩小")
    if reducing == 1 then
        otherGoldRate = otherGoldRate - 0.5
        otherExpRate = otherExpRate - 0.5
        -- ugcprint("[WorkGold] 乘区B7-缩小惩罚: otherGoldRate=" .. tostring(otherGoldRate) .. ", otherExpRate=" .. tostring(otherExpRate))
    end

    -- ==================== 计算最终倍率与收益 ====================
    local finalGoldRate = permGoldRate + otherGoldRate - 1
    local finalExpRate = permExpRate + otherExpRate - 1
    local finalGold = math.floor(baseGold * finalGoldRate)
    local finalExp = math.floor(baseExp * finalExpRate)

    -- 助力倍率：如果宠物被其他玩家助力过，打工收益 ×1.5
    local isBoosted = PowerCharmManager.IsBoosted(self.Pet)
    ugcprint("[助力] WorkGold isBoosted=" .. tostring(isBoosted) .. " finalGold(前)=" .. tostring(finalGold))
    if isBoosted then
        finalGold = math.floor(finalGold * 1.5)
        ugcprint("[助力] WorkGold ×1.5后 finalGold=" .. tostring(finalGold))
    end

    -- 通知客户端显示打工收益UI
    if PlayerController then
       
        local petName = ""
        if PlayerController.WarehouseData then
            for _, data in ipairs(PlayerController.WarehouseData) do
                if data.PetActor == self.Pet then
                    petName = data.Name or ""
                    break
                end
            end
        end
        ugcprint("【WorkGold+收益通知】petName=" .. tostring(petName) .. ", finalGold=" .. tostring(finalGold) .. ", finalExp=" .. tostring(finalExp))
        UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "FWDRPC_Call", "ClientNotifyWorkReward", petName, finalGold, finalExp)
    end

    -- ugcprint("[WorkGold] 最终收益: baseGold=" .. tostring(baseGold) .. ", permGoldRate=" .. tostring(permGoldRate) .. ", otherGoldRate=" .. tostring(otherGoldRate) .. ", finalGoldRate=" .. tostring(finalGoldRate) .. ", finalGold=" .. tostring(finalGold))
    -- ugcprint("[WorkGold] 最终收益: baseExp=" .. tostring(baseExp) .. ", permExpRate=" .. tostring(permExpRate) .. ", otherExpRate=" .. tostring(otherExpRate) .. ", finalExpRate=" .. tostring(finalExpRate) .. ", finalExp=" .. tostring(finalExp))

    -- ==================== 更新玩家属性 ====================
    --ugcprint("[WorkGold] 开始更新玩家属性")
    local newGold = gold + finalGold
    UGCAttributeSystem.SetGameAttributeValue(player, "Gold", newGold)    -- ugcprint("[WorkGold] 玩家获得金币: " .. tostring(finalGold) .. ", 新金币: " .. tostring(newGold))

    local currentPetExp = UGCAttributeSystem.GetGameAttributeValue(self.Pet, "Experience") or 0
    local newPetExp = currentPetExp + finalExp
    -- UGCAttributeSystem.SetGameAttributeValue(self.Pet, "Experience", newPetExp)
    UGCGameSystem.SendModeCustomEvent("ExpLevelUp", self.Pet, finalExp)
    -- ugcprint("[WorkGold] 宠物获得经验: " .. tostring(finalExp) .. ", 新经验: " .. tostring(newPetExp))

    local dayWorkCount = UGCAttributeSystem.GetGameAttributeValue(player, "DaylityWorkCount") or 0
    dayWorkCount = dayWorkCount + 1
    UGCAttributeSystem.SetGameAttributeValue(player, "DaylityWorkCount", dayWorkCount)
    -- 清空本局助力数据，下一局可重新助力
    PowerCharmManager.ClearSessionBoosts()
    -- 通知所有客户端清空本地助力标记
    local allPCs = UGCGameSystem.GetAllPlayerController()
    if allPCs then
        for _, pc in ipairs(allPCs) do
            UnrealNetwork.CallUnrealRPC(pc, pc, "FWDRPC_Call", "ClientClearPowerCharmData")
        end
    end
    -- 通知客户端隐藏可助力头顶UI（打工结束）
    UGCGameSystem.SendModeCustomEvent("HidePetPowerUI", self.Pet)
    ugcprint("[WorkGold] 打工结算完成")
    return true
end

local function GetCurrentTimeSec()
    return TimeUtils.GetCurrentTimeSec()
end

return WorkGold
