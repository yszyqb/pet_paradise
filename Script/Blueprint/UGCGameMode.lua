---@class UGCGameMode_C:BP_UGCGameBase_C
--Edit Below--
local UGCGameMode = {} -- 游戏模式模块表。

local TARGET_PLAYER_COUNT = 4 -- 局内目标玩家人数。
local PLAYER_JOIN_DELAY_SECONDS = 5 -- 玩家事件后等待人数稳定的秒数。

--- 获取当前服务端在线玩家数量。
--- @param self UGCGameMode 游戏模式实例。
--- @return number|nil currentPlayerCount 当前在线玩家数量，读取失败时返回 nil。
local function GetCurrentPlayerCount(self)
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否拥有服务端权限。
    ugcprint(string.format("【UGCGameMode+GetCurrentPlayerCount】入口: self=%s HasAuthority=%s", tostring(self), tostring(hasAuthority)))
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
    ugcprint("【UGCGameMode+GetCurrentPlayerCount】数据: CurrentPlayerCount=" .. tostring(currentPlayerCount))
    ugcprint("【UGCGameMode+GetCurrentPlayerCount】出口: 成功")
    return currentPlayerCount
end

--- 延迟安排一次人数检查，等待玩家控制器完成销毁或创建。
--- @param self UGCGameMode 游戏模式实例。
--- @param teamID number|nil 需要补人的玩法内队伍ID。
--- @param reason string 触发检查的原因。
--- @return nil 无返回值。
function UGCGameMode:SchedulePlayerJoinCheck(teamID, reason)
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否拥有服务端权限。
    ugcprint(string.format("【UGCGameMode+SchedulePlayerJoinCheck】入口: self=%s HasAuthority=%s TeamID=%s Reason=%s",
        tostring(self), tostring(hasAuthority), tostring(teamID), tostring(reason)))
    if not hasAuthority then
        ugcprint("【UGCGameMode+SchedulePlayerJoinCheck】错误: 当前不是服务端，跳过补人检查安排")
        ugcprint("【UGCGameMode+SchedulePlayerJoinCheck】出口: 失败-端侧不正确")
        return
    end

    if teamID ~= nil then
        self._SupplementTeamID = teamID -- 最近一次有效的补人队伍ID。
    end
    if self._PlayerJoinCheckScheduled then
        ugcprint("【UGCGameMode+SchedulePlayerJoinCheck】分支: 已存在待执行检查，合并本次事件")
        ugcprint("【UGCGameMode+SchedulePlayerJoinCheck】出口: 成功-无需重复安排")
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

    ugcprint("【UGCGameMode+SchedulePlayerJoinCheck】数据: DelaySeconds=" .. tostring(PLAYER_JOIN_DELAY_SECONDS))
    ugcprint("【UGCGameMode+SchedulePlayerJoinCheck】出口: 成功")
end

--- 根据当前人数和已申请人数补足至目标人数。
--- @param self UGCGameMode 游戏模式实例。
--- @return nil 无返回值。
function UGCGameMode:EnsurePlayerJoinCapacity()
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否拥有服务端权限。
    ugcprint(string.format("【UGCGameMode+EnsurePlayerJoinCapacity】入口: self=%s HasAuthority=%s Pending=%s TeamID=%s",
        tostring(self), tostring(hasAuthority), tostring(self and self._PendingPlayerJoinCount), tostring(self and self._SupplementTeamID)))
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
                ugcprint(string.format("【UGCGameMode+EnsurePlayerJoinCapacity】分支: 当前人数已达目标，已清理残留申请 Current=%d PendingBefore=%d Target=%d",
                    currentPlayerCount, pendingPlayerJoinCount, TARGET_PLAYER_COUNT))
            else
                ugcprint("【UGCGameMode+EnsurePlayerJoinCapacity】错误: StopPlayerJoin调用失败, Error=" .. tostring(stopError))
            end
        else
            ugcprint(string.format("【UGCGameMode+EnsurePlayerJoinCapacity】分支: 当前人数已达目标 Current=%d Target=%d",
                currentPlayerCount, TARGET_PLAYER_COUNT))
        end
        ugcprint("【UGCGameMode+EnsurePlayerJoinCapacity】出口: 成功-无需补人")
        return
    end

    local requiredPlayerJoinCount = TARGET_PLAYER_COUNT - currentPlayerCount - pendingPlayerJoinCount -- 扣除在途申请后的实际缺口。
    ugcprint(string.format("【UGCGameMode+EnsurePlayerJoinCapacity】数据: Current=%d Pending=%d Required=%d Target=%d",
        currentPlayerCount, pendingPlayerJoinCount, requiredPlayerJoinCount, TARGET_PLAYER_COUNT))
    if requiredPlayerJoinCount <= 0 then
        ugcprint("【UGCGameMode+EnsurePlayerJoinCapacity】分支: 在途补人申请已覆盖当前缺口，不重复申请")
        ugcprint("【UGCGameMode+EnsurePlayerJoinCapacity】出口: 成功-已有补人申请")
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
    ugcprint(string.format("【UGCGameMode+EnsurePlayerJoinCapacity】分支: 已提交补人申请 TeamID=%d Count=%d PendingAfter=%d",
        teamID, requiredPlayerJoinCount, self._PendingPlayerJoinCount))
    ugcprint("【UGCGameMode+EnsurePlayerJoinCapacity】出口: 成功-补人申请已提交")
end

--- 初始化局内补人功能和玩家事件监听。
--- @param self UGCGameMode 游戏模式实例。
--- @return nil 无返回值。
function UGCGameMode:ReceiveBeginPlay()
    local hasAuthority = self and self:HasAuthority() or false -- 当前游戏模式是否拥有服务端权限。
    ugcprint(string.format("【UGCGameMode+ReceiveBeginPlay】入口: self=%s HasAuthority=%s Target=%d",
        tostring(self), tostring(hasAuthority), TARGET_PLAYER_COUNT))
    if not hasAuthority then
        ugcprint("【UGCGameMode+ReceiveBeginPlay】错误: 当前不是服务端，跳过局内补人初始化")
        ugcprint("【UGCGameMode+ReceiveBeginPlay】出口: 失败-端侧不正确")
        return
    end

    local openOk, openError = pcall(function() -- 开启局内补人功能的调用结果。
        UGCGameSystem.OpenPlayerJoin()
    end)
    if openOk then
        ugcprint("【UGCGameMode+ReceiveBeginPlay】分支: OpenPlayerJoin调用成功")
    else
        ugcprint("【UGCGameMode+ReceiveBeginPlay】错误: OpenPlayerJoin调用失败, Error=" .. tostring(openError))
    end

    UGCGenericMessageSystem.ListenGlobalMessage(self, UGCGenericMessageSystem.Messages.UGC.Player.PlayerEnter, self,
        self.OnPlayerEnter)
    UGCGenericMessageSystem.ListenGlobalMessage(self, UGCGenericMessageSystem.Messages.UGC.Player.PlayerExit, self,
        self.OnPlayerExit)
    UGCGameSystem.ApplyPlayerJoinSucceededDelegate:Add(self.OnPlayerJoinSucceeded, self)
    ugcprint("【UGCGameMode+ReceiveBeginPlay】分支: 已绑定PlayerEnter、PlayerExit和补人成功回调")
    ugcprint("【UGCGameMode+ReceiveBeginPlay】出口: 成功")
end

--- 玩家进入后记录队伍并安排人数检查。
--- @param self UGCGameMode 游戏模式实例。
--- @param playerKey number 进入游戏的玩家PlayerKey。
--- @return nil 无返回值。
function UGCGameMode:OnPlayerEnter(playerKey)
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否拥有服务端权限。
    ugcprint(string.format("【UGCGameMode+OnPlayerEnter】入口: self=%s HasAuthority=%s PlayerKey=%s",
        tostring(self), tostring(hasAuthority), tostring(playerKey)))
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
    ugcprint("【UGCGameMode+OnPlayerEnter】数据: TeamID=" .. tostring(teamID))
    self:SchedulePlayerJoinCheck(teamID, "PlayerEnter")
    ugcprint("【UGCGameMode+OnPlayerEnter】出口: 成功")
end

--- 玩家退出后延迟检查人数并补足缺口。
--- @param self UGCGameMode 游戏模式实例。
--- @param playerKey number 退出游戏的玩家PlayerKey。
--- @return nil 无返回值。
function UGCGameMode:OnPlayerExit(playerKey)
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否拥有服务端权限。
    ugcprint(string.format("【UGCGameMode+OnPlayerExit】入口: self=%s HasAuthority=%s PlayerKey=%s",
        tostring(self), tostring(hasAuthority), tostring(playerKey)))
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
        ugcprint("【UGCGameMode+OnPlayerExit】分支: 使用缓存TeamID, TeamID=" .. tostring(teamID))
    end

    ugcprint("【UGCGameMode+OnPlayerExit】数据: TeamID=" .. tostring(teamID))
    self:SchedulePlayerJoinCheck(teamID, "PlayerExit")
    ugcprint("【UGCGameMode+OnPlayerExit】出口: 成功")
end

--- 处理一次补人成功回调并同步在途申请数量。
--- @param self UGCGameMode 游戏模式实例。
--- @param uid number 补入玩家UID。
--- @param remainingPlayerCountToJoin number 补人申请剩余数量。
--- @return nil 无返回值。
function UGCGameMode:OnPlayerJoinSucceeded(uid, remainingPlayerCountToJoin)
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否拥有服务端权限。
    ugcprint(string.format("【UGCGameMode+OnPlayerJoinSucceeded】入口: self=%s HasAuthority=%s UID=%s Remaining=%s",
        tostring(self), tostring(hasAuthority), tostring(uid), tostring(remainingPlayerCountToJoin)))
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
        ugcprint("【UGCGameMode+OnPlayerJoinSucceeded】分支: Remaining无效，按成功回调递减本地在途数量")
    end

    self:SchedulePlayerJoinCheck(self._SupplementTeamID, "PlayerJoinSucceeded")
    ugcprint(string.format("【UGCGameMode+OnPlayerJoinSucceeded】数据: UID=%s PendingAfter=%s",
        tostring(uid), tostring(self._PendingPlayerJoinCount)))
    ugcprint("【UGCGameMode+OnPlayerJoinSucceeded】出口: 成功")
end

return UGCGameMode
