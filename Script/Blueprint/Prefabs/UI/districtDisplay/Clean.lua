---@class Clean_C:ObjectPositionWidget
---@field UTRichTextBlock_0 UUTRichTextBlock
---@field UTRichTextBlock_34 UUTRichTextBlock
--Edit Below--
local Clean_C = { bInitDoOnce = false }

--- 清洗区 3DUI 最大显示距离（厘米），与打工区一致
local UI_MAX_SHOW_DISTANCE = 3000

--- 写入 ObjectPositionWidget 显示距离参数（不改文本内容）
--- @param self Clean_C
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
		ugcprint("【Clean+ApplyShowDistanceParams】错误: " .. tostring(err))
		ugcprint("【Clean+ApplyShowDistanceParams】=== [设置显示距离]完毕：失败 ===")
		return false
	end
	--[[ output log disabled ]]
	return true
end

function Clean_C:Construct()
	ugcprint("【Clean+Construct】=== 开始[清洗区3DUI Construct] ===")
	ApplyShowDistanceParams(self)
	ugcprint("【Clean+Construct】=== [清洗区3DUI Construct]完毕 ===")
end

function Clean_C:Event_InitParamEnd()
	--[[ output log disabled ]]
	ApplyShowDistanceParams(self)
	--[[ output log disabled ]]

	--[[ output log disabled ]]
	--[[ output log disabled ]]
end

function Clean_C:LuaInit()
	if self.bInitDoOnce then
		return
	end
	self.bInitDoOnce = true
	ugcprint("【Clean+LuaInit】=== 完成[仅挂载显示，不改文本] ===")
end

return Clean_C
