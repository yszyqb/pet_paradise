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

return ItemCommands
