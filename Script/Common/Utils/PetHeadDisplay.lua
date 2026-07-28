local PetHeadDisplay = {}

local FONT_SRC = "/Engine/EngineFonts/Roboto.Roboto"

-- 宠物等级段前缀样式：每10级一个阶段，根据等级自动选择对应样式
local PET_TIER_STYLES = {
    [1]  = { prefix = "",      color = "E8E8E8", shadow_color = "00000055", shadow_offset = "2;2" },  -- 新手-1级
    [2]  = { prefix = "◆",     color = "D4DD96", shadow_color = "00000055", shadow_offset = "2;2" },  -- 普通-11级
    [3]  = { prefix = "◇",     color = "FFDD88", shadow_color = "00000077", shadow_offset = "2;2" },  -- 优秀-21级
    [4]  = { prefix = "★",     color = "FFC436", shadow_color = "00000077", shadow_offset = "2;2" },  -- 精良-31级
    [5]  = { prefix = "☆",     color = "FF9F38", shadow_color = "00000099", shadow_offset = "2;2" },  -- 稀有-41级
    [6]  = { prefix = "✦",     color = "FF6F42", shadow_color = "00000099", shadow_offset = "2;2" },  -- 史诗-51级
    [7]  = { prefix = "✧",     color = "D84858", shadow_color = "000000BB", shadow_offset = "2;2" },  -- 传说-61级
    [8]  = { prefix = "☀",     color = "A248D8", shadow_color = "000000BB", shadow_offset = "2;2" },  -- 神话-71级
    [9]  = { prefix = "♛",     color = "4F88FF", shadow_color = "000000CC", shadow_offset = "2;2" },  -- 至尊-81级
    [10] = { prefix = "✪",     color = "36F0C8", shadow_color = "000000CC", shadow_offset = "2;2" },  -- 满级-91级
}

--- 根据等级生成带前缀和样式标签的宠物名称富文本
--- 格式：<font ...>{前缀}{宠物名称}</>
---@param petActor any 宠物 Actor，用于读取等级
---@param petName string 原始宠物名称
---@return string 带富文本标签的格式化名称
function PetHeadDisplay.BuildPetNameRichText(petActor, petName)
    local level = PetHeadDisplay.GetPetLevel(petActor)
    local tier = PetHeadDisplay.GetUnlockedWorkAreaLevelByLevel(level)
    local style = PET_TIER_STYLES[tier] or PET_TIER_STYLES[1]
    local displayName = style.prefix .. tostring(petName or "")
    return string.format(
        '<font src="%s" size="18" color="%s" use_shadow="1" shadow_color="%s" shadow_offset="%s">%s</>',
        FONT_SRC,
        style.color,
        style.shadow_color,
        style.shadow_offset,
        displayName
    )
end

local PET_TEXT_STYLE = {
    base = {
        size = 10,
        use_shadow = "1",
        shadow_color = "10243AFF",
        shadow_offset = "2;2",
    },
    label = {
        color = "EAF7FFFF",
    },
    value = {
        color = "FFD86CFF",
    },
    separator = {
        color = "8CEBFFFF",
    },
    text = {
        color = "7ED9FFFF",
    },
}

local function buildFontTag(value, style)
    local safeValue = tostring(value or "")
    if safeValue == "" then
        return ""
    end

    local mergedStyle = {}
    for key, styleValue in pairs(PET_TEXT_STYLE.base) do
        mergedStyle[key] = styleValue
    end
    for key, styleValue in pairs(style or {}) do
        mergedStyle[key] = styleValue
    end

    return string.format(
        '<font src="%s" size="%s" color="%s" use_shadow="%s" shadow_color="%s" shadow_offset="%s">%s</>',
        FONT_SRC,
        tostring(mergedStyle.size or 10),
        tostring(mergedStyle.color or "FFFFFFFF"),
        tostring(mergedStyle.use_shadow or "1"),
        tostring(mergedStyle.shadow_color or "000000FF"),
        tostring(mergedStyle.shadow_offset or "2;2"),
        safeValue
    )
end

local function GetAttr(owner, attrName, defaultValue)
    if not owner or not attrName then
        return defaultValue
    end

    local ok, value = pcall(function()
        return UGCAttributeSystem.GetGameAttributeValue(owner, attrName)
    end)

    if ok and value ~= nil then
        return value
    end

    return defaultValue
end

function PetHeadDisplay.GetPetLevel(petActor)
    local level = tonumber(GetAttr(petActor, "Level", 1)) or 1
    level = math.floor(level)
    if level < 1 then
        level = 1
    end
    return level
end

function PetHeadDisplay.GetUnlockedWorkAreaLevelByLevel(level)
    local safeLevel = tonumber(level) or 1
    safeLevel = math.floor(safeLevel)
    if safeLevel < 1 then
        safeLevel = 1
    end

    return math.min(math.floor(safeLevel / 10) + 1, 10)
end

function PetHeadDisplay.BuildHeadDisplayTextByLevel(level)
    local safeLevel = tonumber(level) or 1
    safeLevel = math.max(math.floor(safeLevel), 1)
    local unlockedWorkAreaLevel = PetHeadDisplay.GetUnlockedWorkAreaLevelByLevel(safeLevel)

    return table.concat({
        buildFontTag("Lv.", PET_TEXT_STYLE.label),
        buildFontTag(safeLevel, PET_TEXT_STYLE.value),
        buildFontTag(" | ", PET_TEXT_STYLE.separator),
        buildFontTag("解锁", PET_TEXT_STYLE.text),
        buildFontTag(unlockedWorkAreaLevel, PET_TEXT_STYLE.value),
        buildFontTag("级打工区", PET_TEXT_STYLE.text),
    })
end

function PetHeadDisplay.BuildHeadDisplayText(petActor)
    local level = PetHeadDisplay.GetPetLevel(petActor)
    return PetHeadDisplay.BuildHeadDisplayTextByLevel(level)
end

return PetHeadDisplay
