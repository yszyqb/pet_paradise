-- PetEntryUI.lua - 【B 组·词条界面】逻辑（纯模块，内嵌到宠物详情页）
-- 4 槽 + 洗练 + 定魂锁 + 品质描边 + 保底进度
--
-- 本轮只做数据绑定与视图模型：不创建、不修改任何蓝图资产。
-- 需要控件时按本文件末尾 PANEL_SPEC 建（名字/类型/坐标/尺寸/字号），Panel_Entry 挂在
-- PlayerAttributeDetailUI 的 CanvasPanel_1 内容区，坐标以 Panel_Entry 左上角为 (0,0)。
--
-- 洗练必须走服务端：UI 只负责组装请求，实际调用由外层注入（RPC → PetEntrySystem.Polish）。
-- 用法：
--   PetEntryUI.SetPolishHandler(function(pet, lockCount, useMythStone)
--       return CF_FWDRPC(...)  -- 外层接 RPC，返回 ok, err, result
--   end)
--   local model = PetEntryUI.BuildViewModel(pet)
--   PetEntryUI.RequestPolish(pet, 0, false, function(ok, err, result) ... end)

local PetEntryConfig = require("Script.Common.Utils.PetEntryConfig")
local PetEntrySystem = require("Script.Common.Utils.PetEntrySystem")

local PetEntryUI = {}

-- 外层注入的洗练通道（服务端 RPC 包装）。未注入时 RequestPolish 直接返回失败。
local PolishHandler = nil

--- 注入洗练通道
--- @param handler function|nil function(pet, lockCount, useMythStone) -> ok, err, result
function PetEntryUI.SetPolishHandler(handler)
    if type(handler) == "function" then
        PolishHandler = handler
    else
        PolishHandler = nil
    end
end

--- 金币文本（走项目统一单位，取不到时退回千分位）
--- @param value number
--- @return string
local function FormatGold(value)
    local numberValue = tonumber(value) or 0
    local okRequire, CurrencyFormatter = pcall(require, "Script.Common.Utils.CurrencyFormatter")
    if okRequire and type(CurrencyFormatter) == "table" and type(CurrencyFormatter.FormatGold) == "function" then
        local okFormat, text = pcall(CurrencyFormatter.FormatGold, numberValue)
        if okFormat and text ~= nil then
            return tostring(text)
        end
    end
    return string.format("%d", math.floor(numberValue))
end

--- 品质显示名（含「普通/精良/稀有/史诗/传说/神话」）
--- @param qualityIndex number
--- @return string
local function QualityName(qualityIndex)
    local quality = PetEntryConfig.GetQualityByIndex(qualityIndex)
    if quality == nil then
        return ""
    end
    return quality.Name
end

--- 单槽显示数据
--- @param slotData table PetEntrySystem.GetSlots 的单项
--- @return table
local function BuildSlotView(slotData)
    local entry = slotData.Entry
    local view = {
        Slot = slotData.Slot,
        Unlocked = slotData.Unlocked,
        HasEntry = entry ~= nil,
        Id = "",
        Name = "",
        QualityIndex = 0,
        QualityId = "",
        QualityName = "",
        Hex = "#FFFFFF",
        Color = { r = 1, g = 1, b = 1, a = 1 },
        ValueText = "",
        Desc = "",
        Power = 0,
        Placeholder = "",
        Lockable = false,
        LockSelected = false,
    }
    if not slotData.Unlocked then
        local needReborn = PetEntryConfig.GetSlotUnlockReborn(slotData.Slot)
        view.Placeholder = string.format("第 %d 转解锁", needReborn)
        return view
    end
    if entry == nil then
        view.Placeholder = "未洗练"
        return view
    end
    view.Lockable = true
    local entryConfig = PetEntryConfig.GetEntry(entry.Id)
    local quality = PetEntryConfig.GetQualityByIndex(entry.Quality)
    view.Id = tostring(entry.Id or "")
    view.Name = entryConfig and entryConfig.Name or tostring(entry.Name or "")
    view.QualityIndex = tonumber(entry.Quality) or 0
    view.QualityId = quality and quality.Id or tostring(entry.QualityId or "")
    view.QualityName = QualityName(view.QualityIndex)
    view.Hex = quality and quality.Hex or "#FFFFFF"
    view.Color = PetEntryConfig.GetQualityLinearColor(view.QualityIndex)
    view.ValueText = PetEntryConfig.FormatValue(view.Id, entry.Value)
    view.Desc = entryConfig and entryConfig.Desc or ""
    view.Power = quality and tonumber(quality.Power) or 0
    return view
end

--- 保底进度文本（当前/阈值）
local function BuildPityView(pet)
    local pity = PetEntrySystem.GetPity(pet)
    local thresholds = pity.Thresholds or {}
    return {
        Purple = {
            Current = pity.NormalNoPurple,
            Threshold = thresholds.PurpleAt or PetEntryConfig.PITY.Normal.PurpleAt,
            Text = string.format("紫+ %d/%d", pity.NormalNoPurple, thresholds.PurpleAt or 0),
        },
        Orange = {
            Current = pity.NormalNoOrange,
            Threshold = thresholds.OrangeAt or PetEntryConfig.PITY.Normal.OrangeAt,
            Text = string.format("橙+ %d/%d", pity.NormalNoOrange, thresholds.OrangeAt or 0),
        },
        Red = {
            Current = pity.NormalNoRed,
            Threshold = thresholds.RedAt or PetEntryConfig.PITY.Normal.RedAt,
            Text = string.format("红 %d/%d", pity.NormalNoRed, thresholds.RedAt or 0),
        },
        MythRed = {
            Current = pity.MythNoRed,
            Threshold = thresholds.MythRedAt or PetEntryConfig.PITY.Myth.RedAt,
            Text = string.format("神话石红 %d/%d", pity.MythNoRed, thresholds.MythRedAt or 0),
        },
    }
end

--- 各锁定档的费用选项（0 ~ min(3, 未解锁槽位-1)）
local function BuildCostOptions(pet, unlocked)
    local options = {}
    local maxLock = PetEntryConfig.MAX_LOCK_COUNT
    if unlocked - 1 < maxLock then
        maxLock = unlocked - 1
    end
    if maxLock < 0 then
        maxLock = 0
    end
    for lockCount = 0, maxLock do
        local cost, detail = PetEntrySystem.GetPolishCost(pet, lockCount)
        local option = {
            LockCount = lockCount,
            Cost = cost or 0,
            CostText = FormatGold(cost or 0),
            SoulLockCost = detail and detail.SoulLockCost or 0,
            GoldMultiplier = detail and detail.GoldMultiplier or 1,
            Label = string.format("锁 %d 条", lockCount),
            Hint = PetEntryUI.GetLockHint(lockCount),
        }
        options[#options + 1] = option
    end
    return options
end

--- 组装界面视图模型（不修改任何状态）
--- @param pet userdata 宠物 Actor
--- @return table|nil model, string|nil err
function PetEntryUI.BuildViewModel(pet)
    if pet == nil then
        return nil, "宠物无效"
    end
    local ok, modelOrError = pcall(function()
        local slots = PetEntrySystem.GetSlots(pet)
        local unlocked = PetEntrySystem.GetUnlockedSlotCount(pet)
        local slotViews = {}
        for index = 1, #slots do
            slotViews[index] = BuildSlotView(slots[index])
        end
        return {
            PetName = (function()
                local okName, name = pcall(function()
                    return pet:GetName()
                end)
                if okName and name ~= nil then
                    return tostring(name)
                end
                return ""
            end)(),
            RebornCount = PetEntrySystem.GetRebornCount(pet),
            UnlockedSlotCount = unlocked,
            Power = PetEntrySystem.GetPower(pet),
            Gold = PetEntrySystem.GetGold(pet),
            GoldText = FormatGold(PetEntrySystem.GetGold(pet)),
            Items = {
                SoulLock = PetEntrySystem.GetItemCount(pet, PetEntryConfig.ITEMS.SoulLock),
                MythStone = PetEntrySystem.GetItemCount(pet, PetEntryConfig.ITEMS.MythStone),
            },
            Slots = slotViews,
            Pity = BuildPityView(pet),
            CostOptions = BuildCostOptions(pet, unlocked),
            LockableSlots = PetEntrySystem.GetLockableSlots(pet),
            QualityLegend = (function()
                local legend = {}
                for _, quality in ipairs(PetEntryConfig.QUALITIES) do
                    legend[#legend + 1] = {
                        Id = quality.Id,
                        Name = quality.Name,
                        Hex = quality.Hex,
                        Color = PetEntryConfig.GetQualityLinearColor(quality.Index),
                        Power = quality.Power,
                    }
                end
                return legend
            end)(),
        }
    end)
    if not ok then
        return nil, tostring(modelOrError)
    end
    return modelOrError, nil
end

--- 发洗练请求（服务端执行，回包后可选重刷模型）
--- @param pet userdata 宠物 Actor
--- @param lockCount number 0~3
--- @param useMythStone boolean
--- @param onDone function|nil function(ok, err, result, model)
--- @param lockedSlots table|nil 指定锁定槽位数组，如 {1,3}；不传由服务端按品质自动选
--- @return boolean ok, string|nil err, table|nil result
function PetEntryUI.RequestPolish(pet, lockCount, useMythStone, onDone, lockedSlots)
    if type(PolishHandler) ~= "function" then
        local err = "未接入洗练通道（需外层注入 RPC）"
        if type(onDone) == "function" then
            pcall(onDone, false, err, nil, nil)
        end
        return false, err, nil
    end
    local okCall, ok, err, result = pcall(PolishHandler, pet, lockCount, useMythStone, lockedSlots)
    if not okCall then
        local callError = tostring(ok)
        if type(onDone) == "function" then
            pcall(onDone, false, callError, nil, nil)
        end
        return false, callError, nil
    end
    if ok == true and type(onDone) == "function" then
        local model = PetEntryUI.BuildViewModel(pet)
        pcall(onDone, true, nil, result, model)
    elseif type(onDone) == "function" then
        pcall(onDone, false, err, result, nil)
    end
    return ok == true, err, result
end

--- 从界面勾选表收集锁定槽位（只认已解锁且有词条的槽；最多 3 条）
--- @param pet userdata 宠物 Actor
--- @param selection table { [slot] = true }
--- @return table|nil slots, string|nil err
function PetEntryUI.CollectLockedSlots(pet, selection)
    if pet == nil then
        return nil, "宠物无效"
    end
    if type(selection) ~= "table" then
        return {}, nil
    end
    local unlocked = PetEntrySystem.GetUnlockedSlotCount(pet)
    local slots = {}
    for slot = 1, PetEntryConfig.SLOT_COUNT do
        if selection[slot] then
            if slot > unlocked then
                return nil, string.format("槽位 %d 尚未解锁", slot)
            end
            if PetEntrySystem.GetEntryAt(pet, slot) == nil then
                return nil, string.format("槽位 %d 还没有词条", slot)
            end
            slots[#slots + 1] = slot
        end
    end
    if #slots > PetEntryConfig.MAX_LOCK_COUNT then
        return nil, "最多只能锁定 3 条词条"
    end
    return slots, nil
end

--- 锁定提示文本（按当前锁定条数）
--- @param lockCount number 0~3
--- @return string
function PetEntryUI.GetLockHint(lockCount)
    local rule = PetEntryConfig.GetLockRule(lockCount)
    if rule == nil then
        return ""
    end
    if lockCount <= 0 then
        return "未锁定：金币 ×1，不消耗定魂锁"
    end
    return string.format("锁 %d 条：金币 ×%d，定魂锁 ×%d", lockCount, rule.GoldMultiplier, rule.SoulLockCost)
end

--- 洗练结果的播报文本（神话需外层接全服播报）
--- @param result table PetEntrySystem.Polish 返回的 result
--- @return string
function PetEntryUI.FormatPolishResult(result)
    if type(result) ~= "table" or type(result.Rolls) ~= "table" then
        return ""
    end
    local parts = {}
    for _, roll in ipairs(result.Rolls) do
        local entry = roll.Entry
        if type(entry) == "table" then
            parts[#parts + 1] = string.format("%s %s %s",
                QualityName(entry.Quality), tostring(entry.Name), PetEntryConfig.FormatValue(entry.Id, entry.Value))
        end
    end
    if #parts == 0 then
        return ""
    end
    return table.concat(parts, "，")
end

--- 是否触发全服播报（神话品质）；实际广播由外层接，本轮不实现
--- @param result table
--- @return boolean
function PetEntryUI.NeedServerBroadcast(result)
    if type(result) ~= "table" then
        return false
    end
    local maxQuality = tonumber(result.MaxQuality) or 0
    return maxQuality >= PetEntryConfig.QUALITY_SP
end

-- ==================== 控件清单（本轮不建，供蓝图阶段照表施工） ====================
-- 坐标全部以 Panel_Entry 左上角为 (0,0)，设计分辨率 1920×1080。
-- Panel_Entry 建议尺寸 1820×560，挂在 PlayerAttributeDetailUI 的 CanvasPanel_1（1920×1080 设计区）。
-- 字号为 UMG 字体 Font_FZ_Medium 的 Size 值（若网页稿给的是 px，蓝图字号 = px × 0.77）。
PetEntryUI.PANEL_SPEC = {
    PanelName = "Panel_Entry",
    Size = { Width = 1820, Height = 560 },
    Static = {
        { Name = "Img_EntryBg",       Type = "Image",     X = 0,    Y = 0,   W = 1820, H = 560, FontSize = 0,  Note = "面板底图（网页稿给图）" },
        { Name = "Txt_EntryTitle",    Type = "TextBlock", X = 32,   Y = 16,  W = 300,  H = 42,  FontSize = 30, Text = "宠物词条" },
        { Name = "Txt_EntryPower",    Type = "TextBlock", X = 1420, Y = 20,  W = 300,  H = 36,  FontSize = 22, Text = "词条战力 0", Note = "右对齐" },
        { Name = "Txt_EntryPity",     Type = "TextBlock", X = 340,  Y = 22,  W = 980,  H = 32,  FontSize = 18, Text = "保底：紫+ 0/20　橙+ 0/60　红 0/200　神话石红 0/15" },
        { Name = "Txt_EntryGold",     Type = "TextBlock", X = 32,   Y = 372, W = 300,  H = 34,  FontSize = 20, Text = "金币 0", Note = "显示当前持有金币" },
        { Name = "Txt_CostLabel",     Type = "TextBlock", X = 32,   Y = 414, W = 120,  H = 32,  FontSize = 18, Text = "洗练费用" },
        { Name = "Txt_CostValue",     Type = "TextBlock", X = 150,  Y = 410, W = 300,  H = 40,  FontSize = 26, Text = "0" },
        { Name = "Btn_PolishNormal",  Type = "Button",    X = 620,  Y = 388, W = 300,  H = 84,  FontSize = 0,  Note = "金币洗练" },
        { Name = "Txt_PolishNormalLabel", Type = "TextBlock", X = 0, Y = 12, W = 300, H = 34, FontSize = 24, Text = "洗练", Note = "Btn_PolishNormal 子控件，水平居中" },
        { Name = "Txt_PolishNormalCost",  Type = "TextBlock", X = 0, Y = 46, W = 300, H = 26, FontSize = 18, Text = "50,000", Note = "Btn_PolishNormal 子控件，水平居中" },
        { Name = "Btn_PolishMyth",    Type = "Button",    X = 940,  Y = 388, W = 300,  H = 84,  FontSize = 0,  Note = "神话洗练石洗练" },
        { Name = "Txt_PolishMythLabel", Type = "TextBlock", X = 0, Y = 12, W = 300, H = 34, FontSize = 24, Text = "神话洗练", Note = "Btn_PolishMyth 子控件，水平居中" },
        { Name = "Txt_PolishMythCost",    Type = "TextBlock", X = 0, Y = 46, W = 300, H = 26, FontSize = 18, Text = "神话石 ×1", Note = "Btn_PolishMyth 子控件，水平居中" },
        { Name = "Img_MythStoneIcon", Type = "Image",     X = 1264, Y = 402, W = 28,   H = 28,  FontSize = 0,  Note = "神话洗练石图标" },
        { Name = "Txt_MythStoneCount", Type = "TextBlock", X = 1296, Y = 402, W = 120, H = 28,  FontSize = 18, Text = "×0" },
        { Name = "Img_SoulLockIcon",  Type = "Image",     X = 32,   Y = 470, W = 28,   H = 28,  FontSize = 0,  Note = "定魂锁图标" },
        { Name = "Txt_SoulLockCount", Type = "TextBlock", X = 64,   Y = 470, W = 120,  H = 28,  FontSize = 18, Text = "×0" },
        { Name = "Txt_LockHint",      Type = "TextBlock", X = 32,   Y = 506, W = 620,  H = 30,  FontSize = 16, Text = "未锁定：金币 ×1，不消耗定魂锁" },
        { Name = "Txt_EntryEmpty",    Type = "TextBlock", X = 0,    Y = 200, W = 1820, H = 40,  FontSize = 22, Text = "该宠物还没有词条，先洗练一次", Note = "无任何词条时显示，默认 Collapsed" },
    },
    -- 4 张槽位卡：每张宽 420、间距 20，起点 X=40，Y=84
    SlotCard = {
        Size = { Width = 420, Height = 270 },
        OriginX = 40,
        OriginY = 84,
        GapX = 20,
        Controls = {
            { NameSuffix = "Frame",      Type = "Image",     X = 0,   Y = 0,   W = 420, H = 270, FontSize = 0,  Note = "品质描边框：紫光框/橙金流光/红焰由网页稿给图" },
            { NameSuffix = "Bg",         Type = "Image",     X = 8,   Y = 8,   W = 404, H = 254, FontSize = 0,  Note = "卡面底图" },
            { NameSuffix = "Icon",       Type = "Image",     X = 20,  Y = 20,  W = 64,  H = 64,  FontSize = 0,  Note = "词条图标（8 类各一张）" },
            { NameSuffix = "Name",       Type = "TextBlock", X = 96,  Y = 22,  W = 220, H = 36,  FontSize = 22, Text = "招财进宝" },
            { NameSuffix = "Quality",    Type = "TextBlock", X = 96,  Y = 62,  W = 140, H = 28,  FontSize = 18, Text = "稀有" },
            { NameSuffix = "Value",      Type = "TextBlock", X = 20,  Y = 100, W = 380, H = 44,  FontSize = 28, Text = "+18.4%" },
            { NameSuffix = "Desc",       Type = "TextBlock", X = 20,  Y = 148, W = 380, H = 28,  FontSize = 16, Text = "本宠打工金币加成" },
            { NameSuffix = "Power",      Type = "TextBlock", X = 20,  Y = 180, W = 200, H = 26,  FontSize = 16, Text = "战力 800" },
            { NameSuffix = "LockBtn",    Type = "Button",    X = 20,  Y = 224, W = 140, H = 44,  FontSize = 0,  Note = "锁定切换（只对已洗出的槽有效）" },
            { NameSuffix = "LockLabel",  Type = "TextBlock", X = 0,   Y = 8,   W = 140, H = 28,  FontSize = 18, Text = "锁定", Note = "LockBtn 子控件，水平居中" },
            { NameSuffix = "LockIcon",   Type = "Image",     X = 172, Y = 228, W = 24,  H = 24,  FontSize = 0,  Note = "已锁定标记，默认 Collapsed" },
            { NameSuffix = "Placeholder",Type = "TextBlock", X = 0,   Y = 120, W = 420, H = 36,  FontSize = 22, Text = "第 1 转解锁", Note = "未解锁/未洗练提示，水平居中，默认 Collapsed" },
            { NameSuffix = "LockMask",   Type = "Image",     X = 0,   Y = 0,   W = 420, H = 270, FontSize = 0,  Note = "锁定遮罩，默认 Collapsed" },
        },
    },
}

--- 生成 4 张槽位卡的绝对坐标（供蓝图阶段批量摆放）
--- @return table cards
function PetEntryUI.GenerateSlotCards()
    local spec = PetEntryUI.PANEL_SPEC.SlotCard
    local cards = {}
    for index = 1, PetEntryConfig.SLOT_COUNT do
        local card = {
            Index = index,
            X = spec.OriginX + (index - 1) * (spec.Size.Width + spec.GapX),
            Y = spec.OriginY,
            Width = spec.Size.Width,
            Height = spec.Size.Height,
            Prefix = string.format("Slot%d_", index),
        }
        cards[index] = card
    end
    return cards
end

return PetEntryUI
