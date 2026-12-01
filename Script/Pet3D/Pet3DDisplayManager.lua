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
    -- 用 rawget 直接读原始表，避免 _G 的 __index 元表在键不存在时打印
    -- "try to index _Pet3DDisplayManager which does not exist in mt" 告警。
    -- rawget 在部分沙箱环境不可用，因此包一层 pcall 并回退到 nil。
    local ReadOk, ExistingState = pcall(rawget, _G, GLOBAL_KEY)
    if not ReadOk then
        ExistingState = nil
    end
    if not ExistingState then
        ExistingState = {
            PreviewModelMap = {},
        }
        _G[GLOBAL_KEY] = ExistingState
    end
    return ExistingState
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
    --[[ output log disabled ]]

    -- 当前调用端是否拥有服务端权限，用于确认预览逻辑实际执行端
    local hasAuthority = TryCall(function()
        return playerController and playerController:HasAuthority()
    end, false)
    --[[ output log disabled ]]



    -- 用于定位预览空间的本地 Pawn
    local localPawn = ownerPawn
    if localPawn then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
        localPawn = TryCall(function()
            return UGCGameSystem.GetPlayerPawnByPlayerController(playerController)
        end, nil)
    end

    if not localPawn then
        ugcprint("【Pet3DDisplayManager+GetLocalPreviewSpawnLocation】错误: 无法获取本地Pawn")
        ugcprint("【Pet3DDisplayManager+GetLocalPreviewSpawnLocation】=== [计算本地预览位置]完毕：失败(Pawn为空) ===")
        return nil
    else
        --[[ output log disabled ]]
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
        --[[ output log disabled ]]
    end

    -- 靠近本地 Pawn 且位于其正下方的独立预览坐标
    local spawnLocation = {
        X = pawnLocation.X,
        Y = pawnLocation.Y,
        Z = pawnLocation.Z + PREVIEW_VERTICAL_OFFSET
    }
    --[[ output log disabled ]]



    --[[ output log disabled ]]
    return spawnLocation
end

---配置预览 SceneCapture 仅渲染当前预览 Actor 的图元组件
---使用 ShowOnly 列表过滤附近地面、建筑、玩家和其他场景内容
---@param modelActor AActor 预览模型 Actor
---@return boolean 是否成功启用仅显示预览模型的过滤模式
local function ConfigurePreviewSceneCaptureFilter(modelActor)
    --[[ output log disabled ]]

    -- 预览 Actor 当前是否有效
    local actorIsValid = TryCall(function()
        return modelActor and UE.IsValid(modelActor)
    end, false)
    --[[ output log disabled ]]

    if not actorIsValid then
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】错误: 预览Actor无效")
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】=== [配置预览场景过滤]完毕：失败(Actor无效) ===")
        return false
    else
        --[[ output log disabled ]]
    end

    -- 蓝图中的 SceneCaptureComponent2D 组件引用
    local sceneCapture = modelActor.SceneCaptureComponent2D
    -- 蓝图中需要显示到2D UI的骨骼网格组件引用
    local skeletalMesh = modelActor.SkeletalMesh
    --[[ output log disabled ]]

    if not sceneCapture then
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】错误: 蓝图缺少SceneCaptureComponent2D")
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】=== [配置预览场景过滤]完毕：失败(SceneCapture为空) ===")
        return false
    else
        --[[ output log disabled ]]
    end
    if not skeletalMesh then
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】错误: 蓝图缺少SkeletalMesh")
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】=== [配置预览场景过滤]完毕：失败(SkeletalMesh为空) ===")
        return false
    else
        --[[ output log disabled ]]
    end

    -- 官方枚举中的仅显示列表渲染模式
    local showOnlyRenderMode = ESceneCapturePrimitiveRenderMode and
        ESceneCapturePrimitiveRenderMode.PRM_UseShowOnlyList or nil
    --[[ output log disabled ]]

    if not showOnlyRenderMode then
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】错误: PRM_UseShowOnlyList枚举不可用")
        ugcprint("【Pet3DDisplayManager+ConfigurePreviewSceneCaptureFilter】=== [配置预览场景过滤]完毕：失败(枚举不可用) ===")
        return false
    else
        --[[ output log disabled ]]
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
        --[[ output log disabled ]]
        --[[ output log disabled ]]

        --[[ output log disabled ]]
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
    --[[ output log disabled ]]

    -- 预览 Actor 当前是否仍然有效
    local actorIsValid = TryCall(function()
        return modelActor and UE.IsValid(modelActor)
    end, false)
    --[[ output log disabled ]]

    if not actorIsValid then
        ugcprint("【Pet3DDisplayManager+RefreshPreviewSceneCapture】错误: 延迟回调执行时预览Actor已无效")
        ugcprint("【Pet3DDisplayManager+RefreshPreviewSceneCapture】=== [刷新预览场景捕获]完毕：失败(Actor无效) ===")
        return false
    else
        --[[ output log disabled ]]
    end

    -- 蓝图中的 SceneCaptureComponent2D 组件引用
    local sceneCapture = modelActor.SceneCaptureComponent2D
    if not sceneCapture then
        ugcprint("【Pet3DDisplayManager+RefreshPreviewSceneCapture】错误: 蓝图缺少SceneCaptureComponent2D, modelActor=" .. tostring(modelActor))
        ugcprint("【Pet3DDisplayManager+RefreshPreviewSceneCapture】=== [刷新预览场景捕获]完毕：失败(组件为空) ===")
        return false
    else
        --[[ output log disabled ]]
    end

    -- SceneCapture 是否已由引擎逐帧刷新
    local captureEveryFrame = TryCall(function()
        return sceneCapture.bCaptureEveryFrame
    end, false)
    --[[ output log disabled ]]



    if captureEveryFrame then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
        -- 手动捕获调用是否成功
        local captureOk, captureError = pcall(function()
            sceneCapture:CaptureScene()
        end)
        if captureOk then
            --[[ output log disabled ]]
        else
            ugcprint("【Pet3DDisplayManager+RefreshPreviewSceneCapture】错误: CaptureScene调用失败, error=" .. tostring(captureError))
            ugcprint("【Pet3DDisplayManager+RefreshPreviewSceneCapture】=== [刷新预览场景捕获]完毕：失败(CaptureScene异常) ===")
            return false
        end
    end

    --[[ output log disabled ]]
    return true
end

---安排组件注册后的预览 SceneCapture 刷新检查
---@param modelActor AActor 预览模型 Actor
---@return boolean 定时器是否成功创建
local function SchedulePreviewSceneCapture(modelActor)
    --[[ output log disabled ]]
    --[[ output log disabled ]]


    -- 定时器创建结果与异常信息
    local timerOk, timerResult = pcall(function()
        -- 延迟回调：等待蓝图组件完成注册后刷新 SceneCapture
        return UGCGameSystem.SetTimer(modelActor, function()
            --[[ output log disabled ]]
            -- 延迟刷新执行结果
            local refreshResult = RefreshPreviewSceneCapture(modelActor)
            --[[ output log disabled ]]
            ugcprint("【Pet3DDisplayManager+SchedulePreviewSceneCapture】=== [执行延迟场景捕获回调]完毕：" ..
                (refreshResult and "成功" or "失败") .. " ===")
        end, CAPTURE_DELAY_SECONDS, false)
    end)
    if timerOk then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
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
    --[[ output log disabled ]]

    -- 数据层日志
    --[[ output log disabled ]]


    if not playerController then
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】错误: playerController为nil")
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】=== [创建3D展示模型]完毕(失败:PlayerController为空) ===")
        return nil
    end

    -- 当前调用端是否拥有服务端权限，预览模型只允许客户端本地创建
    local hasAuthority = TryCall(function()
        return playerController:HasAuthority()
    end, false)
    --[[ output log disabled ]]
    if hasAuthority then
        --[[ output log disabled ]]
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】=== [创建3D展示模型]完毕(失败:调用端为服务端) ===")
        return nil
    else
        --[[ output log disabled ]]
    end

    -- 获取玩家标识
    local playerKey = TryCall(function()
        return UGCGameSystem.GetPlayerKeyByPlayerController(playerController)
    end, nil)
    --[[ output log disabled ]]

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
        --[[ output log disabled ]]
        if isValid then
            if modelName then
                --[[ output log disabled ]]
                -- 与 DestroyPreviewModel 同口径：切模型重建前先停捕获，避免销毁瞬间以空 Shader 绘制
                local oldSceneCapture = TryCall(function()
                    return existingActor.SceneCaptureComponent2D
                end, nil)
                if oldSceneCapture then
                    pcall(function()
                        oldSceneCapture.bCaptureEveryFrame = false
                        oldSceneCapture.bCaptureOnMovement = false
                    end)
                end
                TryCall(function()
                    UGCActorComponentUtility.DestroyActor(existingActor)
                    return true
                end, false)
                state.PreviewModelMap[playerKey] = nil
            else
                --[[ output log disabled ]]
                return existingActor
            end
        else
            --[[ output log disabled ]]
            state.PreviewModelMap[playerKey] = nil
        end
    end

    -- 加载蓝图类
    -- 如果有modelName，构建动态蓝图路径：Asset/Pet3D/{modelName}2D.{modelName}2D_C
    local blueprintPath = BLUEPRINT_RELATIVE_PATH
    if modelName then
        blueprintPath = 'Asset/Pet3D/' .. modelName .. '.' .. modelName .. '_C'
        --[[ output log disabled ]]
    end
    local fullPath = TryCall(function()
        return UGCGameSystem.GetUGCResourcesFullPath(blueprintPath)
    end, blueprintPath)
    --[[ output log disabled ]]

    local modelClass = TryCall(function()
        return UGCObjectUtility.LoadClass(fullPath)
    end, nil)

    if not modelClass then
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】错误: 无法加载蓝图类(" .. tostring(fullPath) .. ")")
        return nil
    end
    --[[ output log disabled ]]

    -- 靠近本地 Pawn 的客户端独立预览生成位置
    local spawnLocation = GetLocalPreviewSpawnLocation(playerController, ownerPawn)
    if not spawnLocation then
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】错误: 无法计算本地预览生成位置")
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】=== [创建3D展示模型]完毕(失败:生成位置为空) ===")
        return nil
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]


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
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]


    -- Owner 已通过 SpawnActor 的官方 Owner 参数设置；客户端不得调用仅服务端可用的 SetOwner
    if ownerPawn then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end

    -- 本地预览 Actor 不参与网络复制，避免网络相关性和远距离同步影响实机渲染
    -- 关闭移动复制的调用结果与异常信息
    local movementReplicationOk, movementReplicationError = pcall(function()
        modelActor:SetReplicateMovement(false)
    end)
    if movementReplicationOk then
        --[[ output log disabled ]]
    else
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】错误: SetReplicateMovement(false)失败, error=" .. tostring(movementReplicationError))
    end

    -- 关闭 Actor 复制的调用结果与异常信息
    local actorReplicationOk, actorReplicationError = pcall(function()
        modelActor:SetReplicates(false)
    end)
    if actorReplicationOk then
        --[[ output log disabled ]]
    else
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】错误: SetReplicates(false)失败, error=" .. tostring(actorReplicationError))
    end
    --[[ output log disabled ]]


    -- SceneCapture 仅显示当前预览 Actor 的过滤配置结果
    local sceneFilterConfigured = ConfigurePreviewSceneCaptureFilter(modelActor)
    if sceneFilterConfigured then
        --[[ output log disabled ]]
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
    --[[ output log disabled ]]

    -- 组件注册完成后的 SceneCapture 延迟刷新安排结果
    local captureScheduled = SchedulePreviewSceneCapture(modelActor)
    if captureScheduled then
        --[[ output log disabled ]]
    else
        ugcprint("【Pet3DDisplayManager+SpawnPreviewModel】分支: 延迟场景捕获安排失败，保留Actor并依赖SceneCapture自身刷新")
    end

    --[[ output log disabled ]]
    return modelActor
end

---销毁3D展示模型
---@param playerController UGCPlayerController_C 玩家控制器
---@return boolean 是否成功销毁
function Pet3DDisplayManager.DestroyPreviewModel(playerController)
    --[[ output log disabled ]]

    --[[ output log disabled ]]

    if not playerController then
        ugcprint("【Pet3DDisplayManager+DestroyPreviewModel】错误: playerController为nil")
        return false
    end

    local playerKey = TryCall(function()
        return UGCGameSystem.GetPlayerKeyByPlayerController(playerController)
    end, nil)
    --[[ output log disabled ]]

    if not playerKey then
        ugcprint("【Pet3DDisplayManager+DestroyPreviewModel】错误: 无法获取playerKey")
        return false
    end

    local state = GetGlobalState()

    local modelActor = state.PreviewModelMap[playerKey]
    if not modelActor then
        --[[ output log disabled ]]
        return false
    end
    --[[ output log disabled ]]

    -- 先停掉预览 SceneCapture 的自动捕获，再销毁 Actor。
    -- 若捕获仍处于逐帧状态，Actor 被销毁的同帧里 SceneCapture 仍可能提交一次绘制，
    -- 此时预览网格的着色器绑定已失效，引擎会以空 Shader 绘制并触发 D3D11 断言
    -- （BufferLayout.GetHash() == Shader->ShaderResourceTable... ）。先停捕获可消除该竞态。
    local previewSceneCapture = TryCall(function()
        return modelActor.SceneCaptureComponent2D
    end, nil)
    if previewSceneCapture then
        local stopCaptureOk, stopCaptureError = pcall(function()
            previewSceneCapture.bCaptureEveryFrame = false
            previewSceneCapture.bCaptureOnMovement = false
        end)
        if not stopCaptureOk then
            ugcprint("【Pet3DDisplayManager+DestroyPreviewModel】警告: 停止SceneCapture失败, error=" .. tostring(stopCaptureError))
        end
    end

    -- 销毁客户端本地预览 Actor
    local destroyResult = TryCall(function()
        UGCActorComponentUtility.DestroyActor(modelActor)
        return true
    end, false)

    if not destroyResult then
        ugcprint("【Pet3DDisplayManager+DestroyPreviewModel】警告: Destroy调用返回false")
    end

    state.PreviewModelMap[playerKey] = nil
    --[[ output log disabled ]]

    --[[ output log disabled ]]
    return true
end

---旋转指定玩家的3D展示模型
---@param playerController UGCPlayerController_C 玩家控制器
---@param yawDelta number 旋转角度（正数=向右，负数=向左）
---@return boolean 是否成功旋转
function Pet3DDisplayManager.RotatePreviewModel(playerController, yawDelta)
    --[[ output log disabled ]]
    --[[ output log disabled ]]


    if not playerController then
        ugcprint("【Pet3DDisplayManager+RotatePreviewModel】错误: playerController为nil")
        return false
    end

    local state = GetGlobalState()
    local playerKey = TryCall(function()
        return UGCGameSystem.GetPlayerKeyByPlayerController(playerController)
    end, nil)
    --[[ output log disabled ]]

    if not playerKey then
        ugcprint("【Pet3DDisplayManager+RotatePreviewModel】错误: 无法获取playerKey")
        return false
    end

    local modelActor = state.PreviewModelMap[playerKey]
    if not modelActor then
        --[[ output log disabled ]]
        ugcprint("【Pet3DDisplayManager+RotatePreviewModel】=== [旋转模型]完毕(失败:未找到模型) ===")
        return false
    end
    --[[ output log disabled ]]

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
        --[[ output log disabled ]]
    else
        ugcprint("【Pet3DDisplayManager+RotatePreviewModel】Mesh旋转失败: " .. tostring(err))
        ugcprint("【Pet3DDisplayManager+RotatePreviewModel】=== [旋转3D展示模型]完毕(失败) ===")
        return false
    end

    --[[ output log disabled ]]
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
