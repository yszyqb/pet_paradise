-- RebornConfig.lua - 【A 组·转生】静态配置（v5 策划 11 页）
-- 数据来源：策划 v5 页签 11「宠物转生系统」1~20 转数值全表（累计等级 = 逐转需求等级累加）
-- 本文件只放数据与只读访问器，不放引擎调用，方便单测直接 require。
-- 倍率三套独立：金币 1.2→30 / 经验 1.5→50 / 战力 CP 1.2→24。

local RebornConfig = {}

-- 转生阶数上限（策划 11 页：1~20 转；21 转以上为后续「无限飞升」预留，当前不启用）
RebornConfig.MAX_TIMES = 20

-- 每转所需等级（下标 = 目标转数）
RebornConfig.REQUIRED_LEVEL = {
    80, 180, 330, 500, 800,
    1200, 1800, 2500, 3500, 5000,
    7000, 10000, 14000, 19000, 25000,
    32000, 40000, 50000, 62000, 75000,
}

-- 每转消耗金币（500,000 → 5,000,000,000,000）
RebornConfig.REQUIRED_GOLD = {
    500000, 1500000, 4500000, 12000000, 35000000,
    90000000, 220000000, 550000000, 1400000000, 3500000000,
    8500000000, 20000000000, 45000000000, 100000000000, 220000000000,
    480000000000, 1000000000000, 2000000000000, 3500000000000, 5000000000000,
}

-- 每转消耗转生晶石（道具 8320045；0/5/10/…/850）
RebornConfig.REQUIRED_CRYSTAL = {
    0, 5, 10, 15, 25,
    35, 50, 65, 85, 110,
    140, 180, 220, 270, 330,
    400, 480, 580, 700, 850,
}

-- 金币独立倍率（1.2 → 30.0）
RebornConfig.GOLD_MULTIPLIER = {
    1.2, 1.5, 1.9, 2.4, 3.0,
    3.8, 4.7, 5.8, 7.1, 8.6,
    10.2, 12.0, 14.0, 16.2, 18.5,
    20.8, 23.0, 25.2, 27.5, 30.0,
}

-- 经验独立倍率（1.5 → 50.0）
RebornConfig.EXP_MULTIPLIER = {
    1.5, 2.1, 2.8, 3.6, 4.6,
    5.8, 7.2, 8.8, 10.6, 12.8,
    15.2, 18.0, 21.0, 24.5, 28.0,
    32.0, 36.0, 40.0, 45.0, 50.0,
}

-- 战力 CP 独立倍率（1.2 → 24.0）
RebornConfig.CP_MULTIPLIER = {
    1.2, 1.45, 1.75, 2.1, 2.5,
    3.0, 3.6, 4.3, 5.1, 6.0,
    7.0, 8.2, 9.5, 11.0, 12.8,
    14.6, 16.5, 18.5, 21.0, 24.0,
}

-- 每转解锁内容（界面「下次解锁」文案）
RebornConfig.UNLOCK = {
    "解锁 11区·初级打工区 + 词条槽位2",
    "解锁 12区·入门打工区",
    "解锁 13区·进阶打工区",
    "解锁 14区·精英工作区 + 词条槽位3",
    "解锁 15区·高级打工区 + 5转银辉特效 + 称号「初露锋芒」",
    "解锁 16区·资深打工区",
    "开放单宠星魂 3 星上限",
    "解锁 17区·专家打工区 + 词条槽位4",
    "开放高级词条锁槽费用 -10%",
    "解锁 18区·大师打工区 + 10转金焰特效 + 称号「十转金身」",
    "开放单宠星魂 4 星上限",
    "解锁 19区·宗师打工区",
    "转生专属体型光环 +10%",
    "开放单宠星魂 5 星满星上限（10万级老宠跃迁锚点）",
    "解锁 20区·王者打工区 + 15转紫霄特效 + 称号「紫霄神主」",
    "全区打工耗时额外 -0.3s",
    "本宠词条效果额外放大 +10%",
    "全宠战力共鸣 +5%",
    "全宠魅力额外 +10%",
    "20转至尊混沌特效 + 称号「混沌至尊」+ 全服播报",
}

-- ==================== 道具 / 存档键 / 属性名 ====================

RebornConfig.ITEM_CRYSTAL = 8310110       -- 转生晶石（已实体化，原 8320045）
RebornConfig.ITEM_KEEP_LEVEL = 8310085    -- 转生保级符
RebornConfig.KEEP_LEVEL_RATIO = 0.30      -- 保级符减免本次扣级量的比例

-- 10 万级老宠一键跃迁：免晶石、金币减免 80%（实付 20%）
RebornConfig.BATCH_GOLD_RATE = 0.20
RebornConfig.BATCH_IGNORE_CRYSTAL = true

RebornConfig.PERSIST_KEY = "RebornCount"  -- PetPersist 字段名（禁止用引擎属性存转生次数）
RebornConfig.LEVEL_ATTR = "Level"
RebornConfig.EXP_ATTR = "Experience"
RebornConfig.EXP_MAX_ATTR = "EXPMax"
RebornConfig.CHARM_ATTR = "CharmValue"
RebornConfig.GOLD_ATTR = "Gold"
RebornConfig.DEFAULT_EXP_MAX = 100000     -- 100 级后每级固定 100000 经验（与 ExpLevelUp 一致）

-- 错误码（CanReborn / DoReborn 第二返回值）
RebornConfig.ERR = {
    PET = "PET",           -- 宠物无效
    MAX = "MAX",           -- 已达 20 转上限
    LEVEL = "LEVEL",       -- 等级不足
    GOLD = "GOLD",         -- 金币不足
    CRYSTAL = "CRYSTAL",   -- 转生晶石不足
    KEEP = "KEEP",         -- 保级符不足
    OWNER = "OWNER",       -- 取不到宠物主人
    CLIENT = "CLIENT",     -- 非服务端调用
    INTERNAL = "INTERNAL", -- 写入失败
}

RebornConfig.ERR_TEXT = {
    PET = "宠物不存在",
    MAX = "已达转生上限（20 转）",
    LEVEL = "宠物等级不足",
    GOLD = "金币不足",
    CRYSTAL = "转生晶石不足",
    KEEP = "转生保级符不足",
    OWNER = "无法获取宠物主人",
    CLIENT = "转生只能由服务端执行",
    INTERNAL = "转生数据写入失败，请重试",
}

-- ==================== 只读访问器 ====================

--- 取表内某转数的值；越界返回 nil（不做隐式外推，避免曲线被悄悄改掉）
--- @param list table 配置表
--- @param count number 转数（1 起）
--- @return number|nil
local function Pick(list, count)
    local index = tonumber(count)
    if index == nil then
        return nil
    end
    index = math.floor(index)
    if index < 1 or index > RebornConfig.MAX_TIMES then
        return nil
    end
    return list[index]
end

-- 达到完整等级门槛后再减免扣级量。超出门槛的等级全部保留，最低为 1 级。
function RebornConfig.GetLevelCost(requiredLevel, useKeep)
    local waived = useKeep and math.floor(requiredLevel * RebornConfig.KEEP_LEVEL_RATIO) or 0
    return requiredLevel - waived
end

function RebornConfig.GetLevelAfter(currentLevel, requiredLevel, useKeep)
    return math.max(1, currentLevel - RebornConfig.GetLevelCost(requiredLevel, useKeep))
end

--- 目标转数所需等级
--- @param count number 目标转数（1~20）
--- @return number|nil
function RebornConfig.GetRequiredLevel(count)
    return Pick(RebornConfig.REQUIRED_LEVEL, count)
end

--- 目标转数所需金币
--- @param count number 目标转数（1~20）
--- @return number|nil
function RebornConfig.GetRequiredGold(count)
    return Pick(RebornConfig.REQUIRED_GOLD, count)
end

--- 目标转数所需转生晶石
--- @param count number 目标转数（1~20）
--- @return number|nil
function RebornConfig.GetRequiredCrystal(count)
    return Pick(RebornConfig.REQUIRED_CRYSTAL, count)
end

--- 目标转数的金币倍率
--- @param count number 目标转数（1~20）
--- @return number|nil
function RebornConfig.GetGoldMultiplier(count)
    return Pick(RebornConfig.GOLD_MULTIPLIER, count)
end

--- 目标转数的经验倍率
--- @param count number 目标转数（1~20）
--- @return number|nil
function RebornConfig.GetExpMultiplier(count)
    return Pick(RebornConfig.EXP_MULTIPLIER, count)
end

--- 目标转数的战力 CP 倍率
--- @param count number 目标转数（1~20）
--- @return number|nil
function RebornConfig.GetCPMultiplier(count)
    return Pick(RebornConfig.CP_MULTIPLIER, count)
end

--- 目标转数的解锁文案
--- @param count number 目标转数（1~20）
--- @return string|nil
function RebornConfig.GetUnlockText(count)
    local index = tonumber(count)
    if index == nil then
        return nil
    end
    index = math.floor(index)
    if index < 1 or index > RebornConfig.MAX_TIMES then
        return nil
    end
    return RebornConfig.UNLOCK[index]
end

--- 错误码转界面文案
--- @param err string|nil 错误码
--- @return string
function RebornConfig.GetErrorText(err)
    if err == nil then
        return ""
    end
    return RebornConfig.ERR_TEXT[tostring(err)] or tostring(err)
end

return RebornConfig
