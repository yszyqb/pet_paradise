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
        else
            total = string.format("×%.2f", gold and data.goldTotal or data.expTotal)
            lines[1] = { "基础倍率", string.format("×%.2f", data.base) }
        end
        local rows = charm and (data.charmRows or {}) or data.rows
        for _, row in ipairs(rows) do
            local value = charm and row.value or (gold and row.goldDelta or row.expDelta)
            if value and value ~= 0 and not (row.mode == "factor" and value == 1) then
                local display
                if row.mode == "percent" then
                    display = string.format("%+.2f%%", value * 100)
                elseif row.mode == "factor" then
                    display = string.format("×%.3f", value)
                elseif charm then
                    display = string.format(row.mode == "base" and "%.0f" or "%+.0f", value)
                else
                    display = string.format(math.abs(value) < 0.005 and "%+.4f" or "%+.2f", value)
                end
                lines[#lines + 1] = { row.source, display }
            end
        end
        note = (#lines > 5 and "上下滑动 · " or "") .. (charm and "固定魅力先相加，再应用百分比加成" or "不含助力、暴击和结算取整")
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
