--- 星夜商城展示顺序与策划奖励。展示价格与官方表同步，实付和限购由官方商品系统处理。
--- 礼包始终在架，推荐条件独立；动态奖励须在服务端结算前确定并记账。
--- 新道具编号仅指物品，不能代替官方商品编号。
local PetShopCatalog = {Gifts = {
{Name = "每日特惠", ProductID = 9000101, PreviewPrice = 60, Description = "轮盘单抽券×1、定魂锁×1、幸运星砂×10、最高区基础金币×20", Art = "T_ShopG0", Period = "Day", Limit = 1, Rewards = {[8310083] = 1, [8320013] = 1, StarSand = 10, MaxAreaBaseGold = 20}},
{Name = "每日养成包", ProductID = 9000102, PreviewPrice = 380, Description = "时空聚宝令×1、星辉直升丹×1、神话洗练石×2", Art = "T_ShopG1", Period = "Day", Limit = 1, Rewards = {[8310086] = 1, [8310088] = 1, [8310084] = 2}},
{Name = "每日抽卡包", ProductID = 9000103, PreviewPrice = 600, Description = "轮盘单抽券×8、神话洗练石×4、定魂锁×6", Art = "T_ShopG2", Period = "Day", Limit = 1, Rewards = {[8310083] = 6, [8310084] = 4, [8320013] = 8}},
{Name = "每周十连包", ProductID = 9000104, PreviewPrice = 1320, Description = "轮盘十连券×1、超级时空聚宝令×1、万能星魂碎片×50、神话洗练石×4", Art = "T_ShopG3", Period = "Week", Limit = 1, Rewards = {[8310089] = 1, [8310084] = 4, [8320014] = 1, UniversalShard = 50}},
{Name = "每周洗练包", ProductID = 9000105, PreviewPrice = 2800, Description = "神话洗练石×25、定魂锁×30、最高区基础金币×200、转生保级符×4", Art = "T_ShopG4", Period = "Week", Limit = 1, Rewards = {[8310083] = 30, [8310084] = 25, [8310085] = 4, MaxAreaBaseGold = 200}},
{Name = "每周星魂包", ProductID = 9000106, PreviewPrice = 5080, Description = "万能星魂碎片×200、轮盘十连券×3、超级时空聚宝令×5、狂暴聚宝香炉×5", Art = "T_ShopG5", Period = "Week", Limit = 1, Rewards = {[8310089] = 5, [8310092] = 5, [8320014] = 3, UniversalShard = 200}},
{Name = "破茧飞升礼", ProductID = 9000111, PreviewPrice = 460, Description = "转生保级符×2、星辉直升丹×2", Art = "T_ShopG6", Reason = "首次完成 1、5、10 或 15 转", Period = "Week", Limit = 1, Rewards = {[8310086] = 2, [8310085] = 2}},
{Name = "天命红词礼", ProductID = 9000112, PreviewPrice = 450, Description = "定魂锁×10、神话洗练石×4", Art = "T_ShopG7", Reason = "洗出橙色或红色词条，定魂锁不足", Period = "Week", Limit = 1, Rewards = {[8310083] = 10, [8310084] = 4}},
{Name = "羁绊临门礼", ProductID = 9000113, PreviewPrice = 720, Description = "当前羁绊缺少的 SSR 宠物×1、魅力皇冠×3、时空聚宝令×2", Art = "T_ShopG8", Reason = "图鉴羁绊还差最后一只宠物", Period = "Week", Limit = 1, Rewards = {[8310088] = 2, [8310093] = 3, MissingBondSSR = 1}},
{Name = "非酋护航礼", ProductID = 9000114, PreviewPrice = 490, Description = "轮盘十连券×1、万能星魂碎片×30", Art = "T_ShopG9", Reason = "轮盘累计 40 抽未出 UR", Period = "Week", Limit = 1, Rewards = {[8320014] = 1, UniversalShard = 30}},
{Name = "新域拓荒礼", ProductID = 9000115, PreviewPrice = 520, Description = "时空聚宝令×3、经验洪流卷轴×2", Art = "T_ShopG10", Reason = "首次解锁 11、15、18 或 20 区", Period = "Week", Limit = 1, Rewards = {[8310087] = 2, [8310088] = 3}},
{Name = "冲榜反超礼", ProductID = 9000116, PreviewPrice = 1060, Description = "魅力皇冠×6、超级时空聚宝令×1、狂暴聚宝香炉×1", Art = "T_ShopG11", Reason = "与前十或榜首的差距不超过 15%", Period = "Week", Limit = 1, Rewards = {[8310089] = 1, [8310092] = 1, [8310093] = 6}}
}, NewItems = {
{Name = "星辉直升丹", ProductID = 9000121, ItemID = 8310086, PreviewPrice = 150, Description = "不足 1000 级升 1 级并保留经验。达到 1000 级后获得升级经验的 20%，至少 500 万。", Art = "T_ShopIcon16", Delivery = "Item"},
{Name = "经验洪流卷轴", ProductID = 9000122, ItemID = 8310087, PreviewPrice = 120, Description = "按选中宠物最高可进打工区结算 2 小时经验。每日限用 20 次。", Art = "T_ShopIcon17", Delivery = "Item"},
{Name = "时空聚宝令", ProductID = 9000123, ItemID = 8310088, PreviewPrice = 120, Description = "所有打工中的宠物结算 2 小时收益与掉落，不消耗派遣次数。每日限用 10 次。", Art = "T_ShopIcon18", Delivery = "Item"},
{Name = "超级时空聚宝令", ProductID = 9000124, ItemID = 8310089, PreviewPrice = 440, Description = "结算 8 小时收益，本次金币额外乘 1.3。每周限购 5 次。", Art = "T_ShopIcon19", Period = "Week", Limit = 5, Delivery = "Item"},
{Name = "全宠保姆周卡", ProductID = 9000125, ItemID = 8310090, PreviewPrice = 100, Description = "全仓宠物四维锁满，自动完美打工和续派，持续 7 天。", Art = "T_ShopIcon20", Delivery = "Item"},
{Name = "全宠保姆月卡", ProductID = 9000126, ItemID = 8310091, PreviewPrice = 360, Description = "保姆权益 30 天，每日获时空聚宝令×1。可与打工月卡、季卡叠加。", Art = "T_ShopIcon21", Delivery = "Item"},
{Name = "定魂锁", ProductID = 9000127, ItemID = 8310083, PreviewPrice = 20, Description = "洗练锁定 1、2、3 个槽位分别消耗 1、2、4 个。", Art = "T_ShopIcon22", Delivery = "Item"},
{Name = "神话洗练石", ProductID = 9000128, ItemID = 8310084, PreviewPrice = 80, Description = "高级洗练 1 次，仅出蓝、紫、橙、红词条，15 次保底红。", Art = "T_ShopIcon23", Delivery = "Item"},
{Name = "转生保级符", ProductID = 9000129, ItemID = 8310085, PreviewPrice = 120, Description = "本次转生少扣 30% 的所需等级，等级门槛不变。每次限用 1 张。", Art = "T_ShopIcon24", Delivery = "Item"},
{Name = "万能星魂碎片", ProductID = 9000130, ItemID = 8320010, PreviewPrice = 10, Description = "等量抵扣已拥有宠物的升星碎片，不能合成新宠物。", Art = "T_ShopIcon25", Delivery = "UniversalShard"},
{Name = "狂暴聚宝香炉", ProductID = 9000131, ItemID = 8310092, PreviewPrice = 180, Description = "1 小时内自身金币与经验×1.5，同房其他 3 人×1.2。重复使用刷新时间。", Art = "T_ShopIcon26", Delivery = "Item"},
{Name = "魅力皇冠", ProductID = 9000132, ItemID = 8310093, PreviewPrice = 100, Description = "选中宠物永久增加 150 魅力。", Art = "T_ShopIcon27", Delivery = "Item"}
}, CoinRows = {
"CWJJB",
"JCGL",
"BJMS",
"JZGT",
"LSPW",
"CWQLK",
"DJJYK"
}, ItemProducts = {
9000012,
9000013,
9000014,
9000009,
9000011,
9000002,
9000003,
9000007,
9000050,
9000051,
9000004,
9000005,
9000006,
9000231,
9000232,
9000233
}, PetEggs = {
"DJCWD",
"ZJCWD",
"GJCWD"
}, PetProducts = {
9000047,
9000048,
9000049,
9000061,
9000053,9000054,9000055,9000056,9000057,9000058,9000059,9000060
}, PassProducts = {
9000017,
9000018
}}

--- 目录和背包共享商品到礼包实体的映射。
local giftIDs=require("Script.Common.ShopGiftIDs")
for _,gift in ipairs(PetShopCatalog.Gifts) do
    gift.ItemID = giftIDs[gift.ProductID]
    if not gift.ItemID then error("缺少商城礼包实体编号 " .. tostring(gift.ProductID)) end
end
return PetShopCatalog
