---@class Work_C:ObjectPositionWidget
---@field Txt_Rich UUTRichTextBlock
--Edit Below--
local Work_C = { bInitDoOnce = false, TargetWorkArea = nil }
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具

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
--- 信息行三色：标签词暖白 / 数值金 / 分隔符暗（只有标题变色，信息行固定这套）
local INFO_LABEL_COLOR = "EFE7D6"
local INFO_VALUE_COLOR = "FFD75E"
local INFO_SEP_COLOR = "8B8171"
--- 信息行阴影色（深棕，1px 偏移）
local INFO_SHADOW = "2B1400"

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

--- 生成一行富文本（统一字体、阴影；shadow 传 6 位 RGB，自动补 FF 透明度）
--- @param text string 文本
--- @param size number 字号
--- @param color string 前景色 RRGGBB
--- @param shadow string 阴影色 RRGGBB
--- @param shadowOffset string 阴影偏移 "X;Y"
--- @return string
local function BuildFontTag(text, size, color, shadow, shadowOffset)
	return string.format(
		'<font src="%s" size="%d" color="%s" use_shadow="1" shadow_color="%sFF" shadow_offset="%s">%s</>',
		RICH_FONT_SRC,
		size,
		color,
		shadow,
		shadowOffset,
		text
	)
end

--- 组装打工区 3DUI 富文本：上行「符号 + 区名 + 符号」（按等级配色），
--- 中间一个 4px 空行做呼吸，下行「等级需求 · 金币 · 经验」（三段上色）
--- @param targetActor AActor|nil 绑定的打工区 Actor
--- @return string 带富文本标签的文本
local function BuildWorkRichText(targetActor)
	local level = 0 -- 打工区等级
	local exp = 0 -- 基础打工经验
	local gold = 0 -- 基础打工金币
	if targetActor then
		level = tonumber(targetActor.Level) or 0
		exp = targetActor.BaseWorkExp or 0
		gold = targetActor.BaseWorkGold or 0
	end

	local tier = WORK_AREA_TIERS[level] or WORK_AREA_DEFAULT -- 当前等级对应的名称/符号/配色
	-- 宠物打工等级需求：Pet:StartWork 用 floor(宠物Level / 10) + 1 与 workArea.Level 比较
	local requiredPetLevel = 0
	if level > 0 then
		requiredPetLevel = (level - 1) * 10
	end

	-- 标题行：符号用同档浅色，名字用主色，左右对称（照旧资源 Work_2~12 的排法）
	local titleLine = BuildFontTag(tier.symbol .. " ", 24, tier.light, tier.shadow, "2;2")
		.. BuildFontTag(tier.name .. " ", 24, tier.color, tier.shadow, "2;2")
		.. BuildFontTag(tier.symbol, 24, tier.light, tier.shadow, "2;2")

	-- 4px 空行：两行之间留出呼吸，避免贴死（生图实测行距 ≈ 标题字高的 0.216，24 号下约 5px）
	local gapLine = BuildFontTag(" ", 5, INFO_LABEL_COLOR, INFO_SHADOW, "1;1")

	-- 信息行：标签暖白 / 数值金 / 分隔符暗，三段上色（字号比按生图实测 0.694，24×0.694≈17）
	local infoLine = BuildFontTag("等级需求 ", 17, INFO_LABEL_COLOR, INFO_SHADOW, "1;1")
		.. BuildFontTag(FormatNumber(requiredPetLevel), 17, INFO_VALUE_COLOR, INFO_SHADOW, "1;1")
		.. BuildFontTag(" · ", 17, INFO_SEP_COLOR, INFO_SHADOW, "1;1")
		.. BuildFontTag("金币 ", 17, INFO_LABEL_COLOR, INFO_SHADOW, "1;1")
		.. BuildFontTag(FormatNumber(gold), 17, INFO_VALUE_COLOR, INFO_SHADOW, "1;1")
		.. BuildFontTag(" · ", 17, INFO_SEP_COLOR, INFO_SHADOW, "1;1")
		.. BuildFontTag("经验 ", 17, INFO_LABEL_COLOR, INFO_SHADOW, "1;1")
		.. BuildFontTag(FormatNumber(exp), 17, INFO_VALUE_COLOR, INFO_SHADOW, "1;1")

	return titleLine .. "\n" .. gapLine .. "\n" .. infoLine
end

--- 把富文本写入 Txt_Rich
--- @param self Work_C
--- @param richText string 富文本内容
--- @return boolean 是否写入成功
local function SetWorkRichText(self, richText)
	local widget = self.Txt_Rich
	if not widget then
		widget = GetChildWidget(self, "Txt_Rich")
	end
	if not widget then
		ugcprint("【Work+SetWorkRichText】错误: Txt_Rich 控件不存在")
		return false
	end
	-- 内容没变就不重设，避免每秒一次的富文本重排
	if self._LastWorkRichText == richText then
		return true
	end
	local ok, err = pcall(function()
		widget:SetText(richText)
	end)
	if not ok then
		ugcprint("【Work+SetWorkRichText】错误: 设置富文本失败, err=" .. tostring(err))
		return false
	end
	self._LastWorkRichText = richText
	return true
end

--- 安全设置引擎侧显示距离参数
--- @param self Work_C
local function ApplyShowDistanceParams(self)
	-- ugcprint("【Work+ApplyShowDistanceParams】=== 开始[设置显示距离] ===")
	-- ugcprint("【Work+ApplyShowDistanceParams】数据: targetDistance=" .. tostring(WORK_UI_MAX_SHOW_DISTANCE)
	-- 	.. ", self=" .. tostring(self))

	local ok, err = pcall(function()
		-- ObjectPositionWidget 官方参数：MaxShowDistance 控制超出距离后隐藏
		if self.ParamInfo then
			self.ParamInfo.MaxShowDistance = WORK_UI_MAX_SHOW_DISTANCE
			-- 关闭遮挡隐藏，避免站得很近却被建筑/碰撞误判为遮挡而消失
			self.ParamInfo.BBeOcclusionHide = true
			-- 关闭出屏隐藏，避免镜头轻微偏转就整组消失（由引擎 MaxShowDistance 管距离）
			self.ParamInfo.BOutScreenHide = false
			-- ugcprint("【Work+ApplyShowDistanceParams】分支: 已写 ParamInfo.MaxShowDistance="
			-- 	.. tostring(self.ParamInfo.MaxShowDistance)
			-- 	.. ", BBeOcclusionHide=" .. tostring(self.ParamInfo.BBeOcclusionHide)
			-- 	.. ", BOutScreenHide=" .. tostring(self.ParamInfo.BOutScreenHide))
		else
			-- ugcprint("【Work+ApplyShowDistanceParams】分支: ParamInfo 为空")
		end

		-- DistanceThreshold 仅用于跨阈值事件，保持与显示距离一致，避免误导
		self.DistanceThreshold = WORK_UI_MAX_SHOW_DISTANCE
		-- ugcprint("【Work+ApplyShowDistanceParams】分支: DistanceThreshold="
		-- 	.. tostring(self.DistanceThreshold))
	end)

	if not ok then
		-- ugcprint("【Work+ApplyShowDistanceParams】错误: " .. tostring(err))
		-- ugcprint("【Work+ApplyShowDistanceParams】=== [设置显示距离]完毕：失败 ===")
		return false
	end

	-- ugcprint("【Work+ApplyShowDistanceParams】=== [设置显示距离]完毕：成功 ===")
	return true
end

--- 从目标打工区读取并刷新 3DUI 富文本（区名 + 等级需求/金币/经验）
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

	if not targetActor then
		-- 绑定还没完成时先显示占位文本，避免 3DUI 空白
		SetWorkRichText(self, BuildWorkRichText(nil))
		return
	end

	-- Level 字段为空时用 GameAttribute 兜底，并回写字段供后续 Tick 直接使用
	if targetActor.Level == nil then
		local okLevel, levelResult = pcall(function()
			return UGCAttributeSystem.GetGameAttributeValue(targetActor, "Level")
		end)
		if okLevel and levelResult ~= nil then
			targetActor.Level = levelResult
		else
			targetActor.Level = 0
		end
	end

	SetWorkRichText(self, BuildWorkRichText(targetActor))
end

function Work_C:Construct()
	-- ugcprint("【Work+Construct】=== 开始[Work 3DUI Construct] ===")
	-- ugcprint("【Work+Construct】数据: self=" .. tostring(self)
	-- 	.. ", 目标显示距离=" .. tostring(WORK_UI_MAX_SHOW_DISTANCE))

	local ok, err = pcall(function()
		ApplyShowDistanceParams(self)
		self:SetRenderTransformPivot({ X = 0.5, Y = 0.5 })
	end)
	if ok then
		-- ugcprint("【Work+Construct】分支: Construct 参数设置成功")
	else
		-- ugcprint("【Work+Construct】错误: " .. tostring(err))
	end
	-- ugcprint("【Work+Construct】=== [Work 3DUI Construct]完毕 ===")
end

--- ObjectPositionWidget 初始化完成回调：绑定目标打工区并刷新文本
--- 注意：不要在这里/Tick 里手动 SetVisibility，会与引擎 Event_UpdateVisibility 抢控制权，
--- 导致"镜头转过来闪一下全显示然后消失"或"靠近了也不显示"
function Work_C:Event_InitParamEnd()
	-- ugcprint("【Work+Event_InitParamEnd】=== 开始[初始化打工区3DUI文本] ===")
	-- ugcprint("【Work+Event_InitParamEnd】数据: self=" .. tostring(self))

	local ok, err = pcall(function()
		-- 再次确保显示距离写入（InitParam 后 ParamInfo 可能被引擎刷新）
		ApplyShowDistanceParams(self)

		local targetActor = self:GetTargetActor()
		self.TargetWorkArea = targetActor
		-- ugcprint("【Work+Event_InitParamEnd】数据: targetActor=" .. tostring(targetActor)
		-- 	.. ", MaxShowDistance=" .. tostring(self.ParamInfo and self.ParamInfo.MaxShowDistance)
		-- 	.. ", DistanceToPlayer=" .. tostring(self.DistanceToPlayer))
		RefreshWorkTexts(self)
	end)

	if not ok then
		-- ugcprint("【Work+Event_InitParamEnd】错误: " .. tostring(err))
	else
		-- ugcprint("【Work+Event_InitParamEnd】分支: 初始化成功")
	end
	-- ugcprint("【Work+Event_InitParamEnd】=== [初始化打工区3DUI文本]完毕 ===")
end

--- 仅做低频文本补刷，不做距离显隐（显隐交给引擎 MaxShowDistance）
function Work_C:Tick(MyGeometry, InDeltaTime)
	local logState = tostring(self.TargetWorkArea) -- 当前绑定打工区状态
	local ugcprint = LimitedLog.CreateStatePrinter(self, "Tick", logState) -- 状态不变最多输出三条，状态变化后重新放行
	if not self._WorkTextTickAccum then
		self._WorkTextTickAccum = 0
	end
	self._WorkTextTickAccum = self._WorkTextTickAccum + (InDeltaTime or 0)
	if self._WorkTextTickAccum < 1.0 then
		return
	end
	self._WorkTextTickAccum = 0

	local ok, err = pcall(function()
		if not self.TargetWorkArea then
			self.TargetWorkArea = self:GetTargetActor()
		end
		if self.TargetWorkArea then
			RefreshWorkTexts(self)
		else
			-- ugcprint("【Work+Tick】分支: TargetWorkArea 仍为空，等待下次")
		end
	end)
	if not ok then
		-- ugcprint("【Work+Tick】错误: " .. tostring(err))
	end
end

function Work_C:Destruct()
	-- ugcprint("【Work+Destruct】=== 开始[销毁Work 3DUI] ===")
	self.TargetWorkArea = nil
	-- ugcprint("【Work+Destruct】=== [销毁Work 3DUI]完毕 ===")
end

-- [Editor Generated Lua] function define Begin:
function Work_C:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- BindingProperty 对 ObjectPositionWidget 不可靠，文本改由 Event_InitParamEnd/Tick 直接 SetText
	-- ugcprint("【Work+LuaInit】=== 完成[跳过BindingProperty，改用SetText] ===")
end

-- [Editor Generated Lua] function define End;

return Work_C
