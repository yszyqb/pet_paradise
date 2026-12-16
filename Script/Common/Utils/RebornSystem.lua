-- RebornSystem.lua - 【A 组·转生】逻辑（v5 策划 11 页）
-- 必须提供：
--   RebornSystem.GetRebornCount(pet)            -> number
--   RebornSystem.GetRequiredLevel(count)        -> number
--   RebornSystem.CanReborn(pet)                 -> ok,err
--   RebornSystem.DoReborn(pet)                  -- 仅服务端；等级重置为 1
--   RebornSystem.GetMultiplier(pet, cat)        -> number  -- cat = "Gold"/"Exp"/"CP"
--   RebornSystem.RegisterPool()                 -- 向 BonusPool.SetRebornProvider 注册
--   RebornSystem.RegisterProgressionHook()      -- 向 PetProgressionCalc 注册（战力/打工收益乘区）
-- 禁止改 WorkGold；加成一律经 BonusPool 生效。
--
-- 数据落 PetPersist（字段 "RebornCount"），禁止用引擎属性存转生次数。
-- 魅力：转生后取 max(旧魅力, GetRebirthMinCharm)，绝不倒退（策划 11 页 C6）。
-- 转生次数只在服务端写；客户端只读（PetPersist 内存缓存由存档同步链路负责）。

local RebornConfig = require("Script.Common.Utils.RebornConfig")
local PetPersist = require("Script.Common.Utils.PetPersist")

local RebornSystem = {}
-- 老宠跃迁正文、累计表与资格口径尚未统一：不注册 RPC，也不允许误调内部旧实现。
local BATCH_CONFIRMED = false

local POOL_REGISTERED = false -- BonusPool provider 只注册一次
local PROGRESSION_HOOKED = false -- PetProgressionCalc 转生钩子只注册一次
local LOG_PREFIX = "【RebornSystem+"

-- ==================== 引擎安全读写 ====================

--- 数值兜底：非数字或 NaN 一律按缺省值
local function Num(value, default)
    local n = tonumber(value)
    if n == nil or n ~= n then
        return default
    end
    return n
end

--- 读宠物/玩家数值属性（引擎缺失或报错时返回缺省值）
--- @param owner userdata 属性宿主
--- @param attrName string 属性名
--- @param default number 缺省值
--- @return number
local function ReadNumber(owner, attrName, default)
    if owner == nil or attrName == nil or UGCAttributeSystem == nil then
        return default
    end
    local ok, value = pcall(UGCAttributeSystem.GetGameAttributeValue, owner, attrName)
    if not ok or value == nil then
        return default
    end
    return Num(value, default)
end

--- 写数值属性；返回是否成功
local function WriteNumber(owner, attrName, value)
    if owner == nil or attrName == nil or UGCAttributeSystem == nil then
        return false
    end
    local ok, result = pcall(UGCAttributeSystem.SetGameAttributeValue, owner, attrName, value)
    return ok and result ~= false
end

--- 取宠物主人（PlayerPawn）
local function GetOwner(pet)
    if pet == nil or UGCActorComponentUtility == nil then
        return nil
    end
    local ok, owner = pcall(UGCActorComponentUtility.GetOwner, pet)
    if ok then
        return owner
    end
    return nil
end

--- 读背包道具数量
local function GetItemCount(owner, itemId)
    if owner == nil or itemId == nil or UGCBackpackSystemV2 == nil then
        return 0
    end
    local ok, count = pcall(UGCBackpackSystemV2.GetItemCountV2, owner, itemId)
    if not ok or count == nil then
        return 0
    end
    return math.floor(Num(count, 0))
end

--- 只在服务端扣道具。移除接口没有稳定返回值，按前后实数判断并补回部分扣除。
local function RefundItem(owner, itemId, count)
    local ok, added = pcall(UGCBackpackSystemV2.AddItemV2, owner, itemId, count)
    if not ok or added ~= count then
        ugcprint(LOG_PREFIX .. "ResetAndPay】错误: 道具回滚未确认, ItemID=" .. tostring(itemId))
    end
end

local function RemoveItem(owner, itemId, count)
    local before = GetItemCount(owner, itemId)
    if before < count then
        return false
    end
    local ok = pcall(UGCBackpackSystemV2.RemoveItemV2, owner, itemId, count)
    local read, after = pcall(UGCBackpackSystemV2.GetItemCountV2, owner, itemId)
    if not read or not tonumber(after) then
        ugcprint(LOG_PREFIX .. "ResetAndPay】错误: 扣除后无法确认道具数量, ItemID=" .. tostring(itemId))
        return false
    end
    local removed = before - tonumber(after)
    if ok and removed == count then
        return true
    end
    if removed > 0 and removed <= count then
        RefundItem(owner, itemId, removed)
    end
    return false
end

--- 是否服务端；返回 nil 表示当前环境没有引擎（纯逻辑自测）
local function IsServerContext()
    if UGCGameSystem == nil or UGCGameSystem.IsServer == nil then
        return nil
    end
    local ok, isServer = pcall(UGCGameSystem.IsServer)
    if not ok then
        return nil
    end
    return isServer and true or false
end

-- ==================== 查询 ====================

--- 宠物当前等级（缺省 1）
--- @param pet userdata 宠物 Actor
--- @return number
function RebornSystem.GetLevel(pet)
    local level = math.floor(ReadNumber(pet, RebornConfig.LEVEL_ATTR, 1))
    if level < 1 then
        level = 1
    end
    return level
end

--- 宠物当前转生次数（0~20）
--- @param pet userdata 宠物 Actor
--- @return number
function RebornSystem.GetRebornCount(pet)
    local count = math.floor(Num(PetPersist.Get(pet, RebornConfig.PERSIST_KEY, 0), 0))
    if count < 0 then
        count = 0
    elseif count > RebornConfig.MAX_TIMES then
        count = RebornConfig.MAX_TIMES
    end
    return count
end

--- 目标转数所需等级；越界返回 nil
--- @param count number 目标转数（1~20）
--- @return number|nil
function RebornSystem.GetRequiredLevel(count)
    return RebornConfig.GetRequiredLevel(count)
end

--- 是否已达转生上限
--- @param pet userdata 宠物 Actor
--- @return boolean
function RebornSystem.IsMaxReborn(pet)
    return RebornSystem.GetRebornCount(pet) >= RebornConfig.MAX_TIMES
end

--- 转生保底魅力 = 该等级按魅力规则应达到的最低值（用于「绝不倒退」保底）
--- @param pet userdata 宠物 Actor
--- @param level number 用于取保底的等级（通常是转生前的等级）
--- @return number
function RebornSystem.GetRebirthMinCharm(pet, level)
    if pet == nil then
        return 0
    end
    local okModule, PetCharmConfig = pcall(require, "Script.Common.Utils.PetCharmConfig")
    if not okModule or type(PetCharmConfig) ~= "table" then
        return 0
    end
    local petPath = nil
    local okPath = pcall(function()
        petPath = pet.PetPath
    end)
    if not okPath or type(petPath) ~= "string" or petPath == "" then
        return 0
    end
    local ok, minimum = pcall(PetCharmConfig.GetMinimumCharm, petPath, level)
    if not ok then
        return 0
    end
    return Num(minimum, 0)
end

--- 按转生次数直接取倍率（不依赖宠物对象，供钩子用）
--- @param count number 转生次数
--- @param cat string 分类 "Gold" / "Exp" / "CP"
--- @return number
local function MultiplierByCount(count, cat)
    local times = math.floor(Num(count, 0))
    if times <= 0 then
        return 1
    end
    local category = tostring(cat or "")
    local multiplier = nil
    if category == "CP" then
        multiplier = RebornConfig.GetCPMultiplier(times)
    elseif category == "Exp" then
        multiplier = RebornConfig.GetExpMultiplier(times)
    else
        -- 缺省按金币口径（BonusPool.CAT.Gold 也走这里）
        multiplier = RebornConfig.GetGoldMultiplier(times)
    end
    local value = Num(multiplier, 1)
    if value <= 0 then
        return 1
    end
    return value
end

--- 转生倍率（0 转 = 1；按三套独立倍率分别取）
--- @param pet userdata 宠物 Actor
--- @param cat string 分类 "Gold" / "Exp" / "CP"
--- @return number
function RebornSystem.GetMultiplier(pet, cat)
    return MultiplierByCount(RebornSystem.GetRebornCount(pet), cat)
end

--- 界面/调试用的一次性快照
--- @param pet userdata 宠物 Actor
--- @return table
function RebornSystem.GetState(pet)
    local count = RebornSystem.GetRebornCount(pet)
    local level = RebornSystem.GetLevel(pet)
    local nextCount = count + 1
    local requiredLevel = RebornConfig.GetRequiredLevel(nextCount)
    local goldCost = RebornConfig.GetRequiredGold(nextCount)
    local crystalCost = RebornConfig.GetRequiredCrystal(nextCount)
    local canReborn, err = RebornSystem.CanReborn(pet)
    return {
        Count = count,
        Level = level,
        MaxTimes = RebornConfig.MAX_TIMES,
        IsMax = count >= RebornConfig.MAX_TIMES,
        NextCount = nextCount,
        RequiredLevel = requiredLevel or 0,
        RequiredGold = goldCost or 0,
        RequiredCrystal = crystalCost or 0,
        GoldMultiplier = RebornSystem.GetMultiplier(pet, "Gold"),
        ExpMultiplier = RebornSystem.GetMultiplier(pet, "Exp"),
        CPMultiplier = RebornSystem.GetMultiplier(pet, "CP"),
        NextUnlock = RebornConfig.GetUnlockText(nextCount) or "",
        CanReborn = canReborn,
        Error = err,
        ErrorText = RebornConfig.GetErrorText(err),
    }
end

-- ==================== 条件校验 ====================

--- 是否满足转生条件（等级 / 金币 / 转生晶石 / 次数上限）
--- @param pet userdata 宠物 Actor
--- @return boolean ok
--- @return string|nil err 错误码（RebornConfig.ERR）
function RebornSystem.CanReborn(pet)
    if pet == nil then
        return false, RebornConfig.ERR.PET
    end
    local count = RebornSystem.GetRebornCount(pet)
    if count >= RebornConfig.MAX_TIMES then
        return false, RebornConfig.ERR.MAX
    end
    local nextCount = count + 1
    local requiredLevel = RebornConfig.GetRequiredLevel(nextCount)
    if requiredLevel == nil then
        return false, RebornConfig.ERR.MAX
    end
    if RebornSystem.GetLevel(pet) < requiredLevel then
        return false, RebornConfig.ERR.LEVEL
    end
    local owner = GetOwner(pet)
    if owner == nil then
        return false, RebornConfig.ERR.OWNER
    end
    local gold = ReadNumber(owner, RebornConfig.GOLD_ATTR, 0)
    if gold < Num(RebornConfig.GetRequiredGold(nextCount), 0) then
        return false, RebornConfig.ERR.GOLD
    end
    local crystal = GetItemCount(owner, RebornConfig.ITEM_CRYSTAL)
    if crystal < Num(RebornConfig.GetRequiredCrystal(nextCount), 0) then
        return false, RebornConfig.ERR.CRYSTAL
    end
    return true, nil
end

--- 宠物是否持有转生保级符
--- @param pet userdata 宠物 Actor
--- @return boolean
function RebornSystem.HasKeepLevelTalisman(pet)
    local owner = GetOwner(pet)
    if owner == nil then
        return false
    end
    return GetItemCount(owner, RebornConfig.ITEM_KEEP_LEVEL) > 0
end

-- ==================== 执行转生 ====================

--- 找到本次会话中该 Actor 的精确存档槽。只读条目，不按宠物名、路径或数组位置猜。
local function PrepareReset(owner, pet, oldLevel)
    local xp = require("Script.gamemode.ExpLevelUp")
    local pc = UGCGameSystem.GetPlayerControllerByPlayerPawn(owner)
    if not pc or not pc:HasAuthority() then
        return nil
    end
    local token = xp.GetSessionToken(pc)
    local level, experience, expMax, found = xp.GetAuthoritativeValues(pc, nil, pet)
    local charm = ReadNumber(pet, RebornConfig.CHARM_ATTR, nil)
    if not token or not found or level ~= oldLevel or charm == nil then
        return nil
    end
    for _, entry in ipairs(xp.GetProgressEntries(pc) or {}) do
        if entry.Actor == pet and entry.Slot ~= nil then
            return {
                xp = xp, pc = pc, token = token, entry = entry, pet = pet,
                previous = { Slot = entry.Slot, Level = level, Experience = experience,
                    ExpMax = expMax, CharmValue = charm },
            }
        end
    end
end

--- 按精确槽位一次投影权威进度、存档记录和 Actor。SetAuthoritativeLevel(false)
--- 只清权威经验，跳过记录及 Actor 的经验投影；这里改用完整的绝对值计划。
local function ProjectReset(ctx, plan)
    local xp, pc, pet = ctx.xp, ctx.pc, ctx.pet
    if ctx.entry.Actor ~= pet or xp.GetSessionToken(pc) ~= ctx.token then
        return false
    end
    -- 绝对计划会安装新的魅力基准；转生不能降低既有高水位，否则再次升级会重复加魅力。
    local key = tostring(pet)
    local high = pc.PetCharmLevelState and pc.PetCharmLevelState[key]
    local ok, applied = pcall(xp.ApplyExperiencePlan, pc, plan, ctx.token)
    if pc.PetCharmLevelState then
        pc.PetCharmLevelState[key] = high or ctx.previous.Level
    end
    if not ok or not applied then
        return false
    end
    local level, experience, expMax, found = xp.GetAuthoritativeValues(pc, nil, pet)
    return found and level == plan.Level and experience == plan.Experience and expMax == plan.ExpMax
        and ReadNumber(pet, RebornConfig.LEVEL_ATTR, nil) == plan.Level
        and (plan.Experience ~= 0 or ReadNumber(pet, RebornConfig.EXP_ATTR, nil) == 0)
end

--- 两条转生路径共用。先同步并回读，再扣费；部分投影失败时也尝试恢复原进度。
local function ResetAndPay(pet, owner, oldLevel, newLevel, goldBefore, goldCost, crystalCost, keep)
    local ready, ctx = pcall(PrepareReset, owner, pet, oldLevel)
    if not ready or not ctx then
        return false, RebornConfig.ERR.INTERNAL
    end
    local previous = ctx.previous
    local plan = {
        Slot = previous.Slot, Level = newLevel, Experience = 0,
        ExpMax = ctx.xp.GetRequiredExp(newLevel),
        CharmValue = math.max(previous.CharmValue, RebornSystem.GetRebirthMinCharm(pet, oldLevel)),
    }
    local function Abort(reason, refundGold)
        if refundGold and not WriteNumber(owner, RebornConfig.GOLD_ATTR, goldBefore) then
            ugcprint(LOG_PREFIX .. "ResetAndPay】错误: 金币回滚失败")
        end
        local ok, restored = pcall(ProjectReset, ctx, previous)
        if not ok or not restored then
            ugcprint(LOG_PREFIX .. "ResetAndPay】错误: 权威进度恢复失败, Slot=" .. tostring(previous.Slot))
        end
        return false, reason
    end
    local ok, applied = pcall(ProjectReset, ctx, plan)
    if not ok or not applied then
        return Abort(RebornConfig.ERR.INTERNAL, false)
    end
    if goldCost > 0 and not WriteNumber(owner, RebornConfig.GOLD_ATTR, goldBefore - goldCost) then
        return Abort(RebornConfig.ERR.INTERNAL, true)
    end
    if crystalCost > 0 and not RemoveItem(owner, RebornConfig.ITEM_CRYSTAL, crystalCost) then
        return Abort(RebornConfig.ERR.CRYSTAL, true)
    end
    if keep and not RemoveItem(owner, RebornConfig.ITEM_KEEP_LEVEL, 1) then
        if crystalCost > 0 then
            RefundItem(owner, RebornConfig.ITEM_CRYSTAL, crystalCost)
        end
        return Abort(RebornConfig.ERR.KEEP, true)
    end
    PetPersist.SetMaxLevel(pet, oldLevel)
    return true, plan.CharmValue, ctx.pc
end

--- 执行一次转生（仅服务端）
--- @param pet userdata 宠物 Actor
--- @param useKeepTalisman boolean|nil 是否使用转生保级符 8320009
--- @return boolean ok
--- @return string|nil err 错误码
--- @return table|nil info 成功后的一次转生结果
function RebornSystem.DoReborn(pet, useKeepTalisman)
    local funcName = "DoReborn"
    local serverFlag = IsServerContext()
    if serverFlag == false then
        ugcprint(LOG_PREFIX .. funcName .. "】拒绝: 非服务端调用, Pet=" .. tostring(pet))
        return false, RebornConfig.ERR.CLIENT
    end
    if pet == nil then
        return false, RebornConfig.ERR.PET
    end

    if not PetPersist.CanMutate(pet) then return false, RebornConfig.ERR.INTERNAL end
    local wantKeep = (useKeepTalisman == true)
    local canReborn, err = RebornSystem.CanReborn(pet)
    if not canReborn then
        ugcprint(LOG_PREFIX .. funcName .. "】拒绝: 条件不满足, Pet=" .. tostring(pet) .. ", Err=" .. tostring(err))
        return false, err
    end

    local owner = GetOwner(pet)
    local count = RebornSystem.GetRebornCount(pet)
    local nextCount = count + 1
    local requiredLevel = RebornConfig.GetRequiredLevel(nextCount)
    local goldCost = Num(RebornConfig.GetRequiredGold(nextCount), 0)
    local crystalCost = Num(RebornConfig.GetRequiredCrystal(nextCount), 0)
    local oldLevel = RebornSystem.GetLevel(pet)

    if wantKeep and GetItemCount(owner, RebornConfig.ITEM_KEEP_LEVEL) < 1 then
        return false, RebornConfig.ERR.KEEP
    end

    local goldBefore = ReadNumber(owner, RebornConfig.GOLD_ATTR, 0)
    local keepUsed = wantKeep
    local newLevel = keepUsed and math.max(1, math.floor(requiredLevel * RebornConfig.KEEP_LEVEL_RATIO)) or 1
    local paid, finalCharm, progressOwner = ResetAndPay(pet, owner, oldLevel, newLevel, goldBefore, goldCost, crystalCost, keepUsed)
    if not paid then
        return false, finalCharm
    end
    PetPersist.Set(pet, RebornConfig.PERSIST_KEY, nextCount)
    -- 仅在成功后更新本会话已有的 Phase2 元数据；存档行由 ControllerExitGame 统一投影。
    local meta = progressOwner and progressOwner._PetRuntimeMeta and progressOwner._PetRuntimeMeta[pet]
    if type(meta) == "table" then meta.RebirthLevel = nextCount end

    local info = {
        Count = nextCount,
        Level = newLevel,
        OldLevel = oldLevel,
        GoldSpent = goldCost,
        CrystalSpent = crystalCost,
        KeepLevelTalisman = keepUsed,
        Charm = finalCharm,
        GoldMultiplier = RebornSystem.GetMultiplier(pet, "Gold"),
        ExpMultiplier = RebornSystem.GetMultiplier(pet, "Exp"),
        CPMultiplier = RebornSystem.GetMultiplier(pet, "CP"),
        NextUnlock = RebornConfig.GetUnlockText(nextCount + 1) or "",
    }
    ugcprint(LOG_PREFIX .. funcName .. "】关键数据: Pet=" .. tostring(pet)
        .. ", OldLevel=" .. tostring(oldLevel)
        .. ", NewLevel=" .. tostring(newLevel)
        .. ", Count=" .. tostring(nextCount)
        .. ", GoldSpent=" .. tostring(goldCost)
        .. ", CrystalSpent=" .. tostring(crystalCost)
        .. ", KeepTalisman=" .. tostring(keepUsed)
        .. ", GoldMul=" .. tostring(info.GoldMultiplier))
    return true, nil, info
end

-- ==================== 10 万级老宠一键跃迁 ====================

--- 10 万级老宠一键跃迁（仅服务端）
--- 规则（策划 11 页 B7）：按累计等级循环跳到能到的最高转；免转生晶石；金币减免 80%；
--- 剩余等级保留为该转当前等级。
--- @param pet userdata 宠物 Actor
--- @return boolean ok
--- @return string|nil err
--- @return table|nil info { Count, Level, TurnsTaken, GoldSpent }
function RebornSystem.BatchRebirth(pet)
    if not BATCH_CONFIRMED then return false, RebornConfig.ERR.INTERNAL end
    local funcName = "BatchRebirth"
    local serverFlag = IsServerContext()
    if serverFlag == false then
        ugcprint(LOG_PREFIX .. funcName .. "】拒绝: 非服务端调用, Pet=" .. tostring(pet))
        return false, RebornConfig.ERR.CLIENT
    end
    if pet == nil then
        return false, RebornConfig.ERR.PET
    end
    local owner = GetOwner(pet)
    if owner == nil then
        return false, RebornConfig.ERR.OWNER
    end

    local count = RebornSystem.GetRebornCount(pet)
    if count >= RebornConfig.MAX_TIMES then
        return false, RebornConfig.ERR.MAX
    end

    local oldLevel = RebornSystem.GetLevel(pet)
    local remaining = oldLevel
    local goldBefore = ReadNumber(owner, RebornConfig.GOLD_ATTR, 0)
    local goldSpent = 0
    local turnsTaken = 0

    while count < RebornConfig.MAX_TIMES do
        local nextCount = count + 1
        local requiredLevel = RebornConfig.GetRequiredLevel(nextCount)
        if requiredLevel == nil or remaining < requiredLevel then
            break
        end
        local goldCost = math.floor(Num(RebornConfig.GetRequiredGold(nextCount), 0) * RebornConfig.BATCH_GOLD_RATE + 0.5)
        if goldBefore - goldSpent < goldCost then
            break
        end
        remaining = remaining - requiredLevel
        goldSpent = goldSpent + goldCost
        count = nextCount
        turnsTaken = turnsTaken + 1
    end

    if turnsTaken == 0 then
        -- 一转都跃迁不了：区分「等级不够」与「金币不够」，便于界面给准确提示
        local nextCount = count + 1
        local needLevel = Num(RebornConfig.GetRequiredLevel(nextCount), 0)
        local needGold = math.floor(Num(RebornConfig.GetRequiredGold(nextCount), 0) * RebornConfig.BATCH_GOLD_RATE + 0.5)
        local reason = RebornConfig.ERR.LEVEL
        if remaining >= needLevel and goldBefore < needGold then
            reason = RebornConfig.ERR.GOLD
        end
        ugcprint(LOG_PREFIX .. funcName .. "】拒绝: 无任何可跃迁转数, Pet=" .. tostring(pet)
            .. ", Level=" .. tostring(oldLevel) .. ", Count=" .. tostring(count) .. ", Err=" .. tostring(reason))
        return false, reason
    end

    local newLevel = math.max(1, math.floor(remaining))
    local paid, finalCharm = ResetAndPay(pet, owner, oldLevel, newLevel, goldBefore, goldSpent, 0, false)
    if not paid then
        return false, finalCharm
    end
    PetPersist.Set(pet, RebornConfig.PERSIST_KEY, count)

    local info = {
        Count = count,
        Level = newLevel,
        OldLevel = oldLevel,
        TurnsTaken = turnsTaken,
        GoldSpent = goldSpent,
        CrystalSpent = 0,
        Charm = finalCharm,
        GoldMultiplier = RebornSystem.GetMultiplier(pet, "Gold"),
        ExpMultiplier = RebornSystem.GetMultiplier(pet, "Exp"),
        CPMultiplier = RebornSystem.GetMultiplier(pet, "CP"),
    }
    ugcprint(LOG_PREFIX .. funcName .. "】关键数据: Pet=" .. tostring(pet)
        .. ", OldLevel=" .. tostring(oldLevel)
        .. ", Turns=" .. tostring(turnsTaken)
        .. ", Count=" .. tostring(count)
        .. ", RemainingLevel=" .. tostring(newLevel)
        .. ", GoldSpent=" .. tostring(goldSpent))
    return true, nil, info
end

-- ==================== 功能接入：RPC / 次数同步 / 结果回推 ====================
-- 约定：CF_KHDRPC / CF_FWDRPC 声明冷启动白名单；本模块只兼容缺失的普通转生键。
-- 分发实现：UGCPlayerController:KHDRPC_Call -> CF_KHDRPC(funcName, self, ...) -> t[funcName](self, ...)
--          服务端 -> UnrealNetwork.CallUnrealRPC(pc, pc, "FWDRPC_Call", name, ...) -> t[name](pc, ...)

RebornSystem.SERVER_RPC_REBORN = "ServerRPC_Reborn"
RebornSystem.SERVER_RPC_BATCH = "ServerRPC_BatchRebirth"
RebornSystem.SERVER_RPC_QUERY = "ServerRPC_QueryReborn"
RebornSystem.CLIENT_RPC_RESULT = "ClientRebornResult"

RebornSystem.RESULT_QUERY = 0 -- 仅同步状态
RebornSystem.RESULT_OK = 1    -- 转生成功
RebornSystem.RESULT_FAIL = 2  -- 转生失败

local RPC_INSTALLED = false

-- 结果监听器：{ Fn, Owner }
-- 不走 UGCEventSystem：它的 SendEvent 用 xpcall(f, handler, ...) 透传参数，
-- 而 xpcall 带额外参数是 Lua 5.2+ 才有的语义（本地 5.1 实测参数会被静默吃掉），
-- 这里用直连回调，任何版本都稳定，且回调里可以安全解绑。
local ResultListeners = {}
RebornSystem.LastResult = nil -- 最近一次结果快照（{Pet,Code,ErrorText,Count,Level}）

--- 注册转生结果监听
--- @param fn function(owner, pet, code, errText, count, level)
--- @param owner any 监听者（界面传 widget；同 fn + 同 owner 视为同一条）
--- @return boolean
function RebornSystem.AddResultListener(fn, owner)
    if type(fn) ~= "function" then
        return false
    end
    for i = 1, #ResultListeners do
        local item = ResultListeners[i]
        if item.Fn == fn and item.Owner == owner then
            return true
        end
    end
    ResultListeners[#ResultListeners + 1] = { Fn = fn, Owner = owner }
    return true
end

--- 注销转生结果监听
--- @param fn function
--- @param owner any
function RebornSystem.RemoveResultListener(fn, owner)
    for i = #ResultListeners, 1, -1 do
        local item = ResultListeners[i]
        if item.Fn == fn and item.Owner == owner then
            table.remove(ResultListeners, i)
        end
    end
end

--- 广播结果（倒序遍历，允许回调内解绑自己）
local function DispatchResult(pet, code, errText, count, level)
    RebornSystem.LastResult = {
        Pet = pet, Code = code, ErrorText = errText or "", Count = count or 0, Level = level or 0,
    }
    for i = #ResultListeners, 1, -1 do
        local item = ResultListeners[i]
        pcall(item.Fn, item.Owner, pet, code, errText or "", count or 0, level or 0)
    end
end

--- 宠物是否属于该玩家控制器（防客户端提交别人的宠物）
--- @param pc userdata 玩家控制器
--- @param pet userdata 宠物 Actor
--- @return boolean
local function IsOwnedByController(pc, pet)
    if pc == nil or pet == nil then
        return false
    end
    local function MatchEntry(entry)
        if entry == pet then
            return true
        end
        if type(entry) == "table" then
            local ok, actor = pcall(function()
                return entry.Actor or entry.PetActor
            end)
            if ok and actor == pet then
                return true
            end
        end
        return false
    end

    local okArr, petArr = pcall(function()
        return pc.PetDataArr
    end)
    if okArr and type(petArr) == "table" then
        for i = 1, #petArr do
            if MatchEntry(petArr[i]) then
                return true
            end
        end
    end

    local okWare, warehouse = pcall(function()
        return pc.WarehouseData
    end)
    if okWare and type(warehouse) == "table" then
        for i = 1, #warehouse do
            if MatchEntry(warehouse[i]) then
                return true
            end
        end
    end

    -- 兜底：宠物主人 == 控制器当前 Pawn
    if UGCGameSystem ~= nil and UGCGameSystem.GetPlayerPawnByPlayerController ~= nil then
        local okPawn, pawn = pcall(UGCGameSystem.GetPlayerPawnByPlayerController, pc)
        if okPawn and pawn ~= nil then
            local owner = GetOwner(pet)
            if owner ~= nil and owner == pawn then
                return true
            end
        end
    end
    return false
end

--- 服务端 -> 客户端回推一次转生结果/状态
--- @param pc userdata 玩家控制器
--- @param pet userdata|nil 宠物 Actor
--- @param code number RESULT_OK / RESULT_FAIL / RESULT_QUERY
--- @param errText string 失败文案（成功传空串）
--- @param count number 当前转生次数
--- @param level number 当前等级
--- @return boolean 是否已发出
function RebornSystem.PushResult(pc, pet, code, errText, count, level)
    if pc == nil or UnrealNetwork == nil then
        return false
    end
    local ok = pcall(function()
        UnrealNetwork.CallUnrealRPC(pc, pc, "FWDRPC_Call", RebornSystem.CLIENT_RPC_RESULT,
            pet, tonumber(code) or RebornSystem.RESULT_FAIL, tostring(errText or ""),
            math.floor(tonumber(count) or 0), math.floor(tonumber(level) or 0))
    end)
    return ok and true or false
end

-- 发起请求的控制器、当前 Pawn、注册的权威 Actor 三者必须完全一致；数组残留项不算所有权。
local function ValidTarget(pc,pet)
    if not pc or not pet or IsServerContext() ~= true then return false end
    local ok,owned = pcall(function()
        if pc:HasAuthority() ~= true or pc._PlayerArchiveLoaded ~= true or pc._ArchiveExitStarted then return false end
        if not UGCObjectUtility.IsObjectValid(pet) then return false end
        local pawn = GetOwner(pet)
        if not pawn or UGCGameSystem.GetPlayerControllerByPlayerPawn(pawn) ~= pc then return false end
        if UGCGameSystem.GetPlayerPawnByPlayerController and UGCGameSystem.GetPlayerPawnByPlayerController(pc) ~= pawn then return false end
        local xp = require("Script.gamemode.ExpLevelUp")
        return xp.IsRegistered(pc,pet) == true
    end)
    return ok and owned == true
end

local InFlight = setmetatable({}, {__mode="k"})

local function HasTrustedSession(pc, pet)
    local ok, trusted = pcall(function()
        if pc._PlayerArchiveTrusted ~= true or pc._ArchiveBootstrapUnverified == true then return false end
        if type(pc._LoadedPetDataSnapshot) ~= "table" or not pc.PetDataStrct then return false end
        local xp = require("Script.gamemode.ExpLevelUp")
        local token = xp.GetSessionToken(pc)
        local matched = false
        for _,entry in ipairs(xp.GetProgressEntries(pc) or {}) do
            if entry.Actor == pet then
                if matched or not entry.Record or entry.Record.PetActor ~= pet then return false end
                local slot = entry.Slot and pc.PetDataStrct[entry.Slot]
                if not slot or slot.PetActor ~= pet then return false end
                matched = true
            end
        end
        if not matched then return false end
        local uid = UGCGameSystem.GetUIDByPlayerController(pc)
        return token ~= nil and token == pc._PlayerArchiveTrustedToken and uid ~= nil
            and tostring(uid) == tostring(pc._PlayerArchiveTrustedUID)
    end)
    return ok and trusted == true
end

--- 只接受与发起确认时转生次数一致的请求，重放、重复提交和过期请求不扣费。
function RebornSystem.ServerRPC_Reborn(pc, pet, useKeepTalisman, expected)
    local funcName = "ServerRPC_Reborn"
    if not ValidTarget(pc,pet) or InFlight[pet] then return false end
    local current = RebornSystem.GetRebornCount(pet)
    if type(useKeepTalisman) ~= "boolean" or type(expected) ~= "number" or expected ~= current
        or not HasTrustedSession(pc, pet) or not PetPersist.CanMutate(pet) then
        RebornSystem.PushResult(pc,pet,RebornSystem.RESULT_FAIL,"请刷新并重新确认转生",current,RebornSystem.GetLevel(pet))
        return false
    end
    InFlight[pet] = true
    local called, ok, err, info = pcall(RebornSystem.DoReborn, pet, useKeepTalisman)
    InFlight[pet] = nil
    if not called then
        ugcprint(LOG_PREFIX .. "ServerRPC_Reborn】异常，停止重复提交并请求核对")
        ok, err = false, RebornConfig.ERR.INTERNAL
    end
    if ok then
        -- 推荐失败不能打断已提交转生的结果回包。
        local sent, reason = pcall(function()
            require("Script.Common.PetShopRecommendation").Push(pc, {
                Kind = "Rebirth", Previous = current,
                Current = info and info.Count or RebornSystem.GetRebornCount(pet), Committed = true,
            })
        end)
        if not sent then ugcprint(LOG_PREFIX .. funcName .. "】商城推荐失败: " .. tostring(reason)) end
        RebornSystem.PushResult(pc, pet, RebornSystem.RESULT_OK, "",
            info and info.Count or RebornSystem.GetRebornCount(pet),
            info and info.Level or RebornSystem.GetLevel(pet))
    else
        RebornSystem.PushResult(pc, pet, RebornSystem.RESULT_FAIL, RebornConfig.GetErrorText(err),
            RebornSystem.GetRebornCount(pet), RebornSystem.GetLevel(pet))
    end
    ugcprint(LOG_PREFIX .. funcName .. "】出口: Ok=" .. tostring(ok) .. ", Err=" .. tostring(err))
end

--- 服务端 RPC：10 万级老宠一键跃迁
--- @param pc userdata 玩家控制器
--- @param pet userdata 宠物 Actor
function RebornSystem.ServerRPC_BatchRebirth(pc, pet)
    if not BATCH_CONFIRMED then return false end
    local funcName = "ServerRPC_BatchRebirth"
    if IsServerContext() == false then
        return
    end
    if pet == nil then
        RebornSystem.PushResult(pc, nil, RebornSystem.RESULT_FAIL, "宠物不存在", 0, 0)
        return
    end
    if not IsOwnedByController(pc, pet) then
        ugcprint(LOG_PREFIX .. funcName .. "】拒绝: 目标宠物不属于该玩家, Pet=" .. tostring(pet))
        RebornSystem.PushResult(pc, pet, RebornSystem.RESULT_FAIL, "只能给自己的宠物跃迁",
            RebornSystem.GetRebornCount(pet), RebornSystem.GetLevel(pet))
        return
    end
    local beforeShopReborn=RebornSystem.GetRebornCount(pet) -- 批量转生只触发一次
    local ok, err, info = RebornSystem.BatchRebirth(pet)
    if ok then
        -- 推荐失败不能打断已提交转生的结果回包。
        local sent, reason = pcall(function()
            require("Script.Common.PetShopRecommendation").Push(pc, {
                Kind = "Rebirth", Previous = beforeShopReborn,
                Current = info and info.Count or RebornSystem.GetRebornCount(pet), Committed = true,
            })
        end)
        if not sent then ugcprint(LOG_PREFIX .. funcName .. "】商城推荐失败: " .. tostring(reason)) end
        RebornSystem.PushResult(pc, pet, RebornSystem.RESULT_OK, "",
            info and info.Count or RebornSystem.GetRebornCount(pet),
            info and info.Level or RebornSystem.GetLevel(pet))
    else
        RebornSystem.PushResult(pc, pet, RebornSystem.RESULT_FAIL, RebornConfig.GetErrorText(err),
            RebornSystem.GetRebornCount(pet), RebornSystem.GetLevel(pet))
    end
    ugcprint(LOG_PREFIX .. funcName .. "】出口: Ok=" .. tostring(ok) .. ", Err=" .. tostring(err))
end

--- 服务端 RPC：只查状态（客户端打开界面时先同步一次真实转生次数）
--- @param pc userdata 玩家控制器
--- @param pet userdata 宠物 Actor
function RebornSystem.ServerRPC_QueryReborn(pc, pet)
    if IsServerContext() == false then
        return
    end
    if not ValidTarget(pc, pet) then return end
    RebornSystem.PushResult(pc, pet, RebornSystem.RESULT_QUERY, "",
        RebornSystem.GetRebornCount(pet), RebornSystem.GetLevel(pet))
end

--- 客户端 RPC：接收转生结果 / 状态同步（服务端 -> 客户端）
--- @param pc userdata 玩家控制器
--- @param pet userdata|nil 宠物 Actor
--- @param code number 结果码
--- @param errText string 失败文案
--- @param count number 转生次数（服务端权威值）
--- @param level number 等级（服务端权威值）
function RebornSystem.ClientRebornResult(pc, pet, code, errText, count, level)
    local funcName = "ClientRebornResult"
    local resultCode = tonumber(code) or RebornSystem.RESULT_FAIL
    local safeCount = math.floor(tonumber(count) or 0)

    -- 客户端把权威次数写进 PetPersist 内存缓存，界面/倍率展示即以它为准
    if pet ~= nil and safeCount >= 0 and safeCount <= RebornConfig.MAX_TIMES then
        if safeCount < RebornSystem.GetRebornCount(pet) then return end
        PetPersist.Set(pet, RebornConfig.PERSIST_KEY, safeCount)
    else
        return
    end

    -- 事件广播（界面自己订阅刷新）
    DispatchResult(pet, resultCode, tostring(errText or ""), safeCount, tonumber(level) or 0)

    -- 失败/成功都给一次飘字提示
    if resultCode ~= RebornSystem.RESULT_QUERY and pc ~= nil then
        local tipText = nil
        if resultCode == RebornSystem.RESULT_OK then
            tipText = "转生成功，当前第 " .. tostring(safeCount) .. " 转"
        else
            tipText = tostring(errText or "")
        end
        if tipText ~= nil and tipText ~= "" then
            local okF, CF_FWDRPC = pcall(require, "Script.Blueprint.CF_FWDRPC")
            if okF and type(CF_FWDRPC) == "table" and type(CF_FWDRPC.ClientShowTiShi) == "function" then
                pcall(CF_FWDRPC.ClientShowTiShi, pc, tipText)
            end
        end
    end
    ugcprint(LOG_PREFIX .. funcName .. "】数据: Code=" .. tostring(resultCode)
        .. ", Count=" .. tostring(safeCount) .. ", Level=" .. tostring(level) .. ", Tip=" .. tostring(errText))
end

--- 把服务端处理器补进 CF_KHDRPC / CF_FWDRPC 派发表（只加键，不改文件；幂等）
--- @param soft boolean|nil true 表示「只在两个模块已经加载时才挂」（加载期零风险用），false/nil 走 require
--- @return boolean 是否全部就绪
function RebornSystem.InstallRPC(soft)
    if RPC_INSTALLED then
        return true
    end
    local okH, CF_KHDRPC
    local okF, CF_FWDRPC
    if soft == true then
        -- 加载期：如果这两个模块还没被谁 require 过，就不主动拉起来（避免启动顺序风险）
        CF_KHDRPC = package.loaded["Script.Blueprint.CF_KHDRPC"]
        CF_FWDRPC = package.loaded["Script.Blueprint.CF_FWDRPC"]
        okH = CF_KHDRPC ~= nil
        okF = CF_FWDRPC ~= nil
    else
        okH, CF_KHDRPC = pcall(require, "Script.Blueprint.CF_KHDRPC")
        okF, CF_FWDRPC = pcall(require, "Script.Blueprint.CF_FWDRPC")
    end
    if okH and type(CF_KHDRPC) == "table" then
        if CF_KHDRPC[RebornSystem.SERVER_RPC_REBORN] == nil then
            CF_KHDRPC[RebornSystem.SERVER_RPC_REBORN] = RebornSystem.ServerRPC_Reborn
        end
        if CF_KHDRPC[RebornSystem.SERVER_RPC_QUERY] == nil then
            CF_KHDRPC[RebornSystem.SERVER_RPC_QUERY] = RebornSystem.ServerRPC_QueryReborn
        end
    end
    if okF and type(CF_FWDRPC) == "table" then
        if CF_FWDRPC[RebornSystem.CLIENT_RPC_RESULT] == nil then
            CF_FWDRPC[RebornSystem.CLIENT_RPC_RESULT] = RebornSystem.ClientRebornResult
        end
    end

    RPC_INSTALLED = (okH and okF and type(CF_KHDRPC) == "table" and type(CF_FWDRPC) == "table"
        and type(CF_KHDRPC[RebornSystem.SERVER_RPC_REBORN]) == "function"
        and type(CF_KHDRPC[RebornSystem.SERVER_RPC_QUERY]) == "function"
        and type(CF_FWDRPC[RebornSystem.CLIENT_RPC_RESULT]) == "function")
    if not RPC_INSTALLED then
        ugcprint(LOG_PREFIX .. "InstallRPC】警告: RPC 分发表未就绪，稍后由升级钩子/界面打开时重试, KHDRPC="
            .. tostring(okH) .. ", FWDRPC=" .. tostring(okF))
    else
        ugcprint(LOG_PREFIX .. "InstallRPC】完成: 已注册 ServerRPC_Reborn / ServerRPC_QueryReborn / ClientRebornResult")
    end
    return RPC_INSTALLED
end

--- 客户端：请求服务端同步一次该宠物的真实转生次数（界面打开时调）
--- @param pc userdata 玩家控制器
--- @param pet userdata 宠物 Actor
--- @return boolean 是否已发出
function RebornSystem.RequestQuery(pc, pet)
    if pc == nil or pet == nil or UnrealNetwork == nil then
        return false
    end
    RebornSystem.InstallRPC()
    local ok = pcall(function()
        UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", RebornSystem.SERVER_RPC_QUERY, pet)
    end)
    return ok and true or false
end

--- 客户端：请求执行一次转生
--- @param pc userdata 玩家控制器
--- @param pet userdata 宠物 Actor
--- @param useKeepTalisman boolean|nil 是否使用保级符
--- @return boolean 是否已发出
function RebornSystem.RequestReborn(pc, pet, useKeepTalisman)
    if pc == nil or pet == nil or UnrealNetwork == nil then
        return false
    end
    RebornSystem.InstallRPC()
    local ok = pcall(function()
        UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", RebornSystem.SERVER_RPC_REBORN, pet, useKeepTalisman == true, RebornSystem.GetRebornCount(pet))
    end)
    return ok and true or false
end

--- 客户端：请求一键跃迁
--- @param pc userdata 玩家控制器
--- @param pet userdata 宠物 Actor
--- @return boolean 是否已发出
function RebornSystem.RequestBatchRebirth(pc, pet)
    if not BATCH_CONFIRMED then return false end
    if pc == nil or pet == nil or UnrealNetwork == nil then
        return false
    end
    RebornSystem.InstallRPC()
    local ok = pcall(function()
        UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", RebornSystem.SERVER_RPC_BATCH, pet)
    end)
    return ok and true or false
end

-- ==================== 与 BonusPool / 升级钩子对接 ====================

--- 把转生倍率注册进 BonusPool 转生乘区（幂等）
--- @return boolean
function RebornSystem.RegisterPool()
    if POOL_REGISTERED then
        return true
    end
    local ok, BonusPool = pcall(require, "Script.Common.Utils.BonusPool")
    if not ok or type(BonusPool) ~= "table" or type(BonusPool.SetRebornProvider) ~= "function" then
        ugcprint(LOG_PREFIX .. "RegisterPool】错误: BonusPool 不可用，转生乘区未注册")
        return false
    end
    BonusPool.SetRebornProvider(function(pet, category)
        return RebornSystem.GetMultiplier(pet, category)
    end)
    POOL_REGISTERED = true
    ugcprint(LOG_PREFIX .. "RegisterPool】完成: 转生独立乘区已接入 BonusPool")
    return true
end

--- 把转生倍率接进 PetProgressionCalc 的跨期钩子（幂等）
--- PetProgressionCalc.GetPetPools 会调 GetPetRebirthMultipliers(pc, info)：
---   goldMul / expMul -> ComputeFinalWorkReward（打工收益）
---   cpMul            -> ComputeFinalCP（玩家战力，按拥有宠物取平均）
---   workTimeReduce   -> GetWorkDuration（本文件暂不提供，见文档 16 转「全区打工耗时 -0.3s」未接）
--- 注：BonusPool.ApplyGold / ApplyExp 目前全工程无调用点，这里不会把金币/经验算两遍。
--- @return boolean
function RebornSystem.RegisterProgressionHook()
    if PROGRESSION_HOOKED then
        return true
    end
    local ok, PetProgressionCalc = pcall(require, "Script.Common.Utils.PetProgressionCalc")
    if not ok or type(PetProgressionCalc) ~= "table"
        or type(PetProgressionCalc.RegisterHook) ~= "function" then
        ugcprint(LOG_PREFIX .. "RegisterProgressionHook】错误: PetProgressionCalc 不可用，转生倍率未接入战力/收益")
        return false
    end
    -- PetProgressionCalc 直接调这个钩子、没有 pcall 包一层，所以这里必须自己兜住异常，
    -- 否则一次读档异常会把「战力/打工收益」整条链打断。
    local function resolve(_, info)
        local pet = nil
        local count = 0
        if type(info) == "table" then
            pet = info.actorRef
            if pet == nil then
                count = Num(info.RebirthLevel, 0)
            end
        else
            pet = info
        end
        if pet ~= nil then
            count = RebornSystem.GetRebornCount(pet)
        end
        if count <= 0 then
            return { goldMul = 1.0, expMul = 1.0, cpMul = 1.0, workTimeReduce = 0 }
        end
        return {
            goldMul = MultiplierByCount(count, "Gold"),
            expMul = MultiplierByCount(count, "Exp"),
            cpMul = MultiplierByCount(count, "CP"),
            workTimeReduce = 0,
        }
    end
    PetProgressionCalc.RegisterHook("GetPetRebirthMultipliers", function(pc, info)
        local okCall, result = pcall(resolve, pc, info)
        if not okCall or type(result) ~= "table" then
            return { goldMul = 1.0, expMul = 1.0, cpMul = 1.0, workTimeReduce = 0 }
        end
        return result
    end)
    PROGRESSION_HOOKED = true
    ugcprint(LOG_PREFIX .. "RegisterProgressionHook】完成: 转生倍率已接入打工收益与玩家战力")
    return true
end

--- 升级钩子（ExpLevelUp 调用）：补注册乘区与 RPC（防止首次加载环境未就绪时没挂上）
--- @param pet userdata 宠物 Actor
--- @param oldLevel number 升级前等级
--- @param newLevel number 升级后等级
--- @return boolean
function RebornSystem.OnLevelUp(pet, oldLevel, newLevel)
    if not POOL_REGISTERED then
        RebornSystem.RegisterPool()
    end
    if not PROGRESSION_HOOKED then
        RebornSystem.RegisterProgressionHook()
    end
    if not RPC_INSTALLED then
        RebornSystem.InstallRPC()
    end
    return true
end

-- 模块一被加载就接入：转生乘区 + RPC 派发表（只补键，不动别人的文件）
-- 顶层只碰纯 Lua 表，不做引擎调用；RPC 走 soft 模式（两个分发表已被别人加载时才挂），
-- 未挂上的由 OnLevelUp / 界面打开 / 请求入口再做一次全量安装。
pcall(RebornSystem.RegisterPool)
pcall(RebornSystem.RegisterProgressionHook)
pcall(RebornSystem.InstallRPC, true)

return RebornSystem
