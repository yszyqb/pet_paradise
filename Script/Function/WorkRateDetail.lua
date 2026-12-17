-- 客户端只展示本次选宠的服务端快照，绝不按本地增益重新计算倍率。
local Detail = {}
local current, sequence = nil, 0 -- 当前仓库与跨开关的请求代次
local visible, hidden = ESlateVisibility.HitTestInvisible, ESlateVisibility.Collapsed

--- 获取本次仓库的控件。
local function widget(ui, name)
    return assert(ui:ResolveStarWidget(name), "缺少控件 " .. name)
end

--- 隐藏明细，保留同一宠物可复用的数据。
function Detail.Hide(ui)
    ui._rateKind = nil
    local panel = ui:ResolveStarWidget("WorkRateSourcePanel")
    if panel then panel:SetVisibility(hidden) end
end

local function formatMul(v)
    if math.abs(v * 100 - math.floor(v * 100 + 0.5)) >= 0.05 then
        return string.format("×%.3f", v)
    end
    return string.format("×%.2f", v)
end

local function formatInactivePct(v)
    local pct = v * 100
    if math.abs(pct - math.floor(pct + 0.5)) < 0.05 then
        return string.format("未出战(+%.0f%%)", pct)
    end
    return string.format("未出战(+%.1f%%)", pct)
end

local function capLines(lines, maxRows)
    if #lines <= maxRows then return end
    for i, item in ipairs(lines) do
        if item.isBaseLine then
            table.remove(lines, i)
            if lines[1] and lines[1].isBaseHeader then
                lines[1][1] = "【基础乘区(含×1)】"
            end
            break
        end
    end
    if #lines > maxRows then
        for i, item in ipairs(lines) do
            if item.isFactorHeader then
                table.remove(lines, i)
                break
            end
        end
    end
    if #lines > maxRows then
        local overflow = #lines - (maxRows - 1)
        while #lines > maxRows - 1 do
            table.remove(lines)
        end
        lines[maxRows] = { string.format("其余 %d 项已计入小计", overflow), "—" }
    end
end

--- 面板切换时只改变运行数据和显隐。
local function render(ui, reset)
    local kind = ui._rateKind
    if not kind then return end
    local gold, charm = kind == "gold", kind == "charm"
    local entry = ui._selectedWarehouseIndex and ui:GetWarehouseEntry(ui._selectedWarehouseIndex)
    local data = ui._rateData
    if not entry or not entry.PetActor or ui._rateActor ~= entry.PetActor then data = nil end
    local lines = {} -- 每次重建已生效的当前币种条目，旧行统一收起。
    local total, note = "—", entry and "正在同步倍率来源…" or "请先选择宠物"
    local petName = entry and tostring(entry.Name or "") or ""
    if data then
        petName = petName .. " · " .. math.floor(data.level or 1) .. " 级"
        if charm then
            total = string.format("%.0f", data.effectiveCharm)
            local flatItems, pctItems = {}, {}
            local flatSum, pctSum = 0, 0
            for _, row in ipairs(data.charmRows or {}) do
                local value = row.value
                if value and value ~= 0 then
                    if row.mode == "percent" or row.mode == "inactive_percent" then
                        pctItems[#pctItems + 1] = { source = row.source, value = value, mode = row.mode }
                        if row.mode == "percent" then pctSum = pctSum + value end
                    else
                        flatItems[#flatItems + 1] = { source = row.source, value = value, mode = row.mode }
                        flatSum = flatSum + value
                    end
                end
            end
            if #pctItems == 0 then
                for _, item in ipairs(flatItems) do
                    lines[#lines + 1] = { item.source, string.format(item.mode == "base" and "%.0f" or "%+.0f", item.value) }
                end
                note = (#lines > 5 and "上下滑动 · " or "") .. "固定魅力相加=有效魅力"
            else
                lines[#lines + 1] = { "【固定魅力】", string.format("%.0f", flatSum) }
                for _, item in ipairs(flatItems) do
                    lines[#lines + 1] = { "  " .. item.source, string.format(item.mode == "base" and "%.0f" or "%+.0f", item.value) }
                end
                lines[#lines + 1] = { "【魅力加成】", formatMul(1 + pctSum) }
                for _, item in ipairs(pctItems) do
                    local display = item.mode == "inactive_percent" and formatInactivePct(item.value) or string.format("%+.2f%%", item.value * 100)
                    lines[#lines + 1] = { "  " .. item.source, display }
                end
                note = (#lines > 5 and "上下滑动 · " or "") .. "固定魅力 × 魅力加成 = 有效魅力"
            end
        else
            total = string.format("×%.2f", gold and data.goldTotal or data.expTotal)
            local baseItems, accountItems, petItems, factorItems = {}, {}, {}, {}
            for _, row in ipairs(data.rows) do
                local value = gold and row.goldDelta or row.expDelta
                if value and value ~= 0 and not (row.mode == "factor" and value == 1) then
                    local grp = row.group or "base"
                    local item = { source = row.source, value = value, mode = row.mode }
                    if grp == "account" then
                        accountItems[#accountItems + 1] = item
                    elseif grp == "pet" then
                        petItems[#petItems + 1] = item
                    elseif grp == "factor" then
                        factorItems[#factorItems + 1] = item
                    else
                        baseItems[#baseItems + 1] = item
                    end
                end
            end
            local pools = data.pools
            local basePool, accountPool, petPool, factorPool
            if pools then
                basePool = gold and pools.baseGold or pools.baseExp
                accountPool = gold and pools.accountGold or pools.accountExp
                petPool = gold and pools.petGold or pools.petExp
                factorPool = gold and pools.factorGold or pools.factorExp
            else
                basePool = data.base
                for _, it in ipairs(baseItems) do basePool = basePool + it.value end
                accountPool = 1
                for _, it in ipairs(accountItems) do
                    if it.mode ~= "inactive_percent" then accountPool = accountPool + it.value end
                end
                petPool = 1
                for _, it in ipairs(petItems) do
                    if it.mode ~= "inactive_percent" then petPool = petPool + it.value end
                end
                factorPool = 1
                for _, it in ipairs(factorItems) do factorPool = factorPool * it.value end
            end

            if #baseItems > 0 then
                lines[#lines + 1] = { "【基础乘区】", formatMul(basePool), isHeader = true, isBaseHeader = true }
                lines[#lines + 1] = { "  基础倍率", string.format("×%.2f", data.base), isBaseLine = true }
                for _, item in ipairs(baseItems) do
                    local display = string.format(math.abs(item.value) < 0.005 and "%+.4f" or "%+.2f", item.value)
                    lines[#lines + 1] = { "  " .. item.source, display }
                end
            else
                lines[#lines + 1] = { "【基础乘区】", formatMul(basePool), isHeader = true, isBaseHeader = true }
            end

            if #accountItems > 0 then
                lines[#lines + 1] = { "【账号乘区】", formatMul(accountPool), isHeader = true }
                for _, item in ipairs(accountItems) do
                    local display = item.mode == "inactive_percent" and formatInactivePct(item.value) or string.format("%+.2f%%", item.value * 100)
                    lines[#lines + 1] = { "  " .. item.source, display }
                end
            end

            if #petItems > 0 then
                lines[#lines + 1] = { "【单宠乘区】", formatMul(petPool), isHeader = true }
                for _, item in ipairs(petItems) do
                    local display = item.mode == "inactive_percent" and formatInactivePct(item.value) or string.format("%+.2f%%", item.value * 100)
                    lines[#lines + 1] = { "  " .. item.source, display }
                end
            end

            if #factorItems == 1 then
                lines[#lines + 1] = { "【" .. factorItems[1].source .. "】", formatMul(factorItems[1].value), isHeader = true }
            elseif #factorItems > 1 then
                lines[#lines + 1] = { "【独立乘区】", formatMul(factorPool), isHeader = true, isFactorHeader = true }
                for _, item in ipairs(factorItems) do
                    lines[#lines + 1] = { "  " .. item.source, formatMul(item.value) }
                end
            end
            note = (#lines > 5 and "上下滑动 · " or "") .. "各乘区相乘=总倍率，不含助力/暴击"
        end
    end
    if data and #lines > 28 then
        capLines(lines, 28)
    end
    widget(ui, "WorkRateGoldIcon"):SetVisibility(gold and visible or hidden)
    widget(ui, "WorkRateExpIcon"):SetVisibility(kind == "exp" and visible or hidden)
    if ui._charmSourceIcon then ui._charmSourceIcon:SetVisibility(charm and visible or hidden) end
    widget(ui, "WorkRateSourceTitle"):SetText(charm and "魅力来源" or (gold and "金币倍率来源" or "经验倍率来源"))
    widget(ui, "WorkRateSourcePet"):SetText(petName)
    widget(ui, "WorkRateSourceTotal"):SetText(total)
    widget(ui, "WorkRateSourceNote"):SetText(note)
    for i = 1, 28 do
        local line = lines[i]
        if line then
            widget(ui, "WorkRateName" .. i):SetText(line[1])
            widget(ui, "WorkRateValue" .. i):SetText(line[2])
        end
        widget(ui, "WorkRateRow" .. i):SetVisibility(line and visible or hidden)
    end
    widget(ui, "WorkRateSourcePanel"):SetVisibility(ESlateVisibility.Visible)
    local scroll = widget(ui, "WorkRateSourceScroll")
    if reset and scroll.SetScrollOffset then scroll:SetScrollOffset(0) end
    ugcprint("【WorkRateDetail+render】出口 self=" .. tostring(ui) .. " kind=" .. kind .. " total=" .. total .. " rows=" .. #lines)
end

--- 隔离控件错误，避免影响选宠、出战和道具。
local function refresh(ui, reset)
    local ok, err = pcall(render, ui, reset)
    if not ok then ugcprint("【WorkRateDetail+refresh】错误 self=" .. tostring(ui) .. " error=" .. tostring(err)) end
end

--- 仓库关闭、列表变空时解除服务端订阅，不影响下一次选宠。
function Detail.Release(ui)
    if current ~= ui then return end
    local token, pc = ui._rateToken, UGCGameSystem.GetLocalPlayerController()
    current, ui._rateToken, ui._rateActor, ui._rateData = nil, nil, nil, nil
    Detail.Hide(ui)
    if pc and token and not pc:HasAuthority() then
        local ok, err = pcall(UnrealNetwork.CallUnrealRPC, pc, pc, "KHDRPC_Call", "ServerRPC_EndWorkRateSource", token)
        if not ok then ugcprint("【WorkRateDetail+Release】错误 error=" .. tostring(err)) end
    end
end

--- 先清旧快照，再把新代次附在选宠请求上。
function Detail.Select(ui, actor)
    sequence = sequence % 16777215 + 1
    current, ui._rateActor, ui._rateToken, ui._rateData = ui, actor, sequence, nil
    ui._rateBuffKey, ui._rateRetry, ui._rateMisses = nil, false, 0
    refresh(ui, true)
    return sequence
end

--- 丢弃已关仓库、上一只宠物或上一轮选择的迟到消息。
function Detail.Receive(pc, actor, token, data)
    local ui = current
    if not ui or pc:HasAuthority() or pc ~= UGCGameSystem.GetLocalPlayerController()
        or not actor or actor ~= ui._rateActor or token ~= ui._rateToken then
        ugcprint("【WorkRateDetail+Receive】丢弃失效代次 token=" .. tostring(token))
        return
    end
    if type(data) ~= "table" or type(data.rows) ~= "table" or type(data.base) ~= "number"
        or type(data.goldTotal) ~= "number" or type(data.expTotal) ~= "number" then
        ugcprint("【WorkRateDetail+Receive】错误：倍率数据不完整")
        return
    end
    ui._rateData, ui._rateMisses = data, 0
    refresh(ui, false)
end

--- 仓库与明细只读同一原槽快照，避免道具界面切换操作对象造成串宠。
function Detail.Current(ui)
    if current ~= ui or not ui._rateData or not ui._selectedWarehouseIndex then return nil end
    local entry = ui:GetWarehouseEntry(ui._selectedWarehouseIndex)
    if entry and entry.PetActor == ui._rateActor then return ui._rateData end
end

--- 点击问号、增益变化或缺少快照时按代次请求，服务端仍会按来源去重。
function Detail.Request(ui, buffs)
    if current ~= ui or not ui._rateToken then return end
    if buffs then
        local key = table.concat({tostring(buffs.DoubleWorkActive), tostring(buffs.WorkIncomeActive),
            tostring(buffs.PerfectStateActive), tostring(buffs.PerfectCardActive), tostring(buffs.TrustCardActive),
            tostring(buffs.PrivilegeMonthlyDays), tostring(buffs.PrivilegeSeasonalDays)}, "|")
        local previous = ui._rateBuffKey
        ui._rateBuffKey = key
        if not ui._rateData then
            -- 首帧由选宠 RPC 负责。无返回时只补请求两次，问号仍可手动刷新。
            ui._rateMisses = (ui._rateMisses or 0) + 1
            if ui._rateMisses ~= 2 and ui._rateMisses ~= 5 then return end
        else
            if previous == key and not ui._rateRetry then return end
            ui._rateRetry = previous ~= key
        end
    end
    local pc = UGCGameSystem.GetLocalPlayerController()
    if pc and not pc:HasAuthority() then
        local ok, err = pcall(UnrealNetwork.CallUnrealRPC, pc, pc, "KHDRPC_Call", "ServerRPC_RefreshWorkRateSource", ui._rateToken)
        if not ok then ugcprint("【WorkRateDetail+Request】错误 self=" .. tostring(ui) .. " error=" .. tostring(err)) end
    end
end

--- 按钮事件只绑定一次，重开仓库使用新代次。
function Detail.Init(ui)
    local ok, err = pcall(function()
        Detail.Hide(ui)
        ui._rateButtons = ui._rateButtons or {}
        local actions = {GoldRateHelpButton="gold", ExpRateHelpButton="exp", WorkRateSourceCloseButton="close"}
        -- 新旧蓝图交替加载期间保留已有两个入口。
        ui._charmSourceIcon = ui:ResolveStarWidget("WorkRateCharmIcon")
        if ui._charmSourceIcon and ui:ResolveStarWidget("CharmHelpButton") then actions.CharmHelpButton = "charm" end
        for name, action in pairs(actions) do
            local btn, kind = widget(ui, name), action
            if ui._rateButtons[name] ~= btn then
                btn.OnClicked:Add(function()
                    ugcprint("【WorkRateDetail+Init】点击 self=" .. tostring(ui) .. " kind=" .. kind)
                    if kind == "close" then Detail.Hide(ui) return end
                    ui._rateKind = kind
                    Detail.Request(ui)
                    refresh(ui, true)
                end)
                ui._rateButtons[name] = btn
            end
        end
    end)
    if not ok then ugcprint("【WorkRateDetail+Init】错误 self=" .. tostring(ui) .. " error=" .. tostring(err)) end
end

return Detail
