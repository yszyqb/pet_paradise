--- 仅服务端每份礼包的奖励解析。调用方核对官方订单、限购、容量、物品可用性和幂等账本。
--- 快照必须取自已加载的服务端进度，禁止透传客户端数值。成功后冻结结果，重试不重新计算。
local ShopFulfillment = {}

--- 验证整数范围，排除非数、无穷及异常配置。
local function valid(value, minimum)
    return type(value) == "number" and value >= minimum and value <= 2147483647 and value == math.floor(value)
end

--- 按图鉴实际激活规则列出能补齐羁绊的 SSR。星海新纪元为六选四，不能按六只全收集计算。
local function candidatesFor(pets, bondKey)
    local bonds = require("Script.Common.Utils.PetProgressionCalc").DEX_BONDS -- 服务端羁绊规则
    local master = require("Script.Common.PetMasterConfig") -- 服务端稀有度
    local options = {} -- 按图鉴顺序稳定返回
    for _, bond in ipairs(bonds) do
        if bondKey == nil or bond.key == bondKey then
            local keys = bond.required or bond.requiredAnyOf -- 固定集合或任选集合
            local target = bond.required and #keys or bond.requiredMinCount or 1 -- 需要点亮数
            local owned, missing = 0, {} -- 当前已点亮与缺失候选
            for _, key in ipairs(keys) do
                local record = pets[key] -- 图鉴历史点亮，不以当前出战宠物代替
                if type(record) == "table" and record.unlocked == true then
                    owned = owned + 1
                else
                    local cfg = master.GetByPetKey(key) -- 仅接受主配置确认的 SSR
                    if cfg and cfg.RarityGroup == "SSR" then
                        missing[#missing + 1] = {BondKey = bond.key, PetKey = key}
                    end
                end
            end
            if target - owned == 1 then
                for _, option in ipairs(missing) do
                    options[#options + 1] = option
                end
            end
        end
    end
    return options
end

--- 只生成新表，不写入控制器、背包、钱包、图鉴或存档。
local function resolveOne(controller, productID, snapshot)
    local catalog = require("Script.Common.PetShopCatalog") -- 只读商城目录
    local gift -- 按官方商品号匹配唯一礼包
    for _, row in ipairs(catalog.Gifts) do
        if row.ProductID == productID then
            if gift then return nil, "礼包商品编号重复" end
            gift = row
        end
    end
    if not gift or type(gift.Rewards) ~= "table" or not next(gift.Rewards) then
        return nil, "未配置礼包奖励"
    end
    local items = {[8310108] = true, [8310109] = true, [8320013] = true, [8320014] = true} -- 轮盘单抽券与十连券（含旧号兼容）
    for _, row in ipairs(catalog.NewItems) do
        if row.Delivery == "Item" and row.ItemID ~= 8320010 then items[row.ItemID] = true end
    end
    local state = controller._Phase2State -- 直接只读已恢复状态，避免惰性创建空档
    local plan = {ProductID = productID, Items = {}, SoulWallet = {}, Gold = 0} -- 每份增量
    for key, count in pairs(gift.Rewards) do
        if not valid(count, 1) then return nil, "奖励数量异常" end
        if items[key] then
            plan.Items[#plan.Items + 1] = {itemId = key, count = count}
        elseif key == "StarSand" or key == "UniversalShard" then
            local field = key == "StarSand" and "LuckyStarSand" or "UniversalSoulShard" -- 钱包真实字段
            local balance = state and state.SoulWallet and state.SoulWallet[field] -- 已加载余额
            if not valid(balance, 0) or not valid(balance + count, 0) then return nil, "钱包未就绪或余额异常" end
            plan.SoulWallet[field] = count
        elseif key == "MaxAreaBaseGold" then
            if not valid(snapshot.Level, 1) or not valid(snapshot.RebornCount, 0) then return nil, "缺少有效的服务端等级或转生记录" end
            local area = require("Script.Common.Utils.WorkAreaSystem") -- 与打工区共用解锁门槛
            plan.AreaId = area.GetMaxUnlocked({Level = snapshot.Level, RebornCount = snapshot.RebornCount})
            local base = area.GetBaseGold(plan.AreaId) -- 保留原项目零转十区基准
            if not valid(base, 1) or not valid(base * count, 1) then return nil, "最高区基础金币异常" end
            plan.Gold = base * count
        elseif key == "MissingBondSSR" then
            local pets = state and state.PetDexUnlocked and state.PetDexUnlocked.pets -- 图鉴点亮快照
            if count ~= 1 or type(pets) ~= "table" then return nil, "图鉴未就绪或宠物数量异常" end
            local options = candidatesFor(pets, snapshot.BondKey) -- 重新校验选择仍有效
            if #options == 0 then plan.PendingBond=true end
            for _, option in ipairs(options) do
                if snapshot.PetKey == option.PetKey or (snapshot.PetKey == nil and #options == 1) then
                    plan.Pet = option
                    break
                end
            end
            if not plan.Pet and not plan.PendingBond then return nil, "请从当前羁绊缺少的 SSR 中选择一只", options end
        else
            return nil, "无法识别的奖励字段 " .. tostring(key)
        end
    end
    table.sort(plan.Items, function(a, b) return a.itemId < b.itemId end)
    return plan
end

--- 返回每份奖励计划，失败返回 nil、原因及可选的 SSR 候选列表。禁止在失败时扣费或替换成老道具。
function ShopFulfillment.Resolve(controller, productID, snapshot)
    local tag = "【ShopFulfillment+Resolve】" -- 统一日志标记
    ugcprint(tag .. "入口 self=" .. tostring(controller) .. " ProductID=" .. tostring(productID))
    local ok, result, reason, options = pcall(function()
        local authority = controller and controller:HasAuthority() -- 只允许服务端读取权威快照
        ugcprint(tag .. "HasAuthority=" .. tostring(authority))
        if authority ~= true then return nil, "仅允许服务端解析礼包" end
        if not valid(productID, 1) or (snapshot ~= nil and type(snapshot) ~= "table") then return nil, "礼包参数无效" end
        return resolveOne(controller, productID, snapshot or {})
    end)
    if not ok then
        ugcprint(tag .. "异常 error=" .. tostring(result) .. " ProductID=" .. tostring(productID))
        result, reason = nil, "礼包配置或进度读取异常"
    end
    if result then
        ugcprint(tag .. "出口 实体种类=" .. #result.Items .. " 金币=" .. result.Gold .. " 宠物=" .. tostring(result.Pet and result.Pet.PetKey))
    else
        ugcprint(tag .. "拒绝并退出 原因=" .. tostring(reason) .. " 候选数=" .. tostring(options and #options or 0))
    end
    return result, reason, options
end

ShopFulfillment.Options=candidatesFor
return ShopFulfillment