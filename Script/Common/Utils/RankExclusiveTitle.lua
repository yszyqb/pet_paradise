local RankExclusiveTitle = {}

RankExclusiveTitle.LeaderboardRankIDs = {
    Daily = 1,
    Weekly = 2,
    Monthly = 3,
}

RankExclusiveTitle.Events = {
    RankDataChanged = "RankExclusiveTitle.RankDataChanged",
}

local RankTitleConfigDaily = {
    { minRank = 1, maxRank = 1, title = "今日驯主" },
    { minRank = 2, maxRank = 10, title = "日榜大师" },
    { minRank = 11, maxRank = 99, title = "活跃玩家" },
    { minRank = 100, maxRank = 100, title = "踩点进门" },
}

local RankTitleConfigWeekly = {
    { minRank = 1, maxRank = 1, title = "至尊驯主" },
    { minRank = 2, maxRank = 10, title = "传说大师" },
    { minRank = 11, maxRank = 99, title = "精英玩家" },
    { minRank = 100, maxRank = 100, title = "周末守门" },
}

local RankTitleConfigMonthly = {
    { minRank = 1, maxRank = 1, title = "万灵至尊" },
    { minRank = 2, maxRank = 10, title = "御灵天师" },
    { minRank = 11, maxRank = 99, title = "训宠专家" },
    { minRank = 100, maxRank = 100, title = "月末掌门" },
}

RankExclusiveTitle.RankTitleConfigDaily = RankTitleConfigDaily
RankExclusiveTitle.RankTitleConfigWeekly = RankTitleConfigWeekly
RankExclusiveTitle.RankTitleConfigMonthly = RankTitleConfigMonthly

local FONT_SRC = "/Engine/EngineFonts/Roboto.Roboto"
local PLAYER_TITLE_SEPARATOR = " | "
local PLAYER_TITLE_BASE_STYLE = {
    size = 10,
    use_shadow = "1",
    shadow_color = "241400FF",
    shadow_offset = "2;2",
}
local PLAYER_TITLE_THEME = {
    Daily = {
        color = "FFE978FF",
    },
    Weekly = {
        color = "FFB347FF",
    },
    Monthly = {
        color = "FF6B5EFF",
    },
    Separator = {
        color = "FFF7D68B",
    },
}

local function buildFontTag(value, style)
    local safeValue = tostring(value or "")
    if safeValue == "" then
        return ""
    end

    local mergedStyle = {}
    for key, styleValue in pairs(PLAYER_TITLE_BASE_STYLE) do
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

local function buildPlayerTitleSegment(titleText, themeKey)
    if not titleText then
        return nil
    end

    return buildFontTag(titleText, PLAYER_TITLE_THEME[themeKey])
end

local function buildSeparatorText()
    return buildFontTag(PLAYER_TITLE_SEPARATOR, PLAYER_TITLE_THEME.Separator)
end

function RankExclusiveTitle.getTitleByRank(rank, config)
    local numericRank = tonumber(rank) -- 排行榜接口返回的标准化名次。
    if not numericRank or numericRank == -1 or not config then
        return nil
    end
    if numericRank ~= 1 then
        return nil
    end
    rank = numericRank

    for _, rule in ipairs(config) do
        if rank >= rule.minRank and rank <= rule.maxRank then
            return rule.title
        end
    end

    return nil
end

function RankExclusiveTitle.buildExclusiveTitleText(playerName, rankDataDaily, rankDataWeekly, rankDataMonthly)
    local dailyData = rankDataDaily or {}
    local weeklyData = rankDataWeekly or {}
    local monthlyData = rankDataMonthly or {}
    local titles = {}

    local dailyTitle = RankExclusiveTitle.getTitleByRank(dailyData.Rank, RankTitleConfigDaily)
    local weeklyTitle = RankExclusiveTitle.getTitleByRank(weeklyData.Rank, RankTitleConfigWeekly)
    local monthlyTitle = RankExclusiveTitle.getTitleByRank(monthlyData.Rank, RankTitleConfigMonthly)

    if dailyTitle then
        table.insert(titles, buildPlayerTitleSegment(dailyTitle, "Daily"))
    end
    if weeklyTitle then
        table.insert(titles, buildPlayerTitleSegment(weeklyTitle, "Weekly"))
    end
    if monthlyTitle then
        table.insert(titles, buildPlayerTitleSegment(monthlyTitle, "Monthly"))
    end

    return table.concat(titles, buildSeparatorText())
end

return RankExclusiveTitle
