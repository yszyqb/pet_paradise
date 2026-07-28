---@class Entertainment_TLJ_C:ObjectPositionWidget
---@field UTRichTextBlock_0 UUTRichTextBlock
---@field UTRichTextBlock_34 UUTRichTextBlock
--Edit Below--
local Entertainment_TLJ_C = { bInitDoOnce = false }

--- 娱乐区-跳楼机 3DUI 最大显示距离（厘米），与打工区一致
local UI_MAX_SHOW_DISTANCE = 3000 -- 娱乐区提示最大显示距离（厘米），覆盖当前地图启动距离

--- 写入 ObjectPositionWidget 显示距离参数（不改文本内容）
--- @param self Entertainment_TLJ_C
local function ApplyShowDistanceParams(self)
	ugcprint("【Entertainment_TLJ+ApplyShowDistanceParams】=== 开始[设置显示距离] ===")
	local ok, err = pcall(function()
		if self.ParamInfo then
			self.ParamInfo.MaxShowDistance = UI_MAX_SHOW_DISTANCE
			self.ParamInfo.BBeOcclusionHide = false
			self.ParamInfo.BOutScreenHide = false
			ugcprint("【Entertainment_TLJ+ApplyShowDistanceParams】分支: MaxShowDistance="
				.. tostring(self.ParamInfo.MaxShowDistance)
				.. ", BBeOcclusionHide=false, BOutScreenHide=false")
		else
			ugcprint("【Entertainment_TLJ+ApplyShowDistanceParams】分支: ParamInfo 为空")
		end
		self.DistanceThreshold = UI_MAX_SHOW_DISTANCE
	end)
	if not ok then
		ugcprint("【Entertainment_TLJ+ApplyShowDistanceParams】错误: " .. tostring(err))
		return false
	end
	ugcprint("【Entertainment_TLJ+ApplyShowDistanceParams】=== [设置显示距离]完毕：成功 ===")
	return true
end

function Entertainment_TLJ_C:Construct()
	ugcprint("【Entertainment_TLJ+Construct】=== 开始[跳楼机3DUI Construct] ===")
	ApplyShowDistanceParams(self)
	ugcprint("【Entertainment_TLJ+Construct】=== [跳楼机3DUI Construct]完毕 ===")
end

function Entertainment_TLJ_C:Event_InitParamEnd()
	ugcprint("【Entertainment_TLJ+Event_InitParamEnd】=== 开始[初始化跳楼机3DUI] ===")
	ApplyShowDistanceParams(self)
	ugcprint("【Entertainment_TLJ+Event_InitParamEnd】数据: targetActor=" .. tostring(self:GetTargetActor())
		.. ", DistanceToPlayer=" .. tostring(self.DistanceToPlayer))
	ugcprint("【Entertainment_TLJ+Event_InitParamEnd】分支: 不修改任何 UI 文本，保留蓝图默认内容")
	ugcprint("【Entertainment_TLJ+Event_InitParamEnd】=== [初始化跳楼机3DUI]完毕：成功 ===")
end

function Entertainment_TLJ_C:LuaInit()
	if self.bInitDoOnce then
		return
	end
	self.bInitDoOnce = true
	ugcprint("【Entertainment_TLJ+LuaInit】=== 完成[仅挂载显示，不改文本] ===")
end

return Entertainment_TLJ_C
