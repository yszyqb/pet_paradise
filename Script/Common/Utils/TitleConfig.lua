-- TitleConfig.lua - 【E 组·称号与属性】静态配置（v5 策划 20 页）
-- 20 个称号：YueKa / PaiHangBan / RankCharm1 / RankCP1 / Rebirth_5/10/15/20 /
--            Dex_5/10/15 / Guide_7D / Affix_Red1 / Affix_Red4 / Star_Max1 /
--            Social_100 / Sign_30 / Pass_68 / VIP_198 / VIP_648
--
-- 双轨生效（策划 20 页 A5）：
--   ① Collect（收集永久属性）：只要解锁就写入账号加算池，无需佩戴。
--      3 个动态排行榜称号只在「保持第 1 名」期间生效，掉榜由 TitleSystem 撤销。
--   ② Wear（佩戴专属属性）：当前头顶佩戴的 1 个称号额外写入一条池来源。
--
-- 🔴 数值口径
--   Collect / Wear 里的键必须严格是 BonusPool.CAT 的分类名；
--   池里放不下的一次性效果（四维上限、播报、双倍概率等）统一放在 Special，
--   由消费方按需读取，不会写进加算池。
--   「减免类」一律存正数幅值：PolishCostReduce = 0.03 表示 -3%，
--   WorkTimeReduce = 0.1 表示 -0.1 秒（与 BonusPool.CAT 注释一致，消费方自行做减法）。
--
-- 🔴 策划审计值（A29）只作对照，不参与任何结算：
--   金币 +100% / 经验 +87% / 魅力 +38% / 礼盒伤害 +45% / 洗练费 -3% / 助力上限 +2
--   本表逐条录入原文数值后实际汇总为 99% / 74% / 28% / 45% / -3% / +2，
--   差额来自原文本身（Dex_5「四维上限 +10」不是池分类，经验与魅力两处也对不上），
--   具体见 TitleSystem.AuditCollect() 的逐项对照输出。

local TitleConfig = {}

TitleConfig.STATE_PERMANENT = "永久"
TitleConfig.STATE_DYNAMIC = "动态"

-- 加法池分类 → UI 文案与展示单位
local CAT_TEXT = {
    Gold = { Label = "金币", Kind = "Percent" },
    Exp = { Label = "经验", Kind = "Percent" },
    Charm = { Label = "魅力", Kind = "Percent" },
    BoxDamage = { Label = "礼盒伤害", Kind = "Percent" },
    DropRate = { Label = "掉落率", Kind = "Percent" },
    Offline = { Label = "离线收益", Kind = "Percent" },
    PolishCostReduce = { Label = "词条洗练消耗", Kind = "Reduce" },
    WorkTimeReduce = { Label = "打工耗时", Kind = "SecondReduce" },
    PerfectMul = { Label = "完美倍率", Kind = "Mul" },
    DecayReduce = { Label = "四维衰减", Kind = "Reduce" },
    BoostLimitAdd = { Label = "每日助力次数", Kind = "Count" },
}

-- 非池类一次性效果 → UI 文案
local SPECIAL_TEXT = {
    AttrCapAdd = { Label = "四维上限", Kind = "CountInt" },
    CareRestoreAdd = { Label = "免费护理恢复量", Kind = "CountInt" },
    BoxDoubleChance = { Label = "攻击礼盒双倍概率", Kind = "Percent" },
    AssistGold = { Label = "助力他人获得金币", Kind = "Percent" },
    GlobalBroadcast = { Label = "全服进场播报", Kind = "Flag" },
}

--- 去掉多余小数：5 → "5"，5.5 → "5.5"
--- @param value number 数值
--- @return string 文本
local function TrimNumber(value)
    local text = string.format("%.1f", tonumber(value) or 0)
    if string.sub(text, -2) == ".0" then
        return string.sub(text, 1, -3)
    end
    return text
end

--- 把一条加成渲染成中文文案
--- @param category string 池分类
--- @param value number 数值
--- @return string|nil 文案，未知分类返回 nil
local function FormatBonus(category, value)
    local meta = CAT_TEXT[category]
    if meta == nil then
        return nil
    end
    local number = tonumber(value) or 0
    if meta.Kind == "Percent" then
        return meta.Label .. " +" .. TrimNumber(number * 100) .. "%"
    elseif meta.Kind == "Reduce" then
        return meta.Label .. " -" .. TrimNumber(number * 100) .. "%"
    elseif meta.Kind == "SecondReduce" then
        return meta.Label .. " -" .. TrimNumber(number) .. "s"
    elseif meta.Kind == "Mul" then
        return meta.Label .. " +" .. TrimNumber(number) .. "x"
    elseif meta.Kind == "Count" then
        return meta.Label .. " +" .. TrimNumber(number) .. " 次"
    end
    return meta.Label .. " +" .. TrimNumber(number)
end

--- 把 Special 里的一条效果渲染成中文文案
--- @param category string 特殊项
--- @param value number 数值
--- @return string|nil 文案，未知项返回 nil
local function FormatSpecial(category, value)
    local meta = SPECIAL_TEXT[category]
    if meta == nil then
        return nil
    end
    local number = tonumber(value) or 0
    if meta.Kind == "Flag" then
        return meta.Label
    elseif meta.Kind == "Percent" then
        return meta.Label .. " +" .. TrimNumber(number * 100) .. "%"
    end
    return meta.Label .. " +" .. TrimNumber(number)
end

--- 把一整张加成表渲染成「金币 +5%、经验 +5%」
--- @param bonusTable table|nil 加成表
--- @return string 文案（无内容时返回空串）
function TitleConfig.BuildBonusText(bonusTable)
    if type(bonusTable) ~= "table" then
        return ""
    end
    local parts = {}
    -- 固定顺序输出，避免 pairs 顺序抖动导致 UI 文案乱序
    for _, category in ipairs({
        "Gold", "Exp", "Charm", "BoxDamage", "DropRate", "Offline",
        "PolishCostReduce", "WorkTimeReduce", "PerfectMul", "DecayReduce", "BoostLimitAdd",
    }) do
        if bonusTable[category] ~= nil then
            local text = FormatBonus(category, bonusTable[category])
            if text ~= nil then
                parts[#parts + 1] = text
            end
        end
    end
    return table.concat(parts, "、")
end

--- 把 Special 表渲染成中文文案
--- @param specialTable table|nil 特殊效果表
--- @return string 文案（无内容时返回空串）
function TitleConfig.BuildSpecialText(specialTable)
    if type(specialTable) ~= "table" then
        return ""
    end
    local parts = {}
    for _, category in ipairs({ "AttrCapAdd", "CareRestoreAdd", "BoxDoubleChance", "AssistGold", "GlobalBroadcast" }) do
        if specialTable[category] ~= nil then
            local text = FormatSpecial(category, specialTable[category])
            if text ~= nil then
                parts[#parts + 1] = text
            end
        end
    end
    return table.concat(parts, "、")
end

--- 单条加成的展示文案（供详情面板逐行使用）
--- @param category string 池分类
--- @param value number 数值
--- @return string|nil
TitleConfig.FormatBonus = FormatBonus

--- 20 个称号配置（顺序即界面默认排序）
TitleConfig.LIST = {
    {
        Key = "YueKa", Name = "打工皇帝", Category = "商业化",
        Obtain = "购买过月卡永久激活（沿用旧逻辑）",
        Duration = TitleConfig.STATE_PERMANENT, Dynamic = false,
        Collect = { Gold = 0.05, Exp = 0.05 },
        Wear = { WorkTimeReduce = 0.1 },
        Visual = "金边白底",
        Role = "原无属性，现补齐强感知增益",
        IconPath = "/pet_paradise/TuPian/ChenHao/c555",
    },
    {
        Key = "PaiHangBan", Name = "金币收割机", Category = "实时排行",
        Obtain = "财富霸主榜（榜 3）实时排名第 1",
        Duration = TitleConfig.STATE_DYNAMIC, Dynamic = true, RankSlot = 3,
        Collect = { Gold = 0.15 },
        Wear = { Gold = 0.10 },
        WearNote = "礼盒金币 +10%",
        Visual = "黄金流光+皇冠",
        Role = "原三榜混用，现细化专归榜 3",
        IconPath = "/pet_paradise/TuPian/ChenHao/c666",
    },
    {
        Key = "RankCharm1", Name = "绝世星宠主", Category = "实时排行",
        Obtain = "星宠魅力榜（榜 4）实时排名第 1",
        Duration = TitleConfig.STATE_DYNAMIC, Dynamic = true, RankSlot = 4,
        Collect = { Charm = 0.15 },
        Wear = { PerfectMul = 0.2 },
        Visual = "粉紫星光特效",
        Role = "补齐榜 4 第 1 专属排面",
    },
    {
        Key = "RankCP1", Name = "乐园战神", Category = "实时排行",
        Obtain = "玩家战力榜（榜 5）实时排名第 1",
        Duration = TitleConfig.STATE_DYNAMIC, Dynamic = true, RankSlot = 5,
        Collect = { BoxDamage = 0.20 },
        Wear = {},
        WearSpecial = { BoxDoubleChance = 0.10 },
        Visual = "赤红烈焰特效",
        Role = "补齐榜 5 第 1 专属排面",
    },
    {
        Key = "Rebirth_5", Name = "初露锋芒", Category = "转生成就",
        Obtain = "拥有任意 1 只宠物达到 5 转",
        Duration = TitleConfig.STATE_PERMANENT, Dynamic = false,
        Collect = { Gold = 0.04, Exp = 0.04 },
        Wear = { Exp = 0.05 },
        Visual = "银辉流光",
        Role = "5 转里程碑",
    },
    {
        Key = "Rebirth_10", Name = "十转金身", Category = "转生成就",
        Obtain = "拥有任意 1 只宠物达到 10 转",
        Duration = TitleConfig.STATE_PERMANENT, Dynamic = false,
        Collect = { Gold = 0.06, Exp = 0.06 },
        Wear = { Gold = 0.08 },
        Visual = "金焰环绕",
        Role = "10 转大里程碑",
    },
    {
        Key = "Rebirth_15", Name = "紫霄神主", Category = "转生成就",
        Obtain = "拥有任意 1 只宠物达到 15 转",
        Duration = TitleConfig.STATE_PERMANENT, Dynamic = false,
        Collect = { Gold = 0.08, Exp = 0.08 },
        Wear = { Gold = 0.10, Exp = 0.10 },
        Visual = "紫霄雷纹",
        Role = "15 转老玩家跃迁标杆",
    },
    {
        Key = "Rebirth_20", Name = "混沌至尊", Category = "转生成就",
        Obtain = "拥有任意 1 只宠物达到 20 转",
        Duration = TitleConfig.STATE_PERMANENT, Dynamic = false,
        Collect = { Gold = 0.12, Exp = 0.12 },
        Wear = { Gold = 0.15, WorkTimeReduce = 0.2 },
        Visual = "混沌七彩动态",
        Role = "版本终极养成炫耀称号",
    },
    {
        Key = "Dex_5", Name = "图鉴达人", Category = "图鉴成就",
        Obtain = "宠物图鉴里程碑达到 5 级",
        Duration = TitleConfig.STATE_PERMANENT, Dynamic = false,
        Collect = { Charm = 0.05 },
        Special = { AttrCapAdd = 10 },
        Wear = {},
        WearSpecial = { CareRestoreAdd = 10 },
        Visual = "翠绿叶片光效",
        Role = "中期收集荣誉",
    },
    {
        Key = "Dex_10", Name = "百兽宗师", Category = "图鉴成就",
        Obtain = "宠物图鉴里程碑达到 10 级",
        Duration = TitleConfig.STATE_PERMANENT, Dynamic = false,
        Collect = { Gold = 0.06, Charm = 0.08 },
        Wear = { DropRate = 0.08 },
        Visual = "蔚蓝星环光效",
        Role = "中高阶收集荣誉",
    },
    {
        Key = "Dex_15", Name = "万物造物主", Category = "图鉴成就",
        Obtain = "宠物图鉴里程碑达到 15 级",
        Duration = TitleConfig.STATE_PERMANENT, Dynamic = false,
        Collect = { Gold = 0.10, Exp = 0.10, Charm = 0.10 },
        Wear = { Gold = 0.12, DropRate = 0.15 },
        Visual = "圣光羽翼动态",
        Role = "图鉴满级毕业称号",
    },
    {
        Key = "Guide_7D", Name = "乐园开拓者", Category = "新手成长",
        Obtain = "完成 7 日新手成长指引终极任务",
        Duration = TitleConfig.STATE_PERMANENT, Dynamic = false,
        Collect = { Gold = 0.03, Exp = 0.03 },
        Wear = { BoxDamage = 0.15 },
        Visual = "暖阳橙光",
        Role = "7 日留存零氪必得",
    },
    {
        Key = "Affix_Red1", Name = "欧皇降世", Category = "词条成就",
        Obtain = "任意宠物洗出首条红色神话词条",
        Duration = TitleConfig.STATE_PERMANENT, Dynamic = false,
        Collect = { PolishCostReduce = 0.03, BoxDamage = 0.05 },
        Wear = { PolishCostReduce = 0.05 },
        Visual = "赤金锦鲤光效",
        Role = "鼓励洗练词条",
    },
    {
        Key = "Affix_Red4", Name = "四红天命人", Category = "词条成就",
        Obtain = "单只宠物同时拥有 4 条红色神话词条",
        Duration = TitleConfig.STATE_PERMANENT, Dynamic = false,
        Collect = { Gold = 0.08, BoxDamage = 0.15 },
        Wear = { Charm = 0.15 },
        Visual = "炽红神炎动态",
        Role = "终极欧皇/大 R 毕业象征",
    },
    {
        Key = "Star_Max1", Name = "星魂主宰", Category = "升星成就",
        Obtain = "拥有任意 1 只满 5 星宠物",
        Duration = TitleConfig.STATE_PERMANENT, Dynamic = false,
        Collect = { Gold = 0.06, Exp = 0.06 },
        Wear = { PerfectMul = 0.15 },
        Visual = "星河旋转特效",
        Role = "激励宠物升星",
    },
    {
        Key = "Social_100", Name = "热心好邻居", Category = "社交活跃",
        Obtain = "累计为其他玩家打工宠物助力 100 次",
        Duration = TitleConfig.STATE_PERMANENT, Dynamic = false,
        Collect = { BoostLimitAdd = 2, Gold = 0.03 },
        Wear = {},
        WearSpecial = { AssistGold = 0.15 },
        Visual = "粉红爱心气泡",
        Role = "强力驱动 4 人房互助",
    },
    {
        Key = "Sign_30", Name = "乐园常驻民", Category = "活跃签到",
        Obtain = "30 日月度签到累计签到满 30 天",
        Duration = TitleConfig.STATE_PERMANENT, Dynamic = false,
        Collect = { Exp = 0.05, Offline = 0.05 },
        Wear = { Offline = 0.10 },
        Visual = "淡蓝晴空边框",
        Role = "30 日长线留存奖励",
    },
    {
        Key = "Pass_68", Name = "万殿之主", Category = "神殿成就",
        PlateKey = "TempleAll", -- 沿用永久称号存档键，图鉴与头顶共用新牌面。
        Obtain = "解锁所有神殿（每座至少 1 级）",
        Duration = TitleConfig.STATE_PERMANENT, Dynamic = false,
        Collect = { Gold = 0.05, Charm = 0.05 },
        Wear = { Gold = 0.08 },
        Visual = "星河鹊桥特效",
        Role = "全神殿解锁奖励",
    },
    {
        Key = "VIP_198", Name = "黄金赞助人", Category = "累计消费",
        ShopSpendTargetCoins = 1980,
        Duration = TitleConfig.STATE_PERMANENT, Dynamic = false,
        Collect = { Gold = 0.08, Offline = 0.08 },
        Wear = { Exp = 0.10, DropRate = 0.05 },
        Visual = "尊贵黑金流光",
        Role = "商店累计消费 198 元档",
    },
    {
        Key = "VIP_648", Name = "星海大亨", Category = "累计消费",
        ShopSpendTargetCoins = 6480,
        Duration = TitleConfig.STATE_PERMANENT, Dynamic = false,
        Collect = { Gold = 0.15, Exp = 0.15, BoxDamage = 0.25 },
        Wear = { Gold = 0.15 },
        WearSpecial = { GlobalBroadcast = 1 },
        Visual = "至尊紫金龙纹",
        Role = "大 R 顶级排面",
    },
}

-- 索引与分组（加载期建一次，运行期只读）
local Index = {}
local Keys = {}
local PermanentList = {}
local DynamicList = {}
for orderIndex, entry in ipairs(TitleConfig.LIST) do
    entry.Order = orderIndex
    -- 只描述商店实付门槛，按绿洲币累计，显示时才换算；不以充值记录推导进度。
    if entry.ShopSpendTargetCoins then
        local coins = entry.ShopSpendTargetCoins
        entry.Obtain = string.format("商店累计消费达到 %d 元（%d 绿洲币）", coins / 10, coins)
    end
    entry.Collect = entry.Collect or {}
    entry.Wear = entry.Wear or {}
    entry.Special = entry.Special or {}
    entry.WearSpecial = entry.WearSpecial or {}
    Index[entry.Key] = entry
    Keys[#Keys + 1] = entry.Key
    if entry.Dynamic then
        DynamicList[#DynamicList + 1] = entry
    else
        PermanentList[#PermanentList + 1] = entry
    end
end

TitleConfig.INDEX = Index
TitleConfig.KEY_LIST = Keys
TitleConfig.PERMANENT_LIST = PermanentList
TitleConfig.DYNAMIC_LIST = DynamicList

-- 界面页签顺序（按分类）
TitleConfig.CATEGORY_ORDER = {
    "商业化", "实时排行", "转生成就", "图鉴成就", "新手成长",
    "词条成就", "升星成就", "社交活跃", "活跃签到", "神殿成就", "累计消费",
}

-- 策划审计值（A29 原文），只用于对照输出，禁止用于结算
TitleConfig.AUDIT = {
    Gold = 1.00,
    Exp = 0.87,
    Charm = 0.38,
    BoxDamage = 0.45,
    PolishCostReduce = 0.03,
    BoostLimitAdd = 2,
}

--- 取一条称号配置
--- @param key string 称号 Key
--- @return table|nil 配置
function TitleConfig.Get(key)
    if key == nil then
        return nil
    end
    return Index[tostring(key)]
end

--- 判断 key 是否合法
--- @param key string 称号 Key
--- @return boolean
function TitleConfig.Has(key)
    return TitleConfig.Get(key) ~= nil
end

--- 判断是否动态排行榜称号
--- @param key string 称号 Key
--- @return boolean
function TitleConfig.IsDynamic(key)
    local entry = TitleConfig.Get(key)
    return entry ~= nil and entry.Dynamic == true
end

--- 收集永久属性的展示文案
--- @param key string 称号 Key
--- @return string
function TitleConfig.GetCollectText(key)
    local entry = TitleConfig.Get(key)
    if entry == nil then
        return ""
    end
    local texts = {}
    local bonusText = TitleConfig.BuildBonusText(entry.Collect)
    if bonusText ~= "" then
        texts[#texts + 1] = bonusText
    end
    local specialText = TitleConfig.BuildSpecialText(entry.Special)
    if specialText ~= "" then
        texts[#texts + 1] = specialText
    end
    return table.concat(texts, "、")
end

--- 佩戴专属属性的展示文案
--- @param key string 称号 Key
--- @return string
function TitleConfig.GetWearText(key)
    local entry = TitleConfig.Get(key)
    if entry == nil then
        return ""
    end
    local texts = {}
    local bonusText = TitleConfig.BuildBonusText(entry.Wear)
    if bonusText ~= "" then
        texts[#texts + 1] = bonusText
    end
    local specialText = TitleConfig.BuildSpecialText(entry.WearSpecial)
    if specialText ~= "" then
        texts[#texts + 1] = specialText
    end
    return table.concat(texts, "、")
end

return TitleConfig
