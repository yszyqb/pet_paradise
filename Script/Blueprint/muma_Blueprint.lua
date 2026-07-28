---@class muma_Blueprint_C:StaticMeshActor
---@field Phase FString
---@field PhaseElapsed float
---@field CurrentSpeed float
---@field bIsRunning bool
--Edit Below--
local muma_Blueprint = {}
local RidePetSelector = require("Script.Common.Ride.RidePetSelector")
local RideOccupancyManager = require("Script.Common.Ride.RideOccupancyManager")

-- 常量：加速4秒到速度-36，空载与减速完成后保持最低速度-9
local ACCEL_DURATION = 4.0    -- 加速时间（秒）
local MAX_SPEED = -36.0       -- 维持阶段角速度
local MIN_SPEED = -9.0        -- 空载/减速完成后的最低角速度
local DECEL_DURATION = 4.0    -- 减速时间（秒）
local PAWN_SEAT_LOCK_INTERVAL = 0.05
local PAWN_HORSE_RELATIVE_LOCATION = {X=0, Y=0, Z=250}
local PAWN_HORSE_RELATIVE_ROTATION = {Pitch=0, Yaw=-90, Roll=0}

-- 木马上下运动参数
local HORSE_COUNT = 10
local HORSE_AMPLITUDE = 16.0       -- 振幅 16cm（2倍）
local HORSE_FREQUENCY = 0.7       -- 频率 0.7Hz

function muma_Blueprint:ReceiveBeginPlay()
    self.Phase = "maintaining_min"
    self.PhaseElapsed = 0
    self.CurrentSpeed = MIN_SPEED
    self._MotionStarted = true
    self.bIsRunning = true
    self:SetReplicateMovement(false)
    self.CylinderActor = nil
    self._SeatLockTimer = nil
    self._RidingPlayers = {}

    -- 查找场景中的 Cylinder_Blueprint（座椅）
    -- local CylinderClass = UGCObjectUtility.LoadClass(SPHERE_CLASS_PATH)
    -- if CylinderClass then
    --     local Cylinders = UGCActorComponentUtility.GetAllActorsOfClass(self, CylinderClass)
    --     if #Cylinders > 0 then
    --         self.CylinderActor = Cylinders[1]
    --         ugcprint("muma_Blueprint: 找到 Cylinder 座椅")
    --     end
    -- end

    -- 查找所有子项木马，记录初始位置和相位偏移
    self.HorseList = {}
    local AttachedActors = self:GetAttachedActors()
    local index = 0
    for _, Horse in pairs(AttachedActors) do
        if Horse ~= self.CylinderActor then
            local Loc = Horse:K2_GetActorLocation()
            index = index + 1
            table.insert(self.HorseList, {
                Actor = Horse,
                OriginZ = Loc.Z,
                PhaseOffset = (2 * math.pi / HORSE_COUNT) * (index - 1)
            })
        end
    end
    ugcprint("muma_Blueprint: ReceiveBeginPlay 完成，找到 " .. #self.HorseList .. " 匹木马")
    -- 打印每个木马下标和位置，方便排查附着目标
    for i, HorseData in pairs(self.HorseList) do
        local Loc = HorseData.Actor:K2_GetActorLocation()
        ugcprint(string.format("muma_Blueprint:   木马[%d] Pos=(%.1f, %.1f, %.1f)", i, Loc.X, Loc.Y, Loc.Z))
    end

    -- 初始化木马占用追踪
    self._OccupiedHorses = {}
    self._PlayerPetHorse = {}  -- PC → 宠物占用的木马
    self._PlayerHorse = {}     -- PC → 玩家占用的木马
    self._PlayerPetActor = {}  -- PC → 宠物 Actor（缓存，避免频繁 GetSelectedPetActor）
end

----------------------------------------------------------------------
-- 木马占用管理
----------------------------------------------------------------------

--- 标记某匹木马已被占用
function muma_Blueprint:_MarkHorseOccupied(horse)
    if horse then
        self._OccupiedHorses = self._OccupiedHorses or {}
        self._OccupiedHorses[horse] = true
        ugcprint(string.format("muma_Blueprint: 木马已占用: %s", tostring(horse)))
    end
end

--- 取消标记某匹木马
function muma_Blueprint:_UnmarkHorseOccupied(horse)
    if horse and self._OccupiedHorses then
        self._OccupiedHorses[horse] = nil
        ugcprint(string.format("muma_Blueprint: 木马已释放: %s", tostring(horse)))
    end
end

--- 获取一匹随机空闲的木马（排除 index 1=Cylinder 和已被占用的木马）
function muma_Blueprint:_GetRandomUnoccupiedHorse()
    local candidates = {}
    for i, HorseData in pairs(self.HorseList) do
        -- 跳过1号木马（Cylinder专用）
        if i > 1 and not self._OccupiedHorses[HorseData.Actor] then
            table.insert(candidates, HorseData.Actor)
        end
    end
    if #candidates == 0 then
        ugcprint("[muma_Blueprint] 警告: 没有空闲木马可用")
        return nil
    end
    local idx = math.random(1, #candidates)
    return candidates[idx]
end

function muma_Blueprint:StartSeatLockTimer()
    if self._SeatLockTimer then
        UGCGameSystem.ClearTimer(self, self._SeatLockTimer)
        self._SeatLockTimer = nil
    end
    self._SeatLockTimer = UGCGameSystem.SetTimer(self, function()
        -- 锁定所有已附着玩家的位置到自己木马上（bTeleport=true跳过碰撞检测防止累积偏移）
        -- 旋转由附着系统自动跟随父级（木马），不需要在此修正，避免与服务端旋转产生冲突
        for PC, _ in pairs(self._PlayerHorse or {}) do
            local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(PC)
            if Pawn then
                Pawn:K2_SetActorRelativeLocation(PAWN_HORSE_RELATIVE_LOCATION, false, nil, true)
            end
        end
        -- 同步所有已附着宠物的位置（使用缓存的宠物 Actor，避免频繁 GetSelectedPetActor）
        for PC, PetActor in pairs(self._PlayerPetActor or {}) do
            if PetActor then
                PetActor:K2_SetActorRelativeLocation({ X = 0, Y = -150, Z = 250 }, false, nil, true)
            end
        end
    end, PAWN_SEAT_LOCK_INTERVAL, true)
    ugcprint("muma_Blueprint: 玩家座位锁定定时器已启动（多玩家）")
end

function muma_Blueprint:StopSeatLockTimer()
    if self._SeatLockTimer then
        UGCGameSystem.ClearTimer(self, self._SeatLockTimer)
        self._SeatLockTimer = nil
        ugcprint("muma_Blueprint: 玩家座位锁定定时器已停止")
    end
end

-- 服务端附着完成后，显式通知玩家所属客户端建立同样的 Pawn->木马附着关系。
function muma_Blueprint:_NotifyClientMumaAttach(PC, horse)
    if not self:HasAuthority() or not PC or not horse then
        return
    end
    local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(PC)
    if not Pawn then
        return
    end
    local Loc = Pawn:K2_GetActorLocation()
    local Rot = Pawn:K2_GetActorRotation()
    UnrealNetwork.CallUnrealRPC(PC, PC, "FWDRPC_Call", "ClientAttachMumaPawn",
        self, horse, Loc.X, Loc.Y, Loc.Z, Rot.Pitch or 0, Rot.Yaw or 0, Rot.Roll or 0)
end

-- 服务端解除附着后，显式通知所属客户端清理本地附着和移动锁定。
function muma_Blueprint:_NotifyClientMumaDetach(PC, DismountLoc)
    if not self:HasAuthority() or not PC or not DismountLoc then
        return
    end
    UnrealNetwork.CallUnrealRPC(PC, PC, "FWDRPC_Call", "ClientDetachMumaPawn",
        DismountLoc.X, DismountLoc.Y, DismountLoc.Z)
end

--- 启动木马流程：首个玩家启动运动并附着，后续玩家仅附着
function muma_Blueprint:StartAllTimers(PC)
    if PC and self._RidingPlayers and self._RidingPlayers[PC] then
        ugcprint("muma_Blueprint: StartAllTimers重复请求，跳过")
        return
    end
    -- 首个玩家启动旋转运动，后续不再重复启动
    if not self._MotionStarted then
        ugcprint("muma_Blueprint: 启动木马旋转（加速中，4秒后维持速度）")
        self._MotionStarted = true
        self.Phase = "accelerating"
        self.PhaseElapsed = 0
        self.CurrentSpeed = MIN_SPEED
        self.bIsRunning = true
        self:StartSeatLockTimer()
    elseif self.Phase == "maintaining_min" then
        self.Phase = "accelerating"
        self.PhaseElapsed = 0
        self.CurrentSpeed = MIN_SPEED
        self.bIsRunning = true
        self:StartSeatLockTimer()
    elseif self.Phase == "decelerating" then
        local speedProgress = (self.CurrentSpeed - MIN_SPEED) / (MAX_SPEED - MIN_SPEED)
        self.Phase = "accelerating"
        self.PhaseElapsed = math.max(0, math.min(speedProgress, 1.0)) * ACCEL_DURATION
        self.bIsRunning = true
        self:StartSeatLockTimer()
    end

    -- 将 Cylinder 附着到1号马（仅一次）
    if not self.CylinderAttached and #self.HorseList > 0 and self.CylinderActor then
        local Horse1 = self.HorseList[1].Actor
        self.CylinderActor:K2_AttachToActor(Horse1, nil, 2, 2, 2, false)
        self.CylinderActor:K2_SetActorRelativeLocation({X=0, Y=0, Z=200}, false, nil, false)
        self.CylinderActor:K2_SetActorRelativeRotation({X=0, Y=0, Z=-90}, false, nil, false)
        self.CylinderAttached = true
        self.CylinderHorse = Horse1
        self:_MarkHorseOccupied(Horse1)
        ugcprint("muma_Blueprint: Cylinder 已附着到1号马")
    end

    -- 每个玩家选一匹空闲木马
    local horse = self:_GetRandomUnoccupiedHorse()
    if not horse then
        if (self._PlayerCount or 0) <= 0 and self._MotionStarted then
            self:StopAllTimers()
        end
        ugcprint("muma_Blueprint: 没有空闲木马可用")
        return
    end
    ugcprint("mumahorse"..tostring(horse))

    if not PC then
        local AllPCs = UGCGameSystem.GetAllPlayerController()
        if #AllPCs > 0 then
            PC = AllPCs[1]
        end
    end

    if PC then
        local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(PC)
        if Pawn then
            ugcprint("muma_Blueprint: 玩家pawn"..tostring(Pawn))

            -- 首个玩家：记录到单玩家引用（供StopAllTimers/SeatLockTimer使用）
            if not self.PawnAttached then
                self.AttachedPC = PC
                self.AttachedPawn = Pawn
                self.PawnHorse = horse
                self.PawnAttached = true

                -- 在首个木马位置生成 3D UI 标记
                local ExclusiveTitlePath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/UI/Work.Work_C')
                self.InstanceIndex = UGCWidgetManagerSystem.AddObjectPositionUI(
                    horse,
                    ExclusiveTitlePath,
                    {X=0, Y=0, Z=120},
                    true, false, false, true
                )
                ugcprint("muma_Blueprint: 已生成 3D UI 标记并附着到目标木马，Index="..tostring(self.InstanceIndex))
            end

            -- 保留视角旋转输入，只锁定角色移动，避免客户端附着时视角抖动。
            PC:ResetIgnoreLookInput()
            PC:SetIgnoreMoveInput(true)

            -- 禁用 Pawn 的 TurnInPlace 系统
            if Pawn.UseTurniinPlace ~= nil then
                Pawn.UseTurniinPlace = false
                ugcprint("muma_Blueprint: TurnInPlace 已禁用")
            end

            -- 禁用底层的 FaceRotation 系统
            if Pawn.bShouldDisableFaceRotation ~= nil then
                self.OldFaceRotation = Pawn.bShouldDisableFaceRotation
                Pawn.bShouldDisableFaceRotation = true
            end
            if Pawn.SmoothRotateMeshYawSpeed ~= nil then
                self.OldSmoothRotateYaw = Pawn.SmoothRotateMeshYawSpeed
                Pawn.SmoothRotateMeshYawSpeed = 0
            end
            if Pawn.bIsSkipCheckMeshRotate ~= nil then
                self.OldSkipCheckMeshRotate = Pawn.bIsSkipCheckMeshRotate
                Pawn.bIsSkipCheckMeshRotate = true
            end
            ugcprint("muma_Blueprint: FaceRotation 系统已禁用")

            -- 禁用移动组件
            if Pawn.CharacterMovement then
                Pawn.CharacterMovement:SetMovementMode(0)
                Pawn.CharacterMovement.GravityScale = 0
                Pawn.CharacterMovement.bOrientRotationToMovement = false
            end

            -- 关闭碰撞并附着到木马
            Pawn:SetActorEnableCollision(false)
            Pawn:SetReplicateMovement(false)
            Pawn:K2_AttachToActor(horse, nil, 2, 2, 0, false)
            Pawn:K2_SetActorRelativeLocation(PAWN_HORSE_RELATIVE_LOCATION, false, nil, false)
            Pawn:K2_SetActorRelativeRotation(PAWN_HORSE_RELATIVE_ROTATION, false, nil, false)

            self:_MarkHorseOccupied(horse)
            self._PlayerHorse[PC] = horse
            self._RidingPlayers[PC] = true
            self._PlayerCount = (self._PlayerCount or 0) + 1
            RideOccupancyManager.RegisterPlayer("Muma", self, PC)
            self:_NotifyClientMumaAttach(PC, horse)
            ugcprint("muma_Blueprint: 玩家已上马")

            -- ======== 附着宠物到同一匹木马 ========
            local PetActor = RidePetSelector.GetSelectedPetActor(PC, true)
            if PetActor then
                local PetAttachOk = pcall(function()
                    PetActor:K2_DetachFromActor(1, 1, 1)
                    PetActor:SetActorEnableCollision(false)
                    PetActor:SetReplicateMovement(false)
                    PetActor:K2_AttachToActor(horse, nil, 2, 2, 1, true)
                    PetActor:K2_SetActorRelativeLocation({ X = 0, Y = -150, Z = 250 }, false, nil, true)
                    PetActor:K2_SetActorRelativeRotation({ Pitch = 0, Yaw = 90, Roll = 0 }, false, nil, true)
                end)
                if PetAttachOk then
                    self._PlayerPetHorse[PC] = horse
                    self._PlayerPetActor[PC] = PetActor
                    -- 首个玩家的宠物记录到单引用（用于SeatLockTimer）
                    if not self._AttachedPet then
                        self._AttachedPet = PetActor
                        self._PetHorse = horse
                    end
                    ugcprint(string.format("muma_Blueprint: 宠物已附着到玩家同匹木马: %s", tostring(horse)))
                else
                    ugcprint("muma_Blueprint: 宠物附着到木马失败，回退到玩家")
                    RidePetSelector.AttachPetToPlayer(PetActor, Pawn, 80)
                    self._PlayerPetActor[PC] = PetActor
                    if not self._AttachedPet then
                        self._AttachedPet = PetActor
                    end
                end
            else
                ugcprint("muma_Blueprint: 未找到已选宠物，跳过宠物附着")
            end
        else
            ugcprint("muma_Blueprint: Pawn为nil，无法附着")
        end
    else
        ugcprint("muma_Blueprint: 没有获取到PlayerController")
    end
end

--- 启动木马流程并指定木马序号（GM调试用）
function muma_Blueprint:StartAllTimersByIndex(PC, horseIndex)
    if PC and self._RidingPlayers and self._RidingPlayers[PC] then
        ugcprint("muma_Blueprint: StartAllTimersByIndex重复请求，跳过")
        return
    end
    -- 首个玩家启动旋转运动，后续不再重复启动
    if not self._MotionStarted then
        ugcprint("muma_Blueprint: 启动木马旋转（加速中，4秒后维持速度）")
        self._MotionStarted = true
        self.Phase = "accelerating"
        self.PhaseElapsed = 0
        self.CurrentSpeed = MIN_SPEED
        self.bIsRunning = true
        self:StartSeatLockTimer()
    elseif self.Phase == "maintaining_min" then
        self.Phase = "accelerating"
        self.PhaseElapsed = 0
        self.CurrentSpeed = MIN_SPEED
        self.bIsRunning = true
        self:StartSeatLockTimer()
    elseif self.Phase == "decelerating" then
        local speedProgress = (self.CurrentSpeed - MIN_SPEED) / (MAX_SPEED - MIN_SPEED)
        self.Phase = "accelerating"
        self.PhaseElapsed = math.max(0, math.min(speedProgress, 1.0)) * ACCEL_DURATION
        self.bIsRunning = true
        self:StartSeatLockTimer()
    end

    -- 将 Cylinder 附着到1号马（仅一次）
    if not self.CylinderAttached and #self.HorseList > 0 and self.CylinderActor then
        local Horse1 = self.HorseList[1].Actor
        self.CylinderActor:K2_AttachToActor(Horse1, nil, 2, 2, 2, false)
        self.CylinderActor:K2_SetActorRelativeLocation({X=0, Y=0, Z=200}, false, nil, false)
        self.CylinderActor:K2_SetActorRelativeRotation({X=0, Y=0, Z=-90}, false, nil, false)
        self.CylinderAttached = true
        self.CylinderHorse = Horse1
        self:_MarkHorseOccupied(Horse1)
        ugcprint("muma_Blueprint: Cylinder 已附着到1号马")
    end

    -- 根据序号选择指定木马
    if not self.HorseList or not self.HorseList[horseIndex] then
        ugcprint(string.format("muma_Blueprint: 无效的木马序号 %d，有效范围 1-%d", horseIndex, #self.HorseList or 0))
        return
    end
    local horse = self.HorseList[horseIndex].Actor
    if self._OccupiedHorses and self._OccupiedHorses[horse] then
        ugcprint(string.format("muma_Blueprint: 第%d号木马已被占用", horseIndex))
        return
    end
    ugcprint(string.format("muma_Blueprint: 选择第%d号木马", horseIndex))

    if not PC then
        local AllPCs = UGCGameSystem.GetAllPlayerController()
        if #AllPCs > 0 then
            PC = AllPCs[1]
        end
    end

    if PC then
        local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(PC)
        if Pawn then
            -- 首个玩家记录到单玩家引用
            if not self.PawnAttached then
                self.AttachedPC = PC
                self.AttachedPawn = Pawn
                self.PawnHorse = horse
                self.PawnAttached = true

                -- 在木马位置生成 3D UI 标记
                local ExclusiveTitlePath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/UI/Work.Work_C')
                self.InstanceIndex = UGCWidgetManagerSystem.AddObjectPositionUI(
                    horse,
                    ExclusiveTitlePath,
                    {X=0, Y=0, Z=120},
                    true, false, false, true
                )
                ugcprint("muma_Blueprint: 已生成 3D UI 标记并附着到目标木马，Index="..tostring(self.InstanceIndex))
            end

            -- 禁用视角旋转输入
            PC:ResetIgnoreLookInput()
            PC:SetIgnoreMoveInput(true)

            -- 禁用 Pawn 的 TurnInPlace 系统
            if Pawn.UseTurniinPlace ~= nil then
                Pawn.UseTurniinPlace = false
            end
            if Pawn.bShouldDisableFaceRotation ~= nil then
                self.OldFaceRotation = Pawn.bShouldDisableFaceRotation
                Pawn.bShouldDisableFaceRotation = true
            end
            if Pawn.SmoothRotateMeshYawSpeed ~= nil then
                self.OldSmoothRotateYaw = Pawn.SmoothRotateMeshYawSpeed
                Pawn.SmoothRotateMeshYawSpeed = 0
            end
            if Pawn.bIsSkipCheckMeshRotate ~= nil then
                self.OldSkipCheckMeshRotate = Pawn.bIsSkipCheckMeshRotate
                Pawn.bIsSkipCheckMeshRotate = true
            end

            -- 禁用移动组件
            if Pawn.CharacterMovement then
                Pawn.CharacterMovement:SetMovementMode(0)
                Pawn.CharacterMovement.GravityScale = 0
                Pawn.CharacterMovement.bOrientRotationToMovement = false
            end

            -- 关闭碰撞并附着到指定木马
            Pawn:SetActorEnableCollision(false)
            Pawn:SetReplicateMovement(false)
            Pawn:K2_AttachToActor(horse, nil, 2, 2, 0, false)
            Pawn:K2_SetActorRelativeLocation(PAWN_HORSE_RELATIVE_LOCATION, false, nil, false)
            Pawn:K2_SetActorRelativeRotation(PAWN_HORSE_RELATIVE_ROTATION, false, nil, false)

            self:_MarkHorseOccupied(horse)
            self._PlayerHorse[PC] = horse
            self._RidingPlayers[PC] = true
            self._PlayerCount = (self._PlayerCount or 0) + 1
            RideOccupancyManager.RegisterPlayer("Muma", self, PC)
            self:_NotifyClientMumaAttach(PC, horse)
            ugcprint(string.format("muma_Blueprint: 玩家已上第%d号木马", horseIndex))

            -- 附着宠物到同一匹木马
            local PetActor = RidePetSelector.GetSelectedPetActor(PC, true)
            if PetActor then
                local PetAttachOk = pcall(function()
                    PetActor:K2_DetachFromActor(1, 1, 1)
                    PetActor:SetActorEnableCollision(false)
                    PetActor:SetReplicateMovement(false)
                    PetActor:K2_AttachToActor(horse, nil, 2, 2, 1, true)
                    PetActor:K2_SetActorRelativeLocation({ X = 0, Y = -150, Z = 250 }, false, nil, true)
                    PetActor:K2_SetActorRelativeRotation({ Pitch = 0, Yaw = 90, Roll = 0 }, false, nil, true)
                end)
                if PetAttachOk then
                    self._PlayerPetHorse[PC] = horse
                    self._PlayerPetActor[PC] = PetActor
                    if not self._AttachedPet then
                        self._AttachedPet = PetActor
                        self._PetHorse = horse
                    end
                    ugcprint("muma_Blueprint: 宠物已附着到玩家同匹木马")
                else
                    ugcprint("muma_Blueprint: 宠物附着到木马失败，回退到玩家")
                    RidePetSelector.AttachPetToPlayer(PetActor, Pawn, 80)
                    self._PlayerPetActor[PC] = PetActor
                    if not self._AttachedPet then
                        self._AttachedPet = PetActor
                    end
                end
            else
                ugcprint("muma_Blueprint: 未找到已选宠物，跳过宠物附着")
            end
        else
            ugcprint("muma_Blueprint: Pawn为nil，无法附着")
        end
    else
        ugcprint("muma_Blueprint: 没有获取到PlayerController")
    end
end

--- 停止木马流程：减速→停止
function muma_Blueprint:StopAllTimers()
    for PC, _ in pairs(self._RidingPlayers or {}) do
        RideOccupancyManager.UnregisterPlayer(PC, self)
    end
    if self.Phase == "accelerating" or self.Phase == "maintaining" then
        ugcprint("muma_Blueprint: 开始减速（4秒后保持最低速度9）")
        self.Phase = "decelerating"
        self.PhaseElapsed = 0
    else
        self.Phase = "maintaining_min"
        self.PhaseElapsed = 0
        self.CurrentSpeed = MIN_SPEED
        self.bIsRunning = true
        self._MotionStarted = true
        ugcprint("muma_Blueprint: 当前状态无需减速")
    end
    self:StopSeatLockTimer()

    -- 销毁 Debug 3D UI 标记
    if self.PawnHorse and self.InstanceIndex then
        UGCWidgetManagerSystem.RemoveObjectPositionUI(self.PawnHorse, self.InstanceIndex)
        self.InstanceIndex = nil
        ugcprint("muma_Blueprint: 3D UI 标记已移除")
    end

    -- Cylinder 从马分离
    if self.CylinderAttached and self.CylinderActor then
        self.CylinderActor:K2_DetachFromActor(1, 1, 1)
        ugcprint("muma_Blueprint: Cylinder 已从马分离")
    end
    self.CylinderAttached = false
    self.CylinderHorse = nil

    -- ======== 遍历所有已上马玩家，从木马分离 ========
    for PC, horse in pairs(self._PlayerHorse or {}) do
        local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(PC)
        local ClientDismountLoc = RidePetSelector.GetDismountLocation("Carousel")
        self:_NotifyClientMumaDetach(PC, ClientDismountLoc)
        if Pawn then
            Pawn:K2_DetachFromActor(1, 1, 1)
            if horse then
                local DismountLoc = horse:K2_GetActorLocation()
                DismountLoc.Z = DismountLoc.Z + 100
                Pawn:K2_SetActorLocation(DismountLoc, false, nil, false)
            end
            Pawn:SetReplicateMovement(true)
            Pawn:SetActorEnableCollision(true)
            local Comps = Pawn:GetComponentsByClass(UPrimitiveComponent)
            for _, Comp in pairs(Comps) do
                Comp:SetCollisionEnabled(3)
            end
            if Pawn.UseTurniinPlace ~= nil then
                Pawn.UseTurniinPlace = true
            end
            if Pawn.bShouldDisableFaceRotation ~= nil and self.OldFaceRotation ~= nil then
                Pawn.bShouldDisableFaceRotation = self.OldFaceRotation
            end
            if Pawn.SmoothRotateMeshYawSpeed ~= nil and self.OldSmoothRotateYaw ~= nil then
                Pawn.SmoothRotateMeshYawSpeed = self.OldSmoothRotateYaw
            end
            if Pawn.bIsSkipCheckMeshRotate ~= nil and self.OldSkipCheckMeshRotate ~= nil then
                Pawn.bIsSkipCheckMeshRotate = self.OldSkipCheckMeshRotate
            end
            if Pawn.CharacterMovement then
                Pawn.CharacterMovement.GravityScale = 1.0
                Pawn.CharacterMovement:SetMovementMode(1)
            end
        end
        if PC then
            PC:SetIgnoreMoveInput(false)
            PC:SetIgnoreLookInput(false)
        end
    end

    -- ======== 遍历所有已上马玩家的宠物，分离并传送（使用缓存 PetActor） ========
    for PC, PetActor in pairs(self._PlayerPetActor or {}) do
        if PetActor then
            RidePetSelector.DetachPet(PetActor)
            local DismountLoc = RidePetSelector.GetDismountLocation("Carousel")
            PetActor:K2_SetActorLocation(DismountLoc, false, nil, false)
            ugcprint(string.format("muma_Blueprint: 宠物已传送到下马位置: %s", tostring(PetActor)))
        end
    end

    -- 分离已附着的宠物兜底
    if self._AttachedPet then
        RidePetSelector.DetachPet(self._AttachedPet)
        local DismountLoc = RidePetSelector.GetDismountLocation("Carousel")
        self._AttachedPet:K2_SetActorLocation(DismountLoc, false, nil, false)
        self._AttachedPet = nil
    end

    -- 清理所有玩家状态、木马占用标记和状态标志
    self.OldFaceRotation = nil
    self.OldSmoothRotateYaw = nil
    self.OldSkipCheckMeshRotate = nil
    self.PawnAttached = false
    self.AttachedPawn = nil
    self.AttachedPC = nil
    self.PawnHorse = nil
    self._AttachedPet = nil
    self._PetHorse = nil
    self._OccupiedHorses = {}
    self._PlayerHorse = {}
    self._PlayerPetHorse = {}
    self._PlayerPetActor = {}
    self._RidingPlayers = {}
    self._MotionStarted = true
    self.bIsRunning = true
    self._PlayerCount = 0
    ugcprint("muma_Blueprint: 木马状态已完全重置")
end

function muma_Blueprint:ReceiveTick(DeltaTime)
    --    
    -- 服务端：更新 Phase 状态机，通过 GetReplicatedProperties 同步到客户端
    -- if self:HasAuthority() then
        if self.Phase == "accelerating" then
            self.PhaseElapsed = self.PhaseElapsed + DeltaTime
            local t = math.min(self.PhaseElapsed / ACCEL_DURATION, 1.0)
            self.CurrentSpeed = MIN_SPEED + (MAX_SPEED - MIN_SPEED) * t
            if t >= 1.0 then
                self.Phase = "maintaining"
                self.PhaseElapsed = 0
            end

        elseif self.Phase == "maintaining" then
            self.CurrentSpeed = MAX_SPEED

        elseif self.Phase == "maintaining_min" then
            self.CurrentSpeed = MIN_SPEED

        elseif self.Phase == "decelerating" then
            self.PhaseElapsed = self.PhaseElapsed + DeltaTime
            local t = math.min(self.PhaseElapsed / DECEL_DURATION, 1.0)
            self.CurrentSpeed = MAX_SPEED + (MIN_SPEED - MAX_SPEED) * t
            if t >= 1.0 then
                self.Phase = "maintaining_min"
                self.PhaseElapsed = 0
                self.CurrentSpeed = MIN_SPEED
                self.bIsRunning = true
                self._MotionStarted = true
            end
        end
    -- end

    -- 双端：根据 CurrentSpeed 累积 Yaw 并设置绝对旋转（客户端 CurrentSpeed 由属性复制同步）
    if self.CurrentSpeed ~= 0 then
        self.AccumulatedYaw = (self.AccumulatedYaw or 0) + self.CurrentSpeed * DeltaTime
        self:K2_SetActorRotation({Pitch=0, Yaw=self.AccumulatedYaw, Roll=0}, false)
    end

    -- 木马上下运动（双端执行，CurrentSpeed 由属性复制同步）
    if #self.HorseList > 0 then
        local speedRatio = math.abs(self.CurrentSpeed / MAX_SPEED)
        self.BobTime = (self.BobTime or 0) + DeltaTime * speedRatio

        for _, HorseData in pairs(self.HorseList) do
            local offset = HORSE_AMPLITUDE * math.sin(2 * math.pi * HORSE_FREQUENCY * self.BobTime + HorseData.PhaseOffset)
            local Loc = HorseData.Actor:K2_GetActorLocation()
            HorseData.Actor:K2_SetActorLocation({X=Loc.X, Y=Loc.Y, Z=HorseData.OriginZ + offset}, false, nil, false)
        end
    end

    -- 所属客户端也执行一次相对位姿兜底，避免 Pawn 未及时应用网络 AttachmentReplication 而抖动。
    if not self:HasAuthority() and self._ClientAttachedPawn and self._ClientAttachedHorse then
        local Pawn = self._ClientAttachedPawn
        local Horse = self._ClientAttachedHorse
        local parent = nil
        pcall(function()
            parent = Pawn:GetAttachParentActor()
        end)
        if parent ~= Horse then
            pcall(function()
                Pawn:K2_AttachToActor(Horse, nil, 2, 2, 0, true)
            end)
        end
        pcall(function()
            Pawn:K2_SetActorRelativeLocation(PAWN_HORSE_RELATIVE_LOCATION, false, nil, true)
            Pawn:K2_SetActorRelativeRotation(PAWN_HORSE_RELATIVE_ROTATION, false, nil, true)
        end)
    end
    
    -- -- 玩家骑乘时，强制同步旋转到玩家朝向
    -- if self.PawnAttached and self.AttachedPawn and self.PawnHorse then
    --     local HorseRot = self.PawnHorse:K2_GetActorRotation()
    --     local TargetYaw = HorseRot.Yaw - 90
    --     -- 用高优先级接口强制设置控制旋转（不会被 CameraManager 覆盖）
    --     STExtraBlueprintFunctionLibrary.SetControlRotationByReason(self.AttachedPawn, {Pitch=0, Yaw=240, Roll=0}, EUGCCustomModeInputReason.UCMIR_AutoAim)
    --     ugcprint("muma_Blueprint: 玩家朝向已强制到 " .. TargetYaw)
    -- end
end

--[[
function muma_Blueprint:ReceiveEndPlay()
end
--]]

--- 注册需要从服务端复制到客户端的属性
function muma_Blueprint:GetReplicatedProperties()
    return {"Phase", "PhaseElapsed", "CurrentSpeed", "bIsRunning"}
end

--- 注册 Server RPC，使服务端可调用 StartAllTimers/StopAllTimers
function muma_Blueprint:GetAvailableServerRPCs()
    return {"StartAllTimers", "StopAllTimers", "StartAllTimersByIndex"}
end

--- 后续玩家加入木马（不启动运动，仅附着到木马）
function muma_Blueprint:JoinPlayer(PC)
    if not PC then return end
    if self._RidingPlayers and self._RidingPlayers[PC] then
        ugcprint("muma_Blueprint: JoinPlayer重复请求，跳过")
        return
    end
    local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(PC)
    if not Pawn then return end
    
    -- 每个玩家选一匹空闲木马
    local horse = self:_GetRandomUnoccupiedHorse()
    if not horse then
        ugcprint("muma_Blueprint: JoinPlayer 没有空闲木马")
        return
    end
    
    if #self.HorseList > 0 then
        local attachSuccess = false
        local attachErr = nil
        local ok = pcall(function()
            PC:ResetIgnoreLookInput()
            PC:SetIgnoreMoveInput(true)
            if Pawn.CharacterMovement then
                Pawn.CharacterMovement:SetMovementMode(0)
                Pawn.CharacterMovement.GravityScale = 0
                Pawn.CharacterMovement.bOrientRotationToMovement = false
            end
            Pawn:SetActorEnableCollision(false)
            Pawn:SetReplicateMovement(false)
            Pawn:K2_AttachToActor(horse, nil, 2, 2, 0, false)
            Pawn:K2_SetActorRelativeLocation(PAWN_HORSE_RELATIVE_LOCATION, false, nil, false)
            Pawn:K2_SetActorRelativeRotation(PAWN_HORSE_RELATIVE_ROTATION, false, nil, false)
            attachSuccess = true
            
            -- 附着宠物到同一匹木马
            local PetActor = RidePetSelector.GetSelectedPetActor(PC, true)
            if PetActor then
                local PetAttachOk = pcall(function()
                    PetActor:K2_DetachFromActor(1, 1, 1)
                    PetActor:SetActorEnableCollision(false)
                    PetActor:SetReplicateMovement(false)
                    PetActor:K2_AttachToActor(horse, nil, 2, 2, 0, false)
                    PetActor:K2_SetActorRelativeLocation({ X = 0, Y = -150, Z = 250 }, false, nil, true)
                    PetActor:K2_SetActorRelativeRotation({ Pitch = 0, Yaw = 90, Roll = 0 }, false, nil, true)
                end)
                if PetAttachOk then
                    self._PlayerPetHorse[PC] = horse
                    self._PlayerPetActor[PC] = PetActor
                else
                    ugcprint("muma_Blueprint: JoinPlayer 宠物附着到木马失败，回退到玩家")
                    RidePetSelector.AttachPetToPlayer(PetActor, Pawn, 80)
                    self._PlayerPetActor[PC] = PetActor
                end
            end
        end)
        if not ok then
            attachErr = "JoinPlayer pcall error"
            ugcprint("muma_Blueprint: JoinPlayer 玩家附着失败（已记录但继续）")
        end
        
        self:_MarkHorseOccupied(horse)
        self._PlayerHorse[PC] = horse
        self._RidingPlayers[PC] = true
        self._PlayerCount = (self._PlayerCount or 0) + 1
        RideOccupancyManager.RegisterPlayer("Muma", self, PC)
        self:_NotifyClientMumaAttach(PC, horse)
        ugcprint(string.format("muma_Blueprint: JoinPlayer %s 玩家总数=%d attachSuccess=%s",
            tostring(PC), self._PlayerCount, tostring(attachSuccess)))
    end
end

--- 玩家离开木马
function muma_Blueprint:LeavePlayer(PC)
    if not PC then return end
    local wasRegistered = (self._RidingPlayers and self._RidingPlayers[PC]) or (self._PlayerHorse and self._PlayerHorse[PC])
    RideOccupancyManager.UnregisterPlayer(PC, self)
    if not wasRegistered then
        ugcprint("muma_Blueprint: LeavePlayer重复请求或玩家不在木马上，跳过")
        return
    end
    self._RidingPlayers = self._RidingPlayers or {}
    self._RidingPlayers[PC] = nil
    self._PlayerCount = math.max(0, (self._PlayerCount or 0) - 1)
    ugcprint(string.format("muma_Blueprint: LeavePlayer %s 玩家总数=%d", tostring(PC), self._PlayerCount))

    local DismountLoc = RidePetSelector.GetDismountLocation("Carousel")
    self:_NotifyClientMumaDetach(PC, DismountLoc)
    
    -- 清理木马占位标记
    self:_UnmarkHorseOccupied(self._PlayerHorse[PC])
    self:_UnmarkHorseOccupied(self._PlayerPetHorse[PC])
    self._PlayerHorse[PC] = nil
    self._PlayerPetHorse[PC] = nil
    self._PlayerPetActor[PC] = nil

    -- 立即解除玩家吸附并传送
    PC:SetIgnoreLookInput(false)
    PC:SetIgnoreMoveInput(false)
    local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(PC)
    if Pawn then
        Pawn:K2_DetachFromActor(1, 1, 1)
        if Pawn.CharacterMovement then
            Pawn.CharacterMovement:SetMovementMode(1)
            Pawn.CharacterMovement.GravityScale = 1
            Pawn.CharacterMovement.bOrientRotationToMovement = false
            Pawn.CharacterMovement.bUseControllerDesiredRotation = true
            if Pawn.bUseControllerRotationYaw ~= nil then
                Pawn.bUseControllerRotationYaw = false
            end
        end
        Pawn:SetActorEnableCollision(true)
        Pawn:SetReplicateMovement(true)
        Pawn:K2_SetActorLocation(DismountLoc, false, nil, true)
        ugcprint(string.format("muma_Blueprint: 玩家已传送至下马位置: %s", tostring(DismountLoc)))
    end

    -- 立即分离该玩家的宠物并传送
    local PetActor = RidePetSelector.GetSelectedPetActor(PC)
    if PetActor then
        RidePetSelector.DetachPet(PetActor)
        PetActor:K2_SetActorLocation(DismountLoc, false, nil, true)
        ugcprint(string.format("muma_Blueprint: 宠物已传送至下马位置: %s", tostring(DismountLoc)))
    end
    
    -- 如果离开的是首个玩家，清理单玩家引用
    if PC == self.AttachedPC then
        local oldHorse = self.PawnHorse
        self.PawnAttached = false
        self.AttachedPawn = nil
        self.AttachedPC = nil
        self.PawnHorse = nil
        if self.InstanceIndex and oldHorse then
            UGCWidgetManagerSystem.RemoveObjectPositionUI(oldHorse, self.InstanceIndex)
            self.InstanceIndex = nil
        end
        self._AttachedPet = nil
        self._PetHorse = nil
        ugcprint("muma_Blueprint: 首个玩家已离开，清理单玩家引用")
    end
    
    -- 没有玩家了→停止木马
    if self._PlayerCount <= 0 then
        self:StopAllTimers()
    end
end

return muma_Blueprint
