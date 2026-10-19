local CurrencyFormatter = {}

local GOLD_UNITS = {
    { value = 1e24, name = "秭" },
    { value = 1e20, name = "垓" },
    { value = 1e16, name = "京" },
    { value = 1e12, name = "兆" },
    { value = 1e8, name = "亿" },
    { value = 10000, name = "万" },
}

function CurrencyFormatter.FormatGold(goldValue)
    -- ugcprint("【CurrencyFormatter+FormatGold】=== 开始[格式化金币显示] ===")
    local numberValue = tonumber(goldValue) or 0
    local resultText = tostring(numberValue)
    -- ugcprint("【CurrencyFormatter+FormatGold】数据层: goldValue=" .. tostring(goldValue) .. ", numberValue=" .. tostring(numberValue))
    local success, errorMessage = pcall(function()
        if numberValue < 10000 then
            -- ugcprint("【CurrencyFormatter+FormatGold】分支: 金币小于1万，只保留整数")
            resultText = tostring(math.floor(numberValue))
        else
            local selectedUnit = nil
            for _, unitInfo in ipairs(GOLD_UNITS) do
                local isUnitMatched = numberValue >= unitInfo.value
                -- ugcprint("【CurrencyFormatter+FormatGold】数据层: 检查单位=" .. tostring(unitInfo.name) .. ", 阈值=" .. tostring(unitInfo.value) .. ", isUnitMatched=" .. tostring(isUnitMatched))
                if isUnitMatched then
                    selectedUnit = unitInfo
                    -- ugcprint("【CurrencyFormatter+FormatGold】分支: 命中最大合适单位=" .. tostring(selectedUnit.name))
                    break
                else
                    -- ugcprint("【CurrencyFormatter+FormatGold】分支: 当前单位不合适=" .. tostring(unitInfo.name))
                end
            end
            if selectedUnit then
                local scaledValue = numberValue / selectedUnit.value
                local truncatedValue = math.floor(scaledValue * 10000) / 10000
                -- 格式化后的数值文本，最多保留4位小数并移除末尾无效0
                local formattedValue = string.format("%.4f", truncatedValue):gsub("0+$", ""):gsub("%.$", "")
                resultText = formattedValue .. selectedUnit.name
                -- ugcprint("【CurrencyFormatter+FormatGold】数据层: scaledValue=" .. tostring(scaledValue) .. ", truncatedValue=" .. tostring(truncatedValue) .. ", resultText=" .. tostring(resultText))
            else
                resultText = tostring(numberValue)
                -- ugcprint("【CurrencyFormatter+FormatGold】分支: 未命中单位，返回原始数值")
            end
        end
    end)
    if success then
        -- ugcprint("【CurrencyFormatter+FormatGold】分支: 格式化成功, resultText=" .. tostring(resultText))
    else
        -- ugcprint("【CurrencyFormatter+FormatGold】错误: " .. tostring(errorMessage))
        resultText = tostring(numberValue)
    end
    -- ugcprint("【CurrencyFormatter+FormatGold】=== [格式化金币显示]完毕 ===")
    return resultText
end

return CurrencyFormatter
