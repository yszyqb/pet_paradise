---@class PawnPower_C:UUserWidget
---@field Button_11 UButton
--Edit Below--
local PawnPower = { bInitDoOnce = false } 


function PawnPower:Construct()
	self:LuaInit();
	
end


-- function PawnPower:Tick(MyGeometry, InDeltaTime)

-- end

-- function PawnPower:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function PawnPower:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	self.Button_11.OnClicked:Add(self.Button_11_OnClicked, self);
	-- [Editor Generated Lua] BindingEvent End;
end

function PawnPower:Button_11_OnClicked()
	-- 读取当前宠物引用
	local petActor = _G._PowerCharmCurrentPet
	if not petActor then
		ugcprint("[PawnPower] 没有当前宠物，无法助力")
		return nil
	end
	-- 通过RPC通知服务端执行助力
	local localPC = UGCGameSystem.GetLocalPlayerController()
	if not localPC then
		ugcprint("[PawnPower] 无法获取本地PlayerController")
		return nil
	end
	UnrealNetwork.CallUnrealRPC(localPC, localPC, "KHDRPC_Call", "ServerRPC_BoostPet", petActor)
	-- 点击后关闭UI（服务端成功助力后会通过RefreshPetPowerUI事件刷新头顶显示）
	self:SetVisibility(ESlateVisibility.Collapsed)
	return nil
end

-- [Editor Generated Lua] function define End;

return PawnPower