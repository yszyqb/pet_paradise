---@class StopWorkUI_C:UUserWidget
---@field Image_51 UImage
---@field Image_230 UImage
---@field TextBlock_62 UTextBlock
--Edit Below--
local StopWorkUI = { bInitDoOnce = false } 


function StopWorkUI:Construct()
	ugcprint("【StopWorkUI+Construct】=== 开始创建提示UI ===")
	self:LuaInit();
	-- 启动2秒定时器，到时自动关闭自身
	self.CloseTimer = Timer.InsertTimer(
		2,
		function()
			--[[ output log disabled ]]
			self:CloseSelf()
		end,
		false,
		"TiShiCloseTimer",
		0
	)
	ugcprint("【StopWorkUI+Construct】=== 创建提示UI完毕 ===")
end


-- function StopWorkUI:Tick(MyGeometry, InDeltaTime)

-- end

-- function StopWorkUI:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function StopWorkUI:LuaInit()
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

function StopWorkUI:Image_51_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	pcall(require("Script.Common.UI.UIMotionKit").HudTap, self, self.Image_51)
	ugcprint("【StopWorkUI+Image_51_OnMouseButtonDownEvent】=== 开始点击关闭自身 ===")
	self:CloseSelf()
	ugcprint("【StopWorkUI+Image_51_OnMouseButtonDownEvent】=== 点击关闭自身完毕 ===")
	return nil;
end

function StopWorkUI:TextBlock_62_Text(ReturnValue)
	return self.TipText or "";
end

-- [Editor Generated Lua] function define End;

-- 关闭自身UI（移除定时器并隐藏）
function StopWorkUI:CloseSelf()
	--[[ output log disabled ]]
	-- 移除定时器
	if self.CloseTimer ~= nil then
		Timer.RemoveTimer(self.CloseTimer)
		self.CloseTimer = nil
		--[[ output log disabled ]]
	end
	-- 隐藏自身
	self:SetVisibility(ESlateVisibility.Collapsed)
	--[[ output log disabled ]]
end

-- 外部调用设置提示文本并显示
---@param TipText string 提示文本内容
function StopWorkUI:InitUI(TipText)
	ugcprint(string.format("【StopWorkUI+InitUI】=== 开始初始化, TipText: %s ===", TipText or ""))
	self.TipText = TipText or ""
	-- 重新启动2秒定时器
	if self.CloseTimer ~= nil then
		Timer.RemoveTimer(self.CloseTimer)
	end
	self.CloseTimer = Timer.InsertTimer(
		2,
		function()
			--[[ output log disabled ]]
			self:CloseSelf()
		end,
		false,
		"TiShiCloseTimer",
		0
	)
	self:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
	ugcprint("【StopWorkUI+InitUI】=== 初始化完毕 ===")
end

return StopWorkUI