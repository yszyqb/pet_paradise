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
local UGCGlobalRecoveryCalculation = {}

function UGCGlobalRecoveryCalculation:GetCalculationResult(Context, ExtraResult)
    local BeRecoveredActor				= UGCAttributeSystem.GetVictimFromContext(Context)      --接受治疗者
    local Causer					= UGCAttributeSystem.GetCauserFromContext(Context)      --枪等武器或者人(空手情况)
    local InstigatorController      = UGCAttributeSystem.GetInstigatorFromContext(Context)  --治疗发起者的Controller
    local CauserActor = UGCGameSystem.GetPlayerPawnByPlayerController(InstigatorController) --治疗发起者
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    
    local RecoveredValue = UGCAttributeSystem.GetSourceMagnitudeFromContext(Context)
    return RecoveredValue, ExtraResult
end

return UGCGlobalRecoveryCalculation
