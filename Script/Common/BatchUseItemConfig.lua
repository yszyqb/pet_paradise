-- BatchUseItemConfig.lua - 玩家背包批量使用道具的共享配置

local BatchUseItemConfig = {} -- 批量使用道具配置模块

local sweepCardConfig = { ItemID = 8310071, AllowBatch = true, WorkRewardMultiplier = 10 } -- 扫荡卡实际商品配置。
local premiumCannedFoodConfig = { ItemID = 8310076, AllowBatch = true, RestoreAttributes = { "Hunger" } } -- 精致罐头实际商品配置。
local ITEM_CONFIGS = { -- 支持打开宠物选择界面的可使用道具配置
    ["宠物清理卡"] = { ItemID = 8310014, AllowBatch = false, RestoreAttributes = { "Cleanliness" } },
    ["经验卡小"] = { ItemID = 8310008, AllowBatch = true, ExpPerItem = 1000 },
    ["经验卡中"] = { ItemID = 8310007, AllowBatch = true, ExpPerItem = 5000 },
    ["经验卡大"] = { ItemID = 8310006, AllowBatch = true, ExpPerItem = 10000 },
    ["全能营养"] = { ItemID = 8310009, AllowBatch = false, RestoreAttributes = { "Hunger", "Cleanliness", "HP", "Mood" } },
    ["宠物急救"] = { ItemID = 8310011, AllowBatch = false, RestoreAttributes = { "HP" } },
    ["完美打工卡"] = { ItemID = 8310013, AllowBatch = true, PerfectWorkSecondsPerItem = 129600 },
    ["扫荡卡"] = sweepCardConfig,
    ["十倍打工卡"] = sweepCardConfig, -- 兼容上一版本脚本传入的旧显示名。
    ["基础干粮"] = { ItemID = 8310075, AllowBatch = true, RestoreAttributes = { "Hunger" } },
    ["便捷毛刷"] = { ItemID = 8310074, AllowBatch = true, RestoreAttributes = { "Cleanliness" } },
    ["柔顺喷雾"] = { ItemID = 8310061, AllowBatch = true, RestoreAttributes = { "Cleanliness" } },
    ["精制罐头"] = premiumCannedFoodConfig,
    ["精致罐头"] = premiumCannedFoodConfig, -- 兼容UGCBattleItem表中的正式显示名。
    ["鲜花"] = { ItemID = 8310077, AllowBatch = true, CharmPerItem = 10 },
}

--- 获取指定道具的批量使用配置。
---@param itemType string 道具显示名称
---@return table|nil config 道具配置，不支持时返回nil
function BatchUseItemConfig.GetConfig(itemType)
    ugcprint("【BatchUseItemConfig+GetConfig】=== 开始[查询批量使用配置] ===")
    local normalizedType = tostring(itemType or "") -- 规范化后的道具显示名称
    local config = ITEM_CONFIGS[normalizedType] -- 当前道具对应的批量使用配置
    ugcprint("【BatchUseItemConfig+GetConfig】数据: ItemType=" .. tostring(itemType) .. ", NormalizedType=" .. tostring(normalizedType) .. ", Config=" .. tostring(config))
    ugcprint("【BatchUseItemConfig+GetConfig】=== [查询批量使用配置]完毕：" .. tostring(config and "成功" or "未找到") .. " ===")
    return config
end

--- 根据库存和批量许可计算客户端可选择的最大数量。
---@param itemType string 道具显示名称
---@param inventoryCount number 当前库存数量
---@return number maxSelectableCount 最大可选数量
function BatchUseItemConfig.GetMaxSelectableCount(itemType, inventoryCount)
    ugcprint("【BatchUseItemConfig+GetMaxSelectableCount】=== 开始[计算最大可选数量] ===")
    local config = BatchUseItemConfig.GetConfig(itemType) -- 当前道具配置
    local normalizedInventoryCount = math.max(0, math.floor(tonumber(inventoryCount) or 0)) -- 规范化后的库存数量
    if not config then
        ugcprint("【BatchUseItemConfig+GetMaxSelectableCount】错误: 道具配置不存在, ItemType=" .. tostring(itemType))
        ugcprint("【BatchUseItemConfig+GetMaxSelectableCount】=== [计算最大可选数量]完毕：配置缺失 ===")
        return 0
    end
    if config.AllowBatch == true then
        ugcprint("【BatchUseItemConfig+GetMaxSelectableCount】分支: 允许批量使用, MaxSelectableCount=" .. tostring(normalizedInventoryCount))
        ugcprint("【BatchUseItemConfig+GetMaxSelectableCount】=== [计算最大可选数量]完毕：成功 ===")
        return normalizedInventoryCount
    end
    local maxSelectableCount = math.min(1, normalizedInventoryCount) -- 不允许批量时的最大可选数量
    ugcprint("【BatchUseItemConfig+GetMaxSelectableCount】分支: 仅允许单个使用, MaxSelectableCount=" .. tostring(maxSelectableCount))
    ugcprint("【BatchUseItemConfig+GetMaxSelectableCount】=== [计算最大可选数量]完毕：成功 ===")
    return maxSelectableCount
end

--- 将客户端请求数量限制在服务端实时库存和道具规则范围内。
---@param itemType string 道具显示名称
---@param requestedCount number 客户端请求数量
---@param inventoryCount number 服务端实时库存数量
---@return number actualCount 服务端允许使用的实际数量
function BatchUseItemConfig.ClampUseCount(itemType, requestedCount, inventoryCount)
    ugcprint("【BatchUseItemConfig+ClampUseCount】=== 开始[限制服务端使用数量] ===")
    local maxSelectableCount = BatchUseItemConfig.GetMaxSelectableCount(itemType, inventoryCount) -- 服务端允许使用的最大数量
    local normalizedRequestedCount = math.max(1, math.floor(tonumber(requestedCount) or 1)) -- 规范化后的请求数量
    local actualCount = math.min(normalizedRequestedCount, maxSelectableCount) -- 服务端最终允许使用数量
    ugcprint("【BatchUseItemConfig+ClampUseCount】数据: ItemType=" .. tostring(itemType) .. ", RequestedCount=" .. tostring(requestedCount) .. ", InventoryCount=" .. tostring(inventoryCount) .. ", MaxSelectableCount=" .. tostring(maxSelectableCount) .. ", ActualCount=" .. tostring(actualCount))
    ugcprint("【BatchUseItemConfig+ClampUseCount】=== [限制服务端使用数量]完毕：成功 ===")
    return actualCount
end

return BatchUseItemConfig
