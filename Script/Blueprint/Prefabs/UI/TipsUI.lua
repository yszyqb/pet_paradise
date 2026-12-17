---@class TipsUI_C:UUserWidget
---@field background UImage
--Edit Below--
local TipsUI = { bInitDoOnce = false }

local UIAnimationManager = require('Script.Common.UI.UIAnimationManager')

local VISIBILITY = {
	VISIBLE = 0,
	HIDDEN = 1,
}

local TIPS_SLIDE_IN_PRESET = "TipsSlideIn"
local TIPS_SLIDE_OUT_PRESET = "TipsSlideOut"
local TIPS_ENTER_TRANSLATION = { X = 0, Y = -30 }
local TIPS_DEFAULT_VISIBLE_DURATION = 1.8
local TIPS_EXIT_DURATION = 0.18

-- Text widget names to try. Keep "text" first because the TipsUI blueprint is expected to expose it.
local TIPS_TEXT_WIDGET_NAMES = {
	"text",
	"Text",
	"tipsText",
	"TipsText",
	"TipsTextBlock",
	"TextBlock",
	"contentText",
	"ContentText",
	"messageText",
	"MessageText",
}

local function StopTipsAnimation(widget)
	if not widget then
		return
	end

	UIAnimationManager:Stop(widget, widget)
end

local function SetWidgetRenderState(widget, translation, opacity)
	if not widget then
		return
	end

	if widget.SetRenderTranslation then
		widget:SetRenderTranslation(translation or { X = 0, Y = 0 })
	end

	if widget.SetRenderOpacity then
		widget:SetRenderOpacity(opacity == nil and 1 or opacity)
	end
end

local function IsWidgetValid(widget)
	return widget and (not UE or UE.IsValid(widget))
end

local function IsTextWidget(widget)
	return IsWidgetValid(widget) and widget.SetText ~= nil
end

local function CacheTextWidget(self, widget, widgetName, source)
	if not IsTextWidget(widget) then
		return nil
	end

	self._tipsTextWidget = widget
	self._tipsTextWidgetName = widgetName
	self._tipsTextWidgetSource = source
	return widget
end

local function TryGetWidgetFromName(self, widgetName)
	if not self.GetWidgetFromName then
		return nil
	end

	local ok, widget = pcall(function()
		return self:GetWidgetFromName(widgetName)
	end)

	if ok then
		return widget
	end

	return nil
end

local function TryFindWidgetFromWidgetTree(self, widgetName)
	if not self.WidgetTree or not self.WidgetTree.FindWidget then
		return nil
	end

	local ok, widget = pcall(function()
		return self.WidgetTree:FindWidget(widgetName)
	end)

	if ok then
		return widget
	end

	return nil
end

local function GetTipsTextWidget(self)
	if IsWidgetValid(self._tipsTextWidget) then
		return self._tipsTextWidget, self._tipsTextWidgetName, self._tipsTextWidgetSource
	end

	for _, widgetName in ipairs(TIPS_TEXT_WIDGET_NAMES) do
		local widget = CacheTextWidget(self, self[widgetName], widgetName, "field")
		if widget then
			return widget, self._tipsTextWidgetName, self._tipsTextWidgetSource
		end
	end

	for _, widgetName in ipairs(TIPS_TEXT_WIDGET_NAMES) do
		local widget = CacheTextWidget(self, TryGetWidgetFromName(self, widgetName), widgetName, "GetWidgetFromName")
		if widget then
			return widget, self._tipsTextWidgetName, self._tipsTextWidgetSource
		end
	end

	for _, widgetName in ipairs(TIPS_TEXT_WIDGET_NAMES) do
		local widget = CacheTextWidget(self, TryFindWidgetFromWidgetTree(self, widgetName), widgetName, "WidgetTree.FindWidget")
		if widget then
			return widget, self._tipsTextWidgetName, self._tipsTextWidgetSource
		end
	end

	return nil
end

function TipsUI:Construct()
	self:LuaInit()
end

function TipsUI:LuaInit()
	if self.bInitDoOnce then
		return
	end

	self.bInitDoOnce = true
end

-- function TipsUI:Tick(MyGeometry, InDeltaTime)

-- end

function TipsUI:ClearPendingCleanupTimer()
	if self._tipsCleanupTimer then
		UGCGameSystem.ClearTimer(self, self._tipsCleanupTimer)
		self._tipsCleanupTimer = nil
	end
end

function TipsUI:ClearVisibleTimer()
	if self._tipsVisibleTimer then
		UGCGameSystem.ClearTimer(self, self._tipsVisibleTimer)
		self._tipsVisibleTimer = nil
	end
end

function TipsUI:FinalizeCleanup()
	self:ClearPendingCleanupTimer()
	self:ClearVisibleTimer()
	self._isClosingTips = false
	self._isGMDebugTips = false

	StopTipsAnimation(self)
	SetWidgetRenderState(self, { X = 0, Y = 0 }, 1)

	if self.SetVisibility then
		self:SetVisibility(VISIBILITY.HIDDEN)
	end

	local ownerController = self._ownerController
	self._ownerController = nil
	self._duration = nil

	if ownerController and ownerController.OnGMDebugTipsWidgetClosed then
		ownerController:OnGMDebugTipsWidgetClosed(self)
	end

	if self.RemoveFromViewport then
		self:RemoveFromViewport()
	end
end

-- 仅匹配 ClientNotifyWorkReward 的单次结算，其他提示沿用蓝图默认样式。
local function ApplyWorkReward(self, label, message)
	local pet, gold, exp = message:match("^【(.-)】完成一次打工，获得([%d%.]+)金币，([%d%.]+)经验$")
	if not pet then return message end
	local bg = self.background or TryGetWidgetFromName(self, "background")
	if not bg or not bg.Slot or not label.Slot then return message end
	local path = "Asset/UI/TutorialGuide/T_GuideSkip.T_GuideSkip"
	local plate = UGCObjectUtility.LoadObject(UGCGameSystem.GetUGCResourcesFullPath(path))
	if not plate then return message end

	local title = pet .. "  打工完成"
	local rewards = "金币 +" .. gold .. "    经验 +" .. exp
	-- 中文按全宽、数字按半宽估算，长名称和大额收益预留两端圆角。
	local function units(line)
		local _, wide = line:gsub("[\194-\244]", "")
		local _, narrow = line:gsub("[%z\1-\127]", "")
		return wide + narrow * 0.56
	end
	local font = label.Font
	font.Size = math.max(12, math.min(20, math.floor(248 / math.max(units(title), units(rewards)))))
	bg:SetBrushFromTexture(plate, false)
	bg.Slot:SetSize({X=420,Y=145})
	bg.Slot:SetPosition({X=-210,Y=-271})
	label.Slot:SetSize({X=344,Y=88})
	label.Slot:SetPosition({X=-172,Y=-242.5})
	label:SetFont(font)
	label:SetColorAndOpacity({SpecifiedColor={R=1,G=0.82,B=0.46,A=1},ColorUseRule=0})
	return title .. "\n" .. rewards
end

function TipsUI:Show(message, duration, ownerController)
	self._isGMDebugTips = true
	self._isClosingTips = false
	self._ownerController = ownerController
	self._duration = duration

	self:ClearPendingCleanupTimer()
	self:ClearVisibleTimer()
	StopTipsAnimation(self)

	local messageText = tostring(message or "")
	local textWidget, widgetName, widgetSource = GetTipsTextWidget(self)
	if textWidget then
		local ok, styled = pcall(ApplyWorkReward, self, textWidget, messageText)
		textWidget:SetText(ok and styled or messageText)
		--[[ output log disabled ]]





	else
		--[[ output log disabled ]]
	end

	if self.SetVisibility then
		-- 收益提示只负责展示，不能拦截 OpenShop 等底层界面的点击。
		self:SetVisibility(ESlateVisibility.HitTestInvisible)
	end

	SetWidgetRenderState(self, TIPS_ENTER_TRANSLATION, 0)
	UIAnimationManager:Apply(self, self, TIPS_SLIDE_IN_PRESET)

	local visibleDuration = tonumber(duration) or TIPS_DEFAULT_VISIBLE_DURATION
	if visibleDuration > 0 then
		self._tipsVisibleTimer = UGCGameSystem.SetTimer(self, function()
			self._tipsVisibleTimer = nil
			self:HideAndCleanup()
		end, visibleDuration, false)
	end
end

function TipsUI:HideAndCleanup(force)
	self:ClearVisibleTimer()
	self:ClearPendingCleanupTimer()
	StopTipsAnimation(self)

	if force then
		self:FinalizeCleanup()
		return
	end

	self._isClosingTips = true
	SetWidgetRenderState(self, { X = 0, Y = 0 }, 1)
	UIAnimationManager:Apply(self, self, TIPS_SLIDE_OUT_PRESET)

	self._tipsCleanupTimer = UGCGameSystem.SetTimer(self, function()
		self:FinalizeCleanup()
	end, TIPS_EXIT_DURATION, false)
end

function TipsUI:Destruct()
	self:ClearVisibleTimer()
	self:ClearPendingCleanupTimer()
	StopTipsAnimation(self)

	if self._ownerController and self._ownerController.OnGMDebugTipsWidgetClosed then
		self._ownerController:OnGMDebugTipsWidgetClosed(self)
	end
end

return TipsUI
