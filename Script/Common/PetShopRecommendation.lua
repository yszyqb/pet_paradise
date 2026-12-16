--- 只计算推荐候选，不决定可售状态，不发奖。调用方在成功结算后传入本次变化。
local PetShopRecommendation = {}

--- 逐次转生与解锁跨越的节点，批量操作最多推荐一次。
local milestones = {
    Rebirth = {1, 5, 10, 15},
    Area = {11, 15, 18, 20}
}

--- 纯展示事件快照，不接收客户端指定的商品或奖励。
function PetShopRecommendation.Select(event)
    local kind = type(event) == "table" and event.Kind or nil -- 已结算事件类别
    local tag = "【PetShopRecommendation+Select】" -- 统一日志前缀
    ugcprint(tag .. "入口 self=nil HasAuthority=不适用 Kind=" .. tostring(kind))
    local ok, result = pcall(function()
        if not kind or event.Committed ~= true or event.Muted == true then
            ugcprint(tag .. "跳过无效、未提交或已抑制的事件")
            return nil
        end
        local previous, current = event.Previous, event.Current -- 同一指标变动前后值
        ugcprint(tag .. "分支=" .. tostring(kind) .. " 前值=" .. tostring(previous) .. " 后值=" .. tostring(current))
        if milestones[kind] and type(previous) == "number" and type(current) == "number" then
            for _, level in ipairs(milestones[kind]) do
                if previous < level and current >= level then
                    ugcprint(tag .. "首次跨越节点=" .. tostring(level))
                    return kind == "Area" and 9000115 or 9000111
                end
            end
        elseif kind == "Polish" and (event.Quality == 5 or event.Quality == 6) and event.ShortOfLocks == true then
            return 9000112
        elseif kind == "Bond" and type(previous) == "number" and previous > 1 and current == 1 and event.MissingSSR == true then
            return 9000113
        elseif kind == "Wheel" and type(previous) == "number" and previous < 40 and type(current) == "number" and current >= 40 then
            return 9000114
        elseif kind == "RankGap" and type(previous) == "number" and previous > 0.15 and type(current) == "number" and current > 0 and current <= 0.15 then
            return 9000116
        end
        ugcprint(tag .. "未命中推荐条件")
        return nil
    end)
    if not ok then
        ugcprint(tag .. "计算失败 error=" .. tostring(result) .. " Kind=" .. tostring(kind))
        result = nil
    end
    ugcprint(tag .. "出口 ProductID=" .. tostring(result))
    return result
end

--- 同局同类只提示一次，交易入口独立于推荐。抑制短时间连续弹窗。
function PetShopRecommendation.Push(pc,event)
    local tag="【PetShopRecommendation+Push】"
    local ok,err=pcall(function()
        if not pc or not pc:HasAuthority() or not pc._PlayerArchiveLoaded or pc._ArchiveExitStarted then return end
        local id=PetShopRecommendation.Select(event)
        local now=require("Script.Common.Utils.TimeUtils").GetCurrentTimeSec()
        local missing=require("Script.Common.ShopDelivery").Missing(pc)~=nil
        pc._offersSeen=pc._offersSeen or {}
        if id and (pc._offersSeen[id] or now<(pc._offerCooldown or 0)) then id=nil end
        if not id and event.Kind~="Bond" and event.Kind~="Init" then return end
        if id then pc._offersSeen[id]=true pc._offerCooldown=now+120 end
        -- 转生/洗练后只同步状态（原协议 ID=0 不开页），保留推荐判定、去重和冷却。
        -- 购买仍由玩家在当前界面主动确认；其它场景照常展示。
        local quiet=event.Kind=="Rebirth" or event.Kind=="Polish"
        local displayID=quiet and 0 or id or 0
        UnrealNetwork.CallUnrealRPC(pc,pc,"FWDRPC_Call","ClientStarShopOffer",displayID,missing)
        ugcprint(tag.."出口 self="..tostring(pc).." HasAuthority=true ID="..tostring(id).." DisplayID="..tostring(displayID))
    end)
    if not ok then ugcprint(tag.."错误 error="..tostring(err)) end
end

--- 仅在最高可进区域实际增长后推荐。
function PetShopRecommendation.Area(pc)
    if not pc or not pc:HasAuthority() then return end
    local area=require("Script.Common.Utils.WorkAreaSystem").GetMaxUnlocked(pc)
    local current=tonumber(string.match(area,"%d+$"))
    local previous=pc._shopMaxArea
    pc._shopMaxArea=math.max(previous or 0,current)
    if previous and current>previous then
        PetShopRecommendation.Push(pc,{Kind="Area",Previous=previous,Current=current,Committed=true})
    end
end
--- 当期金币榜缓存有效时，取榜首或第十名，空榜绝不弹出。
function PetShopRecommendation.Rank(pc,actor,rankID,player)
    if not pc:HasAuthority() or not player or not tonumber(player.Score) or not tonumber(player.Rank) or player.Rank<2 then return end
    local list=actor:GetRankListData(rankID,0)
    local target=list and list[player.Rank>10 and 10 or 1]
    local score=target and tonumber(target.Score)
    if not score or score<=0 then return end
    local gap=(score-player.Score)/score
    pc._shopRankGaps=pc._shopRankGaps or {}
    local previous=pc._shopRankGaps[rankID] or 1
    if pc._PlayerArchiveLoaded then
        pc._shopRankGaps[rankID]=gap
        PetShopRecommendation.Push(pc,{Kind="RankGap",Previous=previous,Current=gap,Committed=true})
    end
end
return PetShopRecommendation
