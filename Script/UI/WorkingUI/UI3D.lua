---@class UI3D_C:UUserWidget
---@field ProgressBar_37 UProgressBar
---@field TextBlock UTextBlock
---@field TextBlock1 UTextBlock
---@field Text FText
--Edit Below--
local UI3D = { bInitDoOnce = false } 


function UI3D:Construct()
	self:LuaInit();
end


-- function UI3D:Tick(MyGeometry, InDeltaTime)

-- end

-- function UI3D:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function UI3D:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.ProgressBar_37:BindingProperty("FillColorAndOpacity", self.ProgressBar_37_FillColorAndOpacity, self);
	self.TextBlock:BindingProperty("Text", self.TextBlock_Text, self);
	 
          self.ProgressBar_37.ProgressBar_37:SetPercent(0.1)
	self.ProgressBar_37:BindingProperty("Percent", self.ProgressBar_37_Percent, self);
	self.TextBlock1:BindingProperty("Text", self.TextBlock_187_Text, self);
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	-- [Editor Generated Lua] BindingEvent End;
end

function UI3D:ReceiveBeginPlay()
	-- self.TextBlock1:SetText("宠物状态11")
	-- ugcprint("ui设置文本成功")
	-- self.TextBlock:SetText("宠物状态")
	
	-- self.ProgressBar_37:SetPercent(0.1);
	-- ugcprint("ui设置百分比成功")
end

function UI3D:ProgressBar_37_FillColorAndOpacity(ReturnValue)
	return { };
end



function UI3D:TextBlock_Text(ReturnValue)
	return "";
end

function UI3D:ProgressBar_37_Percent(ReturnValue)
	return 0;
end

function UI3D:TextBlock_187_Text(ReturnValue)
	return "";
end

-- [Editor Generated Lua] function define End;

return UI3D