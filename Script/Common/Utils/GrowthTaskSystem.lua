-- 任务中心纯逻辑：只读快照、权威事件归约、领奖预检。此模块绝不自己发奖、存档或请求 RPC。
-- 调用方在服务端校验来源和去重后传 ctx；不能把客户端参数当成 ctx。day/week 是业务自然日和周一。
-- 未知的活跃入账时点、引导开放条件及回溯口径不作推断。无数据时保留整套策划供预览。
local Config = require("Script.Common.Utils.GrowthTaskConfig")
local System = {}
function System.LiveContext(s,area,canClaim)
    return {state=s,server=true,day=s.day,week=s.week,areaIndex=area,canClaim=canClaim,
        policy={activity="complete",livePolish=true,guideEnabled=true,guide15=true,guideTargets={3,3,3,3,3,3,2}}}
end
local groups={daily="daily",weekly="weekly",dailyBox="dailyBoxes",weeklyBox="weeklyBoxes",guide="guide"}
local function isTable(v) return type(v)=="table" end
local function tab(v) if isTable(v) then return v end return {} end
local function integer(v)
    return type(v)=="number" and v>=0 and v<=2147483647 and v==math.floor(v)
end
local function n(v) if integer(v) then return v end return 0 end
local function copy(t)
    if not isTable(t) then return t end
    local o={}
    for k,v in pairs(t) do o[k]=copy(v) end
    return o
end
local function stateOf(player,ctx)
    if isTable(ctx.state) then return ctx.state end
    if not player then return nil end
    local ok,value = pcall(function() return player._Phase2State.TaskProgressV2 end)
    if ok and isTable(value) then return value end
end
-- 只信任同一时区已计算好的日键及周一键，不使用客户端时钟或本地 os.date。
local function dateNum(key)
    if type(key)~="string" then return nil end
    local y,m,d=key:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if not y then return nil end
    y,m,d=tonumber(y),tonumber(m),tonumber(d)
    local leap=y%4==0 and (y%100~=0 or y%400==0)
    local days={31,leap and 29 or 28,31,30,31,30,31,31,30,31,30,31}
    if y<1 or not days[m] or d<1 or d>days[m] then return nil end
    local z=y-1
    local day=z*365+math.floor(z/4)-math.floor(z/100)+math.floor(z/400)+d
    for i=1,m-1 do day=day+days[i] end
    return day
end
local function validPeriod(day,week)
    local d,w=dateNum(day),dateNum(week)
    return d and w and w%7==1 and d>=w and d-w<7
end
function System.NewState(day,week)
    if not validPeriod(day,week) then return nil,"period" end
    return {day=day,week=week,loginDays=0,daily={},weekly={},guide7d={},
        claimed={daily={},dailyBox={},weekly={},weeklyBox={},guide={}}}
end
local function synced(s)
    if not (s and validPeriod(s.day,s.week) and isTable(s.daily) and isTable(s.weekly)
        and isTable(s.guide7d) and isTable(s.claimed)) then return false end
    for key in pairs(groups) do if not isTable(s.claimed[key]) then return false end end
    return true
end
local function serverState(player,ctx)
    if ctx.server~=true or ctx.simulated or ctx.preview then return nil,"authority" end
    if not validPeriod(ctx.day,ctx.week) then return nil,"period" end
    local s=stateOf(player,ctx)
    if not synced(s) then return nil,"not_ready" end
    if s.day>ctx.day or s.week>ctx.week then return nil,"stale" end
    return s
end
-- 仅在已完成读档的权威状态上调用；跨期处理不发放过期奖励，也不清成长记录。
function System.RollPeriod(player,ctx)
    ctx=tab(ctx)
    local s,err=serverState(player,ctx)
    if not s then return nil,err end
    -- 旧档只能证实本周已登录的天数，先迁移再清周数据。断登不补天。
    if s.loginDays==nil then
        local weekDays=n(s.weekly.login)
        s.loginDays=math.max(s.daily.login==1 and 1 or 0,weekDays<=7 and weekDays or 0)
    elseif not integer(s.loginDays) then
        return nil,"invalid_login_days"
    end
    if s.day~=ctx.day then
        s.day,s.daily,s.dayActivity=ctx.day,{},nil
        s.claimed.daily,s.claimed.dailyBox={},{}
    end
    if s.week~=ctx.week then
        s.week,s.weekly,s.weekActivity=ctx.week,{},nil
        s.claimed.weekly,s.claimed.weeklyBox={},{}
    end
    return s
end
function System.BaseGold(areaIndex)
    if not integer(areaIndex) or areaIndex<1 or areaIndex>20 then return nil end
    if areaIndex<10 then return Config.LegacyGold[areaIndex] end
    local ok,area=pcall(require,"Script.Common.Utils.WorkAreaConfig")
    if not ok then return nil end
    local row=tab(tab(area).AREAS)["WorkingArea_"..areaIndex]
    if row and n(row.BaseGold)>0 then return row.BaseGold end
end
function System.RewardText(row,baseGold)
    row=tab(row)
    local out={}
    if n(row.goldFactor)>0 then
        out[1]=n(baseGold)>0 and ("金币×"..(row.goldFactor*baseGold))
            or ("最高区基础金币×"..row.goldFactor)
    elseif n(row.gold)>0 then out[1]="金币×"..row.gold end
    for _,r in ipairs(tab(row.rewards)) do
        -- 22!C15 原始物品名保留在配置；玩家可见处用易懂的别名，避免误认作整箱。
        local label=r.id==8320033 and "SSR 自选箱碎片" or r.name
        out[#out+1]=label.."×"..r.count
    end
    if row.autoCareSeconds then out[#out+1]="全宠保姆体验24h" end
    if row.titleKey then out[#out+1]="永久称号「"..row.titleName.."」" end
    return table.concat(out," + ")
end
-- 日/周只记录增量。登录按自然日去重。周累计等级只传实际升级增量，不能传当前总等级。
local daily,weekly={},{}
for _,r in ipairs(Config.Daily) do daily[r.event]=true end
for _,r in ipairs(Config.Weekly) do
    weekly[r.event]=true
    if r.altEvent then weekly[r.altEvent]=true end
end
local guide={}
for _,stage in ipairs(Config.Guide) do
    for _,r in ipairs(stage.subtasks) do
        if r.event~="guideDone" then guide[r.event]=true end
        if r.altEvent then guide[r.altEvent]=true end
    end
end
-- 里程碑取最高单次值：击打金币不可跨次相加，4项天赋由调用侧给最小值。
local accumulate={cityAssist=true,polish=true,reborn=true,starUp=true}
local function add(bucket,key,value)
    bucket[key]=math.min(2147483647,n(bucket[key])+value)
end
local function wash(key) return key=="polish" or key=="blueAffix" end
function System.OnEvent(player,key,value,ctx)
    ctx=tab(ctx)
    if not daily[key] and not weekly[key] and not guide[key] then return false,"unknown_event" end
    if not integer(value) or value<1 then return false,"value" end
    local policy=tab(ctx.policy)
    if wash(key) and policy.livePolish~=true then return false,"polish_disabled" end
    if guide[key] and not daily[key] and not weekly[key] and policy.guideEnabled~=true then
        return false,"guide_pending"
    end
    local s,err=System.RollPeriod(player,ctx)
    if not s then return false,err end
    if key=="login" then
        if s.daily.login==1 then return false,"same_day" end
        s.loginDays=math.min(2147483647,s.loginDays+1)
        value=1
    end
    if daily[key] then add(s.daily,key,value) end
    if weekly[key] then add(s.weekly,key,value) end
    if guide[key] and policy.guideEnabled==true then
        if accumulate[key] then add(s.guide7d,key,value)
        else s.guide7d[key]=math.max(n(s.guide7d[key]),value) end
    end
    return true
end
local function goal(row,bucket,policy)
    row.progress=math.min(row.target,n(bucket[row.event]))
    row.altProgress=row.altEvent and math.min(row.altTarget,n(bucket[row.altEvent])) or 0
    row.complete=row.progress>=row.target or (row.altEvent~=nil and row.altProgress>=row.altTarget)
    row.progressText=row.progress.."/"..row.target
    if row.altEvent then
        row.progressText=row.progressText.." 或 "..row.altProgress.."/"..row.altTarget
    end
    if wash(row.event) and policy.livePolish~=true and not row.complete then
        row.unavailable="正式洗练暂未开放，测试不计进度"
    end
end
local function decorate(row,s,out,ctx)
    local bitmap=tab(tab(s.claimed)[row.category])
    local flag=bitmap[tostring(row.id)] or bitmap[row.id]
    row.claimed=flag==true or flag==1
    row.rewardText=System.RewardText(row,out.baseGold)
    if row.goldFactor>0 and out.baseGold then row.gold=out.baseGold*row.goldFactor end
    if not out.ready then row.unavailable=row.unavailable or "任务进度尚未同步" end
    if row.complete and row.goldFactor>0 and not out.baseGold then row.unavailable="最高打工区尚未同步" end
    row.claimable=row.complete and not row.claimed and not row.unavailable and ctx.canClaim==true
end
local function taskList(config,bucket,s,out,ctx,explicit,max)
    local rows=copy(config)
    local policy=tab(ctx.policy)
    local points=0
    for _,r in ipairs(rows) do
        goal(r,bucket,policy)
        decorate(r,s,out,ctx)
        if (policy.activity=="complete" and r.complete) or (policy.activity=="claim" and r.claimed) then
            points=points+r.activity
        end
    end
    if policy.activity=="complete" or policy.activity=="claim" then return rows,points,true end
    if integer(explicit) and explicit<=max then return rows,explicit,true end
    return rows,0,false
end
local function boxes(config,points,known,s,out,ctx)
    local rows=copy(config)
    for _,r in ipairs(rows) do
        r.progress=points
        r.altProgress=0
        r.progressText=points.."/"..r.threshold
        r.complete=known and points>=r.threshold
        if not known then r.unavailable="活跃度尚未同步" end
        decorate(r,s,out,ctx)
    end
    return rows
end
local function guideList(s,out,ctx)
    local rows=copy(Config.Guide)
    out.loginDays=out.ready and integer(s.loginDays) and s.loginDays or nil
    local policy=tab(ctx.policy)
    local bucket=copy(tab(s.guide7d))
    local total=0
    for i,r in ipairs(rows) do
        -- 只有策划确认选择前 18 项作为计数池时才派生；否则读服务器已确认数。
        if i==7 and policy.guide15==true then bucket.guideDone=total end
        r.progress,r.altProgress=0,0
        for _,sub in ipairs(r.subtasks) do
            goal(sub,bucket,policy)
            if sub.complete then
                r.progress=r.progress+1
                if i<7 then total=total+1 end
            end
        end
        r.progressText=r.progress.."/"..r.target
        local required=tab(policy.guideTargets)[i]
        if i==7 then required=2 end
        local known=integer(required) and required>=1 and required<=r.target
        r.complete=known and r.progress>=required
        if not known or policy.guideEnabled~=true then r.unavailable="成长奖励暂未开放" end
        decorate(r,s,out,ctx)
        if r.claimed then
            r.complete=true
        elseif not out.loginDays or out.loginDays<r.day then
            r.locked=true
            r.complete,r.claimable=false,false
            r.unavailable=out.loginDays and ("累计登录 "..r.day.." 天解锁") or "登录天数待同步"
        end
    end
    out.guideDone=total
    return rows
end
-- 纯读取：从不初始化玩家对象，不把旧 Daylity* 的 9999999 已领奖哨兵当作新任务进度。
function System.GetSnapshot(player,ctx)
    ctx=tab(ctx)
    local s=stateOf(player,ctx)
    local ready=synced(s)
    if ready and (ctx.day or ctx.week) then ready=s.day==ctx.day and s.week==ctx.week end
    if not ready then s={} end
    local out={ready=ready,day=s.day,week=s.week,baseGold=System.BaseGold(ctx.areaIndex)}
    out.daily,out.dayActivity,out.dayActivityKnown=taskList(Config.Daily,tab(s.daily),s,out,ctx,s.dayActivity,Config.DayMax)
    out.weekly,out.weekActivity,out.weekActivityKnown=taskList(Config.Weekly,tab(s.weekly),s,out,ctx,s.weekActivity,Config.WeekMax)
    out.dailyBoxes=boxes(Config.DailyBoxes,out.dayActivity,out.dayActivityKnown,s,out,ctx)
    out.weeklyBoxes=boxes(Config.WeeklyBoxes,out.weekActivity,out.weekActivityKnown,s,out,ctx)
    out.guide=guideList(s,out,ctx)
    return out
end
function System.GetDailyList(player,ctx) return System.GetSnapshot(player,ctx).daily end
function System.GetWeeklyList(player,ctx) return System.GetSnapshot(player,ctx).weekly end
function System.GetGuideList(player,ctx) return System.GetSnapshot(player,ctx).guide end
-- 预检没有副作用，更不是领取成功。调用端仍需在同一事务中重验周期、去重、
-- 逐类发放（虚拟账本/实体物品/称号/体验）、满包入队、置领奖位并写盘。
function System.PlanClaim(player,category,id,ctx)
    ctx=tab(ctx)
    local s,err=serverState(player,ctx)
    if not s then return nil,err end
    if s.day~=ctx.day or s.week~=ctx.week then return nil,"period_changed" end
    if not groups[category] then return nil,"category" end
    local out=System.GetSnapshot(player,ctx)
    for _,r in ipairs(out[groups[category]]) do
        if r.id==id then
            if r.claimed then return nil,"claimed" end
            if r.unavailable then return nil,r.unavailable end
            if not r.complete then return nil,"incomplete" end
            local period=category=="guide" and "permanent" or
                ((category=="daily" or category=="dailyBox") and s.day or s.week)
            return {category=category,id=id,period=period,key=category..":"..period..":"..id,
                rewards=r.rewards,gold=r.gold,activity=r.activity,titleKey=r.titleKey,
                autoCareSeconds=r.autoCareSeconds}
        end
    end
    return nil,"unknown_id"
end

return System
