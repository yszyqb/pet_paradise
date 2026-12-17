-- RebornSystem.lua - 【A 组·转生】逻辑（v5 策划 11 页）
-- 必须提供：
--   RebornSystem.GetRebornCount(pet)            -> number
--   RebornSystem.GetRequiredLevel(count)        -> number
--   RebornSystem.CanReborn(pet)                 -> ok,err
--   RebornSystem.DoReborn(pet)                  -- 仅服务端；扣除本次所需等级，保级符减免扣级量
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
    if n == nil or n ~= n or n == math.huge or n == -math.huge then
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

-- 晶石是服务端 WorkMaterials，不可在客户端构建一份默认账本。
local function ChangeCrystal(owner, delta)
    if not owner or not UGCGameSystem or not UGCGameSystem.IsServer then return false, 0 end
    local ok, changed, amount = pcall(function()
        if UGCGameSystem.IsServer() ~= true then return false, 0 end
        local pc = UGCGameSystem.GetPlayerControllerByPlayerPawn(owner)
        if not pc or pc._PlayerArchiveLoaded ~= true or type(pc._Phase2State) ~= "table" then return false, 0 end
        return require("Script.Common.Utils.Phase2ArchiveHelper").ChangeWorkMaterial(pc, RebornConfig.ITEM_CRYSTAL, delta)
    end)
    if not ok or changed ~= true or Num(amount, nil) == nil then return false, 0 end
    return true, amount
end

--- 读背包道具数量
local function GetItemCount(owner, itemId)
    if owner and itemId == RebornConfig.ITEM_CRYSTAL then
        local known, count = ChangeCrystal(owner, 0)
        if known then return count end
        return nil
    end
    if owner == nil or itemId == nil or UGCBackpackSystemV2 == nil then
        return 0
    end
    local ok, count = pcall(UGCBackpackSystemV2.GetItemCountV2, owner, itemId)
    if not ok or count == nil then
        return 0
    end
    return math.floor(Num(count, 0))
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

-- 与词条共用已存在的玩家舍入差额，不能把 float 属性直接当精确金币。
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

local function GoldState(owner)
    local raw = ReadNumber(owner, RebornConfig.GOLD_ATTR, nil)
    if not raw or raw < 0 then return nil end
    if IsServerContext() ~= true then return { raw = raw, balance = raw } end
    local ok, bill = pcall(function()
        local pc = UGCGameSystem.GetPlayerControllerByPlayerPawn(owner)
        local uid = pc and UGCGameSystem.GetUIDByPlayerController(pc)
        if not uid then return nil end
        local archive = require("Script.gamemode.PlayerExitGame")
        local cache = archive.GetCachedPlayerAttributes(uid)
        local previous = cache and cache.EntryGoldResidual
        local residual = previous == nil and 0 or Num(previous, nil)
        if not residual then return nil end
        return { raw = raw, balance = raw - residual, residual = residual,
            archive = archive, uid = uid, previous = previous }
    end)
    if ok then return bill end
end

local function SetResidual(bill, value)
    local ok, verified = pcall(function()
        local archive, uid = bill.archive, bill.uid
        if not archive.SetCachedPlayerAttribute(uid, "EntryGoldResidual", value) then return false end
        local row = archive.GetCachedPlayerAttributes(uid)
        return row and row.EntryGoldResidual == value
    end)
    return ok and verified == true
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
    local bill = GoldState(owner)
    local gold = bill and bill.balance or 0
    if gold < Num(RebornConfig.GetRequiredGold(nextCount), 0) then
        return false, RebornConfig.ERR.GOLD
    end
    local need = Num(RebornConfig.GetRequiredCrystal(nextCount), 0)
    local crystals = GetItemCount(owner, RebornConfig.ITEM_CRYSTAL)
    if need > 0 and crystals == nil then return false, RebornConfig.ERR.INTERNAL end
    if need > 0 and crystals < need then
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

-- 先冻结全量存档及支出，平台回读一致后才投影；保级符的绝对剩余量由统一事务处理。
local function CommitRebirth(pet, owner, oldLevel, newLevel, goldCost, crystalCost, keep, targetCount, onApplied)
    local ready, ctx = pcall(PrepareReset, owner, pet, oldLevel)
    if not ready or not ctx then return false, RebornConfig.ERR.INTERNAL end

    local bill = GoldState(owner)
    if not bill or not bill.archive or bill.balance < goldCost then return false, RebornConfig.ERR.GOLD end
    local oldCount = RebornSystem.GetRebornCount(pet)
    if oldCount >= targetCount then return false, RebornConfig.ERR.INTERNAL end
    local crystalBefore
    if crystalCost > 0 then
        local known, balance = ChangeCrystal(owner, 0)
        if not known then return false, RebornConfig.ERR.INTERNAL end
        if balance < crystalCost then return false, RebornConfig.ERR.CRYSTAL end
        crystalBefore = balance
    end
    local crystalAfter = crystalBefore and crystalBefore - crystalCost
    local previous = ctx.previous
    local levelPlan = {
        Slot = previous.Slot, Level = newLevel, Experience = 0,
        ExpMax = ctx.xp.GetRequiredExp(newLevel),
        CharmValue = math.max(previous.CharmValue, RebornSystem.GetRebirthMinCharm(pet, oldLevel)),
    }
    local exactGold = bill.balance - goldCost
    local goldAfter = goldCost == 0 and bill.raw or ProjectGold(exactGold)
    local residualAfter = goldAfter - exactGold
    local maxLevel = math.max(oldLevel, PetPersist.GetMaxLevel(pet))
    -- RegistrationOrder 在当前会话内唯一，不以名称、种类或客户端请求 ID 标识宠物。
    local identity = ctx.entry.RegistrationOrder
    if identity == nil then return false, RebornConfig.ERR.INTERNAL end
    local operationID = ("Rebirth:%s:%s:%d"):format(tostring(ctx.token), tostring(identity), targetCount)
    local transactions = require("Script.Common.Utils.PetActionTransaction")
    local function build(payload)
        local origin = ctx.entry.OriginIndex
        local row = origin and type(payload.PetData) == "table" and payload.PetData[origin]
        if ctx.entry.Actor ~= pet or ctx.xp.GetSessionToken(ctx.pc) ~= ctx.token
            or type(row) ~= "table" or row.Level ~= oldLevel or row.Experience ~= previous.Experience
            or PetPersist.ReadRebirth(row) ~= oldCount or not PetPersist.CanMutate(pet)
            or (row.PetExtra ~= nil and type(row.PetExtra) ~= "table")
            or type(payload.PlayerAttributes) ~= "table" then return false, "rebirth_source_changed" end

        local currentBill = GoldState(owner)
        if not currentBill or currentBill.uid ~= bill.uid or currentBill.raw ~= bill.raw
            or currentBill.previous ~= bill.previous then return false, "rebirth_gold_changed" end
        if crystalBefore then
            local key = tostring(RebornConfig.ITEM_CRYSTAL)
            local wallet = payload.WorkMaterials
            if type(wallet) ~= "table" or wallet[RebornConfig.ITEM_CRYSTAL] ~= nil
                or tonumber(wallet[key]) ~= crystalBefore then return false, "rebirth_crystal_changed" end
            wallet[key] = crystalAfter
        end

        local extra = row.PetExtra or {}
        maxLevel = math.max(maxLevel, Num(extra[PetPersist.MAX_LEVEL_FIELD], 0))
        extra[PetPersist.MAX_LEVEL_FIELD] = maxLevel
        extra[RebornConfig.PERSIST_KEY] = targetCount
        row.PetExtra = extra
        row.RebirthLevel, row.Level, row.Experience = targetCount, levelPlan.Level, levelPlan.Experience
        row.EXPMax, row.CharmValue = levelPlan.ExpMax, levelPlan.CharmValue
        payload.PlayerAttributes.Gold = goldAfter
        payload.PlayerAttributes.EntryGoldResidual = residualAfter
        return require("Script.Common.Utils.TitleSystem").StagePetAchievements(payload, targetCount, nil, nil)
    end
    local function apply()
        -- 只接受投影前值或同一冻结交易的目标值；重试只补还未完成的绝对投影。
        if ctx.entry.Actor ~= pet or ctx.xp.GetSessionToken(ctx.pc) ~= ctx.token
            or UGCGameSystem.GetPlayerPawnByPlayerController(ctx.pc) ~= owner
            or not PetPersist.CanMutate(pet) then return false end
        local current = GoldState(owner)
        if not current or current.uid ~= bill.uid
            or (current.raw ~= bill.raw and current.raw ~= goldAfter)
            or (current.previous ~= bill.previous and current.previous ~= residualAfter) then return false end
        local rb = RebornSystem.GetRebornCount(pet)
        local lv, exp, cap, found = ctx.xp.GetAuthoritativeValues(ctx.pc, nil, pet)
        if not found or (rb ~= oldCount and rb ~= targetCount) then return false end
        if not ((lv == previous.Level and exp == previous.Experience and cap == previous.ExpMax)
            or (lv == levelPlan.Level and exp == levelPlan.Experience and cap == levelPlan.ExpMax)) then
            return false
        end

        local crystalDelta
        if crystalBefore then
            local known, amount = ChangeCrystal(owner, 0)
            if not known or (amount ~= crystalBefore and amount ~= crystalAfter) then return false end
            crystalDelta = crystalAfter - amount
        end
        if current.raw ~= goldAfter then
            if not WriteNumber(owner, RebornConfig.GOLD_ATTR, goldAfter)
                or ReadNumber(owner, RebornConfig.GOLD_ATTR, nil) ~= goldAfter then return false end
        end
        if current.previous ~= residualAfter and not SetResidual(bill, residualAfter) then return false end
        if crystalDelta and crystalDelta ~= 0 then
            local changed, amount = ChangeCrystal(owner, crystalDelta)
            if not changed or amount ~= crystalAfter then return false end
        end
        if not ProjectReset(ctx, levelPlan) then return false end
        PetPersist.SetMaxLevel(pet, maxLevel)
        if PetPersist.GetMaxLevel(pet) < maxLevel then return false end
        if rb ~= targetCount and not PetPersist.Set(pet, RebornConfig.PERSIST_KEY, targetCount) then return false end
        if RebornSystem.GetRebornCount(pet) ~= targetCount then return false end
        local meta = ctx.pc._PetRuntimeMeta and ctx.pc._PetRuntimeMeta[pet]
        if type(meta) == "table" then meta.RebirthLevel = targetCount end
        return true
    end
    local info = {
        Count = targetCount, Level = newLevel, OldLevel = oldLevel,
        GoldSpent = goldCost, CrystalSpent = crystalCost, KeepLevelTalisman = keep,
        Charm = levelPlan.CharmValue, GoldMultiplier = MultiplierByCount(targetCount, "Gold"),
        ExpMultiplier = MultiplierByCount(targetCount, "Exp"), CPMultiplier = MultiplierByCount(targetCount, "CP"),
        NextUnlock = RebornConfig.GetUnlockText(targetCount + 1) or "",
    }
    local function applied()
        pcall(function() require("Script.Common.Utils.PetEntrySystem").OnRebornChanged(pet) end)
        pcall(function() require("Script.Common.Utils.TitleSystem").RegisterPool(ctx.pc) end)
        pcall(function() ctx.pc:RefreshTotalCharmValue() end)
        pcall(function() ctx.pc:RefreshAllPetWorkRates() end)
        pcall(function() require("Script.Common.Utils.TaskCenterServer").RecordPetProgress(ctx.pc,"reborn",targetCount) end)
        pcall(function()
            require("Script.Common.PetShopRecommendation").Push(ctx.pc, {
                Kind = "Rebirth", Previous = oldCount, Current = targetCount, Committed = true,
            })
        end)
        if onApplied then onApplied(info) end
    end
    local costs = keep and {[RebornConfig.ITEM_KEEP_LEVEL] = 1} or {}
    local ok, reason = transactions.Run(ctx.pc, "Rebirth", operationID, costs, build, apply, ctx.token, applied)
    if ok then return true, nil, info end
    if reason == "Pending" then return false, RebornSystem.ERR_PENDING end
    ugcprint(LOG_PREFIX .. "CommitRebirth】未接纳存档操作: " .. tostring(reason))
    return false, RebornConfig.ERR.INTERNAL
end

--- 执行一次转生（仅服务端）
--- @param pet userdata 宠物 Actor
--- @param useKeepTalisman boolean|nil 是否使用转生保级符 8310085
--- @return boolean ok
--- @return string|nil err 错误码
--- @return table|nil info 成功后的一次转生结果
function RebornSystem.DoReborn(pet, useKeepTalisman, onApplied)
    local funcName = "DoReborn"
    local serverFlag = IsServerContext()
    if serverFlag ~= true then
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

    local newLevel = RebornConfig.GetLevelAfter(oldLevel, requiredLevel, wantKeep)
    return CommitRebirth(pet, owner, oldLevel, newLevel, goldCost, crystalCost, wantKeep, nextCount, onApplied)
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
    local paid, err, result = CommitRebirth(pet, owner, oldLevel, newLevel, goldSpent, 0, false, count)
    if not paid then
        return false, err
    end

    local info = {
        Count = count,
        Level = newLevel,
        OldLevel = oldLevel,
        TurnsTaken = turnsTaken,
        GoldSpent = goldSpent,
        CrystalSpent = 0,
        Charm = result.Charm,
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
RebornSystem.RESULT_PENDING = 3 -- 已接纳，等待确认，禁止重扣
RebornSystem.ERR_PENDING = "REBIRTH_ARCHIVE_PENDING"
local PENDING_TEXT = "转生正在核对存档，请勿重复提交"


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
local function DispatchResult(pet, code, errText, count, level, balances)
    RebornSystem.LastResult = {
        Pet = pet, Code = code, ErrorText = errText or "", Count = count or 0, Level = level or 0,
    }
    local presented = false
    for i = #ResultListeners, 1, -1 do
        local item = ResultListeners[i]
        local ok, handled = pcall(item.Fn, item.Owner, pet, code, errText or "", count or 0, level or 0, balances)
        if ok and handled == true then presented = true end
    end
    return presented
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
-- 请求标识仅用于显示关联，不能替代所有权、计数、材料和存档校验。
local function ReadBalanceKeep(owner)
    if not owner or not UGCBackpackSystemV2 then return nil end
    local ok,n=pcall(function() return UGCBackpackSystemV2.GetItemCountV2(owner,RebornConfig.ITEM_KEEP_LEVEL) end)
    if ok and type(n)=="number" and n>=0 and n<math.huge and n==math.floor(n) then return n end
end
local function ValidRequestId(n)
    if type(n)=="number" and n>=1 and n<=2147483647 and n==math.floor(n) then return n end
end

function RebornSystem.PushResult(pc, pet, code, errText, count, level, requestId)
    if pc == nil or UnrealNetwork == nil then
        return false
    end
    local ok = pcall(function()
        local bill = GoldState(GetOwner(pet)) or {}
        local balances = {
            Crystal = GetItemCount(GetOwner(pet), RebornConfig.ITEM_CRYSTAL),
            Keep = ReadBalanceKeep(GetOwner(pet)),
            RequestId = ValidRequestId(requestId),
            Gold = bill.balance, GoldResidual = bill.residual,
        }
        UnrealNetwork.CallUnrealRPC(pc, pc, "FWDRPC_Call", RebornSystem.CLIENT_RPC_RESULT,
            pet, tonumber(code) or RebornSystem.RESULT_FAIL, tostring(errText or ""),
            math.floor(tonumber(count) or 0), math.floor(tonumber(level) or 0), balances)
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

function RebornSystem.CanModifyPet(pc, pet)
    return ValidTarget(pc, pet) and HasTrustedSession(pc, pet) and PetPersist.CanMutate(pet)
end

local function RebornStorageState(pc)
    local archive = require("Script.gamemode.ControllerExitGame")
    local uid = UGCGameSystem.GetUIDByPlayerController(pc)
    local pending = uid and archive.GetUnresolvedArchiveOperation(uid)
    if pending and pending.Kind == "Rebirth" then return RebornSystem.ERR_PENDING end
    if archive.IsPlayerBusinessBlocked(pc) ~= false then return RebornConfig.ERR.INTERNAL end
end

-- 与 PetActionTransaction 一致：即便不消耗保级符，整个存档快照也需要等背包恢复并初始化。
local function RebornInventoryReady(pc)
    local ok, ready = pcall(function()
        local pawn = UGCGameSystem.GetPlayerPawnByPlayerController(pc)
        return pawn and pawn:HasAuthority() == true
            and require("Script.Common.Utils.BackpackArchiveHelper").GetRestoreState(pc) == "Ready"
            and UGCBackpackSystemV2.CheckInitPersistCompleted(pawn) == true
    end)
    return ok and ready == true
end

--- 主界面普通转生红点。只在 DS 读取本人登记宠物和实际账本，保级符为可选项。
function RebornSystem.GetRebornHint(pc)
    if not pc or IsServerContext() ~= true or not pc:HasAuthority()
        or pc._PlayerArchiveTrusted ~= true or pc._ArchiveExitStarted
        or RebornStorageState(pc) or not RebornInventoryReady(pc) then return false, 0 end
    local entries = require("Script.gamemode.ExpLevelUp").GetProgressEntries(pc)
    local minimum, ready
    for _, entry in ipairs(entries or {}) do
        local pet = entry.Actor
        if pet and not InFlight[pet] and UGCObjectUtility.IsObjectValid(pet) then
            local ok, reason = RebornSystem.CanReborn(pet)
            if (ok or reason == RebornConfig.ERR.GOLD) and RebornSystem.CanModifyPet(pc, pet) then
                local nextCount = RebornSystem.GetRebornCount(pet) + 1
                local owner = GetOwner(pet)
                local need = RebornConfig.GetRequiredCrystal(nextCount) or 0
                local hasCrystal = ok or need == 0 or (GetItemCount(owner, RebornConfig.ITEM_CRYSTAL) or 0) >= need
                local bill = hasCrystal and GoldState(owner)
                if bill then
                    -- HUD 只用原生金币跨档触发查询；是否真能转生仍以 DS 的精确账本为准。
                    local threshold = math.ceil(RebornConfig.GetRequiredGold(nextCount) + (bill.residual or 0))
                    minimum = math.min(minimum or threshold, threshold)
                end
                ready = ready or ok
            end
        end
    end
    return ready == true, minimum or 0
end

function RebornSystem.HasRebornReady(pc)
    local ready = RebornSystem.GetRebornHint(pc)
    return ready
end

--- 只接受与发起确认时转生次数一致的请求，重放、重复提交和过期请求不扣费。
function RebornSystem.ServerRPC_Reborn(pc, pet, useKeepTalisman, expected, requestId)
    local funcName = "ServerRPC_Reborn"
    if not ValidTarget(pc,pet) or InFlight[pet] then return false end
    local current = RebornSystem.GetRebornCount(pet)
    if type(useKeepTalisman) ~= "boolean" or type(expected) ~= "number" or expected ~= current
        or not HasTrustedSession(pc, pet) or not PetPersist.CanMutate(pet) then
        RebornSystem.PushResult(pc,pet,RebornSystem.RESULT_FAIL,"请刷新并重新确认转生",current,RebornSystem.GetLevel(pet),requestId)
        return false
    end
    local storage = RebornStorageState(pc)
    if storage then
        RebornSystem.PushResult(pc, pet, storage == RebornSystem.ERR_PENDING and RebornSystem.RESULT_PENDING or RebornSystem.RESULT_FAIL,
            storage == RebornSystem.ERR_PENDING and PENDING_TEXT or "另有存档操作，请稍后刷新", current, RebornSystem.GetLevel(pet), requestId)
        return false
    end
    if not RebornInventoryReady(pc) then
        RebornSystem.PushResult(pc, pet, RebornSystem.RESULT_FAIL, "背包正在恢复，请稍后刷新", current, RebornSystem.GetLevel(pet), requestId)
        return false
    end
    InFlight[pet] = true
    local called, ok, err = pcall(RebornSystem.DoReborn, pet, useKeepTalisman, function(info)
        RebornSystem.PushResult(pc, pet, RebornSystem.RESULT_OK, "", info.Count, info.Level, requestId)
    end)
    InFlight[pet] = nil
    if not called then
        ugcprint(LOG_PREFIX .. "ServerRPC_Reborn】异常，停止重复提交并请求核对")
        ok, err = false, RebornStorageState(pc) or RebornConfig.ERR.INTERNAL
    end
    if not ok then
        local pending = err == RebornSystem.ERR_PENDING
        RebornSystem.PushResult(pc, pet, pending and RebornSystem.RESULT_PENDING or RebornSystem.RESULT_FAIL,
            pending and PENDING_TEXT or RebornConfig.GetErrorText(err),
            RebornSystem.GetRebornCount(pet), RebornSystem.GetLevel(pet), requestId)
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
    if not HasTrustedSession(pc, pet) or not PetPersist.CanMutate(pet) or RebornStorageState(pc) then return false end
    local ok, err, info = RebornSystem.BatchRebirth(pet)
    if ok then
        RebornSystem.PushResult(pc, pet, RebornSystem.RESULT_OK, "", info.Count, info.Level)
    else
        RebornSystem.PushResult(pc, pet, RebornSystem.RESULT_FAIL, RebornConfig.GetErrorText(err),
            RebornSystem.GetRebornCount(pet), RebornSystem.GetLevel(pet))
    end
    ugcprint(LOG_PREFIX .. funcName .. "】出口: Ok=" .. tostring(ok) .. ", Err=" .. tostring(err))
end

--- 服务端 RPC：只查状态（客户端打开界面时先同步一次真实转生次数）
--- @param pc userdata 玩家控制器
--- @param pet userdata 宠物 Actor
function RebornSystem.ServerRPC_QueryReborn(pc, pet, requestId)
    if IsServerContext() == false then
        return
    end
    if not ValidTarget(pc, pet) then
        local ok, pawn = pcall(function() return pc and UGCGameSystem.GetPlayerPawnByPlayerController(pc) end)
        if ok and pawn and pet and GetOwner(pet) == pawn then
            RebornSystem.PushResult(pc, pet, RebornSystem.RESULT_FAIL, "宠物数据未就绪，请稍后刷新",
                RebornSystem.GetRebornCount(pet), RebornSystem.GetLevel(pet), requestId)
        end
        return
    end
    if not HasTrustedSession(pc, pet) or not PetPersist.CanMutate(pet) then
        RebornSystem.PushResult(pc, pet, RebornSystem.RESULT_FAIL, "宠物数据未就绪，请稍后刷新",
            RebornSystem.GetRebornCount(pet), RebornSystem.GetLevel(pet), requestId)
        return
    end
    local storage = RebornStorageState(pc)
    if storage then
        RebornSystem.PushResult(pc, pet, storage == RebornSystem.ERR_PENDING and RebornSystem.RESULT_PENDING or RebornSystem.RESULT_FAIL,
            storage == RebornSystem.ERR_PENDING and PENDING_TEXT or "另有存档操作，请稍后刷新",
            RebornSystem.GetRebornCount(pet), RebornSystem.GetLevel(pet), requestId)
        return
    end
    if not RebornInventoryReady(pc) then
        RebornSystem.PushResult(pc, pet, RebornSystem.RESULT_FAIL, "背包正在恢复，请稍后刷新",
            RebornSystem.GetRebornCount(pet), RebornSystem.GetLevel(pet), requestId)
        return
    end
    RebornSystem.PushResult(pc, pet, RebornSystem.RESULT_QUERY, "",
        RebornSystem.GetRebornCount(pet), RebornSystem.GetLevel(pet), requestId)
end

--- 客户端 RPC：接收转生结果 / 状态同步（服务端 -> 客户端）
--- @param pc userdata 玩家控制器
--- @param pet userdata|nil 宠物 Actor
--- @param code number 结果码
--- @param errText string 失败文案
--- @param count number 转生次数（服务端权威值）
--- @param level number 等级（服务端权威值）
function RebornSystem.ClientRebornResult(pc, pet, code, errText, count, level, balances)
    local funcName = "ClientRebornResult"
    local resultCode = tonumber(code) or RebornSystem.RESULT_FAIL
    local safeCount = math.floor(tonumber(count) or 0)

    if resultCode == RebornSystem.RESULT_OK then
        local lv = tonumber(level)
        if safeCount < 1 or safeCount ~= tonumber(count) or not lv or lv < 1 or lv >= math.huge or lv ~= math.floor(lv) then
            return -- 损坏的成功回包不能伪造转数或成功提示。
        end
    end
    -- 客户端把权威次数写进 PetPersist 内存缓存，界面/倍率展示即以它为准
    if pet ~= nil and safeCount >= 0 and safeCount <= RebornConfig.MAX_TIMES then
        if safeCount < RebornSystem.GetRebornCount(pet) then return end
        if resultCode ~= RebornSystem.RESULT_PENDING then PetPersist.Set(pet, RebornConfig.PERSIST_KEY, safeCount) end
    else
        return
    end

    -- 事件广播（界面自己订阅刷新）
    local presented = DispatchResult(pet, resultCode, tostring(errText or ""), safeCount, tonumber(level) or 0, balances)

    -- 页面有独立成功回执时不叠加飘字；页面关闭或控件不可用时仍走原有提示。
    if resultCode ~= RebornSystem.RESULT_QUERY and pc ~= nil and not presented then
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
function RebornSystem.RequestQuery(pc, pet, requestId)
    if pc == nil or pet == nil or UnrealNetwork == nil then
        return false
    end
    RebornSystem.InstallRPC()
    local ok = pcall(function()
        UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", RebornSystem.SERVER_RPC_QUERY, pet, ValidRequestId(requestId))
    end)
    return ok and true or false
end

--- 客户端：请求执行一次转生
--- @param pc userdata 玩家控制器
--- @param pet userdata 宠物 Actor
--- @param useKeepTalisman boolean|nil 是否使用保级符
--- @return boolean 是否已发出
function RebornSystem.RequestReborn(pc, pet, useKeepTalisman, requestId)
    if pc == nil or pet == nil or UnrealNetwork == nil then
        return false
    end
    RebornSystem.InstallRPC()
    local ok = pcall(function()
        UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", RebornSystem.SERVER_RPC_REBORN, pet, useKeepTalisman == true, RebornSystem.GetRebornCount(pet), ValidRequestId(requestId))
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
                count = Num(info.rebirthLevel or info.RebirthLevel, 0)
            end
        else
            pet = info
        end
        if pet ~= nil then
            count = RebornSystem.GetRebornCount(pet)
        end
        if count <= 0 then
            return { goldMul = 1.0, expMul = 1.0, cpMul = 1.0, workTimeReduce = 0, rebirthCount = 0 }
        end
        return {
            goldMul = MultiplierByCount(count, "Gold"),
            expMul = MultiplierByCount(count, "Exp"),
            cpMul = MultiplierByCount(count, "CP"),
            workTimeReduce = 0,
            rebirthCount = count,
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
