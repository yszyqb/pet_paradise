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
    ugcprint("【RestoreCleanliness+RestoreToMax】数据: OwnerActor=" .. tostring(OwnerActor) .. ", HasAuthority=" .. tostring(OwnerActor and OwnerActor:HasAuthority()) .. ", currentValue=" .. tostring(currentValue) .. ", maxValue=" .. tostring(maxValue) .. ", restoreDelta=" .. tostring(restoreDelta))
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
    ugcprint("【RestoreCleanliness+RestoreToMax】出口: StatusChangeResult=" .. tostring(changeResult))
    return true
end

function RestoreCleanliness:OnApply_BP(OwnerActor)
    ugcprint("【RestoreCleanliness+OnApply_BP】=== 开始[应用高级清洁恢复Buff] === self=" .. tostring(self) .. ", OwnerActor=" .. tostring(OwnerActor) .. ", HasAuthority=" .. tostring(self and self:HasAuthority()))
    if self:HasAuthority() then
        ugcprint("【RestoreCleanliness+OnApply_BP】分支: 服务端恢复清洁度到宠物上限")
    else
        ugcprint("【RestoreCleanliness+OnApply_BP】分支: 客户端不执行服务端清洁度恢复")
        return
    end

    local restoreOk, restoreResult = pcall(function()
        return RestoreToMax(OwnerActor)
    end)
    ugcprint("【RestoreCleanliness+OnApply_BP】数据: restoreOk=" .. tostring(restoreOk) .. ", restoreResult=" .. tostring(restoreResult))
    if not restoreOk or restoreResult == false then
        ugcprint("【RestoreCleanliness+OnApply_BP】错误: 清洁度恢复到上限失败")
    else
        OwnerActor:StatusKeep(ATTRIBUTE_NAME, false)
        ugcprint("【RestoreCleanliness+OnApply_BP】分支: 已停止清洁度衰减定时器")
    end
    ugcprint("【RestoreCleanliness+OnApply_BP】=== [应用高级清洁恢复Buff]完毕 ===")
end

function RestoreCleanliness:OnUnApply_BP(OwnerActor, Reason)
    ugcprint("【RestoreCleanliness+OnUnApply_BP】=== 开始[移除高级清洁恢复Buff] === self=" .. tostring(self) .. ", OwnerActor=" .. tostring(OwnerActor) .. ", HasAuthority=" .. tostring(self and self:HasAuthority()) .. ", Reason=" .. tostring(Reason))
    if self:HasAuthority() then
        OwnerActor:StatusKeep(ATTRIBUTE_NAME, true)
        ugcprint("【RestoreCleanliness+OnUnApply_BP】分支: 已恢复清洁度衰减定时器")
    else
        ugcprint("【RestoreCleanliness+OnUnApply_BP】分支: 客户端不执行服务端清洁度定时器逻辑")
    end
    ugcprint("【RestoreCleanliness+OnUnApply_BP】=== [移除高级清洁恢复Buff]完毕 ===")
end

return RestoreCleanliness
