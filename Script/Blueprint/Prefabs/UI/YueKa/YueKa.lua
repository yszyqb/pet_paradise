---@class YueKa_C:UUserWidget
---@field Image_71 UImage
---@field Image_241 UImage
---@field JiKaLQ JiKaLQ_C
---@field YueJiKaLQ YueJiKaLQ_C
---@field YueKaLQ YueKaLQ_C
--Edit Below--
local YueKa = { bInitDoOnce = false }

--- 预加载的YK1材质资源（GIF/帧序列材质）
--- 预加载的YK2纹理资源
--- 当前Image_241使用的材质对象
--- 点击关闭是否已启用（定时器完成后设为true）

function YueKa:Construct()
	self:LuaInit();
		-- 预加载YK1和YK2材质
	ugcprint("【YueKa+LuaInit】=== 开始[初始化月卡UI] ===")
	local YK1Path = UGCGameSystem.GetUGCResourcesFullPath('TuPian/YueKa/YK1.YK1')
	self.YK1Material = UGCObjectUtility.LoadObject(YK1Path)
	ugcprint("【YueKa+LuaInit】YK1材质加载完成, YK1Path=" .. tostring(YK1Path) .. ", YK1Material=" .. tostring(self.YK1Material))
	local YK2Path = UGCGameSystem.GetUGCResourcesFullPath('TuPian/YueKa/YK2.YK2')
	self.YK2Texture = UGCObjectUtility.LoadObject(YK2Path)
	ugcprint("【YueKa+LuaInit】YK2纹理加载完成, YK2Path=" .. tostring(YK2Path) .. ", YK2Texture=" .. tostring(self.YK2Texture))
	-- 当前Image_241材质初始为YK1材质
	self._currentImage241Material = self.YK1Material
	-- 点击关闭功能初始为禁用状态
	self.bCanClose = false
	-- Image_71初始可见、Image_241初始隐藏（通过绑定函数控制）
	self._showImage71 = true
	self._showImage241 = false
	-- 三个子领取UI初始隐藏
	self._showYueKaLQ = false
	self._showYueJiKaLQ = false
	self._showJiKaLQ = false
	
	-- [Editor Generated Lua] BindingEvent Begin:
	-- [Editor Generated Lua] BindingEvent End;
	ugcprint("【YueKa+LuaInit】=== [初始化月卡UI]完毕 ===")
end

-- [Editor Generated Lua] function define Begin:
function YueKa:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.Image_71.OnMouseButtonDownEvent:Bind(self.Image_71_OnMouseButtonDownEvent, self);
	self.Image_71:BindingProperty("Visibility", self.Image_71_Visibility, self);
	self.Image_241.OnMouseButtonDownEvent:Bind(self.Image_241_OnMouseButtonDownEvent, self);
	self.Image_241:BindingProperty("Visibility", self.Image_241_Visibility, self);
	self.Image_241:BindingProperty("Brush", self.Image_241_Brush, self);
	self.YueJiKaLQ:BindingProperty("Visibility", self.YueJiKaLQ_Visibility, self);
	self.YueKaLQ:BindingProperty("Visibility", self.YueKaLQ_Visibility, self);
	self.JiKaLQ:BindingProperty("Visibility", self.JiKaLQ_Visibility, self);
	-- [Editor Generated Lua] BindingProperty End;
end

--- Image_71点击事件：隐藏自身、展示YK1图片、启动6秒定时器
---@param MyGeometry FGeometry 几何数据
---@param MouseEvent FPointerEvent 鼠标事件
---@param ReturnValue FEventReply 事件回复
function YueKa:Image_71_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【YueKa+Image_71_OnMouseButtonDownEvent】=== 开始[月卡图标点击] ===")
	ugcprint("【YueKa+Image_71_OnMouseButtonDownEvent】数据层: bCanClose=" .. tostring(self.bCanClose) .. ", YK1Material=" .. tostring(self.YK1Material) .. ", YK2Texture=" .. tostring(self.YK2Texture))
	
	-- 1. 更新状态变量，通过绑定函数控制显隐
	self._showImage71 = false
	self._showImage241 = true
	-- 刷新Image_71可视性绑定
	self.Image_71:BindingProperty("Visibility", nil)
	self.Image_71:BindingProperty("Visibility", self.Image_71_Visibility, self)
	-- 刷新Image_241可视性绑定
	self.Image_241:BindingProperty("Visibility", nil)
	self.Image_241:BindingProperty("Visibility", self.Image_241_Visibility, self)
	ugcprint("【YueKa+Image_71_OnMouseButtonDownEvent】Image_71已隐藏，Image_241已显示（通过绑定刷新）")
	
	-- 2. 切换Image_241为YK1材质（帧序列动画），通过Brush绑定刷新
	self._currentImage241Material = self.YK1Material
	self.Image_241:BindingProperty("Brush", nil)
	self.Image_241:BindingProperty("Brush", self.Image_241_Brush, self)
	if self.YK1Material then
		ugcprint("【YueKa+Image_71_OnMouseButtonDownEvent】Image_241已切换为YK1材质")
	else
		ugcprint("【YueKa+Image_71_OnMouseButtonDownEvent】错误: YK1Material加载失败，无法设置材质")
	end
	
	-- 3. 启动6秒一次性定时器
	local TimerDelegate = ObjectExtend.CreateDelegate(self, function()
		self:OnYueKaTimerComplete()
	end)
	KismetSystemLibrary.K2_SetTimerDelegateForLua(TimerDelegate, self, 0.5, false)
	ugcprint("【YueKa+Image_71_OnMouseButtonDownEvent】0.5秒一次性定时器已启动")
	
	ugcprint("【YueKa+Image_71_OnMouseButtonDownEvent】=== [月卡图标点击]完毕 ===")
	return nil;
end

--- 定时器回调：隐藏月卡动画，根据月卡/季卡属性显示对应领取子UI
function YueKa:OnYueKaTimerComplete()
	ugcprint("【YueKa+OnYueKaTimerComplete】=== 开始[定时器回调] ===")
	
	-- 1. 隐藏Image_71和Image_241
	self._showImage71 = false
	self._showImage241 = false
	self.Image_71:BindingProperty("Visibility", nil)
	self.Image_71:BindingProperty("Visibility", self.Image_71_Visibility, self)
	self.Image_241:BindingProperty("Visibility", nil)
	self.Image_241:BindingProperty("Visibility", self.Image_241_Visibility, self)
	ugcprint("【YueKa+OnYueKaTimerComplete】Image_71和Image_241已隐藏")
	
	-- 2. 读取玩家月卡和季卡属性
	local MonthlyCard = 0
	local SeasonalCard = 0
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local PlayerPawn = PlayerController:K2_GetPawn()
		if PlayerPawn then
			MonthlyCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "MonthlyCard") or 0
			SeasonalCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "SeasonalCard") or 0
			MonthlyCard = math.floor(tonumber(MonthlyCard) or 0)
			SeasonalCard = math.floor(tonumber(SeasonalCard) or 0)
		end
	end
	ugcprint("【YueKa+OnYueKaTimerComplete】数据层: MonthlyCard=" .. tostring(MonthlyCard) .. ", SeasonalCard=" .. tostring(SeasonalCard))
	
	-- 3. 根据条件显示对应子UI
	self._showYueKaLQ = false
	self._showYueJiKaLQ = false
	self._showJiKaLQ = false
	
	if MonthlyCard > 0 and SeasonalCard == 0 then
		self._showYueKaLQ = true
		ugcprint("【YueKa+OnYueKaTimerComplete】条件: 月卡>0 且 季卡=0，显示YueKaLQ(月卡领取)")
	elseif MonthlyCard > 0 and SeasonalCard > 0 then
		self._showYueJiKaLQ = true
		ugcprint("【YueKa+OnYueKaTimerComplete】条件: 月卡>0 且 季卡>0，显示YueJiKaLQ(月季卡领取)")
	elseif MonthlyCard == 0 and SeasonalCard > 0 then
		self._showJiKaLQ = true
		ugcprint("【YueKa+OnYueKaTimerComplete】条件: 月卡=0 且 季卡>0，显示JiKaLQ(季卡领取)")
	else
		ugcprint("【YueKa+OnYueKaTimerComplete】条件: 月卡=0 且 季卡=0，不显示任何领取UI")
	end
	
	-- 刷新三个子UI的可视性绑定
	self.YueKaLQ:BindingProperty("Visibility", nil)
	self.YueKaLQ:BindingProperty("Visibility", self.YueKaLQ_Visibility, self)
	self.YueJiKaLQ:BindingProperty("Visibility", nil)
	self.YueJiKaLQ:BindingProperty("Visibility", self.YueJiKaLQ_Visibility, self)
	self.JiKaLQ:BindingProperty("Visibility", nil)
	self.JiKaLQ:BindingProperty("Visibility", self.JiKaLQ_Visibility, self)
	ugcprint("【YueKa+OnYueKaTimerComplete】子UI可视性已刷新")
	
	ugcprint("【YueKa+OnYueKaTimerComplete】=== [定时器回调]完毕 ===")
end



--- Image_71可视性绑定：通过 _showImage71 状态变量控制
---@param ReturnValue table 默认返回值
---@return number ESlateVisibility
function YueKa:Image_71_Visibility(ReturnValue)
	if self._showImage71 == false then
		return 2; -- ESlateVisibility.Hidden
	end
	return 0; -- ESlateVisibility.Visible
end

--- Image_241画笔绑定：通过 _currentImage241Material 状态变量切换材质/纹理
---@param ReturnValue table 默认返回值
---@return table FSlateBrush
function YueKa:Image_241_Brush(ReturnValue)
	return { ResourceObject = self._currentImage241Material };
end

--- Image_241点击事件：仅在定时器完成后（bCanClose=true）关闭自身UI
---@param MyGeometry FGeometry 几何数据
---@param MouseEvent FPointerEvent 鼠标事件
---@param ReturnValue FEventReply 事件回复
function YueKa:Image_241_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【YueKa+Image_241_OnMouseButtonDownEvent】=== 开始[月卡展示图点击] ===")
	ugcprint("【YueKa+Image_241_OnMouseButtonDownEvent】数据层: bCanClose=" .. tostring(self.bCanClose))
	
	if not self.bCanClose then
		ugcprint("【YueKa+Image_241_OnMouseButtonDownEvent】点击关闭未启用（6秒定时器未完成），忽略点击")
		ugcprint("【YueKa+Image_241_OnMouseButtonDownEvent】=== [月卡展示图点击]完毕(忽略) ===")
		return nil;
	end
	
	-- 点击关闭，隐藏自身并销毁
	ugcprint("【YueKa+Image_241_OnMouseButtonDownEvent】点击关闭已启用，关闭月卡UI")
	self:SetVisibility(ESlateVisibility.Collapsed)
	self:Destruct()
	ugcprint("【YueKa+Image_241_OnMouseButtonDownEvent】月卡UI已关闭")
	
	ugcprint("【YueKa+Image_241_OnMouseButtonDownEvent】=== [月卡展示图点击]完毕(已关闭) ===")
	return nil;
end

--- Image_241可视性绑定：通过 _showImage241 状态变量控制，默认隐藏
---@param ReturnValue table 默认返回值
---@return number ESlateVisibility
function YueKa:Image_241_Visibility(ReturnValue)
	if self._showImage241 then
		return 0; -- ESlateVisibility.Visible
	end
	return 2; -- ESlateVisibility.Hidden
end

--- YueJiKaLQ可视性绑定：月卡>0且季卡>0时显示（通过 _showYueJiKaLQ 控制）
---@param ReturnValue table 默认返回值
---@return number ESlateVisibility
function YueKa:YueJiKaLQ_Visibility(ReturnValue)
	if self._showYueJiKaLQ then
		return 0; -- ESlateVisibility.Visible
	end
	return 2; -- ESlateVisibility.Hidden
end

--- YueKaLQ可视性绑定：月卡>0且季卡=0时显示（通过 _showYueKaLQ 控制）
---@param ReturnValue table 默认返回值
---@return number ESlateVisibility
function YueKa:YueKaLQ_Visibility(ReturnValue)
	if self._showYueKaLQ then
		return 0; -- ESlateVisibility.Visible
	end
	return 2; -- ESlateVisibility.Hidden
end

--- JiKaLQ可视性绑定：月卡=0且季卡>0时显示（通过 _showJiKaLQ 控制）
---@param ReturnValue table 默认返回值
---@return number ESlateVisibility
function YueKa:JiKaLQ_Visibility(ReturnValue)
	if self._showJiKaLQ then
		return 0; -- ESlateVisibility.Visible
	end
	return 2; -- ESlateVisibility.Hidden
end

-- [Editor Generated Lua] function define End;

return YueKa