---@class PWc_C:PersistEffectBuff
---@field EnableHealth float
--Edit Below--
local PWc = {
    OwnerActor = nil
}

local TimeUtils = require("Script.Common.Utils.TimeUtils")

local PET_STATUS_MAX_ATTRIBUTE_MAP = { -- 宠物四项当前属性到宠物Actor上限属性的映射
    HP = "PetHealthMaxAdd",
    Hunger = "PetHungerMaxAdd",
    Mood = "PetMoodMaxAdd",
    Cleanliness = "PetCleanMaxAdd",
}

--- 读取宠物Actor指定状态的上限。
---@param petActor AActor 宠物Actor
---@param attributeName string 当前状态属性名
---@return number maxValue 宠物状态上限，读取失败时回退100
local function GetPetStatusMaxValue(petActor, attributeName)
    local maxAttributeName = PET_STATUS_MAX_ATTRIBUTE_MAP[attributeName] -- 当前状态对应的上限属性名
    if not maxAttributeName then
        ugcprint("【PWc+GetPetStatusMaxValue】错误: 未知宠物状态属性, petActor=" .. tostring(petActor) .. ", attributeName=" .. tostring(attributeName))
        return 100
    end

    local readOk, readResult = pcall(function()
        return UGCAttributeSystem.GetGameAttributeValue(petActor, maxAttributeName)
    end)
    local maxValue = readOk and tonumber(readResult) or nil -- 读取到的宠物状态上限
    if maxValue == nil or maxValue <= 0 then
        ugcprint("【PWc+GetPetStatusMaxValue】分支: 上限无效，回退100, petActor=" .. tostring(petActor) .. ", attributeName=" .. tostring(attributeName) .. ", maxAttributeName=" .. tostring(maxAttributeName) .. ", rawValue=" .. tostring(readResult))
        return 100
    end

    ugcprint("【PWc+GetPetStatusMaxValue】数据: petActor=" .. tostring(petActor) .. ", attributeName=" .. tostring(attributeName) .. ", maxAttributeName=" .. tostring(maxAttributeName) .. ", maxValue=" .. tostring(maxValue))
    return maxValue
end

--- 将宠物指定状态恢复到宠物Actor记录的上限。
---@param petActor AActor 宠物Actor
---@param attributeName string 当前状态属性名
---@return boolean success 是否恢复成功
local function RestorePetStatusToMax(petActor, attributeName)
    local currentOk, currentResult = pcall(function()
        return UGCAttributeSystem.GetGameAttributeValue(petActor, attributeName)
    end)
    if not currentOk then
        ugcprint("【PWc+RestorePetStatusToMax】错误: 读取当前属性失败, petActor=" .. tostring(petActor) .. ", attributeName=" .. tostring(attributeName) .. ", Error=" .. tostring(currentResult))
        return false
    end

    local currentValue = tonumber(currentResult) or 0 -- 当前宠物状态值
    local maxValue = GetPetStatusMaxValue(petActor, attributeName) -- 当前宠物状态上限
    local restoreDelta = maxValue - currentValue -- 恢复到上限所需的增量
    ugcprint("【PWc+RestorePetStatusToMax】数据: petActor=" .. tostring(petActor) .. ", attributeName=" .. tostring(attributeName) .. ", currentValue=" .. tostring(currentValue) .. ", maxValue=" .. tostring(maxValue) .. ", restoreDelta=" .. tostring(restoreDelta))

    if not petActor.StatusChange then
        ugcprint("【PWc+RestorePetStatusToMax】错误: 宠物Actor缺少StatusChange，拒绝直接写入属性, petActor=" .. tostring(petActor) .. ", attributeName=" .. tostring(attributeName))
        return false
    end

    local changeOk, changeResult = pcall(function()
        return petActor:StatusChange(restoreDelta, attributeName)
    end)
    if not changeOk or changeResult == false then
        ugcprint("【PWc+RestorePetStatusToMax】错误: StatusChange恢复失败, petActor=" .. tostring(petActor) .. ", attributeName=" .. tostring(attributeName) .. ", restoreDelta=" .. tostring(restoreDelta) .. ", Error=" .. tostring(changeResult))
        return false
    end

    local verifyOk, verifyResult = pcall(function()
        return UGCAttributeSystem.GetGameAttributeValue(petActor, attributeName)
    end)
    ugcprint("【PWc+RestorePetStatusToMax】出口: petActor=" .. tostring(petActor) .. ", attributeName=" .. tostring(attributeName) .. ", changeResult=" .. tostring(changeResult) .. ", verifyOk=" .. tostring(verifyOk) .. ", verifyValue=" .. tostring(verifyResult))
    return verifyOk and tonumber(verifyResult) ~= nil and tonumber(verifyResult) <= maxValue
end



-- function PWc:CanApply_BP(OwnerActor)
--     -- AttrModifyFunctionLibrary.GetGameAttributeValue()
-- --    AttrModifyFunctionLibrary.GetAttributeValue(OwnerActor,'Health')
-- --    if AttrModifyFunctionLibrary.GetAttributeValuePercentage(OwnerActor,'Health')
--     return true
-- end





-- buff启动条件
--[[
function PWc:CanApply_BP(OwnerActor)
-- return true
end
--]]

-- buff开始

function PWc:OnApply_BP(OwnerActor)
    self.OwnerActor = OwnerActor
    ugcprint("【PWc+OnApply_BP】完美打工卡Buff开始, OwnerActor=" .. tostring(OwnerActor))
end

-- buff结束

function PWc:OnUnApply_BP(OwnerActor, Reason)
    ugcprint("【PWc+OnUnApply_BP】开始执行完美打工卡Buff结束逻辑, OwnerActor=" .. tostring(OwnerActor) .. ", Reason=" .. tostring(Reason))
    
    -- AddBuffByClass 生效范围：服务器（仅服务端可调用）
    if not OwnerActor:HasAuthority() then
        ugcprint("【PWc+OnUnApply_BP】当前为客户端，跳过Buff刷新逻辑")
        return
    end
    ugcprint("【PWc+OnUnApply_BP】权限校验通过，当前为服务器端")

    local success, err = pcall(function()
        -- 使用WorkPerfectCard而非WorkPerfectTime（WorkPerfectTime未在蓝图属性组中注册，SetGameAttributeValue无法写入）
        local WorkPerfectCard = UGCAttributeSystem.GetGameAttributeValue(OwnerActor, "WorkPerfectCard")
        ugcprint("【PWc+OnUnApply_BP】WorkPerfectCard=" .. tostring(WorkPerfectCard))
        
        local TimeStamp = TimeUtils.GetCurrentTimeSec()
        ugcprint("【PWc+OnUnApply_BP】当前时间戳=" .. tostring(TimeStamp))
        
        if WorkPerfectCard and WorkPerfectCard > TimeStamp then
            local BuffPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/Buffs/PWc.PWc_C')
            local BuffClass = UGCObjectUtility.LoadClass(BuffPath)
            if BuffClass then
                UGCPersistEffectSystem.AddBuffByClass(OwnerActor, BuffClass)
                ugcprint("【PWc+OnUnApply_BP】添加完美打工卡Buff成功" .. tostring(BuffClass))
            else
                ugcprint("【PWc+OnUnApply_BP】错误: BuffClass加载失败")
            end
        else
            UGCAttributeSystem.SetGameAttributeValue(OwnerActor, "WorkPerfectCard", 0)
            ugcprint("【PWc+OnUnApply_BP】WorkPerfectCard已过期，无需刷新Buff")
        end
    end)
    
    if not success then
        ugcprint("【PWc+OnUnApply_BP】错误: " .. tostring(err))
    end
    
    ugcprint("【PWc+OnUnApply_BP】完美打工卡Buff结束逻辑执行完毕")
end


-- buff合并条件，A为当前身上已有buff，B为外来buff，当要挂载外来buff时会判断A.CanMerge(B)
--[[
function PWc:CanMerge_BP(PersistEffect)
-- return true
end
--]]

-- buff合并，A为当前身上已有buff，B为外来buff，调用A.OnMerge(B)
--[[
function PWc:OnMerge_BP(PersistEffect)

end
--]]

-- 开启Tick需要SetTickEnable(true)，或buff为间隔触发类型会自动开启
--[[
function PWc:Tick_BP(OwnerActor, DeltaTime)

end
--]]

--[[
function PWc:OnInterrupted_BP(OwnerActor)

end
--]]

-- buff总持续时长变化，如修改ApplyTime、修改StackNum

function PWc:OnTotalDurationChange_BP(PreTime, CurTime)

end


-- buff堆叠层数变化
--[[
function PWc:OnStackChange_BP(PreNum, CurNum)

end
--]]

-- buff触发前条件判断

function PWc:CanTrigger_BP()
    ugcprint("【PWc+CanTrigger_BP】=== 开始[检查完美打工卡Buff恢复条件] === self=" .. tostring(self) .. ", OwnerActor=" .. tostring(self.OwnerActor) .. ", HasAuthority=" .. tostring(self.OwnerActor and self.OwnerActor:HasAuthority()) .. ", EnableHealth=" .. tostring(self.EnableHealth))
    if not self.OwnerActor then
        ugcprint("【PWc+CanTrigger_BP】错误: OwnerActor为空，不能检查宠物状态")
        return false
    end

    local statusNames = { "HP", "Hunger", "Cleanliness", "Mood" } -- 需要检查的宠物四项状态
    for _, attributeName in ipairs(statusNames) do
        local currentValue = tonumber(UGCAttributeSystem.GetGameAttributeValue(self.OwnerActor, attributeName)) or 0 -- 当前宠物状态值
        local maxValue = GetPetStatusMaxValue(self.OwnerActor, attributeName) -- 当前宠物状态上限
        if currentValue < maxValue then
            ugcprint("【PWc+CanTrigger_BP】分支: 存在未满状态，允许触发, attributeName=" .. tostring(attributeName) .. ", currentValue=" .. tostring(currentValue) .. ", maxValue=" .. tostring(maxValue))
            return true
        end
    end

    ugcprint("【PWc+CanTrigger_BP】分支: 宠物四项状态均已达到上限，不触发恢复")
    return false
end

-- buff触发效果

function PWc:OnTrigger_BP(Delta)
    ugcprint("【PWc+OnTrigger_BP】=== 开始[执行完美打工卡Buff恢复] === self=" .. tostring(self) .. ", OwnerActor=" .. tostring(self.OwnerActor) .. ", HasAuthority=" .. tostring(self.OwnerActor and self.OwnerActor:HasAuthority()) .. ", Delta=" .. tostring(Delta))
    if not self.OwnerActor then
        ugcprint("【PWc+OnTrigger_BP】错误: OwnerActor为空，不能恢复宠物状态")
        return
    end
    -- SetGameAttributeValue 生效范围：服务器（仅服务端可调用）
    if not self.OwnerActor:HasAuthority() then
        ugcprint("【PWc+OnTrigger_BP】当前为客户端，跳过SetGameAttributeValue调用")
        return
    end

    local success, err = pcall(function()
        if UGCAttributeSystem.GetGameAttributeValue(self.OwnerActor, "HP") < GetPetStatusMaxValue(self.OwnerActor, "HP") then
            local restoreOk = RestorePetStatusToMax(self.OwnerActor, "HP") -- 健康状态恢复结果
            if not restoreOk then error("HP恢复失败") end
            ugcprint("【PWc+OnTrigger_BP】触发成功，恢复Health到"..tostring(self.EnableHealth))
        end
        if UGCAttributeSystem.GetGameAttributeValue(self.OwnerActor, "Hunger") < GetPetStatusMaxValue(self.OwnerActor, "Hunger") then
            local restoreOk = RestorePetStatusToMax(self.OwnerActor, "Hunger") -- 饥饿状态恢复结果
            if not restoreOk then error("Hunger恢复失败") end
            ugcprint("【PWc+OnTrigger_BP】触发成功，恢复Hunger到"..tostring(self.EnableHealth))
        end
        if UGCAttributeSystem.GetGameAttributeValue(self.OwnerActor, "Cleanliness") < GetPetStatusMaxValue(self.OwnerActor, "Cleanliness") then
            local restoreOk = RestorePetStatusToMax(self.OwnerActor, "Cleanliness") -- 清洁状态恢复结果
            if not restoreOk then error("Cleanliness恢复失败") end
            ugcprint("【PWc+OnTrigger_BP】触发成功，恢复Cleanliness到"..tostring(self.EnableHealth))
        end
        if UGCAttributeSystem.GetGameAttributeValue(self.OwnerActor, "Mood") < GetPetStatusMaxValue(self.OwnerActor, "Mood") then
            local restoreOk = RestorePetStatusToMax(self.OwnerActor, "Mood") -- 心情状态恢复结果
            if not restoreOk then error("Mood恢复失败") end
            ugcprint("【PWc+OnTrigger_BP】触发成功，恢复Mood到"..tostring(self.EnableHealth))
        end
        ugcprint("【PWc+OnTrigger_BP】触发成功")
    end)
    
    if not success then
        ugcprint("【PWc+OnTrigger_BP】错误: " .. tostring(err))
    end
end



return PWc
