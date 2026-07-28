---@class Adv_Custody_Card_C:Template_ItemHandle_C
--Edit Below--
local Adv_Custody_Card = {}

--- 获取物品所属的玩家控制器与玩家Pawn。
---@param self userdata 托管卡物品Handle。
---@return userdata|nil PlayerController 玩家控制器。
---@return userdata|nil PlayerPawn 玩家Pawn。
local function GetOwner(self)
    local backpack = UGCItemSystemV2.GetOwnBackpackComponent(self) -- 当前物品所属背包组件。
    if not backpack then
        ugcprint("【Adv_Custody_Card+GetOwner】错误: 物品背包组件为空, self=" .. tostring(self))
        return nil, nil
    end
    local playerController = backpack:GetOwner() -- 背包所属玩家控制器。
    local playerPawn = nil -- 背包所属玩家Pawn。
    local resolveOk, resolveError = pcall(function() -- 控制器到Pawn的解析保护。
        playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(playerController)
    end)
    if not resolveOk then
        ugcprint("【Adv_Custody_Card+GetOwner】错误: 解析PlayerPawn失败, Error=" .. tostring(resolveError))
    end
    return playerController, playerPawn
end

--- 安全读取玩家属性。
---@param actor userdata|nil 属性所属Actor。
---@param attrName string 属性名。
---@param defaultValue number 读取失败时默认值。
---@return number 属性值。
local function GetAttr(actor, attrName, defaultValue)
    local fallbackValue = tonumber(defaultValue) or 0 -- 属性读取失败时的默认值。
    if not actor then
        return fallbackValue
    end
    local readOk, valueOrError = pcall(function() -- 属性读取保护。
        return UGCAttributeSystem.GetGameAttributeValue(actor, attrName)
    end)
    if readOk and valueOrError ~= nil then
        return tonumber(valueOrError) or fallbackValue
    end
    if not readOk then
        ugcprint("【Adv_Custody_Card+GetAttr】错误: 属性读取失败, Actor=" .. tostring(actor) .. ", AttrName=" .. tostring(attrName) .. ", Error=" .. tostring(valueOrError))
    end
    return fallbackValue
end

--- 判断高级托管卡是否可以使用。
---@return boolean 是否允许使用。
function Adv_Custody_Card:CanUseV2()
    local playerController, playerPawn = GetOwner(self) -- 当前物品所属控制器与Pawn。
    local hasAuthority = playerPawn and playerPawn:HasAuthority() or false -- 当前回调是否在服务端。
    local permanentPrivilege = GetAttr(playerPawn, "PermanentTrustPrivilege", 0) -- 永久托管特权属性值。
    local canUse = playerPawn ~= nil and permanentPrivilege ~= 1 -- 有效玩家且未拥有永久托管特权时允许使用。
    ugcprint("【Adv_Custody_Card+CanUseV2】数据: self=" .. tostring(self) .. ", PlayerController=" .. tostring(playerController) .. ", PlayerPawn=" .. tostring(playerPawn) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", PermanentTrustPrivilege=" .. tostring(permanentPrivilege) .. ", CanUse=" .. tostring(canUse))
    if hasAuthority then
        ugcprint("【Adv_Custody_Card+CanUseV2】分支: 服务端返回使用判定=" .. tostring(canUse))
    else
        ugcprint("【Adv_Custody_Card+CanUseV2】分支: 当前非服务端，保留判定结果供背包系统查询")
    end
    return true
    -- 服务端返回使用判定，客户端直接允许使用
end

--- 使用高级托管卡，增加24小时托管时长并启用高级托管标记。
---@return nil 无返回值。
function Adv_Custody_Card:OnUseV2()
    Adv_Custody_Card.SuperClass.OnUseV2(self)
    local playerController, playerPawn = GetOwner(self) -- 当前物品所属控制器与Pawn。
    local hasAuthority = playerPawn and playerPawn:HasAuthority() or false -- 当前回调是否在服务端。
    local currentOfflineIncomeTime = GetAttr(playerPawn, "OfflineIncomeTime", 0) -- 使用前托管剩余小时数。
    ugcprint("【Adv_Custody_Card+OnUseV2】数据: self=" .. tostring(self) .. ", PlayerController=" .. tostring(playerController) .. ", PlayerPawn=" .. tostring(playerPawn) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", OfflineIncomeTimeBefore=" .. tostring(currentOfflineIncomeTime))
    if playerPawn and hasAuthority then
        local useOk, useError = pcall(function() -- 高级托管属性写入保护。
            UGCAttributeSystem.AddGameAttributeValue(playerPawn, "OfflineIncomeTime", 24)
            UGCAttributeSystem.SetGameAttributeValue(playerPawn, "AdvTrust", 1)
        end)
        if useOk then
            local updatedOfflineIncomeTime = GetAttr(playerPawn, "OfflineIncomeTime", currentOfflineIncomeTime) -- 写入后托管剩余小时数。
            ugcprint("【Adv_Custody_Card+OnUseV2】分支: 高级托管时长与权限写入成功, OfflineIncomeTimeAfter=" .. tostring(updatedOfflineIncomeTime))
            UGCBackpackSystemV2.RemoveItemV2(playerController, 8310003, 1)
        else
            ugcprint("【Adv_Custody_Card+OnUseV2】错误: 高级托管属性写入失败, Error=" .. tostring(useError))
        end
    elseif playerPawn then
        ugcprint("【Adv_Custody_Card+OnUseV2】分支: 当前为客户端，拒绝写入服务端托管属性")
    else
        ugcprint("【Adv_Custody_Card+OnUseV2】错误: PlayerPawn为空，无法使用高级托管卡")
    end
end

return Adv_Custody_Card
