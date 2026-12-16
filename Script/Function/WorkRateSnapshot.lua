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
        trace.rows[#trace.rows + 1] = { group = "base", source = name, goldDelta = dg, expDelta = de }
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
    local function add(group, source, g, e, mode)
        if (g and g ~= 0) or (e and e ~= 0) then
            trace.rows[#trace.rows + 1] = { group = group, source = source, goldDelta = g or 0, expDelta = e or 0, mode = mode or "percent" }
        end
    end
    local function formatBondLabel(names)
        if type(names) ~= "table" or #names == 0 then return "图鉴·羁绊" end
        if #names > 2 then return string.format("图鉴·羁绊（%d项）", #names) end
        return "图鉴·羁绊（" .. table.concat(names, "、") .. "）"
    end

    local t1Label = (acc.temple1Lv and acc.temple1Lv > 0) and string.format("神殿·聚宝圣像（%d阶）", acc.temple1Lv) or "神殿·聚宝圣像"
    local t2Label = (acc.temple2Lv and acc.temple2Lv > 0) and string.format("神殿·启智圣像（%d阶）", acc.temple2Lv) or "神殿·启智圣像"
    add("account", t1Label, acc.templeGold, 0)
    add("account", t2Label, 0, acc.templeExp)
    local dex = acc.dex -- 空图鉴不产生额外分项。
    local dg, de = dex.dexGold or 0, dex.dexExp or 0
    add("account", "图鉴·单宠点亮", dex.unlockGold or 0, dex.unlockExp or 0)
    local msLabel = (dex.milestoneLevel and dex.milestoneLevel > 0) and string.format("图鉴·里程碑（Lv.%d）", dex.milestoneLevel) or "图鉴·里程碑"
    add("account", msLabel, dg - (dex.unlockGold or 0), de - (dex.unlockExp or 0))
    local bondGold, bondExp = dex.goldAdd - dg, dex.expAdd - de
    local goldBondLabel = formatBondLabel(dex.goldBondNames or dex.activeBondNames)
    local expBondLabel = formatBondLabel(dex.expBondNames or dex.activeBondNames)
    if goldBondLabel == expBondLabel then
        add("account", goldBondLabel, bondGold, bondExp)
    else
        add("account", goldBondLabel, bondGold, 0)
        add("account", expBondLabel, 0, bondExp)
    end

    if acc.titleCollectGold ~= nil then
        add("account", "称号·收集属性", acc.titleCollectGold or 0, acc.titleCollectExp or 0)
        local wearLabel = (acc.wearingTitleName and acc.wearingTitleName ~= "") and ("称号·佩戴（" .. acc.wearingTitleName .. "）") or "称号·佩戴加成"
        add("account", wearLabel, acc.titleWearGold or 0, acc.titleWearExp or 0)
    else
        add("account", "称号加成", acc.titleGold, acc.titleExp)
    end

    if acc.auraGold ~= 0 then
        add("account", "全队光环·赤焰祥麟", acc.auraGold, 0)
    elseif pet.info and pet.info.petKey == "UR_01" and not pet.isActiveOnField then
        add("account", "全队光环·赤焰祥麟", 0.20, 0, "inactive_percent")
    end
    if acc.auraExp ~= 0 then
        add("account", "全队光环·瑞雪天马", 0, acc.auraExp)
    elseif pet.info and pet.info.petKey == "UR_02" and not pet.isActiveOnField then
        add("account", "全队光环·瑞雪天马", 0, 0.20, "inactive_percent")
    end

    local tierName = pet.tier and pet.tier.DisplayName
    add("pet", tierName and ("品质档次·" .. tierName) or "宠物固有加成", pet.tierGold, pet.tierExp)

    local petDisplayName = pet.info and pet.info.cfg and pet.info.cfg.DisplayName
    local passiveLabel = petDisplayName and ("在场被动·" .. petDisplayName) or "在场被动"
    if pet.passiveGold ~= 0 or pet.passiveExp ~= 0 then
        add("pet", passiveLabel, pet.passiveGold, pet.passiveExp)
    elseif not pet.isActiveOnField and pet.info and pet.info.cfg and pet.info.cfg.Passive then
        local p = pet.info.cfg.Passive
        local pVal = tonumber(p.Value) or 0
        if pVal ~= 0 then
            if p.Type == "SingleWorkGoldAdd" then
                add("pet", passiveLabel, pVal, 0, "inactive_percent")
            elseif p.Type == "SingleWorkExpAdd" then
                add("pet", passiveLabel, 0, pVal, "inactive_percent")
            elseif p.Type == "SingleWorkGoldAndExpAdd" then
                add("pet", passiveLabel, pVal, pVal, "inactive_percent")
            end
        end
    end

    local starLv = (pet.info and pet.info.starLevel) or 0
    add("pet", string.format("星魂·本宠（%d星）", starLv), pet.ownStarGold, pet.ownStarExp)
    add("pet", "星魂·5星全队共鸣", pet.resonanceGold, pet.resonanceExp)
    add("pet", starLv >= 4 and "词缀加成（含4星+10%）" or "词缀加成", pet.affixGold, pet.affixExp)
    if pet.rebirthGoldMul ~= 1 or pet.rebirthExpMul ~= 1 then
        local rbLabel = (pet.rebirthCount and pet.rebirthCount > 0) and string.format("转生倍率（%d转）", pet.rebirthCount) or "转生倍率"
        add("factor", rbLabel, pet.rebirthGoldMul, pet.rebirthExpMul, "factor")
    end
    if trace.incense and trace.incense ~= 1 then
        add("factor", trace.incense >= 1.49 and "招财香炉·自身" or "招财香炉·同局共享", trace.incense, trace.incense, "factor")
    end
    local perfect = 1 + (trace.titlePerfect and acc.titlePerfectAdd or 0) -- 在线确定性结算乘区
    if perfect ~= 1 then add("factor", "完美打工·称号加成", perfect, perfect, "factor") end
    local incenseMul = trace.incense or 1
    local baseGoldPool = trace.baseGold or (incenseMul > 0 and (math.max(0, gold) / incenseMul) or math.max(0, gold))
    local baseExpPool = trace.baseExp or (incenseMul > 0 and (math.max(0, exp) / incenseMul) or math.max(0, exp))
    local pools = {
        baseGold = baseGoldPool,
        baseExp = baseExpPool,
        accountGold = acc.accountGoldPool,
        accountExp = acc.accountExpPool,
        petGold = pet.petGoldPool,
        petExp = pet.petExpPool,
        factorGold = incenseMul * pet.rebirthGoldMul * perfect,
        factorExp = incenseMul * pet.rebirthExpMul * perfect,
    }
    local totalGold = math.max(0, gold) * pet.rebirthGoldMul * acc.accountGoldPool * pet.petGoldPool * perfect
    local totalExp = math.max(0, exp) * pet.rebirthExpMul * acc.accountExpPool * pet.petExpPool * perfect
    local keys = {
        tostring(level), tostring(gold), tostring(exp), tostring(charm), tostring(pet.isActiveOnField),
        tostring(pools.baseGold), tostring(pools.baseExp), tostring(pools.accountGold), tostring(pools.accountExp),
        tostring(pools.petGold), tostring(pools.petExp), tostring(pools.factorGold), tostring(pools.factorExp),
    }
    for _, row in ipairs(trace.rows) do
        keys[#keys + 1] = tostring(row.group or "") .. ":" .. row.source .. ":" .. tostring(row.mode or "") .. ":" .. tostring(row.goldDelta) .. ":" .. tostring(row.expDelta)
    end
    for _, row in ipairs(charmRows) do
        keys[#keys + 1] = row.source .. ":" .. row.mode .. ":" .. tostring(row.value)
    end
    local signature = table.concat(keys, "|") -- 总数相同但来源不同时也要刷新。
    if signature == watch.last then return end
    local payload = { base = 1, goldTotal = totalGold, expTotal = totalExp, effectiveCharm = charm, charmRows = charmRows, rows = trace.rows, pools = pools, level = level }
    UnrealNetwork.CallUnrealRPC(pc, pc, "FWDRPC_Call", "ClientWorkRateSourceSnapshot", actor, watch.token, payload)
    watch.last = signature
    ugcprint("【WorkRateSnapshot+Send】出口 self=" .. tostring(actor) .. " HasAuthority=true token=" .. watch.token
        .. " gold=" .. totalGold .. " exp=" .. totalExp .. " charm=" .. charm
        .. " temple=" .. acc.templeGold .. "/" .. acc.templeExp .. " dex=" .. acc.dex.goldAdd .. "/" .. acc.dex.expAdd .. " rows=" .. #trace.rows)
end

return Snapshot
