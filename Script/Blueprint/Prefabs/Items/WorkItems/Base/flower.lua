---@class flower_C:Template_ItemHandle_C
--Edit Below--
local flower = {}

--- func 当物品开始使用时回调(服务端生效)
--- 使用便捷毛刷
function flower:UGC_OnStartUse()
    --[[ output log disabled ]]
    flower.SuperClass.UGC_OnStartUse(self)
    if UGCGameSystem.IsServer() then
        local OwnBackpackComponent = UGCItemSystemV2.GetOwnBackpackComponent(self)
        local PlayerController = OwnBackpackComponent:GetOwner()
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "FWDRPC_Call", "ClientOpenUseItem", "鲜花")
    end
    --[[ output log disabled ]]
end

return flower
