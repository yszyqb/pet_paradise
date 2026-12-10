-- PlayerCompensationConfig.lua - 玩家补偿发放的唯一 Lua 配置真源（服务端读取）
--
-- 定位：
--   本文件是「按 UID / 玩家名发放一次性补偿」的唯一配置入口，不再另建 Excel / DataTable / 蓝图配置。
--   默认 Enabled=false、Grants 为空表：未显式填写时不会给任何玩家发放任何奖励。
--
-- 字段说明：
--   Enabled  boolean  总开关；只有 true 时登录补偿流程才会执行。
--   Grants   table[]  补偿批次数组；每个元素是一批补偿，批次之间互相独立。
--
--   Grants[i] 字段：
--     Tag     string  批次唯一标识（同一份配置内不得重复）。存档以该 Tag 记账，发放成功后永久去重；
--                     禁止复用旧 Tag 修改目标或奖励内容，否则该批次会进入 Review 并停止自动发放。
--     Targets table[] 目标玩家数组，元素为 { UID = "纯十进制UID字符串" } 或 { Name = "精确玩家名" }。
--                     规则：
--                       1) Targets 中存在任意 UID 条目时，本批次只按 UID 匹配，Name 条目一律忽略，
--                          不会因为 UID 未命中而降级成名称匹配；
--                       2) Targets 中完全没有 UID 条目时才按 Name 做精确匹配（区分大小写、不去空格、
--                          不做模糊/包含匹配）；玩家名与任意一个 Name 条目相等都会命中，同名条目全部命中；
--                       3) UID 必须是纯十进制字符串（如 "123456789"），不接受 PlayerKey、负数、空白或前缀。
--     Rewards table[] 奖励数组；每个元素的 Key 在本批次内必须唯一，且作为存档内逐项进度键。
--
--   Rewards[i] 字段：
--     Key      string  奖励项稳定标识（如 "item-double-card"）。禁止使用数组下标当稳定键；
--                      修改 Key 等同于修改批次定义，会触发 Review。
--     Kind     string  奖励类型，只能是以下五种之一：
--                        "BackpackItem"  背包道具（ID 必须存在于 UGCBattleItem 表）
--                        "Pet"           宠物（PetPool 或 PetID 二选一）
--                        "MonthlyCard"   月卡（按份数叠加 30 天权益）
--                        "SeasonalCard"  季卡（按份数叠加 90 天权益）
--                        "Catalog"       商城商品编号（唯一 37 项目录，见下方 Catalog 段）
--     Count    number  正整数份数；背包道具为实际发放数量，宠物必须为 1，卡片为购买份数。
--
--     Kind="Catalog" 时：
--       CompensationID string  商品编号，取值必须是 Script/Common/PlayerCompensationCatalog.lua 中的 37 项之一：
--                              C<UGCShopProductId>（如 C9000002）或 G:<CoinShop行名>（如 G:DJCWD）；
--                              也接受展示别名（如 Shop:DGFBK），解析后仍落到同一编号。
--       Count            number 商品份数：虚拟/实体物品实际数量 = Count * 该商品每份数量
--                              （基础干粮 C9000042 每份 3 个，Count=2 即 6 个）；宠物与卡为份数。
--
--       37 项完整对照（原商品行 / 展示名 / 发放语义）见 PlayerCompensationCatalog.lua 头部注释与
--       知识库 raw/pet_paradise/存档与数据/2026-12-01_玩家补偿发放_37项商品编号与孵化链.md。
--       下架商品（9000008 / 9000010 / 9000052）照样可补偿；表内不存在的 9000046 不伪造编号。
--
--     Kind="BackpackItem" 时：
--       ID     number  UGCBattleItem 表的 ItemID（例如 8310012），必须是表中真实存在的行。
--
--     Kind="Pet" 时（二选一，不得同时填写）：
--       PetPool string 宠物池行名，仅允许唯一宠物池 "QLCWD"（青龙）/ "BHCWD"（白虎）/ "HLCWD"（九尾狐）。
--                      发放时会同时写入 OasisPetPurchaseFlags 的 1/2/4 永久位；已拥有则记为 AlreadyOwned。
--       PetID   number PetData 表的 ItemID（1031..1053），用于普通宠物；已拥有同蓝图路径的宠物则记为 AlreadyOwned。
--                      随机宠物蛋池（DJCWD/ZJCWD/GJCWD/CSCWD）不在此列：补偿必须是确定性的，禁止随机。
--
--     Kind="MonthlyCard" / "SeasonalCard" 时：
--       不填 ID；Count 为份数。按购买权益口径发放：卡天数、购买赠品、当日每日权益（当天已领不重复）、
--       月卡首次助力 +5（只加一次）、月卡称号、季卡打工次数上限 >=500。
--
-- 失败与重试：
--   批次内每个 Reward 独立记账。背包容量不足 / 背包未就绪 / 明确 0 到账会保留 Pending，下次登录只补剩余数量；
--   发放过程中出现无法确认的结果（AddItemV2 异常、回读数量越界、宠物生成异常、账本保存失败等）会进入 Review，
--   停止自动发放，必须人工核对存档后再处理，避免重复发放。
--   Catalog 的官方虚拟物品走异步结果回调：RequestMark 只用于关联本次请求，不是后端幂等键；
--   成功回调按 UID/RequestMark/物品/数量精确匹配后才记 Done，超时或数量异常转 Review 并停止本进程后续虚拟发放，
--   迟到成功只把该次请求收敛为 Done，绝不重发；回调已确认但保存失败时只重试保存。
--   Catalog 宠物（固定宠物 / 随机蛋）先写宠物与孵化事件再通知客户端播放动画；动画失败只会补通知，
--   永远不会因为动画状态重新生成宠物；随机蛋结果在副作用前冻结进账本，重试不重新抽取。
--
-- 填写模板（复制到 Grants 中并去掉注释；下面只是占位符，不是有效测试奖励）：
--[[
    {
        Tag = "2026-12-01-example",
        Targets = {
            { UID = "123456789" },      -- UID 优先；存在 UID 条目时 Name 不参与匹配
            { Name = "精确玩家名" },     -- 仅在没有任何 UID 条目时生效
        },
        Rewards = {
            { Key = "item-double-card", Kind = "BackpackItem", ID = 8310012, Count = 1 },
            { Key = "pet-QLCWD", Kind = "Pet", PetPool = "QLCWD", Count = 1 },
            { Key = "monthly-1", Kind = "MonthlyCard", Count = 1 },
            { Key = "seasonal-1", Kind = "SeasonalCard", Count = 1 },
            -- Catalog：按商城原商品补偿，Count 是商品份数（不是虚拟物品个数）
            { Key = "shop-double-card", Kind = "Catalog", CompensationID = "C9000002", Count = 1 },
            { Key = "shop-dry-food", Kind = "Catalog", CompensationID = "C9000042", Count = 2 }, -- 每份 3 个 → 实发 6 个
            { Key = "shop-coin-egg", Kind = "Catalog", CompensationID = "G:DJCWD", Count = 1 },
        },
    },
]]
local PlayerCompensationConfig = {
    Enabled = true, -- 总开关：本轮开启指定玩家一次性补偿（见项目记录）；未发布前不会影响线上
    Grants = {
        {
            Tag = "comp-20261202-uid3377034543-work-exp-01",
            Targets = {
                { UID = "3377034543" },
            },
            Rewards = {
                { Key = "perfect-work-card", Kind = "Catalog", CompensationID = "C9000003", Count = 2 },
                { Key = "high-exp-card", Kind = "Catalog", CompensationID = "C9000006", Count = 2 },
            },
        },
    }, -- 补偿批次数组：仅本批指定玩家；其他批次如存在须原样保留
}

return PlayerCompensationConfig
