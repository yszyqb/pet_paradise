---@class WorkMult_C:UGCBattleItemHandleBase
--Edit Below--
local WorkMult = {}


--- func 能否创建物品Handle(服务端生效)
---@return bool @是否允许创建物品Handle, 若不允许，物品也将创建失败
-- function WorkMult:CanCreateItemHandleV2()
--     return WorkMult.SuperClass.CanCreateItemHandleV2(self);
-- end

--- func 当创建物品Handle后回调，可重载并自定义(服务端生效)
--  function WorkMult:OnCreateItemHandleV2()
--     WorkMult.SuperClass.OnCreateItemHandleV2(self);
--  end

--- func 能否销毁物品Handle，可重载并自定义(服务端生效)
---@return bool 是否允许销毁Handle, 若不允许，物品移除或丢弃也可能失败
-- function WorkMult:CanDestoryItemHandleV2()
--     return WorkMult.SuperClass.CanDestoryItemHandleV2(self);
-- end

--- func 销毁物品Handle前回调，可重载并自定义(服务端生效)
-- function WorkMult:OnDestoryItemHandleV2()
--     WorkMult.SuperClass.OnDestoryItemHandleV2(self);
-- end

--- func 能否更新此物品实例，可重载并自定义(服务端生效)
---@param NewItemCount number 新物品数量
---@param OldItemCount number 旧物品数量
---@return 是否允许物品数量更新，若不允许，物品添加或移除操作可能失败
-- function WorkMult:CanUpdateItemCountV2(NewItemCount, OldItemCount)
--     return WorkMult.SuperClass.CanUpdateItemCountV2(self, NewItemCount, OldItemCount);
-- end

--- func 物品数量更新后回调，可重载并自定义(服务端生效)
---@param NewItemCount number 新物品数量
---@param OldItemCount number 旧物品数量
-- function WorkMult:OnUpdateItemCountV2(NewItemCount, OldItemCount)
--     WorkMult.SuperClass.OnUpdateItemCountV2(self, NewItemCount, OldItemCount);
-- end

--- func 能否使用物品，可重载并自定义(服务端生效)
---@return 物品是否能够被使用
-- function WorkMult:CanUseV2()
--     return WorkMult.SuperClass.CanUseV2(self);
-- end

--- func 当物品被使用回调，可重载并自定义(服务端生效)
function WorkMult:OnUseV2()
    WorkMult.SuperClass.OnUseV2(self);
    if UGCGameSystem.IsServer() then
        local OwnBackpackComponent = UGCItemSystemV2.GetOwnBackpackComponent(self)
        local PlayerController = OwnBackpackComponent:GetOwner()
        local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController)
        UGCBackpackSystemV2.RemoveItemV2(PlayerController, self.DefineID.TypeSpecificID, 1)
        UGCAttributeSystem.AddGameAttributeValue(PlayerPawn, 'WorkDouble', 10)
        ugcprint("玩家消耗翻倍卡: 10"..UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, 'WorkDouble'))
    end
end

--- func 当物品被取消使用，与UseItem对应，用于清理状态，应当支持多次调用，不产生额外副作用，移除物品时自动调用，可重载并自定义(服务端生效)
-- function WorkMult:OnDisuseV2()
--     WorkMult.SuperClass.OnDisuseV2(self);
-- end

--- func 当物品开始使用时回调，可重载并自定义(服务端生效)
-- function WorkMult:UGC_OnStartUse()
--     WorkMult.SuperClass.UGC_OnStartUse(self)
-- end

--- func 当物品停止使用时回调，可重载并自定义(服务端生效)，在OnUseV2后调用
-- function WorkMult:UGC_OnStopUse(Reason)
-- WorkMult.SuperClass.UGC_OnStopUse(self, Reason)
-- end

return WorkMult
