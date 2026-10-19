local PlayerLogin = {
  Player = {}, -- 模式事件传入的玩家 Pawn 引用
}

local WorkTimedCardHelper = require("Script.Common.Utils.WorkTimedCardHelper") -- 限时打工卡状态刷新工具
local RankPrivacyHelper = require("Script.Common.Utils.RankPrivacyHelper") -- 排行榜匿名状态跨局持久化模块
local TimeUtils = require("Script.Common.Utils.TimeUtils") -- 服务器时间工具，用于计算真实离线时长

local OFFLINE_WORK_GOLD_TIPS_RPC = "FWDRPC_Call" -- 客户端离线收益提示 RPC 分发器名称
local BASE_WORK_DURATION_SECONDS = 15 -- 单次打工基础耗时，单位为秒
local SECONDS_PER_HOUR = 3600 -- 小时与秒的换算常量
local TIME_CALC_EPSILON_SECONDS = 0.0001 -- 浮点换算时防止整次数被误减一的秒级容差
local LOGIN_ARCHIVE_RETRY_DELAY_SECONDS = 1 -- 读档未完成时再次检查的间隔秒数
local LOGIN_ARCHIVE_MAX_RETRY_COUNT = 5 -- 单轮登录最多等待读档完成的次数
local SETTLED_EXIT_TIME_TOLERANCE_SECONDS = 1 -- 已结算退出时间戳的比对容差秒数，避免浮点取整导致重复结算
local PERSIST_REASON_OFFLINE_SETTLED = "OfflineIncomeSettled" -- 离线收益结算结果立即写回存档的原因标记

--- 安全读取数值属性，读取失败时返回默认值。
--- @param owner userdata 属性持有者
--- @param attrName string 属性名称
--- @param defaultValue number 默认值
--- @return number 属性数值
local function GetNumberAttr(owner, attrName, defaultValue)
  --[[ output log disabled ]]
  local fallbackValue = tonumber(defaultValue) or 0 -- 属性读取失败时使用的默认数值
  local hasAuthority = owner and owner:HasAuthority() or false -- 属性持有者当前是否为服务端权威实例
  --[[ output log disabled ]]
  if owner and attrName then
    --[[ output log disabled ]]
    local readOk, valueOrError = pcall(function() -- 属性读取结果及属性值或错误信息
      return UGCAttributeSystem.GetGameAttributeValue(owner, attrName)
    end)
    if readOk then
      local attributeValue = tonumber(valueOrError) or fallbackValue -- 转换后的属性数值
      --[[ output log disabled ]]
      --[[ output log disabled ]]
      return attributeValue
    else
      ugcprint("【PlayerLogin+GetNumberAttr】错误: " .. tostring(valueOrError))
    end
  else
    --[[ output log disabled ]]
  end
  --[[ output log disabled ]]
  return fallbackValue
end

--- 结算成功后立即把结果写回存档，避免退出时存档失败导致下次登录用旧的ExitTime重复结算同一段离线时长。
--- @param playerController userdata 玩家控制器
--- @param settledExitTime number 本次结算使用的精确退出时间戳
--- @param remainingOfflineHours number 结算后剩余托管时长
--- @return boolean 是否成功写回存档
local function PersistOfflineSettlement(playerController, settledExitTime, remainingOfflineHours)
	local persistSucceeded = false -- 本次结算结果是否成功写回存档
	local persistErrorInfo = nil -- 写回过程中的错误信息
	ugcprint("【PlayerLogin+PersistOfflineSettlement】入口: playerController=" .. tostring(playerController) .. ", settledExitTime=" .. tostring(settledExitTime) .. ", remainingOfflineHours=" .. tostring(remainingOfflineHours))
	if not playerController then
		ugcprint("【PlayerLogin+PersistOfflineSettlement】错误: 控制器为空，无法写回离线结算结果")
		return false
	end
	local ok, errorInfo = pcall(function() -- 写回存档的保护执行结果及错误信息
		local ControllerExitGame = require("Script.gamemode.ControllerExitGame") -- 懒加载，避免模块级循环依赖
		local updateOk, updateError = ControllerExitGame.UpdatePlayerArchive(playerController, PERSIST_REASON_OFFLINE_SETTLED, function(archiveData)
			if type(archiveData) ~= "table" then
				return false
			end
			local offlineIncomeData = type(archiveData.OfflineIncome) == "table" and archiveData.OfflineIncome or {} -- 离线收益存档表
			offlineIncomeData.LastSettledExitTime = settledExitTime
			offlineIncomeData.OfflineIncomeTime = remainingOfflineHours
			offlineIncomeData.ExitTime = 0 -- 消费掉退出时间戳，防止下次登录重复结算同一段离线时长
			archiveData.OfflineIncome = offlineIncomeData
			local archivedPetData = type(archiveData.PetData) == "table" and archiveData.PetData or nil -- 存档中的宠物数组
			local runtimePetArray = playerController.PetDataArr -- 运行时宠物Actor数组，与存档宠物按索引一一对应
			if archivedPetData and runtimePetArray then
				local syncCount = math.min(#archivedPetData, #runtimePetArray) -- 可安全同步的宠物数量
				for petIndex = 1, syncCount do
					local petActor = runtimePetArray[petIndex] -- 当前同步的宠物Actor
					local archivedPet = archivedPetData[petIndex] -- 当前同步的宠物存档记录
					if petActor and type(archivedPet) == "table" then
						archivedPet.Behavior = math.floor(GetNumberAttr(petActor, "Behavior", archivedPet.Behavior or 1))
						archivedPet.WorkCount = math.max(math.floor(GetNumberAttr(petActor, "WorkCount", archivedPet.WorkCount or 0)), 0)
					end
				end
				ugcprint("【PlayerLogin+PersistOfflineSettlement】数据: 同步宠物打工状态数量=" .. tostring(syncCount))
			else
				ugcprint("【PlayerLogin+PersistOfflineSettlement】分支: 存档宠物数组或运行时宠物数组缺失，跳过宠物状态同步")
			end
			return true
		end)
		persistSucceeded = updateOk == true
		persistErrorInfo = updateError
	end)
	if not ok then
		persistErrorInfo = errorInfo
		ugcprint("【PlayerLogin+PersistOfflineSettlement】错误: " .. tostring(errorInfo))
	end
	ugcprint("【PlayerLogin+PersistOfflineSettlement】出口: persistSucceeded=" .. tostring(persistSucceeded) .. ", failureReason=" .. tostring(persistErrorInfo) .. ", settledExitTime=" .. tostring(settledExitTime))
	return persistSucceeded
end

--- 在离线收益结算前调用宠物现有倍率计算函数。
--- @param petActor userdata 宠物 Actor
--- @return boolean 是否刷新成功
local function RefreshPetWorkRates(petActor)
  --[[ output log disabled ]]
  local hasAuthority = petActor and petActor:HasAuthority() or false -- 宠物当前是否为服务端权威实例
  --[[ output log disabled ]]
  if petActor and type(petActor.CalculateWorkRates) == "function" then
    --[[ output log disabled ]]
    local calculateOk, calculateError = pcall(function() -- 倍率计算结果及错误信息
      petActor:CalculateWorkRates()
    end)
    if calculateOk then
      local goldRate = GetNumberAttr(petActor, "GoldRate", 1) -- 刷新后的金币倍率
      local expRate = GetNumberAttr(petActor, "ExpRate", 1) -- 刷新后的经验倍率
      --[[ output log disabled ]]
      --[[ output log disabled ]]
      return true
    else
      ugcprint("【PlayerLogin+RefreshPetWorkRates】错误: " .. tostring(calculateError))
    end
  else
    --[[ output log disabled ]]
  end
  ugcprint("【PlayerLogin+RefreshPetWorkRates】=== [刷新宠物打工倍率]完毕：失败 ===")
  return false
end

--- 按在线打工规则计算当前单次打工耗时。
--- @param playerPawn userdata 玩家 Pawn
--- @return number 单次打工耗时（秒）
local function GetWorkDurationSeconds(playerPawn)
  local hasAuthority = playerPawn and playerPawn:HasAuthority() or false -- 玩家Pawn当前是否为服务端权威实例
  local reduceSeconds = GetNumberAttr(playerPawn, "PetWorkTimeReduceTotal", 0) -- 玩家天赋提供的单次打工减免秒数
  local workDurationSeconds = math.max(BASE_WORK_DURATION_SECONDS - reduceSeconds, 1) -- 最低1秒的实际单次打工耗时
  ugcprint("【PlayerLogin+GetWorkDurationSeconds】数据: playerPawn=" .. tostring(playerPawn) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", PetWorkTimeReduceTotal=" .. tostring(reduceSeconds) .. ", workDurationSeconds=" .. tostring(workDurationSeconds))
  return workDurationSeconds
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
  ugcprint("【PlayerLogin+GetElapsedOfflineHours】数据: playerPawn=" .. tostring(playerPawn) .. ", HasAuthority=" .. tostring(playerPawn and playerPawn:HasAuthority() or false) .. ", ExitTimeSource=" .. tostring(exitTimeSource) .. ", PreciseExitTime=" .. tostring(normalizedPreciseExitTime) .. ", AttributeExitTime=" .. tostring(attributeExitTime) .. ", ExitTime=" .. tostring(exitTime) .. ", CurrentTime=" .. tostring(currentTime) .. ", ElapsedSeconds=" .. tostring(elapsedSeconds) .. ", ElapsedHours=" .. tostring(elapsedHours))
  if exitTime <= 0 or currentTime <= 0 then
    ugcprint("【PlayerLogin+GetElapsedOfflineHours】错误: ExitTime或当前服务器时间无效，不允许按未知时长结算")
    ugcprint("【PlayerLogin+GetElapsedOfflineHours】=== [计算真实离线时长]完毕：失败 ===")
    return 0
  end
  --[[ output log disabled ]]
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
  --[[ output log disabled ]]
  local goldValue = math.floor(tonumber(totalGold) or 0) -- 客户端提示使用的整数金币数
  local expValue = math.floor(tonumber(totalExp) or 0) -- 客户端 UI 使用的整数经验数
  local settledValue = math.floor(tonumber(totalSettledCount) or 0) -- 客户端 UI 使用的整数结算次数
  local remainingValue = math.max(tonumber(remainingOfflineHours) or 0, 0) -- 客户端 UI 使用的剩余离线小时数
  local petValue = math.max(math.floor(tonumber(petCount) or 0), 0) -- 客户端 UI 使用的宠物数量
  local hasAuthority = playerController and playerController:HasAuthority() or false -- 控制器当前是否为服务端权威实例
  local workingPetValue = hasWorkingPet == true -- 是否存在需要展示结算状态的打工宠物
  --[[ output log disabled ]]
  if playerController and (goldValue > 0 or expValue > 0 or settledValue > 0 or workingPetValue) then
    --[[ output log disabled ]]
    UnrealNetwork.CallUnrealRPC(playerController, playerController, OFFLINE_WORK_GOLD_TIPS_RPC, "C_ShowOfflineWorkGoldTips", goldValue, expValue, settledValue, remainingValue, petValue)
    --[[ output log disabled ]]
    return true
  else
    --[[ output log disabled ]]
    --[[ output log disabled ]]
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
  local workCount = math.max(math.floor(GetNumberAttr(petActor, "WorkCount", 0)), 0) -- 宠物剩余打工次数
  local behavior = math.floor(GetNumberAttr(petActor, "Behavior", 0)) -- 宠物行为，3表示打工
  local normalizedAvailableHours = math.max(tonumber(availableHours) or 0, 0) -- 当前可消耗的离线收益小时数
  local normalizedWorkDurationSeconds = math.max(tonumber(workDurationSeconds) or BASE_WORK_DURATION_SECONDS, 1) -- 归一化后的单次打工秒数
  local totalRequiredHours = workCount * normalizedWorkDurationSeconds / SECONDS_PER_HOUR -- 完成全部剩余次数需要的总小时数
  local playerHasAuthority = playerPawn and playerPawn:HasAuthority() or false -- 玩家Pawn当前是否为服务端权威实例
  local petHasAuthority = petActor and petActor:HasAuthority() or false -- 宠物当前是否为服务端权威实例
  ugcprint("【PlayerLogin+SettlePetOfflineWork】入口: playerPawn=" .. tostring(playerPawn) .. ", petActor=" .. tostring(petActor) .. ", PlayerHasAuthority=" .. tostring(playerHasAuthority) .. ", PetHasAuthority=" .. tostring(petHasAuthority) .. ", Behavior=" .. tostring(behavior) .. ", WorkCount=" .. tostring(workCount) .. ", AvailableHours=" .. tostring(normalizedAvailableHours) .. ", WorkDurationSeconds=" .. tostring(normalizedWorkDurationSeconds) .. ", HasPermanentPrivilege=" .. tostring(hasPermanentPrivilege))

  if behavior == 3 and workCount > 0 then
    --[[ output log disabled ]]
    local rateRefreshSuccess = RefreshPetWorkRates(petActor) -- 离线收益计算前的倍率刷新结果
    if rateRefreshSuccess then
      --[[ output log disabled ]]
      local settledCount = workCount -- 本次实际结算的打工次数
      if hasPermanentPrivilege then
        --[[ output log disabled ]]
      elseif totalRequiredHours <= normalizedAvailableHours + TIME_CALC_EPSILON_SECONDS / SECONDS_PER_HOUR then
        --[[ output log disabled ]]
      else
        local availableSeconds = normalizedAvailableHours * SECONDS_PER_HOUR -- 当前离线收益小时数换算出的秒数
        local countByTime = math.max(math.floor((availableSeconds + TIME_CALC_EPSILON_SECONDS) / normalizedWorkDurationSeconds), 0) -- 当前时长内最多可完成的次数
        settledCount = math.min(workCount, countByTime)
        --[[ output log disabled ]]
      end

      if settledCount > 0 then
        --[[ output log disabled ]]
        local usedHours = hasPermanentPrivilege and 0 or settledCount * normalizedWorkDurationSeconds / SECONDS_PER_HOUR -- 非永久托管扣除的小时数
        local baseWorkGold = math.max(GetNumberAttr(petActor, "BaseWorkGold", 0), 0) -- 离线前打工区基础金币存档值
        local baseWorkExp = math.max(GetNumberAttr(petActor, "BaseWorkExp", 0), 0) -- 离线前打工区基础经验存档值
        local goldRate = math.max(GetNumberAttr(petActor, "GoldRate", 1), 0) -- 当前宠物金币倍率
        local expRate = math.max(GetNumberAttr(petActor, "ExpRate", 1), 0) -- 当前宠物经验倍率
        local goldEarned = math.floor(settledCount * goldRate * baseWorkGold) -- 本只宠物离线金币收益
        local expEarned = math.floor(settledCount * expRate * baseWorkExp) -- 本只宠物离线经验收益
        local remainingWorkCount = math.max(workCount - settledCount, 0) -- 结算后剩余打工次数
        local currentGold = GetNumberAttr(playerPawn, "Gold", 0) -- 结算前玩家金币
        --[[ output log disabled ]]

        local settleOk, settleError = pcall(function() -- 属性结算写入结果及错误信息
          UGCAttributeSystem.SetGameAttributeValue(playerPawn, "Gold", currentGold + goldEarned)
          UGCGameSystem.SendModeCustomEvent("ExpLevelUp", petActor, expEarned)
          UGCAttributeSystem.SetGameAttributeValue(petActor, "WorkCount", remainingWorkCount)
          --[[ output log disabled ]]
          UGCAttributeSystem.SetGameAttributeValue(petActor, "Behavior", 2)
          UGCAttributeSystem.SetGameAttributeValue(petActor, "WorkYou", 0)
        end)
        if settleOk then
          ugcprint("【PlayerLogin+SettlePetOfflineWork】出口: settledCount=" .. tostring(settledCount) .. ", usedHours=" .. tostring(usedHours) .. ", goldEarned=" .. tostring(goldEarned) .. ", expEarned=" .. tostring(expEarned) .. ", remainingWorkCount=" .. tostring(remainingWorkCount))
          return settledCount, usedHours, goldEarned, expEarned
        else
          ugcprint("【PlayerLogin+SettlePetOfflineWork】错误: " .. tostring(settleError))
        end
      else
        ugcprint("【PlayerLogin+SettlePetOfflineWork】分支: 可用离线时长不足一次打工, AvailableHours=" .. tostring(normalizedAvailableHours) .. ", WorkDurationSeconds=" .. tostring(normalizedWorkDurationSeconds))
      end
    else
      ugcprint("【PlayerLogin+SettlePetOfflineWork】分支: 倍率刷新失败，为避免使用旧倍率而跳过结算")
    end
	elseif behavior == 3 and workCount <= 0 then
		-- 打工次数已耗尽却仍处于打工状态：按在线结束打工的口径终止，不产生任何收益
		local terminateOk, terminateError = pcall(function() -- 终止打工状态的保护执行结果及错误信息
			UGCAttributeSystem.SetGameAttributeValue(petActor, "WorkCount", 0)
			UGCAttributeSystem.SetGameAttributeValue(petActor, "WorkYou", 0)
			UGCAttributeSystem.SetGameAttributeValue(petActor, "Behavior", 2)
		end)
		ugcprint("【PlayerLogin+SettlePetOfflineWork】分支: 宠物打工次数已耗尽，已终止打工状态, terminateOk=" .. tostring(terminateOk) .. ", error=" .. tostring(terminateError))
  else
    ugcprint("【PlayerLogin+SettlePetOfflineWork】分支: 宠物不是有效打工状态, Behavior=" .. tostring(behavior) .. ", WorkCount=" .. tostring(workCount))
  end
  ugcprint("【PlayerLogin+SettlePetOfflineWork】出口: settledCount=0, usedHours=0, goldEarned=0, expEarned=0")
  return 0, 0, 0, 0
end

--- 玩家登录离线打工结算入口，仅服务端执行属性结算。
--- @param ... any 模式事件透传参数
--- @return boolean 是否完成结算流程
function PlayerLogin:Execute(...)
  local playerPawn = self.Player -- 模式事件传入的玩家 Pawn
  local hasAuthority = playerPawn and playerPawn:HasAuthority() or false -- 当前是否为服务端权威实例
  ugcprint("【PlayerLogin+Execute】入口: self=" .. tostring(self) .. ", playerPawn=" .. tostring(playerPawn) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", IsManualTest=" .. tostring(self.IsManualTest) .. ", IsLoginRetry=" .. tostring(self.IsLoginRetry))
  if playerPawn and hasAuthority then
    --[[ output log disabled ]]
    local refreshOk, refreshError = pcall(function() -- 限时卡状态刷新结果及错误信息
      WorkTimedCardHelper.RefreshAllWorkCardStates(playerPawn)
    end)
    if refreshOk then
      --[[ output log disabled ]]
    else
      ugcprint("【PlayerLogin+Execute】错误: " .. tostring(refreshError))
    end

    local playerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(playerPawn) -- 玩家对应的控制器
    --[[ output log disabled ]]
    if playerController and playerController.PetDataArr then
      local isManualTest = self.IsManualTest == true -- 是否来自GM手动测试，手动测试允许重复执行
      local archiveLoaded = playerController._PlayerArchiveLoaded == true -- 本轮玩家宠物读档是否已经完成
      --[[ output log disabled ]]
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
            --[[ output log disabled ]]
          end
          --[[ output log disabled ]]
          return true
        else
          ugcprint("【PlayerLogin+Execute】错误: 等待读档超过最大次数，停止本轮登录结算")
          --[[ output log disabled ]]
          return false
        end
      elseif not isManualTest and playerController._OfflineIncomeLoginSettled then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return true
      elseif not isManualTest then
        playerController._OfflineIncomeLoginSettled = true
        playerController._OfflineIncomeLoginRetryCount = nil
        --[[ output log disabled ]]
      else
        --[[ output log disabled ]]
      end
      --[[ output log disabled ]]
      -- 【BUG4】登录后回填排行榜匿名上榜设置：把存档里的玩家选择重新写回排行榜全局Actor，避免开启新对局后被重置为关闭
      local rankPrivacyRestored = RankPrivacyHelper.RestoreToGlobalActor(playerController) -- 匿名状态回填结果
      ugcprint("【PlayerLogin+Execute】数据: RankPrivacyRestored=" .. tostring(rankPrivacyRestored) .. ", UID=" .. tostring(UGCGameSystem.GetUIDByPlayerController(playerController)))
      local contextExitTime = tonumber(self.PreciseExitTime) -- 调用上下文直接提供的精确退出时间戳
      local cachedExitTime = tonumber(playerController._LoadedArchiveExitTime) -- Controller在读档阶段保留的精确退出时间戳
      local preciseExitTime = contextExitTime and contextExitTime > 0 and contextExitTime or cachedExitTime -- 本轮结算使用的精确退出时间戳
      ugcprint("【PlayerLogin+Execute】关键数据: contextExitTime=" .. tostring(contextExitTime) .. ", cachedExitTime=" .. tostring(cachedExitTime) .. ", preciseExitTime=" .. tostring(preciseExitTime) .. ", playerPawn=" .. tostring(playerPawn) .. ", HasAuthority=" .. tostring(hasAuthority))

		local archivedLastSettledExitTime = tonumber(playerController._LoadedArchiveLastSettledExitTime) or 0 -- 存档中已结算过的退出时间戳
		ugcprint("【PlayerLogin+Execute】关键数据: archivedLastSettledExitTime=" .. tostring(archivedLastSettledExitTime) .. ", preciseExitTime=" .. tostring(preciseExitTime) .. ", IsManualTest=" .. tostring(isManualTest))
		if not isManualTest and preciseExitTime and preciseExitTime > 0 and archivedLastSettledExitTime > 0
			and math.abs(preciseExitTime - archivedLastSettledExitTime) <= SETTLED_EXIT_TIME_TOLERANCE_SECONDS then
			ugcprint("【PlayerLogin+Execute】分支: 该退出时间戳已结算过，跳过本轮离线收益以避免重复发放, preciseExitTime=" .. tostring(preciseExitTime) .. ", archivedLastSettledExitTime=" .. tostring(archivedLastSettledExitTime))
			ugcprint("【PlayerLogin+Execute】=== [处理玩家离线打工结算]完毕：已结算跳过 ===")
			return true
		end
      local permanentPrivilegeValue = GetNumberAttr(playerPawn, "PermanentTrustPrivilege", 0) -- 永久托管特权属性值
      local hasPermanentPrivilege = permanentPrivilegeValue ~= 0 -- 是否拥有永久托管特权
      local offlineIncomeHours = math.max(GetNumberAttr(playerPawn, "OfflineIncomeTime", 0), 0) -- 玩家当前托管剩余时长，单位为小时
      local elapsedOfflineHours = GetElapsedOfflineHours(playerPawn, preciseExitTime) -- 本次登录距上次退出的精确离线时长，单位为小时
      local settlementHours = math.min(offlineIncomeHours, elapsedOfflineHours) -- 非永久托管可用于打工结算的真实时长上限
      local remainingOfflineHours = hasPermanentPrivilege and offlineIncomeHours or math.max(offlineIncomeHours - elapsedOfflineHours, 0) -- 登录后剩余托管时长
      local remainingSettlementHours = hasPermanentPrivilege and elapsedOfflineHours or settlementHours -- 多只宠物依次结算时可继续消耗的时长
      local workDurationSeconds = GetWorkDurationSeconds(playerPawn) -- 当前单次打工耗时，单位为秒
      local totalGoldEarned = 0 -- 本次登录全部宠物累计获得的金币
      local totalExpEarned = 0 -- 本次登录全部宠物累计获得的经验
      local totalSettledCount = 0 -- 本次登录全部宠物累计结算的次数
      local hasWorkingPet = false -- 本次是否存在处于打工状态且有剩余次数的宠物
      local workingPetCount = 0 -- 本次处于打工状态且有剩余次数的宠物数量，用于审计日志
      local petCount = #playerController.PetDataArr -- 当前宠物数量
      ugcprint("【PlayerLogin+Execute】关键数据: PermanentTrustPrivilege=" .. tostring(permanentPrivilegeValue) .. ", OfflineIncomeTime=" .. tostring(offlineIncomeHours) .. ", ElapsedOfflineHours=" .. tostring(elapsedOfflineHours) .. ", SettlementHours=" .. tostring(settlementHours) .. ", RemainingSettlementHours=" .. tostring(remainingSettlementHours) .. ", WorkDurationSeconds=" .. tostring(workDurationSeconds) .. ", PetCount=" .. tostring(petCount))

      for petIndex = 1, petCount do
        local petActor = playerController.PetDataArr[petIndex] -- 当前遍历到的宠物 Actor
        --[[ output log disabled ]]
        local petBehavior = math.floor(GetNumberAttr(petActor, "Behavior", 0)) -- 当前宠物行为状态
        local petWorkCount = math.max(math.floor(GetNumberAttr(petActor, "WorkCount", 0)), 0) -- 当前宠物剩余打工次数
        if petBehavior == 3 and petWorkCount > 0 then
          hasWorkingPet = true
          workingPetCount = workingPetCount + 1
          --[[ output log disabled ]]
        else
          --[[ output log disabled ]]
        end
        local settledCount, usedHours, goldEarned, expEarned = SettlePetOfflineWork(playerPawn, petActor, remainingSettlementHours, false, workDurationSeconds) -- 当前宠物结算结果
        totalSettledCount = totalSettledCount + settledCount
        totalGoldEarned = totalGoldEarned + goldEarned
        totalExpEarned = totalExpEarned + expEarned
        remainingSettlementHours = math.max(remainingSettlementHours - usedHours, 0)
        ugcprint("【PlayerLogin+Execute】单宠结果: PetIndex=" .. tostring(petIndex) .. ", Behavior=" .. tostring(petBehavior) .. ", WorkCount=" .. tostring(petWorkCount) .. ", SettledCount=" .. tostring(settledCount) .. ", UsedHours=" .. tostring(usedHours) .. ", RemainingSettlementHours=" .. tostring(remainingSettlementHours))
      end

      local finalizeOk, finalizeError = pcall(function() -- 玩家级结算收尾写入结果及错误信息
        if hasPermanentPrivilege then
          --[[ output log disabled ]]
        else
          --[[ output log disabled ]]
          UGCAttributeSystem.SetGameAttributeValue(playerPawn, "OfflineIncomeTime", remainingOfflineHours)
        end
        UGCAttributeSystem.SetGameAttributeValue(playerPawn, "ExitTime", 0)
      end)
      if finalizeOk then
        --[[ output log disabled ]]
        if not isManualTest then
          playerController._LoadedArchiveExitTime = nil
          ugcprint("【PlayerLogin+Execute】分支: 登录结算完成，已清理Controller精确ExitTime缓存")
        else
          ugcprint("【PlayerLogin+Execute】分支: GM手动测试完成，不修改Controller登录精确ExitTime缓存")
        end
      else
        ugcprint("【PlayerLogin+Execute】错误: " .. tostring(finalizeError))
      end

      -- 结算结果立即写回存档，避免退出时存档失败导致下次登录用旧ExitTime重复结算
      if preciseExitTime and preciseExitTime > 0 then
        if isManualTest then
          ugcprint("【PlayerLogin+Execute】分支: GM手动测试完成，不写回离线结算结果，避免污染玩家存档")
        else
          PersistOfflineSettlement(playerController, preciseExitTime, remainingOfflineHours)
        end
      else
        ugcprint("【PlayerLogin+Execute】分支: 本轮无有效退出时间戳，跳过结算结果写回")
      end

      --[[ output log disabled ]]
      NotifyOfflineWorkGoldTips(playerController, totalGoldEarned, totalExpEarned, totalSettledCount, remainingOfflineHours, petCount, hasWorkingPet)
      ugcprint("【PlayerLogin+Execute】出口: TotalSettledCount=" .. tostring(totalSettledCount) .. ", TotalGoldEarned=" .. tostring(totalGoldEarned) .. ", TotalExpEarned=" .. tostring(totalExpEarned) .. ", RemainingOfflineHours=" .. tostring(remainingOfflineHours) .. ", RemainingOfflineHours=" .. tostring(remainingOfflineHours) .. ", HasWorkingPet=" .. tostring(hasWorkingPet) .. ", WorkingPetCount=" .. tostring(workingPetCount))
      return true
    else
      --[[ output log disabled ]]
    end
  elseif playerPawn then
    --[[ output log disabled ]]
  else
    --[[ output log disabled ]]
  end
  ugcprint("【PlayerLogin+Execute】=== [处理玩家离线打工结算]完毕：失败 ===")
  return false
end

return PlayerLogin
