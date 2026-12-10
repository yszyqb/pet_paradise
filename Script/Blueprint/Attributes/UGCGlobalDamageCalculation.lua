-- PIE.CheckLua 校验阶段 UGCGameSystem.UGCRequire 尚未挂载，顶层直接调用会导致整个文件校验失败并弹框。
-- 这里包一层兼容：优先走引擎 UGCRequire，不可用时退回标准 require，仍失败则静默跳过（校验阶段不阻断）。
local function SafeUGCRequire(Path)
    if UGCGameSystem and UGCGameSystem.UGCRequire then
        return UGCGameSystem.UGCRequire(Path)
    end
    local LoadOk, Module = pcall(require, Path)
    return LoadOk and Module or nil
end
SafeUGCRequire('Script.GameAttribute.game_attribute_type')
local PetProgressionCalc = SafeUGCRequire('Script.Common.Utils.PetProgressionCalc')
local UGCGlobalDamageCalculation = {}

-- 判断对象是否为有效 Actor。校验阶段 UE 可能不可用，退回非空判断。
local function IsValidActor(Actor)
    if not Actor then
        return false
    end

    if UE and UE.IsValid then
        local Ok, Valid = pcall(function()
            return UE.IsValid(Actor)
        end)
        if Ok then
            return Valid == true
        end
    end

    return true
end

-- 读取玩家 Pawn 的正整数 PlayerKey；非玩家对象（如宠物/野怪引擎可能返回 -1）或接口异常时返回 nil。
local function GetPlayerKey(Pawn)
    if not IsValidActor(Pawn) then
        return nil
    end

    local Ok, PlayerKey = pcall(function()
        return UGCGameSystem.GetPlayerKeyByPlayerPawn(Pawn)
    end)
    local KeyNum = tonumber(PlayerKey)
    if Ok and KeyNum ~= nil and KeyNum > 0 then
        return KeyNum
    end

    return nil
end

-- 读取玩家队伍 ID；无效 PlayerKey（<=0）或未知队号（<0）均返回 nil。
local function GetTeamId(PlayerKey)
    local KeyNum = tonumber(PlayerKey)
    if KeyNum == nil or KeyNum <= 0 then
        return nil
    end

    local Ok, TeamId = pcall(function()
        return UGCTeamSystem.GetTeamIDByPlayerKey(KeyNum)
    end)
    local TeamNum = tonumber(TeamId)
    if Ok and TeamNum ~= nil and TeamNum >= 0 then
        return TeamNum
    end

    return nil
end

-- 宠物类型门卫：只对 Pet_C 及其派生类生效（Pet_Child_C、CatA_C 等均继承 Pet_C）。
-- 类首次使用时加载并缓存；加载失败或 IsA 异常时返回 false，调用方退回原伤害逻辑。
local PET_CLASS_PATH = 'Asset/Blueprint/Prefabs/Monsters/Pet.Pet_C'
local PetClassLoaded = false
local PetClass = nil

local function GetPetClass()
    if PetClassLoaded then
        return PetClass
    end
    PetClassLoaded = true

    local Ok, Class = pcall(function()
        local FullPath = UGCGameSystem.GetUGCResourcesFullPath(PET_CLASS_PATH)
        return UGCObjectUtility.LoadClass(FullPath)
    end)
    if Ok then
        PetClass = Class
    end

    return PetClass
end

-- 宠物主人归属解析：服务端优先使用 SetOwner 写入的 Owner，其次使用宠物自身缓存的 Player。
-- 不使用 GetLocalPlayerState 兜底，避免把本地玩家误判为服务端宠物主人。
local function GetPetOwnerPawn(PetActor)
    if not IsValidActor(PetActor) then
        return nil
    end

    local OwnerOk, Owner = pcall(function()
        return UGCActorComponentUtility.GetOwner(PetActor)
    end)
    if OwnerOk and IsValidActor(Owner) then
        return Owner
    end

    local PlayerOk, Player = pcall(function()
        return PetActor.Player
    end)
    if PlayerOk and IsValidActor(Player) then
        return Player
    end

    return nil
end

-- 同队伤害判定日志：单个脚本实例（DS 进程/对局）最多 20 条，先判额度再拼字符串，避免每击分配。
local TEAM_DAMAGE_LOG_TAG = '[TeammateDamageFilter]'
local TEAM_DAMAGE_LOG_LIMIT = 20
local TeamDamageLogCount = 0

local function GetActorDebugName(Actor)
    if not IsValidActor(Actor) then
        return 'nil'
    end

    -- UGC Lua 绑定不一定导出 GetClass，先从 tostring 提取类名，避免日志全呈 unknown。
    local Desc = tostring(Actor)
    local FromDesc = string.match(Desc, '^ud_object%[([^%s%]]+)')
        or string.match(Desc, '^Object%s+%[([^%s%]]+)')
    if FromDesc and FromDesc ~= '' then
        return FromDesc
    end

    local Ok, Name = pcall(function()
        return Actor:GetClass():GetName()
    end)
    if Ok and Name ~= nil then
        return tostring(Name)
    end

    return 'unknown'
end

-- 只记录判定相关分支；decision=block_teammate 表示本次返回 0，其余表示继续原伤害链。
-- 本日志不记录最终伤害值，实际扣血以 DS 引擎 Pre/Post 伤害为准。
local function LogTeamDamageDecision(Decision, AttackerPlayerKey, AttackerTeamId, VictimActor, VictimKind, VictimPlayerKey, VictimTeamId, OwnerPlayerKey, OwnerTeamId)
    if TeamDamageLogCount >= TEAM_DAMAGE_LOG_LIMIT then
        return
    end
    TeamDamageLogCount = TeamDamageLogCount + 1

    ugcprint(TEAM_DAMAGE_LOG_TAG
        .. ' seq=' .. tostring(TeamDamageLogCount)
        .. ' decision=' .. tostring(Decision)
        .. ' attackerKey=' .. tostring(AttackerPlayerKey)
        .. ' attackerTeam=' .. tostring(AttackerTeamId)
        .. ' victim=' .. tostring(VictimActor)
        .. ' victimClass=' .. GetActorDebugName(VictimActor)
        .. ' victimKind=' .. tostring(VictimKind)
        .. ' victimKey=' .. tostring(VictimPlayerKey)
        .. ' victimTeam=' .. tostring(VictimTeamId)
        .. ' petOwnerKey=' .. tostring(OwnerPlayerKey)
        .. ' petOwnerTeam=' .. tostring(OwnerTeamId))
end

-- 同队伤害过滤：玩家来源命中同队另一名真实玩家 Pawn，或其已归属的 Pet_C 派生宠物时返回 true。
-- 自身对自身不按队号拦截（保留原伤害规则）；对自己宠物沿用旧规则（同队归属仍拦截）。
-- 只处理“玩家来源 -> 玩家/宠物”，野怪、无主宠物、敌方单位、宠物 AI 与其他来源一律走原链。
local function ShouldBlockTeammateDamage(VictimActor, CauserActor)
    local AttackerPlayerKey = GetPlayerKey(CauserActor)
    if AttackerPlayerKey == nil then
        return false
    end

    local AttackerTeamId = GetTeamId(AttackerPlayerKey)
    if AttackerTeamId == nil then
        return false
    end

    -- 受害者先按真实玩家 Pawn 判定；非玩家时只认 Pet_C 派生宠物并读取其 Owner。
    local VictimPlayerKey = GetPlayerKey(VictimActor)
    local VictimKind = 'player'
    local OwnerPlayerKey = VictimPlayerKey
    local OwnerTeamId = nil

    if VictimPlayerKey ~= nil then
        -- 自伤不按队号拦截：同一 PlayerKey 直接回到原伤害规则。
        if VictimPlayerKey == AttackerPlayerKey then
            LogTeamDamageDecision('self_player', AttackerPlayerKey, AttackerTeamId, VictimActor, VictimKind, VictimPlayerKey, nil, nil, nil)
            return false
        end
        OwnerTeamId = GetTeamId(VictimPlayerKey)
    else
        local PetClass = GetPetClass()
        local IsPet = false
        if PetClass ~= nil then
            local IsPetOk, IsPetRes = pcall(function()
                return UGCObjectUtility.IsA(VictimActor, PetClass)
            end)
            IsPet = (IsPetOk and IsPetRes == true)
        end
        if not IsPet then
            -- 兼容兜底：若 Pet_C 父类未命中但目标带宠物档案路径 PetPath，仍按宠物检查主人队归属。
            local PathOk, PetPathVal = pcall(function()
                return VictimActor.PetPath
            end)
            if PathOk and type(PetPathVal) == 'string' and PetPathVal ~= '' then
                IsPet = true
            end
        end
        if not IsPet then
            -- 野怪/其他非玩家非宠物目标不写日志，避免 PvE 命中占满同队证据额度。
            if PetClass == nil then
                LogTeamDamageDecision('pet_class_unavailable', AttackerPlayerKey, AttackerTeamId, VictimActor, 'unknown', nil, nil, nil, nil)
            end
            return false
        end

        VictimKind = 'pet'
        local OwnerPawn = GetPetOwnerPawn(VictimActor)
        OwnerPlayerKey = GetPlayerKey(OwnerPawn)
        if OwnerPlayerKey == nil then
            LogTeamDamageDecision('invalid_owner', AttackerPlayerKey, AttackerTeamId, VictimActor, VictimKind, nil, nil, nil, nil)
            return false
        end
        OwnerTeamId = GetTeamId(OwnerPlayerKey)
    end

    if OwnerTeamId == nil then
        LogTeamDamageDecision('team_unavailable', AttackerPlayerKey, AttackerTeamId, VictimActor, VictimKind, VictimPlayerKey, nil, OwnerPlayerKey, nil)
        return false
    end

    if AttackerTeamId ~= OwnerTeamId then
        LogTeamDamageDecision('different_team', AttackerPlayerKey, AttackerTeamId, VictimActor, VictimKind, VictimPlayerKey, OwnerTeamId, OwnerPlayerKey, OwnerTeamId)
        return false
    end

    LogTeamDamageDecision('block_teammate', AttackerPlayerKey, AttackerTeamId, VictimActor, VictimKind, VictimPlayerKey, OwnerTeamId, OwnerPlayerKey, OwnerTeamId)
    return true
end

function UGCGlobalDamageCalculation:GetCalculationResult(Context, ExtraResult)
    local VictimActor = UGCAttributeSystem.GetVictimFromContext(Context)       --受害者
    local Causer = UGCAttributeSystem.GetCauserFromContext(Context)             --枪等武器或者人(空手情况)
    local InstigatorController = UGCAttributeSystem.GetInstigatorFromContext(Context)  --攻击者的Controller
    local CauserActor = UGCGameSystem.GetPlayerPawnByPlayerController(InstigatorController)  --攻击者角色
    --[[ output log disabled ]]

    -- 同队伤害过滤：玩家命中同队另一名玩家或其已归属宠物时不再结算；其余来源继续原链。
    if ShouldBlockTeammateDamage(VictimActor, CauserActor) then
        return 0, ExtraResult
    end

    -- 获取原始伤害数值
    local SkillAttack = UGCAttributeSystem.GetSourceMagnitudeFromContext(Context)

    -- 从攻击者Pawn的属性系统读取CP和玩家伤害加成。
    -- 伤害基础值优先使用CP（无视武器基础伤害）。
    local combatPower = 0
    local playerDamageRateAdd = 0
    if CauserActor then
        combatPower = UGCAttributeSystem.GetGameAttributeValue(CauserActor, "CP") or 0
        playerDamageRateAdd = tonumber(UGCAttributeSystem.GetGameAttributeValue(CauserActor, "PlayerDamageRateAdd")) or 0
        --[[ output log disabled ]]
    end
    if combatPower > 0 then
        SkillAttack = combatPower 
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end

    -- 玩家伤害加成乘区（接入表 21 账号礼盒池、UR/SSR_03 礼盒加成及祥瑞三灵 10% 3 倍暴击）。
    local playerDamageMultiplier = 1 + playerDamageRateAdd
    if PetProgressionCalc and PetProgressionCalc.ComputeBoxDamageMultiplier then
        playerDamageMultiplier = PetProgressionCalc.ComputeBoxDamageMultiplier(InstigatorController, playerDamageRateAdd)
    end
    SkillAttack = SkillAttack * playerDamageMultiplier
    --[[ output log disabled ]]

    -- 信号值倍率调整
    local CurrentSignalHP = tonumber(UGCAttributeSystem.GetGameAttributeValue(VictimActor, "SignalHP")) or 0
    local MaxSignalHP = tonumber(UGCAttributeSystem.GetGameAttributeValueMax(VictimActor, "SignalHP")) or 0
    local SignalHPPercent = 0
    if MaxSignalHP > 0 then
        SignalHPPercent = (CurrentSignalHP / MaxSignalHP) * 100
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]

    if SignalHPPercent > 0 and SignalHPPercent <= 25 then
        SkillAttack = SkillAttack * 1.8
    elseif SignalHPPercent > 25 and SignalHPPercent <= 50 then
        SkillAttack = SkillAttack * 1.5
    elseif SignalHPPercent > 50 and SignalHPPercent <= 75 then
        SkillAttack = SkillAttack * 1.2
    end

    -- 玩家无敌：玩家不会受到任何伤害
    if _G.GM_PlayerInvincible then
        local IsPlayer, PlayerIdOrError = pcall(UGCGameSystem.GetPlayerIdByPawn, UGCGameSystem, VictimActor)
        if IsPlayer and PlayerIdOrError then
            SkillAttack = 0
            --[[ output log disabled ]]
            return SkillAttack, ExtraResult
        end
    end

    --[[ output log disabled ]]
    return SkillAttack, ExtraResult
end

return UGCGlobalDamageCalculation
