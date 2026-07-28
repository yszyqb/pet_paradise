---@class TargetDummy_C:BP_UGC_DamagableActor_C
---@field Widget UWidgetComponent
---@field HittBox UBoxComponent
---@field StaticMesh UStaticMeshComponent
--Edit Below--
local TargetDummy = {
    CurrencyItemID = 8310001,   -- 货币物品ID
    CurrencyCount = 1,          -- 每次受击给多少货币
}

function TargetDummy:ReceiveBeginPlay()
    -- 设置固定生成位置
    -- local FixedLocation = Vector.New(18807.416016, 38164.175781, 250.909698)
    -- self:K2_SetActorLocation(FixedLocation, false, nil, true)

    -- 仅在服务端设置血量
    if self:HasAuthority() then
        ugcprint("TargetDummy:ReceiveBeginPlay -- 标靶开始播放")
        ugcprint("TargetDummy:ReceiveBeginPlay -- 标靶血量由蓝图属性提供（死亡后由SpawnBox管理器重生）")
    end
end

---受击事件：每次被玩家打中就给货币
---生效范围：服务器
---@param DamageCauser AActor 伤害来源
---@param EventInstigator AController 伤害来源的Controller
---@param Damage float 伤害值
---@param DamageContext FGameMagnitudeContext 伤害上下文
function TargetDummy:PostTakeDamageEvent(Arg1, Arg2, Arg3, DamageContext)
    -- 兼容旧版 Damage-first 和当前 Damager-first 两种事件参数顺序。
    local DamageCauser = Arg1
    local EventInstigator = Arg2
    local Damage = Arg3
    if type(Arg1) == "number" then
        Damage = Arg1
        EventInstigator = Arg2
        DamageCauser = Arg3
    end
    ugcprint(string.format("TargetDummy:PostTakeDamageEvent -- 受击伤害=%s, EventInstigator=%s, DamageCauser=%s",
        tostring(Damage), tostring(EventInstigator), tostring(DamageCauser)))
    
    if not self:HasAuthority() then
        ugcprint("TargetDummy:PostTakeDamageEvent -- 错误: 仅在服务端生效")
        return
    end
    ugcprint("TargetDummy:PostTakeDamageEvent -- EventInstigator=%s", tostring(EventInstigator))
    -- 优先使用事件控制器；事件控制器缺失时从DamageContext还原攻击者。
    local ContextInstigator = nil
    local ContextCauser = nil
    if DamageContext then
        pcall(function()
            ContextInstigator = UGCAttributeSystem.GetInstigatorFromContext(DamageContext)
            ContextCauser = UGCAttributeSystem.GetCauserFromContext(DamageContext)
        end)
    end
    EventInstigator = EventInstigator or ContextInstigator
    DamageCauser = DamageCauser or ContextCauser

    -- 获取攻击者玩家Pawn
    local AttackerPawn = nil
    pcall(function()
        AttackerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(EventInstigator)
    end)
    ugcprint("TargetDummy:PostTakeDamageEvent -- EventInstigator=%s, AttackerPawn=%s", tostring(EventInstigator), tostring(AttackerPawn))
    if not AttackerPawn then
        ugcprint("TargetDummy:PostTakeDamageEvent -- 错误: 无法通过EventInstigator获取AttackerPawn, 尝试通过DamageCauser获取")
        -- 备用方案：通过DamageCauser获取Pawn
        local DamageCauserPawn = nil
        pcall(function()
            local DamageCauserController = UGCGameSystem.GetPlayerControllerByPawn(DamageCauser)
            DamageCauserPawn = UGCGameSystem.GetPlayerPawnByPlayerController(DamageCauserController)
        end)
        if not DamageCauserPawn then
            ugcprint("TargetDummy:PostTakeDamageEvent -- 错误: 两种方式都无法获取攻击者Pawn")
            return
        end
        AttackerPawn = DamageCauserPawn
    end
    
    -- 给玩家添加等量伤害的金币（ItemID=8310001）
    local GoldCount = math.floor((tonumber(Damage) or 0) / 10)
    ugcprint(string.format("TargetDummy:PostTakeDamageEvent -- AttackerPawn=%s, GoldCount=%d", tostring(AttackerPawn), GoldCount))
    if GoldCount > 0 then
        UGCAttributeSystem.AddGameAttributeValue(AttackerPawn, "Gold", GoldCount)
    end
end

---死亡事件：通知SpawnBox管理器，3秒后重生
---生效范围：服务器
---@param KillingDamage float 杀死伤害值
---@param EventInstigator AController 杀死来源的Controller
---@param DamageCauser AActor 杀死来源
---@param DamageEvent FDamageEvent 杀死事件
---@param DamageTypeID FDamageType 杀死类型
function TargetDummy:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if not self:HasAuthority() then
        return
    end

    ugcprint("TargetDummy:BPDie -- 标靶死亡，通知管理器3秒后重生")

    -- 通知SpawnBox管理类处理重生
    if _G.SpawnBoxManager and UGCObjectUtility.IsObjectValid(_G.SpawnBoxManager) then
        _G.SpawnBoxManager:OnBoxDied(self)
    end

    -- 销毁自身
    UGCActorComponentUtility.DestroyActor(self)
end

function TargetDummy:GetReplicatedProperties()
    return
end

-- [Editor Generated Lua] function define Begin:
function TargetDummy:LuaInit()
    if self.bInitDoOnce then
        return;
    end
    self.bInitDoOnce = true;
    -- [Editor Generated Lua] BindingProperty Begin:
    -- [Editor Generated Lua] BindingProperty End;
    
    -- [Editor Generated Lua] BindingEvent Begin:
    -- [Editor Generated Lua] BindingEvent End;
end

-- [Editor Generated Lua] function define End;

return TargetDummy
