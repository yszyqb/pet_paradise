-- GameSessionTestService.lua
-- GM 测试：验证 DS 剩余时间收尾与客户端断连链路。

local GameSessionTestService = {}

local TEST_REMAINING_SECONDS = 60 -- 模拟 DS 关闭前剩余秒数

--- 服务端：模拟剩余时间进入 60 秒，复用正式关服收尾链路。
--- @param self table GM 对象
--- @param param string|nil 未使用参数
--- @param PC UGCPlayerController_C 调用 GM 的玩家控制器
--- @return nil 无返回值
function GameSessionTestService.S_TestKickPlayersAtOneMinute(self, param, PC)
    ugcprint("【GameSessionTestService+S_TestKickPlayersAtOneMinute】入口: PC=" .. tostring(PC) .. ", Param=" .. tostring(param))
    if not UGCGameSystem.IsServer() then
        ugcprint("【GameSessionTestService+S_TestKickPlayersAtOneMinute】错误: 当前端不是服务端，拒绝执行")
        ugcprint("【GameSessionTestService+S_TestKickPlayersAtOneMinute】出口: 执行失败")
        return nil
    end

    local gameState = UGCGameSystem.GetGameState() -- 当前 GameState 实例
    if not gameState then
        ugcprint("【GameSessionTestService+S_TestKickPlayersAtOneMinute】错误: GameState 为空，无法触发收尾")
        ugcprint("【GameSessionTestService+S_TestKickPlayersAtOneMinute】出口: 执行失败")
        return nil
    end

    if gameState._dsCloseHandled == true then
        ugcprint("【GameSessionTestService+S_TestKickPlayersAtOneMinute】分支: 本局已完成收尾，跳过重复触发")
        ugcprint("【GameSessionTestService+S_TestKickPlayersAtOneMinute】出口: 无需重复执行")
        return nil
    end

    local eventData = { DSRemainingTime = TEST_REMAINING_SECONDS } -- 模拟本次官方 DSCloseNotify 事件载荷（唯一 key: DSRemainingTime）
    local callOk, closeResult = pcall(gameState.HandleDSCloseNotify, gameState, eventData, true) -- 正式收尾链路调用保护结果与是否完成
    if callOk then
        ugcprint("【GameSessionTestService+S_TestKickPlayersAtOneMinute】出口: 已通过本次事件入口模拟60秒收尾链路, FromEvent=true, RemainingSeconds=" .. tostring(TEST_REMAINING_SECONDS) .. ", CloseResult=" .. tostring(closeResult))
    else
        ugcprint("【GameSessionTestService+S_TestKickPlayersAtOneMinute】错误: 触发60秒收尾链路失败, Error=" .. tostring(closeResult))
        ugcprint("【GameSessionTestService+S_TestKickPlayersAtOneMinute】出口: 执行失败")
    end
    return nil
end

--- 服务端：直接调用 GameOver，验证官方强制退出 DS 行为。
--- @param self table GM 对象
--- @param param string|nil 未使用参数
--- @param PC UGCPlayerController_C 调用 GM 的玩家控制器
--- @return nil 无返回值
function GameSessionTestService.S_TestGameOverImmediately(self, param, PC)
    ugcprint("【GameSessionTestService+S_TestGameOverImmediately】入口: PC=" .. tostring(PC) .. ", Param=" .. tostring(param))
    if not UGCGameSystem.IsServer() then
        ugcprint("【GameSessionTestService+S_TestGameOverImmediately】错误: 当前端不是服务端，拒绝执行")
        ugcprint("【GameSessionTestService+S_TestGameOverImmediately】出口: 执行失败")
        return nil
    end

    local ok, err = pcall(function() -- 服务端 GameOver 调用保护结果及错误信息
        UGCGameSystem.GameOver()
    end)
    if ok then
        ugcprint("【GameSessionTestService+S_TestGameOverImmediately】出口: GameOver 已调用，预期服务端执行结算并踢出 DS")
    else
        ugcprint("【GameSessionTestService+S_TestGameOverImmediately】错误: GameOver 调用失败, Error=" .. tostring(err))
        ugcprint("【GameSessionTestService+S_TestGameOverImmediately】出口: 执行失败")
    end
    return nil
end

--- 客户端：仅断开当前客户端长连接，用于验证 DisconnectClient 是否能在实机生效。
--- @param self table GM 对象
--- @param param string|nil 未使用参数
--- @param PC UGCPlayerController_C 调用 GM 的玩家控制器
--- @return nil 无返回值
function GameSessionTestService.C_TestDisconnectCurrentClient(self, param, PC)
    ugcprint("【GameSessionTestService+C_TestDisconnectCurrentClient】入口: PC=" .. tostring(PC) .. ", Param=" .. tostring(param))
    local hasAuthority = PC and PC.HasAuthority and PC:HasAuthority() or false -- 当前控制器是否具有服务端权限
    if hasAuthority then
        ugcprint("【GameSessionTestService+C_TestDisconnectCurrentClient】错误: 当前端是服务端，拒绝执行客户端断连")
        ugcprint("【GameSessionTestService+C_TestDisconnectCurrentClient】出口: 执行失败")
        return nil
    end

    local ok, err = pcall(function() -- 客户端断连调用保护结果及错误信息
        UGCGameSystem.DisconnectClient()
    end)
    if ok then
        ugcprint("【GameSessionTestService+C_TestDisconnectCurrentClient】出口: DisconnectClient 已调用")
    else
        ugcprint("【GameSessionTestService+C_TestDisconnectCurrentClient】错误: DisconnectClient 调用失败, Error=" .. tostring(err))
        ugcprint("【GameSessionTestService+C_TestDisconnectCurrentClient】出口: 执行失败")
    end
    return nil
end

--- 客户端：断开长连接并主动返回大厅，验证客户端能否真正结束当前对局。
--- @param self table GM 对象
--- @param param string|nil 未使用参数
--- @param PC UGCPlayerController_C 调用 GM 的玩家控制器
--- @return nil 无返回值
function GameSessionTestService.C_TestReturnToLobby(self, param, PC)
    ugcprint("【GameSessionTestService+C_TestReturnToLobby】入口: PC=" .. tostring(PC) .. ", Param=" .. tostring(param))
    local hasAuthority = PC and PC.HasAuthority and PC:HasAuthority() or false -- 当前控制器是否具有服务端权限
    if hasAuthority then
        ugcprint("【GameSessionTestService+C_TestReturnToLobby】错误: 当前端是服务端，拒绝执行客户端返回大厅")
        ugcprint("【GameSessionTestService+C_TestReturnToLobby】出口: 执行失败")
        return nil
    end

    local disconnectOk, disconnectError = pcall(function() -- 客户端断连长连接保护结果及错误信息
        UGCGameSystem.DisconnectClient()
    end)
    if disconnectOk then
        ugcprint("【GameSessionTestService+C_TestReturnToLobby】分支: DisconnectClient 已调用")
    else
        ugcprint("【GameSessionTestService+C_TestReturnToLobby】错误: DisconnectClient 调用失败, Error=" .. tostring(disconnectError))
    end

    local lobbyOk, lobbyError = pcall(function() -- 客户端主动返回大厅保护结果及错误信息
        UGCGameSystem.ReturnToLobby()
    end)
    if lobbyOk then
        ugcprint("【GameSessionTestService+C_TestReturnToLobby】出口: ReturnToLobby 已调用")
    else
        ugcprint("【GameSessionTestService+C_TestReturnToLobby】错误: ReturnToLobby 调用失败, Error=" .. tostring(lobbyError))
        ugcprint("【GameSessionTestService+C_TestReturnToLobby】出口: 执行失败")
    end
    return nil
end

--- 客户端：仅调用 ReturnToLobby，验证平台返厅流程本身是否可用。
--- @param self table GM 对象
--- @param param string|nil 未使用参数
--- @param PC UGCPlayerController_C 调用 GM 的玩家控制器
--- @return nil 无返回值
function GameSessionTestService.C_TestReturnToLobbyOnly(self, param, PC)
    ugcprint("【GameSessionTestService+C_TestReturnToLobbyOnly】入口: PC=" .. tostring(PC) .. ", Param=" .. tostring(param))
    local hasAuthority = PC and PC.HasAuthority and PC:HasAuthority() or false -- 当前控制器是否具有服务端权限
    if hasAuthority then
        ugcprint("【GameSessionTestService+C_TestReturnToLobbyOnly】错误: 当前端是服务端，拒绝执行客户端返回大厅")
        ugcprint("【GameSessionTestService+C_TestReturnToLobbyOnly】出口: 执行失败")
        return nil
    end

    local lobbyOk, lobbyError = pcall(function() -- 客户端主动返回大厅保护结果及错误信息
        UGCGameSystem.ReturnToLobby()
    end)
    if lobbyOk then
        ugcprint("【GameSessionTestService+C_TestReturnToLobbyOnly】出口: ReturnToLobby 已调用")
    else
        ugcprint("【GameSessionTestService+C_TestReturnToLobbyOnly】错误: ReturnToLobby 调用失败, Error=" .. tostring(lobbyError))
        ugcprint("【GameSessionTestService+C_TestReturnToLobbyOnly】出口: 执行失败")
    end
    return nil
end

return GameSessionTestService
