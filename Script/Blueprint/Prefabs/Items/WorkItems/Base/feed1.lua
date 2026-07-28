---@class feed1_C:Template_ItemHandle_C
--Edit Below--
local feed1 = {}

--- func 当物品开始使用时回调(服务端生效)
--- 使用基础干粮
function feed1:UGC_OnStartUse()
    ugcprint("【feed1.lua|UGC_OnStartUse】=== 开始[使用基础干粮] ===")
    feed1.SuperClass.UGC_OnStartUse(self)
    if UGCGameSystem.IsServer() then
        local OwnBackpackComponent = UGCItemSystemV2.GetOwnBackpackComponent(self) -- 当前物品所属背包组件
        local PlayerController = OwnBackpackComponent and OwnBackpackComponent:GetOwner() or nil -- 当前玩家控制器
        local ItemID = self and self.DefineID and self.DefineID.TypeSpecificID or nil -- 当前物品实际ID
        local CountReadOk, CountResult = pcall(function() -- 服务端库存读取保护
            return UGCBackpackSystemV2.GetItemCountV2(PlayerController, ItemID)
        end)
        local ServerInventoryCount = CountReadOk and tonumber(CountResult) or 0 -- 开始使用时的服务端库存
        ugcprint("【feed1.lua|UGC_OnStartUse】self=" .. tostring(self) .. ", PlayerController=" .. tostring(PlayerController) .. ", ItemID=" .. tostring(ItemID) .. ", ServerInventoryCount=" .. tostring(ServerInventoryCount) .. ", CountReadOk=" .. tostring(CountReadOk))
        ugcprint("【feed1.lua|UGC_OnStartUse】使用基础干粮")
        if PlayerController then
            UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "FWDRPC_Call", "ClientOpenUseItem", "基础干粮", ServerInventoryCount)
        else
            ugcprint("【feed1.lua|UGC_OnStartUse】错误: PlayerController为空，无法打开选择UI")
        end
    end
    ugcprint("【feed1.lua|UGC_OnStartUse】=== [使用基础干粮]完毕 === ")
end

return feed1
