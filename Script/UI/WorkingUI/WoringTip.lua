---@class WoringTip_C:UUserWidget
---@field TextBlock_166 UTextBlock
--Edit Below--
local WorkingBtn = { bInitDoOnce = false } 


function WorkingBtn:Construct()
	self:LuaInit();
	
end


-- function WorkingBtn:Tick(MyGeometry, InDeltaTime)

-- end

-- function WorkingBtn:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function WorkingBtn:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	self.Btn.OnClicked:Add(self.Btn_OnClicked, self);
	-- [Editor Generated Lua] BindingEvent End;
end

function WorkingBtn:Btn_OnClicked()
	return nil;
end

-- [Editor Generated Lua] function define End;

return WorkingBtn