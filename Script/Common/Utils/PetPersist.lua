-- PetPersist.lua - 【G0 骨架】宠物扩展数据统一存取
-- 作用：词条 / 转生 / 图鉴 / 抽奖等新系统只调本模块，**不各自修改存档流程**，避免并发冲突。
-- 数据形态：每只宠物一份 table，按字段名存放（如 Entries / Reborn / Codex）。
-- 当前阶段：内存缓存（PIE 可直接验证）。
-- 存档落库接口 MergeIntoArchive / RestoreFromArchive 已预留，**集成阶段由骨架负责人统一挂接**
--   到 ControllerExitGame.SaveAllPlayerArchive 与 PetActorDic.LoadPlayerArchive；
--   各业务系统禁止自行修改这两个文件。

local PetPersist = {}

PetPersist.EXTRA_FIELD = "PetExtra"          -- 存档中每只宠物数据行下的扩展字段名
PetPersist.MAX_LEVEL_FIELD = "MaxLevel"      -- 历史最高等级（转生扣等级后体型不缩水）

local RuntimeCache = {}                       -- key = 宠物稳定标识，value = { [field] = value }

--- 取宠物稳定标识；优先 GetName，失败退化到 tostring（同进程内对象唯一）
--- @param pet userdata 宠物 Actor
--- @return string|nil 稳定标识
local function KeyOf(pet)
    if pet == nil then
        return nil
    end
    local ok, name = pcall(function()
        return pet:GetName()
    end)
    if ok and name ~= nil and tostring(name) ~= "" then
        return tostring(name)
    end
    return tostring(pet)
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
    local data = PetPersist.GetTable(pet, true)
    if data == nil then
        return false
    end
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

--- 读档后：把存档行里的扩展数据绑定到刚创建 / 恢复的宠物 Actor
--- @param archiveRow table 存档中的宠物数据行（含 PetExtra 字段）
--- @param pet userdata 宠物 Actor
--- @return boolean 是否绑定成功
function PetPersist.BindFromArchiveRow(archiveRow, pet)
    if type(archiveRow) ~= "table" or pet == nil then
        return false
    end
    local extra = archiveRow[PetPersist.EXTRA_FIELD]
    if type(extra) ~= "table" then
        return false
    end
    local key = KeyOf(pet)
    if key == nil then
        return false
    end
    RuntimeCache[key] = DeepCopy(extra)
    return true
end

--- 存档前：把内存缓存写进宠物数据行（集成阶段挂到 SaveAllPlayerArchive）
--- 注意：当前为空实现，等集成时按 PetData 行的稳定标识补齐映射。
--- @param petDataArray table 存档中的宠物数据数组
--- @return boolean 是否执行成功
function PetPersist.MergeIntoArchive(petDataArray)
    if type(petDataArray) ~= "table" then
        return false
    end
    return true
end

--- 读档后：从宠物数据行恢复内存缓存（集成阶段挂到 LoadPlayerArchive）
--- 注意：当前为空实现，等集成时按 PetData 行的稳定标识补齐映射。
--- @param petDataArray table 存档中的宠物数据数组
--- @return boolean 是否执行成功
function PetPersist.RestoreFromArchive(petDataArray)
    if type(petDataArray) ~= "table" then
        return false
    end
    return true
end

return PetPersist
