local LimitedLog = {}

local MAX_PRINT_COUNT = 3 -- 每个对象、每个日志点允许输出的最大次数
local GLOBAL_OWNER_KEY = {} -- 调用方没有对象实例时使用的全局计数宿主

--- 限制同一对象同一日志点最多输出三次。
--- @param owner table|userdata 日志所属对象；为空时使用全局宿主
--- @param logKey string 日志点唯一标识
--- @param ... any 传给 ugcprint 的日志参数
--- @return boolean 本次是否实际输出日志
function LimitedLog.Print(owner, logKey, ...)
    local countOwner = owner or GLOBAL_OWNER_KEY -- 当前日志计数所属对象
    local countTable = countOwner._LimitedLogCounts -- 当前对象的日志计数表
    if not countTable then
        countTable = {}
        countOwner._LimitedLogCounts = countTable
    end

    local currentCount = countTable[logKey] or 0 -- 当前日志点已经输出的次数
    if currentCount < MAX_PRINT_COUNT then
        countTable[logKey] = currentCount + 1
        ugcprint(...)
        return true
    else
        return false
    end
end

--- 状态变化时重置指定日志键的输出次数。
--- @param owner table|userdata 日志所属对象
--- @param logKey string 日志计数标识
--- @param stateValue any 当前业务状态值
--- @return boolean 状态是否发生变化
function LimitedLog.UpdateState(owner, logKey, stateValue)
    local stateOwner = owner or GLOBAL_OWNER_KEY -- 当前状态所属对象
    local stateTable = stateOwner._LimitedLogStates -- 当前对象的日志状态表
    if not stateTable then
        stateTable = {}
        stateOwner._LimitedLogStates = stateTable
    end

    local normalizedState = tostring(stateValue) -- 用于稳定比较的状态字符串
    local previousState = stateTable[logKey] -- 上一次记录的状态字符串
    if previousState ~= normalizedState then
        stateTable[logKey] = normalizedState
        local countTable = stateOwner._LimitedLogCounts -- 当前对象的日志计数表
        if countTable then
            countTable[logKey] = 0
        end
        return true
    else
        return false
    end
end

--- 创建共享同一计数键的限次打印函数。
--- @param owner table|userdata 日志所属对象
--- @param logKey string 日志计数标识
--- @return function 最多实际输出三次的打印函数
function LimitedLog.CreatePrinter(owner, logKey)
    local printOwner = owner -- 局部打印器所属对象
    local printKey = logKey -- 局部打印器共享的日志计数标识
    return function(...)
        return LimitedLog.Print(printOwner, printKey, ...)
    end
end

--- 创建在业务状态变化后重新放行三条日志的打印函数。
--- @param owner table|userdata 日志所属对象
--- @param logKey string 日志计数标识
--- @param stateValue any 当前业务状态值
--- @return function 当前状态最多实际输出三次的打印函数
function LimitedLog.CreateStatePrinter(owner, logKey, stateValue)
    LimitedLog.UpdateState(owner, logKey, stateValue)
    return LimitedLog.CreatePrinter(owner, logKey)
end

return LimitedLog
