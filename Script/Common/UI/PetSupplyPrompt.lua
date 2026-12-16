-- 页面只展示缺口和核实过的报价。支付走现有官方二次确认；这里不扣币、不发货、不续做原操作。
local Supply = {}
local ids = {[8310083]=9000127, [8310084]=9000128, [8310085]=9000129}
local pending = setmetatable({}, {__mode="k"})
local waiting = setmetatable({}, {__mode="k"})

local function integer(n)
    n=tonumber(n)
    if n and n>=0 and n<math.huge and n==math.floor(n) then return n end
end

local function product(item)
    local catalog=require("Script.Common.PetShopCatalog")
    if item=="YueKa" then
        for _,id in ipairs(catalog.PassProducts) do
            if id==9000017 then
                return {Name="打工月卡",ProductID=id,Art="T_ShopIcon03",
                    Description="购买的是打工月卡，永久称号「打工皇帝」为月卡附赠权益。"}
            end
        end
    elseif ids[item] then
        for _,row in ipairs(catalog.NewItems) do
            if row.ItemID==item and row.ProductID==ids[item] and row.Delivery=="Item" then return row end
        end
    end
end

-- 仅服务端回读的数量或称号归属可以消除「等待到账」；道具变化也可能来自其它途径。
function Supply.Observe(pc,item,n)
    local held=pc and waiting[pc]
    if held and held[item] and integer(n) and tonumber(n)>=held[item] then held[item]=nil end
end

function Supply.Busy(pc)
    return pc and pending[pc]~=nil
end

local function quote(q)
    local pc=UGCGameSystem.GetLocalPlayerController()
    if not pc or pc:HasAuthority()~=false or not pc.PlayerKey then return "玩家信息未同步" end
    q.pc,q.key=pc,pc.PlayerKey
    local row=product(q.item)
    if not row then return "暂无直售商品" end
    q.pid,q.name,q.desc=row.ProductID,row.Name,row.Description
    q.art="/pet_paradise/Asset/UI/ShopFull/"..row.Art.."."..row.Art
    if pending[pc] then return "上一笔购买正在确认" end
    if waiting[pc] and waiting[pc][q.item] then return "已付款，等待到账，请勿重复购买" end
    local monthly=q.item=="YueKa"
    if monthly then
        if q.need~=1 or q.have~=0 then return "月卡权益信息已变化" end
        if (pc.ChenHaoShuJu and pc.ChenHaoShuJu.YueKa==true)
            or require("Script.Common.Utils.TitleSystem").IsUnlocked(pc,"YueKa") then return "已获得月卡称号" end
    else
        local pawn=UGCGameSystem.GetPlayerPawnByPlayerController(pc)
        if not pawn or integer(UGCBackpackSystemV2.GetItemCountV2(pawn,q.item))~=q.have then
            return "库存变化，请刷新后重试"
        end
    end
    local api=UGCCommoditySystem
    if not api or not api.BuyUGCCommodityResultDelegate or not api.BuyUGCCommodity2 then return "购买服务未就绪" end
    -- 不以 PreviewPrice 或旧报价代替实际售价；价格/限制异常时不发单。
    q.unit=integer(api.GetSellingPriceAfterDiscount(q.pid))
    if not q.unit or q.unit<=0 then return "暂无有效报价" end
    q.total=q.unit*q.count
    q.price=string.format("合计 %.0f 绿洲币",q.total)
    local ticket=integer(api.GetTicket(q.key))
    if not ticket then return "绿洲币余额未同步" end
    if ticket<q.total then return "绿洲币不足" end
    local products=api.GetUGCProductList()
    if type(products)~="table" then return "限购信息未同步" end
    local limit=products[q.pid] or products[tostring(q.pid)]
    if limit then
        local room=integer(limit.BuyProductLimitCount)
        if not room or room<q.count then return "可购数量不足" end
    end
    local blocked,tip=require("Script.Common.Utils.BackpackCapacityHelper").CheckGrantBlocked(pc,monthly and q.pid or q.item)
    if blocked~=false then return tip or "请检查背包空间" end
    if not monthly then
        local buyMax=require("Script.Blueprint.Prefabs.UI.ShanDian.QueRen.QueRen").BuyMax
        local room=integer(buyMax.GetBackpackRoomUnits({_productItemID=q.item}))
        if not room or room<q.count then return "请检查背包空间" end
    end
end

function Supply.Quote(item,have,need)
    local q={item=item,have=integer(have),need=integer(need)}
    if not q.have or not q.need or q.need<=q.have or q.need>(item==8310083 and 4 or 1) then
        q.block="请重新同步材料";return q
    end
    q.count=q.need-q.have
    local ok,why=pcall(quote,q)
    if not ok then q.block="暂时无法核实报价" else q.block=why end
    return q
end

local function detach(order)
    if pending[order.pc]~=order then return false end
    pending[order.pc]=nil
    pcall(function() order.delegate:Remove(order.listener,order.owner) end)
    return true
end

function Supply.Close(owner)
    for _,order in pairs(pending) do
        if order.owner==owner then
            -- 窗口销毁后不得回调该页面。已打开的官方支付窗仍可能完成，在超时前拦截重复请求。
            order.done=nil
            pcall(function() order.delegate:Remove(order.listener,owner) end)
            order.owner=nil
        end
    end
end

-- 只有玩家按下明确的「购买」时调用。新报价与展示时不一致，必须重新点选。
function Supply.Confirm(owner,q,done)
    if not owner or not q or q.block or q.used then return false,"请重新确认商品" end
    q.used=true
    local now=Supply.Quote(q.item,q.have,q.need)
    if now.block then return false,now.block end
    if now.pid~=q.pid or now.pc~=q.pc or now.unit~=q.unit or now.count~=q.count or now.key~=q.key
        or now.name~=q.name or now.desc~=q.desc or now.art~=q.art then return false,"商品或价格变化，请重新确认" end
    local pc=q.pc
    local order={pc=pc,owner=owner,done=done,delegate=UGCCommoditySystem.BuyUGCCommodityResultDelegate}
    local function finish(paid)
        if not detach(order) then return end
        if paid then
            waiting[pc]=waiting[pc] or {}
            waiting[pc][q.item]=q.need
        end
        if order.done then pcall(order.done,paid) end
    end
    order.listener=function(_,result,key,commodity,count,uid,pid)
        if pending[pc]~=order or tostring(key)~=tostring(q.key) or tonumber(pid)~=q.pid then return end
        if uid and UGCGameSystem.GetUIDByPlayerController then
            local ok,mine=pcall(UGCGameSystem.GetUIDByPlayerController,pc)
            if ok and mine and tostring(mine)~=tostring(uid) then return end
        end
        local success=result==true or result==0
        if success and integer(count)~=q.count then return end
        finish(success)
    end
    pending[pc]=order
    local ok=pcall(function()
        if order.delegate:Add(order.listener,owner)==false then error("delegate") end
        UGCGameSystem.SetTimer(pc,function() finish(nil) end,60,false)
    end)
    if not ok then detach(order);return false,"购买服务未就绪" end
    local opened=pcall(function()
        require("Script.Common.Utils.CommodityIconHelper").Buy(q.pid,q.art,q.desc,q.count,"PetSupply")
    end)
    if not opened then detach(order);return false,"购买状态未确认，请核对" end
    return true
end

return Supply
