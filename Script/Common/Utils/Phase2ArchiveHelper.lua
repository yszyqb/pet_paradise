--- （2）期存档 Schema 扩展、SoulWallet 虚拟账本与 PendingRewardItems 满包补发队列公共模块
--- 严格遵循《000_存档数据总表.md》与混合存储规范：不改旧表结构，向后 100% 兼容老存档
local Phase2ArchiveHelper = {}

local BackpackCapacityHelper = require("Script.Common.Utils.BackpackCapacityHelper")

Phase2ArchiveHelper.TOP_LEVEL_KEYS = {
    "TempleLevels",
    "TempleOrderLedger",
    "WheelPity",
    "SoulWallet",
    "PetDexUnlocked",
    "PendingRewardItems",
}

-- 预留给后续期数透传的顶层表键，避免旧运行态写回时丢失已存在数据
Phase2ArchiveHelper.PASSTHROUGH_KEYS = {
    "WorkMaterials", -- 新区掉落的虚拟材料，键为道具编号字符串
    "ShopBenefits", -- 限时权益、使用上限与领取日期
    "AutoCareEndTime",
    "EquippedTitle",
    "TaskProgressV2",
    "TotalRechargeCoin",
    "BattlePassData",
}

local function DeepCopyValue(value, visited)
    if type(value) ~= "table" then
        return value
    end
    local seen = visited or {}
    if seen[value] then
        return seen[value]
    end
    local copy = {}
    seen[value] = copy
    for k, v in pairs(value) do
        copy[DeepCopyValue(k, seen)] = DeepCopyValue(v, seen)
    end
    return copy
end

local function ToSafeNonNegativeInt(value, defaultValue)
    local num = tonumber(value)
    if num == nil or num ~= num or num - num ~= 0 then
        return defaultValue or 0
    end
    return math.max(0, math.floor(num))
end

--- 构造默认（2）期运行态/存档状态树
--- @return table
function Phase2ArchiveHelper.CreateDefaultState()
    return {
        TempleLevels = { 0, 0, 0, 0, 0, 0 },
        TempleOrderLedger = {},
        WheelPity = {
            ssr = 0,
            ur = 0,
            dailyDiscountDate = "",
            freeDay = "",
            sandWeeklyResetAt = 0,
            sandWeeklyCounts = {},
            sandPeriodCounts = {},
        },
        SoulWallet = {
            LuckyStarSand = 0,
            UniversalSoulShard = 0,
            PetExclusiveShards = {},
        },
        PetDexUnlocked = {
            pets = {},
            claimedBonds = 0,
            claimedMilestones = 0,
            titles = {},
            avatarFrames = {},
            backfillDone = false,
        },
        PendingRewardItems = {},
    }
end

--- 规范化（2）期状态字段，兼容老存档缺失或部分损坏字段
--- @param source table|nil 存档根表或已有状态表
--- @return table normalized
function Phase2ArchiveHelper.NormalizeState(source)
    local state = Phase2ArchiveHelper.CreateDefaultState()
    if type(source) ~= "table" then
        return state
    end

    -- 1. TempleLevels (1..6)
    if type(source.TempleLevels) == "table" then
        for i = 1, 6 do
            local maxLv = (i == 6) and 1 or 5
            local lv = ToSafeNonNegativeInt(source.TempleLevels[i] or source.TempleLevels[tostring(i)], 0)
            state.TempleLevels[i] = math.min(lv, maxLv)
        end
    end

    -- 2. TempleOrderLedger
    if type(source.TempleOrderLedger) == "table" then
        for k, v in pairs(source.TempleOrderLedger) do
            if type(v) == "table" then
                state.TempleOrderLedger[tostring(k)] = DeepCopyValue(v)
            end
        end
    end

    -- 3. WheelPity
    if type(source.WheelPity) == "table" then
        local wp = source.WheelPity
        state.WheelPity.ssr = math.min(ToSafeNonNegativeInt(wp.ssr, 0), 9)
        state.WheelPity.ur = math.min(ToSafeNonNegativeInt(wp.ur, 0), 49)
        local dateStr = tostring(wp.dailyDiscountDate or wp.freeDay or "")
        state.WheelPity.dailyDiscountDate = dateStr
        state.WheelPity.freeDay = dateStr
        state.WheelPity.sandWeeklyResetAt = ToSafeNonNegativeInt(wp.sandWeeklyResetAt, 0)
        if type(wp.sandWeeklyCounts) == "table" then
            for k, v in pairs(wp.sandWeeklyCounts) do
                state.WheelPity.sandWeeklyCounts[tostring(k)] = ToSafeNonNegativeInt(v, 0)
            end
        end
        if type(wp.sandPeriodCounts) == "table" then
            for k, v in pairs(wp.sandPeriodCounts) do
                state.WheelPity.sandPeriodCounts[tostring(k)] = ToSafeNonNegativeInt(v, 0)
            end
        end
    end

    -- 4. SoulWallet 虚拟账本
    if type(source.SoulWallet) == "table" then
        local sw = source.SoulWallet
        state.SoulWallet.LuckyStarSand = ToSafeNonNegativeInt(sw.LuckyStarSand, 0)
        state.SoulWallet.UniversalSoulShard = ToSafeNonNegativeInt(sw.UniversalSoulShard, 0)
        if type(sw.PetExclusiveShards) == "table" then
            for petKey, count in pairs(sw.PetExclusiveShards) do
                local normalizedCount = ToSafeNonNegativeInt(count, 0)
                if normalizedCount > 0 then
                    state.SoulWallet.PetExclusiveShards[tostring(petKey)] = normalizedCount
                end
            end
        end
    end

    -- 5. PetDexUnlocked
    if type(source.PetDexUnlocked) == "table" then
        local dex = source.PetDexUnlocked
        if type(dex.pets) == "table" then
            for petKey, info in pairs(dex.pets) do
                if type(info) == "table" and info.unlocked == true then
                    state.PetDexUnlocked.pets[tostring(petKey)] = {
                        unlocked = true,
                        maxStar = math.min(ToSafeNonNegativeInt(info.maxStar, 0), 5),
                        maxRebirth = ToSafeNonNegativeInt(info.maxRebirth, 0),
                    }
                end
            end
        end
        state.PetDexUnlocked.claimedBonds = ToSafeNonNegativeInt(dex.claimedBonds, 0)
        state.PetDexUnlocked.claimedMilestones = ToSafeNonNegativeInt(dex.claimedMilestones, 0)
        if type(dex.titles) == "table" then
            for titleKey, unlocked in pairs(dex.titles) do
                if unlocked == true then
                    state.PetDexUnlocked.titles[tostring(titleKey)] = true
                end
            end
        end
        if type(dex.avatarFrames) == "table" then
            for frameKey, unlocked in pairs(dex.avatarFrames) do
                if unlocked == true then
                    state.PetDexUnlocked.avatarFrames[tostring(frameKey)] = true
                end
            end
        end
        state.PetDexUnlocked.backfillDone = dex.backfillDone == true
    end

    -- 6. PendingRewardItems
    if type(source.PendingRewardItems) == "table" then
        for _, entry in ipairs(source.PendingRewardItems) do
            if type(entry) == "table" then
                local itemId = ToSafeNonNegativeInt(entry.itemId, 0)
                local count = ToSafeNonNegativeInt(entry.count, 0)
                if itemId > 0 and count > 0 then
                    state.PendingRewardItems[#state.PendingRewardItems + 1] = {
                        itemId = itemId,
                        count = count,
                        source = tostring(entry.source or "phase2"),
                        confirmRequired = entry.confirmRequired == true or nil,
                    }
                end
            end
        end
    end

    return state
end

--- 从存档恢复并挂载到控制器（_Phase2State）
--- @param controller userdata|table
--- @param archiveData table|nil
--- @return table state
function Phase2ArchiveHelper.RestoreIntoController(controller, archiveData)
    local state = Phase2ArchiveHelper.NormalizeState(archiveData)
    if type(archiveData) == "table" then
        for _, key in ipairs(Phase2ArchiveHelper.PASSTHROUGH_KEYS) do
            if archiveData[key] ~= nil then
                state[key] = DeepCopyValue(archiveData[key])
            end
        end
    end
    if controller then
        controller._Phase2State = state
    end
    return state
end

--- 获取控制器上的（2）期状态（不存在时按默认空表惰性初始化）
--- @param controller userdata|table|nil
--- @return table|nil state
function Phase2ArchiveHelper.GetControllerState(controller)
    if not controller then
        return nil
    end
    if type(controller._Phase2State) ~= "table" then
        controller._Phase2State = Phase2ArchiveHelper.CreateDefaultState()
    end
    return controller._Phase2State
end

-- 图鉴奖励按位单调合并，不能用 max（例如 1、2 应合成 3）。兼容没有 bit32 的引擎。
local function JoinFlags(a,b)
    if a ~= a or b ~= b or a == math.huge or b == math.huge then return a end
    local base, added = 1,0
    while b >= 1 do
        if b%2 == 1 and math.floor(a/base)%2 == 0 then added = added + base end
        b,base = math.floor(b/2),base*2
    end
    return a+added
end

local function KeepDexProof(data,normalized)
    if type(data.PetDexUnlocked) ~= "table" then return end
    local durable = Phase2ArchiveHelper.NormalizeState(data)
    local old, live = durable.PetDexUnlocked, normalized.PetDexUnlocked
    local claims = JoinFlags(live.claimedMilestones,old.claimedMilestones)
    local behind = claims ~= live.claimedMilestones
    live.claimedMilestones = claims
    live.claimedBonds = JoinFlags(live.claimedBonds,old.claimedBonds)
    live.backfillDone = live.backfillDone or old.backfillDone
    for key in pairs(old.titles) do
        if not live.titles[key] then behind = true end
        live.titles[key] = true
    end
    for key in pairs(old.avatarFrames) do live.avatarFrames[key] = true end
    for key,row in pairs(old.pets) do
        local pet = live.pets[key] or {}
        pet.unlocked = true
        pet.maxStar = math.max(row.maxStar, pet.maxStar or 0)
        pet.maxRebirth = math.max(row.maxRebirth, pet.maxRebirth or 0)
        live.pets[key] = pet
    end
    for key,value in pairs(data.PetDexUnlocked) do
        if live[key] == nil then live[key] = DeepCopyValue(value) end
    end
    if not behind then return end
    -- 只保护比内存更新的图鉴凭证对应的待发项；相同代正常出队绝不能复活。
    local queue, index = normalized.PendingRewardItems, {}
    for _,entry in ipairs(queue) do index[entry.source] = entry end
    for _,entry in ipairs(durable.PendingRewardItems) do
        if entry.source:match("^DexMilestone_%d+$") then
            local pending = index[entry.source]
            if not pending then
                queue[#queue+1] = entry
                index[entry.source] = entry
            elseif pending.itemId == entry.itemId then
                pending.count = math.min(pending.count,entry.count)
                pending.confirmRequired = pending.confirmRequired or entry.confirmRequired
            end
        end
    end
end

--- 将控制器上的（2）期状态安全合并进待提交存档表（绝不丢弃存档既有更高版本字段）
--- @param playerData table 完整玩家存档表
--- @param controller userdata|table|nil 玩家控制器
--- @return table playerData
function Phase2ArchiveHelper.MergeIntoArchive(playerData, controller)
    if type(playerData) ~= "table" then
        return playerData
    end
    local runtimeState = controller and controller._Phase2State or nil
    local source = type(runtimeState) == "table" and runtimeState or playerData
    local normalized = Phase2ArchiveHelper.NormalizeState(source)
    KeepDexProof(playerData,normalized)
    for _, key in ipairs(Phase2ArchiveHelper.TOP_LEVEL_KEYS) do
        playerData[key] = DeepCopyValue(normalized[key])
    end
    if type(runtimeState) == "table" then
        for _, key in ipairs(Phase2ArchiveHelper.PASSTHROUGH_KEYS) do
            -- 装备称号由 TitleState 权威写入，旧的二期镜像不应回滚较新的选择。
            if runtimeState[key] ~= nil and (key ~= "EquippedTitle" or playerData[key] == nil) then
                playerData[key] = DeepCopyValue(runtimeState[key])
            end
        end
    end
    return playerData
end

-- ==================== SoulWallet 虚拟账本原子操作 ====================

-- 材料没有实体背包行。扣除失败不改变余额，退款使用同一入口。
function Phase2ArchiveHelper.ChangeWorkMaterial(controller, id, delta)
    -- 只接受可精确表示的整数；异常账本不可当作空钱包覆盖。
    local limit = 9007199254740991
    if not controller or not require("Script.Common.Utils.WorkAreaConfig").MATERIAL_IDS[id]
        or type(delta) ~= "number" or delta ~= delta or math.abs(delta) > limit
        or delta ~= math.floor(delta) then return false, 0 end
    if controller._Phase2State ~= nil and type(controller._Phase2State) ~= "table" then return false, 0 end
    local state = Phase2ArchiveHelper.GetControllerState(controller)
    if state.WorkMaterials ~= nil and type(state.WorkMaterials) ~= "table" then return false, 0 end
    local items = state.WorkMaterials or {}
    -- 同一 ID 的数字键与字符串键不可混用（与 GM 检查一致）。
    if items[id] ~= nil then return false, 0 end
    local key = tostring(id)
    local count = tonumber(items[key])
    if items[key] == nil then count = 0 end
    if not count or count ~= count or count < 0 or count > limit or count ~= math.floor(count) then
        return false, 0
    end
    if delta < -count or delta > limit - count then return false, count end
    local nextCount = count + delta
    if delta ~= 0 then
        items[key] = nextCount
        state.WorkMaterials = items
    end
    return true, nextCount
end

function Phase2ArchiveHelper.GrantWorkDrop(pawn, controller, id, count, source)
    local cfg = require("Script.Common.Utils.WorkAreaConfig")
    if id == cfg.SAND_ID then
        return Phase2ArchiveHelper.AddLuckyStarSand(Phase2ArchiveHelper.GetControllerState(controller), count)
    elseif cfg.MATERIAL_IDS[id] then
        return Phase2ArchiveHelper.ChangeWorkMaterial(controller, id, count)
    end
    return Phase2ArchiveHelper.GrantItemOrEnqueue(pawn, controller, id, count, source)
end

function Phase2ArchiveHelper.AddLuckyStarSand(state, delta)
    if type(state) ~= "table" then return 0 end
    state.SoulWallet = type(state.SoulWallet) == "table" and state.SoulWallet or { LuckyStarSand = 0, UniversalSoulShard = 0, PetExclusiveShards = {} }
    local addVal = ToSafeNonNegativeInt(delta, 0)
    state.SoulWallet.LuckyStarSand = ToSafeNonNegativeInt(state.SoulWallet.LuckyStarSand, 0) + addVal
    return state.SoulWallet.LuckyStarSand
end

function Phase2ArchiveHelper.ConsumeLuckyStarSand(state, cost)
    if type(state) ~= "table" or type(state.SoulWallet) ~= "table" then
        return false, "wallet_missing"
    end
    local need = ToSafeNonNegativeInt(cost, 0)
    if need <= 0 then
        return false, "invalid_cost"
    end
    local cur = ToSafeNonNegativeInt(state.SoulWallet.LuckyStarSand, 0)
    if cur < need then
        return false, "insufficient_sand"
    end
    state.SoulWallet.LuckyStarSand = cur - need
    return true, state.SoulWallet.LuckyStarSand
end

function Phase2ArchiveHelper.AddUniversalShard(state, delta)
    if type(state) ~= "table" then return 0 end
    state.SoulWallet = type(state.SoulWallet) == "table" and state.SoulWallet or { LuckyStarSand = 0, UniversalSoulShard = 0, PetExclusiveShards = {} }
    local addVal = ToSafeNonNegativeInt(delta, 0)
    state.SoulWallet.UniversalSoulShard = ToSafeNonNegativeInt(state.SoulWallet.UniversalSoulShard, 0) + addVal
    return state.SoulWallet.UniversalSoulShard
end

function Phase2ArchiveHelper.ConsumeUniversalShard(state, cost)
    if type(state) ~= "table" or type(state.SoulWallet) ~= "table" then
        return false, "wallet_missing"
    end
    local need = ToSafeNonNegativeInt(cost, 0)
    if need <= 0 then
        return false, "invalid_cost"
    end
    local cur = ToSafeNonNegativeInt(state.SoulWallet.UniversalSoulShard, 0)
    if cur < need then
        return false, "insufficient_universal_shard"
    end
    state.SoulWallet.UniversalSoulShard = cur - need
    return true, state.SoulWallet.UniversalSoulShard
end

function Phase2ArchiveHelper.AddExclusiveShard(state, petKey, delta)
    if type(state) ~= "table" or petKey == nil or tostring(petKey) == "" then return 0 end
    state.SoulWallet = type(state.SoulWallet) == "table" and state.SoulWallet or { LuckyStarSand = 0, UniversalSoulShard = 0, PetExclusiveShards = {} }
    state.SoulWallet.PetExclusiveShards = type(state.SoulWallet.PetExclusiveShards) == "table" and state.SoulWallet.PetExclusiveShards or {}
    local k = tostring(petKey)
    local cur = ToSafeNonNegativeInt(state.SoulWallet.PetExclusiveShards[k], 0)
    local nextVal = cur + ToSafeNonNegativeInt(delta, 0)
    state.SoulWallet.PetExclusiveShards[k] = nextVal
    return nextVal
end

function Phase2ArchiveHelper.GetExclusiveShardCount(state, petKey)
    if type(state) ~= "table" or type(state.SoulWallet) ~= "table" or type(state.SoulWallet.PetExclusiveShards) ~= "table" then
        return 0
    end
    return ToSafeNonNegativeInt(state.SoulWallet.PetExclusiveShards[tostring(petKey)], 0)
end

function Phase2ArchiveHelper.ConsumeExclusiveShard(state, petKey, cost)
    if type(state) ~= "table" or type(state.SoulWallet) ~= "table" or type(state.SoulWallet.PetExclusiveShards) ~= "table" then
        return false, "wallet_missing"
    end
    local need = ToSafeNonNegativeInt(cost, 0)
    if need <= 0 then
        return false, "invalid_cost"
    end
    local k = tostring(petKey)
    local cur = ToSafeNonNegativeInt(state.SoulWallet.PetExclusiveShards[k], 0)
    if cur < need then
        return false, "insufficient_exclusive_shard"
    end
    local nextVal = cur - need
    if nextVal > 0 then
        state.SoulWallet.PetExclusiveShards[k] = nextVal
    else
        state.SoulWallet.PetExclusiveShards[k] = nil
    end
    return true, nextVal
end

-- ==================== PendingRewardItems 统一满包排队与补发 ====================

-- 旧/虚拟策划物品 ID → 权威物编实体 ID 兼容映射（用于待发队列、旧存档与任务迁移）
Phase2ArchiveHelper.LEGACY_ITEM_ID_MAP = {
    [8320007] = 8310083, -- 定魂锁
    [8320008] = 8310084, -- 神话洗练石
    [8320009] = 8310085, -- 转生保级符
    [8320013] = 8310108, -- 轮盘单抽券
    [8320014] = 8310109, -- 轮盘十连券
    [8320031] = 8310106, -- SSR 新宠自选箱
    [8320032] = 8310107, -- UR 至尊神兽自选箱
    [8320041] = 8310111, -- 定魂锁碎片
    [8320042] = 8310112, -- 神话洗练碎片
    [8320045] = 8310110, -- 转生晶石
}

function Phase2ArchiveHelper.NormalizeItemId(itemId)
    local id = ToSafeNonNegativeInt(itemId, 0)
    return Phase2ArchiveHelper.LEGACY_ITEM_ID_MAP[id] or id
end

--- 将实体道具推入统一满包补发队列（同 ItemID + 同 source 合并计数）
--- @param state table
--- @param itemId number
--- @param count number
--- @param source string|nil
function Phase2ArchiveHelper.EnqueuePendingReward(state, itemId, count, source)
    if type(state) ~= "table" then
        return false
    end
    local id = Phase2ArchiveHelper.NormalizeItemId(itemId)
    local qty = ToSafeNonNegativeInt(count, 0)
    if id <= 0 or qty <= 0 then
        return false
    end
    local src = tostring(source or "phase2")
    state.PendingRewardItems = type(state.PendingRewardItems) == "table" and state.PendingRewardItems or {}
    for _, entry in ipairs(state.PendingRewardItems) do
        if entry.itemId == id and entry.source == src then
            entry.count = ToSafeNonNegativeInt(entry.count, 0) + qty
            return true
        end
    end
    state.PendingRewardItems[#state.PendingRewardItems + 1] = {
        itemId = id,
        count = qty,
        source = src,
    }
    return true
end

--- 发放道具：优先走 BackpackCapacityHelper.TryAddItem；若满包或背包未就绪则记入 PendingRewardItems
--- @param playerPawn userdata|nil
--- @param controller userdata|table
--- @param itemId number
--- @param count number
--- @param source string|nil
--- @return string status "Granted" | "PartialQueued" | "Queued" | "Invalid"
--- @return number grantedCount
--- @return number queuedCount
function Phase2ArchiveHelper.GrantItemOrEnqueue(playerPawn, controller, itemId, count, source)
    local id = Phase2ArchiveHelper.NormalizeItemId(itemId)
    local qty = ToSafeNonNegativeInt(count, 0)
    if id <= 0 or qty <= 0 then
        return "Invalid", 0, 0
    end
    local state = Phase2ArchiveHelper.GetControllerState(controller)
    local targetOwner = playerPawn or controller
    local granted = 0
    if targetOwner and BackpackCapacityHelper and BackpackCapacityHelper.TryAddItem then
        local ok, actualGranted = BackpackCapacityHelper.TryAddItem(targetOwner, id, qty, source or "Phase2Reward")
        actualGranted = ToSafeNonNegativeInt(actualGranted, 0)
        if ok and actualGranted == 0 then
            -- 兼容旧版或无明细返回值：TryAddItem 返回 true 即视为全额到账
            actualGranted = qty
        end
        granted = math.min(qty, actualGranted)
    end
    local remaining = qty - granted
    if remaining > 0 and state then
        Phase2ArchiveHelper.EnqueuePendingReward(state, id, remaining, source)
        return granted > 0 and "PartialQueued" or "Queued", granted, remaining
    end
    return granted > 0 and "Granted" or "Invalid", granted, 0
end

-- 图鉴称号的组合奖只认实际到账差额。物品已添加后接口仍可能抛错。
local dexItems = { DexMilestone_5 = 8310008, DexMilestone_10 = 8310106, DexMilestone_15 = 8310107 }
local function VerifiedDexCount(owner, id)
    local ok, n = pcall(function() return UGCBackpackSystemV2.GetItemCountV2(owner, id) end)
    if ok and type(n) == "number" and n >= 0 and n < math.huge and n == math.floor(n) then return n end
end

local function DeliverDexItem(owner, id, qty, entry)
    if entry.confirmRequired then return 0, true end
    local before = VerifiedDexCount(owner, id)
    if not before or (owner._OfflineMaterialTargets or {})[id] then return 0 end
    local called, ok, n, code = pcall(BackpackCapacityHelper.TryAddItem, owner, id, qty, entry.source)
    if called and (code == "Blocked" or code == "NotReady" or code == "Invalid") then return 0 end
    local after = VerifiedDexCount(owner, id)
    if after and after >= before and after <= before + qty then
        local actual = after - before
        if not (called and (ok or code == "Partial") and tonumber(n) and tonumber(n) > actual) then return actual end
    end
    -- 实物可能已发。标记待核对，序列化后也禁止再次盲发。
    ugcprint("【Phase2ArchiveHelper】图鉴待发道具到账无法确认: " .. tostring(entry.source))
    return 0, true
end

--- 登录读档且背包恢复完成后，尝试补发 PendingRewardItems 中的待发道具
--- @param playerPawn userdata|nil
--- @param controller userdata|table
--- @return number flushedCount 实际补发件数
--- @return number remainingCount 仍保留队列中的条目数
function Phase2ArchiveHelper.FlushPendingRewards(playerPawn, controller)
    local state = Phase2ArchiveHelper.GetControllerState(controller)
    if not state or type(state.PendingRewardItems) ~= "table" or #state.PendingRewardItems == 0 then
        return 0, 0
    end
    local targetOwner = playerPawn or controller
    if not targetOwner then
        return 0, #state.PendingRewardItems
    end
    local flushedCount = 0
    local nextQueue = {}
    for _, entry in ipairs(state.PendingRewardItems) do
        local id = Phase2ArchiveHelper.NormalizeItemId(entry.itemId)
        local qty = ToSafeNonNegativeInt(entry.count, 0)
        if id > 0 and qty > 0 then
            local granted, confirmRequired
            if dexItems[entry.source] == id or tostring(entry.source):sub(1,5)=="Task:" then
                granted, confirmRequired = DeliverDexItem(targetOwner, id, qty, entry)
            else
                local ok, actualGranted = BackpackCapacityHelper.TryAddItem(targetOwner, id, qty, entry.source or "PendingRewardItems")
                granted = ToSafeNonNegativeInt(actualGranted, 0)
                if ok and granted == 0 then granted = qty end
                granted = math.min(qty, granted)
            end
            flushedCount = flushedCount + granted
            local left = qty - granted
            if left > 0 then
                nextQueue[#nextQueue + 1] = {
                    itemId = id,
                    count = left,
                    source = entry.source or "PendingRewardItems",
                    confirmRequired = confirmRequired,
                }
            end
        end
    end
    state.PendingRewardItems = nextQueue
    return flushedCount, #nextQueue
end

--- 一次性幂等迁移老存档 WorkMaterials 中的 8320041/8320042/8320045 到实体背包 8310111/8310112/8310110
--- @param playerPawn userdata|nil
--- @param controller userdata|table
--- @return number migratedCount 实际迁入数量之和
function Phase2ArchiveHelper.MigrateWorkMaterialsToBackpack(playerPawn, controller)
    local state = Phase2ArchiveHelper.GetControllerState(controller)
    if not state or type(state.WorkMaterials) ~= "table" then
        return 0
    end
    local map = {
        ["8320041"] = 8310111, -- 定魂锁碎片
        ["8320042"] = 8310112, -- 神话洗练碎片
        ["8320045"] = 8310110, -- 转生晶石
    }
    local migrated = 0
    for oldKey, newId in pairs(map) do
        local qty = ToSafeNonNegativeInt(state.WorkMaterials[oldKey], 0)
        local numQty = ToSafeNonNegativeInt(state.WorkMaterials[tonumber(oldKey)], 0)
        local total = qty + numQty
        if total > 0 then
            Phase2ArchiveHelper.GrantItemOrEnqueue(playerPawn, controller, newId, total, "MigrateWorkMat_" .. oldKey)
            state.WorkMaterials[oldKey] = nil
            state.WorkMaterials[tonumber(oldKey)] = nil
            migrated = migrated + total
        end
    end
    return migrated
end

-- ==================== 纯 Lua 运行时宠物元数据注册表 ====================
-- 因 Controller.PetDataStrct 为 UE UStruct 数组（FPetDataStrct 仅含 17 基础字段），
-- 运行态写入其表的 PetKey/StarLevel/RebirthLevel 等扩展字段可能被 UE 结构体裁剪丢失；
-- 因此在 Controller._PetRuntimeMeta[petActor] 保留权威运行时元数据，供升级/档次/光环/存盘共用。

--- 清空控制器持有的运行时宠物元数据注册表
--- @param controller userdata|table|nil
function Phase2ArchiveHelper.ClearPetRuntimeMeta(controller)
    if not controller then
        return
    end
    pcall(function()
        controller._PetRuntimeMeta = {}
        controller._WarehouseFavoriteByEntry = nil -- 换档时清除上一会话的标记及待提交批次。
    end)
end

--- 写入或合并单只宠物运行时元数据，并尽力同步到 PetActor.PetKey
--- @param controller userdata|table|nil
--- @param petActor any
--- @param meta table|nil `{ PetKey, StarLevel, RebirthLevel, Path, Behavior, IsFavorite }`
--- @return table|nil
function Phase2ArchiveHelper.SetPetRuntimeMeta(controller, petActor, meta)
    if not controller or not petActor or type(meta) ~= "table" then
        return nil
    end
    local store = nil
    local okStore = pcall(function()
        if type(controller._PetRuntimeMeta) ~= "table" then
            controller._PetRuntimeMeta = {}
        end
        store = controller._PetRuntimeMeta
    end)
    if not okStore or type(store) ~= "table" then
        return nil
    end
    local existing = type(store[petActor]) == "table" and store[petActor] or {}
    -- 仅显式布尔值改变心爱标记，升星等局部合并保留已有状态。
    local isFavorite = existing.IsFavorite == true
    if type(meta.IsFavorite) == "boolean" then
        isFavorite = meta.IsFavorite
    end
    local resolvedKey = meta.PetKey
    if type(resolvedKey) ~= "string" or resolvedKey == "" then
        resolvedKey = existing.PetKey
    end
    local star = meta.StarLevel ~= nil and math.min(5, ToSafeNonNegativeInt(meta.StarLevel, 0))
        or math.min(5, ToSafeNonNegativeInt(existing.StarLevel, 0))
    local rebirth = meta.RebirthLevel ~= nil and ToSafeNonNegativeInt(meta.RebirthLevel, 0)
        or ToSafeNonNegativeInt(existing.RebirthLevel, 0)
    local path = (type(meta.Path) == "string" and meta.Path ~= "") and meta.Path or (existing.Path or "")
    local behavior = meta.Behavior ~= nil and math.floor(tonumber(meta.Behavior) or 1)
        or (existing.Behavior ~= nil and math.floor(tonumber(existing.Behavior) or 1) or 1)

    local merged = {
        PetKey = (type(resolvedKey) == "string" and resolvedKey ~= "") and resolvedKey or nil,
        StarLevel = star,
        RebirthLevel = rebirth,
        IsFavorite = isFavorite,
        Path = path,
        Behavior = behavior,
    }
    store[petActor] = merged
    if merged.PetKey then
        pcall(function()
            petActor.PetKey = merged.PetKey
        end)
    end
    return merged
end

--- 读取单只宠物运行时元数据
--- @param controller userdata|table|nil
--- @param petActor any
--- @return table|nil
function Phase2ArchiveHelper.GetPetRuntimeMeta(controller, petActor)
    if not controller or not petActor then
        return nil
    end
    local result = nil
    pcall(function()
        if type(controller._PetRuntimeMeta) == "table" then
            local m = controller._PetRuntimeMeta[petActor]
            if type(m) == "table" then
                result = m
            end
        end
    end)
    return result
end

--- 更新单只宠物的运行时 Behavior 并尽力同步到 PetDataStrct 对应快照项
--- @param controller userdata|table|nil
--- @param petActor any
--- @param behavior number
function Phase2ArchiveHelper.UpdatePetRuntimeBehavior(controller, petActor, behavior)
    if not controller or not petActor then
        return
    end
    local b = math.floor(tonumber(behavior) or 1)
    pcall(function()
        if type(controller._PetRuntimeMeta) == "table" and type(controller._PetRuntimeMeta[petActor]) == "table" then
            controller._PetRuntimeMeta[petActor].Behavior = b
        end
    end)
    pcall(function()
        local structList = controller.PetDataStrct
        if structList then
            for i = 1, #structList do
                local item = structList[i]
                if item and item.PetActor == petActor then
                    item.Behavior = b
                    break
                end
            end
        end
    end)
end

--- 从运行时元数据表注销指定宠物
--- @param controller userdata|table|nil
--- @param petActor any
function Phase2ArchiveHelper.RemovePetRuntimeMeta(controller, petActor)
    if not controller or not petActor then
        return
    end
    pcall(function()
        if type(controller._PetRuntimeMeta) == "table" then
            controller._PetRuntimeMeta[petActor] = nil
        end
    end)
end

return Phase2ArchiveHelper
