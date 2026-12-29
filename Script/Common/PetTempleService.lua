--- 神宠圣殿（26 个逐阶永久限购直购商品 + 幂等升阶 + 退出封口核对账本 + 6 大特权运行时管理）
local PetTempleService = {}

local PetProgressionCalc = require("Script.Common.Utils.PetProgressionCalc")
local Phase2ArchiveHelper = require("Script.Common.Utils.Phase2ArchiveHelper")
local WorkRewardConfig = require("Script.Common.Utils.WorkRewardConfig")
local TimeUtils = require("Script.Common.Utils.TimeUtils")

-- 统一收口网页版 Gemini 生成的神宠圣殿与星魂突破专属 UI 贴图（零商店旧图残留）
PetTempleService.UI_TEXTURES = {
    TempleBg = "/pet_paradise/Asset/UI/Temple/Textures/T_Temple_Bg.T_Temple_Bg",
    CardBg = "/pet_paradise/Asset/UI/Temple/Textures/T_Temple_CardBg.T_Temple_CardBg",
    SummaryBoard = "/pet_paradise/Asset/UI/Temple/Textures/T_Temple_SummaryBoard.T_Temple_SummaryBoard",
    HeaderCoinBg = "/pet_paradise/Asset/UI/Temple/Textures/T_Temple_HeaderCoinBg.T_Temple_HeaderCoinBg",
    BtnGold = "/pet_paradise/Asset/UI/Temple/Textures/T_Temple_BtnGold.T_Temple_BtnGold",
    BtnSecondary = "/pet_paradise/Asset/UI/Temple/Textures/T_Temple_BtnSecondary.T_Temple_BtnSecondary",
    BtnPanel = "/pet_paradise/Asset/UI/Temple/Textures/T_Temple_BtnSecondary.T_Temple_BtnSecondary",
    StarUpPanelBg = "/pet_paradise/Asset/UI/Temple/Textures/T_StarUp_PanelBg.T_StarUp_PanelBg",
    EntryIcon = "/pet_paradise/Asset/UI/Temple/Textures/T_Temple_EntryIcon.T_Temple_EntryIcon",
    RedDot = "/pet_paradise/TuPian/RenWu/RenWu_RedDot.RenWu_RedDot",
    CloseBtn = "/pet_paradise/Asset/UI/Temple/Textures/T_Temple_CloseBtn.T_Temple_CloseBtn",
    UniversalShard = "/pet_paradise/Asset/UI/Temple/Textures/T_Temple_UniversalShard.T_Temple_UniversalShard",
    MaxBadge = "/pet_paradise/Asset/UI/Temple/Textures/T_Temple_MaxBadge.T_Temple_MaxBadge",
    TempleIcons = {
        [1] = "/pet_paradise/Asset/UI/Temple/Textures/T_Temple_Icon_1.T_Temple_Icon_1",
        [2] = "/pet_paradise/Asset/UI/Temple/Textures/T_Temple_Icon_2.T_Temple_Icon_2",
        [3] = "/pet_paradise/Asset/UI/Temple/Textures/T_Temple_Icon_3.T_Temple_Icon_3",
        [4] = "/pet_paradise/Asset/UI/Temple/Textures/T_Temple_Icon_4.T_Temple_Icon_4",
        [5] = "/pet_paradise/Asset/UI/Temple/Textures/T_Temple_Icon_5.T_Temple_Icon_5",
        [6] = "/pet_paradise/Asset/UI/Temple/Textures/T_Temple_Icon_6.T_Temple_Icon_6",
    },
}

PetTempleService.AUTO_CARE_PATROL_INTERVAL = 5.0
PetTempleService.TEMPLE_COUNT = 6

-- 6 座神宠圣殿 & 26 个永久限购档位定义（ProductId 9000201~9000226 / 虚拟 ItemID 1201~1226）
PetTempleService.TEMPLE_DEFINITIONS = {
    {
        id = 1,
        key = "TreasureIdol",
        name = "聚宝圣像",
        maxTier = 5,
        icon = PetTempleService.UI_TEXTURES.TempleIcons[1],
        summaryTitle = "打工金币账号池",
        shortDesc = "全仓库宠物打工金币额外加算进账号池",
        tiers = {
            { tier = 1, productId = 9000201, itemId = 1201, price = 30,  label = "+20% 打工金币",  desc = "永久激活聚宝圣像1阶：全宠打工金币加成提升至+20%" },
            { tier = 2, productId = 9000202, itemId = 1202, price = 90,  label = "+50% 打工金币",  desc = "永久激活聚宝圣像2阶：全宠打工金币加成提升至+50%" },
            { tier = 3, productId = 9000203, itemId = 1203, price = 200, label = "+90% 打工金币",  desc = "永久激活聚宝圣像3阶：全宠打工金币加成提升至+90%" },
            { tier = 4, productId = 9000204, itemId = 1204, price = 450, label = "+140% 打工金币", desc = "永久激活聚宝圣像4阶：全宠打工金币加成提升至+140%" },
            { tier = 5, productId = 9000205, itemId = 1205, price = 900, label = "+200% 打工金币", desc = "永久激活聚宝圣像5阶：全宠打工金币加成提升至+200%" },
        },
    },
    {
        id = 2,
        key = "WisdomIdol",
        name = "启智圣像",
        maxTier = 5,
        icon = PetTempleService.UI_TEXTURES.TempleIcons[2],
        summaryTitle = "打工经验账号池",
        shortDesc = "全仓库宠物打工经验额外加算进账号池",
        tiers = {
            { tier = 1, productId = 9000206, itemId = 1206, price = 30,  label = "+20% 打工经验",  desc = "永久激活启智圣像1阶：全宠打工经验加成提升至+20%" },
            { tier = 2, productId = 9000207, itemId = 1207, price = 90,  label = "+50% 打工经验",  desc = "永久激活启智圣像2阶：全宠打工经验加成提升至+50%" },
            { tier = 3, productId = 9000208, itemId = 1208, price = 200, label = "+90% 打工经验",  desc = "永久激活启智圣像3阶：全宠打工经验加成提升至+90%" },
            { tier = 4, productId = 9000209, itemId = 1209, price = 450, label = "+140% 打工经验", desc = "永久激活启智圣像4阶：全宠打工经验加成提升至+140%" },
            { tier = 5, productId = 9000210, itemId = 1210, price = 900, label = "+200% 打工经验", desc = "永久激活启智圣像5阶：全宠打工经验加成提升至+200%" },
        },
    },
    {
        id = 3,
        key = "TimeHourglass",
        name = "时空沙漏",
        maxTier = 5,
        icon = PetTempleService.UI_TEXTURES.TempleIcons[3],
        summaryTitle = "打工减时与下限",
        shortDesc = "直接缩短全宠打工耗时并突破5秒下限，5阶解锁10%双倍暴击",
        tiers = {
            { tier = 1, productId = 9000211, itemId = 1211, price = 60,   label = "耗时-0.5s / 下限4.5s",       desc = "永久激活时空沙漏1阶：全宠打工耗时-0.5秒，耗时下限降至4.5秒" },
            { tier = 2, productId = 9000212, itemId = 1212, price = 150,  label = "耗时-1.0s / 下限4.0s",       desc = "永久激活时空沙漏2阶：全宠打工耗时-1.0秒，耗时下限降至4.0秒" },
            { tier = 3, productId = 9000213, itemId = 1213, price = 300,  label = "耗时-1.5s / 下限3.5s",       desc = "永久激活时空沙漏3阶：全宠打工耗时-1.5秒，耗时下限降至3.5秒" },
            { tier = 4, productId = 9000214, itemId = 1214, price = 600,  label = "耗时-2.0s / 下限3.0s",       desc = "永久激活时空沙漏4阶：全宠打工耗时-2.0秒，耗时下限降至3.0秒" },
            { tier = 5, productId = 9000215, itemId = 1215, price = 1200, label = "-3.0s/下限2.0s+10%暴击",    desc = "永久激活时空沙漏5阶：全宠打工耗时-3.0秒，下限2.0秒并附10%双倍暴击" },
        },
    },
    {
        id = 4,
        key = "WarTotem",
        name = "战神图腾",
        maxTier = 5,
        icon = PetTempleService.UI_TEXTURES.TempleIcons[4],
        summaryTitle = "魅力与礼盒战力",
        shortDesc = "同步提升全宠有效魅力（战力CP）与礼盒攻击伤害",
        tiers = {
            { tier = 1, productId = 9000216, itemId = 1216, price = 30,  label = "+15% 魅力&礼盒伤",  desc = "永久激活战神图腾1阶：全宠魅力与礼盒伤害提升+15%" },
            { tier = 2, productId = 9000217, itemId = 1217, price = 90,  label = "+35% 魅力&礼盒伤",  desc = "永久激活战神图腾2阶：全宠魅力与礼盒伤害提升+35%" },
            { tier = 3, productId = 9000218, itemId = 1218, price = 200, label = "+65% 魅力&礼盒伤",  desc = "永久激活战神图腾3阶：全宠魅力与礼盒伤害提升+65%" },
            { tier = 4, productId = 9000219, itemId = 1219, price = 450, label = "+100% 魅力&礼盒伤", desc = "永久激活战神图腾4阶：全宠魅力与礼盒伤害提升+100%" },
            { tier = 5, productId = 9000220, itemId = 1220, price = 900, label = "+150% 魅力&礼盒伤", desc = "永久激活战神图腾5阶：全宠魅力与礼盒伤害提升+150%" },
        },
    },
    {
        id = 5,
        key = "OfflineMultiplier",
        name = "离线倍增仪",
        maxTier = 5,
        icon = PetTempleService.UI_TEXTURES.TempleIcons[5],
        summaryTitle = "离线结算倍率",
        shortDesc = "放大离线挂机金币与经验收益，5阶解锁离线掉落材料",
        tiers = {
            { tier = 1, productId = 9000221, itemId = 1221, price = 50,  label = "离线 115%",              desc = "永久激活离线倍增仪1阶：离线挂机收益倍率提升至115%" },
            { tier = 2, productId = 9000222, itemId = 1222, price = 120, label = "离线 135%",              desc = "永久激活离线倍增仪2阶：离线挂机收益倍率提升至135%" },
            { tier = 3, productId = 9000223, itemId = 1223, price = 260, label = "离线 160%",              desc = "永久激活离线倍增仪3阶：离线挂机收益倍率提升至160%" },
            { tier = 4, productId = 9000224, itemId = 1224, price = 500, label = "离线 190%",              desc = "永久激活离线倍增仪4阶：离线挂机收益倍率提升至190%" },
            { tier = 5, productId = 9000225, itemId = 1225, price = 980, label = "离线 220% + 掉材料",   desc = "永久激活离线倍增仪5阶：离线倍率220%且解锁离线掉材料" },
        },
    },
    {
        id = 6,
        key = "EternalNanny",
        name = "永恒保姆契约",
        maxTier = 1,
        icon = PetTempleService.UI_TEXTURES.TempleIcons[6],
        summaryTitle = "在线全自动托管",
        shortDesc = "在线全宠锁满四维+必完美打工+自动续派（与永久托管独立共存）",
        tiers = {
            { tier = 1, productId = 9000226, itemId = 1226, price = 300, label = "永久自动看护与续派", desc = "永久买断永恒保姆契约：在线全宠锁满四维+完美打工+自动续派" },
        },
    },
}

PetTempleService.TEMPLE_BY_ID = {}
PetTempleService.PRODUCT_MAP = {}
PetTempleService.COMMODITY_MAP = {}

for _, def in ipairs(PetTempleService.TEMPLE_DEFINITIONS) do
    PetTempleService.TEMPLE_BY_ID[def.id] = def
    for _, t in ipairs(def.tiers) do
        local spec = {
            templeId = def.id,
            templeKey = def.key,
            templeName = def.name,
            maxTier = def.maxTier,
            tier = t.tier,
            productId = t.productId,
            itemId = t.itemId,
            price = t.price,
            label = t.label,
            name = string.format("%s %d阶", def.name, t.tier),
            desc = t.desc,
            icon = def.icon,
        }
        if def.maxTier == 1 then
            spec.name = def.name
        end
        PetTempleService.PRODUCT_MAP[t.productId] = spec
        PetTempleService.COMMODITY_MAP[t.itemId] = spec
    end
end

local function SafeNowSec()
    if TimeUtils and TimeUtils.GetCurrentTimeSec then
        local ok, sec = pcall(TimeUtils.GetCurrentTimeSec)
        if ok and type(sec) == "number" and sec > 0 then
            return math.floor(sec)
        end
    end
    return math.floor(os.time())
end

local function SendTip(controller, msg)
    if not controller or not UnrealNetwork or not UnrealNetwork.CallUnrealRPC then
        return
    end
    pcall(function()
        UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientShowTiShi", tostring(msg or ""))
    end)
end

local function SyncPhase2ToClient(controller)
    if not controller or not UnrealNetwork or not UnrealNetwork.CallUnrealRPC then
        return
    end
    local okSvc, PetWheelService = pcall(require, "Script.Common.PetWheelService")
    if okSvc and PetWheelService and PetWheelService.BuildClientSyncPayload then
        local payload = PetWheelService.BuildClientSyncPayload(controller)
        pcall(function()
            UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientSyncPhase2State", payload)
        end)
    end
end

local function IsArchiveReadyAndUnblocked(controller)
    if not controller then
        return false, "controller_nil"
    end
    if controller._ArchiveExitStarted == true then
        return false, "exit_started"
    end
    if controller._PlayerArchiveLoaded ~= true then
        return false, "archive_not_loaded"
    end
    local okExit, ControllerExitGame = pcall(require, "Script.gamemode.ControllerExitGame")
    if okExit and ControllerExitGame and ControllerExitGame.IsPlayerBusinessBlocked then
        local blocked, reason = ControllerExitGame.IsPlayerBusinessBlocked(controller)
        if blocked then
            return false, tostring(reason or "business_blocked")
        end
    end
    return true, "ok"
end

--- 根据 ProductId 或 CommodityId（ItemID）查询圣殿直购配置
function PetTempleService.GetProductSpec(productId, commodityId)
    local pid = tonumber(productId) or 0
    if pid > 0 and PetTempleService.PRODUCT_MAP[pid] then
        return PetTempleService.PRODUCT_MAP[pid]
    end
    local cid = tonumber(commodityId) or 0
    if cid > 0 and PetTempleService.COMMODITY_MAP[cid] then
        return PetTempleService.COMMODITY_MAP[cid]
    end
    return nil
end

--- 读取规范化的圣殿 1~6 阶数表
function PetTempleService.GetTempleLevels(controllerOrState)
    local out = { 0, 0, 0, 0, 0, 0 }
    local state = nil
    if type(controllerOrState) == "table" and controllerOrState.TempleLevels then
        state = controllerOrState
    elseif controllerOrState ~= nil then
        local ok, st = pcall(function() return controllerOrState._Phase2State end)
        if ok and type(st) == "table" then
            state = st
        end
    end
    local levels = state and state.TempleLevels or nil
    if type(levels) == "table" then
        for i = 1, 6 do
            local maxLv = (i == 6) and 1 or 5
            local lv = math.max(0, math.floor(tonumber(levels[i] or levels[tostring(i)]) or 0))
            out[i] = math.min(lv, maxLv)
        end
    end
    return out
end

--- 构建账号圣殿汇总数据（供 UI 左侧展示与红点判断）
function PetTempleService.BuildTempleSummary(controllerOrState)
    local levels = PetTempleService.GetTempleLevels(controllerOrState)
    local t1, t2, t3, t4, t5, t6 = levels[1], levels[2], levels[3], levels[4], levels[5], levels[6]
    local goldPct = t1 > 0 and math.floor((PetProgressionCalc.TEMPLE_CONFIG[1][t1] or 0) * 100 + 0.5) or 0
    local expPct = t2 > 0 and math.floor((PetProgressionCalc.TEMPLE_CONFIG[2][t2] or 0) * 100 + 0.5) or 0
    local minDur = t3 > 0 and (PetProgressionCalc.TEMPLE_CONFIG[3][t3] or 5.0) or 5.0
    local workTimeReduce = (t3 > 0 and PetProgressionCalc.TEMPLE_WORK_TIME_REDUCE) and (PetProgressionCalc.TEMPLE_WORK_TIME_REDUCE[t3] or 0) or 0
    local critPct = (t3 >= 5) and 10 or 0
    local combatPct = t4 > 0 and math.floor((PetProgressionCalc.TEMPLE_CONFIG[4][t4] or 0) * 100 + 0.5) or 0
    local offlinePct = t5 > 0 and math.floor((PetProgressionCalc.TEMPLE_CONFIG[5][t5] or 1.0) * 100 + 0.5) or 100
    local offlineDropUnlocked = (t5 >= 5)
    local autoCarePermanent = (t6 >= 1)

    return {
        levels = levels,
        goldBonusPct = goldPct,
        expBonusPct = expPct,
        workMinLimit = minDur,
        workTimeReduce = workTimeReduce,
        critChancePct = critPct,
        combatBonusPct = combatPct,
        offlineMulPct = offlinePct,
        offlineDropUnlocked = offlineDropUnlocked,
        autoCarePermanent = autoCarePermanent,
    }
end

--- 校验目标圣殿阶数是否允许购买（强制逐阶解锁，严禁跳买）
function PetTempleService.ValidateNextTierPurchase(controller, templeId, targetTier, skipArchiveReadyCheck)
    local tid = math.floor(tonumber(templeId) or 0)
    local tier = math.floor(tonumber(targetTier) or 0)
    local def = PetTempleService.TEMPLE_BY_ID[tid]
    if not def then
        return false, "无效的圣殿编号"
    end
    if not skipArchiveReadyCheck then
        local ready, reason = IsArchiveReadyAndUnblocked(controller)
        if not ready then
            return false, "存档未就绪或已退出封口(" .. tostring(reason) .. ")"
        end
    end
    local levels = PetTempleService.GetTempleLevels(controller)
    local curLv = levels[tid] or 0
    if curLv >= def.maxTier then
        return false, string.format("【%s】已达最高阶(%d阶)", def.name, def.maxTier)
    end
    local expectedNext = curLv + 1
    if tier ~= expectedNext then
        return false, string.format("【%s】必须逐阶解锁，当前仅可购买第 %d 阶", def.name, expectedNext)
    end
    local tierCfg = def.tiers[tier]
    if not tierCfg then
        return false, "目标阶数配置不存在"
    end
    return true, PetTempleService.PRODUCT_MAP[tierCfg.productId]
end

--- 服务端处理客户端购买预检请求：防止绕过 UI 跳阶调用直购
function PetTempleService.HandleRequestBuyCheck(controller, templeId, targetTier)
    if not controller or not controller:HasAuthority() then
        return false
    end
    local ok, specOrErr = PetTempleService.ValidateNextTierPurchase(controller, templeId, targetTier, false)
    if not ok then
        SendTip(controller, specOrErr)
        SyncPhase2ToClient(controller)
        return false
    end
    local spec = specOrErr
    pcall(function()
        UnrealNetwork.CallUnrealRPC(
            controller,
            controller,
            "FWDRPC_Call",
            "ClientConfirmTemplePurchase",
            spec.productId,
            spec.icon,
            spec.desc,
            spec.templeId,
            spec.tier
        )
    end)
    return true
end

--- 圣殿升阶或登录核对后即时刷新全宠状态、四维上限、打工倍率、魅力与战力 CP
function PetTempleService.RefreshAfterTempleChange(controller, changedTempleId, newTier)
    if not controller then
        return
    end
    local okStruct, structList = pcall(function() return controller.PetDataStrct end)
    if okStruct and structList then
        local count = 0
        pcall(function() count = #structList end)
        for i = 1, count do
            local item = structList[i]
            local pet = item and item.PetActor or nil
            if pet then
                pcall(function()
                    if PetProgressionCalc.SyncPetStatusMaxAttributes then
                        PetProgressionCalc.SyncPetStatusMaxAttributes(controller, pet)
                    end
                    if pet.CalculateWorkRates then
                        pet:CalculateWorkRates()
                    end
                end)
            end
        end
    end

    pcall(function()
        local UGCEventSystem = require("Script.Common.Utils.UGCEventSystem")
        UGCEventSystem:SendEvent("RecalculateWorkRates")
    end)

    pcall(function()
        if controller.RefreshTotalCharmValue then
            controller:RefreshTotalCharmValue()
        end
    end)

    local levels = PetTempleService.GetTempleLevels(controller)
    if (levels[6] or 0) >= 1 then
        PetTempleService.StartAutoCarePatrol(controller)
        PetTempleService.RunAutoCarePatrolTick(controller)
    end
end

--- 写盘封装：原子落盘当前 Phase2State，失败时通知外部未决交易保护防掉单
local function PersistTempleState(controller, reason, onFailedMarkKey)
    local okExit, ControllerExitGame = pcall(require, "Script.gamemode.ControllerExitGame")
    if not okExit or not ControllerExitGame or not ControllerExitGame.UpdatePlayerArchive then
        return false, "ControllerExitGame_unavailable"
    end
    local state = Phase2ArchiveHelper.GetControllerState(controller)
    local saved, saveMsg = ControllerExitGame.UpdatePlayerArchive(controller, reason, function(latestData)
        Phase2ArchiveHelper.MergeIntoArchive(latestData, controller)
        return true
    end, true)
    if not saved then
        ugcprint("【PetTempleService+PersistTempleState】错误: 圣殿写盘失败, Reason=" .. tostring(reason) .. ", Err=" .. tostring(saveMsg))
        if onFailedMarkKey and ControllerExitGame.MarkExternalTransactionUnresolved then
            ControllerExitGame.MarkExternalTransactionUnresolved(controller, tostring(onFailedMarkKey))
        end
    end
    if saved then
        pcall(function() require("Script.Common.Utils.TitleSystem").CheckAchievements(controller,"temple") end)
    end
    return saved, saveMsg
end

--- 处理 UGCShop 圣殿 26 档直购回调（ProductId 9000201~9000226 / ItemID 1201~1226）
--- @return boolean handled 是否属于圣殿商品（false 交给其他商品处理链）
function PetTempleService.HandleTemplePurchaseCallback(controller, productId, commodityId, count, uid)
    local spec = PetTempleService.GetProductSpec(productId, commodityId)
    if not spec then
        return false
    end
    if not controller or not controller:HasAuthority() then
        return true
    end

    local state = Phase2ArchiveHelper.GetControllerState(controller)
    state.TempleLevels = type(state.TempleLevels) == "table" and state.TempleLevels or { 0, 0, 0, 0, 0, 0 }
    state.TempleOrderLedger = type(state.TempleOrderLedger) == "table" and state.TempleOrderLedger or {}
    local ledgerKey = tostring(spec.productId)
    local nowSec = SafeNowSec()
    local curLv = math.max(0, math.floor(tonumber(state.TempleLevels[spec.templeId]) or 0))

    -- 1. 退出封口后到账：记录挂起账本 + 标记外部未决交易防掉单
    if controller._ArchiveExitStarted == true then
        state.TempleOrderLedger[ledgerKey] = {
            productId = spec.productId,
            commodityId = spec.itemId,
            templeId = spec.templeId,
            targetTier = spec.tier,
            status = "pending_exit_freeze",
            receivedAt = nowSec,
            uid = tostring(uid or ""),
        }
        local okExit, ControllerExitGame = pcall(require, "Script.gamemode.ControllerExitGame")
        if okExit and ControllerExitGame and ControllerExitGame.MarkExternalTransactionUnresolved then
            ControllerExitGame.MarkExternalTransactionUnresolved(controller, "OnBuyTempleAfterArchiveFreeze:" .. ledgerKey)
        end
        ugcprint("【PetTempleService+HandleTemplePurchaseCallback】警告: 退出封口后收到圣殿直购回调，已登记账本待核对, ProductID=" .. ledgerKey)
        return true
    end

    -- 2. 幂等校验：已升到该阶或更高，不倒退、不重复发放
    if curLv >= spec.tier then
        if type(state.TempleOrderLedger[ledgerKey]) ~= "table" then
            state.TempleOrderLedger[ledgerKey] = {
                productId = spec.productId,
                commodityId = spec.itemId,
                templeId = spec.templeId,
                targetTier = spec.tier,
                status = "applied_idempotent",
                appliedAt = nowSec,
                uid = tostring(uid or ""),
            }
        end
        SyncPhase2ToClient(controller)
        ugcprint("【PetTempleService+HandleTemplePurchaseCallback】分支: 幂等回调已忽略重复升阶, ProductID=" .. ledgerKey .. ", CurLv=" .. tostring(curLv))
        return true
    end

    -- 3. 逐阶校验防跳阶：异常跳过必须拦截且记入账本 + 标记未决防吞单
    if spec.tier > curLv + 1 then
        state.TempleOrderLedger[ledgerKey] = {
            productId = spec.productId,
            commodityId = spec.itemId,
            templeId = spec.templeId,
            targetTier = spec.tier,
            status = "out_of_order_blocked",
            currentLevelAtReceipt = curLv,
            receivedAt = nowSec,
            uid = tostring(uid or ""),
        }
        local okExit, ControllerExitGame = pcall(require, "Script.gamemode.ControllerExitGame")
        if okExit and ControllerExitGame and ControllerExitGame.MarkExternalTransactionUnresolved then
            ControllerExitGame.MarkExternalTransactionUnresolved(controller, "TempleOutOfOrderPurchase:" .. ledgerKey)
        end
        SendTip(controller, string.format("【%s】检测到越阶订单(%d→%d)，已登记核对账本保护", spec.templeName, curLv, spec.tier))
        SyncPhase2ToClient(controller)
        ugcprint("【PetTempleService+HandleTemplePurchaseCallback】错误: 拒绝越阶升阶并记入核对账本, ProductID=" .. ledgerKey .. ", CurLv=" .. tostring(curLv) .. ", TargetTier=" .. tostring(spec.tier))
        return true
    end

    -- 4. 正常逐阶激活（spec.tier == curLv + 1）
    state.TempleLevels[spec.templeId] = spec.tier
    state.TempleOrderLedger[ledgerKey] = {
        productId = spec.productId,
        commodityId = spec.itemId,
        templeId = spec.templeId,
        targetTier = spec.tier,
        status = "applied",
        appliedAt = nowSec,
        uid = tostring(uid or ""),
    }

    local saved = PersistTempleState(controller, "TempleUpgrade_" .. ledgerKey, "TempleUpgradeSaveFailed:" .. ledgerKey)
    if not saved then
        state.TempleOrderLedger[ledgerKey].status = "applied_write_pending"
    end

    PetTempleService.RefreshAfterTempleChange(controller, spec.templeId, spec.tier)
    SyncPhase2ToClient(controller)

    pcall(function()
        UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientNotifyTempleUpgraded", spec.templeId, spec.tier, spec.name)
    end)
    SendTip(controller, string.format("恭喜解锁【%s】：%s", spec.name, spec.label))
    ugcprint("【PetTempleService+HandleTemplePurchaseCallback】出口: 升阶成功, ProductID=" .. ledgerKey .. ", Temple=" .. tostring(spec.templeId) .. ", NewTier=" .. tostring(spec.tier) .. ", Saved=" .. tostring(saved))
    return true
end

--- 读档成功后对账：补发退出封口/落盘失败挂起的合法逐阶圣殿订单
function PetTempleService.ReconcilePendingTempleLedger(controller)
    if not controller or not controller:HasAuthority() then
        return 0
    end
    local state = Phase2ArchiveHelper.GetControllerState(controller)
    if type(state.TempleOrderLedger) ~= "table" then
        return 0
    end
    local pending = {}
    for ledgerKey, entry in pairs(state.TempleOrderLedger) do
        if type(entry) == "table" and (entry.status == "pending_exit_freeze" or entry.status == "applied_write_pending") then
            pending[#pending + 1] = { key = ledgerKey, entry = entry }
        end
    end
    if #pending == 0 then
        return 0
    end
    table.sort(pending, function(a, b)
        local ta = tonumber(a.entry.templeId) or 0
        local tb = tonumber(b.entry.templeId) or 0
        if ta ~= tb then
            return ta < tb
        end
        return (tonumber(a.entry.targetTier) or 0) < (tonumber(b.entry.targetTier) or 0)
    end)

    local reconciledCount = 0
    local nowSec = SafeNowSec()
    for _, item in ipairs(pending) do
        local entry = item.entry
        local tid = math.floor(tonumber(entry.templeId) or 0)
        local targetTier = math.floor(tonumber(entry.targetTier) or 0)
        local def = PetTempleService.TEMPLE_BY_ID[tid]
        local curLv = math.max(0, math.floor(tonumber(state.TempleLevels[tid]) or 0))
        if def and targetTier <= def.maxTier then
            if curLv >= targetTier then
                entry.status = "applied_reconciled"
                entry.reconciledAt = nowSec
                reconciledCount = reconciledCount + 1
            elseif targetTier == curLv + 1 then
                state.TempleLevels[tid] = targetTier
                entry.status = "applied_reconciled"
                entry.reconciledAt = nowSec
                reconciledCount = reconciledCount + 1
            end
        end
    end

    if reconciledCount > 0 then
        PersistTempleState(controller, "ReconcilePendingTempleLedger", "ReconcileTempleLedgerSaveFailed")
        PetTempleService.RefreshAfterTempleChange(controller, 0, 0)
        SyncPhase2ToClient(controller)
        SendTip(controller, string.format("已为您自动核对并补发 %d 项神宠圣殿权限", reconciledCount))
    end
    return reconciledCount
end

--- 圣殿 5（5 阶）离线掉落材料计算纯函数（老区沿用原配置，新区按实际区号）
--- @param workLevel number 打工区编号（1~20）
--- @param settledCount number 本次离线结算打工次数
--- @param dropRateAdd number|nil 图鉴羁绊额外掉率加成（如山海奇缘 +0.15）
--- @param rngFn function|nil 测试注入随机数函数 `rngFn()` 返回 [0, 1)
--- @return table dropsList `{ { itemId, count, name }, ... }`
function PetTempleService.RollOfflineDrops(workLevel, settledCount, dropRateAdd, rngFn)
    local count = math.max(0, math.floor(tonumber(settledCount) or 0))
    if count <= 0 then
        return {}
    end
    local lv = math.max(1, math.floor(tonumber(workLevel) or 1))
    local cfgList = WorkRewardConfig[math.min(10, lv)]
    local area = lv > 10 and require("Script.Common.Utils.WorkAreaConfig").Get(lv)
    if area then
        cfgList = {}
        for _, drop in ipairs(area.Drops) do
            cfgList[#cfgList + 1] = {drop.ItemID, drop.Count, drop.Count, drop.ChancePercent}
        end
    end
    if type(cfgList) ~= "table" or #cfgList == 0 then
        return {}
    end
    local rand = type(rngFn) == "function" and rngFn or math.random
    local rateMul = 1.0 + math.max(0, tonumber(dropRateAdd) or 0)
    local countsByItem = {}

    local directRolls = math.min(count, 1000)
    local bulkCount = math.max(0, count - directRolls)

    for _, row in ipairs(cfgList) do
        local itemId = tonumber(row[1]) or 0
        local minQty = math.max(1, math.floor(tonumber(row[2]) or 1))
        local maxQty = math.max(minQty, math.floor(tonumber(row[3]) or minQty))
        local baseProbPct = math.max(0, tonumber(row[4]) or 0)
        local effProb = math.min(1.0, (baseProbPct / 100.0) * rateMul)
        if itemId > 0 and effProb > 0 then
            local totalGot = 0
            for _ = 1, directRolls do
                if rand() < effProb then
                    local qty = minQty
                    if maxQty > minQty then
                        qty = minQty + math.floor(rand() * (maxQty - minQty + 1))
                        if qty > maxQty then qty = maxQty end
                    end
                    totalGot = totalGot + qty
                end
            end
            if bulkCount > 0 then
                local avgQty = (minQty + maxQty) * 0.5
                totalGot = totalGot + math.floor(bulkCount * effProb * avgQty + 0.5)
            end
            if totalGot > 0 then
                countsByItem[itemId] = (countsByItem[itemId] or 0) + totalGot
            end
        end
    end

    local out = {}
    for itemId, qty in pairs(countsByItem) do
        out[#out + 1] = {
            itemId = itemId,
            count = qty,
            name = (area and require("Script.Common.Utils.WorkAreaConfig").GetItemName(itemId)) or WorkRewardConfig.ItemNames[itemId] or ("道具" .. tostring(itemId)),
        }
    end
    table.sort(out, function(a, b) return a.itemId < b.itemId end)
    return out
end

--- 圣殿 6（永恒保姆契约）单次巡检：低开销锁定在线全宠四维满值 + 自动续派（尊重手动召回）
function PetTempleService.RunAutoCarePatrolTick(controller)
    if not controller then
        return false
    end
    local hasAuth = false
    pcall(function() hasAuth = controller:HasAuthority() == true end)
    if not hasAuth or controller._ArchiveExitStarted == true or controller._PlayerArchiveLoaded ~= true then
        return false
    end
    local levels = PetTempleService.GetTempleLevels(controller)
    if (levels[6] or 0) < 1 and not require("Script.Common.ShopItemService").Care(controller) then
        PetTempleService.StopAutoCarePatrol(controller)
        return false
    end
    local okExit, ControllerExitGame = pcall(require, "Script.gamemode.ControllerExitGame")
    if okExit and ControllerExitGame and ControllerExitGame.IsPlayerBusinessBlocked then
        if ControllerExitGame.IsPlayerBusinessBlocked(controller) then
            return false
        end
    end

    require("Script.Common.ShopItemService").Daily(controller)
    local changedAny = false
    local statusNames = { "HP", "Hunger", "Cleanliness", "Mood" }
    local okStruct, structList = pcall(function() return controller.PetDataStrct end)
    if okStruct and structList then
        local count = 0
        pcall(function() count = #structList end)
        for i = 1, count do
            local item = structList[i]
            local pet = item and item.PetActor or nil
            if pet then
                local petValid = true
                if UGCObjectUtility and UGCObjectUtility.IsObjectValid then
                    pcall(function() petValid = UGCObjectUtility.IsObjectValid(pet) == true end)
                end
                if petValid then
                    local petModified = false
                    local statusMaxMap = PetProgressionCalc.GetPetStatusMax(controller, pet)
                    for _, attr in ipairs(statusNames) do
                        local maxVal = math.max(100, tonumber(type(statusMaxMap) == "table" and statusMaxMap[attr] or statusMaxMap) or 100)
                        local cur = tonumber(UGCAttributeSystem.GetGameAttributeValue(pet, attr)) or 0
                        if cur < maxVal - 0.01 then
                            UGCAttributeSystem.SetGameAttributeValue(pet, attr, maxVal)
                            petModified = true
                        end
                    end
                    local canWork = tonumber(UGCAttributeSystem.GetGameAttributeValue(pet, "CanWork")) or 1
                    if canWork ~= 1 then
                        UGCAttributeSystem.SetGameAttributeValue(pet, "CanWork", 1)
                        petModified = true
                    end
                    local sick = tonumber(UGCAttributeSystem.GetGameAttributeValue(pet, "Sick")) or 1
                    if sick ~= 1 then
                        UGCAttributeSystem.SetGameAttributeValue(pet, "Sick", 1)
                        petModified = true
                    end
                    local isPerf = tonumber(UGCAttributeSystem.GetGameAttributeValue(pet, "IsPerfect")) or 0
                    if isPerf ~= 1 then
                        UGCAttributeSystem.SetGameAttributeValue(pet, "IsPerfect", 1)
                        petModified = true
                    end
                    if petModified then
                        changedAny = true
                        pcall(function()
                            if pet.CalculateWorkRates then
                                pet:CalculateWorkRates()
                            end
                        end)
                    end

                    -- 若宠物刚结束打工且未被玩家手动召回、仍绑定了上次打工区，自动续派
                    local behavior = tonumber(UGCAttributeSystem.GetGameAttributeValue(pet, "Behavior")) or 1
                    if behavior ~= 2 and pet.IsWorking ~= true and pet._ManualRecalledFromWork ~= true and pet._AutoCareLastWorkArea ~= nil then
                        local areaValid = true
                        if UGCObjectUtility and UGCObjectUtility.IsObjectValid then
                            pcall(function() areaValid = UGCObjectUtility.IsObjectValid(pet._AutoCareLastWorkArea) == true end)
                        end
                        if areaValid and pet.StartWork then
                            local accPools = PetProgressionCalc.GetAccountPools(controller)
                            local renewCount = math.max(1, math.floor(tonumber(pet._AutoCareLastWorkCount) or 10) + (accPools.workMaxCountAdd or 0))
                            pcall(function()
                                pet:StartWork(pet._AutoCareLastWorkArea, renewCount)
                            end)
                            changedAny = true
                        end
                    end
                end
            end
        end
    end
    return changedAny
end

function PetTempleService.StartAutoCarePatrol(controller)
    if not controller then
        return false
    end
    local levels = PetTempleService.GetTempleLevels(controller)
    if (levels[6] or 0) < 1 and not require("Script.Common.ShopItemService").Care(controller) then
        return false
    end
    if controller._TempleAutoCareTimer then
        return true
    end
    if UGCGameSystem and UGCGameSystem.SetTimer then
        local ok, handle = pcall(function()
            return UGCGameSystem.SetTimer(controller, function()
                PetTempleService.RunAutoCarePatrolTick(controller)
            end, PetTempleService.AUTO_CARE_PATROL_INTERVAL, true)
        end)
        if ok and handle then
            controller._TempleAutoCareTimer = handle
            return true
        end
    end
    return false
end

function PetTempleService.StopAutoCarePatrol(controller)
    if not controller then
        return
    end
    if controller._TempleAutoCareTimer then
        pcall(function()
            if UGCGameSystem and UGCGameSystem.ClearTimer then
                UGCGameSystem.ClearTimer(controller, controller._TempleAutoCareTimer)
            end
        end)
        controller._TempleAutoCareTimer = nil
    end
end

--- 读档完成入口：核对圣殿挂起账本、按需启动保姆巡检、下发星环与状态快照
function PetTempleService.OnPlayerArchiveLoaded(controller)
    if not controller or not controller:HasAuthority() then
        return
    end
    PetTempleService.ReconcilePendingTempleLedger(controller)
    local levels = PetTempleService.GetTempleLevels(controller)
    if (levels[6] or 0) >= 1 then
        PetTempleService.StartAutoCarePatrol(controller)
        PetTempleService.RunAutoCarePatrolTick(controller)
    end
    pcall(function()
        local PetStarService = require("Script.Common.PetStarService")
        PetStarService.SyncAllPetStarAurasToClient(controller)
    end)
    SyncPhase2ToClient(controller)
end

return PetTempleService
