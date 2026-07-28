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
    ugcprint("【WorkDistrictDisplayRegistry+ShowEntry】=== 开始[显示打工区3DUI] ===")
    ugcprint("【WorkDistrictDisplayRegistry+ShowEntry】数据: entry=" .. tostring(entry)
        .. ", Actor=" .. tostring(entry and entry.Actor)
        .. ", UIPath=" .. tostring(entry and entry.UIPath)
        .. ", InstanceIndex=" .. tostring(entry and entry.InstanceIndex)
        .. ", offsetZ=" .. tostring(entry and entry.Offset and entry.Offset.Z))

    if not entry or not IsValidActor(entry.Actor) or not entry.UIPath then
        ugcprint("【WorkDistrictDisplayRegistry+ShowEntry】分支: 跳过显示（entry/Actor/路径无效）")
        ugcprint("【WorkDistrictDisplayRegistry+ShowEntry】=== [显示打工区3DUI]完毕：跳过 ===")
        return
    end

    -- 已有 InstanceIndex 时先校验实例是否还在；失效则允许重建
    if entry.InstanceIndex ~= nil then
        local widgetStillValid = false
        local okGet, widgetOrErr = pcall(function()
            return UGCWidgetManagerSystem.GetObjectPositionUI(entry.Actor, entry.InstanceIndex)
        end)
        widgetStillValid = okGet and widgetOrErr ~= nil
        ugcprint("【WorkDistrictDisplayRegistry+ShowEntry】数据: 已有 InstanceIndex="
            .. tostring(entry.InstanceIndex)
            .. ", widgetStillValid=" .. tostring(widgetStillValid)
            .. ", okGet=" .. tostring(okGet))
        if widgetStillValid then
            ugcprint("【WorkDistrictDisplayRegistry+ShowEntry】分支: 实例仍有效，跳过重复 Add")
            ugcprint("【WorkDistrictDisplayRegistry+ShowEntry】=== [显示打工区3DUI]完毕：跳过 ===")
            return
        end
        ugcprint("【WorkDistrictDisplayRegistry+ShowEntry】分支: 旧实例失效，清理后重建")
        pcall(function()
            UGCWidgetManagerSystem.RemoveObjectPositionUI(entry.Actor, entry.InstanceIndex)
        end)
        entry.InstanceIndex = nil
    end

    -- 纯服务器无本地玩家时不创建 UI，避免双端各挂一份
    local localPC = UGCGameSystem.GetLocalPlayerController()
    if not localPC then
        ugcprint("【WorkDistrictDisplayRegistry+ShowEntry】分支: 无本地PlayerController，跳过 AddObjectPositionUI")
        ugcprint("【WorkDistrictDisplayRegistry+ShowEntry】=== [显示打工区3DUI]完毕：跳过 ===")
        return
    end

    local ok, err = pcall(function()
        local fullPath = UGCGameSystem.GetUGCResourcesFullPath(entry.UIPath)
        -- 常驻打工区 UI：OutViewHide=false，BeOcclusionHide=false，避免被遮挡/出屏直接干掉
        -- AddObjectPositionUI(Actor, Path, Offset, SizeAutoContent, OutViewHide, BeOcclusionHide, ShowSelf)
        local outViewHide = false
        local beOcclusionHide = false
        ugcprint("【WorkDistrictDisplayRegistry+ShowEntry】数据: fullPath=" .. tostring(fullPath)
            .. ", OutViewHide=" .. tostring(outViewHide)
            .. ", BeOcclusionHide=" .. tostring(beOcclusionHide)
            .. ", AlwaysVisible=" .. tostring(entry.AlwaysVisible)
            .. ", ActorHidden=" .. tostring(entry.Actor and entry.Actor.bHidden))
        entry.InstanceIndex = UGCWidgetManagerSystem.AddObjectPositionUI(
            entry.Actor,
            fullPath,
            entry.Offset or DEFAULT_OFFSET,
            true,
            outViewHide,
            beOcclusionHide,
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

    ugcprint("【WorkDistrictDisplayRegistry+ShowEntry】=== [显示打工区3DUI]完毕：成功 ===")
end

--- 隐藏单条注册项：调用 RemoveObjectPositionUI
--- @param entry table
local function HideEntry(entry)
    ugcprint("【WorkDistrictDisplayRegistry+HideEntry】=== 开始[隐藏打工区3DUI] ===")
    ugcprint("【WorkDistrictDisplayRegistry+HideEntry】数据: entry=" .. tostring(entry)
        .. ", Actor=" .. tostring(entry and entry.Actor)
        .. ", InstanceIndex=" .. tostring(entry and entry.InstanceIndex))

    if not entry or entry.InstanceIndex == nil or not IsValidActor(entry.Actor) then
        if entry then
            entry.InstanceIndex = nil
        end
        ugcprint("【WorkDistrictDisplayRegistry+HideEntry】分支: 无需移除或 Actor 无效")
        ugcprint("【WorkDistrictDisplayRegistry+HideEntry】=== [隐藏打工区3DUI]完毕：跳过 ===")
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

    ugcprint("【WorkDistrictDisplayRegistry+HideEntry】=== [隐藏打工区3DUI]完毕：成功 ===")
end

--- 注册打工区显示项
--- @param workId number|string
--- @param groupId number
--- @param actor AActor
--- @param uiPath string
--- @param offset table|nil
--- @param alwaysVisible boolean|nil 为 true 时注册后立即常驻显示，且不被 HideGroup 隐藏
function WorkDistrictDisplayRegistry.Register(workId, groupId, actor, uiPath, offset, alwaysVisible)
    ugcprint("【WorkDistrictDisplayRegistry+Register】=== 开始[注册显示项] ===")
    ugcprint("【WorkDistrictDisplayRegistry+Register】数据: workId=" .. tostring(workId)
        .. ", groupId=" .. tostring(groupId)
        .. ", actor=" .. tostring(actor)
        .. ", uiPath=" .. tostring(uiPath)
        .. ", alwaysVisible=" .. tostring(alwaysVisible)
        .. ", offsetZ=" .. tostring(offset and offset.Z))

    if not workId or not groupId or not actor or not uiPath then
        ugcprint("【WorkDistrictDisplayRegistry+Register】错误: 参数不完整")
        ugcprint("【WorkDistrictDisplayRegistry+Register】=== [注册显示项]完毕：失败 ===")
        return
    end

    local oldEntry = WorkDistrictDisplayRegistry.Entries[workId]
    if oldEntry and oldEntry.Actor ~= actor then
        ugcprint("【WorkDistrictDisplayRegistry+Register】分支: workId 已存在且 Actor 不同，先隐藏旧项")
        HideEntry(oldEntry)
    elseif oldEntry and oldEntry.Actor == actor and oldEntry.InstanceIndex ~= nil then
        ugcprint("【WorkDistrictDisplayRegistry+Register】分支: 同一 Actor 已有实例，复用 InstanceIndex="
            .. tostring(oldEntry.InstanceIndex))
    else
        ugcprint("【WorkDistrictDisplayRegistry+Register】分支: 无冲突旧项或同一 Actor 覆盖注册")
    end

    local entry = {
        GroupId = groupId,
        Actor = actor,
        UIPath = uiPath,
        Offset = offset or DEFAULT_OFFSET,
        AlwaysVisible = alwaysVisible == true,
        InstanceIndex = oldEntry and oldEntry.Actor == actor and oldEntry.InstanceIndex or nil
    }
    WorkDistrictDisplayRegistry.Entries[workId] = entry

    if entry.AlwaysVisible then
        ugcprint("【WorkDistrictDisplayRegistry+Register】分支: 常驻显示，立即 ShowEntry")
        WorkDistrictDisplayRegistry.VisibleGroups[groupId] = true
        ShowEntry(entry)
    elseif WorkDistrictDisplayRegistry.VisibleGroups[groupId] == true then
        ugcprint("【WorkDistrictDisplayRegistry+Register】分支: 分组已可见，立即 ShowEntry")
        ShowEntry(entry)
    else
        ugcprint("【WorkDistrictDisplayRegistry+Register】分支: 分组当前不可见，仅注册不显示")
    end

    ugcprint("【WorkDistrictDisplayRegistry+Register】=== [注册显示项]完毕：成功 ===")
end

--- 注销打工区显示项
--- @param workId number|string
--- @param actor AActor|nil
function WorkDistrictDisplayRegistry.Unregister(workId, actor)
    ugcprint("【WorkDistrictDisplayRegistry+Unregister】=== 开始[注销显示项] ===")
    ugcprint("【WorkDistrictDisplayRegistry+Unregister】数据: workId=" .. tostring(workId) .. ", actor=" .. tostring(actor))

    local entry = WorkDistrictDisplayRegistry.Entries[workId]
    if not entry or (actor and entry.Actor ~= actor) then
        ugcprint("【WorkDistrictDisplayRegistry+Unregister】分支: 未找到匹配项，跳过")
        ugcprint("【WorkDistrictDisplayRegistry+Unregister】=== [注销显示项]完毕：跳过 ===")
        return
    end

    HideEntry(entry)
    WorkDistrictDisplayRegistry.Entries[workId] = nil
    ugcprint("【WorkDistrictDisplayRegistry+Unregister】=== [注销显示项]完毕：成功 ===")
end

--- 显示指定分组的全部 3DUI
--- @param groupId number
function WorkDistrictDisplayRegistry.ShowGroup(groupId)
    ugcprint("【WorkDistrictDisplayRegistry+ShowGroup】=== 开始[显示分组] ===")
    ugcprint("【WorkDistrictDisplayRegistry+ShowGroup】数据: groupId=" .. tostring(groupId))

    if not groupId then
        ugcprint("【WorkDistrictDisplayRegistry+ShowGroup】错误: groupId 为空")
        ugcprint("【WorkDistrictDisplayRegistry+ShowGroup】=== [显示分组]完毕：失败 ===")
        return
    end

    WorkDistrictDisplayRegistry.VisibleGroups[groupId] = true
    local showCount = 0
    for workId, entry in pairs(WorkDistrictDisplayRegistry.Entries) do
        if entry.GroupId == groupId then
            ugcprint("【WorkDistrictDisplayRegistry+ShowGroup】分支: 显示 workId=" .. tostring(workId))
            ShowEntry(entry)
            showCount = showCount + 1
        end
    end

    ugcprint("【WorkDistrictDisplayRegistry+ShowGroup】数据: showCount=" .. tostring(showCount))
    ugcprint("【WorkDistrictDisplayRegistry+ShowGroup】=== [显示分组]完毕：成功 ===")
end

--- 隐藏指定分组的全部 3DUI（常驻项保留）
--- @param groupId number
function WorkDistrictDisplayRegistry.HideGroup(groupId)
    ugcprint("【WorkDistrictDisplayRegistry+HideGroup】=== 开始[隐藏分组] ===")
    ugcprint("【WorkDistrictDisplayRegistry+HideGroup】数据: groupId=" .. tostring(groupId))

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
                ugcprint("【WorkDistrictDisplayRegistry+HideGroup】分支: 常驻项跳过隐藏 workId=" .. tostring(workId))
                skipCount = skipCount + 1
            else
                ugcprint("【WorkDistrictDisplayRegistry+HideGroup】分支: 隐藏 workId=" .. tostring(workId))
                HideEntry(entry)
                hideCount = hideCount + 1
            end
        end
    end

    ugcprint("【WorkDistrictDisplayRegistry+HideGroup】数据: hideCount=" .. tostring(hideCount)
        .. ", skipCount=" .. tostring(skipCount))
    ugcprint("【WorkDistrictDisplayRegistry+HideGroup】=== [隐藏分组]完毕：成功 ===")
end

--- 显示全部已注册 3DUI
function WorkDistrictDisplayRegistry.ShowAll()
    ugcprint("【WorkDistrictDisplayRegistry+ShowAll】=== 开始[显示全部] ===")
    for workId, entry in pairs(WorkDistrictDisplayRegistry.Entries) do
        WorkDistrictDisplayRegistry.VisibleGroups[entry.GroupId] = true
        ugcprint("【WorkDistrictDisplayRegistry+ShowAll】分支: 显示 workId=" .. tostring(workId)
            .. ", groupId=" .. tostring(entry.GroupId))
        ShowEntry(entry)
    end
    ugcprint("【WorkDistrictDisplayRegistry+ShowAll】=== [显示全部]完毕：成功 ===")
end

--- 隐藏全部已注册 3DUI（常驻项保留）
function WorkDistrictDisplayRegistry.HideAll()
    ugcprint("【WorkDistrictDisplayRegistry+HideAll】=== 开始[隐藏全部] ===")
    for workId, entry in pairs(WorkDistrictDisplayRegistry.Entries) do
        if entry.AlwaysVisible == true then
            ugcprint("【WorkDistrictDisplayRegistry+HideAll】分支: 常驻项跳过隐藏 workId=" .. tostring(workId)
                .. ", groupId=" .. tostring(entry.GroupId))
        else
            WorkDistrictDisplayRegistry.VisibleGroups[entry.GroupId] = false
            ugcprint("【WorkDistrictDisplayRegistry+HideAll】分支: 隐藏 workId=" .. tostring(workId)
                .. ", groupId=" .. tostring(entry.GroupId))
            HideEntry(entry)
        end
    end
    ugcprint("【WorkDistrictDisplayRegistry+HideAll】=== [隐藏全部]完毕：成功 ===")
end

return WorkDistrictDisplayRegistry
