---@class MumaCloseUI_C:UUserWidget
---@field CloseBtn UButton
---@field CloseText UTextBlock
--Edit Below--
local MumaCloseUI = { bInitDoOnce = false }
local RidePetSelector = require("Script.Common.Ride.RidePetSelector")

function MumaCloseUI:Construct()
	ugcprint("[MumaCloseUI] Construct被调用")

	self:LuaInit();

	-- 绑定关闭按钮
	self.CloseBtn.OnClicked:Add(self.OnCloseBtnClicked, self);
	ugcprint("[MumaCloseUI] 按钮事件已绑定")

	-- 标记运行中，离开触发区域时保留UI
	self.bWheelActive = true

	-- 向触发盒注册自己
	if self.TriggerOwner then
		self.TriggerOwner.CloseUI = self
		ugcprint("[MumaCloseUI] 已向触发盒注册")
	end
end

-- [Editor Generated Lua] function define Begin:
function MumaCloseUI:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;

	-- [Editor Generated Lua] BindingEvent Begin:
	-- [Editor Generated Lua] BindingEvent End;
end

function MumaCloseUI:GetPlayerController()
	return UGCGameSystem.GetLocalPlayerController()
end

function MumaCloseUI:OnCloseBtnClicked()
	ugcprint("[MumaCloseUI] OnCloseBtnClicked")
	local PC = self:GetPlayerController()
	if not PC then
		ugcprint("[MumaCloseUI] 获取PlayerController失败")
		return nil
	end

	-- 清理触发盒引用
	if self.TriggerOwner then
		self.TriggerOwner.CloseUI = nil
		self.TriggerOwner.PlayUI = nil
		self.TriggerOwner = nil
		ugcprint("[MumaCloseUI] 已清理TriggerOwner引用")
	end

	-- 清理宠物选择
	ugcprint(string.format("[MumaCloseUI] 清理宠物选择 - 当前已选: %s", tostring(_G._RideSelectedPet)))
	RidePetSelector.ClearSelection()
	RidePetSelector.ClosePetChoiceUI()
	ugcprint("[MumaCloseUI] 宠物选择已清理")

	-- 调用RPC离开木马（减计数）
	UnrealNetwork.CallUnrealRPC(PC, PC, "KHDRPC_Call", "ServerRPC_LeaveMuma")
	ugcprint("[MumaCloseUI] 已调用ServerRPC_LeaveMuma")

	-- 销毁自身UI
	self:RemoveFromParent()
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("[MumaCloseUI] UI已销毁")
	return nil
end

-- [Editor Generated Lua] function define End;

return MumaCloseUI
