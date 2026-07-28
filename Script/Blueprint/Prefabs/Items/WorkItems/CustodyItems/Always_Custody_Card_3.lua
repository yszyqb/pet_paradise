---@class Always_Custody_Card_3_C:Template_ItemHandle_C
--Edit Below--
local Always_Custody_Card_3 = {}

local function GetOwner(self)
    local backpack = UGCItemSystemV2.GetOwnBackpackComponent(self)
    if backpack then
        local owner = backpack:GetOwner()
        local ok, playerPawn = pcall(function()
            return UGCGameSystem.GetPlayerPawnByPlayerController(owner)
        end)
        if not ok then
            playerPawn = nil
        end
        return playerPawn or owner
    end
    return nil
end

local function GetAttr(actor, attrName, defaultValue)
    if not actor then
        return defaultValue
    end
    local value = UGCAttributeSystem.GetGameAttributeValue(actor, attrName)
    if value == nil then
        return defaultValue
    end
    return value
end

function Always_Custody_Card_3:CanUseV2()
    local owner = GetOwner(self)
    return GetAttr(owner, "PermanentTrustPrivilege", 0) ~= 1
end

function Always_Custody_Card_3:OnUseV2()
    Always_Custody_Card_3.SuperClass.OnUseV2(self)
    local backpack = UGCItemSystemV2.GetOwnBackpackComponent(self)
    local owner = backpack:GetOwner()
    if not owner then
        return
    end
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(owner)
    if not PlayerPawn then
        UGCGameSystem.SendErrorToPlayer(owner, "Always_Custody_Card_3:OnUseV2:PlayerPawn is nil")
        return
    end
    UGCBackpackSystemV2.RemoveItemV2(owner, self.DefineID.TypeSpecificID, 1)
    -- UGCAttributeSystem.SetGameAttributeValue(owner, "PermTrust", 1)
    UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "PermanentTrustPrivilege", 1)
    -- UGCAttributeSystem.SetGameAttributeValue(owner, "AdvTrust", 0)
end

return Always_Custody_Card_3
