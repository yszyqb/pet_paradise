-- 任务中心 DS 专用：不注册为 RPC，不读取客户端事件、时间或玩家 ID，不发奖。
-- 仅在可信会话恢复后初始化周期。登录按自然日去重，查询不发奖。
local Server={}
local System=require("Script.Common.Utils.GrowthTaskSystem")
local function integer(v,maximum)
    return type(v)=="number" and v>=0 and v<=maximum and v==math.floor(v)
end
local function current(pc)
    if not pc or pc:HasAuthority()~=true or pc._ArchiveExitStarted==true
        or pc._PlayerArchiveLoaded~=true or pc._PlayerArchiveTrusted~=true
        or pc._ArchiveBootstrapUnverified==true or pc:IsPetArchiveReady()~=true then
        return nil,"wait"
    end
    local xp=require("Script.gamemode.ExpLevelUp")
    local exits=require("Script.gamemode.ControllerExitGame")
    local uid=UGCGameSystem.GetUIDByPlayerController(pc)
    local token=xp.GetSessionToken(pc)
    if not uid or not token or uid==0 or tostring(uid)~=tostring(pc._PlayerArchiveTrustedUID)
        or token~=pc._PlayerArchiveTrustedToken or UGCGameSystem.GetPlayerControllerByUID(uid)~=pc
        or exits.IsPlayerBusinessBlocked(pc)~=false then return nil,"wait" end
    local phase=pc._Phase2State
    if type(phase)~="table" then return nil,"wait" end
    local s=phase.TaskProgressV2
    -- 日、周使用相同的 DS 自然日，避免午夜后与 UTC 日期不一致导致停计。
    local time=require("Script.Common.Utils.TimeUtils")
    if time.GetTimeOffset()~=0 then return nil,"period" end
    local stamp=UGCGameSystem.GetServerTimeSec()
    if type(stamp)~="number" or stamp~=stamp or stamp<=0 or stamp==math.huge then return nil,"period" end
    local now=math.floor(stamp)
    local wheel=require("Script.Common.PetWheelService")
    local day=wheel.GetLocalDateString(now)
    local week=wheel.GetLocalDateString(wheel.GetLocalWeekStartSec(now))
    if not System.NewState(day,week) then return nil,"period" end
    if s==nil then
        s=System.NewState(day,week)
        phase.TaskProgressV2=s
    end
    if type(s)~="table" or s.preview or s.simulated or s.test or s.demo
        or not System.NewState(s.day,s.week) or type(s.daily)~="table" or type(s.weekly)~="table"
        or type(s.guide7d)~="table" or type(s.claimed)~="table" then return nil,"invalid" end
    for _,group in ipairs({"daily","weekly","dailyBox","weeklyBox","guide"}) do
        if type(s.claimed[group])~="table" then return nil,"invalid" end
    end
    local ctx={server=true,day=day,week=week}
    if not System.RollPeriod(pc,ctx) then return nil,"period" end
    if s.daily.login~=1 then System.OnEvent(pc,"login",1,ctx) end
    return s,nil,token
end

local events={care=true,work=true,perfectWork=true,giftHit=true,assist=true,talent=true,ride=true,spin=true}
function Server.RecordEvent(pc,kind,value)
    if not events[kind] then return false end
    local s=current(pc)
    if not s then return false end
    return System.OnEvent(pc,kind,value,{server=true,day=s.day,week=s.week})
end

function Server.RecordPetProgress(pc,kind,value)
    if kind~="polish" and kind~="reborn" then return false end
    local s=current(pc)
    if not s then return false end
    local ctx={server=true,day=s.day,week=s.week,policy={livePolish=true,guideEnabled=true}}
    if not System.OnEvent(pc,kind,1,ctx) then return false end
    if kind=="reborn" then
        System.OnEvent(pc,"petReborn",value,ctx)
        System.OnEvent(pc,"slot2",1,ctx)
    elseif value>=3 then
        System.OnEvent(pc,"blueAffix",1,ctx)
    end
    return true
end
function Server.Current(pc)
    local ok,state,reason,token=pcall(current,pc)
    if not ok then return nil,"wait" end
    return state,reason,token
end

-- 严格使用本会话登记槽的权威等级、转生记录。无可靠数据时保留动态公式，绝不兜底第 10 区。
function Server.AreaIndex(pc)
    if not pc or pc:HasAuthority()~=true or not pc:IsPetArchiveReady() then return nil end
    local xp=require("Script.gamemode.ExpLevelUp")
    local persist=require("Script.Common.Utils.PetPersist")
    local reborn=require("Script.Common.Utils.RebornConfig")
    local entries=xp.GetProgressEntries(pc)
    if type(entries)~="table" or not pc.PetDataStrct then return nil end
    local seen,level,count={},0,0
    for _,row in ipairs(entries) do
        local actor=row.Actor
        local slot=row.Slot and pc.PetDataStrct[row.Slot]
        if not actor or seen[actor] or not slot or slot.PetActor~=actor
            or not row.Record or row.Record.PetActor~=actor or xp.IsRegistered(pc,actor)~=true
            or not integer(row.Level,2147483647) or row.Level==0 or not persist.CanMutate(actor) then return nil end
        seen[actor]=true
        local n=persist.Get(actor,reborn.PERSIST_KEY,0)
        if not integer(n,reborn.MAX_TIMES) then return nil end
        level,count=math.max(level,row.Level),math.max(count,n)
    end
    if level==0 then return nil end
    local areas=require("Script.Common.Utils.WorkAreaSystem")
    local unlocked=areas.GetUnlockedList({Level=level,RebornCount=count})
    local last=unlocked[#unlocked]
    if last then
        local index=tonumber(last.AreaId:match("^WorkingArea_(%d+)$"))
        if index and index>=11 and index<=20 then return index end
        return nil
    end
    return math.min(10,math.floor(level/10)+1)
end

return Server
