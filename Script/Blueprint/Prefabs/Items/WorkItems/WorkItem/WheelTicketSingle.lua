---@class WheelTicketSingle_C:Template_ItemHandle_C
--Edit Below--
local WheelTicketSingle = {}

function WheelTicketSingle:CanUseV2()
    return WheelTicketSingle.SuperClass.CanUseV2(self)
end

--- 在背包中使用单抽券：不直接扣券，通知客户端打开宠物轮盘界面
function WheelTicketSingle:UGC_OnStartUse()
    WheelTicketSingle.SuperClass.UGC_OnStartUse(self)
    if not UGCGameSystem.IsServer() then
        return
    end
    local ownBackpack = UGCItemSystemV2.GetOwnBackpackComponent(self)
    local pc = ownBackpack and ownBackpack:GetOwner() or nil
    if not pc then
        return
    end
    pcall(function()
        UnrealNetwork.CallUnrealRPC(pc, pc, "FWDRPC_Call", "ClientOpenPetWheelFromBackpack")
    end)
end

return WheelTicketSingle
