UGCGameSystem.UGCRequire('Script.GameAttribute.game_attribute_type')
local UGCGlobalDamageCalculation = {}

function UGCGlobalDamageCalculation:GetCalculationResult(Context, ExtraResult)
    local VictimActor = UGCAttributeSystem.GetVictimFromContext(Context)       --受害者
    local Causer = UGCAttributeSystem.GetCauserFromContext(Context)             --枪等武器或者人(空手情况)
    local InstigatorController = UGCAttributeSystem.GetInstigatorFromContext(Context)  --攻击者的Controller
    local CauserActor = UGCGameSystem.GetPlayerPawnByPlayerController(InstigatorController)  --攻击者角色
    ugcprint("[UGCGlobalDamageCalculation] Context CauserActor=" .. tostring(CauserActor) .. ", VictimActor=" .. tostring(VictimActor))

    -- 获取原始伤害数值
    local SkillAttack = UGCAttributeSystem.GetSourceMagnitudeFromContext(Context)

    -- 从攻击者Pawn的属性系统读取CP和玩家伤害加成。
    -- 伤害基础值优先使用CP（无视武器基础伤害）。
    local combatPower = 0
    local playerDamageRateAdd = 0
    if CauserActor then
        combatPower = UGCAttributeSystem.GetGameAttributeValue(CauserActor, "CP") or 0
        playerDamageRateAdd = tonumber(UGCAttributeSystem.GetGameAttributeValue(CauserActor, "PlayerDamageRateAdd")) or 0
        ugcprint(string.format("[UGCGlobalDamageCalculation] CauserActor=%s, CP=%d, PlayerDamageRateAdd=%.4f", tostring(CauserActor), combatPower, playerDamageRateAdd))
    end
    if combatPower > 0 then
        SkillAttack = combatPower 
        ugcprint(string.format("[UGCGlobalDamageCalculation] 使用CP伤害: CP=%d, damage=%.1f", combatPower, SkillAttack))
    else
        ugcprint(string.format("[UGCGlobalDamageCalculation] 无CP属性(CauserActor=%s), 使用武器原始伤害: %.1f", tostring(CauserActor), SkillAttack))
    end

    -- 玩家伤害加成乘区：伤害 = 基础战力/伤害 * (1 + PlayerDamageRateAdd / 100)。
    local playerDamageMultiplier = 1 + playerDamageRateAdd
    SkillAttack = SkillAttack * playerDamageMultiplier
    ugcprint(string.format("[UGCGlobalDamageCalculation] 玩家伤害乘区: PlayerDamageRateAdd=%.4f, multiplier=%.4f, damage=%.1f", playerDamageRateAdd, playerDamageMultiplier, SkillAttack))

    -- 信号值倍率调整
    local CurrentSignalHP = tonumber(UGCAttributeSystem.GetGameAttributeValue(VictimActor, "SignalHP")) or 0
    local MaxSignalHP = tonumber(UGCAttributeSystem.GetGameAttributeValueMax(VictimActor, "SignalHP")) or 0
    local SignalHPPercent = 0
    if MaxSignalHP > 0 then
        SignalHPPercent = (CurrentSignalHP / MaxSignalHP) * 100
    else
        ugcprint(string.format("[UGCGlobalDamageCalculation] SignalHP最大值无效，跳过信号倍率: 当前=%s, 最大=%s", tostring(CurrentSignalHP), tostring(MaxSignalHP)))
    end
    ugcprint(string.format("[UGCGlobalDamageCalculation] 信号值=%.1f%%, 当前/最大=%.0f/%.0f", SignalHPPercent, CurrentSignalHP, MaxSignalHP))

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
            ugcprint("[UGCGlobalDamageCalculation] GM_PlayerInvincible -- 玩家无敌，伤害置0")
            return SkillAttack, ExtraResult
        end
    end

    ugcprint(string.format("[UGCGlobalDamageCalculation] 最终伤害=%.1f", SkillAttack))
    return SkillAttack, ExtraResult
end

return UGCGlobalDamageCalculation
