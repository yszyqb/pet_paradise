-- 仓库列表仅维护显示顺序。存档、道具、星魂与 RPC 始终使用原仓库槽号。
local WarehouseView = {}
local Config = require("Script.Common.PetMasterConfig") -- 品质顺序与槽数真源

--- 仅在控件状态改变时切换装饰图，永不遮挡下方按钮。
local function ShowImage(ui, name, visible)
    local states = ui._warehouseImageStates -- 最近一次成功提交的状态
    if states[name] == visible then return end
    local image = ui:ResolveStarWidget(name)
    if image then
        local ok, err = pcall(function()
            image:SetVisibility(visible and ESlateVisibility.HitTestInvisible or ESlateVisibility.Collapsed)
        end)
        if not ok then
            ugcprint("【WarehouseView+ShowImage】错误 self=" .. tostring(ui) .. " name=" .. name .. " error=" .. tostring(err))
            return
        end
    end
    states[name] = visible
end

-- 复用 T_Warehouse_PetSlot 原有绿框、棕框的染色值，独立于宠物品质。
local FRAME_SELECTED = { R = 0.180, G = 0.800, B = 0.443, A = 1.0 }
local FRAME_NORMAL = { R = 0.608, G = 0.349, B = 0.714, A = 1.0 }
local FRAME_EMPTY = { R = 0.957, G = 1.0, B = 0.99, A = 1.0 } -- 空位恢复原始底色

--- 同步选中、心爱和排序指示。空槽保留原图。
function WarehouseView.Render(ui)
    if not ui._warehouseImageStates then return end
    local rows = ui._warehouseRows or {}
    local active = ui._selectedWarehouseIndex -- 原槽号
    local selected = nil
    for index = 1, Config.WAREHOUSE_SLOT_COUNT do
        local row = rows[index]
        local marked = row ~= nil and row.slot == active
        if marked then selected = row end
        -- 原槽决定选中身份，显示位决定要更新的按钮；同一状态不重复刷色。
        local state = marked and "green" or (row and "brown" or "empty")
        local states = ui._warehouseImageStates
        if states[index] ~= state then
            local button = ui["Button_" .. tostring(index)]
            local color = marked and FRAME_SELECTED or (row and FRAME_NORMAL or FRAME_EMPTY)
            local ok, err = pcall(function() button:SetBackgroundColor(color) end)
            if ok then
                states[index] = state
                if marked then
                    ugcprint("【WarehouseView+Render】绿框 self=" .. tostring(ui) .. " 显示位=" .. index .. " 原槽=" .. active)
                end
            else
                ugcprint("【WarehouseView+Render】框色更新失败 self=" .. tostring(ui) .. " 显示位=" .. index .. " error=" .. tostring(err))
            end
        end
        ShowImage(ui, "WarehouseLove_" .. index, row ~= nil and row.favorite)
    end
    ShowImage(ui, "WarehouseFavoriteOn", selected ~= nil and selected.favorite)
    ShowImage(ui, "WarehouseFavoriteOff", selected ~= nil and not selected.favorite)
    ShowImage(ui, "WarehouseLevelOn", ui._warehouseSortMode == "level")
    ShowImage(ui, "WarehouseTierOn", ui._warehouseSortMode == "tier")
end

--- 按心爱、主排序字段、次排序字段、原槽号稳定重排，不修改 WarehouseData。
function WarehouseView.Build(ui, data, count, resolve)
    local rows = {} -- 按显示位存储快照，不缓存 UStruct 引用
    local reverse = {} -- 原槽到显示位的反向索引
    local mode = ui._warehouseSortMode
    local other = mode == "tier" and "level" or "tier"
    for slot = 1, math.min(count, Config.WAREHOUSE_SLOT_COUNT) do
        local entry = data[slot]
        if entry then
            local info = resolve(entry, slot) or {}
            rows[#rows + 1] = {
                slot = slot, actor = entry.PetActor, info = info,
                favorite = info.IsFavorite == true, level = tonumber(info.Level) or 1,
                tier = tonumber(Config.GetTierConfig(info.TierId).Order) or 0,
            }
        end
    end
    if mode then
        table.sort(rows, function(a, b)
            if a.favorite ~= b.favorite then return a.favorite end
            if a[mode] ~= b[mode] then return a[mode] > b[mode] end
            if a[other] ~= b[other] then return a[other] > b[other] end
            return a.slot < b.slot
        end)
    end
    for index, row in ipairs(rows) do reverse[row.slot] = index end
    ui._warehouseRows = rows
    ui._warehouseDisplayBySlot = reverse
    return rows
end

--- 按实例追踪选中项。原宠物移除后回落到当前显示的首只。
function WarehouseView.Selection(ui)
    local rows = ui._warehouseRows
    local previous = ui._warehouseSelectedSignature
    if previous and previous.PetActor then
        for _, row in ipairs(rows) do
            if row.actor == previous.PetActor then return row.slot end
        end
    elseif ui._selectedWarehouseIndex and ui._warehouseDisplayBySlot[ui._selectedWarehouseIndex] then
        return ui._selectedWarehouseIndex
    end
    return rows[1] and rows[1].slot
end

--- 每次点击以当前显示快照确定业务目标，数据变化时先刷新，不向新占位宠物发请求。
function WarehouseView.Click(ui, action, index)
    local ok, err = pcall(function()
        local pc = UGCGameSystem.GetLocalPlayerController()
        local authority = pc and pc:HasAuthority()
        ugcprint("【WarehouseView+Click】入口 self=" .. tostring(ui) .. " HasAuthority=" .. tostring(authority)
            .. " action=" .. action .. " index=" .. tostring(index))
        if not pc or authority then
            ugcprint("【WarehouseView+Click】错误 控制器无效或非客户端，退出")
            return
        end
        if action == "level" or action == "tier" then
            ui._warehouseSortMode = action
            ui:RefreshWarehouseGrid(false)
            ugcprint("【WarehouseView+Click】出口 排序=" .. action .. " 原槽=" .. tostring(ui._selectedWarehouseIndex))
            return
        end
        local display = index or ui._warehouseDisplayBySlot[ui._selectedWarehouseIndex]
        local row = ui._warehouseRows[display]
        if not row then
            ugcprint("【WarehouseView+Click】分支 空槽，退出")
            return
        end
        local entry = ui:GetWarehouseEntry(row.slot)
        if not entry or entry.PetActor ~= row.actor then
            ui:RefreshWarehouseGrid(false)
            ugcprint("【WarehouseView+Click】分支 槽位已变化，取消点击并刷新")
            return
        end
        if action == "select" then
            ui:OnItemSelected(row.slot)
        elseif action == "favorite" then
            if not row.actor or not UGCObjectUtility.IsObjectValid(row.actor) then
                ugcprint("【WarehouseView+Click】分支 宠物实例未就绪，退出")
                return
            end
            -- 仅提交期望值。服务端同步后统一刷新角标与顺序。
            UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_SetWarehouseFavorite",
                row.slot, not row.favorite, row.actor)
        end
        ugcprint("【WarehouseView+Click】出口 action=" .. action .. " 原槽=" .. row.slot .. " 原心爱=" .. tostring(row.favorite))
    end)
    if not ok then
        ugcprint("【WarehouseView+Click】错误 self=" .. tostring(ui) .. " action=" .. action .. " error=" .. tostring(err))
    end
end

--- 兼容未升级的仓库蓝图，缺少新增按钮时仍以原槽序展示。
function WarehouseView.Init(ui)
    ui._warehouseImageStates = {}
    ui._warehouseSortMode = nil
    local ok, err = pcall(function()
        local buttons = {
            level = ui:ResolveStarWidget("WarehouseSortLevel"),
            tier = ui:ResolveStarWidget("WarehouseSortTier"),
            favorite = ui:ResolveStarWidget("WarehouseFavorite"),
        }
        if not buttons.level or not buttons.tier or not buttons.favorite then
            ugcprint("【WarehouseView+Init】分支 缺少新增控件，保留原序 self=" .. tostring(ui))
            return
        end
        ui._warehouseBoundActions = ui._warehouseBoundActions or {}
        for action, button in pairs(buttons) do
            local key = action -- 独立捕获本次动作
            if ui._warehouseBoundActions[key] ~= button then
                button.OnClicked:Add(function() WarehouseView.Click(ui, key) end)
                ui._warehouseBoundActions[key] = button
            end
        end
        ui._warehouseSortMode = "level"
        ugcprint("【WarehouseView+Init】出口 self=" .. tostring(ui) .. " 心爱优先，等级降序")
    end)
    if not ok then ugcprint("【WarehouseView+Init】错误 self=" .. tostring(ui) .. " error=" .. tostring(err)) end
end

return WarehouseView
