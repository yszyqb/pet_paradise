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
    ugcprint("【RestoreMood+RestoreToMax】数据: OwnerActor=" .. tostring(OwnerActor) .. ", HasAuthority=" .. tostring(OwnerActor and OwnerActor:HasAuthority()) .. ", currentValue=" .. tostring(currentValue) .. ", maxValue=" .. tostring(maxValue) .. ", restoreDelta=" .. tostring(restoreDelta))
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
    ugcprint("【RestoreMood+RestoreToMax】出口: StatusChangeResult=" .. tostring(changeResult))
    return true
end

function RestoreMood:OnApply_BP(OwnerActor)
    ugcprint("【RestoreMood+OnApply_BP】=== 开始[应用高级心情恢复Buff] === self=" .. tostring(self) .. ", OwnerActor=" .. tostring(OwnerActor) .. ", HasAuthority=" .. tostring(self and self:HasAuthority()))
    if self:HasAuthority() then
        ugcprint("【RestoreMood+OnApply_BP】分支: 服务端恢复心情到宠物上限")
    else
        ugcprint("【RestoreMood+OnApply_BP】分支: 客户端不执行服务端心情恢复")
        return
    end

    local restoreOk, restoreResult = pcall(function()
        return RestoreToMax(OwnerActor)
    end)
    ugcprint("【RestoreMood+OnApply_BP】数据: restoreOk=" .. tostring(restoreOk) .. ", restoreResult=" .. tostring(restoreResult))
    if not restoreOk or restoreResult == false then
        ugcprint("【RestoreMood+OnApply_BP】错误: 心情恢复到上限失败")
    else
        OwnerActor:StatusKeep(ATTRIBUTE_NAME, false)
        ugcprint("【RestoreMood+OnApply_BP】分支: 已停止心情衰减定时器")
    end
    ugcprint("【RestoreMood+OnApply_BP】=== [应用高级心情恢复Buff]完毕 ===")
end

function RestoreMood:OnUnApply_BP(OwnerActor, Reason)
    ugcprint("【RestoreMood+OnUnApply_BP】=== 开始[移除高级心情恢复Buff] === self=" .. tostring(self) .. ", OwnerActor=" .. tostring(OwnerActor) .. ", HasAuthority=" .. tostring(self and self:HasAuthority()) .. ", Reason=" .. tostring(Reason))
    if self:HasAuthority() then
        OwnerActor:StatusKeep(ATTRIBUTE_NAME, true)
        ugcprint("【RestoreMood+OnUnApply_BP】分支: 已恢复心情衰减定时器")
    else
        ugcprint("【RestoreMood+OnUnApply_BP】分支: 客户端不执行服务端心情定时器逻辑")
    end
    ugcprint("【RestoreMood+OnUnApply_BP】=== [移除高级心情恢复Buff]完毕 ===")
end

return RestoreMood
