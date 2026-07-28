---@class MumaPlay_C:UUserWidget
---@field StartBtn UButton
---@field StartText UTextBlock
--Edit Below--
local MumaPlay = { bInitDoOnce = false }
local RidePetSelector = require("Script.Common.Ride.RidePetSelector")

MumaPlay.PLAY_CLOSE_UI_PATH = "Asset/UI/PlayUI/MumaCloseUI.MumaCloseUI_C"

function MumaPlay:Construct()
	ugcprint("[MumaPlay] Construct被调用")

	self:LuaInit();

	-- 绑定开启按钮
	self.StartBtn.OnClicked:Add(self.OnStartBtnClicked, self);
	ugcprint("[MumaPlay] 按钮事件已绑定")
end

-- [Editor Generated Lua] function define Begin:
function MumaPlay:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;

	-- [Editor Generated Lua] BindingEvent Begin:
	-- [Editor Generated Lua] BindingEvent End;
end

function MumaPlay:GetPlayerController()
	return UGCGameSystem.GetLocalPlayerController()
end

function MumaPlay:OnStartBtnClicked()
	ugcprint("[MumaPlay] OnStartBtnClicked")
	local PC = self:GetPlayerController()
	if not PC then
		ugcprint("[MumaPlay] 获取PlayerController失败")
		return nil
	end

	-- 检查是否已选择宠物（木马要求选宠后才能启动）
	local SelectedIndex = RidePetSelector.GetSelectedPetIndex()
	if not SelectedIndex then
		ugcprint("[MumaPlay] 未选择宠物，无法启动木马")
		RidePetSelector.OpenPetChoiceUI()
		return nil
	end
	ugcprint(string.format("[MumaPlay] 已选择宠物(Index=%d)，允许启动", SelectedIndex))

	-- 关闭宠物选择 UI
	RidePetSelector.ClosePetChoiceUI()

	-- 检查木马是否已在运行（读取Phase复制属性，bIsRunning有网络延迟）
	local isRunning = self.MumaActor and self.MumaActor.Phase and self.MumaActor.Phase ~= "idle"
	if isRunning then
		ugcprint("[MumaPlay] 木马已在运行，后续玩家加入")
		UnrealNetwork.CallUnrealRPC(PC, PC, "KHDRPC_Call", "ServerRPC_JoinMuma")
		if self.TriggerOwner then
			self.TriggerOwner.PlayUI = nil
		end
		self:RemoveFromParent()
		UGCWidgetManagerSystem.DestroyWidget(self)
		return nil
	end

	-- 首位玩家：启动木马
	ugcprint("[MumaPlay] 首位玩家，启动木马")
	UnrealNetwork.CallUnrealRPC(PC, PC, "KHDRPC_Call", "ServerRPC_StartMuma")
	ugcprint("[MumaPlay] 已调用ServerRPC_StartMuma")

	-- 保存引用，清理触发盒并销毁自身
	local SavedTriggerOwner = self.TriggerOwner
	local SavedMumaActor = self.MumaActor
	if self.TriggerOwner then
		self.TriggerOwner.PlayUI = nil
		ugcprint("[MumaPlay] 已清理TriggerOwner.PlayUI")
	end
	self:RemoveFromParent()
	UGCWidgetManagerSystem.DestroyWidget(self)

	-- 创建关闭UI（MumaCloseUI）
	local FullPath = UGCGameSystem.GetUGCResourcesFullPath(MumaPlay.PLAY_CLOSE_UI_PATH)
	if FullPath then
		local UIClass = UGCObjectUtility.LoadClass(FullPath)
		if UIClass then
			local CloseUI = UserWidget.NewWidgetObjectBP(PC, UIClass)
			if CloseUI then
				CloseUI:AddToViewport(1000)
				CloseUI.MumaActor = SavedMumaActor
				CloseUI.TriggerOwner = SavedTriggerOwner
				ugcprint("[MumaPlay] 已切换到关闭UI")
			end
		end
	end

	return nil
end

-- [Editor Generated Lua] function define End;

return MumaPlay
