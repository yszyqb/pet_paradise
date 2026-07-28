local PlayerLogin = {
  Player = {}, -- 模式事件传入的玩家 Pawn 引用
}

local WorkTimedCardHelper = require("Script.Common.Utils.WorkTimedCardHelper") -- 限时打工卡状态刷新工具
local TimeUtils = require("Script.Common.Utils.TimeUtils") -- 服务器时间工具，用于计算真实离线时长

local OFFLINE_WORK_GOLD_TIPS_RPC = "FWDRPC_Call" -- 客户端离线收益提示 RPC 分发器名称
local BASE_WORK_DURATION_SECONDS = 60 -- 单次打工基础耗时，单位为秒
local SECONDS_PER_HOUR = 3600 -- 小时与秒的换算常量
local TIME_CALC_EPSILON_SECONDS = 0.0001 -- 浮点换算时防止整次数被误减一的秒级容差
local LOGIN_ARCHIVE_RETRY_DELAY_SECONDS = 1 -- 读档未完成时再次检查的间隔秒数
local LOGIN_ARCHIVE_MAX_RETRY_COUNT = 5 -- 单轮登录最多等待读档完成的次数

--- 安全读取数值属性，读取失败时返回默认值。
--- @param owner userdata 属性持有者
--- @param attrName string 属性名称
--- @param defaultValue number 默认值
--- @return number 属性数值
local function GetNumberAttr(owner, attrName, defaultValue)
  ugcprint("【PlayerLogin+GetNumberAttr】=== 开始[读取数值属性] ===")
  local fallbackValue = tonumber(defaultValue) or 0 -- 属性读取失败时使用的默认数值
  local hasAuthority = owner and owner:HasAuthority() or false -- 属性持有者当前是否为服务端权威实例
  ugcprint("【PlayerLogin+GetNumberAttr】数据: owner=" .. tostring(owner) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", attrName=" .. tostring(attrName) .. ", defaultValue=" .. tostring(fallbackValue))
  if owner and attrName then
    ugcprint("【PlayerLogin+GetNumberAttr】分支: 参数有效，开始读取属性")
    local readOk, valueOrError = pcall(function() -- 属性读取结果及属性值或错误信息
      return UGCAttributeSystem.GetGameAttributeValue(owner, attrName)
    end)
    if readOk then
      local attributeValue = tonumber(valueOrError) or fallbackValue -- 转换后的属性数值
      ugcprint("【PlayerLogin+GetNumberAttr】数据: attributeValue=" .. tostring(attributeValue))
      ugcprint("【PlayerLogin+GetNumberAttr】=== [读取数值属性]完毕：成功 ===")
      return attributeValue
    else
      ugcprint("【PlayerLogin+GetNumberAttr】错误: " .. tostring(valueOrError))
    end
  else
    ugcprint("【PlayerLogin+GetNumberAttr】分支: owner或attrName无效，使用默认值")
  end
  ugcprint("【PlayerLogin+GetNumberAttr】=== [读取数值属性]完毕：使用默认值 ===")
  return fallbackValue
end

--- 在离线收益结算前调用宠物现有倍率计算函数。
--- @param petActor userdata 宠物 Actor
--- @return boolean 是否刷新成功
local function RefreshPetWorkRates(petActor)
  ugcprint("【PlayerLogin+RefreshPetWorkRates】=== 开始[刷新宠物打工倍率] ===")
  local hasAuthority = petActor and petActor:HasAuthority() or false -- 宠物当前是否为服务端权威实例
  ugcprint("【PlayerLogin+RefreshPetWorkRates】数据: petActor=" .. tostring(petActor) .. ", HasAuthority=" .. tostring(hasAuthority))
  if petActor and type(petActor.CalculateWorkRates) == "function" then
    ugcprint("【PlayerLogin+RefreshPetWorkRates】分支: 找到CalculateWorkRates函数，开始调用")
    local calculateOk, calculateError = pcall(function() -- 倍率计算结果及错误信息
      petActor:CalculateWorkRates()
    end)
    if calculateOk then
      local goldRate = GetNumberAttr(petActor, "GoldRate", 1) -- 刷新后的金币倍率
      local expRate = GetNumberAttr(petActor, "ExpRate", 1) -- 刷新后的经验倍率
      ugcprint("【PlayerLogin+RefreshPetWorkRates】数据: GoldRate=" .. tostring(goldRate) .. ", ExpRate=" .. tostring(expRate))
      ugcprint("【PlayerLogin+RefreshPetWorkRates】=== [刷新宠物打工倍率]完毕：成功 ===")
      return true
    else
      ugcprint("【PlayerLogin+RefreshPetWorkRates】错误: " .. tostring(calculateError))
    end
  else
    ugcprint("【PlayerLogin+RefreshPetWorkRates】分支: 宠物或CalculateWorkRates函数无效")
  end
  ugcprint("【PlayerLogin+RefreshPetWorkRates】=== [刷新宠物打工倍率]完毕：失败 ===")
  return false
end

--- 按在线打工规则计算当前单次打工耗时。
--- @param playerPawn userdata 玩家 Pawn
--- @return number 单次打工耗时（秒）
local function GetWorkDurationSeconds(playerPawn)
  ugcprint("【PlayerLogin+GetWorkDurationSeconds】=== 开始[计算单次打工耗时] ===")
  local hasAuthority = playerPawn and playerPawn:HasAuthority() or false -- 玩家Pawn当前是否为服务端权威实例
  local reduceSeconds = GetNumberAttr(playerPawn, "PetWorkTimeReduceTotal", 0) -- 玩家天赋提供的单次打工减免秒数
  local workDurationSeconds = math.max(BASE_WORK_DURATION_SECONDS - reduceSeconds, 1) -- 最低1秒的实际单次打工耗时
  ugcprint("【PlayerLogin+GetWorkDurationSeconds】数据: playerPawn=" .. tostring(playerPawn) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", BaseDurationSeconds=" .. tostring(BASE_WORK_DURATION_SECONDS) .. ", ReduceSeconds=" .. tostring(reduceSeconds) .. ", WorkDurationSeconds=" .. tostring(workDurationSeconds))
  ugcprint("【PlayerLogin+GetWorkDurationSeconds】=== [计算单次打工耗时]完毕：成功 ===")
  return workDurationSeconds
end

--- 计算本次登录距上次退出的真实离线时长，时间源无效时不发放离线收益。
---@param playerPawn userdata 玩家 Pawn
---@return number 离线时长（小时）
local function GetElapsedOfflineHours(playerPawn)
  ugcprint("【PlayerLogin+GetElapsedOfflineHours】=== 开始[计算真实离线时长] ===")
  local exitTime = GetNumberAttr(playerPawn, "ExitTime", 0) -- 存档恢复后的玩家上次退出时间戳
  local currentTime = TimeUtils.GetCurrentTimeSec() -- 当前服务器时间戳
  local elapsedSeconds = math.max(currentTime - exitTime, 0) -- 本次登录与上次退出之间的秒数
  local elapsedHours = elapsedSeconds / SECONDS_PER_HOUR -- 归一化后的真实离线小时数
  ugcprint("【PlayerLogin+GetElapsedOfflineHours】数据: playerPawn=" .. tostring(playerPawn) .. ", HasAuthority=" .. tostring(playerPawn and playerPawn:HasAuthority() or false) .. ", ExitTime=" .. tostring(exitTime) .. ", CurrentTime=" .. tostring(currentTime) .. ", ElapsedSeconds=" .. tostring(elapsedSeconds) .. ", ElapsedHours=" .. tostring(elapsedHours))
  if exitTime <= 0 or currentTime <= 0 then
    ugcprint("【PlayerLogin+GetElapsedOfflineHours】错误: ExitTime或当前服务器时间无效，不允许按未知时长结算")
    ugcprint("【PlayerLogin+GetElapsedOfflineHours】=== [计算真实离线时长]完毕：失败 ===")
    return 0
  end
  ugcprint("【PlayerLogin+GetElapsedOfflineHours】=== [计算真实离线时长]完毕：成功 ===")
  return elapsedHours
end

--- 通知客户端显示离线打工收益汇总。
---@param playerController userdata 玩家控制器
---@param totalGold number 总金币收益
---@param totalExp number 总经验收益
---@param totalSettledCount number 总结算次数
---@param remainingOfflineHours number 结算后剩余离线时长
---@param petCount number 本次处理的宠物数量
---@param hasWorkingPet boolean 是否存在处于打工状态且有剩余次数的宠物
---@return boolean 是否发送成功
local function NotifyOfflineWorkGoldTips(playerController, totalGold, totalExp, totalSettledCount, remainingOfflineHours, petCount, hasWorkingPet)
  ugcprint("【PlayerLogin+NotifyOfflineWorkGoldTips】=== 开始[发送离线收益提示] ===")
  local goldValue = math.floor(tonumber(totalGold) or 0) -- 客户端提示使用的整数金币数
  local expValue = math.floor(tonumber(totalExp) or 0) -- 客户端 UI 使用的整数经验数
  local settledValue = math.floor(tonumber(totalSettledCount) or 0) -- 客户端 UI 使用的整数结算次数
  local remainingValue = math.max(tonumber(remainingOfflineHours) or 0, 0) -- 客户端 UI 使用的剩余离线小时数
  local petValue = math.max(math.floor(tonumber(petCount) or 0), 0) -- 客户端 UI 使用的宠物数量
  local hasAuthority = playerController and playerController:HasAuthority() or false -- 控制器当前是否为服务端权威实例
  local workingPetValue = hasWorkingPet == true -- 是否存在需要展示结算状态的打工宠物
  ugcprint("【PlayerLogin+NotifyOfflineWorkGoldTips】数据: playerController=" .. tostring(playerController) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", totalGold=" .. tostring(goldValue) .. ", totalExp=" .. tostring(expValue) .. ", settledCount=" .. tostring(settledValue) .. ", remainingHours=" .. tostring(remainingValue) .. ", petCount=" .. tostring(petValue) .. ", hasWorkingPet=" .. tostring(workingPetValue))
  if playerController and (goldValue > 0 or expValue > 0 or settledValue > 0 or workingPetValue) then
    ugcprint("【PlayerLogin+NotifyOfflineWorkGoldTips】分支: 参数有效，通过FWDRPC发送离线收益汇总")
    UnrealNetwork.CallUnrealRPC(playerController, playerController, OFFLINE_WORK_GOLD_TIPS_RPC, "C_ShowOfflineWorkGoldTips", goldValue, expValue, settledValue, remainingValue, petValue)
    ugcprint("【PlayerLogin+NotifyOfflineWorkGoldTips】=== [发送离线收益提示]完毕：成功 ===")
    return true
  else
    ugcprint("【PlayerLogin+NotifyOfflineWorkGoldTips】分支: 控制器无效且无可展示的打工状态，不发送提示")
    ugcprint("【PlayerLogin+NotifyOfflineWorkGoldTips】=== [发送离线收益提示]完毕：跳过 ===")
    return false
  end
end

--- 按次数、倍率和离线前打工区基础值结算单只宠物。
--- @param playerPawn userdata 玩家 Pawn
--- @param petActor userdata 宠物 Actor
--- @param availableHours number 当前剩余离线收益时长（小时）
--- @param hasPermanentPrivilege boolean 是否拥有永久托管特权
--- @param workDurationSeconds number 单次打工耗时（秒）
--- @return number 已结算次数
--- @return number 已消耗离线收益时长（小时）
--- @return number 获得金币
--- @return number 获得经验
local function SettlePetOfflineWork(playerPawn, petActor, availableHours, hasPermanentPrivilege, workDurationSeconds)
  ugcprint("【PlayerLogin+SettlePetOfflineWork】=== 开始[结算单只宠物离线打工] ===")
  local workCount = math.max(math.floor(GetNumberAttr(petActor, "WorkCount", 0)), 0) -- 宠物剩余打工次数
  local behavior = math.floor(GetNumberAttr(petActor, "Behavior", 0)) -- 宠物行为，3表示打工
  local normalizedAvailableHours = math.max(tonumber(availableHours) or 0, 0) -- 当前可消耗的离线收益小时数
  local normalizedWorkDurationSeconds = math.max(tonumber(workDurationSeconds) or BASE_WORK_DURATION_SECONDS, 1) -- 归一化后的单次打工秒数
  local totalRequiredHours = workCount * normalizedWorkDurationSeconds / SECONDS_PER_HOUR -- 完成全部剩余次数需要的总小时数
  local playerHasAuthority = playerPawn and playerPawn:HasAuthority() or false -- 玩家Pawn当前是否为服务端权威实例
  local petHasAuthority = petActor and petActor:HasAuthority() or false -- 宠物当前是否为服务端权威实例
  ugcprint("【PlayerLogin+SettlePetOfflineWork】数据: playerPawn=" .. tostring(playerPawn) .. ", PlayerHasAuthority=" .. tostring(playerHasAuthority) .. ", petActor=" .. tostring(petActor) .. ", PetHasAuthority=" .. tostring(petHasAuthority) .. ", Behavior=" .. tostring(behavior) .. ", WorkCount=" .. tostring(workCount) .. ", AvailableHours=" .. tostring(normalizedAvailableHours) .. ", PermanentPrivilege=" .. tostring(hasPermanentPrivilege) .. ", WorkDurationSeconds=" .. tostring(normalizedWorkDurationSeconds) .. ", TotalRequiredHours=" .. tostring(totalRequiredHours))

  if behavior == 3 and workCount > 0 then
    ugcprint("【PlayerLogin+SettlePetOfflineWork】分支: 宠物处于打工状态且有剩余次数")
    local rateRefreshSuccess = RefreshPetWorkRates(petActor) -- 离线收益计算前的倍率刷新结果
    if rateRefreshSuccess then
      ugcprint("【PlayerLogin+SettlePetOfflineWork】分支: 倍率刷新成功，开始计算可结算次数")
      local settledCount = workCount -- 本次实际结算的打工次数
      if hasPermanentPrivilege then
        ugcprint("【PlayerLogin+SettlePetOfflineWork】分支: 永久托管无需判断OfflineIncomeTime，结算全部剩余次数")
      elseif totalRequiredHours <= normalizedAvailableHours + TIME_CALC_EPSILON_SECONDS / SECONDS_PER_HOUR then
        ugcprint("【PlayerLogin+SettlePetOfflineWork】分支: 全部次数所需时长未超过OfflineIncomeTime，结算全部次数")
      else
        local availableSeconds = normalizedAvailableHours * SECONDS_PER_HOUR -- 当前离线收益小时数换算出的秒数
        local countByTime = math.max(math.floor((availableSeconds + TIME_CALC_EPSILON_SECONDS) / normalizedWorkDurationSeconds), 0) -- 当前时长内最多可完成的次数
        settledCount = math.min(workCount, countByTime)
        ugcprint("【PlayerLogin+SettlePetOfflineWork】分支: 全部次数所需时长超过OfflineIncomeTime，CountByTime=" .. tostring(countByTime) .. ", SettledCount=" .. tostring(settledCount))
      end

      if settledCount > 0 then
        ugcprint("【PlayerLogin+SettlePetOfflineWork】分支: 可结算次数大于0，开始发放收益")
        local usedHours = hasPermanentPrivilege and 0 or settledCount * normalizedWorkDurationSeconds / SECONDS_PER_HOUR -- 非永久托管扣除的小时数
        local baseWorkGold = math.max(GetNumberAttr(petActor, "BaseWorkGold", 0), 0) -- 离线前打工区基础金币存档值
        local baseWorkExp = math.max(GetNumberAttr(petActor, "BaseWorkExp", 0), 0) -- 离线前打工区基础经验存档值
        local goldRate = math.max(GetNumberAttr(petActor, "GoldRate", 1), 0) -- 当前宠物金币倍率
        local expRate = math.max(GetNumberAttr(petActor, "ExpRate", 1), 0) -- 当前宠物经验倍率
        local goldEarned = math.floor(settledCount * goldRate * baseWorkGold) -- 本只宠物离线金币收益
        local expEarned = math.floor(settledCount * expRate * baseWorkExp) -- 本只宠物离线经验收益
        local remainingWorkCount = math.max(workCount - settledCount, 0) -- 结算后剩余打工次数
        local currentGold = GetNumberAttr(playerPawn, "Gold", 0) -- 结算前玩家金币
        ugcprint("【PlayerLogin+SettlePetOfflineWork】数据: SettledCount=" .. tostring(settledCount) .. ", UsedHours=" .. tostring(usedHours) .. ", BaseWorkGold=" .. tostring(baseWorkGold) .. ", BaseWorkExp=" .. tostring(baseWorkExp) .. ", GoldRate=" .. tostring(goldRate) .. ", ExpRate=" .. tostring(expRate) .. ", GoldEarned=" .. tostring(goldEarned) .. ", ExpEarned=" .. tostring(expEarned) .. ", RemainingWorkCount=" .. tostring(remainingWorkCount))

        local settleOk, settleError = pcall(function() -- 属性结算写入结果及错误信息
          UGCAttributeSystem.SetGameAttributeValue(playerPawn, "Gold", currentGold + goldEarned)
          UGCGameSystem.SendModeCustomEvent("ExpLevelUp", petActor, expEarned)
          UGCAttributeSystem.SetGameAttributeValue(petActor, "WorkCount", remainingWorkCount)
          ugcprint("【PlayerLogin+SettlePetOfflineWork】分支: 本次离线收益已结算，收回宠物至仓库状态")
          UGCAttributeSystem.SetGameAttributeValue(petActor, "Behavior", 2)
          UGCAttributeSystem.SetGameAttributeValue(petActor, "WorkYou", 0)
        end)
        if settleOk then
          ugcprint("【PlayerLogin+SettlePetOfflineWork】=== [结算单只宠物离线打工]完毕：成功 ===")
          return settledCount, usedHours, goldEarned, expEarned
        else
          ugcprint("【PlayerLogin+SettlePetOfflineWork】错误: " .. tostring(settleError))
        end
      else
        ugcprint("【PlayerLogin+SettlePetOfflineWork】分支: OfflineIncomeTime不足以完成一次打工，不结算")
      end
    else
      ugcprint("【PlayerLogin+SettlePetOfflineWork】分支: 倍率刷新失败，为避免使用旧倍率而跳过结算")
    end
  else
    ugcprint("【PlayerLogin+SettlePetOfflineWork】分支: 宠物非打工状态或没有剩余次数，跳过结算")
  end
  ugcprint("【PlayerLogin+SettlePetOfflineWork】=== [结算单只宠物离线打工]完毕：未结算 ===")
  return 0, 0, 0, 0
end

--- 玩家登录离线打工结算入口，仅服务端执行属性结算。
--- @param ... any 模式事件透传参数
--- @return boolean 是否完成结算流程
function PlayerLogin:Execute(...)
  ugcprint("【PlayerLogin+Execute】=== 开始[处理玩家离线打工结算] ===")
  local playerPawn = self.Player -- 模式事件传入的玩家 Pawn
  local hasAuthority = playerPawn and playerPawn:HasAuthority() or false -- 当前是否为服务端权威实例
  ugcprint("【PlayerLogin+Execute】数据: self=" .. tostring(self) .. ", playerPawn=" .. tostring(playerPawn) .. ", HasAuthority=" .. tostring(hasAuthority))
  if playerPawn and hasAuthority then
    ugcprint("【PlayerLogin+Execute】分支: 服务端开始执行离线打工结算")
    local refreshOk, refreshError = pcall(function() -- 限时卡状态刷新结果及错误信息
      WorkTimedCardHelper.RefreshAllWorkCardStates(playerPawn)
    end)
    if refreshOk then
      ugcprint("【PlayerLogin+Execute】分支: 限时打工卡状态刷新成功")
    else
      ugcprint("【PlayerLogin+Execute】错误: " .. tostring(refreshError))
    end

    local playerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(playerPawn) -- 玩家对应的控制器
    ugcprint("【PlayerLogin+Execute】数据: playerController=" .. tostring(playerController))
    if playerController and playerController.PetDataArr then
      local isManualTest = self.IsManualTest == true -- 是否来自GM手动测试，手动测试允许重复执行
      local archiveLoaded = playerController._PlayerArchiveLoaded == true -- 本轮玩家宠物读档是否已经完成
      ugcprint("【PlayerLogin+Execute】数据: isManualTest=" .. tostring(isManualTest) .. ", archiveLoaded=" .. tostring(archiveLoaded) .. ", loginSettled=" .. tostring(playerController._OfflineIncomeLoginSettled))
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
          else
            ugcprint("【PlayerLogin+Execute】分支: 已存在读档重试定时器，跳过重复创建")
          end
          ugcprint("【PlayerLogin+Execute】=== [处理玩家离线打工结算]完毕：等待读档 ===")
          return true
        else
          ugcprint("【PlayerLogin+Execute】错误: 等待读档超过最大次数，停止本轮登录结算")
          ugcprint("【PlayerLogin+Execute】=== [处理玩家离线打工结算]完毕：读档超时 ===")
          return false
        end
      elseif not isManualTest and playerController._OfflineIncomeLoginSettled then
        ugcprint("【PlayerLogin+Execute】分支: 本轮登录离线收益已经结算，跳过重复执行")
        ugcprint("【PlayerLogin+Execute】=== [处理玩家离线打工结算]完毕：已结算 ===")
        return true
      elseif not isManualTest then
        playerController._OfflineIncomeLoginSettled = true
        playerController._OfflineIncomeLoginRetryCount = nil
        ugcprint("【PlayerLogin+Execute】分支: 读档已完成，锁定本轮登录结算并开始逐宠物结算")
      else
        ugcprint("【PlayerLogin+Execute】分支: GM手动测试，跳过本轮登录幂等锁")
      end
      ugcprint("【PlayerLogin+Execute】分支: 控制器和宠物数组有效，开始逐宠物结算")
      local permanentPrivilegeValue = GetNumberAttr(playerPawn, "PermanentTrustPrivilege", 0) -- 永久托管特权属性值
      local hasPermanentPrivilege = permanentPrivilegeValue ~= 0 -- 是否拥有永久托管特权
      local offlineIncomeHours = math.max(GetNumberAttr(playerPawn, "OfflineIncomeTime", 0), 0) -- 玩家当前托管剩余时长，单位为小时
      local elapsedOfflineHours = GetElapsedOfflineHours(playerPawn) -- 本次登录距上次退出的真实离线时长，单位为小时
      local settlementHours = math.min(offlineIncomeHours, elapsedOfflineHours) -- 非永久托管可用于打工结算的真实时长上限
      local remainingOfflineHours = hasPermanentPrivilege and offlineIncomeHours or math.max(offlineIncomeHours - elapsedOfflineHours, 0) -- 登录后剩余托管时长
      local remainingSettlementHours = hasPermanentPrivilege and elapsedOfflineHours or settlementHours -- 多只宠物依次结算时可继续消耗的时长
      local workDurationSeconds = GetWorkDurationSeconds(playerPawn) -- 当前单次打工耗时，单位为秒
      local totalGoldEarned = 0 -- 本次登录全部宠物累计获得的金币
      local totalExpEarned = 0 -- 本次登录全部宠物累计获得的经验
      local totalSettledCount = 0 -- 本次登录全部宠物累计结算的次数
      local hasWorkingPet = false -- 本次是否存在处于打工状态且有剩余次数的宠物
      local petCount = #playerController.PetDataArr -- 当前宠物数量
      ugcprint("【PlayerLogin+Execute】数据: PermanentPrivilege=" .. tostring(hasPermanentPrivilege) .. ", OfflineIncomeTimeHours=" .. tostring(offlineIncomeHours) .. ", ElapsedOfflineHours=" .. tostring(elapsedOfflineHours) .. ", SettlementHours=" .. tostring(settlementHours) .. ", RemainingOfflineHours=" .. tostring(remainingOfflineHours) .. ", WorkDurationSeconds=" .. tostring(workDurationSeconds) .. ", PetCount=" .. tostring(petCount))

      for petIndex = 1, petCount do
        local petActor = playerController.PetDataArr[petIndex] -- 当前遍历到的宠物 Actor
        ugcprint("【PlayerLogin+Execute】数据: petIndex=" .. tostring(petIndex) .. ", petActor=" .. tostring(petActor) .. ", RemainingSettlementHoursBefore=" .. tostring(remainingSettlementHours))
        local petBehavior = math.floor(GetNumberAttr(petActor, "Behavior", 0)) -- 当前宠物行为状态
        local petWorkCount = math.max(math.floor(GetNumberAttr(petActor, "WorkCount", 0)), 0) -- 当前宠物剩余打工次数
        if petBehavior == 3 and petWorkCount > 0 then
          hasWorkingPet = true
          ugcprint("【PlayerLogin+Execute】分支: 发现有效打工宠物, petIndex=" .. tostring(petIndex) .. ", WorkCount=" .. tostring(petWorkCount))
        else
          ugcprint("【PlayerLogin+Execute】分支: 当前宠物无需离线结算, petIndex=" .. tostring(petIndex) .. ", Behavior=" .. tostring(petBehavior) .. ", WorkCount=" .. tostring(petWorkCount))
        end
        local settledCount, usedHours, goldEarned, expEarned = SettlePetOfflineWork(playerPawn, petActor, remainingSettlementHours, false, workDurationSeconds) -- 当前宠物结算结果
        totalSettledCount = totalSettledCount + settledCount
        totalGoldEarned = totalGoldEarned + goldEarned
        totalExpEarned = totalExpEarned + expEarned
        remainingSettlementHours = math.max(remainingSettlementHours - usedHours, 0)
        ugcprint("【PlayerLogin+Execute】分支: 已扣除本次宠物实际占用的结算窗口, usedHours=" .. tostring(usedHours) .. ", remainingSettlementHours=" .. tostring(remainingSettlementHours))
      end

      local finalizeOk, finalizeError = pcall(function() -- 玩家级结算收尾写入结果及错误信息
        if hasPermanentPrivilege then
          ugcprint("【PlayerLogin+Execute】分支: 永久托管保持OfflineIncomeTime不变")
        else
          ugcprint("【PlayerLogin+Execute】分支: 非永久托管写回剩余OfflineIncomeTime小时数")
          UGCAttributeSystem.SetGameAttributeValue(playerPawn, "OfflineIncomeTime", remainingOfflineHours)
        end
        UGCAttributeSystem.SetGameAttributeValue(playerPawn, "ExitTime", 0)
      end)
      if finalizeOk then
        ugcprint("【PlayerLogin+Execute】分支: 玩家级结算属性写回成功")
      else
        ugcprint("【PlayerLogin+Execute】错误: " .. tostring(finalizeError))
      end

      ugcprint("【PlayerLogin+Execute】数据: TotalSettledCount=" .. tostring(totalSettledCount) .. ", TotalGoldEarned=" .. tostring(totalGoldEarned) .. ", TotalExpEarned=" .. tostring(totalExpEarned) .. ", RemainingOfflineHours=" .. tostring(remainingOfflineHours))
      NotifyOfflineWorkGoldTips(playerController, totalGoldEarned, totalExpEarned, totalSettledCount, remainingOfflineHours, petCount, hasWorkingPet)
      ugcprint("【PlayerLogin+Execute】=== [处理玩家离线打工结算]完毕：成功 ===")
      return true
    else
      ugcprint("【PlayerLogin+Execute】分支: 控制器或宠物数组无效，无法执行离线结算")
    end
  elseif playerPawn then
    ugcprint("【PlayerLogin+Execute】分支: 当前为客户端，不执行服务端离线收益结算")
  else
    ugcprint("【PlayerLogin+Execute】分支: 玩家Pawn为空，无法执行离线收益结算")
  end
  ugcprint("【PlayerLogin+Execute】=== [处理玩家离线打工结算]完毕：失败 ===")
  return false
end

return PlayerLogin
