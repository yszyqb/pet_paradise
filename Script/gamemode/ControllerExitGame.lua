local ControllerExitGame = {
    Controller = {}, -- 模式事件传入的玩家控制器引用
}

local PlayerExitGame = require("Script.gamemode.PlayerExitGame") -- 玩家 Pawn 属性快照与合并模块
local RideOccupancyManager = require("Script.Common.Ride.RideOccupancyManager") -- 游乐设施乘员登记与离线清理
local ArchiveSaveStates = {} -- UID 级最终存档幂等状态表，值为 Saving 或 Saved
local ConnectedControllers = {} -- 服务端当前有效玩家控制器列表，供持久 GameState 在 DS 关闭前统一保存

--- 重置玩家本轮最终存档幂等状态，避免同一 UID 重连后沿用上一控制器的 Saved 状态。
--- @param playerUID number|string 玩家 UID
--- @param reason string 重置原因
--- @return boolean 是否完成重置
function ControllerExitGame.ResetPlayerArchiveSaveState(playerUID, reason)
    ugcprint("【ControllerExitGame+ResetPlayerArchiveSaveState】=== 开始[重置最终存档状态] ===")
    local resetReason = tostring(reason or "Unknown") -- 本次重置最终存档状态的原因
    local uidNumber = tonumber(playerUID) -- 可转换为数值的玩家 UID，用于排除尚未就绪的 0
    local uidKey = playerUID and tostring(playerUID) or nil -- 状态表使用的统一 UID 字符串键
    local previousState = uidKey and ArchiveSaveStates[uidKey] or nil -- 重置前的最终存档状态
    local uidReady = uidKey ~= nil and uidKey ~= "" and (uidNumber == nil or uidNumber > 0) -- UID 是否已经是可用于存档的有效值
    ugcprint("【ControllerExitGame+ResetPlayerArchiveSaveState】数据: playerUID=" .. tostring(playerUID) .. ", uidNumber=" .. tostring(uidNumber) .. ", uidKey=" .. tostring(uidKey) .. ", uidReady=" .. tostring(uidReady) .. ", previousState=" .. tostring(previousState) .. ", reason=" .. resetReason)
    if uidReady then
        ArchiveSaveStates[uidKey] = nil
        ugcprint("【ControllerExitGame+ResetPlayerArchiveSaveState】分支: UID有效，已清除旧最终存档状态")
        ugcprint("【ControllerExitGame+ResetPlayerArchiveSaveState】=== [重置最终存档状态]完毕：成功 ===")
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
    ugcprint("【ControllerExitGame+RegisterConnectedController】=== 开始[注册在线控制器] ===")
    local hasAuthority = Controller and Controller:HasAuthority() or false -- 当前控制器是否具有服务端权限
    local alreadyRegistered = false -- 当前控制器是否已在在线列表中
    ugcprint("【ControllerExitGame+RegisterConnectedController】数据: Controller=" .. tostring(Controller) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", beforeCount=" .. tostring(#ConnectedControllers))
    if Controller and hasAuthority then
        ugcprint("【ControllerExitGame+RegisterConnectedController】分支: 服务端控制器有效，开始清理并查重")
        for controllerIndex = #ConnectedControllers, 1, -1 do
            local connectedController = ConnectedControllers[controllerIndex] -- 当前遍历的在线控制器引用
            local isValid = connectedController and UGCObjectUtility.IsObjectValid(connectedController) or false -- 当前在线控制器引用是否仍有效
            ugcprint("【ControllerExitGame+RegisterConnectedController】数据: controllerIndex=" .. tostring(controllerIndex) .. ", connectedController=" .. tostring(connectedController) .. ", isValid=" .. tostring(isValid))
            if not isValid then
                table.remove(ConnectedControllers, controllerIndex)
                ugcprint("【ControllerExitGame+RegisterConnectedController】分支: 移除失效控制器引用")
            elseif connectedController == Controller then
                alreadyRegistered = true
                ugcprint("【ControllerExitGame+RegisterConnectedController】分支: 当前控制器已注册")
            else
                ugcprint("【ControllerExitGame+RegisterConnectedController】分支: 保留其他有效控制器")
            end
        end
        if alreadyRegistered then
            ugcprint("【ControllerExitGame+RegisterConnectedController】分支: 跳过重复插入")
        else
            table.insert(ConnectedControllers, Controller)
            ugcprint("【ControllerExitGame+RegisterConnectedController】分支: 已加入在线控制器列表")
        end
        ugcprint("【ControllerExitGame+RegisterConnectedController】数据: afterCount=" .. tostring(#ConnectedControllers))
        ugcprint("【ControllerExitGame+RegisterConnectedController】=== [注册在线控制器]完毕：成功 ===")
        return true
    elseif Controller then
        ugcprint("【ControllerExitGame+RegisterConnectedController】分支: 客户端不注册服务端在线控制器")
    else
        ugcprint("【ControllerExitGame+RegisterConnectedController】分支: Controller为空")
    end
    ugcprint("【ControllerExitGame+RegisterConnectedController】=== [注册在线控制器]完毕：失败 ===")
    return false
end

--- 从服务端在线列表移除指定玩家控制器。
--- @param Controller userdata 玩家控制器
--- @return boolean 是否找到并移除
function ControllerExitGame.UnregisterConnectedController(Controller)
    ugcprint("【ControllerExitGame+UnregisterConnectedController】=== 开始[注销在线控制器] ===")
    local removed = false -- 是否已从在线列表移除目标控制器
    ugcprint("【ControllerExitGame+UnregisterConnectedController】数据: Controller=" .. tostring(Controller) .. ", beforeCount=" .. tostring(#ConnectedControllers))
    for controllerIndex = #ConnectedControllers, 1, -1 do
        local connectedController = ConnectedControllers[controllerIndex] -- 当前遍历的在线控制器引用
        local isValid = connectedController and UGCObjectUtility.IsObjectValid(connectedController) or false -- 当前在线控制器引用是否仍有效
        if connectedController == Controller then
            table.remove(ConnectedControllers, controllerIndex)
            removed = true
            ugcprint("【ControllerExitGame+UnregisterConnectedController】分支: 已移除目标控制器, controllerIndex=" .. tostring(controllerIndex))
        elseif not isValid then
            table.remove(ConnectedControllers, controllerIndex)
            ugcprint("【ControllerExitGame+UnregisterConnectedController】分支: 同步移除失效控制器, controllerIndex=" .. tostring(controllerIndex))
        else
            ugcprint("【ControllerExitGame+UnregisterConnectedController】分支: 保留其他有效控制器, controllerIndex=" .. tostring(controllerIndex))
        end
    end
    ugcprint("【ControllerExitGame+UnregisterConnectedController】数据: removed=" .. tostring(removed) .. ", afterCount=" .. tostring(#ConnectedControllers))
    if removed then
        ugcprint("【ControllerExitGame+UnregisterConnectedController】=== [注销在线控制器]完毕：成功 ===")
    else
        ugcprint("【ControllerExitGame+UnregisterConnectedController】=== [注销在线控制器]完毕：未找到目标 ===")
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
    ugcprint("【ControllerExitGame+GetPlayerArchiveSaveState】=== 开始[读取最终存档状态] ===")
    ugcprint("【ControllerExitGame+GetPlayerArchiveSaveState】数据: playerUID=" .. tostring(playerUID))
    if playerUID then
        local uidKey = tostring(playerUID) -- 统一后的 UID 字符串键
        local saveState = ArchiveSaveStates[uidKey] -- 当前玩家最终存档状态
        if saveState then
            ugcprint("【ControllerExitGame+GetPlayerArchiveSaveState】分支: 找到存档状态, saveState=" .. tostring(saveState))
        else
            ugcprint("【ControllerExitGame+GetPlayerArchiveSaveState】分支: 尚无存档状态")
        end
        ugcprint("【ControllerExitGame+GetPlayerArchiveSaveState】=== [读取最终存档状态]完毕：成功 ===")
        return saveState
    else
        ugcprint("【ControllerExitGame+GetPlayerArchiveSaveState】分支: playerUID无效")
        ugcprint("【ControllerExitGame+GetPlayerArchiveSaveState】=== [读取最终存档状态]完毕：失败 ===")
        return nil
    end
end

--- 判断 UID 是否已完成最终存档。
--- @param playerUID number|string 玩家 UID
--- @return boolean 是否已保存
function ControllerExitGame.IsPlayerArchiveSaved(playerUID)
    ugcprint("【ControllerExitGame+IsPlayerArchiveSaved】=== 开始[判断最终存档状态] ===")
    local saveState = ControllerExitGame.GetPlayerArchiveSaveState(playerUID) -- 当前 UID 最终存档状态
    local isSaved = saveState == "Saved" -- 当前 UID 是否已完成最终存档
    ugcprint("【ControllerExitGame+IsPlayerArchiveSaved】数据: playerUID=" .. tostring(playerUID) .. ", saveState=" .. tostring(saveState) .. ", isSaved=" .. tostring(isSaved))
    if isSaved then
        ugcprint("【ControllerExitGame+IsPlayerArchiveSaved】分支: 已最终保存")
    else
        ugcprint("【ControllerExitGame+IsPlayerArchiveSaved】分支: 尚未最终保存")
    end
    ugcprint("【ControllerExitGame+IsPlayerArchiveSaved】=== [判断最终存档状态]完毕：成功 ===")
    return isSaved
end

--- 安全读取宠物运行时属性，读取失败时使用结构体中的旧值。
--- @param owner userdata 属性持有者
--- @param attrName string 属性名
--- @param defaultValue number 默认值
--- @return number 属性值
function ControllerExitGame.GetAttrSafe(owner, attrName, defaultValue)
    ugcprint("【ControllerExitGame+GetAttrSafe】=== 开始[安全读取宠物属性] ===")
    local fallbackValue = tonumber(defaultValue) or 0 -- 属性读取失败时使用的默认数值
    ugcprint("【ControllerExitGame+GetAttrSafe】数据: owner=" .. tostring(owner) .. ", attrName=" .. tostring(attrName) .. ", defaultValue=" .. tostring(fallbackValue))
    if owner and attrName then
        ugcprint("【ControllerExitGame+GetAttrSafe】分支: 参数有效，尝试读取属性")
        local readOk, valueOrError = pcall(function() -- 属性读取执行结果及属性值或错误信息
            if UE.IsValid(owner) then
                ugcprint("【ControllerExitGame+GetAttrSafe】分支: 属性持有者有效")
                return UGCAttributeSystem.GetGameAttributeValue(owner, attrName)
            else
                ugcprint("【ControllerExitGame+GetAttrSafe】分支: 属性持有者已失效")
                return nil
            end
        end)
        if readOk and valueOrError ~= nil then
            local attributeValue = tonumber(valueOrError) or fallbackValue -- 转换后的宠物属性值
            ugcprint("【ControllerExitGame+GetAttrSafe】数据: attributeValue=" .. tostring(attributeValue))
            ugcprint("【ControllerExitGame+GetAttrSafe】=== [安全读取宠物属性]完毕：成功 ===")
            return attributeValue
        elseif not readOk then
            ugcprint("【ControllerExitGame+GetAttrSafe】错误: " .. tostring(valueOrError))
        else
            ugcprint("【ControllerExitGame+GetAttrSafe】分支: 属性系统返回空值，使用默认值")
        end
    else
        ugcprint("【ControllerExitGame+GetAttrSafe】分支: owner或attrName无效，使用默认值")
    end
    ugcprint("【ControllerExitGame+GetAttrSafe】=== [安全读取宠物属性]完毕：使用默认值 ===")
    return fallbackValue
end

--- 从 WarehouseData 只读查找宠物的 UI3D、最新名称与纹理路径，不删除任何运行时数据。
--- @param Controller userdata 玩家控制器
--- @param PetActorRef userdata|nil 宠物 Actor
--- @return any UI3D 数据
--- @return string 仓库宠物名称
--- @return string 仓库宠物纹理路径
local function FindWarehousePetData(Controller, PetActorRef)
    ugcprint("【ControllerExitGame+FindWarehousePetData】=== 开始[查找仓库宠物数据] ===")
    local ui3dValue = "" -- 当前宠物的 3D UI 资源标识
    local warehouseName = "" -- 当前宠物在仓库中的最新名称
    local warehouseTexturePath = "" -- 当前宠物在仓库中的最新纹理路径
    ugcprint("【ControllerExitGame+FindWarehousePetData】数据: Controller=" .. tostring(Controller) .. ", PetActorRef=" .. tostring(PetActorRef) .. ", WarehouseData=" .. tostring(Controller and Controller.WarehouseData))
    if Controller and Controller.WarehouseData then
        ugcprint("【ControllerExitGame+FindWarehousePetData】分支: WarehouseData有效，开始只读遍历")
        for warehouseIndex = 1, #Controller.WarehouseData do
            local warehouseItem = Controller.WarehouseData[warehouseIndex] -- 当前遍历的仓库宠物记录
            if warehouseItem and warehouseItem.PetActor == PetActorRef then
                ui3dValue = warehouseItem.UI3D or ""
                warehouseName = warehouseItem.Name or ""
                warehouseTexturePath = warehouseItem.TexturePath or ""
                ugcprint("【ControllerExitGame+FindWarehousePetData】分支: 找到匹配仓库记录, Index=" .. tostring(warehouseIndex))
                break
            else
                ugcprint("【ControllerExitGame+FindWarehousePetData】分支: 当前仓库记录不匹配, Index=" .. tostring(warehouseIndex))
            end
        end
    else
        ugcprint("【ControllerExitGame+FindWarehousePetData】分支: WarehouseData为空")
    end
    ugcprint("【ControllerExitGame+FindWarehousePetData】数据: UI3D=" .. tostring(ui3dValue) .. ", warehouseName=" .. tostring(warehouseName) .. ", warehouseTexturePath=" .. tostring(warehouseTexturePath))
    ugcprint("【ControllerExitGame+FindWarehousePetData】=== [查找仓库宠物数据]完毕：成功 ===")
    return ui3dValue, warehouseName, warehouseTexturePath
end

--- 将 Controller 中的宠物、称号、金币商城和首次领养数据合并到完整存档表，不写档且不破坏运行时数据。
--- @param PlayerData table 完整玩家存档表
--- @param Controller userdata 玩家控制器
--- @return boolean 是否合并成功
--- @return table 合并后的存档表
local function MergeControllerData(PlayerData, Controller)
    ugcprint("【ControllerExitGame+MergeControllerData】=== 开始[合并控制器存档数据] ===")
    local mergedData = PlayerData or {} -- 统一最终存档使用的完整数据表
    local PetDataStrct = Controller.PetDataStrct -- 控制器持有的宠物结构数组
    local petCount = PetDataStrct and #PetDataStrct or 0 -- 当前需要序列化的宠物数量
    local PetDataSave = {} -- 即将写入存档的宠物纯 Lua 数据数组
    local archivedPetData = mergedData.PetData or {} -- 本次合并前读取到的旧宠物存档，用于 Actor 已失效时保留扩展属性
    ugcprint("【ControllerExitGame+MergeControllerData】数据: Controller=" .. tostring(Controller) .. ", PetDataStrct=" .. tostring(PetDataStrct) .. ", petCount=" .. tostring(petCount))
    if PetDataStrct then
        ugcprint("【ControllerExitGame+MergeControllerData】分支: PetDataStrct有效，开始序列化宠物")
        for petIndex = 1, petCount do
            local srcItem = PetDataStrct[petIndex] -- 当前宠物结构体数据
            if srcItem then
                ugcprint("【ControllerExitGame+MergeControllerData】分支: 当前宠物结构有效, petIndex=" .. tostring(petIndex))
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
                    Level = srcItem.Level or 1,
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
                }
                if PetActorRef then
                    ugcprint("【ControllerExitGame+MergeControllerData】分支: 宠物Actor有效，读取最新运行时属性")
                    PetItem.Hunger = ControllerExitGame.GetAttrSafe(PetActorRef, "Hunger", PetItem.Hunger)
                    PetItem.Cleanliness = ControllerExitGame.GetAttrSafe(PetActorRef, "Cleanliness", PetItem.Cleanliness)
                    PetItem.Mood = ControllerExitGame.GetAttrSafe(PetActorRef, "Mood", PetItem.Mood)
                    PetItem.HP = ControllerExitGame.GetAttrSafe(PetActorRef, "HP", PetItem.HP)
                    PetItem.Level = ControllerExitGame.GetAttrSafe(PetActorRef, "Level", PetItem.Level)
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
                else
                    ugcprint("【ControllerExitGame+MergeControllerData】分支: 宠物Actor为空，使用结构体快照并保留旧存档扩展属性")
                end
                table.insert(PetDataSave, PetItem)
                ugcprint("【ControllerExitGame+MergeControllerData】数据: petIndex=" .. tostring(petIndex) .. ", Name=" .. tostring(PetItem.Name) .. ", TexturePath=" .. tostring(PetItem.TexturePath) .. ", Level=" .. tostring(PetItem.Level) .. ", Hunger=" .. tostring(PetItem.Hunger) .. ", Behavior=" .. tostring(PetItem.Behavior) .. ", WorkCount=" .. tostring(PetItem.WorkCount) .. ", BaseWorkGold=" .. tostring(PetItem.BaseWorkGold) .. ", BaseWorkExp=" .. tostring(PetItem.BaseWorkExp) .. ", IsSupremeArea=" .. tostring(PetItem.IsSupremeArea) .. ", WorkingLevel=" .. tostring(PetItem.WorkingLevel))
            else
                ugcprint("【ControllerExitGame+MergeControllerData】分支: 当前宠物结构为空，跳过, petIndex=" .. tostring(petIndex))
            end
        end
    else
        ugcprint("【ControllerExitGame+MergeControllerData】分支: PetDataStrct为空，保存空宠物数组")
    end
    mergedData["PetData"] = PetDataSave

    local chenHaoData = {} -- 称号与相关解锁状态的纯 Lua 数据
    if Controller.ChenHaoShuJu then
        ugcprint("【ControllerExitGame+MergeControllerData】分支: ChenHaoShuJu有效，按蓝图结构固定字段复制")
        chenHaoData.YueKa = Controller.ChenHaoShuJu.YueKa == true
        chenHaoData.PaiHangBan = Controller.ChenHaoShuJu.PaiHangBan == true
        ugcprint("【ControllerExitGame+MergeControllerData】数据: ChenHaoShuJu.YueKa=" .. tostring(chenHaoData.YueKa) .. ", ChenHaoShuJu.PaiHangBan=" .. tostring(chenHaoData.PaiHangBan))
    else
        ugcprint("【ControllerExitGame+MergeControllerData】分支: ChenHaoShuJu为空，保存默认false")
        chenHaoData.YueKa = false
        chenHaoData.PaiHangBan = false
    end
    mergedData["ChenHaoShuJu"] = chenHaoData

    local coinShopData = {} -- 金币商城限购状态纯 Lua 数据
    if Controller.CoinShop then
        ugcprint("【ControllerExitGame+MergeControllerData】分支: CoinShop有效，复制商城状态")
        coinShopData.CWJJB = Controller.CoinShop.CWJJB or 0
        coinShopData.CWQLK = Controller.CoinShop.CWQLK or 0
        coinShopData.DJJYK = Controller.CoinShop.DJJYK or 0
    else
        ugcprint("【ControllerExitGame+MergeControllerData】分支: CoinShop为空，保存默认值")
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
        ugcprint("【ControllerExitGame+MergeControllerData】分支: 使用PlayerAttributes.ExitTime更新OfflineIncome")
    elseif archivedExitTime and archivedExitTime > 0 then
        offlineIncomeData.ExitTime = archivedExitTime
        ugcprint("【ControllerExitGame+MergeControllerData】分支: PlayerAttributes.ExitTime无效，保留OfflineIncome旧退出时间")
    else
        offlineIncomeData.ExitTime = 0
        ugcprint("【ControllerExitGame+MergeControllerData】分支: 无有效退出时间，保存ExitTime=0")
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
    ugcprint("【ControllerExitGame+MergeControllerData】数据: OfflineIncome.ExitTime=" .. tostring(offlineIncomeData.ExitTime) .. ", OfflineIncome.OfflineIncomeTime=" .. tostring(offlineIncomeData.OfflineIncomeTime))

    local oasisPetPurchaseFlags = tonumber(Controller._oasisPetPurchaseFlags) or tonumber(mergedData.OasisPetPurchaseFlags) or 0 -- 三只绿洲币宠物的永久购买标记位
    mergedData["OasisPetPurchaseFlags"] = oasisPetPurchaseFlags
    ugcprint("【ControllerExitGame+MergeControllerData】数据: OasisPetPurchaseFlags=" .. tostring(oasisPetPurchaseFlags))

    local firstAdoptPetValue = Controller.FirstAdoptPet -- 首次领养宠物标记
    if firstAdoptPetValue == nil then
        firstAdoptPetValue = true
        ugcprint("【ControllerExitGame+MergeControllerData】分支: FirstAdoptPet为空，使用默认值true")
    else
        ugcprint("【ControllerExitGame+MergeControllerData】分支: 使用Controller中的FirstAdoptPet")
    end
    mergedData["FirstAdoptPet"] = firstAdoptPetValue
    ugcprint("【ControllerExitGame+MergeControllerData】数据: PetCount=" .. tostring(#PetDataSave) .. ", CWJJB=" .. tostring(coinShopData.CWJJB) .. ", FirstAdoptPet=" .. tostring(firstAdoptPetValue))
    ugcprint("【ControllerExitGame+MergeControllerData】=== [合并控制器存档数据]完毕：成功 ===")
    return true, mergedData
end

--- 统一最终存档：一次读取完整存档，合并 Pawn 属性与 Controller 数据，并且只提交一次保存。
--- @param Controller userdata 玩家控制器
--- @param PlayerPawn userdata|nil 玩家 Pawn
--- @param Reason string 最终保存原因
--- @return boolean 是否最终保存成功
--- @return string 结果说明
function ControllerExitGame.SaveAllPlayerArchive(Controller, PlayerPawn, Reason)
    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】=== 开始[统一最终存档] ===")
    local saveReason = tostring(Reason or "Unknown") -- 本次统一最终存档原因
    local hasAuthority = Controller and Controller:HasAuthority() or false -- Controller 当前是否具有服务端权限
    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】数据: Controller=" .. tostring(Controller) .. ", PlayerPawn=" .. tostring(PlayerPawn) .. ", Reason=" .. saveReason .. ", HasAuthority=" .. tostring(hasAuthority))
    if Controller then
        if hasAuthority then
            ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 服务端执行统一最终存档")
            local playerUID = UGCGameSystem.GetUIDByPlayerController(Controller) -- 当前控制器对应的玩家 UID
            local uidKey = playerUID and tostring(playerUID) or nil -- UID 级状态表使用的字符串键
            ugcprint("【ControllerExitGame+SaveAllPlayerArchive】数据: playerUID=" .. tostring(playerUID) .. ", uidKey=" .. tostring(uidKey))
            if not playerUID then
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 无法获取玩家UID")
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】=== [统一最终存档]完毕：失败 ===")
                return false, "无法获取玩家UID"
            else
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 玩家UID有效")
            end
            local currentState = ArchiveSaveStates[uidKey] -- 当前 UID 的最终存档幂等状态
            if currentState == "Saved" then
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 已最终保存，跳过重复写档, UID=" .. tostring(playerUID))
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】=== [统一最终存档]完毕：已最终保存 ===")
                return true, "已最终保存，跳过重复写档"
            elseif currentState == "Saving" then
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 正在保存，跳过并发重复写档, UID=" .. tostring(playerUID))
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】=== [统一最终存档]完毕：正在保存 ===")
                return false, "正在保存，跳过并发重复写档"
            else
                ArchiveSaveStates[uidKey] = "Saving"
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 状态标记为Saving")
            end

            local saveSucceeded = false -- 本次 SavePlayerArchiveData 是否返回成功
            local failureReason = "未知失败" -- 本次统一最终存档失败原因
            local workOk, workError = pcall(function() -- 统一读取、合并和保存流程执行结果
                local PlayerData = UGCPlayerStateSystem.GetPlayerArchiveData(playerUID) -- 服务端读取到的完整玩家存档
                if PlayerData then
                    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 读取到既有完整存档")
                else
                    PlayerData = {}
                    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 存档为空，仅在内存创建默认表，不执行中间保存")
                end
                local attrMerged, mergedWithAttributes = PlayerExitGame.MergePlayerAttributes(PlayerData, PlayerPawn, playerUID, saveReason) -- 属性合并结果和存档表
                if attrMerged then
                    PlayerData = mergedWithAttributes
                    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 玩家属性合并成功")
                else
                    failureReason = "玩家属性合并失败"
                    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 玩家属性合并失败，不提交存档")
                    return
                end
                local controllerMerged, mergedAllData = MergeControllerData(PlayerData, Controller) -- Controller 数据合并结果和最终存档表
                if controllerMerged then
                    PlayerData = mergedAllData
                    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: Controller数据合并成功")
                else
                    failureReason = "Controller数据合并失败"
                    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: Controller数据合并失败，不提交存档")
                    return
                end
                local saveResult = UGCPlayerStateSystem.SavePlayerArchiveData(playerUID, PlayerData) -- 唯一一次最终存档提交结果
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】数据: SavePlayerArchiveData结果=" .. tostring(saveResult) .. ", UID=" .. tostring(playerUID) .. ", PetCount=" .. tostring(PlayerData.PetData and #PlayerData.PetData or 0))
                if saveResult == false then
                    failureReason = "SavePlayerArchiveData明确返回false"
                    ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 最终存档接口明确返回false，判定提交失败")
                else
                    saveSucceeded = true
                    failureReason = ""
                    if saveResult == true then
                        ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 最终存档接口兼容返回true，提交调用完成")
                    else
                        ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 官方接口无返回值且保护调用未报错，提交调用完成；持久化结果需后续读档验证")
                    end
                end
            end)
            if not workOk then
                failureReason = tostring(workError)
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】错误: " .. tostring(workError))
            else
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 统一存档保护流程执行完毕")
            end
            if saveSucceeded then
                ArchiveSaveStates[uidKey] = "Saved"
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 存档提交调用完成，状态标记为Saved；持久化需后续读档验证")
                PlayerExitGame.ClearCachedPlayerAttributes(playerUID)
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 存档提交调用完成后已清理属性缓存")
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】=== [统一最终存档]完毕：成功（仅表示提交调用完成，持久化需读档验证） ===")
                return true, "存档提交调用完成，持久化需后续读档验证"
            else
                ArchiveSaveStates[uidKey] = nil
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 保存失败，清除Saving状态并保留属性缓存以供DS兜底")
                ugcprint("【ControllerExitGame+SaveAllPlayerArchive】=== [统一最终存档]完毕：失败 ===")
                return false, failureReason
            end
        else
            ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: 客户端不调用服务端存档API")
            ugcprint("【ControllerExitGame+SaveAllPlayerArchive】=== [统一最终存档]完毕：非服务端 ===")
            return false, "客户端不执行存档"
        end
    else
        ugcprint("【ControllerExitGame+SaveAllPlayerArchive】分支: Controller为空")
        ugcprint("【ControllerExitGame+SaveAllPlayerArchive】=== [统一最终存档]完毕：失败 ===")
        return false, "Controller为空"
    end
end

--- 兼容旧调用名称，内部统一进入一次性最终存档函数。
--- @param Controller userdata 玩家控制器
--- @return boolean 是否保存成功
function ControllerExitGame.SaveControllerArchive(Controller)
    ugcprint("【ControllerExitGame+SaveControllerArchive】=== 开始[兼容控制器存档调用] ===")
    local PlayerPawn = Controller and UGCGameSystem.GetPlayerPawnByPlayerController(Controller) or nil -- 控制器当前关联的 Pawn
    local saveResult, saveReason = ControllerExitGame.SaveAllPlayerArchive(Controller, PlayerPawn, "SaveControllerArchive") -- 统一最终存档结果与说明
    ugcprint("【ControllerExitGame+SaveControllerArchive】数据: saveResult=" .. tostring(saveResult) .. ", saveReason=" .. tostring(saveReason))
    if saveResult then
        ugcprint("【ControllerExitGame+SaveControllerArchive】分支: 统一最终存档成功或已保存")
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
    ugcprint("【ControllerExitGame+Execute】=== 开始[处理控制器退出存档] ===")
    local Controller = self.Controller -- 模式事件传入的玩家控制器
    local PlayerPawn = Controller and UGCGameSystem.GetPlayerPawnByPlayerController(Controller) or nil -- 控制器当前关联的玩家 Pawn
    ugcprint("【ControllerExitGame+Execute】数据: Controller=" .. tostring(Controller) .. ", PlayerPawn=" .. tostring(PlayerPawn) .. ", HasAuthority=" .. tostring(Controller and Controller:HasAuthority()))
    if Controller then
        if Controller:HasAuthority() then
            ugcprint("【ControllerExitGame+Execute】分支: 服务端执行统一最终存档")
            -- 离线先走与点击离开按钮相同的设施注销路径，人数归零时由设施自身停止运动。
            local rideCleanupOk = RideOccupancyManager.RemovePlayerFromAllRides(Controller, "ControllerExitGame")
            ugcprint("【ControllerExitGame+Execute】数据: rideCleanupOk=" .. tostring(rideCleanupOk))
            local saveResult, saveReason = ControllerExitGame.SaveAllPlayerArchive(Controller, PlayerPawn, "ControllerExitGameModeEvent") -- 最终存档结果与说明
            ugcprint("【ControllerExitGame+Execute】数据: saveResult=" .. tostring(saveResult) .. ", saveReason=" .. tostring(saveReason))
            ugcprint("【ControllerExitGame+Execute】=== [处理控制器退出存档]完毕：" .. (saveResult and "成功" or "失败") .. " ===")
            return saveResult
        else
            ugcprint("【ControllerExitGame+Execute】分支: 客户端不调用服务端存档API")
        end
    else
        ugcprint("【ControllerExitGame+Execute】分支: Controller为空")
    end
    ugcprint("【ControllerExitGame+Execute】=== [处理控制器退出存档]完毕：未处理 ===")
    return false
end

return ControllerExitGame
