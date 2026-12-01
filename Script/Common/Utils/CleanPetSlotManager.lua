-- 清洗位占用管理：服务端唯一真相源，负责清洗区内宠物站立位的分配、宠物登记与异常回收。
-- 站位布局：需求给出的四个角只用于划定可站立区域的边界；站位不是固定网格，而是从边界内「整体内缩 + 排除四角」
-- 的候选点里，按「离区域中心最近优先、且与已选站位间距不小于宠物直径」逐个挑出，
-- 因此天然是「先占满中心、再逐圈向外铺开」，且任意两只宠物不会重叠。
-- 容量分两档：主档（间距 >= 宠物直径，主档位数量覆盖房间人数上限）与次密档（主档占满后才启用，间距更小）。
-- 仅在服务端维护：客户端不参与占位判定，落点一律由服务端算好后写入宠物位置。
-- 占用表以宠物 Actor 为键，天然幂等；所有回收入口都允许重复调用，重复调用返回 false 但不报错。
local CleanPetSlotManager = {}

-- 需求给定的清洗区四角，仅用于划定边界（顺序：东 → 东北 → 西南 → 南，首尾相接构成凸四边形）。
-- 实测：三点 Z=557.097046 为水面高度，东角 Z=503.916260 为池内台阶面高度，二者都不是宠物站立点。
local BOUNDARY_CORNERS = {
    { X = 21916.195312, Y = 36982.785156 }, -- 东（靠池底台阶一侧）
    { X = 21727.363281, Y = 37269.257812 }, -- 东北
    { X = 21331.408203, Y = 37043.273438 }, -- 西南
    { X = 21475.572266, Y = 36737.824219 }, -- 南
}
-- 站立面高度（水面顶面）＝ 557.097046，是宠物「脚底」应当贴住的高度，不是 Actor 中心。
-- 实测：宠物胶囊 CapsuleHalfHeight=88（PetBase CDO），所以 Actor 中心 = 站立面 + 88×体型缩放。
-- 旧值 540.748474 把「中心」当成了落点，比水面低 16.35，宠物体下陷约 104，表现为「先沉在水里、做动作时被顶回水面」。
local STAND_SURFACE_Z = 557.097046
local PET_CAPSULE_DIAMETER = 68 -- 宠物碰撞胶囊直径（PetBase 蓝图 CDO 实测 CapsuleRadius=34）
local EDGE_CLEARANCE = 45 -- 站位到区域边界的最小距离（世界单位）：整体往里缩，避免宠物贴池壁看不见
local CORNER_CLEARANCE = 80 -- 站位到最近角落的最小距离：四个角落不参与候选，避免宠物缩在死角
local PRIMARY_MIN_GAP = 68.2 -- 主档最小间距（胶囊直径 68；区域面积有限，再放宽就凑不满 20 个主档位，故只留 0.2 余量）
local OVERFLOW_MIN_GAP = 56 -- 次密档最小间距（仅主档占满后启用，胶囊轻微贴近但绝不完全重合）
local CANDIDATE_STEPS = 91 -- 参数域每轴候选采样数；91 时贪心布点能铺出 21 个主档位，再稀会掉到 18~19 个

-- 场景内固定障碍：候选点若与障碍重叠，宠物会被卡进看不见的碰撞体，因此按「障碍半径 + 宠物半径」整体排除。
-- 实测 Character4_2 位于 PersistentLevel，是 UClass=Character、无 SkeletalMesh 的空占位角色，胶囊半径 34、半高 88，
-- 落在水池范围内且与站位候选点重叠，必须避让。
local STATIC_OBSTACLES = {
    { X = 21507.720703, Y = 37026.683594, Radius = 34, Name = "Character4_2" }, -- 水池内的空 Character 占位
}
local PET_CAPSULE_RADIUS = PET_CAPSULE_DIAMETER / 2 -- 宠物胶囊半径，用于叠加障碍半径
local FAR_DISTANCE_SQ = 1e18 -- 「无限远」的平方距离替身：不依赖 math.huge，兼容受限的 Lua 运行环境

local CENTER_X = (BOUNDARY_CORNERS[1].X + BOUNDARY_CORNERS[2].X + BOUNDARY_CORNERS[3].X + BOUNDARY_CORNERS[4].X) / 4 -- 区域中心X（四角质心）
local CENTER_Y = (BOUNDARY_CORNERS[1].Y + BOUNDARY_CORNERS[2].Y + BOUNDARY_CORNERS[3].Y + BOUNDARY_CORNERS[4].Y) / 4 -- 区域中心Y（四角质心）

--- 双线性插值：把参数域 (UnitU, UnitV)∈[-1,1]^2 映射到凸四边形内部。
--- 四个 (±1,±1) 角分别对应 东 / 东北 / 西南 / 南，任意参数组合都保证落在四边形内部。
--- @param UnitU number 横向归一化参数，-1..1
--- @param UnitV number 纵向归一化参数，-1..1
--- @return number worldX 世界坐标X
--- @return number worldY 世界坐标Y
local function BilinearPoint(UnitU, UnitV)
    local CornerEast, CornerNorthEast = BOUNDARY_CORNERS[1], BOUNDARY_CORNERS[2]
    local CornerSouthWest, CornerSouth = BOUNDARY_CORNERS[3], BOUNDARY_CORNERS[4]
    local WeightEast = (1 - UnitU) * (1 - UnitV) / 4
    local WeightNorthEast = (1 + UnitU) * (1 - UnitV) / 4
    local WeightSouthWest = (1 + UnitU) * (1 + UnitV) / 4
    local WeightSouth = (1 - UnitU) * (1 + UnitV) / 4
    local WorldX = WeightEast * CornerEast.X + WeightNorthEast * CornerNorthEast.X
        + WeightSouthWest * CornerSouthWest.X + WeightSouth * CornerSouth.X
    local WorldY = WeightEast * CornerEast.Y + WeightNorthEast * CornerNorthEast.Y
        + WeightSouthWest * CornerSouthWest.Y + WeightSouth * CornerSouth.Y
    return WorldX, WorldY
end

--- 点到线段的最短距离平方（用平方比较，避免开方）。
--- @param PointX number 点X
--- @param PointY number 点Y
--- @param StartX number 线段起点X
--- @param StartY number 线段起点Y
--- @param EndX number 线段终点X
--- @param EndY number 线段终点Y
--- @return number distanceSq 距离平方
local function PointSegmentDistanceSq(PointX, PointY, StartX, StartY, EndX, EndY)
    local DeltaX, DeltaY = EndX - StartX, EndY - StartY
    local LengthSq = DeltaX * DeltaX + DeltaY * DeltaY
    local Ratio = 0
    if LengthSq > 0 then
        Ratio = ((PointX - StartX) * DeltaX + (PointY - StartY) * DeltaY) / LengthSq
        if Ratio < 0 then
            Ratio = 0
        elseif Ratio > 1 then
            Ratio = 1
        end
    end
    local NearestX = StartX + Ratio * DeltaX
    local NearestY = StartY + Ratio * DeltaY
    local OffsetX, OffsetY = PointX - NearestX, PointY - NearestY
    return OffsetX * OffsetX + OffsetY * OffsetY
end

--- 生成候选点池：在参数域均匀采样，剔除「离边界太近」与「离角落太近」的点。
--- @return table pool 候选点数组，元素为 { X, Y, CenterDistSq }
local function BuildCandidatePool()
    local EdgeClearanceSq = EDGE_CLEARANCE * EDGE_CLEARANCE
    local CornerClearanceSq = CORNER_CLEARANCE * CORNER_CLEARANCE
    local Step = (CANDIDATE_STEPS > 1) and (2 / (CANDIDATE_STEPS - 1)) or 0
    local Pool = {}
    for RowIndex = 1, CANDIDATE_STEPS do
        local UnitV = -1 + Step * (RowIndex - 1)
        for ColumnIndex = 1, CANDIDATE_STEPS do
            local UnitU = -1 + Step * (ColumnIndex - 1)
            local WorldX, WorldY = BilinearPoint(UnitU, UnitV)

            local EdgeDistanceSq = FAR_DISTANCE_SQ -- 到四条边的最短距离平方
            for EdgeIndex = 1, 4 do
                local StartCorner = BOUNDARY_CORNERS[EdgeIndex]
                local EndCorner = BOUNDARY_CORNERS[EdgeIndex % 4 + 1]
                local EdgeSq = PointSegmentDistanceSq(WorldX, WorldY, StartCorner.X, StartCorner.Y, EndCorner.X, EndCorner.Y)
                if EdgeSq < EdgeDistanceSq then
                    EdgeDistanceSq = EdgeSq
                end
            end
            if EdgeDistanceSq >= EdgeClearanceSq then
                local CornerDistanceSq = FAR_DISTANCE_SQ -- 到最近角点的距离平方
                for CornerIndex = 1, 4 do
                    local Corner = BOUNDARY_CORNERS[CornerIndex]
                    local OffsetX, OffsetY = WorldX - Corner.X, WorldY - Corner.Y
                    local CornerSq = OffsetX * OffsetX + OffsetY * OffsetY
                    if CornerSq < CornerDistanceSq then
                        CornerDistanceSq = CornerSq
                    end
                end
                if CornerDistanceSq >= CornerClearanceSq then
                    local BlockedByObstacle = false -- 是否被场景固定障碍挡住
                    for ObstacleIndex = 1, #STATIC_OBSTACLES do
                        local Obstacle = STATIC_OBSTACLES[ObstacleIndex]
                        local RequiredGap = Obstacle.Radius + PET_CAPSULE_RADIUS -- 障碍半径与宠物半径之和
                        local OffsetX, OffsetY = WorldX - Obstacle.X, WorldY - Obstacle.Y
                        if OffsetX * OffsetX + OffsetY * OffsetY < RequiredGap * RequiredGap then
                            BlockedByObstacle = true
                            break
                        end
                    end
                    if not BlockedByObstacle then
                        local CenterOffsetX, CenterOffsetY = WorldX - CENTER_X, WorldY - CENTER_Y
                        Pool[#Pool + 1] = {
                            X = WorldX,
                            Y = WorldY,
                            CenterDistSq = CenterOffsetX * CenterOffsetX + CenterOffsetY * CenterOffsetY,
                        }
                    end
                end
            end
        end
    end
    return Pool
end

--- 从候选池里按「中心优先 + 最小间距」逐个挑选站位，追加到 Chosen。
--- 每轮在「与已选站位间距达标」的候选里取离中心最近的一个，取不到即结束。
--- @param Pool table 候选点池
--- @param MinDistSq table 每个候选点到已选站位的最近距离平方（会被本函数原地更新）
--- @param MinGapSq number 允许的最小间距平方
--- @param Chosen table 已选站位数组（追加写入，元素为 { X, Y, Z }）
--- @return number pickedCount 本次新增的站位数量
local function PickSlots(Pool, MinDistSq, MinGapSq, Chosen)
    local PickedCount = 0
    while true do
        local BestIndex = nil -- 本轮选中的候选下标
        local BestCenterDistSq = nil -- 本轮候选里离中心最近的平方距离
        for Index = 1, #Pool do
            if MinDistSq[Index] >= MinGapSq then
                local CenterDistSq = Pool[Index].CenterDistSq
                if BestCenterDistSq == nil or CenterDistSq < BestCenterDistSq then
                    BestCenterDistSq = CenterDistSq
                    BestIndex = Index
                end
            end
        end
        if BestIndex == nil then
            break
        end

        Chosen[#Chosen + 1] = { X = Pool[BestIndex].X, Y = Pool[BestIndex].Y, Z = STAND_SURFACE_Z }
        MinDistSq[BestIndex] = -1 -- -1 表示该候选已被选中，不再参与后续挑选
        for Index = 1, #Pool do
            if MinDistSq[Index] >= 0 then
                local OffsetX = Pool[Index].X - Pool[BestIndex].X
                local OffsetY = Pool[Index].Y - Pool[BestIndex].Y
                local DistanceSq = OffsetX * OffsetX + OffsetY * OffsetY
                if DistanceSq < MinDistSq[Index] then
                    MinDistSq[Index] = DistanceSq
                end
            end
        end
        PickedCount = PickedCount + 1
    end
    return PickedCount
end

--- 构建两档站位表：先按主档间距铺满，再按次密档间距补位。
--- @return table slots 站位数组（索引即站位号，1..主档数量 为主档，之后为次密档）
--- @return number primaryCount 主档站位数量
local function BuildSlotLocations()
    local Pool = BuildCandidatePool()
    local MinDistSq = {}
    for Index = 1, #Pool do
        MinDistSq[Index] = FAR_DISTANCE_SQ
    end

    local Slots = {}
    local PrimaryCount = PickSlots(Pool, MinDistSq, PRIMARY_MIN_GAP * PRIMARY_MIN_GAP, Slots)
    PickSlots(Pool, MinDistSq, OVERFLOW_MIN_GAP * OVERFLOW_MIN_GAP, Slots)
    return Slots, PrimaryCount
end

local SLOT_LOCATIONS, PRIMARY_SLOT_COUNT = BuildSlotLocations() -- 清洗位坐标表（索引即站位号）与主档数量
local SLOT_COUNT = #SLOT_LOCATIONS -- 站位总数（主档 + 次密档）
if SLOT_COUNT == 0 then
    -- 极端保护：区域被收得太小导致一个候选点都不合格时，至少保证中心有一个可站立点
    SLOT_LOCATIONS[1] = { X = CENTER_X, Y = CENTER_Y, Z = STAND_SURFACE_Z }
    SLOT_COUNT = 1
    PRIMARY_SLOT_COUNT = 1
end
local OVERFLOW_LOCATION = { -- 全部站位占满后的兜底落点（区域中心），仅异常情况才会用到
    X = CENTER_X,
    Y = CENTER_Y,
    Z = STAND_SURFACE_Z,
}
local OVERFLOW_SLOT_INDEX = 0 -- 兜底占用的伪站位号，不参与正常站位编号
local CLEAN_BEHAVIOR = 5 -- 宠物 Behavior=5 表示清洗中，用于兜底校验占位是否仍然成立
local STALE_GRACE_SECONDS = 3 -- 兜底校验宽限期，避开「先占位、后写 Behavior」的启动窗口

local Occupants = {} -- 宠物Actor -> { SlotIndex, Location, OwnerUID, OwnerController, AcquiredAt, IsOverflow }

--- 读取当前服务端时间戳，失败时返回 0（仅用于宽限期判断，不参与业务判定）。
--- @return number timestamp 秒级时间戳
local function NowSeconds()
    local ok, now = pcall(function()
        return os.time()
    end)
    if ok and tonumber(now) then
        return tonumber(now)
    end
    return 0
end

--- 安全判断宠物 Actor 是否仍然有效，没有引擎接口的环境按有效处理（与 OwnedPetHelper 保持一致）。
--- @param actor AActor|nil 待校验对象
--- @return boolean valid 是否有效
local function IsValidActor(actor)
    if not actor then
        return false
    end
    if UE and UE.IsValid then
        local ok, valid = pcall(function()
            return UE.IsValid(actor)
        end)
        if ok then
            return valid == true
        end
    end
    return true
end

--- 读取宠物 Behavior 属性，失败时返回 nil（nil 表示无法判定，不作为回收依据）。
--- @param petActor AActor 宠物Actor
--- @return number|nil behavior 当前行为编号
local function ReadBehavior(petActor)
    if not petActor or not UGCAttributeSystem then
        return nil
    end
    local ok, value = pcall(function()
        return UGCAttributeSystem.GetGameAttributeValue(petActor, "Behavior")
    end)
    if ok and tonumber(value) then
        return tonumber(value)
    end
    return nil
end

--- 复制坐标，避免调用方改到占位表内的常量。
--- @param location table|nil 坐标表
--- @return table|nil copy 坐标副本
local function CopyLocation(location)
    if not location then
        return nil
    end
    return { X = location.X, Y = location.Y, Z = location.Z }
end

--- 解析玩家 UID，失败时返回 nil（仅用于按玩家回收，缺失时不影响按宠物回收）。
--- @param ownerController UGCPlayerController_C|nil 玩家控制器
--- @return number|nil uid 玩家UID
local function ResolveOwnerUID(ownerController)
    if not ownerController or not UGCGameSystem then
        return nil
    end
    local ok, uid = pcall(function()
        return UGCGameSystem.GetUIDByPlayerController(ownerController)
    end)
    if ok and tonumber(uid) then
        return tonumber(uid)
    end
    return nil
end

--- 判断某站位是否已被占用（伪站位不参与）。
--- @param slotIndex number 站位号
--- @return boolean occupied 是否已占用
local function IsSlotOccupied(slotIndex, skipPetActor)
    for petActor, entry in pairs(Occupants) do
        if petActor ~= skipPetActor and entry.SlotIndex == slotIndex then
            return true
        end
    end
    return false
end

--- 清理失效占位：宠物已销毁，或 Behavior 已不是清洗中且超过宽限期。
--- 「先占位、后写 Behavior」的启动窗口由宽限期避开，避免自己把自己的占位清掉。
--- @param reason string 清理原因，仅用于日志
--- @param keepPetActor AActor|nil 本次需要保留的宠物（正在分配站位的那只）
--- @return number removedCount 清理掉的占位数量
local function PruneStaleOccupants(reason, keepPetActor)
    local removedCount = 0
    local now = NowSeconds()
    for petActor, entry in pairs(Occupants) do
        if petActor ~= keepPetActor then
            local shouldRelease = false -- 本条占位是否应当回收
            local releaseReason = "" -- 回收原因
            if not IsValidActor(petActor) then
                shouldRelease = true
                releaseReason = "宠物已失效"
            else
                local behavior = ReadBehavior(petActor)
                local age = now - (tonumber(entry.AcquiredAt) or now)
                if behavior ~= nil and behavior ~= CLEAN_BEHAVIOR and age >= STALE_GRACE_SECONDS then
                    shouldRelease = true
                    releaseReason = "Behavior已不是清洗中=" .. tostring(behavior)
                end
            end
            if shouldRelease then
                Occupants[petActor] = nil
                removedCount = removedCount + 1
                ugcprint("【CleanPetSlotManager+PruneStaleOccupants】回收失效占位: SlotIndex=" .. tostring(entry.SlotIndex)
                    .. ", Pet=" .. tostring(petActor) .. ", Reason=" .. releaseReason .. ", Trigger=" .. tostring(reason))
            end
        end
    end
    return removedCount
end

--- 获取站位坐标副本。
--- @param slotIndex number 站位号，1..SLOT_COUNT
--- @return table|nil location 坐标副本
function CleanPetSlotManager.GetSlotLocation(slotIndex)
    local index = tonumber(slotIndex)
    if not index or index < 1 or index > SLOT_COUNT then
        return nil
    end
    return CopyLocation(SLOT_LOCATIONS[index])
end

--- 获取兜底落点坐标副本。
--- @return table location 坐标副本
function CleanPetSlotManager.GetOverflowLocation()
    return CopyLocation(OVERFLOW_LOCATION)
end

--- 查询宠物当前占用的站位。
--- @param petActor AActor 宠物Actor
--- @return number|nil slotIndex 站位号，未占用返回 nil
--- @return table|nil location 站位坐标副本
function CleanPetSlotManager.GetPetSlot(petActor)
    if not petActor then
        return nil, nil
    end
    local entry = Occupants[petActor]
    if not entry then
        return nil, nil
    end
    return entry.SlotIndex, CopyLocation(entry.Location)
end

--- 分配清洗位并登记占用。
--- 规则：站位表按「离区域中心由近及远」生成，顺序取第一个空位即可，因此天然中心优先、逐步向外铺开；
--- 主档占满后自动使用次密档；次密档也占满才落到区域中心兜底点，不阻塞玩法。
--- @param petActor AActor 待分配的宠物Actor
--- @param ownerController UGCPlayerController_C|nil 宠物主人控制器
--- @param referenceLocation table|nil 玩家坐标，仅写入日志便于排查，不参与选位（选位必须全局中心优先）
--- @return number|nil slotIndex 站位号（0 表示全部占满后的中心兜底）
--- @return table|nil location 站位坐标副本
--- @return boolean isOverflow 是否已超出主档容量（true=次密档或中心兜底）
--- @return boolean reused 是否复用宠物已有占位
function CleanPetSlotManager.AcquireSlot(petActor, ownerController, referenceLocation)
    if not IsValidActor(petActor) then
        ugcprint("【CleanPetSlotManager+AcquireSlot】错误: 宠物无效，拒绝分配站位, Pet=" .. tostring(petActor))
        return nil, nil, false, false
    end

    PruneStaleOccupants("AcquireSlot", petActor)

    local existing = Occupants[petActor]
    if existing then
        return existing.SlotIndex, CopyLocation(existing.Location), existing.IsOverflow == true, true
    end

    -- 从站位号 1 开始顺序扫描：站位表按中心优先生成，第一个空位就是当前最靠中心的可用位
    local chosenIndex = nil -- 选中的站位号
    for slotIndex = 1, SLOT_COUNT do
        if not IsSlotOccupied(slotIndex, petActor) then
            chosenIndex = slotIndex
            break
        end
    end

    local slotIndex = OVERFLOW_SLOT_INDEX -- 实际站位号
    local slotLocation = OVERFLOW_LOCATION -- 实际落点
    local isOverflow = true -- 是否已超出主档容量
    local tierName = "中心兜底" -- 档位名称，仅用于日志
    if chosenIndex ~= nil then
        slotIndex = chosenIndex
        slotLocation = SLOT_LOCATIONS[chosenIndex]
        if chosenIndex > PRIMARY_SLOT_COUNT then
            isOverflow = true
            tierName = "次密档"
        else
            isOverflow = false
            tierName = "主档"
        end
    end

    Occupants[petActor] = {
        SlotIndex = slotIndex,
        Location = CopyLocation(slotLocation),
        OwnerUID = ResolveOwnerUID(ownerController),
        OwnerController = ownerController,
        AcquiredAt = NowSeconds(),
        IsOverflow = isOverflow,
    }
    ugcprint("【CleanPetSlotManager+AcquireSlot】占用登记: SlotIndex=" .. tostring(slotIndex)
        .. ", Tier=" .. tierName
        .. ", IsOverflow=" .. tostring(isOverflow)
        .. ", Pet=" .. tostring(petActor)
        .. ", Owner=" .. tostring(ownerController)
        .. ", Location=(" .. tostring(slotLocation.X) .. "," .. tostring(slotLocation.Y) .. "," .. tostring(slotLocation.Z) .. ")"
        .. ", Reference=" .. tostring(referenceLocation and ("(" .. tostring(referenceLocation.X) .. "," .. tostring(referenceLocation.Y) .. "," .. tostring(referenceLocation.Z) .. ")") or "nil"))

    return slotIndex, CopyLocation(slotLocation), isOverflow, false
end

--- 按宠物回收占位，任何停止清洗/销毁/换宠路径都走这里。
--- @param petActor AActor 宠物Actor
--- @param reason string 回收原因，仅用于日志
--- @return boolean released 是否确实回收了一条占位
function CleanPetSlotManager.ReleasePet(petActor, reason)
    if not petActor then
        return false
    end
    local entry = Occupants[petActor]
    if not entry then
        return false
    end
    Occupants[petActor] = nil
    ugcprint("【CleanPetSlotManager+ReleasePet】回收占位: SlotIndex=" .. tostring(entry.SlotIndex)
        .. ", Pet=" .. tostring(petActor) .. ", Owner=" .. tostring(entry.OwnerController) .. ", Reason=" .. tostring(reason))
    return true
end

--- 按玩家回收其名下全部占位，用于玩家离场/控制失效。
--- @param ownerController UGCPlayerController_C|nil 玩家控制器
--- @param reason string 回收原因，仅用于日志
--- @return number releasedCount 回收数量
function CleanPetSlotManager.ReleaseByController(ownerController, reason)
    if not ownerController then
        return 0
    end
    local ownerUID = ResolveOwnerUID(ownerController)
    local releasedCount = 0
    for petActor, entry in pairs(Occupants) do
        local matched = (entry.OwnerController == ownerController)
            or (ownerUID ~= nil and tonumber(entry.OwnerUID) == ownerUID)
        if matched then
            Occupants[petActor] = nil
            releasedCount = releasedCount + 1
            ugcprint("【CleanPetSlotManager+ReleaseByController】回收占位: SlotIndex=" .. tostring(entry.SlotIndex)
                .. ", Pet=" .. tostring(petActor) .. ", OwnerUID=" .. tostring(entry.OwnerUID) .. ", Reason=" .. tostring(reason))
        end
    end
    return releasedCount
end

--- 按 UID 回收占位，用于控制器引用已丢失但 UID 已知的场景。
--- @param ownerUID number|string 玩家UID
--- @param reason string 回收原因，仅用于日志
--- @return number releasedCount 回收数量
function CleanPetSlotManager.ReleaseByUID(ownerUID, reason)
    local targetUID = tonumber(ownerUID)
    if not targetUID then
        return 0
    end
    local releasedCount = 0
    for petActor, entry in pairs(Occupants) do
        if tonumber(entry.OwnerUID) == targetUID then
            Occupants[petActor] = nil
            releasedCount = releasedCount + 1
            ugcprint("【CleanPetSlotManager+ReleaseByUID】回收占位: SlotIndex=" .. tostring(entry.SlotIndex)
                .. ", Pet=" .. tostring(petActor) .. ", OwnerUID=" .. tostring(targetUID) .. ", Reason=" .. tostring(reason))
        end
    end
    return releasedCount
end

--- 清空全部占位，用于 DS 关闭/整局重置。
--- @param reason string 回收原因，仅用于日志
--- @return number releasedCount 回收数量
function CleanPetSlotManager.ReleaseAll(reason)
    local releasedCount = 0
    for petActor, entry in pairs(Occupants) do
        Occupants[petActor] = nil
        releasedCount = releasedCount + 1
        ugcprint("【CleanPetSlotManager+ReleaseAll】回收占位: SlotIndex=" .. tostring(entry.SlotIndex)
            .. ", Pet=" .. tostring(petActor) .. ", OwnerUID=" .. tostring(entry.OwnerUID) .. ", Reason=" .. tostring(reason))
    end
    return releasedCount
end

--- 当前占位数量（含兜底）。
--- @return number count 占位数量
function CleanPetSlotManager.GetOccupiedCount()
    local count = 0
    for _ in pairs(Occupants) do
        count = count + 1
    end
    return count
end

--- 站位总数（主档 + 次密档）。
--- @return number count 站位数量
function CleanPetSlotManager.GetSlotCount()
    return SLOT_COUNT
end

--- 主档站位数量：该数量以内两两间距 >= 宠物直径，超出后才进入次密档。
--- @return number count 主档站位数量
function CleanPetSlotManager.GetPrimarySlotCount()
    return PRIMARY_SLOT_COUNT
end

--- 服务端占位快照，供 GM/日志排查。
--- @return table snapshot 占位明细数组（按站位号升序）
function CleanPetSlotManager.GetSnapshot()
    local snapshot = {}
    local now = NowSeconds()
    for petActor, entry in pairs(Occupants) do
        table.insert(snapshot, {
            SlotIndex = entry.SlotIndex,
            PetActor = petActor,
            OwnerUID = entry.OwnerUID,
            IsOverflow = entry.IsOverflow == true,
            AgeSeconds = now - (tonumber(entry.AcquiredAt) or now),
            Location = CopyLocation(entry.Location),
        })
    end
    table.sort(snapshot, function(left, right)
        return (tonumber(left.SlotIndex) or 0) < (tonumber(right.SlotIndex) or 0)
    end)
    return snapshot
end

return CleanPetSlotManager
