local PetActorDic = {
    Player = {}
}

local TimeUtils = require("Script.Common.Utils.TimeUtils")
local PetCharmConfig = require("Script.Common.Utils.PetCharmConfig") -- 统一宠物魅力基础值、等级成长与旧存档迁移规则模块
local PlayerExitGame = require("Script.gamemode.PlayerExitGame") -- 玩家属性统一名单与默认值来源，保证读档字段与存档一致
local ExpLevelUp = require("Script.gamemode.ExpLevelUp") -- 宠物等级经验阈值唯一来源，供 100 级及以上旧档恢复重算
local ControllerExitGame = require("Script.gamemode.ControllerExitGame") -- 重连读档前处理上一代退出冻结快照
local NewPlayerTutorialRewardState = require("Script.Function.NewPlayerTutorialRewardState") -- 新手教程奖励持久状态（登录恢复入口）
local PetPersist = require("Script.Common.Utils.PetPersist")
local Phase2ArchiveHelper = require("Script.Common.Utils.Phase2ArchiveHelper") -- （2）期存档扩展与混合存储
local PetProgressionCalc = require("Script.Common.Utils.PetProgressionCalc") -- 表 21 数值加算池与四维上限算子
local PetMasterConfig = require("Script.Common.PetMasterConfig") -- 全 30 宠统一主配置真源

--- 计算读档恢复时应写入的宠物经验上限。
--- 100 级以内保留存档原值，兼容旧存档缓存；100 级及以上按当前等级经验曲线重算。
--- @param restoredLevel number 从存档恢复的宠物等级
--- @param savedExpMax number|nil 存档中记录的经验上限
--- @return number 恢复时应写入的经验上限
local function ResolveRestoredExpMax(restoredLevel, savedExpMax)
    if restoredLevel >= 100 then
        return ExpLevelUp.GetRequiredExp(restoredLevel)
    end
    return tonumber(savedExpMax) or 100
end

-- 宠物池表名列表（用于读档时查找UI3D/ModelName）
local PET_POOL_TABLES = {
    "DJCWD", "ZJCWD", "GJCWD",
    "QLCWD", "BHCWD", "HLCWD", "CSCWD",
    "NWCWD", "WLCWD", "XWCWD", "KFCWD", "SYCWD", "XHCWD",
    "HXCWD", "HBCWD", "MYCWD",
}

-- 模块级缓存：PetPath → ModelName
local _petPathToModelName = nil

--- 打印玩家登录时读取到的原始宠物档投影（结算前输入）；不再递归打印全档或明文 UID。
--- @param playerUID any 当前登录玩家UID（保留签名，不写入日志）
--- @param archiveData any GetPlayerArchiveData返回的原始存档数据
--- @param Controller PlayerController 当前玩家控制器
--- @return boolean 是否完成打印
local function PrintLoginArchiveData(playerUID, archiveData, Controller)
    local hasAuthority = Controller and Controller:HasAuthority() or false -- 当前控制器是否位于服务端权威端
    ugcprint("【PetActorDic+PrintLoginArchiveData】入口: archiveDataType=" .. tostring(type(archiveData)) .. ", HasAuthority=" .. tostring(hasAuthority))

    if hasAuthority then
        local printOk, projectionOrError = pcall(function()
            local petData = type(archiveData) == "table" and archiveData.PetData or nil
            local offlineIncome = type(archiveData) == "table" and type(archiveData.OfflineIncome) == "table" and archiveData.OfflineIncome or {}
            local petProjection = ControllerExitGame.ProjectPetArchiveFields(petData)
            ugcprint("【PetActorDic+PrintLoginArchiveData】原始档投影: PetCount=" .. tostring(type(petData) == "table" and #petData or 0)
                .. ", Pet=" .. petProjection
                .. ", ExitTime=" .. tostring(offlineIncome.ExitTime)
                .. ", LastSettledExitTime=" .. tostring(offlineIncome.LastSettledExitTime)
                .. ", OfflineIncomeTime=" .. tostring(offlineIncome.OfflineIncomeTime))
            return petProjection
        end)
        if printOk then
            ugcprint("【PetActorDic+PrintLoginArchiveData】出口: 原始档投影打印成功")
            return true
        else
            ugcprint("【PetActorDic+PrintLoginArchiveData】错误: 原始档投影打印异常, Error=" .. tostring(projectionOrError))
        end
    else
        ugcprint("【PetActorDic+PrintLoginArchiveData】错误: 当前不是服务端权威端，禁止调用登录存档打印")
    end

    ugcprint("【PetActorDic+PrintLoginArchiveData】出口: 原始档投影打印失败")
    return false
end

--- 构建PetPath→ModelName的缓存（遍历所有宠物池表）
local function BuildPetPathToModelNameCache()
    if _petPathToModelName ~= nil then
        return
    end
    _petPathToModelName = {}
    for _, tableName in ipairs(PET_POOL_TABLES) do
        local tablePath = 'Asset/Data/Table/Customized/PetPool/' .. tableName .. '.' .. tableName
        local fullPath = UGCGameSystem.GetUGCResourcesFullPath(tablePath)
        if fullPath then
            local rowCount = UGCGameSystem.GetTableCount(fullPath) or 0
            for i = 1, rowCount do
                local rowData = UGCGameSystem.GetTableDataByRowName(fullPath, i)
                if rowData and rowData.PetPath and rowData.ModelName and rowData.ModelName ~= "" then
                    _petPathToModelName[rowData.PetPath] = rowData.ModelName
                end
            end
        end
    end
    --[[ output log disabled ]]
end

--- 根据宠物蓝图路径查找3D展示模型名
---@param petPath string 宠物蓝图路径（如 Asset/Blueprint/Prefabs/...）
---@return string|nil 模型名（如 "NewBlueprint"）
local function GetModelNameByPetPath(petPath)
    BuildPetPathToModelNameCache()
    return _petPathToModelName[petPath]
end

--- 清空一个运行时宠物数组，兼容ULuaArrayHelper与普通Lua数组。
--- @param arrayValue table|userdata 待清空数组
--- @param arrayName string 日志中的数组名称
--- @return boolean 是否清空成功
local function ClearRuntimePetArray(arrayValue, arrayName)
    --[[ output log disabled ]]
    local resolvedArrayName = tostring(arrayName or "UnknownArray") -- 当前待清空数组的日志名称
    local clearSucceeded = true -- 当前数组是否完整清空
    local countOk, beforeCount = pcall(function() -- 清空前数组数量读取结果与数量
        return arrayValue and #arrayValue or 0
    end)
    --[[ output log disabled ]]
    if not arrayValue then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return true
    else
        --[[ output log disabled ]]
    end

    while #arrayValue > 0 do
        local removeOk, removeError = pcall(function() -- 当前首项移除结果与错误信息
            if arrayValue.RemoveAt then
                --[[ output log disabled ]]
                arrayValue:RemoveAt(1)
            else
                --[[ output log disabled ]]
                table.remove(arrayValue, 1)
            end
        end)
        if removeOk then
            --[[ output log disabled ]]
        else
            clearSucceeded = false
            ugcprint("【PetActorDic+ClearRuntimePetArray】错误: 首项移除失败, arrayName=" .. resolvedArrayName .. ", Error=" .. tostring(removeError))
            break
        end
    end

    --[[ output log disabled ]]
    ugcprint("【PetActorDic+ClearRuntimePetArray】=== [清空运行时宠物数组]完毕：" .. (clearSucceeded and "成功" or "失败") .. " ===")
    return clearSucceeded
end

--- 绿洲币宠物池与永久购买标记位映射。
--- 三个绿洲币宠物池（青龙/白虎/九尾狐）各只有一行配置，购买标记置位即可唯一确定对应宠物。
local OASIS_PET_RECOVERY_CONFIG = {
    { PoolName = "QLCWD", PurchaseBit = 1, DisplayName = "青龙" },
    { PoolName = "BHCWD", PurchaseBit = 2, DisplayName = "白虎" },
    { PoolName = "HLCWD", PurchaseBit = 4, DisplayName = "九尾狐" },
    -- bit 8 曾为奶泡蛙(NWCWD)历史保留位，已移除，不可复用
    { PoolName = "WLCWD", PurchaseBit = 16, DisplayName = "啸月狼" },
    { PoolName = "XWCWD", PurchaseBit = 32, DisplayName = "玄武" },
    { PoolName = "KFCWD", PurchaseBit = 64, DisplayName = "翠小羽" },
    { PoolName = "SYCWD", PurchaseBit = 128, DisplayName = "潮流鲨" },
    { PoolName = "XHCWD", PurchaseBit = 256, DisplayName = "香蕉猴" },
    { PoolName = "HXCWD", PurchaseBit = 512, DisplayName = "巧手浣熊" },
    { PoolName = "HBCWD", PurchaseBit = 1024, DisplayName = "波波海豹" },
    { PoolName = "MYCWD", PurchaseBit = 2048, DisplayName = "卷角云羊" },
}

--- 按永久购买标记补回丢失的绿洲币宠物。
--- 背景：绿洲币宠物购买成功时先 SpawnPet、后写入 OasisPetPurchaseFlags 标记位。
--- 历史上存在「运行时宠物数组为空时进度快照仍覆盖存档」的窗口，宠物记录被删而购买标记残留，
--- 商城显示已售罄、玩家永久无法重新获得。此处以购买标记为权威，按宠物池配置补发缺失的已购宠物。
--- @param Controller userdata 玩家控制器
--- @param purchaseFlags number 存档中的三宠永久购买标记位
--- @return number recoveredCount 本次补发的宠物数量
local function RecoverMissingOasisPets(Controller, purchaseFlags)
    local flags = math.floor(tonumber(purchaseFlags) or 0) -- 归一化后的购买标记位
    if flags <= 0 or not Controller then
        return 0
    end

    local ownedPaths = {} -- 玩家当前已拥有的宠物蓝图路径集合
    if Controller.PetDataStrct then
        for index = 1, #Controller.PetDataStrct do
            local petRecord = Controller.PetDataStrct[index] -- 当前已恢复的宠物存档记录
            local petPath = petRecord and petRecord.Path or nil -- 当前宠物蓝图路径
            if type(petPath) == "string" and petPath ~= "" then
                ownedPaths[petPath] = true
            end
        end
    end

    local recoveredCount = 0 -- 本次成功补发的宠物数量
    for _, config in ipairs(OASIS_PET_RECOVERY_CONFIG) do
        local purchased = math.floor(flags / config.PurchaseBit) % 2 == 1 -- 当前宠物是否已购买
        if purchased then
            local tablePath = UGCGameSystem.GetUGCResourcesFullPath("Asset/Data/Table/Customized/PetPool/" .. config.PoolName .. "." .. config.PoolName) -- 当前宠物池配置表完整路径
            local rowCount = tablePath and (UGCGameSystem.GetTableCount(tablePath) or 0) or 0 -- 当前宠物池配置行数
            local rowData = rowCount > 0 and UGCGameSystem.GetTableDataByRowName(tablePath, 1) or nil -- 宠物池首行配置
            local petPath = rowData and (rowData.PetPath or "") or "" -- 当前绿洲币宠物的蓝图路径
            if petPath == "" then
                ugcprint("【PetActorDic+RecoverMissingOasisPets】警告: 宠物池配置缺失或PetPath为空, Pool=" .. tostring(config.PoolName))
            elseif not ownedPaths[petPath] then
                local PlayerState = UGCGameSystem.GetPlayerStateByPlayerController(Controller) -- 补发生成宠物所需的玩家状态
                if not PlayerState then
                    ugcprint("【PetActorDic+RecoverMissingOasisPets】警告: 无法获取PlayerState，跳过补发, Pool=" .. tostring(config.PoolName))
                else
                    local petName = rowData.Name or config.DisplayName -- 补发宠物的显示名称
                    local iconTexture = rowData.Texture or "" -- 补发宠物的头像纹理路径
                    local modelName = rowData.ModelName or "" -- 补发宠物的3D展示模型名
                    local spawnOk, spawnedPet = pcall(function() -- 补发宠物生成结果与错误信息
                        return PlayerState:SpawnPet(petPath, { X = 0, Y = 0, Z = 0 }, { X = 1.0, Y = 1.0, Z = 1.0 }, petName, iconTexture, nil, modelName)
                    end)
                    if spawnOk and spawnedPet then
                        ownedPaths[petPath] = true
                        recoveredCount = recoveredCount + 1
                        ugcprint("【PetActorDic+RecoverMissingOasisPets】关键数据: 已按购买标记补回绿洲币宠物, Pool=" .. tostring(config.PoolName) .. ", Pet=" .. tostring(petName) .. ", Path=" .. tostring(petPath))
                    else
                        ugcprint("【PetActorDic+RecoverMissingOasisPets】错误: 绿洲币宠物补发失败, Pool=" .. tostring(config.PoolName) .. ", Ok=" .. tostring(spawnOk) .. ", Result=" .. tostring(spawnedPet))
                    end
                end
            end
        end
    end
    ugcprint("【PetActorDic+RecoverMissingOasisPets】数据: 绿洲币宠物补发完成, Flags=" .. tostring(flags) .. ", Recovered=" .. tostring(recoveredCount))
    return recoveredCount
end

--- 清理当前控制器的旧宠物Actor、监听和三个运行时数组，模拟新一轮登录前的空运行时环境。
--- @param Controller PlayerController 玩家控制器
--- @return boolean 是否清理成功
local function ResetRuntimePetState(Controller)
    --[[ output log disabled ]]
    local resetSucceeded = true -- 本次运行时宠物状态是否完整重置
    -- 读档替换/失败时先清掉本轮控制器权威进度；随后按存档记录重新登记，避免旧 Actor 值残留。
    ExpLevelUp.ClearControllerProgress(Controller, "ResetRuntimePetState")
    local uniquePetActors = {} -- 按Actor字符串键去重的旧宠物Actor表
    local uniquePetActorCount = 0 -- 收集到的唯一旧宠物Actor数量
    --[[ output log disabled ]]
    if Controller then
        --[[ output log disabled ]]
    else
        ugcprint("【PetActorDic+ResetRuntimePetState】错误: Controller为空")
        ugcprint("【PetActorDic+ResetRuntimePetState】=== [重置运行时宠物状态]完毕：失败 ===")
        return false
    end

    --- 将一个旧宠物Actor按对象字符串去重后加入待销毁表。
    --- @param petActor AActor|nil 旧宠物Actor
    --- @param sourceName string Actor来源数组名称
    --- @param sourceIndex number Actor在来源数组中的索引
    --- @return nil 无返回值
    local function CollectPetActor(petActor, sourceName, sourceIndex)
        --[[ output log disabled ]]
        local actorKey = petActor and tostring(petActor) or nil -- 当前旧宠物Actor的去重键
        --[[ output log disabled ]]
        if actorKey and not uniquePetActors[actorKey] then
            uniquePetActors[actorKey] = petActor
            uniquePetActorCount = uniquePetActorCount + 1
            --[[ output log disabled ]]
        elseif actorKey then
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
        --[[ output log disabled ]]
    end

    if Controller.PetDataArr then
        --[[ output log disabled ]]
        for petIndex = 1, #Controller.PetDataArr do -- 遍历Actor追踪数组中的旧宠物
            CollectPetActor(Controller.PetDataArr[petIndex], "PetDataArr", petIndex)
        end
    else
        --[[ output log disabled ]]
    end
    if Controller.WarehouseData then
        --[[ output log disabled ]]
        for warehouseIndex = 1, #Controller.WarehouseData do -- 遍历仓库数组中的旧宠物引用
            local warehouseItem = Controller.WarehouseData[warehouseIndex] -- 当前仓库宠物记录
            CollectPetActor(warehouseItem and warehouseItem.PetActor or nil, "WarehouseData", warehouseIndex)
        end
    else
        --[[ output log disabled ]]
    end
    if Controller.PetDataStrct then
        --[[ output log disabled ]]
        for structIndex = 1, #Controller.PetDataStrct do -- 遍历宠物存档结构数组中的旧宠物引用
            local structItem = Controller.PetDataStrct[structIndex] -- 当前宠物存档结构记录
            CollectPetActor(structItem and structItem.PetActor or nil, "PetDataStrct", structIndex)
        end
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]

    if Controller.RemovePetAttributeChangedListeners then
        --[[ output log disabled ]]
        local removeListenersOk, removeListenersError = pcall(function() -- 旧宠物属性监听注销结果与错误信息
            Controller:RemovePetAttributeChangedListeners()
        end)
        if removeListenersOk then
            --[[ output log disabled ]]
        else
            resetSucceeded = false
            ugcprint("【PetActorDic+ResetRuntimePetState】错误: 旧宠物属性监听注销失败, Error=" .. tostring(removeListenersError))
        end
    else
        --[[ output log disabled ]]
    end

    local petDataArrCleared = ClearRuntimePetArray(Controller.PetDataArr, "PetDataArr") -- Actor追踪数组清理结果
    local petDataStructCleared = ClearRuntimePetArray(Controller.PetDataStrct, "PetDataStrct") -- 宠物存档结构数组清理结果
    local warehouseDataCleared = ClearRuntimePetArray(Controller.WarehouseData, "WarehouseData") -- 宠物仓库数组清理结果
    Phase2ArchiveHelper.ClearPetRuntimeMeta(Controller)
    if petDataArrCleared and petDataStructCleared and warehouseDataCleared then
        --[[ output log disabled ]]
    else
        resetSucceeded = false
        ugcprint("【PetActorDic+ResetRuntimePetState】错误: 存在运行时宠物数组清理失败")
    end

    for actorKey, petActor in pairs(uniquePetActors) do -- 遍历并销毁去重后的旧宠物Actor
        local destroyOk, destroyError = pcall(function() -- 当前旧宠物Actor销毁结果与错误信息
            require("Script.Common.Utils.BonusPool").ClearPet(petActor)
            PetPersist.Clear(petActor)
            UGCActorComponentUtility.DestroyActor(petActor)
        end)
        if destroyOk then
            --[[ output log disabled ]]
        else
            resetSucceeded = false
            ugcprint("【PetActorDic+ResetRuntimePetState】错误: 旧宠物Actor销毁失败, actorKey=" .. tostring(actorKey) .. ", Error=" .. tostring(destroyError))
        end
    end
    ugcprint("【PetActorDic+ResetRuntimePetState】=== [重置运行时宠物状态]完毕：" .. (resetSucceeded and "成功" or "失败") .. " ===")
    return resetSucceeded
end

local PENDING_ARCHIVE_RETRY_INTERVAL = 1.0 -- 冻结批次未确认时每秒重试一次
local PENDING_ARCHIVE_RETRY_MAX = 5 -- 首次立即尝试后最多再重试5次
local PENDING_ARCHIVE_RETRY_TIP = "上一局存档暂未确认，请稍后重新进入" -- 超限提示文本

--- 登录读档遇到未确认冻结批次时启动有界重试；重复 Execute 不刷新预算、不叠 timer。
--- @param PlayerPawn userdata 玩家 Pawn
--- @param Controller userdata 玩家控制器
--- @param playerUID number|string 玩家 UID
--- @param sessionToken number|nil 本次登录 session token
--- @param loginGeneration number 本次登录请求代次
--- @param batchId string|nil 预期冻结批次 GUID
--- @return boolean 是否已启动或保持现有重试
local function SchedulePendingArchiveRetry(PlayerPawn, Controller, playerUID, sessionToken, loginGeneration, batchId)
    if Controller._PendingArchiveRetryActive == true and Controller._PendingArchiveRetryToken == sessionToken then
        return false
    end
    Controller._PendingArchiveRetryActive = true
    Controller._PendingArchiveRetryToken = sessionToken
    Controller._PendingArchiveRetryCount = 0
    local function RetryTick()
        -- 迟到回调校验：控制器/UID/session/登录代次/预期批次任一不符即零副作用退出。
        if Controller._PendingArchiveRetryActive ~= true
            or Controller._PendingArchiveRetryToken ~= sessionToken
            or Controller._PendingArchiveLoginGeneration ~= loginGeneration then
            return
        end
        local controllerValid = Controller and UGCObjectUtility.IsObjectValid(Controller) or false
        if not controllerValid then
            -- 本代控制器失效：释放本代 active 标记，不能影响替代它的新 timer。
            if Controller._PendingArchiveRetryToken == sessionToken then
                Controller._PendingArchiveRetryActive = false
            end
            return
        end
        if Controller._ArchiveExitStarted == true then
            -- 封口后停止登录轮询，不推进 pending、不发奖；只释放本代 active。
            if Controller._PendingArchiveRetryToken == sessionToken then
                Controller._PendingArchiveRetryActive = false
            end
            ugcprint("【PetActorDic+SchedulePendingArchiveRetry】分支: 控制器已进入退出封口，停止登录轮询重试")
            return
        end
        local currentUID = UGCGameSystem.GetUIDByPlayerController(Controller)
        local currentToken = ExpLevelUp.GetSessionToken(Controller)
        local pendingBatch = ControllerExitGame.GetPendingExitBatch(currentUID)
        if tostring(currentUID) ~= tostring(playerUID)
            or currentToken ~= sessionToken
            or (pendingBatch ~= nil and tostring(pendingBatch.BatchId) ~= tostring(batchId)) then
            -- 身份/代次/批次已变化：只释放本代 active，不触碰新代 timer。
            if Controller._PendingArchiveRetryToken == sessionToken then
                Controller._PendingArchiveRetryActive = false
            end
            return
        end
        local resolved, confirmedArchive = ControllerExitGame.ResolvePendingExitArchiveForUID(playerUID)
        if resolved then
            Controller._PendingArchiveRetryActive = false
            local retryOk, retryResult = pcall(function()
                return PetActorDic.LoadPlayerArchive(PlayerPawn, Controller, confirmedArchive)
            end)
            ugcprint("【PetActorDic+SchedulePendingArchiveRetry】数据: 冻结批次确认后重试读档, Ok=" .. tostring(retryOk) .. ", Result=" .. tostring(retryResult))
            return
        end
        Controller._PendingArchiveRetryCount = (Controller._PendingArchiveRetryCount or 0) + 1
        if Controller._PendingArchiveRetryCount >= PENDING_ARCHIVE_RETRY_MAX then
            Controller._PendingArchiveRetryActive = false
            local tipOk, tipError = pcall(function()
                UnrealNetwork.CallUnrealRPC(Controller, Controller, "FWDRPC_Call", "ClientShowTiShi", PENDING_ARCHIVE_RETRY_TIP)
            end)
            ugcprint("【PetActorDic+SchedulePendingArchiveRetry】错误: 冻结批次确认超限，终止本次恢复, TipOk=" .. tostring(tipOk) .. ", Error=" .. tostring(tipError))
            return
        end
        local retryDelegate = ObjectExtend.CreateDelegate(Controller, RetryTick)
        local retryTimerOk, retryTimerError = pcall(function()
            KismetSystemLibrary.K2_SetTimerDelegateForLua(retryDelegate, Controller, PENDING_ARCHIVE_RETRY_INTERVAL, false)
        end)
        if not retryTimerOk then
            if Controller._PendingArchiveRetryToken == sessionToken then
                Controller._PendingArchiveRetryActive = false
            end
            ugcprint("【PetActorDic+SchedulePendingArchiveRetry】错误: 重试定时器创建失败，释放本代重试标记, Error=" .. tostring(retryTimerError))
        end
    end
    local firstDelegate = ObjectExtend.CreateDelegate(Controller, RetryTick)
    local firstTimerOk, firstTimerError = pcall(function()
        KismetSystemLibrary.K2_SetTimerDelegateForLua(firstDelegate, Controller, PENDING_ARCHIVE_RETRY_INTERVAL, false)
    end)
    if not firstTimerOk then
        if Controller._PendingArchiveRetryToken == sessionToken then
            Controller._PendingArchiveRetryActive = false
        end
        ugcprint("【PetActorDic+SchedulePendingArchiveRetry】错误: 首次重试定时器创建失败，释放本代重试标记, Error=" .. tostring(firstTimerError))
        return false
    end
    return true
end

-- 四红必须同一宠、四个实际开放的独立槽；相同属性可独立抽中，不补推“首次洗出”。
local function HasFourMythicEntries(entries, rebirth)
    if type(entries) ~= "table" then return false end
    local config = require("Script.Common.Utils.PetEntryConfig")
    local sp = config.GetQualityById("SP")
    if config.SLOT_COUNT ~= 4 or config.QUALITY_SP ~= 6 or not sp or sp.Index ~= 6 or sp.Id ~= "SP" then
        return false
    end
    local seen, records, count = {}, {}, 0
    for k, entry in pairs(entries) do
        local i = tonumber(k)
        if not i or i < 1 or i > 4 or math.floor(i) ~= i or (k ~= i and k ~= tostring(i))
            or seen[i] or rebirth < config.GetSlotUnlockReborn(i)
            or type(entry) ~= "table" or records[entry] or type(entry.Id) ~= "string"
            or entry.Quality ~= 6 or (entry.QualityId ~= nil and entry.QualityId ~= "SP")
            or (entry.Slot ~= nil and entry.Slot ~= i) then return false end
        local def = config.GetEntry(entry.Id)
        local range = def and def.Id == entry.Id and def.Tiers[6]
        local v = entry.Value
        if not range or type(v) ~= "number" or v ~= v or v < range[1] - 1e-7 or v > range[2] + 1e-7
            or math.abs(v - math.floor(v * 1000 + 0.5) / 1000) > 1e-7
            or (entry.Name ~= nil and entry.Name ~= def.Name)
            or (entry.Category ~= nil and entry.Category ~= def.Category)
            or (entry.Unit ~= nil and entry.Unit ~= def.Unit) then return false end
        seen[i], records[entry], count = true, true, count + 1
    end
    return count == 4
end

-- v5“任一宠”只以本次平台原档为据；不能使用运行态的截断值、补发宠或未保存的转生结果。
local function CapturePetTitleEvidence(data, ctx)
    if not ctx or ctx.Purpose ~= "LoginLoad" or ctx.Source ~= "Platform" or ctx.Verified ~= true
        or ctx.NonEmpty ~= true or ctx.EmptyPetData ~= false or not ctx.SessionToken
        or not ctx.UIDKey or not ctx.LoginGeneration then return end
    local pets, state = data.PetData, data.TitleState or {}
    if type(state) ~= "table" then return end
    local owned = state.Unlocked or state.unlocked or {}
    if type(owned) ~= "table" then return end
    local highest, fiveStars, fourRed = 0, false, false
    for _, row in ipairs(pets) do
        if type(row) == "table" and type(row.Path) == "string" and row.Path:find("%S")
            and type(row.Location) == "table" then
            if row.StarLevel == 5 then fiveStars = true end
            local extra = row.PetExtra
            if extra == nil or type(extra) == "table" then
                local old, n = row.RebirthLevel, (extra or {}).RebornCount
                if n == nil then n = old end
                if type(n) == "number" and n >= 0 and n <= 20 and n == math.floor(n)
                    and (old == nil or old == n) then
                    highest = math.max(highest, n)
                    if not fourRed and extra and extra.Entries then
                        local checked, eligible = pcall(HasFourMythicEntries, extra.Entries, n)
                        fourRed = checked and eligible == true
                    end
                end
            end
        end
    end
    local missing = {}
    for _, level in ipairs({5, 10, 15, 20}) do
        local key = "Rebirth_" .. level
        if highest >= level and owned[key] ~= true then missing[#missing + 1] = key end
    end
    if fiveStars and owned.Star_Max1 ~= true then missing[#missing + 1] = "Star_Max1" end
    if fourRed and owned.Affix_Red4 ~= true then missing[#missing + 1] = "Affix_Red4" end
    if #missing > 0 then
        local known = {}
        for k, v in pairs(owned) do if v == true then known[k] = true end end
        return { pets = ControllerExitGame.DeepCopyArchiveValue(pets), missing = missing, known = known }
    end
end

-- 在整档更新的 mutator 内对比，不把宠物品种、名称或槽号当作跨局的唯一身份。
local function SamePetArchive(a, b, aliases)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    aliases = aliases or {}
    if aliases[b] then return aliases[b] == a end
    aliases[b] = a
    for k, v in pairs(a) do if not SamePetArchive(v, b[k], aliases) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

local function BackfillPetTitles(pc, ctx, evidence)
    local titles = require("Script.Common.Utils.TitleSystem")
    if titles.SupportsUnlockPredicate ~= true then return false end -- 旧脚本会忽略多余参数
    local function current()
        return ctx.Controller == pc and pc._PlayerArchiveLoaded == true and pc._PetArchiveReady == true
            and pc._PlayerArchiveTrusted == true and not pc._ArchiveBootstrapUnverified
            and pc._PlayerArchiveTrustedUID == ctx.UID and pc._PlayerArchiveTrustedToken == ctx.SessionToken
            and ControllerExitGame.IsArchiveReadContextCurrent(pc, ctx)
    end
    for _, key in ipairs(evidence.missing) do
        if not current() then return false end
        local ok = titles.Unlock(pc, key, function(latest, owner)
            if not current() or tostring(owner) ~= ctx.UIDKey
                or not SamePetArchive(evidence.pets, latest.PetData) then return false end
            -- 上一项若不可见，立即停止，避免拿旧整档覆盖前一次写入。
            local state = latest.TitleState or {}
            local owned = state.Unlocked or state.unlocked or {}
            for k in pairs(evidence.known) do if owned[k] ~= true then return false end end
            return true
        end)
        if ok ~= true then return false end
        evidence.known[key] = true
    end
    return true
end

--- 核心读档函数：根据存档数据恢复宠物Actor和玩家Pawn属性
--- 此函数为静态函数，可在Action蓝图和GM指令中复用
--- @param PlayerPawn Actor 玩家Pawn
--- @param Controller PlayerController 玩家控制器
--- @param confirmedArchive table|nil 已确认的上一代冻结批次读回档（重试成功时直接复用，不二次Get）
--- @return boolean 执行成功返回true
--- @return table|string 读档恢复摘要或失败原因
function PetActorDic.LoadPlayerArchive(PlayerPawn, Controller, confirmedArchive)
    --[[ output log disabled ]]
    local hasAuthority = Controller and Controller:HasAuthority() or false -- 当前控制器是否为服务端权威实例
    --[[ output log disabled ]]

    -- GetPlayerArchiveData 仅在服务器端生效
    if Controller and Controller:HasAuthority() then
        --[[ output log disabled ]]
        if Controller._ArchiveExitStarted == true then
            -- 封口后的本代迟到恢复不得重置运行时或发奖；新代控制器标记为 false，不受旧代影响。
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: 控制器已进入退出封口，拒绝迟到读档恢复")
            return false, "ArchiveExitStarted"
        end
        local sessionToken = ExpLevelUp.GetSessionToken(Controller) -- 本次登录 session token，用于拒绝旧回调
        if Controller._PendingArchiveRetryActive == true and Controller._PendingArchiveRetryToken == sessionToken then
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: 冻结批次重试进行中，重复读档请求不刷新预算")
            return false, "PendingArchiveRetryActive"
        end
        local loginGeneration = (Controller._PendingArchiveLoginGeneration or 0) + 1 -- 本次登录请求代次
        Controller._PendingArchiveLoginGeneration = loginGeneration

    local loadSuccess = false -- 本次玩家与宠物存档是否恢复完成
    local runtimeResetStarted = false -- 是否已经开始替换旧运行时宠物状态
    local archivedExitTimeForSettlement = 0 -- 本次读档保留给离线结算的精确退出时间戳，禁止经过Float属性中转
    local archivedLastSettledExitTime = 0 -- 存档中已结算过的退出时间戳，供登录结算幂等判断
    local loadSummary = { PetCount = 0, HasPlayerAttributes = false, EmptyArchive = false } -- 本次读档恢复摘要
    local readContext = nil -- 本次可信读档上下文，用于读档完成后的所有者/代次绑定
    local petTitleEvidence = nil
    local loadedArchiveData = nil -- 供 pcall 外层读档后恢复钩子（如签到7天仓鼠补发）使用
    local success, err = pcall(function() -- 完整读取、清理旧状态与恢复新状态的保护执行结果
        -- 通过玩家Pawn获取玩家UID
        local playerUID = PlayerPawn and UGCGameSystem.GetUIDByPlayerPawn(PlayerPawn) or nil -- 当前存档所属玩家UID
        --[[ output log disabled ]]

        if not playerUID then
            --[[ output log disabled ]]
            playerUID = UGCGameSystem.GetUIDByPlayerController(Controller)
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
        if playerUID then
            --[[ output log disabled ]]
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】错误: Pawn与Controller均无法提供有效UID")
            error("无法获取玩家UID")
        end

        -- 重连同 UID：冻结批次未确认交接前不得读取旧平台档继续恢复。
        local pendingResolved = false -- 上一代冻结批次是否已确认
        local resolvedArchive = nil -- 已确认的同一份平台读回档
        if confirmedArchive ~= nil then
            pendingResolved = true
            resolvedArchive = confirmedArchive
        else
            pendingResolved, resolvedArchive = ControllerExitGame.ResolvePendingExitArchiveForUID(playerUID)
        end
        ugcprint("【PetActorDic+LoadPlayerArchive】数据: 上代退出批次确认结果=" .. tostring(pendingResolved) .. ", HasConfirmedArchive=" .. tostring(resolvedArchive ~= nil))
        if not pendingResolved then
            local pendingBatch = ControllerExitGame.GetPendingExitBatch(playerUID)
            SchedulePendingArchiveRetry(PlayerPawn, Controller, playerUID, sessionToken, loginGeneration, pendingBatch and pendingBatch.BatchId or nil)
            error("PendingExitArchiveUnconfirmed")
        end
        local PlayeData = nil -- 本次恢复使用的独立深副本
        local readCode = nil -- 可信读档结果码
        if resolvedArchive ~= nil then
            PlayeData, readCode, readContext = ControllerExitGame.ReadTrustedPlayerArchive(Controller, "LoginLoad", {
                UID = playerUID,
                SessionToken = sessionToken,
                LoginGeneration = loginGeneration,
                ConfirmedArchive = resolvedArchive,
                ConfirmedBy = "PendingExitArchive",
            })
        else
            PlayeData, readCode, readContext = ControllerExitGame.ReadTrustedPlayerArchive(Controller, "LoginLoad", {
                UID = playerUID,
                SessionToken = sessionToken,
                LoginGeneration = loginGeneration,
            })
        end
        local archivePrintSucceeded = PrintLoginArchiveData(playerUID, PlayeData, Controller) -- 当前登录玩家完整原始存档打印结果
        ugcprint("【PetActorDic+LoadPlayerArchive】关键数据: playerUID=" .. tostring(playerUID) .. ", archivePrintSucceeded=" .. tostring(archivePrintSucceeded) .. ", rawArchiveType=" .. tostring(type(PlayeData)) .. ", ReadCode=" .. tostring(readCode) .. ", ReadSource=" .. tostring(readContext and readContext.Source))
        --[[ output log disabled ]]

        -- 新玩家无存档时仅构造内存默认值，避免读档函数产生额外写档；该分支是未验证引导，不是平台确证新号。
        if readCode == "UnverifiedBootstrap" then
            PlayeData = { PetData = {} }
            loadSummary.EmptyArchive = true
            Controller._ArchiveBootstrapUnverified = true
            ugcprint("【PetActorDic+LoadPlayerArchive】警告: 未知空读按未验证新号兼容引导，保留既有产品流程但不宣称平台已确证新号, Detail=" .. tostring(readContext and readContext.Detail))
        elseif readCode ~= "TrustedArchive" or type(PlayeData) ~= "table" then
            ugcprint("【PetActorDic+LoadPlayerArchive】错误: 存档读取不可信，停止恢复, ReadCode=" .. tostring(readCode) .. ", Detail=" .. tostring(readContext and readContext.Detail))
            error("存档读取不可信: " .. tostring(readCode))
        end

        -- PetData字段缺失属于非空档关键结构损坏，必须阻断；明确 PetData={} 才是合法老档。
        if PlayeData["PetData"] == nil then
            ugcprint("【PetActorDic+LoadPlayerArchive】错误: 非空档缺少PetData关键结构，拒绝恢复")
            error("PetData字段缺失")
        elseif type(PlayeData["PetData"]) == "table" then
            --[[ output log disabled ]]
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】错误: PetData字段不是table, valueType=" .. tostring(type(PlayeData["PetData"])))
            error("PetData字段类型无效: " .. tostring(type(PlayeData["PetData"])))
        end

        -- 从存档中取出宠物数据数组
        local PlayerData = PlayeData["PetData"] -- 本次需要恢复的纯Lua宠物数据数组
        loadedArchiveData = PlayeData
        -- 取证异常仅跳过本轮补齐，绝不阻断恢复。
        if readCode == "TrustedArchive" then
            local captured, evidence = pcall(CapturePetTitleEvidence, PlayeData, readContext)
            if captured then petTitleEvidence = evidence end
        end
        local playerAttributes = PlayeData["PlayerAttributes"] -- 旧版本玩家属性存档表，供兼容恢复使用
        local offlineIncomeData = PlayeData["OfflineIncome"] -- 新版本独立保存的离线收益时间存档表
        if offlineIncomeData ~= nil and type(offlineIncomeData) ~= "table" then
            ugcprint("【PetActorDic+LoadPlayerArchive】错误: OfflineIncome字段不是table, valueType=" .. tostring(type(offlineIncomeData)))
            error("OfflineIncome字段类型无效: " .. tostring(type(offlineIncomeData)))
        elseif type(offlineIncomeData) == "table" then
            --[[ output log disabled ]]
            playerAttributes = type(playerAttributes) == "table" and playerAttributes or {} -- 缺少旧属性表时创建兼容属性表
            local archivedExitTime = tonumber(offlineIncomeData.ExitTime) -- 独立存档中的退出时间戳
            local archivedOfflineIncomeTime = tonumber(offlineIncomeData.OfflineIncomeTime) -- 独立存档中的离线收益时长
            archivedLastSettledExitTime = tonumber(offlineIncomeData.LastSettledExitTime) or 0 -- 独立存档中已结算过的退出时间戳
            if archivedExitTime and archivedExitTime > 0 then
                playerAttributes.ExitTime = archivedExitTime
                --[[ output log disabled ]]
            else
                --[[ output log disabled ]]
            end
            if archivedOfflineIncomeTime and archivedOfflineIncomeTime >= 0 then
                playerAttributes.OfflineIncomeTime = archivedOfflineIncomeTime
                --[[ output log disabled ]]
            else
                --[[ output log disabled ]]
            end
        else
            --[[ output log disabled ]]
        end
        loadSummary.PetCount = #PlayerData
        Controller._LoadedPetDataSnapshot = ControllerExitGame.DeepCopyArchiveValue(PlayerData) -- 本会话原始槽独立副本，供快照按来源映射
        loadSummary.HasPlayerAttributes = type(playerAttributes) == "table"
        archivedExitTimeForSettlement = tonumber(playerAttributes and playerAttributes.ExitTime) or 0
        ugcprint("【PetActorDic+LoadPlayerArchive】关键数据: archivedExitTimeForSettlement=" .. tostring(archivedExitTimeForSettlement) .. ", PlayerPawn=" .. tostring(PlayerPawn) .. ", HasAuthority=" .. tostring(hasAuthority))
        --[[ output log disabled ]]

        if playerAttributes == nil or type(playerAttributes) == "table" then
            --[[ output log disabled ]]
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】错误: PlayerAttributes字段不是table, valueType=" .. tostring(type(playerAttributes)))
            error("PlayerAttributes字段类型无效: " .. tostring(type(playerAttributes)))
        end
        local optionalTableFields = { "ChenHaoShuJu", "CoinShop" } -- 需要在替换运行时状态前验证的可选table字段名
        for _, optionalFieldName in ipairs(optionalTableFields) do -- 遍历可选业务存档字段并验证类型
            local optionalFieldValue = PlayeData[optionalFieldName] -- 当前待验证的可选业务存档字段值
            if optionalFieldValue == nil or type(optionalFieldValue) == "table" then
                --[[ output log disabled ]]
            else
                ugcprint("【PetActorDic+LoadPlayerArchive】错误: 可选字段不是table, fieldName=" .. tostring(optionalFieldName) .. ", valueType=" .. tostring(type(optionalFieldValue)))
                error(tostring(optionalFieldName) .. "字段类型无效: " .. tostring(type(optionalFieldValue)))
            end
        end
        for preflightIndex = 1, #PlayerData do -- 在破坏旧运行时状态前逐条预检宠物存档记录
            local preflightPet = PlayerData[preflightIndex] -- 当前预检的宠物纯Lua存档记录
            local recordIsTable = type(preflightPet) == "table" -- 当前宠物记录是否为table
            local pathIsValid = recordIsTable and type(preflightPet.Path) == "string" and preflightPet.Path ~= "" -- 当前宠物资源路径是否有效
            local locationIsValid = recordIsTable and type(preflightPet.Location) == "table" -- 当前宠物生成位置是否有效
            --[[ output log disabled ]]
            if recordIsTable and pathIsValid and locationIsValid then
                --[[ output log disabled ]]
            else
                ugcprint("【PetActorDic+LoadPlayerArchive】错误: 宠物存档记录预检失败, preflightIndex=" .. tostring(preflightIndex))
                error("宠物存档记录无效, PetIndex=" .. tostring(preflightIndex))
            end
        end

        -- 已完成远端存档读取与结构校验后，再替换旧运行时对象，避免读取失败先破坏现有宠物。
        runtimeResetStarted = true
        Controller._PetArchiveReady = false -- 读档期间宠物是半初始化状态，先关闭属性写入与排行榜上报门禁
        local runtimeResetSucceeded = ResetRuntimePetState(Controller) -- 旧宠物Actor、监听和数组的统一清理结果
        if runtimeResetSucceeded then
            --[[ output log disabled ]]
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】错误: 旧运行时宠物状态清理不完整，停止读档")
            error("旧运行时宠物状态清理失败")
        end

        -- 恢复（2）期顶层存档状态至 Controller._Phase2State（确保宠物恢复时四维上限与魅力等能读取到图鉴/圣殿数据）
        Phase2ArchiveHelper.RestoreIntoController(Controller, PlayeData)

        -- 遍历宠物数据数组，生成每个宠物Actor
        for i = 1, #PlayerData do
            --[[ output log disabled ]]

            local Pet = PlayerData[i]
            --[[ output log disabled ]]



            local spawnRotation = Pet.Rotation or { X = 0, Y = 0, Z = 0 }
            local spawnScale = Pet.Scale or { X = 1.0, Y = 1.0, Z = 1.0 }

            local Actor = Controller:SpawnPet(Pet.Path, Pet.Location, spawnRotation, spawnScale)
            --[[ output log disabled ]]
            if not Actor then
                ugcprint("【PetActorDic+LoadPlayerArchive】错误: 宠物Actor生成返回空值，停止本次读档以避免访问空Actor，PetIndex=" .. tostring(i) .. ", PetPath=" .. tostring(Pet.Path))
                error("宠物Actor生成失败，PetIndex=" .. tostring(i) .. ", PetPath=" .. tostring(Pet.Path))
            else
                --[[ output log disabled ]]
            end
            Actor.Name = Pet.Name or "" -- 宠物 Actor 的权威显示名称，供网络复制到旁观客户端。
            Actor.PetPath = Pet.Path or "" -- 宠物来源蓝图路径，供服务端等级成长时识别魅力规则
            local resolvedPetKey = (type(Pet.PetKey) == "string" and Pet.PetKey ~= "") and Pet.PetKey or nil
            if not resolvedPetKey then
                local cfgByPath = PetMasterConfig.ResolvePetConfig(Pet.Path, nil, Pet.UI3D)
                if cfgByPath and type(cfgByPath.PetKey) == "string" and cfgByPath.PetKey ~= "" then
                    resolvedPetKey = cfgByPath.PetKey
                end
            end
            if resolvedPetKey then
                Actor.PetKey = resolvedPetKey
            end
            Actor.PlayerController = Controller
            -- 先清同名旧实例缓存，再从本行恢复，登录结算前重建词条池。
            PetPersist.Clear(Actor)
            local restoredLevel = math.max(1, math.floor(tonumber(Pet.Level) or 1)) -- 从存档恢复的宠物等级（0/负数/非数字一律按 1 级处理，避免 0 级宠物把战力算成「纯魅力」）
            -- 四维恢复前先统一实体及仓库记录，真实缩小保留至正常复原。
            local restoredReducing = PetProgressionCalc.ResolveReducing(Pet.Level, Pet.Size, Pet.Reducing)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "Level", restoredLevel)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "Size", Pet.Size or 1)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "Reducing", restoredReducing)
            if restoredReducing ~= (tonumber(Pet.Reducing) or 0) then
                ugcprint("【PetActorDic+恢复体型】纠正缩小标记 Level=" .. restoredLevel .. " Size=" .. tostring(Pet.Size))
            end
            local restoredStarLevel = math.max(0, math.min(5, math.floor(tonumber(Pet.StarLevel) or 0)))
            -- 此处 Pet 与新建 Actor 的来源槽 i 一一对应；不通过运行时数组位置猜身份。
            if not PetPersist.BindFromArchiveRow(Pet, Actor) then error("pet_extra_bind_failed:" .. tostring(i)) end
            require("Script.Common.Utils.PetEntrySystem").RegisterPool(Actor)
            local restoredRebirthLevel = PetPersist.ReadRebirth(Pet)
            Phase2ArchiveHelper.SetPetRuntimeMeta(Controller, Actor, {
                PetKey = resolvedPetKey,
                StarLevel = restoredStarLevel,
                RebirthLevel = restoredRebirthLevel,
                IsFavorite = Pet.IsFavorite == true, -- 旧档默认未设为心爱，按本次恢复的宠物实例登记。
                Path = Pet.Path or "",
                Behavior = Pet.Behavior or 1,
            })
            local talentAttrSource = type(playerAttributes) == "table" and playerAttributes or PlayerPawn
            local tierStatusMaxMap = PetProgressionCalc.GetPetStatusMax(Controller, {
                Path = Pet.Path or "",
                PetKey = resolvedPetKey,
                Level = restoredLevel,
                StarLevel = restoredStarLevel,
                RebirthLevel = restoredRebirthLevel,
            }, talentAttrSource)
            --[[ output log disabled ]]

            -- 从存档数据恢复宠物所有属性值
            local petMaxAttributeMap = { -- 玩家四项宠物上限属性到宠物当前状态属性的映射表
                PetHealthMaxAdd = "HP",
                PetHungerMaxAdd = "Hunger",
                PetMoodMaxAdd = "Mood",
                PetCleanMaxAdd = "Cleanliness",
            }
            local restoredPetCurrentValues = {} -- 当前宠物四项属性经过数值校验和上限裁剪后的恢复值
            for maxAttributeName, currentAttributeName in pairs(petMaxAttributeMap) do -- 遍历需要从玩家同步给宠物的上限属性
                local ownerMaxValue = playerAttributes and tonumber(playerAttributes[maxAttributeName]) or nil -- 玩家存档中的宠物属性上限
                if ownerMaxValue ~= nil then
                    --[[ output log disabled ]]
                elseif PlayerPawn then
                    ownerMaxValue = tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, maxAttributeName)) or 100
                    --[[ output log disabled ]]
                else
                    ownerMaxValue = 100
                    --[[ output log disabled ]]
                end
                if ownerMaxValue <= 0 then
                    --[[ output log disabled ]]
                    ownerMaxValue = 100
                else
                    --[[ output log disabled ]]
                end
                ownerMaxValue = math.max(ownerMaxValue, tierStatusMaxMap[currentAttributeName] or 100)
                local savedCurrentValue = tonumber(Pet[currentAttributeName]) -- 存档中宠物当前属性的数值化结果
                if savedCurrentValue == nil then
                    savedCurrentValue = math.min(100, ownerMaxValue)
                    --[[ output log disabled ]]
                else
                    --[[ output log disabled ]]
                end
                local restoredCurrentValue = math.max(0, math.min(savedCurrentValue, ownerMaxValue)) -- 恢复时将当前值限制在0到对应上限之间
                if restoredCurrentValue ~= savedCurrentValue then
                    --[[ output log disabled ]]
                else
                    --[[ output log disabled ]]
                end
                UGCAttributeSystem.SetGameAttributeValue(Actor, maxAttributeName, ownerMaxValue)
                local currentBeforeStatusChange = tonumber(UGCAttributeSystem.GetGameAttributeValue(Actor, currentAttributeName)) or 0 -- 存档恢复前的宠物当前状态值
                local statusChangeOk, statusChangeResult = pcall(function()
                    if not Actor.StatusChange then
                        ugcprint("【PetActorDic+LoadPlayerArchive】错误: Actor缺少StatusChange，拒绝直接写入四项宠物属性, CurrentAttribute=" .. tostring(currentAttributeName))
                        error("Actor.StatusChange不存在")
                    end
                    return Actor:StatusChange(restoredCurrentValue - currentBeforeStatusChange, currentAttributeName)
                end)
                if not statusChangeOk or statusChangeResult == false then
                    ugcprint("【PetActorDic+LoadPlayerArchive】错误: 通过StatusChange恢复宠物当前属性失败, CurrentAttribute=" .. tostring(currentAttributeName) .. ", Error=" .. tostring(statusChangeResult))
                else
                    --[[ output log disabled ]]
                end
                restoredPetCurrentValues[currentAttributeName] = restoredCurrentValue
                --[[ output log disabled ]]
            end
            local restoredExpMax = ResolveRestoredExpMax(restoredLevel, Pet.EXPMax) -- 100级及以上按新曲线重算阈值，等级与剩余经验保持原值
            local savedCharm = tonumber(Pet.CharmValue) or 0 -- 存档中已有的宠物魅力值
            local minimumCharm = PetCharmConfig.GetMinimumCharm(Pet.Path, restoredLevel, resolvedPetKey) -- 当前等级按新规则应达到的最低魅力
            local restoredCharm = math.max(savedCharm, minimumCharm) -- 保留额外魅力，并将旧宠物补足到新规则最低值
            UGCAttributeSystem.SetGameAttributeValue(Actor, "Experience", Pet.Experience or 0)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "EXPMax", restoredExpMax)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "Canwork", Pet.Canwork or 1)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "Behavior", Pet.Behavior or 1)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "WorkCount", Pet.WorkCount or 0)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "WorkPerfectCard", Pet.WorkPerfectTime or 0)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "CharmValue", restoredCharm)
            --[[ output log disabled ]]
            Actor.NewWorkAreaId = Pet.NewWorkAreaId
            UGCAttributeSystem.SetGameAttributeValue(Actor, "BaseWorkGold", Pet.BaseWorkGold or 10)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "BaseWorkExp", Pet.BaseWorkExp or 10)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "IsSupremeArea", Pet.IsSupremeArea or 0)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "WorkingLevel", Pet.WorkingLevel or 1)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "GoldRate", Pet.GoldRate or 1.0)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "ExpRate", Pet.ExpRate or 1.0)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "NameCount", Pet.NameCount or 0)

            --[[ output log disabled ]]






















            -- 完美打工卡Buff恢复
            local WorkPerfectCard = UGCAttributeSystem.GetGameAttributeValue(Actor, "WorkPerfectCard")
            --[[ output log disabled ]]
            local TimeStamp = TimeUtils.GetCurrentTimeSec()
            local BuffPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/Buffs/PWc.PWc_C')
            local BuffClass = UGCObjectUtility.LoadClass(BuffPath)
            if WorkPerfectCard and WorkPerfectCard > TimeStamp then
                UGCPersistEffectSystem.AddBuffByClass(Actor, BuffClass)
                --[[ output log disabled ]]
            end

            -- 将宠物Actor写入仓库数据（携带有效Actor引用，用于WarehouseData网络复制到客户端）
            local texturePath = nil -- 当前宠物用于仓库与后续存档的统一纹理路径
            if type(Pet.TexturePath) == "string" and Pet.TexturePath ~= "" then
                texturePath = Pet.TexturePath
                --[[ output log disabled ]]
            elseif type(Pet.Texture) == "string" and Pet.Texture ~= "" then
                texturePath = Pet.Texture
                --[[ output log disabled ]]
            else
                --[[ output log disabled ]]
            end
            -- 优先使用存档中保存的UI3D，旧存档无此字段时从宠物池表或 PetMasterConfig 查找
            local ui3dName = Pet.UI3D
            if not ui3dName or ui3dName == "" then
                ui3dName = GetModelNameByPetPath(Pet.Path)
                if not ui3dName or ui3dName == "" then
                    local cfgForModel = PetMasterConfig.ResolvePetConfig(Pet.Path, resolvedPetKey)
                    if cfgForModel then
                        ui3dName = cfgForModel.ModelName or cfgForModel.ProxyModelName
                    end
                end
            end
            local warehouseEntry = { PetActor = Actor, Name = Pet.Name, UI3D = ui3dName }
            if texturePath then
                warehouseEntry.TexturePath = texturePath
            end
            Controller.WarehouseData:Add(warehouseEntry)
            --[[ output log disabled ]]


            -- 【修复】构建带PetActor的完整数据结构存入PetDataStrct，避免存档时PetActor=nil
            local PetItem = {
                Location = Pet.Location,
                Path = Pet.Path or "",
                Name = Pet.Name or "",
                TexturePath = texturePath,
                PetActor = Actor,
                Hunger = restoredPetCurrentValues.Hunger or 100,
                Cleanliness = restoredPetCurrentValues.Cleanliness or 100,
                Mood = restoredPetCurrentValues.Mood or 100,
                HP = restoredPetCurrentValues.HP or 100,
                Level = restoredLevel,
                Experience = Pet.Experience or 0,
                Size = Pet.Size or 1,
                Reducing = restoredReducing,
                EXPMax = restoredExpMax,
                Canwork = Pet.Canwork or 1,
                Behavior = Pet.Behavior or 1,
                WorkCount = Pet.WorkCount or 0,
                WorkPerfectTime = Pet.WorkPerfectTime or 0,
                CharmValue = restoredCharm,
                NewWorkAreaId = Pet.NewWorkAreaId,
                BaseWorkGold = Pet.BaseWorkGold or 10,
                BaseWorkExp = Pet.BaseWorkExp or 10,
                IsSupremeArea = Pet.IsSupremeArea or 0,
                WorkingLevel = Pet.WorkingLevel or 1,
                GoldRate = Pet.GoldRate or 1.0,
                ExpRate = Pet.ExpRate or 1.0,
                NameCount = Pet.NameCount or 0,
                UI3D = ui3dName,
                StarLevel = restoredStarLevel,
                RebirthLevel = restoredRebirthLevel,
                PetKey = resolvedPetKey,
            }
            Controller.PetDataStrct:Add(PetItem)
            -- 读档原始 Level/Experience 先进入唯一权威表，再让 Actor 属性只作投影；
            -- 不调用 ExpLevelUp(...,0)，也不从经验倒算等级。原始槽 i 明确登记到权威条目。
            local runtimeSlot = #Controller.PetDataStrct -- 本次 Add 后的实际运行时槽位
            ExpLevelUp.RegisterProgress(Controller, PetItem, Actor, restoredLevel, Pet.Experience or 0, restoredExpMax, runtimeSlot, i)
            --[[ output log disabled ]]


            -- 将宠物Actor添加到控制器的PetDataArr（宠物Actor追踪列表）
            if Controller.PetDataArr then
                Controller.PetDataArr:Add(Actor)
                --[[ output log disabled ]]
            else
                ugcprint("【PetActorDic+LoadPlayerArchive】警告: Controller.PetDataArr为空，跳过Actor追踪")
            end
        end

        -- 洗练差额是账号记账字段，不属于 Pawn 属性。旧档和新角色默认 0。
        PlayerExitGame.SetCachedPlayerAttribute(playerUID, "EntryGoldResidual",
            tonumber(playerAttributes and playerAttributes.EntryGoldResidual) or 0)
        -- 从存档中恢复玩家Pawn属性：严格按 PlayerExitGame 统一名单遍历，避免硬编码漏字段
        if playerAttributes and PlayerPawn then
            --[[ output log disabled ]]
            local playerAttributeNames = PlayerExitGame.PlayerAttributeNames or {} -- 与存档一致的玩家属性名单
            local restoredPlayerAttributeValues = {} -- 本轮按统一规则恢复后的玩家属性值，供日志汇总
            local restoreAttrCount = 0 -- 成功写入属性系统的字段数量

            -- 先处理跨天逻辑所需的 ExitTime / 每日计数，再统一写入属性系统
            local exitTime = tonumber(playerAttributes.ExitTime) or 0 -- 存档中的退出时间戳
            local lastActiveDay = math.floor(exitTime / 86400) -- 上次活跃 UTC 天数
            local currentDay = TimeUtils.GetCurrentDay() -- 当前 UTC 天数
            local daylityWorkCount = tonumber(playerAttributes.DaylityWorkCount) or 0 -- 每日打工计数恢复值
            local daylityPerfectWorkCount = tonumber(playerAttributes.DaylityPerfectWorkCount) or 0 -- 每日完美打工计数恢复值
            if currentDay > lastActiveDay then
                --[[ output log disabled ]]

                daylityWorkCount = 0
                daylityPerfectWorkCount = 0
            else
                --[[ output log disabled ]]

            end

            for attributeIndex, attrName in ipairs(playerAttributeNames) do
                local attributeDefaultValue = PlayerExitGame.GetPlayerAttributeDefaultValue(attrName) -- 当前属性业务默认值
                local restoredValue = nil -- 本字段最终写回 Pawn 的数值
                if attrName == "DaylityWorkCount" then
                    restoredValue = daylityWorkCount
                    --[[ output log disabled ]]
                elseif attrName == "DaylityPerfectWorkCount" then
                    restoredValue = daylityPerfectWorkCount
                    --[[ output log disabled ]]
                else
                    local savedValue = tonumber(playerAttributes[attrName]) -- 存档字段数值化结果
                    if savedValue == nil then
                        restoredValue = attributeDefaultValue
                        --[[ output log disabled ]]
                    elseif attributeDefaultValue > 0 and savedValue <= 0 then
                        -- 允许合法 0 值的属性（如剩余助力次数 BoostNum）用尽后 0 是有效读数，不能用默认值刷新。
                        if PlayerExitGame.IsZeroValueAllowed(attrName) and savedValue == 0 then
                            restoredValue = 0
                        else
                            restoredValue = attributeDefaultValue
                        end
                        --[[ output log disabled ]]
                    else
                        restoredValue = savedValue
                        --[[ output log disabled ]]
                    end
                end

                local setOk, setError = pcall(function() -- 当前玩家属性写回结果与错误信息
                    UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, attrName, restoredValue)
                end)
                if setOk then
                    restoreAttrCount = restoreAttrCount + 1
                    restoredPlayerAttributeValues[attrName] = restoredValue
                    --[[ output log disabled ]]
                else
                    ugcprint("【PetActorDic+LoadPlayerArchive】错误: 玩家属性写回失败, attrName=" .. tostring(attrName) .. ", value=" .. tostring(restoredValue) .. ", Error=" .. tostring(setError))
                end
            end

            --[[ output log disabled ]]


















        else
            --[[ output log disabled ]]
        end

        -- 【项3】跨局背包物品恢复：按存档 PlayerBackpack 差量补发缺失物品（失败只记日志，不影响读档主流程）
        local BackpackArchiveHelper = require("Script.Common.Utils.BackpackArchiveHelper") -- 背包跨局持久化模块
        local backpackRestoreOk, backpackRestoredCount = BackpackArchiveHelper.RestoreBackpackFromArchive(PlayerPawn, Controller, PlayeData)
        loadSummary.BackpackRestored = backpackRestoreOk == true
        loadSummary.BackpackRestoredCount = tonumber(backpackRestoredCount) or 0

        -- 从存档中恢复永久称号解锁数据；排行榜资格必须按当前榜单实时计算，禁止从存档恢复。
        local chenHaoData = PlayeData["ChenHaoShuJu"]
        if chenHaoData and Controller and Controller.ChenHaoShuJu then
            --[[ output log disabled ]]

            for k, v in pairs(chenHaoData) do
                local isDynamicRankTitle = k == "PaiHangBan" -- 当前字段是否为动态排行榜称号资格
                if isDynamicRankTitle then
                    Controller.ChenHaoShuJu.PaiHangBan = false
                    ugcprint("【PetActorDic+LoadPlayerData】分支: 跳过存档中的排行榜称号资格, SavedValue=" .. tostring(v) .. ", CurrentValue=false")
                elseif k == "YueKa" then
                    local restoreOk, restoreError = pcall(function() -- 永久称号字段恢复结果与错误信息
                        Controller.ChenHaoShuJu[k] = v
                    end)
                    if not restoreOk then
                        ugcprint("【PetActorDic+LoadPlayerData】错误: 恢复称号字段失败, Key=" .. tostring(k) .. ", Value=" .. tostring(v) .. ", Error=" .. tostring(restoreError))
                    end
                elseif v == true then
                    -- 图鉴/二期预留称号键只恢复到 _Phase2State.PetDexUnlocked.titles，避免写入 UE UScriptStruct 报错
                    local p2State = Phase2ArchiveHelper.GetControllerState(Controller)
                    if p2State and p2State.PetDexUnlocked then
                        p2State.PetDexUnlocked.titles = p2State.PetDexUnlocked.titles or {}
                        p2State.PetDexUnlocked.titles[tostring(k)] = true
                    end
                end
            end
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]

        end

        local coinShopData = PlayeData["CoinShop"]
        if coinShopData and Controller and Controller.CoinShop then
            Controller.CoinShop.CWJJB = coinShopData.CWJJB or 0
            Controller.CoinShop.CWQLK = coinShopData.CWQLK or 0
            Controller.CoinShop.DJJYK = coinShopData.DJJYK or 0
            Controller._petEggPurchaseFlags = Controller.CoinShop.DJJYK
            --[[ output log disabled ]]

            UnrealNetwork.CallUnrealRPC(Controller, Controller, "FWDRPC_Call", "ClientSyncPetEggPurchaseFlags", Controller.CoinShop.DJJYK)
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]

        end

        local oasisPetPurchaseFlags = tonumber(PlayeData["OasisPetPurchaseFlags"]) or 0 -- 存档中的青龙、白虎和九尾狐购买标记位
        if Controller then
            Controller._oasisPetPurchaseFlags = oasisPetPurchaseFlags
            UnrealNetwork.CallUnrealRPC(Controller, Controller, "FWDRPC_Call", "ClientSyncOasisPetPurchaseFlags", oasisPetPurchaseFlags)
            --[[ output log disabled ]]
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】错误: Controller为空，无法恢复绿洲币宠物售罄状态")
        end

        -- 从存档中恢复 FirstAdoptPet（首次领养标记）
        local firstAdoptPetData = PlayeData["FirstAdoptPet"]
        if firstAdoptPetData ~= nil and Controller then
            Controller.FirstAdoptPet = firstAdoptPetData
            --[[ output log disabled ]]
        else
            -- 存档中无 FirstAdoptPet 字段时，默认设为 true（新玩家首次登录）
            if Controller then
                Controller.FirstAdoptPet = true
                --[[ output log disabled ]]
            end
        end

        -- 教程奖励只认显式新状态；旧档没有该键时保持 nil，不按 FirstAdoptPet 推断资格。
        local tutorialRewardState = NewPlayerTutorialRewardState.Normalize(PlayeData["NewPlayerTutorialState"])
        if Controller then
            if tutorialRewardState then
                NewPlayerTutorialRewardState.SetControllerState(Controller, tutorialRewardState)
                Controller.FirstAdoptPet = false -- 已领养状态存在时不再重复弹首次领养
                ugcprint("【PetActorDic+LoadPlayerArchive】数据: 教程奖励状态已恢复, Stage=" .. tostring(tutorialRewardState.Stage) .. ", Pet=" .. tostring(tutorialRewardState.PetStatus) .. ", Gold=" .. tostring(tutorialRewardState.GoldStatus))
            else
                Controller._NewPlayerTutorialRewardState = nil
                --[[ output log disabled ]]
            end
        end

        if Controller then
            Controller._PetArchiveReady = true -- 宠物属性已全部恢复，解除门禁，允许写属性与上报排行榜
            -- 宠物读档完成、属性门禁放开后再补发：SpawnPet 内部会触发 RefreshTotalCharmValue，
            -- 放在门禁之前会被拦下，导致补回的宠物不计入战力与魅力。
            local oasisRecoveryOk, oasisRecoveryResult = pcall(function() -- 绿洲币宠物补发执行结果与错误信息
                return RecoverMissingOasisPets(Controller, Controller._oasisPetPurchaseFlags)
            end)
            if oasisRecoveryOk then
                --[[ output log disabled ]]
            else
                ugcprint("【PetActorDic+LoadPlayerArchive】错误: 绿洲币宠物补发异常, Error=" .. tostring(oasisRecoveryResult))
            end
        end
        if Controller.RegisterPetAttributeChangedListeners then
            --[[ output log disabled ]]
            local registerListenersOk, registerListenersError = pcall(function() -- 恢复后宠物属性监听注册结果与错误信息
                Controller:RegisterPetAttributeChangedListeners()
            end)
            if registerListenersOk then
                --[[ output log disabled ]]
            else
                ugcprint("【PetActorDic+LoadPlayerArchive】错误: 恢复后宠物属性监听注册失败, Error=" .. tostring(registerListenersError))
                error("恢复后宠物属性监听注册失败: " .. tostring(registerListenersError))
            end
        else
            --[[ output log disabled ]]
        end
        if Controller.RefreshTotalCharmValue then
            --[[ output log disabled ]]
            Controller:RefreshTotalCharmValue()
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
        if Controller.RefreshAllPetWorkRates then
            pcall(function()
                Controller:RefreshAllPetWorkRates()
            end)
        end

        loadSuccess = true
        --[[ output log disabled ]]
    end)

    if not success then
        ugcprint("【PetActorDic+LoadPlayerArchive】错误: " .. tostring(err))
        if runtimeResetStarted then
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: 运行时替换已开始，清理本次失败后产生的残留宠物")
            local cleanupAfterFailure = ResetRuntimePetState(Controller) -- 读档中途失败后的残留运行时宠物清理结果
            ugcprint("【PetActorDic+LoadPlayerArchive】数据: cleanupAfterFailure=" .. tostring(cleanupAfterFailure))
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: 读取或校验阶段失败，未修改原运行时宠物状态")
        end
    else
        --[[ output log disabled ]]
    end

    --[[ output log disabled ]]
    if Controller then
        Controller._PlayerArchiveLoaded = loadSuccess -- 将本轮读档完成结果提供给登录离线结算使用
        Controller._PlayerArchiveTrusted = loadSuccess and readContext ~= nil and readContext.Verified == true -- 只有可信来源读档成功才置trusted
        Controller._PlayerArchiveTrustedToken = loadSuccess and readContext and readContext.SessionToken or nil -- trusted绑定的session token
        Controller._PlayerArchiveTrustedUID = loadSuccess and readContext and readContext.UID or nil -- trusted绑定的UID
        if loadSuccess then
            Controller._LoadedArchiveWasEmpty = (loadSummary.EmptyArchive == true or (readContext ~= nil and readContext.NonEmpty ~= true)) -- 本局读档是否来自未知空引导
        else
            Controller._LoadedArchiveWasEmpty = nil
        end
        if not loadSuccess then
            -- 恢复失败必须关闭就绪门禁并清掉可能来自损坏档的运行时快照；不得让15秒兜底强开。
            Controller._PetArchiveReady = false
            Controller._LoadedPetDataSnapshot = nil
            Controller._ArchiveBootstrapUnverified = false
        end
        Controller._LoadedArchiveExitTime = loadSuccess and archivedExitTimeForSettlement > 0 and archivedExitTimeForSettlement or nil -- 重试流程使用的精确退出时间戳缓存
            Controller._LoadedArchiveLastSettledExitTime = archivedLastSettledExitTime -- 已结算过的退出时间戳缓存，供离线结算幂等判断
        ugcprint("【PetActorDic+LoadPlayerArchive】关键数据: loadSuccess=" .. tostring(loadSuccess) .. ", trusted=" .. tostring(Controller._PlayerArchiveTrusted) .. ", bootstrapUnverified=" .. tostring(Controller._ArchiveBootstrapUnverified) .. ", cachedPreciseExitTime=" .. tostring(Controller._LoadedArchiveExitTime) .. ", Controller=" .. tostring(Controller) .. ", HasAuthority=" .. tostring(hasAuthority))
        -- 签到奖励1036→宠物：只在本轮完整读档成功、可信/缓存字段写回之后发放，避免先发宠再被失败分支清掉。
        -- 转换异常只报告，不影响已完成的读档结果。
        if loadSuccess then
            -- 先完成老档既有宠物的图鉴回填，避免后续补发签到 1036 / 第 7 天仓鼠时 SpawnPet 触发 RecordPetProgress -> TaskCenterServer.RecordEvent
            -- 抢先初始化当天 TaskProgressV2 并锁死首次登录 Server.Backfill，导致老宠图鉴积分与等级漏计入 guide7d。
            local dexBackfillOk, dexBackfillErr = pcall(function()
                local PetDexService = require("Script.Common.Service.PetDexService")
                PetDexService.BackfillFromController(Controller, PlayerPawn)
            end)
            if not dexBackfillOk then
                ugcprint("【PetActorDic+LoadPlayerArchive】错误: 图鉴老档前置回填异常, Error=" .. tostring(dexBackfillErr))
            end
            local item1036FlushOk, item1036FlushError = pcall(function()
                require("Script.gamemode.VirtualItem1036ToPet"):FlushPending(Controller)
            end)
            if not item1036FlushOk then
                ugcprint("【PetActorDic+LoadPlayerArchive】错误: 发放签到1036宠物异常, Error=" .. tostring(item1036FlushError))
            end
            if PlayerPawn then
                local hamsterRecoveryOk, hamsterGranted, hamsterReason = pcall(function()
                    return require("Script.gamemode.VirtualItem1036ToPet"):RecoverMissingSignInHamsterPet(Controller, loadedArchiveData)
                end)
                if not hamsterRecoveryOk then
                    ugcprint("【PetActorDic+LoadPlayerArchive】错误: 签到第7天仓鼠自动补发异常, Error=" .. tostring(hamsterGranted))
                elseif hamsterGranted then
                    ugcprint("【PetActorDic+LoadPlayerArchive】关键数据: 签到第7天仓鼠自动补发完成, Reason=" .. tostring(hamsterReason))
                end
            end
            -- （2）期宠物图鉴：在全部宠物恢复与补发完成后刷新「混沌至尊录」光环与客户端快照（老宠已于前置步骤回填）
            local dexOk, dexErr = pcall(function()
                local PetDexService = require("Script.Common.Service.PetDexService")
                PetDexService.RefreshChaosSupremeAura(Controller)
                PetDexService.SyncToClient(Controller)
                -- 若本次回填首次点亮了增加四维上限的羁绊（如牧场初遇 +10），同步刷新名下宠物四维上限
                if Controller.PetDataArr then
                    for idx = 1, #Controller.PetDataArr do
                        local petActor = Controller.PetDataArr[idx]
                        if petActor then
                            PetProgressionCalc.SyncPetStatusMaxAttributes(Controller, petActor, PlayerPawn)
                        end
                    end
                end
            end)
            if not dexOk then
                ugcprint("【PetActorDic+LoadPlayerArchive】错误: 图鉴老档回填与同步异常, Error=" .. tostring(dexErr))
            end
            -- 任务登录必须在可信读档的 UID/会话令牌就绪且图鉴回填完成后登记，确保首次登录即可同步 dexLevel/dexPoints。
            if Controller._PlayerArchiveTrusted then
                pcall(function() require("Script.Common.Utils.TaskCenterServer").Current(Controller) end)
            end
            -- （2）期神宠圣殿与星魂：核对挂起账本、按需启动永恒保姆 5 秒巡检并同步星环与状态快照
            local templeLoadOk, templeLoadErr = pcall(function()
                local PetTempleService = require("Script.Common.PetTempleService")
                PetTempleService.OnPlayerArchiveLoaded(Controller)
            end)
            if not templeLoadOk then
                ugcprint("【PetActorDic+LoadPlayerArchive】错误: 圣殿/星魂读档初始化异常, Error=" .. tostring(templeLoadErr))
            end
            -- 在老档图鉴回填、圣殿初始化全部完成后统一下发客户端（2）期快照，确保老玩家首包即同步最新状态
            pcall(function()
                local PetWheelService = require("Script.Common.PetWheelService")
                local payload = PetWheelService.BuildClientSyncPayload(Controller)
                UnrealNetwork.CallUnrealRPC(Controller, Controller, "FWDRPC_Call", "ClientSyncPhase2State", payload)
            end)
        end
        --[[ output log disabled ]]
        if loadSuccess and PlayerPawn then
            local ControllerExitGame = require("Script.gamemode.ControllerExitGame") -- 统一操作门禁与未决操作查询
            local loginUID = UGCGameSystem.GetUIDByPlayerController(Controller) -- 登录奖励续接绑定的 UID
            local rewardsStage = tonumber(Controller._LoginRewardsStage) or 1 -- 登录奖励续接游标：1离线 2月卡 3补偿 4教程 5完成
            -- 阶段1：离线收益。只有 Execute 返回 true 且不存在未完成操作才推进；
            -- 未确认/投影失败时保持阶段1，月卡/补偿/教程都不抢先执行，避免确认前副作用。
            if rewardsStage <= 1 then
                local PlayerLogin = require("Script.gamemode.PlayerLogin") -- 读档完成后负责执行离线收益结算的模块
                local settleOk, settleResultOrError = pcall(function()
                    return PlayerLogin.Execute({ Player = PlayerPawn, IsArchiveReady = true, PreciseExitTime = archivedExitTimeForSettlement })
                end)
                local settleDone = settleOk and settleResultOrError == true
                local operationPending = ControllerExitGame.HasUnresolvedArchiveOperation(loginUID)
                if settleDone and not operationPending then
                    Controller._LoginRewardsStage = 2
                    rewardsStage = 2
                end
                ugcprint("【PetActorDic+LoadPlayerArchive】数据: 离线结算阶段, Ok=" .. tostring(settleOk) .. ", Result=" .. tostring(settleResultOrError) .. ", OperationPending=" .. tostring(operationPending) .. ", Stage=" .. tostring(Controller._LoginRewardsStage))
            end
            -- 阶段2：月卡/季卡每日检测。Execute 明确 false 时停留本阶段等待下次登录重试；nil/true 视为完成。
            if rewardsStage == 2 then
                local cardCheckOk, cardCheckResult = pcall(function()
                    local PlayerGetMSCard = require("Script.gamemode.PlayerGetMSCard") -- 月卡/季卡每日检测模块
                    local cardPlayerKey = UGCGameSystem.GetPlayerKeyByPlayerController(Controller) -- 当前玩家PlayerKey
                    if not cardPlayerKey then
                        return false
                    end
                    PlayerGetMSCard.PlayerKey = cardPlayerKey
                    local cardResult = PlayerGetMSCard:Execute("ArchiveReady")
                    return cardResult ~= false
                end)
                if cardCheckOk and cardCheckResult == true then
                    Controller._LoginRewardsStage = 3
                    rewardsStage = 3
                end
                ugcprint("【PetActorDic+LoadPlayerArchive】数据: 月卡每日检测阶段, Ok=" .. tostring(cardCheckOk) .. ", Result=" .. tostring(cardCheckResult) .. ", Stage=" .. tostring(Controller._LoginRewardsStage))
            end
            -- 阶段3：一次性补偿。配置关闭返回 false 属于正常终态，不阻塞教程；异常保留本阶段。
            if rewardsStage == 3 then
                local compensationOk, compensationResult = pcall(function()
                    local PlayerCompensation = require("Script.gamemode.PlayerCompensation") -- 玩家补偿模块
                    return PlayerCompensation.TryRun(PlayerPawn, Controller, "ArchiveReady")
                end)
                if compensationOk then
                    Controller._LoginRewardsStage = 4
                    rewardsStage = 4
                end
                ugcprint("【PetActorDic+LoadPlayerArchive】数据: 补偿阶段, Ok=" .. tostring(compensationOk) .. ", Result=" .. tostring(compensationResult) .. ", Stage=" .. tostring(Controller._LoginRewardsStage))
            end
            -- 阶段4：教程恢复。只有前面阶段完成才执行；恢复模块内部再次核对读档/退出/未解冻结快照。
            if rewardsStage == 4 and Controller._TutorialRecoveryExecuted ~= true then
                Controller._TutorialRecoveryExecuted = true -- 教程恢复只执行一次，重试读档不重复结算
                local tutorialRecoveryOk, tutorialRecoveryResult, tutorialRecoveryReason = pcall(function()
                    return NewPlayerTutorialRewardState.RecoverOnLogin(Controller)
                end)
                if tutorialRecoveryOk then
                    Controller._LoginRewardsStage = 5
                    Controller._LoginRewardsExecuted = true -- 全部阶段完成，兼容旧字段
                end
                ugcprint("【PetActorDic+LoadPlayerArchive】数据: 教程奖励登录恢复, Ok=" .. tostring(tutorialRecoveryOk) .. ", Handled=" .. tostring(tutorialRecoveryResult) .. ", Reason=" .. tostring(tutorialRecoveryReason) .. ", Stage=" .. tostring(Controller._LoginRewardsStage))
            end
        elseif loadSuccess and PlayerPawn == nil then
            ugcprint("【PetActorDic+LoadPlayerArchive】错误: 读档成功但PlayerPawn为空，无法补触发离线收益结算")
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: 读档失败，不补触发离线收益结算")
        end
    else
        --[[ output log disabled ]]
    end
    if loadSuccess and PlayerPawn and petTitleEvidence and Controller._LoginRewardsStage == 5 then
        local checked, completed = pcall(BackfillPetTitles, Controller, readContext, petTitleEvidence)
        if not checked or not completed then
            ugcprint("【PetActorDic】宠物称号补齐暂未确认，保留至下次可信登录")
        end
    end
    if loadSuccess then
        --[[ output log disabled ]]
    else
        ugcprint("【PetActorDic+LoadPlayerArchive】=== [读取玩家与宠物存档]完毕：失败 ===")
    end
    return loadSuccess, loadSummary
    else
        if Controller then
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
        --[[ output log disabled ]]
        return false, "非服务端或控制器无效"
    end
end

--- 玩家登录时执行，根据存档中的宠物数据数组生成对应的宠物Actor并存入仓库
--- 此函数由蓝图Action触发，调用静态读档函数
--- @param ... any 可变参数
--- @return boolean 执行成功返回true
function PetActorDic:Execute(...)
    --[[ output log disabled ]]
    local PlayerPawn = self.Player -- 蓝图Action面板传入的玩家Pawn
    local Controller = PlayerPawn and UGCGameSystem.GetPlayerControllerByPlayerPawn(PlayerPawn) or nil -- 当前玩家Pawn对应的控制器
    --[[ output log disabled ]]
    if PlayerPawn and Controller then
        --[[ output log disabled ]]
    elseif PlayerPawn then
        ugcprint("【PetActorDic+Execute】分支: Pawn有效但Controller为空，统一读档函数将返回失败")
    else
        ugcprint("【PetActorDic+Execute】分支: Pawn为空，统一读档函数将返回失败")
    end
    local loadResult, loadSummary = PetActorDic.LoadPlayerArchive(PlayerPawn, Controller) -- 登录读档结果与恢复摘要
    --[[ output log disabled ]]
    ugcprint("【PetActorDic+Execute】=== [处理玩家登录读档]完毕：" .. (loadResult and "成功" or "失败") .. " ===")
    return loadResult
end

return PetActorDic
