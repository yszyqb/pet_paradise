-- PetEntryUI.lua - 宠物词条页（蓝图 PetEntryUI 的绑定脚本）
-- 对应网页稿 entry.html v39，1:1 还原 1920×1080 版式；四态交互：
--   ① 锁定档位高亮（0/1/2/3 条）  ② 行锁定/解锁
--   ③ 宠物格选中 + 中间换图       ④ 洗练确认弹窗
-- 数据：有宠物 Actor 时走 PetEntrySystem（真数据）；没有时用预览数据，便于单看界面。
-- 注意：洗练是服务端行为，真数据模式下通过 EntryPresenter.RequestPolish 走外层注入的 RPC。
---@class PetEntryUI_C:UUserWidget
--Edit Below--
local PetEntryUI = { bInitDoOnce = false }

local PetEntryConfig = require("Script.Common.Utils.PetEntryConfig")
local PetEntrySystem = require("Script.Common.Utils.PetEntrySystem")
local EntryPresenter = require("Script.UI.PetEntry.PetEntryUI")

local VIS_COLLAPSED = 1

local TEXTURE_DIR = "/pet_paradise/Asset/UI/Entry/Textures/"
local TILE_COL_X = { 44, 186 }
local TILE_ROW_Y = { 158, 296, 434, 572, 710, 848 }
local TILE_SIZE = 132
local RING_INSET = 5
local METER_TRACK_WIDTH = 394
local METER_TRACK_HEIGHT = 21
local CHIP_X = { 937.25, 1113.55, 1293.85, 1472.9 }
local CHIP_Y = 746
local PREVIEW_BASE_COST = 120000000

local NAMES = { "小黑", "云喵", "布丁", "啾咪", "奶啾啾", "奶墩", "小马", "棉花咩", "老马", "小咩", "雪兔", "栗鼠" }
local NAME_POOL = { "招财进宝", "天资聪颖", "迅捷神行", "幸运加持", "铜墙铁壁", "嗜血狂击",
    "灵巧闪避", "暴击增幅", "生命涌动", "护盾强化", "财运亨通", "星辉祝福" }
-- 与网页稿一致的三行字段：起始值 / 区间 / 基础战力 / 显示格式
local FIELDS = {
    { start = 724, min = 600, max = 800, power = 1520, hex = "#db790e", format = function(v) return "+" .. tostring(v / 10) .. "%" end },
    { start = 15, min = 10, max = 35, power = 1430, hex = "#4e9457", format = function(v) return "-" .. string.format("%.2f", v / 100) .. "s" end },
    { start = 5, min = 5, max = 20, power = 1380, hex = "#8b57a5", format = function(v) return "+" .. string.format("%.2f", v / 100) .. "x" end },
}
local ROW_VALUE_HEX = { "#8A400C", "#774524", "#774524" }
local CHIP_MULTIPLIER_FALLBACK = { 1, 4, 16, 64 }

local TextureCache = {}

-- ============================ 小工具 ============================

--- 控件取用：蓝图变量优先，退化到 GetWidgetFromName（兼容未勾变量的控件）
local function Widget(self, name)
    local w = self[name]
    if w ~= nil then
        return w
    end
    if self.GetWidgetFromName ~= nil then
        local ok, found = pcall(self.GetWidgetFromName, self, name)
        if ok then
            return found
        end
    end
    return nil
end

local function SetVisible(widget, visible)
    if widget == nil then
        return
    end
    pcall(function()
        widget:SetVisibility(visible and 0 or VIS_COLLAPSED)
    end)
end

local function SetText(widget, text)
    if widget == nil then
        return
    end
    pcall(function()
        widget:SetText(tostring(text or ""))
    end)
end

local function ParseHex(hex)
    local value = tostring(hex or ""):gsub("#", "")
    if #value ~= 6 then
        return 1, 1, 1
    end
    return tonumber(value:sub(1, 2), 16) / 255,
        tonumber(value:sub(3, 4), 16) / 255,
        tonumber(value:sub(5, 6), 16) / 255
end

local function ToLinear(channel)
    if channel <= 0.04045 then
        return channel / 12.92
    end
    return ((channel + 0.055) / 1.055) ^ 2.4
end

--- 文本改色（TextBlock 的 ColorAndOpacity 是 FSlateColor）
local function SetTextColor(widget, hex)
    if widget == nil then
        return
    end
    local r, g, b = ParseHex(hex)
    local color = {
        SpecifiedColor = { R = ToLinear(r), G = ToLinear(g), B = ToLinear(b), A = 1 },
        ColorUseRule = 0,
    }
    pcall(function()
        widget:SetColorAndOpacity(color)
    end)
end

local function LoadTexture(name)
    if TextureCache[name] ~= nil then
        return TextureCache[name]
    end
    local ok, texture = pcall(function()
        return UGCObjectUtility.LoadObject(TEXTURE_DIR .. name .. "." .. name)
    end)
    if ok and texture ~= nil then
        TextureCache[name] = texture
        return texture
    end
    return nil
end

local function SetImageTexture(widget, textureName)
    if widget == nil then
        return
    end
    local texture = LoadTexture(textureName)
    if texture == nil then
        return
    end
    pcall(function()
        widget:SetBrushFromTexture(texture, false)
    end)
end

--- 取 CanvasPanelSlot：两种库名都试一遍，避免宿主版本差异
local function CanvasSlot(widget)
    if widget == nil then
        return nil
    end
    local getter = WidgetLayoutLibrary and WidgetLayoutLibrary.SlotAsCanvasSlot
    if getter == nil and UGCWidgetUtility and type(UGCWidgetUtility.SlotAsCanvasSlot) == "function" then
        getter = function(target)
            return UGCWidgetUtility.SlotAsCanvasSlot(target)
        end
    end
    if getter == nil then
        return nil
    end
    local ok, slot = pcall(getter, widget)
    if ok then
        return slot
    end
    return nil
end

--- 进度条窗口宽度（裁剪窗口 = 灰槽宽度 × 比例）
local function SetMeterRatio(self, canvasName, ratio)
    local canvas = Widget(self, canvasName)
    if canvas == nil then
        return
    end
    local width = math.floor(METER_TRACK_WIDTH * math.max(0, math.min(1, ratio)) + 0.5)
    local slot = CanvasSlot(canvas)
    if slot == nil then
        return
    end
    local ok = pcall(function()
        slot:SetSize({ X = width, Y = METER_TRACK_HEIGHT })
    end)
    if not ok then
        pcall(function()
            slot:SetOffsets({ Left = 0, Top = 0, Right = width, Bottom = METER_TRACK_HEIGHT })
        end)
    end
end

--- 金币格式：≥1 亿按「N.N亿」，否则「N万」（与网页稿一致）
local function FormatCost(value)
    local numberValue = tonumber(value) or 0
    if numberValue >= 1e8 then
        return string.format("%.1f亿", numberValue / 1e8)
    end
    return string.format("%d万", math.floor(numberValue / 1e4 + 0.5))
end

local function LockMultiplier(lockCount)
    local rule = PetEntryConfig.GetLockRule and PetEntryConfig.GetLockRule(lockCount) or nil
    if rule == nil then
        return CHIP_MULTIPLIER_FALLBACK[lockCount + 1] or 1
    end
    return tonumber(rule.GoldMultiplier) or 1
end

local function LockSoulCost(lockCount)
    local rule = PetEntryConfig.GetLockRule and PetEntryConfig.GetLockRule(lockCount) or nil
    if rule == nil then
        return 0
    end
    return tonumber(rule.SoulLockCost) or 0
end

local function TilePosition(index)
    local col = (index - 1) % 2
    local row = math.floor((index - 1) / 2) + 1
    return TILE_COL_X[col + 1], TILE_ROW_Y[row] or 158
end

-- ============================ 预览数据 ============================

--- 与网页稿同公式：pet 0 用起始值，其余按 pet 递增并夹在区间内
local function BuildPreview()
    local pets = {}
    for pet = 0, #NAMES - 1 do
        local rows = {}
        for row = 1, #FIELDS do
            local field = FIELDS[row]
            local value = field.start
            if pet > 0 then
                local step = row == 1 and 11 or 1
                value = math.min(field.min + pet * step, field.max)
            end
            rows[row] = {
                Name = NAME_POOL[(pet * 3 + row - 1) % #NAME_POOL + 1],
                Value = value,
                Power = field.power + (pet * 37 + (row - 1) * pet * 11) % 260,
                Hex = field.hex,
            }
        end
        pets[pet + 1] = {
            Name = NAMES[pet + 1],
            Rows = rows,
            NormalCount = 20 + pet * 3,
            MythCount = pet % (PetEntryConfig.PITY.Myth.RedAt or 15),
        }
    end
    return pets
end

-- ============================ 视图装配 ============================

--- 组装统一的渲染视图（真数据 / 预览两条路）
function PetEntryUI:BuildView()
    local pet = self.Pet
    local view = { Rows = {}, PetIndex = self.PetIndex, LockCount = self.LockCount }
    if pet ~= nil then
        local model = EntryPresenter.BuildViewModel(pet)
        if model == nil then
            pet = nil
        else
            view.PetName = model.PetName or ""
            view.RebornCount = model.RebornCount or 0
            view.SoulOwned = model.Items and model.Items.SoulLock or 0
            for row = 1, #FIELDS do
                local slot = model.Slots and model.Slots[row] or nil
                local entry = slot and slot.HasEntry and slot or nil
                view.Rows[row] = {
                    Name = entry and entry.Name or (slot and slot.Placeholder or ""),
                    Value = entry and entry.ValueText or "",
                    Power = entry and entry.Power or 0,
                    Hex = entry and entry.Hex or FIELDS[row].hex,
                }
            end
            local pity = model.Pity or {}
            local red = pity.Red or {}
            local mythRed = pity.MythRed or {}
            view.NormalCurrent = tonumber(red.Current) or 0
            view.NormalMax = tonumber(red.Threshold) or 0
            view.MythLeft = math.max(0, (tonumber(mythRed.Threshold) or 0) - (tonumber(mythRed.Current) or 0))
            view.MythMax = tonumber(mythRed.Threshold) or 0
            view.PetCount = model.PetCount or self.PetCount
        end
    end
    if pet == nil then
        local preview = self.PreviewPets[self.PetIndex] or self.PreviewPets[1]
        local normalMax = PetEntryConfig.PITY.Normal.RedAt or 200
        local mythMax = PetEntryConfig.PITY.Myth.RedAt or 15
        view.PetName = preview.Name
        view.RebornCount = 8
        view.SoulOwned = 1
        view.PetCount = #self.PreviewPets
        for row = 1, #FIELDS do
            local source = preview.Rows[row]
            view.Rows[row] = {
                Name = source.Name,
                Value = FIELDS[row].format(source.Value),
                Power = source.Power,
                Hex = source.Hex,
            }
        end
        view.NormalCurrent = preview.NormalCount % normalMax
        view.NormalMax = normalMax
        view.MythLeft = mythMax - (preview.MythCount % mythMax)
        view.MythMax = mythMax
    end
    return view, pet
end

--- 单档费用（真数据走 PetEntrySystem，预览按基础价 × 倍率）
function PetEntryUI:CostOf(lockCount)
    if self.Pet ~= nil then
        local ok, cost = pcall(PetEntrySystem.GetPolishCost, self.Pet, lockCount)
        if ok and cost ~= nil then
            return tonumber(cost) or 0
        end
    end
    return PREVIEW_BASE_COST * LockMultiplier(lockCount)
end

-- ============================ 渲染 ============================

function PetEntryUI:Refresh()
    local view = self:BuildView()

    SetText(Widget(self, "Txt_PetName"), view.PetName)
    SetText(Widget(self, "Txt_PetCount"), view.PetCount or 0)
    SetText(Widget(self, "Txt_Reborn"), string.format("转生 %d 次", tonumber(view.RebornCount) or 0))

    local total = 0
    for row = 1, #FIELDS do
        local data = view.Rows[row] or {}
        SetText(Widget(self, "Txt_Name" .. row), data.Name)
        SetText(Widget(self, "Txt_Val" .. row), data.Value)
        SetText(Widget(self, "Txt_Pow" .. row), data.Power or 0)
        SetTextColor(Widget(self, "Txt_Name" .. row), data.Hex or FIELDS[row].hex)
        SetTextColor(Widget(self, "Txt_Val" .. row), ROW_VALUE_HEX[row])
        -- 行锁定黄卡：只认「已锁 + 档位内」的行
        SetVisible(Widget(self, "Img_RowLock" .. row), self.Locked[row] == true)
        total = total + (tonumber(data.Power) or 0)
    end
    SetText(Widget(self, "Txt_TotalPower"), total)

    SetText(Widget(self, "Txt_NormalPity"), string.format("%d / %d", view.NormalCurrent or 0, view.NormalMax or 0))
    SetText(Widget(self, "Txt_MythPity"), string.format("%d 次", view.MythLeft or 0))
    local normalRatio = 0
    if (view.NormalMax or 0) > 0 then
        normalRatio = (view.NormalCurrent or 0) / view.NormalMax
    end
    local mythRatio = 0
    if (view.MythMax or 0) > 0 then
        mythRatio = (view.MythLeft or 0) / view.MythMax
    end
    SetMeterRatio(self, "Canvas_MeterNormal", normalRatio)
    SetMeterRatio(self, "Canvas_MeterMyth", mythRatio)

    -- 档位：黄卡位置 + 文字颜色 + 洗练费用 / 定魂锁
    local chipSel = Widget(self, "Img_ChipSel")
    if self.LockCount >= 0 then
        SetVisible(chipSel, true)
        local index = self.LockCount + 1
        local chipSlot = CanvasSlot(chipSel)
        if chipSlot ~= nil then
            pcall(function()
                chipSlot:SetPosition({ X = CHIP_X[index] - 1.5, Y = CHIP_Y - 1.5 })
            end)
        end
    else
        SetVisible(chipSel, false)
    end
    for index = 1, 4 do
        local lockCount = index - 1
        local active = self.LockCount == lockCount
        SetTextColor(Widget(self, "Txt_ChipL" .. lockCount), active and "#D36007" or "#B5906A")
        SetTextColor(Widget(self, "Txt_ChipM" .. lockCount), active and "#D36007" or "#B5906A")
    end
    local effectiveLock = math.max(self.LockCount, 0)
    SetText(Widget(self, "Txt_Cost"), FormatCost(self:CostOf(effectiveLock)))
    SetText(Widget(self, "Txt_SoulCost"), string.format("×%d", tonumber(view.SoulOwned) or 0))

    -- 宠物格：选中环 + 中间立绘
    local tile = Widget(self, "Img_PetTile")
    local tileIcon = Widget(self, "Img_PetTileIcon")
    if self.PetSelected then
        local x, y = TilePosition(self.PetIndex)
        SetVisible(tile, true)
        SetVisible(tileIcon, true)
        local tileSlot = CanvasSlot(tile)
        if tileSlot ~= nil then
            pcall(function()
                tileSlot:SetPosition({ X = x, Y = y })
            end)
        end
        local iconSlot = CanvasSlot(tileIcon)
        if iconSlot ~= nil then
            pcall(function()
                iconSlot:SetPosition({ X = x + RING_INSET, Y = y + RING_INSET })
                iconSlot:SetSize({ X = TILE_SIZE - RING_INSET * 2, Y = TILE_SIZE - RING_INSET * 2 })
            end)
        end
        SetImageTexture(tileIcon, string.format("T_pet%02d", self.PetIndex))
    else
        SetVisible(tile, false)
        SetVisible(tileIcon, false)
    end
    SetImageTexture(Widget(self, "Img_Hero"), string.format("T_pet%02d", self.PetIndex))
end

-- ============================ 四态交互 ============================

function PetEntryUI:AnyLocked()
    for row = 1, #FIELDS do
        if self.Locked[row] then
            return true
        end
    end
    return false
end

--- ① 选档位：多余的行会被解掉（与网页稿一致：只保留前 N 条已锁）
function PetEntryUI:SelectLockCount(lockCount)
    if self.DialogOpen then
        return
    end
    self.LockCount = lockCount
    local kept = 0
    for row = 1, #FIELDS do
        if self.Locked[row] and kept < lockCount then
            kept = kept + 1
        else
            self.Locked[row] = nil
        end
    end
    self:Refresh()
end

--- ② 行锁定开关
function PetEntryUI:ToggleRow(row)
    if self.DialogOpen then
        return
    end
    if self.LockCount < 0 then
        ugcprint("[PetEntryUI] 请先选择锁定档位")
        return
    end
    if self.Locked[row] then
        self.Locked[row] = nil
        self:Refresh()
        return
    end
    local count = 0
    for r = 1, #FIELDS do
        if self.Locked[r] then
            count = count + 1
        end
    end
    if count >= self.LockCount then
        ugcprint(string.format("[PetEntryUI] 当前档位最多锁 %d 条", self.LockCount))
        return
    end
    self.Locked[row] = true
    self:Refresh()
end

--- ③ 选宠物：换宠时清掉档位与锁定（与网页稿一致）
function PetEntryUI:SelectPet(index)
    if self.DialogOpen then
        return
    end
    if index == self.PetIndex then
        self.PetSelected = true
        self:Refresh()
        return
    end
    self.PetIndex = index
    self.PetSelected = true
    self.LockCount = -1
    self.Locked = {}
    self:Refresh()
end

local function HideDialog(self)
    self.DialogOpen = false
    SetVisible(Widget(self, "Img_Mask"), false)
    SetVisible(Widget(self, "Img_Dialog"), false)
    SetVisible(Widget(self, "Img_BtnCancel"), false)
    SetVisible(Widget(self, "Img_BtnOk"), false)
    SetVisible(Widget(self, "Txt_DlgTitle"), false)
    SetVisible(Widget(self, "Txt_DlgCost"), false)
    SetVisible(Widget(self, "Txt_DlgCancel"), false)
    SetVisible(Widget(self, "Txt_DlgConfirm"), false)
    SetVisible(Widget(self, "Btn_DlgCancel"), false)
    SetVisible(Widget(self, "Btn_DlgConfirm"), false)
end

--- ④ 打开洗练确认弹窗
function PetEntryUI:OpenPolishDialog()
    if self.DialogOpen then
        return
    end
    if self.LockCount < 0 then
        ugcprint("[PetEntryUI] 请先选择锁定档位")
        return
    end
    if not self:AnyLocked() and self.LockCount > 0 then
        ugcprint(string.format("[PetEntryUI] 请先手动锁满 %d 条", self.LockCount))
        return
    end
    local lockedCount = 0
    for row = 1, #FIELDS do
        if self.Locked[row] then
            lockedCount = lockedCount + 1
        end
    end
    if lockedCount < self.LockCount then
        ugcprint(string.format("[PetEntryUI] 请先手动锁满 %d 条", self.LockCount))
        return
    end

    local costText = string.format("金币 %s", FormatCost(self:CostOf(self.LockCount)))
    local soul = LockSoulCost(self.LockCount)
    if soul > 0 then
        costText = costText .. string.format(" · 定魂锁 ×%d", soul)
    end
    SetText(Widget(self, "Txt_DlgCost"), costText)

    self.DialogOpen = true
    SetVisible(Widget(self, "Img_Mask"), true)
    SetVisible(Widget(self, "Img_Dialog"), true)
    SetVisible(Widget(self, "Img_BtnCancel"), true)
    SetVisible(Widget(self, "Img_BtnOk"), true)
    SetVisible(Widget(self, "Txt_DlgTitle"), true)
    SetVisible(Widget(self, "Txt_DlgCost"), true)
    SetVisible(Widget(self, "Txt_DlgCancel"), true)
    SetVisible(Widget(self, "Txt_DlgConfirm"), true)
    SetVisible(Widget(self, "Btn_DlgCancel"), true)
    SetVisible(Widget(self, "Btn_DlgConfirm"), true)
end

--- 预览模式的本地重摇（只动未锁定行，保底 +1；公式与网页稿一致）
function PetEntryUI:RollPreview()
    local preview = self.PreviewPets[self.PetIndex]
    if preview == nil then
        return
    end
    for row = 1, #FIELDS do
        if not self.Locked[row] then
            local field = FIELDS[row]
            local entry = preview.Rows[row]
            local count = field.max - field.min + 1
            local old = entry.Value
            local step = math.floor(math.random() * (count - 1))
            entry.Value = field.min + (old - field.min + 1 + step) % count
            entry.Power = math.max(1, entry.Power + (entry.Value - old))
        end
    end
    preview.NormalCount = preview.NormalCount + 1
    preview.MythCount = preview.MythCount + 1
end

--- 确认洗练
function PetEntryUI:ConfirmPolish()
    if not self.DialogOpen then
        return
    end
    HideDialog(self)
    local lockCount = self.LockCount
    local lockedSlots = {}
    for row = 1, #FIELDS do
        if self.Locked[row] then
            lockedSlots[#lockedSlots + 1] = row
        end
    end

    if self.Pet ~= nil then
        local requested = EntryPresenter.RequestPolish(self.Pet, lockCount, false, function(ok, err)
            if not ok then
                ugcprint("[PetEntryUI] 洗练失败: " .. tostring(err))
            end
            self:Refresh()
        end, lockedSlots)
        if not requested then
            -- 未注入 RPC 时只提示，不改数据
            ugcprint("[PetEntryUI] 洗练需要外层注入 RPC（PetEntryUI.SetPolishHandler）")
        end
        return
    end
    self:RollPreview()
    self:Refresh()
end

-- ============================ 绑定 ============================

local function BindButton(self, name, handler)
    local button = Widget(self, name)
    if button == nil then
        ugcprint("[PetEntryUI] 缺按钮控件: " .. name)
        return
    end
    pcall(function()
        button.OnClicked:Add(handler, self)
    end)
end

function PetEntryUI:Construct()
    self:LuaInit()
end

function PetEntryUI:LuaInit()
    if self.bInitDoOnce then
        return
    end
    self.bInitDoOnce = true

    self.PreviewPets = BuildPreview()
    self.PetIndex = 1
    self.PetSelected = false
    self.LockCount = -1
    self.Locked = {}
    self.DialogOpen = false
    self.Pet = nil
    self.PetCount = #self.PreviewPets

    HideDialog(self)

    for i = 1, #self.PreviewPets do
        local index = i
        BindButton(self, string.format("Btn_Pet%02d", index - 1), function(widget)
            widget:SelectPet(index)
        end)
    end
    for row = 1, #FIELDS do
        local rowIndex = row
        BindButton(self, "Btn_Row" .. (rowIndex - 1), function(widget)
            widget:ToggleRow(rowIndex)
        end)
    end
    for index = 1, 4 do
        local lockCount = index - 1
        BindButton(self, "Btn_Chip" .. lockCount, function(widget)
            widget:SelectLockCount(lockCount)
        end)
    end
    BindButton(self, "Btn_Polish", function(widget)
        widget:OpenPolishDialog()
    end)
    BindButton(self, "Btn_Close", function(widget)
        if widget.DialogOpen then
            return
        end
        UGCWidgetManagerSystem:HideWidget(widget)
        UGCWidgetManagerSystem:DestroyWidget(widget)
    end)
    BindButton(self, "Btn_DlgCancel", function(widget)
        HideDialog(widget)
    end)
    BindButton(self, "Btn_DlgConfirm", function(widget)
        widget:ConfirmPolish()
    end)

    self:Refresh()
end

--- 外部打开时注入宠物 Actor（不传则用预览数据）
--- @param pet userdata|nil
function PetEntryUI:SetPet(pet)
    self.Pet = pet
    self.PetIndex = 1
    self.PetSelected = false
    self.LockCount = -1
    self.Locked = {}
    if self.DialogOpen then
        HideDialog(self)
    end
    self:Refresh()
end

--- 外部设置宠物数量（真数据模式下由调用方给）
function PetEntryUI:SetPetCount(count)
    self.PetCount = tonumber(count) or self.PetCount
    self:Refresh()
end

--- 外部打开入口：照工程惯例（UGCPlayerState:UICreate）创建并加入视口
--- @param pet userdata|nil 不传则用预览数据
--- @return userdata|nil widget
function PetEntryUI.Show(pet)
    local resourcePath = "Asset/UI/Entry/PetEntryUI.PetEntryUI_C"
    local fullPath = UGCGameSystem.GetUGCResourcesFullPath(resourcePath)
    local class = UGCObjectUtility.LoadClass(fullPath)
    if class == nil then
        ugcprint("[PetEntryUI] 无法加载蓝图类: " .. tostring(fullPath))
        return nil
    end
    local widget = UGCWidgetManagerSystem.CreateWidget(class)
    if widget == nil then
        ugcprint("[PetEntryUI] 创建 UI 实例失败")
        return nil
    end
    widget:AddToViewport()
    if widget.SetPet ~= nil then
        widget:SetPet(pet)
    end
    return widget
end

--- 关闭入口
function PetEntryUI.Close(widget)
    if widget == nil then
        return
    end
    pcall(function()
        UGCWidgetManagerSystem:HideWidget(widget)
        UGCWidgetManagerSystem:DestroyWidget(widget)
    end)
end

return PetEntryUI
