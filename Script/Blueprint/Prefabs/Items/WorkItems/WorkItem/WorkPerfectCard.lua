---@class WorkPerfectCard_C:UGCBattleItemHandleBase
--Edit Below--
local WorkPerfectCard = {}

--[[经典背包事件]] --
--[[
--- func 处理物品的拾取(服务端生效)
---@return bool @是否拾取该物品, 返回true才能拾取进背包
-- function WorkPerfectCard:HandlePickup(ItemContainer, PickupInfo, Reason)
--    return WorkPerfectCard.SuperClass.HandlePickup(self, ItemContainer, PickupInfo, Reason)
-- end

--- func 处理物品的丢弃(服务端生效)
---@return bool @是否丢弃该物品, 返回true才会丢弃
-- function WorkPerfectCard:HandleDrop(InCount, Reason)
--    return WorkPerfectCard.SuperClass.HandleDrop(self, InCount, Reason)
-- end

--- func 处理物品的取出(服务端生效)
---@return number @可取出物品数量
-- function WorkPerfectCard:HandleTake(TakeCount, TotalCount)
--    return WorkPerfectCard.SuperClass.HandleTake(self, TakeCount, TotalCount)
-- end

--- func 处理物品的使用(服务端生效)
---@return bool @使用是否成功
-- function WorkPerfectCard:HandleUse(Target, Reason)
--    return WorkPerfectCard.SuperClass.HandleUse(self, Target, Reason)
-- end

--- func 处理物品的取消使用(服务端生效)
---@return bool @取消使用是否成功
-- function WorkPerfectCard:HandleDisuse(Reason)
--    return WorkPerfectCard.SuperClass.HandleDisuse(self, Reason)
-- end

--- func 尝试取消使用物品，仅尝试(服务端生效)
---@return bool @物品能否取消使用
-- function WorkPerfectCard:HandleTryDisuse(Reason)
--    return WorkPerfectCard.SuperClass.HandleTryDisuse(self, Reason)
-- end

--- func 处理物品的有效性(服务端生效)
-- function WorkPerfectCard:HandleEnable(bEnable)
--    WorkPerfectCard.SuperClass.HandleEnable(self, bEnable)
-- end

--- func 处理物品的清除(服务端生效)
---@return bool @清除物品是否成功
-- function WorkPerfectCard:HanldeCleared()
--    return WorkPerfectCard.SuperClass.HanldeCleared(self)
-- end
]] --


--- func 能否创建物品Handle(服务端生效)
---@return bool @是否允许创建物品Handle, 若不允许，物品也将创建失败
-- function WorkPerfectCard:CanCreateItemHandleV2()
--     return WorkPerfectCard.SuperClass.CanCreateItemHandleV2(self);
-- end

--- func 当创建物品Handle后回调，可重载并自定义(服务端生效)
--  function WorkPerfectCard:OnCreateItemHandleV2()
--     WorkPerfectCard.SuperClass.OnCreateItemHandleV2(self);
--  end

--- func 能否销毁物品Handle，可重载并自定义(服务端生效)
---@return bool 是否允许销毁Handle, 若不允许，物品移除或丢弃也可能失败
-- function WorkPerfectCard:CanDestoryItemHandleV2()
--     return WorkPerfectCard.SuperClass.CanDestoryItemHandleV2(self);
-- end

--- func 销毁物品Handle前回调，可重载并自定义(服务端生效)
-- function WorkPerfectCard:OnDestoryItemHandleV2()
--     WorkPerfectCard.SuperClass.OnDestoryItemHandleV2(self);
-- end

--- func 能否更新此物品实例，可重载并自定义(服务端生效)
---@param NewItemCount number 新物品数量
---@param OldItemCount number 旧物品数量
---@return 是否允许物品数量更新，若不允许，物品添加或移除操作可能失败
-- function WorkPerfectCard:CanUpdateItemCountV2(NewItemCount, OldItemCount)
--     return WorkPerfectCard.SuperClass.CanUpdateItemCountV2(self, NewItemCount, OldItemCount);
-- end

--- func 物品数量更新后回调，可重载并自定义(服务端生效)
---@param NewItemCount number 新物品数量
---@param OldItemCount number 旧物品数量
-- function WorkPerfectCard:OnUpdateItemCountV2(NewItemCount, OldItemCount)
--     WorkPerfectCard.SuperClass.OnUpdateItemCountV2(self, NewItemCount, OldItemCount);
-- end

--- func 能否使用物品，可重载并自定义(服务端生效)
---@return 物品是否能够被使用
-- function WorkPerfectCard:CanUseV2()
--     return WorkPerfectCard.SuperClass.CanUseV2(self);
-- end

--- func 当物品被使用回调，可重载并自定义(服务端生效)
-- function WorkPerfectCard:OnUseV2()
--     WorkPerfectCard.SuperClass.OnUseV2(self);
-- end

--- func 当物品被取消使用，与UseItem对应，用于清理状态，应当支持多次调用，不产生额外副作用，移除物品时自动调用，可重载并自定义(服务端生效)
-- function WorkPerfectCard:OnDisuseV2()
--     WorkPerfectCard.SuperClass.OnDisuseV2(self);
-- end

--- func 当物品开始使用时回调，可重载并自定义(服务端生效)
function WorkPerfectCard:UGC_OnStartUse()
    WorkPerfectCard.SuperClass.UGC_OnStartUse(self)
    if UGCGameSystem.IsServer() then
        local OwnBackpackComponent = UGCItemSystemV2.GetOwnBackpackComponent(self)
        local PlayerController = OwnBackpackComponent:GetOwner()
        UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "FWDRPC_Call", "ClientOpenUseItem", "完美打工卡")
    end
end

--- func 当物品停止使用时回调，可重载并自定义(服务端生效)，在OnUseV2后调用
-- function WorkPerfectCard:UGC_OnStopUse(Reason)
-- WorkPerfectCard.SuperClass.UGC_OnStopUse(self, Reason)
-- end


return WorkPerfectCard
