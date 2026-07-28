---@class Pet3DDisplayManager
---3D展示模型管理模块，负责在客户端本地创建/销毁给2D UI渲染的3D预览模型
---用于宠物商店等界面展示3D宠物模型到RenderTarget

-- 预览模型管理器在客户端 Lua 环境中的全局键名
local GLOBAL_KEY = "_Pet3DDisplayManager"

-- 预览 Actor 相对本地 Pawn 的垂直偏移，放在玩家正下方以保持处于本地加载区域且避开主视野
local PREVIEW_VERTICAL_OFFSET = -500.0

-- 等待蓝图组件完成注册后检查 SceneCapture 的延迟秒数
local CAPTURE_DELAY_SECONDS = 0.05

-- 获取/初始化全局状态
local function GetGlobalState()
    if not _G[GLOBAL_KEY] then
        _G[GLOBAL_KEY] = {
            PreviewModelMap = {},
        }
    end
    return _G[GLOBAL_KEY]
end

-- 默认预览蓝图相对路径（相对于UGC资源根目录）
local BLUEPRINT_RELATIVE_PATH = 'Asset/Pet3D/NewBlueprint.NewBlueprint_C'

-- 预览模型管理模块导出表
local Pet3DDisplayManager = {}

---安全调用包装
local function TryCall(callback, defaultValue)
    local ok, result = pcall(callback)
    if ok then
        return result
    end
    return defaultValue
end

---计算客户端本地预览 Actor 的生成位置
---预览 Actor 只存在于当前客户端，因此无需世界扫描或为其他玩家错开坐标
---@param playerController UGCPlayerController_C 玩家控制器
---@param ownerPawn AActor|nil 当前客户端本地 Pawn
---@return table|nil 位置向量 {X, Y, Z}，无法获取 Pawn 位置时返回 nil
local function GetLocalPreviewSpawnLocation(playerController, ownerPawn)
    ugcprint("【Pet3DDisplayManager+GetLocalPreviewSpawnLocation】=== 开始[计算本地预览位置] ===")

    -- 当前调用端是否拥有服务端权限，用于确认预览逻辑实际执行端
    local hasAuthority = TryCall(function()
        return playerController and playerController:HasAuthority()
    end, false)
    ugcprint("【Pet3DDisplayManager+GetLocalPreviewSpawnLocation】playerController=" .. tostring(playerController) ..
        ", ownerPawn=" .. tostring(ownerPawn) .. ", HasAuthority=" .. tostring(hasAuthority) ..
        ", verticalOffset=" .. tostring(PREVIEW_VERTICAL_OFFSET))

    -- 用于定位预览空间的本地 Pawn
    local localPawn = ownerPawn
    if localPawn then
        ugcprint("【Pet3DDisplayManager+GetLocalPreviewSpawnLocation】分支: 使用调用方传入的ownerPawn")
    else
        ugcprint("【Pet3DDisplayManager+GetLocalPreviewSpawnLocation】分支: ownerPawn为空，尝试通过PlayerController获取Pawn")
        localPawn = TryCall(function()
            return UGCGameSystem.GetPlayerPawnByPlayerController(playerController)
        end, nil)
    end

    if not localPawn then
        ugcprint("【Pet3DDisplayManager+GetLocalPreviewSpawnLocation】错误: 无法获取本地Pawn")
        ugcprint("【Pet3DDisplayManager+GetLocalPreviewSpawnLocation】=== [计算本地预览位置]完毕：失败(Pawn为空) ===")
        return nil
    else
        ugcprint("【Pet3DDisplayManager+GetLocalPreviewSpawnLocation】分支: 本地Pawn有效")
    end

    -- 本地 Pawn 当前世界坐标，预览点以该坐标为基准
    local pawnLocation = TryCall(function()
        return localPawn:K2_GetActorLocation()
    end, nil)
    if not pawnLocation then
        ugcprint("【Pet3DDisplayManager+GetLocalPreviewSpawnLocation】错误: K2_GetActorLocation返回nil, localPawn=" .. tostring(localPawn))
        ugcprint("【Pet3DDisplayManager+GetLocalPreviewSpawnLocation】=== [计算本地预览位置]完毕：失败(位置为空) ===")
        return nil
    else
        ugcprint("【Pet3DDisplayManager+GetLocalPreviewSpawnLocation】分支: 已获取Pawn世界坐标")
    end

    -- 靠近本地 Pawn 且位于其正下方的独立预览坐标
    local spawnLocation = {
        X = pawnLocation.X,
        Y = pawnLocation.Y,
        Z = pawnLocation.Z + PREVIEW_VERTICAL_OFFSET
    }
    ugcprint("【Pet3DDisplayManager+GetLocalPreviewSpawnLocation】pawnX=" .. tostring(pawnLocation.X) ..
        ", pawnY=" .. tostring(pawnLocation.Y) .. ", pawnZ=" .. tostring(pawnLocation.Z) ..
        ", spawnX=" .. tostring(spawnLocation.X) .. ", spawnY=" .. tostring(spawnLocation.Y) ..
        ", spawnZ=" .. tostring(spawnLocation.Z))
    ugcprint("【Pet3DDisplayManager+GetLocalPreviewSpawnLocation】=== [计算本地预览位置]完毕：成功 ===")
    return spawnLocation
end

---配置预览 SceneCapture 仅渲染当前预览 Actor 的图元组件
---使用 ShowOnly 列表过滤附近地面、建筑、玩家和其他场景内容
---@param modelActor AActor 预览模型 Actor
---@return boolean 是否成功启用仅显示预览模型的过滤模式
local function ConfigurePreviewSceneCaptureFilter(modelActor)
    ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】=== 开始[配置预览场景过滤] ===")

    -- 预览 Actor 当前是否有效
    local actorIsValid = TryCall(function()
        return modelActor and UE.IsValid(modelActor)
    end, false)
    ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】modelActor=" .. tostring(modelActor) ..
        ", actorIsValid=" .. tostring(actorIsValid))
    if not actorIsValid then
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】错误: 预览Actor无效")
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】=== [配置预览场景过滤]完毕：失败(Actor无效) ===")
        return false
    else
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】分支: 预览Actor有效")
    end

    -- 蓝图中的 SceneCaptureComponent2D 组件引用
    local sceneCapture = modelActor.SceneCaptureComponent2D
    -- 蓝图中需要显示到2D UI的骨骼网格组件引用
    local skeletalMesh = modelActor.SkeletalMesh
    ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】sceneCapture=" .. tostring(sceneCapture) ..
        ", skeletalMesh=" .. tostring(skeletalMesh))
    if not sceneCapture then
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】错误: 蓝图缺少SceneCaptureComponent2D")
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】=== [配置预览场景过滤]完毕：失败(SceneCapture为空) ===")
        return false
    else
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】分支: SceneCaptureComponent2D有效")
    end
    if not skeletalMesh then
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】错误: 蓝图缺少SkeletalMesh")
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】=== [配置预览场景过滤]完毕：失败(SkeletalMesh为空) ===")
        return false
    else
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】分支: SkeletalMesh有效")
    end

    -- 官方枚举中的仅显示列表渲染模式
    local showOnlyRenderMode = ESceneCapturePrimitiveRenderMode and
        ESceneCapturePrimitiveRenderMode.PRM_UseShowOnlyList or nil
    ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】showOnlyRenderMode=" ..
        tostring(showOnlyRenderMode))
    if not showOnlyRenderMode then
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】错误: PRM_UseShowOnlyList枚举不可用")
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】=== [配置预览场景过滤]完毕：失败(枚举不可用) ===")
        return false
    else
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】分支: PRM_UseShowOnlyList枚举有效")
    end

    -- SceneCapture 过滤配置结果与异常信息
    local filterOk, filterError = pcall(function()
        sceneCapture:ClearShowOnlyComponents()
        sceneCapture.PrimitiveRenderMode = showOnlyRenderMode
        sceneCapture.ShowOnlyActors = { modelActor }
        sceneCapture:ShowOnlyActorComponents(modelActor)
        sceneCapture:ShowOnlyComponent(skeletalMesh)
    end)
    if filterOk then
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】分支: 已启用PRM_UseShowOnlyList并仅加入当前预览Actor")
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】数据: PrimitiveRenderMode=" ..
            tostring(sceneCapture.PrimitiveRenderMode) .. ", ShowOnlyActorsCount=1")
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】=== [配置预览场景过滤]完毕：成功 ===")
        return true
    else
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】错误: " .. tostring(filterError))
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】=== [配置预览场景过滤]完毕：失败(pcall异常) ===")
        return false
    end
end

---在组件注册完成后刷新一次预览 SceneCapture
---当蓝图已启用逐帧捕获时不额外调用 CaptureScene，避免官方文档说明的重复渲染
---@param modelActor AActor 预览模型 Actor
---@return boolean 是否已完成捕获检查
local function RefreshPreviewSceneCapture(modelActor)
    ugcprint("【Pet3DDisplayManager+RefreshPreviewSceneCapture】=== 开始[刷新预览场景捕获] ===")

    -- 预览 Actor 当前是否仍然有效
    local actorIsValid = TryCall(function()
        return modelActor and UE.IsValid(modelActor)
    end, false)
    ugcprint("【Pet3DDisplayManager+RefreshPreviewSceneCapture】modelActor=" .. tostring(modelActor) ..
        ", actorIsValid=" .. tostring(actorIsValid))
    if not actorIsValid then
        ugcprint("【Pet3DDisplayManager+RefreshPreviewSceneCapture】错误: 延迟回调执行时预览Actor已无效")
        ugcprint("【Pet3DDisplayManager+RefreshPreviewSceneCapture】=== [刷新预览场景捕获]完毕：失败(Actor无效) ===")
        return false
    else
        ugcprint("【Pet3DDisplayManager+RefreshPreviewSceneCapture】分支: 预览Actor有效")
    end

    -- 蓝图中的 SceneCaptureComponent2D 组件引用
    local sceneCapture = modelActor.SceneCaptureComponent2D
    if not sceneCapture then
        ugcprint("【Pet3DDisplayManager+RefreshPreviewSceneCapture】错误: 蓝图缺少SceneCaptureComponent2D, modelActor=" .. tostring(modelActor))
        ugcprint("【Pet3DDisplayManager+RefreshPreviewSceneCapture】=== [刷新预览场景捕获]完毕：失败(组件为空) ===")
        return false
    else
        ugcprint("【Pet3DDisplayManager+RefreshPreviewSceneCapture】分支: SceneCaptureComponent2D有效")
    end

    -- SceneCapture 是否已由引擎逐帧刷新
    local captureEveryFrame = TryCall(function()
        return sceneCapture.bCaptureEveryFrame
    end, false)
    ugcprint("【Pet3DDisplayManager+RefreshPreviewSceneCapture】sceneCapture=" .. tostring(sceneCapture) ..
        ", bCaptureEveryFrame=" .. tostring(captureEveryFrame) ..
        ", TextureTarget=" .. tostring(sceneCapture.TextureTarget))

    if captureEveryFrame then
        ugcprint("【Pet3DDisplayManager+RefreshPreviewSceneCapture】分支: 已启用逐帧捕获，下一帧由引擎自动刷新，跳过重复CaptureScene")
    else
        ugcprint("【Pet3DDisplayManager+RefreshPreviewSceneCapture】分支: 未启用逐帧捕获，执行一次CaptureScene")
        -- 手动捕获调用是否成功
        local captureOk, captureError = pcall(function()
            sceneCapture:CaptureScene()
        end)
        if captureOk then
            ugcprint("【Pet3DDisplayManager+RefreshPreviewSceneCapture】CaptureScene调用成功")
        else
            ugcprint("【Pet3DDisplayManager+RefreshPreviewSceneCapture】错误: CaptureScene调用失败, error=" .. tostring(captureError))
            ugcprint("【Pet3DDisplayManager+RefreshPreviewSceneCapture】=== [刷新预览场景捕获]完毕：失败(CaptureScene异常) ===")
            return false
        end
    end

    ugcprint("【Pet3DDisplayManager+RefreshPreviewSceneCapture】=== [刷新预览场景捕获]完毕：成功 ===")
    return true
end

---安排组件注册后的预览 SceneCapture 刷新检查
---@param modelActor AActor 预览模型 Actor
---@return boolean 定时器是否成功创建
local function SchedulePreviewSceneCapture(modelActor)
    ugcprint("【Pet3DDisplayManager+SchedulePreviewSceneCapture】=== 开始[安排延迟场景捕获] ===")
    ugcprint("【Pet3DDisplayManager+SchedulePreviewSceneCapture】modelActor=" .. tostring(modelActor) ..
        ", delaySeconds=" .. tostring(CAPTURE_DELAY_SECONDS))

    -- 定时器创建结果与异常信息
    local timerOk, timerResult = pcall(function()
        -- 延迟回调：等待蓝图组件完成注册后刷新 SceneCapture
        return UGCGameSystem.SetTimer(modelActor, function()
            ugcprint("【Pet3DDisplayManager+SchedulePreviewSceneCapture】=== 开始[执行延迟场景捕获回调] ===")
            -- 延迟刷新执行结果
            local refreshResult = RefreshPreviewSceneCapture(modelActor)
            ugcprint("【Pet3DDisplayManager+SchedulePreviewSceneCapture】refreshResult=" .. tostring(refreshResult))
            ugcprint("【Pet3DDisplayManager+SchedulePreviewSceneCapture】=== [执行延迟场景捕获回调]完毕：" ..
                (refreshResult and "成功" or "失败") .. " ===")
        end, CAPTURE_DELAY_SECONDS, false)
    end)
    if timerOk then
        ugcprint("【Pet3DDisplayManager+SchedulePreviewSceneCapture】分支: 定时器创建成功, timerResult=" .. tostring(timerResult))
        ugcprint("【Pet3DDisplayManager+SchedulePreviewSceneCapture】=== [安排延迟场景捕获]完毕：成功 ===")
        return true
    else
        ugcprint("【Pet3DDisplayManager+SchedulePreviewSceneCapture】错误: 定时器创建失败, error=" .. tostring(timerResult))
        ugcprint("【Pet3DDisplayManager+SchedulePreviewSceneCapture】=== [安排延迟场景捕获]完毕：失败 ===")
        return false
    end
end

---创建3D展示模型
---@param playerController UGCPlayerController_C 玩家控制器
---@param ownerPawn AActor 所属Pawn（可选）
---@param modelName string|nil 宠物模型名（非nil时使用'Asset/Pet3D/modelName2D.modelName2D_C'路径）
---@return AActor|nil 创建成功的模型Actor，失败返回nil
function Pet3DDisplayManager.SpawnPreviewModel(playerController, ownerPawn, modelName)
    ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】=== 开始[创建3D展示模型] ===")

    -- 数据层日志
    ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】playerController=" .. tostring(playerController) ..
        ", ownerPawn=" .. tostring(ownerPawn) .. ", modelName=" .. tostring(modelName))

    if not playerController then
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】错误: playerController为nil")
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】=== [创建3D展示模型]完毕(失败:PlayerController为空) ===")
        return nil
    end

    -- 当前调用端是否拥有服务端权限，预览模型只允许客户端本地创建
    local hasAuthority = TryCall(function()
        return playerController:HasAuthority()
    end, false)
    ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】HasAuthority=" .. tostring(hasAuthority))
    if hasAuthority then
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】分支: 服务端不创建仅供2D UI使用的本地预览Actor")
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】=== [创建3D展示模型]完毕(失败:调用端为服务端) ===")
        return nil
    else
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】分支: 客户端本地创建预览Actor")
    end

    -- 获取玩家标识
    local playerKey = TryCall(function()
        return UGCGameSystem.GetPlayerKeyByPlayerController(playerController)
    end, nil)
    ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】playerKey=" .. tostring(playerKey))

    if not playerKey then
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】错误: 无法获取playerKey")
        return nil
    end

    -- 使用全局共享状态（用于管理同一Lua环境内的映射关系）
    local state = GetGlobalState()

    -- 检查是否已有有效模型（防止同一玩家重复创建）
    -- 如果指定了新 modelName，说明调用方要切换宠物模型，需要销毁旧模型重建
    local existingActor = state.PreviewModelMap[playerKey]
    if existingActor then
        local isValid = TryCall(function() return UE.IsValid(existingActor) end, false)
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】玩家已有模型，isValid=" .. tostring(isValid))
        if isValid then
            if modelName then
                ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】指定了新模型名，销毁旧模型重建")
                TryCall(function()
                    UGCActorComponentUtility.DestroyActor(existingActor)
                    return true
                end, false)
                state.PreviewModelMap[playerKey] = nil
            else
                ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】已有有效模型，直接返回")
                return existingActor
            end
        else
            ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】旧模型无效，清理引用")
            state.PreviewModelMap[playerKey] = nil
        end
    end

    -- 加载蓝图类
    -- 如果有modelName，构建动态蓝图路径：Asset/Pet3D/{modelName}2D.{modelName}2D_C
    local blueprintPath = BLUEPRINT_RELATIVE_PATH
    if modelName then
        blueprintPath = 'Asset/Pet3D/' .. modelName .. '.' .. modelName .. '_C'
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】使用动态蓝图路径: " .. tostring(blueprintPath))
    end
    local fullPath = TryCall(function()
        return UGCGameSystem.GetUGCResourcesFullPath(blueprintPath)
    end, blueprintPath)
    ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】蓝图路径=" .. tostring(fullPath))

    local modelClass = TryCall(function()
        return UGCObjectUtility.LoadClass(fullPath)
    end, nil)

    if not modelClass then
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】错误: 无法加载蓝图类(" .. tostring(fullPath) .. ")")
        return nil
    end
    ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】蓝图类加载成功: " .. tostring(modelClass))

    -- 靠近本地 Pawn 的客户端独立预览生成位置
    local spawnLocation = GetLocalPreviewSpawnLocation(playerController, ownerPawn)
    if not spawnLocation then
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】错误: 无法计算本地预览生成位置")
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】=== [创建3D展示模型]完毕(失败:生成位置为空) ===")
        return nil
    else
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】分支: 本地预览生成位置有效")
    end
    ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】生成位置: X=" .. spawnLocation.X ..
        ", Y=" .. spawnLocation.Y .. ", Z=" .. spawnLocation.Z)

    -- 生成Actor
    local spawnRotation = { X = 0.0, Y = 0.0, Z = 0.0 }
    local spawnScale = { X = 1.0, Y = 1.0, Z = 1.0 }

    -- SpawnActor 调用是否成功及其返回的预览 Actor 或异常信息
    local spawnOk, spawnResult = pcall(function()
        return UGCActorComponentUtility.SpawnActor(
            playerController,
            modelClass,
            spawnLocation,
            spawnRotation,
            spawnScale,
            ownerPawn
        )
    end)

    if not spawnOk then
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】错误: SpawnActor调用异常, error=" .. tostring(spawnResult) ..
            ", modelClass=" .. tostring(modelClass) .. ", ownerPawn=" .. tostring(ownerPawn))
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】=== [创建3D展示模型]完毕(失败:SpawnActor异常) ===")
        return nil
    else
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】分支: SpawnActor调用未发生异常")
    end

    -- SpawnActor 成功返回的客户端本地预览 Actor
    local modelActor = spawnResult
    if not modelActor then
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】错误: SpawnActor失败")
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】=== [创建3D展示模型]完毕(失败:Actor为空) ===")
        return nil
    else
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】分支: SpawnActor返回有效Actor")
    end
    ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】Actor创建成功: " .. tostring(modelActor) ..
        ", 位置X=" .. tostring(spawnLocation.X))

    -- Owner 已通过 SpawnActor 的官方 Owner 参数设置；客户端不得调用仅服务端可用的 SetOwner
    if ownerPawn then
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】分支: SpawnActor已接收Owner参数, ownerPawn=" .. tostring(ownerPawn))
    else
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】分支: 未提供ownerPawn，SpawnActor使用空Owner")
    end

    -- 本地预览 Actor 不参与网络复制，避免网络相关性和远距离同步影响实机渲染
    -- 关闭移动复制的调用结果与异常信息
    local movementReplicationOk, movementReplicationError = pcall(function()
        modelActor:SetReplicateMovement(false)
    end)
    if movementReplicationOk then
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】分支: bReplicateMovement关闭成功")
    else
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】错误: SetReplicateMovement(false)失败, error=" .. tostring(movementReplicationError))
    end

    -- 关闭 Actor 复制的调用结果与异常信息
    local actorReplicationOk, actorReplicationError = pcall(function()
        modelActor:SetReplicates(false)
    end)
    if actorReplicationOk then
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】分支: bReplicates关闭成功")
    else
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】错误: SetReplicates(false)失败, error=" .. tostring(actorReplicationError))
    end
    ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】复制关闭结果: movementReplicationOk=" ..
        tostring(movementReplicationOk) .. ", actorReplicationOk=" .. tostring(actorReplicationOk))

    -- SceneCapture 仅显示当前预览 Actor 的过滤配置结果
    local sceneFilterConfigured = ConfigurePreviewSceneCaptureFilter(modelActor)
    if sceneFilterConfigured then
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】分支: SceneCapture场景过滤配置成功")
    else
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】错误: SceneCapture场景过滤配置失败，销毁未完成配置的预览Actor")
        -- 过滤配置失败后的预览 Actor 清理结果与异常信息
        local cleanupOk, cleanupError = pcall(function()
            UGCActorComponentUtility.DestroyActor(modelActor)
        end)
        if cleanupOk then
            ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】分支: 过滤失败后的预览Actor清理成功")
        else
            ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】错误: 过滤失败后的预览Actor清理异常, error=" .. tostring(cleanupError))
        end
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】=== [创建3D展示模型]完毕(失败:场景过滤配置失败) ===")
        return nil
    end

    -- 存储到全局映射表
    state.PreviewModelMap[playerKey] = modelActor
    ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】模型已注册到PlayerKey=" .. tostring(playerKey))

    -- 组件注册完成后的 SceneCapture 延迟刷新安排结果
    local captureScheduled = SchedulePreviewSceneCapture(modelActor)
    if captureScheduled then
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】分支: 已安排延迟场景捕获")
    else
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】分支: 延迟场景捕获安排失败，保留Actor并依赖SceneCapture自身刷新")
    end

    ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】=== [创建3D展示模型]完毕(成功) ===")
    return modelActor
end

---销毁3D展示模型
---@param playerController UGCPlayerController_C 玩家控制器
---@return boolean 是否成功销毁
function Pet3DDisplayManager.DestroyPreviewModel(playerController)
    ugcprint("【Pet3DDisplayManager+DestroyPreviewModel】=== 开始[销毁3D展示模型] ===")

    ugcprint("【Pet3DDisplayManager+DestroyPreviewModel】playerController=" .. tostring(playerController))

    if not playerController then
        ugcprint("【Pet3DDisplayManager+DestroyPreviewModel】错误: playerController为nil")
        return false
    end

    local playerKey = TryCall(function()
        return UGCGameSystem.GetPlayerKeyByPlayerController(playerController)
    end, nil)
    ugcprint("【Pet3DDisplayManager+DestroyPreviewModel】playerKey=" .. tostring(playerKey))

    if not playerKey then
        ugcprint("【Pet3DDisplayManager+DestroyPreviewModel】错误: 无法获取playerKey")
        return false
    end

    local state = GetGlobalState()

    local modelActor = state.PreviewModelMap[playerKey]
    if not modelActor then
        ugcprint("【Pet3DDisplayManager+DestroyPreviewModel】未找到PlayerKey=" .. tostring(playerKey) .. "对应的模型")
        return false
    end
    ugcprint("【Pet3DDisplayManager+DestroyPreviewModel】找到模型Actor: " .. tostring(modelActor))

    -- 销毁客户端本地预览 Actor
    local destroyResult = TryCall(function()
        UGCActorComponentUtility.DestroyActor(modelActor)
        return true
    end, false)

    if not destroyResult then
        ugcprint("【Pet3DDisplayManager+DestroyPreviewModel】警告: Destroy调用返回false")
    end

    state.PreviewModelMap[playerKey] = nil
    ugcprint("【Pet3DDisplayManager+DestroyPreviewModel】模型映射已清理")

    ugcprint("【Pet3DDisplayManager+DestroyPreviewModel】=== [销毁3D展示模型]完毕(成功) ===")
    return true
end

---旋转指定玩家的3D展示模型
---@param playerController UGCPlayerController_C 玩家控制器
---@param yawDelta number 旋转角度（正数=向右，负数=向左）
---@return boolean 是否成功旋转
function Pet3DDisplayManager.RotatePreviewModel(playerController, yawDelta)
    ugcprint("【Pet3DDisplayManager+RotatePreviewModel】=== 开始[旋转3D展示模型] ===")
    ugcprint("【Pet3DDisplayManager+RotatePreviewModel】playerController=" .. tostring(playerController) ..
        ", yawDelta=" .. tostring(yawDelta))

    if not playerController then
        ugcprint("【Pet3DDisplayManager+RotatePreviewModel】错误: playerController为nil")
        return false
    end

    local state = GetGlobalState()
    local playerKey = TryCall(function()
        return UGCGameSystem.GetPlayerKeyByPlayerController(playerController)
    end, nil)
    ugcprint("【Pet3DDisplayManager+RotatePreviewModel】playerKey=" .. tostring(playerKey))

    if not playerKey then
        ugcprint("【Pet3DDisplayManager+RotatePreviewModel】错误: 无法获取playerKey")
        return false
    end

    local modelActor = state.PreviewModelMap[playerKey]
    if not modelActor then
        ugcprint("【Pet3DDisplayManager+RotatePreviewModel】未找到PlayerKey=" .. tostring(playerKey) .. "对应的模型")
        ugcprint("【Pet3DDisplayManager+RotatePreviewModel】=== [旋转模型]完毕(失败:未找到模型) ===")
        return false
    end
    ugcprint("【Pet3DDisplayManager+RotatePreviewModel】找到模型Actor: " .. tostring(modelActor))

    -- 只旋转SkeletalMesh组件的世界旋转（SceneCapture2D不动）
    -- K2_AddWorldRotation 直接增量旋转Mesh组件，不影响同Actor的SceneCapture
    local skeletalMesh = modelActor.SkeletalMesh
    if not skeletalMesh then
        ugcprint("【Pet3DDisplayManager+RotatePreviewModel】错误: 模型没有SkeletalMesh组件")
        ugcprint("【Pet3DDisplayManager+RotatePreviewModel】=== [旋转3D展示模型]完毕(失败) ===")
        return false
    end
    local deltaRotation = { Pitch = 0, Yaw = yawDelta, Roll = 0 }
    local ok, err = pcall(function()
        skeletalMesh:K2_AddWorldRotation(deltaRotation, false, nil, true)
        return true
    end)
    if ok then
        ugcprint("【Pet3DDisplayManager+RotatePreviewModel】Mesh旋转成功: Delta=" .. tostring(yawDelta))
    else
        ugcprint("【Pet3DDisplayManager+RotatePreviewModel】Mesh旋转失败: " .. tostring(err))
        ugcprint("【Pet3DDisplayManager+RotatePreviewModel】=== [旋转3D展示模型]完毕(失败) ===")
        return false
    end

    ugcprint("【Pet3DDisplayManager+RotatePreviewModel】=== [旋转3D展示模型]完毕(成功) ===")
    return true
end

---获取指定玩家的展示模型
---@param playerController UGCPlayerController_C 玩家控制器
---@return AActor|nil 模型Actor
function Pet3DDisplayManager.GetPreviewModel(playerController)
    local state = GetGlobalState()
    local playerKey = TryCall(function()
        return UGCGameSystem.GetPlayerKeyByPlayerController(playerController)
    end, nil)
    if not playerKey then
        return nil
    end
    return state.PreviewModelMap[playerKey]
end

return Pet3DDisplayManager
