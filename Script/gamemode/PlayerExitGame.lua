local PlayerExitGame = {
    Player = {}, -- 模式事件传入的玩家 Pawn 引用
}

local PlayerAttributeCache = {} -- UID 级玩家属性缓存，Pawn 销毁后仍可供最终存档合并
local TimeUtils = require("Script.Common.Utils.TimeUtils") -- 服务器时间工具，用于记录退出时间
local RideOccupancyManager = require("Script.Common.Ride.RideOccupancyManager") -- 游乐设施乘员登记与离线清理

--- 需要跨局保存/恢复的玩家属性名称列表（存档、读档、监听缓存统一以此为准）
local PlayerAttributeNames = {
    "Gold", "MonthlyCard", "SeasonalCard", "BoostLimit", "BoostNum", "LuxuryGiftBag",
    "AdvTrust", "PermTrust", "TopGiftBag", "WorkIncome", "WorkDouble", "WorkMaxCount",
    "ExitTime", "OfflineIncomeTime", "PermanentTrustPrivilege",
    "PetWorkTimeReduceTotal",
    "PetSizeAddRate", "PetWorkIncomeRateAdd", "PetHealthMaxAdd", "PetHungerMaxAdd",
    "PetMoodMaxAdd", "PetCleanMaxAdd", "PlayerDamageRateAdd",
    "DaylityWorkCount", "DaylityPerfectWorkCount", "NameCount",
}

--- 业务初始值/兜底默认值：仅当缓存与旧存档都没有有效值时使用，禁止用于覆盖有效缓存
local PlayerAttributeDefaultValueMap = {
    BoostLimit = 10,
    BoostNum = 10,
    PetHealthMaxAdd = 100,
    PetHungerMaxAdd = 100,
    PetMoodMaxAdd = 100,
    PetCleanMaxAdd = 100,
    WorkMaxCount = 100,
}

-- 合法 0 值属性名单：这些属性会被业务正常扣减到 0，0 是有效读数。
-- 禁止把它们当成“读取失败”并用业务默认值补齐，否则玩家用尽后退出重进会被刷新。
local PlayerAttributeZeroAllowedMap = {
    BoostNum = true, -- 剩余助力次数，用尽为 0
}

--- 判断指定属性是否允许合法的 0 值。
--- @param attrName string 属性名
--- @return boolean allowed 允许 0 值时返回 true
function PlayerExitGame.IsZeroValueAllowed(attrName)
    return PlayerAttributeZeroAllowedMap[attrName] == true
end

PlayerExitGame.PlayerAttributeNames = PlayerAttributeNames -- 导出统一名单，供读档/监听/GM 复用，避免字段漂移

--- 获取玩家属性的业务默认值。
--- @param attrName string 属性名
--- @return number 业务默认值
function PlayerExitGame.GetPlayerAttributeDefaultValue(attrName)
    --[[ output log disabled ]]
    local defaultValue = PlayerAttributeDefaultValueMap[attrName] or 0 -- 当前属性的业务默认值
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return defaultValue
end

--- 尝试读取属性值；读取失败或对象失效时返回 nil，绝不把默认值伪装成真实读数。
--- @param owner userdata 属性持有者
--- @param attrName string 属性名
--- @return number|nil 成功时的属性数值
--- @return string|nil 失败原因
function PlayerExitGame.TryGetAttr(owner, attrName)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if owner and attrName then
        --[[ output log disabled ]]
        local readOk, valueOrError = pcall(function() -- 属性读取执行结果及属性值或错误信息
            if UE.IsValid(owner) then
                --[[ output log disabled ]]
                return UGCAttributeSystem.GetGameAttributeValue(owner, attrName)
            else
                --[[ output log disabled ]]
                return nil
            end
        end)
        if readOk and valueOrError ~= nil then
            local attributeValue = tonumber(valueOrError) -- 转换后的属性数值
            if attributeValue ~= nil then
                --[[ output log disabled ]]
                --[[ output log disabled ]]
                return attributeValue, nil
            else
                ugcprint("【PlayerExitGame+TryGetAttr】分支: 属性值无法转换为数字, raw=" .. tostring(valueOrError))
                ugcprint("【PlayerExitGame+TryGetAttr】=== [尝试读取玩家属性]完毕：失败 ===")
                return nil, "属性值无法转换为数字"
            end
        elseif not readOk then
            ugcprint("【PlayerExitGame+TryGetAttr】错误: " .. tostring(valueOrError))
            ugcprint("【PlayerExitGame+TryGetAttr】=== [尝试读取玩家属性]完毕：失败 ===")
            return nil, tostring(valueOrError)
        else
            --[[ output log disabled ]]
            ugcprint("【PlayerExitGame+TryGetAttr】=== [尝试读取玩家属性]完毕：失败 ===")
            return nil, "属性系统返回空值"
        end
    else
        --[[ output log disabled ]]
        ugcprint("【PlayerExitGame+TryGetAttr】=== [尝试读取玩家属性]完毕：失败 ===")
        return nil, "owner或attrName无效"
    end
end

--- 安全读取属性值，属性持有者失效或读取失败时返回默认值。
--- 注意：存档快照抓取请优先使用 TryGetAttr，避免把失败默认值写进缓存覆盖有效数据。
--- @param owner userdata 属性持有者
--- @param attrName string 属性名
--- @param defaultValue number 默认值
--- @return number 属性值
function PlayerExitGame.GetAttrSafe(owner, attrName, defaultValue)
    --[[ output log disabled ]]
    local fallbackValue = tonumber(defaultValue) or 0 -- 属性读取失败时使用的默认数值
    --[[ output log disabled ]]
    local attributeValue, readError = PlayerExitGame.TryGetAttr(owner, attrName) -- 尝试读取到的真实属性值
    if attributeValue ~= nil then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return attributeValue
    else
        ugcprint("【PlayerExitGame+GetAttrSafe】分支: 读取失败，使用默认值, reason=" .. tostring(readError))
        --[[ output log disabled ]]
        return fallbackValue
    end
end

--- 写入 UID 级玩家属性缓存，供 Pawn 销毁后的统一最终存档使用。
--- @param playerUID number|string 玩家 UID
--- @param attrName string 属性名
--- @param value number 属性值
--- @return boolean 是否写入成功
function PlayerExitGame.SetCachedPlayerAttribute(playerUID, attrName, value)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if playerUID and attrName then
        local uidKey = tostring(playerUID) -- 统一后的 UID 字符串键
        --[[ output log disabled ]]
        if PlayerAttributeCache[uidKey] then
            --[[ output log disabled ]]
        else
            PlayerAttributeCache[uidKey] = {}
            --[[ output log disabled ]]
        end
        PlayerAttributeCache[uidKey][attrName] = value
        --[[ output log disabled ]]
        return true
    else
        --[[ output log disabled ]]
        ugcprint("【PlayerExitGame+SetCachedPlayerAttribute】=== [写入玩家属性缓存]完毕：失败 ===")
        return false
    end
end

--- 获取 UID 对应的玩家属性缓存。
--- @param playerUID number|string 玩家 UID
--- @return table|nil 属性缓存
function PlayerExitGame.GetCachedPlayerAttributes(playerUID)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if playerUID then
        local uidKey = tostring(playerUID) -- 统一后的 UID 字符串键
        local cachedAttributes = PlayerAttributeCache[uidKey] -- 当前 UID 的属性缓存
        if cachedAttributes then
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
        --[[ output log disabled ]]
        return cachedAttributes
    else
        --[[ output log disabled ]]
        ugcprint("【PlayerExitGame+GetCachedPlayerAttributes】=== [读取玩家属性缓存]完毕：失败 ===")
        return nil
    end
end

--- 清除 UID 对应的玩家属性缓存，仅允许在最终存档成功后调用。
--- @param playerUID number|string 玩家 UID
--- @return boolean 是否完成清理
function PlayerExitGame.ClearCachedPlayerAttributes(playerUID)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if playerUID then
        local uidKey = tostring(playerUID) -- 统一后的 UID 字符串键
        PlayerAttributeCache[uidKey] = nil
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return true
    else
        --[[ output log disabled ]]
        ugcprint("【PlayerExitGame+ClearCachedPlayerAttributes】=== [清理玩家属性缓存]完毕：失败 ===")
        return false
    end
end

--- 从仍有效的 Pawn 抓取最新属性快照到内存缓存，不调用任何存档 API。
--- @param PlayerPawn userdata 玩家 Pawn
--- @param playerUID number|string 玩家 UID
--- @param Reason string 快照原因
--- @return boolean 是否成功抓取快照
function PlayerExitGame.CapturePlayerAttributes(PlayerPawn, playerUID, Reason)
    --[[ output log disabled ]]
    local hasAuthority = PlayerPawn and PlayerPawn:HasAuthority() or false -- Pawn 当前是否具有服务端权限
    local snapshotReason = tostring(Reason or "Unknown") -- 本次属性快照原因
    --[[ output log disabled ]]
    if PlayerPawn then
        if hasAuthority then
            --[[ output log disabled ]]
            if playerUID then
                local captureOk, captureError = pcall(function() -- 属性快照抓取结果及错误信息
                    local exitTime = TimeUtils.GetCurrentTimeSec() -- 当前服务器退出时间戳
                    local setExitOk, setExitError = pcall(function() -- ExitTime 属性写入结果及错误信息
                        UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "ExitTime", exitTime)
                    end)
                    if setExitOk then
                        --[[ output log disabled ]]
                    else
                        ugcprint("【PlayerExitGame+CapturePlayerAttributes】错误: " .. tostring(setExitError))
                    end
                    local initialExitCacheOk = PlayerExitGame.SetCachedPlayerAttribute(playerUID, "ExitTime", exitTime) -- 属性监听重入前先固定本轮退出时间的缓存写入结果
                    --[[ output log disabled ]]
                    local existingCache = PlayerExitGame.GetCachedPlayerAttributes(playerUID) -- 抓取前既有 UID 级缓存，读失败时优先保留
                    local capturedCount = 0 -- 本轮成功从属性系统抓取并写入缓存的字段数
                    local retainedCount = 0 -- 本轮因读失败而保留既有缓存/不写入默认值的字段数
                    for attributeIndex, attrName in ipairs(PlayerAttributeNames) do
                        local attributeDefaultValue = PlayerExitGame.GetPlayerAttributeDefaultValue(attrName) -- 当前属性业务默认值，仅作日志参考
                        if attrName == "ExitTime" then
                            --[[ output log disabled ]]
                        else
                            local attributeValue, readError = PlayerExitGame.TryGetAttr(PlayerPawn, attrName) -- 仅接受真实读数，失败返回 nil
                            if attributeValue ~= nil then
                                -- 业务初始值属性：仅当读到明确无效（<=0）且缓存也无有效值时，才用默认值补齐；禁止用默认值覆盖缓存
                                -- 允许 0 值的属性（如剩余助力次数 BoostNum）用尽后 0 是合法读数，不能用默认值补齐
                                if attributeDefaultValue > 0 and attributeValue <= 0 and not PlayerExitGame.IsZeroValueAllowed(attrName) then
                                    local cachedValue = existingCache and tonumber(existingCache[attrName]) or nil -- 既有缓存中的有效数值
                                    if cachedValue ~= nil and cachedValue > 0 then
                                        --[[ output log disabled ]]
                                        retainedCount = retainedCount + 1
                                    else
                                        --[[ output log disabled ]]
                                        PlayerExitGame.SetCachedPlayerAttribute(playerUID, attrName, attributeDefaultValue)
                                        capturedCount = capturedCount + 1
                                    end
                                else
                                    --[[ output log disabled ]]
                                    PlayerExitGame.SetCachedPlayerAttribute(playerUID, attrName, attributeValue)
                                    capturedCount = capturedCount + 1
                                end
                            else
                                local cachedValue = existingCache and existingCache[attrName] -- 读失败时保留的既有缓存值
                                if cachedValue ~= nil then
                                    ugcprint("【PlayerExitGame+CapturePlayerAttributes】分支: 属性读取失败，保留既有缓存, attrName=" .. tostring(attrName) .. ", cachedValue=" .. tostring(cachedValue) .. ", reason=" .. tostring(readError))
                                    retainedCount = retainedCount + 1
                                else
                                    ugcprint("【PlayerExitGame+CapturePlayerAttributes】分支: 属性读取失败且无缓存，跳过写缓存避免用默认值污染, attrName=" .. tostring(attrName) .. ", reason=" .. tostring(readError))
                                    retainedCount = retainedCount + 1
                                end
                            end
                        end
                    end
                    local finalExitCacheOk = PlayerExitGame.SetCachedPlayerAttribute(playerUID, "ExitTime", exitTime) -- 完成其他属性抓取后再次固定退出时间，防止同步回调覆盖
                    local cachedAfterCapture = PlayerExitGame.GetCachedPlayerAttributes(playerUID) -- 快照结束前用于校验的完整属性缓存
                    local cachedExitTime = cachedAfterCapture and cachedAfterCapture.ExitTime or nil -- 最终缓存中的退出时间
                    local exitTimeConsistent = tonumber(cachedExitTime) == tonumber(exitTime) -- 缓存退出时间是否与本轮时间戳一致
                    --[[ output log disabled ]]
                    if not exitTimeConsistent then
                        error("ExitTime缓存一致性校验失败, expected=" .. tostring(exitTime) .. ", actual=" .. tostring(cachedExitTime))
                    else
                        --[[ output log disabled ]]
                    end
                end)
                if captureOk then
                    --[[ output log disabled ]]
                    return true
                else
                    ugcprint("【PlayerExitGame+CapturePlayerAttributes】错误: " .. tostring(captureError))
                    ugcprint("【PlayerExitGame+CapturePlayerAttributes】=== [抓取玩家属性快照]完毕：失败 ===")
                    return false
                end
            else
                --[[ output log disabled ]]
            end
        else
            --[[ output log disabled ]]
        end
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    return false
end

--- 将属性缓存或有效 Pawn 的最新值合并到完整存档表，不调用 SavePlayerArchiveData。
--- @param PlayerData table 完整玩家存档表
--- @param PlayerPawn userdata|nil 玩家 Pawn
--- @param playerUID number|string 玩家 UID
--- @param Reason string 合并原因
--- @return boolean 是否合并成功
--- @return table 合并后的完整存档表
function PlayerExitGame.MergePlayerAttributes(PlayerData, PlayerPawn, playerUID, Reason)
    --[[ output log disabled ]]
    local mergedData = PlayerData or {} -- 本次统一最终存档使用的完整存档表
    local mergeReason = tostring(Reason or "Unknown") -- 本次属性合并原因
    local hasAuthority = PlayerPawn and PlayerPawn:HasAuthority() or nil -- Pawn 权限状态，Pawn 为空时为 nil
    --[[ output log disabled ]]
    if not playerUID then
        --[[ output log disabled ]]
        ugcprint("【PlayerExitGame+MergePlayerAttributes】=== [合并玩家属性存档]完毕：失败 ===")
        return false, mergedData
    else
        --[[ output log disabled ]]
    end
    if PlayerPawn then
        if hasAuthority then
            --[[ output log disabled ]]
            PlayerExitGame.CapturePlayerAttributes(PlayerPawn, playerUID, mergeReason)
        else
            --[[ output log disabled ]]
        end
    else
        --[[ output log disabled ]]
    end
    local cachedAttributes = PlayerExitGame.GetCachedPlayerAttributes(playerUID) -- 当前 UID 的最新属性缓存
    local existingAttributes = mergedData["PlayerAttributes"] or {} -- 存档中已有的玩家属性数据
    local playerAttributes = {} -- 即将写回完整存档的玩家属性纯 Lua 表
    -- 已有扩展键不在引擎属性白名单中，也不能在下次快照被删除。
    for key,value in pairs(existingAttributes) do playerAttributes[key] = value end
    -- 与 Gold 同一快照提交，不能把此扩展键放进引擎属性白名单。
    playerAttributes.EntryGoldResidual = (cachedAttributes and cachedAttributes.EntryGoldResidual)
        or existingAttributes.EntryGoldResidual
    for _, attrName in ipairs(PlayerAttributeNames) do
        local attributeDefaultValue = PlayerExitGame.GetPlayerAttributeDefaultValue(attrName) -- 当前属性业务默认值
        local zeroAllowed = PlayerExitGame.IsZeroValueAllowed(attrName) -- 当前属性是否允许合法 0 值
        if cachedAttributes and cachedAttributes[attrName] ~= nil then
            local cachedNumericValue = tonumber(cachedAttributes[attrName]) -- 缓存值的数值化结果
            -- 对有业务初始值的字段：缓存若是无效 0，优先回退到既有存档有效值，避免监听初始写入 0 污染最终存档
            if attributeDefaultValue > 0 and not zeroAllowed and (cachedNumericValue == nil or cachedNumericValue <= 0) and existingAttributes[attrName] ~= nil then
                local existingNumericValue = tonumber(existingAttributes[attrName]) -- 既有存档数值
                if existingNumericValue ~= nil and existingNumericValue > 0 then
                    playerAttributes[attrName] = existingNumericValue
                    --[[ output log disabled ]]
                else
                    playerAttributes[attrName] = attributeDefaultValue
                    --[[ output log disabled ]]
                end
            else
                playerAttributes[attrName] = cachedNumericValue ~= nil and cachedNumericValue or cachedAttributes[attrName]
                --[[ output log disabled ]]
            end
        elseif existingAttributes[attrName] ~= nil then
            local existingNumericValue = tonumber(existingAttributes[attrName]) -- 既有存档数值
            if attributeDefaultValue > 0 and not zeroAllowed and (existingNumericValue == nil or existingNumericValue <= 0) then
                playerAttributes[attrName] = attributeDefaultValue
                --[[ output log disabled ]]
            else
                playerAttributes[attrName] = existingNumericValue ~= nil and existingNumericValue or existingAttributes[attrName]
                --[[ output log disabled ]]
            end
        else
            playerAttributes[attrName] = attributeDefaultValue
            --[[ output log disabled ]]
        end
    end
    mergedData["PlayerAttributes"] = playerAttributes
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return true, mergedData
end

--- 将属性缓存或有效 Pawn 的最新值合并到完整存档表，不调用 SavePlayerArchiveData。
--- 无 Capture、无 ExitTime 改写的合并模式：离线操作 payload 在确认前不得写退出时间或覆盖权威金币。
--- 保留存档既有扩展属性键；读取失败的属性保留原值，不用默认 0 覆盖；Gold/ExitTime 由调用方显式写入。
--- @param PlayerData table 完整玩家存档表
--- @param PlayerPawn userdata|nil 玩家 Pawn
--- @param playerUID number|string 玩家 UID
--- @param Reason string 合并原因
--- @return boolean 是否合并成功
--- @return table 合并后的完整存档表
function PlayerExitGame.MergePlayerAttributesWithoutExit(PlayerData, PlayerPawn, playerUID, Reason)
    local mergedData = PlayerData or {} -- 本次合并使用的完整存档表
    local mergeReason = tostring(Reason or "Unknown") -- 本次合并原因
    if not playerUID then
        ugcprint("【PlayerExitGame+MergePlayerAttributesWithoutExit】错误: UID无效")
        return false, mergedData
    end
    local existingAttributes = type(mergedData["PlayerAttributes"]) == "table" and mergedData["PlayerAttributes"] or {} -- 存档既有属性，保留扩展键
    local playerAttributes = {} -- 即将写回的玩家属性纯 Lua 表
    for key, value in pairs(existingAttributes) do
        playerAttributes[key] = value
    end
    local hasAuthority = PlayerPawn and PlayerPawn:HasAuthority() or false -- Pawn 当前是否具有服务端权限
    if hasAuthority then
        for _, attrName in ipairs(PlayerAttributeNames) do
            -- Gold 由业务按权威存档基线显式写入；ExitTime 由退出/结算流程显式写入，合并阶段不得改动。
            if attrName ~= "Gold" and attrName ~= "ExitTime" then
                local attributeValue = PlayerExitGame.TryGetAttr(PlayerPawn, attrName) -- 仅接受真实读数，失败返回 nil
                if attributeValue ~= nil then
                    local attributeDefaultValue = PlayerExitGame.GetPlayerAttributeDefaultValue(attrName) -- 当前属性业务默认值
                    local zeroAllowed = PlayerExitGame.IsZeroValueAllowed(attrName) -- 当前属性是否允许合法 0 值
                    if attributeDefaultValue > 0 and not zeroAllowed and attributeValue <= 0 then
                        -- 运行时 0 可能是监听初始写入，保留存档既有有效值，不覆盖。
                        local existingValue = tonumber(playerAttributes[attrName])
                        if existingValue == nil or existingValue <= 0 then
                            playerAttributes[attrName] = attributeDefaultValue
                        end
                    else
                        playerAttributes[attrName] = attributeValue
                    end
                else
                    -- 读取失败保留存档原值，不用默认值污染。
                end
            end
        end
    end
    mergedData["PlayerAttributes"] = playerAttributes
    ugcprint("【PlayerExitGame+MergePlayerAttributesWithoutExit】数据: Reason=" .. tostring(mergeReason) .. ", HasPawn=" .. tostring(hasAuthority) .. ", AttributeKeys=" .. tostring(#PlayerAttributeNames))
    return true, mergedData
end

--- Pawn 模式事件入口，仅抓取临时属性快照，不直接写档，避免覆盖 Controller 的完整数据。
--- @param ... any 模式事件透传参数
--- @return boolean 是否成功抓取属性快照
function PlayerExitGame:Execute(...)
    --[[ output log disabled ]]
    local PlayerPawn = self.Player -- 模式事件传入的玩家 Pawn
    local hasAuthority = PlayerPawn and PlayerPawn:HasAuthority() or false -- Pawn 当前是否具有服务端权限
    --[[ output log disabled ]]
    if PlayerPawn then
        if hasAuthority then
            --[[ output log disabled ]]
            local playerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(PlayerPawn)
            local rideCleanupOk = RideOccupancyManager.RemovePlayerFromAllRides(playerController, "PlayerExitGame")
            --[[ output log disabled ]]
            local playerUID = UGCGameSystem.GetUIDByPlayerPawn(PlayerPawn) -- 当前 Pawn 对应的玩家 UID
            local ControllerExitGame = require("Script.gamemode.ControllerExitGame") -- 最终存档状态管理模块
            if ControllerExitGame.IsPlayerArchiveSaved(playerUID) then
                --[[ output log disabled ]]
                --[[ output log disabled ]]
                return true
            else
                --[[ output log disabled ]]
                local captureResult = PlayerExitGame.CapturePlayerAttributes(PlayerPawn, playerUID, "PawnEndPlay") -- 临时属性快照结果
                --[[ output log disabled ]]
                if captureResult then
                    --[[ output log disabled ]]
                else
                    ugcprint("【PlayerExitGame+Execute】=== [处理Pawn退出属性快照]完毕：失败 ===")
                end
                return captureResult
            end
        else
            --[[ output log disabled ]]
        end
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    return false
end

return PlayerExitGame
