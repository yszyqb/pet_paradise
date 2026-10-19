---@class JiKaLQ_C:UUserWidget
---@field Image_102 UImage
---@field TextBlock_193 UTextBlock
--Edit Below--
local JiKaLQ = { bInitDoOnce = false } 


function JiKaLQ:Construct()
	self:LuaInit();
	
end


-- function JiKaLQ:Tick(MyGeometry, InDeltaTime)

-- end

-- function JiKaLQ:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function JiKaLQ:LuaInit()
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

--- TextBlock_193文字绑定：显示玩家季卡属性SeasonalCard的整数值
---@param ReturnValue table 默认返回值
---@return string
function JiKaLQ:TextBlock_193_Text(ReturnValue)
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
function JiKaLQ:Image_102_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【JiKaLQ+Image_102_OnMouseButtonDownEvent】=== 开始[关闭UI] ===")
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【JiKaLQ+Image_102_OnMouseButtonDownEvent】=== [关闭UI]完毕 ===")
	return nil;
end

-- [Editor Generated Lua] function define End;

return JiKaLQ		
