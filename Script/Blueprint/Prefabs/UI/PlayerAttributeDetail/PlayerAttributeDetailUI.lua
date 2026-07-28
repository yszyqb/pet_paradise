---@class PlayerAttributeDetailUI_C:UAEUserWidget
---@field BoostNumText UTextBlock
---@field CharmValueText UTextBlock
---@field CloseButton UButton
---@field CloseButtonText UTextBlock
---@field Common_Avatar_BP Common_Avatar_BP_C
---@field CPText UTextBlock
---@field DaylityPerfectWorkCountText UTextBlock
---@field DaylityResetDateText UTextBlock
---@field DaylityWorkCountText UTextBlock
---@field GoldText UTextBlock
---@field Image_102 UImage
---@field Image_103 UImage
---@field MonthlyCardText UTextBlock
---@field NameCountText UTextBlock
---@field OfflineIncomeTimeText UTextBlock
---@field PermanentTrustPrivilegeText UTextBlock
---@field PetCleanMaxAddText UTextBlock
---@field PetCountText UTextBlock
---@field PetHealthMaxAddText UTextBlock
---@field PetHungerMaxAddText UTextBlock
---@field PetMaxCharmText UTextBlock
---@field PetMaxLevelText UTextBlock
---@field PetMoodMaxAddText UTextBlock
---@field PetSizeAddRateText UTextBlock
---@field PetWorkIncomeRateAddText UTextBlock
---@field PetWorkNumText UTextBlock
---@field PetWorkTimeReduceTotalText UTextBlock
---@field PlayerAttributeTitle UTextBlock
---@field PlayerDamageRateAddText UTextBlock
---@field PlayerNameText UTextBlock
---@field PlayerUIDText UTextBlock
---@field SeasonalCardText UTextBlock
---@field WorkDoubleText UTextBlock
---@field WorkIncomeText UTextBlock
---@field WorkingLevelText UTextBlock
---@field WorkMaxCountText UTextBlock
---@field WorkPerfectCardText UTextBlock
--Edit Below--

local PlayerAttributeDetailUI = { bInitDoOnce = false } -- 玩家属性详情UI脚本实例。
local TimeUtils = require("Script.Common.Utils.TimeUtils") -- 统一服务器时间工具。
local AvatarClassPath = "/Game/UGC/UITemplate/Common_Avatar_BP.Common_Avatar_BP_C" -- 官方头像控件类路径。

-- 玩家Pawn侧展示的属性名单，包含存档字段与属性系统中被玩家逻辑读取的字段。
local PlayerAttributeDisplayList = {
    { Name = "Gold", Label = "金币", Widget = "GoldText" },
    { Name = "MonthlyCard", Label = "月卡剩余天数", Widget = "MonthlyCardText" },
    { Name = "SeasonalCard", Label = "季卡剩余天数", Widget = "SeasonalCardText" },
    { Name = "BoostNum", Label = "今日剩余助力次数", Widget = "BoostNumText" },
    { Name = "WorkIncome", ValueName = "WorkIncomeTime", FormatMode = "RemainingDuration", Label = "打工收益卡剩余打工收益时间", Widget = "WorkIncomeText" },
    { Name = "WorkDouble", Label = "打工翻倍卡剩余收益次数", Widget = "WorkDoubleText" },
    { Name = "WorkPerfectCard", FormatMode = "RemainingDuration", Label = "完美打工卡剩余时间", Widget = "WorkPerfectCardText" },
    { Name = "WorkMaxCount", Label = "打工次数上限", Widget = "WorkMaxCountText" },
    { Name = "OfflineIncomeTime", FormatMode = "HoursDuration", Label = "托管剩余时长", Widget = "OfflineIncomeTimeText" },
    { Name = "PermanentTrustPrivilege", Label = "永久托管特权", Widget = "PermanentTrustPrivilegeText" },
    { Name = "DaylityWorkCount", Label = "今日打工次数", Widget = "DaylityWorkCountText" },
    { Name = "DaylityPerfectWorkCount", Label = "今日完美打工次数", Widget = "DaylityPerfectWorkCountText" },
    { Name = "DaylityResetDate", Label = "每日重置日期", Widget = "DaylityResetDateText" },
    { Name = "PetWorkTimeReduceTotal", Label = "宠物打工总减时", Widget = "PetWorkTimeReduceTotalText" },
    { Name = "PetSizeAddRate", Label = "宠物体型加成", Widget = "PetSizeAddRateText" },
    { Name = "PetWorkIncomeRateAdd", Label = "宠物打工收益加成", Widget = "PetWorkIncomeRateAddText" },
    { Name = "PetHealthMaxAdd", Label = "宠物健康上限", Widget = "PetHealthMaxAddText" },
    { Name = "PetHungerMaxAdd", Label = "宠物饥饿上限", Widget = "PetHungerMaxAddText" },
    { Name = "PetMoodMaxAdd", Label = "宠物心情上限", Widget = "PetMoodMaxAddText" },
    { Name = "PetCleanMaxAdd", Label = "宠物清洁上限", Widget = "PetCleanMaxAddText" },
    { Name = "PlayerDamageRateAdd", Label = "玩家伤害加成", Widget = "PlayerDamageRateAddText" },
    { Name = "CP", Label = "战力值", Widget = "CPText" },
    { Name = "CharmValue", Label = "玩家总魅力", Widget = "CharmValueText" },
    { Name = "NameCount", Label = "玩家改名次数", Widget = "NameCountText" },
    { Name = "PetWorkNum", Label = "宠物打工数量", Widget = "PetWorkNumText" },
    { Name = "WorkingLevel", Label = "玩家打工等级", Widget = "WorkingLevelText" },
}

-- 需要按百分比显示的属性名称集合。
local PercentAttributeMap = {
    PetSizeAddRate = true,
    PetWorkIncomeRateAdd = true,
    PlayerDamageRateAdd = true,
}


--- 安全读取属性系统值。
---@param Owner userdata 属性持有者。
---@param AttributeName string 属性名称。
---@return number|string|nil 属性值，读取失败返回nil。
local function ReadGameAttribute(Owner, AttributeName)
    local funcName = "ReadGameAttribute" -- 当前函数名。
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】开始: Owner=" .. tostring(Owner) .. ", AttributeName=" .. tostring(AttributeName))
    if Owner and AttributeName then
        local readOk, valueOrError = pcall(function() -- 属性读取结果及返回值。
            return UGCAttributeSystem.GetGameAttributeValue(Owner, AttributeName)
        end)
        if readOk and valueOrError ~= nil then
            ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】成功: AttributeName=" .. tostring(AttributeName) .. ", Value=" .. tostring(valueOrError))
            return valueOrError
        elseif not readOk then
            ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: AttributeName=" .. tostring(AttributeName) .. ", Error=" .. tostring(valueOrError))
        else
            ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: 属性系统返回nil, AttributeName=" .. tostring(AttributeName))
        end
    else
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: Owner或AttributeName无效")
    end
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】结束: 返回nil")
    return nil
end

--- 将时间戳格式化为剩余时长，避免把内部时间戳直接展示给玩家。
---@param RawValue number|string|nil 截止时间戳。
---@return string 剩余时长文本。
local function FormatRemainingDuration(RawValue)
    local funcName = "FormatRemainingDuration" -- 当前函数名。
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】开始: RawValue=" .. tostring(RawValue))
    if RawValue == nil then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: 截止时间戳为空")
        return "未读取"
    end
    local deadline = tonumber(RawValue) -- 截止时间戳数值。
    if deadline == nil then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: 截止时间戳不是数值")
        return "未读取"
    end
    local nowOk, nowOrError = pcall(function() -- 当前服务器时间读取结果。
        return TimeUtils.GetCurrentTimeSec()
    end)
    if not nowOk then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: 当前服务器时间读取失败, Error=" .. tostring(nowOrError))
        return "未读取"
    end
    local nowSeconds = tonumber(nowOrError) or 0 -- 当前服务器时间戳。
    local remainingSeconds = math.max(math.floor(deadline - nowSeconds + 0.5), 0) -- 剩余秒数。
    if remainingSeconds <= 0 then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: 卡已过期或未激活")
        return "未激活"
    end
    local remainingDays = math.floor(remainingSeconds / 86400) -- 剩余天数。
    local remainingHours = math.floor((remainingSeconds % 86400) / 3600) -- 剩余小时数。
    local remainingMinutes = math.floor((remainingSeconds % 3600) / 60) -- 剩余分钟数。
    local remainingSecondsOnly = remainingSeconds % 60 -- 剩余秒数。
    local durationText = "" -- 剩余时长文本。
    if remainingDays > 0 then
        durationText = tostring(remainingDays) .. "天"
    end
    if remainingHours > 0 then
        durationText = durationText .. tostring(remainingHours) .. "小时"
    end
    if remainingMinutes > 0 then
        durationText = durationText .. tostring(remainingMinutes) .. "分"
    end
    if remainingSecondsOnly > 0 or durationText == "" then
        durationText = durationText .. tostring(remainingSecondsOnly) .. "秒"
    end
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】结束: RemainingSeconds=" .. tostring(remainingSeconds) .. ", DurationText=" .. durationText)
    return durationText
end

--- 将小时数格式化为时分秒，用于显示托管剩余时长。
---@param RawValue number|string|nil 托管剩余小时数。
---@return string 时分秒格式的剩余时长文本。
local function FormatHoursDuration(RawValue)
    local funcName = "FormatHoursDuration" -- 当前函数名。
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】开始 RawValue=" .. tostring(RawValue))
    local hoursValue = tonumber(RawValue) -- 托管剩余小时数。
    if hoursValue == nil then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: 托管剩余小时数不是有效数字")
        return "未读取"
    end
    local totalSeconds = math.max(math.floor(hoursValue * 3600 + 0.5), 0) -- 四舍五入后的剩余秒数。
    local hours = math.floor(totalSeconds / 3600) -- 完整小时数。
    local minutes = math.floor((totalSeconds % 3600) / 60) -- 剩余分钟数。
    local seconds = totalSeconds % 60 -- 剩余秒数。
    local durationText = string.format("%02d:%02d:%02d", hours, minutes, seconds) -- 时分秒显示文本。
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】结束 TotalSeconds=" .. tostring(totalSeconds) .. ", DurationText=" .. durationText)
    return durationText
end

--- 格式化属性值并处理状态、时间和百分比显示。
---@param AttributeName string 属性名称。
---@param RawValue number|string|boolean|nil 原始值。
---@param FormatMode string|nil 专用格式模式。
---@return string 显示文本。
local function FormatAttributeValue(AttributeName, RawValue, FormatMode)
    local funcName = "FormatAttributeValue" -- 当前函数名。
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】开始: AttributeName=" .. tostring(AttributeName) .. ", RawValue=" .. tostring(RawValue) .. ", FormatMode=" .. tostring(FormatMode))
    if RawValue == nil then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: 原始值为空")
        return "未读取"
    end
    if AttributeName == "PermanentTrustPrivilege" then
        local rawText = string.lower(tostring(RawValue)) -- 状态原始文本。
        local numericValue = tonumber(RawValue) -- 状态数值。
        local isActivated = RawValue == true or numericValue ~= nil and numericValue > 0 or rawText == "true" or rawText == "active" or rawText == "已激活" -- 是否已激活。
        local statusText = isActivated and "已激活" or "未激活" -- 中文状态文本。
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】结束: PermanentTrustPrivilege=" .. statusText)
        return statusText
    end
    if FormatMode == "RemainingDuration" then
        local durationText = FormatRemainingDuration(RawValue) -- 剩余时长文本。
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】结束: DurationText=" .. durationText)
        return durationText
    end
    if FormatMode == "HoursDuration" then
        local durationText = FormatHoursDuration(RawValue) -- 小时数转换后的剩余时长文本。
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】结束 HoursDurationText=" .. durationText)
        return durationText
    end
    local numericValue = tonumber(RawValue) -- 转换后的数值。
    if numericValue == nil then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: 非数值，保留原值")
        return tostring(RawValue)
    end
    if PercentAttributeMap[AttributeName] then
        local percentText = string.format("%.2f%%", numericValue * 100) -- 百分比显示文本。
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】结束: percentText=" .. percentText)
        return percentText
    end
    local numberText = string.format("%.3f", numericValue) -- 普通数值显示文本。
    numberText = numberText:gsub("(%..-)0+$", "%1"):gsub("%.$", "")
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】结束: numberText=" .. numberText)
    return numberText
end

--- 从宠物数组项解析宠物Actor，兼容直接Actor和带Actor字段的宠物记录。
---@param PetData userdata|table 宠物数组项。
---@return userdata|table|nil 宠物Actor或原始数组项。
---@return boolean 是否从记录字段解析出Actor。
local function ResolvePetActor(PetData)
    local funcName = "ResolvePetActor" -- 当前函数名。
    local petActor = nil -- 解析出的宠物Actor。
    local resolvedFromRecord = false -- 是否从记录的Actor字段解析成功。
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】开始: PetData=" .. tostring(PetData))
    if not PetData then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: PetData为空")
        return nil, false
    end
    local actorOk, actorOrError = pcall(function() -- 记录Actor字段读取结果。
        local actorValue = PetData.Actor -- 宠物记录中的Actor字段。
        if actorValue then
            return actorValue
        end
        return PetData.PetActor -- 兼容旧记录中的PetActor字段。
    end)
    if actorOk and actorOrError then
        petActor = actorOrError
        resolvedFromRecord = true
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: 从宠物记录解析Actor成功, PetActor=" .. tostring(petActor))
    elseif not actorOk then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: 宠物记录Actor字段读取失败, Error=" .. tostring(actorOrError))
    else
        petActor = PetData -- 未找到记录字段时按直接Actor兼容处理。
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: 按直接Actor兼容, PetActor=" .. tostring(petActor))
    end
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】结束: PetActor=" .. tostring(petActor) .. ", ResolvedFromRecord=" .. tostring(resolvedFromRecord))
    return petActor, resolvedFromRecord
end

--- 从宠物记录读取快照字段，供Actor属性不可读时兜底。
---@param PetData userdata|table 宠物数组项。
---@param FieldName string 字段名称。
---@return number|string|nil 字段值。
local function ReadPetRecordField(PetData, FieldName)
    local funcName = "ReadPetRecordField" -- 当前函数名。
    local fieldValue = nil -- 宠物记录字段值。
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】开始: PetData=" .. tostring(PetData) .. ", FieldName=" .. tostring(FieldName))
    if PetData and FieldName then
        local readOk, valueOrError = pcall(function() -- 宠物记录字段读取结果。
            return PetData[FieldName]
        end)
        if readOk then
            fieldValue = valueOrError
            ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】数据: FieldValue=" .. tostring(fieldValue))
        else
            ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: 字段读取失败, Error=" .. tostring(valueOrError))
        end
    else
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: PetData或FieldName无效")
    end
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】结束: FieldValue=" .. tostring(fieldValue))
    return fieldValue
end

--- 汇总玩家控制器中的有效宠物Actor。
---@param PlayerController userdata 玩家控制器。
---@return table 宠物数量、最高等级和最高魅力。
local function BuildPetSummary(PlayerController)
    local funcName = "BuildPetSummary" -- 当前函数名。
    local summary = { Count = 0, MaxLevel = 0, MaxCharm = 0 } -- 宠物汇总结果。
    local petArrayName = "PetDataArr" -- 优先读取的宠物数组名称。
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】开始: PlayerController=" .. tostring(PlayerController))
    if not PlayerController then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: PlayerController为空")
        return summary
    end
    local petDataArr = PlayerController.PetDataArr -- 当前玩家的宠物Actor数组。
    if not petDataArr then
        petArrayName = "PetActorArr"
        petDataArr = PlayerController.PetActorArr -- 兼容辅助模块维护的宠物Actor数组。
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: PetDataArr为空，尝试PetActorArr")
    end
    if not petDataArr then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: PetDataArr和PetActorArr均为空")
        return summary
    end
    local countOk, petArrayCount = pcall(function() -- 宠物数组长度读取结果。
        return #petDataArr
    end)
    if not countOk then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: PetDataArr长度读取失败, Error=" .. tostring(petArrayCount))
        return summary
    end
    for petIndex = 1, petArrayCount do -- 遍历当前玩家所有宠物。
        local petData = petDataArr[petIndex] -- 当前宠物数组项。
        if petData then
            summary.Count = summary.Count + 1
            local petActor, resolvedFromRecord = ResolvePetActor(petData) -- 当前宠物Actor及来源标记。
            local levelValue = nil -- 当前宠物等级属性值。
            local charmValue = nil -- 当前宠物魅力属性值。
            if petActor and (resolvedFromRecord or type(petData) ~= "table") then
                levelValue = ReadGameAttribute(petActor, "Level")
                charmValue = ReadGameAttribute(petActor, "CharmValue")
            else
                ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: 当前数组项是宠物记录，跳过记录对象属性系统读取")
            end
            if levelValue == nil then
                levelValue = ReadPetRecordField(petData, "Level")
            end
            if charmValue == nil then
                charmValue = ReadPetRecordField(petData, "CharmValue")
            end
            local numericLevel = tonumber(levelValue) or 0 -- 当前宠物数值等级。
            local numericCharm = tonumber(charmValue) or 0 -- 当前宠物数值魅力。
            if numericLevel > summary.MaxLevel then
                summary.MaxLevel = numericLevel
            end
            if numericCharm > summary.MaxCharm then
                summary.MaxCharm = numericCharm
            end
            ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】数据: Array=" .. petArrayName .. ", PetIndex=" .. tostring(petIndex) .. ", PetData=" .. tostring(petData) .. ", PetActor=" .. tostring(petActor) .. ", Level=" .. tostring(numericLevel) .. ", CharmValue=" .. tostring(numericCharm))
        else
            ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: 宠物数组项为空, PetIndex=" .. tostring(petIndex))
        end
    end
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】结束: Count=" .. tostring(summary.Count) .. ", MaxLevel=" .. tostring(summary.MaxLevel) .. ", MaxCharm=" .. tostring(summary.MaxCharm))
    return summary
end

--- 安全设置一个独立TextBlock的文本。
---@param Widget userdata TextBlock实例。
---@param TextValue any 要显示的文本值。
---@param WidgetName string 控件名，用于日志。
---@return boolean 是否设置成功。
local function SetTextBlockValue(Widget, TextValue, WidgetName)
    local funcName = "SetTextBlockValue" -- 当前函数名。
    local textValue = TextValue == nil and "" or tostring(TextValue) -- 归一化后的显示文本。
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】开始: WidgetName=" .. tostring(WidgetName) .. ", Widget=" .. tostring(Widget) .. ", TextValue=" .. textValue)
    if not Widget then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: TextBlock为空, WidgetName=" .. tostring(WidgetName))
        return false
    end
    local setOk, setError = pcall(function() -- TextBlock写入结果及错误信息。
        Widget:SetText(textValue)
    end)
    if not setOk then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: TextBlock写入失败, WidgetName=" .. tostring(WidgetName) .. ", Error=" .. tostring(setError))
        return false
    end
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】结束: TextBlock写入成功, WidgetName=" .. tostring(WidgetName))
    return true
end

--- 读取玩家名称和UID等身份数据，不读取玩家等级或段位。
---@param PlayerController userdata 玩家控制器。
---@param PlayerPawn userdata 玩家Pawn。
---@return table 玩家身份数据。
local function BuildPlayerIdentity(PlayerController, PlayerPawn)
    local funcName = "BuildPlayerIdentity" -- 当前函数名。
    local identity = { PlayerState = nil, PlayerName = "未读取", PlayerUID = "未读取", AvatarUID = 0 } -- 玩家身份结果。
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】开始: PlayerController=" .. tostring(PlayerController) .. ", PlayerPawn=" .. tostring(PlayerPawn))
    if not PlayerController then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: PlayerController为空")
        return identity
    end
    local stateOk, stateOrError = pcall(function() -- 玩家状态读取结果。
        return UGCGameSystem.GetPlayerStateByPlayerController(PlayerController)
    end)
    if stateOk and stateOrError then
        identity.PlayerState = stateOrError
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: PlayerState读取成功")
    elseif not stateOk then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: PlayerState读取失败, Error=" .. tostring(stateOrError))
    else
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: PlayerState为空")
    end
    if identity.PlayerState then
        local stateNameOk, stateNameOrError = pcall(function() -- PlayerState名称字段读取结果。
            return identity.PlayerState.PlayerName or identity.PlayerState.NickName or identity.PlayerState.PlayerNickName
        end)
        if stateNameOk and stateNameOrError then
            identity.PlayerName = tostring(stateNameOrError)
            ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: 从PlayerState读取玩家名称成功")
        elseif not stateNameOk then
            ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: PlayerState名称字段读取失败, Error=" .. tostring(stateNameOrError))
        end
        local playerKeyOk, playerKeyOrError = pcall(function() -- PlayerKey读取结果。
            return identity.PlayerState.PlayerKey
        end)
        if playerKeyOk and playerKeyOrError then
            identity.PlayerUID = tostring(playerKeyOrError)
            identity.AvatarUID = tonumber(playerKeyOrError) or 0
        elseif not playerKeyOk then
            ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: PlayerKey读取失败, Error=" .. tostring(playerKeyOrError))
        end
    end
    if identity.PlayerName == "未读取" and PlayerPawn then
        local nameOk, nameOrError = pcall(function() -- 兼容项目现有玩家名称接口的读取结果。
            return UGCPawnAttrSystem.GetPlayerName(PlayerPawn)
        end)
        if nameOk and nameOrError then
            identity.PlayerName = tostring(nameOrError)
            ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: 从Pawn读取玩家名称成功")
        elseif not nameOk then
            ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: 玩家名称读取失败, Error=" .. tostring(nameOrError))
        end
    end
    local uidOk, uidOrError = pcall(function() -- 官方UID接口读取结果。
        return UGCGameSystem.GetUIDByPlayerController(PlayerController)
    end)
    if uidOk and tonumber(uidOrError) and tonumber(uidOrError) > 0 then
        identity.PlayerUID = tostring(uidOrError)
        identity.AvatarUID = tonumber(uidOrError)
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: GetUIDByPlayerController读取成功")
    elseif not uidOk then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: UID读取失败, Error=" .. tostring(uidOrError))
    else
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: UID未就绪，保留PlayerKey回退值")
    end
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】结束: PlayerName=" .. tostring(identity.PlayerName) .. ", PlayerUID=" .. tostring(identity.PlayerUID) .. ", AvatarUID=" .. tostring(identity.AvatarUID))
    return identity
end

--- 创建并挂载官方头像控件到新UI的Border容器。
---@param UI userdata 玩家属性详情UI实例。
---@param PlayerController userdata 玩家控制器。
---@param Identity table 玩家身份数据。
---@return boolean 是否初始化成功。
local function InitPlayerAvatar(UI, PlayerController, Identity)
    local funcName = "InitPlayerAvatar" -- 当前函数名。
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】开始: UI=" .. tostring(UI) .. ", PlayerController=" .. tostring(PlayerController))
    if not UI then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: UI为空")
        return false
    end
    if not UI.PlayerAvatarSlot then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: PlayerAvatarSlot不可用")
        return false
    end
    if not PlayerController then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: PlayerController为空")
        return false
    end
    if not Identity or not Identity.PlayerState then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: 玩家身份或PlayerState不可用")
        return false
    end
    local classOk, avatarClassOrError = pcall(function() -- 官方头像类加载结果。
        return UGCObjectUtility.LoadClass(AvatarClassPath)
    end)
    if not classOk or not avatarClassOrError then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: 官方头像类加载失败, ClassPath=" .. AvatarClassPath .. ", Error=" .. tostring(avatarClassOrError))
        return false
    end
    local widgetOk, avatarWidgetOrError = pcall(function() -- 官方头像Widget创建结果。
        return UserWidget.NewWidgetObjectBP(PlayerController, avatarClassOrError)
    end)
    if not widgetOk or not avatarWidgetOrError then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: 官方头像Widget创建失败, Error=" .. tostring(avatarWidgetOrError))
        return false
    end
    local playerState = Identity.PlayerState -- 当前玩家状态。
    local avatarUID = tonumber(Identity.AvatarUID) or 0 -- 头像接口使用的UID。
    local iconURL = playerState.IconURL or "" -- 平台头像URL。
    local gender = playerState.PlatformGender or 0 -- 平台性别。
    local configureOk, configureError = pcall(function() -- 头像挂载与初始化结果。
        UI.PlayerAvatarSlot:SetContent(avatarWidgetOrError)
        avatarWidgetOrError:InitView(1, avatarUID, iconURL, gender, 0, 0, true, true)
    end)
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】数据: AvatarUID=" .. tostring(avatarUID) .. ", IconURL=" .. tostring(iconURL) .. ", Gender=" .. tostring(gender) .. ", ConfigureOk=" .. tostring(configureOk) .. ", Error=" .. tostring(configureError))
    if not configureOk then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: 头像挂载或InitView失败")
        return false
    end
    UI.PlayerAvatarWidget = avatarWidgetOrError -- 保持头像Widget引用，避免被Lua侧过早回收。
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】结束: 头像已挂载，等级段位参数均为0且外框已忽略")
    return true
end

--- 刷新所有独立文本控件，使设计器可以分别调整每项位置。
---@param UI userdata 玩家属性详情UI实例。
---@param PlayerController userdata 玩家控制器。
---@param PlayerPawn userdata 玩家Pawn。
---@param Identity table 玩家身份数据。
---@return boolean 是否完成刷新流程。
local function RefreshIndependentTextBlocks(UI, PlayerController, PlayerPawn, Identity)
    local funcName = "RefreshIndependentTextBlocks" -- 当前函数名。
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】开始: UI=" .. tostring(UI) .. ", PlayerController=" .. tostring(PlayerController) .. ", PlayerPawn=" .. tostring(PlayerPawn))
    if not UI then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: UI为空")
        return false
    end
    local identityData = Identity or { PlayerName = "未读取", PlayerUID = "未读取" } -- 归一化后的身份数据。
    local petSummary = BuildPetSummary(PlayerController) -- 宠物汇总数据。
    local identityNameOk = SetTextBlockValue(UI.PlayerNameText, "玩家名称: " .. tostring(identityData.PlayerName), "PlayerNameText") -- 玩家名称写入结果。
    local identityUIDOk = SetTextBlockValue(UI.PlayerUIDText, "玩家UID: " .. tostring(identityData.PlayerUID), "PlayerUIDText") -- 玩家UID写入结果。
    local petCountOk = SetTextBlockValue(UI.PetCountText, "现有宠物数量: " .. tostring(petSummary.Count), "PetCountText") -- 宠物数量写入结果。
    local petLevelOk = SetTextBlockValue(UI.PetMaxLevelText, "最高宠物等级: " .. tostring(petSummary.MaxLevel), "PetMaxLevelText") -- 最高宠物等级写入结果。
    local petCharmOk = SetTextBlockValue(UI.PetMaxCharmText, "最高宠物魅力: " .. tostring(petSummary.MaxCharm), "PetMaxCharmText") -- 最高宠物魅力写入结果。
    local successCount = 0 -- 已成功写入的文本数量。
    if identityNameOk then successCount = successCount + 1 end
    if identityUIDOk then successCount = successCount + 1 end
    if petCountOk then successCount = successCount + 1 end
    if petLevelOk then successCount = successCount + 1 end
    if petCharmOk then successCount = successCount + 1 end
    for attributeIndex, attributeConfig in ipairs(PlayerAttributeDisplayList) do
        local valueName = attributeConfig.ValueName or attributeConfig.Name -- 实际读取的属性名称。
        local attributeValue = ReadGameAttribute(PlayerPawn, valueName) -- 当前属性值。
        local displayValue = FormatAttributeValue(attributeConfig.Name, attributeValue, attributeConfig.FormatMode) -- 当前属性显示文本。
        local displayText = attributeConfig.Label .. ": " .. displayValue -- 当前属性完整显示文本。
        local attributeWidget = UI[attributeConfig.Widget] -- 当前属性对应的独立TextBlock。
        local attributeSetOk = SetTextBlockValue(attributeWidget, displayText, attributeConfig.Widget) -- 当前属性文本写入结果。
        if attributeSetOk then successCount = successCount + 1 end
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】属性: Index=" .. tostring(attributeIndex) .. ", Name=" .. tostring(attributeConfig.Name) .. ", ValueName=" .. tostring(valueName) .. ", Value=" .. tostring(displayValue) .. ", SetOk=" .. tostring(attributeSetOk))
    end
    local expectedCount = 5 + #PlayerAttributeDisplayList -- 预期需要写入的文本数量。
    local refreshSuccess = successCount == expectedCount -- 所有独立文本是否都写入成功。
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】结束: SuccessCount=" .. tostring(successCount) .. ", ExpectedCount=" .. tostring(expectedCount) .. ", RefreshSuccess=" .. tostring(refreshSuccess))
    return refreshSuccess
end

--- 校验当前UI是否运行在客户端。
---@param FunctionName string 当前函数名。
---@return boolean 是否允许执行客户端UI逻辑。
local function IsClientUI(FunctionName)
    local funcName = tostring(FunctionName or "IsClientUI") -- 当前函数名。
    local playerController = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器。
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】端侧检查: PlayerController=" .. tostring(playerController))
    if not playerController then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: PlayerController为空")
        return false
    end
    local authorityOk, hasAuthority = pcall(function() -- 控制器权限读取结果。
        return playerController:HasAuthority()
    end)
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】端侧数据: authorityOk=" .. tostring(authorityOk) .. ", HasAuthority=" .. tostring(hasAuthority))
    if not authorityOk then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: HasAuthority读取失败")
        return false
    end
    if hasAuthority then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: 当前为服务端，禁止执行客户端UI逻辑")
        return false
    end
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: 当前为客户端，允许执行UI逻辑")
    return true
end

--- 初始化关闭按钮、头像和所有独立文本控件。
---@return boolean 是否初始化成功。
function PlayerAttributeDetailUI:Construct()
    local funcName = "Construct" -- 当前函数名。
    local ShopLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C')
	UGCWidgetManagerSystem.SetWidgetLayout(ShopLayoutPath)
	-- 初始化头像控件：显示玩家QQ/微信头像
	local PlayerController = UGCGameSystem.GetLocalPlayerController()
	if PlayerController then
		local PlayerState = UGCGameSystem.GetPlayerStateByPlayerController(PlayerController)
		if PlayerState and self.Common_Avatar_BP then
			-- Style=1, UID=PlayerKey, IconURL=头像URL, Gender=性别,
			-- FrameLevel=段位, PlayerLevel=等级, IgnoreFrame=true, IsMySelf=true
			local UID = PlayerState.PlayerKey or 0
			local IconURL = PlayerState.IconURL or ""
			local Gender = PlayerState.PlatformGender or 0
			local FrameLevel = PlayerState.SegmentLevel or 0
			local PlayerLevel = PlayerState.PlayerLevel or 0
			-- ugcprint("【GeRenXinXi+Construct】初始化头像: UID=" .. tostring(UID) .. ", IconURL=" .. tostring(IconURL))
			self.Common_Avatar_BP:InitView(1, UID, IconURL, Gender, FrameLevel, PlayerLevel, true, true)
		end
	end
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】开始: self=" .. tostring(self))
    if not IsClientUI(funcName) then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: 客户端端侧校验未通过")
        return false
    end
    if self.bInitDoOnce then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: 已初始化，跳过重复绑定")
        return true
    end
    local playerController = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器。
    local playerPawn = nil -- 本地玩家Pawn。
    if playerController then
        local pawnOk, pawnOrError = pcall(function() -- 本地玩家Pawn读取结果。
            return UGCGameSystem.GetPlayerPawnByPlayerController(playerController)
        end)
        if pawnOk then
            playerPawn = pawnOrError
        else
            ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: 玩家Pawn读取失败, Error=" .. tostring(pawnOrError))
        end
    else
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: 本地PlayerController为空，属性值将显示为未读取")
    end
    local bindOk, bindError = pcall(function() -- 关闭按钮绑定结果。
        if self.CloseButton and self.CloseButton.OnClicked then
            self.CloseButton.OnClicked:Add(self.CloseButton_OnClicked, self)
            ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: CloseButton绑定成功")
        else
            ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: CloseButton不可用")
        end
    end)
    if not bindOk then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: CloseButton绑定失败, Error=" .. tostring(bindError))
    end
    if self.PlayerAttributeTitle then
        self.PlayerAttributeTitle:SetText("玩家个人详情")
    else
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: PlayerAttributeTitle不可用")
    end
    if self.CloseButtonText then
        self.CloseButtonText:SetText("关闭")
    else
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: CloseButtonText不可用")
    end
    if self.PlayerAttributeText then
        local legacyOk, legacyError = pcall(function() -- 旧合并文本控件隐藏结果。
            self.PlayerAttributeText:SetText("")
            self.PlayerAttributeText:SetVisibility(ESlateVisibility.Collapsed)
        end)
        if not legacyOk then
            ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: 旧合并文本控件隐藏失败, Error=" .. tostring(legacyError))
        else
            ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: 旧合并文本控件已清空并折叠")
        end
    else
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】分支: 未找到旧合并文本控件，继续使用独立TextBlock")
    end
    local identity = BuildPlayerIdentity(playerController, playerPawn) -- 玩家身份数据。
    local avatarOk, avatarError = pcall(function() -- 头像初始化结果。
        return InitPlayerAvatar(self, playerController, identity)
    end)
    if not avatarOk then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: 头像初始化调用异常, Error=" .. tostring(avatarError))
    end
    local refreshOk, refreshError = pcall(function() -- 独立文本刷新结果。
        return RefreshIndependentTextBlocks(self, playerController, playerPawn, identity)
    end)
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】数据: AvatarOk=" .. tostring(avatarOk) .. ", AvatarResult=" .. tostring(avatarError) .. ", RefreshOk=" .. tostring(refreshOk) .. ", RefreshResult=" .. tostring(refreshError) .. ", PlayerController=" .. tostring(playerController) .. ", PlayerPawn=" .. tostring(playerPawn))
    if not refreshOk then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: 独立文本刷新调用异常, Error=" .. tostring(refreshError))
    elseif not refreshError then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: 存在TextBlock未成功写入，请检查蓝图变量名和日志")
    end
    self.bInitDoOnce = true
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】结束: 初始化完成")
    return true
end

--- 关闭并销毁当前玩家属性详情UI。
---@return nil 无返回值。
function PlayerAttributeDetailUI:CloseButton_OnClicked()
    local funcName = "CloseButton_OnClicked" -- 当前函数名。
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】开始: self=" .. tostring(self))
    if not IsClientUI(funcName) then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: 客户端端侧校验未通过，未关闭UI")
        return nil
    end
    local closeOk, closeError = pcall(function() -- UI隐藏和销毁结果。
        local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	    UGCWidgetManagerSystem.SetWidgetLayout(DefaultLayoutPath)
        UGCWidgetManagerSystem.HideWidget(self)
        UGCWidgetManagerSystem.DestroyWidget(self)
    end)
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】数据: closeOk=" .. tostring(closeOk) .. ", Error=" .. tostring(closeError))
    if not closeOk then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: UI关闭或销毁失败")
    else
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】结束: UI已关闭并销毁")
    end
    return nil
end

return PlayerAttributeDetailUI
