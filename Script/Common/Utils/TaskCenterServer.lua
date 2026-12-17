-- 任务中心 DS 专用：不注册为 RPC，不读取客户端事件、时间或玩家 ID。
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
    if pc._TaskPendingClaim and pc._TaskPendingClaim.token~=token then pc._TaskPendingClaim=nil end
    local s=phase.TaskProgressV2
    -- 日、周使用相同的 DS 自然日，避免午夜后与 UTC 日期不一致导致停计。
    local time=require("Script.Common.Utils.TimeUtils")
    local offset=time.GetTimeOffset()
    local stamp=UGCGameSystem.GetServerTimeSec()
    if type(stamp)~="number" or stamp~=stamp or stamp<=0 or stamp==math.huge then return nil,"period" end
    local now=math.floor(stamp+offset)
    -- GM 模拟日期仅操作本会话副本，回到真实时间立即丢弃，禁止模拟期发奖。
    if offset==0 then pc._TaskClockState=nil
    elseif not UGCGameSystem.IsUGCPIE() or not UGCGameSystem.IsEnableGM(pc) then return nil,"period" end
    local wheel=require("Script.Common.PetWheelService")
    local day=wheel.GetLocalDateString(now)
    local week=wheel.GetLocalDateString(wheel.GetLocalWeekStartSec(now))
    if not System.NewState(day,week) then return nil,"period" end
    if offset~=0 then
        local test=pc._TaskClockState
        if not test or test.token~=token or day<test.state.day then
            local clone=require("Script.Common.Utils.Phase2ArchiveHelper").RestoreIntoController(nil,phase).TaskProgressV2
            if not clone or clone.day>day then
                local fresh=System.NewState(day,week)
                if clone then
                    fresh.loginDays,fresh.guide7d,fresh.claimed.guide=clone.loginDays,clone.guide7d,clone.claimed.guide
                end
                clone=fresh
            end
            test={token=token,state=clone}
            pc._TaskClockState=test
        end
        s=test.state
    end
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
    local ctx={state=s,server=true,day=day,week=week}
    if s.loginDays~=nil and not integer(s.loginDays,2147483647) then return nil,"invalid" end
    local first=s.daily.login~=1 or s.day~=day
    if not System.RollPeriod(pc,ctx) then return nil,"period" end
    if s.daily.login~=1 then System.OnEvent(pc,"login",1,ctx) end
    if first then
        local ok,err=pcall(Server.Backfill,pc,s)
        if not ok then ugcprint("【TaskCenterServer】登录回填失败 "..tostring(err)) end
    end
    return s,nil,token
end

local events={care=true,work=true,perfectWork=true,giftHit=true,assist=true,talent=true,ride=true,spin=true,
    giftGold=true,levelsGained=true,starUp=true,dexUnlock=true,petLevel=true,cp=true,
    enterArea3=true,enterArea11=true}
function Server.RecordEvent(pc,kind,value)
    if not events[kind] then return false end
    local s=current(pc)
    if not s then return false end
    local ctx=System.LiveContext(s)
    local ok=System.OnEvent(pc,kind,value,ctx)
    if ok and kind=="assist" and System.OnEvent(pc,"cityAssist",value,ctx) then
        if not pc._TaskClockState and s.guide7d.cityAssist>=100 then
            local titles=require("Script.Common.Utils.TitleSystem")
            if not titles.IsUnlocked(pc,"Social_100") then titles.CheckAchievements(pc,"assist",s.guide7d.cityAssist) end
        end
    end
    return ok
end

function Server.RecordPetProgress(pc,kind,value)
    if kind~="polish" and kind~="reborn" then return false end
    local s=current(pc)
    if not s then return false end
    local ctx=System.LiveContext(s)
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
    local seen,highest={},0
    local areas=require("Script.Common.Utils.WorkAreaSystem")
    for _,row in ipairs(entries) do
        local actor=row.Actor
        local slot=row.Slot and pc.PetDataStrct[row.Slot]
        if not actor or seen[actor] or not slot or slot.PetActor~=actor
            or not row.Record or row.Record.PetActor~=actor or xp.IsRegistered(pc,actor)~=true
            or not integer(row.Level,2147483647) or row.Level==0 or not persist.CanMutate(actor) then return nil end
        seen[actor]=true
        local n=persist.Get(actor,reborn.PERSIST_KEY,0)
        if not integer(n,reborn.MAX_TIMES) then return nil end
        -- 等级和转数必须来自同一只宠物，不能拼出实际无人能进入的区域。
        local list=areas.GetUnlockedList({Level=row.Level,RebornCount=n})
        local last=list[#list]
        local index=last and last.Index or math.min(10,math.floor(row.Level/10)+1)
        if not integer(index,20) then return nil end
        highest=math.max(highest,index)
    end
    if highest>0 then return highest end
end

function Server.RecordLevels(pc,old,new)
    if new<=old then return end
    Server.RecordEvent(pc,"levelsGained",new-old)
    Server.RecordEvent(pc,"petLevel",new)
end

-- 只有 3、11 两处在 DS 采样；客户端的按钮、打开页面、解锁门槛都不能代替到场。
function Server.WatchArea(owner,index)
    local care=require("Script.Common.Utils.CareZoneSkillHelper")
    local seen=setmetatable({},{__mode="k"})
    return UGCGameSystem.SetTimer(owner,function()
        if owner.ZoneShutdown then return end
        local actors=care.QueryPlayersInZone(owner)
        if not actors then return end
        for i=1,#actors do
            local pc=UGCGameSystem.GetPlayerControllerByPlayerPawn(actors[i])
            local state=pc and (pc._TaskClockState and pc._TaskClockState.state or pc._Phase2State)
            if state and seen[pc]~=state then
                local ok,done=pcall(Server.RecordEvent,pc,"enterArea"..index,1)
                if ok and done then seen[pc]=state end
            end
        end
    end,0.25,true)
end

-- 可由存量证明的里程碑只取最大值。不能拿图鉴历史凑本周新增，不能凭解锁推断到访。
function Server.Backfill(pc,s)
    local g=s.guide7d
    local function high(key,v)
        if integer(v,2147483647) and v>0 then g[key]=math.max(g[key] or 0,v) end
    end
    local function rebirth(n)
        if not integer(n,20) or n<1 then return end
        high("petReborn",n)
        high("reborn",1)
        high("slot2",1)
        high("petLevel",require("Script.Common.Utils.RebornConfig").GetRequiredLevel(n))
    end
    local phase=pc._Phase2State
    local dex=phase.PetDexUnlocked
    if dex and dex.pets then
        for _,rec in pairs(dex.pets) do
            if rec.unlocked then
                rebirth(rec.maxRebirth)
                if (rec.maxStar or 0)>0 then high("starUp",1) end
            end
        end
        local info=require("Script.Common.Utils.PetProgressionCalc").ComputeDexBonuses(phase)
        high("dexLevel",info.milestoneLevel)
        high("dexPoints",info.totalScore)
    end
    if pc._combatPower then high("cp",math.floor(pc._combatPower)) end
    local pawn=UGCGameSystem.GetPlayerPawnByPlayerController and UGCGameSystem.GetPlayerPawnByPlayerController(pc)
    if pawn then
        local function attr(key) return tonumber(UGCAttributeSystem.GetGameAttributeValue(pawn,key)) or 0 end
        high("diligence",math.floor(attr("PetWorkIncomeRateAdd")*20+0.5))
        high("baseTalentMin",math.floor(math.min(attr("PetHealthMaxAdd"),attr("PetHungerMaxAdd"),
            attr("PetMoodMaxAdd"),attr("PetCleanMaxAdd"))-100))
    end
    local xp=require("Script.gamemode.ExpLevelUp")
    if not xp.GetProgressEntries then return end
    local distinct,count,types={},0,0
    local helper=require("Script.Common.Utils.Phase2ArchiveHelper")
    local master=require("Script.Common.PetMasterConfig")
    for _,row in ipairs(xp.GetProgressEntries(pc) or {}) do
        local actor=row.Actor
        if row.Record then
            high("petLevel",row.Level)
            count=count+1
            local meta=actor and helper.GetPetRuntimeMeta(pc,actor) or {}
            local key=meta.PetKey or (type(row.Record)=="table" and row.Record.PetKey or nil)
            local cfg=master.ResolvePetConfig(row.Record.Path,key)
            if cfg and not distinct[cfg.PetKey] then distinct[cfg.PetKey]=true types=types+1 end
            rebirth(meta.RebirthLevel)
            if actor and xp.IsRegistered(pc,actor) then
                high("petLevel",require("Script.Common.Utils.PetPersist").GetMaxLevel(actor))
                local entry=require("Script.Common.Utils.PetEntrySystem")
                rebirth(entry.GetRebornCount(actor))
                for _,slot in ipairs(entry.GetSlots(actor)) do
                    if slot.Slot==2 and slot.Unlocked then high("slot2",1) end
                    if slot.Unlocked and slot.Entry and (slot.Entry.Quality or 0)>=3 then high("blueAffix",1) end
                end
            end
        end
    end
    high("species",types)
    high("pets",count)
end
return Server
