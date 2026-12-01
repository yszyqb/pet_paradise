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
-- 关服收尾窗口：官方 SetDSCloseNotify({60}) 与每秒轮询共同使用；剩余时间进入 60 秒即执行最终存档、通知客户端断连并调用 GameOver。
-- 轮询来源仍保留「曾读到过正数剩余时间 + 连续两次读到非正数」的零值保护；官方 DSCloseNotify 事件来源不受该保护限制。
local DS_CLOSE_TRIGGER_SECONDS = 60 -- 距离 DS 关闭进入收尾窗口的秒数
local DS_ZERO_STREAK_BEFORE_CLOSE = 2 -- 轮询来源判定零值关服前需连续读到的非正数次数
local PROGRESS_SNAPSHOT_INTERVAL_SECONDS = 120 -- 运行期进度快照周期：DS 异常中断（崩溃 / 被回收）时最多只丢一个周期的进度
local DS_REMAINING_JUMP_TOLERANCE_SECONDS = 30 -- 剩余时间单次回退超过该秒数即视为接口异常跳变，仅用于告警，不参与关服判定

local GetGlobalActor = GamePartAccessor.GetRankingListGlobalActor -- 保留原调用名，统一走公共实现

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
---@param self UGCGameState_C GameState 实例。
---@param remainingSecondsOverride number|nil DS 关闭通知携带的剩余秒数，可覆盖接口读取值。
---@return nil 无返回值。
function UGCGameState:BroadcastServerRemainingTime(remainingSecondsOverride)
    local hasAuthority = self:HasAuthority() -- 当前 GameState 是否具有服务端权限。
    -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", Override=" .. tostring(remainingSecondsOverride))
    if not hasAuthority then
        -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】错误: 客户端不得直接读取 DS 剩余时间")
        -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】出口: 异常端结束")
        return nil
    end

    local readOk = true -- 当前剩余时间读取是否成功。
    local remainingRaw = remainingSecondsOverride -- 优先使用 DS 关闭通知携带的剩余时间。
    if remainingRaw == nil then
        readOk, remainingRaw = pcall(function() -- 保护服务端 DS 剩余时间接口调用。
            return UGCGameSystem.GetDSRemainingTime()
        end)
    else
        -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】分支: 使用 DS 关闭通知携带的剩余时间")
    end
    -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】数据: readOk=" .. tostring(readOk) .. ", RemainingRaw=" .. tostring(remainingRaw))
    if not readOk then
        -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】错误: 获取 DS 剩余时间失败, Error=" .. tostring(remainingRaw))
        -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】出口: 本次不发送同步")
        return nil
    end

    local remainingSeconds = tonumber(remainingRaw) -- 转换为可发送的剩余秒数。
    if not remainingSeconds then
        -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】错误: DS 剩余时间不是有效数字")
        -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】出口: 本次不发送同步")
        return nil
    end
    remainingSeconds = math.max(math.floor(remainingSeconds), 0) -- 防止服务端发送负数。

    local connectedControllers = ControllerExitGame.GetConnectedControllersSnapshot() -- 获取在线控制器快照。
    -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】关键数据: RemainingSeconds=" .. tostring(remainingSeconds) .. ", ControllerCount=" .. tostring(#connectedControllers))
    if remainingSeconds <= 0 then
        self._dsZeroRemainingStreak = (tonumber(self._dsZeroRemainingStreak) or 0) + 1 -- 连续读到非正数剩余时间的次数
    else
        self._dsZeroRemainingStreak = 0
        local lastPositiveRemaining = tonumber(self._dsLastPositiveRemaining) or 0 -- 上一次读到的正数剩余时间
        if lastPositiveRemaining > 0 and remainingSeconds < lastPositiveRemaining - DS_REMAINING_JUMP_TOLERANCE_SECONDS then
            ugcprint("【UGCGameState+BroadcastServerRemainingTime】警告: DS剩余时间出现异常回退, Last=" .. tostring(lastPositiveRemaining) .. ", Current=" .. tostring(remainingSeconds) .. ", ToleranceSeconds=" .. tostring(DS_REMAINING_JUMP_TOLERANCE_SECONDS))
        end
        self._dsLastPositiveRemaining = remainingSeconds -- 记录最近一次正数剩余时间，供跳变告警比对
        if self._dsRemainingTimeEverPositive ~= true then
            self._dsRemainingTimeEverPositive = true -- 已确认剩余时间接口可用
            ugcprint("【UGCGameState+BroadcastServerRemainingTime】分支: 首次读到有效DS剩余时间，确认剩余时间接口可用, RemainingSeconds=" .. tostring(remainingSeconds))
        end
    end
    local zeroRemainingStreak = tonumber(self._dsZeroRemainingStreak) or 0 -- 当前连续非正数剩余时间次数
    local inCloseWindow = remainingSeconds > 0 and remainingSeconds <= DS_CLOSE_TRIGGER_SECONDS -- 是否已进入60秒关服收尾窗口
    if inCloseWindow then
        self._dsCloseWindowSeen = true -- 已亲眼看到剩余时间平滑进入关服窗口，零值兜底才允许成立
    end
    local zeroCloseConfirmed = remainingSeconds <= 0 and self._dsRemainingTimeEverPositive == true and self._dsCloseWindowSeen == true and zeroRemainingStreak >= DS_ZERO_STREAK_BEFORE_CLOSE -- 轮询零值关服是否已确认；必须先见过关服窗口，避免接口抖动返回0时提前清服
    local eventCloseConfirmed = self._dsCloseNotifiedByEvent == true and remainingSeconds <= DS_CLOSE_TRIGGER_SECONDS -- 官方事件是否已确认进入关服窗口
    local dsCloseConfirmed = inCloseWindow or zeroCloseConfirmed or eventCloseConfirmed -- 关服条件是否已被确认
    if dsCloseConfirmed and not self._dsCloseHandled and not self._dsCloseHandling then
        ugcprint("【UGCGameState+BroadcastServerRemainingTime】分支: 关服条件成立，进入DS关闭处理, RemainingSeconds=" .. tostring(remainingSeconds) .. ", TriggerSeconds=" .. tostring(DS_CLOSE_TRIGGER_SECONDS) .. ", ZeroStreak=" .. tostring(zeroRemainingStreak) .. ", NotifiedByEvent=" .. tostring(self._dsCloseNotifiedByEvent) .. ", EverPositive=" .. tostring(self._dsRemainingTimeEverPositive))
        self:HandleDSCloseNotify(remainingSeconds)
        return nil
    elseif remainingSeconds <= DS_CLOSE_TRIGGER_SECONDS then
        ugcprint("【UGCGameState+BroadcastServerRemainingTime】分支: 读到关服窗口但条件未确认，本轮只同步不清服, RemainingSeconds=" .. tostring(remainingSeconds) .. ", ZeroStreak=" .. tostring(zeroRemainingStreak) .. ", NotifiedByEvent=" .. tostring(self._dsCloseNotifiedByEvent) .. ", EverPositive=" .. tostring(self._dsRemainingTimeEverPositive))
    end
    for controllerIndex, controller in ipairs(connectedControllers) do
        local controllerValid = controller and UGCObjectUtility.IsObjectValid(controller) or false -- 当前控制器是否有效。
        -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】分支: controllerIndex=" .. tostring(controllerIndex) .. ", ControllerValid=" .. tostring(controllerValid))
        if controllerValid then
            local sendOk, sendError = pcall(function() -- 保护服务端到客户端 RPC 发送。
                UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientUpdateServerRemainingTime", remainingSeconds)
            end)
            if sendOk then
                -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】分支: 已发送客户端剩余时间同步, controllerIndex=" .. tostring(controllerIndex))
            else
                -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】错误: 客户端剩余时间同步发送失败, controllerIndex=" .. tostring(controllerIndex) .. ", Error=" .. tostring(sendError))
            end
        else
            -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】分支: 控制器无效，跳过同步, controllerIndex=" .. tostring(controllerIndex))
        end
    end
    -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】出口: 本次服务端剩余时间同步完成")
    return nil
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

--- 处理 DS 关闭前通知：服务端先保存全部在线玩家，再结束游戏；客户端在 OnGameEnd 中断开长连接。
--- @param remainingTimeData table|number|nil DS 关闭通知数据，官方事件通常传入包含 DSRemainingTime 的表
--- @param fromEvent boolean|nil 是否来自官方 DSCloseNotify 事件；事件属于权威信号，可立即成立关服条件
--- @return boolean 是否完成全部保存并调用 GameOver
function UGCGameState:HandleDSCloseNotify(remainingTimeData, fromEvent)
    ugcprint("【UGCGameState+HandleDSCloseNotify】入口: self=" .. tostring(self) .. ", remainingTimeData=" .. tostring(remainingTimeData) .. ", FromEvent=" .. tostring(fromEvent) .. ", HasAuthority=" .. tostring(self:HasAuthority()))
    local hasAuthority = self:HasAuthority() -- 当前 GameState 是否具有服务端权限
    if fromEvent == true then
        self._dsCloseNotifiedByEvent = true -- 已收到官方 DS 关闭预告；仅用于提前收尾，不代表 DS 已关闭
        ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 收到官方DS关闭预告，等待进入60秒收尾窗口, self=" .. tostring(self))
    end
    local remainingSeconds = nil -- DS 距离关闭的剩余秒数
    --[[ output log disabled ]]
    if hasAuthority then
        --[[ output log disabled ]]
        if type(remainingTimeData) == "table" then
            remainingSeconds = remainingTimeData.DSRemainingTime
            --[[ output log disabled ]]
        elseif type(remainingTimeData) == "number" then
            remainingSeconds = remainingTimeData
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
        if remainingSeconds == nil then
            local readRemainingOk, remainingOrError = pcall(function() -- 读取 DS 当前剩余时间的保护结果和值或错误
                return UGCGameSystem.GetDSRemainingTime()
            end)
            if readRemainingOk then
                remainingSeconds = remainingOrError
                --[[ output log disabled ]]
            else
                ugcprint("【UGCGameState+HandleDSCloseNotify】错误: " .. tostring(remainingOrError))
            end
        else
            --[[ output log disabled ]]
        end
        local normalizedRemainingSeconds = tonumber(remainingSeconds) -- 转换为可比较的剩余秒数
        if normalizedRemainingSeconds ~= nil and normalizedRemainingSeconds > DS_CLOSE_TRIGGER_SECONDS then
            self:BroadcastServerRemainingTime(normalizedRemainingSeconds)
        elseif normalizedRemainingSeconds ~= nil then
            --[[ output log disabled ]]
        else
            ugcprint("【UGCGameState+HandleDSCloseNotify】错误: 无法得到可同步的 DS 剩余时间")
        end
        if fromEvent == true and normalizedRemainingSeconds ~= nil and normalizedRemainingSeconds > DS_CLOSE_TRIGGER_SECONDS then
            -- 官方预告事件只负责提前通知；真正结束对局必须等待剩余时间进入60秒收尾窗口。
            ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 当前仅为DS关闭预告，未进入60秒收尾窗口，不执行GameOver, RemainingSeconds=" .. tostring(normalizedRemainingSeconds))
            return false
        elseif self._dsCloseHandled then
            --[[ output log disabled ]]
            --[[ output log disabled ]]
            return true
        elseif self._dsCloseHandling then
            --[[ output log disabled ]]
            --[[ output log disabled ]]
            return false
        else
            self._dsCloseHandling = true -- DS 关闭最终存档流程并发保护标记
            --[[ output log disabled ]]
        end

        local connectedControllers = ControllerExitGame.GetConnectedControllersSnapshot() -- 本次 DS 关闭处理使用的在线控制器快照
        local allSaved = true -- 所有有效在线玩家是否都完成最终存档
        local failureMessages = {} -- 玩家最终存档失败信息列表
        local closeReason = "DSCloseNotify_RemainingTime=" .. tostring(remainingSeconds) -- 最终存档与客户端断开使用的原因
        local releasedCleanSlots = CleanPetSlotManager.ReleaseAll("DSCloseNotify") -- DS 关闭时清空全部清洗位占用，避免残留脏数据
        ugcprint("【UGCGameState+HandleDSCloseNotify】数据: 清洗位回收数量=" .. tostring(releasedCleanSlots))
        ugcprint("【UGCGameState+HandleDSCloseNotify】关键数据: RemainingSeconds=" .. tostring(remainingSeconds) .. ", ControllerCount=" .. tostring(#connectedControllers) .. ", CloseReason=" .. tostring(closeReason))
        for controllerIndex, controller in ipairs(connectedControllers) do
            local controllerValid = controller and UGCObjectUtility.IsObjectValid(controller) or false -- 当前控制器是否仍有效
            --[[ output log disabled ]]
            if controllerValid then
                local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(controller) -- 当前控制器关联的玩家 Pawn
                local saveOk, saveMessage = ControllerExitGame.SaveAllPlayerArchive(controller, playerPawn, closeReason) -- 当前玩家最终存档结果与说明
                ugcprint("【UGCGameState+HandleDSCloseNotify】关键数据: controllerIndex=" .. tostring(controllerIndex) .. ", Controller=" .. tostring(controller) .. ", PlayerPawn=" .. tostring(playerPawn) .. ", SaveOk=" .. tostring(saveOk) .. ", SaveMessage=" .. tostring(saveMessage))
                if saveOk then
                    --[[ output log disabled ]]
                else
                    allSaved = false
                    table.insert(failureMessages, "Index=" .. tostring(controllerIndex) .. ", Reason=" .. tostring(saveMessage))
                    ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 当前玩家最终存档失败")
                end
            else
                --[[ output log disabled ]]
            end
        end

        if allSaved then
            ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 全部玩家存档完成，先通知客户端断连并返回大厅，再调用GameOver")
            -- BUG1 修复：先通知在线客户端主动断开长连接检测，再结束游戏。
            -- 官方 Wiki 272 第 4 步明确：DS 关闭后客户端需调用 DisconnectClient，否则会弹出"无法连接到服务器"报错（实机表现为"显示断开链接，退出游戏"）。
            -- 客户端处理函数 CF_FWDRPC.ClientDisconnectForGameEnd 早已实现，但此前从未被任何服务端流程调用，导致该保护形同虚设。
            local clientNotifyOk, clientNotifyError = pcall(function() -- 客户端断连通知发送保护结果及错误信息
                for notifyIndex, notifyController in ipairs(connectedControllers) do
                    local notifyValid = notifyController and UGCObjectUtility.IsObjectValid(notifyController) or false -- 待通知控制器是否有效
                    if notifyValid then
                        UnrealNetwork.CallUnrealRPC(notifyController, notifyController, "FWDRPC_Call", "ClientDisconnectForGameEnd", closeReason)
                        ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 已通知客户端断开长连接, notifyIndex=" .. tostring(notifyIndex) .. ", Controller=" .. tostring(notifyController))
                    else
                        ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 待通知控制器无效，跳过客户端断连通知, notifyIndex=" .. tostring(notifyIndex))
                    end
                end
            end)
            ugcprint("【UGCGameState+HandleDSCloseNotify】数据: ClientDisconnectNotifyOk=" .. tostring(clientNotifyOk) .. ", ClientDisconnectNotifyError=" .. tostring(clientNotifyError) .. ", CloseReason=" .. tostring(closeReason))
            local gameOverOk, gameOverError = pcall(function() -- 服务端触发游戏结束的保护结果及错误信息
                UGCGameSystem.GameOver()
            end)
            if gameOverOk then
                self._dsCloseHandled = true -- DS 关闭最终存档流程已完成标记
                self._dsCloseHandling = false -- DS 关闭最终存档流程并发保护标记
                ugcprint("【UGCGameState+HandleDSCloseNotify】出口: GameOver调用完成, CloseReason=" .. tostring(closeReason))
                ugcprint("【UGCGameState+HandleDSCloseNotify】=== [处理DS关闭前最终存档]完毕：成功 ===")
                return true
            else
                self._dsCloseHandling = false
                ugcprint("【UGCGameState+HandleDSCloseNotify】错误: GameOver调用失败, Error=" .. tostring(gameOverError) .. ", CloseReason=" .. tostring(closeReason))
                ugcprint("【UGCGameState+HandleDSCloseNotify】=== [处理DS关闭前最终存档]完毕：GameOver失败 ===")
                return false
            end
        else
            self._dsCloseHandling = false
            ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 存在保存失败，不调用GameOver，允许后续通知再次尝试")
            for failureIndex, failureMessage in ipairs(failureMessages) do
                ugcprint("【UGCGameState+HandleDSCloseNotify】数据: failureIndex=" .. tostring(failureIndex) .. ", failureMessage=" .. tostring(failureMessage))
            end
            ugcprint("【UGCGameState+HandleDSCloseNotify】=== [处理DS关闭前最终存档]完毕：保存失败 ===")
            return false
        end
    else
        ugcprint("【UGCGameState+HandleDSCloseNotify】错误: 客户端不得执行DS关闭处理, self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
        ugcprint("【UGCGameState+HandleDSCloseNotify】出口: 异常端结束")
        return false
    end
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
        self._dsCloseHandled = false -- DS 关闭通知是否已成功完成
        self._dsCloseHandling = false -- DS 关闭通知是否正在处理中
        self._dsRemainingTimeEverPositive = false -- 是否曾读到过正数 DS 剩余时间，关服判定门槛
        self._dsZeroRemainingStreak = 0 -- 连续读到非正数 DS 剩余时间的次数，关服判定门槛
        self._dsCloseNotifiedByEvent = false -- 是否已收到官方 DS 关闭通知事件
        self._dsCloseWindowSeen = false -- 是否亲眼看到剩余时间平滑进入过 60 秒关服窗口，零值兜底关服的前置条件
        self._dsLastPositiveRemaining = 0 -- 最近一次读到的正数剩余时间，仅用于跳变告警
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
