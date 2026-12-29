--- 全 33 宠统一主配置表与（2）期跨期兼容性配置真源
--- 绕开存在历史名称/路径错位的 Customized/PetData.json，不修改游戏工程老表
local PetMasterConfig = {}

PetMasterConfig.WAREHOUSE_SLOT_COUNT = 36

--- 跨期独立上线开关与（3）期老道具等值映射配置
PetMasterConfig.Phase2CompatConfig = {
    -- 星魂 3/4/5 星解锁门槛模式：false=独立先上用宠物等级；true=(1)期转生上线后切回转生阶数
    UseRebirthGateForStar = false,
    StarLevelGates = { [1] = 1, [2] = 1, [3] = 50, [4] = 80, [5] = 100 },
    StarRebirthGates = { [1] = 0, [2] = 0, [3] = 7, [4] = 11, [5] = 14 },
    -- (3)期新道具切换开关：false=自动替换为等值老道具；true=(3)期上线后发放原 ItemID
    UsePhase3Items = false,
    -- 全部 S1 新宠已完成正式美术资产导入，关闭占位代理开关
    USE_PROXY_FOR_UNREADY_PETS = false,
}

--- （3）期未上线道具 → （2）期等值老道具映射表（严格对齐 10 绿洲币 = 1 元锚点）
PetMasterConfig.Phase3ItemFallbackMap = {
    [8320001] = { -- 星辉直升丹 (60 币)
        { itemId = 8310008, count = 1, name = "等级经验卡小" },
        { itemId = 8310071, count = 1, name = "扫荡卡" },
    },
    [8320003] = { -- 时空聚宝令 (80 币)
        { itemId = 8310071, count = 8, name = "扫荡卡" },
    },
    [8320004] = { -- 超级时空聚宝令 (280 币)
        { itemId = 8310015, count = 1, name = "打工收益卡" },
        { itemId = 8310012, count = 1, name = "打工翻倍卡" },
        { itemId = 8310071, count = 6, name = "扫荡卡" },
    },
    [8320007] = { -- 定魂锁 (已实体化 -> 8310083)
        { itemId = 8310083, count = 1, name = "定魂锁" },
    },
    [8320008] = { -- 神话洗练石 (已实体化 -> 8310084)
        { itemId = 8310084, count = 1, name = "神话洗练石" },
    },
    [8320009] = { -- 转生保级符 (已实体化 -> 8310085)
        { itemId = 8310085, count = 1, name = "转生保级符" },
    },
    [8320012] = { -- 魅力皇冠 (60 币)
        { itemId = 8310077, count = 10, name = "花束" },
    },
}

--- 5 大宠物档次数值配置（严格对齐在线策划案 23_新增_宠物档次与属性成长（2））
PetMasterConfig.TierConfig = {
    Tier_1 = {
        TierId = "Tier_1",
        DisplayName = "萌趣伙伴",
        ColorHex = "#2ECC71",
        ColorRGBA = { R = 0.180, G = 0.800, B = 0.443, A = 1.0 },
        CharmBase = 100,
        CharmPerLevel = 100,
        StatusMaxBase = 100,
        StatusMaxPer10Lv = 0,
        WorkGoldBase = 0.0,
        WorkExpBase = 0.0,
        WorkBonusPer10Lv = 0.0,
        RebirthExtraMul = 1.00,
        Order = 1,
    },
    Tier_2 = {
        TierId = "Tier_2",
        DisplayName = "灵韵珍宠",
        ColorHex = "#3498DB",
        ColorRGBA = { R = 0.204, G = 0.596, B = 0.859, A = 1.0 },
        CharmBase = 300,
        CharmPerLevel = 130,
        StatusMaxBase = 110,
        StatusMaxPer10Lv = 1,
        WorkGoldBase = 0.10,
        WorkExpBase = 0.10,
        WorkBonusPer10Lv = 0.0010,
        RebirthExtraMul = 1.05,
        Order = 2,
    },
    Tier_3 = {
        TierId = "Tier_3",
        DisplayName = "祥瑞灵兽",
        ColorHex = "#9B59B6",
        ColorRGBA = { R = 0.608, G = 0.349, B = 0.714, A = 1.0 },
        CharmBase = 500,
        CharmPerLevel = 160,
        StatusMaxBase = 120,
        StatusMaxPer10Lv = 2,
        WorkGoldBase = 0.20,
        WorkExpBase = 0.20,
        WorkBonusPer10Lv = 0.0015,
        RebirthExtraMul = 1.10,
        Order = 3,
    },
    Tier_4 = {
        TierId = "Tier_4",
        DisplayName = "星耀幻兽",
        ColorHex = "#F39C12",
        ColorRGBA = { R = 0.953, G = 0.612, B = 0.071, A = 1.0 },
        CharmBase = 650,
        CharmPerLevel = 190,
        StatusMaxBase = 130,
        StatusMaxPer10Lv = 3,
        WorkGoldBase = 0.30,
        WorkExpBase = 0.30,
        WorkBonusPer10Lv = 0.0020,
        RebirthExtraMul = 1.15,
        Order = 4,
    },
    Tier_5 = {
        TierId = "Tier_5",
        DisplayName = "混沌至尊",
        ColorHex = "#E74C3C",
        ColorRGBA = { R = 0.906, G = 0.298, B = 0.235, A = 1.0 },
        CharmBase = 1500,
        CharmPerLevel = 320,
        StatusMaxBase = 150,
        StatusMaxPer10Lv = 5,
        WorkGoldBase = 0.50,
        WorkExpBase = 0.50,
        WorkBonusPer10Lv = 0.0030,
        RebirthExtraMul = 1.25,
        Order = 5,
    },
}

--- 全 30 只宠物主配置列表（22 只存量实查宠物 + 8 只 S1 轮盘新宠）
PetMasterConfig.Pets = {
    -- ==================== Tier_1 萌趣伙伴（12 只：金币池 11 只 + 新手牛来） ====================
    {
        PetKey = "1002",
        PoolId = 1002,
        ModelName = "AlpaceB",
        DisplayName = "小黑",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/Alpaca/AlpaceB.AlpaceB_C",
        IconPath = "TuPian/TouXiang/brown_alpaca.brown_alpaca",
        TierId = "Tier_1",
        RarityGroup = "N_R",
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = { "PastureFirst", "FullGarden" },
        Passive = { Type = "SingleWorkGoldAdd", Value = 0.04, Scope = "SinglePet" },
    },
    {
        PetKey = "1003",
        PoolId = 1003,
        ModelName = "CatA",
        DisplayName = "云喵",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/Cat/CatA.CatA_C",
        IconPath = "TuPian/TouXiang/white_cat.white_cat",
        TierId = "Tier_1",
        RarityGroup = "N_R",
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = { "PastureFirst", "FullGarden" },
        Passive = { Type = "SingleCharmAdd", Value = 0.05, Scope = "SinglePet" },
    },
    {
        PetKey = "1004",
        PoolId = 1004,
        ModelName = "CatB",
        DisplayName = "布丁",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/Cat/CatB.CatB_C",
        IconPath = "TuPian/TouXiang/calico_cat.calico_cat",
        TierId = "Tier_1",
        RarityGroup = "N_R",
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = { "PastureFirst", "FullGarden" },
        Passive = { Type = "SingleOfflineIncomeAdd", Value = 0.05, Scope = "SinglePet" },
    },
    {
        PetKey = "1005",
        PoolId = 1005,
        ModelName = "chickA",
        DisplayName = "啾咪",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/chike/chickA.chickA_C",
        IconPath = "TuPian/TouXiang/chick.chick",
        TierId = "Tier_1",
        RarityGroup = "N_R",
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = { "FullGarden" },
        Passive = { Type = "SingleWorkExpAdd", Value = 0.04, Scope = "SinglePet" },
    },
    {
        PetKey = "1006",
        PoolId = 1006,
        ModelName = "chicke",
        DisplayName = "奶啾啾",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/chike/chicken.chicken_C",
        IconPath = "TuPian/TouXiang/chicken.chicken",
        TierId = "Tier_1",
        RarityGroup = "N_R",
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = { "FullGarden" },
        Passive = { Type = "SingleWorkGoldAdd", Value = 0.04, Scope = "SinglePet" },
    },
    {
        PetKey = "1007",
        PoolId = 1007,
        ModelName = "COW",
        DisplayName = "奶墩",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/COW/COW.COW_C",
        IconPath = "TuPian/TouXiang/cow.cow",
        TierId = "Tier_1",
        RarityGroup = "N_R",
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = { "PastureFirst", "FullGarden" },
        Passive = { Type = "StatusDecayReduce", Value = 0.06, Scope = "SinglePet" },
    },
    {
        PetKey = "1008",
        PoolId = 1008,
        ModelName = "horseA",
        DisplayName = "小马",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/horse/horseA.horseA_C",
        IconPath = "TuPian/TouXiang/brown_horse.brown_horse",
        TierId = "Tier_1",
        RarityGroup = "N_R",
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = { "FullGarden" },
        Passive = { Type = "SingleWorkTimeReduce", Value = 0.3, Scope = "SinglePet" },
    },
    {
        PetKey = "1009",
        PoolId = 1009,
        ModelName = "sheepA",
        DisplayName = "棉花咩",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/sheep/sheepA.sheepA_C",
        IconPath = "TuPian/TouXiang/pink_sheep.pink_sheep",
        TierId = "Tier_1",
        RarityGroup = "N_R",
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = { "FullGarden" },
        Passive = { Type = "SingleCharmAdd", Value = 0.05, Scope = "SinglePet" },
    },
    {
        PetKey = "1010",
        PoolId = 1010,
        ModelName = "horseB",
        DisplayName = "老马",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/horse/horseB.horseB_C",
        IconPath = "TuPian/TouXiang/white_horse.white_horse",
        TierId = "Tier_1",
        RarityGroup = "N_R",
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = { "FullGarden" },
        Passive = { Type = "SingleWorkExpAdd", Value = 0.04, Scope = "SinglePet" },
    },
    {
        PetKey = "1011",
        PoolId = 1011,
        ModelName = "sheepC",
        DisplayName = "小咩",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/sheep/sheepC.sheepC_C",
        IconPath = "TuPian/TouXiang/brown_sheep.brown_sheep",
        TierId = "Tier_1",
        RarityGroup = "N_R",
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = { "FullGarden" },
        Passive = { Type = "StatusDecayReduce", Value = 0.06, Scope = "SinglePet" },
    },
    {
        PetKey = "1012",
        PoolId = 1012,
        ModelName = "rabbitA",
        DisplayName = "雪兔",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/rabbit/rabbitA.rabbitA_C",
        IconPath = "TuPian/TouXiang/white_rabbit.white_rabbit",
        TierId = "Tier_1",
        RarityGroup = "N_R",
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = { "PastureFirst", "FullGarden" },
        Passive = { Type = "SingleWorkTimeReduce", Value = 0.3, Scope = "SinglePet" },
    },
    {
        PetKey = "5005",
        PoolId = 5005,
        ModelName = "nuilai1",
        DisplayName = "牛来",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/nuilai/nuilai1.nuilai1_C",
        IconPath = "TuPian/TouXiang/nuilai.nuilai",
        TierId = "Tier_1",
        RarityGroup = "N_R",
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = { "FullGarden" },
        Passive = { Type = "SingleWorkGoldAndExpAdd", Value = 0.04, Scope = "SinglePet" },
    },

    -- ==================== Tier_2 灵韵珍宠（4 只：显式保留老宠 500/+150 魅力保底） ====================
    {
        PetKey = "4000",
        PoolId = 4000,
        ModelName = "CS",
        DisplayName = "栗鼠",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/CS/CSA.CSA_C",
        IconPath = "TuPian/TouXiang/hamster.hamster",
        TierId = "Tier_2",
        RarityGroup = "SR",
        CharmBaseOverride = 500,
        CharmPerLevelOverride = 150,
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = {},
        Passive = { Type = "SingleOfflineIncomeAdd", Value = 0.08, Scope = "SinglePet" },
    },
    {
        PetKey = "5002",
        PoolId = 5002,
        ModelName = "QL",
        DisplayName = "小青龙",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/QL/QLA.QLA_C",
        IconPath = "TuPian/TouXiang/green_dragon.green_dragon",
        TierId = "Tier_2",
        RarityGroup = "SSR",
        CharmBaseOverride = 500,
        CharmPerLevelOverride = 150,
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = { "ThreeSpirits" },
        Passive = { Type = "SingleWorkGoldAdd", Value = 0.07, Scope = "SinglePet" },
    },
    {
        PetKey = "5000",
        PoolId = 5000,
        ModelName = "BH",
        DisplayName = "白虎",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/BH/BHA.BHA_C",
        IconPath = "TuPian/TouXiang/white_tiger.white_tiger",
        TierId = "Tier_2",
        RarityGroup = "SSR",
        CharmBaseOverride = 500,
        CharmPerLevelOverride = 150,
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = { "ThreeSpirits" },
        Passive = { Type = "SingleWorkTimeReduce", Value = 0.5, Scope = "SinglePet" },
    },
    {
        PetKey = "5001",
        PoolId = 5001,
        ModelName = "HL",
        DisplayName = "绯月",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/HL/HLA.HLA_C",
        IconPath = "TuPian/TouXiang/fox.fox",
        TierId = "Tier_2",
        RarityGroup = "SSR",
        CharmBaseOverride = 500,
        CharmPerLevelOverride = 150,
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = { "ThreeSpirits" },
        Passive = { Type = "SingleCharmAdd", Value = 0.08, Scope = "SinglePet" },
    },

    -- ==================== Tier_3 祥瑞灵兽（山海 5 宠，每级魅力升至 +160；5006 奶泡蛙已移除） ====================
    {
        PetKey = "5007",
        PoolId = 5007,
        ModelName = "Wolf",
        DisplayName = "啸月狼",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/Wolf/WolfA.WolfA_C",
        IconPath = "Asset/TuPian/TouXiang/T_Wolf_Icon.T_Wolf_Icon",
        TierId = "Tier_3",
        RarityGroup = "SSR",
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = { "ShanHai" },
        Passive = { Type = "SingleWorkExpAdd", Value = 0.10, Scope = "SinglePet" },
    },
    {
        PetKey = "5008",
        PoolId = 5008,
        ModelName = "Xuanwu",
        DisplayName = "玄武",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/Xuanwu/XuanwuA.XuanwuA_C",
        IconPath = "Asset/TuPian/TouXiang/T_Xuanwu_Icon.T_Xuanwu_Icon",
        TierId = "Tier_3",
        RarityGroup = "SSR",
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = { "ShanHai" },
        Passive = { Type = "StatusDecayReduce", Value = 0.15, Scope = "SinglePet" },
    },
    {
        PetKey = "5009",
        PoolId = 5009,
        ModelName = "Kingfisher",
        DisplayName = "翠小羽",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/Kingfisher/KingfisherA.KingfisherA_C",
        IconPath = "Asset/TuPian/TouXiang/T_Kingfisher_Icon.T_Kingfisher_Icon",
        TierId = "Tier_3",
        RarityGroup = "SSR",
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = { "ShanHai" },
        Passive = { Type = "SingleCharmAdd", Value = 0.12, Scope = "SinglePet" },
    },
    {
        PetKey = "5010",
        PoolId = 5010,
        ModelName = "Shark",
        DisplayName = "潮流鲨",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/Shark/SharkA.SharkA_C",
        IconPath = "Asset/TuPian/TouXiang/T_Shark_Icon.T_Shark_Icon",
        TierId = "Tier_3",
        RarityGroup = "SSR",
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = { "ShanHai" },
        Passive = { Type = "SingleWorkTimeReduce", Value = 0.8, Scope = "SinglePet" },
    },
    {
        PetKey = "5011",
        PoolId = 5011,
        ModelName = "BananaMonkey",
        DisplayName = "香蕉猴",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/BananaMonkey/BananaMonkeyA.BananaMonkeyA_C",
        IconPath = "Asset/TuPian/TouXiang/T_BananaMonkey_Icon.T_BananaMonkey_Icon",
        TierId = "Tier_3",
        RarityGroup = "SSR",
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = { "ShanHai" },
        Passive = { Type = "SingleWorkGoldAdd", Value = 0.09, Scope = "SinglePet" },
    },
    {
        PetKey = "5012",
        PoolId = 5012,
        ModelName = "Raccoon",
        DisplayName = "巧手浣熊",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/Raccoon/RaccoonA.RaccoonA_C",
        IconPath = "Asset/TuPian/TouXiang/T_Raccoon_Icon.T_Raccoon_Icon",
        TierId = "Tier_3",
        RarityGroup = "SSR",
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = {},
        Passive = { Type = "SingleWorkGoldAndExpAdd", Value = 0.07, Scope = "SinglePet" },
    },
    {
        PetKey = "5013",
        PoolId = 5013,
        ModelName = "Seal",
        DisplayName = "波波海豹",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/Seal/SealA.SealA_C",
        IconPath = "Asset/TuPian/TouXiang/T_Seal_Icon.T_Seal_Icon",
        TierId = "Tier_3",
        RarityGroup = "SSR",
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = {},
        Passive = { Type = "SingleOfflineIncomeAdd", Value = 0.12, Scope = "SinglePet" },
    },
    {
        PetKey = "5014",
        PoolId = 5014,
        ModelName = "CurlySheep",
        DisplayName = "卷角云羊",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/CurlySheep/CurlySheepA.CurlySheepA_C",
        IconPath = "Asset/TuPian/TouXiang/T_CurlySheep_Icon.T_CurlySheep_Icon",
        TierId = "Tier_2",
        RarityGroup = "SR",
        ExclusiveShardId = 0,
        SynthShardCount = 0,
        Bonds = {},
        Passive = { Type = "StatusDecayReduce", Value = 0.10, Scope = "SinglePet" },
    },

    -- ==================== Tier_4 星耀幻兽（6 只：S1 轮盘 SSR 新宠正式美术资源） ====================
    {
        PetKey = "SSR_01",
        PoolId = "SSR_01",
        ModelName = "Unicorn",
        DisplayName = "星辰独角兽",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/Unicorn/UnicornA.UnicornA_C",
        IconPath = "Asset/TuPian/TouXiang/T_Unicorn_Icon.T_Unicorn_Icon",
        TierId = "Tier_4",
        RarityGroup = "SSR",
        ExclusiveShardId = 8320111,
        SynthShardCount = 50,
        Bonds = { "StarEra" },
        Passive = { Type = "SingleWorkGoldAdd", Value = 0.10, Scope = "SinglePet" },
    },
    {
        PetKey = "SSR_02",
        PoolId = "SSR_02",
        ModelName = "Qilin",
        DisplayName = "苍穹麒麟",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/Qilin/QilinA.QilinA_C",
        IconPath = "Asset/TuPian/TouXiang/T_Qilin_Icon.T_Qilin_Icon",
        TierId = "Tier_4",
        RarityGroup = "SSR",
        ExclusiveShardId = 8320112,
        SynthShardCount = 50,
        Bonds = { "StarEra" },
        Passive = { Type = "SingleWorkGoldAdd", Value = 0.15, Scope = "SinglePet" },
    },
    {
        PetKey = "SSR_03",
        PoolId = "SSR_03",
        ModelName = "Suanni",
        DisplayName = "烈焰狻猊",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/Suanni/SuanniA.SuanniA_C",
        IconPath = "Asset/TuPian/TouXiang/T_Suanni_Icon.T_Suanni_Icon",
        TierId = "Tier_4",
        RarityGroup = "SSR",
        ExclusiveShardId = 8320113,
        SynthShardCount = 50,
        Bonds = { "StarEra" },
        Passive = { Type = "AccountBoxDamageAdd", Value = 0.25, Scope = "AccountActive" },
    },
    {
        PetKey = "SSR_04",
        PoolId = "SSR_04",
        ModelName = "Deer",
        DisplayName = "冰晶灵鹿",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/Deer/DeerA.DeerA_C",
        IconPath = "Asset/TuPian/TouXiang/T_Deer_Icon.T_Deer_Icon",
        TierId = "Tier_4",
        RarityGroup = "SSR",
        ExclusiveShardId = 8320114,
        SynthShardCount = 50,
        Bonds = { "StarEra" },
        Passive = { Type = "StatusDecayReduce", Value = 0.20, Scope = "SinglePet" },
    },
    {
        PetKey = "SSR_05",
        PoolId = "SSR_05",
        ModelName = "MoonRabbit",
        DisplayName = "广寒月兔",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/MoonRabbit/MoonRabbitA.MoonRabbitA_C",
        IconPath = "Asset/TuPian/TouXiang/T_MoonRabbit_Icon.T_MoonRabbit_Icon",
        TierId = "Tier_4",
        RarityGroup = "SSR",
        ExclusiveShardId = 8320115,
        SynthShardCount = 50,
        Bonds = { "StarEra" },
        Passive = { Type = "SingleOfflineIncomeAdd", Value = 0.15, Scope = "SinglePet" },
    },
    {
        PetKey = "SSR_06",
        PoolId = "SSR_06",
        ModelName = "Axolotl",
        DisplayName = "幻彩蝾螈",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/Axolotl/AxolotlA.AxolotlA_C",
        IconPath = "Asset/TuPian/TouXiang/T_Axolotl_Icon.T_Axolotl_Icon",
        TierId = "Tier_4",
        RarityGroup = "SSR",
        ExclusiveShardId = 8320116,
        SynthShardCount = 50,
        Bonds = { "StarEra" },
        Passive = { Type = "SingleWorkExpAdd", Value = 0.15, Scope = "SinglePet" },
    },

    -- ==================== Tier_5 混沌至尊（2 只：S1 轮盘限定 UR 正式美术资源） ====================
    {
        PetKey = "UR_01",
        PoolId = "UR_01",
        ModelName = "QilinNewYear",
        DisplayName = "赤焰祥麟",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/QilinNewYear/QilinNewYearA.QilinNewYearA_C",
        IconPath = "Asset/TuPian/TouXiang/T_QilinNewYear_Icon.T_QilinNewYear_Icon",
        TierId = "Tier_5",
        RarityGroup = "UR",
        ExclusiveShardId = 8320101,
        SynthShardCount = 100,
        Bonds = { "ChaosSupreme" },
        Passive = { Type = "AccountWorkGoldAdd", Value = 0.20, Scope = "AccountActive" },
    },
    {
        PetKey = "UR_02",
        PoolId = "UR_02",
        ModelName = "UnicornNewYear",
        DisplayName = "瑞雪天马",
        PetPath = "Asset/Blueprint/Prefabs/Monsters/UnicornNewYear/UnicornNewYearA.UnicornNewYearA_C",
        IconPath = "Asset/TuPian/TouXiang/T_UnicornNewYear_Icon.T_UnicornNewYear_Icon",
        TierId = "Tier_5",
        RarityGroup = "UR",
        ExclusiveShardId = 8320102,
        SynthShardCount = 100,
        Bonds = { "ChaosSupreme" },
        Passive = { Type = "AccountWorkExpAndBoxDamage", Value = 0.20, BoxDamageValue = 0.30, Scope = "AccountActive" },
    },
}

-- ==================== 归一化索引构建 ====================
local _byKey = {}
local _byModelName = {}
local _byNormalizedPath = {}
local _byShardId = {}

--- 归一化蓝图路径：统一斜杠、小写，剥离前导斜杠或 /pet_paradise/ 前缀
--- @param path string|nil
--- @return string
function PetMasterConfig.NormalizePetPath(path)
    if type(path) ~= "string" then
        return ""
    end
    local normalized = string.gsub(path, "\\", "/")
    normalized = string.gsub(normalized, "^/+", "")
    normalized = string.gsub(normalized, "^pet_paradise/", "")
    normalized = string.lower(normalized)
    return normalized
end

local function EnsureIndexes()
    if next(_byKey) ~= nil then
        return
    end
    for _, pet in ipairs(PetMasterConfig.Pets) do
        _byKey[pet.PetKey] = pet
        if type(pet.ModelName) == "string" and pet.ModelName ~= "" then
            _byModelName[string.lower(pet.ModelName)] = pet
        end
        local normPath = PetMasterConfig.NormalizePetPath(pet.PetPath)
        if normPath ~= "" then
            _byNormalizedPath[normPath] = pet
        end
        if type(pet.ExclusiveShardId) == "number" and pet.ExclusiveShardId > 0 then
            _byShardId[pet.ExclusiveShardId] = pet
        end
    end
end

EnsureIndexes()

--- 按逻辑主键获取宠物配置
--- @param petKey string|number|nil
--- @return table|nil
function PetMasterConfig.GetByPetKey(petKey)
    if petKey == nil then
        return nil
    end
    return _byKey[tostring(petKey)]
end

--- 按模型名获取宠物配置（大小写不敏感）
--- @param modelName string|nil
--- @return table|nil
function PetMasterConfig.GetByModelName(modelName)
    if type(modelName) ~= "string" or modelName == "" then
        return nil
    end
    return _byModelName[string.lower(modelName)]
end

--- 按蓝图路径获取宠物配置（仅精确匹配正式 PetPath，避免 ProxyPetPath 误覆盖存量宠）
--- @param petPath string|nil
--- @return table|nil
function PetMasterConfig.GetByPetPath(petPath)
    local norm = PetMasterConfig.NormalizePetPath(petPath)
    if norm == "" then
        return nil
    end
    return _byNormalizedPath[norm]
end

--- 解析宠物配置：优先 PetKey（显式指定或带占位代理的新宠），其次 ModelName，最后 PetPath
--- @param petPath string|nil
--- @param petKey string|number|nil
--- @param modelName string|nil
--- @return table|nil
function PetMasterConfig.ResolvePetConfig(petPath, petKey, modelName)
    if petKey ~= nil and tostring(petKey) ~= "" then
        local byKey = PetMasterConfig.GetByPetKey(petKey)
        if byKey then
            return byKey
        end
    end
    if type(petPath) == "string" and petPath ~= "" then
        local byPath = PetMasterConfig.GetByPetPath(petPath)
        if byPath then
            return byPath
        end
    end
    if type(modelName) == "string" and modelName ~= "" then
        local byModel = PetMasterConfig.GetByModelName(modelName)
        if byModel then
            return byModel
        end
    end
    return nil
end

--- 按专属碎片 ID 获取宠物配置
--- @param shardId number
--- @return table|nil
function PetMasterConfig.GetByShardId(shardId)
    return _byShardId[tonumber(shardId) or -1]
end

--- 获取档次配置（未知时回退 Tier_1）
--- @param tierId string|nil
--- @return table
function PetMasterConfig.GetTierConfig(tierId)
    return PetMasterConfig.TierConfig[tierId] or PetMasterConfig.TierConfig.Tier_1
end

--- 获取宠物档次配置
--- @param petPath string|nil
--- @param petKey string|number|nil
--- @return table
function PetMasterConfig.GetPetTierConfig(petPath, petKey)
    local cfg = PetMasterConfig.ResolvePetConfig(petPath, petKey)
    return PetMasterConfig.GetTierConfig(cfg and cfg.TierId or "Tier_1")
end

--- 获取宠物档次预留转生额外成长倍率（1.00 ~ 1.25，供（1）期转生系统接通消费）
--- @param petPath string|nil
--- @param petKey string|number|nil
--- @return number
function PetMasterConfig.GetTierRebirthExtraMul(petPath, petKey)
    local tier = PetMasterConfig.GetPetTierConfig(petPath, petKey)
    return tonumber(tier and tier.RebirthExtraMul) or 1.0
end

--- 获取宠物有效召唤路径（研发期开关启用时为未就绪新宠返回 ProxyPetPath）
--- @param petKey string|number
--- @return string|nil
--- @return string|nil effectiveModelName
function PetMasterConfig.GetEffectivePetPath(petKey)
    local cfg = PetMasterConfig.GetByPetKey(petKey)
    if not cfg then
        return nil, nil
    end
    if PetMasterConfig.Phase2CompatConfig.USE_PROXY_FOR_UNREADY_PETS and type(cfg.ProxyPetPath) == "string" and cfg.ProxyPetPath ~= "" then
        return cfg.ProxyPetPath, cfg.ProxyModelName or cfg.ModelName
    end
    return cfg.PetPath, cfg.ModelName
end

--- 获取宠物 1 级基础魅力与每级魅力成长（含老宠覆盖保底）
--- @param petPath string|nil
--- @param petKey string|number|nil
--- @return number baseCharm
--- @return number charmPerLevel
--- @return string tierId
function PetMasterConfig.GetCharmRule(petPath, petKey)
    local cfg = PetMasterConfig.ResolvePetConfig(petPath, petKey)
    if not cfg then
        return nil, nil, nil
    end
    local tier = PetMasterConfig.GetTierConfig(cfg.TierId)
    local baseCharm = cfg.CharmBaseOverride or tier.CharmBase
    local perLevel = cfg.CharmPerLevelOverride or tier.CharmPerLevel
    return baseCharm, perLevel, tier.TierId
end

--- 获取跨期星魂突破门槛（根据 UseRebirthGateForStar 开关返回等级或转生阶数）
--- @param targetStar number 1..5
--- @return string gateMode ("level" | "rebirth")
--- @return number gateValue
function PetMasterConfig.GetStarGate(targetStar)
    local star = math.floor(tonumber(targetStar) or 1)
    if PetMasterConfig.Phase2CompatConfig.UseRebirthGateForStar then
        return "rebirth", PetMasterConfig.Phase2CompatConfig.StarRebirthGates[star] or 0
    end
    return "level", PetMasterConfig.Phase2CompatConfig.StarLevelGates[star] or 1
end

--- 已实体化道具中文名称映射（用于 ResolveRewardItems 兜底返回准确道具名，避免退化为纯数字 ID）
PetMasterConfig.EntityItemNames = {
    [8310008] = "等级经验卡小",
    [8310012] = "打工翻倍卡",
    [8310013] = "完美打工卡",
    [8310015] = "打工收益卡",
    [8310071] = "扫荡卡",
    [8310077] = "花束",
    [8310083] = "定魂锁",
    [8310084] = "神话洗练石",
    [8310085] = "转生保级符",
    [8310086] = "星辉直升丹",
    [8310087] = "经验洪流卷轴",
    [8310088] = "时空聚宝令",
    [8310089] = "超级时空聚宝令",
    [8310092] = "狂暴聚宝香炉",
    [8310093] = "魅力皇冠",
    [8310106] = "SSR新宠自选箱",
    [8310107] = "UR至尊神兽自选箱",
    [8310108] = "轮盘单抽券",
    [8310109] = "轮盘十连券",
    [8310110] = "转生晶石",
    [8310111] = "定魂锁碎片",
    [8310112] = "神话洗练碎片",
}

--- 解析（3）期道具在当前开关下的实际发放明细
--- @param itemId number
--- @param count number|nil
--- @return table list `{ { itemId = number, count = number, name = string }, ... }`
function PetMasterConfig.ResolveRewardItems(itemId, count)
    local qty = math.max(1, math.floor(tonumber(count) or 1))
    local id = math.floor(tonumber(itemId) or 0)
    if id <= 0 then
        return {}
    end
    if not PetMasterConfig.Phase2CompatConfig.UsePhase3Items then
        local mapped = PetMasterConfig.Phase3ItemFallbackMap[id]
        if mapped then
            local result = {}
            for _, entry in ipairs(mapped) do
                result[#result + 1] = {
                    itemId = entry.itemId,
                    count = (entry.count or 1) * qty,
                    name = entry.name,
                }
            end
            return result
        end
    end
    return {
        { itemId = id, count = qty, name = PetMasterConfig.EntityItemNames[id] or tostring(id) },
    }
end

--- 获取全 30 宠总数量校验
--- @return number
function PetMasterConfig.GetTotalPetCount()
    return #PetMasterConfig.Pets
end

--- 生成宠物专属被动中文描述（无被动返回 "无"）
--- @param cfg table|nil PetMasterConfig 条目
--- @return string
function PetMasterConfig.FormatPassiveDescription(cfg)
    local p = cfg and cfg.Passive
    if type(p) ~= "table" or type(p.Type) ~= "string" or p.Type == "" then
        return "无"
    end
    local val = tonumber(p.Value) or 0
    local pct = math.floor(val * 100 + 0.5)
    if p.Type == "SingleWorkGoldAdd" then
        return string.format("在场时本宠打工金币 +%d%%", pct)
    elseif p.Type == "SingleWorkExpAdd" then
        return string.format("在场时本宠打工经验 +%d%%", pct)
    elseif p.Type == "SingleWorkGoldAndExpAdd" then
        return string.format("在场时本宠打工金/经 +%d%%", pct)
    elseif p.Type == "SingleCharmAdd" then
        return string.format("在场时本宠魅力 +%d%%", pct)
    elseif p.Type == "SingleWorkTimeReduce" then
        return string.format("本宠打工耗时 -%.1f秒", val)
    elseif p.Type == "StatusDecayReduce" or p.Type == "SingleStatusDecayReduce" then
        return string.format("本宠四维衰减速度 -%d%%", pct)
    elseif p.Type == "SingleOfflineIncomeAdd" or p.Type == "SingleOfflineRewardAdd" then
        return string.format("本宠离线收益 +%d%%", pct)
    elseif p.Type == "AccountBoxDamageAdd" then
        return string.format("在场时玩家礼盒伤害 +%d%%", pct)
    elseif p.Type == "AccountWorkGoldAdd" then
        return string.format("在场光环：全宠打工金币 +%d%%", pct)
    elseif p.Type == "AccountWorkExpAndBoxDamage" then
        local boxPct = math.floor((tonumber(p.BoxDamageValue) or 0) * 100 + 0.5)
        return string.format("在场光环：全宠打工经验 +%d%%，玩家礼盒伤害 +%d%%", pct, boxPct)
    end
    return tostring(p.Type)
end

--- 获取仓库格子与详情区统一展示信息（档次、品质色、星级角标、固有打工与专属被动文案）
--- @param petPath string|nil
--- @param petKey string|number|nil
--- @param modelName string|nil
--- @param level number|nil
--- @param starLevel number|nil
--- @return table
function PetMasterConfig.GetWarehouseDisplayInfo(petPath, petKey, modelName, level, starLevel)
    local cfg = PetMasterConfig.ResolvePetConfig(petPath, petKey, modelName)
    local tier = PetMasterConfig.GetTierConfig(cfg and cfg.TierId or "Tier_1")
    local lv = math.max(1, math.floor(tonumber(level) or 1))
    local star = math.max(0, math.min(5, math.floor(tonumber(starLevel) or 0)))

    local badgeText = star > 0
        and string.format("【%s】 ★%d", tier.DisplayName, star)
        or string.format("【%s】", tier.DisplayName)

    local inherentText
    if (tier.WorkGoldBase or 0) <= 0 and (tier.WorkBonusPer10Lv or 0) <= 0 then
        inherentText = "固有：基础打工（四维上限 100）"
    else
        local goldPct = ((tier.WorkGoldBase or 0) + math.floor(lv / 10) * (tier.WorkBonusPer10Lv or 0)) * 100
        inherentText = string.format("固有：打工金/经 +%.1f%%（每10级+%.2f%%）", goldPct, (tier.WorkBonusPer10Lv or 0) * 100)
    end

    local passiveText = PetMasterConfig.FormatPassiveDescription(cfg)
    local detailText = inherentText .. "\n被动：" .. passiveText

    return {
        PetKey = cfg and cfg.PetKey or (petKey and tostring(petKey) or nil),
        Level = lv,
        TierId = tier.TierId,
        TierName = tier.DisplayName,
        ColorRGBA = tier.ColorRGBA,
        ColorHex = tier.ColorHex,
        StarLevel = star,
        BadgeText = badgeText,
        InherentText = inherentText,
        PassiveText = passiveText,
        DetailText = detailText,
    }
end

return PetMasterConfig
