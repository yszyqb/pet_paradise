-- 任务中心 · 复用 RenWu_1 / RenWuLan 原有交互，暖纸层只负责显示。
-- 数据来自服务端快照。预览不得使用旧日常属性、调用洗练、乐观发奖或伪造活跃。
local Config = require("Script.Common.Utils.GrowthTaskConfig")
local Rules = require("Script.Common.Utils.GrowthTaskSystem")
local Motion = require("Script.Common.UI.UIMotionKit")
local Layout = require("Script.Common.Utils.WidgetLayoutHelper")
assert(type(Rules.GetSnapshot)=="function" and Config.DayFull==100 and Config.WeekMax==800,
    "TaskCenter data not ready")
local Center = {}
local SCREEN = "Asset/Blueprint/Prefabs/UI/RenWu/RenWu_1.RenWu_1_C"
local SHOP = "Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C"
local Guard = require("Script.Common.UI.FullScreenHudGuard")
local CATEGORIES = {"daily","weekly","guide"}
local TABS = {"日常任务","每周任务","7 日成长"}
local PAGE_SIZE = {5,4,7}
local TIMEOUT = 8
local V = ESlateVisibility
local colors = {gold="DCAC61",quiet="6E7F84",ink="35434A",teal="267065",warm="9D561E"}
-- 复用竖栏的七个原生热区；切页只替换内容，不销毁界面。
local function log(text)
    if ugcprint then ugcprint("[TaskCenter] "..text) end
end
local function tip(text)
    if UGCWidgetManagerSystem and UGCWidgetManagerSystem.ShowTipsUI then
        pcall(UGCWidgetManagerSystem.ShowTipsUI,text)
    end
end
local function click(self,w,key)
    if w then pcall(Motion.PlayButtonTap,self,w,"task_"..key) end
end
local function set(w,text,color)
    w:SetText(text)
    if color and w.SetColorRGBStr then w:SetColorRGBStr(color) end
    w:SetVisibility(V.HitTestInvisible)
end
local function vis(w,on,interactive)
    w:SetVisibility(on and (interactive and V.Visible or V.HitTestInvisible) or V.Collapsed)
end
local function frame(w,x,y,width,height)
    local slot=w.Slot
    slot:SetPosition({X=x,Y=y})
    slot:SetSize({X=width,Y=height})
end
local function paint(w,name)
    local path="Asset/UI/TaskList/"..name.."."..name
    local tex=UGCObjectUtility.LoadObject(UGCGameSystem.GetUGCResourcesFullPath(path))
    if tex then w:SetBrushFromTexture(tex,false) end
end
local function clear(self,state,key)
    local h=state[key]
    if h then pcall(UGCGameSystem.ClearTimer,self,h); state[key]=nil end
end
local function cancelRequest(s)
    if s.callback and s.bridge and s.bridge.Cancel then
        pcall(s.bridge.Cancel,s.pc,s.callback)
    end
    s.callback,s.pc=nil,nil
end
local function detach(self)
    local s=self.TaskV2
    if not s then return end
    self.TaskV2=nil
    s.closed=true
    if s.visit then s.visit.resume=nil;s.visit=nil end
    clear(self,s,"resumeTimer")
    clear(self,s,"syncRetry")
    if s.guard then Guard.Exit(s.guard);s.guard=nil end
    clear(self,s,"timeout")
    cancelRequest(s)
    if self.RenWuLan then self.RenWuLan.ParentWidget=nil end
end
local function isLive(self,s)
    return not s.closed and self.TaskV2==s
end

-- 仅测量一致的 CanvasPanel 子项。首次进场先检查全部必要控件，缺失则交回旧页。
local slots={
    TextBlock_312={859,256,895,466},
    Image_Reward1={861,303,886,8}, Image_Reward2={861,303,886,8},
    TextBlock_RewardSoloCount={852,848,646,148},
    TextBlock_Reward2Count={1526,935,215,55},
    Image_RewardSolo={563,110,210,54}, TextBlock_Reward1Count={568,118,179,42},
}
local function resolve(self)
    if not self.Button_54 or not self.Button_98 or not self.RenWuLan or
       not self.RenWuLan.ApplyRows or not self.RenWuLan.GetRowWidgets then return end
    local widgets={}
    for name in pairs(slots) do
        local w=self:ResolveWidget(name)
        if not w or not w.Slot or not w.Slot.SetPosition or not w.Slot.SetSize then return end
        if name=="Image_RewardSolo" and (not w.OnMouseButtonDownEvent or not w.OnMouseButtonDownEvent.Bind) then return end
        widgets[name]=w
    end
    for _,name in ipairs({"TextBlock_67","TextBlock_391","TextBlock_RewardLabel",
        "TextBlock_Title","Image_386","CanvasPanel_ItemGet"}) do
        widgets[name]=self:ResolveWidget(name)
        if not widgets[name] then return end
    end
    for i=1,3 do
        for _,prefix in ipairs({"Image_Tab","TextBlock_Tab","Image_TabLine"}) do
            local name=prefix..i
            widgets[name]=self:ResolveWidget(name)
            if not widgets[name] then return end
        end
    end
    for i=1,7 do
        local bg,txt=self.RenWuLan:GetRowWidgets(i)
        if not bg or not txt then return end
    end
    return widgets
end

local function prepare(w)
    for name,r in pairs(slots) do frame(w[name],r[1],r[2],r[3],r[4]) end
    set(w.TextBlock_Title,"任务中心")
    set(w.TextBlock_Reward1Count,"原有任务  >",colors.ink)
    paint(w.Image_RewardSolo,"TaskListItem")
    vis(w.Image_RewardSolo,true,true)
    vis(w.CanvasPanel_ItemGet,false)
    paint(w.Image_Reward1,"TaskListSelectMask")
    paint(w.Image_Reward2,"TaskListSelectMask")
    if w.Image_Reward1.SetColorAndOpacity then
        w.Image_Reward1:SetColorAndOpacity({R=0.23,G=0.30,B=0.33,A=0.47})
        w.Image_Reward2:SetColorAndOpacity({R=0.93,G=0.58,B=0.13,A=1})
    end
    for i=1,3 do vis(w["Image_Tab"..i],true,true) end
end

local function current(s)
    return s.rows and s.rows[s.selected]
end
local function focusGoal(r)
    if not r.subtasks then return r end
    for _,g in ipairs(r.subtasks) do if not g.complete and not g.unavailable then return g end end
    for _,g in ipairs(r.subtasks) do if not g.complete then return g end end
    return r
end
local ROUTES={
    spin="wheel", reborn="reborn", petReborn="reborn",
    dexUnlock="dex", dexLevel="dex", dexPoints="dex",
    talent="talent", diligence="talent", baseTalentMin="talent",
    slot2="entry", polish="entry", blueAffix="entry",
}
local HINTS={
    login="进入主城后，由服务器核对登录记录", care="前往食品区、清洁区或游乐设施，给宠物做护理",
    work="到已解锁的打工区，选择宠物并完成打工", perfectWork="先照顾好宠物，再到打工区完成完美打工",
    giftHit="前往主城，攻击惊喜礼盒", giftGold="前往主城，单次攻击惊喜礼盒获得至少 1000 金币",
    assist="到其他玩家的打工宠物旁助力", cityAssist="帮助同城好友的打工宠物",
    ride="前往游乐场，乘坐摩天轮、木马或跳楼机", species="收集不同种类的宠物", pets="继续收集宠物",
    petLevel="为宠物积累经验，提升等级", enterArea3="前往 3 级打工区", enterArea11="前往 11 区初级打工区",
    starUp="给宠物升星，或解锁第 2 个词条槽", cp="继续培养宠物并提升战力", guideDone="在成长页中查看未完成的子任务",
    polish="在宠物词条页选择宠物，确认费用后洗练", blueAffix="在宠物词条页选择宠物，确认费用后洗练",
}
local function valid(snap)
    if type(snap)~="table" then return false end
    for k,count in pairs({daily=10,weekly=8,dailyBoxes=5,weeklyBoxes=4,guide=7}) do
        if type(snap[k])~="table" or #snap[k]~=count then return false end
        for _,r in ipairs(snap[k]) do
            if type(r)~="table" or type(r.name)~="string" or type(r.rewardText)~="string"
                or type(r.desc)~="string" or not r.id then return false end
        end
    end
    return true
end
local function points(s)
    local d=s.tab==1
    local known=s.snap.ready and ((d and s.snap.dayActivityKnown) or (not d and s.snap.weekActivityKnown))
    return known and (d and s.snap.dayActivity or s.snap.weekActivity) or nil,d and Config.DayFull or Config.WeekMax
end
local function meter(s)
    local w=s.w
    local v,cap=points(s)
    local on=s.tab~=3 and v~=nil
    vis(w.Image_Reward1,on)
    vis(w.Image_Reward2,on and v>0)
    if on and v>0 then
        w.Image_Reward2.Slot:SetSize({X=886*math.min(1,v/cap),Y=8})
    end
end
local function growthHeader(s)
    return s.snap.loginDays and ("累计登录 "..s.snap.loginDays.." 天") or "累计登录 待同步"
end
local function header(s)
    if s.tab==3 then return growthHeader(s).."    ·    "..Config.Refresh.guide end
    local v,cap=points(s)
    local name=s.tab==1 and "今日" or "本周"
    local text=v and (tostring(v).." / "..cap) or "待同步"
    if v and v>cap then text=v.."  ·  "..cap.." 档已满" end
    return name.."活跃  "..text.."      "..Config.Refresh[CATEGORIES[s.tab]]
end
local function safeProgress(s,r)
    if not s.snap.ready then return "待同步" end
    if r.threshold and not points(s) then return "待同步" end
    return r.progressText or "待同步"
end
local function mayClaim(s)
    return s.snap.ready and not s.stale and not s.snap.claimPending
end
local function stateLabel(s,r)
    if s.busy=="claim" and s.claimRow==r then return "领取中" end
    if s.busy=="read" then return "同步中" end
    if not s.snap.ready or s.stale then return "重试同步" end
    if r.locked then return s.snap.loginDays and "未解锁" or "待同步" end
    if r.claimed then return "已领取" end
    if s.snap.claimPending and r.claimable then return "核对领取" end
    if r.claimable and s.bridge and s.bridge.Claim and mayClaim(s) and not r.unavailable then return "领取" end
    if r.threshold then return "查看奖励" end
    if r.complete then return "查看详情" end
    local goal=focusGoal(r)
    if goal.unavailable and (goal.event=="polish" or goal.event=="blueAffix") then return "查看说明" end
    if ROUTES[goal.event] then return "前往" end
    if goal.event=="login" then return "刷新" end
    return "查看指引"
end
local function body(s,r)
    local lines={header(s),""}
    if r.subtasks then
        for i,g in ipairs(r.subtasks) do
            local mark=(s.snap.ready and g.complete) and "已达成" or safeProgress(s,g)
            lines[#lines+1]=i..".  "..g.desc.."    "..mark
        end
        if r.day==7 then lines[#lines+1]="两项目标都达成后，才满足终章条件。" end
        if r.day==4 then lines[#lines+1]="每次成功洗练计 1 次，锁定保留的词条不算新洗出。" end
    else
        lines[#lines+1]=r.desc..(r.activity>0 and ("    活跃 +"..r.activity) or "")
        lines[#lines+1]="进度    "..safeProgress(s,r)
        lines[#lines+1]=""
        lines[#lines+1]=s.tab==1 and "日箱    20   /   40   /   60   /   80   /   100" or
            "周箱    200   /   400   /   600   /   800"
        if s.tab==2 and r.threshold==800 then
            lines[#lines+1]="50 枚碎片可合成 1 个自选箱。本档奖励为 10 枚碎片。"
        end
    end
    local note=s.error or s.note or (s.snap.claimPending and "有奖励正在核对，进度仍可查看。") or r.unavailable
    if s.busy then note=s.busy=="read" and "正在同步任务进度…" or "正在等待服务器确认，请勿重复领取。" end
    if not note and r.complete and not r.claimed and stateLabel(s,r)~="领取" then note="目标已达成，请刷新进度后领取。" end
    if note then lines[#lines+1]=""; lines[#lines+1]=note end
    return table.concat(lines,"\n")
end

-- DAILY_JOURNAL_NATIVE_BEGIN
-- DailyJournal is a *saved* Widget Blueprint layer, not a runtime-created widget.
-- Keep native RenWu delegates and the separate old page intact, including reward routes.
local Journal={}
local journalNames={"Plate","Exit","Pill","PillLabel","Caption","Tab1","TabText1","Tab2","TabText2","Tab3","TabText3","Row1","Text1","Row2","Text2","Row3","Text3","Row4","Text4","Row5","Text5","Row6","Text6","Row7","Text7","Activity","Refresh","Meter","Name","Status","Body","BodyDense","RewardLabel","Prize","PrizeDense","Action","ActionLabel","QuietAsset"}
local function skinData(self)
    local d={host=self:ResolveWidget("DailyJournal"),tex={}}
    if not d.host then return nil end
    for _,key in ipairs(journalNames) do
        d[key]=self:ResolveWidget("Dly"..key)
        if not d[key] then return nil end
    end
    for _,name in ipairs({"Action", "Box", "Done", "Exit", "Focus", "Hint", "Pill", "Plate", "Quiet", "Row", "Tab", "Track"}) do
        local n="T_Daily_"..name
        local path="Asset/UI/TaskList/DailyJournal/"..n.."/"..n.."."..n
        local img=UGCObjectUtility.LoadObject(UGCGameSystem.GetUGCResourcesFullPath(path))
        if not img then return nil end
        d.tex[name]=img
    end
    return d
end
local function journalFrames(self,s)
    local d=s.journal
    if not d then return end
    local w=s.w
    frame(self.Button_54,1783,31,110,110)
    frame(self.Button_98,1481,816,300,109)
    frame(w.Image_RewardSolo,70,32,225,72)
    frame(w.Image_Tab1,91,167,201,73)
    frame(w.Image_Tab2,302,167,201,73)
    frame(w.Image_Tab3,513,167,201,73)
    frame(self.RenWuLan,96,250,612,730)
end
local function estimateRows(v,cap)
    local lines=0
    for t in (v.."\n"):gmatch("(.-)\n") do
        local n=#t:gsub("[\128-\191]",""):gsub("[\032-\126]","")
        local latin=select(2,t:gsub("[\032-\126]",""))
        lines=lines+math.max(1,math.ceil((n+latin*.62)/cap))
    end
    return lines
end
local function dual(a,b,txt,cols,rows)
    if estimateRows(txt,cols)<=rows then
        set(a,txt);vis(b,false)
    else
        set(b,txt);vis(a,false)
    end
end
-- 原生分页独立于不可命中的显示层；缺控件时维持原单行导航。
local function wirePager(self,s)
    local p={}
    for _,key in ipairs({"Panel","Prev","Next","PrevLabel","NextLabel","Count"}) do
        p[key]=self:ResolveWidget("DlyPager"..key)
        if not p[key] then return end
    end
    if not p.Panel.Slot or not p.Panel.Slot.SetPosition then return end
    vis(p.Panel,false)
    if not self.TaskPagerBound then
        local function turn(owner,n)
            local live=owner.TaskV2
            if not live or not live.pager or live.page~=n or live.boxes or live.tab==3 or live.guideOpen or live.visit then return end
            local idx=live.pager.row
            if idx and live.rows and live.rows[idx] and live.rows[idx].nav=="page" then owner:OnTaskRowClicked(idx) end
        end
        p.Prev.OnMouseButtonDownEvent:Bind(function(owner) turn(owner,2) end,self)
        p.Next.OnMouseButtonDownEvent:Bind(function(owner) turn(owner,1) end,self)
        self.TaskPagerBound=true
    end
    s.pager=p
end
function Journal.Setup(self,s)
    local ok,j=pcall(skinData,self)
    if not ok or not j then return end
    s.journal=j
    pcall(wirePager,self,s)
    set(j.PillLabel,"原有任务")
    set(j.Caption,"任务中心")
    journalFrames(self,s)
    vis(j.host,true) -- HitTestInvisible: input remains on original buttons/images.
end
function Journal.Click(self,s,k,key,orig)
    click(self,s.journal and s.journal[k] or orig,key)
end
function Journal.Detail(self,s,r,label)
    local d=s.journal
    if not d then return end
    local v,cap=points(s)
    local sync=not s.snap.ready or (r.threshold and v==nil)
    local state=sync and (s.error and "同步未成功" or "待同步") or r.locked and (s.snap.loginDays and "未解锁" or "待同步") or label=="领取中" and label or r.claimed and "已领取" or
        (r.complete and ((label=="领取") and "可领取" or "已达成")) or
        (r.unavailable and not r.subtasks and "暂未开放" or "进行中")
    local c=(sync or r.unavailable) and "947454" or (r.complete or r.claimed) and "448456" or "B55B22"
    local total=s.tab==1 and (Config.DayMax or cap) or cap
    local top=s.tab==3 and growthHeader(s) or (s.tab==1 and "今日活跃   " or "本周活跃   ")..
        (v and (v.." / "..total) or "待同步")
    local refresh=Config.Refresh[CATEGORIES[s.tab]] or ""
    if s.stale and s.snap.ready then refresh="上次同步  ·  "..refresh
    elseif s.tab~=3 and v and v>=cap and cap<total then refresh=cap.." 档已满  ·  "..refresh end
    set(d.Activity,top)
    set(d.Refresh,refresh)
    local ratio=s.tab==3 and 0 or (v and math.min(1,math.max(0,v/total)) or 0)
    vis(d.Meter,ratio>0)
    if ratio>0 then d.Meter.Slot:SetSize({X=math.max(1,959*ratio),Y=18}) end
    set(d.Name,r.name)
    set(d.Status,state,c)
    local detailText=body(s,r):gsub("^[^\n]*\n\n",""):gsub("\n\n","\n")
    dual(d.Body,d.BodyDense,detailText,30,5)
    set(d.RewardLabel,r.threshold and "宝箱奖励" or r.subtasks and "阶段奖励" or "任务奖励")
    local tx=r.rewardText:gsub(" %+ ","  ·  ")
    dual(d.Prize,d.PrizeDense,tx,15,2)
    d.Action:SetBrushFromTexture(d.tex[(label=="领取" or label=="前往") and "Action" or "Quiet"],false)
    set(d.ActionLabel,label)
    for i,name in ipairs(TABS) do
        vis(d["Tab"..i],i==s.tab)
        set(d["TabText"..i],name,i==s.tab and "FFFDF4" or "83582D")
    end
    local pager=s.pager
    if pager then pager.row=nil;vis(pager.Panel,false) end
    for i=1,7 do
        local a=s.rows[i]
        local bg,txt=d["Row"..i],d["Text"..i]
        vis(bg,a~=nil)
        vis(txt,a~=nil)
        if a then
            local kind=a.nav=="page" and "Hint" or a.nav=="boxes" and "Box" or a.nav and "Hint"
                or i==s.selected and "Focus" or a.claimed and "Done" or "Row"
            bg:SetBrushFromTexture(d.tex[kind],false)
            local title=s.journalSpecs[i].Name or ""
            if a.nav=="boxes" then title=title:gsub("%s*>$","") end
            set(txt,title,kind=="Box" and "FFFFFF" or kind=="Focus" and "9F5013" or kind=="Done" and "46754A" or "704A29")
            if a.nav=="page" and pager then
                pager.row=i
                pager.Panel.Slot:SetPosition({X=96,Y=250+(i-1)*104})
                vis(bg,false);vis(txt,false)
                local bar,oldTitle=self.RenWuLan:GetRowWidgets(i)
                vis(bar,false);vis(oldTitle,false)
                local first=s.page==1
                pager.Prev:SetBrushFromTexture(first and d.tex.Pill or d.tex.Tab,false)
                pager.Next:SetBrushFromTexture(first and d.tex.Tab or d.tex.Pill,false)
                set(pager.PrevLabel,"<  上一页",first and "A18463" or "673910")
                set(pager.NextLabel,"下一页  >",first and "673910" or "A18463")
                set(pager.Count,s.page.." / 2","81552F")
                vis(pager.Prev,true,not first);vis(pager.Next,true,first)
                pager.Panel:SetVisibility(V.SelfHitTestInvisible)
            end
        end
    end
end
-- DAILY_JOURNAL_NATIVE_END


local function detail(self,s)
    local r=current(s)
    if not r then return end
    local w=s.w
    local count=not s.snap.ready and "待同步" or r.locked and "未解锁" or (r.claimed and "已领取" or
        r.altEvent and (r.complete and "已达成" or "进行中") or safeProgress(s,r))
    self.DetailCounterText=count
    set(w.TextBlock_67,r.name)
    set(w.TextBlock_391,count)
    set(w.TextBlock_312,body(s,r))
    set(w.TextBlock_RewardLabel,r.threshold and "宝箱奖励" or r.subtasks and "阶段奖励" or "任务奖励")
    set(w.TextBlock_RewardSoloCount,(r.rewardText:gsub(" %+ ","\n")))
    meter(s)
    local label=stateLabel(s,r)
    local n=label:gsub("[\128-\191]",""):len()
    -- 原生数量文本靠右对齐，按全角字宽让按钮文案落在按钮中央。
    frame(w.TextBlock_Reward2Count,1526,940,131+13*n,53)
    set(w.TextBlock_Reward2Count,label,colors.ink)
    if s.lastLabel~=label then
        paint(w.Image_386,(label=="已领取" or s.busy) and "TaskListItemGray" or "TaskListItem")
        s.lastLabel=label
    end
    vis(w.Image_386,true)
    self.Button_98:SetIsEnabled(true)
    vis(self.Button_98,true,true)
    Journal.Detail(self,s,r,label)
end
-- ScaleToFit 先处理 DPI 和等比布局，再只补齐留边的轴。画面和热区共用设计画布。
local function fitTaskViewport(self,s)
    if not WidgetLayoutLibrary or not WidgetLayoutLibrary.GetViewportSize then return end
    local size=WidgetLayoutLibrary.GetViewportSize(self)
    if not size or size.X<=0 or size.Y<=0 then return end
    if s.viewportW==size.X and s.viewportH==size.Y then return end
    local canvas=self:ResolveWidget("SizeBox_0")
    if not canvas then return end
    local ratio=(size.X/1920)/(size.Y/1080)
    canvas:SetRenderTransformPivot({X=.5,Y=.5})
    canvas:SetRenderScale({X=math.max(1,ratio),Y=math.max(1,1/ratio)})
    s.viewportW,s.viewportH=size.X,size.Y
end
local function render(self,s)
    if not isLive(self,s) then return end
    fitTaskViewport(self,s)
    local view=s.snap
    local list=view[CATEGORIES[s.tab]]
    if s.boxes then list=s.tab==1 and view.dailyBoxes or view.weeklyBoxes end
    local perPage=PAGE_SIZE[s.tab]
    local start=(s.page-1)*perPage
    local rows,specs={},{}
    local canClaim=mayClaim(s)
    local function add(r,label,ready)
        rows[#rows+1]=r
        specs[#specs+1]={Name=label,Claimable=canClaim and (ready or r.claimable==true),Claimed=r.claimed==true}
    end
    for i=start+1,math.min(start+perPage,#list) do
        local row=list[i]
        local prefix=""
        if row.subtasks then prefix="第 "..i.." 天    "
        elseif row.threshold then prefix=row.threshold.."   " end
        local tag=row.locked and s.snap.loginDays and "  未解锁" or canClaim and row.claimable and "  可领取" or ""
        add(row,prefix..row.name..tag)
    end
    if s.tab~=3 then
        if s.boxes then
            add({nav="back"},s.tab==1 and "<  返回日常任务" or "<  返回每周任务")
        else
            add({nav="page"},s.page==1 and "下一页   1 / 2  >" or "<  上一页   2 / 2")
            local ready=0
            for _,box in ipairs(s.tab==1 and view.dailyBoxes or view.weeklyBoxes) do
                if canClaim and box.claimable then ready=ready+1 end
            end
            add({nav="boxes"},ready>0 and ("活跃宝箱   "..ready.." 可领") or "活跃宝箱     >")
        end
    end
    if not rows[s.selected] or rows[s.selected].nav then s.selected=1 end
    s.rows=rows
    self.ActiveTab,self.ActiveRows,self.SelectedRow=s.tab,rows,s.selected
    for i,label in ipairs(TABS) do
        local selected=s.tab==i
        set(s.w["TextBlock_Tab"..i],label,selected and colors.gold or colors.quiet)
        vis(s.w["Image_TabLine"..i],selected)
    end
    s.journalSpecs=specs
    self.RenWuLan:ApplyRows(specs)
    for i,r in ipairs(rows) do
        local _,title=self.RenWuLan:GetRowWidgets(i)
        if title and title.SetColorRGBStr then
            title:SetColorRGBStr(r.nav and colors.teal or i==s.selected and colors.warm or colors.ink)
        end
    end
    self:RenderSelectedBars()
    detail(self,s)
end

local function confirmed(view,r)
    if type(view)~="table" or not view.ready then return false end
    local key=({dailyBox="dailyBoxes",weeklyBox="weeklyBoxes"})[r.category] or r.category
    for _,line in ipairs(view[key] or {}) do if line.id==r.id then return line.claimed==true end end
    return false
end
-- 每次请求、离开页面和超时都会使旧回包失效。失败不预扣、不本地置已领。
local function request(self,s,claim,fresh,attempt)
    if not isLive(self,s) or s.busy then return false end
    clear(self,s,"syncRetry")
    attempt=attempt or 0
    local bridge=s.bridge
    local pc=self:GetPlayerController()
    if not pc or not bridge or not bridge.Read then
        s.error="当前无法取得任务进度，请稍后重试。"
        s.stale=true
        render(self,s)
        return false
    end
    if claim and (not bridge.Claim or not claim.claimable or not mayClaim(s) or
        claim.claimed or claim.unavailable or not claim.complete or claim~=current(s)) then
        return false
    end
    if not claim then
        local ok,now=pcall(UGCGameSystem.GetTimeSeconds,self)
        if ok and type(now)=="number" then
            if s.lastRead and now>=s.lastRead and now-s.lastRead<0.45 then
                tip("正在更新，请稍后重试。")
                return false
            end
            s.lastRead=now
        end
    end
    s.serial=s.serial+1
    local serial=s.serial
    s.error,s.note=nil,nil
    s.busy=claim and "claim" or "read"
    s.claimRow=claim
    local oldDay,oldWeek=s.snap.day,s.snap.week
    local function receive(view,err,code)
        if not isLive(self,s) or serial~=s.serial or not s.busy then return end
        clear(self,s,"timeout")
        cancelRequest(s)
        s.busy,s.claimRow=nil,nil
        local accepted=valid(view) and view.ready==true
        if accepted then
            s.snap=view
            s.stale=false
            if view.testing then s.note="模拟日期仅测试进度，恢复真实时间后可领奖。" end
            if claim then
                local same=claim.category=="guide" or
                    ((claim.category=="daily" or claim.category=="dailyBox") and oldDay==view.day) or
                    ((claim.category=="weekly" or claim.category=="weeklyBox") and oldWeek==view.week)
                if same and confirmed(view,claim) then
                    tip(claim.name..(view.queued and " · 已登记，部分道具待补发" or " · 已领取"))
                else
                    s.error=err or (view.claimPending and "奖励正在核对，暂勿重复领取。") or "本次领取未确认。"
                    -- 写档结果未确认但无已知待确认凭据时，只允许先做一次权威查询。
                    if not view.claimPending and (code=="claimFailed" or not code) then s.stale=true end
                    tip(s.error)
                end
            end
        else
            -- 保留已显示的权威数据作为上次快照，但不可凭旧快照继续领奖。
            s.stale=true
            s.error=type(err)=="string" and err~="" and err or "任务同步失败，请重试。"
            if claim then tip("本次领取未确认，请先核对进度。") end
        end
        -- 所有页签共用一份快照。领奖异常只补查，不重发领取请求。
        local retryRead=not accepted and (code=="wait" or code=="busy" or code=="missing" or code=="timeout")
        if attempt<2 and (s.snap.claimPending or (claim and s.stale) or retryRead) then
            local scheduled,h=pcall(UGCGameSystem.SetTimer,self,function()
                if not isLive(self,s) or serial~=s.serial then return end
                s.syncRetry=nil
                if not s.visit and not s.guideOpen and not s.busy then
                    request(self,s,nil,true,attempt+1)
                end
            end,attempt==0 and .7 or (s.snap.claimPending and 2 or 1.4),false)
            if scheduled and h then s.syncRetry=h end
        end
        render(self,s)
    end
    render(self,s)
    local ok,timer=pcall(UGCGameSystem.SetTimer,self,function()
        receive(nil,"同步超时，请重试。","timeout")
    end,TIMEOUT,false)
    if not ok or not timer then
        receive(nil,"当前无法同步，请稍后重试。")
        return false
    end
    s.timeout=timer
    s.pc,s.callback=pc,receive
    local sent,result,err
    if claim then
        sent,result,err=pcall(bridge.Claim,pc,claim.category,claim.id,receive,oldDay,oldWeek)
    else
        sent,result,err=pcall(bridge.Read,pc,receive,fresh or s.stale or s.snap.claimPending)
    end
    if not sent or result~=true then
        receive(nil,sent and err or "连接失败，点击当前页签重试。")
        return false
    end
    return true
end

-- 原生指引是 DailyJournal 的同级弹层，不能放在 HitTestInvisible 的显示树内。
local function dismiss(self,s)
    if not s.guideOpen then return end
    s.guideOpen=false
    vis(s.guide.Panel,false)
end
local function setupGuide(self,s)
    local g={}
    for _,key in ipairs({"Panel","Card","Dim","Close","OK","Name","Goal","Progress","Hint"}) do
        g[key]=self:ResolveWidget("DlyGuide"..key)
        if not g[key] then return end
    end
    vis(g.Panel,false)
    if not self.TaskGuideBound then
        local function done(owner)
            if owner.TaskV2 then dismiss(owner,owner.TaskV2) end
        end
        g.Close.OnMouseButtonDownEvent:Bind(done,self)
        g.OK.OnMouseButtonDownEvent:Bind(done,self)
        self.TaskGuideBound=true
    end
    s.guide=g
end
local function showGuide(self,s,r,g,message)
    local ui=s.guide
    if not ui then return false end
    set(ui.Name,r.name)
    set(ui.Goal,g.desc or r.desc)
    set(ui.Progress,"当前进度   "..safeProgress(s,g))
    set(ui.Hint,message)
    s.guideOpen=true
    vis(ui.Panel,true,true)
    local ok,group=pcall(Motion.PlayPanelOpen,self,ui.Card,{StartScale=.95})
    if not ok or not group then pcall(Motion.ResetWidgetRender,ui.Card) end
    return true
end
local function blocked(s)
    return s.visit or s.guideOpen
end

-- 保留原任务实例和 HUD 锁，子页确认打开后才折叠；失败不离开。仅此子页可消费回程票。
local function visit(self,s,kind)
    local menu=_G._OpenShopWidget
    local pc=self:GetPlayerController()
    if not menu or not pc or not menu.OpenTaskTarget then return false end
    local ticket={}
    s.visit=ticket
    local ok,page=pcall(menu.OpenTaskTarget,menu,kind,s.guard)
    if not ok or not page or not isLive(self,s) then s.visit=nil;return false end
    local probed,shown=pcall(function() return page:IsInViewport() end)
    if probed and shown==false then s.visit=nil;return false end
    local before=self:GetVisibility()
    ticket.resume=function()
        if not isLive(self,s) or s.visit~=ticket then return end
        s.visit=nil
        if menu~=_G._OpenShopWidget or pc~=self:GetPlayerController() then
            detach(self)
            self:RemoveFromParent()
            return
        end
        self:SetVisibility(before)
        local function refresh()
            s.resumeTimer=nil
            if isLive(self,s) and not blocked(s) and not s.busy then request(self,s) end
        end
        -- 快开快退也要避开任务 RPC 读节流；新跳转或销毁取消延迟刷新。
        local timed,now=pcall(UGCGameSystem.GetTimeSeconds,self)
        local dt=timed and type(now)=="number" and s.lastRead and now-s.lastRead
        if dt and dt>=0 and dt<.45 then
            local setOk,h=pcall(UGCGameSystem.SetTimer,self,refresh,.5-dt,false)
            if setOk and h then s.resumeTimer=h;return end
        end
        refresh()
    end
    clear(self,s,"resumeTimer")
    page.TaskReturnTicket=ticket
    self:SetVisibility(V.Collapsed)
    return true
end

local function switchTab(self,s,index)
    if blocked(s) then return end
    if not TABS[index] then return end
    Journal.Click(self,s,"TabText"..index,"tab"..index,s.w["TextBlock_Tab"..index])
    if index==s.tab and not s.boxes and s.page==1 then
        if s.busy then tip("正在同步，请稍候。") else request(self,s) end
        return
    end
    s.tab,s.page,s.selected,s.boxes=index,1,1,false
    s.note=nil
    render(self,s)
end
local function selectRow(self,s,index)
    if blocked(s) then return end
    local r=s.rows[index]
    if not r then return end
    local bg=self.RenWuLan:GetRowWidgets(index)
    Journal.Click(self,s,"Row"..index,"row"..index,bg)
    s.note=nil
    if r.nav=="page" then
        s.page,s.selected=3-s.page,1
    elseif r.nav=="boxes" then
        s.savedPage,s.savedSelection=s.page,s.selected
        s.page,s.selected,s.boxes=1,1,true
    elseif r.nav=="back" then
        s.page,s.selected,s.boxes=s.savedPage or 1,s.savedSelection or 1,false
    else s.selected=index end
    render(self,s)
end
local function action(self,s)
    local r=current(s)
    if not r then return end
    local label=stateLabel(s,r)
    if s.busy then tip("正在同步，请稍候。");return end
    if label=="刷新" or label=="重试同步" or label=="核对领取" then request(self,s,nil,true);return end
    if r.locked then tip(r.unavailable);return end
    if label=="领取" then request(self,s,r);return end
    if label=="已领取" then tip("奖励已领取。");return end
    if r.threshold then
        s.note=not points(s) and "待同步" or r.unavailable or (r.complete and "已达到本档活跃度，请刷新进度后领取。" or
            "本档还差 "..math.max(0,r.threshold-r.progress).." 活跃。")
        detail(self,s)
        tip(r.rewardText)
        return
    end
    if r.complete then
        s.note=r.unavailable or "目标已达成，请刷新进度后领取。"
        detail(self,s)
        tip(s.note)
        return
    end
    local g=focusGoal(r)
    local route=ROUTES[g.event]
    if label=="前往" and route then
        if not visit(self,s,route) then tip("此功能暂时无法打开，请稍后再试。") end
        return
    end
    local message=label=="查看说明" and g.unavailable or HINTS[g.event] or "请从主菜单进入对应功能。"
    if showGuide(self,s,r,g,message) then return end
    -- 原生控件未装好时，保留原说明，不创建 Lua 浮层。
    s.note=message
    detail(self,s)
    tip(message)
end

local function openOld(self,s)
    if not isLive(self,s) or blocked(s) then return end
    Journal.Click(self,s,"Pill","old",s.w.Image_RewardSolo)
    if s.busy=="claim" then tip("请等待服务器确认领取。"); return end
    local page
    local ok,result=pcall(function()
        local pc=self:GetPlayerController()
        local cls=UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath(SCREEN))
        if not pc or not cls then return false end
        page=UserWidget.NewWidgetObjectBP(pc,cls)
        if not page then return false end
        page.bUseOriginalTaskPage=true
        return page:AddToViewport(1000)~=false
    end)
    if ok and result then
        -- 释放全屏占用后恢复旧页使用的商店布局。
        detach(self)
        if not Guard.IsActive() then Layout.SetLayout(UGCGameSystem.GetUGCResourcesFullPath(SHOP)) end
        self:RemoveFromParent()
    else
        if page then pcall(function() page:RemoveFromParent() end) end
        tip("原有任务暂时无法打开。")
    end
end

function Center.Attach(T)
    if T.TaskCenterBound then return end
    local original={}
    for _,name in ipairs({"Construct","Destruct","RefreshAll","OnTabClicked","OnTaskRowClicked",
        "Button_54_OnClicked","Button_98_OnClicked"}) do original[name]=T[name] end
    function T:Construct()
        if self.TaskV2 then return end
        -- 设计器预览层默认可见。旧页和资源不全时始终让出原界面。
        local host=self:ResolveWidget("DailyJournal")
        if host then vis(host,false) end
        local pager=self:ResolveWidget("DlyPagerPanel")
        if pager then vis(pager,false) end
        if self.bUseOriginalTaskPage then return original.Construct(self) end
        local ok,w=pcall(resolve,self)
        if not ok or not w then
            log("原生控件不完整，使用原有任务。")
            return original.Construct(self)
        end
        local hasBridge,bridge=pcall(require,"Script.Common.Utils.TaskCenterBridge")
        local s={w=w,tab=1,page=1,selected=1,snap=Rules.GetSnapshot(nil),serial=0,
            bridge=hasBridge and bridge or nil}
        self.TaskV2=s
        self.RenWuLan.ParentWidget=self
        -- 根槽位已四向拉伸，设计画布和原生按钮共用同一个缩放变换。
        local scale=self:ResolveWidget("ScaleBox_0")
        if scale and scale.SetStretch then scale:SetStretch(2) end -- EStretch.ScaleToFit
        s.guard="TaskCenter."..tostring(self)
        Guard.Enter(s.guard)
        if self.RenWuLan.CancelEnterMotion then self.RenWuLan:CancelEnterMotion() end
        prepare(w)
        Journal.Setup(self,s)
        if s.journal then pcall(setupGuide,self,s) end
        if not self.TaskButtonsBound then
            self.Button_54.OnClicked:Add(self.Button_54_OnClicked,self)
            self.Button_98.OnClicked:Add(self.Button_98_OnClicked,self)
            self:BindTabClicks()
            w.Image_RewardSolo.OnMouseButtonDownEvent:Bind(function(owner)
                if owner.TaskV2 then openOld(owner,owner.TaskV2) end
            end,self)
            self.TaskButtonsBound=true
        end
        Motion.BindButton(self,self.Button_54,{ExtraKey="task_close"})
        Motion.BindButton(self,self.Button_98,{ExtraKey="task_action"})
        request(self,s)
    end
    function T:RefreshAll()
        local s=self.TaskV2
        if not s then
            if self.TaskButtonsBound then return end
            return original.RefreshAll(self)
        end
        render(self,s)
    end
    function T:OnTabClicked(index)
        local s=self.TaskV2
        if not s then
            if self.TaskButtonsBound then return end
            return original.OnTabClicked(self,index)
        end
        switchTab(self,s,index)
    end
    function T:OnTaskRowClicked(index)
        local s=self.TaskV2
        if not s then
            if self.TaskButtonsBound then return end
            return original.OnTaskRowClicked(self,index)
        end
        selectRow(self,s,index)
    end
    function T:Button_98_OnClicked()
        local s=self.TaskV2
        if not s then
            if self.TaskButtonsBound then return end
            return original.Button_98_OnClicked(self)
        end
        if blocked(s) then return end
        if s.journal then Journal.Click(self,s,"Action","tapAction",self.Button_98) end
        action(self,s)
    end
    function T:Button_54_OnClicked()
        if not self.TaskV2 then
            if self.TaskButtonsBound then return end
            return original.Button_54_OnClicked(self)
        end
        if self.TaskV2.visit then return end
        if self.TaskV2.guideOpen then dismiss(self,self.TaskV2);return end
        detach(self)
        UGCWidgetManagerSystem.HideWidget(self)
        UGCWidgetManagerSystem.DestroyWidget(self)
    end
    function T:Destruct()
        detach(self)
        original.Destruct(self)
    end
    T.TaskCenterBound=true
end
return Center
