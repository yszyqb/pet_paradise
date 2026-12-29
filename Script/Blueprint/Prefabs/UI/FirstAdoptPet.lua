---@class FirstAdoptPet_C:UAEUserWidget
---@field Button_39 UButton
---@field Image_59 UImage
--Edit Below--
local FirstAdoptPet = { bInitDoOnce = false } 


function FirstAdoptPet:Construct()
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Enter("FirstAdoptPet") end)
	pcall(require("Script.Common.UI.UIMotionKit").BindHudButton, self, self.Button_39, self)
	self:LuaInit();
	self.Button_39.OnClicked:Add(self.Button_39_OnClicked, self);
end


-- function FirstAdoptPet:Tick(MyGeometry, InDeltaTime)

-- end

-- function FirstAdoptPet:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function FirstAdoptPet:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	
	-- [Editor Generated Lua] BindingEvent End;
end

--- Button_39 点击事件 → 调用服务端RPC首次领养宠物（免费随机抽取DJCWD池）
function FirstAdoptPet:Button_39_OnClicked()
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【FirstAdoptPet+Button_39_OnClicked】错误: PlayerController为空")
		return nil
	end
	--[[ output log disabled ]]
	-- 调用服务端RPC：ServerRPC_FirstAdoptPet
	UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "KHDRPC_Call", "ServerRPC_FirstAdoptPet")
	--[[ output log disabled ]]
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("FirstAdoptPet") end)
	pcall(function()
		if self.RemoveFromViewport then
			self:RemoveFromViewport()
		elseif self.RemoveFromParent then
			self:RemoveFromParent()
		end
	end)
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	--[[ output log disabled ]]
	return nil;
end

-- [Editor Generated Lua] function define End;

function FirstAdoptPet:Destruct()
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("FirstAdoptPet") end)
end

return FirstAdoptPet