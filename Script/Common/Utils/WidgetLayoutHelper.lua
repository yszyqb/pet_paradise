---@class WidgetLayoutHelper
--- 主界面 WidgetLayout 统一切换器（仅客户端生效）。
---
--- 背景（官方《和平主界面控件布局》文档「注意事项」）：
---   1. 同一个 WidgetLayout 蓝图只可加载一次，不应对其重复加载；
---   2. 不推荐同时加载多个 WidgetLayout 蓝图；
---   3. 两张 WidgetLayout 切换时，应遵循「先卸载 -> 再加载」的执行顺序。
---
--- 改造前的写法（各 UI 自行 UGCWidgetManagerSystem.SetWidgetLayout(目标)）有三个问题：
---   - 新手引导每显示一步都重复加载 ShanDianZhuUI（违反第 1 条）；
---   - 切换全部「发起即返回」，失败无重试、无兜底；
---   - 教程结束后偶发停留在教程布局（带攻击键的原生 HUD）。
--- 本模块统一承担所有主界面布局切换：相同布局不重复加载、失败自动重试、并暴露强制
--- 恢复接口供调用方延迟收敛最终态。禁止其它脚本再直接调用 SetWidgetLayout。

local WidgetLayoutHelper = {}

local DEFAULT_LAYOUT_PATH = 'Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C' -- 项目默认主界面布局
--- 是否在切换自定义布局前显式卸载当前布局。
--- 官方要求「切换时先卸载 -> 再加载」，但 SetWidgetLayout 发起的是异步加载，
--- 同一帧内先 Default 再目标时完成顺序不可控，反而可能停留在原生 HUD（带攻击键的布局）。
--- 因此这里默认关闭，改由调用方在切换后用延迟兜底（见 NewPlayerTutorial.ScheduleLayoutRestore）收敛最终态。
local UNLOAD_BEFORE_SWITCH = false
local RETRY_TIMES = 1 -- 首次失败后的额外重试次数

local currentLayoutPath = nil -- 最近一次成功应用的布局完整路径；nil 表示本模块尚未接管（状态未知）
local _cachedDefaultLayoutClass = nil -- 默认主界面布局类缓存

--- 打印统一格式日志。
--- @param funcName string 当前函数名
--- @param message string 日志内容
local function Log(funcName, message)
    ugcprint("【WidgetLayoutHelper+" .. tostring(funcName) .. "】" .. tostring(message))
end

--- 把资源短路径解析成引擎需要的完整路径。
--- @param path string 布局资源短路径，或 "Default"（卸载布局）
--- @return string|nil fullPath 完整路径
--- @return string|nil errorMessage 失败原因
local function ResolveLayoutPath(path)
    if path == nil then
        return nil, "布局路径为空"
    end
    local layoutPath = tostring(path)
    if layoutPath == "" then
        return nil, "布局路径为空字符串"
    end
    if layoutPath == "Default" then
        return layoutPath
    end
    -- 兼容调用方直接传入引擎完整路径（部分老代码先 GetUGCResourcesFullPath 再切换）
    if string.sub(layoutPath, 1, 1) == "/" or string.find(layoutPath, "/Game/", 1, true) ~= nil then
        return layoutPath
    end
    local ok, fullPath = pcall(function()
        return UGCGameSystem.GetUGCResourcesFullPath(layoutPath)
    end)
    if not ok then
        return nil, "GetUGCResourcesFullPath 调用失败: " .. tostring(fullPath)
    end
    if not fullPath or fullPath == "" then
        return nil, "GetUGCResourcesFullPath 返回空: " .. layoutPath
    end
    return fullPath
end

--- 检查 GameState 是否就绪（GameState 为 nil 时引擎侧 SetWidgetLayout 会静默跳过）。
--- @return boolean ready 是否可安全提交布局切换
local function IsGameStateReady()
    if not UGCGameSystem then
        return true
    end
    local gs = UGCGameSystem.GameState
    if gs == nil and UGCGameSystem.GetGameState then
        local ok, v = pcall(UGCGameSystem.GetGameState)
        if ok and v ~= nil then
            gs = v
        end
    end
    if gs == nil then
        return false
    end
    if UE and UE.IsValid then
        local ok, valid = pcall(UE.IsValid, gs)
        if ok then
            return valid == true
        end
    end
    return true
end

--- 真正落到引擎的一次布局设置（优先官方 UGCWidgetUtility 接口，失败再退旧接口）。
--- @param layoutPath string 布局完整路径或 "Default"
--- @return boolean applied 是否成功
--- @return string|nil errorMessage 失败原因
local function ApplyLayout(layoutPath)
    if not IsGameStateReady() then
        return false, "UGCGameSystem.GameState尚未就绪"
    end
    local ok, err = false, "UGCWidgetUtility.SetWidgetLayout 不可用"
    if UGCWidgetUtility and UGCWidgetUtility.SetWidgetLayout then
        ok, err = pcall(function()
            UGCWidgetUtility.SetWidgetLayout(layoutPath)
        end)
        if ok then
            return true
        end
    end
    local fallbackOk, fallbackError = false, "UGCWidgetManagerSystem.SetWidgetLayout 不可用"
    if UGCWidgetManagerSystem and UGCWidgetManagerSystem.SetWidgetLayout then
        fallbackOk, fallbackError = pcall(function()
            UGCWidgetManagerSystem.SetWidgetLayout(layoutPath)
        end)
        if fallbackOk then
            return true
        end
    end
    return false, "主接口失败(" .. tostring(err) .. ")，替代接口失败(" .. tostring(fallbackError) .. ")"
end

--- 应用一个主界面布局：幂等 + 先卸载再加载 + 失败重试。
--- @param path string 布局资源短路径，或 "Default"
--- @param reason string 调用来源，仅用于日志
--- @param force boolean 是否忽略「当前已是目标布局」的幂等判断
--- @return boolean applied 是否成功
--- @return string|nil errorMessage 失败原因
local function SetLayoutInternal(path, reason, force)
    local funcName = "SetLayout"
    local fullPath, resolveError = ResolveLayoutPath(path)
    if not fullPath then
        Log(funcName, "错误: " .. tostring(resolveError) .. ", path=" .. tostring(path) .. ", reason=" .. tostring(reason))
        return false, resolveError
    end

    if not force and currentLayoutPath == fullPath then
        -- 同一布局不重复加载（官方：同一个 WidgetLayout 蓝图只可加载一次）
        Log(funcName, "分支: 已是目标布局，跳过重复加载, path=" .. fullPath .. ", reason=" .. tostring(reason))
        return true
    end

    -- 官方要求切换前先卸载，避免同时加载多张 WidgetLayout 蓝图导致切换不干净
    if UNLOAD_BEFORE_SWITCH and fullPath ~= "Default" and (currentLayoutPath ~= nil or force) then
        local unloadOk, unloadError = ApplyLayout("Default")
        if not unloadOk then
            Log(funcName, "错误: 卸载旧布局失败，继续尝试加载新布局, error=" .. tostring(unloadError) .. ", reason=" .. tostring(reason))
        end
    end

    local applied, applyError = ApplyLayout(fullPath)
    local attempt = 0
    while not applied and applyError ~= "UGCGameSystem.GameState尚未就绪" and attempt < RETRY_TIMES do
        attempt = attempt + 1
        Log(funcName, "分支: 加载失败，第 " .. tostring(attempt) .. " 次重试, path=" .. fullPath .. ", error=" .. tostring(applyError))
        local retryOk, retryError = ApplyLayout(fullPath)
        if retryOk then
            applied = true
        else
            applyError = retryError
        end
    end

    if applied then
        currentLayoutPath = fullPath
        Log(funcName, "出口: 已应用, path=" .. fullPath .. ", reason=" .. tostring(reason))
        return true
    end

    Log(funcName, "错误: 应用布局失败, path=" .. fullPath .. ", reason=" .. tostring(reason) .. ", error=" .. tostring(applyError))
    return false, applyError
end

--- 应用一个主界面布局（对外接口）。
--- @param path string 布局资源短路径，或 "Default"
--- @param reason string 调用来源，仅用于日志
--- @return boolean applied 是否成功
--- @return string|nil errorMessage 失败原因
function WidgetLayoutHelper.SetLayout(path, reason)
    return SetLayoutInternal(path, reason, false)
end

--- 恢复项目默认主界面布局。
--- @param reason string 调用来源，仅用于日志
--- @return boolean applied 是否成功
--- @return string|nil errorMessage 失败原因
function WidgetLayoutHelper.RestoreDefault(reason)
    return SetLayoutInternal(DEFAULT_LAYOUT_PATH, reason or "RestoreDefault", false)
end

--- 强制重新加载指定布局（即使记录显示当前已是该布局）。
--- 用于「布局可能被外部意外改掉」的兜底场景。
--- @param path string 布局资源短路径，或 "Default"
--- @param reason string 调用来源，仅用于日志
--- @return boolean applied 是否成功
--- @return string|nil errorMessage 失败原因
function WidgetLayoutHelper.ForceSetLayout(path, reason)
    return SetLayoutInternal(path, reason, true)
end

--- 强制恢复项目默认主界面布局（不信任内部记录）。
--- @param reason string 调用来源，仅用于日志
--- @return boolean applied 是否成功
--- @return string|nil errorMessage 失败原因
function WidgetLayoutHelper.ForceRestoreDefault(reason)
    return SetLayoutInternal(DEFAULT_LAYOUT_PATH, reason or "ForceRestoreDefault", true)
end

--- 检查默认主界面布局实例是否真实存活（优先 _G._UGCWidgetLayout，兜底按类查）。
--- @return boolean alive 是否已挂载有效实例
local function IsDefaultLayoutInstanceAlive()
    local function isValidObj(obj)
        if not obj then
            return false
        end
        if UE and UE.IsValid then
            local ok, valid = pcall(UE.IsValid, obj)
            if ok then
                return valid == true
            end
        end
        return true
    end

    if type(_G) == "table" then
        local root = rawget(_G, "_UGCWidgetLayout")
        if isValidObj(root) then
            return true
        end
    end

    if not (UE and UE.LoadClass and UGCWidgetUtility and UGCWidgetUtility.GetAllWidgetsOfClass) then
        return false
    end

    if _cachedDefaultLayoutClass == nil then
        local fullPath = ResolveLayoutPath(DEFAULT_LAYOUT_PATH)
        if fullPath then
            local okCls, cls = pcall(UE.LoadClass, fullPath)
            _cachedDefaultLayoutClass = (okCls and cls) or false
        else
            _cachedDefaultLayoutClass = false
        end
    end

    if not _cachedDefaultLayoutClass then
        return false
    end

    local okList, list = pcall(UGCWidgetUtility.GetAllWidgetsOfClass, _cachedDefaultLayoutClass, false)
    if not okList or not list then
        return false
    end

    local okHasHelper, hasHelper = pcall(function()
        return type(list.Num) == "function" and type(list.Get) == "function"
    end)
    if okHasHelper and hasHelper then
        local okNum, num = pcall(function() return list:Num() end)
        if okNum and type(num) == "number" and num > 0 then
            for i = 1, num do
                local okGet, item = pcall(function() return list:Get(i) end)
                if okGet and isValidObj(item) then
                    return true
                end
            end
        end
        return false
    end

    if type(list) == "table" then
        for i = 1, #list do
            if isValidObj(list[i]) then
                return true
            end
        end
    end
    return false
end

--- 确保项目默认主界面布局（NewUGCWidgetLayoutBlueprint）实例真实生效。
--- 与 RestoreDefault 不同，本函数先核验真实实例，避免被 MainWidget 覆盖后因本地记录短路。
--- @param reason string 调用来源，仅用于日志
--- @return boolean applied 是否已生效或成功提交
--- @return string|nil errorMessage 失败原因
function WidgetLayoutHelper.EnsureDefaultLayout(reason)
    if IsDefaultLayoutInstanceAlive() then
        local fullPath = ResolveLayoutPath(DEFAULT_LAYOUT_PATH)
        if fullPath then
            currentLayoutPath = fullPath
        end
        Log("EnsureDefaultLayout", "分支: 默认主界面布局实例已生效，跳过重复加载, reason=" .. tostring(reason))
        return true
    end
    return WidgetLayoutHelper.ForceRestoreDefault(reason or "EnsureDefaultLayout")
end

--- 读取本模块记录的当前布局（仅用于日志排查，不代表引擎真实状态）。
--- @return string|nil layoutPath 当前记录的布局完整路径
function WidgetLayoutHelper.GetCurrentLayout()
    return currentLayoutPath
end

--- 清空内部记录并恢复默认布局（切场景/重连后重新对齐用）。
--- @param reason string 调用来源，仅用于日志
--- @return boolean applied 是否成功
--- @return string|nil errorMessage 失败原因
function WidgetLayoutHelper.Reset(reason)
    currentLayoutPath = nil
    return WidgetLayoutHelper.RestoreDefault(reason or "Reset")
end

--- 重置内部缓存（仅离线单元测试使用）。
function WidgetLayoutHelper._ResetForTest()
    currentLayoutPath = nil
    _cachedDefaultLayoutClass = nil
end

return WidgetLayoutHelper
