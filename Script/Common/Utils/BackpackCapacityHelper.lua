-- BackpackCapacityHelper.lua - 【项5】背包容量统一守卫
-- 职责：所有"向玩家背包发放物品"的入口在发放前统一做容量前置校验并给客户端提示；
--       所有购买入口在扣币前用 CheckGrantBlocked 提前拦截，避免"扣币不到账"。
-- 官方依据：raw\docs\api\class\和平全局接口\物品与背包\UGCBackpackSystemV2.md
--   IsCellCapacityFull(Player) 背包格子是否已满（服务器&客户端）；
--   GetItemCountV2(Player, ItemID) 物品数量（服务器&客户端，用于判断是否存在可合并堆叠）。
local BackpackCapacityHelper = {}

local TIPS_RPC_DISPATCH = "FWDRPC_Call" -- 客户端提示统一走 FWDRPC 分发器
local DEFAULT_FULL_TIP = "背包已满，请先清理背包再获取物品" -- 背包已满默认提示文案
local DEFAULT_ERROR_TIP = "背包状态异常，请稍后重试" -- 容量查询异常默认提示文案
local DEFAULT_NOT_READY_TIP = "背包数据仍在恢复中，请稍后重试" -- 背包初始化持久化未完成时的提示文案

--- 解析发放目标对应的玩家控制器。
---@param owner userdata|table PlayerPawn 或 PlayerController
---@return userdata|nil playerController 玩家控制器
local function ResolveController(owner)
    if not owner then
        return nil
    end
    local isController = false
    pcall(function()
        isController = owner.PlayerKey ~= nil
    end)
    if isController then
        return owner
    end
    local ok, controller = pcall(function()
        return UGCGameSystem.GetPlayerControllerByPlayerPawn(owner)
    end)
    if ok then
        return controller
    end
    return nil
end

--- 检查背包初始化持久化是否已完成。
--- 官方依据：UGCBackpackSystemV2.CheckInitPersistCompleted(Player) 返回 true 表示已完成；
--- 只有返回 false 才视为“未就绪”，接口异常时按已就绪处理，避免历史逻辑被误拦截。
---@param owner userdata|table PlayerPawn 或 PlayerController
---@return boolean ready 是否可安全执行背包发放
---@return string|nil reason 未就绪原因
local function IsBackpackPersistenceReady(owner)
    if not owner then
        return false, "owner_invalid"
    end
    local checkOk, completed = pcall(function()
        return UGCBackpackSystemV2.CheckInitPersistCompleted(owner)
    end)
    if not checkOk then
        ugcprint("【BackpackCapacityHelper+IsBackpackPersistenceReady】警告: 初始化持久化检查异常，按未就绪处理等待重试, Error=" .. tostring(completed))
        return false, "init_persist_check_error"
    end
    if completed == false then
        return false, "init_persist_pending"
    end
    return true, nil
end

--- 读取目标物品当前总数量（含全部堆叠），读取失败返回 nil。
---@param owner userdata|table PlayerPawn 或 PlayerController
---@param itemID number 物品ID
---@return number|nil count 当前总数量
local function ReadItemCount(owner, itemID)
    local readOk, count = pcall(function()
        return UGCBackpackSystemV2.GetItemCountV2(owner, itemID)
    end)
    if not readOk then
        return nil
    end
    return tonumber(count)
end

--- 给玩家发送客户端提示（服务端走 FWDRPC 分发，客户端直调本地函数）。
---@param playerController userdata 玩家控制器
---@param text string 提示文本
---@return boolean 是否发送成功
function BackpackCapacityHelper.NotifyTip(playerController, text)
    if not playerController or type(text) ~= "string" or text == "" then
        return false
    end
    local isServer = false
    pcall(function()
        isServer = playerController:HasAuthority() == true
    end)
    if isServer then
        local ok, err = pcall(function()
            UnrealNetwork.CallUnrealRPC(playerController, playerController, TIPS_RPC_DISPATCH, "ClientShowTiShi", text)
        end)
        if not ok then
            ugcprint("【BackpackCapacityHelper+NotifyTip】错误: 服务端提示发送失败, Error=" .. tostring(err))
            return false
        end
        return true
    end
    local ok, err = pcall(function()
        local CF_FWDRPC = require("Script.Blueprint.CF_FWDRPC")
        CF_FWDRPC.ClientShowTiShi(playerController, text)
    end)
    if not ok then
        ugcprint("【BackpackCapacityHelper+NotifyTip】错误: 客户端提示发送失败, Error=" .. tostring(err))
        return false
    end
    return true
end

--- 发放前置拦截判定：返回是否应拦截本次发放。
--- 规则：容量查询异常 → 拦截（不允许在未知状态下扣币/发货）；
---       背包已满且目标物品没有可合并堆叠 → 拦截（新增分堆必然失败）；
---       背包已满但目标物品已有堆叠 → 放行（AddItemV2 会合并进既有堆叠）。
---@param owner userdata|table PlayerPawn 或 PlayerController
---@param itemID number 目标物品ID
---@return boolean blocked 是否拦截
---@return string|nil tip 拦截时给玩家的提示文本
function BackpackCapacityHelper.CheckGrantBlocked(owner, itemID)
    if not owner or not itemID then
        return true, DEFAULT_ERROR_TIP
    end
    local persistenceReady = IsBackpackPersistenceReady(owner)
    if not persistenceReady then
        ugcprint("【BackpackCapacityHelper+CheckGrantBlocked】分支: 背包初始化持久化未完成，拦截发放, itemID=" .. tostring(itemID))
        return true, DEFAULT_NOT_READY_TIP
    end
    local capacityOk, isFull = pcall(function()
        return UGCBackpackSystemV2.IsCellCapacityFull(owner)
    end)
    if not capacityOk then
        ugcprint("【BackpackCapacityHelper+CheckGrantBlocked】错误: 背包容量查询失败, itemID=" .. tostring(itemID) .. ", Error=" .. tostring(isFull))
        return true, DEFAULT_ERROR_TIP
    end
    if isFull ~= true then
        return false, nil
    end
    local countOk, existingCount = pcall(function()
        return UGCBackpackSystemV2.GetItemCountV2(owner, itemID)
    end)
    if countOk and tonumber(existingCount) and tonumber(existingCount) > 0 then
        return false, nil -- 已有同名堆叠，允许合并
    end
    return true, DEFAULT_FULL_TIP
end

--- 统一发放入口：容量拦截通过后才执行 AddItemV2，满包时提示玩家且不发放。
--- 兼容旧调用：第一个返回值仍是「是否完整发放」的布尔值。
--- 新增第 2/3 返回值供补偿类业务判断实际到账与能否按余量重试：
---   actualGranted 实际到账数量，范围 0..requested；
---   status 结果分类：
---     Granted   完整到账；
---     Partial   部分到账，调用方只能补发 requested - actualGranted；
---     Zero      AddItemV2 明确返回 0，未到账，可按余量重试；
---     Blocked   前置容量/状态拦截，AddItemV2 未执行，可延后重试；
---     NotReady  背包初始化持久化未完成，AddItemV2 未执行，可延后重试；
---     Invalid   owner/数量/物品ID非法，属于配置错误；
---     Uncertain AddItemV2 已执行但结果无法确认（异常/回读失败/数量越界），禁止重发。
--- 只有 Partial/Zero/Blocked/NotReady 允许按剩余数量重试，Uncertain 必须转人工核对。
---@param owner userdata|table PlayerPawn 或 PlayerController（服务端）
---@param itemID number 物品ID
---@param count number 数量
---@param logTag string 日志标签（用于定位发放来源）
---@return boolean granted 是否完整发放
---@return number actualGranted 实际发放数量
---@return string status 结果分类
function BackpackCapacityHelper.TryAddItem(owner, itemID, count, logTag)
    local tag = tostring(logTag or "UnknownGrant")
    local addCount = math.max(math.floor(tonumber(count) or 1), 0)
    if not owner or addCount <= 0 or not tonumber(itemID) or tonumber(itemID) <= 0 then
        ugcprint("【BackpackCapacityHelper+TryAddItem】错误: owner无效或数量/物品ID非法, Tag=" .. tag .. ", ItemID=" .. tostring(itemID) .. ", Count=" .. tostring(count))
        return false, 0, "Invalid"
    end
    local persistenceReady = IsBackpackPersistenceReady(owner)
    if not persistenceReady then
        ugcprint("【BackpackCapacityHelper+TryAddItem】分支: 背包初始化持久化未完成，本次不发放等待重试, Tag=" .. tag .. ", ItemID=" .. tostring(itemID) .. ", Count=" .. tostring(addCount))
        return false, 0, "NotReady"
    end
    local blocked, tip = BackpackCapacityHelper.CheckGrantBlocked(owner, itemID)
    if blocked then
        ugcprint("【BackpackCapacityHelper+TryAddItem】分支: 背包已满或状态异常，拦截发放, Tag=" .. tag .. ", ItemID=" .. tostring(itemID) .. ", Count=" .. tostring(addCount))
        BackpackCapacityHelper.NotifyTip(ResolveController(owner), tip)
        return false, 0, "Blocked"
    end
    local beforeCount = ReadItemCount(owner, itemID) -- 发放前数量，用于校验 AddItemV2 是否真正生效
    local addedCount = nil -- AddItemV2 官方返回的实际添加数量
    local addOk, addResult = pcall(function()
        return UGCBackpackSystemV2.AddItemV2(owner, itemID, addCount)
    end)
    if not addOk then
        ugcprint("【BackpackCapacityHelper+TryAddItem】错误: AddItemV2执行异常，结果不确定禁止重发, Tag=" .. tag .. ", ItemID=" .. tostring(itemID) .. ", Count=" .. tostring(addCount) .. ", Error=" .. tostring(addResult))
        return false, 0, "Uncertain"
    end
    addedCount = tonumber(addResult)
    local afterCount = ReadItemCount(owner, itemID) -- 发放后数量，用于校验实际到账数量
    local countDelta = beforeCount ~= nil and afterCount ~= nil and (afterCount - beforeCount) or nil -- 发放前后数量差
    local actualGranted = nil -- 归一化后的实际到账数量
    if addedCount ~= nil then
        if addedCount < 0 or addedCount > addCount then
            ugcprint("【BackpackCapacityHelper+TryAddItem】错误: AddItemV2返回数量越界，结果不确定禁止重发, Tag=" .. tag .. ", ItemID=" .. tostring(itemID) .. ", ExpectCount=" .. tostring(addCount) .. ", AddedCount=" .. tostring(addedCount) .. ", BeforeCount=" .. tostring(beforeCount) .. ", AfterCount=" .. tostring(afterCount) .. ", CountDelta=" .. tostring(countDelta))
            return false, 0, "Uncertain"
        end
        actualGranted = math.floor(addedCount)
    elseif countDelta ~= nil then
        if countDelta < 0 or countDelta > addCount then
            ugcprint("【BackpackCapacityHelper+TryAddItem】错误: 发放前后数量差越界，结果不确定禁止重发, Tag=" .. tag .. ", ItemID=" .. tostring(itemID) .. ", ExpectCount=" .. tostring(addCount) .. ", AddedCount=" .. tostring(addedCount) .. ", BeforeCount=" .. tostring(beforeCount) .. ", AfterCount=" .. tostring(afterCount) .. ", CountDelta=" .. tostring(countDelta))
            return false, 0, "Uncertain"
        end
        actualGranted = math.floor(countDelta)
    else
        ugcprint("【BackpackCapacityHelper+TryAddItem】错误: 缺少可确认的到账数量，结果不确定禁止重发, Tag=" .. tag .. ", ItemID=" .. tostring(itemID) .. ", ExpectCount=" .. tostring(addCount) .. ", AddedCount=" .. tostring(addedCount) .. ", BeforeCount=" .. tostring(beforeCount) .. ", AfterCount=" .. tostring(afterCount))
        return false, 0, "Uncertain"
    end
    if actualGranted >= addCount then
        ugcprint("【BackpackCapacityHelper+TryAddItem】出口: 发放成功, Tag=" .. tag .. ", ItemID=" .. tostring(itemID) .. ", AddCount=" .. tostring(addCount) .. ", AddedCount=" .. tostring(addedCount) .. ", BeforeCount=" .. tostring(beforeCount) .. ", AfterCount=" .. tostring(afterCount))
        return true, actualGranted, "Granted"
    end
    ugcprint("【BackpackCapacityHelper+TryAddItem】分支: 发放数量未满足请求, Tag=" .. tag .. ", ItemID=" .. tostring(itemID) .. ", ExpectCount=" .. tostring(addCount) .. ", ActualGranted=" .. tostring(actualGranted) .. ", AddedCount=" .. tostring(addedCount) .. ", BeforeCount=" .. tostring(beforeCount) .. ", AfterCount=" .. tostring(afterCount) .. ", CountDelta=" .. tostring(countDelta))
    if actualGranted > 0 then
        return false, actualGranted, "Partial"
    end
    return false, 0, "Zero"
end

return BackpackCapacityHelper
