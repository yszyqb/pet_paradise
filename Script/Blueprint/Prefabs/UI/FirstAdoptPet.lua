---@class FirstAdoptPet_C:UAEUserWidget
---@field Button_39 UButton
---@field Image_59 UImage
--Edit Below--
local FirstAdoptPet = { bInitDoOnce = false } 


function FirstAdoptPet:Construct()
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
	ugcprint("【FirstAdoptPet+Button_39_OnClicked】=== 开始[首次领养按钮点击] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【FirstAdoptPet+Button_39_OnClicked】错误: PlayerController为空")
		return nil
	end
	ugcprint("【FirstAdoptPet+Button_39_OnClicked】PlayerController=" .. tostring(PlayerController))
	-- 调用服务端RPC：ServerRPC_FirstAdoptPet
	UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "KHDRPC_Call", "ServerRPC_FirstAdoptPet")
	ugcprint("【FirstAdoptPet+Button_39_OnClicked】已发送首次领养RPC")
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【FirstAdoptPet+Button_39_OnClicked】=== [首次领养按钮点击]完毕 ===")
	return nil;
end

-- [Editor Generated Lua] function define End;

return FirstAdoptPet