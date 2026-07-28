---@class Feed_C:ObjectPositionWidget
---@field UTRichTextBlock_0 UUTRichTextBlock
---@field UTRichTextBlock_34 UUTRichTextBlock
--Edit Below--
local Feed_C = { bInitDoOnce = false }

--- 喂食区 3DUI 最大显示距离（厘米），与打工区一致
local UI_MAX_SHOW_DISTANCE = 3000

--- 写入 ObjectPositionWidget 显示距离参数（不改文本内容）
--- @param self Feed_C
local function ApplyShowDistanceParams(self)
	ugcprint("【Feed+ApplyShowDistanceParams】=== 开始[设置显示距离] ===")
	local ok, err = pcall(function()
		if self.ParamInfo then
			self.ParamInfo.MaxShowDistance = UI_MAX_SHOW_DISTANCE
			self.ParamInfo.BBeOcclusionHide = false
			self.ParamInfo.BOutScreenHide = false
			ugcprint("【Feed+ApplyShowDistanceParams】分支: MaxShowDistance="
				.. tostring(self.ParamInfo.MaxShowDistance)
				.. ", BBeOcclusionHide=false, BOutScreenHide=false")
		else
			ugcprint("【Feed+ApplyShowDistanceParams】分支: ParamInfo 为空")
		end
		self.DistanceThreshold = UI_MAX_SHOW_DISTANCE
	end)
	if not ok then
		ugcprint("【Feed+ApplyShowDistanceParams】错误: " .. tostring(err))
		ugcprint("【Feed+ApplyShowDistanceParams】=== [设置显示距离]完毕：失败 ===")
		return false
	end
	ugcprint("【Feed+ApplyShowDistanceParams】=== [设置显示距离]完毕：成功 ===")
	return true
end

function Feed_C:Construct()
	ugcprint("【Feed+Construct】=== 开始[喂食区3DUI Construct] ===")
	ApplyShowDistanceParams(self)
	ugcprint("【Feed+Construct】=== [喂食区3DUI Construct]完毕 ===")
end

function Feed_C:Event_InitParamEnd()
	ugcprint("【Feed+Event_InitParamEnd】=== 开始[初始化喂食区3DUI] ===")
	ApplyShowDistanceParams(self)
	ugcprint("【Feed+Event_InitParamEnd】数据: targetActor=" .. tostring(self:GetTargetActor())
		.. ", DistanceToPlayer=" .. tostring(self.DistanceToPlayer))
	ugcprint("【Feed+Event_InitParamEnd】分支: 不修改任何 UI 文本，保留蓝图默认内容")
	ugcprint("【Feed+Event_InitParamEnd】=== [初始化喂食区3DUI]完毕：成功 ===")
end

function Feed_C:LuaInit()
	if self.bInitDoOnce then
		return
	end
	self.bInitDoOnce = true
	ugcprint("【Feed+LuaInit】=== 完成[仅挂载显示，不改文本] ===")
end

return Feed_C
