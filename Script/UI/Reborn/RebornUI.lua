-- RebornUI · v5 / 双栏交接稿。正式界面只发查询和普通转生请求，实际验证与扣除在服务端。
-- 入口 Script/Blueprint/Prefabs/UI/Reborn/RebornUI.lua；不得向此处加入网页体验数据。
local RebornSystem = require("Script.Common.Utils.RebornSystem")
local RebornConfig = require("Script.Common.Utils.RebornConfig")

local RebornUI = {}
local MenuRouter = require("Script.Common.UI.PetMenuRouter")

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
local function collect()
    local pc = RebornUI.GetLocalPC()
    local list, index, ware, byActor = {}, {}, field(pc,"WarehouseData"), {}
    local meta = field(pc,"_ClientPetMetaBySlot") or {}
    if type(ware)=="table" then
        for slot,e in pairs(ware) do
            local p = field(e,"PetActor")
            if p then byActor[p]={slot=slot,entry=e} end
        end
    end
    local helper = try(require, "Script.Common.Utils.PetSkillTargetHelper")
    local master = try(require, "Script.Common.PetMasterConfig")
    local actors = try(field(helper,"GetPetActorList"),pc) or {}
    for _,p in ipairs(actors) do
        if valid(p) then
            local ref=byActor[p] or {}
            local e=ref.entry
            local path=firstText(field(p,"PetPath"),field(e,"PetPath"),field(e,"Path"))
            local key=field(p,"PetKey") or field(e,"PetKey") or field(field(meta,ref.slot),"petKey")
            local cfg=try(field(master,"ResolvePetConfig"), path, key, field(e,"UI3D"))
            local tier=cfg and try(field(master,"GetTierConfig"),cfg.TierId)
            list[#list+1]={actor=p,slot=tonumber(ref.slot) or math.huge,
                name=firstText(field(p,"Name"),field(e,"Name"),field(cfg,"DisplayName")) or "宠物",
                icon=field(e,"TexturePath"),path=field(cfg,"IconPath"),quality=field(tier,"DisplayName")}
        end
    end
    table.sort(list,function(a,b)
        if a.slot~=b.slot then return a.slot<b.slot end
        return tostring(a.actor)<tostring(b.actor)
    end)
    for i,d in ipairs(list) do index[d.actor]=i end
    return list,index
end

local function image(widget, name, d)
    local im = FindWidget(widget,name)
    local texture
    if d and im then
        if type(d.icon)=="userdata" and valid(d.icon) then texture=d.icon end
        for _,path in ipairs({d.icon or false,d.path or false}) do
            if not texture and type(path)=="string" and path~="" then
                local cache=widget.RBTextures
                local full=try(field(UGCGameSystem,"GetUGCResourcesFullPath"),path)
                texture=cache[path] or (full and try(field(UGCObjectUtility,"LoadObject"),full))
                if texture then cache[path]=texture end
            end
        end
    end
    widget.RBImages=widget.RBImages or {}
    if texture and widget.RBImages[name]~=texture then
        if pcall(function() im:SetBrushFromTexture(texture,false) end) then widget.RBImages[name]=texture
        else texture=nil end
    end
    shown(widget,name,texture~=nil)
end

local function roster(widget)
    local pets=widget.RBPets or {}
    local selected=widget.RBIndex or 1
    local start=math.floor((selected-1)/12)*12
    local it=pets[selected]
    local many=#pets>12
    for _,n in ipairs({"Btn_Prev","Btn_Next","Txt_Roster","Txt_Quality"}) do shown(widget,n,many) end
    set(widget,"PetName",it and it.name or "暂无宠物")
    set(widget,"PetCount",many and ((start/12+1).." / "..math.ceil(#pets/12)) or #pets.." 只")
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
    local owner=try(field(UGCActorComponentUtility,"GetOwner"),pet)
    local xp=attr(pet,RebornConfig.EXP_ATTR)
    local cap=attr(pet,RebornConfig.EXP_MAX_ATTR)
    v.ExperiencePercent=(xp and cap and cap>0) and math.min(1,xp/cap) or 0
    v.Gold=attr(owner,RebornConfig.GOLD_ATTR)
    v.Crystal=item(owner,RebornConfig.ITEM_CRYSTAL)
    v.KeepCount=item(owner,RebornConfig.ITEM_KEEP_LEVEL)
    v.Keep=widget.UseKeepLevelTalisman==true
    v.After=v.IsMax and v.Level or (v.Keep and math.max(1,math.floor(v.RequiredLevel*RebornConfig.KEEP_LEVEL_RATIO)) or 1)
    if widget.RBLevelSync and v.Level~=widget.RBLevelSync then v.Reason="等级同步中，请稍候"
    elseif widget.RBPending then v.Reason="转生请求处理中，请稍候"
    elseif widget.RBReady~=pet then v.Reason="转生数据尚未同步，请刷新"
    elseif v.IsMax then v.Reason="已达转生上限"
    elseif v.Level<v.RequiredLevel then v.Reason="还差 "..(v.RequiredLevel-v.Level).." 级"
    elseif not v.Gold or (not v.Crystal and v.CrystalCost>0) then v.Reason="材料数据未同步，请刷新"
    elseif v.Gold<v.GoldCost then v.Reason="还差 "..RebornUI.FormatGold(v.GoldCost-v.Gold).." 金币"
    elseif (v.Crystal or 0)<v.CrystalCost then v.Reason="还差 "..(v.CrystalCost-v.Crystal).." 枚转生晶石"
    elseif v.Keep and (v.KeepCount or 0)<1 then v.Reason="保级符不足，可关闭保级后重试"
    elseif not v.CanReborn then v.Reason=v.ErrorText or "暂不可转生" end
    return v
end


local function level(n) return n and ("Lv."..tostring(math.floor(n))) or "—" end
local function shownNumber(n,fmt) return n~=nil and fmt(n) or "—" end
-- 交接稿的勾选框是两个独立选项，不在客户端推测角色资源。
local function keepLabels(widget,v)
    local ratio=RebornConfig.KEEP_LEVEL_RATIO
    set(widget,"KeepHint","保留 "..math.floor(100*ratio).."%")
    set(widget,"BoostInfo",(v and not v.IsMax) and level(math.max(1,math.floor(v.RequiredLevel*ratio))) or "—")
    set(widget,"NextUnlock",v and ("保级符持有 "..shownNumber(v.KeepCount,tostring)) or "")
    shown(widget,"Img_KeepOn",v and v.Keep)
    shown(widget,"Img_KeepOff",not (v and v.Keep))
end

function RebornUI.ApplyView(widget,view)
    if not widget then return 0 end
    local v=view
    if v and not v.After then v=quote(widget,v.Pet) end
    keepLabels(widget,v)
    turnBar(widget,v and v.Count)
    if not v then
        for _,s in ipairs({"RebornCount","Level","RequiredLevel","GoldCost","CrystalCost","BeforeLv","AfterLv","MultGold","MultExp","MultCP"}) do set(widget,s,"—") end
        set(widget,"Tips","暂无可用宠物，可尝试刷新")
        set(widget,"RebornBtn","转生预览")
        expBar(widget,0)
        return 0
    end
    set(widget,"Level","当前 "..level(v.Level))
    set(widget,"RebornCount","转 "..v.Count.." / "..RebornConfig.MAX_TIMES)
    expBar(widget,v.ExperiencePercent)
    set(widget,"RequiredLevel",v.IsMax and "已满转" or level(v.RequiredLevel))
    set(widget,"GoldCost",v.IsMax and "—" or RebornUI.FormatGold(v.GoldCost))
    set(widget,"CrystalCost",v.IsMax and "—" or tostring(v.CrystalCost))
    tone(widget,"RequiredLevel",v.IsMax or v.Level>=v.RequiredLevel)
    tone(widget,"GoldCost",v.IsMax or (v.Gold~=nil and v.Gold>=v.GoldCost))
    tone(widget,"CrystalCost",v.IsMax or ((v.Crystal or 0)>=v.CrystalCost))
    for _,k in ipairs({"Gold","Exp","CP"}) do
        set(widget,"Mult"..k,RebornUI.FormatMultiplier(v[k.."Multiplier"]))
    end
    set(widget,"BeforeLv",level(v.Level))
    set(widget,"AfterLv",level(v.After))
    set(widget,"RebornBtn",v.IsMax and "已达上限" or widget.RBPending and "处理中" or v.Reason and "转生预览" or "确认转生")
    set(widget,"Tips",v.Reason or "确认后扣除材料，当前经验清零")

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
    dismiss(widget)
    widget.RBDialog=plan or {readOnly=true}
    for _,name in ipairs({"Btn_ModalMask","Img_Modal","Btn_ModalBody","Txt_ModalTitle","Txt_Cancel","Txt_Confirm","Btn_Cancel","Btn_Confirm"}) do
        shown(widget,name,true)
    end
    set(widget,"ModalTitle",title)
    for i=1,4 do
        set(widget,"ModalLine"..i,lines[i] or "")
        shown(widget,"Txt_ModalLine"..i,true)
    end
    set(widget,"Cancel","返回")
    set(widget,"Confirm",plan and "确认转生" or "知道了")
end

local function choose(widget,i)
    if widget.RBPending or widget.RBDialog then return end
    local pets=widget.RBPets or {}
    local d=pets[i]
    if not d then return end
    widget.RBIndex=i
    widget.RBLevelSync=nil
    widget.RebornPet=d.actor
    widget.RBReady=nil
    widget.UseKeepLevelTalisman=false
    roster(widget)
    local v=RebornUI.Refresh(widget)
    if not v then set(widget,"Tips","宠物不可用，请刷新");return end
    local pc=RebornUI.GetLocalPC()
    if not pc or not RebornSystem.RequestQuery(pc,d.actor) then
        set(widget,"Tips","转生数据请求失败，请刷新")
    end
    return v
end

local function preview(widget)
    if widget.RBPending or widget.RBDialog then return end
    local p=widget.RebornPet
    local v=RebornUI.Refresh(widget)
    if not v then set(widget,"Tips","请先选择宠物");return end
    if v.IsMax then set(widget,"Tips","已达转生上限");return end
    local d=widget.RBPets[widget.RBIndex]
    if not d or d.actor~=p then return end
    local plan
    if not v.Reason then plan=v end
    modal(widget,v.Reason and "暂不可转生" or "确认转生",{
        d.name.."  ·  "..v.Count.." 转 → 第 "..(v.Count+1).." 转",
        "消耗 "..RebornUI.FormatGold(v.GoldCost).." 金币、"..v.CrystalCost.." 枚转生晶石",
        level(v.Level).." → "..level(v.After).."，经验清零",
        v.Reason or (v.Keep and "另消耗 1 枚转生保级符" or "本次不使用保级符")
    },plan)
end

-- 二次校验防止切宠、等级变化、保级状态变化或材料不足时错扣。实际扣费仍由服务端决定。
function RebornUI.OnClickReborn(widget,useKeepTalisman)
    if not widget or widget.RBPending then return false end
    local before=widget.RBDialog
    if not before then preview(widget);return false end
    dismiss(widget)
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
    widget.RBPending=v.Pet
    widget.RBWait=0
    RebornUI.Refresh(widget)
    local sent=try(RebornSystem.RequestReborn,RebornUI.GetLocalPC(),v.Pet,v.Keep)
    if not sent then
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
    if checked==nil then checked=not widget.UseKeepLevelTalisman end
    if checked and (v.KeepCount or 0)<1 then
        set(widget,"Tips","没有可用的转生保级符")
        return false
    end
    widget.UseKeepLevelTalisman=checked==true
    RebornUI.Refresh(widget)
    return widget.UseKeepLevelTalisman
end


function RebornUI.OnRebornResult(widget,pet,code,errText,count,levelValue)
    if not widget or not widget.RBActive or not pet or widget.RebornPet~=pet then return end
    if code==RebornSystem.RESULT_QUERY and widget.RBPending then return end
    if code~=RebornSystem.RESULT_QUERY then
        if widget.RBPending~=pet then return end
        widget.RBPending=nil
        dismiss(widget)
    end
    if code==RebornSystem.RESULT_FAIL then
        widget.RBReady=nil
        RebornUI.Refresh(widget)
        set(widget,"Tips",firstText(errText) or "转生失败，请刷新")
        return
    end
    widget.RBReady=pet
    if code==RebornSystem.RESULT_OK then
        widget.UseKeepLevelTalisman=false
        widget.RBLevelSync=tonumber(levelValue)
    end
    RebornUI.Refresh(widget)
    if code==RebornSystem.RESULT_OK then
        set(widget,"Tips","转生成功 · 第 "..tostring(count).." 转")
        set(widget,"Level","当前 "..level(levelValue))
        expBar(widget,0)
    end
    trace("Result code="..tostring(code)..", count="..tostring(count))
end

local function poll(widget)
    if not widget.RBActive then return end
    if widget.RBPending then
        widget.RBWait=(widget.RBWait or 0)+1
        if widget.RBWait>=20 then
            widget.RBPending=nil
            widget.RBReady=nil
            set(widget,"Tips","请求未确认，请刷新核对，勿重复提交")
        end
        return
    end
    local p=widget.RebornPet
    if not p or widget.RBDialog then return end
    if not valid(p) then
        widget.RBReady=nil
        widget.RebornPet=nil
        RebornUI.ApplyView(widget,nil)
        set(widget,"Tips","宠物已变化，请刷新")
        return
    end
    local lv=RebornSystem.GetLevel(p)
    if widget.RBLevelSync and lv~=widget.RBLevelSync then
        set(widget,"Tips","等待服务端属性同步，可刷新核对")
        return
    end
    widget.RBLevelSync=nil
    local xp,cap=attr(p,RebornConfig.EXP_ATTR),attr(p,RebornConfig.EXP_MAX_ATTR)
    expBar(widget,(xp and cap and cap>0) and xp/cap or 0)
    local owner=try(field(UGCActorComponentUtility,"GetOwner"),p)
    local key=table.concat({tostring(lv),tostring(attr(owner,RebornConfig.GOLD_ATTR)),tostring(item(owner,RebornConfig.ITEM_CRYSTAL)),tostring(item(owner,RebornConfig.ITEM_KEEP_LEVEL))},":")
    if widget.RBLast and widget.RBLast~=key then RebornUI.Refresh(widget) end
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
    controls(widget)
    widget.RBActive=true
    widget.RBTextures=widget.RBTextures or {}
    widget.RBLast=nil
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
    widget.RBActive=false
    RebornUI.UnbindResultEvent(widget)
    if widget.RBTimer and UGCGameSystem then try(UGCGameSystem.ClearTimer,widget,widget.RBTimer) end
    widget.RBTimer=nil
    widget.RBPets=nil
    widget.RBTextures=nil
    widget.RBDialog=nil
    widget.RBPending=nil
    widget.RBReady=nil
    widget.RebornPet=nil
    widget.RBImages=nil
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
