-- RebornUI · v5 / 双栏交接稿。正式界面只发查询和普通转生请求，实际验证与扣除在服务端。
-- 入口 Script/Blueprint/Prefabs/UI/Reborn/RebornUI.lua；不得向此处加入网页体验数据。
local RebornSystem = require("Script.Common.Utils.RebornSystem")
local RebornConfig = require("Script.Common.Utils.RebornConfig")

local RebornUI = {}
local MenuRouter = require("Script.Common.UI.PetMenuRouter")
local Supply = require("Script.Common.UI.PetSupplyPrompt")

local LOG_PREFIX = "【RebornUI+"

local okCurrency, CurrencyFormatter = pcall(require, "Script.Common.Utils.CurrencyFormatter")

-- 原生 WidgetTree 对照表；设计坐标 1920×1080。入口与宿主可按原接口读取。
RebornUI.CONTROLS = {}
for i,r in ipairs({
    {"Img_Frame","Image",0,0,1920,1080,0},
    {"Txt_Title","TextBlock",821,29,392,92,42},
    {"Btn_Close","Button",1772,15,135,132,0},
    {"Txt_Mode","TextBlock",55,30,155,55,23},
    {"Btn_Refresh","Button",55,23,158,70,0},
    {"Btn_Help","Button",1555,614,290,161,0},
    {"Txt_Roster","TextBlock",365,280,97,65,19},
    {"Txt_PetCount","TextBlock",396,341,167,77,28},
    {"Txt_PetName","TextBlock",358,198,222,77,27},
    {"Txt_Quality","TextBlock",467,280,97,65,19},
    {"Img_PetPortrait","Image",115,165,240,240,0},
    {"Btn_Prev","Button",360,274,102,73,0},
    {"Btn_Next","Button",462,274,112,73,0},
    {"Txt_Level","TextBlock",602,183,298,65,26},
    {"Txt_RebornCount","TextBlock",1515,172,306,87,34},
    {"Txt_Experience","TextBlock",0,0,1,1,0},
    {"Img_LevelBarFill","Image",624.7,250,244.6,18,0},
    {"Txt_BoostTitle","TextBlock",913,461,253,74,33},
    {"Txt_BoostInfo","TextBlock",1598,530,217,59,25},
    {"Txt_CaptionGold","TextBlock",0,0,1,1,0},
    {"Txt_MultGold","TextBlock",725,547,166,79,30},
    {"Txt_NextGold","TextBlock",0,0,1,1,0},
    {"Txt_CaptionExp","TextBlock",0,0,1,1,0},
    {"Txt_MultExp","TextBlock",1012,547,166,79,30},
    {"Txt_NextExp","TextBlock",0,0,1,1,0},
    {"Txt_CaptionCP","TextBlock",0,0,1,1,0},
    {"Txt_MultCP","TextBlock",1323,547,159,79,30},
    {"Txt_NextCP","TextBlock",0,0,1,1,0},
    {"Txt_NextUnlock","TextBlock",1542,803,319,55,20},
    {"Txt_Requirements","TextBlock",617,287,204,60,28},
    {"Txt_NextTag","TextBlock",1208,685,257,71,33},
    {"Txt_LabelLevel","TextBlock",1665,399,154,68,32},
    {"Txt_HaveLevel","TextBlock",0,0,1,1,0},
    {"Txt_RequiredLevel","TextBlock",630,354,274,75,35},
    {"Txt_CheckLevel","TextBlock",0,0,1,1,0},
    {"Txt_LabelGold","TextBlock",1659,632,167,69,31},
    {"Txt_HaveGold","TextBlock",0,0,1,1,0},
    {"Txt_GoldCost","TextBlock",1061,342,163,83,29},
    {"Txt_CheckGold","TextBlock",0,0,1,1,0},
    {"Txt_LabelCrystal","TextBlock",1649,700,191,54,24},
    {"Txt_HaveCrystal","TextBlock",0,0,1,1,0},
    {"Txt_CrystalCost","TextBlock",1360,342,119,83,35},
    {"Txt_CheckCrystal","TextBlock",0,0,1,1,0},
    {"Txt_KeepTalisman","TextBlock",1553,293,274,81,34},
    {"Txt_KeepHint","TextBlock",1584,466,234,66,26},
    {"Img_KeepOff","Image",1588,633,72,72,0},
    {"Img_KeepOn","Image",1588,397,72,72,0},
    {"Btn_Keep","Button",1555,382,290,230,0},
    {"Txt_LevelLabel","TextBlock",670,685,255,71,33},
    {"Txt_BeforeLv","TextBlock",626,758,347,87,35},
    {"Txt_AfterLv","TextBlock",1170,758,341,87,37},
    {"Btn_Reborn","Button",777,887,621,157,0},
    {"Txt_RebornBtn","TextBlock",996,915,325,91,43},
    {"Txt_Tips","TextBlock",626,852,880,42,18},
    {"Img_Select01","Image",79.2,455.6,156.2,133,0},
    {"Img_Pet01","Image",102.30000000000001,464.6,110,110,0},
    {"Txt_Pet01","TextBlock",0,0,1,1,0},
    {"Img_Tick01","Image",0,0,1920,1080,0},
    {"Btn_Cell01","Button",79.2,455.6,156.2,130,0},
    {"Img_Select02","Image",243.4,455.6,156.2,133,0},
    {"Img_Pet02","Image",266.5,464.6,110,110,0},
    {"Txt_Pet02","TextBlock",0,0,1,1,0},
    {"Img_Tick02","Image",923,196,561,40,0},
    {"Btn_Cell02","Button",243.4,455.6,156.2,130,0},
    {"Img_Select03","Image",407.6,455.6,156.2,133,0},
    {"Img_Pet03","Image",430.70000000000005,464.6,110,110,0},
    {"Txt_Pet03","TextBlock",0,0,1,1,0},
    {"Img_Tick03","Image",0,0,1,1,0},
    {"Btn_Cell03","Button",407.6,455.6,156.2,130,0},
    {"Img_Select04","Image",79.2,588.6,156.2,133,0},
    {"Img_Pet04","Image",102.30000000000001,597.6,110,110,0},
    {"Txt_Pet04","TextBlock",0,0,1,1,0},
    {"Img_Tick04","Image",0,0,1,1,0},
    {"Btn_Cell04","Button",79.2,588.6,156.2,130,0},
    {"Img_Select05","Image",243.4,588.6,156.2,133,0},
    {"Img_Pet05","Image",266.5,597.6,110,110,0},
    {"Txt_Pet05","TextBlock",0,0,1,1,0},
    {"Img_Tick05","Image",0,0,1,1,0},
    {"Btn_Cell05","Button",243.4,588.6,156.2,130,0},
    {"Img_Select06","Image",407.6,588.6,156.2,133,0},
    {"Img_Pet06","Image",430.70000000000005,597.6,110,110,0},
    {"Txt_Pet06","TextBlock",0,0,1,1,0},
    {"Img_Tick06","Image",0,0,1,1,0},
    {"Btn_Cell06","Button",407.6,588.6,156.2,130,0},
    {"Img_Select07","Image",79.2,721.6,156.2,133,0},
    {"Img_Pet07","Image",102.30000000000001,730.6,110,110,0},
    {"Txt_Pet07","TextBlock",0,0,1,1,0},
    {"Img_Tick07","Image",0,0,1,1,0},
    {"Btn_Cell07","Button",79.2,721.6,156.2,130,0},
    {"Img_Select08","Image",243.4,721.6,156.2,133,0},
    {"Img_Pet08","Image",266.5,730.6,110,110,0},
    {"Txt_Pet08","TextBlock",0,0,1,1,0},
    {"Img_Tick08","Image",0,0,1,1,0},
    {"Btn_Cell08","Button",243.4,721.6,156.2,130,0},
    {"Img_Select09","Image",407.6,721.6,156.2,133,0},
    {"Img_Pet09","Image",430.70000000000005,730.6,110,110,0},
    {"Txt_Pet09","TextBlock",0,0,1,1,0},
    {"Img_Tick09","Image",0,0,1,1,0},
    {"Btn_Cell09","Button",407.6,721.6,156.2,130,0},
    {"Img_Select10","Image",79.2,854.6,156.2,133,0},
    {"Img_Pet10","Image",102.30000000000001,863.6,110,110,0},
    {"Txt_Pet10","TextBlock",0,0,1,1,0},
    {"Img_Tick10","Image",0,0,1,1,0},
    {"Btn_Cell10","Button",79.2,854.6,156.2,130,0},
    {"Img_Select11","Image",243.4,854.6,156.2,133,0},
    {"Img_Pet11","Image",266.5,863.6,110,110,0},
    {"Txt_Pet11","TextBlock",0,0,1,1,0},
    {"Img_Tick11","Image",0,0,1,1,0},
    {"Btn_Cell11","Button",243.4,854.6,156.2,130,0},
    {"Img_Select12","Image",407.6,854.6,156.2,133,0},
    {"Img_Pet12","Image",430.70000000000005,863.6,110,110,0},
    {"Txt_Pet12","TextBlock",0,0,1,1,0},
    {"Img_Tick12","Image",0,0,1,1,0},
    {"Btn_Cell12","Button",407.6,854.6,156.2,130,0},
    {"Btn_ModalMask","Button",0,0,1920,1080,0},
    {"Img_Modal","Image",580,270,760,540,0},
    {"Btn_ModalBody","Button",580,270,760,540,0},
    {"Txt_ModalTitle","TextBlock",625,299,670,66,26},
    {"Txt_ModalLine1","TextBlock",644,395,631,52,17},
    {"Txt_ModalLine2","TextBlock",644,448,631,52,17},
    {"Txt_ModalLine3","TextBlock",644,501,631,52,17},
    {"Txt_ModalLine4","TextBlock",644,554,631,52,17},
    {"Txt_Cancel","TextBlock",632,683,307,56,20},
    {"Txt_Confirm","TextBlock",978,683,307,56,20},
    {"Btn_Cancel","Button",632,669,307,85,0},
    {"Btn_Confirm","Button",978,669,307,85,0},
}) do
    RebornUI.CONTROLS[i]={Name=r[1], Type=r[2], X=r[3], Y=r[4], W=r[5], H=r[6], FontSize=r[7]}
end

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
    return (string.format("×%.2f",n):gsub("0$",""))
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
        ProgressPercent = percent, -- 兼容原接口：这是需求等级进度；实际经验条使用 ExperiencePercent。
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
            KeepTalisman = "使用转生保级符（少扣 " .. tostring(math.floor(RebornConfig.KEEP_LEVEL_RATIO * 100)) .. "% 等级）",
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
    if okGet and found ~= nil then return found end
    -- 与 OpenShop 一致：模板树已有控件、自动生成变量尚未注册时也能按名称查找。
    local okTree, child = pcall(function()
        return widget.WidgetTree:FindWidget(name)
    end)
    if okTree then return child end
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

-- 保留原有独立 API，不创建按钮或从本页调用。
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


-- 双栏正式界面：只显示客户端可见数据。次数先向服务端同步；界面没有任何本地结算路径。
local function trace(s)
    if ugcprint then ugcprint("[RebornUI] " .. tostring(s)) end
end

local function try(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if ok then return v end
    return nil
end

local function field(obj, key)
    if obj == nil then return nil end
    return try(function() return obj[key] end)
end

local function set(widget, key, data)
    return SetTextByName(widget, "Txt_" .. key, tostring(data or ""))
end

local function shown(widget, name, yes)
    local target = FindWidget(widget, name)
    if target then
        local visible = name:sub(1,4) == "Btn_" and 0 or 3
        pcall(function() target:SetVisibility(yes and visible or 1) end)
    end
end

local function tone(widget, key, status)
    local target = FindWidget(widget, "Txt_" .. key)
    if not target then return end
    local c = status == nil and {R=.24,G=.14,B=.06,A=1}
        or status and {R=.023,G=.18,B=.046,A=1} or {R=.48,G=.051,B=.015,A=1}
    pcall(function() target:SetColorAndOpacity({SpecifiedColor=c,ColorUseRule=0}) end)
end

local function expBar(widget, ratio)
    local bar = FindWidget(widget, "Img_LevelBarFill")
    local slot = try(field(WidgetLayoutLibrary, "SlotAsCanvasSlot"), bar)
        or try(field(UGCWidgetUtility, "SlotAsCanvasSlot"), bar)
        or field(bar, "Slot")
    local visible = false
    if bar and slot and ratio > 0 then
        visible = pcall(function() slot:SetSize({X=244.6*math.min(1, ratio),Y=18}) end)
    end
    shown(widget, "Img_LevelBarFill", visible)
end

local function turnBar(widget, count)
    local b=FindWidget(widget,"Img_Tick02")
    local slot=try(field(WidgetLayoutLibrary,"SlotAsCanvasSlot"),b) or field(b,"Slot")
    local x=math.max(0,math.min(1,(count or 0)/RebornConfig.MAX_TIMES))
    shown(widget,"Img_Tick02",x>0 and slot and pcall(function() slot:SetSize({X=561*x,Y=40}) end))
end

local function attr(obj, key)
    if not obj or not UGCAttributeSystem then return nil end
    local val = try(UGCAttributeSystem.GetGameAttributeValue, obj, key)
    if type(val) == "number" and val == val and val >= 0 and val < math.huge then return val end
    return nil
end

local function item(owner, id)
    if not owner or not UGCBackpackSystemV2 then return nil end
    local n = try(UGCBackpackSystemV2.GetItemCountV2, owner, id)
    if type(n) == "number" and n >= 0 and n < math.huge then return math.floor(n) end
    return nil
end

-- 数量只来自已成功返回的同宠物服务端快照。nil 不代表 0。
local function knownNumber(n,whole)
    if type(n)~="number" or n~=n or n<0 or n>=math.huge or (whole and n~=math.floor(n)) then return nil end
    return n
end

local requests=setmetatable({},{__mode="k"})
local serial=0
local function beginRequest(widget,pet,kind,send,...)
    if not widget or not pet then return false end
    serial=serial%2147483647+1
    local q={pet=pet,id=serial,kind=kind}
    requests[widget]=q
    local sent=try(send,RebornUI.GetLocalPC(),pet,...)
    if sent~=true and requests[widget]==q then
        q.done=true
    end
    return sent==true
end

local function ask(widget,pet)
    return beginRequest(widget,pet,"query",function(pc,p)
        return RebornSystem.RequestQuery(pc,p,requests[widget].id)
    end)
end

local function submit(widget,pet,keep)
    return beginRequest(widget,pet,"reborn",function(pc,p)
        return RebornSystem.RequestReborn(pc,p,keep,requests[widget].id)
    end)
end

local function valid(actor)
    return actor ~= nil and UGCObjectUtility and try(UGCObjectUtility.IsObjectValid, actor) == true
end

local function firstText(...)
    for i=1,select("#", ...) do
        local v=select(i,...)
        if type(v) == "string" and v ~= "" and v ~= "None" then return v end
    end
end

-- 不把显示顺序当成仓位索引。头像、昵称和品质必须属于同一只真实 Actor。
local PetRoster = require("Script.UI.Entry.PetEntryUI")
local function collect()
    local list,index=PetRoster.OwnedList(nil,true),{}
    for i,d in ipairs(list) do index[d.actor]=i end
    return list,index
end

local function image(widget,name,item)
    local w=FindWidget(widget,name)
    if not w then return end
    if item then
        pcall(function()
            w:SetRenderOpacity(1)
            w:SetColorAndOpacity({R=1,G=1,B=1,A=1})
        end)
    end
    if not PetRoster.PaintIcon(w,item) and item then
        widget.RBRetryImages=true
    end
end

-- 消耗区两列共用四行，保留原中心点。固定 WrapTextAt 会把余额单位挤进需用行。
local function materialText(widget,key,text,scale)
    local label=FindWidget(widget,"Txt_"..key)
    if not label then return end
    pcall(function() label:SetWrapTextAt(0) end)
    pcall(function() label:SetRenderScale({X=scale,Y=scale}) end)
    pcall(function() label:SetText(text) end)
end

-- 所有中心点使用 1920×1080 设计坐标；按实际文字高度收紧原来的高空白槽。
local function layout(widget)
    local centers={
        Title={1010,76,380,66},Mode={133,57,142,38},
        PetName={469,220,220,46},PetCount={480,379,158,46},
        Level={750,214,284,44},RebornCount={1668,211,304,54},
        Requirements={719,317,218,46},RequiredLevel={767,381,278,54},
        CaptionGold={1149,341,180,28},HaveGold={1149,374,183,30},GoldCost={1149,407,183,30},CheckGold={1149,436,170,24},
        CaptionExp={1443,341,143,28},HaveCrystal={1443,374,143,30},CrystalCost={1443,407,143,30},CheckCrystal={1443,436,143,24},
        BoostTitle={1040,500,274,52},KeepTalisman={1690,337,274,54},
        MultGold={810,586,164,48},MultExp={1105,586,164,48},MultCP={1400,586,164,48},
        LevelLabel={798,718,344,52},NextTag={1338,718,344,52},
        BeforeLv={798,796,344,56},AfterLv={1338,796,344,58},
        RebornBtn={1152,970,328,68},Tips={1068,873,880,30},
        NextUnlock={1736,807,198,31},CaptionCP={1736,842,198,31},CheckLevel={1736,876,198,28},KeepHint={1702,500,240,44},
        BoostInfo={1702,560,218,42},LabelLevel={1742,435,170,52},
        LabelGold={1742,672,180,50},LabelCrystal={1742,729,210,40},
        ModalTitle={960,329,670,47},Cancel={788,712,300,42},Confirm={1132,712,300,42}
    }
    for i=1,4 do centers["ModalLine"..i]={960,360+53*i,612,40} end
    for key,p in pairs(centers) do
        local text=FindWidget(widget,"Txt_"..key)
        if text then
            pcall(function()
                text.Slot:SetAlignment({X=.5,Y=.5})
                text.Slot:SetPosition({X=p[1],Y=p[2]})
                text.Slot:SetSize({X=p[3],Y=p[4]})
            end)
            -- 水平居中沿用蓝图的 Center，槽位中心与底图对齐。
        end
    end
    set(widget,"BoostTitle","转生倍率")
    set(widget,"Requirements","本次消耗")
    materialText(widget,"CaptionGold","金币",0.87)
    materialText(widget,"CaptionExp","转生晶石",0.87)
    set(widget,"KeepTalisman","转生保级符")
end

local function roster(widget)
    widget.RBRetryImages=false
    local pets=widget.RBPets or {}
    local selected=widget.RBIndex or 1
    local start=math.floor((selected-1)/12)*12
    local it=pets[selected]
    local many=#pets>12
    for _,n in ipairs({"Btn_Prev","Btn_Next","Txt_Roster","Txt_Quality"}) do shown(widget,n,many) end
    set(widget,"PetName",it and it.name or "暂无宠物")
    set(widget,"PetCount",many and ((math.floor(start/12)+1).." / "..math.ceil(#pets/12)) or #pets.." 只")
    image(widget,"Img_PetPortrait",it)
    for n=1,12 do
        local suffix=string.format("%02d",n)
        local d=pets[start+n]
        image(widget,"Img_Pet"..suffix,d)
        shown(widget,"Img_Select"..suffix,d and start+n==selected)
        shown(widget,"Btn_Cell"..suffix,d~=nil)
    end
end

-- 只预告已投入服务端计算的基础倍率，不把未落地跨系统解锁或旧宠跳转当作奖励。
local function quote(widget, pet)
    if not valid(pet) then return nil end
    local v=RebornUI.BuildView(pet)
    local xp=attr(pet,RebornConfig.EXP_ATTR)
    local cap=attr(pet,RebornConfig.EXP_MAX_ATTR)
    v.ExperiencePercent=(xp and cap and cap>0) and math.min(1,xp/cap) or 0
    local balances=(widget.RBReady==pet and not widget.RBPending and widget.RBBalances) or {}
    -- 金币余额已扣除服务端精度差额，不能与未复制的新旧本机属性再混算。
    -- 转生晶石只认服务器材料账本；保级符只认已核实的服务器背包数。
    v.Gold=knownNumber(balances.Gold)
    v.Crystal=knownNumber(balances.Crystal,true)
    v.KeepCount=knownNumber(balances.Keep,true)
    v.Keep=widget.UseKeepLevelTalisman==true
    v.After=v.Level
    if not v.IsMax and v.Level>=v.RequiredLevel then
        v.After=RebornConfig.GetLevelAfter(v.Level,v.RequiredLevel,v.Keep)
    end
    if widget.RBLevelSync and v.Level~=widget.RBLevelSync then v.Reason="等级同步中，请稍候"
    elseif widget.RBPending then v.Reason="转生请求处理中，请稍候"
    elseif widget.RBReady~=pet then v.Reason="转生数据尚未同步，请刷新"
    elseif v.IsMax then v.Reason="已达转生上限"
    elseif v.Level<v.RequiredLevel then v.Reason="还差 "..(v.RequiredLevel-v.Level).." 级"
    elseif not v.Gold or (not v.Crystal and v.CrystalCost>0) then v.Reason="材料数据未同步，请刷新"
    elseif v.Gold<v.GoldCost then v.Reason="还差 "..RebornUI.FormatGold(v.GoldCost-v.Gold).." 金币"
    elseif (v.Crystal or 0)<v.CrystalCost then v.Reason="还差 "..(v.CrystalCost-v.Crystal).." 枚转生晶石"
    elseif v.Keep and v.KeepCount==nil then v.Reason="保级符数量未同步，可不使用"
    elseif v.Keep and v.KeepCount==0 then v.Reason="保级符不足，可不使用"
    end
    v.CanReborn=v.Reason==nil
    return v
end


local function level(n) return n and ("Lv."..tostring(math.floor(n))) or "—" end
-- 按 21 号字估算整行宽度，给两侧图标和加号留白。长数值只缩放显示，不截断精度。
local function amountScale(text,width)
    local _,wide=text:gsub("[\194-\244]","")
    local _,digits=text:gsub("%d","")
    local _,narrow=text:gsub("[ .]","")
    return math.min(0.76,width/math.max(1,wide*28+digits*16+narrow*8))
end

local function material(widget,row,have,need,fmt,unit,visible,width)
    local ready=have~=nil
    local enough=ready and need~=nil and have>=need
    local held="持有 "..(ready and fmt(have)..unit or (visible and "同步中" or "—"))
    local cost="需用 "..(need~=nil and fmt(need)..unit or "—")
    local status=need==nil and "无需消耗" or need==0 and "本次无需" or not ready and "待同步" or enough and "充足" or "不足"
    if width then
        materialText(widget,row[1],held,amountScale(held,width))
        materialText(widget,row[2],cost,amountScale(cost,width))
        materialText(widget,row[3],status,0.88)
    else
        -- 右侧保级符沿用原有排版。
        set(widget,row[1],held)
        set(widget,row[2],cost)
        set(widget,row[3],status)
    end
    local ok=nil
    if need~=nil and need>0 and ready then ok=enough end
    tone(widget,row[1],ok)
    tone(widget,row[3],ok)
    for i=1,3 do shown(widget,"Txt_"..row[i],i<3 or visible) end
end

local function showMaterials(widget,v)
    local live=v~=nil and not v.IsMax
    material(widget,{"HaveGold","GoldCost","CheckGold"},v and v.Gold,live and v.GoldCost or nil,RebornUI.FormatGold,"",v~=nil,132)
    material(widget,{"HaveCrystal","CrystalCost","CheckCrystal"},v and v.Crystal,live and v.CrystalCost or nil,tostring," 枚",v~=nil,134)
    local need=live and (v.Keep and 1 or 0) or nil
    material(widget,{"NextUnlock","CaptionCP","CheckLevel"},v and v.KeepCount,need,tostring," 张",v~=nil)
    if live and not v.Keep then
        set(widget,"CheckLevel",v.KeepCount==nil and "可选 · 待同步" or "可选 · 未使用")
    end
    shown(widget,"Txt_CaptionGold",true)
    shown(widget,"Txt_CaptionExp",true)
    shown(widget,"Img_Tick03",true) -- 原隐藏备用槽专用于保级符，蓝图绑定真实图标。
end
-- 交接稿的勾选框是两个独立选项，不在客户端推测角色资源。
local function keepLabels(widget,v)
    local ratio=RebornConfig.KEEP_LEVEL_RATIO
    set(widget,"KeepHint","少扣 "..math.floor(100*ratio).."%")
    local required=v and not v.IsMax and v.RequiredLevel
    set(widget,"BoostInfo",required and ("扣 "..RebornConfig.GetLevelCost(required,true).." 级") or "—")
    set(widget,"LabelCrystal",required and ("扣 "..required.." 级") or "—")
    shown(widget,"Img_KeepOn",v and v.Keep)
    shown(widget,"Img_KeepOff",not (v and v.Keep))
end

-- 只复用标题栏和原有轮询，不创建遮罩或第二个计时器。
-- 与底部条件提示分开：查询回包和属性同步不会提前抹掉成功回执。
local receipts=setmetatable({},{__mode="k"})
local function clearReceipt(widget)
    local r=receipts[widget]
    receipts[widget]=nil
    if r and r.ticks then set(widget,"Title",r.title) end
end

local function showReceipt(widget,r,count,lv)
    if not r or not widget.RBTimer then return false end
    local title=FindWidget(widget,"Txt_Title")
    r.title=firstText(try(field(title,"GetText"),title)) or "宠物转生"
    if not set(widget,"Title","转生成功") then return false end
    r.ticks=8 -- 复用 0.5 秒刷新周期，约 4 秒后恢复页名。
    r.summary="第 "..count.." 转  ·  "..level(r.before).." → "..level(lv)
    return true
end

function RebornUI.ApplyView(widget,view)
    if not widget then return 0 end
    local v=view
    if v and not v.After then v=quote(widget,v.Pet) end
    keepLabels(widget,v)
    showMaterials(widget,v)
    turnBar(widget,v and v.Count)
    if not v then
        for _,s in ipairs({"RebornCount","Level","RequiredLevel","BeforeLv","AfterLv","MultGold","MultExp","MultCP"}) do set(widget,s,"—") end
        set(widget,"Tips","暂无可用宠物，可尝试刷新")
        set(widget,"RebornBtn","暂无宠物")
        expBar(widget,0)
        return 0
    end
    local receipt=receipts[widget]
    local confirmed=receipt and receipt.ticks and receipt.pet==v.Pet and receipt or nil
    local displayedLevel=widget.RBLevelSync or v.Level
    set(widget,"Level","当前 "..level(displayedLevel))
    set(widget,"RebornCount","转 "..v.Count.." / "..RebornConfig.MAX_TIMES)
    expBar(widget,widget.RBLevelSync and 0 or v.ExperiencePercent)
    set(widget,"RequiredLevel",v.IsMax and "已满转" or level(v.RequiredLevel))
    tone(widget,"RequiredLevel",v.IsMax or v.Level>=v.RequiredLevel)
    for _,k in ipairs({"Gold","Exp","CP"}) do
        set(widget,"Mult"..k,RebornUI.FormatMultiplier(v[k.."Multiplier"]))
    end
    set(widget,"BeforeLv",level(confirmed and confirmed.before or displayedLevel))
    set(widget,"AfterLv",confirmed and level(confirmed.after) or (not v.IsMax and v.Level<v.RequiredLevel and "—" or level(v.After)))
    set(widget,"RebornBtn",v.IsMax and "已达上限" or widget.RBPending and "处理中" or v.Reason and "查看条件" or "立即转生")
    set(widget,"Tips",confirmed and confirmed.summary or v.Reason or ("实际扣 "..(v.Level-v.After).." 级，当前经验清零"))

    return #RebornUI.CONTROLS
end

function RebornUI.Refresh(widget,pet)
    if not widget then return nil end
    local p=pet or widget.RebornPet
    local v=quote(widget,p)
    RebornUI.ApplyView(widget,v)
    return v
end

local function dismiss(widget)
    widget.RBDialog=nil
    for _,name in ipairs({"Btn_ModalMask","Img_Modal","Btn_ModalBody","Txt_ModalTitle","Txt_Cancel","Txt_Confirm","Btn_Cancel","Btn_Confirm"}) do
        shown(widget,name,false)
    end
    for i=1,4 do shown(widget,"Txt_ModalLine"..i,false) end
end

local function modal(widget,title,lines,plan)
    widget.RBDialog=plan or {readOnly=true}
    -- 先更新所有文字再一次呈现，不使遮罩、旧文案和按钮在切换状态时闪烁。
    set(widget,"ModalTitle",title)
    local emphasis=nil
    if not plan or plan.supply then emphasis=false end
    tone(widget,"ModalTitle",emphasis)
    for i=1,4 do
        set(widget,"ModalLine"..i,lines[i] or "")
    end
    tone(widget,"ModalLine4",emphasis)
    set(widget,"Cancel",plan and "取消" or "返回")
    local buy=plan and plan.supply
    set(widget,"Confirm",buy and (buy.block and "刷新材料" or "确认购买") or plan and "确认转生" or "知道了")
    for _,name in ipairs({"Btn_ModalMask","Img_Modal","Btn_ModalBody","Txt_ModalTitle","Txt_Cancel","Txt_Confirm","Btn_Cancel","Btn_Confirm"}) do
        shown(widget,name,true)
    end
    for i=1,4 do shown(widget,"Txt_ModalLine"..i,lines[i]~=nil and lines[i]~="") end
end

local function choose(widget,i)
    if widget.RBPending or widget.RBDialog then return end
    local pets=widget.RBPets or {}
    local d=pets[i]
    if not d then return end
    clearReceipt(widget)
    widget.RBBalances=nil
    widget.RBImageAttempts=0
    widget.RBIndex=i
    widget.RBLevelSync=nil
    widget.RebornPet=d.actor
    widget.RBReady=nil
    widget.UseKeepLevelTalisman=false
    roster(widget)
    local v=RebornUI.Refresh(widget)
    if not v then set(widget,"Tips","宠物不可用，请刷新");return end
    if not ask(widget,d.actor) then
        set(widget,"Tips","转生数据请求失败，请刷新")
    end
    return v
end

-- 保级符可选。仅响应玩家明确尝试使用或已勾选后库存减少，不自动选中、购买或转生。
local function keepOffer(widget,v)
    if not v or v.IsMax or widget.RBReady~=v.Pet or widget.RBLevelSync
        or v.KeepCount==nil then
        set(widget,"Tips","保级符数量未同步，请刷新")
        return
    end
    local q=Supply.Quote(RebornConfig.ITEM_KEEP_LEVEL,v.KeepCount,1)
    modal(widget,"转生保级符不足",{
        "转生保级符 · 当前持有 "..v.KeepCount.." 张 / 需要 1 张",
        "可选：不使用也能转生，等级门槛不变",
        q.block or q.price,
        q.block and "可刷新材料后重试，或返回" or "购买后到账，请重新选择是否保级"
    },{supply=q,Pet=v.Pet,Count=v.Count})
end

local function preview(widget)
    if widget.RBPending or widget.RBDialog then return end
    clearReceipt(widget)
    local p=widget.RebornPet
    local v=RebornUI.Refresh(widget)
    if not v then set(widget,"Tips","请先选择宠物");return end
    if v.IsMax then set(widget,"Tips","已达转生上限");return end
    local d=widget.RBPets[widget.RBIndex]
    if not d or d.actor~=p then return end
    if Supply.Busy(RebornUI.GetLocalPC()) then set(widget,"Tips","正在等待购买结果");return end
    if v.Keep and v.KeepCount==0 then keepOffer(widget,v);return end
    local turn=d.name.." · 第 "..(v.Count+1).." 转"
    if v.Reason then
        local line="可返回调整选择，或刷新核对材料"
        if widget.RBReady==p and not widget.RBLevelSync and v.Level>=v.RequiredLevel then
            if v.Gold and v.Gold<v.GoldCost then line="金币可通过宠物打工获得"
            elseif v.Crystal and v.Crystal<v.CrystalCost then line="转生晶石可在 11–13 区打工获得" end
        end
        modal(widget,"暂不可转生",{turn,v.Reason,line},nil)
        return
    end
    modal(widget,"确认转生",{
        turn,
        "金币 "..RebornUI.FormatGold(v.GoldCost).."   ·   转生晶石 "..v.CrystalCost.." 枚",
        level(v.Level).." → "..level(v.After).."   ·   经验清零",
        v.Keep and "额外用 1 张转生保级符" or "本次不使用转生保级符"
    },v)
end

-- 二次校验防止切宠、等级变化、保级状态变化或材料不足时错扣。实际扣费仍由服务端决定。
function RebornUI.OnClickReborn(widget,useKeepTalisman)
    if not widget or widget.RBPending then return false end
    local before=widget.RBDialog
    if not before then preview(widget);return false end
    dismiss(widget)
    if before.supply then
        local q=before.supply
        local pc=RebornUI.GetLocalPC()
        local v=quote(widget,widget.RebornPet)
        if not v or not widget.RBActive or v.Pet~=before.Pet or v.Count~=before.Count
            or widget.RBReady~=v.Pet or v.KeepCount~=0 or v.IsMax or q.block then
            if v and widget.RBActive then ask(widget,v.Pet) end
            set(widget,"Tips","请刷新材料后再确认")
            return false
        end
        local sent,why=Supply.Confirm(widget,q,function(paid)
            if not widget.RBActive or widget.RebornPet~=v.Pet or widget.RBPending then return end
            if paid then
                widget.UseKeepLevelTalisman=false
                widget.RBReady=nil
                widget.RBBalances=nil
                RebornUI.Refresh(widget)
                ask(widget,v.Pet)
                set(widget,"Tips","正在核对保级符，到账后请重新选择")
            else
                set(widget,"Tips",paid==nil and "订单状态待核实，请勿重复购买" or "未完成购买")
            end
        end)
        if not sent then set(widget,"Tips",why) end
        return false
    end
    if before.readOnly then return false end
    local v=RebornUI.Refresh(widget)
    local _,index=collect()
    if not v or v.Reason or not index[v.Pet] or before.Pet~=v.Pet or before.Count~=v.Count
        or before.Level~=v.Level or before.Keep~=v.Keep or before.After~=v.After
        or before.GoldCost~=v.GoldCost or before.CrystalCost~=v.CrystalCost
        or (useKeepTalisman~=nil and useKeepTalisman~=v.Keep) then
        set(widget,"Tips","宠物或材料发生变化，请重新确认")
        return false
    end
    receipts[widget]={pet=v.Pet,before=v.Level,expected=v.Count+1}
    widget.RBPending=v.Pet
    widget.RBWait=0
    RebornUI.Refresh(widget)
    local sent=submit(widget,v.Pet,v.Keep)
    if not sent then
        clearReceipt(widget)
        widget.RBPending=nil
        RebornUI.Refresh(widget)
        set(widget,"Tips","请求未发出，请刷新后重试")
    end
    trace("RequestReborn sent="..tostring(sent))
    return sent==true
end

function RebornUI.OnToggleKeepTalisman(widget,checked)
    if not widget or widget.RBPending or widget.RBDialog then return false end
    local v=quote(widget,widget.RebornPet)
    if not v or v.IsMax then return false end
    if receipts[widget] then clearReceipt(widget); RebornUI.Refresh(widget) end
    if checked==nil then checked=not widget.UseKeepLevelTalisman end
    if checked and v.KeepCount==nil then
        set(widget,"Tips","保级符数量未同步，请稍候")
        return false
    end
    if checked and v.KeepCount==0 then
        keepOffer(widget,v)
        return false
    end
    widget.UseKeepLevelTalisman=checked==true
    RebornUI.Refresh(widget)
    return widget.UseKeepLevelTalisman
end


function RebornUI.OnRebornResult(widget,pet,code,errText,count,levelValue,balances)
    if not widget or not widget.RBActive or not pet then return end
    local q=requests[widget]
    local id=balances and balances.RequestId
    if not q or q.done or pet~=q.pet or pet~=widget.RebornPet or id~=q.id then
        return id~=nil -- 过时回包不动界面、不打断本次转生，也不再飘旧提示。
    end
    if (q.kind=="query" and code==RebornSystem.RESULT_OK) or
       (q.kind=="reborn" and (code==RebornSystem.RESULT_QUERY or widget.RBPending~=pet)) then return true end
    if code==RebornSystem.RESULT_PENDING then
        if q.kind=="query" then
            q.done=true
            widget.RBReady=nil
            widget.RBBalances=nil
            RebornUI.Refresh(widget)
        end
        set(widget,"Tips",firstText(errText) or "转生正在核对存档，请勿重复提交")
        return true
    end
    local receipt=receipts[widget]
    local missingKeep=code==RebornSystem.RESULT_FAIL and widget.RBPending==pet
        and widget.UseKeepLevelTalisman and balances and tonumber(balances.Keep)==0
        and errText==RebornConfig.GetErrorText(RebornConfig.ERR.KEEP)
    if code==RebornSystem.RESULT_OK and receipt then
        if receipt.ticks or count<receipt.expected then return true end -- 重复/旧回包不能结束新请求。
    end
    q.done=true
    if q.kind=="reborn" then
        widget.RBPending=nil
        dismiss(widget)
    end
    if code==RebornSystem.RESULT_FAIL then
        clearReceipt(widget)
        widget.RBReady=nil
        widget.RBBalances=nil
        RebornUI.Refresh(widget)
        set(widget,"Tips",firstText(errText) or "转生失败，请刷新")
        if missingKeep then
            widget.RBBalances=balances
            widget.RBReady=pet
            local current=RebornUI.Refresh(widget)
            keepOffer(widget,current)
        end
        return true
    end
    widget.RBBalances=balances
    if balances then Supply.Observe(RebornUI.GetLocalPC(),RebornConfig.ITEM_KEEP_LEVEL,balances.Keep) end
    widget.RBReady=pet
    local presented=false
    if code==RebornSystem.RESULT_OK then
        widget.UseKeepLevelTalisman=false
        widget.RBLevelSync=tonumber(levelValue)
        if receipt and count==receipt.expected and receipt.pet==pet then
            receipt.after=widget.RBLevelSync
            presented=showReceipt(widget,receipt,count,receipt.after)
        end
        if not presented then clearReceipt(widget) end
    elseif code==RebornSystem.RESULT_QUERY and widget.RBLevelSync and RebornSystem.GetLevel(pet)==levelValue then
        widget.RBLevelSync=nil
    end
    RebornUI.Refresh(widget)
    if code==RebornSystem.RESULT_OK and not presented then
        set(widget,"Tips","转生成功 · 第 "..tostring(count).." 转")
    end
    trace("Result code="..tostring(code)..", count="..tostring(count))
    return presented
end

local function poll(widget)
    if not widget.RBActive then return end
    if widget.RBPending then
        widget.RBWait=(widget.RBWait or 0)+1
        if widget.RBWait>=20 then
            clearReceipt(widget)
            widget.RBPending=nil
            widget.RBReady=nil
            widget.RBBalances=nil
            -- 最近一次已超时，先核对服务端，不让迟到的结果消耗新的确认。
            local q=requests[widget]
            if q then q.done=true end
            RebornUI.Refresh(widget)
            set(widget,"Tips","请求未确认，请刷新核对，勿重复提交")
        end
        return
    end
    local p=widget.RebornPet
    if not p then return end
    if widget.RBRetryImages and (widget.RBImageAttempts or 0)<6 then
        widget.RBImageAttempts=(widget.RBImageAttempts or 0)+1
        local list,index=collect()
        if index[p] then widget.RBPets=list; widget.RBIndex=index[p]; roster(widget) end
    end
    if not valid(p) then
        clearReceipt(widget)
        widget.RBReady=nil
        widget.RebornPet=nil
        RebornUI.ApplyView(widget,nil)
        set(widget,"Tips","宠物已变化，请刷新")
        return
    end
    local r=receipts[widget]
    if r and r.ticks then
        r.ticks=r.ticks-1
        if r.ticks<=0 then
            clearReceipt(widget)
            RebornUI.Refresh(widget)
        end
    end
    local lv=RebornSystem.GetLevel(p)
    if widget.RBLevelSync and lv~=widget.RBLevelSync then
        if not receipts[widget] then set(widget,"Tips","等待服务端属性同步，可刷新核对") end
        widget.RBQueryTicks=(widget.RBQueryTicks or 0)+1
        if widget.RBQueryTicks>=10 then
            widget.RBQueryTicks=0
            ask(widget,p)
        end
        return
    end
    if widget.RBLevelSync then
        widget.RBLevelSync=nil
        RebornUI.Refresh(widget)
    end
    local xp,cap=attr(p,RebornConfig.EXP_ATTR),attr(p,RebornConfig.EXP_MAX_ATTR)
    expBar(widget,(xp and cap and cap>0) and xp/cap or 0)
    local owner=try(field(UGCActorComponentUtility,"GetOwner"),p)
    local key=table.concat({tostring(lv),tostring(attr(owner,RebornConfig.GOLD_ATTR)),tostring(field(widget.RBBalances,"Crystal")),tostring(item(owner,RebornConfig.ITEM_KEEP_LEVEL))},":")
    widget.RBQueryTicks=(widget.RBQueryTicks or 0)+1
    if widget.RBQueryTicks>=10 or (widget.RBLast and widget.RBLast~=key) then
        widget.RBQueryTicks=0
        RebornUI.Refresh(widget)
        ask(widget,p)
    end
    widget.RBLast=key
end

local function bind(widget,name,handler)
    local b=FindWidget(widget,"Btn_"..name)
    if not b then trace("Missing Btn_"..name);return end
    if widget.RBHandlers[name] then return end
    local ok=pcall(function() b.OnClicked:Add(handler,widget) end)
    if ok then widget.RBHandlers[name]=handler else trace("Bind failed Btn_"..name) end
end

local function controls(widget)
    widget.RBHandlers=widget.RBHandlers or {}
    local function shift(w,n)
        local size=#(w.RBPets or {})
        if size>12 then
            local page=(math.floor(((w.RBIndex or 1)-1)/12)+n)%math.ceil(size/12)
            choose(w,page*12+1)
        end
    end
    for i=1,12 do
        local cell=i
        bind(widget,string.format("Cell%02d",i),function(w)
            choose(w,math.floor(((w.RBIndex or 1)-1)/12)*12+cell)
        end)
    end
    bind(widget,"Prev",function(w) shift(w,-1) end)
    bind(widget,"Next",function(w) shift(w,1) end)
    bind(widget,"Keep",function(w) RebornUI.OnToggleKeepTalisman(w,true) end)
    bind(widget,"Reborn",preview)
    bind(widget,"Confirm",function(w) RebornUI.OnClickReborn(w) end)
    bind(widget,"Cancel",dismiss)
    bind(widget,"ModalMask",dismiss)
    -- 弹窗内空白区域只拦截点击，不透传给底层按钮。
    bind(widget,"ModalBody",function() end)
    bind(widget,"Refresh",function(w)
        if not w.RBPending and not w.RBDialog then RebornUI.Open(w,w.RebornPet) end
    end)
    -- 保留蓝图字段名，原帮助热区现在对应下方“不使用”。
    bind(widget,"Help",function(w) RebornUI.OnToggleKeepTalisman(w,false) end)
    bind(widget,"Close",function(w)
        if w.RBDialog then dismiss(w);return end
        local ok=pcall(function() w:RemoveFromParent() end)
        if not ok then return end
        local stillHere=try(function() return w:IsInViewport() end)
        if stillHere~=true and w.RBActive then RebornUI.Close(w) end

    end)
end

function RebornUI.Open(widget,pet)
    if not widget or widget.RBPending then return nil end
    clearReceipt(widget)
    controls(widget)
    widget.RBActive=true
    layout(widget)
    widget.RBLast=nil
    widget.RBQueryTicks=0
    widget.RBLevelSync=nil
    dismiss(widget)
    RebornUI.BindResultEvent(widget)
    local list,index=collect()
    widget.RBPets=list
    local i=index[pet] or 1
    if not widget.RBTimer and UGCGameSystem then
        widget.RBTimer=try(UGCGameSystem.SetTimer,widget,function() poll(widget) end,0.5,true)
    end
    trace("Open count="..#list)
    if #list==0 then
        widget.RebornPet=nil
        widget.RBIndex=nil
        widget.RBReady=nil
        roster(widget)
        RebornUI.ApplyView(widget,nil)
        return nil
    end
    return choose(widget,i)
end

function RebornUI.Close(widget)
    if not widget then return end
    clearReceipt(widget)
    Supply.Close(widget)
    widget.RBActive=false
    requests[widget]=nil
    RebornUI.UnbindResultEvent(widget)
    if widget.RBTimer and UGCGameSystem then try(UGCGameSystem.ClearTimer,widget,widget.RBTimer) end
    widget.RBTimer=nil
    widget.RBPets=nil
    widget.RBBalances=nil
    widget.RBDialog=nil
    widget.RBPending=nil
    widget.RBReady=nil
    widget.RebornPet=nil
    widget.RBRetryImages=nil
    MenuRouter.Returned(widget)
    trace("Close")
end

function RebornUI:Construct()
    if not self.RBActive then RebornUI.Open(self,self.RebornPet) end
end

function RebornUI:Destruct()
    if self.RBActive then RebornUI.Close(self) else MenuRouter.Returned(self) end
    for key,fn in pairs(self.RBHandlers or {}) do
        local b=FindWidget(self,"Btn_"..key)
        if b and pcall(function() b.OnClicked:Remove(fn,self) end) then self.RBHandlers[key]=nil end
    end
end

return RebornUI
