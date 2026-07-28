---@class Gold_C:Template_ItemHandle_Comsum_C
--Edit Below--
local Gold = {} 


--- func 能否创建物品Handle(服务端生效)
---@return bool @是否允许创建物品Handle, 若不允许，物品也将创建失败
-- function Gold:CanCreateItemHandleV2()
--     return Gold.SuperClass.CanCreateItemHandleV2(self);
-- end

--- func 当创建物品Handle后回调，可重载并自定义(服务端生效)
--  function Gold:OnCreateItemHandleV2()
--     Gold.SuperClass.OnCreateItemHandleV2(self);
--  end

--- func 能否销毁物品Handle，可重载并自定义(服务端生效)
---@return bool 是否允许销毁Handle, 若不允许，物品移除或丢弃也可能失败
-- function Gold:CanDestoryItemHandleV2()
--     return Gold.SuperClass.CanDestoryItemHandleV2(self);
-- end

--- func 销毁物品Handle前回调，可重载并自定义(服务端生效)
-- function Gold:OnDestoryItemHandleV2()
--     Gold.SuperClass.OnDestoryItemHandleV2(self);
-- end

--- func 能否更新此物品实例，可重载并自定义(服务端生效)
---@param NewItemCount number 新物品数量
---@param OldItemCount number 旧物品数量
---@return 是否允许物品数量更新，若不允许，物品添加或移除操作可能失败
-- function Gold:CanUpdateItemCountV2(NewItemCount, OldItemCount)
--     return Gold.SuperClass.CanUpdateItemCountV2(self, NewItemCount, OldItemCount);
-- end

--- func 物品数量更新后回调，可重载并自定义(服务端生效)
---@param NewItemCount number 新物品数量
---@param OldItemCount number 旧物品数量
-- function Gold:OnUpdateItemCountV2(NewItemCount, OldItemCount)
--     Gold.SuperClass.OnUpdateItemCountV2(self, NewItemCount, OldItemCount);
-- end

--- func 能否使用物品，可重载并自定义(服务端生效)
---@return 物品是否能够被使用
-- function Gold:CanUseV2()
--     return Gold.SuperClass.CanUseV2(self);
-- end

--- func 当物品被使用回调，可重载并自定义(服务端生效)
    function Gold:OnUseV2()
        Gold.SuperClass.OnUseV2(self);
        --ugcprint("道具使用")
        local OwnBackpackComponent = UGCItemSystemV2.GetOwnBackpackComponent(self) --获取背包组件
        local PlayerController = OwnBackpackComponent:GetOwner()
        local ItemCount = UGCBackpackSystemV2.GetItemCountV2(PlayerController, 8310055)
        local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController)
        UGCGameSystem.SendModeCustomEvent("GoldIncrease", PlayerPawn, ItemCount)
        UGCBackpackSystemV2.RemoveItemV2(PlayerController, 8310055, ItemCount)
        ugcprint("道具使用成功"..tostring(ItemCount).."个"..tostring(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "Gold")))
        --ugcprint("道具使用成功")
    end

--- func 当物品被取消使用，与UseItem对应，用于清理状态，应当支持多次调用，不产生额外副作用，移除物品时自动调用，可重载并自定义(服务端生效)
-- function Gold:OnDisuseV2()
--     Gold.SuperClass.OnDisuseV2(self);
-- end

--- func 当物品开始使用时回调，可重载并自定义(服务端生效)
-- function Gold:UGC_OnStartUse()
--     Gold.SuperClass.UGC_OnStartUse(self)
-- end

--- func 当物品停止使用时回调，可重载并自定义(服务端生效)，在OnUseV2后调用
-- function Gold:UGC_OnStopUse(Reason)
    -- Gold.SuperClass.UGC_OnStopUse(self, Reason)
-- end


return Gold