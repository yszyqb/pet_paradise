-- 新手教程完成后的固定宠物奖励模块。
-- 该模块只负责服务端生成宠物和通知客户端播放已有开蛋动画。

local NewPlayerTutorialPetReward = {} -- 新手教程宠物奖励模块表
local NewPlayerTutorialRewardState = require("Script.Function.NewPlayerTutorialRewardState") -- 教程奖励持久状态（宠物/金币独立幂等）

local TUTORIAL_PET_PATH = "Asset/Blueprint/Prefabs/Monsters/nuilai/nuilai1.nuilai1_C" -- 新手教程固定宠物蓝图相对路径
local TUTORIAL_PET_NAME = "牛来" -- 新手教程固定宠物展示名称
local TUTORIAL_PET_TEXTURE = "TuPian/TouXiang/nuilai.nuilai" -- 新手教程固定宠物头像相对路径
local TUTORIAL_PET_MODEL_NAME = "nuilai1" -- 牛来的Pet3D展示蓝图与2D贴图资源名（资源代号沿用nuilai）
local TUTORIAL_PET_POOL_PATH = "Asset/Data/Table/Customized/PetPool/NLCWD.NLCWD" -- 新手教程宠物池表相对路径
local TUTORIAL_PET_POOL_ROW = "1" -- 新手教程宠物池配置行名

--- 运行时读取新手教程宠物池，避免模块加载阶段读取未就绪的DataTable。
---@return table petConfig 宠物路径、名称、头像和展示模型配置
---@return boolean loaded 是否成功读取配置表
local function GetTutorialPetConfig()
    local petConfig = { -- 新手教程宠物配置及默认回退值
        Path = TUTORIAL_PET_PATH,
        Name = TUTORIAL_PET_NAME,
        Texture = TUTORIAL_PET_TEXTURE,
        ModelName = TUTORIAL_PET_MODEL_NAME,
    }
    local tablePath = UGCGameSystem.GetUGCResourcesFullPath(TUTORIAL_PET_POOL_PATH) -- 新手教程宠物池完整路径
    ugcprint("【NewPlayerTutorialPetReward+GetTutorialPetConfig】入口: tablePath=" .. tostring(tablePath) .. ", rowName=" .. TUTORIAL_PET_POOL_ROW)
    if not tablePath then
        ugcprint("【NewPlayerTutorialPetReward+GetTutorialPetConfig】错误: 宠物池表路径为空，使用默认配置")
        return petConfig, false
    end

    local readOk, rowData = pcall(function() -- DataTable读取保护
        return UGCGameSystem.GetTableDataByRowName(tablePath, TUTORIAL_PET_POOL_ROW)
    end)
    if not readOk then
        ugcprint("【NewPlayerTutorialPetReward+GetTutorialPetConfig】错误: 读取NLCWD失败，error=" .. tostring(rowData) .. ", tablePath=" .. tostring(tablePath))
        return petConfig, false
    end
    if not rowData then
        ugcprint("【NewPlayerTutorialPetReward+GetTutorialPetConfig】错误: NLCWD行不存在，rowName=" .. TUTORIAL_PET_POOL_ROW)
        return petConfig, false
    end

    petConfig.Path = rowData.PetPath or petConfig.Path -- 使用表格中的宠物蓝图路径
    petConfig.Name = rowData.Name or petConfig.Name -- 使用表格中的宠物名称
    petConfig.Texture = rowData.Texture or petConfig.Texture -- 使用表格中的宠物头像路径
    petConfig.ModelName = rowData.ModelName or petConfig.ModelName -- 使用表格中的展示模型名
    if petConfig.Path == "" or petConfig.Name == "" or petConfig.Texture == "" or petConfig.ModelName == "" then
        ugcprint("【NewPlayerTutorialPetReward+GetTutorialPetConfig】错误: NLCWD关键字段为空，Path=" .. tostring(petConfig.Path) .. ", Name=" .. tostring(petConfig.Name) .. ", Texture=" .. tostring(petConfig.Texture) .. ", ModelName=" .. tostring(petConfig.ModelName))
        return petConfig, false
    end
    ugcprint("【NewPlayerTutorialPetReward+GetTutorialPetConfig】出口: loaded=true, Id=" .. tostring(rowData.Id) .. ", Path=" .. tostring(petConfig.Path) .. ", Name=" .. tostring(petConfig.Name) .. ", Texture=" .. tostring(petConfig.Texture) .. ", ModelName=" .. tostring(petConfig.ModelName))
    return petConfig, true
end

--- 获取数组容器长度：兼容纯 Lua table、ULuaArrayHelper（userdata，官方用法 :Num()）与 # 运算符。
---@param container any 数组容器
---@return number count 元素数量（无法取得时返回 0）
local function GetContainerCount(container)
    if container == nil then
        return 0
    end
    local numOk, numCount = pcall(function()
        return container:Num() -- ULuaArrayHelper 官方取长度方法
    end)
    if numOk and type(numCount) == "number" and numCount > 0 then
        return numCount
    end
    local hashOk, hashCount = pcall(function()
        return #container
    end)
    if hashOk and type(hashCount) == "number" and hashCount > 0 then
        return hashCount
    end
    return 0
end

--- 扫描一组宠物记录，判断是否已有目标路径。
---@param records table|nil 宠物记录数组
---@param targetPetPath string 目标宠物蓝图相对路径
---@return boolean owned 是否命中目标宠物
local function HasOwnedPetInRecords(records, targetPetPath)
    if records == nil then
        return false
    end
    local targetPath = tostring(targetPetPath or "") -- 目标路径统一转字符串
    if targetPath == "" then
        return false -- 空路径不做匹配，避免误判已拥有
    end
    local count = GetContainerCount(records) -- 容器元素数量
    if count <= 0 then
        return false
    end
    for index = 1, count do
        local itemOk, record = pcall(function()
            return records[index] -- 当前宠物记录
        end)
        if itemOk and record ~= nil then
            -- 元素是引擎 UStruct 句柄（userdata），不能用 type(record)=="table" 过滤，
            -- 否则运行态宠物永远扫不到（教程牛来曾因此被判 pet_missing）。
            local fieldOk, recordPath = pcall(function()
                return record.Path or nil
            end)
            if fieldOk and tostring(recordPath or "") == targetPath then
                return true
            end
        end
    end
    return false
end

--- 检查运行态是否已经拥有新手教程固定宠物；扫描异常时区分「未拥有」与「查询失败」。
---@param playerController UGCPlayerController_C 玩家控制器
---@param targetPetPath string 目标宠物蓝图相对路径
---@return boolean owned 是否已经拥有目标宠物
---@return boolean scanOk 查询是否完整（false 时禁止生成）
local function HasOwnedTutorialPet(playerController, targetPetPath)
    local scanOk, owned = pcall(function() -- 宠物重复检查保护
        return HasOwnedPetInRecords(playerController and playerController.PetDataStrct, targetPetPath)
    end)
    if not scanOk then
        ugcprint("【NewPlayerTutorialPetReward+HasOwnedTutorialPet】错误: 扫描宠物运行态失败, error=" .. tostring(owned) .. ", self=" .. tostring(playerController))
        return false, false
    end
    ugcprint("【NewPlayerTutorialPetReward+HasOwnedTutorialPet】出口: owned=" .. tostring(owned) .. ", self=" .. tostring(playerController))
    return owned == true, true
end

--- 宠物已生成后，把包含目标路径的有效快照、宠物发放结果与开蛋事件同次提交。
---@param playerController UGCPlayerController_C 玩家控制器
---@param petConfig table 新手教程宠物配置
---@param saveReason string 保存原因
---@return boolean granted 是否已持久化
---@return string reason 结果说明
local function SaveGrantedPetSnapshot(playerController, petConfig, saveReason)
    local ControllerExitGame = require("Script.gamemode.ControllerExitGame") -- 复用项目统一的宠物快照与严格写档
    local archive, archiveError = NewPlayerTutorialRewardState.ReadArchive(playerController)
    if not archive then
        ugcprint("【NewPlayerTutorialPetReward+SaveGrantedPetSnapshot】错误: 读取最新整档失败, Error=" .. tostring(archiveError))
        return false, "ArchiveNotReady"
    end
    local archivedPetList = type(archive.PetData) == "table" and archive.PetData or {}
    local archiveHasPet = HasOwnedPetInRecords(archivedPetList, petConfig.Path) -- 最新存档中是否已有目标宠物
    local runtimeHasPet, runtimeScanOk = HasOwnedTutorialPet(playerController, petConfig.Path) -- 运行态中是否已有目标宠物
    if not archiveHasPet and not (runtimeScanOk and runtimeHasPet) then
        ugcprint("【NewPlayerTutorialPetReward+SaveGrantedPetSnapshot】错误: 未找到已登记的目标宠物，拒绝标记已发放, ScanOk=" .. tostring(runtimeScanOk))
        return false, "pet_missing"
    end
    local uid = nil
    local uidOk, uidValue = pcall(function()
        return UGCGameSystem.GetUIDByPlayerController(playerController)
    end)
    if uidOk then
        uid = uidValue
    end
    local hatch = {
        EventID = "tutorial-pet|" .. tostring(uid or "unknown"),
        ModelName = tostring(petConfig.ModelName or TUTORIAL_PET_MODEL_NAME),
        PetName = tostring(petConfig.Name or TUTORIAL_PET_NAME),
        NotifyState = "Pending",
        CreatedAt = tonumber(UGCGameSystem.GetServerTimeSec()) or 0,
    }
    local writeOk, writeError = NewPlayerTutorialRewardState.Mutate(playerController, saveReason, function(state, latestData)
        -- 在真正 mutation 内基于 latestData 重新构建宠物快照并复核目标宠物；
        -- 期间新增的其他宠物必须保留，不能用 mutation 外旧快照覆盖。
        local latestPetList = type(latestData.PetData) == "table" and latestData.PetData or {}
        local latestHasPet = HasOwnedPetInRecords(latestPetList, petConfig.Path)
        local runtimeHasPet, runtimeScanOk = HasOwnedTutorialPet(playerController, petConfig.Path)
        if not latestHasPet and not (runtimeScanOk and runtimeHasPet) then
            ugcprint("【NewPlayerTutorialPetReward+SaveGrantedPetSnapshot】错误: mutation 内未找到已登记的目标宠物，拒绝提交, ScanOk=" .. tostring(runtimeScanOk))
            return false
        end
        local petSnapshot, snapshotOk, snapshotReason = ControllerExitGame.BuildPetDataSnapshot(playerController, latestPetList)
        if not snapshotOk or type(petSnapshot) ~= "table" then
            ugcprint("【NewPlayerTutorialPetReward+SaveGrantedPetSnapshot】错误: mutation 内宠物快照构建失败，拒绝整次提交, Reason=" .. tostring(snapshotReason))
            return false
        end
        state.PetStatus = "granted"
        state.PetPath = tostring(petConfig.Path or TUTORIAL_PET_PATH)
        state.PetName = tostring(petConfig.Name or TUTORIAL_PET_NAME)
        state.PetHatch = hatch
        latestData.PetData = petSnapshot
        return state
    end)
    if not writeOk then
        ugcprint("【NewPlayerTutorialPetReward+SaveGrantedPetSnapshot】错误: 宠物快照提交失败，本局不重发, Error=" .. tostring(writeError))
        return false, "save_failed:" .. tostring(writeError)
    end
    playerController._NewPlayerTutorialPetSpawnPending = false
    playerController._NewPlayerTutorialPetGranted = true
    NewPlayerTutorialRewardState.SendPetHatch(playerController)
    ugcprint("【NewPlayerTutorialPetReward+SaveGrantedPetSnapshot】出口: 宠物快照与领取结果已提交, Path=" .. tostring(petConfig.Path))
    return true, "spawned"
end

--- 发放新手教程完成后的牛来宠物。
--- 只有确认持久化后才返回成功；已有宠物只收敛状态，不生成、不播新宠动画。
---@param playerController UGCPlayerController_C 玩家控制器
---@return boolean granted 是否已拥有或成功生成并持久化目标宠物
---@return string reason 发放结果说明
function NewPlayerTutorialPetReward.Grant(playerController)
    local hasAuthority = playerController and playerController:HasAuthority() == true or false -- 当前控制器是否位于服务端权威端
    local petConfig, configLoaded = GetTutorialPetConfig() -- 运行时读取新手教程宠物配置
    ugcprint("【NewPlayerTutorialPetReward+Grant】入口: self=" .. tostring(playerController) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", configLoaded=" .. tostring(configLoaded) .. ", petPath=" .. tostring(petConfig.Path) .. ", texture=" .. tostring(petConfig.Texture))
    if not hasAuthority then
        ugcprint("【NewPlayerTutorialPetReward+Grant】错误: 非服务端权威端，拒绝生成新手教程宠物")
        return false, "非服务端权威端"
    end
    if not playerController then
        ugcprint("【NewPlayerTutorialPetReward+Grant】错误: playerController为空，拒绝生成新手教程宠物")
        return false, "playerController为空"
    end
    if configLoaded ~= true then
        ugcprint("【NewPlayerTutorialPetReward+Grant】错误: 宠物池配置读取失败，查询异常不生成")
        return false, "config_unavailable"
    end

    local archive, archiveError = NewPlayerTutorialRewardState.ReadArchive(playerController) -- 发放前的最新整档
    if not archive then
        ugcprint("【NewPlayerTutorialPetReward+Grant】错误: 读取最新整档失败，查询异常不生成, Error=" .. tostring(archiveError))
        return false, "ArchiveNotReady"
    end
    local archiveOwned = HasOwnedPetInRecords(archive.PetData, petConfig.Path) -- 存档中是否已有目标宠物
    local runtimeOwned, runtimeScanOk = HasOwnedTutorialPet(playerController, petConfig.Path) -- 运行态中是否已有目标宠物
    if not runtimeScanOk then
        ugcprint("【NewPlayerTutorialPetReward+Grant】错误: 运行态宠物查询失败，查询异常不生成")
        return false, "pet_query_failed"
    end
    if archiveOwned then
        ugcprint("【NewPlayerTutorialPetReward+Grant】分支: 存档中目标宠物已存在，记为满足且不播新宠动画")
        local state = NewPlayerTutorialRewardState.Get(playerController)
        if state and state.PetStatus ~= "granted" then
            NewPlayerTutorialRewardState.Mutate(playerController, "TutorialPetAlreadyOwned", function(latestState)
                latestState.PetStatus = "granted"
                latestState.PetPath = tostring(petConfig.Path or TUTORIAL_PET_PATH)
                latestState.PetName = tostring(petConfig.Name or TUTORIAL_PET_NAME)
                latestState.PetHatch = nil
                return latestState
            end)
        end
        playerController._NewPlayerTutorialPetSpawnPending = false
        playerController._NewPlayerTutorialPetGranted = true
        return true, "already_owned"
    end

    -- 本局已经生成但保存结果不明：必须在 runtimeOwned 分支前重试完整快照保存，避免只改状态却未落盘 PetData。
    if playerController._NewPlayerTutorialPetSpawnPending == true then
        ugcprint("【NewPlayerTutorialPetReward+Grant】分支: 宠物已生成但保存未确认，仅重试快照提交")
        return SaveGrantedPetSnapshot(playerController, petConfig, "TutorialPetRetrySave")
    end

    if runtimeOwned then
        ugcprint("【NewPlayerTutorialPetReward+Grant】分支: 运行态已有目标宠物但存档尚未同步，写入快照并记为满足")
        local ControllerExitGame = require("Script.gamemode.ControllerExitGame")
        local writeOk, writeError = NewPlayerTutorialRewardState.Mutate(playerController, "TutorialPetRuntimeSync", function(latestState, latestData)
            local latestPetList = type(latestData.PetData) == "table" and latestData.PetData or {}
            local petSnapshot, snapshotOk, snapshotReason = ControllerExitGame.BuildPetDataSnapshot(playerController, latestPetList)
            if not snapshotOk or type(petSnapshot) ~= "table" then
                ugcprint("【NewPlayerTutorialPetReward+Grant】错误: 运行态宠物同步快照构建失败, Reason=" .. tostring(snapshotReason))
                return false
            end
            latestState.PetStatus = "granted"
            latestState.PetPath = tostring(petConfig.Path or TUTORIAL_PET_PATH)
            latestState.PetName = tostring(petConfig.Name or TUTORIAL_PET_NAME)
            latestState.PetHatch = nil
            latestData.PetData = petSnapshot
            return latestState
        end)
        if not writeOk then
            return false, "save_failed:" .. tostring(writeError)
        end
        playerController._NewPlayerTutorialPetGranted = true
        return true, "already_owned"
    end

    -- 发宠前先持久化进行中状态；写不进去就不生成。
    local beginState = NewPlayerTutorialRewardState.Get(playerController) or NewPlayerTutorialRewardState.NewAdopted(petConfig)
    beginState.PetStatus = "spawning"
    beginState.PetPath = tostring(petConfig.Path or TUTORIAL_PET_PATH)
    beginState.PetName = tostring(petConfig.Name or TUTORIAL_PET_NAME)
    local beginOk, beginError = NewPlayerTutorialRewardState.Write(playerController, beginState, "TutorialPetSpawnBegin")
    if not beginOk then
        ugcprint("【NewPlayerTutorialPetReward+Grant】错误: 发宠前状态持久化失败，未生成, Error=" .. tostring(beginError))
        return false, "state_write_failed:" .. tostring(beginError)
    end

    local playerState = UGCGameSystem.GetPlayerStateByPlayerController(playerController) -- 当前玩家状态
    if not playerState then
        ugcprint("【NewPlayerTutorialPetReward+Grant】错误: 无法获取PlayerState，未生成宠物")
        NewPlayerTutorialRewardState.Mutate(playerController, "TutorialPetSpawnAbort", function(state)
            if state.PetStatus == "spawning" then
                state.PetStatus = "pending"
            end
            return state
        end)
        return false, "PlayerState为空"
    end

    local spawnOk, petActor = pcall(function() -- 宠物生成及仓库登记保护
        return playerState:SpawnPet(
            petConfig.Path,
            { X = 0, Y = 0, Z = 0 },
            { X = 1.0, Y = 1.0, Z = 1.0 },
            petConfig.Name,
            petConfig.Texture,
            0,
            petConfig.ModelName
        )
    end)
    if not spawnOk or not petActor then
        ugcprint("【NewPlayerTutorialPetReward+Grant】错误: SpawnPet异常或返回空, SpawnOk=" .. tostring(spawnOk) .. ", PetActor=" .. tostring(petActor) .. ", Error=" .. tostring(petActor) .. ", petPath=" .. tostring(petConfig.Path))
        -- 先核对一次是否其实已经登记；仍无结果则本局不重试，等下次登录按最新存档判定。
        local latestArchive = NewPlayerTutorialRewardState.ReadArchive(playerController)
        local latestOwned = HasOwnedPetInRecords(latestArchive and latestArchive.PetData, petConfig.Path)
        local latestRuntimeOwned, latestScanOk = HasOwnedTutorialPet(playerController, petConfig.Path)
        if not latestOwned and not (latestScanOk and latestRuntimeOwned) then
            playerController._NewPlayerTutorialPetSpawnPending = true
            ugcprint("【NewPlayerTutorialPetReward+Grant】分支: 宠物生成结果不明，本局不再生成，等待登录核对")
            return false, "spawn_uncertain"
        end
        ugcprint("【NewPlayerTutorialPetReward+Grant】分支: 宠物可能已登记，转为快照保存")
    end

    playerController._NewPlayerTutorialPetSpawnPending = true
    return SaveGrantedPetSnapshot(playerController, petConfig, "TutorialPetGranted")
end

return NewPlayerTutorialPetReward
