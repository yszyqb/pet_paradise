--- 游乐设施 - 宠物选择管理器
--- 管理各游乐设施需要选宠才能启动的逻辑，以及宠物在设施上的附着/分离
local RidePetSelector = {}

-- 配置：哪些设施需要选宠
local RIDE_CONFIG = {
    FerrisWheel    = true,   -- 摩天轮
    Carousel       = true,   -- 木马
    DropTower      = true,   -- 跳楼机
}

-- 各设施对应的启动RPC名称
local START_RPCS = {
    FerrisWheel = "ServerRPC_StartMotianlun",
    Carousel    = "ServerRPC_StartMuma",
    DropTower   = "ServerRPC_StartTiaolouji",
}

-- 各设施对应的加入RPC名称（设施运行中，后续玩家加入）
local JOIN_RPCS = {
    FerrisWheel = "ServerRPC_JoinMotianlun",
    Carousel    = "ServerRPC_JoinMuma",
    DropTower   = "ServerRPC_JoinTiaolouji",
}

-- 各设施对应的关闭UI路径
local CLOSE_UI_PATHS = {
    FerrisWheel = "Asset/UI/PlayUI/PlayCloseUI.PlayCloseUI_C",
    Carousel    = "Asset/UI/PlayUI/MumaCloseUI.MumaCloseUI_C",
    DropTower   = "Asset/UI/PlayUI/TiaoloujiCloseUI.TiaoloujiCloseUI_C",
}

-- 各设施停止时宠物传送位置
local DISMOUNT_LOCATIONS = {
    FerrisWheel = { X = 17629.437500, Y = 36343.656250, Z = 913.724670 },
    Carousel    = { X = 20397.583984, Y = 39523.171875, Z = 362.178345 },
    DropTower   = { X = 23774.357422, Y = 38427.203125, Z = 278.586853 },
}

-- 各设施CloseUI上存Actor引用的字段名
local RIDE_ACTOR_FIELDS = {
    FerrisWheel = "MotianlunActor",
    Carousel    = "MumaActor",
    DropTower   = "TiaoloujiActor",
}

----------------------------------------------------------------------
-- 公共接口
----------------------------------------------------------------------

--- 判断某个设施是否需要选宠
function RidePetSelector.RequiresPetSelection(rideType)
    return RIDE_CONFIG[rideType] == true
end

------- 获取设施对应的启动RPC名称
function RidePetSelector.GetStartRPC(rideType)
    return START_RPCS[rideType]
end

---- 获取设施对应的加入RPC名称（设施运行中）
function RidePetSelector.GetJoinRPC(rideType)
    return JOIN_RPCS[rideType]
end

--- 获取设施对应的关闭UI路径
function RidePetSelector.GetCloseUIPath(rideType)
    return CLOSE_UI_PATHS[rideType]
end

--- 获取设施停止时宠物传送位置
function RidePetSelector.GetDismountLocation(rideType)
    return DISMOUNT_LOCATIONS[rideType]
end

--- 获取设施CloseUI上存Actor引用的字段名
function RidePetSelector.GetRideActorField(rideType)
    return RIDE_ACTOR_FIELDS[rideType]
end

--- 打开宠物选择 UI（客户端调用）
function RidePetSelector.OpenPetChoiceUI()
    if _G._RidePetChoiceWidget then
        --[[ output log disabled ]]
        return _G._RidePetChoiceWidget
    end

    local PC = UGCGameSystem.GetLocalPlayerController()
    if not PC then
        --[[ output log disabled ]]
        return nil
    end

    local FullPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/AreaPetChoice.AreaPetChoice_C')
    if not FullPath then
        --[[ output log disabled ]]
        return nil
    end

    local UIClass = UGCObjectUtility.LoadClass(FullPath)
    if not UIClass then
        --[[ output log disabled ]]
        return nil
    end

    local Widget = UserWidget.NewWidgetObjectBP(PC, UIClass)
    if Widget then
        Widget:AddToViewport(1001)
        _G._RidePetChoiceWidget = Widget
        --[[ output log disabled ]]
        UGCGameSystem.SetMouseCursorShowState(true)
    end
    return Widget
end

--- 选宠 UI 当前是否已经展示（客户端调用）
--- 供触发盒 Phase 监控判断，避免同一帧内重复创建/销毁选宠面板
--- @return boolean true=已在视口
function RidePetSelector.IsPetChoiceUIOpen()
    return _G._RidePetChoiceWidget ~= nil
end

--- 关闭宠物选择 UI（客户端调用）
function RidePetSelector.ClosePetChoiceUI()
    local Widget = _G._RidePetChoiceWidget
    pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("AreaPetChoice") end)
    if Widget then
        UGCGameSystem.SetMouseCursorShowState(false)
        UGCWidgetManagerSystem.HideWidget(Widget)
        UGCWidgetManagerSystem.DestroyWidget(Widget)
        _G._RidePetChoiceWidget = nil
        --[[ output log disabled ]]
    end
end

--- 获取已选宠物 Actor（服务端）
---@param PC any 玩家控制器
---@param requireFollow boolean|nil 是否只允许 Behavior=1 的跟随宠物
function RidePetSelector.GetSelectedPetActor(PC, requireFollow)
    if not PC then
        PC = UGCGameSystem.GetLocalPlayerController()
    end
    if not PC then
        --[[ output log disabled ]]
        return nil
    end
    local pet = PC._currentPetActor
    local behavior = pet and tonumber(UGCAttributeSystem.GetGameAttributeValue(pet, "Behavior")) or 0
    local isWorking = pet and pet.IsWorking == true
    --[[ output log disabled ]]

    -- 娱乐区明确选中宠物时允许接管打工宠物：先结束打工，再转为跟随。
    if requireFollow == true and (behavior == 3 or isWorking) then
        local stopOk, stopError = pcall(function()
            UGCAttributeSystem.SetGameAttributeValue(pet, "Behavior", 2)
            UGCAttributeSystem.SetGameAttributeValue(pet, "WorkCount", 0)
            UGCAttributeSystem.SetGameAttributeValue(pet, "WorkYou", 0)
            if pet.EndWork then
                pet:EndWork()
            end
            if PC.ClearCurrentWorkingPet then
                PC:ClearCurrentWorkingPet(pet)
            end
        end)
        ugcprint(string.format("[RidePetSelector] 娱乐区接管打工宠物并结束打工: pet=%s, stopOk=%s, error=%s",
            tostring(pet), tostring(stopOk), tostring(stopError)))
        if not stopOk then
            return nil
        end
        behavior = tonumber(UGCAttributeSystem.GetGameAttributeValue(pet, "Behavior")) or 0
        isWorking = pet.IsWorking == true
    end
    -- 选宠UI允许从仓库选择宠物，进入游乐设施时将其放出并转为跟随。
    if requireFollow == true and behavior == 2 and not isWorking then
        local promoteOk, promoteError = pcall(function()
            UGCAttributeSystem.SetGameAttributeValue(pet, "Behavior", 1)
        end)
        ugcprint(string.format("[RidePetSelector] 已将仓库宠物转为跟随以便乘坐: pet=%s, promoteOk=%s, error=%s",
            tostring(pet), tostring(promoteOk), tostring(promoteError)))
        if promoteOk then
            behavior = 1
        end
    end
    if requireFollow == true and (behavior ~= 1 or isWorking) then
        --[[ output log disabled ]]
        return nil
    end
    return pet
end

--- 获取已选宠物索引
function RidePetSelector.GetSelectedPetIndex()
    return _G._RideSelectedPet
end

--- 清除已选宠物标记
function RidePetSelector.ClearSelection()
    _G._RideSelectedPet = nil
end

----------------------------------------------------------------------
-- 宠物附着与分离
----------------------------------------------------------------------

--- 将已选宠物附着到玩家身上（通用）
--- 宠物附着在玩家身上，跟随玩家旋转和移动
---@param petActor any
---@param playerPawn any
---@param forwardOffset number|nil 玩家前方偏移量（默认100）
function RidePetSelector.AttachPetToPlayer(petActor, playerPawn, forwardOffset)
    if not petActor or not playerPawn then
        --[[ output log disabled ]]
        return false
    end

    local offset = forwardOffset or 100

    local ok, err = pcall(function()
        petActor:K2_DetachFromActor(1, 1, 1)
        petActor:SetActorEnableCollision(false)
        petActor:SetReplicateMovement(false)

        -- 附着到玩家，宠物在玩家正前方 offset 单位（本地坐标 +Y 为前）
        petActor:K2_AttachToActor(playerPawn, nil, 2, 2, 1, true)
        petActor:K2_SetActorRelativeLocation({ X = 0, Y = offset, Z = 0 }, false, nil, true)
        petActor:K2_SetActorRelativeRotation({ Pitch = 0, Yaw = 0, Roll = 0 }, false, nil, true)

        --[[ output log disabled ]]

    end)

    if not ok then
        ugcprint("[RidePetSelector] 附着宠物失败: " .. tostring(err))
        return false
    end
    return true
end

--- 玩家下车后把 Actor 缩放还原为标准体型。
--- 背景：木马/摩天轮的玩家吸附用的是 KeepRelative 缩放（ScaleRule=0），
--- 分离走 KeepWorld → 会把父级（木马/轿厢）的缩放写进 Pawn 的 ActorScale3D；
--- 下一次吸附再乘一次父级缩放，表现为「人物模型随游玩次数越来越大」。
--- 这里在每次下车统一归位，既保证还原，也能治愈历史上已经被放大的角色。
--- @param pawn any 玩家 Pawn
--- @return boolean 是否完成还原
function RidePetSelector.RestorePawnScale(pawn)
    if not pawn then
        return false
    end
    local beforeScale = nil -- 还原前的 Actor 缩放（仅日志）
    local ok, err = pcall(function()
        beforeScale = pawn:GetActorScale3D()
        pawn:SetActorScale3D({ X = 1, Y = 1, Z = 1 })
    end)
    if not ok then
        -- 方法接口不可用时退回属性赋值
        local propOk, propErr = pcall(function()
            pawn.ActorScale3D = { X = 1, Y = 1, Z = 1 }
        end)
        if not propOk then
            ugcprint("【RidePetSelector+RestorePawnScale】错误: 玩家缩放还原失败, error=" .. tostring(err) .. ", propError=" .. tostring(propErr))
            return false
        end
    end
    local afterX = 1 -- 还原后的 X 缩放
    pcall(function()
        local after = pawn:GetActorScale3D()
        if after and after.X then
            afterX = after.X
        end
    end)
    ugcprint("【RidePetSelector+RestorePawnScale】数据: before=" .. tostring(beforeScale and beforeScale.X) .. ", after=" .. tostring(afterX))
    return true
end

--- 宠物下车后按体型权威值还原 Actor 缩放。
--- 宠物体型由 Pet:ApplyPetScale 写入 LastFinalScale，吸附期间不允许被父级缩放污染。
--- @param petActor any 宠物 Actor
--- @return boolean 是否完成还原
function RidePetSelector.RestorePetScale(petActor)
    if not petActor then
        return false
    end
    local finalScale = tonumber(petActor.LastFinalScale) -- 宠物体型权威缩放值
    if not finalScale or finalScale <= 0 then
        return false
    end
    local ok, err = pcall(function()
        petActor:SetActorScale3D({ X = finalScale, Y = finalScale, Z = finalScale })
    end)
    if not ok then
        -- 方法接口不可用时退回属性赋值
        local propOk, propErr = pcall(function()
            petActor.ActorScale3D = { X = finalScale, Y = finalScale, Z = finalScale }
        end)
        if not propOk then
            ugcprint("【RidePetSelector+RestorePetScale】错误: 宠物缩放还原失败, error=" .. tostring(err) .. ", propError=" .. tostring(propErr))
            return false
        end
    end
    ugcprint("【RidePetSelector+RestorePetScale】数据: finalScale=" .. tostring(finalScale))
    return true
end

--- 从设施上分离宠物
function RidePetSelector.DetachPet(petActor)
    if not petActor then
        --[[ output log disabled ]]
        return false
    end

    -- 骑乘锁：设施把宠物挂到座位时置位，分离时统一在这里复位并恢复移动组件，
    -- 避免宠物下车后停在 MovementMode=0 / GravityScale=0（浮空或无法行走）。
    local wasRideLocked = petActor._RideLocked == true

    local ok, err = pcall(function()
        petActor:K2_DetachFromActor(1, 1, 1)
        -- 分离后按体型权威值还原缩放：防止父级（木马/轿厢）缩放被写入宠物 Actor，越玩越大
        RidePetSelector.RestorePetScale(petActor)
        petActor:SetReplicateMovement(true)
        petActor:SetActorEnableCollision(true)
        if wasRideLocked then
            petActor._RideLocked = false
            local moveComp = petActor.CharacterMovement
            if moveComp then
                -- 与玩家下车同一套参数：Walking + 重力恢复，速度清零防止带残余位移
                moveComp.GravityScale = 1
                moveComp:SetMovementMode(1)
                if moveComp.StopMovementImmediately then
                    moveComp:StopMovementImmediately()
                end
            end
            -- 重新拉起跟随：挂座时 StopBehavior 停过行为树，不主动恢复宠物会站在原地不动
            pcall(function()
                if petActor.ApplyBehaviorFollowState then
                    petActor:ApplyBehaviorFollowState(nil, true)
                end
            end)
        end
        --[[ output log disabled ]]
    end)

    if not ok then
        ugcprint("[RidePetSelector] 分离宠物失败: " .. tostring(err))
        return false
    end
    return true
end

----------------------------------------------------------------------
-- 设施专用附着函数
----------------------------------------------------------------------

--- 将已选宠物附着到摩天轮轿厢（跟随轿厢运动）
--- 关键点：关闭移动复制 + 停AI/移动组件 + 相对坐标吸附附着，避免旋转时宠物被甩飞
--- @param petActor any 宠物 Actor
--- @param playerPawn any 玩家 Pawn（可选，仅日志）
--- @param cabin any 轿厢 Actor
--- @param relativeLoc table 相对轿厢位置 {X,Y,Z}
--- @param relativeRot table 相对轿厢旋转 {Roll,Pitch,Yaw}
--- @return boolean 是否附着成功
function RidePetSelector.AttachPetToFerrisWheel(petActor, playerPawn, cabin, relativeLoc, relativeRot)
    --[[ output log disabled ]]
    if not petActor or not cabin then
        ugcprint(string.format("【RidePetSelector+AttachPetToFerrisWheel】错误: 参数不足 petActor=%s cabin=%s", tostring(petActor), tostring(cabin)))
        ugcprint("【RidePetSelector+AttachPetToFerrisWheel】=== 附着宠物到摩天轮轿厢完毕：失败-参数不足 ===")
        return false
    else
        --[[ output log disabled ]]
    end

    -- 默认相对位姿兜底，避免调用方漏传导致 nil 访问
    local safeRelativeLoc = relativeLoc or { X = 0, Y = 0, Z = 0 }
    local safeRelativeRot = relativeRot or { Roll = 0, Pitch = 0, Yaw = 0 }
    --[[ output log disabled ]]





    local ok, err = pcall(function()
        -- 先脱离旧父级，避免多重附着冲突
        petActor:K2_DetachFromActor(1, 1, 1)
        petActor:SetActorEnableCollision(false)

        -- 与木马/跳楼机一致：骑乘期间关闭移动复制，防止复制修正把宠物从轿厢拉飞
        --[[ output log disabled ]]
        petActor:SetReplicateMovement(false)

        -- 停止 AI 跟随/巡逻，防止行为树继续驱动宠物位移
        pcall(function()
            if UGCGenericCharacterSystem and UGCGenericCharacterSystem.StopBehavior then
                UGCGenericCharacterSystem.StopBehavior(petActor, "FerrisWheelRide")
            end
            if UGCGenericCharacterSystem and UGCGenericCharacterSystem.DisableMovement then
                UGCGenericCharacterSystem.DisableMovement(petActor)
            end
            if UGCGenericCharacterSystem and UGCGenericCharacterSystem.StopMove then
                UGCGenericCharacterSystem.StopMove(petActor)
            end
        end)

        -- 冻结 CharacterMovement，避免重力/惯性把宠物甩出轿厢
        pcall(function()
            local moveComp = petActor.CharacterMovement
            if not moveComp and UGCObjectUtility and UGCObjectUtility.GetComponentByClass then
                moveComp = UGCObjectUtility.GetComponentByClass(petActor, "UCharacterMovementComponent")
            end
            if moveComp then
                if moveComp.SetMovementMode then
                    moveComp:SetMovementMode(0)
                end
                -- 真机 DS 日志实测：UGC Lua 未导出 SetVelocity，原 `if moveComp.SetVelocity then` 守卫本身
                -- 就会抛 LuaExtend_GetProp 异常（Object [CharMoveComp] PropName [SetVelocity]），且调用从未真正执行。
                -- 这里移除该死代码，宠物移动由 SetMovementMode(0) + GravityScale=0 + 座位锁定时器兜底。
                moveComp.GravityScale = 0
                moveComp.bOrientRotationToMovement = false
                --[[ output log disabled ]]
            else
                --[[ output log disabled ]]
            end
        end)

        -- 使用 SnapToTarget 相对附着（与木马一致），再强制写入相对位姿
        --[[ output log disabled ]]
        petActor:K2_AttachToActor(cabin, nil, 2, 2, 1, true)
        petActor:K2_SetActorRelativeLocation(safeRelativeLoc, false, nil, true)
        petActor:K2_SetActorRelativeRotation(safeRelativeRot, false, nil, true)
        --[[ output log disabled ]]
    end)

    if not ok then
        ugcprint("【RidePetSelector+AttachPetToFerrisWheel】错误: " .. tostring(err))
        ugcprint("【RidePetSelector+AttachPetToFerrisWheel】=== 附着宠物到摩天轮轿厢完毕：失败-pcall异常 ===")
        return false
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    return true
end

--- 将已选宠物附着到木马
function RidePetSelector.AttachPetToCarousel(petActor, playerPawn, horse)
    if not petActor or not horse then
        --[[ output log disabled ]]
        return false
    end

    local ok, err = pcall(function()
        petActor:K2_DetachFromActor(1, 1, 1)
        petActor:SetActorEnableCollision(false)
        petActor:SetReplicateMovement(false)

        -- 附着到木马
        petActor:K2_AttachToActor(horse, nil, 2, 2, 1, true)
        petActor:K2_SetActorRelativeLocation({ X = 0, Y = 0, Z = 0 }, false, nil, true)
        petActor:K2_SetActorRelativeRotation({ Pitch = 0, Yaw = 0, Roll = 0 }, false, nil, true)

        --[[ output log disabled ]]
    end)

    if not ok then
        ugcprint("[RidePetSelector] 附着宠物到木马失败: " .. tostring(err))
        return false
    end
    return true
end

----------------------------------------------------------------------
-- 日志辅助
----------------------------------------------------------------------

function RidePetSelector.GetRideConfig()
    return RIDE_CONFIG
end

return RidePetSelector
