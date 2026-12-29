-- WorkAreaConfig.lua - 【C 组·打工区 11~20】静态配置（v5 策划 14 页）
-- 10 个区：WorkingArea_11..20，含 名称/转生门槛/等级门槛/基础金币/基础经验/两档掉落
-- 基础金币 35000→1000000，基础经验 7000→200000
-- 掉落道具：8320041 / 8320042 / 8320043 / 8320045 / 8310083 / 8320020 / 8310084
-- 说明：
--   1. 本文件只放静态数值，禁止在业务代码里再写一份；蓝图实例的 BaseWorkGold/BaseWorkExp 必须与本表一致。
--   2. 概率单位是「百分比」（15 表示 15%），由 WorkAreaSystem.RollDrops 统一转成 [0,1]。
--   3. 老 10 区沿用原值（策划原文 A5：老 10 区基础 25,600 金币 / 5,120 经验），
--      只为 GetMaxUnlocked 在 0 转时能回落到 "WorkingArea_10"、以及 D 组算动态金币时有基准。
--   4. WorkingLevelReq = floor(等级门槛 / 10) + 1：旧 UGCPlayerController:SetWorkArea 会把蓝图字段
--      Level 当作「打工等级」和 floor(宠物等级/10)+1 比对（只影响客户端软提示），
--      v5 的权威判定是 WorkAreaSystem.CanEnter（转生 + 原始等级）。两者必须换算一致，否则会出现
--      「CanEnter 允许、客户端却提示等级不足」。老 10 区按资产实测值填 10。

local WorkAreaConfig = {}

-- PlateOffsetZ 为二级矿区工作牌相对 Actor 原点的高度（厘米），不改变交互盒。
-- 近处从 3 米起，距离每增加 1 米，挂点升高 0.30 米，远端保留原高度的 85%。
WorkAreaConfig.MINE_PLATE = { NearZ = 300, RisePerCm = 0.30, FarScale = 0.85 }

-- 0 转时能到的最高区（老区），GetMaxUnlocked 的兜底返回值
WorkAreaConfig.LEGACY_MAX_AREA_ID = "WorkingArea_10"

-- 掉落道具名（仅用于日志 / 界面展示，ItemID 才是权威）
WorkAreaConfig.ITEM_NAMES = {
    [8310111] = "定魂锁碎片",
    [8310112] = "神话洗练碎片",
    [8320043] = "星魂微粒",
    [8310110] = "转生晶石",
    [8320041] = "定魂锁碎片",
    [8320042] = "神话洗练碎片",
    [8320045] = "转生晶石",
    [8310083] = "定魂锁成品",
    [8320020] = "幸运星砂",
    [8310084] = "神话洗练石成品",
}

-- 表 14 的 8320007、8320008 在本项目对应 PetEntryConfig 的 8310083、8310084。
-- 8320041/8320042/8320045 已实体化为 8310111/8310112/8310110，走实体背包存储。
WorkAreaConfig.SAND_ID = 8320020
WorkAreaConfig.MATERIAL_IDS = { [8320043]=true }

-- 离线结算和确认读档共用同一个账本位置，实体成品仍走背包。
function WorkAreaConfig.GetWalletKey(id)
    if id == WorkAreaConfig.SAND_ID then return "SoulWallet", "LuckyStarSand" end
    if WorkAreaConfig.MATERIAL_IDS[id] then return "WorkMaterials", tostring(id) end
end

--- 构造一条掉落配置
--- @param itemId number 道具 ItemID
--- @param count number 数量
--- @param chancePercent number 概率（百分比，15 = 15%）
--- @return table
local function Drop(itemId, count, chancePercent)
    return {
        ItemID = itemId,
        ItemName = WorkAreaConfig.ITEM_NAMES[itemId],
        Count = count,
        ChancePercent = chancePercent,
    }
end

-- 区解锁顺序（由低到高），GetMaxUnlocked 倒序扫描用
WorkAreaConfig.ORDER = {
    "WorkingArea_11",
    "WorkingArea_12",
    "WorkingArea_13",
    "WorkingArea_14",
    "WorkingArea_15",
    "WorkingArea_16",
    "WorkingArea_17",
    "WorkingArea_18",
    "WorkingArea_19",
    "WorkingArea_20",
}

-- 区域配置表：键 = 蓝图名
WorkAreaConfig.AREAS = {
    -- 老 10 区：无转生门槛，等级门槛交给原有 WorkingLevel 体系；这里只提供基准收益
    WorkingArea_10 = {
        AreaId = "WorkingArea_10",
        Index = 10,
        Name = "老10区",
        DisplayName = "10区",
        RebornReq = 0,
        LevelReq = 1,
        WorkingLevelReq = 10,
        BaseGold = 25600,
        BaseExp = 5120,
        IsSupremeArea = false,
        IsLegacy = true,
        Drops = {},
        Remark = "老区基准值（策划原文 A5），仅用于回落与动态金币基准",
    },

    WorkingArea_11 = {
        AreaId = "WorkingArea_11",
        Index = 11,
        PlateOffsetZ = 1200,
        Name = "初级打工区",
        DisplayName = "11区·初级打工区",
        RebornReq = 1,
        LevelReq = 10,
        WorkingLevelReq = 2,
        BaseGold = 35000,
        BaseExp = 7000,
        IsSupremeArea = false,
        Drops = {
            Drop(8310111, 1, 15),
            Drop(8310110, 1, 10),
        },
        Remark = "1转首站，承接老10区(25600)",
    },

    WorkingArea_12 = {
        AreaId = "WorkingArea_12",
        Index = 12,
        PlateOffsetZ = 1400,
        Name = "入门打工区",
        DisplayName = "12区·入门打工区",
        RebornReq = 2,
        LevelReq = 30,
        WorkingLevelReq = 4,
        BaseGold = 52000,
        BaseExp = 10500,
        IsSupremeArea = false,
        Drops = {
            Drop(8310111, 1, 18),
            Drop(8310110, 1, 14),
        },
        Remark = "2转核心产出区",
    },

    WorkingArea_13 = {
        AreaId = "WorkingArea_13",
        Index = 13,
        PlateOffsetZ = 1400,
        Name = "进阶打工区",
        DisplayName = "13区·进阶打工区",
        RebornReq = 3,
        LevelReq = 50,
        WorkingLevelReq = 6,
        BaseGold = 78000,
        BaseExp = 15600,
        IsSupremeArea = false,
        Drops = {
            Drop(8310112, 1, 10),
            Drop(8310110, 2, 12),
        },
        Remark = "开始产出神话洗练碎片",
    },

    WorkingArea_14 = {
        AreaId = "WorkingArea_14",
        Index = 14,
        PlateOffsetZ = 1000,
        Name = "精英工作区",
        DisplayName = "14区·精英工作区",
        RebornReq = 4,
        LevelReq = 80,
        WorkingLevelReq = 9,
        BaseGold = 115000,
        BaseExp = 23000,
        IsSupremeArea = false,
        Drops = {
            Drop(8310112, 1, 13),
            Drop(8320043, 1, 10),
        },
        Remark = "4转开启3号词条槽配套区",
    },

    WorkingArea_15 = {
        AreaId = "WorkingArea_15",
        Index = 15,
        PlateOffsetZ = 1100,
        Name = "高级打工区",
        DisplayName = "15区·高级打工区",
        RebornReq = 5,
        LevelReq = 120,
        WorkingLevelReq = 13,
        BaseGold = 170000,
        BaseExp = 34000,
        IsSupremeArea = false,
        Drops = {
            Drop(8310112, 1, 16),
            Drop(8320043, 1, 14),
        },
        Remark = "5转里程碑核心区",
    },

    WorkingArea_16 = {
        AreaId = "WorkingArea_16",
        Index = 16,
        PlateOffsetZ = 1300,
        Name = "资深打工区",
        DisplayName = "16区·资深打工区",
        RebornReq = 6,
        LevelReq = 200,
        WorkingLevelReq = 21,
        BaseGold = 250000,
        BaseExp = 50000,
        IsSupremeArea = false,
        Drops = {
            Drop(8310083, 1, 4),
            Drop(8320043, 2, 12),
        },
        Remark = "首次直接掉落定魂锁成品",
    },

    WorkingArea_17 = {
        AreaId = "WorkingArea_17",
        Index = 17,
        PlateOffsetZ = 1600,
        Name = "专家打工区",
        DisplayName = "17区·专家打工区",
        RebornReq = 8,
        LevelReq = 350,
        WorkingLevelReq = 36,
        BaseGold = 360000,
        BaseExp = 72000,
        IsSupremeArea = false,
        Drops = {
            Drop(8310083, 1, 6),
            Drop(8310112, 2, 14),
        },
        Remark = "8转开启4号词条槽配套区",
    },

    WorkingArea_18 = {
        AreaId = "WorkingArea_18",
        Index = 18,
        PlateOffsetZ = 1500,
        Name = "大师打工区",
        DisplayName = "18区·大师打工区",
        RebornReq = 10,
        LevelReq = 600,
        WorkingLevelReq = 61,
        BaseGold = 520000,
        BaseExp = 104000,
        IsSupremeArea = false,
        Drops = {
            Drop(8310112, 2, 18),
            Drop(8320043, 3, 15),
        },
        Remark = "10转金焰里程碑核心区",
    },

    WorkingArea_19 = {
        AreaId = "WorkingArea_19",
        Index = 19,
        PlateOffsetZ = 1000,
        Name = "宗师打工区",
        DisplayName = "19区·宗师打工区",
        RebornReq = 12,
        LevelReq = 1000,
        WorkingLevelReq = 101,
        BaseGold = 740000,
        BaseExp = 148000,
        IsSupremeArea = false,
        Drops = {
            Drop(8310112, 3, 18),
            Drop(8320020, 2, 12),
        },
        Remark = "支持免费挂机产出轮盘星砂",
    },

    WorkingArea_20 = {
        AreaId = "WorkingArea_20",
        Index = 20,
        PlateOffsetZ = 1800,
        Name = "王者打工区",
        DisplayName = "20区·王者打工区",
        RebornReq = 15,
        LevelReq = 2000,
        WorkingLevelReq = 201,
        BaseGold = 1000000,
        BaseExp = 200000,
        IsSupremeArea = true,
        Drops = {
            Drop(8310084, 1, 3),
            Drop(8320020, 4, 15),
        },
        Remark = "IsSupremeArea=True，648礼包生效",
    },
}

--- 归一化区域 ID：支持 11 / "11" / "WorkArea_11" / "WorkingArea_11"
--- @param areaId any 区域标识
--- @return string|nil 规范 ID（找不到对应配置时为 nil）
local function NormalizeAreaId(areaId)
    if areaId == nil then
        return nil
    end
    if type(areaId) == "number" then
        local candidate = "WorkingArea_" .. tostring(math.floor(areaId))
        if WorkAreaConfig.AREAS[candidate] ~= nil then
            return candidate
        end
        return nil
    end
    local text = tostring(areaId)
    if WorkAreaConfig.AREAS[text] ~= nil then
        return text
    end
    local digits = string.match(text, "(%d+)$")
    if digits ~= nil then
        local candidate = "WorkingArea_" .. digits
        if WorkAreaConfig.AREAS[candidate] ~= nil then
            return candidate
        end
    end
    return nil
end

--- 取区域配置
--- @param areaId any 区域标识（数字或字符串）
--- @return table|nil cfg 区域配置
--- @return string|nil id 规范区域 ID
function WorkAreaConfig.Get(areaId)
    local id = NormalizeAreaId(areaId)
    if id == nil then
        return nil, nil
    end
    return WorkAreaConfig.AREAS[id], id
end

--- 取全部可解锁区域（11~20，按解锁顺序）
--- @return table 区域配置数组
function WorkAreaConfig.GetAll()
    local list = {}
    for _, id in ipairs(WorkAreaConfig.ORDER) do
        list[#list + 1] = WorkAreaConfig.AREAS[id]
    end
    return list
end

--- 取道具名（仅展示用）
--- @param itemId number 道具 ID
--- @return string 道具名（未知 ID 返回 tostring）
function WorkAreaConfig.GetItemName(itemId)
    return WorkAreaConfig.ITEM_NAMES[itemId] or tostring(itemId)
end

return WorkAreaConfig
