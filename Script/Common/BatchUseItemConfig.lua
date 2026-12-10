-- BatchUseItemConfig.lua - 玩家背包批量使用道具的共享配置

local BatchUseItemConfig = {} -- 批量使用道具配置模块

local sweepCardConfig = { ItemID = 8310071, AllowBatch = true, WorkRewardMultiplier = 10 } -- 扫荡卡实际商品配置。
-- 精致罐头：UGCBattleItem 8310076 描述为“给选择的宠物增加15点饱食度”，按增量恢复而非拉满。
local premiumCannedFoodConfig = { ItemID = 8310076, AllowBatch = true, RestoreAttributes = { "Hunger" }, RestoreValuePerItem = 15 } -- 精致罐头实际商品配置。
-- 宠物清理卡：UGCBattleItem 8310014 描述为“1 小时内，宠物拉屎自动清理，不扣金币、不降清洁度”，走限时卡而非状态恢复。
-- 商业化测试用例口径：宠物清理卡时长 1 小时（3600 秒），2026-09-18 由 24 小时订正为 1 小时。
-- 全工程统一显示名为“宠物清理卡”，旧显示名“粪便清理卡”仅作兼容别名保留。
local shitCleanCardConfig = { ItemID = 8310014, AllowBatch = false, ShitAutoCleanSecondsPerItem = 3600 } -- 宠物清理卡实际商品配置（1 小时）。
local ITEM_CONFIGS = { -- 支持打开宠物选择界面的可使用道具配置
    ["宠物清理卡"] = shitCleanCardConfig, -- UGCBattleItem 8310014 的统一显示名。
    ["粪便清理卡"] = shitCleanCardConfig, -- 兼容旧脚本与旧存档传入的历史显示名。
    ["经验卡小"] = { ItemID = 8310008, AllowBatch = true, ExpPerItem = 1000 },
    ["经验卡中"] = { ItemID = 8310007, AllowBatch = true, ExpPerItem = 5000 },
    ["经验卡大"] = { ItemID = 8310006, AllowBatch = true, ExpPerItem = 10000 },
    ["全能营养"] = { ItemID = 8310009, AllowBatch = false, RestoreAttributes = { "Hunger", "Cleanliness", "HP", "Mood" } },
    ["宠物急救"] = { ItemID = 8310011, AllowBatch = false, RestoreAttributes = { "HP" } },
    ["完美打工卡"] = { ItemID = 8310013, AllowBatch = true, PerfectWorkSecondsPerItem = 86400 }, -- 商业化测试用例：使用后24小时内宠物四大状态永久≥90
    ["扫荡卡"] = sweepCardConfig,
    ["十倍打工卡"] = sweepCardConfig, -- 兼容上一版本脚本传入的旧显示名。
    -- 以下四个养护道具按 UGCBattleItem 描述按点恢复，禁止拉满到上限。
    ["基础干粮"] = { ItemID = 8310075, AllowBatch = true, RestoreAttributes = { "Hunger" }, RestoreValuePerItem = 10 },
    ["便捷毛刷"] = { ItemID = 8310074, AllowBatch = true, RestoreAttributes = { "Cleanliness" }, RestoreValuePerItem = 10 },
    ["柔顺喷雾"] = { ItemID = 8310061, AllowBatch = true, RestoreAttributes = { "Cleanliness" }, RestoreValuePerItem = 15 },
    ["精制罐头"] = premiumCannedFoodConfig,
    ["精致罐头"] = premiumCannedFoodConfig, -- 兼容UGCBattleItem表中的正式显示名。
    ["鲜花"] = { ItemID = 8310077, AllowBatch = true, CharmPerItem = 10 },
}

--- 获取指定道具的批量使用配置。
---@param itemType string 道具显示名称
---@return table|nil config 道具配置，不支持时返回nil
function BatchUseItemConfig.GetConfig(itemType)
    --[[ output log disabled ]]
    local normalizedType = tostring(itemType or "") -- 规范化后的道具显示名称
    local config = ITEM_CONFIGS[normalizedType] -- 当前道具对应的批量使用配置
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return config
end

--- 根据库存和批量许可计算客户端可选择的最大数量。
---@param itemType string 道具显示名称
---@param inventoryCount number 当前库存数量
---@return number maxSelectableCount 最大可选数量
function BatchUseItemConfig.GetMaxSelectableCount(itemType, inventoryCount)
    --[[ output log disabled ]]
    local config = BatchUseItemConfig.GetConfig(itemType) -- 当前道具配置
    local normalizedInventoryCount = math.max(0, math.floor(tonumber(inventoryCount) or 0)) -- 规范化后的库存数量
    if not config then
        ugcprint("【BatchUseItemConfig+GetMaxSelectableCount】错误: 道具配置不存在, ItemType=" .. tostring(itemType))
        --[[ output log disabled ]]
        return 0
    end
    if config.AllowBatch == true then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return normalizedInventoryCount
    end
    local maxSelectableCount = math.min(1, normalizedInventoryCount) -- 不允许批量时的最大可选数量
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return maxSelectableCount
end

--- 将客户端请求数量限制在服务端实时库存和道具规则范围内。
---@param itemType string 道具显示名称
---@param requestedCount number 客户端请求数量
---@param inventoryCount number 服务端实时库存数量
---@return number actualCount 服务端允许使用的实际数量
function BatchUseItemConfig.ClampUseCount(itemType, requestedCount, inventoryCount)
    --[[ output log disabled ]]
    local maxSelectableCount = BatchUseItemConfig.GetMaxSelectableCount(itemType, inventoryCount) -- 服务端允许使用的最大数量
    local normalizedRequestedCount = math.max(1, math.floor(tonumber(requestedCount) or 1)) -- 规范化后的请求数量
    local actualCount = math.min(normalizedRequestedCount, maxSelectableCount) -- 服务端最终允许使用数量
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return actualCount
end

--- 从物品 Handle 服务端入口查询实时库存并通知客户端打开宠物道具使用界面。
--- 统一三档经验卡（大/中/小）入口，避免客户端查询滞后导致批量选择器上限被钳为 1。
---@param itemHandle userdata 物品 Handle 实例
---@param itemType string 道具显示名称（需已配置在 BatchUseItemConfig 中）
---@param fallbackItemID number|nil 物品配置缺失或 DefineID 未就绪时的兜底物品 ID
---@return boolean 是否已发送打开界面 RPC
function BatchUseItemConfig.OpenPetItemUseUI(itemHandle, itemType, fallbackItemID)
    if not UGCGameSystem or not UGCGameSystem.IsServer or not UGCGameSystem.IsServer() then
        return false
    end
    local ownBackpackComponent = itemHandle and UGCItemSystemV2 and UGCItemSystemV2.GetOwnBackpackComponent
        and UGCItemSystemV2.GetOwnBackpackComponent(itemHandle) or nil
    local playerController = ownBackpackComponent and ownBackpackComponent:GetOwner() or nil
    if not playerController then
        ugcprint("【BatchUseItemConfig+OpenPetItemUseUI】错误: PlayerController为空，无法打开道具使用界面, ItemType=" .. tostring(itemType))
        return false
    end
    local config = BatchUseItemConfig.GetConfig(itemType)
    local itemID = (itemHandle and itemHandle.DefineID and itemHandle.DefineID.TypeSpecificID)
        or (config and config.ItemID)
        or fallbackItemID
    local serverInventoryCount = nil
    if itemID and UGCBackpackSystemV2 and UGCBackpackSystemV2.GetItemCountV2 then
        local countOk, countResult = pcall(function()
            return UGCBackpackSystemV2.GetItemCountV2(playerController, itemID)
        end)
        if countOk and tonumber(countResult) then
            serverInventoryCount = tonumber(countResult)
        end
        if (not serverInventoryCount or serverInventoryCount <= 0) and UGCGameSystem.GetPlayerPawnByPlayerController then
            local pawnOk, playerPawn = pcall(function()
                return UGCGameSystem.GetPlayerPawnByPlayerController(playerController)
            end)
            if pawnOk and playerPawn then
                local pawnCountOk, pawnCountResult = pcall(function()
                    return UGCBackpackSystemV2.GetItemCountV2(playerPawn, itemID)
                end)
                if pawnCountOk and tonumber(pawnCountResult) then
                    serverInventoryCount = tonumber(pawnCountResult)
                end
            end
        end
    end
    UnrealNetwork.CallUnrealRPC(playerController, playerController, "FWDRPC_Call", "ClientOpenUseItem", itemType, serverInventoryCount)
    return true
end

return BatchUseItemConfig
