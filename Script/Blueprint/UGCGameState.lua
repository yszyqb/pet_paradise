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
        --[[ output log disabled ]]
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

--- 处理 DS 关闭前通知：服务端先保存全部在线玩家，再结束游戏；客户端在 OnGameEnd 中断开长连接。
--- @param remainingTimeData table|number|nil DS 关闭通知数据，官方事件通常传入包含 DSRemainingTime 的表
--- @return boolean 是否完成全部保存并调用 GameOver
function UGCGameState:HandleDSCloseNotify(remainingTimeData)
    ugcprint("【UGCGameState+HandleDSCloseNotify】入口: self=" .. tostring(self) .. ", remainingTimeData=" .. tostring(remainingTimeData) .. ", HasAuthority=" .. tostring(self:HasAuthority()))
    local hasAuthority = self:HasAuthority() -- 当前 GameState 是否具有服务端权限
    local remainingSeconds = nil -- DS 距离关闭的剩余秒数
    --[[ output log disabled ]]
    if hasAuthority then
        --[[ output log disabled ]]
        if type(remainingTimeData) == "table" then
            remainingSeconds = remainingTimeData.DSRemainingTime
            --[[ output log disabled ]]
        elseif type(remainingTimeData) == "number" then
            remainingSeconds = remainingTimeData
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
        if remainingSeconds == nil then
            local readRemainingOk, remainingOrError = pcall(function() -- 读取 DS 当前剩余时间的保护结果和值或错误
                return UGCGameSystem.GetDSRemainingTime()
            end)
            if readRemainingOk then
                remainingSeconds = remainingOrError
                --[[ output log disabled ]]
            else
                ugcprint("【UGCGameState+HandleDSCloseNotify】错误: " .. tostring(remainingOrError))
            end
        else
            --[[ output log disabled ]]
        end
        if remainingSeconds ~= nil and tonumber(remainingSeconds) and tonumber(remainingSeconds) > 0 then
            self:BroadcastServerRemainingTime(remainingSeconds)
        elseif remainingSeconds ~= nil then
            --[[ output log disabled ]]
        else
            ugcprint("【UGCGameState+HandleDSCloseNotify】错误: 无法得到可同步的 DS 剩余时间")
        end
        if self._dsCloseHandled then
            --[[ output log disabled ]]
            --[[ output log disabled ]]
            return true
        elseif self._dsCloseHandling then
            --[[ output log disabled ]]
            --[[ output log disabled ]]
            return false
        else
            self._dsCloseHandling = true -- DS 关闭最终存档流程并发保护标记
            --[[ output log disabled ]]
        end

        local connectedControllers = ControllerExitGame.GetConnectedControllersSnapshot() -- 本次 DS 关闭处理使用的在线控制器快照
        local allSaved = true -- 所有有效在线玩家是否都完成最终存档
        local failureMessages = {} -- 玩家最终存档失败信息列表
        local closeReason = "DSCloseNotify_RemainingTime=" .. tostring(remainingSeconds) -- 最终存档与客户端断开使用的原因
        ugcprint("【UGCGameState+HandleDSCloseNotify】关键数据: RemainingSeconds=" .. tostring(remainingSeconds) .. ", ControllerCount=" .. tostring(#connectedControllers) .. ", CloseReason=" .. tostring(closeReason))
        for controllerIndex, controller in ipairs(connectedControllers) do
            local controllerValid = controller and UGCObjectUtility.IsObjectValid(controller) or false -- 当前控制器是否仍有效
            --[[ output log disabled ]]
            if controllerValid then
                local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(controller) -- 当前控制器关联的玩家 Pawn
                local saveOk, saveMessage = ControllerExitGame.SaveAllPlayerArchive(controller, playerPawn, closeReason) -- 当前玩家最终存档结果与说明
                ugcprint("【UGCGameState+HandleDSCloseNotify】关键数据: controllerIndex=" .. tostring(controllerIndex) .. ", Controller=" .. tostring(controller) .. ", PlayerPawn=" .. tostring(playerPawn) .. ", SaveOk=" .. tostring(saveOk) .. ", SaveMessage=" .. tostring(saveMessage))
                if saveOk then
                    --[[ output log disabled ]]
                else
                    allSaved = false
                    table.insert(failureMessages, "Index=" .. tostring(controllerIndex) .. ", Reason=" .. tostring(saveMessage))
                    ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 当前玩家最终存档失败")
                end
            else
                --[[ output log disabled ]]
            end
        end

        if allSaved then
            ugcprint("【UGCGameState+HandleDSCloseNotify】分支: 全部玩家存档完成，先调用GameOver；客户端将在OnGameEnd中断开长连接")
            local gameOverOk, gameOverError = pcall(function() -- 服务端触发游戏结束的保护结果及错误信息
                UGCGameSystem.GameOver()
            end)
            if gameOverOk then
                self._dsCloseHandled = true -- DS 关闭最终存档流程已完成标记
                self._dsCloseHandling = false -- DS 关闭最终存档流程并发保护标记
                ugcprint("【UGCGameState+HandleDSCloseNotify】出口: GameOver调用完成, CloseReason=" .. tostring(closeReason))
                ugcprint("【UGCGameState+HandleDSCloseNotify】=== [处理DS关闭前最终存档]完毕：成功 ===")
                return true
            else
                self._dsCloseHandling = false
                ugcprint("【UGCGameState+HandleDSCloseNotify】错误: GameOver调用失败, Error=" .. tostring(gameOverError) .. ", CloseReason=" .. tostring(closeReason))
                ugcprint("【UGCGameState+HandleDSCloseNotify】=== [处理DS关闭前最终存档]完毕：GameOver失败 ===")
                return false
            end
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
        ugcprint("【UGCGameState+HandleDSCloseNotify】错误: 客户端不得执行DS关闭处理, self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
        ugcprint("【UGCGameState+HandleDSCloseNotify】出口: 异常端结束")
        return false
    end
end

--- GameState BeginPlay：服务端注册 DS 关闭通知，客户端初始化主界面与排行榜回调。
--- @return nil 无返回值
function UGCGameState:ReceiveBeginPlay()
    --[[ output log disabled ]]
    self.SuperClass.ReceiveBeginPlay(self)
    local hasAuthority = self:HasAuthority() -- 当前 GameState 是否具有服务端权限
    --[[ output log disabled ]]
    if self:HasAuthority() then
        --[[ output log disabled ]]
        self._dsCloseHandled = false -- DS 关闭通知是否已成功完成
        self._dsCloseHandling = false -- DS 关闭通知是否正在处理中
        UGCGameSystem.SetDSCloseNotify({60})
        self:BroadcastServerRemainingTime()
        self._serverRemainingTimeTimer = UGCGameSystem.SetTimer(self, function() -- 每秒向客户端同步一次服务端剩余时间。
            self:BroadcastServerRemainingTime()
        end, 1.0, true)
        --[[ output log disabled ]]
        self._dsCloseListenerId = UGCGenericMessageSystem.ListenGlobalMessage(
            self,
            UGCGenericMessageSystem.UserDefinedMessages.UGC.UGCDSShutDownManager.DSCloseNotify,
            self,
            function(remainingTimeData)
                self:HandleDSCloseNotify(remainingTimeData)
            end
        ) -- DS 关闭通知监听 ID；官方文档未承诺一定返回非空值
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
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
                    --[[ output log disabled ]]
                    stopRankRegisterTimer(self)
                else
                    --[[ output log disabled ]]
                end
            end, 1.0, true)
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
        --[[ output log disabled ]]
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

    --[[ output log disabled ]]
    --[[ output log disabled ]]









    if playerRankData then
        for k, v in pairs(playerRankData) do
            --[[ output log disabled ]]
        end
    else
        --[[ output log disabled ]]
    end

    UGCEventSystem:SendEvent(
        RankExclusiveTitle.Events.RankDataChanged,
        playerPawn,
        uid,
        RankID,
        RankingCycles or 0,
        playerRankData
    )

    --[[ output log disabled ]]
end

--[[
    ========== 客户端属性变化回调 ==========
    只负责弹窗显示，不涉及奖励发放和存档操作
]]

-- 月卡天数变化 -> 显示月卡弹窗UI
function UGCGameState:OnMonthlyCardChanged(CurValue)
	--[[ output log disabled ]]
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
	--[[ output log disabled ]]
	--[[ output log disabled ]]
end

-- 季卡天数变化 -> 弹窗显示季卡信息，同时判断月卡未激活时显示月卡弹窗
function UGCGameState:OnSeasonalCardChanged(CurValue)
	--[[ output log disabled ]]
	
	-- 判断玩家月卡是否已激活，如果MonthlyCard不为0则不显示YueKa弹窗
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local PlayerPawn = PlayerController:K2_GetPawn()
		if PlayerPawn then
			local MonthlyCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "MonthlyCard") or 0
			--[[ output log disabled ]]
			if MonthlyCard > 0 then
				--[[ output log disabled ]]
				--[[ output log disabled ]]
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
	--[[ output log disabled ]]
	--[[ output log disabled ]]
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
    --[[ output log disabled ]]
    local hasAuthority = self:HasAuthority() -- 当前 GameState 是否具有服务端权限
    --[[ output log disabled ]]
    if hasAuthority then
        --[[ output log disabled ]]
        if self._serverRemainingTimeTimer then
            UGCGameSystem.ClearTimer(self, self._serverRemainingTimeTimer)
            self._serverRemainingTimeTimer = nil
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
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
            --[[ output log disabled ]]
        else
            ugcprint("【UGCGameState+ReceiveEndPlay】错误: " .. tostring(unlistenError))
        end
    else
        --[[ output log disabled ]]
        if self._rankCallbackRegistered then
            local globalActor = GetGlobalActor()
            if globalActor and UE.IsValid(globalActor) then
                globalActor.ShowPlayerRankDataChangeDelegate:Remove(self.OnPlayerRankDataChanged, self)
                --[[ output log disabled ]]
            else
                --[[ output log disabled ]]
            end
            self._rankCallbackRegistered = nil
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
        stopRankRegisterTimer(self)
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
end

return UGCGameState
