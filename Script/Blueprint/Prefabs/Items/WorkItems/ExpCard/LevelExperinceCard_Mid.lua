---@class LevelExperinceCard_Mid_C:UGCBattleItemHandleBase
--Edit Below--
local LevelExperinceCard_Mid = {}


--- func 能否创建物品Handle(服务端生效)
---@return bool @是否允许创建物品Handle, 若不允许，物品也将创建失败
-- function LevelExperinceCard_Mid:CanCreateItemHandleV2()
--     return LevelExperinceCard_Mid.SuperClass.CanCreateItemHandleV2(self);
-- end

--- func 当创建物品Handle后回调，可重载并自定义(服务端生效)
--  function LevelExperinceCard_Mid:OnCreateItemHandleV2()
--     LevelExperinceCard_Mid.SuperClass.OnCreateItemHandleV2(self);
--  end

--- func 能否销毁物品Handle，可重载并自定义(服务端生效)
---@return bool 是否允许销毁Handle, 若不允许，物品移除或丢弃也可能失败
-- function LevelExperinceCard_Mid:CanDestoryItemHandleV2()
--     return LevelExperinceCard_Mid.SuperClass.CanDestoryItemHandleV2(self);
-- end

--- func 销毁物品Handle前回调，可重载并自定义(服务端生效)
-- function LevelExperinceCard_Mid:OnDestoryItemHandleV2()
--     LevelExperinceCard_Mid.SuperClass.OnDestoryItemHandleV2(self);
-- end

--- func 能否更新此物品实例，可重载并自定义(服务端生效)
---@param NewItemCount number 新物品数量
---@param OldItemCount number 旧物品数量
---@return 是否允许物品数量更新，若不允许，物品添加或移除操作可能失败
-- function LevelExperinceCard_Mid:CanUpdateItemCountV2(NewItemCount, OldItemCount)
--     return LevelExperinceCard_Mid.SuperClass.CanUpdateItemCountV2(self, NewItemCount, OldItemCount);
-- end

--- func 物品数量更新后回调，可重载并自定义(服务端生效)
---@param NewItemCount number 新物品数量
---@param OldItemCount number 旧物品数量
-- function LevelExperinceCard_Mid:OnUpdateItemCountV2(NewItemCount, OldItemCount)
--     LevelExperinceCard_Mid.SuperClass.OnUpdateItemCountV2(self, NewItemCount, OldItemCount);
-- end

--- func 能否使用物品，可重载并自定义(服务端生效)
---@return 物品是否能够被使用
function LevelExperinceCard_Mid:CanUseV2()
    return LevelExperinceCard_Mid.SuperClass.CanUseV2(self);
end

--- func 当物品被使用回调，可重载并自定义(服务端生效)
-- function LevelExperinceCard_Mid:OnUseV2()
--     LevelExperinceCard_Mid.SuperClass.OnUseV2(self);
-- end

--- func 当物品被取消使用，与UseItem对应，用于清理状态，应当支持多次调用，不产生额外副作用，移除物品时自动调用，可重载并自定义(服务端生效)
-- function LevelExperinceCard_Mid:OnDisuseV2()
--     LevelExperinceCard_Mid.SuperClass.OnDisuseV2(self);
-- end

--- func 当物品开始使用时回调，可重载并自定义(服务端生效)
function LevelExperinceCard_Mid:UGC_OnStartUse()
    LevelExperinceCard_Mid.SuperClass.UGC_OnStartUse(self)
    if UGCGameSystem.IsServer() then
        local OwnBackpackComponent = UGCItemSystemV2.GetOwnBackpackComponent(self)
        local PlayerController = OwnBackpackComponent:GetOwner()
        UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "FWDRPC_Call", "ClientOpenUseItem", "经验卡中")
    end
end

--- func 当物品停止使用时回调，可重载并自定义(服务端生效)，在OnUseV2后调用
-- function LevelExperinceCard_Mid:UGC_OnStopUse(Reason)
--LevelExperinceCard_Mid.SuperClass.UGC_OnStopUse(self, Reason)
-- end

return LevelExperinceCard_Mid
