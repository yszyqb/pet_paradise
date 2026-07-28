---@class rabbitB_C:Pet_C
---@field HitBox_0 UCapsuleComponent
--Edit Below--
local Pet = require("Script.Blueprint.Prefabs.Monsters.Pet")
local rabbitB = {}


setmetatable(rabbitB, { __index = Pet })
-- function rabbitB:ReceiveBeginPlay()
--     rabbitB.SuperClass.ReceiveBeginPlay(self)
-- end

-- function rabbitB:ReceiveTick(DeltaTime)
--     rabbitB.SuperClass.ReceiveTick(self, DeltaTime)
-- end

-- function rabbitB:ReceiveEndPlay()
--     rabbitB.SuperClass.ReceiveEndPlay(self) 
-- end

-- function rabbitB:GetReplicatedProperties()
--     return
-- end

-- ---鍙楀嚮鍓嶇疆浜嬩欢
-- ---鐢熸晥鑼冨洿锛氭湇鍔″櫒
-- ---@param Damage float 浼ゅ鍊?
-- ---@param EventInstigator AController 浼ゅ鏉ユ簮鐨凜ontroller
-- ---@param DamageCauser AActor 浼ゅ鏉ユ簮
-- ---@param DamageContext FGameMagnitudeContext  浼ゅ涓婁笅鏂?
-- function rabbitB:PreTakeDamageEvent(Damage, EventInstigator, DamageCauser, DamageContext)
     
-- end

-- ---鍙楀嚮鍚庣疆浜嬩欢
-- ---鐢熸晥鑼冨洿锛氭湇鍔″櫒
-- ---@param Damage float 浼ゅ鍊?
-- ---@param EventInstigator AController 浼ゅ鏉ユ簮鐨凜ontroller
-- ---@param DamageCauser AActor 浼ゅ鏉ユ簮
-- ---@param DamageContext FGameMagnitudeContext  浼ゅ涓婁笅鏂?
-- function rabbitB:PostTakeDamageEvent(Damage, EventInstigator, DamageCauser, DamageContext)
    
-- end

-- ---鍙楀嚮鍓嶇疆浼ゅ淇敼
-- ---鐢熸晥鑼冨洿锛氭湇鍔″櫒
-- ---@param Damage float 浼ゅ鍊?
-- ---@param EventInstigator AController 浼ゅ鏉ユ簮鐨凜ontroller
-- ---@param DamageCauser AActor 浼ゅ鏉ユ簮
-- ---@param DamageContext FGameMagnitudeContext  浼ゅ涓婁笅鏂?
-- ---@return float 淇敼鍚庣殑浼ゅ鍊?
-- function rabbitB:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
--     return Damage
-- end

-- ---鍙楀嚮鍚庣疆浼ゅ淇敼
-- ---鐢熸晥鑼冨洿锛氭湇鍔″櫒
-- ---@param Damage float 浼ゅ鍊?
-- ---@param EventInstigator AController 浼ゅ鏉ユ簮鐨凜ontroller
-- ---@param DamageCauser AActor 浼ゅ鏉ユ簮
-- ---@param DamageContext FGameMagnitudeContext  浼ゅ涓婁笅鏂?
-- ---@return float 淇敼鍚庣殑浼ゅ鍊?
-- function rabbitB:PostOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
--     return Damage
-- end

---瑙掕壊姝讳骸浜嬩欢
---鐢熸晥鑼冨洿锛氭湇鍔″櫒&瀹㈡埛绔?
---@param Damage float 浼ゅ鍊?
---@param EventInstigator AController 浼ゅ鏉ユ簮鐨凜ontroller
---@param DamageCauser AActor 浼ゅ鏉ユ簮
---@param FDamageEvent DamageEvent 浼ゅ浜嬩欢
---@param DamageTypeID int32 浼ゅ绫诲瀷
function rabbitB:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        -- 鍙湁鏈嶅姟绔墠鍙互鎺夎惤
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

-- ---鐘舵€佽繘鍏ヤ簨浠?
-- ---鐢熸晥鑼冨洿锛氭湇鍔″櫒&瀹㈡埛绔?
-- ---@param DynamicState FGameplayTag 杩涘叆鐨勭姸鎬?
-- function rabbitB:OnEnterTagState_BP(DynamicState)
--     local Tag = BlueprintGameplayTagLibrary.GetTagName(DynamicState)
--     ugcprint('OnEnterTagState_BP: ' .. Tag)
-- end

-- ---鐘舵€侀€€鍑轰簨浠?
-- ---鐢熸晥鑼冨洿锛氭湇鍔″櫒&瀹㈡埛绔?
-- ---@param DynamicState FGameplayTag 閫€鍑虹殑鐘舵€?
-- function rabbitB:OnLeaveTagState_BP(DynamicState)
--     local Tag = BlueprintGameplayTagLibrary.GetTagName(DynamicState)
--     ugcprint('OnLeaveTagState_BP: ' .. Tag)
-- end

-- ---鐘舵€佹墦鏂簨浠?
-- ---鐢熸晥鑼冨洿锛氭湇鍔″櫒&瀹㈡埛绔?
-- ---@param DynamicState FGameplayTag 鎵撴柇鐨勭姸鎬?
-- function rabbitB:OnInterruptTagState_BP(DynamicState)
--     local Tag = BlueprintGameplayTagLibrary.GetTagName(DynamicState)
--     ugcprint('OnInterruptTagState_BP' .. Tag)
-- end

-- ---琛屼负鏍戞秷鎭?
-- ---鐢熸晥鑼冨洿锛氭湇鍔″櫒
-- ---@param NotifyMsg string 娑堟伅
-- function rabbitB:OnBehaviorNotify_BP(NotifyMsg)
--     ugcprint('OnBehaviorNotify_BP: ' .. NotifyMsg)
-- end

-- ---鎬墿鐨勭洰鏍囧彂鐢熷彉鍖栦簨浠?
-- ---鐢熸晥鑼冨洿锛氭湇鍔″櫒&瀹㈡埛绔?
-- ---@param OldTarget AActor 鏃х洰鏍?
-- ---@param NewTarget AActor 鏂扮洰鏍?
-- function rabbitB:OnTargetChange_BP(OldTarget, NewTarget)
    
-- end

return rabbitB
