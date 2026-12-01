-- 新手教程完成后的固定宠物奖励模块。
-- 该模块只负责服务端生成宠物和通知客户端播放已有开蛋动画。

local NewPlayerTutorialPetReward = {} -- 新手教程宠物奖励模块表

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

--- 检查玩家是否已经拥有新手教程固定宠物，避免重连或重复RPC重复生成。
---@param playerController UGCPlayerController_C 玩家控制器
---@param targetPetPath string 目标宠物蓝图相对路径
---@return boolean owned 是否已经拥有目标宠物
local function HasOwnedTutorialPet(playerController, targetPetPath)
    local function ScanPetRecords(records) -- 扫描一组玩家宠物存档记录
        ugcprint("【NewPlayerTutorialPetReward+ScanPetRecords】入口: records=" .. tostring(records) .. ", targetPetPath=" .. tostring(targetPetPath))
        if not records then
            ugcprint("【NewPlayerTutorialPetReward+ScanPetRecords】分支: records为空，判定未拥有目标宠物")
            return false
        end
        for index = 1, #records do
            local record = records[index] -- 当前宠物存档记录
            if record and record.Path == targetPetPath then
                ugcprint("【NewPlayerTutorialPetReward+ScanPetRecords】出口: 命中目标宠物, index=" .. tostring(index))
                return true
            end
        end
        ugcprint("【NewPlayerTutorialPetReward+ScanPetRecords】出口: 未命中目标宠物")
        return false
    end

    local scanOk, owned = pcall(function() -- 宠物重复检查保护
        return ScanPetRecords(playerController and playerController.PetDataStrct)
    end)
    if not scanOk then
        ugcprint("【NewPlayerTutorialPetReward+HasOwnedTutorialPet】错误: 扫描宠物存档失败, error=" .. tostring(owned) .. ", self=" .. tostring(playerController))
        return false
    end
    ugcprint("【NewPlayerTutorialPetReward+HasOwnedTutorialPet】出口: owned=" .. tostring(owned) .. ", self=" .. tostring(playerController))
    return owned == true
end

--- 通知当前玩家打开项目现有的开蛋帧动画。
---@param playerController UGCPlayerController_C 玩家控制器
---@param petConfig table 新手教程宠物配置
---@return boolean notified 是否成功发出客户端RPC
local function NotifyHatchAnimation(playerController, petConfig)
    ugcprint("【NewPlayerTutorialPetReward+NotifyHatchAnimation】入口: self=" .. tostring(playerController) .. ", modelName=" .. tostring(petConfig.ModelName) .. ", petName=" .. tostring(petConfig.Name))
    local notifyOk, notifyError = pcall(function() -- 开蛋动画RPC保护
        UnrealNetwork.CallUnrealRPC(
            playerController,
            playerController,
            "FWDRPC_Call",
            "ClientOpenChongWuChouQu",
            petConfig.ModelName,
            petConfig.Name,
            false -- 教程奖励开蛋：来源标志=false，关闭孵化界面不启动新手引导
        )
    end)
    if not notifyOk then
        ugcprint("【NewPlayerTutorialPetReward+NotifyHatchAnimation】错误: 开蛋动画RPC发送失败, error=" .. tostring(notifyError) .. ", self=" .. tostring(playerController))
        return false
    end
    ugcprint("【NewPlayerTutorialPetReward+NotifyHatchAnimation】出口: 已请求ChongWuChouQu开蛋帧动画, modelName=" .. tostring(petConfig.ModelName) .. ", petName=" .. tostring(petConfig.Name))
    return true
end

--- 发放新手教程完成后的牛来宠物。
---@param playerController UGCPlayerController_C 玩家控制器
---@return boolean granted 是否已拥有或成功生成目标宠物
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
    if HasOwnedTutorialPet(playerController, petConfig.Path) then
        ugcprint("【NewPlayerTutorialPetReward+Grant】分支: 目标宠物已在玩家宠物存档中，跳过重复生成")
        return true, "already_owned"
    end

    local playerState = UGCGameSystem.GetPlayerStateByPlayerController(playerController) -- 当前玩家状态
    if not playerState then
        ugcprint("【NewPlayerTutorialPetReward+Grant】错误: 无法获取PlayerState，未生成宠物")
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
    if not spawnOk then
        ugcprint("【NewPlayerTutorialPetReward+Grant】错误: SpawnPet调用异常, error=" .. tostring(petActor) .. ", petPath=" .. tostring(petConfig.Path) .. ", texture=" .. tostring(petConfig.Texture))
        return false, "SpawnPet异常"
    end
    if not petActor then
        ugcprint("【NewPlayerTutorialPetReward+Grant】错误: SpawnPet返回空，未生成目标宠物, petPath=" .. tostring(petConfig.Path) .. ", texture=" .. tostring(petConfig.Texture))
        return false, "SpawnPet返回空"
    end

    local animationNotified = NotifyHatchAnimation(playerController, petConfig) -- 开蛋帧动画通知结果
    playerController._NewPlayerTutorialPetGranted = true -- 当前会话内的宠物奖励幂等标记
    ugcprint("【NewPlayerTutorialPetReward+Grant】出口: granted=true, petActor=" .. tostring(petActor) .. ", animationNotified=" .. tostring(animationNotified))
    return true, "spawned"
end

return NewPlayerTutorialPetReward
