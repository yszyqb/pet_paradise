-- 只在 DS 处理。奖励计划来自当期权威快照，客户端不得指定数量、金币、玩家或账本。
local Rewards={}
local Config=require("Script.Common.Utils.GrowthTaskConfig")
local Archive=require("Script.Common.Utils.Phase2ArchiveHelper")
local System=require("Script.Common.Utils.GrowthTaskSystem")
local function copy(v)
    if type(v)~="table" then return v end
    local out={}
    for k,x in pairs(v) do out[k]=copy(x) end
    return out
end
local function inc(t,k,n)
    local v=t[k] or 0
    assert(type(v)=="number" and v>=0 and v==math.floor(v) and v<=9007199254740991-n)
    t[k]=v+n
end
local function samePeriod(old,s)
    if not old then return true end
    if old.day>s.day or old.week>s.week then return false end
    -- 不能用旧运行态抹掉其他已领取位。
    for kind,flags in pairs(old.claimed) do
        if kind=="guide" or old.day==s.day or
            ((kind=="weekly" or kind=="weeklyBox") and old.week==s.week) then
            for id,v in pairs(flags) do
                if v==true or v==1 then
                    local live=s.claimed[kind][tostring(id)] or s.claimed[kind][id]
                    if live~=true and live~=1 then return false end
                end
            end
        end
    end
    return true
end

-- 原生 Gold 是 float；逻辑余额使用 Gold - EntryGoldResidual，与转生/词条一致。
-- 用差量计算尾差（实际变化 - 奖励），不要先把小奖励与大余额相加再检验是否增加。
local function goldTarget(pc,pawn,amount)
    local uid=UGCGameSystem.GetUIDByPlayerController(pc)
    local cache=require("Script.gamemode.PlayerExitGame")
    local old=cache.GetCachedPlayerAttributes(uid) or {}
    local raw=tonumber(UGCAttributeSystem.GetGameAttributeValue(pawn,"Gold"))
    local residual=old.EntryGoldResidual==nil and 0 or tonumber(old.EntryGoldResidual)
    if not uid or not raw or raw<0 or raw~=raw or raw>9007199254740991
        or not residual or residual~=residual or math.abs(residual)>9007199254740991 then return nil end
    local delta=amount-residual
    local value=raw+delta
    if value<0 or value>9007199254740991 then return nil end
    local target=0
    if value>0 then
        local step=1
        while value>=16777216*step do step=step*2 end
        while value<8388608*step and step>2^-149 do step=step/2 end
        local v=value/step
        local n=math.floor(v)
        if v-n>0.5 or (v-n==0.5 and n%2==1) then n=n+1 end
        target=n*step
    end
    return {uid=uid,cache=cache,raw=raw,target=target,delta=delta,residual=(target-raw)-delta}
end

local function stage(data,pc,pawn,plan,s)
    local phase=pc._Phase2State
    local source="Task:"..plan.key
    local tx={targets={},progress=copy(s),source=source,plan=plan}
    local flags=tx.progress.claimed[plan.category]
    flags[plan.id]=nil
    flags[tostring(plan.id)]=true
    data.TaskProgressV2=tx.progress
    if plan.gold>0 then
        local gold=goldTarget(pc,pawn,plan.gold)
        if not gold then return nil,"gold_invalid" end
        tx.gold=gold
        data.PlayerAttributes=data.PlayerAttributes or {}
        data.PlayerAttributes.Gold=gold.target
        data.PlayerAttributes.EntryGoldResidual=gold.residual
    end
    if plan.autoCareSeconds then
        local b=phase.ShopBenefits or {}
        tx.care=math.max(math.floor(UGCGameSystem.GetServerTimeSec()),phase.AutoCareEndTime or 0,
            b.week or 0,b.month or 0)+plan.autoCareSeconds
        data.AutoCareEndTime=tx.care
    end
    if plan.titleKey then
        local titles=require("Script.Common.Utils.TitleSystem")
        if not titles.StagePermanentUnlock(data, plan.titleKey) then return nil,"title_invalid" end
    end
    local materials=require("Script.Common.Utils.WorkAreaConfig").MATERIAL_IDS
    for _,r in ipairs(plan.rewards) do
        if r.kind=="lucky_sand" or r.kind=="universal_shard" then
            tx.wallet=tx.wallet or copy(phase.SoulWallet or {})
            inc(tx.wallet,r.kind=="lucky_sand" and "LuckyStarSand" or "UniversalSoulShard",r.count)
            data.SoulWallet=tx.wallet
        elseif materials[r.id] then
            tx.materials=tx.materials or copy(phase.WorkMaterials or {})
            assert(tx.materials[r.id]==nil,"任务材料账本存在数字旧键")
            inc(tx.materials,tostring(r.id),r.count)
            data.WorkMaterials=tx.materials
        elseif r.id==Config.BoxShardId then
            inc(tx.progress,"ssrBoxShards",r.count)
        else
            -- PIE 调试器可能包装 assert 且不透传返回值，编号必须直接取自配置。
            local id=Config.PhysicalIds[r.id]
            if type(id)~="number" or id<=0 or id~=math.floor(id) then
                return nil,"invalid_item_id:"..tostring(r.id)
            end
            local cap=require("Script.Common.Utils.BackpackCapacityHelper")
            local ok,before=pcall(UGCBackpackSystemV2.GetItemCountV2,pawn,id)
            if not ok or type(before)~="number" or before<0 or before~=math.floor(before)
                or pc._BackpackRestoreState~="Ready" or cap.CheckGrantBlocked(pawn,id)
                or (pawn._OfflineMaterialUnknown or {})[id] or (pawn._OfflineMaterialTargets or {})[id]
                or ((pawn._OfflineMaterialDebt or {})[id] or 0)>0 then
                tx.queue=tx.queue or copy(phase.PendingRewardItems or {})
                if not Archive.EnqueuePendingReward({PendingRewardItems=tx.queue},id,r.count,source) then
                    return nil,"queue_failed:"..tostring(id)..":"..tostring(r.count)
                end
                data.PendingRewardItems=tx.queue
            else
                local bag=data.PlayerBackpack or {}
                bag[tostring(id)]=nil
                bag[id]=before+r.count
                data.PlayerBackpack=bag
                tx.targets[id]=bag[id]
            end
        end
    end
    return tx
end

local function verified(data,tx)
    local plan=tx.plan
    local s=data.TaskProgressV2
    if not s or s.day~=tx.progress.day or s.week~=tx.progress.week then return false end
    local flags=s.claimed[plan.category]
    if not (flags[tostring(plan.id)]==true or flags[plan.id]==true) then return false end
    if tx.gold then
        local saved=data.PlayerAttributes
        if type(saved)~="table" or tonumber(saved.Gold)~=tx.gold.target
            or tonumber(saved.EntryGoldResidual or 0)~=tx.gold.residual then return false end
    end
    if tx.care and data.AutoCareEndTime~=tx.care then return false end
    if plan.titleKey and (type(data.TitleState)~="table" or type(data.TitleState.Unlocked)~="table"
        or data.TitleState.Unlocked[plan.titleKey]~=true) then return false end
    if tx.progress.ssrBoxShards~=s.ssrBoxShards then return false end
    for id,n in pairs(tx.targets) do
        if (data.PlayerBackpack[id] or data.PlayerBackpack[tostring(id)])~=n then return false end
    end
    for i,r in ipairs(tx.queue or {}) do
        local row=data.PendingRewardItems[i]
        if not row or row.source~=r.source or row.itemId~=r.itemId or row.count~=r.count then return false end
    end
    for k,n in pairs(tx.materials or {}) do if data.WorkMaterials[k]~=n then return false end end
    for k,n in pairs(tx.wallet or {}) do
        if type(n)=="number" and data.SoulWallet[k]~=n then return false end
    end
    return true
end

local function project(pc,pawn,s,tx,gold)
    -- 只有平台已确认后才投影金币。大额余额原生值相同也要记录尾差。
    if gold then
        if gold.target~=gold.raw and UGCAttributeSystem.SetGameAttributeValue(pawn,"Gold",gold.target)==false then
            return false,"claimFailed"
        end
        local actual=tonumber(UGCAttributeSystem.GetGameAttributeValue(pawn,"Gold"))
        if not actual or actual<0 or actual~=actual or actual>9007199254740991
            or gold.cache.SetCachedPlayerAttribute(gold.uid,"EntryGoldResidual",(actual-gold.raw)-gold.delta)~=true then
            return false,"claimFailed"
        end
    end
    local phase=pc._Phase2State
    local plan=tx.plan
    s.claimed[plan.category]=tx.progress.claimed[plan.category]
    s.ssrBoxShards=tx.progress.ssrBoxShards
    if tx.wallet then phase.SoulWallet=tx.wallet end
    if tx.materials then phase.WorkMaterials=tx.materials end
    if tx.queue then phase.PendingRewardItems=tx.queue end
    if tx.care then phase.AutoCareEndTime=tx.care end
    local pending=tx.queue~=nil
    for id,target in pairs(tx.targets) do
        local ok,left=pcall(function()
            return require("Script.Common.Utils.BackpackArchiveHelper").ApplyOfflineMaterial(pawn,pc,id,target)
        end)
        if not ok or left~=0 then pending=true end
    end
    if plan.titleKey then require("Script.Common.Utils.TitleSystem").RegisterPool(pc) end
    if tx.care then
        pcall(function()
            local temple=require("Script.Common.PetTempleService")
            temple.StartAutoCarePatrol(pc)
            temple.RunAutoCarePatrolTick(pc)
        end)
    end
    pcall(function()
        local payload=require("Script.Common.PetWheelService").BuildClientSyncPayload(pc)
        UnrealNetwork.CallUnrealRPC(pc,pc,"FWDRPC_Call","ClientSyncPhase2State",payload)
    end)
    return true,pending
end

-- 写入成功但平台暂时不可读时只重查，不重发。延迟期间发生的正常收益仍归玩家。
function Rewards.Confirm(pc,s)
    local tx=pc._TaskPendingClaim
    if not tx then return false,"busy" end
    if tx.token~=pc._PlayerArchiveTrustedToken or tx.state~=s or pc._TaskClockState then return false,"wait" end
    local store=require("Script.gamemode.ControllerExitGame")
    local data,status=store.ReadTrustedPlayerArchive(pc,"TaskCenterConfirm")
    if status~="TrustedArchive" or not verified(data,tx) then return false,"claimFailed" end
    local pawn=UGCGameSystem.GetPlayerPawnByPlayerController(pc)
    if not pawn or not pawn:HasAuthority() or tx.token~=pc._PlayerArchiveTrustedToken
        or pc._ArchiveExitStarted or pc._Phase2State.TaskProgressV2~=s
        or tostring(UGCGameSystem.GetUIDByPlayerPawn(pawn))~=tostring(pc._PlayerArchiveTrustedUID) then return false,"wait" end
    local phase=pc._Phase2State
    local plan=tx.plan
    local gold=tx.gold and goldTarget(pc,pawn,plan.gold)
    if tx.gold and not gold then return false,"claimFailed" end
    if tx.wallet then tx.wallet=copy(phase.SoulWallet or {}) end
    if tx.materials then tx.materials=copy(phase.WorkMaterials or {}) end
    for _,r in ipairs(plan.rewards) do
        if r.kind=="lucky_sand" then inc(tx.wallet,"LuckyStarSand",r.count)
        elseif r.kind=="universal_shard" then inc(tx.wallet,"UniversalSoulShard",r.count)
        elseif require("Script.Common.Utils.WorkAreaConfig").MATERIAL_IDS[r.id] then
            inc(tx.materials,tostring(r.id),r.count)
        end
    end
    for _,r in ipairs(plan.rewards) do
        local id=Config.PhysicalIds[r.id]
        if id and tx.targets[id] then
            local current=UGCBackpackSystemV2.GetItemCountV2(pawn,id)
            if type(current)=="number" and current>=0 then tx.targets[id]=current+r.count end
        end
    end
    if tx.queue then
        local q=copy(phase.PendingRewardItems or {})
        for _,r in ipairs(tx.queue) do
            if r.source==tx.source then Archive.EnqueuePendingReward({PendingRewardItems=q},r.itemId,r.count,r.source) end
        end
        tx.queue=q
    end
    if (plan.category=="daily" or plan.category=="dailyBox") and s.day~=tx.progress.day
        or (plan.category=="weekly" or plan.category=="weeklyBox") and s.week~=tx.progress.week then
        tx.progress.claimed[plan.category]=s.claimed[plan.category]
    end
    pc._TaskPendingClaim=nil
    return project(pc,pawn,s,tx,gold)
end

local function claim(pc,s,area,kind,id,day,week)
    local server=require("Script.Common.Utils.TaskCenterServer")
    local store=require("Script.gamemode.ControllerExitGame")
    local pawn=UGCGameSystem.GetPlayerPawnByPlayerController(pc)
    local token=pc._PlayerArchiveTrustedToken
    local function valid()
        return not pc._TaskClockState and server.Current(pc)==s and pc._PlayerArchiveTrustedToken==token
            and s.day==day and s.week==week and pawn and pawn:HasAuthority()
            and UGCGameSystem.GetPlayerPawnByPlayerController(pc)==pawn
            and tostring(UGCGameSystem.GetUIDByPlayerPawn(pawn))==tostring(pc._PlayerArchiveTrustedUID)
    end
    if pc._TaskPendingClaim or not valid() then return false,"period" end
    if not System.PlanClaim(pc,kind,id,System.LiveContext(s,area,true)) then return false,"claimRejected" end
    local tx
    local ok,why=store.UpdatePlayerArchive(pc,"TaskCenterClaim",function(data,uid)
        if tostring(uid)~=tostring(pc._PlayerArchiveTrustedUID) or not valid()
            or not samePeriod(data.TaskProgressV2,s) then return false end
        local plan=System.PlanClaim(pc,kind,id,System.LiveContext(s,area,true))
        if not plan then return false end
        local reason
        tx,reason=stage(data,pc,pawn,plan,s)
        if not tx then
            ugcprint("【TaskCenterRewards】领奖构建未提交："..tostring(reason))
            return false
        end
        return true
    end,true)
    if not tx or token~=pc._PlayerArchiveTrustedToken then
        if not ok and why then ugcprint("【TaskCenterRewards】严格存档提交未确认："..tostring(why)) end
        return false,"claimFailed"
    end
    if not ok then
        ugcprint("【TaskCenterRewards】严格存档提交未确认："..tostring(why))
        -- 显式 false 代表未提交；保存异常可能已送达，此时只查原凭据，不发第二次。
        if why=="SavePlayerArchiveData明确返回false" then return false,"claimFailed" end
    end
    tx.token,tx.state=token,s
    pc._TaskPendingClaim=tx
    -- 存档可见性延迟时，以同一份凭据补查。没有任何重复写盘或重新计算领奖资格。
    local function retry(attempt)
        if pc._TaskPendingClaim~=tx or pc._ArchiveExitStarted or pc._PlayerArchiveTrustedToken~=token then return end
        if not pc._TaskClaimBusy and server.Current(pc)==s then
            pc._TaskClaimBusy=true
            pcall(Rewards.Confirm,pc,s)
            pc._TaskClaimBusy=nil
        end
        if pc._TaskPendingClaim==tx and attempt<2 then
            UGCGameSystem.SetTimer(pc,function() retry(attempt+1) end,2,false)
        end
    end
    local called,done,why=pcall(Rewards.Confirm,pc,s)
    if pc._TaskPendingClaim==tx and UGCGameSystem.SetTimer then
        UGCGameSystem.SetTimer(pc,function() retry(1) end,0.5,false)
    end
    if pc._TaskPendingClaim==tx then return false,"claimPending" end
    if not called then return false,"claimFailed" end
    return done,why
end
function Rewards.Claim(pc,...)
    if pc._TaskClaimBusy then return false,"busy" end
    pc._TaskClaimBusy=true
    local ok,done,why=pcall(claim,pc,...)
    pc._TaskClaimBusy=nil
    if not ok then
        ugcprint("【TaskCenterRewards】领奖异常 "..tostring(done))
        return false,"claimFailed"
    end
    return done,why
end
return Rewards
