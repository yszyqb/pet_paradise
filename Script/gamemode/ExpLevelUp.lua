local ExpLevelUp = {
    Pet = {},
    Number = 0.0,
    -- 可配置参数定义，参数将显示在Action配置面板
    -- 例：
    -- MyIntParameter = 0
   
}

EXPTable = {
    -- 1→2 至 9→10
    180, 200, 220, 240, 260, 280, 300, 320, 350,
    -- 10→11 (平均 350 和 400)
    375,
    -- 11→12 至 19→20
    400, 440, 480, 520, 560, 600, 640, 680, 720,
    -- 20→21 (平均 720 和 900)
    810,
    -- 21→22 至 29→30
    900, 980, 1060, 1140, 1220, 1300, 1380, 1460, 1540,
    -- 30→31 (平均 1540 和 1800)
    1670,
    -- 31→32 至 39→40
    1800, 1960, 2120, 2280, 2440, 2600, 2760, 2920, 3080,
    -- 40→41 (平均 3080 和 3600)
    3340,
    -- 41→42 至 49→50
    3600, 3900, 4200, 4500, 4800, 5100, 5400, 5700, 6000,
    -- 50→51 (平均 6000 和 8000)
    7000,
    -- 51→52 至 59→60
    8000, 8800, 9600, 10400, 11200, 12000, 12800, 13600, 14400,
    -- 60→61 (平均 14400 和 18000)
    16200,
    -- 61→62 至 69→70
    18000, 19800, 21600, 23400, 25200, 27000, 28800, 30600, 32400,
    -- 70→71 (平均 32400 和 40000)
    36200,
    -- 71→72 至 79→80
    40000, 44000, 48000, 52000, 56000, 60000, 64000, 68000, 72000,
    -- 80→81 (平均 72000 和 90000)
    81000,
    -- 81→82 至 89→90
    90000, 99000, 108000, 117000, 126000, 135000, 144000, 153000, 162000,
    -- 90→91 (平均 162000 和 200000)
    181000,
    -- 91→92 至 98→99，以及 99→100
    200000, 220000, 240000, 260000, 280000, 300000, 320000, 340000, 500000,
}

--- 计算指定等级升到下一级所需经验（唯一权威口径）。
--- 1 级沿用初始化缓存 100；2..99 级沿用原 EXPTable 原索引；100 级及以上线性增长。
--- @param level number 当前等级
--- @return number 升到下一级所需经验
local function GetRequiredExp(level)
    level = math.floor(tonumber(level) or 1)
    if level <= 1 then
        return 100
    end
    if level <= #EXPTable then
        return EXPTable[level]
    end
    return 500000 + 10000 * (level - 99)
end

ExpLevelUp.GetRequiredExp = GetRequiredExp

-- ==================== 服务端权威宠物进度 ====================
-- 经验达到一亿后无法升级的根因有两层：
--   1) Experience/EXPMax 属性上限是 1e8，超过即被属性系统截断；
--   2) float32 在 1e8 附近 ULP 为 8，经验与属性之间来回读写会丢失个位精度。
-- 因此等级/经验/经验上限的唯一权威放在本模块的 Lua number 中，Actor 属性与
-- batch 记录只做投影。任何入口都必须经 ApplyExperience 同端结算，禁止再把
-- 大额经验塞进 SendModeCustomEvent 的 float 参数里。
--
-- 身份规则（本次修复）：
--   * 不新增存档字段，也没有可用持久宠物 ID；权威条目按当前控制器会话内的
--     PetDataStrct 槽位（slot，1 基索引）绑定，Actor 只作会话内发奖索引。
--   * 不按 UE 结构体对象 identity 找权威：Add 与后续索引可能返回不同副本。
--   * slot 只由登记方显式传入或在真正 PetDataStrct 中按 Actor 复用/追加一次，
--     不按相似名称/路径重建。
local ProgressByController = {} -- [controller] = { Token, Entries, Slots = { [slot] = entry }, ByActor = { [actor] = entry } }
local SessionTokens = setmetatable({}, { __mode = "k" }) -- [controller] = 当前 Lua session token
local ReleasedSessions = setmetatable({}, { __mode = "k" }) -- [controller] = 已释放的 session token
local NextSessionToken = 0 -- 单调递增的 session token，保证不复用
local NextRegistrationOrder = 0 -- 进程内单调递增登记序，供新宠稳定追加

--- 判断控制器是否为服务端权威实例。
--- @param controller userdata|nil 玩家控制器
--- @return boolean 是否服务端权威
local function HasAuthority(controller)
    if not controller then
        return false
    end
    local ok, result = pcall(function()
        return controller:HasAuthority()
    end)
    return ok and result == true
end

--- 真实 ReceiveBeginPlay 开启新的 Lua session：分配新 token、作废旧权威并解除释放封禁。
--- 普通回调不得隐式创建 session；只有本函数会激活。
--- @param controller userdata 玩家控制器
--- @return number|nil 新 session token
function ExpLevelUp.BeginSession(controller)
    if not controller then
        return nil
    end
    NextSessionToken = NextSessionToken + 1
    local token = NextSessionToken
    SessionTokens[controller] = token
    ReleasedSessions[controller] = nil
    ProgressByController[controller] = nil
    return token
end

--- 读取控制器当前 session token；未开启 session 时为 nil。
--- @param controller userdata 玩家控制器
--- @return number|nil 当前 session token
function ExpLevelUp.GetSessionToken(controller)
    if not controller then
        return nil
    end
    return SessionTokens[controller]
end

--- 获取控制器权威进度容器；已释放且未开启新 session 的控制器不再重建。
--- @param controller userdata 玩家控制器
--- @param create boolean|nil 不存在时是否创建
--- @return table|nil 进度容器
local function GetControllerProgress(controller, create)
    if not controller then
        return nil
    end
    local bucket = ProgressByController[controller]
    if bucket then
        return bucket
    end
    if create then
        local releasedToken = ReleasedSessions[controller]
        if releasedToken ~= nil and releasedToken == SessionTokens[controller] then
            -- 已释放且会话未重新开始：拒绝旧回调隐式重建权威。
            return nil
        end
        bucket = {
            Token = SessionTokens[controller],
            Entries = {},
            Slots = {},
            ByActor = {},
        }
        ProgressByController[controller] = bucket
        return bucket
    end
    return nil
end

--- 按 slot 或 Actor 查找权威条目；不使用 record 对象 identity。
--- @param controller userdata 玩家控制器
--- @param slot number|nil PetDataStrct 1 基槽位
--- @param actor userdata|nil 宠物 Actor
--- @return table|nil 权威条目
local function FindEntry(controller, slot, actor)
    local bucket = GetControllerProgress(controller, false)
    if not bucket then
        return nil
    end
    if slot ~= nil then
        local bySlot = bucket.Slots[slot]
        if bySlot then
            return bySlot
        end
    end
    if actor ~= nil then
        return bucket.ByActor[actor]
    end
    return nil
end

--- 在当前真正的 PetDataStrct 中按 Actor 查找槽位（值比较，不用对象 identity）。
--- @param controller userdata 玩家控制器
--- @param actor userdata 宠物 Actor
--- @return number|nil 槽位
local function FindSlotByActor(controller, actor)
    local array = controller and controller.PetDataStrct or nil
    if not array then
        return nil
    end
    for index = 1, #array do
        local item = array[index]
        if item and item.PetActor == actor then
            return index
        end
    end
    return nil
end

--- 把记录追加到真正的 PetDataStrct 一次，返回新槽位。
--- @param controller userdata 玩家控制器
--- @param record table 宠物结构记录
--- @return number|nil 新槽位
local function AppendRecord(controller, record)
    local array = controller and controller.PetDataStrct or nil
    if not array then
        return nil
    end
    if array.Add then
        local ok = pcall(function()
            array:Add(record)
        end)
        if not ok then
            return nil
        end
    else
        array[#array + 1] = record
    end
    return #array
end

--- 取得记录应绑定的槽位：先按 Actor 复用已有槽，再追加一次。
--- @param controller userdata 玩家控制器
--- @param record table|nil 稳定宠物记录
--- @param actor userdata 宠物 Actor
--- @return number|nil 槽位
local function EnsureSlot(controller, record, actor)
    local slot = FindSlotByActor(controller, actor)
    if slot then
        return slot
    end
    if record then
        return AppendRecord(controller, record)
    end
    return nil
end

--- 创建一条权威条目，初始值全部来自调用方的精确 Lua number，绝不从 Actor 属性反推。
--- @param controller userdata 玩家控制器
--- @param slot number PetDataStrct 槽位
--- @param actor userdata 宠物 Actor
--- @param level number 初始等级
--- @param experience number 初始绝对经验
--- @param expMax number 初始经验上限
--- @param originIndex number|nil 原始存档槽位（新宠为 nil）
--- @param registrationOrder number 进程内固定登记序
--- @return table|nil 权威条目
--- @return string|nil 失败说明
local function CreateEntry(controller, slot, actor, level, experience, expMax, originIndex, registrationOrder)
    local bucket = GetControllerProgress(controller, true)
    if not bucket then
        return nil, "progress_released"
    end
    local entry = {
        Controller = controller,
        Slot = slot,
        Record = nil,
        Actor = actor,
        Level = math.max(1, math.floor(tonumber(level) or 1)),
        Experience = tonumber(experience) or 0,
        ExpMax = tonumber(expMax) or 100,
        OriginIndex = tonumber(originIndex),
        SessionAdded = originIndex == nil,
        RegistrationOrder = registrationOrder,
    }
    if entry.ExpMax <= 0 then
        entry.ExpMax = GetRequiredExp(entry.Level)
    end
    bucket.Entries[#bucket.Entries + 1] = entry
    if slot ~= nil then
        bucket.Slots[slot] = entry
    end
    if actor ~= nil then
        bucket.ByActor[actor] = entry
    end
    return entry
end

--- 把权威值写入稳定记录（存档精确来源）；记录缺失时回退当前槽位元素。
--- @param entry table 权威条目
--- @param includeExperience boolean|nil 是否同步经验
--- @return nil 无返回值
local function ProjectRecord(entry, includeExperience)
    local record = entry.Record
    if not record then
        local array = entry.Controller and entry.Controller.PetDataStrct or nil
        record = array and entry.Slot ~= nil and array[entry.Slot] or nil
    end
    if not record then
        return
    end
    record.Level = entry.Level
    if includeExperience ~= false then
        record.Experience = entry.Experience
    end
    record.EXPMax = entry.ExpMax
    if entry.Actor then
        record.PetActor = record.PetActor or entry.Actor
    end
end

--- 把权威值投影到 Actor 属性（仅显示/兼容，精度以记录为准）。
--- @param entry table 权威条目
--- @param includeExperience boolean|nil 是否同步经验
--- @return nil 无返回值
local function ProjectActor(entry, includeExperience)
    local actor = entry.Actor
    if not actor then
        return
    end
    UGCAttributeSystem.SetGameAttributeValue(actor, "Level", entry.Level)
    if includeExperience ~= false then
        UGCAttributeSystem.SetGameAttributeValue(actor, "Experience", entry.Experience)
    end
    UGCAttributeSystem.SetGameAttributeValue(actor, "EXPMax", entry.ExpMax)
end

--- 把权威值同时投影到稳定记录与 Actor 属性。
--- @param entry table 权威条目
--- @param includeExperience boolean|nil 是否同步经验（GM 降级只改等级/上限时传 false 保留经验）
--- @return nil 无返回值
local function ProjectBasic(entry, includeExperience)
    ProjectRecord(entry, includeExperience)
    ProjectActor(entry, includeExperience)
end

--- 升级后的等级副作用：打工等级、体型、缩小标记、粒子与魅力成长。
--- 魅力成长在这里由权威旧/新等级显式驱动，不依赖 Float Level 属性委托单独触发。
--- @param entry table 权威条目
--- @param oldLevel number 结算前等级
--- @return nil 无返回值
local function ApplyLevelSideEffects(entry, oldLevel)
    local actor = entry.Actor
    local record = entry.Record
    local level = entry.Level
    local newWorkingLevel = (math.floor(level / 10) + 1) / 1.0
    local currentWorkingLevel = tonumber(record and record.WorkingLevel) or 0
    if actor and currentWorkingLevel <= 0 then
        local readOk, readValue = pcall(function()
            return UGCAttributeSystem.GetGameAttributeValue(actor, "WorkingLevel")
        end)
        if readOk then
            currentWorkingLevel = tonumber(readValue) or 0
        end
    end
    if currentWorkingLevel < newWorkingLevel then
        if record then
            record.WorkingLevel = newWorkingLevel
        end
        if actor then
            UGCAttributeSystem.SetGameAttributeValue(actor, "WorkingLevel", newWorkingLevel)
        end
    end

    local newSize = (math.floor((level - 1) / 20) + 1) / 1.0
    if record then
        record.Size = newSize
    end
    if actor then
        UGCAttributeSystem.SetGameAttributeValue(actor, "Size", newSize)
        local reducing = tonumber(UGCAttributeSystem.GetGameAttributeValue(actor, "Reducing")) or 0
        if reducing == 1 then
            UGCAttributeSystem.SetGameAttributeValue(actor, "Reducing", 0)
        end
        if level > oldLevel and actor.BroadcastPetParticleEffect then
            pcall(function()
                actor:BroadcastPetParticleEffect("LevelUp")
            end)
        end
        local scaleOk, scaleError = pcall(function()
            actor:ApplyPetScale(newSize)
        end)
        if not scaleOk then
            ugcprint("[ExpLevelUp+ApplyLevelSideEffects] 错误: 统一宠物体型缩放失败, error=" .. tostring(scaleError))
        end
        if level > oldLevel then
            pcall(function()
                local PetProgressionCalc = require("Script.Common.Utils.PetProgressionCalc")
                PetProgressionCalc.SyncPetStatusMaxAttributes(entry.Controller, actor)
            end)
        end
    elseif record then
        record.Reducing = 0
    end
end

--- 纯经验结算核心：只计算绝对等级/经验/上限，不修改权威条目、记录或 Actor。
--- SettleEntry（在线增量）与 PreviewExperience（离线冻结）共用同一循环，禁止第二套经验算法。
--- @param level number 结算前等级
--- @param experience number 结算前绝对经验
--- @param expMax number 结算前经验上限
--- @param amount number 本次增加的经验
--- @return number 结算后等级
--- @return number 结算后绝对经验
--- @return number 结算后经验上限
local function ComputeSettlement(level, experience, expMax, amount)
    local delta = tonumber(amount) or 0
    local newLevel = math.max(1, math.floor(tonumber(level) or 1))
    local newExperience = (tonumber(experience) or 0) + delta
    local newExpMax = tonumber(expMax) or 100
    if newExpMax <= 0 then
        newExpMax = GetRequiredExp(newLevel)
    end

    -- 100 级及以上：旧版缓存可能仍是固定 100000，首次消费前按当前等级曲线刷新。
    if newLevel >= 100 then
        local requiredExp = GetRequiredExp(newLevel)
        if requiredExp ~= newExpMax then
            newExpMax = requiredExp
        end
    end

    local upgradeGuard = 0
    while newExpMax > 0 and newExperience >= newExpMax do
        newExperience = newExperience - newExpMax
        newLevel = newLevel + 1
        newExpMax = GetRequiredExp(newLevel)
        upgradeGuard = upgradeGuard + 1
        if upgradeGuard > 100000 then
            ugcprint("[ExpLevelUp+ComputeSettlement] 错误: 单次结算升级次数异常，停止循环, Delta=" .. tostring(delta))
            break
        end
    end
    return newLevel, newExperience, newExpMax
end

--- 用精确 Lua number 结算一次经验并投影到记录/Actor。
--- @param entry table 权威条目
--- @param amount number 本次增加的经验
--- @return boolean 是否完成结算
--- @return string 结算说明
local function SettleEntry(entry, amount)
    local oldLevel = entry.Level
    local newLevel, newExperience, newExpMax = ComputeSettlement(entry.Level, entry.Experience, entry.ExpMax, amount)
    entry.Level = newLevel
    entry.Experience = newExperience
    entry.ExpMax = newExpMax

    -- 先提交权威记录，再由权威旧/新等级显式驱动魅力成长，最后投影 Actor Level；
    -- 委托随后触发时由控制器统一函数按高水位去重，不会重复加魅力。
    ProjectRecord(entry, true)
    if entry.Level > oldLevel and entry.Controller and entry.Controller.HandlePetLevelCharmGrowth then
        local charmOk, charmError = pcall(function()
            entry.Controller:HandlePetLevelCharmGrowth(entry.Actor, oldLevel, entry.Level)
        end)
        if not charmOk then
            ugcprint("[ExpLevelUp+SettleEntry] 错误: 权威等级魅力成长失败, error=" .. tostring(charmError))
        end
    end
    ProjectActor(entry, true)
    ApplyLevelSideEffects(entry, oldLevel)
    pcall(function() require("Script.Common.Utils.TaskCenterServer").RecordLevels(entry.Controller,oldLevel,entry.Level) end)
    if entry.Level ~= oldLevel then
        ugcprint("[ExpLevelUp+SettleEntry] 升级: " .. tostring(oldLevel) .. " -> " .. tostring(entry.Level)
            .. ", Experience=" .. tostring(entry.Experience) .. ", EXPMax=" .. tostring(entry.ExpMax))
    end
    if entry.Level>oldLevel and entry.Controller then
        pcall(function() require("Script.Common.PetShopRecommendation").Area(entry.Controller) end)
    end
    return true, "settled"
end

--- 登记一只宠物的权威进度；重复登记同一实例只更新引用，不覆盖已有奖励/经验。
--- 读档、新宠生成、通用登记与 GM 新宠都必须调用本函数后再参与结算。
--- slot 为当前会话 PetDataStrct 的 1 基槽位；不传时在真正 PetDataStrct 中按 Actor
--- 复用已有槽，仍不存在才追加一次（OwnedPetHelper 的仓库索引不是存档槽）。
--- @param controller userdata 玩家控制器
--- @param record table|nil 稳定宠物记录
--- @param actor userdata|nil 宠物 Actor
--- @param level number 初始等级（精确值）
--- @param experience number 初始绝对经验（精确值）
--- @param expMax number 初始经验上限（精确值）
--- @param slot number|nil 显式存档槽位
--- @param originIndex number|nil 原始存档槽位（读档时传入；新宠省略）
--- @return table|nil 权威条目
--- @return string|nil 失败说明
function ExpLevelUp.RegisterProgress(controller, record, actor, level, experience, expMax, slot, originIndex)
    if not HasAuthority(controller) then
        return nil, "no_authority"
    end
    if not actor then
        return nil, "invalid_actor"
    end
    local resolvedSlot = slot
    if resolvedSlot == nil then
        resolvedSlot = EnsureSlot(controller, record, actor)
    end
    if resolvedSlot == nil then
        return nil, "no_slot"
    end

    local array = controller.PetDataStrct
    local slotItem = array and array[resolvedSlot] or nil
    if slotItem and slotItem.PetActor ~= nil and slotItem.PetActor ~= actor then
        -- Add 后核对实际槽位与活 Actor：同槽冲突失败，不覆盖。
        ugcprint("[ExpLevelUp+RegisterProgress] 错误: 槽位 Actor 不匹配, Slot=" .. tostring(resolvedSlot)
            .. ", SlotActor=" .. tostring(slotItem.PetActor) .. ", Actor=" .. tostring(actor))
        return nil, "slot_actor_mismatch"
    end

    local bucket = GetControllerProgress(controller, false)
    local existing = bucket and bucket.Slots[resolvedSlot] or nil
    if existing then
        if existing.Actor ~= nil and existing.Actor ~= actor then
            ugcprint("[ExpLevelUp+RegisterProgress] 错误: 同槽存在其他活 Actor，拒绝覆盖, Slot=" .. tostring(resolvedSlot))
            return nil, "slot_conflict"
        end
        existing.Actor = actor
        if record then
            existing.Record = record
        end
        if existing.OriginIndex == nil and originIndex ~= nil then
            -- 同一 Actor 重复登记时补上来源，不重新分配登记序。
            existing.OriginIndex = tonumber(originIndex)
            existing.SessionAdded = false
        end
        bucket.ByActor[actor] = existing
        return existing
    end

    NextRegistrationOrder = NextRegistrationOrder + 1
    local entry, createReason = CreateEntry(controller, resolvedSlot, actor, level, experience, expMax, originIndex, NextRegistrationOrder)
    if not entry then
        return nil, createReason
    end
    entry.Record = record
    if record then
        record.PetActor = record.PetActor or actor
    end
    return entry
end

--- 读取控制器当前会话的全部权威条目（只读引用，调用方不得修改）。
--- @param controller userdata 玩家控制器
--- @return table|nil 权威条目数组
function ExpLevelUp.GetProgressEntries(controller)
    local bucket = GetControllerProgress(controller, false)
    return bucket and bucket.Entries or nil
end

--- 查询权威进度；未登记时回退到稳定记录中的精确存档值（found=false），绝不回退 Actor 属性。
--- @param controller userdata 玩家控制器
--- @param record table|nil 稳定宠物记录
--- @param actor userdata|nil 宠物 Actor
--- @return number|nil 等级
--- @return number|nil 绝对经验
--- @return number|nil 经验上限
--- @return boolean 是否命中模块权威条目
function ExpLevelUp.GetAuthoritativeValues(controller, record, actor)
    local entry = FindEntry(controller, nil, actor)
    if entry then
        return entry.Level, entry.Experience, entry.ExpMax, true
    end
    if record and tonumber(record.Level) then
        return math.max(1, math.floor(tonumber(record.Level) or 1)), tonumber(record.Experience) or 0, tonumber(record.EXPMax) or 100, false
    end
    return nil, nil, nil, false
end

--- 按当前会话存档槽位取精确权威值；bound=false 表示该槽尚未绑定，调用方必须失败而不是回退量化值。
--- @param controller userdata 玩家控制器
--- @param slot number PetDataStrct 1 基槽位
--- @return number|nil 等级
--- @return number|nil 绝对经验
--- @return number|nil 经验上限
--- @return boolean 是否已绑定
function ExpLevelUp.GetSnapshotBySlot(controller, slot)
    local entry = FindEntry(controller, slot, nil)
    if not entry then
        return nil, nil, nil, false
    end
    return entry.Level, entry.Experience, entry.ExpMax, true
end

--- 判断 Actor 是否已在当前会话登记权威进度；发奖入口可在扣道具前预检。
--- @param controller userdata 玩家控制器
--- @param actor userdata 宠物 Actor
--- @return boolean 是否已登记
function ExpLevelUp.IsRegistered(controller, actor)
    return FindEntry(controller, nil, actor) ~= nil
end

--- 同端唯一经验结算入口：所有发奖入口（打工/离线/经验卡/扫荡/GM）都必须直接调用本函数。
--- 未登记（未知 Actor / 旧会话）明确失败，不挂演员字符串队列、不视为领奖；调用方不得扣道具或推进水位。
--- @param controller userdata 玩家控制器
--- @param actor userdata 宠物 Actor
--- @param amount number 本次增加的经验（Lua number，禁止再经 float 事件参数）
--- @param token number|nil 发起时捕获的 session token，用于拒绝迟到回调
--- @return boolean 是否立即完成结算
--- @return string 结算说明
--- 校验经验增量是否为有限非负数；拒绝 NaN/inf/负数，防止 Lua 权威经验被扣成负数。
--- @param amount any 待校验的经验增量
--- @return number|nil 合法的数值增量
local function NormalizeExperienceDelta(amount)
    local delta = tonumber(amount)
    if not delta or delta ~= delta or delta == math.huge or delta == -math.huge or delta < 0 then
        return nil
    end
    return delta
end

function ExpLevelUp.ApplyExperience(controller, actor, amount, token)
    if token ~= nil and SessionTokens[controller] ~= token then
        return false, "stale_session"
    end
    if not HasAuthority(controller) then
        return false, "no_authority"
    end
    if not actor then
        return false, "invalid_actor"
    end
    local normalizedAmount = NormalizeExperienceDelta(amount)
    if normalizedAmount == nil then
        ugcprint("[ExpLevelUp+ApplyExperience] 错误: 经验增量非法, Amount=" .. tostring(amount))
        return false, "invalid_amount"
    end

    local entry = FindEntry(controller, nil, actor)
    if not entry then
        ugcprint("[ExpLevelUp+ApplyExperience] 错误: 宠物未在当前会话登记权威进度，拒绝发奖, Actor="
            .. tostring(actor) .. ", Amount=" .. tostring(amount))
        return false, "not_registered"
    end
    if normalizedAmount == 0 then
        return true, "zero_amount"
    end
    return SettleEntry(entry, normalizedAmount)
end

--- 预览一次经验结算：返回冻结的绝对结果计划，不修改权威条目、记录或 Actor。
--- 离线收益在 Prepare 阶段调用本函数，确认前不得产生任何运行时经济副作用。
--- @param controller userdata 玩家控制器
--- @param actor userdata 宠物 Actor
--- @param amount number 本次增加的经验
--- @param token number|nil 发起时捕获的 session token
--- @return table|nil 经验结算计划
--- @return string|nil 失败原因
function ExpLevelUp.PreviewExperience(controller, actor, amount, token)
    if token ~= nil and SessionTokens[controller] ~= token then
        return nil, "stale_session"
    end
    if not HasAuthority(controller) then
        return nil, "no_authority"
    end
    if not actor then
        return nil, "invalid_actor"
    end
    local normalizedAmount = NormalizeExperienceDelta(amount)
    if normalizedAmount == nil then
        return nil, "invalid_amount"
    end
    local entry = FindEntry(controller, nil, actor)
    if not entry then
        return nil, "not_registered"
    end
    local oldLevel = entry.Level
    local newLevel, newExperience, newExpMax = ComputeSettlement(entry.Level, entry.Experience, entry.ExpMax, normalizedAmount)
    local petPath = actor.PetPath or (entry.Record and entry.Record.Path) or ""
    local resolvedPetKey = nil
    pcall(function()
        local Phase2ArchiveHelper = require("Script.Common.Utils.Phase2ArchiveHelper")
        local meta = Phase2ArchiveHelper.GetPetRuntimeMeta(controller, actor)
        resolvedPetKey = (meta and meta.PetKey) or actor.PetKey or (type(entry.Record) == "table" and entry.Record.PetKey or nil)
    end)
    local currentCharm = tonumber(UGCAttributeSystem.GetGameAttributeValue(actor, "CharmValue")) or 0
    local PetCharmConfig = require("Script.Common.Utils.PetCharmConfig") -- 统一宠物魅力成长规则
    local _, charmPerLevel = PetCharmConfig.GetCharmRule(petPath, resolvedPetKey)
    local levelIncrease = math.max(0, newLevel - oldLevel)
    local newCharm = currentCharm + (tonumber(charmPerLevel) or 0) * levelIncrease
    local newWorkingLevel = (math.floor(newLevel / 10) + 1) / 1.0
    local currentWorkingLevel = tonumber(entry.Record and entry.Record.WorkingLevel) or 0
    if currentWorkingLevel <= 0 then
        local readOk, readValue = pcall(function()
            return UGCAttributeSystem.GetGameAttributeValue(actor, "WorkingLevel")
        end)
        if readOk then
            currentWorkingLevel = tonumber(readValue) or 0
        end
    end
    local plan = {
        OriginIndex = entry.OriginIndex,
        Slot = entry.Slot,
        Path = tostring(petPath),
        OldLevel = oldLevel,
        Level = newLevel,
        OldExperience = entry.Experience,
        Experience = newExperience,
        OldExpMax = entry.ExpMax,
        ExpMax = newExpMax,
        OldCharmValue = currentCharm,
        CharmValue = newCharm,
        WorkingLevel = math.max(currentWorkingLevel, newWorkingLevel),
        Size = (math.floor((newLevel - 1) / 20) + 1) / 1.0,
        Reducing = 0,
    }
    return plan, nil
end

--- 按冻结绝对结果应用经验计划：先安装确认魅力及等级高水位，再设置等级/经验/上限/派生属性。
--- 不调用 HandlePetLevelCharmGrowth、不再次叠加经验增量；重复调用是幂等的绝对覆盖。
--- @param controller userdata 玩家控制器
--- @param plan table 冻结经验计划（含 OriginIndex/Slot/Path 与绝对结果）
--- @param token number|nil 发起时捕获的 session token
--- @return boolean 是否完成
--- @return string 说明
function ExpLevelUp.ApplyExperiencePlan(controller, plan, token)
    if token ~= nil and SessionTokens[controller] ~= token then
        return false, "stale_session"
    end
    if not HasAuthority(controller) then
        return false, "no_authority"
    end
    if type(plan) ~= "table" then
        return false, "invalid_plan"
    end
    local targetLevel = math.max(1, math.floor(tonumber(plan.Level) or 1))
    local targetExperience = tonumber(plan.Experience) or 0
    local targetExpMax = tonumber(plan.ExpMax) or GetRequiredExp(targetLevel)
    if targetExpMax <= 0 then
        targetExpMax = GetRequiredExp(targetLevel)
    end

    -- 按来源槽解析权威条目，绝不按运行数组下标或 Path 最大等级猜个体。
    local entry = nil
    local bucket = GetControllerProgress(controller, false)
    if bucket then
        local originIndex = tonumber(plan.OriginIndex)
        if originIndex ~= nil then
            for entryIndex = 1, #bucket.Entries do
                if tonumber(bucket.Entries[entryIndex].OriginIndex) == originIndex then
                    entry = bucket.Entries[entryIndex]
                    break
                end
            end
        end
        if entry == nil then
            local slot = tonumber(plan.Slot)
            if slot ~= nil then
                entry = bucket.Slots[slot]
            end
        end
        if entry == nil and plan.Path ~= nil and tostring(plan.Path) ~= "" then
            local matched = nil -- 按 Path 唯一匹配到的条目
            local matchCount = 0 -- 同 Path 条目数量
            for entryIndex = 1, #bucket.Entries do
                local candidate = bucket.Entries[entryIndex]
                local candidatePath = candidate.Record and candidate.Record.Path or nil
                if candidatePath == nil and candidate.Actor ~= nil then
                    candidatePath = candidate.Actor.PetPath
                end
                if candidatePath ~= nil and tostring(candidatePath) == tostring(plan.Path) then
                    matched = candidate
                    matchCount = matchCount + 1
                end
            end
            if matchCount == 1 then
                entry = matched
            elseif matchCount > 1 then
                return false, "ambiguous_pet_path"
            end
        end
    end
    if entry == nil then
        return false, "not_registered"
    end

    local oldLevel = entry.Level
    local actor = entry.Actor
    local record = entry.Record
    -- 先安装确认魅力与等级高水位：随后设置 Actor Level 时委托看到的增量为 0，不会重复加魅力。
    if actor ~= nil then
        controller.PetCharmLevelState = controller.PetCharmLevelState or {}
        controller.PetCharmLevelState[tostring(actor)] = targetLevel
        local charmOk, charmError = pcall(function()
            UGCAttributeSystem.SetGameAttributeValue(actor, "CharmValue", tonumber(plan.CharmValue) or 0)
        end)
        if not charmOk then
            ugcprint("[ExpLevelUp+ApplyExperiencePlan] 错误: 设置确认魅力失败, error=" .. tostring(charmError))
            return false, "charm_apply_failed"
        end
    end
    entry.Level = targetLevel
    entry.Experience = targetExperience
    entry.ExpMax = targetExpMax
    if record ~= nil then
        record.Level = targetLevel
        record.Experience = targetExperience
        record.EXPMax = targetExpMax
        if plan.WorkingLevel ~= nil then
            record.WorkingLevel = tonumber(plan.WorkingLevel) or record.WorkingLevel
        end
        if plan.Size ~= nil then
            record.Size = tonumber(plan.Size) or record.Size
        end
        if plan.Reducing ~= nil then
            record.Reducing = tonumber(plan.Reducing) or record.Reducing
        end
        if plan.CharmValue ~= nil then
            record.CharmValue = tonumber(plan.CharmValue) or record.CharmValue
        end
    end
    ProjectRecord(entry, true)
    if actor ~= nil then
        -- 绝对投影 Actor；先高水位后 Level，避免委托按旧等级再次叠加魅力。
        ProjectActor(entry, true)
        local setOk, setError = pcall(function()
            if plan.WorkingLevel ~= nil then
                UGCAttributeSystem.SetGameAttributeValue(actor, "WorkingLevel", tonumber(plan.WorkingLevel) or 0)
            end
            if plan.Size ~= nil then
                UGCAttributeSystem.SetGameAttributeValue(actor, "Size", tonumber(plan.Size) or 1)
            end
            if plan.Reducing ~= nil then
                UGCAttributeSystem.SetGameAttributeValue(actor, "Reducing", tonumber(plan.Reducing) or 0)
            end
            if plan.WorkCount ~= nil then
                UGCAttributeSystem.SetGameAttributeValue(actor, "WorkCount", tonumber(plan.WorkCount) or 0)
            end
            if plan.Behavior ~= nil then
                local resolvedPlanBehavior = tonumber(plan.Behavior) or 1
                UGCAttributeSystem.SetGameAttributeValue(actor, "Behavior", resolvedPlanBehavior)
                pcall(function()
                    local Phase2ArchiveHelper = require("Script.Common.Utils.Phase2ArchiveHelper")
                    Phase2ArchiveHelper.UpdatePetRuntimeBehavior(controller, actor, resolvedPlanBehavior)
                end)
            end
            if plan.WorkYou ~= nil then
                UGCAttributeSystem.SetGameAttributeValue(actor, "WorkYou", tonumber(plan.WorkYou) or 0)
            end
        end)
        if not setOk then
            ugcprint("[ExpLevelUp+ApplyExperiencePlan] 错误: 绝对投影派生属性失败, error=" .. tostring(setError))
            return false, "derived_apply_failed"
        end
        if targetLevel ~= oldLevel then
            pcall(function()
                local PetProgressionCalc = require("Script.Common.Utils.PetProgressionCalc")
                PetProgressionCalc.SyncPetStatusMaxAttributes(controller, actor)
            end)
        end
    end
    if targetLevel ~= oldLevel then
        ugcprint("[ExpLevelUp+ApplyExperiencePlan] 数据: 绝对应用等级, " .. tostring(oldLevel) .. " -> " .. tostring(targetLevel)
            .. ", Experience=" .. tostring(targetExperience) .. ", EXPMax=" .. tostring(targetExpMax))
    end
    return true, "applied"
end

--- GM 显式降级：只改权威等级与上限，保留绝对经验；不经过经验事件参数。
--- @param controller userdata 玩家控制器
--- @param actor userdata 宠物 Actor
--- @param targetLevel number 目标等级
--- @param preserveExperience boolean|nil 是否保留现有绝对经验，默认 true
--- @param token number|nil 发起时捕获的 session token
--- @return boolean 是否完成
--- @return string 说明
function ExpLevelUp.SetAuthoritativeLevel(controller, actor, targetLevel, preserveExperience, token)
    if token ~= nil and SessionTokens[controller] ~= token then
        return false, "stale_session"
    end
    if not HasAuthority(controller) then
        return false, "no_authority"
    end
    local entry = FindEntry(controller, nil, actor)
    if not entry then
        return false, "not_registered"
    end
    local newLevel = math.max(1, math.floor(tonumber(targetLevel) or 1))
    entry.Level = newLevel
    entry.ExpMax = GetRequiredExp(newLevel)
    if preserveExperience == false then
        entry.Experience = 0
    end
    ProjectBasic(entry, preserveExperience ~= false)
    if entry.Actor then
        pcall(function()
            local PetProgressionCalc = require("Script.Common.Utils.PetProgressionCalc")
            PetProgressionCalc.SyncPetStatusMaxAttributes(controller, entry.Actor)
        end)
    end
    return true, "level_set"
end

--- 宠物 Actor 结束运行时只解绑 Actor 引用，保留控制器、槽位与稳定记录，保存失败重试仍可取到精确值。
--- @param actor userdata 宠物 Actor
--- @return nil 无返回值
function ExpLevelUp.OnPetActorEndPlay(actor)
    if not actor then
        return
    end
    for _, bucket in pairs(ProgressByController) do
        for entryIndex = 1, #bucket.Entries do
            local entry = bucket.Entries[entryIndex]
            if entry.Actor == actor then
                require("Script.Common.Utils.PetPersist").Detach(entry, actor)
                entry.Actor = nil
                if entry.Record and entry.Record.PetActor == actor then
                    entry.Record.PetActor = nil
                end
            end
        end
        bucket.ByActor[actor] = nil
    end
end

--- 读档替换或读档失败时清理本轮权威记录（只影响该控制器），不设置释放封禁。
--- @param controller userdata 玩家控制器
--- @param reason string|nil 清理原因
--- @param token number|nil 发起时捕获的 session token
--- @return nil 无返回值
function ExpLevelUp.ClearControllerProgress(controller, reason, token)
    if not controller then
        return
    end
    if token ~= nil and SessionTokens[controller] ~= token then
        return
    end
    if ProgressByController[controller] then
        ProgressByController[controller] = nil
        ugcprint("[ExpLevelUp+ClearControllerProgress] 已清理控制器权威进度, Reason=" .. tostring(reason or "Unknown"))
    end
end

--- 最终退出存档成功且 Actor 清理后释放；带 token 时可忽略旧 session 的迟到释放。
--- 释放只封禁当前 session，真实 ReceiveBeginPlay 开启新 session 后自动解除。
--- @param controller userdata 玩家控制器
--- @param reason string|nil 释放原因
--- @param token number|nil 发起时捕获的 session token
--- @return nil 无返回值
function ExpLevelUp.ReleaseController(controller, reason, token)
    if not controller then
        return
    end
    if token ~= nil and SessionTokens[controller] ~= token then
        ugcprint("[ExpLevelUp+ReleaseController] 忽略旧 session 释放, Reason=" .. tostring(reason or "Unknown"))
        return
    end
    ProgressByController[controller] = nil
    if SessionTokens[controller] ~= nil then
        ReleasedSessions[controller] = SessionTokens[controller]
    end
    ugcprint("[ExpLevelUp+ReleaseController] 已释放控制器权威进度, Reason=" .. tostring(reason or "Unknown"))
end

--- 兼容旧蓝图 Action：只把请求转发到唯一同端结算入口，不再自行读写属性。
--- @param ... any Action 透传参数
--- @return boolean 是否完成结算
function ExpLevelUp:Execute(...)
    local pet = self.Pet
    local amount = tonumber(self.Number) or 0
    local controller = nil
    if pet then
        local ownerOk, ownerPawn = pcall(function()
            return UGCActorComponentUtility.GetOwner(pet)
        end)
        if ownerOk and ownerPawn then
            local controllerOk, ownerController = pcall(function()
                return UGCGameSystem.GetPlayerControllerByPlayerPawn(ownerPawn)
            end)
            if controllerOk then
                controller = ownerController
            end
        end
    end
    local applied, detail = ExpLevelUp.ApplyExperience(controller, pet, amount)
    if not applied then
        ugcprint("[ExpLevelUp+Execute] 错误: 权威结算未完成, Detail=" .. tostring(detail))
    end
    return applied
end

return ExpLevelUp
