local ControllerExitGame = {
    Controller = {}, -- 模式事件传入的玩家控制器引用
}

local PlayerExitGame = require("Script.gamemode.PlayerExitGame") -- 玩家 Pawn 属性快照与合并模块
local RideOccupancyManager = require("Script.Common.Ride.RideOccupancyManager") -- 游乐设施乘员登记与离线清理
local TimeUtils = require("Script.Common.Utils.TimeUtils") -- 服务器时间工具，用于在 Pawn 已失效时仍记录退出时间
local ArchiveSaveStates = {} -- UID 级存档状态表，值为 Updating、Saving 或 Saved
local ConnectedControllers = {} -- 服务端当前有效玩家控制器列表，供持久 GameState 在 DS 关闭前统一保存
local SnapshotThrottleSeconds = {} -- UID 级进度快照最近一次落盘时间戳，用于节流，避免定时器重复起时高频写档
local SNAPSHOT_MIN_INTERVAL_SECONDS = 100 -- 同一玩家两次进度快照的最小间隔秒数，必须小于快照定时器周期

--- 重置玩家本轮最终存档幂等状态，避免同一 UID 重连后沿用上一控制器的 Saved 状态。
--- @param playerUID number|string 玩家 UID
--- @param reason string 重置原因
--- @return boolean 是否完成重置
function ControllerExitGame.ResetPlayerArchiveSaveState(playerUID, reason)
    --[[ output log disabled ]]
    local resetReason = tostring(reason or "Unknown") -- 本次重置最终存档状态的原因
    local uidNumber = tonumber(playerUID) -- 可转换为数值的玩家 UID，用于排除尚未就绪的 0
    local uidKey = playerUID and tostring(playerUID) or nil -- 状态表使用的统一 UID 字符串键
    local previousState = uidKey and ArchiveSaveStates[uidKey] or nil -- 重置前的最终存档状态
    local uidReady = uidKey ~= nil and uidKey ~= "" and (uidNumber == nil or uidNumber > 0) -- UID 是否已经是可用于存档的有效值
    --[[ output log disabled ]]
    if uidReady then
        ArchiveSaveStates[uidKey] = nil
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return true
    else
        ugcprint("【ControllerExitGame+ResetPlayerArchiveSaveState】分支: UID为空或为0，数据尚未就绪，不创建错误状态键")
        ugcprint("【ControllerExitGame+ResetPlayerArchiveSaveState】=== [重置最终存档状态]完毕：失败 ===")
        return false
    end
end

--- 注册服务端在线玩家控制器，并清理列表中的失效引用。
--- @param Controller userdata 玩家控制器
--- @return boolean 是否已注册或原本已存在
function ControllerExitGame.RegisterConnectedController(Controller)
    --[[ output log disabled ]]
    local hasAuthority = Controller and Controller:HasAuthority() or false -- 当前控制器是否具有服务端权限
    local alreadyRegistered = false -- 当前控制器是否已在在线列表中
    --[[ output log disabled ]]
    if Controller and hasAuthority then
        --[[ output log disabled ]]
        for controllerIndex = #ConnectedControllers, 1, -1 do
            local connectedController = ConnectedControllers[controllerIndex] -- 当前遍历的在线控制器引用
            local isValid = connectedController and UGCObjectUtility.IsObjectValid(connectedController) or false -- 当前在线控制器引用是否仍有效
            --[[ output log disabled ]]
            if not isValid then
                table.remove(ConnectedControllers, controllerIndex)
                --[[ output log disabled ]]
            elseif connectedController == Controller then
                alreadyRegistered = true
                --[[ output log disabled ]]
            else
                --[[ output log disabled ]]
            end
        end
        if alreadyRegistered then
            --[[ output log disabled ]]
        else
            table.insert(ConnectedControllers, Controller)
            --[[ output log disabled ]]
        end
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return true
    elseif Controller then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    ugcprint("【ControllerExitGame+RegisterConnectedController】=== [注册在线控制器]完毕：失败 ===")
    return false
end

--- 从服务端在线列表移除指定玩家控制器。
--- @param Controller userdata 玩家控制器
--- @return boolean 是否找到并移除
function ControllerExitGame.UnregisterConnectedController(Controller)
    --[[ output log disabled ]]
    local removed = false -- 是否已从在线列表移除目标控制器
    --[[ output log disabled ]]
    for controllerIndex = #ConnectedControllers, 1, -1 do
        local connectedController = ConnectedControllers[controllerIndex] -- 当前遍历的在线控制器引用
        local isValid = connectedController and UGCObjectUtility.IsObjectValid(connectedController) or false -- 当前在线控制器引用是否仍有效
        if connectedController == Controller then
            table.remove(ConnectedControllers, controllerIndex)
            removed = true
            --[[ output log disabled ]]
        elseif not isValid then
            table.remove(ConnectedControllers, controllerIndex)
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
    end
    --[[ output log disabled ]]
    if removed then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    return removed
end

--- 获取服务端在线控制器的有效快照，避免 DS 关闭回调遍历时被并发修改。
--- @return table 有效在线控制器快照
function ControllerExitGame.GetConnectedControllersSnapshot()
    -- ugcprint("【ControllerExitGame+GetConnectedControllersSnapshot】=== 开始[获取在线控制器快照] ===")
    local snapshot = {} -- 本次返回的有效在线控制器快照
    -- ugcprint("【ControllerExitGame+GetConnectedControllersSnapshot】数据: sourceCount=" .. tostring(#ConnectedControllers))
    for controllerIndex = #ConnectedControllers, 1, -1 do
        local connectedController = ConnectedControllers[controllerIndex] -- 当前遍历的在线控制器引用
        local isValid = connectedController and UGCObjectUtility.IsObjectValid(connectedController) or false -- 当前在线控制器引用是否仍有效
        if isValid then
            table.insert(snapshot, 1, connectedController)
            -- ugcprint("【ControllerExitGame+GetConnectedControllersSnapshot】分支: 保留有效控制器, controllerIndex=" .. tostring(controllerIndex))
        else
            table.remove(ConnectedControllers, controllerIndex)
            -- ugcprint("【ControllerExitGame+GetConnectedControllersSnapshot】分支: 移除失效控制器, controllerIndex=" .. tostring(controllerIndex))
        end
    end
    -- ugcprint("【ControllerExitGame+GetConnectedControllersSnapshot】数据: snapshotCount=" .. tostring(#snapshot))
    -- ugcprint("【ControllerExitGame+GetConnectedControllersSnapshot】=== [获取在线控制器快照]完毕：成功 ===")
    return snapshot
end

--- 获取 UID 对应的最终存档状态。
--- @param playerUID number|string 玩家 UID
--- @return string|nil 当前状态
function ControllerExitGame.GetPlayerArchiveSaveState(playerUID)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if playerUID then
        local uidKey = tostring(playerUID) -- 统一后的 UID 字符串键
        local saveState = ArchiveSaveStates[uidKey] -- 当前玩家最终存档状态
        if saveState then
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
        --[[ output log disabled ]]
        return saveState
    else
        --[[ output log disabled ]]
        ugcprint("【ControllerExitGame+GetPlayerArchiveSaveState】=== [读取最终存档状态]完毕：失败 ===")
        return nil
    end
end

--- 判断 UID 是否已完成最终存档。
--- @param playerUID number|string 玩家 UID
--- @return boolean 是否已保存
function ControllerExitGame.IsPlayerArchiveSaved(playerUID)
    --[[ output log disabled ]]
    local saveState = ControllerExitGame.GetPlayerArchiveSaveState(playerUID) -- 当前 UID 最终存档状态
    local isSaved = saveState == "Saved" -- 当前 UID 是否已完成最终存档
    --[[ output log disabled ]]
    if isSaved then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    return isSaved
end

--- 串行更新玩家完整存档，始终基于接口返回的最新整表执行字段级修改。
--- @param Controller userdata 玩家控制器
--- @param reason string 更新原因
--- @param mutator function 接收最新存档表与UID，返回是否允许提交
--- @return boolean 是否完成提交调用
--- @return string 结果说明
function ControllerExitGame.UpdatePlayerArchive(Controller, reason, mutator)
    local updateReason = tostring(reason or "Unknown") -- 本次在线存档更新原因
    local hasAuthority = Controller and Controller:HasAuthority() or false -- 当前控制器是否为服务端权威实例
    local mutatorType = type(mutator) -- 存档字段修改器类型
    ugcprint("【ControllerExitGame+UpdatePlayerArchive】入口: Controller=" .. tostring(Controller) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", Reason=" .. tostring(updateReason) .. ", MutatorType=" .. tostring(mutatorType))
    if not Controller or not hasAuthority or mutatorType ~= "function" then
        ugcprint("【ControllerExitGame+UpdatePlayerArchive】错误: 控制器、端侧或修改器无效")
        ugcprint("【ControllerExitGame+UpdatePlayerArchive】出口: updateSucceeded=false")
        return false, "控制器、端侧或修改器无效"
    end

    local playerUID = UGCGameSystem.GetUIDByPlayerController(Controller) -- 当前在线存档所属玩家UID
    local uidKey = playerUID and tostring(playerUID) or nil -- 存档状态使用的UID字符串键
    local currentState = uidKey and ArchiveSaveStates[uidKey] or nil -- 当前UID已有存档状态
    ugcprint("【ControllerExitGame+UpdatePlayerArchive】关键数据: UID=" .. tostring(playerUID) .. ", currentState=" .. tostring(currentState) .. ", Reason=" .. tostring(updateReason))
    if not playerUID or not uidKey then
        ugcprint("【ControllerExitGame+UpdatePlayerArchive】错误: 无法获取有效UID")
        ugcprint("【ControllerExitGame+UpdatePlayerArchive】出口: updateSucceeded=false")
        return false, "无法获取有效UID"
    elseif currentState ~= nil then
        ugcprint("【ControllerExitGame+UpdatePlayerArchive】分支: 当前存在存档操作，拒绝旧快照并发覆盖, state=" .. tostring(currentState))
        ugcprint("【ControllerExitGame+UpdatePlayerArchive】出口: updateSucceeded=false")
        return false, "当前存在存档操作: " .. tostring(currentState)
    end

    ArchiveSaveStates[uidKey] = "Updating"
    local updateSucceeded = false -- 本次在线整表更新是否完成提交调用
    local failureReason = "未知失败" -- 本次在线整表更新失败原因
    local workOk, workError = pcall(function() -- 读取、字段修改与保存的保护执行结果
        local latestData = UGCPlayerStateSystem.GetPlayerArchiveData(playerUID) -- 保存前重新读取的最新完整存档
        if type(latestData) ~= "table" then
            latestData = {}
            ugcprint("【ControllerExitGame+UpdatePlayerArchive】分支: 当前无有效存档表，使用空表初始化, UID=" .. tostring(playerUID))
        end
        local mutateResult = mutator(latestData, playerUID) -- 业务字段修改器执行结果
        ugcprint("【ControllerExitGame+UpdatePlayerArchive】关键数据: UID=" .. tostring(playerUID) .. ", mutateResult=" .. tostring(mutateResult) .. ", Reason=" .. tostring(updateReason))
        if mutateResult == false then
            failureReason = "业务修改器拒绝提交"
            return
        end
        local saveResult = UGCPlayerStateSystem.SavePlayerArchiveData(playerUID, latestData) -- 最新整表的保存接口调用结果
        ugcprint("【ControllerExitGame+UpdatePlayerArchive】提交结果: UID=" .. tostring(playerUID) .. ", SavePlayerArchiveDataResult=" .. tostring(saveResult) .. ", Reason=" .. tostring(updateReason))
        if saveResult == false then
            failureReason = "SavePlayerArchiveData明确返回false"
        else
            updateSucceeded = true
            failureReason = ""
        end
    end)
    if not workOk then
        failureReason = tostring(workError)
        ugcprint("【ControllerExitGame+UpdatePlayerArchive】错误: " .. tostring(workError))
    end
    ArchiveSaveStates[uidKey] = nil
    ugcprint("【ControllerExitGame+UpdatePlayerArchive】出口: updateSucceeded=" .. tostring(updateSucceeded) .. ", failureReason=" .. tostring(failureReason) .. ", UID=" .. tostring(playerUID))
    return updateSucceeded, failureReason
end

--- 安全读取宠物运行时属性，读取失败时使用结构体中的旧值。
--- @param owner userdata 属性持有者
--- @param attrName string 属性名
--- @param defaultValue number 默认值
--- @return number 属性值
function ControllerExitGame.GetAttrSafe(owner, attrName, defaultValue)
    --[[ output log disabled ]]
    local fallbackValue = tonumber(defaultValue) or 0 -- 属性读取失败时使用的默认数值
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
            local attributeValue = tonumber(valueOrError) or fallbackValue -- 转换后的宠物属性值
            --[[ output log disabled ]]
            --[[ output log disabled ]]
            return attributeValue
        elseif not readOk then
            ugcprint("【ControllerExitGame+GetAttrSafe】错误: " .. tostring(valueOrError))
        else
            --[[ output log disabled ]]
        end
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    return fallbackValue
end

--- 从 WarehouseData 只读查找宠物的 UI3D、最新名称与纹理路径，不删除任何运行时数据。
--- @param Controller userdata 玩家控制器
--- @param PetActorRef userdata|nil 宠物 Actor
--- @return any UI3D 数据
--- @return string 仓库宠物名称
--- @return string 仓库宠物纹理路径
local function FindWarehousePetData(Controller, PetActorRef)
    --[[ output log disabled ]]
    local ui3dValue = "" -- 当前宠物的 3D UI 资源标识
    local warehouseName = "" -- 当前宠物在仓库中的最新名称
    local warehouseTexturePath = "" -- 当前宠物在仓库中的最新纹理路径
    --[[ output log disabled ]]
    if Controller and Controller.WarehouseData then
        --[[ output log disabled ]]
        for warehouseIndex = 1, #Controller.WarehouseData do
            local warehouseItem = Controller.WarehouseData[warehouseIndex] -- 当前遍历的仓库宠物记录
            if warehouseItem and warehouseItem.PetActor == PetActorRef then
                ui3dValue = warehouseItem.UI3D or ""
                warehouseName = warehouseItem.Name or ""
                warehouseTexturePath = warehouseItem.TexturePath or ""
                --[[ output log disabled ]]
                break
            else
                --[[ output log disabled ]]
            end
        end
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return ui3dValue, warehouseName, warehouseTexturePath
end

--- 将 Controller 中的宠物、称号、金币商城和首次领养数据合并到完整存档表，不写档且不破坏运行时数据。
--- @param PlayerData table 完整玩家存档表
--- @param Controller userdata 玩家控制器
--- @return boolean 是否合并成功
--- @return table 合并后的存档表
local function MergeControllerData(PlayerData, Controller)
    --[[ output log disabled ]]
    local mergedData = PlayerData or {} -- 统一最终存档使用的完整数据表
    local PetDataStrct = Controller.PetDataStrct -- 控制器持有的宠物结构数组
    local petCount = PetDataStrct and #PetDataStrct or 0 -- 当前需要序列化的宠物数量
    local PetDataSave = {} -- 即将写入存档的宠物纯 Lua 数据数组
    local archivedPetData = mergedData.PetData or {} -- 本次合并前读取到的旧宠物存档，用于 Actor 已失效时保留扩展属性
    --[[ output log disabled ]]
    if PetDataStrct then
        --[[ output log disabled ]]
        for petIndex = 1, petCount do
            local srcItem = PetDataStrct[petIndex] -- 当前宠物结构体数据
            if srcItem then
                --[[ output log disabled ]]
                local PetActorRef = srcItem.PetActor -- 当前宠物 Actor 引用，仅用于读取最新属性
                local locX = srcItem.Location and (srcItem.Location.X or 0) or 0 -- 宠物位置 X 坐标
                local locY = srcItem.Location and (srcItem.Location.Y or 0) or 0 -- 宠物位置 Y 坐标
                local locZ = srcItem.Location and (srcItem.Location.Z or 0) or 0 -- 宠物位置 Z 坐标
                local ui3dValue, warehouseName, warehouseTexturePath = FindWarehousePetData(Controller, PetActorRef) -- 仓库中的展示资源、最新名称和纹理路径
                local petName = warehouseName ~= "" and warehouseName or (srcItem.Name or "") -- 最终保存的宠物名称
                local petTexturePath = warehouseTexturePath ~= "" and warehouseTexturePath or (srcItem.TexturePath or "") -- 最终保存的统一宠物纹理路径
                local archivedPetItem = archivedPetData[petIndex] or {} -- 同索引旧宠物记录，为蓝图结构体未包含的运行时字段提供兜底
                local PetItem = { -- 当前宠物的纯 Lua 存档数据
                    Location = { X = locX, Y = locY, Z = locZ },
                    Path = srcItem.Path or "",
                    Name = petName,
                    TexturePath = petTexturePath,
                    Hunger = srcItem.Hunger or 100,
                    Cleanliness = srcItem.Cleanliness or 100,
                    Mood = srcItem.Mood or 100,
                    HP = srcItem.HP or 100,
                    Level = math.max(1, math.floor(tonumber(srcItem.Level) or 1)),
                    Experience = srcItem.Experience or 0,
                    Size = srcItem.Size or 1,
                    Reducing = srcItem.Reducing or 0,
                    EXPMax = srcItem.EXPMax or 100,
                    Canwork = srcItem.Canwork or 1,
                    Behavior = srcItem.Behavior or 1,
                    WorkCount = archivedPetItem.WorkCount or 0,
                    NameCount = archivedPetItem.NameCount or 0,
                    BaseWorkGold = archivedPetItem.BaseWorkGold or 10,
                    BaseWorkExp = archivedPetItem.BaseWorkExp or 10,
                    IsSupremeArea = archivedPetItem.IsSupremeArea or 0,
                    WorkingLevel = archivedPetItem.WorkingLevel or 1,
                    GoldRate = archivedPetItem.GoldRate or 1.0,
                    ExpRate = archivedPetItem.ExpRate or 1.0,
                    WorkPerfectTime = srcItem.WorkPerfectTime or 0,
                    CharmValue = archivedPetItem.CharmValue or 0,
                    UI3D = ui3dValue,
                    -- 【G0】宠物扩展数据（词条 / 转生等）：先继承旧存档，Actor 有效时下面再覆盖
                    PetExtra = archivedPetItem.PetExtra,
                }
                if PetActorRef then
                    --[[ output log disabled ]]
                    PetItem.Hunger = ControllerExitGame.GetAttrSafe(PetActorRef, "Hunger", PetItem.Hunger)
                    PetItem.Cleanliness = ControllerExitGame.GetAttrSafe(PetActorRef, "Cleanliness", PetItem.Cleanliness)
                    PetItem.Mood = ControllerExitGame.GetAttrSafe(PetActorRef, "Mood", PetItem.Mood)
                    PetItem.HP = ControllerExitGame.GetAttrSafe(PetActorRef, "HP", PetItem.HP)
                    PetItem.Level = ControllerExitGame.GetAttrSafe(PetActorRef, "Level", PetItem.Level)
                    PetItem.Level = math.max(1, math.floor(tonumber(PetItem.Level) or 1)) -- 属性回读后再兜底一次，禁止把 0 级写进存档
                    PetItem.Experience = ControllerExitGame.GetAttrSafe(PetActorRef, "Experience", PetItem.Experience)
                    PetItem.Size = ControllerExitGame.GetAttrSafe(PetActorRef, "Size", PetItem.Size)
                    PetItem.Reducing = ControllerExitGame.GetAttrSafe(PetActorRef, "Reducing", PetItem.Reducing)
                    PetItem.EXPMax = ControllerExitGame.GetAttrSafe(PetActorRef, "EXPMax", PetItem.EXPMax)
                    PetItem.Canwork = ControllerExitGame.GetAttrSafe(PetActorRef, "Canwork", PetItem.Canwork)
                    PetItem.Behavior = ControllerExitGame.GetAttrSafe(PetActorRef, "Behavior", PetItem.Behavior)
                    PetItem.WorkCount = ControllerExitGame.GetAttrSafe(PetActorRef, "WorkCount", PetItem.WorkCount)
                    PetItem.WorkPerfectTime = ControllerExitGame.GetAttrSafe(PetActorRef, "WorkPerfectCard", PetItem.WorkPerfectTime)
                    PetItem.CharmValue = ControllerExitGame.GetAttrSafe(PetActorRef, "CharmValue", PetItem.CharmValue)
                    PetItem.BaseWorkGold = ControllerExitGame.GetAttrSafe(PetActorRef, "BaseWorkGold", PetItem.BaseWorkGold)
                    PetItem.BaseWorkExp = ControllerExitGame.GetAttrSafe(PetActorRef, "BaseWorkExp", PetItem.BaseWorkExp)
                    PetItem.IsSupremeArea = ControllerExitGame.GetAttrSafe(PetActorRef, "IsSupremeArea", PetItem.IsSupremeArea)
                    PetItem.WorkingLevel = ControllerExitGame.GetAttrSafe(PetActorRef, "WorkingLevel", PetItem.WorkingLevel)
                    PetItem.GoldRate = ControllerExitGame.GetAttrSafe(PetActorRef, "GoldRate", PetItem.GoldRate)
                    PetItem.ExpRate = ControllerExitGame.GetAttrSafe(PetActorRef, "ExpRate", PetItem.ExpRate)
                    PetItem.NameCount = ControllerExitGame.GetAttrSafe(PetActorRef, "NameCount", PetItem.NameCount)
                    -- 【G0】导出宠物扩展数据（词条 / 转生 / 图鉴等），随宠物存档一起持久化
                    local okPersist, PetPersist = pcall(require, "Script.Common.Utils.PetPersist")
                    if okPersist and type(PetPersist) == "table" and type(PetPersist.Export) == "function" then
                        local exportedExtra = PetPersist.Export(PetActorRef)
                        if type(exportedExtra) == "table" then
                            PetItem.PetExtra = exportedExtra
                        end
                    end
                else
                    --[[ output log disabled ]]
                end
                table.insert(PetDataSave, PetItem)
                --[[ output log disabled ]]
            else
                --[[ output log disabled ]]
            end
        end
    else
        --[[ output log disabled ]]
    end
    mergedData["PetData"] = PetDataSave

    local chenHaoData = {} -- 称号与相关解锁状态的纯 Lua 数据
    if Controller.ChenHaoShuJu then
        --[[ output log disabled ]]
        chenHaoData.YueKa = Controller.ChenHaoShuJu.YueKa == true
        chenHaoData.PaiHangBan = false -- 排行榜称号是当前榜单动态资格，不写入永久存档。
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
        chenHaoData.YueKa = false
        chenHaoData.PaiHangBan = false
    end
    mergedData["ChenHaoShuJu"] = chenHaoData

    local coinShopData = {} -- 金币商城限购状态纯 Lua 数据
    if Controller.CoinShop then
        --[[ output log disabled ]]
        coinShopData.CWJJB = Controller.CoinShop.CWJJB or 0
        coinShopData.CWQLK = Controller.CoinShop.CWQLK or 0
        coinShopData.DJJYK = Controller.CoinShop.DJJYK or 0
    else
        --[[ output log disabled ]]
        coinShopData.CWJJB = 0
        coinShopData.CWQLK = 0
        coinShopData.DJJYK = 0
    end
    mergedData["CoinShop"] = coinShopData

    local offlineIncomeData = type(mergedData.OfflineIncome) == "table" and mergedData.OfflineIncome or {} -- 按签到模板风格保存离线收益时间，保留已有扩展字段
    local playerAttributes = type(mergedData.PlayerAttributes) == "table" and mergedData.PlayerAttributes or {} -- 统一存档中的玩家属性快照
    local playerExitTime = tonumber(playerAttributes.ExitTime) -- 玩家属性表中的退出时间戳
    local archivedExitTime = tonumber(offlineIncomeData.ExitTime) -- 顶层离线收益表中的旧退出时间戳
    if playerExitTime and playerExitTime > 0 then
        offlineIncomeData.ExitTime = playerExitTime
        --[[ output log disabled ]]
    elseif archivedExitTime and archivedExitTime > 0 then
        offlineIncomeData.ExitTime = archivedExitTime
        --[[ output log disabled ]]
    else
        offlineIncomeData.ExitTime = 0
        --[[ output log disabled ]]
    end
    local playerOfflineIncomeTime = tonumber(playerAttributes.OfflineIncomeTime) -- 玩家属性表中的离线收益时长
    local archivedOfflineIncomeTime = tonumber(offlineIncomeData.OfflineIncomeTime) -- 顶层离线收益表中的旧时长
    if playerOfflineIncomeTime and playerOfflineIncomeTime >= 0 then
        offlineIncomeData.OfflineIncomeTime = playerOfflineIncomeTime
    elseif archivedOfflineIncomeTime and archivedOfflineIncomeTime >= 0 then
        offlineIncomeData.OfflineIncomeTime = archivedOfflineIncomeTime
    else
        offlineIncomeData.OfflineIncomeTime = 0
    end
    mergedData["OfflineIncome"] = offlineIncomeData
    --[[ output log disabled ]]

    local oasisPetPurchaseFlags = tonumber(Controller._oasisPetPurchaseFlags) or tonumber(mergedData.OasisPetPurchaseFlags) or 0 -- 三只绿洲币宠物的永久购买标记位
    mergedData["OasisPetPurchaseFlags"] = oasisPetPurchaseFlags
    --[[ output log disabled ]]

    local firstAdoptPetValue = Controller.FirstAdoptPet -- 首次领养宠物标记
    if firstAdoptPetValue == nil then
        firstAdoptPetValue = true
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    mergedData["FirstAdoptPet"] = firstAdoptPetValue
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return true, mergedData
end

--- 去重收集控制器名下的全部宠物 Actor，供玩家退出时统一销毁。
--- @param Controller userdata 玩家控制器
--- @return table petActors 去重后的宠物 Actor 列表
local function CollectControllerPetActors(Controller)
    local petActors = {} -- 去重后的宠物 Actor 列表
    local seenActors = {} -- 已收集 Actor 的字符串键，避免同一宠物被多张表重复收集

    --- 收集单个宠物 Actor，空值或重复项直接跳过。
    --- @param petActor AActor|nil 待收集的宠物 Actor
    --- @return nil 无返回值
    local function CollectPetActor(petActor)
        if not petActor then
            return
        end
        local actorKey = tostring(petActor) -- 当前宠物 Actor 的去重键
        if seenActors[actorKey] then
            return
        end
        seenActors[actorKey] = true
        petActors[#petActors + 1] = petActor
    end

    if Controller.PetDataArr then
        for petIndex = 1, #Controller.PetDataArr do
            CollectPetActor(Controller.PetDataArr[petIndex])
        end
    end
    if Controller.PetDataStrct then
        for petIndex = 1, #Controller.PetDataStrct do
            local petItem = Controller.PetDataStrct[petIndex] -- 当前宠物存档结构记录
            CollectPetActor(petItem and petItem.PetActor or nil)
        end
    end
    if Controller.WarehouseData then
        for warehouseIndex = 1, #Controller.WarehouseData do
            local warehouseItem = Controller.WarehouseData[warehouseIndex] -- 当前仓库宠物记录
            CollectPetActor(warehouseItem and warehouseItem.PetActor or nil)
        end
    end
    CollectPetActor(Controller._currentPetActor)
    CollectPetActor(Controller._ActiveCarePetActor)
    CollectPetActor(Controller._AreaCarePetActor)
    return petActors
end

--- 清空控制器上的宠物数组，避免销毁后仍保留失效 Actor 引用。
--- @param arrayValue table|userdata|nil 待清空的宠物数组
--- @param arrayName string 日志中使用的数组名称
--- @return boolean 是否清空成功
local function ClearPetArray(arrayValue, arrayName)
    if not arrayValue then
        return true
    end
    local clearSucceeded = true -- 当前数组是否完整清空
    while #arrayValue > 0 do
        local removeOk, removeError = pcall(function() -- 当前首项移除结果与错误信息
            if arrayValue.RemoveAt then
                arrayValue:RemoveAt(1)
            else
                table.remove(arrayValue, 1)
            end
        end)
        if removeOk then
            -- 继续清理下一项
        else
            clearSucceeded = false
            ugcprint("【ControllerExitGame+ClearPetArray】错误: 宠物数组清理失败, arrayName=" .. tostring(arrayName) .. ", Error=" .. tostring(removeError))
            break
        end
    end
    return clearSucceeded
end

--- 服务端销毁指定玩家名下的全部宠物 Actor。
--- 宠物是以玩家控制器/玩家状态为上下文生成的独立复制 Actor，玩家 Pawn 销毁不会带它们一起消失；
--- 必须在服务端显式销毁，客户端才会同步移除，避免玩家退出后其他玩家仍能看到残留宠物。
--- 调用时机必须晚于最终存档：存档合并会读取宠物 Actor 上的实时属性。
--- @param Controller userdata 玩家控制器
--- @param Reason string 销毁原因，仅用于日志
--- @return boolean 是否全部销毁成功
--- @return number destroyedCount 实际销毁数量
function ControllerExitGame.DestroyPlayerPets(Controller, Reason)
    local destroyReason = tostring(Reason or "Unknown") -- 本次宠物销毁原因
    local hasAuthority = Controller and Controller:HasAuthority() or false -- 当前控制器是否位于服务端权威端
    if not hasAuthority then
        ugcprint("【ControllerExitGame+DestroyPlayerPets】分支: 非服务端或控制器无效，跳过宠物销毁, Reason=" .. destroyReason)
        return false, 0
    end

    local petActors = CollectControllerPetActors(Controller) -- 本轮待销毁的去重宠物 Actor
    local destroyedCount = 0 -- 成功销毁的宠物数量
    local failedCount = 0 -- 销毁失败的宠物数量
    if #petActors > 0 then
        local cleanSlotOk, cleanSlotError = pcall(function() -- 清洗位回收保护执行结果与错误信息
            local CleanPetSlotManager = require("Script.Common.Utils.CleanPetSlotManager") -- 清洗位占用管理模块
            CleanPetSlotManager.ReleaseByController(Controller, "DestroyPlayerPets:" .. destroyReason)
        end)
        if not cleanSlotOk then
            ugcprint("【ControllerExitGame+DestroyPlayerPets】错误: 清洗位回收失败, Error=" .. tostring(cleanSlotError) .. ", Reason=" .. destroyReason)
        end
        for petIndex = 1, #petActors do
            local petActor = petActors[petIndex] -- 当前待销毁的宠物 Actor
            local destroyOk, destroyError = pcall(function() -- 当前宠物 Actor 销毁结果与错误信息
                UGCActorComponentUtility.DestroyActor(petActor)
            end)
            if destroyOk then
                destroyedCount = destroyedCount + 1
            else
                failedCount = failedCount + 1
                ugcprint("【ControllerExitGame+DestroyPlayerPets】错误: 宠物销毁失败, Pet=" .. tostring(petActor) .. ", Error=" .. tostring(destroyError) .. ", Reason=" .. destroyReason)
            end
        end
    end

    -- 销毁完成后清理运行时 Actor 引用，防止控制器后续流程再访问已销毁的宠物。
    -- PetDataStrct 必须保留：最终存档若首次失败会重试，合并存档仍需要这份结构数组，清空会导致重试写出空宠物存档。
    ClearPetArray(Controller.PetDataArr, "PetDataArr")
    ClearPetArray(Controller.WarehouseData, "WarehouseData")
    Controller._currentPetActor = nil
    Controller._ActiveCarePetActor = nil
    Controller._AreaCarePetActor = nil

    ugcprint("【ControllerExitGame+DestroyPlayerPets】关键数据: Destroyed=" .. tostring(destroyedCount) .. ", Failed=" .. tostring(failedCount) .. ", Reason=" .. destroyReason)
    return failedCount == 0, destroyedCount
end

--- 统一最终存档：一次读取完整存档，合并 Pawn 属性与 Controller 数据，并且只提交一次保存。
--- @param Controller userdata 玩家控制器
--- @param PlayerPawn userdata|nil 玩家 Pawn
--- @param Reason string 最终保存原因
--- @return boolean 是否最终保存成功
--- @return string 结果说明
function ControllerExitGame.SaveAllPlayerArchive(Controller, PlayerPawn, Reason, IsSnapshot)
    local saveReason = tostring(Reason or "Unknown") -- 本次统一最终存档原因
    local isSnapshot = IsSnapshot == true -- 是否为运行期进度快照：不占用最终存档状态，玩家真正退出时仍需一次正式存档
    local hasAuthority = Controller and Controller:HasAuthority() or false -- Controller 当前是否具有服务端权限
    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】入口: Controller=" .. tostring(Controller) .. ", PlayerPawn=" .. tostring(PlayerPawn) .. ", Reason=" .. tostring(saveReason) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", IsSnapshot=" .. tostring(isSnapshot))
    if Controller then
        if hasAuthority then
            ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 服务端执行统一最终存档")
            local playerUID = UGCGameSystem.GetUIDByPlayerController(Controller) -- 当前控制器对应的玩家 UID
            local uidKey = playerUID and tostring(playerUID) or nil -- UID 级状态表使用的字符串键
            if not playerUID then
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】错误: 无法获取玩家UID, Controller=" .. tostring(Controller) .. ", PlayerPawn=" .. tostring(PlayerPawn))
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】=== [统一最终存档]完毕：失败 ===")
                return false, "无法获取玩家UID"
            else
                --[[ output log disabled ]]
            end
            local currentState = ArchiveSaveStates[uidKey] -- 当前 UID 的最终存档幂等状态
            if currentState == "Saved" then
                --[[ output log disabled ]]
                --[[ output log disabled ]]
                return true, "已最终保存，跳过重复写档"
            elseif currentState ~= nil then
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 当前存在存档操作，跳过并发最终写档, state=" .. tostring(currentState))
                return false, "当前存在存档操作: " .. tostring(currentState)
            else
                ArchiveSaveStates[uidKey] = "Saving"
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 设置UID存档状态为Saving, UID=" .. tostring(playerUID))
            end

            local preparedExitTime = TimeUtils.GetCurrentTimeSec() -- 本次最终存档预写的服务器退出时间戳
            local exitTimePrepared = preparedExitTime > 0 and PlayerExitGame.SetCachedPlayerAttribute(playerUID, "ExitTime", preparedExitTime) or false -- Pawn 已失效时使用的退出时间缓存写入结果
            ugcprint("【ControllerExitGame+SaveAllPlayerArchive】关键数据: UID=" .. tostring(playerUID) .. ", preparedExitTime=" .. tostring(preparedExitTime) .. ", exitTimePrepared=" .. tostring(exitTimePrepared) .. ", PlayerPawn=" .. tostring(PlayerPawn))
            if not exitTimePrepared then
                ArchiveSaveStates[uidKey] = nil
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】错误: 无法准备有效ExitTime，停止保存以免用0覆盖有效离线起点")
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】=== [统一最终存档]完毕：失败 ===")
                return false, "退出时间准备失败"
            end

            local saveSucceeded = false -- 本次 SavePlayerArchiveData 是否返回成功
            local failureReason = "未知失败" -- 本次统一最终存档失败原因
            local workOk, workError = pcall(function() -- 统一读取、合并和保存流程执行结果
                local PlayerData = UGCPlayerStateSystem.GetPlayerArchiveData(playerUID) -- 服务端读取到的完整玩家存档
                if PlayerData then
                    --[[ output log disabled ]]
                else
                    PlayerData = {}
                    --[[ output log disabled ]]
                end
                local attrMerged, mergedWithAttributes = PlayerExitGame.MergePlayerAttributes(PlayerData, PlayerPawn, playerUID, saveReason) -- 属性合并结果和存档表
                if attrMerged then
                    PlayerData = mergedWithAttributes
                    --[[ output log disabled ]]
                else
                    failureReason = "玩家属性合并失败"
                    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 玩家属性合并失败，不提交存档")
                    return
                end
                local controllerMerged, mergedAllData = MergeControllerData(PlayerData, Controller) -- Controller 数据合并结果和最终存档表
                if controllerMerged then
                    PlayerData = mergedAllData
                    --[[ output log disabled ]]
                else
                    failureReason = "Controller数据合并失败"
                    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: Controller数据合并失败，不提交存档")
                    return
                end
                -- 【项3】跨局背包快照合并：把当前 V2 背包内容写入存档 PlayerBackpack 字段（失败只记日志，不阻断最终存档）
                local BackpackArchiveHelper = require("Script.Common.Utils.BackpackArchiveHelper") -- 背包跨局持久化模块
                local backpackMergeOk = BackpackArchiveHelper.MergeBackpackIntoArchive(PlayerData, PlayerPawn, playerUID, saveReason)
                if backpackMergeOk then
                    --[[ output log disabled ]]
                else
                    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 背包快照合并未执行，保留存档既有PlayerBackpack, UID=" .. tostring(playerUID))
                end
                -- 【BUG4】跨局匿名状态落库：把本局排行榜实际生效的匿名上榜设置写进存档（失败只记日志，不阻断最终存档）
                local RankPrivacyHelper = require("Script.Common.Utils.RankPrivacyHelper") -- 排行榜匿名状态跨局持久化模块
                local privacyCaptured = RankPrivacyHelper.CaptureIntoArchive(PlayerData, Controller) -- 匿名状态落库结果
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】数据: RankPrivacyCaptured=" .. tostring(privacyCaptured) .. ", UID=" .. tostring(playerUID) .. ", Key=" .. tostring(RankPrivacyHelper.ARCHIVE_KEY) .. ", Value=" .. tostring(PlayerData[RankPrivacyHelper.ARCHIVE_KEY]))
                local savedPlayerAttributes = type(PlayerData.PlayerAttributes) == "table" and PlayerData.PlayerAttributes or {} -- 合并后待保存的玩家属性表
                local savedOfflineIncome = type(PlayerData.OfflineIncome) == "table" and PlayerData.OfflineIncome or {} -- 合并后待保存的离线收益表
                local savedPetData = type(PlayerData.PetData) == "table" and PlayerData.PetData or {} -- 合并后待保存的宠物数据表
                local firstSavedPet = savedPetData[1] or {} -- 用于退出日志核对的第一只宠物存档
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】提交前数据: UID=" .. tostring(playerUID) .. ", PlayerAttributes.ExitTime=" .. tostring(savedPlayerAttributes.ExitTime) .. ", OfflineIncome.ExitTime=" .. tostring(savedOfflineIncome.ExitTime) .. ", OfflineIncomeTime=" .. tostring(savedOfflineIncome.OfflineIncomeTime) .. ", PetCount=" .. tostring(#savedPetData) .. ", FirstPetBehavior=" .. tostring(firstSavedPet.Behavior) .. ", FirstPetWorkCount=" .. tostring(firstSavedPet.WorkCount))
                local saveResult = UGCPlayerStateSystem.SavePlayerArchiveData(playerUID, PlayerData) -- 唯一一次最终存档提交结果
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】提交结果: UID=" .. tostring(playerUID) .. ", SavePlayerArchiveDataResult=" .. tostring(saveResult))
                if saveResult == false then
                    failureReason = "SavePlayerArchiveData明确返回false"
                    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 最终存档接口明确返回false，判定提交失败")
                else
                    saveSucceeded = true
                    failureReason = ""
                    if saveResult == true then
                        --[[ output log disabled ]]
                    else
                        ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 官方接口无返回值且保护调用未报错，提交调用完成；持久化结果需后续读档验证")
                    end
                end
            end)
            if not workOk then
                failureReason = tostring(workError)
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】错误: " .. tostring(workError))
            else
                --[[ output log disabled ]]
            end
            if saveSucceeded then
                if isSnapshot then
                    ArchiveSaveStates[uidKey] = nil -- 进度快照不占用最终存档状态，玩家真正退出时仍需一次正式存档
                    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 进度快照提交完成，保留属性缓存与最终存档资格, UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(saveReason))
                    return true, "进度快照提交完成"
                end
                ArchiveSaveStates[uidKey] = "Saved"
                --[[ output log disabled ]]
                PlayerExitGame.ClearCachedPlayerAttributes(playerUID)
                --[[ output log disabled ]]
                --[[ output log disabled ]]
                return true, "存档提交调用完成，持久化需后续读档验证"
            else
                ArchiveSaveStates[uidKey] = nil
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 保存失败，清除Saving状态并保留属性缓存以供DS兜底")
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】=== [统一最终存档]完毕：失败 ===")
                return false, failureReason
            end
        else
            --[[ output log disabled ]]
            --[[ output log disabled ]]
            return false, "客户端不执行存档"
        end
    else
        --[[ output log disabled ]]
        ugcprint("【ControllerExitGame+SaveAllPlayerArchive】=== [统一最终存档]完毕：失败 ===")
        return false, "Controller为空"
    end
end

--- 服务端把全部在线玩家的当前进度落盘一次，兜住 DS 进程异常中断（崩溃 / 被回收）导致的整局进度丢失。
--- 与最终存档的区别：复用同一套合并与提交链路，但不占用 Saved 状态、不清属性缓存，玩家真正退出时仍会执行一次正式存档。
--- @param Reason string|nil 本次进度快照原因
--- @return number 成功提交进度快照的玩家数
--- @return number 本次实际尝试快照的玩家数
function ControllerExitGame.SnapshotAllOnlinePlayers(Reason)
    local snapshotReason = tostring(Reason or "ProgressSnapshot") -- 本次进度快照原因
    local controllers = ControllerExitGame.GetConnectedControllersSnapshot() -- 本次参与快照的在线控制器快照
    local nowSeconds = TimeUtils.GetCurrentTimeSec() -- 本次快照的服务器时间戳
    local savedCount = 0 -- 成功提交进度快照的玩家数
    local attemptedCount = 0 -- 本次实际尝试快照的玩家数
    for controllerIndex = 1, #controllers do
        local controller = controllers[controllerIndex] -- 当前遍历的玩家控制器
        local controllerValid = controller and UGCObjectUtility.IsObjectValid(controller) or false -- 当前控制器是否仍有效
        if controllerValid and controller:HasAuthority() then
            local playerUID = UGCGameSystem.GetUIDByPlayerController(controller) -- 当前控制器对应的玩家 UID
            local uidKey = playerUID and tostring(playerUID) or nil -- 节流表使用的 UID 字符串键
            if uidKey then
                local lastSnapshotAt = tonumber(SnapshotThrottleSeconds[uidKey]) or 0 -- 该玩家上次进度快照时间戳
                local elapsedSinceLastSnapshot = nowSeconds > 0 and lastSnapshotAt > 0 and (nowSeconds - lastSnapshotAt) or SNAPSHOT_MIN_INTERVAL_SECONDS -- 距上次快照的秒数；任一时间戳无效时按已到期处理，避免时间未就绪时永远不快照
                if elapsedSinceLastSnapshot >= SNAPSHOT_MIN_INTERVAL_SECONDS then
                    if nowSeconds > 0 then
                        SnapshotThrottleSeconds[uidKey] = nowSeconds
                    end
                    attemptedCount = attemptedCount + 1
                    local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(controller) -- 当前控制器关联的 Pawn，快照时可能已失效
                    local callOk, snapshotOk, snapshotMessage = pcall(ControllerExitGame.SaveAllPlayerArchive, controller, playerPawn, snapshotReason, true) -- 单玩家进度快照结果
                    if callOk and snapshotOk then
                        savedCount = savedCount + 1
                    else
                        ugcprint("【ControllerExitGame+SnapshotAllOnlinePlayers】分支: 单个玩家进度快照未成功，继续处理其他玩家, UID=" .. tostring(playerUID) .. ", SnapshotOk=" .. tostring(snapshotOk) .. ", Message=" .. tostring(snapshotMessage))
                    end
                end
            end
        end
    end
    return savedCount, attemptedCount
end

--- 兼容旧调用名称，内部统一进入一次性最终存档函数。
--- @param Controller userdata 玩家控制器
--- @return boolean 是否保存成功
function ControllerExitGame.SaveControllerArchive(Controller)
    --[[ output log disabled ]]
    local PlayerPawn = Controller and UGCGameSystem.GetPlayerPawnByPlayerController(Controller) or nil -- 控制器当前关联的 Pawn
    local saveResult, saveReason = ControllerExitGame.SaveAllPlayerArchive(Controller, PlayerPawn, "SaveControllerArchive") -- 统一最终存档结果与说明
    --[[ output log disabled ]]
    if saveResult then
        --[[ output log disabled ]]
    else
        ugcprint("【ControllerExitGame+SaveControllerArchive】分支: 统一最终存档失败")
    end
    ugcprint("【ControllerExitGame+SaveControllerArchive】=== [兼容控制器存档调用]完毕：" .. (saveResult and "成功" or "失败") .. " ===")
    return saveResult
end

--- 模式事件兼容入口，直接调用统一最终存档函数。
--- @param ... any 模式事件透传参数
--- @return boolean 是否保存成功
function ControllerExitGame:Execute(...)
    --[[ output log disabled ]]
    local Controller = self.Controller -- 模式事件传入的玩家控制器
    local PlayerPawn = Controller and UGCGameSystem.GetPlayerPawnByPlayerController(Controller) or nil -- 控制器当前关联的玩家 Pawn
    --[[ output log disabled ]]
    if Controller then
        if Controller:HasAuthority() then
            --[[ output log disabled ]]
            -- 离线先走与点击离开按钮相同的设施注销路径，人数归零时由设施自身停止运动。
            local rideCleanupOk = RideOccupancyManager.RemovePlayerFromAllRides(Controller, "ControllerExitGame")
            --[[ output log disabled ]]
            local saveResult, saveReason = ControllerExitGame.SaveAllPlayerArchive(Controller, PlayerPawn, "ControllerExitGameModeEvent") -- 最终存档结果与说明
            --[[ output log disabled ]]
            -- 存档完成后统一销毁该玩家名下宠物：宠物是独立复制 Actor，不随 Pawn 销毁，必须服务端显式销毁才对所有客户端生效。
            local petsDestroyedOk, destroyedPetCount = ControllerExitGame.DestroyPlayerPets(Controller, "ControllerExitGameModeEvent") -- 宠物销毁结果与实际销毁数量
            ugcprint("【ControllerExitGame+Execute】关键数据: 宠物销毁OK=" .. tostring(petsDestroyedOk) .. ", 数量=" .. tostring(destroyedPetCount))
            ugcprint("【ControllerExitGame+Execute】=== [处理控制器退出存档]完毕：" .. (saveResult and "成功" or "失败") .. " ===")
            return saveResult
        else
            --[[ output log disabled ]]
        end
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    return false
end

return ControllerExitGame
