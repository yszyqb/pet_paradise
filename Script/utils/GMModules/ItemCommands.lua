local Context = require("Script.utils.GMModules.Context")

local ItemCommands = {}

local PET_SKILL_ITEM_IDS = {
    Clean = 8310044,
    Interact = 8310046,
    Feed = 8310045,
    AdvancedClean = 8310053,
    AdvancedInteract = 8310054,
    AdvancedFeed = 8310052,
}

local PET_SKILL_ITEM_GRANT_ORDER = {
    { Key = "Clean", ActionName = "S_GrantCleanItem" },
    { Key = "Interact", ActionName = "S_GrantInteractItem" },
    { Key = "Feed", ActionName = "S_GrantFeedItem" },
    { Key = "AdvancedClean", ActionName = "S_GrantAdvancedCleanItem" },
    { Key = "AdvancedInteract", ActionName = "S_GrantAdvancedInteractItem" },
    { Key = "AdvancedFeed", ActionName = "S_GrantAdvancedFeedItem" },
}

local function GetArrayCount(arrayValue)
    if not arrayValue then
        return 0
    end

    local ok, count = pcall(function()
        return #arrayValue
    end)
    if ok and type(count) == "number" then
        return count
    end

    if arrayValue.Num then
        local numOk, num = pcall(function()
            return arrayValue:Num()
        end)
        if numOk and type(num) == "number" then
            return num
        end
    end

    return 0
end

local function GrantPetSkillItem(PC, ItemID, Count, ActionName)
    local PlayerPawn = Context.GetPlayerPawnByPC(PC)
    if not PlayerPawn then
        --[[ output log disabled ]]
        return false
    end

    UGCBackpackSystemV2.AddItemV2(PlayerPawn, ItemID, Count)

    local UID = UGCGameSystem.GetUIDByPlayerController(PC)
    --[[ output log disabled ]]
    return true
end

function ItemCommands.S_GrantAllPetSkillItems(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    for _, ItemConfig in ipairs(PET_SKILL_ITEM_GRANT_ORDER) do
        GrantPetSkillItem(PC, PET_SKILL_ITEM_IDS[ItemConfig.Key], 1, ItemConfig.ActionName)
    end

    --[[ output log disabled ]]
end

function ItemCommands.S_GrantCleanItem(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    GrantPetSkillItem(PC, PET_SKILL_ITEM_IDS.Clean, 1, "S_GrantCleanItem")
end

function ItemCommands.S_GrantInteractItem(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    GrantPetSkillItem(PC, PET_SKILL_ITEM_IDS.Interact, 1, "S_GrantInteractItem")
end

function ItemCommands.S_GrantFeedItem(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    GrantPetSkillItem(PC, PET_SKILL_ITEM_IDS.Feed, 1, "S_GrantFeedItem")
end

function ItemCommands.S_GrantAdvancedCleanItem(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    GrantPetSkillItem(PC, PET_SKILL_ITEM_IDS.AdvancedClean, 1, "S_GrantAdvancedCleanItem")
end

function ItemCommands.S_GrantAdvancedInteractItem(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    GrantPetSkillItem(PC, PET_SKILL_ITEM_IDS.AdvancedInteract, 1, "S_GrantAdvancedInteractItem")
end

function ItemCommands.S_GrantAdvancedFeedItem(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    GrantPetSkillItem(PC, PET_SKILL_ITEM_IDS.AdvancedFeed, 1, "S_GrantAdvancedFeedItem")
end

-- 背包填满测试使用的默认道具池（均为工程内已确认存在的占格道具）
-- 官方依据：raw\docs\api\class\和平全局接口\物品与背包\UGCBackpackSystemV2.md
--   AddItemV2(Player, ItemID, Count) 服务器，返回成功添加数量；
--   IsCellCapacityFull(Player) / GetCellItemCount(Player) / GetCellCapacity(Player) 服务器&客户端。
local FILL_BACKPACK_ITEM_POOL = {
    8310044, -- 基础清理道具
    8310045, -- 基础喂食道具
    8310046, -- 基础互动道具
    8310052, -- 高级喂食道具
    8310053, -- 高级清理道具
    8310054, -- 高级互动道具
    8310012, -- 打工翻倍卡
    8310013, -- 完美打工卡
}
local FILL_BACKPACK_MAX_ROUNDS = 60 -- 最大轮换轮数，防止异常情况下死循环
local FILL_BACKPACK_MAX_ADD_CALLS = 600 -- 最大 AddItemV2 调用次数，兜底退出
local FILL_BACKPACK_BATCH_PER_CELL = 20 -- 每个剩余空格的预计投放量（用于快速把堆叠填满后分堆占格）
local FILL_BACKPACK_BATCH_MAX = 400 -- 单次 AddItemV2 的数量上限

--- 读取背包格子占用状态（容量/已占用/是否已满），任一接口异常只记日志不影响主流程。
--- @param owner userdata 玩家Pawn
--- @return number|nil usedCells 已占用格子数（查询失败为 nil）
--- @return number|nil capacity 已解锁格子容量（查询失败为 nil）
--- @return boolean|nil isFull 背包格子是否已满（查询失败为 nil）
local function ReadCellState(owner)
    local usedCells = nil -- 背包已占用格子数
    local capacity = nil -- 背包已解锁格子容量
    local isFull = nil -- 背包格子是否已满

    local usedOk, usedValue = pcall(function()
        return UGCBackpackSystemV2.GetCellItemCount(owner)
    end)
    if usedOk and tonumber(usedValue) then
        usedCells = math.floor(tonumber(usedValue))
    else
        ugcprint("【ItemCommands+ReadCellState】警告: GetCellItemCount 查询失败, Error=" .. tostring(usedValue))
    end

    local capOk, capValue = pcall(function()
        return UGCBackpackSystemV2.GetCellCapacity(owner)
    end)
    if capOk and tonumber(capValue) then
        capacity = math.floor(tonumber(capValue))
    else
        ugcprint("【ItemCommands+ReadCellState】警告: GetCellCapacity 查询失败, Error=" .. tostring(capValue))
    end

    local fullOk, fullValue = pcall(function()
        return UGCBackpackSystemV2.IsCellCapacityFull(owner)
    end)
    if fullOk then
        isFull = (fullValue == true)
    else
        ugcprint("【ItemCommands+ReadCellState】警告: IsCellCapacityFull 查询失败, Error=" .. tostring(fullValue))
    end

    return usedCells, capacity, isFull
end

--- 通过 FWDRPC 分发器给玩家发送一条客户端提示。
--- @param PC userdata 玩家控制器
--- @param text string 提示文本
--- @return boolean 是否发送成功
local function NotifyFillTip(PC, text)
    if not PC or type(text) ~= "string" or text == "" then
        return false
    end
    local ok, err = pcall(function()
        UnrealNetwork.CallUnrealRPC(PC, PC, "FWDRPC_Call", "ClientShowTiShi", text)
    end)
    if not ok then
        ugcprint("【ItemCommands+NotifyFillTip】错误: 客户端提示发送失败, text=" .. text .. ", Error=" .. tostring(err))
        return false
    end
    return true
end

--- 轮换添加道具，直到背包格子被填满（IsCellCapacityFull 为 true）或无法继续添加。
--- 说明：AddItemV2 会优先合并到已有堆叠，堆叠满后自动分堆占新格；
---       每轮按剩余空格数估算投放量，轮换多个道具ID，保证单个ID堆叠用尽后仍能继续占格。
--- @param PlayerPawn userdata 玩家Pawn
--- @param itemIDs table 道具ID数组（按数组顺序轮换）
--- @param logTag string 日志标签
--- @return boolean filled 背包格子是否已填满
--- @return number addedTotal 本次累计成功添加的物品数量
--- @return number rounds 实际执行的轮换轮数
local function FillBackpackCells(PlayerPawn, itemIDs, logTag)
    local tag = tostring(logTag or "GMFillBackpack")
    local addedTotal = 0 -- 本次累计成功添加的物品数量
    local addCalls = 0 -- 已执行的 AddItemV2 调用次数
    local rounds = 0 -- 已执行的轮换轮数
    local filled = false -- 背包格子是否已填满

    for round = 1, FILL_BACKPACK_MAX_ROUNDS do
        rounds = round
        local beforeUsed, beforeCapacity, beforeFull = ReadCellState(PlayerPawn)
        if beforeFull == true then
            filled = true
            ugcprint("【ItemCommands+FillBackpackCells】分支: 背包格子已满，停止填充, Tag=" .. tag .. ", 已占=" .. tostring(beforeUsed) .. "/" .. tostring(beforeCapacity))
            break
        end
        if addCalls >= FILL_BACKPACK_MAX_ADD_CALLS then
            ugcprint("【ItemCommands+FillBackpackCells】警告: 达到 AddItemV2 调用上限 " .. tostring(FILL_BACKPACK_MAX_ADD_CALLS) .. "，提前结束, Tag=" .. tag)
            break
        end

        -- 本轮单次投放量：按剩余空格数估算，取上限保护，最少 1 个
        local batch = FILL_BACKPACK_BATCH_PER_CELL
        if beforeCapacity and beforeUsed then
            local emptyCells = beforeCapacity - beforeUsed
            if emptyCells > 0 then
                batch = emptyCells * FILL_BACKPACK_BATCH_PER_CELL
            end
        end
        if batch > FILL_BACKPACK_BATCH_MAX then
            batch = FILL_BACKPACK_BATCH_MAX
        end
        if batch < 1 then
            batch = 1
        end

        local roundProgress = false -- 本轮是否成功添加过任何物品
        for _, itemID in ipairs(itemIDs) do
            if addCalls >= FILL_BACKPACK_MAX_ADD_CALLS then
                break
            end
            local nowFull = select(3, ReadCellState(PlayerPawn))
            if nowFull == true then
                filled = true
                break
            end
            local addOk, added = pcall(function()
                return UGCBackpackSystemV2.AddItemV2(PlayerPawn, itemID, batch)
            end)
            addCalls = addCalls + 1
            if not addOk then
                ugcprint("【ItemCommands+FillBackpackCells】错误: AddItemV2 执行异常, Tag=" .. tag .. ", ItemID=" .. tostring(itemID) .. ", Count=" .. tostring(batch) .. ", Error=" .. tostring(added))
            elseif tonumber(added) and tonumber(added) > 0 then
                addedTotal = addedTotal + math.floor(tonumber(added))
                roundProgress = true
            end
        end

        if filled then
            break
        end
        if not roundProgress then
            ugcprint("【ItemCommands+FillBackpackCells】警告: 本轮所有道具均添加失败（返回0），判定无法继续填充, Tag=" .. tag .. ", 轮数=" .. tostring(rounds) .. ", 累计添加=" .. tostring(addedTotal))
            break
        end
    end

    return filled, addedTotal, rounds
end

--- 服务端：用默认测试道具池把当前玩家背包格子填满。
--- 生效范围：服务器端
--- @param self table GM对象
--- @param param string|nil 参数（未使用）
--- @param PC userdata 玩家控制器
function ItemCommands.S_FillBackpack(self, param, PC)
    if not UGCGameSystem.IsServer() then
        ugcprint("【ItemCommands+S_FillBackpack】错误: 该指令仅允许在服务端执行")
        return false
    end

    local PlayerPawn = Context.GetPlayerPawnByPC(PC)
    if not PlayerPawn then
        ugcprint("【ItemCommands+S_FillBackpack】错误: 无法获取玩家Pawn")
        return false
    end

    local uid = UGCGameSystem.GetUIDByPlayerController(PC)
    local beforeUsed, beforeCapacity, beforeFull = ReadCellState(PlayerPawn)
    ugcprint("【ItemCommands+S_FillBackpack】入口: UID=" .. tostring(uid) .. ", 填充前已占=" .. tostring(beforeUsed) .. "/" .. tostring(beforeCapacity) .. ", 已满=" .. tostring(beforeFull) .. ", 道具池数量=" .. tostring(#FILL_BACKPACK_ITEM_POOL))

    local ok, filled, addedTotal, rounds = pcall(FillBackpackCells, PlayerPawn, FILL_BACKPACK_ITEM_POOL, "S_FillBackpack")
    if not ok then
        ugcprint("【ItemCommands+S_FillBackpack】错误: 填充流程异常, Error=" .. tostring(filled))
        return false
    end

    local afterUsed, afterCapacity, afterFull = ReadCellState(PlayerPawn)
    ugcprint("【ItemCommands+S_FillBackpack】出口: UID=" .. tostring(uid) .. ", 填充后已占=" .. tostring(afterUsed) .. "/" .. tostring(afterCapacity) .. ", 已满=" .. tostring(afterFull) .. ", 累计添加=" .. tostring(addedTotal) .. ", 轮数=" .. tostring(rounds) .. ", 判定填满=" .. tostring(filled))

    local tipText = "背包已填满 " .. tostring(afterUsed or 0) .. "/" .. tostring(afterCapacity or 0) .. "，本次添加 " .. tostring(addedTotal) .. " 个"
    if filled ~= true then
        tipText = "背包未填满 " .. tostring(afterUsed or 0) .. "/" .. tostring(afterCapacity or 0) .. "，本次添加 " .. tostring(addedTotal) .. " 个"
    end
    NotifyFillTip(PC, tipText)
    return filled
end

--- 服务端：用指定道具ID把当前玩家背包格子填满（不足部分自动用默认道具池补齐）。
--- 参数格式：道具ID（可多个，用逗号/空格分隔，如 8310044 或 8310044,8310045）
--- 生效范围：服务器端
--- @param self table GM对象
--- @param param string 参数（道具ID列表）
--- @param PC userdata 玩家控制器
function ItemCommands.S_FillBackpackByItem(self, param, PC)
    if not UGCGameSystem.IsServer() then
        ugcprint("【ItemCommands+S_FillBackpackByItem】错误: 该指令仅允许在服务端执行")
        return false
    end

    local PlayerPawn = Context.GetPlayerPawnByPC(PC)
    if not PlayerPawn then
        ugcprint("【ItemCommands+S_FillBackpackByItem】错误: 无法获取玩家Pawn")
        return false
    end

    -- 解析输入的道具ID并按输入顺序去重
    local seenIDs = {} -- 已收录的道具ID去重表
    local itemIDs = {} -- 实际用于填充的道具ID数组
    local function PushItemID(itemID)
        if itemID and itemID > 0 and not seenIDs[itemID] then
            seenIDs[itemID] = true
            table.insert(itemIDs, itemID)
        end
    end

    for idStr in string.gmatch(tostring(param or ""), "%d+") do
        PushItemID(tonumber(idStr))
    end
    if #itemIDs == 0 then
        ugcprint("【ItemCommands+S_FillBackpackByItem】错误: 参数应填写道具ID，如 8310044（多个用逗号分隔）")
        return false
    end
    local specifiedIDs = table.concat(itemIDs, ",") -- 玩家本次指定的道具ID列表（追加默认池之前）
    local specifiedCount = #itemIDs -- 玩家本次指定的道具数量

    -- 指定道具堆叠用尽后，用默认道具池继续占格，保证能真正填满
    for _, poolID in ipairs(FILL_BACKPACK_ITEM_POOL) do
        PushItemID(poolID)
    end

    local uid = UGCGameSystem.GetUIDByPlayerController(PC)
    local beforeUsed, beforeCapacity, beforeFull = ReadCellState(PlayerPawn)
    ugcprint("【ItemCommands+S_FillBackpackByItem】入口: UID=" .. tostring(uid) .. ", 指定道具=" .. specifiedIDs .. " (共" .. tostring(specifiedCount) .. "个), 实际轮换总数=" .. tostring(#itemIDs) .. ", 填充前已占=" .. tostring(beforeUsed) .. "/" .. tostring(beforeCapacity) .. ", 已满=" .. tostring(beforeFull))

    local ok, filled, addedTotal, rounds = pcall(FillBackpackCells, PlayerPawn, itemIDs, "S_FillBackpackByItem")
    if not ok then
        ugcprint("【ItemCommands+S_FillBackpackByItem】错误: 填充流程异常, Error=" .. tostring(filled))
        return false
    end

    local afterUsed, afterCapacity, afterFull = ReadCellState(PlayerPawn)
    ugcprint("【ItemCommands+S_FillBackpackByItem】出口: UID=" .. tostring(uid) .. ", 填充后已占=" .. tostring(afterUsed) .. "/" .. tostring(afterCapacity) .. ", 已满=" .. tostring(afterFull) .. ", 累计添加=" .. tostring(addedTotal) .. ", 轮数=" .. tostring(rounds) .. ", 判定填满=" .. tostring(filled))

    local tipText = "背包已填满 " .. tostring(afterUsed or 0) .. "/" .. tostring(afterCapacity or 0) .. "，本次添加 " .. tostring(addedTotal) .. " 个"
    if filled ~= true then
        tipText = "背包未填满 " .. tostring(afterUsed or 0) .. "/" .. tostring(afterCapacity or 0) .. "，本次添加 " .. tostring(addedTotal) .. " 个"
    end
    NotifyFillTip(PC, tipText)
    return filled
end

--- 服务端：打印当前玩家背包格子占用情况（已占/已解锁容量/容量上限/是否已满）。
--- 生效范围：服务器端
--- @param self table GM对象
--- @param param string|nil 参数（未使用）
--- @param PC userdata 玩家控制器
function ItemCommands.S_PrintBackpackCells(self, param, PC)
    if not UGCGameSystem.IsServer() then
        ugcprint("【ItemCommands+S_PrintBackpackCells】错误: 该指令仅允许在服务端执行")
        return false
    end

    local PlayerPawn = Context.GetPlayerPawnByPC(PC)
    if not PlayerPawn then
        ugcprint("【ItemCommands+S_PrintBackpackCells】错误: 无法获取玩家Pawn")
        return false
    end

    local usedCells, capacity, isFull = ReadCellState(PlayerPawn)
    local maxCapacity = nil -- 背包格子容量上限
    local maxOk, maxValue = pcall(function()
        return UGCBackpackSystemV2.GetMaxCellCapacity(PlayerPawn)
    end)
    if maxOk and tonumber(maxValue) then
        maxCapacity = math.floor(tonumber(maxValue))
    else
        ugcprint("【ItemCommands+S_PrintBackpackCells】警告: GetMaxCellCapacity 查询失败, Error=" .. tostring(maxValue))
    end

    local uid = UGCGameSystem.GetUIDByPlayerController(PC)
    ugcprint("【ItemCommands+S_PrintBackpackCells】背包格子状态: UID=" .. tostring(uid) .. ", 已占=" .. tostring(usedCells) .. ", 已解锁容量=" .. tostring(capacity) .. ", 容量上限=" .. tostring(maxCapacity) .. ", 是否已满=" .. tostring(isFull))
    return true
end

function ItemCommands.S_PrintEquipSlots(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local playerPawn = Context.GetPlayerPawnByPC(PC)
    if not playerPawn then
        --[[ output log disabled ]]
        return
    end

    local equipSlots = UGCBackpackSystemV2.GetEquipSlots(playerPawn)
    local slotCount = GetArrayCount(equipSlots)
    if slotCount <= 0 then
        --[[ output log disabled ]]
        return
    end

    local uid = UGCGameSystem.GetUIDByPlayerController(PC)
    --[[ output log disabled ]]

    for index = 1, slotCount do
        local slotName = tostring(equipSlots[index])
        local displayName = tostring(UGCBackpackSystemV2.GetSlotDisplayName(playerPawn, slotName))
        --[[ output log disabled ]]
    end
end

-- 只接原生自定义 GM 的服务端回调；不挂登录，不接收目标 UID、物品 ID、数量或权限参数。
-- 只给触发命令的 PIE 角色，整次操作固定同一个 UID 和读档会话。
local KIT_FIELD = "PIETestSupplyV1"
local LOCK = { id = 8310083, name = "定魂锁", target = 200 }
local STONE = { id = 8310084, name = "神话洗练石", target = 100 }
local KEEP = { id = 8310085, name = "转生保级符", target = 30 }
local CRYSTAL = { id = 8320045, name = "转生晶石", target = 10000 }
local PRESETS = { Start = { STONE, LOCK, KEEP, CRYSTAL }, Wash = { STONE }, Entry = { LOCK }, Reborn = { KEEP, CRYSTAL } }
local kitBusy = false

local function Authorized(pc, uid)
    return pc ~= nil and UGCGameSystem.IsServer() == true and UGCGameSystem.IsUGCPIE() == true
        and pc:HasAuthority() == true and UGCGameSystem.IsEnableGM(pc) == true
        and uid and uid > 0 and tonumber(UGCGameSystem.GetUIDByPlayerController(pc)) == uid
        and Context.GetPCByUID(uid) == pc and pc._PlayerArchiveLoaded == true
        and pc._ArchiveExitStarted ~= true
end

local function Current(s)
    return Authorized(s.pc, s.uid) and s.store.IsArchiveReadContextCurrent(s.pc, s.ctx) == true
        and s.store.HasUnresolvedArchiveOperation(s.uid) == false
end

local function ReadKitArchive(s)
    local data, code, ctx = s.store.ReadTrustedPlayerArchive(s.pc, "PIETestSupply", s.ctx)
    if code ~= "TrustedArchive" or type(data) ~= "table" or type(ctx) ~= "table"
        or ctx.Verified ~= true or ctx.Source ~= "Platform" or ctx.Controller ~= s.pc
        or tonumber(ctx.UID) ~= s.uid or not ctx.SessionToken then return nil end
    s.ctx = s.ctx or ctx
    if Current(s) then return data end
end

local function ValidCount(n)
    return type(n) == "number" and n >= 0 and n < math.huge and math.floor(n) == n
end

local function BagReady(s)
    return Current(s) and s.pawn ~= nil and Context.GetPlayerPawnByPC(s.pc) == s.pawn
        and s.pawn:HasAuthority() == true and tonumber(UGCGameSystem.GetUIDByPlayerPawn(s.pawn)) == s.uid
        and s.pc._BackpackRestoreState == "Ready"
        and UGCBackpackSystemV2.CheckInitPersistCompleted(s.pawn) == true
end

local function Count(s, item)
    if item == CRYSTAL then
        local state = s.pc._Phase2State
        if type(state) ~= "table" then return nil end
        if state.WorkMaterials == nil then return 0 end
        if type(state.WorkMaterials) ~= "table" then return nil end
        local key = tostring(item.id)
        if state.WorkMaterials[item.id] ~= nil then return nil end
        local value = state.WorkMaterials[key]
        if value == nil then return 0 end
        return value
    end
    return UGCBackpackSystemV2.GetItemCountV2(s.pawn, item.id)
end

local function Registered(item)
    if item == CRYSTAL then
        return require("Script.Common.Utils.RebornConfig").ITEM_CRYSTAL == item.id
            and require("Script.Common.Utils.WorkAreaConfig").MATERIAL_IDS[item.id] == true
    end
    local ids = require("Script.Common.Utils.PetEntryConfig").ITEMS
    local expected = (item == KEEP and require("Script.Common.Utils.RebornConfig").ITEM_KEEP_LEVEL)
        or (item == STONE and ids.MythStone) or (item == LOCK and ids.SoulLock)
    return item.id == expected and UGCItemSystemV2.GetItemNameV2(item.id) == item.name
end

-- 测试预设按缺额补足，不叠加。先用严格整档更新预留本批次并读回；异常或部分到账时
-- 保留待核对标志，禁止连点重发。只改本批次对应字段，绝不覆盖其他玩法的快照。
local function SaveKit(s, pending)
    local seq = s.serial
    local ok = s.store.UpdatePlayerArchive(s.pc, "PIETestSupply", function(data, uid)
        if tonumber(uid) ~= s.uid or not BagReady(s) then return false end
        local old = data[KIT_FIELD]
        if pending then
            if seq == 1 then
                if old ~= nil then return false end
            elseif type(old) ~= "table" or old.Seq ~= seq - 1 or old.Pending ~= false
                or old.UID ~= s.uid or old.Initialized ~= s.initialized then return false end
        else
            if type(old) ~= "table" or old.Seq ~= seq or old.Pending ~= true
                or old.UID ~= s.uid or old.Action ~= s.action or old.Initialized ~= s.initialized then return false end
            for _, row in ipairs(s.plan) do
                local item = row.item
                if Count(s, item) ~= row.after then return false end
                if item == CRYSTAL then
                    if data.WorkMaterials ~= nil and type(data.WorkMaterials) ~= "table" then return false end
                    local wallet = data.WorkMaterials or {}
                    if wallet[item.id] ~= nil then return false end
                    wallet[tostring(item.id)] = row.after
                    data.WorkMaterials = wallet
                else
                    if data.PlayerBackpack ~= nil and type(data.PlayerBackpack) ~= "table" then return false end
                    local bag = data.PlayerBackpack or {}
                    bag[tostring(item.id)] = nil
                    bag[item.id] = row.after
                    data.PlayerBackpack = bag
                end
            end
        end
        data[KIT_FIELD] = { UID = s.uid, Seq = seq, Action = s.action, Pending = pending,
            Initialized = s.initialized or (not pending and s.action == "Start") }
        return true
    end, true)
    if ok ~= true then return false end
    local saved = ReadKitArchive(s)
    local stamp = saved and saved[KIT_FIELD]
    if type(stamp) ~= "table" or stamp.UID ~= s.uid or stamp.Seq ~= seq
        or stamp.Action ~= s.action or stamp.Pending ~= pending
        or stamp.Initialized ~= (s.initialized or (not pending and s.action == "Start")) then return false end
    if not pending then
        for _, row in ipairs(s.plan) do
            local id = row.item.id
            local ledger = saved[row.item == CRYSTAL and "WorkMaterials" or "PlayerBackpack"]
            if type(ledger) ~= "table" or (ledger[id] or ledger[tostring(id)]) ~= row.after then return false end
        end
    end
    return true
end

local function StockLine(s, data, stamp)
    if not BagReady(s) then return false, "背包还未就绪，请等待角色加载完成" end
    local parts = {}
    local status = stamp and (stamp.Pending and "待核对" or (stamp.Initialized and "已初始化" or "未初始化")) or "未初始化"
    for _, item in ipairs(PRESETS.Start) do
        local n = Count(s, item)
        parts[#parts + 1] = item.name .. (ValidCount(n) and tostring(n) or "待同步")
    end
    return true, tostring(s.uid) .. " · " .. status .. "：" .. table.concat(parts, "，")
end

local function Supply(s, data, stamp)
    if s.action == "Start" and s.initialized then return false, "本档已初始化；消耗后请分别点补足" end
    if not BagReady(s) then return false, "请等待背包恢复完成" end
    local capacity = require("Script.Common.Utils.BackpackCapacityHelper")
    s.serial = (stamp and stamp.Seq or 0) + 1
    s.plan = {}
    for _, item in ipairs(PRESETS[s.action]) do
        if not Registered(item) then return false, item.name .. "注册不符，请核对物品表" end
        local n = Count(s, item)
        if not ValidCount(n) then return false, item.name .. "数量未同步" end
        local ledger = data[item == CRYSTAL and "WorkMaterials" or "PlayerBackpack"]
        if ledger ~= nil and type(ledger) ~= "table" then return false, item.name .. "存档结构异常" end
        if item == CRYSTAL then
            if ledger and (ledger[item.id] ~= nil or (s.pc._Phase2State.WorkMaterials == nil
                and ledger[tostring(item.id)] ~= nil)) then return false, "转生晶石尚未同步" end
        elseif (s.pawn._OfflineMaterialUnknown or {})[item.id]
            or (s.pawn._OfflineMaterialTargets or {})[item.id]
            or ((s.pawn._OfflineMaterialDebt or {})[item.id] or 0) > 0 then
            return false, item.name .. "有离线补发待确认"
        end
        if n < item.target then
            if item ~= CRYSTAL and capacity.CheckGrantBlocked(s.pawn, item.id) ~= false then
                return false, "请先整理背包，未补发"
            end
            s.plan[#s.plan + 1] = { item = item, before = n, after = item.target }
        end
    end
    if #s.plan == 0 and s.action ~= "Start" then return true, "库存已足，未重复发放" end
    if not SaveKit(s, true) then return false, "补给登记未确认，未发放；请先查看测试补给" end
    local parts = {}
    for _, row in ipairs(s.plan) do
        local item, amount = row.item, row.after - row.before
        if not BagReady(s) or Count(s, item) ~= row.before then
            return false, "背包或会话已改变，补给待核对，请勿重领"
        end
        local ok
        if item == CRYSTAL then
            ok = require("Script.Common.Utils.Phase2ArchiveHelper").ChangeWorkMaterial(s.pc, item.id, amount)
        else
            local added, code
            ok, added, code = capacity.TryAddItem(s.pawn, item.id, amount, "PIETestSupply")
            ok = ok == true and added == amount and code == "Granted"
        end
        if not ok or Count(s, item) ~= row.after then
            return false, item.name .. "未全额确认，已暂停，请查看补给并核对"
        end
        parts[#parts + 1] = item.name .. "+" .. tostring(amount)
    end
    if not SaveKit(s, false) then return false, "到账后存档未确认，请查看补给，勿重复领取" end
    return true, (#parts == 0 and "库存已足，已完成初始化" or table.concat(parts, "，"))
end

-- 初始化按钮的等级部分只对独立 PIE 测试槽开放。沿用 GM/读档/登录代际门禁，
-- 不从参数取 UID 或目标值；道具的限领标记不作为等级初始化凭据。
local TEST_PET_UID, TEST_PET_LEVEL = 10002, 10000000000

local function PetTestReady(s, xp)
    local pc = s.pc
    return s.uid == TEST_PET_UID and BagReady(s) and pc:IsPetArchiveReady() == true
        and pc._PlayerArchiveTrusted == true and pc._ArchiveBootstrapUnverified ~= true
        and tonumber(pc._PlayerArchiveTrustedUID) == s.uid and pc._PlayerArchiveTrustedToken == s.ctx.SessionToken
        and xp.GetSessionToken(pc) == s.ctx.SessionToken and s.ctx.Detail ~= "shape_normalized"
        and UGCGameSystem.GetPlayerControllerByPlayerPawn(s.pawn) == pc
        and type(pc._LoadedPetDataSnapshot) == "table"
end

local function BoundPet(s, xp, row)
    local pet, entry = row.pet, row.entry
    local rec = s.pc.PetDataStrct[row.slot]
    return entry.Controller == s.pc and entry.Actor == pet and entry.Slot == row.slot
        and rec and rec.PetActor == pet and entry.Record and entry.Record.PetActor == pet
        and UGCObjectUtility.IsObjectValid(pet) and pet:HasAuthority() == true
        and UGCActorComponentUtility.GetOwner(pet) == s.pawn and xp.IsRegistered(s.pc, pet)
        and require("Script.Common.Utils.PetPersist").CanMutate(pet)
end

-- 先对齐原档、仓库/出战共用的 Actor 列表和会话内权威槽。重名宠不可按名字匹配。
local function PlanPets(s, xp, data)
    local pc = s.pc
    if not PetTestReady(s, xp) then return nil, "宠物档未就绪" end
    local entries = xp.GetProgressEntries(pc) or {}
    local actors, origins, rows = {}, {}, {}
    if not pc.PetDataArr or not pc.PetDataStrct or #pc.PetDataArr ~= #entries
        or #pc.PetDataStrct ~= #entries then return nil, "宠物列表未同步" end
    for i = 1, #pc.PetDataArr do
        local actor = pc.PetDataArr[i]
        if not actor or actors[actor] then return nil, "宠物列表重复或缺失" end
        actors[actor] = true
    end
    for _, entry in ipairs(entries) do
        local pet, slot, origin = entry.Actor, entry.Slot, entry.OriginIndex
        if not actors[pet] or not ValidCount(slot) or slot < 1 or slot > #entries or rows[slot] then
            return nil, "宠物槽位未同步"
        end
        actors[pet] = nil
        if origin ~= nil then
            -- 本局新宠首次快照后会被分配原档序号，但不会补进登录时的快照。
            if not ValidCount(origin) or origin < 1 or origin > #entries or origins[origin] then
                return nil, "宠物来源不符"
            end
            origins[origin] = true
        end
        local row = { entry = entry, pet = pet, slot = slot }
        if not BoundPet(s, xp, row) then return nil, "宠物归属未确认" end
        rows[slot] = row
    end
    for i = 1, math.max(#pc._LoadedPetDataSnapshot, #(data.PetData or {})) do
        if not origins[i] then return nil, "还有宠物未加载" end
    end
    return rows
end

-- 使用与转生相同的绝对计划，每宠一次，不累计百亿级的经验、不触发逐级奖励。
-- 经验上限以 Lua 权威值为准；Actor 的 EXPMax 是 float 投影，不能拿它覆盖精确值。
local function FloatMatches(value, exact)
    return type(value) == "number" and math.abs(value - exact) <= exact / 16777216
end

local function SetTestPet(s, xp, row)
    if not PetTestReady(s, xp) or not BoundPet(s, xp, row) then return false end
    local pc, pet = s.pc, row.pet
    local level, exp, cap, found = xp.GetSnapshotBySlot(pc, row.slot)
    local read = UGCAttributeSystem.GetGameAttributeValue
    if not found or not ValidCount(level) or level < 1 or level ~= row.entry.Level
        or not (exp >= 0 and exp < math.huge and cap > 0 and cap < math.huge) then return false end
    if level >= TEST_PET_LEVEL then
        -- 不降级、不清已达标宠物的剩余经验；上次投影未成功时允许重试同步。
        if FloatMatches(read(pet, "Level"), level) and read(pet, "Level") >= TEST_PET_LEVEL
            and FloatMatches(read(pet, "Experience"), exp) and FloatMatches(read(pet, "EXPMax"), cap) then return true end
        if level > TEST_PET_LEVEL then return false end
    end

    local before = { Slot = row.slot, Level = level, Experience = exp, ExpMax = cap,
        CharmValue = read(pet, "CharmValue"), WorkingLevel = read(pet, "WorkingLevel"),
        Size = read(pet, "Size"), Reducing = read(pet, "Reducing") }
    if not (before.CharmValue and before.WorkingLevel and before.Size and before.Reducing) then return false end
    local key = tostring(pet)
    local high = pc.PetCharmLevelState and pc.PetCharmLevelState[key]
    -- 百亿级时三个成长属性均已达到项目蓝图各自的投影上限，不能传入五亿倍体型。
    local target = { Slot = row.slot, Level = TEST_PET_LEVEL, Experience = level == TEST_PET_LEVEL and exp or 0,
        ExpMax = xp.GetRequiredExp(TEST_PET_LEVEL), CharmValue = 100000000, WorkingLevel = 10, Size = 5, Reducing = 0 }
    local function project(plan)
        if not PetTestReady(s, xp) or not BoundPet(s, xp, row)
            or not xp.ApplyExperiencePlan(pc, plan, s.ctx.SessionToken) then return false end
        if not PetTestReady(s, xp) or not BoundPet(s, xp, row) then return false end
        local lv, left, threshold, bound = xp.GetSnapshotBySlot(pc, row.slot)
        local rec = row.entry.Record
        return bound and lv == plan.Level and left == plan.Experience and threshold == plan.ExpMax
            and rec.Level == lv and rec.Experience == left and rec.EXPMax == threshold
            and FloatMatches(read(pet, "Level"), lv) and FloatMatches(read(pet, "Experience"), left)
            and FloatMatches(read(pet, "EXPMax"), threshold)
    end
    local ok, applied = pcall(project, target)
    if ok and applied then
        if high and high > TEST_PET_LEVEL then pc.PetCharmLevelState[key] = high end
        return true
    end
    -- 失败只回退当前宠物，不碰已切换的会话或已换主的 Actor。先前成功的宠物可安全跳过。
    local restored, verified = pcall(project, before)
    if restored and verified and pc.PetCharmLevelState then pc.PetCharmLevelState[key] = high end
    ugcprint("【测试补给】宠物槽 " .. row.slot .. " 等级未确认；回退" .. ((restored and verified) and "成功" or "待核对"))
    return false
end

local function StartTestSupply(s, data, stamp)
    if s.uid ~= TEST_PET_UID then return Supply(s, data, stamp) end
    local xp = require("Script.gamemode.ExpLevelUp")
    local rows, reason = PlanPets(s, xp, data)
    if not rows then return false, reason .. "，本次未初始化" end
    if not s.initialized then
        local ok, msg = Supply(s, data, stamp)
        if not ok then return false, msg .. "；宠物等级未改" end
    end
    local prefix = s.initialized and "道具未重发；" or "道具已初始化；"
    if #rows == 0 then return true, prefix .. "暂无宠物，获得后可再点" end
    for i, row in ipairs(rows) do
        local ok, confirmed = pcall(SetTestPet, s, xp, row)
        if not ok or not confirmed then
            return false, prefix .. "已确认 " .. (i - 1) .. "/" .. #rows .. " 只，第 " .. i .. " 槽待核对"
        end
    end
    if not PetTestReady(s, xp) or #s.pc.PetDataStrct ~= #rows or #s.pc.PetDataArr ~= #rows then
        return false, prefix .. "宠物列表已变，请核对"
    end
    return true, prefix .. #rows .. " 只宠物均已达 100 亿级"
end

local function TestTitle(s, data, param)
    local cfg = require("Script.Common.Utils.TitleConfig")
    local key = type(param) == "string" and param:match("^%s*(.-)%s*$") or ""
    if key == "" then return false, "填写称号全名或 Key，例如 图鉴达人 / Dex_5" end
    local entry = cfg.Get(key)
    if not entry then
        for _, row in ipairs(cfg.LIST) do
            if row.Name == key then
                if entry then return false, "存在同名称号，请输入 Key" end
                entry = row
            end
        end
    end
    if not entry then return false, "没有这个称号，请检查全名或 Key" end
    if entry.Dynamic then return false, "排行榜称号随名次生效，不可永久发放" end
    local titles = require("Script.Common.Utils.TitleSystem")
    local state = data.TitleState
    if s.ctx.Detail == "shape_normalized" or (state ~= nil and
        (type(state) ~= "table" or type(state.Unlocked) ~= "table")) then
        return false, "称号存档形态不一致，未改动"
    end
    if not Current(s) or titles.RegisterPool(s.pc) ~= true then return false, "称号池尚未就绪" end
    -- 原系统保存整份称号快照。池内缺少任何已有称号都不能继续，防止覆盖已有进度。
    for owned, value in pairs(state and state.Unlocked or {}) do
        if value ~= true or not cfg.Get(owned) or not titles.IsPermanentUnlocked(s.pc, owned) then
            return false, "已解锁称号与存档不一致，请重新加载"
        end
    end
    if titles.IsPermanentUnlocked(s.pc, entry.Key) then return true, "已拥有：" .. entry.Name end
    if not Current(s) or titles.Unlock(s.pc, entry.Key) ~= true then return false, "称号未能确认解锁" end
    local saved = ReadKitArchive(s)
    local verified = saved and saved.TitleState and saved.TitleState.Unlocked
    if not verified or verified[entry.Key] ~= true then return false, "称号写入待核对，请勿重复操作" end
    return true, "已解锁「" .. entry.Name .. "」，请重新打开称号页"
end

local function TestAllTitles(s, data)
    local cfg = require("Script.Common.Utils.TitleConfig")
    local titles = require("Script.Common.Utils.TitleSystem")
    local function ValidState(state)
        return state == nil or (type(state) == "table" and type(state.Unlocked) == "table")
    end
    if s.ctx.Detail == "shape_normalized" or not ValidState(data.TitleState) then
        return false, "称号存档形态不一致，未改动"
    end
    -- 一次合并永久称号，保留佩戴和其他字段。动态称号只在当前控制器上模拟。
    local missing = false
    for _, entry in ipairs(cfg.LIST) do
        if not entry.Dynamic and (not data.TitleState or data.TitleState.Unlocked[entry.Key] ~= true) then
            missing = true
            break
        end
    end
    if missing then
        local ok = s.store.UpdatePlayerArchive(s.pc, titles.SAVE_REASON, function(latest, uid)
            if tonumber(uid) ~= s.uid or not Current(s) or not ValidState(latest.TitleState) then return false end
            local state = latest.TitleState or { Unlocked = {}, Wearing = "" }
            for _, entry in ipairs(cfg.LIST) do
                if not entry.Dynamic then state.Unlocked[entry.Key] = true end
            end
            latest.TitleState = state
            return true
        end, true)
        if ok ~= true then return false, "全部称号写档失败" end
        data = ReadKitArchive(s)
    end
    local unlocked = data and data.TitleState and data.TitleState.Unlocked
    for _, entry in ipairs(cfg.LIST) do
        if not entry.Dynamic and (not unlocked or unlocked[entry.Key] ~= true) then
            return false, "称号写入待核对：" .. entry.Name
        end
    end
    if not Current(s) then return false, "角色会话已改变" end
    s.pc._PIETestAllTitlesUID = s.uid
    if not titles.RefreshDynamic(s.pc, {}, {}) then return false, "称号刷新失败" end
    for _, entry in ipairs(cfg.LIST) do
        if not titles.IsUnlocked(s.pc, entry.Key) then return false, "称号未生效：" .. entry.Name end
    end
    return true, "已解锁全部 " .. tostring(#cfg.LIST) .. " 个称号，榜单称号仅本局有效，请重新打开称号页"
end

local function RunTestCommand(pc, action, param)
    local uid = pc and tonumber(UGCGameSystem.GetUIDByPlayerController(pc))
    if not Authorized(pc, uid) then return false, "仅限已完成读档的本地 PIE 授权 GM 本人" end
    if action == "LoginDays" then
        local raw = tostring(param or ""):match("^%s*(%d+)%s*$")
        local days = tonumber(raw)
        if not days or days > 2147483647 then return false, "请输入非负整数天数" end
        local state, reason = require("Script.Common.Utils.TaskCenterServer").Current(pc)
        if not state then
            return false, reason == "period" and "请先恢复真实时间" or "任务存档未就绪"
        end
        local before = state.loginDays
        state.loginDays = days
        return true, "累计登录 "..before.." → "..days.." 天，重新打开任务中心查看"
    end
    local s = { pc = pc, uid = uid, action = action, store = require("Script.gamemode.ControllerExitGame") }
    local data = ReadKitArchive(s)
    if not data then return false, "存档尚未确认；新测试档请先正常保存并重进" end
    if action == "AllTitles" then return TestAllTitles(s, data) end
    local stamp = data[KIT_FIELD]
    if stamp ~= nil and (type(stamp) ~= "table" or stamp.UID ~= s.uid or not ValidCount(stamp.Seq)
        or stamp.Seq < 1 or type(stamp.Initialized) ~= "boolean" or type(stamp.Pending) ~= "boolean") then
        return false, "测试补给记录异常，已停止"
    end
    s.pawn = Context.GetPlayerPawnByPC(pc)
    if action == "Status" then return StockLine(s, data, stamp) end
    if stamp and stamp.Pending then return false, "上次补给待核对，请先查看测试补给，禁止重发" end
    if action == "Title" then return TestTitle(s, data, param) end
    s.initialized = stamp ~= nil and stamp.Initialized == true
    if action == "Start" then return StartTestSupply(s, data, stamp) end
    return Supply(s, data, stamp)
end

local function TestCommand(pc, action, param)
    if kitBusy then return false, "正在处理，请勿连点" end
    kitBusy = true
    local executed, success, msg = pcall(RunTestCommand, pc, action, param)
    kitBusy = false
    if not executed then success, msg = false, "测试补给校验或执行异常，请查看数量，勿重复操作" end
    pcall(function()
        if UGCGameSystem.IsServer() and UGCGameSystem.IsUGCPIE() and pc then
            ugcprint("【测试补给】" .. action .. "：" .. msg)
            UGCWidgetManagerSystem.ShowTipsUIByServer(msg, pc)
        end
    end)
    return success, msg
end

function ItemCommands.S_PIETestSupplyStatus(self, param, PC) return TestCommand(PC, "Status") end
function ItemCommands.S_PIETestSupplyStart(self, param, PC) return TestCommand(PC, "Start") end
function ItemCommands.S_PIETestSupplyWash(self, param, PC) return TestCommand(PC, "Wash") end
function ItemCommands.S_PIETestSupplyEntry(self, param, PC) return TestCommand(PC, "Entry") end
function ItemCommands.S_PIETestSupplyReborn(self, param, PC) return TestCommand(PC, "Reborn") end
function ItemCommands.S_PIETestGrantTitle(self, param, PC) return TestCommand(PC, "Title", param) end

function ItemCommands.S_PIETestUnlockAllTitles(self, param, PC) return TestCommand(PC, "AllTitles") end

function ItemCommands.S_PIETestSetLoginDays(self, param, PC)
    return TestCommand(PC, "LoginDays", param)
end

return ItemCommands
