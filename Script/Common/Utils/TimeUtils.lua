---@class TimeUtils
---统一时间工具模块，提供带模拟偏移的服务器时间获取功能
---所有获取当前时间的脚本都应通过此模块获取时间
local TimeUtils = {}

-- 全局共享偏移存储键：偏移量存放在 _G 全局表中
-- 原因：签到官方组件通过 UGCGameSystem.UGCRequire 加载本模块，
-- 而项目内通过 require 加载，二者可能产生不同模块实例；
-- 将偏移存入 _G 后，任意实例读写都能访问同一份偏移，保证客户端 UI 判定一致
local _OFFSET_KEY = "__UGC_TimeUtils_SharedOffset__"
_G[_OFFSET_KEY] = _G[_OFFSET_KEY] or 0

-- 兼容旧引用：模块字段 TimeOffset 与全局共享存储保持同步
TimeUtils.TimeOffset = _G[_OFFSET_KEY]

---获取当前时间偏移量（从全局共享存储读取）
---@return number 当前偏移量（秒）
function TimeUtils.GetTimeOffset()
    TimeUtils.TimeOffset = _G[_OFFSET_KEY]
    return TimeUtils.TimeOffset
end

---获取当前服务器时间（UTC秒数），自动加上模拟偏移量
---生效范围：服务器&客户端
---@return number @当前服务器时间戳（秒），含偏移
function TimeUtils.GetCurrentTimeSec()
    local offset = _G[_OFFSET_KEY] or 0
    TimeUtils.TimeOffset = offset -- 同步镜像字段，兼容外部直接读 TimeUtils.TimeOffset

    local nowSec = UGCGameSystem.GetServerTimeSec()
    -- 服务端 GetServerTimeSec 返回 0 时，作为 fallback 尝试 os.time()
    if nowSec and nowSec > 0 then
        return nowSec + offset
    end

    -- 兜底：直接用 os.time() 作为本地时间戳
    local fallbackTime = os.time()
    if fallbackTime and fallbackTime > 0 then
        return fallbackTime + offset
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
    _G[_OFFSET_KEY] = (_G[_OFFSET_KEY] or 0) + delta
    TimeUtils.TimeOffset = _G[_OFFSET_KEY]
    --[[ output log disabled ]]
end

---设置模拟时间偏移量
---仅当前会话生效，不影响存档数据
---@param offset number 偏移量（秒），正值向未来偏移，负值向过去偏移
function TimeUtils.SetTimeOffset(offset)
    offset = tonumber(offset) or 0
    _G[_OFFSET_KEY] = offset
    TimeUtils.TimeOffset = offset
    --[[ output log disabled ]]
end

---重置模拟时间偏移量为0
function TimeUtils.ResetTimeOffset()
    _G[_OFFSET_KEY] = 0
    TimeUtils.TimeOffset = 0
    --[[ output log disabled ]]
end

---打印当前时间状态（含偏移前后对比），用于GM调试
function TimeUtils.DebugPrintTimeInfo()
    local rawTime = UGCGameSystem.GetServerTimeSec()
    local offset = TimeUtils.GetTimeOffset()
    local offsetTime = rawTime + offset

    --[[ output log disabled ]]





end

return TimeUtils
