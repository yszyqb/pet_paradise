-- ShopUseTipSuppressor.lua
-- 目的：屏蔽「商城购买虚拟物品 → VirtualItemManager 自动转入背包 → 底层触发 UseUGCCommodity」
--      时弹出的误导性官方「使用道具成功 / 道具已使用」提示框（UGC_BuyTips_UIBP），
--      同时绝对放行「购买道具失败 / 绿洲币不足」等错误分支（WidgetSwitcher_State ActiveIndex == 1）。

local ShopUseTipSuppressor = {}

local BUY_TIPS_CLASS_PATH = "/Game/BluePrints/ControlInput/Oasis/UGC_BuyTips_UIBP.UGC_BuyTips_UIBP_C"
local PURCHASE_WINDOW_SECONDS = 10.0 -- 购买成功后允许匹配同 CommodityID 自动转背包的时间窗口（秒）
local SUPPRESS_SWEEP_DELAYS = { 0.03, 0.1, 0.25, 0.5 } -- 异步创建或下一帧显示时的短窗扫描点

--- 判断当前控件或 UObject 是否有效（不修改任何状态）。
--- @param obj userdata|nil
--- @return boolean
local function IsValidObject(obj)
    if obj == nil then
        return false
    end
    if UE and type(UE.IsValid) == "function" then
        local ok, valid = pcall(UE.IsValid, obj)
        if ok then
            return valid == true
        end
    end
    if UGCObjectUtility and type(UGCObjectUtility.IsObjectValid) == "function" then
        local ok, valid = pcall(UGCObjectUtility.IsObjectValid, obj)
        if ok then
            return valid == true
        end
    end
    return true
end

--- 判断控制器是否为当前本机客户端控制器。
--- @param pc userdata|nil UGCPlayerController_C
--- @return boolean
local function IsLocalClientController(pc)
    if not IsValidObject(pc) then
        return false
    end
    local authOk, hasAuth = pcall(function()
        return pc:HasAuthority() == true
    end)
    if authOk and hasAuth then
        return false
    end
    if UGCGameSystem and type(UGCGameSystem.GetLocalPlayerController) == "function" then
        local ok, localPC = pcall(UGCGameSystem.GetLocalPlayerController)
        if ok and IsValidObject(localPC) then
            return localPC == pc
        end
    end
    return authOk and not hasAuth
end

--- 判断事件参数中的 PlayerKey/UID 是否归属于本机控制器（仅在能取到对应标识时校验）。
--- @param pc userdata UGCPlayerController_C
--- @param playerKey any
--- @param uid any
--- @return boolean
local function IsForLocalPlayer(pc, playerKey, uid)
    if UGCGameSystem and type(UGCGameSystem.GetPlayerKeyByPlayerController) == "function" and playerKey ~= nil then
        local ok, selfKey = pcall(UGCGameSystem.GetPlayerKeyByPlayerController, pc)
        if ok and selfKey ~= nil and tonumber(selfKey) ~= nil and tonumber(playerKey) ~= nil then
            if tonumber(selfKey) ~= tonumber(playerKey) then
                return false
            end
        end
    end
    if UGCGameSystem and type(UGCGameSystem.GetUIDByPlayerController) == "function" and uid ~= nil then
        local ok, selfUID = pcall(UGCGameSystem.GetUIDByPlayerController, pc)
        if ok and selfUID ~= nil and tonumber(selfUID) ~= nil and tonumber(uid) ~= nil then
            if tonumber(selfUID) ~= tonumber(uid) then
                return false
            end
        end
    end
    return true
end

--- 判断商业化结果是否成功（兼容 Result=0 与 boolean true 两种引擎/文档签名）。
--- @param result any
--- @return boolean
local function IsSuccessResult(result)
    return result == 0 or result == true
end

--- 判断虚拟物品是否配置了 UGCObjectMapping（会由 VirtualItemManager 自动转入背包并触发 UseUGCCommodity）。
--- @param commodityID number|nil
--- @return boolean
local function IsMappedVirtualItem(commodityID)
    local id = tonumber(commodityID)
    if not id or id <= 0 then
        return false
    end
    if not UGCGamePartSystem or type(UGCGamePartSystem.GetGamePartGlobalActor) ~= "function" then
        return false
    end
    local actorOk, manager = pcall(UGCGamePartSystem.GetGamePartGlobalActor, "VirtualItemManager")
    if not actorOk or not manager or type(manager.GetMappedItemID) ~= "function" then
        return false
    end
    local mapOk, mappedID = pcall(function()
        return manager:GetMappedItemID(id)
    end)
    return mapOk and mappedID ~= nil and tonumber(mappedID) ~= nil and tonumber(mappedID) > 0
end

--- 读取当前时间（秒）。
--- @return number
local function NowSeconds()
    if os and type(os.clock) == "function" then
        return os.clock()
    end
    return 0
end

--- 枚举当前世界中的所有 UGC_BuyTips_UIBP 实例。
--- @return table
local function CollectBuyTipsWidgets()
    if not UGCObjectUtility or type(UGCObjectUtility.LoadClass) ~= "function" then
        return {}
    end
    if not UGCWidgetUtility or type(UGCWidgetUtility.GetAllWidgetsOfClass) ~= "function" then
        return {}
    end
    local clsOk, cls = pcall(UGCObjectUtility.LoadClass, BUY_TIPS_CLASS_PATH)
    if not clsOk or not cls then
        return {}
    end
    local listOk, widgets = pcall(UGCWidgetUtility.GetAllWidgetsOfClass, cls, false)
    if not listOk or type(widgets) ~= "table" then
        return {}
    end
    return widgets
end

--- 取消尚未触发的延迟抑制定时器。
--- @param state table
local function ClearPendingTimers(state)
    if not state or type(state.TimerHandles) ~= "table" then
        return
    end
    for i = #state.TimerHandles, 1, -1 do
        local handle = state.TimerHandles[i]
        state.TimerHandles[i] = nil
        if handle ~= nil then
            if UGCGameSystem and type(UGCGameSystem.ClearTimer) == "function" and IsValidObject(state.PC) then
                pcall(UGCGameSystem.ClearTimer, state.PC, handle)
            elseif KismetSystemLibrary and type(KismetSystemLibrary.K2_ClearAndInvalidateTimerHandle) == "function" and IsValidObject(state.PC) then
                pcall(KismetSystemLibrary.K2_ClearAndInvalidateTimerHandle, state.PC, handle)
            end
        end
    end
end

--- 恢复此前被本模块临时抑制透明度的购买提示控件（用于购买失败分支绝对可见）。
--- @param state table
local function RestoreBuyTipsOpacity(state)
    ClearPendingTimers(state)
    local widgets = CollectBuyTipsWidgets()
    for _, w in ipairs(widgets) do
        if IsValidObject(w) and w._ShopUseTipSuppressed then
            pcall(function()
                if type(w.SetRenderOpacity) == "function" then
                    w:SetRenderOpacity(1.0)
                end
            end)
            w._ShopUseTipSuppressed = nil
        end
    end
end

--- 安全检查文本内容是否明确属于失败提示，避免误隐藏失败弹窗。
--- @param w userdata UGC_BuyTips_UIBP
--- @return string|nil text
--- @return boolean isFailText
local function ReadSuccessText(w)
    local ok, txt = pcall(function()
        if w.TextBlock_succeed and type(w.TextBlock_succeed.GetText) == "function" then
            return tostring(w.TextBlock_succeed:GetText())
        end
        return nil
    end)
    if not ok or not txt then
        return nil, false
    end
    return txt, string.find(txt, "失败", 1, true) ~= nil
end

--- 抑制 UGC_BuyTips_UIBP 的「使用道具成功」状态（仅在 ActiveWidgetIndex == 0 且非失败文本时隐藏）。
--- 绝不调用 RemoveFromParent 或 DestroyWidget，以免破坏官方底层单例状态。
--- @param pc userdata
--- @param commodityID number|nil
--- @param reason string
--- @return number hiddenCount
function ShopUseTipSuppressor.SuppressBuyTipsWidgets(pc, commodityID, reason)
    if not IsLocalClientController(pc) then
        return 0
    end
    local widgets = CollectBuyTipsWidgets()
    local hiddenCount = 0
    local lastText = nil
    local collapsedVal = (ESlateVisibility and ESlateVisibility.Collapsed ~= nil) and ESlateVisibility.Collapsed or 1

    for _, w in ipairs(widgets) do
        if IsValidObject(w) then
            local idxOk, activeIdx = pcall(function()
                if w.WidgetSwitcher_State and type(w.WidgetSwitcher_State.GetActiveWidgetIndex) == "function" then
                    return tonumber(w.WidgetSwitcher_State:GetActiveWidgetIndex())
                end
                return nil
            end)

            if idxOk and activeIdx == 1 then
                -- 失败页（CanvasPanel_2 / "购买道具失败"）必须放行，若曾被压过透明度则立即恢复
                if w._ShopUseTipSuppressed then
                    pcall(function()
                        if type(w.SetRenderOpacity) == "function" then
                            w:SetRenderOpacity(1.0)
                        end
                    end)
                    w._ShopUseTipSuppressed = nil
                end
            elseif (not idxOk) or activeIdx == nil or activeIdx == 0 then
                local txt, isFailText = ReadSuccessText(w)
                if not isFailText then
                    pcall(function()
                        if type(w.SetVisibility) == "function" then
                            w:SetVisibility(collapsedVal)
                        end
                        if type(w.SetRenderOpacity) == "function" then
                            w:SetRenderOpacity(0.0)
                        end
                    end)
                    w._ShopUseTipSuppressed = true
                    hiddenCount = hiddenCount + 1
                    lastText = txt
                end
            end
        end
    end

    if hiddenCount > 0 then
        ugcprint(
            "【ShopUseTipSuppressor+SuppressBuyTipsWidgets】已抑制自动转背包使用提示: CommodityID="
                .. tostring(commodityID)
                .. ", reason="
                .. tostring(reason)
                .. ", hiddenCount="
                .. tostring(hiddenCount)
                .. ", text="
                .. tostring(lastText)
        )
    end
    return hiddenCount
end

--- 记录近期购买结果：只要失败或非自动转包抑制商品，立即恢复单例 UGC_BuyTips_UIBP 透明度，防止后续官方提示永久隐身。
local function HandleBuyResult(state, result, playerKey, commodityID, _count, uid, _productID)
    if not state or state.Unbound then
        return
    end
    local pc = state.PC
    if not IsLocalClientController(pc) or not IsForLocalPlayer(pc, playerKey, uid) then
        return
    end
    ClearPendingTimers(state)
    RestoreBuyTipsOpacity(state)
    if not IsSuccessResult(result) then
        return
    end
    local cid = tonumber(commodityID)
    if cid and cid > 0 and IsMappedVirtualItem(cid) then
        state.RecentPurchased[cid] = NowSeconds()
    end
end

--- 在购买自动转背包触发 UseUGCCommodityResultDelegate 时抑制官方「使用道具成功」弹窗。
local function HandleUseResult(state, result, playerKey, commodityID, _count, uid)
    if not state or state.Unbound then
        return
    end
    local pc = state.PC
    if not IsLocalClientController(pc) or not IsForLocalPlayer(pc, playerKey, uid) then
        return
    end
    if not IsSuccessResult(result) then
        return
    end

    local cid = tonumber(commodityID)
    local now = NowSeconds()
    local boughtAt = cid and state.RecentPurchased[cid] or nil
    local inPurchaseWindow = boughtAt ~= nil and (now - boughtAt) >= 0 and (now - boughtAt) <= PURCHASE_WINDOW_SECONDS
    local isMapped = IsMappedVirtualItem(cid)

    if not inPurchaseWindow and not isMapped then
        return
    end

    local reason = inPurchaseWindow and "PurchaseWindow" or "MappedVirtualItem"
    ShopUseTipSuppressor.SuppressBuyTipsWidgets(pc, cid, reason .. ":immediate")

    ClearPendingTimers(state)
    if KismetSystemLibrary and type(KismetSystemLibrary.K2_SetTimerDelegateForLua) == "function"
        and ObjectExtend and type(ObjectExtend.CreateDelegate) == "function" then
        for _, delaySec in ipairs(SUPPRESS_SWEEP_DELAYS) do
            local timerDelegate = ObjectExtend.CreateDelegate(pc, function()
                if state.Unbound then
                    return
                end
                ShopUseTipSuppressor.SuppressBuyTipsWidgets(pc, cid, reason .. ":delay_" .. tostring(delaySec))
            end)
            local ok, handle = pcall(KismetSystemLibrary.K2_SetTimerDelegateForLua, timerDelegate, pc, delaySec, false)
            if ok and handle ~= nil then
                table.insert(state.TimerHandles, handle)
            end
        end
    end
end

--- 绑定本机客户端的商业化购买/使用回调以抑制自动转背包误提示（幂等）。
--- @param pc userdata UGCPlayerController_C
--- @return boolean bound
function ShopUseTipSuppressor.Bind(pc)
    if not IsLocalClientController(pc) then
        return false
    end
    if pc._ShopUseTipSuppressorState and not pc._ShopUseTipSuppressorState.Unbound then
        return true
    end
    if not UGCCommoditySystem then
        return false
    end

    local state = {
        PC = pc,
        Unbound = false,
        RecentPurchased = {},
        TimerHandles = {},
    }

    state.OnBuyCallback = function(handlerOwner, result, playerKey, commodityID, count, uid, productID)
        HandleBuyResult(handlerOwner, result, playerKey, commodityID, count, uid, productID)
    end
    state.OnUseCallback = function(handlerOwner, result, playerKey, commodityID, count, uid)
        HandleUseResult(handlerOwner, result, playerKey, commodityID, count, uid)
    end

    local boundBuy = false
    local boundUse = false
    if UGCCommoditySystem.BuyUGCCommodityResultDelegate and type(UGCCommoditySystem.BuyUGCCommodityResultDelegate.Add) == "function" then
        local ok = pcall(function()
            UGCCommoditySystem.BuyUGCCommodityResultDelegate:Add(state.OnBuyCallback, state)
        end)
        boundBuy = ok == true
    end
    if UGCCommoditySystem.UseUGCCommodityResultDelegate and type(UGCCommoditySystem.UseUGCCommodityResultDelegate.Add) == "function" then
        local ok = pcall(function()
            UGCCommoditySystem.UseUGCCommodityResultDelegate:Add(state.OnUseCallback, state)
        end)
        boundUse = ok == true
    end

    state.BoundBuy = boundBuy
    state.BoundUse = boundUse
    pc._ShopUseTipSuppressorState = state
    return boundUse
end

--- 在控制器 EndPlay 时解绑商业化监听并清理定时器。
--- @param pc userdata UGCPlayerController_C
function ShopUseTipSuppressor.Unbind(pc)
    if not pc then
        return
    end
    local state = pc._ShopUseTipSuppressorState
    if not state then
        return
    end
    state.Unbound = true
    ClearPendingTimers(state)

    if UGCCommoditySystem then
        if state.BoundBuy and UGCCommoditySystem.BuyUGCCommodityResultDelegate and type(UGCCommoditySystem.BuyUGCCommodityResultDelegate.Remove) == "function" then
            pcall(function()
                UGCCommoditySystem.BuyUGCCommodityResultDelegate:Remove(state.OnBuyCallback, state)
            end)
        end
        if state.BoundUse and UGCCommoditySystem.UseUGCCommodityResultDelegate and type(UGCCommoditySystem.UseUGCCommodityResultDelegate.Remove) == "function" then
            pcall(function()
                UGCCommoditySystem.UseUGCCommodityResultDelegate:Remove(state.OnUseCallback, state)
            end)
        end
    end

    pc._ShopUseTipSuppressorState = nil
end

return ShopUseTipSuppressor
