---@class TimeUtils
---统一时间工具模块，提供带模拟偏移的服务器时间获取功能
---所有获取当前时间的脚本都应通过此模块获取时间
local TimeUtils = {}

-- 模拟时间偏移量（秒），仅当前会话生效，不影响存档
-- 正值表示向未来偏移，负值表示向过去偏移
-- 通过 GM 命令设置，用于调试时间相关逻辑
TimeUtils.TimeOffset = 0

---获取当前服务器时间（UTC秒数），自动加上模拟偏移量
---生效范围：服务器&客户端
---@return number @当前服务器时间戳（秒），含偏移
function TimeUtils.GetCurrentTimeSec()
    local nowSec = UGCGameSystem.GetServerTimeSec()
    -- 服务端 GetServerTimeSec 返回 0 时，作为 fallback 尝试 os.time()
    if nowSec and nowSec > 0 then
        return nowSec + TimeUtils.TimeOffset
    end

    -- 兜底：直接用 os.time() 作为本地时间戳
    local fallbackTime = os.time()
    if fallbackTime and fallbackTime > 0 then
        return fallbackTime + TimeUtils.TimeOffset
    end

    -- 极端情况返回 0
    ugcprint("【TimeUtils+GetCurrentTimeSec】错误: 无法获取任何有效时间")
    return 0
end

---获取当前UTC天数（从 Unix 纪元开始）
---@return number @当前 UTC 天数
function TimeUtils.GetCurrentDay()
    local nowSec = TimeUtils.GetCurrentTimeSec()
    return math.floor(nowSec / 86400)
end

---累加模拟时间偏移量（加法模式），每次调用加上 delta 秒
---仅当前会话生效，不影响存档数据
---@param delta number 要累加的秒数，正值向未来偏移，负值向过去偏移
function TimeUtils.AddTimeOffset(delta)
    delta = tonumber(delta) or 0
    TimeUtils.TimeOffset = TimeUtils.TimeOffset + delta
    ugcprint(string.format("【TimeUtils+AddTimeOffset】时间偏移累加 %s 秒，当前偏移=%s 秒", tostring(delta), tostring(TimeUtils.TimeOffset)))
end

---设置模拟时间偏移量
---仅当前会话生效，不影响存档数据
---@param offset number 偏移量（秒），正值向未来偏移，负值向过去偏移
function TimeUtils.SetTimeOffset(offset)
    offset = tonumber(offset) or 0
    TimeUtils.TimeOffset = offset
    ugcprint(string.format("【TimeUtils+SetTimeOffset】时间偏移已设置为: %s 秒", tostring(offset)))
end

---重置模拟时间偏移量为0
function TimeUtils.ResetTimeOffset()
    TimeUtils.TimeOffset = 0
    ugcprint("【TimeUtils+ResetTimeOffset】时间偏移已重置为0")
end

---获取当前时间偏移量
---@return number 当前偏移量（秒）
function TimeUtils.GetTimeOffset()
    return TimeUtils.TimeOffset
end

---打印当前时间状态（含偏移前后对比），用于GM调试
function TimeUtils.DebugPrintTimeInfo()
    local rawTime = UGCGameSystem.GetServerTimeSec()
    local offsetTime = rawTime + TimeUtils.TimeOffset
    local offset = TimeUtils.TimeOffset

    ugcprint(string.format("【TimeUtils+DebugPrintTimeInfo】原始服务器时间=%s, 偏移量=%s, 偏移后时间=%s, 偏移后天数=%s",
        tostring(rawTime),
        tostring(offset),
        tostring(offsetTime),
        tostring(math.floor(offsetTime / 86400))
    ))
end

return TimeUtils
