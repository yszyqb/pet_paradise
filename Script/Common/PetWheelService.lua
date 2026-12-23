--- 宠物抽奖轮盘（S1 奖池 + 50/10 大小保底 + 重复宠转化 + 幸运星砂商店 + SSR/UR 自选箱）服务端权威与共享配置模块
local PetWheelService = {}

local PetMasterConfig = require("Script.Common.PetMasterConfig")
local Phase2ArchiveHelper = require("Script.Common.Utils.Phase2ArchiveHelper")
local TimeUtils = require("Script.Common.Utils.TimeUtils")

-- ==================== 商业化商品与实体道具常量 ====================
PetWheelService.PRODUCT_DAILY_SINGLE = 9000231 -- 每日特惠单抽券（30 绿洲币，日限 1）
PetWheelService.PRODUCT_SINGLE = 9000232       -- 轮盘单抽券（100 绿洲币）
PetWheelService.PRODUCT_TEN = 9000233          -- 轮盘十连券（900 绿洲币）

PetWheelService.VOUCHER_PRODUCTS = {
    [9000231] = { productId = 9000231, itemId = 8310108, count = 1, price = 30,  isDailyDiscount = true,  name = "每日特惠单抽券", icon = "/pet_paradise/Asset/UI/ShopFull/T_ShopIcon46.T_ShopIcon46", desc = "每日特惠30绿洲币购轮盘单抽券×1（每日限1）" },
    [9000232] = { productId = 9000232, itemId = 8310108, count = 1, price = 100, isDailyDiscount = false, name = "轮盘单抽券",     icon = "/pet_paradise/Asset/UI/ShopFull/T_ShopIcon46.T_ShopIcon46", desc = "购买轮盘单抽券×1" },
    [9000233] = { productId = 9000233, itemId = 8310109, count = 1, price = 900, isDailyDiscount = false, name = "轮盘十连券",     icon = "/pet_paradise/Asset/UI/ShopFull/T_ShopIcon47.T_ShopIcon47", desc = "购买轮盘十连券×1（9折优惠）" },
}

PetWheelService.ITEM_TICKET_SINGLE = 8310108
PetWheelService.ITEM_TICKET_TEN = 8310109
PetWheelService.ITEM_BOX_SSR = 8310106
PetWheelService.ITEM_BOX_UR = 8310107
PetWheelService.ITEM_UNIVERSAL_SHARD = 8320010
PetWheelService.ITEM_LUCKY_STAR_SAND = 8320020

PetWheelService.SSR_PITY_MAX = 10
PetWheelService.UR_PITY_MAX = 50
PetWheelService.SAND_PER_SPIN = 10
PetWheelService.DUPLICATE_SSR_SHARD = 50
PetWheelService.DUPLICATE_SSR_SAND = 30
PetWheelService.DUPLICATE_UR_SHARD = 100
PetWheelService.DUPLICATE_UR_SAND = 100
PetWheelService.TOTAL_WEIGHT = 10000

-- ==================== S1 轮盘奖池与 8 格权重配置 ====================
PetWheelService.POOL_UR_S1 = { "UR_01", "UR_02" }
PetWheelService.POOL_SSR_S1 = { "SSR_01", "SSR_02", "SSR_03", "SSR_04", "SSR_05", "SSR_06" }

PetWheelService.WHEEL_SLOTS = {
    { slot = 1, weight = 150,  probText = "1.50%",  kind = "pet_pool",        pool = "UR",  rarity = "UR",  count = 1, title = "限定 UR 至尊神兽",   itemId = 0 },
    { slot = 2, weight = 850,  probText = "8.50%",  kind = "pet_pool",        pool = "SSR", rarity = "SSR", count = 1, title = "轮盘 SSR 新宠",      itemId = 0 },
    { slot = 3, weight = 1000, probText = "10.00%", kind = "item",            itemId = 8310084, count = 2, title = "神话洗练石×2" },
    { slot = 4, weight = 1200, probText = "12.00%", kind = "item",            itemId = 8320003, count = 1, title = "时空聚宝令×1" },
    { slot = 5, weight = 1500, probText = "15.00%", kind = "item",            itemId = 8320001, count = 1, title = "星辉直升丹×1" },
    { slot = 6, weight = 1800, probText = "18.00%", kind = "item",            itemId = 8310083, count = 3, title = "定魂锁×3" },
    { slot = 7, weight = 1500, probText = "15.00%", kind = "item",            itemId = 8310085, count = 1, title = "转生保级符×1" },
    { slot = 8, weight = 2000, probText = "20.00%", kind = "universal_shard", itemId = 8320010, count = 5, title = "万能星魂碎片×5" },
}

-- ==================== 幸运星砂兑换商店配置 ====================
PetWheelService.SAND_SHOP_ITEMS = {
    { id = "sand_box_ssr",         order = 1, name = "SSR新宠自选箱",   costSand = 150, limitType = "none",   limitCount = 0,  kind = "item",            itemId = 8310106, count = 1,  desc = "打开后自选 S1 轮盘 6 只 SSR 新宠之一" },
    { id = "sand_box_ur",          order = 2, name = "UR至尊神兽自选箱", costSand = 500, limitType = "period", limitCount = 2,  kind = "item",            itemId = 8310107, count = 1,  desc = "每期限购 2 次，自选赤焰祥麟或瑞雪天马" },
    { id = "sand_universal_shard", order = 3, name = "万能星魂碎片×10", costSand = 30,  limitType = "weekly", limitCount = 20, kind = "universal_shard", itemId = 8320010, count = 10, desc = "每周限购 20 次（跨周一0点刷新），1:1替代非UR碎片" },
    { id = "sand_myth_stone",      order = 4, name = "神话洗练石×1",     costSand = 25,  limitType = "none",   limitCount = 0,  kind = "item",            itemId = 8310084, count = 1,  desc = "高级词条洗练材料，使用后可洗练高品阶词条" },
}

local _sandShopById = {}
for _, item in ipairs(PetWheelService.SAND_SHOP_ITEMS) do
    _sandShopById[item.id] = item
end

function PetWheelService.GetSandShopItem(shopItemId)
    return _sandShopById[tostring(shopItemId or "")]
end

-- ==================== 时间口径工具（本机时区：日 YYYY-MM-DD & 周一 0 点） ====================

local function SafeNowSec(nowSecOverride)
    if type(nowSecOverride) == "number" and nowSecOverride > 0 then
        return math.floor(nowSecOverride)
    end
    if TimeUtils and TimeUtils.GetCurrentTimeSec then
        local ok, sec = pcall(TimeUtils.GetCurrentTimeSec)
        if ok and type(sec) == "number" and sec > 0 then
            return math.floor(sec)
        end
    end
    return math.floor(os.time())
end

--- 获取本机时区日期字符串（YYYY-MM-DD）
--- @param nowSec number|nil
--- @return string
function PetWheelService.GetLocalDateString(nowSec)
    local sec = SafeNowSec(nowSec)
    return tostring(os.date("%Y-%m-%d", sec))
end

--- 计算指定时间戳所在自然周的周一 00:00:00（本机时区）Unix 时间戳
--- @param nowSec number|nil
--- @return number weekStartSec
function PetWheelService.GetLocalWeekStartSec(nowSec)
    local sec = SafeNowSec(nowSec)
    local t = os.date("*t", sec)
    -- Lua os.date("*t").wday: 1=周日, 2=周一, ..., 7=周六
    local daysSinceMonday = (t.wday + 5) % 7
    local offsetInWeek = daysSinceMonday * 86400 + (t.hour or 0) * 3600 + (t.min or 0) * 60 + (t.sec or 0)
    return sec - offsetInWeek
end

--- 统一生成商城每日/每周周期标识键，供服务端入账与客户端同步筛选复用。
--- @param period string "Day" | "Week"
--- @param nowSec number|nil
--- @return string periodKey
function PetWheelService.GetShopPeriodKey(period, nowSec)
    if period == "Day" then
        return PetWheelService.GetLocalDateString(nowSec)
    end
    return "W_" .. tostring(PetWheelService.GetLocalWeekStartSec(nowSec))
end

--- 检查并执行星砂商店跨周一 0 点自动刷新
--- @param state table Controller._Phase2State
--- @param nowSec number|nil
--- @return boolean didReset
function PetWheelService.RefreshWeeklyResetIfNeeded(state, nowSec)
    if type(state) ~= "table" then
        return false
    end
    state.WheelPity = type(state.WheelPity) == "table" and state.WheelPity or {}
    local weekStartSec = PetWheelService.GetLocalWeekStartSec(nowSec)
    local recordedResetAt = tonumber(state.WheelPity.sandWeeklyResetAt) or 0
    if recordedResetAt < weekStartSec then
        state.WheelPity.sandWeeklyResetAt = weekStartSec
        state.WheelPity.sandWeeklyCounts = {}
        return true
    end
    state.WheelPity.sandWeeklyCounts = type(state.WheelPity.sandWeeklyCounts) == "table" and state.WheelPity.sandWeeklyCounts or {}
    state.WheelPity.sandPeriodCounts = type(state.WheelPity.sandPeriodCounts) == "table" and state.WheelPity.sandPeriodCounts or {}
    return false
end

--- 判断今日 3 元每日首抽特惠是否仍可用
--- @param state table|nil
--- @param nowSec number|nil
--- @return boolean
function PetWheelService.IsDailyDiscountAvailable(state, nowSec)
    local today = PetWheelService.GetLocalDateString(nowSec)
    local wp = type(state) == "table" and state.WheelPity or nil
    local usedDate = wp and tostring(wp.dailyDiscountDate or wp.freeDay or "") or ""
    return usedDate ~= today
end

-- ==================== 奖励解析、已拥有集合与图鉴同步 ====================

--- 解析轮盘指定格子实际发放的道具列表（自动响应 UsePhase3Items 开关）
--- @param slotCfg table
--- @return table `{ { itemId, count, name }, ... }`
function PetWheelService.ResolveSlotRewardItems(slotCfg)
    if type(slotCfg) ~= "table" then
        return {}
    end
    if slotCfg.kind == "item" then
        return PetMasterConfig.ResolveRewardItems(slotCfg.itemId, slotCfg.count or 1)
    end
    if slotCfg.kind == "phase3_item" then
        return PetMasterConfig.ResolveRewardItems(slotCfg.itemId, slotCfg.count or 1)
    end
    return {}
end

--- 构建玩家当前已拥有宠物 PetKey 集合（支持真实运行时 PetDataStrct/PetDataArr 与离线测试表）
--- 绝不因 ProxyPetPath 误判老宠为新宠：优先读 PetKey，仅无 PetKey 时按正式 PetPath 匹配。
--- @param controller userdata|table|nil
--- @return table ownedPetKeys `{ [petKey] = true }`
function PetWheelService.CollectOwnedPetKeys(controller)
    local owned = {}
    if not controller then
        return owned
    end

    local function MarkFromRecord(rec, isLuaTable)
        if not rec then
            return
        end
        local petPath, petKey, modelName, runtimeActor = nil, nil, nil, nil
        if isLuaTable then
            petPath = rec.Path or rec.PetPath
            petKey = rec.PetKey
            modelName = rec.UI3D or rec.ModelName
            runtimeActor = rec.PetActor
        else
            -- 真实引擎 PetDataStrct 元素为 UStruct userdata，仅访问已定义字段 Path / PetActor，
            -- 严禁读取不存在的 UI3D / PetKey / StarLevel / RebirthLevel，避免引擎打印 LuaExtend_GetProp 错误。
            pcall(function()
                petPath = rec.Path
                runtimeActor = rec.PetActor
            end)
        end
        if (not petKey or petKey == "") and runtimeActor then
            local runtimeMeta = Phase2ArchiveHelper.GetPetRuntimeMeta and Phase2ArchiveHelper.GetPetRuntimeMeta(controller, runtimeActor) or nil
            if type(runtimeMeta) == "table" and type(runtimeMeta.PetKey) == "string" and runtimeMeta.PetKey ~= "" then
                petKey = runtimeMeta.PetKey
            end
        end
        local cfg = nil
        if type(petKey) == "string" and petKey ~= "" then
            cfg = PetMasterConfig.GetByPetKey(petKey)
        elseif type(petPath) == "string" and petPath ~= "" then
            cfg = PetMasterConfig.GetByPetPath(petPath)
        elseif type(modelName) == "string" and modelName ~= "" then
            cfg = PetMasterConfig.GetByModelName(modelName)
        end
        if cfg and cfg.PetKey then
            owned[cfg.PetKey] = true
        elseif type(petKey) == "string" and petKey ~= "" then
            owned[petKey] = true
        end
    end

    local okStruct, structList = pcall(function() return controller.PetDataStrct end)
    if okStruct and structList then
        local count = 0
        pcall(function() count = #structList end)
        for i = 1, count do
            local rec = structList[i]
            MarkFromRecord(rec, type(rec) == "table")
        end
    end

    local okArr, actorArr = pcall(function() return controller.PetDataArr end)
    if okArr and actorArr then
        local count = 0
        pcall(function() count = #actorArr end)
        for i = 1, count do
            local actor = actorArr[i]
            if actor then
                if type(actor) == "table" then
                    MarkFromRecord(actor, true)
                else
                    local runtimeMeta = Phase2ArchiveHelper.GetPetRuntimeMeta and Phase2ArchiveHelper.GetPetRuntimeMeta(controller, actor) or nil
                    if type(runtimeMeta) == "table" then
                        MarkFromRecord({
                            PetKey = runtimeMeta.PetKey,
                            PetPath = runtimeMeta.PetPath,
                            ModelName = runtimeMeta.ModelName,
                            PetActor = actor,
                        }, true)
                    end
                end
            end
        end
    end

    local okMeta, metaMap = pcall(function() return controller._ClientPetMetaBySlot end)
    if okMeta and type(metaMap) == "table" then
        for _, meta in pairs(metaMap) do
            if type(meta) == "table" and type(meta.petKey) == "string" and meta.petKey ~= "" then
                owned[meta.petKey] = true
            end
        end
    end

    return owned
end

--- 记录宠物图鉴点亮（只增不减）
--- @param state table
--- @param petKey string
--- @param starLevel number|nil
--- @param rebirthLevel number|nil
function PetWheelService.RecordDexUnlock(state, petKey, starLevel, rebirthLevel)
    if type(state) ~= "table" or type(petKey) ~= "string" or petKey == "" then
        return
    end
    state.PetDexUnlocked = type(state.PetDexUnlocked) == "table" and state.PetDexUnlocked or { pets = {}, claimedBonds = 0, claimedMilestones = 0, backfillDone = false }
    state.PetDexUnlocked.pets = type(state.PetDexUnlocked.pets) == "table" and state.PetDexUnlocked.pets or {}
    local cur = state.PetDexUnlocked.pets[petKey]
    local star = math.max(0, math.min(5, math.floor(tonumber(starLevel) or 0)))
    local rebirth = math.max(0, math.floor(tonumber(rebirthLevel) or 0))
    if type(cur) ~= "table" then
        state.PetDexUnlocked.pets[petKey] = {
            unlocked = true,
            maxStar = star,
            maxRebirth = rebirth,
        }
    else
        cur.unlocked = true
        cur.maxStar = math.max(tonumber(cur.maxStar) or 0, star)
        cur.maxRebirth = math.max(tonumber(cur.maxRebirth) or 0, rebirth)
    end
end

--- 构建发往客户端的轻量 Phase2 同步快照（含每个仓库槽的 petKey/starLevel/rebirthLevel 映射）
--- @param controller userdata|table
--- @param nowSec number|nil
--- @return table payload
function PetWheelService.BuildClientSyncPayload(controller, nowSec)
    local state = Phase2ArchiveHelper.GetControllerState(controller)
    PetWheelService.RefreshWeeklyResetIfNeeded(state, nowSec)
    local sec = SafeNowSec(nowSec)
    local petMetaBySlot = {}
    -- 业务槽来自仓库，不能以宠物结构数组顺序推断同种宠物的身份。
    local warehouse = controller and controller.WarehouseData
    local slotByActor = {}
    if warehouse then
        for slot = 1, #warehouse do
            local entry = warehouse[slot]
            if entry and entry.PetActor then
                slotByActor[entry.PetActor] = slot
            end
        end
    end
    local ExpLevelUp = require("Script.gamemode.ExpLevelUp") -- 仅读服务端权威等级与稳定记录。
    local okStruct, structList = pcall(function() return controller.PetDataStrct end)
    if okStruct and structList then
        local count = 0
        pcall(function() count = #structList end)
        for i = 1, count do
            local item = structList[i]
            if item then
                local petPath, ui3d, petActor = nil, nil, nil
                local petKey, starLevel, rebirthLevel = nil, nil, nil
                if type(item) == "table" then
                    petPath = item.Path or item.PetPath
                    ui3d = item.UI3D or item.ModelName
                    petActor = item.PetActor
                    petKey = item.PetKey
                    starLevel = tonumber(item.StarLevel)
                    rebirthLevel = tonumber(item.RebirthLevel)
                else
                    -- 真实 PetDataStrct UStruct 仅读已存在属性 Path / PetActor，禁止访问 UI3D/StarLevel/RebirthLevel 刷屏报错。
                    pcall(function()
                        petPath = item.Path
                        petActor = item.PetActor
                    end)
                end
                local runtimeMeta = petActor and Phase2ArchiveHelper.GetPetRuntimeMeta and Phase2ArchiveHelper.GetPetRuntimeMeta(controller, petActor) or nil
                if type(runtimeMeta) == "table" then
                    if (not petKey or petKey == "") and type(runtimeMeta.PetKey) == "string" and runtimeMeta.PetKey ~= "" then
                        petKey = runtimeMeta.PetKey
                    end
                    if (starLevel == nil or starLevel == 0) and runtimeMeta.StarLevel ~= nil then
                        starLevel = tonumber(runtimeMeta.StarLevel)
                    end
                    if (rebirthLevel == nil or rebirthLevel == 0) and runtimeMeta.RebirthLevel ~= nil then
                        rebirthLevel = tonumber(runtimeMeta.RebirthLevel)
                    end
                end
                local cfg = PetMasterConfig.ResolvePetConfig(petPath, petKey, ui3d)
                local slot = petActor and slotByActor[petActor] or nil -- 目标仓库原槽
                if not next(slotByActor) then
                    slot = i -- 仓库尚未初始化时兼容原有同步顺序。
                end
                if slot then
                    local level = ExpLevelUp.GetAuthoritativeValues(controller, item, petActor)
                    petMetaBySlot[slot] = {
                        isFavorite = runtimeMeta ~= nil and runtimeMeta.IsFavorite == true,
                        level = math.max(1, math.floor(tonumber(level) or 1)),
                        petKey = (cfg and cfg.PetKey) or petKey or "",
                        starLevel = math.max(0, math.min(5, math.floor(tonumber(starLevel) or 0))),
                        rebirthLevel = math.max(0, math.floor(tonumber(rebirthLevel) or 0)),
                    }
                end
            end
        end
    end

    local cleanCardEndTime = 0
    pcall(function()
        local WorkTimedCardHelper = require("Script.Common.Utils.WorkTimedCardHelper")
        if WorkTimedCardHelper and WorkTimedCardHelper.IsShitAutoCleanActive then
            local cleanActive, endTime = WorkTimedCardHelper.IsShitAutoCleanActive(controller)
            if cleanActive and tonumber(endTime) then
                cleanCardEndTime = tonumber(endTime) or 0
            end
        end
    end)

    local ownedMap = PetWheelService.CollectOwnedPetKeys(controller)
    local todayKey = PetWheelService.GetShopPeriodKey("Day", sec)
    local weekKey = PetWheelService.GetShopPeriodKey("Week", sec)
    local shopLimits = {}
    local rawLimits = type(state.ShopBenefits) == "table" and state.ShopBenefits.limits or nil
    if type(rawLimits) == "table" then
        for pidKey, rec in pairs(rawLimits) do
            if type(rec) == "table" and (rec.period == todayKey or rec.period == weekKey) then
                local cnt = math.floor(tonumber(rec.count) or 0)
                if cnt > 0 then
                    shopLimits[tostring(pidKey)] = cnt
                end
            end
        end
    end
    local ticketCounts = { single = 0, ten = 0 }
    if UGCBackpackSystemV2 and UGCBackpackSystemV2.GetItemCountV2 then
        local pawn = UGCGameSystem and UGCGameSystem.GetPlayerPawnByPlayerController and UGCGameSystem.GetPlayerPawnByPlayerController(controller) or controller
        local ok1, c1 = pcall(UGCBackpackSystemV2.GetItemCountV2, pawn, PetWheelService.ITEM_TICKET_SINGLE)
        local ok2, c2 = pcall(UGCBackpackSystemV2.GetItemCountV2, pawn, PetWheelService.ITEM_TICKET_TEN)
        ticketCounts.single = (ok1 and math.max(0, math.floor(tonumber(c1) or 0))) or 0
        ticketCounts.ten = (ok2 and math.max(0, math.floor(tonumber(c2) or 0))) or 0
    end
    return {
        serverTimeSec = sec,
        todayDate = PetWheelService.GetLocalDateString(sec),
        weekStartSec = PetWheelService.GetLocalWeekStartSec(sec),
        dailyDiscountAvailable = PetWheelService.IsDailyDiscountAvailable(state, sec),
        ShitAutoCleanEndTime = cleanCardEndTime,
        TempleLevels = state.TempleLevels,
        WheelPity = state.WheelPity,
        SoulWallet = state.SoulWallet,
        PetDexUnlocked = state.PetDexUnlocked,
        PendingRewardCount = type(state.PendingRewardItems) == "table" and #state.PendingRewardItems or 0,
        PetMetaBySlot = petMetaBySlot,
        OwnedPetKeys = ownedMap,
        ShopLimits = shopLimits,
        TicketCounts = ticketCounts,
    }
end

-- ==================== 8 格权重抽取 & 50/10 大小保底核心状态机 ====================

--- 基于权重表抽取格子序号 1..8
--- @param rng function|nil 传入 `rng(1, 10000)`，默认 `math.random`
--- @return number slotIdx
function PetWheelService.RollWeightedSlot(rng)
    local randomFn = type(rng) == "function" and rng or math.random
    local roll = randomFn(1, PetWheelService.TOTAL_WEIGHT)
    local acc = 0
    for _, slotCfg in ipairs(PetWheelService.WHEEL_SLOTS) do
        acc = acc + slotCfg.weight
        if roll <= acc then
            return slotCfg.slot
        end
    end
    return #PetWheelService.WHEEL_SLOTS
end

--- 从指定池抽取一只宠物：优先从未拥有池等权随机；全拥有时全池等权随机
--- @param pool table 宠物 PetKey 数组
--- @param ownedSet table `{ [petKey] = true }`
--- @param rng function|nil
--- @return string petKey
function PetWheelService.PickPreferUnowned(pool, ownedSet, rng)
    local randomFn = type(rng) == "function" and rng or math.random
    local unowned = {}
    for _, petKey in ipairs(pool) do
        if not ownedSet[petKey] then
            unowned[#unowned + 1] = petKey
        end
    end
    local candidates = (#unowned > 0) and unowned or pool
    local idx = randomFn(1, #candidates)
    return candidates[idx]
end

--- 纯状态机单抽步进（支持 UE 运行时与离线千次压测共用同一逻辑）
--- @param state table Controller._Phase2State
--- @param ownedSet table 当前已拥有 PetKey 集合（新获宠时原地标记 ownedSet[petKey]=true）
--- @param grantPetFn function|nil `grantPetFn(petKey, cfg) -> boolean`；离线测试可传 stub
--- @param grantItemFn function|nil `grantItemFn(itemId, count, source) -> string status, number granted, number queued`
--- @param rng function|nil 随机数生成器 `rng(min, max)`
--- @return table spinResult
function PetWheelService.ExecuteSingleSpin(state, ownedSet, grantPetFn, grantItemFn, rng)
    state.WheelPity = type(state.WheelPity) == "table" and state.WheelPity or {}
    state.WheelPity.ssr = math.max(0, math.floor(tonumber(state.WheelPity.ssr) or 0)) + 1
    state.WheelPity.ur = math.max(0, math.floor(tonumber(state.WheelPity.ur) or 0)) + 1

    local slotIdx
    local triggeredPity = "none"
    if state.WheelPity.ur >= PetWheelService.UR_PITY_MAX then
        slotIdx = 1
        triggeredPity = "UR"
    elseif state.WheelPity.ssr >= PetWheelService.SSR_PITY_MAX then
        slotIdx = 2
        triggeredPity = "SSR"
    else
        slotIdx = PetWheelService.RollWeightedSlot(rng)
    end

    if slotIdx == 1 then
        state.WheelPity.ur = 0
        state.WheelPity.ssr = 0
    elseif slotIdx == 2 then
        state.WheelPity.ssr = 0
    end

    local slotCfg = PetWheelService.WHEEL_SLOTS[slotIdx]
    local result = {
        slot = slotIdx,
        triggeredPity = triggeredPity,
        baseSandGain = PetWheelService.SAND_PER_SPIN,
        bonusSandGain = 0,
        rarity = slotCfg.rarity or "ITEM",
        kind = slotCfg.kind,
        title = slotCfg.title,
        isNewPet = false,
        isDuplicatePet = false,
        petKey = nil,
        petName = nil,
        modelName = nil,
        exclusiveShardId = 0,
        exclusiveShardGain = 0,
        universalShardGain = 0,
        grantedItems = {},
        hatchInfo = nil,
    }

    if slotCfg.kind == "pet_pool" then
        local pool = (slotCfg.pool == "UR") and PetWheelService.POOL_UR_S1 or PetWheelService.POOL_SSR_S1
        local pickedKey = PetWheelService.PickPreferUnowned(pool, ownedSet, rng)
        local cfg = PetMasterConfig.GetByPetKey(pickedKey)
        result.petKey = pickedKey
        result.petName = cfg and cfg.DisplayName or pickedKey
        result.rarity = cfg and cfg.RarityGroup or slotCfg.rarity
        local _, effectiveModelName = PetMasterConfig.GetEffectivePetPath(pickedKey)
        result.modelName = effectiveModelName or (cfg and cfg.ModelName) or ""

        if ownedSet[pickedKey] then
            local shardGain = (slotCfg.pool == "UR") and PetWheelService.DUPLICATE_UR_SHARD or PetWheelService.DUPLICATE_SSR_SHARD
            local bonusSand = (slotCfg.pool == "UR") and PetWheelService.DUPLICATE_UR_SAND or PetWheelService.DUPLICATE_SSR_SAND
            Phase2ArchiveHelper.AddExclusiveShard(state, pickedKey, shardGain)
            Phase2ArchiveHelper.AddLuckyStarSand(state, bonusSand)
            PetWheelService.RecordDexUnlock(state, pickedKey, 0, 0)
            result.isDuplicatePet = true
            result.exclusiveShardId = cfg and cfg.ExclusiveShardId or 0
            result.exclusiveShardGain = shardGain
            result.bonusSandGain = bonusSand
            result.title = string.format("%s（重复→专属碎片×%d + 星砂×%d）", result.petName, shardGain, bonusSand)
        else
            local granted = true
            if type(grantPetFn) == "function" then
                granted = grantPetFn(pickedKey, cfg) == true
            end
            if granted then
                ownedSet[pickedKey] = true
                PetWheelService.RecordDexUnlock(state, pickedKey, 0, 0)
                result.isNewPet = true
                result.title = string.format("新宠物：%s", result.petName)
                result.hatchInfo = {
                    petKey = pickedKey,
                    petName = result.petName,
                    modelName = result.modelName,
                }
            else
                -- 极端异常兜底：生成失败时仍折算为等值碎片避免玩家资产损失
                local shardGain = (slotCfg.pool == "UR") and PetWheelService.DUPLICATE_UR_SHARD or PetWheelService.DUPLICATE_SSR_SHARD
                Phase2ArchiveHelper.AddExclusiveShard(state, pickedKey, shardGain)
                result.isDuplicatePet = true
                result.exclusiveShardId = cfg and cfg.ExclusiveShardId or 0
                result.exclusiveShardGain = shardGain
                result.title = string.format("%s（生成兜底→专属碎片×%d）", result.petName, shardGain)
            end
        end
    elseif slotCfg.kind == "universal_shard" then
        local gain = slotCfg.count or 5
        Phase2ArchiveHelper.AddUniversalShard(state, gain)
        result.universalShardGain = gain
        result.grantedItems[#result.grantedItems + 1] = { itemId = PetWheelService.ITEM_UNIVERSAL_SHARD, count = gain, name = "万能星魂碎片", inWallet = true }
    else
        local resolved = PetWheelService.ResolveSlotRewardItems(slotCfg)
        for _, entry in ipairs(resolved) do
            local status = "Granted"
            local grantedCount = entry.count
            local queuedCount = 0
            if type(grantItemFn) == "function" then
                status, grantedCount, queuedCount = grantItemFn(entry.itemId, entry.count, "PetWheelSlot" .. tostring(slotIdx))
            end
            result.grantedItems[#result.grantedItems + 1] = {
                itemId = entry.itemId,
                count = entry.count,
                name = entry.name,
                status = status,
                grantedCount = grantedCount,
                queuedCount = queuedCount,
            }
        end
    end

    Phase2ArchiveHelper.AddLuckyStarSand(state, PetWheelService.SAND_PER_SPIN)
    return result
end

-- ==================== UE 服务端权威执行入口 ====================

local function SendTip(controller, msg)
    if not controller or not UnrealNetwork or not UnrealNetwork.CallUnrealRPC then
        return
    end
    pcall(function()
        UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientShowTiShi", tostring(msg))
    end)
end

local function SaveArchiveNow(controller, reason)
    if not controller then
        return false, "no_controller"
    end
    local ok, ControllerExitGame = pcall(require, "Script.gamemode.ControllerExitGame")
    if not ok or not ControllerExitGame or not ControllerExitGame.UpdatePlayerArchive then
        return false, "no_exit_game"
    end
    local saveOk, reasonOrErr = ControllerExitGame.UpdatePlayerArchive(controller, reason, function(PlayerData)
        Phase2ArchiveHelper.MergeIntoArchive(PlayerData, controller)
        return true
    end)
    return saveOk == true, reasonOrErr
end

local function IsArchiveReadyForMutation(controller)
    if not controller then
        return false, "nil_controller"
    end
    if controller._ArchiveExitStarted == true then
        return false, "archive_exit_started"
    end
    local archiveReady = false
    pcall(function()
        if controller.IsPetArchiveReady then
            archiveReady = controller:IsPetArchiveReady() == true
        else
            archiveReady = controller._PetArchiveReady == true
        end
    end)
    if archiveReady ~= true then
        return false, "archive_not_ready"
    end
    return true, nil
end

--- 在服务端为玩家生成一只新宠物（按 PetKey 解析占位代理并写入 PetKey）
--- @param controller userdata
--- @param petKey string
--- @return boolean ok
local function GrantNewPetByKeyServer(controller, petKey)
    local cfg = PetMasterConfig.GetByPetKey(petKey)
    if not cfg then
        return false
    end
    local playerKey = UGCGameSystem.GetPlayerKeyByPlayerController(controller)
    local playerState = playerKey and UGCGameSystem.GetPlayerStateByPlayerKey(playerKey) or UGCGameSystem.GetPlayerStateByPlayerController(controller)
    if not playerState or not playerState.SpawnPet then
        return false
    end
    local effectivePath, effectiveModelName = PetMasterConfig.GetEffectivePetPath(petKey)
    if not effectivePath or effectivePath == "" then
        return false
    end
    local ok, spawnedActor = pcall(function()
        return playerState:SpawnPet(
            effectivePath,
            { X = 0, Y = 0, Z = 0 },
            { X = 1.0, Y = 1.0, Z = 1.0 },
            cfg.DisplayName,
            cfg.IconPath or "",
            nil,
            effectiveModelName or cfg.ModelName,
            cfg.PetKey
        )
    end)
    return ok and spawnedActor ~= nil
end

--- 安全读取并扣减指定数量背包物品（校验扣前后差值恰等于 needCount）
--- @param controller userdata
--- @param itemId number
--- @param needCount number
--- @param haltFlagKey string|nil
--- @return boolean ok
--- @return string reason "ok" | "insufficient" | "read_error" | "consume_zero" | "consume_mismatch"
local function ConsumeBackpackItemExact(controller, itemId, needCount, haltFlagKey)
    local qty = math.max(1, math.floor(tonumber(needCount) or 1))
    local countOk, beforeRaw = pcall(function()
        return UGCBackpackSystemV2.GetItemCountV2(controller, itemId)
    end)
    local beforeCount = countOk and tonumber(beforeRaw) or nil
    if beforeCount == nil then
        if haltFlagKey then controller[haltFlagKey] = true end
        return false, "read_error"
    end
    if beforeCount < qty then
        return false, "insufficient"
    end
    local removeOk, removeErr = pcall(function()
        UGCBackpackSystemV2.RemoveItemV2(controller, itemId, qty)
    end)
    if not removeOk then
        ugcprint("【PetWheelService+ConsumeBackpackItemExact】警告: RemoveItemV2异常, ItemID=" .. tostring(itemId) .. ", Err=" .. tostring(removeErr))
    end
    local afterOk, afterRaw = pcall(function()
        return UGCBackpackSystemV2.GetItemCountV2(controller, itemId)
    end)
    local afterCount = afterOk and tonumber(afterRaw) or nil
    if afterCount == nil then
        if haltFlagKey then controller[haltFlagKey] = true end
        return false, "read_error"
    end
    local consumed = beforeCount - afterCount
    if consumed == 0 then
        return false, "consume_zero"
    end
    if consumed ~= qty then
        if haltFlagKey then controller[haltFlagKey] = true end
        return false, "consume_mismatch"
    end
    return true, "ok"
end

--- 服务端处理：购买 3 档轮盘券回调（在 UGCPlayerController:OnBuyPet 中调用）
--- @param controller userdata
--- @param productId number
--- @param count number|nil
--- @param opts table|nil 可选 `{ clockSec = number, skipDedup = boolean }`（测试用）
--- @return boolean handled
function PetWheelService.HandleVoucherPurchaseCallback(controller, productId, count, opts)
    local pid = tonumber(productId) or 0
    local spec = PetWheelService.VOUCHER_PRODUCTS[pid]
    if not spec then
        return false
    end
    if not controller or not controller:HasAuthority() then
        return true
    end
    -- PIE 下 BuyUGCCommodityResultDelegate 可能在 1ms 内连续触发两次同一订单，做 0.25s 短窗幂等防重。
    local skipDedup = type(opts) == "table" and opts.skipDedup == true
    local nowClock = (type(opts) == "table" and tonumber(opts.clockSec))
        or (os and os.clock and os.clock())
        or 0
    if not skipDedup and controller._wheelLastBuyProductId == pid then
        local prevClock = tonumber(controller._wheelLastBuyClock) or -999
        local delta = nowClock - prevClock
        if delta >= 0 and delta < 0.25 then
            ugcprint("【PetWheelService+HandleVoucherPurchaseCallback】拦截同订单短窗重复回调, ProductID=" .. tostring(pid) .. ", dt=" .. tostring(delta))
            return true
        end
    end
    controller._wheelLastBuyProductId = pid
    controller._wheelLastBuyClock = nowClock
    local units = math.max(1, math.floor(tonumber(count) or 1)) * (spec.count or 1)
    if controller._ArchiveExitStarted == true then
        local ok, ControllerExitGame = pcall(require, "Script.gamemode.ControllerExitGame")
        if ok and ControllerExitGame and ControllerExitGame.MarkExternalTransactionUnresolved then
            ControllerExitGame.MarkExternalTransactionUnresolved(controller, "OnBuyWheelVoucherAfterArchiveFreeze")
        end
        ugcprint("【PetWheelService+HandleVoucherPurchaseCallback】警告: 退出封口后收到购券回调, ProductID=" .. tostring(productId))
        return true
    end

    local state = Phase2ArchiveHelper.GetControllerState(controller)
    local nowSec = SafeNowSec()
    if spec.isDailyDiscount and state and state.WheelPity then
        local today = PetWheelService.GetLocalDateString(nowSec)
        state.WheelPity.dailyDiscountDate = today
        state.WheelPity.freeDay = today
    end

    local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(controller)
    local status, grantedCount, queuedCount = Phase2ArchiveHelper.GrantItemOrEnqueue(
        playerPawn, controller, spec.itemId, units, "WheelVoucherBuy_" .. tostring(productId)
    )
    SaveArchiveNow(controller, "WheelVoucherPurchased")

    local syncPayload = PetWheelService.BuildClientSyncPayload(controller, nowSec)
    pcall(function()
        UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientSyncPhase2State", syncPayload)
        UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientNotifyWheelVoucherPurchased",
            tonumber(productId), spec.itemId, status, grantedCount, queuedCount)
    end)
    if status == "Queued" or status == "PartialQueued" then
        SendTip(controller, string.format("购买%s成功，因背包已满已暂存待补发列表", spec.name))
    elseif status == "Granted" then
        SendTip(controller, string.format("购买%s×%d成功，已放入背包", spec.name, grantedCount))
    end
    ugcprint(string.format("【PetWheelService+HandleVoucherPurchaseCallback】出口: ProductID=%s, ItemID=%d, Units=%d, Status=%s",
        tostring(productId), spec.itemId, units, tostring(status)))
    return true
end

--- 服务端处理：轮盘抽奖 RPC（1 抽 / 10 抽）
--- @param controller userdata
--- @param drawCount number 1 | 10
function PetWheelService.HandleSpinRequest(controller, drawCount)
    if not controller or not controller:HasAuthority() then
        return
    end
    local count = math.floor(tonumber(drawCount) or 0)
    ugcprint("【PetWheelService+HandleSpinRequest】入口: drawCount=" .. tostring(count))
    if count ~= 1 and count ~= 10 then
        SendTip(controller, "无效的抽奖次数")
        return
    end
    local ready, reason = IsArchiveReadyForMutation(controller)
    if not ready then
        SendTip(controller, "存档仍在加载中，请稍候重试")
        ugcprint("【PetWheelService+HandleSpinRequest】拒绝: " .. tostring(reason))
        return
    end
    if controller._wheelSpinInProgress == true then
        SendTip(controller, "抽奖结算中，请稍候")
        return
    end
    if controller._wheelSpinHalted == true then
        SendTip(controller, "抽奖券状态异常，请稍后重试")
        return
    end

    local state = Phase2ArchiveHelper.GetControllerState(controller)
    local nowSec = SafeNowSec()
    PetWheelService.RefreshWeeklyResetIfNeeded(state, nowSec)

    local okSingle, singleRaw = pcall(function() return UGCBackpackSystemV2.GetItemCountV2(controller, PetWheelService.ITEM_TICKET_SINGLE) end)
    local okTen, tenRaw = pcall(function() return UGCBackpackSystemV2.GetItemCountV2(controller, PetWheelService.ITEM_TICKET_TEN) end)
    local singleCount = okSingle and math.floor(tonumber(singleRaw) or 0) or nil
    local tenCount = okTen and math.floor(tonumber(tenRaw) or 0) or nil
    if singleCount == nil or tenCount == nil then
        SendTip(controller, "背包状态异常，请稍后重试")
        return
    end

    local consumeItemId, consumeQty = nil, 0
    if count == 1 then
        if singleCount >= 1 then
            consumeItemId = PetWheelService.ITEM_TICKET_SINGLE
            consumeQty = 1
        end
    else
        if tenCount >= 1 then
            consumeItemId = PetWheelService.ITEM_TICKET_TEN
            consumeQty = 1
        elseif singleCount >= 10 then
            consumeItemId = PetWheelService.ITEM_TICKET_SINGLE
            consumeQty = 10
        end
    end

    if not consumeItemId then
        local suggestedProductId
        if count == 10 then
            suggestedProductId = PetWheelService.PRODUCT_TEN
        elseif PetWheelService.IsDailyDiscountAvailable(state, nowSec) then
            suggestedProductId = PetWheelService.PRODUCT_DAILY_SINGLE
        else
            suggestedProductId = PetWheelService.PRODUCT_SINGLE
        end
        pcall(function()
            UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientNotifyWheelNeedPurchase", count, suggestedProductId)
        end)
        return
    end

    controller._wheelSpinInProgress = true
    local txOk, txErr = pcall(function()
        local consumedOk, consumeReason = ConsumeBackpackItemExact(controller, consumeItemId, consumeQty, "_wheelSpinHalted")
        if not consumedOk then
            SendTip(controller, consumeReason == "insufficient" and "抽奖券不足" or "抽奖券扣除失败，请稍后重试")
            return
        end

        local ownedSet = PetWheelService.CollectOwnedPetKeys(controller)
        local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(controller)
        local results = {}
        local queuedItemHint = false

        local function GrantPetCb(petKey)
            return GrantNewPetByKeyServer(controller, petKey)
        end
        local function GrantItemCb(itemId, qty, source)
            local st, g, q = Phase2ArchiveHelper.GrantItemOrEnqueue(playerPawn, controller, itemId, qty, source)
            if st == "Queued" or st == "PartialQueued" then
                queuedItemHint = true
            end
            return st, g, q
        end

        for i = 1, count do
            local previousUR=state.WheelPity.ur or 0
            local singleResult = PetWheelService.ExecuteSingleSpin(state, ownedSet, GrantPetCb, GrantItemCb)
            results[#results + 1] = singleResult
            if previousUR<40 and state.WheelPity.ur>=40 then
                require("Script.Common.PetShopRecommendation").Push(controller,{Kind="Wheel",Previous=previousUR,Current=state.WheelPity.ur,Committed=true})
            end
        end

        pcall(function() require("Script.Common.Utils.TaskCenterServer").RecordEvent(controller, "spin", #results) end)
        SaveArchiveNow(controller, "SpinPetWheel_" .. tostring(count))
        local syncPayload = PetWheelService.BuildClientSyncPayload(controller, nowSec)
        pcall(function()
            UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientSyncPhase2State", syncPayload)
            UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientNotifyWheelResult", results, state.WheelPity, state.SoulWallet.LuckyStarSand, queuedItemHint)
        end)
    end)
    controller._wheelSpinInProgress = false
    if not txOk then
        ugcprint("【PetWheelService+HandleSpinRequest】错误: 抽奖事务异常, Err=" .. tostring(txErr))
        SendTip(controller, "抽奖异常，请稍后重试")
    end
end

--- 纯状态机星砂商店兑换（供服务端与离线单测共用）
--- @param state table
--- @param shopItemId string
--- @param buyCount number|nil
--- @param nowSec number|nil
--- @param grantItemFn function|nil
--- @return boolean ok
--- @return string code_or_err
--- @return table|nil detail
function PetWheelService.ExecuteSandShopPurchase(state, shopItemId, buyCount, nowSec, grantItemFn)
    local cfg = PetWheelService.GetSandShopItem(shopItemId)
    if not cfg then
        return false, "invalid_shop_item", nil
    end
    local qty = math.floor(tonumber(buyCount) or 1)
    if qty <= 0 or qty > 99 then
        return false, "invalid_count", nil
    end

    PetWheelService.RefreshWeeklyResetIfNeeded(state, nowSec)

    if cfg.limitType == "weekly" then
        local used = tonumber(state.WheelPity.sandWeeklyCounts[cfg.id]) or 0
        if used + qty > cfg.limitCount then
            return false, "weekly_limit_reached", { used = used, limit = cfg.limitCount }
        end
    elseif cfg.limitType == "period" then
        local used = tonumber(state.WheelPity.sandPeriodCounts[cfg.id]) or 0
        if used + qty > cfg.limitCount then
            return false, "period_limit_reached", { used = used, limit = cfg.limitCount }
        end
    end

    local totalCost = cfg.costSand * qty
    local paidOk, remainOrErr = Phase2ArchiveHelper.ConsumeLuckyStarSand(state, totalCost)
    if not paidOk then
        return false, remainOrErr or "insufficient_sand", nil
    end

    if cfg.limitType == "weekly" then
        state.WheelPity.sandWeeklyCounts[cfg.id] = (tonumber(state.WheelPity.sandWeeklyCounts[cfg.id]) or 0) + qty
    elseif cfg.limitType == "period" then
        state.WheelPity.sandPeriodCounts[cfg.id] = (tonumber(state.WheelPity.sandPeriodCounts[cfg.id]) or 0) + qty
    end

    local delivered = {}
    if cfg.kind == "universal_shard" then
        local shardTotal = (cfg.count or 10) * qty
        Phase2ArchiveHelper.AddUniversalShard(state, shardTotal)
        delivered[#delivered + 1] = { itemId = cfg.itemId, count = shardTotal, name = "万能星魂碎片", inWallet = true }
    else
        local items = (cfg.kind == "phase3_item")
            and PetMasterConfig.ResolveRewardItems(cfg.itemId, (cfg.count or 1) * qty)
            or { { itemId = cfg.itemId, count = (cfg.count or 1) * qty, name = cfg.name } }
        for _, entry in ipairs(items) do
            local st, g, q = "Granted", entry.count, 0
            if type(grantItemFn) == "function" then
                st, g, q = grantItemFn(entry.itemId, entry.count, "SandShop_" .. tostring(cfg.id))
            end
            delivered[#delivered + 1] = {
                itemId = entry.itemId,
                count = entry.count,
                name = entry.name,
                status = st,
                grantedCount = g,
                queuedCount = q,
            }
        end
    end

    return true, "ok", {
        shopItem = cfg,
        buyCount = qty,
        totalCost = totalCost,
        remainSand = remainOrErr,
        delivered = delivered,
    }
end

--- 服务端处理：星砂商店购买 RPC
function PetWheelService.HandleBuySandShopItem(controller, shopItemId, buyCount)
    if not controller or not controller:HasAuthority() then
        return
    end
    local ready, reason = IsArchiveReadyForMutation(controller)
    if not ready then
        SendTip(controller, "存档仍在加载中，请稍候重试")
        ugcprint("【PetWheelService+HandleBuySandShopItem】拒绝: " .. tostring(reason))
        return
    end
    if controller._sandShopBusy == true then
        return
    end
    controller._sandShopBusy = true

    local state = Phase2ArchiveHelper.GetControllerState(controller)
    local nowSec = SafeNowSec()
    local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(controller)
    local ok, errCode, detail = PetWheelService.ExecuteSandShopPurchase(state, shopItemId, buyCount, nowSec, function(itemId, count, source)
        return Phase2ArchiveHelper.GrantItemOrEnqueue(playerPawn, controller, itemId, count, source)
    end)

    controller._sandShopBusy = false
    if not ok then
        local msgMap = {
            invalid_shop_item = "兑换商品不存在",
            invalid_count = "兑换数量无效",
            weekly_limit_reached = "本周限购次数已达上限",
            period_limit_reached = "本期兑换限购次数已达上限",
            insufficient_sand = "幸运星砂不足",
        }
        SendTip(controller, msgMap[errCode] or "兑换失败")
        return
    end

    SaveArchiveNow(controller, "BuySandShop_" .. tostring(shopItemId))
    local syncPayload = PetWheelService.BuildClientSyncPayload(controller, nowSec)
    local hasQueued = false
    for _, d in ipairs(detail.delivered) do
        if d.status == "Queued" or d.status == "PartialQueued" then
            hasQueued = true
            break
        end
    end
    pcall(function()
        UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientSyncPhase2State", syncPayload)
    end)
    if hasQueued then
        SendTip(controller, string.format("兑换【%s】成功，背包已满部分已加入待补发队列", detail.shopItem.name))
    else
        SendTip(controller, string.format("兑换成功：%s ×%d", detail.shopItem.name, detail.buyCount))
    end
end

--- 服务端处理：打开 SSR/UR 自选箱（8320031 / 8320032）确认兑换
--- @param controller userdata
--- @param boxItemId number 8320031 | 8320032
--- @param targetPetKey string
function PetWheelService.HandleOpenPetSelectBox(controller, boxItemId, targetPetKey)
    if not controller or not controller:HasAuthority() then
        return
    end
    local ready, reason = IsArchiveReadyForMutation(controller)
    if not ready then
        SendTip(controller, "存档仍在加载中，请稍候重试")
        ugcprint("【PetWheelService+HandleOpenPetSelectBox】拒绝: " .. tostring(reason))
        return
    end
    local boxId = math.floor(tonumber(boxItemId) or 0)
    local petKey = tostring(targetPetKey or "")
    local pool = nil
    local expectedRarity = nil
    if boxId == PetWheelService.ITEM_BOX_SSR then
        pool = PetWheelService.POOL_SSR_S1
        expectedRarity = "SSR"
    elseif boxId == PetWheelService.ITEM_BOX_UR then
        pool = PetWheelService.POOL_UR_S1
        expectedRarity = "UR"
    else
        SendTip(controller, "无效的自选箱类型")
        return
    end

    local inPool = false
    for _, k in ipairs(pool) do
        if k == petKey then
            inPool = true
            break
        end
    end
    if not inPool then
        SendTip(controller, "所选宠物不在该自选箱可选范围内")
        return
    end
    if controller._selectBoxHalted == true then
        SendTip(controller, "背包状态异常，已暂停开启自选箱")
        return
    end
    if controller._selectBoxBusy == true then
        SendTip(controller, "开启处理中，请稍候")
        return
    end

    controller._selectBoxBusy = true
    local txOk, txErr = pcall(function()
        local consumedOk, consumeReason = ConsumeBackpackItemExact(controller, boxId, 1, "_selectBoxHalted")
        if not consumedOk then
            SendTip(controller, consumeReason == "insufficient" and "背包中没有该自选箱" or "自选箱扣除失败，请稍后重试")
            return
        end

        local state = Phase2ArchiveHelper.GetControllerState(controller)
        local ownedSet = PetWheelService.CollectOwnedPetKeys(controller)
        local cfg = PetMasterConfig.GetByPetKey(petKey)
        local petName = cfg and cfg.DisplayName or petKey
        local _, effectiveModelName = PetMasterConfig.GetEffectivePetPath(petKey)
        local msg = ""
        local hatchModelName = nil

        if ownedSet[petKey] then
            local shardCount = (expectedRarity == "UR") and PetWheelService.DUPLICATE_UR_SHARD or PetWheelService.DUPLICATE_SSR_SHARD
            Phase2ArchiveHelper.AddExclusiveShard(state, petKey, shardCount)
            PetWheelService.RecordDexUnlock(state, petKey, 0, 0)
            msg = string.format("已拥有【%s】，自动转化为专属星魂碎片×%d", petName, shardCount)
        else
            local granted = GrantNewPetByKeyServer(controller, petKey)
            if granted then
                PetWheelService.RecordDexUnlock(state, petKey, 0, 0)
                msg = string.format("恭喜获得新宠物【%s】！", petName)
                hatchModelName = effectiveModelName or (cfg and cfg.ModelName) or ""
            else
                local shardCount = (expectedRarity == "UR") and PetWheelService.DUPLICATE_UR_SHARD or PetWheelService.DUPLICATE_SSR_SHARD
                Phase2ArchiveHelper.AddExclusiveShard(state, petKey, shardCount)
                msg = string.format("宠物发放异常，已等值转化为专属星魂碎片×%d", shardCount)
            end
        end

        SaveArchiveNow(controller, "OpenPetSelectBox_" .. tostring(boxId))
        local syncPayload = PetWheelService.BuildClientSyncPayload(controller)
        pcall(function()
            UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientSyncPhase2State", syncPayload)
            UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientNotifySelectBoxResult", true, msg, boxId, petKey)
            if hatchModelName and hatchModelName ~= "" then
                UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientOpenChongWuChouQu", hatchModelName, petName, false)
            end
        end)
        SendTip(controller, msg)
    end)
    controller._selectBoxBusy = false
    if not txOk then
        ugcprint("【PetWheelService+HandleOpenPetSelectBox】错误: 开箱事务异常, Err=" .. tostring(txErr))
        SendTip(controller, "开启自选箱异常，请稍后重试")
    end
end

PetWheelService.GrantShopPet=GrantNewPetByKeyServer
return PetWheelService
