-- TitleUI.lua - 【E 组·称号界面】逻辑（数据绑定层）
--
-- 本轮只做「配置 + 逻辑 + 界面数据绑定」，蓝图资产（TitleUI.uasset）还没有按 v5 重做，
-- 所以本文件不引用任何控件、不建控件，只对外提供纯数据：
--   TitleUI.GetTabs()                          页签列表
--   TitleUI.BuildViewModel(player, filter)     整页视图模型（列表行 + 详情 + 汇总）
--   TitleUI.BuildRow(player, key)              单行视图模型
--   TitleUI.HandleRowClick(player, key)        点击一行（佩戴 / 取消佩戴）
--   TitleUI.GetWearingDetail(player)           当前佩戴称号的详情
--
-- 蓝图侧拿到 ViewModel 后按 Rows[i].Xxx 直接刷文本/颜色即可，换界面不用改这里。
--
-- 🔴 需要的控件清单（1920×1080，给下一轮建 uasset 用；本轮不新建）
--   根 Canvas_WBP_Title                      CanvasPanel   0,0        1920×1080
--   Image_Mask                               Image         0,0        1920×1080   #000000 70%
--   Panel_Main                               Border       140,80     1640×920    深墨底 + 金色描边
--   Text_Title                               TextBlock    50,30      260×48      Size 30  "称号图鉴"
--   Text_Progress                            TextBlock    1240,34    350×40      Size 20  右对齐 "已解锁 3/20"
--   Tab_All / Tab_Permanent / Tab_Dynamic    Button       50/158/266,100  96×40   Size 18   "全部/永久/动态"
--   ScrollBox_List                           ScrollBox    50,156     470×700
--   TitleRow (模板，复用 20 份)              Button       0,0        470×96
--     Image_RowGlow                          Image        0,0        470×96      选中态发光
--     Image_Icon                             Image        12,12      72×72       称号图标
--     Text_RowName                           TextBlock    96,10      220×32      Size 22
--     Text_RowCategory                       TextBlock    96,46      120×24      Size 14
--     Text_RowState                          TextBlock    330,12     120×30      Size 16  右对齐
--   Panel_Detail                             Border       556,156    1034×700
--   Image_DetailIcon                         Image        866,24     128×128
--   Text_DetailName                          TextBlock    40,32      640×48      Size 30
--   Text_DetailMeta                          TextBlock    40,86      800×28      Size 16   "分类 · 有效期"
--   Text_LabelObtain / Text_DetailObtain     TextBlock    40,168 / 40,200   954×56   Size 18
--   Text_LabelCollect / Text_DetailCollect   TextBlock    40,272 / 40,304   954×110  Size 18
--   Text_LabelWear / Text_DetailWear         TextBlock    40,436 / 40,468   954×80   Size 18
--   Text_LabelVisual / Text_DetailVisual     TextBlock    40,560 / 40,592   954×40   Size 18
--   Button_Wear                              Button       40,640     260×72      Size 24  "佩戴 / 取消佩戴"
--   Text_WearHint                            TextBlock    320,660    640×32      Size 16
--   Button_Close                             Button       1568,24    56×56
--   字号说明：以上是网页 1:1 设计 px；UMG 用 Font_FZ_Medium 时 Size = 设计 px × 0.77
--            （2026-12-07 任务列表实测量得，墨迹高比 1.00~1.06）。

local TitleConfig = require("Script.Common.Utils.TitleConfig")
local TitleSystem = require("Script.Common.Utils.TitleSystem")
local BonusPool = require("Script.Common.Utils.BonusPool")

local TitleUI = {}

-- 页签：全部 / 永久 / 动态 + 按分类
TitleUI.FILTER_ALL = "全部"
TitleUI.FILTER_PERMANENT = "永久"
TitleUI.FILTER_DYNAMIC = "动态"
TitleUI.FILTER_UNLOCKED = "已解锁"
TitleUI.FILTER_LOCKED = "未解锁"

-- 状态配色（LinearColor 的 sRGB 十六进制，蓝图侧自行转线性）
TitleUI.COLOR_WORN = "FFD24AFF"       -- 佩戴中
TitleUI.COLOR_UNLOCKED = "F7D68BFF"   -- 已解锁
TitleUI.COLOR_DYNAMIC = "FF6B5EFF"    -- 排行榜动态持有
TitleUI.COLOR_LOCKED = "9AA0A6FF"     -- 未解锁

TitleUI.TEXT_WEAR = "佩戴"
TitleUI.TEXT_UNWEAR = "取消佩戴"
TitleUI.TEXT_EMPTY_COLLECT = "无"
TitleUI.TEXT_HINT_DYNAMIC_LOST = "排行榜称号：当前不在第 1 名，掉榜已失效"
TitleUI.TEXT_HINT_TITLE = "佩戴后头顶显示称号，并额外获得佩戴专属属性"

--- 取界面页签
--- @return table tabs { { Key = , Text = } }
function TitleUI.GetTabs()
    local tabs = {
        { Key = TitleUI.FILTER_ALL, Text = TitleUI.FILTER_ALL },
        { Key = TitleUI.FILTER_PERMANENT, Text = TitleUI.FILTER_PERMANENT },
        { Key = TitleUI.FILTER_DYNAMIC, Text = TitleUI.FILTER_DYNAMIC },
    }
    for _, category in ipairs(TitleConfig.CATEGORY_ORDER) do
        tabs[#tabs + 1] = { Key = category, Text = category }
    end
    return tabs
end

--- 单行状态文案与颜色
--- @param key string 称号 Key
--- @param active boolean 当前是否生效
--- @param wearing string 当前佩戴的 Key
--- @param isDynamicHeld boolean 动态称号是否持有
--- @return string stateText
--- @return string color
local function BuildState(key, active, wearing, isDynamicHeld)
    if wearing == key then
        return "佩戴中", TitleUI.COLOR_WORN
    end
    if active then
        if TitleConfig.IsDynamic(key) then
            return "当前持有", TitleUI.COLOR_DYNAMIC
        end
        return "已解锁", TitleUI.COLOR_UNLOCKED
    end
    if TitleConfig.IsDynamic(key) and not isDynamicHeld then
        return "掉榜失效", TitleUI.COLOR_LOCKED
    end
    return "未解锁", TitleUI.COLOR_LOCKED
end

--- 单行视图模型
--- @param player userdata|number 玩家控制器 / Pawn / UID
--- @param key string 称号 Key
--- @return table|nil row
function TitleUI.BuildRow(player, key)
    local entry = TitleConfig.Get(key)
    if entry == nil then
        return nil
    end

    local wearing = TitleSystem.GetWearing(player)
    local isDynamicHeld = TitleConfig.IsDynamic(key) and TitleSystem.GetDynamicHeld(player)[key] == true
    local active = TitleSystem.IsUnlocked(player, key)

    local collectText = TitleConfig.GetCollectText(key)
    local wearText = TitleConfig.GetWearText(key)
    local stateText, stateColor = BuildState(key, active, wearing, isDynamicHeld)

    return {
        Key = entry.Key,
        Name = entry.Name,
        Category = entry.Category,
        Obtain = entry.Obtain,
        Duration = entry.Duration,
        IsDynamic = entry.Dynamic == true,
        IconPath = entry.IconPath,
        Visual = entry.Visual,
        Role = entry.Role,
        CollectText = (collectText ~= "" and collectText or TitleUI.TEXT_EMPTY_COLLECT),
        WearText = (wearText ~= "" and wearText or TitleUI.TEXT_EMPTY_COLLECT),
        DetailText = entry.Obtain .. "\n收集永久：" .. (collectText ~= "" and collectText or TitleUI.TEXT_EMPTY_COLLECT) ..
            "\n佩戴专属：" .. (wearText ~= "" and wearText or TitleUI.TEXT_EMPTY_COLLECT) ..
            "\n视觉表现：" .. tostring(entry.Visual),
        Active = active,
        Unlocked = active,
        IsWearing = wearing == entry.Key,
        IsDynamicHeld = isDynamicHeld,
        StateText = stateText,
        StateColor = stateColor,
    }
end

--- 过滤判定
--- @param row table 行模型
--- @param filter string|nil 页签 Key
--- @return boolean
local function MatchFilter(row, filter)
    local key = filter or TitleUI.FILTER_ALL
    if key == TitleUI.FILTER_ALL or key == "" then
        return true
    end
    if key == TitleUI.FILTER_PERMANENT then
        return row.IsDynamic == false
    end
    if key == TitleUI.FILTER_DYNAMIC then
        return row.IsDynamic == true
    end
    if key == TitleUI.FILTER_UNLOCKED then
        return row.Active == true
    end
    if key == TitleUI.FILTER_LOCKED then
        return row.Active == false
    end
    return row.Category == key
end

--- 汇总文案：当前生效称号给到的加算（只算称号，不含别的系统）
--- @param player userdata|number 玩家控制器 / Pawn / UID
--- @return table summary { Gold = , Exp = , Charm = , GoldText = , ... }
local function BuildSummary(player)
    local totals, wearTotals = TitleSystem.GetActiveTotals(player)
    local summary = {
        Gold = totals[BonusPool.CAT.Gold] or 0,
        Exp = totals[BonusPool.CAT.Exp] or 0,
        Charm = totals[BonusPool.CAT.Charm] or 0,
        BoxDamage = totals[BonusPool.CAT.BoxDamage] or 0,
        Offline = totals[BonusPool.CAT.Offline] or 0,
        CollectText = TitleConfig.BuildBonusText(totals),
        WearText = TitleConfig.BuildBonusText(wearTotals),
    }
    return summary
end

--- 整页视图模型
--- @param player userdata|number 玩家控制器 / Pawn / UID
--- @param filter string|nil 页签 Key，默认全部
--- @param selectedKey string|nil 当前选中的称号 Key
--- @return table viewModel
function TitleUI.BuildViewModel(player, filter, selectedKey)
    local rows = {}
    local unlockedCount = 0
    local permanentTotal = #TitleConfig.PERMANENT_LIST

    for _, entry in ipairs(TitleConfig.LIST) do
        local row = TitleUI.BuildRow(player, entry.Key)
        if row ~= nil then
            if row.Active then
                unlockedCount = unlockedCount + 1
            end
            if MatchFilter(row, filter) then
                rows[#rows + 1] = row
            end
        end
    end

    local wearing = TitleSystem.GetWearing(player)
    local detail = nil
    local detailKey = selectedKey
    if detailKey == nil or detailKey == "" then
        detailKey = (wearing ~= "" and wearing or (rows[1] ~= nil and rows[1].Key or nil))
    end
    if detailKey ~= nil then
        detail = TitleUI.BuildRow(player, detailKey)
    end

    return {
        Tabs = TitleUI.GetTabs(),
        Filter = filter or TitleUI.FILTER_ALL,
        Rows = rows,
        RowCount = #rows,
        Total = #TitleConfig.LIST,
        PermanentTotal = permanentTotal,
        DynamicTotal = #TitleConfig.DYNAMIC_LIST,
        UnlockedCount = unlockedCount,
        ProgressText = "已解锁 " .. tostring(unlockedCount) .. "/" .. tostring(#TitleConfig.LIST),
        WearingKey = wearing,
        WearingName = (wearing ~= "" and TitleConfig.Get(wearing) ~= nil and TitleConfig.Get(wearing).Name or ""),
        Detail = detail,
        Summary = BuildSummary(player),
        WearButtonText = (detail ~= nil and detail.IsWearing) and TitleUI.TEXT_UNWEAR or TitleUI.TEXT_WEAR,
        HintText = TitleUI.TEXT_HINT_TITLE,
    }
end

--- 当前佩戴称号详情
--- @param player userdata|number 玩家控制器 / Pawn / UID
--- @return table|nil row
function TitleUI.GetWearingDetail(player)
    local wearing = TitleSystem.GetWearing(player)
    if wearing == "" then
        return nil
    end
    return TitleUI.BuildRow(player, wearing)
end

--- 点击一行：未佩戴则佩戴，已佩戴则取消
--- @param player userdata|number 玩家控制器 / Pawn / UID
--- @param key string 称号 Key
--- @return boolean ok 是否成功
--- @return string message 给玩家看的提示
function TitleUI.HandleRowClick(player, key)
    local entry = TitleConfig.Get(key)
    if entry == nil then
        return false, "未知称号"
    end

    local wearing = TitleSystem.GetWearing(player)
    if wearing == entry.Key then
        local ok, message = TitleSystem.SetWearing(player, "")
        if not ok then
            return false, "取消失败：" .. tostring(message)
        end
        return true, "已取消佩戴"
    end

    if not TitleSystem.IsUnlocked(player, entry.Key) then
        if entry.Dynamic then
            return false, TitleUI.TEXT_HINT_DYNAMIC_LOST
        end
        return false, "尚未解锁该称号"
    end

    local ok, message = TitleSystem.SetWearing(player, entry.Key)
    if not ok then
        return false, "佩戴失败：" .. tostring(message)
    end
    return true, "已佩戴「" .. entry.Name .. "」"
end

--- 排序后的分类列表（详情页/筛选器用）
--- @return table categories
function TitleUI.GetCategories()
    local categories = {}
    for index, category in ipairs(TitleConfig.CATEGORY_ORDER) do
        categories[#categories + 1] = { Key = category, Text = category, Order = index }
    end
    return categories
end

return TitleUI
