-- 玩家动作的提交点是单次整档写入 + 同批次内容读回。引擎没有跨背包/存档事务。
-- 运行态只投影确认后的绝对值；未确认时复用本次记录，不重抽、不重扣、不补发。
local Transaction = {}
local store = require("Script.gamemode.ControllerExitGame")
local xp = require("Script.gamemode.ExpLevelUp")
local bag = require("Script.Common.Utils.BackpackArchiveHelper")
local kinds = {Affix=true, Rebirth=true, DexTitleBundle=true}
local function current(ctx)
    local pc = ctx.pc
    return pc and pc:HasAuthority() and pc._PlayerArchiveLoaded == true
        and tostring(UGCGameSystem.GetUIDByPlayerController(pc)) == tostring(ctx.uid)
        and xp.GetSessionToken(pc) == ctx.token and pc._PendingArchiveLoginGeneration == ctx.generation
        and UGCGameSystem.GetPlayerPawnByPlayerController(pc) == ctx.pawn
        and ctx.pawn:HasAuthority()
end

-- 不在这里使用时间或客户端事件生成交易参数。调用方给出服务端校验后的稳定 ID。
local function prepare(ctx, costs, build, data)
    if not current(ctx) then return nil, nil, "OwnerChanged" end
    local ok, reason = store.BuildPetActionSnapshot(data, ctx.pc, ctx.pawn, ctx.uid)
    if not ok then return nil, nil, reason end
    local staged, why = build(data, ctx)
    if staged ~= true then return nil, nil, why or "Rejected" end
    local planned, detail = bag.StagePetDebits(data, ctx.pc, ctx.pawn, costs)
    if planned ~= true then return nil, nil, detail end
    if not current(ctx) or ctx.pc._ArchiveExitStarted then return nil, nil, "OwnerChanged" end
    return data, {}, ctx.kind
end

local function advance(ctx, op, finalizing, roundToken)
    if not current(ctx) or op.Controller ~= ctx.pc or op.Token ~= ctx.token then return false end
    if ctx.pc._ArchiveExitStarted and not finalizing then return false end
    ctx.finalizing = finalizing == true
    local ok, why, data = store.AdvanceArchiveOperation(ctx.pc, op.OperationID, ctx.token, roundToken)
    ctx.last = why
    if not ok then
        -- 只允许释放从未提交的预备记录，或平台明确拒绝且再次读回仍为原档的记录。
        if store.CancelRejectedPetAction(op, why) then ctx.rejected = why end
        return false
    end
    if not current(ctx) or type(data) ~= "table" then return false end
    -- 即使投影尚未成功，新读档也不得退回已确认操作之前的批次。
    ctx.pc._PetArchiveFence = op.BatchId
    if not bag.ProjectPetDebits(data, ctx.pc, ctx.pawn, ctx.attempted) then
        ctx.last = "InventoryUnverified"
        return false
    end
    if not current(ctx) then return false end
    if ctx.projected ~= true then
        if ctx.apply(ctx, data) ~= true then ctx.last = "ApplyPending"; return false end
        ctx.projected = true
    end
    if not current(ctx) or not store.MarkArchiveOperationApplied(ctx.pc, op.OperationID, ctx.token) then
        return false
    end
    local done = ctx.done
    ctx.done, ctx.apply, op.PetBase = nil, nil, nil
    if done and not ctx.finalizing then
        local sent, err = pcall(done, ctx, data)
        if not sent then ugcprint("【PetAction】回执异常，已确认操作不重放: " .. tostring(err)) end
    end
    return true
end

-- 此处每个计时器只读取同一已提交草案，不创建任何新交易。
local function poll(ctx, op)
    if ctx.queued or ctx.polls >= 5 or not UGCGameSystem.SetTimer then return end
    ctx.queued, ctx.polls = true, ctx.polls + 1
    local ok = pcall(UGCGameSystem.SetTimer, ctx.pc, function()
        ctx.queued = false
        local safe, valid = pcall(current,ctx)
        if op.State ~= "Applied" and not ctx.rejected and safe and valid and not ctx.pc._ArchiveExitStarted then
            Transaction.Resume(ctx.pc, op, false)
        end
    end, 1, false)
    if not ok then ctx.queued = false end
end

function Transaction.Resume(pc, op, finalizing, roundToken)
    local ctx = op and op.PetContext
    if not ctx or ctx.pc ~= pc or ctx.busy then return false, "Pending" end
    if op.State == "Applied" then return true, "Applied", ctx end
    if ctx.rejected then return false, ctx.rejected end
    ctx.busy = true
    local called, ok = pcall(advance, ctx, op, finalizing, roundToken)
    ctx.busy = false
    if called and ok then return true, "Applied", ctx end
    if ctx.rejected then return false, ctx.rejected end
    if not called then ctx.last = tostring(ok) end
    ugcprint("【PetAction】等待复核: " .. tostring(op.BatchId) .. " " .. tostring(ctx.last))
    if not finalizing then poll(ctx, op) end
    return false, "Pending", ctx
end

function Transaction.Run(pc, kind, id, costs, build, apply, token, done)
    if not kinds[kind] or type(id) ~= "string" or id == "" or type(build) ~= "function"
        or type(apply) ~= "function" or type(costs) ~= "table" then return false, "InvalidAction" end
    if not pc or not pc:HasAuthority() or pc._PlayerArchiveLoaded ~= true or pc._ArchiveExitStarted
        or token == nil or xp.GetSessionToken(pc) ~= token then return false, "OwnerChanged" end
    local previous = store.GetArchiveOperation(pc, id)
    if previous then
        if not previous.PetContext or previous.Kind ~= kind or previous.Token ~= token
            or previous.Controller ~= pc then return false, "WrongOperation" end
        return Transaction.Resume(pc, previous, false)
    end
    local blocked, why = store.IsPlayerBusinessBlocked(pc)
    if blocked then return false, why end
    local pawn = UGCGameSystem.GetPlayerPawnByPlayerController(pc)
    local uid = UGCGameSystem.GetUIDByPlayerController(pc)
    if not pawn or not pawn:HasAuthority() or bag.GetRestoreState(pc) ~= "Ready" then return false, "InventoryPending" end
    local checked, ready = pcall(UGCBackpackSystemV2.CheckInitPersistCompleted,pawn)
    if not checked or ready ~= true then return false, "InventoryPending" end
    local ctx = {pc=pc, uid=uid, pawn=pawn, token=token, kind=kind, generation=pc._PendingArchiveLoginGeneration,
        apply=apply, done=done, polls=0, attempted={}}
    local op, code = store.PrepareArchiveOperation(pc, id, kind, function(data)
        return prepare(ctx, costs, build, data)
    end, token, true)
    if not op then return false, code end
    if code ~= "Prepared" then return false, "Pending" end
    ctx.operation, op.PetContext = op, ctx
    return Transaction.Resume(pc, op, false)
end

return Transaction
