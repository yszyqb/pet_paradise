---@class MoTianLunPlay_C:UUserWidget
---@field StartBtn UButton
---@field StartText UTextBlock
--Edit Below--
local MoTianLunPlay = { bInitDoOnce = false }
local RidePetSelector = require("Script.Common.Ride.RidePetSelector")

MoTianLunPlay.PLAY_CLOSE_UI_PATH = "Asset/UI/PlayUI/PlayCloseUI.PlayCloseUI_C"

function MoTianLunPlay:Construct()
	pcall(require("Script.Common.UI.UIMotionKit").BindHudButton, self, self.StartBtn, self)
	--[[ output log disabled ]]

	self:LuaInit();

	-- 绑定开启按钮
	self.StartBtn.OnClicked:Add(self.OnStartBtnClicked, self);

	-- 绑定12号运动器测试按钮（如果蓝图有该控件）
	pcall(function()
		pcall(require("Script.Common.UI.UIMotionKit").BindHudButton, self, self.TestBtn)
		self.TestBtn.OnClicked:Add(self.OnTestBtnClicked, self);
		self.TestText:SetText("测试12号运动")
	end)
	--[[ output log disabled ]]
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
	--[[ output log disabled ]]
	local PC = self:GetPlayerController()
	if not PC then
		ugcprint("[MoTianLunPlay] 获取PlayerController失败")
		return nil
	end

	-- 检查是否已选择宠物（摩天轮要求选宠后才能启动）
	local SelectedIndex = RidePetSelector.GetSelectedPetIndex()
	if not SelectedIndex then
		--[[ output log disabled ]]
		-- 若未选宠，重新打开宠物选择UI提示玩家
		RidePetSelector.OpenPetChoiceUI()
		return nil
	end
	--[[ output log disabled ]]

	-- 关闭宠物选择 UI（已选宠，无需再显示）
	RidePetSelector.ClosePetChoiceUI()

	-- 检查摩天轮是否已在运行（_MotionStarted和bIsRunning双检查）
	local isRunning = self.MotianlunActor and (self.MotianlunActor._MotionStarted or self.MotianlunActor.bIsRunning)
	--[[ output log disabled ]]
	if isRunning then
		--[[ output log disabled ]]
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
					--[[ output log disabled ]]
				end
			end
		end
		return nil
	end

	-- 首位玩家：启动摩天轮
	--[[ output log disabled ]]
	UnrealNetwork.CallUnrealRPC(PC, PC, "KHDRPC_Call", "ServerRPC_StartMotianlun")
	--[[ output log disabled ]]

	-- 提前保存引用，再清理触发盒并销毁自身
	local SavedTriggerOwner = self.TriggerOwner
	local SavedMotianlunActor = self.MotianlunActor
	if self.TriggerOwner then
		self.TriggerOwner.PlayUI = nil
		--[[ output log disabled ]]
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
				--[[ output log disabled ]]
			end
		end
	end

	return nil
end

-- 12号运动器测试按钮
function MoTianLunPlay:OnTestBtnClicked()
	--[[ output log disabled ]]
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
		--[[ output log disabled ]]
	else
		self.bMotion12On = false
		pcall(function()
			self.TestText:SetText("测试12号运动")
		end)
		UnrealNetwork.CallUnrealRPC(PC, PC, "KHDRPC_Call", "ServerRPC_StopMotion12")
		--[[ output log disabled ]]
	end
	return nil
end

-- [Editor Generated Lua] function define End;

return MoTianLunPlay
