--- 道具只从背包的服务端使用事件进入，目标来自仓库已校验的选中槽。
local S={}
local Archive=require("Script.Common.Utils.Phase2ArchiveHelper")
local Clock=require("Script.Common.Utils.TimeUtils")
local Area=require("Script.Common.Utils.WorkAreaSystem")
local function experience() return require("Script.gamemode.ExpLevelUp") end
local Attr=UGCAttributeSystem
local function now() return math.floor(Clock.GetCurrentTimeSec()) end
local function state(pc)
    local a=assert(pc._Phase2State,"存档尚未加载")
    a.ShopBenefits=a.ShopBenefits or {}
    return a.ShopBenefits
end
--- 只读取已恢复的临时权益，避免初始化过程中创建空存档。
function S.Care(pc)
    local a=pc and pc._Phase2State
    local b=a and a.ShopBenefits
    return a and math.max(b and b.week or 0,b and b.month or 0,a.AutoCareEndTime or 0)>now() or false
end
--- 香炉不叠乘，优先自身倍率。
function S.Rate(pc)
    if not pc or not pc:HasAuthority() then return 1 end
    local t=now()
    local function active(owner)
        local a=owner and owner._Phase2State
        return a and a.ShopBenefits and (a.ShopBenefits.incense or 0)>t
    end
    if active(pc) then return 1.5 end
    for _,owner in pairs(UGCGameSystem.GetAllPlayerController() or {}) do
        if active(owner) then return 1.2 end
    end
    return 1
end
--- 存档合并沿用星魂钱包和补发队列。
local function persist(pc)
    return require("Script.gamemode.ControllerExitGame").UpdatePlayerArchive(pc,"StarShopUse",function(data)
        Archive.MergeIntoArchive(data,pc)
        return true
    end)
end
--- 登录和跨日巡检，共用同一个领取标志。
function S.Daily(pc)
    if not pc or not pc:HasAuthority() or pc._ArchiveExitStarted or not pc._PlayerArchiveLoaded then return end
    local b=state(pc)
    local day=os.date("%Y-%m-%d",now())
    if (b.month or 0)>now() and b.lastDay~=day then
        b.lastDay=day
        Archive.GrantItemOrEnqueue(UGCGameSystem.GetPlayerPawnByPlayerController(pc),pc,8310088,1,"StarShopMonthly")
        ugcprint("【ShopItemService+Daily】出口 self="..tostring(pc).." HasAuthority=true 日期="..day.." 保存="..tostring(persist(pc)))
    end
end
function S.Login(pc)
    if not pc or not pc:HasAuthority() then return end
    if require("Script.Common.ShopDelivery").Redeem(pc) then persist(pc) end
    if not S.Care(pc) then return end
    local temple=require("Script.Common.PetTempleService")
    temple.StartAutoCarePatrol(pc)
    temple.RunAutoCarePatrolTick(pc)
end
--- 计算聚宝令的批量收益，按当前派遣区、实际单次耗时和收益倍率折算，不消耗派遣次数。
local function work(pc,pawn,idx)
    local jobs,gold,drops={},0,{}
    local calc=require("Script.Common.Utils.PetProgressionCalc")
    for _,pet in ipairs(require("Script.Common.Utils.PetSkillTargetHelper").GetPetActorList(pc)) do
        if pet.IsWorking and pet.WorkArea and experience().IsRegistered(pc,pet) then
            local duration=math.max(1,calc.GetWorkDuration(pc,pet,pawn))
            local times=math.floor((idx==4 and 28800 or 7200)/duration)
            local area=Area.GetNewArea(pet.WorkArea)
            pet:CalculateWorkRates()
            local function value(k) return tonumber(Attr.GetGameAttributeValue(pet,k)) or 0 end
            gold=gold+times*value("BaseWorkGold")*value("GoldRate")*(idx==4 and 1.3 or 1)
            jobs[#jobs+1]={pet,math.floor(times*value("BaseWorkExp")*value("ExpRate"))}
            if area then
                local _,rules=Area.RollDrops(area.AreaId,pet,function() return 1 end,pc)
                for _,rule in ipairs(rules) do
                    local hits=0
                    for i=1,times do if math.random()<rule.EffectiveChance then hits=hits+1 end end
                    if hits>0 then drops[rule.ItemID]=(drops[rule.ItemID] or 0)+hits*rule.Count end
                end
            end
        end
    end
    assert(#jobs>0 and gold>0,"请先派遣宠物打工")
    return function()
        for _,job in ipairs(jobs) do
            assert(experience().ApplyExperience(pc,job[1],job[2]))
            pc._shopEffectStarted=true
        end
        Attr.SetGameAttributeValue(pawn,"Gold",Attr.GetGameAttributeValue(pawn,"Gold")+math.floor(gold))
        for id,n in pairs(drops) do Archive.GrantWorkDrop(pawn,pc,id,n,"StarShopWork") end
    end
end
--- 先校验状态和目标，扣除一件并回读后才应用。
local function use(pc,idx)
    assert(pc._PlayerArchiveLoaded and not pc._ArchiveExitStarted,"存档未就绪")
    local row=assert(require("Script.Common.PetShopCatalog").NewItems[idx])
    local pawn=assert(UGCGameSystem.GetPlayerPawnByPlayerController(pc))
    local b=state(pc)
    local day=os.date("%Y-%m-%d",now())
    if b.day~=day then b.day,b.scroll,b.work=day,0,0 end
    local apply
    if idx==1 or idx==2 or idx==12 then
        local pet=pc._currentPetActor
        assert(pet and experience().IsRegistered(pc,pet),"请先在仓库选中自己的宠物")
        local level,_,cap=experience().GetAuthoritativeValues(pc,nil,pet)
        if idx==1 then
            apply=function()
                if level<1000 then
                    assert(experience().SetAuthoritativeLevel(pc,pet,level+1,true))
                    pcall(function() require("Script.Common.Utils.TaskCenterServer").RecordLevels(pc,level,level+1) end)
                else assert(experience().ApplyExperience(pc,pet,math.max(5000000,math.floor(cap*0.2)))) end
            end
        elseif idx==2 then
            assert((b.scroll or 0)<20,"本日卷轴次数已用完")
            local seconds=require("Script.Common.Utils.PetProgressionCalc").GetWorkDuration(pc,pet,pawn)
            local amount=Area.GetBaseExp(Area.GetMaxUnlocked(pet))*math.floor(7200/math.max(seconds,1))
            assert(amount>0,"区域经验无效")
            apply=function() assert(experience().ApplyExperience(pc,pet,amount)) b.scroll=(b.scroll or 0)+1 end
        else
            local charm=assert(Attr.GetGameAttributeValue(pet,"CharmValue"))
            apply=function()
                Attr.SetGameAttributeValue(pet,"CharmValue",charm+150)
                pc._shopEffectStarted=true
                if pc.RefreshTotalCharmValue then pc:RefreshTotalCharmValue() end
            end
        end
    elseif idx==3 or idx==4 then
        assert(idx==4 or (b.work or 0)<10,"本日聚宝令次数已用完")
        local settle=work(pc,pawn,idx)
        apply=function() settle() if idx==3 then b.work=(b.work or 0)+1 end end
    elseif idx==5 or idx==6 then
        local field=idx==5 and "week" or "month"
        apply=function()
            b[field]=math.max(now(),b[field] or 0)+(idx==5 and 7 or 30)*86400
            pc._shopEffectStarted=true
            S.Login(pc)
        end
    elseif idx==11 then apply=function()
        b.incense=now()+3600
        pc._shopEffectStarted=true
        local helper=require("Script.Common.Utils.PetSkillTargetHelper")
        local seen={}
        for _,owner in pairs(UGCGameSystem.GetAllPlayerController() or {}) do
            for _,p in ipairs(helper.GetPetActorList(owner) or {}) do
                if p and not seen[p] and type(p.CalculateWorkRates)=="function" then
                    seen[p]=true
                    pcall(p.CalculateWorkRates,p)
                end
            end
        end
    end end
    assert(apply,"请在对应玩法中使用")
    local bag=UGCBackpackSystemV2
    local before=bag.GetItemCountV2(pawn,row.ItemID)
    assert(before and before>=1,"道具不足")
    bag.RemoveItemV2(pawn,row.ItemID,1)
    assert(bag.GetItemCountV2(pawn,row.ItemID)==before-1,"扣除数量不符")
    local applied,err=pcall(apply)
    if not applied then
        if not pc._shopEffectStarted then
            Archive.GrantItemOrEnqueue(pawn,pc,row.ItemID,1,"StarShopRefund")
        else
            require("Script.gamemode.ControllerExitGame").MarkExternalTransactionUnresolved(pc,"StarShopPartial_"..idx)
        end
        persist(pc)
        error(err)
    end
    assert(persist(pc),"道具已使用，保存待核对")
    return row.Name.."已使用"
end
function S.Use(pc,idx)
    local tag="【ShopItemService+Use】"
    if not pc or not pc:HasAuthority() or pc._shopUsing then ugcprint(tag.."拒绝错端或重复调用") return end
    ugcprint(tag.."入口 self="..tostring(pc).." HasAuthority=true idx="..idx)
    pc._shopEffectStarted=nil
    pc._shopUsing=true
    local ok,msg=pcall(use,pc,idx)
    pc._shopUsing=nil
    pc._shopEffectStarted=nil
    ugcprint(tag..(ok and "出口 " or "错误 error=")..tostring(msg))
    require("Script.Common.Utils.BackpackCapacityHelper").NotifyTip(pc,ok and msg or string.match(tostring(msg),"[^:]+$"))
end
return S
