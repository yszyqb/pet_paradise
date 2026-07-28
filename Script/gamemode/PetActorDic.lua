local PetActorDic = {
    Player = {}
}

local TimeUtils = require("Script.Common.Utils.TimeUtils")
local PetCharmConfig = require("Script.Common.Utils.PetCharmConfig") -- 统一宠物魅力基础值、等级成长与旧存档迁移规则模块
local PlayerExitGame = require("Script.gamemode.PlayerExitGame") -- 玩家属性统一名单与默认值来源，保证读档字段与存档一致

-- 宠物池表名列表（用于读档时查找UI3D/ModelName）
local PET_POOL_TABLES = {
    "DJCWD", "ZJCWD", "GJCWD",
    "QLCWD", "BHCWD", "HLCWD", "CSCWD",
}

-- 模块级缓存：PetPath → ModelName
local _petPathToModelName = nil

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
    ugcprint("【PetActorDic】PetPath→ModelName缓存已构建, 共" .. tostring(#_petPathToModelName) .. "条")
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
    ugcprint("【PetActorDic+ClearRuntimePetArray】=== 开始[清空运行时宠物数组] ===")
    local resolvedArrayName = tostring(arrayName or "UnknownArray") -- 当前待清空数组的日志名称
    local clearSucceeded = true -- 当前数组是否完整清空
    local countOk, beforeCount = pcall(function() -- 清空前数组数量读取结果与数量
        return arrayValue and #arrayValue or 0
    end)
    ugcprint("【PetActorDic+ClearRuntimePetArray】数据: arrayName=" .. resolvedArrayName .. ", arrayValue=" .. tostring(arrayValue) .. ", countOk=" .. tostring(countOk) .. ", beforeCount=" .. tostring(beforeCount))
    if not arrayValue then
        ugcprint("【PetActorDic+ClearRuntimePetArray】分支: 数组为空，无需清理")
        ugcprint("【PetActorDic+ClearRuntimePetArray】=== [清空运行时宠物数组]完毕：成功 ===")
        return true
    else
        ugcprint("【PetActorDic+ClearRuntimePetArray】分支: 数组有效，开始逐项移除")
    end

    while #arrayValue > 0 do
        local removeOk, removeError = pcall(function() -- 当前首项移除结果与错误信息
            if arrayValue.RemoveAt then
                ugcprint("【PetActorDic+ClearRuntimePetArray】分支: 使用ULuaArrayHelper.RemoveAt移除首项, arrayName=" .. resolvedArrayName)
                arrayValue:RemoveAt(1)
            else
                ugcprint("【PetActorDic+ClearRuntimePetArray】分支: 使用table.remove移除首项, arrayName=" .. resolvedArrayName)
                table.remove(arrayValue, 1)
            end
        end)
        if removeOk then
            ugcprint("【PetActorDic+ClearRuntimePetArray】分支: 首项移除成功, arrayName=" .. resolvedArrayName .. ", remainingCount=" .. tostring(#arrayValue))
        else
            clearSucceeded = false
            ugcprint("【PetActorDic+ClearRuntimePetArray】错误: 首项移除失败, arrayName=" .. resolvedArrayName .. ", Error=" .. tostring(removeError))
            break
        end
    end

    ugcprint("【PetActorDic+ClearRuntimePetArray】数据: arrayName=" .. resolvedArrayName .. ", afterCount=" .. tostring(#arrayValue))
    ugcprint("【PetActorDic+ClearRuntimePetArray】=== [清空运行时宠物数组]完毕：" .. (clearSucceeded and "成功" or "失败") .. " ===")
    return clearSucceeded
end

--- 清理当前控制器的旧宠物Actor、监听和三个运行时数组，模拟新一轮登录前的空运行时环境。
--- @param Controller PlayerController 玩家控制器
--- @return boolean 是否清理成功
local function ResetRuntimePetState(Controller)
    ugcprint("【PetActorDic+ResetRuntimePetState】=== 开始[重置运行时宠物状态] ===")
    local resetSucceeded = true -- 本次运行时宠物状态是否完整重置
    local uniquePetActors = {} -- 按Actor字符串键去重的旧宠物Actor表
    local uniquePetActorCount = 0 -- 收集到的唯一旧宠物Actor数量
    ugcprint("【PetActorDic+ResetRuntimePetState】数据: Controller=" .. tostring(Controller) .. ", PetDataArr=" .. tostring(Controller and Controller.PetDataArr) .. ", PetDataStrct=" .. tostring(Controller and Controller.PetDataStrct) .. ", WarehouseData=" .. tostring(Controller and Controller.WarehouseData))
    if Controller then
        ugcprint("【PetActorDic+ResetRuntimePetState】分支: Controller有效，开始收集旧宠物Actor")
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
        ugcprint("【PetActorDic+ResetRuntimePetState.CollectPetActor】=== 开始[收集旧宠物Actor] ===")
        local actorKey = petActor and tostring(petActor) or nil -- 当前旧宠物Actor的去重键
        ugcprint("【PetActorDic+ResetRuntimePetState.CollectPetActor】数据: petActor=" .. tostring(petActor) .. ", sourceName=" .. tostring(sourceName) .. ", sourceIndex=" .. tostring(sourceIndex) .. ", actorKey=" .. tostring(actorKey))
        if actorKey and not uniquePetActors[actorKey] then
            uniquePetActors[actorKey] = petActor
            uniquePetActorCount = uniquePetActorCount + 1
            ugcprint("【PetActorDic+ResetRuntimePetState.CollectPetActor】分支: 新Actor已加入去重表")
        elseif actorKey then
            ugcprint("【PetActorDic+ResetRuntimePetState.CollectPetActor】分支: Actor已收集，跳过重复项")
        else
            ugcprint("【PetActorDic+ResetRuntimePetState.CollectPetActor】分支: Actor为空，跳过收集")
        end
        ugcprint("【PetActorDic+ResetRuntimePetState.CollectPetActor】=== [收集旧宠物Actor]完毕：成功 ===")
    end

    if Controller.PetDataArr then
        ugcprint("【PetActorDic+ResetRuntimePetState】分支: 从PetDataArr收集旧宠物Actor")
        for petIndex = 1, #Controller.PetDataArr do -- 遍历Actor追踪数组中的旧宠物
            CollectPetActor(Controller.PetDataArr[petIndex], "PetDataArr", petIndex)
        end
    else
        ugcprint("【PetActorDic+ResetRuntimePetState】分支: PetDataArr为空，无Actor可收集")
    end
    if Controller.WarehouseData then
        ugcprint("【PetActorDic+ResetRuntimePetState】分支: 从WarehouseData收集旧宠物Actor")
        for warehouseIndex = 1, #Controller.WarehouseData do -- 遍历仓库数组中的旧宠物引用
            local warehouseItem = Controller.WarehouseData[warehouseIndex] -- 当前仓库宠物记录
            CollectPetActor(warehouseItem and warehouseItem.PetActor or nil, "WarehouseData", warehouseIndex)
        end
    else
        ugcprint("【PetActorDic+ResetRuntimePetState】分支: WarehouseData为空，无Actor可收集")
    end
    if Controller.PetDataStrct then
        ugcprint("【PetActorDic+ResetRuntimePetState】分支: 从PetDataStrct收集旧宠物Actor")
        for structIndex = 1, #Controller.PetDataStrct do -- 遍历宠物存档结构数组中的旧宠物引用
            local structItem = Controller.PetDataStrct[structIndex] -- 当前宠物存档结构记录
            CollectPetActor(structItem and structItem.PetActor or nil, "PetDataStrct", structIndex)
        end
    else
        ugcprint("【PetActorDic+ResetRuntimePetState】分支: PetDataStrct为空，无Actor可收集")
    end
    ugcprint("【PetActorDic+ResetRuntimePetState】数据: uniquePetActorCount=" .. tostring(uniquePetActorCount))

    if Controller.RemovePetAttributeChangedListeners then
        ugcprint("【PetActorDic+ResetRuntimePetState】分支: 开始注销旧宠物属性监听")
        local removeListenersOk, removeListenersError = pcall(function() -- 旧宠物属性监听注销结果与错误信息
            Controller:RemovePetAttributeChangedListeners()
        end)
        if removeListenersOk then
            ugcprint("【PetActorDic+ResetRuntimePetState】分支: 旧宠物属性监听注销成功")
        else
            resetSucceeded = false
            ugcprint("【PetActorDic+ResetRuntimePetState】错误: 旧宠物属性监听注销失败, Error=" .. tostring(removeListenersError))
        end
    else
        ugcprint("【PetActorDic+ResetRuntimePetState】分支: Controller无宠物监听注销函数，跳过")
    end

    local petDataArrCleared = ClearRuntimePetArray(Controller.PetDataArr, "PetDataArr") -- Actor追踪数组清理结果
    local petDataStructCleared = ClearRuntimePetArray(Controller.PetDataStrct, "PetDataStrct") -- 宠物存档结构数组清理结果
    local warehouseDataCleared = ClearRuntimePetArray(Controller.WarehouseData, "WarehouseData") -- 宠物仓库数组清理结果
    if petDataArrCleared and petDataStructCleared and warehouseDataCleared then
        ugcprint("【PetActorDic+ResetRuntimePetState】分支: 三个运行时宠物数组均已清空")
    else
        resetSucceeded = false
        ugcprint("【PetActorDic+ResetRuntimePetState】错误: 存在运行时宠物数组清理失败")
    end

    for actorKey, petActor in pairs(uniquePetActors) do -- 遍历并销毁去重后的旧宠物Actor
        local destroyOk, destroyError = pcall(function() -- 当前旧宠物Actor销毁结果与错误信息
            UGCActorComponentUtility.DestroyActor(petActor)
        end)
        if destroyOk then
            ugcprint("【PetActorDic+ResetRuntimePetState】分支: 旧宠物Actor销毁成功, actorKey=" .. tostring(actorKey))
        else
            resetSucceeded = false
            ugcprint("【PetActorDic+ResetRuntimePetState】错误: 旧宠物Actor销毁失败, actorKey=" .. tostring(actorKey) .. ", Error=" .. tostring(destroyError))
        end
    end
    ugcprint("【PetActorDic+ResetRuntimePetState】=== [重置运行时宠物状态]完毕：" .. (resetSucceeded and "成功" or "失败") .. " ===")
    return resetSucceeded
end

--- 核心读档函数：根据存档数据恢复宠物Actor和玩家Pawn属性
--- 此函数为静态函数，可在Action蓝图和GM指令中复用
--- @param PlayerPawn Actor 玩家Pawn
--- @param Controller PlayerController 玩家控制器
--- @return boolean 执行成功返回true
--- @return table|string 读档恢复摘要或失败原因
function PetActorDic.LoadPlayerArchive(PlayerPawn, Controller)
    ugcprint("【PetActorDic+LoadPlayerArchive】=== 开始[读取玩家与宠物存档] ===")
    local hasAuthority = Controller and Controller:HasAuthority() or false -- 当前控制器是否为服务端权威实例
    ugcprint("【PetActorDic+LoadPlayerArchive】数据: PlayerPawn=" .. tostring(PlayerPawn) .. ", Controller=" .. tostring(Controller) .. ", HasAuthority=" .. tostring(hasAuthority))

    -- GetPlayerArchiveData 仅在服务器端生效
    if Controller and Controller:HasAuthority() then
        ugcprint("【PetActorDic+LoadPlayerArchive】分支: 权限校验通过，当前为服务端")

    local loadSuccess = false -- 本次玩家与宠物存档是否恢复完成
    local runtimeResetStarted = false -- 是否已经开始替换旧运行时宠物状态
    local loadSummary = { PetCount = 0, HasPlayerAttributes = false, EmptyArchive = false } -- 本次读档恢复摘要
    local success, err = pcall(function() -- 完整读取、清理旧状态与恢复新状态的保护执行结果
        -- 通过玩家Pawn获取玩家UID
        local playerUID = PlayerPawn and UGCGameSystem.GetUIDByPlayerPawn(PlayerPawn) or nil -- 当前存档所属玩家UID
        ugcprint("【PetActorDic+LoadPlayerArchive】获取玩家UID成功, playerUID=" .. tostring(playerUID))

        if not playerUID then
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: 无法通过Pawn获取UID，改用Controller获取")
            playerUID = UGCGameSystem.GetUIDByPlayerController(Controller)
            ugcprint("【PetActorDic+LoadPlayerArchive】通过Controller获取UID, playerUID=" .. tostring(playerUID))
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: 已通过Pawn获取有效UID")
        end
        if playerUID then
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: 玩家UID有效，开始读取存档")
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】错误: Pawn与Controller均无法提供有效UID")
            error("无法获取玩家UID")
        end

        local PlayeData = UGCPlayerStateSystem.GetPlayerArchiveData(playerUID) -- 服务端读取到的完整玩家存档表
        ugcprint("【PetActorDic+LoadPlayerArchive】读取存档数据, PlayeData=" .. tostring(PlayeData))

        -- 新玩家无存档时仅构造内存默认值，避免读档函数产生额外写档。
        if PlayeData == nil then
            PlayeData = { PetData = {} }
            loadSummary.EmptyArchive = true
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: 玩家无历史存档，使用新玩家空存档运行时结构")
        elseif type(PlayeData) == "table" then
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: 玩家历史存档类型有效")
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】错误: 存档返回值不是table, valueType=" .. tostring(type(PlayeData)))
            error("玩家存档类型无效: " .. tostring(type(PlayeData)))
        end

        -- PetData字段缺失时按旧存档迁移为空数组，只修改本次内存副本。
        if PlayeData["PetData"] == nil then
            PlayeData["PetData"] = {}
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: 旧存档缺少PetData，本次迁移为空宠物数组")
        elseif type(PlayeData["PetData"]) == "table" then
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: PetData字段类型有效")
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】错误: PetData字段不是table, valueType=" .. tostring(type(PlayeData["PetData"])))
            error("PetData字段类型无效: " .. tostring(type(PlayeData["PetData"])))
        end

        -- 从存档中取出宠物数据数组
        local PlayerData = PlayeData["PetData"] -- 本次需要恢复的纯Lua宠物数据数组
        local playerAttributes = PlayeData["PlayerAttributes"] -- 旧版本玩家属性存档表，供兼容恢复使用
        local offlineIncomeData = PlayeData["OfflineIncome"] -- 新版本独立保存的离线收益时间存档表
        if offlineIncomeData ~= nil and type(offlineIncomeData) ~= "table" then
            ugcprint("【PetActorDic+LoadPlayerArchive】错误: OfflineIncome字段不是table, valueType=" .. tostring(type(offlineIncomeData)))
            error("OfflineIncome字段类型无效: " .. tostring(type(offlineIncomeData)))
        elseif type(offlineIncomeData) == "table" then
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: OfflineIncome字段类型有效，开始覆盖兼容时间字段")
            playerAttributes = type(playerAttributes) == "table" and playerAttributes or {} -- 缺少旧属性表时创建兼容属性表
            local archivedExitTime = tonumber(offlineIncomeData.ExitTime) -- 独立存档中的退出时间戳
            local archivedOfflineIncomeTime = tonumber(offlineIncomeData.OfflineIncomeTime) -- 独立存档中的离线收益时长
            if archivedExitTime and archivedExitTime > 0 then
                playerAttributes.ExitTime = archivedExitTime
                ugcprint("【PetActorDic+LoadPlayerArchive】分支: 使用OfflineIncome.ExitTime恢复玩家退出时间, ExitTime=" .. tostring(archivedExitTime))
            else
                ugcprint("【PetActorDic+LoadPlayerArchive】分支: OfflineIncome.ExitTime无有效正数，保留PlayerAttributes旧值, RawValue=" .. tostring(offlineIncomeData.ExitTime))
            end
            if archivedOfflineIncomeTime and archivedOfflineIncomeTime >= 0 then
                playerAttributes.OfflineIncomeTime = archivedOfflineIncomeTime
                ugcprint("【PetActorDic+LoadPlayerArchive】分支: 使用OfflineIncome.OfflineIncomeTime恢复离线收益时长, OfflineIncomeTime=" .. tostring(archivedOfflineIncomeTime))
            else
                ugcprint("【PetActorDic+LoadPlayerArchive】分支: OfflineIncome.OfflineIncomeTime无有效非负数，保留PlayerAttributes旧值, RawValue=" .. tostring(offlineIncomeData.OfflineIncomeTime))
            end
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: 未找到OfflineIncome，继续兼容PlayerAttributes旧存档")
        end
        loadSummary.PetCount = #PlayerData
        loadSummary.HasPlayerAttributes = type(playerAttributes) == "table"
        ugcprint("【PetActorDic+LoadPlayerArchive】存档中宠物数量=" .. tostring(#PlayerData))

        if playerAttributes == nil or type(playerAttributes) == "table" then
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: PlayerAttributes为空或table，结构预检通过")
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】错误: PlayerAttributes字段不是table, valueType=" .. tostring(type(playerAttributes)))
            error("PlayerAttributes字段类型无效: " .. tostring(type(playerAttributes)))
        end
        local optionalTableFields = { "ChenHaoShuJu", "CoinShop" } -- 需要在替换运行时状态前验证的可选table字段名
        for _, optionalFieldName in ipairs(optionalTableFields) do -- 遍历可选业务存档字段并验证类型
            local optionalFieldValue = PlayeData[optionalFieldName] -- 当前待验证的可选业务存档字段值
            if optionalFieldValue == nil or type(optionalFieldValue) == "table" then
                ugcprint("【PetActorDic+LoadPlayerArchive】分支: 可选字段为空或table，结构预检通过, fieldName=" .. tostring(optionalFieldName))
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
            ugcprint("【PetActorDic+LoadPlayerArchive】数据: preflightIndex=" .. tostring(preflightIndex) .. ", recordIsTable=" .. tostring(recordIsTable) .. ", pathIsValid=" .. tostring(pathIsValid) .. ", locationIsValid=" .. tostring(locationIsValid) .. ", Path=" .. tostring(recordIsTable and preflightPet.Path or nil))
            if recordIsTable and pathIsValid and locationIsValid then
                ugcprint("【PetActorDic+LoadPlayerArchive】分支: 宠物存档记录预检通过, preflightIndex=" .. tostring(preflightIndex))
            else
                ugcprint("【PetActorDic+LoadPlayerArchive】错误: 宠物存档记录预检失败, preflightIndex=" .. tostring(preflightIndex))
                error("宠物存档记录无效, PetIndex=" .. tostring(preflightIndex))
            end
        end

        -- 已完成远端存档读取与结构校验后，再替换旧运行时对象，避免读取失败先破坏现有宠物。
        runtimeResetStarted = true
        local runtimeResetSucceeded = ResetRuntimePetState(Controller) -- 旧宠物Actor、监听和数组的统一清理结果
        ugcprint("【PetActorDic+LoadPlayerArchive】数据: runtimeResetSucceeded=" .. tostring(runtimeResetSucceeded))
        if runtimeResetSucceeded then
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: 旧运行时宠物状态清理成功，开始按存档恢复")
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】错误: 旧运行时宠物状态清理不完整，停止读档")
            error("旧运行时宠物状态清理失败")
        end

        -- 遍历宠物数据数组，生成每个宠物Actor
        for i = 1, #PlayerData do
            ugcprint("【PetActorDic+LoadPlayerArchive】开始处理第" .. tostring(i) .. "个宠物")

            local Pet = PlayerData[i]
            ugcprint("【PetActorDic+LoadPlayerArchive】宠物数据: Path=" .. tostring(Pet.Path) ..
                ", Name=" .. tostring(Pet.Name) ..
                ", Location=" .. tostring(Pet.Location))

            local spawnRotation = Pet.Rotation or { X = 0, Y = 0, Z = 0 }
            local spawnScale = Pet.Scale or { X = 1.0, Y = 1.0, Z = 1.0 }

            local Actor = Controller:SpawnPet(Pet.Path, Pet.Location, spawnRotation, spawnScale)
            ugcprint("【PetActorDic+LoadPlayerArchive】宠物Actor生成成功, Actor=" .. tostring(Actor))
            if not Actor then
                ugcprint("【PetActorDic+LoadPlayerArchive】错误: 宠物Actor生成返回空值，停止本次读档以避免访问空Actor，PetIndex=" .. tostring(i) .. ", PetPath=" .. tostring(Pet.Path))
                error("宠物Actor生成失败，PetIndex=" .. tostring(i) .. ", PetPath=" .. tostring(Pet.Path))
            else
                ugcprint("【PetActorDic+LoadPlayerArchive】分支: 宠物Actor有效，继续恢复宠物属性")
            end
            Actor.Name = Pet.Name or "" -- 宠物 Actor 的权威显示名称，供网络复制到旁观客户端。
            Actor.PetPath = Pet.Path or "" -- 宠物来源蓝图路径，供服务端等级成长时识别魅力规则
            ugcprint("【PetActorDic+LoadPlayerArchive】数据: Actor.Name=" .. tostring(Actor.Name))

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
                    ugcprint("【PetActorDic+LoadPlayerArchive】分支: 从玩家存档读取宠物上限, MaxAttribute=" .. tostring(maxAttributeName))
                elseif PlayerPawn then
                    ownerMaxValue = tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, maxAttributeName)) or 100
                    ugcprint("【PetActorDic+LoadPlayerArchive】分支: 存档缺少宠物上限，从有效Pawn读取, MaxAttribute=" .. tostring(maxAttributeName))
                else
                    ownerMaxValue = 100
                    ugcprint("【PetActorDic+LoadPlayerArchive】分支: 存档与Pawn均无法提供宠物上限，使用100, MaxAttribute=" .. tostring(maxAttributeName))
                end
                if ownerMaxValue <= 0 then
                    ugcprint("【PetActorDic+LoadPlayerArchive】分支: 宠物上限存档无效，迁移为100，MaxAttribute=" .. tostring(maxAttributeName) .. ", oldValue=" .. tostring(ownerMaxValue))
                    ownerMaxValue = 100
                else
                    ugcprint("【PetActorDic+LoadPlayerArchive】分支: 宠物上限存档有效，MaxAttribute=" .. tostring(maxAttributeName) .. ", value=" .. tostring(ownerMaxValue))
                end
                local savedCurrentValue = tonumber(Pet[currentAttributeName]) -- 存档中宠物当前属性的数值化结果
                if savedCurrentValue == nil then
                    savedCurrentValue = math.min(100, ownerMaxValue)
                    ugcprint("【PetActorDic+LoadPlayerArchive】分支: 宠物当前属性缺失或非数字，迁移默认值，CurrentAttribute=" .. tostring(currentAttributeName) .. ", DefaultValue=" .. tostring(savedCurrentValue) .. ", RawValue=" .. tostring(Pet[currentAttributeName]))
                else
                    ugcprint("【PetActorDic+LoadPlayerArchive】分支: 宠物当前属性存档有效，CurrentAttribute=" .. tostring(currentAttributeName) .. ", SavedValue=" .. tostring(savedCurrentValue))
                end
                local restoredCurrentValue = math.max(0, math.min(savedCurrentValue, ownerMaxValue)) -- 恢复时将当前值限制在0到对应上限之间
                if restoredCurrentValue ~= savedCurrentValue then
                    ugcprint("【PetActorDic+LoadPlayerArchive】分支: 宠物当前属性超出合法范围，执行裁剪，CurrentAttribute=" .. tostring(currentAttributeName) .. ", Before=" .. tostring(savedCurrentValue) .. ", After=" .. tostring(restoredCurrentValue) .. ", MaxValue=" .. tostring(ownerMaxValue))
                else
                    ugcprint("【PetActorDic+LoadPlayerArchive】分支: 宠物当前属性范围合法，保持存档值，CurrentAttribute=" .. tostring(currentAttributeName) .. ", Value=" .. tostring(restoredCurrentValue))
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
                    ugcprint("【PetActorDic+LoadPlayerArchive】分支: 已通过StatusChange恢复宠物当前属性, CurrentAttribute=" .. tostring(currentAttributeName) .. ", Result=" .. tostring(statusChangeResult))
                end
                restoredPetCurrentValues[currentAttributeName] = restoredCurrentValue
                ugcprint("【PetActorDic+LoadPlayerArchive】数据: PetPath=" .. tostring(Pet.Path) .. ", MaxAttribute=" .. tostring(maxAttributeName) .. ", CurrentAttribute=" .. tostring(currentAttributeName) .. ", SyncedMaxValue=" .. tostring(ownerMaxValue) .. ", RestoredCurrentValue=" .. tostring(restoredCurrentValue))
            end
            local restoredLevel = Pet.Level or 1 -- 从存档恢复的宠物等级
            local savedCharm = Pet.CharmValue or 0 -- 存档中已有的宠物魅力值
            local minimumCharm = PetCharmConfig.GetMinimumCharm(Pet.Path, restoredLevel) -- 当前等级按新规则应达到的最低魅力
            local restoredCharm = math.max(savedCharm, minimumCharm) -- 保留额外魅力，并将旧宠物补足到新规则最低值
            UGCAttributeSystem.SetGameAttributeValue(Actor, "Level", restoredLevel)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "Experience", Pet.Experience or 0)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "Size", Pet.Size or 1)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "Reducing", Pet.Reducing or 0)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "EXPMax", Pet.EXPMax or 100)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "Canwork", Pet.Canwork or 1)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "Behavior", Pet.Behavior or 1)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "WorkCount", Pet.WorkCount or 0)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "WorkPerfectCard", Pet.WorkPerfectTime or 0)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "CharmValue", restoredCharm)
            ugcprint("【PetActorDic+LoadPlayerArchive】数据: PetPath=" .. tostring(Pet.Path) .. ", restoredLevel=" .. tostring(restoredLevel) .. ", savedCharm=" .. tostring(savedCharm) .. ", minimumCharm=" .. tostring(minimumCharm) .. ", restoredCharm=" .. tostring(restoredCharm))
            UGCAttributeSystem.SetGameAttributeValue(Actor, "BaseWorkGold", Pet.BaseWorkGold or 10)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "BaseWorkExp", Pet.BaseWorkExp or 10)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "IsSupremeArea", Pet.IsSupremeArea or 0)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "WorkingLevel", Pet.WorkingLevel or 1)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "GoldRate", Pet.GoldRate or 1.0)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "ExpRate", Pet.ExpRate or 1.0)
            UGCAttributeSystem.SetGameAttributeValue(Actor, "NameCount", Pet.NameCount or 0)

            ugcprint("【PetActorDic+LoadPlayerArchive】宠物属性: Path=" .. tostring(Pet.Path) ..
                ", Hunger=" .. tostring(restoredPetCurrentValues.Hunger) ..
                ", Cleanliness=" .. tostring(restoredPetCurrentValues.Cleanliness) ..
                ", Mood=" .. tostring(restoredPetCurrentValues.Mood) ..
                ", HP=" .. tostring(restoredPetCurrentValues.HP) ..
                ", Level=" .. tostring(Pet.Level) ..
                ", Experience=" .. tostring(Pet.Experience) ..
                ", Size=" .. tostring(Pet.Size) ..
                ", Reducing=" .. tostring(Pet.Reducing) ..
                ", EXPMax=" .. tostring(Pet.EXPMax) ..
                ", Canwork=" .. tostring(Pet.Canwork) ..
                ", Behavior=" .. tostring(Pet.Behavior) ..
                ", WorkCount=" .. tostring(Pet.WorkCount or 0) ..
                ", WorkPerfectCard=" .. tostring(Pet.WorkPerfectTime) ..
                ", CharmValue=" .. tostring(Pet.CharmValue) ..
                ", BaseWorkGold=" .. tostring(Pet.BaseWorkGold or 10) ..
                ", BaseWorkExp=" .. tostring(Pet.BaseWorkExp or 10) ..
                ", IsSupremeArea=" .. tostring(Pet.IsSupremeArea or 0) ..
                ", WorkingLevel=" .. tostring(Pet.WorkingLevel or 1) ..
                ", NameCount=" .. tostring(Pet.NameCount or 0) ..
                ", TexturePath=" .. tostring(Pet.TexturePath or Pet.Texture) ..
                ", Name=" .. tostring(Pet.Name))

            -- 完美打工卡Buff恢复
            local WorkPerfectCard = UGCAttributeSystem.GetGameAttributeValue(Actor, "WorkPerfectCard")
            ugcprint("【PetActorDic+LoadPlayerArchive】宠物完美打工时间=" .. tostring(WorkPerfectCard))
            local TimeStamp = TimeUtils.GetCurrentTimeSec()
            local BuffPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/Buffs/PWc.PWc_C')
            local BuffClass = UGCObjectUtility.LoadClass(BuffPath)
            if WorkPerfectCard and WorkPerfectCard > TimeStamp then
                UGCPersistEffectSystem.AddBuffByClass(Actor, BuffClass)
                ugcprint("【PetActorDic+LoadPlayerArchive】添加完美打工卡buff" .. tostring(BuffClass))
            end

            -- 将宠物Actor写入仓库数据（携带有效Actor引用，用于WarehouseData网络复制到客户端）
            local texturePath = nil -- 当前宠物用于仓库与后续存档的统一纹理路径
            if type(Pet.TexturePath) == "string" and Pet.TexturePath ~= "" then
                texturePath = Pet.TexturePath
                ugcprint("【PetActorDic+LoadPlayerArchive】分支: 使用标准TexturePath字段恢复宠物纹理")
            elseif type(Pet.Texture) == "string" and Pet.Texture ~= "" then
                texturePath = Pet.Texture
                ugcprint("【PetActorDic+LoadPlayerArchive】分支: 旧存档仅有Texture字段，兼容迁移宠物纹理")
            else
                ugcprint("【PetActorDic+LoadPlayerArchive】分支: 存档无有效宠物纹理路径，保持为空")
            end
            -- 优先使用存档中保存的UI3D，旧存档无此字段时从宠物池表查找
            local ui3dName = Pet.UI3D
            if not ui3dName or ui3dName == "" then
                ui3dName = GetModelNameByPetPath(Pet.Path)
            end
            local warehouseEntry = { PetActor = Actor, Name = Pet.Name, UI3D = ui3dName }
            if texturePath then
                warehouseEntry.TexturePath = texturePath
            end
            Controller.WarehouseData:Add(warehouseEntry)
            ugcprint("【PetActorDic+LoadPlayerArchive】第" .. tostring(i) .. "个宠物已存入仓库, TexturePath=" .. tostring(texturePath) ..
                ", UI3D=" .. tostring(ui3dName))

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
                Level = Pet.Level or 1,
                Experience = Pet.Experience or 0,
                Size = Pet.Size or 1,
                Reducing = Pet.Reducing or 0,
                EXPMax = Pet.EXPMax or 100,
                Canwork = Pet.Canwork or 1,
                Behavior = Pet.Behavior or 1,
                WorkCount = Pet.WorkCount or 0,
                WorkPerfectTime = Pet.WorkPerfectTime or 0,
                CharmValue = restoredCharm,
                BaseWorkGold = Pet.BaseWorkGold or 10,
                BaseWorkExp = Pet.BaseWorkExp or 10,
                IsSupremeArea = Pet.IsSupremeArea or 0,
                WorkingLevel = Pet.WorkingLevel or 1,
                GoldRate = Pet.GoldRate or 1.0,
                ExpRate = Pet.ExpRate or 1.0,
                NameCount = Pet.NameCount or 0,
                UI3D = ui3dName,
            }
            Controller.PetDataStrct:Add(PetItem)
            ugcprint("【PetActorDic+LoadPlayerArchive】宠物数据已回写至Controller.PetDataStrct（含PetActor）, 当前总数=" .. tostring(#Controller.PetDataStrct) ..
                ", CharmValue=" .. tostring(PetItem.CharmValue) .. ", WorkCount=" .. tostring(PetItem.WorkCount) .. ", BaseWorkGold=" .. tostring(PetItem.BaseWorkGold) .. ", BaseWorkExp=" .. tostring(PetItem.BaseWorkExp) .. ", IsSupremeArea=" .. tostring(PetItem.IsSupremeArea) .. ", WorkingLevel=" .. tostring(PetItem.WorkingLevel) .. ", UI3D=" .. tostring(PetItem.UI3D))

            -- 将宠物Actor添加到控制器的PetDataArr（宠物Actor追踪列表）
            if Controller.PetDataArr then
                Controller.PetDataArr:Add(Actor)
                ugcprint("【PetActorDic+LoadPlayerArchive】宠物Actor已添加至PetDataArr")
            else
                ugcprint("【PetActorDic+LoadPlayerArchive】警告: Controller.PetDataArr为空，跳过Actor追踪")
            end
        end

        -- 从存档中恢复玩家Pawn属性：严格按 PlayerExitGame 统一名单遍历，避免硬编码漏字段
        if playerAttributes and PlayerPawn then
            ugcprint("【PetActorDic+LoadPlayerArchive】开始恢复玩家Pawn属性")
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
                ugcprint(string.format("【PetActorDic+LoadPlayerArchive】跨天检测: currentDay(%s) > lastActiveDay(%s)，重置每日打工计数",
                    tostring(currentDay), tostring(lastActiveDay)))
                daylityWorkCount = 0
                daylityPerfectWorkCount = 0
            else
                ugcprint(string.format("【PetActorDic+LoadPlayerArchive】同天登录: currentDay(%s) <= lastActiveDay(%s)，保留每日计数",
                    tostring(currentDay), tostring(lastActiveDay)))
            end

            for attributeIndex, attrName in ipairs(playerAttributeNames) do
                local attributeDefaultValue = PlayerExitGame.GetPlayerAttributeDefaultValue(attrName) -- 当前属性业务默认值
                local restoredValue = nil -- 本字段最终写回 Pawn 的数值
                if attrName == "DaylityWorkCount" then
                    restoredValue = daylityWorkCount
                    ugcprint("【PetActorDic+LoadPlayerArchive】分支: DaylityWorkCount使用跨天处理后的值, value=" .. tostring(restoredValue) .. ", attributeIndex=" .. tostring(attributeIndex))
                elseif attrName == "DaylityPerfectWorkCount" then
                    restoredValue = daylityPerfectWorkCount
                    ugcprint("【PetActorDic+LoadPlayerArchive】分支: DaylityPerfectWorkCount使用跨天处理后的值, value=" .. tostring(restoredValue) .. ", attributeIndex=" .. tostring(attributeIndex))
                else
                    local savedValue = tonumber(playerAttributes[attrName]) -- 存档字段数值化结果
                    if savedValue == nil then
                        restoredValue = attributeDefaultValue
                        ugcprint("【PetActorDic+LoadPlayerArchive】分支: 存档缺少或无法解析属性，使用业务默认值, attrName=" .. tostring(attrName) .. ", defaultValue=" .. tostring(attributeDefaultValue) .. ", raw=" .. tostring(playerAttributes[attrName]))
                    elseif attributeDefaultValue > 0 and savedValue <= 0 then
                        restoredValue = attributeDefaultValue
                        ugcprint("【PetActorDic+LoadPlayerArchive】分支: 存档属性无效，迁移业务默认值, attrName=" .. tostring(attrName) .. ", oldValue=" .. tostring(savedValue) .. ", defaultValue=" .. tostring(attributeDefaultValue))
                    else
                        restoredValue = savedValue
                        ugcprint("【PetActorDic+LoadPlayerArchive】分支: 存档属性有效，按存档恢复, attrName=" .. tostring(attrName) .. ", value=" .. tostring(restoredValue))
                    end
                end

                local setOk, setError = pcall(function() -- 当前玩家属性写回结果与错误信息
                    UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, attrName, restoredValue)
                end)
                if setOk then
                    restoreAttrCount = restoreAttrCount + 1
                    restoredPlayerAttributeValues[attrName] = restoredValue
                    ugcprint("【PetActorDic+LoadPlayerArchive】分支: 玩家属性写回成功, attrName=" .. tostring(attrName) .. ", value=" .. tostring(restoredValue))
                else
                    ugcprint("【PetActorDic+LoadPlayerArchive】错误: 玩家属性写回失败, attrName=" .. tostring(attrName) .. ", value=" .. tostring(restoredValue) .. ", Error=" .. tostring(setError))
                end
            end

            ugcprint("【PetActorDic+LoadPlayerArchive】玩家Pawn属性恢复完成: restoreAttrCount=" .. tostring(restoreAttrCount) ..
                ", Gold=" .. tostring(restoredPlayerAttributeValues.Gold) ..
                ", WorkMaxCount=" .. tostring(restoredPlayerAttributeValues.WorkMaxCount) ..
                ", ExitTime=" .. tostring(restoredPlayerAttributeValues.ExitTime) ..
                ", OfflineIncomeTime=" .. tostring(restoredPlayerAttributeValues.OfflineIncomeTime) ..
                ", PermanentTrustPrivilege=" .. tostring(restoredPlayerAttributeValues.PermanentTrustPrivilege) ..
                ", PetWorkTimeReduceTotal=" .. tostring(restoredPlayerAttributeValues.PetWorkTimeReduceTotal) ..
                ", PetSizeAddRate=" .. tostring(restoredPlayerAttributeValues.PetSizeAddRate) ..
                ", PetWorkIncomeRateAdd=" .. tostring(restoredPlayerAttributeValues.PetWorkIncomeRateAdd) ..
                ", PetHealthMaxAdd=" .. tostring(restoredPlayerAttributeValues.PetHealthMaxAdd) ..
                ", PetHungerMaxAdd=" .. tostring(restoredPlayerAttributeValues.PetHungerMaxAdd) ..
                ", PetMoodMaxAdd=" .. tostring(restoredPlayerAttributeValues.PetMoodMaxAdd) ..
                ", PetCleanMaxAdd=" .. tostring(restoredPlayerAttributeValues.PetCleanMaxAdd) ..
                ", PlayerDamageRateAdd=" .. tostring(restoredPlayerAttributeValues.PlayerDamageRateAdd) ..
                ", DaylityWorkCount=" .. tostring(restoredPlayerAttributeValues.DaylityWorkCount) ..
                ", DaylityPerfectWorkCount=" .. tostring(restoredPlayerAttributeValues.DaylityPerfectWorkCount) ..
                ", NameCount=" .. tostring(restoredPlayerAttributeValues.NameCount) ..
                ", lastActiveDay=" .. tostring(lastActiveDay) ..
                ", currentDay=" .. tostring(currentDay))
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】玩家Pawn属性为空, playerAttributes=" .. tostring(playerAttributes) .. ", PlayerPawn=" .. tostring(PlayerPawn) .. ", 跳过恢复")
        end

        -- 从存档中恢复 ChenHaoShuJu（称号解锁数据）到 Controller 蓝图变量
        -- ChenHaoShuJu 包含固定字段 YueKa/PaiHangBan 和动态称号解锁状态
        local chenHaoData = PlayeData["ChenHaoShuJu"]
        if chenHaoData and Controller and Controller.ChenHaoShuJu then
            ugcprint(string.format("【PetActorDic+LoadPlayerArchive】开始恢复ChenHaoShuJu, YueKa=%s, PaiHangBan=%s",
                tostring(chenHaoData["YueKa"]), tostring(chenHaoData["PaiHangBan"])))
            for k, v in pairs(chenHaoData) do
                pcall(function()
                    Controller.ChenHaoShuJu[k] = v
                end)
            end
            ugcprint("【PetActorDic+LoadPlayerArchive】ChenHaoShuJu恢复完成")
        else
            ugcprint(string.format("【PetActorDic+LoadPlayerArchive】ChenHaoShuJu: chenHaoData=%s, Controller=%s, Controller.ChenHaoShuJu=%s, 跳过恢复",
                tostring(chenHaoData), tostring(Controller), tostring(Controller and Controller.ChenHaoShuJu)))
        end

        local coinShopData = PlayeData["CoinShop"]
        if coinShopData and Controller and Controller.CoinShop then
            Controller.CoinShop.CWJJB = coinShopData.CWJJB or 0
            Controller.CoinShop.CWQLK = coinShopData.CWQLK or 0
            Controller.CoinShop.DJJYK = coinShopData.DJJYK or 0
            Controller._petEggPurchaseFlags = Controller.CoinShop.DJJYK
            ugcprint(string.format("【PetActorDic+LoadPlayerArchive】CoinShop恢复完成, CWJJB=%s, CWQLK=%s, DJJYK=%s",
                tostring(Controller.CoinShop.CWJJB), tostring(Controller.CoinShop.CWQLK), tostring(Controller.CoinShop.DJJYK)))
            UnrealNetwork.CallUnrealRPC(Controller, Controller, "FWDRPC_Call", "ClientSyncPetEggPurchaseFlags", Controller.CoinShop.DJJYK)
            ugcprint("【PetActorDic+LoadPlayerArchive】已同步宠物蛋限购状态到客户端, flags=" .. tostring(Controller.CoinShop.DJJYK))
        else
            ugcprint(string.format("【PetActorDic+LoadPlayerArchive】CoinShop: coinShopData=%s, Controller=%s, Controller.CoinShop=%s, 跳过恢复",
                tostring(coinShopData), tostring(Controller), tostring(Controller and Controller.CoinShop)))
        end

        local oasisPetPurchaseFlags = tonumber(PlayeData["OasisPetPurchaseFlags"]) or 0 -- 存档中的青龙、白虎和九尾狐购买标记位
        if Controller then
            Controller._oasisPetPurchaseFlags = oasisPetPurchaseFlags
            UnrealNetwork.CallUnrealRPC(Controller, Controller, "FWDRPC_Call", "ClientSyncOasisPetPurchaseFlags", oasisPetPurchaseFlags)
            ugcprint("【PetActorDic+LoadPlayerArchive】绿洲币宠物售罄状态恢复并同步完成, flags=" .. tostring(oasisPetPurchaseFlags))
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】错误: Controller为空，无法恢复绿洲币宠物售罄状态")
        end

        -- 从存档中恢复 FirstAdoptPet（首次领养标记）
        local firstAdoptPetData = PlayeData["FirstAdoptPet"]
        if firstAdoptPetData ~= nil and Controller then
            Controller.FirstAdoptPet = firstAdoptPetData
            ugcprint(string.format("【PetActorDic+LoadPlayerArchive】FirstAdoptPet恢复完成, value=%s", tostring(Controller.FirstAdoptPet)))
        else
            -- 存档中无 FirstAdoptPet 字段时，默认设为 true（新玩家首次登录）
            if Controller then
                Controller.FirstAdoptPet = true
                ugcprint("【PetActorDic+LoadPlayerArchive】FirstAdoptPet无存档，默认设为true（新玩家）")
            end
        end

        if Controller.RegisterPetAttributeChangedListeners then
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: 开始为恢复后的宠物重新注册属性监听")
            local registerListenersOk, registerListenersError = pcall(function() -- 恢复后宠物属性监听注册结果与错误信息
                Controller:RegisterPetAttributeChangedListeners()
            end)
            if registerListenersOk then
                ugcprint("【PetActorDic+LoadPlayerArchive】分支: 恢复后宠物属性监听注册完成")
            else
                ugcprint("【PetActorDic+LoadPlayerArchive】错误: 恢复后宠物属性监听注册失败, Error=" .. tostring(registerListenersError))
                error("恢复后宠物属性监听注册失败: " .. tostring(registerListenersError))
            end
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: Controller无宠物监听注册函数，跳过")
        end
        if Controller.RefreshTotalCharmValue then
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: 开始刷新恢复后的宠物总魅力")
            Controller:RefreshTotalCharmValue()
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: 恢复后的宠物总魅力刷新完成")
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: Controller无总魅力刷新函数，跳过")
        end

        loadSuccess = true
        ugcprint("【PetActorDic+LoadPlayerArchive】读档恢复执行完毕, 共处理" .. tostring(#PlayerData) .. "个宠物")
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
        ugcprint("【PetActorDic+LoadPlayerArchive】分支: 读档保护调用执行成功")
    end

    ugcprint("【PetActorDic+LoadPlayerArchive】读档恢复逻辑执行完毕, 结果=" .. tostring(loadSuccess))
    if Controller then
        Controller._PlayerArchiveLoaded = loadSuccess -- 将本轮读档完成结果提供给登录离线结算使用
        ugcprint("【PetActorDic+LoadPlayerArchive】数据: Controller._PlayerArchiveLoaded=" .. tostring(Controller._PlayerArchiveLoaded))
        if loadSuccess and PlayerPawn then
            local PlayerLogin = require("Script.gamemode.PlayerLogin") -- 读档完成后负责执行离线收益结算的模块
            local settleOk, settleResultOrError = pcall(function() -- 读档完成补触发离线结算的保护执行结果
                return PlayerLogin.Execute({ Player = PlayerPawn, IsArchiveReady = true })
            end)
            ugcprint("【PetActorDic+LoadPlayerArchive】数据: archiveReadySettlementOk=" .. tostring(settleOk) .. ", archiveReadySettlementResult=" .. tostring(settleResultOrError) .. ", PlayerPawn=" .. tostring(PlayerPawn) .. ", HasAuthority=" .. tostring(PlayerPawn and PlayerPawn:HasAuthority() or false))
            if settleOk then
                ugcprint("【PetActorDic+LoadPlayerArchive】分支: 宠物读档完成后已补触发离线收益结算")
            else
                ugcprint("【PetActorDic+LoadPlayerArchive】错误: 宠物读档完成后补触发离线收益结算失败, Error=" .. tostring(settleResultOrError))
            end
        elseif loadSuccess then
            ugcprint("【PetActorDic+LoadPlayerArchive】错误: 读档成功但PlayerPawn为空，无法补触发离线收益结算")
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: 读档失败，不补触发离线收益结算")
        end
    else
        ugcprint("【PetActorDic+LoadPlayerArchive】分支: Controller为空，无法写入读档完成标记")
    end
    if loadSuccess then
        ugcprint("【PetActorDic+LoadPlayerArchive】=== [读取玩家与宠物存档]完毕：成功 ===")
    else
        ugcprint("【PetActorDic+LoadPlayerArchive】=== [读取玩家与宠物存档]完毕：失败 ===")
    end
    return loadSuccess, loadSummary
    else
        if Controller then
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: 当前为客户端，不执行服务端存档读取")
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: Controller为空，无法执行服务端存档读取")
        end
        ugcprint("【PetActorDic+LoadPlayerArchive】=== [读取玩家与宠物存档]完毕：非服务端或控制器无效 ===")
        return false, "非服务端或控制器无效"
    end
end

--- 玩家登录时执行，根据存档中的宠物数据数组生成对应的宠物Actor并存入仓库
--- 此函数由蓝图Action触发，调用静态读档函数
--- @param ... any 可变参数
--- @return boolean 执行成功返回true
function PetActorDic:Execute(...)
    ugcprint("【PetActorDic+Execute】=== 开始[处理玩家登录读档] ===")
    local PlayerPawn = self.Player -- 蓝图Action面板传入的玩家Pawn
    local Controller = PlayerPawn and UGCGameSystem.GetPlayerControllerByPlayerPawn(PlayerPawn) or nil -- 当前玩家Pawn对应的控制器
    ugcprint("【PetActorDic+Execute】数据: self=" .. tostring(self) .. ", PlayerPawn=" .. tostring(PlayerPawn) .. ", Controller=" .. tostring(Controller) .. ", HasAuthority=" .. tostring(Controller and Controller:HasAuthority()))
    if PlayerPawn and Controller then
        ugcprint("【PetActorDic+Execute】分支: Pawn与Controller有效，调用统一登录读档函数")
    elseif PlayerPawn then
        ugcprint("【PetActorDic+Execute】分支: Pawn有效但Controller为空，统一读档函数将返回失败")
    else
        ugcprint("【PetActorDic+Execute】分支: Pawn为空，统一读档函数将返回失败")
    end
    local loadResult, loadSummary = PetActorDic.LoadPlayerArchive(PlayerPawn, Controller) -- 登录读档结果与恢复摘要
    ugcprint("【PetActorDic+Execute】数据: loadResult=" .. tostring(loadResult) .. ", loadSummary=" .. tostring(loadSummary))
    ugcprint("【PetActorDic+Execute】=== [处理玩家登录读档]完毕：" .. (loadResult and "成功" or "失败") .. " ===")
    return loadResult
end

return PetActorDic
