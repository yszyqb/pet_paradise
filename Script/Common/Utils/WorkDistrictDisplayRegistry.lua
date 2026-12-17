--- 打工区 3DUI 显示注册表：按 group 控制显示/隐藏，真正挂载目标为 WorkingArea Actor
local WorkDistrictDisplayRegistry = {
    Entries = {},
    VisibleGroups = {}
}

local DEFAULT_OFFSET = { X = 0, Y = 0, Z = 0 }

--- 校验 Actor 是否有效
--- @param actor AActor|nil
--- @return boolean
local function IsValidActor(actor)
    if not actor then
        return false
    end

    if UE and UE.IsValid then
        local ok, valid = pcall(function()
            return UE.IsValid(actor)
        end)
        if ok then
            return valid == true
        end
    end

    return true
end

--- 显示单条注册项：调用 AddObjectPositionUI 挂载 3DUI
--- @param entry table
local function ShowEntry(entry)
    --[[ output log disabled ]]
    --[[ output log disabled ]]





    if not entry or not IsValidActor(entry.Actor) or not entry.UIPath then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return
    end

    -- 已有 InstanceIndex 时先校验实例是否还在；失效则允许重建
    if entry.InstanceIndex ~= nil then
        local widgetStillValid = false
        local okGet, widgetOrErr = pcall(function()
            return UGCWidgetManagerSystem.GetObjectPositionUI(entry.Actor, entry.InstanceIndex)
        end)
        widgetStillValid = okGet and widgetOrErr ~= nil
        --[[ output log disabled ]]



        if widgetStillValid then
            --[[ output log disabled ]]
            --[[ output log disabled ]]
            return
        end
        --[[ output log disabled ]]
        pcall(function()
            UGCWidgetManagerSystem.RemoveObjectPositionUI(entry.Actor, entry.InstanceIndex)
        end)
        entry.InstanceIndex = nil
    end

    -- 纯服务器无本地玩家时不创建 UI，避免双端各挂一份
    local localPC = UGCGameSystem.GetLocalPlayerController()
    if not localPC then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return
    end

    local ok, err = pcall(function()
        local fullPath = UGCGameSystem.GetUGCResourcesFullPath(entry.UIPath)
        -- 二级矿区的大型岩体会遮住中心挂点，仍保留出屏剔除。
        local isWorkPlate = entry.UIPath == "Asset/Blueprint/Prefabs/UI/districtDisplay/Work.Work_C"
        local cfg = isWorkPlate and require("Script.Common.Utils.WorkAreaConfig").Get(entry.WorkAreaId)
        local hideOccluded = isWorkPlate and not (cfg and cfg.PlateOffsetZ)
        entry.InstanceIndex = UGCWidgetManagerSystem.AddObjectPositionUI(
            entry.Actor,
            fullPath,
            entry.Offset or DEFAULT_OFFSET,
            true,
            isWorkPlate, -- OutViewHide
            hideOccluded, -- BeOcclusionHide
            true
        )
        ugcprint("【WorkDistrictDisplayRegistry+ShowEntry】分支: AddObjectPositionUI 完成 InstanceIndex="
            .. tostring(entry.InstanceIndex))
    end)

    if not ok then
        ugcprint("【WorkDistrictDisplayRegistry+ShowEntry】错误: " .. tostring(err))
        entry.InstanceIndex = nil
        ugcprint("【WorkDistrictDisplayRegistry+ShowEntry】=== [显示打工区3DUI]完毕：失败 ===")
        return
    end

    --[[ output log disabled ]]
end

--- 隐藏单条注册项：调用 RemoveObjectPositionUI
--- @param entry table
local function HideEntry(entry)
    --[[ output log disabled ]]
    --[[ output log disabled ]]



    if not entry or entry.InstanceIndex == nil or not IsValidActor(entry.Actor) then
        if entry then
            entry.InstanceIndex = nil
        end
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return
    end

    local ok, err = pcall(function()
        UGCWidgetManagerSystem.RemoveObjectPositionUI(entry.Actor, entry.InstanceIndex)
    end)
    entry.InstanceIndex = nil

    if not ok then
        ugcprint("【WorkDistrictDisplayRegistry+HideEntry】错误: " .. tostring(err))
        ugcprint("【WorkDistrictDisplayRegistry+HideEntry】=== [隐藏打工区3DUI]完毕：失败 ===")
        return
    end

    --[[ output log disabled ]]
end

--- 注册打工区显示项
--- @param workId number|string
--- @param groupId number
--- @param actor AActor
--- @param uiPath string
--- @param offset table|nil
--- @param alwaysVisible boolean|nil 为 true 时注册后立即常驻显示，且不被 HideGroup 隐藏
function WorkDistrictDisplayRegistry.Register(workId, groupId, actor, uiPath, offset, alwaysVisible)
    --[[ output log disabled ]]
    --[[ output log disabled ]]






    if not workId or not groupId or not actor or not uiPath then
        ugcprint("【WorkDistrictDisplayRegistry+Register】错误: 参数不完整")
        ugcprint("【WorkDistrictDisplayRegistry+Register】=== [注册显示项]完毕：失败 ===")
        return
    end

    local oldEntry = WorkDistrictDisplayRegistry.Entries[workId]
    if oldEntry and oldEntry.Actor ~= actor then
        --[[ output log disabled ]]
        HideEntry(oldEntry)
    elseif oldEntry and oldEntry.Actor == actor and oldEntry.InstanceIndex ~= nil then
        --[[ output log disabled ]]

    else
        --[[ output log disabled ]]
    end

    local entry = {
        WorkAreaId = tostring(workId):match("^WorkArea_(.+)$"),
        GroupId = groupId,
        Actor = actor,
        UIPath = uiPath,
        Offset = offset or DEFAULT_OFFSET,
        AlwaysVisible = alwaysVisible == true,
        InstanceIndex = oldEntry and oldEntry.Actor == actor and oldEntry.InstanceIndex or nil
    }
    WorkDistrictDisplayRegistry.Entries[workId] = entry

    if entry.AlwaysVisible then
        --[[ output log disabled ]]
        WorkDistrictDisplayRegistry.VisibleGroups[groupId] = true
        ShowEntry(entry)
    elseif WorkDistrictDisplayRegistry.VisibleGroups[groupId] == true then
        --[[ output log disabled ]]
        ShowEntry(entry)
    else
        --[[ output log disabled ]]
    end

    --[[ output log disabled ]]
end

--- 注销打工区显示项
--- @param workId number|string
--- @param actor AActor|nil
function WorkDistrictDisplayRegistry.Unregister(workId, actor)
    --[[ output log disabled ]]
    --[[ output log disabled ]]

    local entry = WorkDistrictDisplayRegistry.Entries[workId]
    if not entry or (actor and entry.Actor ~= actor) then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return
    end

    HideEntry(entry)
    WorkDistrictDisplayRegistry.Entries[workId] = nil
    --[[ output log disabled ]]
end

--- 显示指定分组的全部 3DUI
--- @param groupId number
function WorkDistrictDisplayRegistry.ShowGroup(groupId)
    --[[ output log disabled ]]
    --[[ output log disabled ]]

    if not groupId then
        ugcprint("【WorkDistrictDisplayRegistry+ShowGroup】错误: groupId 为空")
        ugcprint("【WorkDistrictDisplayRegistry+ShowGroup】=== [显示分组]完毕：失败 ===")
        return
    end

    WorkDistrictDisplayRegistry.VisibleGroups[groupId] = true
    local showCount = 0
    for workId, entry in pairs(WorkDistrictDisplayRegistry.Entries) do
        if entry.GroupId == groupId then
            --[[ output log disabled ]]
            ShowEntry(entry)
            showCount = showCount + 1
        end
    end

    --[[ output log disabled ]]
    --[[ output log disabled ]]
end

--- 隐藏指定分组的全部 3DUI（常驻项保留）
--- @param groupId number
function WorkDistrictDisplayRegistry.HideGroup(groupId)
    --[[ output log disabled ]]
    --[[ output log disabled ]]

    if not groupId then
        ugcprint("【WorkDistrictDisplayRegistry+HideGroup】错误: groupId 为空")
        ugcprint("【WorkDistrictDisplayRegistry+HideGroup】=== [隐藏分组]完毕：失败 ===")
        return
    end

    WorkDistrictDisplayRegistry.VisibleGroups[groupId] = false
    local hideCount = 0
    local skipCount = 0
    for workId, entry in pairs(WorkDistrictDisplayRegistry.Entries) do
        if entry.GroupId == groupId then
            if entry.AlwaysVisible == true then
                --[[ output log disabled ]]
                skipCount = skipCount + 1
            else
                --[[ output log disabled ]]
                HideEntry(entry)
                hideCount = hideCount + 1
            end
        end
    end

    --[[ output log disabled ]]

    --[[ output log disabled ]]
end

--- 显示全部已注册 3DUI
function WorkDistrictDisplayRegistry.ShowAll()
    --[[ output log disabled ]]
    for workId, entry in pairs(WorkDistrictDisplayRegistry.Entries) do
        WorkDistrictDisplayRegistry.VisibleGroups[entry.GroupId] = true
        --[[ output log disabled ]]

        ShowEntry(entry)
    end
    --[[ output log disabled ]]
end

--- 隐藏全部已注册 3DUI（常驻项保留）
function WorkDistrictDisplayRegistry.HideAll()
    --[[ output log disabled ]]
    for workId, entry in pairs(WorkDistrictDisplayRegistry.Entries) do
        if entry.AlwaysVisible == true then
            --[[ output log disabled ]]

        else
            WorkDistrictDisplayRegistry.VisibleGroups[entry.GroupId] = false
            --[[ output log disabled ]]

            HideEntry(entry)
        end
    end
    --[[ output log disabled ]]
end

return WorkDistrictDisplayRegistry
