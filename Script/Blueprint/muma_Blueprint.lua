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
-- 宠物座位：相对木马的固定位姿，服务端与客户端共用同一份常量，避免两边各写一份字面量
local PET_HORSE_RELATIVE_LOCATION = {X=0, Y=-150, Z=250}
local PET_HORSE_RELATIVE_ROTATION = {Pitch=0, Yaw=90, Roll=0}
-- 宠物座位锁定降频：宠物附着后已冻结且相对位姿恒定，20Hz 写入只会持续把
-- AttachmentReplication 标脏（摩天轮真机实测约 12 次/秒重发），降到 200ms 一次即可
local PET_SEAT_LOCK_EVERY_N_TICKS = 4

-- 木马上下运动参数
-- 相位按实际子木马数量均分（原写死 HORSE_COUNT=10，场景实际只有 8 匹，起伏节奏不齐）
local HORSE_AMPLITUDE = 16.0       -- 振幅 16cm（2倍）
local HORSE_FREQUENCY = 0.7       -- 频率 0.7Hz

--- 重新扫描子木马，记录起伏基准（世界 Z）与相位偏移
--- 相位按实际数量均分：原常量 HORSE_COUNT=10 与场景实际 8 匹不符，会导致起伏节奏不齐
--- @return number 本次扫到的木马数量
function muma_Blueprint:RebuildHorseList()
    local horses = {}
    for _, Horse in pairs(self:GetAttachedActors() or {}) do
        if Horse ~= self.CylinderActor then
            table.insert(horses, Horse)
        end
    end
    self.HorseList = {}
    local horseCount = math.max(#horses, 1)
    for index, Horse in ipairs(horses) do
        local Loc = Horse:K2_GetActorLocation()
        table.insert(self.HorseList, {
            Actor = Horse,
            OriginZ = Loc.Z,
            PhaseOffset = (2 * math.pi / horseCount) * (index - 1)
        })
    end
    return #self.HorseList
end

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
    self:RebuildHorseList()
    ugcprint("muma_Blueprint: ReceiveBeginPlay 完成，找到 " .. #self.HorseList .. " 匹木马")

    -- P0（位置同步）：子木马蓝图默认 bReplicateMovement=true（编辑器实测），
    -- 服务端每帧用 K2_SetActorLocation 写世界坐标 Z 做上下起伏，位移会被复制到客户端；
    -- 客户端 ReceiveTick 又按自己的 BobTime 写一次，两端互相覆盖，
    -- 木马 Z 在「服务端相位」和「客户端相位」之间来回跳，挂在木马上的宠物模型跟着一起跳。
    -- 本体的 self:SetReplicateMovement(false) 管不到子 Actor，必须逐个关闭，
    -- 让起伏只在本端由同一份 DeltaTime 积分（两端 BobTime 均从各自 BeginPlay 起算，相位差≈0）。
    if self:HasAuthority() then
        for _, HorseData in ipairs(self.HorseList) do
            pcall(function()
                HorseData.Actor:SetReplicateMovement(false)
            end)
        end
    end

    -- 客户端 BeginPlay 时子 Actor 的附着关系可能尚未复制到位，列表为空则延后重扫一次，
    -- 否则该客户端完全不执行起伏（表现为别人视角马在起伏、自己视角不动）。
    if #self.HorseList == 0 then
        local RetryDelegate = ObjectExtend.CreateDelegate(self, function()
            if #self.HorseList > 0 then
                return
            end
            ugcprint("muma_Blueprint: 延后重扫子木马，count=" .. tostring(self:RebuildHorseList()))
        end)
        KismetSystemLibrary.K2_SetTimerDelegateForLua(RetryDelegate, self, 1.0, false)
    end
    -- 打印每个木马下标和位置，方便排查附着目标
    for i, HorseData in pairs(self.HorseList) do
        local Loc = HorseData.Actor:K2_GetActorLocation()
        --[[ output log disabled ]]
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
        --[[ output log disabled ]]
    end
end

--- 取消标记某匹木马
function muma_Blueprint:_UnmarkHorseOccupied(horse)
    if horse and self._OccupiedHorses then
        self._OccupiedHorses[horse] = nil
        --[[ output log disabled ]]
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
        -- 宠物在 AttachPetToHorse 里已冻结行为与移动组件，相对位姿恒定，因此降频到 200ms 写一次，
        -- 避免每 50ms 标脏一次 AttachmentReplication 造成高频重发（重发本身会放大两端位置抖动）。
        self._PetLockTick = (self._PetLockTick or 0) + 1
        if self._PetLockTick >= PET_SEAT_LOCK_EVERY_N_TICKS then
            self._PetLockTick = 0
            for PC, PetActor in pairs(self._PlayerPetActor or {}) do
                if PetActor then
                    PetActor:K2_SetActorRelativeLocation(PET_HORSE_RELATIVE_LOCATION, false, nil, true)
                end
            end
        end
    end, PAWN_SEAT_LOCK_INTERVAL, true)
    --[[ output log disabled ]]
end

function muma_Blueprint:StopSeatLockTimer()
    if self._SeatLockTimer then
        UGCGameSystem.ClearTimer(self, self._SeatLockTimer)
        self._SeatLockTimer = nil
        --[[ output log disabled ]]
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

--- 服务端把宠物冻结后附着到木马座位。
--- 与摩天轮 RidePetSelector.AttachPetToFerrisWheel 对齐：先停跟随行为、再冻结移动组件、最后附着。
--- 木马原先只做 Attach，宠物仍在跑跟随 BT（跟随槽位在主人身后 1100），
--- 与 20Hz 的座位锁定互相拉扯，是「宠物模型不断跳」的另一个来源。
--- 这里不用 UGCGenericCharacterSystem.DisableMovement：该接口没有对称的恢复入口，
--- 下车后宠物会失去移动能力；改为冻结 CharacterMovement，下车时按玩家 Pawn 同一套参数恢复。
--- @param PetActor AActor 宠物
--- @param horse AActor 目标木马
--- @param PC UGCPlayerController_C 所属玩家控制器（用于下发客户端附着）
--- @return boolean 是否附着成功
function muma_Blueprint:AttachPetToHorse(PetActor, horse, PC)
    if not PetActor or not horse then
        return false
    end
    local ok, err = pcall(function()
        PetActor:K2_DetachFromActor(1, 1, 1)
        PetActor:SetActorEnableCollision(false)
        PetActor:SetReplicateMovement(false)

        -- 停掉跟随行为树与当前移动，防止 BT 继续把宠物往跟随槽位拖
        pcall(function()
            if UGCGenericCharacterSystem and UGCGenericCharacterSystem.StopBehavior then
                UGCGenericCharacterSystem.StopBehavior(PetActor, "CarouselRide")
            end
            if UGCGenericCharacterSystem and UGCGenericCharacterSystem.StopMove then
                UGCGenericCharacterSystem.StopMove(PetActor)
            end
        end)

        -- 冻结移动组件：重力/惯性会把附着中的宠物带离座位
        pcall(function()
            local moveComp = PetActor.CharacterMovement
            if not moveComp and UGCObjectUtility and UGCObjectUtility.GetComponentByClass then
                moveComp = UGCObjectUtility.GetComponentByClass(PetActor, "UCharacterMovementComponent")
            end
            if moveComp then
                moveComp:SetMovementMode(0)
                moveComp.GravityScale = 0
                moveComp.bOrientRotationToMovement = false
                if moveComp.StopMovementImmediately then
                    moveComp:StopMovementImmediately()
                end
            end
        end)

        PetActor:K2_AttachToActor(horse, nil, 2, 2, 1, true)
        PetActor:K2_SetActorRelativeLocation(PET_HORSE_RELATIVE_LOCATION, false, nil, true)
        PetActor:K2_SetActorRelativeRotation(PET_HORSE_RELATIVE_ROTATION, false, nil, true)
        -- 骑乘守卫：让 Pet:ApplyBehaviorFollowState / 虚空回收让位，
        -- 避免任何跟随刷新（Behavior 变化、RefreshOwnedPetsFollow）重新拉起 BT
        PetActor._RideLocked = true
    end)
    if not ok then
        ugcprint("【muma_Blueprint+AttachPetToHorse】错误: 宠物附着木马失败 Error=" .. tostring(err))
        return false
    end
    -- 通知所属客户端建立同样的本地附着并冻结本地移动组件
    if PC then
        self:_NotifyClientMumaPetAttach(PC, horse, PetActor)
    end
    return true
end

--- 服务端附着宠物后，通知所属客户端建立同样的「宠物→木马」本地附着。
--- 与跳楼机 ClientAttachDropTowerPet 同一套思路：木马原先只下发了玩家版附着，
--- 宠物在客户端只能靠 AttachmentReplication 兜底，本地移动组件仍在 Tick，表现为模型持续抖动。
--- @param PC UGCPlayerController_C 玩家控制器
--- @param horse AActor 目标木马
--- @param PetActor AActor 宠物
function muma_Blueprint:_NotifyClientMumaPetAttach(PC, horse, PetActor)
    if not self:HasAuthority() or not PC or not horse or not PetActor then
        return
    end
    local rpcOk, rpcError = pcall(function()
        UnrealNetwork.CallUnrealRPC(PC, PC, "FWDRPC_Call", "ClientAttachMumaPet",
            self, horse, PetActor,
            PET_HORSE_RELATIVE_LOCATION.X, PET_HORSE_RELATIVE_LOCATION.Y, PET_HORSE_RELATIVE_LOCATION.Z,
            PET_HORSE_RELATIVE_ROTATION.Pitch, PET_HORSE_RELATIVE_ROTATION.Yaw, PET_HORSE_RELATIVE_ROTATION.Roll)
    end)
    if not rpcOk then
        ugcprint("【muma_Blueprint+_NotifyClientMumaPetAttach】错误: 宠物附着RPC发送失败 Error=" .. tostring(rpcError))
    end
end

--- 启动木马流程：首个玩家启动运动并附着，后续玩家仅附着
function muma_Blueprint:StartAllTimers(PC)
    if PC and self._RidingPlayers and self._RidingPlayers[PC] then
        --[[ output log disabled ]]
        return
    end
    -- 首个玩家启动旋转运动，后续不再重复启动
    if not self._MotionStarted then
        --[[ output log disabled ]]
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
        --[[ output log disabled ]]
    end

    -- 每个玩家选一匹空闲木马
    local horse = self:_GetRandomUnoccupiedHorse()
    if not horse then
        if (self._PlayerCount or 0) <= 0 and self._MotionStarted then
            self:StopAllTimers()
        end
        --[[ output log disabled ]]
        return
    end
    --[[ output log disabled ]]

    if not PC then
        local AllPCs = UGCGameSystem.GetAllPlayerController()
        if #AllPCs > 0 then
            PC = AllPCs[1]
        end
    end

    if PC then
        local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(PC)
        if Pawn then
            --[[ output log disabled ]]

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
                --[[ output log disabled ]]
            end

            -- 保留视角旋转输入，只锁定角色移动，避免客户端附着时视角抖动。
            PC:ResetIgnoreLookInput()
            PC:SetIgnoreMoveInput(true)

            -- 禁用 Pawn 的 TurnInPlace 系统
            if Pawn.UseTurniinPlace ~= nil then
                Pawn.UseTurniinPlace = false
                --[[ output log disabled ]]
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
            --[[ output log disabled ]]

            -- 禁用移动组件
            if Pawn.CharacterMovement then
                Pawn.CharacterMovement:SetMovementMode(0)
                Pawn.CharacterMovement.GravityScale = 0
                Pawn.CharacterMovement.bOrientRotationToMovement = false
            end

            -- 关闭碰撞并附着到木马
            Pawn:SetActorEnableCollision(false)
            Pawn:SetReplicateMovement(false)
            Pawn:K2_AttachToActor(horse, nil, 2, 2, 1, false) -- ScaleRule=1(KeepWorld)：木马缩放不得写进人物 Actor
            Pawn:K2_SetActorRelativeLocation(PAWN_HORSE_RELATIVE_LOCATION, false, nil, false)
            Pawn:K2_SetActorRelativeRotation(PAWN_HORSE_RELATIVE_ROTATION, false, nil, false)

            self:_MarkHorseOccupied(horse)
            self._PlayerHorse[PC] = horse
            self._RidingPlayers[PC] = true
            self._PlayerCount = (self._PlayerCount or 0) + 1
            RideOccupancyManager.RegisterPlayer("Muma", self, PC)
            self:_NotifyClientMumaAttach(PC, horse)
            --[[ output log disabled ]]

            -- ======== 附着宠物到同一匹木马 ========
            local PetActor = RidePetSelector.GetSelectedPetActor(PC, true)
            if PetActor then
                local PetAttachOk = self:AttachPetToHorse(PetActor, horse, PC)
                if PetAttachOk then
                    self._PlayerPetHorse[PC] = horse
                    self._PlayerPetActor[PC] = PetActor
                    -- 首个玩家的宠物记录到单引用（用于SeatLockTimer）
                    if not self._AttachedPet then
                        self._AttachedPet = PetActor
                        self._PetHorse = horse
                    end
                    --[[ output log disabled ]]
                else
                    ugcprint("muma_Blueprint: 宠物附着到木马失败，回退到玩家")
                    RidePetSelector.AttachPetToPlayer(PetActor, Pawn, 80)
                    self._PlayerPetActor[PC] = PetActor
                    if not self._AttachedPet then
                        self._AttachedPet = PetActor
                    end
                end
            else
                --[[ output log disabled ]]
            end
        else
            --[[ output log disabled ]]
        end
    else
        --[[ output log disabled ]]
    end
end

--- 启动木马流程并指定木马序号（GM调试用）
function muma_Blueprint:StartAllTimersByIndex(PC, horseIndex)
    if PC and self._RidingPlayers and self._RidingPlayers[PC] then
        --[[ output log disabled ]]
        return
    end
    -- 首个玩家启动旋转运动，后续不再重复启动
    if not self._MotionStarted then
        --[[ output log disabled ]]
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
        --[[ output log disabled ]]
    end

    -- 根据序号选择指定木马
    if not self.HorseList or not self.HorseList[horseIndex] then
        --[[ output log disabled ]]
        return
    end
    local horse = self.HorseList[horseIndex].Actor
    if self._OccupiedHorses and self._OccupiedHorses[horse] then
        --[[ output log disabled ]]
        return
    end
    --[[ output log disabled ]]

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
                --[[ output log disabled ]]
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
            Pawn:K2_AttachToActor(horse, nil, 2, 2, 1, false) -- ScaleRule=1(KeepWorld)：木马缩放不得写进人物 Actor
            Pawn:K2_SetActorRelativeLocation(PAWN_HORSE_RELATIVE_LOCATION, false, nil, false)
            Pawn:K2_SetActorRelativeRotation(PAWN_HORSE_RELATIVE_ROTATION, false, nil, false)

            self:_MarkHorseOccupied(horse)
            self._PlayerHorse[PC] = horse
            self._RidingPlayers[PC] = true
            self._PlayerCount = (self._PlayerCount or 0) + 1
            RideOccupancyManager.RegisterPlayer("Muma", self, PC)
            self:_NotifyClientMumaAttach(PC, horse)
            --[[ output log disabled ]]

            -- 附着宠物到同一匹木马
            local PetActor = RidePetSelector.GetSelectedPetActor(PC, true)
            if PetActor then
                local PetAttachOk = self:AttachPetToHorse(PetActor, horse, PC)
                if PetAttachOk then
                    self._PlayerPetHorse[PC] = horse
                    self._PlayerPetActor[PC] = PetActor
                    if not self._AttachedPet then
                        self._AttachedPet = PetActor
                        self._PetHorse = horse
                    end
                    --[[ output log disabled ]]
                else
                    ugcprint("muma_Blueprint: 宠物附着到木马失败，回退到玩家")
                    RidePetSelector.AttachPetToPlayer(PetActor, Pawn, 80)
                    self._PlayerPetActor[PC] = PetActor
                    if not self._AttachedPet then
                        self._AttachedPet = PetActor
                    end
                end
            else
                --[[ output log disabled ]]
            end
        else
            --[[ output log disabled ]]
        end
    else
        --[[ output log disabled ]]
    end
end

--- 停止木马流程：减速→停止
function muma_Blueprint:StopAllTimers()
    for PC, _ in pairs(self._RidingPlayers or {}) do
        RideOccupancyManager.UnregisterPlayer(PC, self)
    end
    if self.Phase == "accelerating" or self.Phase == "maintaining" then
        --[[ output log disabled ]]
        self.Phase = "decelerating"
        self.PhaseElapsed = 0
    else
        self.Phase = "maintaining_min"
        self.PhaseElapsed = 0
        self.CurrentSpeed = MIN_SPEED
        self.bIsRunning = true
        self._MotionStarted = true
        --[[ output log disabled ]]
    end
    self:StopSeatLockTimer()

    -- 销毁 Debug 3D UI 标记
    if self.PawnHorse and self.InstanceIndex then
        UGCWidgetManagerSystem.RemoveObjectPositionUI(self.PawnHorse, self.InstanceIndex)
        self.InstanceIndex = nil
        --[[ output log disabled ]]
    end

    -- Cylinder 从马分离
    if self.CylinderAttached and self.CylinderActor then
        self.CylinderActor:K2_DetachFromActor(1, 1, 1)
        --[[ output log disabled ]]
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
            RidePetSelector.RestorePawnScale(Pawn) -- 下车还原人物体型，防止木马缩放累积放大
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
            --[[ output log disabled ]]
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
    --[[ output log disabled ]]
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
                Pawn:K2_AttachToActor(Horse, nil, 2, 2, 1, true) -- ScaleRule=1(KeepWorld)：客户端重附着同样保持世界缩放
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
        --[[ output log disabled ]]
        return
    end
    local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(PC)
    if not Pawn then return end
    
    -- 每个玩家选一匹空闲木马
    local horse = self:_GetRandomUnoccupiedHorse()
    if not horse then
        --[[ output log disabled ]]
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
            Pawn:K2_AttachToActor(horse, nil, 2, 2, 1, false) -- ScaleRule=1(KeepWorld)：木马缩放不得写进人物 Actor
            Pawn:K2_SetActorRelativeLocation(PAWN_HORSE_RELATIVE_LOCATION, false, nil, false)
            Pawn:K2_SetActorRelativeRotation(PAWN_HORSE_RELATIVE_ROTATION, false, nil, false)
            attachSuccess = true
            
            -- 附着宠物到同一匹木马
            local PetActor = RidePetSelector.GetSelectedPetActor(PC, true)
            if PetActor then
                local PetAttachOk = self:AttachPetToHorse(PetActor, horse, PC)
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
        pcall(function() require("Script.Common.Utils.TaskCenterServer").RecordEvent(PC, "ride", 1) end)
        self._PlayerCount = (self._PlayerCount or 0) + 1
        RideOccupancyManager.RegisterPlayer("Muma", self, PC)
        self:_NotifyClientMumaAttach(PC, horse)
        --[[ output log disabled ]]

    end
end

--- 玩家离开木马
function muma_Blueprint:LeavePlayer(PC)
    if not PC then return end
    local wasRegistered = (self._RidingPlayers and self._RidingPlayers[PC]) or (self._PlayerHorse and self._PlayerHorse[PC])
    RideOccupancyManager.UnregisterPlayer(PC, self)
    if not wasRegistered then
        --[[ output log disabled ]]
        return
    end
    self._RidingPlayers = self._RidingPlayers or {}
    self._RidingPlayers[PC] = nil
    self._PlayerCount = math.max(0, (self._PlayerCount or 0) - 1)
    --[[ output log disabled ]]

    local DismountLoc = RidePetSelector.GetDismountLocation("Carousel")
    self:_NotifyClientMumaDetach(PC, DismountLoc)
    
    -- 清理木马占位标记
    self:_UnmarkHorseOccupied(self._PlayerHorse[PC])
    self:_UnmarkHorseOccupied(self._PlayerPetHorse[PC])
    self._PlayerHorse[PC] = nil
    self._PlayerPetHorse[PC] = nil
    -- 先取出缓存的宠物再清表：GetSelectedPetActor 依赖 PC._currentPetActor，
    -- 取不到时用它兜底，否则宠物会一直挂在木马上、_RideLocked 永不复位（表现为永久不跟随）
    local CachedPetActor = self._PlayerPetActor[PC]
    self._PlayerPetActor[PC] = nil

    -- 立即解除玩家吸附并传送
    PC:SetIgnoreLookInput(false)
    PC:SetIgnoreMoveInput(false)
    local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(PC)
    if Pawn then
        Pawn:K2_DetachFromActor(1, 1, 1)
        RidePetSelector.RestorePawnScale(Pawn) -- 下车还原人物体型，防止木马缩放累积放大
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
        --[[ output log disabled ]]
    end

    -- 立即分离该玩家的宠物并传送
    local PetActor = RidePetSelector.GetSelectedPetActor(PC) or CachedPetActor
    if PetActor then
        RidePetSelector.DetachPet(PetActor)
        PetActor:K2_SetActorLocation(DismountLoc, false, nil, true)
        --[[ output log disabled ]]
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
        --[[ output log disabled ]]
    end
    
    -- 没有玩家了→停止木马
    if self._PlayerCount <= 0 then
        self:StopAllTimers()
    end
end

return muma_Blueprint
