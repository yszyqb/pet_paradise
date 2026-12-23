--- 表 21 防崩坏统一数值加算池结算引擎（唯一算子 + 跨期预留钩子）
--- 原则：老代码 OldGoldRate / OldExpRate / OldCP 保持不变，外层收束为「账号加算池 × 单宠加算池 × 转生独立乘区 × Buff」
local PetProgressionCalc = {}

local PetMasterConfig = require("Script.Common.PetMasterConfig")

-- 惰性加载避免与 ExpLevelUp / Phase2ArchiveHelper 产生循环 require 死锁
local _cachedPhase2ArchiveHelper = nil
local _cachedExpLevelUp = nil

local function GetPhase2ArchiveHelper()
    if _cachedPhase2ArchiveHelper ~= nil then
        return _cachedPhase2ArchiveHelper or nil
    end
    local ok, mod = pcall(require, "Script.Common.Utils.Phase2ArchiveHelper")
    _cachedPhase2ArchiveHelper = (ok and type(mod) == "table") and mod or false
    return _cachedPhase2ArchiveHelper or nil
end

local function GetExpLevelUp()
    if _cachedExpLevelUp ~= nil then
        return _cachedExpLevelUp or nil
    end
    local ok, mod = pcall(require, "Script.gamemode.ExpLevelUp")
    _cachedExpLevelUp = (ok and type(mod) == "table") and mod or false
    return _cachedExpLevelUp or nil
end

PetProgressionCalc.SAFE_INTEGER_MAX = 9000000000000000 -- 9e15 (Lua double 精确整数红线)
PetProgressionCalc.BASE_WORK_DURATION = 15.0
PetProgressionCalc.DEFAULT_MIN_WORK_DURATION = 5.0
PetProgressionCalc.HARD_MIN_WORK_DURATION = 2.0
PetProgressionCalc.MAX_STAR_RESONANCE_GOLD_ADD = 0.90 -- 5 星全队共鸣总上限（<= 90%，防 30 宠全 5 星叠穿红线）
PetProgressionCalc.MAX_ACCOUNT_DEX_TOTAL_ADD = 2.64 -- 单宠点亮 + 里程碑合计校验安全界

-- ==================== 圣殿、星魂、图鉴权威数值表（与表 16/17/21/23 严格对齐） ====================

PetProgressionCalc.TEMPLE_CONFIG = {
    [1] = { 0.20, 0.50, 0.90, 1.40, 2.00 }, -- 聚宝圣像：AccountGoldPool
    [2] = { 0.20, 0.50, 0.90, 1.40, 2.00 }, -- 启智圣像：AccountExpPool
    [3] = { 4.5, 4.0, 3.5, 3.0, 2.0 },      -- 时空沙漏：WorkDuration MinLimit（5阶另有10%双倍暴击）
    [4] = { 0.15, 0.35, 0.65, 1.00, 1.50 }, -- 战神图腾：魅力% & 礼盒伤%
    [5] = { 1.15, 1.35, 1.60, 1.90, 2.20 }, -- 离线倍增仪：离线收益倍率（5阶解锁离线掉落）
}

-- 时空沙漏 1~5 阶直接缩短单次打工耗时（秒），同时保留上方 MinLimit 下限突破
PetProgressionCalc.TEMPLE_WORK_TIME_REDUCE = { 0.5, 1.0, 1.5, 2.0, 3.0 }

PetProgressionCalc.STAR_CONFIG = {
    [0] = { goldAdd = 0.00, expAdd = 0.00, charmAdd = 0.00, timeReduce = 0.0, perfectMulAdd = 0.0 },
    [1] = { goldAdd = 0.15, expAdd = 0.15, charmAdd = 0.20, timeReduce = 0.0, perfectMulAdd = 0.0 },
    [2] = { goldAdd = 0.35, expAdd = 0.35, charmAdd = 0.45, timeReduce = 0.2, perfectMulAdd = 0.0 },
    [3] = { goldAdd = 0.65, expAdd = 0.65, charmAdd = 0.80, timeReduce = 0.2, perfectMulAdd = 0.3 },
    [4] = { goldAdd = 1.05, expAdd = 1.05, charmAdd = 1.25, timeReduce = 0.2, perfectMulAdd = 0.3, phase2TransitionTimeReduce = 0.1 },
    [5] = { goldAdd = 1.50, expAdd = 1.50, charmAdd = 1.80, timeReduce = 0.2, perfectMulAdd = 0.3, phase2TransitionTimeReduce = 0.1, resonanceRatio = 0.15 },
}

-- 表 17 单宠点亮永久属性（并入账号池）
PetProgressionCalc.DEX_RARITY_UNLOCK_BONUS = {
    N_R = { gold = 0.01, exp = 0.00, boxDmg = 0.00, charm = 0.00, flatCharm = 15, max5Gold = 0.03, max5Exp = 0.00, max5Charm = 0.00, scoreBase = 10, scorePerStar = 5 },
    SR  = { gold = 0.03, exp = 0.03, boxDmg = 0.00, charm = 0.00, flatCharm = 0,  max5Gold = 0.00, max5Exp = 0.05, max5Charm = 0.00, scoreBase = 20, scorePerStar = 10 },
    SSR = { gold = 0.05, exp = 0.05, boxDmg = 0.05, charm = 0.00, flatCharm = 0,  max5Gold = 0.00, max5Exp = 0.00, max5Charm = 0.02, scoreBase = 35, scorePerStar = 15 },
    UR  = { gold = 0.12, exp = 0.12, boxDmg = 0.15, charm = 0.00, flatCharm = 0,  max5Gold = 0.08, max5Exp = 0.08, max5Charm = 0.00, scoreBase = 100, scorePerStar = 40 },
}

-- 表 17 1~15 级图鉴里程碑属性表（满足积分即激活对应档位，取最高已达等级）
PetProgressionCalc.DEX_MILESTONES = {
    { lv = 1,  score = 30,   gold = 0.03, exp = 0.03, boxDmg = 0.05, cp = 500 },
    { lv = 2,  score = 70,   gold = 0.06, exp = 0.06, boxDmg = 0.10, cp = 1200 },
    { lv = 3,  score = 120,  gold = 0.10, exp = 0.10, boxDmg = 0.15, cp = 2500 },
    { lv = 4,  score = 200,  gold = 0.15, exp = 0.15, boxDmg = 0.22, cp = 5000 },
    { lv = 5,  score = 300,  gold = 0.22, exp = 0.22, boxDmg = 0.30, cp = 9000 },
    { lv = 6,  score = 420,  gold = 0.30, exp = 0.30, boxDmg = 0.40, cp = 15000 },
    { lv = 7,  score = 560,  gold = 0.40, exp = 0.40, boxDmg = 0.50, cp = 24000 },
    { lv = 8,  score = 720,  gold = 0.50, exp = 0.50, boxDmg = 0.62, cp = 36000 },
    { lv = 9,  score = 900,  gold = 0.62, exp = 0.62, boxDmg = 0.75, cp = 52000 },
    { lv = 10, score = 1100, gold = 0.75, exp = 0.75, boxDmg = 0.90, cp = 75000 },
    { lv = 11, score = 1350, gold = 0.90, exp = 0.90, boxDmg = 1.05, cp = 105000 },
    { lv = 12, score = 1650, gold = 1.05, exp = 1.05, boxDmg = 1.20, cp = 145000 },
    { lv = 13, score = 2000, gold = 1.20, exp = 1.20, boxDmg = 1.32, cp = 200000 },
    { lv = 14, score = 2400, gold = 1.35, exp = 1.35, boxDmg = 1.42, cp = 280000 },
    { lv = 15, score = 3000, gold = 1.50, exp = 1.50, boxDmg = 1.50, cp = 400000 },
}

-- 表 17 6 大图鉴羁绊配置
PetProgressionCalc.DEX_BONDS = {
    {
        id = 1, key = "PastureFirst", name = "牧场初遇",
        required = { "1002", "1003", "1004", "1007", "1012" },
        gold = 0.10, statusMaxAdd = 10, freeCareExtra = 10,
    },
    {
        id = 2, key = "FullGarden", name = "萌宠满园",
        required = { "1002", "1003", "1004", "1005", "1006", "1007", "1008", "1009", "1010", "1011", "1012", "5005" },
        gold = 0.20, exp = 0.20, workMaxCountAdd = 50,
    },
    {
        id = 3, key = "ThreeSpirits", name = "祥瑞三灵",
        required = { "5002", "5000", "5001" },
        gold = 0.15, boxDmg = 0.25, boxCritChance = 0.10, boxCritMul = 3.0,
    },
    {
        id = 4, key = "ShanHai", name = "山海奇缘",
        required = { "5007", "5008", "5009", "5010", "5011" },
        gold = 0.35, exp = 0.35, charm = 0.15, dropRateAdd = 0.15,
    },
    {
        id = 5, key = "StarEra", name = "星海新纪元",
        requiredAnyOf = { "SSR_01", "SSR_02", "SSR_03", "SSR_04", "SSR_05", "SSR_06" },
        requiredMinCount = 4,
        gold = 0.45, affixCostReduce = 0.15, affixHighQualityAdd = 0.10,
    },
    {
        id = 6, key = "ChaosSupreme", name = "混沌至尊录",
        required = { "UR_01", "UR_02" },
        gold = 0.60, exp = 0.60, cpAdd = 0.25,
    },
}

-- 预留外部跨期钩子（供后续称号/词条/转生/香炉模块挂载）
local _externalHooks = {}
local _rebornHookTried = false
local _affixHookTried = false

local function EnsureRebornHook()
    if _externalHooks.GetPetRebirthMultipliers or _rebornHookTried then
        return
    end
    _rebornHookTried = true
    pcall(require, "Script.Common.Utils.RebornSystem")
end

local function EnsureAffixHook()
    if (_externalHooks.GetPetAffixBonuses and _externalHooks.GetAccountAffixBonuses) or _affixHookTried then
        return
    end
    _affixHookTried = true
    pcall(require, "Script.Common.Utils.PetEntrySystem")
end

function PetProgressionCalc.RegisterHook(hookName, fn)
    if type(hookName) == "string" and type(fn) == "function" then
        _externalHooks[hookName] = fn
    end
end

-- ==================== 基础工具与安全读数 ====================

local function IsFiniteNumber(v)
    return type(v) == "number" and v == v and v - v == 0
end

local function SafeNumber(v, fallback)
    local n = tonumber(v)
    if IsFiniteNumber(n) then
        return n
    end
    return fallback or 0
end

local function SafeFloorClamp(v)
    if not IsFiniteNumber(v) then
        return 0
    end
    local val = math.floor(math.max(0, v))
    if val > PetProgressionCalc.SAFE_INTEGER_MAX then
        return PetProgressionCalc.SAFE_INTEGER_MAX
    end
    return val
end

local function SafeGetAttr(obj, attrName, fallback)
    if type(obj) == "table" and obj[attrName] ~= nil then
        return SafeNumber(obj[attrName], fallback)
    end
    if obj and UGCAttributeSystem and UGCAttributeSystem.GetGameAttributeValue then
        local ok, val = pcall(function()
            return UGCAttributeSystem.GetGameAttributeValue(obj, attrName)
        end)
        if ok and val ~= nil then
            return SafeNumber(val, fallback)
        end
    end
    return fallback or 0
end

local function IsActorObject(obj)
    if obj == nil then
        return false
    end
    local t = type(obj)
    if t == "userdata" then
        return true
    end
    return t == "table" and type(obj.StatusChange) == "function"
end

local function IsDescriptorTable(obj)
    return type(obj) == "table" and not IsActorObject(obj)
end

local function ResolveController(pcOrContext)
    if not pcOrContext then
        return nil
    end
    if type(pcOrContext) == "table" and pcOrContext.Controller then
        return pcOrContext.Controller
    end
    return pcOrContext
end

local function ResolvePhase2State(pcOrContext)
    if type(pcOrContext) == "table" then
        if pcOrContext._Phase2State then
            return pcOrContext._Phase2State
        end
        if pcOrContext.Phase2State then
            return pcOrContext.Phase2State
        end
        if pcOrContext.SoulWallet or pcOrContext.TempleLevels or pcOrContext.PetDexUnlocked then
            return pcOrContext
        end
    elseif pcOrContext ~= nil then
        local ok, state = pcall(function()
            return pcOrContext._Phase2State
        end)
        if ok and type(state) == "table" then
            return state
        end
    end
    return nil
end

--- 解析单个宠物的运行时档案/Actor 描述信息
--- @param pc userdata|table|nil
--- @param pet userdata|table|nil
--- @return table info `{ petKey, petPath, level, starLevel, rebirthLevel, rebirthExtraMul, behavior, cfg, tier }`
function PetProgressionCalc.ResolvePetInfo(pc, pet)
    -- 账号聚合会把本函数产出的描述表再传回，保留原始宠物引用和小写字段。
    if type(pet) == "table" and pet.tier and pet.petPath and pet.level then return pet end
    local petPath = nil
    local petKey = nil
    local level = 1
    local starLevel = 0
    local rebirthLevel = 0
    local behavior = 1
    local ctrl = ResolveController(pc)

    if IsDescriptorTable(pet) then
        petPath = pet.PetPath or pet.Path
        petKey = pet.PetKey
        level = SafeNumber(pet.Level, 1)
        starLevel = SafeNumber(pet.StarLevel, 0)
        rebirthLevel = SafeNumber(pet.RebirthLevel, 0)
        behavior = SafeNumber(pet.Behavior, 1)
    elseif pet ~= nil then
        local archiveHelper = GetPhase2ArchiveHelper()
        local meta = archiveHelper and archiveHelper.GetPetRuntimeMeta and archiveHelper.GetPetRuntimeMeta(ctrl, pet) or nil
        if type(meta) == "table" then
            petPath = meta.Path
            petKey = meta.PetKey
            starLevel = SafeNumber(meta.StarLevel, 0)
            rebirthLevel = SafeNumber(meta.RebirthLevel, 0)
            behavior = SafeNumber(meta.Behavior, 1)
        end

        pcall(function()
            if (not petPath or petPath == "") and (pet.PetPath or pet.Path) then
                petPath = pet.PetPath or pet.Path
            end
            if (not petKey or petKey == "") and pet.PetKey then
                petKey = pet.PetKey
            end
        end)

        -- 优先读取 ExpLevelUp 权威 Lua 等级，防止 float 投影失真或升级同帧滞后
        local expMod = GetExpLevelUp()
        local authLevel = nil
        if expMod and expMod.GetAuthoritativeValues and ctrl then
            local okAuth, lv = pcall(expMod.GetAuthoritativeValues, ctrl, nil, pet)
            if okAuth and lv ~= nil then
                authLevel = tonumber(lv)
            end
        end
        level = authLevel or SafeGetAttr(pet, "Level", 1)
        behavior = SafeGetAttr(pet, "Behavior", behavior)

        -- 从 Controller.PetDataStrct 补充读取对应的字段兜底
        if ctrl then
            local ok, structList = pcall(function() return ctrl.PetDataStrct end)
            if ok and structList then
                for i = 1, #structList do
                    local item = structList[i]
                    if item and item.PetActor == pet then
                        if not petPath or petPath == "" then
                            petPath = item.Path
                        end
                        if type(item) == "table" then
                            if (not petKey or petKey == "") and item.PetKey then
                                petKey = item.PetKey
                            end
                            if starLevel == 0 and item.StarLevel ~= nil then
                                starLevel = SafeNumber(item.StarLevel, starLevel)
                            end
                            if rebirthLevel == 0 and item.RebirthLevel ~= nil then
                                rebirthLevel = SafeNumber(item.RebirthLevel, rebirthLevel)
                            end
                        end
                        break
                    end
                end
            end
        end
    end

    local cfg = PetMasterConfig.ResolvePetConfig(petPath, petKey)
    local tier = PetMasterConfig.GetTierConfig(cfg and cfg.TierId or "Tier_1")
    return {
        actorRef = not IsDescriptorTable(pet) and pet or nil,
        petKey = cfg and cfg.PetKey or petKey,
        petPath = petPath or (cfg and cfg.PetPath) or "",
        level = math.max(1, math.floor(level)),
        starLevel = math.max(0, math.min(5, math.floor(starLevel))),
        rebirthLevel = math.max(0, math.floor(rebirthLevel)),
        rebirthExtraMul = tonumber(tier and tier.RebirthExtraMul) or 1.0,
        behavior = math.floor(behavior),
        cfg = cfg,
        tier = tier,
    }
end

--- 获取玩家当前拥有的全部宠物信息列表（用于光环、5 星共鸣与平均转生判定）
function PetProgressionCalc.CollectOwnedPets(pc, context)
    if type(context) == "table" and type(context.OwnedPets) == "table" then
        local out = {}
        for _, p in ipairs(context.OwnedPets) do
            out[#out + 1] = PetProgressionCalc.ResolvePetInfo(pc, p)
        end
        return out
    end
    local out = {}
    local ctrl = ResolveController(pc)
    if not ctrl then
        return out
    end
    local seenActors = {}
    local ok, structList = pcall(function() return ctrl.PetDataStrct end)
    if ok and structList then
        for i = 1, #structList do
            local item = structList[i]
            if item then
                local actor = item.PetActor
                if not actor or not seenActors[actor] then
                    if actor then
                        seenActors[actor] = true
                    end
                    -- 未生成 Actor 的存档槽只投影基础字段，避免把 UStruct 传给对象属性接口。
                    local source = actor or item
                    if not actor and type(item) == "userdata" then
                        source = { Path = item.Path, Level = item.Level, Behavior = item.Behavior }
                    end
                    local info = PetProgressionCalc.ResolvePetInfo(ctrl, source)
                    info.actorRef = actor
                    out[#out + 1] = info
                end
            end
        end
    end
    local okArr, arrList = pcall(function() return ctrl.PetDataArr end)
    if okArr and arrList then
        for i = 1, #arrList do
            local actor = arrList[i]
            if actor and not seenActors[actor] then
                seenActors[actor] = true
                local info = PetProgressionCalc.ResolvePetInfo(ctrl, actor)
                info.actorRef = actor
                out[#out + 1] = info
            end
        end
    end
    return out
end

-- ==================== 1. 图鉴积分、羁绊与里程碑聚合 ====================

--- 汇总已激活图鉴带来的全部账号永久加成与特殊机制标志
function PetProgressionCalc.ComputeDexBonuses(state)
    local result = {
        totalScore = 0,
        goldAdd = 0,
        expAdd = 0,
        boxDmgAdd = 0,
        charmAdd = 0,
        nrFlatCharm = 0,
        unlockCharmAdd = 0,
        bondCharmAdd = 0,
        activeBondNames = {},
        goldBondNames = {},
        expBondNames = {},
        charmBondNames = {},
        cpAdd = 0,
        milestoneCP = 0,
        statusMaxAdd = 0,
        freeCareExtra = 0,
        workMaxCountAdd = 0,
        dropRateAdd = 0,
        boxCritChance = 0,
        boxCritMul = 1.0,
        affixCostReduce = 0,
        affixHighQualityAdd = 0,
        chaosSupremeAura = false,
        activeBonds = {},
        milestoneLevel = 0,
    }
    local dex = state and state.PetDexUnlocked
    if type(dex) ~= "table" or type(dex.pets) ~= "table" then
        return result
    end

    local unlockGoldSum = 0
    local unlockExpSum = 0
    for petKey, rec in pairs(dex.pets) do
        if type(rec) == "table" and rec.unlocked == true then
            local cfg = PetMasterConfig.GetByPetKey(petKey)
            local rarity = (cfg and cfg.RarityGroup) or "N_R"
            local rule = PetProgressionCalc.DEX_RARITY_UNLOCK_BONUS[rarity] or PetProgressionCalc.DEX_RARITY_UNLOCK_BONUS.N_R
            local maxStar = math.max(0, math.min(5, math.floor(SafeNumber(rec.maxStar, 0))))
            local maxRebirth = math.max(0, math.floor(SafeNumber(rec.maxRebirth, 0)))

            local rebirthScore = 0
            if maxRebirth >= 10 then
                rebirthScore = (rarity == "UR" and 100) or (rarity == "SSR" and 50) or (rarity == "SR" and 30) or 20
            elseif maxRebirth >= 5 then
                rebirthScore = (rarity == "UR" and 50) or (rarity == "SSR" and 25) or (rarity == "SR" and 15) or 10
            end
            result.totalScore = result.totalScore + rule.scoreBase + maxStar * rule.scorePerStar + rebirthScore

            unlockGoldSum = unlockGoldSum + rule.gold + (maxStar >= 5 and rule.max5Gold or 0)
            unlockExpSum = unlockExpSum + rule.exp + (maxStar >= 5 and rule.max5Exp or 0)
            result.boxDmgAdd = result.boxDmgAdd + rule.boxDmg
            result.charmAdd = result.charmAdd + rule.charm + (maxStar >= 5 and rule.max5Charm or 0)
            result.nrFlatCharm = result.nrFlatCharm + rule.flatCharm
        end
    end

    -- 里程碑加成（只取已达最高等级档位，避免跨级累加）
    local msGold, msExp, msBoxDmg = 0, 0, 0
    for _, ms in ipairs(PetProgressionCalc.DEX_MILESTONES) do
        if result.totalScore >= ms.score then
            result.milestoneLevel = ms.lv
            msGold = ms.gold
            msExp = ms.exp
            msBoxDmg = ms.boxDmg
            result.milestoneCP = ms.cp
        end
    end
    result.boxDmgAdd = result.boxDmgAdd + msBoxDmg

    -- 按表 21 安全校验将单宠点亮 + 里程碑收入账号池（上限 <= 2.64）
    result.goldAdd = math.min(unlockGoldSum + msGold, PetProgressionCalc.MAX_ACCOUNT_DEX_TOTAL_ADD)
    result.expAdd = math.min(unlockExpSum + msExp, PetProgressionCalc.MAX_ACCOUNT_DEX_TOTAL_ADD)

    -- 仓库按点亮优先展示封顶后的实际贡献，羁绊在上限外另计。
    result.unlockGold, result.unlockExp = math.min(unlockGoldSum, result.goldAdd), math.min(unlockExpSum, result.expAdd)
    result.dexGold, result.dexExp = result.goldAdd, result.expAdd
    result.unlockCharmAdd = result.charmAdd

    -- 6 大羁绊套装判定
    for _, bond in ipairs(PetProgressionCalc.DEX_BONDS) do
        local matched = false
        if bond.required then
            matched = true
            for _, reqKey in ipairs(bond.required) do
                local rec = dex.pets[reqKey]
                if not (type(rec) == "table" and rec.unlocked == true) then
                    matched = false
                    break
                end
            end
        elseif bond.requiredAnyOf then
            local cnt = 0
            for _, reqKey in ipairs(bond.requiredAnyOf) do
                local rec = dex.pets[reqKey]
                if type(rec) == "table" and rec.unlocked == true then
                    cnt = cnt + 1
                end
            end
            matched = cnt >= (bond.requiredMinCount or 1)
        end

        if matched then
            result.activeBonds[bond.key] = true
            result.activeBondNames[#result.activeBondNames + 1] = bond.name
            if (bond.gold or 0) > 0 then
                result.goldBondNames[#result.goldBondNames + 1] = bond.name
            end
            if (bond.exp or 0) > 0 then
                result.expBondNames[#result.expBondNames + 1] = bond.name
            end
            if (bond.charm or 0) > 0 then
                result.charmBondNames[#result.charmBondNames + 1] = bond.name
            end
            result.bondCharmAdd = result.bondCharmAdd + (bond.charm or 0)
            result.goldAdd = result.goldAdd + (bond.gold or 0)
            result.expAdd = result.expAdd + (bond.exp or 0)
            result.charmAdd = result.charmAdd + (bond.charm or 0)
            result.boxDmgAdd = result.boxDmgAdd + (bond.boxDmg or 0)
            result.cpAdd = result.cpAdd + (bond.cpAdd or 0)
            result.statusMaxAdd = result.statusMaxAdd + (bond.statusMaxAdd or 0)
            result.freeCareExtra = result.freeCareExtra + (bond.freeCareExtra or 0)
            result.workMaxCountAdd = result.workMaxCountAdd + (bond.workMaxCountAdd or 0)
            result.dropRateAdd = result.dropRateAdd + (bond.dropRateAdd or 0)
            result.affixCostReduce = result.affixCostReduce + (bond.affixCostReduce or 0)
            result.affixHighQualityAdd = result.affixHighQualityAdd + (bond.affixHighQualityAdd or 0)
            if bond.key == "ChaosSupreme" then
                result.chaosSupremeAura = true
            end
            if (bond.boxCritChance or 0) > result.boxCritChance then
                result.boxCritChance = bond.boxCritChance
                result.boxCritMul = bond.boxCritMul or 1.0
            end
        end
    end

    return result
end

-- ==================== 2. 账号永久加算池 & 单宠加算池 ====================

--- 计算账号永久加算池（AccountGoldPool / AccountExpPool / 魅力倍率 / 礼盒伤 / 耗时下限等）
--- @param pc userdata|table|nil
--- @param context table|nil
--- @return table pools
function PetProgressionCalc.GetAccountPools(pc, context)
    local state = ResolvePhase2State(context) or ResolvePhase2State(pc)
    local dex = PetProgressionCalc.ComputeDexBonuses(state)
    local temples = (state and type(state.TempleLevels) == "table") and state.TempleLevels or {}

    local t1Lv = math.max(0, math.min(5, math.floor(SafeNumber(temples[1], 0))))
    local t2Lv = math.max(0, math.min(5, math.floor(SafeNumber(temples[2], 0))))
    local t3Lv = math.max(0, math.min(5, math.floor(SafeNumber(temples[3], 0))))
    local t4Lv = math.max(0, math.min(5, math.floor(SafeNumber(temples[4], 0))))
    local t5Lv = math.max(0, math.min(5, math.floor(SafeNumber(temples[5], 0))))
    local t6Lv = math.max(0, math.min(1, math.floor(SafeNumber(temples[6], 0))))

    local temple1Gold = t1Lv > 0 and (PetProgressionCalc.TEMPLE_CONFIG[1][t1Lv] or 0) or 0
    local temple2Exp = t2Lv > 0 and (PetProgressionCalc.TEMPLE_CONFIG[2][t2Lv] or 0) or 0
    local workMinLimit = t3Lv > 0 and (PetProgressionCalc.TEMPLE_CONFIG[3][t3Lv] or PetProgressionCalc.DEFAULT_MIN_WORK_DURATION) or PetProgressionCalc.DEFAULT_MIN_WORK_DURATION
    local temple4Attr = t4Lv > 0 and (PetProgressionCalc.TEMPLE_CONFIG[4][t4Lv] or 0) or 0
    local offlineTempleMul = t5Lv > 0 and (PetProgressionCalc.TEMPLE_CONFIG[5][t5Lv] or 1.0) or 1.0

    -- UR 全队光环 & SSR_03 烈焰狻猊账号礼盒加成
    local urAuraGold = 0
    local urAuraExp = 0
    local urAuraBoxDmg = 0
    local ssr03BoxDmg = 0
    local ownedPets = PetProgressionCalc.CollectOwnedPets(pc, context)
    for _, info in ipairs(ownedPets) do
        local isActiveOnField = info.behavior ~= 2 -- 跟随或打工即生效
        if info.petKey == "UR_01" and isActiveOnField then
            urAuraGold = 0.20
        elseif info.petKey == "UR_02" and isActiveOnField then
            urAuraExp = 0.20
            urAuraBoxDmg = 0.30
        elseif info.petKey == "SSR_03" and isActiveOnField then
            ssr03BoxDmg = 0.25
        end
    end

    -- 称号/词条外部钩子（跨期预留）
    EnsureAffixHook()
    local titleHook = _externalHooks.GetTitleBonuses and _externalHooks.GetTitleBonuses(pc, state)
        or require("Script.Common.Utils.TitleSystem").GetProgressionBonuses(pc)
    local affixAccountHook = _externalHooks.GetAccountAffixBonuses and _externalHooks.GetAccountAffixBonuses(pc, ownedPets) or nil

    local titleGold = titleHook and SafeNumber(titleHook.goldAdd, 0) or 0
    local titleExp = titleHook and SafeNumber(titleHook.expAdd, 0) or 0
    local titleCharm = titleHook and SafeNumber(titleHook.charmAdd, 0) or 0
    local titleCollectGold = (titleHook and titleHook.collectGoldAdd ~= nil) and SafeNumber(titleHook.collectGoldAdd, 0) or titleGold
    local titleWearGold = (titleHook and titleHook.wearGoldAdd ~= nil) and SafeNumber(titleHook.wearGoldAdd, 0) or 0
    local titleCollectExp = (titleHook and titleHook.collectExpAdd ~= nil) and SafeNumber(titleHook.collectExpAdd, 0) or titleExp
    local titleWearExp = (titleHook and titleHook.wearExpAdd ~= nil) and SafeNumber(titleHook.wearExpAdd, 0) or 0
    local titleCollectCharm = (titleHook and titleHook.collectCharmAdd ~= nil) and SafeNumber(titleHook.collectCharmAdd, 0) or titleCharm
    local titleWearCharm = (titleHook and titleHook.wearCharmAdd ~= nil) and SafeNumber(titleHook.wearCharmAdd, 0) or 0
    local wearingTitleName = titleHook and titleHook.wearingName or nil
    local titleBoxDmg = titleHook and SafeNumber(titleHook.boxDmgAdd, 0) or 0
    local titleStatusMax = titleHook and SafeNumber(titleHook.statusMaxAdd, 0) or 0
    local titleTimeReduce = titleHook and SafeNumber(titleHook.workTimeReduce, 0) or 0
    local titleOfflineAdd = titleHook and SafeNumber(titleHook.offlineAdd, 0) or 0
    local affixBoxDmg = affixAccountHook and SafeNumber(affixAccountHook.boxDmgAdd, 0) or 0
    local affixScoreSum = affixAccountHook and SafeNumber(affixAccountHook.affixScoreSum, 0) or 0

    return {
        -- 暴露结算的实际分项，展示端不复制配置或重新加算。
        temple1Lv = t1Lv, temple2Lv = t2Lv, temple4Lv = t4Lv,
        templeGold = temple1Gold, templeExp = temple2Exp,
        titleGold = titleGold, titleExp = titleExp,
        titleCollectGold = titleCollectGold, titleWearGold = titleWearGold,
        titleCollectExp = titleCollectExp, titleWearExp = titleWearExp,
        titleCollectCharm = titleCollectCharm, titleWearCharm = titleWearCharm,
        wearingTitleName = wearingTitleName,
        auraGold = urAuraGold, auraExp = urAuraExp,
        accountGoldPool = 1.0 + dex.goldAdd + temple1Gold + titleGold + urAuraGold,
        accountExpPool = 1.0 + dex.expAdd + temple2Exp + titleExp + urAuraExp,
        templeCharm = temple4Attr, titleCharm = titleCharm,
        accountCharmMul = 1.0 + temple4Attr + dex.charmAdd + titleCharm,
        accountBoxDmgAdd = temple4Attr + dex.boxDmgAdd + urAuraBoxDmg + ssr03BoxDmg + titleBoxDmg + affixBoxDmg,
        nrFlatCharm = dex.nrFlatCharm,
        dexMilestoneCP = dex.milestoneCP,
        bondCPAdd = dex.cpAdd,
        affixScoreSum = affixScoreSum,
        dexStatusMaxAdd = dex.statusMaxAdd,
        titleStatusMaxAdd = titleStatusMax,
        titleTimeReduce = titleTimeReduce,
        freeCareExtra = dex.freeCareExtra,
        workMaxCountAdd = dex.workMaxCountAdd,
        dropRateAdd = dex.dropRateAdd,
        boxCritChance = dex.boxCritChance,
        boxCritMul = dex.boxCritMul,
        affixCostReduce = dex.affixCostReduce,
        affixHighQualityAdd = dex.affixHighQualityAdd,
        chaosSupremeAura = dex.chaosSupremeAura,
        workMinLimit = math.max(PetProgressionCalc.HARD_MIN_WORK_DURATION, workMinLimit),
        templeWorkTimeReduce = (t3Lv > 0 and PetProgressionCalc.TEMPLE_WORK_TIME_REDUCE[t3Lv]) or 0,
        temple3CritChance = (t3Lv >= 5) and 0.10 or 0,
        offlineTempleMul = offlineTempleMul,
        offlineDropUnlocked = t5Lv >= 5,
        autoCarePermanent = t6Lv >= 1,
        titleOfflineAdd = titleOfflineAdd,
        titlePerfectAdd = titleHook and titleHook.effects and titleHook.effects.PerfectMul or 0,
        ownedPets = ownedPets,
        dex = dex,
    }
end

--- 计算单宠档次固有打工加成
function PetProgressionCalc.GetTierWorkBonus(petPath, level, petKey)
    local cfg = PetMasterConfig.ResolvePetConfig(petPath, petKey)
    local tier = PetMasterConfig.GetTierConfig(cfg and cfg.TierId or "Tier_1")
    local lv = math.max(1, math.floor(SafeNumber(level, 1)))
    local step10 = math.floor(lv / 10)
    local goldBonus = (tier.WorkGoldBase or 0) + step10 * (tier.WorkBonusPer10Lv or 0)
    local expBonus = (tier.WorkExpBase or 0) + step10 * (tier.WorkBonusPer10Lv or 0)
    return goldBonus, expBonus, tier
end

--- 计算单宠加算池（PetGoldPool / PetExpPool / 魅力星魂加成 / 耗时缩减 / 转生独立倍率）
--- @param pc userdata|table|nil
--- @param pet userdata|table|nil
--- @param context table|nil
--- @return table petPools
function PetProgressionCalc.GetPetPools(pc, pet, context)
    local info = PetProgressionCalc.ResolvePetInfo(pc, pet)
    local tierGold, tierExp, tier = PetProgressionCalc.GetTierWorkBonus(info.petPath, info.level, info.petKey)

    -- 单宠被动：仅在场状态（Behavior ~= 2 仓库）时生效，召回入仓时即时注销
    local isActiveOnField = info.behavior ~= 2
    local passiveGold = 0
    local passiveExp = 0
    local passiveCharmAdd = 0
    local passiveTimeReduce = 0
    local passiveOfflineAdd = 0
    local decayMul = 1.0
    if isActiveOnField and info.cfg and info.cfg.Passive then
        local p = info.cfg.Passive
        if p.Type == "SingleWorkGoldAdd" then
            passiveGold = SafeNumber(p.Value, 0)
        elseif p.Type == "SingleWorkExpAdd" then
            passiveExp = SafeNumber(p.Value, 0)
        elseif p.Type == "SingleWorkGoldAndExpAdd" then
            local bothVal = SafeNumber(p.Value, 0)
            passiveGold = bothVal
            passiveExp = bothVal
        elseif p.Type == "SingleCharmAdd" then
            passiveCharmAdd = math.max(0, SafeNumber(p.Value, 0))
        elseif p.Type == "SingleWorkTimeReduce" then
            passiveTimeReduce = math.max(0, SafeNumber(p.Value, 0))
        elseif p.Type == "SingleOfflineIncomeAdd" or p.Type == "SingleOfflineRewardAdd" then
            passiveOfflineAdd = SafeNumber(p.Value, 0)
        elseif p.Type == "StatusDecayReduce" or p.Type == "SingleStatusDecayReduce" then
            decayMul = math.max(0, 1.0 - SafeNumber(p.Value, 0))
        end
    end

    -- 星魂加成 + 5 星全队共鸣（其余在场 5 星宠共享 15% 基础星魂加成 = +22.5%，封顶 0.90）
    local starRule = PetProgressionCalc.STAR_CONFIG[info.starLevel] or PetProgressionCalc.STAR_CONFIG[0]
    local starTimeReduce = starRule.timeReduce or 0
    if not PetMasterConfig.Phase2CompatConfig.UseRebirthGateForStar then
        starTimeReduce = starTimeReduce + (starRule.phase2TransitionTimeReduce or 0)
    end

    local resonanceGold = 0
    local resonanceExp = 0
    local accountOwned = (context and context.ownedPets) or PetProgressionCalc.CollectOwnedPets(pc, context)
    local targetActor = IsActorObject(pet) and pet or nil
    for _, other in ipairs(accountOwned) do
        local isSelf = (targetActor ~= nil and other.actorRef == targetActor)
            or (info.petKey ~= nil and other.petKey ~= nil and other.petKey == info.petKey and (other.actorRef == nil or other.actorRef == targetActor))
        if not isSelf and other.starLevel >= 5 and other.behavior ~= 2 then
            local base5 = PetProgressionCalc.STAR_CONFIG[5]
            resonanceGold = resonanceGold + base5.goldAdd * (base5.resonanceRatio or 0.15)
            resonanceExp = resonanceExp + base5.expAdd * (base5.resonanceRatio or 0.15)
        end
    end
    resonanceGold = math.min(resonanceGold, PetProgressionCalc.MAX_STAR_RESONANCE_GOLD_ADD)
    resonanceExp = math.min(resonanceExp, PetProgressionCalc.MAX_STAR_RESONANCE_GOLD_ADD)

    local starGoldEffective = (starRule.goldAdd or 0) + resonanceGold
    local starExpEffective = (starRule.expAdd or 0) + resonanceExp
    local starCharmAdd = starRule.charmAdd or 0

    -- 转生 & 词条钩子（惰性确保 RebornSystem / PetEntrySystem 已加载注册，避免未打开界面时漏算/漏显）
    EnsureRebornHook()
    EnsureAffixHook()
    local rebirthHook = _externalHooks.GetPetRebirthMultipliers and _externalHooks.GetPetRebirthMultipliers(pc, info) or nil
    local affixHook = _externalHooks.GetPetAffixBonuses and _externalHooks.GetPetAffixBonuses(pc, pet, info) or nil

    local rebirthGoldMul = rebirthHook and SafeNumber(rebirthHook.goldMul, 1.0) or 1.0
    local rebirthExpMul = rebirthHook and SafeNumber(rebirthHook.expMul, 1.0) or 1.0
    local rebirthCPMul = rebirthHook and SafeNumber(rebirthHook.cpMul, 1.0) or 1.0
    local rebirthTimeReduce = rebirthHook and SafeNumber(rebirthHook.workTimeReduce, 0) or 0
    local rebirthCount = rebirthHook and SafeNumber(rebirthHook.rebirthCount, info.rebirthLevel) or info.rebirthLevel

    local affixGold = affixHook and SafeNumber(affixHook.goldAdd, 0) or 0
    local affixExp = affixHook and SafeNumber(affixHook.expAdd, 0) or 0
    local affixCharm = affixHook and SafeNumber(affixHook.charmAdd, 0) or 0
    local affixTimeReduce = affixHook and SafeNumber(affixHook.workTimeReduce, 0) or 0
    local affixDecayReduce = affixHook and SafeNumber(affixHook.decayReduce, 0) or 0
    local affixPerfectAdd = affixHook and SafeNumber(affixHook.perfectMulAdd, 0) or 0

    if affixDecayReduce > 0 then
        decayMul = math.max(0, decayMul * (1.0 - math.min(1.0, affixDecayReduce)))
    end

    return {
        info = info,
        tier = tier,
        isActiveOnField = isActiveOnField,
        tierRebirthExtraMul = info.rebirthExtraMul or 1.0,
        tierGold = tierGold, tierExp = tierExp,
        passiveGold = passiveGold, passiveExp = passiveExp,
        passiveCharmAdd = passiveCharmAdd,
        passiveTimeReduce = passiveTimeReduce,
        starGold = starGoldEffective, starExp = starExpEffective,
        ownStarGold = starRule.goldAdd or 0, ownStarExp = starRule.expAdd or 0, -- 本宠星级
        resonanceGold = resonanceGold, resonanceExp = resonanceExp, -- 封顶后的五星共鸣
        starPerfectAdd = starRule.perfectMulAdd or 0, affixPerfectAdd = affixPerfectAdd, -- 完美打工来源
        affixGold = affixGold, affixExp = affixExp,
        petGoldPool = 1.0 + tierGold + passiveGold + starGoldEffective + affixGold,
        petExpPool = 1.0 + tierExp + passiveExp + starExpEffective + affixExp,
        starCharmAdd = starCharmAdd,
        affixCharmAdd = affixCharm,
        starTimeReduce = starTimeReduce,
        rebirthTimeReduce = rebirthTimeReduce,
        affixTimeReduce = affixTimeReduce,
        perfectMulAdd = (starRule.perfectMulAdd or 0) + affixPerfectAdd,
        rebirthCount = math.max(0, math.floor(rebirthCount or 0)),
        rebirthGoldMul = math.max(1.0, rebirthGoldMul),
        rebirthExpMul = math.max(1.0, rebirthExpMul),
        rebirthCPMul = math.max(1.0, rebirthCPMul),
        passiveOfflineAdd = passiveOfflineAdd,
        decayMul = decayMul,
    }
end

-- ==================== 3. 统一对外核心业务算子 ====================

--- 计算单次在线/离线最终金币与经验（老算子结果仅作输入，不污染旧倍率）
--- @param pc userdata|table|nil
--- @param pet userdata|table|nil
--- @param baseGold number 打工区基础金币
--- @param baseExp number 打工区基础经验
--- @param oldGoldRate number 老算法 GoldRate
--- @param oldExpRate number 老算法 ExpRate
--- @param boostMul number|nil 助力倍率（离线或无助力传 1.0）
--- @param options table|nil `{ isOffline = bool, buffMul = number, context = table }`
--- @return number finalGold
--- @return number finalExp
--- @return table detail
function PetProgressionCalc.ComputeFinalWorkReward(pc, pet, baseGold, baseExp, oldGoldRate, oldExpRate, boostMul, options)
    local opts = type(options) == "table" and options or {}
    local context = opts.context
    local acc = PetProgressionCalc.GetAccountPools(pc, context)
    local petPools = PetProgressionCalc.GetPetPools(pc, pet, { ownedPets = acc.ownedPets })

    local oldOnlineGold = math.floor(math.max(0, SafeNumber(baseGold, 0)) * math.max(0, SafeNumber(oldGoldRate, 1)))
    local boost = math.max(1.0, SafeNumber(boostMul, 1.0))
    if boost > 1.0 then
        oldOnlineGold = math.floor(oldOnlineGold * boost)
    end
    local oldOnlineExp = math.floor(math.max(0, SafeNumber(baseExp, 0)) * math.max(0, SafeNumber(oldExpRate, 1)))

    local buffMul = math.max(1.0, SafeNumber(opts.buffMul, 1.0))
    if opts.isPerfect and not opts.isOffline then buffMul = buffMul + acc.titlePerfectAdd end
    local isCrit = false
    if not opts.isOffline and opts.allowTemple3Crit ~= false and acc.temple3CritChance > 0 then
        local roll = opts.critRoll or math.random()
        if roll < acc.temple3CritChance then
            buffMul = buffMul * 2.0
            isCrit = true
        end
    end

    local offlineMul = 1.0
    if opts.isOffline then
        local entryAdd = require("Script.Common.Utils.BonusPool").PetGet(pet, "Offline") -- 本宠 AF_08 已为小数
        if entryAdd > 0 then
            entryAdd = entryAdd * PetProgressionCalc.GetPetStarAffixAmplify(pc, pet, context)
        end
        offlineMul = math.max(1.0, acc.offlineTempleMul) * (1.0 + petPools.passiveOfflineAdd + acc.titleOfflineAdd + entryAdd)
    end

    local finalGold = SafeFloorClamp(oldOnlineGold * petPools.rebirthGoldMul * acc.accountGoldPool * petPools.petGoldPool * buffMul * offlineMul)
    local finalExp = SafeFloorClamp(oldOnlineExp * petPools.rebirthExpMul * acc.accountExpPool * petPools.petExpPool * buffMul * offlineMul)

    return finalGold, finalExp, {
        oldOnlineGold = oldOnlineGold,
        oldOnlineExp = oldOnlineExp,
        accountGoldPool = acc.accountGoldPool,
        accountExpPool = acc.accountExpPool,
        petGoldPool = petPools.petGoldPool,
        petExpPool = petPools.petExpPool,
        rebirthGoldMul = petPools.rebirthGoldMul,
        rebirthExpMul = petPools.rebirthExpMul,
        offlineMul = offlineMul,
        buffMul = buffMul,
        isCrit = isCrit,
    }
end

--- 计算单次打工耗时（秒）：受默认下限 5s / 圣殿3 4.5s~2.0s / 硬下限 2.0s 保护
function PetProgressionCalc.GetWorkDuration(pc, pet, playerPawn, context)
    local acc = PetProgressionCalc.GetAccountPools(pc, context)
    local petPools = PetProgressionCalc.GetPetPools(pc, pet, { ownedPets = acc.ownedPets })

    local pawn = playerPawn
    if not pawn and pc and UGCGameSystem and UGCGameSystem.GetPlayerPawnByPlayerController then
        local ok, p = pcall(function() return UGCGameSystem.GetPlayerPawnByPlayerController(pc) end)
        if ok then pawn = p end
    end
    local talentReduce = math.max(0, SafeGetAttr(pawn, "PetWorkTimeReduceTotal", 0))
    local rawDuration = PetProgressionCalc.BASE_WORK_DURATION
        - talentReduce
        - (acc.templeWorkTimeReduce or 0)
        - (petPools.passiveTimeReduce or 0)
        - petPools.starTimeReduce
        - petPools.rebirthTimeReduce
        - petPools.affixTimeReduce
        - acc.titleTimeReduce

    local minLimit = acc.workMinLimit
    return math.max(rawDuration, minLimit, PetProgressionCalc.HARD_MIN_WORK_DURATION)
end

--- 计算单宠四维上限（对齐表 21：TierBase + floor(Lv/10)*Per10 + max(0, 天赋上限-100) + 图鉴 + 称号）
function PetProgressionCalc.GetPetStatusMax(pc, pet, playerPawn, context)
    local acc = PetProgressionCalc.GetAccountPools(pc, context)
    local info = PetProgressionCalc.ResolvePetInfo(pc, pet)
    local tier = info.tier
    local step10 = math.floor(info.level / 10)

    local pawn = playerPawn
    if not pawn and pc and UGCGameSystem and UGCGameSystem.GetPlayerPawnByPlayerController then
        local ok, p = pcall(function() return UGCGameSystem.GetPlayerPawnByPlayerController(pc) end)
        if ok then pawn = p end
    end

    local attrMap = {
        HP = "PetHealthMaxAdd",
        Hunger = "PetHungerMaxAdd",
        Mood = "PetMoodMaxAdd",
        Cleanliness = "PetCleanMaxAdd",
    }
    local result = {}
    for statusKey, attrName in pairs(attrMap) do
        local playerMax = SafeGetAttr(pawn, attrName, 100)
        local talentBonus = math.max(0, playerMax - 100)
        local finalMax = (tier.StatusMaxBase or 100)
            + step10 * (tier.StatusMaxPer10Lv or 0)
            + talentBonus
            + acc.dexStatusMaxAdd
            + acc.titleStatusMaxAdd
        result[statusKey] = math.max(100, math.floor(finalMax))
    end
    return result
end

--- 计算单宠有效魅力值
function PetProgressionCalc.GetPetEffectiveCharm(pc, pet, savedCharm, level, context, accountPools, singlePools, sources)
    local acc = accountPools or PetProgressionCalc.GetAccountPools(pc, context)
    local petPools = singlePools or PetProgressionCalc.GetPetPools(pc, pet, { ownedPets = acc.ownedPets })
    local info = petPools.info
    local lv = math.max(1, math.floor(SafeNumber(level, info.level)))
    local baseCharm, perLevel = PetMasterConfig.GetCharmRule(info.petPath, info.petKey)
    local minCharm = (baseCharm or 100) + (lv - 1) * (perLevel or 100)
    local baseEffective = math.max(SafeNumber(savedCharm, 0), minCharm) + acc.nrFlatCharm
    local charmMul = math.max(1.0, acc.accountCharmMul + petPools.starCharmAdd + petPools.affixCharmAdd + (petPools.passiveCharmAdd or 0))
    -- 仅仓库订阅时收集来源，其他调用的返回值与计算顺序保持不变。
    if sources then
        local function record(name, value, mode)
            if value and value ~= 0 then
                sources[#sources + 1] = { source = name, value = value, mode = mode or "flat" }
            end
        end
        record("基础魅力", baseCharm or 100, "base")
        record("等级成长", (lv - 1) * (perLevel or 100))
        record("额外魅力", math.max(0, SafeNumber(savedCharm, 0) - minCharm))
        record("图鉴·N/R点亮", acc.nrFlatCharm)
        record((acc.temple4Lv and acc.temple4Lv > 0) and string.format("神殿·战神图腾（%d阶）", acc.temple4Lv) or "神殿·战神图腾", acc.templeCharm, "percent")
        record("图鉴·满星点亮", acc.dex.unlockCharmAdd ~= nil and acc.dex.unlockCharmAdd or acc.dex.charmAdd, "percent")
        local charmBonds = acc.dex.charmBondNames or acc.dex.activeBondNames or {}
        local bondSuffix = ""
        if #charmBonds > 2 then
            bondSuffix = string.format("（%d项）", #charmBonds)
        elseif #charmBonds > 0 then
            bondSuffix = "（" .. table.concat(charmBonds, "、") .. "）"
        end
        record("图鉴·羁绊" .. bondSuffix, acc.dex.bondCharmAdd or 0, "percent")
        local petName = info.cfg and info.cfg.DisplayName
        local passiveLabel = petName and ("在场被动·" .. petName) or "在场被动"
        if (petPools.passiveCharmAdd or 0) > 0 then
            record(passiveLabel, petPools.passiveCharmAdd, "percent")
        elseif not petPools.isActiveOnField and info.cfg and info.cfg.Passive and info.cfg.Passive.Type == "SingleCharmAdd" then
            local pVal = SafeNumber(info.cfg.Passive.Value, 0)
            if pVal > 0 then
                sources[#sources + 1] = { source = passiveLabel, value = pVal, mode = "inactive_percent" }
            end
        end
        record("称号·收集属性", acc.titleCollectCharm ~= nil and acc.titleCollectCharm or acc.titleCharm, "percent")
        record((acc.wearingTitleName and acc.wearingTitleName ~= "") and ("称号·佩戴（" .. acc.wearingTitleName .. "）") or "称号·佩戴加成", acc.titleWearCharm or 0, "percent")
        record(string.format("星魂·%d星", info.starLevel or 0), petPools.starCharmAdd, "percent")
        record((info.starLevel or 0) >= 4 and "词缀加成（含4星+10%）" or "词缀加成", petPools.affixCharmAdd, "percent")
    end
    return SafeFloorClamp(baseEffective * charmMul)
end

--- 计算玩家最终战力 FinalCP（融合表 21 + 表 17 混沌至尊录 +25% CP）
function PetProgressionCalc.ComputeFinalCP(pc, oldCP, context)
    EnsureRebornHook()
    local acc = PetProgressionCalc.GetAccountPools(pc, context)
    local avgRebirthMul = 1.0
    if #acc.ownedPets > 0 then
        local sum = 0
        for _, info in ipairs(acc.ownedPets) do
            local pPool = PetProgressionCalc.GetPetPools(pc, info, { ownedPets = acc.ownedPets })
            sum = sum + pPool.rebirthCPMul
        end
        avgRebirthMul = sum / #acc.ownedPets
    end
    local finalCP = (math.max(0, SafeNumber(oldCP, 0)) * avgRebirthMul) * (1.0 + acc.bondCPAdd)
        + acc.dexMilestoneCP
        + acc.affixScoreSum
    return SafeFloorClamp(finalCP)
end

--- 计算惊喜礼盒伤害外层附加乘区与祥瑞三灵 3 倍暴击判定
function PetProgressionCalc.ComputeBoxDamageMultiplier(pc, playerDamageRateAdd, options)
    local opts = type(options) == "table" and options or {}
    local acc = PetProgressionCalc.GetAccountPools(pc, opts.context)
    local baseMul = 1.0 + math.max(0, SafeNumber(playerDamageRateAdd, 0)) + acc.accountBoxDmgAdd
    local critMul = 1.0
    if acc.boxCritChance > 0 then
        local roll = opts.critRoll or math.random()
        if roll < acc.boxCritChance then
            critMul = acc.boxCritMul
        end
    end
    return baseMul * critMul, critMul > 1.0
end

--- 获取四维衰减缩放因子（SSR_04 冰晶灵鹿 -20% / 永恒保姆锁满钩子）
function PetProgressionCalc.GetStatusDecayMultiplier(pc, pet, context)
    local acc = PetProgressionCalc.GetAccountPools(pc, context)
    if acc.autoCarePermanent then
        return 0.0
    end
    local state = ResolvePhase2State(context) or ResolvePhase2State(pc)
    if state and SafeNumber(state.AutoCareEndTime, 0) > 0 then
        -- 预留全宠保姆周/月卡限时锁满钩子
        local nowSec = (type(context) == "table" and SafeNumber(context.nowSec, 0)) or (os and os.time and os.time()) or 0
        if SafeNumber(state.AutoCareEndTime, 0) > nowSec then
            return 0.0
        end
    end
    local petPools = PetProgressionCalc.GetPetPools(pc, pet, { ownedPets = acc.ownedPets })
    return petPools.decayMul
end

--- 同步刷新单个宠物 Actor 的四维上限属性（只升不降，兼容老宠历史更高上限）
--- @param pc userdata|table|nil
--- @param pet userdata|table|nil
--- @param playerPawn userdata|table|nil
--- @param context table|nil
--- @return table statusMaxMap
function PetProgressionCalc.SyncPetStatusMaxAttributes(pc, pet, playerPawn, context)
    local statusMaxMap = PetProgressionCalc.GetPetStatusMax(pc, pet, playerPawn, context)
    if not pet or IsDescriptorTable(pet) then
        return statusMaxMap
    end
    local attrMap = {
        HP = "PetHealthMaxAdd",
        Hunger = "PetHungerMaxAdd",
        Mood = "PetMoodMaxAdd",
        Cleanliness = "PetCleanMaxAdd",
    }
    local resolvedMap = {}
    for statusKey, maxAttrName in pairs(attrMap) do
        local tierMax = SafeNumber(statusMaxMap and statusMaxMap[statusKey], 100)
        local curAttrMax = SafeGetAttr(pet, maxAttrName, 100)
        local finalMax = math.max(100, curAttrMax, tierMax)
        resolvedMap[statusKey] = finalMax
        if UGCAttributeSystem and UGCAttributeSystem.SetGameAttributeValue and finalMax ~= curAttrMax then
            pcall(UGCAttributeSystem.SetGameAttributeValue, pet, maxAttrName, finalMax)
        end
    end
    return resolvedMap
end

--- 获取当前在场宠物激活的账号级光环摘要（供诊断、UI与回归验证使用）
--- @param pc userdata|table|nil
--- @param context table|nil
--- @return table
function PetProgressionCalc.GetEffectiveAuraSummary(pc, context)
    local ownedPets = PetProgressionCalc.CollectOwnedPets(pc, context)
    local summary = {
        ur01Active = false,
        ur02Active = false,
        ssr03Active = false,
        urAuraGold = 0,
        urAuraExp = 0,
        urAuraBoxDmg = 0,
        ssr03BoxDmg = 0,
    }
    for _, info in ipairs(ownedPets) do
        if info.behavior ~= 2 then
            if info.petKey == "UR_01" then
                summary.ur01Active = true
                summary.urAuraGold = 0.20
            elseif info.petKey == "UR_02" then
                summary.ur02Active = true
                summary.urAuraExp = 0.20
                summary.urAuraBoxDmg = 0.30
            elseif info.petKey == "SSR_03" then
                summary.ssr03Active = true
                summary.ssr03BoxDmg = 0.25
            end
        end
    end
    return summary
end

--- 4 星及以上的词条效果放大预留钩子（供后续(1)期词条系统调用，4 星起效果 +10%）
--- @param pc userdata|table|nil
--- @param pet userdata|table|nil
--- @param context table|nil
--- @return number amplifyMultiplier (1.10 或 1.00)
function PetProgressionCalc.GetPetStarAffixAmplify(pc, pet, context)
    local info = PetProgressionCalc.ResolvePetInfo(pc, pet)
    if info and (info.starLevel or 0) >= 4 then
        return 1.10
    end
    return 1.00
end

--- 仅纠正有等级和体型实证的假缩小，缺失字段不推断。
function PetProgressionCalc.ResolveReducing(level, size, flag)
    local lv, stage = tonumber(level), tonumber(size)
    if tonumber(flag) == 1 and lv and lv >= 1 and stage and stage >= math.floor((lv - 1) / 20) + 1 then
        return 0
    end
    return tonumber(flag) or 0
end

return PetProgressionCalc
