-- 新手教程奖励持久状态模块。
-- 负责把「已领养 / 待结算 / 已结算」以及宠物、金币两项独立结果写入玩家整档，
-- 供服务端 RPC 与登录读档恢复共同复用；不负责 UI 展示与具体宠物动画。

local NewPlayerTutorialRewardState = {} -- 新手教程奖励持久状态模块表

local ARCHIVE_KEY = "NewPlayerTutorialState" -- 玩家整档中的教程奖励状态键
local VERSION = 1 -- 当前状态结构版本
local TUTORIAL_PET_PATH = "Asset/Blueprint/Prefabs/Monsters/nuilai/nuilai1.nuilai1_C" -- 新手教程固定宠物蓝图相对路径
local TUTORIAL_PET_NAME = "牛来" -- 新手教程固定宠物展示名称
local TUTORIAL_PET_MODEL_NAME = "nuilai1" -- 牛来的Pet3D展示资源名
local TUTORIAL_PET_ID = 1053 -- 牛来在 PetData 配置表中的真实行号
local TUTORIAL_GOLD_REWARD = 10000 -- 完成或跳过教程的一次性金币奖励
local TUTORIAL_GOLD_OPERATION_ID = "tutorial-gold:v1" -- 教程金币一次性操作稳定 ID（UID 作用域内）
local VALID_CLAIM_REASONS = { complete = true, skip = true } -- 合法领奖原因
local PET_STATUS_VALUES = { none = true, pending = true, spawning = true, granted = true, review = true } -- 宠物状态合法值
local GOLD_STATUS_VALUES = { none = true, pending = true, applying = true, granted = true, review = true } -- 金币状态合法值

NewPlayerTutorialRewardState.GOLD_OPERATION_ID = TUTORIAL_GOLD_OPERATION_ID -- 供登录恢复识别同一金币操作

--- 获取当前服务器时间（失败返回 0，不阻断状态写入）。
--- @return number 服务器秒级时间戳
local function NowSeconds()
    local ok, value = pcall(function()
        return UGCGameSystem.GetServerTimeSec()
    end)
    if ok then
        return tonumber(value) or 0
    end
    return 0
end

--- 延迟加载最终存档模块，避免模块加载阶段形成循环依赖。
--- @return table|nil ControllerExitGame 模块
local function GetControllerExitGame()
    local ok, module = pcall(require, "Script.gamemode.ControllerExitGame")
    if ok and type(module) == "table" then
        return module
    end
    return nil
end

--- 获取当前控制器对应的 UID。
--- @param Controller userdata 玩家控制器
--- @return number|string|nil UID
local function GetControllerUID(Controller)
    if not Controller then
        return nil
    end
    local ok, uid = pcall(function()
        return UGCGameSystem.GetUIDByPlayerController(Controller)
    end)
    if ok then
        return uid
    end
    return nil
end

--- 严格读取玩家整档；非 table 一律视为尚未就绪。
--- @param Controller userdata 玩家控制器
--- @return table|nil archive 存档表
--- @return string|nil errorReason 失败原因
--- @return number|string|nil uid 当前 UID
function NewPlayerTutorialRewardState.ReadArchive(Controller)
    local uid = GetControllerUID(Controller)
    if not uid then
        return nil, "NoUID", nil
    end
    local ControllerExitGame = GetControllerExitGame()
    if not ControllerExitGame then
        return nil, "ArchiveReaderUnavailable", uid
    end
    local archive, readCode = ControllerExitGame.ReadTrustedPlayerArchive(Controller, "TutorialReward", { UID = uid })
    if readCode == "TrustedArchive" and type(archive) == "table" then
        return archive, nil, uid
    end
    if readCode == "UnverifiedBootstrap" then
        -- 未知空读保留既有新号教程兼容分支，但显式标记未验证，不宣称平台已确证新号。
        Controller._ArchiveBootstrapUnverified = true
        return {}, nil, uid
    end
    return nil, "ArchiveReadBlocked:" .. tostring(readCode), uid
end

--- 归一化单个状态字段。
--- @param value any 原始值
--- @param allowed table 合法值集合
--- @param fallback string 非法或缺失时的默认值
--- @return string 归一化后的状态
local function NormalizeStatus(value, allowed, fallback)
    local text = value ~= nil and tostring(value) or ""
    if allowed[text] then
        return text
    end
    return fallback
end

--- 归一化教程奖励状态；无任何已知字段时返回 nil，旧档不得被推断成新状态。
--- @param raw table|nil 存档中的原始状态
--- @return table|nil state 归一化后的状态
function NewPlayerTutorialRewardState.Normalize(raw)
    if type(raw) ~= "table" then
        return nil
    end
    local stage = raw.Stage ~= nil and tostring(raw.Stage) or ""
    local claimReason = raw.ClaimReason ~= nil and tostring(raw.ClaimReason) or nil
    if claimReason ~= nil and not VALID_CLAIM_REASONS[claimReason] then
        claimReason = nil
    end
    if stage ~= "adopted" and stage ~= "pending" and stage ~= "granted" then
        if raw.PetStatus == nil and raw.GoldStatus == nil and claimReason == nil then
            return nil
        end
        stage = claimReason ~= nil and "pending" or "adopted"
    end
    local fallbackPetStatus = stage == "granted" and "granted" or (stage == "pending" and "pending" or "none")
    local fallbackGoldStatus = stage == "granted" and "granted" or (stage == "pending" and "pending" or "none")
    local state = {} -- 归一化后的状态副本
    for key, value in pairs(raw) do
        state[key] = value
    end
    state.GuideStep = math.max(0, math.min(7, math.floor(tonumber(raw.GuideStep) or 0)))
    state.GuideIncome = math.max(0, math.floor(tonumber(raw.GuideIncome) or 0))
    state.Version = VERSION
    state.Stage = stage
    state.ClaimReason = claimReason
    state.PetStatus = NormalizeStatus(raw.PetStatus, PET_STATUS_VALUES, fallbackPetStatus)
    state.GoldStatus = NormalizeStatus(raw.GoldStatus, GOLD_STATUS_VALUES, fallbackGoldStatus)
    state.PetPath = tostring(raw.PetPath or TUTORIAL_PET_PATH)
    state.PetName = tostring(raw.PetName or TUTORIAL_PET_NAME)
    state.PetID = tonumber(raw.PetID) or TUTORIAL_PET_ID
    state.CreatedAt = tonumber(raw.CreatedAt) or 0
    state.UpdatedAt = tonumber(raw.UpdatedAt) or 0
    state.CompletedAt = tonumber(raw.CompletedAt) or 0
    if type(raw.PetHatch) ~= "table" then
        state.PetHatch = nil
    end
    return state
end

--- 构造首次领养成功后、教程尚未结束的初始状态。
--- @param petInfo table|nil 首次领养宠物信息（Path/Name/ModelName）
--- @return table state 新状态
function NewPlayerTutorialRewardState.NewAdopted(petInfo)
    local now = NowSeconds()
    local petPath = petInfo and tostring(petInfo.Path or "") or TUTORIAL_PET_PATH
    local petName = petInfo and tostring(petInfo.Name or "") or TUTORIAL_PET_NAME
    return NewPlayerTutorialRewardState.Normalize({
        Version = VERSION,
        Stage = "adopted",
        ClaimReason = nil,
        PetStatus = "none",
        GoldStatus = "none",
        PetPath = petPath ~= "" and petPath or TUTORIAL_PET_PATH,
        PetName = petName ~= "" and petName or TUTORIAL_PET_NAME,
        PetID = TUTORIAL_PET_ID,
        CreatedAt = now,
        UpdatedAt = now,
        CompletedAt = 0,
    })
end

--- 把状态同步到控制器运行态（包含旧字段兼容）。
--- @param Controller userdata 玩家控制器
--- @param state table|nil 状态
--- @return table|nil state 归一化后的状态
function NewPlayerTutorialRewardState.SetControllerState(Controller, state)
    if not Controller then
        return nil
    end
    local normalized = NewPlayerTutorialRewardState.Normalize(state)
    Controller._NewPlayerTutorialRewardState = normalized
    if normalized then
        Controller._NewPlayerTutorialRewardEligible = true
        Controller._NewPlayerTutorialRewardGranted = normalized.Stage == "granted"
    end
    return normalized
end

--- 读取控制器运行态中的教程奖励状态。
--- @param Controller userdata 玩家控制器
--- @return table|nil state 归一化后的状态
function NewPlayerTutorialRewardState.Get(Controller)
    if not Controller then
        return nil
    end
    return NewPlayerTutorialRewardState.Normalize(Controller._NewPlayerTutorialRewardState)
end

--- 基于最新整档修改状态并提交；mutator 返回 false 时放弃提交。
--- mutator 同时收到最新整档表，可在同一次保存里写入 PetData 等关联字段。
--- @param Controller userdata 玩家控制器
--- @param reason string 保存原因
--- @param mutator function 接收状态与整档，返回新状态或 false
--- @return boolean ok 是否提交并回读成功
--- @return string|nil errorReason 失败原因
--- @return table|nil persisted 回读后的状态
function NewPlayerTutorialRewardState.Mutate(Controller, reason, mutator)
    if type(mutator) ~= "function" then
        return false, "InvalidMutator", nil
    end
    local ControllerExitGame = GetControllerExitGame()
    if not ControllerExitGame then
        return false, "ControllerExitGameUnavailable", nil
    end
    local archive, readError = NewPlayerTutorialRewardState.ReadArchive(Controller)
    if not archive then
        return false, tostring(readError or "ArchiveNotReady"), nil
    end
    local initialState = NewPlayerTutorialRewardState.Normalize(archive[ARCHIVE_KEY]) or NewPlayerTutorialRewardState.Get(Controller)
    if not initialState then
        initialState = NewPlayerTutorialRewardState.NewAdopted(nil)
    end
    local finalState = initialState -- 本次实际写入的状态
    local mutatorRejected = false -- 业务修改器是否主动拒绝
    local writeReason = tostring(reason or "NewPlayerTutorialState")
    local ok, writeError = ControllerExitGame.UpdatePlayerArchive(Controller, writeReason, function(latestData)
        if type(latestData) ~= "table" then
            return false
        end
        if not NewPlayerTutorialRewardState.IncludeFirstPet(Controller, latestData) then return false end
        local current = NewPlayerTutorialRewardState.Normalize(latestData[ARCHIVE_KEY]) or finalState
        local mutateResult = mutator(current, latestData)
        if mutateResult == false then
            mutatorRejected = true
            return false
        end
        if type(mutateResult) == "table" then
            current = mutateResult
        end
        current = NewPlayerTutorialRewardState.Normalize(current)
        if not current then
            mutatorRejected = true
            return false
        end
        current.UpdatedAt = NowSeconds()
        latestData[ARCHIVE_KEY] = current
        latestData["FirstAdoptPet"] = false
        finalState = current
        return true
    end, true)
    if not ok then
        if mutatorRejected then
            return false, "MutatorRejected", nil
        end
        return false, tostring(writeError or "WriteFailed"), nil
    end
    local persistedArchive, verifyError = NewPlayerTutorialRewardState.ReadArchive(Controller)
    if not persistedArchive then
        return false, "VerifyReadFailed:" .. tostring(verifyError or ""), nil
    end
    local persisted = NewPlayerTutorialRewardState.Normalize(persistedArchive[ARCHIVE_KEY])
    if not persisted then
        return false, "VerifyMissing", nil
    end
    if persisted.Stage ~= finalState.Stage
        or persisted.GuideStep ~= finalState.GuideStep
        or persisted.GuideIncome ~= finalState.GuideIncome
        or tostring(persisted.ClaimReason or "") ~= tostring(finalState.ClaimReason or "")
        or persisted.PetStatus ~= finalState.PetStatus
        or persisted.GoldStatus ~= finalState.GoldStatus then
        return false, "VerifyMismatch", persisted
    end
    Controller._TutorialFirstPetPath = nil
    NewPlayerTutorialRewardState.SetControllerState(Controller, persisted)
    return true, nil, persisted
end

--- 严格提交一个完整状态并回读校验；提交调用未明确失败不等于回读成功。
--- @param Controller userdata 玩家控制器
--- @param state table 待提交状态
--- @param reason string 保存原因
--- @return boolean ok 是否提交且回读一致
--- @return string|nil errorReason 失败原因
--- @return table|nil persisted 回读后的状态
function NewPlayerTutorialRewardState.Write(Controller, state, reason)
    local normalized = NewPlayerTutorialRewardState.Normalize(state)
    if not normalized then
        return false, "InvalidState", nil
    end
    return NewPlayerTutorialRewardState.Mutate(Controller, reason, function()
        return normalized
    end)
end

--- 获取数组容器长度：兼容纯 Lua table、ULuaArrayHelper（userdata，官方用法 :Num()）与 # 运算符。
--- @param container any 数组容器
--- @return number count 元素数量（无法取得时返回 0）
local function GetContainerCount(container)
    if container == nil then
        return 0
    end
    local numOk, numCount = pcall(function()
        return container:Num() -- ULuaArrayHelper 官方取长度方法
    end)
    if numOk and type(numCount) == "number" and numCount > 0 then
        return numCount
    end
    local hashOk, hashCount = pcall(function()
        return #container
    end)
    if hashOk and type(hashCount) == "number" and hashCount > 0 then
        return hashCount
    end
    return 0
end

--- 扫描纯 Lua 宠物记录中是否已有目标路径。
--- @param records table|nil 宠物记录数组
--- @param targetPetPath string 目标路径
--- @return boolean owned 是否存在
local function HasPetPath(records, targetPetPath)
    if records == nil then
        return false
    end
    local targetPath = tostring(targetPetPath or "") -- 目标路径统一转字符串
    if targetPath == "" then
        return false -- 空路径不做匹配
    end
    local count = GetContainerCount(records) -- 容器元素数量（兼容 ULuaArrayHelper）
    if count <= 0 then
        return false
    end
    for index = 1, count do
        local itemOk, record = pcall(function()
            return records[index]
        end)
        if itemOk and record ~= nil then
            -- PetDataStrct 元素是引擎 UStruct 句柄（userdata），旧实现用 type(record)=="table" 过滤会全部漏掉。
            local fieldOk, recordPath = pcall(function()
                return record.Path or nil
            end)
            if fieldOk and tostring(recordPath or "") == targetPath then
                return true
            end
        end
    end
    return false
end

--- 判断当前整档或运行态是否已经存在目标宠物。
--- @param Controller userdata 玩家控制器
--- @param archive table|nil 最新整档
--- @param targetPetPath string 目标路径
--- @return boolean exists 是否存在
--- @return boolean queryOk 查询是否完整（false 时禁止生成）
function NewPlayerTutorialRewardState.HasPet(Controller, archive, targetPetPath)
    if type(archive) == "table" and HasPetPath(archive.PetData, targetPetPath) then
        return true, true
    end
    local scanOk, runtimeOwned = pcall(function()
        return HasPetPath(Controller and Controller.PetDataStrct, targetPetPath)
    end)
    if not scanOk then
        return false, false
    end
    return runtimeOwned == true, true
end

--- 发送教程宠物开蛋动画；成功发出后才把 NotifyState 标记为 Sent。
--- @param Controller userdata 玩家控制器
--- @return boolean sent 是否已发出
function NewPlayerTutorialRewardState.SendPetHatch(Controller)
    local state = NewPlayerTutorialRewardState.Get(Controller)
    if not state or type(state.PetHatch) ~= "table" then
        return true
    end
    if tostring(state.PetHatch.NotifyState or "") == "Sent" then
        return true
    end
    local hatch = state.PetHatch
    local sendOk = pcall(function()
        UnrealNetwork.CallUnrealRPC(
            Controller,
            Controller,
            "FWDRPC_Call",
            "ClientOpenChongWuChouQu",
            hatch.ModelName or TUTORIAL_PET_MODEL_NAME,
            hatch.PetName or state.PetName or TUTORIAL_PET_NAME,
            false,
            hatch.EventID
        )
    end)
    if not sendOk then
        ugcprint("【NewPlayerTutorialRewardState+SendPetHatch】错误: 宠物开蛋动画RPC发送失败, self=" .. tostring(Controller))
        return false
    end
    local mutateOk, mutateError = NewPlayerTutorialRewardState.Mutate(Controller, "TutorialPetHatchSent", function(latestState)
        if type(latestState.PetHatch) == "table" then
            latestState.PetHatch.NotifyState = "Sent"
        end
        return latestState
    end)
    if not mutateOk then
        ugcprint("【NewPlayerTutorialRewardState+SendPetHatch】警告: 动画已发出但 Sent 状态回写失败, Error=" .. tostring(mutateError))
    end
    return true
end

--- 把已确认教程金币绝对投影到运行时；复核 owner/token/Pawn，旧回调不得写回新会话。
--- @param Controller userdata 玩家控制器
--- @param applyPlan table 冻结投影计划（Gold/UID）
--- @param token number|nil session token
--- @return boolean 是否完成
--- @return string 说明
local function ApplyTutorialGoldRuntime(Controller, applyPlan, token)
    if type(applyPlan) ~= "table" then
        return false, "invalid_plan"
    end
    if not Controller or not Controller:HasAuthority() then
        return false, "NoAuthority"
    end
    local pawnOk, playerPawn = pcall(function()
        return UGCGameSystem.GetPlayerPawnByPlayerController(Controller)
    end)
    if not pawnOk or not playerPawn then
        return false, "PlayerPawnMissing"
    end
    local uidOk, currentUID = pcall(function()
        return UGCGameSystem.GetUIDByPlayerController(Controller)
    end)
    if not uidOk then
        return false, "UIDUnavailable"
    end
    if applyPlan.UID ~= nil and tostring(currentUID) ~= tostring(applyPlan.UID) then
        return false, "OwnerChanged"
    end
    local ExpLevelUp = require("Script.gamemode.ExpLevelUp")
    if token ~= nil and ExpLevelUp.GetSessionToken(Controller) ~= token then
        return false, "SessionChanged"
    end
    local setOk, setError = pcall(function()
        UGCAttributeSystem.SetGameAttributeValue(playerPawn, "Gold", applyPlan.Gold)
    end)
    if not setOk then
        return false, "GoldApplyFailed:" .. tostring(setError)
    end
    return true, "applied"
end

-- 在收入检查点和手动领奖时保存服务端实时余额。重登恢复沿用已确认的存档余额。
local function SnapshotTutorialGold(pc, data)
    local ok, value = pcall(function()
        local pawn = UGCGameSystem.GetPlayerPawnByPlayerController(pc)
        if pawn then return UGCAttributeSystem.GetGameAttributeValue(pawn, "Gold") end
    end)
    local gold = ok and tonumber(value)
    if not gold or not (gold >= 0 and gold < math.huge) then return false end
    data.PlayerAttributes = data.PlayerAttributes or {}
    data.PlayerAttributes.Gold = gold
    return true
end

--- 发放一次性教程金币；GoldAfter 与 GoldStatus 同档确认后绝对投影，不再运行时 Add 后只写状态。
--- 同 operationID 重入只推进/投影，不重新计算余额；历史 applying/review 不因无新 journal 重复发。
--- @param Controller userdata 玩家控制器
--- @param state table 当前状态
--- @return boolean ok 是否已确认到账并持久化
--- @return string reason 结果说明
local function GrantGold(Controller, state)
    local ControllerExitGame = GetControllerExitGame()
    if not ControllerExitGame then
        return false, "ControllerExitGameUnavailable"
    end
    local ExpLevelUp = require("Script.gamemode.ExpLevelUp")
    local token = ExpLevelUp.GetSessionToken(Controller)
    local operationID = TUTORIAL_GOLD_OPERATION_ID
    -- 已有冻结操作必须先推进/投影，即使存档读回已显示 granted；否则会漏掉 Confirmed→Applied。
    local existing = ControllerExitGame.GetArchiveOperation(Controller, operationID)
    if existing then
        local confirmed, advanceCode = ControllerExitGame.AdvanceArchiveOperation(Controller, operationID, token, nil)
        if not confirmed then
            return false, "GoldProcessing:" .. tostring(advanceCode)
        end
        local applyOk, applyReason = ApplyTutorialGoldRuntime(Controller, existing.ApplyPlan, token)
        if not applyOk then
            return false, "GoldApplyPending:" .. tostring(applyReason)
        end
        local marked, markReason = ControllerExitGame.MarkArchiveOperationApplied(Controller, operationID, token)
        if not marked then
            return false, "GoldMarkFailed:" .. tostring(markReason)
        end
        state.GoldStatus = "granted"
        state.GoldAfter = existing.ApplyPlan.Gold
        state.GoldGrantedAt = NowSeconds()
        NewPlayerTutorialRewardState.SetControllerState(Controller, state)
        Controller._NewPlayerTutorialGoldAdded = false
        return true, "granted"
    end
    if state.GoldStatus == "granted" then
        return true, "already_granted"
    end
    if state.GoldStatus == "review" then
        return false, "GoldReview"
    end
    if Controller._NewPlayerTutorialGoldAdded == true then
        state.GoldStatus = "granted"
        state.GoldGrantedAt = NowSeconds()
        local saveOk, saveError = NewPlayerTutorialRewardState.Write(Controller, state, "TutorialGoldResave")
        if not saveOk then
            return false, "GoldResaveFailed:" .. tostring(saveError)
        end
        NewPlayerTutorialRewardState.SetControllerState(Controller, state)
        Controller._NewPlayerTutorialGoldAdded = false
        return true, "granted"
    end
    if state.GoldStatus == "applying" then
        -- 没有同操作记录：可能是旧版本/跨 DS 遗留，保守转 review，不重复发。
        state.GoldStatus = "review"
        NewPlayerTutorialRewardState.Write(Controller, state, "TutorialGoldUncertain")
        return false, "GoldUncertain"
    end

    -- 先写 applying（普通写；操作尚未创建，不会被未决操作门禁挡）。
    state.GoldStatus = "applying"
    state.GoldRequested = TUTORIAL_GOLD_REWARD
    local beginOk, beginError = NewPlayerTutorialRewardState.Write(Controller, state, "TutorialGoldBegin")
    if not beginOk then
        return false, "GoldStateWriteFailed:" .. tostring(beginError)
    end
    local buildFn = function(latestData, readContext)
        local attributes = type(latestData.PlayerAttributes) == "table" and latestData.PlayerAttributes or nil
        if type(attributes) ~= "table" then
            return nil, nil, "attributes_missing"
        end
        local beforeGold = tonumber(attributes.Gold)
        if beforeGold == nil then
            return nil, nil, "gold_invalid"
        end
        local afterGold = beforeGold + TUTORIAL_GOLD_REWARD
        local payload = ControllerExitGame.DeepCopyArchiveValue(latestData)
        payload.PlayerAttributes.Gold = afterGold
        local latestState = NewPlayerTutorialRewardState.Normalize(latestData[ARCHIVE_KEY]) or state
        latestState.GoldStatus = "granted"
        latestState.GoldRequested = TUTORIAL_GOLD_REWARD
        latestState.GoldBefore = beforeGold
        latestState.GoldAfter = afterGold
        latestState.GoldGrantedAt = NowSeconds()
        payload[ARCHIVE_KEY] = latestState
        local applyPlan = {
            UID = readContext and readContext.UID or nil,
            Gold = afterGold,
            BeforeGold = beforeGold,
        }
        return payload, applyPlan, "tutorial_gold"
    end
    local record, prepareCode = ControllerExitGame.PrepareArchiveOperation(Controller, operationID, "TutorialGold", buildFn, token)
    if record == nil then
        return false, "GoldPrepareFailed:" .. tostring(prepareCode)
    end
    local confirmed, advanceCode = ControllerExitGame.AdvanceArchiveOperation(Controller, operationID, token, nil)
    if not confirmed then
        return false, "GoldProcessing:" .. tostring(advanceCode)
    end
    local applyOk, applyReason = ApplyTutorialGoldRuntime(Controller, record.ApplyPlan, token)
    if not applyOk then
        return false, "GoldApplyPending:" .. tostring(applyReason)
    end
    local marked, markReason = ControllerExitGame.MarkArchiveOperationApplied(Controller, operationID, token)
    if not marked then
        return false, "GoldMarkFailed:" .. tostring(markReason)
    end
    state.GoldStatus = "granted"
    state.GoldAfter = record.ApplyPlan.Gold
    state.GoldGrantedAt = NowSeconds()
    NewPlayerTutorialRewardState.SetControllerState(Controller, state)
    Controller._NewPlayerTutorialGoldAdded = false
    return true, "granted"
end

--- 完成或跳过教程后的统一结算入口；宠物与金币各自幂等、互不重放。
--- @param Controller userdata 玩家控制器
--- @param claimReason string complete / skip
--- @param source string 调用来源，仅用于日志
--- @return boolean ok 宠物与金币是否都已结算
--- @return string reason 结果说明
--- @return string petStatus 宠物状态
--- @return string goldStatus 金币状态
function NewPlayerTutorialRewardState.Claim(Controller, claimReason, source)
    local reason = tostring(claimReason or "")
    local sourceText = tostring(source or "Unknown")
    if not VALID_CLAIM_REASONS[reason] then
        return false, "InvalidReason", "unknown", "unknown"
    end
    local hasAuthority = Controller and Controller:HasAuthority() or false
    if not hasAuthority then
        return false, "NoAuthority", "unknown", "unknown"
    end
    if Controller._PlayerArchiveLoaded ~= true then
        return false, "ArchiveNotReady", "unknown", "unknown"
    end
    if Controller._ArchiveExitStarted == true then
        return false, "ExitStarted", "unknown", "unknown"
    end

    local archive, readError = NewPlayerTutorialRewardState.ReadArchive(Controller)
    if not archive then
        return false, tostring(readError or "ArchiveNotReady"), "unknown", "unknown"
    end
    local state = NewPlayerTutorialRewardState.Normalize(archive[ARCHIVE_KEY]) or NewPlayerTutorialRewardState.Get(Controller)
    if not state then
        if Controller._NewPlayerTutorialRewardEligible == true then
            state = NewPlayerTutorialRewardState.NewAdopted(nil)
        else
            ugcprint("【NewPlayerTutorialRewardState+Claim】分支: 旧档没有教程奖励状态，拒绝推断资格, Source=" .. sourceText)
            return false, "NotEligible", "none", "none"
        end
    end

    NewPlayerTutorialRewardState.SetControllerState(Controller, state)
    if state.Stage == "granted" and state.PetStatus == "granted" and state.GoldStatus == "granted" then
        ugcprint("【NewPlayerTutorialRewardState+Claim】分支: 教程奖励已结算，幂等返回, Source=" .. sourceText)
        return true, "already_granted", state.PetStatus, state.GoldStatus
    end
    -- 同 UID 已有冻结金币操作时不得再写 prepare/finalize 普通档：先续接该操作，避免门禁自挡。
    local ControllerExitGame = GetControllerExitGame()
    local pendingGoldOperation = ControllerExitGame and ControllerExitGame.GetArchiveOperation(Controller, TUTORIAL_GOLD_OPERATION_ID) or nil
    local hasPendingGoldOperation = pendingGoldOperation ~= nil and pendingGoldOperation.State ~= "Applied"
    if state.ClaimReason ~= nil and state.ClaimReason ~= reason then
        ugcprint("【NewPlayerTutorialRewardState+Claim】分支: 保留首次领奖原因, Saved=" .. tostring(state.ClaimReason) .. ", Request=" .. reason)
    else
        state.ClaimReason = reason
    end
    state.Stage = "pending"
    if state.PetStatus == "none" then
        state.PetStatus = "pending"
    end
    if state.GoldStatus == "none" then
        state.GoldStatus = "pending"
    end
    if not hasPendingGoldOperation then
        local prepareOk, prepareError = NewPlayerTutorialRewardState.Mutate(Controller, "TutorialClaimPrepare", function(_, data)
            if state.GoldStatus == "pending" then
                if sourceText == "TutorialPanel" then
                    if not SnapshotTutorialGold(Controller, data) then return false end
                elseif not tonumber(data.PlayerAttributes and data.PlayerAttributes.Gold) then
                    return false
                end
            end
            return state
        end)
        if not prepareOk then
            ugcprint("【NewPlayerTutorialRewardState+Claim】错误: 领奖前状态持久化失败，拒绝发奖, Error=" .. tostring(prepareError))
            return false, "PrepareWriteFailed:" .. tostring(prepareError), state.PetStatus, state.GoldStatus
        end
    else
        ugcprint("【NewPlayerTutorialRewardState+Claim】分支: 已有冻结金币操作，跳过领奖前整档写, State=" .. tostring(pendingGoldOperation.State))
    end

    -- 宠物：已有、已发放或 Review 均不重复生成；金币操作未决时先不生成宠物，避免与冻结整档写冲突。
    local petState = NewPlayerTutorialRewardState.Get(Controller) or state
    if not hasPendingGoldOperation and petState.PetStatus ~= "granted" and petState.PetStatus ~= "review" then
        local petOk, petResult, petReason = pcall(function()
            local NewPlayerTutorialPetReward = require("Script.Function.NewPlayerTutorialPetReward")
            return NewPlayerTutorialPetReward.Grant(Controller)
        end)
        ugcprint("【NewPlayerTutorialRewardState+Claim】关键数据: 宠物发放结果, CallOk=" .. tostring(petOk) .. ", Result=" .. tostring(petResult) .. ", Reason=" .. tostring(petReason))
    end

    -- 金币：独立结算，不因宠物失败重放；已有冻结操作时 GrantGold 只推进/投影，不重新计算余额。
    local goldState = NewPlayerTutorialRewardState.Get(Controller) or petState
    if hasPendingGoldOperation or (goldState.GoldStatus ~= "granted" and goldState.GoldStatus ~= "review") then
        local goldOk, goldReason = GrantGold(Controller, goldState)
        ugcprint("【NewPlayerTutorialRewardState+Claim】关键数据: 金币发放结果, Ok=" .. tostring(goldOk) .. ", Reason=" .. tostring(goldReason))
    end

    local finalState = NewPlayerTutorialRewardState.Get(Controller) or goldState
    local petSatisfied = finalState.PetStatus == "granted"
    local goldSatisfied = finalState.GoldStatus == "granted"
    if petSatisfied and goldSatisfied then
        finalState.Stage = "granted"
        finalState.CompletedAt = NowSeconds()
    else
        finalState.Stage = "pending"
    end
    local finalized = false
    local unresolvedAfter = ControllerExitGame and ControllerExitGame.GetUnresolvedArchiveOperation(GetControllerUID(Controller)) or nil
    if unresolvedAfter == nil then
        local finalOk, finalError = NewPlayerTutorialRewardState.Write(Controller, finalState, "TutorialClaimFinalize")
        finalized = finalOk
        if not finalOk then
            ugcprint("【NewPlayerTutorialRewardState+Claim】错误: 最终状态保存失败，下次请求继续收敛, Error=" .. tostring(finalError))
        end
    else
        ugcprint("【NewPlayerTutorialRewardState+Claim】分支: 金币操作仍未完成，跳过最终整档写, OperationID=" .. tostring(unresolvedAfter.OperationID) .. ", State=" .. tostring(unresolvedAfter.State))
    end
    local resultOk = finalized and petSatisfied and goldSatisfied
    local resultReason = resultOk and "granted" or "partial"
    ugcprint("【NewPlayerTutorialRewardState+Claim】出口: Ok=" .. tostring(resultOk) .. ", Reason=" .. resultReason .. ", Pet=" .. tostring(finalState.PetStatus) .. ", Gold=" .. tostring(finalState.GoldStatus) .. ", Source=" .. sourceText)
    return resultOk, resultReason, finalState.PetStatus, finalState.GoldStatus
end

--- 通知客户端恢复教程入口（已领养、未结束）。
--- @param Controller userdata 玩家控制器
--- @return boolean sent 是否已发出
-- 首宠和已领养标记同时提交；首次写入失败时保留路径，在下一次进度写入时补齐。
function NewPlayerTutorialRewardState.IncludeFirstPet(pc, data)
    local path = pc._TutorialFirstPetPath
    if not path then return true end
    local snapshot, ok = GetControllerExitGame().BuildPetDataSnapshot(pc, data.PetData)
    if not ok or type(snapshot) ~= "table" then return false end
    for _, item in pairs(snapshot) do
        if item.Path == path then
            data.PetData = snapshot
            return true
        end
    end
    return false
end

-- 只从服务端已确认的行为推进，旧档缺少 GuideStep 时从欢迎页开始。
local areas = {"Feed","Clean","Play","Work","Work","SurpriseBox"}
function NewPlayerTutorialRewardState.RequiredStep(pc)
    local state=pc and pc._NewPlayerTutorialRewardState
    if state and state.Stage=="adopted" then return tonumber(state.GuideStep) or 0 end
end

function NewPlayerTutorialRewardState.Pick(pc,area,index)
    local step=NewPlayerTutorialRewardState.RequiredStep(pc)
    if not step or not pc:HasAuthority() or step<1 or step>5 or areas[step]~=area then return false end
    local row=type(index)=="number" and pc.WarehouseData and pc.WarehouseData[index]
    if not row or not row.PetActor then return false end
    pc._TutorialPick={area=area,pet=row.PetActor}
    if step==4 then NewPlayerTutorialRewardState.Checkpoint(pc,"WorkChoice") end
    return true
end

function NewPlayerTutorialRewardState.CanSubmit(pc,area,pet)
    local step=NewPlayerTutorialRewardState.RequiredStep(pc)
    if not step then return true end
    local pick=pc._TutorialPick
    return step~=4 and areas[step]==area and pick~=nil and pick.area==area and pick.pet==pet
end

function NewPlayerTutorialRewardState.CanTravel(pc,area)
    local step=NewPlayerTutorialRewardState.RequiredStep(pc)
    return step~=nil and (step==0 and area=="Feed" or areas[step]==area)
end

local transitions = {
    Feed = {1,2}, Clean = {2,3}, Play = {3,4}, WorkChoice = {4,5},
    Work = {5,6}, Income = {6,7}, Start = {0,1},
}
function NewPlayerTutorialRewardState.Checkpoint(pc, event, amount)
    if not pc or not pc:HasAuthority() or not pc._PlayerArchiveLoaded or pc._ArchiveExitStarted then return false end
    local edge = transitions[event]
    local current = pc._NewPlayerTutorialRewardState
    if not edge or not current or current.Stage ~= "adopted" then return false end
    local step = tonumber(current.GuideStep) or 0
    if step < edge[1] or step >= edge[2] then return false end
    if event == "Income" and (tonumber(amount) or 0) <= 0 then return false end
    if event=="Work" or event=="WorkChoice" or event=="Feed" or event=="Clean" or event=="Play" then
        local pick=pc._TutorialPick
        if not pick or not pick.pet or pick.area~=areas[step] then return false end
    end
    if event~="WorkChoice" then pc._TutorialPick=nil end
    local function advance(state, data)
        if state.Stage ~= "adopted" or state.GuideStep >= edge[2] then return false end
        state.GuideStep = edge[2]
        if event == "Income" then
            state.GuideIncome = amount
            if data then SnapshotTutorialGold(pc, data) end
        end
        return state
    end
    local called, ok, err = pcall(NewPlayerTutorialRewardState.Mutate, pc, "TutorialStep" .. event, advance)
    if not called then err, ok = ok, false end
    if not ok then
        -- 只更新内存进度，沿用退出整档合并兜底，不覆盖已进入领奖流程的记录。
        if current == pc._NewPlayerTutorialRewardState then advance(current) end
        ugcprint("【Tutorial+Checkpoint】即时存档未确认 " .. event .. " " .. tostring(err))
    end
    return ok
end

local function SendResumeTutorial(Controller)
    local progress = NewPlayerTutorialRewardState.Get(Controller)
    local ok = pcall(function()
        UnrealNetwork.CallUnrealRPC(Controller, Controller, "FWDRPC_Call", "ClientResumeTutorialAfterAdopt", progress.GuideStep, progress.GuideIncome)
    end)
    return ok
end

--- 通知客户端发奖结果（成功或可重试的未完成）。
--- @param Controller userdata 玩家控制器
--- @param ok boolean 是否全部完成
--- @param reason string 结果说明
--- @param petStatus string 宠物状态
--- @param goldStatus string 金币状态
--- @return boolean sent 是否已发出
local function SendClaimResult(Controller, ok, reason, petStatus, goldStatus)
    local sendOk = pcall(function()
        UnrealNetwork.CallUnrealRPC(
            Controller,
            Controller,
            "FWDRPC_Call",
            "ClientTutorialRewardResult",
            ok == true,
            tostring(reason or ""),
            tostring(petStatus or ""),
            tostring(goldStatus or "")
        )
    end)
    return sendOk
end

--- 已完成教程（pending/granted）但当前实际没有牛来时，只补宠物，不触碰金币结算状态。
--- 旧档无新状态、adopted 未完成都不进入此路径；宠物为 review 时保持停发。
--- @param Controller userdata 玩家控制器
--- @param state table 当前归一化状态
--- @return boolean repaired 本次是否新补发了宠物
--- @return string reason 结果说明
local function RepairMissingPetAfterCompletion(Controller, state)
    if not state then
        return false, "NoState"
    end
    if state.Stage ~= "pending" and state.Stage ~= "granted" then
        return false, "NotCompleted"
    end
    if state.PetStatus == "review" then
        return false, "PetReview"
    end
    local archive, readError = NewPlayerTutorialRewardState.ReadArchive(Controller)
    if not archive then
        return false, "ArchiveNotReady:" .. tostring(readError)
    end
    local hasPet, queryOk = NewPlayerTutorialRewardState.HasPet(Controller, archive, state.PetPath)
    if not queryOk then
        return false, "PetQueryFailed"
    end
    if hasPet then
        -- 实际已拥有：仅收敛状态漂移，不生成、不播动画、不写金币。
        if state.PetStatus ~= "granted" then
            NewPlayerTutorialRewardState.Mutate(Controller, "TutorialPetOwnedConverge", function(latestState)
                latestState.PetStatus = "granted"
                latestState.PetHatch = nil
                return latestState
            end)
        end
        return false, "Owned"
    end
    local grantOk, grantResult, grantReason = pcall(function()
        local NewPlayerTutorialPetReward = require("Script.Function.NewPlayerTutorialPetReward")
        return NewPlayerTutorialPetReward.Grant(Controller)
    end)
    if not grantOk then
        ugcprint("【NewPlayerTutorialRewardState+RepairMissingPetAfterCompletion】错误: 补偿发宠异常, Error=" .. tostring(grantResult))
        return false, "GrantError:" .. tostring(grantResult)
    end
    if grantResult == true then
        ugcprint("【NewPlayerTutorialRewardState+RepairMissingPetAfterCompletion】关键数据: 已完成教程但当前无牛来，按补偿口径只补宠物, Stage=" .. tostring(state.Stage) .. ", GoldStatus=" .. tostring(state.GoldStatus))
        return true, tostring(grantReason or "granted")
    end
    return false, tostring(grantReason or "grant_failed")
end

--- 检查当前控制器是否绑定有效 PlayerPawn（用于过滤无 Pawn 的 OB 旁观者）。
--- @param Controller userdata 玩家控制器
--- @return boolean hasPawn 是否存在有效玩家 Pawn
local function HasPlayerPawn(Controller)
    if not Controller then
        return false
    end
    local ok, pawn = pcall(function()
        return UGCGameSystem.GetPlayerPawnByPlayerController(Controller)
    end)
    return ok and pawn ~= nil
end

--- 仅补发缺失牛来并收敛教程终态（绝不触碰金币或写入虚假 ClaimReason）。
--- @param Controller userdata 玩家控制器
--- @param state table 当前状态
--- @param finalizeReason string 终态收敛保存原因
--- @return boolean repaired 本次是否新补发了宠物
--- @return string reason 结果说明
local function CompletePetOnlyRepair(Controller, state, finalizeReason)
    local repaired, repairReason = RepairMissingPetAfterCompletion(Controller, state)
    local latestState = NewPlayerTutorialRewardState.Get(Controller) or state
    if latestState.PetStatus == "granted" and latestState.GoldStatus == "granted" and latestState.Stage ~= "granted" then
        latestState.Stage = "granted"
        latestState.CompletedAt = NowSeconds()
        local finalizeOk, finalizeError = NewPlayerTutorialRewardState.Write(Controller, latestState, finalizeReason)
        if not finalizeOk then
            ugcprint("【NewPlayerTutorialRewardState+CompletePetOnlyRepair】警告: 补宠完成但终态收敛失败，下次登录再收敛, Error=" .. tostring(finalizeError))
        end
    end
    local finalState = NewPlayerTutorialRewardState.Get(Controller) or latestState
    Controller._NewPlayerTutorialRewardEligible = true
    Controller._NewPlayerTutorialRewardGranted = finalState.Stage == "granted"
        and finalState.PetStatus == "granted"
        and finalState.GoldStatus == "granted"
    return repaired, tostring(repairReason or "legacy_repair_pending")
end

--- 旧无状态可信档（FirstAdoptPet == false 且无 NewPlayerTutorialState）登录迁移与缺宠补发：
--- 只针对真实可信整档且存在有效 PlayerPawn 的账号；已有牛来只迁移终态，无牛来只补 1 只牛来、绝不补金币。
--- @param Controller userdata 玩家控制器
--- @return boolean handled 是否执行了迁移或补发
--- @return string reason 结果说明
local function RecoverLegacyNoStateOnLogin(Controller)
    if not Controller or not Controller:HasAuthority() then
        return false, "NoAuthority"
    end
    if Controller._PlayerArchiveLoaded ~= true or Controller._PlayerArchiveTrusted ~= true then
        return false, "LegacyArchiveNotTrusted"
    end
    if Controller._ArchiveExitStarted == true then
        return false, "ExitStarted"
    end
    if not HasPlayerPawn(Controller) then
        return false, "NoPlayerPawn"
    end
    local uid = GetControllerUID(Controller)
    local ControllerExitGame = GetControllerExitGame()
    if not ControllerExitGame or not uid then
        return false, "ArchiveReaderUnavailable"
    end
    if ControllerExitGame.GetPendingExitArchive(uid) then
        return false, "PendingExitArchive"
    end
    if ControllerExitGame.HasUnresolvedArchiveOperation(uid) then
        return false, "UnresolvedArchiveOperation"
    end

    -- 必须确认来源是真实可信整档，绝不把 UnverifiedBootstrap 未知空引导当成旧档。
    local archive, readCode = ControllerExitGame.ReadTrustedPlayerArchive(Controller, "TutorialLegacyCheck", { UID = uid })
    if readCode ~= "TrustedArchive" or type(archive) ~= "table" then
        return false, "LegacyArchiveNotTrusted:" .. tostring(readCode)
    end
    if NewPlayerTutorialRewardState.Normalize(archive[ARCHIVE_KEY]) ~= nil then
        return false, "StateAlreadyExists"
    end
    if archive["FirstAdoptPet"] ~= false then
        return false, "NoState"
    end

    local hasPet, queryOk = NewPlayerTutorialRewardState.HasPet(Controller, archive, TUTORIAL_PET_PATH)
    if not queryOk then
        return false, "LegacyPetQueryFailed"
    end
    local now = NowSeconds()
    if hasPet then
        local ownedState = NewPlayerTutorialRewardState.Normalize({
            Version = VERSION,
            Stage = "granted",
            ClaimReason = nil,
            PetStatus = "granted",
            GoldStatus = "granted",
            PetPath = TUTORIAL_PET_PATH,
            PetName = TUTORIAL_PET_NAME,
            PetID = TUTORIAL_PET_ID,
            LegacyMigrated = true,
            LegacyResolution = "owned",
            CreatedAt = now,
            UpdatedAt = now,
            CompletedAt = now,
        })
        local writeOk, writeError = NewPlayerTutorialRewardState.Write(Controller, ownedState, "TutorialLegacyOwnedMigrate")
        if not writeOk then
            ugcprint("【NewPlayerTutorialRewardState+RecoverLegacyNoStateOnLogin】错误: 旧档已有牛来状态迁移失败, Error=" .. tostring(writeError))
            return false, "LegacyOwnedWriteFailed:" .. tostring(writeError)
        end
        Controller._NewPlayerTutorialRewardEligible = true
        Controller._NewPlayerTutorialRewardGranted = true
        ugcprint("【NewPlayerTutorialRewardState+RecoverLegacyNoStateOnLogin】数据: 旧无状态档已有牛来，已静默迁移终态（零生成/零金币）")
        return true, "LegacyAlreadyOwned"
    end

    -- 旧档 FirstAdoptPet=false 且无牛来：先持久化 pending/granted(gold) 意图，再只补 1 只牛来、绝不补金币。
    local pendingState = NewPlayerTutorialRewardState.Normalize({
        Version = VERSION,
        Stage = "pending",
        ClaimReason = nil,
        PetStatus = "pending",
        GoldStatus = "granted",
        PetPath = TUTORIAL_PET_PATH,
        PetName = TUTORIAL_PET_NAME,
        PetID = TUTORIAL_PET_ID,
        LegacyMigrated = true,
        LegacyResolution = "missing_pet",
        CreatedAt = now,
        UpdatedAt = now,
        CompletedAt = 0,
    })
    local prepareOk, prepareError, persisted = NewPlayerTutorialRewardState.Write(Controller, pendingState, "TutorialLegacyMissingPrepare")
    if not prepareOk or not persisted then
        ugcprint("【NewPlayerTutorialRewardState+RecoverLegacyNoStateOnLogin】错误: 旧档缺宠迁移写入失败，拒绝补发, Error=" .. tostring(prepareError))
        return false, "LegacyPrepareWriteFailed:" .. tostring(prepareError)
    end

    local repaired, repairReason = CompletePetOnlyRepair(Controller, persisted, "TutorialLegacyFinalize")
    if repaired then
        ugcprint("【NewPlayerTutorialRewardState+RecoverLegacyNoStateOnLogin】关键数据: 旧无状态档(FirstAdoptPet=false)缺牛来，已补发1只牛来（不补金币）, Reason=" .. tostring(repairReason))
        return true, "LegacyPetCompensated"
    end
    ugcprint("【NewPlayerTutorialRewardState+RecoverLegacyNoStateOnLogin】警告: 旧无状态档补发牛来未完成，保留 pending 待下次续结, Reason=" .. tostring(repairReason))
    return false, tostring(repairReason)
end

--- 登录读档成功后的恢复入口：处理已写入新状态的账号与可信旧无状态档。
--- @param Controller userdata 玩家控制器
--- @return boolean handled 是否执行了恢复动作
--- @return string reason 结果说明
function NewPlayerTutorialRewardState.RecoverOnLogin(Controller)
    local state = NewPlayerTutorialRewardState.Get(Controller)
    if not state then
        return RecoverLegacyNoStateOnLogin(Controller)
    end
    if Controller._PlayerArchiveLoaded ~= true then
        return false, "ArchiveNotReady"
    end
    if Controller._ArchiveExitStarted == true then
        return false, "ExitStarted"
    end
    local uid = GetControllerUID(Controller)
    local ControllerExitGame = GetControllerExitGame()
    if ControllerExitGame and uid and ControllerExitGame.GetPendingExitArchive(uid) then
        ugcprint("【NewPlayerTutorialRewardState+RecoverOnLogin】分支: 存在未解冻结快照，禁止写档恢复, UID=" .. tostring(uid))
        return false, "PendingExitArchive"
    end

    if state.Stage == "adopted" then
        Controller._NewPlayerTutorialRewardEligible = true
        Controller._NewPlayerTutorialRewardGranted = false
        SendResumeTutorial(Controller)
        ugcprint("【NewPlayerTutorialRewardState+RecoverOnLogin】数据: 已领养未结束，恢复教程入口")
        return true, "Resumed"
    end

    if state.Stage == "pending" then
        if state.PetStatus == "spawning" then
            local archive = NewPlayerTutorialRewardState.ReadArchive(Controller)
            local hasPet, queryOk = NewPlayerTutorialRewardState.HasPet(Controller, archive, state.PetPath)
            if not queryOk then
                return false, "PetQueryFailed"
            end
            local nextStatus = hasPet and "granted" or "pending"
            local resetOk, resetError = NewPlayerTutorialRewardState.Mutate(Controller, "TutorialRecoveryResetSpawn", function(latestState)
                latestState.PetStatus = nextStatus
                if hasPet then
                    latestState.PetHatch = nil
                end
                return latestState
            end)
            if not resetOk then
                ugcprint("【NewPlayerTutorialRewardState+RecoverOnLogin】错误: 恢复待发宠物状态失败, Error=" .. tostring(resetError))
                return false, "PetRecoveryWriteFailed"
            end
        elseif state.PetStatus == "pending" then
            local archive = NewPlayerTutorialRewardState.ReadArchive(Controller)
            local hasPet, queryOk = NewPlayerTutorialRewardState.HasPet(Controller, archive, state.PetPath)
            if queryOk and hasPet then
                NewPlayerTutorialRewardState.Mutate(Controller, "TutorialRecoveryOwnedPet", function(latestState)
                    latestState.PetStatus = "granted"
                    latestState.PetHatch = nil
                    return latestState
                end)
            end
        elseif state.PetStatus == "granted" then
            -- 教程已完成且宠物曾标记发放，但当前整档/运行态都没有牛来：
            -- 按用户本次口径降回待发，由本次 Claim 只补宠物；金币仍按原状态幂等结算。
            local archive = NewPlayerTutorialRewardState.ReadArchive(Controller)
            local hasPet, queryOk = NewPlayerTutorialRewardState.HasPet(Controller, archive, state.PetPath)
            if queryOk and not hasPet then
                NewPlayerTutorialRewardState.Mutate(Controller, "TutorialRecoveryMissingGrantedPet", function(latestState)
                    latestState.PetStatus = "pending"
                    latestState.PetHatch = nil
                    return latestState
                end)
            end
        end
        if state.GoldStatus == "applying" then
            local ControllerExitGame = GetControllerExitGame()
            local pendingOperation = ControllerExitGame and ControllerExitGame.GetArchiveOperation(Controller, TUTORIAL_GOLD_OPERATION_ID) or nil
            if pendingOperation and pendingOperation.State ~= "Applied" then
                -- 同 DS 仍有冻结金币操作：继续推进/投影，不直接转 review，也不重新计算余额。
                local goldOk, goldReason = GrantGold(Controller, state)
                ugcprint("【NewPlayerTutorialRewardState+RecoverOnLogin】数据: 教程金币操作续接, Ok=" .. tostring(goldOk) .. ", Reason=" .. tostring(goldReason))
                state = NewPlayerTutorialRewardState.Get(Controller) or state
            else
                NewPlayerTutorialRewardState.Mutate(Controller, "TutorialRecoveryGoldUncertain", function(latestState)
                    latestState.GoldStatus = "review"
                    return latestState
                end)
            end
        end
        local currentPendingState = NewPlayerTutorialRewardState.Get(Controller) or state
        if currentPendingState.LegacyMigrated == true and currentPendingState.GoldStatus == "granted" then
            local repaired, repairReason = CompletePetOnlyRepair(Controller, currentPendingState, "TutorialLegacyRecoveryFinalize")
            local latestState = NewPlayerTutorialRewardState.Get(Controller) or currentPendingState
            if type(latestState.PetHatch) == "table" and tostring(latestState.PetHatch.NotifyState or "") ~= "Sent" then
                NewPlayerTutorialRewardState.SendPetHatch(Controller)
            end
            if repaired then
                return true, "LegacyPetCompensated"
            end
            return latestState.Stage == "granted", tostring(repairReason)
        end
        local claimReason = currentPendingState.ClaimReason or "complete"
        local ok, reason, petStatus, goldStatus = NewPlayerTutorialRewardState.Claim(Controller, claimReason, "LoginRecovery")
        SendClaimResult(Controller, ok, reason, petStatus, goldStatus)
        return ok, reason
    end

    if state.Stage == "granted" then
        -- 用户本次口径：已完成教程且当前没有牛来的账号都要补，只补宠物、不补金币。
        -- 已拥有时不产生任何生成/动画/金币副作用；重复登录在宠物落档后自动零变更。
        local repaired, repairReason = RepairMissingPetAfterCompletion(Controller, state)
        if repaired then
            ugcprint("【NewPlayerTutorialRewardState+RecoverOnLogin】数据: 已完成教程但当前无牛来，已补发宠物（不补金币）, Reason=" .. tostring(repairReason))
        elseif repairReason ~= "Owned" then
            ugcprint("【NewPlayerTutorialRewardState+RecoverOnLogin】警告: 已完成教程宠物补偿未完成, Reason=" .. tostring(repairReason))
        end
        local latestState = NewPlayerTutorialRewardState.Get(Controller) or state
        if type(latestState.PetHatch) == "table" and tostring(latestState.PetHatch.NotifyState or "") ~= "Sent" then
            NewPlayerTutorialRewardState.SendPetHatch(Controller)
        end
        Controller._NewPlayerTutorialRewardEligible = true
        Controller._NewPlayerTutorialRewardGranted = latestState.Stage == "granted"
            and latestState.PetStatus == "granted"
            and latestState.GoldStatus == "granted"
        ugcprint("【NewPlayerTutorialRewardState+RecoverOnLogin】分支: 教程奖励已结算，重登不重复发金币, PetCompensated=" .. tostring(repaired))
        return true, repaired and "PetCompensated" or "AlreadyGranted"
    end

    return false, "UnknownStage"
end

return NewPlayerTutorialRewardState
