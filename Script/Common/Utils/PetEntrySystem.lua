-- PetEntrySystem.lua - 【B 组·词条】逻辑（v5 策划 12 页）
-- 必须提供：
--   PetEntrySystem.GetSlots(pet)                -> 4 槽数据
--   PetEntrySystem.GetUnlockedSlotCount(pet)    -> number（按转生数）
--   PetEntrySystem.Polish(pet, lockCount, useMythStone)  -- 仅服务端；返回结果
--   PetEntrySystem.RegisterPool(pet)            -- 把词条效果写入 BonusPool.PetSet
--   PetEntrySystem.OnLevelUp / 转生变化时刷新
-- 禁止改 WorkGold；效果一律经 BonusPool 生效。
--
-- 数据落盘（PetPersist）：
--   "Entries"    = { [槽位] = { Id, Name, Category, Unit, Quality, QualityId, Value } }
--   "PolishPity" = { NormalNoPurple, NormalNoOrange, NormalNoRed, MythNoRed }
-- 一律不写引擎属性（Gold 只做扣费读写，不存词条状态）。
--
-- 洗练规则（策划 12 页）：
--   费用 = 该转生阶段基础费 × 锁定系数（1/4/16/64）× (1 - 洗练减免，上限 90%)
--   锁定槽位选择：在「已解锁且已有词条」的槽里按品质从高到低锁定前 N 条（同品质按槽位序号）
--   保底：普通 20 次未出紫+ → 必 ≥SSR；60 次未出橙+ → 必 ≥UR；200 次未出红 → 必出 SP；
--         神话石 15 次未出红 → 必出 SP。计数按「一次洗练」累加，出对应品质即重置。

local PetEntryConfig = require("Script.Common.Utils.PetEntryConfig")
local PetPersist = require("Script.Common.Utils.PetPersist")
local BonusPool = require("Script.Common.Utils.BonusPool")

local PetEntrySystem = {}

local PERSIST_ENTRIES = "Entries"
local PERSIST_PITY = "PolishPity"
local SOURCE_PREFIX = "Entry:"

-- 随机源（允许自测替换成可复现序列）
local RandomSource = math.random

-- ==================== 内部工具 ====================

local function Num(value)
    local number = tonumber(value)
    if number == nil or number ~= number then
        return 0
    end
    return number
end

local function Clamp(value, minValue, maxValue)
    local number = Num(value)
    if number < minValue then
        return minValue
    end
    if number > maxValue then
        return maxValue
    end
    return number
end

local function PetLabel(pet)
    if pet == nil then
        return "nil"
    end
    local ok, name = pcall(function()
        return pet:GetName()
    end)
    if ok and name ~= nil and tostring(name) ~= "" then
        return tostring(name)
    end
    return tostring(pet)
end

-- 写入必须能确认是服务端，未知环境不能默认为可支付。
local function IsServer()
    if not UGCGameSystem then return false end
    local ok, server = pcall(UGCGameSystem.IsServer)
    return ok and server == true
end

--- 取宠物主人（优先 Pawn，Gold 属性挂在 Pawn 上）
--- @param pet userdata 宠物 Actor
--- @return userdata|nil
local function ResolvePlayerActor(pet)
    if pet == nil then
        return nil
    end
    local owner = nil
    pcall(function()
        owner = UGCActorComponentUtility.GetOwner(pet)
    end)
    if owner == nil then
        pcall(function()
            owner = pet.Player
        end)
    end
    if owner == nil then
        return nil
    end
    local playerPawn = owner
    pcall(function()
        if owner.Pawn ~= nil then
            playerPawn = owner.Pawn
        end
    end)
    return playerPawn or owner
end

local function RawGold(playerActor)
    if playerActor == nil or UGCAttributeSystem == nil then return nil end
    local ok, gold = pcall(UGCAttributeSystem.GetGameAttributeValue, playerActor, "Gold")
    gold = ok and tonumber(gold)
    if gold and gold >= 0 and gold < math.huge then return gold end
end

-- 正差额表示上次属性舍入少扣的金币，负值表示多扣。所有宠物共用同一玩家账。
local function GoldState(player)
    local raw = RawGold(player)
    if raw == nil then return nil end
    if not IsServer() then return raw, 0 end
    local ok, uid = pcall(function()
        return UGCGameSystem.GetUIDByPlayerPawn(player)
    end)
    if not ok or not uid then
        ok, uid = pcall(function()
            local pc = UGCGameSystem.GetPlayerControllerByPlayerPawn(player)
            return pc and UGCGameSystem.GetUIDByPlayerController(pc)
        end)
    end
    if not ok or not uid then return nil end
    local archive = require("Script.gamemode.PlayerExitGame")
    local cache = archive.GetCachedPlayerAttributes(uid)
    return raw, Num(cache and cache.EntryGoldResidual), archive, uid
end

local function ReadGold(player)
    local raw, residual = GoldState(player)
    return raw and math.max(0, raw - residual) or 0, raw ~= nil
end

-- 按 IEEE 754 单精度最近偶数舍入计算唯一允许的投影，不能按余额比例放宽误差。
local function ProjectGold(value)
    if value == 0 then return 0 end
    local step = 1
    while value >= 16777216 * step do step = step * 2 end
    while value < 8388608 * step and step > 2^-149 do step = step / 2 end
    local scaled = value / step
    local n = math.floor(scaled)
    if scaled-n > 0.5 or (scaled-n == 0.5 and n%2 == 1) then n = n+1 end
    return n * step
end

--- 写金币并回读校验
--- @return boolean
local function WriteGold(playerActor, value)
    if playerActor == nil or UGCAttributeSystem == nil then
        return false
    end
    if not (value >= 0 and value < math.huge) then return false end
    local ok, result = pcall(UGCAttributeSystem.SetGameAttributeValue, playerActor, "Gold", value)
    if not ok or result == false then return false end
    local readBack = RawGold(playerActor)
    return readBack == value or readBack == ProjectGold(value), readBack
end

-- 背包读失败不能当作 0：特别是刚好要扣完和部分扣除时。
local function Inventory(player, id)
    if not player or not UGCBackpackSystemV2 then return nil end
    local ok, value = pcall(UGCBackpackSystemV2.GetItemCountV2, player, id)
    local n = ok and tonumber(value)
    if n and n >= 0 and n < math.huge and n == math.floor(n) then return n end
    return nil
end

local function ReadItemCount(player, id)
    return Inventory(player, id) or 0
end

--- 取原始词条表（不创建，返回空表）
local function GetEntriesTable(pet)
    local entries = PetPersist.Get(pet, PERSIST_ENTRIES, nil)
    if type(entries) ~= "table" then
        return {}
    end
    local slots = {}
    for i=1,PetEntryConfig.SLOT_COUNT do
        local n,s=entries[i],entries[tostring(i)]
        if n == nil or s == nil then slots[i] = n or s end
    end
    return slots
end

-- 旧档支持数字或字符串槽号，但未识别的数据不能作为战力或被付费洗练覆盖。
local function ValidEntry(e, slot)
    if type(e) ~= "table" or type(e.Id) ~= "string" then return false end
    local cfg = PetEntryConfig.GetEntry(e.Id)
    local quality = PetEntryConfig.GetQualityByIndex(e.Quality)
    local range = cfg and quality and cfg.Tiers and cfg.Tiers[quality.Index]
    local value = tonumber(e.Value)
    return range ~= nil and value ~= nil and value >= range[1] - 1e-7 and value <= range[2] + 1e-7
        and (e.QualityId == nil or e.QualityId == quality.Id)
        and (e.Slot == nil or slot == nil or tonumber(e.Slot) == slot)
end

local function OwnFields(original)
    local out={}
    if type(original) == "table" then for k,v in pairs(original) do out[k]=v end end
    return out
end

-- Preserve unknown fields and the spelling of each existing legacy slot key.
-- Only known slots and pity counters are mutated; do not discard newer data.
local function WritebackTables(pet, entries, pity)
    local rows=OwnFields(PetPersist.Get(pet,PERSIST_ENTRIES))
    for i=1,PetEntryConfig.SLOT_COUNT do
        local s=tostring(i)
        local key=rows[s]~=nil and s or i
        rows[key]=entries[i]
    end
    local counters=OwnFields(PetPersist.Get(pet,PERSIST_PITY))
    for k,v in pairs(pity) do counters[k]=v end
    return rows,counters
end

local function PityCount(v)
    local n=tonumber(v)
    if n and n>=0 and n<=2147483647 and n==math.floor(n) then return n end
end

local function ValidRecords(pet)
    local rows = PetPersist.Get(pet, PERSIST_ENTRIES)
    local pity = PetPersist.Get(pet, PERSIST_PITY)
    if pity ~= nil then
        if type(pity) ~= "table" then return false end
        for _,key in ipairs({"NormalNoPurple","NormalNoOrange","NormalNoRed","MythNoRed"}) do
            if pity[key] ~= nil then
                if not PityCount(pity[key]) then return false end
            end
        end
    end
    if rows == nil then return true end
    if type(rows) ~= "table" then return false end
    for i=1,PetEntryConfig.SLOT_COUNT do
        local a, b = rows[i], rows[tostring(i)]
        if (a ~= nil and b ~= nil) or (a ~= nil and not ValidEntry(a,i))
            or (b ~= nil and not ValidEntry(b,i)) then return false end
    end
    return true
end

--- 转生次数：优先 A 组 RebornSystem，其次 PetPersist 常见字段，最后只读引擎属性兜底
--- @param pet userdata 宠物 Actor
--- @return number
function PetEntrySystem.GetRebornCount(pet)
    if pet == nil then
        return 0
    end

    local okRequire, RebornSystem = pcall(require, "Script.Common.Utils.RebornSystem")
    if okRequire and type(RebornSystem) == "table" and type(RebornSystem.GetRebornCount) == "function" then
        local okCall, count = pcall(RebornSystem.GetRebornCount, pet)
        local value = okCall and tonumber(count) or nil
        if value ~= nil and value >= 0 then
            return math.floor(value)
        end
    end

    local entryFields = { "RebornCount", "Reborn" }
    for _, field in ipairs(entryFields) do
        local raw = PetPersist.Get(pet, field, nil)
        if type(raw) == "table" then
            raw = raw.Count or raw.RebornCount or raw.Value
        end
        local value = tonumber(raw)
        if value ~= nil and value >= 0 then
            return math.floor(value)
        end
    end

    if UGCAttributeSystem ~= nil then
        for _, attribute in ipairs(entryFields) do
            local okRead, raw = pcall(UGCAttributeSystem.GetGameAttributeValue, pet, attribute)
            local value = okRead and tonumber(raw) or nil
            if value ~= nil and value >= 0 then
                return math.floor(value)
            end
        end
    end

    return 0
end

--- 保底计数器（补齐缺省值）
--- @param pet userdata 宠物 Actor
--- @return table
local function ReadPity(pet)
    local raw = PetPersist.Get(pet, PERSIST_PITY, nil)
    local pity = {
        NormalNoPurple = 0,
        NormalNoOrange = 0,
        NormalNoRed = 0,
        MythNoRed = 0,
    }
    if type(raw) == "table" then
        pity.NormalNoPurple = PityCount(raw.NormalNoPurple) or 0
        pity.NormalNoOrange = PityCount(raw.NormalNoOrange) or 0
        pity.NormalNoRed = PityCount(raw.NormalNoRed) or 0
        pity.MythNoRed = PityCount(raw.MythNoRed) or 0
    end
    return pity
end

-- Convert the authoritative abstract balance into a stable float32 backing
-- value plus the remaining debit. The attempt is reapplied to a fixed pair,
-- never by subtracting again after a submitted operation.
local function PlanGold(raw,residual,cost)
    local debit=residual+cost
    local target=raw-debit
    if not (target>=0 and target<math.huge) then return nil end
    local projected=ProjectGold(target)
    return projected,debit-(raw-projected)
end

local function ResolvePetRow(payload,pc,pet)
    local exp=require("Script.gamemode.ExpLevelUp")
    local matched
    for _,entry in ipairs(exp.GetProgressEntries(pc) or {}) do
        if entry.Actor==pet then
            if matched or not entry.Record or entry.Record.PetActor~=pet then return nil end
            matched=entry
        end
    end
    local index=matched and matched.OriginIndex
    if type(index)~="number" or index<1 or index~=math.floor(index) then return nil end
    local rows=payload and payload.PetData
    local row=type(rows)=="table" and rows[index]
    if type(row)~="table" or type(row.Path)~="string" or row.Path=="" then return nil end
    local path=matched.Record.Path or matched.Record.PetPath
    if path and path~="" and path~=row.Path then return nil end
    return row
end

local function ApplyGold(pc,player,cost,runtime)
    if UGCGameSystem.GetPlayerPawnByPlayerController(pc)~=player then return false end
    local raw,residual,archive,uid=GoldState(player)
    if not raw or not archive or not uid then return false end
    if runtime.raw==nil then
        local target,newResidual=PlanGold(raw,residual,cost)
        if target==nil then return false end
        runtime.raw,runtime.residual,runtime.target,runtime.newResidual=raw,residual,target,newResidual
    end
    if raw~=runtime.raw and raw~=runtime.target then return false end
    if residual~=runtime.residual and residual~=runtime.newResidual then return false end
    if raw~=runtime.target then
        -- Even a failed/throwing Set may already have written the target.
        WriteGold(player,runtime.target)
        if RawGold(player)~=runtime.target then return false end
    end
    if residual~=runtime.newResidual and archive.SetCachedPlayerAttribute(uid,"EntryGoldResidual",runtime.newResidual)~=true then
        return false
    end
    local after,loss=GoldState(player)
    return after==runtime.target and loss==runtime.newResidual
end

--- 取品质权重数组
--- @param useMythStone boolean
--- @return table weights 索引 1~6
local function GetQualityWeights(useMythStone)
    local weights = {}
    for index, quality in ipairs(PetEntryConfig.QUALITIES) do
        weights[index] = useMythStone and quality.WeightMyth or quality.WeightNormal
    end
    return weights
end

--- 按权重摇品质，低于 floorQuality 的档位权重置零
--- @param weights table
--- @param floorQuality number|nil 最低品质索引
--- @return number 品质索引
local function RollQuality(weights, floorQuality)
    local floorIndex = math.floor(Num(floorQuality))
    if floorIndex < 1 then
        floorIndex = 1
    end
    if floorIndex > PetEntryConfig.QUALITY_COUNT then
        floorIndex = PetEntryConfig.QUALITY_COUNT
    end
    local total = 0
    for index = floorIndex, PetEntryConfig.QUALITY_COUNT do
        total = total + Num(weights[index])
    end
    if total <= 0 then
        return floorIndex
    end
    local roll = Num(RandomSource()) * total
    local accumulate = 0
    for index = floorIndex, PetEntryConfig.QUALITY_COUNT do
        accumulate = accumulate + Num(weights[index])
        if roll < accumulate then
            return index
        end
    end
    return PetEntryConfig.QUALITY_COUNT
end

--- 摇一个词条类型（8 类等概率）
--- @return string entryId
local function RollEntryId()
    local order = PetEntryConfig.ENTRY_ORDER
    local count = #order
    local index = math.floor(Num(RandomSource()) * count) + 1
    if index < 1 then
        index = 1
    elseif index > count then
        index = count
    end
    return order[index]
end

--- 组装一条词条记录
local function BuildEntry(entryId, qualityIndex)
    local entryConfig = PetEntryConfig.GetEntry(entryId)
    local qualityConfig = PetEntryConfig.GetQualityByIndex(qualityIndex)
    if entryConfig == nil or qualityConfig == nil then
        return nil
    end
    local value = PetEntryConfig.RollTierValue(entryConfig, qualityIndex, RandomSource)
    if value == nil then
        return nil
    end
    return {
        Id = entryConfig.Id,
        Name = entryConfig.Name,
        Category = entryConfig.Category,
        Unit = entryConfig.Unit,
        Quality = qualityIndex,
        QualityId = qualityConfig.Id,
        Value = value,
    }
end

--- 统一判定「本次洗练后保底计数怎么走」
--- @param pity table
--- @param useMythStone boolean
--- @param maxQuality number 本次摇出的最高品质（1~6，0 表示没摇）
local function UpdatePity(pity, useMythStone, maxQuality)
    if useMythStone then
        if maxQuality >= PetEntryConfig.QUALITY_SP then
            pity.MythNoRed = 0
        else
            pity.MythNoRed = pity.MythNoRed + 1
        end
        return
    end
    if maxQuality >= PetEntryConfig.MIN_QUALITY_SSR then
        pity.NormalNoPurple = 0
    else
        pity.NormalNoPurple = pity.NormalNoPurple + 1
    end
    if maxQuality >= PetEntryConfig.MIN_QUALITY_UR then
        pity.NormalNoOrange = 0
    else
        pity.NormalNoOrange = pity.NormalNoOrange + 1
    end
    if maxQuality >= PetEntryConfig.QUALITY_SP then
        pity.NormalNoRed = 0
    else
        pity.NormalNoRed = pity.NormalNoRed + 1
    end
end

-- ==================== 对外接口 ====================

--- 注入随机源（自测/回放用；返回 [0,1) 的数）
--- @param randomFn function|nil 传 nil 恢复 math.random
function PetEntrySystem.SetRandomSource(randomFn)
    if type(randomFn) == "function" then
        RandomSource = randomFn
    else
        RandomSource = math.random
    end
end

--- 取宠物主人 Pawn（UI 侧读金币/道具用）
--- @param pet userdata 宠物 Actor
--- @return userdata|nil
function PetEntrySystem.GetPlayerActor(pet)
    return ResolvePlayerActor(pet)
end

--- 读宠物主人持有金币（客户端只读）
--- @param pet userdata 宠物 Actor
--- @return number
function PetEntrySystem.GetGold(pet)
    local player = ResolvePlayerActor(pet)
    if player == nil then
        return 0
    end
    local gold = ReadGold(player)
    return gold
end

--- 读宠物主人某道具数量（客户端只读）
--- @param pet userdata 宠物 Actor
--- @param itemId number 道具 ID
--- @return number
function PetEntrySystem.GetItemCount(pet, itemId)
    local player = ResolvePlayerActor(pet)
    if player == nil then
        return 0
    end
    return ReadItemCount(player, itemId)
end

--- 取当前已解锁槽位数（按转生数）
--- @param pet userdata 宠物 Actor
--- @return number 1~4
function PetEntrySystem.GetUnlockedSlotCount(pet)
    if pet == nil then
        return 0
    end
    local reborn = PetEntrySystem.GetRebornCount(pet)
    local unlocked = 0
    for slot = 1, PetEntryConfig.SLOT_COUNT do
        if reborn >= PetEntryConfig.GetSlotUnlockReborn(slot) then
            unlocked = unlocked + 1
        end
    end
    if unlocked < 1 then
        unlocked = 1 -- 槽 1 默认开启
    end
    return unlocked
end

--- 取某槽位的词条
--- @param pet userdata 宠物 Actor
--- @param slot number 1~4
--- @return table|nil
function PetEntrySystem.GetEntryAt(pet, slot)
    local slotIndex = math.floor(Num(slot))
    if slotIndex < 1 or slotIndex > PetEntryConfig.SLOT_COUNT then
        return nil
    end
    local entry = GetEntriesTable(pet)[slotIndex]
    if not ValidEntry(entry,slotIndex) then
        return nil
    end
    return entry
end

--- 取 4 个槽位的完整视图数据
--- @param pet userdata 宠物 Actor
--- @return table slots 索引 1~4，每项 { Slot, Unlocked, Entry }
function PetEntrySystem.GetSlots(pet)
    local unlocked = PetEntrySystem.GetUnlockedSlotCount(pet)
    local entries = GetEntriesTable(pet)
    local slots = {}
    for slot = 1, PetEntryConfig.SLOT_COUNT do
        local entry = entries[slot]
        slots[slot] = {
            Slot = slot,
            Unlocked = slot <= unlocked,
            Entry = ValidEntry(entry,slot) and entry or nil,
        }
    end
    return slots
end

--- 取保底进度（UI 直接可显示）
--- @param pet userdata 宠物 Actor
--- @return table { NormalNoPurple, NormalNoOrange, NormalNoRed, MythNoRed, Thresholds = {...} }
function PetEntrySystem.GetPity(pet)
    local pity = ReadPity(pet)
    pity.Thresholds = {
        PurpleAt = PetEntryConfig.PITY.Normal.PurpleAt,
        OrangeAt = PetEntryConfig.PITY.Normal.OrangeAt,
        RedAt = PetEntryConfig.PITY.Normal.RedAt,
        MythRedAt = PetEntryConfig.PITY.Myth.RedAt,
    }
    return pity
end

--- 取词条总战力（品质战力求和，UI 展示用）
--- @param pet userdata 宠物 Actor
--- @return number
function PetEntrySystem.GetPower(pet)
    local total = 0
    local entries = GetEntriesTable(pet)
    for slot = 1, PetEntrySystem.GetUnlockedSlotCount(pet) do
        local entry = entries[slot]
        if ValidEntry(entry,slot) then
            local quality = PetEntryConfig.GetQualityByIndex(entry.Quality)
            if quality ~= nil then
                total = total + Num(quality.Power)
            end
        end
    end
    return total
end

--- 计算单次洗练费用
--- @param pet userdata 宠物 Actor
--- @param lockCount number 0~3
--- @return number|nil cost, table|nil detail
function PetEntrySystem.GetPolishCost(pet, lockCount)
    if pet == nil then
        return nil, nil
    end
    local count = tonumber(lockCount) or 0
    local lockRule = PetEntryConfig.GetLockRule(count)
    if lockRule == nil then
        return nil, nil
    end
    local reborn = PetEntrySystem.GetRebornCount(pet)
    local baseCost = PetEntryConfig.GetBasePolishCost(reborn)
    local reduce = require("Script.Common.Utils.TitleSystem").ServerPetBonus(pet, "PolishCostReduce")
    local okPool, poolReduceAccount = pcall(BonusPool.AccountGet, BonusPool.CAT.PolishCostReduce)
    if okPool then
        reduce = reduce + Num(poolReduceAccount)
    end
    local okPet, poolReducePet = pcall(BonusPool.PetGet, pet, BonusPool.CAT.PolishCostReduce)
    if okPet then
        reduce = reduce + Num(poolReducePet)
    end
    reduce = Clamp(reduce, 0, 0.9)
    local total = math.floor(baseCost * lockRule.GoldMultiplier * (1 - reduce) + 0.5)
    return total, {
        BaseCost = baseCost,
        GoldMultiplier = lockRule.GoldMultiplier,
        Reduce = reduce,
        SoulLockCost = lockRule.SoulLockCost,
        LockCount = count,
        RebornCount = reborn,
    }
end

--- 取可锁定的槽位（已解锁且有词条），按品质从高到低排序
--- @param pet userdata 宠物 Actor
--- @return table slots { { Slot, Quality, QualityId }, ... }
function PetEntrySystem.GetLockableSlots(pet)
    if pet == nil then
        return {}
    end
    local unlocked = PetEntrySystem.GetUnlockedSlotCount(pet)
    local entries = GetEntriesTable(pet)
    local candidates = {}
    for slot = 1, unlocked do
        local entry = entries[slot]
        if ValidEntry(entry,slot) then
            local quality = PetEntryConfig.GetQualityByIndex(entry.Quality)
            candidates[#candidates + 1] = {
                Slot = slot,
                Quality = math.floor(Num(entry.Quality)),
                QualityId = quality and quality.Id or "",
            }
        end
    end
    table.sort(candidates, function(left, right)
        if left.Quality ~= right.Quality then
            return left.Quality > right.Quality
        end
        return left.Slot < right.Slot
    end)
    return candidates
end

--- 洗练前置校验（不改任何状态，客户端也可直接调）
--- @param pet userdata 宠物 Actor
--- @param lockCount number 0~3
--- @param useMythStone boolean
--- @return boolean ok, string|nil err, table|nil detail
function PetEntrySystem.CanPolish(pet, lockCount, useMythStone)
    if pet == nil then
        return false, "宠物无效", nil
    end
    if not ValidRecords(pet) then return false, "词条存档格式异常，请先核对", nil end
    -- 只读旧档不能接收词条和保底；先拒绝，不能扣完材料才发现无法写入。
    if PetPersist.CanMutate ~= nil then
        local checked, writable = pcall(PetPersist.CanMutate, pet)
        if not checked or writable ~= true then
            return false, "宠物存档只读，无法洗练", nil
        end
    end
    local count = tonumber(lockCount) or 0
    local unlocked = PetEntrySystem.GetUnlockedSlotCount(pet)
    if count ~= math.floor(count) or count < 0 or count > PetEntryConfig.MAX_LOCK_COUNT then
        return false, "锁定数量必须是 0~3", nil
    end
    if unlocked - count < 1 then
        return false, "锁定的词条数不能占满全部槽位", nil
    end

    local entries = GetEntriesTable(pet)
    local lockable = 0
    for slot = 1, unlocked do
        if type(entries[slot]) == "table" then
            lockable = lockable + 1
        end
    end
    if lockable < count then
        return false, "没有足够的已洗出词条可锁定", nil
    end

    local cost, costDetail = PetEntrySystem.GetPolishCost(pet, count)
    if cost == nil then
        return false, "费用计算失败", nil
    end

    local player = ResolvePlayerActor(pet)
    if player == nil then
        return false, "找不到宠物主人", nil
    end

    local gold, ready = ReadGold(player)
    if not ready then return false, "金币数据未就绪", nil end
    if gold < cost then
        return false, "金币不足", {
            Cost = cost,
            Gold = gold,
            CostDetail = costDetail,
        }
    end

    local soulLockNeed = costDetail.SoulLockCost
    local soulLockHave = soulLockNeed == 0 and 0 or Inventory(player, PetEntryConfig.ITEMS.SoulLock)
    if not soulLockHave then return false, "背包数据未就绪", nil end
    if soulLockHave < soulLockNeed then
        return false, "定魂锁不足", {
            Cost = cost,
            Gold = gold,
            Need = soulLockNeed,
            Have = soulLockHave,
            CostDetail = costDetail,
        }
    end

    if useMythStone == true then
        local mythHave = Inventory(player, PetEntryConfig.ITEMS.MythStone)
        if not mythHave then return false, "背包数据未就绪", nil end
        if mythHave < 1 then
            return false, "神话洗练石不足", {
                Cost = cost,
                Gold = gold,
                Need = 1,
                Have = mythHave,
                CostDetail = costDetail,
            }
        end
    end

    return true, nil, {
        Cost = cost,
        Gold = gold,
        CostDetail = costDetail,
        UnlockedSlotCount = unlocked,
        RebornCount = costDetail.RebornCount,
    }
end

-- 只读本人当前可洗的宠物。常规洗练无锁、无神话石；全红的已开放槽不再提示。
function PetEntrySystem.GetEntryHint(pc)
    if not IsServer() or not pc or not pc:HasAuthority() or pc._PlayerArchiveTrusted~=true
        or pc._ArchiveExitStarted then return false,0 end
    local pawn=UGCGameSystem.GetPlayerPawnByPlayerController(pc)
    if not pawn then return false,0 end
    local targets=require("Script.Common.Utils.PetSkillTargetHelper")
    local reborn=require("Script.Common.Utils.RebornSystem")
    local minimum,ready
    for _,pet in ipairs(targets.GetPetActorList(pc) or {}) do
        if UGCObjectUtility.IsObjectValid(pet) and ResolvePlayerActor(pet)==pawn then
            local slots=GetEntriesTable(pet)
            for i=1,PetEntrySystem.GetUnlockedSlotCount(pet) do
                if not slots[i] or (ValidEntry(slots[i],i) and tonumber(slots[i].Quality)<PetEntryConfig.QUALITY_SP) then
                    if reborn.CanModifyPet(pc,pet) then
                        local ok,_,info=PetEntrySystem.CanPolish(pet,0,false)
                        if info and info.Cost and (ok or (info.Gold and info.Gold<info.Cost)) then
                            minimum=math.min(minimum or info.Cost,info.Cost)
                            ready=ready or ok
                        end
                    end
                    break
                end
            end
        end
    end
    return ready==true,minimum or 0
end

--- 洗练（仅服务端）
--- @param pet userdata 宠物 Actor
--- @param lockCount number 锁定条数 0~3
--- @param useMythStone boolean 是否用神话洗练石
--- @param explicitLockSlots table|nil 指定要锁的槽位数组（如 {1,3}）；不传则按品质从高到低自动选
--- @return boolean ok, string|nil err, table|nil result
function PetEntrySystem.Polish(pet, lockCount, useMythStone, explicitLockSlots, expectedCost, isAuto, pc, operationID, token, authorizedRedMask)
    if not IsServer() then
        return false, "仅服务端可洗练", nil
    end
    if not pc or not pet or type(operationID)~="string" or operationID=="" or token==nil
        or not require("Script.Common.Utils.RebornSystem").CanModifyPet(pc,pet) then
        return false,"宠物存档未就绪，请稍后重试"
    end

    local count = tonumber(lockCount) or 0
    if count ~= math.floor(count) or count < 0 or count > PetEntryConfig.MAX_LOCK_COUNT then
        return false, "锁定数量必须是 0~3", nil
    end
    local myth = useMythStone == true
    local unlocked = PetEntrySystem.GetUnlockedSlotCount(pet)
    if unlocked - count < 1 then
        return false, "锁定的词条数不能占满全部槽位", nil
    end

    local entries = GetEntriesTable(pet)
    local lockCandidates = {}
    for slot = 1, unlocked do
        local entry = entries[slot]
        if type(entry) == "table" then
            lockCandidates[#lockCandidates + 1] = {
                Slot = slot,
                Quality = math.floor(Num(entry.Quality)),
            }
        end
    end
    if #lockCandidates < count then
        return false, "没有足够的已洗出词条可锁定", nil
    end
    table.sort(lockCandidates, function(left, right)
        if left.Quality ~= right.Quality then
            return left.Quality > right.Quality
        end
        return left.Slot < right.Slot
    end)
    local lockedSet = {}
    local lockedSlotList = {}
    if explicitLockSlots == nil then
        for index = 1, count do
            local slot = lockCandidates[index].Slot
            lockedSet[slot] = true
            lockedSlotList[#lockedSlotList + 1] = slot
        end
    else
        if type(explicitLockSlots) ~= "table" or #explicitLockSlots ~= count then
            return false, "指定的锁定槽位数量与锁定条数不一致", nil
        end
        for _, rawSlot in ipairs(explicitLockSlots) do
            local slot = Num(rawSlot)
            if slot ~= math.floor(slot) or slot < 1 or slot > unlocked then
                return false, "锁定的槽位超出已解锁范围", nil
            end
            if type(entries[slot]) ~= "table" then
                return false, "锁定的槽位还没有词条", nil
            end
            if lockedSet[slot] then
                return false, "锁定槽位重复", nil
            end
            lockedSet[slot] = true
            lockedSlotList[#lockedSlotList + 1] = slot
        end
    end

    local currentRed=0
    for i=1,unlocked do
        local e=entries[i]
        if not lockedSet[i] and e and tonumber(e.Quality)==PetEntryConfig.QUALITY_SP then currentRed=currentRed+2^(i-1) end
    end
    if currentRed~=(authorizedRedMask or 0) then
        return false,"红色词条或锁位已变化，请重新确认"
    end

    local okPre, errPre, detail = PetEntrySystem.CanPolish(pet, count, myth)
    if not okPre then
        return false, errPre, detail
    end

    local player = ResolvePlayerActor(pet)
    local cost = detail.Cost
    if expectedCost ~= nil and cost ~= expectedCost then return false, "费用已变化，请重新确认", detail end
    local goldBefore,goldKnown = ReadGold(player)
    if not goldKnown then return false,"金币数据未就绪",detail end
    if goldBefore < cost then return false,"金币不足",detail end
    local soulLockNeed = detail.CostDetail.SoulLockCost
    local mythNeed = myth and 1 or 0

    -- 预生成结果，避免配置或随机源异常后仍扣费。保底判定（在摇之前按「本次将是第几次」决定是否强制）
    local pity = ReadPity(pet)
    local forceRed = false
    local forceFloor = 0
    if myth then
        if pity.MythNoRed + 1 >= PetEntryConfig.PITY.Myth.RedAt then
            forceRed = true
        end
    else
        if pity.NormalNoRed + 1 >= PetEntryConfig.PITY.Normal.RedAt then
            forceRed = true
        elseif pity.NormalNoOrange + 1 >= PetEntryConfig.PITY.Normal.OrangeAt then
            forceFloor = PetEntryConfig.MIN_QUALITY_UR
        elseif pity.NormalNoPurple + 1 >= PetEntryConfig.PITY.Normal.PurpleAt then
            forceFloor = PetEntryConfig.MIN_QUALITY_SSR
        end
    end

    -- 逐槽重摇（锁定槽保留）
    local weights = GetQualityWeights(myth)
    local rolls = {}
    local maxQuality = 0
    local forcePending = forceRed or forceFloor > 0
    for slot = 1, unlocked do
        if not lockedSet[slot] then
            local qualityIndex
            local forcedThisRoll = false
            if forcePending then
                if forceRed then
                    qualityIndex = PetEntryConfig.QUALITY_SP
                else
                    qualityIndex = RollQuality(weights, forceFloor)
                end
                forcePending = false
                forcedThisRoll = true
            else
                qualityIndex = RollQuality(weights, nil)
            end
            local entryInfo = BuildEntry(RollEntryId(), qualityIndex)
            if entryInfo ~= nil then
                entries[slot] = entryInfo
                rolls[#rolls + 1] = {
                    Slot = slot,
                    Entry = entryInfo,
                    Forced = forcedThisRoll,
                }
                if qualityIndex > maxQuality then
                    maxQuality = qualityIndex
                end
            end
        end
    end

    if #rolls ~= unlocked - count then return false, "词条配置异常", detail end

    -- The roll and pity change remain private until a single strict payload
    -- confirms pet, logical cash, physical target counts, and red title flags.
    UpdatePity(pity,myth,maxQuality)
    local stableEntries,stablePity=WritebackTables(pet,entries,pity)
    local tx=require("Script.Common.Utils.PetActionTransaction")
    local materials={}
    if soulLockNeed>0 then materials[PetEntryConfig.ITEMS.SoulLock]=soulLockNeed end
    if mythNeed>0 then materials[PetEntryConfig.ITEMS.MythStone]=mythNeed end
    local runtime,plan={},{}
    local result={
        Cost=cost,CostDetail=detail.CostDetail,GoldBefore=goldBefore,Rolls=rolls,LockedSlots=lockedSlotList,
        UnlockedSlotCount=unlocked,UsedMythStone=myth,MaxQuality=maxQuality,
    }
    local function build(payload)
        if not require("Script.Common.Utils.RebornSystem").CanModifyPet(pc,pet) then return false,"宠物存档未就绪" end
        local row=ResolvePetRow(payload,pc,pet)
        local attrs=payload.PlayerAttributes
        local extra=row and row.PetExtra
        if not row or type(attrs)~="table" or (extra~=nil and type(extra)~="table") then return false,"宠物存档不匹配" end
        local raw,residual=GoldState(player)
        local target,newResidual
        if raw then target,newResidual=PlanGold(raw,residual,cost) end
        if target==nil or tonumber(attrs.Gold)~=raw or (tonumber(attrs.EntryGoldResidual) or 0)~=residual then
            return false,"金币账目已变化，请重新确认"
        end
        attrs.Gold,attrs.EntryGoldResidual=target,newResidual
        row.PetExtra=extra or {}
        row.PetExtra.Entries,row.PetExtra.PolishPity=stableEntries,stablePity
        if maxQuality>=PetEntryConfig.QUALITY_SP then
            if require("Script.Common.Utils.TitleSystem").StagePetAchievements(payload,detail.RebornCount,nil,entries)~=true then
                return false,"称号存档无法核对"
            end
        end
        plan.index = (function()
            for i,v in ipairs(payload.PetData) do if v==row then return i end end
        end)()
        return plan.index~=nil
    end
    local function apply(_,confirmed)
        if not require("Script.Common.Utils.RebornSystem").CanModifyPet(pc,pet) then return false end
        local row=confirmed and ResolvePetRow(confirmed,pc,pet)
        if not row or row~=confirmed.PetData[plan.index] or type(row.PetExtra)~="table"
            or type(row.PetExtra.Entries)~="table" or type(row.PetExtra.PolishPity)~="table" then return false end
        if not ApplyGold(pc,player,cost,runtime) then return false end
        local e,p=row.PetExtra.Entries,row.PetExtra.PolishPity
        if PetPersist.Set(pet,PERSIST_ENTRIES,e)~=true or PetPersist.Get(pet,PERSIST_ENTRIES)~=e
            or PetPersist.Set(pet,PERSIST_PITY,p)~=true or PetPersist.Get(pet,PERSIST_PITY)~=p then return false end
        return PetEntrySystem.RegisterPool(pet)==true
    end
    local function onApplied()
        if maxQuality>=PetEntryConfig.QUALITY_SP then
            pcall(function() require("Script.Common.Utils.TitleSystem").RegisterPool(pc) end)
        end
        pcall(function() require("Script.Common.Utils.TaskCenterServer").RecordPetProgress(pc,"polish",maxQuality) end)
        pcall(function() pc:RefreshTotalCharmValue() end)
        pcall(function() pc:RefreshAllPetWorkRates() end)
        if not isAuto and maxQuality>=5 and Inventory(player,PetEntryConfig.ITEMS.SoulLock)==0 then
            pcall(function() require("Script.Common.PetShopRecommendation").Push(pc,
                {Kind="Polish",Quality=maxQuality,ShortOfLocks=true,Committed=true}) end)
        end
    end
    local function advance()
        local ok,reason=tx.Run(pc,"Affix",operationID,materials,build,apply,token,onApplied)
        if not ok then return false,reason end
        result.GoldAfter=ReadGold(player)
        result.Pity=PetEntrySystem.GetPity(pet)
        result.Slots=PetEntrySystem.GetSlots(pet)
        return true,nil,result
    end
    -- The RPC records this advance callback before any possible platform write.
    -- A thrown or uncertain call is then reconcilable by the same operation ID.
    return false,"Prepared",{Advance=advance}
end

--- 把 4 条词条效果写入单宠池（幂等：先清自己的来源键再写）
--- 注意：AF_05 策划标注「账号求和」，本轮按公共契约只写单宠池，账号侧聚合待消费方确认后接入，
---       不额外写 AccountSet，避免同一份数值被双计。
--- @param pet userdata 宠物 Actor
--- @return boolean
function PetEntrySystem.RegisterPool(pet)
    if pet == nil then
        return false
    end
    local entries = GetEntriesTable(pet)
    local unlocked = PetEntrySystem.GetUnlockedSlotCount(pet)
    for slot = 1, PetEntryConfig.SLOT_COUNT do
        local sourceKey = SOURCE_PREFIX .. slot
        BonusPool.PetClear(pet, sourceKey)
        local entry = slot <= unlocked and entries[slot]
        if ValidEntry(entry,slot) then
            local entryConfig = PetEntryConfig.GetEntry(entry.Id)
            local value = tonumber(entry.Value)
            if entryConfig ~= nil and value ~= nil then
                if BonusPool.PetSet(pet, sourceKey, entryConfig.Category, value) == false then return false end
            end
        end
    end
    return true
end

--- 升级钩子（ExpLevelUp 调用）；词条解锁本轮只按转生，不改升级流程，仅刷新池
--- @param pet userdata 宠物 Actor
--- @param oldLevel number|nil
--- @param newLevel number|nil
function PetEntrySystem.OnLevelUp(pet, oldLevel, newLevel)
    if pet == nil then
        return false
    end
    PetEntrySystem.RegisterPool(pet)
    ugcprint(string.format("【PetEntrySystem.OnLevelUp】刷新池: pet=%s, %s -> %s, 解锁槽=%d",
        PetLabel(pet), tostring(oldLevel), tostring(newLevel), PetEntrySystem.GetUnlockedSlotCount(pet)))
    return true
end

--- 转生变化钩子（A 组转生成功后调用本函数即可）：刷新池并返回当前解锁槽位数
--- @param pet userdata 宠物 Actor
--- @return number unlockedCount
function PetEntrySystem.OnRebornChanged(pet)
    if pet == nil then
        return 0
    end
    PetEntrySystem.RegisterPool(pet)
    local unlocked = PetEntrySystem.GetUnlockedSlotCount(pet)
    ugcprint(string.format("【PetEntrySystem.OnRebornChanged】刷新池: pet=%s, 转生=%d, 解锁槽=%d",
        PetLabel(pet), PetEntrySystem.GetRebornCount(pet), unlocked))
    return unlocked
end

--- 清理单宠缓存与池（宠物销毁时调）
--- @param pet userdata 宠物 Actor
function PetEntrySystem.Clear(pet)
    if pet == nil then
        return
    end
    for slot = 1, PetEntryConfig.SLOT_COUNT do
        BonusPool.PetClear(pet, SOURCE_PREFIX .. slot)
    end
    PetPersist.Set(pet, PERSIST_ENTRIES, nil)
    PetPersist.Set(pet, PERSIST_PITY, nil)
end

-- 接入统一的打工、衰减、魅力和账号战力计算。只汇总当前控制器拥有的宠物。
local progression = require("Script.Common.Utils.PetProgressionCalc")
progression.RegisterHook("GetPetAffixBonuses", function(_, pet, info)
    local actor = info.actorRef or pet
    local factor = info.starLevel >= 4 and 1.1 or 1
    local function get(key) return BonusPool.PetGet(actor, key) * factor end
    return { goldAdd=get("Gold"), expAdd=get("Exp"), charmAdd=get("Charm"),
        workTimeReduce=get("WorkTimeReduce"), decayReduce=get("DecayReduce"), perfectMulAdd=get("PerfectMul") }
end)
progression.RegisterHook("GetAccountAffixBonuses", function(_, pets)
    local score, damage = 0, 0
    for _, info in ipairs(pets) do
        if info.actorRef then
            score = score + PetEntrySystem.GetPower(info.actorRef)
            damage = damage + BonusPool.PetGet(info.actorRef, "BoxDamage") * (info.starLevel >= 4 and 1.1 or 1)
        end
    end
    return {affixScoreSum=score, boxDmgAdd=damage}
end)

-- 每次返回一份一次性报价。仅接受锁定掩码和洗练方式，数值由服务端计算。
local quotes=setmetatable({},{__mode="k"})
local autoPlans=setmetatable({},{__mode="k"})
local OVERWRITE_VERSION=1
local quoteId=0
local function SeqOK(n)
    return type(n)=="number" and n>=1 and n<=2147483647 and n==math.floor(n)
end

-- 玩家看到的每个已解锁槽和保底也属于报价快照，同价换词条也必须重新确认。
local function MatchesView(q, pet)
    local live, unlocked = GetEntriesTable(pet), PetEntrySystem.GetUnlockedSlotCount(pet)
    for i=1,unlocked do
        local current, expected = live[i], q.entries[i]
        if current == nil then
            if expected.Id ~= "" then return false end
        elseif not ValidEntry(current,i) or current.Id ~= expected.Id or
            tonumber(current.Quality) ~= expected.Quality or tonumber(current.Value) ~= expected.Value then
            return false
        end
    end
    for k,v in pairs(ReadPity(pet)) do
        if q.pity[k] ~= v then return false end
    end
    return true
end

local function IsOwnedView(pc,pet)
    if not pc or not pet then return nil end
    local ok, own = pcall(function()
        if not UGCGameSystem.IsServer() or pc:HasAuthority()~=true then return nil end
        if not UGCObjectUtility.IsObjectValid(pet) then return false end
        local pawn=UGCGameSystem.GetPlayerPawnByPlayerController(pc)
        if not pawn or ResolvePlayerActor(pet)~=pawn then return false end
        local targets=require("Script.Common.Utils.PetSkillTargetHelper")
        for _,actor in ipairs(targets.GetPetActorList(pc)) do
            if actor==pet then return true end
        end
        return false
    end)
    if ok then return own end
end

local function SendView(pc, pet, seq, message, preserve, receipt, resolution)
    if not SeqOK(seq) or not pc or not pet or not UnrealNetwork then return false end
    local own=IsOwnedView(pc,pet)
    if own==nil then return false end
    if preserve and preserve.pet ~= pet then own=false end
    local entries, pity, count = {}, {}, 0
    if own then
        count=PetEntrySystem.GetRebornCount(pet)
        local unlocked=PetEntrySystem.GetUnlockedSlotCount(pet)
        local source=GetEntriesTable(pet)
        for n=1,PetEntryConfig.SLOT_COUNT do
            local e=source[n]
            local row={Id="",Quality=0,Value=0}
            if n<=unlocked and ValidEntry(e,n) then
                row={Id=e.Id,Quality=tonumber(e.Quality),Value=Num(e.Value)}
            end
            entries[n]=row
        end
        pity=ReadPity(pet)
        pity.EntryUIProtocol=2
        pity.OverwriteVersion=OVERWRITE_VERSION
        if resolution then
            pity.PendingQuote=resolution.pending
            pity.ResolvedQuote=resolution.resolved
        end
        local pawn=ResolvePlayerActor(pet)
        local locks=Inventory(pawn,PetEntryConfig.ITEMS.SoulLock)
        local gold, goldOK=ReadGold(pawn)
        pity.SoulLock=locks or 0
        pity.SoulLockKnown=locks~=nil
        local stones=Inventory(pawn,PetEntryConfig.ITEMS.MythStone)
        pity.MythStone=stones or 0
        pity.MythStoneKnown=stones~=nil
        pity.Gold=gold
        pity.GoldKnown=goldOK==true
        -- 回执只来自本次实际扣费成功的单次报价，不从整宠品质或错误文案推断。
        if receipt then
            pity.RolledQuote=receipt.Quote
            pity.RolledMask=receipt.Mask
            pity.RolledCost=receipt.Cost
            pity.RolledQuality=receipt.MaxQuality
            pity.RolledSlots=receipt.Slots
            pity.RolledMyth=receipt.Myth
            pity.RolledLocks=receipt.Locks
            pity.RolledStone=receipt.Stone
            pity.AutoContinue=receipt.Continue~=nil and resolution and resolution.auto==true or false
            for i=1,PetEntryConfig.SLOT_COUNT do pity["RolledTier"..i]=receipt.Tiers[i] end
        end
        local prices={}
        for i=0,3 do
            prices[i]=PetEntrySystem.GetPolishCost(pet,i)
            pity["Cost"..i]=prices[i]
        end
        -- 延迟重放只能回读当前报价，不应撤销客户端已经收到、尚未使用的新报价。
        local reuse = preserve and preserve == quotes[pc] and preserve.count == count and MatchesView(preserve, pet)
        if reuse then
            for i=0,3 do if prices[i] ~= preserve.prices[i] then reuse=false end end
        end
        if reuse then
            pity.Quote=preserve.id
        else
            quoteId=quoteId%2147483647+1
            pity.Quote=quoteId
            local id=resolution and resolution.auto and receipt and receipt.Continue
            quotes[pc]={id=quoteId,pet=pet,count=count,prices=prices,entries=entries,pity=pity,autoID=id}
        end
    end
    local called,sent=pcall(UnrealNetwork.CallUnrealRPC,pc,pc,"FWDRPC_Call","ClientPetEntryState",
        pet,own,own and (message or "") or "无法读取该宠物",count,entries,pity,seq)
    return called and sent~=false
end

-- Per-controller quote fence. A lost acknowledgement can be recovered by a
-- read/review, but a stale action can never submit a second paid operation.
local activePolish=setmetatable({},{__mode="k"})
local lastPolish=setmetatable({},{__mode="k"})

-- 一轮自动洗练只能沿着已确认交易生成的单次报价继续。
local function ServerAutoPlan(pc,pet,q,choice,price,locks)
    if type(price)~="number" or price<0 or price>=math.huge or choice.ExpectedCost~=price
        or not SeqOK(choice.AutoID) or type(choice.AutoStart)~="boolean" then
        return nil,"自动洗练方式或费用已变化"
    end
    local required=PetEntryConfig.GetLockRule(locks)
    if not required then return nil,"锁定已变化" end
    local stone=choice.Myth and 1 or 0
    local plan=autoPlans[pc]
    if choice.AutoStart then
        if choice.AutoID~=q.id or (plan and plan.id==choice.AutoID) then
            return nil,"自动洗练已过期，请重新确认"
        end
        -- 仅锁定本轮条件。每笔由 CanPolish 按最新金币和库存校验，不预扣整轮费用。
        plan={id=q.id,pet=pet,reborn=q.count,mask=choice.Mask,myth=choice.Myth,price=price}
        autoPlans[pc]=plan
    elseif not plan or plan.id~=choice.AutoID or q.autoID~=plan.id then
        return nil,"自动洗练回执已过期，请重新确认"
    end
    if plan.pet~=pet or plan.reborn~=q.count or plan.mask~=choice.Mask or plan.myth~=choice.Myth
        or plan.price~=price then
        return nil,"自动洗练条件已变化"
    end
    local pawn=ResolvePlayerActor(pet)
    local _,goldReady=ReadGold(pawn)
    if not goldReady then return nil,"金币未同步" end
    if Inventory(pawn,PetEntryConfig.ITEMS.SoulLock)==nil then return nil,"定魂锁未同步" end
    if stone>0 and Inventory(pawn,PetEntryConfig.ITEMS.MythStone)==nil then return nil,"神话洗练石未同步" end
    return plan
end

local function StopPlan(pc,job)
    if job.plan and job.plan==autoPlans[pc] then autoPlans[pc]=nil end
    job.plan=nil
end

local function DrivePolish(pc,job,viewPet,seq,allowAuto)
    if activePolish[pc]~=job then return false end
    -- 人工复核、重复已提交请求或上一笔状态未知只核对这笔，停止整个自动计划。
    if not allowAuto or job.running then StopPlan(pc,job) end
    if job.running then
        return SendView(pc,viewPet,seq,"存档正在确认，请稍后核对",nil,nil,{pending=job.quote})
    end
    job.running=true
    local called,ok,reason,result=pcall(job.advance)
    job.running=false
    if not called or reason=="Pending" then
        StopPlan(pc,job)
        return SendView(pc,viewPet,seq,"存档正在确认，请刷新核对（不会再次扣费）",nil,nil,{pending=job.quote})
    end
    local receipt
    if ok then
        local changed,tiers=0,{}
        for _,roll in ipairs(result.Rolls) do
            changed=changed+2^(roll.Slot-1)
            tiers[roll.Slot]=roll.Entry.Quality
        end
        local locks=result.CostDetail.SoulLockCost
        local stone=result.UsedMythStone and 1 or 0
        local keep
        local plan=job.plan
        if plan and autoPlans[pc]==plan then
            if result.MaxQuality<PetEntryConfig.QUALITY_SP and viewPet==job.pet then keep=plan.id
            else StopPlan(pc,job) end
        end
        receipt={Quote=job.quote,Mask=job.mask,Cost=result.Cost,MaxQuality=result.MaxQuality,Slots=changed,Tiers=tiers,
            Myth=result.UsedMythStone,Locks=locks,Stone=stone,Continue=keep}
    else StopPlan(pc,job) end
    activePolish[pc]=nil
    local message=ok and "洗练成功" or reason
    if message=="BuildRejected:PriorDebitUnresolved" then
        message="上次扣除的道具正在同步，稍后可直接重试，本次未扣费"
    end
    lastPolish[pc]={quote=job.quote,pet=job.pet,receipt=receipt,message=message}
    return SendView(pc,viewPet,seq,message,nil,viewPet==job.pet and receipt or nil,{resolved=job.quote,auto=allowAuto})
end

function PetEntrySystem.ServerRPC_QueryPetEntry(pc,pet,seq,reviewQuote)
    if not SeqOK(seq) or not pc or not pet then return false end
    if not SeqOK(reviewQuote) or IsOwnedView(pc,pet)~=true then return SendView(pc,pet,seq) end
    local job=activePolish[pc]
    if job and job.quote==reviewQuote then return DrivePolish(pc,job,pet,seq) end
    local last=lastPolish[pc]
    if last and last.quote==reviewQuote then
        return SendView(pc,pet,seq,last.receipt and "上次洗练已确认" or last.message,
            nil,pet==last.pet and last.receipt or nil,{resolved=reviewQuote})
    end
    -- The server never admitted this quote. Explicitly revoke it before
    -- releasing the client, so an older paid RPC arriving later cannot debit.
    local q=quotes[pc]
    if q and q.id==reviewQuote then quotes[pc]=nil;q=nil end
    if q and q.pet~=pet then q=nil end
    return SendView(pc,pet,seq,"上次报价已作废，请重新确认",q,nil,{resolved=reviewQuote})
end

local function RedOverwriteMask(q,pet,mask)
    local red=0
    for i=1,PetEntrySystem.GetUnlockedSlotCount(pet) do
        local bit=2^(i-1)
        local row=q.entries[i]
        if math.floor(mask/bit)%2==0 and row and row.Quality==PetEntryConfig.QUALITY_SP then red=red+bit end
    end
    return red
end

function PetEntrySystem.ServerRPC_PolishPetEntry(pc,pet,seq,choice)
    if not SeqOK(seq) or not pc or not pet or type(choice)~="table" or not SeqOK(choice.Quote)
        or IsOwnedView(pc,pet)~=true then return false end
    local job=activePolish[pc]
    if job and job.quote==choice.Quote then return DrivePolish(pc,job,pet,seq) end
    local last=lastPolish[pc]
    if last and last.quote==choice.Quote then
        local q=quotes[pc]
        if q and q.pet~=pet then q=nil end
        return SendView(pc,pet,seq,last.message,q,pet==last.pet and last.receipt or nil,{resolved=last.quote})
    end
    local q=quotes[pc]
    local function reject(message,preserve)
        return SendView(pc,pet,seq,message,preserve,nil,{resolved=choice.Quote})
    end
    if job then return reject("上次洗练仍在确认，请稍后核对",q and q.pet==pet and q or nil) end
    if not q or q.pet~=pet or q.id~=choice.Quote then
        return reject("报价已更新，请重新确认",q and q.pet==pet and q or nil)
    end
    quotes[pc]=nil
    if not require("Script.Common.Utils.RebornSystem").CanModifyPet(pc,pet) then
        return reject("宠物存档未就绪，请稍后重试")
    end
    if not ValidRecords(pet) then return reject("词条存档格式异常，请先核对") end
    local mask=choice.Mask
    if type(mask)~="number" or mask<0 or mask>15 or mask~=math.floor(mask)
        or type(choice.Myth)~="boolean" then return reject("请选择锁定槽位") end
    local slots={}
    for i=1,4 do
        if math.floor(mask/2^(i-1))%2==1 then slots[#slots+1]=i end
    end
    if #slots>3 or q.count~=PetEntrySystem.GetRebornCount(pet) or not MatchesView(q,pet)
        or q.prices[#slots]~=PetEntrySystem.GetPolishCost(pet,#slots) then
        return reject("费用或槽位已变化，请重新确认")
    end
    local auto=choice.Auto==true
    local price=q.prices[#slots]
    local red=RedOverwriteMask(q,pet,mask)
    -- 确认凭据只对当前已消费的一次性报价、锁掩码和本次实际可被覆盖的红槽有效。
    -- 连续洗练只允许首笔使用凭据；旧客户端/无确认时保护原数据，不进入 RNG 或提交。
    if red>0 then
        if (auto and choice.AutoStart~=true) or choice.OverwriteVersion~=OVERWRITE_VERSION or
            choice.OverwriteQuote~=q.id or choice.OverwriteMask~=red or choice.ExpectedCost~=price then
            autoPlans[pc]=nil
            return reject("未确认覆盖已有红色词条，本次未洗练")
        end
    elseif choice.OverwriteVersion~=nil or choice.OverwriteQuote~=nil or choice.OverwriteMask~=nil then
        autoPlans[pc]=nil
        return reject("红色词条或锁位已变化，请重新确认")
    end
    local plan
    if auto then
        local reason
        plan,reason=ServerAutoPlan(pc,pet,q,choice,price,#slots)
        if not plan then
            autoPlans[pc]=nil
            return reject(reason)
        end
    else autoPlans[pc]=nil end
    local token=require("Script.gamemode.ExpLevelUp").GetSessionToken(pc)
    if not token then return reject("宠物存档未就绪") end
    local id="Affix:"..tostring(token)..":"..tostring(q.id)
    local called,_,reason,prepared=pcall(PetEntrySystem.Polish,pet,#slots,choice.Myth,slots,price,auto,pc,id,token,red)
    if not called then
        ugcprint("[PetEntry] 洗练准备异常")
        return reject("洗练准备失败，没有扣费")
    end
    if reason~="Prepared" or not prepared or not prepared.Advance then return reject(reason or "洗练准备失败") end
    job={pet=pet,quote=q.id,mask=mask,advance=prepared.Advance,plan=plan}
    activePolish[pc]=job
    return DrivePolish(pc,job,pet,seq,true)
end

local entryObservers=setmetatable({},{__mode="k"})
local entryCommits=setmetatable({},{__mode="k"})

function PetEntrySystem.HasPendingEntryCommit(pc)
    return pc~=nil and entryCommits[pc]~=nil
end
local entrySeq=0
function PetEntrySystem.DetachEntryView(widget)
    entryObservers[widget]=nil
end

function PetEntrySystem.QueryEntryView(widget,pc,pet,choice)
    if not widget or not pc or not pet or not UnrealNetwork or not UnrealNetwork.CallUnrealRPC then
        return false, "not_sent"
    end
    local commit=entryCommits[pc]
    if choice and commit then return false, "pending" end
    if choice and (type(choice)~="table" or not SeqOK(choice.Quote)) then return false,"not_sent" end
    entrySeq=entrySeq%2147483647+1
    local seq=entrySeq
    local observer={actor=pet,seq=seq,pc=pc,quote=choice and choice.Quote}
    entryObservers[widget]=observer
    local ok,sent
    if choice then
        -- 离页、超时、读档刷新均不消除此扣款门禁，只有本次对应的权威回包可以解除。
        entryCommits[pc]=observer
        ok,sent=pcall(UnrealNetwork.CallUnrealRPC,pc,pc,"KHDRPC_Call","ServerRPC_PolishPetEntry",pet,seq,choice)
    else
        ok,sent=pcall(UnrealNetwork.CallUnrealRPC,pc,pc,"KHDRPC_Call","ServerRPC_QueryPetEntry",pet,seq,commit and commit.quote)
    end
    if not ok or sent==false then
        if entryObservers[widget]==observer then entryObservers[widget]=nil end
        -- UnrealNetwork declares no return result. After invocation even a thrown
        -- call/false is not proof of non-delivery; reconcile by quote on next read.
        return false, choice and "pending" or "not_sent"
    end
    return true
end

function PetEntrySystem.ClientPetEntryState(pc,pet,ok,errText,reborn,entries,pity,seq)
    if not SeqOK(seq) or not pc or not pet or pc:HasAuthority()~=false then return false end
    local commit=entryCommits[pc]
    if commit and type(pity)=="table" and pity.ResolvedQuote==commit.quote then
        entryCommits[pc]=nil
        if ok and pity.RolledQuote==commit.quote and pity.RolledQuality==PetEntryConfig.QUALITY_SP then
            pcall(function() require("Script.Common.Utils.DailyTaskRedDot").AfterPetChange() end)
        end
    end
    for widget,q in pairs(entryObservers) do
        if q.pc==pc and q.seq==seq and q.actor==pet then
            entryObservers[widget]=nil
            local applied=pcall(widget.ReceiveEntryView,widget,pet,ok,errText,reborn,entries,pity)
            return applied
        end
    end
    return false
end

-- 仅用于非 Actor 的预览数据。重用正式品质、数值区间与普通保底，绝不修改背包或存档。
function PetEntrySystem.PreviewNormalRoll(pity,locked)
    local floorQuality=1
    local limits=PetEntryConfig.PITY.Normal
    if pity.NormalNoRed+1>=limits.RedAt then floorQuality=PetEntryConfig.QUALITY_SP
    elseif pity.NormalNoOrange+1>=limits.OrangeAt then floorQuality=PetEntryConfig.MIN_QUALITY_UR
    elseif pity.NormalNoPurple+1>=limits.PurpleAt then floorQuality=PetEntryConfig.MIN_QUALITY_SSR end
    local out,best={},0
    for i=1,PetEntryConfig.SLOT_COUNT do
        if not locked[i] then
            local q=RollQuality(GetQualityWeights(false),floorQuality)
            out[i]=BuildEntry(RollEntryId(),q)
            best=math.max(best,q)
            floorQuality=1
        end
    end
    if best>0 then UpdatePity(pity,false,best) end
    return out
end

return PetEntrySystem
