---@class RestoreHunger_C:PersistEffectBuff
--Edit Below--
local RestoreHunger = {}
local AttributeHelper = require("Script.Common.Attribute.AttributeHelper")
local ATTRIBUTE_NAME = "Hunger"
local MAX_ATTRIBUTE_NAME = "PetHungerMaxAdd" -- 宠物饥饿上限属性名

--- 将宠物饥饿恢复到宠物Actor记录的上限。
---@param OwnerActor AActor 目标宠物Actor
---@return boolean success 是否恢复成功
local function RestoreToMax(OwnerActor)
    local currentValue = tonumber(AttributeHelper.getValue(OwnerActor, ATTRIBUTE_NAME)) or 0 -- 当前饥饿值
    local maxValue = tonumber(UGCAttributeSystem.GetGameAttributeValue(OwnerActor, MAX_ATTRIBUTE_NAME)) or 100 -- 宠物饥饿上限
    local restoreDelta = maxValue - currentValue -- 恢复到上限所需的增量
    ugcprint("【RestoreHunger+RestoreToMax】数据: OwnerActor=" .. tostring(OwnerActor) .. ", HasAuthority=" .. tostring(OwnerActor and OwnerActor:HasAuthority()) .. ", currentValue=" .. tostring(currentValue) .. ", maxValue=" .. tostring(maxValue) .. ", restoreDelta=" .. tostring(restoreDelta))
    if not OwnerActor.StatusChange then
        ugcprint("【RestoreHunger+RestoreToMax】错误: OwnerActor缺少StatusChange，拒绝直接写入Hunger")
        return false
    end
    local changeOk, changeResult = pcall(function()
        return OwnerActor:StatusChange(restoreDelta, ATTRIBUTE_NAME)
    end)
    if not changeOk or changeResult == false then
        ugcprint("【RestoreHunger+RestoreToMax】错误: StatusChange恢复失败, Error=" .. tostring(changeResult))
        return false
    end
    ugcprint("【RestoreHunger+RestoreToMax】出口: StatusChangeResult=" .. tostring(changeResult))
    return true
end

function RestoreHunger:OnApply_BP(OwnerActor)
    ugcprint("【RestoreHunger+OnApply_BP】=== 开始[应用高级饥饿恢复Buff] === self=" .. tostring(self) .. ", OwnerActor=" .. tostring(OwnerActor) .. ", HasAuthority=" .. tostring(self and self:HasAuthority()))
    if self:HasAuthority() then
        ugcprint("【RestoreHunger+OnApply_BP】分支: 服务端恢复饥饿到宠物上限")
    else
        ugcprint("【RestoreHunger+OnApply_BP】分支: 客户端不执行服务端饥饿恢复")
        return
    end

    local restoreOk, restoreResult = pcall(function()
        return RestoreToMax(OwnerActor)
    end)
    ugcprint("【RestoreHunger+OnApply_BP】数据: restoreOk=" .. tostring(restoreOk) .. ", restoreResult=" .. tostring(restoreResult))
    if not restoreOk or restoreResult == false then
        ugcprint("【RestoreHunger+OnApply_BP】错误: 饥饿恢复到上限失败")
    else
        OwnerActor:StatusKeep(ATTRIBUTE_NAME, false)
        ugcprint("【RestoreHunger+OnApply_BP】分支: 已停止饥饿衰减定时器")
    end
    ugcprint("【RestoreHunger+OnApply_BP】=== [应用高级饥饿恢复Buff]完毕 ===")
end

function RestoreHunger:OnUnApply_BP(OwnerActor, Reason)
    ugcprint("【RestoreHunger+OnUnApply_BP】=== 开始[移除高级饥饿恢复Buff] === self=" .. tostring(self) .. ", OwnerActor=" .. tostring(OwnerActor) .. ", HasAuthority=" .. tostring(self and self:HasAuthority()) .. ", Reason=" .. tostring(Reason))
    if self:HasAuthority() then
        OwnerActor:StatusKeep(ATTRIBUTE_NAME, true)
        ugcprint("【RestoreHunger+OnUnApply_BP】分支: 已恢复饥饿衰减定时器")
    else
        ugcprint("【RestoreHunger+OnUnApply_BP】分支: 客户端不执行服务端饥饿定时器逻辑")
    end
    ugcprint("【RestoreHunger+OnUnApply_BP】=== [移除高级饥饿恢复Buff]完毕 ===")
end

return RestoreHunger
