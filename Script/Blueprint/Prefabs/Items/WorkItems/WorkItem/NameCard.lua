---@class NameCard_C:UGCBattleItemHandleBase
--Edit Below--
local NameCard = {}


--- func 能否创建物品Handle(服务端生效)
---@return bool @是否允许创建物品Handle, 若不允许，物品也将创建失败
-- function NameCard:CanCreateItemHandleV2()
--     return NameCard.SuperClass.CanCreateItemHandleV2(self);
-- end

--- func 当创建物品Handle后回调，可重载并自定义(服务端生效)
--  function NameCard:OnCreateItemHandleV2()
--     NameCard.SuperClass.OnCreateItemHandleV2(self);
--  end

--- func 能否销毁物品Handle，可重载并自定义(服务端生效)
---@return bool 是否允许销毁Handle, 若不允许，物品移除或丢弃也可能失败
-- function NameCard:CanDestoryItemHandleV2()
--     return NameCard.SuperClass.CanDestoryItemHandleV2(self);
-- end

--- func 销毁物品Handle前回调，可重载并自定义(服务端生效)
-- function NameCard:OnDestoryItemHandleV2()
--     NameCard.SuperClass.OnDestoryItemHandleV2(self);
-- end

--- func 能否更新此物品实例，可重载并自定义(服务端生效)
---@param NewItemCount number 新物品数量
---@param OldItemCount number 旧物品数量
---@return 是否允许物品数量更新，若不允许，物品添加或移除操作可能失败
-- function NameCard:CanUpdateItemCountV2(NewItemCount, OldItemCount)
--     return NameCard.SuperClass.CanUpdateItemCountV2(self, NewItemCount, OldItemCount);
-- end

--- func 物品数量更新后回调，可重载并自定义(服务端生效)
--- 购买改名卡自动使用：物品新增时直接给玩家NameCount+1并从背包移除
---@param NewItemCount number 新物品数量
---@param OldItemCount number 旧物品数量
function NameCard:OnUpdateItemCountV2(NewItemCount, OldItemCount)
    --[[ output log disabled ]]
    NameCard.SuperClass.OnUpdateItemCountV2(self, NewItemCount, OldItemCount)
    if UGCGameSystem.IsServer() and NewItemCount > OldItemCount then
        --[[ output log disabled ]]
        local OwnBackpackComponent = UGCItemSystemV2.GetOwnBackpackComponent(self)
        local PlayerController = OwnBackpackComponent:GetOwner()
        --[[ output log disabled ]]
        local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController)
        if PlayerPawn then
            local currentNameCount = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "NameCount") or 0
            --[[ output log disabled ]]
            UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "NameCount", currentNameCount + 1)
            --[[ output log disabled ]]
            -- 从背包移除改名卡
            UGCBackpackSystemV2.RemoveItemV2(PlayerPawn, 8310056, 1)
            --[[ output log disabled ]]
        else
            ugcprint("【NameCard+OnUpdateItemCountV2】错误: 无法获取PlayerPawn")
        end
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
end

--- func 能否使用物品，可重载并自定义(服务端生效)
---@return 物品是否能够被使用
-- function NameCard:CanUseV2()
--     return NameCard.SuperClass.CanUseV2(self);
-- end

--- func 当物品被使用回调，可重载并自定义(服务端生效)
-- function NameCard:OnUseV2()
--     NameCard.SuperClass.OnUseV2(self);
-- end

--- func 当物品被取消使用，与UseItem对应，用于清理状态，应当支持多次调用，不产生额外副作用，移除物品时自动调用，可重载并自定义(服务端生效)
-- function NameCard:OnDisuseV2()
--     NameCard.SuperClass.OnDisuseV2(self);
-- end

--- func 当物品开始使用时回调，可重载并自定义(服务端生效)
--- 手动从背包使用改名卡：不弹UI，直接给玩家NameCount属性+1并销毁物品
function NameCard:UGC_OnStartUse()
    --[[ output log disabled ]]
    NameCard.SuperClass.UGC_OnStartUse(self)
    if UGCGameSystem.IsServer() then
        --[[ output log disabled ]]
        local OwnBackpackComponent = UGCItemSystemV2.GetOwnBackpackComponent(self)
        local PlayerController = OwnBackpackComponent:GetOwner()
        --[[ output log disabled ]]
        local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController)
        if PlayerPawn then
            local currentNameCount = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "NameCount") or 0
            --[[ output log disabled ]]
            UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "NameCount", currentNameCount + 1)
            --[[ output log disabled ]]
            -- 从背包移除改名卡
            UGCBackpackSystemV2.RemoveItemV2(PlayerPawn, 8310056, 1)
            --[[ output log disabled ]]
        else
            ugcprint("【NameCard+UGC_OnStartUse】错误: 无法获取PlayerPawn")
        end
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
end

--- func 当物品停止使用时回调，可重载并自定义(服务端生效)，在OnUseV2后调用
-- function NameCard:UGC_OnStopUse(Reason)
--NameCard.SuperClass.UGC_OnStopUse(self, Reason)
-- end


return NameCard
