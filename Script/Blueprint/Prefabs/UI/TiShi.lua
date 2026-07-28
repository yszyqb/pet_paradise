---@class TiShi_C:UUserWidget
---@field Image_51 UImage
---@field Image_230 UImage
---@field TextBlock_62 UTextBlock
--Edit Below--
local TiShi = { bInitDoOnce = false } 


function TiShi:Construct()
	ugcprint("【TiShi+Construct】=== 开始创建提示UI ===")
	self:LuaInit();
	-- 启动2秒定时器，到时自动关闭自身
	self.CloseTimer = Timer.InsertTimer(
		2,
		function()
			ugcprint("【TiShi+Construct】定时器触发，自动关闭提示UI")
			self:CloseSelf()
		end,
		false,
		"TiShiCloseTimer",
		0
	)
	ugcprint("【TiShi+Construct】=== 创建提示UI完毕 ===")
end


-- function TiShi:Tick(MyGeometry, InDeltaTime)

-- end

-- function TiShi:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function TiShi:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.Image_51.OnMouseButtonDownEvent:Bind(self.Image_51_OnMouseButtonDownEvent, self);
	self.TextBlock_62:BindingProperty("Text", self.TextBlock_62_Text, self);
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	-- [Editor Generated Lua] BindingEvent End;
end

function TiShi:Image_51_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【TiShi+Image_51_OnMouseButtonDownEvent】=== 开始点击关闭自身 ===")
	self:CloseSelf()
	ugcprint("【TiShi+Image_51_OnMouseButtonDownEvent】=== 点击关闭自身完毕 ===")
	return nil;
end

function TiShi:TextBlock_62_Text(ReturnValue)
	return self.TipText or "";
end

-- [Editor Generated Lua] function define End;

-- 关闭自身UI（移除定时器并隐藏）
function TiShi:CloseSelf()
	ugcprint("【TiShi+CloseSelf】=== 开始关闭自身 ===")
	-- 移除定时器
	if self.CloseTimer ~= nil then
		Timer.RemoveTimer(self.CloseTimer)
		self.CloseTimer = nil
		ugcprint("【TiShi+CloseSelf】定时器已移除")
	end
	-- 隐藏自身
	self:SetVisibility(ESlateVisibility.Collapsed)
	ugcprint("【TiShi+CloseSelf】=== 关闭自身完毕 ===")
end

-- 外部调用设置提示文本并显示
---@param TipText string 提示文本内容
function TiShi:InitUI(TipText)
	ugcprint(string.format("【TiShi+InitUI】=== 开始初始化, TipText: %s ===", TipText or ""))
	self.TipText = TipText or ""
	-- 重新启动2秒定时器
	if self.CloseTimer ~= nil then
		Timer.RemoveTimer(self.CloseTimer)
	end
	self.CloseTimer = Timer.InsertTimer(
		2,
		function()
			ugcprint("【TiShi+InitUI】定时器触发，自动关闭提示UI")
			self:CloseSelf()
		end,
		false,
		"TiShiCloseTimer",
		0
	)
	self:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
	ugcprint("【TiShi+InitUI】=== 初始化完毕 ===")
end

return TiShi