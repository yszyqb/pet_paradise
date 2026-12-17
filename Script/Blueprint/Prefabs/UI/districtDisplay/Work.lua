---@class Work_C:ObjectPositionWidget
---@field Txt_Rich UUTRichTextBlock
--Edit Below--
local Work_C = { bInitDoOnce = false, TargetWorkArea = nil }
local WorkAreaSystem = require("Script.Common.Utils.WorkAreaSystem") -- v5 打工区配置（区名/掉落）
local MinePlate = require("Script.Common.Utils.WorkAreaConfig").MINE_PLATE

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
local BAR_TEXT_SIZE = 17
local REQUIREMENT_LABEL_COLOR, REQUIREMENT_VALUE_COLOR = "FFF0D4", "FFE08A"
local PLAIN_REWARD_BAR = "Asset/UI/WorkAreaPlate/T_WorkBar_Exp.T_WorkBar_Exp"
local EXP_LABEL_COLOR, EXP_TEXT_COLOR = "ECF6EA", "C2F5DA"
local DROP_CHANCE_COLOR = "FFE08A"
local DROP_WIDTH, DROP_HEIGHT = 340, 72
local FIXED_PLATE_SCALE = 0.90 -- 远近使用同一屏幕逻辑尺寸；保留 DPI 与相机投影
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

--- 二级区显示实际区号与一级同档称呼；老区沿用其原始等级称呼。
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

--- 三条信息条各用相同的字号、字型、描边和渲染比例。
local function BuildBarText(text, color)
	return BuildFontTag(text, BAR_TEXT_SIZE, color, BAR_TEXT_SHADOW, BAR_TEXT_SHADOW_OFFSET)
end

--- 一级牌保留原等级提示；二级牌只显示实际转生要求，派遣校验不在 UI 中改动。
local function BuildRequirementText(targetActor, cfg)
	if cfg and not cfg.IsLegacy then
		local reborn = tonumber(cfg.RebornReq)
		local value = reborn and string.format("%d转", reborn) or "待同步"
		return BuildBarText("转生需求 ", REQUIREMENT_LABEL_COLOR) .. BuildBarText(value, REQUIREMENT_VALUE_COLOR)
	end
	local petLevel
	if targetActor then
		local workingLevel = tonumber(targetActor.Level)
		if workingLevel and workingLevel > 0 then
			petLevel = math.max(1, (math.ceil(workingLevel) - 1) * 10)
		end
	end
	local value = petLevel and string.format("%d级", petLevel) or "待同步"
	return BuildBarText("等级需求 ", REQUIREMENT_LABEL_COLOR) .. BuildBarText(value, REQUIREMENT_VALUE_COLOR)
end

local function BuildExperienceText(value)
	return BuildBarText("经验　", EXP_LABEL_COLOR) .. BuildBarText(FormatNumber(value), EXP_TEXT_COLOR)
end

--- 材料掉落按原有配置顺序，每条独立成行；无配置返回 nil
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
		local chance = string.format("　%2d%%", drop.ChancePercent)
		lines[#lines + 1] = BuildBarText(item, DROP_TEXT_COLOR) .. BuildBarText(chance, DROP_CHANCE_COLOR)
	end
	return table.concat(lines, "\n")
end

--- UWidget.Visibility 为蓝图只读字段；直接赋值可能静默失败，须走原生 setter。
--- Hidden 保留画布高度，不让掉落缺失时整个牌匾漂移。
local function SetWorkWidgetVisible(widget, visible)
	if not widget then return false end
	local target = visible and 3 or 2 -- HitTestInvisible / Hidden
	local ok, verified = pcall(function()
		widget:SetVisibility(target)
		return widget:GetVisibility() == target
	end)
	return ok and verified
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
	self._LastWorkTexts[widgetName] = text
	return true
end

--- 先写实际富文本（或清掉设计时示例），再允许绘制掉落。
--- 仅在同一 Actor 的 AreaId 尚未同步时用上一次已确认配置；换对象不沿用旧掉落。
local function UpdateDropDisplay(self, dropText)
	local didWrite = SetWorkText(self, "Txt_Drop", dropText or "")
	local hasDrop = dropText ~= nil and didWrite
	if self._ShownWorkDrops ~= hasDrop then
		local plate = SetWorkWidgetVisible(GetCachedWidget(self, "Img_Drop"), hasDrop)
		local text = SetWorkWidgetVisible(GetCachedWidget(self, "Txt_Drop"), hasDrop)
		if plate and text then self._ShownWorkDrops = hasDrop end
	end
end

local function ResolveAreaConfig(self, targetActor)
	if self._WorkConfigActor ~= targetActor then
		self._WorkConfigActor = targetActor
		self._WorkConfig = nil
	end
	if not targetActor then return nil end
	local foundId, areaId = pcall(function() return targetActor.AreaId end)
	if not foundId or areaId == nil then return self._WorkConfig end
	self._WorkConfig = WorkAreaSystem.GetAreaConfig(areaId)
	return self._WorkConfig
end

--- 安全设置引擎侧显示距离参数
--- @param self Work_C
local function ApplyShowDistanceParams(self, cfg)
	-- 旧区仍为 30 米。二级地块更大：按触发盒半对角线加进场缓冲，
	-- 覆盖通往地块的落点；不扩大触发范围，保留出屏剔除。
	local limit = WORK_UI_MAX_SHOW_DISTANCE
	if cfg and not cfg.IsLegacy then
		limit = cfg.Index == 20 and 7000 or 4000
		local ok, radius = pcall(function()
			local extent = self.TargetWorkArea.Box:GetScaledBoxExtent()
			return math.sqrt(extent.X*extent.X + extent.Y*extent.Y)
		end)
		if ok and radius > 0 then
			limit = math.max(limit, math.min(7500, math.ceil(radius + 1100)))
		end
	end
	local ok = pcall(function()
		-- ObjectPositionWidget 官方参数：MaxShowDistance 控制超出距离后隐藏
		if self.ParamInfo then
			self.ParamInfo.MaxShowDistance = limit
			self.ParamInfo.BOutScreenHide = true
			self.ParamInfo.BBeOcclusionHide = not (cfg and cfg.PlateOffsetZ)
		end
		-- DistanceThreshold 仅用于跨阈值事件，保持与显示距离一致，避免误导
		self.DistanceThreshold = limit
	end)
	pcall(function()
		local params = self.ParamInfo
		if params then
			-- 牌面大小固定，只让矿区的世界挂点随靠近而降低。
			params.LerpFromOffsetScale = 1.0
			params.LerpToOffsetScale = 1.0
			params.LerpFromScale = FIXED_PLATE_SCALE
			params.LerpToScale = FIXED_PLATE_SCALE
			params.bUIOffsetScaleWithRenderScale = false
			local z = cfg and cfg.PlateOffsetZ
			if z and z * MinePlate.FarScale > MinePlate.NearZ then
				params.MinOffsetScaleDistance = 0
				params.MaxOffsetScaleDistance = (z * MinePlate.FarScale - MinePlate.NearZ) / MinePlate.RisePerCm
				params.LerpFromOffsetScale = MinePlate.NearZ / z
				params.LerpToOffsetScale = MinePlate.FarScale
			end
		end
	end)
	return ok
end

--- 从目标区域读取并刷新 3DUI（区名 / 等级需求 / 经验 / 材料掉落）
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

	local cfg = ResolveAreaConfig(self, targetActor)
	local exp = cfg and cfg.BaseExp or (targetActor and targetActor.BaseWorkExp)
	-- 3D 展示不向区域 Actor 回写等级或任何属性。

	-- 部分客户端会在回调后才同步目标 Actor；切换区域或迟到时再应用一次。
	local key = cfg and cfg.AreaId or false
	if self._PlateDistanceKey ~= key and self.ParamInfo and ApplyShowDistanceParams(self, cfg) then
		self._PlateDistanceKey = key
	end
	-- 1) 区域名（牌匾）：深褐字，奶油底不加阴影
	local name = BuildAreaName(targetActor, cfg)
	local index, label = name:match("^(%d+区)·(.+)$")
	local title = BuildFontTag(name, AREA_TEXT_SIZE, AREA_TEXT_COLOR)
	if index and label then
		title = BuildFontTag(index .. " · ", 18, "875122") .. BuildFontTag(label, AREA_TEXT_SIZE, AREA_TEXT_COLOR)
	end
	SetWorkText(self, "Txt_Rich", title)
	-- 沿用旧蓝图控件名，首行不再拿金币当需求；经验仍用原来的动态值。
	SetWorkText(self, "Txt_Gold", BuildRequirementText(targetActor, cfg))
	SetWorkText(self, "Txt_Exp", exp ~= nil and BuildExperienceText(exp) or "")
	UpdateDropDisplay(self, BuildDropText(cfg))
end

-- 首行沿用已加载的无币图标棕底，避免旧内嵌金币图被误解成等级门槛。
local function StyleRequirementBar(self)
	local row, source = GetCachedWidget(self, "Img_Gold"), GetCachedWidget(self, "Img_Exp")
	if not row then return end
	local ok, texture = pcall(function() return source:GetBrush().ResourceObject end)
	if not ok or not texture then
		ok, texture = pcall(function()
			return UGCObjectUtility.LoadObject(UGCGameSystem.GetUGCResourcesFullPath(PLAIN_REWARD_BAR))
		end)
	end
	if ok and texture and pcall(function() row:SetBrushFromTexture(texture, false) end) then
		return
	end
	-- 旧资源尚未热载时不显示误导的金币图；本地正常路径保留原棕底。
	SetWorkWidgetVisible(row, false)
end

-- 保留工作牌原金饰。加深承托底、给两条掉落留足行高。
local function StyleWorkBars(self)
	StyleRequirementBar(self)
	for _, name in ipairs({"Img_Gold", "Img_Exp", "Img_Drop"}) do
		local w = GetCachedWidget(self, name)
		if w then
			pcall(function() w:SetColorAndOpacity({R=0.64,G=0.72,B=0.84,A=1}) end)
		end
	end
	-- 同一原生 Canvas 的金／经验／掉落文字，每条均使用原生居中锚点；
	-- 只扩大掉落区域，不按 GetDesiredSize 缩小文字，避免可见字号随排版跳变。
	local bg = GetCachedWidget(self, "Img_Drop")
	if bg then pcall(function() bg.Slot:SetSize({X=DROP_WIDTH, Y=DROP_HEIGHT}) end) end
	local label = GetCachedWidget(self, "Txt_Drop")
	if label then
		pcall(function() label.Slot:SetPosition({X=DROP_WIDTH/2, Y=DROP_TOP+DROP_HEIGHT/2}) end)
	end
	for _, name in ipairs({"Txt_Gold", "Txt_Exp", "Txt_Drop"}) do
		local text = GetCachedWidget(self, name)
		if text then pcall(function() text:SetRenderScale({X=1,Y=1}) end) end
	end
end

function Work_C:Construct()
	-- 蓝图原有 24 号示例材料在 Slate 第一次绘制前清空；是否展示由配置决定。
	UpdateDropDisplay(self, nil)
	pcall(StyleWorkBars, self)
	local ok = pcall(function()
		ApplyShowDistanceParams(self)
		self:SetRenderTransformPivot({ X = 0.5, Y = 0 })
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
		-- InitParam 会替换 ParamInfo；拿到目标后按实际地块重设距离。
		self._PlateDistanceKey = nil
		self.TargetWorkArea = self:GetTargetActor()
		RefreshWorkTexts(self)
	end)
	if not ok then
		-- 保持静默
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
	-- 矿区牌顶刚越界时保留仍在屏内的内容，其他边界和旧区沿用整牌判定。
	local mine = self._WorkConfig ~= nil and self._WorkConfig.PlateOffsetZ ~= nil
	local inside = p.X-extra >= origin.X and (p.Y >= origin.Y or (mine and p.Y+height > origin.Y))
		and p.X+size.X+extra <= origin.X+screen.X and p.Y+height <= origin.Y+screen.Y
	if self._PlateInside ~= inside then
		self:SetRenderOpacity(inside and 1 or 0)
		self._PlateInside = inside
	end
end

function Work_C:Tick(MyGeometry, InDeltaTime)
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
	self._WorkConfigActor = nil
	self._WorkConfig = nil
	self._PlateDistanceKey = nil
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
