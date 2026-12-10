---@class UGCGameState_C:BP_UGCGameState_C
--Edit Below--
-- PIE.CheckLua 校验阶段 UGCGameSystem.UGCRequire 尚未挂载，顶层直接调用会导致整个文件校验失败并弹框。
-- 这里包一层兼容：优先走引擎 UGCRequire，不可用时退回标准 require，仍失败则静默跳过（校验阶段不阻断）。
UGCGameSystem.UGCRequire('Script.Common.ue_enum_custom')
local function SafeUGCRequire(Path)
    if UGCGameSystem and UGCGameSystem.UGCRequire then
        return UGCGameSystem.UGCRequire(Path)
    end
    local LoadOk, Module = pcall(require, Path)
    return LoadOk and Module or nil
end
SafeUGCRequire('Script.Common.ue_enum_custom')
local UGCEventSystem = require("Script.Common.Utils.UGCEventSystem")
local RankExclusiveTitle = require("Script.Common.Utils.RankExclusiveTitle")
local UIUtils = require('Script.Common.UI.UIUtils')
local ControllerExitGame = require("Script.gamemode.ControllerExitGame") -- 统一最终存档与服务端在线控制器注册模块
local CleanPetSlotManager = require("Script.Common.Utils.CleanPetSlotManager") -- 清洗区四角站位占用管理
local GamePartAccessor = require("Script.Common.Utils.GamePartAccessor") -- 排行榜 GamePart 公共访问入口

local UGCGameState = {}

-- BUG2 修复：DS 剩余时间在开局阶段可能瞬时读到 0（DS 剩余时间信息尚未就绪），
-- 旧逻辑据此立即判定 DS 关闭并把仍在加载中的玩家踢回大厅，表现为「匹配加载后闪退回和平大厅」。
-- 关服保护：普通采样只建立 pending，必须由下一独立样本按「时间差与秒数变化一致」确认后才收尾；
-- 仅本次官方 DSCloseNotify 事件读到窗口内有效秒数可立即确认，永久 received 标记与任意 reason 都不构成授权。
-- 确认后仍按 deadline 校验：正数次样本吻合才重试，零值必须连续两个独立样本且已过 deadline 才兜底。
local DS_CLOSE_TRIGGER_SECONDS = 60 -- 距离 DS 关闭进入收尾窗口的秒数
local DS_ZERO_STREAK_BEFORE_CLOSE = 2 -- 已确认后轮询零值兜底所需的连续独立零样本次数
local DS_SAMPLE_MIN_INTERVAL_SECONDS = 1 -- 普通样本推进 pending/确认/零兜底/重试所需的最小独立间隔，同帧或短间隔不累计
local DS_CONFIRM_TOLERANCE_SECONDS = 2 -- pending 确认与 confirmed 重试允许「秒数变化」与「采样时间差」之间的一致误差
local PROGRESS_SNAPSHOT_INTERVAL_SECONDS = 60 -- 运行期进度快照周期：每轮重新采集并真实提交，尽量缩小异常中断的丢档窗口

local GetGlobalActor = GamePartAccessor.GetRankingListGlobalActor -- 保留原调用名，统一走公共实现

--- 判断数值是否为可参与运算的有限 number（拒绝 nil、非 number、NaN、inf）。
--- @param value any 待判断的值
--- @return boolean 是否为有限 number
local function IsFiniteNumber(value)
    return type(value) == "number" and value == value and value - value == 0
end

--- 归一化 DS 剩余秒数：只接受有限 number 或可转数值的字符串，floor 后返回；nil/NaN/inf 一律拒绝。
--- @param rawValue any 原始剩余秒数
--- @return number|nil 归一化后的整数秒，无效时为 nil
local function NormalizeDSRemainingSeconds(rawValue)
    local value = tonumber(rawValue)
    if not IsFiniteNumber(value) then
        return nil
    end
    return math.floor(value)
end

--- 读取服务端当前游戏时间作为采样时间；调用失败或结果非有限数值时返回 nil。
--- @param self UGCGameState_C GameState 实例
--- @return number|nil 采样时间（秒）
local function GetDSSampleTime(self)
    local callOk, value = pcall(function()
        return UGCGameSystem.GetTimeSeconds(self)
    end)
    if not callOk or not IsFiniteNumber(value) then
        return nil
    end
    return value
end

--- 计算两个数值之差的绝对值。
--- @param a number 被减数
--- @param b number 减数
--- @return number 绝对差
local function AbsDSDelta(a, b)
    local delta = a - b
    if delta < 0 then
        delta = -delta
    end
    return delta
end

local function GetCurrentDateInfo()
    -- 从时间戳通过数学公式计算UTC年/月/日（不依赖 os.date 或蓝图API）
    local nowTimeStamp = TimeUtils.GetCurrentTimeSec()
    local z = math.floor(nowTimeStamp / 86400) + 719468  -- 从0000-03-01起的天数
    local era = math.floor(z / 146097)
    local doe = z - era * 146097  -- 纪元内天数 [0, 146096]
    local yoe = math.floor((doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365)
    local y = yoe + era * 400
    local doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100))  -- 年内天数 [0, 365]
    local mp = math.floor((5 * doy + 2) / 153)  -- 月偏移 [0, 11]
    local day = doy - math.floor((153 * mp + 2) / 5) + 1  -- 日 [1, 31]
    local month = mp + (mp < 10 and 3 or -9)  -- 月 [1, 12]
    local year = y + (month <= 2 and 1 or 0)  -- 年
    local dateInfo = { year = year, month = month, day = day }
    local dateStr = string.format("%04d-%02d-%02d", year, month, day)
    return dateInfo, dateStr
end

local function stopRankRegisterTimer(self)
    if self and self._rankRegisterTimer then
        UGCGameSystem.ClearTimer(self, self._rankRegisterTimer)
        self._rankRegisterTimer = nil
    end
end

--- 服务端读取 DS 剩余时间，并通过 FWDRPC 同步到所有在线客户端。
--- 无 override 时同时推进关服保护状态机一次；带 override 只做同步，不推进状态，避免事件与轮询互相递归。
---@param self UGCGameState_C GameState 实例。
---@param remainingSecondsOverride number|nil DS 关闭通知携带的剩余秒数，仅用于同步客户端，不参与关服判定。
---@return nil 无返回值。
function UGCGameState:BroadcastServerRemainingTime(remainingSecondsOverride)
    local hasAuthority = self:HasAuthority() -- 当前 GameState 是否具有服务端权限。
    if not hasAuthority then
        return nil
    end

    local remainingSeconds = nil -- 本次同步与状态推进使用的剩余秒数。
    if remainingSecondsOverride ~= nil then
        remainingSeconds = NormalizeDSRemainingSeconds(remainingSecondsOverride)
    else
        local readOk, remainingRaw = pcall(function() -- 保护服务端 DS 剩余时间接口调用。
            return UGCGameSystem.GetDSRemainingTime()
        end)
        if readOk then
            remainingSeconds = NormalizeDSRemainingSeconds(remainingRaw)
        end
        if remainingSeconds == nil then
            -- 无有效秒数：清 pending/零计数，不收尾；保留 confirmed 等待后续独立有效样本校验 deadline
            self:_ClearDSPendingAndZero("invalid_poll")
            return nil
        end
    end
    if remainingSeconds == nil then
        return nil
    end
    if remainingSeconds < 0 then
        remainingSeconds = 0 -- floor 后的负值按零处理
    end

    if remainingSecondsOverride == nil then
        -- 普通轮询每轮只推进一次；同帧/短间隔样本在状态机内被拒绝
        local sampleAt = GetDSSampleTime(self) -- 本次普通采样时间
        if sampleAt ~= nil then
            local decision = self:AdvanceDSCloseState(remainingSeconds, sampleAt, "poll") -- 本次采样对应的关服状态决策
            if decision == "close" then
                self:ExecuteDSCloseFinalSave("DSCloseNotify_Poll_Remaining=" .. tostring(remainingSeconds))
                return nil
            end
        end
    end

    local connectedControllers = ControllerExitGame.GetConnectedControllersSnapshot() -- 获取在线控制器快照。
    for controllerIndex, controller in ipairs(connectedControllers) do
        local controllerValid = controller and UGCObjectUtility.IsObjectValid(controller) or false -- 当前控制器是否有效。
        if controllerValid then
            local sendOk, sendError = pcall(function() -- 保护服务端到客户端 RPC 发送。
                UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientUpdateServerRemainingTime", remainingSeconds)
            end)
            if not sendOk then
                -- 单个客户端同步失败不阻断其他客户端
            end
        end
    end
    return nil
end

--- 清理 pending 与零阶段计数；confirmed 的 deadline 不在本函数清理（只表示当次不再授权，后续独立样本仍校验 deadline）。
--- @param reason string 清理原因，仅用于日志追踪
--- @return nil 无返回值
function UGCGameState:_ClearDSPendingAndZero(reason)
    self._dsPendingRemaining = nil
    self._dsPendingSampleAt = nil
    self._dsZeroStreak = 0
    self._dsZeroSnapshotAttempted = false
    return nil
end

--- 完整重置关服保护状态（含 confirmed），用于剩余时间回到 60 秒窗口外等撤销场景。
--- @param reason string 重置原因，仅用于日志追踪
--- @return nil 无返回值
function UGCGameState:_ResetDSCloseState(reason)
    self._dsCloseState = "idle"
    self._dsConfirmedDeadline = nil
    self:_ClearDSPendingAndZero(reason)
    return nil
end

--- 推进关服保护状态机：普通样本先 pending、下一独立样本时间吻合才 confirmed；事件样本仅本次有效。
--- 普通样本必须与上一次计入推进的样本至少间隔 DS_SAMPLE_MIN_INTERVAL_SECONDS；事件不受该门槛限制，但事件零值不能代替零样本。
--- @param remainingSeconds number 已归一化的剩余秒数（有限 number，floor 后 >= 0）
--- @param sampleAt number 本次采样时间（UGCGameSystem.GetTimeSeconds 结果）
--- @param source string 采样来源："poll" 普通轮询 / "event" 本次官方 DSCloseNotify / 其他值按普通通知处理
--- @return string 决策码：close 需要执行收尾；其余仅记录
function UGCGameState:AdvanceDSCloseState(remainingSeconds, sampleAt, source)
    if self._dsCloseHandled or self._dsCloseHandling then
        return "already" -- 收尾已完成或进行中，不再推进状态
    end
    if not IsFiniteNumber(remainingSeconds) or remainingSeconds < 0 or not IsFiniteNumber(sampleAt) then
        return "invalid" -- 任何无效输入不得推进状态
    end

    local isEvent = source == "event" -- 是否本次官方 DSCloseNotify 事件
    local closeState = self._dsCloseState or "idle" -- 推进前的关服保护状态
    local previousSampleAt = tonumber(self._dsLastDSSampleAt) or 0 -- 上一次计入推进的普通采样时间
    local sampleDelta = sampleAt - previousSampleAt -- 距上一次计入样本的秒数
    local isIndependentSample = isEvent or previousSampleAt <= 0 or sampleDelta >= DS_SAMPLE_MIN_INTERVAL_SECONDS -- 本次是否为独立样本
    if not isIndependentSample then
        return "sample_too_close" -- 同帧/短间隔样本不参与确认、零兜底与重试
    end
    self._dsLastDSSampleAt = sampleAt

    local decision = "sync" -- 默认仅同步，不改变状态
    if remainingSeconds > DS_CLOSE_TRIGGER_SECONDS then
        local hadState = closeState ~= "idle" or self._dsConfirmedDeadline ~= nil or self._dsPendingRemaining ~= nil or (tonumber(self._dsZeroStreak) or 0) > 0 -- 是否存在需要撤销的历史状态
        self:_ResetDSCloseState("remaining_out_of_window") -- >60 秒一律撤销 pending/confirmed/deadline/零计数
        if hadState then
            decision = "reset_out_of_window"
        end
    elseif isEvent and remainingSeconds <= 0 then
        decision = "event_zero_ignored" -- 事件零值不能代替轮询零样本
    elseif closeState == "confirmed" then
        local confirmedDeadline = tonumber(self._dsConfirmedDeadline) -- confirmed 时推算的 DS 关闭时间戳
        if not IsFiniteNumber(confirmedDeadline) then
            self:_ResetDSCloseState("confirmed_deadline_invalid")
            decision = "reset_confirmed_invalid"
        elseif remainingSeconds <= 0 then
            self._dsZeroStreak = (tonumber(self._dsZeroStreak) or 0) + 1 -- 已确认阶段的独立零样本
            if self._dsZeroStreak >= DS_ZERO_STREAK_BEFORE_CLOSE and sampleAt >= confirmedDeadline then
                decision = "close"
            else
                decision = "zero_wait"
            end
        else
            local expectedRemaining = confirmedDeadline - sampleAt -- 按 deadline 推算的此刻应有剩余秒数
            if expectedRemaining < 0 then
                expectedRemaining = 0
            end
            if AbsDSDelta(expectedRemaining, remainingSeconds) <= DS_CONFIRM_TOLERANCE_SECONDS then
                self._dsZeroStreak = 0
                decision = "close" -- 正数重试与 deadline 吻合，允许再次收尾
            else
                -- 大回升或与 deadline 不吻合：撤销 confirmed，重新以当前样本建立 pending
                self._dsCloseState = "pending"
                self._dsPendingRemaining = remainingSeconds
                self._dsPendingSampleAt = sampleAt
                self._dsConfirmedDeadline = nil
                self._dsZeroStreak = 0
                self._dsZeroSnapshotAttempted = false
                decision = "reconfirm_pending"
            end
        end
    elseif isEvent then
        -- 仅本次真正官方通知读到 0<r<=60 的有效秒数可立即 confirmed
        self._dsCloseState = "confirmed"
        self._dsConfirmedDeadline = sampleAt + remainingSeconds
        self._dsPendingRemaining = nil
        self._dsPendingSampleAt = nil
        self._dsZeroStreak = 0
        self._dsZeroSnapshotAttempted = false
        decision = "close"
    elseif remainingSeconds <= 0 then
        -- 未 confirmed 的急跳 0：不踢人、不 GameOver；零阶段首次独立样本尽力做一次非最终快照
        self._dsPendingRemaining = nil
        self._dsPendingSampleAt = nil
        self._dsZeroStreak = (tonumber(self._dsZeroStreak) or 0) + 1
        if self._dsZeroSnapshotAttempted ~= true then
            self._dsZeroSnapshotAttempted = true
            local snapshotOk, snapshotError = pcall(ControllerExitGame.SnapshotAllOnlinePlayers, "ZeroRemainingUnconfirmed")
            if not snapshotOk then
                ugcprint("【UGCGameState+AdvanceDSCloseState】错误: 未确认零剩余应急快照异常, Error=" .. tostring(snapshotError))
            end
        end
        decision = "zero_unconfirmed"
    elseif closeState == "pending" then
        local pendingRemaining = tonumber(self._dsPendingRemaining) -- pending 样本的剩余秒数
        local pendingSampleAt = tonumber(self._dsPendingSampleAt) -- pending 样本的采样时间
        if IsFiniteNumber(pendingRemaining) and IsFiniteNumber(pendingSampleAt) then
            local expectedRemaining = pendingRemaining - (sampleAt - pendingSampleAt) -- 按 pending 样本推算的此刻应有剩余秒数
            local deviation = AbsDSDelta(expectedRemaining, remainingSeconds) -- 推算值与实测值的偏差
            if remainingSeconds < pendingRemaining and deviation <= DS_CONFIRM_TOLERANCE_SECONDS then
                self._dsCloseState = "confirmed"
                self._dsConfirmedDeadline = sampleAt + remainingSeconds
                self._dsPendingRemaining = nil
                self._dsPendingSampleAt = nil
                self._dsZeroStreak = 0
                decision = "close"
            else
                self._dsPendingRemaining = remainingSeconds
                self._dsPendingSampleAt = sampleAt
                decision = "repending"
            end
        else
            self._dsPendingRemaining = remainingSeconds
            self._dsPendingSampleAt = sampleAt
            decision = "pending"
        end
    else
        -- 普通首次进入窗口（含大跳）：只建立 pending，不做最终保存/清洗位释放/断连/GameOver
        self._dsCloseState = "pending"
        self._dsPendingRemaining = remainingSeconds
        self._dsPendingSampleAt = sampleAt
        self._dsZeroStreak = 0
        self._dsZeroSnapshotAttempted = false
        decision = "pending"
    end

    if decision ~= "sync" then
        ugcprint("【UGCGameState+AdvanceDSCloseState】数据: Source=" .. tostring(source) .. ", Remaining=" .. tostring(remainingSeconds) .. ", SampleAt=" .. tostring(sampleAt) .. ", SampleDelta=" .. tostring(sampleDelta) .. ", State=" .. tostring(self._dsCloseState) .. ", Confirmed=" .. tostring(self._dsCloseState == "confirmed") .. ", Deadline=" .. tostring(self._dsConfirmedDeadline) .. ", ZeroStreak=" .. tostring(self._dsZeroStreak) .. ", Decision=" .. tostring(decision))
    end
    return decision
end

--- 执行 DS 关闭最终收尾：先保存全部在线玩家，再通知客户端断连，最后 GameOver 且只成功一次。
--- 保存硬失败/单玩家异常时释放处理标记、不发断连、不 GameOver，后续独立有效样本仍可重试。
--- 整个收尾体由 pcall 统一兜底：任何提前 return 或异常都必须释放 handling，原异常只上报，
--- 不得因此通知断连或 GameOver；成功标记仍保证 GameOver 只执行一次。
--- @param closeReason string 本次收尾原因
--- @return boolean 是否完成全部保存并调用 GameOver
function UGCGameState:ExecuteDSCloseFinalSave(closeReason)
    if self._dsEndPlayed == true then
        return false -- 旧实例迟到回调不得重新进入收尾
    end
    if self._dsCloseHandled then
        -- 已终局：Unknown 不报成功，且绝不重复保存/断连/GameOver。
        return self._dsGameOverState == "Returned"
    end
    if self._dsCloseHandling then
        return false -- 已有收尾流程在执行
    end
    self._dsCloseHandling = true
    local runOk, runResult = pcall(function()
        return self:_ExecuteDSCloseFinalSaveBody(closeReason)
    end)
    if not runOk then
        -- 收尾体异常：只释放本次 handling 并上报，不通知断连、不 GameOver，保留待后续独立样本重试。
        self._dsCloseHandling = false
        ugcprint("【UGCGameState+ExecuteDSCloseFinalSave】错误: 收尾流程异常，已释放handling、不通知断连、不GameOver, Error=" .. tostring(runResult))
        return false
    end
    if not self._dsCloseHandled then
        -- 收尾体提前 return 未清标记时兜底释放；成功完成时保留 finished 标记。
        self._dsCloseHandling = false
    end
    return runResult == true
end

--- ExecuteDSCloseFinalSave 的收尾体：调用方已置 handling，本函数只负责保存/通知/GameOver 与结果。
--- 关服以“每个应保存会话的目标批都取得 ReadbackVisible 凭证”为准，不以 Save 返回值、Saved 标记或 pending 为空为准。
--- @param closeReason string 本次收尾原因
--- @return boolean 是否完成全部保存并调用 GameOver
function UGCGameState:_ExecuteDSCloseFinalSaveBody(closeReason)
    local reason = tostring(closeReason or "DSCloseNotify") -- 本次收尾原因
    local connectedControllers = ControllerExitGame.GetConnectedControllersSnapshot() -- 本次收尾使用的在线控制器快照
    self._dsCloseRoundSeq = (tonumber(self._dsCloseRoundSeq) or 0) + 1
    local roundToken = "DSCloseRound:" .. tostring(self._dsCloseRoundSeq) -- 本轮推进令牌，防止线上目标与全局重试同轮双写
    local allSaved = true -- 是否存在阻断性保存失败（真正未加载且无目标的跳过不算失败）
    local skippedNotReadyCount = 0 -- 因玩家存档未加载且从未登记目标而跳过的玩家数
    local failureMessages = {} -- 玩家最终目标失败信息列表
    ugcprint("【UGCGameState+ExecuteDSCloseFinalSave】入口: Reason=" .. tostring(reason) .. ", ControllerCount=" .. tostring(#connectedControllers) .. ", Round=" .. tostring(roundToken))
    -- 1. 在线、权威、已加载（或已有最终目标）的会话建立/推进最终目标；已确认目标不重建。
    for controllerIndex, controller in ipairs(connectedControllers) do
        local controllerValid = controller and UGCObjectUtility.IsObjectValid(controller) or false -- 当前控制器是否仍有效
        if controllerValid then
            local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(controller) -- 当前控制器关联的玩家 Pawn
            local playerUID = UGCGameSystem.GetUIDByPlayerController(controller) -- 当前控制器玩家 UID
            local target = playerUID and ControllerExitGame.GetFinalTarget(playerUID) or nil -- 当前 UID 是否已有最终目标
            local archiveLoaded = controller._PlayerArchiveLoaded == true -- 本轮玩家存档是否已加载
            if archiveLoaded or target then
                local callOk, targetOk, targetMessage, targetCode = pcall(ControllerExitGame.EnsureFinalTarget, controller, playerPawn, reason, roundToken) -- 单玩家最终目标结果
                ugcprint("【UGCGameState+ExecuteDSCloseFinalSave】数据: controllerIndex=" .. tostring(controllerIndex) .. ", Controller=" .. tostring(controller) .. ", CallOk=" .. tostring(callOk) .. ", TargetOk=" .. tostring(targetOk) .. ", Code=" .. tostring(targetCode) .. ", Message=" .. tostring(targetMessage))
                if not callOk then
                    allSaved = false
                    table.insert(failureMessages, "Index=" .. tostring(controllerIndex) .. ", Error=" .. tostring(targetOk))
                elseif not targetOk then
                    if targetCode == "ArchiveNotReady" then
                        skippedNotReadyCount = skippedNotReadyCount + 1
                    else
                        allSaved = false
                        table.insert(failureMessages, "Index=" .. tostring(controllerIndex) .. ", Code=" .. tostring(targetCode) .. ", Reason=" .. tostring(targetMessage))
                    end
                end
            else
                -- 真正未加载且从未登记目标的会话：零写跳过，不算已保存。
                skippedNotReadyCount = skippedNotReadyCount + 1
            end
        end
    end
    -- 2. 已注销玩家或没有在线控制器的未解批次：同一轮统一推进一次（同轮令牌防止与线上目标双写）。
    local retrySucceeded, retryAttempted = ControllerExitGame.RetryPendingExitArchives(reason, roundToken)
    ugcprint("【UGCGameState+ExecuteDSCloseFinalSave】数据: PendingRetryAttempted=" .. tostring(retryAttempted) .. ", PendingRetrySucceeded=" .. tostring(retrySucceeded))
    -- 3. 全部应保存目标必须有读回凭证，且无未解 pending / 外部交易待核。
    local allConfirmed, blocking = ControllerExitGame.AreAllFinalTargetsConfirmed()
    if not allConfirmed then
        allSaved = false
        for blockIndex, block in ipairs(blocking) do
            table.insert(failureMessages, "Block=" .. tostring(block.State) .. ", Batch=" .. tostring(block.BatchId) .. ", Reason=" .. tostring(block.Reason))
            ugcprint("【UGCGameState+ExecuteDSCloseFinalSave】数据: blockingIndex=" .. tostring(blockIndex) .. ", State=" .. tostring(block.State) .. ", Batch=" .. tostring(block.BatchId) .. ", Reason=" .. tostring(block.Reason))
        end
    end
    ugcprint("【UGCGameState+ExecuteDSCloseFinalSave】数据: 无阻断性保存失败=" .. tostring(allSaved) .. ", 跳过未加载=" .. tostring(skippedNotReadyCount) .. ", 失败项数=" .. tostring(#failureMessages))
    if not allSaved then
        self._dsCloseHandling = false
        ugcprint("【UGCGameState+ExecuteDSCloseFinalSave】分支: 存在阻断性保存失败，释放handling、不释放清洗位、不通知断连、不GameOver，等待后续独立样本重试")
        for failureIndex, failureMessage in ipairs(failureMessages) do
            ugcprint("【UGCGameState+ExecuteDSCloseFinalSave】数据: failureIndex=" .. tostring(failureIndex) .. ", failureMessage=" .. tostring(failureMessage))
        end
        return false
    end
    -- 4. 全部目标确认后才释放清洗位；按本次收尾只执行一次并记录结果。
    if self._dsCleanSlotsReleased ~= true then
        self._dsCleanSlotsReleased = true
        local releaseOk, releasedCleanSlots = pcall(CleanPetSlotManager.ReleaseAll, "DSCloseNotify")
        self._dsCleanSlotsResult = releaseOk and releasedCleanSlots or ("error:" .. tostring(releasedCleanSlots))
        ugcprint("【UGCGameState+ExecuteDSCloseFinalSave】数据: CleanSlotReleaseOk=" .. tostring(releaseOk) .. ", Released=" .. tostring(self._dsCleanSlotsResult))
    end
    -- 5. 逐客户端独立通知，不等待 ACK；单个异常继续尝试其他客户端。
    local notifyOkCount = 0 -- 通知调用未抛异常的客户端数
    local notifyUnknownCount = 0 -- 通知调用抛异常的客户端数（不阻断其他客户端）
    for notifyIndex, notifyController in ipairs(connectedControllers) do
        local notifyValid = notifyController and UGCObjectUtility.IsObjectValid(notifyController) or false -- 待通知控制器是否有效
        if notifyValid then
            local notifyOk, notifyError = pcall(function()
                UnrealNetwork.CallUnrealRPC(notifyController, notifyController, "FWDRPC_Call", "ClientDisconnectForGameEnd", reason)
            end)
            if notifyOk then
                notifyOkCount = notifyOkCount + 1
            else
                notifyUnknownCount = notifyUnknownCount + 1
                ugcprint("【UGCGameState+ExecuteDSCloseFinalSave】错误: 客户端断连通知异常，继续其他客户端, Index=" .. tostring(notifyIndex) .. ", Error=" .. tostring(notifyError))
            end
        end
    end
    ugcprint("【UGCGameState+ExecuteDSCloseFinalSave】数据: ClientDisconnectNotifyOk=" .. tostring(notifyOkCount) .. ", NotifyUnknown=" .. tostring(notifyUnknownCount) .. ", CloseReason=" .. tostring(reason))
    -- 6. GameOver 之前置 Attempted；返回记 Returned，抛错记 Unknown，两态都禁止重放。
    self._dsGameOverState = "Attempted"
    self._dsCloseHandled = true
    self._dsCloseHandling = false
    local gameOverOk, gameOverError = pcall(function()
        UGCGameSystem.GameOver()
    end)
    if gameOverOk then
        self._dsGameOverState = "Returned"
        ugcprint("【UGCGameState+ExecuteDSCloseFinalSave】出口: GameOver调用返回, CloseReason=" .. tostring(reason))
        return true
    end
    self._dsGameOverState = "Unknown"
    ugcprint("【UGCGameState+ExecuteDSCloseFinalSave】错误: GameOver调用抛错，结果未知，禁止自动重放或报告成功, Error=" .. tostring(gameOverError) .. ", CloseReason=" .. tostring(reason))
    return false
end

--- 服务端定期把在线玩家进度落盘一次，兜住 DS 进程异常中断（崩溃 / 被回收）导致的整局进度丢失。
--- 只走进度快照，不占用最终存档状态；关服收尾开始后自动让位给正式存档。
--- @return nil 无返回值
function UGCGameState:SnapshotOnlineProgress()
    if not self:HasAuthority() then
        return nil
    end
    if self._dsCloseHandled or self._dsCloseHandling then
        return nil -- 关服收尾流程已接管，交给 HandleDSCloseNotify 的正式最终存档
    end
    local callOk, savedCount, attemptedCount = pcall(ControllerExitGame.SnapshotAllOnlinePlayers, "TimerSnapshot") -- 进度快照执行结果
    if callOk then
        ugcprint("【UGCGameState+SnapshotOnlineProgress】数据: 进度快照完成, Saved=" .. tostring(savedCount) .. ", Attempted=" .. tostring(attemptedCount))
    else
        ugcprint("【UGCGameState+SnapshotOnlineProgress】错误: 进度快照异常, Error=" .. tostring(savedCount))
    end
    return nil
end

--- 处理 DS 关闭前通知：本次官方事件读到窗口内有效秒数可立即确认收尾，否则只推进状态机并同步客户端。
--- @param remainingTimeData table|number|nil DS 关闭通知数据，官方事件通常传入包含 DSRemainingTime 的表
--- @param fromEvent boolean|nil 是否来自本次官方 DSCloseNotify 事件（GM 模拟同样走此入口，不构成永久授权）
--- @return boolean 是否完成全部保存并调用 GameOver
function UGCGameState:HandleDSCloseNotify(remainingTimeData, fromEvent)
    local isEvent = fromEvent == true -- 是否本次官方 DSCloseNotify 事件
    local hasAuthority = self:HasAuthority() -- 当前 GameState 是否具有服务端权限
    ugcprint("【UGCGameState+HandleDSCloseNotify】入口: FromEvent=" .. tostring(isEvent) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", RemainingTimeData=" .. tostring(remainingTimeData))
    if not hasAuthority then
        ugcprint("【UGCGameState+HandleDSCloseNotify】错误: 客户端不得执行DS关闭处理")
        return false
    end
    if self._dsEndPlayed == true then
        return false -- 旧实例迟到通知不得重新进入收尾
    end
    if self._dsCloseHandled then
        return self._dsGameOverState == "Returned" -- 已终局：Unknown 不报成功，不再重复处理
    end
    if self._dsCloseHandling then
        return false -- 收尾进行中
    end

    local rawRemaining = nil -- 通知载荷中的原始剩余秒数
    if type(remainingTimeData) == "table" then
        rawRemaining = remainingTimeData.DSRemainingTime
    elseif type(remainingTimeData) == "number" then
        rawRemaining = remainingTimeData
    end
    local remainingSeconds = NormalizeDSRemainingSeconds(rawRemaining) -- 归一化后的剩余秒数
    if remainingSeconds == nil then
        -- 通知载荷缺失/无效：回读 API 一次，仍无效则明确返回，保留周期快照
        local readOk, apiRemaining = pcall(function() -- 回读 DS 剩余时间的保护结果
            return UGCGameSystem.GetDSRemainingTime()
        end)
        if readOk then
            remainingSeconds = NormalizeDSRemainingSeconds(apiRemaining)
        end
    end
    if remainingSeconds == nil then
        self:_ClearDSPendingAndZero("invalid_notify")
        ugcprint("【UGCGameState+HandleDSCloseNotify】错误: 无法得到有效DS剩余秒数，本次不推进关服状态, FromEvent=" .. tostring(isEvent))
        return false
    end
    if remainingSeconds < 0 then
        remainingSeconds = 0 -- floor 后的负值按零处理
    end

    local sampleAt = GetDSSampleTime(self) -- 本次采样时间
    if sampleAt == nil then
        ugcprint("【UGCGameState+HandleDSCloseNotify】错误: 无法获得服务端采样时间，本次不推进关服状态, FromEvent=" .. tostring(isEvent))
        return false
    end

    local decision = self:AdvanceDSCloseState(remainingSeconds, sampleAt, isEvent and "event" or "notify") -- 本次通知对应的关服状态决策
    if remainingSeconds > 0 then
        self:BroadcastServerRemainingTime(remainingSeconds) -- 带 override 仅同步客户端，不推进状态，避免递归
    end
    if decision == "close" then
        return self:ExecuteDSCloseFinalSave("DSCloseNotify_Remaining=" .. tostring(remainingSeconds))
    end
    if decision == "event_zero_ignored" then
        ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 本次事件载荷为0，不能代替轮询零样本，不执行关服收尾")
    end
    return false
end

--- GameState BeginPlay：服务端注册 DS 关闭通知，客户端初始化主界面与排行榜回调。
--- @return nil 无返回值
function UGCGameState:ReceiveBeginPlay()
    --[[ output log disabled ]]
    self.SuperClass.ReceiveBeginPlay(self)
    local hasAuthority = self:HasAuthority() -- 当前 GameState 是否具有服务端权限
    --[[ output log disabled ]]
    if self:HasAuthority() then
        --[[ output log disabled ]]
        self._dsCloseHandled = false -- DS 关闭通知是否已尝试终局（含 GameOver Unknown）
        self._dsCloseHandling = false -- DS 关闭通知是否正在处理中
        self._dsGameOverState = nil -- 终局状态：nil / Attempted / Returned / Unknown
        self._dsCleanSlotsReleased = false -- 本次收尾是否已释放清洗位
        self._dsCleanSlotsResult = nil -- 本次清洗位释放结果
        self._dsEndPlayed = false -- 本实例是否已 EndPlay，阻止迟到回调重入
        self._dsCloseRoundSeq = 0 -- 收尾轮次令牌序号
        self._dsCloseState = "idle" -- 关服保护状态机：idle / pending / confirmed
        self._dsPendingRemaining = nil -- pending 样本的剩余秒数
        self._dsPendingSampleAt = nil -- pending 样本的采样时间
        self._dsConfirmedDeadline = nil -- confirmed 后推算的 DS 关闭时间戳
        self._dsZeroStreak = 0 -- confirmed 后连续独立零样本次数
        self._dsZeroSnapshotAttempted = false -- 本零阶段是否已尝试过应急快照
        self._dsLastDSSampleAt = 0 -- 上一次计入推进的普通采样时间，用于独立样本门槛
        UGCGameSystem.SetDSCloseNotify({DS_CLOSE_TRIGGER_SECONDS})
        self:BroadcastServerRemainingTime()
        self._serverRemainingTimeTimer = UGCGameSystem.SetTimer(self, function() -- 每秒向客户端同步一次服务端剩余时间。
            self:BroadcastServerRemainingTime()
        end, 1.0, true)
        self._progressSnapshotTimer = UGCGameSystem.SetTimer(self, function() -- 定期把在线玩家进度落盘，兜住 DS 异常中断导致的丢档。
            self:SnapshotOnlineProgress()
        end, PROGRESS_SNAPSHOT_INTERVAL_SECONDS, true)
        --[[ output log disabled ]]
        self._dsCloseListenerId = UGCGenericMessageSystem.ListenGlobalMessage(
            self,
            UGCGenericMessageSystem.UserDefinedMessages.UGC.UGCDSShutDownManager.DSCloseNotify,
            self,
            function(remainingTimeData)
                -- 官方 DS 关闭通知属于权威信号，标记为事件来源以立即成立关服条件
                self:HandleDSCloseNotify(remainingTimeData, true)
            end
        ) -- DS 关闭通知监听 ID；官方文档未承诺一定返回非空值
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
        UIUtils:LoadUI(self, "OpenShop")
        stopRankRegisterTimer(self)
        if not self._rankCallbackRegistered then
            self._rankRegisterTimer = UGCGameSystem.SetTimer(self, function()
                if self._rankCallbackRegistered then
                    stopRankRegisterTimer(self)
                    return
                end
                local globalActor = GetGlobalActor()
                if globalActor and UE.IsValid(globalActor) then
                    globalActor.ShowPlayerRankDataChangeDelegate:Add(self.OnPlayerRankDataChanged, self)
                    self._rankCallbackRegistered = true
                    --[[ output log disabled ]]
                    stopRankRegisterTimer(self)
                else
                    --[[ output log disabled ]]
                end
            end, 1.0, true)
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
        --[[ output log disabled ]]
    end
end

---@param RankID number Leaderboard ID
---@param RankingCycles number Season cycle (0=current / 1=history)
function UGCGameState:OnPlayerRankDataChanged(RankID, RankingCycles)
    local globalActor = GetGlobalActor()
    local playerController = STExtraGameplayStatics.GetFirstPlayerController(self)
    local uid = nil
    local playerPawn = nil

    if playerController and UE.IsValid(playerController) then
        uid = UGCGameSystem.GetUIDByPlayerController(playerController)
        playerPawn = UGCPlayerControllerSystem.GetPlayerCharacter(playerController)
    end

    local playerRankData = nil
    if globalActor and UE.IsValid(globalActor) and uid and uid > 0 and RankID then
        playerRankData = globalActor:GetPlayerRankData(uid, RankID, RankingCycles or 0)
    end

    --[[ output log disabled ]]
    --[[ output log disabled ]]









    if playerRankData then
        for k, v in pairs(playerRankData) do
            --[[ output log disabled ]]
        end
    else
        --[[ output log disabled ]]
    end

    UGCEventSystem:SendEvent(
        RankExclusiveTitle.Events.RankDataChanged,
        playerPawn,
        uid,
        RankID,
        RankingCycles or 0,
        playerRankData
    )

    --[[ output log disabled ]]
end

--[[
    ========== 客户端属性变化回调 ==========
    只负责弹窗显示，不涉及奖励发放和存档操作
]]

-- 月卡/季卡每日权益统一 UI 刷新入口：PlayerGetMSCard 在两个分支结算完后只调用这里一次
function UGCGameState:OnMonthlyCardChanged(CurValue, SeasonalValue)
	ugcprint("【UGCGameState+OnMonthlyCardChanged】入口: CurValue=" .. tostring(CurValue) .. ", SeasonalValue=" .. tostring(SeasonalValue) .. ", self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()))
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【UGCGameState+OnMonthlyCardChanged】错误: PlayerController为空")
		return
	end
	local PlayerPawn = PlayerController:K2_GetPawn() -- 当前客户端玩家Pawn，用于读取月卡/季卡属性
	local ClientMonthlyCard = 0 -- 客户端当前月卡剩余天数
	local ClientSeasonalCard = 0 -- 客户端当前季卡剩余天数
	if PlayerPawn then
		ClientMonthlyCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "MonthlyCard") or 0
		ClientSeasonalCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "SeasonalCard") or 0
	else
		ugcprint("【UGCGameState+OnMonthlyCardChanged】警告: PlayerPawn为空，属性按0处理")
	end
	local RpcMonthlyCard = tonumber(CurValue) -- 服务端随RPC下发的月卡剩余天数
	local RpcSeasonalCard = tonumber(SeasonalValue) -- 服务端随RPC下发的季卡剩余天数
	local MonthlyCard = RpcMonthlyCard ~= nil and RpcMonthlyCard or ClientMonthlyCard -- 优先使用服务端权威值
	local SeasonalCard = RpcSeasonalCard ~= nil and RpcSeasonalCard or ClientSeasonalCard -- 优先使用服务端权威值
	PlayerController._MonthlySeasonCardUIValues = {
		MonthlyCard = MonthlyCard,
		SeasonalCard = SeasonalCard,
	} -- 本次弹窗使用的权威天数缓存，供 YueKa 及子面板读取
	ugcprint("【UGCGameState+OnMonthlyCardChanged】关键数据: ClientMonthlyCard=" .. tostring(ClientMonthlyCard) .. ", ClientSeasonalCard=" .. tostring(ClientSeasonalCard) .. ", AuthoritativeMonthlyCard=" .. tostring(MonthlyCard) .. ", AuthoritativeSeasonalCard=" .. tostring(SeasonalCard) .. ", PlayerPawn=" .. tostring(PlayerPawn))
	local YueKaClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/YueKa/YueKa.YueKa_C'))
	if not YueKaClass then
		ugcprint("【UGCGameState+OnMonthlyCardChanged】错误: 无法加载YueKa类")
		return
	end
	local YueKaUI = UserWidget.NewWidgetObjectBP(PlayerController, YueKaClass)
	if not YueKaUI then
		ugcprint("【UGCGameState+OnMonthlyCardChanged】错误: 无法创建YueKaUI实例")
		return
	end
	YueKaUI:AddToViewport(500)
	ugcprint("【UGCGameState+OnMonthlyCardChanged】数据: YueKa弹窗已创建并加入视口, YueKaUI=" .. tostring(YueKaUI))
	ugcprint("【UGCGameState+OnMonthlyCardChanged】出口: 统一弹窗刷新完成")
end

-- 季卡天数变化 -> 弹窗显示季卡信息，同时判断月卡未激活时显示月卡弹窗
function UGCGameState:OnSeasonalCardChanged(CurValue)
	ugcprint("【UGCGameState+OnSeasonalCardChanged】入口: CurValue=" .. tostring(CurValue) .. ", self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()))
	
	-- 判断玩家月卡是否已激活，如果MonthlyCard不为0则不显示YueKa弹窗
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local PlayerPawn = PlayerController:K2_GetPawn()
		local SeasonalCard = tonumber(CurValue) or 0 -- 服务端随RPC下发的季卡剩余天数
		if PlayerPawn then
			local MonthlyCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "MonthlyCard") or 0
			if MonthlyCard > 0 then
				ugcprint("【UGCGameState+OnSeasonalCardChanged】分支: 月卡已激活，跳过季卡重复弹窗, MonthlyCard=" .. tostring(MonthlyCard))
				ugcprint("【UGCGameState+OnSeasonalCardChanged】出口: skippedByMonthlyCard=true")
				return
			end
			if SeasonalCard <= 0 then
				SeasonalCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "SeasonalCard") or 0
			end
			PlayerController._MonthlySeasonCardUIValues = {
				MonthlyCard = MonthlyCard,
				SeasonalCard = SeasonalCard,
			} -- 兼容旧入口：保留本次弹窗使用的权威天数缓存
			ugcprint("【UGCGameState+OnSeasonalCardChanged】关键数据: MonthlyCard=" .. tostring(MonthlyCard) .. ", SeasonalCard=" .. tostring(SeasonalCard) .. ", PlayerPawn=" .. tostring(PlayerPawn))
		else
			PlayerController._MonthlySeasonCardUIValues = {
				MonthlyCard = 0,
				SeasonalCard = SeasonalCard,
			} -- Pawn 不可用时至少保留RPC下发的季卡权威值
			ugcprint("【UGCGameState+OnSeasonalCardChanged】警告: PlayerPawn为空，无法判断月卡状态")
		end
	else
		ugcprint("【UGCGameState+OnSeasonalCardChanged】警告: PlayerController为空，无法判断月卡状态")
	end
	
	-- 月卡未激活，显示YueKa月卡弹窗
	local YueKaClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/YueKa/YueKa.YueKa_C'))
	if not YueKaClass then
		ugcprint("【UGCGameState+OnSeasonalCardChanged】错误: 无法加载YueKa类")
		return
	end
	local YueKaUI = UserWidget.NewWidgetObjectBP(PlayerController, YueKaClass)
	if not YueKaUI then
		ugcprint("【UGCGameState+OnSeasonalCardChanged】错误: 无法创建YueKaUI实例")
		return
	end
	YueKaUI:AddToViewport(500)
	ugcprint("【UGCGameState+OnSeasonalCardChanged】数据: 季卡路径已创建YueKa弹窗, YueKaUI=" .. tostring(YueKaUI))
	ugcprint("【UGCGameState+OnSeasonalCardChanged】出口: 季卡弹窗刷新完成")
end

--[[
    ========== 购买月卡/季卡回调（服务端 + 客户端共用） ==========
    bSucceeded   : 购买是否成功
    PlayerKey     : 玩家标识
    CommodityID   : 商品ID（1020=月卡，1021=季卡）
    Count         : 购买数量
    UID           : 玩家UID
    ProductID     : 商品配置ID
]]

-- function UGCGameState:ReceiveTick(DeltaTime)
-- end
--- GameState EndPlay：服务端解除 DS 通知，客户端清理排行榜回调与定时器。
--- @return nil 无返回值
function UGCGameState:ReceiveEndPlay()
    --[[ output log disabled ]]
    local hasAuthority = self:HasAuthority() -- 当前 GameState 是否具有服务端权限
    --[[ output log disabled ]]
    if hasAuthority then
        --[[ output log disabled ]]
        if self._serverRemainingTimeTimer then
            UGCGameSystem.ClearTimer(self, self._serverRemainingTimeTimer)
            self._serverRemainingTimeTimer = nil
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
        if self._progressSnapshotTimer then
            UGCGameSystem.ClearTimer(self, self._progressSnapshotTimer)
            self._progressSnapshotTimer = nil
        end
        local unlistenTarget = self._dsCloseListenerId or self -- 优先使用监听 ID，缺失时使用监听对象
        local unlistenOk, unlistenError = pcall(function() -- DS 关闭通知解除监听的保护结果与错误信息
            UGCGenericMessageSystem.UnListenMessage(
                unlistenTarget,
                UGCGenericMessageSystem.UserDefinedMessages.UGC.UGCDSShutDownManager.DSCloseNotify
            )
        end)
        if unlistenOk then
            self._dsCloseListenerId = nil
            --[[ output log disabled ]]
        else
            ugcprint("【UGCGameState+ReceiveEndPlay】错误: " .. tostring(unlistenError))
        end
        -- EndPlay 统一回收关服保护状态，避免对象复用/重播时残留 confirmed 或 pending。
        -- 已进入 GameOver Attempted/Returned/Unknown 的实例保留终局标记，迟到回调不得重新变成可调度状态。
        self:_ResetDSCloseState("ReceiveEndPlay")
        self._dsLastDSSampleAt = 0
        local wasTerminal = self._dsGameOverState == "Attempted" or self._dsGameOverState == "Returned" or self._dsGameOverState == "Unknown" -- 本实例是否已尝试终局
        if not wasTerminal then
            self._dsCloseHandled = false
            self._dsCloseHandling = false
        end
        self._dsEndPlayed = true
    else
        --[[ output log disabled ]]
        if self._rankCallbackRegistered then
            local globalActor = GetGlobalActor()
            if globalActor and UE.IsValid(globalActor) then
                globalActor.ShowPlayerRankDataChangeDelegate:Remove(self.OnPlayerRankDataChanged, self)
                --[[ output log disabled ]]
            else
                --[[ output log disabled ]]
            end
            self._rankCallbackRegistered = nil
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
        stopRankRegisterTimer(self)
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
end

return UGCGameState
