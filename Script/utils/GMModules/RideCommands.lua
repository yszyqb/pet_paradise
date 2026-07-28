local RideCommands = {}

-- ======================== 木马调试 ========================

--- 获取场景中所有木马Actor（服务端使用）
---@param PC UGCPlayerController 玩家控制器
---@return muma_Blueprint_C[]
local function GetAllMumaActors(PC)
    if not PC then
        ugcprint("GM: 无法获取PlayerController")
        return {}
    end
    local MumaClassPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/muma_Blueprint.muma_Blueprint_C')
    local MumaClass = UGCObjectUtility.LoadClass(MumaClassPath)
    if not MumaClass then
        ugcprint("GM: 无法加载木马蓝图类")
        return {}
    end
    ---@type muma_Blueprint_C[]
    return UGCActorComponentUtility.GetAllActorsOfClass(PC, MumaClass)
end

--- 开启木马所有定时器（服务端执行）
function RideCommands.S_StartAllTimers(self, param, PC)
    local ActorList = GetAllMumaActors(PC)
    if #ActorList == 0 then
        ugcprint("GM: 场景中未找到木马Actor")
        return
    end
    for _, Actor in pairs(ActorList) do
        Actor:StartAllTimers(PC)
    end
    ugcprint("GM: 服务端已开启所有木马定时器")
end

--- 关闭木马所有定时器（服务端执行）
function RideCommands.S_StopAllTimers(self, param, PC)
    local ActorList = GetAllMumaActors(PC)
    if #ActorList == 0 then
        ugcprint("GM: 场景中未找到木马Actor")
        return
    end
    for _, Actor in pairs(ActorList) do
        Actor:StopAllTimers()
    end
    ugcprint("GM: 服务端已关闭所有木马定时器")
end

-- ======================== 跳楼机调试 ========================

--- 获取场景中所有跳楼机 Actor（服务端使用）
---@param PC UGCPlayerController 玩家控制器
---@return CG014_Version_2050_Transport01_Blueprint_C[]
local function GetAllDropTowerActors(PC)
    if not PC then
        ugcprint("GM: 无法获取PlayerController")
        return {}
    end
    local ClassPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/CG014_Version_2050_Transport01_Blueprint.CG014_Version_2050_Transport01_Blueprint_C')
    local Class = UGCObjectUtility.LoadClass(ClassPath)
    if not Class then
        ugcprint("GM: 无法加载跳楼机蓝图类")
        return {}
    end
    ---@type CG014_Version_2050_Transport01_Blueprint_C[]
    return UGCActorComponentUtility.GetAllActorsOfClass(PC, Class)
end

--- 辅助：遍历所有跳楼机并调用指定方法
local function ForEachDropTower(PC, methodName, ...)
    local ActorList = GetAllDropTowerActors(PC)
    if #ActorList == 0 then
        ugcprint("GM: 场景中未找到跳楼机Actor")
        return
    end
    for _, Actor in pairs(ActorList) do
        Actor[methodName](Actor, ...)
    end
    ugcprint(string.format("GM: 服务端已执行 %s", methodName))
end

--- 完整流程
function RideCommands.S_StartDropTower(self, param, PC)
    ForEachDropTower(PC, "StartAllTimers")
end

--- 停止并回归
function RideCommands.S_StopDropTower(self, param, PC)
    ForEachDropTower(PC, "StopAllTimers")
end

--- 返回初始位置
function RideCommands.S_ReturnToOrigin(self, param, PC)
    ForEachDropTower(PC, "ReturnToOrigin")
end

--- 传送到跳楼机位置
function RideCommands.S_TeleportToDropTower(self, param, PC)
    if not PC then
        ugcprint("GM: 无法获取PlayerController")
        return
    end
    local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(PC)
    if not Pawn then
        ugcprint("GM: Pawn为nil")
        return
    end
    Pawn:K2_SetActorLocation({X=24451.449219, Y=37855.101562, Z=1241.536377}, false, nil, false)
    if Pawn.CharacterMovement then
        Pawn.CharacterMovement.GravityScale = 0
        Pawn.CharacterMovement:SetMovementMode(0)
    end
    ugcprint("GM: 玩家已传送到跳楼机位置，重力已解除")
end

-- ======================== 摩天轮调试 ========================

--- 获取场景中所有摩天轮 Actor（服务端使用）
---@param PC UGCPlayerController 玩家控制器
---@return motianlunNew_C[]
local function GetAllFerrisWheelActors(PC)
    if not PC then
        ugcprint("GM: 无法获取PlayerController")
        return {}
    end
    local ClassPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/motianlunNew.motianlunNew_C')
    local Class = UGCObjectUtility.LoadClass(ClassPath)
    if not Class then
        ugcprint("GM: 无法加载摩天轮蓝图类")
        return {}
    end
    ---@type motianlunNew_C[]
    return UGCActorComponentUtility.GetAllActorsOfClass(PC, Class)
end

--- 辅助：遍历所有摩天轮并调用指定方法
local function ForEachFerrisWheel(PC, methodName, ...)
    local ActorList = GetAllFerrisWheelActors(PC)
    if #ActorList == 0 then
        ugcprint("GM: 场景中未找到摩天轮Actor")
        return
    end
    for _, Actor in pairs(ActorList) do
        Actor[methodName](Actor, ...)
    end
    ugcprint(string.format("GM: 服务端已执行 %s", methodName))
end

--- 启动摩天轮（加速→匀速）
function RideCommands.S_StartFerrisWheel(self, param, PC)
    ForEachFerrisWheel(PC, "StartAllTimers", PC)
end

--- 停止摩天轮（减速→停止）
function RideCommands.S_StopFerrisWheel(self, param, PC)
    ForEachFerrisWheel(PC, "StopAllTimers")
end

--- 重置摩天轮（立即暂停所有运动）
function RideCommands.S_ResetFerrisWheel(self, param, PC)
    ForEachFerrisWheel(PC, "ResetAllMotion")
end

-- ======================== 木马序号调试（GM新增） ========================

--- 列出所有木马序号和状态（服务端执行）
function RideCommands.S_ListMumaHorses(self, param, PC)
    local ActorList = GetAllMumaActors(PC)
    if #ActorList == 0 then
        ugcprint("GM: 场景中未找到木马Actor")
        return
    end
    for _, Actor in pairs(ActorList) do
        ugcprint("===== 木马列表 =====")
        ugcprint(string.format("总匹数: %d", #Actor.HorseList))
        for i, HorseData in ipairs(Actor.HorseList) do
            local Loc = HorseData.Actor:K2_GetActorLocation()
            local occupied = (Actor._OccupiedHorses and Actor._OccupiedHorses[HorseData.Actor]) and "已占用" or "空闲"
            ugcprint(string.format("  第%02d号木马  位置=(%.0f, %.0f, %.0f)  状态=%s",
                i, Loc.X, Loc.Y, Loc.Z, occupied))
        end
        ugcprint("=====================")
    end
end

--- 启动木马并吸附到指定序号木马（服务端执行）
function RideCommands.S_StartMumaByIndex(self, param, PC)
    local horseIndex = tonumber(param)
    if not horseIndex or horseIndex < 1 then
        ugcprint("GM: 请输入有效的木马序号（从1开始），如: 3")
        return
    end
    local ActorList = GetAllMumaActors(PC)
    if #ActorList == 0 then
        ugcprint("GM: 场景中未找到木马Actor")
        return
    end
    for _, Actor in pairs(ActorList) do
        Actor:StartAllTimersByIndex(PC, horseIndex)
    end
    ugcprint(string.format("GM: 已启动木马并吸附玩家到第%d号木马", horseIndex))
end

--- 传送到仓库/牧场位置
function RideCommands.S_TeleportToWarehouse(self, param, PC)
    if not PC then
        ugcprint("GM: 无法获取PlayerController")
        return
    end
    local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(PC)
    if not Pawn then
        ugcprint("GM: Pawn为nil")
        return
    end
    Pawn:K2_SetActorLocation({X=22058.283203, Y=34191.171875, Z=-812.594116}, false, nil, false)
    ugcprint("GM: 玩家已传送到仓库位置 (22058.3, 34191.2, -812.6)")
end

return RideCommands
