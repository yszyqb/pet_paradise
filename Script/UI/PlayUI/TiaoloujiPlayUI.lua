---@class TiaoloujiPlayUI_C:UUserWidget
---@field StartBtn UButton
---@field StartText UTextBlock
--Edit Below--
local TiaoloujiPlayUI = { bInitDoOnce = false }
local RidePetSelector = require("Script.Common.Ride.RidePetSelector")

TiaoloujiPlayUI.PLAY_CLOSE_UI_PATH = "Asset/UI/PlayUI/TiaoloujiCloseUI.TiaoloujiCloseUI_C"

function TiaoloujiPlayUI:Construct()
	pcall(require("Script.Common.UI.UIMotionKit").BindHudButton, self, self.StartBtn, self)
	--[[ output log disabled ]]

	self:LuaInit();

	-- 绑定开启按钮
	self.StartBtn.OnClicked:Add(self.OnStartBtnClicked, self);
	--[[ output log disabled ]]
end

-- [Editor Generated Lua] function define Begin:
function TiaoloujiPlayUI:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;

	-- [Editor Generated Lua] BindingEvent Begin:
	-- [Editor Generated Lua] BindingEvent End;
end

function TiaoloujiPlayUI:GetPlayerController()
	return UGCGameSystem.GetLocalPlayerController()
end

function TiaoloujiPlayUI:OnStartBtnClicked()
	--[[ output log disabled ]]
	local PC = self:GetPlayerController()
	if not PC then
		ugcprint("[TiaoloujiPlayUI] 获取PlayerController失败")
		return nil
	end

	-- 检查是否已选择宠物（跳楼机要求选宠后才能启动）
	local SelectedIndex = RidePetSelector.GetSelectedPetIndex()
	if not SelectedIndex then
		--[[ output log disabled ]]
		RidePetSelector.OpenPetChoiceUI()
		return nil
	end
	--[[ output log disabled ]]

	-- 关闭宠物选择 UI
	RidePetSelector.ClosePetChoiceUI()

	-- 检查跳楼机是否已在运行（读取Phase复制属性，bIsRunning有网络延迟）
	local isRunning = self.TiaoloujiActor and self.TiaoloujiActor.Phase and self.TiaoloujiActor.Phase ~= "idle"
	if isRunning then
		--[[ output log disabled ]]
		UnrealNetwork.CallUnrealRPC(PC, PC, "KHDRPC_Call", "ServerRPC_JoinTiaolouji")
		if self.TriggerOwner then
			self.TriggerOwner.PlayUI = nil
		end
		self:RemoveFromParent()
		UGCWidgetManagerSystem.DestroyWidget(self)
		return nil
	end

	-- 首位玩家：启动跳楼机
	--[[ output log disabled ]]
	UnrealNetwork.CallUnrealRPC(PC, PC, "KHDRPC_Call", "ServerRPC_StartTiaolouji")
	--[[ output log disabled ]]

	-- 保存引用，清理触发盒并销毁自身
	local SavedTriggerOwner = self.TriggerOwner
	local SavedTiaoloujiActor = self.TiaoloujiActor
	if self.TriggerOwner then
		self.TriggerOwner.PlayUI = nil
		--[[ output log disabled ]]
	end
	self:RemoveFromParent()
	UGCWidgetManagerSystem.DestroyWidget(self)

	-- 创建关闭UI（TiaoloujiCloseUI）
	local FullPath = UGCGameSystem.GetUGCResourcesFullPath(TiaoloujiPlayUI.PLAY_CLOSE_UI_PATH)
	if FullPath then
		local UIClass = UGCObjectUtility.LoadClass(FullPath)
		if UIClass then
			local CloseUI = UserWidget.NewWidgetObjectBP(PC, UIClass)
			if CloseUI then
				CloseUI:AddToViewport(1000)
				CloseUI.TiaoloujiActor = SavedTiaoloujiActor
				CloseUI.TriggerOwner = SavedTriggerOwner
				--[[ output log disabled ]]
			end
		end
	end

	return nil
end

-- [Editor Generated Lua] function define End;

return TiaoloujiPlayUI
