local PlayerLogin = {
  Player = {}, -- 模式事件传入的玩家 Pawn 引用
}

local WorkTimedCardHelper = require("Script.Common.Utils.WorkTimedCardHelper") -- 限时打工卡状态刷新工具
local RankPrivacyHelper = require("Script.Common.Utils.RankPrivacyHelper") -- 排行榜匿名状态跨局持久化模块
local TimeUtils = require("Script.Common.Utils.TimeUtils") -- 服务器时间工具，用于计算真实离线时长
local ExpLevelUp = require("Script.gamemode.ExpLevelUp") -- 宠物经验唯一同端权威结算入口
local PlayerExitGame = require("Script.gamemode.PlayerExitGame") -- 无 Capture/无 ExitTime 改写的属性合并
local PetProgressionCalc = require("Script.Common.Utils.PetProgressionCalc") -- 表 21 防崩坏统一数值加算池算子
local PetTempleService = require("Script.Common.PetTempleService") -- 神宠圣殿：离线倍增仪 5 阶掉落材料计算
local BackpackArchiveHelper = require("Script.Common.Utils.BackpackArchiveHelper") -- 材料目标随收益同批保存

local OFFLINE_WORK_GOLD_TIPS_RPC = "FWDRPC_Call" -- 客户端离线收益提示 RPC 分发器名称
local BASE_WORK_DURATION_SECONDS = 15 -- 单次打工基础耗时，单位为秒
local SECONDS_PER_HOUR = 3600 -- 小时与秒的换算常量
local TIME_CALC_EPSILON_SECONDS = 0.0001 -- 浮点换算时防止整次数被误减一的秒级容差
local LOGIN_ARCHIVE_RETRY_DELAY_SECONDS = 1 -- 读档未完成时再次检查的间隔秒数
local LOGIN_ARCHIVE_MAX_RETRY_COUNT = 5 -- 单轮登录最多等待读档完成的次数
local SETTLED_EXIT_TIME_TOLERANCE_SECONDS = 1 -- 已结算退出时间戳的比对容差秒数，仅用于旧记录尊重
local OFFLINE_OPERATION_KIND = "OfflineIncome" -- 共同操作协议中的离线收益类型
local OFFLINE_OPERATION_PREFIX = "offline:v1:" -- 稳定操作 ID 前缀，后接精确原 ExitTime

--- 安全读取数值属性，读取失败时返回默认值。
--- @param owner userdata 属性持有者
--- @param attrName string 属性名称
--- @param defaultValue number 默认值
--- @return number 属性数值
local function GetNumberAttr(owner, attrName, defaultValue)
  local fallbackValue = tonumber(defaultValue) or 0 -- 属性读取失败时使用的默认数值
  local hasAuthority = owner and owner:HasAuthority() or false -- 属性持有者当前是否为服务端权威实例
  if owner and attrName then
    local readOk, valueOrError = pcall(function() -- 属性读取结果及属性值或错误信息
      return UGCAttributeSystem.GetGameAttributeValue(owner, attrName)
    end)
    if readOk then
      local attributeValue = tonumber(valueOrError) or fallbackValue -- 转换后的属性数值
      return attributeValue
    else
      ugcprint("【PlayerLogin+GetNumberAttr】错误: " .. tostring(valueOrError))
    end
  end
  return fallbackValue
end

--- 在离线收益计算前调用宠物现有倍率计算函数；只刷新缓存倍率，不改变金币/经验/次数。
--- @param petActor userdata 宠物 Actor
--- @return boolean 是否刷新成功
local function RefreshPetWorkRates(petActor)
  local hasAuthority = petActor and petActor:HasAuthority() or false -- 宠物当前是否为服务端权威实例
  if petActor and type(petActor.CalculateWorkRates) == "function" then
    local calculateOk, calculateError = pcall(function() -- 倍率计算结果及错误信息
      petActor:CalculateWorkRates()
    end)
    if calculateOk then
      local goldRate = GetNumberAttr(petActor, "GoldRate", 1) -- 刷新后的金币倍率
      local expRate = GetNumberAttr(petActor, "ExpRate", 1) -- 刷新后的经验倍率
      return true
    else
      ugcprint("【PlayerLogin+RefreshPetWorkRates】错误: " .. tostring(calculateError))
    end
  else
    ugcprint("【PlayerLogin+RefreshPetWorkRates】分支: 宠物缺少CalculateWorkRates，无法刷新倍率")
  end
  return false
end

--- 按在线打工规则计算当前单次打工耗时（复用 PetProgressionCalc）。
--- @param playerPawn userdata 玩家 Pawn
--- @param playerController userdata|nil 玩家控制器
--- @param petActor userdata|nil 宠物 Actor
--- @return number 单次打工耗时（秒）
local function GetWorkDurationSeconds(playerPawn, playerController, petActor)
  return PetProgressionCalc.GetWorkDuration(playerController, petActor, playerPawn)
end

--- 计算本次登录距上次退出的真实离线时长，优先使用未经过Float属性的精确存档时间。
---@param playerPawn userdata 玩家 Pawn
---@param preciseExitTime number|nil Lua存档表或Controller缓存中的精确退出时间戳
---@return number 离线时长（小时）
local function GetElapsedOfflineHours(playerPawn, preciseExitTime)
  local normalizedPreciseExitTime = tonumber(preciseExitTime) -- 未写入Float属性的精确退出时间戳
  local attributeExitTime = GetNumberAttr(playerPawn, "ExitTime", 0) -- 兼容旧调用的Pawn Float属性退出时间戳
  local usePreciseExitTime = normalizedPreciseExitTime ~= nil and normalizedPreciseExitTime > 0 -- 是否存在有效精确时间戳
  local exitTime = usePreciseExitTime and normalizedPreciseExitTime or attributeExitTime -- 本次离线结算实际采用的退出时间戳
  local exitTimeSource = usePreciseExitTime and "PreciseArchive" or "PawnFloatFallback" -- 实际时间戳来源
  local currentTime = TimeUtils.GetCurrentTimeSec() -- 当前服务器时间戳
  local elapsedSeconds = math.max(currentTime - exitTime, 0) -- 本次登录与上次退出之间的秒数
  local elapsedHours = elapsedSeconds / SECONDS_PER_HOUR -- 归一化后的真实离线小时数
  if exitTime <= 0 or currentTime <= 0 then
    ugcprint("【PlayerLogin+GetElapsedOfflineHours】错误: ExitTime或当前服务器时间无效，不允许按未知时长结算")
    return 0
  end
  return elapsedHours
end

--- 通知客户端显示离线打工收益汇总；processing=true 时明确提示处理中，不宣称已到账。
---@param playerController userdata 玩家控制器
---@param totalGold number 总金币收益
---@param totalExp number 总经验收益
---@param totalSettledCount number 总结算次数
---@param remainingOfflineHours number 结算后剩余离线时长
---@param petCount number 本次处理的宠物数量
---@param hasWorkingPet boolean 是否存在处于打工状态且有剩余次数的宠物
---@param processing boolean|nil 是否处于持久化处理中
---@return boolean 是否发送成功
local function NotifyOfflineWorkGoldTips(playerController, totalGold, totalExp, totalSettledCount, remainingOfflineHours, petCount, hasWorkingPet, processing)
  local goldValue = math.floor(tonumber(totalGold) or 0) -- 客户端提示使用的整数金币数
  local expValue = math.floor(tonumber(totalExp) or 0) -- 客户端 UI 使用的整数经验数
  local settledValue = math.floor(tonumber(totalSettledCount) or 0) -- 客户端 UI 使用的整数结算次数
  local remainingValue = math.max(tonumber(remainingOfflineHours) or 0, 0) -- 客户端 UI 使用的剩余离线小时数
  local petValue = math.max(math.floor(tonumber(petCount) or 0), 0) -- 客户端 UI 使用的宠物数量
  local hasAuthority = playerController and playerController:HasAuthority() or false -- 控制器当前是否为服务端权威实例
  local workingPetValue = hasWorkingPet == true -- 是否存在需要展示结算状态的打工宠物
  local isProcessing = processing == true -- 是否只提示处理中
  if playerController and (isProcessing or goldValue > 0 or expValue > 0 or settledValue > 0 or workingPetValue) then
    UnrealNetwork.CallUnrealRPC(playerController, playerController, OFFLINE_WORK_GOLD_TIPS_RPC, "C_ShowOfflineWorkGoldTips", goldValue, expValue, settledValue, remainingValue, petValue, isProcessing)
    return true
  end
  return false
end

--- 把精确退出时间编码为可往返的稳定操作 ID 片段；不做一秒容差归并，不用当前登录时间或随机数。
--- @param exitTime number 精确原 ExitTime
--- @return string|nil 编码文本
local function EncodeExitTimeForOperationID(exitTime)
  local numeric = tonumber(exitTime)
  if numeric == nil or numeric <= 0 then
    return nil
  end
  return string.format("%.17g", numeric)
end

--- 纯计划单只宠物的离线打工结果；不修改金币/经验/次数，只刷新倍率缓存并调用经验预览。
--- @param playerPawn userdata 玩家 Pawn
--- @param petActor userdata 宠物 Actor
--- @param availableHours number 当前剩余离线收益时长（小时）
--- @param workDurationSeconds number 单次打工耗时（秒）
--- @param playerController userdata 玩家控制器
--- @return table|nil 计划
--- @return string|nil 失败原因
local function PlanPetOfflineWork(playerPawn, petActor, availableHours, workDurationSeconds, playerController, snapshot)
  local workCount = math.max(math.floor(GetNumberAttr(petActor, "WorkCount", 0)), 0) -- 宠物剩余打工次数
  local behavior = math.floor(GetNumberAttr(petActor, "Behavior", 0)) -- 宠物行为，3表示打工
  local normalizedAvailableHours = math.max(tonumber(availableHours) or 0, 0) -- 当前可消耗的离线收益小时数
  local normalizedWorkDurationSeconds = math.max(tonumber(workDurationSeconds) or BASE_WORK_DURATION_SECONDS, 1) -- 归一化后的单次打工秒数
  if behavior == 3 and workCount <= 0 then
    -- 打工次数已耗尽却仍处于打工状态：计划终止打工，不产生任何收益；确认后由投影写回。
    return {
      SettledCount = 0,
      UsedHours = 0,
      GoldEarned = 0,
      ExpEarned = 0,
      RemainingWorkCount = 0,
      Behavior = 2,
      WorkYou = 0,
      TerminateWork = true,
    }
  end
  if behavior ~= 3 or workCount <= 0 then
    return nil
  end
  snapshot = type(snapshot) == "table" and snapshot or {} -- 退出时保存的基础值和倍率
  if (not tonumber(snapshot.GoldRate) or not tonumber(snapshot.ExpRate)) and not RefreshPetWorkRates(petActor) then
    return nil, "rate_refresh_failed"
  end
  local totalRequiredHours = workCount * normalizedWorkDurationSeconds / SECONDS_PER_HOUR -- 完成全部剩余次数需要的总小时数
  local settledCount = workCount -- 本次实际结算的打工次数
  if totalRequiredHours > normalizedAvailableHours + TIME_CALC_EPSILON_SECONDS / SECONDS_PER_HOUR then
    local availableSeconds = normalizedAvailableHours * SECONDS_PER_HOUR -- 当前离线收益小时数换算出的秒数
    local countByTime = math.max(math.floor((availableSeconds + TIME_CALC_EPSILON_SECONDS) / normalizedWorkDurationSeconds), 0) -- 当前时长内最多可完成的次数
    settledCount = math.min(workCount, countByTime)
  end
  if settledCount <= 0 then
    return nil
  end
  local usedHours = settledCount * normalizedWorkDurationSeconds / SECONDS_PER_HOUR -- 本次消耗的小时数
  local baseWorkGold = math.max(tonumber(snapshot.BaseWorkGold) or GetNumberAttr(petActor, "BaseWorkGold", 0), 0) -- 离线前打工区基础金币存档值
  local baseWorkExp = math.max(tonumber(snapshot.BaseWorkExp) or GetNumberAttr(petActor, "BaseWorkExp", 0), 0) -- 离线前打工区基础经验存档值
  local goldRate = math.max(tonumber(snapshot.GoldRate) or GetNumberAttr(petActor, "GoldRate", 1), 0) -- 优先退出倍率
  local expRate = math.max(tonumber(snapshot.ExpRate) or GetNumberAttr(petActor, "ExpRate", 1), 0) -- 当前宠物经验倍率
  local goldEarned, expEarned = PetProgressionCalc.ComputeFinalWorkReward(
    playerController,
    petActor,
    settledCount * baseWorkGold,
    settledCount * baseWorkExp,
    goldRate,
    expRate,
    1.0,
    { isOffline = true }
  )
  local expPlan, expReason = ExpLevelUp.PreviewExperience(playerController, petActor, expEarned)
  if not expPlan then
    return nil, "exp_preview_failed:" .. tostring(expReason)
  end
  return {
    SettledCount = settledCount,
    UsedHours = usedHours,
    GoldEarned = goldEarned,
    ExpEarned = expEarned,
    RemainingWorkCount = math.max(workCount - settledCount, 0),
    Behavior = 2,
    WorkYou = 0,
    ExpPlan = expPlan,
  }
end

--- 基于本次可信最新档构造离线收益冻结 payload 与绝对投影计划；不修改任何运行时经济值。
--- @param playerController userdata 玩家控制器
--- @param playerPawn userdata 玩家 Pawn
--- @param preciseExitTime number 本次精确原 ExitTime
--- @param latestData table 可信最新档
--- @param readContext table 读取上下文
--- @return table|nil payload
--- @return table|nil applyPlan
--- @return string|nil 失败原因
local function BuildOfflineOperationPayload(playerController, playerPawn, preciseExitTime, latestData, readContext)
  local latestAttributes = type(latestData.PlayerAttributes) == "table" and latestData.PlayerAttributes or nil
  if type(latestAttributes) ~= "table" then
    return nil, nil, "attributes_missing"
  end
  local baselineGold = tonumber(latestAttributes.Gold) -- 权威金币基线只来自同 owner 服务端可信档
  if baselineGold == nil then
    return nil, nil, "gold_invalid"
  end
  local permanentPrivilegeValue = GetNumberAttr(playerPawn, "PermanentTrustPrivilege", 0) -- 永久托管特权属性值
  local hasPermanentPrivilege = permanentPrivilegeValue ~= 0 -- 是否拥有永久托管特权
  local offlineIncomeHours = math.max(GetNumberAttr(playerPawn, "OfflineIncomeTime", 0), 0) -- 玩家当前托管剩余时长，单位为小时
  local elapsedOfflineHours = GetElapsedOfflineHours(playerPawn, preciseExitTime) -- 本次登录距上次退出的精确离线时长
  local settlementHours = math.min(offlineIncomeHours, elapsedOfflineHours) -- 非永久托管可用于打工结算的真实时长上限
  local remainingOfflineHours = offlineIncomeHours -- 只扣已完成的打工时长
  local remainingSettlementHours = hasPermanentPrivilege and elapsedOfflineHours or settlementHours -- 多只宠物依次结算时可继续消耗的时长
  local petStruct = playerController.PetDataStrct or {} -- 运行时宠物结构数组
  local archivedPets = latestData.PetData
  if type(archivedPets) ~= "table" then
    return nil, nil, "petdata_missing"
  end
  local totalGoldEarned = 0 -- 全部宠物累计金币
  local totalExpEarned = 0 -- 全部宠物累计经验
  local settledPets = 0 -- 至少完成一次打工的宠物数
  local totalSettledCount = 0 -- 全部宠物累计结算次数
  local hasWorkingPet = false -- 是否存在打工宠物
  local petPlans = {} -- 冻结的逐宠绝对结果
  local offlineDropTotals = {} -- 圣殿 5 阶 5 离线掉落材料聚合 { [itemId] = { itemId, count, name } }
  local accPoolsForDrops = PetProgressionCalc.GetAccountPools(playerController)
  local highestArea = 1 -- 按退出时全体宠物等级取最高解锁区，避免本轮升级影响掉落
  if accPoolsForDrops and accPoolsForDrops.offlineDropUnlocked == true then
    for _, row in ipairs(archivedPets) do
      if type(row) == "table" then
        local level = tonumber(row.Level) or 0 -- 旧档缺等级时沿用打工等级
        local area = level > 0 and (math.floor(level / 10) + 1) or math.floor(tonumber(row.WorkingLevel) or 1)
        highestArea = math.min(10, math.max(highestArea, area))
      end
    end
  end
  local origins = {} -- 运行槽在恢复失败或跳槽后可能与存档序号不同
  for _, entry in ipairs(ExpLevelUp.GetProgressEntries(playerController) or {}) do
    if entry.Actor and entry.OriginIndex then origins[entry.Actor] = entry.OriginIndex end
  end
  local slotCount = math.max(#petStruct, #archivedPets) -- 需要检查的槽位数量
  for slot = 1, slotCount do
    local structItem = petStruct[slot]
    local petActor = structItem and structItem.PetActor or nil
    if petActor then
      local origin = origins[petActor] -- 服务端登记的原始存档序号
      local behavior = math.floor(GetNumberAttr(petActor, "Behavior", 0))
      local workCount = math.max(math.floor(GetNumberAttr(petActor, "WorkCount", 0)), 0)
      if behavior == 3 and workCount > 0 then
        hasWorkingPet = true
      end
      if behavior == 3 and (not origin or type(archivedPets[origin]) ~= "table") then
        return nil, nil, "pet_origin_missing:" .. tostring(slot)
      end
      local workDurationSeconds = GetWorkDurationSeconds(playerPawn, playerController, petActor) -- 当前宠物单次打工耗时
      local plan, planReason = PlanPetOfflineWork(playerPawn, petActor, remainingSettlementHours, workDurationSeconds, playerController, archivedPets[origin])
      if plan == nil and planReason ~= nil then
        return nil, nil, "pet_plan_failed:" .. tostring(slot) .. ":" .. tostring(planReason)
      end
      if plan ~= nil then
        plan.Slot = slot
        plan.Path = petActor.PetPath or (type(archivedPets[origin]) == "table" and archivedPets[origin].Path) or ""
        local expPlan = plan.ExpPlan
        if expPlan then
          plan.OriginIndex = origin
          plan.OldLevel = expPlan.OldLevel
          plan.Level = expPlan.Level
          plan.Experience = expPlan.Experience
          plan.ExpMax = expPlan.ExpMax
          plan.CharmValue = expPlan.CharmValue
          plan.WorkingLevel = expPlan.WorkingLevel
          plan.Size = expPlan.Size
          plan.Reducing = expPlan.Reducing
        else
          local archivedPet = archivedPets[origin]
          if type(archivedPet) ~= "table" then
            return nil, nil, "pet_slot_missing:" .. tostring(slot)
          end
          plan.OldLevel = archivedPet.Level
          plan.Level = archivedPet.Level
          plan.Experience = archivedPet.Experience
          plan.ExpMax = archivedPet.EXPMax
          plan.CharmValue = archivedPet.CharmValue
          plan.WorkingLevel = archivedPet.WorkingLevel
          plan.Size = archivedPet.Size
          plan.Reducing = archivedPet.Reducing
          plan.OriginIndex = origin
        end
        plan.WorkCount = plan.RemainingWorkCount
        plan.Behavior = plan.Behavior or 2
        plan.WorkYou = plan.WorkYou or 0
        totalGoldEarned = totalGoldEarned + (plan.GoldEarned or 0)
        totalExpEarned = totalExpEarned + (plan.ExpEarned or 0)
        totalSettledCount = totalSettledCount + (plan.SettledCount or 0)
        remainingSettlementHours = math.max(remainingSettlementHours - (plan.UsedHours or 0), 0)
        if plan.SettledCount > 0 then
          settledPets = settledPets + 1
          if not hasPermanentPrivilege then
            local usedQ = math.floor((tonumber(plan.UsedHours) or 0) * 10000 + 0.5) / 10000
            remainingOfflineHours = math.max(math.floor((remainingOfflineHours - usedQ) * 10000 + 0.5) / 10000, 0)
          end
        end
        if accPoolsForDrops and accPoolsForDrops.offlineDropUnlocked == true and (plan.SettledCount or 0) > 0 then
          local area = require("Script.Common.Utils.WorkAreaConfig").Get(archivedPets[origin].NewWorkAreaId)
          local petDrops = PetTempleService.RollOfflineDrops(area and area.Index or highestArea, plan.SettledCount, accPoolsForDrops.dropRateAdd)
          for _, d in ipairs(petDrops) do
            local entry = offlineDropTotals[d.itemId]
            if entry then
              entry.count = entry.count + d.count
            else
              offlineDropTotals[d.itemId] = { itemId = d.itemId, count = d.count, name = d.name }
            end
          end
        end
        petPlans[#petPlans + 1] = plan
      end
    end
  end

  local ControllerExitGame = require("Script.gamemode.ControllerExitGame")
  local payload = ControllerExitGame.DeepCopyArchiveValue(latestData)
  local mergeOk, mergedPayload = PlayerExitGame.MergePlayerAttributesWithoutExit(payload, playerPawn, readContext.UID, "OfflineIncomePrepare")
  if not mergeOk then
    return nil, nil, "attribute_merge_failed"
  end
  payload = mergedPayload
  payload.PlayerAttributes.Gold = baselineGold + totalGoldEarned
  payload.PlayerAttributes.ExitTime = 0
  payload.PlayerAttributes.OfflineIncomeTime = remainingOfflineHours
  local offlineIncomeData = type(payload.OfflineIncome) == "table" and payload.OfflineIncome or {}
  offlineIncomeData.ExitTime = 0
  offlineIncomeData.LastSettledExitTime = preciseExitTime
  offlineIncomeData.OfflineIncomeTime = remainingOfflineHours
  payload.OfflineIncome = offlineIncomeData
  for planIndex = 1, #petPlans do
    local plan = petPlans[planIndex]
    local archivedPet = payload.PetData[plan.OriginIndex]
    if type(archivedPet) ~= "table" then
      return nil, nil, "pet_slot_missing:" .. tostring(plan.Slot)
    end
    archivedPet.Level = plan.Level
    archivedPet.Experience = plan.Experience
    archivedPet.EXPMax = plan.ExpMax
    archivedPet.WorkCount = plan.WorkCount
    archivedPet.Behavior = plan.Behavior
    archivedPet.WorkingLevel = plan.WorkingLevel
    archivedPet.Size = plan.Size
    archivedPet.Reducing = plan.Reducing
    archivedPet.CharmValue = plan.CharmValue
  end
  local offlineDropsList = {}
  for _, d in pairs(offlineDropTotals) do
    if d.count > 0 then
      local field, key = require("Script.Common.Utils.WorkAreaConfig").GetWalletKey(d.itemId)
      local target
      if field then
        payload[field] = payload[field] or {}
        target = (tonumber(payload[field][key]) or 0) + d.count
        payload[field][key] = target
      else
        target = BackpackArchiveHelper.PlanOfflineMaterial(payload, playerPawn, d.itemId, d.count)
      end
      if not target then
        -- 背包尚未就绪时将该材料降级入 PendingRewardItems 补发队列，严禁阻断整轮离线金币与经验结算
        local Phase2ArchiveHelper = require("Script.Common.Utils.Phase2ArchiveHelper")
        Phase2ArchiveHelper.EnqueuePendingReward(payload, d.itemId, d.count, "OfflineTempleDrop")
        ugcprint("【PlayerLogin+BuildOfflineOperationPayload】分支: 离线材料背包未就绪，已降级入待补发队列 itemId=" .. tostring(d.itemId) .. ", count=" .. tostring(d.count))
      else
        d.target = target -- 只在冻结副本写入，不提前发物
        offlineDropsList[#offlineDropsList + 1] = d
      end
    end
  end
  table.sort(offlineDropsList, function(a, b) return a.itemId < b.itemId end)
  local applyPlan = {
    Gold = payload.PlayerAttributes.Gold,
    ExitTime = 0,
    OfflineIncomeTime = remainingOfflineHours,
    LastSettledExitTime = preciseExitTime,
    Pets = petPlans,
    TotalGold = totalGoldEarned,
    TotalExp = totalExpEarned,
    TotalSettledCount = totalSettledCount,
    HasWorkingPet = hasWorkingPet,
    PetCount = settledPets,
    OfflineDrops = offlineDropsList,
  }
  ugcprint("【PlayerLogin+BuildOfflineOperationPayload】计划 pets=" .. tostring(settledPets) .. " count=" .. tostring(totalSettledCount) .. " remainingHours=" .. tostring(remainingOfflineHours))
  return payload, applyPlan, nil
end

--- 只补确认档与实际背包之间的差额，满包保留欠量。
local function FlushOfflineTempleDrops(playerController, playerPawn, drops)
  if not drops or #drops == 0 then return end
  local parts = {} -- 按实际状态提示
  for _, d in ipairs(drops) do
    local field, key = require("Script.Common.Utils.WorkAreaConfig").GetWalletKey(d.itemId)
    local left = 0
    if field then
      local state = require("Script.Common.Utils.Phase2ArchiveHelper").GetControllerState(playerController)
      state[field] = state[field] or {}
      state[field][key] = d.target
    else
      left = BackpackArchiveHelper.ApplyOfflineMaterial(playerPawn, playerController, d.itemId, d.target)
    end
    parts[#parts + 1] = tostring(d.name or d.itemId) .. "×" .. tostring(d.count)
      .. (left == 0 and "（已到账）" or "（待核对或补发）")
  end
  pcall(function()
    UnrealNetwork.CallUnrealRPC(playerController, playerController, OFFLINE_WORK_GOLD_TIPS_RPC, "ClientShowTiShi", "离线倍增仪掉落：" .. table.concat(parts, "、"))
  end)
end

--- 按冻结绝对结果投影运行时金币、宠物等级/经验/次数/派生属性；重复调用幂等，不叠加增量。
--- 投影前复核当前 UID/session/Pawn 仍是同一所有者，已确认数据不得被旧 Pawn 回调写回新会话。
--- @param playerController userdata 玩家控制器
--- @param playerPawn userdata 玩家 Pawn
--- @param applyPlan table 冻结投影计划
--- @param token number|nil session token
--- @param expectedUID number|string|nil 期望 UID
--- @return boolean 是否完成
--- @return string 说明
local function ApplyOfflineOperationPlan(playerController, playerPawn, applyPlan, token, expectedUID)
  if type(applyPlan) ~= "table" then
    return false, "invalid_plan"
  end
  if not playerPawn or not playerPawn:HasAuthority() then
    return false, "pawn_unavailable"
  end
  if not playerController or not playerController:HasAuthority() then
    return false, "controller_unavailable"
  end
  if playerController._ArchiveExitStarted == true then
    return false, "exit_started"
  end
  local currentUID = UGCGameSystem.GetUIDByPlayerController(playerController)
  if expectedUID ~= nil and tostring(currentUID) ~= tostring(expectedUID) then
    return false, "owner_changed"
  end
  if token ~= nil and ExpLevelUp.GetSessionToken(playerController) ~= token then
    return false, "session_changed"
  end
  local currentPawn = UGCGameSystem.GetPlayerPawnByPlayerController(playerController)
  if currentPawn ~= playerPawn then
    return false, "pawn_changed"
  end
  local petPlans = type(applyPlan.Pets) == "table" and applyPlan.Pets or {}
  for planIndex = 1, #petPlans do
    local petPlan = petPlans[planIndex]
    local expPlan = {
      OriginIndex = petPlan.OriginIndex,
      Slot = petPlan.Slot,
      Path = petPlan.Path,
      OldLevel = petPlan.OldLevel,
      Level = petPlan.Level,
      Experience = petPlan.Experience,
      ExpMax = petPlan.ExpMax,
      CharmValue = petPlan.CharmValue,
      WorkingLevel = petPlan.WorkingLevel,
      Size = petPlan.Size,
      Reducing = petPlan.Reducing,
      WorkCount = petPlan.WorkCount,
      Behavior = petPlan.Behavior,
      WorkYou = petPlan.WorkYou,
    }
    local ok, reason = ExpLevelUp.ApplyExperiencePlan(playerController, expPlan, token)
    if not ok then
      return false, "pet_apply_failed:" .. tostring(petPlan.Slot) .. ":" .. tostring(reason)
    end
  end
  local setOk, setError = pcall(function()
    UGCAttributeSystem.SetGameAttributeValue(playerPawn, "Gold", applyPlan.Gold)
    UGCAttributeSystem.SetGameAttributeValue(playerPawn, "ExitTime", 0)
    UGCAttributeSystem.SetGameAttributeValue(playerPawn, "OfflineIncomeTime", applyPlan.OfflineIncomeTime)
  end)
  if not setOk then
    return false, "attribute_apply_failed:" .. tostring(setError)
  end
  return true, "applied"
end

--- 运行离线收益操作：同 operationID 重入只推进/投影，不重新计算；确认前零经济副作用。
--- @param playerController userdata 玩家控制器
--- @param playerPawn userdata 玩家 Pawn
--- @param preciseExitTime number 精确原 ExitTime
--- @param isManualTest boolean 是否 GM 手动测试（不写档）
--- @return boolean 是否已确认并投影完成
--- @return string 结果说明
local function RunOfflineOperation(playerController, playerPawn, preciseExitTime, isManualTest)
  local ControllerExitGame = require("Script.gamemode.ControllerExitGame")
  local playerUID = UGCGameSystem.GetUIDByPlayerController(playerController)
  local token = ExpLevelUp.GetSessionToken(playerController)
  local exitTimeText = EncodeExitTimeForOperationID(preciseExitTime)
  if exitTimeText == nil then
    return false, "invalid_exit_time"
  end
  local operationID = OFFLINE_OPERATION_PREFIX .. exitTimeText
  local existing = ControllerExitGame.GetArchiveOperation(playerController, operationID)
  if not existing and ControllerExitGame.GetUnresolvedArchiveOperation(playerUID) ~= nil then
    return false, "operation_busy"
  end
  if not existing and isManualTest then
    local latestData, readCode, readContext = ControllerExitGame.ReadTrustedPlayerArchive(playerController, "OfflineIncomeManualTest", {
      UID = playerUID,
      SessionToken = token,
      LoginGeneration = playerController._PendingArchiveLoginGeneration,
    })
    if readCode ~= "TrustedArchive" or type(latestData) ~= "table" then
      return false, "read_blocked:" .. tostring(readCode)
    end
    local payload, applyPlan, buildReason = BuildOfflineOperationPayload(playerController, playerPawn, preciseExitTime, latestData, readContext)
    if payload == nil or applyPlan == nil then
      return false, "build_failed:" .. tostring(buildReason)
    end
    local applyOk, applyReason = ApplyOfflineOperationPlan(playerController, playerPawn, applyPlan, token, playerUID)
    if not applyOk then
      return false, "apply_failed:" .. tostring(applyReason)
    end
    FlushOfflineTempleDrops(playerController, playerPawn, applyPlan.OfflineDrops)
    NotifyOfflineWorkGoldTips(playerController, applyPlan.TotalGold, applyPlan.TotalExp, applyPlan.TotalSettledCount, applyPlan.OfflineIncomeTime, applyPlan.PetCount, applyPlan.HasWorkingPet, false)
    return true, "manual_applied"
  end
  -- 首次与重入共用一条确认、投影、发放路径，重入不重新抽取材料。
  local record, prepareCode = existing, nil
  if not record then
    record, prepareCode = ControllerExitGame.PrepareArchiveOperation(playerController, operationID, OFFLINE_OPERATION_KIND, function(latestData, readContext)
      local offline = latestData.OfflineIncome or {} -- 以最新可信档兜住过期的登录上下文
      if (tonumber(offline.LastSettledExitTime) or 0) >= preciseExitTime then
        return nil, nil, "already_settled"
      end
      local latestExit = tonumber(offline.ExitTime) or 0 -- 与 PetActorDic 的精确时间优先级一致
      if latestExit <= 0 then latestExit = tonumber((latestData.PlayerAttributes or {}).ExitTime) end
      if latestExit ~= preciseExitTime then
        return nil, nil, "exit_changed"
      end
      return BuildOfflineOperationPayload(playerController, playerPawn, preciseExitTime, latestData, readContext)
    end, token)
  end
  if record == nil then
    if prepareCode == "BuildRejected:already_settled" then return true, "already_settled" end
    return false, "prepare_failed:" .. tostring(prepareCode)
  end
  if record.State == "Applied" then return true, "already_applied" end
  if record.Projecting then return false, "projection_in_progress" end
  local confirmed, advanceCode = ControllerExitGame.AdvanceArchiveOperation(playerController, operationID, token, nil)
  if not confirmed then
    NotifyOfflineWorkGoldTips(playerController, 0, 0, 0, 0, 0, false, true)
    -- 有界异步定时器重试推进 SubmittedUnverified / write_not_visible，避免永久卡死零收益
    local retryN = (tonumber(playerController._OfflineOpRetryCount) or 0)
    if retryN < 10 and not playerController._OfflineOpRetryScheduled and UGCGameSystem and UGCGameSystem.SetTimer then
      playerController._OfflineOpRetryCount = retryN + 1
      playerController._OfflineOpRetryScheduled = true
      pcall(function()
        UGCGameSystem.SetTimer(playerController, function()
          playerController._OfflineOpRetryScheduled = false
          if playerController._ArchiveExitStarted == true then return end
          local okR, doneR = pcall(PlayerLogin.Execute, { Player = playerPawn, IsArchiveReady = true, IsLoginRetry = true, PreciseExitTime = preciseExitTime })
          if okR and doneR == true then
            playerController._OfflineOpRetryCount = 0
            pcall(function()
              local PlayerGetMSCard = require("Script.gamemode.PlayerGetMSCard")
              local pk = UGCGameSystem.GetPlayerKeyByPlayerController(playerController)
              if pk and (tonumber(playerController._LoginRewardsStage) or 1) < 2 then
                playerController._LoginRewardsStage = 2
                PlayerGetMSCard.PlayerKey = pk
                PlayerGetMSCard:Execute("ArchiveReady")
              end
            end)
          end
        end, 1.5, false)
      end)
    end
    return false, "processing:" .. tostring(advanceCode)
  end
  playerController._OfflineOpRetryCount = 0
  if record.State == "Applied" then return true, "already_applied" end
  record.Projecting = true
  local called, applyOk, applyReason = pcall(ApplyOfflineOperationPlan, playerController, playerPawn, record.ApplyPlan, token, record.UID)
  record.Projecting = nil
  if not called then return false, "projection_error:" .. tostring(applyOk) end
  if not applyOk then
    NotifyOfflineWorkGoldTips(playerController, 0, 0, 0, 0, 0, false, true)
    return false, "apply_pending:" .. tostring(applyReason)
  end
  local marked, markReason = ControllerExitGame.MarkArchiveOperationApplied(playerController, operationID, token)
  if markReason == "AlreadyApplied" then return true, "already_applied" end
  if not marked then
    return false, "mark_failed:" .. tostring(markReason)
  end
  -- 离线结算投影时业务仍封锁，确认整批后只计一次实际升级差。
  pcall(function()
    local tasks=require("Script.Common.Utils.TaskCenterServer")
    for _,pet in ipairs(record.ApplyPlan.Pets or {}) do
      tasks.RecordLevels(playerController,pet.OldLevel,pet.Level)
    end
  end)
  playerController._LoadedArchiveExitTime = nil
  FlushOfflineTempleDrops(playerController, playerPawn, record.ApplyPlan.OfflineDrops)
  NotifyOfflineWorkGoldTips(playerController, record.ApplyPlan.TotalGold, record.ApplyPlan.TotalExp, record.ApplyPlan.TotalSettledCount, record.ApplyPlan.OfflineIncomeTime, record.ApplyPlan.PetCount, record.ApplyPlan.HasWorkingPet, false)
  return true, "applied"
end

--- 玩家登录离线打工结算入口，仅服务端执行属性结算。
--- @param ... any 模式事件透传参数
--- @return boolean 是否完成结算流程
function PlayerLogin:Execute(...)
  local playerPawn = self.Player -- 模式事件传入的玩家 Pawn
  local hasAuthority = playerPawn and playerPawn:HasAuthority() or false -- 当前是否为服务端权威实例
  ugcprint("【PlayerLogin+Execute】入口: self=" .. tostring(self) .. ", playerPawn=" .. tostring(playerPawn) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", IsManualTest=" .. tostring(self.IsManualTest) .. ", IsLoginRetry=" .. tostring(self.IsLoginRetry))
  if playerPawn and hasAuthority then
    local playerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(playerPawn) -- 玩家对应的控制器
    if playerController and playerController._ArchiveExitStarted == true then
      -- 封口后的迟到登录/重试结算不得改属性、发奖或写档；新代控制器标记为 false，不受旧代影响。
      ugcprint("【PlayerLogin+Execute】分支: 玩家已进入退出封口，拒绝本轮离线结算")
      return false
    end
    if playerController and playerController.PetDataArr then
      local isManualTest = self.IsManualTest == true -- 是否来自GM手动测试，手动测试允许重复执行
      local archiveLoaded = playerController._PlayerArchiveLoaded == true -- 本轮玩家宠物读档是否已经完成
      local archiveTrusted = playerController._PlayerArchiveTrusted == true -- 本轮读档是否取得可信来源（未知空引导不算）
      local loginUID = UGCGameSystem.GetUIDByPlayerController(playerController) -- 本次登录结算绑定的 UID
      local loginSessionToken = ExpLevelUp.GetSessionToken(playerController) -- 本次登录结算绑定的 session token
      local loginGeneration = tonumber(playerController._PendingArchiveLoginGeneration) or 0 -- 本次登录结算绑定的登录代次
      local function IsLoginContextCurrent()
        if not playerController or not UGCObjectUtility.IsObjectValid(playerController) then
          return false
        end
        if playerController._ArchiveExitStarted == true then
          return false
        end
        if tostring(UGCGameSystem.GetUIDByPlayerController(playerController)) ~= tostring(loginUID) then
          return false
        end
        if ExpLevelUp.GetSessionToken(playerController) ~= loginSessionToken then
          return false
        end
        if (tonumber(playerController._PendingArchiveLoginGeneration) or 0) ~= loginGeneration then
          return false
        end
        return true
      end
      if not isManualTest and not archiveLoaded then
        local retryCount = tonumber(playerController._OfflineIncomeLoginRetryCount) or 0 -- 当前登录已等待读档的次数
        if retryCount < LOGIN_ARCHIVE_MAX_RETRY_COUNT then
          playerController._OfflineIncomeLoginRetryCount = retryCount + 1
          if not playerController._OfflineIncomeLoginRetryScheduled then
            playerController._OfflineIncomeLoginRetryScheduled = true
            local retryOk, retryError = pcall(function() -- 延迟重试登录结算的保护执行结果
              UGCGameSystem.SetTimer(playerController, function() -- 读档完成后重新进入本模块
                playerController._OfflineIncomeLoginRetryScheduled = false
                local retryContext = { Player = playerPawn, IsLoginRetry = true } -- 重试使用的登录上下文
                PlayerLogin.Execute(retryContext)
              end, LOGIN_ARCHIVE_RETRY_DELAY_SECONDS, false)
            end)
            ugcprint("【PlayerLogin+Execute】数据: retryScheduled=" .. tostring(retryOk) .. ", retryCount=" .. tostring(retryCount + 1) .. ", retryError=" .. tostring(retryError))
          end
          return true
        else
          ugcprint("【PlayerLogin+Execute】错误: 等待读档超过最大次数，停止本轮登录结算")
          return false
        end
      end
      if not isManualTest and not archiveTrusted then
        -- 区分新号空引导（无历史档无需离线结算，可放行阶段 2 以尽早落盘 BoostRefreshDate）与老档损坏
        if playerController._ArchiveBootstrapUnverified == true then
          ugcprint("【PlayerLogin+Execute】分支: 新号无历史档，跳过离线结算并放行后续阶段, UID=" .. tostring(loginUID))
          playerController._OfflineIncomeLoginSettled = true
          return true
        end
        ugcprint("【PlayerLogin+Execute】分支: 本轮读档未取得可信来源，拒绝清卡/发奖/属性结算, UID=" .. tostring(loginUID) .. ", Loaded=" .. tostring(archiveLoaded))
        return false
      end
      if not IsLoginContextCurrent() then
        ugcprint("【PlayerLogin+Execute】分支: 登录所有者/代次已变化，拒绝迟到结算, UID=" .. tostring(loginUID) .. ", Token=" .. tostring(loginSessionToken) .. ", Generation=" .. tostring(loginGeneration))
        return false
      end
      -- 限时卡状态刷新必须在读档可信且所有者/代次校验之后：未知读档不得清卡或写属性。
      local refreshOk, refreshError = pcall(function() -- 限时卡状态刷新结果及错误信息
        WorkTimedCardHelper.RefreshAllWorkCardStates(playerPawn)
      end)
      if refreshOk then
        -- 刷新完成
      else
        ugcprint("【PlayerLogin+Execute】错误: " .. tostring(refreshError))
      end
      if not isManualTest and playerController._OfflineIncomeLoginSettled then
        return true
      end
      -- 【BUG4】登录后回填排行榜匿名上榜设置：把存档里的玩家选择重新写回排行榜全局Actor，避免开启新对局后被重置为关闭
      local rankPrivacyRestored = RankPrivacyHelper.RestoreToGlobalActor(playerController) -- 匿名状态回填结果
      ugcprint("【PlayerLogin+Execute】数据: RankPrivacyRestored=" .. tostring(rankPrivacyRestored) .. ", UID=" .. tostring(loginUID))
      local contextExitTime = tonumber(self.PreciseExitTime) -- 调用上下文直接提供的精确退出时间戳
      local cachedExitTime = tonumber(playerController._LoadedArchiveExitTime) -- Controller在读档阶段保留的精确退出时间戳
      local preciseExitTime = contextExitTime and contextExitTime > 0 and contextExitTime or cachedExitTime -- 本轮结算使用的精确退出时间戳
      ugcprint("【PlayerLogin+Execute】关键数据: contextExitTime=" .. tostring(contextExitTime) .. ", cachedExitTime=" .. tostring(cachedExitTime) .. ", preciseExitTime=" .. tostring(preciseExitTime) .. ", playerPawn=" .. tostring(playerPawn) .. ", HasAuthority=" .. tostring(hasAuthority))

      local archivedLastSettledExitTime = tonumber(playerController._LoadedArchiveLastSettledExitTime) or 0 -- 存档中已结算过的退出时间戳
      if not isManualTest and preciseExitTime and preciseExitTime > 0 and archivedLastSettledExitTime > 0
        and math.abs(preciseExitTime - archivedLastSettledExitTime) <= SETTLED_EXIT_TIME_TOLERANCE_SECONDS then
        ugcprint("【PlayerLogin+Execute】分支: 该退出时间戳已结算过，跳过本轮离线收益以避免重复发放, preciseExitTime=" .. tostring(preciseExitTime) .. ", archivedLastSettledExitTime=" .. tostring(archivedLastSettledExitTime))
        playerController._OfflineIncomeLoginSettled = true
        return true
      end
      if not preciseExitTime or preciseExitTime <= 0 then
        -- 新号/无历史 ExitTime 时没有可结算的离线段：返回 true 让登录尾链继续月卡/补偿/教程，
        -- 不能把“无需结算”当成失败而永久停在阶段1。
        ugcprint("【PlayerLogin+Execute】分支: 本轮无有效退出时间戳，无需离线结算")
        return true
      end
      local runOk, runReason = RunOfflineOperation(playerController, playerPawn, preciseExitTime, isManualTest)
      ugcprint("【PlayerLogin+Execute】出口: RunOk=" .. tostring(runOk) .. ", Reason=" .. tostring(runReason) .. ", UID=" .. tostring(loginUID))
      if runOk then
        if not isManualTest then
          playerController._OfflineIncomeLoginSettled = true
          playerController._OfflineIncomeLoginRetryCount = nil
          playerController._LoadedArchiveExitTime = nil
        end
        return true
      end
      return false
    else
      ugcprint("【PlayerLogin+Execute】分支: 控制器或宠物数组不可用，跳过离线结算")
    end
  elseif playerPawn then
    ugcprint("【PlayerLogin+Execute】分支: 非服务端，跳过离线结算")
  else
    ugcprint("【PlayerLogin+Execute】错误: playerPawn为空")
  end
  return false
end

return PlayerLogin
