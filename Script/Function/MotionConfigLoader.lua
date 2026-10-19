---@module 'MotionConfigLoader'
---@description 动效配置表运行时加载器：读 MotionConfigTable → 组装 {Tokens, Metrics} → 注入 UIMotionKit。
---
--- 官方依据（本地官方文档镜像）：
---   raw/docs/api/class/和平全局接口/基础功能/UGCGameSystem.md#GetTableData        —— 路径支持 ".../TableName"，生效范围：服务器&客户端
---   raw/docs/api/class/和平全局接口/基础功能/UGCGameSystem.md#GetTableCount      —— 读取表格行数，双端可用
---   raw/docs/api/class/和平全局接口/基础功能/UGCGameSystem.md#GetTableDataByRowName —— RowName 支持 string 或 int，双端可用
---   raw/docs/wiki/通用功能/20208_表格管理器.md                        —— GetTableData 返回以 RowName 为键的表，可 pairs 遍历取行名
--- 项目证据：raw/pet_paradise/蓝图与UI/2026-09-17_UI动效方案与Tween落地.md 第十一节（25 行 4 列落表并三层回读）
---
--- 配置表口径（Asset/Data/Table/Customized/Motion/MotionConfigTable，四列全字符串）：
---   列：ValueType / Value / Description / ModificationNotes
---   行名（表驱动：新增令牌或量值只需加行，本文件无需改动）：
---     Motion.Token.<令牌名>.Duration   ValueType=float
---     Motion.Token.<令牌名>.Easing     ValueType=string
---     Motion.Metric.<量值名>           ValueType=float
---
--- 硬约束：
---   1. 本模块只读配置、只在内存里组装字典；不改表、不改 UMG 资产、不写权威数据。
---   2. 读表失败/缺行/类型不符一律**保留 UIMotionKit 内置默认值**并打印原因，绝不静默退出、绝不传 nil。
---   3. 不在模块加载时读表（禁止模块级读配置），只在首次被调用时读一次并缓存。
local MotionConfigLoader = {}

--- 配置表相对路径：官方支持 ".../TableName" 形式，避免依赖 GetUGCResourcesFullPath 的完整资产路径拼接。
MotionConfigLoader.TABLE_PATH = "Data/Table/Customized/Motion/MotionConfigTable"

--- 行名前缀与列名常量：集中在此，避免散落魔法字符串。
MotionConfigLoader.TOKEN_PREFIX = "Motion.Token."
MotionConfigLoader.METRIC_PREFIX = "Motion.Metric."
MotionConfigLoader.COLUMN_VALUE_TYPE = "ValueType"
MotionConfigLoader.COLUMN_VALUE = "Value"

--- 允许的 ValueType 取值：本表实际使用 float 与 string，其余按数值兜底。
MotionConfigLoader.TYPE_FLOAT = "float"
MotionConfigLoader.TYPE_INT = "int"
MotionConfigLoader.TYPE_NUMBER = "number"
MotionConfigLoader.TYPE_STRING = "string"

--- 令牌允许的字段名与其期望的类型（"number" / "string"）。
local TOKEN_FIELDS = {
    Duration = "number",
    Easing   = "string",
}

local cachedConfig = nil   -- 已解析成功的配置字典 { Tokens = {...}, Metrics = {...} }
local cachedReport = nil   -- 最近一次解析报告，供调试与验证读取
local applied = false      -- 是否已把配置注入 UIMotionKit（幂等标记）
local appliedModule = nil  -- 已注入的目标模块引用（避免重复 require）

--- 统一错误日志：入口即带脚本与函数名，便于日志检索。
local function logError(funcName, message)
    ugcprint("【MotionConfigLoader+" .. tostring(funcName) .. "】错误: " .. tostring(message))
end

--- 统一信息日志：出口与关键数据。
local function logInfo(funcName, message)
    ugcprint("【MotionConfigLoader+" .. tostring(funcName) .. "】" .. tostring(message))
end

--- 去除字符串首尾空白（表内 Value 由编辑器写入，可能带空格）。
--- @param Text string 原始文本
--- @return string 去空白后的文本
local function trim(text)
    if type(text) ~= "string" then
        return ""
    end
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

--- 按 ValueType 把表里的字符串值转成 Lua 值。
--- @param FuncName string 调用方函数名，用于日志
--- @param RowName string 当前行名，用于日志
--- @param ValueType string 行内 ValueType 列
--- @param RawValue string 行内 Value 列
--- @return any value 转换后的值
--- @return string|nil errorMessage 转换失败时返回原因，成功返回 nil
local function convertValue(funcName, rowName, valueType, rawValue)
    local text = trim(rawValue)
    if text == "" then
        return nil, "Value 为空"
    end

    if valueType == MotionConfigLoader.TYPE_STRING then
        return text, nil
    end

    if valueType == MotionConfigLoader.TYPE_FLOAT
        or valueType == MotionConfigLoader.TYPE_INT
        or valueType == MotionConfigLoader.TYPE_NUMBER then
        local numberValue = tonumber(text)
        if numberValue == nil then
            return nil, "ValueType=" .. tostring(valueType) .. " 但 Value 不是数字"
        end
        return numberValue, nil
    end

    -- ValueType 为空或未知：先按数字尝试，失败再当字符串，并记录，避免直接丢弃该行。
    local fallbackNumber = tonumber(text)
    if fallbackNumber ~= nil then
        logError(funcName, "未知 ValueType=" .. tostring(valueType) .. "（行 " .. tostring(rowName) .. "），已按数字解析")
        return fallbackNumber, nil
    end
    logError(funcName, "未知 ValueType=" .. tostring(valueType) .. "（行 " .. tostring(rowName) .. "），已按字符串解析")
    return text, nil
end

--- 解析单行：按行名前缀写入 Config.Tokens 或 Config.Metrics。
--- @param FuncName string 调用方函数名
--- @param RowName string 行名（表键）
--- @param Row table 行数据（含 ValueType / Value 列）
--- @param Config table 正在组装的配置字典 { Tokens = {}, Metrics = {} }
--- @param Report table 解析报告，用于累计统计与错误
--- @return boolean ok 该行是否被识别并写入
local function parseRow(funcName, rowName, row, config, report)
    local valueType = row[MotionConfigLoader.COLUMN_VALUE_TYPE]   -- 当前行声明的类型
    local rawValue = row[MotionConfigLoader.COLUMN_VALUE]         -- 当前行声明的值（字符串）

    local value, convertError = convertValue(funcName, rowName, valueType, rawValue)
    if convertError then
        report.Errors[#report.Errors + 1] = rowName .. ": " .. convertError
        return false
    end

    -- 分支一：令牌行 Motion.Token.<令牌名>.<字段>
    local tokenRest = rowName:match("^" .. MotionConfigLoader.TOKEN_PREFIX:gsub("%.", "%%.") .. "(.+)$")
    if tokenRest then
        local tokenName, fieldName = tokenRest:match("^([^.]+)%.([^.]+)$")
        if not tokenName or not fieldName then
            report.Errors[#report.Errors + 1] = rowName .. ": 令牌行名应为 Motion.Token.<令牌名>.<字段>"
            return false
        end
        local expectType = TOKEN_FIELDS[fieldName]
        if not expectType then
            report.Errors[#report.Errors + 1] = rowName .. ": 未知令牌字段 " .. tostring(fieldName)
            return false
        end
        if expectType == "number" and type(value) ~= "number" then
            report.Errors[#report.Errors + 1] = rowName .. ": 字段 " .. fieldName .. " 期望数字，实际 " .. type(value)
            return false
        end
        if expectType == "string" and type(value) ~= "string" then
            report.Errors[#report.Errors + 1] = rowName .. ": 字段 " .. fieldName .. " 期望字符串，实际 " .. type(value)
            return false
        end
        config.Tokens[tokenName] = config.Tokens[tokenName] or {}
        config.Tokens[tokenName][fieldName] = value
        report.TokenRows = report.TokenRows + 1
        return true
    end

    -- 分支二：量值行 Motion.Metric.<量值名>
    local metricName = rowName:match("^" .. MotionConfigLoader.METRIC_PREFIX:gsub("%.", "%%.") .. "(.+)$")
    if metricName then
        if metricName == "" then
            report.Errors[#report.Errors + 1] = rowName .. ": 量值名为空"
            return false
        end
        if type(value) ~= "number" then
            report.Errors[#report.Errors + 1] = rowName .. ": 量值应为数字，实际 " .. type(value)
            return false
        end
        config.Metrics[metricName] = value
        report.MetricRows = report.MetricRows + 1
        return true
    end

    -- 既不是令牌也不是量值：记录为未识别行，不计入错误（表里可能有其它用途行）
    report.UnknownRows[#report.UnknownRows + 1] = rowName
    return false
end

--- 把 GetTableData 的返回表解析成 { Tokens = {...}, Metrics = {...} }。
--- @param FuncName string 调用方函数名
--- @param TableData table 以 RowName 为键的行表
--- @return table config 配置字典
--- @return table report 解析报告
local function parseTableData(funcName, tableData)
    local config = { Tokens = {}, Metrics = {} }
    local report = {
        RowCount = 0,        -- 遍历到的行数
        TokenRows = 0,       -- 成功识别的令牌行数
        MetricRows = 0,      -- 成功识别的量值行数
        UnknownRows = {},    -- 未识别行名（不影响动效，仅提示）
        Errors = {},         -- 解析失败原因（会导致该行回退内置默认值）
    }

    local rowCount = 0
    for rowName, row in pairs(tableData) do
        rowCount = rowCount + 1
        if type(rowName) ~= "string" then
            report.Errors[#report.Errors + 1] = "行键不是字符串: " .. tostring(rowName)
        elseif type(row) ~= "table" then
            report.Errors[#report.Errors + 1] = tostring(rowName) .. ": 行数据不是表"
        else
            -- ParseRow 内部已分别把「解析失败」与「未识别行名」记入 Report，此处不重复累计
            parseRow(funcName, rowName, row, config, report)
        end
    end
    report.RowCount = rowCount
    return config, report
end

--- 已知令牌名与量值名：用于 GetTableData 不可用时的「按行名回退读取」。
--- 与 UIMotionKit 的 DEFAULT_TOKENS / DEFAULT_METRICS 键名一致；新增令牌或量值时同步此处即可。
local KNOWN_TOKEN_NAMES = { "Instant", "Fast", "Bounce", "Base", "Slow", "Loop" }
local KNOWN_METRIC_NAMES = {
    "HoverScale", "PressScale", "ReleaseScale", "CardHoverLift", "ListEnterOffset",
    "PanelEnterScale", "PanelExitScale", "PanelExitDuration", "SweepDuration",
    "SweepDistance", "ListStaggerStep", "LoopMaxActive", "LoopRepeatCount",
}

--- 回退读取（二）：从 GetTableData 返回的 UDataTable 上取行名表，再按行名逐行取。
--- 用途：GetDataTableData 转换失败时，仍可从 DataTable 对象拿到真实行名，
--- 避免依赖「已知行名清单」（表里新增行时清单会滞后）。
--- @param FuncName string 调用方函数名
--- @param TableObj userdata GetTableData 返回的 UDataTable 对象
--- @return table|nil rows 以行名为键的行表
local function readRowsViaRowNames(funcName, tableObject)
    if not tableObject then
        return nil
    end
    local okNames, names = pcall(function() return tableObject:GetRowNames() end)
    if not okNames or type(names) ~= "table" then
        logError(funcName, "UDataTable:GetRowNames 不可用: " .. tostring(names))
        return nil
    end

    local rows = {}
    local found = 0
    for _, rowName in ipairs(names) do
        local rowOk, row = pcall(function()
            return UGCGameSystem.GetTableDataByRowName(MotionConfigLoader.TABLE_PATH, rowName)
        end)
        if rowOk and type(row) == "table" then
            rows[tostring(rowName)] = row
            found = found + 1
        end
    end

    logInfo(funcName, "经 GetRowNames 读取完成，行名 " .. tostring(#names) .. " 个，命中 " .. tostring(found) .. " 行")
    if found == 0 then
        return nil
    end
    return rows
end

--- 回退读取：按已知行名用 GetTableDataByRowName 逐行取，组装成 { [RowName] = Row }。
--- 官方依据：UGCGameSystem.md#GetTableDataByRowName ——「key值 string型或者int型都可以」。
--- 工程依据：PetActorDic / UGCPlayerController / CF_KHDRPC / PetCharmConfig 等 8+ 处均用该接口读表，
---   是本工程**已验证可行**的读表写法（GetTableData 全表读取在本工程返回 userdata，见 Load 处注释）。
--- @param FuncName string 调用方函数名
--- @return table|nil rows 以行名为键的行表；一行为命中时返回 nil
local function readRowsByKnownNames(funcName)
    if not UGCGameSystem or not UGCGameSystem.GetTableDataByRowName then
        logError(funcName, "GetTableDataByRowName 不可用，无法按行名回退读取")
        return nil
    end

    local rowNames = {}
    for _, tokenName in ipairs(KNOWN_TOKEN_NAMES) do
        for fieldName in pairs(TOKEN_FIELDS) do
            rowNames[#rowNames + 1] = MotionConfigLoader.TOKEN_PREFIX .. tokenName .. "." .. fieldName
        end
    end
    for _, metricName in ipairs(KNOWN_METRIC_NAMES) do
        rowNames[#rowNames + 1] = MotionConfigLoader.METRIC_PREFIX .. metricName
    end

    local rows = {}
    local found = 0
    for _, rowName in ipairs(rowNames) do
        local rowOk, row = pcall(function()
            return UGCGameSystem.GetTableDataByRowName(MotionConfigLoader.TABLE_PATH, rowName)
        end)
        if rowOk and type(row) == "table" then
            rows[rowName] = row
            found = found + 1
        end
    end

    logInfo(funcName, "按行名回退读取完成，命中 " .. tostring(found) .. "/" .. tostring(#rowNames) .. " 行")
    if found == 0 then
        return nil
    end
    return rows
end

--- 统计配置字典里的令牌数与量值数（供日志与验证）。
--- @param Config table 配置字典
--- @return number tokenCount 令牌条目数（令牌名 × 字段数）
--- @return number metricCount 量值数
local function countConfig(config)
    local tokenCount = 0
    for _, fields in pairs(config.Tokens or {}) do
        for _ in pairs(fields) do
            tokenCount = tokenCount + 1
        end
    end
    local metricCount = 0
    for _ in pairs(config.Metrics or {}) do
        metricCount = metricCount + 1
    end
    return tokenCount, metricCount
end

--- 读取并解析动效配置表（带缓存）。缺表、缺行、类型不符都不会抛错，只记录原因并让调用方回退默认值。
--- @param options table|nil { ForceReload = boolean }
--- @return table|nil config 配置字典；表不存在时为 nil（调用方应保留内置默认值）
--- @return table report 解析报告
function MotionConfigLoader.Load(options)
    options = options or {}
    if cachedConfig and not options.ForceReload then
        logInfo("Load", "命中缓存，直接返回上次解析结果")
        return cachedConfig, cachedReport
    end

    logInfo("Load", "开始读取动效配置表, path=" .. tostring(MotionConfigLoader.TABLE_PATH))

    if not UGCGameSystem or not UGCGameSystem.GetTableData then
        logError("Load", "UGCGameSystem.GetTableData 不可用，保留 UIMotionKit 内置默认值")
        cachedReport = { RowCount = 0, TokenRows = 0, MetricRows = 0, UnknownRows = {}, Errors = { "GetTableData 不可用" } }
        return nil, cachedReport
    end

    local ok, tableDataOrError = pcall(function()
        return UGCGameSystem.GetTableData(MotionConfigLoader.TABLE_PATH)
    end)
    if not ok then
        logError("Load", "读表异常: " .. tostring(tableDataOrError) .. "，保留内置默认值")
        cachedReport = { RowCount = 0, TokenRows = 0, MetricRows = 0, UnknownRows = {}, Errors = { "读表异常: " .. tostring(tableDataOrError) } }
        return nil, cachedReport
    end

    local tableData = tableDataOrError

    -- 实测（2026-09-17 PIE client LuaLog）：UGCGameSystem.GetTableData 在本工程返回的是
    -- userdata（UDataTable 对象），不是以 RowName 为键的内容表，原 pairs 遍历必然走进「非表」分支。
    -- 修复顺序：
    --   1) 官方 GetDataTableData 才是「UDataTable → 表格内容」的转换接口，先尝试它；
    --   2) 仍失败则按已知行名用 GetTableDataByRowName 逐行回退读取（工程内已验证写法）。
    if type(tableData) == "userdata" and UGCGameSystem.GetDataTableData then
        local convertOk, convertedTableData = pcall(function()
            return UGCGameSystem.GetDataTableData(tableData)
        end)
        if convertOk and type(convertedTableData) == "table" then
            logInfo("Load", "GetTableData 返回 UDataTable，经 GetDataTableData 转换成功")
            tableData = convertedTableData
        else
            logError("Load", "GetDataTableData 转换失败: " .. tostring(convertedTableData) .. "，改为按行名回退读取")
        end
    end

    -- 第三层：GetDataTableData 也拿不到时，从 UDataTable 对象上取行名再逐行读。
    if type(tableData) ~= "table" and type(tableDataOrError) == "userdata" then
        tableData = readRowsViaRowNames("Load", tableDataOrError)
    end

    if type(tableData) ~= "table" then
        tableData = readRowsByKnownNames("Load")
    end

    if type(tableData) ~= "table" then
        logError("Load", "读表返回非表（" .. type(tableDataOrError) .. "）且按行名回退仍失败，保留内置默认值, path=" .. tostring(MotionConfigLoader.TABLE_PATH))
        cachedReport = { RowCount = 0, TokenRows = 0, MetricRows = 0, UnknownRows = {}, Errors = { "读表返回非表且按行名回退失败" } }
        return nil, cachedReport
    end

    local config, report = parseTableData("Load", tableData)
    local tokenCount, metricCount = countConfig(config)
    report.TokenCount = tokenCount
    report.MetricCount = metricCount

    -- 官方 GetTableCount 口径复核：与 pairs 遍历行数交叉校验，不一致时只提示（以实际遍历结果为准）
    if UGCGameSystem.GetTableCount then
        local countOk, tableCount = pcall(function()
            return UGCGameSystem.GetTableCount(MotionConfigLoader.TABLE_PATH)
        end)
        if countOk and tonumber(tableCount) and tonumber(tableCount) ~= report.RowCount then
            logError("Load", "行数不一致: GetTableCount=" .. tostring(tableCount) .. ", 实际遍历=" .. tostring(report.RowCount))
        end
    else
        logInfo("Load", "环境无 GetTableCount，跳行数交叉校验")
    end

    logInfo("Load", string.format("读表完成: 行数=%d, 令牌字段=%d, 量值=%d, 未识别行=%d, 解析失败=%d",
        report.RowCount, tokenCount, metricCount, #report.UnknownRows, #report.Errors))

    for _, errorMessage in ipairs(report.Errors) do
        logError("Load", "解析项失败(该行保留内置默认值): " .. tostring(errorMessage))
    end
    for _, rowName in ipairs(report.UnknownRows) do
        logInfo("Load", "未识别行名(已跳过，不影响动效): " .. tostring(rowName))
    end

    -- 全部行都解析失败时视为表结构不符，回退默认值而不是注入空配置
    if tokenCount == 0 and metricCount == 0 then
        logError("Load", "未解析出任何令牌或量值，判定表结构不符，保留内置默认值")
        cachedReport = report
        return nil, report
    end

    cachedConfig = config
    cachedReport = report
    logInfo("Load", "=== [读取动效配置表]完毕：成功 ===")
    return config, report
end

--- 把配置注入指定模块的 ApplyConfig。注入失败只记录，不影响动效继续使用内置默认值。
--- @param FuncName string 调用方函数名
--- @param Module table 目标模块（须实现 ApplyConfig）
--- @return boolean applied 是否注入成功
local function applyTo(funcName, module)
    if type(module) ~= "table" or type(module.ApplyConfig) ~= "function" then
        logError(funcName, "目标模块缺少 ApplyConfig，无法注入配置")
        return false
    end
    local config = MotionConfigLoader.Load()
    if not config then
        logError(funcName, "未取到有效配置，保持 UIMotionKit 内置默认值")
        return false
    end
    local ok, result = pcall(function()
        return module.ApplyConfig(config)
    end)
    if not ok then
        logError(funcName, "ApplyConfig 异常: " .. tostring(result))
        return false
    end
    logInfo(funcName, "配置注入结果 = " .. tostring(result))
    return result == true
end

--- 幂等地把配置表注入 UIMotionKit。首次调用时懒加载 UIMotionKit 模块，避免模块级循环依赖。
--- UIMotionKit 只会在客户端的公开动效入口调用本函数，故此处不做端侧分支（服务端动效已被 UIMotionKit 拦下）。
--- @param options table|nil { ForceReload = boolean }
--- @return boolean applied 本次或此前是否已成功注入
function MotionConfigLoader.EnsureApplied(options)
    options = options or {}
    if applied and not options.ForceReload then
        return true
    end

    logInfo("EnsureApplied", "入口: 开始接入动效配置表, 已注入=" .. tostring(applied))

    if not appliedModule then
        local ok, moduleOrError = pcall(require, "Script.Common.UI.UIMotionKit")
        if not ok or type(moduleOrError) ~= "table" then
            logError("EnsureApplied", "加载 UIMotionKit 失败: " .. tostring(moduleOrError))
            return false
        end
        appliedModule = moduleOrError
    end

    local appliedOk = applyTo("EnsureApplied", appliedModule)
    if appliedOk then
        applied = true
        logInfo("EnsureApplied", "=== [接入动效配置表]完毕: 成功 ===")
    else
        logError("EnsureApplied", "=== [接入动效配置表]完毕: 失败，动效保持内置默认值 ===")
    end
    return appliedOk
end

--- 读取最近一次解析报告（供调试与验证脚本读取，不参与正常流程）。
--- @return table|nil report 解析报告；尚未读取过表时为 nil
function MotionConfigLoader.GetReport()
    return cachedReport
end

--- 清空缓存，用于换表或调试时强制重读。
--- @return nil 无返回值
function MotionConfigLoader.ResetCache()
    cachedConfig = nil
    applied = false
    logInfo("ResetCache", "配置缓存与注入标记已清空")
end

return MotionConfigLoader
