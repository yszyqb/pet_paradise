---@class RestoreCleanliness_C:PersistEffectBuff
--Edit Below--
local RestoreCleanliness = {}
local AttributeHelper = require("Script.Common.Attribute.AttributeHelper")
local ATTRIBUTE_NAME = "Cleanliness"
local MAX_ATTRIBUTE_NAME = "PetCleanMaxAdd" -- 宠物清洁上限属性名

--- 将宠物清洁度恢复到宠物Actor记录的上限。
---@param OwnerActor AActor 目标宠物Actor
---@return boolean success 是否恢复成功
local function RestoreToMax(OwnerActor)
    local currentValue = tonumber(AttributeHelper.getValue(OwnerActor, ATTRIBUTE_NAME)) or 0 -- 当前清洁度
    local maxValue = tonumber(UGCAttributeSystem.GetGameAttributeValue(OwnerActor, MAX_ATTRIBUTE_NAME)) or 100 -- 宠物清洁度上限
    local restoreDelta = maxValue - currentValue -- 恢复到上限所需的增量
    --[[ output log disabled ]]
    if not OwnerActor.StatusChange then
        ugcprint("【RestoreCleanliness+RestoreToMax】错误: OwnerActor缺少StatusChange，拒绝直接写入Cleanliness")
        return false
    end
    local changeOk, changeResult = pcall(function()
        return OwnerActor:StatusChange(restoreDelta, ATTRIBUTE_NAME)
    end)
    if not changeOk or changeResult == false then
        ugcprint("【RestoreCleanliness+RestoreToMax】错误: StatusChange恢复失败, Error=" .. tostring(changeResult))
        return false
    end
    --[[ output log disabled ]]
    return true
end

function RestoreCleanliness:OnApply_BP(OwnerActor)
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
        ugcprint("【RestoreCleanliness+OnApply_BP】错误: 清洁度恢复到上限失败")
    else
        OwnerActor:StatusKeep(ATTRIBUTE_NAME, false)
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
end

function RestoreCleanliness:OnUnApply_BP(OwnerActor, Reason)
    --[[ output log disabled ]]
    if self:HasAuthority() then
        OwnerActor:StatusKeep(ATTRIBUTE_NAME, true)
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
end

return RestoreCleanliness
