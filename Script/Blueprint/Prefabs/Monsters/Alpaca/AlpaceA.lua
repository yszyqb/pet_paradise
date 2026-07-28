---@class AlpaceA_C:Pet_C
---@field SpotLight USpotLightComponent
---@field HitBox_0 UCapsuleComponent
--Edit Below--
---@class AlpaceA_C:BP_UGC_GenericMobPawn_Base_C
---@field HitBox UCapsuleComponent
local Pet = require("Script.Blueprint.Prefabs.Monsters.Pet")
local AlpaceA = {
    bInitDoOnce = false,
    EffectComponents = {},
}

setmetatable(AlpaceA, { __index = Pet })

function AlpaceA:ReceiveBeginPlay()
    AlpaceA.SuperClass.ReceiveBeginPlay(self)
    -- 粒子特效只能在客户端生成（SpawnEmitterAttached）生效范围：客户端
    -- 服务端不执行视觉特效
    if not self:HasAuthority() then
        ugcprint("[AlpaceA+ReceiveBeginPlay] 客户端开始生成宠物特效装饰")
        self:SpawnPetEffects()
    end
end

function AlpaceA:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
    return 0
end

function AlpaceA:SpawnPetEffects()
    ugcprint("[AlpaceA+SpawnPetEffects] 开始生成宠物特效装饰")

    local RootComponent = nil
    local ok, result = pcall(function()
        return self:K2_GetRootComponent()
    end)
    if ok and result then
        RootComponent = result
        ugcprint("[AlpaceA+SpawnPetEffects] 成功获取根组件")
    else
        ugcprint("[AlpaceA+SpawnPetEffects] 错误: 无法获取根组件")
        return
    end

    -- 粒子系统资源路径
    local EffectAssetPath = "Asset/Particles/ss.ss"
    

    local ParticleSystem = nil

    -- 方式1: 同步加载
    local loadOk, loadResult = pcall(function()
        local FullPath = UGCGameSystem.GetUGCResourcesFullPath(EffectAssetPath)
        ugcprint("[AlpaceA+SpawnPetEffects] 完整路径: " .. tostring(FullPath))
        if FullPath then
            return UGCObjectUtility.LoadObject(FullPath)
        end
        return nil
    end)
    if loadOk and loadResult then
        ParticleSystem = loadResult
        ugcprint("[AlpaceA+SpawnPetEffects] 方式1同步加载成功")
    end

    -- 方式2: 异步加载（同步加载失败时的备选）
    if not ParticleSystem then
        ugcprint("[AlpaceA+SpawnPetEffects] 方式1失败，尝试异步加载")
        local asyncDone = false
        local asyncResult = nil
        UGCObjectUtility.AsyncLoadObject(
            UGCGameSystem.GetUGCResourcesFullPath(EffectAssetPath),
            function(LoadedObj)
                asyncResult = LoadedObj
                asyncDone = true
                ugcprint("[AlpaceA+SpawnPetEffects] 异步加载回调触发，结果: " .. tostring(LoadedObj))
            end,
            nil
        )
        -- 给异步加载一些时间（注意：这里只是fallback，异步回调可能在后续帧触发）
        if asyncDone and asyncResult then
            ParticleSystem = asyncResult
            ugcprint("[AlpaceA+SpawnPetEffects] 异步加载成功")
        end
    end

    if not ParticleSystem then
        ugcprint("[AlpaceA+SpawnPetEffects] 警告: 所有方式均无法加载粒子系统")
        ugcprint("[AlpaceA+SpawnPetEffects] 请确保 " .. EffectAssetPath .. " 是有效的UGC粒子系统")
        ugcprint("[AlpaceA+SpawnPetEffects] 注意: NewParticleSystem需要在编辑器中添加至少一个发射器")
        return
    end

    local spawnSuccess, EmitterComponent = pcall(function()
        return UGCGameSystem.SpawnEmitterAttached(
            ParticleSystem,           -- 粒子系统模板：LoadObject加载成功的UParticleSystem对象
            RootComponent,            -- 附加目标组件：特效将跟随此组件移动，通常为根组件或骨骼网格组件
            "None",                   -- 插槽名称：指定组件上的骨骼插槽/命名点。
                                      -- "None" = 无插槽，在组件原点生成
                                      -- 常见值："head"(头部) "spine"(脊椎) "root"(根部)
                                      -- 注意：只有附加到骨骼网格组件时插槽才生效
            { X = 0, Y = 0, Z = -120 }, -- 位置偏移(Location)：
                                      -- LocationType=0时=相对附加组件的偏移量(单位:cm)
                                      -- LocationType=1时=绝对世界坐标
                                      -- Z轴向上偏移示例：{X=0, Y=0, Z=120} = 头顶上方120cm
                                      -- X轴向前偏移示例：{X=50, Y=0, Z=0} = 前方50cm
            { X = 0, Y = 0, Z = 0 }, -- 旋转偏移(Rotation)：Pitch/Yaw/Roll角度
                                      -- 示例：{X=0, Y=0, Z=180} = 绕Z轴旋转180度
            { X = 1, Y = 1, Z = 1 }, -- 缩放(Scale)：XYZ轴缩放比例
                                      -- 示例：{X=2, Y=2, Z=2} = 放大2倍
                                      -- 示例：{X=0.5, Y=0.5, Z=0.5} = 缩小到50%
            0                         -- LocationType：位置坐标模式
                                      -- 0 = KeepRelativeOffset(相对偏移，默认方式)
                                      -- 1 = KeepWorldPosition(绝对世界位置)
                                      -- 2 = SnapToTarget(对齐目标，忽略偏移)
                                      -- 3 = SnapToTargetIncludingScale(对齐目标+缩放)
        )
    end)

    if spawnSuccess and EmitterComponent then
        ugcprint("[AlpaceA+SpawnPetEffects] 成功生成粒子特效并附加到宠物")
        table.insert(self.EffectComponents, EmitterComponent)
    else
        ugcprint("[AlpaceA+SpawnPetEffects] 错误: 生成粒子特效失败")
    end
    ugcprint("[AlpaceA+SpawnPetEffects] 宠物特效装饰生成流程完成")
end

function AlpaceA:CleanupPetEffects()
    ugcprint("[AlpaceA+CleanupPetEffects] 开始清理宠物特效装饰")
    for i, Component in ipairs(self.EffectComponents) do
        if Component then
            local cleanOk, err = pcall(function()
                Component:DestroyComponent(false)
            end)
            if not cleanOk then
                ugcprint("[AlpaceA+CleanupPetEffects] 销毁特效组件失败，索引=" .. tostring(i) .. " 错误=" .. tostring(err))
            end
        end
    end
    self.EffectComponents = {}
    ugcprint("[AlpaceA+CleanupPetEffects] 宠物特效装饰清理完成")
end

function AlpaceA:ReceiveEndPlay()
    ugcprint("[AlpaceA+ReceiveEndPlay] 宠物销毁，清理特效装饰")
    self:CleanupPetEffects()
    if AlpaceA.SuperClass and AlpaceA.SuperClass.ReceiveEndPlay then
        AlpaceA.SuperClass.ReceiveEndPlay(self)
    end
end

function AlpaceA:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    ugcprint("[AlpaceA+BPDie] 宠物死亡，清理特效装饰")
    self:CleanupPetEffects()
    if self:HasAuthority() then
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

return AlpaceA
