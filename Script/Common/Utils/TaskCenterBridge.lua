-- 任务中心：客户端只发短序号，DS 只回当前控制器自己的精简进度。无领奖、写档或事件 RPC。
-- 日/周键不从客户端获取，静态目标与奖励不进网络包。CF 分发和 UI 均用普通 require。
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
    local out={version=2,day=s.day,week=s.week,area=area}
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
        if n then
            if not uint(value,2147483647) then return nil end
            s[n[1]][n[2]]=value
        elseif c then
            if value~=1 then return nil end
            s.claimed[c[1]][tostring(c[2])]=true
        elseif key=="dayActivity" or key=="weekActivity" then
            if not uint(value,key=="dayActivity" and Config.DayMax or Config.WeekMax) then return nil end
            s[key]=value
        elseif key~="version" and key~="day" and key~="week" and key~="area" then
            return nil
        end
    end
    local view=System.GetSnapshot(nil,{state=s,areaIndex=w.area,canClaim=false,policy={livePolish=true,activity="complete"}})
    if view.ready==true then return view end
end

-- 由界面发起；再次刷新会使上次未完成回包失效。界面负责超时提示并可 Cancel。
function Bridge.Read(pc,callback)
    if type(callback)~="function" or not isSide(pc,false) then return false,errors.failed end
    sequence=sequence%2147483647+1
    local call={id=sequence,done=callback}
    pending[pc]=call
    local ok,sent=pcall(function()
        return UnrealNetwork.CallUnrealRPC(pc,pc,"KHDRPC_Call","ServerRPC_QueryTaskProgressV2",call.id)
    end)
    if not ok or sent==false then
        if pending[pc]==call then pending[pc]=nil end
        return false,errors.failed
    end
    return true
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
    local view,err
    if status=="ok" then
        local ok,result=pcall(unpackView,wire)
        if ok and result then view=result else err=errors.invalid end
    else err=errors[status] or errors.failed end
    local ok=pcall(call.done,view,err)
    if not ok then log("ClientTaskProgressV2：UI 回调失败") end
    return ok
end

local function build(pc)
    local authority=require("Script.Common.Utils.TaskCenterServer")
    local state,why=authority.Current(pc)
    if not state then return nil,why end
    local ok,area=pcall(authority.AreaIndex,pc)
    if not ok or not uint(area,20) or area==0 then area=nil end
    return pack(state,area)
end
function Bridge.ServerRPC_QueryTaskProgressV2(pc,id,...)
    if not isSide(pc,true) or not validId(id) or select("#",...)~=0 then return false end
    -- 大量请求不回放大包；节流只作用于当前控制器。非法回包不推进客户端状态。
    local clockOK,now=pcall(function() return UGCGameSystem.GetTimeSeconds(pc) end)
    if not clockOK or type(now)~="number" or now~=now or now<0 or now==math.huge then return false end
    local prev=stamp[pc]
    local ok,payload,why
    if prev and now>=prev.time and now-prev.time<0.35 then
        if prev.denied then return false end
        prev.denied=true
        ok,why=true,"busy"
    else
        stamp[pc]={time=now}
        ok,payload,why=pcall(build,pc)
    end
    local status=ok and (payload and "ok" or (errors[why] and why or "failed")) or "failed"
    if status~="ok" then payload={} end
    local sent,res=pcall(function()
        return UnrealNetwork.CallUnrealRPC(pc,pc,"FWDRPC_Call","ClientTaskProgressV2",id,status,payload)
    end)
    if not sent or res==false then log("ServerRPC_QueryTaskProgressV2：回包失败");return false end
    return true
end
return Bridge
