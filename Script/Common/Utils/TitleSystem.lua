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

    local unlocked = raw.Unlocked or raw.unlocked
    if type(unlocked) == "table" then
        for key, value in pairs(unlocked) do
            local name = tostring(key)
            if TitleConfig.Has(name) and value == true then
                -- 动态称号永远不落永久解锁，读到也忽略
                if TitleConfig.IsDynamic(name) == false then
                    state.Unlocked[name] = true
                end
            end
        end
    end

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

local function FromArchive(playerData)
    local state = NormalizeState(playerData[TitleSystem.ARCHIVE_FIELD])
    state.Viewed = playerData.TitleViewed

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
                if raw.Unlocked ~= nil and type(raw.Unlocked) ~= "table" then return false end
                raw.Unlocked = raw.Unlocked or NormalizeState(raw).Unlocked
                raw.Unlocked[grantKey] = true
            else
                if current.Wearing ~= previous and current.Wearing ~= wanted
                    and not (previous == "" and TitleConfig.IsDynamic(current.Wearing)
                        and not (DynamicHeld[tostring(uid)] or {})[current.Wearing]) then return false end
                if wanted ~= "" and not TitleConfig.IsDynamic(wanted) and not current.Unlocked[wanted] then return false end
                raw.Wearing = wanted
                if not raw.Unlocked then raw.Unlocked = NormalizeState(raw).Unlocked end
            end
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

local function unread(state, owned)
    local viewed=type(state.Viewed)=="table" and state.Viewed or {}
    for key in owned:gmatch("[^,]+") do
        if viewed[key]~=true then return true end
    end
    return false
end

function TitleSystem.HasUnread(pc)
    return pc~=nil and pc._TitleUnread==true
end

-- 徽标仅由成功呈现的当次称号簿快照清除。缺少旧档字段时不在登录时假设已经查看。
function TitleSystem.SyncViewed(pc, receipt, confirmed)
    if not HasAuthority(pc) or pc._ArchiveExitStarted or pc._PlayerArchiveLoaded~=true then return false end
    local uid=ResolveUID(pc)
    if not uid then return false end
    local state,held=GetState(uid,false),DynamicHeld[tostring(uid)] or {}
    if not state then return false end
    local owned=ownedKeys(state,held)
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
            if IsActive(k,state,held) and receipt~=nil and result[k]~=true then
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
    if not dirty then
        if receipt~=nil then pc._TitleViewOffer=nil end
        return true
    end
    local store=require("Script.gamemode.ControllerExitGame")
    local data,ctx=ReadTitleArchive(pc,uid)
    if not data or not currentOffer() then return false end
    local saved=store.UpdatePlayerArchive(pc,"TitleViewed",function(latest,owner)
        if tonumber(owner)~=uid or not store.IsArchiveReadContextCurrent(pc,ctx) or not currentOffer()
            or ownedKeys(FromArchive(latest),held)~=owned then return false end
        local updated,pending=merge(latest.TitleViewed)
        if not updated or not pending then return false end
        latest.TitleViewed=updated
        return true
    end,true)
    if not saved then return false end
    local actual=ReadTitleArchive(pc,uid,ctx)
    if not actual or type(actual.TitleViewed)~="table" or not currentOffer() then return false end
    state.Viewed=actual.TitleViewed
    local _,pending=merge(state.Viewed)
    if pending then return false end
    if receipt~=nil then pc._TitleViewOffer=nil end
    return true
end

local snapshotSequence=0
function TitleSystem.SendSnapshot(pc, action, ok, request)
    if not HasAuthority(pc) then return end
    local uid=ResolveUID(pc)
    local state=uid and GetState(uid,false)
    local success=ok==true and state~=nil
    local owned=success and ownedKeys(state,DynamicHeld[tostring(uid)]) or ""
    local hasUnread=success and unread(state,owned) or false
    if action=="notify" and (not success or (pc._TitleLastOwned==owned and pc._TitleLastUnread==hasUnread)) then return end
    snapshotSequence=snapshotSequence+1
    local revision=snapshotSequence
    if success then
        if pc._TitleLastOwned~=owned or pc._TitleLastUnread~=hasUnread then pc._TitleViewOffer=nil end
        pc._TitleLastOwned,pc._TitleLastUnread=owned,hasUnread
    end
    if action=="open" then
        pc._TitleViewOffer=nil
        if success and hasUnread then
            pc._TitleViewOffer={revision=revision,owned=owned,token=pc._PlayerArchiveTrustedToken}
        end
    end
    UnrealNetwork.CallUnrealRPC(pc,pc,"FWDRPC_Call","ClientTitleBook",
        success and state.Wearing or "",success,action,owned,hasUnread,revision,request or 0)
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
