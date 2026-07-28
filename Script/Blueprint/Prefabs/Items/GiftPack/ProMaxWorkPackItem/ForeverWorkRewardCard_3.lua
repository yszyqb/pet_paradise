---@class ForeverWorkRewardCard_3_C:Template_ItemHandle_C
--Edit Below--
local ForeverWorkRewardCard = {}

--[[V2背包事件]]--
--[[
--- func 能否创建物品Handle(服务端生效)
---@return bool @是否允许创建物品Handle, 若不允许，物品也将创建失败
-- function ForeverWorkRewardCard:CanCreateItemHandleV2()
--     return ForeverWorkRewardCard.SuperClass.CanCreateItemHandleV2(self);
-- end

--- func 当创建物品Handle后回调，可重载并自定义(服务端生效)
--  function ForeverWorkRewardCard:OnCreateItemHandleV2()
--     ForeverWorkRewardCard.SuperClass.OnCreateItemHandleV2(self);
-- end

--- func 能否销毁物品Handle，可重载并自定义(服务端生效)
---@return bool 是否允许销毁Handle, 若不允许，物品移除或丢弃也可能失败
-- function ForeverWorkRewardCard:CanDestoryItemHandleV2()
--     return ForeverWorkRewardCard.SuperClass.CanDestoryItemHandleV2(self);
-- end

--- func 销毁物品Handle前回调，可重载并自定义(服务端生效)
-- function ForeverWorkRewardCard:OnDestoryItemHandleV2()
--     ForeverWorkRewardCard.SuperClass.OnDestoryItemHandleV2(self);
-- end

--- func 能否更新此物品实例，可重载并自定义(服务端生效)
---@param NewItemCount number 新物品数量
---@param OldItemCount number 旧物品数量
---@return 是否允许物品数量更新，若不允许，物品添加或移除操作可能失败
-- function ForeverWorkRewardCard:CanUpdateItemCountV2(NewItemCount, OldItemCount)
--     return ForeverWorkRewardCard.SuperClass.CanUpdateItemCountV2(self, NewItemCount, OldItemCount);
-- end

--- func 物品数量更新后回调，可重载并自定义(服务端生效)
---@param NewItemCount number 新物品数量
---@param OldItemCount number 旧物品数量
-- function ForeverWorkRewardCard:OnUpdateItemCountV2(NewItemCount, OldItemCount)
--     ForeverWorkRewardCard.SuperClass.OnUpdateItemCountV2(self, NewItemCount, OldItemCount);
-- end

--- func 能否使用物品，可重载并自定义(服务端生效)
---@return 物品是否能够被使用
-- function ForeverWorkRewardCard:CanUseV2()
--     return ForeverWorkRewardCard.SuperClass.CanUseV2(self);
-- end

--- func 当物品被使用回调，可重载并自定义(服务端生效)
-- function ForeverWorkRewardCard:OnUseV2()
--     ForeverWorkRewardCard.SuperClass.OnUseV2(self);
-- end

--- func 当物品被取消使用，与UseItem对应，用于清理状态，应当支持多次调用，不产生额外副作用，移除物品时自动调用，可重载并自定义(服务端生效)
-- function ForeverWorkRewardCard:OnDisuseV2()
--     ForeverWorkRewardCard.SuperClass.OnDisuseV2(self);
-- end
]]--

return ForeverWorkRewardCard
