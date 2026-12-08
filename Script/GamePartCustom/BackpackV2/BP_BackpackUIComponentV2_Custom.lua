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

---打开背包界面后隐藏容量显示
---生效范围：客户端
---@param Panel UUserWidget @背包主界面控件
function BP_BackpackUIComponentV2_Custom:OnOpenBattleMainPanel(Panel)
    if BP_BackpackUIComponentV2_Custom.SuperClass
        and type(BP_BackpackUIComponentV2_Custom.SuperClass.OnOpenBattleMainPanel) == "function" then
        pcall(function()
            BP_BackpackUIComponentV2_Custom.SuperClass.OnOpenBattleMainPanel(self, Panel)
        end)
    end

    local CapacityWidgetNames = {
        "TextBlock_Content4",
        "TextBlock_Num",
        "TextBlock_Sum",
    }

    for _, WidgetName in ipairs(CapacityWidgetNames) do
        local Widget = UGCWidgetManagerSystem.GetSubWidget(Panel, WidgetName)
        if Widget then
            Widget:SetVisibility(ESlateVisibility.Collapsed)
        end
    end
end

---判断控件对象是否有效（仅查询，不改状态）。
---@param Widget userdata|nil
---@return boolean
local function IsDeletePopupWidgetValid(Widget)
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

---当打开删除/销毁确认弹窗时兜底可见性与挂载状态，防止弹窗创建后不可见导致无法销毁。
---注意：绝不对已有父节点的 Panel 调用 RemoveFromParent，避免触发 Destruct 清除确认/取消按钮回调。
---生效范围：客户端
---@param Panel UUserWidget @销毁确认弹窗控件（UGC_ItemConfirmPopup_Open_UIBP）
function BP_BackpackUIComponentV2_Custom:OnOpenDeletePanel(Panel)
    if BP_BackpackUIComponentV2_Custom.SuperClass
        and type(BP_BackpackUIComponentV2_Custom.SuperClass.OnOpenDeletePanel) == "function" then
        pcall(function()
            BP_BackpackUIComponentV2_Custom.SuperClass.OnOpenDeletePanel(self, Panel)
        end)
    end

    if not IsDeletePopupWidgetValid(Panel) then
        ugcprint("【BP_BackpackUIComponentV2_Custom+OnOpenDeletePanel】警告: Panel 无效或为空，无法展示销毁确认弹窗")
        return
    end

    local parentOk, parentWidget = pcall(function()
        return Panel.GetParent and Panel:GetParent() or nil
    end)
    local hasParent = parentOk and IsDeletePopupWidgetValid(parentWidget)

    local vpOk, inViewport = pcall(function()
        return Panel.IsInViewport and Panel:IsInViewport() == true or false
    end)
    local isInViewport = vpOk and inViewport == true

    local visOk, beforeVis = pcall(function()
        return Panel.GetVisibility and Panel:GetVisibility() or nil
    end)

    -- 若内核 AddToSlot 未成功挂载（既无父节点也不在视口），兜底挂载到高层级视口，确保盖在背包主界面上方。
    local fallbackMounted = false
    if not hasParent and not isInViewport then
        local addOk, addErr = pcall(function()
            if Panel.AddToViewport then
                Panel:AddToViewport(1000)
            end
        end)
        fallbackMounted = addOk
        if not addOk then
            ugcprint("【BP_BackpackUIComponentV2_Custom+OnOpenDeletePanel】错误: AddToViewport 兜底失败, Error=" .. tostring(addErr))
        end
    elseif hasParent then
        -- 若已挂载在父容器（如 DeleteItemSlot）下，确保父容器可见且不透明，不调用 RemoveFromParent。
        pcall(function()
            if parentWidget.GetVisibility and parentWidget.SetVisibility then
                local pVis = parentWidget:GetVisibility()
                if pVis == ESlateVisibility.Collapsed or pVis == ESlateVisibility.Hidden then
                    parentWidget:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
                end
            end
            if parentWidget.GetRenderOpacity and parentWidget.SetRenderOpacity then
                local pOpacity = tonumber(parentWidget:GetRenderOpacity())
                if pOpacity and pOpacity <= 0 then
                    parentWidget:SetRenderOpacity(1.0)
                end
            end
        end)
        pcall(function()
            local slot = Panel.Slot
            if slot and slot.SetZOrder then
                slot:SetZOrder(100)
            end
        end)
    end

    -- 恢复弹窗本体与核心交互控件的可见性、透明度与可点击状态（兼容 HidePanel 后复用）。
    pcall(function()
        if Panel.SetVisibility then
            Panel:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
        end
        if Panel.SetRenderOpacity then
            Panel:SetRenderOpacity(1.0)
        end
        if Panel.SetIsEnabled then
            Panel:SetIsEnabled(true)
        end
    end)

    local ContainerNames = { "UGC_Common_UIPopupBG", "CanvasPanel_2", "HorizontalBox_2" }
    for _, WidgetName in ipairs(ContainerNames) do
        pcall(function()
            local sub = Panel[WidgetName]
            if not sub and UGCWidgetManagerSystem and UGCWidgetManagerSystem.GetSubWidget then
                sub = UGCWidgetManagerSystem.GetSubWidget(Panel, WidgetName)
            end
            if IsDeletePopupWidgetValid(sub) then
                if sub.SetVisibility then
                    sub:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
                end
                if sub.SetRenderOpacity then
                    sub:SetRenderOpacity(1.0)
                end
            end
        end)
    end

    local ButtonNames = { "Button_OK", "Button_Cancel" }
    for _, BtnName in ipairs(ButtonNames) do
        pcall(function()
            local btn = Panel[BtnName]
            if not btn and UGCWidgetManagerSystem and UGCWidgetManagerSystem.GetSubWidget then
                btn = UGCWidgetManagerSystem.GetSubWidget(Panel, BtnName)
            end
            if IsDeletePopupWidgetValid(btn) then
                if btn.SetVisibility then
                    btn:SetVisibility(ESlateVisibility.Visible)
                end
                if btn.SetIsEnabled then
                    btn:SetIsEnabled(true)
                end
            end
        end)
    end

    ugcprint(
        "【BP_BackpackUIComponentV2_Custom+OnOpenDeletePanel】完成: hasParent="
            .. tostring(hasParent)
            .. ", isInViewport="
            .. tostring(isInViewport)
            .. ", beforeVis="
            .. tostring(visOk and beforeVis or "err")
            .. ", fallbackMounted="
            .. tostring(fallbackMounted)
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
    local GamePartActor = UGCGamePartSystem.GetGamePartGlobalActor("VirtualItemManager");
    local ItemID = GamePartActor:GetVirtualItemID(DefineID.TypeSpecificID)
    local GiftPackID = self:GetGiftPackID(ItemID)
    GiftPackManager:OpenGiftPack(GiftPackID)
end

return BP_BackpackUIComponentV2_Custom
