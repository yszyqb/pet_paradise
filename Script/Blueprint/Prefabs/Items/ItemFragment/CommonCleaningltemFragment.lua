---@class CommonCleaningltemFragment_C:Template_ItemHandle_C
--Edit Below--
local CommonFoodFragment = {}
local BackpackCapacityHelper = require("Script.Common.Utils.BackpackCapacityHelper") -- 【项5】背包容量统一守卫 

--[[V2背包事件]]--

--- func 能否创建物品Handle(服务端生效)
---@return bool @是否允许创建物品Handle, 若不允许，物品也将创建失败
-- function CommonFoodFragment:CanCreateItemHandleV2()
--     return CommonFoodFragment.SuperClass.CanCreateItemHandleV2(self);
-- end

--- func 当创建物品Handle后回调，可重载并自定义(服务端生效)
--  function CommonFoodFragment:OnCreateItemHandleV2()
--     CommonFoodFragment.SuperClass.OnCreateItemHandleV2(self);
--  end

--- func 能否销毁物品Handle，可重载并自定义(服务端生效)
---@return bool @是否允许销毁Handle, 若不允许，物品移除或丢弃也可能失败
-- function CommonFoodFragment:CanDestoryItemHandleV2()
--     return CommonFoodFragment.SuperClass.CanDestoryItemHandleV2(self);
-- end

--- func 销毁物品Handle前回调，可重载并自定义(服务端生效)
-- function CommonFoodFragment:OnDestoryItemHandleV2()
--     CommonFoodFragment.SuperClass.OnDestoryItemHandleV2(self);
-- end

--- func 能否更新此物品实例，可重载并自定义(服务端生效)
---@param NewItemCount number 新物品数量
---@param OldItemCount number 旧物品数量
---@return boolean 是否允许物品数量更新，若不允许，物品添加或移除操作可能失败
function CommonFoodFragment:CanUpdateItemCountV2(NewItemCount, OldItemCount)
    return CommonFoodFragment.SuperClass.CanUpdateItemCountV2(self, NewItemCount, OldItemCount);
end

--- func 物品数量更新后回调，可重载并自定义(服务端生效)
---@param NewItemCount number 新物品数量
---@param OldItemCount number 旧物品数量
function CommonFoodFragment:OnUpdateItemCountV2(NewItemCount, OldItemCount)
    CommonFoodFragment.SuperClass.OnUpdateItemCountV2(self, NewItemCount, OldItemCount);
end

--- func 能否使用物品，可重载并自定义(服务端生效)
---@return boolean 物品是否能够被使用
--- 宠物清理卡开始使用时打开宠物选择界面。
---@return nil 无返回值
function CommonFoodFragment:UGC_OnStartUse()
    --[[ output log disabled ]]
    CommonFoodFragment.SuperClass.UGC_OnStartUse(self)
    local callbackOk, callbackError = pcall(function() -- 保护物品句柄与RPC调用
        local itemId = self and self.DefineID and self.DefineID.TypeSpecificID or nil -- 当前物品ID
        local ownBackpackComponent = UGCItemSystemV2.GetOwnBackpackComponent(self) -- 当前物品所属背包组件
        local playerController = ownBackpackComponent and ownBackpackComponent:GetOwner() or nil -- 当前玩家控制器
        local isServer = UGCGameSystem.IsServer() == true -- 当前回调是否在服务端
        --[[ output log disabled ]]
        if isServer and itemId == 8310014 and playerController then
            local countReadOk, countResult = pcall(function() -- 服务端库存读取保护
                return UGCBackpackSystemV2.GetItemCountV2(playerController, itemId)
            end)
            local serverInventoryCount = countReadOk and tonumber(countResult) or 0 -- 开始使用时的服务端库存
            UnrealNetwork.CallUnrealRPC(playerController, playerController, "FWDRPC_Call", "ClientOpenUseItem", "宠物清理卡", serverInventoryCount)
            --[[ output log disabled ]]
            --[[ output log disabled ]]
        elseif not isServer then
            --[[ output log disabled ]]
        elseif itemId ~= 8310014 then
            --[[ output log disabled ]]
        else
            ugcprint("【CommonCleaningltemFragment+UGC_OnStartUse】错误: 玩家控制器为空，无法发送选择界面RPC")
        end
    end)
    ugcprint("【CommonCleaningltemFragment+UGC_OnStartUse】数据: CallbackOk=" .. tostring(callbackOk) .. ", CallbackError=" .. tostring(callbackError))
    --[[ output log disabled ]]
end

--- func 能否使用物品，可重载并自定义(服务端生效)
--- 商业化测试用例「碎片兑换中心-兑换规则」：碎片不足时合成按钮置灰，故此处按碎片数量判定。
---@return boolean 碎片数量是否已达到 10 个的合成门槛
function CommonFoodFragment:CanUseV2()
    local FragmentId = 8310017 -- 本碎片自身道具ID
    local ExchangeRate = 10 -- 合成1个道具所需的碎片数量
    local componentOk, ownBackpackComponent = pcall(function()
        return UGCItemSystemV2.GetOwnBackpackComponent(self)
    end)
    if not componentOk or not ownBackpackComponent then
        ugcprint("【CommonFoodFragment+CanUseV2】错误: 背包组件获取失败, FragmentId=" .. tostring(FragmentId) .. ", Error=" .. tostring(ownBackpackComponent))
        return false
    end
    local playerController = ownBackpackComponent:GetOwner() -- 碎片所属玩家控制器
    if not playerController then
        ugcprint("【CommonFoodFragment+CanUseV2】错误: 玩家控制器为空, FragmentId=" .. tostring(FragmentId))
        return false
    end
    local countOk, countResult = pcall(function()
        return UGCBackpackSystemV2.GetItemCountV2(playerController, FragmentId)
    end)
    if not countOk then
        ugcprint("【CommonFoodFragment+CanUseV2】错误: 碎片数量读取失败, FragmentId=" .. tostring(FragmentId) .. ", Error=" .. tostring(countResult))
        return false
    end
    local itemCount = tonumber(countResult) or 0 -- 当前碎片持有数量
    local canUse = itemCount >= ExchangeRate -- 是否达到合成门槛
    ugcprint("【CommonFoodFragment+CanUseV2】数据: 普通清洁道具碎片, ItemCount=" .. tostring(itemCount) .. ", ExchangeRate=" .. tostring(ExchangeRate) .. ", CanUse=" .. tostring(canUse))
    return canUse
end

--- func 当物品被使用回调，可重载并自定义(服务端生效)
--- 商业化测试用例「碎片兑换中心-兑换规则」：10个相同碎片合成1个完整道具。
function CommonFoodFragment:OnUseV2()
    CommonFoodFragment.SuperClass.OnUseV2(self);
    local FragmentId = 8310017 -- 本碎片自身道具ID，禁止与其他碎片混算
    local ItemId = 8310074 -- 合成后发放的目标道具ID
    local ExchangeRate = 10 -- 合成1个道具所需的碎片数量
    local OwnBackpackComponent = UGCItemSystemV2.GetOwnBackpackComponent(self) -- 获取背包组件
    if not OwnBackpackComponent then
        ugcprint("【CommonFoodFragment+OnUseV2】错误: 背包组件为空，取消合成, FragmentId=" .. tostring(FragmentId))
        return
    end
    local PlayerController = OwnBackpackComponent:GetOwner() -- 碎片所属玩家控制器
    if not PlayerController then
        ugcprint("【CommonFoodFragment+OnUseV2】错误: 玩家控制器为空，取消合成, FragmentId=" .. tostring(FragmentId))
        return
    end
    local ItemCount = UGCBackpackSystemV2.GetItemCountV2(PlayerController, FragmentId) -- 当前碎片持有数量
    if ItemCount >= ExchangeRate then
        local UseCount = math.floor(ItemCount / ExchangeRate) -- 本次可合成的道具数量
        -- 【项5】背包容量前置拦截：背包已满且目标道具无可合并堆叠时，提示玩家并中断合成
        local grantBlocked, grantTip = BackpackCapacityHelper.CheckGrantBlocked(PlayerController, ItemId)
        if grantBlocked then
            ugcprint("【CommonCleaningltemFragment+OnUseV2】分支: 背包已满，拦截碎片合成, FragmentId=" .. tostring(FragmentId) .. ", ItemId=" .. tostring(ItemId) .. ", UseCount=" .. tostring(UseCount))
            BackpackCapacityHelper.NotifyTip(PlayerController, grantTip)
            return
        end
        UGCBackpackSystemV2.AddItemV2(PlayerController, ItemId, UseCount)
        UGCBackpackSystemV2.RemoveItemV2(PlayerController, FragmentId, UseCount * ExchangeRate)
        ugcprint("【CommonFoodFragment+OnUseV2】分支: 合成成功, FragmentId=" .. tostring(FragmentId) .. ", ItemId=" .. tostring(ItemId) .. ", UseCount=" .. tostring(UseCount) .. ", Consumed=" .. tostring(UseCount * ExchangeRate))
    else
        ugcprint("【CommonFoodFragment+OnUseV2】分支: 碎片不足，未合成, FragmentId=" .. tostring(FragmentId) .. ", ItemCount=" .. tostring(ItemCount) .. ", ExchangeRate=" .. tostring(ExchangeRate))
    end
end

--- func 当物品被取消使用，与UseItem对应，用于清理状态，应当支持多次调用，不产生额外副作用，移除物品时自动调用，可重载并自定义(服务端生效)
-- function CommonFoodFragment:OnDisuseV2()
--     CommonFoodFragment.SuperClass.OnDisuseV2(self);
-- end


return CommonFoodFragment