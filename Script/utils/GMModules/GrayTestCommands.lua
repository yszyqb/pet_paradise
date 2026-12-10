--[[
    gm灰度测试 专用GM指令模块
    提供 5 类灰度测试指令：
    1. 设置指定宠物等级（无上限），走与正式升级相同的 ExpLevelUp 流程
    2. 设置指定名称宠物四大状态数值，触发打工/生病/完美打工/体型倒退等完整逻辑
    3. 发放绿洲币商品/道具/礼包/月卡/季卡
    4. 模拟时间与签到天数（验证跨天刷新）
    5. 设置金币数量（验证金币商城各档位购买）
]]
local Context = require("Script.utils.GMModules.Context")
local AttributeHelper = require("Script.Common.Attribute.AttributeHelper")
local TimeUtils = require("Script.Common.Utils.TimeUtils")
local ExpLevelUp = require("Script.gamemode.ExpLevelUp") -- 经验阈值唯一来源，供等级指令累计费用

local GrayTestCommands = {}

-- 宠物池表名 → 绿洲币商品名（用于发放绿洲币宠物商品时显示名称）
local OASIS_PET_POOL_NAMES = { "QLCWD", "BHCWD", "HLCWD" }

--- 按宠物名查找玩家拥有的宠物 Actor
--- @param PC userdata 玩家控制器
--- @param petName string 宠物名
--- @return userdata|nil 找到的宠物 Actor
local function FindPetByName(PC, petName)
    if not PC or not petName or petName == "" then
        return nil
    end
    if not PC.PetDataArr then
        return nil
    end
    for i = 1, #PC.PetDataArr do
        local pet = PC.PetDataArr[i]
        if pet and pet.Name and tostring(pet.Name) == tostring(petName) then
            return pet
        end
    end
    return nil
end

--- 计算从 fromLevel 升到 toLevel 所需的总经验（与正式升级消费口径一致）
--- @param fromLevel number 起始等级
--- @param toLevel number 目标等级（不含本身）
--- @param currentMaxExp number 当前等级已缓存的 EXPMax（正式升级首级先消费该缓存）
--- @return number 所需经验总和
local function CalcExpToLevel(fromLevel, toLevel, currentMaxExp)
    local total = 0
    for lv = fromLevel, toLevel - 1 do
        if lv == fromLevel and lv <= 99 and currentMaxExp and currentMaxExp > 0 then
            total = total + currentMaxExp
        else
            total = total + ExpLevelUp.GetRequiredExp(lv)
        end
    end
    return total
end

--[[
    指令1：设置指定宠物等级（无上限，100级后每级经验按等级线性增长）
    升级走与正式升级相同的 SendModeCustomEvent("ExpLevelUp") 流程，
    自动触发打工区域解锁（WorkingLevel）、体型变化（Size/ApplyPetScale）与结算逻辑；
    降级时同步重算打工等级与体型。
    参数格式：宠物名,等级（如 云球球,50）
]]
function GrayTestCommands.S_GraySetPetLevel(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local namePart, levelPart = string.match(param or "", "([^,]+),([^,]+)")
    local petName = namePart and tostring(namePart) or nil
    local targetLevel = levelPart and tonumber(levelPart) or nil
    if not petName or not targetLevel then
        ugcprint("【gm灰度测试+S_GraySetPetLevel】错误: 参数格式应为 宠物名,等级")
        return
    end

    -- 等级无上限，仅保证最小为1
    targetLevel = math.max(1, math.floor(targetLevel))

    local pet = FindPetByName(PC, petName)
    if not pet then
        ugcprint("【gm灰度测试+S_GraySetPetLevel】错误: 未找到宠物 " .. tostring(petName))
        return
    end

    local authLevel, authExp, authMax = ExpLevelUp.GetAuthoritativeValues(PC, nil, pet)
    local currentLevel = tonumber(authLevel) or tonumber(UGCAttributeSystem.GetGameAttributeValue(pet, "Level")) or 1
    local currentMaxExp = tonumber(authMax) or 0
    if targetLevel > currentLevel then
        -- 升级：复用正式升级函数，保证区域解锁/体型/结算逻辑一致
        local needExp = CalcExpToLevel(currentLevel, targetLevel, currentMaxExp)
        local currentExp = tonumber(authExp) or 0
        local expToSend = needExp - currentExp
        if expToSend < 0 then
            expToSend = 0
        end
        -- 大额差值直接走 Lua number 权威入口，不再经 SendModeCustomEvent 的 float 参数量化。
        local expApplied, expDetail = ExpLevelUp.ApplyExperience(PC, pet, expToSend)
        ugcprint("【gm灰度测试+S_GraySetPetLevel】升级" .. (expApplied and "成功" or "未完成") .. ": " .. tostring(petName) .. " 等级 "
            .. tostring(currentLevel) .. " -> " .. tostring(targetLevel) .. ", 注入经验 " .. tostring(expToSend) .. ", Detail=" .. tostring(expDetail))
    elseif targetLevel < currentLevel then
        -- 降级：只修改权威等级与上限，绝对剩余经验保持原值。
        local levelSet, levelDetail = ExpLevelUp.SetAuthoritativeLevel(PC, pet, targetLevel, true)
        if not levelSet then
            ugcprint("【gm灰度测试+S_GraySetPetLevel】错误: 权威降级失败, Detail=" .. tostring(levelDetail))
            return
        end
        local newWorkingLevel = (math.floor(targetLevel / 10) + 1) / 1.0
        UGCAttributeSystem.SetGameAttributeValue(pet, "WorkingLevel", newWorkingLevel)
        local newSize = (math.floor((targetLevel - 1) / 20) + 1) / 1.0
        UGCAttributeSystem.SetGameAttributeValue(pet, "Size", newSize)
        local scaleOk, scaleError = pcall(function()
            pet:ApplyPetScale(newSize)
        end)
        ugcprint("【gm灰度测试+S_GraySetPetLevel】降级成功: " .. tostring(petName) .. " 等级 " .. tostring(currentLevel) .. " -> " .. tostring(targetLevel) .. ", 体型=" .. tostring(newSize) .. ", 缩放" .. (scaleOk and "成功" or ("失败:" .. tostring(scaleError))))
    else
        ugcprint("【gm灰度测试+S_GraySetPetLevel】宠物 " .. tostring(petName) .. " 已是目标等级 " .. tostring(targetLevel))
    end
end

--[[
    指令2：设置指定名称宠物单项状态数值（4个独立指令：HP/Hunger/Cleanliness/Mood）
    通过 pet:StatusChange 走完整逻辑，触发 CanWork 判定、生病、完美打工判定、体型倒退（PreReduce）等。
    参数格式：宠物名,数值（如 云球球,0）
]]

--- 内部通用：设置宠物单项状态
--- @param param string 参数（宠物名,数值）
--- @param PC userdata 玩家控制器
--- @param attrName string 状态属性名
local function SetSinglePetStatus(self, param, PC, attrName)
    if not UGCGameSystem.IsServer() then
        return
    end

    local namePart, valuePart = string.match(param or "", "([^,]+),([^,]+)")
    local petName = namePart and tostring(namePart) or nil
    local target = valuePart and tonumber(valuePart) or nil
    if not petName or target == nil then
        ugcprint("【gm灰度测试+设置" .. attrName .. "】错误: 参数格式应为 宠物名,数值")
        return
    end

    local pet = FindPetByName(PC, petName)
    if not pet then
        ugcprint("【gm灰度测试+设置" .. attrName .. "】错误: 未找到宠物 " .. tostring(petName))
        return
    end

    local current = tonumber(UGCAttributeSystem.GetGameAttributeValue(pet, attrName)) or 0
    local statusOk, statusResult = pcall(function()
        return pet:StatusChange(target - current, attrName)
    end)
    if not statusOk or statusResult == false then
        ugcprint("【gm灰度测试+设置" .. attrName .. "】错误: 设置失败, Error=" .. tostring(statusResult))
        return
    end
    ugcprint("【gm灰度测试+设置" .. attrName .. "】设置成功: 宠物=" .. tostring(petName) .. ", " .. attrName .. " " .. tostring(current) .. " -> " .. tostring(target))
end

-- 生命值
function GrayTestCommands.S_GraySetPetHP(self, param, PC)
    SetSinglePetStatus(self, param, PC, "HP")
end

-- 饥饿度
function GrayTestCommands.S_GraySetPetHunger(self, param, PC)
    SetSinglePetStatus(self, param, PC, "Hunger")
end

-- 清洁度
function GrayTestCommands.S_GraySetPetCleanliness(self, param, PC)
    SetSinglePetStatus(self, param, PC, "Cleanliness")
end

-- 心情值
function GrayTestCommands.S_GraySetPetMood(self, param, PC)
    SetSinglePetStatus(self, param, PC, "Mood")
end

--[[
    指令3：发放绿洲币商品/道具/礼包/月卡/季卡
    支持：
      - 数字 ItemID：背包道具（UGCBackpackSystemV2.AddItemV2）
      - 9000017（月卡）9000018（季卡）9000046（改名卡）
      - monthcard/yueka（月卡 +30天/个） seasoncard/jika（季卡 +90天/个）
      - luxurygiftbag/luxury（豪华礼包） topgiftbag/top（顶级礼包）
    参数格式：商品名或ID,数量（如 monthcard,1）
]]
function GrayTestCommands.S_GrayGrantCommodity(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local itemPart, countPart = string.match(param or "", "([^,]+),([^,]+)")
    local itemKey = itemPart and tostring(itemPart) or nil
    local count = countPart and tonumber(countPart) or 1
    if not itemKey then
        ugcprint("【gm灰度测试+S_GrayGrantCommodity】错误: 参数格式应为 商品名或ID,数量")
        return
    end

    local PlayerPawn = Context.GetPlayerPawnByPC(PC)
    if not PlayerPawn then
        ugcprint("【gm灰度测试+S_GrayGrantCommodity】错误: 无法获取玩家Pawn")
        return
    end

    local itemID = tonumber(itemKey)
    if itemID then
        if itemID == 9000017 then -- 月卡
            local cur = tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "MonthlyCard")) or 0
            UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "MonthlyCard", cur + 30 * count)
            ugcprint("【gm灰度测试+S_GrayGrantCommodity】发放月卡成功: +" .. tostring(30 * count) .. " 天")
            return
        elseif itemID == 9000018 then -- 季卡
            local cur = tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "SeasonalCard")) or 0
            UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "SeasonalCard", cur + 90 * count)
            ugcprint("【gm灰度测试+S_GrayGrantCommodity】发夏季卡成功: +" .. tostring(90 * count) .. " 天")
            return
        elseif itemID == 9000046 then -- 改名卡
            local cur = tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "NameCount")) or 0
            UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "NameCount", cur + count)
            ugcprint("【gm灰度测试+S_GrayGrantCommodity】发放改名卡成功: +" .. tostring(count))
            return
        else -- 背包道具
            UGCBackpackSystemV2.AddItemV2(PlayerPawn, itemID, count)
            ugcprint("【gm灰度测试+S_GrayGrantCommodity】发放道具成功: ItemID=" .. tostring(itemID) .. " x" .. tostring(count))
            return
        end
    end

    local key = string.lower(itemKey)
    if key == "monthcard" or key == "yueka" then
        local cur = tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "MonthlyCard")) or 0
        UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "MonthlyCard", cur + 30 * count)
        ugcprint("【gm灰度测试+S_GrayGrantCommodity】发放月卡成功: +" .. tostring(30 * count) .. " 天")
    elseif key == "seasoncard" or key == "jika" then
        local cur = tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "SeasonalCard")) or 0
        UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "SeasonalCard", cur + 90 * count)
        ugcprint("【gm灰度测试+S_GrayGrantCommodity】发夏季卡成功: +" .. tostring(90 * count) .. " 天")
    elseif key == "luxurygiftbag" or key == "luxury" then
        local cur = tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "LuxuryGiftBag")) or 0
        UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "LuxuryGiftBag", cur + count)
        ugcprint("【gm灰度测试+S_GrayGrantCommodity】发放豪华礼包成功: +" .. tostring(count))
    elseif key == "topgiftbag" or key == "top" then
        local cur = tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "TopGiftBag")) or 0
        UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "TopGiftBag", cur + count)
        ugcprint("【gm灰度测试+S_GrayGrantCommodity】发放顶级礼包成功: +" .. tostring(count))
    else
        ugcprint("【gm灰度测试+S_GrayGrantCommodity】错误: 未知商品 " .. tostring(itemKey))
    end
end

--[[
    指令4：模拟时间（拆分为独立指令，参数只输入数值，不输入操作符）
      - S_GraySetDateTime   输入具体年月日时分（秒固定为0），如 2026-07-25 14:30
      - S_GraySetDayOffset  输入整数天数，修改时间为 N 天后（负数为过去）
]]

--- 内部通用：获取玩家签到组件与存档数据
--- @return Comp, Data, eventIDs, errorMsg
local function GetSignInData(PC, eventID)
    local compOk, Comp = pcall(function()
        return SignInEventManager:GetSignInEventComponent(PC)
    end)
    if not compOk or not Comp then
        return nil, nil, nil, "无法获取签到组件，请先打开一次签到界面初始化组件"
    end

    local readOk, Data = pcall(function()
        return Comp:ReadData()
    end)
    if not readOk or type(Data) ~= "table" then
        return nil, nil, nil, "读取签到存档失败"
    end

    -- 收集 EventID：指定则用指定，否则遍历存档已有活动；存档为空则用配置表活动
    local eventIDs = {}
    if eventID then
        table.insert(eventIDs, eventID)
    else
        for id in pairs(Data) do
            table.insert(eventIDs, id)
        end
        if #eventIDs == 0 and SignInEventManager.ConfigDatas then
            for id in pairs(SignInEventManager.ConfigDatas) do
                table.insert(eventIDs, id)
            end
        end
    end
    if #eventIDs == 0 then
        return nil, nil, nil, "未找到任何签到活动数据，请先打开一次签到界面"
    end

    return Comp, Data, eventIDs, nil
end

--- 获取真实（未偏移）当前时间戳。
--- 官方签到组件/UI 运行时仍以真实时间判定跨天与已签状态（TimeUtils 虚拟偏移对其无效），
--- 因此所有"重置本日签到"相关的 NextDayTime 都必须以真实日期为基准计算。
--- @return number 真实时间戳（秒）
local function GetRealNowSec()
    local serverSec = UGCGameSystem.GetServerTimeSec()
    if serverSec and serverSec > 0 then
        return serverSec
    end
    return os.time()
end

--- 内部通用：将签到活动显式重置为【本日未签到】。
--- 原理与 S_GraySignInToggle 一致：把 NextDayTime 置为真实今天 0 点，
--- 使真实时间 >= NextDayTime，官方组件与客户端 UI 都会判定为"未签到"（出现今日签到按钮）。
--- 同时按虚拟时间判断是否已跨月：跨月则累计天数归零，并推进下月刷新锚点（NextRefreshTime）。
--- 不依赖官方 RefreshSignInData：其内部用真实时间判断，且从不推进/重置 NextDayTime。
--- @param Comp table 签到组件
--- @param Data table 签到存档数据
--- @param eventIDs table 活动ID列表
local function ForceSignInResetable(Comp, Data, eventIDs)
    local realNow = GetRealNowSec()
    local date = os.date("*t", realNow)
    local realTodayStart = os.time({ year = date.year, month = date.month, day = date.day, hour = 0, min = 0, sec = 0 })
    -- 虚拟时间（含 GM 偏移）：用于判断是否已跨月，跨月则重置累计天数
    local virtualNow = TimeUtils.GetCurrentTimeSec()
    for _, id in ipairs(eventIDs) do
        local eventData = Data[id]
        if eventData == nil or type(eventData) ~= "table" then
            eventData = { DayNum = 0, NextDayTime = 0, SupplementDayNum = 0, NextRefreshTime = 0 }
            Data[id] = eventData
        end
        -- 跨月重置：虚拟时间已到达"下月1号"刷新点（且有签到历史锚点），累计天数归零并推进到下下月
        local nextRefresh = tonumber(eventData.NextRefreshTime) or 0
        if nextRefresh > 0 and virtualNow >= nextRefresh then
            eventData.DayNum = 0
            local vdate = os.date("*t", virtualNow)
            local nextMonth = vdate.month % 12 + 1
            local yearInc = nextMonth == 1 and 1 or 0
            eventData.NextRefreshTime = os.time({ year = vdate.year + yearInc, month = nextMonth, day = 1, hour = 0 })
        end
        eventData.NextDayTime = realTodayStart
    end
    Comp:WriteData(Data)
    Comp:SetSignInEventData(Data)
end

--- 同步模拟时间到客户端；客户端会强制重新打开并刷新签到主界面。
local function SyncSimulatedTimeToClient(PC)
    return pcall(function()
        UnrealNetwork.CallUnrealRPC(PC, PC, "FWDRPC_Call", "C_SyncTimeOffsetForDebug", TimeUtils.GetTimeOffset())
    end)
end

--- 模拟时间变更后触发月卡/季卡每日检测，使卡业务与签到一样立即使用新的模拟时间。
--- @param PC userdata 玩家控制器
--- @return boolean ok 是否执行成功
--- @return string|nil errorInfo 失败原因
local function RunMonthlySeasonCardCheck(PC)
    if not PC then
        return false, "玩家控制器为空"
    end
    local playerKey = UGCGameSystem.GetPlayerKeyByPlayerController(PC)
    if not playerKey or playerKey < 0 then
        return false, "无法获取PlayerKey"
    end
    local ok, errorInfo = pcall(function()
        local PlayerGetMSCard = require("Script.gamemode.PlayerGetMSCard")
        PlayerGetMSCard.PlayerKey = playerKey
        PlayerGetMSCard:Execute()
    end)
    return ok, errorInfo
end

function GrayTestCommands.S_GraySetDateTime(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local input = tostring(param or "")
    -- 兼容用户输入：年月日时分（秒固定为0），如 2026-07-25 14:30；或带秒 2026-07-25 14:30:00
    local year, month, day, hour, minute = string.match(input, "(%d+)%-(%d+)%-(%d+)%s+(%d+):(%d+)")
    if not year then
        year, month, day, hour, minute = string.match(input, "(%d+)/(%d+)/(%d+)%s+(%d+):(%d+)")
    end
    if not year then
        ugcprint("【gm灰度测试+S_GraySetDateTime】错误: 日期格式应为 年月日时分，如 2026-07-25 14:30")
        return
    end
    local targetTimestamp = os.time({ year = tonumber(year), month = tonumber(month), day = tonumber(day), hour = tonumber(hour), min = tonumber(minute), sec = 0 })
    if not targetTimestamp or targetTimestamp <= 0 then
        ugcprint("【gm灰度测试+S_GraySetDateTime】错误: 日期解析失败: " .. input)
        return
    end
    local rawNow = UGCGameSystem.GetServerTimeSec()
    if rawNow and rawNow > 0 then
        TimeUtils.SetTimeOffset(targetTimestamp - rawNow)
    else
        TimeUtils.SetTimeOffset(targetTimestamp - os.time())
    end
    -- 将签到活动显式重置为【本日未签到】（NextDayTime=真实今天0点），保证客户端出现签到按钮。
    local resetDesc = "跳过（未初始化签到组件）"
    local Comp, Data, eventIDs, errorMsg = GetSignInData(PC, nil)
    if not errorMsg then
        local resetOk, resetErr = pcall(function()
            ForceSignInResetable(Comp, Data, eventIDs)
        end)
        resetDesc = resetOk and "签到状态已重置为【未签到】" or ("签到重置失败: " .. tostring(resetErr))
    end
    local cardOk, cardError = RunMonthlySeasonCardCheck(PC)
    local syncOk = SyncSimulatedTimeToClient(PC)
    ugcprint("【gm灰度测试+S_GraySetDateTime】模拟时间已设置为 " .. input .. " (偏移=" .. tostring(TimeUtils.GetTimeOffset()) .. " 秒), 当前游戏时间=" .. os.date("%Y-%m-%d %H:%M:%S", TimeUtils.GetCurrentTimeSec()) .. ", " .. resetDesc .. ", 月卡季卡检测=" .. tostring(cardOk) .. (cardOk and "" or (", 错误=" .. tostring(cardError))) .. ", 客户端同步=" .. tostring(syncOk))
end

--- 修改时间为 N 天后：参数为整数天数（正数未来，负数过去）
function GrayTestCommands.S_GraySetDayOffset(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local value = tonumber(param or "")
    if not value then
        ugcprint("【gm灰度测试+S_GraySetDayOffset】错误: 请只输入整数天数（如 3 表示3天后，-1 表示昨天）")
        return
    end
    TimeUtils.AddTimeOffset(value * 86400)
    local newNow = TimeUtils.GetCurrentTimeSec()
    -- 将签到活动显式重置为【本日未签到】（NextDayTime=真实今天0点），保证客户端出现签到按钮。
    local resetDesc = "跳过（未初始化签到组件）"
    local Comp, Data, eventIDs, errorMsg = GetSignInData(PC, nil)
    if not errorMsg then
        local resetOk, resetErr = pcall(function()
            ForceSignInResetable(Comp, Data, eventIDs)
        end)
        resetDesc = resetOk and "签到状态已重置为【未签到】" or ("签到重置失败: " .. tostring(resetErr))
    end
    local cardOk, cardError = RunMonthlySeasonCardCheck(PC)
    local syncOk = SyncSimulatedTimeToClient(PC)
    ugcprint("【gm灰度测试+S_GraySetDayOffset】时间偏移已调整: " .. tostring(value) .. " 天, 当前游戏时间=" .. os.date("%Y-%m-%d %H:%M:%S", newNow) .. ", " .. resetDesc .. ", 月卡季卡检测=" .. tostring(cardOk) .. (cardOk and "" or (", 错误=" .. tostring(cardError))) .. ", 客户端同步=" .. tostring(syncOk))
end

--[[
    指令4-补充：签到专用 GM 调试指令（需先初始化过签到组件，即玩家至少打开过一次签到界面）
    拆分为 4 个独立指令，参数只输入数字：
      - S_GraySignInQuery   查询签到状态，参数：EventID（可留空或填0=全部）
      - S_GraySignInToggle  重置当前模拟日期的本日签到状态为【未签到】，参数：EventID（可留空）
      - S_GraySignInSetDay  设置累计签到天数，参数：天数
      - S_GraySignInDay     模拟N天后回来签到（偏移N天后按新日期刷新），参数：天数
]]

--- 查询签到状态：参数为 EventID（可留空或填0=全部）
function GrayTestCommands.S_GraySignInQuery(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local eventID = tonumber(param or "")
    if eventID == 0 then
        eventID = nil
    end

    local Comp, Data, eventIDs, errorMsg = GetSignInData(PC, eventID)
    if errorMsg then
        ugcprint("【gm灰度测试+S_GraySignInQuery】错误: " .. errorMsg)
        return
    end

    local now = TimeUtils.GetCurrentTimeSec()
    ugcprint("【gm灰度测试+S_GraySignInQuery】===== 当前签到状态查询 (游戏内时间 " .. os.date("%Y-%m-%d %H:%M:%S", now) .. ") =====")
    for _, id in ipairs(eventIDs) do
        local d = Data[id]
        if d == nil or type(d) ~= "table" then
            ugcprint("【gm灰度测试+S_GraySignInQuery】活动 " .. tostring(id) .. " : 无数据（未初始化）")
        else
            local nextDay = d.NextDayTime or 0
            local signedToday = now < nextDay
            local supplement = d.SupplementDayNum or 0
            local dayNum = d.DayNum or 0
            local config = SignInEventManager and SignInEventManager.GetEventConfigData and SignInEventManager:GetEventConfigData(id)
            local maxDays = (config and config.Awards and #config.Awards) or "?"
            ugcprint("【gm灰度测试+S_GraySignInQuery】活动 " .. tostring(id) .. " : 本日" .. (signedToday and "【已签到】" or "【未签到】") .. ", 累计天数=" .. tostring(dayNum) .. "/" .. tostring(maxDays) .. ", 补签数=" .. tostring(supplement) .. ", 下次可签时间=" .. tostring(os.date("%Y-%m-%d %H:%M:%S", nextDay)) .. " (" .. tostring(nextDay) .. ")")
        end
    end
end

--- 重置当前模拟日期的本日签到状态为【未签到】。
--- 已签到时回退当天累计签到数；未签到时保留原累计进度，不跳到下一签到日。
--- 参数为 EventID（可留空=自动检测全部活动）
function GrayTestCommands.S_GraySignInToggle(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local eventID = tonumber(param or "")
    if eventID == 0 then
        eventID = nil
    end

    local now = TimeUtils.GetCurrentTimeSec()

    local Comp, Data, eventIDs, errorMsg = GetSignInData(PC, eventID)
    if errorMsg then
        ugcprint("【gm灰度测试+S_GraySignInToggle】错误: " .. errorMsg)
        return
    end

    -- 用真实时间计算"今天0点"：若用虚拟时间，N天后执行 toggle 会把 NextDayTime 推到未来，
    -- 而客户端仍按真实时间判定为"已签"，导致重置无效。
    local realNow = GetRealNowSec()
    local date = os.date("*t", realNow)
    local todayStart = os.time({ year = date.year, month = date.month, day = date.day, hour = 0, min = 0, sec = 0 })
    local resetCount = 0
    local ok, resetErr = pcall(function()
        for _, id in ipairs(eventIDs) do
            local eventData = Data[id]
            if eventData == nil or type(eventData) ~= "table" then
                eventData = { DayNum = 0, NextDayTime = 0, SupplementDayNum = 0, NextRefreshTime = 0 }
                Data[id] = eventData
            end

            if now < (tonumber(eventData.NextDayTime) or 0) then
                eventData.DayNum = math.max(0, math.floor(tonumber(eventData.DayNum) or 0) - 1)
                resetCount = resetCount + 1
            end
            eventData.NextDayTime = todayStart
        end
        Comp:WriteData(Data)
        Comp:SetSignInEventData(Data)
    end)
    local syncOk = SyncSimulatedTimeToClient(PC)
    ugcprint("【gm灰度测试+S_GraySignInToggle】当前模拟日期已重置为【未签到】：回退本日已签活动=" .. tostring(resetCount) .. "/" .. tostring(#eventIDs) .. ", 当前时间=" .. os.date("%Y-%m-%d %H:%M:%S", now) .. ", 同步=" .. tostring(ok) .. (ok and "" or (" 错误:" .. tostring(resetErr))) .. ", 客户端时间同步=" .. tostring(syncOk))
end

--- 设置累计签到天数：参数为天数
function GrayTestCommands.S_GraySignInSetDay(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local value = tonumber(param or "")
    if not value then
        ugcprint("【gm灰度测试+S_GraySignInSetDay】错误: 请只输入天数（如 7）")
        return
    end

    local Comp, Data, eventIDs, errorMsg = GetSignInData(PC, nil)
    if errorMsg then
        ugcprint("【gm灰度测试+S_GraySignInSetDay】错误: " .. errorMsg)
        return
    end

    for _, id in ipairs(eventIDs) do
        if Data[id] == nil or type(Data[id]) ~= "table" then
            Data[id] = { DayNum = 0, NextDayTime = 0, SupplementDayNum = 0, NextRefreshTime = 0 }
        end
        Data[id].DayNum = math.max(0, math.floor(value))
        ugcprint("【gm灰度测试+S_GraySignInSetDay】活动 " .. tostring(id) .. " 累计签到天数已设置为 " .. tostring(Data[id].DayNum))
    end

    -- 写回存档（更新组件缓存）并通过控制器 RPC 强制刷新客户端签到界面。
    local writeOk, writeError = pcall(function()
        Comp:WriteData(Data)
        Comp:SetSignInEventData(Data)
    end)
    local syncOk = SyncSimulatedTimeToClient(PC)
    ugcprint("【gm灰度测试+S_GraySignInSetDay】签到天数设置完毕，涉及 " .. tostring(#eventIDs) .. " 个活动, 数据同步" .. (writeOk and "成功" or ("失败:" .. tostring(writeError))) .. ", 客户端时间同步=" .. tostring(syncOk))
end

--- 模拟"N 天后回来签到"：将游戏时间偏移 N 天后，并把签到活动重置为【本日未签到】。
--- 参数：天数（正数未来，负数过去）
function GrayTestCommands.S_GraySignInDay(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local value = tonumber(param or "")
    if not value then
        ugcprint("【gm灰度测试+S_GraySignInDay】错误: 请只输入天数（如 1）")
        return
    end

    local Comp, Data, eventIDs, errorMsg = GetSignInData(PC, nil)
    if errorMsg then
        ugcprint("【gm灰度测试+S_GraySignInDay】错误: " .. errorMsg)
        return
    end

    -- 1) 偏移游戏时间 N 天（模拟 N 天后回来）
    TimeUtils.AddTimeOffset(value * 86400)
    local newNow = TimeUtils.GetCurrentTimeSec()

    -- 2) 显式将签到活动重置为【本日未签到】（NextDayTime=真实今天0点），
    --    保证客户端出现"今日签到"按钮；不依赖官方 RefreshSignInData（其不推进 NextDayTime）。
    local ok, resetErr = pcall(function()
        ForceSignInResetable(Comp, Data, eventIDs)
    end)
    local resetDesc = ok and "签到状态已重置为【未签到】" or ("签到重置失败: " .. tostring(resetErr))

    -- 3) 客户端时间偏移同步（内部会强制刷新签到UI）。
    local cardOk, cardError = RunMonthlySeasonCardCheck(PC)
    local syncOk = SyncSimulatedTimeToClient(PC)

    ugcprint("【gm灰度测试+S_GraySignInDay】已模拟 " .. tostring(value) .. " 天后回来签到：游戏时间=" .. os.date("%Y-%m-%d %H:%M:%S", newNow) .. ", " .. resetDesc .. ", 月卡季卡检测=" .. tostring(cardOk) .. (cardOk and "" or (", 错误=" .. tostring(cardError))) .. ", 同步=" .. tostring(ok) .. (ok and "" or (" 错误:" .. tostring(resetErr))) .. ", 客户端时间同步=" .. tostring(syncOk))
end

--[[
    指令5：设置金币数量（验证金币商城购买各档位商品）
    参数格式：金币数量（如 100000）
]]
function GrayTestCommands.S_GraySetGold(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local value = tonumber(param)
    if not value then
        ugcprint("【gm灰度测试+S_GraySetGold】错误: 金币数值无效")
        return
    end

    local PlayerCharacter = Context.GetPlayerCharacterByPC(PC)
    if not PlayerCharacter then
        ugcprint("【gm灰度测试+S_GraySetGold】错误: 无法获取玩家角色")
        return
    end

    AttributeHelper.setValue(PlayerCharacter, "Gold", value)
    local newValue = AttributeHelper.getValue(PlayerCharacter, "Gold")
    ugcprint("【gm灰度测试+S_GraySetGold】金币已设置: " .. tostring(newValue))
end

return GrayTestCommands
