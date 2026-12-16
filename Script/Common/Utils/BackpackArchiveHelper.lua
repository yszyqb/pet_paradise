-- BackpackArchiveHelper.lua - 【项3】卡片类道具跨局持久化兜底（V2 背包 → 玩家存档）
-- 目标：退出/最终存档时把需要保留的卡类道具数量快照写入存档 PlayerBackpack 字段；
--       登录读档时按"存档数量 - 当前数量"补发缺失部分，保证跨局不丢。
-- 恢复采用"差量补发"：以当前背包为准只补缺失部分，重复调用不会叠加发放。
--
-- 【2026-09-17 范围收窄，重要】
-- 用户确认：跨局丢失的只有完美打工卡/经验卡/打工翻倍卡/扫荡卡这四类，其他物品正常。
-- 官方根因已定位：物品 Handle 蓝图 CDO 上的 **ShouldPersist** 为 false 的物品跨局不持久化，
--   实测 UGCBattleItem 里 ShouldPersist=false 的 38 行里正好包含上述卡（以及全部枪械/金币等
--   本就不该跨局保留的东西）。因此这里只做卡类白名单兜底，**不再整包快照**：
--   若把整包都写进存档，重进后会把武器、金币、改名卡等"官方刻意不持久化"的物品补回来。
-- 兜底与官方机制不冲突：官方恢复到位时差量为 0，本模块不会多发。
-- 【2026-09-17 实测修正，重要】
-- 原实现用 UGCBackpackSystemV2.GetAllItemDefineIDsV2(owner) 枚举全部物品实例再筛白名单，
-- 但该接口在 Lua 侧返回值**不是 table**（DS TagLog 实测：
--   【BackpackArchiveHelper+SnapshotBackpack】错误: 获取物品实例列表失败, Error=userdata: 0x7f62471080a8），
-- 导致 SnapshotBackpack 恒返回 nil → 存档 PlayerBackpack 从未写入 → 登录恒走
--   【BackpackArchiveHelper+RestoreBackpackFromArchive】分支: 存档无背包快照，跳过恢复
-- → 四类卡跨局 100% 丢失（兜底代码写了但从未生效）。
-- 修正：allowlist 模式改为**按白名单固定 ID 直查** GetItemCountV2（该接口在
--   CF_KHDRPC.ServerReceiveUseItem / BackpackCapacityHelper 中长期稳定可用），
--   不再依赖枚举接口。官方 API 文档中 GetAllItemDefineIDsV2 的 Return 类型未标注，
--   详见 raw\docs\api\class\和平全局接口\物品与背包\UGCBackpackSystemV2.md。
-- 官方依据：raw\docs\api\class\和平全局接口\物品与背包\UGCBackpackSystemV2.md
--   GetItemCountV2(Player, ItemID) 物品数量（服务器&客户端）；
--   CheckInitPersistCompleted(Player) 检查初始化持久化完成（服务器&客户端）。
local BackpackArchiveHelper = {}

local BackpackCapacityHelper = require("Script.Common.Utils.BackpackCapacityHelper") -- 容量守卫与客户端提示

BackpackArchiveHelper.ARCHIVE_KEY = "PlayerBackpack" -- 存档中背包快照字段名（[itemID]=count）
local RESTORE_RETRY_DELAY_SECONDS = 1 -- 背包未完成初始化持久化时的重试间隔秒数
local RESTORE_RETRY_MAX_COUNT = 5 -- 单轮恢复最大重试次数
local RESTORE_STATE_PENDING = "Pending" -- 已进入恢复流程，仍在等待背包初始化持久化
local RESTORE_STATE_READY = "Ready" -- 本轮恢复已完成（含存档无快照、无需恢复）
local RESTORE_STATE_FAILED = "Failed" -- 本轮恢复失败或等待超时
local RESTORE_STATE_INVALID = "Invalid" -- 输入或端侧无效，未进入恢复流程

--- 记录本轮登录的背包跨局恢复状态（供补偿等下游业务判断背包是否真的可用）。
--- @param Controller userdata 玩家控制器
--- @param state string Pending/Ready/Failed/Invalid
local function SetRestoreState(Controller, state)
    if not Controller then
        return
    end
    pcall(function()
        Controller._BackpackRestoreState = state
    end)
end

--- 读取本轮登录的背包跨局恢复状态。
--- 注意：Controller._PlayerArchiveLoaded 只表示整档读档完成，不代表背包已恢复；
--- 需要背包实际可用的业务必须使用本函数，不得用 _PlayerArchiveLoaded 代替。
--- @param Controller userdata 玩家控制器
--- @return string state Pending/Ready/Failed/Invalid
function BackpackArchiveHelper.GetRestoreState(Controller)
    if not Controller then
        return RESTORE_STATE_INVALID
    end
    local ok, state = pcall(function()
        return Controller._BackpackRestoreState
    end)
    if not ok or type(state) ~= "string" then
        return RESTORE_STATE_INVALID
    end
    return state
end

-- 持久化范围开关：allowlist=只快照下方白名单；all=整包快照（不推荐，会把武器/金币补回来）；off=关闭兜底
BackpackArchiveHelper.PersistMode = "allowlist"
-- 跨局需要保留的卡片道具白名单（依据 UGCBattleItem 行号与用户实测反馈）
BackpackArchiveHelper.PersistItemIDs = {
    [8310013] = true, -- 完美打工卡
    [8310012] = true, -- 打工翻倍卡（官方 ShouldPersist 已为 true，此处仍兜底）
    [8310006] = true, -- 等级经验卡大（UGCBattleItem ItemName 实测值）
    [8310007] = true, -- 等级经验卡中
    [8310008] = true, -- 等级经验卡小
    [8310062] = true, -- 扫荡卡（8310062/8310070/8310071 三条配置行 ItemName 均为"扫荡卡"，
    [8310070] = true, --   ItemHandlePath 均为 SDK.SDK_C，三个 ID 都必须兜底，否则收到旧 ID
    [8310071] = true, --   的扫荡卡仍会跨局丢失）
    [8320013] = true, -- 轮盘单抽券（(2)期混合存储实体背包白名单）
    [8320014] = true, -- 轮盘十连券（(2)期混合存储实体背包白名单）
    [8320031] = true, -- SSR 新宠自选箱（(2)期混合存储实体背包白名单）
    [8320032] = true, -- UR 至尊神兽自选箱（(2)期混合存储实体背包白名单）
}

-- 新区成品进入实体背包，材料和幸运星砂由 Phase2ArchiveHelper 保存。
local materials = {}
local areaConfig = require("Script.Common.Utils.WorkAreaConfig")
for id in pairs(areaConfig.ITEM_NAMES) do
    if id ~= areaConfig.SAND_ID and not areaConfig.MATERIAL_IDS[id] then
        BackpackArchiveHelper.PersistItemIDs[id] = true
        materials[id] = true
    end
end

for _, rows in ipairs(require("Script.Common.Utils.WorkRewardConfig")) do
    for _, row in ipairs(rows) do
        materials[row[1]] = true
        BackpackArchiveHelper.PersistItemIDs[row[1]] = true
    end
end

-- 转生保级符和图鉴称号关联实物也按“存档目标 - 当前数量”恢复。
-- 仅扩展背包恢复范围，不改变打工掉落表、离线奖励范围或虚拟晶石账本。
local restoreItems = { [8310085] = true, [8310008] = true, [8320031] = true, [8320032] = true }
for id in pairs(materials) do restoreItems[id] = true end
-- 任务实物也按确认后的绝对目标补差，不能将虚拟钱包或碎片混入背包。
for _,id in pairs(require("Script.Common.Utils.GrowthTaskConfig").PhysicalIds) do
    restoreItems[id] = true
    BackpackArchiveHelper.PersistItemIDs[id] = true
end
BackpackArchiveHelper.PersistItemIDs[8310085] = true

-- 读取失败不能等同于背包为空。
local function ReadMaterial(pawn, id)
    local ok, value = pcall(UGCBackpackSystemV2.GetItemCountV2, pawn, id)
    local n = ok and tonumber(value)
    if n and n >= 0 and n < math.huge and n == math.floor(n) then return n end
    ugcprint("【BackpackArchiveHelper+ReadMaterial】数量不可用 id=" .. tostring(id))
    return nil
end

-- 只更新本次独立存档副本，冻结存量加掉落后的绝对目标。
function BackpackArchiveHelper.PlanOfflineMaterial(payload, pawn, id, qty)
    if not pawn:HasAuthority() or not materials[id] then return nil end
    local bag = payload.PlayerBackpack or {}
    local old = tonumber(bag[id] or bag[tostring(id)]) or 0
    local current = ReadMaterial(pawn, id)
    if current == nil and old <= 0 then return nil end
    local held = current and (current + ((pawn._OfflineMaterialDebt or {})[id] or 0)) or old
    local target = math.max(old, held) + qty
    bag[tostring(id)] = nil
    bag[id] = target
    payload.PlayerBackpack = bag
    return target
end

-- 仅在本次登录恢复或操作确认后调用。未确定到账时保留原目标，不在本局盲重发。
function BackpackArchiveHelper.ApplyOfflineMaterial(pawn, controller, id, target)
    if not pawn:HasAuthority() or not controller:HasAuthority() or not restoreItems[id] or not target then return nil end
    local pending = pawn._OfflineMaterialTargets or {}
    pawn._OfflineMaterialTargets = pending
    pending[id] = math.max(target, pending[id] or 0)
    if BackpackArchiveHelper.GetRestoreState(controller) ~= "Ready" then return nil end
    if (pawn._OfflineMaterialUnknown or {})[id] then return nil end
    local current = ReadMaterial(pawn, id)
    if not current then return nil end
    local missing = math.max(0, pending[id] - current)
    local left = missing
    if missing > 0 then
        local _, granted, code = BackpackCapacityHelper.TryAddItem(pawn, id, missing, "OfflineTempleDrop")
        if code == "Uncertain" then
            pawn._OfflineMaterialUnknown = pawn._OfflineMaterialUnknown or {}
            pawn._OfflineMaterialUnknown[id] = true
            ugcprint("【BackpackArchiveHelper+ApplyOfflineMaterial】到账不确定，保留目标 id=" .. tostring(id))
            return nil
        end
        left = math.max(0, missing - (tonumber(granted) or 0))
    end
    pending[id] = nil
    pawn._OfflineMaterialDebt = pawn._OfflineMaterialDebt or {}
    pawn._OfflineMaterialDebt[id] = left
    ugcprint("【BackpackArchiveHelper+ApplyOfflineMaterial】id=" .. tostring(id) .. " target=" .. tostring(target) .. " left=" .. tostring(left))
    return left
end

--- 判断某个 ItemID 是否需要写入跨局快照
--- 当前 allowlist 模式由 SnapshotAllowlist 直接遍历白名单，本函数保留供外部查询与后续 all 模式复用。
---@param itemID number 配置物品ID
---@return boolean 是否需要持久化
local function ShouldPersistItem(itemID)
    local mode = BackpackArchiveHelper.PersistMode
    if mode == "off" then
        return false
    end
    if mode == "all" then
        return true
    end
    return BackpackArchiveHelper.PersistItemIDs[itemID] == true
end

--- 按白名单固定 ID 直查当前 V2 背包中"需要跨局保留"的道具数量。
--- 只依赖 GetItemCountV2，不再依赖 GetAllItemDefineIDsV2（实测返回非 table，恒失败）。
---@param owner userdata|table PlayerPawn 或 PlayerController（服务端）
--- @return table snapshot 快照表 {[itemID]=count}，仅收录数量 > 0 的道具
--- @return number failedCount 读取失败的道具种类数（>0 时该道具不会写入快照）
--- @return table failedItemIDs 读取失败的白名单道具 ID 集合，供合并时保留旧值
local function SnapshotAllowlist(owner)
    local snapshot = {} -- 本次快照结果 {[itemID]=count}
    local failedCount = 0 -- 读取失败的种类数
    local failedItemIDs = {} -- 读取失败的道具 ID 集合
    local successCount = 0 -- 读取成功且数量 > 0 的种类数
    for itemID in pairs(BackpackArchiveHelper.PersistItemIDs) do
        local normalizedItemID = tonumber(itemID) -- 白名单键数值化结果
        if normalizedItemID and normalizedItemID > 0 then
            local countOk, itemCount = pcall(function()
                return UGCBackpackSystemV2.GetItemCountV2(owner, normalizedItemID)
            end)
            local normalizedCount = countOk and tonumber(itemCount) or nil -- 读取失败的道具保持 nil，禁止用 0 覆盖
            if normalizedCount == nil or normalizedCount < 0 or normalizedCount ~= normalizedCount
                or normalizedCount == math.huge or normalizedCount ~= math.floor(normalizedCount) then
                failedCount = failedCount + 1
                failedItemIDs[normalizedItemID] = true
                ugcprint("【BackpackArchiveHelper+SnapshotAllowlist】错误: 道具数量读取失败，本次不写入快照, ItemID=" .. tostring(normalizedItemID) .. ", Value=" .. tostring(itemCount))
            elseif math.floor(normalizedCount) > 0 then
                snapshot[normalizedItemID] = math.floor(normalizedCount)
                successCount = successCount + 1
            end
        end
    end
    ugcprint("【BackpackArchiveHelper+SnapshotAllowlist】出口: 快照种类=" .. tostring(successCount) .. ", 读取失败种类=" .. tostring(failedCount))
    return snapshot, failedCount, failedItemIDs
end

--- 快照当前 V2 背包中"需要跨局保留"的物品（默认白名单模式，只收录卡类道具）。
---@param owner userdata|table PlayerPawn 或 PlayerController（服务端）
---@return table|nil snapshot 快照表 {[itemID]=count}，失败返回 nil
---@return string|nil errorReason 失败原因
---@return table|nil failedItemIDs 读取失败的白名单道具 ID 集合，供合并时保留旧值
function BackpackArchiveHelper.SnapshotBackpack(owner)
    if BackpackArchiveHelper.PersistMode == "off" then
        return nil, "持久化兜底已关闭"
    end
    if not owner then
        return nil, "owner无效"
    end
    if BackpackArchiveHelper.PersistMode == "allowlist" then
        local snapshot, failedCount, failedItemIDs = SnapshotAllowlist(owner)
        if failedCount > 0 then
            ugcprint("【BackpackArchiveHelper+SnapshotBackpack】分支: 部分道具数量读取失败，失败项在合并时保留旧值, FailedCount=" .. tostring(failedCount))
        end
        return snapshot, nil, failedItemIDs
    end
    -- all 模式仍需枚举背包，而 GetAllItemDefineIDsV2 实测返回非 table，此分支当前不可用
    ugcprint("【BackpackArchiveHelper+SnapshotBackpack】错误: all模式依赖的枚举接口返回非table，暂不可用，请改回 allowlist")
    return nil, "all模式暂不可用"
end

--- 最终存档前合并背包快照：把当前 V2 背包写入 PlayerData["PlayerBackpack"]。
--- Pawn 失效时不覆盖旧快照，避免用空表清掉玩家上一局的物品。
--- 单项读取失败时保留该项旧值，读取成功且数量为 0 时删除该项，其余成功项正常更新。
---@param PlayerData table 完整玩家存档表
---@param PlayerPawn userdata|nil 玩家 Pawn
---@param playerUID number|string 玩家 UID
---@param reason string 存档原因
---@return boolean 是否成功写入新快照
function BackpackArchiveHelper.MergeBackpackIntoArchive(PlayerData, PlayerPawn, playerUID, reason)
    if type(PlayerData) ~= "table" then
        ugcprint("【BackpackArchiveHelper+MergeBackpackIntoArchive】错误: 存档表无效, UID=" .. tostring(playerUID))
        return false
    end
    if not PlayerPawn then
        ugcprint("【BackpackArchiveHelper+MergeBackpackIntoArchive】分支: Pawn已失效，保留既有背包快照, UID=" .. tostring(playerUID))
        return false
    end
    local snapshot, snapError, failedItemIDs = BackpackArchiveHelper.SnapshotBackpack(PlayerPawn)
    if not snapshot then
        ugcprint("【BackpackArchiveHelper+MergeBackpackIntoArchive】错误: 背包快照失败，保留既有快照, UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(snapError))
        return false
    end
    -- 单项读取失败不能整体丢弃旧快照：失败项沿用存档旧数量，读取成功项按当前值覆盖，读取成功且为 0 的项删除。
    local existingBackpack = type(PlayerData[BackpackArchiveHelper.ARCHIVE_KEY]) == "table" and PlayerData[BackpackArchiveHelper.ARCHIVE_KEY] or {} -- 合并前存档中的旧背包快照
    local failedItemSet = failedItemIDs or {} -- 本次读取失败的白名单道具 ID 集合
    local mergedSnapshot = {} -- 合并后的背包快照 {[itemID]=count}
    local retainedFailedCount = 0 -- 读取失败但保留旧值的种类数
    for existingItemID, existingCount in pairs(existingBackpack) do
        local normalizedItemID = tonumber(existingItemID) -- 旧快照键数值化结果
        local normalizedCount = tonumber(existingCount) -- 旧快照数量数值化结果
        if normalizedItemID and normalizedItemID > 0 and failedItemSet[normalizedItemID] and normalizedCount and normalizedCount > 0 then
            mergedSnapshot[normalizedItemID] = math.floor(normalizedCount)
            retainedFailedCount = retainedFailedCount + 1
        end
    end
    for snapshotItemID, snapshotCount in pairs(snapshot) do
        mergedSnapshot[snapshotItemID] = snapshotCount
    end
    -- 已发部分允许正常消耗；欠量随实存一起保存，未确认项保留目标。
    for id in pairs(restoreItems) do
        if not failedItemSet[id] then
            local target = (PlayerPawn._OfflineMaterialTargets or {})[id]
            local count = mergedSnapshot[id] or 0
            if target then
                count = math.max(count, target)
            else
                count = count + ((PlayerPawn._OfflineMaterialDebt or {})[id] or 0)
            end
            if count > 0 then mergedSnapshot[id] = count end
        end
    end
    PlayerData[BackpackArchiveHelper.ARCHIVE_KEY] = mergedSnapshot
    local itemCount = 0
    local detailText = "" -- 快照明细，便于回归时直接从日志核对每张卡的数量
    for snapshotItemID, snapshotCount in pairs(mergedSnapshot) do
        itemCount = itemCount + 1
        detailText = detailText .. tostring(snapshotItemID) .. "=" .. tostring(snapshotCount) .. ";"
    end
    ugcprint("【BackpackArchiveHelper+MergeBackpackIntoArchive】出口: UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(reason) .. ", 背包快照物品种类=" .. tostring(itemCount) .. ", 保留失败项旧值=" .. tostring(retainedFailedCount) .. ", 明细=" .. tostring(detailText))
    return true
end

--- 按存档差量补发缺失物品（内部执行体，供重试复用）。
---@param PlayerPawn userdata 玩家 Pawn
---@param Controller userdata 玩家控制器
---@param archivedBackpack table 存档快照 {[itemID]=count}
---@return boolean ok 是否执行完成
---@return number restoredCount 本次补发总数量
---@return boolean blockedByCapacity 是否因背包已满中断
local function RestoreMissingItems(PlayerPawn, Controller, archivedBackpack)
    local restoredCount = 0
    for itemID, archivedCount in pairs(archivedBackpack) do
        local normalizedItemID = tonumber(itemID) -- 存档键数值化结果
        local normalizedCount = math.floor(tonumber(archivedCount) or 0) -- 存档数量数值化结果
        if normalizedItemID and not restoreItems[normalizedItemID] and normalizedItemID > 0 and normalizedCount > 0 then
            local countOk, currentCount = pcall(function()
                return UGCBackpackSystemV2.GetItemCountV2(PlayerPawn, normalizedItemID)
            end)
            local current = countOk and math.floor(tonumber(currentCount) or 0) or 0
            local missing = normalizedCount - current
            if missing > 0 then
                local blocked, tip = BackpackCapacityHelper.CheckGrantBlocked(PlayerPawn, normalizedItemID)
                if blocked then
                    ugcprint("【BackpackArchiveHelper+RestoreBackpackFromArchive】分支: 背包已满，剩余物品保留在存档中待下次登录补发, ItemID=" .. tostring(normalizedItemID) .. ", Missing=" .. tostring(missing))
                    BackpackCapacityHelper.NotifyTip(Controller, "背包已满，部分物品暂存于存档，请清理背包后重新登录领取")
                    return true, restoredCount, true
                end
                local addOk, addError = pcall(function()
                    UGCBackpackSystemV2.AddItemV2(PlayerPawn, normalizedItemID, missing)
                end)
                if addOk then
                    restoredCount = restoredCount + missing
                    ugcprint("【BackpackArchiveHelper+RestoreBackpackFromArchive】关键数据: 补发物品, ItemID=" .. tostring(normalizedItemID) .. ", Count=" .. tostring(missing))
                else
                    ugcprint("【BackpackArchiveHelper+RestoreBackpackFromArchive】错误: 补发失败, ItemID=" .. tostring(normalizedItemID) .. ", Count=" .. tostring(missing) .. ", Error=" .. tostring(addError))
                end
            end
        end
    end
    return true, restoredCount, false
end

--- 登录读档时按存档差量补发缺失物品（带背包初始化持久化等待重试）。
---@param PlayerPawn userdata|nil 玩家 Pawn
---@param Controller userdata|nil 玩家控制器
---@param archiveData table 完整玩家存档表
---@return boolean ok 是否执行完成（含重试等待）
---@return number restoredCount 本次补发总数量
function BackpackArchiveHelper.RestoreBackpackFromArchive(PlayerPawn, Controller, archiveData)
    if not PlayerPawn or not Controller or type(archiveData) ~= "table" then
        ugcprint("【BackpackArchiveHelper+RestoreBackpackFromArchive】错误: Pawn、Controller或存档表无效")
        SetRestoreState(Controller, RESTORE_STATE_INVALID)
        return false, 0
    end
    if not (Controller.HasAuthority and Controller:HasAuthority()) then
        ugcprint("【BackpackArchiveHelper+RestoreBackpackFromArchive】错误: 非服务端调用，拒绝恢复")
        SetRestoreState(Controller, RESTORE_STATE_INVALID)
        return false, 0
    end
    local archivedBackpack = archiveData[BackpackArchiveHelper.ARCHIVE_KEY]
    PlayerPawn._OfflineMaterialTargets = {}
    PlayerPawn._OfflineMaterialUnknown = {}
    PlayerPawn._OfflineMaterialDebt = {}
    for key, count in pairs(type(archivedBackpack) == "table" and archivedBackpack or {}) do
        local id = tonumber(key)
        local n = tonumber(count)
        if restoreItems[id] and n and n > 0 and n < math.huge and n == math.floor(n) then
            local current = PlayerPawn._OfflineMaterialTargets[id] or 0
            PlayerPawn._OfflineMaterialTargets[id] = math.max(current, n)
        end
    end
    local targets = PlayerPawn._OfflineMaterialTargets -- 旧轮次延迟回调不能给新局发物
    if type(archivedBackpack) ~= "table" then
        ugcprint("【BackpackArchiveHelper+RestoreBackpackFromArchive】分支: 存档无背包快照，跳过恢复")
        SetRestoreState(Controller, RESTORE_STATE_READY)
        pcall(function()
            local Phase2ArchiveHelper = require("Script.Common.Utils.Phase2ArchiveHelper")
            Phase2ArchiveHelper.FlushPendingRewards(PlayerPawn, Controller)
        end)
        return true, 0
    end
    local archiveDetailText = "" -- 存档快照明细，便于回归时核对
    for archivedItemID, archivedCount in pairs(archivedBackpack) do
        archiveDetailText = archiveDetailText .. tostring(archivedItemID) .. "=" .. tostring(archivedCount) .. ";"
    end
    ugcprint("【BackpackArchiveHelper+RestoreBackpackFromArchive】入口: 存档快照明细=" .. tostring(archiveDetailText))
    SetRestoreState(Controller, RESTORE_STATE_PENDING)
    local attempt = 0
    local function tryRestore()
        if PlayerPawn._OfflineMaterialTargets ~= targets or Controller._ArchiveExitStarted then return false, 0 end
        attempt = attempt + 1
        local initOk, initCompleted = pcall(function()
            return UGCBackpackSystemV2.CheckInitPersistCompleted(PlayerPawn)
        end)
        if initOk and initCompleted ~= false then
            local ok, restoredCount, blockedByCap = RestoreMissingItems(PlayerPawn, Controller, archivedBackpack)
            SetRestoreState(Controller, ok == true and RESTORE_STATE_READY or RESTORE_STATE_FAILED)
            if ok then
                -- 先补足存量，再发增量；顺序反过来会把排队奖励抵作旧存量。
                for id in pairs(restoreItems) do
                    if targets[id] then
                        BackpackArchiveHelper.ApplyOfflineMaterial(PlayerPawn, Controller, id, targets[id])
                    end
                end
                if not blockedByCap then
                    pcall(function()
                        local Phase2ArchiveHelper = require("Script.Common.Utils.Phase2ArchiveHelper")
                        Phase2ArchiveHelper.FlushPendingRewards(PlayerPawn, Controller)
                    end)
                end
            end
            ugcprint("【BackpackArchiveHelper+RestoreBackpackFromArchive】出口: ok=" .. tostring(ok) .. ", RestoredCount=" .. tostring(restoredCount) .. ", Attempt=" .. tostring(attempt))
            return ok, restoredCount
        end
        if attempt < RESTORE_RETRY_MAX_COUNT then
            ugcprint("【BackpackArchiveHelper+RestoreBackpackFromArchive】分支: 背包初始化持久化未完成，延迟重试, Attempt=" .. tostring(attempt))
            SetRestoreState(Controller, RESTORE_STATE_PENDING)
            UGCGameSystem.SetTimer(Controller, tryRestore, RESTORE_RETRY_DELAY_SECONDS, false)
            return false, 0
        end
        ugcprint("【BackpackArchiveHelper+RestoreBackpackFromArchive】错误: 等待背包初始化超时，跳过本轮恢复")
        SetRestoreState(Controller, RESTORE_STATE_FAILED)
        return false, 0
    end
    return tryRestore()
end

return BackpackArchiveHelper
