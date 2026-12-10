---@class RenWuLan_C:UUserWidget
---@field Image_122 UImage
---@field Image_123 UImage
---@field Image_124 UImage
---@field Image_125 UImage
---@field Image_126 UImage
---@field Image_144 UImage
---@field Image_145 UImage
---@field Image_DayWorkRedDot UImage
---@field Image_PerfectWorkRedDot UImage
--Edit Below--
local RenWuLan = { bInitDoOnce = false }
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）

--- 任务列表容器：只负责「把父页面给的 7 行数据画出来」，不再自己切页面。
--- 页签切换与任务数据全部由父页面 RenWu_1 驱动，本文件不持有任何任务规则。

--- 7 行底图控件名，顺序即列表顺序（行距 104，行高 91）。
local ROW_IMAGE_NAMES = {
	"Image_122", "Image_123", "Image_124", "Image_125", "Image_126", "Image_144", "Image_145",
}
--- 7 行标题控件名，与 ROW_IMAGE_NAMES 一一对应。
local ROW_TEXT_NAMES = {
	"TextBlock_108", "TextBlock_0", "TextBlock_Row3", "TextBlock_Row4", "TextBlock_Row5", "TextBlock_Row6", "TextBlock_Row7",
}
--- 行内红点控件名（第 1 行每日打工、第 2 行每日完美打工），其余行没有红点。
local ROW_RED_DOT_NAMES = { "Image_DayWorkRedDot", "Image_PerfectWorkRedDot" }
local ROW_COUNT = 7 -- 列表最多展示 7 行（与设计稿一致，第 8 行起需要改 ScrollBox）

--- 已领取置灰素材与字色（与网页稿 .row.is-done 一致：条去色并压暗到 0.75、文字 #35434A）。
--- 底图不靠运行时算色，直接换成预先生成好的灰版贴图，保证真去色（UMG 没有 CSS filter）。
local NORMAL_BAR_TEXTURE = 'Asset/UI/TaskList/TaskListItem.TaskListItem'
local CLAIMED_BAR_TEXTURE = 'Asset/UI/TaskList/TaskListItemGray.TaskListItemGray'
local NORMAL_TEXT_HEX = "4A5C5E" -- 未领取标题色，与蓝图静态值一致。
local CLAIMED_TEXT_HEX = "35434A" -- 已领取标题色。

local BAR_TEXTURE_CACHE = {} -- 贴图路径 → UObject，避免每次刷新都 LoadObject。

function RenWuLan:Construct()
	self:LuaInit();
	self:InitMotion()
	self:BindRowClicks()
end

-- [Editor Generated Lua] function define Begin:
function RenWuLan:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	-- [Editor Generated Lua] BindingEvent End;
end
-- [Editor Generated Lua] function define End;

--- 动效初始化：面板入场缓动 + 任务条目错峰入场。
function RenWuLan:InitMotion()
	UIMotionKit.PlayPanelOpen(self, self)
	UIMotionKit.PlayListStagger(self, { self.Image_122, self.Image_123, self.Image_124, self.Image_125, self.Image_126 })
end

--- 绑定 7 行的点击事件：点击只通知父页面选中该行，不再销毁重建整页。
--- @return nil
function RenWuLan:BindRowClicks()
	if self.bRowClickBound then
		return
	end
	self.bRowClickBound = true
	for Index = 1, ROW_COUNT do
		local RowWidget = self:ResolveWidget(ROW_IMAGE_NAMES[Index]) -- 该行底图控件。
		local MouseDownEvent = RowWidget and RowWidget.OnMouseButtonDownEvent or nil
		if MouseDownEvent and MouseDownEvent.Bind then
			MouseDownEvent:Bind(function(Self, MyGeometry, MouseEvent, ReturnValue)
				Self:HandleRowClicked(Index)
				return nil
			end, self)
		else
			ugcprint("【RenWuLan+BindRowClicks】错误: 行控件缺失或事件不可用, Index=" .. tostring(Index) .. ", Widget=" .. tostring(RowWidget))
		end
	end
end

--- 行点击：只有可点击的行才转发给父页面。
--- @param Index number 行号（1 起）
--- @return nil
function RenWuLan:HandleRowClicked(Index)
	local Row = self.RowStates and self.RowStates[Index] or nil -- 该行的显示数据。
	if not Row then
		return
	end
	local Parent = self.ParentWidget -- 父页面 RenWu_1，由父页面在 LuaInit 时注入。
	if Parent and Parent.OnTaskRowClicked then
		Parent:OnTaskRowClicked(Index)
	end
end

--- 取消列表入场动效：父页面切换页签/重绘后立刻调用，把面板与所有行直接落到最终态。
--- 只复位渲染属性（缩放/位移/透明度），不碰任何业务数据。
--- @return nil
function RenWuLan:CancelEnterMotion()
	UIMotionKit.StopAll(self)
	UIMotionKit.ResetWidgetRender(self)
	for _, WidgetName in ipairs(ROW_IMAGE_NAMES) do
		local RowWidget = self:ResolveWidget(WidgetName)
		if RowWidget then
			UIMotionKit.ResetWidgetRender(RowWidget)
		end
	end
	for _, WidgetName in ipairs(ROW_TEXT_NAMES) do
		local TextWidget = self:ResolveWidget(WidgetName)
		if TextWidget then
			UIMotionKit.ResetWidgetRender(TextWidget)
		end
	end
end

--- 取控件：优先用 UMG 变量字段，取不到时回退到按控件名查找，并缓存到字段。
--- 新增的行标题控件不是蓝图变量，必须依赖这条回退路径。
--- @param WidgetName string 控件名
--- @return UWidget|nil 控件
function RenWuLan:ResolveWidget(WidgetName)
	local Widget = self[WidgetName] -- UMG 变量字段直接命中。
	if Widget then
		return Widget
	end
	if self.GetWidgetFromName then
		local queryOk, FoundWidget = pcall(function() -- 按控件名查找的结果，避免接口缺失直接抛错。
			return self:GetWidgetFromName(WidgetName)
		end)
		if queryOk and FoundWidget then
			self[WidgetName] = FoundWidget -- 缓存到字段，后续刷新不再重复查找。
			return FoundWidget
		end
	end
	return nil
end

--- 切换条目底图贴图（未领取 / 已领取灰版），带路径缓存。
--- @param BarWidget UImage 条目底图控件
--- @param RelativePath string 贴图资源相对路径
--- @return nil
function RenWuLan:SetItemBarTexture(BarWidget, RelativePath)
	if not BarWidget or not RelativePath then
		return
	end
	local Texture = BAR_TEXTURE_CACHE[RelativePath] -- 缓存命中直接复用。
	if not Texture then
		local FullPath = UGCGameSystem.GetUGCResourcesFullPath(RelativePath)
		Texture = UGCObjectUtility.LoadObject(FullPath)
		BAR_TEXTURE_CACHE[RelativePath] = Texture
	end
	if Texture then
		BarWidget:SetBrushFromTexture(Texture, false)
	end
end

--- 取单个行对应的控件组（越界返回 nil）。
--- @param Index number 行号（1 起）
--- @return UImage|nil RowWidget, UTextBlock|nil TextWidget, UImage|nil RedDotWidget
function RenWuLan:GetRowWidgets(Index)
	if Index < 1 or Index > ROW_COUNT then
		return nil, nil, nil
	end
	local RedDotName = ROW_RED_DOT_NAMES[Index] -- 只有前两行有红点控件。
	return self:ResolveWidget(ROW_IMAGE_NAMES[Index]),
		self:ResolveWidget(ROW_TEXT_NAMES[Index]),
		RedDotName and self:ResolveWidget(RedDotName) or nil
end

--- 应用「已领取」外观：底图换灰版 + 标题压暗；未领取时还原。
--- 只在状态变化时真正写一遍，避免每次属性同步都重复加载贴图。
--- @param Index number 行号（1 起）
--- @param bClaimed boolean 是否已领取（新手页签里表示"已完成"）
--- @return nil
function RenWuLan:ApplyRowStyle(Index, bClaimed)
	if not self.RowStyleState then
		self.RowStyleState = {}
	end
	if self.RowStyleState[Index] == bClaimed then
		return
	end
	self.RowStyleState[Index] = bClaimed

	local RowWidget, TextWidget = self:GetRowWidgets(Index) -- 该行的底图与标题。
	if RowWidget then
		self:SetItemBarTexture(RowWidget, bClaimed and CLAIMED_BAR_TEXTURE or NORMAL_BAR_TEXTURE)
	end
	if TextWidget and TextWidget.SetColorRGBStr then
		TextWidget:SetColorRGBStr(bClaimed and CLAIMED_TEXT_HEX or NORMAL_TEXT_HEX)
	end
end

--- 用父页面给的行数据重画整个列表。
--- @param Rows table 行数据数组，元素字段：Name 标题、Claimable 是否可领取（亮红点）、Claimed 是否已完成（置灰）
--- @return nil
function RenWuLan:ApplyRows(Rows)
	self.RowStates = Rows or {}
	for Index = 1, ROW_COUNT do
		local Row = self.RowStates[Index] -- 该行的显示数据，nil 表示这一行不显示。
		local RowWidget, TextWidget, RedDotWidget = self:GetRowWidgets(Index)
		local bVisible = Row ~= nil

		if RowWidget then
			RowWidget:SetVisibility(bVisible and ESlateVisibility.Visible or ESlateVisibility.Collapsed)
		end
		if TextWidget then
			TextWidget:SetText(bVisible and tostring(Row.Name or "") or "")
			-- 标题不参与点击命中，点击要落到下面的行底图上。
			TextWidget:SetVisibility(bVisible and ESlateVisibility.HitTestInvisible or ESlateVisibility.Collapsed)
		end
		if RedDotWidget then
			local bRedDot = bVisible and Row.Claimable == true -- 只有"已达成且未领取"才亮红点。
			-- 红点不参与点击命中，避免挡住条目本身的点击事件。
			RedDotWidget:SetVisibility(bRedDot and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed)
		end
		self:ApplyRowStyle(Index, bVisible and Row.Claimed == true)
	end
end

--- 销毁时释放本界面动效句柄，避免控件销毁后 Tween 回调悬挂。
function RenWuLan:Destruct()
	UIMotionKit.Release(self)
end

return RenWuLan
