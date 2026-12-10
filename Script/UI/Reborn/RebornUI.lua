-- RebornUI.lua - 【A 组·转生界面】逻辑
-- 界面按 v5：20 转、当前等级、本次需求、消耗金币/晶石、下次解锁内容、转生按钮
-- 选宠条内嵌（不新建独立选宠界面）
--
-- 控件名与版式见本文件 RebornUI.CONTROLS（与网页稿 reborn_v5.html 的实测坐标一致）。
-- 三转生倍率来自 RebornSystem.GetMultiplier，数值来源唯一是 RebornConfig。
--
-- 功能接入（已打通，不需要再动 CF_KHDRPC / CF_FWDRPC 文件）：
--   RebornSystem.InstallRPC() 会往两个分发表里补键：
--     ServerRPC_Reborn(pet, useKeepTalisman) / ServerRPC_BatchRebirth(pet) / ServerRPC_QueryReborn(pet)
--     ClientRebornResult(pc, pet, code, errText, count, level)
--   客户端请求走 RebornSystem.RequestReborn / RequestBatchRebirth / RequestQuery，
--   结果通过 RebornSystem.AddResultListener 回到本界面（RebornUI.OnRebornResult）。

local RebornSystem = require("Script.Common.Utils.RebornSystem")
local RebornConfig = require("Script.Common.Utils.RebornConfig")

local RebornUI = {}

local LOG_PREFIX = "【RebornUI+"

local okCurrency, CurrencyFormatter = pcall(require, "Script.Common.Utils.CurrencyFormatter")

-- ==================== 控件清单（1920×1080 设计坐标，网页稿定稿后按 1:1 重新对位） ====================
-- Name / Type / X / Y / W / H / FontSize（Image 无 FontSize 记 0）
RebornUI.CONTROLS = {
    { Name = "RebornPanel",        Type = "CanvasPanel",  X = 440,  Y = 150, W = 1040, H = 780, FontSize = 0 },
    { Name = "Txt_Title",          Type = "TextBlock",    X = 500,  Y = 178, W = 480,  H = 56,  FontSize = 40 },
    { Name = "Btn_Close",          Type = "Button",       X = 1400, Y = 170, W = 48,   H = 48,  FontSize = 0 },
    { Name = "Img_PetPortrait",    Type = "Image",        X = 500,  Y = 250, W = 160,  H = 160, FontSize = 0 },
    { Name = "Txt_PetName",        Type = "TextBlock",    X = 680,  Y = 262, W = 300,  H = 44,  FontSize = 30 },
    { Name = "Txt_RebornCount",    Type = "TextBlock",    X = 680,  Y = 314, W = 300,  H = 36,  FontSize = 24 },
    { Name = "Txt_Level",          Type = "TextBlock",    X = 500,  Y = 434, W = 300,  H = 40,  FontSize = 28 },
    { Name = "Txt_RequiredLevel",  Type = "TextBlock",    X = 820,  Y = 434, W = 300,  H = 40,  FontSize = 28 },
    { Name = "Img_LevelBarBg",     Type = "Image",        X = 500,  Y = 486, W = 920,  H = 16,  FontSize = 0 },
    { Name = "Img_LevelBarFill",   Type = "Image",        X = 500,  Y = 486, W = 920,  H = 16,  FontSize = 0 },
    { Name = "Img_GoldIcon",       Type = "Image",        X = 500,  Y = 522, W = 28,   H = 28,  FontSize = 0 },
    { Name = "Txt_GoldCost",       Type = "TextBlock",    X = 536,  Y = 518, W = 340,  H = 36,  FontSize = 24 },
    { Name = "Img_CrystalIcon",    Type = "Image",        X = 500,  Y = 572, W = 28,   H = 28,  FontSize = 0 },
    { Name = "Txt_CrystalCost",    Type = "TextBlock",    X = 536,  Y = 568, W = 340,  H = 36,  FontSize = 24 },
    { Name = "Txt_MultGold",       Type = "TextBlock",    X = 900,  Y = 518, W = 320,  H = 34,  FontSize = 22 },
    { Name = "Txt_MultExp",        Type = "TextBlock",    X = 900,  Y = 558, W = 320,  H = 34,  FontSize = 22 },
    { Name = "Txt_MultCP",         Type = "TextBlock",    X = 900,  Y = 598, W = 320,  H = 34,  FontSize = 22 },
    { Name = "Txt_NextUnlockLabel",Type = "TextBlock",    X = 500,  Y = 652, W = 400,  H = 30,  FontSize = 22 },
    { Name = "Txt_NextUnlock",     Type = "TextBlock",    X = 500,  Y = 686, W = 920,  H = 34,  FontSize = 22 },
    { Name = "Chk_KeepTalisman",   Type = "Image",        X = 500,  Y = 744, W = 36,   H = 36,  FontSize = 0 },
    { Name = "Txt_KeepTalisman",   Type = "TextBlock",    X = 546,  Y = 746, W = 320,  H = 32,  FontSize = 22 },
    { Name = "Btn_Reborn",         Type = "Button",       X = 1080, Y = 730, W = 320,  H = 76,  FontSize = 0 },
    { Name = "Txt_RebornBtn",      Type = "TextBlock",    X = 1080, Y = 742, W = 320,  H = 48,  FontSize = 30 },
    { Name = "Txt_Tips",           Type = "TextBlock",    X = 500,  Y = 826, W = 920,  H = 30,  FontSize = 20 },
}

-- ==================== 格式化 ====================

--- 金币格式化（万/亿/兆…，复用工程统一口径）
--- @param value number 数值
--- @return string
function RebornUI.FormatGold(value)
    if okCurrency and type(CurrencyFormatter) == "table" and type(CurrencyFormatter.FormatGold) == "function" then
        local ok, text = pcall(CurrencyFormatter.FormatGold, value)
        if ok and text ~= nil then
            return text
        end
    end
    return tostring(math.floor(tonumber(value) or 0))
end

--- 倍率格式化：1.2 -> "×1.2"，整数倍保留一位小数（3 -> "×3.0"）
--- @param value number 倍率
--- @return string
function RebornUI.FormatMultiplier(value)
    local n = tonumber(value) or 1
    return string.format("×%.1f", n)
end

--- 转生次数文案：0 -> "未转生"，其余 "第 N 转"
--- @param count number 转生次数
--- @param maxTimes number|nil 上限（缺省 20）
--- @return string
function RebornUI.FormatRebornCount(count, maxTimes)
    local n = math.floor(tonumber(count) or 0)
    local maxValue = math.floor(tonumber(maxTimes) or RebornConfig.MAX_TIMES)
    if n <= 0 then
        return "未转生（0/" .. tostring(maxValue) .. "）"
    end
    return "第 " .. tostring(n) .. " 转（" .. tostring(n) .. "/" .. tostring(maxValue) .. "）"
end

-- ==================== 数据绑定 ====================

--- 生成一次界面视图数据（纯数据，便于自测与控制台打印）
--- @param pet userdata 宠物 Actor
--- @return table view
function RebornUI.BuildView(pet)
    local state = RebornSystem.GetState(pet)
    local level = state.Level
    local requiredLevel = state.RequiredLevel
    local percent = 0
    if requiredLevel > 0 then
        percent = level / requiredLevel
        if percent > 1 then
            percent = 1
        elseif percent < 0 then
            percent = 0
        end
    end

    local tips = ""
    if state.IsMax then
        tips = "已达 20 转上限"
    elseif not state.CanReborn then
        tips = state.ErrorText
    end

    return {
        Pet = pet,
        Count = state.Count,
        Level = level,
        RequiredLevel = requiredLevel,
        ProgressPercent = percent,
        GoldCost = state.RequiredGold,
        CrystalCost = state.RequiredCrystal,
        CanReborn = state.CanReborn,
        IsMax = state.IsMax,
        Error = state.Error,
        ErrorText = state.ErrorText,
        NextUnlock = state.NextUnlock,
        GoldMultiplier = state.GoldMultiplier,
        ExpMultiplier = state.ExpMultiplier,
        CPMultiplier = state.CPMultiplier,
        -- 直接可 SetText 的文本
        Text = {
            Title = "宠物转生",
            RebornCount = RebornUI.FormatRebornCount(state.Count, state.MaxTimes),
            Level = "Lv." .. tostring(level),
            RequiredLevel = "本次需求 Lv." .. tostring(requiredLevel),
            GoldCost = "消耗金币 " .. RebornUI.FormatGold(state.RequiredGold),
            CrystalCost = "转生晶石 ×" .. tostring(state.RequiredCrystal),
            MultGold = "金币 " .. RebornUI.FormatMultiplier(state.GoldMultiplier),
            MultExp = "经验 " .. RebornUI.FormatMultiplier(state.ExpMultiplier),
            MultCP = "战力 " .. RebornUI.FormatMultiplier(state.CPMultiplier),
            NextUnlockLabel = "下一转解锁",
            NextUnlock = state.NextUnlock,
            KeepTalisman = "使用转生保级符（保留 " .. tostring(math.floor(RebornConfig.KEEP_LEVEL_RATIO * 100)) .. "% 需求等级）",
            RebornBtn = state.IsMax and "已满 20 转" or "转 生",
            Tips = tips,
        },
    }
end

--- 取控件（优先蓝图绑定变量，退化 GetWidgetFromName）
--- @param widget userdata 界面 Widget
--- @param name string 控件名
--- @return userdata|nil
local function FindWidget(widget, name)
    if widget == nil or name == nil then
        return nil
    end
    local bound = nil
    local okIndex = pcall(function()
        bound = widget[name]
    end)
    if okIndex and bound ~= nil then
        return bound
    end
    local okGet, found = pcall(function()
        return widget:GetWidgetFromName(name)
    end)
    if okGet then
        return found
    end
    return nil
end

--- 给控件设文本（控件缺失或类型不对时静默跳过）
--- @param widget userdata 界面 Widget
--- @param name string 控件名
--- @param text string 文本
--- @return boolean
local function SetTextByName(widget, name, text)
    local target = FindWidget(widget, name)
    if target == nil then
        return false
    end
    local ok = pcall(function()
        target:SetText(text)
    end)
    return ok and true or false
end

--- 把视图数据写进界面控件
--- @param widget userdata 界面 Widget
--- @param view table RebornUI.BuildView 的返回
--- @return number 成功写入的控件数
function RebornUI.ApplyView(widget, view)
    if widget == nil or type(view) ~= "table" then
        return 0
    end
    local texts = view.Text or {}
    local applied = 0
    local mapping = {
        { "Txt_Title", "Title" },
        { "Txt_RebornCount", "RebornCount" },
        { "Txt_Level", "Level" },
        { "Txt_RequiredLevel", "RequiredLevel" },
        { "Txt_GoldCost", "GoldCost" },
        { "Txt_CrystalCost", "CrystalCost" },
        { "Txt_MultGold", "MultGold" },
        { "Txt_MultExp", "MultExp" },
        { "Txt_MultCP", "MultCP" },
        { "Txt_NextUnlockLabel", "NextUnlockLabel" },
        { "Txt_NextUnlock", "NextUnlock" },
        { "Txt_KeepTalisman", "KeepTalisman" },
        { "Txt_RebornBtn", "RebornBtn" },
        { "Txt_Tips", "Tips" },
    }
    for _, item in ipairs(mapping) do
        local value = texts[item[2]]
        if value ~= nil and SetTextByName(widget, item[1], value) then
            applied = applied + 1
        end
    end
    return applied
end

--- 刷新界面（打开页签、转生成功回调、属性变化时调用）
--- @param widget userdata 界面 Widget
--- @param pet userdata|nil 宠物 Actor（缺省用上次打开的宠物）
--- @return table|nil view
function RebornUI.Refresh(widget, pet)
    local targetPet = pet
    if targetPet == nil and widget ~= nil then
        targetPet = widget.RebornPet
    end
    if widget ~= nil then
        widget.RebornPet = targetPet
    end
    if targetPet == nil then
        ugcprint(LOG_PREFIX .. "Refresh】警告: 宠物为空，跳过刷新")
        return nil
    end
    local view = RebornUI.BuildView(targetPet)
    RebornUI.ApplyView(widget, view)
    return view
end

--- 界面打开入口（选择宠物后调用）：绑定宠物 + 订阅结果 + 向服务端同步一次转生次数
--- @param widget userdata 界面 Widget
--- @param pet userdata 宠物 Actor
--- @return table view
function RebornUI.Open(widget, pet)
    local view = RebornUI.Refresh(widget, pet)
    RebornUI.BindResultEvent(widget)
    local pc = RebornUI.GetLocalPC()
    if pc ~= nil and pet ~= nil then
        -- 客户端拿不到服务端内存里的转生次数，打开界面时同步一次（服务端权威值回写 PetPersist 缓存）
        RebornSystem.RequestQuery(pc, pet)
    end
    return view
end

--- 界面关闭/销毁入口：解绑事件，避免监听泄漏
--- @param widget userdata 界面 Widget
function RebornUI.Close(widget)
    RebornUI.UnbindResultEvent(widget)
    if widget ~= nil then
        widget.RebornPet = nil
    end
end

-- ==================== 事件接入（转生结果 / 状态同步） ====================

--- 订阅转生结果（幂等）
--- @param widget userdata 界面 Widget
function RebornUI.BindResultEvent(widget)
    if widget == nil or widget.RebornEventBound == true then
        return
    end
    RebornSystem.AddResultListener(RebornUI.OnRebornResult, widget)
    widget.RebornEventBound = true
end

--- 退订转生结果
--- @param widget userdata 界面 Widget
function RebornUI.UnbindResultEvent(widget)
    if widget == nil or widget.RebornEventBound ~= true then
        return
    end
    RebornSystem.RemoveResultListener(RebornUI.OnRebornResult, widget)
    widget.RebornEventBound = false
end

--- 转生结果回调（RebornSystem 以 widget 作为 owner 传入）
--- @param widget userdata 界面 Widget
--- @param pet userdata|nil 宠物 Actor
--- @param code number 结果码（RebornSystem.RESULT_*）
--- @param errText string 失败文案
--- @param count number 服务端权威转生次数
--- @param level number 服务端权威等级
function RebornUI.OnRebornResult(widget, pet, code, errText, count, level)
    local current = widget ~= nil and widget.RebornPet or nil
    if current == nil or (pet ~= nil and pet ~= current) then
        return -- 不是本界面正在看的宠物，忽略
    end
    -- 服务端权威值已由 RebornSystem.ClientRebornResult 写进 PetPersist 缓存，这里直接重算显示
    RebornUI.Refresh(widget, current)
    ugcprint(LOG_PREFIX .. "OnRebornResult】刷新界面: Code=" .. tostring(code)
        .. ", Count=" .. tostring(count) .. ", Level=" .. tostring(level) .. ", Err=" .. tostring(errText))
end

-- ==================== 交互 ====================

--- 取本地玩家控制器（失败返回 nil）
--- @return userdata|nil
function RebornUI.GetLocalPC()
    if UGCGameSystem == nil or UGCGameSystem.GetLocalPlayerController == nil then
        return nil
    end
    local ok, pc = pcall(UGCGameSystem.GetLocalPlayerController)
    if ok then
        return pc
    end
    return nil
end

--- 点击转生按钮：向服务端发起请求（客户端不做任何扣费/写属性）
--- @param widget userdata 界面 Widget
--- @param useKeepTalisman boolean|nil 是否勾选保级符（缺省读 widget.UseKeepLevelTalisman）
--- @return boolean 是否已发出请求
function RebornUI.OnClickReborn(widget, useKeepTalisman)
    local pet = widget ~= nil and widget.RebornPet or nil
    if pet == nil then
        ugcprint(LOG_PREFIX .. "OnClickReborn】警告: 未绑定宠物，忽略点击")
        return false
    end
    local keep = useKeepTalisman
    if keep == nil then
        keep = widget.UseKeepLevelTalisman == true
    end
    local pc = RebornUI.GetLocalPC()
    if pc == nil then
        ugcprint(LOG_PREFIX .. "OnClickReborn】错误: 取不到本地控制器，放弃请求")
        return false
    end
    local sent = RebornSystem.RequestReborn(pc, pet, keep)
    ugcprint(LOG_PREFIX .. "OnClickReborn】数据: 已向服务端发起转生请求, RPC=" .. RebornSystem.SERVER_RPC_REBORN
        .. ", UseKeepTalisman=" .. tostring(keep) .. ", Sent=" .. tostring(sent))
    return sent
end

--- 点击一键跃迁（仅 10 万级老宠入口使用）
--- @param widget userdata 界面 Widget
--- @return boolean 是否已发出请求
function RebornUI.OnClickBatchRebirth(widget)
    local pet = widget ~= nil and widget.RebornPet or nil
    if pet == nil then
        ugcprint(LOG_PREFIX .. "OnClickBatchRebirth】警告: 未绑定宠物，忽略点击")
        return false
    end
    local pc = RebornUI.GetLocalPC()
    if pc == nil then
        ugcprint(LOG_PREFIX .. "OnClickBatchRebirth】错误: 取不到本地控制器，放弃请求")
        return false
    end
    local sent = RebornSystem.RequestBatchRebirth(pc, pet)
    ugcprint(LOG_PREFIX .. "OnClickBatchRebirth】数据: 已向服务端发起一键跃迁请求, RPC=" .. RebornSystem.SERVER_RPC_BATCH
        .. ", Sent=" .. tostring(sent))
    return sent
end

--- 切换勾选保级符（勾选框点击回调）
--- @param widget userdata 界面 Widget
--- @param checked boolean|nil 目标状态（缺省取反）
--- @return boolean 切换后的状态
function RebornUI.OnToggleKeepTalisman(widget, checked)
    if widget == nil then
        return false
    end
    local nextState = checked
    if nextState == nil then
        nextState = not (widget.UseKeepLevelTalisman == true)
    end
    widget.UseKeepLevelTalisman = nextState == true
    local box = FindWidget(widget, "Chk_KeepTalisman")
    if box ~= nil and type(box.SetColorAndOpacity) == "function" then
        -- 仅在控件是 Image 时画勾选态（真勾选表现留给蓝图，这里只保证状态不丢）
        pcall(function()
            if widget.UseKeepLevelTalisman then
                box:SetColorAndOpacity(1, 1, 1, 1)
            else
                box:SetColorAndOpacity(1, 1, 1, 0.35)
            end
        end)
    end
    return widget.UseKeepLevelTalisman
end

return RebornUI
