---@class Work_C:ObjectPositionWidget
---@field Txt_Rich UUTRichTextBlock
--Edit Below--
local Work_C = { bInitDoOnce = false, TargetWorkArea = nil }
local WorkAreaSystem = require("Script.Common.Utils.WorkAreaSystem") -- v5 打工区配置（区名/掉落）

--- 打工区 3DUI 最大显示距离（厘米）
--- 必须写到 ParamInfo.MaxShowDistance，这是 ObjectPositionWidget 真正的显示距离字段
local WORK_UI_MAX_SHOW_DISTANCE = 3000

--- 打工区等级 → 显示名 / 符号 / 主色 / 浅色(符号) / 阴影色
--- 数据取自工程旧资源 Works/Work_2 ~ Work_12 的富文本原稿，符号与配色都是原稿里的，不是自拟
local WORK_AREA_TIERS = {
	[1] = { name = "初级打工区", symbol = "◇", color = "66FFD1", light = "A8FFE0", shadow = "1B6B5A" },
	[2] = { name = "入门打工区", symbol = "☆", color = "47E6FF", light = "B8F7FF", shadow = "145B70" },
	[3] = { name = "进阶打工区", symbol = "✦", color = "5BA8FF", light = "B8D8FF", shadow = "1F3F7A" },
	[4] = { name = "精英工作区", symbol = "✧", color = "A978FF", light = "D7C2FF", shadow = "43247A" },
	[5] = { name = "高级打工区", symbol = "❀", color = "FF72C8", light = "FFC2E6", shadow = "7A275E" },
	[6] = { name = "资深打工区", symbol = "◆", color = "FF6F8F", light = "FFB8C8", shadow = "7A263D" },
	[7] = { name = "专家打工区", symbol = "✺", color = "FF9A45", light = "FFCF9A", shadow = "7A3A16" },
	[8] = { name = "大师打工区", symbol = "★", color = "FF8B45", light = "FFC28A", shadow = "7A3315" },
	[9] = { name = "宗师打工区", symbol = "✹", color = "D66AFF", light = "EDB8FF", shadow = "5B1F7A" },
	[10] = { name = "王者打工区", symbol = "◆", color = "FF4FB8", light = "FFA8DD", shadow = "7A1755" },
	[11] = { name = "至尊打工区", symbol = "★", color = "FF5A36", light = "FFB39E", shadow = "8A1E0D" },
	[12] = { name = "至尊打工区", symbol = "★", color = "FF5A36", light = "FFB39E", shadow = "8A1E0D" },
}
--- 等级取不到时的兜底显示
local WORK_AREA_DEFAULT = { name = "打工区", symbol = "◇", color = "E8E8E8", light = "FFFFFF", shadow = "333333" }

--- 富文本字体资源：与宠物名/称号 3DUI 用的是同一个（Roboto，CJK 与符号由 DroidSansFallback 回退）
local RICH_FONT_SRC = "/Engine/EngineFonts/Roboto.Roboto"

--- 四条文本的字号 / 颜色（对齐 4 张底图：牌匾是奶油底用深褐字，三条棕底用米白/金字）
local AREA_TEXT_SIZE = 22
local AREA_TEXT_COLOR = "4C2C19"
local GOLD_TEXT_SIZE = 17
local GOLD_TEXT_COLOR = "FFF1AB"
local VALUE_TEXT_SIZE = 17
local VALUE_TEXT_COLOR = "FFF9EF"
local DROP_TEXT_SIZE = VALUE_TEXT_SIZE
local DROP_WIDTH, DROP_HEIGHT = 340, 64
local DROP_TOP = 175
local DROP_TEXT_COLOR = "FFF8EB"
local BAR_TEXT_SHADOW = "3A1400"
local BAR_TEXT_SHADOW_OFFSET = "1;1"

--- 读取非蓝图变量控件（数值控件由 UMG 侧新增，未声明为蓝图变量）
--- @param self Work_C
--- @param widgetName string 控件名
--- @return UWidget|nil
local function GetChildWidget(self, widgetName)
	local widget = nil
	local ok, result = pcall(function()
		return self:GetWidgetFromName(widgetName)
	end)
	if ok then
		widget = result
	end
	if not widget then
		local okFind, found = pcall(function()
			return self.WidgetTree:FindWidget(widgetName)
		end)
		if okFind then
			widget = found
		end
	end
	return widget
end

--- 缓存控件查找（每帧/每秒刷新时不重复走 FindWidget）
--- @param self Work_C
--- @param widgetName string
--- @return UWidget|nil
local function GetCachedWidget(self, widgetName)
	if self._WorkWidgetCache == nil then
		self._WorkWidgetCache = {}
	end
	local cached = self._WorkWidgetCache[widgetName]
	if cached ~= nil then
		return cached
	end
	local widget = GetChildWidget(self, widgetName)
	if widget ~= nil then
		self._WorkWidgetCache[widgetName] = widget
	end
	return widget
end

--- 数字格式化：整数去掉小数点，非整数保留一位小数（金币 250.0 → 250）
--- @param value number|string|nil
--- @return string
local function FormatNumber(value)
	local num = tonumber(value) or 0
	if num == math.floor(num) then
		return string.format("%d", num)
	end
	return string.format("%.1f", num)
end

--- 生成一段富文本（统一字体；shadow 传 6 位 RGB，自动补 FF 透明度；不传 shadow 则不加阴影）
--- @param text string 文本
--- @param size number 字号
--- @param color string 前景色 RRGGBB
--- @param shadow string|nil 阴影色 RRGGBB
--- @param shadowOffset string|nil 阴影偏移 "X;Y"
--- @return string
local function BuildFontTag(text, size, color, shadow, shadowOffset)
	if shadow == nil then
		return string.format(
			'<font src="%s" size="%d" color="%s">%s</>',
			RICH_FONT_SRC,
			size,
			color,
			text
		)
	end
	return string.format(
		'<font src="%s" size="%d" color="%s" use_shadow="1" shadow_color="%sFF" shadow_offset="%s">%s</>',
		RICH_FONT_SRC,
		size,
		color,
		shadow,
		shadowOffset or "1;1",
		text
	)
end

--- 区域名：v5 配置优先（"11区·星辰矿场"），老区回落到等级称呼
--- @param targetActor AActor|nil
--- @param cfg table|nil WorkAreaConfig 区域配置
--- @return string
local function BuildAreaName(targetActor, cfg)
	if cfg ~= nil and cfg.DisplayName ~= nil and cfg.DisplayName ~= "" then
		return cfg.DisplayName
	end
	local level = 0
	if targetActor then
		level = tonumber(targetActor.Level) or 0
	end
	local tier = WORK_AREA_TIERS[level] or WORK_AREA_DEFAULT
	return tier.name
end

--- 材料掉落两行文本（最多两条，按配置顺序）；无配置返回 nil
--- @param cfg table|nil
--- @return string|nil
local function BuildDropText(cfg)
	if cfg == nil or type(cfg.Drops) ~= "table" or #cfg.Drops == 0 then
		return nil
	end
	local lines = {}
	for _, drop in ipairs(cfg.Drops) do
		local itemName = drop.ItemName or tostring(drop.ItemID)
		local item = string.format("%s ×%d", itemName, drop.Count)
		local chance = string.format("   %d%%", drop.ChancePercent)
		lines[#lines + 1] = BuildFontTag(item, DROP_TEXT_SIZE, DROP_TEXT_COLOR, BAR_TEXT_SHADOW, BAR_TEXT_SHADOW_OFFSET)
			.. BuildFontTag(chance, DROP_TEXT_SIZE, GOLD_TEXT_COLOR, BAR_TEXT_SHADOW, BAR_TEXT_SHADOW_OFFSET)
	end
	return table.concat(lines, "\n")
end

--- 设置控件显隐（1 = Collapsed，0 = Visible）
--- @param widget UWidget|nil
--- @param collapsed boolean
local function SetWidgetCollapsed(widget, collapsed)
	if widget == nil then
		return
	end
	local target = collapsed and 1 or 0
	local ok = pcall(function()
		widget.Visibility = target
	end)
	if not ok then
		pcall(function()
			widget:SetVisibility(target)
		end)
	end
end

--- 写入一条文本（内容没变就不重设，避免每秒重排）
--- @param self Work_C
--- @param widgetName string 控件名
--- @param text string 富文本
--- @return boolean
local function SetWorkText(self, widgetName, text)
	local widget = GetCachedWidget(self, widgetName)
	if widget == nil then
		return false
	end
	if self._LastWorkTexts == nil then
		self._LastWorkTexts = {}
	end
	if self._LastWorkTexts[widgetName] == text then
		return true
	end
	local ok = pcall(function()
		widget:SetText(text)
	end)
	if not ok then
		return false
	end
	if widgetName == "Txt_Drop" then
		-- 等 Slate 完成排版后再读尺寸。首帧按默认富文本行高保守缩放。
		self._DropMeasure = 3
		pcall(function() widget:SetRenderScale({X=0.7,Y=0.7}) end)
	end
	self._LastWorkTexts[widgetName] = text
	return true
end

--- 安全设置引擎侧显示距离参数
--- @param self Work_C
local function ApplyShowDistanceParams(self)
	local ok = pcall(function()
		-- ObjectPositionWidget 官方参数：MaxShowDistance 控制超出距离后隐藏
		if self.ParamInfo then
			self.ParamInfo.MaxShowDistance = WORK_UI_MAX_SHOW_DISTANCE
			self.ParamInfo.BOutScreenHide = true
			self.ParamInfo.BBeOcclusionHide = true
		end
		-- DistanceThreshold 仅用于跨阈值事件，保持与显示距离一致，避免误导
		self.DistanceThreshold = WORK_UI_MAX_SHOW_DISTANCE
	end)
	return ok
end

--- 从目标打工区读取并刷新 3DUI 四条文本（区域 / 金币 / 经验 / 材料掉落）
--- @param self Work_C
local function RefreshWorkTexts(self)
	local targetActor = self.TargetWorkArea
	if not targetActor then
		local okGet, got = pcall(function()
			return self:GetTargetActor()
		end)
		if okGet then
			targetActor = got
			self.TargetWorkArea = got
		end
	end

	local cfg = nil
	local level = 0
	local gold = 0
	local exp = 0
	if targetActor then
		-- Level 字段为空时用 GameAttribute 兜底，并回写字段供后续 Tick 直接使用
		if targetActor.Level == nil then
			local okLevel, levelResult = pcall(function()
				return UGCAttributeSystem.GetGameAttributeValue(targetActor, "Level")
			end)
			targetActor.Level = (okLevel and levelResult ~= nil) and levelResult or 0
		end
		level = tonumber(targetActor.Level) or 0
		gold = targetActor.BaseWorkGold or 0
		exp = targetActor.BaseWorkExp or 0
		local areaId = nil
		local okArea = pcall(function()
			areaId = targetActor.AreaId
		end)
		if okArea and areaId ~= nil then
			cfg = WorkAreaSystem.GetAreaConfig(areaId)
		end
	end

	-- v5 区按配置表展示（蓝图实例上的 BaseWorkGold/BaseWorkExp 可能还没按 v5 校正）
	if cfg ~= nil then
		gold = cfg.BaseGold
		exp = cfg.BaseExp
	end

	-- 1) 区域名（牌匾）：深褐字，奶油底不加阴影
	local name = BuildAreaName(targetActor, cfg)
	local index, label = name:match("^(%d+区)·(.+)$")
	local title = BuildFontTag(name, AREA_TEXT_SIZE, AREA_TEXT_COLOR)
	if index and label then
		title = BuildFontTag(index .. " · ", 18, "875122") .. BuildFontTag(label, AREA_TEXT_SIZE, AREA_TEXT_COLOR)
	end
	SetWorkText(self, "Txt_Rich", title)
	-- 2) 金币：金币图标已在底图上，这里只放数值
	SetWorkText(self, "Txt_Gold", BuildFontTag(FormatNumber(gold), GOLD_TEXT_SIZE, GOLD_TEXT_COLOR,
		BAR_TEXT_SHADOW, BAR_TEXT_SHADOW_OFFSET))
	-- 3) 经验：底图无图标，带「经验」前缀
	SetWorkText(self, "Txt_Exp", BuildFontTag("经验 " .. FormatNumber(exp), VALUE_TEXT_SIZE, VALUE_TEXT_COLOR,
		BAR_TEXT_SHADOW, BAR_TEXT_SHADOW_OFFSET))
	-- 4) 材料掉落：两行，无配置则整条收起
	local dropText = BuildDropText(cfg)
	if dropText ~= nil then
		SetWorkText(self, "Txt_Drop", dropText)
	end
	local hasDrop = dropText ~= nil
	if self._ShownWorkDrops ~= hasDrop then
		local panel = GetCachedWidget(self, "Img_Drop")
		local text = GetCachedWidget(self, "Txt_Drop")
		SetWidgetCollapsed(panel, not hasDrop)
		SetWidgetCollapsed(text, not hasDrop)
		if panel and text then self._ShownWorkDrops = hasDrop end
	end
end

-- 保留工作牌原金饰与金币图标。加深承托底、给两条掉落留足行高。
local function StyleWorkBars(self)
	for _, name in ipairs({"Img_Gold", "Img_Exp", "Img_Drop"}) do
		local w = GetCachedWidget(self, name)
		if w then
			pcall(function() w:SetColorAndOpacity({R=0.64,G=0.72,B=0.84,A=1}) end)
		end
	end
	local bg = GetCachedWidget(self, "Img_Drop")
	local label = GetCachedWidget(self, "Txt_Drop")
	if bg and label then
		bg.Slot:SetSize({X=DROP_WIDTH, Y=DROP_HEIGHT})
		label.Slot:SetPosition({X=DROP_WIDTH/2, Y=DROP_TOP+DROP_HEIGHT/2})
		label:SetRenderTransformPivot({X=0.5,Y=0.5})
	end
end

function Work_C:Construct()
	pcall(StyleWorkBars, self)
	local ok = pcall(function()
		ApplyShowDistanceParams(self)
		self:SetRenderTransformPivot({ X = 0.5, Y = 0.5 })
	end)
	if not ok then
		-- 保持静默：参数失败不影响显示
	end
end

--- ObjectPositionWidget 初始化完成回调：绑定目标打工区并刷新文本
--- 注意：不要在这里/Tick 里手动 SetVisibility，会与引擎 Event_UpdateVisibility 抢控制权，
--- 导致"镜头转过来闪一下全显示然后消失"或"靠近了也不显示"
function Work_C:Event_InitParamEnd()
	local ok = pcall(function()
		-- 再次确保显示距离写入（InitParam 后 ParamInfo 可能被引擎刷新）
		ApplyShowDistanceParams(self)
		self.TargetWorkArea = self:GetTargetActor()
		RefreshWorkTexts(self)
	end)
	if not ok then
		-- 保持静默
	end
end

-- 自动尺寸的富文本在不同设备上可能使用不同的回退字体。只缩小，不放大。
local function FitDrop(self)
	local label = GetCachedWidget(self, "Txt_Drop")
	local size = label:GetDesiredSize()
	if size.X > 0 and size.Y > 0 then
		local scale = math.min(1, (DROP_WIDTH-32)/size.X, (DROP_HEIGHT-10)/size.Y)
		label:SetRenderScale({X=scale,Y=scale})
	end
end

-- 引擎只检查锚点。用牌匾的实际像素尺寸还原整块标牌边界，兼容 DPI 和窗口偏移。
-- 不切换 Visibility，避免离屏以后 Tick 停止，导致转回视野也不再显示。
local function CheckPlateBounds(self)
	local k = UGCWidgetUtility or UGCWidgetManagerSystem
	local viewport = k.GetViewportWidgetGeometry()
	local frame = GetCachedWidget(self,"Img_Area"):GetCachedGeometry()
	local p, size = k.GetAbsolutePosition(frame), k.GetAbsoluteSize(frame)
	local origin, screen = k.GetAbsolutePosition(viewport), k.GetAbsoluteSize(viewport)
	if size.X <= 0 or size.Y <= 0 or screen.X <= 0 or screen.Y <= 0 then return end
	-- Img_Area 在画布 (30,0)，尺寸 280×104；无掉落时末行是经验条。
	local extra = self._ShownWorkDrops and 30*size.X/280 or 0
	local height = (self._ShownWorkDrops and DROP_TOP+DROP_HEIGHT or 169)*size.Y/104
	local inside = p.X-extra >= origin.X and p.Y >= origin.Y
		and p.X+size.X+extra <= origin.X+screen.X and p.Y+height <= origin.Y+screen.Y
	if self._PlateInside ~= inside then
		self:SetRenderOpacity(inside and 1 or 0)
		self._PlateInside = inside
	end
end

function Work_C:Tick(MyGeometry, InDeltaTime)
	if self._DropMeasure and self._DropMeasure > 0 then
		self._DropMeasure = self._DropMeasure - 1
		pcall(FitDrop, self)
	end
	if not self._NoPlateGeometry then
		local ok = pcall(CheckPlateBounds, self)
		if not ok then
			-- 缺少几何接口的运行端保留引擎的出屏与遮挡判定。
			self._NoPlateGeometry = true
			if self._PlateInside == false then self:SetRenderOpacity(1) end
		end
	end
	if not self._WorkTextTickAccum then
		self._WorkTextTickAccum = 0
	end
	self._WorkTextTickAccum = self._WorkTextTickAccum + (InDeltaTime or 0)
	if self._WorkTextTickAccum < 1.0 then
		return
	end
	self._WorkTextTickAccum = 0

	local ok = pcall(function()
		if not self.TargetWorkArea then
			self.TargetWorkArea = self:GetTargetActor()
		end
		if self.TargetWorkArea then
			RefreshWorkTexts(self)
		end
	end)
	if not ok then
		-- 保持静默
	end
end

function Work_C:Destruct()
	self.TargetWorkArea = nil
	self._WorkWidgetCache = nil
	self._LastWorkTexts = nil
	self._ShownWorkDrops = nil
	self._DropMeasure = nil
	self._PlateInside = nil
	self._NoPlateGeometry = nil
end

-- [Editor Generated Lua] function define Begin:
function Work_C:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- BindingProperty 对 ObjectPositionWidget 不可靠，文本改由 Event_InitParamEnd/Tick 直接 SetText
end

-- [Editor Generated Lua] function define End;

return Work_C
