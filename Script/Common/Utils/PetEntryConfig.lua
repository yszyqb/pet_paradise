-- PetEntryConfig.lua - 【B 组·词条】静态配置（v5 策划 12 页）
-- 4 槽位按转生解锁（槽1默认 / 槽2=1转 / 槽3=4转 / 槽4=8转）
-- 6 品质 N/R/SR/SSR/UR/SP，普通洗练权重 45/30/15/7/2.5/0.5；神话石 0/0/25/45/22/8
-- 8 类词条 AF_01~AF_08，每类 6 档数值
-- 洗练锁定：锁 0/1/2/3 条 → 金币 ×1/4/16/64
-- 道具：定魂锁 8310083 / 神话洗练石 8310084 / 定魂锁碎片 8320041 / 神话洗练碎片 8320042
--
-- 数值口径（全项目统一，消费方按此读 BonusPool）：
--   Percent / Decay 类：存小数，0.06 = +6%，0.35 = -35%（衰减降低量存正数）
--   Second 类（AF_03）：存正数秒，消费方做「时长 - 缩减值」，并按下限 2.0s 截断
--   Mul 类（AF_04）：存正数倍率加算量，0.8 = +0.8x
-- 所有百分比加成只经 BonusPool 生效，本文件只有数据与纯函数，不 require 任何模块。

local PetEntryConfig = {}

-- 槽位总数（策划：4 槽固定）
PetEntryConfig.SLOT_COUNT = 4

-- 槽位解锁规则；UnlockGold / UnlockOasisCoin 为策划的「金币/绿洲币提前解锁」价，本轮未接购买逻辑（仅留数据）
PetEntryConfig.SLOTS = {
    { Index = 1, UnlockReborn = 0, UnlockGold = 0,         UnlockOasisCoin = 0 },
    { Index = 2, UnlockReborn = 1, UnlockGold = 2000000,   UnlockOasisCoin = 30 },
    { Index = 3, UnlockReborn = 4, UnlockGold = 30000000,  UnlockOasisCoin = 80 },
    { Index = 4, UnlockReborn = 8, UnlockGold = 800000000, UnlockOasisCoin = 180 },
}

-- 转生上限（洗练费用分档的最后一段）
PetEntryConfig.MAX_REBORN = 20

-- 品质表：普通权重合计 1.00，神话石权重合计 1.00
PetEntryConfig.QUALITIES = {
    { Index = 1, Id = "N",   Name = "普通", Hex = "#FFFFFF", WeightNormal = 0.45,  WeightMyth = 0.00, Power = 100,   Effect = "白字" },
    { Index = 2, Id = "R",   Name = "精良", Hex = "#2ECC71", WeightNormal = 0.30,  WeightMyth = 0.00, Power = 300,   Effect = "绿字" },
    { Index = 3, Id = "SR",  Name = "稀有", Hex = "#3498DB", WeightNormal = 0.15,  WeightMyth = 0.25, Power = 800,   Effect = "蓝字" },
    { Index = 4, Id = "SSR", Name = "史诗", Hex = "#9B59B6", WeightNormal = 0.07,  WeightMyth = 0.45, Power = 2000,  Effect = "紫光框" },
    { Index = 5, Id = "UR",  Name = "传说", Hex = "#F39C12", WeightNormal = 0.025, WeightMyth = 0.22, Power = 5000,  Effect = "橙金流光" },
    { Index = 6, Id = "SP",  Name = "神话", Hex = "#E74C3C", WeightNormal = 0.005, WeightMyth = 0.08, Power = 15000, Effect = "红焰+全服播报" },
}

PetEntryConfig.QUALITY_COUNT = #PetEntryConfig.QUALITIES

-- 品质 Id → Index 反查
PetEntryConfig.QUALITY_INDEX = {}
for _, quality in ipairs(PetEntryConfig.QUALITIES) do
    PetEntryConfig.QUALITY_INDEX[quality.Id] = quality.Index
end

-- 保底阈值（单宠独立计数；普通洗练与神话石分开计）
-- 普通：连续 20 次未出紫+ → 第 20 次必出 ≥SSR；连续 60 次未出橙+ → 必出 ≥UR；连续 200 次未出红 → 必出 SP
-- 神话石：连续 15 次未出红 → 必出 SP（出红即重置）
PetEntryConfig.PITY = {
    Normal = { PurpleAt = 20, OrangeAt = 60, RedAt = 200 },
    Myth = { RedAt = 15 },
}

-- 品质索引门限（用于「≥紫」「≥橙」「红」判定）
PetEntryConfig.MIN_QUALITY_SSR = 4
PetEntryConfig.MIN_QUALITY_UR = 5
PetEntryConfig.QUALITY_SP = 6

-- 8 类词条：Tiers[品质Index] = { Min, Max }（Min==Max 表示定值档）
-- Unit: Percent = 小数百分比 / Second = 秒 / Mul = 倍率加算 / Decay = 衰减降低（正数小数）
PetEntryConfig.ENTRIES = {
    {
        Id = "AF_01", EffectLabel = "打工金币", Name = "招财进宝", Category = "Gold", Unit = "Percent",
        Desc = "本宠打工金币加成",
        Tiers = { { 0.03, 0.06 }, { 0.08, 0.12 }, { 0.15, 0.22 }, { 0.25, 0.35 }, { 0.40, 0.55 }, { 0.60, 0.80 } },
    },
    {
        Id = "AF_02", EffectLabel = "打工经验", Name = "天资聪颖", Category = "Exp", Unit = "Percent",
        Desc = "本宠打工经验加成",
        Tiers = { { 0.03, 0.06 }, { 0.08, 0.12 }, { 0.15, 0.22 }, { 0.25, 0.35 }, { 0.40, 0.55 }, { 0.60, 0.80 } },
    },
    {
        Id = "AF_03", EffectLabel = "打工耗时", Name = "迅捷神行", Category = "WorkTimeReduce", Unit = "Second",
        Desc = "本宠打工耗时额外缩减（下限 2.0s）",
        Tiers = { { 0.05, 0.05 }, { 0.10, 0.10 }, { 0.15, 0.15 }, { 0.25, 0.25 }, { 0.40, 0.40 }, { 0.60, 0.60 } },
    },
    {
        Id = "AF_04", EffectLabel = "完美打工倍率", Name = "天生完美", Category = "PerfectMul", Unit = "Mul",
        Desc = "本宠完美打工倍率加算",
        Tiers = { { 0.05, 0.05 }, { 0.10, 0.10 }, { 0.20, 0.20 }, { 0.35, 0.35 }, { 0.55, 0.55 }, { 0.80, 0.80 } },
    },
    {
        Id = "AF_05", EffectLabel = "惊喜礼盒伤害", Name = "礼盒克星", Category = "BoxDamage", Unit = "Percent",
        Desc = "对惊喜礼盒伤害加成（策划要求账号求和）",
        Tiers = { { 0.05, 0.10 }, { 0.12, 0.20 }, { 0.25, 0.35 }, { 0.40, 0.60 }, { 0.70, 1.00 }, { 1.20, 1.50 } },
    },
    {
        Id = "AF_06", EffectLabel = "基础魅力", Name = "万众瞩目", Category = "Charm", Unit = "Percent",
        Desc = "本宠基础魅力百分比提升",
        Tiers = { { 0.03, 0.06 }, { 0.08, 0.12 }, { 0.15, 0.22 }, { 0.25, 0.35 }, { 0.40, 0.55 }, { 0.60, 0.80 } },
    },
    {
        Id = "AF_07", EffectLabel = "四维衰减速度", Name = "自律宝宝", Category = "DecayReduce", Unit = "Decay",
        Desc = "本宠四维衰减速度降低（上限 100%）",
        Tiers = { { 0.10, 0.10 }, { 0.20, 0.20 }, { 0.35, 0.35 }, { 0.50, 0.50 }, { 0.75, 0.75 }, { 1.00, 1.00 } },
    },
    {
        Id = "AF_08", EffectLabel = "离线托管收益", Name = "离线大亨", Category = "Offline", Unit = "Percent",
        Desc = "本宠离线托管收益加成",
        Tiers = { { 0.03, 0.06 }, { 0.08, 0.12 }, { 0.15, 0.22 }, { 0.25, 0.35 }, { 0.40, 0.55 }, { 0.60, 0.80 } },
    },
}

PetEntryConfig.ENTRY_COUNT = #PetEntryConfig.ENTRIES

-- 词条 Id → 配置 / 顺序表（洗练随机选类用顺序表）
PetEntryConfig.ENTRY_BY_ID = {}
PetEntryConfig.ENTRY_ORDER = {}
for index, entry in ipairs(PetEntryConfig.ENTRIES) do
    PetEntryConfig.ENTRY_BY_ID[entry.Id] = entry
    PetEntryConfig.ENTRY_ORDER[index] = entry.Id
end

-- 洗练基础费（按转生阶段分档，策划四、试算表）
PetEntryConfig.POLISH_COST_STAGES = {
    { MaxReborn = 0,  Cost = 50000 },         -- 0 转
    { MaxReborn = 3,  Cost = 500000 },        -- 1~3 转
    { MaxReborn = 7,  Cost = 8000000 },       -- 4~7 转
    { MaxReborn = 11, Cost = 120000000 },     -- 8~11 转
    { MaxReborn = 15, Cost = 2000000000 },    -- 12~15 转
    { MaxReborn = 20, Cost = 25000000000 },   -- 16~20 转
}

-- 锁定规则：锁 N 条 → 金币系数与定魂锁消耗
PetEntryConfig.LOCK_RULES = {
    [0] = { GoldMultiplier = 1,  SoulLockCost = 0 },
    [1] = { GoldMultiplier = 4,  SoulLockCost = 1 },
    [2] = { GoldMultiplier = 16, SoulLockCost = 2 },
    [3] = { GoldMultiplier = 64, SoulLockCost = 4 },
}
PetEntryConfig.MAX_LOCK_COUNT = 3

-- 道具 ID
PetEntryConfig.ITEMS = {
    SoulLock = 8310083,           -- 定魂锁
    MythStone = 8310084,          -- 神话洗练石
    SoulLockFragment = 8310111,   -- 定魂锁碎片（已实体化，原 8320041）
    MythStoneFragment = 8310112,  -- 神话洗练碎片（已实体化，原 8320042）
}

-- 数值精度：0.001 = 0.1%
PetEntryConfig.VALUE_PRECISION = 0.001

-- AF_03 打工时长下限（秒），消费方必须按此截断
PetEntryConfig.MIN_WORK_DURATION = 2.0

-- 洗练单次最多可摇出的槽位数（防止参数越界）
PetEntryConfig.MAX_ROLL_PER_POLISH = PetEntryConfig.SLOT_COUNT

-- ==================== 纯函数 ====================

--- 取某槽位的免费解锁转生数
--- @param slotIndex number 1~4
--- @return number 所需转生数（0 = 默认开启）
function PetEntryConfig.GetSlotUnlockReborn(slotIndex)
    local slot = PetEntryConfig.SLOTS[slotIndex]
    if slot == nil then
        return PetEntryConfig.MAX_REBORN + 1 -- 非法槽位按永不开启处理
    end
    return slot.UnlockReborn
end

--- 按词条 Id 取配置
--- @param entryId string 如 "AF_01"
--- @return table|nil
function PetEntryConfig.GetEntry(entryId)
    if entryId == nil then
        return nil
    end
    return PetEntryConfig.ENTRY_BY_ID[tostring(entryId)]
end

--- 按品质索引取品质配置
--- @param qualityIndex number 1~6
--- @return table|nil
function PetEntryConfig.GetQualityByIndex(qualityIndex)
    return PetEntryConfig.QUALITIES[tonumber(qualityIndex) or 0]
end

--- 按品质 Id 取品质配置
--- @param qualityId string "N"/"R"/"SR"/"SSR"/"UR"/"SP"
--- @return table|nil
function PetEntryConfig.GetQualityById(qualityId)
    local index = PetEntryConfig.QUALITY_INDEX[tostring(qualityId)]
    if index == nil then
        return nil
    end
    return PetEntryConfig.QUALITIES[index]
end

--- 按转生数取洗练基础费
--- @param rebornCount number 转生次数（负数按 0）
--- @return number
function PetEntryConfig.GetBasePolishCost(rebornCount)
    local reborn = tonumber(rebornCount) or 0
    if reborn < 0 then
        reborn = 0
    end
    for _, stage in ipairs(PetEntryConfig.POLISH_COST_STAGES) do
        if reborn <= stage.MaxReborn then
            return stage.Cost
        end
    end
    return PetEntryConfig.POLISH_COST_STAGES[#PetEntryConfig.POLISH_COST_STAGES].Cost
end

--- 取锁定规则
--- @param lockCount number 0~3
--- @return table|nil { GoldMultiplier, SoulLockCost }
function PetEntryConfig.GetLockRule(lockCount)
    local count = tonumber(lockCount) or 0
    if count < 0 or count > PetEntryConfig.MAX_LOCK_COUNT then
        return nil
    end
    return PetEntryConfig.LOCK_RULES[count]
end

--- 摇某一档的词条数值
--- @param entry table 词条配置
--- @param qualityIndex number 品质索引 1~6
--- @param randomFn function|nil 返回 [0,1) 的随机函数；缺省 math.random
--- @return number|nil 数值（已按 0.001 精度四舍五入）
function PetEntryConfig.RollTierValue(entry, qualityIndex, randomFn)
    if type(entry) ~= "table" or type(entry.Tiers) ~= "table" then
        return nil
    end
    local tier = entry.Tiers[tonumber(qualityIndex) or 0]
    if tier == nil then
        return nil
    end
    local rand = randomFn or math.random
    local minValue = tonumber(tier[1]) or 0
    local maxValue = tonumber(tier[2]) or minValue
    local value = minValue
    if maxValue > minValue then
        local roll = tonumber(rand()) or 0
        if roll < 0 then
            roll = 0
        elseif roll >= 1 then
            roll = 0.999999
        end
        value = minValue + (maxValue - minValue) * roll
    end
    local precision = PetEntryConfig.VALUE_PRECISION
    local scaled = 1 / precision
    return math.floor(value * scaled + 0.5) / scaled
end

--- 词条数值转显示文本（UI 直接可用）
--- @param entryId string 词条 Id
--- @param value number 词条数值
--- @return string
function PetEntryConfig.FormatValue(entryId, value)
    local entry = PetEntryConfig.GetEntry(entryId)
    local numberValue = tonumber(value) or 0
    local unit = entry and entry.Unit or "Percent"
    if unit == "Second" then
        return string.format("-%.2fs", numberValue)
    elseif unit == "Mul" then
        return string.format("+%.2fx", numberValue)
    elseif unit == "Decay" then
        return string.format("-%.0f%%", numberValue * 100)
    end
    return string.format("+%.1f%%", numberValue * 100)
end

--- sRGB 单通道 → 线性（UMG FLinearColor 需要线性值）
--- @param channel number 0~1
--- @return number
function PetEntryConfig.SRGBToLinearComponent(channel)
    local c = tonumber(channel) or 0
    if c <= 0.04045 then
        return c / 12.92
    end
    return ((c + 0.055) / 1.055) ^ 2.4
end

--- 品质十六进制色 → 0~1 RGB 三元组
--- @param hex string 如 "#2ECC71"
--- @return table { r, g, b }
function PetEntryConfig.HexToRgb(hex)
    local text = tostring(hex or "#FFFFFF")
    text = string.gsub(text, "#", "")
    if #text ~= 6 then
        return { r = 1, g = 1, b = 1 }
    end
    local r = tonumber(string.sub(text, 1, 2), 16) or 255
    local g = tonumber(string.sub(text, 3, 4), 16) or 255
    local b = tonumber(string.sub(text, 5, 6), 16) or 255
    return { r = r / 255, g = g / 255, b = b / 255 }
end

--- 取品质的 UMG 线性颜色（sRGB→linear 已算好）
--- @param qualityIndex number 1~6
--- @return table { r, g, b, a }
function PetEntryConfig.GetQualityLinearColor(qualityIndex)
    local quality = PetEntryConfig.GetQualityByIndex(qualityIndex)
    local rgb = PetEntryConfig.HexToRgb(quality and quality.Hex or "#FFFFFF")
    return {
        r = PetEntryConfig.SRGBToLinearComponent(rgb.r),
        g = PetEntryConfig.SRGBToLinearComponent(rgb.g),
        b = PetEntryConfig.SRGBToLinearComponent(rgb.b),
        a = 1,
    }
end

return PetEntryConfig
