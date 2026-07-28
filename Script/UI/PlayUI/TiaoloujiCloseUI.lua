---@class TiaoloujiCloseUI_C:UUserWidget
---@field CloseBtn UButton
---@field CloseText UTextBlock
--Edit Below--
local TiaoloujiCloseUI = { bInitDoOnce = false }
local RidePetSelector = require("Script.Common.Ride.RidePetSelector")

function TiaoloujiCloseUI:Construct()
	ugcprint("[TiaoloujiCloseUI] Construct被调用")

	self:LuaInit();

	-- 绑定关闭按钮
	self.CloseBtn.OnClicked:Add(self.OnCloseBtnClicked, self);
	ugcprint("[TiaoloujiCloseUI] 按钮事件已绑定")

	-- 标记运行中，离开触发区域时保留UI
	self.bWheelActive = true

	-- 向触发盒注册自己
	if self.TriggerOwner then
		self.TriggerOwner.CloseUI = self
		ugcprint("[TiaoloujiCloseUI] 已向触发盒注册")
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
	ugcprint("[TiaoloujiCloseUI] OnCloseBtnClicked")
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
		ugcprint("[TiaoloujiCloseUI] 已清理TriggerOwner引用")
	end

	-- 清理宠物选择
	ugcprint(string.format("[TiaoloujiCloseUI] 清理宠物选择 - 当前已选: %s", tostring(_G._RideSelectedPet)))
	RidePetSelector.ClearSelection()
	RidePetSelector.ClosePetChoiceUI()
	ugcprint("[TiaoloujiCloseUI] 宠物选择已清理")

	-- 调用RPC离开跳楼机（减计数）
	UnrealNetwork.CallUnrealRPC(PC, PC, "KHDRPC_Call", "ServerRPC_LeaveTiaolouji")
	ugcprint("[TiaoloujiCloseUI] 已调用ServerRPC_LeaveTiaolouji")

	-- 销毁自身UI
	self:RemoveFromParent()
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("[TiaoloujiCloseUI] UI已销毁")
	return nil
end

-- [Editor Generated Lua] function define End;

return TiaoloujiCloseUI
