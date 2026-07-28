---@class MoTianLunPlay_C:UUserWidget
---@field StartBtn UButton
---@field StartText UTextBlock
--Edit Below--
local MoTianLunPlay = { bInitDoOnce = false }
local RidePetSelector = require("Script.Common.Ride.RidePetSelector")

MoTianLunPlay.PLAY_CLOSE_UI_PATH = "Asset/UI/PlayUI/PlayCloseUI.PlayCloseUI_C"

function MoTianLunPlay:Construct()
	ugcprint("[MoTianLunPlay] Construct被调用")

	self:LuaInit();

	-- 绑定开启按钮
	self.StartBtn.OnClicked:Add(self.OnStartBtnClicked, self);

	-- 绑定12号运动器测试按钮（如果蓝图有该控件）
	pcall(function()
		self.TestBtn.OnClicked:Add(self.OnTestBtnClicked, self);
		self.TestText:SetText("测试12号运动")
	end)
	ugcprint("[MoTianLunPlay] 按钮事件已绑定")
end

-- [Editor Generated Lua] function define Begin:
function MoTianLunPlay:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;

	-- [Editor Generated Lua] BindingEvent Begin:
	-- [Editor Generated Lua] BindingEvent End;
end

function MoTianLunPlay:GetPlayerController()
	return UGCGameSystem.GetLocalPlayerController()
end

function MoTianLunPlay:OnStartBtnClicked()
	ugcprint("[MoTianLunPlay] OnStartBtnClicked")
	local PC = self:GetPlayerController()
	if not PC then
		ugcprint("[MoTianLunPlay] 获取PlayerController失败")
		return nil
	end

	-- 检查是否已选择宠物（摩天轮要求选宠后才能启动）
	local SelectedIndex = RidePetSelector.GetSelectedPetIndex()
	if not SelectedIndex then
		ugcprint("[MoTianLunPlay] 未选择宠物，无法启动摩天轮")
		-- 若未选宠，重新打开宠物选择UI提示玩家
		RidePetSelector.OpenPetChoiceUI()
		return nil
	end
	ugcprint(string.format("[MoTianLunPlay] 已选择宠物(Index=%d)，允许启动", SelectedIndex))

	-- 关闭宠物选择 UI（已选宠，无需再显示）
	RidePetSelector.ClosePetChoiceUI()

	-- 检查摩天轮是否已在运行（_MotionStarted和bIsRunning双检查）
	local isRunning = self.MotianlunActor and (self.MotianlunActor._MotionStarted or self.MotianlunActor.bIsRunning)
	ugcprint(string.format("[MoTianLunPlay] MotianlunActor=%s, _MotionStarted=%s, bIsRunning=%s", tostring(self.MotianlunActor), tostring(self.MotianlunActor and self.MotianlunActor._MotionStarted), tostring(self.MotianlunActor and self.MotianlunActor.bIsRunning)))
	if isRunning then
		ugcprint("[MoTianLunPlay] 摩天轮已在运行，后续玩家加入")
		UnrealNetwork.CallUnrealRPC(PC, PC, "KHDRPC_Call", "ServerRPC_JoinMotianlun")
		-- 后续玩家：切换到关闭UI
		local SavedTriggerOwner = self.TriggerOwner
		local SavedMotianlunActor = self.MotianlunActor
		if self.TriggerOwner then
			self.TriggerOwner.PlayUI = nil
		end
		self:RemoveFromParent()
		UGCWidgetManagerSystem.DestroyWidget(self)
		-- 创建关闭UI
		local FullPath = UGCGameSystem.GetUGCResourcesFullPath(MoTianLunPlay.PLAY_CLOSE_UI_PATH)
		if FullPath then
			local UIClass = UGCObjectUtility.LoadClass(FullPath)
			if UIClass then
				local CloseUI = UserWidget.NewWidgetObjectBP(PC, UIClass)
				if CloseUI then
					CloseUI:AddToViewport(1000)
					CloseUI.MotianlunActor = SavedMotianlunActor
					CloseUI.TriggerOwner = SavedTriggerOwner
					ugcprint("[MoTianLunPlay] 后续玩家已切换到关闭UI")
				end
			end
		end
		return nil
	end

	-- 首位玩家：启动摩天轮
	ugcprint("[MoTianLunPlay] 首位玩家，启动摩天轮")
	UnrealNetwork.CallUnrealRPC(PC, PC, "KHDRPC_Call", "ServerRPC_StartMotianlun")
	ugcprint("[MoTianLunPlay] 已调用ServerRPC_StartMotianlun")

	-- 提前保存引用，再清理触发盒并销毁自身
	local SavedTriggerOwner = self.TriggerOwner
	local SavedMotianlunActor = self.MotianlunActor
	if self.TriggerOwner then
		self.TriggerOwner.PlayUI = nil
		ugcprint("[MoTianLunPlay] 已清理TriggerOwner.PlayUI")
	end
	self:RemoveFromParent()
	UGCWidgetManagerSystem.DestroyWidget(self)

	-- 创建关闭UI（PlayCloseUI）
	local FullPath = UGCGameSystem.GetUGCResourcesFullPath(MoTianLunPlay.PLAY_CLOSE_UI_PATH)
	if FullPath then
		local UIClass = UGCObjectUtility.LoadClass(FullPath)
		if UIClass then
			local CloseUI = UserWidget.NewWidgetObjectBP(PC, UIClass)
			if CloseUI then
				CloseUI:AddToViewport(1000)
				CloseUI.MotianlunActor = SavedMotianlunActor
				-- 传递触发盒引用，让PlayCloseUI注册自己
				CloseUI.TriggerOwner = SavedTriggerOwner
				ugcprint("[MoTianLunPlay] 已切换到关闭UI")
			end
		end
	end

	return nil
end

-- 12号运动器测试按钮
function MoTianLunPlay:OnTestBtnClicked()
	ugcprint("[MoTianLunPlay] OnTestBtnClicked")
	local PC = self:GetPlayerController()
	if not PC then
		ugcprint("[MoTianLunPlay] 获取PlayerController失败")
		return nil
	end

	if not self.bMotion12On then
		self.bMotion12On = true
		pcall(function()
			self.TestText:SetText("关闭12号运动")
		end)
		UnrealNetwork.CallUnrealRPC(PC, PC, "KHDRPC_Call", "ServerRPC_StartMotion12")
		ugcprint("[MoTianLunPlay] 启动12号运动器")
	else
		self.bMotion12On = false
		pcall(function()
			self.TestText:SetText("测试12号运动")
		end)
		UnrealNetwork.CallUnrealRPC(PC, PC, "KHDRPC_Call", "ServerRPC_StopMotion12")
		ugcprint("[MoTianLunPlay] 停止12号运动器")
	end
	return nil
end

-- [Editor Generated Lua] function define End;

return MoTianLunPlay
