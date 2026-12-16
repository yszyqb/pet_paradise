---@class TiaoloujiCloseUI_C:UUserWidget
---@field CloseBtn UButton
---@field CloseText UTextBlock
--Edit Below--
local TiaoloujiCloseUI = { bInitDoOnce = false }
local RidePetSelector = require("Script.Common.Ride.RidePetSelector")

function TiaoloujiCloseUI:Construct()
	pcall(require("Script.Common.UI.UIMotionKit").BindHudButton, self, self.CloseBtn, self)
	--[[ output log disabled ]]

	self:LuaInit();

	-- 绑定关闭按钮
	self.CloseBtn.OnClicked:Add(self.OnCloseBtnClicked, self);
	--[[ output log disabled ]]

	-- 标记运行中，离开触发区域时保留UI
	self.bWheelActive = true

	-- 向触发盒注册自己
	if self.TriggerOwner then
		self.TriggerOwner.CloseUI = self
		--[[ output log disabled ]]
	end
end

-- [Editor Generated Lua] function define Begin:
function TiaoloujiCloseUI:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;

	-- [Editor Generated Lua] BindingEvent Begin:
	-- [Editor Generated Lua] BindingEvent End;
end

function TiaoloujiCloseUI:GetPlayerController()
	return UGCGameSystem.GetLocalPlayerController()
end

function TiaoloujiCloseUI:OnCloseBtnClicked()
	--[[ output log disabled ]]
	local PC = self:GetPlayerController()
	if not PC then
		ugcprint("[TiaoloujiCloseUI] 获取PlayerController失败")
		return nil
	end

	-- 清理触发盒引用
	if self.TriggerOwner then
		self.TriggerOwner.CloseUI = nil
		self.TriggerOwner.PlayUI = nil
		self.TriggerOwner = nil
		--[[ output log disabled ]]
	end

	-- 清理宠物选择
	--[[ output log disabled ]]
	RidePetSelector.ClearSelection()
	RidePetSelector.ClosePetChoiceUI()
	--[[ output log disabled ]]

	-- 调用RPC离开跳楼机（减计数）
	UnrealNetwork.CallUnrealRPC(PC, PC, "KHDRPC_Call", "ServerRPC_LeaveTiaolouji")
	--[[ output log disabled ]]

	-- 销毁自身UI
	self:RemoveFromParent()
	UGCWidgetManagerSystem.DestroyWidget(self)
	--[[ output log disabled ]]
	return nil
end

-- [Editor Generated Lua] function define End;

return TiaoloujiCloseUI
