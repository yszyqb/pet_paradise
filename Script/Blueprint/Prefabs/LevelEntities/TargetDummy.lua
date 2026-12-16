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
        --[[ output log disabled ]]
    end
end

---受击事件：每次被玩家打中就给货币
---生效范围：服务器
---@param DamageCauser AActor 伤害来源
---@param EventInstigator AController 伤害来源的Controller
---@param Damage float 伤害值
---@param DamageContext FGameMagnitudeContext 伤害上下文
function TargetDummy:PostTakeDamageEvent(Arg1, Arg2, Arg3, DamageContext)
    ugcprint("【TargetDummy+PostTakeDamageEvent】=== [处理惊喜礼盒受击收益]开始 ===")
    -- 兼容旧版 Damage-first 和当前 Damager-first 两种事件参数顺序。
    local DamageCauser = Arg1 -- 伤害来源Actor
    local EventInstigator = Arg2 -- 伤害来源控制器
    local Damage = Arg3 -- 本次伤害值
    if type(Arg1) == "number" then
        Damage = Arg1
        EventInstigator = Arg2
        DamageCauser = Arg3
    end
    --[[ output log disabled ]]

    
    if self:HasAuthority() then
        ugcprint("【TargetDummy+PostTakeDamageEvent】分支: 服务端处理惊喜礼盒受击收益")
    else
        ugcprint("【TargetDummy+PostTakeDamageEvent】分支: 客户端不发放惊喜礼盒收益, self=" .. tostring(self) .. ", HasAuthority=false")
        ugcprint("【TargetDummy+PostTakeDamageEvent】=== [处理惊喜礼盒受击收益]完毕：客户端跳过 ===")
        return
    end
    --[[ output log disabled ]]
    -- 优先使用事件控制器；事件控制器缺失时从DamageContext还原攻击者。
    local ContextInstigator = nil -- 从伤害上下文恢复的攻击者控制器
    local ContextCauser = nil -- 从伤害上下文恢复的伤害来源Actor
    if DamageContext then
        pcall(function()
            ContextInstigator = UGCAttributeSystem.GetInstigatorFromContext(DamageContext)
            ContextCauser = UGCAttributeSystem.GetCauserFromContext(DamageContext)
        end)
    end
    EventInstigator = EventInstigator or ContextInstigator
    DamageCauser = DamageCauser or ContextCauser

    -- 获取攻击者玩家Pawn
    local AttackerPawn = nil -- 实际获得惊喜礼盒金币的玩家Pawn
    pcall(function()
        AttackerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(EventInstigator)
    end)
    --[[ output log disabled ]]
    if not AttackerPawn then
        ugcprint("【TargetDummy+PostTakeDamageEvent】错误: 无法通过EventInstigator获取AttackerPawn，尝试通过DamageCauser获取")
        -- 备用方案：通过DamageCauser获取Pawn
        local DamageCauserPawn = nil -- 通过伤害来源Actor恢复的玩家Pawn
        pcall(function()
            local DamageCauserController = UGCGameSystem.GetPlayerControllerByPlayerPawn(DamageCauser) -- 伤害来源Actor对应的玩家控制器
            DamageCauserPawn = UGCGameSystem.GetPlayerPawnByPlayerController(DamageCauserController)
        end)
        if not DamageCauserPawn then
            ugcprint("【TargetDummy+PostTakeDamageEvent】错误: 两种方式都无法获取攻击者Pawn")
            ugcprint("【TargetDummy+PostTakeDamageEvent】=== [处理惊喜礼盒受击收益]完毕：无法识别攻击者 ===")
            return
        end
        AttackerPawn = DamageCauserPawn
    end
    
    -- 给玩家添加伤害值十分之一的金币，并通知对应客户端播放金币特效和推进新手引导。
    local owner=EventInstigator or UGCGameSystem.GetPlayerControllerByPlayerPawn(AttackerPawn)
    local step=require("Script.Function.NewPlayerTutorialRewardState").RequiredStep(owner)
    if step and step~=6 then return end
    local GoldCount = math.floor((tonumber(Damage) or 0) / 10) -- 本次攻击惊喜礼盒获得的金币
    local bonuses = require("Script.Common.Utils.TitleSystem").GetProgressionBonuses(EventInstigator or AttackerPawn)
    if bonuses and GoldCount > 0 then
        local effects = bonuses.effects
        GoldCount = math.floor(GoldCount * (1 + (effects.BoxGold or 0)))
        if effects.BoxDoubleChance and math.random() < effects.BoxDoubleChance then GoldCount = GoldCount * 2 end
    end
    ugcprint("【TargetDummy+PostTakeDamageEvent】数据: Damage=" .. tostring(Damage) .. ", GoldCount=" .. tostring(GoldCount) .. ", AttackerPawn=" .. tostring(AttackerPawn) .. ", EventInstigator=" .. tostring(EventInstigator) .. ", self=" .. tostring(self) .. ", HasAuthority=true")
    if GoldCount > 0 then
        local addOk, addError = pcall(function() -- 惊喜礼盒金币属性增加结果
            UGCAttributeSystem.AddGameAttributeValue(AttackerPawn, "Gold", GoldCount)
        end)
        if not addOk then
            ugcprint("【TargetDummy+PostTakeDamageEvent】错误: 惊喜礼盒金币发放失败, error=" .. tostring(addError) .. ", GoldCount=" .. tostring(GoldCount))
        else
            local AttackerController = owner -- 接收惊喜礼盒收益通知的玩家控制器
            if not AttackerController then
                local controllerOk, controllerResult = pcall(function() -- 从攻击者Pawn恢复玩家控制器的结果
                    return UGCGameSystem.GetPlayerControllerByPlayerPawn(AttackerPawn)
                end)
                if controllerOk then
                    AttackerController = controllerResult
                else
                    ugcprint("【TargetDummy+PostTakeDamageEvent】错误: 获取攻击者控制器失败, error=" .. tostring(controllerResult))
                end
            end
            if AttackerController then
                pcall(function() require("Script.Common.Utils.TaskCenterServer").RecordEvent(AttackerController, "giftHit", 1) end)
                pcall(function() require("Script.Common.Utils.TaskCenterServer").RecordEvent(AttackerController,"giftGold",math.floor(GoldCount)) end)
                local rpcOk, rpcError = pcall(function() -- 服务端通知客户端播放金币特效并处理惊喜礼盒收益引导的RPC结果
                    if AttackerController._NewPlayerTutorialRewardState then
                        require("Script.Function.NewPlayerTutorialRewardState").Checkpoint(AttackerController, "Income", GoldCount)
                    end
                    UnrealNetwork.CallUnrealRPC(AttackerController, AttackerController, "FWDRPC_Call", "ClientTutorialSurpriseBoxReward", GoldCount)
                end)
                ugcprint("【TargetDummy+PostTakeDamageEvent】数据: rpcOk=" .. tostring(rpcOk) .. ", rpcError=" .. tostring(rpcError) .. ", AttackerController=" .. tostring(AttackerController))
            else
                ugcprint("【TargetDummy+PostTakeDamageEvent】错误: AttackerController为空，无法通知客户端播放金币特效和推进惊喜礼盒教程")
            end
        end
    else
        ugcprint("【TargetDummy+PostTakeDamageEvent】分支: 本次伤害不足10点，GoldCount=0，不发放收益且不推进教程")
    end
    ugcprint("【TargetDummy+PostTakeDamageEvent】=== [处理惊喜礼盒受击收益]完毕 ===")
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

    --[[ output log disabled ]]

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
