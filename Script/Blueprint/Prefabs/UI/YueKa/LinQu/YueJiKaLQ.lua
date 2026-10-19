---@class YueJiKaLQ_C:UUserWidget
---@field Image_102 UImage
---@field TextBlock_0 UTextBlock
---@field TextBlock_193 UTextBlock
--Edit Below--
local YueJiKaLQ = { bInitDoOnce = false } 


function YueJiKaLQ:Construct()
	self:LuaInit();
	
end


-- function YueJiKaLQ:Tick(MyGeometry, InDeltaTime)

-- end

-- function YueJiKaLQ:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:

function YueJiKaLQ:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.TextBlock_193:BindingProperty("Text", self.TextBlock_193_Text, self);
	self.Image_102.OnMouseButtonDownEvent:Bind(self.Image_102_OnMouseButtonDownEvent, self);
	self.TextBlock_0:BindingProperty("Text", self.TextBlock_0_Text, self);
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	-- [Editor Generated Lua] BindingEvent End;
end

function YueJiKaLQ:TextBlock_193_Text(ReturnValue)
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

function YueJiKaLQ:TextBlock_0_Text(ReturnValue)
-- ugcprint("【JiKaLQ+TextBlock_193_Text】=== 开始[读取季卡属性] ===")
	local SeasonalCard = nil
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local cachedValues = PlayerController._MonthlySeasonCardUIValues -- 统一弹窗RPC写入的权威天数缓存
		if type(cachedValues) == "table" then
			SeasonalCard = tonumber(cachedValues.SeasonalCard)
		end
		if SeasonalCard == nil then
			local PlayerPawn = PlayerController:K2_GetPawn()
			if PlayerPawn then
				SeasonalCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "SeasonalCard") or 0
			end
		end
	end
	SeasonalCard = math.floor(tonumber(SeasonalCard) or 0)
	-- ugcprint("【JiKaLQ+TextBlock_193_Text】SeasonalCard=" .. tostring(SeasonalCard))
	-- ugcprint("【JiKaLQ+TextBlock_193_Text】=== [读取季卡属性]完毕 ===")
	return tostring(SeasonalCard)
end

--- Image_102点击事件：关闭自身UI
function YueJiKaLQ:Image_102_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【YueJiKaLQ+Image_102_OnMouseButtonDownEvent】=== 开始[关闭UI] ===")
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【YueJiKaLQ+Image_102_OnMouseButtonDownEvent】=== [关闭UI]完毕 ===")
	return nil;
end

-- [Editor Generated Lua] function define End;

return YueJiKaLQ
