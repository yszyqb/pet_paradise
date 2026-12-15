---@class BP_BackpackUIComponentV2_Custom_C:BP_BackpackUIComponentV2_C
--Edit Below--
local BP_BackpackUIComponentV2_Custom = {}
--获取表格ID
function BP_BackpackUIComponentV2_Custom:GetGiftPackID(ItemID)
    local GiftPackData = UGCGameSystem.GetTableData(UGCGameSystem.GetUGCResourcesFullPath(
        'Asset/Data/Table/UGCGiftPack.UGCGiftPack'))
    if GiftPackData then
        for _, Data in pairs(GiftPackData) do
            if Data.ItemID == ItemID then
                return Data.ID
            end
        end
    end
    return 0
end

---开始运行时执行
function BP_BackpackUIComponentV2_Custom:ReceiveBeginPlay()
    BP_BackpackUIComponentV2_Custom.SuperClass.ReceiveBeginPlay(self)
end

---结束运行时执行
function BP_BackpackUIComponentV2_Custom:ReceiveEndPlay()
    BP_BackpackUIComponentV2_Custom.SuperClass.ReceiveEndPlay(self)
end

---默认背包模式OverrideDefaultMode可配置
---生效范围：客户端
---@return number @背包模式 [1-3]
-- function BP_BackpackUIComponentV2_Custom:GetDefaultMode()
-- end

---获取背包入口按钮控件
---生效范围：客户端
---@return UWidget @背包按钮控件
-- function BP_BackpackUIComponentV2_Custom:GetHUDBtn()
-- end

---显示背包入口按钮逻辑
---生效范围：客户端
-- function BP_BackpackUIComponentV2_Custom:ShowHUDBtn()
-- end

---关闭背包界面逻辑
---生效范围：客户端
-- function BP_BackpackUIComponentV2_Custom:CloseBattleMainPanel()
--     BP_BackpackUIComponentV2_Custom.SuperClass.CloseBattleMainPanel(self)
-- end

---判断控件对象是否有效（仅查询，不改状态）。
---@param Widget userdata|nil
---@return boolean
local function IsWidgetObjectValid(Widget)
    if not Widget then
        return false
    end
    if UE and type(UE.IsValid) == "function" then
        local ok, valid = pcall(UE.IsValid, Widget)
        if ok then
            return valid == true
        end
    end
    if UGCObjectUtility and type(UGCObjectUtility.IsObjectValid) == "function" then
        local ok, valid = pcall(UGCObjectUtility.IsObjectValid, Widget)
        if ok then
            return valid == true
        end
    end
    return true
end

---安全获取子控件（只使用非废弃的 UGCWidgetUtility.GetSubWidget 与 GetWidgetFromName，避免触发 deprecated 警告与 LuaExtend_GetProp 异常）。
---@param Panel userdata
---@param WidgetName string
---@return userdata|nil
local function GetSubWidgetSafe(Panel, WidgetName)
    if not IsWidgetObjectValid(Panel) or not WidgetName then
        return nil
    end
    if UGCWidgetUtility and type(UGCWidgetUtility.GetSubWidget) == "function" then
        local ok, sub = pcall(UGCWidgetUtility.GetSubWidget, Panel, WidgetName)
        if ok and IsWidgetObjectValid(sub) then
            return sub
        end
    end
    local okName, subByName = pcall(function()
        if type(Panel.GetWidgetFromName) == "function" then
            return Panel:GetWidgetFromName(WidgetName)
        end
        return nil
    end)
    if okName and IsWidgetObjectValid(subByName) then
        return subByName
    end
    return nil
end

---判断 Slot 是否为 CanvasPanelSlot（先判类名字符串，防止在非 CanvasPanelSlot 上访问 SetZOrder/GetSize 触发 LuaException）。
---@param Slot userdata|nil
---@return boolean
local function IsCanvasPanelSlot(Slot)
    if not Slot then
        return false
    end
    local ok, s = pcall(tostring, Slot)
    return ok and type(s) == "string" and string.find(s, "CanvasPanelSlot", 1, true) ~= nil
end

---构造 FVector2D（仅当全局 Vector2D.New 可用时返回实例）。
---@param x number
---@param y number
---@return userdata|nil
local function MakeVector2D(x, y)
    if Vector2D and type(Vector2D.New) == "function" then
        return Vector2D.New(x, y)
    end
    return nil
end

---格式化向量或尺寸文本，避免直接拼接 nil 报错。
---@param v any
---@return string
local function FormatVec2(v)
    if not v then
        return "nil"
    end
    local ok, txt = pcall(function()
        if v.X ~= nil and v.Y ~= nil then
            return "(" .. tostring(v.X) .. "," .. tostring(v.Y) .. ")"
        elseif v.x ~= nil and v.y ~= nil then
            return "(" .. tostring(v.x) .. "," .. tostring(v.y) .. ")"
        end
        return tostring(v)
    end)
    return ok and txt or "err"
end

local VIS_VISIBLE = 0
local VIS_COLLAPSED = 1
local VIS_HIDDEN = 2
local VIS_HIT_TEST_INVISIBLE = 3
local VIS_SELF_HIT_TEST_INVISIBLE = 4

local VIS_FIELD_BY_NUM = {
    [VIS_VISIBLE] = "Visible",
    [VIS_COLLAPSED] = "Collapsed",
    [VIS_HIDDEN] = "Hidden",
    [VIS_HIT_TEST_INVISIBLE] = "HitTestInvisible",
    [VIS_SELF_HIT_TEST_INVISIBLE] = "SelfHitTestInvisible",
}

---将可见性枚举值（number / userdata / string）解析为标准数字（0~4）。
---@param v any
---@return number|nil
local function ParseVisibilityNumber(v)
    if v == nil then
        return nil
    end
    local num = tonumber(tostring(v))
    if num ~= nil then
        return num
    end
    local s = tostring(v)
    if string.find(s, "SelfHitTestInvisible", 1, true) then
        return VIS_SELF_HIT_TEST_INVISIBLE
    elseif string.find(s, "HitTestInvisible", 1, true) then
        return VIS_HIT_TEST_INVISIBLE
    elseif string.find(s, "Collapsed", 1, true) then
        return VIS_COLLAPSED
    elseif string.find(s, "Hidden", 1, true) then
        return VIS_HIDDEN
    elseif string.find(s, "Visible", 1, true) then
        return VIS_VISIBLE
    end
    return nil
end

---解析目标可见性：优先取 ESlateVisibility 枚举字段，保留数字常量 0~4 兜底。
---@param targetVis any
---@return any targetVal
---@return number|nil targetNum
local function ResolveVisibilityValue(targetVis)
    if targetVis == nil then
        return nil, nil
    end
    local targetNum = ParseVisibilityNumber(targetVis)
    local fieldName = targetNum ~= nil and VIS_FIELD_BY_NUM[targetNum] or nil
    if fieldName and ESlateVisibility and ESlateVisibility[fieldName] ~= nil then
        return ESlateVisibility[fieldName], targetNum
    end
    if targetNum ~= nil then
        return targetNum, targetNum
    end
    return targetVis, nil
end

---安全读取控件当前可见性及数字解析值。
---@param Widget userdata
---@return boolean ok
---@return any rawVis
---@return number|nil visNum
local function ReadWidgetVisibility(Widget)
    local ok, v = pcall(function()
        return Widget:GetVisibility()
    end)
    return ok, v, ok and ParseVisibilityNumber(v) or nil
end

---安全读取控件的强制折叠计数（AdvancedCollapsedCount）。
---@param Widget userdata
---@return boolean ok
---@return number|nil count
local function ReadAdvancedCollapsedCount(Widget)
    local ok, cnt = pcall(function()
        if type(Widget.GetAdvancedCollapsedCount) == "function" then
            return Widget:GetAdvancedCollapsedCount()
        end
        return nil
    end)
    local num = ok and tonumber(cnt) or nil
    return ok and num ~= nil, num
end

---安全读取 UVisibility 与 PCVisibility 字段用于不可见诊断。
---@param Widget userdata
---@return string
local function ReadExtraVisibilityDebug(Widget)
    local uOk, uVis = pcall(function()
        if type(Widget.GetUVisibility) == "function" then
            return Widget:GetUVisibility()
        end
        return nil
    end)
    local pcOk, pcVis = pcall(function()
        if type(Widget.GetPCVisibility) == "function" then
            return Widget:GetPCVisibility()
        end
        return nil
    end)
    return ",uvis=" .. tostring(uOk and uVis or "na") .. ",pcvis=" .. tostring(pcOk and pcVis or "na")
end

---安全清理因 SetWidgetLayout（WidgetType=0）叠加的强制折叠计数（AdvancedCollapsedCount）。
---严禁在 count==0 或 count 未知时调用 SubAdvancedCollapsedCount(1)：该计数为 uint8，0-1 会下溢为 255 导致永久强制折叠。
---@param Widget userdata
---@return boolean afterOk
---@return number|nil afterCnt
---@return string summary
local function ClearAdvancedCollapsedState(Widget)
    local beforeOk, beforeCnt = ReadAdvancedCollapsedCount(Widget)
    local actions = {}

    -- 优先使用无下溢风险的 SetAdvancedCollapsed(false)：实测可将任意正值清零，且在 0 时保持 0
    local setAdvOk = pcall(function()
        if type(Widget.SetAdvancedCollapsed) == "function" then
            Widget:SetAdvancedCollapsed(false)
            table.insert(actions, "setAdvFalse")
        end
    end)
    if not setAdvOk then
        table.insert(actions, "setAdvErr")
    end

    local midOk, midCnt = ReadAdvancedCollapsedCount(Widget)
    if midOk and midCnt and midCnt > 0 then
        if UUGCBlueprintFunctionLibrary and type(UUGCBlueprintFunctionLibrary.SubAdvancedCollapsedCount) == "function" then
            local libOk = pcall(UUGCBlueprintFunctionLibrary.SubAdvancedCollapsedCount, Widget, midCnt)
            table.insert(actions, libOk and ("libSub" .. tostring(midCnt)) or "libSubErr")
        end
        local reOk, reCnt = ReadAdvancedCollapsedCount(Widget)
        if reOk and reCnt and reCnt > 0 then
            local memOk = pcall(function()
                if type(Widget.SubAdvancedCollapsedCount) == "function" then
                    Widget:SubAdvancedCollapsedCount(reCnt)
                end
            end)
            table.insert(actions, memOk and ("memSub" .. tostring(reCnt)) or "memSubErr")
        end
    end

    local afterOk, afterCnt = ReadAdvancedCollapsedCount(Widget)
    if #actions == 0 then
        table.insert(actions, "none")
    end
    return afterOk,
        afterCnt,
        "adv="
            .. tostring(beforeOk and beforeCnt or "na")
            .. "->"
            .. tostring(afterOk and afterCnt or "na")
            .. "("
            .. table.concat(actions, "+")
            .. ")"
end

---确保单个控件解锁强制折叠、恢复可见、不透明且未因缩放为 0 不可见。
---@param Widget userdata
---@param TargetVis any
---@param EnsureEnabled boolean|nil
---@param IsUserWidget boolean|nil
---@return string 诊断摘要
local function RestoreWidgetPresentation(Widget, TargetVis, EnsureEnabled, IsUserWidget)
    local visOk, beforeVis, beforeVisNum = ReadWidgetVisibility(Widget)
    local opOk, beforeOp = pcall(function()
        return tonumber(Widget:GetRenderOpacity())
    end)

    -- 1. 先清理强制折叠计数，否则普通 SetVisibility 会被引擎忽略
    local _, _, advSummary = ClearAdvancedCollapsedState(Widget)

    local targetVal, targetNum = ResolveVisibilityValue(TargetVis)
    local needSetVis = false
    if targetVal ~= nil then
        if targetNum == VIS_VISIBLE then
            needSetVis = true
        elseif targetNum == VIS_SELF_HIT_TEST_INVISIBLE then
            needSetVis = (not visOk) or (beforeVisNum ~= VIS_VISIBLE)
        else
            needSetVis = true
        end
    end

    local afterVisOk, afterVis, afterVisNum = visOk, beforeVis, beforeVisNum
    local visErrs = {}
    if needSetVis then
        local setOk, setErr = pcall(function()
            Widget:SetVisibility(targetVal)
        end)
        if not setOk then
            table.insert(visErrs, "set(" .. tostring(targetVal) .. "):" .. tostring(setErr))
        end
        afterVisOk, afterVis, afterVisNum = ReadWidgetVisibility(Widget)

        -- 回退(a)：若调用失败或仍处于 Collapsed(1)/Hidden(2)，直接传数字枚举重试
        if (not setOk or afterVisNum == VIS_COLLAPSED or afterVisNum == VIS_HIDDEN) and targetNum ~= nil then
            local numOk, numErr = pcall(function()
                Widget:SetVisibility(targetNum)
            end)
            if not numOk then
                table.insert(visErrs, "setNum(" .. tostring(targetNum) .. "):" .. tostring(numErr))
            end
            afterVisOk, afterVis, afterVisNum = ReadWidgetVisibility(Widget)
        end

        -- 回退(b)：仍为 1/2 时尝试绕过 PC UI Style 的本地可见性设置
        if afterVisNum == VIS_COLLAPSED or afterVisNum == VIS_HIDDEN then
            local oldVal = beforeVis or ((ESlateVisibility and ESlateVisibility.Collapsed ~= nil) and ESlateVisibility.Collapsed or VIS_COLLAPSED)
            local localOk, localErr = pcall(function()
                if type(Widget.SetLocalVisibilityWithoutPCUIStyle) == "function" then
                    Widget:SetLocalVisibilityWithoutPCUIStyle(oldVal, targetVal, Widget)
                end
            end)
            if not localOk then
                table.insert(visErrs, "setLocal:" .. tostring(localErr))
            end
            afterVisOk, afterVis, afterVisNum = ReadWidgetVisibility(Widget)
        end

        -- 回退(c)：仍为 1/2 时尝试 UGCWidgetUtility.SetWidgetVisible(Widget, true)
        if afterVisNum == VIS_COLLAPSED or afterVisNum == VIS_HIDDEN then
            if UGCWidgetUtility and type(UGCWidgetUtility.SetWidgetVisible) == "function" then
                local svOk, svErr = pcall(UGCWidgetUtility.SetWidgetVisible, Widget, true)
                if not svOk then
                    table.insert(visErrs, "utilSetVisible:" .. tostring(svErr))
                end
                afterVisOk, afterVis, afterVisNum = ReadWidgetVisibility(Widget)
            end
        end

        -- 回退(d)：仅当调用方标明为 UserWidget 时才尝试 UGCWidgetUtility.ShowWidget
        if (afterVisNum == VIS_COLLAPSED or afterVisNum == VIS_HIDDEN) and IsUserWidget == true then
            if UGCWidgetUtility and type(UGCWidgetUtility.ShowWidget) == "function" then
                local showOk, showErr = pcall(UGCWidgetUtility.ShowWidget, Widget)
                if not showOk then
                    table.insert(visErrs, "utilShow:" .. tostring(showErr))
                end
                afterVisOk, afterVis, afterVisNum = ReadWidgetVisibility(Widget)
            end
        end

        -- 回退(e)：仍为 1/2 时尝试 Visible 枚举与数字 0
        if afterVisNum == VIS_COLLAPSED or afterVisNum == VIS_HIDDEN then
            local visEnum = (ESlateVisibility and ESlateVisibility.Visible ~= nil) and ESlateVisibility.Visible or VIS_VISIBLE
            local vOk, vErr = pcall(function()
                Widget:SetVisibility(visEnum)
            end)
            if not vOk then
                table.insert(visErrs, "setVisEnum:" .. tostring(vErr))
            end
            afterVisOk, afterVis, afterVisNum = ReadWidgetVisibility(Widget)
            if not vOk or afterVisNum == VIS_COLLAPSED or afterVisNum == VIS_HIDDEN then
                local vNumOk, vNumErr = pcall(function()
                    Widget:SetVisibility(VIS_VISIBLE)
                end)
                if not vNumOk then
                    table.insert(visErrs, "setVis0:" .. tostring(vNumErr))
                end
                afterVisOk, afterVis, afterVisNum = ReadWidgetVisibility(Widget)
            end
        end
    end

    pcall(function()
        if not opOk or not beforeOp or beforeOp <= 0 then
            Widget:SetRenderOpacity(1.0)
        end
    end)
    pcall(function()
        local scaleOne = MakeVector2D(1, 1)
        if scaleOne then
            Widget:SetRenderScale(scaleOne)
        end
    end)
    if EnsureEnabled then
        pcall(function()
            Widget:SetIsEnabled(true)
        end)
    end

    local extraDbg = ""
    if afterVisNum == VIS_COLLAPSED or afterVisNum == VIS_HIDDEN then
        extraDbg = ReadExtraVisibilityDebug(Widget)
    end
    local visErrStr = (#visErrs > 0) and table.concat(visErrs, "|") or "ok"
    return "vis="
        .. tostring(visOk and beforeVis or "err")
        .. "->"
        .. tostring(afterVisOk and afterVis or "err")
        .. ","
        .. advSummary
        .. ",op="
        .. tostring(opOk and beforeOp or "err")
        .. ",visErr="
        .. visErrStr
        .. extraDbg
end

---将 CanvasPanelSlot 扩展为全铺锚点与指定 ZOrder，避免因父容器（如 361x210 的 DeleteItemSlot）或 0x0/屏幕外坐标导致不可见。
---@param Widget userdata
---@param TargetZOrder number
---@return string 槽位诊断摘要
local function EnsureFullCanvasSlotLayout(Widget, TargetZOrder)
    if not IsWidgetObjectValid(Widget) then
        return "invalidWidget"
    end
    local slot = nil
    if UGCWidgetUtility and type(UGCWidgetUtility.SlotAsCanvasSlot) == "function" then
        local ok, s = pcall(UGCWidgetUtility.SlotAsCanvasSlot, Widget)
        if ok and s then
            slot = s
        end
    end
    if not slot then
        local ok, s = pcall(function()
            return Widget.Slot
        end)
        if ok and s then
            slot = s
        end
    end
    if not IsCanvasPanelSlot(slot) then
        return "nonCanvas(" .. tostring(slot) .. ")"
    end

    local posOk, oldPos = pcall(function()
        return slot:GetPosition()
    end)
    local sizeOk, oldSize = pcall(function()
        return slot:GetSize()
    end)
    local zOk, oldZ = pcall(function()
        return slot:GetZOrder()
    end)

    local anchoredOk = pcall(function()
        if type(CreateStruct) == "function" and Vector2D and type(Vector2D.New) == "function" then
            local anchors = CreateStruct("Anchors")
            anchors.Minimum = Vector2D.New(0, 0)
            anchors.Maximum = Vector2D.New(1, 1)
            local margin = CreateStruct("Margin")
            margin.Left = 0
            margin.Top = 0
            margin.Right = 0
            margin.Bottom = 0
            slot:SetAutoSize(false)
            slot:SetAnchors(anchors)
            slot:SetOffsets(margin)
            slot:SetAlignment(Vector2D.New(0, 0))
            return true
        end
        return false
    end)

    if not anchoredOk then
        pcall(function()
            local zeroPos = MakeVector2D(0, 0)
            if zeroPos and UGCWidgetUtility and type(UGCWidgetUtility.SetWidgetSlotPosition) == "function" then
                UGCWidgetUtility.SetWidgetSlotPosition(Widget, zeroPos)
            elseif zeroPos then
                slot:SetPosition(zeroPos)
            end
            local vpSize = nil
            if UGCWidgetUtility and type(UGCWidgetUtility.GetViewportSize) == "function" then
                local vpOk, s = pcall(UGCWidgetUtility.GetViewportSize)
                if vpOk and s then
                    vpSize = s
                end
            end
            if not vpSize then
                vpSize = MakeVector2D(1920, 1080)
            end
            if vpSize and UGCWidgetUtility and type(UGCWidgetUtility.SetWidgetSlotSize) == "function" then
                UGCWidgetUtility.SetWidgetSlotSize(Widget, vpSize)
            elseif vpSize then
                slot:SetSize(vpSize)
            end
        end)
    end

    pcall(function()
        slot:SetZOrder(TargetZOrder)
    end)

    return "pos="
        .. (posOk and FormatVec2(oldPos) or "err")
        .. ",size="
        .. (sizeOk and FormatVec2(oldSize) or "err")
        .. ",z="
        .. tostring(zOk and oldZ or "err")
        .. "->"
        .. tostring(TargetZOrder)
        .. ",anchorFull="
        .. tostring(anchoredOk)
end

---打开背包界面后隐藏容量显示，并预处理 DeleteItemSlot 上因 SetWidgetLayout（WidgetType=0）残留的强制折叠计数。
---注意：SuperClass 在 C++ CDO 上无 OnOpenBattleMainPanel 属性，禁止访问 SuperClass.OnOpenBattleMainPanel。
---生效范围：客户端
---@param Panel UUserWidget @背包主界面控件
function BP_BackpackUIComponentV2_Custom:OnOpenBattleMainPanel(Panel)
    if not IsWidgetObjectValid(Panel) then
        return
    end
    self._LastBattleMainPanel = Panel

    -- 提前清理 DeleteItemSlot 的强制折叠残留（切商店布局会误伤 ElemType=0 的 CustomizeCanvasPanel_BP）
    local deleteSlot = GetSubWidgetSafe(Panel, "DeleteItemSlot")
    if deleteSlot then
        local slotState = RestoreWidgetPresentation(deleteSlot, VIS_SELF_HIT_TEST_INVISIBLE, true, false)
        ugcprint("【BP_BackpackUIComponentV2_Custom+OnOpenBattleMainPanel】已预处理DeleteItemSlot: " .. tostring(slotState))
    end

    local CapacityWidgetNames = {
        "TextBlock_Content4",
        "TextBlock_Num",
        "TextBlock_Sum",
    }

    for _, WidgetName in ipairs(CapacityWidgetNames) do
        local Widget = GetSubWidgetSafe(Panel, WidgetName)
        if Widget then
            pcall(function()
                Widget:SetVisibility(ESlateVisibility.Collapsed)
            end)
        end
    end
end

---当打开删除/销毁确认弹窗时兜底完整祖先链、槽位几何与可见性，防止弹窗创建后不可见导致无法销毁。
---注意：
---  1. 绝不对已有父节点的 Panel 调用 RemoveFromParent，避免触发 Destruct 清除确认/取消按钮回调；
---  2. SuperClass 在 C++ CDO 上无 OnOpenDeletePanel 属性，禁止访问 SuperClass.OnOpenDeletePanel。
---生效范围：客户端
---@param Panel UUserWidget @销毁确认弹窗控件（UGC_ItemConfirmPopup_Open_UIBP）
function BP_BackpackUIComponentV2_Custom:OnOpenDeletePanel(Panel)
    if not IsWidgetObjectValid(Panel) then
        ugcprint("【BP_BackpackUIComponentV2_Custom+OnOpenDeletePanel】警告: Panel 无效或为空，无法展示销毁确认弹窗")
        return
    end

    local parentOk, parentWidget = pcall(function()
        return Panel:GetParent()
    end)
    local hasParent = parentOk and IsWidgetObjectValid(parentWidget)
    local parentName = hasParent and tostring(parentWidget) or "nil"

    local vpOk, inViewport = pcall(function()
        return Panel:IsInViewport() == true
    end)
    local isInViewport = vpOk and inViewport == true

    local visOk, beforeVis = pcall(function()
        return Panel:GetVisibility()
    end)

    -- 仅当内核未挂载（既无父节点也不在视口）时才兜底 AddToViewport；已有父节点严禁 RemoveFromParent。
    local fallbackMounted = false
    local ancestorLogs = {}
    local deleteSlotInfo = "none"
    local panelSlotInfo = "viewport"
    local visited = {}

    if not hasParent and not isInViewport then
        local addOk, addErr = pcall(function()
            Panel:AddToViewport(1000)
        end)
        fallbackMounted = addOk
        if not addOk then
            ugcprint("【BP_BackpackUIComponentV2_Custom+OnOpenDeletePanel】错误: AddToViewport 兜底失败, Error=" .. tostring(addErr))
        end
    elseif hasParent then
        -- 沿 GetParent() 遍历完整祖先链（最多 16 层），逐层解锁强制折叠、恢复可见性/透明度/缩放，并扩展 DeleteItemSlot 尺寸。
        local cur = parentWidget
        local depth = 0
        while IsWidgetObjectValid(cur) and depth < 16 do
            local key = tostring(cur)
            if visited[key] then
                break
            end
            visited[key] = true
            depth = depth + 1

            local stateLog = RestoreWidgetPresentation(cur, VIS_SELF_HIT_TEST_INVISIBLE, true, false)
            if string.find(key, "DeleteItemSlot", 1, true) ~= nil then
                deleteSlotInfo = EnsureFullCanvasSlotLayout(cur, 100)
            end
            table.insert(ancestorLogs, "#" .. tostring(depth) .. ":" .. key .. "(" .. stateLog .. ")")

            local nextOk, nextParent = pcall(function()
                return cur:GetParent()
            end)
            cur = nextOk and nextParent or nil
        end

        panelSlotInfo = EnsureFullCanvasSlotLayout(Panel, 1000)
    end

    -- 若缓存的背包主面板存在 DeleteItemSlot 且未出现在上面祖先链中，也一并做清理保护
    if IsWidgetObjectValid(self._LastBattleMainPanel) then
        local cachedDeleteSlot = GetSubWidgetSafe(self._LastBattleMainPanel, "DeleteItemSlot")
        if cachedDeleteSlot and not visited[tostring(cachedDeleteSlot)] then
            local cachedLog = RestoreWidgetPresentation(cachedDeleteSlot, VIS_SELF_HIT_TEST_INVISIBLE, true, false)
            table.insert(ancestorLogs, "#cachedDeleteSlot(" .. cachedLog .. ")")
        end
    end

    -- 恢复弹窗本体、复位渲染偏移与缩放，并显式确保背景遮罩、弹窗容器、文本与按钮全部可见可用。
    local panelStateLog = RestoreWidgetPresentation(Panel, VIS_VISIBLE, true, true)
    pcall(function()
        local zeroTrans = MakeVector2D(0, 0)
        if zeroTrans then
            Panel:SetRenderTranslation(zeroTrans)
        end
    end)

    local ContainerNames = {
        "CanvasPanel_0",
        "UGC_Common_UIPopupBG",
        "CanvasPanel_2",
        "CanvasPanel_1",
        "CanvasPanel_CommonItem",
        "HorizontalBox_2",
        "TextBlock_Title",
        "Text_Content",
        "Text_ok",
        "Text_cancel",
    }
    for _, WidgetName in ipairs(ContainerNames) do
        local sub = GetSubWidgetSafe(Panel, WidgetName)
        if sub then
            RestoreWidgetPresentation(sub, VIS_SELF_HIT_TEST_INVISIBLE, false, false)
        end
    end

    local btnOkInfo = "missing"
    local ButtonNames = { "Button_OK", "Button_Cancel", "Button_CloseUI" }
    for _, BtnName in ipairs(ButtonNames) do
        local btn = GetSubWidgetSafe(Panel, BtnName)
        if btn then
            local btnState = RestoreWidgetPresentation(btn, VIS_VISIBLE, true, false)
            if BtnName == "Button_OK" then
                local enOk, isEn = pcall(function()
                    return btn:GetIsEnabled()
                end)
                btnOkInfo = btnState .. ",enabled=" .. tostring(enOk and isEn or "err")
            end
        end
    end

    local afterPanelVisOk, afterPanelVis = ReadWidgetVisibility(Panel)
    local panelVisLog = tostring(visOk and beforeVis or "err") .. "->" .. tostring(afterPanelVisOk and afterPanelVis or "err")

    ugcprint(
        "【BP_BackpackUIComponentV2_Custom+OnOpenDeletePanel】完成: hasParent="
            .. tostring(hasParent)
            .. ", parentName="
            .. parentName
            .. ", isInViewport="
            .. tostring(isInViewport)
            .. ", panelVis="
            .. panelVisLog
            .. ", panelState=["
            .. panelStateLog
            .. "], btnOk=["
            .. btnOkInfo
            .. "], fallbackMounted="
            .. tostring(fallbackMounted)
            .. ", panelSlot=["
            .. panelSlotInfo
            .. "], deleteSlot=["
            .. deleteSlotInfo
            .. "], ancestors=["
            .. table.concat(ancestorLogs, " -> ")
            .. "]"
    )
end

---禁用锁定格扩容入口
---生效范围：客户端
---@param DataType string @类型 [0:背包数据, 1:仓库数据]
function BP_BackpackUIComponentV2_Custom:OnClickLockBackpackItem(DataType)
end

---是否显示丢弃区域
---生效范围：客户端
---return boolean @是否显示丢弃区域
-- function BP_BackpackUIComponentV2_Custom:IsDiscardAreaVisible()
-- end

---RPC函数声明
---@return string[] @RPC函数列表
-- function BP_BackpackUIComponentV2_Custom:GetAvailableServerRPCs()
--     local rpcList = BP_BackpackUIComponentV2_Custom.SuperClass.GetAvailableServerRPCs(self)
--     table.insert(rpcList, "");

--     return table.unpack(rpcList)
-- end

---默认排序函数, 组件上配置
---生效范围: 客户端
---@param Data1 table @物品数据1
---@param Data2 table @物品数据2
---@return boolean @是否不交换
-- function BP_BackpackUIComponentV2_Custom.CompareQuality(Data1,Data2)
-- end
-- "使用"按钮显隐条件（委托给父类内置的 CheckUseItem）
--- 根据物品自定义类型决定是否显示使用按钮。
--- BUG5 修复：礼包（GiftPackage）的"使用"与"打开礼包"功能重复，且"使用"点击无响应；
--- 礼包统一走 OpenGiftPack（IsGiftButtonVisible 的"打开礼包"按钮），此处返回 false 隐藏"使用"按钮。
---@param DefineID userdata 物品DefineID。
---@param DataType number 背包数据类型。
---@return boolean 是否允许使用。
function BP_BackpackUIComponentV2_Custom:CheckUse(DefineID, DataType)
    local CustomType = UGCItemSystemV2.GetItemCustomizedTypeV2(DefineID.TypeSpecificID) -- 当前物品的自定义类型
    if CustomType == "Fragment" then
        ugcprint("【BP_BackpackUIComponentV2_Custom+CheckUse】分支: 碎片类道具走合成入口，隐藏使用按钮, ItemID=" .. tostring(DefineID.TypeSpecificID) .. ", DataType=" .. tostring(DataType))
        return false
    elseif CustomType == "GiftPackage" then
        ugcprint("【BP_BackpackUIComponentV2_Custom+CheckUse】分支: 礼包走打开礼包入口，隐藏使用按钮, ItemID=" .. tostring(DefineID.TypeSpecificID) .. ", DataType=" .. tostring(DataType))
        return false
    else
        return true
    end
end

function BP_BackpackUIComponentV2_Custom:Fragment(DefineID, DataType)
    local CustomType = UGCItemSystemV2.GetItemCustomizedTypeV2(DefineID.TypeSpecificID)
    if CustomType == "Fragment" then
        return true
    else
        return false
    end
end

---自定义「合成道具」按钮响应（从 InnerBtnFuncList 移至 CustomBtnFuncList，避免挤占官方 1~7 硬编码按钮下标）。
---@param DefineID userdata 物品DefineID
---@param DataType number|string 背包数据类型
function BP_BackpackUIComponentV2_Custom:OnClickFragmentButton(DefineID, DataType)
    if not DefineID then
        ugcprint("【BP_BackpackUIComponentV2_Custom+OnClickFragmentButton】错误: DefineID为空")
        return
    end
    ugcprint("【BP_BackpackUIComponentV2_Custom+OnClickFragmentButton】触发碎片合成, ItemID=" .. tostring(DefineID.TypeSpecificID) .. ", DataType=" .. tostring(DataType))
    return self:UseItem(DefineID, DataType)
end

--礼包按钮显隐
function BP_BackpackUIComponentV2_Custom:IsGiftButtonVisible(DefineID, DataType)
    local CustomType = UGCItemSystemV2.GetItemCustomizedTypeV2(DefineID.TypeSpecificID)
    if CustomType == "GiftPackage" then
        return true
    else
        return false
    end
end

--点击打开礼包按钮操作
function BP_BackpackUIComponentV2_Custom:OnClickGiftButton(DefineID, DataType)
    -- 商城礼包按实体编号开包，避免转成虚拟编号后误走旧礼包表。
    local itemID = DefineID and DefineID.TypeSpecificID
    local prefix = "【BP_BackpackUIComponentV2_Custom+OnClickGiftButton】self=" .. tostring(self) .. " ItemID=" .. tostring(itemID)
    ugcprint(prefix .. " 入口")
    local ok, result = pcall(function()
        for _, physicalID in pairs(require("Script.Common.ShopGiftIDs")) do
            if itemID == physicalID then
                local pc = assert(UGCGameSystem.GetLocalPlayerController(), "缺少本地控制器")
                assert(not pc:HasAuthority(), "HasAuthority=true 开包必须从客户端请求")
                UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_OpenShopGift", itemID)
                return "HasAuthority=false 商城礼包已请求"
            end
        end
        return nil
    end)
    if not ok or result then
        ugcprint(prefix .. (ok and " 出口 " or " 错误退出 error=") .. tostring(result))
        return
    end
    ugcprint(prefix .. " 转交普通礼包入口")
    local GamePartActor = UGCGamePartSystem.GetGamePartGlobalActor("VirtualItemManager");
    local ItemID = GamePartActor:GetVirtualItemID(DefineID.TypeSpecificID)
    local GiftPackID = self:GetGiftPackID(ItemID)
    GiftPackManager:OpenGiftPack(GiftPackID)
end

return BP_BackpackUIComponentV2_Custom
