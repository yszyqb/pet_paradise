local CareZoneSkillHelper = {}

CareZoneSkillHelper.CARE_TYPES = {
    Feed = "Feed",
    Clean = "Clean",
    Interact = "Interact",
}

CareZoneSkillHelper.CARE_TYPE_ORDER = {
    CareZoneSkillHelper.CARE_TYPES.Feed,
    CareZoneSkillHelper.CARE_TYPES.Clean,
    CareZoneSkillHelper.CARE_TYPES.Interact,
}

CareZoneSkillHelper.EQUIP_SLOT = "Item.Equipment.Accessory"

-- 存储原始相对路径，使用时再通过 GetUGCResourcesFullPath 解析完整路径
local CARE_CONFIGS = {
    Feed = {
        basicSkillPath = "Asset/Blueprint/Prefabs/Skills/Feed.Feed_C",
        advancedSkillPath = "Asset/Blueprint/Prefabs/Skills/Advanced/Feed.Feed_C",
        advancedItemId = 8310052,
    },
    Clean = {
        basicSkillPath = "Asset/Blueprint/Prefabs/Skills/Clean.Clean_C",
        advancedSkillPath = "Asset/Blueprint/Prefabs/Skills/Advanced/Clean.Clean_C",
        advancedItemId = 8310053,
    },
    Interact = {
        basicSkillPath = "Asset/Blueprint/Prefabs/Skills/Interact.Interact_C",
        advancedSkillPath = "Asset/Blueprint/Prefabs/Skills/Advanced/Interact.Interact_C",
        advancedItemId = 8310054,
    },
}

local function TryCall(callback)
    local ok, result = pcall(callback)
    if ok then
        return result
    end

    return nil
end

local function NormalizePlayerPawn(candidate)
    if not candidate then
        return nil
    end

    local playerPawn = TryCall(function()
        return UGCGameSystem.GetPlayerPawnByPlayerController(candidate)
    end)
    if playerPawn then
        return playerPawn
    end

    playerPawn = TryCall(function()
        return UGCPlayerControllerSystem.GetPlayerCharacter(candidate)
    end)
    if playerPawn then
        return playerPawn
    end

    return candidate
end

function CareZoneSkillHelper.GetCareConfig(careType)
    return CARE_CONFIGS[careType]
end

function CareZoneSkillHelper.GetCareSkillPath(careType, isAdvanced)
    local config = CARE_CONFIGS[careType]
    if not config then
        return nil
    end

    local rawPath
    if isAdvanced then
        rawPath = config.advancedSkillPath
    else
        rawPath = config.basicSkillPath
    end

    if not rawPath then
        return nil
    end

    return UGCGameSystem.GetUGCResourcesFullPath(rawPath)
end

function CareZoneSkillHelper.GetAdvancedCareItemId(careType)
    local config = CARE_CONFIGS[careType]
    if not config then
        return nil
    end

    return config.advancedItemId
end

function CareZoneSkillHelper.GetCareTypeByAdvancedItemId(itemId)
    local normalizedItemId = tonumber(itemId)
    if not normalizedItemId then
        return nil
    end

    for careType, config in pairs(CARE_CONFIGS) do
        if config.advancedItemId == normalizedItemId then
            return careType
        end
    end

    return nil
end

function CareZoneSkillHelper.ResolveCurrentActiveCareZone(controllerState)
    if not controllerState then
        return nil
    end

    local activeCounts = controllerState.ActiveCareZoneCounts or {}
    local lastEnteredCareZone = controllerState.LastEnteredCareZone
    local careZoneEnterSerials = controllerState.CareZoneEnterSerials or {}

    if lastEnteredCareZone and (activeCounts[lastEnteredCareZone] or 0) > 0 then
        return lastEnteredCareZone
    end

    local newestCareType = nil
    local newestSerial = nil
    for _, careType in ipairs(CareZoneSkillHelper.CARE_TYPE_ORDER) do
        if (activeCounts[careType] or 0) > 0 then
            local enterSerial = tonumber(careZoneEnterSerials[careType]) or 0
            if newestSerial == nil or enterSerial > newestSerial then
                newestCareType = careType
                newestSerial = enterSerial
            end
        end
    end

    if newestCareType then
        return newestCareType
    end

    for _, careType in ipairs(CareZoneSkillHelper.CARE_TYPE_ORDER) do
        if (activeCounts[careType] or 0) > 0 then
            return careType
        end
    end

    return nil
end

function CareZoneSkillHelper.ClearSkillInstance(ownerPawn, skillInstance)
    if not ownerPawn or not skillInstance then
        return
    end

    pcall(function()
        UGCPersistEffectSystem.RemoveSkillInstance(ownerPawn, skillInstance)
    end)
end

function CareZoneSkillHelper.ResolvePlayerContextByActor(otherActor, actionName)
    if not otherActor then
        return nil
    end

    local playerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(otherActor)
    if not playerController then
        if actionName then
            ugcprint(string.format("[%s] player resolve failed actor=%s", actionName, tostring(otherActor)))
        end
        return nil
    end

    local playerPawn = NormalizePlayerPawn(playerController)
    local uid = UGCGameSystem.GetUIDByPlayerController(playerController)
    if not playerPawn or not uid or uid <= 0 then
        if actionName then
            --[[ output log disabled ]]

        end
        return nil
    end

    return playerController, playerPawn, uid
end

function CareZoneSkillHelper.ResolvePlayerControllerFromBackpackOwner(ownerCandidate)
    if not ownerCandidate then
        return nil
    end

    local playerPawn = NormalizePlayerPawn(ownerCandidate)
    if not playerPawn then
        return nil
    end

    local playerController = TryCall(function()
        return UGCGameSystem.GetPlayerControllerByPlayerPawn(playerPawn)
    end)
    if playerController then
        return playerController, playerPawn
    end

    local normalizedPawn = TryCall(function()
        return UGCGameSystem.GetPlayerPawnByPlayerController(ownerCandidate)
    end)
    if normalizedPawn then
        return ownerCandidate, normalizedPawn
    end

    return nil
end

function CareZoneSkillHelper.ResolveItemOwnerController(itemHandle)
    if not itemHandle then
        return nil
    end

    local backpackComponent = TryCall(function()
        return UGCItemSystemV2.GetOwnBackpackComponent(itemHandle)
    end)
    if not backpackComponent then
        return nil
    end

    local owner = TryCall(function()
        return backpackComponent:GetOwner()
    end)
    if not owner then
        return nil
    end

    return CareZoneSkillHelper.ResolvePlayerControllerFromBackpackOwner(owner)
end

function CareZoneSkillHelper.TryGetEquippedItemIdBySlot(playerPawn, slotName)
    if not playerPawn or not slotName or slotName == "" then
        return nil
    end

    local candidateCalls = {
        function()
            return UGCBackpackSystemV2.GetItemDefineIDBySlot(playerPawn, slotName)
        end,
        function()
            return UGCBackpackSystemV2.GetItemDefineIDBySlotV2(playerPawn, slotName)
        end,
        function()
            return UGCBackpackSystemV2.GetEquipItemDefineIDBySlot(playerPawn, slotName)
        end,
        function()
            return UGCBackpackSystemV2.GetEquipItemDefineIDBySlotV2(playerPawn, slotName)
        end,
        function()
            return UGCBackpackSystemV2.GetSlotItemDefineID(playerPawn, slotName)
        end,
        function()
            return UGCBackpackSystemV2.GetSlotItemDefineIDV2(playerPawn, slotName)
        end,
        function()
            return UGCBackpackSystemV2.GetAttachedItemDefineIDBySlot(playerPawn, slotName)
        end,
        function()
            return UGCBackpackSystemV2.GetAttachedItemDefineIDBySlotV2(playerPawn, slotName)
        end,
    }

    for _, candidateCall in ipairs(candidateCalls) do
        local itemId = TryCall(candidateCall)
        if itemId and tonumber(itemId) and tonumber(itemId) > 0 then
            return tonumber(itemId)
        end
    end

    return nil
end

function CareZoneSkillHelper.TryGetEquippedAdvancedCareType(playerPawn)
    local equippedItemId = CareZoneSkillHelper.TryGetEquippedItemIdBySlot(playerPawn, CareZoneSkillHelper.EQUIP_SLOT)
    if not equippedItemId then
        return nil, nil
    end

    return CareZoneSkillHelper.GetCareTypeByAdvancedItemId(equippedItemId), equippedItemId
end

--[[
    区域持续性采样（替代 Begin/EndOverlap 事件驱动）。
    - 采样用 EntityType 盒查询，位置/半尺寸/旋转直接取区域碰撞盒组件，不依赖 Actor 原点。
    - 采样接口异常返回 nil，与“成功但空集合”区分，调用方应在下一轮重试而不是结算离开。
]]

CareZoneSkillHelper.ZONE_SAMPLE_INTERVAL = 0.1
CareZoneSkillHelper.PLAYER_ENTITY_TYPE = "EntityType.Player"

--- 解析区域采样使用的碰撞盒组件：优先 CollisionComponent，其次 Box。
---@param owner AActor 区域实例
---@return UBoxComponent|nil 碰撞盒组件，缺失时返回 nil
function CareZoneSkillHelper.ResolveZoneSampleBox(owner)
    if not owner then
        return nil
    end

    local box = owner.CollisionComponent
    if not box then
        box = owner.Box
    end

    return box
end

--- 查询盒范围内全部玩家实体。
---@param owner AActor 区域实例（同时作为世界上下文）
---@return table|nil 玩家 Actor 数组；接口暂不可用时返回 nil（与空集合区分）
function CareZoneSkillHelper.QueryPlayersInZone(owner)
    local box = CareZoneSkillHelper.ResolveZoneSampleBox(owner)
    if not box then
        return nil
    end

    local ok, actors = pcall(function()
        return UGCEntityTypeSystem.OverlapBoxByEntityType(
            owner,
            CareZoneSkillHelper.PLAYER_ENTITY_TYPE,
            box:K2_GetComponentLocation(),
            box:GetScaledBoxExtent(),
            box:K2_GetComponentRotation()
        )
    end)
    if not ok or actors == nil then
        return nil
    end

    return actors
end

--- 启动 0.1 秒循环采样定时器。
---@param owner AActor 区域实例
---@param tick function 采样回调
---@return number|userdata|nil 定时器句柄
function CareZoneSkillHelper.StartZoneSampler(owner, tick)
    if not owner or not tick then
        return nil
    end

    return UGCGameSystem.SetTimer(owner, tick, CareZoneSkillHelper.ZONE_SAMPLE_INTERVAL, true)
end

--- 停止采样定时器。
---@param owner AActor 区域实例
---@param timerHandle number|userdata|nil 定时器句柄
function CareZoneSkillHelper.StopZoneSampler(owner, timerHandle)
    if not owner or not timerHandle then
        return
    end

    pcall(function()
        UGCGameSystem.ClearTimer(owner, timerHandle)
    end)
end

--- 创建每实例的服务端成员表（uid -> {Pc, Pawn, LastSeen}），复用代数判断本轮命中。
---@return table 成员状态表
function CareZoneSkillHelper.NewZoneMembership()
    return {
        Members = {},
        Generation = 0,
        Stale = {},
    }
end

--- 按本轮命中集合同步成员进出，只在成员变化时回调。
---@param membership table 成员状态表
---@param actors table 本轮命中的玩家 Actor 数组
---@param handlers table 形如 { Enter = fn(pc, pawn, uid), Exit = fn(pc, pawn, uid), Refresh = fn(pc, pawn, uid) }
function CareZoneSkillHelper.SyncZoneMembers(membership, actors, handlers)
    if not membership or not actors then
        return
    end

    local members = membership.Members
    membership.Generation = membership.Generation + 1
    local generation = membership.Generation
    local enterHandler = handlers and handlers.Enter
    local exitHandler = handlers and handlers.Exit
    local refreshHandler = handlers and handlers.Refresh

    for index = 1, #actors do
        local actor = actors[index]
        if actor then
            local playerController, playerPawn, uid = CareZoneSkillHelper.ResolvePlayerContextByActor(actor, nil)
            if playerController and playerPawn and playerPawn == actor and uid and uid > 0 then
                local member = members[uid]
                if not member then
                    member = { Pc = playerController, Pawn = playerPawn, LastSeen = generation }
                    members[uid] = member
                    if enterHandler then
                        enterHandler(member.Pc, member.Pawn, uid)
                    end
                elseif member.Pc ~= playerController then
                    -- 同 uid 换了新 PC：先结清旧引用，再按新 PC 重新进入
                    if exitHandler then
                        exitHandler(member.Pc, member.Pawn, uid)
                    end
                    member.Pc = playerController
                    member.Pawn = playerPawn
                    member.LastSeen = generation
                    if enterHandler then
                        enterHandler(member.Pc, member.Pawn, uid)
                    end
                else
                    -- 同 PC 重生或 Pawn 变更：仍在盒内，不重复计数，只刷新一次护理技能
                    local pawnChanged = member.Pawn ~= playerPawn
                    member.Pawn = playerPawn
                    member.LastSeen = generation
                    if pawnChanged and refreshHandler then
                        refreshHandler(member.Pc, member.Pawn, uid)
                    end
                end
            else
                -- 身份解析暂缺：命中 Actor 就是已跟踪 Pawn 时只保活，避免误判离开
                for _, member in pairs(members) do
                    if member.Pawn == actor then
                        member.LastSeen = generation
                        break
                    end
                end
            end
        end
    end

    local stale = membership.Stale
    for uid, member in pairs(members) do
        if member.LastSeen ~= generation then
            stale[#stale + 1] = uid
        end
    end
    for index = 1, #stale do
        local uid = stale[index]
        local member = members[uid]
        if member then
            members[uid] = nil
            if exitHandler then
                exitHandler(member.Pc, member.Pawn, uid)
            end
        end
        stale[index] = nil
    end
end

--- 清空成员并逐个结清（EndPlay / 重复销毁幂等）。
---@param membership table|nil 成员状态表
---@param exitHandler function|nil 形如 fn(pc, pawn, uid)
function CareZoneSkillHelper.ClearZoneMembers(membership, exitHandler)
    if not membership then
        return
    end

    local members = membership.Members
    for uid, member in pairs(members) do
        members[uid] = nil
        if exitHandler then
            exitHandler(member.Pc, member.Pawn, uid)
        end
    end
    membership.Generation = 0
    local stale = membership.Stale
    for index = 1, #stale do
        stale[index] = nil
    end
end

--- 打工区展示分组按 PC 引用计数：同一 PC 同组多盒只在 0→1 通知显示。
---@param playerController AActor 目标玩家控制器
---@param groupId number|string 工作组 ID
---@param notify function|nil fn(pc, groupId, visible)
function CareZoneSkillHelper.AcquireWorkGroupVisibility(playerController, groupId, notify)
    if not playerController or groupId == nil then
        return
    end

    local counts = playerController.WorkDistrictGroupRefCounts
    if not counts then
        counts = {}
        playerController.WorkDistrictGroupRefCounts = counts
    end

    local count = counts[groupId] or 0
    counts[groupId] = count + 1
    if count == 0 and notify then
        notify(playerController, groupId, true)
    end
end

--- 打工区展示分组按 PC 引用计数：同组最后一个盒退出（1→0）才通知隐藏。
---@param playerController AActor 目标玩家控制器
---@param groupId number|string 工作组 ID
---@param notify function|nil fn(pc, groupId, visible)
function CareZoneSkillHelper.ReleaseWorkGroupVisibility(playerController, groupId, notify)
    if not playerController or groupId == nil then
        return
    end

    local counts = playerController.WorkDistrictGroupRefCounts
    if not counts then
        return
    end

    local count = counts[groupId] or 0
    if count <= 0 then
        return
    end

    count = count - 1
    counts[groupId] = count
    if count == 0 and notify then
        notify(playerController, groupId, false)
    end
end

return CareZoneSkillHelper
