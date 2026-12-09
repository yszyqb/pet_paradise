-- PlayerCompensationCatalog.lua - 玩家补偿的商品目录（唯一 37 项稳定来源）
--
-- 定位：
--   本文件只描述「真实存在的商城商品」以及它们在补偿中的发放语义，供
--   Script/gamemode/PlayerCompensation.lua 的 Kind = "Catalog" 奖励解析使用。
--   它是 37 个可补偿商品的唯一编号来源：编号不随数组顺序、上下架、排序或展示别名改变。
--
-- 编号规则（稳定，禁止改写）：
--   C<ProductId>        UGCShop 官方商品行（ProductId 即行名，如 C9000002）。
--   G:<CoinShop行名>    金币商店商品行（如 G:DJCWD）。
--   展示别名（Customized/Shop 的 17 行）只是 UI 展示层引用，不单独计入 37 项，
--   通过 Aliases 指向既有 C 项；补偿配置里可直接写别名，解析后仍落到同一编号。
--
-- 覆盖范围（2026-12-01 工程实测）：
--   UGCShop 26 行 + CoinShop 11 行 = 37 项。下架的 9000008 / 9000010 / 9000052 照样覆盖：
--   下架只影响能否购买，不影响历史购买者是否应得到补偿。
--   UGCShop 表内没有 9000046（改名卡只在 UGCPlayerController 的购买回调里留有旧分支），
--   因此不伪造 C9000046；表内也不存在 9000016 / 9000019-9000041 行。
--
-- 精确映射来源（不是按名称猜）：
--   Asset/Data/Table/UGCObjectMapping.uasset（RowStruct = UGCVirtualItemMappingData）
--   Extras 逐行 74 字节解码：VirtualItemID -> ClassicItemID。本文件 ExpectedMappedItemID
--   即该表的实体 ID，仅用于映射核对、容量前置与排障；正式发放走官方虚拟库存接口，
--   不再额外 AddItemV2 一遍（否则等于双发）。
--
-- Executor 语义：
--   "VirtualItem"   官方服务端虚拟库存（UGCGamePartSystem.GetGamePartGlobalActor("VirtualItemManager")
--                   :AddVirtualItem），数量 = Count * UnitsPerProduct。
--   "BackpackItem"  实体背包物品（UGCBattleItem 表），数量 = Count * UnitsPerProduct。
--   "PetPool"       唯一宠物池（QLCWD/BHCWD/HLCWD），同时写 OasisPetPurchaseFlags 永久位。
--   "RandomPetEgg"  随机宠物蛋：沿用原购买代码的真实池与魅力值，结果必须冻结后再发。
--   "MonthlyCard" / "SeasonalCard"  既有月卡/季卡权益。
--
-- 展示名称、价格、售卖状态只用于文档与排障，不参与发放定义快照。
local PlayerCompensationCatalog = {}

local EXECUTOR_VIRTUAL = "VirtualItem"
local EXECUTOR_BACKPACK = "BackpackItem"
local EXECUTOR_PET_POOL = "PetPool"
local EXECUTOR_RANDOM_EGG = "RandomPetEgg"
local EXECUTOR_MONTHLY = "MonthlyCard"
local EXECUTOR_SEASONAL = "SeasonalCard"

PlayerCompensationCatalog.EXECUTOR_VIRTUAL = EXECUTOR_VIRTUAL
PlayerCompensationCatalog.EXECUTOR_BACKPACK = EXECUTOR_BACKPACK
PlayerCompensationCatalog.EXECUTOR_PET_POOL = EXECUTOR_PET_POOL
PlayerCompensationCatalog.EXECUTOR_RANDOM_EGG = EXECUTOR_RANDOM_EGG
PlayerCompensationCatalog.EXECUTOR_MONTHLY = EXECUTOR_MONTHLY
PlayerCompensationCatalog.EXECUTOR_SEASONAL = EXECUTOR_SEASONAL

--[[
  37 项明细（顺序按来源表行名排列，仅作可读性；补偿编号与顺序无关）。

  A. UGCShop 26 项
  | 补偿ID   | 原商品行 | 展示名         | 发放语义 |
  | C9000002 | 9000002  | 打工翻倍卡     | VirtualItem 1003 -> 8310012 |
  | C9000003 | 9000003  | 完美打工卡     | VirtualItem 1004 -> 8310013 |
  | C9000004 | 9000004  | 等级经验卡小   | VirtualItem 1005 -> 8310008 |
  | C9000005 | 9000005  | 等级经验卡中   | VirtualItem 1006 -> 8310007 |
  | C9000006 | 9000006  | 等级经验卡大   | VirtualItem 1007 -> 8310006 |
  | C9000007 | 9000007  | 打工收益卡     | VirtualItem 1008 -> 8310015 |
  | C9000008 | 9000008  | 助力上限卡(下架) | VirtualItem 1009 -> 8310029 |
  | C9000009 | 9000009  | 全能营养剂     | VirtualItem 1010 -> 8310009 |
  | C9000010 | 9000010  | 宠物清理卡(下架) | VirtualItem 1011 -> 8310014 |
  | C9000011 | 9000011  | 宠物急救包     | VirtualItem 1012 -> 8310011 |
  | C9000012 | 9000012  | 基础托管卡     | VirtualItem 1013 -> 8310005 |
  | C9000013 | 9000013  | 高级托管卡     | VirtualItem 1014 -> 8310003 |
  | C9000014 | 9000014  | 永久托管特权   | VirtualItem 1015 -> 8310004 |
  | C9000015 | 9000015  | 等级升级礼包   | VirtualItem 1016 -> 8310010（原礼包整体，不拆成背包物品） |
  | C9000017 | 9000017  | 月卡           | MonthlyCard 权益 |
  | C9000018 | 9000018  | 季卡           | SeasonalCard 权益 |
  | C9000042 | 9000042  | 基础干粮       | VirtualItem 1027 -> 8310075，商品每份 3 个（Num=3） |
  | C9000043 | 9000043  | 便捷毛刷       | VirtualItem 1028 -> 8310072 |
  | C9000044 | 9000044  | 柔顺喷雾       | VirtualItem 1029 -> 8310061 |
  | C9000045 | 9000045  | 精制罐头       | VirtualItem 1030 -> 8310076 |
  | C9000047 | 9000047  | 青龙宠物       | PetPool QLCWD（永久位 1） |
  | C9000048 | 9000048  | 白虎宠物       | PetPool BHCWD（永久位 2） |
  | C9000049 | 9000049  | 九尾狐宠物     | PetPool HLCWD（永久位 4） |
  | C9000050 | 9000050  | 花束           | VirtualItem 1034 -> 8310077 |
  | C9000051 | 9000051  | 扫荡卡         | VirtualItem 1035 -> 8310071 |
  | C9000052 | 9000052  | 绿洲币宠物自选券(下架) | VirtualItem 1100 -> 8310078 |

  B. CoinShop 11 项
  | G:DJCWD | 低级随机宠物蛋 | RandomPetEgg 池 GJCWD，魅力 15（原购买代码三档统一用 GJCWD） |
  | G:ZJCWD | 中级随机宠物蛋 | RandomPetEgg 池 GJCWD，魅力 25 |
  | G:GJCWD | 高级随机宠物蛋 | RandomPetEgg 池 GJCWD，魅力 35 |
  | G:CSCWD | 仓鼠宠物蛋     | RandomPetEgg 池 CSCWD，魅力 0 |
  | G:CWJJB | 宠物急救包     | BackpackItem 8310011 |
  | G:CWQLK | 宠物清理卡     | BackpackItem 8310014 |
  | G:DJJYK | 低级经验卡     | BackpackItem 8310008 |
  | G:JCGL  | 基础干粮       | BackpackItem 8310075 |
  | G:BJMS  | 便捷毛刷       | BackpackItem 8310074（CoinShop.ID 就是 8310074，不按名字改成 8310072） |
  | G:LSPW  | 柔顺喷雾       | BackpackItem 8310061 |
  | G:JZGT  | 精制罐头       | BackpackItem 8310076 |
]]

--- 37 项固定目录（键为补偿编号）。
---@type table<string, table>
local ITEMS = {
    -- ===== UGCShop：21 项官方虚拟物品（含礼包 1016、券 1100） =====
    C9000002 = { CompensationID = "C9000002", SourceTable = "UGCShop", SourceRow = "9000002", ProductID = 9000002, DisplayName = "打工翻倍卡", Availability = "PermanentSale", Executor = EXECUTOR_VIRTUAL, VirtualItemID = 1003, UnitsPerProduct = 1, ExpectedMappedItemID = 8310012 },
    C9000003 = { CompensationID = "C9000003", SourceTable = "UGCShop", SourceRow = "9000003", ProductID = 9000003, DisplayName = "完美打工卡", Availability = "PermanentSale", Executor = EXECUTOR_VIRTUAL, VirtualItemID = 1004, UnitsPerProduct = 1, ExpectedMappedItemID = 8310013 },
    C9000004 = { CompensationID = "C9000004", SourceTable = "UGCShop", SourceRow = "9000004", ProductID = 9000004, DisplayName = "等级经验卡小", Availability = "PermanentSale", Executor = EXECUTOR_VIRTUAL, VirtualItemID = 1005, UnitsPerProduct = 1, ExpectedMappedItemID = 8310008 },
    C9000005 = { CompensationID = "C9000005", SourceTable = "UGCShop", SourceRow = "9000005", ProductID = 9000005, DisplayName = "等级经验卡中", Availability = "PermanentSale", Executor = EXECUTOR_VIRTUAL, VirtualItemID = 1006, UnitsPerProduct = 1, ExpectedMappedItemID = 8310007 },
    C9000006 = { CompensationID = "C9000006", SourceTable = "UGCShop", SourceRow = "9000006", ProductID = 9000006, DisplayName = "等级经验卡大", Availability = "PermanentSale", Executor = EXECUTOR_VIRTUAL, VirtualItemID = 1007, UnitsPerProduct = 1, ExpectedMappedItemID = 8310006 },
    C9000007 = { CompensationID = "C9000007", SourceTable = "UGCShop", SourceRow = "9000007", ProductID = 9000007, DisplayName = "打工收益卡", Availability = "PermanentSale", Executor = EXECUTOR_VIRTUAL, VirtualItemID = 1008, UnitsPerProduct = 1, ExpectedMappedItemID = 8310015 },
    C9000008 = { CompensationID = "C9000008", SourceTable = "UGCShop", SourceRow = "9000008", ProductID = 9000008, DisplayName = "助力上限卡", Availability = "NotForSale", Executor = EXECUTOR_VIRTUAL, VirtualItemID = 1009, UnitsPerProduct = 1, ExpectedMappedItemID = 8310029 },
    C9000009 = { CompensationID = "C9000009", SourceTable = "UGCShop", SourceRow = "9000009", ProductID = 9000009, DisplayName = "全能营养剂", Availability = "PermanentSale", Executor = EXECUTOR_VIRTUAL, VirtualItemID = 1010, UnitsPerProduct = 1, ExpectedMappedItemID = 8310009 },
    C9000010 = { CompensationID = "C9000010", SourceTable = "UGCShop", SourceRow = "9000010", ProductID = 9000010, DisplayName = "宠物清理卡", Availability = "NotForSale", Executor = EXECUTOR_VIRTUAL, VirtualItemID = 1011, UnitsPerProduct = 1, ExpectedMappedItemID = 8310014 },
    C9000011 = { CompensationID = "C9000011", SourceTable = "UGCShop", SourceRow = "9000011", ProductID = 9000011, DisplayName = "宠物急救包", Availability = "PermanentSale", Executor = EXECUTOR_VIRTUAL, VirtualItemID = 1012, UnitsPerProduct = 1, ExpectedMappedItemID = 8310011 },
    C9000012 = { CompensationID = "C9000012", SourceTable = "UGCShop", SourceRow = "9000012", ProductID = 9000012, DisplayName = "基础托管卡", Availability = "PermanentSale", Executor = EXECUTOR_VIRTUAL, VirtualItemID = 1013, UnitsPerProduct = 1, ExpectedMappedItemID = 8310005 },
    C9000013 = { CompensationID = "C9000013", SourceTable = "UGCShop", SourceRow = "9000013", ProductID = 9000013, DisplayName = "高级托管卡", Availability = "PermanentSale", Executor = EXECUTOR_VIRTUAL, VirtualItemID = 1014, UnitsPerProduct = 1, ExpectedMappedItemID = 8310003 },
    C9000014 = { CompensationID = "C9000014", SourceTable = "UGCShop", SourceRow = "9000014", ProductID = 9000014, DisplayName = "永久托管特权", Availability = "PermanentSale", Executor = EXECUTOR_VIRTUAL, VirtualItemID = 1015, UnitsPerProduct = 1, ExpectedMappedItemID = 8310004 },
    C9000015 = { CompensationID = "C9000015", SourceTable = "UGCShop", SourceRow = "9000015", ProductID = 9000015, DisplayName = "等级升级礼包", Availability = "PermanentSale", Executor = EXECUTOR_VIRTUAL, VirtualItemID = 1016, UnitsPerProduct = 1, ExpectedMappedItemID = 8310010 },
    C9000042 = { CompensationID = "C9000042", SourceTable = "UGCShop", SourceRow = "9000042", ProductID = 9000042, DisplayName = "基础干粮", Availability = "PermanentSale", Executor = EXECUTOR_VIRTUAL, VirtualItemID = 1027, UnitsPerProduct = 3, ExpectedMappedItemID = 8310075 },
    C9000043 = { CompensationID = "C9000043", SourceTable = "UGCShop", SourceRow = "9000043", ProductID = 9000043, DisplayName = "便捷毛刷", Availability = "PermanentSale", Executor = EXECUTOR_VIRTUAL, VirtualItemID = 1028, UnitsPerProduct = 1, ExpectedMappedItemID = 8310072 },
    C9000044 = { CompensationID = "C9000044", SourceTable = "UGCShop", SourceRow = "9000044", ProductID = 9000044, DisplayName = "柔顺喷雾", Availability = "PermanentSale", Executor = EXECUTOR_VIRTUAL, VirtualItemID = 1029, UnitsPerProduct = 1, ExpectedMappedItemID = 8310061 },
    C9000045 = { CompensationID = "C9000045", SourceTable = "UGCShop", SourceRow = "9000045", ProductID = 9000045, DisplayName = "精制罐头", Availability = "PermanentSale", Executor = EXECUTOR_VIRTUAL, VirtualItemID = 1030, UnitsPerProduct = 1, ExpectedMappedItemID = 8310076 },
    C9000050 = { CompensationID = "C9000050", SourceTable = "UGCShop", SourceRow = "9000050", ProductID = 9000050, DisplayName = "花束", Availability = "PermanentSale", Executor = EXECUTOR_VIRTUAL, VirtualItemID = 1034, UnitsPerProduct = 1, ExpectedMappedItemID = 8310077 },
    C9000051 = { CompensationID = "C9000051", SourceTable = "UGCShop", SourceRow = "9000051", ProductID = 9000051, DisplayName = "扫荡卡", Availability = "PermanentSale", Executor = EXECUTOR_VIRTUAL, VirtualItemID = 1035, UnitsPerProduct = 1, ExpectedMappedItemID = 8310071 },
    C9000052 = { CompensationID = "C9000052", SourceTable = "UGCShop", SourceRow = "9000052", ProductID = 9000052, DisplayName = "绿洲币宠物自选券", Availability = "NotForSale", Executor = EXECUTOR_VIRTUAL, VirtualItemID = 1100, UnitsPerProduct = 1, ExpectedMappedItemID = 8310078 },

    -- ===== UGCShop：2 项卡权益 =====
    C9000017 = { CompensationID = "C9000017", SourceTable = "UGCShop", SourceRow = "9000017", ProductID = 9000017, DisplayName = "月卡", Availability = "PermanentSale", Executor = EXECUTOR_MONTHLY, UnitsPerProduct = 1 },
    C9000018 = { CompensationID = "C9000018", SourceTable = "UGCShop", SourceRow = "9000018", ProductID = 9000018, DisplayName = "季卡", Availability = "PermanentSale", Executor = EXECUTOR_SEASONAL, UnitsPerProduct = 1 },

    -- ===== UGCShop：3 项固定宠物 =====
    C9000047 = { CompensationID = "C9000047", SourceTable = "UGCShop", SourceRow = "9000047", ProductID = 9000047, DisplayName = "青龙宠物", Availability = "PermanentSale", Executor = EXECUTOR_PET_POOL, PetPool = "QLCWD", PurchaseBit = 1, UnitsPerProduct = 1 },
    C9000048 = { CompensationID = "C9000048", SourceTable = "UGCShop", SourceRow = "9000048", ProductID = 9000048, DisplayName = "白虎宠物", Availability = "PermanentSale", Executor = EXECUTOR_PET_POOL, PetPool = "BHCWD", PurchaseBit = 2, UnitsPerProduct = 1 },
    C9000049 = { CompensationID = "C9000049", SourceTable = "UGCShop", SourceRow = "9000049", ProductID = 9000049, DisplayName = "九尾狐宠物", Availability = "PermanentSale", Executor = EXECUTOR_PET_POOL, PetPool = "HLCWD", PurchaseBit = 4, UnitsPerProduct = 1 },

    -- ===== CoinShop：4 项随机宠物蛋 =====
    ["G:DJCWD"] = { CompensationID = "G:DJCWD", SourceTable = "CoinShop", SourceRow = "DJCWD", DisplayName = "低级随机宠物蛋", Executor = EXECUTOR_RANDOM_EGG, EggPool = "GJCWD", CharmValue = 15, UnitsPerProduct = 1 },
    ["G:ZJCWD"] = { CompensationID = "G:ZJCWD", SourceTable = "CoinShop", SourceRow = "ZJCWD", DisplayName = "中级随机宠物蛋", Executor = EXECUTOR_RANDOM_EGG, EggPool = "GJCWD", CharmValue = 25, UnitsPerProduct = 1 },
    ["G:GJCWD"] = { CompensationID = "G:GJCWD", SourceTable = "CoinShop", SourceRow = "GJCWD", DisplayName = "高级随机宠物蛋", Executor = EXECUTOR_RANDOM_EGG, EggPool = "GJCWD", CharmValue = 35, UnitsPerProduct = 1 },
    ["G:CSCWD"] = { CompensationID = "G:CSCWD", SourceTable = "CoinShop", SourceRow = "CSCWD", DisplayName = "仓鼠宠物蛋", Executor = EXECUTOR_RANDOM_EGG, EggPool = "CSCWD", CharmValue = 0, UnitsPerProduct = 1 },

    -- ===== CoinShop：7 项实体背包物品 =====
    ["G:CWJJB"] = { CompensationID = "G:CWJJB", SourceTable = "CoinShop", SourceRow = "CWJJB", DisplayName = "宠物急救包", Executor = EXECUTOR_BACKPACK, BackpackItemID = 8310011, UnitsPerProduct = 1 },
    ["G:CWQLK"] = { CompensationID = "G:CWQLK", SourceTable = "CoinShop", SourceRow = "CWQLK", DisplayName = "宠物清理卡", Executor = EXECUTOR_BACKPACK, BackpackItemID = 8310014, UnitsPerProduct = 1 },
    ["G:DJJYK"] = { CompensationID = "G:DJJYK", SourceTable = "CoinShop", SourceRow = "DJJYK", DisplayName = "低级经验卡", Executor = EXECUTOR_BACKPACK, BackpackItemID = 8310008, UnitsPerProduct = 1 },
    ["G:JCGL"] = { CompensationID = "G:JCGL", SourceTable = "CoinShop", SourceRow = "JCGL", DisplayName = "基础干粮", Executor = EXECUTOR_BACKPACK, BackpackItemID = 8310075, UnitsPerProduct = 1 },
    ["G:BJMS"] = { CompensationID = "G:BJMS", SourceTable = "CoinShop", SourceRow = "BJMS", DisplayName = "便捷毛刷", Executor = EXECUTOR_BACKPACK, BackpackItemID = 8310074, UnitsPerProduct = 1 },
    ["G:LSPW"] = { CompensationID = "G:LSPW", SourceTable = "CoinShop", SourceRow = "LSPW", DisplayName = "柔顺喷雾", Executor = EXECUTOR_BACKPACK, BackpackItemID = 8310061, UnitsPerProduct = 1 },
    ["G:JZGT"] = { CompensationID = "G:JZGT", SourceTable = "CoinShop", SourceRow = "JZGT", DisplayName = "精制罐头", Executor = EXECUTOR_BACKPACK, BackpackItemID = 8310076, UnitsPerProduct = 1 },
}

--- Customized/Shop 展示别名（17 行）→ 已存在的补偿编号；不新增商品、不参与编号。
local ALIASES = {
    ["Shop:JYKX"] = "C9000004",
    ["Shop:JYKZ"] = "C9000005",
    ["Shop:JYKD"] = "C9000006",
    ["Shop:JCTGK"] = "C9000012",
    ["Shop:GJTGK"] = "C9000013",
    ["Shop:YJTGK"] = "C9000014",
    ["Shop:EWSYK"] = "C9000007",
    ["Shop:WMDGK"] = "C9000003",
    ["Shop:DGFBK"] = "C9000002",
    ["Shop:SDK"] = "C9000051",
    ["Shop:QNYYJ"] = "C9000009",
    ["Shop:CWJJB"] = "C9000011",
    ["Shop:HS"] = "C9000050",
    ["Shop:DJLB"] = "C9000015",
    ["Shop:QLCWD"] = "C9000047",
    ["Shop:BHCWD"] = "C9000048",
    ["Shop:HLCWD"] = "C9000049",
}

local SORTED_IDS = nil -- 排序后的编号缓存（首次 AllIDs 时生成）

--- 取排序后的全部补偿编号（排序只为日志/文档稳定，编号本身与顺序无关）。
--- @return table<string> ids 编号数组（拷贝，调用方可安全修改）
function PlayerCompensationCatalog.AllIDs()
    if not SORTED_IDS then
        local ids = {}
        for compensationID in pairs(ITEMS) do
            ids[#ids + 1] = compensationID
        end
        table.sort(ids)
        SORTED_IDS = ids
    end
    local copy = {}
    for index = 1, #SORTED_IDS do
        copy[index] = SORTED_IDS[index]
    end
    return copy
end

--- 目录项数量（固定 37）。
--- @return number count 项数
function PlayerCompensationCatalog.Count()
    local count = 0
    for _ in pairs(ITEMS) do
        count = count + 1
    end
    return count
end

--- 按补偿编号取目录项（只读共享表，禁止修改项字段）。
--- @param compensationID string 补偿编号
--- @return table|nil item 目录项
function PlayerCompensationCatalog.Get(compensationID)
    if type(compensationID) ~= "string" or compensationID == "" then
        return nil
    end
    return ITEMS[compensationID]
end

--- 解析补偿编号或展示别名。
--- @param idOrAlias string 补偿编号或 "Shop:<RowName>" 别名
--- @return table|nil item 目录项
--- @return string|nil canonicalID 规范补偿编号
function PlayerCompensationCatalog.Resolve(idOrAlias)
    if type(idOrAlias) ~= "string" or idOrAlias == "" then
        return nil, nil
    end
    local direct = ITEMS[idOrAlias]
    if direct then
        return direct, direct.CompensationID
    end
    local canonical = ALIASES[idOrAlias]
    if canonical and ITEMS[canonical] then
        return ITEMS[canonical], canonical
    end
    return nil, nil
end

--- 判断是否为展示别名（用于文档与诊断）。
--- @param idOrAlias string 待判断文本
--- @return boolean isAlias 是否别名
--- @return string|nil canonicalID 对应补偿编号
function PlayerCompensationCatalog.IsAlias(idOrAlias)
    local canonical = ALIASES[idOrAlias]
    if canonical then
        return true, canonical
    end
    return false, nil
end

--- 全部展示别名（拷贝）。
--- @return table<string, string> aliases 别名 → 补偿编号
function PlayerCompensationCatalog.AllAliases()
    local copy = {}
    for alias, canonical in pairs(ALIASES) do
        copy[alias] = canonical
    end
    return copy
end

--- 构建一项补偿的真实发放语义快照（进入账本定义，变化即判定 DefinitionChanged）。
--- 只编码影响实际奖励的字段：编号、执行器、目标、单位倍数、份数；
--- 展示名称/价格/上下架/排序一律不参与，避免改名或停售造成重复发放判定。
--- @param item table 目录项
--- @param count number 商品份数（正整数）
--- @return string|nil semantics 语义快照
--- @return string|nil errorReason 非法原因
function PlayerCompensationCatalog.BuildRewardSemantics(item, count)
    if type(item) ~= "table" then
        return nil, "CatalogItemMissing"
    end
    local normalizedCount = tonumber(count)
    if not normalizedCount or normalizedCount <= 0 or normalizedCount ~= math.floor(normalizedCount) then
        return nil, "CatalogCountInvalid"
    end
    local executor = item.Executor
    local target = nil
    if executor == EXECUTOR_VIRTUAL then
        local virtualItemID = tonumber(item.VirtualItemID)
        if not virtualItemID then
            return nil, "CatalogVirtualItemInvalid"
        end
        target = "virtual=" .. string.format("%d", virtualItemID)
            .. ",mapped=" .. string.format("%d", tonumber(item.ExpectedMappedItemID) or 0)
            .. ",units=" .. string.format("%d", tonumber(item.UnitsPerProduct) or 1)
    elseif executor == EXECUTOR_BACKPACK then
        local itemID = tonumber(item.BackpackItemID)
        if not itemID then
            return nil, "CatalogBackpackItemInvalid"
        end
        target = "backpack=" .. string.format("%d", itemID)
            .. ",units=" .. string.format("%d", tonumber(item.UnitsPerProduct) or 1)
    elseif executor == EXECUTOR_PET_POOL then
        if type(item.PetPool) ~= "string" or item.PetPool == "" then
            return nil, "CatalogPetPoolInvalid"
        end
        target = "pool=" .. item.PetPool .. ",bit=" .. string.format("%d", tonumber(item.PurchaseBit) or 0)
    elseif executor == EXECUTOR_RANDOM_EGG then
        if type(item.EggPool) ~= "string" or item.EggPool == "" then
            return nil, "CatalogEggPoolInvalid"
        end
        target = "egg=" .. item.EggPool .. ",charm=" .. string.format("%d", tonumber(item.CharmValue) or 0)
    elseif executor == EXECUTOR_MONTHLY or executor == EXECUTOR_SEASONAL then
        target = "card=" .. executor
    else
        return nil, "CatalogExecutorInvalid"
    end
    return "catalog:" .. item.CompensationID .. "|" .. target .. "|count=" .. string.format("%d", normalizedCount), nil
end

--- 该执行器是否属于「宠物类」（每条奖励 Count 必须为 1）。
--- @param executor string 执行器
--- @return boolean isPet 是否宠物类
function PlayerCompensationCatalog.IsPetExecutor(executor)
    return executor == EXECUTOR_PET_POOL or executor == EXECUTOR_RANDOM_EGG
end

return PlayerCompensationCatalog
