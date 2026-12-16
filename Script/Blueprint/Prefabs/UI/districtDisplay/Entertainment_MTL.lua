---@class Entertainment_MTL_C:ObjectPositionWidget
---@field UTRichTextBlock_0 UUTRichTextBlock
---@field UTRichTextBlock_34 UUTRichTextBlock
--Edit Below--
local WorldPlate = require("Script.Common.UI.WorldPlateStyle")
local Entertainment_MTL_C = { bInitDoOnce = false }

--- 娱乐区-摩天轮 3DUI 最大显示距离（厘米），与打工区一致
local UI_MAX_SHOW_DISTANCE = 2000 -- 娱乐区提示最大显示距离（厘米），覆盖当前地图启动距离

--- 写入 ObjectPositionWidget 显示距离参数（不改文本内容）
--- @param self Entertainment_MTL_C
local function ApplyShowDistanceParams(self)
	--[[ output log disabled ]]
	local ok, err = pcall(function()
		if self.ParamInfo then
			self.ParamInfo.MaxShowDistance = UI_MAX_SHOW_DISTANCE
			self.ParamInfo.BBeOcclusionHide = false
			self.ParamInfo.BOutScreenHide = false
			--[[ output log disabled ]]


		else
			--[[ output log disabled ]]
		end
		self.DistanceThreshold = UI_MAX_SHOW_DISTANCE
	end)
	if not ok then
		ugcprint("【Entertainment_MTL+ApplyShowDistanceParams】错误: " .. tostring(err))
		return false
	end
	--[[ output log disabled ]]
	return true
end

function Entertainment_MTL_C:Construct()
	pcall(WorldPlate.Area, self, "Entertainment_MTL", self.UTRichTextBlock_34, self.UTRichTextBlock_0)
	ugcprint("【Entertainment_MTL+Construct】=== 开始[摩天轮3DUI Construct] ===")
	ApplyShowDistanceParams(self)
	ugcprint("【Entertainment_MTL+Construct】=== [摩天轮3DUI Construct]完毕 ===")
end

function Entertainment_MTL_C:Event_InitParamEnd()
	--[[ output log disabled ]]
	ApplyShowDistanceParams(self)
	--[[ output log disabled ]]

	--[[ output log disabled ]]
	--[[ output log disabled ]]
end

function Entertainment_MTL_C:LuaInit()
	if self.bInitDoOnce then
		return
	end
	self.bInitDoOnce = true
	ugcprint("【Entertainment_MTL+LuaInit】=== 完成[挂载区域提示] ===")
end

return Entertainment_MTL_C
