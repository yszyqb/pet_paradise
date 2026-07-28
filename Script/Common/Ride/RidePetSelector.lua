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
        ugcprint("[RidePetSelector] PetChoice1 UI 已存在，跳过创建")
        return _G._RidePetChoiceWidget
    end

    local PC = UGCGameSystem.GetLocalPlayerController()
    if not PC then
        ugcprint("[RidePetSelector] 无法获取 LocalPlayerController")
        return nil
    end

    local FullPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/AreaPetChoice.AreaPetChoice_C')
    if not FullPath then
        ugcprint("[RidePetSelector] 无法获取 AreaPetChoice 资源路径")
        return nil
    end

    local UIClass = UGCObjectUtility.LoadClass(FullPath)
    if not UIClass then
        ugcprint("[RidePetSelector] 无法加载 AreaPetChoice 类")
        return nil
    end

    local Widget = UserWidget.NewWidgetObjectBP(PC, UIClass)
    if Widget then
        Widget:AddToViewport(1001)
        _G._RidePetChoiceWidget = Widget
        ugcprint(string.format("[RidePetSelector] AreaPetChoice UI 已打开: %s", tostring(Widget)))
        UGCGameSystem.SetMouseCursorShowState(true)
    end
    return Widget
end

--- 关闭宠物选择 UI（客户端调用）
function RidePetSelector.ClosePetChoiceUI()
    local Widget = _G._RidePetChoiceWidget
    if Widget then
        UGCGameSystem.SetMouseCursorShowState(false)
        UGCWidgetManagerSystem.HideWidget(Widget)
        UGCWidgetManagerSystem.DestroyWidget(Widget)
        _G._RidePetChoiceWidget = nil
        ugcprint("[RidePetSelector] PetChoice1 UI 已关闭")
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
        ugcprint("[RidePetSelector] GetSelectedPetActor: PC为nil")
        return nil
    end
    local pet = PC._currentPetActor
    local behavior = pet and tonumber(UGCAttributeSystem.GetGameAttributeValue(pet, "Behavior")) or 0
    local isWorking = pet and pet.IsWorking == true
    ugcprint(string.format("[RidePetSelector] GetSelectedPetActor: PC=%s, pet=%s, Behavior=%s, requireFollow=%s",
        tostring(PC), tostring(pet), tostring(behavior), tostring(requireFollow)))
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
        ugcprint(string.format("[RidePetSelector] 跳过非跟随宠物附着: pet=%s, Behavior=%s", tostring(pet), tostring(behavior)))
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
        ugcprint("[RidePetSelector] AttachPetToPlayer 参数不足")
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

        ugcprint(string.format("[RidePetSelector] 宠物已附着到玩家: pet=%s, forwardOffset=%.0f",
            tostring(petActor), offset))
    end)

    if not ok then
        ugcprint("[RidePetSelector] 附着宠物失败: " .. tostring(err))
        return false
    end
    return true
end

--- 从设施上分离宠物
function RidePetSelector.DetachPet(petActor)
    if not petActor then
        ugcprint("[RidePetSelector] DetachPet: petActor 为 nil")
        return false
    end

    local ok, err = pcall(function()
        petActor:K2_DetachFromActor(1, 1, 1)
        petActor:SetReplicateMovement(true)
        petActor:SetActorEnableCollision(true)
        ugcprint(string.format("[RidePetSelector] 宠物已分离: %s", tostring(petActor)))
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
    ugcprint(string.format("【RidePetSelector+AttachPetToFerrisWheel】=== 开始附着宠物到摩天轮轿厢 === petActor=%s playerPawn=%s cabin=%s", tostring(petActor), tostring(playerPawn), tostring(cabin)))
    if not petActor or not cabin then
        ugcprint(string.format("【RidePetSelector+AttachPetToFerrisWheel】错误: 参数不足 petActor=%s cabin=%s", tostring(petActor), tostring(cabin)))
        ugcprint("【RidePetSelector+AttachPetToFerrisWheel】=== 附着宠物到摩天轮轿厢完毕：失败-参数不足 ===")
        return false
    else
        ugcprint("【RidePetSelector+AttachPetToFerrisWheel】分支: 参数有效，继续锁定并附着")
    end

    -- 默认相对位姿兜底，避免调用方漏传导致 nil 访问
    local safeRelativeLoc = relativeLoc or { X = 0, Y = 0, Z = 0 }
    local safeRelativeRot = relativeRot or { Roll = 0, Pitch = 0, Yaw = 0 }
    ugcprint(string.format(
        "【RidePetSelector+AttachPetToFerrisWheel】数据: RelLoc=(%.1f,%.1f,%.1f) RelRot=(R=%.1f,P=%.1f,Y=%.1f)",
        safeRelativeLoc.X or 0, safeRelativeLoc.Y or 0, safeRelativeLoc.Z or 0,
        safeRelativeRot.Roll or 0, safeRelativeRot.Pitch or 0, safeRelativeRot.Yaw or 0
    ))

    local ok, err = pcall(function()
        -- 先脱离旧父级，避免多重附着冲突
        petActor:K2_DetachFromActor(1, 1, 1)
        petActor:SetActorEnableCollision(false)

        -- 与木马/跳楼机一致：骑乘期间关闭移动复制，防止复制修正把宠物从轿厢拉飞
        ugcprint("【RidePetSelector+AttachPetToFerrisWheel】分支: 关闭宠物移动复制，避免复制与附着互相拉扯")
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
                if moveComp.SetVelocity then
                    moveComp:SetVelocity({ X = 0, Y = 0, Z = 0 })
                end
                moveComp.GravityScale = 0
                moveComp.bOrientRotationToMovement = false
                ugcprint("【RidePetSelector+AttachPetToFerrisWheel】分支: 已冻结宠物 CharacterMovement")
            else
                ugcprint("【RidePetSelector+AttachPetToFerrisWheel】分支: 宠物无 CharacterMovement，跳过移动组件冻结")
            end
        end)

        -- 使用 SnapToTarget 相对附着（与木马一致），再强制写入相对位姿
        ugcprint("【RidePetSelector+AttachPetToFerrisWheel】分支: 按相对坐标吸附附着到轿厢")
        petActor:K2_AttachToActor(cabin, nil, 2, 2, 1, true)
        petActor:K2_SetActorRelativeLocation(safeRelativeLoc, false, nil, true)
        petActor:K2_SetActorRelativeRotation(safeRelativeRot, false, nil, true)
        ugcprint("【RidePetSelector+AttachPetToFerrisWheel】数据: 宠物K2_AttachToActor规则 LocationRule=2 RotationRule=2 ScaleRule=1 bWeldSimulatedBodies=true")
    end)

    if not ok then
        ugcprint("【RidePetSelector+AttachPetToFerrisWheel】错误: " .. tostring(err))
        ugcprint("【RidePetSelector+AttachPetToFerrisWheel】=== 附着宠物到摩天轮轿厢完毕：失败-pcall异常 ===")
        return false
    else
        ugcprint("【RidePetSelector+AttachPetToFerrisWheel】分支: 宠物附着pcall执行成功")
    end
    ugcprint(string.format("【RidePetSelector+AttachPetToFerrisWheel】=== 附着宠物到摩天轮轿厢完毕：成功 petActor=%s ===", tostring(petActor)))
    return true
end

--- 将已选宠物附着到木马
function RidePetSelector.AttachPetToCarousel(petActor, playerPawn, horse)
    if not petActor or not horse then
        ugcprint("[RidePetSelector] AttachPetToCarousel 参数不足")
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

        ugcprint(string.format("[RidePetSelector] 宠物已附着到木马: %s", tostring(petActor)))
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
