-- WorkAreaSystem.lua - 【C 组·打工区】解锁与查询（v5 策划 14 页）
-- 必须提供：
--   WorkAreaSystem.GetMaxUnlocked(player)        -> areaId  -- D 组的动态金币要用它
--   WorkAreaSystem.GetBaseGold(areaId)           -> number
--   WorkAreaSystem.GetBaseExp(areaId)            -> number
--   WorkAreaSystem.CanEnter(player, areaId)      -> ok,err
-- 另提供（界面/结算用）：
--   WorkAreaSystem.GetProgress(player)           -> level, reborn
--   WorkAreaSystem.RollDrops(areaId, pet, rng)   -> hits, details
--   WorkAreaSystem.GetAreaConfig(areaId) / GetDisplayName(areaId) / IsSupremeArea(areaId)
--   WorkAreaSystem.GetUnlockedList(player)       -> 已解锁区域配置数组
-- 说明：
--   1. 本模块只读 BonusPool（掉落率加成），绝不直接改收益；金币/经验结算仍在 WorkGold。
--   2. 「player」可以是宠物 Actor、玩家控制器/Pawn，或显式进度表 { Level=, RebornCount= }。
--      宠物 Actor 直接读 Level 属性；控制器/Pawn 取可进入最高区域的同一只宠物。
--   3. 转生次数优先问 A 组 RebornSystem.GetRebornCount；未实现时回落到属性 RebornCount、
--      再回落到 PetPersist 的 "Reborn" 字段，最后按 0 转处理。A 组实现后自动生效，无需改本文件。

local WorkAreaConfig = require("Script.Common.Utils.WorkAreaConfig")
local BonusPool = require("Script.Common.Utils.BonusPool")

local WorkAreaSystem = {}

-- ==================== 模块惰性加载（避免顶层强依赖别组文件） ====================

local RebornSystemModule = nil
local RebornModuleResolved = false

--- 惰性取 A 组 RebornSystem；文件不存在或未实现时返回 nil
--- @return table|nil
local function GetRebornModule()
    if not RebornModuleResolved then
        RebornModuleResolved = true
        local ok, module = pcall(require, "Script.Common.Utils.RebornSystem")
        if ok and type(module) == "table" then
            RebornSystemModule = module
        end
    end
    return RebornSystemModule
end

local PetPersistModule = nil
local PetPersistResolved = false

--- 惰性取 PetPersist
--- @return table|nil
local function GetPetPersistModule()
    if not PetPersistResolved then
        PetPersistResolved = true
        local ok, module = pcall(require, "Script.Common.Utils.PetPersist")
        if ok and type(module) == "table" then
            PetPersistModule = module
        end
    end
    return PetPersistModule
end

local PetListHelper = nil
local PetListHelperResolved = false

--- 惰性取宠物列表工具
--- @return table|nil
local function GetPetListHelper()
    if not PetListHelperResolved then
        PetListHelperResolved = true
        local ok, module = pcall(require, "Script.Common.Utils.PetSkillTargetHelper")
        if ok and type(module) == "table" then
            PetListHelper = module
        end
    end
    return PetListHelper
end

-- ==================== 通用小工具 ====================

--- pcall 包装
--- @param fn function
--- @param default any
--- @return any
local function TryCall(fn, default)
    local ok, result = pcall(fn)
    if ok then
        return result
    end
    return default
end

--- 数值兜底：非数字 / NaN 一律返回 default
--- @param value any
--- @param default number|nil
--- @return number|nil
local function ToNumber(value, default)
    local n = tonumber(value)
    if n == nil or n ~= n then
        return default
    end
    return n
end

--- 读游戏属性（对象无效或属性不存在时返回 nil）
--- @param owner userdata|nil
--- @param attrName string
--- @return any
local function ReadAttr(owner, attrName)
    if owner == nil or attrName == nil then
        return nil
    end
    if UGCAttributeSystem == nil or UGCAttributeSystem.GetGameAttributeValue == nil then
        return nil
    end
    return TryCall(function()
        return UGCAttributeSystem.GetGameAttributeValue(owner, attrName)
    end, nil)
end

-- ==================== 进度解析 ====================

--- 读单个宠物的等级（读不到返回 nil）
--- @param pet userdata|table
--- @return number|nil
local function GetLevelOfPet(pet)
    local level = ToNumber(ReadAttr(pet, "Level"), nil)
    if level ~= nil then
        return level
    end
    return ToNumber(TryCall(function()
        return pet.Level
    end, nil), nil)
end

--- 读单个宠物的转生次数
--- @param pet userdata|table
--- @return number
local function GetRebornOfPet(pet)
    if pet == nil then
        return 0
    end

    -- 1) A 组权威实现
    local rebornModule = GetRebornModule()
    if rebornModule ~= nil and type(rebornModule.GetRebornCount) == "function" then
        local ok, value = pcall(rebornModule.GetRebornCount, pet)
        if ok then
            local count = ToNumber(value, nil)
            if count ~= nil then
                return math.max(count, 0)
            end
        end
    end

    -- 2) 游戏属性
    local attrValue = ToNumber(ReadAttr(pet, "RebornCount"), nil)
    if attrValue ~= nil then
        return math.max(attrValue, 0)
    end

    -- 3) PetPersist 的 "Reborn" 字段
    local persist = GetPetPersistModule()
    if persist ~= nil and type(persist.Get) == "function" then
        local ok, value = pcall(persist.Get, pet, "Reborn", 0)
        if ok then
            return math.max(ToNumber(value, 0) or 0, 0)
        end
    end

    return 0
end

--- 从显式进度表里读 Level / RebornCount（供任务系统与自测传值）
--- @param progress table
--- @return number|nil level
--- @return number|nil reborn
local function ReadExplicitProgress(progress)
    local level = ToNumber(progress.Level, nil)
    if level == nil then
        level = ToNumber(progress.level, nil)
    end
    local reborn = ToNumber(progress.RebornCount, nil)
    if reborn == nil then
        reborn = ToNumber(progress.rebornCount, nil)
    end
    if reborn == nil then
        reborn = ToNumber(progress.Reborn, nil)
    end
    if reborn == nil then
        reborn = ToNumber(progress.reborn, nil)
    end
    return level, reborn
end

--- 取宠物列表（player 为控制器 / Pawn 时；传入 Pawn 时自动解析其控制器）
--- @param player any
--- @return table|nil
local function GetPetList(player)
    local helper = GetPetListHelper()
    if helper == nil or type(helper.GetPetActorList) ~= "function" then
        return nil
    end
    local target = player
    if target and type(target) ~= "table" and not TryCall(function() return target.PetDataArr or target.PetActorArr end, nil) then
        if type(helper.ResolveOwnerController) == "function" then
            local resolved = helper.ResolveOwnerController(target)
            if resolved then
                target = resolved
            end
        end
    end
    local ok, list = pcall(helper.GetPetActorList, target)
    if ok and type(list) == "table" then
        return list
    end
    return nil
end

local function HighestArea(level, reborn)
    for index = #WorkAreaConfig.ORDER, 1, -1 do
        local cfg = WorkAreaConfig.AREAS[WorkAreaConfig.ORDER[index]]
        if reborn >= cfg.RebornReq and level >= cfg.LevelReq then return cfg end
    end
    return WorkAreaConfig.AREAS[WorkAreaConfig.LEGACY_MAX_AREA_ID]
end

--- 解析玩家当前进度，不能拼接两只宠物的等级与转生次数。
--- @param player any 宠物 Actor / 控制器 / Pawn / 显式进度表
--- @return number level 当前等级（兜底 1）
--- @return number reborn 当前转生次数（兜底 0）
function WorkAreaSystem.GetProgress(player)
    -- 显式进度表（自测、任务系统、外部传值）
    if type(player) == "table" then
        local level, reborn = ReadExplicitProgress(player)
        if level or reborn then return level or 1, reborn or 0 end
    end

    local pets = GetPetList(player)
    local bestIndex, bestLevel, bestReborn = 0, 0, 0
    for _, pet in ipairs(pets or {}) do
        local level = GetLevelOfPet(pet) or 0
        local reborn = GetRebornOfPet(pet)
        local index = HighestArea(level, reborn).Index
        if level > 0 and (index > bestIndex or (index == bestIndex and level > bestLevel)) then
            bestIndex, bestLevel, bestReborn = index, level, reborn
        end
    end
    if bestIndex > 0 then return bestLevel, bestReborn end

    local ownLevel = GetLevelOfPet(player)
    if ownLevel ~= nil then return ownLevel, GetRebornOfPet(player) end

    -- 兜底：直接读玩家对象自身的属性
    local fallbackLevel = ToNumber(ReadAttr(player, "Level"), nil)
    local fallbackReborn = ToNumber(ReadAttr(player, "RebornCount"), nil)
    return fallbackLevel or 1, fallbackReborn or 0
end

-- ==================== 解锁查询 ====================

--- 当前可进入的最高打工区 ID（D 组动态金币依赖）
--- @param player any 宠物 Actor / 控制器 / Pawn / 显式进度表
--- @return string areaId 区域 ID（0 转时返回 "WorkingArea_10"）
function WorkAreaSystem.GetMaxUnlocked(player)
    local level, reborn = WorkAreaSystem.GetProgress(player)
    return HighestArea(level, reborn).AreaId
end

--- 已解锁区域列表（11~20，按解锁顺序）
--- @param player any
--- @return table 区域配置数组
function WorkAreaSystem.GetUnlockedList(player)
    local level, reborn = WorkAreaSystem.GetProgress(player)
    local list = {}
    for _, id in ipairs(WorkAreaConfig.ORDER) do
        local cfg = WorkAreaConfig.AREAS[id]
        if cfg ~= nil and reborn >= cfg.RebornReq and level >= cfg.LevelReq then
            list[#list + 1] = cfg
        end
    end
    return list
end

--- 能否进入指定区（同时校验转生门槛与等级门槛）
--- @param player any 宠物 Actor / 控制器 / Pawn / 显式进度表
--- @param areaId any 区域标识
--- @return boolean ok
--- @return string|nil err 失败原因（中文，可直接弹提示）
function WorkAreaSystem.CanEnter(player, areaId)
    local cfg, id = WorkAreaConfig.Get(areaId)
    if cfg == nil then
        return false, "未知打工区：" .. tostring(areaId)
    end
    -- 老区沿用原有 WorkingLevel 体系，这里不做二次拦截
    if cfg.IsLegacy then
        return true
    end
    local level, reborn = WorkAreaSystem.GetProgress(player)
    if reborn < cfg.RebornReq then
        return false, string.format("需要 %d 转才能进入%s（当前 %d 转）",
            cfg.RebornReq, cfg.DisplayName, reborn)
    end
    if level < cfg.LevelReq then
        return false, string.format("需要宠物等级 %d 才能进入%s（当前 %d 级）",
            cfg.LevelReq, cfg.DisplayName, level)
    end
    return true
end

-- ==================== 基础数值查询 ====================

-- 新区 Level 是旧打工等级门槛，只有 AreaId 能确定实际区号。
function WorkAreaSystem.GetNewArea(actor)
    local cfg = WorkAreaConfig.Get(actor and actor.AreaId)
    if cfg and not cfg.IsLegacy then return cfg end
end

-- 只取本次派遣的宠物，避免用另一只宠物的转生次数满足条件。
function WorkAreaSystem.CheckAssignment(controller, pet, actor)
    local cfg = WorkAreaSystem.GetNewArea(actor)
    if not cfg then return true end
    local level = require("Script.gamemode.ExpLevelUp").GetAuthoritativeValues(controller, nil, pet)
    return WorkAreaSystem.CanEnter({
        Level = level or GetLevelOfPet(pet) or 1,
        RebornCount = GetRebornOfPet(pet),
    }, cfg.AreaId)
end

--- 区域基础金币
--- @param areaId any
--- @return number
function WorkAreaSystem.GetBaseGold(areaId)
    local cfg = WorkAreaConfig.Get(areaId)
    if cfg == nil then
        return 0
    end
    return cfg.BaseGold
end

--- 区域基础经验
--- @param areaId any
--- @return number
function WorkAreaSystem.GetBaseExp(areaId)
    local cfg = WorkAreaConfig.Get(areaId)
    if cfg == nil then
        return 0
    end
    return cfg.BaseExp
end

--- 区域配置（界面用）
--- @param areaId any
--- @return table|nil
function WorkAreaSystem.GetAreaConfig(areaId)
    local cfg = WorkAreaConfig.Get(areaId)
    return cfg
end

--- 旧打工等级门槛（蓝图 Level 字段用；= floor(等级门槛/10)+1）
--- @param areaId any
--- @return number
function WorkAreaSystem.GetWorkingLevelReq(areaId)
    local cfg = WorkAreaConfig.Get(areaId)
    if cfg == nil then
        return 1
    end
    return cfg.WorkingLevelReq or (math.floor(cfg.LevelReq / 10) + 1)
end

--- 区域展示名（"11区·星辰矿场"）
--- @param areaId any
--- @return string
function WorkAreaSystem.GetDisplayName(areaId)
    local cfg = WorkAreaConfig.Get(areaId)
    if cfg == nil then
        return tostring(areaId)
    end
    return cfg.DisplayName
end

--- 是否至尊区（20 区，648 礼包生效）
--- @param areaId any
--- @return boolean
function WorkAreaSystem.IsSupremeArea(areaId)
    local cfg = WorkAreaConfig.Get(areaId)
    return cfg ~= nil and cfg.IsSupremeArea == true
end

-- ==================== 掉落摇取 ====================

--- 摇取某区的两档掉落（供打工结算调用）
--- 概率口径：配置里是百分比；先乘 (1 + 账号掉落率加成 + 单宠掉落率加成)，再夹到 [0,1]
--- @param areaId any 区域标识
--- @param pet userdata|nil 宠物 Actor（可选，传了才叠加单宠池）
--- @param randomFn function|nil 返回 [0,1) 的随机函数，缺省 math.random（自测用）
--- @return table hits 命中的掉落 { { ItemID, ItemName, Count }, ... }
--- @return table details 逐档明细 { { ItemID, Count, ChancePercent, EffectiveChance, Hit }, ... }
--- @param controller userdata|nil 当前账号，用于读取图鉴掉率
function WorkAreaSystem.RollDrops(areaId, pet, randomFn, controller)
    local hits = {}
    local details = {}
    local cfg = WorkAreaConfig.Get(areaId)
    if cfg == nil or type(cfg.Drops) ~= "table" then
        return hits, details
    end

    local rand = randomFn or math.random
    local bonus = BonusPool.AccountGet(BonusPool.CAT.DropRate)
    if controller then
        local pools = require("Script.Common.Utils.PetProgressionCalc").GetAccountPools(controller)
        bonus = bonus + (pools and pools.dropRateAdd or 0)
    end
    if pet ~= nil then
        bonus = bonus + require("Script.Common.Utils.TitleSystem").ServerPetBonus(pet, "DropRate")
        bonus = bonus + BonusPool.PetGet(pet, BonusPool.CAT.DropRate)
    end
    local multiplier = 1 + bonus
    if multiplier < 0 then
        multiplier = 0
    end

    for _, drop in ipairs(cfg.Drops) do
        local effective = (drop.ChancePercent / 100) * multiplier
        if effective > 1 then
            effective = 1
        elseif effective < 0 then
            effective = 0
        end
        local roll = ToNumber(TryCall(function()
            return rand()
        end, 1), 1)
        local hit = roll < effective
        details[#details + 1] = {
            ItemID = drop.ItemID,
            Count = drop.Count,
            ChancePercent = drop.ChancePercent,
            EffectiveChance = effective,
            Hit = hit,
        }
        if hit then
            hits[#hits + 1] = {
                ItemID = drop.ItemID,
                ItemName = drop.ItemName,
                Count = drop.Count,
            }
        end
    end

    return hits, details
end

return WorkAreaSystem
