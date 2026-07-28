---@class EquipmentCooling_C:UUserWidget
---@field UTRichTextBlock_31 UUTRichTextBlock
--Edit Below--
local EquipmentCooling = { bInitDoOnce = false } 

function EquipmentCooling:Construct()
	ugcprint("[EquipmentCooling] Construct 冷却UI显示")
	self:_InitCheckTimer()
	self:LuaInit();

	-- 向触发盒注册
	if self.TriggerOwner then
		self.TriggerOwner.CoolingUI = self
		ugcprint("[EquipmentCooling] 已向触发盒注册")
	end
end

--- 获取TriggerOwner中任意设施的Actor
local function getRideActor(triggerOwner)
    if not triggerOwner then return nil end
    return triggerOwner.MumaActor or triggerOwner.MotianlunActor or triggerOwner.TiaoloujiActor
end

--- 启动Phase检查定时器，Phase变为idle后自动销毁
function EquipmentCooling:_InitCheckTimer()
	UGCGameSystem.ClearTimer(self, self._CheckTimer)
	self._CheckTimer = UGCGameSystem.SetTimer(self, function()
		-- 获取设施Actor，检查Phase是否已变为idle
		local actor = getRideActor(self.TriggerOwner)
		if not actor then
			-- 没有Actor引用，等待3秒后销毁
			ugcprint("[EquipmentCooling] 无Actor引用，3秒后销毁")
			self._CheckTimer = nil
			self:DestroySelf()
			return
		end

		local phase = actor.Phase or "idle"
		if phase == "idle" then
			-- 设施已完成减速，冷却结束
			ugcprint("[EquipmentCooling] Phase=idle，冷却结束，自动销毁")
			self._CheckTimer = nil
			self:DestroySelf()
		end
	end, 0.5, true)
	ugcprint("[EquipmentCooling] Phase检查定时器已启动")
end

function EquipmentCooling:DestroySelf()
	if self.TriggerOwner then
		self.TriggerOwner.CoolingUI = nil
	end
	UGCGameSystem.ClearTimer(self, self._CheckTimer)
	self._CheckTimer = nil
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("[EquipmentCooling] 冷却UI已销毁")
end

-- [Editor Generated Lua] function define Begin:
function EquipmentCooling:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;

	-- [Editor Generated Lua] BindingEvent Begin:
	-- [Editor Generated Lua] BindingEvent End;
end

-- [Editor Generated Lua] function define End;

return EquipmentCooling
