--- WorkingArea 3DUI 挂载工具：将统一 Work 3DUI 注册到 WorkDistrictDisplayRegistry
local WorkDistrictDisplayRegistry = require("Script.Common.Utils.WorkDistrictDisplayRegistry")

local WorkingAreaDisplayMount = {}

--- 统一打工区 3DUI 资源路径（挂载到所有 WorkingArea）
local DEFAULT_UI_PATH = "Asset/Blueprint/Prefabs/UI/districtDisplay/Work.Work_C"
--- 默认头顶偏移（常驻显示高度）
local DEFAULT_OFFSET = { X = 0, Y = 0, Z = 1000 }
--- 打工区 UI 是否常驻显示（不受 WorkTrigger 隐藏）
local ALWAYS_VISIBLE = true
--- 注册表命名空间前缀，避免与宠物等其它系统共用数字 workId 冲突
local ENTRY_KEY_PREFIX = "WorkArea_"

--- 生成注册表唯一 key
--- @param workId number|string
--- @return string
local function MakeEntryKey(workId)
    return ENTRY_KEY_PREFIX .. tostring(workId)
end

--- 按 workId 推断显示分组：2-8 与 1 属 group1，9-12 属 group2
--- @param workId number|string 打工区编号
--- @return number groupId
local function ResolveDefaultGroupId(workId)
    local numericId = tonumber(workId) or 0
    if numericId >= 9 then
        return 2
    end
    return 1
end

--- 是否应在本端挂载 3DUI：仅本地客户端/主机可见端挂载，避免双端各挂一份
--- @param actor AActor
--- @return boolean
local function ShouldMountOnThisSide(actor)
    if not actor then
        return false
    end

    -- 纯服务器无本地玩家，不挂载
    local localPC = UGCGameSystem.GetLocalPlayerController()
    if not localPC then
        ugcprint("【WorkingAreaDisplayMount+ShouldMountOnThisSide】分支: 无本地PlayerController，跳过挂载")
        return false
    end

    return true
end

--- 注册打工区 3DUI（BeginPlay 调用）
--- @param actor AActor 打工区 Actor
--- @param workId number|string 打工区唯一 ID
--- @param groupId number|nil 显示分组（不传则按 workId 推断）
--- @param uiPath string|nil 可选自定义 UI 路径
--- @param offset table|nil 可选偏移
--- @param forceRemount boolean|nil 为 true 时先卸载再强制重挂（专治个别打工区挂载失败）
function WorkingAreaDisplayMount.Register(actor, workId, groupId, uiPath, offset, forceRemount)
    ugcprint("【WorkingAreaDisplayMount+Register】=== 开始[注册打工区3DUI] ===")
    ugcprint("【WorkingAreaDisplayMount+Register】数据: actor=" .. tostring(actor)
        .. ", workId=" .. tostring(workId)
        .. ", groupId=" .. tostring(groupId)
        .. ", uiPath=" .. tostring(uiPath)
        .. ", forceRemount=" .. tostring(forceRemount)
        .. ", HasAuthority=" .. tostring(actor and actor.HasAuthority and actor:HasAuthority()))

    if not actor or workId == nil then
        ugcprint("【WorkingAreaDisplayMount+Register】错误: actor 或 workId 为空")
        ugcprint("【WorkingAreaDisplayMount+Register】=== [注册打工区3DUI]完毕：失败 ===")
        return false
    end

    if not ShouldMountOnThisSide(actor) then
        ugcprint("【WorkingAreaDisplayMount+Register】分支: 当前端不挂载，跳过")
        ugcprint("【WorkingAreaDisplayMount+Register】=== [注册打工区3DUI]完毕：跳过 ===")
        return false
    end

    local entryKey = MakeEntryKey(workId)

    -- 强制重挂：先清旧实例，避免 InstanceIndex 残留导致 ShowEntry 直接跳过
    if forceRemount == true then
        ugcprint("【WorkingAreaDisplayMount+Register】分支: forceRemount，先 Unregister 旧项 entryKey="
            .. tostring(entryKey))
        pcall(function()
            WorkDistrictDisplayRegistry.Unregister(entryKey, actor)
        end)
        actor.WorkDistrictUIMounted = false
        actor.WorkDistrictUIEntryKey = nil
        actor.WorkDistrictUIInstanceIndex = nil
    end

    -- 同一 Actor 防重复挂载（BeginPlay 重复触发/热更重入）
    if forceRemount ~= true and actor.WorkDistrictUIMounted == true and actor.WorkDistrictUIEntryKey then
        -- 校验实例是否仍有效；失效则强制重挂
        local stillValid = false
        local oldIndex = actor.WorkDistrictUIInstanceIndex
        if oldIndex ~= nil then
            local okGet, widget = pcall(function()
                return UGCWidgetManagerSystem.GetObjectPositionUI(actor, oldIndex)
            end)
            stillValid = okGet and widget ~= nil
            ugcprint("【WorkingAreaDisplayMount+Register】数据: 旧实例校验 oldIndex="
                .. tostring(oldIndex) .. ", stillValid=" .. tostring(stillValid))
        end
        if stillValid then
            ugcprint("【WorkingAreaDisplayMount+Register】分支: Actor 已挂载且实例有效，跳过 entryKey="
                .. tostring(actor.WorkDistrictUIEntryKey))
            ugcprint("【WorkingAreaDisplayMount+Register】=== [注册打工区3DUI]完毕：跳过重复 ===")
            return true
        end
        ugcprint("【WorkingAreaDisplayMount+Register】分支: 标记已挂载但实例无效，改为重挂")
        pcall(function()
            WorkDistrictDisplayRegistry.Unregister(entryKey, actor)
        end)
        actor.WorkDistrictUIMounted = false
        actor.WorkDistrictUIEntryKey = nil
        actor.WorkDistrictUIInstanceIndex = nil
    end

    local resolvedGroupId = groupId or ResolveDefaultGroupId(workId)
    local resolvedUiPath = uiPath or DEFAULT_UI_PATH
    local resolvedOffset = offset or DEFAULT_OFFSET

    -- 打印 Actor 世界坐标，方便确认 10 号是否在可见区域
    local locX, locY, locZ = 0, 0, 0
    pcall(function()
        local loc = actor:K2_GetActorLocation()
        if loc then
            locX, locY, locZ = loc.X or 0, loc.Y or 0, loc.Z or 0
        end
    end)

    ugcprint("【WorkingAreaDisplayMount+Register】数据: entryKey=" .. tostring(entryKey)
        .. ", resolvedOffset.Z=" .. tostring(resolvedOffset.Z)
        .. ", alwaysVisible=" .. tostring(ALWAYS_VISIBLE)
        .. ", actorLoc=(" .. tostring(locX) .. "," .. tostring(locY) .. "," .. tostring(locZ) .. ")")

    local ok, err = pcall(function()
        WorkDistrictDisplayRegistry.Register(
            entryKey,
            resolvedGroupId,
            actor,
            resolvedUiPath,
            resolvedOffset,
            ALWAYS_VISIBLE
        )
    end)

    if ok then
        actor.WorkDistrictUIMounted = true
        actor.WorkDistrictUIEntryKey = entryKey
        -- 回读 InstanceIndex 便于后续校验
        local entry = WorkDistrictDisplayRegistry.Entries[entryKey]
        actor.WorkDistrictUIInstanceIndex = entry and entry.InstanceIndex or nil
        ugcprint("【WorkingAreaDisplayMount+Register】分支: 注册成功 entryKey=" .. tostring(entryKey)
            .. ", groupId=" .. tostring(resolvedGroupId)
            .. ", uiPath=" .. tostring(resolvedUiPath)
            .. ", offsetZ=" .. tostring(resolvedOffset.Z)
            .. ", InstanceIndex=" .. tostring(actor.WorkDistrictUIInstanceIndex)
            .. ", alwaysVisible=" .. tostring(ALWAYS_VISIBLE))
        ugcprint("【WorkingAreaDisplayMount+Register】=== [注册打工区3DUI]完毕：成功 ===")
        return true
    end

    ugcprint("【WorkingAreaDisplayMount+Register】错误: " .. tostring(err))
    ugcprint("【WorkingAreaDisplayMount+Register】=== [注册打工区3DUI]完毕：失败 ===")
    return false
end

--- 卸载打工区 3DUI（EndPlay 调用）
--- @param actor AActor 打工区 Actor
--- @param workId number|string 打工区唯一 ID
function WorkingAreaDisplayMount.Unregister(actor, workId)
    ugcprint("【WorkingAreaDisplayMount+Unregister】=== 开始[卸载打工区3DUI] ===")
    ugcprint("【WorkingAreaDisplayMount+Unregister】数据: actor=" .. tostring(actor) .. ", workId=" .. tostring(workId))

    if workId == nil then
        ugcprint("【WorkingAreaDisplayMount+Unregister】错误: workId 为空")
        ugcprint("【WorkingAreaDisplayMount+Unregister】=== [卸载打工区3DUI]完毕：失败 ===")
        return false
    end

    local entryKey = (actor and actor.WorkDistrictUIEntryKey) or MakeEntryKey(workId)
    local ok, err = pcall(function()
        WorkDistrictDisplayRegistry.Unregister(entryKey, actor)
    end)

    if actor then
        actor.WorkDistrictUIMounted = false
        actor.WorkDistrictUIEntryKey = nil
    end

    if ok then
        ugcprint("【WorkingAreaDisplayMount+Unregister】分支: 卸载成功 entryKey=" .. tostring(entryKey))
        ugcprint("【WorkingAreaDisplayMount+Unregister】=== [卸载打工区3DUI]完毕：成功 ===")
        return true
    end

    ugcprint("【WorkingAreaDisplayMount+Unregister】错误: " .. tostring(err))
    ugcprint("【WorkingAreaDisplayMount+Unregister】=== [卸载打工区3DUI]完毕：失败 ===")
    return false
end

return WorkingAreaDisplayMount
