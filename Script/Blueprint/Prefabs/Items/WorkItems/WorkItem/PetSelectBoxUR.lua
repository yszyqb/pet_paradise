---@class PetSelectBoxUR_C:Template_ItemHandle_C
--Edit Below--
local PetSelectBoxUR = {}

function PetSelectBoxUR:CanUseV2()
    return PetSelectBoxUR.SuperClass.CanUseV2(self)
end

--- 在背包中使用 UR 至尊神兽自选箱：不扣箱，只通知客户端弹出 2 选 1 弹窗
function PetSelectBoxUR:UGC_OnStartUse()
    PetSelectBoxUR.SuperClass.UGC_OnStartUse(self)
    if not UGCGameSystem.IsServer() then
        return
    end
    local ownBackpack = UGCItemSystemV2.GetOwnBackpackComponent(self)
    local pc = ownBackpack and ownBackpack:GetOwner() or nil
    if not pc then
        return
    end
    pcall(function()
        UnrealNetwork.CallUnrealRPC(pc, pc, "FWDRPC_Call", "ClientOpenPetSelectBox", 8320032)
    end)
end

return PetSelectBoxUR
