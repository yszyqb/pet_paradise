-- PlayerCompensation.lua - 按 UID / 玩家名的一次性补偿发放（服务端）
--
-- 设计约束：
--   1) 配置唯一真源是 Script/Common/PlayerCompensationConfig.lua，默认关闭且为空；
--   2) 登录后由 PetActorDic.LoadPlayerArchive 在离线结算与月卡/季卡每日检测之后触发；
--   3) 账本写入存档顶层键 CompensationClaims，以 Tag + Reward.Key 逐项记账；
--   4) 每项发放前先严格写 Applying 并回读，发出后把实际数量写回；保存失败或结果不确定时本局不再重发；
--   5) 只走 ControllerExitGame.UpdatePlayerArchive(..., true) 严格整档提交，禁止直接 SavePlayerArchiveData；
--   6) Kind = "Catalog" 的奖励统一解析 Script/Common/PlayerCompensationCatalog.lua 的 37 项商品：
--      官方虚拟库存（AddVirtualItem）走异步结果回调，实体背包走 AddItemV2，宠物发完再通知客户端孵化 UI；
--      异步 RequestMark 只用于关联本次请求，不是后端幂等键，超时/迟到/重复一律按账本停发处理。
local PlayerCompensation = {}

local ARCHIVE_KEY = "CompensationClaims" -- 存档中的补偿账本顶层键
local CLAIM_VERSION = 1 -- 账本结构版本
local STATUS_PENDING = "Pending" -- 待发放（可安全重试）
local STATUS_APPLYING = "Applying" -- 已开始发放，结果未确认（跨会话遗留转 Review）
local STATUS_DONE = "Done" -- 已完成
local STATUS_REVIEW = "Review" -- 不确定/异常，停止自动发放，需人工核对

local KIND_BACKPACK = "BackpackItem" -- 背包道具
local KIND_PET = "Pet" -- 宠物
local KIND_MONTHLY = "MonthlyCard" -- 月卡
local KIND_SEASONAL = "SeasonalCard" -- 季卡
local KIND_CATALOG = "Catalog" -- 商城商品编号（唯一 37 项目录）

local PET_POOL_BITS = { -- 唯一宠物池与其 OasisPetPurchaseFlags 位
    QLCWD = 1,
    BHCWD = 2,
    HLCWD = 4,
}
local PET_POOL_LABELS = {
    QLCWD = "青龙",
    BHCWD = "白虎",
    HLCWD = "九尾狐",
}

local BACKPACK_TABLE_PATH = "Asset/Data/Table/UGCBattleItem.UGCBattleItem" -- 背包道具表
local PET_DATA_TABLE_PATH = "Asset/Data/Table/Customized/PetData.PetData" -- 普通宠物表
local PET_POOL_TABLE_PREFIX = "Asset/Data/Table/Customized/PetPool/" -- 宠物池表前缀

local MAX_DEFER_RETRIES = 10 -- 背包恢复未就绪时的最大延后次数（每次 1 秒，覆盖既有 5 次恢复窗口）
local DEFER_INTERVAL_SECONDS = 1 -- 延后重试间隔

local runningUIDs = {} -- 本进程正在执行的 UID，防重入
local deferCounts = {} -- 每个 UID 的延后次数，防止无限 timer
local runtimeValidationCache = {} -- 配置运行时校验缓存（道具/宠物 ID 是否真实存在）

local VIRTUAL_TIMEOUT_SECONDS = 30 -- 官方虚拟库存单次请求的结果等待上限
local VIRTUAL_SAVE_MAX_RETRIES = 3 -- 成功回调后「只重试保存」的次数上限（绝不重发请求）
local VIRTUAL_SAVE_RETRY_DELAY = 1 -- 成功回调保存失败后的重试间隔
local VIRTUAL_RESUME_DELAY = 0.3 -- 回调结算后继续本批后续奖励的间隔
local virtualActiveRequests = {} -- uidKey -> 当前在途的虚拟库存请求（每 UID 同时最多一个）
local virtualLateRequests = {} -- uidKey -> 已超时/异常、仍允许迟到成功回调收敛的请求
local virtualSessionBlocked = {} -- uidKey -> 本进程停止继续发送虚拟库存请求的原因
local virtualSessionOwners = {} -- uidKey -> 当前虚拟请求所属控制器（换控制器视为新会话，丢弃旧在途状态）
local virtualBoundManagers = {} -- VirtualItemManager -> 是否已绑定结果回调，避免重复 Add

--- 惰性依赖，避免模块循环加载。
local function GetControllerExitGame()
    return require("Script.gamemode.ControllerExitGame")
end

local function GetBackpackCapacityHelper()
    return require("Script.Common.Utils.BackpackCapacityHelper")
end

local function GetBackpackArchiveHelper()
    return require("Script.Common.Utils.BackpackArchiveHelper")
end

local function GetCatalog()
    return require("Script.Common.PlayerCompensationCatalog")
end

local function GetTimeUtils()
    return require("Script.Common.Utils.TimeUtils")
end

local function NowSeconds()
    local TimeUtils = GetTimeUtils()
    return tonumber(TimeUtils.GetCurrentTimeSec()) or 0
end

--- 用长度前缀编码文本，避免名称/键中的分隔符改变定义快照语义。
--- @param text string 待编码文本
--- @return string 编码结果
local function EncodeText(text)
    local value = tostring(text or "")
    return string.format("%d:%s", #value, value)
end

--- 构建补偿批次的定义快照（忽略目标/奖励排列，捕捉任何内容修改）。
--- @param grant table 配置中的单个批次
--- @return string|nil definition 定义快照；非法时返回 nil
--- @return string|nil errorReason 非法原因
function PlayerCompensation.BuildDefinition(grant)
    if type(grant) ~= "table" then
        return nil, "GrantNotTable"
    end
    local tag = grant.Tag
    if type(tag) ~= "string" or tag == "" then
        return nil, "TagInvalid"
    end
    local targets = grant.Targets
    if type(targets) ~= "table" or #targets == 0 then
        return nil, "TargetsEmpty"
    end
    local uidTexts = {}
    local nameTexts = {}
    for targetIndex = 1, #targets do
        local target = targets[targetIndex]
        if type(target) ~= "table" then
            return nil, "TargetInvalid:" .. tostring(targetIndex)
        end
        if target.UID ~= nil then
            local uidText = target.UID
            if type(uidText) ~= "string" or uidText == "" or not uidText:match("^%d+$") then
                return nil, "UIDInvalid:" .. tostring(targetIndex)
            end
            local uidNumber = tonumber(uidText)
            if not uidNumber or uidNumber <= 0 then
                return nil, "UIDInvalid:" .. tostring(targetIndex)
            end
            uidTexts[#uidTexts + 1] = EncodeText(uidText)
        elseif target.Name ~= nil then
            local nameText = target.Name
            if type(nameText) ~= "string" or nameText == "" then
                return nil, "NameInvalid:" .. tostring(targetIndex)
            end
            nameTexts[#nameTexts + 1] = EncodeText(nameText)
        else
            return nil, "TargetEmpty:" .. tostring(targetIndex)
        end
    end
    table.sort(uidTexts)
    table.sort(nameTexts)
    local rewards = grant.Rewards
    if type(rewards) ~= "table" or #rewards == 0 then
        return nil, "RewardsEmpty"
    end
    local seenRewardKeys = {}
    local rewardParts = {}
    for rewardIndex = 1, #rewards do
        local reward = rewards[rewardIndex]
        if type(reward) ~= "table" then
            return nil, "RewardInvalid:" .. tostring(rewardIndex)
        end
        local rewardKey = reward.Key
        if type(rewardKey) ~= "string" or rewardKey == "" then
            return nil, "RewardKeyInvalid:" .. tostring(rewardIndex)
        end
        if seenRewardKeys[rewardKey] then
            return nil, "RewardKeyDuplicate:" .. tostring(rewardKey)
        end
        seenRewardKeys[rewardKey] = true
        local count = tonumber(reward.Count)
        if not count or count <= 0 or count ~= math.floor(count) then
            return nil, "RewardCountInvalid:" .. tostring(rewardKey)
        end
        local kind = reward.Kind
        local detail = nil
        if kind == KIND_BACKPACK then
            local itemID = tonumber(reward.ID)
            if not itemID or itemID <= 0 or itemID ~= math.floor(itemID) then
                return nil, "BackpackItemIDInvalid:" .. tostring(rewardKey)
            end
            detail = KIND_BACKPACK .. ":" .. string.format("%d", itemID) .. ":" .. string.format("%d", count)
        elseif kind == KIND_PET then
            if reward.PetPool ~= nil and reward.PetID ~= nil then
                return nil, "PetSourceAmbiguous:" .. tostring(rewardKey)
            end
            if count ~= 1 then
                return nil, "PetCountNotOne:" .. tostring(rewardKey)
            end
            if reward.PetPool ~= nil then
                local poolName = tostring(reward.PetPool)
                if not PET_POOL_BITS[poolName] then
                    return nil, "PetPoolNotAllowed:" .. tostring(rewardKey)
                end
                detail = KIND_PET .. ":Pool:" .. EncodeText(poolName) .. ":" .. string.format("%d", count)
            elseif reward.PetID ~= nil then
                local petID = tonumber(reward.PetID)
                if not petID or petID <= 0 or petID ~= math.floor(petID) then
                    return nil, "PetIDInvalid:" .. tostring(rewardKey)
                end
                detail = KIND_PET .. ":ID:" .. string.format("%d", petID) .. ":" .. string.format("%d", count)
            else
                return nil, "PetSourceMissing:" .. tostring(rewardKey)
            end
        elseif kind == KIND_CATALOG then
            local catalog = GetCatalog()
            local item = catalog.Resolve(tostring(reward.CompensationID or ""))
            if not item then
                return nil, "CatalogItemUnknown:" .. tostring(rewardKey)
            end
            if catalog.IsPetExecutor(item.Executor) and count ~= 1 then
                return nil, "CatalogPetCountNotOne:" .. tostring(rewardKey)
            end
            local semantics, semanticsError = catalog.BuildRewardSemantics(item, count)
            if not semantics then
                return nil, tostring(semanticsError) .. ":" .. tostring(rewardKey)
            end
            detail = KIND_CATALOG .. ":" .. semantics
        elseif kind == KIND_MONTHLY or kind == KIND_SEASONAL then
            detail = kind .. ":" .. string.format("%d", count)
        else
            return nil, "KindInvalid:" .. tostring(rewardKey)
        end
        rewardParts[#rewardParts + 1] = EncodeText(rewardKey) .. "=" .. detail
    end
    table.sort(rewardParts)
    local definition = "v" .. tostring(CLAIM_VERSION)
        .. "|tag=" .. EncodeText(tag)
        .. "|uid=" .. table.concat(uidTexts, ",")
        .. "|name=" .. table.concat(nameTexts, ",")
        .. "|rewards=" .. table.concat(rewardParts, ";")
    return definition, nil
end

--- 判断玩家是否命中批次目标：存在 UID 条目时只按 UID；否则按名称精确匹配（同名条目全部命中）。
--- @param grant table 配置批次
--- @param uidKey string 当前玩家 UID 字符串
--- @param playerName string|nil 当前玩家显示名
--- @return boolean matched 是否命中
--- @return string|nil matchedBy "UID" 或 "Name"
function PlayerCompensation.MatchGrant(grant, uidKey, playerName)
    local targets = grant and grant.Targets
    if type(targets) ~= "table" then
        return false, nil
    end
    local hasUIDTarget = false
    for targetIndex = 1, #targets do
        local target = targets[targetIndex]
        if type(target) == "table" and target.UID ~= nil then
            hasUIDTarget = true
            break
        end
    end
    if hasUIDTarget then
        for targetIndex = 1, #targets do
            local target = targets[targetIndex]
            if type(target) == "table" and target.UID ~= nil and tostring(target.UID) == tostring(uidKey) then
                return true, "UID"
            end
        end
        return false, nil
    end
    if type(playerName) ~= "string" or playerName == "" then
        return false, nil
    end
    for targetIndex = 1, #targets do
        local target = targets[targetIndex]
        if type(target) == "table" and target.Name == playerName then
            return true, "Name"
        end
    end
    return false, nil
end

--- 读取玩家显示名；读取失败返回 nil，名称匹配时不会降级成模糊匹配。
--- @param PlayerPawn userdata 玩家 Pawn
--- @return string|nil playerName 显示名
function PlayerCompensation.GetPlayerName(PlayerPawn)
    if not PlayerPawn then
        return nil
    end
    local nameOk, nameValue = pcall(function()
        return UGCPawnAttrSystem.GetPlayerName(PlayerPawn)
    end)
    if nameOk and type(nameValue) == "string" and nameValue ~= "" then
        return nameValue
    end
    local stateNameOk, stateName = pcall(function()
        local playerState = UGCGameSystem.GetPlayerStateByPlayerPawn(PlayerPawn)
        if not playerState then
            return nil
        end
        return playerState.PlayerName or playerState.NickName or playerState.PlayerNickName
    end)
    if stateNameOk and type(stateName) == "string" and stateName ~= "" then
        return stateName
    end
    return nil
end

--- 判断数据表行是否存在。
--- @param tablePath string 表完整路径
--- @param rowName string 行名
--- @return boolean exists 是否存在
local function TableRowExists(tablePath, rowName)
    local ok, row = pcall(function()
        local fullPath = UGCGameSystem.GetUGCResourcesFullPath(tablePath) -- 服务端只认完整对象路径，相对路径在 DS 读不到行
        if not fullPath then
            return nil
        end
        return UGCGameSystem.GetTableDataByRowName(fullPath, rowName)
    end)
    return ok and row ~= nil
end

--- 运行时校验奖励指向的真实 ID / 宠物池（带缓存，避免每批重复读表）。
--- @param reward table 奖励配置
--- @return boolean valid 是否可发放
--- @return string|nil errorReason 失败原因
local function ValidateRewardRuntime(reward)
    local kind = reward.Kind
    local cacheKey = nil
    if kind == KIND_BACKPACK then
        cacheKey = "backpack:" .. tostring(reward.ID)
    elseif kind == KIND_PET then
        cacheKey = reward.PetPool ~= nil and ("pool:" .. tostring(reward.PetPool)) or ("pet:" .. tostring(reward.PetID))
    elseif kind == KIND_CATALOG then
        local item = GetCatalog().Resolve(tostring(reward.CompensationID or ""))
        if not item then
            return false, "CatalogItemUnknown"
        end
        cacheKey = "catalog:" .. item.CompensationID .. ":" .. item.Executor
    elseif kind == KIND_MONTHLY or kind == KIND_SEASONAL then
        return true, nil
    else
        return false, "KindInvalid"
    end
    local cached = runtimeValidationCache[cacheKey]
    if cached ~= nil then
        return cached, cached and nil or "RuntimeValidationFailed"
    end
    local valid = false
    local errorReason = "RuntimeValidationFailed"
    if kind == KIND_BACKPACK then
        valid = TableRowExists(BACKPACK_TABLE_PATH, tostring(math.floor(tonumber(reward.ID) or 0)))
        errorReason = "BackpackItemRowMissing"
    elseif kind == KIND_PET then
        if reward.PetPool ~= nil then
            local poolName = tostring(reward.PetPool)
            local poolPath = UGCGameSystem.GetUGCResourcesFullPath(PET_POOL_TABLE_PREFIX .. poolName .. "." .. poolName) -- 前缀只是目录，先拼完整对象名再解析
            local countOk, rowCount = pcall(function()
                return UGCGameSystem.GetTableCount(poolPath)
            end)
            valid = countOk and tonumber(rowCount) == 1
            errorReason = "PetPoolNotUnique"
        else
            valid = TableRowExists(PET_DATA_TABLE_PATH, tostring(math.floor(tonumber(reward.PetID) or 0)))
            errorReason = "PetDataRowMissing"
        end
    elseif kind == KIND_CATALOG then
        local catalog = GetCatalog()
        local item = catalog.Resolve(tostring(reward.CompensationID or ""))
        local executor = item and item.Executor or ""
        if executor == catalog.EXECUTOR_VIRTUAL then
            -- 虚拟物品最终由官方库存转换为实体，必须确认映射实体真实存在（映射只作核对，不额外发放）。
            valid = TableRowExists(BACKPACK_TABLE_PATH, tostring(math.floor(tonumber(item.ExpectedMappedItemID) or 0)))
            errorReason = "CatalogMappedItemRowMissing"
        elseif executor == catalog.EXECUTOR_BACKPACK then
            valid = TableRowExists(BACKPACK_TABLE_PATH, tostring(math.floor(tonumber(item.BackpackItemID) or 0)))
            errorReason = "CatalogBackpackItemRowMissing"
        elseif executor == catalog.EXECUTOR_PET_POOL then
            local poolName = tostring(item.PetPool or "")
            local poolPath = UGCGameSystem.GetUGCResourcesFullPath(PET_POOL_TABLE_PREFIX .. poolName .. "." .. poolName) -- 前缀只是目录，先拼完整对象名再解析
            local countOk, rowCount = pcall(function()
                return UGCGameSystem.GetTableCount(poolPath)
            end)
            valid = countOk and tonumber(rowCount) == 1
            errorReason = "CatalogPetPoolNotUnique"
        elseif executor == catalog.EXECUTOR_RANDOM_EGG then
            local poolName = tostring(item.EggPool or "")
            local poolPath = UGCGameSystem.GetUGCResourcesFullPath(PET_POOL_TABLE_PREFIX .. poolName .. "." .. poolName) -- 前缀只是目录，先拼完整对象名再解析
            local countOk, rowCount = pcall(function()
                return UGCGameSystem.GetTableCount(poolPath)
            end)
            valid = countOk and tonumber(rowCount) and tonumber(rowCount) > 0
            errorReason = "CatalogEggPoolMissing"
        elseif executor == catalog.EXECUTOR_MONTHLY or executor == catalog.EXECUTOR_SEASONAL then
            valid = true
        else
            valid = false
            errorReason = "CatalogExecutorInvalid"
        end
    end
    runtimeValidationCache[cacheKey] = valid
    return valid, valid and nil or errorReason
end

--- 校验整个批次（静态定义 + 运行时 ID）。
--- @param grant table 配置批次
--- @return boolean valid 是否可发放
--- @return string|nil errorReason 失败原因
local function ValidateGrant(grant)
    local definition, definitionError = PlayerCompensation.BuildDefinition(grant)
    if not definition then
        return false, tostring(definitionError)
    end
    for rewardIndex = 1, #grant.Rewards do
        local rewardValid, rewardError = ValidateRewardRuntime(grant.Rewards[rewardIndex])
        if not rewardValid then
            return false, tostring(rewardError)
        end
    end
    return true, nil
end

--- 创建新的补偿账本。
--- @param grant table 配置批次
--- @param definition string 定义快照
--- @param uidKey string 绑定 UID
--- @param matchedBy string 命中方式
--- @param now number 创建时间戳
--- @return table claim 新账本
local function CreateClaim(grant, definition, uidKey, matchedBy, now)
    local claim = {
        Version = CLAIM_VERSION,
        Definition = definition,
        BoundUID = uidKey,
        MatchedBy = matchedBy,
        CreatedAt = now,
        CompletedAt = 0,
        Rewards = {},
    }
    for rewardIndex = 1, #grant.Rewards do
        local reward = grant.Rewards[rewardIndex]
        claim.Rewards[reward.Key] = {
            Status = STATUS_PENDING,
            RequestedCount = math.floor(tonumber(reward.Count) or 0),
            GrantedCount = 0,
            LastReason = "",
            SubItems = {},
        }
    end
    return claim
end

--- 把账本标记为 Review，停止自动发放（已完成项保持不变）。
--- @param claim table 补偿账本
--- @param reason string 原因
local function MarkClaimReview(claim, reason)
    if type(claim) ~= "table" then
        return
    end
    claim.ReviewReason = tostring(reason or "")
    if type(claim.Rewards) ~= "table" then
        return
    end
    for rewardKey, record in pairs(claim.Rewards) do
        if type(record) == "table" and record.Status ~= STATUS_DONE then
            record.Status = STATUS_REVIEW
            record.LastReason = tostring(reason or "")
        end
    end
end

--- 严格读取玩家存档：只有可信来源才返回表；未知空引导/已知旧档坏读/异常/结构损坏一律拒绝。
--- @param Controller userdata 玩家控制器
--- @param uid number 玩家 UID
--- @return table|nil archive 存档表
--- @return string|nil errorReason 失败原因
local function ReadArchiveStrict(Controller, uid)
    local ControllerExitGame = GetControllerExitGame()
    if not ControllerExitGame then
        return nil, "ArchiveReaderUnavailable"
    end
    local archive, readCode = ControllerExitGame.ReadTrustedPlayerArchive(Controller, "CompensationRead", { UID = uid })
    if readCode == "TrustedArchive" and type(archive) == "table" then
        return archive, nil
    end
    return nil, "ArchiveReadBlocked:" .. tostring(readCode)
end

--- 严格整档提交（要求存档已加载、未退出、UID 有效、接口返回真实 table）。
--- @param Controller userdata 玩家控制器
--- @param reason string 保存原因
--- @param mutateFn function 修改器
--- @return boolean ok 是否提交
--- @return string|nil errorReason 失败原因
local function StrictUpdateArchive(Controller, reason, mutateFn)
    local ControllerExitGame = GetControllerExitGame()
    return ControllerExitGame.UpdatePlayerArchive(Controller, reason, function(latestData, playerUID)
        if type(latestData) ~= "table" then
            return false
        end
        return mutateFn(latestData, playerUID) ~= false
    end, true)
end

--- 合并白名单背包快照（失败只记日志，不阻断账本保存）。
--- @param latestData table 待提交存档
--- @param PlayerPawn userdata 玩家 Pawn
--- @param uid number 玩家 UID
--- @param reason string 保存原因
local function MergeBackpackSnapshot(latestData, PlayerPawn, uid, reason)
    local BackpackArchiveHelper = GetBackpackArchiveHelper()
    local ok, merged = pcall(function()
        return BackpackArchiveHelper.MergeBackpackIntoArchive(latestData, PlayerPawn, uid, reason)
    end)
    if not ok then
        ugcprint("【PlayerCompensation+MergeBackpackSnapshot】错误: 背包快照合并异常, UID=" .. tostring(uid) .. ", Reason=" .. tostring(reason) .. ", Error=" .. tostring(merged))
    end
end

--- 把某个批次的账本写入传入的整档表（不自行提交）。
--- @param latestData table 待提交的完整存档
--- @param tag string 批次 Tag
--- @param grant table 配置批次
--- @param definition string 定义快照
--- @param uidKey string 当前 UID
--- @param matchedBy string 命中方式
--- @param PlayerPawn userdata 玩家 Pawn
--- @param requireExisting boolean 是否要求账本已存在
--- @param mutateFn function|nil 账本修改器
--- @param reason string 保存原因
--- @return boolean ok 是否写入
--- @return string|nil errorReason 失败原因
function PlayerCompensation.WriteClaimInto(latestData, tag, grant, definition, uidKey, matchedBy, PlayerPawn, requireExisting, mutateFn, reason)
    if type(latestData) ~= "table" then
        return false, "ArchiveNotTable"
    end
    local claims = type(latestData[ARCHIVE_KEY]) == "table" and latestData[ARCHIVE_KEY] or {}
    local claim = claims[tag]
    if type(claim) ~= "table" then
        if requireExisting then
            return false, "ClaimMissing"
        end
        claim = CreateClaim(grant, definition, uidKey, matchedBy, NowSeconds())
    end
    if claim.Definition ~= definition then
        MarkClaimReview(claim, "DefinitionChanged")
    elseif tostring(claim.BoundUID) ~= tostring(uidKey) then
        MarkClaimReview(claim, "BoundUIDMismatch")
    elseif type(mutateFn) == "function" then
        local mutateOk = mutateFn(claim, latestData)
        if mutateOk == false then
            return false, "MutatorRejected"
        end
    end
    claims[tag] = claim
    latestData[ARCHIVE_KEY] = claims
    MergeBackpackSnapshot(latestData, PlayerPawn, tonumber(uidKey) or uidKey, reason)
    return true, nil
end

--- 严格提交一次账本修改（基于最新存档）。
--- @param Controller userdata 玩家控制器
--- @param tag string 批次 Tag
--- @param grant table 配置批次
--- @param definition string 定义快照
--- @param uidKey string 当前 UID
--- @param matchedBy string 命中方式
--- @param PlayerPawn userdata 玩家 Pawn
--- @param reason string 保存原因
--- @param mutateFn function 账本修改器
--- @param requireExisting boolean 是否要求账本已存在
--- @return boolean ok 是否提交成功
--- @return string|nil errorReason 失败原因
local function WithClaim(Controller, tag, grant, definition, uidKey, matchedBy, PlayerPawn, reason, mutateFn, requireExisting)
    return StrictUpdateArchive(Controller, reason, function(latestData)
        local writeOk = PlayerCompensation.WriteClaimInto(latestData, tag, grant, definition, uidKey, matchedBy, PlayerPawn, requireExisting, mutateFn, reason)
        return writeOk
    end)
end

--- 判断当前是否允许执行补偿（读档完成、未退出、背包恢复完成）。
--- @param Controller userdata 玩家控制器
--- @return boolean ready 是否可执行
--- @return string|nil reason 未就绪原因
function PlayerCompensation.GetReadiness(Controller)
    if not Controller then
        return false, "NoAuthority"
    end
    local authorityOk, hasAuthority = pcall(function()
        return Controller:HasAuthority()
    end)
    if not authorityOk or hasAuthority ~= true then
        return false, "NoAuthority"
    end
    if Controller._PlayerArchiveLoaded ~= true then
        return false, "ArchiveNotLoaded"
    end
    if Controller._ArchiveExitStarted == true then
        return false, "ExitStarted"
    end
    local BackpackArchiveHelper = GetBackpackArchiveHelper()
    local restoreState = BackpackArchiveHelper.GetRestoreState(Controller) -- 背包跨局恢复状态
    if restoreState == "Ready" then
        return true, nil
    end
    if restoreState == "Pending" then
        return false, "BackpackRestorePending"
    end
    if restoreState == "Failed" then
        return false, "BackpackRestoreFailed"
    end
    return false, "BackpackRestoreUnknown"
end

--- 背包尚未恢复完成时的有界延后重试（不会无限注册 timer）。
--- @param PlayerPawn userdata 玩家 Pawn
--- @param Controller userdata 玩家控制器
--- @param Source string 触发来源
local function ScheduleDeferredRetry(PlayerPawn, Controller, Source)
    if not PlayerPawn or not Controller then
        return
    end
    local uid = UGCGameSystem.GetUIDByPlayerPawn(PlayerPawn) or UGCGameSystem.GetUIDByPlayerController(Controller) -- 当前玩家UID
    if not uid then
        return
    end
    local uidKey = tostring(uid)
    local nextCount = (deferCounts[uidKey] or 0) + 1
    deferCounts[uidKey] = nextCount
    if nextCount > MAX_DEFER_RETRIES then
        ugcprint("【PlayerCompensation+ScheduleDeferredRetry】分支: 延后次数达到上限，本局不再重试, UID=" .. tostring(uidKey) .. ", Source=" .. tostring(Source) .. ", Count=" .. tostring(nextCount))
        deferCounts[uidKey] = nil
        return
    end
    local timerOk, timerError = pcall(function()
        UGCGameSystem.SetTimer(Controller, function()
            PlayerCompensation.TryRun(PlayerPawn, Controller, tostring(Source) .. ":Defer" .. tostring(nextCount))
        end, DEFER_INTERVAL_SECONDS, false)
    end)
    if not timerOk then
        ugcprint("【PlayerCompensation+ScheduleDeferredRetry】错误: 延后定时器创建失败, UID=" .. tostring(uidKey) .. ", Error=" .. tostring(timerError))
    end
end

--- 把奖励记录写回账本（状态与已发数量）。
--- @param Controller userdata 玩家控制器
--- @param tag string 批次 Tag
--- @param grant table 配置批次
--- @param definition string 定义快照
--- @param uidKey string 当前 UID
--- @param matchedBy string 命中方式
--- @param PlayerPawn userdata 玩家 Pawn
--- @param rewardKey string 奖励键
--- @param status string 新状态
--- @param grantedCount number 已发放数量
--- @param lastReason string 结果原因
--- @param extraFields table|nil 额外写入字段（如 Hatch / VirtualRequest / ResolvedPet）
--- @return boolean ok 是否写回成功
local function PersistRewardRecord(Controller, tag, grant, definition, uidKey, matchedBy, PlayerPawn, rewardKey, status, grantedCount, lastReason, extraFields)
    return WithClaim(Controller, tag, grant, definition, uidKey, matchedBy, PlayerPawn, "CompensationReward:" .. tostring(rewardKey), function(claim)
        local record = claim.Rewards[rewardKey]
        if type(record) ~= "table" then
            return false
        end
        if status ~= nil then
            record.Status = status
        end
        if grantedCount ~= nil then
            record.GrantedCount = math.max(math.floor(tonumber(grantedCount) or 0), 0)
        end
        if lastReason ~= nil then
            record.LastReason = tostring(lastReason)
        end
        if type(extraFields) == "table" then
            for fieldName, fieldValue in pairs(extraFields) do
                record[fieldName] = fieldValue
            end
        end
        return true
    end, true)
end

--- 只更新奖励记录的若干字段（不改状态机语义，供冻结选择/请求关联等中间写入使用）。
--- @return boolean ok 是否写回成功
local function UpdateRewardRecord(Controller, tag, grant, definition, uidKey, matchedBy, PlayerPawn, rewardKey, fields)
    if type(fields) ~= "table" then
        return false
    end
    return PersistRewardRecord(Controller, tag, grant, definition, uidKey, matchedBy, PlayerPawn, rewardKey, nil, nil, nil, fields)
end

--- 构建稳定的孵化展示事件 ID（UID / Tag / Reward.Key 长度前缀编码，跨会话可复现）。
--- @param uidKey string 当前 UID
--- @param tag string 批次 Tag
--- @param rewardKey string 奖励键
--- @return string eventID 事件 ID
local function BuildHatchEventID(uidKey, tag, rewardKey)
    return "hatch|" .. EncodeText(tostring(uidKey)) .. "|" .. EncodeText(tostring(tag)) .. "|" .. EncodeText(tostring(rewardKey))
end

local HATCH_POOL_NAMES = { "QLCWD", "BHCWD", "HLCWD", "GJCWD", "CSCWD", "NLCWD" } -- 可反查展示模型名的宠物池
local modelNameByPetPath = {} -- 宠物蓝图路径 -> 展示模型名（空串表示查不到）

--- 按精确 PetPath 在既有宠物池中反查展示模型名；查不到返回空串（客户端会只播 FH 开蛋帧动画）。
--- @param petPath string 宠物蓝图路径
--- @return string modelName 展示模型名
local function ResolveModelNameByPetPath(petPath)
    local key = tostring(petPath or "")
    if key == "" then
        return ""
    end
    local cached = modelNameByPetPath[key]
    if cached ~= nil then
        return cached
    end
    for poolIndex = 1, #HATCH_POOL_NAMES do
        local poolName = HATCH_POOL_NAMES[poolIndex]
        local poolPath = UGCGameSystem.GetUGCResourcesFullPath(PET_POOL_TABLE_PREFIX .. poolName .. "." .. poolName) -- 前缀只是目录，先拼完整对象名再解析
        local countOk, rowCount = pcall(function()
            return UGCGameSystem.GetTableCount(poolPath)
        end)
        local rows = countOk and tonumber(rowCount) or 0
        for rowIndex = 1, rows do
            local readOk, row = pcall(function()
                return UGCGameSystem.GetTableDataByRowName(poolPath, rowIndex)
            end)
            if readOk and row ~= nil and tostring(row.PetPath or "") == key then
                local modelName = tostring(row.ModelName or "")
                if modelName ~= "" then
                    modelNameByPetPath[key] = modelName
                    return modelName
                end
            end
        end
    end
    modelNameByPetPath[key] = ""
    return ""
end

--- 通知客户端播放既有孵化链（仅展示，不发宠）；不改变宠物所有权与账本。
--- @param Controller userdata 玩家控制器
--- @param hatch table 孵化通知快照
--- @return boolean sent 是否已发出调用
local function SendHatchNotify(Controller, hatch)
    if not Controller or type(hatch) ~= "table" then
        return false
    end
    local eventID = tostring(hatch.EventID or "")
    if eventID == "" then
        return false
    end
    local callOk, callResult = pcall(function()
        return UnrealNetwork.CallUnrealRPC(
            Controller,
            Controller,
            "FWDRPC_Call",
            "ClientOpenChongWuChouQu",
            tostring(hatch.ModelName or ""),
            tostring(hatch.PetName or ""),
            hatch.IsFirstAdopt == true,
            eventID
        )
    end)
    if not callOk then
        ugcprint("【PlayerCompensation+SendHatchNotify】错误: 孵化展示通知发送异常, EventID=" .. eventID .. ", Error=" .. tostring(callResult))
        return false
    end
    return callResult ~= false
end

--- 仅更新孵化通知状态（Sent 只证明通知调用已发出，不证明已播放）。
local function MarkHatchSent(Controller, tag, grant, definition, uidKey, matchedBy, PlayerPawn, rewardKey, hatch)
    local snapshot = {
        EventID = tostring(hatch.EventID or ""),
        ModelName = tostring(hatch.ModelName or ""),
        PetName = tostring(hatch.PetName or ""),
        IsFirstAdopt = hatch.IsFirstAdopt == true,
        NotifyState = "Sent",
        CreatedAt = tonumber(hatch.CreatedAt) or NowSeconds(),
        SentAt = NowSeconds(),
    }
    return UpdateRewardRecord(Controller, tag, grant, definition, uidKey, matchedBy, PlayerPawn, rewardKey, { Hatch = snapshot })
end

--- 补发「已发宠但通知未发出」的孵化展示：只补通知，绝不重新 SpawnPet、绝不改账本状态。
local function ResendPendingHatchEvents(PlayerPawn, Controller, uid, uidKey, grant, definition, matchedBy, claim)
    if type(claim) ~= "table" or type(claim.Rewards) ~= "table" then
        return
    end
    for rewardKey, rewardRecord in pairs(claim.Rewards) do
        if type(rewardRecord) == "table" and rewardRecord.Status == STATUS_DONE then
            local hatch = rewardRecord.Hatch
            if type(hatch) == "table" and tostring(hatch.NotifyState or "") ~= "Sent" and tostring(hatch.EventID or "") ~= "" then
                if SendHatchNotify(Controller, hatch) then
                    MarkHatchSent(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, rewardKey, hatch)
                end
            end
        end
    end
end

--- 发放背包道具奖励（精确数量，部分成功只补剩余）。
local function ExecuteBackpackReward(PlayerPawn, Controller, uid, uidKey, grant, definition, matchedBy, reward, record)
    local BackpackCapacityHelper = GetBackpackCapacityHelper()
    local requested = math.max(math.floor(tonumber(record.RequestedCount) or 0), 0) -- 请求数量
    local alreadyGranted = math.max(math.floor(tonumber(record.GrantedCount) or 0), 0) -- 账本已发数量
    local remaining = math.max(requested - alreadyGranted, 0)
    if remaining <= 0 then
        return PersistRewardRecord(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, STATUS_DONE, requested, "AlreadyGranted")
    end
    local addOk, grantedCount, addStatus = BackpackCapacityHelper.TryAddItem(PlayerPawn, tonumber(reward.ID), remaining, "PlayerCompensation." .. tostring(grant.Tag) .. "." .. tostring(reward.Key))
    local normalizedGranted = math.max(math.floor(tonumber(grantedCount) or 0), 0)
    local totalGranted = math.min(alreadyGranted + normalizedGranted, requested)
    local finalStatus = STATUS_REVIEW
    local finalReason = tostring(addStatus)
    if addOk then
        finalStatus = STATUS_DONE
    elseif addStatus == "Partial" or addStatus == "Zero" or addStatus == "Blocked" or addStatus == "NotReady" then
        finalStatus = STATUS_PENDING
    end
    return PersistRewardRecord(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, finalStatus, totalGranted, finalReason)
end

--- 解析宠物奖励目标行（Pool 或 PetData）。
--- @param reward table 奖励配置
--- @return table|nil target 目标信息
--- @return string|nil errorReason 失败原因
local function ResolvePetTarget(reward)
    if reward.PetPool ~= nil then
        local poolName = tostring(reward.PetPool)
        local poolPath = UGCGameSystem.GetUGCResourcesFullPath(PET_POOL_TABLE_PREFIX .. poolName .. "." .. poolName) -- 前缀只是目录，先拼完整对象名再解析
        local readOk, row = pcall(function()
            return UGCGameSystem.GetTableDataByRowName(poolPath, 1)
        end)
        if not readOk or row == nil or type(row.PetPath) ~= "string" or row.PetPath == "" then
            return nil, "PetPoolRowMissing"
        end
        return {
            Source = "PetPool",
            Pool = poolName,
            Path = row.PetPath,
            Name = row.Name or PET_POOL_LABELS[poolName] or poolName,
            Texture = row.Texture or "",
            ModelName = row.ModelName or "",
            PurchaseBit = PET_POOL_BITS[poolName] or 0,
        }, nil
    end
    local petID = math.floor(tonumber(reward.PetID) or 0)
    local readOk, row = pcall(function()
        return UGCGameSystem.GetTableDataByRowName(UGCGameSystem.GetUGCResourcesFullPath(PET_DATA_TABLE_PATH), tostring(petID)) -- 服务端只认完整对象路径
    end)
    if not readOk or row == nil or type(row.PetPath) ~= "string" or row.PetPath == "" then
        return nil, "PetDataRowMissing"
    end
    return {
        Source = "PetData",
        PetID = petID,
        Path = row.PetPath,
        Name = row.Name or "",
        Texture = row.IconPath or "",
        ModelName = "",
        PurchaseBit = 0,
    }, nil
end

--- 获取宠物数组容器长度：兼容纯 Lua table 与引擎 ULuaArrayHelper（官方取长度方法为 :Num()）。
--- @param container any 数组容器
--- @return number count 元素数量（无法取得时返回 0）
local function GetPetContainerCount(container)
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

--- 检查宠物是否已拥有（存档、运行时结构、仓库、三宠永久位）。
--- @param Controller userdata 玩家控制器
--- @param archive table 最新存档
--- @param petTarget table 宠物目标
--- @return boolean owned 是否已拥有
local function IsPetOwned(Controller, archive, petTarget)
    local petPath = tostring(petTarget.Path or "")
    if petPath == "" then
        return false
    end
    local archivedPets = type(archive.PetData) == "table" and archive.PetData or {}
    for petIndex = 1, #archivedPets do
        local pet = archivedPets[petIndex]
        if type(pet) == "table" and tostring(pet.Path or "") == petPath then
            return true
        end
    end
    local petStructs = Controller and Controller.PetDataStrct or nil
    if petStructs then
        local structCount = GetPetContainerCount(petStructs) -- 兼容 ULuaArrayHelper 的 :Num()
        if structCount > 0 then
            for petIndex = 1, structCount do
                local itemOk, pet = pcall(function()
                    return petStructs[petIndex]
                end)
                if itemOk and pet ~= nil then
                    -- PetDataStrct 元素是引擎 UStruct 句柄（userdata），不是 table。
                    -- 旧实现用 type(pet)=="table" 过滤会让运行态宠物永远扫不到，改为直接取字段并 pcall 保护。
                    local fieldOk, petPathValue = pcall(function()
                        return pet.Path or nil
                    end)
                    if fieldOk and tostring(petPathValue or "") == petPath then
                        return true
                    end
                end
            end
        end
    end
    local warehouse = Controller and Controller.WarehouseData or nil
    if warehouse then
        local warehouseCount = GetPetContainerCount(warehouse) -- 兼容 ULuaArrayHelper 的 :Num()
        if warehouseCount > 0 then
            for petIndex = 1, warehouseCount do
                local entryOk, entry = pcall(function()
                    return warehouse[petIndex]
                end)
                if entryOk and entry ~= nil then
                    -- WarehouseData 同样是 ULuaArrayHelper 的 struct 数组，元素为 userdata，不能用 type 判断。
                    local actorOk, petActor = pcall(function()
                        return entry.PetActor or nil
                    end)
                    if actorOk and petActor then
                        local pathOk, actorPath = pcall(function()
                            return petActor.PetPath
                        end)
                        if pathOk and tostring(actorPath or "") == petPath then
                            return true
                        end
                    end
                end
            end
        end
    end
    local purchaseBit = tonumber(petTarget.PurchaseBit) or 0
    if purchaseBit > 0 then
        local flags = tonumber(archive.OasisPetPurchaseFlags) or tonumber(Controller and Controller._oasisPetPurchaseFlags) or 0
        if math.floor(flags / purchaseBit) % 2 == 1 then
            return true
        end
    end
    return false
end

--- 发放宠物奖励：先查重，再只 Spawn 一次；宠物数据、永久位与账本同一整档提交。
local function ExecutePetReward(PlayerPawn, Controller, uid, uidKey, grant, definition, matchedBy, reward, record)
    local target, targetError = ResolvePetTarget(reward)
    if not target then
        return PersistRewardRecord(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, STATUS_REVIEW, 0, tostring(targetError))
    end
    local latestArchive, archiveError = ReadArchiveStrict(Controller, uid)
    if not latestArchive then
        return false, tostring(archiveError)
    end
    if IsPetOwned(Controller, latestArchive, target) then
        return PersistRewardRecord(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, STATUS_DONE, math.max(math.floor(tonumber(record.RequestedCount) or 0), 0), "AlreadyOwned")
    end
    local PlayerState = UGCGameSystem.GetPlayerStateByPlayerController(Controller) -- 宠物生成所需的玩家状态
    if not PlayerState then
        return PersistRewardRecord(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, STATUS_REVIEW, 0, "PlayerStateMissing")
    end
    local hatchModelName = tostring(target.ModelName or "") -- 展示模型名（PetID 路径为空时按 PetPath 反查）
    if hatchModelName == "" then
        hatchModelName = ResolveModelNameByPetPath(target.Path)
    end
    local spawnOk, spawnedPet = pcall(function()
        return PlayerState:SpawnPet(target.Path, { X = 0, Y = 0, Z = 0 }, { X = 1.0, Y = 1.0, Z = 1.0 }, target.Name, target.Texture, nil, hatchModelName)
    end)
    if not spawnOk or not spawnedPet then
        -- SpawnPet 内部可能已有部分副作用（Actor 生成后注册失败），此时禁止循环重试。
        return PersistRewardRecord(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, STATUS_REVIEW, 0, "PetSpawnUncertain")
    end
    -- 孵化展示只由客户端播放，事件快照与账本同一次整档提交；动画失败永不重新 SpawnPet。
    local hatch = {
        EventID = BuildHatchEventID(uidKey, grant.Tag, reward.Key),
        ModelName = hatchModelName,
        PetName = tostring(target.Name or ""),
        IsFirstAdopt = false,
        NotifyState = "Pending",
        CreatedAt = NowSeconds(),
    }
    local ControllerExitGame = GetControllerExitGame()
    local saveOk, saveReason = StrictUpdateArchive(Controller, "CompensationPet:" .. tostring(grant.Tag), function(latestData)
        local claims = type(latestData[ARCHIVE_KEY]) == "table" and latestData[ARCHIVE_KEY] or {}
        local petSnapshot, petSnapshotOk, petSnapshotReason = ControllerExitGame.BuildPetDataSnapshot(Controller, type(latestData.PetData) == "table" and latestData.PetData or {})
        if not petSnapshotOk or type(petSnapshot) ~= "table" then
            ugcprint("【PlayerCompensation+ExecutePetReward】错误: 宠物快照构建失败，拒绝整次提交, Reason=" .. tostring(petSnapshotReason))
            return false
        end
        local claim = claims[grant.Tag]
        if type(claim) ~= "table" then
            return false
        end
        local rewardRecord = claim.Rewards[reward.Key]
        if type(rewardRecord) ~= "table" then
            return false
        end
        rewardRecord.Status = STATUS_DONE
        rewardRecord.GrantedCount = math.max(math.floor(tonumber(record.RequestedCount) or 0), 0)
        rewardRecord.LastReason = "Granted"
        rewardRecord.Hatch = hatch
        claim.Rewards[reward.Key] = rewardRecord
        claims[grant.Tag] = claim
        latestData[ARCHIVE_KEY] = claims
        latestData.PetData = petSnapshot
        local purchaseBit = tonumber(target.PurchaseBit) or 0
        if purchaseBit > 0 then
            local oldFlags = tonumber(latestData.OasisPetPurchaseFlags) or tonumber(Controller._oasisPetPurchaseFlags) or 0
            local newFlags = oldFlags
            if math.floor(newFlags / purchaseBit) % 2 == 0 then
                newFlags = newFlags + purchaseBit
            end
            latestData.OasisPetPurchaseFlags = newFlags
            Controller._oasisPetPurchaseFlags = newFlags
        end
        MergeBackpackSnapshot(latestData, PlayerPawn, uid, "CompensationPet:" .. tostring(grant.Tag))
        return true
    end)
    if not saveOk then
        ugcprint("【PlayerCompensation+ExecutePetReward】错误: 宠物已生成但整档保存失败，本局不重发, Tag=" .. tostring(grant.Tag) .. ", Key=" .. tostring(reward.Key) .. ", Reason=" .. tostring(saveReason))
        return false, tostring(saveReason)
    end
    if SendHatchNotify(Controller, hatch) then
        MarkHatchSent(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, hatch)
    end
    ugcprint("【PlayerCompensation+ExecutePetReward】关键数据: 宠物补偿完成, Tag=" .. tostring(grant.Tag) .. ", Key=" .. tostring(reward.Key) .. ", Pet=" .. tostring(target.Name) .. ", Path=" .. tostring(target.Path) .. ", PurchaseBit=" .. tostring(target.PurchaseBit) .. ", HatchEvent=" .. tostring(hatch.EventID) .. ", HatchModel=" .. tostring(hatchModelName))
    return true
end

--- 汇总卡类子项状态。
--- @param subItems table 子项表
--- @return string status 汇总状态
local function AggregateCardSubItems(subItems)
    if type(subItems) ~= "table" then
        return STATUS_PENDING
    end
    local hasAny = false
    local hasPending = false
    for subKey, subRecord in pairs(subItems) do
        if type(subRecord) == "table" then
            hasAny = true
            local subStatus = subRecord.Status
            if subStatus == STATUS_REVIEW or subStatus == "Uncertain" then
                return STATUS_REVIEW
            end
            if subStatus == STATUS_PENDING or subStatus == STATUS_APPLYING or subStatus == nil then
                hasPending = true
            end
        end
    end
    if not hasAny then
        return STATUS_PENDING
    end
    return hasPending and STATUS_PENDING or STATUS_DONE
end

--- 发放月卡/季卡奖励：背包子项先发，卡字段与账本同一整档提交，提交后再应用运行时属性。
local function ExecuteCardReward(PlayerPawn, Controller, uid, uidKey, grant, definition, matchedBy, reward, record)
    local PlayerGetMSCard = require("Script.gamemode.PlayerGetMSCard")
    local cardType = reward.Kind == KIND_MONTHLY and "Monthly" or "Seasonal"
    local cardOutcome = nil
    local ok, outcome = PlayerGetMSCard.ApplyCardCompensation(Controller, PlayerPawn, cardType, tonumber(reward.Count), "CompensationCard:" .. tostring(grant.Tag) .. ":" .. tostring(reward.Key), record, function(latestData, innerOutcome)
        cardOutcome = innerOutcome
        local claims = type(latestData[ARCHIVE_KEY]) == "table" and latestData[ARCHIVE_KEY] or {}
        local claim = claims[grant.Tag]
        if type(claim) ~= "table" then
            return false
        end
        local rewardRecord = claim.Rewards[reward.Key]
        if type(rewardRecord) ~= "table" then
            return false
        end
        local mergedSubItems = type(rewardRecord.SubItems) == "table" and rewardRecord.SubItems or {}
        for subKey, subRecord in pairs(innerOutcome.SubItems or {}) do
            local existing = mergedSubItems[subKey]
            if type(existing) ~= "table" or existing.Status ~= STATUS_DONE or subRecord.Status == STATUS_DONE then
                mergedSubItems[subKey] = subRecord
            end
        end
        rewardRecord.SubItems = mergedSubItems
        rewardRecord.Status = AggregateCardSubItems(mergedSubItems)
        if rewardRecord.Status == STATUS_DONE then
            rewardRecord.GrantedCount = math.max(math.floor(tonumber(rewardRecord.RequestedCount) or 0), 0)
            rewardRecord.LastReason = "Committed"
        else
            rewardRecord.GrantedCount = 0
            rewardRecord.LastReason = rewardRecord.Status == STATUS_PENDING and "SubItemsPending" or "SubItemsReview"
        end
        claim.Rewards[reward.Key] = rewardRecord
        claims[grant.Tag] = claim
        latestData[ARCHIVE_KEY] = claims
        MergeBackpackSnapshot(latestData, PlayerPawn, uid, "CompensationCard:" .. tostring(grant.Tag))
        return true
    end)
    if ok then
        ugcprint("【PlayerCompensation+ExecuteCardReward】关键数据: 卡补偿提交完成, Tag=" .. tostring(grant.Tag) .. ", Key=" .. tostring(reward.Key) .. ", CardType=" .. tostring(cardType) .. ", Count=" .. tostring(reward.Count))
        return true
    end
    -- 未产生任何发放的前置失败回退 Pending；计划构建失败属于配置/环境异常，直接 Review；
    -- 已经发过背包或提交失败则保留 Applying，重登转 Review。
    local outcomeError = type(outcome) == "table" and tostring(outcome.Error or "") or ""
    if outcomeError == "ArchiveNotReady" or outcomeError == "InvalidPlayer" or outcomeError == "NoUID" then
        local rollbackOk = PersistRewardRecord(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, STATUS_PENDING, math.max(math.floor(tonumber(record.GrantedCount) or 0), 0), outcomeError)
        return rollbackOk
    elseif outcomeError == "PlanInvalid" then
        local reviewOk = PersistRewardRecord(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, STATUS_REVIEW, 0, "PlanInvalid")
        return reviewOk
    end
    ugcprint("【PlayerCompensation+ExecuteCardReward】错误: 卡补偿提交失败，本局不重发, Tag=" .. tostring(grant.Tag) .. ", Key=" .. tostring(reward.Key) .. ", Error=" .. outcomeError)
    return false
end

-- ===== Catalog 奖励（Kind = "Catalog"）：37 项商城商品统一解析与发放 =====

--- 解析 Catalog 奖励的目录项、商品份数与实际发放单位数。
--- @return table|nil item 目录项
--- @return number count 商品份数
--- @return number units 实际发放单位数（虚拟/实体物品 = 份数 * UnitsPerProduct）
--- @return string|nil errorReason 非法原因
local function ResolveCatalogReward(reward)
    local catalog = GetCatalog()
    local item = catalog.Resolve(tostring(reward.CompensationID or ""))
    if not item then
        return nil, 0, 0, "CatalogItemUnknown"
    end
    local count = math.floor(tonumber(reward.Count) or 0)
    if count <= 0 then
        return nil, 0, 0, "CatalogCountInvalid"
    end
    local unitsPerProduct = math.floor(tonumber(item.UnitsPerProduct) or 1)
    if unitsPerProduct <= 0 then
        unitsPerProduct = 1
    end
    return item, count, count * unitsPerProduct, nil
end

--- 实体背包发放（Catalog）：按实际单位数补发剩余，失败分类沿用 BackpackCapacityHelper。
local function ExecuteCatalogBackpack(PlayerPawn, Controller, uid, uidKey, grant, definition, matchedBy, reward, record, item, units)
    local BackpackCapacityHelper = GetBackpackCapacityHelper()
    local alreadyGranted = math.max(math.floor(tonumber(record.GrantedCount) or 0), 0) -- 账本已发单位数
    local remaining = math.max(units - alreadyGranted, 0)
    if remaining <= 0 then
        return true, false
    end
    local itemID = math.floor(tonumber(item.BackpackItemID) or 0)
    local addOk, grantedCount, addStatus = BackpackCapacityHelper.TryAddItem(PlayerPawn, itemID, remaining, "PlayerCompensation." .. tostring(grant.Tag) .. "." .. tostring(reward.Key) .. "." .. tostring(item.CompensationID))
    local normalizedGranted = math.max(math.floor(tonumber(grantedCount) or 0), 0)
    local totalGranted = math.min(alreadyGranted + normalizedGranted, units)
    local finalStatus = STATUS_REVIEW
    local finalReason = tostring(addStatus)
    if addOk or totalGranted >= units then
        finalStatus = STATUS_DONE
        totalGranted = units
    elseif addStatus == "Partial" or addStatus == "Zero" or addStatus == "Blocked" or addStatus == "NotReady" then
        finalStatus = STATUS_PENDING
    end
    local persisted = PersistRewardRecord(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, finalStatus, totalGranted, finalReason, { RequestedUnits = units })
    return persisted, false
end

--- 卡类发放（Catalog）：复用既有月卡/季卡权益计划，不重复实现购买逻辑。
local function ExecuteCatalogCard(PlayerPawn, Controller, uid, uidKey, grant, definition, matchedBy, reward, record, item, count)
    local catalog = GetCatalog()
    local synthetic = {
        Key = reward.Key,
        Kind = item.Executor == catalog.EXECUTOR_MONTHLY and KIND_MONTHLY or KIND_SEASONAL,
        Count = count,
    }
    local cardOk = ExecuteCardReward(PlayerPawn, Controller, uid, uidKey, grant, definition, matchedBy, synthetic, record)
    return cardOk ~= false, false
end

--- 收集随机蛋池中「尚未拥有」的候选行（按 PetPath 去重，与既有购买逻辑一致）。
--- @return table|nil candidates 候选行数组
--- @return string|nil errorReason 读取失败原因
local function CollectUnownedEggCandidates(Controller, archive, poolName)
    local poolPath = UGCGameSystem.GetUGCResourcesFullPath(PET_POOL_TABLE_PREFIX .. tostring(poolName) .. "." .. tostring(poolName)) -- 前缀只是目录，先拼完整对象名再解析
    local countOk, rowCount = pcall(function()
        return UGCGameSystem.GetTableCount(poolPath)
    end)
    if not countOk then
        return nil, "EggPoolReadError"
    end
    local rows = tonumber(rowCount) or 0
    if rows <= 0 then
        return nil, "EggPoolMissing"
    end
    local candidates = {}
    for rowIndex = 1, rows do
        local readOk, row = pcall(function()
            return UGCGameSystem.GetTableDataByRowName(poolPath, rowIndex)
        end)
        -- 行读取失败或缺少有效 PetPath 属于池数据异常：返回错误让本项进入 Review，
        -- 不能静默跳过后把「零候选」误判成已全部拥有。
        if not readOk or row == nil or type(row.PetPath) ~= "string" or row.PetPath == "" then
            return nil, "EggPoolRowInvalid:" .. tostring(rowIndex)
        end
        if not IsPetOwned(Controller, archive, { Path = row.PetPath }) then
            candidates[#candidates + 1] = {
                Row = rowIndex,
                Id = tonumber(row.Id) or 0,
                Path = row.PetPath,
                Name = tostring(row.Name or ""),
                Texture = tostring(row.Texture or ""),
                ModelName = tostring(row.ModelName or ""),
            }
        end
    end
    return candidates, nil
end

--- 随机蛋结果冻结：选中一次并写账本回读；此后重试一律使用冻结值，绝不重新抽。
--- @return table|nil frozen 冻结的宠物快照
--- @return string|nil errorReason 失败原因（EggPoolAllOwned 表示池内已全部拥有）
local function FreezeRandomEggSelection(PlayerPawn, Controller, uid, uidKey, grant, definition, matchedBy, reward, record, item)
    local frozen = record.ResolvedPet
    if type(frozen) == "table" and type(frozen.Path) == "string" and frozen.Path ~= "" then
        return frozen, nil
    end
    local archive, archiveError = ReadArchiveStrict(Controller, uid)
    if not archive then
        return nil, tostring(archiveError)
    end
    local candidates, poolError = CollectUnownedEggCandidates(Controller, archive, tostring(item.EggPool or ""))
    if not candidates then
        return nil, tostring(poolError)
    end
    if #candidates == 0 then
        return nil, "EggPoolAllOwned"
    end
    -- 不重置全局 math.randomseed：只抽取一次，结果立即固化到账本。
    local picked = candidates[math.random(1, #candidates)]
    local snapshot = {
        Pool = tostring(item.EggPool or ""),
        Row = tostring(picked.Row),
        Id = picked.Id,
        Path = picked.Path,
        Name = picked.Name,
        Texture = picked.Texture,
        ModelName = picked.ModelName,
        CharmValue = tonumber(item.CharmValue) or 0,
    }
    local writeOk = UpdateRewardRecord(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, { ResolvedPet = snapshot, LastReason = "EggFrozen" })
    if not writeOk then
        return nil, "EggFreezeSaveFailed"
    end
    local verifyArchive = ReadArchiveStrict(Controller, uid)
    local verifyClaim = type(verifyArchive) == "table" and type(verifyArchive[ARCHIVE_KEY]) == "table" and verifyArchive[ARCHIVE_KEY][grant.Tag] or nil
    local verifyRecord = type(verifyClaim) == "table" and type(verifyClaim.Rewards) == "table" and verifyClaim.Rewards[reward.Key] or nil
    local verifyPet = type(verifyRecord) == "table" and verifyRecord.ResolvedPet or nil
    if type(verifyPet) ~= "table" or tostring(verifyPet.Path or "") ~= snapshot.Path then
        return nil, "EggFreezeNotPersisted"
    end
    ugcprint("【PlayerCompensation+FreezeRandomEggSelection】关键数据: 随机蛋结果已冻结, Pool=" .. tostring(snapshot.Pool) .. ", Pet=" .. tostring(snapshot.Name) .. ", Path=" .. tostring(snapshot.Path) .. ", Charm=" .. tostring(snapshot.CharmValue))
    return snapshot, nil
end

--- 宠物发放（Catalog）：先查重，再只 Spawn 一次；宠物快照、永久位、账本与孵化通知同一次整档提交。
local function ExecuteCatalogPet(PlayerPawn, Controller, uid, uidKey, grant, definition, matchedBy, reward, record, item)
    local catalog = GetCatalog()
    local requestedCount = math.max(math.floor(tonumber(record.RequestedCount) or 0), 0)
    local target = nil
    if item.Executor == catalog.EXECUTOR_PET_POOL then
        local resolved, resolveError = ResolvePetTarget({ PetPool = item.PetPool })
        if not resolved then
            return PersistRewardRecord(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, STATUS_REVIEW, 0, tostring(resolveError)), false
        end
        target = resolved
    else
        local frozen, freezeError = FreezeRandomEggSelection(PlayerPawn, Controller, uid, uidKey, grant, definition, matchedBy, reward, record, item)
        if not frozen then
            local reason = tostring(freezeError)
            if reason == "EggPoolAllOwned" then
                -- 池内已全部拥有：按已拥有满足，不发宠、不播“获得新宠”动画。
                return PersistRewardRecord(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, STATUS_DONE, requestedCount, "AlreadyOwnedPool"), false
            end
            return PersistRewardRecord(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, STATUS_REVIEW, 0, reason), false
        end
        target = {
            Source = "RandomEgg",
            Pool = frozen.Pool,
            Row = frozen.Row,
            Path = frozen.Path,
            Name = frozen.Name,
            Texture = frozen.Texture,
            ModelName = frozen.ModelName,
            CharmValue = frozen.CharmValue,
            PurchaseBit = 0,
        }
    end
    local latestArchive, archiveError = ReadArchiveStrict(Controller, uid)
    if not latestArchive then
        return false, false
    end
    if IsPetOwned(Controller, latestArchive, target) then
        -- 已拥有：不发宠、不播“获得新宠”，只记账。
        return PersistRewardRecord(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, STATUS_DONE, requestedCount, "AlreadyOwned"), false
    end
    local PlayerState = UGCGameSystem.GetPlayerStateByPlayerController(Controller)
    if not PlayerState then
        return PersistRewardRecord(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, STATUS_REVIEW, 0, "PlayerStateMissing"), false
    end
    local hatchModelName = tostring(target.ModelName or "")
    if hatchModelName == "" then
        hatchModelName = ResolveModelNameByPetPath(target.Path)
    end
    local spawnOk, spawnedPet = pcall(function()
        return PlayerState:SpawnPet(target.Path, { X = 0, Y = 0, Z = 0 }, { X = 1.0, Y = 1.0, Z = 1.0 }, target.Name, target.Texture, target.CharmValue, hatchModelName)
    end)
    if not spawnOk or not spawnedPet then
        return PersistRewardRecord(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, STATUS_REVIEW, 0, "PetSpawnUncertain"), false
    end
    local hatch = {
        EventID = BuildHatchEventID(uidKey, grant.Tag, reward.Key),
        ModelName = hatchModelName,
        PetName = tostring(target.Name or ""),
        IsFirstAdopt = false,
        NotifyState = "Pending",
        CreatedAt = NowSeconds(),
    }
    local ControllerExitGame = GetControllerExitGame()
    local saveOk, saveReason = StrictUpdateArchive(Controller, "CompensationCatalogPet:" .. tostring(grant.Tag), function(latestData)
        local claims = type(latestData[ARCHIVE_KEY]) == "table" and latestData[ARCHIVE_KEY] or {}
        local petSnapshot, petSnapshotOk, petSnapshotReason = ControllerExitGame.BuildPetDataSnapshot(Controller, type(latestData.PetData) == "table" and latestData.PetData or {})
        if not petSnapshotOk or type(petSnapshot) ~= "table" then
            ugcprint("【PlayerCompensation+ExecuteCatalogPet】错误: 宠物快照构建失败，拒绝整次提交, Reason=" .. tostring(petSnapshotReason))
            return false
        end
        local claim = claims[grant.Tag]
        if type(claim) ~= "table" then
            return false
        end
        local rewardRecord = claim.Rewards[reward.Key]
        if type(rewardRecord) ~= "table" then
            return false
        end
        rewardRecord.Status = STATUS_DONE
        rewardRecord.GrantedCount = requestedCount
        rewardRecord.LastReason = "Granted"
        rewardRecord.RequestedUnits = requestedCount
        rewardRecord.Hatch = hatch
        claim.Rewards[reward.Key] = rewardRecord
        claims[grant.Tag] = claim
        latestData[ARCHIVE_KEY] = claims
        latestData.PetData = petSnapshot
        local purchaseBit = tonumber(target.PurchaseBit) or 0
        if purchaseBit > 0 then
            local oldFlags = tonumber(latestData.OasisPetPurchaseFlags) or tonumber(Controller._oasisPetPurchaseFlags) or 0
            local newFlags = oldFlags
            if math.floor(newFlags / purchaseBit) % 2 == 0 then
                newFlags = newFlags + purchaseBit
            end
            latestData.OasisPetPurchaseFlags = newFlags
            Controller._oasisPetPurchaseFlags = newFlags
        end
        MergeBackpackSnapshot(latestData, PlayerPawn, uid, "CompensationCatalogPet:" .. tostring(grant.Tag))
        return true
    end)
    if not saveOk then
        ugcprint("【PlayerCompensation+ExecuteCatalogPet】错误: 宠物已生成但整档保存失败，本局不重发, Tag=" .. tostring(grant.Tag) .. ", Key=" .. tostring(reward.Key) .. ", Reason=" .. tostring(saveReason))
        return false, false
    end
    if SendHatchNotify(Controller, hatch) then
        MarkHatchSent(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, hatch)
    end
    ugcprint("【PlayerCompensation+ExecuteCatalogPet】关键数据: 宠物补偿完成, Tag=" .. tostring(grant.Tag) .. ", Key=" .. tostring(reward.Key) .. ", Catalog=" .. tostring(item.CompensationID) .. ", Pet=" .. tostring(target.Name) .. ", Path=" .. tostring(target.Path) .. ", HatchEvent=" .. tostring(hatch.EventID) .. ", HatchModel=" .. tostring(hatchModelName))
    return true, false
end

--- 取官方虚拟物品管理器（服务端全局 Actor）。
--- @return userdata|nil manager 管理器
local function GetVirtualItemManager()
    local ok, manager = pcall(function()
        return UGCGamePartSystem.GetGamePartGlobalActor("VirtualItemManager")
    end)
    if not ok then
        return nil
    end
    return manager
end

--- 绑定官方虚拟物品结果回调（每个管理器实例只绑一次，避免重复回调）。
--- @param manager userdata 管理器
--- @return boolean ok 是否已绑定
local function BindVirtualItemResult(manager)
    if not manager then
        return false
    end
    if virtualBoundManagers[manager] then
        return true
    end
    local delegate = manager.AddItemResultDelegate
    if not delegate then
        return false
    end
    local bindOk, bindError = pcall(function()
        delegate:Add(PlayerCompensation.OnVirtualItemResult, PlayerCompensation)
    end)
    if not bindOk then
        ugcprint("【PlayerCompensation+BindVirtualItemResult】错误: 绑定结果回调失败, Error=" .. tostring(bindError))
        return false
    end
    virtualBoundManagers[manager] = true
    return true
end

--- 回调结算后安排一次后续批次执行（不覆盖在途状态，TryRun 自身有重入门禁）。
local function ScheduleResume(request)
    if type(request) ~= "table" or not request.Controller then
        return
    end
    local ok, err = pcall(function()
        UGCGameSystem.SetTimer(request.Controller, function()
            PlayerCompensation.TryRun(request.PlayerPawn, request.Controller, "VirtualItemSettled")
        end, VIRTUAL_RESUME_DELAY, false)
    end)
    if not ok then
        ugcprint("【PlayerCompensation+ScheduleResume】错误: 后续批次定时器创建失败, UID=" .. tostring(request.UIDKey) .. ", Error=" .. tostring(err))
    end
end

--- 成功回调结算：只写账本，绝不再次调用 AddVirtualItem；保存失败仅有界重试保存。
--- @param request table 在途请求
--- @param saveAttempt number 保存重试序号
local function CommitVirtualSuccess(request, saveAttempt)
    local extra = {
        RequestedUnits = request.Units,
        VirtualRequest = {
            Mark = request.Mark,
            VirtualItemID = request.VirtualItemID,
            Units = request.Units,
            Attempt = request.Attempt,
            SettledAt = NowSeconds(),
        },
    }
    local saved = PersistRewardRecord(request.Controller, request.Tag, request.Grant, request.Definition, request.UIDKey, request.MatchedBy, request.PlayerPawn, request.RewardKey, STATUS_DONE, request.Units, "Granted", extra)
    if saved then
        if virtualActiveRequests[request.UIDKey] == request then
            virtualActiveRequests[request.UIDKey] = nil
        end
        virtualLateRequests[request.UIDKey] = nil
        ugcprint("【PlayerCompensation+CommitVirtualSuccess】关键数据: 虚拟物品补偿到账并记账, UID=" .. tostring(request.UIDKey) .. ", Tag=" .. tostring(request.Tag) .. ", Key=" .. tostring(request.RewardKey) .. ", VirtualItemID=" .. tostring(request.VirtualItemID) .. ", Units=" .. tostring(request.Units))
        ScheduleResume(request)
        return true
    end
    local nextAttempt = (tonumber(saveAttempt) or 1)
    if nextAttempt < VIRTUAL_SAVE_MAX_RETRIES then
        ugcprint("【PlayerCompensation+CommitVirtualSuccess】分支: 到账已确认但保存失败，只重试保存, UID=" .. tostring(request.UIDKey) .. ", Key=" .. tostring(request.RewardKey) .. ", Attempt=" .. tostring(nextAttempt))
        local timerOk = pcall(function()
            UGCGameSystem.SetTimer(request.Controller, function()
                CommitVirtualSuccess(request, nextAttempt + 1)
            end, VIRTUAL_SAVE_RETRY_DELAY, false)
        end)
        if timerOk then
            return false
        end
    end
    -- 保存彻底失败：保留 Applying 记录等重登转 Review，本进程停止继续发；绝不重发请求。
    virtualSessionBlocked[request.UIDKey] = "VirtualSaveFailed"
    ugcprint("【PlayerCompensation+CommitVirtualSuccess】错误: 到账已确认但保存连续失败，停止本进程后续虚拟发放, UID=" .. tostring(request.UIDKey) .. ", Key=" .. tostring(request.RewardKey))
    return false
end

--- 失败回调结算：明确未到账，回落 Pending 等待下次触发，不立即循环调用。
local function CommitVirtualFailure(request)
    PersistRewardRecord(request.Controller, request.Tag, request.Grant, request.Definition, request.UIDKey, request.MatchedBy, request.PlayerPawn, request.RewardKey, STATUS_PENDING, 0, "VirtualItemFailed", {
        RequestedUnits = request.Units,
        VirtualRequest = { Mark = request.Mark, VirtualItemID = request.VirtualItemID, Units = request.Units, Attempt = request.Attempt, FailedAt = NowSeconds() },
    })
    if virtualActiveRequests[request.UIDKey] == request then
        virtualActiveRequests[request.UIDKey] = nil
    end
    ScheduleResume(request)
end

--- 发起一次官方虚拟库存发放：先严格写 Applying 并回读，再登记在途请求，最后调用官方接口。
--- @return string outcome "waiting" 表示等待异步回调；"pending"/"failed" 表示本轮已结束
--- @return string|nil reason 说明
local function StartCatalogVirtualRequest(PlayerPawn, Controller, uid, uidKey, grant, definition, matchedBy, reward, record, item, units)
    if type(virtualActiveRequests[uidKey]) == "table" then
        return "waiting", "VirtualRequestInFlight"
    end
    local blockedReason = virtualSessionBlocked[uidKey]
    if blockedReason then
        return "pending", "VirtualSessionBlocked:" .. tostring(blockedReason)
    end
    local manager = GetVirtualItemManager()
    if not manager then
        return "pending", "VirtualItemManagerMissing"
    end
    if not BindVirtualItemResult(manager) then
        return "pending", "VirtualItemDelegateMissing"
    end
    local BackpackCapacityHelper = GetBackpackCapacityHelper()
    local checkOk, blocked = pcall(function()
        return BackpackCapacityHelper.CheckGrantBlocked(PlayerPawn, math.floor(tonumber(item.ExpectedMappedItemID) or 0))
    end)
    if checkOk and blocked then
        return "pending", "BackpackBlocked"
    end
    local virtualItemID = math.floor(tonumber(item.VirtualItemID) or 0)
    local attempt = (tonumber(record.VirtualAttempt) or 0) + 1
    local mark = "comp|" .. tostring(uidKey) .. "|" .. tostring(grant.Tag) .. "|" .. tostring(reward.Key) .. "|" .. tostring(attempt)
    local writingOk = PersistRewardRecord(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, STATUS_APPLYING, 0, "ApplyingVirtual", {
        RequestedUnits = units,
        VirtualAttempt = attempt,
        VirtualRequest = { Mark = mark, VirtualItemID = virtualItemID, Units = units, Attempt = attempt, MappedItemID = tonumber(item.ExpectedMappedItemID) or 0 },
    })
    if not writingOk then
        return "failed", "ApplyingSaveFailed"
    end
    local verifyArchive, verifyError = ReadArchiveStrict(Controller, uid)
    if not verifyArchive then
        return "failed", tostring(verifyError)
    end
    local verifyClaim = type(verifyArchive[ARCHIVE_KEY]) == "table" and verifyArchive[ARCHIVE_KEY][grant.Tag] or nil
    local verifyRecord = type(verifyClaim) == "table" and type(verifyClaim.Rewards) == "table" and verifyClaim.Rewards[reward.Key] or nil
    local verifyRequest = type(verifyRecord) == "table" and verifyRecord.VirtualRequest or nil
    if type(verifyRecord) ~= "table" or verifyRecord.Status ~= STATUS_APPLYING or type(verifyRequest) ~= "table" or tostring(verifyRequest.Mark or "") ~= mark then
        ugcprint("【PlayerCompensation+StartCatalogVirtualRequest】错误: Applying/请求关联未落盘，停止本项发放, Tag=" .. tostring(grant.Tag) .. ", Key=" .. tostring(reward.Key))
        return "failed", "ApplyingNotPersisted"
    end
    local request = {
        UID = uid,
        UIDKey = uidKey,
        Tag = grant.Tag,
        Grant = grant,
        Definition = definition,
        MatchedBy = matchedBy,
        RewardKey = reward.Key,
        PlayerPawn = PlayerPawn,
        Controller = Controller,
        Mark = mark,
        VirtualItemID = virtualItemID,
        Units = units,
        Attempt = attempt,
        Settling = false,
    }
    virtualActiveRequests[uidKey] = request -- 先登记再调用，兼容同步回调
    pcall(function()
        UGCGameSystem.SetTimer(Controller, function()
            PlayerCompensation.HandleVirtualTimeout(uidKey, mark)
        end, VIRTUAL_TIMEOUT_SECONDS, false)
    end)
    local callOk, callResult = pcall(function()
        return manager:AddVirtualItem(Controller, virtualItemID, units, mark)
    end)
    if not callOk then
        -- 调用异常：副作用可能已发生，禁止重发；转入迟到收敛与停发流程。
        if virtualActiveRequests[uidKey] == request then
            virtualActiveRequests[uidKey] = nil
        end
        virtualLateRequests[uidKey] = request
        virtualSessionBlocked[uidKey] = "VirtualItemCallError"
        PersistRewardRecord(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, STATUS_REVIEW, 0, "VirtualItemCallError", {
            RequestedUnits = units,
            VirtualRequest = { Mark = mark, VirtualItemID = virtualItemID, Units = units, Attempt = attempt, ErrorAt = NowSeconds() },
        })
        ugcprint("【PlayerCompensation+StartCatalogVirtualRequest】错误: AddVirtualItem 调用异常，按不确定停发, Tag=" .. tostring(grant.Tag) .. ", Key=" .. tostring(reward.Key) .. ", Error=" .. tostring(callResult))
        return "failed", "VirtualItemCallError"
    end
    if callResult == false then
        -- 官方接口明确拒绝：没有进入库存流程，回落 Pending 允许下次重试。
        if virtualActiveRequests[uidKey] == request then
            virtualActiveRequests[uidKey] = nil
        end
        return "pending", "VirtualItemRejected"
    end
    ugcprint("【PlayerCompensation+StartCatalogVirtualRequest】数据: 已发起官方虚拟库存发放, UID=" .. tostring(uidKey) .. ", Tag=" .. tostring(grant.Tag) .. ", Key=" .. tostring(reward.Key) .. ", VirtualItemID=" .. tostring(virtualItemID) .. ", Units=" .. tostring(units) .. ", Mark=" .. tostring(mark))
    return "waiting", nil
end

--- Catalog 奖励统一入口：按执行器分发；返回 (ok, deferred)。
local function ExecuteCatalogReward(PlayerPawn, Controller, uid, uidKey, grant, definition, matchedBy, reward, record)
    local catalog = GetCatalog()
    local item, count, units, resolveError = ResolveCatalogReward(reward)
    if not item then
        PersistRewardRecord(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, STATUS_REVIEW, 0, tostring(resolveError))
        return true, false
    end
    local executor = item.Executor
    if executor == catalog.EXECUTOR_VIRTUAL then
        local outcome, reason = StartCatalogVirtualRequest(PlayerPawn, Controller, uid, uidKey, grant, definition, matchedBy, reward, record, item, units)
        if outcome == "waiting" then
            return true, true
        end
        if outcome == "pending" then
            return PersistRewardRecord(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, STATUS_PENDING, math.max(math.floor(tonumber(record.GrantedCount) or 0), 0), tostring(reason), { RequestedUnits = units }), false
        end
        return true, false
    elseif executor == catalog.EXECUTOR_BACKPACK then
        return ExecuteCatalogBackpack(PlayerPawn, Controller, uid, uidKey, grant, definition, matchedBy, reward, record, item, units)
    elseif executor == catalog.EXECUTOR_PET_POOL or executor == catalog.EXECUTOR_RANDOM_EGG then
        return ExecuteCatalogPet(PlayerPawn, Controller, uid, uidKey, grant, definition, matchedBy, reward, record, item)
    elseif executor == catalog.EXECUTOR_MONTHLY or executor == catalog.EXECUTOR_SEASONAL then
        return ExecuteCatalogCard(PlayerPawn, Controller, uid, uidKey, grant, definition, matchedBy, reward, record, item, count)
    end
    PersistRewardRecord(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, STATUS_REVIEW, 0, "CatalogExecutorInvalid")
    return true, false
end

--- 官方虚拟库存结果回调：只结算本模块发起、且 UID/RequestMark/物品/数量完全匹配的请求。
--- RequestMark 只用于关联，不是后端幂等键；重复/无关/跨局回包一律忽略。
--- @param self table 本模块（委托接收者）
--- @param Result table 官方回调结果（bSucceeded/PlayerKey/ItemList/RequestMark/Source）
function PlayerCompensation.OnVirtualItemResult(self, Result)
    if type(Result) ~= "table" then
        return
    end
    local serverOk, isServer = pcall(function()
        return UGCGameSystem.IsServer()
    end)
    if not serverOk or isServer ~= true then
        return
    end
    local mark = Result.RequestMark
    if type(mark) ~= "string" or mark == "" then
        return
    end
    local request = nil
    local isLate = false
    for _, active in pairs(virtualActiveRequests) do
        if type(active) == "table" and active.Mark == mark then
            request = active
            break
        end
    end
    if not request then
        for _, late in pairs(virtualLateRequests) do
            if type(late) == "table" and late.Mark == mark then
                request = late
                isLate = true
                break
            end
        end
    end
    if type(request) ~= "table" then
        return -- 不是本模块发起的请求（购买/礼包/其他系统回调），不参与补偿结算
    end
    local uidOk, replyUID = pcall(function()
        return UGCGameSystem.GetUIDByPlayerController(request.Controller)
    end)
    if not uidOk or tostring(replyUID or "") ~= tostring(request.UID) then
        ugcprint("【PlayerCompensation+OnVirtualItemResult】警告: 回包 UID 与当前控制器不一致，忽略, Mark=" .. tostring(mark) .. ", ReplyUID=" .. tostring(replyUID))
        return
    end
    local itemList = type(Result.ItemList) == "table" and Result.ItemList or {}
    local units = tonumber(itemList[request.VirtualItemID]) or tonumber(itemList[tostring(request.VirtualItemID)]) or 0
    local succeeded = Result.bSucceeded == true
    if succeeded then
        if math.floor(units) ~= request.Units then
            -- 同一 RequestMark 的数量异常：视为不确定，停止自动发放。
            if virtualActiveRequests[request.UIDKey] == request then
                virtualActiveRequests[request.UIDKey] = nil
            end
            virtualLateRequests[request.UIDKey] = nil
            virtualSessionBlocked[request.UIDKey] = "VirtualItemAmountMismatch"
            PersistRewardRecord(request.Controller, request.Tag, request.Grant, request.Definition, request.UIDKey, request.MatchedBy, request.PlayerPawn, request.RewardKey, STATUS_REVIEW, 0, "VirtualItemAmountMismatch", {
                RequestedUnits = request.Units,
                VirtualRequest = { Mark = request.Mark, VirtualItemID = request.VirtualItemID, Units = request.Units, Attempt = request.Attempt, ReplyUnits = math.floor(units), SettledAt = NowSeconds() },
            })
            ugcprint("【PlayerCompensation+OnVirtualItemResult】错误: 回包数量与请求不一致，停止自动发放, Mark=" .. tostring(mark) .. ", Expect=" .. tostring(request.Units) .. ", Reply=" .. tostring(units))
            return
        end
        request.Settling = true
        CommitVirtualSuccess(request, 1)
        return
    end
    if isLate then
        virtualLateRequests[request.UIDKey] = nil
        ugcprint("【PlayerCompensation+OnVirtualItemResult】分支: 迟到失败回包，忽略（已在超时流程处理）, Mark=" .. tostring(mark))
        return
    end
    CommitVirtualFailure(request)
end

--- 虚拟库存请求超时：转 Review 并停止本进程后续虚拟发放；迟到成功仍可收敛为 Done。
--- @param uidKey string 当前 UID 字符串
--- @param mark string 请求标记
function PlayerCompensation.HandleVirtualTimeout(uidKey, mark)
    local request = virtualActiveRequests[uidKey]
    if type(request) ~= "table" or request.Mark ~= mark or request.Settling then
        return
    end
    virtualActiveRequests[uidKey] = nil
    virtualLateRequests[uidKey] = request
    virtualSessionBlocked[uidKey] = "VirtualItemTimeout"
    PersistRewardRecord(request.Controller, request.Tag, request.Grant, request.Definition, uidKey, request.MatchedBy, request.PlayerPawn, request.RewardKey, STATUS_REVIEW, 0, "VirtualItemTimeout", {
        RequestedUnits = request.Units,
        VirtualRequest = { Mark = request.Mark, VirtualItemID = request.VirtualItemID, Units = request.Units, Attempt = request.Attempt, TimedOutAt = NowSeconds() },
    })
    ugcprint("【PlayerCompensation+HandleVirtualTimeout】错误: 虚拟库存请求超时，转入 Review 并停止本进程后续发放, UID=" .. tostring(uidKey) .. ", Key=" .. tostring(request.RewardKey) .. ", Mark=" .. tostring(mark))
end

--- 处理单个奖励：先写 Applying 并回读，再发放一次，最后写回实际结果。
--- @return boolean ok 状态是否已确定写回（false 表示本局应停止该批次后续项）
--- @return boolean deferred 是否进入异步等待（虚拟库存请求在途，本轮应退出）
local function ProcessReward(PlayerPawn, Controller, uid, uidKey, grant, definition, matchedBy, reward, record)
    local applyOk = WithClaim(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, "CompensationApply:" .. tostring(reward.Key), function(claim)
        local rewardRecord = claim.Rewards[reward.Key]
        if type(rewardRecord) ~= "table" then
            return false
        end
        rewardRecord.Status = STATUS_APPLYING
        rewardRecord.LastReason = "Applying"
        return true
    end, true)
    if not applyOk then
        return false, false
    end
    local latestArchive, archiveError = ReadArchiveStrict(Controller, uid)
    if not latestArchive then
        ugcprint("【PlayerCompensation+ProcessReward】错误: Applying 后回读存档失败，停止本项发放, Tag=" .. tostring(grant.Tag) .. ", Key=" .. tostring(reward.Key) .. ", Error=" .. tostring(archiveError))
        return false, false
    end
    local claim = type(latestArchive[ARCHIVE_KEY]) == "table" and latestArchive[ARCHIVE_KEY][grant.Tag] or nil
    local applyingRecord = type(claim) == "table" and type(claim.Rewards) == "table" and claim.Rewards[reward.Key] or nil
    if type(applyingRecord) ~= "table" or applyingRecord.Status ~= STATUS_APPLYING then
        ugcprint("【PlayerCompensation+ProcessReward】错误: Applying 未落盘或账本被并发修改，停止本项发放, Tag=" .. tostring(grant.Tag) .. ", Key=" .. tostring(reward.Key))
        return false, false
    end
    local kind = reward.Kind
    if kind == KIND_BACKPACK then
        return ExecuteBackpackReward(PlayerPawn, Controller, uid, uidKey, grant, definition, matchedBy, reward, applyingRecord), false
    elseif kind == KIND_PET then
        return ExecutePetReward(PlayerPawn, Controller, uid, uidKey, grant, definition, matchedBy, reward, applyingRecord), false
    elseif kind == KIND_MONTHLY or kind == KIND_SEASONAL then
        return ExecuteCardReward(PlayerPawn, Controller, uid, uidKey, grant, definition, matchedBy, reward, applyingRecord), false
    elseif kind == KIND_CATALOG then
        return ExecuteCatalogReward(PlayerPawn, Controller, uid, uidKey, grant, definition, matchedBy, reward, applyingRecord)
    end
    return PersistRewardRecord(Controller, grant.Tag, grant, definition, uidKey, matchedBy, PlayerPawn, reward.Key, STATUS_REVIEW, 0, "KindInvalid"), false
end

--- 单次执行补偿：准备账本、逐项发放、全部完成后写 CompletedAt。
--- @param PlayerPawn userdata 玩家 Pawn
--- @param Controller userdata 玩家控制器
--- @param uid number 玩家 UID
--- @param uidKey string UID 字符串
--- @param Source string 触发来源
--- @return boolean ok 是否完成一次执行
--- @return string|nil errorReason 失败原因
local function RunOnce(PlayerPawn, Controller, uid, uidKey, Source)
    local config = require("Script.Common.PlayerCompensationConfig")
    local grants = type(config.Grants) == "table" and config.Grants or {}
    local playerName = PlayerCompensation.GetPlayerName(PlayerPawn)
    local contexts = {}
    local prepareNeedsSave = false
    local activeForThisController = virtualActiveRequests[uidKey] -- 本控制器仍在等待的虚拟库存请求
    if type(activeForThisController) == "table" and activeForThisController.Controller ~= Controller then
        activeForThisController = nil
    end
    local hasInFlightRequest = type(activeForThisController) == "table"
    StrictUpdateArchive(Controller, "CompensationPrepare", function(latestData)
        local claims = type(latestData[ARCHIVE_KEY]) == "table" and latestData[ARCHIVE_KEY] or {}
        for grantIndex = 1, #grants do
            local grant = grants[grantIndex]
            local definition, definitionError = PlayerCompensation.BuildDefinition(grant)
            if definition then
                local matched, matchedBy = PlayerCompensation.MatchGrant(grant, uidKey, playerName)
                if matched then
                    local grantValid, grantError = ValidateGrant(grant)
                    if grantValid then
                        local claim = claims[grant.Tag]
                        if type(claim) ~= "table" then
                            claim = CreateClaim(grant, definition, uidKey, matchedBy, NowSeconds())
                            claims[grant.Tag] = claim
                            prepareNeedsSave = true
                        elseif claim.Definition ~= definition then
                            MarkClaimReview(claim, "DefinitionChanged")
                            prepareNeedsSave = true
                        elseif tostring(claim.BoundUID) ~= uidKey then
                            MarkClaimReview(claim, "BoundUIDMismatch")
                            prepareNeedsSave = true
                        elseif not hasInFlightRequest and (tonumber(claim.CompletedAt) or 0) <= 0 and type(claim.Rewards) == "table" then
                            for rewardKey, rewardRecord in pairs(claim.Rewards) do
                                if type(rewardRecord) == "table" and rewardRecord.Status == STATUS_APPLYING then
                                    MarkClaimReview(claim, "StaleApplying")
                                    prepareNeedsSave = true
                                    break
                                end
                            end
                        end
                        contexts[#contexts + 1] = { Grant = grant, Definition = definition, MatchedBy = matchedBy }
                    else
                        ugcprint("【PlayerCompensation+RunOnce】错误: 批次运行时校验失败，跳过, Tag=" .. tostring(grant.Tag) .. ", Error=" .. tostring(grantError))
                    end
                end
            else
                ugcprint("【PlayerCompensation+RunOnce】错误: 批次配置无效，跳过, Index=" .. tostring(grantIndex) .. ", Error=" .. tostring(definitionError))
            end
        end
        if #contexts == 0 and not prepareNeedsSave then
            return false
        end
        latestData[ARCHIVE_KEY] = claims
        MergeBackpackSnapshot(latestData, PlayerPawn, uid, "CompensationPrepare")
        return true
    end)
    if #contexts == 0 then
        return true, nil
    end
    -- 准备阶段即使返回 false（例如全部已完成、无需写档）也继续用最新存档处理。
    local currentArchive = ReadArchiveStrict(Controller, uid)
    if not currentArchive then
        ugcprint("【PlayerCompensation+RunOnce】错误: 准备阶段后回读存档失败, UID=" .. tostring(uid) .. ", Source=" .. tostring(Source))
        return false, "ArchiveNotReady"
    end
    for contextIndex = 1, #contexts do
        local context = contexts[contextIndex]
        local grant = context.Grant
        local claim = type(currentArchive[ARCHIVE_KEY]) == "table" and currentArchive[ARCHIVE_KEY][grant.Tag] or nil
        -- 记住本轮控制器；换控制器（跨会话/重连）视为新会话，丢弃旧的在途与停发标记，
        -- 让「同 UID 遗留 Applying」继续走账本自身的 Review 判定，而不是被进程缓存误判为在途。
        if virtualSessionOwners[uidKey] ~= Controller then
            virtualSessionOwners[uidKey] = Controller
            virtualActiveRequests[uidKey] = nil
            virtualLateRequests[uidKey] = nil
            virtualSessionBlocked[uidKey] = nil
        end
        local inFlightRequest = virtualActiveRequests[uidKey]
        if type(inFlightRequest) == "table" then
            ugcprint("【PlayerCompensation+RunOnce】分支: 同 UID 仍有在途虚拟库存请求，本轮等待回调后再继续, UID=" .. tostring(uidKey) .. ", Mark=" .. tostring(inFlightRequest.Mark))
            return true, nil
        end
        if type(claim) == "table" and (tonumber(claim.CompletedAt) or 0) <= 0 and claim.Definition == context.Definition and tostring(claim.BoundUID) == uidKey then
            local stopBatch = false
            local batchDeferred = false
            for rewardIndex = 1, #grant.Rewards do
                local reward = grant.Rewards[rewardIndex]
                local rewardRecord = type(claim.Rewards) == "table" and claim.Rewards[reward.Key] or nil
                if type(rewardRecord) == "table" and rewardRecord.Status == STATUS_PENDING then
                    local processed, deferred = ProcessReward(PlayerPawn, Controller, uid, uidKey, grant, context.Definition, context.MatchedBy, reward, rewardRecord)
                    if not processed then
                        stopBatch = true
                        break
                    end
                    if deferred then
                        batchDeferred = true
                        break
                    end
                    currentArchive = ReadArchiveStrict(Controller, uid) or currentArchive
                    claim = type(currentArchive[ARCHIVE_KEY]) == "table" and currentArchive[ARCHIVE_KEY][grant.Tag] or claim
                end
            end
            if not stopBatch and not batchDeferred then
                local allDone = true
                local rewardCount = 0
                if type(claim.Rewards) == "table" then
                    for rewardKey, rewardRecord in pairs(claim.Rewards) do
                        rewardCount = rewardCount + 1
                        if type(rewardRecord) ~= "table" or rewardRecord.Status ~= STATUS_DONE then
                            allDone = false
                        end
                    end
                else
                    allDone = false
                end
                if allDone and rewardCount > 0 then
                    WithClaim(Controller, grant.Tag, grant, context.Definition, uidKey, context.MatchedBy, PlayerPawn, "CompensationComplete:" .. tostring(grant.Tag), function(latestClaim)
                        latestClaim.CompletedAt = NowSeconds()
                        return true
                    end, true)
                end
            end
        end
        -- 已发宠但通知未发出的补偿项：本次登录只补播放通知（绝不重新发宠），完成后写 Sent。
        local resendClaim = type(currentArchive[ARCHIVE_KEY]) == "table" and currentArchive[ARCHIVE_KEY][grant.Tag] or nil
        if type(resendClaim) == "table" and resendClaim.Definition == context.Definition then
            ResendPendingHatchEvents(PlayerPawn, Controller, uid, uidKey, grant, context.Definition, context.MatchedBy, resendClaim)
        end
    end
    ugcprint("【PlayerCompensation+RunOnce】出口: UID=" .. tostring(uidKey) .. ", Source=" .. tostring(Source) .. ", BatchCount=" .. tostring(#contexts))
    return true, nil
end

--- 登录后尝试执行补偿（由 PetActorDic.LoadPlayerArchive 在读档与卡每日检测之后调用）。
--- @param PlayerPawn userdata 玩家 Pawn
--- @param Controller userdata 玩家控制器
--- @param Source string 触发来源
--- @return boolean ok 是否执行（无匹配/关闭时返回 false）
--- @return string|nil errorReason 未执行原因
function PlayerCompensation.TryRun(PlayerPawn, Controller, Source)
    local config = require("Script.Common.PlayerCompensationConfig")
    if type(config) ~= "table" or config.Enabled ~= true then
        return false, "Disabled"
    end
    if not PlayerPawn or not Controller then
        return false, "InvalidPlayer"
    end
    local uid = UGCGameSystem.GetUIDByPlayerPawn(PlayerPawn) -- 当前玩家UID
    if not uid then
        uid = UGCGameSystem.GetUIDByPlayerController(Controller)
    end
    if not uid or tonumber(uid) == nil or tonumber(uid) <= 0 then
        return false, "InvalidUID"
    end
    local uidKey = tostring(uid)
    if runningUIDs[uidKey] then
        return false, "Running"
    end
    local ready, notReadyReason = PlayerCompensation.GetReadiness(Controller)
    if not ready then
        if notReadyReason == "BackpackRestorePending" or notReadyReason == "BackpackRestoreUnknown" then
            ScheduleDeferredRetry(PlayerPawn, Controller, Source)
        end
        return false, notReadyReason
    end
    runningUIDs[uidKey] = true
    local runOk, runResult = pcall(function()
        return RunOnce(PlayerPawn, Controller, uid, uidKey, Source)
    end)
    runningUIDs[uidKey] = nil
    deferCounts[uidKey] = nil
    if not runOk then
        ugcprint("【PlayerCompensation+TryRun】错误: 补偿执行异常, UID=" .. tostring(uidKey) .. ", Source=" .. tostring(Source) .. ", Error=" .. tostring(runResult))
        return false, "RunError"
    end
    return runResult == true, nil
end

return PlayerCompensation
