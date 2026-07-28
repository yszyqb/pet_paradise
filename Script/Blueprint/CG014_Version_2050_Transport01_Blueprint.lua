---@class CG014_Version_2050_Transport01_Blueprint_C:StaticMeshActor
---@field Phase FString
---@field PhaseElapsed float
---@field CurrentSpeed float
---@field AccumulatedZ float
---@field OriginZ float
---@field CurrentPhase int32
---@field bIsRunning bool
--Edit Below--
local CG014 = {}
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具
local RidePetSelector = require("Script.Common.Ride.RidePetSelector")
local RideOccupancyManager = require("Script.Common.Ride.RideOccupancyManager")
-- ====== 运动参数 ======
local PHASE_NAMES = {"缓慢升空", "顶端悬停", "自由落体", "暴力急刹"}
local PHASE_DURATIONS = {8.0, 2.0, 1.5, 0.5}
local TOTAL_PHASES = 4
local RISE_SPEED = 1222.5       -- 匀速上升 cm/s
local FALL_ACCEL = -6520.0      -- 自由落体加速度 cm/s²
local BRAKE_INIT_VEL = -9780.0  -- 急刹初速度 cm/s
local BRAKE_ACCEL = 19560.0     -- 急刹加速度 cm/s²
local RETURN_DURATION = 3.0     -- 平滑回归时间（秒）
-- 预计算各阶段的累计结束时间点
local PHASE_END_TIMES = {}
local accum = 0
for i = 1, TOTAL_PHASES do
    accum = accum + PHASE_DURATIONS[i]
    PHASE_END_TIMES[i] = accum
end
local TOTAL_DURATION = accum  -- 12.0
local PHASE_RUNNING = "running"
local PHASE_RISING = "rising"
local PHASE_FALLING = "falling"
local PHASE_SINGLE = "single_motion"
local PHASE_RETURNING = "returning"
local PHASE_IDLE = "idle"
-- ====== 跳楼机座椅参数 ======
local SEAT_COUNT = 8
local PAWN_SEAT_LOCK_INTERVAL = 0.05
-- ====== TiaoLouJiZuoWei1-8 的绝对世界坐标（编辑器实测座椅坐下点） ======
local SEAT_WORLD_POSITIONS = {
    { X = 24311.158203, Y = 37474.578125, Z = 841.302551 },  -- ZuoWei1 绝对世界坐标
    { X = 24466.718750, Y = 37924.351562, Z = 845.573853 },  -- ZuoWei2 绝对世界坐标
    { X = 25336.375000, Y = 38339.027344, Z = 845.551819 },  -- ZuoWei3 绝对世界坐标
    { X = 25796.457031, Y = 38169.734375, Z = 845.571411 },  -- ZuoWei4 绝对世界坐标
    { X = 26217.486328, Y = 37299.707031, Z = 845.548401 },  -- ZuoWei5 绝对世界坐标
    { X = 26052.546875, Y = 36842.835938, Z = 847.485840 },  -- ZuoWei6 绝对世界坐标
    { X = 25204.826172, Y = 36440.035156, Z = 861.210999 },  -- ZuoWei7 绝对世界坐标
    { X = 24723.421875, Y = 36591.160156, Z = 842.423218 },  -- ZuoWei8 绝对世界坐标
}
-- ====== TiaoLouJiZuoWei1-8 的绝对世界Yaw（编辑器实测座椅旋转Z） ======
local SEAT_WORLD_YAWS = {
    180.000000,  -- ZuoWei1 实测Yaw
    147.599625,  -- ZuoWei2 实测Yaw
    90.000000,  -- ZuoWei3 实测Yaw
    64.799789,  -- ZuoWei4 实测Yaw
    0.000000,  -- ZuoWei5 实测Yaw
    327.599121,  -- ZuoWei6 实测Yaw
    266.399292,  -- ZuoWei7 实测Yaw
    233.999313,  -- ZuoWei8 实测Yaw
}
-- 宠物相对座椅往右偏移的距离(cm)，方向由座椅角度计算切线方向决定
local PET_RIGHT_OFFSET = 80.0
-- 座位锁定时是否同步角色朝向，参考木马/摩天轮的相对旋转锁定，避免角色自行转向
local SYNC_PAWN_ROTATION_WHILE_LOCKED = true
-- 座位锁定详细日志间隔，避免每帧刷屏影响 PIE 性能
local SEAT_SYNC_DETAIL_LOG_INTERVAL = 30
-- 玩家坐到座椅后的朝向修正角度，当前绝对座椅Yaw已是正确朝外方向，不再额外反转
local SEAT_WORLD_YAW_OFFSET = 0.0
-- ====== atan2 兼容实现（UGS Lua 没有 math.atan2） ======
local function atan2(y, x)
    if x and x > 0 then
        return math.atan(y / x)
    elseif x and x < 0 then
        if y >= 0 then
            return math.atan(y / x) + math.pi
        else
            return math.atan(y / x) - math.pi
        end
    else -- x == 0
        if y and y > 0 then
            return math.pi / 2
        elseif y and y < 0 then
            return -math.pi / 2
        else
            return 0
        end
    end
end
-- math.deg 兼容实现（某些 UGS Lua 版本可能缺失）
local function deg(rad)
    return rad * 180 / math.pi
end
-- 规范化角度到 -180 到 180，用于避免旋转值持续超过一圈
local function normalizeYaw(yaw)
    local result = yaw
    while result > 180 do
        result = result - 360
    end
    while result < -180 do
        result = result + 360
    end
    return result
end
-- ====== 由dx/dy计算右切线方向（不依赖math.atan2） ======
local function getRightDir(dx, dy)
    local radius = math.sqrt(dx * dx + dy * dy)
    if radius > 0 then
        -- 顺时针切线 = (-sin(angle), cos(angle)) = (-dy/radius, dx/radius)
        return -dy / radius, dx / radius
    end
    return 0, 1  -- 回退：默认 +Y 方向
end
--- 构建跳楼机座椅数据，参数为编辑器实测绝对世界坐标、塔身初始坐标与座椅实测Yaw，返回运行时使用的世界坐标与朝向
---@param rawSeat table 编辑器实测座椅绝对世界坐标
---@param towerOrigin table 跳楼机塔身初始世界坐标
---@param seatYaw number 编辑器实测座椅世界Yaw
---@return table 座椅运行时数据
local function BuildSeatData(rawSeat, towerOrigin, seatYaw)
    local worldLoc = { X = rawSeat.X, Y = rawSeat.Y, Z = rawSeat.Z }
    local centerX = towerOrigin and towerOrigin.X or 0
    local centerY = towerOrigin and towerOrigin.Y or 0
    local dx = worldLoc.X - centerX
    local dy = worldLoc.Y - centerY
    local angle = atan2(dy, dx)
    local finalYaw = normalizeYaw(seatYaw or deg(angle))
    local seatData = {
        WorldLoc = worldLoc,
        RelLoc = { X = dx, Y = dy, Z = worldLoc.Z - (towerOrigin and towerOrigin.Z or 0) },
        Yaw = finalYaw,
        Angle = angle,
    }
    return seatData
end
function CG014:ReceiveBeginPlay()
    ugcprint("【CG014_跳楼机+ReceiveBeginPlay】=== 开始初始化跳楼机 ===")
    self.Phase = PHASE_IDLE
    self.PhaseElapsed = 0
    self._LastPhaseValue = PHASE_IDLE
    local BeginTowerLoc = self:K2_GetActorLocation()
    self.OriginZ = BeginTowerLoc.Z
    self._SeatWorldBaseZ = BeginTowerLoc.Z
    self:SetReplicateMovement(false)

    ugcprint(string.format("【CG014_跳楼机+ReceiveBeginPlay】OriginZ=%.1f", self.OriginZ))
    -- ====== 初始化跳楼机多人座椅系统 ======
    self.PawnAttached = false
    self.AttachedPawn = nil
    self.AttachedPC = nil
    self._PlayerCount = 0
    self._OccupiedSeats = {}
    self._PlayerSeat = {}     -- PC → 座椅序号
    self._RidingPlayers = {}
    self._PlayerPetSeat = {}  -- PC → 宠物座椅序号（宠物占用的座椅）
    self._PlayerPetActor = {} -- PC → 宠物Actor缓存（避免频繁GetSelectedPetActor导致日志刷屏）
    self._PlayerFacingOldValues = {} -- PC → 玩家骑乘前朝向参数缓存，用于下跳楼机时恢复
    self._SeatLockTimer = nil
    self._AttachedPet = nil
    self._MotionStarted = false
    -- ====== 使用 TiaoLouJiZuoWei1-8 的绝对世界坐标构建运行时座椅位置 ======
    self._SeatPositions = {}
    for i = 1, SEAT_COUNT do
        local wp = SEAT_WORLD_POSITIONS[i]
        local seatData = BuildSeatData(wp, BeginTowerLoc, SEAT_WORLD_YAWS[i])
        self._SeatPositions[i] = seatData
        ugcprint(string.format("【CG014_跳楼机+ReceiveBeginPlay】座椅%d WorldLoc=(%.1f,%.1f,%.1f) RelLocFromTower=(%.1f,%.1f,%.1f) Yaw=%.1f Angle=%.2f",
            i, seatData.WorldLoc.X, seatData.WorldLoc.Y, seatData.WorldLoc.Z, seatData.RelLoc.X, seatData.RelLoc.Y, seatData.RelLoc.Z, seatData.Yaw, seatData.Angle))
    end
    -- 确认座椅表非空
    ugcprint(string.format("【CG014_跳楼机+ReceiveBeginPlay】=== 初始化完毕：起始Z=%.1f，共%d个座椅，_SeatPositions[1]=%s ===",
        self.OriginZ, SEAT_COUNT, tostring(self._SeatPositions[1])))
end
--- 获取座椅世界坐标，参数为运行时座椅数据，返回绝对世界坐标并叠加跳楼机运行时高度差
---@param seat table 座椅运行时数据
---@return table 座椅世界坐标
function CG014:_GetSeatWorldLocation(seat)
    local TowerLoc = self:K2_GetActorLocation()
    local baseZ = self._SeatWorldBaseZ or self.OriginZ or TowerLoc.Z
    local deltaZ = TowerLoc.Z - baseZ
    local worldLoc = {
        X = seat.WorldLoc.X,
        Y = seat.WorldLoc.Y,
        Z = seat.WorldLoc.Z + deltaZ,
    }
    if not self._SeatWorldLocationLogCount then
        self._SeatWorldLocationLogCount = 0
    end
    if self._SeatWorldLocationLogCount < 8 then
        self._SeatWorldLocationLogCount = self._SeatWorldLocationLogCount + 1
        ugcprint("【CG014_跳楼机+_GetSeatWorldLocation】=== 开始计算座椅世界坐标 ===")
        ugcprint(string.format("【CG014_跳楼机+_GetSeatWorldLocation】数据: self=%s HasAuthority=%s TowerLoc=(%.1f,%.1f,%.1f) BaseZ=%.1f DeltaZ=%.1f SeatWorldBase=(%.1f,%.1f,%.1f) WorldLoc=(%.1f,%.1f,%.1f)",
            tostring(self), tostring(self:HasAuthority()), TowerLoc.X, TowerLoc.Y, TowerLoc.Z, baseZ, deltaZ, seat.WorldLoc.X, seat.WorldLoc.Y, seat.WorldLoc.Z,
            worldLoc.X, worldLoc.Y, worldLoc.Z))
        ugcprint("【CG014_跳楼机+_GetSeatWorldLocation】=== 计算座椅世界坐标完毕：成功 ===")
    else
        ugcprint("【CG014_跳楼机+_GetSeatWorldLocation】分支: 已达到详细日志上限，仅返回计算结果")
    end
    return worldLoc
end

--- 获取座椅世界旋转，参数为运行时座椅数据，返回固定轴映射下的座椅世界旋转
---@param seat table 座椅运行时数据
---@return table 座椅世界旋转
function CG014:_GetSeatWorldRotation(seat)
    local TowerRot = self:K2_GetActorRotation()
    local worldYaw = normalizeYaw((seat.Yaw or 0) + SEAT_WORLD_YAW_OFFSET)
    local worldRot = { Pitch = 0, Yaw = worldYaw, Roll = 0 }
    if not self._SeatWorldRotationLogCount then
        self._SeatWorldRotationLogCount = 0
    end
    if self._SeatWorldRotationLogCount < 8 then
        self._SeatWorldRotationLogCount = self._SeatWorldRotationLogCount + 1
        ugcprint("【CG014_跳楼机+_GetSeatWorldRotation】=== 开始计算座椅世界旋转 ===")
        ugcprint(string.format("【CG014_跳楼机+_GetSeatWorldRotation】数据: self=%s HasAuthority=%s TowerYaw=%.1f SeatYaw=%.1f YawOffset=%.1f WorldYaw=%.1f FixedAxis=true",
            tostring(self), tostring(self:HasAuthority()), TowerRot.Yaw or 0, seat.Yaw, SEAT_WORLD_YAW_OFFSET, worldRot.Yaw))
        ugcprint("【CG014_跳楼机+_GetSeatWorldRotation】=== 计算座椅世界旋转完毕：成功 ===")
    else
        ugcprint("【CG014_跳楼机+_GetSeatWorldRotation】分支: 已达到详细日志上限，仅返回计算结果")
    end
    return worldRot
end
--- 设置玩家骑乘期间的朝向保护参数，参数为玩家 Pawn，返回旧参数缓存
---@param Pawn AActor 玩家角色
---@return table 旧朝向参数缓存
function CG014:_ApplyPawnRideFacingLock(Pawn)
    ugcprint(string.format("【CG014_跳楼机+_ApplyPawnRideFacingLock】=== 开始设置玩家朝向保护 Pawn=%s ===", tostring(Pawn)))
    ugcprint(string.format("【CG014_跳楼机+_ApplyPawnRideFacingLock】数据: self=%s HasAuthority=%s", tostring(self), tostring(self:HasAuthority())))
    local oldValues = {}
    if Pawn then
        ugcprint("【CG014_跳楼机+_ApplyPawnRideFacingLock】分支: Pawn有效")
        oldValues.UseTurniinPlace = Pawn.UseTurniinPlace
        oldValues.bShouldDisableFaceRotation = Pawn.bShouldDisableFaceRotation
        oldValues.SmoothRotateMeshYawSpeed = Pawn.SmoothRotateMeshYawSpeed
        oldValues.bIsSkipCheckMeshRotate = Pawn.bIsSkipCheckMeshRotate
        if Pawn.UseTurniinPlace ~= nil then Pawn.UseTurniinPlace = false; ugcprint("【CG014_跳楼机+_ApplyPawnRideFacingLock】分支: 禁用UseTurniinPlace") else ugcprint("【CG014_跳楼机+_ApplyPawnRideFacingLock】分支: 无UseTurniinPlace") end
        if Pawn.bShouldDisableFaceRotation ~= nil then Pawn.bShouldDisableFaceRotation = true; ugcprint("【CG014_跳楼机+_ApplyPawnRideFacingLock】分支: 禁用FaceRotation") else ugcprint("【CG014_跳楼机+_ApplyPawnRideFacingLock】分支: 无FaceRotation字段") end
        if Pawn.SmoothRotateMeshYawSpeed ~= nil then Pawn.SmoothRotateMeshYawSpeed = 0; ugcprint("【CG014_跳楼机+_ApplyPawnRideFacingLock】分支: 关闭平滑转向") else ugcprint("【CG014_跳楼机+_ApplyPawnRideFacingLock】分支: 无平滑转向字段") end
        if Pawn.bIsSkipCheckMeshRotate ~= nil then Pawn.bIsSkipCheckMeshRotate = true; ugcprint("【CG014_跳楼机+_ApplyPawnRideFacingLock】分支: 跳过Mesh旋转检查") else ugcprint("【CG014_跳楼机+_ApplyPawnRideFacingLock】分支: 无Mesh旋转检查字段") end
        ugcprint("【CG014_跳楼机+_ApplyPawnRideFacingLock】=== 设置玩家朝向保护完毕：成功 ===")
    else
        ugcprint("【CG014_跳楼机+_ApplyPawnRideFacingLock】分支: Pawn为空")
        ugcprint("【CG014_跳楼机+_ApplyPawnRideFacingLock】=== 设置玩家朝向保护完毕：失败-Pawn为空 ===")
    end
    return oldValues
end
--- 恢复玩家骑乘前的朝向保护参数，参数为玩家 Pawn 与旧参数缓存，无返回值
---@param Pawn AActor 玩家角色
---@param oldValues table 旧朝向参数缓存
function CG014:_RestorePawnRideFacingLock(Pawn, oldValues)
    ugcprint(string.format("【CG014_跳楼机+_RestorePawnRideFacingLock】=== 开始恢复玩家朝向保护 Pawn=%s oldValues=%s ===", tostring(Pawn), tostring(oldValues)))
    ugcprint(string.format("【CG014_跳楼机+_RestorePawnRideFacingLock】数据: self=%s HasAuthority=%s", tostring(self), tostring(self:HasAuthority())))
    if Pawn and oldValues then
        ugcprint("【CG014_跳楼机+_RestorePawnRideFacingLock】分支: Pawn和缓存有效")
        if oldValues.UseTurniinPlace ~= nil then Pawn.UseTurniinPlace = oldValues.UseTurniinPlace; ugcprint("【CG014_跳楼机+_RestorePawnRideFacingLock】分支: 恢复UseTurniinPlace") else ugcprint("【CG014_跳楼机+_RestorePawnRideFacingLock】分支: 无UseTurniinPlace旧值") end
        if oldValues.bShouldDisableFaceRotation ~= nil then Pawn.bShouldDisableFaceRotation = oldValues.bShouldDisableFaceRotation; ugcprint("【CG014_跳楼机+_RestorePawnRideFacingLock】分支: 恢复FaceRotation") else ugcprint("【CG014_跳楼机+_RestorePawnRideFacingLock】分支: 无FaceRotation旧值") end
        if oldValues.SmoothRotateMeshYawSpeed ~= nil then Pawn.SmoothRotateMeshYawSpeed = oldValues.SmoothRotateMeshYawSpeed; ugcprint("【CG014_跳楼机+_RestorePawnRideFacingLock】分支: 恢复平滑转向") else ugcprint("【CG014_跳楼机+_RestorePawnRideFacingLock】分支: 无平滑转向旧值") end
        if oldValues.bIsSkipCheckMeshRotate ~= nil then Pawn.bIsSkipCheckMeshRotate = oldValues.bIsSkipCheckMeshRotate; ugcprint("【CG014_跳楼机+_RestorePawnRideFacingLock】分支: 恢复Mesh旋转检查") else ugcprint("【CG014_跳楼机+_RestorePawnRideFacingLock】分支: 无Mesh旋转检查旧值") end
        ugcprint("【CG014_跳楼机+_RestorePawnRideFacingLock】=== 恢复玩家朝向保护完毕：成功 ===")
    else
        ugcprint("【CG014_跳楼机+_RestorePawnRideFacingLock】分支: Pawn或缓存无效")
        ugcprint("【CG014_跳楼机+_RestorePawnRideFacingLock】=== 恢复玩家朝向保护完毕：跳过 ===")
    end
end
--- 立即同步所有已上座玩家和宠物到当前跳楼机高度，无参数，无返回值
function CG014:SyncSeatLockedActors()
    ugcprint(string.format("【CG014_跳楼机+SyncSeatLockedActors】=== 开始同步座位锁定 Actor self=%s HasAuthority=%s ===", tostring(self), tostring(self:HasAuthority())))
    if self:HasAuthority() then
        ugcprint("【CG014_跳楼机+SyncSeatLockedActors】分支: 服务端使用Attach跟随跳楼机，跳过逐帧位置纠偏")
        for PC, seatIndex in pairs(self._PlayerSeat or {}) do
            local seat = self._SeatPositions and self._SeatPositions[seatIndex]
            if seat then
                local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(PC)
                if Pawn then
                    ugcprint(string.format("【CG014_跳楼机+SyncSeatLockedActors】数据: 玩家已由Attach跟随 PC=%s Seat=%d Pawn=%s", tostring(PC), seatIndex, tostring(Pawn)))
                else
                    ugcprint(string.format("【CG014_跳楼机+SyncSeatLockedActors】分支: 玩家Pawn为空 PC=%s Seat=%s", tostring(PC), tostring(seatIndex)))
                end
            else
                ugcprint(string.format("【CG014_跳楼机+SyncSeatLockedActors】分支: 座椅数据为空 PC=%s Seat=%s", tostring(PC), tostring(seatIndex)))
            end
        end
        for PC, seatIndex in pairs(self._PlayerPetSeat or {}) do
            local PetActor = self._PlayerPetActor and self._PlayerPetActor[PC]
            local seat = self._SeatPositions and self._SeatPositions[seatIndex]
            if PetActor and seat and seat.WorldLoc and seat.RelLoc then
                ugcprint(string.format("【CG014_跳楼机+SyncSeatLockedActors】数据: 宠物已由Attach跟随 PC=%s Seat=%d PetActor=%s 不设置宠物旋转", tostring(PC), seatIndex, tostring(PetActor)))
            else
                ugcprint(string.format("【CG014_跳楼机+SyncSeatLockedActors】分支: 宠物或座椅数据无效 PC=%s Seat=%s PetActor=%s", tostring(PC), tostring(seatIndex), tostring(PetActor)))
            end
        end
    else
        ugcprint("【CG014_跳楼机+SyncSeatLockedActors】分支: 客户端不执行服务端座位同步")
    end
    ugcprint("【CG014_跳楼机+SyncSeatLockedActors】=== 同步座位锁定 Actor 完毕 ===")
end
--- 清理跳楼机自动重启相关定时器，无参数，无返回值
function CG014:ClearAutoRestartTimers()
    ugcprint("【CG014_跳楼机+ClearAutoRestartTimers】=== 开始清理自动重启定时器 ===")
    ugcprint(string.format("【CG014_跳楼机+ClearAutoRestartTimers】数据: self=%s HasAuthority=%s AutoRestartTimer=%s StartDelayTimer=%s",
        tostring(self), tostring(self:HasAuthority()), tostring(self._OnFlowEndAutoRestartTimer), tostring(self._StartDelayTimer)))
    if self._OnFlowEndAutoRestartTimer then
        ugcprint("【CG014_跳楼机+ClearAutoRestartTimers】分支: 清理_OnFlowEndAutoRestartTimer")
        UGCGameSystem.ClearTimer(self, self._OnFlowEndAutoRestartTimer)
        self._OnFlowEndAutoRestartTimer = nil
    else
        ugcprint("【CG014_跳楼机+ClearAutoRestartTimers】分支: 无_OnFlowEndAutoRestartTimer")
    end
    if self._StartDelayTimer then
        ugcprint("【CG014_跳楼机+ClearAutoRestartTimers】分支: 清理_StartDelayTimer")
        UGCGameSystem.ClearTimer(self, self._StartDelayTimer)
        self._StartDelayTimer = nil
    else
        ugcprint("【CG014_跳楼机+ClearAutoRestartTimers】分支: 无_StartDelayTimer")
    end
    self._Prepping = false
    ugcprint("【CG014_跳楼机+ClearAutoRestartTimers】=== 清理自动重启定时器完毕：成功 ===")
end
-- ====== 座椅占用管理 ======
--- 标记座椅已占用
function CG014:_MarkSeatOccupied(seatIndex)
    if seatIndex then
        self._OccupiedSeats = self._OccupiedSeats or {}
        self._OccupiedSeats[seatIndex] = true
    end
end
--- 取消标记座椅
function CG014:_UnmarkSeatOccupied(seatIndex)
    if seatIndex and self._OccupiedSeats then
        self._OccupiedSeats[seatIndex] = nil
    end
end
--- 获取随机空闲座椅序号
function CG014:_GetRandomUnoccupiedSeat()
    local candidates = {}
    for i = 1, SEAT_COUNT do
        if not (self._OccupiedSeats or {})[i] then
            table.insert(candidates, i)
        end
    end
    if #candidates == 0 then
        ugcprint("CG014_跳楼机: 警告，没有空闲座椅")
        return nil
    end
    return candidates[math.random(1, #candidates)]
end
-- ====== 位置锁定定时器 ======
function CG014:StartSeatLockTimer()
    ugcprint("【CG014_跳楼机+StartSeatLockTimer】=== 开始启动座位锁定定时器 ===")
    if self._SeatLockTimer then
        UGCGameSystem.ClearTimer(self, self._SeatLockTimer)
        self._SeatLockTimer = nil
        ugcprint("【CG014_跳楼机+StartSeatLockTimer】已清除旧定时器")
    end
    self._SeatLockTimer = nil
    ugcprint("【CG014_跳楼机+StartSeatLockTimer】分支: 已关闭0.05秒循环纠偏，避免与ReceiveTick同帧同步竞争导致上下抽搐")
    ugcprint("【CG014_跳楼机+StartSeatLockTimer】=== 座位锁定定时器处理完毕：使用ReceiveTick同步 ===")
end
function CG014:StopSeatLockTimer()
    ugcprint("【CG014_跳楼机+StopSeatLockTimer】=== 开始停止座位锁定定时器 ===")
    if self._SeatLockTimer then
        UGCGameSystem.ClearTimer(self, self._SeatLockTimer)
        self._SeatLockTimer = nil
        ugcprint("【CG014_跳楼机+StopSeatLockTimer】=== 座位锁定定时器已停止 ===")
    else
        ugcprint("【CG014_跳楼机+StopSeatLockTimer】分支：无活跃定时器，跳过")
    end
end
--- 根据 PhaseElapsed 推算当前阶段（0-based）
local function CalcPhaseFromElapsed(elapsed)
    if elapsed <= 0 then return 0 end
    for i = 1, TOTAL_PHASES do
        if elapsed <= PHASE_END_TIMES[i] then
            return i - 1
        end
    end
    return TOTAL_PHASES - 1
end
--- 计算当前阶段内的已消耗时间
local function CalcInPhaseElapsed(elapsed, phaseIdx)
    local phaseStart = 0
    if phaseIdx > 0 then
        phaseStart = PHASE_END_TIMES[phaseIdx]
    end
    return elapsed - phaseStart
end
--- 解析 Phase 值，返回 flowType
local function ParsePhase(phase)
    if not phase or phase == PHASE_IDLE then
        return PHASE_IDLE, 0
    end
    if phase == PHASE_RETURNING then
        return PHASE_RETURNING, 0
    end
    local underscoreIdx = string.find(phase, "_%d+$")
    if underscoreIdx then
        local prefix = string.sub(phase, 1, underscoreIdx - 1)
        return prefix, 1
    end
    return phase, 0
end
-- ====== 玩家附着/分离（参照木马） ======
--- 将玩家附着到跳楼机（服务端执行）
--- 将玩家附着到跳楼机的指定座椅（服务端执行）
---@param PC UGCPlayerController 玩家控制器
---@param seatIndex number 可选，指定座椅序号，nil时随机分配
function CG014:_AttachPawn(PC, seatIndex)
    ugcprint(string.format("【CG014_跳楼机+_AttachPawn】=== 开始附着玩家 PC=%s seatIndex=%s ===", tostring(PC), tostring(seatIndex)))
    if not PC then
        ugcprint("【CG014_跳楼机+_AttachPawn】错误: PC为nil，无法附着")
        return
    end
    -- ====== 惰性初始化：如果 _SeatPositions 为空（ReceiveBeginPlay 未执行），立即填充 ======
    if not self._SeatPositions or #self._SeatPositions == 0 then
        ugcprint("【CG014_跳楼机+_AttachPawn】_SeatPositions 为空，执行惰性初始化")
        self._SeatPositions = {}
        local LazyTowerLoc = self:K2_GetActorLocation()
        if not self._SeatWorldBaseZ then
            self._SeatWorldBaseZ = LazyTowerLoc.Z
        end
        for i = 1, SEAT_COUNT do
            local wp = SEAT_WORLD_POSITIONS[i]
            local seatData = BuildSeatData(wp, LazyTowerLoc, SEAT_WORLD_YAWS[i])
            self._SeatPositions[i] = seatData
            ugcprint(string.format("【CG014_跳楼机+_AttachPawn】惰性初始化 座椅%d WorldLoc=(%.1f,%.1f,%.1f) RelLocFromTower=(%.1f,%.1f,%.1f) Yaw=%.1f",
                i, seatData.WorldLoc.X, seatData.WorldLoc.Y, seatData.WorldLoc.Z, seatData.RelLoc.X, seatData.RelLoc.Y, seatData.RelLoc.Z, seatData.Yaw))
        end
        ugcprint(string.format("【CG014_跳楼机+_AttachPawn】惰性初始化完毕，共%d个座椅", SEAT_COUNT))
    end
    local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(PC)
    if not Pawn then
        ugcprint("【CG014_跳楼机+_AttachPawn】错误: Pawn为nil，无法附着")
        return
    end
    ugcprint(string.format("【CG014_跳楼机+_AttachPawn】Pawn=%s", tostring(Pawn)))
    -- 分配座椅
    if not seatIndex then
        seatIndex = self:_GetRandomUnoccupiedSeat()
    end
    if not seatIndex then
        ugcprint("【CG014_跳楼机+_AttachPawn】错误: 没有空闲座椅可用")
        -- 记录当前 _SeatPositions 状态用于调试
        local seatCount = 0
        if self._SeatPositions then
            for k, _ in pairs(self._SeatPositions) do seatCount = seatCount + 1 end
        end
        ugcprint(string.format("【CG014_跳楼机+_AttachPawn】调试: _SeatPositions 表条目数=%d", seatCount))
        return
    end
    local seat = self._SeatPositions[seatIndex]
    if not seat then
        ugcprint(string.format("【CG014_跳楼机+_AttachPawn】错误: 无效座椅序号 %d，_SeatPositions 表条目数=%d",
            seatIndex, self._SeatPositions and #self._SeatPositions or 0))
        -- 打印所有 _SeatPositions 键
        if self._SeatPositions then
            for k, v in pairs(self._SeatPositions) do
                ugcprint(string.format("【CG014_跳楼机+_AttachPawn】调试: _SeatPositions[%s] = %s", tostring(k), tostring(v)))
            end
        end
        return
    end
    ugcprint(string.format("【CG014_跳楼机+_AttachPawn】分配到第%d号座椅 WorldLoc=(%.1f,%.1f,%.1f) RelLocFromTower=(%.1f,%.1f,%.1f) Yaw=%.1f",
        seatIndex, seat.WorldLoc.X, seat.WorldLoc.Y, seat.WorldLoc.Z, seat.RelLoc.X, seat.RelLoc.Y, seat.RelLoc.Z, seat.Yaw))
    -- 首个玩家记录到单玩家引用
    if not self.PawnAttached then
        self.AttachedPC = PC
        self.AttachedPawn = Pawn
        ugcprint(string.format("【CG014_跳楼机+_AttachPawn】记录为首个玩家 PC=%s", tostring(PC)))
    end
    self._PlayerCount = (self._PlayerCount or 0) + 1
    ugcprint(string.format("【CG014_跳楼机+_AttachPawn】当前玩家总数=%d", self._PlayerCount))
    -- 骑乘期间允许玩家自由转动视角，只禁用角色移动输入。
    PC:ResetIgnoreLookInput()
    ugcprint("【CG014_跳楼机+_AttachPawn】分支: 已重置视角输入锁定栈，保持玩家视角输入开启")
    PC:SetIgnoreMoveInput(true)
    ugcprint("【CG014_跳楼机+_AttachPawn】分支: 禁用玩家移动输入")
    -- 禁用移动组件
    if Pawn.CharacterMovement then
        Pawn.CharacterMovement:SetMovementMode(0)
        Pawn.CharacterMovement.GravityScale = 0
        Pawn.CharacterMovement.bOrientRotationToMovement = false
        ugcprint("【CG014_跳楼机+_AttachPawn】已禁用Pawn移动组件")
    else
        ugcprint("【CG014_跳楼机+_AttachPawn】分支: Pawn无CharacterMovement，跳过移动组件设置")
    end
    self._PlayerFacingOldValues = self._PlayerFacingOldValues or {}
    self._PlayerFacingOldValues[PC] = self:_ApplyPawnRideFacingLock(Pawn)
    -- 使用世界坐标定位后再KeepWorld附着到跳楼机，参考摩天轮/旋转木马避免逐帧纠偏抽搐
    local worldLoc = self:_GetSeatWorldLocation(seat)
    Pawn:SetActorEnableCollision(false)
    -- 保持移动复制开启，让 AttachmentReplication 能把新父级同步到客户端；附着后不会再独立复制移动。
    ugcprint("【CG014_跳楼机+_AttachPawn】分支: 开启Pawn移动复制以同步AttachmentReplication，附着后由父级带动")
    Pawn:SetReplicateMovement(true)
    Pawn:K2_DetachFromActor(1, 1, 1)
    Pawn:K2_SetActorLocation(worldLoc, false, nil, true)
    local worldRot = self:_GetSeatWorldRotation(seat) -- 玩家座椅对应的世界旋转，用于服务端与所属客户端保持一致
    Pawn:K2_SetActorRotation(worldRot, true)
    Pawn:K2_AttachToActor(self, nil, 1, 1, 1, true)
    ugcprint("【CG014_跳楼机+_AttachPawn】分支: 玩家已KeepWorld附着到跳楼机，后续由父Actor自然带动升降")
    ugcprint(string.format("【CG014_跳楼机+_AttachPawn】玩家已锁定到世界座椅 WorldLoc=(%.1f,%.1f,%.1f) SeatWorldBase=(%.1f,%.1f,%.1f) Yaw=%.1f",
        worldLoc.X, worldLoc.Y, worldLoc.Z, seat.WorldLoc.X, seat.WorldLoc.Y, seat.WorldLoc.Z, seat.Yaw))
    -- 记录座椅占用
    self:_MarkSeatOccupied(seatIndex)
    self._PlayerSeat[PC] = seatIndex
    self._RidingPlayers[PC] = true
    RideOccupancyManager.RegisterPlayer("Tiaolouji", self, PC)
    self.PawnAttached = true

    -- 本地玩家可能不会及时应用自动 AttachmentReplication，使用项目标准 FWDRPC 在所属客户端显式附着。
    local clientAttachRpcOk, clientAttachRpcError = pcall(function() -- 客户端显式附着 RPC 的发送结果与错误信息
        UnrealNetwork.CallUnrealRPC(PC, PC, "FWDRPC_Call", "ClientAttachDropTowerPawn",
            self, seatIndex, worldLoc.X, worldLoc.Y, worldLoc.Z, worldRot.Pitch or 0, worldRot.Yaw or 0, worldRot.Roll or 0)
    end)
    if clientAttachRpcOk then
        ugcprint(string.format("【CG014_跳楼机+_AttachPawn】分支: ClientAttachDropTowerPawn发送成功 PC=%s seatIndex=%d", tostring(PC), seatIndex))
    else
        ugcprint("【CG014_跳楼机+_AttachPawn】错误: ClientAttachDropTowerPawn发送失败 ErrorMessage=" .. tostring(clientAttachRpcError))
    end
    
    -- 启动座位锁定定时器
    self:StartSeatLockTimer()
    -- ======== 世界坐标锁定已选宠物，避免附着塔身导致姿态继承 ========
    local PetActor = RidePetSelector.GetSelectedPetActor(PC, true)
    if PetActor then
        -- 宠物右偏移方向 = 座椅径向方向的切线方向
        local rightDirX, rightDirY = getRightDir(seat.RelLoc.X, seat.RelLoc.Y)
        local rightX = PET_RIGHT_OFFSET * rightDirX
        local rightY = PET_RIGHT_OFFSET * rightDirY
        local petRelLoc = {
            X = seat.RelLoc.X + rightX,
            Y = seat.RelLoc.Y + rightY,
            Z = seat.RelLoc.Z,
        }
        local petSeat = {
            WorldLoc = {
                X = seat.WorldLoc.X + rightX,
                Y = seat.WorldLoc.Y + rightY,
                Z = seat.WorldLoc.Z,
            },
            RelLoc = petRelLoc,
        }
        local petWorldLoc = self:_GetSeatWorldLocation(petSeat)
        local petWorldRot = self:_GetSeatWorldRotation(seat)
        
        local ok, errorMessage = pcall(function()
            PetActor:K2_DetachFromActor(1, 1, 1)
            PetActor:SetActorEnableCollision(false)
            if PetActor.CharacterMovement then
                ugcprint("【CG014_跳楼机+_AttachPawn】分支: 服务端冻结宠物CharacterMovement")
                PetActor.CharacterMovement:SetMovementMode(0)
                PetActor.CharacterMovement.GravityScale = 0
                PetActor.CharacterMovement.bOrientRotationToMovement = false
            else
                ugcprint("【CG014_跳楼机+_AttachPawn】分支: 宠物无CharacterMovement，跳过服务端移动组件冻结")
            end
            -- 与玩家一致保持复制开启，确保宠物的新 AttachParent 能同步到客户端。
            ugcprint("【CG014_跳楼机+_AttachPawn】分支: 开启宠物移动复制以同步AttachmentReplication，附着后由父级带动")
            PetActor:SetReplicateMovement(true)
            PetActor:K2_SetActorLocation(petWorldLoc, false, nil, true)
            PetActor:K2_SetActorRotation(petWorldRot, true)
            ugcprint(string.format("【CG014_跳楼机+_AttachPawn】分支: 宠物朝向已设置为与玩家一致 WorldYaw=%.1f", petWorldRot.Yaw or 0))
            PetActor:K2_AttachToActor(self, nil, 1, 1, 1, true)
            ugcprint("【CG014_跳楼机+_AttachPawn】分支: 宠物已KeepWorld附着到跳楼机，后续由父Actor自然带动升降并保持玩家同向")
        end)
        if ok then
            self._PlayerPetSeat[PC] = seatIndex
            self._PlayerPetActor[PC] = PetActor  -- 缓存宠物引用，避免频繁调用 GetSelectedPetActor
            if not self._AttachedPet then
                self._AttachedPet = PetActor
            end
            local clientPetAttachRpcOk, clientPetAttachRpcError = pcall(function() -- 客户端宠物显式附着 RPC 的发送结果与错误信息
                UnrealNetwork.CallUnrealRPC(PC, PC, "FWDRPC_Call", "ClientAttachDropTowerPet",
                    self, PetActor, seatIndex, petWorldLoc.X, petWorldLoc.Y, petWorldLoc.Z,
                    petWorldRot.Pitch or 0, petWorldRot.Yaw or 0, petWorldRot.Roll or 0)
            end)
            if clientPetAttachRpcOk then
                ugcprint(string.format("【CG014_跳楼机+_AttachPawn】分支: ClientAttachDropTowerPet发送成功 PC=%s PetActor=%s seatIndex=%d", tostring(PC), tostring(PetActor), seatIndex))
            else
                ugcprint("【CG014_跳楼机+_AttachPawn】错误: ClientAttachDropTowerPet发送失败 ErrorMessage=" .. tostring(clientPetAttachRpcError))
            end
            ugcprint(string.format("【CG014_跳楼机+_AttachPawn】宠物已锁定到世界座椅 座椅%d WorldLoc=(%.1f,%.1f,%.1f) RelLoc=(%.1f,%.1f,%.1f)",
                seatIndex, petWorldLoc.X, petWorldLoc.Y, petWorldLoc.Z, petRelLoc.X, petRelLoc.Y, petRelLoc.Z))
        else
            ugcprint("【CG014_跳楼机+_AttachPawn】错误: " .. tostring(errorMessage))
        end
    else
        ugcprint("【CG014_跳楼机+_AttachPawn】未找到已选宠物，跳过宠物附着")
    end
    ugcprint(string.format("【CG014_跳楼机+_AttachPawn】=== 附着完毕 PC=%s 座椅=%d ===", tostring(PC), seatIndex))
end
--- 将指定玩家从跳楼机分离
---@param PC UGCPlayerController 可选，不传则分离所有玩家
function CG014:_DetachPawn(PC)
    ugcprint(string.format("【CG014_跳楼机+_DetachPawn】=== 开始分离玩家 PC=%s ===", tostring(PC)))
    if PC then
        -- 分离指定玩家
        local localPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PC)
        if not localPawn then
            ugcprint("【CG014_跳楼机+_DetachPawn】Pawn为nil，跳过分离")
            return
        end

        local DismountLoc = RidePetSelector.GetDismountLocation("DropTower")
        ugcprint(string.format("【CG014_跳楼机+_DetachPawn】下马位置 (%.1f,%.1f,%.1f)",
            DismountLoc.X, DismountLoc.Y, DismountLoc.Z))

        PC:ResetIgnoreLookInput()
        PC:SetIgnoreMoveInput(false)
        localPawn:K2_DetachFromActor(1, 1, 1)
        if localPawn.CharacterMovement then
            localPawn.CharacterMovement:SetMovementMode(1)
            localPawn.CharacterMovement.GravityScale = 1
            localPawn.CharacterMovement.bOrientRotationToMovement = false
            localPawn.CharacterMovement.bUseControllerDesiredRotation = true
            if localPawn.bUseControllerRotationYaw ~= nil then
                localPawn.bUseControllerRotationYaw = false
            end
        else
            ugcprint("【CG014_跳楼机+_DetachPawn】分支: Pawn无CharacterMovement，跳过移动组件恢复")
        end
        self:_RestorePawnRideFacingLock(localPawn, self._PlayerFacingOldValues and self._PlayerFacingOldValues[PC])
        localPawn:SetActorEnableCollision(true)
        localPawn:SetReplicateMovement(true)
        localPawn:K2_SetActorLocation(DismountLoc, false, nil, false)
        ugcprint(string.format("【CG014_跳楼机+_DetachPawn】玩家 %s 已下跳楼机", tostring(PC)))

        local clientDetachRpcOk, clientDetachRpcError = pcall(function() -- 客户端显式解除附着 RPC 的发送结果与错误信息
            UnrealNetwork.CallUnrealRPC(PC, PC, "FWDRPC_Call", "ClientDetachDropTowerPawn",
                DismountLoc.X, DismountLoc.Y, DismountLoc.Z)
        end)
        if clientDetachRpcOk then
            ugcprint(string.format("【CG014_跳楼机+_DetachPawn】分支: ClientDetachDropTowerPawn发送成功 PC=%s", tostring(PC)))
        else
            ugcprint("【CG014_跳楼机+_DetachPawn】错误: ClientDetachDropTowerPawn发送失败 ErrorMessage=" .. tostring(clientDetachRpcError))
        end
        
        -- 分离该玩家的宠物（使用缓存的 PetActor）
        local PetActor = self._PlayerPetActor[PC]
        if PetActor then
            RidePetSelector.DetachPet(PetActor)
            if PetActor.CharacterMovement then
                ugcprint("【CG014_跳楼机+_DetachPawn】分支: 恢复服务端宠物CharacterMovement")
                PetActor.CharacterMovement:SetMovementMode(1)
                PetActor.CharacterMovement.GravityScale = 1
                PetActor.CharacterMovement.bOrientRotationToMovement = true
            else
                ugcprint("【CG014_跳楼机+_DetachPawn】分支: 宠物无CharacterMovement，跳过服务端移动组件恢复")
            end
            PetActor:K2_SetActorLocation(DismountLoc, false, nil, false)
            ugcprint(string.format("【CG014_跳楼机+_DetachPawn】宠物已传送至下马位置 %s", tostring(PetActor)))
        else
            ugcprint("【CG014_跳楼机+_DetachPawn】无缓存宠物，跳过宠物分离")
        end
        
        -- 清理座椅占用
        local seatIndex = self._PlayerSeat[PC]
        self:_UnmarkSeatOccupied(seatIndex)
        self._PlayerSeat[PC] = nil
        self._PlayerPetSeat[PC] = nil
        self._PlayerPetActor[PC] = nil
        if self._PlayerFacingOldValues then
            self._PlayerFacingOldValues[PC] = nil
            ugcprint("【CG014_跳楼机+_DetachPawn】分支: 已清理玩家朝向缓存")
        else
            ugcprint("【CG014_跳楼机+_DetachPawn】分支: 无玩家朝向缓存表")
        end
        
        -- 如果是首个玩家，清理单玩家引用
        if PC == self.AttachedPC then
            self.PawnAttached = false
            self.AttachedPawn = nil
            self.AttachedPC = nil
            self._AttachedPet = nil
            ugcprint("【CG014_跳楼机+_DetachPawn】已清理首个玩家引用")
        end
        ugcprint(string.format("【CG014_跳楼机+_DetachPawn】=== 分离完毕 PC=%s ===", tostring(PC)))
        return
    end
    
    -- 不传PC：分离所有玩家（流程结束时调用）
    ugcprint("【CG014_跳楼机+_DetachPawn】分支：分离所有玩家")
    for detachPC, _ in pairs(self._PlayerSeat or {}) do
        self:_DetachPawn(detachPC)
    end
    -- 清理残留状态
    self.PawnAttached = false
    self.AttachedPawn = nil
    self.AttachedPC = nil
    self._AttachedPet = nil
    ugcprint("【CG014_跳楼机+_DetachPawn】=== 所有玩家分离完毕 ===")
end
--- 启动一个运动流程（不负责附着玩家，玩家已在 StartAllTimers/JoinPlayer 中附着）
function CG014:_StartFlow(runPhase, resetOrigin)
    ugcprint(string.format("【CG014_跳楼机+_StartFlow】=== 开始运动流程 runPhase=%s resetOrigin=%s ===",
        tostring(runPhase), tostring(resetOrigin)))
    ugcprint(string.format("【CG014_跳楼机+_StartFlow】数据: self=%s HasAuthority=%s PlayerCount=%d", tostring(self), tostring(self:HasAuthority()), self._PlayerCount or 0))
    if not self._PlayerCount or self._PlayerCount <= 0 then
        ugcprint("【CG014_跳楼机+_StartFlow】分支: 无玩家在座位上，取消启动运动流程")
        self._MotionStarted = false
        self.bIsRunning = false
        ugcprint("【CG014_跳楼机+_StartFlow】=== 运动流程完毕：失败-无玩家 ===")
        return
    else
        ugcprint("【CG014_跳楼机+_StartFlow】分支: 有玩家在座位上，允许启动运动流程")
    end
    self._RunCounter = (self._RunCounter or 0) + 1
    self.Phase = runPhase .. "_" .. self._RunCounter
    self.PhaseElapsed = 0
    self._LastPhaseInTick = -1
    self:SetReplicateMovement(false)
    if self._SyncTimer then
        UGCGameSystem.ClearTimer(self, self._SyncTimer)
        self._SyncTimer = nil
        ugcprint("【CG014_跳楼机+_StartFlow】已清除旧同步定时器")
    else
        ugcprint("【CG014_跳楼机+_StartFlow】分支: 无旧同步定时器")
    end
    if resetOrigin then
        local Loc = self:K2_GetActorLocation()
        self:K2_SetActorLocation({X=Loc.X, Y=Loc.Y, Z=self.OriginZ}, false, nil, false)
        ugcprint(string.format("【CG014_跳楼机+_StartFlow】已重置到初始高度 Z=%.1f", self.OriginZ))
    else
        ugcprint("【CG014_跳楼机+_StartFlow】分支: 不重置初始高度")
    end
    ugcprint(string.format("【CG014_跳楼机+_StartFlow】=== 运动流程已启动 Phase=%s PlayerCount=%d ===", self.Phase, self._PlayerCount or 0))
end
--- 获取当前流程类型
function CG014:_GetFlowType()
    local typeName, _ = ParsePhase(self.Phase)
    return typeName
end
--- 流程结束时（自然结束：一圈运动做完，自动循环下一轮）
function CG014:_OnFlowEnd()
    ugcprint(string.format("【CG014_跳楼机+_OnFlowEnd】=== 流程自然结束 Z=%.1f ===", self:K2_GetActorLocation().Z))
    self.Phase = PHASE_IDLE
    ugcprint(string.format("【CG014_跳楼机+_OnFlowEnd】流程结束，玩家继续留在座位上 _PlayerCount=%d HasAuthority=%s", self._PlayerCount or 0, tostring(self:HasAuthority())))
    if self._PlayerCount and self._PlayerCount > 0 then
        ugcprint("【CG014_跳楼机+_OnFlowEnd】分支: 有玩家在座位上，2s后自动重启下一轮")
        if self:HasAuthority() then
            ugcprint("【CG014_跳楼机+_OnFlowEnd】分支: 服务端设置自动重启定时器")
            self._OnFlowEndAutoRestartTimer = UGCGameSystem.SetTimer(self, function()
                self._OnFlowEndAutoRestartTimer = nil
                if not self._PlayerCount or self._PlayerCount <= 0 then
                    ugcprint("【CG014_跳楼机+_OnFlowEnd】自动重启取消：座位上已无玩家")
                    return
                else
                    ugcprint("【CG014_跳楼机+_OnFlowEnd】分支: 座位上仍有玩家，继续自动重启")
                end
                ugcprint("【CG014_跳楼机+_OnFlowEnd】自动重启下一轮")
                local Loc = self:K2_GetActorLocation()
                self:K2_SetActorLocation({X=Loc.X, Y=Loc.Y, Z=self.OriginZ}, false, nil, false)
                UGCGameSystem.ClearTimer(self, self._StartDelayTimer)
                self._StartDelayTimer = UGCGameSystem.SetTimer(self, function()
                    self._StartDelayTimer = nil
                    if not self._PlayerCount or self._PlayerCount <= 0 then
                        ugcprint("【CG014_跳楼机+_OnFlowEnd】3s延迟启动取消：座位上已无玩家")
                        return
                    else
                        ugcprint("【CG014_跳楼机+_OnFlowEnd】分支: 3s延迟后座位上仍有玩家，启动下一轮")
                    end
                    self:_StartFlow(PHASE_RUNNING, false)
                end, 3.0, false)
                ugcprint("【CG014_跳楼机+_OnFlowEnd】3s后开始下一轮升空")
            end, 2.0, false)
        else
            ugcprint("【CG014_跳楼机+_OnFlowEnd】分支: 客户端不设置自动重启定时器")
        end
    else
        ugcprint("【CG014_跳楼机+_OnFlowEnd】分支: 无玩家在座位上，不自动重启")
    end
    if self:HasAuthority() then
        ugcprint("【CG014_跳楼机+_OnFlowEnd】分支: 服务端设置同步定时器")
        self._SyncTimer = UGCGameSystem.SetTimer(self, function()
            self:SetReplicateMovement(true)
            self._SyncTimer = nil
            ugcprint("【CG014_跳楼机+_OnFlowEnd】开启复制同步，修正客户端位置")
        end, 1.0, false)
    else
        ugcprint("【CG014_跳楼机+_OnFlowEnd】分支: 客户端不设置同步定时器")
    end
    ugcprint("【CG014_跳楼机+_OnFlowEnd】=== 流程结束完毕：自动循环模式 ===")
end
function CG014:ReceiveTick(DeltaTime)
    LimitedLog.UpdateState(self, "ReceiveTick_ServerSeatSync", self.Phase)
    LimitedLog.UpdateState(self, "ReceiveTick_ClientSeatSync", self.Phase)
    LimitedLog.UpdateState(self, "ReceiveTick_ClientPawnSeatSync", tostring(self.Phase) .. ":" .. tostring(self._ClientSeatSyncActive))
    LimitedLog.UpdateState(self, "ReceiveTick_ClientPetSeatSync", tostring(self.Phase) .. ":" .. tostring(self._ClientPetSeatSyncActive))
    if not self._ReceiveTickLogCount then
        self._ReceiveTickLogCount = 0
        --ugcprint(string.format("【CG014_跳楼机+ReceiveTick】=== 开始跳楼机Tick self=%s HasAuthority=%s DeltaTime=%s ===", tostring(self), tostring(self:HasAuthority()), tostring(DeltaTime)))
    else
        self._ReceiveTickLogCount = self._ReceiveTickLogCount + 1
        if self._ReceiveTickLogCount % SEAT_SYNC_DETAIL_LOG_INTERVAL == 0 then
            --ugcprint(string.format("【CG014_跳楼机+ReceiveTick】数据: TickCount=%d Phase=%s HasAuthority=%s DeltaTime=%s", self._ReceiveTickLogCount, tostring(self.Phase), tostring(self:HasAuthority()), tostring(DeltaTime)))
        else
            -- 高频Tick不逐帧打印详细日志，避免日志影响运动稳定性
        end
    end
    if self:HasAuthority() then
        if self._ReceiveTickLogCount % SEAT_SYNC_DETAIL_LOG_INTERVAL == 0 then
            --ugcprint("【CG014_跳楼机+ReceiveTick】分支: 服务端执行运动与座位锁定同步")
        end
    else
        if self._ReceiveTickLogCount % SEAT_SYNC_DETAIL_LOG_INTERVAL == 0 then
            --ugcprint("【CG014_跳楼机+ReceiveTick】分支: 客户端执行本地塔身运动预测，不执行服务端座位同步")
        end
    end
    if self.Phase ~= self._LastPhaseValue then
        self._LastPhaseValue = self.Phase
        local flowType = self:_GetFlowType()
        if flowType ~= PHASE_IDLE and flowType ~= PHASE_RETURNING then
            self.PhaseElapsed = 0
            self._LastPhaseInTick = -1
            if flowType == PHASE_RUNNING or flowType == PHASE_RISING then
                local Loc = self:K2_GetActorLocation()
                self:K2_SetActorLocation({X=Loc.X, Y=Loc.Y, Z=self.OriginZ}, false, nil, false)
            end
        end
    end
    if not self:HasAuthority() then
        local clientPawn = self._ClientAttachedPawn -- 客户端需要持续锁定到座位的本地玩家 Pawn
        local clientSeatIndex = self._ClientAttachedSeatIndex -- 客户端本地玩家当前座椅序号
        local clientSeat = self._SeatPositions and self._SeatPositions[clientSeatIndex] -- 客户端当前座椅运行时数据
        if self._ClientSeatSyncActive and clientPawn and clientSeat then
            local clientTowerLoc = self:K2_GetActorLocation() -- 当前帧客户端跳楼机世界坐标
            local clientBaseZ = self._SeatWorldBaseZ or self.OriginZ or clientTowerLoc.Z -- 客户端座椅基准高度
            local clientDeltaZ = clientTowerLoc.Z - clientBaseZ -- 当前帧跳楼机相对基准高度差
            local clientWorldLoc = { -- 当前帧客户端座椅世界坐标
                X = clientSeat.WorldLoc.X,
                Y = clientSeat.WorldLoc.Y,
                Z = clientSeat.WorldLoc.Z + clientDeltaZ,
            }
            local clientSyncOk, clientSyncError = pcall(function() -- 当前帧客户端本地玩家座位纠偏结果与错误信息
                clientPawn:K2_SetActorLocation(clientWorldLoc, false, nil, true)
            end)
            if clientSyncOk then
                LimitedLog.Print(self, "ReceiveTick_ClientPawnSeatSync", string.format(
                    "【CG014_跳楼机+ReceiveTick】分支: 客户端本地Pawn座位同步成功 Seat=%d WorldLoc=(%.1f,%.1f,%.1f)",
                    clientSeatIndex, clientWorldLoc.X, clientWorldLoc.Y, clientWorldLoc.Z))
            else
                LimitedLog.Print(self, "ReceiveTick_ClientPawnSeatSync", "【CG014_跳楼机+ReceiveTick】错误: 客户端本地Pawn座位同步失败 ErrorMessage=" .. tostring(clientSyncError))
            end
        else
            LimitedLog.Print(self, "ReceiveTick_ClientPawnSeatSync", string.format(
                "【CG014_跳楼机+ReceiveTick】分支: 客户端无有效本地座位同步状态 Active=%s Pawn=%s SeatIndex=%s Seat=%s",
                tostring(self._ClientSeatSyncActive), tostring(clientPawn), tostring(clientSeatIndex), tostring(clientSeat)))
        end

        local clientPet = self._ClientAttachedPet -- 客户端需要持续锁定到座位的宠物 Actor
        local clientPetBaseWorldLoc = self._ClientPetBaseWorldLoc -- 客户端宠物在跳楼机初始高度下的世界坐标
        local clientPetWorldRot = self._ClientPetWorldRot -- 客户端宠物骑乘期间固定的世界旋转
        if self._ClientPetSeatSyncActive and clientPet and clientPetBaseWorldLoc and clientPetWorldRot then
            local clientPetTowerLoc = self:K2_GetActorLocation() -- 当前帧客户端跳楼机世界坐标
            local clientPetBaseZ = self._SeatWorldBaseZ or self.OriginZ or clientPetTowerLoc.Z -- 客户端宠物座位基准高度
            local clientPetDeltaZ = clientPetTowerLoc.Z - clientPetBaseZ -- 当前帧跳楼机相对宠物座位基准高度差
            local clientPetWorldLoc = { -- 当前帧客户端宠物世界坐标
                X = clientPetBaseWorldLoc.X,
                Y = clientPetBaseWorldLoc.Y,
                Z = clientPetBaseWorldLoc.Z + clientPetDeltaZ,
            }
            local clientPetSyncOk, clientPetSyncError = pcall(function() -- 当前帧客户端宠物座位纠偏结果与错误信息
                clientPet:K2_SetActorLocation(clientPetWorldLoc, false, nil, true)
                clientPet:K2_SetActorRotation(clientPetWorldRot, true)
            end)
            if clientPetSyncOk then
                LimitedLog.Print(self, "ReceiveTick_ClientPetSeatSync", string.format(
                    "【CG014_跳楼机+ReceiveTick】分支: 客户端宠物座位同步成功 PetActor=%s WorldLoc=(%.1f,%.1f,%.1f) Yaw=%.1f",
                    tostring(clientPet), clientPetWorldLoc.X, clientPetWorldLoc.Y, clientPetWorldLoc.Z, clientPetWorldRot.Yaw or 0))
            else
                LimitedLog.Print(self, "ReceiveTick_ClientPetSeatSync", "【CG014_跳楼机+ReceiveTick】错误: 客户端宠物座位同步失败 ErrorMessage=" .. tostring(clientPetSyncError))
            end
        else
            LimitedLog.Print(self, "ReceiveTick_ClientPetSeatSync", string.format(
                "【CG014_跳楼机+ReceiveTick】分支: 客户端无有效宠物座位同步状态 Active=%s PetActor=%s BaseWorldLoc=%s WorldRot=%s",
                tostring(self._ClientPetSeatSyncActive), tostring(clientPet), tostring(clientPetBaseWorldLoc), tostring(clientPetWorldRot)))
        end
    else
        if self._ReceiveTickLogCount % SEAT_SYNC_DETAIL_LOG_INTERVAL == 0 then
            LimitedLog.Print(self, "ReceiveTick_ClientPawnSeatSync", "【CG014_跳楼机+ReceiveTick】分支: 服务端不执行客户端本地Pawn座位同步")
        end
    end
    local flowType = self:_GetFlowType()
    if flowType == PHASE_IDLE or flowType == PHASE_RETURNING then
        if self._ReceiveTickLogCount % SEAT_SYNC_DETAIL_LOG_INTERVAL == 0 then
            --ugcprint(string.format("【CG014_跳楼机+ReceiveTick】分支: 当前流程不需要Tick运动 flowType=%s", tostring(flowType)))
            --ugcprint("【CG014_跳楼机+ReceiveTick】=== 跳楼机Tick完毕：空闲或回归中 ===")
        end
        return
    else
        if self._ReceiveTickLogCount % SEAT_SYNC_DETAIL_LOG_INTERVAL == 0 then
            --ugcprint(string.format("【CG014_跳楼机+ReceiveTick】分支: 当前流程需要Tick运动 flowType=%s", tostring(flowType)))
        end
    end
    local dt = DeltaTime
    self.PhaseElapsed = (self.PhaseElapsed or 0) + dt
    local totalElapsed = self.PhaseElapsed
    local isSingle = flowType == PHASE_SINGLE
    local phaseIdx
    if isSingle then
        phaseIdx = self._SinglePhase or 0
    elseif flowType == PHASE_FALLING then
        if totalElapsed <= PHASE_DURATIONS[3] then
            phaseIdx = 2
        else
            phaseIdx = 3
        end
    else
        phaseIdx = CalcPhaseFromElapsed(totalElapsed)
    end
    local inPhaseElapsed
    if isSingle then
        inPhaseElapsed = totalElapsed
    elseif flowType == PHASE_FALLING then
        if phaseIdx == 2 then
            inPhaseElapsed = totalElapsed
        else
            inPhaseElapsed = totalElapsed - PHASE_DURATIONS[3]
        end
    else
        inPhaseElapsed = CalcInPhaseElapsed(totalElapsed, phaseIdx)
    end
    local duration = PHASE_DURATIONS[phaseIdx + 1]
    local prevInPhaseElapsed = math.max(inPhaseElapsed - dt, 0)
    local CurrentLoc = self:K2_GetActorLocation()
    local NewZ = CurrentLoc.Z
    if phaseIdx == 0 then
        NewZ = CurrentLoc.Z + RISE_SPEED * dt
    elseif phaseIdx == 1 then
        NewZ = CurrentLoc.Z
    elseif phaseIdx == 2 then
        local distThisFrame = 0.5 * FALL_ACCEL * (inPhaseElapsed * inPhaseElapsed - prevInPhaseElapsed * prevInPhaseElapsed)
        NewZ = CurrentLoc.Z + distThisFrame
    elseif phaseIdx == 3 then
        local distThisFrame = BRAKE_INIT_VEL * dt + 0.5 * BRAKE_ACCEL * (inPhaseElapsed * inPhaseElapsed - prevInPhaseElapsed * prevInPhaseElapsed)
        NewZ = CurrentLoc.Z + distThisFrame
    end
    self:K2_SetActorLocation({X=CurrentLoc.X, Y=CurrentLoc.Y, Z=NewZ}, false, nil, false)
    if self:HasAuthority() then
        LimitedLog.Print(self, "ReceiveTick_ServerSeatSync", "【CG014_跳楼机+ReceiveTick】分支: 服务端同步玩家和宠物座位位置")
        self:SyncSeatLockedActors()
    else
        if self._ReceiveTickLogCount % SEAT_SYNC_DETAIL_LOG_INTERVAL == 0 then
            LimitedLog.Print(self, "ReceiveTick_ClientSeatSync", "【CG014_跳楼机+ReceiveTick】分支: 客户端完成塔身运动并执行本地Pawn座位兜底同步")
        end
    end
    if self._LastPhaseInTick ~= phaseIdx then
        self._LastPhaseInTick = phaseIdx
        ugcprint(string.format("CG014_跳楼机: 阶段%d: %s (%.1fs) elapsed=%.1f Z=%.1f", phaseIdx, PHASE_NAMES[phaseIdx + 1], duration, totalElapsed, NewZ))
    end
    if isSingle then
        if inPhaseElapsed >= duration then
            self:_OnFlowEnd()
        end
    elseif flowType == PHASE_RUNNING and totalElapsed >= TOTAL_DURATION then
        self:_OnFlowEnd()
    elseif flowType == PHASE_RISING and totalElapsed >= PHASE_END_TIMES[1] + PHASE_DURATIONS[2] then
        self:_OnFlowEnd()
    elseif flowType == PHASE_FALLING and totalElapsed >= PHASE_DURATIONS[3] + PHASE_DURATIONS[4] then
        self:_OnFlowEnd()
    end
end
-- ====== 预准备：附着玩家并在3s后启动运动（供 StartAllTimers 使用） ======
function CG014:_PrepTeleportAndHover(PC)
    ugcprint(string.format("【CG014_跳楼机+_PrepTeleportAndHover】=== 开始预准备 PC=%s ===", tostring(PC)))
    if self._Prepping then
        ugcprint("【CG014_跳楼机+_PrepTeleportAndHover】分支: 已在预准备中，跳过重复设置")
        ugcprint("【CG014_跳楼机+_PrepTeleportAndHover】=== 预准备完毕：重复调用跳过 ===")
        return
    else
        ugcprint("【CG014_跳楼机+_PrepTeleportAndHover】分支: 当前未在预准备，允许设置延迟启动")
    end
    self._Prepping = true
    if not PC then
        ugcprint("【CG014_跳楼机+_PrepTeleportAndHover】错误: PC为nil")
        self._Prepping = nil
        ugcprint("【CG014_跳楼机+_PrepTeleportAndHover】=== 预准备完毕：失败-PC为空 ===")
        return
    else
        ugcprint("【CG014_跳楼机+_PrepTeleportAndHover】分支: PC有效")
    end
    UGCGameSystem.ClearTimer(self, self._StartDelayTimer)
    self._StartDelayTimer = UGCGameSystem.SetTimer(self, function()
        self._Prepping = false
        self._StartDelayTimer = nil
        if not self._PlayerCount or self._PlayerCount <= 0 then
            ugcprint("【CG014_跳楼机+_PrepTeleportAndHover】3s延迟启动取消：座位上已无玩家")
            return
        else
            ugcprint("【CG014_跳楼机+_PrepTeleportAndHover】分支: 3s延迟后座位上仍有玩家")
        end
        ugcprint("【CG014_跳楼机+_PrepTeleportAndHover】3s延迟完毕，启动运动流程")
        self:_StartFlow(PHASE_RUNNING, true)
    end, 3.0, false)
    ugcprint("【CG014_跳楼机+_PrepTeleportAndHover】=== 预准备完毕：3s后启动运动 ===")
end
-- ====== Server RPC 入口 ======
--- 验证玩家 Pawn 是否真实附着到当前跳楼机
---@param PC UGCPlayerController 玩家控制器
---@return boolean 是否真实附着到当前跳楼机
function CG014:_IsPawnAttachedToTower(PC)
    ugcprint(string.format("【CG014_跳楼机+_IsPawnAttachedToTower】=== 开始验证玩家附着关系 PC=%s ===", tostring(PC)))
    ugcprint(string.format("【CG014_跳楼机+_IsPawnAttachedToTower】数据: self=%s HasAuthority=%s PC=%s", tostring(self), tostring(self:HasAuthority()), tostring(PC)))
    if not PC then
        ugcprint("【CG014_跳楼机+_IsPawnAttachedToTower】分支: PC为空，无法验证附着关系")
        ugcprint("【CG014_跳楼机+_IsPawnAttachedToTower】=== 验证玩家附着关系完毕：失败-PC为空 ===")
        return false
    else
        ugcprint("【CG014_跳楼机+_IsPawnAttachedToTower】分支: PC有效，继续读取Pawn")
    end

    local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(PC) -- 当前需要验证附着关系的玩家 Pawn
    if not Pawn then
        ugcprint("【CG014_跳楼机+_IsPawnAttachedToTower】分支: Pawn为空，无法验证附着关系")
        ugcprint("【CG014_跳楼机+_IsPawnAttachedToTower】=== 验证玩家附着关系完毕：失败-Pawn为空 ===")
        return false
    else
        ugcprint(string.format("【CG014_跳楼机+_IsPawnAttachedToTower】分支: Pawn有效 Pawn=%s", tostring(Pawn)))
    end

    local queryOk, attachParentOrError = pcall(function() -- 查询附着父级的保护调用结果和父级/错误信息
        return Pawn:GetAttachParentActor()
    end)
    if not queryOk then
        ugcprint("【CG014_跳楼机+_IsPawnAttachedToTower】错误: 查询附着父级失败 ErrorMessage=" .. tostring(attachParentOrError))
        ugcprint("【CG014_跳楼机+_IsPawnAttachedToTower】=== 验证玩家附着关系完毕：失败-查询异常 ===")
        return false
    else
        ugcprint(string.format("【CG014_跳楼机+_IsPawnAttachedToTower】分支: 附着父级查询成功 AttachParent=%s", tostring(attachParentOrError)))
    end

    local isAttached = attachParentOrError == self -- 玩家 Pawn 是否真实附着到当前跳楼机
    if isAttached then
        ugcprint("【CG014_跳楼机+_IsPawnAttachedToTower】分支: 玩家真实附着父级为当前跳楼机")
        ugcprint("【CG014_跳楼机+_IsPawnAttachedToTower】=== 验证玩家附着关系完毕：成功 ===")
    else
        ugcprint(string.format("【CG014_跳楼机+_IsPawnAttachedToTower】分支: 玩家未附着到当前跳楼机 AttachParent=%s ExpectedParent=%s", tostring(attachParentOrError), tostring(self)))
        ugcprint("【CG014_跳楼机+_IsPawnAttachedToTower】=== 验证玩家附着关系完毕：失败-父级不一致 ===")
    end
    return isAttached
end

--- 将已占用座位的玩家清理后重新附着到原座位，避免手动上车复用失效附着关系
---@param PC UGCPlayerController 玩家控制器
---@param seatIndex number 原座椅序号
---@return boolean 是否重新附着成功
function CG014:_ForceReattachPawnToSeat(PC, seatIndex)
    ugcprint(string.format("【CG014_跳楼机+_ForceReattachPawnToSeat】=== 开始强制重新附着玩家 PC=%s seatIndex=%s ===", tostring(PC), tostring(seatIndex)))
    ugcprint(string.format("【CG014_跳楼机+_ForceReattachPawnToSeat】数据: self=%s HasAuthority=%s PlayerCount=%d", tostring(self), tostring(self:HasAuthority()), self._PlayerCount or 0))
    if not self:HasAuthority() then
        ugcprint("【CG014_跳楼机+_ForceReattachPawnToSeat】分支: 客户端不执行服务端附着逻辑")
        ugcprint("【CG014_跳楼机+_ForceReattachPawnToSeat】=== 强制重新附着玩家完毕：失败-非服务端 ===")
        return false
    else
        ugcprint("【CG014_跳楼机+_ForceReattachPawnToSeat】分支: 服务端执行强制重新附着")
    end
    if not PC or not seatIndex then
        ugcprint(string.format("【CG014_跳楼机+_ForceReattachPawnToSeat】分支: 参数无效 PC=%s seatIndex=%s", tostring(PC), tostring(seatIndex)))
        ugcprint("【CG014_跳楼机+_ForceReattachPawnToSeat】=== 强制重新附着玩家完毕：失败-参数无效 ===")
        return false
    else
        ugcprint("【CG014_跳楼机+_ForceReattachPawnToSeat】分支: 参数有效，开始清理旧附着会话")
    end

    local playerCountBefore = self._PlayerCount or 0 -- 强制重附着前的有效玩家数量，用于避免重复计数
    local reattachOk, reattachError = pcall(function() -- 清理旧附着并按原座位重新附着的保护调用结果与错误信息
        self:_DetachPawn(PC)
        self._PlayerCount = math.max(0, playerCountBefore - 1)
        self:_AttachPawn(PC, seatIndex)
    end)
    if not reattachOk then
        ugcprint("【CG014_跳楼机+_ForceReattachPawnToSeat】错误: 强制重新附着调用异常 ErrorMessage=" .. tostring(reattachError))
        ugcprint("【CG014_跳楼机+_ForceReattachPawnToSeat】=== 强制重新附着玩家完毕：失败-pcall异常 ===")
        return false
    else
        ugcprint(string.format("【CG014_跳楼机+_ForceReattachPawnToSeat】分支: 强制重新附着调用完成 PlayerCountBefore=%d PlayerCountAfter=%d", playerCountBefore, self._PlayerCount or 0))
    end

    local isAttached = self:_IsPawnAttachedToTower(PC) -- 强制重附着后的真实父级验证结果
    if isAttached and self._PlayerSeat and self._PlayerSeat[PC] == seatIndex then
        ugcprint(string.format("【CG014_跳楼机+_ForceReattachPawnToSeat】分支: 玩家已重新附着到原座位%d", seatIndex))
        ugcprint("【CG014_跳楼机+_ForceReattachPawnToSeat】=== 强制重新附着玩家完毕：成功 ===")
        return true
    else
        ugcprint(string.format("【CG014_跳楼机+_ForceReattachPawnToSeat】错误: 重附着验证失败 isAttached=%s CurrentSeat=%s ExpectedSeat=%s", tostring(isAttached), tostring(self._PlayerSeat and self._PlayerSeat[PC]), tostring(seatIndex)))
        ugcprint("【CG014_跳楼机+_ForceReattachPawnToSeat】=== 强制重新附着玩家完毕：失败-验证不通过 ===")
        return false
    end
end

--- 手动启动跳楼机；每次调用均确保玩家真实附着到座位
---@param PC UGCPlayerController 玩家控制器
---@return nil
function CG014:StartAllTimers(PC)
    ugcprint(string.format("【CG014_跳楼机+StartAllTimers】=== 开始启动跳楼机 PC=%s ===", tostring(PC)))
    ugcprint(string.format("【CG014_跳楼机+StartAllTimers】数据: self=%s HasAuthority=%s Phase=%s PlayerCount=%d", tostring(self), tostring(self:HasAuthority()), tostring(self.Phase), self._PlayerCount or 0))
    if not self:HasAuthority() then
        ugcprint("【CG014_跳楼机+StartAllTimers】分支: 客户端不执行服务端手动上车逻辑")
        ugcprint("【CG014_跳楼机+StartAllTimers】=== 启动跳楼机完毕：失败-非服务端 ===")
        return
    else
        ugcprint("【CG014_跳楼机+StartAllTimers】分支: 服务端处理手动上车")
    end
    if not PC then
        ugcprint("【CG014_跳楼机+StartAllTimers】错误: PC为空，无法手动上车")
        ugcprint("【CG014_跳楼机+StartAllTimers】=== 启动跳楼机完毕：失败-PC为空 ===")
        return
    else
        ugcprint("【CG014_跳楼机+StartAllTimers】分支: PC有效")
    end
    
    -- 玩家已有座位记录时也必须重做实际附着，不能只依赖缓存直接重启。
    if self._PlayerSeat and self._PlayerSeat[PC] then
        local existingSeatIndex = self._PlayerSeat[PC] -- 玩家手动上车前缓存的原座椅序号
        ugcprint(string.format("【CG014_跳楼机+StartAllTimers】分支: 玩家已有座位%d记录，强制重新附着到原座位", existingSeatIndex))
        self:ClearAutoRestartTimers()
        self:ClearReturnTimer()
        local reattachSucceeded = self:_ForceReattachPawnToSeat(PC, existingSeatIndex) -- 玩家原座位强制重附着结果
        if not reattachSucceeded then
            ugcprint(string.format("【CG014_跳楼机+StartAllTimers】错误: 玩家强制重新附着失败 PC=%s seatIndex=%d", tostring(PC), existingSeatIndex))
            self._MotionStarted = false
            self.bIsRunning = false
            ugcprint("【CG014_跳楼机+StartAllTimers】=== 启动跳楼机完毕：失败-重新附着失败 ===")
            return
        else
            ugcprint(string.format("【CG014_跳楼机+StartAllTimers】分支: 玩家已确认重新附着到原座位%d", existingSeatIndex))
        end
        self._MotionStarted = true
        self.bIsRunning = true
        -- 复位到初始高度再启动
        local Loc = self:K2_GetActorLocation() -- 重新启动前的跳楼机世界坐标
        self:K2_SetActorLocation({X=Loc.X, Y=Loc.Y, Z=self.OriginZ}, false, nil, false)
        self:_PrepTeleportAndHover(PC)
        ugcprint(string.format("【CG014_跳楼机+StartAllTimers】=== 启动跳楼机完毕：成功-原座位重新附着 PC=%s seatIndex=%d ===", tostring(PC), existingSeatIndex))
        return
    else
        ugcprint("【CG014_跳楼机+StartAllTimers】分支: 玩家无旧座位记录，执行首次附着")
    end
    
    -- 已在运行中且玩家不在座位上？转为加入模式
    if self._MotionStarted or self.bIsRunning then
        ugcprint(string.format("【CG014_跳楼机+StartAllTimers】分支：已在运行中，转为JoinPlayer _MotionStarted=%s bIsRunning=%s",
            tostring(self._MotionStarted), tostring(self.bIsRunning)))
        self:JoinPlayer(PC)
        local joinedAttached = self:_IsPawnAttachedToTower(PC) -- 运行中手动加入后的真实附着验证结果
        if joinedAttached then
            ugcprint("【CG014_跳楼机+StartAllTimers】分支: 运行中手动加入后附着验证成功")
            ugcprint("【CG014_跳楼机+StartAllTimers】=== 启动跳楼机完毕：成功-运行中加入 ===")
        else
            ugcprint("【CG014_跳楼机+StartAllTimers】错误: 运行中手动加入后附着验证失败")
            ugcprint("【CG014_跳楼机+StartAllTimers】=== 启动跳楼机完毕：失败-运行中加入未附着 ===")
        end
        return
    else
        ugcprint("【CG014_跳楼机+StartAllTimers】分支: 跳楼机未运行，按首个玩家启动")
    end
    
    -- 首个玩家启动
    self._MotionStarted = true
    self.bIsRunning = true
    ugcprint("【CG014_跳楼机+StartAllTimers】首个玩家启动，标记_MotionStarted=true bIsRunning=true")
    
    -- 附着玩家到座椅（先附着，再延迟启动运动）
    self:_AttachPawn(PC)
    
    -- 验证玩家是否成功附着（获取了座椅）
    if not self._PlayerSeat[PC] then
        ugcprint("【CG014_跳楼机+StartAllTimers】玩家附着失败（未获得座椅），取消启动")
        self._MotionStarted = false
        self.bIsRunning = false
        ugcprint("【CG014_跳楼机+StartAllTimers】=== 启动跳楼机完毕：失败-未获得座椅 ===")
        return
    else
        ugcprint(string.format("【CG014_跳楼机+StartAllTimers】分支: 玩家已获得座椅%d，继续验证真实附着父级", self._PlayerSeat[PC]))
    end
    local firstAttachSucceeded = self:_IsPawnAttachedToTower(PC) -- 首次手动上车后的真实附着验证结果
    if not firstAttachSucceeded then
        ugcprint(string.format("【CG014_跳楼机+StartAllTimers】错误: 玩家获得座椅但真实附着父级不一致 PC=%s seatIndex=%s", tostring(PC), tostring(self._PlayerSeat[PC])))
        self._MotionStarted = false
        self.bIsRunning = false
        ugcprint("【CG014_跳楼机+StartAllTimers】=== 启动跳楼机完毕：失败-附着父级验证失败 ===")
        return
    else
        ugcprint("【CG014_跳楼机+StartAllTimers】分支: 首次手动上车真实附着父级验证成功")
    end
    ugcprint(string.format("【CG014_跳楼机+StartAllTimers】玩家已附着到座椅%d", self._PlayerSeat[PC]))
    ugcprint("【CG014_跳楼机+StartAllTimers】玩家已附着，开始3s预准备")
    
    -- 3s 延时后启动运动流程
    self:_PrepTeleportAndHover(PC)
    ugcprint(string.format("【CG014_跳楼机+StartAllTimers】=== 启动跳楼机完毕：成功 PC=%s seatIndex=%d ===", tostring(PC), self._PlayerSeat[PC]))
end
function CG014:StartRise()
    self:_StartFlow(PHASE_RISING, true)
end
function CG014:StartFall()
    self:_StartFlow(PHASE_FALLING, false)
end
function CG014:ReturnToOrigin()
    ugcprint("【CG014_跳楼机+ReturnToOrigin】=== 开始返回初始位置 ===")
    ugcprint(string.format("【CG014_跳楼机+ReturnToOrigin】数据: self=%s HasAuthority=%s PlayerCount=%d", tostring(self), tostring(self:HasAuthority()), self._PlayerCount or 0))
    self:ClearAutoRestartTimers()
    self:StopSeatLockTimer()
    self:_DetachPawn()
    self.Phase = PHASE_IDLE
    self.PhaseElapsed = 0
    self._MotionStarted = false
    self.bIsRunning = false
    self._PlayerCount = 0
    local Loc = self:K2_GetActorLocation()
    self:K2_SetActorLocation({X=Loc.X, Y=Loc.Y, Z=self.OriginZ}, false, nil, false)
    ugcprint(string.format("【CG014_跳楼机+ReturnToOrigin】数据: 已设置位置 X=%.1f Y=%.1f Z=%.1f", Loc.X, Loc.Y, self.OriginZ))
    ugcprint("【CG014_跳楼机+ReturnToOrigin】=== 返回初始位置完毕：成功 ===")
end
function CG014:StartSingleMotion(MotionIndex)
    ugcprint(string.format("【CG014_跳楼机+StartSingleMotion】=== 单阶段%d: %s ===", MotionIndex, PHASE_NAMES[MotionIndex + 1]))
    if MotionIndex < 0 or MotionIndex >= TOTAL_PHASES then
        ugcprint(string.format("【CG014_跳楼机+StartSingleMotion】错误: 无效阶段 %d", MotionIndex))
        return
    end
    self._SinglePhase = MotionIndex
    self:_StartFlow(PHASE_SINGLE, false)
    ugcprint("【CG014_跳楼机+StartSingleMotion】=== 单阶段启动完毕 ===")
end
function CG014:StopAllTimers()
    for PC, _ in pairs(self._RidingPlayers or {}) do
        RideOccupancyManager.UnregisterPlayer(PC, self)
    end
    ugcprint(string.format("【CG014_跳楼机+StopAllTimers】=== 开始停止运动 Phase=%s ===", tostring(self.Phase)))
    ugcprint(string.format("【CG014_跳楼机+StopAllTimers】数据: self=%s HasAuthority=%s PlayerCount=%d", tostring(self), tostring(self:HasAuthority()), self._PlayerCount or 0))
    self:ClearAutoRestartTimers()
    if self.Phase == PHASE_IDLE or self.Phase == PHASE_RETURNING then
        ugcprint(string.format("【CG014_跳楼机+StopAllTimers】分支: 当前为空闲或回归状态，清理残留运行会话 _MotionStarted=%s bIsRunning=%s PlayerCount=%d",
            tostring(self._MotionStarted), tostring(self.bIsRunning), self._PlayerCount or 0))
        self._MotionStarted = false
        self.bIsRunning = false
        self:StopSeatLockTimer()
        self:_DetachPawn()
        self._PlayerCount = 0
        ugcprint("【CG014_跳楼机+StopAllTimers】=== 停止运动完毕：已清理空闲状态残留 ===")
        return
    else
        ugcprint("【CG014_跳楼机+StopAllTimers】分支: 正在运行，进入回归流程")
    end
    self.Phase = PHASE_RETURNING
    self._MotionStarted = false
    self.bIsRunning = false
    self:StopSeatLockTimer()
    self:_DetachPawn()
    self._PlayerCount = 0
    local CurrentLoc = self:K2_GetActorLocation()
    self.ReturnStartZ = CurrentLoc.Z
    self.ReturnElapsed = 0
    self:StartReturnTimer()
    ugcprint(string.format("【CG014_跳楼机+StopAllTimers】=== 停止运动完毕：已切换到回归 ReturnStartZ=%.1f ===", self.ReturnStartZ))
end
function CG014:StartReturnTimer()
    self:ClearReturnTimer()
    self.ReturnTimer = UGCGameSystem.SetTimer(self, function() self:ReturnTick() end, 0.03, true)
end
function CG014:ReturnTick()
    self.ReturnElapsed = (self.ReturnElapsed or 0) + 0.03
    local t = math.min(self.ReturnElapsed / RETURN_DURATION, 1.0)
    local s = t * t * (3 - 2 * t)
    local CurrentLoc = self:K2_GetActorLocation()
    local NewZ = self.ReturnStartZ + (self.OriginZ - self.ReturnStartZ) * s
    self:K2_SetActorLocation({X=CurrentLoc.X, Y=CurrentLoc.Y, Z=NewZ}, false, nil, false)
    if t >= 1.0 then
        self:ClearReturnTimer()
        self.Phase = PHASE_IDLE
        self.bIsRunning = false
        ugcprint("CG014_跳楼机: 已回归原点")
    end
end
function CG014:ClearReturnTimer()
    if self.ReturnTimer then
        UGCGameSystem.ClearTimer(self, self.ReturnTimer)
        self.ReturnTimer = nil
    end
end
function CG014:GetReplicatedProperties()
    return {"Phase", "bIsRunning"}
end
function CG014:GetAvailableServerRPCs()
    return {"StartAllTimers", "StopAllTimers", "StartRise", "StartFall", "ReturnToOrigin", "StartSingleMotion", "JoinPlayer", "LeavePlayer"}
end
--- 后续玩家加入跳楼机（使用座椅系统，随机分配空闲座椅）
function CG014:JoinPlayer(PC)
    ugcprint(string.format("【CG014_跳楼机+JoinPlayer】=== 玩家加入 PC=%s ===", tostring(PC)))
    if not PC then
        ugcprint("【CG014_跳楼机+JoinPlayer】错误: PC为nil")
        return
    end
    -- 安全检查：跳楼机必须已在运行中才允许加入
    if not self._MotionStarted and not self.bIsRunning then
        ugcprint(string.format("【CG014_跳楼机+JoinPlayer】跳楼机未运行，拒绝加入 _MotionStarted=%s bIsRunning=%s",
            tostring(self._MotionStarted), tostring(self.bIsRunning)))
        return
    end
    self:_AttachPawn(PC)
    ugcprint(string.format("【CG014_跳楼机+JoinPlayer】=== 加入完毕 PC=%s 玩家总数=%d ===", tostring(PC), self._PlayerCount))
end
--- 玩家离开跳楼机（释放座椅）
function CG014:LeavePlayer(PC)
    ugcprint(string.format("【CG014_跳楼机+LeavePlayer】=== 玩家离开 PC=%s ===", tostring(PC)))
    if not PC then
        ugcprint("【CG014_跳楼机+LeavePlayer】错误: PC为nil")
        return
    end
    local wasRegistered = (self._RidingPlayers and self._RidingPlayers[PC]) or (self._PlayerSeat and self._PlayerSeat[PC])
    RideOccupancyManager.UnregisterPlayer(PC, self)
    if not wasRegistered then
        ugcprint("【CG014_跳楼机+LeavePlayer】重复请求或玩家不在跳楼机，跳过")
        return
    end
    self._RidingPlayers = self._RidingPlayers or {}
    self._RidingPlayers[PC] = nil
    self._PlayerCount = math.max(0, (self._PlayerCount or 0) - 1)
    ugcprint(string.format("【CG014_跳楼机+LeavePlayer】剩余玩家数=%d HasAuthority=%s", self._PlayerCount, tostring(self:HasAuthority())))
    
    -- 服务端分离指定玩家
    if self:HasAuthority() then
        self:_DetachPawn(PC)
        ugcprint(string.format("【CG014_跳楼机+LeavePlayer】服务端已分离玩家 %s", tostring(PC)))
    else
        ugcprint("【CG014_跳楼机+LeavePlayer】客户端不执行分离逻辑")
    end
    
    -- 没有玩家了→停止跳楼机
    if self._PlayerCount <= 0 then
        ugcprint("【CG014_跳楼机+LeavePlayer】所有玩家已离开，停止跳楼机")
        if self:HasAuthority() then
            self:ClearAutoRestartTimers()
            self:StopSeatLockTimer()
            self:StopAllTimers()
        else
            ugcprint("【CG014_跳楼机+LeavePlayer】客户端不执行停止跳楼机逻辑")
        end
    end
    ugcprint(string.format("【CG014_跳楼机+LeavePlayer】=== 离开完毕 PC=%s ===", tostring(PC)))
end
return CG014
