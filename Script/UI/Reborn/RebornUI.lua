-- RebornUI · v5 / P2。正式界面只发查询和普通转生请求，实际验证与扣除在服务端。
-- 入口 Script/Blueprint/Prefabs/UI/Reborn/RebornUI.lua；不得向此处加入网页体验数据。
local RebornSystem = require("Script.Common.Utils.RebornSystem")
local RebornConfig = require("Script.Common.Utils.RebornConfig")

local RebornUI = {}

local LOG_PREFIX = "【RebornUI+"

local okCurrency, CurrencyFormatter = pcall(require, "Script.Common.Utils.CurrencyFormatter")

-- 原生 WidgetTree 对照表；设计坐标 1920×1080。入口与宿主可按原接口读取。
RebornUI.CONTROLS = {}
for i,r in ipairs({
    {"Img_Frame","Image",0,0,1920,1080,0},
    {"Txt_Title","TextBlock",868,103,238,81,39},
    {"Btn_Close","Button",1689,145,68,67,0},
    {"Txt_Mode","TextBlock",191,158,530,44,18},
    {"Btn_Refresh","Button",1562,145,66,67,0},
    {"Btn_Help","Button",1626,145,65,67,0},
    {"Txt_Roster","TextBlock",237,257,216,43,19},
    {"Txt_PetCount","TextBlock",474,261,94,32,14},
    {"Txt_PetName","TextBlock",716,252,422,46,23},
    {"Txt_Quality","TextBlock",647,262,120,32,14},
    {"Img_PetPortrait","Image",778,306,300,300,0},
    {"Btn_Prev","Button",625,433,64,69,0},
    {"Btn_Next","Button",1165,433,64,69,0},
    {"Txt_Level","TextBlock",669,634,133,37,17},
    {"Txt_RebornCount","TextBlock",801,635,77,35,16},
    {"Txt_Experience","TextBlock",877,638,44,31,13},
    {"Img_LevelBarFill","Image",928,645,247,11,0},
    {"Txt_BoostTitle","TextBlock",680,734,245,44,19},
    {"Txt_BoostInfo","TextBlock",952,739,257,34,14},
    {"Txt_CaptionGold","TextBlock",734,791,88,35,16},
    {"Txt_MultGold","TextBlock",639,832,81,36,15},
    {"Txt_NextGold","TextBlock",744,829,86,40,17},
    {"Txt_CaptionExp","TextBlock",927,791,88,35,16},
    {"Txt_MultExp","TextBlock",832,832,81,36,15},
    {"Txt_NextExp","TextBlock",937,829,86,40,17},
    {"Txt_CaptionCP","TextBlock",1120,791,88,35,16},
    {"Txt_MultCP","TextBlock",1025,832,81,36,15},
    {"Txt_NextCP","TextBlock",1130,829,86,40,17},
    {"Txt_NextUnlock","TextBlock",689,889,518,38,14},
    {"Txt_Requirements","TextBlock",1335,258,268,46,19},
    {"Txt_NextTag","TextBlock",1615,263,117,39,15},
    {"Txt_LabelLevel","TextBlock",1358,335,183,37,16},
    {"Txt_HaveLevel","TextBlock",1358,369,202,33,13},
    {"Txt_RequiredLevel","TextBlock",1544,334,183,39,18},
    {"Txt_CheckLevel","TextBlock",1559,369,168,33,13},
    {"Txt_LabelGold","TextBlock",1358,433,183,37,16},
    {"Txt_HaveGold","TextBlock",1358,467,202,33,13},
    {"Txt_GoldCost","TextBlock",1544,432,183,39,18},
    {"Txt_CheckGold","TextBlock",1559,467,168,33,13},
    {"Txt_LabelCrystal","TextBlock",1358,531,183,37,16},
    {"Txt_HaveCrystal","TextBlock",1358,565,202,33,13},
    {"Txt_CrystalCost","TextBlock",1544,530,183,39,18},
    {"Txt_CheckCrystal","TextBlock",1559,565,168,33,13},
    {"Txt_KeepTalisman","TextBlock",1375,641,237,40,17},
    {"Txt_KeepHint","TextBlock",1375,680,247,32,13},
    {"Img_KeepOff","Image",1624,652,86,44,0},
    {"Img_KeepOn","Image",1624,652,86,44,0},
    {"Btn_Keep","Button",1289,625,442,98,0},
    {"Txt_LevelLabel","TextBlock",1291,745,153,42,16},
    {"Txt_BeforeLv","TextBlock",1441,746,141,39,16},
    {"Txt_AfterLv","TextBlock",1603,743,131,44,18},
    {"Btn_Reborn","Button",1290,804,440,86,0},
    {"Txt_RebornBtn","TextBlock",1469,818,190,54,23},
    {"Txt_Tips","TextBlock",1284,901,448,41,13},
    {"Img_Select01","Image",187,312,119,145,0},
    {"Img_Pet01","Image",196,320,101,101,0},
    {"Txt_Pet01","TextBlock",189,423,115,32,13},
    {"Img_Tick01","Image",273,309,36,36,0},
    {"Btn_Cell01","Button",187,312,119,145,0},
    {"Img_Select02","Image",318,312,119,145,0},
    {"Img_Pet02","Image",327,320,101,101,0},
    {"Txt_Pet02","TextBlock",320,423,115,32,13},
    {"Img_Tick02","Image",404,309,36,36,0},
    {"Btn_Cell02","Button",318,312,119,145,0},
    {"Img_Select03","Image",449,312,119,145,0},
    {"Img_Pet03","Image",458,320,101,101,0},
    {"Txt_Pet03","TextBlock",451,423,115,32,13},
    {"Img_Tick03","Image",535,309,36,36,0},
    {"Btn_Cell03","Button",449,312,119,145,0},
    {"Img_Select04","Image",187,470,119,145,0},
    {"Img_Pet04","Image",196,478,101,101,0},
    {"Txt_Pet04","TextBlock",189,581,115,32,13},
    {"Img_Tick04","Image",273,467,36,36,0},
    {"Btn_Cell04","Button",187,470,119,145,0},
    {"Img_Select05","Image",318,470,119,145,0},
    {"Img_Pet05","Image",327,478,101,101,0},
    {"Txt_Pet05","TextBlock",320,581,115,32,13},
    {"Img_Tick05","Image",404,467,36,36,0},
    {"Btn_Cell05","Button",318,470,119,145,0},
    {"Img_Select06","Image",449,470,119,145,0},
    {"Img_Pet06","Image",458,478,101,101,0},
    {"Txt_Pet06","TextBlock",451,581,115,32,13},
    {"Img_Tick06","Image",535,467,36,36,0},
    {"Btn_Cell06","Button",449,470,119,145,0},
    {"Img_Select07","Image",187,627,119,145,0},
    {"Img_Pet07","Image",196,635,101,101,0},
    {"Txt_Pet07","TextBlock",189,738,115,32,13},
    {"Img_Tick07","Image",273,624,36,36,0},
    {"Btn_Cell07","Button",187,627,119,145,0},
    {"Img_Select08","Image",318,627,119,145,0},
    {"Img_Pet08","Image",327,635,101,101,0},
    {"Txt_Pet08","TextBlock",320,738,115,32,13},
    {"Img_Tick08","Image",404,624,36,36,0},
    {"Btn_Cell08","Button",318,627,119,145,0},
    {"Img_Select09","Image",449,627,119,145,0},
    {"Img_Pet09","Image",458,635,101,101,0},
    {"Txt_Pet09","TextBlock",451,738,115,32,13},
    {"Img_Tick09","Image",535,624,36,36,0},
    {"Btn_Cell09","Button",449,627,119,145,0},
    {"Img_Select10","Image",187,784,119,145,0},
    {"Img_Pet10","Image",196,792,101,101,0},
    {"Txt_Pet10","TextBlock",189,895,115,32,13},
    {"Img_Tick10","Image",273,781,36,36,0},
    {"Btn_Cell10","Button",187,784,119,145,0},
    {"Img_Select11","Image",318,784,119,145,0},
    {"Img_Pet11","Image",327,792,101,101,0},
    {"Txt_Pet11","TextBlock",320,895,115,32,13},
    {"Img_Tick11","Image",404,781,36,36,0},
    {"Btn_Cell11","Button",318,784,119,145,0},
    {"Img_Select12","Image",449,784,119,145,0},
    {"Img_Pet12","Image",458,792,101,101,0},
    {"Txt_Pet12","TextBlock",451,895,115,32,13},
    {"Img_Tick12","Image",535,781,36,36,0},
    {"Btn_Cell12","Button",449,784,119,145,0},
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


-- P2 正式界面：只显示客户端可见数据。次数先向服务端同步；界面没有任何本地结算路径。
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
        visible = pcall(function() slot:SetSize({X=247*math.min(1, ratio),Y=11}) end)
    end
    shown(widget, "Img_LevelBarFill", visible)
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
    shown(widget,name,texture and pcall(function() im:SetBrushFromTexture(texture,false) end))
end

local function roster(widget)
    local pets=widget.RBPets or {}
    local selected=widget.RBIndex or 1
    local start=math.floor((selected-1)/12)*12
    set(widget,"PetCount",#pets.." 只")
    local it=pets[selected]
    set(widget,"PetName",it and it.name or "暂无可选宠物")
    set(widget,"Quality",it and it.quality or "")
    image(widget,"Img_PetPortrait",it)
    for n=1,12 do
        local suffix=string.format("%02d",n)
        local d=pets[start+n]
        set(widget,"Pet"..suffix,d and d.name or "")
        image(widget,"Img_Pet"..suffix,d)
        shown(widget,"Img_Select"..suffix,d and start+n==selected)
        shown(widget,"Img_Tick"..suffix,d and start+n==selected)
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
local function row(widget,key,target,have,need,fmt,maxed)
    local ok=have~=nil and have>=need
    set(widget, "Have"..key,(key=="Level" and "当前 " or "持有 ")..shownNumber(have,fmt))
    set(widget, target,maxed and "—" or fmt(need))
    local diff=(key=="Level" and tostring or fmt)(math.max(0,need-(have or 0)))
    local label=maxed and "已满转" or (have==nil and "待同步" or (ok and "已满足" or "差 "..diff..(key=="Level" and " 级" or "")))
    set(widget,"Check"..key,label)
    tone(widget,target,maxed or ok)
    tone(widget,"Check"..key,maxed or ok)
end

function RebornUI.ApplyView(widget,view)
    if not widget then return 0 end
    local v=view
    if v and not v.After then v=quote(widget,v.Pet) end
    if not v then
        for _,s in ipairs({"RebornCount","Level","NextTag","RequiredLevel","GoldCost","CrystalCost","BeforeLv","AfterLv",
            "HaveLevel","HaveGold","HaveCrystal","CheckLevel","CheckGold","CheckCrystal","NextUnlock","MultGold","MultExp","MultCP","NextGold","NextExp","NextCP"}) do
            set(widget,s,"—")
        end
        set(widget,"Tips","暂无可用宠物，可尝试刷新")
        set(widget,"KeepHint","未选择宠物")
        set(widget,"RebornBtn","转生预览")
        shown(widget,"Img_KeepOn",false)
        shown(widget,"Img_KeepOff",true)
        expBar(widget,0)
        return 0
    end
    local nextCount=v.Count+1
    set(widget,"Level",level(v.Level))
    set(widget,"RebornCount",v.Count.." 转")
    set(widget,"NextTag",v.IsMax and "已满转" or "第 "..nextCount.." 转")
    expBar(widget,v.ExperiencePercent)
    row(widget,"Level","RequiredLevel",v.Level,v.RequiredLevel,level,v.IsMax)
    row(widget,"Gold","GoldCost",v.Gold,v.GoldCost,RebornUI.FormatGold,v.IsMax)
    row(widget,"Crystal","CrystalCost",v.Crystal,v.CrystalCost,tostring,v.IsMax)
    for _,k in ipairs({"Gold","Exp","CP"}) do
        local mul=RebornConfig["Get"..k.."Multiplier"](nextCount)
        set(widget,"Mult"..k,RebornUI.FormatMultiplier(v[k.."Multiplier"]))
        set(widget,"Next"..k,v.IsMax and "已满" or RebornUI.FormatMultiplier(mul))
    end
    set(widget,"NextUnlock",v.IsMax and "已达转生上限" or "转生保留图鉴、改名、星级与词条")
    set(widget,"BeforeLv",level(v.Level))
    set(widget,"AfterLv",level(v.After))
    shown(widget,"Img_KeepOn",v.Keep)
    shown(widget,"Img_KeepOff",not v.Keep)
    set(widget,"KeepHint",v.IsMax and "已达转生上限" or v.Keep and ("保留需求等级的 "..math.floor(RebornConfig.KEEP_LEVEL_RATIO*100).."%")
        or "不使用，转生后回到 Lv.1")
    set(widget,"Mode","单宠转生   ·   保级符持有 "..shownNumber(v.KeepCount,tostring))
    set(widget,"RebornBtn",v.IsMax and "已达上限" or widget.RBPending and "处理中" or v.Reason and "转生预览" or "立即转生")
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
        set(widget,"Level",level(levelValue))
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
        if size>0 then choose(w,((w.RBIndex or 1)-1+n)%size+1) end
    end
    for i=1,12 do
        local cell=i
        bind(widget,string.format("Cell%02d",i),function(w)
            choose(w,math.floor(((w.RBIndex or 1)-1)/12)*12+cell)
        end)
    end
    bind(widget,"Prev",function(w) shift(w,-1) end)
    bind(widget,"Next",function(w) shift(w,1) end)
    bind(widget,"Keep",function(w) RebornUI.OnToggleKeepTalisman(w) end)
    bind(widget,"Reborn",preview)
    bind(widget,"Confirm",function(w) RebornUI.OnClickReborn(w) end)
    bind(widget,"Cancel",dismiss)
    bind(widget,"ModalMask",dismiss)
    -- 弹窗内空白区域只拦截点击，不透传给底层按钮。
    bind(widget,"ModalBody",function() end)
    bind(widget,"Refresh",function(w)
        if not w.RBPending and not w.RBDialog then RebornUI.Open(w,w.RebornPet) end
    end)
    bind(widget,"Help",function(w)
        if w.RBPending or w.RBDialog then return end
        modal(w,"转生说明",{
            "选择自己的宠物，达到所需等级并备齐材料。",
            "转生后等级回到 Lv.1，当前经验清零。",
            "使用保级符可保留本次需求等级的 "..math.floor(100*RebornConfig.KEEP_LEVEL_RATIO).."%，向下取整。",
            "最高 "..RebornConfig.MAX_TIMES.." 转。点击刷新可同步宠物与材料。"
        })
    end)
    bind(widget,"Close",function(w)
        if w.RBDialog then dismiss(w);return end
        RebornUI.Close(w)
        if UGCWidgetManagerSystem then
            pcall(function() UGCWidgetManagerSystem:HideWidget(w) end)
            pcall(function() UGCWidgetManagerSystem:DestroyWidget(w) end)
        end
        pcall(function() w:RemoveFromParent() end)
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
        set(widget,"Mode","单宠转生  ·  最高 "..RebornConfig.MAX_TIMES.." 转")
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
    trace("Close")
end

function RebornUI:Construct()
    if not self.RBActive then RebornUI.Open(self,self.RebornPet) end
end

function RebornUI:Destruct()
    if self.RBActive then RebornUI.Close(self) end
    for key,fn in pairs(self.RBHandlers or {}) do
        local b=FindWidget(self,"Btn_"..key)
        if b and pcall(function() b.OnClicked:Remove(fn,self) end) then self.RBHandlers[key]=nil end
    end
end

return RebornUI
