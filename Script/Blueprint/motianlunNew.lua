---@class motianlunNew_C:AActor
---@field UGCMotion UUGCMotionComponent
---@field StaticMesh UStaticMeshComponent
---@field DefaultSceneRoot1 USceneComponent
---@field Phase FString
---@field PhaseElapsed float
---@field CurrentSpeed float
---@field AccumulatedYaw float
---@field bIsRunning bool
--Edit Below--
local motianlunNew = {}
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具
local RidePetSelector = require("Script.Common.Ride.RidePetSelector")
local RideOccupancyManager = require("Script.Common.Ride.RideOccupancyManager")

local ACCEL_DURATION = 5.0       -- 加速时间（秒）
local DECEL_DURATION = 5.0       -- 减速时间（秒）
local MAX_SPEED = 15.0           -- 匀速阶段角速度（度/秒），匹配原蓝图Motion0的 Angular Y=15
local PAWN_SEAT_LOCK_INTERVAL = 0.05
local PAWN_CABIN_RELATIVE_LOCATION = {X=15.201844, Y=402.313110, Z=12.854416}
local PAWN_CABIN_RELATIVE_ROTATION = {Roll=0, Pitch=0, Yaw=90}

-- 字段预初始化
motianlunNew._MotionStarted = false
motianlunNew.bIsRunning = false
motianlunNew.Phase = "idle"
motianlunNew.PhaseElapsed = 0
motianlunNew.CurrentSpeed = 0
motianlunNew.AccumulatedYaw = 0
motianlunNew.PawnAttached = false
motianlunNew.AttachedPawn = nil
motianlunNew.AttachedPC = nil
motianlunNew._RootComp = nil
motianlunNew._SavedPawnLocation = nil
motianlunNew._SavedPawnRotation = nil
motianlunNew._SeatLockTimer = nil
motianlunNew._AttachedPet = nil  -- 当前附着的宠物 Actor
motianlunNew._PlayerCount = 0   -- 当前摩天轮内玩家数量
motianlunNew._JoinedPlayers = {}  -- 已加入的玩家表 PC → {Pawn, Cabin, petActor, petRelativeLoc, petRelativeRot}
motianlunNew._RidingPlayers = {}

-- ====== 实例初始化 ======

function motianlunNew:ReceiveBeginPlay()
    -- 乘员与轿厢占用必须按 Actor 实例初始化，避免类表在多个实例间共享状态。
    self._JoinedPlayers = {}
    self._RidingPlayers = {}
    self._PlayerCabin = {}       -- PC -> Cabin
    self._OccupiedCabins = {}    -- Cabin -> PC
    self._PlayerCount = 0
    self.PawnAttached = false
    self.AttachedPawn = nil
    self.AttachedPC = nil
    self._AttachedPet = nil
    self.Phase = "maintaining"
    self.PhaseElapsed = 0
    self.CurrentSpeed = MAX_SPEED
    self.AccumulatedYaw = 0
    self._MotionStarted = true
    self.bIsRunning = true
    self:SetActorTickEnabled(true)  -- 启用Tick，确保ReceiveTick运行
    self:SetReplicateMovement(false)  -- 关闭movement复制，防止服务端覆盖客户端旋转
    self._InitialRotation = self:K2_GetActorRotation()  -- 保存初始世界旋转，用于绝对旋转叠加
    self:StartCabinMotion()
    ugcprint(string.format("motianlunNew: ReceiveBeginPlay 完成，Phase=maintaining 持续旋转 Pitch=%.1f Yaw=%.1f Roll=%.1f",
        self._InitialRotation.Pitch, self._InitialRotation.Yaw, self._InitialRotation.Roll))
end

-- ====== 辅助：动态获取所有轿厢 ======

--- 获取所有附加的子Actor中具有 UGCMotion 组件的轿厢
function motianlunNew:GetCabinList()
    local Cabins = {}
    local Attached = self:GetAttachedActors()
    for _, Actor in pairs(Attached) do
        if Actor.UGCMotion then
            table.insert(Cabins, Actor)
        end
    end
    return Cabins
end

--- 为玩家随机预留一个未占用轿厢。同一玩家重复请求时返回原轿厢。
function motianlunNew:ReserveRandomCabin(PC)
    if not PC then
        return nil
    end
    self._PlayerCabin = self._PlayerCabin or {}
    self._OccupiedCabins = self._OccupiedCabins or {}
    local existingCabin = self._PlayerCabin[PC]
    if existingCabin and self._OccupiedCabins[existingCabin] == PC then
        ugcprint("【motianlunNew+ReserveRandomCabin】重复请求沿用原轿厢: PC=" .. tostring(PC) .. ", Cabin=" .. tostring(existingCabin))
        return existingCabin
    end

    local candidates = {}
    for _, cabin in ipairs(self:GetCabinList()) do
        if not self._OccupiedCabins[cabin] then
            table.insert(candidates, cabin)
        end
    end
    if #candidates == 0 then
        ugcprint("【motianlunNew+ReserveRandomCabin】错误: 没有空闲轿厢, PC=" .. tostring(PC))
        return nil
    end
    local cabin = candidates[math.random(1, #candidates)]
    self._PlayerCabin[PC] = cabin
    self._OccupiedCabins[cabin] = PC
    ugcprint("【motianlunNew+ReserveRandomCabin】随机分配空闲轿厢: PC=" .. tostring(PC)
        .. ", Cabin=" .. tostring(cabin) .. ", CandidateCount=" .. tostring(#candidates))
    return cabin
end

--- 释放指定玩家占用的轿厢。
function motianlunNew:ReleasePlayerCabin(PC, reason)
    self._PlayerCabin = self._PlayerCabin or {}
    self._OccupiedCabins = self._OccupiedCabins or {}
    local cabin = self._PlayerCabin[PC]
    if not cabin and self._JoinedPlayers and self._JoinedPlayers[PC] then
        cabin = self._JoinedPlayers[PC].Cabin
    end
    if cabin and self._OccupiedCabins[cabin] == PC then
        self._OccupiedCabins[cabin] = nil
    end
    self._PlayerCabin[PC] = nil
    ugcprint("【motianlunNew+ReleasePlayerCabin】释放玩家轿厢: PC=" .. tostring(PC)
        .. ", Cabin=" .. tostring(cabin) .. ", Reason=" .. tostring(reason))
    return cabin ~= nil
end

--- 启动座位锁定定时器：高频纠正玩家/宠物相对轿厢位姿，防止飞出
function motianlunNew:StartSeatLockTimer()
    --[[ output log disabled ]]
    if self._SeatLockTimer then
        --[[ output log disabled ]]
        UGCGameSystem.ClearTimer(self, self._SeatLockTimer)
        self._SeatLockTimer = nil
    else
        --[[ output log disabled ]]
    end
    self._SeatLockTimer = UGCGameSystem.SetTimer(self, function()
        -- 遍历所有已加入玩家，锁定每个玩家及其宠物到对应轿厢
        for PC, PlayerData in pairs(self._JoinedPlayers or {}) do
            local Pawn = PlayerData.Pawn
            if Pawn then
                -- bTeleport=true，跳过碰撞累计，避免高速旋转时位置漂移
                Pawn:K2_SetActorRelativeLocation(PAWN_CABIN_RELATIVE_LOCATION, false, nil, true)
                Pawn:K2_SetActorRelativeRotation(PAWN_CABIN_RELATIVE_ROTATION, false, nil, true)
            end
            -- 同步宠物相对位姿，防止 AI/复制/惯性导致飞出
            if PlayerData.petActor and PlayerData.petRelativeLoc then
                PlayerData.petActor:K2_SetActorRelativeLocation(PlayerData.petRelativeLoc, false, nil, true)
                if PlayerData.petRelativeRot then
                    PlayerData.petActor:K2_SetActorRelativeRotation(PlayerData.petRelativeRot, false, nil, true)
                end
            end
        end
    end, PAWN_SEAT_LOCK_INTERVAL, true)
    --[[ output log disabled ]]
end

function motianlunNew:StopSeatLockTimer()
    if self._SeatLockTimer then
        UGCGameSystem.ClearTimer(self, self._SeatLockTimer)
        self._SeatLockTimer = nil
        --[[ output log disabled ]]
    end
end

-- ====== ReceiveTick 状态机（替代 UGCMotion 的加速/匀速/减速） ======

--- 每帧驱动旋转状态机 + 应用局部旋转
function motianlunNew:ReceiveTick(DeltaTime)
    LimitedLog.UpdateState(self, "ReceiveTick_Rotation", self.Phase)
    -- 调试：首次进入打印确认
    if not self._TickLogCount then
        self._TickLogCount = 0
        --[[ output log disabled ]]
    end
    self._TickLogCount = self._TickLogCount + 1

    -- 更新 Phase 状态机
    if self.Phase == "accelerating" then
        self.PhaseElapsed = self.PhaseElapsed + DeltaTime
        local t = math.min(self.PhaseElapsed / ACCEL_DURATION, 1.0)
        self.CurrentSpeed = MAX_SPEED * t
        if t >= 1.0 then
            self.Phase = "maintaining"
            self.PhaseElapsed = 0
            --[[ output log disabled ]]
        end
    elseif self.Phase == "maintaining" then
        self.CurrentSpeed = MAX_SPEED
    elseif self.Phase == "decelerating" then
        self.PhaseElapsed = self.PhaseElapsed + DeltaTime
        local t = math.min(self.PhaseElapsed / DECEL_DURATION, 1.0)
        self.CurrentSpeed = MAX_SPEED * (1 - t)
        if t >= 1.0 then
            self.Phase = "idle"
            self.PhaseElapsed = 0
            self.CurrentSpeed = 0
            self.bIsRunning = false
            self._MotionStarted = false
            --[[ output log disabled ]]
        end
    end

    -- 应用旋转：UGCMotion Motion0 驱动主轮旋转（Angular Y=15°/s），不再由ReceiveTick手动控制
    -- 仅保留 PhaseElapsed/CurrentSpeed 状态机供 UI/复制使用
    if self.CurrentSpeed ~= 0 then
        if self._TickLogCount % 60 == 0 then
            local CurRot = self:K2_GetActorRotation()
            --[[ output log disabled ]]


        end
    end
end

--- 清理 UGCMotion 上的运动器（保留给轿厢和12号测试用，Motion0/1/2不再由ResetWheelMotion管理）
function motianlunNew:ResetWheelMotion()
    if not self.UGCMotion then
        return
    end
    self.UGCMotion:PauseMotion(0)
    self.UGCMotion:PauseMotion(1)
    self.UGCMotion:PauseMotion(2)
    --[[ output log disabled ]]
end

-- ====== 轿厢运动器接口 ======

--- 启动轿厢运动器：启动 Motion0（主轮旋转，Angular Y=15°/s）
function motianlunNew:StartCabinMotion()
    if not self.UGCMotion then
        ugcprint("motianlunNew: 错误 - UGCMotion 为nil，无法启动运动器")
        return
    end
    self.UGCMotion:ResetMotion(0)
    self.UGCMotion:StartMotion(0)
    --[[ output log disabled ]]
end

--- 停止轿厢运动器：暂停 Motion0
function motianlunNew:StopCabinMotion()
    if not self.UGCMotion then
        return
    end
    self.UGCMotion:PauseMotion(0)
    --[[ output log disabled ]]
end

--- 重置轿厢运动器：重置 Motion0
function motianlunNew:ResetCabinMotion()
    if not self.UGCMotion then
        return
    end
    self.UGCMotion:ResetMotion(0)
    --[[ output log disabled ]]
end

-- ====== 12号运动器测试接口 ======

--- 启动12号运动器（测试用）
function motianlunNew:StartMotion12()
    if not self.UGCMotion then
        ugcprint("motianlunNew: 错误 - UGCMotion 为nil!")
        return
    end
    self.UGCMotion:ResetMotion(12)
    self.UGCMotion:StartMotion(12)
    --[[ output log disabled ]]
end

--- 停止12号运动器（测试用）
function motianlunNew:StopMotion12()
    if not self.UGCMotion then
        return
    end
    self.UGCMotion:PauseMotion(12)
    --[[ output log disabled ]]
end

-- ====== 1号/2号运动器独立控制（GM调试用） ======

--- 启动1号运动器（加速）
function motianlunNew:StartMotion1()
    if not self.UGCMotion then
        ugcprint("motianlunNew: 错误 - UGCMotion 为nil!")
        return
    end
    self.UGCMotion:ResetMotion(1)
    self.UGCMotion:StartMotion(1)
    --[[ output log disabled ]]
end

--- 停止1号运动器
function motianlunNew:StopMotion1()
    if not self.UGCMotion then
        return
    end
    self.UGCMotion:PauseMotion(1)
    --[[ output log disabled ]]
end

--- 启动2号运动器（减速）
function motianlunNew:StartMotion2()
    if not self.UGCMotion then
        ugcprint("motianlunNew: 错误 - UGCMotion 为nil!")
        return
    end
    self.UGCMotion:ResetMotion(2)
    self.UGCMotion:StartMotion(2)
    --[[ output log disabled ]]
end

--- 停止2号运动器
function motianlunNew:StopMotion2()
    if not self.UGCMotion then
        return
    end
    self.UGCMotion:PauseMotion(2)
    --[[ output log disabled ]]
end

-- ====== 整体控制 ======

--- 启动全部（摩天轮+轿厢+定时切换）
function motianlunNew:StartAllTimers(PC)
    --[[ output log disabled ]]
    self._JoinedPlayers = self._JoinedPlayers or {}
    if PC and self._JoinedPlayers[PC] then
        --[[ output log disabled ]]
        return
    end
    -- 双检查：_MotionStarted（Lua字段）+ bIsRunning（蓝图属性，客户端可见）
    -- 如果已在运行中，则转为加入模式（JoinPlayer），确保后续玩家能分配到空轿厢
    local hasRiders = (self._PlayerCount or 0) > 0 or next(self._JoinedPlayers or {}) ~= nil
    if (self._MotionStarted or self.bIsRunning) and hasRiders then
        --[[ output log disabled ]]

        self:JoinPlayer(PC)
        return
    end
    if not self.UGCMotion then
        ugcprint("motianlunNew: 错误 - UGCMotion 为nil!")
        return
    end

    -- 立即标记运行状态，防止并发RPC重入；主轮已在空载状态持续旋转
    self._MotionStarted = true
    self.bIsRunning = true

    -- 启动 ReceiveTick 状态机；空载已运行时保持匀速，不重置主轮旋转
    self.Phase = "maintaining"
    self.PhaseElapsed = 0
    self.CurrentSpeed = MAX_SPEED
    self.AccumulatedYaw = self.AccumulatedYaw or 0
    --[[ output log disabled ]]

    self:StartCabinMotion()
    self:StartMotion12()
    --[[ output log disabled ]]

    -- ======== 玩家附着到轿厢 ========
    local ok, err = pcall(function()
        if not PC then
            local AllPCs = UGCGameSystem.GetAllPlayerController()
            if #AllPCs == 0 then return end
            PC = AllPCs[1]
        end
        local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(PC)
        if not Pawn then return end

        local Cabin = self:ReserveRandomCabin(PC)
        if not Cabin then return end

        -- 先释放玩家在其他设施中的占用，再开始本设施的附着。
        RideOccupancyManager.RegisterPlayer("Motianlun", self, PC)

        self.AttachedPC = PC
        self.AttachedPawn = Pawn
        self._SavedPawnLocation = Pawn:K2_GetActorLocation()
        self._SavedPawnRotation = Pawn:K2_GetActorRotation()

        PC:SetIgnoreLookInput(true)
        PC:SetIgnoreMoveInput(true)

        if Pawn.CharacterMovement then
            Pawn.CharacterMovement:SetMovementMode(0)
            Pawn.CharacterMovement.GravityScale = 0
            Pawn.CharacterMovement.bOrientRotationToMovement = false
        end

        Pawn:SetActorEnableCollision(false)
        Pawn:SetReplicateMovement(false)
        Pawn:K2_AttachToActor(Cabin, nil, 0, 0, 1, true)
        Pawn:K2_SetActorRelativeLocation(PAWN_CABIN_RELATIVE_LOCATION, false, nil, false)
        Pawn:K2_SetActorRelativeRotation(PAWN_CABIN_RELATIVE_ROTATION, false, nil, false)
        --[[ output log disabled ]]

        self.PawnAttached = true
        self:StartSeatLockTimer()
        --[[ output log disabled ]]

        -- ======== 记录到已加入玩家表 ========
        -- 仅当附着成功时才写入宠物锁定字段，避免定时器把失败/回退宠物错锁到轿厢相对坐标
        local PlayerPetRelativeLoc = nil
        local PlayerPetRelativeRot = nil
        local LockedPetActor = nil

        -- ======== 附着已选宠物到轿厢（与玩家位置错开一点偏移，避免重叠） ========
        local PetActor = RidePetSelector.GetSelectedPetActor(PC, true)
        if PetActor then
            -- 先计算宠物相对轿厢的偏移位置（在玩家位置的侧后方），使附着时立即与玩家错开
            local yawRad = math.rad(PAWN_CABIN_RELATIVE_ROTATION.Yaw)
            local tryPetRelativeLoc = {
                X = PAWN_CABIN_RELATIVE_LOCATION.X - math.sin(yawRad) * 30,
                Y = PAWN_CABIN_RELATIVE_LOCATION.Y + math.cos(yawRad) * 30,
                Z = PAWN_CABIN_RELATIVE_LOCATION.Z + 10,
            }
            local tryPetRelativeRot = PAWN_CABIN_RELATIVE_ROTATION
            local AttachOk = RidePetSelector.AttachPetToFerrisWheel(PetActor, Pawn, Cabin, tryPetRelativeLoc, tryPetRelativeRot)
            if AttachOk then
                LockedPetActor = PetActor
                PlayerPetRelativeLoc = tryPetRelativeLoc
                PlayerPetRelativeRot = tryPetRelativeRot
                self._AttachedPet = PetActor
                self._PetRelativeLoc = PlayerPetRelativeLoc
                self._PetRelativeRot = PlayerPetRelativeRot
                --[[ output log disabled ]]

            else
                ugcprint("motianlunNew: 宠物附着轿厢失败，不写入座位锁定宠物字段")
            end
        else
            --[[ output log disabled ]]
        end

        -- 将玩家记录到已加入玩家表
        self._JoinedPlayers[PC] = {
            Pawn = Pawn,
            Cabin = Cabin,
            petActor = LockedPetActor,
            petRelativeLoc = PlayerPetRelativeLoc,
            petRelativeRot = PlayerPetRelativeRot,
        }
        self._RidingPlayers[PC] = true
        self._PlayerCount = (self._PlayerCount or 0) + 1
    end)
    if not ok then
        if PC and not self._JoinedPlayers[PC] then
            self:ReleasePlayerCabin(PC, "StartAllTimersAttachFailed")
            RideOccupancyManager.UnregisterPlayer(PC, self)
        end
        ugcprint("motianlunNew: 附着失败 " .. tostring(err))
    end
    if not PC or not self._JoinedPlayers[PC] then
        --[[ output log disabled ]]
        self:StopAllTimers()
    end
end

--- 后续玩家加入摩天轮（不启动运动，仅附着到轿厢）
function motianlunNew:JoinPlayer(PC)
    if not PC then return end
    self._JoinedPlayers = self._JoinedPlayers or {}
    if self._JoinedPlayers[PC] then
        --[[ output log disabled ]]
        return
    end
    -- 安全检查：摩天轮必须已在运行中才允许加入
    if not self._MotionStarted and not self.bIsRunning then
        --[[ output log disabled ]]
        return
    end
    local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(PC)
    if not Pawn then return end
    
    local Cabin = self:ReserveRandomCabin(PC)
    if not Cabin then return end

    -- 先释放玩家在其他设施中的占用，再开始本设施的附着。
    RideOccupancyManager.RegisterPlayer("Motianlun", self, PC)
    
    local joinOk, joinError = pcall(function()
        PC:SetIgnoreLookInput(true)
        PC:SetIgnoreMoveInput(true)
        if Pawn.CharacterMovement then
            Pawn.CharacterMovement:SetMovementMode(0)
            Pawn.CharacterMovement.GravityScale = 0
            Pawn.CharacterMovement.bOrientRotationToMovement = false
        end
        Pawn:SetActorEnableCollision(false)
        Pawn:SetReplicateMovement(false)
        Pawn:K2_AttachToActor(Cabin, nil, 0, 0, 1, true)
        Pawn:K2_SetActorRelativeLocation(PAWN_CABIN_RELATIVE_LOCATION, false, nil, false)
        Pawn:K2_SetActorRelativeRotation(PAWN_CABIN_RELATIVE_ROTATION, false, nil, false)
        
        -- ======== 附着宠物到同一轿厢（带偏移，避免与玩家重叠） ========
        local PetActor = RidePetSelector.GetSelectedPetActor(PC, true)
        local PetRelativeLoc = nil
        local PetRelativeRot = nil
        local LockedPetActor = nil
        if PetActor then
            local yawRad = math.rad(PAWN_CABIN_RELATIVE_ROTATION.Yaw)
            local tryPetRelativeLoc = {
                X = PAWN_CABIN_RELATIVE_LOCATION.X - math.sin(yawRad) * 30,
                Y = PAWN_CABIN_RELATIVE_LOCATION.Y + math.cos(yawRad) * 30,
                Z = PAWN_CABIN_RELATIVE_LOCATION.Z + 10,
            }
            local tryPetRelativeRot = PAWN_CABIN_RELATIVE_ROTATION
            local AttachOk = RidePetSelector.AttachPetToFerrisWheel(PetActor, Pawn, Cabin, tryPetRelativeLoc, tryPetRelativeRot)
            if AttachOk then
                LockedPetActor = PetActor
                PetRelativeLoc = tryPetRelativeLoc
                PetRelativeRot = tryPetRelativeRot
                ugcprint("motianlunNew: JoinPlayer 宠物附着到轿厢成功，写入座位锁定字段")
            else
                ugcprint("motianlunNew: JoinPlayer 宠物附着到轿厢失败，回退到玩家，且不写入座位锁定宠物字段")
                RidePetSelector.AttachPetToPlayer(PetActor, Pawn, 10)
            end
        end

        -- 记录到已加入玩家表，使座位锁定定时器能锁定该玩家
        -- 仅 AttachOk 时写入 petActor/相对位姿，避免定时器错锁回退到玩家身上的宠物
        self._JoinedPlayers[PC] = {
            Pawn = Pawn,
            Cabin = Cabin,
            petActor = LockedPetActor,
            petRelativeLoc = PetRelativeLoc,
            petRelativeRot = PetRelativeRot,
        }
        self._RidingPlayers[PC] = true
        self._PlayerCount = (self._PlayerCount or 0) + 1
    end)
    if not joinOk or not self._JoinedPlayers[PC] then
        self:ReleasePlayerCabin(PC, "JoinPlayerAttachFailed")
        RideOccupancyManager.UnregisterPlayer(PC, self)
        ugcprint("【motianlunNew+JoinPlayer】错误: 玩家附着失败, PC=" .. tostring(PC) .. ", Error=" .. tostring(joinError))
        return
    end
    -- 确保座位锁定定时器已启动（可能玩家1加入时已启动，但确保覆盖所有情况）
    if not self._SeatLockTimer then
        self:StartSeatLockTimer()
    end
    --[[ output log disabled ]]
end

--- 玩家离开摩天轮
function motianlunNew:LeavePlayer(PC)
    if not PC then return end
    self._JoinedPlayers = self._JoinedPlayers or {}
    local wasRegistered = (self._RidingPlayers and self._RidingPlayers[PC])
        or self._JoinedPlayers[PC]
        or (self._PlayerCabin and self._PlayerCabin[PC])
    RideOccupancyManager.UnregisterPlayer(PC, self)
    if not wasRegistered then
        --[[ output log disabled ]]
        return
    end
    self._RidingPlayers = self._RidingPlayers or {}
    self._RidingPlayers[PC] = nil
    self._PlayerCount = math.max(0, (self._PlayerCount or 0) - 1)
    self:ReleasePlayerCabin(PC, "LeavePlayer")
    --[[ output log disabled ]]
    
    -- 恢复该玩家控制
    pcall(function()
        PC:SetIgnoreLookInput(false)
        PC:SetIgnoreMoveInput(false)
        local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(PC)
        if Pawn then
            Pawn:K2_DetachFromActor(1, 1, 1)
            Pawn:K2_SetActorLocation(
                { X = 17629.437500, Y = 36343.656250, Z = 913.724670 },
                false, nil, false
            )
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
        end
        
        -- 分离该玩家的宠物
        local PetActor = RidePetSelector.GetSelectedPetActor(PC)
        if PetActor then
            RidePetSelector.DetachPet(PetActor)
            local DismountLoc = RidePetSelector.GetDismountLocation("FerrisWheel")
            PetActor:K2_SetActorLocation(DismountLoc, false, nil, false)
        end
    end)
    
    -- 清除玩家状态，避免 StopAllTimers 重复操作
    if PC == self.AttachedPC then
        self.PawnAttached = false
        self.AttachedPawn = nil
        self.AttachedPC = nil
        self._SavedPawnLocation = nil
        self._SavedPawnRotation = nil
        self._AttachedPet = nil
        self._PetRelativeLoc = nil
        self._PetRelativeRot = nil
    end

    -- 从已加入玩家表中移除
    self._JoinedPlayers = self._JoinedPlayers or {}
    self._JoinedPlayers[PC] = nil
    
    -- 没有玩家了→停止摩天轮
    if self._PlayerCount <= 0 then
        self:StopAllTimers()
    end
end

--- 停止全部（摩天轮+轿厢+定时切换）
function motianlunNew:StopAllTimers()
    for PC, _ in pairs(self._RidingPlayers or {}) do
        RideOccupancyManager.UnregisterPlayer(PC, self)
    end
    local WasMotionStarted = self._MotionStarted
    local HasJoinedPlayers = next(self._JoinedPlayers or {}) ~= nil
    if not WasMotionStarted and not HasJoinedPlayers and not self._SeatLockTimer then
        return
    end
    --[[ output log disabled ]]

    self:StopSeatLockTimer()

    -- 摩天轮始终旋转：离开玩家时只清理乘坐状态，不暂停主轮Motion0
    self.Phase = "maintaining"
    self.PhaseElapsed = 0
    self.CurrentSpeed = MAX_SPEED
    self._MotionStarted = true
    self.bIsRunning = true
    self:StartCabinMotion()

    -- 清理 detach _AttachedPet（_JoinedPlayers 循环中已处理，这里额外清理兜底）
    if self._AttachedPet then
        RidePetSelector.DetachPet(self._AttachedPet)
        pcall(function()
            self._AttachedPet:K2_SetActorLocation(
                { X = 17629.437500, Y = 36343.656250, Z = 913.724670 },
                false, nil, false
            )
        end)
        --[[ output log disabled ]]
        self._AttachedPet = nil
    end

    -- ======== 遍历所有已加入玩家，从轿厢分离 ========
    for PC, PlayerData in pairs(self._JoinedPlayers or {}) do
        local Pawn = PlayerData.Pawn
        if Pawn then
            Pawn:K2_DetachFromActor(1, 1, 1)
            Pawn:SetReplicateMovement(true)
            Pawn:SetActorEnableCollision(true)

            local Comps = Pawn:GetComponentsByClass(UPrimitiveComponent)
            for _, Comp in pairs(Comps) do
                Comp:SetCollisionEnabled(3)
            end

            if Pawn.CharacterMovement then
                Pawn.CharacterMovement.GravityScale = 1.0
                Pawn.CharacterMovement:SetMovementMode(1)
            end

            Pawn:K2_SetActorLocation(
                { X = 17629.437500, Y = 36343.656250, Z = 913.724670 },
                false, nil, false
            )
        end

        if PC then
            PC:SetIgnoreMoveInput(false)
            PC:SetIgnoreLookInput(false)
        end

        -- 分离该玩家的宠物
        local PetActor = PlayerData.petActor
        if PetActor then
            RidePetSelector.DetachPet(PetActor)
            PetActor:K2_SetActorLocation(
                { X = 17629.437500, Y = 36343.656250, Z = 913.724670 },
                false, nil, false
            )
        end
    end
    -- 清理状态
    self._JoinedPlayers = {}
    self._RidingPlayers = {}
    self._PlayerCabin = {}
    self._OccupiedCabins = {}
    self._PlayerCount = 0
    self.PawnAttached = false
    self.AttachedPawn = nil
    self.AttachedPC = nil
    self._SavedPawnLocation = nil
    self._SavedPawnRotation = nil
    self._AttachedPet = nil
    self._PetRelativeLoc = nil
    self._PetRelativeRot = nil
end

--- 重置到初始状态
function motianlunNew:ResetAllMotion()
    self:StopSeatLockTimer()

    self.Phase = "maintaining"
    self.PhaseElapsed = 0
    self.CurrentSpeed = MAX_SPEED
    self.AccumulatedYaw = 0
    self._MotionStarted = true
    self.bIsRunning = true

    self:ResetWheelMotion()
    self:ResetCabinMotion()
    self:StartCabinMotion()
    self:StopMotion12()

    if self.PawnAttached or self._AttachedPet then
        self:StopAllTimers()
    end
    --[[ output log disabled ]]
end

-- ====== 网络同步 ======

function motianlunNew:GetReplicatedProperties()
    return {"bIsRunning", "Phase", "PhaseElapsed", "CurrentSpeed"}
end

function motianlunNew:GetAvailableServerRPCs()
    return {
        "StartAllTimers",
        "StopAllTimers",
        "ResetAllMotion",
        "ResetWheelMotion",
        "StartCabinMotion",
        "StopCabinMotion",
        "ResetCabinMotion",
        "StartMotion12",
        "StopMotion12",
        "StartMotion1",
        "StopMotion1",
        "StartMotion2",
        "StopMotion2",
        "JoinPlayer",
        "LeavePlayer",
    }
end

return motianlunNew
