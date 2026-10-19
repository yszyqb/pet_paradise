---@class WorkRewardCard_C:Template_ItemHandle_C
--Edit Below--
local WorkRewardCard = {}
local WorkTimedCardHelper = require("Script.Common.Utils.WorkTimedCardHelper") -- 限时卡存档续期统一入口


--- func 能否创建物品Handle(服务端生效)
---@return bool @是否允许创建物品Handle, 若不允许，物品也将创建失败
-- function WorkRewardCard:CanCreateItemHandleV2()
--     return WorkRewardCard.SuperClass.CanCreateItemHandleV2(self);
-- end

--- func 当创建物品Handle后回调，可重载并自定义(服务端生效)
--  function WorkRewardCard:OnCreateItemHandleV2()
--     WorkRewardCard.SuperClass.OnCreateItemHandleV2(self);
--  end

--- func 能否销毁物品Handle，可重载并自定义(服务端生效)
---@return bool 是否允许销毁Handle, 若不允许，物品移除或丢弃也可能失败
-- function WorkRewardCard:CanDestoryItemHandleV2()
--     return WorkRewardCard.SuperClass.CanDestoryItemHandleV2(self);
-- end

--- func 销毁物品Handle前回调，可重载并自定义(服务端生效)
-- function WorkRewardCard:OnDestoryItemHandleV2()
--     WorkRewardCard.SuperClass.OnDestoryItemHandleV2(self);
-- end

--- func 能否更新此物品实例，可重载并自定义(服务端生效)
---@param NewItemCount number 新物品数量
---@param OldItemCount number 旧物品数量
---@return 是否允许物品数量更新，若不允许，物品添加或移除操作可能失败
-- function WorkRewardCard:CanUpdateItemCountV2(NewItemCount, OldItemCount)
--     return WorkRewardCard.SuperClass.CanUpdateItemCountV2(self, NewItemCount, OldItemCount);
-- end

--- func 物品数量更新后回调，可重载并自定义(服务端生效)
---@param NewItemCount number 新物品数量
---@param OldItemCount number 旧物品数量
-- function WorkRewardCard:OnUpdateItemCountV2(NewItemCount, OldItemCount)
--     WorkRewardCard.SuperClass.OnUpdateItemCountV2(self, NewItemCount, OldItemCount);
-- end

--- func 能否使用物品，可重载并自定义(服务端生效)
---@return 物品是否能够被使用
-- function WorkRewardCard:CanUseV2()
--     return WorkRewardCard.SuperClass.CanUseV2(self);
-- end

--- func 当物品被使用回调，可重载并自定义(服务端生效)
--- 打工收益卡：扣 1 张卡 + 把 24 小时有效期的结束时间写入玩家存档。
--- 关键：结束时间必须落存档（WorkIncomeCardEndTime），只写运行时属性 WorkIncomeTime
--- 会导致退出重进后 WorkIncomeTime 归零、卡片权益丢失（属性名单未包含 WorkIncomeTime）。
function WorkRewardCard:OnUseV2()
    WorkRewardCard.SuperClass.OnUseV2(self);
    ugcprint("【WorkRewardCard+OnUseV2】入口: itemID=" .. tostring(self.DefineID and self.DefineID.TypeSpecificID))
    if not UGCGameSystem.IsServer() then
        ugcprint("【WorkRewardCard+OnUseV2】分支: 非服务端，不处理发奖，直接返回")
        return
    end

    local OwnBackpackComponent = UGCItemSystemV2.GetOwnBackpackComponent(self)
    local PlayerController = OwnBackpackComponent and OwnBackpackComponent:GetOwner() or nil
    if not PlayerController then
        ugcprint("【WorkRewardCard+OnUseV2】错误: 未取到背包归属控制器，无法发放打工收益卡, itemID=" .. tostring(self.DefineID and self.DefineID.TypeSpecificID))
        return
    end

    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController)
    if not PlayerPawn then
        ugcprint("【WorkRewardCard+OnUseV2】错误: 未取到玩家Pawn，无法发放打工收益卡, PlayerController=" .. tostring(PlayerController))
        return
    end

    -- 先扣除道具，再落存档；存档失败时不静默退出，必须打印原因便于定位
    UGCBackpackSystemV2.RemoveItemV2(PlayerController, self.DefineID.TypeSpecificID, 1)

    local activateOk, nextEndTime = WorkTimedCardHelper.ActivateWorkIncomeCard(PlayerPawn)
    if not activateOk then
        ugcprint("【WorkRewardCard+OnUseV2】错误: 打工收益卡存档续期失败, PlayerPawn=" .. tostring(PlayerPawn))
        return
    end

    ugcprint("【WorkRewardCard+OnUseV2】出口: 打工收益卡已生效并写入存档, nextEndTime=" .. tostring(nextEndTime))
end

--- func 当物品被取消使用，与UseItem对应，用于清理状态，应当支持多次调用，不产生额外副作用，移除物品时自动调用，可重载并自定义(服务端生效)
-- function WorkRewardCard:OnDisuseV2()
--     WorkRewardCard.SuperClass.OnDisuseV2(self);
-- end

--- func 当物品开始使用时回调，可重载并自定义(服务端生效)
-- function WorkRewardCard:UGC_OnStartUse()
--     WorkRewardCard.SuperClass.UGC_OnStartUse(self)
-- end

--- func 当物品停止使用时回调，可重载并自定义(服务端生效)，在OnUseV2后调用
-- function WorkRewardCard:UGC_OnStopUse(Reason)
-- WorkRewardCard.SuperClass.UGC_OnStopUse(self, Reason)
-- end


return WorkRewardCard
