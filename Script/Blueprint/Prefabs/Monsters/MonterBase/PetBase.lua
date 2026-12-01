---@class PetBase_C:BP_UGC_GenericMobPawn_Base_C
---@field HitBox UCapsuleComponent
---@field Name FString
---@field Player BP_PlayerPawn_C
--Edit Below--
local PetBase = {}
  function PetBase:StartWork()
    -- 定时器句柄按实例存，避免全局 SeTimer 在多个宠物间互相覆盖
    self._SeTimer = UGCGameSystem.SetTimer(self, self.Start, 60, true)
end

function PetBase:EndWork()
    -- ClearTimer 签名是 (Object, TimerHandle)，少传 Object 等于清不掉定时器
    UGCGameSystem.ClearTimer(self, self._SeTimer)
    UGCAttributeSystem.SetGameAttributeValue(self.Player, "WorkCount", 0)
end

function PetBase:Start()
    local WorkCount = UGCAttributeSystem.GetGameAttributeValue(self, "WorkCount")
    -- 必须用 local：写成全局会覆盖引擎的 UGCPlayerState 类引用
    local UGCPlayerState = UGCGameSystem.GetPlayerState(self.Player)
    UGCGameSystem.SendModeCustomEvent( "WorkGold", self.Player, self, UGCPlayerState.WorkArea)
    if WorkCount == 0 then
        UGCGameSystem.ClearTimer(self, self._SeTimer)
        UGCGameSystem.SendModeCustomEvent( "WorkGold", self.Player, self, UGCPlayerState.WorkArea)
    else
        UGCGameSystem.SendModeCustomEvent( "WorkGold", self.Player, self, UGCPlayerState.WorkArea)
        local  newWorkCount= UGCAttributeSystem.GetGameAttributeValue(self.Player, "WorkCount") - 1  
        UGCAttributeSystem.SetGameAttributeValue(self.Player, "WorkCount", newWorkCount)
    end
end
-- function PetBase:ReceiveBeginPlay()
--     PetBase.SuperClass.ReceiveBeginPlay(self)
-- end

-- function PetBase:ReceiveTick(DeltaTime)
--     PetBase.SuperClass.ReceiveTick(self, DeltaTime)
-- end

-- function PetBase:ReceiveEndPlay()
--     PetBase.SuperClass.ReceiveEndPlay(self) 
-- end

-- function PetBase:GetReplicatedProperties()
--     return
-- end

-- ---受击前置事件
-- ---生效范围：服务器
-- ---@param Damage float 伤害值
-- ---@param EventInstigator AController 伤害来源的Controller
-- ---@param DamageCauser AActor 伤害来源
-- ---@param DamageContext FGameMagnitudeContext  伤害上下文
-- function PetBase:PreTakeDamageEvent(Damage, EventInstigator, DamageCauser, DamageContext)
     
-- end

-- ---受击后置事件
-- ---生效范围：服务器
-- ---@param Damage float 伤害值
-- ---@param EventInstigator AController 伤害来源的Controller
-- ---@param DamageCauser AActor 伤害来源
-- ---@param DamageContext FGameMagnitudeContext  伤害上下文
-- function PetBase:PostTakeDamageEvent(Damage, EventInstigator, DamageCauser, DamageContext)
    
-- end

-- ---受击前置伤害修改
-- ---生效范围：服务器
-- ---@param Damage float 伤害值
-- ---@param EventInstigator AController 伤害来源的Controller
-- ---@param DamageCauser AActor 伤害来源
-- ---@param DamageContext FGameMagnitudeContext  伤害上下文
-- ---@return float 修改后的伤害值
-- function PetBase:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
--     return Damage
-- end

-- ---受击后置伤害修改
-- ---生效范围：服务器
-- ---@param Damage float 伤害值
-- ---@param EventInstigator AController 伤害来源的Controller
-- ---@param DamageCauser AActor 伤害来源
-- ---@param DamageContext FGameMagnitudeContext  伤害上下文
-- ---@return float 修改后的伤害值
-- function PetBase:PostOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
--     return Damage
-- end

---角色死亡事件
---生效范围：服务器&客户端
---@param Damage float 伤害值
---@param EventInstigator AController 伤害来源的Controller
---@param DamageCauser AActor 伤害来源
---@param FDamageEvent DamageEvent 伤害事件
---@param DamageTypeID int32 伤害类型
function PetBase:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        -- 只有服务端才可以掉落
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

-- ---状态进入事件
-- ---生效范围：服务器&客户端
-- ---@param DynamicState FGameplayTag 进入的状态
-- function PetBase:OnEnterTagState_BP(DynamicState)
--     local Tag = BlueprintGameplayTagLibrary.GetTagName(DynamicState)
--     ugcprint('OnEnterTagState_BP: ' .. Tag)
-- end

-- ---状态退出事件
-- ---生效范围：服务器&客户端
-- ---@param DynamicState FGameplayTag 退出的状态
-- function PetBase:OnLeaveTagState_BP(DynamicState)
--     local Tag = BlueprintGameplayTagLibrary.GetTagName(DynamicState)
--     ugcprint('OnLeaveTagState_BP: ' .. Tag)
-- end

-- ---状态打断事件
-- ---生效范围：服务器&客户端
-- ---@param DynamicState FGameplayTag 打断的状态
-- function PetBase:OnInterruptTagState_BP(DynamicState)
--     local Tag = BlueprintGameplayTagLibrary.GetTagName(DynamicState)
--     ugcprint('OnInterruptTagState_BP' .. Tag)
-- end

-- ---行为树消息
-- ---生效范围：服务器
-- ---@param NotifyMsg string 消息
-- function PetBase:OnBehaviorNotify_BP(NotifyMsg)
--     ugcprint('OnBehaviorNotify_BP: ' .. NotifyMsg)
-- end

-- ---怪物的目标发生变化事件
-- ---生效范围：服务器&客户端
-- ---@param OldTarget AActor 旧目标
-- ---@param NewTarget AActor 新目标
-- function PetBase:OnTargetChange_BP(OldTarget, NewTarget)
    
-- end

return PetBase