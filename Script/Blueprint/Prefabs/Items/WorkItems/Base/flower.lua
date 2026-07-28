---@class flower_C:Template_ItemHandle_C
--Edit Below--
local flower = {}

--- func 当物品开始使用时回调(服务端生效)
--- 使用便捷毛刷
function flower:UGC_OnStartUse()
    ugcprint("【flower.lua|UGC_OnStartUse】=== 开始[使用鲜花] ===")
    flower.SuperClass.UGC_OnStartUse(self)
    if UGCGameSystem.IsServer() then
        local OwnBackpackComponent = UGCItemSystemV2.GetOwnBackpackComponent(self)
        local PlayerController = OwnBackpackComponent:GetOwner()
        ugcprint("【flower.lua|UGC_OnStartUse】self=" .. tostring(self) .. ", PlayerController=" .. tostring(PlayerController))
        ugcprint("【flower.lua|UGC_OnStartUse】使用鲜花")
        UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "FWDRPC_Call", "ClientOpenUseItem", "鲜花")
    end
    ugcprint("【flower.lua|UGC_OnStartUse】=== [使用鲜花]完毕 === ")
end

return flower
