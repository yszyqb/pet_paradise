local TimeCommands = {}

local TimeUtils = require("Script.Common.Utils.TimeUtils")

--- 同步当前时间偏移到调用玩家的客户端（通过 RPC）
--- @param PC userdata 玩家控制器
local function SyncOffsetToClient(PC)
    if not PC then
        return
    end
    local ok, err = pcall(function()
        UnrealNetwork.CallUnrealRPC(PC, PC, "FWDRPC_Call", "C_SyncTimeOffsetForDebug", TimeUtils.TimeOffset)
    end)
    if not ok then
        ugcprint("【TimeCommands+SyncOffsetToClient】RPC同步失败: " .. tostring(err))
    end
end

---服务端：时间偏移累加 +1小时
---生效范围：服务器端
---@param self table GM对象
---@param param string|nil 未使用
---@param PC userdata 玩家控制器
function TimeCommands.S_AddTimeOffset_1h(self, param, PC)
    --[[ output log disabled ]]
    if not UGCGameSystem.IsServer() then
        --[[ output log disabled ]]
        return
    end
    local success, err = pcall(function()
        TimeUtils.AddTimeOffset(3600)
        TimeUtils.DebugPrintTimeInfo()
        SyncOffsetToClient(PC)
    end)
    if not success then ugcprint("【TimeCommands+S_AddTimeOffset_1h】错误: " .. tostring(err)) end
    --[[ output log disabled ]]
end

---服务端：时间偏移累加 -1小时
---生效范围：服务器端
---@param self table GM对象
---@param param string|nil 未使用
---@param PC userdata 玩家控制器
function TimeCommands.S_AddTimeOffset_1h_Back(self, param, PC)
    --[[ output log disabled ]]
    if not UGCGameSystem.IsServer() then
        --[[ output log disabled ]]
        return
    end
    local success, err = pcall(function()
        TimeUtils.AddTimeOffset(-3600)
        TimeUtils.DebugPrintTimeInfo()
        SyncOffsetToClient(PC)
    end)
    if not success then ugcprint("【TimeCommands+S_AddTimeOffset_1h_Back】错误: " .. tostring(err)) end
    --[[ output log disabled ]]
end

---服务端：时间偏移累加 +1天
---生效范围：服务器端
---@param self table GM对象
---@param param string|nil 未使用
---@param PC userdata 玩家控制器
function TimeCommands.S_AddTimeOffset_1d(self, param, PC)
    --[[ output log disabled ]]
    if not UGCGameSystem.IsServer() then
        --[[ output log disabled ]]
        return
    end
    local success, err = pcall(function()
        TimeUtils.AddTimeOffset(86400)
        TimeUtils.DebugPrintTimeInfo()
        SyncOffsetToClient(PC)
    end)
    if not success then ugcprint("【TimeCommands+S_AddTimeOffset_1d】错误: " .. tostring(err)) end
    --[[ output log disabled ]]
end

---服务端：时间偏移累加 -1天
---生效范围：服务器端
---@param self table GM对象
---@param param string|nil 未使用
---@param PC userdata 玩家控制器
function TimeCommands.S_AddTimeOffset_1d_Back(self, param, PC)
    --[[ output log disabled ]]
    if not UGCGameSystem.IsServer() then
        --[[ output log disabled ]]
        return
    end
    local success, err = pcall(function()
        TimeUtils.AddTimeOffset(-86400)
        TimeUtils.DebugPrintTimeInfo()
        SyncOffsetToClient(PC)
    end)
    if not success then ugcprint("【TimeCommands+S_AddTimeOffset_1d_Back】错误: " .. tostring(err)) end
    --[[ output log disabled ]]
end

---服务端：时间偏移累加 +7天
---生效范围：服务器端
---@param self table GM对象
---@param param string|nil 未使用
---@param PC userdata 玩家控制器
function TimeCommands.S_AddTimeOffset_7d(self, param, PC)
    --[[ output log disabled ]]
    if not UGCGameSystem.IsServer() then
        --[[ output log disabled ]]
        return
    end
    local success, err = pcall(function()
        TimeUtils.AddTimeOffset(604800)
        TimeUtils.DebugPrintTimeInfo()
        SyncOffsetToClient(PC)
    end)
    if not success then ugcprint("【TimeCommands+S_AddTimeOffset_7d】错误: " .. tostring(err)) end
    --[[ output log disabled ]]
end

---服务端：时间偏移累加 -7天
---生效范围：服务器端
---@param self table GM对象
---@param param string|nil 未使用
---@param PC userdata 玩家控制器
function TimeCommands.S_AddTimeOffset_7d_Back(self, param, PC)
    --[[ output log disabled ]]
    if not UGCGameSystem.IsServer() then
        --[[ output log disabled ]]
        return
    end
    local success, err = pcall(function()
        TimeUtils.AddTimeOffset(-604800)
        TimeUtils.DebugPrintTimeInfo()
        SyncOffsetToClient(PC)
    end)
    if not success then ugcprint("【TimeCommands+S_AddTimeOffset_7d_Back】错误: " .. tostring(err)) end
    --[[ output log disabled ]]
end

---服务端：重置时间偏移为0
---生效范围：服务器端
---@param self table GM对象
---@param param string|nil 未使用
---@param PC userdata 玩家控制器
function TimeCommands.S_ResetTimeOffset(self, param, PC)
    --[[ output log disabled ]]
    if not UGCGameSystem.IsServer() then
        --[[ output log disabled ]]
        return
    end
    local success, err = pcall(function()
        TimeUtils.ResetTimeOffset()
        TimeUtils.DebugPrintTimeInfo()
        SyncOffsetToClient(PC)
    end)
    if not success then ugcprint("【TimeCommands+S_ResetTimeOffset】错误: " .. tostring(err)) end
    --[[ output log disabled ]]
end

---服务端：打印当前时间信息
---生效范围：服务器端
---@param self table GM对象
---@param param string|nil 未使用
---@param PC userdata 玩家控制器
function TimeCommands.S_PrintTimeInfo(self, param, PC)
    --[[ output log disabled ]]
    if not UGCGameSystem.IsServer() then
        --[[ output log disabled ]]
        return
    end
    local success, err = pcall(function()
        TimeUtils.DebugPrintTimeInfo()
    end)
    if not success then ugcprint("【TimeCommands+S_PrintTimeInfo】错误: " .. tostring(err)) end
    --[[ output log disabled ]]
end

return TimeCommands
