local PlayerExitGame = {
    Player = {}, -- 模式事件传入的玩家 Pawn 引用
}

local PlayerAttributeCache = {} -- UID 级玩家属性缓存，Pawn 销毁后仍可供最终存档合并
local TimeUtils = require("Script.Common.Utils.TimeUtils") -- 服务器时间工具，用于记录退出时间
local RideOccupancyManager = require("Script.Common.Ride.RideOccupancyManager") -- 游乐设施乘员登记与离线清理

--- 需要跨局保存/恢复的玩家属性名称列表（存档、读档、监听缓存统一以此为准）
local PlayerAttributeNames = {
    "Gold", "MonthlyCard", "SeasonalCard", "LuxuryGiftBag",
    "AdvTrust", "PermTrust", "TopGiftBag", "WorkIncome", "WorkDouble", "WorkMaxCount",
    "ExitTime", "OfflineIncomeTime", "PermanentTrustPrivilege",
    "PetWorkTimeReduceTotal",
    "PetSizeAddRate", "PetWorkIncomeRateAdd", "PetHealthMaxAdd", "PetHungerMaxAdd",
    "PetMoodMaxAdd", "PetCleanMaxAdd", "PlayerDamageRateAdd",
    "DaylityWorkCount", "DaylityPerfectWorkCount", "NameCount",
}

--- 业务初始值/兜底默认值：仅当缓存与旧存档都没有有效值时使用，禁止用于覆盖有效缓存
local PlayerAttributeDefaultValueMap = {
    PetHealthMaxAdd = 100,
    PetHungerMaxAdd = 100,
    PetMoodMaxAdd = 100,
    PetCleanMaxAdd = 100,
    WorkMaxCount = 100,
}

PlayerExitGame.PlayerAttributeNames = PlayerAttributeNames -- 导出统一名单，供读档/监听/GM 复用，避免字段漂移

--- 获取玩家属性的业务默认值。
--- @param attrName string 属性名
--- @return number 业务默认值
function PlayerExitGame.GetPlayerAttributeDefaultValue(attrName)
    ugcprint("【PlayerExitGame+GetPlayerAttributeDefaultValue】=== 开始[读取玩家属性默认值] ===")
    local defaultValue = PlayerAttributeDefaultValueMap[attrName] or 0 -- 当前属性的业务默认值
    ugcprint("【PlayerExitGame+GetPlayerAttributeDefaultValue】数据: attrName=" .. tostring(attrName) .. ", defaultValue=" .. tostring(defaultValue))
    ugcprint("【PlayerExitGame+GetPlayerAttributeDefaultValue】=== [读取玩家属性默认值]完毕：成功 ===")
    return defaultValue
end

--- 尝试读取属性值；读取失败或对象失效时返回 nil，绝不把默认值伪装成真实读数。
--- @param owner userdata 属性持有者
--- @param attrName string 属性名
--- @return number|nil 成功时的属性数值
--- @return string|nil 失败原因
function PlayerExitGame.TryGetAttr(owner, attrName)
    ugcprint("【PlayerExitGame+TryGetAttr】=== 开始[尝试读取玩家属性] ===")
    ugcprint("【PlayerExitGame+TryGetAttr】数据: owner=" .. tostring(owner) .. ", attrName=" .. tostring(attrName))
    if owner and attrName then
        ugcprint("【PlayerExitGame+TryGetAttr】分支: 参数有效，尝试读取属性")
        local readOk, valueOrError = pcall(function() -- 属性读取执行结果及属性值或错误信息
            if UE.IsValid(owner) then
                ugcprint("【PlayerExitGame+TryGetAttr】分支: 属性持有者有效，调用属性系统")
                return UGCAttributeSystem.GetGameAttributeValue(owner, attrName)
            else
                ugcprint("【PlayerExitGame+TryGetAttr】分支: 属性持有者已失效")
                return nil
            end
        end)
        if readOk and valueOrError ~= nil then
            local attributeValue = tonumber(valueOrError) -- 转换后的属性数值
            if attributeValue ~= nil then
                ugcprint("【PlayerExitGame+TryGetAttr】数据: attributeValue=" .. tostring(attributeValue))
                ugcprint("【PlayerExitGame+TryGetAttr】=== [尝试读取玩家属性]完毕：成功 ===")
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
            ugcprint("【PlayerExitGame+TryGetAttr】分支: 属性系统返回空值")
            ugcprint("【PlayerExitGame+TryGetAttr】=== [尝试读取玩家属性]完毕：失败 ===")
            return nil, "属性系统返回空值"
        end
    else
        ugcprint("【PlayerExitGame+TryGetAttr】分支: owner或attrName无效")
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
    ugcprint("【PlayerExitGame+GetAttrSafe】=== 开始[安全读取玩家属性] ===")
    local fallbackValue = tonumber(defaultValue) or 0 -- 属性读取失败时使用的默认数值
    ugcprint("【PlayerExitGame+GetAttrSafe】数据: owner=" .. tostring(owner) .. ", attrName=" .. tostring(attrName) .. ", defaultValue=" .. tostring(fallbackValue))
    local attributeValue, readError = PlayerExitGame.TryGetAttr(owner, attrName) -- 尝试读取到的真实属性值
    if attributeValue ~= nil then
        ugcprint("【PlayerExitGame+GetAttrSafe】数据: attributeValue=" .. tostring(attributeValue))
        ugcprint("【PlayerExitGame+GetAttrSafe】=== [安全读取玩家属性]完毕：成功 ===")
        return attributeValue
    else
        ugcprint("【PlayerExitGame+GetAttrSafe】分支: 读取失败，使用默认值, reason=" .. tostring(readError))
        ugcprint("【PlayerExitGame+GetAttrSafe】=== [安全读取玩家属性]完毕：使用默认值 ===")
        return fallbackValue
    end
end

--- 写入 UID 级玩家属性缓存，供 Pawn 销毁后的统一最终存档使用。
--- @param playerUID number|string 玩家 UID
--- @param attrName string 属性名
--- @param value number 属性值
--- @return boolean 是否写入成功
function PlayerExitGame.SetCachedPlayerAttribute(playerUID, attrName, value)
    ugcprint("【PlayerExitGame+SetCachedPlayerAttribute】=== 开始[写入玩家属性缓存] ===")
    ugcprint("【PlayerExitGame+SetCachedPlayerAttribute】数据: playerUID=" .. tostring(playerUID) .. ", attrName=" .. tostring(attrName) .. ", value=" .. tostring(value))
    if playerUID and attrName then
        local uidKey = tostring(playerUID) -- 统一后的 UID 字符串键
        ugcprint("【PlayerExitGame+SetCachedPlayerAttribute】分支: 参数有效，uidKey=" .. tostring(uidKey))
        if PlayerAttributeCache[uidKey] then
            ugcprint("【PlayerExitGame+SetCachedPlayerAttribute】分支: 已存在属性缓存表")
        else
            PlayerAttributeCache[uidKey] = {}
            ugcprint("【PlayerExitGame+SetCachedPlayerAttribute】分支: 新建属性缓存表")
        end
        PlayerAttributeCache[uidKey][attrName] = value
        ugcprint("【PlayerExitGame+SetCachedPlayerAttribute】=== [写入玩家属性缓存]完毕：成功 ===")
        return true
    else
        ugcprint("【PlayerExitGame+SetCachedPlayerAttribute】分支: playerUID或attrName无效，不写入缓存")
        ugcprint("【PlayerExitGame+SetCachedPlayerAttribute】=== [写入玩家属性缓存]完毕：失败 ===")
        return false
    end
end

--- 获取 UID 对应的玩家属性缓存。
--- @param playerUID number|string 玩家 UID
--- @return table|nil 属性缓存
function PlayerExitGame.GetCachedPlayerAttributes(playerUID)
    ugcprint("【PlayerExitGame+GetCachedPlayerAttributes】=== 开始[读取玩家属性缓存] ===")
    ugcprint("【PlayerExitGame+GetCachedPlayerAttributes】数据: playerUID=" .. tostring(playerUID))
    if playerUID then
        local uidKey = tostring(playerUID) -- 统一后的 UID 字符串键
        local cachedAttributes = PlayerAttributeCache[uidKey] -- 当前 UID 的属性缓存
        if cachedAttributes then
            ugcprint("【PlayerExitGame+GetCachedPlayerAttributes】分支: 找到属性缓存")
        else
            ugcprint("【PlayerExitGame+GetCachedPlayerAttributes】分支: 未找到属性缓存")
        end
        ugcprint("【PlayerExitGame+GetCachedPlayerAttributes】=== [读取玩家属性缓存]完毕：成功 ===")
        return cachedAttributes
    else
        ugcprint("【PlayerExitGame+GetCachedPlayerAttributes】分支: playerUID无效")
        ugcprint("【PlayerExitGame+GetCachedPlayerAttributes】=== [读取玩家属性缓存]完毕：失败 ===")
        return nil
    end
end

--- 清除 UID 对应的玩家属性缓存，仅允许在最终存档成功后调用。
--- @param playerUID number|string 玩家 UID
--- @return boolean 是否完成清理
function PlayerExitGame.ClearCachedPlayerAttributes(playerUID)
    ugcprint("【PlayerExitGame+ClearCachedPlayerAttributes】=== 开始[清理玩家属性缓存] ===")
    ugcprint("【PlayerExitGame+ClearCachedPlayerAttributes】数据: playerUID=" .. tostring(playerUID))
    if playerUID then
        local uidKey = tostring(playerUID) -- 统一后的 UID 字符串键
        PlayerAttributeCache[uidKey] = nil
        ugcprint("【PlayerExitGame+ClearCachedPlayerAttributes】分支: 已清理UID属性缓存, uidKey=" .. tostring(uidKey))
        ugcprint("【PlayerExitGame+ClearCachedPlayerAttributes】=== [清理玩家属性缓存]完毕：成功 ===")
        return true
    else
        ugcprint("【PlayerExitGame+ClearCachedPlayerAttributes】分支: playerUID无效，不执行清理")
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
    ugcprint("【PlayerExitGame+CapturePlayerAttributes】=== 开始[抓取玩家属性快照] ===")
    local hasAuthority = PlayerPawn and PlayerPawn:HasAuthority() or false -- Pawn 当前是否具有服务端权限
    local snapshotReason = tostring(Reason or "Unknown") -- 本次属性快照原因
    ugcprint("【PlayerExitGame+CapturePlayerAttributes】数据: PlayerPawn=" .. tostring(PlayerPawn) .. ", playerUID=" .. tostring(playerUID) .. ", Reason=" .. snapshotReason .. ", HasAuthority=" .. tostring(hasAuthority))
    if PlayerPawn then
        if hasAuthority then
            ugcprint("【PlayerExitGame+CapturePlayerAttributes】分支: 服务端开始抓取属性快照")
            if playerUID then
                local captureOk, captureError = pcall(function() -- 属性快照抓取结果及错误信息
                    local exitTime = TimeUtils.GetCurrentTimeSec() -- 当前服务器退出时间戳
                    local setExitOk, setExitError = pcall(function() -- ExitTime 属性写入结果及错误信息
                        UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "ExitTime", exitTime)
                    end)
                    if setExitOk then
                        ugcprint("【PlayerExitGame+CapturePlayerAttributes】分支: ExitTime属性写入成功")
                    else
                        ugcprint("【PlayerExitGame+CapturePlayerAttributes】错误: " .. tostring(setExitError))
                    end
                    local initialExitCacheOk = PlayerExitGame.SetCachedPlayerAttribute(playerUID, "ExitTime", exitTime) -- 属性监听重入前先固定本轮退出时间的缓存写入结果
                    ugcprint("【PlayerExitGame+CapturePlayerAttributes】数据: initialExitCacheOk=" .. tostring(initialExitCacheOk) .. ", exitTime=" .. tostring(exitTime))
                    local existingCache = PlayerExitGame.GetCachedPlayerAttributes(playerUID) -- 抓取前既有 UID 级缓存，读失败时优先保留
                    local capturedCount = 0 -- 本轮成功从属性系统抓取并写入缓存的字段数
                    local retainedCount = 0 -- 本轮因读失败而保留既有缓存/不写入默认值的字段数
                    for attributeIndex, attrName in ipairs(PlayerAttributeNames) do
                        local attributeDefaultValue = PlayerExitGame.GetPlayerAttributeDefaultValue(attrName) -- 当前属性业务默认值，仅作日志参考
                        if attrName == "ExitTime" then
                            ugcprint("【PlayerExitGame+CapturePlayerAttributes】分支: ExitTime使用本轮时间戳，跳过属性系统回读, attributeIndex=" .. tostring(attributeIndex) .. ", exitTime=" .. tostring(exitTime))
                        else
                            local attributeValue, readError = PlayerExitGame.TryGetAttr(PlayerPawn, attrName) -- 仅接受真实读数，失败返回 nil
                            if attributeValue ~= nil then
                                -- 业务初始值属性：仅当读到明确无效（<=0）且缓存也无有效值时，才用默认值补齐；禁止用默认值覆盖缓存
                                if attributeDefaultValue > 0 and attributeValue <= 0 then
                                    local cachedValue = existingCache and tonumber(existingCache[attrName]) or nil -- 既有缓存中的有效数值
                                    if cachedValue ~= nil and cachedValue > 0 then
                                        ugcprint("【PlayerExitGame+CapturePlayerAttributes】分支: 读数无效但缓存有效，保留缓存, attrName=" .. tostring(attrName) .. ", readValue=" .. tostring(attributeValue) .. ", cachedValue=" .. tostring(cachedValue))
                                        retainedCount = retainedCount + 1
                                    else
                                        ugcprint("【PlayerExitGame+CapturePlayerAttributes】分支: 读数与缓存均无效，写入业务默认值, attrName=" .. tostring(attrName) .. ", oldValue=" .. tostring(attributeValue) .. ", defaultValue=" .. tostring(attributeDefaultValue))
                                        PlayerExitGame.SetCachedPlayerAttribute(playerUID, attrName, attributeDefaultValue)
                                        capturedCount = capturedCount + 1
                                    end
                                else
                                    ugcprint("【PlayerExitGame+CapturePlayerAttributes】分支: 属性真实读数有效，写入缓存, attrName=" .. tostring(attrName) .. ", value=" .. tostring(attributeValue) .. ", attributeIndex=" .. tostring(attributeIndex))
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
                    ugcprint("【PlayerExitGame+CapturePlayerAttributes】数据: finalExitCacheOk=" .. tostring(finalExitCacheOk) .. ", ExitTime=" .. tostring(exitTime) .. ", CachedExitTime=" .. tostring(cachedExitTime) .. ", exitTimeConsistent=" .. tostring(exitTimeConsistent) .. ", capturedCount=" .. tostring(capturedCount) .. ", retainedCount=" .. tostring(retainedCount))
                    if not exitTimeConsistent then
                        error("ExitTime缓存一致性校验失败, expected=" .. tostring(exitTime) .. ", actual=" .. tostring(cachedExitTime))
                    else
                        ugcprint("【PlayerExitGame+CapturePlayerAttributes】分支: ExitTime缓存一致性校验通过")
                    end
                end)
                if captureOk then
                    ugcprint("【PlayerExitGame+CapturePlayerAttributes】=== [抓取玩家属性快照]完毕：成功 ===")
                    return true
                else
                    ugcprint("【PlayerExitGame+CapturePlayerAttributes】错误: " .. tostring(captureError))
                    ugcprint("【PlayerExitGame+CapturePlayerAttributes】=== [抓取玩家属性快照]完毕：失败 ===")
                    return false
                end
            else
                ugcprint("【PlayerExitGame+CapturePlayerAttributes】分支: playerUID无效，无法建立UID级快照")
            end
        else
            ugcprint("【PlayerExitGame+CapturePlayerAttributes】分支: 客户端不执行服务端属性快照")
        end
    else
        ugcprint("【PlayerExitGame+CapturePlayerAttributes】分支: PlayerPawn为空，保留既有缓存")
    end
    ugcprint("【PlayerExitGame+CapturePlayerAttributes】=== [抓取玩家属性快照]完毕：未抓取 ===")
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
    ugcprint("【PlayerExitGame+MergePlayerAttributes】=== 开始[合并玩家属性存档] ===")
    local mergedData = PlayerData or {} -- 本次统一最终存档使用的完整存档表
    local mergeReason = tostring(Reason or "Unknown") -- 本次属性合并原因
    local hasAuthority = PlayerPawn and PlayerPawn:HasAuthority() or nil -- Pawn 权限状态，Pawn 为空时为 nil
    ugcprint("【PlayerExitGame+MergePlayerAttributes】数据: PlayerData=" .. tostring(PlayerData) .. ", PlayerPawn=" .. tostring(PlayerPawn) .. ", playerUID=" .. tostring(playerUID) .. ", Reason=" .. mergeReason .. ", HasAuthority=" .. tostring(hasAuthority))
    if not playerUID then
        ugcprint("【PlayerExitGame+MergePlayerAttributes】分支: playerUID无效，无法合并属性")
        ugcprint("【PlayerExitGame+MergePlayerAttributes】=== [合并玩家属性存档]完毕：失败 ===")
        return false, mergedData
    else
        ugcprint("【PlayerExitGame+MergePlayerAttributes】分支: playerUID有效")
    end
    if PlayerPawn then
        if hasAuthority then
            ugcprint("【PlayerExitGame+MergePlayerAttributes】分支: 服务端Pawn有效，先刷新属性快照")
            PlayerExitGame.CapturePlayerAttributes(PlayerPawn, playerUID, mergeReason)
        else
            ugcprint("【PlayerExitGame+MergePlayerAttributes】分支: Pawn位于客户端，不执行服务端属性读取")
        end
    else
        ugcprint("【PlayerExitGame+MergePlayerAttributes】分支: Pawn已销毁，使用UID级缓存或既有存档属性")
    end
    local cachedAttributes = PlayerExitGame.GetCachedPlayerAttributes(playerUID) -- 当前 UID 的最新属性缓存
    local existingAttributes = mergedData["PlayerAttributes"] or {} -- 存档中已有的玩家属性数据
    local playerAttributes = {} -- 即将写回完整存档的玩家属性纯 Lua 表
    for _, attrName in ipairs(PlayerAttributeNames) do
        local attributeDefaultValue = PlayerExitGame.GetPlayerAttributeDefaultValue(attrName) -- 当前属性业务默认值
        if cachedAttributes and cachedAttributes[attrName] ~= nil then
            local cachedNumericValue = tonumber(cachedAttributes[attrName]) -- 缓存值的数值化结果
            -- 对有业务初始值的字段：缓存若是无效 0，优先回退到既有存档有效值，避免监听初始写入 0 污染最终存档
            if attributeDefaultValue > 0 and (cachedNumericValue == nil or cachedNumericValue <= 0) and existingAttributes[attrName] ~= nil then
                local existingNumericValue = tonumber(existingAttributes[attrName]) -- 既有存档数值
                if existingNumericValue ~= nil and existingNumericValue > 0 then
                    playerAttributes[attrName] = existingNumericValue
                    ugcprint("【PlayerExitGame+MergePlayerAttributes】分支: 缓存无效，回退既有存档属性, " .. tostring(attrName) .. "=" .. tostring(playerAttributes[attrName]))
                else
                    playerAttributes[attrName] = attributeDefaultValue
                    ugcprint("【PlayerExitGame+MergePlayerAttributes】分支: 缓存与存档均无效，使用业务默认值, " .. tostring(attrName) .. "=" .. tostring(playerAttributes[attrName]))
                end
            else
                playerAttributes[attrName] = cachedNumericValue ~= nil and cachedNumericValue or cachedAttributes[attrName]
                ugcprint("【PlayerExitGame+MergePlayerAttributes】分支: 使用缓存属性, " .. tostring(attrName) .. "=" .. tostring(playerAttributes[attrName]))
            end
        elseif existingAttributes[attrName] ~= nil then
            local existingNumericValue = tonumber(existingAttributes[attrName]) -- 既有存档数值
            if attributeDefaultValue > 0 and (existingNumericValue == nil or existingNumericValue <= 0) then
                playerAttributes[attrName] = attributeDefaultValue
                ugcprint("【PlayerExitGame+MergePlayerAttributes】分支: 既有存档属性无效，使用业务默认值, " .. tostring(attrName) .. "=" .. tostring(playerAttributes[attrName]))
            else
                playerAttributes[attrName] = existingNumericValue ~= nil and existingNumericValue or existingAttributes[attrName]
                ugcprint("【PlayerExitGame+MergePlayerAttributes】分支: 使用既有存档属性, " .. tostring(attrName) .. "=" .. tostring(playerAttributes[attrName]))
            end
        else
            playerAttributes[attrName] = attributeDefaultValue
            ugcprint("【PlayerExitGame+MergePlayerAttributes】分支: 属性无缓存且无旧值，使用业务默认值, attrName=" .. tostring(attrName) .. ", defaultValue=" .. tostring(attributeDefaultValue))
        end
    end
    mergedData["PlayerAttributes"] = playerAttributes
    ugcprint("【PlayerExitGame+MergePlayerAttributes】数据: Gold=" .. tostring(playerAttributes.Gold) .. ", ExitTime=" .. tostring(playerAttributes.ExitTime) .. ", WorkMaxCount=" .. tostring(playerAttributes.WorkMaxCount) .. ", PetSizeAddRate=" .. tostring(playerAttributes.PetSizeAddRate) .. ", NameCount=" .. tostring(playerAttributes.NameCount))
    ugcprint("【PlayerExitGame+MergePlayerAttributes】=== [合并玩家属性存档]完毕：成功 ===")
    return true, mergedData
end

--- Pawn 模式事件入口，仅抓取临时属性快照，不直接写档，避免覆盖 Controller 的完整数据。
--- @param ... any 模式事件透传参数
--- @return boolean 是否成功抓取属性快照
function PlayerExitGame:Execute(...)
    ugcprint("【PlayerExitGame+Execute】=== 开始[处理Pawn退出属性快照] ===")
    local PlayerPawn = self.Player -- 模式事件传入的玩家 Pawn
    local hasAuthority = PlayerPawn and PlayerPawn:HasAuthority() or false -- Pawn 当前是否具有服务端权限
    ugcprint("【PlayerExitGame+Execute】数据: PlayerPawn=" .. tostring(PlayerPawn) .. ", HasAuthority=" .. tostring(hasAuthority))
    if PlayerPawn then
        if hasAuthority then
            ugcprint("【PlayerExitGame+Execute】分支: 服务端处理Pawn退出属性快照")
            local playerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(PlayerPawn)
            local rideCleanupOk = RideOccupancyManager.RemovePlayerFromAllRides(playerController, "PlayerExitGame")
            ugcprint("【PlayerExitGame+Execute】数据: rideCleanupOk=" .. tostring(rideCleanupOk))
            local playerUID = UGCGameSystem.GetUIDByPlayerPawn(PlayerPawn) -- 当前 Pawn 对应的玩家 UID
            local ControllerExitGame = require("Script.gamemode.ControllerExitGame") -- 最终存档状态管理模块
            if ControllerExitGame.IsPlayerArchiveSaved(playerUID) then
                ugcprint("【PlayerExitGame+Execute】分支: 已最终保存，跳过重复写档与属性快照, UID=" .. tostring(playerUID))
                ugcprint("【PlayerExitGame+Execute】=== [处理Pawn退出属性快照]完毕：已最终保存 ===")
                return true
            else
                ugcprint("【PlayerExitGame+Execute】分支: 尚未最终保存，抓取临时属性快照, UID=" .. tostring(playerUID))
                local captureResult = PlayerExitGame.CapturePlayerAttributes(PlayerPawn, playerUID, "PawnEndPlay") -- 临时属性快照结果
                ugcprint("【PlayerExitGame+Execute】数据: captureResult=" .. tostring(captureResult))
                if captureResult then
                    ugcprint("【PlayerExitGame+Execute】=== [处理Pawn退出属性快照]完毕：成功 ===")
                else
                    ugcprint("【PlayerExitGame+Execute】=== [处理Pawn退出属性快照]完毕：失败 ===")
                end
                return captureResult
            end
        else
            ugcprint("【PlayerExitGame+Execute】分支: 客户端不执行服务端属性快照")
        end
    else
        ugcprint("【PlayerExitGame+Execute】分支: PlayerPawn为空，无法抓取属性快照")
    end
    ugcprint("【PlayerExitGame+Execute】=== [处理Pawn退出属性快照]完毕：未处理 ===")
    return false
end

return PlayerExitGame
