---@class HelpLienCard_C:Template_ItemHandle_C
--Edit Below--
local WorkRewardCard = {}
local WorkTimedCardHelper = require("Script.Common.Utils.WorkTimedCardHelper")
local BatchUseItemConfig = require("Script.Common.BatchUseItemConfig") -- 宠物清理卡时长统一取自批量使用道具配置

local function GetBackpackOwner(self)
    local backpack = UGCItemSystemV2.GetOwnBackpackComponent(self)
    if not backpack then
        return nil
    end

    return backpack:GetOwner()
end

local function GetOwner(self)
    local owner = GetBackpackOwner(self)
    if not owner then
        return nil
    end

    local ok, playerPawn = pcall(function()
        return UGCGameSystem.GetPlayerPawnByPlayerController(owner)
    end)
    if ok and playerPawn then
        return playerPawn
    end

    return owner
end

-- BUG3 修复：UGCBattleItem 8310014（宠物清理卡）的 Consumable 为 false，引擎不会自动扣除。
-- 本脚本此前只激活限时权益、从未扣除道具，导致同一张卡可无限重复使用。
-- 扣除口径与 CF_KHDRPC.ServerReceiveUseItem / BackpackArchiveHelper 一致：服务端显式 RemoveItemV2 + 前后库存回读确认。
local PET_CLEAN_CARD_ITEM_ID = 8310014 -- 宠物清理卡兜底道具ID

--- 解析本次要扣除的宠物清理卡道具ID，蓝图上 DefineID 异常时回退到配置常量。
--- @param itemHandle userdata 当前物品Handle
--- @return number itemId 实际扣除的道具ID
local function ResolveCleanCardItemID(itemHandle)
    local defineId = itemHandle and itemHandle.DefineID or nil -- 物品定义ID结构
    local typeSpecificId = defineId and tonumber(defineId.TypeSpecificID) or nil -- 物品类型内唯一ID
    local itemId = typeSpecificId and typeSpecificId > 0 and math.floor(typeSpecificId) or PET_CLEAN_CARD_ITEM_ID -- 最终扣除使用的道具ID
    return itemId
end

--- 服务端显式扣除 1 张宠物清理卡，并以扣除前后库存回读确认扣除结果。
--- @param itemHandle userdata 当前物品Handle
--- @return boolean consumeOk 是否确认扣除成功
--- @return string consumeMessage 结果说明
local function ConsumeCleanCard(itemHandle)
    local controller = GetBackpackOwner(itemHandle) -- 背包所属玩家控制器
    local itemId = ResolveCleanCardItemID(itemHandle) -- 本次扣除的道具ID
    if not controller then
        ugcprint("【HelpLienCard+ConsumeCleanCard】错误: 玩家控制器为空，无法扣除宠物清理卡")
        return false, "控制器为空"
    end
    if controller:HasAuthority() ~= true then
        ugcprint("【HelpLienCard+ConsumeCleanCard】错误: 当前不是服务端，拒绝扣除道具, Controller=" .. tostring(controller))
        return false, "非服务端"
    end

    local beforeOk, beforeValue = pcall(function() -- 扣除前库存查询是否成功及查询结果
        return UGCBackpackSystemV2.GetItemCountV2(controller, itemId)
    end)
    local beforeCount = beforeOk and math.max(0, math.floor(tonumber(beforeValue) or 0)) or -1 -- 扣除前库存，-1 表示读取失败
    ugcprint("【HelpLienCard+ConsumeCleanCard】关键数据: ItemID=" .. tostring(itemId) .. ", BeforeOk=" .. tostring(beforeOk) .. ", BeforeCount=" .. tostring(beforeCount))
    if beforeCount <= 0 then
        ugcprint("【HelpLienCard+ConsumeCleanCard】错误: 服务端库存不足，拒绝激活宠物清理卡, BeforeCount=" .. tostring(beforeCount))
        return false, "库存不足"
    end

    local removeOk, removeError = pcall(function() -- 服务端扣除调用是否成功及错误信息
        UGCBackpackSystemV2.RemoveItemV2(controller, itemId, 1)
    end)
    if not removeOk then
        ugcprint("【HelpLienCard+ConsumeCleanCard】错误: RemoveItemV2调用异常, ItemID=" .. tostring(itemId) .. ", Error=" .. tostring(removeError))
        return false, "扣除调用异常"
    end

    local afterOk, afterValue = pcall(function() -- 扣除后库存查询是否成功及查询结果
        return UGCBackpackSystemV2.GetItemCountV2(controller, itemId)
    end)
    local afterCount = afterOk and math.max(0, math.floor(tonumber(afterValue) or 0)) or beforeCount -- 扣除后库存
    local removedCount = math.max(beforeCount - afterCount, 0) -- 服务端实际扣除数量
    ugcprint("【HelpLienCard+ConsumeCleanCard】出口: ItemID=" .. tostring(itemId) .. ", AfterOk=" .. tostring(afterOk) .. ", AfterCount=" .. tostring(afterCount) .. ", RemovedCount=" .. tostring(removedCount))
    if removedCount < 1 then
        ugcprint("【HelpLienCard+ConsumeCleanCard】错误: 扣除未确认，实际扣除数量为" .. tostring(removedCount))
        return false, "扣除未确认"
    end
    return true, "扣除成功"
end

--- 向使用者推送宠物清理卡使用结果提示，提示文案统一取自 WorkTimedCardHelper。
---@param itemHandle userdata 当前物品Handle
---@param tipText string 统一提示文案
---@return nil 无返回值
local function NotifyUseResult(itemHandle, tipText)
    local controller = GetBackpackOwner(itemHandle) -- 背包所属玩家控制器
    if not controller then
        ugcprint("【HelpLienCard+NotifyUseResult】错误: 玩家控制器为空，无法推送提示, tipText=" .. tostring(tipText))
        return
    end
    local notifyOk, notifyError = pcall(function() -- 提示RPC调用保护
        UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientShowTiShi", tipText)
    end)
    if not notifyOk then
        ugcprint("【HelpLienCard+NotifyUseResult】错误: 提示RPC调用异常, tipText=" .. tostring(tipText) .. ", Error=" .. tostring(notifyError))
    end
end

--[[V2背包事件]]--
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
function WorkRewardCard:CanUseV2()
    return GetOwner(self) ~= nil
end

--- func 当物品开始使用时回调，可重载并自定义(服务端生效)
--- 每次开始使用时重置本次使用的结算标记，保证一次使用恰好扣 1 张宠物清理卡。
function WorkRewardCard:UGC_OnStartUse()
    WorkRewardCard.SuperClass.UGC_OnStartUse(self)
    self._CleanCardUseSettled = false -- 本次使用是否已结算
    ugcprint("【HelpLienCard+UGC_OnStartUse】入口: 宠物清理卡开始使用，重置本次使用结算标记, self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self and self:HasAuthority() or false))
end

--- func 当物品被使用回调，可重载并自定义(服务端生效)
function WorkRewardCard:OnUseV2()
    WorkRewardCard.SuperClass.OnUseV2(self)
    local owner = GetOwner(self)
    if not owner then
        ugcprint("【HelpLienCard+OnUseV2】错误: 玩家Pawn与控制器均解析失败，拒绝扣卡与激活")
        return false
    end
    -- 同一次使用只结算一次，避免重复回调造成重复扣卡与重复续期（BUG3：清理卡此前可无限重复使用）。
    if self._CleanCardUseSettled == true then
        ugcprint("【HelpLienCard+OnUseV2】分支: 本次使用的宠物清理卡已结算，跳过重复回调, owner=" .. tostring(owner))
        return false
    end
    self._CleanCardUseSettled = true -- 本次使用是否已结算

    -- 先扣后效：8310014 为 Consumable=false，必须在此显式扣除，否则权益可被无限重复激活。
    local consumeOk, consumeMessage = ConsumeCleanCard(self) -- 本次道具扣除结果与说明
    if not consumeOk then
        ugcprint("【HelpLienCard+OnUseV2】错误: 宠物清理卡扣除失败，不激活权益, Reason=" .. tostring(consumeMessage) .. ", owner=" .. tostring(owner))
        NotifyUseResult(self, WorkTimedCardHelper.PET_CLEAN_CARD_FAIL_TIP)
        return false
    end

    -- 8310014 在 UGCBattleItem 中为“宠物清理卡”：1 小时内宠物拉屎自动清理、不扣金币、不降清洁度（商业化测试用例口径）。
    -- 生效判定由 Pet:StatusChange 在清洁度下降前调用 WorkTimedCardHelper.IsShitAutoCleanActive 完成。
    local cardConfig = BatchUseItemConfig.GetConfig(WorkTimedCardHelper.PET_CLEAN_CARD_NAME) -- 宠物清理卡配置
    -- 兜底必须用清理卡专用常量（1 小时），不能用打工收益卡的 CARD_DURATION_SEC（24 小时），否则配置缺失时会按 24 小时续期。
    local durationSec = cardConfig and cardConfig.ShitAutoCleanSecondsPerItem or WorkTimedCardHelper.SHIT_AUTO_CLEAN_DEFAULT_DURATION_SEC -- 本次激活续期秒数
    local ok, endTime = WorkTimedCardHelper.ActivateShitAutoCleanCard(owner, durationSec) -- 宠物清理卡激活结果
    ugcprint("【HelpLienCard+OnUseV2】出口: 宠物清理卡激活 ok=" .. tostring(ok) .. ", endTime=" .. tostring(endTime) .. ", durationSec=" .. tostring(durationSec) .. ", owner=" .. tostring(owner) .. ", ConsumeOk=" .. tostring(consumeOk))
    if ok then
        NotifyUseResult(self, WorkTimedCardHelper.PET_CLEAN_CARD_ACTIVE_TIP)
    else
        -- 激活失败时尽力补回刚扣除的道具，避免玩家既被扣卡又没有拿到权益；本次使用只结算一次，不会重复补回。
        local refundOk, refundError = pcall(function() -- 补回道具调用保护结果及错误信息
            UGCBackpackSystemV2.AddItemV2(GetBackpackOwner(self), ResolveCleanCardItemID(self), 1)
        end)
        ugcprint("【HelpLienCard+OnUseV2】错误: 宠物清理卡激活失败，玩家未获得自动清理权益, RefundOk=" .. tostring(refundOk) .. ", RefundError=" .. tostring(refundError))
        NotifyUseResult(self, WorkTimedCardHelper.PET_CLEAN_CARD_FAIL_TIP)
    end
    return ok
end

--- func 当物品被取消使用，与UseItem对应，用于清理状态，应当支持多次调用，不产生额外副作用，移除物品时自动调用，可重载并自定义(服务端生效)
-- function WorkRewardCard:OnDisuseV2()
--     WorkRewardCard.SuperClass.OnDisuseV2(self);
-- end

return WorkRewardCard
