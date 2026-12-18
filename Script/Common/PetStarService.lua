--- 单宠星魂突破（1~5 星 + 独立等级/转生双门槛 + 万能/专属碎片 + UR 2.5:1 兑换 + 5 星全队共鸣联动）
local PetStarService = {}

local PetMasterConfig = require("Script.Common.PetMasterConfig")
local PetProgressionCalc = require("Script.Common.Utils.PetProgressionCalc")
local Phase2ArchiveHelper = require("Script.Common.Utils.Phase2ArchiveHelper")

PetStarService.MAX_STAR = 5
PetStarService.STAR_SHARD_COSTS = {
    [1] = 50,
    [2] = 100,
    [3] = 150,
    [4] = 200,
    [5] = 300,
}
PetStarService.UR_EXCHANGE_UNIVERSAL_PER_UNIT = 5
PetStarService.UR_EXCHANGE_EXCLUSIVE_PER_UNIT = 2
PetStarService.MAX_EXCHANGE_GROUPS_PER_REQ = 1000

PetStarService.STAR_UNLOCK_DESCS = {
    [1] = "解锁单宠专属星环特效（全属性+15%/魅力+20%）",
    [2] = "本宠打工耗时额外 -0.2s（金币/经验+35%/魅力+45%）",
    [3] = "本宠完美打工倍率额外 +0.3x（金币/经验+65%/魅力+80%）",
    [4] = "预留词条效果+10%（独立期附打工耗时-0.1s，金/经+105%/魅力+125%）",
    [5] = "激活全队共鸣：其余在场宠共享15%星魂加成（单宠池上限+90%）",
}

local function SafeReadTableField(obj, field)
    if type(obj) == "table" then
        return obj[field]
    end
    return nil
end

local function SafeWriteTableField(obj, field, value)
    if type(obj) == "table" then
        obj[field] = value
        return true
    end
    return false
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

--- 校验目标星级的等级/转生门槛（受 PetMasterConfig.Phase2CompatConfig.UseRebirthGateForStar 控制）
function PetStarService.CheckStarGate(petInfo, nextStar)
    local star = math.floor(tonumber(nextStar) or 0)
    if star < 1 or star > PetStarService.MAX_STAR then
        return false, "无效星级"
    end
    local compat = PetMasterConfig.Phase2CompatConfig or {}
    if compat.UseRebirthGateForStar == true then
        local reqRebirth = (compat.StarRebirthGates and compat.StarRebirthGates[star]) or 0
        local curRebirth = math.max(0, math.floor(tonumber(petInfo and petInfo.rebirthLevel) or 0))
        if curRebirth < reqRebirth then
            return false, string.format("需要宠物达到 %d 转（当前 %d 转）", reqRebirth, curRebirth), string.format("%d转", reqRebirth)
        end
        return true, string.format("已满足 %d 转门槛", reqRebirth), string.format("%d转", reqRebirth)
    else
        local reqLv = (compat.StarLevelGates and compat.StarLevelGates[star]) or 1
        local curLv = math.max(1, math.floor(tonumber(petInfo and petInfo.level) or 1))
        if curLv < reqLv then
            return false, string.format("需要宠物达到 %d 级（当前 %d 级）", reqLv, curLv), string.format("%d级", reqLv)
        end
        return true, string.format("已满足 %d 级门槛", reqLv), string.format("%d级", reqLv)
    end
end

--- 计算升星碎片消耗方案（UR 宠严格限专属碎片；非 UR 先扣专属再 1:1 扣万能）
function PetStarService.ComputeStarConsumePlan(cfg, curStar, haveExcl, haveUniv, useUniversal)
    local star = math.max(0, math.floor(tonumber(curStar) or 0))
    if star >= PetStarService.MAX_STAR then
        return { ok = false, reason = "已达最高星级 5 星", cost = 0, needExcl = 0, needUniv = 0 }
    end
    local nextStar = star + 1
    local cost = PetStarService.STAR_SHARD_COSTS[nextStar] or 999999
    local excl = math.max(0, math.floor(tonumber(haveExcl) or 0))
    local univ = math.max(0, math.floor(tonumber(haveUniv) or 0))
    local isUR = (cfg and cfg.RarityGroup == "UR")

    if isUR then
        if excl < cost then
            return {
                ok = false,
                isUR = true,
                cost = cost,
                needExcl = cost,
                needUniv = 0,
                shortage = cost - excl,
                reason = string.format("UR宠升星仅限消耗专属碎片，还差 %d 个（可使用5万能→2专属兑换）", cost - excl),
            }
        end
        return { ok = true, isUR = true, cost = cost, needExcl = cost, needUniv = 0 }
    end

    local useExcl = math.min(excl, cost)
    local needUniv = cost - useExcl
    if needUniv > 0 then
        if useUniversal == false then
            return {
                ok = false,
                isUR = false,
                cost = cost,
                needExcl = useExcl,
                needUniv = needUniv,
                shortage = needUniv,
                reason = string.format("专属碎片不足，需额外使用 %d 个万能碎片", needUniv),
            }
        end
        if univ < needUniv then
            return {
                ok = false,
                isUR = false,
                cost = cost,
                needExcl = useExcl,
                needUniv = needUniv,
                shortage = needUniv - univ,
                reason = string.format("碎片不足：还差 %d 个万能碎片或专属碎片", needUniv - univ),
            }
        end
    end
    return { ok = true, isUR = false, cost = cost, needExcl = useExcl, needUniv = needUniv }
end

--- 计算升星所缺的万能碎片数量（非 UR 直接取差值；UR 按 5:2 向上取整组后扣减现有万能）
function PetStarService.ComputeUniversalShortageForPlan(cfg, curStar, haveExcl, haveUniv, plan)
    if not plan or plan.ok == true then
        return 0
    end
    if plan.isUR == true then
        local shortageExcl = math.max(0, math.floor(tonumber(plan.shortage) or 0))
        if shortageExcl <= 0 then
            return 0
        end
        local needGroups = math.ceil(shortageExcl / PetStarService.UR_EXCHANGE_EXCLUSIVE_PER_UNIT)
        local needUniv = needGroups * PetStarService.UR_EXCHANGE_UNIVERSAL_PER_UNIT
        local univ = math.max(0, math.floor(tonumber(haveUniv) or 0))
        return math.max(0, needUniv - univ)
    end
    return math.max(0, math.floor(tonumber(plan.shortage) or 0))
end

--- 广播单只宠物的 1~5 星星环粒子状态到全部在线客户端
function PetStarService.BroadcastStarAura(petActor, starLevel)
    if not petActor or not UnrealNetwork or not UnrealNetwork.CallUnrealRPC or not UGCGameSystem or not UGCGameSystem.GetAllPlayerController then
        return
    end
    local star = math.max(0, math.min(PetStarService.MAX_STAR, math.floor(tonumber(starLevel) or 0)))
    local allPCs = UGCGameSystem.GetAllPlayerController()
    if not allPCs then
        return
    end
    for _, pc in ipairs(allPCs) do
        if pc then
            pcall(function()
                UnrealNetwork.CallUnrealRPC(pc, pc, "FWDRPC_Call", "ClientSyncPetStarAura", petActor, star)
            end)
        end
    end
end

--- 向指定新登录/同步客户端下发房间内所有 1~5 星宠物的星环状态
function PetStarService.SyncAllPetStarAurasToClient(targetController)
    if not targetController or not targetController:HasAuthority() or not UGCGameSystem or not UGCGameSystem.GetAllPlayerController then
        return
    end
    local allPCs = UGCGameSystem.GetAllPlayerController()
    if not allPCs then
        return
    end
    for _, ownerPC in ipairs(allPCs) do
        if ownerPC then
            local okStruct, structList = pcall(function() return ownerPC.PetDataStrct end)
            if okStruct and structList then
                local count = 0
                pcall(function() count = #structList end)
                for i = 1, count do
                    local item = structList[i]
                    local pet = item and item.PetActor or nil
                    if pet then
                        local meta = Phase2ArchiveHelper.GetPetRuntimeMeta(ownerPC, pet)
                        local fallbackStar = SafeReadTableField(item, "StarLevel")
                        if fallbackStar == nil then
                            fallbackStar = SafeReadTableField(pet, "StarLevel")
                        end
                        local star = math.max(0, math.min(PetStarService.MAX_STAR, math.floor(tonumber((meta and meta.StarLevel) or fallbackStar) or 0)))
                        if star >= 1 then
                            pcall(function()
                                UnrealNetwork.CallUnrealRPC(targetController, targetController, "FWDRPC_Call", "ClientSyncPetStarAura", pet, star)
                            end)
                        end
                    end
                end
            end
        end
    end
end

--- 解析指定仓库槽位的宠物档案（兼顾 PetDataStrct + _PetRuntimeMeta + ExpLevelUp 权威等级）
local function ResolveSlotPetContext(controller, petSlotIndex)
    local slotIdx = math.floor(tonumber(petSlotIndex) or 0)
    if slotIdx <= 0 then
        return nil, "无效的宠物槽位"
    end
    local structList = nil
    pcall(function() structList = controller.PetDataStrct end)
    if not structList then
        return nil, "宠物仓库未初始化"
    end
    local count = 0
    pcall(function() count = #structList end)
    if slotIdx > count then
        return nil, "宠物槽位越界"
    end
    local item = structList[slotIdx]
    if not item then
        return nil, "目标宠物不存在"
    end

    local petActor = item.PetActor
    local runtimeMeta = petActor and Phase2ArchiveHelper.GetPetRuntimeMeta(controller, petActor) or nil
    local isItemTable = (type(item) == "table")
    local petPath = (runtimeMeta and runtimeMeta.Path) or (isItemTable and item.PetPath) or item.Path
    local petKey = (runtimeMeta and runtimeMeta.PetKey) or (isItemTable and item.PetKey) or nil
    local itemUI3D = isItemTable and item.UI3D or nil
    if (not petKey or petKey == "") and petActor then
        pcall(function()
            if (not petPath or petPath == "") and type(petActor.PetPath) == "string" and petActor.PetPath ~= "" then
                petPath = petActor.PetPath
            end
            if type(petActor) == "table" and type(petActor.PetKey) == "string" and petActor.PetKey ~= "" then
                petKey = petActor.PetKey
            end
        end)
    end
    local cfg = PetMasterConfig.ResolvePetConfig(petPath, petKey, itemUI3D)
    if not cfg or not cfg.PetKey then
        return nil, "未能识别该宠物的配置标识"
    end

    local actorStar = SafeReadTableField(petActor, "StarLevel")
    local rawCurStar = (runtimeMeta and runtimeMeta.StarLevel) or (isItemTable and item.StarLevel) or actorStar
    local curStar = math.max(0, math.min(PetStarService.MAX_STAR, math.floor(tonumber(rawCurStar) or 0)))
    local rebirthLevel = math.max(0, math.floor(tonumber((runtimeMeta and runtimeMeta.RebirthLevel) or (isItemTable and item.RebirthLevel)) or 0))
    local level = math.max(1, math.floor(tonumber(item.Level) or 1))
    local okExp, ExpLevelUp = pcall(require, "Script.gamemode.ExpLevelUp")
    if okExp and ExpLevelUp and ExpLevelUp.GetAuthoritativeValues and petActor then
        local okAuth, authLv = pcall(ExpLevelUp.GetAuthoritativeValues, controller, nil, petActor)
        if okAuth and tonumber(authLv) then
            level = math.max(1, math.floor(tonumber(authLv)))
        end
    end

    return {
        slotIdx = slotIdx,
        item = item,
        petActor = petActor,
        cfg = cfg,
        petKey = cfg.PetKey,
        curStar = curStar,
        level = level,
        rebirthLevel = rebirthLevel,
        runtimeMeta = runtimeMeta,
    }, nil
end

--- 服务端处理：单宠星魂突破（1~5 星）
--- @param controller userdata|table
--- @param petSlotIndex number 1-based 仓库槽位序号
--- @param useUniversal boolean|nil 非UR宠缺专属时是否允许 1:1 用万能碎片补足（默认 true）
function PetStarService.HandlePetStarUp(controller, petSlotIndex, useUniversal)
    if not controller or not controller:HasAuthority() then
        return false, "not_authority"
    end
    local ready, readyReason = IsArchiveReadyAndUnblocked(controller)
    if not ready then
        SendTip(controller, "存档未就绪或已进入退出封口，请稍候重试")
        return false, readyReason
    end

    local ctx, resolveErr = ResolveSlotPetContext(controller, petSlotIndex)
    if not ctx then
        SendTip(controller, resolveErr)
        pcall(function()
            UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientNotifyStarUpResult", false, tostring(resolveErr), math.floor(tonumber(petSlotIndex) or 0), 0)
        end)
        return false, resolveErr
    end

    if ctx.curStar >= PetStarService.MAX_STAR then
        local msg = string.format("【%s】已达到最高星级 5 星", ctx.cfg.DisplayName)
        SendTip(controller, msg)
        pcall(function()
            UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientNotifyStarUpResult", false, msg, ctx.slotIdx, ctx.curStar)
        end)
        return false, "max_star"
    end

    local nextStar = ctx.curStar + 1
    local gateOk, gateReason = PetStarService.CheckStarGate({ level = ctx.level, rebirthLevel = ctx.rebirthLevel }, nextStar)
    if not gateOk then
        SendTip(controller, gateReason)
        pcall(function()
            UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientNotifyStarUpResult", false, gateReason, ctx.slotIdx, ctx.curStar)
        end)
        return false, "gate_blocked"
    end

    local state = Phase2ArchiveHelper.GetControllerState(controller)
    local haveExcl = Phase2ArchiveHelper.GetExclusiveShardCount(state, ctx.petKey)
    local haveUniv = state.SoulWallet and (tonumber(state.SoulWallet.UniversalSoulShard) or 0) or 0
    local allowUniv = (useUniversal ~= false)
    local plan = PetStarService.ComputeStarConsumePlan(ctx.cfg, ctx.curStar, haveExcl, haveUniv, allowUniv)
    if not plan.ok then
        local universalShortage = PetStarService.ComputeUniversalShortageForPlan(ctx.cfg, ctx.curStar, haveExcl, haveUniv, plan)
        SyncPhase2ToClient(controller)
        SendTip(controller, plan.reason)
        pcall(function()
            UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientNotifyStarUpResult", false, plan.reason, ctx.slotIdx, ctx.curStar, "insufficient_shards", universalShortage)
        end)
        return false, "insufficient_shards"
    end

    -- 原子扣除并更新星级，记录回滚快照，原子写盘失败则完整回滚
    local prevStar = ctx.curStar
    local prevUniv = haveUniv
    local prevExcl = haveExcl
    local prevDexRec = state.PetDexUnlocked and state.PetDexUnlocked.pets and state.PetDexUnlocked.pets[ctx.petKey]
    local prevDexMaxStar = prevDexRec and prevDexRec.maxStar or nil

    local okDeduct = true
    if plan.needExcl > 0 then
        okDeduct = Phase2ArchiveHelper.ConsumeExclusiveShard(state, ctx.petKey, plan.needExcl)
    end
    if okDeduct and plan.needUniv > 0 then
        okDeduct = Phase2ArchiveHelper.ConsumeUniversalShard(state, plan.needUniv)
    end
    if not okDeduct then
        state.SoulWallet.UniversalSoulShard = prevUniv
        if prevExcl > 0 then
            state.SoulWallet.PetExclusiveShards[ctx.petKey] = prevExcl
        else
            state.SoulWallet.PetExclusiveShards[ctx.petKey] = nil
        end
        SendTip(controller, "碎片扣除失败，请重试")
        return false, "deduct_failed"
    end

    SafeWriteTableField(ctx.item, "StarLevel", nextStar)
    if ctx.petActor then
        if type(ctx.petActor) == "table" then
            ctx.petActor.StarLevel = nextStar
        end
        Phase2ArchiveHelper.SetPetRuntimeMeta(controller, ctx.petActor, {
            PetKey = ctx.petKey,
            StarLevel = nextStar,
            RebirthLevel = ctx.rebirthLevel,
        })
    end

    local okDex, PetDexService = pcall(require, "Script.Common.Service.PetDexService")
    if okDex and PetDexService and PetDexService.OnPetStarChanged then
        PetDexService.OnPetStarChanged(controller, ctx.petKey, nextStar, {
            persist = false,
            skipCharmRefresh = true,
            skipSync = true,
        })
    else
        local okWheel, PetWheelService = pcall(require, "Script.Common.PetWheelService")
        if okWheel and PetWheelService and PetWheelService.RecordDexUnlock then
            PetWheelService.RecordDexUnlock(state, ctx.petKey, nextStar, ctx.rebirthLevel)
        end
    end

    -- 同步写盘
    local saved = false
    local okExit, ControllerExitGame = pcall(require, "Script.gamemode.ControllerExitGame")
    if okExit and ControllerExitGame and ControllerExitGame.UpdatePlayerArchive then
        saved = ControllerExitGame.UpdatePlayerArchive(controller, "PetStarUp_" .. tostring(ctx.petKey) .. "_" .. tostring(nextStar), function(latestData)
            Phase2ArchiveHelper.MergeIntoArchive(latestData, controller)
            if type(latestData.PetData) == "table" and type(latestData.PetData[ctx.slotIdx]) == "table" then
                latestData.PetData[ctx.slotIdx].StarLevel = nextStar
                latestData.PetData[ctx.slotIdx].PetKey = ctx.petKey
            end
            -- 新宠可能还没有退出快照中的槽位，五星称号随本次突破一起提交。
            if nextStar == PetStarService.MAX_STAR then
                return require("Script.Common.Utils.TitleSystem").StagePermanentUnlock(latestData, "Star_Max1")
            end
            return true
        end, true) == true
    end

    if not saved then
        -- 写盘失败完整回滚内存碎片、星级与图鉴记录
        state.SoulWallet.UniversalSoulShard = prevUniv
        if prevExcl > 0 then
            state.SoulWallet.PetExclusiveShards[ctx.petKey] = prevExcl
        else
            state.SoulWallet.PetExclusiveShards[ctx.petKey] = nil
        end
        SafeWriteTableField(ctx.item, "StarLevel", prevStar)
        if ctx.petActor then
            if type(ctx.petActor) == "table" then
                ctx.petActor.StarLevel = prevStar
            end
            Phase2ArchiveHelper.SetPetRuntimeMeta(controller, ctx.petActor, {
                PetKey = ctx.petKey,
                StarLevel = prevStar,
                RebirthLevel = ctx.rebirthLevel,
            })
        end
        local pets = state.PetDexUnlocked and state.PetDexUnlocked.pets
        if pets then
            pets[ctx.petKey] = prevDexRec
            if prevDexRec then prevDexRec.maxStar = prevDexMaxStar end
        end
        local errMsg = "星魂突破存档落盘失败，已回退消耗，请稍后重试"
        SendTip(controller, errMsg)
        pcall(function()
            UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientNotifyStarUpResult", false, errMsg, ctx.slotIdx, prevStar)
        end)
        return false, "save_failed"
    end

    pcall(function() require("Script.Common.Utils.TitleSystem").CheckAchievements(controller,"star",nextStar) end)
    pcall(function() require("Script.Common.Utils.TaskCenterServer").RecordEvent(controller,"starUp",1) end)
    -- 刷新全队打工倍率（让 2 星 -0.2s / 3 星 +0.3x / 5 星全队 15% 共鸣即时生效）与魅力/CP/排行榜/图鉴
    pcall(function()
        local structList = controller.PetDataStrct
        if structList then
            for i = 1, #structList do
                local pet = structList[i] and structList[i].PetActor or nil
                if pet then
                    if PetProgressionCalc.SyncPetStatusMaxAttributes then
                        PetProgressionCalc.SyncPetStatusMaxAttributes(controller, pet)
                    end
                    if pet.CalculateWorkRates then
                        pet:CalculateWorkRates()
                    end
                end
            end
        end
    end)
    pcall(function()
        if controller.RefreshTotalCharmValue then
            controller:RefreshTotalCharmValue()
        end
    end)
    if ctx.petActor then
        PetStarService.BroadcastStarAura(ctx.petActor, nextStar)
    end
    if okDex and PetDexService and PetDexService.SyncToClient then
        pcall(PetDexService.SyncToClient, controller)
    end
    SyncPhase2ToClient(controller)

    local okMsg = string.format("【%s】成功突破至 ★%d 星！%s", ctx.cfg.DisplayName, nextStar, PetStarService.STAR_UNLOCK_DESCS[nextStar] or "")
    SendTip(controller, okMsg)
    pcall(function()
        UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientNotifyStarUpResult", true, okMsg, ctx.slotIdx, nextStar)
    end)
    ugcprint("【PetStarService+HandlePetStarUp】出口: PetKey=" .. tostring(ctx.petKey) .. ", Slot=" .. tostring(ctx.slotIdx) .. ", NewStar=" .. tostring(nextStar))
    return true, "ok"
end

--- 服务端处理：万能星魂碎片 2.5:1 兑换已拥有 UR 专属碎片（5 万能 → 2 专属）
--- @param controller userdata|table
--- @param urPetKey string 如 "UR_01" / "UR_02"
--- @param groupCount number 兑换组数（1 组 = 5 万能 → 2 专属）
function PetStarService.HandleConvertUniversalToURShard(controller, urPetKey, groupCount)
    if not controller or not controller:HasAuthority() then
        return false, "not_authority"
    end
    local ready, readyReason = IsArchiveReadyAndUnblocked(controller)
    if not ready then
        SendTip(controller, "存档未就绪或已进入退出封口，请稍候重试")
        return false, readyReason
    end

    local key = tostring(urPetKey or "")
    local cfg = PetMasterConfig.GetByPetKey(key)
    if not cfg or cfg.RarityGroup ~= "UR" then
        local msg = "仅支持兑换 UR 档次宠物的专属碎片"
        SendTip(controller, msg)
        pcall(function()
            UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientNotifyURShardConverted", false, msg, key, 0)
        end)
        return false, "not_ur"
    end

    local groups = math.floor(tonumber(groupCount) or 0)
    if groups < 1 or groups > PetStarService.MAX_EXCHANGE_GROUPS_PER_REQ then
        local msg = "兑换组数无效（单次 1~1000 组）"
        SendTip(controller, msg)
        pcall(function()
            UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientNotifyURShardConverted", false, msg, key, 0)
        end)
        return false, "invalid_count"
    end

    local PetWheelService = require("Script.Common.PetWheelService")
    local ownedSet = PetWheelService.CollectOwnedPetKeys(controller)
    if not ownedSet[key] then
        local msg = string.format("尚未拥有 UR【%s】，解锁拥有后方可开启 5:2 兑换", cfg.DisplayName)
        SendTip(controller, msg)
        pcall(function()
            UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientNotifyURShardConverted", false, msg, key, 0)
        end)
        return false, "ur_not_owned"
    end

    local state = Phase2ArchiveHelper.GetControllerState(controller)
    local needUniv = groups * PetStarService.UR_EXCHANGE_UNIVERSAL_PER_UNIT
    local gainExcl = groups * PetStarService.UR_EXCHANGE_EXCLUSIVE_PER_UNIT
    local haveUniv = state.SoulWallet and (tonumber(state.SoulWallet.UniversalSoulShard) or 0) or 0
    if haveUniv < needUniv then
        local universalShortage = math.max(0, needUniv - haveUniv)
        local msg = string.format("万能星魂碎片不足（需要 %d，当前 %d）", needUniv, haveUniv)
        SyncPhase2ToClient(controller)
        SendTip(controller, msg)
        pcall(function()
            UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientNotifyURShardConverted", false, msg, key, 0, "insufficient_universal", universalShortage)
        end)
        return false, "insufficient_universal"
    end

    local prevUniv = haveUniv
    local prevExcl = Phase2ArchiveHelper.GetExclusiveShardCount(state, key)
    Phase2ArchiveHelper.ConsumeUniversalShard(state, needUniv)
    Phase2ArchiveHelper.AddExclusiveShard(state, key, gainExcl)

    local saved = false
    local okExit, ControllerExitGame = pcall(require, "Script.gamemode.ControllerExitGame")
    if okExit and ControllerExitGame and ControllerExitGame.UpdatePlayerArchive then
        saved = ControllerExitGame.UpdatePlayerArchive(controller, "URShardConvert_" .. key, function(latestData)
            Phase2ArchiveHelper.MergeIntoArchive(latestData, controller)
            return true
        end, true) == true
    end

    if not saved then
        state.SoulWallet.UniversalSoulShard = prevUniv
        if prevExcl > 0 then
            state.SoulWallet.PetExclusiveShards[key] = prevExcl
        else
            state.SoulWallet.PetExclusiveShards[key] = nil
        end
        local errMsg = "UR碎片兑换落盘失败，已退回万能碎片，请重试"
        SendTip(controller, errMsg)
        pcall(function()
            UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientNotifyURShardConverted", false, errMsg, key, 0)
        end)
        return false, "save_failed"
    end

    SyncPhase2ToClient(controller)
    local okMsg = string.format("兑换成功：消耗 %d 万能碎片 → 获得【%s】专属碎片 ×%d", needUniv, cfg.DisplayName, gainExcl)
    SendTip(controller, okMsg)
    pcall(function()
        UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientNotifyURShardConverted", true, okMsg, key, gainExcl)
    end)
    ugcprint("【PetStarService+HandleConvertUniversalToURShard】出口: UR=" .. key .. ", ConsumedUniv=" .. tostring(needUniv) .. ", GainedExcl=" .. tostring(gainExcl))
    return true, "ok"
end

return PetStarService
