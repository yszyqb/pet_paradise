-- 个人档案只读模型。外层负责监听同步和更新控件，本模块不发送请求、不写玩家属性。
local ProfileData = {}
local Calc = require("Script.Common.Utils.PetProgressionCalc") -- 与打工、图鉴共用配置
local Master = require("Script.Common.PetMasterConfig") -- 图鉴总量
local Dex = require("Script.Common.Service.PetDexService") -- 已规范化的客户端图鉴缓存
local Time = require("Script.Common.Utils.TimeUtils") -- 统一服务端时间
local missing = "—" -- 尚未同步的数据不能当作零
local lastLog -- 定时刷新时只记录数据来源与角色的变化

-- 读取已复制属性，缺失字段不影响其他行。
local function read(actor, key)
    if not actor then return nil end
    local ok, value = pcall(UGCAttributeSystem.GetGameAttributeValue, actor, key)
    if not ok then
        ugcprint("【ProfileData+read】读取失败 self=" .. tostring(actor) .. " key=" .. key .. " error=" .. tostring(value))
        return nil
    end
    return tonumber(value)
end

-- 金币、战力与计数统一千分位显示。
local function count(value, unit)
    if not tonumber(value) then return missing end
    local str = string.format("%.0f", value)
    local lead, tail = str:match("^(%-?%d+)(%d%d%d)$")
    while lead and #lead > 3 do
        tail = lead:sub(-3) .. "," .. tail
        lead = lead:sub(1, -4)
    end
    return (lead and lead .. "," .. tail or str) .. (unit or "")
end

-- 省略末尾零，保留小额属性加成。
local function decimal(value, unit, signed)
    if value == nil then return missing end
    local str = string.format("%.3f", value):gsub("0+$", ""):gsub("%.$", "")
    return (signed and value >= 0 and "+" or "") .. str .. (unit or "")
end

local function percent(value)
    return decimal(value and value * 100, "%", true)
end

local function progress(value, max)
    return count(value) .. " / " .. count(max)
end

local function active(value)
    if value == nil then return missing end
    return value > 0 and "已激活" or "未激活"
end

local function days(value)
    if value == nil then return missing end
    return value > 0 and count(value, " 天") or "未激活"
end

-- 截止时间戳与托管小时数先折算成秒。
local function duration(seconds)
    if seconds == nil then return missing end
    local left = math.floor(seconds + 0.5)
    if left <= 0 then return "未激活" end
    return string.format("%02d:%02d:%02d", math.floor(left / 3600), math.floor(left / 60) % 60, left % 60)
end

-- 只计算真正解锁的条目，兼容布尔集与宠物记录。
local function unlocked(items)
    if type(items) ~= "table" then return nil end
    local n = 0
    for _, entry in pairs(items) do
        if entry == true or (type(entry) == "table" and entry.unlocked == true) then n = n + 1 end
    end
    return n
end

-- 完美打工卡按宠物生效，档案展示各宠物中最长的剩余时长，不叠加计时。
local function workPets(pc)
    local warehouse = pc.WarehouseData
    if not warehouse then return nil, nil end
    local working, expires, seen, level, charm = 0, 0, 0, 0, 0
    for i = 1, warehouse:Num() do
        local entry = warehouse[i]
        local pet = entry and entry.PetActor
        if pet and UGCObjectUtility.IsObjectValid(pet) then
            seen = seen + 1
            level = math.max(level, read(pet, "Level") or 0)
            charm = math.max(charm, read(pet, "CharmValue") or 0)
            if read(pet, "Behavior") == 3 then working = working + 1 end
            expires = math.max(expires, read(pet, "WorkPerfectCard") or 0)
        end
    end
    return working, expires, seen, level, charm
end

local function temples(pc)
    local phase = pc._Phase2State
    local levels = phase and phase.TempleLevels
    local lv, values, owned = {}, {}, 0
    if type(levels) ~= "table" then return lv, values, nil end
    for i = 1, 6 do
        local raw = tonumber(levels[i] or levels[tostring(i)])
        if not raw then return {}, {}, nil end
        lv[i] = math.max(0, math.min(i == 6 and 1 or 5, math.floor(raw)))
        if lv[i] > 0 then owned = owned + 1 end
    end
    local defaults = {0, 0, Calc.DEFAULT_MIN_WORK_DURATION, 0, 1}
    for i = 1, 5 do values[i] = Calc.TEMPLE_CONFIG[i][lv[i]] or defaults[i] end
    values[3] = math.max(values[3], Calc.HARD_MIN_WORK_DURATION)
    return lv, values, owned
end

-- 向控制器返回四个分页、战力及重置日期。所有行均为两个字符串。
function ProfileData.Build(pc, pawn)
    if not pc or pc:HasAuthority() then
        ugcprint("【ProfileData+Build】拒绝非本地客户端 self=" .. tostring(pc))
        return {{}, {}, {}, {}}, "战力　—", "重置日期　—"
    end
    local function attr(key) return read(pawn, key) end
    local state = Dex.GetClientState() or pc._Phase2State
    local dex = state and state.PetDexUnlocked
    local wallet = (state and state.SoulWallet) or (pc._Phase2State and pc._Phase2State.SoulWallet) or {}
    local bonuses = dex and Calc.ComputeDexBonuses(state) or {}
    local lit = progress(unlocked(dex and dex.pets), Master.GetTotalPetCount())
    local lv, t, owned = temples(pc)
    local now = Time.GetCurrentTimeSec()
    local dateOk, date = pcall(function() return os.date("!%Y.%m.%d", math.floor(now)) end)
    if not dateOk or now <= 0 then date = missing end
    local function timer(deadline) return duration(deadline and now > 0 and deadline - now or nil) end
    local working, perfect, petCount, maxLevel, maxCharm = workPets(pc)
    local hours = attr("OfflineIncomeTime")
    local charm = attr("CharmValue")
    if not charm or (charm <= 0 and (tonumber(maxCharm) or 0) > 0) then charm = maxCharm end
    local key = tostring(pc) .. "|" .. tostring(owned) .. "|" .. lit .. "|" .. tostring(petCount)
    if key ~= lastLog then
        lastLog = key
        ugcprint("【ProfileData+Build】入口 self=" .. tostring(pc) .. " HasAuthority=false 账号=" .. key)
    else
        key = nil
    end
    local pages = {
        {
            {"持有金币", count(attr("Gold"))}, {"宠物数量", count(petCount, " 只")},
            {"最高宠物等级", count(maxLevel, " 级")}, {"最高单宠魅力", count(charm)},
            {"图鉴点亮", lit}, {"神殿已激活", progress(owned, 6)},
            {"幸运星砂", count(wallet.LuckyStarSand)}, {"万能星魂碎片", count(wallet.UniversalSoulShard)},
            {"健康上限", count(attr("PetHealthMaxAdd"))}, {"饱食上限", count(attr("PetHungerMaxAdd"))},
            {"清洁上限", count(attr("PetCleanMaxAdd"))}, {"心情上限", count(attr("PetMoodMaxAdd"))},
            {"玩家伤害加成", percent(attr("PlayerDamageRateAdd"))},
        },
        {
            {"今日打工", progress(attr("DaylityWorkCount"), attr("WorkMaxCount"))},
            {"今日完美打工", count(attr("DaylityPerfectWorkCount"), " 次")},
            {"打工等级", count(attr("WorkingLevel"), " 级")}, {"打工宠物", count(working, " 只")},
            {"今日剩余助力", progress(attr("BoostNum"), attr("BoostLimit"))},
            {"打工总减时", decimal(attr("PetWorkTimeReduceTotal"), " 秒")},
            {"体型加成", percent(attr("PetSizeAddRate"))}, {"打工收益加成", percent(attr("PetWorkIncomeRateAdd"))},
            {"打工翻倍卡", count(attr("WorkDouble"), " 次")}, {"完美卡最长剩余", timer(perfect)},
            {"打工收益卡", timer(attr("WorkIncomeTime"))}, {"托管剩余", duration(hours and hours * 3600)},
            {"月卡剩余", days(attr("MonthlyCard"))}, {"季卡剩余", days(attr("SeasonalCard"))},
        },
        {
            {"图鉴积分", count(bonuses.totalScore)}, {"图鉴点亮", lit},
            {"里程碑", progress(bonuses.milestoneLevel, #Calc.DEX_MILESTONES)},
            {"激活羁绊", progress(unlocked(bonuses.activeBonds), #Calc.DEX_BONDS)},
            {"金币加成", percent(bonuses.goldAdd)}, {"经验加成", percent(bonuses.expAdd)},
            {"固定魅力", decimal(bonuses.nrFlatCharm, "", true)}, {"魅力加成", percent(bonuses.charmAdd)},
            {"礼盒伤害", percent(bonuses.boxDmgAdd)}, {"状态上限加成", decimal(bonuses.statusMaxAdd, "", true)},
            {"已解锁称号", count(dex and unlocked(dex.titles), " 个")},
            {"已解锁头像框", count(dex and unlocked(dex.avatarFrames), " 个")},
        },
        {
            {"神殿金币加成", percent(t[1])}, {"神殿经验加成", percent(t[2])},
            {"聚宝圣像", count(lv[1], " 阶")}, {"启智圣像", count(lv[2], " 阶")},
            {"时空沙漏", count(lv[3], " 阶")}, {"战神图腾", count(lv[4], " 阶")},
            {"离线倍增仪", count(lv[5], " 阶")}, {"永恒保姆契约", active(lv[6])},
            {"打工耗时下限", decimal(t[3], " 秒")}, {"离线收益倍率", t[5] and string.format("×%.2f", t[5]) or missing},
            {"魅力加成", percent(t[4])}, {"礼盒伤害加成", percent(t[4])},
            {"永久托管", active(attr("PermanentTrustPrivilege"))}, {"自动护理", active(lv[6])},
        },
    }
    if key then ugcprint("【ProfileData+Build】出口 self=" .. tostring(pc) .. " 分页=" .. #pages .. " 最高魅力=" .. tostring(charm)) end
    return pages, "战力　" .. count(attr("CP")), "重置日期　" .. date
end

return ProfileData
