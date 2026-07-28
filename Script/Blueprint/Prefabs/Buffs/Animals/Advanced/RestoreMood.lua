---@class RestoreMood_C:PersistEffectBuff
--Edit Below--
local RestoreMood = {}
local AttributeHelper = require("Script.Common.Attribute.AttributeHelper")
local ATTRIBUTE_NAME = "Mood"
local MAX_ATTRIBUTE_NAME = "PetMoodMaxAdd" -- 宠物心情上限属性名

--- 将宠物心情恢复到宠物Actor记录的上限。
---@param OwnerActor AActor 目标宠物Actor
---@return boolean success 是否恢复成功
local function RestoreToMax(OwnerActor)
    local currentValue = tonumber(AttributeHelper.getValue(OwnerActor, ATTRIBUTE_NAME)) or 0 -- 当前心情值
    local maxValue = tonumber(UGCAttributeSystem.GetGameAttributeValue(OwnerActor, MAX_ATTRIBUTE_NAME)) or 100 -- 宠物心情上限
    local restoreDelta = maxValue - currentValue -- 恢复到上限所需的增量
    --[[ output log disabled ]]
    if not OwnerActor.StatusChange then
        ugcprint("【RestoreMood+RestoreToMax】错误: OwnerActor缺少StatusChange，拒绝直接写入Mood")
        return false
    end
    local changeOk, changeResult = pcall(function()
        return OwnerActor:StatusChange(restoreDelta, ATTRIBUTE_NAME)
    end)
    if not changeOk or changeResult == false then
        ugcprint("【RestoreMood+RestoreToMax】错误: StatusChange恢复失败, Error=" .. tostring(changeResult))
        return false
    end
    --[[ output log disabled ]]
    return true
end

function RestoreMood:OnApply_BP(OwnerActor)
    --[[ output log disabled ]]
    if self:HasAuthority() then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
        return
    end

    local restoreOk, restoreResult = pcall(function()
        return RestoreToMax(OwnerActor)
    end)
    --[[ output log disabled ]]
    if not restoreOk or restoreResult == false then
        ugcprint("【RestoreMood+OnApply_BP】错误: 心情恢复到上限失败")
    else
        OwnerActor:StatusKeep(ATTRIBUTE_NAME, false)
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
end

function RestoreMood:OnUnApply_BP(OwnerActor, Reason)
    --[[ output log disabled ]]
    if self:HasAuthority() then
        OwnerActor:StatusKeep(ATTRIBUTE_NAME, true)
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
end

return RestoreMood
