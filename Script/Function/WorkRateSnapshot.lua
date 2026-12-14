-- 只跟踪主人在仓库选中的宠物，记录本次计算各累加器的真实变化。
local Snapshot = {}
local Calc = require("Script.Common.Utils.PetProgressionCalc") -- 与 WorkGold 结算共享加成来源

--- 选择发生变化时解绑旧实例。旧版选宠调用没有代次，不创建订阅。
function Snapshot.Select(pc, actor, slot, token)
    if not pc:HasAuthority() then
        ugcprint("【WorkRateSnapshot+Select】错误：非服务端")
        return
    end
    -- 道具界面只切换操作对象，不能取消仓库订阅。
    if actor and (type(token) ~= "number" or token < 1 or token > 16777215 or token ~= math.floor(token)) then return end
    local previous = pc._rateSourceActor
    if previous and UGCObjectUtility.IsObjectValid(previous) then previous._workRateWatch = nil end
    pc._rateSourceActor = nil
    pc._rateSourceToken = nil
    if not actor then
        ugcprint("【WorkRateSnapshot+Select】出口：解除旧选择 self=" .. tostring(pc))
        return
    end
    pc._rateSourceActor, pc._rateSourceToken = actor, token
    actor._workRateWatch = { owner = pc, slot = slot, token = token }
    ugcprint("【WorkRateSnapshot+Select】入口及绑定 self=" .. tostring(pc) .. " HasAuthority=true slot=" .. slot .. " token=" .. token)
end

--- 保存当前分支相对上一项的增量。两组累加器各自以 1 为起点。
function Snapshot.Record(trace, group, name, gold, exp)
    local dg, de = gold - trace[group][1], exp - trace[group][2]
    trace[group][1], trace[group][2] = gold, exp
    if dg ~= 0 or de ~= 0 then
        trace.rows[#trace.rows + 1] = { source = name, goldDelta = dg, expDelta = de }
    end
end

--- 两项属性写完后核对主人、原槽和代次，同一份明细只发一次。
function Snapshot.Send(actor, pc, trace, gold, exp, level, acc)
    local watch = actor._workRateWatch
    if not watch or watch ~= trace.watch or not pc or not pc:HasAuthority() or watch.owner ~= pc
        or pc._rateSourceActor ~= actor or pc._rateSourceToken ~= watch.token
        or not pc.WarehouseData then return end
    local slot = watch.slot
    if slot > pc.WarehouseData:Num() or not pc.WarehouseData[slot] or pc.WarehouseData[slot].PetActor ~= actor then return end
    local pet = Calc.GetPetPools(pc, actor, { ownedPets = acc.ownedPets })
    local rawCharm = UGCAttributeSystem.GetGameAttributeValue(actor, "CharmValue")
    local charmRows = {} -- 来源由有效魅力算子按同一次输入生成。
    local charm = Calc.GetPetEffectiveCharm(pc, actor, rawCharm, level, nil, acc, pet, charmRows)
    -- 同组百分比相加，组间相乘。仅展示，不回写基础倍率。
    local function add(source, g, e, mode)
        if g ~= 0 or e ~= 0 then
            trace.rows[#trace.rows + 1] = { source = source, goldDelta = g, expDelta = e, mode = mode or "percent" }
        end
    end
    add("神殿·聚宝圣像", acc.templeGold, 0)
    add("神殿·启智圣像", 0, acc.templeExp)
    add("图鉴加成", acc.dex.goldAdd, acc.dex.expAdd)
    add("称号加成", acc.titleGold, acc.titleExp)
    add("全队光环", acc.auraGold, acc.auraExp)
    add("宠物固有加成", pet.tierGold, pet.tierExp)
    add("在场被动", pet.passiveGold, pet.passiveExp)
    add("星魂加成", pet.starGold, pet.starExp)
    add("词缀加成", pet.affixGold, pet.affixExp)
    if pet.rebirthGoldMul ~= 1 or pet.rebirthExpMul ~= 1 then
        add("转生倍率", pet.rebirthGoldMul, pet.rebirthExpMul, "factor")
    end
    local totalGold = math.max(0, gold) * pet.rebirthGoldMul * acc.accountGoldPool * pet.petGoldPool
    local totalExp = math.max(0, exp) * pet.rebirthExpMul * acc.accountExpPool * pet.petExpPool
    local keys = { tostring(level), tostring(gold), tostring(exp), tostring(charm) }
    for _, row in ipairs(trace.rows) do
        keys[#keys + 1] = row.source .. ":" .. tostring(row.goldDelta) .. ":" .. tostring(row.expDelta)
    end
    for _, row in ipairs(charmRows) do
        keys[#keys + 1] = row.source .. ":" .. row.mode .. ":" .. tostring(row.value)
    end
    local signature = table.concat(keys, "|") -- 总数相同但来源不同时也要刷新。
    if signature == watch.last then return end
    local payload = { base = 1, goldTotal = totalGold, expTotal = totalExp, effectiveCharm = charm, charmRows = charmRows, rows = trace.rows, level = level }
    UnrealNetwork.CallUnrealRPC(pc, pc, "FWDRPC_Call", "ClientWorkRateSourceSnapshot", actor, watch.token, payload)
    watch.last = signature
    ugcprint("【WorkRateSnapshot+Send】出口 self=" .. tostring(actor) .. " HasAuthority=true token=" .. watch.token
        .. " gold=" .. totalGold .. " exp=" .. totalExp .. " charm=" .. charm
        .. " temple=" .. acc.templeGold .. "/" .. acc.templeExp .. " dex=" .. acc.dex.goldAdd .. "/" .. acc.dex.expAdd .. " rows=" .. #trace.rows)
end

return Snapshot
