---@class WheelTicketTen_C:Template_ItemHandle_C
--Edit Below--
local WheelTicketTen = {}

function WheelTicketTen:CanUseV2()
    return WheelTicketTen.SuperClass.CanUseV2(self)
end

--- 在背包中使用十连券：不直接扣券，通知客户端打开宠物轮盘界面
function WheelTicketTen:UGC_OnStartUse()
    WheelTicketTen.SuperClass.UGC_OnStartUse(self)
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

return WheelTicketTen
