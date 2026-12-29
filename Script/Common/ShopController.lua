--- 单宿主商城。展示数据不能直接发货，交易只转交既有确认页或官方二次确认。
local Shop = {} -- 宿主回调
local Catalog = require("Script.Common.PetShopCatalog") -- 策划目录
local Events = require("Script.Common.Utils.UGCEventSystem") -- 限购同步
local Layout = require("Script.Common.Utils.WidgetLayoutHelper") -- 主界面布局
local Wheel = require("Script.Common.PetWheelService") -- 已接入轮盘商品
local Capacity = require("Script.Common.Utils.BackpackCapacityHelper") -- 背包前置校验
local Commodity = require("Script.Common.Utils.CommodityIconHelper") -- 官方购买确认
local Motion = require("Script.Common.UI.UIMotionKit") -- 统一商店过渡
local FullScreenHudGuard = require("Script.Common.UI.FullScreenHudGuard") -- 全屏界面原生HUD守卫
local CurrencyFormatter = require("Script.Common.Utils.CurrencyFormatter") -- 金币大额单位格式化
local BuyMax = require("Script.Blueprint.Prefabs.UI.ShanDian.QueRen.QueRen").BuyMax -- 余额与限购复用入口
local visibility = ESlateVisibility -- 可见性枚举
local filters = {"全部货币", "金币", "绿洲币"} -- 当前筛选项
local giftIcons = {0,1,28,29,30,31,40,41,42,43,44,45} -- 礼包详情小图
local coinNames = {"宠物急救包","基础干粮","便捷毛刷","精制罐头","柔顺喷雾","宠物清理卡","低级经验卡"} -- 金币道具
local coinIcons = {8,9,10,11,35,37,12} -- 金币道具图
local eggNames = {"低级随机宠物蛋","中级随机宠物蛋","高级随机宠物蛋"} -- 金币宠物
local paid = { -- 仅复用已核对的 Shop 行与商品映射
    [9000012]={"JCTGK","基础托管卡",13}, [9000013]={"GJTGK","高级托管卡",13},
    [9000014]={"YJTGK","永久托管特权",13}, [9000009]={"QNYYJ","全能营养剂",14},
    [9000011]={"CWJJB","宠物急救包",8}, [9000002]={"DGFBK","打工翻倍卡",15},
    [9000003]={"WMDGK","完美打工卡",39}, [9000007]={"EWSYK","打工收益卡",39},
    [9000050]={"HS","花束",36}, [9000051]={"SDK","扫荡卡",38},
    [9000004]={"JYKX","等级经验卡小",12}, [9000005]={"JYKZ","等级经验卡中",12},
    [9000006]={"JYKD","等级经验卡大",12},
    [9000047]={"QLCWD","小青龙",32,1}, [9000048]={"BHCWD","白虎",33,2},
    [9000049]={"HLCWD","绯月",34,4},
    [9000054]={"WLCWD","啸月狼",49,16},
    [9000055]={"XWCWD","玄武",50,32}, [9000056]={"KFCWD","翠小羽",51,64},
    [9000057]={"SYCWD","潮流鲨",52,128}, [9000058]={"XHCWD","香蕉猴",53,256},
    [9000059]={"HXCWD","巧手浣熊",54,512}, [9000060]={"HBCWD","波波海豹",55,1024},
    [9000061]={"MYCWD","卷角云羊",56,2048}
}
local passes = { -- 会员商品仅使用已上线的两条购买链
    [9000017]={"打工月卡",300,require("Script.Common.MonthCardBenefitConfig")},
    [9000018]={"打工季卡",880,require("Script.Common.SeasonCardBenefitConfig")}
}

--- 记录宿主、客户端端侧和操作结果。
local function log(self, name, value)
    ugcprint("【ShopController+" .. name .. "】self=" .. tostring(self) .. " HasAuthority=客户端UI " .. tostring(value))
end

--- 所有按钮和事件使用同一异常边界，失败时不回退其他支付路径。
local function guard(self, name, fn)
    log(self, name, "入口")
    local ok, result = pcall(fn) -- 捕获依赖失效
    log(self, name, (ok and "出口 " or "错误 error=") .. tostring(result))
    return ok
end

-- 引擎环境中不依赖 assert 返回原值，失败仍由 guard 中止当前操作。
local function checked(value, message)
    if not value then error(message or "商城依赖未就绪") end
    return value
end

local OVERLAY_SLOT_NAME = "UI.UISlot.MainUISlot_Low"
local OVERLAY_SLOT_ZORDER = 10

local function attachOverlaySlot(self)
    local s = self and self._shopState
    if not s or s.addedToSlot then return true end
    local ok, err = pcall(function()
        UGCWidgetManagerSystem.AddToSlot(self, OVERLAY_SLOT_NAME, OVERLAY_SLOT_ZORDER)
    end)
    if ok then
        s.addedToSlot = true
    end
    log(self, "attachOverlaySlot", "slot=" .. OVERLAY_SLOT_NAME .. " z=" .. tostring(OVERLAY_SLOT_ZORDER) .. " ok=" .. tostring(ok) .. " err=" .. tostring(err))
    return ok
end

local function detachOverlaySlot(self, s)
    if not s or not s.addedToSlot then return end
    s.addedToSlot = false
    local ok, err = pcall(function()
        UGCWidgetManagerSystem.RemoveFromSlot(self)
    end)
    log(self, "detachOverlaySlot", "slot=" .. OVERLAY_SLOT_NAME .. " ok=" .. tostring(ok) .. " err=" .. tostring(err))
end

-- 主界面预载和实际打开共用一次异步请求。预载只取类，不创建页面或查询商品。
local shopPath = "Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_CWJB.ShanDian_CWJB_C"
function Shop.LoadPage(pc, mode, owner, offerID, wantedQty, itemHint)
    if not pc or pc:HasAuthority() then return end
    local current = _G._ShanDianCWJB
    if current and UGCObjectUtility.IsObjectValid(current) and current._shopState then
        pcall(function() FullScreenHudGuard.Enter("Shop") end)
        if mode == "offer" then
            Shop.Offer(current, offerID)
        elseif mode == "item" then
            Shop.OpenProduct(current, offerID, wantedQty, itemHint)
        end
        return
    end
    local pending = pc._shopClassRequest
    local now = UGCGameSystem.GetTimeSeconds(pc)
    -- 若引擎没有回调，下次点击可重新发起，旧回调按请求身份丢弃。
    if pending and now - pending.started < 15 then
        -- 主动打开优先于推荐，券入口必须保留券模式。
        if mode == "voucher" or ((mode == "main" or mode == "item") and pending.mode ~= "voucher") or (mode and not pending.mode) then
            pending.mode, pending.owner, pending.offerID, pending.wantedQty, pending.itemHint = mode, owner, offerID, wantedQty, itemHint
        end
        return
    end
    local request = {mode=mode, owner=owner, offerID=offerID, wantedQty=wantedQty, itemHint=itemHint, started=now}
    pc._shopClassRequest = request
    local function loaded(cls)
        if not UGCObjectUtility.IsObjectValid(pc) or pc._shopClassRequest ~= request then return end
        pc._shopClassRequest = nil
        if not cls then log(pc,"LoadPage","商城类加载失败") return end
        pc._shopPageClass = cls
        if request.async then log(pc,"LoadPage","异步加载完成 " .. (request.mode or "预载")) end
        if not request.mode then return end
        if request.owner and (_G._OpenShopWidget ~= request.owner or not UGCObjectUtility.IsObjectValid(request.owner)) then return end
        if STExtraGameplayStatics.GetFirstPlayerController(pc) ~= pc then return end
        guard(pc,"LoadPage",function()
            local page = checked(UserWidget.NewWidgetObjectBP(pc, cls), "无法创建商城")
            if request.mode == "voucher" then
                if not page.SetPaymentMode or not page:SetPaymentMode("voucher") then
                    UGCWidgetManagerSystem.DestroyWidget(page)
                    error("券模式设置失败")
                end
            elseif request.mode == "offer" then
                page._offerID = request.offerID
            elseif request.mode == "item" then
                page._itemProductID = request.offerID
                page._itemWantedQty = request.wantedQty
                page._itemHint = request.itemHint
            end
            -- Construct 成功后由宿主登记引用，失败时不保留空页面。
            page:AddToViewport(request.mode == "voucher" and 500 or (request.mode == "offer" or request.mode == "item") and 1500 or 1000)
            return request.mode
        end)
    end
    local cached = pc._shopPageClass
    if cached and UGCObjectUtility.IsObjectValid(cached) then loaded(cached) return end
    request.async = true
    log(pc,"LoadPage","开始异步加载 " .. (mode or "预载"))
    local ok, err = pcall(function()
        UGCObjectUtility.AsyncLoadClass(UGCGameSystem.GetUGCResourcesFullPath(shopPath), loaded, nil)
    end)
    if not ok then
        if pc._shopClassRequest == request then pc._shopClassRequest = nil end
        log(pc,"LoadPage","异步加载异常 " .. tostring(err))
    end
end

--- 动效失败立即恢复控件，不影响支付、切页与关闭。
local function animate(self,widget,mode)
    if not widget or not UGCTweenSystem then return end
    local ok,group=pcall(function()
        if mode=="open" then return Motion.PlayPanelOpen(self,widget,{StartScale=.96}) end
        return Motion.PlaySlide(self,widget,0,20,0,0,"Base")
    end)
    if not ok then log(self,"animate","错误 error="..tostring(group)) end
    if not ok or not group then pcall(Motion.ResetWidgetRender,widget) end
end

--- 根据动态状态切换显示；文本与图标不拦截点击。
local function show(self, name, on, mode)
    self[name]:SetVisibility(on and (mode or visibility.HitTestInvisible) or visibility.Collapsed)
end

--- 安全按名称取控件并缓存到宿主表，兼容设计态未提前展开字段的场景。
local function getWidget(self, name)
    local widget = self[name]
    if not widget and self.GetWidgetFromName then
        widget = self:GetWidgetFromName(name)
        if widget then self[name] = widget end
    end
    return widget
end

--- 整数千分位格式化，用于绿洲币与大额计数显示。
local function formatTicket(value)
    local n = math.floor(tonumber(value) or 0)
    local sign = n < 0 and "-" or ""
    local digits = string.format("%.0f", math.abs(n))
    return sign .. digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
end

--- 读取玩家金币与绿洲币余额并刷新左下角显示；仅在文本变化时写入控件。
local function refreshBalances(self)
    local s = self._shopState
    if not s or s.closing then return end
    local goldWidget = getWidget(self, "ShopGoldValue")
    local ticketWidget = getWidget(self, "ShopTicketValue")
    if not goldWidget and not ticketWidget then return end

    local errTags = {}
    local function readText(kind, formatter)
        local ok, bal, err = pcall(BuyMax.GetCurrencyBalance, { _currencyKind = kind })
        if not ok or err then
            errTags[#errTags + 1] = kind .. ":" .. tostring(not ok and bal or err)
            return "—"
        end
        return formatter(tonumber(bal) or 0)
    end

    if goldWidget then
        local goldText = readText(BuyMax.CURRENCY_GOLD, CurrencyFormatter.FormatGold)
        if goldText ~= s.lastGoldText then
            s.lastGoldText = goldText
            goldWidget:SetText(goldText)
        end
    end
    if ticketWidget then
        local ticketText = readText(BuyMax.CURRENCY_TICKET, formatTicket)
        if ticketText ~= s.lastTicketText then
            s.lastTicketText = ticketText
            ticketWidget:SetText(ticketText)
        end
    end

    local errSig = table.concat(errTags, "|")
    if errSig ~= "" and s.lastBalanceErr ~= errSig then
        s.lastBalanceErr = errSig
        log(self, "refreshBalances", "读取失败 " .. errSig)
    elseif errSig == "" then
        s.lastBalanceErr = nil
    end
end

local COLOR_WHITE = { R = 1.0, G = 1.0, B = 1.0, A = 1.0 }
local COLOR_SOLD_OUT_PLATE = { R = 0.46, G = 0.50, B = 0.56, A = 0.92 }
local COLOR_SOLD_OUT_ART = { R = 0.68, G = 0.70, B = 0.75, A = 1.0 }
local COLOR_SOLD_OUT_HINT = { R = 0.55, G = 0.58, B = 0.65, A = 0.85 }
local COLOR_PRICE_TEXT_NORMAL = { R = 0.1, G = 0.027, B = 0.005, A = 1.0 }
local COLOR_STD_BUY_TEXT_NORMAL = { R = 0.09, G = 0.025, B = 0.005, A = 1.0 }
local COLOR_SOLD_OUT_TEXT = { R = 0.76, G = 0.80, B = 0.86, A = 1.0 }

--- 安全修改图片控件着色，不因端侧差异阻塞渲染。
local function applyImageTint(widget, rgba)
    if widget and widget.SetColorAndOpacity then
        pcall(function() widget:SetColorAndOpacity(rgba) end)
    end
end

--- 安全修改文本控件前景色（SlateColor）。
local function applyTextColor(widget, rgba)
    if widget and widget.SetColorAndOpacity then
        pcall(function()
            widget:SetColorAndOpacity({ SpecifiedColor = rgba, ColorUseRule = 0 })
        end)
    end
end

--- 异步加载并缓存商城图标或底板贴图，回调时统一回填待匹配控件。
local function ensureTexture(self, key)
    local s = self._shopState
    if not s or s.textures[key] or s.loading[key] then return end
    s.loading[key] = true
    local function loaded(texture)
        if not UGCObjectUtility.IsObjectValid(self) or self._shopState ~= s or s.closing then return end
        s.loading[key] = nil
        if not texture then log(self, "art", "贴图缺失 " .. key) return end
        s.textures[key] = texture
        if type(s.artKeys) == "table" then
            for name, wanted in pairs(s.artKeys) do
                if wanted == key then
                    local w = getWidget(self, name)
                    if w then
                        w:SetBrushFromTexture(texture, false)
                        show(self, name, true)
                    end
                end
            end
        end
        if type(s.plateKeys) == "table" then
            for name, wanted in pairs(s.plateKeys) do
                if wanted == key then
                    local w = getWidget(self, name)
                    if w then w:SetBrushFromTexture(texture, false) end
                end
            end
        end
    end
    local ok, err = pcall(UGCObjectUtility.AsyncLoadObject, "/pet_paradise/Asset/UI/ShopFull/" .. key .. "." .. key, loaded, nil)
    if not ok then
        s.loading[key] = nil
        log(self, "art", key .. " 加载异常 " .. tostring(err))
    end
end

--- 按名称切换底板纹理（不隐藏控件，避免切页或状态变更时闪烁）。
local function setPlateTexture(self, widgetName, key)
    local s = self._shopState
    local widget = getWidget(self, widgetName)
    if not s or not widget then return end
    s.plateKeys[widgetName] = key
    if s.textures[key] then
        widget:SetBrushFromTexture(s.textures[key], false)
    else
        ensureTexture(self, key)
    end
end

--- 切换第 i 格商品卡售罄/可购按钮底板、文案色与图标明暗；每次渲染均显式复位防翻页串色。
local function applyCardSoldOutStyle(self, i, soldOut)
    setPlateTexture(self, "ShopPricePlate" .. i, soldOut and "T_ShopP3" or "T_ShopP2")
    applyImageTint(getWidget(self, "ShopPricePlate" .. i), soldOut and COLOR_SOLD_OUT_PLATE or COLOR_WHITE)
    applyTextColor(getWidget(self, "ShopPrice" .. i), soldOut and COLOR_SOLD_OUT_TEXT or COLOR_PRICE_TEXT_NORMAL)
    applyImageTint(getWidget(self, "ShopArt" .. i), soldOut and COLOR_SOLD_OUT_ART or COLOR_WHITE)
    applyImageTint(getWidget(self, "ShopIcon" .. i), soldOut and COLOR_SOLD_OUT_ART or COLOR_WHITE)
    applyImageTint(getWidget(self, "ShopHintPlate" .. i), soldOut and COLOR_SOLD_OUT_HINT or COLOR_WHITE)
end

-- 按当前页请求图片，同图只加载一次。切页或销毁后旧回调不能覆盖新商品。
local function art(self, widget, key)
    local s = self._shopState
    s.artKeys[widget] = key
    if s.textures[key] then
        self[widget]:SetBrushFromTexture(s.textures[key], false)
        show(self, widget, true)
        return
    end
    show(self, widget, false)
    ensureTexture(self, key)
end

--- 汇总策划和已上线商品，禁止用 ItemID 推算 ProductID。
local function listing(tab, filter)
    local result = {} -- 当前分类结果
    local function add(entry) -- 货币筛选
        if filter == 1 or filter == (entry.coin and 2 or 3) then
            result[#result+1] = entry
        end
    end
    if tab == 1 or tab == 2 then
        for i, cfg in ipairs(tab == 1 and Catalog.Gifts or Catalog.NewItems) do
            local hint = cfg.Reason or "" -- 推荐和限购分开展示
            if cfg.Limit then
                hint = (cfg.Period == "Day" and "每日" or "每周") .. "限购 " .. cfg.Limit .. " 次"
            end
            add({name=cfg.Name, desc=cfg.Description, price=cfg.PreviewPrice, hint=hint,
                icon=tab == 1 and giftIcons[i] or nil, card=tab == 1 and cfg.Art or nil,
                art=tab == 2 and cfg.Art or nil, id=cfg.ProductID, direct=true, reason=cfg.Reason, limit=cfg.Limit,
                physical=(cfg.Delivery ~= "UniversalShard") and cfg.ItemID or nil})
        end
    end
    if tab == 2 or tab == 3 then
        local pets = tab == 3 -- 宠物专用弹窗
        for i, row in ipairs(pets and Catalog.PetEggs or Catalog.CoinRows) do
            add({name=pets and eggNames[i] or coinNames[i], row=row, coin=true, icon=pets and i+3 or coinIcons[i],
                egg=pets, bit=pets and i < 3 and i or nil, dialog=pets and "QueRenCWJB" or "QueRenDJJB"})
        end
        for _, id in ipairs(pets and Catalog.PetProducts or Catalog.ItemProducts) do
            local spec, wheel = paid[id], Wheel.VOUCHER_PRODUCTS[id] -- 已知白名单
            if spec then
                add({name=spec[2], row=spec[1], id=id, icon=spec[3], bit=spec[4], pet=pets,
                    dialog=pets and "QueRenCWLZB" or "QueRen"})
            elseif wheel then
                add({name=wheel.name, id=id, wheel=true, limit=wheel.isDailyDiscount and 1 or nil, desc=wheel.desc, price=wheel.price,
                    hint=wheel.isDailyDiscount and "每日限购 1 次" or "", icon=id == 9000233 and 47 or 46})
            end
        end
    elseif tab == 4 then
        for _, id in ipairs(Catalog.PassProducts) do
            local pass = checked(passes[id]) -- 仅接入月卡季卡
            add({name=pass[1], id=id, price=pass[2], desc=id == 9000017 and "30天金币+20%、经验+30%、助力上限+5，每日营养剂，赠翻倍卡、基础托管卡及永久称号" or "90天金币+50%、经验+60%、完美倍率2.5，赠收益卡和高级托管卡，每日完美卡、离线托管+8小时", icon=3, pass=true})
        end
    end
    return result
end

--- 查询非金币商品的官方限购是否已耗尽（异常返回 false，不阻塞可浏览商品）。
local function isTicketSoldOut(item)
    if not item or item.coin or not item.id then return false end
    local okLim, remain = pcall(BuyMax.GetTicketLimitRemain, { _productItemID = item.id })
    return okLim and remain == 0
end

-- 汇总全部已知限购上限与托管商品集合，用于客户端购买回调匹配与剩余计算。
local CATALOG_LIMITS, MANAGED_PRODUCTS = {}, {}
for _, group in ipairs({ Catalog.Gifts, Catalog.NewItems }) do
    for _, cfg in ipairs(group) do
        if cfg.ProductID then
            MANAGED_PRODUCTS[cfg.ProductID] = true
            if cfg.Limit and cfg.Limit > 0 then CATALOG_LIMITS[cfg.ProductID] = cfg.Limit end
        end
    end
end
for _, id in ipairs(Catalog.ItemProducts) do MANAGED_PRODUCTS[id] = true end
for _, id in ipairs(Catalog.PetProducts) do MANAGED_PRODUCTS[id] = true end
for _, id in ipairs(Catalog.PassProducts) do MANAGED_PRODUCTS[id] = true end
for id, w in pairs(Wheel.VOUCHER_PRODUCTS or {}) do
    MANAGED_PRODUCTS[id] = true
    if w and w.isDailyDiscount then CATALOG_LIMITS[id] = 1 end
end

--- 读取内存态限购已购计数（服务端同步权威值与本会话实时记录取大）。
local function getMemoryLimitUsed(pc, id)
    if not pc or not id then return 0 end
    local srv = pc._ClientShopLimits and tonumber(pc._ClientShopLimits[tostring(id)]) or 0
    local sess = pc._ClientSessionShopBought and tonumber(pc._ClientSessionShopBought[id]) or 0
    return math.max(srv, sess)
end

--- 统一计算限购商品剩余次数（轮盘每日特惠 + 服务端周期限购 + 可选官方限购零值收紧）。
local function getItemLimitRemain(item, pc, checkOfficial)
    if not item then return nil end
    local maxLimit = item.limit or (item.id and CATALOG_LIMITS[item.id])
    local remain = nil
    if item.wheel and maxLimit then
        local snap = pc and pc._Phase2SyncSnapshot
        local wp = snap and snap.WheelPity
        if snap and (snap.dailyDiscountAvailable == false or (wp and snap.todayDate and wp.dailyDiscountDate == snap.todayDate)) then
            remain = 0
        else
            remain = math.max(0, maxLimit - getMemoryLimitUsed(pc, item.id))
        end
    elseif maxLimit and item.id then
        remain = math.max(0, maxLimit - getMemoryLimitUsed(pc, item.id))
    end
    if checkOfficial and not item.coin and item.id and isTicketSoldOut(item) then
        remain = 0
    end
    return remain, maxLimit
end

--- 纯内存计算当前页限购售罄指纹，避免 0.5s 定时器高频调官方列表刷屏日志。
local function computeLimitSignature(self)
    local s = self._shopState
    if not s or not s.visible then return "" end
    local pc = STExtraGameplayStatics.GetFirstPlayerController(self)
    local parts = {}
    if pc then
        parts[1] = tostring(tonumber(pc._oasisPetPurchaseFlags) or 0) .. "," .. tostring(tonumber(pc._petEggPurchaseFlags) or 0)
    end
    for i = 1, 6 do
        local item = s.visible[i]
        if item and item.id then
            local rem = getItemLimitRemain(item, pc, false)
            if rem ~= nil then
                parts[#parts + 1] = tostring(item.id) .. ":" .. tostring(rem)
            end
        end
    end
    return table.concat(parts, "|")
end

--- 每次打开及提交前重新获取库存和价格，券数异常不能切换币购。
local function quote(self, item)
    local s = self._shopState -- 入口方式固定
    local pc = checked(STExtraGameplayStatics.GetFirstPlayerController(self)) -- 本地购买人
    local q = {hint=item.hint or "", desc=item.desc or "", price=item.price, mode="coin"} -- 最新快照
    if item.direct then
        q.mode = "oasis"
        if item.id == 9000113 then
            q.desc="皇冠×3、时空聚宝令×2。按图鉴顺序补齐缺一只的 SSR 羁绊。暂无目标时保留资格，满足后自动发放。"
        end
    elseif item.row then
        local tableName = item.coin and "CoinShop" or "Shop" -- 项目既有表
        local path = UGCGameSystem.GetUGCResourcesFullPath("Asset/Data/Table/Customized/" .. tableName .. "." .. tableName)
        local row = UGCGameSystem.GetTableDataByRowName(path, item.row) -- 与确认页相同的数据源
        if not row or (item.id and tonumber(row.ItemID) ~= item.id) then
            q.block = "商品信息异常"
        else
            q.rowID=tonumber(item.coin and row.ID or row.ItemID)
            q.daily=item.coin and tonumber(row.DailyPurchaseLimit) or nil
            q.price, q.desc = tonumber(row.Price), tostring(row.Introduction or "")
            if item.bit then
                local flags = tonumber(pc._oasisPetPurchaseFlags) or 0 -- 永久购买位
                if item.egg then
                    flags = tonumber(pc._petEggPurchaseFlags) or (pc.CoinShop and tonumber(pc.CoinShop.DJJYK)) or 0
                end
                q.hint = "永久限购 1 次"
                if math.floor(flags / item.bit) % 2 == 1 then
                    q.block = "已售罄"
                    q.soldOut = true
                end
            elseif item.coin and (tonumber(row.DailyPurchaseLimit) or 0) > 0 then
                q.hint = "每日限购 " .. row.DailyPurchaseLimit .. " 次"
            end
            if item.pet and not q.block then
                local ok, raw = pcall(function() return UGCBackpackSystemV2.GetItemCountV2(pc, 8310078) end)
                local count = ok and tonumber(raw) or nil -- 绿洲币宠物自选券库存
                if not count or count < 0 or count % 1 ~= 0 then
                    q.block = "券库存未知"
                elseif count > 0 then
                    q.mode = "voucher"
                elseif s.voucher then
                    q.block = "自选券不足"
                end
            end
        end
    end
    local remain = getItemLimitRemain(item, pc, true)
    if remain ~= nil then
        q.remain = remain
        if remain <= 0 and not q.block then
            q.block = "已售罄"
            q.soldOut = true
        end
    end
    if not q.price or q.price <= 0 then q.block = q.block or "价格不可用" end
    q.label = q.mode == "voucher" and "自选券 ×1" or ((q.price and string.format("%.0f",q.price) or "—"):reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","") .. (item.coin and " 金币" or " 绿洲币"))
    if q.block and (q.soldOut or not item.direct) then q.label = q.block end
    return q
end

--- 单条商品无法读取时禁售，其他商品仍可浏览。
local function snapshot(self, item)
    local ok, q = pcall(quote, self, item) -- 商品隔离
    if ok then return q end
    log(self, "snapshot", "商品=" .. tostring(item.name) .. " error=" .. tostring(q))
    return {block="暂不可购", label="暂不可购", hint="", desc=""}
end

--- 还原详情图标名称（礼包优先用卡片大图 T_ShopG*，与列表及 UGCObject 保持 100% 一致）。
local function icon(item)
    return item.card or item.art or string.format("T_ShopIcon%02d", item.icon)
end

--- 详情层显示期间禁用后层按钮。
local function modal(self, enabled)
    local s = self._shopState -- 当前控制器状态
    for _, control in ipairs(s.background) do
        control:SetIsEnabled(not enabled)
    end
    show(self, "ShopDetail", enabled and s.promo, visibility.Visible)
    show(self, "ShopStandard", enabled and not s.promo, visibility.Visible)
    if not enabled then s.selected, s.last = nil, nil end
end

--- 复用原确认页的余额、折扣价与官方限购查询，提交前再次计算。
local steps = {Min="min", Down10=-10, Down1=-1, Up1=1, Up10=10, Max="max"} -- 数量按钮
local function quantity(self,item,q,wanted)
    local s=self._shopState -- 仅属于当前报价
    local voucher=q.mode=="voucher"
    local unit,maxCount,reason=tonumber(q.price) or 0,1,q.block
    log(self,"quantity","入口 商品="..item.name.." 目标="..tostring(wanted))
    if not reason and not voucher then
        local probe={_productPrice=unit,_productItemID=item.id or q.rowID,
            _currencyKind=item.coin and BuyMax.CURRENCY_GOLD or BuyMax.CURRENCY_TICKET,
            _productPurchaseLimit=q.daily}
        local balance,err=BuyMax.GetCurrencyBalance(probe)
        unit=BuyMax.GetPayableUnitPrice(probe)
        local limit=BuyMax.GetLimitRemain(probe)
        local pc = STExtraGameplayStatics.GetFirstPlayerController(self)
        local knownRemain = getItemLimitRemain(item, pc, false) or q.remain
        local roomID=item.physical or (item.coin and not item.egg and q.rowID)
        local room=roomID and BuyMax.GetBackpackRoomUnits({_productItemID=roomID})
        if err or unit<=0 then
            reason="报价不可用"
            log(self,"quantity","错误 error="..tostring(err or unit))
        else
            maxCount=math.min(math.floor(balance/unit),2147483647)
            if item.pet or item.egg or item.pass then maxCount=math.min(maxCount,1) end
            if item.limit then maxCount=math.min(maxCount,item.limit) end
            if knownRemain ~= nil then maxCount=math.min(maxCount,knownRemain) end
            if limit then maxCount=math.min(maxCount,limit) end
            if room then maxCount=math.min(maxCount,room) end
            if maxCount<1 then
                reason=((knownRemain == 0 or limit == 0) and "已售罄") or (room==0 and "背包已满" or "余额不足")
            end
        end
    end
    if reason then maxCount=0 end
    local n=math.min(maxCount, math.max(1,math.floor(wanted=="max" and maxCount or tonumber(wanted) or 1)))
    local currency=item.coin and "金币" or "绿洲币" -- 付款单位
    s.quantity,s.unit=n,unit
    self.ShopQtyValue:SetText(tostring(n))
    self.ShopQtyInfo:SetText(voucher and "自选券兑换 · 限 1 份" or
        string.format("单价 %.0f %s · %s",unit,currency,maxCount>0 and ("可购 1～"..maxCount.." 份") or "当前不可购"))
    self.ShopStandardPrice:SetText(voucher and q.label or string.format("合计 %.0f %s",unit*n,currency))
    for key,step in pairs(steps) do
        local up=step=="max" or (type(step)=="number" and step>0)
        self["ShopQty"..key]:SetIsEnabled((up and n<maxCount) or (not up and n>1))
    end
    self.ShopStandardBuyText:SetText(reason or (voucher and "兑换确认" or "购买确认"))
    self.ShopStandardBuy:SetIsEnabled(not reason)
    applyTextColor(self.ShopStandardBuyText, reason and COLOR_SOLD_OUT_TEXT or COLOR_STD_BUY_TEXT_NORMAL)
    log(self,"quantity","出口 数量="..n.." 上限="..maxCount.." 单价="..unit.." 状态="..tostring(reason))
    return n,unit
end

--- 查看详情，只产生报价快照，不提交订单。
local function detail(self, item, wantedQty)
    local s = self._shopState -- 当前详情选中项
    local q = snapshot(self, item) -- 最新可用价格
    local refresh=s.refreshing -- 限购同步时保留详情，避免重播入场
    s.selected, s.last = item, q
    local prefix=s.promo and "ShopDetail" or "ShopStandard"
    art(self,prefix.."Art",icon(item))
    self[prefix.."Name"]:SetText(item.name)
    self[prefix.."Desc"]:SetText(q.desc)
    local hintText = s.promo and item.reason or (item.reason==q.hint and "可随时在礼包商店购买" or q.hint)
    if not s.promo and s.itemPopup and type(s.itemHint) == "string" and s.itemHint ~= "" then
        hintText = s.itemHint
    end
    self[prefix.."Hint"]:SetText(hintText)
    self[prefix.."Price"]:SetText(q.label)
    if s.promo then
        local promoBlocked = q.soldOut or (q.block ~= nil)
        local buyBtn = getWidget(self, "ShopBuy")
        local buyTxt = getWidget(self, "ShopBuyText")
        if buyBtn then buyBtn:SetIsEnabled(not promoBlocked) end
        if buyTxt then
            buyTxt:SetText(promoBlocked and (q.block or "已售罄") or "查看礼包")
            applyTextColor(buyTxt, promoBlocked and COLOR_SOLD_OUT_TEXT or COLOR_PRICE_TEXT_NORMAL)
        end
    else
        local initQty = refresh and s.quantity or (tonumber(wantedQty) and math.max(1, math.floor(tonumber(wantedQty))) or 1)
        quantity(self,item,q,initQty)
    end
    modal(self,true)
    refreshBalances(self)
    if not refresh then animate(self,self[prefix],"open") end
    log(self, "detail", item.name .. " " .. q.label .. " " .. tostring(q.block))
end

--- 每次最多查询当前页的六条商品，分页不创建新商城。
local function render(self)
    local s = self._shopState -- 当前分类与筛选
    local items = listing(s.tab, s.filter) -- 筛选后货架
    local gift, pass = s.tab == 1, s.tab == 4 -- 不同展示形态
    s.pages = math.max(1, math.ceil(#items / 6))
    s.page = math.min(s.pages, math.max(1, s.page))
    s.visible = {}
    s.artKeys = {}
    modal(self, false)
    for i = 1, 4 do
        show(self,"ShopTabActive"..i,s.tab==i)
        show(self,"ShopTabSelected"..i,s.tab==i)
        show(self,"ShopTab"..i.."Text",s.tab~=i)
    end
    for i = 1, 2 do
        local key="ShopGiftPage"..i -- 礼包固定分组，独立于普通商品分页
        show(self,key,gift,visibility.Visible)
        show(self,key.."Active",gift and s.page==i)
        show(self,key.."Selected",gift and s.page==i)
        show(self,key.."Label",gift and s.page~=i)
    end
    show(self, "ShopGrid", not pass, visibility.SelfHitTestInvisible)
    show(self, "ShopPasses", pass, visibility.SelfHitTestInvisible)
    show(self, "ShopFilter", not gift and not pass, visibility.Visible)
    show(self, "ShopFilterText", not gift and not pass)
    self.ShopFilterText:SetText(filters[s.filter])
    for _, key in ipairs({"Prev","Next"}) do
        show(self, "Shop" .. key, not gift and s.pages > 1, visibility.Visible)
        show(self, "Shop" .. key .. "Text", not gift and s.pages > 1)
    end
    self.ShopPrev:SetIsEnabled(s.page>1)
    self.ShopNext:SetIsEnabled(s.page<s.pages)
    show(self,"ShopPagePlate",not pass and not gift)
    show(self, "ShopPage", not pass and not gift)
    self.ShopPage:SetText(s.page .. " / " .. s.pages)
    local soldCount = 0
    if pass then
        s.visible = items
    else
        for i = 1, 6 do
            local item = items[(s.page-1)*6+i] -- 稳定槽位
            s.visible[i] = item
            show(self, "ShopCard" .. i, item ~= nil, visibility.Visible)
            for _, key in ipairs({"Name","Price","PricePlate","NamePlate"}) do show(self, "Shop" .. key .. i, item ~= nil) end
            show(self,"ShopHintPlate"..i,false)
            show(self,"ShopHint"..i,false)
            show(self, "ShopArt" .. i, false)
            show(self, "ShopIcon" .. i, false)
            if item then
                local q = snapshot(self, item) -- 动态价格和库存
                art(self, (gift and "ShopArt" or "ShopIcon") .. i, item.card or icon(item))
                self["ShopName" .. i]:SetText(item.name)
                local hint=q.hint==item.reason and "" or q.hint
                self["ShopHint"..i]:SetText(hint)
                show(self,"ShopHintPlate"..i,hint~="")
                show(self,"ShopHint"..i,hint~="")
                self["ShopPrice" .. i]:SetText(q.label)
                if q.soldOut == true then soldCount = soldCount + 1 end
                applyCardSoldOutStyle(self, i, q.soldOut == true)
            else
                applyCardSoldOutStyle(self, i, false)
            end
        end
    end
    local key=table.concat({s.tab,s.page,s.filter},"/")
    if s.rendered and s.rendered~=key then animate(self,pass and self.ShopPasses or self.ShopGrid,"slide") end
    s.rendered=key
    s.lastLimitSig=computeLimitSignature(self)
    refreshBalances(self)
    log(self, "render", "分类=" .. s.tab .. " 货币=" .. s.filter .. " 页=" .. s.page .. "/" .. s.pages .. " 售罄=" .. soldCount)
end

--- 只清理由本宿主打开且仍有效的二级确认页。
local function dismiss(self)
    local s = self._shopState -- 隔离其他界面
    local dialog = s and s.dialog
    if s then s.dialog = nil end
    if dialog and UGCObjectUtility.IsObjectValid(dialog) then
        if dialog.CloseFromParent then
            dialog:CloseFromParent("ShopClosed")
        else
            UGCWidgetManagerSystem.HideWidget(dialog)
            UGCWidgetManagerSystem.DestroyWidget(dialog)
        end
    end
end

--- 商城统一确认页提交（已合并原 QueRen/QueRenDJJB/QueRenCWJB/QueRenCWLZB 全部前置校验，不再弹出第二个自定义确认弹窗）。
local function buy(self)
    local s = self._shopState -- 详情和确认页共同宿主
    local item, last = s.selected, s.last -- 用户刚确认的商品
    if not item or not last or last.block then return "拒绝未开放商品" end
    local q = snapshot(self, item) -- 防止库存变化造成支付切换
    if q.block or q.mode ~= last.mode or q.price ~= last.price or q.desc ~= last.desc then
        detail(self, item)
        return "信息已变化，请重新确认"
    end
    local wanted,unit=s.quantity,s.unit -- 提交前核对用户实际选中的份数与单价
    local count,current=quantity(self,item,q,wanted)
    if count<1 or count~=wanted or unit~=current then return "数量或价格变化，请重新确认" end
    local pc = checked(STExtraGameplayStatics.GetFirstPlayerController(self)) -- 当前购买人
    local pawn = UGCGameSystem and UGCGameSystem.GetPlayerPawnByPlayerController and UGCGameSystem.GetPlayerPawnByPlayerController(pc) or nil
    if not pawn and pc.K2_GetPawn then pcall(function() pawn = pc:K2_GetPawn() end) end
    local tipHelper = require("Script.Common.Utils.BackpackCapacityHelper")
    local key = icon(item) -- 统一商城图标
    local iconPath = "/pet_paradise/Asset/UI/ShopFull/" .. key .. "." .. key

    -- 1. 金币道具（原 QueRenDJJB）
    if item.coin and not item.egg then
        local totalPrice = unit * count
        local curGold = pawn and (tonumber(UGCAttributeSystem.GetGameAttributeValue(pawn, "Gold")) or 0) or 0
        if curGold < totalPrice then
            tipHelper.NotifyTip(pc, "金币不足")
            return "金币不足"
        end
        if not q.rowID or q.rowID <= 0 then return "物品ID无效" end
        modal(self, false)
        s.popup = false
        UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_BuyItemFromCoinShop", q.rowID, count, totalPrice)
        return "直发金币道具购买 " .. tostring(item.row) .. " x" .. tostring(count)
    end

    -- 2. 金币宠物蛋（原 QueRenCWJB）
    if item.coin and item.egg then
        local poolMap = { DJCWD = "DJCWD", ZJCWD = "ZJCWD", GJCWD = "GJCWD", CSCWD = "CSCWD", CWDDJ = "DJCWD", CWWDZJ = "ZJCWD", CWWDGJ = "GJCWD" }
        local poolName = poolMap[item.row]
        if not poolName then return "未知宠物蛋" end
        modal(self, false)
        s.popup = false
        UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_BuyPetFromPool", poolName)
        return "直发金币宠物蛋购买 " .. tostring(poolName)
    end

    -- 3. 绿洲币宠物（原 QueRenCWLZB，保留自选券优先路由与售罄复核）
    if item.pet then
        local voucherCount = nil
        local okV, vCnt = pcall(UGCBackpackSystemV2.GetItemCountV2, pawn or pc, 8310078)
        if okV and tonumber(vCnt) ~= nil then voucherCount = math.max(0, math.floor(tonumber(vCnt))) end
        if voucherCount == nil then
            tipHelper.NotifyTip(pc, "背包状态异常，请稍后重试")
            return "自选券库存未知"
        end
        if q.mode == "voucher" then
            if voucherCount <= 0 then
                tipHelper.NotifyTip(pc, "没有可用的绿洲币宠物自选券，本次未提交")
                detail(self, item)
                return "自选券不足"
            end
            modal(self, false)
            s.popup = false
            UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_ExchangeOasisPetWithVoucher", item.row)
            return "直发自选券兑换 " .. tostring(item.row)
        elseif voucherCount > 0 then
            detail(self, item)
            tipHelper.NotifyTip(pc, "检测到自选券，已切换为券兑换，请再次确认")
            return "切换为券兑换确认"
        end
        if pawn then
            local capOk, isFull = pcall(UGCBackpackSystemV2.IsCellCapacityFull, pawn)
            if not capOk then
                tipHelper.NotifyTip(pc, "背包状态异常，请稍后重试")
                return "背包状态异常"
            elseif isFull == true then
                tipHelper.NotifyTip(pc, "背包已满，请先清理背包再购买")
                return "背包已满"
            end
        end
        modal(self, false)
        s.popup = false
        Commodity.Buy(item.id, iconPath, q.desc, 1, "ShopController")
        return "直发绿洲币宠物购买 " .. tostring(item.id)
    end

    -- 4. 绿洲币老道具（原 QueRen，保留满包拦截）
    if item.dialog == "QueRen" then
        if pawn then
            local capOk, isFull = pcall(UGCBackpackSystemV2.IsCellCapacityFull, pawn)
            if not capOk then
                tipHelper.NotifyTip(pc, "背包状态异常，请稍后重试")
                return "背包状态异常"
            elseif isFull == true then
                tipHelper.NotifyTip(pc, "背包已满，请先清理背包再购买")
                return "背包已满"
            end
        end
        modal(self, false)
        s.popup = false
        Commodity.Buy(item.id, iconPath, q.desc, count, "ShopController")
        return "直发绿洲币道具购买 " .. tostring(item.id)
    end

    -- 5. 月季卡 / 星夜直购礼包新品 / 轮盘券
    if item.pass and passes[item.id] then
        local blocked, tip = Capacity.CheckGrantBlocked(pc, item.id) -- 月季卡随附物品
        if blocked then Capacity.NotifyTip(pc, tip) return "背包容量不足或未知" end
    elseif not item.direct and not (item.wheel and Wheel.VOUCHER_PRODUCTS[item.id]) then
        return "拒绝未知商品"
    end
    if not s.itemPopup then
        modal(self, false)
        s.popup=false
    else
        s.itemBuyPendingPid = item.id
    end
    Commodity.Buy(item.id, iconPath, q.desc, count, "ShopController")
    return "转交官方二次确认 " .. item.id
end

--- 原宠物确认页关闭后刷新可购买状态。
function Shop.ConfirmClosed(self, dialog)
    local s = self._shopState -- 防止旧弹窗回调覆盖新实例
    if s and s.dialog == dialog then
        s.dialog = nil
        guard(self, "ConfirmClosed", function() render(self) end)
    end
end

--- 购买标记同步，保留用户正在浏览的详情。
local function sync(self)
    local s = self._shopState
    if s then
        guard(self, "sync", function()
            local item = s.selected -- 先保留当前选择
            render(self)
            if item then s.refreshing=true detail(self, item) s.refreshing=false end
        end)
    end
end

--- 销毁时只解绑本实例注册的监听。
function Shop.Unbind(self)
    local s = self._shopState -- 生命周期保护
    if not s then return end
    detachOverlaySlot(self, s)
    if s.balanceTimer and UGCGameSystem and UGCGameSystem.ClearTimer then
        pcall(UGCGameSystem.ClearTimer, self, s.balanceTimer)
    end
    s.balanceTimer = nil
    guard(self, "dismiss", function() dismiss(self) end)
    pcall(Motion.Release,self)
    for _,widget in ipairs({self.ShopStage,self.ShopGrid,self.ShopPasses,self.ShopStandard,self.ShopDetail}) do
        pcall(Motion.ResetWidgetRender,widget)
    end
    self._shopState = nil
    if _G._ShanDianCWJB == self then _G._ShanDianCWJB = nil end
    pcall(function() FullScreenHudGuard.Exit("Shop") end)
    guard(self, "Unbind", function()
        for _, name in ipairs({"PetEggPurchaseFlagsUpdated","OasisPetPurchaseFlagsUpdated","Phase2StateSynced"}) do
            Events:RemoveListener(name, sync, self)
        end
        if s.onBuyCommodity and UGCCommoditySystem and UGCCommoditySystem.BuyUGCCommodityResultDelegate then
            pcall(function() UGCCommoditySystem.BuyUGCCommodityResultDelegate:Remove(s.onBuyCommodity, self) end)
        end
        s.onBuyCommodity = nil
        if s.onBuyProductResult and s.opManager and s.opManager.BuyProductResultDelegate then
            pcall(function() s.opManager.BuyProductResultDelegate:Remove(s.onBuyProductResult, self) end)
        end
        s.onBuyProductResult = nil
        s.opManager = nil
        local pc = STExtraGameplayStatics.GetFirstPlayerController(self) -- 只清理当前宿主
        if pc and pc._oasisPetShopPage == self then pc._oasisPetShopPage = nil end
        for _, binding in ipairs(s.bindings) do
            binding.control.OnClicked:Remove(binding.callback,self)
            if binding.down then
                binding.control.OnPressed:Remove(binding.down,self)
                binding.control.OnReleased:Remove(binding.up,self)
            end
        end
    end)
end

--- 关闭整个商城，恢复原主界面布局。
function Shop.Close(self, reason)
    local s=self._shopState
    if not s then return end
    log(self,"Close",reason)
    local function finish()
        if self._shopState~=s then return end
        Shop.Unbind(self)
        guard(self,"Close",function()
            pcall(function() FullScreenHudGuard.Exit("Shop") end)
            pcall(function()
                if self.RemoveFromViewport then
                    self:RemoveFromViewport()
                end
            end)
            UGCWidgetManagerSystem.HideWidget(self)
            UGCWidgetManagerSystem.DestroyWidget(self)
        end)
    end
    if reason=="VoucherEntry" or not UGCTweenSystem then finish() return end
    if s.closing then return end
    s.closing=true
    local ok,group=pcall(Motion.PlayPanelClose,self,self.ShopStage,{Duration=.16,OnFinished=finish})
    if not ok or not group then finish() end
end

--- 蓝图宿主唯一入口；返回 false 时调用方可保持旧页面。
function Shop.Bind(self, voucherMode)
    if self._shopState then return true end
    local s = {tab=voucherMode and 3 or 1, page=1, filter=voucherMode and 3 or 1, voucher=voucherMode,
        textures={}, loading={}, plateKeys={}, bindings={}, background={}} -- 页面状态仅属于当前实例
    self._shopState = s
    local ok = guard(self, "Bind", function()
        local function bind(name, action, foreground) -- 保留回调以便精确解绑
            local control = self[name]
            if not control and self.GetWidgetFromName then
                control = self:GetWidgetFromName(name)
                if control then self[name] = control end
            end
            if not control or not control.OnClicked then error("缺少商城按钮或点击事件 " .. name) end
            local function callback()
                if self._shopState == s and not s.busy and not s.closing then
                    s.busy = true
                    guard(self, name, action)
                    s.busy = false
                end
            end
            pcall(Motion.BindButton,self,control,{ExtraKey=name,PressScale=.96,HoverScale=1.018})
            control.OnClicked:Add(callback, self)
            local binding={control=control,callback=callback}
            s.bindings[#s.bindings+1]=binding
            local slot=name:match("^ShopCard(%d+)$")
            if slot then
                -- 商品画面在按钮上方，按压时让实际可见的图像也产生反馈。
                local function press(down)
                    if self._shopState~=s or s.closing or not UGCTweenSystem or Motion.ReducedMotion then return end
                    local target=self[(s.tab==1 and "ShopArt" or "ShopIcon")..slot]
                    local ok,group=pcall(Motion.PlayScale,self,target,down and .955 or 1,down and "Instant" or "Fast","ShopPress",nil,down and 1 or .955)
                    if not ok or (not group and not down) then pcall(Motion.ResetWidgetRender,target) end
                end
                binding.down=function() press(true) end
                binding.up=function() press(false) end
                control.OnPressed:Add(binding.down,self)
                control.OnReleased:Add(binding.up,self)
            end
            if not foreground then s.background[#s.background+1] = control end
        end
        bind("ShopClose", function() Shop.Close(self,"Back") end)
        for i = 1, 4 do
            bind("ShopTab" .. i, function()
                s.itemPopup, s.itemHint, s.itemBuyPendingPid = false, nil, nil
                s.tab, s.page, s.filter = i, 1, 1
                render(self)
            end)
        end
        for i = 1, 6 do
            local function selectCard() -- 读取此刻槽位，不使用旧商品
                if s.visible[i] then
                    s.itemPopup, s.itemHint, s.itemBuyPendingPid = false, nil, nil
                    detail(self, s.visible[i])
                end
            end
            bind("ShopCard" .. i, selectCard)
            if i <= 2 then bind("ShopPass" .. i, selectCard) end
        end
        bind("ShopGiftPage1",function() s.page=1 render(self) end)
        bind("ShopGiftPage2",function() s.page=2 render(self) end)
        bind("ShopPrev", function() s.page = s.tab==1 and 1 or s.page - 1 render(self) end)
        bind("ShopNext", function() s.page = s.tab==1 and 2 or s.page + 1 render(self) end)
        bind("ShopFilter", function() s.filter, s.page = s.filter % 3 + 1, 1 render(self) end)
        local function back()
            s.promo=false
            if s.popup then Shop.Close(self,"DismissOffer") else render(self) end
        end
        bind("ShopBack",back,true)
        bind("ShopStandardBack",back,true)
        bind("ShopBuy",function()
            local item=s.selected
            if item then
                s.promo=false
                s.itemPopup, s.itemHint, s.itemBuyPendingPid = false, nil, nil
                detail(self,item)
            end
        end,true)
        for key,step in pairs(steps) do
            local change=step -- 独立保存按钮步长
            bind("ShopQty"..key,function()
                if not s.selected or s.promo then return "无商品" end
                local target=change
                if type(change)=="number" then target=(s.quantity or 1)+change end
                return quantity(self,s.selected,s.last,target)
            end,true)
        end
        bind("ShopStandardBuy",function() return buy(self) end,true)
        ensureTexture(self, "T_ShopP2")
        ensureTexture(self, "T_ShopP3")
        render(self)
        if UGCGameSystem and UGCGameSystem.SetTimer then
            s.balanceTimer = UGCGameSystem.SetTimer(self, function()
                if self._shopState == s and not s.closing and (not UGCObjectUtility or not UGCObjectUtility.IsObjectValid or UGCObjectUtility.IsObjectValid(self)) then
                    refreshBalances(self)
                    if not s.busy then
                        local sig = computeLimitSignature(self)
                        if s.lastLimitSig ~= nil and sig ~= s.lastLimitSig then
                            local selected = s.selected
                            render(self)
                            if selected then
                                s.refreshing = true
                                detail(self, selected)
                                s.refreshing = false
                            end
                        end
                    end
                end
            end, 0.5, true)
        end
        animate(self,self.ShopStage,"open")
        Events:AddListener("PetEggPurchaseFlagsUpdated", sync, self)
        Events:AddListener("OasisPetPurchaseFlagsUpdated", sync, self)
        Events:AddListener("Phase2StateSynced", sync, self)
        local function markLimitHit(pid, count, reached)
            if not pid or not MANAGED_PRODUCTS[pid] or self._shopState ~= s or s.closing then return end
            local pc = STExtraGameplayStatics.GetFirstPlayerController(self)
            if not pc then return end
            if reached then
                pc._ClientSessionShopBought = pc._ClientSessionShopBought or {}
                pc._ClientSessionShopBought[pid] = math.max(tonumber(pc._ClientSessionShopBought[pid]) or 0, CATALOG_LIMITS[pid] or 999999)
                sync(self)
                return
            end
            if CATALOG_LIMITS[pid] then
                local nowClock = (UGCGameSystem and UGCGameSystem.GetTimeSeconds and UGCGameSystem.GetTimeSeconds(self)) or (os and os.clock and os.clock()) or 0
                local sig = tostring(pid) .. "_" .. tostring(count)
                if s.lastBuySig == sig and nowClock - (s.lastBuyAt or -1) < 0.25 then
                    return
                end
                s.lastBuySig, s.lastBuyAt = sig, nowClock
                local bought = math.max(1, math.floor(tonumber(count) or 1))
                local bumpKey = tostring(pid)
                local bump = pc._ClientShopLimitBumps and pc._ClientShopLimitBumps[bumpKey]
                local bumpAt = bump and tonumber(bump.at) or -1
                local clockOs = (os and os.clock and os.clock()) or nowClock
                if bump and bump.delta and bump.delta >= bought and (clockOs - bumpAt) >= 0 and (clockOs - bumpAt) < 2.0 then
                    bump.delta = bump.delta - bought
                    if bump.delta <= 0 then pc._ClientShopLimitBumps[bumpKey] = nil end
                else
                    pc._ClientSessionShopBought = pc._ClientSessionShopBought or {}
                    local base = getMemoryLimitUsed(pc, pid)
                    pc._ClientSessionShopBought[pid] = base + bought
                end
            end
            sync(self)
        end
        if UGCCommoditySystem and UGCCommoditySystem.BuyUGCCommodityResultDelegate then
            s.onBuyCommodity = function(_, resultOrSucceeded, playerKey, _, count, _, productId)
                if self._shopState ~= s or s.closing then return end
                local pc = STExtraGameplayStatics.GetFirstPlayerController(self)
                local myKey = pc and (pc.PlayerKey or (UGCGameSystem.GetPlayerKeyByPlayerController and UGCGameSystem.GetPlayerKeyByPlayerController(pc)))
                if myKey and playerKey and tonumber(myKey) ~= tonumber(playerKey) then return end
                local pid = tonumber(productId)
                if not pid or not MANAGED_PRODUCTS[pid] then return end
                local isOk = resultOrSucceeded == true or resultOrSucceeded == 0
                local isLimitCode = resultOrSucceeded == 9960752
                if isOk then
                    markLimitHit(pid, count, false)
                    if s.itemPopup and s.itemBuyPendingPid and pid == s.itemBuyPendingPid then
                        s.itemBuyPendingPid = nil
                        Shop.Close(self, "ItemPurchased")
                    end
                elseif isLimitCode then
                    markLimitHit(pid, count, true)
                end
            end
            pcall(function() UGCCommoditySystem.BuyUGCCommodityResultDelegate:Add(s.onBuyCommodity, self) end)
        end
        if UGCGamePartSystem and UGCGamePartSystem.GetGamePartGlobalActor then
            local okMgr, mgr = pcall(UGCGamePartSystem.GetGamePartGlobalActor, "CommodityOperationManager")
            if okMgr and mgr and mgr.BuyProductResultDelegate then
                s.opManager = mgr
                s.onBuyProductResult = function(_, res)
                    if self._shopState ~= s or s.closing or type(res) ~= "table" then return end
                    local pc = STExtraGameplayStatics.GetFirstPlayerController(self)
                    local myKey = pc and (pc.PlayerKey or (UGCGameSystem.GetPlayerKeyByPlayerController and UGCGameSystem.GetPlayerKeyByPlayerController(pc)))
                    if myKey and res.PlayerKey and tonumber(myKey) ~= tonumber(res.PlayerKey) then return end
                    local reachVal = (EPurchaseValidationResult and EPurchaseValidationResult.ReachLimit) or 100
                    local pid = tonumber(res.ProductID)
                    if pid and res.bSucceeded == false and tonumber(res.Validation) == tonumber(reachVal) then
                        markLimitHit(pid, res.Num, true)
                    end
                end
                pcall(function() mgr.BuyProductResultDelegate:Add(s.onBuyProductResult, self) end)
            end
        end
        pcall(function() FullScreenHudGuard.Enter("Shop") end)
        return "入场券模式=" .. tostring(voucherMode)
    end)
    if not ok then Shop.Unbind(self) end
    return ok
end

--- 只在空闲时展示服务端已匹配的推荐，每次只展示一个。
function Shop.Offer(self, id)
    return guard(self,"Offer",function()
        local s = checked(self._shopState)
        if s.selected or s.dialog or s.busy or s.closing or s.voucher then return "跳过正在操作的页面" end
        for i,item in ipairs(listing(1,1)) do
            if item.id == id and item.reason then
                s.promo=true
                s.tab,s.page,s.filter = 1,math.ceil(i/6),1
                render(self)
                detail(self,item)
                return id
            end
        end
        return "找不到推荐项"
    end)
end

--- 直接弹出指定商品编号的标准购买弹窗（例如升星碎片不足直购万能星魂碎片）。
function Shop.OpenProduct(self, productID, wantedQty, itemHint)
    return guard(self, "OpenProduct", function()
        local s = checked(self._shopState)
        if s.closing or s.voucher then return "跳过正在关闭或券模式页面" end
        if s.dialog then dismiss(self) end
        local targetID = tonumber(productID)
        if not targetID then return "商品编号无效" end
        local foundTab, foundIndex, foundItem = nil, nil, nil
        for _, tab in ipairs({2, 1, 3, 4}) do
            for i, item in ipairs(listing(tab, 1)) do
                if item.id == targetID then
                    foundTab, foundIndex, foundItem = tab, i, item
                    break
                end
            end
            if foundItem then break end
        end
        if not foundItem then return "找不到目标商品 " .. tostring(productID) end
        s.promo = false
        s.popup = true
        s.itemPopup = true
        s.itemHint = itemHint
        s.itemBuyPendingPid = nil
        s.tab, s.page, s.filter = foundTab, math.ceil(foundIndex / 6), 1
        render(self)
        detail(self, foundItem, wantedQty)
        if FullScreenHudGuard and FullScreenHudGuard.IsActive and FullScreenHudGuard.IsActive() then
            attachOverlaySlot(self)
        end
        return targetID
    end)
end

return Shop
