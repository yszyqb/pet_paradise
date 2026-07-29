local CurrencyFormatter = {}

local GOLD_UNITS = {
    { value = 1e24, name = "秭" },
    { value = 1e20, name = "垓" },
    { value = 1e16, name = "京" },
    { value = 1e12, name = "兆" },
    { value = 1e8, name = "亿" },
    { value = 10000, name = "万" },
}

function CurrencyFormatter.FormatGold(GoldValue)
    -- ugcprint("【CurrencyFormatter+FormatGold】=== 开始[格式化金币显示] ===")
    local NumberValue = tonumber(GoldValue) or 0
    local ResultText = tostring(NumberValue)
    -- ugcprint("【CurrencyFormatter+FormatGold】数据层: GoldValue=" .. tostring(GoldValue) .. ", NumberValue=" .. tostring(NumberValue))
    local Success, ErrorMessage = pcall(function()
        if NumberValue < 10000 then
            -- ugcprint("【CurrencyFormatter+FormatGold】分支: 金币小于1万，只保留整数")
            ResultText = tostring(math.floor(NumberValue))
        else
            local SelectedUnit = nil
            for _, UnitInfo in ipairs(GOLD_UNITS) do
                local bMatchUnit = NumberValue >= UnitInfo.value
                -- ugcprint("【CurrencyFormatter+FormatGold】数据层: 检查单位=" .. tostring(UnitInfo.name) .. ", 阈值=" .. tostring(UnitInfo.value) .. ", bMatchUnit=" .. tostring(bMatchUnit))
                if bMatchUnit then
                    SelectedUnit = UnitInfo
                    -- ugcprint("【CurrencyFormatter+FormatGold】分支: 命中最大合适单位=" .. tostring(SelectedUnit.name))
                    break
                else
                    -- ugcprint("【CurrencyFormatter+FormatGold】分支: 当前单位不合适=" .. tostring(UnitInfo.name))
                end
            end
            if SelectedUnit then
                local ScaledValue = NumberValue / SelectedUnit.value
                local TruncatedValue = math.floor(ScaledValue * 10000) / 10000
                -- 格式化后的数值文本，最多保留4位小数并移除末尾无效0
                local FormattedValue = string.format("%.4f", TruncatedValue):gsub("0+$", ""):gsub("%.$", "")
                ResultText = FormattedValue .. SelectedUnit.name
                -- ugcprint("【CurrencyFormatter+FormatGold】数据层: ScaledValue=" .. tostring(ScaledValue) .. ", TruncatedValue=" .. tostring(TruncatedValue) .. ", ResultText=" .. tostring(ResultText))
            else
                ResultText = tostring(NumberValue)
                -- ugcprint("【CurrencyFormatter+FormatGold】分支: 未命中单位，返回原始数值")
            end
        end
    end)
    if Success then
        -- ugcprint("【CurrencyFormatter+FormatGold】分支: 格式化成功, ResultText=" .. tostring(ResultText))
    else
        -- ugcprint("【CurrencyFormatter+FormatGold】错误: " .. tostring(ErrorMessage))
        ResultText = tostring(NumberValue)
    end
    -- ugcprint("【CurrencyFormatter+FormatGold】=== [格式化金币显示]完毕 ===")
    return ResultText
end

return CurrencyFormatter
