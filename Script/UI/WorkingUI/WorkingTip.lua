---@class WorkingTip_C:UUserWidget
---@field TextBlock_166 UTextBlock
--Edit Below--
local WorkingTip = { bInitDoOnce = false } 


function WorkingTip:Construct()
	self:LuaInit();
	
end


-- function WorkingTip:Tick(MyGeometry, InDeltaTime)

-- end

-- function WorkingTip:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function WorkingTip:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.TextBlock_166:BindingProperty("Text", self.TextBlock_166_Text, self);
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	-- [Editor Generated Lua] BindingEvent End;
end

function WorkingTip:TextBlock_166_Text(ReturnValue)
	return "";
end

-- [Editor Generated Lua] function define End;

return WorkingTip