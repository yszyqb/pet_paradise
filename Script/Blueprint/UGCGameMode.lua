---@class UGCGameMode_C:BP_UGCGameBase_C
--Edit Below--
local UGCGameMode = {} -- 游戏模式模块表。

local TARGET_PLAYER_COUNT = 4 -- 局内目标玩家人数，与商业化测试用例「成局人数与设定一致-最大人数4」保持一致；如需恢复五人同门口径，改为 5 即可。
local MAX_PLAYER_COUNT = 4 -- 局内允许的最大玩家人数，超过后只做残留补人申请清理，不再提交新的补人申请。
local PLAYER_JOIN_DELAY_SECONDS = 5 -- 玩家事件后等待人数稳定的秒数。

--- 获取当前服务端在线玩家数量。
--- @param self UGCGameMode 游戏模式实例。
--- @return number|nil currentPlayerCount 当前在线玩家数量，读取失败时返回 nil。
local function GetCurrentPlayerCount(self)
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否拥有服务端权限。
    --[[ output log disabled ]]
    if not hasAuthority then
        ugcprint("【UGCGameMode+GetCurrentPlayerCount】错误: 当前不是服务端，不能读取全局在线玩家数量")
        ugcprint("【UGCGameMode+GetCurrentPlayerCount】出口: 失败-端侧不正确")
        return nil
    end

    local getOk, playerControllers = pcall(function() -- 当前在线玩家控制器读取结果。
        return UGCGameSystem.GetAllPlayerController()
    end)
    if not getOk then
        ugcprint("【UGCGameMode+GetCurrentPlayerCount】错误: GetAllPlayerController调用失败, Error=" .. tostring(playerControllers))
        ugcprint("【UGCGameMode+GetCurrentPlayerCount】出口: 失败-API异常")
        return nil
    end
    if type(playerControllers) ~= "table" then
        ugcprint("【UGCGameMode+GetCurrentPlayerCount】错误: GetAllPlayerController返回值不是table, Value=" .. tostring(playerControllers))
        ugcprint("【UGCGameMode+GetCurrentPlayerCount】出口: 失败-返回值无效")
        return nil
    end

    local currentPlayerCount = #playerControllers -- 当前服务端在线玩家数量。
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return currentPlayerCount
end

--- 延迟安排一次人数检查，等待玩家控制器完成销毁或创建。
--- @param self UGCGameMode 游戏模式实例。
--- @param teamID number|nil 需要补人的玩法内队伍ID。
--- @param reason string 触发检查的原因。
--- @return nil 无返回值。
function UGCGameMode:SchedulePlayerJoinCheck(teamID, reason)
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否拥有服务端权限。
    --[[ output log disabled ]]

    if not hasAuthority then
        ugcprint("【UGCGameMode+SchedulePlayerJoinCheck】错误: 当前不是服务端，跳过补人检查安排")
        ugcprint("【UGCGameMode+SchedulePlayerJoinCheck】出口: 失败-端侧不正确")
        return
    end

    if teamID ~= nil then
        self._SupplementTeamID = teamID -- 最近一次有效的补人队伍ID。
    end
    if self._PlayerJoinCheckScheduled then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return
    end

    self._PlayerJoinCheckScheduled = true -- 标记人数检查定时器已安排。
    local timerOk, timerError = pcall(function() -- 延迟检查定时器创建结果。
        UGCTimerUtility.CreateLuaTimer(PLAYER_JOIN_DELAY_SECONDS, function() -- 延迟检查回调。
            self._PlayerJoinCheckScheduled = false -- 清除待执行检查标记。
            ugcprint("【UGCGameMode+SchedulePlayerJoinCheck】分支: 延迟检查开始执行")
            self:EnsurePlayerJoinCapacity()
        end, false)
    end)
    if not timerOk then
        self._PlayerJoinCheckScheduled = false
        ugcprint("【UGCGameMode+SchedulePlayerJoinCheck】错误: CreateLuaTimer调用失败, Error=" .. tostring(timerError))
        ugcprint("【UGCGameMode+SchedulePlayerJoinCheck】出口: 失败-定时器异常")
        return
    end

    --[[ output log disabled ]]
    --[[ output log disabled ]]
end

--- 根据当前人数和已申请人数补足至目标人数。
--- @param self UGCGameMode 游戏模式实例。
--- @return nil 无返回值。
function UGCGameMode:EnsurePlayerJoinCapacity()
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否拥有服务端权限。
    --[[ output log disabled ]]

    if not hasAuthority then
        ugcprint("【UGCGameMode+EnsurePlayerJoinCapacity】错误: 当前不是服务端，不能执行补人申请")
        ugcprint("【UGCGameMode+EnsurePlayerJoinCapacity】出口: 失败-端侧不正确")
        return
    end

    local currentPlayerCount = GetCurrentPlayerCount(self) -- 当前在线玩家数量。
    if currentPlayerCount == nil then
        ugcprint("【UGCGameMode+EnsurePlayerJoinCapacity】错误: 当前在线人数读取失败，取消本次补人申请")
        ugcprint("【UGCGameMode+EnsurePlayerJoinCapacity】出口: 失败-人数未知")
        return
    end

    local pendingPlayerJoinCount = tonumber(self._PendingPlayerJoinCount) or 0 -- 已申请但尚未成功加入的玩家数量。
    if currentPlayerCount >= TARGET_PLAYER_COUNT then
        if pendingPlayerJoinCount > 0 then
            local stopOk, stopError = pcall(function() -- 清理超过目标人数的残留补人申请。
                UGCGameSystem.StopPlayerJoin()
            end)
            if stopOk then
                self._PendingPlayerJoinCount = 0
                --[[ output log disabled ]]

            else
                ugcprint("【UGCGameMode+EnsurePlayerJoinCapacity】错误: StopPlayerJoin调用失败, Error=" .. tostring(stopError))
            end
        else
            --[[ output log disabled ]]

        end
        --[[ output log disabled ]]
        return
    end

    local requiredPlayerJoinCount = TARGET_PLAYER_COUNT - currentPlayerCount - pendingPlayerJoinCount -- 扣除在途申请后的实际缺口。
    --[[ output log disabled ]]

    if requiredPlayerJoinCount <= 0 then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return
    end

    local teamID = tonumber(self._SupplementTeamID) -- 本次补人使用的玩法内队伍ID。
    if teamID == nil then
        ugcprint("【UGCGameMode+EnsurePlayerJoinCapacity】错误: 未获取到有效TeamID，不能提交补人申请")
        ugcprint("【UGCGameMode+EnsurePlayerJoinCapacity】出口: 失败-TeamID缺失")
        return
    end

    local applyOk, applyError = pcall(function() -- 补人申请调用结果。
        UGCGameSystem.ApplyPlayerJoinLimitCount({ [teamID] = requiredPlayerJoinCount })
    end)
    if not applyOk then
        ugcprint("【UGCGameMode+EnsurePlayerJoinCapacity】错误: ApplyPlayerJoinLimitCount调用失败, Error=" .. tostring(applyError))
        ugcprint("【UGCGameMode+EnsurePlayerJoinCapacity】出口: 失败-补人申请异常")
        return
    end

    self._PendingPlayerJoinCount = pendingPlayerJoinCount + requiredPlayerJoinCount -- 记录新增的在途补人数量。
    --[[ output log disabled ]]

    --[[ output log disabled ]]
end

--- 初始化局内补人功能和玩家事件监听。
--- @param self UGCGameMode 游戏模式实例。
--- @return nil 无返回值。
function UGCGameMode:ReceiveBeginPlay()
    local hasAuthority = self and self:HasAuthority() or false -- 当前游戏模式是否拥有服务端权限。
    --[[ output log disabled ]]

    if not hasAuthority then
        ugcprint("【UGCGameMode+ReceiveBeginPlay】错误: 当前不是服务端，跳过局内补人初始化")
        ugcprint("【UGCGameMode+ReceiveBeginPlay】出口: 失败-端侧不正确")
        return
    end

    local openOk, openError = pcall(function() -- 开启局内补人功能的调用结果。
        UGCGameSystem.OpenPlayerJoin()
    end)
    if openOk then
        --[[ output log disabled ]]
    else
        ugcprint("【UGCGameMode+ReceiveBeginPlay】错误: OpenPlayerJoin调用失败, Error=" .. tostring(openError))
    end

    UGCGenericMessageSystem.ListenGlobalMessage(self, UGCGenericMessageSystem.Messages.UGC.Player.PlayerEnter, self,
        self.OnPlayerEnter)
    UGCGenericMessageSystem.ListenGlobalMessage(self, UGCGenericMessageSystem.Messages.UGC.Player.PlayerExit, self,
        self.OnPlayerExit)
    UGCGameSystem.ApplyPlayerJoinSucceededDelegate:Add(self.OnPlayerJoinSucceeded, self)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
end

--- 玩家进入后记录队伍并安排人数检查。
--- @param self UGCGameMode 游戏模式实例。
--- @param playerKey number 进入游戏的玩家PlayerKey。
--- @return nil 无返回值。
function UGCGameMode:OnPlayerEnter(playerKey)
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否拥有服务端权限。
    --[[ output log disabled ]]

    if not hasAuthority then
        ugcprint("【UGCGameMode+OnPlayerEnter】错误: 当前不是服务端，跳过人数检查")
        ugcprint("【UGCGameMode+OnPlayerEnter】出口: 失败-端侧不正确")
        return
    end

    local teamOk, teamID = pcall(function() -- 读取进入玩家玩法内队伍ID的结果。
        return UGCTeamSystem.GetTeamIDByPlayerKey(playerKey)
    end)
    if not teamOk or teamID == nil then
        ugcprint("【UGCGameMode+OnPlayerEnter】错误: 获取进入玩家TeamID失败, ErrorOrValue=" .. tostring(teamID))
        ugcprint("【UGCGameMode+OnPlayerEnter】出口: 失败-TeamID无效")
        return
    end

    self._SupplementTeamID = teamID -- 缓存当前对局可用于补人的队伍ID。
    --[[ output log disabled ]]
    self:SchedulePlayerJoinCheck(teamID, "PlayerEnter")
    --[[ output log disabled ]]
end

--- 玩家退出后延迟检查人数并补足缺口。
--- @param self UGCGameMode 游戏模式实例。
--- @param playerKey number 退出游戏的玩家PlayerKey。
--- @return nil 无返回值。
function UGCGameMode:OnPlayerExit(playerKey)
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否拥有服务端权限。
    --[[ output log disabled ]]

    if not hasAuthority then
        ugcprint("【UGCGameMode+OnPlayerExit】错误: 当前不是服务端，跳过补人检查")
        ugcprint("【UGCGameMode+OnPlayerExit】出口: 失败-端侧不正确")
        return
    end

    local teamOk, teamID = pcall(function() -- 在退出玩家销毁前读取其玩法内队伍ID。
        return UGCTeamSystem.GetTeamIDByPlayerKey(playerKey)
    end)
    if not teamOk then
        ugcprint("【UGCGameMode+OnPlayerExit】错误: 获取退出玩家TeamID调用失败, Error=" .. tostring(teamID))
        teamID = nil
    end
    if teamID == nil then
        teamID = self._SupplementTeamID -- 退出玩家TeamID不可读时使用最近缓存队伍ID。
        --[[ output log disabled ]]
    end

    --[[ output log disabled ]]
    self:SchedulePlayerJoinCheck(teamID, "PlayerExit")
    --[[ output log disabled ]]
end

--- 处理一次补人成功回调并同步在途申请数量。
--- @param self UGCGameMode 游戏模式实例。
--- @param uid number 补入玩家UID。
--- @param remainingPlayerCountToJoin number 补人申请剩余数量。
--- @return nil 无返回值。
function UGCGameMode:OnPlayerJoinSucceeded(uid, remainingPlayerCountToJoin)
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否拥有服务端权限。
    --[[ output log disabled ]]

    if not hasAuthority then
        ugcprint("【UGCGameMode+OnPlayerJoinSucceeded】错误: 当前不是服务端，跳过补人成功处理")
        ugcprint("【UGCGameMode+OnPlayerJoinSucceeded】出口: 失败-端侧不正确")
        return
    end

    local remainingCount = tonumber(remainingPlayerCountToJoin) -- 官方回调提供的剩余补人数量。
    if remainingCount ~= nil then
        self._PendingPlayerJoinCount = math.max(remainingCount, 0) -- 用官方剩余值同步在途申请数量。
    else
        local pendingPlayerJoinCount = tonumber(self._PendingPlayerJoinCount) or 0 -- 无剩余值时的本地在途数量。
        self._PendingPlayerJoinCount = math.max(pendingPlayerJoinCount - 1, 0)
        --[[ output log disabled ]]
    end

    self:SchedulePlayerJoinCheck(self._SupplementTeamID, "PlayerJoinSucceeded")
    --[[ output log disabled ]]

    --[[ output log disabled ]]
end

return UGCGameMode
