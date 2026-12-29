---@class AdoptUI_C:UUserWidget
--Edit Below--
local AdoptUI = { bInitDoOnce = false } 


function AdoptUI:Construct()
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Enter("AdoptUI") end)
	self:LuaInit();
end


-- function AdoptUI:Tick(MyGeometry, InDeltaTime)

-- end

-- function AdoptUI:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:

function AdoptUI:TestBtn_OnClicked()
	
	return nil;
end

function AdoptUI:PetName_Text(ReturnValue)
	return "咕咕嘎嘎";
end

function AdoptUI:PetIntroduce_Text(ReturnValue)
	return "嘎嘎";
end

-- [Editor Generated Lua] function define End;
function AdoptUI:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	self.AdoptButton.OnClicked:Add(self.AdoptButton_OnClicked, self);
	self.TestBtn.OnClicked:Add(self.TestBtn_OnClicked, self);
end

function AdoptUI:AdoptButton_OnClicked()
     
end

function AdoptUI:Destruct()
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("AdoptUI") end)
end

return AdoptUI