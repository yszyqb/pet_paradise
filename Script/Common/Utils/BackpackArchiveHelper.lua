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
}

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
---@return table snapshot 快照表 {[itemID]=count}，仅收录数量 > 0 的道具
---@return number failedCount 读取失败的道具种类数（>0 时该道具不会写入快照）
local function SnapshotAllowlist(owner)
    local snapshot = {} -- 本次快照结果 {[itemID]=count}
    local failedCount = 0 -- 读取失败的种类数
    local successCount = 0 -- 读取成功且数量 > 0 的种类数
    for itemID in pairs(BackpackArchiveHelper.PersistItemIDs) do
        local normalizedItemID = tonumber(itemID) -- 白名单键数值化结果
        if normalizedItemID and normalizedItemID > 0 then
            local countOk, itemCount = pcall(function()
                return UGCBackpackSystemV2.GetItemCountV2(owner, normalizedItemID)
            end)
            local normalizedCount = countOk and tonumber(itemCount) or nil -- 读取失败的道具保持 nil，禁止用 0 覆盖
            if normalizedCount == nil then
                failedCount = failedCount + 1
                ugcprint("【BackpackArchiveHelper+SnapshotAllowlist】错误: 道具数量读取失败，本次不写入快照, ItemID=" .. tostring(normalizedItemID) .. ", Error=" .. tostring(itemCount))
            elseif math.floor(normalizedCount) > 0 then
                snapshot[normalizedItemID] = math.floor(normalizedCount)
                successCount = successCount + 1
            end
        end
    end
    ugcprint("【BackpackArchiveHelper+SnapshotAllowlist】出口: 快照种类=" .. tostring(successCount) .. ", 读取失败种类=" .. tostring(failedCount))
    return snapshot, failedCount
end

--- 快照当前 V2 背包中"需要跨局保留"的物品（默认白名单模式，只收录卡类道具）。
---@param owner userdata|table PlayerPawn 或 PlayerController（服务端）
---@return table|nil snapshot 快照表 {[itemID]=count}，失败返回 nil
---@return string|nil errorReason 失败原因
function BackpackArchiveHelper.SnapshotBackpack(owner)
    if BackpackArchiveHelper.PersistMode == "off" then
        return nil, "持久化兜底已关闭"
    end
    if not owner then
        return nil, "owner无效"
    end
    if BackpackArchiveHelper.PersistMode == "allowlist" then
        local snapshot, failedCount = SnapshotAllowlist(owner)
        if failedCount > 0 then
            ugcprint("【BackpackArchiveHelper+SnapshotBackpack】分支: 部分道具数量读取失败，失败种类不写入快照, FailedCount=" .. tostring(failedCount))
        end
        return snapshot, nil
    end
    -- all 模式仍需枚举背包，而 GetAllItemDefineIDsV2 实测返回非 table，此分支当前不可用
    ugcprint("【BackpackArchiveHelper+SnapshotBackpack】错误: all模式依赖的枚举接口返回非table，暂不可用，请改回 allowlist")
    return nil, "all模式暂不可用"
end

--- 最终存档前合并背包快照：把当前 V2 背包写入 PlayerData["PlayerBackpack"]。
--- Pawn 失效时不覆盖旧快照，避免用空表清掉玩家上一局的物品。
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
    local snapshot, snapError = BackpackArchiveHelper.SnapshotBackpack(PlayerPawn)
    if not snapshot then
        ugcprint("【BackpackArchiveHelper+MergeBackpackIntoArchive】错误: 背包快照失败，保留既有快照, UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(snapError))
        return false
    end
    PlayerData[BackpackArchiveHelper.ARCHIVE_KEY] = snapshot
    local itemCount = 0
    local detailText = "" -- 快照明细，便于回归时直接从日志核对每张卡的数量
    for snapshotItemID, snapshotCount in pairs(snapshot) do
        itemCount = itemCount + 1
        detailText = detailText .. tostring(snapshotItemID) .. "=" .. tostring(snapshotCount) .. ";"
    end
    ugcprint("【BackpackArchiveHelper+MergeBackpackIntoArchive】出口: UID=" .. tostring(playerUID) .. ", Reason=" .. tostring(reason) .. ", 背包快照物品种类=" .. tostring(itemCount) .. ", 明细=" .. tostring(detailText))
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
        if normalizedItemID and normalizedItemID > 0 and normalizedCount > 0 then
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
        return false, 0
    end
    if not (Controller.HasAuthority and Controller:HasAuthority()) then
        ugcprint("【BackpackArchiveHelper+RestoreBackpackFromArchive】错误: 非服务端调用，拒绝恢复")
        return false, 0
    end
    local archivedBackpack = archiveData[BackpackArchiveHelper.ARCHIVE_KEY]
    if type(archivedBackpack) ~= "table" then
        ugcprint("【BackpackArchiveHelper+RestoreBackpackFromArchive】分支: 存档无背包快照，跳过恢复")
        return true, 0
    end
    local archiveDetailText = "" -- 存档快照明细，便于回归时核对
    for archivedItemID, archivedCount in pairs(archivedBackpack) do
        archiveDetailText = archiveDetailText .. tostring(archivedItemID) .. "=" .. tostring(archivedCount) .. ";"
    end
    ugcprint("【BackpackArchiveHelper+RestoreBackpackFromArchive】入口: 存档快照明细=" .. tostring(archiveDetailText))
    local attempt = 0
    local function tryRestore()
        attempt = attempt + 1
        local initOk, initCompleted = pcall(function()
            return UGCBackpackSystemV2.CheckInitPersistCompleted(PlayerPawn)
        end)
        if not initOk or initCompleted ~= false then
            -- 初始化已完成（或接口异常时不阻塞，按现有背包差量补发）
            local ok, restoredCount = RestoreMissingItems(PlayerPawn, Controller, archivedBackpack)
            ugcprint("【BackpackArchiveHelper+RestoreBackpackFromArchive】出口: ok=" .. tostring(ok) .. ", RestoredCount=" .. tostring(restoredCount) .. ", Attempt=" .. tostring(attempt))
            return ok, restoredCount
        end
        if attempt < RESTORE_RETRY_MAX_COUNT then
            ugcprint("【BackpackArchiveHelper+RestoreBackpackFromArchive】分支: 背包初始化持久化未完成，延迟重试, Attempt=" .. tostring(attempt))
            UGCGameSystem.SetTimer(Controller, tryRestore, RESTORE_RETRY_DELAY_SECONDS, false)
            return false, 0
        end
        ugcprint("【BackpackArchiveHelper+RestoreBackpackFromArchive】错误: 等待背包初始化超时，跳过本轮恢复")
        return false, 0
    end
    return tryRestore()
end

return BackpackArchiveHelper
