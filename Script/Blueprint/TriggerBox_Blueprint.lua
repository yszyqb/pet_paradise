---@class TriggerBox_Blueprint_C:TriggerBox
--Edit Below--
local BackpackCapacityHelper = require("Script.Common.Utils.BackpackCapacityHelper") -- 【项5】背包容量统一守卫

local TriggerBox_Blueprint = {}

function TriggerBox_Blueprint:ReceiveBeginPlay()
	TriggerBox_Blueprint.SuperClass.ReceiveBeginPlay(self)
	self:LuaInit()
end

--[[
function TriggerBox_Blueprint:ReceiveTick(DeltaTime)
    TriggerBox_Blueprint.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function TriggerBox_Blueprint:ReceiveEndPlay()
    TriggerBox_Blueprint.SuperClass.ReceiveEndPlay(self)
end
--]]

--[[
function TriggerBox_Blueprint:GetReplicatedProperties()
    return
end
--]]

--[[
function TriggerBox_Blueprint:GetAvailableServerRPCs()
    return
end
--]]

-- [Editor Generated Lua] function define Begin:
function TriggerBox_Blueprint:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;

	-- [Editor Generated Lua] BindingEvent Begin:
	self.CollisionComponent.OnComponentBeginOverlap:Add(self.CollisionComponent_OnComponentBeginOverlap, self);
	self.CollisionComponent.OnComponentEndOverlap:Add(self.CollisionComponent_OnComponentEndOverlap, self);
	-- [Editor Generated Lua] BindingEvent End;
end

function TriggerBox_Blueprint:CollisionComponent_OnComponentBeginOverlap(OverlappedComponent, OtherActor, OtherComp,
																		 OtherBodyIndex, bFromSweep, SweepResult)
	--[[ output log disabled ]]
	-- 【项5】背包容量前置拦截：满包时提示玩家（离场移除逻辑不变）
	BackpackCapacityHelper.TryAddItem(OtherActor, 8310046, 3, "TriggerBox.ItemPickup")
	return nil;
end

function TriggerBox_Blueprint:CollisionComponent_OnComponentEndOverlap(OverlappedComponent, OtherActor, OtherComp,
																	   OtherBodyIndex)
	--[[ output log disabled ]]
	UGCBackpackSystemV2.RemoveItemV2(OtherActor, 8310046, 3)
	return nil;
end

-- [Editor Generated Lua] function define End;

return TriggerBox_Blueprint
