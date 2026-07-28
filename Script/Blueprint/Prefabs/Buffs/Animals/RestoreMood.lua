---@class RestoreMood_C:PersistEffectBuff
--Edit Below--
local RestoreMood = {}
local AttributeHelper = require("Script.Common.Attribute.AttributeHelper")

local ATTRIBUTE_NAME = "Mood"
local MAX_ATTRIBUTE_NAME = "PetMoodMaxAdd" -- 宠物心情上限属性名
local FIXED_DURATION = 3.8

function RestoreMood:OnApply_BP(OwnerActor)
    --[[ output log disabled ]]
    if not self:HasAuthority() then
        --[[ output log disabled ]]
        return
    end

    --[[ output log disabled ]]

    self:SetTickEnable(true)

    local currentValue = tonumber(AttributeHelper.getValue(OwnerActor, ATTRIBUTE_NAME)) or 0 -- Buff应用时的当前心情值
    local maxValue = tonumber(UGCAttributeSystem.GetGameAttributeValue(OwnerActor, MAX_ATTRIBUTE_NAME)) or 100 -- Buff应用时的宠物心情上限
    local totalRestore = math.max(maxValue - currentValue, 0) -- 恢复到宠物上限所需的总量
    local rate = totalRestore / FIXED_DURATION -- 渐进恢复速率
    self.restoreState = {
        totalTime = FIXED_DURATION,
        totalRestore = totalRestore,
        rate = rate,
        restored = 0
    }

    --[[ output log disabled ]]
end

function RestoreMood:OnUnApply_BP(OwnerActor, Reason)
    if not self:HasAuthority() then
        self.restoreState = nil
        return
    end

    local restored = self.restoreState and self.restoreState.restored or 0 -- 已实际恢复的心情值
    local totalRestore = self.restoreState and self.restoreState.totalRestore or 0 -- 本次Buff计划恢复的心情总量
    self.restoreState = nil

    ugcprint("[RestoreMood] Buff 结束, Reason=" ..
        tostring(Reason) .. ", 已恢复=" .. tostring(restored) .. "/" .. tostring(totalRestore))
end

function RestoreMood:Tick_BP(OwnerActor, DeltaTime)
    if not self:HasAuthority() then
        return
    end

    local state = self.restoreState
    if not state or state.restored >= state.totalRestore or state.rate <= 0 then
        return
    end

    local currentValue = AttributeHelper.getValue(OwnerActor, ATTRIBUTE_NAME)
    local maxValue = tonumber(UGCAttributeSystem.GetGameAttributeValue(OwnerActor, MAX_ATTRIBUTE_NAME)) or 100 -- 使用宠物Actor记录的心情上限
    local remainingToRestore = state.totalRestore - state.restored
    local perTickRestore = state.rate * DeltaTime
    local actualRestore = math.min(perTickRestore, remainingToRestore)

    if currentValue + actualRestore > maxValue then
        actualRestore = maxValue - currentValue
    end

    if actualRestore <= 0 then
        return
    end

    -- AttributeHelper.addValue(OwnerActor, ATTRIBUTE_NAME, actualRestore)
    OwnerActor:StatusChange(actualRestore, ATTRIBUTE_NAME)
    state.restored = math.min(state.totalRestore, state.restored + actualRestore)

    if state.restored >= state.totalRestore then
        ugcprint("[RestoreMood] 恢复完成, 总计恢复=" ..
            tostring(state.restored) ..
            ", 当前Mood=" .. tostring(AttributeHelper.getValue(OwnerActor, ATTRIBUTE_NAME)))
    end
end

function RestoreMood:OnTotalDurationChange_BP(PreTime, CurTime)
    if not self:HasAuthority() then
        return
    end

    local state = self.restoreState
    if not state then
        return
    end

    local totalTime = CurTime > 0 and CurTime or FIXED_DURATION
    state.totalTime = totalTime
    state.rate = state.totalRestore > 0 and (state.totalRestore / totalTime) or 0

    --[[ output log disabled ]]

end

return RestoreMood
