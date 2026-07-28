local NameChange = { bInitDoOnce = false } 


function NameChange:Construct()
	self:LuaInit();
	
end


-- function NameChange:Tick(MyGeometry, InDeltaTime)

-- end

-- function NameChange:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function NameChange:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.TextBlock_34:BindingProperty("Text", self.TextBlock_34_Text, self);
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	-- [Editor Generated Lua] BindingEvent End;
end

function NameChange:TextBlock_34_Text(ReturnValue)
	return "";
end

-- [Editor Generated Lua] function define End;

return NameChange