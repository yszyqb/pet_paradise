---@class CommonCleaningltemFragment_C:Template_ItemHandle_C
--Edit Below--
local CommonFoodFragment = {} 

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
---@return @是否允许物品数量更新，若不允许，物品添加或移除操作可能失败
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
---@return @物品是否能够被使用
--- 宠物清理卡开始使用时打开宠物选择界面。
---@return nil 无返回值
function CommonFoodFragment:UGC_OnStartUse()
    ugcprint("【CommonCleaningltemFragment+UGC_OnStartUse】=== 开始[使用宠物清理卡] ===")
    CommonFoodFragment.SuperClass.UGC_OnStartUse(self)
    local callbackOk, callbackError = pcall(function() -- 保护物品句柄与RPC调用
        local itemId = self and self.DefineID and self.DefineID.TypeSpecificID or nil -- 当前物品ID
        local ownBackpackComponent = UGCItemSystemV2.GetOwnBackpackComponent(self) -- 当前物品所属背包组件
        local playerController = ownBackpackComponent and ownBackpackComponent:GetOwner() or nil -- 当前玩家控制器
        local isServer = UGCGameSystem.IsServer() == true -- 当前回调是否在服务端
        ugcprint("【CommonCleaningltemFragment+UGC_OnStartUse】数据: self=" .. tostring(self) .. ", ItemID=" .. tostring(itemId) .. ", PlayerController=" .. tostring(playerController) .. ", IsServer=" .. tostring(isServer))
        if isServer and itemId == 8310014 and playerController then
            local countReadOk, countResult = pcall(function() -- 服务端库存读取保护
                return UGCBackpackSystemV2.GetItemCountV2(playerController, itemId)
            end)
            local serverInventoryCount = countReadOk and tonumber(countResult) or 0 -- 开始使用时的服务端库存
            UnrealNetwork.CallUnrealRPC(playerController, playerController, "FWDRPC_Call", "ClientOpenUseItem", "宠物清理卡", serverInventoryCount)
            ugcprint("【CommonCleaningltemFragment+UGC_OnStartUse】数据: ServerInventoryCount=" .. tostring(serverInventoryCount) .. ", CountReadOk=" .. tostring(countReadOk))
            ugcprint("【CommonCleaningltemFragment+UGC_OnStartUse】分支: 已发送宠物清理卡选择界面RPC")
        elseif not isServer then
            ugcprint("【CommonCleaningltemFragment+UGC_OnStartUse】分支: 客户端不发送服务端RPC")
        elseif itemId ~= 8310014 then
            ugcprint("【CommonCleaningltemFragment+UGC_OnStartUse】分支: 当前物品不是宠物清理卡，跳过, ItemID=" .. tostring(itemId))
        else
            ugcprint("【CommonCleaningltemFragment+UGC_OnStartUse】错误: 玩家控制器为空，无法发送选择界面RPC")
        end
    end)
    ugcprint("【CommonCleaningltemFragment+UGC_OnStartUse】数据: CallbackOk=" .. tostring(callbackOk) .. ", CallbackError=" .. tostring(callbackError))
    ugcprint("【CommonCleaningltemFragment+UGC_OnStartUse】=== [使用宠物清理卡]完毕 ===")
end

function CommonFoodFragment:CanUseV2()
    return true;
    
end

--- func 当物品被使用回调，可重载并自定义(服务端生效)
function CommonFoodFragment:OnUseV2()
    CommonFoodFragment.SuperClass.OnUseV2(self);
    local FragmentId = 8310017
    local ItemId = 8310074
    local ExchangeRate = 10
    local OwnBackpackComponent = UGCItemSystemV2.GetOwnBackpackComponent(self) --获取背包组件
    local PlayerController = OwnBackpackComponent:GetOwner()
    local ItemCount = UGCBackpackSystemV2.GetItemCountV2(PlayerController, FragmentId)
    ugcprint("ItemCount:"..tostring(ItemCount)) --获取玩家自身PlayerController的数量
    if ItemCount >= ExchangeRate then
        local UseCount = math.floor(ItemCount / ExchangeRate)
        ugcprint("UseCount:"..tostring(UseCount))
        UGCBackpackSystemV2.AddItemV2(PlayerController, ItemId, UseCount)
        UGCBackpackSystemV2.RemoveItemV2(PlayerController, FragmentId, UseCount * ExchangeRate)
    end
end

--- func 当物品被取消使用，与UseItem对应，用于清理状态，应当支持多次调用，不产生额外副作用，移除物品时自动调用，可重载并自定义(服务端生效)
-- function CommonFoodFragment:OnDisuseV2()
--     CommonFoodFragment.SuperClass.OnDisuseV2(self);
-- end


return CommonFoodFragment
