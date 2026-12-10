-- RankPrivacyHelper.lua - 排行榜匿名上榜（隐私设置）跨对局持久化
-- BUG4：玩家在排行榜模板里设置的匿名状态只存在于当次对局的 RankingList 全局 Actor 内，
-- 开启新对局后该 Actor 随 DS 重建，读取到的隐私配置回到默认值 0（关闭），
-- 实机表现为「设置匿名后退出重进，匿名状态被重置成关闭」。
-- 本模块把玩家选择落到玩家存档（UID 级），并在登录/进局后回填给全局 Actor，使设置跨对局保持。

local RankPrivacyHelper = {}

RankPrivacyHelper.ARCHIVE_KEY = "RankListPrivacyState" -- 存档字段名（0=非匿名上榜，1=匿名上榜）
RankPrivacyHelper.GAME_PART_NAME = "RankingListManager" -- 排行榜模板的 GamePart 名称
local RESTORE_RETRY_DELAY_SECONDS = 1 -- 全局 Actor 未就绪时的重试间隔秒数
local RESTORE_MAX_RETRY_COUNT = 8 -- 单轮登录最多重试回填的次数
local LocalStates = {} -- 进程内匿名状态缓存，键为玩家UID（客户端与DS各持有一份）

--- 容错调用：失败时返回默认值，不向外抛异常。
--- @param callback function 被保护的调用
--- @param defaultValue any 失败时的返回值
--- @return any 调用结果或默认值
local function TryCall(callback, defaultValue)
    local ok, result = pcall(callback)
    if ok then
        return result
    end
    return defaultValue
end

--- 归一化匿名状态：只有 0（非匿名）与 1（匿名）两个合法值，其余视为无效。
--- @param value any 待归一化的值
--- @return number|nil state 归一化后的状态，无效时返回 nil
local function NormalizeState(value)
    local num = tonumber(value)
    if num == nil then
        return nil
    end
    return num >= 1 and 1 or 0
end

--- 归一化玩家 UID，拒绝空值与 0。
--- @param value any 待归一化的 UID
--- @return number|nil uid 有效 UID，无效时返回 nil
local function NormalizeUID(value)
    local uid = tonumber(value)
    if uid and uid > 0 then
        return uid
    end
    return nil
end

--- 获取排行榜模板的全局 Actor，未加载或未就绪时返回 nil。
--- @return userdata|nil globalActor 排行榜全局 Actor
function RankPrivacyHelper.GetGlobalActor()
    local loaded = TryCall(function() -- GamePart 是否已加载
        return UGCGamePartSystem.IsGamePartLoaded(RankPrivacyHelper.GAME_PART_NAME)
    end, false)
    if loaded ~= true then
        return nil
    end
    local globalActor = TryCall(function() -- 排行榜全局 Actor
        return UGCGamePartSystem.GetGamePartGlobalActor(RankPrivacyHelper.GAME_PART_NAME)
    end, nil)
    if not globalActor then
        return nil
    end
    local valid = TryCall(function() -- 全局 Actor 是否仍有效
        return UE.IsValid(globalActor)
    end, true)
    if valid ~= true then
        ugcprint("【RankPrivacyHelper+GetGlobalActor】分支: 排行榜全局Actor已失效，本次按未就绪处理")
        return nil
    end
    return globalActor
end

--- 读取玩家控制器对应的 UID。
--- @param playerController userdata 玩家控制器
--- @return number|nil uid 玩家UID
function RankPrivacyHelper.GetUID(playerController)
    if not playerController then
        return nil
    end
    local uid = TryCall(function() -- 控制器对应的UID
        return UGCGameSystem.GetUIDByPlayerController(playerController)
    end, nil)
    uid = tonumber(uid)
    if uid and uid > 0 then
        return uid
    end
    return nil
end

--- 从全局 Actor 读取指定玩家的匿名状态（平台权威值）。
--- @param playerController userdata 玩家控制器
--- @return number|nil state 0=非匿名，1=匿名；未就绪或无效时返回 nil
function RankPrivacyHelper.ReadFromGlobalActor(playerController)
    local globalActor = RankPrivacyHelper.GetGlobalActor() -- 排行榜全局 Actor
    local uid = RankPrivacyHelper.GetUID(playerController) -- 玩家UID
    if not globalActor or not uid then
        ugcprint("【RankPrivacyHelper+ReadFromGlobalActor】分支: 全局Actor或UID未就绪，跳过读取, GlobalActor=" .. tostring(globalActor) .. ", UID=" .. tostring(uid))
        return nil
    end
    local rawState = TryCall(function() -- 平台返回的原始隐私配置
        return globalActor:GetRankListPrivacyByUID(uid)
    end, nil)
    local state = NormalizeState(rawState) -- 归一化后的隐私配置
    ugcprint("【RankPrivacyHelper+ReadFromGlobalActor】出口: UID=" .. tostring(uid) .. ", RawState=" .. tostring(rawState) .. ", State=" .. tostring(state))
    return state
end

--- 把匿名状态写回全局 Actor（仅服务端有意义，客户端写入不落库）。
--- @param playerController userdata 玩家控制器
--- @param state number 归一化后的匿名状态
--- @return boolean writeOk 是否完成写入调用
function RankPrivacyHelper.WriteToGlobalActor(playerController, state)
    local normalizedState = NormalizeState(state) -- 归一化后的匿名状态
    local globalActor = RankPrivacyHelper.GetGlobalActor() -- 排行榜全局 Actor
    local uid = RankPrivacyHelper.GetUID(playerController) -- 玩家UID
    if not globalActor or not uid or normalizedState == nil then
        ugcprint("【RankPrivacyHelper+WriteToGlobalActor】分支: 全局Actor、UID或状态无效，跳过写入, GlobalActor=" .. tostring(globalActor) .. ", UID=" .. tostring(uid) .. ", State=" .. tostring(normalizedState))
        return false
    end
    local writeOk, writeError = pcall(function() -- 写入调用是否成功及错误信息
        globalActor:SetRankListPrivacy(uid, normalizedState)
    end)
    ugcprint("【RankPrivacyHelper+WriteToGlobalActor】出口: WriteOk=" .. tostring(writeOk) .. ", WriteError=" .. tostring(writeError) .. ", UID=" .. tostring(uid) .. ", State=" .. tostring(normalizedState))
    return writeOk == true
end

--- 写入进程内匿名状态缓存（客户端用于 UI 展示，DS 侧作为玩家确认过的权威偏好）。
--- 背景：DS 侧 RankingListManager GamePart 在缺少 AreaID 时会丢弃匿名设置
--- （DS 日志「[RankingListManagerGamePart] Server_SetRankListPrivacy AreaID is Nil」），
--- 引擎值恒为 0，导致匿名弹窗重开显示关闭且跨局无法保留。
--- @param playerController userdata 玩家控制器
--- @param state number 归一化后的匿名状态
--- @return boolean ok 是否完成缓存写入
function RankPrivacyHelper.SetLocalState(playerController, state)
    local uid = RankPrivacyHelper.GetUID(playerController) -- 玩家UID
    local normalizedState = NormalizeState(state) -- 归一化后的匿名状态
    if not uid or normalizedState == nil then
        ugcprint("【RankPrivacyHelper+SetLocalState】分支: UID或状态无效，跳过缓存写入, UID=" .. tostring(uid) .. ", State=" .. tostring(state))
        return false
    end
    return RankPrivacyHelper.SetStateByUID(uid, normalizedState)
end

--- 按 UID 写入工程侧匿名状态，供服务端广播和客户端榜单渲染复用。
--- @param uid number|string 玩家 UID
--- @param state number 匿名状态（0=非匿名上榜，1=匿名上榜）
--- @return boolean ok 是否完成缓存写入
function RankPrivacyHelper.SetStateByUID(uid, state)
    local normalizedUID = NormalizeUID(uid) -- 归一化后的玩家 UID
    local normalizedState = NormalizeState(state) -- 归一化后的匿名状态
    if not normalizedUID or normalizedState == nil then
        ugcprint("【RankPrivacyHelper+SetStateByUID】分支: UID或状态无效，跳过缓存写入, UID=" .. tostring(uid) .. ", State=" .. tostring(state))
        return false
    end
    LocalStates[normalizedUID] = normalizedState -- 玩家确认过的匿名状态
    ugcprint("【RankPrivacyHelper+SetStateByUID】出口: UID=" .. tostring(normalizedUID) .. ", State=" .. tostring(normalizedState))
    return true
end

--- 读取进程内匿名状态缓存。
--- @param playerController userdata 玩家控制器
--- @return number|nil state 0=非匿名，1=匿名；无缓存时返回 nil
function RankPrivacyHelper.GetLocalState(playerController)
    local uid = RankPrivacyHelper.GetUID(playerController) -- 玩家UID
    if not uid then
        return nil
    end
    local state = LocalStates[uid] -- 缓存中的匿名状态
    ugcprint("【RankPrivacyHelper+GetLocalState】出口: UID=" .. tostring(uid) .. ", State=" .. tostring(state))
    return state
end

--- 按 UID 读取工程侧匿名状态，未同步时返回 nil。
--- @param uid number|string 玩家 UID
--- @return number|nil state 0=非匿名，1=匿名；无缓存时返回 nil
function RankPrivacyHelper.GetStateByUID(uid)
    local normalizedUID = NormalizeUID(uid) -- 归一化后的玩家 UID
    if not normalizedUID then
        ugcprint("【RankPrivacyHelper+GetStateByUID】分支: UID无效，返回nil, UID=" .. tostring(uid))
        return nil
    end
    local state = LocalStates[normalizedUID] -- 广播到本端的匿名状态
    ugcprint("【RankPrivacyHelper+GetStateByUID】出口: UID=" .. tostring(normalizedUID) .. ", State=" .. tostring(state))
    return state
end

--- 解析应当展示的匿名状态：玩家确认过的选择优先，其次才是引擎值。
--- @param playerController userdata 玩家控制器
--- @return number|nil state 0=非匿名，1=匿名；两者都不可用时返回 nil
function RankPrivacyHelper.ResolveDisplayState(playerController)
    local localState = RankPrivacyHelper.GetLocalState(playerController) -- 玩家确认过的选择
    if localState ~= nil then
        ugcprint("【RankPrivacyHelper+ResolveDisplayState】分支: 采用工程侧缓存状态, State=" .. tostring(localState))
        return localState
    end
    local engineState = RankPrivacyHelper.ReadFromGlobalActor(playerController) -- 引擎侧状态
    ugcprint("【RankPrivacyHelper+ResolveDisplayState】分支: 无工程侧记录，回退引擎侧状态, State=" .. tostring(engineState))
    return engineState
end

--- 把工程侧匿名状态同步给该玩家的客户端，供匿名设置弹窗展示。
--- @param playerController userdata 玩家控制器
--- @return boolean sent 是否完成下发
function RankPrivacyHelper.SyncToOwningClient(playerController)
    if not playerController then
        ugcprint("【RankPrivacyHelper+SyncToOwningClient】错误: 控制器为空，跳过同步")
        return false
    end
    local uid = RankPrivacyHelper.GetUID(playerController) -- 玩家UID
    local state = RankPrivacyHelper.GetLocalState(playerController) -- 待同步的匿名状态
    if not uid or state == nil then
        ugcprint("【RankPrivacyHelper+SyncToOwningClient】分支: UID或状态无效，跳过同步, UID=" .. tostring(uid) .. ", State=" .. tostring(state))
        return false
    end
    local sent, sendError = RankPrivacyHelper.SyncStateToClient(playerController, uid, state)
    ugcprint("【RankPrivacyHelper+SyncToOwningClient】出口: Sent=" .. tostring(sent) .. ", SendError=" .. tostring(sendError) .. ", UID=" .. tostring(uid) .. ", State=" .. tostring(state))
    return sent == true
end

--- 向指定客户端发送一个玩家的匿名状态。
--- @param targetController userdata 目标客户端对应的服务端控制器
--- @param uid number 玩家 UID
--- @param state number 匿名状态
--- @return boolean sent 是否完成发送调用
function RankPrivacyHelper.SyncStateToClient(targetController, uid, state)
    if not targetController or not NormalizeUID(uid) or NormalizeState(state) == nil then
        ugcprint("【RankPrivacyHelper+SyncStateToClient】错误: 目标控制器、UID或状态无效, Controller=" .. tostring(targetController) .. ", UID=" .. tostring(uid) .. ", State=" .. tostring(state))
        return false, "参数无效"
    end
    local sent, sendError = pcall(function() -- 下发调用是否成功及错误信息
        UnrealNetwork.CallUnrealRPC(targetController, targetController, "FWDRPC_Call", "ClientSyncRankPrivacyState", NormalizeUID(uid), NormalizeState(state))
    end)
    ugcprint("【RankPrivacyHelper+SyncStateToClient】出口: Sent=" .. tostring(sent) .. ", SendError=" .. tostring(sendError) .. ", UID=" .. tostring(uid) .. ", State=" .. tostring(state))
    return sent, sendError
end

--- 把一个玩家的匿名状态广播给当前对局所有客户端。
--- @param playerController userdata 已确认匿名状态的服务端控制器
--- @return boolean sent 是否至少完成一次发送调用
function RankPrivacyHelper.SyncToAllClients(playerController)
    local uid = RankPrivacyHelper.GetUID(playerController) -- 当前玩家 UID
    local state = RankPrivacyHelper.GetLocalState(playerController) -- 当前玩家匿名状态
    local allControllers = UGCGameSystem.GetAllPlayerController() or {} -- 当前对局全部服务端控制器
    local sentCount = 0 -- 已完成发送调用的客户端数量
    for _, targetController in pairs(allControllers) do
        local sent = RankPrivacyHelper.SyncStateToClient(targetController, uid, state)
        if sent == true then
            sentCount = sentCount + 1
        end
    end
    ugcprint("【RankPrivacyHelper+SyncToAllClients】出口: UID=" .. tostring(uid) .. ", State=" .. tostring(state) .. ", SentCount=" .. tostring(sentCount))
    return sentCount > 0
end

--- 把服务端已知的全部匿名状态同步给新加入的客户端。
--- @param targetController userdata 新加入玩家的服务端控制器
--- @return boolean sent 是否至少完成一次发送调用
function RankPrivacyHelper.SyncAllStatesToClient(targetController)
    if not targetController then
        ugcprint("【RankPrivacyHelper+SyncAllStatesToClient】错误: 目标控制器为空，跳过同步")
        return false
    end
    local sentCount = 0 -- 已完成发送调用的状态数量
    for uid, state in pairs(LocalStates) do
        local sent = RankPrivacyHelper.SyncStateToClient(targetController, uid, state)
        if sent == true then
            sentCount = sentCount + 1
        end
    end
    ugcprint("【RankPrivacyHelper+SyncAllStatesToClient】出口: Controller=" .. tostring(targetController) .. ", SentCount=" .. tostring(sentCount))
    return sentCount > 0
end

--- 存档侧：把当前对局内玩家实际生效的匿名状态写入待保存的玩家存档表。
--- 在统一最终存档流程内调用，保证玩家主动修改的选择能跨对局保留。
--- @param playerData table 待保存的玩家存档表
--- @param playerController userdata 玩家控制器
--- @return boolean captured 是否成功把有效状态写入存档表
function RankPrivacyHelper.CaptureIntoArchive(playerData, playerController)
    if type(playerData) ~= "table" then
        ugcprint("【RankPrivacyHelper+CaptureIntoArchive】错误: 待保存存档表无效，跳过匿名状态落库")
        return false
    end
    local state = RankPrivacyHelper.ResolveDisplayState(playerController) -- 玩家确认过的选择优先，其次读引擎值
    if state == nil then
        ugcprint("【RankPrivacyHelper+CaptureIntoArchive】分支: 未能读到有效匿名状态，保留存档既有值, Key=" .. tostring(RankPrivacyHelper.ARCHIVE_KEY))
        return false
    end
    playerData[RankPrivacyHelper.ARCHIVE_KEY] = state -- 写入存档字段
    ugcprint("【RankPrivacyHelper+CaptureIntoArchive】出口: Key=" .. tostring(RankPrivacyHelper.ARCHIVE_KEY) .. ", State=" .. tostring(state))
    return true
end

--- 存档侧：读取存档中保存的匿名状态。
--- @param playerData table|nil 玩家存档表
--- @return number|nil state 0=非匿名，1=匿名；无有效记录时返回 nil
function RankPrivacyHelper.ReadArchiveState(playerData)
    if type(playerData) ~= "table" then
        return nil
    end
    local state = NormalizeState(playerData[RankPrivacyHelper.ARCHIVE_KEY]) -- 存档中的匿名状态
    ugcprint("【RankPrivacyHelper+ReadArchiveState】出口: Key=" .. tostring(RankPrivacyHelper.ARCHIVE_KEY) .. ", State=" .. tostring(state))
    return state
end

--- 登录侧：把存档中的匿名状态回填给全局 Actor；全局 Actor 未就绪时按固定间隔重试。
--- @param playerController userdata 玩家控制器
--- @param retryCount number|nil 当前已重试次数
--- @return boolean restored 本轮是否已完成回填
function RankPrivacyHelper.RestoreToGlobalActor(playerController, retryCount)
    local currentRetry = tonumber(retryCount) or 0 -- 当前已重试次数
    local uid = RankPrivacyHelper.GetUID(playerController) -- 玩家UID
    if not playerController or not uid then
        ugcprint("【RankPrivacyHelper+RestoreToGlobalActor】错误: 控制器或UID无效，无法回填匿名状态, Controller=" .. tostring(playerController) .. ", UID=" .. tostring(uid))
        return false
    end
    if playerController._RankPrivacyRestored == true then
        ugcprint("【RankPrivacyHelper+RestoreToGlobalActor】分支: 本轮登录已完成匿名状态回填，跳过, UID=" .. tostring(uid))
        return true
    end

    local globalActor = RankPrivacyHelper.GetGlobalActor() -- 排行榜全局 Actor
    if not globalActor then
        if currentRetry >= RESTORE_MAX_RETRY_COUNT then
            ugcprint("【RankPrivacyHelper+RestoreToGlobalActor】错误: 等待排行榜全局Actor就绪超过最大次数，本轮放弃回填, UID=" .. tostring(uid) .. ", RetryCount=" .. tostring(currentRetry))
            return false
        end
        ugcprint("【RankPrivacyHelper+RestoreToGlobalActor】分支: 全局Actor未就绪，安排延迟重试, UID=" .. tostring(uid) .. ", RetryCount=" .. tostring(currentRetry))
        TryCall(function() -- 延迟重试定时器
            return UGCGameSystem.SetTimer(playerController, function()
                RankPrivacyHelper.RestoreToGlobalActor(playerController, currentRetry + 1)
            end, RESTORE_RETRY_DELAY_SECONDS, false)
        end, nil)
        return false
    end

    local ControllerExitGame = nil -- 可信读档模块，懒加载避免循环依赖
    local controllerModuleOk, controllerModule = pcall(require, "Script.gamemode.ControllerExitGame")
    if controllerModuleOk and type(controllerModule) == "table" then
        ControllerExitGame = controllerModule
    end
    if not ControllerExitGame then
        ugcprint("【RankPrivacyHelper+RestoreToGlobalActor】错误: 可信读档模块不可用，跳过匿名状态回填, UID=" .. tostring(uid))
        return false
    end
    local playerData, readCode = ControllerExitGame.ReadTrustedPlayerArchive(playerController, "RankPrivacyRestore", { UID = uid })
    if readCode ~= "TrustedArchive" then
        -- 已知旧档坏读、未知空引导、异常与结构损坏都不得把“无记录”当恢复完成。
        ugcprint("【RankPrivacyHelper+RestoreToGlobalActor】分支: 存档读取不可信，保持未恢复状态, UID=" .. tostring(uid) .. ", ReadCode=" .. tostring(readCode))
        return false
    end
    local archivedState = RankPrivacyHelper.ReadArchiveState(playerData) -- 存档中的匿名状态
    if archivedState == nil then
        ugcprint("【RankPrivacyHelper+RestoreToGlobalActor】分支: 存档无匿名状态记录，保持平台默认值, UID=" .. tostring(uid))
        playerController._RankPrivacyRestored = true
        RankPrivacyHelper.SyncAllStatesToClient(playerController) -- 新客户端仍需收到当前对局已有玩家状态
        return false
    end
    RankPrivacyHelper.SetLocalState(playerController, archivedState) -- 把玩家确认过的选择写入工程侧缓存
    RankPrivacyHelper.SyncToOwningClient(playerController) -- 同步给该玩家客户端，避免 UI 读到被丢弃的引擎值
    local writeOk = RankPrivacyHelper.WriteToGlobalActor(playerController, archivedState) -- 回填结果
    if writeOk then
        playerController._RankPrivacyRestored = true -- 本轮登录已完成回填
    else
        ugcprint("【RankPrivacyHelper+RestoreToGlobalActor】错误: 匿名状态回填写入失败, UID=" .. tostring(uid) .. ", State=" .. tostring(archivedState))
    end
    RankPrivacyHelper.SyncAllStatesToClient(playerController) -- 新客户端需要拿到当前对局已有玩家状态
    ugcprint("【RankPrivacyHelper+RestoreToGlobalActor】出口: WriteOk=" .. tostring(writeOk) .. ", UID=" .. tostring(uid) .. ", State=" .. tostring(archivedState) .. ", RetryCount=" .. tostring(currentRetry))
    return writeOk
end

return RankPrivacyHelper
