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
local UGCGlobalDamageCalculation = {}

function UGCGlobalDamageCalculation:GetCalculationResult(Context, ExtraResult)
    local VictimActor = UGCAttributeSystem.GetVictimFromContext(Context)       --受害者
    local Causer = UGCAttributeSystem.GetCauserFromContext(Context)             --枪等武器或者人(空手情况)
    local InstigatorController = UGCAttributeSystem.GetInstigatorFromContext(Context)  --攻击者的Controller
    local CauserActor = UGCGameSystem.GetPlayerPawnByPlayerController(InstigatorController)  --攻击者角色
    --[[ output log disabled ]]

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

    -- 玩家伤害加成乘区：伤害 = 基础战力/伤害 * (1 + PlayerDamageRateAdd / 100)。
    local playerDamageMultiplier = 1 + playerDamageRateAdd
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
