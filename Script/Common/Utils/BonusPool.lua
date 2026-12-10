-- BonusPool.lua - 【P1 加算池】v5 策划唯一口径
-- 公式：最终收益 = 基础 × 宠物自身倍率 × (1 + 账号池 + 单宠池) × 转生独立乘区
--   账号池（Account）：神宠圣殿 6 光环（16 页）、称号收集属性（20 页）
--   单宠池（Pet）：宠物档次固有加成（23 页）、星魂（16 页）、词条（12 页）
--   转生乘区：由 RebornSystem 注册 provider 提供，1.2x~30x，与两个池相乘（不是相加）
-- 约定：
--   1. 各业务系统**只往池里写**，禁止再改 WorkGold / 直接改收益。
--   2. 写入用「来源键」幂等：同一来源重复 Set 只覆盖自己那条，不会越加越多。
--   3. 全部是纯内存表；登录/进局后由各系统重新注册（状态本身存在 PetPersist / 存档里）。
--   4. 本模块不 require 任何业务模块，避免循环依赖。

local BonusPool = {}

-- 加算池分类（百分比用小数：0.05 = +5%）
BonusPool.CAT = {
    Gold = "Gold",                     -- 金币收益
    Exp = "Exp",                       -- 经验收益
    Charm = "Charm",                   -- 魅力
    BoxDamage = "BoxDamage",           -- 攻击惊喜礼盒伤害
    DropRate = "DropRate",             -- 掉落率
    Offline = "Offline",               -- 离线托管收益
    PolishCostReduce = "PolishCostReduce", -- 词条洗练金币消耗减免
    WorkTimeReduce = "WorkTimeReduce",     -- 打工耗时缩减（秒）
    PerfectMul = "PerfectMul",             -- 完美打工倍率加算（x）
    DecayReduce = "DecayReduce",           -- 四维衰减速度降低
    BoostLimitAdd = "BoostLimitAdd",       -- 每日助力次数上限增加（次）
}

local AccountContrib = {}   -- [sourceKey] = { [cat] = value }
local PetContrib = {}       -- [petKey] = { [sourceKey] = { [cat] = value } }
local RebornProvider = nil  -- function(pet, category) -> multiplier(默认 1)

--- 宠物稳定标识
--- @param pet userdata 宠物 Actor
--- @return string|nil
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

--- 数值兜底：非数字或 NaN 一律按 0
--- @param v any
--- @return number
local function Num(v)
    local n = tonumber(v)
    if n == nil or n ~= n then
        return 0
    end
    return n
end

--- 累加一张贡献表里的某个分类
--- @param contrib table 贡献表
--- @param category string 分类
--- @return number 合计
local function SumOf(contrib, category)
    local total = 0
    if type(contrib) ~= "table" then
        return total
    end
    for _, bucket in pairs(contrib) do
        if type(bucket) == "table" then
            total = total + Num(bucket[category])
        end
    end
    return total
end

-- ==================== 账号池 ====================

--- 写入一条账号级贡献（幂等：同 sourceKey 覆盖）
--- @param sourceKey string 来源唯一键，如 "Title:YueKa" / "Temple:1"
--- @param category string 分类
--- @param value number 数值（小数）
function BonusPool.AccountSet(sourceKey, category, value)
    if sourceKey == nil or category == nil then
        return false
    end
    local bucket = AccountContrib[tostring(sourceKey)]
    if bucket == nil then
        bucket = {}
        AccountContrib[tostring(sourceKey)] = bucket
    end
    bucket[tostring(category)] = Num(value)
    return true
end

--- 撤销某个来源的全部账号级贡献
--- @param sourceKey string 来源唯一键
function BonusPool.AccountClear(sourceKey)
    if sourceKey ~= nil then
        AccountContrib[tostring(sourceKey)] = nil
    end
end

--- 取账号池某分类合计
--- @param category string 分类
--- @return number
function BonusPool.AccountGet(category)
    return SumOf(AccountContrib, tostring(category))
end

-- ==================== 单宠池 ====================

--- 写入一条单宠贡献（幂等）
--- @param pet userdata 宠物 Actor
--- @param sourceKey string 来源唯一键，如 "Entry:1" / "Star:3" / "Tier"
--- @param category string 分类
--- @param value number 数值
function BonusPool.PetSet(pet, sourceKey, category, value)
    local pkey = KeyOf(pet)
    if pkey == nil or sourceKey == nil or category == nil then
        return false
    end
    local pets = PetContrib[pkey]
    if pets == nil then
        pets = {}
        PetContrib[pkey] = pets
    end
    local bucket = pets[tostring(sourceKey)]
    if bucket == nil then
        bucket = {}
        pets[tostring(sourceKey)] = bucket
    end
    bucket[tostring(category)] = Num(value)
    return true
end

--- 撤销某宠物某来源的全部贡献
--- @param pet userdata 宠物 Actor
--- @param sourceKey string 来源唯一键
function BonusPool.PetClear(pet, sourceKey)
    local pkey = KeyOf(pet)
    if pkey == nil or sourceKey == nil then
        return
    end
    local pets = PetContrib[pkey]
    if pets ~= nil then
        pets[tostring(sourceKey)] = nil
    end
end

--- 取单宠池某分类合计
--- @param pet userdata 宠物 Actor
--- @param category string 分类
--- @return number
function BonusPool.PetGet(pet, category)
    local pkey = KeyOf(pet)
    if pkey == nil then
        return 0
    end
    return SumOf(PetContrib[pkey], tostring(category))
end

--- 宠物销毁时清空它的池，避免长期对局内存累积
--- @param pet userdata 宠物 Actor
function BonusPool.ClearPet(pet)
    local pkey = KeyOf(pet)
    if pkey ~= nil then
        PetContrib[pkey] = nil
    end
end

-- ==================== 转生独立乘区 ====================

--- 注册转生倍率提供者（由 RebornSystem 在初始化时注册）
--- @param provider function(pet, category) -> number 返回倍率，缺省按 1
function BonusPool.SetRebornProvider(provider)
    RebornProvider = provider
end

--- 取转生乘区倍率
--- @param pet userdata 宠物 Actor
--- @param category string 分类（"Gold" / "Exp" / "CP"）
--- @return number 倍率（无提供者或报错时 1）
function BonusPool.GetRebornMultiplier(pet, category)
    if type(RebornProvider) ~= "function" then
        return 1
    end
    local ok, mul = pcall(RebornProvider, pet, category)
    if not ok then
        return 1
    end
    local n = tonumber(mul)
    if n == nil or n <= 0 then
        return 1
    end
    return n
end

-- ==================== 结算入口 ====================

--- 应用金币加成：base × (1 + 账号 + 单宠) × 转生
--- @param pet userdata 宠物 Actor
--- @param base number 已含宠物自身倍率的基数
--- @return number
function BonusPool.ApplyGold(pet, base)
    local v = Num(base)
    local addRate = BonusPool.AccountGet(BonusPool.CAT.Gold) + BonusPool.PetGet(pet, BonusPool.CAT.Gold)
    if addRate < -1 then
        addRate = -1 -- 不允许把收益加成算成负数倒扣
    end
    return v * (1 + addRate) * BonusPool.GetRebornMultiplier(pet, BonusPool.CAT.Gold)
end

--- 应用经验加成：base × (1 + 账号 + 单宠) × 转生
--- @param pet userdata 宠物 Actor
--- @param base number 已含宠物自身倍率的基数
--- @return number
function BonusPool.ApplyExp(pet, base)
    local v = Num(base)
    local addRate = BonusPool.AccountGet(BonusPool.CAT.Exp) + BonusPool.PetGet(pet, BonusPool.CAT.Exp)
    if addRate < -1 then
        addRate = -1
    end
    return v * (1 + addRate) * BonusPool.GetRebornMultiplier(pet, BonusPool.CAT.Exp)
end

--- 调试用：打印当前两池内容
--- @param pet userdata|nil 宠物 Actor
function BonusPool.DebugDump(pet)
    local parts = {}
    for _, cat in ipairs({ "Gold", "Exp", "Charm", "BoxDamage", "DropRate", "Offline" }) do
        parts[#parts + 1] = cat .. "=" .. tostring(BonusPool.AccountGet(cat)) ..
            "/" .. tostring(pet and BonusPool.PetGet(pet, cat) or 0)
    end
    ugcprint("【BonusPool】账号/单宠: " .. table.concat(parts, ", "))
end

return BonusPool
