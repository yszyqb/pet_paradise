--- 原生和平 HUD 控件的收起工具（纯工具模块，不自己起定时器、不枚举对象、不输出调试信息）。
---
--- 用法：由某个 WidgetLayout 的 Lua 在 Construct 里取自己的子控件，交给 NativeHudHider.Collapse 收起；
--- 原生 HUD 会在武器/载具等状态变化时改写控件可见性，需要周期性再压一次，巡检由调用方自己起。
---
--- 收起口径：AddAdvancedCollapsedCount(w,1) + SetAdvancedCollapsed(true) 为官方强制折叠计数
---   （计数 > 0 时原生代码改写 Visibility 也压不回可见），再叠 SetVisibility / SetWidgetVisible / HideWidget。

local NativeHudHider = {}

local CollapsedOnce = {} -- 已加过强制折叠计数的控件（计数只加一次，避免无限累加）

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

--- 把控件彻底收起（首次调用加官方强制折叠计数，之后每次只压可见性）。
---@param Widget UWidget 目标控件
---@return boolean hit 是否至少一种方式成功
function NativeHudHider.Collapse(Widget)
	if not Widget then
		return false
	end

	local Hit = false

	if not CollapsedOnce[Widget] then
		local Ok = pcall(function()
			UUGCBlueprintFunctionLibrary.AddAdvancedCollapsedCount(Widget, 1)
		end)
		if Ok then
			CollapsedOnce[Widget] = true
			Hit = true
		end
		pcall(function()
			Widget:SetAdvancedCollapsed(true)
		end)
	end

	local Ok = pcall(function()
		Widget:SetVisibility(UE.ESlateVisibility.Collapsed)
	end)
	if Ok then
		Hit = true
	end

	Ok = pcall(function()
		UGCWidgetUtility.SetWidgetVisible(Widget, false)
	end)
	if Ok then
		Hit = true
	end

	Ok = pcall(function()
		UGCWidgetUtility.HideWidget(Widget)
	end)
	if Ok then
		Hit = true
	end

	return Hit
end

return NativeHudHider
