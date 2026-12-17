-- TitleSystem.lua - 【E 组·称号】逻辑（v5 策划 20 页）
-- 双轨：收集永久（AccountSet 进账号池）+ 佩戴专属（额外一条 AccountSet）
-- 3 个动态排行榜称号掉榜要自动撤销
--
-- 对外接口：
--   TitleSystem.RegisterPool(player)                  -- 登录/进局后重算全部称号贡献（幂等）
--   TitleSystem.Unlock(player, titleKey)              -- 永久解锁（服务端写档）
--   TitleSystem.IsUnlocked(player, titleKey)          -- 永久称号看存档；动态称号看当前持有
--   TitleSystem.GetWearing(player) / SetWearing(player, key)
--   TitleSystem.RefreshDynamic(player, rankSnapshot)  -- 排行榜名次变化时刷新 3 个动态称号
--   TitleSystem.ApplySnapshot(player, state, dynamic) -- 网络同步/调试用：灌入权威快照后重算
--
-- 存档位置：玩家存档表顶层 TitleState
--   { Unlocked = { [key] = true }, Wearing = "key 或空串" }
--   🔴 不能塞进 ChenHaoShuJu：ControllerExitGame.MergeControllerData 每次最终存档都会
--      用 { YueKa, PaiHangBan } 整表覆盖 ChenHaoShuJu，写进去的其余字段会被抹掉。
--
-- 🔴 动态称号不进存档（掉榜即失效，重启后由排行榜快照重新下发）。
-- 🔴 禁止改 WorkGold；属性一律经 BonusPool 生效。

local BonusPool = require("Script.Common.Utils.BonusPool")
local TitleConfig = require("Script.Common.Utils.TitleConfig")

local TitleSystem = { SupportsUnlockPredicate = true }

TitleSystem.ARCHIVE_FIELD = "TitleState"          -- 玩家存档表顶层字段名
TitleSystem.COLLECT_PREFIX = "Title:"             -- 收集永久来源键前缀：Title:<Key>
TitleSystem.WEAR_PREFIX = "Title:Wear:"           -- 佩戴专属来源键前缀：Title:Wear:<Key>
TitleSystem.SAVE_REASON = "TitleStateChange"      -- 写档原因（写日志用）

local States = {}        -- [uid字符串] = { Unlocked = { [key]=true }, Wearing = "key 或 空串" }
local DynamicHeld = {}   -- [uid字符串] = { [key]=true } 当前持有中的动态称号
local LastUID = nil      -- 最近一次 RegisterPool 的 UID，便于调试

-- ==================== 基础工具 ====================

--- 容错调用：出错返回默认值，不向外抛异常
--- @param callback function 被保护的调用
--- @param defaultValue any 失败时的返回值
--- @return any
local function TryCall(callback, defaultValue)
    local ok, result = pcall(callback)
    if ok then
        return result
    end
    return defaultValue
end

--- 统一日志出口（纯 Lua 自测环境没有 ugcprint）
--- @param message string 日志内容
local function Log(message)
    if ugcprint ~= nil then
        ugcprint("【TitleSystem】" .. tostring(message))
    end
end

--- 归一化 UID
--- @param value any 待归一化值
--- @return number|nil uid 有效 UID
local function NormalizeUID(value)
    local uid = tonumber(value)
    if uid ~= nil and uid > 0 then
        return uid
    end
    return nil
end

--- 由玩家控制器 / Pawn / UID 解析出 UID
--- @param player userdata|number 玩家控制器、Pawn 或 UID
--- @return number|nil uid
local function ResolveUID(player)
    local direct = NormalizeUID(TryCall(function()
        return UGCGameSystem.GetUIDByPlayerController(player)
    end, nil))
    if direct ~= nil then
        return direct
    end

    local byPawn = NormalizeUID(TryCall(function()
        return UGCGameSystem.GetUIDByPlayerPawn(player)
    end, nil))
    if byPawn ~= nil then
        return byPawn
    end

    local playerKey = TryCall(function()
        return UGCGameSystem.GetPlayerKeyByPlayerController(player)
    end, nil)
    if playerKey ~= nil then
        local byKey = NormalizeUID(TryCall(function()
            return UGCGameSystem.GetUIDByPlayerKey(playerKey)
        end, nil))
        if byKey ~= nil then
            return byKey
        end
    end

    -- 纯 Lua 自测时直接传 UID 数字
    return NormalizeUID(player)
end

--- 由玩家控制器 / Pawn 解析出控制器
--- 🔴 不能靠 HasAuthority 判断：Pawn 也有 HasAuthority，会把 Pawn 误当控制器；
---    这里用「GetUIDByPlayerController 能否拿到 UID」来识别真正的控制器。
--- @param player userdata|number 玩家控制器或 Pawn
--- @return userdata|nil controller
local function ResolveController(player)
    if player == nil then
        return nil
    end
    local uidByController = NormalizeUID(TryCall(function()
        return UGCGameSystem.GetUIDByPlayerController(player)
    end, nil))
    if uidByController ~= nil then
        return player
    end
    return TryCall(function()
        return UGCGameSystem.GetPlayerControllerByPlayerPawn(player)
    end, nil)
end

--- 控制器是否有服务端权限
--- @param controller userdata|nil 玩家控制器
--- @return boolean
local function HasAuthority(controller)
    if controller == nil then
        return false
    end
    return TryCall(function()
        return controller:HasAuthority() == true
    end, false)
end

--- 取（或创建）内存状态
--- @param uid number 玩家 UID
--- @param create boolean 不存在时是否创建
--- @return table|nil state
local function GetState(uid, create)
    local key = tostring(uid)
    local state = States[key]
    if state == nil and create then
        state = { Unlocked = {}, Wearing = "" }
        States[key] = state
    end
    return state
end

--- 归一化存档里的 TitleState
--- @param raw any 存档字段值
--- @return table state { Unlocked = {}, Wearing = "" }
local function NormalizeState(raw)
    local state = { Unlocked = {}, Wearing = "" }
    if type(raw) ~= "table" then
        return state
    end

    -- Once granted, a permanent title remains owned. A new canonical map must
    -- never hide legacy lowercase flags (a different writer may have added it).
    local function mergeUnlocked(unlocked)
        if type(unlocked) ~= "table" then return end
        for key, value in pairs(unlocked) do
            local name = tostring(key)
            if value == true and TitleConfig.Has(name) and not TitleConfig.IsDynamic(name) then
                state.Unlocked[name] = true
            end
        end
    end
    mergeUnlocked(raw.unlocked)
    mergeUnlocked(raw.Unlocked)

    -- 兼容数组形式 { "YueKa", "Dex_5" }
    if #raw > 0 then
        for _, key in ipairs(raw) do
            local name = tostring(key)
            if TitleConfig.Has(name) and TitleConfig.IsDynamic(name) == false then
                state.Unlocked[name] = true
            end
        end
    end

    local wearing = raw.Wearing or raw.wearing
    if type(wearing) == "string" and TitleConfig.Has(wearing) then
        state.Wearing = wearing
    end
    return state
end

local function CanonicalUnlocks(raw)
    if type(raw) ~= "table" or (raw.Unlocked ~= nil and type(raw.Unlocked) ~= "table")
        or (raw.unlocked ~= nil and type(raw.unlocked) ~= "table") then return nil end
    local result = {}
    -- Keep unknown/new keys in their original representations, and preserve true
    -- legacy keys in the canonical map for older readers that only use Unlocked.
    for key, value in pairs(raw.Unlocked or {}) do result[key] = value end
    for key in pairs(NormalizeState(raw).Unlocked) do result[key] = true end
    return result
end

local function StageUnlocks(data, keys)
    if type(data) ~= "table" then return false end
    if not next(keys) then return true end
    local raw = data[TitleSystem.ARCHIVE_FIELD]
    if raw == nil then raw = {} end
    local unlocked = CanonicalUnlocks(raw)
    if not unlocked then return false end
    for key in pairs(keys) do
        if not TitleConfig.Has(key) or TitleConfig.IsDynamic(key) then return false end
        unlocked[key] = true
    end
    raw.Unlocked = unlocked
    data[TitleSystem.ARCHIVE_FIELD] = raw
    return true
end

--- Modify only the supplied archive payload. Never writes an archive itself.
function TitleSystem.StagePermanentUnlock(data, key)
    if type(key) ~= "string" or key == "" then return false end
    return StageUnlocks(data, {[key] = true})
end

--- 归一化动态称号持有表
--- @param raw any 快照
--- @return table held { [key]=true }
local function NormalizeDynamic(raw)
    local held = {}
    if type(raw) ~= "table" then
        return held
    end
    for _, entry in ipairs(TitleConfig.DYNAMIC_LIST) do
        local value = raw[entry.Key]
        if value == nil and entry.RankSlot ~= nil then
            local ranks = raw.Ranks or raw.ranks
            if type(ranks) == "table" then
                value = ranks[entry.RankSlot]
            end
            if value == nil then
                value = raw[entry.RankSlot]
            end
        end
        if value == true or (type(value) == "number" and value == 1) then
            held[entry.Key] = true
        end
    end
    -- 数组形式 { "PaiHangBan" }
    for index = 1, #raw do
        local key = tostring(raw[index])
        if TitleConfig.IsDynamic(key) then
            held[key] = true
        end
    end
    return held
end

-- ==================== 存档 ====================

--- 从玩家存档读取状态（仅服务端有效）
--- @param uid number 玩家 UID
--- @return table|nil state 读不到存档时返回 nil
local function ReadTitleArchive(controller, uid, context)
    local store = require("Script.gamemode.ControllerExitGame")
    local data, code, ctx = store.ReadTrustedPlayerArchive(controller, "TitleStateRead", context)
    if code ~= "TrustedArchive" or type(data) ~= "table" or type(ctx) ~= "table"
        or ctx.Verified ~= true or ctx.Controller ~= controller or tonumber(ctx.UID) ~= uid
        or not store.IsArchiveReadContextCurrent(controller, context or ctx) then
        return nil
    end
    return data, ctx
end

local function assistCount(data)
    local tasks = data and data.TaskProgressV2
    if type(tasks)~="table" or tasks.preview or tasks.simulated or tasks.test or tasks.demo then return 0 end
    local g = tasks.guide7d
    local n = type(g)=="table" and tonumber(g.cityAssist)
    if n and n>=0 and n<=2147483647 and n==math.floor(n) then return n end
    return 0
end

-- 旧档没有该字段时从零累计，不将充值、余额或礼包开启次数当成购买。
local function spendCoins(data)
    if data.ShopSpendCoins==nil then return 0 end
    local n=tonumber(data.ShopSpendCoins)
    if n and n>=0 and n<=9007199254740991 and n==math.floor(n) then return n end
end

local function spendTitles(out,coins)
    if not coins then return end
    for _,entry in ipairs(TitleConfig.PERMANENT_LIST) do
        if entry.ShopSpendTargetCoins and coins>=entry.ShopSpendTargetCoins then out[entry.Key]=true end
    end
end


local ShopSpendPending = {} -- 已付款回调待入账，按 UID 保留到确认，支持同一服内换控制器。
local ShopSpendBatchSerial = 0
local SHOP_SPEND_MAX = 9007199254740991

local function NewShopSpendBatchId()
    local id = TryCall(function()
        return UKismetGuidLibrary.Conv_GuidToString(UKismetGuidLibrary.NewGuid())
    end, nil)
    if type(id) == "string" and id ~= "" then return id end
    ShopSpendBatchSerial = ShopSpendBatchSerial + 1
    return string.format("%d:%s:%d", os.time(), tostring(ShopSpendPending), ShopSpendBatchSerial)
end

local function SpendBatchCredited(data, batch)
    local checkpoint = data.ShopSpendCheckpoint
    if type(checkpoint) == "table" and checkpoint.BatchId == batch.Id then
        local credited = tonumber(checkpoint.Credited)
        if not credited or credited < 0 or credited > batch.Amount or credited ~= math.floor(credited) then
            return nil
        end
        return credited
    end
    return 0
end

-- 只改即将提交的 payload；普通更新、完整快照和退出合档共用同一入账检查点。
-- 构建/尝试提交不代表已落盘，只有可信回读才能丢弃进程内的待入账批次。
local function StageShopSpend(data, batch)
    if not batch then return true end
    local credited = SpendBatchCredited(data, batch)
    local total = spendCoins(data)
    if credited == nil or total == nil or batch.Amount - credited > SHOP_SPEND_MAX - total then return false end
    if credited == batch.Amount then return true end
    total = total + (batch.Amount - credited)
    local keys = {}
    spendTitles(keys, total)
    if not StageUnlocks(data, keys) then return false end
    data.ShopSpendCoins = total
    data.ShopSpendCheckpoint = { BatchId = batch.Id, Credited = batch.Amount }
    return true
end

-- 退出整档由 ControllerExitGame 校验 UID/批次和完整回读后调用。
function TitleSystem.ConfirmShopSpend(uid, data)
    if type(data) ~= "table" then return false end
    local key = tostring(uid)
    local pending = ShopSpendPending[key]
    if not pending then return true end
    if SpendBatchCredited(data, pending) ~= pending.Amount then return false end
    ShopSpendPending[key] = nil
    return true
end

local function FlushShopSpend(pc, uid)
    local token = pc._PlayerArchiveTrustedToken
    if not HasAuthority(pc) or not token or pc._PlayerArchiveLoaded ~= true or pc._PlayerArchiveTrusted ~= true
        or pc._ArchiveBootstrapUnverified or pc._ArchiveExitStarted or uid ~= ResolveUID(pc)
        or uid ~= tonumber(pc._PlayerArchiveTrustedUID) then return false, "玩家存档未就绪" end
    local key = tostring(uid)
    local pending = ShopSpendPending[key]
    if not pending then return true end
    local store = require("Script.gamemode.ControllerExitGame")
    local data, ctx = ReadTitleArchive(pc, uid)
    if not data then return false, "累计消费存档读取未确认" end
    local batch = { Id = pending.Id, Amount = pending.Amount }
    local credited = SpendBatchCredited(data, pending)
    if credited ~= nil and credited >= batch.Amount then
        if pending == ShopSpendPending[key] and pending.Amount == credited then ShopSpendPending[key] = nil end
        return true
    end
    local saved, why = store.UpdatePlayerArchive(pc, "TitleShopSpend", function(latest, owner)
        if tonumber(owner) ~= uid or token ~= pc._PlayerArchiveTrustedToken
            or not store.IsArchiveReadContextCurrent(pc, ctx) then return false end
        return StageShopSpend(latest, batch)
    end, true)
    if not saved then return false, why end
    local actual = ReadTitleArchive(pc, uid, ctx)
    local persisted = actual and SpendBatchCredited(actual, pending)
    if persisted == nil or persisted < batch.Amount then return false, "累计消费回读未确认" end
    if pending == ShopSpendPending[key] and pending.Amount == persisted then ShopSpendPending[key] = nil end
    return true
end

local function ScheduleShopSpendRetry(pc, uid)
    local timer = UGCGameSystem and UGCGameSystem.SetTimer
    if type(timer) ~= "function" or pc._TitleSpendRetry ~= nil or pc._ArchiveExitStarted then return end
    local state = { attempts = 0, token = pc._PlayerArchiveTrustedToken }
    pc._TitleSpendRetry = state
    local arm
    arm = function()
        local scheduled = pcall(timer, pc, function()
            if pc._TitleSpendRetry ~= state then return end
            if pc._ArchiveExitStarted or ResolveUID(pc) ~= uid
                or (state.token and pc._PlayerArchiveTrustedToken ~= state.token)
                or not ShopSpendPending[tostring(uid)] then
                pc._TitleSpendRetry = nil
                return
            end
            state.attempts = state.attempts + 1
            local called, persisted = pcall(FlushShopSpend, pc, uid)
            if called and persisted then pcall(TitleSystem.RegisterPool, pc) end
            if state.attempts < 4 and ShopSpendPending[tostring(uid)] then arm() else pc._TitleSpendRetry = nil end
        end, 0.75 * 2 ^ state.attempts, false)
        if not scheduled and pc._TitleSpendRetry == state then pc._TitleSpendRetry = nil end
    end
    arm()
end

local function FromArchive(playerData)
    local state = NormalizeState(playerData[TitleSystem.ARCHIVE_FIELD])
    state.Viewed = playerData.TitleViewed
    state.AssistCount = assistCount(playerData)
    state.ShopSpendCoins = spendCoins(playerData)

    -- 兼容旧逻辑：月卡解锁的打工皇帝写在 ChenHaoShuJu.YueKa，读档时补进解锁表
    local legacy = playerData.ChenHaoShuJu
    if type(legacy) == "table" and legacy.YueKa == true then
        state.Unlocked["YueKa"] = true
    end
    -- 旧档由图鉴服务保存，不能把已达积分、任意字符串或排行榜键当作永久解锁。
    local dex = playerData.PetDexUnlocked
    if type(dex) == "table" or type(legacy) == "table" then
        dex = type(dex) == "table" and dex or {}
        local mask = dex.claimedMilestones
        if type(mask) ~= "number" or mask < 0 or mask > 1073741823 or mask ~= math.floor(mask) then mask = 0 end
        for _, level in ipairs({5, 10, 15}) do
            local key = "Dex_" .. level
            if (type(legacy) == "table" and legacy[key] == true)
                or (type(dex.titles) == "table" and dex.titles[key] == true)
                or math.floor(mask / 2^(level-1)) % 2 == 1 then
                state.Unlocked[key] = true
            end
        end
    end
    return state
end

local function LoadStateFromArchive(uid, controller)
    local data = TryCall(function() return ReadTitleArchive(controller, uid) end, nil)
    if data then return FromArchive(data) end
end

-- 服务端统一核对。已提交的局内成就可能先于退出快照出现，按本次会话保留至写档确认。
local function validCount(v, limit)
    local n = tonumber(v)
    if n and n >= 0 and n <= limit and n == math.floor(n) then return n end
end

local function petAchievements(out, count, star, entries)
    for _, level in ipairs({5,10,15,20}) do
        if count >= level then out["Rebirth_" .. level] = true end
    end
    if star == 5 then out.Star_Max1 = true end
    if type(entries) ~= "table" then return end
    local config = require("Script.Common.Utils.PetEntryConfig")
    -- 与词条读档保持同一套槽键兼容；额外字段留在存档，但不构成称号证据。
    local records, red = {}, 0
    for i = 1, config.SLOT_COUNT do
        local current, legacy = entries[i], entries[tostring(i)]
        if current ~= nil and legacy ~= nil then return end
        local entry = current
        if entry == nil then entry = legacy end
        if entry ~= nil then
            if type(entry) ~= "table" or records[entry] then return end
            records[entry] = true
            if count >= config.GetSlotUnlockReborn(i) and tonumber(entry.Quality) == config.QUALITY_SP
                and (entry.QualityId == nil or entry.QualityId == "SP")
                and (entry.Slot == nil or tonumber(entry.Slot) == i) then
                local def = config.GetEntry(entry.Id)
                local range = def and def.Tiers[config.QUALITY_SP]
                local v = tonumber(entry.Value)
                if range and v and v >= range[1]-1e-7 and v <= range[2]+1e-7
                    and math.abs(v - math.floor(v*1000+0.5)/1000) <= 1e-7
                    and (entry.Name == nil or entry.Name == def.Name)
                    and (entry.Category == nil or entry.Category == def.Category)
                    and (entry.Unit == nil or entry.Unit == def.Unit) then
                    red = red + 1
                end
            end
        end
    end
    if red > 0 then out.Affix_Red1 = true end
    if red == 4 then out.Affix_Red4 = true end
end

local function progressAchievements(out, data)
    local dex = data.PetDexUnlocked
    if type(dex)=="table" and type(dex.pets)=="table" then
        -- 旧档可能只保留了历史最高星级，宠物已离场或没有对应的完整槽位。
        local master = require("Script.Common.PetMasterConfig")
        for key, rec in pairs(dex.pets) do
            if type(rec)=="table" and rec.unlocked==true and validCount(rec.maxStar,5)==5
                and master.GetByPetKey(key) then
                out.Star_Max1=true
                break
            end
        end
        local calc = require("Script.Common.Utils.PetProgressionCalc")
        local level = calc.ComputeDexBonuses(data).milestoneLevel
        for _, target in ipairs({5,10,15}) do
            if level >= target then out["Dex_" .. target] = true end
        end
    end
    local tasks = data.TaskProgressV2
    if type(tasks)~="table" or tasks.preview or tasks.simulated or tasks.test or tasks.demo then return end
    if assistCount(data)>=100 then out.Social_100=true end
    local claims = type(tasks.claimed)=="table" and tasks.claimed.guide
    if type(claims)=="table" and (claims.G_07==true or claims.G_07==1) then
        out.Guide_7D=true
    elseif (validCount(tasks.loginDays,2147483647) or 0)>=7 then
        local system=require("Script.Common.Utils.GrowthTaskSystem")
        local final=system.GetGuideList(nil,system.LiveContext(tasks))[7]
        if final and final.complete and not final.locked then out.Guide_7D=true end
    end
end

--- Stage achievements alongside the exact mutation of a pet in the same archive payload.
function TitleSystem.StagePetAchievements(data, rebirthCount, starLevel, entries)
    local count = validCount(rebirthCount,20)
    if count == nil then return false end
    local keys = {}
    petAchievements(keys, count, validCount(starLevel,5), entries)
    return StageUnlocks(data, keys)
end

local function eligibleTitles(data)
    local out = {}
    spendTitles(out,spendCoins(data))
    local persist = require("Script.Common.Utils.PetPersist")
    for _,row in ipairs(type(data.PetData)=="table" and data.PetData or {}) do
        if type(row)=="table" and type(row.Location)=="table" and type(row.Path)=="string" and row.Path:find("%S") then
            local extra = type(row.PetExtra)=="table" and row.PetExtra or {}
            local n = validCount(row.RebirthLevel or 0,20) and validCount(extra.RebornCount or 0,20)
                and persist.ReadRebirth(row)
            petAchievements(out, n or 0, validCount(row.StarLevel,5), n and extra.Entries)
        end
    end
    -- 只认已落盘的神殿等级，未决订单和未保存的会话等级不能发放永久称号。
    local levels = data.TempleLevels
    if type(levels)=="table" then
        local all = true
        for i=1,6 do
            local level = validCount(levels[i] or levels[tostring(i)], i==6 and 1 or 5)
            if not level or level<1 then all=false; break end
        end
        if all then out.Pass_68=true end
    end
    -- An ordinary title write must rely on committed archive evidence, not an
    -- evolving runtime backdrop. A full save calls the staging helper below.
    progressAchievements(out,data)
    if type(data.SignInEvent)=="table" and SignInEventManager and ESignInEventType and ESignInEventType.Monthly~=nil then
        for id, row in pairs(data.SignInEvent) do
            if type(row)=="table" and row.DayNum==30 then
                local cfg = TryCall(function() return SignInEventManager:GetEventConfigData(tonumber(id) or id) end,nil)
                if cfg and cfg.Type==ESignInEventType.Monthly and cfg.Awards and #cfg.Awards==30 then
                    out.Sign_30=true
                end
            end
        end
    end
    return out
end

--- Called only while constructing a complete, trusted pet/phase archive payload.
--- Server-confirmed session achievements may be staged here, never on a separate write.
function TitleSystem.StagePendingArchiveTitles(data, pc)
    if type(data) ~= "table" or not HasAuthority(pc) or pc._PlayerArchiveLoaded ~= true
        or pc._PlayerArchiveTrusted ~= true or pc._ArchiveBootstrapUnverified then return false end
    local uid = ResolveUID(pc)
    local token = pc._PlayerArchiveTrustedToken
    if not uid or uid ~= tonumber(pc._PlayerArchiveTrustedUID) or not token then return false end
    if not StageShopSpend(data, ShopSpendPending[tostring(uid)]) then return false end
    local eligible = eligibleTitles(data)
    local pending = pc._TitlePending
    if pending and pending.uid == uid and pending.token == token then
        for key in pairs(pending.keys) do eligible[key] = true end
    end
    local owned = FromArchive(data).Unlocked
    for key in pairs(owned) do eligible[key] = nil end
    return StageUnlocks(data, eligible)
end

local function checkAchievements(pc, event, value, entries)
    if not HasAuthority(pc) or pc._PlayerArchiveLoaded~=true or pc._PlayerArchiveTrusted~=true
        or pc._ArchiveBootstrapUnverified or pc._ArchiveExitStarted then return false end
    local uid, token = ResolveUID(pc), pc._PlayerArchiveTrustedToken
    if not uid or uid~=tonumber(pc._PlayerArchiveTrustedUID) or not token then return false end
    if ShopSpendPending[tostring(uid)] then
        local called, saved = pcall(FlushShopSpend, pc, uid)
        if not called or not saved then ScheduleShopSpendRetry(pc, uid) end
    end
    local pending = pc._TitlePending
    if not pending or pending.token~=token or pending.uid~=uid then
        pending={token=token,uid=uid,keys={}}
        pc._TitlePending=pending
    end
    if event=="pet" then
        petAchievements(pending.keys,validCount(value,20) or 0,nil,entries)
    elseif event=="star" and value==5 then
        pending.keys.Star_Max1=true
    elseif event=="assist" and (validCount(value,2147483647) or 0)>=100 then
        pending.keys.Social_100=true
    end
    local data,ctx=ReadTitleArchive(pc,uid)
    if not data or ctx.SessionToken~=token or ctx.Source~="Platform" then return false end
    local owned=FromArchive(data).Unlocked
    local missing={}
    for key in pairs(eligibleTitles(data)) do
        if not owned[key] then missing[key]=true end
    end
    if next(missing) then
        local store=require("Script.gamemode.ControllerExitGame")
        local saved=store.UpdatePlayerArchive(pc,TitleSystem.SAVE_REASON,function(latest,owner)
            if tonumber(owner)~=uid or pc._PlayerArchiveTrustedToken~=token
                or not store.IsArchiveReadContextCurrent(pc,ctx) then return false end
            local current=FromArchive(latest).Unlocked
            for key in pairs(owned) do if not current[key] then return false end end
            local eligible=eligibleTitles(latest)
            for key in pairs(missing) do if not eligible[key] then return false end end
            return StageUnlocks(latest, missing)
        end,true)
        if not saved then return false end
        local actual=ReadTitleArchive(pc,uid,ctx)
        if not actual then return false end
        local verified=FromArchive(actual).Unlocked
        for key in pairs(missing) do if not verified[key] then return false end end
        owned = verified
    end
    for key in pairs(pending.keys) do
        if owned[key] then pending.keys[key] = nil end
    end
    if event~="query" then return TitleSystem.RegisterPool(pc) end
    return true
end

-- 称号写入异常不能中断已完成的升星、转生、洗练或签到。
function TitleSystem.CheckAchievements(pc,event,value,entries)
    local ok,done=pcall(checkAchievements,pc,event,value,entries)
    if not ok or not done then
        Log("成就核对未确认，保留至下次刷新: "..tostring(event).." "..tostring(done))
        return false
    end
    return true
end

--- 把状态写回玩家存档（仅服务端）
--- @param controller userdata 玩家控制器
--- @param state table 内存状态
--- @return boolean ok 是否提交成功
--- @return string reason 结果说明
local function SaveState(controller, state, grantKey, previous, predicate)
    if not HasAuthority(controller) or controller._PlayerArchiveLoaded ~= true
        or controller._ArchiveExitStarted then return false, "角色存档未就绪" end
    local uid = ResolveUID(controller)
    local ok, saved, reason = pcall(function()
        local store = require("Script.gamemode.ControllerExitGame")
        local data, ctx = ReadTitleArchive(controller, uid)
        if not data then return false, "存档读取未确认" end
        local wanted = state.Wearing or ""
        local committed, why = store.UpdatePlayerArchive(controller, TitleSystem.SAVE_REASON, function(latest, owner)
            if tonumber(owner) ~= uid or not store.IsArchiveReadContextCurrent(controller, ctx) then return false end
            local raw = latest[TitleSystem.ARCHIVE_FIELD]
            if raw ~= nil and type(raw) ~= "table" then return false end
            raw = raw or {}
            local unlocked = CanonicalUnlocks(raw)
            if not unlocked then return false end
            local current = FromArchive(latest)
            -- 只改本次操作对应的字段，保留其他入口刚写入的称号、佩戴项及扩展字段。
            if grantKey then
                -- 历史成就必须针对本次即将写入的可信档复核，不能只相信先前登录快照。
                if predicate ~= nil then
                    if type(predicate) ~= "function" then return false end
                    local safe, eligible = pcall(predicate, latest, owner)
                    if not safe or eligible ~= true or not store.IsArchiveReadContextCurrent(controller, ctx) then
                        return false
                    end
                end
                unlocked[grantKey] = true
            else
                if current.Wearing ~= previous and current.Wearing ~= wanted
                    and not (previous == "" and TitleConfig.IsDynamic(current.Wearing)
                        and not (DynamicHeld[tostring(uid)] or {})[current.Wearing]) then return false end
                if wanted ~= "" and not TitleConfig.IsDynamic(wanted) and not current.Unlocked[wanted] then return false end
                raw.Wearing = wanted
            end
            raw.Unlocked = unlocked
            latest[TitleSystem.ARCHIVE_FIELD] = raw
            return true
        end, true)
        if not committed then return false, why end
        local actual = ReadTitleArchive(controller, uid, ctx)
        local verified = actual and FromArchive(actual)
        if not verified or (grantKey and not verified.Unlocked[grantKey])
            or (not grantKey and verified.Wearing ~= wanted) then return false, "写档回读未确认" end
        return true
    end)
    if not ok then return false, "称号存档操作异常" end
    return saved == true, tostring(reason or "")
end

-- ==================== 池运算 ====================

--- 判断某称号当前是否生效（永久看解锁，动态看当期持有）
--- @param key string 称号 Key
--- @param state table 内存状态
--- @param held table 动态持有表
--- @return boolean
local function IsActive(key, state, held)
    local entry = TitleConfig.Get(key)
    if entry == nil then
        return false
    end
    if entry.Dynamic then
        return type(held) == "table" and held[key] == true
    end
    return state.Unlocked[key] == true
end

-- 只有服务端持有记录决定归属。已查看单独记账，不把排行榜称号写进永久解锁表。
local function ownedKeys(state, held)
    local keys = {}
    for _, entry in ipairs(TitleConfig.LIST) do
        if IsActive(entry.Key, state, held) then keys[#keys+1] = entry.Key end
    end
    return table.concat(keys,",")
end

local function unreadKeys(state, owned)
    local viewed=type(state.Viewed)=="table" and state.Viewed or {}
    local keys={}
    for key in owned:gmatch("[^,]+") do
        if viewed[key]~=true then keys[#keys+1]=key end
    end
    return table.concat(keys,",")
end

function TitleSystem.HasUnread(pc)
    return pc~=nil and pc._TitleUnread==true
end

-- 只确认本次称号簿里点过的单个持有项。没有点击回执时仅重置已掉榜的动态称号。
function TitleSystem.SyncViewed(pc, receipt, confirmed, clicked)
    if not HasAuthority(pc) or pc._ArchiveExitStarted or pc._PlayerArchiveLoaded~=true then return false end
    local uid=ResolveUID(pc)
    if not uid then return false end
    local state,held=GetState(uid,false),DynamicHeld[tostring(uid)] or {}
    if not state then return false end
    local owned=ownedKeys(state,held)
    if receipt~=nil and (type(clicked)~="string" or not TitleConfig.Has(clicked)
        or not IsActive(clicked,state,held)) then return false end
    local offer=pc._TitleViewOffer
    local function currentOffer()
        return receipt==nil or (offer~=nil and offer==pc._TitleViewOffer and offer.revision==receipt
            and offer.owned==owned and offer.token==pc._PlayerArchiveTrustedToken
            and state==GetState(uid,false) and ownedKeys(state,DynamicHeld[tostring(uid)])==owned)
    end
    if not currentOffer() then return false end
    local function merge(viewed)
        if viewed~=nil and type(viewed)~="table" then return nil end
        local result={}
        if viewed then for k,v in pairs(viewed) do result[k]=v end end
        local dirty=false
        for _,entry in ipairs(TitleConfig.LIST) do
            local k=entry.Key
            if receipt~=nil and k==clicked and result[k]~=true then
                result[k],dirty=true,true
            elseif entry.Dynamic and confirmed and confirmed[k] and not IsActive(k,state,held) and result[k]==true then
                result[k],dirty=nil,true
            end
        end
        if dirty then result.Version=1 end
        return result,dirty
    end
    local nextSeen,dirty=merge(state.Viewed)
    if not nextSeen then return false end
    if not dirty and receipt==nil then return true end
    local store=require("Script.gamemode.ControllerExitGame")
    local data,ctx=ReadTitleArchive(pc,uid)
    if not data or not currentOffer() or ownedKeys(FromArchive(data),held)~=owned then return false end
    local fresh,needed=merge(data.TitleViewed)
    if not fresh then return false end
    if not needed then
        -- A prior submission may have become visible since its timed-out
        -- readback. Acknowledge the already-saved click without rewriting it.
        state.Viewed=data.TitleViewed
        return true
    end
    store.UpdatePlayerArchive(pc,"TitleViewed",function(latest,owner)
        if tonumber(owner)~=uid or not store.IsArchiveReadContextCurrent(pc,ctx) or not currentOffer()
            or ownedKeys(FromArchive(latest),held)~=owned then return false end
        local updated,pending=merge(latest.TitleViewed)
        if not updated or not pending then return false end
        latest.TitleViewed=updated
        return true
    end,true)
    -- Even an explicit reject can race a prior valid retry: final truth is readback.
    local actual=ReadTitleArchive(pc,uid,ctx)
    if not actual or type(actual.TitleViewed)~="table" or not currentOffer()
        or ownedKeys(FromArchive(actual),held)~=owned then return false end
    local confirmed,pending=merge(actual.TitleViewed)
    if not confirmed or pending then return false end
    state.Viewed=actual.TitleViewed
    return true
end

-- 只在服务端购买成功委托中按商品编号查价。PIE 缺少官方报价时才使用项目商品表。
local function purchasePrice(pid)
    local price=TryCall(function() return UGCCommoditySystem.GetSellingPriceAfterDiscount(pid) end,nil)
    if price~=nil then return tonumber(price) end
    if not UGCGameSystem.IsUGCPIE() then return nil end
    local catalog=require("Script.Common.PetShopCatalog")
    for _,group in ipairs({catalog.Gifts,catalog.NewItems}) do
        for _,row in ipairs(group) do
            if row.ProductID==pid then return row.PreviewPrice end
        end
    end
    local wheel=require("Script.Common.PetWheelService").VOUCHER_PRODUCTS[pid]
    if wheel then return wheel.price end
    local temple=require("Script.Common.PetTempleService").GetProductSpec(pid)
    return temple and temple.price
end

-- 购买与称号在同一次存档提交中生效，后续道具发货、开包、补发均不再次累计。
--- 单笔购买广播无稳定订单 ID；相同商品和数量的两次购买不能用时间窗吞并。
--- 重试只处理已入队的付款事件，不再次触发采购、发货或扣款。
function TitleSystem.RecordShopPurchase(pc, uid, pid, count)
    if not HasAuthority(pc) or not uid or uid ~= ResolveUID(pc) then return false, "玩家身份未确认" end
    count = validCount(count, 2147483647)
    if not count or count < 1 or not validCount(pid, 2147483647) or pid < 1 then return false, "商品或数量无效" end
    local unit = validCount(purchasePrice(pid), 2147483647)
    if not unit then return false, "无法取得商品售价" end
    if unit == 0 then return true, "免费商品" end

    local key = tostring(uid)
    local pending = ShopSpendPending[key]
    if not pending then pending = { Id = NewShopSpendBatchId(), Amount = 0 } end
    if unit * count > SHOP_SPEND_MAX - pending.Amount then return false, "累计金额过大" end
    pending.Amount = pending.Amount + unit * count
    ShopSpendPending[key] = pending

    local called, saved, why = pcall(FlushShopSpend, pc, uid)
    if not called or not saved then
        ScheduleShopSpendRetry(pc, uid)
        return false, called and why or saved
    end
    pcall(TitleSystem.RegisterPool, pc)
    if ShopSpendPending[key] then ScheduleShopSpendRetry(pc, uid) end
    return true
end


local snapshotSequence=0
function TitleSystem.SendSnapshot(pc, action, ok, request)
    if not HasAuthority(pc) then return end
    local uid=ResolveUID(pc)
    local state=uid and GetState(uid,false)
    local success=ok==true and state~=nil
    local owned=success and ownedKeys(state,DynamicHeld[tostring(uid)]) or ""
    local unseen=success and unreadKeys(state,owned) or ""
    local hasUnread=unseen~=""
    local spent=success and state.ShopSpendCoins or -1
    if action=="notify" and (not success or (pc._TitleLastOwned==owned and pc._TitleLastUnread==hasUnread
        and pc._TitleLastSpent==spent)) then return end
    snapshotSequence=snapshotSequence+1
    local revision=snapshotSequence
    if success then
        if pc._TitleLastOwned~=owned or pc._TitleLastUnread~=hasUnread then pc._TitleViewOffer=nil end
        pc._TitleLastOwned,pc._TitleLastUnread,pc._TitleLastSpent=owned,hasUnread,spent
    end
    -- 同次打开允许连续点击多个不同称号；持有集合改变时换发回执。
    local token=pc._PlayerArchiveTrustedToken
    if action=="open" then
        pc._TitleViewOffer=nil
        pc._TitleBookOpenedToken=success and token or nil
    end
    if token and success and hasUnread and pc._TitleBookOpenedToken==token and not pc._TitleViewOffer then
        pc._TitleViewOffer={revision=revision,owned=owned,token=token}
    end
    local assists = success and state.AssistCount or 0
    if success and pc._PetArchiveReady and not pc._TaskClockState and type(pc._Phase2State)=="table" then
        assists = math.max(assists,assistCount(pc._Phase2State))
    end
    UnrealNetwork.CallUnrealRPC(pc,pc,"FWDRPC_Call","ClientTitleBook",
        success and state.Wearing or "",success,action,owned,hasUnread,revision,request or 0,assists,unseen,
        pc._TitleViewOffer and pc._TitleViewOffer.revision or 0,spent)
end

--- 纯函数：按状态整体重算账号池（先撤自己所有来源键，再写回）
--- @param state table 内存状态
--- @param held table|nil 动态持有表
--- @return number activeCount 本次生效的称号数量
function TitleSystem.ApplyPool(state, held)
    if type(state) ~= "table" then
        return 0
    end
    state.Unlocked = state.Unlocked or {}
    state.Wearing = state.Wearing or ""

    -- ① 先清空自己写过的全部来源键，避免叠加爆炸（幂等的关键）
    for _, entry in ipairs(TitleConfig.LIST) do
        BonusPool.AccountClear(TitleSystem.COLLECT_PREFIX .. entry.Key)
        BonusPool.AccountClear(TitleSystem.WEAR_PREFIX .. entry.Key)
    end

    -- ② 收集永久属性（含当期持有的动态称号）
    local activeCount = 0
    for _, entry in ipairs(TitleConfig.LIST) do
        if IsActive(entry.Key, state, held) then
            activeCount = activeCount + 1
            for category, value in pairs(entry.Collect) do
                BonusPool.AccountSet(TitleSystem.COLLECT_PREFIX .. entry.Key, category, value)
            end
        end
    end

    -- ③ 佩戴专属属性（必须是当前生效的称号）
    local wearing = state.Wearing
    if wearing ~= "" and IsActive(wearing, state, held) then
        local entry = TitleConfig.Get(wearing)
        for category, value in pairs(entry.Wear) do
            BonusPool.AccountSet(TitleSystem.WEAR_PREFIX .. wearing, category, value)
        end
    end

    return activeCount
end

-- ==================== 对外接口 ====================

--- 登录/进局后重算：服务端以存档为准，客户端以本地缓存为准
--- @param player userdata|number 玩家控制器 / Pawn / UID
--- @return boolean ok 是否完成重算
function TitleSystem.RegisterPool(player, skipNotice)
    local uid = ResolveUID(player)
    if uid == nil then
        Log("RegisterPool 错误: 无法解析玩家 UID, player=" .. tostring(player))
        return false
    end

    local controller = ResolveController(player)
    if HasAuthority(controller) then
        local archived = LoadStateFromArchive(uid, controller)
        if archived == nil then return false end
        States[tostring(uid)] = archived
    end

    local state = GetState(uid, true)
    -- 佩戴的称号若已失效（动态掉榜 / 从未解锁），就地清掉，别让池里留一条幽灵加成
    if state.Wearing ~= "" and not IsActive(state.Wearing, state, DynamicHeld[tostring(uid)]) then
        Log("RegisterPool 分支: 佩戴称号已失效，自动清空, UID=" .. tostring(uid) .. ", Wearing=" .. tostring(state.Wearing))
        state.Wearing = ""
    end

    -- 服务端进程共用一个账号池。个人佩戴项由结算按 UID 读取，避免串到其他玩家。
    local activeCount
    if HasAuthority(controller) then
        local _, _, count = TitleSystem.GetActiveTotals(player)
        activeCount = count
        if not skipNotice then
            pcall(TitleSystem.SendSnapshot,controller,"notify",true)
        end
    else
        activeCount = TitleSystem.ApplyPool(state, DynamicHeld[tostring(uid)])
    end
    LastUID = uid
    Log("RegisterPool 出口: UID=" .. tostring(uid) ..
        ", Unlocked=" .. tostring(table.concat((function()
            local list = {}
            for key in pairs(state.Unlocked) do
                list[#list + 1] = key
            end
            table.sort(list)
            return list
        end)(), ",")) ..
        ", Wearing=" .. tostring(state.Wearing) ..
        ", Active=" .. tostring(activeCount) ..
        ", Gold=" .. tostring(BonusPool.AccountGet(BonusPool.CAT.Gold)) ..
        ", Exp=" .. tostring(BonusPool.AccountGet(BonusPool.CAT.Exp)))
    return true
end

--- 永久解锁一个称号（动态称号不可永久解锁，由 RefreshDynamic 管理）
--- @param player userdata|number 玩家控制器 / Pawn / UID
--- @param titleKey string 称号 Key
--- @return boolean ok 是否成功
--- @return string message 结果说明
function TitleSystem.Unlock(player, titleKey, predicate)
    if predicate ~= nil and type(predicate) ~= "function" then return false, "称号校验参数无效" end
    local entry = TitleConfig.Get(titleKey)
    if entry == nil then
        return false, "未知称号: " .. tostring(titleKey)
    end
    if entry.Dynamic then
        return false, "排行榜动态称号不可永久解锁"
    end

    local uid = ResolveUID(player)
    if uid == nil then
        return false, "无法解析玩家 UID"
    end

    local controller = ResolveController(player)
    if not HasAuthority(controller) or not TitleSystem.RegisterPool(player) then return false, "称号存档未确认" end
    local state = GetState(uid, true)
    if state.Unlocked[entry.Key] == true then return true, "已解锁" end
    local saved, reason = SaveState(controller, state, entry.Key, nil, predicate)
    if not saved then
        Log("Unlock 写档未确认, UID=" .. tostring(uid) .. ", Key=" .. entry.Key .. ", Reason=" .. tostring(reason))
        return false, "写档失败: " .. tostring(reason)
    end
    if not TitleSystem.RegisterPool(player) or not TitleSystem.IsPermanentUnlocked(player,entry.Key) then
        return false, "称号回读未确认"
    end
    Log("Unlock 出口: UID=" .. tostring(uid) .. ", Key=" .. entry.Key .. ", HasAuthority=" .. tostring(HasAuthority(controller)))
    return true, "已解锁"
end

--- 判断称号当前是否有效（永久=已解锁；动态=当前持有）
--- @param player userdata|number 玩家控制器 / Pawn / UID
--- @param titleKey string 称号 Key
--- @return boolean
function TitleSystem.IsUnlocked(player, titleKey)
    if not TitleConfig.Has(titleKey) then
        return false
    end
    local uid = ResolveUID(player)
    if uid == nil then
        return false
    end
    local state = GetState(uid, true)
    return IsActive(titleKey, state, DynamicHeld[tostring(uid)])
end

--- 判断是否为永久解锁（不含动态持有）
--- @param player userdata|number 玩家控制器 / Pawn / UID
--- @param titleKey string 称号 Key
--- @return boolean
function TitleSystem.IsPermanentUnlocked(player, titleKey)
    local uid = ResolveUID(player)
    if uid == nil or TitleConfig.IsDynamic(titleKey) then
        return false
    end
    local state = GetState(uid, true)
    return state.Unlocked[tostring(titleKey)] == true
end

--- 当前佩戴的称号
--- @param player userdata|number 玩家控制器 / Pawn / UID
--- @return string wearing 空串表示未佩戴
function TitleSystem.GetWearing(player)
    local uid = ResolveUID(player)
    if uid == nil then
        return ""
    end
    local state = GetState(uid, true)
    return state.Wearing or ""
end

--- 设置佩戴称号（传空串 = 取消佩戴）
--- @param player userdata|number 玩家控制器 / Pawn / UID
--- @param titleKey string 称号 Key，空串表示取消
--- @return boolean ok 是否成功
--- @return string message 结果说明
function TitleSystem.SetWearing(player, titleKey)
    local key = tostring(titleKey or "")
    local uid = ResolveUID(player)
    if uid == nil then
        return false, "无法解析玩家 UID"
    end

    local controller = ResolveController(player)
    if not HasAuthority(controller) then return false, "仅服务端可切换称号" end
    local state = GetState(uid, true)
    local previous = state.Wearing or ""

    if key ~= "" then
        if TitleConfig.Has(key) == false then
            return false, "未知称号: " .. key
        end
        if not IsActive(key, state, DynamicHeld[tostring(uid)]) then
            return false, "称号未解锁或已失效: " .. key
        end
    end

    if previous == key then
        return true, "无变化"
    end

    local saved, reason = SaveState(controller, { Wearing = key }, nil, previous)
    if not saved then
        Log("SetWearing 写档未确认, UID=" .. tostring(uid) .. ", Key=" .. key .. ", Reason=" .. tostring(reason))
        return false, "写档失败: " .. tostring(reason)
    end
    if not TitleSystem.RegisterPool(player) or TitleSystem.GetWearing(player) ~= key then
        return false, "佩戴回读未确认"
    end
    Log("SetWearing 出口: UID=" .. tostring(uid) .. ", From=" .. tostring(previous) .. ", To=" .. tostring(key) .. ", HasAuthority=" .. tostring(HasAuthority(controller)))
    return true, "已切换"
end

--- 排行榜名次变化时刷新 3 个动态称号（掉榜立即撤销加成）
--- @param player userdata|number 玩家控制器 / Pawn / UID
--- @param rankSnapshot table|nil 快照，支持三种写法：
---        ① 按称号 Key：{ PaiHangBan = true, RankCharm1 = false, RankCP1 = false }
---        ② 按榜单序号（1 = 第一名才持有）：{ [3] = 1, [4] = 0, [5] = 0 }
---        ③ { Ranks = { [3] = 1 } } 或数组 { "PaiHangBan" }
--- @return boolean ok 是否完成刷新
--- @return table held 本次持有表
function TitleSystem.RefreshDynamic(player, rankSnapshot, confirmedRanks, skipNotice)
    local uid = ResolveUID(player)
    if uid == nil then
        return false, {}
    end

    local held = NormalizeDynamic(rankSnapshot)
    local controller = ResolveController(player)
    if HasAuthority(controller) then
        TitleSystem.CheckAchievements(controller,"query")
        local archived = LoadStateFromArchive(uid, controller)
        if not archived then
            States[tostring(uid)] = nil
            DynamicHeld[tostring(uid)] = nil
            return false, {}
        end
        States[tostring(uid)] = archived
        -- 打开称号页和佩戴时都会重新查榜。仅本局 GM 测试保留模拟持有，不修改榜单。
        if controller._PIETestAllTitlesUID == tonumber(uid)
            and UGCGameSystem.IsUGCPIE() and UGCGameSystem.IsEnableGM(controller) then
            for _, entry in ipairs(TitleConfig.DYNAMIC_LIST) do held[entry.Key] = true end
        end
    end
    DynamicHeld[tostring(uid)] = held

    local state = GetState(uid, true)
    -- 佩戴的动态称号掉榜 → 立刻摘掉并写档（否则池里会留一条幽灵加成）
    local wearing = state.Wearing or ""
    if wearing ~= "" and TitleConfig.IsDynamic(wearing) and held[wearing] ~= true then
        state.Wearing = ""
        -- 榜单尚未就绪时仅暂停展示，不以查询失败为由覆盖玩家存档。
        if HasAuthority(controller) and (not confirmedRanks or confirmedRanks[wearing]) then
            local saved, reason = SaveState(controller, state, nil, wearing)
            if not saved then
                Log("RefreshDynamic 掉榜摘下未写入, UID=" .. tostring(uid) .. ", Key=" .. wearing .. ", Reason=" .. reason)
                return false, held
            end
            Log("RefreshDynamic 掉榜已摘下, UID=" .. tostring(uid) .. ", Key=" .. wearing)
        end
    end

    if not TitleSystem.RegisterPool(player,skipNotice) then return false, held end
    Log("RefreshDynamic 出口: UID=" .. tostring(uid) ..
        ", Held=" .. tostring((function()
            local list = {}
            for key in pairs(held) do
                list[#list + 1] = key
            end
            table.sort(list)
            return table.concat(list, ",")
        end)()) ..
        ", Gold=" .. tostring(BonusPool.AccountGet(BonusPool.CAT.Gold)))
    return true, held
end

--- 网络同步 / 调试：直接灌入权威状态后重算（服务端下发客户端用）
--- @param player userdata|number 玩家控制器 / Pawn / UID
--- @param rawState table 存档形态的状态
--- @param rawDynamic table|nil 动态持有快照
--- @return boolean ok
function TitleSystem.ApplySnapshot(player, rawState, rawDynamic)
    local uid = ResolveUID(player)
    if uid == nil then
        return false
    end
    States[tostring(uid)] = NormalizeState(rawState)
    if rawDynamic ~= nil then
        DynamicHeld[tostring(uid)] = NormalizeDynamic(rawDynamic)
    end
    TitleSystem.RegisterPool(player)
    return true
end

--- 当前持有的动态称号表
--- @param player userdata|number 玩家控制器 / Pawn / UID
--- @return table held { [key]=true }
function TitleSystem.GetDynamicHeld(player)
    local uid = ResolveUID(player)
    if uid == nil then
        return {}
    end
    return DynamicHeld[tostring(uid)] or {}
end

--- 汇总当前生效称号给出去的加算值（不读全局池，避免混入别系统的加成）
--- @param player userdata|number 玩家控制器 / Pawn / UID
--- @return table totals { [cat] = value }
--- @return table wearTotals { [cat] = value }
--- @return number activeCount
function TitleSystem.GetActiveTotals(player)
    local uid = ResolveUID(player)
    local totals = {}
    local wearTotals = {}
    if uid == nil then
        return totals, wearTotals, 0
    end
    local state = GetState(uid, true)
    local held = DynamicHeld[tostring(uid)]

    local activeCount = 0
    for _, entry in ipairs(TitleConfig.LIST) do
        if IsActive(entry.Key, state, held) then
            activeCount = activeCount + 1
            for category, value in pairs(entry.Collect) do
                totals[category] = (totals[category] or 0) + (tonumber(value) or 0)
            end
        end
    end

    local wearing = state.Wearing or ""
    if wearing ~= "" and IsActive(wearing, state, held) then
        local entry = TitleConfig.Get(wearing)
        for category, value in pairs(entry.Wear) do
            wearTotals[category] = (wearTotals[category] or 0) + (tonumber(value) or 0)
        end
    end
    return totals, wearTotals, activeCount
end

-- 仅合并当前玩家的可用称号。礼盒金币独立于打工金币。
function TitleSystem.GetProgressionBonuses(player)
    if not player then return nil end
    local collect, wear = TitleSystem.GetActiveTotals(player)
    local entry = TitleConfig.Get(TitleSystem.GetWearing(player))
    local all, collectAll, wearAll = {}, {}, {}
    local function add(values, target)
        for k,v in pairs(values or {}) do
            all[k] = (all[k] or 0) + v
            if target then target[k] = (target[k] or 0) + v end
        end
    end
    add(collect, collectAll)
    if entry and entry.Key=="PaiHangBan" then wear.BoxGold,wear.Gold=wear.Gold,nil end
    add(wear, wearAll)
    for _,t in ipairs(TitleConfig.LIST) do
        if next(t.Special) and TitleSystem.IsUnlocked(player,t.Key) then add(t.Special, collectAll) end
    end
    if entry and TitleSystem.IsUnlocked(player,entry.Key) then add(entry.WearSpecial, wearAll) end
    return {goldAdd=all.Gold, expAdd=all.Exp, charmAdd=all.Charm, boxDmgAdd=all.BoxDamage,
        statusMaxAdd=all.AttrCapAdd, workTimeReduce=all.WorkTimeReduce, offlineAdd=all.Offline,
        collectGoldAdd=collectAll.Gold or 0, collectExpAdd=collectAll.Exp or 0, collectCharmAdd=collectAll.Charm or 0,
        wearGoldAdd=wearAll.Gold or 0, wearExpAdd=wearAll.Exp or 0, wearCharmAdd=wearAll.Charm or 0,
        wearingName=(entry and entry.Name) or nil,
        effects=all}
end

-- 客户端账号池已有称号加成。服务端需要另外读取单个宠物主人的贡献。
function TitleSystem.ServerPetBonus(pet, category)
    local owner = require("Script.Common.Utils.PetEntrySystem").GetPlayerActor(pet)
    local controller = ResolveController(owner)
    if not HasAuthority(controller) then return 0 end
    return TitleSystem.GetProgressionBonuses(controller).effects[category] or 0
end

--- 审计对照：逐分类算「本表录入值」与「策划审计值」的差
--- @return table rows { { Cat = , Actual = , Audit = , Diff = } }
function TitleSystem.AuditCollect()
    local totals = {}
    for _, entry in ipairs(TitleConfig.PERMANENT_LIST) do
        local collect = entry.Collect or {}
        for category, value in pairs(collect) do
            totals[category] = (totals[category] or 0) + (tonumber(value) or 0)
        end
    end

    local rows = {}
    local auditKeys = { "Gold", "Exp", "Charm", "BoxDamage", "PolishCostReduce", "BoostLimitAdd" }
    for _, category in ipairs(auditKeys) do
        local actual = totals[category] or 0
        local audit = TitleConfig.AUDIT[category] or 0
        rows[#rows + 1] = {
            Cat = category,
            Actual = actual,
            Audit = audit,
            Diff = actual - audit,
        }
    end
    return rows
end

--- 调试：清空进程内全部状态（GM/自测用，不写档）
--- @return nil
function TitleSystem.DebugResetMemory()
    States = {}
    DynamicHeld = {}
    LastUID = nil
    for _, entry in ipairs(TitleConfig.LIST) do
        BonusPool.AccountClear(TitleSystem.COLLECT_PREFIX .. entry.Key)
        BonusPool.AccountClear(TitleSystem.WEAR_PREFIX .. entry.Key)
    end
end

--- 调试：最近一次重算的 UID
--- @return number|nil
function TitleSystem.GetLastUID()
    return LastUID
end

return TitleSystem
