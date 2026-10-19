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
    UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "PermanentTrustPrivilege", 1)
    -- 商业化测试用例「永久托管特权-打工收益额外+20%」：Pet:CalculateWorkRates 读取 PermTrust 计算乘区A，
    -- 仅写 PermanentTrustPrivilege 会使该 20% 收益加成永远不生效，故两个属性必须同时置 1。
    UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "PermTrust", 1)
    ugcprint("【Always_Custody_Card_3+OnUseV2】出口: 永久托管特权已激活, PermanentTrustPrivilege=1, PermTrust=1")
end

return Always_Custody_Card_3
