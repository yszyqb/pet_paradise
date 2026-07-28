---@class clean_C:SkillBase_C
--Edit Below--
local clean = {} 

--- func 当物品开始使用时回调，可重载并自定义(服务端生效)
function clean:UGC_OnStartUse()
    clean.SuperClass.UGC_OnStartUse(self)
    if UGCGameSystem.IsServer() then
        local OwnBackpackComponent = UGCItemSystemV2.GetOwnBackpackComponent(self) -- 当前物品所属背包组件
        local PlayerController = OwnBackpackComponent and OwnBackpackComponent:GetOwner() or nil -- 当前玩家控制器
        local ItemID = self and self.DefineID and self.DefineID.TypeSpecificID or nil -- 当前物品真实ID
        local CountReadOk, CountResult = pcall(function() -- 服务端库存读取保护
            return UGCBackpackSystemV2.GetItemCountV2(PlayerController, ItemID)
        end)
        local ServerInventoryCount = CountReadOk and tonumber(CountResult) or 0 -- 打开UI时的服务端库存
        ugcprint("【clean.lua+UGC_OnStartUse】数据: self=" .. tostring(self) .. ", PlayerController=" .. tostring(PlayerController) .. ", ItemID=" .. tostring(ItemID) .. ", ServerInventoryCount=" .. tostring(ServerInventoryCount) .. ", CountReadOk=" .. tostring(CountReadOk))
        ugcprint("使用便捷毛刷")
        if PlayerController then
            UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "FWDRPC_Call", "ClientOpenUseItem", "便捷毛刷", ServerInventoryCount)
        else
            ugcprint("【clean.lua+UGC_OnStartUse】错误: PlayerController为空，无法打开宠物选择UI")
        end
    end
end

return clean
