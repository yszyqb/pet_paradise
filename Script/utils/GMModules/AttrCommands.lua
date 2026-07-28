---@class AttrCommands
---@description GM属性调试命令模块：调整/查看玩家属性
local AttrCommands = {}

local Context = require("Script.utils.GMModules.Context")
local AttributeHelper = require("Script.Common.Attribute.AttributeHelper")

-- 玩家属性名列表（与 UGCPlayerPawn.PlayerAttributeNames 保持一致）
local PlayerAttrNames = {
    "Gold",                    -- 金币
    "MonthlyCard",             -- 月卡天数
    "SeasonalCard",            -- 季卡天数
    "LuxuryGiftBag",           -- 豪华礼包
    "AdvTrust",                -- 高级信任度
    "PermTrust",               -- 永久信任度
    "TopGiftBag",              -- 顶级礼包
    "WorkIncome",              -- 打工收入
    "WorkDouble",              -- 打工双倍
    "ExitTime",                -- 退出时间
    "OfflineIncomeTime",       -- 离线收益时间
    "PermanentTrustPrivilege", -- 永久信任特权
    "DaylityWorkCount",        -- 每日打工次数
    "DaylityPerfectWorkCount", -- 每日完美打工次数
}

--- 服务端：设置玩家属性值
--- @param self table GM对象
--- @param param string 格式: AttrName,Value（如 Gold,1000）
--- @param PC userdata 玩家控制器
function AttrCommands.S_AttrSetValue(self, param, PC)
    ugcprint("【AttrCommands+S_AttrSetValue】=== 开始[设置属性值] ===")
    if not UGCGameSystem.IsServer() then
        ugcprint("【AttrCommands+S_AttrSetValue】当前不是服务器端，跳过")
        return
    end

    local AttrName, ValueStr = string.match(param, "([^,]+),([^,]+)")
    if not AttrName or not ValueStr then
        ugcprint("【AttrCommands+S_AttrSetValue】参数格式错误，期望: AttrName,Value")
        return
    end
    AttrName = AttrName:match("^%s*(.-)%s*$")  -- trim
    ValueStr = ValueStr:match("^%s*(.-)%s*$")
    local Value = tonumber(ValueStr)
    if not Value then
        ugcprint("【AttrCommands+S_AttrSetValue】Value格式错误: " .. tostring(ValueStr))
        return
    end

    local PlayerCharacter = Context.GetPlayerCharacterByPC(PC)
    if not PlayerCharacter then
        ugcprint(string.format("【AttrCommands+S_AttrSetValue】找不到玩家角色 PC=%s", tostring(PC)))
        return
    end

    local OldValue = AttributeHelper.getValue(PlayerCharacter, AttrName) or 0
    local bOK = AttributeHelper.setValue(PlayerCharacter, AttrName, Value)
    ugcprint(string.format("【AttrCommands+S_AttrSetValue】%s: %s → %s, 结果=%s", AttrName, tostring(OldValue), tostring(Value), tostring(bOK)))
    ugcprint("【AttrCommands+S_AttrSetValue】=== [设置属性值]完毕 ===")
end

--- 服务端：增减玩家属性值
--- @param self table GM对象
--- @param param string 格式: AttrName,Delta（如 Gold,500 或 Gold,-200）
--- @param PC userdata 玩家控制器
function AttrCommands.S_AttrAddValue(self, param, PC)
    ugcprint("【AttrCommands+S_AttrAddValue】=== 开始[增减属性值] ===")
    if not UGCGameSystem.IsServer() then
        ugcprint("【AttrCommands+S_AttrAddValue】当前不是服务器端，跳过")
        return
    end

    local AttrName, DeltaStr = string.match(param, "([^,]+),([^,]+)")
    if not AttrName or not DeltaStr then
        ugcprint("【AttrCommands+S_AttrAddValue】参数格式错误，期望: AttrName,Delta")
        return
    end
    AttrName = AttrName:match("^%s*(.-)%s*$")
    DeltaStr = DeltaStr:match("^%s*(.-)%s*$")
    local Delta = tonumber(DeltaStr)
    if not Delta then
        ugcprint("【AttrCommands+S_AttrAddValue】Delta格式错误: " .. tostring(DeltaStr))
        return
    end
    if Delta == 0 then
        ugcprint("【AttrCommands+S_AttrAddValue】Delta=0，跳过")
        return
    end

    local PlayerCharacter = Context.GetPlayerCharacterByPC(PC)
    if not PlayerCharacter then
        ugcprint(string.format("【AttrCommands+S_AttrAddValue】找不到玩家角色 PC=%s", tostring(PC)))
        return
    end

    local OldValue = AttributeHelper.getValue(PlayerCharacter, AttrName) or 0
    local bOK = AttributeHelper.addValue(PlayerCharacter, AttrName, Delta)
    local NewValue = AttributeHelper.getValue(PlayerCharacter, AttrName) or 0
    local DeltaStr2 = Delta > 0 and string.format("+%s", Delta) or tostring(Delta)
    ugcprint(string.format("【AttrCommands+S_AttrAddValue】%s: %s %s → %s, 结果=%s", AttrName, tostring(OldValue), DeltaStr2, tostring(NewValue), tostring(bOK)))
    ugcprint("【AttrCommands+S_AttrAddValue】=== [增减属性值]完毕 ===")
end

--- 服务端：查询指定玩家属性值
--- @param self table GM对象
--- @param param string 属性名（如 Gold）
--- @param PC userdata 玩家控制器
function AttrCommands.S_AttrViewValue(self, param, PC)
    ugcprint("【AttrCommands+S_AttrViewValue】=== 开始[查询属性值] ===")
    if not UGCGameSystem.IsServer() then
        ugcprint("【AttrCommands+S_AttrViewValue】当前不是服务器端，跳过")
        return
    end

    local AttrName = param and param:match("^%s*(.-)%s*$")
    if not AttrName or AttrName == "" then
        ugcprint("【AttrCommands+S_AttrViewValue】参数格式错误，期望: AttrName")
        return
    end

    local PlayerCharacter = Context.GetPlayerCharacterByPC(PC)
    if not PlayerCharacter then
        ugcprint(string.format("【AttrCommands+S_AttrViewValue】找不到玩家角色 PC=%s", tostring(PC)))
        return
    end

    local Value = AttributeHelper.getValue(PlayerCharacter, AttrName) or 0
    ugcprint(string.format("【AttrCommands+S_AttrViewValue】%s = %s", AttrName, tostring(Value)))
    ugcprint("【AttrCommands+S_AttrViewValue】=== [查询属性值]完毕 ===")
end

--- 服务端：查看所有常用属性
--- @param self table GM对象
--- @param param string|nil 参数（当前未使用）
--- @param PC userdata 玩家控制器
function AttrCommands.S_AttrViewAll(self, param, PC)
    ugcprint("【AttrCommands+S_AttrViewAll】=== 开始[查看所有属性] ===")
    if not UGCGameSystem.IsServer() then
        ugcprint("【AttrCommands+S_AttrViewAll】当前不是服务器端，跳过")
        return
    end

    local PlayerCharacter = Context.GetPlayerCharacterByPC(PC)
    if not PlayerCharacter then
        ugcprint(string.format("【AttrCommands+S_AttrViewAll】找不到玩家角色 PC=%s", tostring(PC)))
        return
    end

    ugcprint("【AttrCommands+S_AttrViewAll】====== 玩家属性列表 ======")
    for _, attrName in ipairs(PlayerAttrNames) do
        local Value = AttributeHelper.getValue(PlayerCharacter, attrName) or 0
        ugcprint("【AttrCommands+S_AttrViewAll】" .. string.format("  %-25s = %s", attrName, tostring(Value)))
    end
    ugcprint("【AttrCommands+S_AttrViewAll】====== 属性列表结束 ======")
    ugcprint("【AttrCommands+S_AttrViewAll】=== [查看所有属性]完毕 ===")
end

----------------------------------------------------------------------
-- GM 天赋满级命令
----------------------------------------------------------------------

--- 服务端：将角色天赋属性全部升到满级
--- GM 调用格式: TalentMaxAll
--- @param self table GM对象
--- @param param string|nil 参数（未使用）
--- @param PC userdata 玩家控制器
function AttrCommands.S_TalentMaxAll(self, param, PC)
    ugcprint("【AttrCommands+S_TalentMaxAll】=== 开始[天赋全部升到满级] ===")
    if not UGCGameSystem.IsServer() then
        ugcprint("【AttrCommands+S_TalentMaxAll】当前不是服务器端，跳过")
        return
    end

    local PlayerCharacter = Context.GetPlayerCharacterByPC(PC)
    if not PlayerCharacter then
        ugcprint(string.format("【AttrCommands+S_TalentMaxAll】找不到玩家角色 PC=%s", tostring(PC)))
        return
    end

    -- 天赋满级配置（与 CF_KHDRPC.ServerRPC_UpgradeTalent 的 talentConfig 一致）
    local talentMaxValues = {
        PetSizeAddRate         = 0.5,   -- 体型增大 50%
        PetWorkIncomeRateAdd   = 0.5,   -- 打工收益加成 50%
        PetHealthMaxAdd        = 200,   -- 生命上限 +100
        PetHungerMaxAdd        = 200,   -- 饥饿上限 +100
        PetMoodMaxAdd          = 200,   -- 心情上限 +100
        PetCleanMaxAdd         = 200,   -- 清洁上限 +100
        PetWorkTimeReduceTotal = 55,    -- 打工时间缩减 55s（已达上限）
        PlayerDamageRateAdd    = 0.5,   -- 伤害加成 50%
    }

    -- 天赋→宠物属性映射
    local talentToPetAttr = {
        PetHealthMaxAdd  = "HP",
        PetHungerMaxAdd  = "Hunger",
        PetMoodMaxAdd    = "Mood",
        PetCleanMaxAdd   = "Cleanliness",
    }

    for attrName, maxValue in pairs(talentMaxValues) do
        local oldValue = UGCAttributeSystem.GetGameAttributeValue(PlayerCharacter, attrName) or 0
        local bOK, err = pcall(function()
            UGCAttributeSystem.SetGameAttributeValue(PlayerCharacter, attrName, maxValue)
        end)
        local newValue = UGCAttributeSystem.GetGameAttributeValue(PlayerCharacter, attrName) or 0
        if bOK then
            ugcprint(string.format("【AttrCommands+S_TalentMaxAll】%s: %s → %s ✅", attrName, tostring(oldValue), tostring(newValue)))
            -- 同步给所有仓库宠物的对应属性
            local petAttrName = talentToPetAttr[attrName]
            if petAttrName and PC.WarehouseData then
                local diff = newValue - oldValue
                for i = 0, PC.WarehouseData.Num() - 1 do
                    local entry = PC.WarehouseData.Get(i)
                    if entry and entry.PetActor then
                        local curVal = UGCAttributeSystem.GetGameAttributeValue(entry.PetActor, petAttrName) or 0
                        UGCAttributeSystem.SetGameAttributeValue(entry.PetActor, petAttrName, curVal + diff)
                    end
                end
            end
        else
            ugcprint(string.format("【AttrCommands+S_TalentMaxAll】%s 设置失败: %s ❌", attrName, tostring(err)))
        end
    end

    ugcprint("【AttrCommands+S_TalentMaxAll】=== [天赋全部升到满级]完毕 ===")
end

return AttrCommands
