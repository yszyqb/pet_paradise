-- 称号图鉴，界面状态只在服务端确认后更新。
local C = require("Script.Common.Utils.TitleConfig")
local Motion = require("Script.Common.UI.UIMotionKit")
local Book = {}
local Supply = require("Script.Common.UI.PetSupplyPrompt")
local rows = C.LIST
local Titles = require("Script.Common.Utils.TitleSystem")
local labels = {Gold="打工金币",Exp="经验",Charm="魅力",BoxDamage="礼盒伤害",Offline="离线收益",
    PolishCostReduce="洗练消耗",BoostLimitAdd="每日助力上限",AttrCapAdd="四维上限",DropRate="材料掉率",
    WorkTimeReduce="打工耗时",PerfectMul="完美倍率",BoxDoubleChance="礼盒双倍概率",CareRestoreAdd="免费护理恢复",
    AssistGold="助力金币",GlobalBroadcast="全服进场播报",BoxGold="礼盒金币"}
local order = {"Gold","Exp","Charm","BoxDamage","Offline","PolishCostReduce","BoostLimitAdd","AttrCapAdd",
    "DropRate","WorkTimeReduce","PerfectMul","BoxDoubleChance","CareRestoreAdd","AssistGold","GlobalBroadcast","BoxGold"}
local cats, index, ids = {}, {}, {}
for i,t in ipairs(rows) do
    ids[t.Key] = i
    if not index[t.Category] then
        cats[#cats+1] = t.Category
        index[t.Category] = #cats
    end
end

-- 卡片只放简短线索；正文取策划条件，保持 20 张同一屏可扫读。
local hints={
    YueKa="月卡附赠", PaiHangBan="财富榜首", RankCharm1="魅力榜首", RankCP1="战力榜首",
    Rebirth_5="任意宠5转", Rebirth_10="任意宠10转", Rebirth_15="任意宠15转", Rebirth_20="任意宠20转",
    Dex_5="图鉴5级", Dex_10="图鉴10级", Dex_15="图鉴15级",
    Guide_7D="成长终极关", Affix_Red1="首条红词条", Affix_Red4="单宠4条红",
    Star_Max1="任意宠满5星", Social_100="助力100次", Sign_30="签到满30天",
    Pass_68="全神殿1级",
}
local colors={
    dark={R=.27,G=.15,B=.08,A=1},
    muted={R=.41,G=.31,B=.23,A=1},
    held={R=.18,G=.35,B=.18,A=1},
}
local function ink(w,color)
    pcall(function() w:SetColorAndOpacity({SpecifiedColor=color,ColorUseRule=0}) end)
end
local function fontSize(w,size)
    pcall(function()
        local f=w.Font or w:GetFont()
        if f.Size~=size then f.Size=size; w:SetFont(f) end
    end)
end
local function condition(t,pc)
    if t.ShopSpendTargetCoins and pc and pc._TitleShopSpendCoins then
        return string.format("商店累计消费达到 %d 元（%d/%d 绿洲币）",
            t.ShopSpendTargetCoins/10,pc._TitleShopSpendCoins,t.ShopSpendTargetCoins)
    end
    if t.Key=="Social_100" and pc and pc._TitleAssistCount then
        return "累计为其他玩家的宠物助力 "..pc._TitleAssistCount.."/100 次"
    end
    if t.Key=="YueKa" then return "打工月卡附赠 · 永久解锁" end
    if t.Dynamic then return t.Obtain:gsub("（榜 %d+）","").."，且积分大于 0" end
    if t.Key=="Dex_5" or t.Key=="Dex_10" or t.Key=="Dex_15" then
        return t.Obtain.."并领取奖励"
    end
    return (t.Obtain:gsub("（沿用旧逻辑）",""))
end
local function hint(t,pc)
    local coins=tonumber(t.ShopSpendTargetCoins)
    if coins and coins>0 then
        -- 小卡显示本档进度，详情保留实际累计消费。
        local spent=pc and pc._TitleShopSpendCoins
        return (spent and math.min(spent,coins) or "--").."/"..coins.."绿洲币"
    end
    return hints[t.Key] or t.Category
end
local function status(self,id)
    if id==self.worn then return "佩戴中",colors.held end
    if self.available[id] then return rows[id].Dynamic and "当前持有" or "已解锁",colors.held end
    if not self.synced then return "待同步",colors.muted end
    return rows[id].Dynamic and "未持有" or "待解锁",colors.muted
end

local function format(k,v)
    if k=="GlobalBroadcast" then return "开启" end
    if k=="WorkTimeReduce" then return "-"..v.." 秒" end
    if k=="PerfectMul" then return "+"..v.."×" end
    if k=="BoostLimitAdd" then return "+"..v.." 次" end
    if k=="AttrCapAdd" or k=="CareRestoreAdd" then return "+"..v end
    local value=string.format("%.2f",100*v):gsub("0+$",""):gsub("%.$","")
    return (k=="PolishCostReduce" and "-" or "+")..value.."%"
end

local function add(out,values)
    for k,v in pairs(values or {}) do out[k]=(out[k] or 0)+v end
end

local function effects(t,wear)
    local out={}
    if wear then
        add(out,t.Wear)
        add(out,t.WearSpecial)
        if t.Key=="PaiHangBan" then out.BoxGold,out.Gold=out.Gold,nil end
    else
        add(out,t.Collect)
        add(out,t.Special)
    end
    return out
end

local function lines(values)
    local list={}
    for _,k in ipairs(order) do
        if values[k] then list[#list+1]={k,labels[k].." "..format(k,values[k])} end
    end
    return list
end

local function display(w,visible,button)
    if not w then return end
    w:SetVisibility(visible and (button and ESlateVisibility.Visible or ESlateVisibility.HitTestInvisible) or ESlateVisibility.Collapsed)
end

local function place(w,x,y,width,height)
    w.Slot:SetPosition({X=x,Y=y})
    if width then w.Slot:SetSize({X=width,Y=height}) end
end

local Plate = require("Script.Common.UI.TitlePlate")
-- UI 内同一称号共用时钟相位，换选中状态时不回到首帧。
-- 不同称号在 100ms 内错开首个换帧点，逐步使用 TitlePlate 共用的纹理缓存。
local function updatePlate(state,clock)
    state.time=math.max(0,clock-state.bookDelay)%1.6
    Plate.Update(state,0)
end

local function bindPlate(self,icon,key)
    local state=self.plateStates[icon]
    if not state or state.key~=key then
        state=Plate.Bind(icon,key)
        if not state then return end
        state.bookDelay=((ids[key] or 1)-1)*.1/#rows
        self.plateStates[icon]=state
    end
    if state.animated then
        updatePlate(state,self.plateClock)
        self.plateAnimations[#self.plateAnimations+1]=state
    end
end

function Book:Tick(geometry,dt)
    if not self.open or self.mode or not self.plateAnimations or #self.plateAnimations==0 then return end
    if type(dt)~="number" or dt~=dt or dt<=0 or dt==math.huge then return end
    self.plateClock=self.plateClock+dt
    for _,state in ipairs(self.plateAnimations) do updatePlate(state,self.plateClock) end
end

local function pet(i) return string.format("P%02d",i or 12) end

local function image(self,w,name)
    if not self.textures[name] then
        local path="Asset/PhotoUI/TitleBook/TB_"..name..".TB_"..name
        self.textures[name]=UGCObjectUtility.LoadObject(UGCGameSystem.GetUGCResourcesFullPath(path))
    end
    if self.textures[name] then w:SetBrushFromTexture(self.textures[name],false) end
end

function Book:Notify(message)
    self.TBToast:SetText(message)
    display(self.TBToast,true)
    display(self.TBToastBg,true)
    display(self.TBToastPaw,true)
    self.noticeId=self.noticeId+1
    local id=self.noticeId
    UGCGameSystem.SetTimer(self,function()
        if self.open and self.noticeId==id then
            display(self.TBToast,false)
            display(self.TBToastBg,false)
            display(self.TBToastPaw,false)
        end
    end,1.65,false)
end

local function describe(self,t,wear)
    local list=lines(effects(t,wear))
    for j=1,3 do
        local q=(wear and 3 or 0)+j-1
        local icon,text=self["TBEffect"..q],self["TBValue"..q]
        local e=list[j]
        display(icon,e)
        display(text,e)
        if e then
            local width=#list==1 and 389 or 217
            local x=73+((j-1)%2)*width
            local y=(wear and 650 or 561)+math.floor((j-1)/2)*39
            place(icon,x,y,40,40)
            place(text,x+36,y,#list==1 and 246 or 181,40)
            image(self,icon,e[1])
            text:SetText(e[2])
        end
    end
    if not wear then
        local shift=#list>2 and 39 or 0
        place(self.TBSection1,68,618+shift)
        place(self.TBLine1,173,621+shift)
        self.effectShift=shift
    else
        for j=1,#list do
            local x=73+(j-1)*217
            place(self["TBEffect"..(j+2)],x,650+self.effectShift)
            place(self["TBValue"..(j+2)],x+36,650+self.effectShift)
        end
    end
end

local function summary(t,wear)
    local words={}
    for _,e in ipairs(lines(effects(t,wear))) do words[#words+1]=e[2] end
    return table.concat(words,"\n")
end

-- 每个可见位置复用一枚红点，筛选后按当前卡片的称号键重新绑定。
local function cardDot(self,i,frame,key,x,y,w)
    local dot=self.cardDots[i]
    if not (key and self.pc._TitleUnreadKeys and self.pc._TitleUnreadKeys[key]) then
        display(dot,false)
        return
    end
    if not dot then
        self.dotTexture=self.dotTexture or UGCObjectUtility.LoadObject("/pet_paradise/TuPian/RenWu/RenWu_RedDot.RenWu_RedDot")
        if not self.dotTexture then return end
        dot=UGCObjectUtility.NewObject(UGCObjectUtility.GetObjectOuter(frame),UGCObjectUtility.GetObjectClass(frame),"")
        if not dot then return end
        display(dot,false)
        dot:SetBrushFromTexture(self.dotTexture,false)
        local slot=frame:GetParent():AddChildToCanvas(dot)
        if not slot then return end
        self.cardDots[i]=dot
        slot:SetLayout(frame.Slot:GetLayout())
        slot:SetZOrder(4) -- 与佩戴标记同层，高于牌面，低于弹窗。
    end
    place(dot,x+w-24,y+3,21,21)
    display(dot,true)
end

local function card(self,i,id,count)
    local t=rows[id]
    local frame,icon,label,button=self["TBFrame"..i],self["TBArt"..i],self["TBLabel"..i],self["TBChoose"..i]
    display(frame,t)
    display(icon,t)
    display(label,t)
    display(button,t,true)
    local large=count<=4 and t
    if i<=4 then
        for j=1,5 do display(self["TBDetail"..i.."Row"..j],large) end
    end
    if not t then display(self.cardDots[i],false); return end
    local x,y,w,h=({602,855,1107,1360,1613})[(i-1)%5+1],({162,343,524,706})[math.floor((i-1)/5)+1],234,166
    local skin=id==self.selected and "Pick" or "Card"
    local gallery=self.tab==2 and not self.category and count==8
    if large then
        local wide=count==4
        w=({1236,604,391,604})[count]
        h=wide and 333 or 690
        x=610+((i-1)%math.min(count,3))*(w+26)
        y=169
        if wide then x=610+(i-1)%2*627 y=169+math.floor((i-1)/2)*358 end
        skin=({"Solo","Pair","Tall","Wide"})[count]..(id==self.selected and "Pick" or "")
        local title="条件："..condition(t,self.pc)
        local values={title,"收集加成",summary(t,false),"佩戴专属",summary(t,true)}
        local center=x+(wide and 108 or w/2)
        local width=wide and 206 or math.min(350,w-28)
        place(icon,center-width/2,y+(wide and 100 or 99),width,width*.4)
        place(label,center-106,y+(wide and 216 or 262),212,54)
        for j,v in ipairs(values) do
            local line=self["TBDetail"..i.."Row"..j]
            local off=wide and ({35,82,118,199,232})[j] or ({326,384,417,512,553})[j]
            place(line,wide and x+218 or x+8,y+off,wide and 370 or w-16,(j==3 or j==5) and 90 or 40)
            if j==1 then
                fontSize(line,16)
                if wide or count==3 then v="条件："..hint(t,self.pc) end
                ink(line,colors.dark)
            end
            line:SetText(v)
        end
    elseif gallery then
        -- 用原有牌面和按钮排成 4×2，不增加贴图或控件，也不改变全图鉴布局。
        x=619+(i-1)%4*310
        y=213+math.floor((i-1)/4)*306
        w,h=288,236
        place(icon,x+10,y+34,268,107.2)
        place(label,x+9,y+153,270,60)
    else
        place(icon,x+7,y+28,220,88)
        place(label,x+3,y+117,228,36)
    end
    place(frame,x-12,y-12,w+24,h+24)
    place(button,x,y,w,h)
    image(self,frame,skin)
    local has=self.available[id]
    local painted=pcall(cardDot,self,i,frame,has and t.Key,x,y,w)
    if not painted then display(self.cardDots[i],false) end
    -- 图鉴允许预览所有动图，是否持有只影响卡面明暗、状态文字和佩戴权限。
    bindPlate(self,icon,t.Key)
    local shade=has and 1 or .79
    pcall(function() icon:SetColorAndOpacity({R=shade,G=shade,B=shade,A=has and 1 or .82}) end)
    local labelText,color=status(self,id)
    local spend=t.ShopSpendTargetCoins
    fontSize(label,(large or gallery) and 17 or (spend and 14 or 15))
    ink(label,color)
    local separator=(gallery or (large and spend)) and "\n" or (spend and " " or " · ")
    label:SetText(labelText..separator..hint(t,self.pc))
    if id==self.worn then
        display(self.TBBadge,true)
        display(self.TBBadgeText,true)
        place(self.TBBadge,x-10,y-10)
        place(self.TBBadgeText,x+2,y+2)
    end
end

function Book:Refresh()
    self.plateAnimations={}
    self.visibleIds,self.counts,self.options,self.available={},{},{},{}
    local owned,permanentOwned,permanentTotal,animatedTotal=0,0,0,0
    for i,t in ipairs(rows) do
        self.available[i]=Titles.IsUnlocked(self.pc,t.Key)==true
        local count=self.counts[t.Category] or {0,0}
        count[2]=count[2]+1
        local animated=Plate.IsAnimated(t.Key)
        if animated then animatedTotal=animatedTotal+1 end
        if not t.Dynamic then permanentTotal=permanentTotal+1 end
        if self.available[i] then
            owned=owned+1
            count[1]=count[1]+1
            if not t.Dynamic then permanentOwned=permanentOwned+1 end
        end
        self.counts[t.Category]=count
        if (self.category and self.category==t.Category) or
            (not self.category and (self.tab==0 or animated==(self.tab==2))) then
            self.visibleIds[#self.visibleIds+1]=i
        end
    end
    for _,c in ipairs(cats) do self.options[#self.options+1]=c end
    self.owned=owned
    self.worn=ids[Titles.GetWearing(self.pc)]
    if self.worn and not self.available[self.worn] then self.worn=nil end
    self.TBProgress:SetText(self.synced and ("永久收集 "..permanentOwned.." / "..permanentTotal) or self.syncFailed and "称号未同步" or "正在同步称号")
    display(self.TBFill,permanentOwned>0)
    if permanentOwned>0 then place(self.TBFill,808,62,182*permanentOwned/permanentTotal,18) end
    self.TBNav0:SetText("全部 "..#rows)
    self.TBNav1:SetText("静态 "..(#rows-animatedTotal))
    self.TBNav2:SetText("动态 "..animatedTotal)
    local found=false
    for _,i in ipairs(self.visibleIds) do if i==self.selected then found=true end end
    if not found then self.selected=self.visibleIds[1] end
    local t=rows[self.selected]
    self.TBCatName:SetText(self.category or "全部分类")
    image(self,self.TBCatPet,pet(index[self.category]))
    display(self.TBTab,not self.category)
    place(self.TBTab,1365+135*self.tab,28)
    display(self.TBBadge,false)
    display(self.TBBadgeText,false)
    for i=1,#rows do card(self,i,self.visibleIds[i],#self.visibleIds) end
    for _,n in ipairs({"Tag","Kind","Life","Duration","Obtain","Section0","Line0","Section1","Line1","Action","ActionText"}) do
        display(self["TB"..n],t)
    end
    local active=t and self.available[self.selected]
    local monthly=t and t.Key=="YueKa" and not active
    display(self.TBWear,t and (active or monthly),true)
    for _,n in ipairs({"Hint","EmptyPet","EmptyTitle","EmptyTip"}) do display(self["TB"..n],not t) end
    if not t then
        self.TBName:SetText("暂无称号")
        place(self.TBHero,208,160,178,178)
        display(self.TBFriend,true)
        image(self,self.TBHero,"P03")
        image(self,self.TBFriend,"P01")
        self.TBEmptyTitle:SetText("此分类暂无称号")
        self.TBEmptyTip:SetText("点击「全部」查看所有称号与解锁条件")
        for i=0,5 do
            display(self["TBEffect"..i],false)
            display(self["TBValue"..i],false)
        end
    else
        self.TBName:SetText(t.Name)
        self.TBKind:SetText(t.Category)
        self.TBDuration:SetText(t.Dynamic and "实时" or t.Duration)
        -- 固定两行正文与加成区留出间隔；长条件拆在自然语义边界。
        local details=condition(t,self.pc)
        local spend=t.Category=="累计消费"
        if t.Dynamic then details=details:gsub("，且积分", " · 积分")
        elseif spend then details=details:gsub("（","\n（",1) end
        place(self.TBObtain,62,spend and 445 or 448,470,spend and 80 or 73)
        fontSize(self.TBObtain,spend and 17 or 18)
        ink(self.TBObtain,colors.dark)
        self.TBObtain:SetText((t.Dynamic and "持有条件" or "解锁条件").."\n"..details)
        self.TBSection0:SetText(active and "收集加成" or "收集预览")
        self.TBSection1:SetText("佩戴专属")
        display(self.TBFriend,false)
        place(self.TBHero,102,172,390,156)
        bindPlate(self,self.TBHero,t.Key)
        describe(self,t,false)
        describe(self,t,true)
        local remove=self.selected==self.worn
        image(self,self.TBAction,(active and not remove) and "Wear" or "Off")
        pcall(function() self.TBAction:SetColorAndOpacity({R=1,G=1,B=1,A=(active or monthly) and 1 or .60}) end)
        local text=active and (remove and "取下" or self.worn and "更换佩戴" or "佩戴")
            or monthly and "查看打工月卡说明"
            or not self.synced and "等待称号状态同步"
            or t.Dynamic and "达成榜单条件后可佩戴"
            or t.ShopSpendTargetCoins and (self.pc._TitleShopSpendCoins and
                ("还差 "..math.max(0,t.ShopSpendTargetCoins-self.pc._TitleShopSpendCoins).." 绿洲币") or "消费进度待同步")
            or "解锁后可佩戴"
        ink(self.TBActionText,active and colors.dark or colors.muted)
        self.TBActionText:SetText(text)
    end
    self.TBNow:SetText(self.worn and rows[self.worn].Name or "未佩戴")
    display(self.TBNow,not self.worn)
    if self.worn then
        place(self.TBNowTitle,1470,970,146,34)
        place(self.TBNowIcon,1620,943,224,89.6)
        bindPlate(self,self.TBNowIcon,rows[self.worn].Key)
    else
        place(self.TBNowTitle,1568,948,220,34)
        place(self.TBNowIcon,1510,958,64,64)
        image(self,self.TBNowIcon,"PerfectMul")
    end
    -- 明细和底栏共用当前玩家的称号生效值，避免把礼盒金币算成打工金币。
    local pool=Titles.GetProgressionBonuses and Titles.GetProgressionBonuses(self.pc)
    self.totals=pool and pool.effects or {}
    for i=1,5 do
        local k=order[i]
        self["TBKey"..(i-1)]:SetText(labels[k])
        self["TBSum"..(i-1)]:SetText(format(k,self.totals[k] or 0))
    end
end

-- 获得途径和已拥有列表分开，不把尚未获得的称号放进佩戴路径。
local function sources(self,data)
    local missing={}
    for _,r in ipairs(rows) do
        if not Titles.IsUnlocked(self.pc,r.Key) then missing[#missing+1]=r end
    end
    local pages=math.max(1,math.ceil(#missing/10))
    self.sourcePage=math.min(self.sourcePage or 1,pages)
    self.TBDialog:SetText("获取途径  "..self.sourcePage.." / "..pages)
    for i=(self.sourcePage-1)*10+1,math.min(#missing,self.sourcePage*10) do
        local row=missing[i]
        data[#data+1]={pet(index[row.Category]),row.Name,row.Key}
    end
    if #missing==0 then data[1]={"P12","已收集全部称号","back"} end
    data[#data+1]={"P12",self.sourcePage>1 and "上一页" or "返回分类","prev"}
    if self.sourcePage<pages then data[#data+1]={"P12","下一页","next"} end
end

local function sourceDetail(self,data)
    local r=rows[ids[self.sourceKey]]
    if not r then return end
    self.TBDialog:SetText(r.Name.." · 获取途径")
    display(self.TBInfo,true)
    local tip=condition(r,self.pc)
    data[1]={"P12","返回列表","back"}
    if Titles.IsUnlocked(self.pc,r.Key) then
        tip=tip.."\n\n当前可佩戴该称号。"
    elseif r.Key=="YueKa" then
        tip="购买的是打工月卡，不是单独购买称号。\n月卡附赠永久称号「打工皇帝」。"
        if self.supplyReady then
            self.monthlyOffer=Supply.Quote("YueKa",0,1)
            local q=self.monthlyOffer
            tip=tip.."\n\n打工月卡 ×1  ·  "..(q.block or q.price)
            if not q.block then data[2]={"Gold","购买打工月卡","buy"} end
        else tip=tip.."\n称号状态暂未同步，请重新打开页面。" end
    end
    self.TBInfo:SetText(tip)
end

local function chooseSource(self,i)
    local row=self.sourceOptions and self.sourceOptions[i]
    local key=row and row[3]
    if not key then return end
    if key=="buy" and self.mode=="source" and self.sourceKey=="YueKa" then
        local q=self.monthlyOffer
        if not q or not self.supplyReady or Titles.IsUnlocked(self.pc,"YueKa") then return end
        self:Popup(nil)
        local sent,why=Supply.Confirm(self,q,function(paid)
            if not self.open then return end
            if not paid then self:Notify(paid==nil and "订单待核实，请勿重复购买" or "未完成购买");return end
            local function sync()
                if self.open and self.pc.TitleBookView==self and not Titles.IsUnlocked(self.pc,"YueKa") then
                    self:RequestBookView()
                end
            end
            self:Notify("月卡已付款，正在同步权益")
            sync()
            UGCGameSystem.SetTimer(self,sync,2,false)
        end)
        if not sent then self:Notify(why) end
    elseif key=="prev" and self.sourcePage==1 then self:Popup("cats")
    elseif key=="prev" or key=="next" then
        self.sourcePage=self.sourcePage+(key=="next" and 1 or -1)
        self:Popup("sources")
    elseif key=="back" then
        if self.mode=="source" and self.directMonthly then self:Popup(nil)
        else self:Popup(self.mode=="source" and "sources" or "cats") end
    elseif ids[key] then self.sourceKey=key;self:Popup("source") end
end

function Book:Popup(mode)
    if mode and not self.TBClose and not self.TBDismiss then return end
    self.mode=mode
    if mode~="source" then self.directMonthly=nil end
    self.sourceOptions,self.monthlyOffer,self.sourceIndex=nil,nil,nil
    for _,n in ipairs({"Shade","Panel","Dialog","Cross","Close","Dismiss","Shield"}) do
        display(self["TB"..n],mode,n=="Close" or n=="Dismiss" or n=="Shield")
    end
    display(self.TBCross,mode and self.TBClose)
    display(self.TBInfo,mode=="help")
    local data={}
    if mode=="help" then
        self.TBDialog:SetText("称号规则")
        self.TBInfo:SetText("称号图鉴\n点击任意卡片，在左侧查看解锁条件与加成。\n\n收集与佩戴\n收集加成在持有后自动生效；\n点击「佩戴」才会更换当前佩戴的称号。\n\n动态页与实时榜\n「动态」为有动画的牌面，不是排行榜。\n实时榜称号需要积分大于零且排名第一，掉榜后失效。\n永久收集进度不计实时榜称号。")
    elseif mode=="cats" then
        self.TBDialog:SetText("全部分类")
        data[1]={"P12","全部分类   "..#rows}
        for i,c in ipairs(self.options) do
            local n=self.counts[c]
            data[i+1]={pet(index[c]),c.."   "..n[1].." / "..n[2]}
        end
        if self.owned<#rows then
            self.sourceIndex=#data+1
            data[self.sourceIndex]={"P12","获取途径"}
        end
    elseif mode=="sources" then
        sources(self,data)
        self.sourceOptions=data
    elseif mode=="source" then
        sourceDetail(self,data)
        self.sourceOptions=data
    elseif mode=="sum" then
        self.TBDialog:SetText("总加成明细")
        data=lines(self.totals)
        if #data==0 then display(self.TBInfo,true) self.TBInfo:SetText("获得称号后可查看加成明细") end
    end
    for i=1,#order do
        local e=data[i]
        for _,n in ipairs({"OptionBg","OptionPet","OptionText","Option"}) do
            display(self["TB"..n..i],e,n=="Option")
        end
        if e then
            local x=620+(i-1)%2*345
            local y=mode=="source" and 810 or 306+math.floor((i-1)/2)*(#data>12 and 68 or 86)
            place(self["TBOptionBg"..i],x-16,y-5)
            place(self["TBOptionPet"..i],x+12,y+2)
            place(self["TBOptionText"..i],x+68,y)
            place(self["TBOption"..i],x,y)
            image(self,self["TBOptionPet"..i],e[1])
            self["TBOptionText"..i]:SetText(e[2])
        end
    end
end

-- 每个打开请求单独编号；关闭后收到的旧页面回包不能被新窗口确认。
local requestCounter=0
function Book:RequestBookView()
    if not self.open or self._PetPageLeaving or not self.pc or self.pc.TitleBookView~=self then return end
    requestCounter=requestCounter%2147483647+1
    local request=requestCounter
    self.titleRequest=request
    local ok,ret=pcall(UnrealNetwork.CallUnrealRPC,self.pc,self.pc,"KHDRPC_Call","ServerRPC_TitleBook","open",request)
    if (not ok or ret==false) and self.titleRequest==request then self.titleRequest=nil end
end

function Book:ReceiveTitle(key,ok,action,revision,request)
    if not self.open or self._PetPageLeaving or self.pc.TitleBookView~=self then return end
    local asked=action=="open" and request==self.titleRequest
    if asked then self.titleRequest=nil end
    if action~="open" or asked then
        self.supplyReady=ok==true
        if ok then self.synced,self.syncFailed=true,false
        elseif not self.synced and (action=="open" or action=="sync") then self.syncFailed=true end
    end
    if self.supplyReady and Titles.IsUnlocked(self.pc,"YueKa") then Supply.Observe(self.pc,"YueKa",1) end
    self:Refresh()
    if self.mode then self:Popup(self.mode) end
    if action=="wear" then
        self.pending=nil
        self:Notify(not ok and "保存失败，请重试" or self.worn and ("已佩戴 · "..rows[self.worn].Name) or "已取下称号")
    end
end

function Book:MarkTitleViewed(id)
    local pc=self.pc
    local key=rows[id] and rows[id].Key
    if not key or not pc._TitleClickOffer or not (pc._TitleUnreadKeys and pc._TitleUnreadKeys[key]) then return end
    -- 客户端只提交点过的称号，保存回读成功后的快照决定是否熄灭。
    UnrealNetwork.CallUnrealRPC(pc,pc,"KHDRPC_Call","ServerRPC_TitleBook","viewed",pc._TitleClickOffer,key)
end

function Book:RequestWear()
    if not self.selected or not Titles.IsUnlocked(self.pc,rows[self.selected].Key) then return end
    if self.pending then self:Notify("正在同步称号") return end
    self.serial=self.serial+1
    local id=self.serial
    self.pending=id
    local key=self.selected==self.worn and "" or rows[self.selected].Key
    UnrealNetwork.CallUnrealRPC(self.pc,self.pc,"KHDRPC_Call","ServerRPC_TitleBook","wear",key)
    UGCGameSystem.SetTimer(self,function()
        if self.open and self.pending==id then
            self.pending=nil
            self:Notify("同步超时，正在重新读取")
            self:RequestBookView()
        end
    end,5,false)
end

local function bind(self,name,target,action)
    local button=self["TB"..name]
    if not button or not button.OnClicked then return end
    local callback=function()
        if not self.open then return end
        if target then Motion.PlayButtonTap(self,self["TB"..target],name) end
        action()
    end
    self.handlers[button]=callback
    button.OnClicked:Add(callback,self)
end

-- 退出键与外部销毁可能在同一帧触发；只向原路由归还一次。
local function ReturnToPetMenu(widget)
    if widget._PetPageNotified then return end
    widget._PetPageNotified=true
    local ok=pcall(function() require("Script.Common.UI.PetMenuRouter").Returned(widget) end)
    if not ok then ugcprint("[PetMenu] 返回路由不可用") end
end

-- 保持纸张及点击区的 1920×1080 等比排版。用原有隐藏的纹理引用控件作衬底，
-- 仅在纸张外露出暖色，不缩放文字、不拦截输入。整个窗口纵横比改变时无须重进。
local function FitBook(self)
    local bg=self.TBSourceOff
    if not bg then return end
    local ok=pcall(function()
        local white=UGCObjectUtility.LoadObject(UGCGameSystem.GetUGCResourcesFullPath(
            "Asset/UI/Entry/Textures/T_white1.T_white1"))
        if not white then return end
        local s=bg.Slot
        s:SetZOrder(-1)
        place(bg,-2880,-1620,7680,4320)
        if self.TBShade then place(self.TBShade,-2880,-1620,7680,4320) end
        bg:SetBrushFromTexture(white,false)
        bg:SetColorAndOpacity({R=1,G=0.856,B=0.665,A=1})
        display(bg,true)
    end)
    if not ok then display(bg,false) end
end

-- 不替换字库或字号，仅移除标题类字形上叠着的同色粗描边。
local function ThinText(w)
    if not w then return end
    pcall(function()
        local f=w.Font or w:GetFont()
        local outline=f.OutlineSettings
        if not outline or outline.OutlineSize==0 then return end
        outline.OutlineSize=0
        f.OutlineSettings=outline
        w:SetFont(f)
    end)
end

local function ClearOutlines(self)
    for _,n in ipairs({"ActionText","CatName","Cross","Dialog","ExitLabel","Go","Heading",
        "HelpLabel","Info","MoreLabel","Name","Now","Progress","Section0","Section1",
        "Toast","TotalLabel"}) do ThinText(self["TB"..n]) end
    for i=1,#rows do ThinText(self["TBLabel"..i]) end
    for i=0,2 do ThinText(self["TBNav"..i]) end
    for i=0,4 do ThinText(self["TBSum"..i]) end
end

-- 纸张右侧原有圆环的中心为 (1841,71)，只放整页退出，不与帮助混用。
-- 帮助靠近收集进度；按钮与字形用同一矩形；弹层的 × 只消掉弹层。
local function LayoutActions(self)
    local function box(widget,x,y,w,h)
        if widget and widget.Slot then place(widget,x,y,w,h) end
    end
    local exit=self.TBExit or self.TBHelp
    local label=self.TBExitLabel or self.TBHelpLabel
    if label then label:SetText("×") end
    box(exit,1799,29,84,84)
    box(label,1799,29,84,84)
    if self.TBHelp and self.TBHelpLabel and self.TBHelp~=exit and self.TBHelpLabel~=label then
        box(self.TBHelp,1000,33,76,76)
        box(self.TBHelpLabel,1000,33,76,76)
    else
        if self.TBHelpLabel~=label then display(self.TBHelpLabel,false) end
        if self.TBHelp~=exit then display(self.TBHelp,false) end
    end
    box(self.TBArrow,1290,48,47,47)
    for i=0,2 do
        box(self["TBFilter"..i],1377+135*i,40,135,62)
        box(self["TBNav"..i],1377+135*i,40,135,62)
    end
    box(self.TBDialog,710,225,500,62)
    box(self.TBClose,1236,216,78,78)
    box(self.TBCross,1236,216,78,78)
    box(self.TBDismiss,-2880,-1620,7680,4320)
end

function Book:Construct()
    if self.open then return end
    self._PetPageLeaving,self._PetPageNotified=false,false
    self.pc=UGCGameSystem.GetLocalPlayerController()
    self.pc.TitleBookView=self
    FitBook(self)
    ClearOutlines(self)
    LayoutActions(self)
    self.open=true
    self.supplyReady,self.synced,self.syncFailed=false,false,false
    self.cardDots={}
    self.handlers,self.textures={},{}
    self.plateStates,self.plateClock={},0
    self.serial,self.noticeId,self.tab=0,0,0
    self.category,self.pending=nil,nil
    -- 首屏是全图鉴，选中佩戴中的称号；没有佩戴则先示例可通过玩法获得的称号。
    self.selected=ids[Titles.GetWearing(self.pc)] or ids.Rebirth_5 or 1
    bind(self,self.TBExit and "Exit" or "Help",nil,function()
        if self._PetPageLeaving then return end
        if self.mode then self:Popup(nil); return end
        self._PetPageLeaving=true
        local ok,result=pcall(function() return self:RemoveFromParent() end)
        if not ok or result==false then self._PetPageLeaving=false;return end
        ReturnToPetMenu(self)
    end)
    bind(self,"Category",nil,function() self:Popup("cats") end)
    bind(self,"More",nil,function() self:Popup("sum") end)
    if self.TBExit and self.TBExitLabel then bind(self,"Help",nil,function() self:Popup("help") end) end
    bind(self,"Close",nil,function() self:Popup(nil) end)
    bind(self,"Dismiss",nil,function() self:Popup(nil) end)
    bind(self,"Wear","Action",function()
        local t=rows[self.selected]
        if not t or self.mode then return end
        if Titles.IsUnlocked(self.pc,t.Key) then self:RequestWear()
        elseif t.Key=="YueKa" then
            self.directMonthly=true
            self.sourceKey=t.Key
            self:Popup("source")
        end
    end)
    bind(self,"Current","NowIcon",function()
        if not self.worn then self:Notify(self.owned==0 and "暂未获得称号" or "选择称号后点击佩戴") return end
        self.selected,self.tab,self.category=self.worn,0,nil
        self:Refresh()
        self:MarkTitleViewed(self.worn)
        self:Notify("已定位当前佩戴的称号")
    end)
    for i=0,2 do
        bind(self,"Filter"..i,"Nav"..i,function()
            self.category,self.tab=nil,i
            self:Refresh()
        end)
    end
    for i=1,#order do
        bind(self,"Option"..i,"OptionPet"..i,function()
            if self.mode=="sources" or self.mode=="source" then
                chooseSource(self,i)
            elseif self.mode=="cats" and i==self.sourceIndex then
                self.sourcePage=1
                self:Popup("sources")
            elseif self.mode=="cats" then
                self.category,self.tab=self.options[i-1],0
                self:Popup(nil)
                self:Refresh()
            end
        end)
    end
    for i=1,#rows do
        bind(self,"Choose"..i,"Frame"..i,function()
            local id=self.visibleIds[i]
            if not id then return end
            if self.mode then return end
            self.selected=id
            self:Refresh()
            self:MarkTitleViewed(id)
            Motion.PlayButtonTap(self,self.TBHero,"hero")
        end)
    end
    self:Popup(nil)
    display(self.TBToast,false)
    display(self.TBToastBg,false)
    display(self.TBToastPaw,false)
    self:Refresh()
    self:RequestBookView()
end

function Book:Destruct()
    Supply.Close(self)
    self.sourceOptions,self.monthlyOffer=nil,nil
    for _,dot in pairs(self.cardDots or {}) do dot:RemoveFromParent() end
    self.cardDots,self.dotTexture=nil,nil
    self.plateAnimations,self.plateStates,self.plateClock=nil,nil,nil
    self.open=false
    self.titleRequest=nil
    self._PetPageLeaving=true
    if self.pc and self.pc.TitleBookView==self then self.pc.TitleBookView=nil end
    for button,fn in pairs(self.handlers or {}) do button.OnClicked:Remove(fn,self) end
    self.handlers,self.textures={},{}
    Motion.Release(self)
    ReturnToPetMenu(self)
end

return Book
