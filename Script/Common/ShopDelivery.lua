--- 只接收官方支付成功委托。背包不足时沿用轮盘的持久补发队列。
local D = {}
local Catalog = require("Script.Common.PetShopCatalog")
local Fulfill = require("Script.Common.ShopFulfillment")
local Archive = require("Script.Common.Utils.Phase2ArchiveHelper")
local Exit = require("Script.gamemode.ControllerExitGame")
local Areas = require("Script.Common.Utils.WorkAreaSystem")
local MAPPED_AUTO_DELIVERY = { -- 已配置 UGCObjectMapping 自动转实体的商品，不再重复调 GrantItemOrEnqueue 防买1给2
    [9000127] = true, -- 1127 -> 8310083 定魂锁
    [9000128] = true, -- 1128 -> 8310084 神话洗练石
    [9000129] = true, -- 1129 -> 8310085 转生保级符
}
local products = {} -- 仅开放目录白名单
for _,group in ipairs({Catalog.Gifts,Catalog.NewItems}) do
    for _,row in ipairs(group) do products[row.ProductID]=row end
end

local giftByItem={} -- 背包实体编号只能对应一个在售礼包
for _,row in ipairs(Catalog.Gifts) do
    assert(not giftByItem[row.ItemID],"商城礼包实体编号重复")
    giftByItem[row.ItemID]=row
end

--- 仅使用当前服务端图鉴，按策划配置顺序确定可补齐的羁绊。
function D.Missing(pc)
    local state=pc._Phase2State
    local dex=state and state.PetDexUnlocked
    return dex and Fulfill.Options(dex.pets or {})[1]
end

--- 暂无目标时保留补齐资格。先扣资格再生成，避免图鉴解锁回调重入。
function D.Redeem(pc)
    if not pc or not pc:HasAuthority() or not pc._PlayerArchiveLoaded or pc._ArchiveExitStarted or pc._shopRedeeming then return end
    local b=pc._Phase2State and pc._Phase2State.ShopBenefits
    if not b or (b.bonds or 0)<1 then return end
    local choice=D.Missing(pc)
    if not choice then return end
    pc._shopRedeeming=true
    b.bonds=b.bonds-1
    local ok,done=pcall(function() return require("Script.Common.PetWheelService").GrantShopPet(pc,choice.PetKey) end)
    pc._shopRedeeming=nil
    if not ok or not done then b.bonds=b.bonds+1 end
    ugcprint("【ShopDelivery+Redeem】出口 self="..tostring(pc).." HasAuthority=true 目标="..tostring(choice.PetKey).." 结果="..tostring(done).." 待补="..b.bonds)
    return ok and done
end

--- 官方成功回调唯一入账点，短窗保护与现有轮盘一致。
function D.Handle(pc,pid,count)
    pid,count=tonumber(pid),tonumber(count)
    local row=products[pid]
    if not row then return false end
    local tag="【ShopDelivery+Handle】"
    ugcprint(tag.."入口 self="..tostring(pc).." HasAuthority="..tostring(pc:HasAuthority()).." ProductID="..pid.." Count="..tostring(count))
    if not pc:HasAuthority() then ugcprint(tag.."错误 客户端拒绝发奖") return true end
    local ok,err=pcall(function()
        assert(pc._PlayerArchiveLoaded and not pc._ArchiveExitStarted and pc._Phase2State,"存档未就绪")
        assert(count and count>=1 and count==math.floor(count),"购买数异常")
        local now=os and os.clock and os.clock()
        pc._shopRecent=pc._shopRecent or {}
        if now and now-(pc._shopRecent[pid] or -1)<0.25 then ugcprint(tag.."短窗重复回调") return end
        pc._shopRecent[pid]=now
        local state=pc._Phase2State
        local pawn=assert(UGCGameSystem.GetPlayerPawnByPlayerController(pc))
        local plan={Items={}}
        local wheel=require("Script.Common.PetWheelService")
        -- 礼包和普通商品均按购买份数整件发放。未开启前不结算任何包内奖励。
        if MAPPED_AUTO_DELIVERY[pid] then
            ugcprint(tag.."商品已走 UGCObjectMapping 自动入包，跳过手动 GrantItemOrEnqueue ProductID="..pid)
        elseif row.Delivery=="UniversalShard" then
            Archive.AddUniversalShard(state,count)
        else
            plan.Items[1]={itemId=assert(row.ItemID,"缺少实体物品编号"),count=1}
        end
        local pending=0
        for _,item in ipairs(plan.Items) do
            local status,g,q=Archive.GrantItemOrEnqueue(pawn,pc,item.itemId,item.count*count,"StarShop_"..pid)
            ugcprint(tag.."物品="..item.itemId.." 状态="..status.." 到账="..g.." 补发="..q)
            assert(g+q==item.count*count,"物品数量不符")
            pending=pending+q
        end
        if row.Limit and row.Limit > 0 then
            local periodKey = wheel.GetShopPeriodKey(row.Period)
            state.ShopBenefits = type(state.ShopBenefits) == "table" and state.ShopBenefits or {}
            state.ShopBenefits.limits = type(state.ShopBenefits.limits) == "table" and state.ShopBenefits.limits or {}
            local key = tostring(pid)
            local rec = state.ShopBenefits.limits[key]
            local prev = (type(rec) == "table" and rec.period == periodKey and tonumber(rec.count)) or 0
            state.ShopBenefits.limits[key] = { period = periodKey, count = prev + count }
        end
        assert(Exit.UpdatePlayerArchive(pc,"StarShop_"..pid,function(data)
            Archive.MergeIntoArchive(data,pc)
            return true
        end),"未确认保存")
        pcall(function()
            UnrealNetwork.CallUnrealRPC(pc,pc,"FWDRPC_Call","ClientSyncPhase2State",wheel.BuildClientSyncPayload(pc))
            UnrealNetwork.CallUnrealRPC(pc,pc,"FWDRPC_Call","ClientStarShopOffer",0,D.Missing(pc)~=nil)
            require("Script.Common.Utils.BackpackCapacityHelper").NotifyTip(pc,row.Name..(pending>0 and "已购买，背包不足部分待补发" or row.Rewards and "已到账，可在背包礼包打开" or "已到账"))
        end)
    end)
    if not ok then
        ugcprint(tag.."错误 ProductID="..pid.." error="..tostring(err))
        Exit.MarkExternalTransactionUnresolved(pc,"StarShop_"..pid)
    end
    ugcprint(tag.."出口 ProductID="..pid.." ok="..tostring(ok))
    return true
end
--- 仅由服务端背包使用事件调用。下单时只获得完整礼包，开包时按当前进度计算一次。
function D.Open(pc,itemID)
    local tag="【ShopDelivery+Open】"
    local authority=pc and pc:HasAuthority()
    itemID=tonumber(itemID)
    ugcprint(tag.."入口 self="..tostring(pc).." HasAuthority="..tostring(authority).." ItemID="..tostring(itemID))
    if not authority or pc._shopUsing or pc._shopGiftPending then
        ugcprint(tag.."出口 拒绝错端、重入或未决开包")
        return false
    end
    local row=giftByItem[itemID] -- 只允许服务端目录中的实体
    if not row or not pc._PlayerArchiveLoaded or pc._ArchiveExitStarted or not pc._Phase2State then
        ugcprint(tag.."出口 非商城礼包或存档未就绪")
        return false
    end
    local pid=row.ProductID
    local source="StarShopOpen_"..pid
    local state=pc._Phase2State
    local pending=0 -- 本次需补发的实物数量
    pc._shopUsing=true
    local ok,err=pcall(function()
        local pawn=assert(UGCGameSystem.GetPlayerPawnByPlayerController(pc),"角色未就绪")
        local bag=UGCBackpackSystemV2
        local before=bag.GetItemCountV2(pawn,itemID)
        assert(before and before>=1,"礼包不足")
        local lv,reb=Areas.GetProgress(pc)
        local pick=pid==9000113 and D.Missing(pc) or nil
        local plan=assert(Fulfill.Resolve(pc,pid,{Level=math.max(1,lv),RebornCount=reb,PetKey=pick and pick.PetKey}))
        local balance=plan.Gold>0 and assert(UGCAttributeSystem.GetGameAttributeValue(pawn,"Gold"))
        local wheel=require("Script.Common.PetWheelService")
        ugcprint(tag.."商品="..pid.." 扣前="..before.." 奖励种类="..#plan.Items.." 金币="..plan.Gold)
        -- 从尝试扣除至存档确认之间，发生未知结果禁止自动重放，避免重复发放。
        pc._shopGiftPending=source
        bag.RemoveItemV2(pawn,itemID,1)
        local after=bag.GetItemCountV2(pawn,itemID)
        if after==before then pc._shopGiftPending=nil end
        assert(after==before-1,"礼包扣除未确认")
        if plan.Gold>0 then
            UGCAttributeSystem.SetGameAttributeValue(pawn,"Gold",balance+plan.Gold)
            assert(UGCAttributeSystem.GetGameAttributeValue(pawn,"Gold")>balance,"金币入账异常")
        end
        if plan.SoulWallet.LuckyStarSand then Archive.AddLuckyStarSand(state,plan.SoulWallet.LuckyStarSand) end
        if plan.SoulWallet.UniversalSoulShard then Archive.AddUniversalShard(state,plan.SoulWallet.UniversalSoulShard) end
        for _,item in ipairs(plan.Items) do
            local status,g,q=Archive.GrantItemOrEnqueue(pawn,pc,item.itemId,item.count,source)
            ugcprint(tag.."物品="..item.itemId.." 状态="..status.." 到账="..g.." 补发="..q)
            assert(g+q==item.count,"奖励数量异常")
            pending=pending+q
        end
        if plan.Pet or plan.PendingBond then
            state.ShopBenefits=state.ShopBenefits or {}
            state.ShopBenefits.bonds=(state.ShopBenefits.bonds or 0)+1
            D.Redeem(pc)
        end
        assert(Exit.UpdatePlayerArchive(pc,source,function(data)
            Archive.MergeIntoArchive(data,pc)
            return true
        end),"开包存档未确认")
        pc._shopGiftPending=nil
        pcall(function()
            UnrealNetwork.CallUnrealRPC(pc,pc,"FWDRPC_Call","ClientSyncPhase2State",wheel.BuildClientSyncPayload(pc))
            UnrealNetwork.CallUnrealRPC(pc,pc,"FWDRPC_Call","ClientStarShopOffer",0,D.Missing(pc)~=nil)
        end)
    end)
    pc._shopUsing=nil
    local message=row.Name.."已开启"
    if not ok then
        ugcprint(tag.."错误 ProductID="..pid.." error="..tostring(err).." 未决="..tostring(pc._shopGiftPending))
        if pc._shopGiftPending then
            Exit.MarkExternalTransactionUnresolved(pc,source)
            message="开包结果待核对，请勿重复操作"
        else
            message="未能打开，请检查礼包数量及角色状态"
        end
    elseif pid==9000113 and (state.ShopBenefits.bonds or 0)>0 then
        message=message.."，SSR 待羁绊缺一时补齐"
    end
    if ok and pending>0 then message=message.."，背包不足部分待补发" end
    pcall(function() require("Script.Common.Utils.BackpackCapacityHelper").NotifyTip(pc,message) end)
    ugcprint(tag.."出口 ProductID="..pid.." ok="..tostring(ok).." 补发="..pending)
    return ok
end

return D
