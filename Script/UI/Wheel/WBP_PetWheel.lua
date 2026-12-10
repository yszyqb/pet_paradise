---@class WBP_PetWheel_C:UUserWidget
--Edit Below--
local WBP_PetWheel = { bInitDoOnce = false }

local PetMasterConfig = require("Script.Common.PetMasterConfig")
local PetWheelService = require("Script.Common.PetWheelService")
local CommodityIconHelper = require("Script.Common.Utils.CommodityIconHelper")
local UGCEventSystem = require("Script.Common.Utils.UGCEventSystem")
local UIUtils = require("Script.Common.UI.UIUtils")
local UIMotionKit = require("Script.Common.UI.UIMotionKit")
local CF_FWDRPC = require("Script.Blueprint.CF_FWDRPC")

-- 与现有商店统一的欧式暖金奶油配色
local SLOT_BASE_COLORS = {
    [1] = { R = 0.98, G = 0.86, B = 0.80, A = 0.96 }, -- UR 暖红珊瑚奶油
    [2] = { R = 0.99, G = 0.90, B = 0.74, A = 0.96 }, -- SSR 暖金奶油
    [3] = { R = 0.97, G = 0.93, B = 0.84, A = 0.95 },
    [4] = { R = 0.97, G = 0.93, B = 0.84, A = 0.95 },
    [5] = { R = 0.97, G = 0.93, B = 0.84, A = 0.95 },
    [6] = { R = 0.97, G = 0.93, B = 0.84, A = 0.95 },
    [7] = { R = 0.97, G = 0.93, B = 0.84, A = 0.95 },
    [8] = { R = 0.92, G = 0.95, B = 0.93, A = 0.95 }, -- 8 万能碎片 淡青绿奶油
}
local SLOT_HIGHLIGHT_COLOR = { R = 1.00, G = 0.76, B = 0.22, A = 1.00 }
local TAB_COLOR_ACTIVE     = { R = 0.95, G = 0.68, B = 0.16, A = 1.00 }
local TAB_COLOR_INACTIVE   = { R = 0.91, G = 0.82, B = 0.66, A = 0.96 }

local GACHA_ANIM_MAT_REL = "Asset/TuPian/Wheel/MI_PetWheel_GachaAnim.MI_PetWheel_GachaAnim"
local GACHA_ANIM_DURATION_SEC = 1.25 -- 与 MI_PetWheel_GachaAnim (X=4, Y=4, AotoSpeed=0.8) 周期匹配

local function SafeSetText(widget, text)
    if widget and widget.SetText then
        pcall(function() widget:SetText(tostring(text or "")) end)
    end
end

local function SafeSetVisibility(widget, vis)
    if widget and widget.SetVisibility then
        pcall(function() widget:SetVisibility(vis) end)
    end
end

local function SafeSetColor(widget, rgba)
    if widget and widget.SetColorAndOpacity and type(rgba) == "table" then
        pcall(function() widget:SetColorAndOpacity(rgba) end)
    end
end

local function SafeSetBtnBg(btn, rgba)
    if btn and btn.SetBackgroundColor and type(rgba) == "table" then
        pcall(function() btn:SetBackgroundColor(rgba) end)
    end
end

local function GetLocalPC()
    if UGCGameSystem and UGCGameSystem.GetLocalPlayerController then
        local ok, pc = pcall(UGCGameSystem.GetLocalPlayerController)
        if ok then return pc end
    end
    return nil
end

local function ReadTicketCounts(pc)
    if not pc or not UGCBackpackSystemV2 or not UGCBackpackSystemV2.GetItemCountV2 then
        return 0, 0
    end
    local ok1, c1 = pcall(UGCBackpackSystemV2.GetItemCountV2, pc, PetWheelService.ITEM_TICKET_SINGLE)
    local ok2, c2 = pcall(UGCBackpackSystemV2.GetItemCountV2, pc, PetWheelService.ITEM_TICKET_TEN)
    return (ok1 and math.max(0, math.floor(tonumber(c1) or 0)) or 0),
           (ok2 and math.max(0, math.floor(tonumber(c2) or 0)) or 0)
end

--- 预加载抽奖帧序列动画材质（参照 ChongWuChouQu:Construct 加载模式）
function WBP_PetWheel:PreloadGachaAnimMaterial()
    self._gachaAnimMaterial = nil
    if not UGCGameSystem or not UGCGameSystem.GetUGCResourcesFullPath or not UGCObjectUtility or not UGCObjectUtility.LoadObject then
        return
    end
    local ok, mat = pcall(function()
        local fullPath = UGCGameSystem.GetUGCResourcesFullPath(GACHA_ANIM_MAT_REL)
        return UGCObjectUtility.LoadObject(fullPath)
    end)
    if ok and mat then
        self._gachaAnimMaterial = mat
        if self.Image_GachaMachineAnim and self.Image_GachaMachineAnim.SetBrushFromMaterial then
            pcall(function()
                self.Image_GachaMachineAnim:SetBrushFromMaterial(mat)
                self.Image_GachaMachineAnim:SetColorAndOpacity({ R = 1.0, G = 1.0, B = 1.0, A = 1.0 })
            end)
        end
    else
        ugcprint("【WBP_PetWheel+PreloadGachaAnimMaterial】警告: 加载帧动画材质失败，将自动回退跑马灯展示, err=" .. tostring(mat))
    end
end

--- 切换扭蛋机动画展示态：playing=true 隐藏静止机身、显示帧动画材质；false 还原静止机身
function WBP_PetWheel:SetMachineAnimPlaying(playing)
    local showAnim = (playing == true) and (self._gachaAnimMaterial ~= nil)
    if showAnim and self.Image_GachaMachineAnim and self.Image_GachaMachineAnim.SetBrushFromMaterial then
        pcall(function()
            self.Image_GachaMachineAnim:SetBrushFromMaterial(self._gachaAnimMaterial)
            self.Image_GachaMachineAnim:SetColorAndOpacity({ R = 1.0, G = 1.0, B = 1.0, A = 1.0 })
        end)
    end
    SafeSetVisibility(self.Image_GachaMachineIdle, showAnim and ESlateVisibility.Collapsed or ESlateVisibility.SelfHitTestInvisible)
    SafeSetVisibility(self.Image_GachaMachineAnim, showAnim and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed)
end

function WBP_PetWheel:Construct()
    self._skipAnim = false
    self._isSpinning = false
    self._spinBusy = false
    self._currentTab = "pool"
    self._pendingAutoSpin = nil
    self._pendingHatches = {}
    self._animTimer = nil
    self._animFinishTimer = nil

    pcall(function() UIMotionKit.PlayPanelOpen(self, self) end)
    self:LuaInit()
    self:PreloadGachaAnimMaterial()
    self:SetMachineAnimPlaying(false)

    UGCEventSystem:AddListener("Phase2StateSynced", self.OnPhase2Synced, self)
    UGCEventSystem:AddListener("WheelVoucherPurchased", self.OnVoucherPurchased, self)
    UGCEventSystem:AddListener("WheelNeedPurchase", self.OnNeedPurchase, self)
    UGCEventSystem:AddListener("WheelSpinResult", self.OnSpinResultReceived, self)

    self:BuildStaticTexts()
    self:SwitchTab("pool")
    self:RefreshAll()

    local pc = GetLocalPC()
    if pc then
        pcall(function()
            UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_RequestPhase2Sync")
        end)
    end
end

function WBP_PetWheel:LuaInit()
    if self.bInitDoOnce then
        return
    end
    self.bInitDoOnce = true

    if self.Btn_Close and self.Btn_Close.OnClicked then
        self.Btn_Close.OnClicked:Add(self.OnCloseClicked, self)
    end
    if self.Btn_Back and self.Btn_Back.OnClicked then
        self.Btn_Back.OnClicked:Add(self.OnBackClicked, self)
    end
    if self.Btn_SandBar and self.Btn_SandBar.OnClicked then
        self.Btn_SandBar.OnClicked:Add(function() self:SwitchTab("sand") end)
    end
    if self.Btn_TabPool and self.Btn_TabPool.OnClicked then
        self.Btn_TabPool.OnClicked:Add(function() self:SwitchTab("pool") end)
    end
    if self.Btn_TabSandShop and self.Btn_TabSandShop.OnClicked then
        self.Btn_TabSandShop.OnClicked:Add(function() self:SwitchTab("sand") end)
    end
    if self.Btn_TabRules and self.Btn_TabRules.OnClicked then
        self.Btn_TabRules.OnClicked:Add(function() self:SwitchTab("rules") end)
    end
    if self.Btn_CloseResult and self.Btn_CloseResult.OnClicked then
        self.Btn_CloseResult.OnClicked:Add(self.OnCloseResultPopup, self)
    end
    if self.Btn_SkipAnim and self.Btn_SkipAnim.OnClicked then
        self.Btn_SkipAnim.OnClicked:Add(self.OnToggleSkipAnim, self)
    end
    if self.Btn_SpinOne and self.Btn_SpinOne.OnClicked then
        self.Btn_SpinOne.OnClicked:Add(function() self:OnSpinClicked(1) end)
    end
    if self.Btn_SpinTen and self.Btn_SpinTen.OnClicked then
        self.Btn_SpinTen.OnClicked:Add(function() self:OnSpinClicked(10) end)
    end

    for i = 1, 4 do
        local idx = i
        local btn = self["Btn_SandBuy_" .. tostring(idx)]
        if btn and btn.OnClicked then
            btn.OnClicked:Add(function() self:OnSandBuyClicked(idx) end)
        end
    end
end

function WBP_PetWheel:BuildStaticTexts()
    -- 8 格奖池文案按 PetWheelService.WHEEL_SLOTS 与 Phase2CompatConfig 开关动态同步
    for _, slotCfg in ipairs(PetWheelService.WHEEL_SLOTS) do
        local idx = slotCfg.slot
        local subText = ""
        if slotCfg.kind == "pet_pool" then
            subText = (slotCfg.pool == "UR") and "50抽大保底必出" or "10抽小保底必出"
        elseif slotCfg.kind == "universal_shard" then
            subText = "直接进虚拟账本"
        else
            local resolved = PetWheelService.ResolveSlotRewardItems(slotCfg)
            local parts = {}
            for _, r in ipairs(resolved) do
                parts[#parts + 1] = string.format("%s×%d", tostring(r.name), tonumber(r.count) or 1)
            end
            subText = "实发:" .. table.concat(parts, "+")
        end
        SafeSetText(self["SlotTitle_" .. tostring(idx)], string.format("[%d] %s", idx, slotCfg.title))
        SafeSetText(self["SlotProb_" .. tostring(idx)], slotCfg.probText)
        SafeSetText(self["SlotSub_" .. tostring(idx)], subText)
    end

    -- 合规概率公示文书（严格与服务端权重 10000 保持 100% 一致）
    local probLines = {
        "【随机玩法概率公示（S1 宠物抽奖轮盘）】",
        "1. 每抽必得「幸运星砂×10」，并从以下 8 格中按公示权重随机抽取 1 格（总权重 10,000）：",
    }
    for _, slotCfg in ipairs(PetWheelService.WHEEL_SLOTS) do
        probLines[#probLines + 1] = string.format("   • 格%d（%s）：权重 %d / 10,000（%s）",
            slotCfg.slot, slotCfg.title, slotCfg.weight, slotCfg.probText)
    end
    probLines[#probLines + 1] = "2. 池内细分概率（优先未拥有等权，全拥有后全池等权）："
    probLines[#probLines + 1] = "   • UR 池（九天应龙 / 混沌麒麟）：各 50.00%"
    probLines[#probLines + 1] = "   • SSR 池（6 只 S1 新宠）：各 16.67%"
    probLines[#probLines + 1] = "3. 大小保底与跨期继承："
    probLines[#probLines + 1] = "   • 小保底：连续 9 抽未出 SSR/UR，第 10 抽必出 SSR 新宠。"
    probLines[#probLines + 1] = "   • 大保底：连续 49 抽未出 UR，第 50 抽必出 UR 至尊神兽并重置两项保底。"
    probLines[#probLines + 1] = "4. 重复转化：已拥有 SSR 转专属碎片×50 + 星砂×30；UR 转碎片×100 + 星砂×100。"
    SafeSetText(self.Text_ProbContent, table.concat(probLines, "\n"))
end

function WBP_PetWheel:SwitchTab(tabName)
    local t = tostring(tabName or "pool")
    if t ~= "sand" and t ~= "rules" then
        t = "pool"
    end
    self._currentTab = t

    local isPool = (t == "pool")
    local isSand = (t == "sand")
    local isRules = (t == "rules")

    SafeSetVisibility(self.Panel_PoolPage, isPool and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed)
    SafeSetVisibility(self.Panel_SandShopPage, isSand and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed)
    SafeSetVisibility(self.Panel_RulesPage, isRules and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed)

    SafeSetBtnBg(self.Btn_TabPool, isPool and TAB_COLOR_ACTIVE or TAB_COLOR_INACTIVE)
    SafeSetBtnBg(self.Btn_TabSandShop, isSand and TAB_COLOR_ACTIVE or TAB_COLOR_INACTIVE)
    SafeSetBtnBg(self.Btn_TabRules, isRules and TAB_COLOR_ACTIVE or TAB_COLOR_INACTIVE)

    if isPool then
        SafeSetText(self.Text_RightPanelTitle, "S1 宠物奖池")
    elseif isSand then
        SafeSetText(self.Text_RightPanelTitle, "幸运星砂商店")
        self:RefreshSandShop()
    else
        SafeSetText(self.Text_RightPanelTitle, "合规概率公示")
    end
end

function WBP_PetWheel:ResetSlotHighlights(activeSlot)
    for i = 1, 8 do
        local bg = self["SlotBg_" .. tostring(i)]
        local col = (i == activeSlot) and SLOT_HIGHLIGHT_COLOR or SLOT_BASE_COLORS[i]
        SafeSetColor(bg, col)
    end
end

function WBP_PetWheel:RefreshAll()
    local pc = GetLocalPC()
    local singleCnt, tenCnt = ReadTicketCounts(pc)
    SafeSetText(self.Text_VoucherInfo, string.format("单:%d  十:%d", singleCnt, tenCnt))

    local state = pc and pc._Phase2State or nil
    local sync = pc and pc._Phase2SyncSnapshot or nil
    local wp = state and state.WheelPity or {}
    local sw = state and state.SoulWallet or {}

    local ssr = math.min(PetWheelService.SSR_PITY_MAX, math.max(0, math.floor(tonumber(wp.ssr) or 0)))
    local ur = math.min(PetWheelService.UR_PITY_MAX, math.max(0, math.floor(tonumber(wp.ur) or 0)))
    local sand = math.max(0, math.floor(tonumber(sw.LuckyStarSand) or 0))

    SafeSetText(self.Text_SandBalance, tostring(sand))
    SafeSetText(self.Text_SsrPity, string.format("SSR 小保底：%d/10（再抽 %d 次必出）", ssr, 10 - ssr))
    SafeSetText(self.Text_UrPity, string.format("UR 大保底：%d/50（再抽 %d 次必出）", ur, 50 - ur))
    SafeSetText(self.Text_CenterPity, string.format("再抽 %d 必出SSR｜再抽 %d 必出UR", 10 - ssr, 50 - ur))
    if self.Bar_SsrPity and self.Bar_SsrPity.SetPercent then
        pcall(function() self.Bar_SsrPity:SetPercent(ssr / 10.0) end)
    end
    if self.Bar_UrPity and self.Bar_UrPity.SetPercent then
        pcall(function() self.Bar_UrPity:SetPercent(ur / 50.0) end)
    end

    local dailyAvailable = true
    if type(sync) == "table" and sync.dailyDiscountAvailable ~= nil then
        dailyAvailable = sync.dailyDiscountAvailable == true
    elseif state then
        dailyAvailable = PetWheelService.IsDailyDiscountAvailable(state)
    end
    self._dailyAvailable = dailyAvailable

    -- 当无单抽券且每日首抽可用时，左下角显示「首抽 10币」朱红角标
    local showDailyBadge = dailyAvailable and (singleCnt <= 0)
    SafeSetVisibility(self.Image_DailyBadge, showDailyBadge and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed)
    SafeSetVisibility(self.Text_DailyBadge, showDailyBadge and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed)

    if singleCnt >= 1 then
        SafeSetText(self.Text_SpinOne, string.format("单抽\n消耗单抽券×1 (余%d)", singleCnt))
    elseif dailyAvailable then
        SafeSetText(self.Text_SpinOne, "单抽\n10 绿洲币 (每日首抽)")
    else
        SafeSetText(self.Text_SpinOne, "单抽\n30 绿洲币")
    end

    if tenCnt >= 1 then
        SafeSetText(self.Text_SpinTen, string.format("十连\n消耗十连券×1 (余%d)", tenCnt))
    elseif singleCnt >= 10 then
        SafeSetText(self.Text_SpinTen, string.format("十连\n消耗单抽券×10 (余%d)", singleCnt))
    else
        SafeSetText(self.Text_SpinTen, "十连\n270 绿洲币 (9折)")
    end

    SafeSetText(self.Text_SkipAnim, self._skipAnim and "[√] 跳过抽奖动画" or "[ ] 跳过抽奖动画")
    self:RefreshSandShop()
end

function WBP_PetWheel:RefreshSandShop()
    local pc = GetLocalPC()
    local state = pc and pc._Phase2State or nil
    local wp = state and state.WheelPity or {}
    local sw = state and state.SoulWallet or {}
    local sand = math.max(0, math.floor(tonumber(sw.LuckyStarSand) or 0))
    local weeklyCounts = wp.sandWeeklyCounts or {}
    local periodCounts = wp.sandPeriodCounts or {}

    for i, item in ipairs(PetWheelService.SAND_SHOP_ITEMS) do
        local displayDesc = item.desc
        if item.kind == "phase3_item" then
            local resolved = PetMasterConfig.ResolveRewardItems(item.itemId, item.count)
            if #resolved > 0 then
                displayDesc = string.format("%s（实发 %s×%d）", item.desc, resolved[1].name, resolved[1].count)
            end
        end
        SafeSetText(self["SandTitle_" .. tostring(i)], string.format("%s (%d星砂)", item.name, item.costSand))
        SafeSetText(self["SandDesc_" .. tostring(i)], displayDesc)

        local limitText = "限购：不限购"
        local soldOut = false
        if item.limitType == "weekly" then
            local used = tonumber(weeklyCounts[item.id]) or 0
            limitText = string.format("本周限购：%d/%d（周一0点刷新）", used, item.limitCount)
            soldOut = used >= item.limitCount
        elseif item.limitType == "period" then
            local used = tonumber(periodCounts[item.id]) or 0
            limitText = string.format("每期限购：%d/%d", used, item.limitCount)
            soldOut = used >= item.limitCount
        end
        SafeSetText(self["SandLimit_" .. tostring(i)], limitText)

        local btn = self["Btn_SandBuy_" .. tostring(i)]
        local btnTxt = self["SandBtnText_" .. tostring(i)]
        if soldOut then
            SafeSetText(btnTxt, "已达限购")
            SafeSetBtnBg(btn, { R = 0.62, G = 0.56, B = 0.48, A = 0.92 })
        elseif sand < item.costSand then
            SafeSetText(btnTxt, string.format("星砂不足(%d)", item.costSand))
            SafeSetBtnBg(btn, { R = 0.78, G = 0.44, B = 0.36, A = 0.95 })
        else
            SafeSetText(btnTxt, string.format("兑换(%d)", item.costSand))
            SafeSetBtnBg(btn, { R = 0.22, G = 0.60, B = 0.54, A = 1.0 })
        end
    end
end

function WBP_PetWheel:OnPhase2Synced()
    self:RefreshAll()
end

function WBP_PetWheel:OnToggleSkipAnim()
    self._skipAnim = not self._skipAnim
    SafeSetText(self.Text_SkipAnim, self._skipAnim and "[√] 跳过抽奖动画" or "[ ] 跳过抽奖动画")
end

function WBP_PetWheel:TriggerBuyVoucher(productId, drawCountAfter)
    local spec = PetWheelService.VOUCHER_PRODUCTS[productId]
    if not spec then return end
    self._pendingAutoSpin = {
        productId = productId,
        drawCount = drawCountAfter,
    }
    SafeSetText(self.Text_WheelStatus, string.format("正在拉起【%s】(%d 绿洲币)，付款到账后将自动抽奖…", spec.name, spec.price))
    CommodityIconHelper.Buy(productId, spec.icon, spec.desc, 1, "PetWheelVoucher")
end

function WBP_PetWheel:OnSpinClicked(drawCount)
    if self._isSpinning or self._spinBusy then return end
    local pc = GetLocalPC()
    if not pc then return end
    local singleCnt, tenCnt = ReadTicketCounts(pc)

    if drawCount == 1 then
        if singleCnt >= 1 then
            self._spinBusy = true
            SafeSetText(self.Text_WheelStatus, "消耗单抽券 ×1，正在抽取…")
            UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_SpinPetWheel", 1)
            return
        end
        local pid = self._dailyAvailable and PetWheelService.PRODUCT_DAILY_SINGLE or PetWheelService.PRODUCT_SINGLE
        self:TriggerBuyVoucher(pid, 1)
    elseif drawCount == 10 then
        if tenCnt >= 1 or singleCnt >= 10 then
            self._spinBusy = true
            SafeSetText(self.Text_WheelStatus, "消耗抽奖券执行十连抽，正在抽取…")
            UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_SpinPetWheel", 10)
            return
        end
        self:TriggerBuyVoucher(PetWheelService.PRODUCT_TEN, 10)
    end
end

function WBP_PetWheel:OnVoucherPurchased(evt)
    self:RefreshAll()
    if type(evt) ~= "table" or type(self._pendingAutoSpin) ~= "table" then
        return
    end
    if evt.productId ~= self._pendingAutoSpin.productId then
        return
    end
    local drawCount = self._pendingAutoSpin.drawCount
    self._pendingAutoSpin = nil
    if evt.grantStatus == "Granted" then
        local pc = GetLocalPC()
        if pc then
            self._spinBusy = true
            SafeSetText(self.Text_WheelStatus, string.format("购券成功！正在自动发起 %d 连抽…", drawCount))
            UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_SpinPetWheel", drawCount)
        end
    else
        SafeSetText(self.Text_WheelStatus, "购券已入待补发队列，请清理背包后重新打开领取。")
    end
end

function WBP_PetWheel:OnNeedPurchase(evt)
    self._spinBusy = false
    if type(evt) ~= "table" then return end
    self:TriggerBuyVoucher(evt.suggestedProductId, evt.drawCount)
end

function WBP_PetWheel:ClearAnimTimers()
    if self._animTimer then
        pcall(UGCGameSystem.ClearTimer, self, self._animTimer)
        self._animTimer = nil
    end
    if self._animFinishTimer then
        pcall(UGCGameSystem.ClearTimer, self, self._animFinishTimer)
        self._animFinishTimer = nil
    end
end

function WBP_PetWheel:OnSpinResultReceived(payload)
    self._spinBusy = false
    if type(payload) ~= "table" or type(payload.results) ~= "table" or #payload.results == 0 then
        return
    end
    self._lastSpinPayload = payload
    self:RefreshAll()

    local results = payload.results
    local targetSlot = results[#results].slot or 1

    if self._skipAnim then
        self:SetMachineAnimPlaying(false)
        self:ResetSlotHighlights(targetSlot)
        self:ShowResultPopup(payload)
        return
    end

    self._isSpinning = true
    self:ClearAnimTimers()
    self:SetMachineAnimPlaying(true)
    SafeSetText(self.Text_WheelStatus, "扭蛋机抽奖中，好运即将揭晓…")

    -- 右侧 8 格同步轻快跑马灯，与左侧 MI_PetWheel_GachaAnim (1.25s) 协调收束
    local totalTicks = 16
    local tickInterval = GACHA_ANIM_DURATION_SEC / totalTicks
    local step = 0
    self._animTimer = UGCGameSystem.SetTimer(self, function()
        step = step + 1
        local curSlot = (step < totalTicks) and (((step - 1) % 8) + 1) or targetSlot
        self:ResetSlotHighlights(curSlot)
        if step >= totalTicks then
            self:ClearAnimTimers()
            self._animFinishTimer = UGCGameSystem.SetTimer(self, function()
                self._animFinishTimer = nil
                self._isSpinning = false
                self:SetMachineAnimPlaying(false)
                self:ResetSlotHighlights(targetSlot)
                self:ShowResultPopup(payload)
            end, 0.22, false)
        end
    end, tickInterval, true)
end

function WBP_PetWheel:ShowResultPopup(payload)
    local results = payload.results or {}
    local totalSand = 0
    local hatches = {}
    for _, r in ipairs(results) do
        totalSand = totalSand + (tonumber(r.baseSandGain) or 0) + (tonumber(r.bonusSandGain) or 0)
        if r.isNewPet and type(r.hatchInfo) == "table" then
            hatches[#hatches + 1] = r.hatchInfo
        end
    end
    self._pendingHatches = hatches

    local header = string.format("本次 %d 抽收获（幸运星砂×%d%s）",
        #results, totalSand, payload.queuedItemHint and " · 满包入待补发" or "")
    SafeSetText(self.Text_ResultTitle, header)

    for i = 1, 10 do
        local bg = self["ResBg_" .. tostring(i)]
        local txt = self["ResText_" .. tostring(i)]
        local r = results[i]
        if r then
            SafeSetVisibility(bg, ESlateVisibility.SelfHitTestInvisible)
            SafeSetVisibility(txt, ESlateVisibility.SelfHitTestInvisible)
            local color = { R = 0.98, G = 0.94, B = 0.84, A = 0.96 }
            if r.rarity == "UR" then
                color = { R = 0.99, G = 0.82, B = 0.76, A = 0.98 }
            elseif r.rarity == "SSR" then
                color = { R = 1.00, G = 0.89, B = 0.66, A = 0.98 }
            end
            SafeSetColor(bg, color)

            local line = string.format("#%d [格%d] %s", i, r.slot or 0, tostring(r.title or ""))
            if r.triggeredPity == "UR" then
                line = line .. " 【大保底】"
            elseif r.triggeredPity == "SSR" then
                line = line .. " 【小保底】"
            end
            if r.kind == "item" and type(r.grantedItems) == "table" and #r.grantedItems > 0 then
                local parts = {}
                for _, gi in ipairs(r.grantedItems) do
                    local qTag = (gi.status == "Queued" or gi.status == "PartialQueued") and "(待补发)" or ""
                    parts[#parts + 1] = string.format("%s×%d%s", tostring(gi.name), tonumber(gi.count) or 1, qTag)
                end
                line = line .. "\n实发：" .. table.concat(parts, " + ")
            end
            SafeSetText(txt, line)
        else
            SafeSetVisibility(bg, ESlateVisibility.Collapsed)
            SafeSetVisibility(txt, ESlateVisibility.Collapsed)
        end
    end

    SafeSetText(self.Text_WheelStatus, header)
    SafeSetVisibility(self.Panel_ResultPopup, ESlateVisibility.SelfHitTestInvisible)
end

function WBP_PetWheel:OnCloseResultPopup()
    SafeSetVisibility(self.Panel_ResultPopup, ESlateVisibility.Collapsed)
    local pc = GetLocalPC()
    if pc and type(self._pendingHatches) == "table" then
        for _, h in ipairs(self._pendingHatches) do
            CF_FWDRPC.ClientOpenChongWuChouQu(pc, h.modelName, h.petName, false)
        end
    end
    self._pendingHatches = {}
end

function WBP_PetWheel:OnSandBuyClicked(idx)
    local item = PetWheelService.SAND_SHOP_ITEMS[idx]
    local pc = GetLocalPC()
    if not item or not pc then return end
    UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_BuySandShopItem", item.id, 1)
end

function WBP_PetWheel:OnBackClicked()
    if self._currentTab ~= "pool" then
        self:SwitchTab("pool")
        return
    end
    self:OnCloseClicked()
end

function WBP_PetWheel:OnCloseClicked()
    self:ClearAnimTimers()
    self:SetMachineAnimPlaying(false)
    UGCWidgetManagerSystem.HideWidget(self)
    UGCWidgetManagerSystem.DestroyWidget(self)
end

function WBP_PetWheel:Destruct()
    self:ClearAnimTimers()
    UGCEventSystem:RemoveListener("Phase2StateSynced", self.OnPhase2Synced, self)
    UGCEventSystem:RemoveListener("WheelVoucherPurchased", self.OnVoucherPurchased, self)
    UGCEventSystem:RemoveListener("WheelNeedPurchase", self.OnNeedPurchase, self)
    UGCEventSystem:RemoveListener("WheelSpinResult", self.OnSpinResultReceived, self)
    if UIUtils.LoadedUIWidgets and UIUtils.LoadedUIWidgets["WBP_PetWheel"] == self then
        UIUtils.LoadedUIWidgets["WBP_PetWheel"] = nil
    end
    pcall(function() UIMotionKit.Release(self) end)
end

return WBP_PetWheel