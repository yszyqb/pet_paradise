---@class YueKaLQ_C:UUserWidget
---@field Image_102 UImage
---@field TextBlock_193 UTextBlock
--Edit Below--
local YueKaLQ = { bInitDoOnce = false } 


function YueKaLQ:Construct()
	self:LuaInit();
	
end


-- function YueKaLQ:Tick(MyGeometry, InDeltaTime)

-- end

-- function YueKaLQ:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function YueKaLQ:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.TextBlock_193:BindingProperty("Text", self.TextBlock_193_Text, self);
	self.Image_102.OnMouseButtonDownEvent:Bind(self.Image_102_OnMouseButtonDownEvent, self);
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	-- [Editor Generated Lua] BindingEvent End;
end

--- TextBlock_193文字绑定：显示玩家月卡属性MonthlyCard的整数值
---@param ReturnValue table 默认返回值
---@return string
function YueKaLQ:TextBlock_193_Text(ReturnValue)
	-- ugcprint("【YueKaLQ+TextBlock_193_Text】=== 开始[读取月卡属性] ===")
	local MonthlyCard = nil
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local cachedValues = PlayerController._MonthlySeasonCardUIValues -- 统一弹窗RPC写入的权威天数缓存
		if type(cachedValues) == "table" then
			MonthlyCard = tonumber(cachedValues.MonthlyCard)
		end
		if MonthlyCard == nil then
			local PlayerPawn = PlayerController:K2_GetPawn()
			if PlayerPawn then
				MonthlyCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "MonthlyCard") or 0
			end
		end
	end
	MonthlyCard = math.floor(tonumber(MonthlyCard) or 0)
	-- ugcprint("【YueKaLQ+TextBlock_193_Text】MonthlyCard=" .. tostring(MonthlyCard))
	-- ugcprint("【YueKaLQ+TextBlock_193_Text】=== [读取月卡属性]完毕 ===")
	return tostring(MonthlyCard)
end

--- Image_102点击事件：关闭自身UI
function YueKaLQ:Image_102_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【YueKaLQ+Image_102_OnMouseButtonDownEvent】=== 开始[关闭UI] ===")
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【YueKaLQ+Image_102_OnMouseButtonDownEvent】=== [关闭UI]完毕 ===")
	return nil;
end

-- [Editor Generated Lua] function define End;

return YueKaLQ
