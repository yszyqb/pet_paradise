-- PetHatchQueue.lua - 客户端孵化展示串行队列（纯逻辑，不加载/不修改任何 UI 资产）
--
-- 定位：
--   商城买蛋、首次领养、道具兑换、教程奖励与玩家补偿都汇入同一条
--   ClientOpenChongWuChouQu -> ChongWuChouQu(开蛋帧动画) -> ChonWuFuHua(结果预览) 链路。
--   原生实现每次 RPC 都直接 LoadUI 单实例 UI，连续两个开蛋 RPC 会互相覆盖（前一只动画丢失），
--   而服务端宠物早已发放。本模块只负责：
--     1) 按到达顺序排队，一次只播一只；
--     2) HUD/主界面未就绪时按 0.5 秒、最多 60 次延后（耗尽后保留待播项并暂停，不标成已播）；
--     3) 按 EventID 去重，重复通知不会重播；
--     4) 开蛋帧动画转结果预览时只移交阶段，不推进队列；结果 UI 关闭（幂等 Complete）才播下一只；
--     5) 下一只安排在下一 tick 启动，避免在旧 UI 的关闭/Destruct 调用栈里 LoadUI 被旧缓存清理打断。
--
-- 边界：
--   本模块只做展示排队，不发放宠物、不改账本、不改动画外观与 UI 资产；
--   宠物是否已拥有、事件是否已发完全由服务端账本（CompensationClaims）决定。
local PetHatchQueue = {}

local MAX_READY_RETRIES = 60 -- 主界面未就绪时的最大延后次数
local READY_RETRY_INTERVAL = 0.5 -- 就绪延后重试间隔（秒）
local NEXT_EVENT_DELAY = 0.1 -- 上一只完成后启动下一只的延迟（秒），避免在旧 UI 调用栈中 LoadUI
local SEEN_LIMIT = 128 -- 已见事件去重表的清理阈值

--- 可由宿主替换的 UI 装载器；默认使用 CF_FWDRPC.StartHatchUI。
--- 单独暴露是为了让队列逻辑与 UI 模块解耦（例如宿主/临时验证可注入替身）。
PetHatchQueue.UILoader = nil

local states = {} -- Controller -> 队列状态（EndPlay 时 Reset 清理，不跨控制器复用）

local function SafePrint(message)
    local ok = pcall(function()
        ugcprint(message)
    end)
    if not ok then
        -- 宿主未提供 ugcprint 时静默，队列逻辑不因日志失败中断
    end
end

local function NowSeconds()
    local ok, value = pcall(function()
        return UGCGameSystem.GetServerTimeSec()
    end)
    local number = ok and tonumber(value) or nil
    return number or 0
end

local function SetControllerTimer(controller, delay, callback)
    local ok, handle = pcall(function()
        return UGCGameSystem.SetTimer(controller, callback, delay, false)
    end)
    if not ok then
        SafePrint("【PetHatchQueue+SetControllerTimer】错误: 定时器创建失败, Error=" .. tostring(handle))
        return nil
    end
    return handle
end

local function ClearControllerTimer(controller, handle)
    if not handle then
        return
    end
    pcall(function()
        UGCGameSystem.ClearTimer(controller, handle)
    end)
end

local function GetState(controller)
    local state = states[controller]
    if type(state) ~= "table" then
        state = {
            Controller = controller,
            Items = {},
            Active = nil,
            Seen = {},
            SeenOrder = {},
            ReadyRetryTimer = nil,
            ReadyRetries = 0,
            NextTimer = nil,
            LocalCounter = 0,
            CompletedCount = 0,
            LastReason = "",
            PausedLogged = false,
        }
        states[controller] = state
    end
    return state
end

--- 客户端就绪检查：本地控制器一致、非服务端、本地 Pawn 可用、主界面存在。
--- 不用 WidgetLayoutHelper.GetCurrentLayout 当就绪证明（它只是记录），
--- 也不用 UIUtils:IsWidgetValid 做探针（其实现会改 Visibility）。
--- @param controller userdata 目标控制器
--- @return boolean ready 是否可开始播放
local function IsClientReady(controller)
    if not controller then
        return false
    end
    local ready = false
    pcall(function()
        if UGCGameSystem.IsServer() == true then
            return
        end
        local localController = UGCGameSystem.GetLocalPlayerController()
        if not localController or localController ~= controller then
            return
        end
        local pawn = UGCGameSystem.GetPlayerPawnByPlayerController(controller)
        if not pawn then
            return
        end
        local mainUI = UGCWidgetManagerSystem.GetMainUI()
        if not mainUI then
            return
        end
        ready = true
    end)
    return ready
end

local function TryStart(controller)

    local state = GetState(controller)
    if type(state.Active) == "table" then
        return false, "ActiveInProgress"
    end
    if #state.Items == 0 then
        return false, "QueueEmpty"
    end
    if not IsClientReady(controller) then
        PetHatchQueue.ScheduleReadyRetry(controller, "ClientNotReady")
        return false, "ClientNotReady"
    end
    local item = table.remove(state.Items, 1)
    state.Active = item
    state.Seen[item.EventID] = "active"
    local loader = PetHatchQueue.UILoader
    if type(loader) ~= "function" then
        local requireOk, fwdrpc = pcall(require, "Script.Blueprint.CF_FWDRPC")
        if requireOk and type(fwdrpc) == "table" then
            loader = fwdrpc.StartHatchUI
        end
    end
    if type(loader) ~= "function" then
        table.insert(state.Items, 1, item)
        state.Active = nil
        state.Seen[item.EventID] = "queued"
        SafePrint("【PetHatchQueue+TryStart】错误: 找不到开蛋 UI 装载器，保留待播项, EventID=" .. tostring(item.EventID))
        PetHatchQueue.ScheduleReadyRetry(controller, "HatchUILoaderMissing")
        return false, "HatchUILoaderMissing"
    end
    local callOk, started = pcall(loader, controller, item.ModelName, item.PetName, item.IsFirstAdopt, item.EventID)
    if not callOk or started == false then
        table.insert(state.Items, 1, item)
        state.Active = nil
        state.Seen[item.EventID] = "queued"
        SafePrint("【PetHatchQueue+TryStart】错误: 开蛋 UI 启动失败，保留待播项, EventID=" .. tostring(item.EventID) .. ", Error=" .. tostring(started))
        PetHatchQueue.ScheduleReadyRetry(controller, "HatchUIStartFailed")
        return false, "HatchUIStartFailed"
    end
    item.Phase = "Egg"
    item.StartedAt = NowSeconds()
    state.ReadyRetries = 0
    state.PausedLogged = false
    return true, nil
end

--- 有界就绪重试：耗尽后保留待播项并暂停（不标成播放完成、不补发宠物）。
--- @param controller userdata 目标控制器
--- @param reason string 触发原因
function PetHatchQueue.ScheduleReadyRetry(controller, reason)
    local state = GetState(controller)
    if state.ReadyRetryTimer then
        return false, "RetryScheduled"
    end
    state.ReadyRetries = (tonumber(state.ReadyRetries) or 0) + 1
    if state.ReadyRetries > MAX_READY_RETRIES then
        if not state.PausedLogged then
            state.PausedLogged = true
            SafePrint("【PetHatchQueue+ScheduleReadyRetry】错误: 等待客户端就绪次数耗尽，保留待播项并暂停, Count=" .. tostring(state.ReadyRetries) .. ", Queued=" .. tostring(#state.Items) .. ", Reason=" .. tostring(reason))
        end
        return false, "Paused"
    end
    state.ReadyRetryTimer = SetControllerTimer(controller, READY_RETRY_INTERVAL, function()
        state.ReadyRetryTimer = nil
        TryStart(controller)
    end)
    return true, nil
end

--- 入队一个孵化展示事件（收到客户端 RPC 时调用，只入队不直接 LoadUI 之外的排他控制）。
--- @param controller userdata 目标控制器
--- @param modelName string 展示模型名（空串表示只播 FH 开蛋帧动画）
--- @param petName string 宠物展示名
--- @param isFirstAdopt boolean 是否首次领养来源
--- @param eventID string|nil 稳定事件 ID（缺省时本地递增生成）
--- @return boolean ok 是否入队
--- @return string|nil reason 失败原因
function PetHatchQueue.Enqueue(controller, modelName, petName, isFirstAdopt, eventID)
    if not controller then
        return false, "InvalidController"
    end
    local state = GetState(controller)
    local normalizedEventID = tostring(eventID or "")
    if normalizedEventID == "" then
        state.LocalCounter = (tonumber(state.LocalCounter) or 0) + 1
        normalizedEventID = "local|" .. tostring(state.LocalCounter)
    end
    if state.Seen[normalizedEventID] then
        SafePrint("【PetHatchQueue+Enqueue】分支: 事件重复，忽略, EventID=" .. tostring(normalizedEventID) .. ", State=" .. tostring(state.Seen[normalizedEventID]))
        return false, "DuplicateEvent"
    end
    state.Seen[normalizedEventID] = "queued"
    state.SeenOrder[#state.SeenOrder + 1] = normalizedEventID
    while #state.SeenOrder > SEEN_LIMIT do
        local oldest = state.SeenOrder[1]
        if oldest and state.Seen[oldest] == "completed" then
            table.remove(state.SeenOrder, 1)
            state.Seen[oldest] = nil
        else
            break
        end
    end
    state.Items[#state.Items + 1] = {
        EventID = normalizedEventID,
        ModelName = tostring(modelName or ""),
        PetName = tostring(petName or ""),
        IsFirstAdopt = isFirstAdopt == true,
        Phase = "Queued",
        EnqueuedAt = NowSeconds(),
    }
    TryStart(controller)
    return true, nil
end

--- 开蛋帧动画移交结果预览：只改阶段，不推进队列（下一只必须等结果 UI 关闭）。
--- @param controller userdata 目标控制器
--- @param eventID string 事件 ID
--- @return boolean ok 是否命中当前事件
function PetHatchQueue.OnEggTransition(controller, eventID)
    local state = states[controller]
    local active = type(state) == "table" and state.Active or nil
    if type(active) ~= "table" then
        return false
    end
    if tostring(active.EventID) ~= tostring(eventID) then
        return false
    end
    active.Phase = "Preview"
    return true
end

--- 幂等完成当前事件：只在 EventID + 阶段匹配时推进，重复/错序调用一律忽略。
--- @param controller userdata 目标控制器
--- @param eventID string 事件 ID
--- @param phase string|nil 期望阶段（"Egg" 或 "Preview"；nil 表示不校验）
--- @param reason string 完成原因
--- @return boolean ok 是否本次真正推进
function PetHatchQueue.Complete(controller, eventID, phase, reason)
    local state = states[controller]
    if type(state) ~= "table" then
        return false
    end
    local active = state.Active
    if type(active) ~= "table" then
        return false
    end
    if tostring(active.EventID) ~= tostring(eventID) then
        SafePrint("【PetHatchQueue+Complete】分支: 事件不匹配，忽略, Expect=" .. tostring(active.EventID) .. ", Got=" .. tostring(eventID))
        return false
    end
    if phase ~= nil and tostring(active.Phase or "") ~= tostring(phase) then
        SafePrint("【PetHatchQueue+Complete】分支: 阶段不匹配，忽略, Expect=" .. tostring(active.Phase) .. ", Got=" .. tostring(phase) .. ", EventID=" .. tostring(eventID))
        return false
    end
    state.Active = nil
    state.Seen[active.EventID] = "completed"
    state.CompletedCount = (tonumber(state.CompletedCount) or 0) + 1
    state.LastReason = tostring(reason or "")
    state.ReadyRetries = 0
    state.PausedLogged = false
    ClearControllerTimer(controller, state.NextTimer)
    -- 下一只安排到下一 tick：不要在旧 UI 的关闭/Destruct 调用栈里 LoadUI。
    state.NextTimer = SetControllerTimer(controller, NEXT_EVENT_DELAY, function()
        state.NextTimer = nil
        TryStart(controller)
    end)
    return true
end

--- 恢复播放：主界面就绪/登录初始化完成时调用；已有活动事件或空队列时安全返回。
--- @param controller userdata 目标控制器
--- @param reason string 触发原因
--- @return boolean ok 是否已开始播放
function PetHatchQueue.Resume(controller, reason)
    local state = states[controller]
    if type(state) ~= "table" then
        return false, "NoState"
    end
    state.ReadyRetries = 0
    state.PausedLogged = false
    if type(state.Active) == "table" then
        return false, "ActiveInProgress"
    end
    if #state.Items == 0 then
        return false, "QueueEmpty"
    end
    ClearControllerTimer(controller, state.NextTimer)
    state.NextTimer = nil
    local started, startError = TryStart(controller)
    if started then
        SafePrint("【PetHatchQueue+Resume】出口: 已开始播放, Reason=" .. tostring(reason))
    end
    return started, startError
end

--- 控制器结束/切换时清理定时器与队列状态，避免跨控制器复用。
--- @param controller userdata 目标控制器
--- @return boolean ok 是否清理了状态
function PetHatchQueue.Reset(controller)
    local state = states[controller]
    if type(state) ~= "table" then
        return false
    end
    ClearControllerTimer(controller, state.ReadyRetryTimer)
    ClearControllerTimer(controller, state.NextTimer)
    states[controller] = nil
    return true
end

--- 只读快照（诊断/临时验证使用，不做任何副作用）。
--- @param controller userdata 目标控制器
--- @return table snapshot 队列快照
function PetHatchQueue.GetSnapshot(controller)
    local state = states[controller]
    if type(state) ~= "table" then
        return {
            Queued = 0,
            QueuedEvents = {},
            ActiveEventID = nil,
            ActivePhase = nil,
            Completed = 0,
            ReadyRetries = 0,
            LastReason = "",
        }
    end
    local queuedEvents = {}
    for index = 1, #state.Items do
        queuedEvents[index] = state.Items[index].EventID
    end
    return {
        Queued = #state.Items,
        QueuedEvents = queuedEvents,
        ActiveEventID = type(state.Active) == "table" and state.Active.EventID or nil,
        ActivePhase = type(state.Active) == "table" and state.Active.Phase or nil,
        Completed = tonumber(state.CompletedCount) or 0,
        ReadyRetries = tonumber(state.ReadyRetries) or 0,
        LastReason = tostring(state.LastReason or ""),
    }
end

return PetHatchQueue
