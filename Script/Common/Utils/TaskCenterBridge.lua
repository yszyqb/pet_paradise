-- 查询与领奖复用任务通道。日期只用于拒绝过期页面，奖励和进度均由 DS 计算。
local Bridge = {}
local System = require("Script.Common.Utils.GrowthTaskSystem")
local Config = require("Script.Common.Utils.GrowthTaskConfig")
local pending = setmetatable({}, {__mode="k"})
local stamp = setmetatable({}, {__mode="k"})
local sequence = 0
local function uint(v, max)
    return type(v)=="number" and v>=0 and v<=max and v==math.floor(v)
end
local function validId(v) return uint(v,2147483647) and v>0 end
local function isSide(pc,want)
    local ok,side=pcall(function() return pc:HasAuthority() end)
    return ok and side==want
end
local function log(s)
    if ugcprint then ugcprint("【TaskCenterBridge】"..s) end
end
local errors={
    claimFailed="本次领取未确认，请刷新核对后再试",
    claimPending="奖励正在核对，暂勿重复领取",
    claimRejected="当前不能领取，请核对任务条件",
    wait="玩家存档尚未就绪，请稍后刷新", missing="任务进度尚未同步",
    period="任务周期尚未同步", invalid="任务进度未通过校验",
    busy="刷新过快，请稍后重试", failed="任务同步失败，请稍后重试"
}

-- 白名单由已审校的静态配置生成。仅按已知键读取，不遍历未知存档字段。
local nums, flags = {}, {}
local function addField(bucket,event)
    if event then nums[bucket.."_"..event]={bucket,event} end
end
local function register(kind,rows)
    for _,r in ipairs(rows) do
        flags["c_"..kind.."_"..tostring(r.id)]={kind,r.id}
        if kind=="guide" then
            for _,sub in ipairs(r.subtasks) do
                addField("guide7d",sub.event)
                addField("guide7d",sub.altEvent)
            end
        elseif kind=="daily" or kind=="weekly" then
            addField(kind,r.event)
            addField(kind,r.altEvent)
        end
    end
end
register("daily",Config.Daily)
register("weekly",Config.Weekly)
register("dailyBox",Config.DailyBoxes)
register("weeklyBox",Config.WeeklyBoxes)
register("guide",Config.Guide)

local function pack(s,area)
    if type(s)~="table" then return nil,"missing" end
    if s.preview or s.simulated or s.test or s.demo or type(s.claimed)~="table"
        or type(s.daily)~="table" or type(s.weekly)~="table" or type(s.guide7d)~="table"
        or not System.NewState(s.day,s.week) then return nil,"invalid" end
    if not uint(s.loginDays,2147483647) then return nil,"invalid" end
    local out={version=2,day=s.day,week=s.week,area=area,loginDays=s.loginDays}
    for key,p in pairs(nums) do
        local value=s[p[1]][p[2]]
        if value~=nil then
            if not uint(value,2147483647) then return nil,"invalid" end
            if value>0 then out[key]=value end
        end
    end
    for key,p in pairs(flags) do
        local bitmap=s.claimed[p[1]]
        if type(bitmap)~="table" then return nil,"invalid" end
        local id=p[2]
        local flag=bitmap[tostring(id)]
        if type(id)=="number" and bitmap[id]~=nil then
            if flag~=nil and flag~=bitmap[id] then return nil,"invalid" end
            flag=bitmap[id]
        end
        if flag==true or flag==1 then out[key]=1
        elseif flag~=nil and flag~=false and flag~=0 then return nil,"invalid" end
    end
    if s.dayActivity~=nil and not uint(s.dayActivity,Config.DayMax) then return nil,"invalid" end
    if s.weekActivity~=nil and not uint(s.weekActivity,Config.WeekMax) then return nil,"invalid" end
    out.dayActivity,out.weekActivity=s.dayActivity,s.weekActivity
    return out
end
local function unpackView(w)
    if type(w)~="table" or w.version~=2 then return nil end
    local s=System.NewState(w.day,w.week)
    if not s or (w.area~=nil and (not uint(w.area,20) or w.area==0)) then return nil end
    for key,value in pairs(w) do
        local n,c=nums[key],flags[key]
        if key=="entryCost" or key=="rebornCost" then
            if not uint(value,9007199254740991) then return nil end
        elseif key=="rebornReady" or key=="entryReady" then
            if value~=0 and value~=1 then return nil end
        elseif key=="clock" or key=="queued" or key=="claimPending" then
            if value~=1 then return nil end
        elseif key=="claimStatus" then
            if value~="claimFailed" and value~="claimPending" and value~="claimRejected"
                and value~="period" and value~="busy" and value~="wait" then return nil end
        elseif n then
            if not uint(value,2147483647) then return nil end
            s[n[1]][n[2]]=value
        elseif c then
            if value~=1 then return nil end
            s.claimed[c[1]][tostring(c[2])]=true
        elseif key=="loginDays" then
            if not uint(value,2147483647) then return nil end
            s.loginDays=value
        elseif key=="dayActivity" or key=="weekActivity" then
            if not uint(value,key=="dayActivity" and Config.DayMax or Config.WeekMax) then return nil end
            s[key]=value
        elseif key~="version" and key~="day" and key~="week" and key~="area" then
            return nil
        end
    end
    if w.loginDays==nil then return nil end
    local view=System.GetSnapshot(nil,System.LiveContext(s,w.area,w.clock~=1))
    view.queued=w.queued==1
    view.claimPending=w.claimPending==1
    view.claimStatus=w.claimStatus
    view.testing=w.clock==1
    if w.entryReady~=nil then view.entryReady,view.entryCost=w.entryReady==1,w.entryCost end
    if w.rebornReady~=nil then view.rebornReady=w.rebornReady==1 end
    if view.ready==true then return view end
end

-- 由界面发起；再次刷新会使上次未完成回包失效。界面负责超时提示并可 Cancel。
local hudObserver, rebornHudObserver
local recentHud=setmetatable({}, {__mode="k"})
local function request(pc,callback,claim,hud,fresh)
    if type(callback)~="function" or not isSide(pc,false) then return false,errors.failed end
    local current=pending[pc]
    local now=UGCGameSystem.GetTimeSeconds(pc)
    if hud then
        -- 后台巡检绝不替换前台查询或领奖。丢包后只回收过期请求。
        if current and now>=current.time and now-current.time<10 then return false end
    elseif not claim then
        -- 打开任务页撞上后台查询时复用同一请求，避免触发服务端 350ms 节流。
        local last=recentHud[pc]
        if current and current.hud and now>=current.time and now-current.time<0.5 then
            current.hud,current.done=false,callback
            return true
        elseif not fresh and not current and last and now>=last.time and now-last.time<0.5 then
            callback(last.view)
            return true
        end
    end
    recentHud[pc]=nil
    sequence=sequence%2147483647+1
    local call={id=sequence,done=callback,time=now,hud=hud}
    pending[pc]=call
    local ok,sent=pcall(function()
        if claim then
            return UnrealNetwork.CallUnrealRPC(pc,pc,"KHDRPC_Call","ServerRPC_QueryTaskProgressV2",
                call.id,claim.kind,claim.id,claim.day,claim.week)
        end
        return UnrealNetwork.CallUnrealRPC(pc,pc,"KHDRPC_Call","ServerRPC_QueryTaskProgressV2",call.id)
    end)
    if not ok or sent==false then
        if pending[pc]==call then pending[pc]=nil end
        return false,errors.failed
    end
    return true
end
function Bridge.SetHudObserver(fn)
    hudObserver=fn
end
function Bridge.SetRebornHudObserver(fn)
    rebornHudObserver=fn
end
local function idle() end
function Bridge.PollHud(pc)
    return request(pc,idle,nil,true)
end
function Bridge.Read(pc,callback,fresh) return request(pc,callback,nil,nil,fresh) end
function Bridge.Claim(pc,kind,id,callback,day,week)
    if not System.NewState(day,week) then return false,errors.period end
    return request(pc,callback,{kind=kind,id=id,day=day,week=week})
end
function Bridge.Cancel(pc,callback)
    local current=pending[pc]
    if current and current.done==callback then pending[pc]=nil end
end
function Bridge.ClientTaskProgressV2(pc,id,status,wire)
    if not isSide(pc,false) or not validId(id) then return false end
    local call=pending[pc]
    if not call or call.id~=id then return false end
    pending[pc]=nil
    -- 转生提示是独立的服务器核对结果；任务周期、任务存档或快照行校验不阻断它。
    if rebornHudObserver and type(wire)=="table"
        and (wire.rebornReady==0 or wire.rebornReady==1)
        and uint(wire.rebornCost,9007199254740991) then
        pcall(rebornHudObserver,pc,wire.rebornReady==1,wire.rebornCost)
    end
    local view,err
    if status=="ok" then
        local ok,result=pcall(unpackView,wire)
        if ok and result then view=result else err=errors.invalid end
    else err=errors[status] or errors.failed end
    if view then
        if call.hud then recentHud[pc]={time=call.time,view=view} end
        if hudObserver then pcall(hudObserver,pc,view) end
    end
    local code=view and view.claimStatus or (err and (status=="ok" and "invalid" or status))
    local ok=pcall(call.done,view,err or errors[code],code)
    if not ok then log("ClientTaskProgressV2：UI 回调失败") end
    return ok
end

local function build(pc,kind,id,day,week)
    local authority=require("Script.Common.Utils.TaskCenterServer")
    local state,why=authority.Current(pc)
    if not state then return nil,why end
    local ok,area=pcall(authority.AreaIndex,pc)
    if not ok or not uint(area,20) or area==0 then area=nil end
    local hadPending=pc._TaskPendingClaim~=nil
    local queued
    if hadPending and not pc._TaskClockState and not pc._TaskClaimBusy then
        local called,resolved,pendingItems=pcall(function()
            return require("Script.Common.Utils.TaskCenterRewards").Confirm(pc,state)
        end)
        if called and resolved then queued=pendingItems end
    end
    -- 可选的存量里程碑推导失败不得阻断其余日常、周常快照（登录入口另有保护）。
    local backfillOK,backfillError=pcall(authority.Backfill,pc,state)
    if not backfillOK and not pc._TaskBackfillError then
        pc._TaskBackfillError=true
        log("存量里程碑暂未同步："..tostring(backfillError))
    elseif backfillOK then pc._TaskBackfillError=nil end
    local wire,err=pack(state,area)
    if not wire then return nil,err end
    local testing=pc._TaskClockState~=nil
    local claimStatus
    if kind then
        if testing or state.day~=day or state.week~=week then claimStatus="period"
        elseif not hadPending then
            local done,result=require("Script.Common.Utils.TaskCenterRewards").Claim(pc,state,area,kind,id,day,week)
            if done then queued=result
            elseif result=="period" or result=="busy" or result=="wait" or result=="claimRejected" then claimStatus=result
            else claimStatus="claimFailed" end
            wire,err=pack(state,area)
            if not wire then return nil,err end
        end
    end
    -- 核对失败不等于进度读取失败；带权威快照回包，暂停新的领奖。
    if pc._TaskPendingClaim then
        wire.claimPending=1
        if kind then claimStatus="claimPending" end
    end
    wire.claimStatus=claimStatus
    if testing then wire.clock=1 end
    if queued then wire.queued=1 end
    return wire
end
function Bridge.ServerRPC_QueryTaskProgressV2(pc,id,...)
    if not isSide(pc,true) or not validId(id) then return false end
    local kind,key,day,week=...
    if select("#",...)~=0 then
        if select("#",...)~=4 or type(kind)~="string" or #kind>10
            or not (uint(key,800) or (type(key)=="string" and #key<=6))
            or not System.NewState(day,week) then return false end
        local row=flags["c_"..kind.."_"..tostring(key)]
        if not row or row[1]~=kind or row[2]~=key then return false end
    end
    -- 大量请求不回放大包；节流只作用于当前控制器。非法回包不推进客户端状态。
    local clockOK,now=pcall(function() return UGCGameSystem.GetTimeSeconds(pc) end)
    if not clockOK or type(now)~="number" or now~=now or now<0 or now==math.huge then return false end
    local prev=stamp[pc]
    local ok,payload,why
    if prev and now>=prev.time and now-prev.time<0.35 and (not kind or prev.claim) then
        if prev.denied then return false end
        prev.denied=true
        ok,why=true,"busy"
    else
        stamp[pc]={time=now,claim=kind~=nil}
        ok,payload,why=pcall(build,pc,kind,key,day,week)
        if not ok then log(tostring(payload)) end
    end
    local status=ok and (payload and "ok" or (errors[why] and why or "failed")) or "failed"
    if status~="ok" then payload={} end
    if status=="ok" then
        -- 词条提示随任务快照发回，不能阻断任务同步。
        local valid,available,cost=pcall(function()
            return require("Script.Common.Utils.PetEntrySystem").GetEntryHint(pc)
        end)
        if valid and type(available)=="boolean" and uint(cost,9007199254740991) then
            payload.entryReady,payload.entryCost=available and 1 or 0,cost
        end
    end
    -- 保留同一 RPC、序号和节流；繁忙回包不额外扫描宠物。
    if status~="busy" then
        local checked,ready,cost=pcall(function()
            return require("Script.Common.Utils.RebornSystem").GetRebornHint(pc)
        end)
        if checked and type(ready)=="boolean" and uint(cost,9007199254740991) then
            payload.rebornReady,payload.rebornCost=ready and 1 or 0,cost
        end
    end
    local sent,res=pcall(function()
        return UnrealNetwork.CallUnrealRPC(pc,pc,"FWDRPC_Call","ClientTaskProgressV2",id,status,payload)
    end)
    if not sent or res==false then log("ServerRPC_QueryTaskProgressV2：回包失败");return false end
    return true
end
return Bridge
