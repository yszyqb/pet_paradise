---@module AttributeHelper
---@author 玩家自定义
---@description 属性系统封装工具类，提供通用的属性操作功能
local AttributeHelper = {}

local methodMap = {
    getValue = "getValue",
    setValue = "setValue",
    getMaxValue = "getMaxValue",
    getMinValue = "getMinValue",
    addValue = "addValue",
    operate = "operate",
    removeOperation = "removeOperation",
    onChange = "onChange",
    offChange = "offChange",
    batchSet = "batchSet",
    batchGet = "batchGet",
    applySkillEffects = "applySkillEffects",
    removeSkillEffects = "removeSkillEffects"
}

function AttributeHelper.new(owner)
    if not owner then
        ugcprint("AttributeHelper.new - Attribute owner cannot be nil")
        return nil
    end
    
    local instance = {
        owner = owner
    }
    
    local meta = {
        __index = function(t, key)
            local methodName = methodMap[key]
            if methodName and AttributeHelper[methodName] then
                return function(self, ...)
                    return AttributeHelper[methodName](self.owner, ...)
                end
            end
        end
    }
    setmetatable(instance, meta)
    
    return instance
end

function AttributeHelper.getValue(owner, attributeType)
    if not owner or not attributeType then
        ugcprint("AttributeHelper.getValue - Invalid parameters")
        return 0
    end
    
    local success, result = pcall(function()
        return UGCAttributeSystem.GetGameAttributeValue(owner, attributeType)
    end)
    
    if not success then
        ugcprint("AttributeHelper.getValue - Failed to get attribute value: " .. tostring(result))
        return 0
    end
    
    return result
end

function AttributeHelper.setValue(owner, attributeType, value)
    if not owner or not attributeType or value == nil then
        ugcprint("AttributeHelper.setValue - Invalid parameters")
        return false
    end
    
    local success, result = pcall(function()
        UGCAttributeSystem.SetGameAttributeValue(owner, attributeType, value)
    end)
    
    if not success then
        ugcprint("AttributeHelper.setValue - Failed to set attribute value: " .. tostring(result))
        return false
    end
    
    return true
end

function AttributeHelper.getMaxValue(owner, attributeType)
    if not owner or not attributeType then
        ugcprint("AttributeHelper.getMaxValue - Invalid parameters")
        return 0
    end
    
    local success, result = pcall(function()
        return UGCAttributeSystem.GetGameAttributeValueMax(owner, attributeType)
    end)
    
    if not success then
        ugcprint("AttributeHelper.getMaxValue - Failed to get max attribute value: " .. tostring(result))
        return 0
    end
    
    return result
end

function AttributeHelper.getMinValue(owner, attributeType)
    if not owner or not attributeType then
        ugcprint("AttributeHelper.getMinValue - Invalid parameters")
        return 0
    end
    
    local success, result = pcall(function()
        return UGCAttributeSystem.GetGameAttributeValueMin(owner, attributeType)
    end)
    
    if not success then
        ugcprint("AttributeHelper.getMinValue - Failed to get min attribute value: " .. tostring(result))
        return 0
    end
    
    return result
end

function AttributeHelper.addValue(owner, attributeType, value)
    if not owner or not attributeType or value == nil then
        ugcprint("AttributeHelper.addValue - Invalid parameters")
        return false
    end
    
    local success, result = pcall(function()
        UGCAttributeSystem.AddGameAttributeValue(owner, attributeType, value)
    end)
    
    if not success then
        ugcprint("AttributeHelper.addValue - Failed to add attribute value: " .. tostring(result))
        return false
    end
    
    return true
end

function AttributeHelper.operate(owner, attributeType, operation, value)
    if not owner or not attributeType or not operation or value == nil then
        ugcprint("AttributeHelper.operate - Invalid parameters")
        return ""
    end
    
    if not EAttrOperator then
        ugcprint("AttributeHelper.operate - EAttrOperator enum is not defined")
        return ""
    end
    
    local operateTypeMap = {
        add = EAttrOperator.Add,
        sub = EAttrOperator.Subtract,
        mul = EAttrOperator.Multiply,
        div = EAttrOperator.Divide
    }
    
    local operateType = operateTypeMap[operation]
    if not operateType then
        ugcprint("AttributeHelper.operate - Invalid operation type: " .. operation)
        return ""
    end
    
    local success, result = pcall(function()
        return UGCAttributeSystem.AddGameAttributeOperation(owner, attributeType, operateType, value)
    end)
    
    if not success then
        ugcprint("AttributeHelper.operate - Failed to add attribute operation: " .. tostring(result))
        return ""
    end
    
    return result
end

function AttributeHelper.removeOperation(owner, operationId)
    if not owner or not operationId then
        ugcprint("AttributeHelper.removeOperation - Invalid parameters")
        return false
    end
    
    local success, result = pcall(function()
        UGCAttributeSystem.RemoveGameAttributeOperation(owner, operationId)
    end)
    
    if not success then
        ugcprint("AttributeHelper.removeOperation - Failed to remove attribute operation: " .. tostring(result))
        return false
    end
    
    return true
end

function AttributeHelper.onChange(owner, attributeType, callback)
    if not owner or not attributeType or not callback then
        ugcprint("AttributeHelper.onChange - Invalid parameters")
        return nil
    end
    
    local success, result = pcall(function()
        return UGCAttributeSystem.AddGameAttributeChangedDelegate(owner, attributeType, callback)
    end)
    
    if not success then
        ugcprint("AttributeHelper.onChange - Failed to add attribute changed delegate: " .. tostring(result))
        return nil
    end
    
    return result
end

function AttributeHelper.offChange(owner, attributeType, delegate)
    if not owner or not attributeType or not delegate then
        ugcprint("AttributeHelper.offChange - Invalid parameters")
        return false
    end
    
    local success, result = pcall(function()
        UGCAttributeSystem.RemoveGameAttributeChangedDelegate(owner, attributeType, delegate)
    end)
    
    if not success then
        ugcprint("AttributeHelper.offChange - Failed to remove attribute changed delegate: " .. tostring(result))
        return false
    end
    
    return true
end

function AttributeHelper.batchSet(owner, attributes)
    if not owner or not attributes then
        ugcprint("AttributeHelper.batchSet - Invalid parameters")
        return false
    end
    
    local allSuccess = true
    
    for attributeType, value in pairs(attributes) do
        if not AttributeHelper.setValue(owner, attributeType, value) then
            allSuccess = false
        end
    end
    
    return allSuccess
end

function AttributeHelper.batchGet(owner, attributeTypes)
    if not owner or not attributeTypes then
        ugcprint("AttributeHelper.batchGet - Invalid parameters")
        return {}
    end
    
    local result = {}
    for _, attributeType in ipairs(attributeTypes) do
        result[attributeType] = AttributeHelper.getValue(owner, attributeType)
    end
    return result
end

function AttributeHelper.applySkillEffects(owner, effects)
    if not owner or not effects then
        ugcprint("AttributeHelper.applySkillEffects - Invalid parameters")
        return {}
    end
    
    local operationIds = {}
    for i, effect in ipairs(effects) do
        if effect.attribute and effect.operation and effect.value then
            local operationId = AttributeHelper.operate(owner, effect.attribute, effect.operation, effect.value)
            if operationId ~= "" then
                operationIds[i] = operationId
            end
        end
    end
    return operationIds
end

function AttributeHelper.removeSkillEffects(owner, operationIds)
    if not owner or not operationIds then
        ugcprint("AttributeHelper.removeSkillEffects - Invalid parameters")
        return false
    end
    
    local allSuccess = true
    
    for _, operationId in ipairs(operationIds) do
        if not AttributeHelper.removeOperation(owner, operationId) then
            allSuccess = false
        end
    end
    
    return allSuccess
end

function AttributeHelper.getAttributeName(attributeType)
    if not attributeType then
        ugcprint("AttributeHelper.getAttributeName - Invalid parameter")
        return ""
    end
    
    local value = attributeType
    if type(attributeType) == "string" then
        value = attributeType
    else
        for k, v in pairs(UGCNativeGameAttributeType or {}) do
            if v == attributeType then
                value = v
                break
            end
        end
        for k, v in pairs(UGCCustomGameAttributeType or {}) do
            if v == attributeType then
                value = v
                break
            end
        end
    end
    
    return (UGCNativeGameAttributeTypeCommentMap and UGCNativeGameAttributeTypeCommentMap[value]) or 
           (UGCCustomGameAttributeTypeCommentMap and UGCCustomGameAttributeTypeCommentMap[value]) or 
           tostring(value)
end

return AttributeHelper
