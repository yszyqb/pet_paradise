---@class UGCGameState_C:BP_UGCGameState_C
--Edit Below--
UGCGameSystem.UGCRequire('Script.Common.ue_enum_custom')
local UGCEventSystem = require("Script.Common.Utils.UGCEventSystem")
local RankExclusiveTitle = require("Script.Common.Utils.RankExclusiveTitle")
local UIUtils = require('Script.Common.UI.UIUtils')
local ControllerExitGame = require("Script.gamemode.ControllerExitGame") -- 统一最终存档与服务端在线控制器注册模块

local UGCGameState = {}

local function GetGlobalActor()
    if UGCGamePartSystem.IsGamePartLoaded("RankingListManager") then
        return UGCGamePartSystem.GetGamePartGlobalActor("RankingListManager")
    end
    return nil
end

local function GetCurrentDateInfo()
    -- 从时间戳通过数学公式计算UTC年/月/日（不依赖 os.date 或蓝图API）
    local nowTimeStamp = TimeUtils.GetCurrentTimeSec()
    local z = math.floor(nowTimeStamp / 86400) + 719468  -- 从0000-03-01起的天数
    local era = math.floor(z / 146097)
    local doe = z - era * 146097  -- 纪元内天数 [0, 146096]
    local yoe = math.floor((doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365)
    local y = yoe + era * 400
    local doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100))  -- 年内天数 [0, 365]
    local mp = math.floor((5 * doy + 2) / 153)  -- 月偏移 [0, 11]
    local day = doy - math.floor((153 * mp + 2) / 5) + 1  -- 日 [1, 31]
    local month = mp + (mp < 10 and 3 or -9)  -- 月 [1, 12]
    local year = y + (month <= 2 and 1 or 0)  -- 年
    local dateInfo = { year = year, month = month, day = day }
    local dateStr = string.format("%04d-%02d-%02d", year, month, day)
    return dateInfo, dateStr
end

local function stopRankRegisterTimer(self)
    if self and self._rankRegisterTimer then
        UGCGameSystem.ClearTimer(self, self._rankRegisterTimer)
        self._rankRegisterTimer = nil
    end
end

--- 服务端读取 DS 剩余时间，并通过 FWDRPC 同步到所有在线客户端。
---@param self UGCGameState_C GameState 实例。
---@param remainingSecondsOverride number|nil DS 关闭通知携带的剩余秒数，可覆盖接口读取值。
---@return nil 无返回值。
function UGCGameState:BroadcastServerRemainingTime(remainingSecondsOverride)
    local hasAuthority = self:HasAuthority() -- 当前 GameState 是否具有服务端权限。
    -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", Override=" .. tostring(remainingSecondsOverride))
    if not hasAuthority then
        -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】错误: 客户端不得直接读取 DS 剩余时间")
        -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】出口: 异常端结束")
        return nil
    end

    local readOk = true -- 当前剩余时间读取是否成功。
    local remainingRaw = remainingSecondsOverride -- 优先使用 DS 关闭通知携带的剩余时间。
    if remainingRaw == nil then
        readOk, remainingRaw = pcall(function() -- 保护服务端 DS 剩余时间接口调用。
            return UGCGameSystem.GetDSRemainingTime()
        end)
    else
        -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】分支: 使用 DS 关闭通知携带的剩余时间")
    end
    -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】数据: readOk=" .. tostring(readOk) .. ", RemainingRaw=" .. tostring(remainingRaw))
    if not readOk then
        -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】错误: 获取 DS 剩余时间失败, Error=" .. tostring(remainingRaw))
        -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】出口: 本次不发送同步")
        return nil
    end

    local remainingSeconds = tonumber(remainingRaw) -- 转换为可发送的剩余秒数。
    if not remainingSeconds then
        -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】错误: DS 剩余时间不是有效数字")
        -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】出口: 本次不发送同步")
        return nil
    end
    remainingSeconds = math.max(math.floor(remainingSeconds), 0) -- 防止服务端发送负数。

    local connectedControllers = ControllerExitGame.GetConnectedControllersSnapshot() -- 获取在线控制器快照。
    -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】关键数据: RemainingSeconds=" .. tostring(remainingSeconds) .. ", ControllerCount=" .. tostring(#connectedControllers))
    if remainingSeconds <= 0 and not self._dsCloseHandled and not self._dsCloseHandling then
        ugcprint("【UGCGameState+BroadcastServerRemainingTime】分支: 服务器剩余时间已到，立即进入最终结算退出流程")
        self:HandleDSCloseNotify(0)
        return nil
    end
    for controllerIndex, controller in ipairs(connectedControllers) do
        local controllerValid = controller and UGCObjectUtility.IsObjectValid(controller) or false -- 当前控制器是否有效。
        -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】分支: controllerIndex=" .. tostring(controllerIndex) .. ", ControllerValid=" .. tostring(controllerValid))
        if controllerValid then
            local sendOk, sendError = pcall(function() -- 保护服务端到客户端 RPC 发送。
                UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientUpdateServerRemainingTime", remainingSeconds)
            end)
            if sendOk then
                -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】分支: 已发送客户端剩余时间同步, controllerIndex=" .. tostring(controllerIndex))
            else
                -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】错误: 客户端剩余时间同步发送失败, controllerIndex=" .. tostring(controllerIndex) .. ", Error=" .. tostring(sendError))
            end
        else
            -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】分支: 控制器无效，跳过同步, controllerIndex=" .. tostring(controllerIndex))
        end
    end
    -- ugcprint("【UGCGameState+BroadcastServerRemainingTime】出口: 本次服务端剩余时间同步完成")
    return nil
end

--- 处理 DS 关闭前通知：服务端先保存全部在线玩家，再通知客户端断开并结束游戏。
--- @param remainingTimeData table|number|nil DS 关闭通知数据，官方事件通常传入包含 DSRemainingTime 的表
--- @return boolean 是否完成全部保存并调用 GameOver
function UGCGameState:HandleDSCloseNotify(remainingTimeData)
    ugcprint("【UGCGameState+HandleDSCloseNotify】=== 开始[处理DS关闭前最终存档] ===")
    local hasAuthority = self:HasAuthority() -- 当前 GameState 是否具有服务端权限
    local remainingSeconds = nil -- DS 距离关闭的剩余秒数
    ugcprint("【UGCGameState+HandleDSCloseNotify】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", remainingTimeData=" .. tostring(remainingTimeData) .. ", handling=" .. tostring(self._dsCloseHandling) .. ", handled=" .. tostring(self._dsCloseHandled))
    if hasAuthority then
        ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 服务端开始解析DS剩余时间")
        if type(remainingTimeData) == "table" then
            remainingSeconds = remainingTimeData.DSRemainingTime
            ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 从事件数据表读取DSRemainingTime")
        elseif type(remainingTimeData) == "number" then
            remainingSeconds = remainingTimeData
            ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 兼容直接传入数值的事件数据")
        else
            ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 事件数据未提供可识别剩余时间")
        end
        if remainingSeconds == nil then
            local readRemainingOk, remainingOrError = pcall(function() -- 读取 DS 当前剩余时间的保护结果和值或错误
                return UGCGameSystem.GetDSRemainingTime()
            end)
            if readRemainingOk then
                remainingSeconds = remainingOrError
                ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 已通过GetDSRemainingTime补充剩余时间")
            else
                ugcprint("【UGCGameState+HandleDSCloseNotify】错误: " .. tostring(remainingOrError))
            end
        else
            ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 使用事件携带的剩余时间")
        end
        if remainingSeconds ~= nil and tonumber(remainingSeconds) and tonumber(remainingSeconds) > 0 then
            self:BroadcastServerRemainingTime(remainingSeconds)
        elseif remainingSeconds ~= nil then
            ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 剩余时间已到，不再广播0秒，避免重复进入最终结算")
        else
            ugcprint("【UGCGameState+HandleDSCloseNotify】错误: 无法得到可同步的 DS 剩余时间")
        end
        if self._dsCloseHandled then
            ugcprint("【UGCGameState+HandleDSCloseNotify】分支: DS关闭流程已成功处理，跳过重复通知")
            ugcprint("【UGCGameState+HandleDSCloseNotify】=== [处理DS关闭前最终存档]完毕：已处理 ===")
            return true
        elseif self._dsCloseHandling then
            ugcprint("【UGCGameState+HandleDSCloseNotify】分支: DS关闭流程正在处理中，拒绝并发重复执行")
            ugcprint("【UGCGameState+HandleDSCloseNotify】=== [处理DS关闭前最终存档]完毕：正在处理 ===")
            return false
        else
            self._dsCloseHandling = true -- DS 关闭最终存档流程并发保护标记
            ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 已标记DS关闭流程处理中")
        end

        local connectedControllers = ControllerExitGame.GetConnectedControllersSnapshot() -- 本次 DS 关闭处理使用的在线控制器快照
        local allSaved = true -- 所有有效在线玩家是否都完成最终存档
        local failureMessages = {} -- 玩家最终存档失败信息列表
        local closeReason = "DSCloseNotify_RemainingTime=" .. tostring(remainingSeconds) -- 最终存档与客户端断开使用的原因
        ugcprint("【UGCGameState+HandleDSCloseNotify】数据: remainingSeconds=" .. tostring(remainingSeconds) .. ", onlineCount=" .. tostring(#connectedControllers) .. ", closeReason=" .. closeReason)
        for controllerIndex, controller in ipairs(connectedControllers) do
            local controllerValid = controller and UGCObjectUtility.IsObjectValid(controller) or false -- 当前控制器是否仍有效
            ugcprint("【UGCGameState+HandleDSCloseNotify】数据: controllerIndex=" .. tostring(controllerIndex) .. ", controller=" .. tostring(controller) .. ", controllerValid=" .. tostring(controllerValid))
            if controllerValid then
                local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(controller) -- 当前控制器关联的玩家 Pawn
                local saveOk, saveMessage = ControllerExitGame.SaveAllPlayerArchive(controller, playerPawn, closeReason) -- 当前玩家最终存档结果与说明
                ugcprint("【UGCGameState+HandleDSCloseNotify】数据: controllerIndex=" .. tostring(controllerIndex) .. ", playerPawn=" .. tostring(playerPawn) .. ", saveOk=" .. tostring(saveOk) .. ", saveMessage=" .. tostring(saveMessage))
                if saveOk then
                    ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 当前玩家最终存档成功或已保存")
                else
                    allSaved = false
                    table.insert(failureMessages, "Index=" .. tostring(controllerIndex) .. ", Reason=" .. tostring(saveMessage))
                    ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 当前玩家最终存档失败")
                end
            else
                ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 当前控制器已失效，跳过该快照项")
            end
        end

        if allSaved then
            ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 全部有效玩家最终存档完成，开始通知客户端正常断开")
            for notifyIndex, controller in ipairs(connectedControllers) do
                local controllerValid = controller and UGCObjectUtility.IsObjectValid(controller) or false -- 断开通知前控制器是否仍有效
                if controllerValid then
                    UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientDisconnectForGameEnd", closeReason)
                    ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 已通过FWDRPC_Call发送客户端断开通知, notifyIndex=" .. tostring(notifyIndex))
                else
                    ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 控制器失效，跳过客户端断开通知, notifyIndex=" .. tostring(notifyIndex))
                end
            end
            self._dsCloseHandled = true -- DS 关闭最终存档流程已完成标记
            self._dsCloseHandling = false -- DS 关闭最终存档流程并发保护标记
            ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 客户端断开通知已发送，调用服务端GameOver")
            UGCGameSystem.GameOver()
            ugcprint("【UGCGameState+HandleDSCloseNotify】=== [处理DS关闭前最终存档]完毕：成功 ===")
            return true
        else
            self._dsCloseHandling = false
            ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 存在保存失败，不调用GameOver，允许后续通知再次尝试")
            for failureIndex, failureMessage in ipairs(failureMessages) do
                ugcprint("【UGCGameState+HandleDSCloseNotify】数据: failureIndex=" .. tostring(failureIndex) .. ", failureMessage=" .. tostring(failureMessage))
            end
            ugcprint("【UGCGameState+HandleDSCloseNotify】=== [处理DS关闭前最终存档]完毕：保存失败 ===")
            return false
        end
    else
        ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 客户端不执行服务端存档与GameOver")
        ugcprint("【UGCGameState+HandleDSCloseNotify】=== [处理DS关闭前最终存档]完毕：非服务端 ===")
        return false
    end
end

--- GameState BeginPlay：服务端注册 DS 关闭通知，客户端初始化主界面与排行榜回调。
--- @return nil 无返回值
function UGCGameState:ReceiveBeginPlay()
    ugcprint("【UGCGameState+ReceiveBeginPlay】=== 开始[初始化GameState] ===")
    self.SuperClass.ReceiveBeginPlay(self)
    local hasAuthority = self:HasAuthority() -- 当前 GameState 是否具有服务端权限
    ugcprint("【UGCGameState+ReceiveBeginPlay】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
    if self:HasAuthority() then
        ugcprint("【UGCGameState+ReceiveBeginPlay】分支: 服务端注册DS关闭前60秒通知")
        self._dsCloseHandled = false -- DS 关闭通知是否已成功完成
        self._dsCloseHandling = false -- DS 关闭通知是否正在处理中
        UGCGameSystem.SetDSCloseNotify({60})
        self:BroadcastServerRemainingTime()
        self._serverRemainingTimeTimer = UGCGameSystem.SetTimer(self, function() -- 每秒向客户端同步一次服务端剩余时间。
            self:BroadcastServerRemainingTime()
        end, 1.0, true)
        ugcprint("【UGCGameState+ReceiveBeginPlay】数据: serverRemainingTimeTimer=" .. tostring(self._serverRemainingTimeTimer))
        self._dsCloseListenerId = UGCGenericMessageSystem.ListenGlobalMessage(
            self,
            UGCGenericMessageSystem.UserDefinedMessages.UGC.UGCDSShutDownManager.DSCloseNotify,
            self,
            function(remainingTimeData)
                self:HandleDSCloseNotify(remainingTimeData)
            end
        ) -- DS 关闭通知监听 ID；官方文档未承诺一定返回非空值
        ugcprint("【UGCGameState+ReceiveBeginPlay】数据: dsCloseListenerId=" .. tostring(self._dsCloseListenerId))
        ugcprint("【UGCGameState+ReceiveBeginPlay】=== [初始化GameState]完毕：服务端成功 ===")
    else
        ugcprint("【UGCGameState+ReceiveBeginPlay】分支: 客户端初始化商业化主界面与排行榜回调")
        UIUtils:LoadUI(self, "OpenShop")
        stopRankRegisterTimer(self)
        if not self._rankCallbackRegistered then
            self._rankRegisterTimer = UGCGameSystem.SetTimer(self, function()
                if self._rankCallbackRegistered then
                    stopRankRegisterTimer(self)
                    return
                end
                local globalActor = GetGlobalActor()
                if globalActor and UE.IsValid(globalActor) then
                    globalActor.ShowPlayerRankDataChangeDelegate:Add(self.OnPlayerRankDataChanged, self)
                    self._rankCallbackRegistered = true
                    ugcprint("[UGCGameState:ReceiveBeginPlay] Registered ShowPlayerRankDataChangeDelegate callback")
                    stopRankRegisterTimer(self)
                else
                    ugcprint("[UGCGameState:ReceiveBeginPlay] Ranking manager not loaded, retrying next tick")
                end
            end, 1.0, true)
            ugcprint("【UGCGameState+ReceiveBeginPlay】分支: 已创建排行榜回调注册定时器")
        else
            ugcprint("【UGCGameState+ReceiveBeginPlay】分支: 排行榜回调已注册，跳过重复定时器")
        end
        ugcprint("【UGCGameState+ReceiveBeginPlay】=== [初始化GameState]完毕：客户端成功 ===")
    end
end

---@param RankID number Leaderboard ID
---@param RankingCycles number Season cycle (0=current / 1=history)
function UGCGameState:OnPlayerRankDataChanged(RankID, RankingCycles)
    local globalActor = GetGlobalActor()
    local playerController = STExtraGameplayStatics.GetFirstPlayerController(self)
    local uid = nil
    local playerPawn = nil

    if playerController and UE.IsValid(playerController) then
        uid = UGCGameSystem.GetUIDByPlayerController(playerController)
        playerPawn = UGCPlayerControllerSystem.GetPlayerCharacter(playerController)
    end

    local playerRankData = nil
    if globalActor and UE.IsValid(globalActor) and uid and uid > 0 and RankID then
        playerRankData = globalActor:GetPlayerRankData(uid, RankID, RankingCycles or 0)
    end

    ugcprint("================================================")
    ugcprint(string.format(
        "[RankTitleDebug][GameStateRankChanged] RankID=%s RankingCycles=%s UID=%s Pawn=%s Rank=%s Score=%s Data=%s",
        tostring(RankID),
        tostring(RankingCycles),
        tostring(uid),
        tostring(playerPawn),
        tostring(playerRankData and playerRankData.Rank or nil),
        tostring(playerRankData and playerRankData.Score or nil),
        tostring(playerRankData)
    ))
    if playerRankData then
        for k, v in pairs(playerRankData) do
            ugcprint(string.format("  Key=%s Value=%s", tostring(k), tostring(v)))
        end
    else
        ugcprint("[UGCGameState:OnPlayerRankDataChanged] PlayerRankData is nil, may not be synced yet")
    end

    UGCEventSystem:SendEvent(
        RankExclusiveTitle.Events.RankDataChanged,
        playerPawn,
        uid,
        RankID,
        RankingCycles or 0,
        playerRankData
    )

    ugcprint("================================================")
end

--[[
    ========== 客户端属性变化回调 ==========
    只负责弹窗显示，不涉及奖励发放和存档操作
]]

-- 月卡天数变化 -> 显示月卡弹窗UI
function UGCGameState:OnMonthlyCardChanged(CurValue)
	ugcprint("【UGCGameState+OnMonthlyCardChanged】=== 开始[月卡天数变化] ===, CurValue=" .. tostring(CurValue))
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【UGCGameState+OnMonthlyCardChanged】错误: PlayerController为空")
		return
	end
	local YueKaClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/YueKa/YueKa.YueKa_C'))
	if not YueKaClass then
		ugcprint("【UGCGameState+OnMonthlyCardChanged】错误: 无法加载YueKa类")
		return
	end
	local YueKaUI = UserWidget.NewWidgetObjectBP(PlayerController, YueKaClass)
	if not YueKaUI then
		ugcprint("【UGCGameState+OnMonthlyCardChanged】错误: 无法创建YueKaUI实例")
		return
	end
	YueKaUI:AddToViewport(500)
	ugcprint("【UGCGameState+OnMonthlyCardChanged】月卡弹窗UI已打开")
	ugcprint("【UGCGameState+OnMonthlyCardChanged】=== [月卡天数变化]完毕 ===")
end

-- 季卡天数变化 -> 弹窗显示季卡信息，同时判断月卡未激活时显示月卡弹窗
function UGCGameState:OnSeasonalCardChanged(CurValue)
	ugcprint("【UGCGameState+OnSeasonalCardChanged】=== 开始[季卡天数变化] ===, CurValue=" .. tostring(CurValue))
	
	-- 判断玩家月卡是否已激活，如果MonthlyCard不为0则不显示YueKa弹窗
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local PlayerPawn = PlayerController:K2_GetPawn()
		if PlayerPawn then
			local MonthlyCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "MonthlyCard") or 0
			ugcprint("【UGCGameState+OnSeasonalCardChanged】MonthlyCard=" .. tostring(MonthlyCard))
			if MonthlyCard > 0 then
				ugcprint("【UGCGameState+OnSeasonalCardChanged】月卡已激活（MonthlyCard=" .. tostring(MonthlyCard) .. "），不显示YueKa弹窗")
				ugcprint("【UGCGameState+OnSeasonalCardChanged】=== [季卡天数变化]完毕(不弹窗) ===")
				return
			end
		end
	end
	
	-- 月卡未激活，显示YueKa月卡弹窗
	local YueKaClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/YueKa/YueKa.YueKa_C'))
	if not YueKaClass then
		ugcprint("【UGCGameState+OnSeasonalCardChanged】错误: 无法加载YueKa类")
		return
	end
	local YueKaUI = UserWidget.NewWidgetObjectBP(PlayerController, YueKaClass)
	if not YueKaUI then
		ugcprint("【UGCGameState+OnSeasonalCardChanged】错误: 无法创建YueKaUI实例")
		return
	end
	YueKaUI:AddToViewport(500)
	ugcprint("【UGCGameState+OnSeasonalCardChanged】YueKa月卡弹窗已打开")
	ugcprint("【UGCGameState+OnSeasonalCardChanged】=== [季卡天数变化]完毕 ===")
end

--[[
    ========== 购买月卡/季卡回调（服务端 + 客户端共用） ==========
    bSucceeded   : 购买是否成功
    PlayerKey     : 玩家标识
    CommodityID   : 商品ID（1020=月卡，1021=季卡）
    Count         : 购买数量
    UID           : 玩家UID
    ProductID     : 商品配置ID
]]

-- function UGCGameState:ReceiveTick(DeltaTime)
-- end
--- GameState EndPlay：服务端解除 DS 通知，客户端清理排行榜回调与定时器。
--- @return nil 无返回值
function UGCGameState:ReceiveEndPlay()
    ugcprint("【UGCGameState+ReceiveEndPlay】=== 开始[清理GameState] ===")
    local hasAuthority = self:HasAuthority() -- 当前 GameState 是否具有服务端权限
    ugcprint("【UGCGameState+ReceiveEndPlay】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", dsCloseListenerId=" .. tostring(self._dsCloseListenerId))
    if hasAuthority then
        ugcprint("【UGCGameState+ReceiveEndPlay】分支: 服务端清理剩余时间同步定时器并解除DS关闭通知监听")
        if self._serverRemainingTimeTimer then
            UGCGameSystem.ClearTimer(self, self._serverRemainingTimeTimer)
            self._serverRemainingTimeTimer = nil
            ugcprint("【UGCGameState+ReceiveEndPlay】分支: 剩余时间同步定时器已清理")
        else
            ugcprint("【UGCGameState+ReceiveEndPlay】分支: 剩余时间同步定时器不存在")
        end
        local unlistenTarget = self._dsCloseListenerId or self -- 优先使用监听 ID，缺失时使用监听对象
        local unlistenOk, unlistenError = pcall(function() -- DS 关闭通知解除监听的保护结果与错误信息
            UGCGenericMessageSystem.UnListenMessage(
                unlistenTarget,
                UGCGenericMessageSystem.UserDefinedMessages.UGC.UGCDSShutDownManager.DSCloseNotify
            )
        end)
        if unlistenOk then
            self._dsCloseListenerId = nil
            ugcprint("【UGCGameState+ReceiveEndPlay】分支: DS关闭通知监听解除成功")
        else
            ugcprint("【UGCGameState+ReceiveEndPlay】错误: " .. tostring(unlistenError))
        end
    else
        ugcprint("【UGCGameState+ReceiveEndPlay】分支: 客户端清理排行榜回调与定时器")
        if self._rankCallbackRegistered then
            local globalActor = GetGlobalActor()
            if globalActor and UE.IsValid(globalActor) then
                globalActor.ShowPlayerRankDataChangeDelegate:Remove(self.OnPlayerRankDataChanged, self)
                ugcprint("[UGCGameState:ReceiveEndPlay] Removed ShowPlayerRankDataChangeDelegate callback")
            else
                ugcprint("【UGCGameState+ReceiveEndPlay】分支: 排行榜管理Actor无效，无需移除回调")
            end
            self._rankCallbackRegistered = nil
            ugcprint("【UGCGameState+ReceiveEndPlay】分支: 已清空排行榜回调注册标记")
        else
            ugcprint("【UGCGameState+ReceiveEndPlay】分支: 排行榜回调未注册")
        end
        stopRankRegisterTimer(self)
        ugcprint("【UGCGameState+ReceiveEndPlay】分支: 已停止排行榜注册定时器")
    end
    ugcprint("【UGCGameState+ReceiveEndPlay】=== [清理GameState]完毕：成功 ===")
end

return UGCGameState
