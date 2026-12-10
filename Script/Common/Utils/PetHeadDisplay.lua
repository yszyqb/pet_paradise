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

-- ============================================================
-- 头像尺寸统一推导（G12）
-- 问题：各界面各自写死像素 / 各用 SetBrushFromTexture(tex, true) 让尺寸跟着贴图走，
--       结果同一个界面里 7 只宠物头像视觉大小不一致（「除鸡外头像大小不对」）。
-- 口径：头像边长 = 容器较短边 × HeightRatio（默认 1.0，即等高），并夹在 [MinSize, MaxSize] 内。
--       调用方只传「容器控件」，不再传像素。
-- ============================================================

PetHeadDisplay.HEAD_ICON = {
    HeightRatio = 1.0, -- 头像边长占容器较短边的比例（1.0 = 头像与容器等高）
    MinSize = 24,      -- 下限，避免容器未布局时算出 0
    MaxSize = 512,     -- 上限，避免异常布局把头像放大到爆屏
}

-- Slot 是否支持 SetSize 的类级缓存：ButtonSlot 等不导出 SetSize，
-- 每次访问属性都会抛 Lua_GetPropertyValue 异常（pcall 能拦住 Lua 层，但每次仍要付代价且有日志噪音）。
local SlotSizeSupportByClass = {} -- Slot 类名 -> boolean

--- 按 Slot 类名做一次能力探测，之后同类型 Slot 直接跳过。
--- @param slot userdata 目标 Slot
--- @param size table { X = number, Y = number }
--- @return boolean 是否真正设置成功
local function TryApplySlotSize(slot, size)
    if not slot then
        return false
    end
    local className = nil -- Slot 类名，作为能力缓存键
    pcall(function()
        local slotClass = slot:GetClass()
        if slotClass then
            className = tostring(slotClass:GetName())
        end
    end)
    if className and SlotSizeSupportByClass[className] == false then
        return false
    end
    local applied = pcall(function()
        slot:SetSize(size)
    end)
    if className then
        SlotSizeSupportByClass[className] = applied and true or false
    end
    return applied and true or false
end

--- 控件尺寸有效性判定（供延迟重试前判断控件是否还活着）。
--- @param widget userdata 控件
--- @return boolean 是否有效
local function IsWidgetValid(widget)
    if not widget then
        return false
    end
    if UE and UE.IsValid then
        local ok, valid = pcall(function()
            return UE.IsValid(widget)
        end)
        if ok then
            return valid == true
        end
    end
    return true
end

--- 读取控件当前布局尺寸。
--- 依次尝试 GetCachedGeometry → GetLocalSize（真实布局尺寸），再退 GetDesiredSize（期望尺寸）。
--- @param widget userdata 控件
--- @return table|nil { X, Y }；读不到或为 0 时返回 nil
function PetHeadDisplay.GetWidgetSize(widget)
    if not widget then
        return nil
    end

    local okGeo, geometry = pcall(function()
        return widget:GetCachedGeometry()
    end)
    if okGeo and geometry then
        local okSize, size = pcall(function()
            return geometry:GetLocalSize()
        end)
        if okSize and size and tonumber(size.X) and tonumber(size.Y) then
            local width = tonumber(size.X) or 0
            local height = tonumber(size.Y) or 0
            if width > 0 and height > 0 then
                return { X = width, Y = height }
            end
        end
    end

    local okDesired, desired = pcall(function()
        return widget:GetDesiredSize()
    end)
    if okDesired and desired and tonumber(desired.X) and tonumber(desired.Y) then
        local width = tonumber(desired.X) or 0
        local height = tonumber(desired.Y) or 0
        if width > 0 and height > 0 then
            return { X = width, Y = height }
        end
    end

    return nil
end

--- 由容器推导头像边长（正方形，取容器较短边）。
--- @param containerWidget userdata 容器控件（头像所在格子 / 边框）
--- @param options table|nil { HeightRatio, MinSize, MaxSize }
--- @return number|nil 头像边长（像素）；容器尺寸读不到时返回 nil
function PetHeadDisplay.CalcHeadIconSide(containerWidget, options)
    options = options or {}
    local base = PetHeadDisplay.HEAD_ICON
    local size = PetHeadDisplay.GetWidgetSize(containerWidget)
    if not size then
        return nil
    end

    local ratio = tonumber(options.HeightRatio) or base.HeightRatio
    local minSize = tonumber(options.MinSize) or base.MinSize
    local maxSize = tonumber(options.MaxSize) or base.MaxSize
    local side = math.min(size.X, size.Y) * ratio
    if side < minSize then
        side = minSize
    end
    if side > maxSize then
        side = maxSize
    end
    return side
end

--- 把头像控件设成「由容器推导的正方形尺寸」。
--- 同时写两处，覆盖两种常见的蓝图接法：
---   ① Slot.SetSize（头像在 CanvasPanel / GridPanel 里，由 Slot 决定大小）
---   ② Brush.ImageSize（Image 用 SetBrushFromTexture(tex, false) 时以 Brushes 尺寸为准）
--- @param iconWidget userdata 头像控件（通常是 UImage）
--- @param containerWidget userdata 容器控件；传 nil 时退化为用头像自身尺寸
--- @param options table|nil { HeightRatio, MinSize, MaxSize }
--- @return number|nil 实际应用的边长；读不到容器尺寸时返回 nil（调用方可安排一次重试）
function PetHeadDisplay.ApplyHeadIconSize(iconWidget, containerWidget, options)
    if not iconWidget then
        return nil
    end

    local side = PetHeadDisplay.CalcHeadIconSide(containerWidget or iconWidget, options)
    if not side then
        return nil
    end
    local square = { X = side, Y = side }

    local slot = nil
    pcall(function()
        slot = iconWidget.Slot
    end)
    if slot then
        TryApplySlotSize(slot, square)
    end

    pcall(function()
        if not iconWidget.GetBrush or not iconWidget.SetBrush then
            return
        end
        local brush = iconWidget:GetBrush()
        if not brush then
            return
        end
        -- ImageSize 用普通表即可（工程先例：PetChoice1 的 buttonimage_1 同写法）
        brush.ImageSize = { X = side, Y = side }
        iconWidget:SetBrush(brush)
    end)

    return side
end

--- 设置头像贴图并统一尺寸（替代 SetBrushFromTexture(tex, true)：后者让尺寸跟着贴图长宽比走，
--- 不同宠物贴图尺寸不同就会一大一小）。
--- @param iconWidget userdata 头像控件
--- @param texture userdata 贴图对象
--- @param containerWidget userdata 容器控件
--- @param options table|nil { HeightRatio, MinSize, MaxSize }
--- @return boolean 是否设置成功
function PetHeadDisplay.ApplyHeadIconTexture(iconWidget, texture, containerWidget, options)
    if not iconWidget or not texture then
        return false
    end
    local ok = pcall(function()
        -- bMatchSize=false：不让贴图尺寸决定控件尺寸，尺寸统一走 ApplyHeadIconSize
        iconWidget:SetBrushFromTexture(texture, false)
    end)
    if not ok then
        return false
    end
    PetHeadDisplay.ApplyHeadIconSize(iconWidget, containerWidget, options)
    return true
end

--- 应用头像尺寸，并在构造期读不到容器尺寸时安排一次延迟重试（不是逐帧 Tick）。
--- 背景：UI 的 Construct 阶段控件可能还没完成布局，GetCachedGeometry 为 0；下一帧（0.05s 后）才拿得到真实尺寸。
--- @param owner userdata 定时器宿主（通常是 UI 实例，UI 销毁后定时器随之失效）
--- @param iconWidget userdata 头像控件
--- @param containerWidget userdata 容器控件
--- @param options table|nil { HeightRatio, MinSize, MaxSize, RetryDelay }
--- @return number|nil 首次设置的边长；走重试时返回 nil
function PetHeadDisplay.ScheduleApplyHeadIconSize(owner, iconWidget, containerWidget, options)
    local side = PetHeadDisplay.ApplyHeadIconSize(iconWidget, containerWidget, options)
    if side then
        return side
    end
    if not owner or not UGCGameSystem or not UGCGameSystem.SetTimer then
        return nil
    end
    local retryDelay = (options and tonumber(options.RetryDelay)) or 0.05
    pcall(function()
        UGCGameSystem.SetTimer(owner, function()
            if not IsWidgetValid(iconWidget) then
                return
            end
            PetHeadDisplay.ApplyHeadIconSize(iconWidget, containerWidget, options)
        end, retryDelay, false)
    end)
    return nil
end

return PetHeadDisplay
