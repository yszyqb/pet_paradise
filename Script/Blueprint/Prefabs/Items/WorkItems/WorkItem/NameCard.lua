---@class NameCard_C:UGCBattleItemHandleBase
--Edit Below--
local LevelExperinceCard_Small = {}


--- func 能否创建物品Handle(服务端生效)
---@return bool @是否允许创建物品Handle, 若不允许，物品也将创建失败
-- function LevelExperinceCard_Small:CanCreateItemHandleV2()
--     return LevelExperinceCard_Small.SuperClass.CanCreateItemHandleV2(self);
-- end

--- func 当创建物品Handle后回调，可重载并自定义(服务端生效)
--  function LevelExperinceCard_Small:OnCreateItemHandleV2()
--     LevelExperinceCard_Small.SuperClass.OnCreateItemHandleV2(self);
--  end

--- func 能否销毁物品Handle，可重载并自定义(服务端生效)
---@return bool 是否允许销毁Handle, 若不允许，物品移除或丢弃也可能失败
-- function LevelExperinceCard_Small:CanDestoryItemHandleV2()
--     return LevelExperinceCard_Small.SuperClass.CanDestoryItemHandleV2(self);
-- end

--- func 销毁物品Handle前回调，可重载并自定义(服务端生效)
-- function LevelExperinceCard_Small:OnDestoryItemHandleV2()
--     LevelExperinceCard_Small.SuperClass.OnDestoryItemHandleV2(self);
-- end

--- func 能否更新此物品实例，可重载并自定义(服务端生效)
---@param NewItemCount number 新物品数量
---@param OldItemCount number 旧物品数量
---@return 是否允许物品数量更新，若不允许，物品添加或移除操作可能失败
-- function LevelExperinceCard_Small:CanUpdateItemCountV2(NewItemCount, OldItemCount)
--     return LevelExperinceCard_Small.SuperClass.CanUpdateItemCountV2(self, NewItemCount, OldItemCount);
-- end

--- func 物品数量更新后回调，可重载并自定义(服务端生效)
--- 购买改名卡自动使用：物品新增时直接给玩家NameCount+1并从背包移除
---@param NewItemCount number 新物品数量
---@param OldItemCount number 旧物品数量
function LevelExperinceCard_Small:OnUpdateItemCountV2(NewItemCount, OldItemCount)
    ugcprint("【NameCard+OnUpdateItemCountV2】=== 开始[改名卡数量变更] ===, NewItemCount=" .. tostring(NewItemCount) .. ", OldItemCount=" .. tostring(OldItemCount))
    LevelExperinceCard_Small.SuperClass.OnUpdateItemCountV2(self, NewItemCount, OldItemCount)
    if UGCGameSystem.IsServer() and NewItemCount > OldItemCount then
        ugcprint("【NameCard+OnUpdateItemCountV2】物品新增，自动使用")
        local OwnBackpackComponent = UGCItemSystemV2.GetOwnBackpackComponent(self)
        local PlayerController = OwnBackpackComponent:GetOwner()
        ugcprint("【NameCard+OnUpdateItemCountV2】PlayerController=" .. tostring(PlayerController))
        local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController)
        if PlayerPawn then
            local currentNameCount = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "NameCount") or 0
            ugcprint("【NameCard+OnUpdateItemCountV2】当前玩家NameCount=" .. tostring(currentNameCount))
            UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "NameCount", currentNameCount + 1)
            ugcprint("【NameCard+OnUpdateItemCountV2】玩家NameCount已+1, 现值为" .. tostring(currentNameCount + 1))
            -- 从背包移除改名卡
            UGCBackpackSystemV2.RemoveItemV2(PlayerPawn, 8310056, 1)
            ugcprint("【NameCard+OnUpdateItemCountV2】已从背包移除改名卡")
        else
            ugcprint("【NameCard+OnUpdateItemCountV2】错误: 无法获取PlayerPawn")
        end
    else
        ugcprint("【NameCard+OnUpdateItemCountV2】非新增场景，跳过: IsServer=" .. tostring(UGCGameSystem.IsServer()))
    end
    ugcprint("【NameCard+OnUpdateItemCountV2】=== [改名卡数量变更]完毕 ===")
end

--- func 能否使用物品，可重载并自定义(服务端生效)
---@return 物品是否能够被使用
-- function LevelExperinceCard_Small:CanUseV2()
--     return LevelExperinceCard_Small.SuperClass.CanUseV2(self);
-- end

--- func 当物品被使用回调，可重载并自定义(服务端生效)
-- function LevelExperinceCard_Small:OnUseV2()
--     LevelExperinceCard_Small.SuperClass.OnUseV2(self);
-- end

--- func 当物品被取消使用，与UseItem对应，用于清理状态，应当支持多次调用，不产生额外副作用，移除物品时自动调用，可重载并自定义(服务端生效)
-- function LevelExperinceCard_Small:OnDisuseV2()
--     LevelExperinceCard_Small.SuperClass.OnDisuseV2(self);
-- end

--- func 当物品开始使用时回调，可重载并自定义(服务端生效)
--- 手动从背包使用改名卡：不弹UI，直接给玩家NameCount属性+1并销毁物品
function LevelExperinceCard_Small:UGC_OnStartUse()
    ugcprint("【NameCard+UGC_OnStartUse】=== 开始[使用改名卡] ===")
    LevelExperinceCard_Small.SuperClass.UGC_OnStartUse(self)
    if UGCGameSystem.IsServer() then
        ugcprint("【NameCard+UGC_OnStartUse】服务端执行")
        local OwnBackpackComponent = UGCItemSystemV2.GetOwnBackpackComponent(self)
        local PlayerController = OwnBackpackComponent:GetOwner()
        ugcprint("【NameCard+UGC_OnStartUse】PlayerController=" .. tostring(PlayerController))
        local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController)
        if PlayerPawn then
            local currentNameCount = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "NameCount") or 0
            ugcprint("【NameCard+UGC_OnStartUse】当前玩家NameCount=" .. tostring(currentNameCount))
            UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "NameCount", currentNameCount + 1)
            ugcprint("【NameCard+UGC_OnStartUse】玩家NameCount已+1, 现值为" .. tostring(currentNameCount + 1))
            -- 从背包移除改名卡
            UGCBackpackSystemV2.RemoveItemV2(PlayerPawn, 8310056, 1)
            ugcprint("【NameCard+UGC_OnStartUse】已从背包移除改名卡")
        else
            ugcprint("【NameCard+UGC_OnStartUse】错误: 无法获取PlayerPawn")
        end
    else
        ugcprint("【NameCard+UGC_OnStartUse】客户端跳过")
    end
    ugcprint("【NameCard+UGC_OnStartUse】=== [使用改名卡]完毕 ===")
end

--- func 当物品停止使用时回调，可重载并自定义(服务端生效)，在OnUseV2后调用
-- function LevelExperinceCard_Small:UGC_OnStopUse(Reason)
--LevelExperinceCard_Small.SuperClass.UGC_OnStopUse(self, Reason)
-- end


return LevelExperinceCard_Small
