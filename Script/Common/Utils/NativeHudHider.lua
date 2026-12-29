--- 原生和平 HUD 控件的收起工具（纯工具模块，不自己起定时器、不枚举对象、不输出调试信息）。
---
--- 用法：由某个 WidgetLayout 的 Lua 在 Construct 里取自己的子控件，交给 NativeHudHider.Collapse 收起；
--- 原生 HUD 会在武器/载具等状态变化时改写控件可见性，需要周期性再压一次，巡检由调用方自己起。
---
--- 收起口径：使用控件自身的 SetAdvancedCollapsed(true)（无 uint8 下溢风险）与成对门禁的
---   UGCWidgetUtility.HideWidget / ShowWidget（避免 HiddenLayer 无限累加），再叠 SetVisibility / SetWidgetVisible。
---   不访问本引擎不存在的全局 UUGCBlueprintFunctionLibrary。

local NativeHudHider = {}

local CollapsedOnce = {} -- 已执行 SetAdvancedCollapsed(true) 的控件（避免重复设置）
local HiddenLayerOnce = {} -- 已执行 HideWidget(+1 HiddenLayer) 的控件（保证最多 +1 并成对 ShowWidget -1）

local function IsHiddenVisibility(vis)
	if vis == 1 or vis == 2 then
		return true
	end
	if UE and UE.ESlateVisibility then
		if vis == UE.ESlateVisibility.Collapsed or vis == UE.ESlateVisibility.Hidden then
			return true
		end
	end
	if ESlateVisibility then
		if vis == ESlateVisibility.Collapsed or vis == ESlateVisibility.Hidden then
			return true
		end
	end
	return false
end

--- 在布局/控件里按名找子控件。
---@param Owner UUserWidget|UWidgetTree 宿主
---@param Name string 控件名
---@return UWidget|nil
function NativeHudHider.FindChild(Owner, Name)
	if not Owner or not Name then
		return nil
	end

	local Widget = nil

	local Ok = pcall(function()
		Widget = Owner[Name]
	end)
	if Ok and Widget then
		return Widget
	end

	Ok = pcall(function()
		if Owner.GetWidgetFromName then
			Widget = Owner:GetWidgetFromName(Name)
		end
	end)
	if Ok and Widget then
		return Widget
	end

	pcall(function()
		local Tree = Owner.WidgetTree
		if Tree and Tree.FindWidget then
			Widget = Tree.FindWidget(Name)
		end
	end)
	return Widget
end

--- 把控件彻底收起（幂等：SetAdvancedCollapsed 与 HideWidget 各自最多执行一次）。
---@param Widget UWidget 目标控件
---@return boolean hit 是否至少一种方式成功
function NativeHudHider.Collapse(Widget)
	if not Widget then
		return false
	end

	local Hit = false

	if not CollapsedOnce[Widget] then
		local Ok = pcall(function()
			if Widget.SetAdvancedCollapsed then
				Widget:SetAdvancedCollapsed(true)
			end
		end)
		if Ok and Widget.SetAdvancedCollapsed then
			CollapsedOnce[Widget] = true
			Hit = true
		end
	end

	local Ok = pcall(function()
		local vis = (UE and UE.ESlateVisibility and UE.ESlateVisibility.Collapsed) or (ESlateVisibility and ESlateVisibility.Collapsed) or 1
		Widget:SetVisibility(vis)
	end)
	if Ok then
		Hit = true
	end

	Ok = pcall(function()
		if UGCWidgetUtility and UGCWidgetUtility.SetWidgetVisible then
			UGCWidgetUtility.SetWidgetVisible(Widget, false)
		end
	end)
	if Ok then
		Hit = true
	end

	if not HiddenLayerOnce[Widget] then
		local hideOk = pcall(function()
			if UGCWidgetUtility and UGCWidgetUtility.HideWidget then
				UGCWidgetUtility.HideWidget(Widget)
			end
		end)
		if hideOk and UGCWidgetUtility and UGCWidgetUtility.HideWidget then
			HiddenLayerOnce[Widget] = true
			Hit = true
		end
	end

	return Hit
end

--- 恢复此前通过 Collapse 收起的控件（成对解除 SetAdvancedCollapsed 并扣减 HiddenLayer，清理缓存保证可重入）。
---@param Widget UWidget 目标控件
---@param prevVisibility any 进入前记录的 Visibility（可为 nil）
---@return boolean hit
function NativeHudHider.Restore(Widget, prevVisibility)
	if not Widget then
		return false
	end

	if CollapsedOnce[Widget] or (prevVisibility ~= nil and not IsHiddenVisibility(prevVisibility)) then
		CollapsedOnce[Widget] = nil
		pcall(function()
			if Widget.SetAdvancedCollapsed then
				Widget:SetAdvancedCollapsed(false)
			end
		end)
	end

	if HiddenLayerOnce[Widget] then
		HiddenLayerOnce[Widget] = nil
		pcall(function()
			if UGCWidgetUtility and UGCWidgetUtility.ShowWidget then
				UGCWidgetUtility.ShowWidget(Widget)
			end
		end)
	end

	if prevVisibility ~= nil then
		pcall(function()
			Widget:SetVisibility(prevVisibility)
		end)
		if not IsHiddenVisibility(prevVisibility) then
			pcall(function()
				if UGCWidgetUtility and UGCWidgetUtility.SetWidgetVisible then
					UGCWidgetUtility.SetWidgetVisible(Widget, true)
				end
			end)
		end
	end

	return true
end

--- 温和临时隐藏常驻原生容器（仅改 Visibility，不碰 SetAdvancedCollapsed 与 HideWidget，避免与 WidgetLayout 的 uint8 计数或 UISlot 隐藏层冲突）。
---@param Widget UWidget 目标控件
---@return boolean hit
function NativeHudHider.CollapseTemporary(Widget)
	if not Widget then
		return false
	end
	local ok = pcall(function()
		local vis = (UE and UE.ESlateVisibility and UE.ESlateVisibility.Collapsed) or (ESlateVisibility and ESlateVisibility.Collapsed) or 1
		Widget:SetVisibility(vis)
	end)
	return ok == true
end

--- 温和恢复由 CollapseTemporary 隐藏的常驻原生容器。
---@param Widget UWidget 目标控件
---@param prevVisibility any 进入前记录的 Visibility
---@return boolean hit
function NativeHudHider.RestoreTemporary(Widget, prevVisibility)
	if not Widget then
		return false
	end
	if prevVisibility ~= nil then
		local ok = pcall(function()
			Widget:SetVisibility(prevVisibility)
		end)
		return ok == true
	end
	return true
end

--- 重置内部折叠与隐藏层记录（仅离线单元测试使用）
function NativeHudHider._ResetForTest()
	CollapsedOnce = {}
	HiddenLayerOnce = {}
end

return NativeHudHider
