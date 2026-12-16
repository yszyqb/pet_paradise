---@class Feed_C:ObjectPositionWidget
---@field UTRichTextBlock_0 UUTRichTextBlock
---@field UTRichTextBlock_34 UUTRichTextBlock
--Edit Below--
local WorldPlate = require("Script.Common.UI.WorldPlateStyle")
local Feed_C = { bInitDoOnce = false }

--- 喂食区 3DUI 最大显示距离（厘米），与打工区一致
local UI_MAX_SHOW_DISTANCE = 2000

--- 写入 ObjectPositionWidget 显示距离参数（不改文本内容）
--- @param self Feed_C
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
		ugcprint("【Feed+ApplyShowDistanceParams】错误: " .. tostring(err))
		ugcprint("【Feed+ApplyShowDistanceParams】=== [设置显示距离]完毕：失败 ===")
		return false
	end
	--[[ output log disabled ]]
	return true
end

function Feed_C:Construct()
	pcall(WorldPlate.Area, self, "Feed", self.UTRichTextBlock_34, self.UTRichTextBlock_0)
	ugcprint("【Feed+Construct】=== 开始[喂食区3DUI Construct] ===")
	ApplyShowDistanceParams(self)
	ugcprint("【Feed+Construct】=== [喂食区3DUI Construct]完毕 ===")
end

function Feed_C:Event_InitParamEnd()
	--[[ output log disabled ]]
	ApplyShowDistanceParams(self)
	--[[ output log disabled ]]

	--[[ output log disabled ]]
	--[[ output log disabled ]]
end

function Feed_C:LuaInit()
	if self.bInitDoOnce then
		return
	end
	self.bInitDoOnce = true
	ugcprint("【Feed+LuaInit】=== 完成[挂载区域提示] ===")
end

return Feed_C
