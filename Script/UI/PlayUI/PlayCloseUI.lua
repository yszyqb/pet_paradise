---@class PlayCloseUI_C:UUserWidget
---@field CloseBtn UButton
---@field CloseText UTextBlock
--Edit Below--
local PlayCloseUI = { bInitDoOnce = false }
local RidePetSelector = require("Script.Common.Ride.RidePetSelector")

function PlayCloseUI:Construct()
	pcall(require("Script.Common.UI.UIMotionKit").BindHudButton, self, self.CloseBtn, self)
	--[[ output log disabled ]]

	self:LuaInit();

	-- 绑定关闭按钮
	self.CloseBtn.OnClicked:Add(self.OnCloseBtnClicked, self);
	--[[ output log disabled ]]

	-- 标记摩天轮运行中，离开触发区域时保留UI
	self.bWheelActive = true

	-- 向触发盒注册自己（如果有TriggerOwner）
	if self.TriggerOwner then
		self.TriggerOwner.CloseUI = self
		--[[ output log disabled ]]
	end
end

-- [Editor Generated Lua] function define Begin:
function PlayCloseUI:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;

	-- [Editor Generated Lua] BindingEvent Begin:
	-- [Editor Generated Lua] BindingEvent End;
end

function PlayCloseUI:GetPlayerController()
	return UGCGameSystem.GetLocalPlayerController()
end

function PlayCloseUI:OnCloseBtnClicked()
	--[[ output log disabled ]]
	local PC = self:GetPlayerController()
	if not PC then
		ugcprint("[PlayCloseUI] 获取PlayerController失败")
		return nil
	end

	-- 清理触发盒引用（关闭UI和开启UI都清理掉）
	if self.TriggerOwner then
		self.TriggerOwner.CloseUI = nil
		self.TriggerOwner.PlayUI = nil
		self.TriggerOwner = nil
		--[[ output log disabled ]]
	end

	-- 清理宠物选择（停止摩天轮时清除已选宠物标记并关闭选宠 UI）
	--[[ output log disabled ]]
	RidePetSelector.ClearSelection()
	RidePetSelector.ClosePetChoiceUI()
	--[[ output log disabled ]]

	-- 调用RPC离开摩天轮（减计数）
	UnrealNetwork.CallUnrealRPC(PC, PC, "KHDRPC_Call", "ServerRPC_LeaveMotianlun")
	--[[ output log disabled ]]

	-- 销毁自身UI
	self:RemoveFromParent()
	UGCWidgetManagerSystem.DestroyWidget(self)
	--[[ output log disabled ]]
	return nil
end

-- [Editor Generated Lua] function define End;

return PlayCloseUI
