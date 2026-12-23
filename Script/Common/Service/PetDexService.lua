--- 宠物乐园 V5（2）期：宠物图鉴收集系统权威领域服务（单宠点亮/升星积分 + 6 大羁绊 + 1~15 级里程碑 + 客户端红点同步）
--- 兼顾服务端权威校验/持久化与客户端紧凑快照解码/红点计算；所有写操作严格校验 HasAuthority()
local PetDexService = {}

local PetMasterConfig = require("Script.Common.PetMasterConfig")
local Phase2ArchiveHelper = require("Script.Common.Utils.Phase2ArchiveHelper")
local PetProgressionCalc = require("Script.Common.Utils.PetProgressionCalc")
-- 服务端存档模块按需延迟加载：本服务也会被客户端界面 require，避免客户端加载时触碰服务端模块
local ControllerExitGame = setmetatable({}, {
    __index = function(_, key)
        return require("Script.gamemode.ControllerExitGame")[key]
    end,
})

-- ==================== 1. 静态配置真源（严格对齐表 17） ====================

-- 6 大图鉴羁绊首集齐一次性奖励配置（item 类型按 UsePhase3Items 开关自动走老道具等值替代）
PetDexService.BOND_REWARDS = {
    [1] = { -- 牧场初遇
        { kind = "sand", count = 20, name = "幸运星砂" },
        { kind = "gold", count = 100000, name = "金币" },
    },
    [2] = { -- 萌宠满园
        { kind = "item", itemId = 8310083, count = 5, name = "定魂锁" },
        { kind = "item", itemId = 8310085, count = 1, name = "转生保级符" },
    },
    [3] = { -- 祥瑞三灵
        { kind = "item", itemId = 8310084, count = 2, name = "神话洗练石" },
        { kind = "item", itemId = 8320012, count = 1, name = "魅力皇冠" },
    },
    [4] = { -- 山海奇缘
        { kind = "universal_shard", count = 30, name = "万能星魂碎片" },
        { kind = "item", itemId = 8320003, count = 3, name = "时空聚宝令" },
    },
    [5] = { -- 星海新纪元
        { kind = "item", itemId = 8310084, count = 5, name = "神话洗练石" },
        { kind = "sand", count = 50, name = "幸运星砂" },
    },
    [6] = { -- 混沌至尊录
        { kind = "item", itemId = 8320004, count = 2, name = "超级时空聚宝令" },
        { kind = "avatar_frame", frameKey = "ChaosSupreme", name = "混沌至尊专属头像框" },
    },
}

-- 6 大羁绊专属机制中文摘要（用于 UI 展示）
PetDexService.BOND_MECHANIC_TEXTS = {
    PastureFirst = "全宠金币 +10%、四维上限 +10；免费区喂食/清洁恢复量额外 +10",
    FullGarden = "全宠金币 +20%、打工经验 +20%；单次派遣上限额外 +50 次",
    ThreeSpirits = "全宠金币 +15%、礼盒伤害 +25%；攻击惊喜礼盒 10% 概率触发 3 倍暴击",
    ShanHai = "全宠金币 +35%、经验 +35%、魅力 +15%；所有打工区材料掉率额外 +15%",
    StarEra = "全宠金币 +45%；预留词条洗练金币 -15% 与高阶概率 +10% 钩子",
    ChaosSupreme = "全宠金币/经验 +60%、战力 CP +25%；主城自带「万兽之王」黄金脚底光环",
}

-- 1~15 级图鉴积分里程碑一次性奖励配置（严格对齐表 17 R21~R35）
PetDexService.MILESTONE_REWARDS = {
    [1] = {
        { kind = "sand", count = 10, name = "幸运星砂" },
    },
    [2] = {
        { kind = "item", itemId = 8310083, count = 2, name = "定魂锁" },
    },
    [3] = {
        { kind = "item", itemId = 8320001, count = 1, name = "星辉直升丹" },
    },
    [4] = {
        { kind = "item", itemId = 8320003, count = 1, name = "时空聚宝令" },
    },
    [5] = {
        { kind = "item", itemId = 8310084, count = 2, name = "神话洗练石" },
        { kind = "title", titleKey = "Dex_5", titleName = "图鉴达人" },
    },
    [6] = {
        { kind = "item", itemId = 8310085, count = 2, name = "转生保级符" },
    },
    [7] = {
        { kind = "universal_shard", count = 15, name = "万能星魂碎片" },
    },
    [8] = {
        { kind = "item", itemId = 8320003, count = 2, name = "时空聚宝令" },
    },
    [9] = {
        { kind = "item", itemId = 8310084, count = 4, name = "神话洗练石" },
    },
    [10] = {
        { kind = "item", itemId = 8310106, count = 1, name = "SSR新宠自选箱" },
        { kind = "title", titleKey = "Dex_10", titleName = "百兽宗师" },
    },
    [11] = {
        { kind = "item", itemId = 8320004, count = 1, name = "超级时空聚宝令" },
    },
    [12] = {
        { kind = "universal_shard", count = 30, name = "万能星魂碎片" },
    },
    [13] = {
        { kind = "item", itemId = 8310084, count = 8, name = "神话洗练石" },
    },
    [14] = {
        { kind = "item", itemId = 8320004, count = 2, name = "超级时空聚宝令" },
    },
    [15] = {
        { kind = "item", itemId = 8310107, count = 1, name = "UR自选箱" },
        { kind = "title", titleKey = "Dex_15", titleName = "万物造物主" },
    },
}

-- 预留（2）期道具 ID 到 UI 名称（仅用于映射与日志说明）
local ENTITY_ITEM_NAMES = {
    [8310106] = "SSR新宠自选箱",
    [8310107] = "UR自选箱",
    [8320031] = "SSR新宠自选箱",
    [8320032] = "UR自选箱",
    [8310008] = "等级经验卡小",
    [8310012] = "打工翻倍卡",
    [8310013] = "完美打工卡",
    [8310015] = "打工收益卡",
    [8310071] = "扫荡卡",
    [8310077] = "花束",
}

-- ==================== 2. 纯算数位图与通用工具 ====================

local function SafeInt(v, fallback)
    local n = tonumber(v)
    if n == nil or n ~= n or n - n ~= 0 then
        return fallback or 0
    end
    return math.floor(n)
end

--- 判断 1-based 位下标是否在整数位图中置位（兼容 Lua 5.1/5.5）
function PetDexService.IsBitSet(mask, bitIndex1Based)
    local idx = SafeInt(bitIndex1Based, 0)
    if idx < 1 or idx > 30 then
        return false
    end
    local m = math.max(0, SafeInt(mask, 0))
    local pow2 = 2 ^ (idx - 1)
    return math.floor(m / pow2) % 2 == 1
end

--- 置位 1-based 位下标（幂等，已置位则返回原值）
function PetDexService.SetBit(mask, bitIndex1Based)
    local idx = SafeInt(bitIndex1Based, 0)
    local m = math.max(0, SafeInt(mask, 0))
    if idx < 1 or idx > 30 then
        return m
    end
    if PetDexService.IsBitSet(m, idx) then
        return m
    end
    return m + (2 ^ (idx - 1))
end

local function IsAuthorityController(controller)
    if not controller then
        return false
    end
    local ok, auth = pcall(function()
        return controller:HasAuthority()
    end)
    return ok and auth == true
end

local function ShowClientTip(controller, msg)
    if not controller or type(msg) ~= "string" or msg == "" then
        return
    end
    pcall(function()
        UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientShowTiShi", msg)
    end)
end

local function GetPawnByController(controller)
    if not controller then
        return nil
    end
    local pawn = nil
    pcall(function()
        if UGCPlayerControllerSystem and UGCPlayerControllerSystem.GetPlayerCharacter then
            pawn = UGCPlayerControllerSystem.GetPlayerCharacter(controller)
        end
    end)
    if not pawn then
        pcall(function()
            if UGCGameSystem and UGCGameSystem.GetPlayerPawnByPlayerController then
                pawn = UGCGameSystem.GetPlayerPawnByPlayerController(controller)
            end
        end)
    end
    return pawn
end

--- 同步更新在线宠物四维上限，确保图鉴/羁绊点亮后即时生效
local function RefreshOnlinePetStatusMax(controller, playerPawn)
    if not controller or not controller.PetDataStrct then
        return
    end
    local pawn = playerPawn or GetPawnByController(controller)
    local attrMap = {
        PetHealthMaxAdd = "HP",
        PetHungerMaxAdd = "Hunger",
        PetMoodMaxAdd = "Mood",
        PetCleanMaxAdd = "Cleanliness",
    }
    for i = 1, #controller.PetDataStrct do
        local item = controller.PetDataStrct[i]
        local actor = item and item.PetActor or nil
        if actor then
            -- 图鉴点亮和补登后同步当前仓库，不依赖再次选宠。
            if actor._workRateWatch and actor:HasAuthority() then
                local ok, err = pcall(actor.CalculateWorkRates, actor)
                if not ok then ugcprint("【PetDexService+RefreshOnlinePetStatusMax】倍率刷新错误 error=" .. tostring(err)) end
            end
            local maxMap = PetProgressionCalc.GetPetStatusMax(controller, actor, pawn)
            for maxAttrName, statusKey in pairs(attrMap) do
                local targetMax = tonumber(maxMap and maxMap[statusKey]) or 100
                pcall(function()
                    local curMax = tonumber(UGCAttributeSystem.GetGameAttributeValue(actor, maxAttrName)) or 100
                    if targetMax > curMax then
                        UGCAttributeSystem.SetGameAttributeValue(actor, maxAttrName, targetMax)
                    end
                end)
            end
        end
    end
end

--- 格式化奖励列表为紧凑可读文本（自动遵循 UsePhase3Items 开关展示实际发放的等值老道具）
function PetDexService.FormatRewardList(rewardDefs)
    if type(rewardDefs) ~= "table" then
        return ""
    end
    local parts = {}
    local mergedCounts = {}
    local mergedOrder = {}
    local function AddPart(label, count)
        if not mergedCounts[label] then
            mergedCounts[label] = 0
            mergedOrder[#mergedOrder + 1] = label
        end
        mergedCounts[label] = mergedCounts[label] + (tonumber(count) or 0)
    end

    for _, def in ipairs(rewardDefs) do
        if def.kind == "item" then
            local resolved = PetMasterConfig.ResolveRewardItems(def.itemId, def.count)
            for _, item in ipairs(resolved) do
                local itemName = ENTITY_ITEM_NAMES[item.itemId] or item.name or tostring(item.itemId)
                AddPart(itemName, item.count)
            end
        elseif def.kind == "sand" then
            AddPart("幸运星砂", def.count)
        elseif def.kind == "universal_shard" then
            AddPart("万能星魂碎片", def.count)
        elseif def.kind == "gold" then
            AddPart("金币", def.count)
        elseif def.kind == "title" then
            parts[#parts + 1] = "称号「" .. tostring(def.titleName or def.titleKey) .. "」"
        elseif def.kind == "avatar_frame" then
            parts[#parts + 1] = tostring(def.name or def.frameKey)
        end
    end

    local out = {}
    for _, label in ipairs(mergedOrder) do
        local cnt = mergedCounts[label]
        if label == "金币" and cnt >= 10000 then
            out[#out + 1] = string.format("金币×%d万", math.floor(cnt / 10000))
        else
            out[#out + 1] = string.format("%s×%d", label, cnt)
        end
    end
    for _, extra in ipairs(parts) do
        out[#out + 1] = extra
    end
    return table.concat(out, " + ")
end

-- ==================== 3. 服务端图鉴点亮、升星更新与老档回填 ====================

local function EnsureDexState(controller)
    local state = Phase2ArchiveHelper.GetControllerState(controller)
    if not state then
        return nil, nil
    end
    state.PetDexUnlocked = type(state.PetDexUnlocked) == "table" and state.PetDexUnlocked or {}
    local dex = state.PetDexUnlocked
    dex.pets = type(dex.pets) == "table" and dex.pets or {}
    dex.claimedBonds = math.max(0, SafeInt(dex.claimedBonds, 0))
    dex.claimedMilestones = math.max(0, SafeInt(dex.claimedMilestones, 0))
    dex.titles = type(dex.titles) == "table" and dex.titles or {}
    dex.avatarFrames = type(dex.avatarFrames) == "table" and dex.avatarFrames or {}
    dex.backfillDone = dex.backfillDone == true
    return state, dex
end

local function ApplyPetEntryProgress(dex, petKey, starLevel, rebirthLevel)
    local star = math.max(0, math.min(5, SafeInt(starLevel, 0)))
    local rebirth = math.max(0, SafeInt(rebirthLevel, 0))
    local prev = dex.pets[petKey]
    if type(prev) ~= "table" or prev.unlocked ~= true then
        dex.pets[petKey] = {
            unlocked = true,
            maxStar = star,
            maxRebirth = rebirth,
        }
        return true, true
    end
    local changed = false
    if star > SafeInt(prev.maxStar, 0) then
        prev.maxStar = star
        changed = true
    end
    if rebirth > SafeInt(prev.maxRebirth, 0) then
        prev.maxRebirth = rebirth
        changed = true
    end
    return changed, false
end

--- 任何途径获取宠物 / 升星 / 转生时调用，保证只增不减
--- @param controller userdata|table
--- @param petPathOrKey string|number
--- @param starLevel number|nil
--- @param rebirthLevel number|nil
--- @param opts table|nil `{ modelName=string, persist=bool, skipCharmRefresh=bool, skipSync=bool, playerPawn=userdata }`
--- @return boolean changed
--- @return string|nil resolvedPetKey
function PetDexService.RecordPetProgress(controller, petPathOrKey, starLevel, rebirthLevel, opts)
    if not IsAuthorityController(controller) then
        return false, nil
    end
    local options = type(opts) == "table" and opts or {}
    local cfg = PetMasterConfig.ResolvePetConfig(
        type(petPathOrKey) == "string" and string.find(petPathOrKey, "/") and petPathOrKey or nil,
        petPathOrKey,
        options.modelName
    )
    if not cfg or not cfg.PetKey then
        return false, nil
    end

    local _, dex = EnsureDexState(controller)
    if not dex then
        return false, cfg.PetKey
    end

    local previousOptions={} -- 已解锁宠物更新星级时不重新计算羁绊推荐
    if not options.skipSync and not (dex.pets[cfg.PetKey] and dex.pets[cfg.PetKey].unlocked) then
        local ok,choices=pcall(function() return require("Script.Common.ShopFulfillment").Options(dex.pets or {}) end)
        if ok then previousOptions=choices end
    end
    local changed, newlyUnlocked = ApplyPetEntryProgress(dex, cfg.PetKey, starLevel, rebirthLevel)
    if newlyUnlocked and not options.skipSync then
        pcall(function() require("Script.Common.Utils.TaskCenterServer").RecordEvent(controller,"dexUnlock",1) end)
    end
    if newlyUnlocked and not options.skipSync and not controller._shopRedeeming then
        pcall(function() require("Script.Common.ShopDelivery").Redeem(controller) end)
    end
    if changed then
        if not options.skipCharmRefresh then
            RefreshOnlinePetStatusMax(controller, options.playerPawn)
            if controller.RefreshTotalCharmValue then
                pcall(function() controller:RefreshTotalCharmValue() end)
            end
        end
        PetDexService.RefreshChaosSupremeAura(controller)
        if options.persist ~= false and controller._PlayerArchiveLoaded == true and controller._ArchiveExitStarted ~= true then
            local saved = ControllerExitGame.UpdatePlayerArchive(controller, newlyUnlocked and "PetDexUnlock" or "PetDexStarProgress", function(PlayerData)
                Phase2ArchiveHelper.MergeIntoArchive(PlayerData, controller)
                return true
            end)
            if saved then pcall(function() require("Script.Common.Utils.TitleSystem").CheckAchievements(controller,"dex") end) end
        end
        if not options.skipSync then
            PetDexService.SyncToClient(controller)
        end
    end
    if newlyUnlocked and not options.skipSync and not controller._shopRedeeming then
        local old={} -- 只推荐新出现的缺一羁绊
        for _,choice in ipairs(previousOptions) do old[choice.BondKey]=true end
        local fresh=false
        for _,choice in ipairs(require("Script.Common.ShopFulfillment").Options(dex.pets or {})) do
            if not old[choice.BondKey] then fresh=true break end
        end
        require("Script.Common.PetShopRecommendation").Push(controller,{Kind="Bond",Previous=2,Current=1,MissingSSR=fresh,Committed=true})
    end
    return changed, cfg.PetKey
end

function PetDexService.OnPetStarChanged(controller, petKeyOrPath, newStarLevel, opts)
    return PetDexService.RecordPetProgress(controller, petKeyOrPath, newStarLevel, 0, opts)
end

function PetDexService.OnPetRebirthChanged(controller, petKeyOrPath, newRebirthLevel, opts)
    return PetDexService.RecordPetProgress(controller, petKeyOrPath, 0, newRebirthLevel, opts)
end

--- 老玩家首次登录（或升级（2）期后首次登录）自动回填既有宠物图鉴（幂等一次性）
--- @param controller userdata
--- @param playerPawn userdata|nil
--- @return boolean executed
--- @return number backfilledCount
function PetDexService.BackfillFromController(controller, playerPawn)
    if not IsAuthorityController(controller) then
        return false, 0
    end
    local _, dex = EnsureDexState(controller)
    if not dex then
        return false, 0
    end
    if dex.backfillDone == true then
        return false, 0
    end

    local backfilledCount = 0
    if controller.PetDataStrct then
        for i = 1, #controller.PetDataStrct do
            local item = controller.PetDataStrct[i]
            if item then
                local petPath, petKey, ui3d, petActor = nil, nil, nil, nil
                local starLv, rebirthLv = 0, 0
                if type(item) == "table" then
                    petPath = item.Path
                    petKey = item.PetKey
                    ui3d = item.UI3D
                    petActor = item.PetActor
                    starLv = item.StarLevel or 0
                    rebirthLv = item.RebirthLevel or 0
                else
                    -- 真实 PetDataStrct UStruct 仅读已存在属性 Path / PetActor，禁止访问 UI3D 等不存在字段刷屏报错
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
                    starLv = math.max(starLv, tonumber(runtimeMeta.StarLevel) or 0)
                    rebirthLv = math.max(rebirthLv, tonumber(runtimeMeta.RebirthLevel) or 0)
                end
                local cfg = PetMasterConfig.ResolvePetConfig(petPath, petKey, ui3d)
                if cfg and cfg.PetKey then
                    local changed = ApplyPetEntryProgress(dex, cfg.PetKey, starLv, rebirthLv)
                    if changed then
                        backfilledCount = backfilledCount + 1
                    end
                end
            end
        end
    end

    dex.backfillDone = true

    if backfilledCount > 0 then
        RefreshOnlinePetStatusMax(controller, playerPawn)
        if controller.RefreshTotalCharmValue then
            pcall(function() controller:RefreshTotalCharmValue() end)
        end
    end

    if controller._PlayerArchiveLoaded == true and controller._ArchiveExitStarted ~= true then
        local ok, reason = ControllerExitGame.UpdatePlayerArchive(controller, "PetDexBackfill", function(PlayerData)
            Phase2ArchiveHelper.MergeIntoArchive(PlayerData, controller)
            return true
        end)
        if not ok then
            -- 写盘失败时回退标记以便下次登录重试，保证老档迁移不丢失
            dex.backfillDone = false
            ugcprint("【PetDexService+BackfillFromController】错误: 回填写盘失败，等待下次重登重试, Reason=" .. tostring(reason))
            return false, backfilledCount
        end
    end

    ugcprint("【PetDexService+BackfillFromController】数据: 老存档图鉴自动回填完成, Backfilled=" .. tostring(backfilledCount))
    return true, backfilledCount
end

-- ==================== 4. 奖励发放（羁绊 & 1~15 级里程碑） ====================

local function GrantRewardEntries(controller, state, rewardDefs, sourceTag)
    local pawn = GetPawnByController(controller)
    local queuedItems = 0
    local grantedDesc = {}

    for _, def in ipairs(rewardDefs) do
        if def.kind == "sand" then
            Phase2ArchiveHelper.AddLuckyStarSand(state, def.count)
            grantedDesc[#grantedDesc + 1] = string.format("幸运星砂×%d", def.count)
        elseif def.kind == "universal_shard" then
            Phase2ArchiveHelper.AddUniversalShard(state, def.count)
            grantedDesc[#grantedDesc + 1] = string.format("万能星魂碎片×%d", def.count)
        elseif def.kind == "gold" then
            if pawn then
                local curGold = tonumber(UGCAttributeSystem.GetGameAttributeValue(pawn, "Gold")) or 0
                UGCAttributeSystem.SetGameAttributeValue(pawn, "Gold", curGold + (tonumber(def.count) or 0))
            end
            grantedDesc[#grantedDesc + 1] = string.format("金币×%d", def.count)
        elseif def.kind == "item" then
            local resolved = PetMasterConfig.ResolveRewardItems(def.itemId, def.count)
            for _, item in ipairs(resolved) do
                local status, _, queued = Phase2ArchiveHelper.GrantItemOrEnqueue(pawn, controller, item.itemId, item.count, sourceTag)
                if queued > 0 or status == "Queued" or status == "PartialQueued" then
                    queuedItems = queuedItems + queued
                end
                local itemName = ENTITY_ITEM_NAMES[item.itemId] or item.name or tostring(item.itemId)
                grantedDesc[#grantedDesc + 1] = string.format("%s×%d", itemName, item.count)
            end
        elseif def.kind == "title" then
            state.PetDexUnlocked.titles = state.PetDexUnlocked.titles or {}
            state.PetDexUnlocked.titles[tostring(def.titleKey)] = true
            grantedDesc[#grantedDesc + 1] = "称号「" .. tostring(def.titleName or def.titleKey) .. "」"
        elseif def.kind == "avatar_frame" then
            state.PetDexUnlocked.avatarFrames = state.PetDexUnlocked.avatarFrames or {}
            state.PetDexUnlocked.avatarFrames[tostring(def.frameKey)] = true
            grantedDesc[#grantedDesc + 1] = tostring(def.name or def.frameKey)
        end
    end

    return grantedDesc, queuedItems
end

--- 服务端权威领取 6 大羁绊首集齐一次性奖励
function PetDexService.ClaimBondReward(controller, bondIndex)
    if not IsAuthorityController(controller) then
        return false, "not_authority"
    end
    if controller._ArchiveExitStarted == true then
        return false, "archive_exit_started"
    end
    if controller._PlayerArchiveLoaded ~= true then
        ShowClientTip(controller, "存档加载中，请稍后再试")
        return false, "archive_not_loaded"
    end

    local idx = SafeInt(bondIndex, 0)
    local bond = PetProgressionCalc.DEX_BONDS[idx]
    local rewards = PetDexService.BOND_REWARDS[idx]
    if not bond or not rewards then
        return false, "invalid_bond_index"
    end

    local state, dex = EnsureDexState(controller)
    if not state or not dex then
        return false, "state_missing"
    end
    if PetDexService.IsBitSet(dex.claimedBonds, idx) then
        ShowClientTip(controller, "该羁绊奖励已领取")
        return false, "already_claimed"
    end

    local bonuses = PetProgressionCalc.ComputeDexBonuses(state)
    if bonuses.activeBonds[bond.key] ~= true then
        ShowClientTip(controller, "尚未集齐羁绊【" .. tostring(bond.name) .. "】")
        return false, "bond_not_active"
    end

    dex.claimedBonds = PetDexService.SetBit(dex.claimedBonds, idx)
    local _, queuedItems = GrantRewardEntries(controller, state, rewards, "DexBond_" .. tostring(bond.key))

    local saveOk, saveReason = ControllerExitGame.UpdatePlayerArchive(controller, "ClaimDexBondReward", function(PlayerData)
        Phase2ArchiveHelper.MergeIntoArchive(PlayerData, controller)
        return true
    end, true)
    if not saveOk then
        ugcprint("【PetDexService+ClaimBondReward】警告: 写盘返回失败（保留内存态防重发）, Reason=" .. tostring(saveReason))
    end

    PetDexService.SyncToClient(controller)
    if queuedItems > 0 then
        ShowClientTip(controller, "领取【" .. bond.name .. "】成功！背包已满，部分道具已入待领队列")
    else
        ShowClientTip(controller, "领取羁绊【" .. bond.name .. "】奖励成功！")
    end
    return true, "ok"
end

-- 5/10/15 级奖励是同一笔存档交易：领取位、永久称号和实体道具绝对目标。
-- 未确认阶段不能进行其他整档覆盖；重试只推进原操作，不重新发物。
local function ClaimTitleBundle(controller, state, lv, rewards)
    local title = "Dex_" .. tostring(lv)
    local source = "DexMilestone_" .. tostring(lv)
    if #rewards ~= 2 or rewards[1].kind ~= "item" or rewards[2].kind ~= "title"
        or rewards[2].titleKey ~= title then return false, "unsupported_bundle" end
    local resolved = PetMasterConfig.ResolveRewardItems(rewards[1].itemId, rewards[1].count)
    if #resolved ~= 1 then return false, "unsupported_items" end
    local id, quantity = resolved[1].itemId, resolved[1].count
    if id == 8320008 then id = require("Script.Common.Utils.GrowthTaskConfig").PhysicalIds[id] end
    local bag = require("Script.Common.Utils.BackpackArchiveHelper")
    if not bag.PersistItemIDs[id] or type(quantity) ~= "number" or quantity<1
        or quantity>2147483647 or quantity~=math.floor(quantity) then return false, "unsupported_items" end
    local tx = require("Script.Common.Utils.PetActionTransaction")
    local uid = tonumber(UGCGameSystem.GetUIDByPlayerController(controller))
    local token = controller._PlayerArchiveTrustedToken
    if not uid or uid ~= tonumber(controller._PlayerArchiveTrustedUID) or not token then
        return false, "archive_not_ready"
    end

    local function count(pawn)
        if not pawn or GetPawnByController(controller) ~= pawn or controller._BackpackRestoreState ~= "Ready"
            or not pawn:HasAuthority() or tonumber(UGCGameSystem.GetUIDByPlayerPawn(pawn)) ~= uid
            or UGCBackpackSystemV2.CheckInitPersistCompleted(pawn) ~= true then return nil end
        local ok, n = pcall(UGCBackpackSystemV2.GetItemCountV2, pawn, id)
        if ok and type(n) == "number" and n>=0 and n<=2147483647 and n==math.floor(n) then return n end
    end
    local function queued(data)
        for _, row in ipairs(data.PendingRewardItems or {}) do
            if type(row)=="table" and row.source == source and tonumber(row.itemId) == id
                and (tonumber(row.count) or 0)>0 then return true end
        end
    end
    local function alreadyRecorded(data)
        local dex = data.PetDexUnlocked
        return type(dex)=="table" and (PetDexService.IsBitSet(dex.claimedMilestones, lv)
            or (type(dex.titles)=="table" and dex.titles[title] == true))
            or queued(data)
    end
    local plannedPawn
    local function build(payload,ctx)
        if state ~= controller._Phase2State then return false, "state_changed" end
        -- The payload has a runtime projection; separately check the trusted
        -- committed claim so a stale runtime projection cannot admit a regrant.
        local latest, code = ControllerExitGame.ReadTrustedPlayerArchive(controller, source)
        if code ~= "TrustedArchive" or type(latest)~="table" then return false, "archive_not_ready" end
        if alreadyRecorded(latest) or alreadyRecorded(payload) then return false, "already_recorded" end
        local pawn = GetPawnByController(controller)
        local before = count(pawn)
        if not before or before+quantity>2147483647 or (pawn._OfflineMaterialUnknown or {})[id]
            or (pawn._OfflineMaterialTargets or {})[id] or ((pawn._OfflineMaterialDebt or {})[id] or 0)>0 then
            return false, "backpack_not_ready"
        end
        local dex = payload.PetDexUnlocked
        if type(dex) ~= "table" or type(dex.titles)~="table" then return false, "dex_invalid" end
        dex.claimedMilestones = PetDexService.SetBit(dex.claimedMilestones, lv)
        dex.titles[title] = true
        if not require("Script.Common.Utils.TitleSystem").StagePermanentUnlock(payload,title) then
            return false, "title_invalid"
        end
        local target = before+quantity
        if payload.PlayerBackpack~=nil and type(payload.PlayerBackpack)~="table" then return false, "backpack_invalid" end
        local snapshot = payload.PlayerBackpack or {}
        snapshot[tostring(id)] = nil
        snapshot[id] = target
        payload.PlayerBackpack = snapshot
        plannedPawn = pawn
        ctx.plan = {before=before, target=target}
        return true
    end
    local function apply(ctx)
        local plan = ctx.plan
        local phase = controller._Phase2State
        if not plan or phase ~= state or type(phase.PetDexUnlocked)~="table"
            or type(phase.PetDexUnlocked.titles)~="table" then return false, "projection_unavailable" end
        local dex = phase.PetDexUnlocked
        dex.claimedMilestones = PetDexService.SetBit(dex.claimedMilestones, lv)
        dex.titles[title] = true
        if plan.projected then return true end

        -- Before trying any native item operation keep the absolute target. If
        -- the native call or readback is uncertain, do not grant a new delta.
        local pawn = GetPawnByController(controller)
        if not pawn or pawn~=plannedPawn or not pawn:HasAuthority() or tonumber(UGCGameSystem.GetUIDByPlayerPawn(pawn))~=uid then
            -- Do not finish an unresolved operation against a missing/wrong Pawn;
            -- the next trusted load can project the already committed target.
            return false, "projection_owner_changed"
        end
        local n = count(pawn)
        local prior = (pawn._OfflineMaterialTargets or {})[id]
        local debt = ((pawn._OfflineMaterialDebt or {})[id] or 0) > 0
        local uncertain = (pawn._OfflineMaterialUnknown or {})[id]
        -- A restore may already have satisfied some or all of the target. Never
        -- add a second increment onto a changed or unverified quantity.
        local target = plan.target
        local canApply = (n == plan.before or n == target) and not prior and not debt and not uncertain
        pawn._OfflineMaterialTargets = pawn._OfflineMaterialTargets or {}
        pawn._OfflineMaterialTargets[id] = math.max(target,prior or 0)
        plan.projected = true
        if not canApply or ctx.finalizing or controller._ArchiveExitStarted then
            plan.queued = true
            return true
        end
        local ok,left = pcall(bag.ApplyOfflineMaterial,pawn,controller,id,target)
        if not ok then
            pawn._OfflineMaterialUnknown = pawn._OfflineMaterialUnknown or {}
            pawn._OfflineMaterialUnknown[id] = true
        end
        plan.queued = not ok or left ~= 0
        return true
    end
    local function notify(ctx)
        if ctx.finalizing or controller._ArchiveExitStarted then return end
        pcall(function() require("Script.Common.Utils.TitleSystem").RegisterPool(controller) end)
        PetDexService.SyncToClient(controller)
        local suffix = ctx.plan.queued and "，道具已记录，背包恢复后补发" or "，道具已到账"
        ShowClientTip(controller, string.format("图鉴 %d 级称号已解锁%s", lv, suffix))
    end
    local ok, status, ctx = tx.Run(controller,"DexTitleBundle",source,{},build,apply,token,notify)
    if not ok then return false,status end
    return true, ctx and ctx.plan and ctx.plan.queued and "queued" or "ok"
end

--- 服务端权威领取 1~15 级图鉴总积分里程碑奖励
function PetDexService.ClaimMilestoneReward(controller, milestoneLevel)
    if not IsAuthorityController(controller) then
        return false, "not_authority"
    end
    if controller._ArchiveExitStarted == true then
        return false, "archive_exit_started"
    end
    if controller._PlayerArchiveLoaded ~= true then
        ShowClientTip(controller, "存档加载中，请稍后再试")
        return false, "archive_not_loaded"
    end

    local lv = SafeInt(milestoneLevel, 0)
    local ms = PetProgressionCalc.DEX_MILESTONES[lv]
    local rewards = PetDexService.MILESTONE_REWARDS[lv]
    if not ms or not rewards then
        return false, "invalid_milestone_level"
    end

    local state, dex = EnsureDexState(controller)
    if not state or not dex then
        return false, "state_missing"
    end
    if PetDexService.IsBitSet(dex.claimedMilestones, lv) then
        ShowClientTip(controller, string.format("图鉴 %d 级里程碑奖励已领取", lv))
        return false, "already_claimed"
    end

    local bonuses = PetProgressionCalc.ComputeDexBonuses(state)
    if bonuses.totalScore < ms.score then
        ShowClientTip(controller, string.format("图鉴积分不足 %d，暂不可领取", ms.score))
        return false, "score_not_enough"
    end

    if lv == 5 or lv == 10 or lv == 15 then
        if controller._ClaimingDexTitle then return false, "busy" end
        controller._ClaimingDexTitle = true
        local executed, success, reason = pcall(ClaimTitleBundle, controller, state, lv, rewards)
        controller._ClaimingDexTitle = nil
        if not executed or not success then
            local why = executed and reason or "claim_exception"
            ugcprint("【PetDexService】图鉴称号奖励未确认, lv=" .. lv .. ", Reason=" .. tostring(why))
            if why == "Pending" then
                ShowClientTip(controller, "图鉴奖励正在核对存档，请勿重复领取")
            elseif why == "backpack_not_ready" then
                ShowClientTip(controller, "背包正在恢复，请稍后领取图鉴奖励")
            else
                ShowClientTip(controller, "图鉴奖励未能确认，请重新核对领取状态和背包")
            end
            return false, why
        end
        return true, reason
    end

    dex.claimedMilestones = PetDexService.SetBit(dex.claimedMilestones, lv)
    local _, queuedItems = GrantRewardEntries(controller, state, rewards, "DexMilestone_" .. tostring(lv))

    local saveOk, saveReason = ControllerExitGame.UpdatePlayerArchive(controller, "ClaimDexMilestone", function(PlayerData)
        Phase2ArchiveHelper.MergeIntoArchive(PlayerData, controller)
        return true
    end, true)
    if not saveOk then
        ugcprint("【PetDexService+ClaimMilestoneReward】警告: 写盘返回失败（保留内存态防重发）, Reason=" .. tostring(saveReason))
    end

    PetDexService.SyncToClient(controller)
    if queuedItems > 0 then
        ShowClientTip(controller, string.format("图鉴 %d 级奖励已领取！背包已满，部分道具已入待领队列", lv))
    else
        ShowClientTip(controller, string.format("图鉴 %d 级里程碑奖励领取成功！", lv))
    end
    return true, "ok"
end

-- ==================== 5. 羁绊专属机制：黄金脚底光环广播 & 词条钩子 ====================

function PetDexService.RefreshChaosSupremeAura(controller)
    if not IsAuthorityController(controller) then
        return false
    end
    local state = Phase2ArchiveHelper.GetControllerState(controller)
    local bonuses = PetProgressionCalc.ComputeDexBonuses(state)
    local active = bonuses.chaosSupremeAura == true
    local prev = controller._ChaosSupremeAuraActive == true
    controller._ChaosSupremeAuraActive = active

    local playerKey = controller.PlayerKey
    if playerKey ~= nil and tostring(playerKey) ~= "" then
        local allPCs = nil
        pcall(function()
            allPCs = UGCGameSystem.GetAllPlayerController()
        end)
        if type(allPCs) == "table" then
            for _, pc in pairs(allPCs) do
                if pc then
                    pcall(function()
                        UnrealNetwork.CallUnrealRPC(pc, pc, "FWDRPC_Call", "ClientBroadcastChaosSupremeAura", playerKey, active)
                    end)
                end
            end
        end
    end
    return active ~= prev
end

--- 预留给（1）期词条洗练系统查询「星海新纪元」羁绊的洗练加成
function PetDexService.GetAffixBondBonuses(controller)
    local state = Phase2ArchiveHelper.GetControllerState(controller)
    local bonuses = PetProgressionCalc.ComputeDexBonuses(state)
    return {
        costReduce = bonuses.affixCostReduce or 0,
        highQualityAdd = bonuses.affixHighQualityAdd or 0,
    }
end

-- ==================== 6. 紧凑单行 ASCII 编解码与客户端同步/红点监听 ====================

local function JoinSortedBoolKeys(tbl)
    if type(tbl) ~= "table" then
        return ""
    end
    local keys = {}
    for k, v in pairs(tbl) do
        if v == true then
            keys[#keys + 1] = tostring(k)
        end
    end
    table.sort(keys)
    return table.concat(keys, ",")
end

--- 编码紧凑 ASCII 同步载荷（避免深层嵌套表触发 UnrealRPC 序列化异常）
function PetDexService.EncodeSyncPayload(state)
    local st = type(state) == "table" and state or Phase2ArchiveHelper.CreateDefaultState()
    local dex = type(st.PetDexUnlocked) == "table" and st.PetDexUnlocked or {}
    local sw = type(st.SoulWallet) == "table" and st.SoulWallet or {}

    local petParts = {}
    if type(dex.pets) == "table" then
        local keys = {}
        for k, rec in pairs(dex.pets) do
            if type(rec) == "table" and rec.unlocked == true then
                keys[#keys + 1] = tostring(k)
            end
        end
        table.sort(keys)
        for _, k in ipairs(keys) do
            local rec = dex.pets[k]
            petParts[#petParts + 1] = string.format("%s:%d:%d", k, SafeInt(rec.maxStar, 0), SafeInt(rec.maxRebirth, 0))
        end
    end

    return table.concat({
        "v1",
        tostring(math.max(0, SafeInt(dex.claimedBonds, 0))),
        tostring(math.max(0, SafeInt(dex.claimedMilestones, 0))),
        tostring(math.max(0, SafeInt(sw.LuckyStarSand, 0))),
        tostring(math.max(0, SafeInt(sw.UniversalSoulShard, 0))),
        table.concat(petParts, ","),
        JoinSortedBoolKeys(dex.titles),
        JoinSortedBoolKeys(dex.avatarFrames),
    }, "|")
end

--- 解码客户端状态快照
function PetDexService.DecodeSyncPayload(payloadStr)
    local state = Phase2ArchiveHelper.CreateDefaultState()
    if type(payloadStr) ~= "string" or payloadStr == "" then
        return state
    end

    local fields = {}
    local startIdx = 1
    while true do
        local sepIdx = string.find(payloadStr, "|", startIdx, true)
        if not sepIdx then
            fields[#fields + 1] = string.sub(payloadStr, startIdx)
            break
        end
        fields[#fields + 1] = string.sub(payloadStr, startIdx, sepIdx - 1)
        startIdx = sepIdx + 1
    end

    if fields[1] ~= "v1" then
        return state
    end

    state.PetDexUnlocked.claimedBonds = math.max(0, SafeInt(fields[2], 0))
    state.PetDexUnlocked.claimedMilestones = math.max(0, SafeInt(fields[3], 0))
    state.SoulWallet.LuckyStarSand = math.max(0, SafeInt(fields[4], 0))
    state.SoulWallet.UniversalSoulShard = math.max(0, SafeInt(fields[5], 0))

    local petsRaw = fields[6] or ""
    if petsRaw ~= "" then
        for entry in string.gmatch(petsRaw, "[^,]+") do
            local k, s, r = string.match(entry, "^([^:]+):(%d+):(%d+)$")
            if k then
                state.PetDexUnlocked.pets[k] = {
                    unlocked = true,
                    maxStar = math.min(5, SafeInt(s, 0)),
                    maxRebirth = SafeInt(r, 0),
                }
            end
        end
    end

    local titlesRaw = fields[7] or ""
    if titlesRaw ~= "" then
        for tKey in string.gmatch(titlesRaw, "[^,]+") do
            state.PetDexUnlocked.titles[tKey] = true
        end
    end

    local framesRaw = fields[8] or ""
    if framesRaw ~= "" then
        for fKey in string.gmatch(framesRaw, "[^,]+") do
            state.PetDexUnlocked.avatarFrames[fKey] = true
        end
    end

    return state
end

--- 服务端下发最新图鉴快照给对应客户端
function PetDexService.SyncToClient(controller)
    if not IsAuthorityController(controller) then
        return false
    end
    local state = Phase2ArchiveHelper.GetControllerState(controller)
    local payload = PetDexService.EncodeSyncPayload(state)
    local ok = pcall(function()
        UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientSyncPetDexState", payload)
    end)
    return ok
end

-- 客户端缓存与观察者（仅客户端使用）
local _clientCachedState = nil
local _clientListeners = {}

function PetDexService.GetClientState()
    return _clientCachedState
end

function PetDexService.ResetClientCache()
    _clientCachedState = nil
    _clientListeners = {}
end

--- 判定是否存在任意可领取的羁绊奖励或里程碑奖励（红点唯一真源）
function PetDexService.HasClaimableReward(state)
    if type(state) ~= "table" or type(state.PetDexUnlocked) ~= "table" then
        return false, false, false
    end
    local dex = state.PetDexUnlocked
    local bonuses = PetProgressionCalc.ComputeDexBonuses(state)

    local hasBondClaimable = false
    for i, bond in ipairs(PetProgressionCalc.DEX_BONDS) do
        if bonuses.activeBonds[bond.key] == true and not PetDexService.IsBitSet(dex.claimedBonds, i) then
            hasBondClaimable = true
            break
        end
    end

    local hasMilestoneClaimable = false
    for i, ms in ipairs(PetProgressionCalc.DEX_MILESTONES) do
        if bonuses.totalScore >= ms.score and not PetDexService.IsBitSet(dex.claimedMilestones, i) then
            hasMilestoneClaimable = true
            break
        end
    end

    return (hasBondClaimable or hasMilestoneClaimable), hasBondClaimable, hasMilestoneClaimable
end

function PetDexService.ApplyClientPayload(payloadStr)
    local decoded = PetDexService.DecodeSyncPayload(payloadStr)
    _clientCachedState = decoded
    for _, cb in pairs(_clientListeners) do
        if type(cb) == "function" then
            pcall(cb, decoded)
        end
    end
    return decoded
end

--- 兼容从 ClientSyncPhase2State 同步过来的表结构刷新客户端图鉴视图与红点
function PetDexService.ApplyPhase2StateTable(phase2State)
    if type(phase2State) ~= "table" then
        return nil
    end
    local normalized = Phase2ArchiveHelper.NormalizeState(phase2State)
    if _clientCachedState and _clientCachedState.PetDexUnlocked then
        -- 保留 ClientSyncPetDexState 已下发的 titles/avatarFrames（若表结构中缺失）
        if next(normalized.PetDexUnlocked.titles) == nil and type(_clientCachedState.PetDexUnlocked.titles) == "table" then
            normalized.PetDexUnlocked.titles = _clientCachedState.PetDexUnlocked.titles
        end
        if next(normalized.PetDexUnlocked.avatarFrames) == nil and type(_clientCachedState.PetDexUnlocked.avatarFrames) == "table" then
            normalized.PetDexUnlocked.avatarFrames = _clientCachedState.PetDexUnlocked.avatarFrames
        end
    end
    _clientCachedState = normalized
    for _, cb in pairs(_clientListeners) do
        if type(cb) == "function" then
            pcall(cb, normalized)
        end
    end
    return normalized
end

function PetDexService.RegisterClientListener(key, fn)
    if key ~= nil and type(fn) == "function" then
        _clientListeners[tostring(key)] = fn
        if _clientCachedState then
            pcall(fn, _clientCachedState)
        end
    end
end

function PetDexService.UnregisterClientListener(key)
    if key ~= nil then
        _clientListeners[tostring(key)] = nil
    end
end

return PetDexService
