---@class PetSelectBoxSSR_C:Template_ItemHandle_C
--Edit Below--
local PetSelectBoxSSR = {}

function PetSelectBoxSSR:CanUseV2()
    return PetSelectBoxSSR.SuperClass.CanUseV2(self)
end

--- 在背包中使用 SSR 新宠自选箱：不扣箱，只通知客户端弹出 6 选 1 弹窗
function PetSelectBoxSSR:UGC_OnStartUse()
    PetSelectBoxSSR.SuperClass.UGC_OnStartUse(self)
    if not UGCGameSystem.IsServer() then
        return
    end
    local ownBackpack = UGCItemSystemV2.GetOwnBackpackComponent(self)
    local pc = ownBackpack and ownBackpack:GetOwner() or nil
    if not pc then
        return
    end
    pcall(function()
        UnrealNetwork.CallUnrealRPC(pc, pc, "FWDRPC_Call", "ClientOpenPetSelectBox", 8320031)
    end)
end

return PetSelectBoxSSR
