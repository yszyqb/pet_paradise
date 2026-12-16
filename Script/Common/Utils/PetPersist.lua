-- PetPersist.lua - 【G0 骨架】宠物扩展数据统一存取
-- 作用：词条 / 转生 / 图鉴 / 抽奖等新系统只调本模块，**不各自修改存档流程**，避免并发冲突。
-- 数据形态：每只宠物一份 table，按字段名存放（如 Entries / Reborn / Codex）。
-- 读档时按可信 PetData 行绑定真实 Actor；存档只投影进权威快照，不直接写平台。
-- 同名、同路径、同仓位显示顺序均不是身份。卸载中的状态仅由本会话的权威条目接续。

local PetPersist = {}

PetPersist.EXTRA_FIELD = "PetExtra"          -- 存档中每只宠物数据行下的扩展字段名
PetPersist.MAX_LEVEL_FIELD = "MaxLevel"      -- 历史最高等级（转生扣等级后体型不缩水）

local RuntimeCache = setmetatable({}, {__mode="k"}) -- Actor -> 扩展值
local Touched = setmetatable({}, {__mode="k"}) -- 修改过的字段，包括显式清空
local Detached = setmetatable({}, {__mode="k"}) -- 权威 entry -> 离场前的扩展值

local Protected = setmetatable({}, {__mode="k"}) -- 未识别的旧档格式只读，避免扣费后无法保存

local function KeyOf(pet)
    if type(pet) == "userdata" or type(pet) == "table" then return pet end
end

--- 取（或创建）某宠物的扩展数据表
--- @param pet userdata 宠物 Actor
--- @param create boolean 不存在时是否创建
--- @return table|nil 扩展数据表
function PetPersist.GetTable(pet, create)
    local key = KeyOf(pet)
    if key == nil then
        return nil
    end
    local data = RuntimeCache[key]
    if data == nil and create then
        data = {}
        RuntimeCache[key] = data
    end
    return data
end

--- 写入一个扩展字段
--- @param pet userdata 宠物 Actor
--- @param field string 字段名
--- @param value any 字段值
--- @return boolean 是否写入成功
function PetPersist.Set(pet, field, value)
    if field == nil then
        return false
    end
    if Protected[pet] then return false end
    local data = PetPersist.GetTable(pet, true)
    if data == nil then
        return false
    end
    local changes = Touched[data] or {}
    changes[field] = true
    Touched[data] = changes
    data[field] = value
    return true
end

--- 读取一个扩展字段
--- @param pet userdata 宠物 Actor
--- @param field string 字段名
--- @param default any 缺省值
--- @return any 字段值或缺省值
function PetPersist.Get(pet, field, default)
    local data = PetPersist.GetTable(pet, false)
    if data == nil or field == nil then
        return default
    end
    local value = data[field]
    if value == nil then
        return default
    end
    return value
end

--- 记录历史最高等级（只增不减）
--- @param pet userdata 宠物 Actor
--- @param level number 当前等级
--- @return number 更新后的历史最高等级
function PetPersist.SetMaxLevel(pet, level)
    local current = tonumber(PetPersist.Get(pet, PetPersist.MAX_LEVEL_FIELD, 0)) or 0
    local incoming = tonumber(level) or 0
    if incoming > current then
        PetPersist.Set(pet, PetPersist.MAX_LEVEL_FIELD, incoming)
        return incoming
    end
    return current
end

--- 读取历史最高等级
--- @param pet userdata 宠物 Actor
--- @return number 历史最高等级（无记录时返回 0）
function PetPersist.GetMaxLevel(pet)
    return tonumber(PetPersist.Get(pet, PetPersist.MAX_LEVEL_FIELD, 0)) or 0
end

--- 宠物销毁时清理缓存，避免长期对局内存累积
--- @param pet userdata 宠物 Actor
function PetPersist.Clear(pet)
    local key = KeyOf(pet)
    if key ~= nil then
        RuntimeCache[key] = nil
    end
end

--- 深拷贝（table / 基础类型），用于存档导出，避免外部改动污染运行时缓存
--- @param value any 待拷贝值
--- @return any 拷贝结果
local function DeepCopy(value)
    if type(value) ~= "table" then
        return value
    end
    local copy = {}
    for key, subValue in pairs(value) do
        copy[key] = DeepCopy(subValue)
    end
    return copy
end

--- 存档前：导出某宠物的扩展数据副本（无数据返回 nil，调用方保留旧存档字段）
--- @param pet userdata 宠物 Actor
--- @return table|nil 可直接写入存档的副本
function PetPersist.Export(pet)
    local data = PetPersist.GetTable(pet, false)
    if data == nil then
        return nil
    end
    return DeepCopy(data)
end

local function count(v)
    local n = tonumber(v)
    if not n or n ~= n or n < 0 or n == math.huge then return 0 end
    return math.floor(n)
end

--- 兼容旧档 RebirthLevel 和既有 PetExtra.RebornCount。有效值按只增不减读取。
function PetPersist.ReadRebirth(row)
    if type(row) ~= "table" then return 0 end
    local extra = row[PetPersist.EXTRA_FIELD]
    return math.max(count(row.RebirthLevel), type(extra) == "table" and count(extra.RebornCount) or 0)
end

--- 只接受已验证的精确行和本次创建的 Actor。旧档缺扩展时仅初始化内存，不写档。
function PetPersist.BindFromArchiveRow(row, pet)
    local key = KeyOf(pet)
    if not key or type(row) ~= "table" then return false end
    local source = row[PetPersist.EXTRA_FIELD]
    local data = type(source) == "table" and DeepCopy(source) or {}
    local function valid(v)
        return v == nil or (tonumber(v) ~= nil and tonumber(v) == count(v))
    end
    Protected[key] = ((source ~= nil and type(source) ~= "table")
        or not valid(row.RebirthLevel) or not valid(data.RebornCount)) or nil
    local n = PetPersist.ReadRebirth(row)
    if n > 0 or data.RebornCount ~= nil then data.RebornCount = n end
    RuntimeCache[key] = data
    return true
end

function PetPersist.CanMutate(pet)
    return KeyOf(pet) ~= nil and not Protected[pet]
end

--- Actor 先于最终快照销毁时保留准确 entry 的数据，不写 UStruct 或任意同名 Actor。
function PetPersist.Detach(entry, actor)
    if entry and entry.Actor == actor and KeyOf(actor) then
        Detached[entry] = RuntimeCache[actor]
        RuntimeCache[actor] = nil
    end
end

--- 仅修改调用方正在构造的纯 Lua 存档行。精确回填已修改字段，保留旧档的未知扩展。
function PetPersist.ProjectRow(target, oldRow, actor, entry)
    if type(target) ~= "table" then return false end
    if entry and actor and entry.Actor and entry.Actor ~= actor then return false end
    local source = type(oldRow) == "table" and oldRow or target
    local extra = source[PetPersist.EXTRA_FIELD]
    local data = actor and RuntimeCache[actor] or (not actor and entry and Detached[entry])
    local changes = data and Touched[data]
    if changes and extra ~= nil and type(extra) ~= "table" then return false end
    local saved = DeepCopy(extra)
    if changes then
        saved = saved or {}
        for field in pairs(changes) do saved[field] = DeepCopy(data[field]) end
    end
    local n = math.max(count(target.RebirthLevel), PetPersist.ReadRebirth(source),
        data and count(data.RebornCount) or 0)
    if n > 0 or target.RebirthLevel ~= nil then target.RebirthLevel = n end
    if changes and changes.RebornCount and type(saved) == "table" then saved.RebornCount = n end
    if source.RebirthLevel ~= nil and tonumber(source.RebirthLevel) ~= count(source.RebirthLevel) then
        target.RebirthLevel = DeepCopy(source.RebirthLevel)
    end
    target[PetPersist.EXTRA_FIELD] = saved
    return true
end

-- 无显式 Actor 关系绝不按名字或数组顺序猜。整组先检查，失败不写半组。
local function resolveRows(rows, actors)
    if type(rows) ~= "table" or (actors ~= nil and type(actors) ~= "table") then return nil end
    local pairsBySlot, seen, size = {}, {}, 0
    for i,row in pairs(rows) do
        if type(i) ~= "number" or i < 1 or i ~= math.floor(i) or type(row) ~= "table" then return nil end
        local actor = row.PetActor or row.Actor or (actors and actors[i])
        if not KeyOf(actor) or seen[actor] or (actors and actors[i] ~= actor) then return nil end
        if row.Actor and row.PetActor and row.Actor ~= row.PetActor then return nil end
        pairsBySlot[i], seen[actor], size = actor, true, size + 1
    end
    for i=1,size do if not pairsBySlot[i] then return nil end end
    return pairsBySlot
end

function PetPersist.MergeIntoArchive(rows, actors)
    local mapped = resolveRows(rows, actors)
    if not mapped then return false end
    local nextRows = {}
    for i,actor in ipairs(mapped) do
        nextRows[i] = { RebirthLevel = rows[i].RebirthLevel }
        if not PetPersist.ProjectRow(nextRows[i],rows[i],actor) then return false end
    end
    for i,v in ipairs(nextRows) do
        rows[i][PetPersist.EXTRA_FIELD] = v[PetPersist.EXTRA_FIELD]
        rows[i].RebirthLevel = v.RebirthLevel
    end
    return true
end

function PetPersist.RestoreFromArchive(rows, actors)
    local mapped = resolveRows(rows, actors)
    if not mapped then return false end
    for i,actor in ipairs(mapped) do PetPersist.BindFromArchiveRow(rows[i],actor) end
    return true
end

return PetPersist
