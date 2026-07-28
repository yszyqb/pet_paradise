---@class NamePet_C:UUserWidget
---@field TextBlock_61 UTextBlock
--Edit Below--
local NamePet = { bInitDoOnce = false } 


function NamePet:Construct()
	self:LuaInit();
	
end


-- function NamePet:Tick(MyGeometry, InDeltaTime)

-- end

-- function NamePet:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function NamePet:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.TextBlock_61:BindingProperty("Text", self.TextBlock_61_Text, self);
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	-- [Editor Generated Lua] BindingEvent End;
end

function NamePet:TextBlock_61_Text(ReturnValue)
	return "";
end

-- [Editor Generated Lua] function define End;

return NamePet