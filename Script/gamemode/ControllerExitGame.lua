local ControllerExitGame = {
    Controller = {}, -- 模式事件传入的玩家控制器引用
}

local PlayerExitGame = require("Script.gamemode.PlayerExitGame") -- 玩家 Pawn 属性快照与合并模块
local RideOccupancyManager = require("Script.Common.Ride.RideOccupancyManager") -- 游乐设施乘员登记与离线清理
local TimeUtils = require("Script.Common.Utils.TimeUtils") -- 服务器时间工具，用于在 Pawn 已失效时仍记录退出时间
local ExpLevelUp = require("Script.gamemode.ExpLevelUp") -- 宠物等级/经验唯一权威来源
local NewPlayerTutorialRewardState = require("Script.Function.NewPlayerTutorialRewardState") -- 新手教程奖励持久状态（退出存档同次合并）
local PetPersist = require("Script.Common.Utils.PetPersist")
local Phase2ArchiveHelper = require("Script.Common.Utils.Phase2ArchiveHelper") -- （2）期存档扩展与混合存储助手
local ArchiveSaveStates = {} -- UID 级存档状态表，值为 Updating、Saving 或 Saved
local ConnectedControllers = {} -- 服务端当前有效玩家控制器列表，供持久 GameState 在 DS 关闭前统一保存
local PendingExitArchives = {} -- [uidKey] = 冻结退出批次 { UID, BatchId, Token, Data, Reason, CreatedAt, State }
local FinalExitTargets = {} -- [uidKey] = 本 DS 应保存会话的最终目标 { UID, Token, BatchId, Record, Confirmed, ReadbackVisible, Unverifiable, ... }
local ExternalTransactionBlocks = {} -- [uidKey] = 封口后到达的外部已付款交易待核对记录，存在即阻断主动 GameOver
local ArchiveTraceSession = nil -- 本 DS 进程匿名会话标识，仅用于日志关联，不含 UID
local ArchiveTraceBatchSeq = 0 -- 进程内递增写档批次号，仅用于日志关联
local ArchiveBatchFallbackSeq = 0 -- 批次标识回退序号：GUID 不可用时与服务器时间组合，保证进程内不重复
local MAX_BATCH_SAVE_ATTEMPTS = 5 -- 每批含首次提交在内的最大保存调用次数
local MIN_BATCH_SAVE_INTERVAL_SECONDS = 1 -- 同批两次保存调用之间的最小 DS 游戏时钟间隔

--- 判断数值是否为可参与运算的有限 number（拒绝 nil、非 number、NaN、inf）。
--- @param value any 待判断的值
--- @return boolean 是否为有限 number
local function IsFiniteNumber(value)
    return type(value) == "number" and value == value and value - value == 0
end

--- 读取 DS 游戏时钟秒数；预算与间隔必须使用该时钟，不得使用带 GM 偏移的业务时间。
--- @return number|nil DS 游戏时钟秒数，不可用时返回 nil（无可靠时间不得授权重提）
local function GetDSGameTimeSec()
    local callOk, value = pcall(function()
        local gameState = UGCGameSystem.GetGameState()
        if gameState then
            return UGCGameSystem.GetTimeSeconds(gameState)
        end
        return UGCGameSystem.GetTimeSeconds()
    end)
    if callOk and IsFiniteNumber(value) then
        return value
    end
    return nil
end

--- 深拷贝纯 Lua 存档值；userdata 保持原引用，table 逐层复制，避免调用方或接口缓存改到冻结快照。
--- @param value any 待复制的值
--- @param visited table|nil 循环引用访问表
--- @return any 复制后的值
local function DeepCopyArchiveValue(value, visited)
    if type(value) ~= "table" then
        return value
    end
    local seen = visited or {}
    if seen[value] then
        return seen[value]
    end
    local copy = {}
    seen[value] = copy
    for key, child in pairs(value) do
        copy[DeepCopyArchiveValue(key, seen)] = DeepCopyArchiveValue(child, seen)
    end
    return copy
end

--- 纯表严格子集深比：expected 的每个键都必须存在于 actual 且类型与值完全一致；
--- actual 允许包含平台追加的无关键，但 expected 为空表时 actual 也必须是表（nil 一律失败）。
--- 不做 tonumber/tostring 宽化，避免数字被读回成字符串仍误判为已确认。
--- @param actual any 读回值
--- @param expected any 冻结值
--- @return boolean 是否一致
local function ArchiveValueEquals(actual, expected)
    local expectedType = type(expected)
    if expectedType ~= type(actual) then
        return false
    end
    if expectedType ~= "table" then
        if expectedType == "number" then
            if actual ~= actual or expected ~= expected then
                return false
            end
            return math.abs(actual - expected) <= 1e-4
        end
        return actual == expected
    end
    for key, expectedChild in pairs(expected) do
        if not ArchiveValueEquals(actual[key], expectedChild) then
            return false
        end
    end
    return true
end

--- 生成存档批次标识。优先使用官方 GUID；GUID 在 Lua 侧不可用时回退到「服务器时间+自增序号」。
--- 该标识必须永远非 nil，否则冻结交接与金币发放会全部被 BatchUnavailable 拒绝。
--- @return string 批次标识文本
local function GenerateArchiveBatchId()
    -- 批次 GUID 用于标记一次完整存档提交，读回时按它确认写入是否落地。
    -- 官方 UKismetGuidLibrary 在 Lua 侧未导出返回类型，实测 NewGuid/Conv_GuidToString 均返回 nil，
    -- 导致每次调用都落 BatchUnavailable、整条冻结与金币发放链路被拒。
    -- 这里改为「GUID 可用则优先用 GUID，否则用服务器时间+自增序号」的确定性回退，
    -- 保证同一进程内不重复、跨进程可区分，绝不返回 nil。
    local ok, guid = pcall(function()
        return UKismetGuidLibrary.NewGuid()
    end)
    if ok and guid ~= nil then
        local textOk, guidText = pcall(function()
            return UKismetGuidLibrary.Conv_GuidToString(guid)
        end)
        if textOk and type(guidText) == "string" and guidText ~= "" then
            return guidText
        end
    end
    -- 回退：服务器时间（秒）+ 单调自增序号，保证同秒内多次提交也能区分
    ArchiveBatchFallbackSeq = (ArchiveBatchFallbackSeq or 0) + 1
    local nowSec = 0
    local timeOk, serverSec = pcall(function()
        return UGCGameSystem.GetServerTimeSec()
    end)
    if timeOk and type(serverSec) == "number" and serverSec > 0 then
        nowSec = serverSec
    else
        nowSec = os.time() or 0
    end
    if nowSec <= 0 then
        nowSec = 1 -- 极端情况下也不返回 nil，用常量占位并靠序号区分
    end
    return string.format("T%d-%d", math.floor(nowSec), ArchiveBatchFallbackSeq)
end

--- 把批次写入存档顶层 ArchiveCommit；旧档无该字段时按无 pending 正常放行。
--- @param archiveData table 待提交的完整存档表
--- @param batchId string|nil 批次 GUID
--- @return boolean 是否写入
local function SetArchiveCommitBatch(archiveData, batchId)
    if type(archiveData) ~= "table" or batchId == nil then
        return false
    end
    archiveData.ArchiveCommit = { Version = 1, BatchId = tostring(batchId) }
    return true
end

--- 严格比较冻结 PetData 与读回 PetData：必须为表、原槽数量一致、无缺槽/额外槽，
--- 每个槽位的全部冻结字段（含 Location/WorkCount/Behavior 及未来新增字段）逐键递归一致。
--- @param actualPets any 平台读回的宠物数组
--- @param expectedPets any 冻结的宠物数组
--- @return boolean 是否一致
--- @return string 判定说明
local function IsPetDataVisible(actualPets, expectedPets)
    if type(expectedPets) ~= "table" then
        return ArchiveValueEquals(actualPets, expectedPets) and true or false, "petdata_mismatch"
    end
    if type(actualPets) ~= "table" then
        return false, "petdata_not_table"
    end
    local expectedCount = #expectedPets -- 冻结快照的原始槽数量
    local actualCount = 0 -- 读回档中的数字槽数量，额外/缺失都视为不一致
    for slotKey in pairs(actualPets) do
        if type(slotKey) == "number" and slotKey >= 1 and slotKey == math.floor(slotKey) then
            actualCount = actualCount + 1
        end
    end
    if actualCount ~= expectedCount then
        return false, "pet_count_mismatch"
    end
    for slot = 1, expectedCount do
        local actualPet = actualPets[slot]
        local expectedPet = expectedPets[slot]
        if type(actualPet) ~= "table" or type(expectedPet) ~= "table" then
            return false, "pet_slot_missing:" .. tostring(slot)
        end
        if not ArchiveValueEquals(actualPet, expectedPet) then
            return false, "pet_field_mismatch:" .. tostring(slot)
        end
    end
    return true, "pet_visible"
end

--- 判断平台读回档是否精确对应冻结批次；只比较字段，不打印全档。
--- @param pending table 冻结批次
--- @param archiveData any 平台读回档
--- @return boolean 是否已确认可见
--- @return string 判定说明
local function IsPendingArchiveVisible(pending, archiveData)
    if type(archiveData) ~= "table" then
        return false, "readback_not_table"
    end
    local commit = archiveData.ArchiveCommit
    if type(commit) ~= "table" or tostring(commit.BatchId or "") ~= tostring(pending.BatchId or "") then
        return false, "batch_mismatch"
    end
    local expectedData = pending.Data
    if type(expectedData) ~= "table" then
        return false, "pending_data_invalid"
    end
    local petsVisible, petsDetail = IsPetDataVisible(archiveData.PetData, expectedData.PetData)
    if not petsVisible then
        return false, petsDetail
    end
    for key, expectedValue in pairs(expectedData) do
        if key ~= "PetData" and key ~= "ArchiveCommit" then
            if not ArchiveValueEquals(archiveData[key], expectedValue) then
                return false, "payload_mismatch:" .. tostring(key)
            end
        end
    end
    return true, "readback_visible"
end

--- 读取本进程匿名会话标识；不含 UID、设备或账号信息。
--- @return string 匿名会话标识
local function GetArchiveTraceSession()
    if not ArchiveTraceSession then
        ArchiveTraceSession = "DS" .. tostring(TimeUtils.GetCurrentTimeSec())
    end
    return ArchiveTraceSession
end

--- 分配一次写档追踪批次号（仅日志关联，不代表平台落盘）。
--- @return number 追踪批次号
local function BeginArchiveWriteTrace()
    ArchiveTraceBatchSeq = ArchiveTraceBatchSeq + 1
    return ArchiveTraceBatchSeq
end

ControllerExitGame.DeepCopyArchiveValue = DeepCopyArchiveValue -- 供登录层保存原始 PetData 独立副本

--- 把宠物存档投影为可关联的单行文本：slot/Path/同 Path 序号/Level/Experience/EXPMax；缺失字段显式记 missing。
--- @param petData table|nil 宠物存档数组
--- @return string 投影文本
function ControllerExitGame.ProjectPetArchiveFields(petData)
    if petData == nil then
        return "pet=nil"
    end
    if type(petData) ~= "table" then
        return "pet=not_table"
    end
    local pathOrdinals = {} -- 同 Path 出现序号
    local parts = {}
    for slot = 1, #petData do
        local pet = petData[slot]
        if type(pet) ~= "table" then
            parts[#parts + 1] = "slot=" .. tostring(slot) .. ",missing_all"
        else
            local pathKey = tostring(pet.Path or "")
            local pathOrdinal = (pathOrdinals[pathKey] or 0) + 1
            pathOrdinals[pathKey] = pathOrdinal
            local function FieldText(fieldName)
                local fieldValue = pet[fieldName]
                if fieldValue == nil then
                    return "missing"
                end
                return tostring(fieldValue)
            end
            parts[#parts + 1] = "slot=" .. tostring(slot)
                .. ",path=" .. (pathKey ~= "" and pathKey or "missing")
                .. ",pathN=" .. tostring(pathOrdinal)
                .. ",L=" .. FieldText("Level")
                .. ",E=" .. FieldText("Experience")
                .. ",M=" .. FieldText("EXPMax")
        end
    end
    return table.concat(parts, "|")
end

--- 写前投影日志：每个真实提交点只打印一次，不打印全档或明文 UID。
--- @param traceBatch number 追踪批次号
--- @param stage string 写档阶段
--- @param reason string 写档原因
--- @param petData table|nil 待提交宠物数组
--- @return nil 无返回值
local function LogArchiveWriteBefore(traceBatch, stage, reason, petData)
    ugcprint("【存档追踪】写前: Session=" .. GetArchiveTraceSession() .. ", Batch=" .. tostring(traceBatch)
        .. ", Stage=" .. tostring(stage) .. ", Reason=" .. tostring(reason)
        .. ", Pet=" .. ControllerExitGame.ProjectPetArchiveFields(petData))
end

--- 把 API 调用结果归类为固定四态；api 结果只表示调用返回，不表示平台已持久化。
--- @param attempted boolean 是否真正调用了保存接口
--- @param callOk boolean pcall 是否未抛异常
--- @param apiResult any 保存接口返回值
--- @param errorInfo any 异常信息
--- @param skipReason string|nil 未调用原因
--- @return string 结果文本
local function FormatArchiveApiOutcome(attempted, callOk, apiResult, errorInfo, skipReason)
    if not callOk then
        return "exception(" .. tostring(errorInfo) .. ")"
    end
    if not attempted then
        return "not_attempted(" .. tostring(skipReason or "unknown") .. ")"
    end
    if apiResult == true then
        return "api_true"
    end
    if apiResult == false then
        return "api_false"
    end
    if apiResult == nil then
        return "api_nil"
    end
    return "api_other(" .. tostring(apiResult) .. ")"
end

--- 写后结果日志：与写前同一追踪批次，明确 api 结果非 durable 保证。
--- @param traceBatch number 追踪批次号
--- @param outcome string 结果文本
--- @return nil 无返回值
local function LogArchiveWriteAfter(traceBatch, outcome)
    ugcprint("【存档追踪】写后: Batch=" .. tostring(traceBatch) .. ", Result=" .. tostring(outcome) .. ", Durable=unverified")
end

--- 读取指定 UID 的冻结退出批次；没有时返回 nil。
--- @param playerUID number|string|nil 玩家 UID
--- @return table|nil 冻结批次
function ControllerExitGame.GetPendingExitBatch(playerUID)
    local uidKey = playerUID and tostring(playerUID) or nil
    return uidKey and PendingExitArchives[uidKey] or nil
end

--- 判断指定 UID 是否存在未确认交接的冻结退出批次。
--- @param playerUID number|string|nil 玩家 UID
--- @return boolean 是否存在未解批次
function ControllerExitGame.HasUnresolvedPendingExitArchive(playerUID)
    return ControllerExitGame.GetPendingExitBatch(playerUID) ~= nil
end

--- 归一化玩家 UID，网络波动导致控制器读不到 UID 时不得继续触碰存档状态、属性缓存与存档接口。
--- nil、空串、数值 0、"0"、不可转数值或非正数一律判为无效，避免以错误 UID 键读写状态表或提交空档。
--- @param playerUID number|string|nil 原始玩家 UID
--- @return boolean 是否为可存档的有效 UID
--- @return string|nil 统一后的 UID 字符串键，无效时为原始文本或 nil
local function NormalizeArchivePlayerUID(playerUID)
    if playerUID == nil then
        return false, nil
    end
    local uidText = tostring(playerUID) -- 统一后的 UID 字符串键
    if uidText == "" or uidText == "0" then
        return false, uidText
    end
    local uidNumber = tonumber(playerUID) -- 存档接口要求的数值 UID
    if uidNumber == nil or uidNumber <= 0 then
        return false, uidText
    end
    return true, uidText
end

--- 校验整档关键结构：只拒绝消费者明确依赖的结构损坏，不因可选字段缺失拒绝 legacy 档。
--- 非空档缺 PetData、PetData 非表、已知可选结构类型错误、宠物槽缺关键字段均阻断；
--- 明确 PetData={} 是合法老档，不据此判新号。
--- @param archiveData table 待校验的存档副本
--- @return boolean 是否通过
--- @return string|nil 失败码
--- @return string|nil 失败详情
local function ValidateTrustedArchiveShape(archiveData)
    if type(archiveData) ~= "table" then
        return false, "InvalidArchiveType", "not_table"
    end
    local petData = archiveData.PetData
    if petData == nil then
        -- 容错：历史局曾出现整档被官方组件覆盖成只剩 SignInEvent 的单键档，
        -- 此时 PetData 缺失并不代表数据不可读，硬失败会把存档门禁永久卡死、
        -- 连带发枪与战力刷新全部跳过。这里补空表放行，由调用方按「无宠物」处理。
        archiveData.PetData = {}
        return true, nil, "petdata_missing_tolerated"
    end
    if type(petData) ~= "table" then
        return false, "InvalidArchiveStructure", "petdata_not_table"
    end
    local optionalTableFields = { "OfflineIncome", "PlayerAttributes", "ChenHaoShuJu", "CoinShop" } -- 读取侧会按表消费的可选结构
    for fieldIndex = 1, #optionalTableFields do
        local fieldName = optionalTableFields[fieldIndex]
        local fieldValue = archiveData[fieldName]
        if fieldValue ~= nil and type(fieldValue) ~= "table" then
            return false, "InvalidArchiveStructure", tostring(fieldName) .. "_not_table"
        end
    end
    local maxSlot = 0 -- 宠物数组中的最大数字槽位
    for slotKey in pairs(petData) do
        if type(slotKey) == "number" and slotKey >= 1 and slotKey == math.floor(slotKey) and slotKey > maxSlot then
            maxSlot = slotKey
        end
    end
    for slot = 1, maxSlot do
        local pet = petData[slot]
        if type(pet) ~= "table" then
            return false, "LegacyUnrecognized", "pet_slot_missing:" .. tostring(slot)
        end
        if type(pet.Path) ~= "string" or pet.Path == "" then
            return false, "LegacyUnrecognized", "pet_path_invalid:" .. tostring(slot)
        end
        if type(pet.Location) ~= "table" then
            return false, "LegacyUnrecognized", "pet_location_invalid:" .. tostring(slot)
        end
    end
    return true, nil, nil
end

--- 归一化读档根表形态：官方存档在 PIE 下可能原样返回三层嵌套 {uid={seq={业务键}}} 或 {seq={业务键}}。
--- 逐层下钻：只要「当前层无 PetData、且当前层恰好一个键、该键是纯数字、其值是 table」就再下钻一层，最多 3 层；
--- 其它形态原样返回，不做猜测性改写，避免误伤正常档。
--- @param archiveData table 读档得到的表副本
--- @return table 归一化后的业务根表（下钻成功时为子表，否则为原表）
--- @return boolean 是否发生了下钻
local function NormalizeArchiveRootShape(archiveData)
    if type(archiveData) ~= "table" then
        return archiveData, false
    end
    local current = archiveData -- 当前层
    local downgraded = false -- 是否已下钻过
    for depth = 1, 3 do
        if current.PetData ~= nil then
            break
        end
        local keyCount = 0 -- 当前层键数量
        local onlyKey = nil -- 当前层唯一的键
        local onlyValue = nil -- 唯一键对应的值
        for key, value in pairs(current) do
            keyCount = keyCount + 1
            onlyKey = key
            onlyValue = value
        end
        -- 只有「单键 + 纯数字键名 + 值是表」才认定为平台层级外壳
        if keyCount ~= 1 or type(onlyValue) ~= "table" or not tostring(onlyKey):match("^%d+$") then
            break
        end
        current = onlyValue
        downgraded = true
    end
    if downgraded then
        return current, true
    end
    return archiveData, false
end

--- 统一可信读档：返回独立深副本、固定结果码与绑定当前所有者/会话的读取上下文。
--- 已知旧档的新鲜读取失败（nil/非 table/异常/关键结构损坏）一律拒绝，绝不以旧快照或空表兜底；
--- 无任何可信历史时的 nil/空表仅标 UnverifiedBootstrap，保留既有新号兼容分支，不代表平台确证新号。
--- @param Controller userdata 玩家控制器
--- @param purpose string 读取用途
--- @param context table|nil 期望所有者上下文（UID/SessionToken/LoginGeneration/Controller/ConfirmedArchive）
--- @return table|nil 独立深副本；失败或未验证引导时为 nil
--- @return string 结果码
--- @return table 读取上下文
function ControllerExitGame.ReadTrustedPlayerArchive(Controller, purpose, context)
    local readPurpose = tostring(purpose or "Unknown") -- 本次读取用途
    local expected = type(context) == "table" and context or {} -- 调用方提供的期望上下文
    local readContext = {
        Purpose = readPurpose,
        Controller = Controller,
        UID = nil,
        UIDKey = nil,
        SessionToken = nil,
        LoginGeneration = nil,
        Source = "None",
        Verified = false,
        UnverifiedBootstrap = false,
        NonEmpty = false,
        EmptyPetData = false,
        Legacy = false,
        HasArchiveCommit = false,
        Detail = nil,
        At = TimeUtils.GetCurrentTimeSec(),
    }
    if not Controller or not Controller:HasAuthority() then
        readContext.Detail = "no_authority"
        return nil, "NoAuthority", readContext
    end
    local playerUID = UGCGameSystem.GetUIDByPlayerController(Controller) -- 当前控制器对应的玩家 UID
    local uidReady, uidKey = NormalizeArchivePlayerUID(playerUID) -- UID 是否为可存档有效值及统一键
    if not uidReady then
        readContext.Detail = "invalid_uid"
        return nil, "InvalidUID", readContext
    end
    local sessionToken = ExpLevelUp.GetSessionToken(Controller) -- 当前会话 token
    local loginGeneration = tonumber(Controller._PendingArchiveLoginGeneration) or 0 -- 当前登录代次
    readContext.UID = playerUID
    readContext.UIDKey = uidKey
    readContext.SessionToken = sessionToken
    readContext.LoginGeneration = loginGeneration
    -- 调用方只能提供期望值用于拒绝迟到回调，不能提供“这是新号”的布尔声明。
    if expected.Controller ~= nil and expected.Controller ~= Controller then
        readContext.Detail = "controller_changed"
        return nil, "OwnerChanged", readContext
    end
    if expected.UID ~= nil and tostring(expected.UID) ~= uidKey then
        readContext.Detail = "uid_changed"
        return nil, "OwnerChanged", readContext
    end
    if expected.SessionToken ~= nil and sessionToken ~= expected.SessionToken then
        readContext.Detail = "session_changed"
        return nil, "OwnerChanged", readContext
    end
    if expected.LoginGeneration ~= nil and loginGeneration ~= tonumber(expected.LoginGeneration) then
        readContext.Detail = "generation_changed"
        return nil, "OwnerChanged", readContext
    end
    -- 冻结确认/退出构建必须能读平台档以推进 pending，不能把所有 pending 一概拒绝造成死锁；
    -- 其余普通业务读取在 pending 未确认前拒绝。该白名单只按用途，不接受调用者声明新号。
    local pendingAdvancePurpose = readPurpose == "ExitBuild" or readPurpose == "PendingConfirm"
    if Controller._ArchiveExitStarted == true and not pendingAdvancePurpose then
        readContext.Detail = "exit_started"
        return nil, "ExitStarted", readContext
    end
    local pending = PendingExitArchives[uidKey] -- 同 UID 未确认冻结批次
    if pending ~= nil and not pendingAdvancePurpose then
        readContext.Detail = "pending_exit_archive:" .. tostring(pending.BatchId)
        return nil, "PendingExitArchive", readContext
    end

    local previousTrust = Controller._ArchiveTrust -- 上一次可信读取证据，仅用于判断是否存在已知旧档
    local knownOld = type(previousTrust) == "table"
        and tostring(previousTrust.UIDKey or "") == uidKey
        and previousTrust.NonEmpty == true
    if not knownOld and Controller._PlayerArchiveLoaded == true and Controller._LoadedArchiveWasEmpty ~= true then
        -- 兼容旧控制器字段：已完成读档且未显式标记空引导，按已知旧档保护。
        knownOld = true
    end

    local function RecordTrusted(copy, source, nonEmpty, emptyPetData)
        local trust = {
            UID = playerUID,
            UIDKey = uidKey,
            Token = sessionToken,
            LoginGeneration = loginGeneration,
            NonEmpty = nonEmpty == true,
            EmptyPetData = emptyPetData == true,
            HasArchiveCommit = type(copy.ArchiveCommit) == "table",
            Source = tostring(source or "Platform"),
            Snapshot = DeepCopyArchiveValue(copy),
            At = TimeUtils.GetCurrentTimeSec(),
        }
        if readPurpose == "LoginLoad" then Controller._PetArchiveFence = nil end
        Controller._ArchiveTrust = trust
        Controller._ArchiveBootstrapUnverified = false
        readContext.Source = trust.Source
        readContext.Verified = true
        readContext.UnverifiedBootstrap = false
        readContext.NonEmpty = trust.NonEmpty
        readContext.EmptyPetData = trust.EmptyPetData
        readContext.Legacy = not trust.HasArchiveCommit
        readContext.HasArchiveCommit = trust.HasArchiveCommit
        return copy
    end

    local function RecordUnverifiedBootstrap()
        readContext.Source = "UnverifiedBootstrap"
        readContext.UnverifiedBootstrap = true
        readContext.NonEmpty = false
        Controller._ArchiveBootstrapUnverified = true
        if type(previousTrust) ~= "table" or previousTrust.NonEmpty ~= true then
            Controller._ArchiveTrust = {
                UID = playerUID,
                UIDKey = uidKey,
                Token = sessionToken,
                LoginGeneration = loginGeneration,
                NonEmpty = false,
                Source = "UnverifiedBootstrap",
                At = TimeUtils.GetCurrentTimeSec(),
            }
        end
    end

    -- 已由退出冻结确认的同一份读回档：只允许登录交接使用，仍需结构校验。
    if expected.ConfirmedArchive ~= nil then
        if readPurpose ~= "LoginLoad" or expected.ConfirmedBy ~= "PendingExitArchive" then
            readContext.Detail = "confirmed_archive_not_allowed"
            return nil, "OwnerChanged", readContext
        end
        if type(expected.ConfirmedArchive) ~= "table" then
            readContext.Detail = "confirmed_archive_not_table"
            return nil, "InvalidArchiveType", readContext
        end
        -- 空表短路：与平台分支保持一致。否则下方 ValidateTrustedArchiveShape 会补
        -- PetData={} 使 next() 非 nil，把「空档」误判成「已知非空旧档」。
        if next(expected.ConfirmedArchive) == nil then
            readContext.Detail = "confirmed_archive_empty_table"
            return nil, "ReadUnavailable", readContext
        end
        local confirmedCopy = DeepCopyArchiveValue(expected.ConfirmedArchive)
        local confirmedNormalized, confirmedDown = NormalizeArchiveRootShape(confirmedCopy)
        if confirmedDown then
            readContext.Detail = "confirmed_shape_normalized"
            confirmedCopy = confirmedNormalized
        end
        local shapeOk, shapeCode, shapeDetail = ValidateTrustedArchiveShape(confirmedCopy)
        if not shapeOk then
            readContext.Detail = shapeDetail
            return nil, shapeCode, readContext
        end
        local nonEmpty = next(confirmedCopy) ~= nil
        local emptyPetData = next(confirmedCopy.PetData) == nil
        return RecordTrusted(confirmedCopy, "ConfirmedPending", nonEmpty, emptyPetData), "TrustedArchive", readContext
    end

    local readOk, readResult = pcall(function()
        return UGCPlayerStateSystem.GetPlayerArchiveData(playerUID)
    end)
    if not readOk then
        readContext.Detail = "read_exception:" .. tostring(readResult)
        -- 异常不是新号；即使没有历史也不得据此初始化空档。
        return nil, "ReadUnavailable", readContext
    end
    if readResult == nil then
        readContext.Detail = "read_nil"
        if knownOld then
            return nil, "ReadUnavailable", readContext
        end
        RecordUnverifiedBootstrap()
        return nil, "UnverifiedBootstrap", readContext
    end
    if type(readResult) ~= "table" then
        readContext.Detail = "read_not_table:" .. tostring(type(readResult))
        return nil, "InvalidArchiveType", readContext
    end
    local copy = DeepCopyArchiveValue(readResult)
    if next(copy) == nil then
        readContext.Detail = "read_empty_table"
        if knownOld then
            return nil, "ReadUnavailable", readContext
        end
        RecordUnverifiedBootstrap()
        return nil, "UnverifiedBootstrap", readContext
    end
    -- 形态归一化：PIE 下读档可能原样返回 {uid={seq={业务键}}} 或 {seq={业务键}}，
    -- 若不在消费前下钻一层，PetData 校验必然失败，进而把整条发枪链路卡死。
    local normalizedCopy, normalizedDown = NormalizeArchiveRootShape(copy)
    if normalizedDown then
        readContext.Detail = "shape_normalized"
        copy = normalizedCopy
    end
    -- 同一控制器刚提交的已知批次尚不可见时，不准在旧读上构建下一份整档。
    local fence = Controller._PetArchiveFence
    if readPurpose ~= "LoginLoad" and fence and (type(copy.ArchiveCommit) ~= "table"
        or copy.ArchiveCommit.BatchId ~= fence) then
        -- 退出保存场景下刚提交过变更（如刚买离线倍增仪就立刻退出），远端读回滞后不得放弃退出存盘：
        -- 使用内存中最新一次已成功提交的权威深副本作为退出合并基线。
        if readPurpose == "ExitBuild" and type(Controller._LastCommittedArchive) == "table" then
            local fallbackCopy = DeepCopyArchiveValue(Controller._LastCommittedArchive)
            readContext.Detail = "exit_fallback_last_committed"
            ugcprint("【ControllerExitGame+ReadTrustedPlayerArchive】分支: ExitBuild 命中 write_not_visible，改用最新已提交基线保底退出存档, Fence=" .. tostring(fence))
            return fallbackCopy, "TrustedArchive", readContext
        end
        readContext.Detail = "write_not_visible"
        return nil, "ReadUnavailable", readContext
    end
    local shapeOk, shapeCode, shapeDetail = ValidateTrustedArchiveShape(copy)
    if not shapeOk then
        readContext.Detail = shapeDetail
        return nil, shapeCode, readContext
    end
    local emptyPetData = next(copy.PetData) == nil
    return RecordTrusted(copy, "Platform", true, emptyPetData), "TrustedArchive", readContext
end

--- 判断读取上下文是否仍绑定当前控制器/UID/session/登录代次；用于拒绝迟到回调写缓存或发奖。
--- @param Controller userdata 玩家控制器
--- @param readContext table 读取上下文
--- @return boolean 是否仍为同一所有者与代次
function ControllerExitGame.IsArchiveReadContextCurrent(Controller, readContext)
    if not Controller or type(readContext) ~= "table" then
        return false
    end
    if not Controller:HasAuthority() then
        return false
    end
    if Controller._ArchiveExitStarted == true then
        return false
    end
    local playerUID = UGCGameSystem.GetUIDByPlayerController(Controller)
    local uidReady, uidKey = NormalizeArchivePlayerUID(playerUID)
    if not uidReady then
        return false
    end
    if readContext.UIDKey ~= nil and tostring(readContext.UIDKey) ~= uidKey then
        return false
    end
    if readContext.SessionToken ~= nil and ExpLevelUp.GetSessionToken(Controller) ~= readContext.SessionToken then
        return false
    end
    if readContext.LoginGeneration ~= nil and (tonumber(Controller._PendingArchiveLoginGeneration) or 0) ~= tonumber(readContext.LoginGeneration) then
        return false
    end
    return true
end

-- ==================== 一次性存档操作共同协议 ====================
-- 在线奖励、离线收益、教程金币等一次性操作使用独立索引，绝不写入 PendingExitArchives：
-- 退出 pending 的确认会生成 FinalExitTarget 凭证，在线操作不能冒充最终退出凭证。
-- 状态机：Prepared → RetryableFalse / SubmittedUnverified / SubmitUnknown → Confirmed → Applied。
-- Confirmed 只表示平台读回相符；Applied 才表示本代运行态投影完成。
local ArchiveOperations = {} -- [uidKey] = { [operationID] = record }，独立于退出冻结批
local MAX_APPLIED_OPERATION_HISTORY = 8 -- 每个 UID 保留的已应用操作上限，仅用于幂等/诊断，不存无限历史
local OPERATION_STATE_PREPARED = "Prepared" -- 已冻结 payload，尚未提交
local OPERATION_STATE_RETRYABLE_FALSE = "RetryableFalse" -- 保存明确 false，可在同一总预算内重提
local OPERATION_STATE_SUBMITTED_UNVERIFIED = "SubmittedUnverified" -- nil/true 已提交未确认，只读
local OPERATION_STATE_SUBMIT_UNKNOWN = "SubmitUnknown" -- 保存异常/结果未知，只读
local OPERATION_STATE_CONFIRMED = "Confirmed" -- 读回相符，等待运行态投影
local OPERATION_STATE_APPLIED = "Applied" -- 运行态投影完成

--- 取得指定 UID 的操作表；create=true 时按需创建。
--- @param uidKey string UID 字符串键
--- @param create boolean|nil 是否按需创建
--- @return table|nil 操作表
local function GetArchiveOperationTable(uidKey, create)
    if uidKey == nil or uidKey == "" then
        return nil
    end
    local operations = ArchiveOperations[uidKey]
    if operations == nil and create == true then
        operations = {}
        ArchiveOperations[uidKey] = operations
    end
    return operations
end

--- 判断记录是否仍未完成（未 Applied）。
--- @param record table|nil 操作记录
--- @return boolean 是否未完成
local function IsArchiveOperationUnsettled(record)
    return type(record) == "table" and record.State ~= OPERATION_STATE_APPLIED
end

--- 读取指定 UID 当前未完成的操作；同 UID 串行，最多一个。
--- @param playerUID number|string|nil 玩家 UID
--- @return table|nil 未完成操作记录
function ControllerExitGame.GetUnresolvedArchiveOperation(playerUID)
    local uidKey = playerUID ~= nil and tostring(playerUID) or nil
    local operations = uidKey and ArchiveOperations[uidKey] or nil
    if operations == nil then
        return nil
    end
    local selected = nil -- 最早创建的未完成记录
    for _, record in pairs(operations) do
        if IsArchiveOperationUnsettled(record) then
            if selected == nil or (tonumber(record.CreatedAt) or 0) < (tonumber(selected.CreatedAt) or 0) then
                selected = record
            end
        end
    end
    return selected
end

--- 判断指定 UID 是否存在未完成操作。
--- @param playerUID number|string|nil 玩家 UID
--- @return boolean 是否存在未完成操作
function ControllerExitGame.HasUnresolvedArchiveOperation(playerUID)
    return ControllerExitGame.GetUnresolvedArchiveOperation(playerUID) ~= nil
end

--- 按 operationID 读取操作记录；第一个参数可传控制器或 UID。
--- @param ControllerOrUID userdata|number|string 控制器或玩家 UID
--- @param operationID string 稳定操作 ID
--- @return table|nil 操作记录
function ControllerExitGame.GetArchiveOperation(ControllerOrUID, operationID)
    if operationID == nil or tostring(operationID) == "" then
        return nil
    end
    local uidKey = nil
    if type(ControllerOrUID) == "userdata" or type(ControllerOrUID) == "table" then
        local uidOk, playerUID = pcall(function()
            return UGCGameSystem.GetUIDByPlayerController(ControllerOrUID)
        end)
        if uidOk and playerUID ~= nil then
            uidKey = tostring(playerUID)
        end
    elseif ControllerOrUID ~= nil then
        uidKey = tostring(ControllerOrUID)
    end
    local operations = uidKey and ArchiveOperations[uidKey] or nil
    return operations and operations[tostring(operationID)] or nil
end

--- 统一业务门禁：封口、退出冻结批、未完成操作、未确认最终目标都阻断冲突业务副作用。
--- 在线 pending 与退出 seal 兼容复用同一判断，避免各入口各写一套。
--- @param Controller userdata 玩家控制器
--- @return boolean 是否阻断
--- @return string|nil 阻断原因
function ControllerExitGame.IsPlayerBusinessBlocked(Controller)
    if not Controller then
        return true, "invalid_controller"
    end
    if Controller._ArchiveExitStarted == true then
        return true, "exit_started"
    end
    local playerUID = UGCGameSystem.GetUIDByPlayerController(Controller)
    local uidReady, uidKey = NormalizeArchivePlayerUID(playerUID)
    if not uidReady then
        return true, "invalid_uid"
    end
    local pendingExit = PendingExitArchives[uidKey]
    if pendingExit ~= nil then
        return true, "pending_exit_archive"
    end
    if ArchiveSaveStates[uidKey] == "Preparing" then return true, "preparing" end
    local unresolvedOperation = ControllerExitGame.GetUnresolvedArchiveOperation(playerUID)
    if unresolvedOperation ~= nil then
        return true, "unresolved_operation:" .. tostring(unresolvedOperation.OperationID)
    end
    local target = FinalExitTargets[uidKey]
    if target ~= nil and target.Confirmed ~= true then
        return true, "final_target_unconfirmed"
    end
    return false, nil
end

--- 裁剪已应用操作历史：只保留最近若干条，账本不存无限历史。
--- @param uidKey string UID 字符串键
--- @return nil 无返回值
local function PruneAppliedArchiveOperations(uidKey)
    local operations = uidKey and ArchiveOperations[uidKey] or nil
    if operations == nil then
        return
    end
    local applied = {} -- 已应用记录列表
    for _, record in pairs(operations) do
        if record.State == OPERATION_STATE_APPLIED then
            applied[#applied + 1] = record
        end
    end
    if #applied <= MAX_APPLIED_OPERATION_HISTORY then
        return
    end
    table.sort(applied, function(left, right)
        return (tonumber(left.AppliedAt) or 0) < (tonumber(right.AppliedAt) or 0)
    end)
    for index = 1, #applied - MAX_APPLIED_OPERATION_HISTORY do
        operations[applied[index].OperationID] = nil
    end
end

--- 判断操作 payload 的所属字段是否已在平台读回档中可见。
--- OfflineIncome 只比较本操作实际写入的经济/宠物/消费标记字段，允许合法 successor 改其他字段；
--- TutorialGold 只比较金币与教程金币状态；其他 kind 按整档严格比较但忽略 ArchiveCommit 批次。
--- @param record table 操作记录
--- @param archiveData any 平台读回档
--- @return boolean 是否可见
--- @return string 判定说明
local OFFLINE_PET_CHECK_FIELDS = { "Level", "Experience", "EXPMax", "WorkCount", "Behavior", "WorkingLevel", "Size", "Reducing", "CharmValue" } -- 离线操作所属宠物字段

local function SamePetArchive(a,b)
    return type(a) == "table" and type(b) == "table" and ArchiveValueEquals(a,b) and ArchiveValueEquals(b,a)
end

local function IsArchiveOperationVisible(record, archiveData)
    if type(archiveData) ~= "table" then
        return false, "readback_not_table"
    end
    local expected = record.Data
    if type(expected) ~= "table" then
        return false, "operation_data_invalid"
    end
    if record.PetAction then
        -- 旧的单向比较漏掉了应删除的背包键、词条槽和卸下的称号。
        return SamePetArchive(archiveData, expected), "pet_manifest"
    end
    if record.Kind == "OfflineIncome" then
        local expectedAttributes = expected.PlayerAttributes
        local actualAttributes = archiveData.PlayerAttributes
        if type(expectedAttributes) ~= "table" or type(actualAttributes) ~= "table" then
            return false, "attributes_missing"
        end
        if not ArchiveValueEquals(actualAttributes.Gold, expectedAttributes.Gold) then
            return false, "gold_mismatch"
        end
        if not ArchiveValueEquals(actualAttributes.ExitTime, 0) then
            return false, "exit_time_not_zero"
        end
        local expectedOffline = expected.OfflineIncome
        local actualOffline = archiveData.OfflineIncome
        if type(expectedOffline) ~= "table" or type(actualOffline) ~= "table" then
            return false, "offline_income_missing"
        end
        if not ArchiveValueEquals(actualOffline.LastSettledExitTime, expectedOffline.LastSettledExitTime) then
            return false, "last_settled_mismatch"
        end
        if not ArchiveValueEquals(actualOffline.ExitTime, 0) then
            return false, "offline_exit_not_zero"
        end
        if not ArchiveValueEquals(actualOffline.OfflineIncomeTime, expectedOffline.OfflineIncomeTime) then
            return false, "offline_hours_mismatch"
        end
        if not ArchiveValueEquals(actualAttributes.OfflineIncomeTime, expectedAttributes.OfflineIncomeTime) then
            return false, "attribute_hours_mismatch"
        end
        for _, drop in ipairs(record.ApplyPlan and record.ApplyPlan.OfflineDrops or {}) do
            local field, key = require("Script.Common.Utils.WorkAreaConfig").GetWalletKey(drop.itemId)
            local bag = archiveData[field or "PlayerBackpack"] or {}
            if drop.target and tonumber(bag[key or drop.itemId] or bag[tostring(drop.itemId)]) ~= drop.target then
                return false, "offline_material_mismatch:" .. tostring(drop.itemId)
            end
        end
        local expectedPets = expected.PetData
        local actualPets = archiveData.PetData
        if type(expectedPets) ~= "table" or type(actualPets) ~= "table" then
            return false, "petdata_missing"
        end
        local expectedCount = #expectedPets -- 冻结 payload 的宠物槽数量
        local actualCount = 0 -- 读回档中的数字槽数量
        for slotKey in pairs(actualPets) do
            if type(slotKey) == "number" and slotKey >= 1 and slotKey == math.floor(slotKey) then
                actualCount = actualCount + 1
            end
        end
        if actualCount ~= expectedCount then
            return false, "pet_count_mismatch"
        end
        for slot = 1, expectedCount do
            local expectedPet = expectedPets[slot]
            local actualPet = actualPets[slot]
            if type(expectedPet) ~= "table" or type(actualPet) ~= "table" then
                return false, "pet_slot_missing:" .. tostring(slot)
            end
            if not ArchiveValueEquals(actualPet.PetExtra, expectedPet.PetExtra) then
                return false, "pet_extra_mismatch:" .. tostring(slot)
            end
            for fieldIndex = 1, #OFFLINE_PET_CHECK_FIELDS do
                local fieldName = OFFLINE_PET_CHECK_FIELDS[fieldIndex]
                if not ArchiveValueEquals(actualPet[fieldName], expectedPet[fieldName]) then
                    return false, "pet_field_mismatch:" .. tostring(fieldName) .. ":" .. tostring(slot)
                end
            end
        end
        return true, "offline_visible"
    end
    if record.Kind == "TutorialGold" then
        local expectedAttributes = expected.PlayerAttributes
        local actualAttributes = archiveData.PlayerAttributes
        if type(expectedAttributes) ~= "table" or type(actualAttributes) ~= "table" then
            return false, "attributes_missing"
        end
        if not ArchiveValueEquals(actualAttributes.Gold, expectedAttributes.Gold) then
            return false, "gold_mismatch"
        end
        local expectedState = expected.NewPlayerTutorialState
        local actualState = archiveData.NewPlayerTutorialState
        if type(expectedState) ~= "table" or type(actualState) ~= "table" then
            return false, "tutorial_state_missing"
        end
        if not ArchiveValueEquals(actualState.GoldStatus, "granted") then
            return false, "gold_status_not_granted"
        end
        if not ArchiveValueEquals(actualState.GoldAfter, expectedState.GoldAfter) then
            return false, "gold_after_mismatch"
        end
        return true, "tutorial_gold_visible"
    end
    -- 通用在线操作：整档严格比较，但允许 successor 替换 ArchiveCommit 批次。
    for key, expectedValue in pairs(expected) do
        if key ~= "ArchiveCommit" then
            if not ArchiveValueEquals(archiveData[key], expectedValue) then
                return false, "payload_mismatch:" .. tostring(key)
            end
        end
    end
    return true, "operation_visible"
end

--- 提交操作冻结 payload 一次；与退出冻结批共用 5 次总预算与同秒 1 次限制。
--- false 标 RetryableFalse；nil/true 标 SubmittedUnverified；exception 标 SubmitUnknown。
--- @param record table 操作记录
--- @param stage string 写档阶段
--- @param reason string 写档原因
--- @param nowSec number|nil 本次推进使用的 DS 游戏时钟秒数
--- @return string 提交状态
--- @return any 保存接口返回值或异常信息
local function SubmitArchiveOperationOnce(record, stage, reason, nowSec)
    if type(record) ~= "table" then
        return "invalid", nil
    end
    if record.State == OPERATION_STATE_APPLIED or record.State == OPERATION_STATE_CONFIRMED then
        return "confirmed", nil
    end
    if record.InFlight == true then
        return "inflight", nil
    end
    local attempts = tonumber(record.SaveAttempts) or 0 -- 本操作已发起的保存调用次数
    if attempts >= MAX_BATCH_SAVE_ATTEMPTS then
        return "budget_exhausted", nil
    end
    local clock = nowSec
    if not IsFiniteNumber(clock) then
        clock = GetDSGameTimeSec()
    end
    if clock == nil then
        return "no_clock", nil
    end
    local lastSaveAt = tonumber(record.LastSaveAt)
    if lastSaveAt ~= nil and clock - lastSaveAt < MIN_BATCH_SAVE_INTERVAL_SECONDS then
        return "too_soon", nil
    end
    record.SaveAttempts = attempts + 1
    record.LastSaveAt = clock
    record.InFlight = true
    local traceBatch = BeginArchiveWriteTrace()
    LogArchiveWriteBefore(traceBatch, stage, reason, record.Data and record.Data.PetData)
    local callOk, apiResult = pcall(function()
        return UGCPlayerStateSystem.SavePlayerArchiveData(record.UID, DeepCopyArchiveValue(record.Data))
    end)
    record.InFlight = false
    if not record.PetAction and record.Controller and (not callOk or apiResult ~= false) then
        record.Controller._PetArchiveFence = record.BatchId
    end
    LogArchiveWriteAfter(traceBatch, FormatArchiveApiOutcome(true, callOk, apiResult, apiResult, "not_reached"))
    if not callOk then
        record.State = OPERATION_STATE_SUBMIT_UNKNOWN
        return "exception", apiResult
    end
    if apiResult == false then
        record.State = OPERATION_STATE_RETRYABLE_FALSE
        return "false", apiResult
    end
    record.State = OPERATION_STATE_SUBMITTED_UNVERIFIED
    return "submitted", apiResult
end

--- 冻结一次完整操作结果：在 UID 串行区内读取本次可信最新档并只构造一次 payload/applyPlan。
--- 同 operationID 重入直接复用原记录，不重新抽奖、不重算时长、不重建余额。
--- @param Controller userdata 玩家控制器
--- @param operationID string 稳定操作 ID（UID 作用域内）
--- @param kind string 操作类型（OfflineIncome/TutorialGold/...）
--- @param build function build(latestTrustedData, readContext) → payload|nil, applyPlan|nil, reason
--- @param token number|nil 发起时捕获的 session token
--- @return table|nil 操作记录
--- @return string 结果码
function ControllerExitGame.PrepareArchiveOperation(Controller, operationID, kind, build, token, petAction)
    if not Controller or not Controller:HasAuthority() then
        return nil, "NoAuthority"
    end
    if operationID == nil or tostring(operationID) == "" then
        return nil, "InvalidOperationID"
    end
    if type(build) ~= "function" then
        return nil, "InvalidBuild"
    end
    local playerUID = UGCGameSystem.GetUIDByPlayerController(Controller)
    local uidReady, uidKey = NormalizeArchivePlayerUID(playerUID)
    if not uidReady then
        return nil, "InvalidUID"
    end
    local sessionToken = ExpLevelUp.GetSessionToken(Controller)
    if token ~= nil and sessionToken ~= token then
        return nil, "OwnerChanged"
    end
    local opID = tostring(operationID)
    local operations = GetArchiveOperationTable(uidKey, false)
    local existing = operations and operations[opID] or nil
    if existing ~= nil then
        if existing.Token ~= nil and sessionToken ~= nil and existing.Token ~= sessionToken then
            return nil, "OwnerChanged"
        end
        return existing, "Existing"
    end
    -- 同 UID 串行：已有其他未完成操作时拒绝新操作，避免两个冻结 payload 互相覆盖。
    local unresolved = ControllerExitGame.GetUnresolvedArchiveOperation(playerUID)
    if unresolved ~= nil then
        return nil, "OperationBusy:" .. tostring(unresolved.OperationID)
    end
    if Controller._ArchiveExitStarted == true then
        return nil, "ExitStarted"
    end
    -- 本次可信最新独立档：未知空引导、旧档坏读、pending 退出批都不能开始交易。
    local latestData, readCode, readContext = ControllerExitGame.ReadTrustedPlayerArchive(Controller, "OperationPrepare", {
        UID = playerUID,
        SessionToken = sessionToken,
        LoginGeneration = Controller._PendingArchiveLoginGeneration,
    })
    if readCode ~= "TrustedArchive" or type(latestData) ~= "table" then
        return nil, "ArchiveReadBlocked:" .. tostring(readCode)
    end
    -- 同一 UID 的其他存档流程及构建期间的重入均不得接受草案。
    local base = petAction and DeepCopyArchiveValue(latestData) or nil
    if ArchiveSaveStates[uidKey] ~= nil then return nil, "ArchiveBusy" end
    ArchiveSaveStates[uidKey] = "Preparing"
    local payload, applyPlan, buildReason = nil, nil, nil
    local buildOk, buildError = pcall(function()
        payload, applyPlan, buildReason = build(latestData, readContext)
    end)
    ArchiveSaveStates[uidKey] = nil
    if not buildOk then
        return nil, "BuildException:" .. tostring(buildError)
    end
    if type(payload) ~= "table" then
        return nil, "BuildRejected:" .. tostring(buildReason)
    end
    local batchId = GenerateArchiveBatchId()
    if batchId == nil or batchId == "" then
        return nil, "BatchUnavailable"
    end
    if not ControllerExitGame.IsArchiveReadContextCurrent(Controller, readContext)
        or ControllerExitGame.HasUnresolvedArchiveOperation(playerUID)
        or PendingExitArchives[uidKey] then return nil, "OwnerChanged" end
    SetArchiveCommitBatch(payload, batchId)
    if petAction and payload.PetDebitJournal and payload.PetDebitJournal.Batch == false then
        payload.PetDebitJournal.Batch = batchId
    end
    local record = {
        PetAction = petAction == true,
        PetBase = base,
        OperationID = opID,
        Kind = tostring(kind or "OnlineOperation"),
        UID = tonumber(playerUID) or playerUID,
        UIDKey = uidKey,
        Token = sessionToken,
        Controller = Controller,
        BatchId = batchId,
        Data = DeepCopyArchiveValue(payload),
        ApplyPlan = DeepCopyArchiveValue(applyPlan),
        Reason = tostring(buildReason or kind or "Unknown"),
        State = OPERATION_STATE_PREPARED,
        SaveAttempts = 0,
        LastSaveAt = nil,
        InFlight = false,
        Confirmed = false,
        ConfirmedData = nil,
        CreatedAt = TimeUtils.GetCurrentTimeSec(),
    }
    operations = GetArchiveOperationTable(uidKey, true)
    operations[opID] = record
    ugcprint("【ControllerExitGame+PrepareArchiveOperation】关键数据: 已冻结操作, OperationID=" .. tostring(opID)
        .. ", Kind=" .. tostring(record.Kind) .. ", Batch=" .. tostring(batchId) .. ", Reason=" .. tostring(buildReason))
    return record, "Prepared"
end

--- 推进操作：读确认 → 仅 Prepared/RetryableFalse 且预算允许时提交一次 → 保存后再读确认。
--- nil/true/exception 均只读，不盲重提；Get 异常当轮不 Save；预算尽保留记录仅读确认。
--- @param Controller userdata 玩家控制器
--- @param operationID string 稳定操作 ID
--- @param token number|nil 期望 session token
--- @param roundToken any|nil 同轮推进令牌
--- @return boolean 是否已确认可见
--- @return string 结果码
--- @return table|nil 已确认的同一份平台读回档
function ControllerExitGame.AdvanceArchiveOperation(Controller, operationID, token, roundToken)
    if not Controller or not Controller:HasAuthority() then
        return false, "NoAuthority", nil
    end
    local record = ControllerExitGame.GetArchiveOperation(Controller, operationID)
    if record == nil then
        return false, "OperationNotFound", nil
    end
    if token ~= nil and record.Token ~= nil and record.Token ~= token then
        return false, "OwnerChanged", nil
    end
    if record.State == OPERATION_STATE_APPLIED then
        return true, "Applied", record.ConfirmedData
    end
    if roundToken ~= nil and record.LastAdvanceRound == roundToken then
        return record.Confirmed == true, record.Confirmed == true and "Confirmed" or tostring(record.State), record.ConfirmedData
    end
    if roundToken ~= nil then
        record.LastAdvanceRound = roundToken
    end

    local function ReadAndCheck()
        local readOk, readResult = pcall(function()
            return UGCPlayerStateSystem.GetPlayerArchiveData(record.UID)
        end)
        if not readOk then
            ugcprint("【ControllerExitGame+AdvanceArchiveOperation】错误: 平台读回异常，保留操作不重提, OperationID=" .. tostring(record.OperationID) .. ", Error=" .. tostring(readResult))
            return false, "ReadbackError", nil
        end
        -- 形态归一化：平台在 PIE 下可能原样返回 {uid={seq={业务键}}} 嵌套档，
        -- 不下钻就永远比不到业务字段，操作会一直停在未确认状态。
        local normalizedResult = NormalizeArchiveRootShape(readResult) -- 归一化后的业务根表
        -- 平台不支持 CAS。提交前再读一次，基线变化即取消；已发出的请求只读不重交。
        if record.PetAction and type(normalizedResult) == "table" then
            local valid = ValidateTrustedArchiveShape(normalizedResult)
            if not valid then return false, "PetSourceChanged", nil end
            if record.State == OPERATION_STATE_PREPARED and not SamePetArchive(normalizedResult,record.PetBase) then
                return false, "PetSourceChanged", nil
            end
        elseif record.PetAction then return false, "ReadbackError", nil end
        local visible, detail = IsArchiveOperationVisible(record, normalizedResult)
        if visible then
            record.State = OPERATION_STATE_CONFIRMED
            record.Confirmed = true
            record.ConfirmedAt = TimeUtils.GetCurrentTimeSec()
            record.ConfirmedData = DeepCopyArchiveValue(record.PetAction and normalizedResult or readResult)
            return true, "Confirmed", record.ConfirmedData
        end
        if record.PetAction and record.State == OPERATION_STATE_RETRYABLE_FALSE
            and SamePetArchive(normalizedResult,record.PetBase) then return false, "Rejected", nil end
        return false, detail, nil
    end

    local visible, code, confirmedData = ReadAndCheck()
    if record.PetAction and (code == "PetSourceChanged" or (not visible and record.SaveAttempts > 0)) then
        return false, code, nil
    end
    if visible then
        return true, code, confirmedData
    end
    if code == "ReadbackError" then
        return false, code, nil
    end
    local state = record.State
    if state == OPERATION_STATE_PREPARED or state == OPERATION_STATE_RETRYABLE_FALSE then
        local submitState = SubmitArchiveOperationOnce(record, "AdvanceArchiveOperation", record.Reason, nil)
        if record.PetAction and (submitState == "false" or submitState == "exception") then
            return ReadAndCheck()
        end
        if submitState == "false" then
            return false, "SaveFailed", nil
        elseif submitState == "exception" then
            return false, "SubmitUnknown", nil
        elseif submitState == "budget_exhausted" then
            return false, "BudgetExhausted", nil
        elseif submitState == "too_soon" or submitState == "no_clock" or submitState == "inflight" then
            return false, "SubmitDeferred:" .. tostring(submitState), nil
        elseif submitState == "invalid" or submitState == "confirmed" then
            return false, "SubmitInvalid", nil
        end
        local afterVisible, afterCode, afterData = ReadAndCheck()
        if afterVisible then
            return true, afterCode, afterData
        end
        if afterCode == "ReadbackError" then
            return false, afterCode, nil
        end
        return false, "SubmittedUnverified", nil
    end
    return false, "SubmittedUnverified", nil
end

-- 只有未提交、或明确失败且确认仍是原档的本地草案可以释放。
function ControllerExitGame.CancelRejectedPetAction(record, code)
    if not record.PetAction or record.Confirmed or record.InFlight then return false end
    local records = ArchiveOperations[record.UIDKey]
    if not records or records[record.OperationID] ~= record then return false end
    if record.SaveAttempts == 0 or (code == "Rejected" and record.State == OPERATION_STATE_RETRYABLE_FALSE) then
        records[record.OperationID] = nil
        return true
    end
    return false
end

--- 标记操作运行态投影完成；只有 Confirmed 记录可标 Applied，普通 Update 的 bool 不作为确认。
--- @param Controller userdata 玩家控制器
--- @param operationID string 稳定操作 ID
--- @param token number|nil 期望 session token
--- @return boolean 是否已标记
--- @return string 结果码
function ControllerExitGame.MarkArchiveOperationApplied(Controller, operationID, token)
    local record = ControllerExitGame.GetArchiveOperation(Controller, operationID)
    if record == nil then
        return false, "OperationNotFound"
    end
    if token ~= nil and record.Token ~= nil and record.Token ~= token then
        return false, "OwnerChanged"
    end
    if record.State == OPERATION_STATE_APPLIED then
        return true, "AlreadyApplied"
    end
    if record.Confirmed ~= true then
        return false, "NotConfirmed"
    end
    record.State = OPERATION_STATE_APPLIED
    record.AppliedAt = TimeUtils.GetCurrentTimeSec()
    PruneAppliedArchiveOperations(record.UIDKey)
    ugcprint("【ControllerExitGame+MarkArchiveOperationApplied】数据: 操作投影完成, OperationID=" .. tostring(record.OperationID))
    return true, "Applied"
end

--- 重置玩家本轮最终存档幂等状态，避免同一 UID 重连后沿用上一控制器的 Saved 状态。
--- @param playerUID number|string 玩家 UID
--- @param reason string 重置原因
--- @return boolean 是否完成重置
function ControllerExitGame.ResetPlayerArchiveSaveState(playerUID, reason)
    --[[ output log disabled ]]
    local resetReason = tostring(reason or "Unknown") -- 本次重置最终存档状态的原因
    local uidNumber = tonumber(playerUID) -- 可转换为数值的玩家 UID，用于排除尚未就绪的 0
    local uidKey = playerUID and tostring(playerUID) or nil -- 状态表使用的统一 UID 字符串键
    local previousState = uidKey and ArchiveSaveStates[uidKey] or nil -- 重置前的最终存档状态
    local uidReady = uidKey ~= nil and uidKey ~= "" and (uidNumber == nil or uidNumber > 0) -- UID 是否已经是可用于存档的有效值
    --[[ output log disabled ]]
    if uidReady then
        ArchiveSaveStates[uidKey] = nil
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return true
    else
        ugcprint("【ControllerExitGame+ResetPlayerArchiveSaveState】分支: UID为空或为0，数据尚未就绪，不创建错误状态键")
        ugcprint("【ControllerExitGame+ResetPlayerArchiveSaveState】=== [重置最终存档状态]完毕：失败 ===")
        return false
    end
end

--- 注册服务端在线玩家控制器，并清理列表中的失效引用。
--- @param Controller userdata 玩家控制器
--- @return boolean 是否已注册或原本已存在
function ControllerExitGame.RegisterConnectedController(Controller)
    --[[ output log disabled ]]
    local hasAuthority = Controller and Controller:HasAuthority() or false -- 当前控制器是否具有服务端权限
    local alreadyRegistered = false -- 当前控制器是否已在在线列表中
    --[[ output log disabled ]]
    if Controller and hasAuthority then
        --[[ output log disabled ]]
        for controllerIndex = #ConnectedControllers, 1, -1 do
            local connectedController = ConnectedControllers[controllerIndex] -- 当前遍历的在线控制器引用
            local isValid = connectedController and UGCObjectUtility.IsObjectValid(connectedController) or false -- 当前在线控制器引用是否仍有效
            --[[ output log disabled ]]
            if not isValid then
                table.remove(ConnectedControllers, controllerIndex)
                --[[ output log disabled ]]
            elseif connectedController == Controller then
                alreadyRegistered = true
                --[[ output log disabled ]]
            else
                --[[ output log disabled ]]
            end
        end
        if alreadyRegistered then
            --[[ output log disabled ]]
        else
            table.insert(ConnectedControllers, Controller)
            --[[ output log disabled ]]
        end
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return true
    elseif Controller then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    ugcprint("【ControllerExitGame+RegisterConnectedController】=== [注册在线控制器]完毕：失败 ===")
    return false
end

--- 从服务端在线列表移除指定玩家控制器。
--- @param Controller userdata 玩家控制器
--- @return boolean 是否找到并移除
function ControllerExitGame.UnregisterConnectedController(Controller)
    --[[ output log disabled ]]
    local removed = false -- 是否已从在线列表移除目标控制器
    --[[ output log disabled ]]
    for controllerIndex = #ConnectedControllers, 1, -1 do
        local connectedController = ConnectedControllers[controllerIndex] -- 当前遍历的在线控制器引用
        local isValid = connectedController and UGCObjectUtility.IsObjectValid(connectedController) or false -- 当前在线控制器引用是否仍有效
        if connectedController == Controller then
            table.remove(ConnectedControllers, controllerIndex)
            removed = true
            --[[ output log disabled ]]
        elseif not isValid then
            table.remove(ConnectedControllers, controllerIndex)
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
    end
    --[[ output log disabled ]]
    if removed then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    return removed
end

--- 获取服务端在线控制器的有效快照，避免 DS 关闭回调遍历时被并发修改。
--- @return table 有效在线控制器快照
function ControllerExitGame.GetConnectedControllersSnapshot()
    -- ugcprint("【ControllerExitGame+GetConnectedControllersSnapshot】=== 开始[获取在线控制器快照] ===")
    local snapshot = {} -- 本次返回的有效在线控制器快照
    -- ugcprint("【ControllerExitGame+GetConnectedControllersSnapshot】数据: sourceCount=" .. tostring(#ConnectedControllers))
    for controllerIndex = #ConnectedControllers, 1, -1 do
        local connectedController = ConnectedControllers[controllerIndex] -- 当前遍历的在线控制器引用
        local isValid = connectedController and UGCObjectUtility.IsObjectValid(connectedController) or false -- 当前在线控制器引用是否仍有效
        if isValid then
            table.insert(snapshot, 1, connectedController)
            -- ugcprint("【ControllerExitGame+GetConnectedControllersSnapshot】分支: 保留有效控制器, controllerIndex=" .. tostring(controllerIndex))
        else
            table.remove(ConnectedControllers, controllerIndex)
            -- ugcprint("【ControllerExitGame+GetConnectedControllersSnapshot】分支: 移除失效控制器, controllerIndex=" .. tostring(controllerIndex))
        end
    end
    -- ugcprint("【ControllerExitGame+GetConnectedControllersSnapshot】数据: snapshotCount=" .. tostring(#snapshot))
    -- ugcprint("【ControllerExitGame+GetConnectedControllersSnapshot】=== [获取在线控制器快照]完毕：成功 ===")
    return snapshot
end

--- 获取 UID 对应的最终存档状态。
--- @param playerUID number|string 玩家 UID
--- @return string|nil 当前状态
function ControllerExitGame.GetPlayerArchiveSaveState(playerUID)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if playerUID then
        local uidKey = tostring(playerUID) -- 统一后的 UID 字符串键
        local saveState = ArchiveSaveStates[uidKey] -- 当前玩家最终存档状态
        if saveState then
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
        --[[ output log disabled ]]
        return saveState
    else
        --[[ output log disabled ]]
        ugcprint("【ControllerExitGame+GetPlayerArchiveSaveState】=== [读取最终存档状态]完毕：失败 ===")
        return nil
    end
end

--- 判断 UID 是否已完成最终存档。
--- @param playerUID number|string 玩家 UID
--- @return boolean 是否已保存
function ControllerExitGame.IsPlayerArchiveSaved(playerUID)
    --[[ output log disabled ]]
    local saveState = ControllerExitGame.GetPlayerArchiveSaveState(playerUID) -- 当前 UID 最终存档状态
    local isSaved = saveState == "Saved" -- 当前 UID 是否已完成最终存档
    --[[ output log disabled ]]
    if isSaved then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    return isSaved
end

--- 串行更新玩家完整存档，始终基于接口返回的最新整表执行字段级修改。
--- @param Controller userdata 玩家控制器
--- @param reason string 更新原因
--- @param mutator function 接收最新存档表与UID，返回是否允许提交
--- @param strict boolean|nil 严格模式：要求存档已成功加载、玩家未进入退出流程、UID有效且接口返回真实table；旧调用不传时语义不变
--- @return boolean 是否完成提交调用
--- @return string 结果说明
function ControllerExitGame.UpdatePlayerArchive(Controller, reason, mutator, strict)
    local updateReason = tostring(reason or "Unknown") -- 本次在线存档更新原因
    local hasAuthority = Controller and Controller:HasAuthority() or false -- 当前控制器是否为服务端权威实例
    local mutatorType = type(mutator) -- 存档字段修改器类型
    local strictMode = strict == true -- 是否启用严格模式（补偿等业务必须使用）
    local traceBatch = BeginArchiveWriteTrace() -- 本次写档追踪批次号
    ugcprint("【ControllerExitGame+UpdatePlayerArchive】入口: Controller=" .. tostring(Controller) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", Reason=" .. tostring(updateReason) .. ", MutatorType=" .. tostring(mutatorType) .. ", Strict=" .. tostring(strictMode))
    if not Controller or not hasAuthority or mutatorType ~= "function" then
        ugcprint("【ControllerExitGame+UpdatePlayerArchive】错误: 控制器、端侧或修改器无效")
        ugcprint("【ControllerExitGame+UpdatePlayerArchive】出口: updateSucceeded=false")
        LogArchiveWriteAfter(traceBatch, "not_attempted(invalid_controller)")
        return false, "控制器、端侧或修改器无效"
    end
    if strictMode then
        local archiveLoaded = Controller._PlayerArchiveLoaded == true -- 严格模式下必须已完成整档读档
        if not archiveLoaded then
            ugcprint("【ControllerExitGame+UpdatePlayerArchive】分支: 严格模式拒绝提交，玩家存档未加载, Reason=" .. tostring(updateReason))
            LogArchiveWriteAfter(traceBatch, "not_attempted(strict_archive_not_loaded)")
            return false, "严格模式：玩家存档未加载"
        end
    end
    -- 退出封口门禁放在 strict/nonstrict 共用处，位于 mutator 与实际写入之前；
    -- 普通业务更新（含快照与 GM 保存）不得在封口后改档，收尾推进只走 EnsureFinalTarget/AdvanceFrozenRecord。
    if Controller._ArchiveExitStarted == true then
        ugcprint("【ControllerExitGame+UpdatePlayerArchive】分支: 玩家已进入退出封口，拒绝普通存档更新, Reason=" .. tostring(updateReason))
        LogArchiveWriteAfter(traceBatch, "not_attempted(exit_started)")
        return false, "玩家已进入退出封口，拒绝普通存档更新"
    end

    local playerUID = UGCGameSystem.GetUIDByPlayerController(Controller) -- 当前在线存档所属玩家UID
    local uidKey = playerUID and tostring(playerUID) or nil -- 存档状态使用的UID字符串键
    -- 同 UID 冻结退出批次未确认交接前，strict/nonstrict 一律不得进行普通整档写。
    local pendingExitBatch = uidKey and PendingExitArchives[uidKey] or nil
    if pendingExitBatch then
        ugcprint("【ControllerExitGame+UpdatePlayerArchive】分支: 退出冻结批次未确认交接，拒绝普通整档写, Reason=" .. tostring(updateReason) .. ", Batch=" .. tostring(pendingExitBatch.BatchId))
        LogArchiveWriteAfter(traceBatch, "not_attempted(pending_exit_archive)")
        return false, "退出冻结批次未确认交接: " .. tostring(pendingExitBatch.BatchId)
    end
    -- 已接纳的在线/离线一次性操作未完成（未确认或未投影）前，普通整写会覆盖冻结 payload，一律拒绝。
    local unresolvedOperation = uidKey and ControllerExitGame.GetUnresolvedArchiveOperation(playerUID) or nil
    if unresolvedOperation ~= nil then
        ugcprint("【ControllerExitGame+UpdatePlayerArchive】分支: 已接纳操作未完成，拒绝普通整档写, Reason=" .. tostring(updateReason) .. ", OperationID=" .. tostring(unresolvedOperation.OperationID) .. ", State=" .. tostring(unresolvedOperation.State))
        LogArchiveWriteAfter(traceBatch, "not_attempted(unresolved_operation)")
        return false, "已接纳操作未完成: " .. tostring(unresolvedOperation.OperationID)
    end
    local currentState = uidKey and ArchiveSaveStates[uidKey] or nil -- 当前UID已有存档状态
    ugcprint("【ControllerExitGame+UpdatePlayerArchive】关键数据: UID=" .. tostring(playerUID) .. ", currentState=" .. tostring(currentState) .. ", Reason=" .. tostring(updateReason))
    if not playerUID or not uidKey then
        ugcprint("【ControllerExitGame+UpdatePlayerArchive】错误: 无法获取有效UID")
        ugcprint("【ControllerExitGame+UpdatePlayerArchive】出口: updateSucceeded=false")
        LogArchiveWriteAfter(traceBatch, "not_attempted(invalid_uid)")
        return false, "无法获取有效UID"
    elseif strictMode then
        local uidReady = NormalizeArchivePlayerUID(playerUID) -- 严格模式要求 UID 为可存档的有效值
        if not uidReady then
            ugcprint("【ControllerExitGame+UpdatePlayerArchive】错误: 严格模式拒绝提交，玩家UID无效, UID=" .. tostring(playerUID))
            LogArchiveWriteAfter(traceBatch, "not_attempted(strict_invalid_uid)")
            return false, "严格模式：玩家UID无效"
        end
    end
    if currentState ~= nil then
        ugcprint("【ControllerExitGame+UpdatePlayerArchive】分支: 当前存在存档操作，拒绝旧快照并发覆盖, state=" .. tostring(currentState))
        ugcprint("【ControllerExitGame+UpdatePlayerArchive】出口: updateSucceeded=false")
        LogArchiveWriteAfter(traceBatch, "not_attempted(busy:" .. tostring(currentState) .. ")")
        return false, "当前存在存档操作: " .. tostring(currentState)
    end

    ArchiveSaveStates[uidKey] = "Updating"
    local updateSucceeded = false -- 本次在线整表更新是否完成提交调用
    local failureReason = "未知失败" -- 本次在线整表更新失败原因
    local saveAttempted = false -- 是否真正调用了保存接口
    local saveApiResult = nil -- 保存接口返回值
    local skipReason = "not_reached" -- 未调用保存接口的原因
    local workOk, workError = pcall(function() -- 读取、字段修改与保存的保护执行结果
        local latestData, readCode, readContext = ControllerExitGame.ReadTrustedPlayerArchive(Controller, "UpdatePlayerArchive", {
            UID = playerUID,
            SessionToken = ExpLevelUp.GetSessionToken(Controller),
            LoginGeneration = Controller._PendingArchiveLoginGeneration,
        }) -- 可信读档结果、结果码与读取上下文
        if readCode == "TrustedArchive" and type(latestData) == "table" then
            -- reader 已返回独立深副本，mutation 不会改到接口缓存。
            if readContext and (readContext.Detail == "shape_normalized" or readContext.Detail == "confirmed_shape_normalized") then
                -- 归一化发生过：latestData 已是业务根表，本次写回提交的是扁平形态，不再保留外壳层级。
                -- 平台下次读可能再次套壳（PIE 实测未完成）；此处只如实记录，不擅自做未验证的存储层重包，
                -- 避免把「外壳层丢失」换成「双层嵌套」。
                ugcprint("【ControllerExitGame+UpdatePlayerArchive】警告: 本次读档为嵌套形态已归一化，写回提交扁平业务表, UID=" .. tostring(playerUID) .. ", Detail=" .. tostring(readContext.Detail))
            end
        elseif readCode == "UnverifiedBootstrap" and not strictMode then
            -- 无任何可信历史时的空读：保留既有新号兼容分支，但显式标记未验证，不得当作平台确证新号。
            -- 初始化时保留 PetData={}，避免普通字段更新把“非空但缺 PetData”的结构写成后续 reader 的损坏档。
            latestData = { PetData = {} }
            Controller._ArchiveBootstrapUnverified = true
            ugcprint("【ControllerExitGame+UpdatePlayerArchive】分支: 未知空读按未验证新号引导兼容处理, UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(updateReason) .. ", Detail=" .. tostring(readContext and readContext.Detail))
        else
            failureReason = "存档读取不可信，禁止以空表或旧快照整写: " .. tostring(readCode)
            skipReason = "archive_read_blocked:" .. tostring(readCode)
            ugcprint("【ControllerExitGame+UpdatePlayerArchive】错误: 存档读取不可信，拒绝整写, UID=" .. tostring(playerUID) .. ", Code=" .. tostring(readCode) .. ", Detail=" .. tostring(readContext and readContext.Detail) .. ", Strict=" .. tostring(strictMode))
            return
        end
        local mutateResult = mutator(latestData, playerUID) -- 业务字段修改器执行结果
        ugcprint("【ControllerExitGame+UpdatePlayerArchive】关键数据: UID=" .. tostring(playerUID) .. ", mutateResult=" .. tostring(mutateResult) .. ", Reason=" .. tostring(updateReason))
        if mutateResult == false then
            failureReason = "业务修改器拒绝提交"
            skipReason = "mutator_rejected"
            return
        end
        if readCode == "TrustedArchive" and type(latestData.PetData) ~= "table" then
            -- 已知旧档的 mutation 不得把关键结构改成 nil/非表；拒绝整次提交，保留平台原档。
            failureReason = "修改后关键结构无效，拒绝提交"
            skipReason = "mutated_payload_invalid"
            ugcprint("【ControllerExitGame+UpdatePlayerArchive】错误: 修改后 PetData 不是table，拒绝整写, UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(updateReason))
            return
        end
        local newBatchId = GenerateArchiveBatchId() -- 普通整档写的新批次 GUID
        if not SetArchiveCommitBatch(latestData, newBatchId) then
            -- 不能把平台旧档继承的批次当作本次普通写的新批；移除后再提交。
            latestData.ArchiveCommit = nil
            ugcprint("【ControllerExitGame+UpdatePlayerArchive】错误: 批次GUID不可用，已移除继承的 ArchiveCommit，本次提交不带旧批次, Reason=" .. tostring(updateReason))
        end
        LogArchiveWriteBefore(traceBatch, "UpdatePlayerArchive", updateReason, latestData.PetData)
        saveAttempted = true
        local previousFence = Controller._PetArchiveFence
        Controller._PetArchiveFence = newBatchId
        saveApiResult = UGCPlayerStateSystem.SavePlayerArchiveData(playerUID, latestData) -- 最新整表的保存接口调用结果
        if saveApiResult == false then Controller._PetArchiveFence = previousFence end
        ugcprint("【ControllerExitGame+UpdatePlayerArchive】提交结果: UID=" .. tostring(playerUID) .. ", SavePlayerArchiveDataResult=" .. tostring(saveApiResult) .. ", Reason=" .. tostring(updateReason))
        if saveApiResult == false then
            failureReason = "SavePlayerArchiveData明确返回false"
        else
            Controller._LastCommittedArchive = DeepCopyArchiveValue(latestData)
            updateSucceeded = true
            failureReason = ""
        end
    end)
    if not workOk then
        failureReason = tostring(workError)
        ugcprint("【ControllerExitGame+UpdatePlayerArchive】错误: " .. tostring(workError))
    end
    ArchiveSaveStates[uidKey] = nil
    LogArchiveWriteAfter(traceBatch, FormatArchiveApiOutcome(saveAttempted, workOk, saveApiResult, workError, skipReason))
    ugcprint("【ControllerExitGame+UpdatePlayerArchive】出口: updateSucceeded=" .. tostring(updateSucceeded) .. ", failureReason=" .. tostring(failureReason) .. ", UID=" .. tostring(playerUID))
    return updateSucceeded, failureReason
end

--- 安全读取宠物运行时属性，读取失败时使用结构体中的旧值。
--- @param owner userdata 属性持有者
--- @param attrName string 属性名
--- @param defaultValue number 默认值
--- @return number 属性值
function ControllerExitGame.GetAttrSafe(owner, attrName, defaultValue)
    --[[ output log disabled ]]
    local fallbackValue = tonumber(defaultValue) or 0 -- 属性读取失败时使用的默认数值
    --[[ output log disabled ]]
    if owner and attrName then
        --[[ output log disabled ]]
        local readOk, valueOrError = pcall(function() -- 属性读取执行结果及属性值或错误信息
            if UE.IsValid(owner) then
                --[[ output log disabled ]]
                return UGCAttributeSystem.GetGameAttributeValue(owner, attrName)
            else
                --[[ output log disabled ]]
                return nil
            end
        end)
        if readOk and valueOrError ~= nil then
            local attributeValue = tonumber(valueOrError) or fallbackValue -- 转换后的宠物属性值
            --[[ output log disabled ]]
            --[[ output log disabled ]]
            return attributeValue
        elseif not readOk then
            ugcprint("【ControllerExitGame+GetAttrSafe】错误: " .. tostring(valueOrError))
        else
            --[[ output log disabled ]]
        end
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    return fallbackValue
end

--- 从 WarehouseData 只读查找宠物的 UI3D、最新名称与纹理路径，不删除任何运行时数据。
--- @param Controller userdata 玩家控制器
--- @param PetActorRef userdata|nil 宠物 Actor
--- @return any UI3D 数据
--- @return string 仓库宠物名称
--- @return string 仓库宠物纹理路径
local function FindWarehousePetData(Controller, PetActorRef)
    --[[ output log disabled ]]
    local ui3dValue = "" -- 当前宠物的 3D UI 资源标识
    local warehouseName = "" -- 当前宠物在仓库中的最新名称
    local warehouseTexturePath = "" -- 当前宠物在仓库中的最新纹理路径
    --[[ output log disabled ]]
    if Controller and Controller.WarehouseData then
        --[[ output log disabled ]]
        for warehouseIndex = 1, #Controller.WarehouseData do
            local warehouseItem = Controller.WarehouseData[warehouseIndex] -- 当前遍历的仓库宠物记录
            if warehouseItem and warehouseItem.PetActor == PetActorRef then
                ui3dValue = warehouseItem.UI3D or ""
                warehouseName = warehouseItem.Name or ""
                warehouseTexturePath = warehouseItem.TexturePath or ""
                --[[ output log disabled ]]
                break
            else
                --[[ output log disabled ]]
            end
        end
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return ui3dValue, warehouseName, warehouseTexturePath
end

--- 将 Controller 中的宠物、称号、金币商城和首次领养数据合并到完整存档表，不写档且不破坏运行时数据。
--- @param PlayerData table 完整玩家存档表
--- @param Controller userdata 玩家控制器
--- @return boolean 是否合并成功
--- @return table 合并后的存档表
--- 构建当前控制器宠物数据的纯 Lua 存档快照（含防丢守卫）。
--- 从 MergeControllerData 抽出的共用实现：最终存档与补偿等需要「宠物数据与账本同次提交」的业务
--- 必须复用本函数，避免各自复制一份宠物序列化算法导致字段漂移。
--- @param Controller userdata 玩家控制器
--- @param archivedPetList table|nil 存档中既有的宠物记录（用于运行时缺失时按路径补回）
--- @return table PetDataSave 即将写入存档的宠物纯 Lua 数据数组
function ControllerExitGame.BuildPetDataSnapshot(Controller, archivedPetList)
    local PetDataStrct = Controller and Controller.PetDataStrct or nil -- 控制器持有的宠物结构数组
    local archiveLoaded = Controller and Controller._PlayerArchiveLoaded == true -- 本轮宠物读档是否已成功完成
    local originSnapshot = Controller and Controller._LoadedPetDataSnapshot or nil -- 本会话读档时保存的原始 PetData 独立副本
    local archivedPetData = type(archivedPetList) == "table" and archivedPetList or originSnapshot or {} -- 本次合并前读取到的旧宠物存档
    if type(archivedPetData) ~= "table" then
        archivedPetData = {}
    end
    local favorites = Controller and Controller._WarehouseFavoriteByEntry -- 只用同一会话权威条目取值，允许 false。
    if not PetDataStrct then
        if next(archivedPetData) ~= nil or (type(originSnapshot) == "table" and next(originSnapshot) ~= nil) then
            return nil, false, "ambiguous_pet_origin:missing_runtime_records"
        end
        if archiveLoaded and favorites then
            ugcprint("【ControllerExitGame+BuildPetDataSnapshot】错误: 宠物数组缺失，拒绝以空表覆盖心爱记录")
            return nil, false, "missing_pet_array"
        end
        return {}, true, nil
    end

    --- 按记录构建单只宠物存档项；等级/经验/上限只取权威条目，扩展字段优先运行时记录。
    --- @param srcItem table|nil 运行时宠物记录
    --- @param archivedPetItem table|nil 对应原始槽旧记录
    --- @param authEntry table|nil 权威条目
    --- @return table|nil 宠物存档项
    --- @return string|nil 失败原因
    local function BuildPetItem(srcItem, archivedPetItem, authEntry)
        local PetActorRef = srcItem and srcItem.PetActor or nil
        local fallback = type(archivedPetItem) == "table" and archivedPetItem or {}
        local locSource = (srcItem and srcItem.Location) or fallback.Location
        local locX = locSource and (locSource.X or 0) or 0 -- 宠物位置 X 坐标
        local locY = locSource and (locSource.Y or 0) or 0 -- 宠物位置 Y 坐标
        local locZ = locSource and (locSource.Z or 0) or 0 -- 宠物位置 Z 坐标
        local ui3dValue, warehouseName, warehouseTexturePath = FindWarehousePetData(Controller, PetActorRef)
        local petName = warehouseName ~= "" and warehouseName or ((srcItem and srcItem.Name) or fallback.Name or "")
        local petTexturePath = warehouseTexturePath ~= "" and warehouseTexturePath or ((srcItem and srcItem.TexturePath) or fallback.TexturePath or "")
        local runtimeMeta = PetActorRef and Phase2ArchiveHelper.GetPetRuntimeMeta(Controller, PetActorRef) or nil
        local isSrcLuaTable = type(srcItem) == "table"
        local resolvedStarLevel = (runtimeMeta and runtimeMeta.StarLevel)
            or (isSrcLuaTable and srcItem.StarLevel)
            or fallback.StarLevel
            or 0
        local resolvedRebirthLevel = (runtimeMeta and runtimeMeta.RebirthLevel)
            or (isSrcLuaTable and srcItem.RebirthLevel)
            or fallback.RebirthLevel
            or 0
        -- 明确取消的 false 不可回退为旧档 true。仅同一进度条目的原始档案可作兜底。
        local isFavorite = fallback.IsFavorite == true
        if favorites and type(favorites[authEntry]) == "boolean" then
            isFavorite = favorites[authEntry]
        elseif runtimeMeta and type(runtimeMeta.IsFavorite) == "boolean" then
            isFavorite = runtimeMeta.IsFavorite
        elseif isSrcLuaTable and type(srcItem.IsFavorite) == "boolean" then
            isFavorite = srcItem.IsFavorite
        end
        local PetItem = { -- 当前宠物的纯 Lua 存档数据
            IsFavorite = isFavorite or nil, -- 未标记的旧档保持缺省
            Location = { X = locX, Y = locY, Z = locZ },
            Path = (srcItem and srcItem.Path) or (runtimeMeta and runtimeMeta.Path) or fallback.Path or "",
            Name = petName,
            TexturePath = petTexturePath,
            Hunger = (srcItem and srcItem.Hunger) or fallback.Hunger or 100,
            Cleanliness = (srcItem and srcItem.Cleanliness) or fallback.Cleanliness or 100,
            Mood = (srcItem and srcItem.Mood) or fallback.Mood or 100,
            HP = (srcItem and srcItem.HP) or fallback.HP or 100,
            Level = math.max(1, math.floor(tonumber((srcItem and srcItem.Level) or fallback.Level) or 1)),
            Experience = (srcItem and srcItem.Experience) or fallback.Experience or 0,
            Size = (srcItem and srcItem.Size) or fallback.Size or 1,
            Reducing = (srcItem and srcItem.Reducing) or fallback.Reducing or 0,
            EXPMax = (srcItem and srcItem.EXPMax) or fallback.EXPMax or 100,
            Canwork = (srcItem and srcItem.Canwork) or fallback.Canwork or 1,
            Behavior = (srcItem and srcItem.Behavior) or fallback.Behavior or 1,
            WorkCount = (srcItem and srcItem.WorkCount) or fallback.WorkCount or 0,
            NameCount = (srcItem and srcItem.NameCount) or fallback.NameCount or 0,
            NewWorkAreaId = (isSrcLuaTable and srcItem.NewWorkAreaId) or fallback.NewWorkAreaId,
            BaseWorkGold = (srcItem and srcItem.BaseWorkGold) or fallback.BaseWorkGold or 10,
            BaseWorkExp = (srcItem and srcItem.BaseWorkExp) or fallback.BaseWorkExp or 10,
            IsSupremeArea = (srcItem and srcItem.IsSupremeArea) or fallback.IsSupremeArea or 0,
            WorkingLevel = (srcItem and srcItem.WorkingLevel) or fallback.WorkingLevel or 1,
            GoldRate = (srcItem and srcItem.GoldRate) or fallback.GoldRate or 1.0,
            ExpRate = (srcItem and srcItem.ExpRate) or fallback.ExpRate or 1.0,
            WorkPerfectTime = (srcItem and srcItem.WorkPerfectTime) or fallback.WorkPerfectTime or 0,
            CharmValue = (srcItem and srcItem.CharmValue) or fallback.CharmValue or 0,
            UI3D = ui3dValue,
            StarLevel = math.max(0, math.min(5, math.floor(tonumber(resolvedStarLevel) or 0))),
            RebirthLevel = math.max(0, math.floor(tonumber(resolvedRebirthLevel) or 0)),
        }
        if not isFavorite and (fallback.IsFavorite ~= nil or (favorites and favorites[authEntry] ~= nil)) then
            PetItem.IsFavorite = false -- 显式取消不能被旧值恢复。
        end
        local resolvedPetKey = (runtimeMeta and runtimeMeta.PetKey) or (isSrcLuaTable and srcItem.PetKey) or fallback.PetKey
        if not resolvedPetKey and PetActorRef then
            pcall(function()
                resolvedPetKey = PetActorRef.PetKey
            end)
        end
        if type(resolvedPetKey) == "string" and resolvedPetKey ~= "" then
            PetItem.PetKey = resolvedPetKey
        end
        if authEntry then
            PetItem.Level = math.max(1, math.floor(tonumber(authEntry.Level) or 1))
            PetItem.Experience = tonumber(authEntry.Experience) or 0
            PetItem.EXPMax = tonumber(authEntry.ExpMax) or PetItem.EXPMax
        elseif archiveLoaded then
            -- 读档完成但没有来源可证明的权威条目：拒绝猜测，整次提交失败。
            return nil, "missing_authority:" .. tostring((srcItem and srcItem.Path) or fallback.Path or "")
        end
        if PetActorRef then
            PetItem.Hunger = ControllerExitGame.GetAttrSafe(PetActorRef, "Hunger", PetItem.Hunger)
            PetItem.Cleanliness = ControllerExitGame.GetAttrSafe(PetActorRef, "Cleanliness", PetItem.Cleanliness)
            PetItem.Mood = ControllerExitGame.GetAttrSafe(PetActorRef, "Mood", PetItem.Mood)
            PetItem.HP = ControllerExitGame.GetAttrSafe(PetActorRef, "HP", PetItem.HP)
            PetItem.Size = ControllerExitGame.GetAttrSafe(PetActorRef, "Size", PetItem.Size)
            PetItem.Reducing = ControllerExitGame.GetAttrSafe(PetActorRef, "Reducing", PetItem.Reducing)
            if authEntry then
                PetItem.Reducing = require("Script.Common.Utils.PetProgressionCalc").ResolveReducing(authEntry.Level, PetItem.Size, PetItem.Reducing)
            end
            PetItem.Canwork = ControllerExitGame.GetAttrSafe(PetActorRef, "Canwork", PetItem.Canwork)
            PetItem.Behavior = ControllerExitGame.GetAttrSafe(PetActorRef, "Behavior", PetItem.Behavior)
            PetItem.WorkCount = ControllerExitGame.GetAttrSafe(PetActorRef, "WorkCount", PetItem.WorkCount)
            PetItem.WorkPerfectTime = ControllerExitGame.GetAttrSafe(PetActorRef, "WorkPerfectCard", PetItem.WorkPerfectTime)
            PetItem.CharmValue = ControllerExitGame.GetAttrSafe(PetActorRef, "CharmValue", PetItem.CharmValue)
            PetItem.NewWorkAreaId = PetActorRef.NewWorkAreaId
            PetItem.BaseWorkGold = ControllerExitGame.GetAttrSafe(PetActorRef, "BaseWorkGold", PetItem.BaseWorkGold)
            PetItem.BaseWorkExp = ControllerExitGame.GetAttrSafe(PetActorRef, "BaseWorkExp", PetItem.BaseWorkExp)
            PetItem.IsSupremeArea = ControllerExitGame.GetAttrSafe(PetActorRef, "IsSupremeArea", PetItem.IsSupremeArea)
            PetItem.WorkingLevel = ControllerExitGame.GetAttrSafe(PetActorRef, "WorkingLevel", PetItem.WorkingLevel)
            PetItem.GoldRate = ControllerExitGame.GetAttrSafe(PetActorRef, "GoldRate", PetItem.GoldRate)
            PetItem.ExpRate = ControllerExitGame.GetAttrSafe(PetActorRef, "ExpRate", PetItem.ExpRate)
            PetItem.NameCount = ControllerExitGame.GetAttrSafe(PetActorRef, "NameCount", PetItem.NameCount)
        end
        -- 只有本期权威来源槽才能继承历史扩展；未认证的运行时顺序不能移植别只宠物的进度。
        if not (authEntry and authEntry.OriginIndex) and (fallback.PetExtra ~= nil or PetPersist.ReadRebirth(fallback) > 0) then
            return nil, "unverified_pet_extra_origin"
        end
        local boundActor = authEntry and authEntry.Actor or PetActorRef
        if (boundActor and PetActorRef and boundActor ~= PetActorRef)
            or not PetPersist.ProjectRow(PetItem, fallback, boundActor, authEntry) then
            return nil, "pet_extra_identity_or_shape_mismatch"
        end
        -- 权威槽的扩展数据照原样保留；PetPersist 已处理会被主动清除的扩展字段。
        for key,v in pairs(fallback) do
            if PetItem[key] == nil and key ~= "PetExtra" and key ~= "NewWorkAreaId" then
                PetItem[key] = DeepCopyArchiveValue(v)
            end
        end
        return PetItem, nil
    end

    local entries = ExpLevelUp.GetProgressEntries and ExpLevelUp.GetProgressEntries(Controller) or nil -- 本会话全部权威条目
    local entryByOrigin = {} -- [OriginIndex] = 权威条目
    local entryByActor = {} -- [Actor] = 权威条目
    local sessionEntries = {} -- 本会话新增宠物条目
    local runtimeRecordIndex = {} -- [运行时记录] = 未读档分支实际写入 PetDataSave 的下标，供追加循环去重
    local maxOrigin = #archivedPetData -- 原始槽最大下标
    if entries then
        for entryIndex = 1, #entries do
            local entry = entries[entryIndex]
            if entry then
                local origin = tonumber(entry.OriginIndex)
                if origin ~= nil then
                    if origin < 1 or entryByOrigin[origin] ~= nil then
                        return nil, false, "ambiguous_pet_origin:duplicate_origin:" .. tostring(origin)
                    end
                    entryByOrigin[origin] = entry
                    if origin > maxOrigin then
                        maxOrigin = origin
                    end
                else
                    sessionEntries[#sessionEntries + 1] = entry
                end
                if entry.Actor ~= nil then
                    entryByActor[entry.Actor] = entry
                end
            end
        end
    end

    local PetDataSave = {} -- 即将写入存档的宠物纯 Lua 数据数组
    if archiveLoaded then
        if type(originSnapshot) ~= "table" then
            return nil, false, "ambiguous_pet_origin:missing_origin_snapshot"
        end
        -- 运行时数组只做完整性校验：每项必须能通过 Actor 或记录值关联到权威条目，
        -- 不允许用当前下标或 Path 顺序猜个体。
        for slot = 1, #PetDataStrct do
            local item = PetDataStrct[slot]
            if item then
                local mappedEntry = item.PetActor and entryByActor[item.PetActor] or nil
                if not mappedEntry and entries then
                    for entryIndex = 1, #entries do
                        if entries[entryIndex].Record == item then
                            mappedEntry = entries[entryIndex]
                            break
                        end
                    end
                end
                if not mappedEntry and entries then
                    for entryIndex = 1, #entries do
                        local candidate = entries[entryIndex]
                        if candidate.Slot == slot and candidate.Actor == nil then
                            mappedEntry = candidate
                            break
                        end
                    end
                end
                if not mappedEntry then
                    return nil, false, "ambiguous_pet_origin:unmapped_runtime_slot:" .. tostring(slot)
                end
            end
        end
        for origin = 1, maxOrigin do
            local entry = entryByOrigin[origin]
            local archivedItem = originSnapshot[origin] or archivedPetData[origin]
            -- 本局内其他可信保存可能已补充扩展字段；旧快照不能把这些字段覆盖掉。
            local latest = archivedPetData[origin]
            if type(latest) == "table" and type(archivedItem) == "table" and latest ~= archivedItem
                and (latest.PetExtra ~= nil or PetPersist.ReadRebirth(latest) > PetPersist.ReadRebirth(archivedItem)) then
                if (latest.PetKey and archivedItem.PetKey and latest.PetKey ~= archivedItem.PetKey)
                    or (latest.Path and archivedItem.Path and latest.Path ~= archivedItem.Path) then
                    return nil, false, "ambiguous_pet_origin:changed_pet_extra:" .. tostring(origin)
                end
                local high = math.max(PetPersist.ReadRebirth(latest), PetPersist.ReadRebirth(archivedItem))
                archivedItem = DeepCopyArchiveValue(archivedItem)
                if latest.PetExtra ~= nil then
                    if type(archivedItem.PetExtra) == "table" and type(latest.PetExtra) == "table" then
                        for k,v in pairs(latest.PetExtra) do archivedItem.PetExtra[k] = DeepCopyArchiveValue(v) end
                    elseif archivedItem.PetExtra == nil then
                        archivedItem.PetExtra = DeepCopyArchiveValue(latest.PetExtra)
                    elseif not ArchiveValueEquals(latest.PetExtra, archivedItem.PetExtra) then
                        return nil, false, "ambiguous_pet_origin:unknown_pet_extra:" .. tostring(origin)
                    end
                end
                if high > PetPersist.ReadRebirth(archivedItem) then archivedItem.RebirthLevel = high end
            end
            if entry and entry.Record then
                local petItem, buildError = BuildPetItem(entry.Record, archivedItem, entry)
                if not petItem then
                    return nil, false, "ambiguous_pet_origin:" .. tostring(buildError)
                end
                if #PetDataSave + 1 ~= origin then return nil, false, "ambiguous_pet_origin:gap" end
                PetDataSave[#PetDataSave + 1] = petItem
            elseif archivedItem then
                -- 数组缺项：保留对应原始槽记录；权威条目存在时只覆盖等级/经验/上限。
                local preserved = DeepCopyArchiveValue(archivedItem)
                if entry then
                    if favorites and type(favorites[entry]) == "boolean" then
                        preserved.IsFavorite = favorites[entry]
                    end
                    preserved.Level = math.max(1, math.floor(tonumber(entry.Level) or 1))
                    preserved.Experience = tonumber(entry.Experience) or 0
                    preserved.EXPMax = tonumber(entry.ExpMax) or preserved.EXPMax
                    if not PetPersist.ProjectRow(preserved, archivedItem, entry.Actor, entry) then
                        return nil, false, "ambiguous_pet_origin:pet_extra:" .. tostring(origin)
                    end
                end
                PetDataSave[#PetDataSave + 1] = preserved
            end
        end
    else
        -- 未完成读档（新号/首次保存）：按运行时数组顺序输出，权威条目按 Actor 或槽位取值。
        for slot = 1, #PetDataStrct do
            local item = PetDataStrct[slot]
            if item then
                local entry = (item.PetActor and entryByActor[item.PetActor]) or nil
                if not entry then
                    local authLevel, authExperience, authExpMax, authBound = ExpLevelUp.GetSnapshotBySlot(Controller, slot)
                    if authBound then
                        entry = { Level = authLevel, Experience = authExperience, ExpMax = authExpMax }
                    end
                end
                local petItem, buildError = BuildPetItem(item, archivedPetData[slot], entry)
                if not petItem then
                    return nil, false, "ambiguous_pet_origin:" .. tostring(buildError)
                end
                PetDataSave[#PetDataSave + 1] = petItem
                if entry ~= nil and entry.Record ~= nil then
                    -- 用权威条目对象本身作键（item 是 userdata 句柄，与 sessionEntries 中的 entry 不是同一对象）。
                    runtimeRecordIndex[entry] = #PetDataSave -- 记录真实下标，供追加循环去重
                end
            end
        end
    end
    -- 新宠按固定登记序稳定追加；追加后回写真实存档下标，
    -- 下一轮快照会按 OriginIndex 命中权威条目，不再重复追加（此前不回写导致每次快照净增重复槽）。
    table.sort(sessionEntries, function(left, right)
        return (tonumber(left.RegistrationOrder) or 0) < (tonumber(right.RegistrationOrder) or 0)
    end)
    for entryIndex = 1, #sessionEntries do
        local entry = sessionEntries[entryIndex]
        if not entry.Record then
            return nil, false, "ambiguous_pet_origin:session_entry_without_record:" .. tostring(entry.RegistrationOrder)
        end
        local writtenIndex = (not archiveLoaded) and runtimeRecordIndex[entry] or nil -- 未读档分支是否已输出过该条目
        if writtenIndex ~= nil then
            -- 未读档分支已随 PetDataStrct 输出：只回写来源槽，禁止同轮重复追加。
            entry.OriginIndex = writtenIndex
            entry.SessionAdded = false
        else
            local petItem, buildError = BuildPetItem(entry.Record, nil, entry)
            if not petItem then
                return nil, false, "ambiguous_pet_origin:" .. tostring(buildError)
            end
            PetDataSave[#PetDataSave + 1] = petItem
            entry.OriginIndex = #PetDataSave -- 回写追加后的真实存档下标
            entry.SessionAdded = false
        end
    end
    return PetDataSave, true, nil
end

local function MergeControllerData(PlayerData, Controller)
    --[[ output log disabled ]]
    local mergedData = PlayerData or {} -- 统一最终存档使用的完整数据表
    local archivedPetList = type(mergedData["PetData"]) == "table" and mergedData["PetData"] or {} -- 本次覆盖前存档中的宠物记录
    local petSnapshot, petSnapshotOk, petSnapshotReason = ControllerExitGame.BuildPetDataSnapshot(Controller, archivedPetList) -- 宠物快照与构建结果
    if not petSnapshotOk then
        ugcprint("【ControllerExitGame+MergeControllerData】错误: 宠物快照构建失败，不提交存档, Reason=" .. tostring(petSnapshotReason))
        return false, nil, "宠物快照构建失败: " .. tostring(petSnapshotReason or "unknown")
    end
    mergedData["PetData"] = petSnapshot

    local chenHaoData = DeepCopyArchiveValue(mergedData.ChenHaoShuJu or {}) -- 称号与相关解锁状态的纯 Lua 数据
    if Controller.ChenHaoShuJu then
        --[[ output log disabled ]]
        chenHaoData.YueKa = Controller.ChenHaoShuJu.YueKa == true
        chenHaoData.PaiHangBan = false -- 排行榜称号是当前榜单动态资格，不写入永久存档。
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
        chenHaoData.YueKa = false
        chenHaoData.PaiHangBan = false
    end
    -- 同步写入图鉴/二期预留称号布尔键到纯 Lua 存档表（不写入 UE UScriptStruct，防止字段缺失报错）
    local phase2State = Controller and Controller._Phase2State or nil
    local dexTitles = phase2State and phase2State.PetDexUnlocked and phase2State.PetDexUnlocked.titles or nil
    if type(dexTitles) == "table" then
        for titleKey, unlocked in pairs(dexTitles) do
            if unlocked == true and titleKey ~= "YueKa" and titleKey ~= "PaiHangBan" then
                chenHaoData[tostring(titleKey)] = true
            end
        end
    end
    mergedData["ChenHaoShuJu"] = chenHaoData

    local coinShopData = {} -- 金币商城限购状态纯 Lua 数据
    if Controller.CoinShop then
        --[[ output log disabled ]]
        coinShopData.CWJJB = Controller.CoinShop.CWJJB or 0
        coinShopData.CWQLK = Controller.CoinShop.CWQLK or 0
        coinShopData.DJJYK = Controller.CoinShop.DJJYK or 0
    else
        --[[ output log disabled ]]
        coinShopData.CWJJB = 0
        coinShopData.CWQLK = 0
        coinShopData.DJJYK = 0
    end
    mergedData["CoinShop"] = coinShopData

    local offlineIncomeData = type(mergedData.OfflineIncome) == "table" and mergedData.OfflineIncome or {} -- 按签到模板风格保存离线收益时间，保留已有扩展字段
    local playerAttributes = type(mergedData.PlayerAttributes) == "table" and mergedData.PlayerAttributes or {} -- 统一存档中的玩家属性快照
    local playerExitTime = tonumber(playerAttributes.ExitTime) -- 玩家属性表中的退出时间戳
    local archivedExitTime = tonumber(offlineIncomeData.ExitTime) -- 顶层离线收益表中的旧退出时间戳
    if playerExitTime and playerExitTime > 0 then
        offlineIncomeData.ExitTime = playerExitTime
        --[[ output log disabled ]]
    elseif archivedExitTime and archivedExitTime > 0 then
        offlineIncomeData.ExitTime = archivedExitTime
        --[[ output log disabled ]]
    else
        offlineIncomeData.ExitTime = 0
        --[[ output log disabled ]]
    end
    local playerOfflineIncomeTime = tonumber(playerAttributes.OfflineIncomeTime) -- 玩家属性表中的离线收益时长
    local archivedOfflineIncomeTime = tonumber(offlineIncomeData.OfflineIncomeTime) -- 顶层离线收益表中的旧时长
    if playerOfflineIncomeTime and playerOfflineIncomeTime >= 0 then
        offlineIncomeData.OfflineIncomeTime = playerOfflineIncomeTime
    elseif archivedOfflineIncomeTime and archivedOfflineIncomeTime >= 0 then
        offlineIncomeData.OfflineIncomeTime = archivedOfflineIncomeTime
    else
        offlineIncomeData.OfflineIncomeTime = 0
    end
    mergedData["OfflineIncome"] = offlineIncomeData
    --[[ output log disabled ]]

    local oasisPetPurchaseFlags = tonumber(Controller._oasisPetPurchaseFlags) or tonumber(mergedData.OasisPetPurchaseFlags) or 0 -- 三只绿洲币宠物的永久购买标记位
    mergedData["OasisPetPurchaseFlags"] = oasisPetPurchaseFlags
    --[[ output log disabled ]]

    local firstAdoptPetValue = Controller.FirstAdoptPet -- 首次领养宠物标记
    local tutorialRewardState = NewPlayerTutorialRewardState.Normalize(Controller._NewPlayerTutorialRewardState) -- 运行态中的教程奖励状态
    if tutorialRewardState then
        -- 新状态只会在首次宠物确认登记后创建；存在即说明首次领养已完成。
        firstAdoptPetValue = false
    end
    if firstAdoptPetValue == nil then
        firstAdoptPetValue = true
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    mergedData["FirstAdoptPet"] = firstAdoptPetValue
    if tutorialRewardState then
        mergedData["NewPlayerTutorialState"] = tutorialRewardState
    else
        -- 运行态没有新状态时保留存档原值，绝不把旧档推断成已完成教程。
        local archivedTutorialState = NewPlayerTutorialRewardState.Normalize(mergedData["NewPlayerTutorialState"])
        if archivedTutorialState then
            mergedData["NewPlayerTutorialState"] = archivedTutorialState
        end
    end
    Phase2ArchiveHelper.MergeIntoArchive(mergedData, Controller)
    -- 被动称号随对应宠物进度一起提交，既不抢先写称号也不覆盖读回的新键。
    local titles = require("Script.Common.Utils.TitleSystem")
    titles.StagePendingArchiveTitles(mergedData, Controller)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return true, mergedData
end

-- 输入是独立可信整档。保留退出时间和未知字段；Gold 与余量来自同一代运行态。
function ControllerExitGame.BuildPetActionSnapshot(data, pc, pawn, uid)
    if not pc._PlayerArchiveLoaded or type(pc._Phase2State) ~= "table" then return false,"NotLoaded" end
    if not PlayerExitGame.MergePlayerAttributesWithoutExit(data,pawn,uid,"PetAction") then return false,"Attributes" end
    local gold = PlayerExitGame.TryGetAttr(pawn,"Gold")
    local cache = PlayerExitGame.GetCachedPlayerAttributes(uid)
    if not IsFiniteNumber(gold) or gold < 0 then return false,"InvalidGold" end
    data.PlayerAttributes.Gold = gold
    data.PlayerAttributes.EntryGoldResidual = (cache and cache.EntryGoldResidual)
        or data.PlayerAttributes.EntryGoldResidual or 0
    local ok, _, why = MergeControllerData(data, pc)
    if not ok then return false, why end
    if not require("Script.Common.Utils.BackpackArchiveHelper").MergeBackpackIntoArchive(data,pawn,uid,"PetAction") then
        return false,"Backpack"
    end
    return true
end

--- 去重收集控制器名下的全部宠物 Actor，供玩家退出时统一销毁。
--- @param Controller userdata 玩家控制器
--- @return table petActors 去重后的宠物 Actor 列表
local function CollectControllerPetActors(Controller)
    local petActors = {} -- 去重后的宠物 Actor 列表
    local seenActors = {} -- 已收集 Actor 的字符串键，避免同一宠物被多张表重复收集

    --- 收集单个宠物 Actor，空值或重复项直接跳过。
    --- @param petActor AActor|nil 待收集的宠物 Actor
    --- @return nil 无返回值
    local function CollectPetActor(petActor)
        if not petActor then
            return
        end
        local actorKey = tostring(petActor) -- 当前宠物 Actor 的去重键
        if seenActors[actorKey] then
            return
        end
        seenActors[actorKey] = true
        petActors[#petActors + 1] = petActor
    end

    if Controller.PetDataArr then
        for petIndex = 1, #Controller.PetDataArr do
            CollectPetActor(Controller.PetDataArr[petIndex])
        end
    end
    if Controller.PetDataStrct then
        for petIndex = 1, #Controller.PetDataStrct do
            local petItem = Controller.PetDataStrct[petIndex] -- 当前宠物存档结构记录
            CollectPetActor(petItem and petItem.PetActor or nil)
        end
    end
    if Controller.WarehouseData then
        for warehouseIndex = 1, #Controller.WarehouseData do
            local warehouseItem = Controller.WarehouseData[warehouseIndex] -- 当前仓库宠物记录
            CollectPetActor(warehouseItem and warehouseItem.PetActor or nil)
        end
    end
    CollectPetActor(Controller._currentPetActor)
    CollectPetActor(Controller._ActiveCarePetActor)
    CollectPetActor(Controller._AreaCarePetActor)
    return petActors
end

--- 清空控制器上的宠物数组，避免销毁后仍保留失效 Actor 引用。
--- @param arrayValue table|userdata|nil 待清空的宠物数组
--- @param arrayName string 日志中使用的数组名称
--- @return boolean 是否清空成功
local function ClearPetArray(arrayValue, arrayName)
    if not arrayValue then
        return true
    end
    local clearSucceeded = true -- 当前数组是否完整清空
    while #arrayValue > 0 do
        local removeOk, removeError = pcall(function() -- 当前首项移除结果与错误信息
            if arrayValue.RemoveAt then
                arrayValue:RemoveAt(1)
            else
                table.remove(arrayValue, 1)
            end
        end)
        if removeOk then
            -- 继续清理下一项
        else
            clearSucceeded = false
            ugcprint("【ControllerExitGame+ClearPetArray】错误: 宠物数组清理失败, arrayName=" .. tostring(arrayName) .. ", Error=" .. tostring(removeError))
            break
        end
    end
    return clearSucceeded
end

--- 服务端销毁指定玩家名下的全部宠物 Actor。
--- 宠物是以玩家控制器/玩家状态为上下文生成的独立复制 Actor，玩家 Pawn 销毁不会带它们一起消失；
--- 必须在服务端显式销毁，客户端才会同步移除，避免玩家退出后其他玩家仍能看到残留宠物。
--- 调用时机必须晚于最终存档：存档合并会读取宠物 Actor 上的实时属性。
--- @param Controller userdata 玩家控制器
--- @param Reason string 销毁原因，仅用于日志
--- @return boolean 是否全部销毁成功
--- @return number destroyedCount 实际销毁数量
function ControllerExitGame.DestroyPlayerPets(Controller, Reason)
    local destroyReason = tostring(Reason or "Unknown") -- 本次宠物销毁原因
    local releaseToken = ExpLevelUp.GetSessionToken(Controller) -- 本代 session token：旧 session 迟到销毁不得释放新代进度
    local hasAuthority = Controller and Controller:HasAuthority() or false -- 当前控制器是否位于服务端权威端
    if not hasAuthority then
        ugcprint("【ControllerExitGame+DestroyPlayerPets】分支: 非服务端或控制器无效，跳过宠物销毁, Reason=" .. destroyReason)
        return false, 0
    end

    local petActors = CollectControllerPetActors(Controller) -- 本轮待销毁的去重宠物 Actor
    local destroyedCount = 0 -- 成功销毁的宠物数量
    local failedCount = 0 -- 销毁失败的宠物数量
    if #petActors > 0 then
        local cleanSlotOk, cleanSlotError = pcall(function() -- 清洗位回收保护执行结果与错误信息
            local CleanPetSlotManager = require("Script.Common.Utils.CleanPetSlotManager") -- 清洗位占用管理模块
            CleanPetSlotManager.ReleaseByController(Controller, "DestroyPlayerPets:" .. destroyReason)
        end)
        if not cleanSlotOk then
            ugcprint("【ControllerExitGame+DestroyPlayerPets】错误: 清洗位回收失败, Error=" .. tostring(cleanSlotError) .. ", Reason=" .. destroyReason)
        end
        for petIndex = 1, #petActors do
            local petActor = petActors[petIndex] -- 当前待销毁的宠物 Actor
            local destroyOk, destroyError = pcall(function() -- 当前宠物 Actor 销毁结果与错误信息
                UGCActorComponentUtility.DestroyActor(petActor)
            end)
            if destroyOk then
                destroyedCount = destroyedCount + 1
            else
                failedCount = failedCount + 1
                ugcprint("【ControllerExitGame+DestroyPlayerPets】错误: 宠物销毁失败, Pet=" .. tostring(petActor) .. ", Error=" .. tostring(destroyError) .. ", Reason=" .. destroyReason)
            end
        end
    end

    -- 销毁完成后清理运行时 Actor 引用，防止控制器后续流程再访问已销毁的宠物。
    -- PetDataStrct 必须保留：最终存档若首次失败会重试，合并存档仍需要这份结构数组，清空会导致重试写出空宠物存档。
    ClearPetArray(Controller.PetDataArr, "PetDataArr")
    ClearPetArray(Controller.WarehouseData, "WarehouseData")
    Controller._currentPetActor = nil
    Controller._ActiveCarePetActor = nil
    Controller._AreaCarePetActor = nil

    ugcprint("【ControllerExitGame+DestroyPlayerPets】关键数据: Destroyed=" .. tostring(destroyedCount) .. ", Failed=" .. tostring(failedCount) .. ", Reason=" .. destroyReason)
    -- 只有最终存档已成功且 Actor 已清理后才释放权威进度；普通快照/GM 保存成功不清 cache。
    local releaseUID = UGCGameSystem.GetUIDByPlayerController(Controller) -- 释放判断使用的玩家 UID
    if releaseUID and ControllerExitGame.IsPlayerArchiveSaved(releaseUID) then
        ExpLevelUp.ReleaseController(Controller, "DestroyPlayerPets:" .. destroyReason, releaseToken)
    end
    return failedCount == 0, destroyedCount
end

--- 统一最终存档：一次读取完整存档，合并 Pawn 属性与 Controller 数据，并且只提交一次保存。
--- 玩家存档尚未加载完成或崩溃于加载中途时，本函数不读取、不合并、不提交，避免空档整表覆盖。
--- @param Controller userdata 玩家控制器
--- @param PlayerPawn userdata|nil 玩家 Pawn
--- @param Reason string 最终保存原因
--- @param IsSnapshot boolean|nil 是否为运行期进度快照
--- @return boolean 是否最终保存成功
--- @return string 结果说明
--- @return string|nil 失败码，ArchiveNotReady 表示玩家存档未加载且未提交写档
function ControllerExitGame.SaveAllPlayerArchive(Controller, PlayerPawn, Reason, IsSnapshot)
    local saveReason = tostring(Reason or "Unknown") -- 本次统一最终存档原因
    local isSnapshot = IsSnapshot == true -- 是否为运行期进度快照：不占用最终存档状态，玩家真正退出时仍需一次正式存档
    local hasAuthority = Controller and Controller:HasAuthority() or false -- Controller 当前是否具有服务端权限
    local traceBatch = BeginArchiveWriteTrace() -- 本次写档追踪批次号
    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】入口: Controller=" .. tostring(Controller) .. ", PlayerPawn=" .. tostring(PlayerPawn) .. ", Reason=" .. tostring(saveReason) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", IsSnapshot=" .. tostring(isSnapshot))
    if Controller then
        if hasAuthority then
            ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 服务端执行统一最终存档")
            local playerUID = UGCGameSystem.GetUIDByPlayerController(Controller) -- 当前控制器对应的玩家 UID
            local uidReady, uidKey = NormalizeArchivePlayerUID(playerUID) -- UID 是否为可存档有效值及统一状态键
            local archiveLoaded = Controller._PlayerArchiveLoaded == true -- 本轮玩家存档是否已完成加载
            if not uidReady then
                -- 网络波动时控制器可能读不到 UID；此时状态表、属性缓存与存档接口一律不得触碰。
                if not archiveLoaded then
                    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 玩家存档未加载且UID无效，未提交写档, Controller=" .. tostring(Controller) .. ", UID=" .. tostring(playerUID) .. ", ArchiveLoaded=" .. tostring(archiveLoaded))
                    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】=== [统一最终存档]完毕：未加载 ===")
                    LogArchiveWriteAfter(traceBatch, "not_attempted(archive_not_ready_invalid_uid)")
                    return false, "玩家存档未加载，未提交写档", "ArchiveNotReady"
                end
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】错误: 存档已加载但无法获取有效玩家UID, Controller=" .. tostring(Controller) .. ", PlayerPawn=" .. tostring(PlayerPawn) .. ", UID=" .. tostring(playerUID))
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】=== [统一最终存档]完毕：失败 ===")
                LogArchiveWriteAfter(traceBatch, "not_attempted(invalid_uid)")
                return false, "无法获取玩家UID"
            end
            local exitStarted = Controller._ArchiveExitStarted == true -- 服务端退出流程是否已开始（封口）
            if exitStarted then
                -- 封口后普通快照与普通最终写一律拒绝；收尾推进只走 EnsureFinalTarget/AdvanceFrozenRecord。
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 玩家已进入退出封口，拒绝普通存档, UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(saveReason) .. ", IsSnapshot=" .. tostring(isSnapshot))
                LogArchiveWriteAfter(traceBatch, "not_attempted(exit_started)")
                return false, "玩家已进入退出封口，拒绝普通存档", "ExitStarted"
            end
            -- 未封口但同 UID 仍有上代冻结批：普通入口不得覆盖，也不得由普通入口推进。
            local pendingExitBatch = PendingExitArchives[uidKey]
            if pendingExitBatch then
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 退出冻结批次未确认交接，拒绝普通存档, Batch=" .. tostring(pendingExitBatch.BatchId) .. ", Reason=" .. tostring(saveReason))
                LogArchiveWriteAfter(traceBatch, "not_attempted(pending_exit_archive)")
                return false, "退出冻结批次未确认交接，拒绝普通存档", "PendingExit"
            end
            -- 已接纳的一次性操作未完成前，普通最终写/快照会覆盖冻结 payload，一律拒绝。
            local unresolvedOperation = ControllerExitGame.GetUnresolvedArchiveOperation(playerUID)
            if unresolvedOperation and unresolvedOperation.PetAction and not exitStarted then
                require("Script.Common.Utils.PetActionTransaction").Resume(Controller,unresolvedOperation,false)
                unresolvedOperation = ControllerExitGame.GetUnresolvedArchiveOperation(playerUID)
            end
            if unresolvedOperation ~= nil then
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 已接纳操作未完成，拒绝普通存档, OperationID=" .. tostring(unresolvedOperation.OperationID) .. ", State=" .. tostring(unresolvedOperation.State) .. ", Reason=" .. tostring(saveReason))
                LogArchiveWriteAfter(traceBatch, "not_attempted(unresolved_operation)")
                return false, "已接纳操作未完成，拒绝普通存档", "OperationPending"
            end
            local currentState = ArchiveSaveStates[uidKey] -- 当前 UID 的最终存档幂等状态
            local stateBefore = currentState or "None" -- 本次提交前的存档状态，供快照日志区分
            if currentState == "Saved" and not isSnapshot then
                -- 普通最终存档重复调用仍幂等；运行期快照允许从旧 Saved 重新进入本轮 Saving，成功后恢复最终资格
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 已最终保存，跳过重复写档, UID=" .. tostring(playerUID) .. ", StateBefore=" .. tostring(stateBefore))
                LogArchiveWriteAfter(traceBatch, "not_attempted(already_saved)")
                return true, "已最终保存，跳过重复写档", "AlreadySaved"
            elseif currentState ~= nil and currentState ~= "Saved" then
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 当前存在存档操作，跳过并发写档, UID=" .. tostring(playerUID) .. ", StateBefore=" .. tostring(stateBefore) .. ", IsSnapshot=" .. tostring(isSnapshot))
                LogArchiveWriteAfter(traceBatch, "not_attempted(busy:" .. tostring(currentState) .. ")")
                return false, "当前存在存档操作: " .. tostring(currentState)
            end
            ugcprint("【ControllerExitGame+SaveAllPlayerArchive】数据: IsSnapshot=" .. tostring(isSnapshot) .. ", StateBefore=" .. tostring(stateBefore) .. ", ExitStarted=" .. tostring(exitStarted) .. ", UID=" .. tostring(playerUID) .. ", ArchiveLoaded=" .. tostring(archiveLoaded))
            -- 加载未完成（含读档中途失败被清理）时整表不可信：不写 Saving、不写 ExitTime 缓存、不调存档接口。
            -- 有效 UID 的新号在加载成功后同样走这里放行，首次保存不受影响。
            if not archiveLoaded then
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 玩家存档未加载，跳过写入并保留既有存档, UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(saveReason) .. ", IsSnapshot=" .. tostring(isSnapshot))
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】=== [统一最终存档]完毕：未加载 ===")
                LogArchiveWriteAfter(traceBatch, "not_attempted(archive_not_ready)")
                return false, "玩家存档未加载，未提交写档", "ArchiveNotReady"
            end
            ArchiveSaveStates[uidKey] = "Saving"
            ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 设置UID存档状态为Saving, UID=" .. tostring(playerUID))

            local preparedExitTime = TimeUtils.GetCurrentTimeSec() -- 本次最终存档预写的服务器退出时间戳
            local exitTimePrepared = preparedExitTime > 0 and PlayerExitGame.SetCachedPlayerAttribute(playerUID, "ExitTime", preparedExitTime) or false -- Pawn 已失效时使用的退出时间缓存写入结果
            ugcprint("【ControllerExitGame+SaveAllPlayerArchive】关键数据: UID=" .. tostring(playerUID) .. ", preparedExitTime=" .. tostring(preparedExitTime) .. ", exitTimePrepared=" .. tostring(exitTimePrepared) .. ", PlayerPawn=" .. tostring(PlayerPawn))
            if not exitTimePrepared then
                ArchiveSaveStates[uidKey] = nil
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】错误: 无法准备有效ExitTime，停止保存以免用0覆盖有效离线起点")
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】=== [统一最终存档]完毕：失败 ===")
                LogArchiveWriteAfter(traceBatch, "not_attempted(exit_time_failed)")
                return false, "退出时间准备失败"
            end

            local saveSucceeded = false -- 本次 SavePlayerArchiveData 是否返回成功
            local failureReason = "未知失败" -- 本次统一最终存档失败原因
            local saveAttempted = false -- 是否真正调用了保存接口
            local saveApiResult = nil -- 保存接口返回值
            local skipReason = "not_reached" -- 未调用保存接口的原因
            local workOk, workError = pcall(function() -- 统一读取、合并和保存流程执行结果
                local PlayerData, readCode, readContext = ControllerExitGame.ReadTrustedPlayerArchive(Controller, "SaveAllPlayerArchive", {
                    UID = playerUID,
                    SessionToken = ExpLevelUp.GetSessionToken(Controller),
                    LoginGeneration = Controller._PendingArchiveLoginGeneration,
                }) -- 可信读档结果、结果码与读取上下文
                if readCode == "TrustedArchive" and type(PlayerData) == "table" then
                    -- reader 已返回独立深副本，合并不会改到接口缓存。
                elseif readCode == "UnverifiedBootstrap" then
                    -- 无任何可信历史时的空读：保留既有新号兼容分支，但显式标记未验证。
                    PlayerData = {}
                    Controller._ArchiveBootstrapUnverified = true
                    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 未知空读按未验证新号引导兼容处理, UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(saveReason) .. ", Detail=" .. tostring(readContext and readContext.Detail))
                else
                    failureReason = "存档读取不可信，禁止以空表或旧快照整写: " .. tostring(readCode)
                    skipReason = "archive_read_blocked:" .. tostring(readCode)
                    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】错误: 存档读取不可信，拒绝整写, UID=" .. tostring(playerUID) .. ", Code=" .. tostring(readCode) .. ", Detail=" .. tostring(readContext and readContext.Detail) .. ", Reason=" .. tostring(saveReason))
                    return
                end
                local attrMerged, mergedWithAttributes = PlayerExitGame.MergePlayerAttributes(PlayerData, PlayerPawn, playerUID, saveReason) -- 属性合并结果和存档表
                if attrMerged then
                    PlayerData = mergedWithAttributes
                    --[[ output log disabled ]]
                else
                    failureReason = "玩家属性合并失败"
                    skipReason = "attribute_merge_failed"
                    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 玩家属性合并失败，不提交存档")
                    return
                end
                local controllerMerged, mergedAllData, mergeFailureReason = MergeControllerData(PlayerData, Controller) -- Controller 数据合并结果和最终存档表
                if controllerMerged then
                    PlayerData = mergedAllData
                    --[[ output log disabled ]]
                else
                    failureReason = "Controller数据合并失败: " .. tostring(mergeFailureReason)
                    skipReason = "controller_merge_failed"
                    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: Controller数据合并失败，不提交存档, Reason=" .. tostring(mergeFailureReason))
                    return
                end
                -- 【项3】跨局背包快照合并：把当前 V2 背包内容写入存档 PlayerBackpack 字段（失败只记日志，不阻断最终存档）
                local BackpackArchiveHelper = require("Script.Common.Utils.BackpackArchiveHelper") -- 背包跨局持久化模块
                local backpackMergeOk = BackpackArchiveHelper.MergeBackpackIntoArchive(PlayerData, PlayerPawn, playerUID, saveReason)
                if backpackMergeOk then
                    --[[ output log disabled ]]
                else
                    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 背包快照合并未执行，保留存档既有PlayerBackpack, UID=" .. tostring(playerUID))
                end
                -- 【BUG4】跨局匿名状态落库：把本局排行榜实际生效的匿名上榜设置写进存档（失败只记日志，不阻断最终存档）
                local RankPrivacyHelper = require("Script.Common.Utils.RankPrivacyHelper") -- 排行榜匿名状态跨局持久化模块
                local privacyCaptured = RankPrivacyHelper.CaptureIntoArchive(PlayerData, Controller) -- 匿名状态落库结果
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】数据: RankPrivacyCaptured=" .. tostring(privacyCaptured) .. ", UID=" .. tostring(playerUID) .. ", Key=" .. tostring(RankPrivacyHelper.ARCHIVE_KEY) .. ", Value=" .. tostring(PlayerData[RankPrivacyHelper.ARCHIVE_KEY]))
                local newBatchId = GenerateArchiveBatchId() -- 普通最终存档的新批次 GUID
                if not SetArchiveCommitBatch(PlayerData, newBatchId) then
                    -- 降级普通保存不得带平台旧档继承的批次；移除后再提交，pending 副本仍保持原样。
                    PlayerData.ArchiveCommit = nil
                    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】错误: 批次GUID不可用，已移除继承的 ArchiveCommit，本次提交不带旧批次, Reason=" .. tostring(saveReason))
                end
                LogArchiveWriteBefore(traceBatch, "SaveAllPlayerArchive", saveReason, PlayerData.PetData)
                saveAttempted = true
                local previousFence = Controller._PetArchiveFence
                Controller._PetArchiveFence = newBatchId
                saveApiResult = UGCPlayerStateSystem.SavePlayerArchiveData(playerUID, PlayerData) -- 唯一一次最终存档提交结果
                if saveApiResult == false then Controller._PetArchiveFence = previousFence end
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】提交结果: UID=" .. tostring(playerUID) .. ", IsSnapshot=" .. tostring(isSnapshot) .. ", StateBefore=" .. tostring(stateBefore) .. ", SubmitAttempted=true, ApiResult=" .. tostring(saveApiResult))
                if saveApiResult == false then
                    failureReason = "SavePlayerArchiveData明确返回false"
                    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 最终存档接口明确返回false，判定提交失败")
                else
                    Controller._LastCommittedArchive = DeepCopyArchiveValue(PlayerData)
                    saveSucceeded = true
                    failureReason = ""
                    if saveApiResult == true then
                        --[[ output log disabled ]]
                    else
                        ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 官方接口无返回值且保护调用未报错，提交调用完成；持久化结果需后续读档验证")
                    end
                end
            end)
            if not workOk then
                failureReason = tostring(workError)
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】错误: " .. tostring(workError))
            else
                --[[ output log disabled ]]
            end
            LogArchiveWriteAfter(traceBatch, FormatArchiveApiOutcome(saveAttempted, workOk, saveApiResult, workError, skipReason))
            if saveSucceeded then
                if isSnapshot then
                    ArchiveSaveStates[uidKey] = nil -- 进度快照不占用最终存档状态，玩家真正退出时仍需一次正式存档
                    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 进度快照提交完成，保留属性缓存与最终存档资格, UID=" .. tostring(playerUID) .. ", StateBefore=" .. tostring(stateBefore) .. ", ResultCode=Submitted")
                    return true, "进度快照提交完成", "Submitted"
                end
                ArchiveSaveStates[uidKey] = "Saved"
                --[[ output log disabled ]]
                PlayerExitGame.ClearCachedPlayerAttributes(playerUID)
                --[[ output log disabled ]]
                --[[ output log disabled ]]
                return true, "存档提交调用完成，持久化需后续读档验证", "Submitted"
            else
                ArchiveSaveStates[uidKey] = nil
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 保存失败，清除Saving状态并保留属性缓存以供DS兜底, UID=" .. tostring(playerUID) .. ", StateBefore=" .. tostring(stateBefore) .. ", IsSnapshot=" .. tostring(isSnapshot) .. ", ResultCode=SaveFailed")
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】=== [统一最终存档]完毕：失败 ===")
                return false, failureReason, "SaveFailed"
            end
        else
            --[[ output log disabled ]]
            --[[ output log disabled ]]
            return false, "客户端不执行存档"
        end
    else
        --[[ output log disabled ]]
        ugcprint("【ControllerExitGame+SaveAllPlayerArchive】=== [统一最终存档]完毕：失败 ===")
        return false, "Controller为空"
    end
end

--- 构建完整纯 Lua 最终存档表（读取整档 + 玩家属性 + Controller 宠物快照 + 背包 + 隐私），不提交。
--- 退出入口在销毁 Actor 前调用，用于冻结可重放快照；构建失败不得假称存在可重放档。
--- @param Controller userdata 玩家控制器
--- @param PlayerPawn userdata|nil 玩家 Pawn
--- @param Reason string 构建原因
--- @param skipExitTimePrepare boolean|nil 是否跳过 ExitTime 准备（调用方已一次性准备）
--- @param rejectPendingReuse boolean|nil 是否拒绝复用已有 pending payload（建立本代新目标时必须为 true）
--- @return boolean 是否构建成功
--- @return table|nil 纯 Lua 完整存档表
--- @return string|nil 失败原因
function ControllerExitGame.BuildFinalArchiveData(Controller, PlayerPawn, Reason, skipExitTimePrepare, rejectPendingReuse)
    local buildReason = tostring(Reason or "Unknown")
    local hasAuthority = Controller and Controller:HasAuthority() or false
    if not Controller or not hasAuthority then
        return false, nil, "no_authority"
    end
    local playerUID = UGCGameSystem.GetUIDByPlayerController(Controller)
    local uidReady, uidKey = NormalizeArchivePlayerUID(playerUID)
    if not uidReady then
        return false, nil, "invalid_uid"
    end
    if ControllerExitGame.HasUnresolvedArchiveOperation(playerUID) or ArchiveSaveStates[uidKey] == "Preparing" then
        return false, nil, "OperationPending"
    end
    -- 同 UID 已存在退出冻结批次时直接复用，不重新读取、不重新采集、不改 ExitTime。
    -- 建立本代新目标时调用方必须禁止复用：异 token 的上代 payload 不是本代凭证。
    local pendingExitBatch = PendingExitArchives[uidKey]
    if pendingExitBatch then
        if rejectPendingReuse == true then
            ugcprint("【ControllerExitGame+BuildFinalArchiveData】错误: 建立本代目标时仍存在未解冻结批次，拒绝复用上代payload, Batch=" .. tostring(pendingExitBatch.BatchId) .. ", Reason=" .. tostring(buildReason))
            return false, nil, "unexpected_pending"
        end
        ugcprint("【ControllerExitGame+BuildFinalArchiveData】分支: 复用已有退出冻结批次, Batch=" .. tostring(pendingExitBatch.BatchId) .. ", Reason=" .. tostring(buildReason))
        return true, DeepCopyArchiveValue(pendingExitBatch.Data), nil
    end
    if Controller._PlayerArchiveLoaded ~= true then
        return false, nil, "ArchiveNotReady"
    end
    if skipExitTimePrepare ~= true then
        local preparedExitTime = TimeUtils.GetCurrentTimeSec()
        local exitTimePrepared = preparedExitTime > 0 and PlayerExitGame.SetCachedPlayerAttribute(playerUID, "ExitTime", preparedExitTime) or false
        if not exitTimePrepared then
            return false, nil, "exit_time_failed"
        end
    end
    local finalData = nil
    local buildOk, buildError = pcall(function()
        local PlayerData, readCode, readContext = ControllerExitGame.ReadTrustedPlayerArchive(Controller, "ExitBuild", {
            UID = playerUID,
            SessionToken = ExpLevelUp.GetSessionToken(Controller),
            LoginGeneration = Controller._PendingArchiveLoginGeneration,
        }) -- 退出构建使用的可信读档结果
        if readCode == "TrustedArchive" and type(PlayerData) == "table" then
            -- reader 已返回独立深副本。
        elseif readCode == "UnverifiedBootstrap" then
            -- 无任何可信历史时的空读：保留既有新号兼容分支，但显式标记未验证。
            PlayerData = {}
            Controller._ArchiveBootstrapUnverified = true
            ugcprint("【ControllerExitGame+BuildFinalArchiveData】分支: 未知空读按未验证新号引导兼容处理, UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(buildReason) .. ", Detail=" .. tostring(readContext and readContext.Detail))
        else
            error("存档读取不可信，拒绝以空表或旧快照构建: " .. tostring(readCode) .. ", Detail=" .. tostring(readContext and readContext.Detail))
        end
        local attrMerged, mergedWithAttributes = PlayerExitGame.MergePlayerAttributes(PlayerData, PlayerPawn, playerUID, buildReason)
        if not attrMerged then
            error("玩家属性合并失败")
        end
        local controllerMerged, mergedAllData, mergeReason = MergeControllerData(mergedWithAttributes, Controller)
        if not controllerMerged then
            error("Controller数据合并失败: " .. tostring(mergeReason))
        end
        local BackpackArchiveHelper = require("Script.Common.Utils.BackpackArchiveHelper")
        BackpackArchiveHelper.MergeBackpackIntoArchive(mergedAllData, PlayerPawn, playerUID, buildReason)
        local RankPrivacyHelper = require("Script.Common.Utils.RankPrivacyHelper")
        RankPrivacyHelper.CaptureIntoArchive(mergedAllData, Controller)
        finalData = mergedAllData
    end)
    if not buildOk or type(finalData) ~= "table" then
        ugcprint("【ControllerExitGame+BuildFinalArchiveData】错误: 构建最终快照失败, UID=" .. tostring(playerUID) .. ", Error=" .. tostring(buildError))
        return false, nil, tostring(buildError or "build_failed")
    end
    local newBatchId = GenerateArchiveBatchId()
    if not SetArchiveCommitBatch(finalData, newBatchId) then
        -- 平台旧档可能带有上一批 ArchiveCommit；新批生成失败时必须移除继承值，不能借旧批冒充新批。
        finalData.ArchiveCommit = nil
        ugcprint("【ControllerExitGame+BuildFinalArchiveData】错误: 批次GUID不可用，已移除继承的 ArchiveCommit，冻结将显式失败, Reason=" .. tostring(buildReason))
    end
    return true, finalData, nil
end

--- 以 UID + 当前 session token 冻结退出精确快照；同 UID 新一次退出覆盖旧冻结档。
--- @param Controller userdata 玩家控制器
--- @param Data table 纯 Lua 完整存档表
--- @param Reason string 冻结原因
--- @return boolean 是否冻结成功
--- @return string|nil 失败原因
function ControllerExitGame.FreezeExitArchive(Controller, Data, Reason)
    if not Controller or type(Data) ~= "table" then
        return false, "invalid"
    end
    local playerUID = UGCGameSystem.GetUIDByPlayerController(Controller)
    local uidReady, uidKey = NormalizeArchivePlayerUID(playerUID)
    if not uidReady then
        return false, "invalid_uid"
    end
    if ControllerExitGame.HasUnresolvedArchiveOperation(playerUID) then return false,"OperationPending" end
    local commit = type(Data.ArchiveCommit) == "table" and Data.ArchiveCommit or nil
    local batchId = commit and tostring(commit.BatchId or "") or ""
    if batchId == "" then
        batchId = GenerateArchiveBatchId() or ""
    end
    if batchId == "" then
        ugcprint("【ControllerExitGame+FreezeExitArchive】错误: 批次GUID不可用，拒绝冻结退出快照, Reason=" .. tostring(Reason))
        return false, "batch_unavailable"
    end
    SetArchiveCommitBatch(Data, batchId)
    local sessionToken = ExpLevelUp.GetSessionToken(Controller) -- 本次冻结所属 session token
    local existing = PendingExitArchives[uidKey]
    if existing then
        local sameBatch = tostring(existing.BatchId or "") == batchId -- 是否与既有冻结批次同批
        local sameSession = sessionToken ~= nil and existing.Token == sessionToken -- 是否仍为创建该批次的同一 session
        if sameBatch and sameSession then
            -- 同批同原 session 重复冻结幂等：保留首次冻结的纯 Lua 副本，不覆盖。
            ugcprint("【ControllerExitGame+FreezeExitArchive】分支: 同批同原session重复冻结，保留首次快照, Batch=" .. tostring(batchId) .. ", Reason=" .. tostring(Reason))
            return true, nil
        end
        -- 异批或异 session：不得覆盖原 pending，也不得把新数据冒充为该批。
        ugcprint("【ControllerExitGame+FreezeExitArchive】错误: 已有退出冻结批次且批次/session不匹配，拒绝覆盖, Batch=" .. tostring(batchId) .. ", PendingBatch=" .. tostring(existing.BatchId) .. ", Reason=" .. tostring(Reason))
        return false, "conflict_existing_pending"
    end
    PendingExitArchives[uidKey] = {
        UID = tonumber(playerUID) or playerUID,
        BatchId = batchId,
        Token = sessionToken,
        Data = DeepCopyArchiveValue(Data),
        Reason = tostring(Reason or "Unknown"),
        CreatedAt = TimeUtils.GetCurrentTimeSec(),
        State = "Pending",
        SaveAttempts = 0, -- 本批已发起的保存调用次数（含首提）
        LastSaveAt = nil, -- 上一次保存调用使用的 DS 游戏时钟秒数
        InFlight = false, -- 保存调用占位，防止重入重复提交
        Confirmed = false, -- 是否已取得读回可见凭证
    }
    ugcprint("【ControllerExitGame+FreezeExitArchive】关键数据: 已冻结退出精确快照, Batch=" .. tostring(batchId) .. ", Token=" .. tostring(ExpLevelUp.GetSessionToken(Controller)) .. ", Reason=" .. tostring(Reason))
    return true, nil
end

--- 清除指定 UID 的冻结退出快照；batchId/token 必须与冻结批次一致，旧代回调不得清除新批。
--- @param playerUID number|string 玩家 UID
--- @param token number|nil 期望匹配的 session token
--- @param batchId string|nil 期望匹配的批次 GUID
--- @return boolean 是否清除
function ControllerExitGame.ClearPendingExitArchive(playerUID, token, batchId)
    local uidKey = playerUID and tostring(playerUID) or nil
    if not uidKey then
        return false
    end
    local pending = PendingExitArchives[uidKey]
    if not pending then
        return false
    end
    if batchId ~= nil and tostring(pending.BatchId or "") ~= tostring(batchId) then
        ugcprint("【ControllerExitGame+ClearPendingExitArchive】分支: batch 不匹配，拒绝清除冻结快照, Batch=" .. tostring(batchId) .. ", PendingBatch=" .. tostring(pending.BatchId))
        return false
    end
    if token ~= nil and pending.Token ~= token then
        ugcprint("【ControllerExitGame+ClearPendingExitArchive】分支: token 不匹配，拒绝清除冻结快照, Token=" .. tostring(token) .. ", PendingToken=" .. tostring(pending.Token))
        return false
    end
    PendingExitArchives[uidKey] = nil
    return true
end

--- 读取指定 UID 的冻结退出快照（供测试与诊断）。
--- @param playerUID number|string 玩家 UID
--- @return table|nil 冻结记录
function ControllerExitGame.GetPendingExitArchive(playerUID)
    local uidKey = playerUID and tostring(playerUID) or nil
    return uidKey and PendingExitArchives[uidKey] or nil
end

--- 严格确认并清除冻结记录：当前表中必须仍是同一个 record，UID/BatchId/Token 精确匹配且非通配；
--- 读回档与冻结 payload 严格一致才清除，清除成功才回填同一目标的 ReadbackVisible 凭证。
--- @param record table 冻结记录
--- @param archiveData any 平台读回档
--- @return boolean 是否确认并清除
--- @return string 判定说明
local function TryConfirmAndClear(record, archiveData)
    if type(record) ~= "table" then
        return false, "record_invalid"
    end
    local uidKey = record.UID ~= nil and tostring(record.UID) or nil
    if not uidKey then
        return false, "record_uid_invalid"
    end
    local current = PendingExitArchives[uidKey]
    if current ~= record then
        -- 读回期间 pending 已被替换或清除：不得用旧调用取证，也不得清新记录。
        return false, "record_changed"
    end
    if record.Token == nil then
        return false, "token_unavailable"
    end
    if record.BatchId == nil or tostring(record.BatchId) == "" then
        return false, "batch_unavailable"
    end
    if tostring(current.UID) ~= tostring(record.UID)
        or tostring(current.BatchId or "") ~= tostring(record.BatchId)
        or current.Token ~= record.Token then
        return false, "record_mismatch"
    end
    local visible, detail = IsPendingArchiveVisible(record, archiveData)
    if not visible then
        return false, detail
    end
    -- 核对的是平台已确认的完整退出快照；只清理与其消费检查点匹配的待入账批次。
    pcall(function() require("Script.Common.Utils.TitleSystem").ConfirmShopSpend(record.UID, archiveData) end)
    PendingExitArchives[uidKey] = nil
    record.Confirmed = true
    local target = FinalExitTargets[uidKey]
    if target and target.Record == record then
        target.Confirmed = true
        target.ReadbackVisible = {
            UID = uidKey,
            Token = record.Token,
            BatchId = record.BatchId,
        }
    elseif target == nil then
        -- 登录 Resolve / 离线 Retry 先确认上代批：也必须写凭证，不能只删 pending。
        FinalExitTargets[uidKey] = {
            UID = record.UID,
            Token = record.Token,
            BatchId = record.BatchId,
            Record = nil,
            Confirmed = true,
            LegacyHandoff = true,
            ReadbackVisible = {
                UID = uidKey,
                Token = record.Token,
                BatchId = record.BatchId,
            },
            CreatedAt = record.CreatedAt,
        }
    end
    return true, "readback_visible"
end

--- 读平台档并判断冻结批次是否已确认可见；只比较字段，不打印全档。
--- 平台读回异常与正常读取不匹配必须严格区分：异常不得清 pending、不得改批次/内容/状态，
--- 也不得被调用方当成正常不匹配而进入 Save 重提分支。
--- @param pending table 冻结批次
--- @return boolean 是否已确认可见
--- @return table|nil 已确认的同一份平台读回档
--- @return string 判定说明
--- @return boolean 是否发生平台读回异常
local function ConfirmPendingExitArchive(pending)
    local readOk, readResult = pcall(function()
        return UGCPlayerStateSystem.GetPlayerArchiveData(pending.UID)
    end)
    if not readOk then
        ugcprint("【ControllerExitGame+ConfirmPendingExitArchive】错误: 平台读回异常，保留冻结批次不重提, Batch=" .. tostring(pending.BatchId) .. ", Error=" .. tostring(readResult))
        return false, nil, "readback_exception", true
    end
    local archiveData = readResult
    -- 形态归一化：平台在 PIE 下可能原样返回 {uid={seq={业务键}}} 嵌套档，
    -- 不做下钻就永远比不到 ArchiveCommit/PetData，冻结批次会一直停在未确认状态。
    local normalizedData = NormalizeArchiveRootShape(archiveData) -- 仅用于可见性比对的业务根表
    local confirmed, detail = TryConfirmAndClear(pending, normalizedData)
    if confirmed then
        -- 返回原始读回档，保留平台层级，供后续写档原样提交
        return true, archiveData, detail, false
    end
    return false, nil, detail, false
end

--- 提交冻结批次一次；写前占位 SaveAttempts/LastSaveAt/InFlight。
--- false 标 RetryableFalse 允许有界重提；nil/true 标 SubmittedUnverified；exception 标 SubmitUnknown。
--- 预算耗尽、同秒重复、无可靠 DS 时钟时一律不调用保存接口。
--- @param pending table 冻结批次
--- @param stage string 写档阶段
--- @param reason string 写档原因
--- @param nowSec number|nil 本次推进使用的 DS 游戏时钟秒数
--- @return string 提交状态：submitted/false/exception/budget_exhausted/too_soon/no_clock/inflight/invalid
--- @return any 保存接口返回值或异常信息
local function SubmitPendingExitArchiveOnce(pending, stage, reason, nowSec)
    if type(pending) ~= "table" then
        return "invalid", nil
    end
    if pending.Confirmed == true then
        return "confirmed", nil
    end
    if pending.InFlight == true then
        return "inflight", nil
    end
    local attempts = tonumber(pending.SaveAttempts) or 0 -- 本批已发起的保存调用次数
    if attempts >= MAX_BATCH_SAVE_ATTEMPTS then
        return "budget_exhausted", nil
    end
    local clock = nowSec
    if not IsFiniteNumber(clock) then
        clock = GetDSGameTimeSec()
    end
    if clock == nil then
        return "no_clock", nil
    end
    local lastSaveAt = tonumber(pending.LastSaveAt)
    if lastSaveAt ~= nil and clock - lastSaveAt < MIN_BATCH_SAVE_INTERVAL_SECONDS then
        return "too_soon", nil
    end
    -- 调用平台前占位：异常或超时都按“可能已执行”处理，计数不退还。
    pending.SaveAttempts = attempts + 1
    pending.LastSaveAt = clock
    pending.InFlight = true
    local traceBatch = BeginArchiveWriteTrace()
    LogArchiveWriteBefore(traceBatch, stage, reason, pending.Data and pending.Data.PetData)
    local callOk, apiResult = pcall(function()
        return UGCPlayerStateSystem.SavePlayerArchiveData(pending.UID, DeepCopyArchiveValue(pending.Data))
    end)
    pending.InFlight = false
    LogArchiveWriteAfter(traceBatch, FormatArchiveApiOutcome(true, callOk, apiResult, apiResult, "not_reached"))
    if not callOk then
        pending.State = "SubmitUnknown"
        return "exception", apiResult
    end
    if apiResult == false then
        pending.State = "RetryableFalse"
        return "false", apiResult
    end
    pending.State = "SubmittedUnverified"
    return "submitted", apiResult
end

--- 统一推进冻结记录：读确认 → 仅 Pending/RetryableFalse 且预算允许时提交一次 → 保存后读确认。
--- true/nil/exception 均只读，不盲重提；Get 异常当轮不 Save；预算尽保留记录仅允许读确认。
--- @param record table 冻结记录
--- @param reason string 推进原因
--- @param roundToken any 同轮推进令牌，同一令牌下不重复读写
--- @return boolean 是否已确认可见
--- @return string 结果说明
--- @return string 结果码
--- @return table|nil 已确认的同一份平台读回档
local function AdvanceFrozenRecord(record, reason, roundToken)
    if type(record) ~= "table" then
        return false, "冻结记录无效", "invalid", nil
    end
    if record.Confirmed == true then
        return true, "冻结批次已确认可见", "ReadbackVisible", nil
    end
    if roundToken ~= nil and record.LastAdvanceRound == roundToken then
        return record.Confirmed == true, "同轮已推进，不重复读写", record.Confirmed and "ReadbackVisible" or tostring(record.State or "Pending"), nil
    end
    if roundToken ~= nil then
        record.LastAdvanceRound = roundToken
    end
    local visible, archiveData, detail, readError = ConfirmPendingExitArchive(record)
    if readError then
        return false, "平台读回异常，保留冻结批次不重提", "ReadbackError", nil
    end
    if visible then
        return true, "冻结批次已确认可见", "ReadbackVisible", archiveData
    end
    local state = record.State
    if state == "Pending" or state == "RetryableFalse" then
        local submitState = SubmitPendingExitArchiveOnce(record, "AdvanceFrozenRecord", reason, nil)
        if submitState == "false" then
            return false, "提交明确失败，保留批次允许有界重提", "SaveFailed", nil
        elseif submitState == "exception" then
            return false, "提交结果未知，保留批次待只读确认", "SubmitUnknown", nil
        elseif submitState == "budget_exhausted" then
            return false, "批级保存预算已耗尽，仅允许只读确认", "SubmitUnverified", nil
        elseif submitState == "too_soon" or submitState == "no_clock" or submitState == "inflight" then
            return false, "提交受间隔/时钟/在途限制，保留批次待只读确认: " .. tostring(submitState), "SubmitUnverified", nil
        elseif submitState == "invalid" or submitState == "confirmed" then
            return false, "提交状态无效: " .. tostring(submitState), "SubmitUnverified", nil
        end
        -- 保存后必须对同一记录再读一次；读到旧档时返回等待，不通知不终局。
        local afterVisible, afterArchive, afterDetail, afterReadError = ConfirmPendingExitArchive(record)
        if afterVisible then
            return true, "提交后读回可见", "ReadbackVisible", afterArchive
        end
        if afterReadError then
            return false, "提交后读回异常，保留记录待只读确认", "ReadbackError", nil
        end
        return false, "提交完成但读回未匹配: " .. tostring(afterDetail), "SubmittedUnverified", nil
    end
    return false, "提交未确认，仅读确认不重发", "SubmitUnverified", nil
end

--- 提交冻结快照（退出首提交兼容入口）：全部委托统一推进函数。
--- @param Controller userdata 玩家控制器
--- @param Data table 纯 Lua 完整存档表
--- @param Reason string 提交原因
--- @return boolean 是否已确认可见（false 表示仍需只读/有界重提）
--- @return string 结果说明
--- @return string 结果码
function ControllerExitGame.CommitFrozenExitArchive(Controller, Data, Reason)
    if not Controller or type(Data) ~= "table" then
        return false, "invalid", "invalid"
    end
    local hasAuthority = Controller:HasAuthority()
    if not hasAuthority then
        return false, "客户端不执行存档", "no_authority"
    end
    local playerUID = UGCGameSystem.GetUIDByPlayerController(Controller)
    local uidReady, uidKey = NormalizeArchivePlayerUID(playerUID)
    if not uidReady then
        return false, "无法获取玩家UID", "invalid_uid"
    end
    if Controller._PlayerArchiveLoaded ~= true then
        return false, "玩家存档未加载，未提交写档", "ArchiveNotReady"
    end
    if ControllerExitGame.HasUnresolvedArchiveOperation(playerUID) then return false,"OperationPending","OperationPending" end
    local pending = PendingExitArchives[uidKey]
    if not pending then
        local commit = type(Data.ArchiveCommit) == "table" and Data.ArchiveCommit or nil
        local batchId = commit and tostring(commit.BatchId or "") or ""
        if batchId == "" then
            batchId = GenerateArchiveBatchId() or ""
        end
        if batchId == "" then
            return false, "批次GUID不可用", "BatchUnavailable"
        end
        SetArchiveCommitBatch(Data, batchId)
        PendingExitArchives[uidKey] = {
            UID = tonumber(playerUID) or playerUID,
            BatchId = batchId,
            Token = ExpLevelUp.GetSessionToken(Controller),
            Data = DeepCopyArchiveValue(Data),
            Reason = tostring(Reason or "Unknown"),
            CreatedAt = TimeUtils.GetCurrentTimeSec(),
            State = "Pending",
            SaveAttempts = 0,
            LastSaveAt = nil,
            InFlight = false,
            Confirmed = false,
        }
        pending = PendingExitArchives[uidKey]
    end
    local target = FinalExitTargets[uidKey]
    if not target or target.Record ~= pending then
        FinalExitTargets[uidKey] = {
            UID = pending.UID,
            Token = pending.Token,
            BatchId = pending.BatchId,
            Record = pending,
            Confirmed = false,
            CreatedAt = pending.CreatedAt,
        }
    end
    local advanced, message, code = AdvanceFrozenRecord(pending, tostring(Reason or "CommitFrozenExitArchive"), nil)
    if advanced then
        ArchiveSaveStates[uidKey] = "Saved"
        PlayerExitGame.ClearCachedPlayerAttributes(playerUID)
    end
    return advanced, message, code
end

--- 建立或推进本会话的最终退出目标。正常无 pending 的玩家也必须先建立目标批：
--- 封口 → 一次 ExitTime → 一次构建 → 一次冻结 → 首提 → 保存后读。
--- 已确认目标直接复用，不因其他玩家失败而再次构建、读写或刷新 ExitTime。
--- @param Controller userdata 玩家控制器
--- @param PlayerPawn userdata|nil 玩家 Pawn
--- @param Reason string 建立/推进原因
--- @param roundToken any|nil 同轮推进令牌
--- @return boolean 是否已取得 ReadbackVisible 凭证
--- @return string 结果说明
--- @return string 结果码
function ControllerExitGame.EnsureFinalTarget(Controller, PlayerPawn, Reason, roundToken)
    local ensureReason = tostring(Reason or "Unknown")
    if not Controller or not Controller:HasAuthority() then
        return false, "Controller无效或非服务端", "invalid"
    end
    local playerUID = UGCGameSystem.GetUIDByPlayerController(Controller)
    local uidReady, uidKey = NormalizeArchivePlayerUID(playerUID)
    if not uidReady then
        if Controller._PlayerArchiveLoaded == true then
            -- 有加载记录却无有效 UID：阻断，不得当作“未加载跳过”。
            return false, "已加载会话无法取得有效UID，阻断最终目标", "TargetUnavailable"
        end
        return false, "未加载且UID无效，跳过最终目标", "ArchiveNotReady"
    end
    local sessionToken = ExpLevelUp.GetSessionToken(Controller)
    -- 优先级：上代退出 pending（下方 target 分支）→ 已接纳在线/离线操作确认与投影 → 本代 FinalTarget → 新业务。
    -- 已接纳操作未投影完成前不得建立本代最终目标，避免确认后精确投影覆盖退出批或反之。
    local unresolvedOperation = ControllerExitGame.GetUnresolvedArchiveOperation(playerUID)
    if unresolvedOperation ~= nil then
        if unresolvedOperation.PetAction then
            require("Script.Common.Utils.PetActionTransaction").Resume(Controller,unresolvedOperation,true,roundToken)
        else
            ControllerExitGame.AdvanceArchiveOperation(Controller, unresolvedOperation.OperationID, unresolvedOperation.Token, roundToken)
        end
    end
    if ControllerExitGame.HasUnresolvedArchiveOperation(playerUID) then
        return false, "已接纳操作尚未完成: " .. tostring(unresolvedOperation.OperationID) .. ", State=" .. tostring(unresolvedOperation.State), "TargetUnavailable"
    end
    local target = FinalExitTargets[uidKey]

    -- 同代已确认目标：直接复用，不重新采集、不刷新 ExitTime。
    if target and target.Confirmed == true and target.Token == sessionToken then
        return true, "本代最终目标已确认可见", "ReadbackVisible"
    end

    -- 上代目标：先推进交接；上代可见只解除屏障，不是本代凭证。
    if target and target.Token ~= sessionToken then
        if target.Unavailable == true then
            return false, "上代最终目标不可采集: " .. tostring(target.UnavailableReason), "TargetUnavailable"
        end
        local previousRecord = target.Record
        if previousRecord then
            local advanced, message = AdvanceFrozenRecord(previousRecord, ensureReason, roundToken)
            if not advanced then
                return false, "上代退出批次尚未确认: " .. tostring(message), "TargetUnavailable"
            end
        elseif target.Confirmed ~= true then
            return false, "上代目标无冻结记录且未确认，阻断", "TargetUnavailable"
        end
        -- 上代已确认：允许建立本代目标（继续向下）。
    elseif target and target.Confirmed ~= true then
        -- 同代未确认：只推进本代目标，不重建。
        if target.Unverifiable == true then
            return false, "已执行一次普通降级保存，结果不可确认，不终局", "Unverifiable"
        end
        if target.Unavailable == true then
            return false, "本代最终目标不可采集: " .. tostring(target.UnavailableReason), "TargetUnavailable"
        end
        local record = target.Record
        if not record then
            return false, "本代目标缺少冻结记录，阻断", "TargetUnavailable"
        end
        local advanced, message, code = AdvanceFrozenRecord(record, ensureReason, roundToken)
        if advanced then
            ArchiveSaveStates[uidKey] = "Saved"
            PlayerExitGame.ClearCachedPlayerAttributes(playerUID)
        end
        return advanced, message, code
    end

    -- 无本代目标：同 UID 上代 pending（可能无 target 记录）必须先推进。
    local pending = PendingExitArchives[uidKey]
    if pending then
        if pending.Token ~= sessionToken then
            local advanced, message = AdvanceFrozenRecord(pending, ensureReason, roundToken)
            if not advanced then
                return false, "上代退出批次尚未确认: " .. tostring(message), "TargetUnavailable"
            end
        else
            -- 本代已有 pending（例如直接 CommitFrozen 建批）：包装为目标并推进。
            local existingTarget = FinalExitTargets[uidKey]
            if not existingTarget or existingTarget.Record ~= pending then
                FinalExitTargets[uidKey] = {
                    UID = pending.UID,
                    Token = pending.Token,
                    BatchId = pending.BatchId,
                    Record = pending,
                    Confirmed = false,
                    CreatedAt = pending.CreatedAt,
                }
            end
            local advanced, message, code = AdvanceFrozenRecord(pending, ensureReason, roundToken)
            if advanced then
                ArchiveSaveStates[uidKey] = "Saved"
                PlayerExitGame.ClearCachedPlayerAttributes(playerUID)
            end
            return advanced, message, code
        end
    end

    -- 本代必须已加载；真正未加载的会话零写跳过（不算已保存）。
    if Controller._PlayerArchiveLoaded ~= true then
        return false, "本代存档未加载，无法建立最终目标", "ArchiveNotReady"
    end
    if sessionToken == nil then
        return false, "本代 session token 不可用，无法建立最终目标", "TargetUnavailable"
    end

    -- 封口必须早于构建与实际副作用；不得靠 _PlayerArchiveLoaded=false 挡写。
    Controller._ArchiveExitStarted = true

    -- 一次构建（构建内部完成本轮唯一一次 ExitTime 采集）；禁止复用旧 pending payload。
    local buildOk, frozenData, buildReason = ControllerExitGame.BuildFinalArchiveData(Controller, PlayerPawn, ensureReason, false, true)
    if not buildOk or type(frozenData) ~= "table" then
        FinalExitTargets[uidKey] = {
            UID = tonumber(playerUID) or playerUID,
            Token = sessionToken,
            BatchId = nil,
            Record = nil,
            Confirmed = false,
            Unavailable = true,
            UnavailableReason = "build_failed:" .. tostring(buildReason),
            CreatedAt = TimeUtils.GetCurrentTimeSec(),
        }
        return false, "最终快照构建失败: " .. tostring(buildReason), "TargetUnavailable"
    end

    -- 一次冻结；仅 GUID 不可用且无 pending 时允许一次普通降级写。
    local freezeOk, freezeReason = ControllerExitGame.FreezeExitArchive(Controller, frozenData, ensureReason)
    if not freezeOk then
        if freezeReason == "batch_unavailable" and PendingExitArchives[uidKey] == nil then
            frozenData.ArchiveCommit = nil
            local fallbackTarget = {
                UID = tonumber(playerUID) or playerUID,
                Token = sessionToken,
                BatchId = nil,
                Record = nil,
                Confirmed = false,
                FallbackAttempted = true,
                Unverifiable = true,
                CreatedAt = TimeUtils.GetCurrentTimeSec(),
            }
            FinalExitTargets[uidKey] = fallbackTarget
            local traceBatch = BeginArchiveWriteTrace()
            LogArchiveWriteBefore(traceBatch, "ExitFallbackSave", ensureReason, frozenData.PetData)
            local callOk, apiResult = pcall(function()
                return UGCPlayerStateSystem.SavePlayerArchiveData(playerUID, frozenData)
            end)
            local fallbackOutcome = FormatArchiveApiOutcome(true, callOk, apiResult, apiResult, "not_reached")
            LogArchiveWriteAfter(traceBatch, fallbackOutcome)
            fallbackTarget.FallbackResult = fallbackOutcome
            return false, "批次GUID不可用，已执行一次普通降级保存（不可确认，不终局）", "Unverifiable"
        end
        FinalExitTargets[uidKey] = {
            UID = tonumber(playerUID) or playerUID,
            Token = sessionToken,
            BatchId = nil,
            Record = nil,
            Confirmed = false,
            Unavailable = true,
            UnavailableReason = "freeze_failed:" .. tostring(freezeReason),
            CreatedAt = TimeUtils.GetCurrentTimeSec(),
        }
        return false, "退出冻结失败: " .. tostring(freezeReason), "TargetUnavailable"
    end

    local record = PendingExitArchives[uidKey]
    if not record then
        FinalExitTargets[uidKey] = {
            UID = tonumber(playerUID) or playerUID,
            Token = sessionToken,
            BatchId = nil,
            Record = nil,
            Confirmed = false,
            Unavailable = true,
            UnavailableReason = "frozen_record_missing",
            CreatedAt = TimeUtils.GetCurrentTimeSec(),
        }
        return false, "冻结后未找到退出记录，阻断", "TargetUnavailable"
    end
    local newTarget = {
        UID = record.UID,
        Token = record.Token,
        BatchId = record.BatchId,
        Record = record,
        Confirmed = false,
        CreatedAt = record.CreatedAt,
    }
    FinalExitTargets[uidKey] = newTarget

    -- 首次提交：写前占位；同一轮内后续 Retry 不得对同一批再次写。
    if roundToken ~= nil then
        record.LastAdvanceRound = roundToken
    end
    local submitState = SubmitPendingExitArchiveOnce(record, "EnsureFinalTarget", ensureReason, nil)
    local visible, _, detail, readError = ConfirmPendingExitArchive(record)
    if visible then
        ArchiveSaveStates[uidKey] = "Saved"
        PlayerExitGame.ClearCachedPlayerAttributes(playerUID)
        return true, "最终目标已确认可见", "ReadbackVisible"
    end
    if readError then
        return false, "提交后读回异常，保留目标待只读确认", "ReadbackError"
    end
    if submitState == "false" then
        return false, "提交明确失败，保留目标允许有界重提", "SaveFailed"
    elseif submitState == "exception" then
        return false, "提交结果未知，保留目标待只读确认", "SubmitUnknown"
    elseif submitState == "budget_exhausted" or submitState == "too_soon" or submitState == "no_clock" or submitState == "inflight" or submitState == "confirmed" or submitState == "invalid" then
        return false, "提交受预算/间隔/时钟限制，保留目标待只读确认: " .. tostring(submitState), "SubmitUnverified"
    end
    return false, "提交完成但读回未匹配: " .. tostring(detail), "SubmittedUnverified"
end

--- 读取指定 UID 的最终退出目标。
--- @param playerUID number|string|nil 玩家 UID
--- @return table|nil 最终目标
function ControllerExitGame.GetFinalTarget(playerUID)
    local uidKey = playerUID and tostring(playerUID) or nil
    return uidKey and FinalExitTargets[uidKey] or nil
end

--- 检查全部应保存目标是否已取得读回凭证，且没有未解 pending 或外部交易阻断。
--- @return boolean 是否全部确认
--- @return table 阻断项列表
function ControllerExitGame.AreAllFinalTargetsConfirmed()
    local allConfirmed = true
    local blocking = {}
    for uidKey, target in pairs(FinalExitTargets) do
        if target.Confirmed ~= true then
            allConfirmed = false
            local state = "Unconfirmed"
            if target.Unverifiable == true then
                state = "Unverifiable"
            elseif target.Unavailable == true then
                state = "TargetUnavailable"
            elseif target.Record and target.Record.State then
                state = tostring(target.Record.State)
            end
            blocking[#blocking + 1] = { UID = uidKey, BatchId = target.BatchId, State = state }
        end
    end
    for uidKey, pending in pairs(PendingExitArchives) do
        allConfirmed = false
        blocking[#blocking + 1] = { UID = uidKey, BatchId = pending.BatchId, State = "Pending" }
    end
    for uidKey, block in pairs(ExternalTransactionBlocks) do
        allConfirmed = false
        blocking[#blocking + 1] = { UID = uidKey, State = "ExternalTransactionUnresolved", Reason = block.Reason }
    end
    -- 已接纳但未完成投影的一次性操作同样阻断终局：确认与投影都完成才允许 GameOver。
    for uidKey, operations in pairs(ArchiveOperations) do
        for operationID, operation in pairs(operations) do
            if operation.State ~= OPERATION_STATE_APPLIED then
                allConfirmed = false
                blocking[#blocking + 1] = {
                    UID = uidKey,
                    OperationID = tostring(operationID),
                    State = tostring(operation.State),
                }
            end
        end
    end
    return allConfirmed, blocking
end

--- 标记封口后到达的外部已付款交易为待核对，阻断主动 GameOver；不发放、不弹成功、不伪造交付。
--- 仅当该控制器已封口或同 UID 已有最终目标/冻结批时生效；封口前返回 false，由业务按原流程处理。
--- @param Controller userdata 玩家控制器
--- @param reason string 窄日志原因
--- @return boolean 是否已标记阻断
function ControllerExitGame.MarkExternalTransactionUnresolved(Controller, reason)
    if not Controller then
        return false
    end
    local playerUID = UGCGameSystem.GetUIDByPlayerController(Controller)
    local uidReady, uidKey = NormalizeArchivePlayerUID(playerUID)
    if not uidReady then
        return false
    end
    local exitStarted = Controller._ArchiveExitStarted == true
    local target = FinalExitTargets[uidKey]
    local pending = PendingExitArchives[uidKey]
    if not exitStarted and not target and not pending then
        return false
    end
    ExternalTransactionBlocks[uidKey] = {
        Reason = tostring(reason or "ExternalTransactionUnresolved"),
        At = TimeUtils.GetCurrentTimeSec(),
    }
    ugcprint("【ControllerExitGame+MarkExternalTransactionUnresolved】警告: 封口后到达外部已付款交易，标记待核对并阻断GameOver, Reason=" .. tostring(reason))
    return true
end

--- 判断指定 UID 是否存在外部交易待核对阻断。
--- @param playerUID number|string|nil 玩家 UID
--- @return boolean 是否存在阻断
function ControllerExitGame.HasExternalTransactionBlock(playerUID)
    local uidKey = playerUID and tostring(playerUID) or nil
    return uidKey ~= nil and ExternalTransactionBlocks[uidKey] ~= nil
end



--- 两个真实退出入口（Controller EndPlay 与模式退出事件）共用的存档分流。
--- 统一委托 EnsureFinalTarget；后到入口复用同一最终目标并只推进确认，不在清宠后重建/补写。
--- @param Controller userdata 玩家控制器
--- @param PlayerPawn userdata|nil 玩家 Pawn
--- @param Reason string 退出原因
--- @return boolean 是否已取得 ReadbackVisible 凭证
--- @return string 结果说明
--- @return string 结果码
function ControllerExitGame.RunExitArchiveFlow(Controller, PlayerPawn, Reason)
    local exitReason = tostring(Reason or "Unknown") -- 本次退出存档原因
    if not Controller then
        return false, "Controller为空", "invalid"
    end
    local hasAuthority = Controller:HasAuthority() or false -- 当前控制器是否为服务端权威实例
    if not hasAuthority then
        return false, "客户端不执行存档", "no_authority"
    end
    local existingAttempt = Controller._ExitArchiveAttempt -- 当前控制器本次退出的首个存档尝试记录
    if type(existingAttempt) == "table" then
        local target = existingAttempt.Target
        if target then
            -- 同一最终目标：只推进确认，不重建、不刷新 ExitTime、不追加新批。
            local ok, message, code = ControllerExitGame.EnsureFinalTarget(Controller, PlayerPawn, exitReason, nil)
            existingAttempt.Ok = ok == true
            existingAttempt.Message = message
            existingAttempt.Code = code
            return ok == true, message, code
        end
        ugcprint("【ControllerExitGame+RunExitArchiveFlow】分支: 本次退出已由先到入口处理，复用首个结果, FirstReason=" .. tostring(existingAttempt.Reason) .. ", Code=" .. tostring(existingAttempt.Code) .. ", Ok=" .. tostring(existingAttempt.Ok))
        return existingAttempt.Ok == true, existingAttempt.Message, existingAttempt.Code
    end
    -- 保存调用前先占位：任一入口先到后，后到入口不得在宠物销毁后再次构建/冻结/补写。
    local attempt = {
        Reason = exitReason,
        StartedAt = TimeUtils.GetCurrentTimeSec(),
        State = "Running",
        Ok = false,
        Message = "退出存档流程未完成",
        Code = "Running",
    }
    Controller._ExitArchiveAttempt = attempt
    local flowOk, flowError = pcall(function()
        local ok, message, code = ControllerExitGame.EnsureFinalTarget(Controller, PlayerPawn, exitReason, nil)
        local playerUID = UGCGameSystem.GetUIDByPlayerController(Controller)
        attempt.Target = ControllerExitGame.GetFinalTarget(playerUID)
        attempt.Ok = ok == true
        attempt.Message = message
        attempt.Code = code
    end)
    if not flowOk then
        attempt.Ok = false
        attempt.Message = "退出存档流程异常: " .. tostring(flowError)
        attempt.Code = "ExitFlowException"
        ugcprint("【ControllerExitGame+RunExitArchiveFlow】错误: " .. tostring(flowError))
    end
    attempt.State = "Finished"
    ugcprint("【ControllerExitGame+RunExitArchiveFlow】出口: Ok=" .. tostring(attempt.Ok) .. ", Code=" .. tostring(attempt.Code) .. ", Message=" .. tostring(attempt.Message) .. ", Reason=" .. exitReason)
    return attempt.Ok == true, attempt.Message, attempt.Code
end


--- 重连同 UID 读档前确认上一代冻结快照已可见；false 允许登录层有界重提，不标 Stale。
--- 全部委托统一推进函数；确认时回填同一目标凭证，不能只删 pending。
--- @param playerUID number|string 玩家 UID
--- @return boolean 是否已确认交接（无 pending 或读回一致）
--- @return table|nil 已确认的同一份平台读回档
function ControllerExitGame.ResolvePendingExitArchiveForUID(playerUID)
    local uidKey = playerUID and tostring(playerUID) or nil
    if not uidKey then
        return true, nil
    end
    local pending = PendingExitArchives[uidKey]
    local op = ControllerExitGame.GetUnresolvedArchiveOperation(playerUID)
    if not pending and op and op.PetAction then
        -- 新控制器不能再对旧 Pawn 扣物。只交接已核实的提交，交给正常读档流程恢复。
        if op.InFlight or (op.PetContext and op.PetContext.busy) then return false,nil end
        local called, live = pcall(UGCPlayerStateSystem.GetPlayerArchiveData, op.UID)
        if not called then return false,nil end
        live = NormalizeArchiveRootShape(live)
        if type(live) ~= "table" or not ValidateTrustedArchiveShape(live) then return false,nil end
        if not SamePetArchive(live,op.Data) then
            if SamePetArchive(live,op.PetBase) and ControllerExitGame.CancelRejectedPetAction(op,"Rejected") then
                return true,DeepCopyArchiveValue(live)
            end
            return false,nil
        end
        op.State, op.Confirmed = OPERATION_STATE_APPLIED, true
        op.AppliedAt = TimeUtils.GetCurrentTimeSec()
        op.PetContext,op.PetBase,op.Controller = nil,nil,nil
        PruneAppliedArchiveOperations(uidKey)
        return true, DeepCopyArchiveValue(live)
    end
    if not pending then
        return true, nil
    end
    local target = FinalExitTargets[uidKey]
    if not target then
        FinalExitTargets[uidKey] = {
            UID = pending.UID,
            Token = pending.Token,
            BatchId = pending.BatchId,
            Record = pending,
            Confirmed = false,
            LegacyHandoff = true,
            CreatedAt = pending.CreatedAt,
        }
    end
    local advanced, message, code, archiveData = AdvanceFrozenRecord(pending, "LoginResolve", nil)
    if advanced then
        ugcprint("【ControllerExitGame+ResolvePendingExitArchiveForUID】数据: 上代退出批次已确认可见, Batch=" .. tostring(pending.BatchId) .. ", Code=" .. tostring(code))
        return true, archiveData
    end
    ugcprint("【ControllerExitGame+ResolvePendingExitArchiveForUID】分支: 上代退出批次尚未确认, Batch=" .. tostring(pending.BatchId) .. ", Code=" .. tostring(code) .. ", Message=" .. tostring(message))
    return false, nil
end

--- DS 收尾重试全部未解冻结批次；统一委托推进函数，同轮令牌防止与线上目标双写。
--- @param Reason string|nil 重试原因
--- @param roundToken any|nil 同轮推进令牌
--- @return number 已确认交接数
--- @return number 实际遍历的未解批次数
function ControllerExitGame.RetryPendingExitArchives(Reason, roundToken)
    local retried = 0
    local succeeded = 0
    for uidKey, pending in pairs(PendingExitArchives) do
        retried = retried + 1
        local target = FinalExitTargets[uidKey]
        if not target then
            FinalExitTargets[uidKey] = {
                UID = pending.UID,
                Token = pending.Token,
                BatchId = pending.BatchId,
                Record = pending,
                Confirmed = false,
                CreatedAt = pending.CreatedAt,
            }
        end
        local advanced, message, code = AdvanceFrozenRecord(pending, tostring(Reason or "RetryPendingExitArchives"), roundToken)
        if advanced then
            succeeded = succeeded + 1
            ugcprint("【ControllerExitGame+RetryPendingExitArchives】数据: 冻结批次已确认可见, Batch=" .. tostring(pending.BatchId) .. ", Reason=" .. tostring(Reason))
        else
            ugcprint("【ControllerExitGame+RetryPendingExitArchives】分支: 冻结批次尚未确认, Batch=" .. tostring(pending.BatchId) .. ", Code=" .. tostring(code) .. ", State=" .. tostring(pending.State) .. ", Reason=" .. tostring(Reason) .. ", Message=" .. tostring(message))
        end
    end
    return succeeded, retried
end

--- 服务端把全部在线玩家的当前进度落盘一次，兜住 DS 进程异常中断（崩溃 / 被回收）导致的整局进度丢失。
--- 每轮对活跃、仍注册、存档已加载且未退出玩家重新采集当前属性/宠物/背包并真实提交一次；不做跨周期节流。
--- @param Reason string|nil 本次进度快照原因
--- @return number 本轮真实提交（Submitted）的玩家数
--- @return number 本轮实际尝试提交的玩家数
function ControllerExitGame.SnapshotAllOnlinePlayers(Reason)
    local snapshotReason = tostring(Reason or "ProgressSnapshot") -- 本次进度快照原因
    local controllers = ControllerExitGame.GetConnectedControllersSnapshot() -- 本轮参与快照的在线控制器快照
    local submittedCount = 0 -- 本轮真实提交的玩家数
    local attemptedCount = 0 -- 本轮实际尝试提交的玩家数
    local seenUIDKeys = {} -- 本轮 UID 去重表，避免同一玩家重复提交
    for controllerIndex = 1, #controllers do
        local controller = controllers[controllerIndex] -- 当前遍历的玩家控制器
        local controllerValid = controller and UGCObjectUtility.IsObjectValid(controller) or false -- 当前控制器是否仍有效
        if controllerValid and controller:HasAuthority() then
            local playerUID = UGCGameSystem.GetUIDByPlayerController(controller) -- 当前控制器对应的玩家 UID
            local uidReady, uidKey = NormalizeArchivePlayerUID(playerUID) -- UID 是否为可存档有效值及统一键
            if uidReady and seenUIDKeys[uidKey] ~= true then
                seenUIDKeys[uidKey] = true
                local archiveLoaded = controller._PlayerArchiveLoaded == true -- 本轮玩家存档是否已加载
                local exitStarted = controller._ArchiveExitStarted == true -- 服务端退出流程是否已开始
                if archiveLoaded and not exitStarted then
                    attemptedCount = attemptedCount + 1
                    local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(controller) -- 当前控制器关联的 Pawn，快照时可能已失效
                    local callOk, snapshotOk, snapshotMessage, snapshotCode = pcall(ControllerExitGame.SaveAllPlayerArchive, controller, playerPawn, snapshotReason, true) -- 单玩家进度快照结果
                    if callOk and snapshotOk and snapshotCode == "Submitted" then
                        submittedCount = submittedCount + 1
                        ugcprint("【ControllerExitGame+SnapshotAllOnlinePlayers】数据: UID=" .. tostring(playerUID) .. ", IsSnapshot=true, SubmitAttempted=true, ResultCode=" .. tostring(snapshotCode))
                    else
                        ugcprint("【ControllerExitGame+SnapshotAllOnlinePlayers】分支: 单个玩家进度快照未成功，继续处理其他玩家, UID=" .. tostring(playerUID) .. ", IsSnapshot=true, SubmitAttempted=true, CallOk=" .. tostring(callOk) .. ", SnapshotOk=" .. tostring(snapshotOk) .. ", Message=" .. tostring(snapshotMessage) .. ", ResultCode=" .. tostring(snapshotCode))
                    end
                else
                    ugcprint("【ControllerExitGame+SnapshotAllOnlinePlayers】分支: 跳过本轮快照, UID=" .. tostring(playerUID) .. ", IsSnapshot=true, SubmitAttempted=false, ExitStarted=" .. tostring(exitStarted) .. ", ArchiveLoaded=" .. tostring(archiveLoaded))
                end
            end
        end
    end
    ugcprint("【ControllerExitGame+SnapshotAllOnlinePlayers】数据: Submitted=" .. tostring(submittedCount) .. ", Attempted=" .. tostring(attemptedCount) .. ", Reason=" .. tostring(snapshotReason))
    return submittedCount, attemptedCount
end

--- 兼容旧调用名称，内部统一进入一次性最终存档函数。
--- @param Controller userdata 玩家控制器
--- @return boolean 是否保存成功
function ControllerExitGame.SaveControllerArchive(Controller)
    --[[ output log disabled ]]
    local PlayerPawn = Controller and UGCGameSystem.GetPlayerPawnByPlayerController(Controller) or nil -- 控制器当前关联的 Pawn
    local saveResult, saveReason = ControllerExitGame.SaveAllPlayerArchive(Controller, PlayerPawn, "SaveControllerArchive") -- 统一最终存档结果与说明
    --[[ output log disabled ]]
    if saveResult then
        --[[ output log disabled ]]
    else
        ugcprint("【ControllerExitGame+SaveControllerArchive】分支: 统一最终存档失败")
    end
    ugcprint("【ControllerExitGame+SaveControllerArchive】=== [兼容控制器存档调用]完毕：" .. (saveResult and "成功" or "失败") .. " ===")
    return saveResult
end

--- 模式事件兼容入口，直接调用统一最终存档函数。
--- @param ... any 模式事件透传参数
--- @return boolean 是否保存成功
function ControllerExitGame:Execute(...)
    --[[ output log disabled ]]
    local Controller = self.Controller -- 模式事件传入的玩家控制器
    local PlayerPawn = Controller and UGCGameSystem.GetPlayerPawnByPlayerController(Controller) or nil -- 控制器当前关联的玩家 Pawn
    --[[ output log disabled ]]
    if Controller then
        if Controller:HasAuthority() then
            --[[ output log disabled ]]
            -- 离线先走与点击离开按钮相同的设施注销路径，人数归零时由设施自身停止运动。
            local rideCleanupOk = RideOccupancyManager.RemovePlayerFromAllRides(Controller, "ControllerExitGame")
            --[[ output log disabled ]]
            local saveResult, saveReason = ControllerExitGame.RunExitArchiveFlow(Controller, PlayerPawn, "ControllerExitGameModeEvent") -- 与 Controller EndPlay 共用的退出存档分流：先保存，再销毁宠物
            --[[ output log disabled ]]
            -- 存档完成后统一销毁该玩家名下宠物：宠物是独立复制 Actor，不随 Pawn 销毁，必须服务端显式销毁才对所有客户端生效。
            local petsDestroyedOk, destroyedPetCount = ControllerExitGame.DestroyPlayerPets(Controller, "ControllerExitGameModeEvent") -- 宠物销毁结果与实际销毁数量
            ugcprint("【ControllerExitGame+Execute】关键数据: 宠物销毁OK=" .. tostring(petsDestroyedOk) .. ", 数量=" .. tostring(destroyedPetCount))
            ugcprint("【ControllerExitGame+Execute】=== [处理控制器退出存档]完毕：" .. (saveResult and "成功" or "失败") .. " ===")
            return saveResult
        else
            --[[ output log disabled ]]
        end
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    return false
end

return ControllerExitGame
