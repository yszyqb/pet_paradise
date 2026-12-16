-- local WorkingArea = require("Script.Blueprint.WorkingArea.WorkingArea")
local BackpackCapacityHelper = require("Script.Common.Utils.BackpackCapacityHelper") -- 【项5】背包容量统一守卫
local WorkGold = { -- 玩家实体
    Pet = {},      -- 宠物实体
}
local playerController = nil
local TimeUtils = require("Script.Common.Utils.TimeUtils")
local PowerCharmManager = require("Script.Common.Utils.PowerCharmManager")
local ExpLevelUp = require("Script.gamemode.ExpLevelUp") -- 宠物经验唯一同端权威结算入口
local PetProgressionCalc = require("Script.Common.Utils.PetProgressionCalc") -- 表 21 防崩坏统一数值加算池算子
-- 等级掉落配置：1~10 级，每个等级对应一组物品
-- 物品格式：{物品ID, 最小数量, 最大数量, 概率百分比}  ID为字符串"random_rare"表示随机稀有道具
local levelRewards = require("Script.Common.Utils.WorkRewardConfig") -- 统一的等级掉落配置

-- 随机稀有道具池（请替换为实际ID）
local rarePool = { 10001, 10002, 10003, 10004, 10005 }

function WorkGold:GetRandomRareID()
    return rarePool[math.random(#rarePool)]
end

-- 根据等级生成道具（带概率掉落）
function WorkGold:RandomGenerate(level)
    --ugcprint("掉落等级: " .. tostring(level))
    if type(level) ~= "number" or level < 1 or level > 10 then
        return
    end
    local items = levelRewards[level]
    if not items then
        return
    end
    local accPools = playerController and PetProgressionCalc.GetAccountPools(playerController) or nil
    local dropBonus = accPools and (accPools.dropRateAdd or 0) or 0
    for _, item in ipairs(items) do
        local id, minQuantity, maxQuantity, prob = item[1], item[2], item[3], item[4]
        -- 概率判定（叠加山海奇缘等账号掉率加成）
        local rate = prob * (1 + dropBonus)
        if math.random(1, 100) <= rate then
            local count = math.random(minQuantity, maxQuantity)
            local itemId = id
            -- if itemId == "random_rare" then
            --     itemId = self:GetRandomRareID()
            -- end
            -- ugcprint("掉落物品ID: " .. itemId .. ", 数量: " .. count .. ", 概率: " .. rate .. "%")
            -- 【项5】背包容量前置拦截：满包时提示玩家且不发放掉落
            BackpackCapacityHelper.TryAddItem(playerController, itemId, count, "WorkGold.RandomGenerate")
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

    playerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(player)
    if not playerController then
        --ugcprint("[WorkGold] 错误: 无法获取玩家控制器")
        return false
    end
    --ugcprint("[WorkGold] 成功获取玩家控制器: "..tostring(playerController))
    if playerController._ArchiveExitStarted == true then
        -- 退出封口后不得随机发奖、扣道具或改属性；必须在实际副作用之前拦下。
        ugcprint("【WorkGold+Execute】分支: 玩家已进入退出封口，拒绝结算, Pet=" .. tostring(self.Pet))
        return false
    end
    -- 在线/离线一次性操作未完成（未确认或未投影）时同样禁止打工副作用，避免确认后绝对投影覆盖期间新收入。
    local ControllerExitGame = require("Script.gamemode.ControllerExitGame") -- 统一业务门禁
    local businessBlocked, businessBlockReason = ControllerExitGame.IsPlayerBusinessBlocked(playerController)
    if businessBlocked then
        ugcprint("【WorkGold+Execute】分支: 玩家业务门禁阻断，拒绝结算, Reason=" .. tostring(businessBlockReason) .. ", Pet=" .. tostring(self.Pet))
        return false
    end

    local workArea = self.Pet.WorkArea
    local areas = require("Script.Common.Utils.WorkAreaSystem")
    local cfg = areas.GetNewArea(workArea) or areas.GetAreaConfig(self.Pet.NewWorkAreaId)
    if cfg then
        local archive = require("Script.Common.Utils.Phase2ArchiveHelper")
        for _, hit in ipairs(areas.RollDrops(cfg.AreaId, self.Pet, nil, playerController)) do
            archive.GrantWorkDrop(player, playerController, hit.ItemID, hit.Count, "WorkGold." .. cfg.AreaId)
        end
    else
        local level = tonumber(workArea and workArea.Level) or 1
        self:RandomGenerate(math.max(1, math.min(10, math.floor(level))))
    end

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

    -- 直接使用宠物预先计算并存储的金币、经验倍率，避免结算脚本重复计算倍率。
    local hasAuthority = "暂不确定"
    local authorityOk, authorityResult = pcall(function()
        return UGCActorComponentUtility.HasAuthority(self.Pet)
    end)
    if authorityOk and authorityResult ~= nil then
        hasAuthority = authorityResult
    else
        ugcprint("【WorkGold+Execute】错误: 无法通过官方接口获取宠物端侧，继续按触发器所在端结算, self=" .. tostring(self) .. ", Pet=" .. tostring(self.Pet) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", authorityOk=" .. tostring(authorityOk) .. ", authorityResult=" .. tostring(authorityResult))
    end
    local goldRate = tonumber(UGCAttributeSystem.GetGameAttributeValue(self.Pet, "GoldRate"))
    local expRate = tonumber(UGCAttributeSystem.GetGameAttributeValue(self.Pet, "ExpRate"))
    if not goldRate or goldRate < 0 then
        ugcprint("【WorkGold+Execute】错误: 宠物金币倍率无效，按1倍继续结算, self=" .. tostring(self) .. ", Pet=" .. tostring(self.Pet) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", GoldRate=" .. tostring(goldRate))
        goldRate = 1
    end
    if not expRate or expRate < 0 then
        ugcprint("【WorkGold+Execute】错误: 宠物经验倍率无效，按1倍继续结算, self=" .. tostring(self) .. ", Pet=" .. tostring(self.Pet) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", ExpRate=" .. tostring(expRate))
        expRate = 1
    end

    ugcprint("【WorkGold+Execute】关键数据: self=" .. tostring(self) .. ", Pet=" .. tostring(self.Pet) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", BaseWorkGold=" .. tostring(baseGold) .. ", BaseWorkExp=" .. tostring(baseExp) .. ", GoldRate=" .. tostring(goldRate) .. ", ExpRate=" .. tostring(expRate))

    -- 完美判定同时用于每日次数与佩戴称号的专属倍率。
    local accPoolsForPerfect = PetProgressionCalc.GetAccountPools(playerController)
    local isPerfect = (accPoolsForPerfect and accPoolsForPerfect.autoCarePermanent == true)
        or (hunger >= 90 and cleanliness >= 90 and health >= 90 and mood >= 90)
    if isPerfect then
        local dayWorkCount = UGCAttributeSystem.GetGameAttributeValue(player, "DaylityPerfectWorkCount") or 0
        UGCAttributeSystem.SetGameAttributeValue(player, "DaylityPerfectWorkCount", dayWorkCount + 1)
    end

    -- 翻倍卡倍率已经包含在宠物倍率中，结算时仅扣除一次剩余次数。
    if workDouble and workDouble > 0 then
        UGCAttributeSystem.SetGameAttributeValue(player, "WorkDouble", workDouble - 1)
        ugcprint("【WorkGold+Execute】分支: 已消耗一次打工翻倍卡, 消耗前次数=" .. tostring(workDouble) .. ", 剩余次数=" .. tostring(workDouble - 1))
    end

    -- ==================== 计算最终倍率与收益（接入表 21 统一加算池） ====================
    local boostCount = PowerCharmManager.GetBoostCount(self.Pet)
    local BOOST_GOLD_RATE_PER_BOOST = 0.05 -- 单次助力提供的金币收益加成
    local MAX_BOOST_STACK_PER_WORK = 10 -- 单场打工助力叠加次数上限
    local boostGoldRate = 1.0
    if boostCount > 0 then
        local effectiveBoostCount = math.min(boostCount, MAX_BOOST_STACK_PER_WORK) -- 本次结算实际生效的助力叠加次数
        boostGoldRate = 1 + BOOST_GOLD_RATE_PER_BOOST * effectiveBoostCount -- 助力带来的金币倍率
        ugcprint("【WorkGold+Execute】分支: 宠物被助力, BoostCount=" .. tostring(boostCount) .. ", EffectiveBoostCount=" .. tostring(effectiveBoostCount) .. ", BoostGoldRate=" .. tostring(boostGoldRate))
    else
        ugcprint("【WorkGold+Execute】分支: 宠物未被助力，不叠加助力收益加成")
    end

    local finalGold, finalExp, rewardDetail = PetProgressionCalc.ComputeFinalWorkReward(
        playerController,
        self.Pet,
        baseGold,
        baseExp,
        goldRate,
        expRate,
        boostGoldRate,
        { isOffline = false, isPerfect = isPerfect }
    )
    ugcprint("【WorkGold+Execute】结算结果: BaseWorkGold=" .. tostring(baseGold) .. ", GoldRate=" .. tostring(goldRate) .. ", FinalGold=" .. tostring(finalGold) .. ", BaseWorkExp=" .. tostring(baseExp) .. ", ExpRate=" .. tostring(expRate) .. ", FinalExp=" .. tostring(finalExp) .. ", AccGoldPool=" .. tostring(rewardDetail and rewardDetail.accountGoldPool) .. ", PetGoldPool=" .. tostring(rewardDetail and rewardDetail.petGoldPool) .. ", IsCrit=" .. tostring(rewardDetail and rewardDetail.isCrit))

    -- 通知客户端显示打工收益UI
    if playerController then
       
        local petName = ""
        if playerController.WarehouseData then
            for _, data in ipairs(playerController.WarehouseData) do
                if data.PetActor == self.Pet then
                    petName = data.Name or ""
                    break
                end
            end
        end
        local displayPetName = petName
        if rewardDetail and rewardDetail.isCrit == true then
            displayPetName = (petName ~= "" and (petName .. "【时空暴击×2】") or "【时空暴击×2】")
        end
        ugcprint("【WorkGold+Execute】出口: 准备发送收益弹窗RPC, PlayerController=" .. tostring(playerController) .. ", PetName=" .. tostring(displayPetName) .. ", FinalGold=" .. tostring(finalGold) .. ", FinalExp=" .. tostring(finalExp))
        UnrealNetwork.CallUnrealRPC(playerController, playerController, "FWDRPC_Call", "ClientNotifyWorkReward", displayPetName, finalGold, finalExp)
    else
        ugcprint("【WorkGold+Execute】错误: PlayerController无效，无法发送收益弹窗RPC, self=" .. tostring(self) .. ", Pet=" .. tostring(self.Pet) .. ", HasAuthority=" .. tostring(hasAuthority))
    end

    -- ==================== 更新玩家属性 ====================
    --ugcprint("[WorkGold] 开始更新玩家属性")
    -- 发奖前检查权威绑定：未知/旧会话宠物拒绝整笔结算，不扣收益、不推进打工计数。
    if not ExpLevelUp.IsRegistered(playerController, self.Pet) then
        ugcprint("【WorkGold+Execute】错误: 宠物未在当前会话登记权威进度，拒绝结算, Pet=" .. tostring(self.Pet))
        return false
    end
    local newGold = gold + finalGold
    UGCAttributeSystem.SetGameAttributeValue(player, "Gold", newGold)    -- ugcprint("[WorkGold] 玩家获得金币: " .. tostring(finalGold) .. ", 新金币: " .. tostring(newGold))

    -- 直接进入唯一同端权威结算入口，经验不再经 SendModeCustomEvent 的 float 参数中转。
    local expApplied, expDetail = ExpLevelUp.ApplyExperience(playerController, self.Pet, finalExp)
    if not expApplied then
        ugcprint("【WorkGold+Execute】错误: 宠物经验权威结算未完成, Detail=" .. tostring(expDetail) .. ", FinalExp=" .. tostring(finalExp))
    end

    local dayWorkCount = UGCAttributeSystem.GetGameAttributeValue(player, "DaylityWorkCount") or 0
    dayWorkCount = dayWorkCount + 1
    UGCAttributeSystem.SetGameAttributeValue(player, "DaylityWorkCount", dayWorkCount)
    pcall(function() require("Script.Common.Utils.TaskCenterServer").RecordEvent(playerController, "work", 1) end)
    if isPerfect then pcall(function() require("Script.Common.Utils.TaskCenterServer").RecordEvent(playerController, "perfectWork", 1) end) end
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
    -- 商业化测试用例「宠物体型倒退」：完成1次打工后，若四状态已恢复≥90，则体型自动恢复
    if self.Pet then
        self.Pet.WorkCompletedAfterReduce = true -- 标记本宠物缩小后已完成1次打工
        local restorePetOk, restorePetErr = pcall(function()
            self.Pet:TryRestoreReducedSize("WorkGold结算完成")
        end)
        if restorePetOk then
            ugcprint("【WorkGold+Execute】分支: 已完成1次打工，重新判定缩小体型恢复")
        else
            ugcprint("【WorkGold+Execute】错误: 打工结算后体型恢复判定失败, Error=" .. tostring(restorePetErr))
        end
    else
        ugcprint("【WorkGold+Execute】错误: 打工结算后Pet为空，跳过体型恢复判定")
    end
    --[[ output log disabled ]]
    return true
end

local function GetCurrentTimeSec()
    return TimeUtils.GetCurrentTimeSec()
end

return WorkGold
