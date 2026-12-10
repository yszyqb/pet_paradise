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

--- 递归打印玩家登录时读取到的完整原始存档，按字段路径逐行输出，避免单行日志过长被截断。
--- @param value any 当前需要打印的存档值
--- @param fieldPath string 当前值对应的字段路径
--- @param visited table 已访问table集合，用于防止异常循环引用
--- @return number 已打印的叶子字段数量
local function PrintArchiveValue(value, fieldPath, visited)
    ugcprint("【PetActorDic+PrintArchiveValue】入口: fieldPath=" .. tostring(fieldPath) .. ", valueType=" .. tostring(type(value)))
    local valueType = type(value) -- 当前存档值的Lua类型
    local printedCount = 0 -- 当前分支已经打印的叶子字段数量

    if valueType ~= "table" then
        ugcprint("【PetActorDic+PrintArchiveValue】存档字段: path=" .. tostring(fieldPath) .. ", type=" .. tostring(valueType) .. ", value=" .. tostring(value))
        printedCount = 1
    elseif visited[value] then
        ugcprint("【PetActorDic+PrintArchiveValue】错误: 检测到循环引用, path=" .. tostring(fieldPath) .. ", value=" .. tostring(value))
    else
        visited[value] = true
        local keys = {} -- 当前table排序后的全部字段键
        for key, _ in pairs(value) do
            keys[#keys + 1] = key
        end
        table.sort(keys, function(leftKey, rightKey)
            return tostring(leftKey) < tostring(rightKey)
        end)

        ugcprint("【PetActorDic+PrintArchiveValue】关键数据: path=" .. tostring(fieldPath) .. ", childCount=" .. tostring(#keys))
        if #keys == 0 then
            ugcprint("【PetActorDic+PrintArchiveValue】存档字段: path=" .. tostring(fieldPath) .. ", type=table, value={}")
            printedCount = 1
        else
            for _, key in ipairs(keys) do
                local childPath = tostring(fieldPath) .. "[" .. tostring(key) .. "]" -- 当前子字段的完整存档路径
                printedCount = printedCount + PrintArchiveValue(value[key], childPath, visited)
            end
        end
        visited[value] = nil
    end

    ugcprint("【PetActorDic+PrintArchiveValue】出口: fieldPath=" .. tostring(fieldPath) .. ", printedCount=" .. tostring(printedCount))
    return printedCount
end

--- 打印玩家登录时从官方存档接口读取到的全部原始数据。
--- @param playerUID any 当前登录玩家UID
--- @param archiveData any GetPlayerArchiveData返回的原始存档数据
--- @param Controller PlayerController 当前玩家控制器
--- @return boolean 是否完成打印
local function PrintLoginArchiveData(playerUID, archiveData, Controller)
    local hasAuthority = Controller and Controller:HasAuthority() or false -- 当前控制器是否位于服务端权威端
    ugcprint("【PetActorDic+PrintLoginArchiveData】入口: playerUID=" .. tostring(playerUID) .. ", archiveDataType=" .. tostring(type(archiveData)) .. ", Controller=" .. tostring(Controller) .. ", HasAuthority=" .. tostring(hasAuthority))

    if hasAuthority then
        local printOk, printedCountOrError = pcall(function()
            local visited = {} -- 本次递归打印已访问的table集合
            return PrintArchiveValue(archiveData, "ArchiveData", visited)
        end)
        if printOk then
            ugcprint("【PetActorDic+PrintLoginArchiveData】关键数据: playerUID=" .. tostring(playerUID) .. ", printedFieldCount=" .. tostring(printedCountOrError))
            ugcprint("【PetActorDic+PrintLoginArchiveData】出口: 完整原始存档打印成功")
            return true
        else
            ugcprint("【PetActorDic+PrintLoginArchiveData】错误: 完整原始存档打印异常, playerUID=" .. tostring(playerUID) .. ", Error=" .. tostring(printedCountOrError))
        end
    else
        ugcprint("【PetActorDic+PrintLoginArchiveData】错误: 当前不是服务端权威端，禁止调用登录存档打印, playerUID=" .. tostring(playerUID))
    end

    ugcprint("【PetActorDic+PrintLoginArchiveData】出口: 完整原始存档打印失败")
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

--- 清理当前控制器的旧宠物Actor、监听和三个运行时数组，模拟新一轮登录前的空运行时环境。
--- @param Controller PlayerController 玩家控制器
--- @return boolean 是否清理成功
local function ResetRuntimePetState(Controller)
    --[[ output log disabled ]]
    local resetSucceeded = true -- 本次运行时宠物状态是否完整重置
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
    if petDataArrCleared and petDataStructCleared and warehouseDataCleared then
        --[[ output log disabled ]]
    else
        resetSucceeded = false
        ugcprint("【PetActorDic+ResetRuntimePetState】错误: 存在运行时宠物数组清理失败")
    end

    for actorKey, petActor in pairs(uniquePetActors) do -- 遍历并销毁去重后的旧宠物Actor
        local destroyOk, destroyError = pcall(function() -- 当前旧宠物Actor销毁结果与错误信息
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

--- 核心读档函数：根据存档数据恢复宠物Actor和玩家Pawn属性
--- 此函数为静态函数，可在Action蓝图和GM指令中复用
--- @param PlayerPawn Actor 玩家Pawn
--- @param Controller PlayerController 玩家控制器
--- @return boolean 执行成功返回true
--- @return table|string 读档恢复摘要或失败原因
function PetActorDic.LoadPlayerArchive(PlayerPawn, Controller)
    --[[ output log disabled ]]
    local hasAuthority = Controller and Controller:HasAuthority() or false -- 当前控制器是否为服务端权威实例
    --[[ output log disabled ]]

    -- GetPlayerArchiveData 仅在服务器端生效
    if Controller and Controller:HasAuthority() then
        --[[ output log disabled ]]

    local loadSuccess = false -- 本次玩家与宠物存档是否恢复完成
    local runtimeResetStarted = false -- 是否已经开始替换旧运行时宠物状态
    local archivedExitTimeForSettlement = 0 -- 本次读档保留给离线结算的精确退出时间戳，禁止经过Float属性中转
    local archivedLastSettledExitTime = 0 -- 存档中已结算过的退出时间戳，供登录结算幂等判断
    local loadSummary = { PetCount = 0, HasPlayerAttributes = false, EmptyArchive = false } -- 本次读档恢复摘要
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

        local PlayeData = UGCPlayerStateSystem.GetPlayerArchiveData(playerUID) -- 服务端读取到的完整玩家存档表
        local archivePrintSucceeded = PrintLoginArchiveData(playerUID, PlayeData, Controller) -- 当前登录玩家完整原始存档打印结果
        ugcprint("【PetActorDic+LoadPlayerArchive】关键数据: playerUID=" .. tostring(playerUID) .. ", archivePrintSucceeded=" .. tostring(archivePrintSucceeded) .. ", rawArchiveType=" .. tostring(type(PlayeData)))
        --[[ output log disabled ]]

        -- 新玩家无存档时仅构造内存默认值，避免读档函数产生额外写档。
        if PlayeData == nil then
            PlayeData = { PetData = {} }
            loadSummary.EmptyArchive = true
            --[[ output log disabled ]]
        elseif type(PlayeData) == "table" then
            --[[ output log disabled ]]
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】错误: 存档返回值不是table, valueType=" .. tostring(type(PlayeData)))
            error("玩家存档类型无效: " .. tostring(type(PlayeData)))
        end

        -- PetData字段缺失时按旧存档迁移为空数组，只修改本次内存副本。
        if PlayeData["PetData"] == nil then
            PlayeData["PetData"] = {}
            --[[ output log disabled ]]
        elseif type(PlayeData["PetData"]) == "table" then
            --[[ output log disabled ]]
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
        --[[ output log disabled ]]
        if runtimeResetSucceeded then
            --[[ output log disabled ]]
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】错误: 旧运行时宠物状态清理不完整，停止读档")
            error("旧运行时宠物状态清理失败")
        end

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
            local restoredLevel = math.max(1, math.floor(tonumber(Pet.Level) or 1)) -- 从存档恢复的宠物等级（0/负数/非数字一律按 1 级处理，避免 0 级宠物把战力算成「纯魅力」）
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
            --[[ output log disabled ]]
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
                PetExtra = Pet.PetExtra, -- 【G0】存档中的宠物扩展数据，创建 Actor 后绑定回内存
            }
            Controller.PetDataStrct:Add(PetItem)

            -- 【G0】把存档里的扩展数据（词条 / 转生 / 图鉴等）绑定到刚恢复的宠物 Actor
            local okPersist, PetPersist = pcall(require, "Script.Common.Utils.PetPersist")
            if okPersist and type(PetPersist) == "table" and type(PetPersist.BindFromArchiveRow) == "function" then
                local bound = PetPersist.BindFromArchiveRow(PetItem, Actor)
                if bound then
                    ugcprint("【PetActorDic+LoadPlayerArchive】宠物扩展数据已绑定: Name=" .. tostring(Pet.Name) .. ", Actor=" .. tostring(Actor))
                end
            end
            --[[ output log disabled ]]


            -- 将宠物Actor添加到控制器的PetDataArr（宠物Actor追踪列表）
            if Controller.PetDataArr then
                Controller.PetDataArr:Add(Actor)
                --[[ output log disabled ]]
            else
                ugcprint("【PetActorDic+LoadPlayerArchive】警告: Controller.PetDataArr为空，跳过Actor追踪")
            end
        end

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
                        restoredValue = attributeDefaultValue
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
                else
                    local restoreOk, restoreError = pcall(function() -- 永久称号字段恢复结果与错误信息
                        Controller.ChenHaoShuJu[k] = v
                    end)
                    if not restoreOk then
                        ugcprint("【PetActorDic+LoadPlayerData】错误: 恢复称号字段失败, Key=" .. tostring(k) .. ", Value=" .. tostring(v) .. ", Error=" .. tostring(restoreError))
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

        if Controller then
            Controller._PetArchiveReady = true -- 宠物属性已全部恢复，解除门禁，允许写属性与上报排行榜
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
        Controller._LoadedArchiveExitTime = loadSuccess and archivedExitTimeForSettlement > 0 and archivedExitTimeForSettlement or nil -- 重试流程使用的精确退出时间戳缓存
            Controller._LoadedArchiveLastSettledExitTime = archivedLastSettledExitTime -- 已结算过的退出时间戳缓存，供离线结算幂等判断
        ugcprint("【PetActorDic+LoadPlayerArchive】关键数据: loadSuccess=" .. tostring(loadSuccess) .. ", cachedPreciseExitTime=" .. tostring(Controller._LoadedArchiveExitTime) .. ", Controller=" .. tostring(Controller) .. ", HasAuthority=" .. tostring(hasAuthority))
        --[[ output log disabled ]]
        if loadSuccess and PlayerPawn then
            local PlayerLogin = require("Script.gamemode.PlayerLogin") -- 读档完成后负责执行离线收益结算的模块
            local settleOk, settleResultOrError = pcall(function() -- 读档完成补触发离线结算的保护执行结果
                return PlayerLogin.Execute({ Player = PlayerPawn, IsArchiveReady = true, PreciseExitTime = archivedExitTimeForSettlement })
            end)
            ugcprint("【PetActorDic+LoadPlayerArchive】数据: archiveReadySettlementOk=" .. tostring(settleOk) .. ", archiveReadySettlementResult=" .. tostring(settleResultOrError) .. ", PlayerPawn=" .. tostring(PlayerPawn) .. ", HasAuthority=" .. tostring(PlayerPawn and PlayerPawn:HasAuthority() or false))
            if settleOk then
                --[[ output log disabled ]]
            else
                ugcprint("【PetActorDic+LoadPlayerArchive】错误: 宠物读档完成后补触发离线收益结算失败, Error=" .. tostring(settleResultOrError))
            end
            -- 读档完成后立即补触发月卡/季卡每日检测：PlayerGetMSCard:Execute 可能早于属性恢复执行
            -- （实机 2026-10-08 22:22/22:25 日志：Execute 早 0.52 秒，读到 MonthlyCard=0 导致跨天漏扣漏发），
            -- 因此在读档完成点补检一次，在线定时器仅作为兜底。
            local cardCheckOk, cardCheckResult = pcall(function() -- 读档完成补触发月卡/季卡每日检测的保护执行结果
                local PlayerGetMSCard = require("Script.gamemode.PlayerGetMSCard") -- 月卡/季卡每日检测模块
                local cardPlayerKey = UGCGameSystem.GetPlayerKeyByPlayerController(Controller) -- 当前玩家PlayerKey
                if not cardPlayerKey then
                    return false
                end
                PlayerGetMSCard.PlayerKey = cardPlayerKey
                PlayerGetMSCard:Execute("ArchiveReady")
                return true
            end)
            if cardCheckOk and cardCheckResult == true then
                ugcprint("【PetActorDic+LoadPlayerArchive】数据: 读档完成后已补触发月卡/季卡每日检测, PlayerPawn=" .. tostring(PlayerPawn))
            else
                ugcprint("【PetActorDic+LoadPlayerArchive】错误: 读档完成后补触发月卡/季卡每日检测失败, Ok=" .. tostring(cardCheckOk) .. ", Result=" .. tostring(cardCheckResult))
            end
        elseif loadSuccess then
            ugcprint("【PetActorDic+LoadPlayerArchive】错误: 读档成功但PlayerPawn为空，无法补触发离线收益结算")
        else
            ugcprint("【PetActorDic+LoadPlayerArchive】分支: 读档失败，不补触发离线收益结算")
        end
    else
        --[[ output log disabled ]]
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
