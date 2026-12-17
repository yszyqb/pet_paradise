---@module 'UIMotionKit'
---@description 宠物乐园 UI 统一动效库：按钮/卡片/弹窗/加载/页签/列表/数值 的通用动效反馈。
--- 设计依据（已核实的官方资料）：
---   raw/docs/wiki/通用功能/20351_Tween功能.md      —— Tween 只在客户端生效、回调签名 function(Object, Value)
---   raw/docs/api/class/Others/UGCTweenSystem.md    —— TweenFloatValue/TweenVectorValue/MakeConfig/KillTween/BindCompletedDelegate
---   raw/docs/api/cppenum/E/EE/EEasingType.md       —— 缓动枚举名（与 Wiki 示例里的 EaseOutQuad 写法冲突，见 ResolveEasing）
---   raw/docs/api/class/Others/UWidget.md           —— SetRenderScale/SetRenderTranslation/SetRenderOpacity/SetRenderAngle
---   raw/docs/api/class/Others/UButton.md           —— OnClicked/OnPressed/OnReleased/OnHovered/OnUnhovered
---   D:/知识库/和平精英绿洲起源/raw/pet_paradise/蓝图与UI/2026-09-17_UI动效方案与Tween落地.md —— 令牌/状态矩阵/性能约束
--- 硬约束：
---   1. 本库只做展示层动效，禁止用动效修改权威数据（金币/经验/仓库以服务端值为准，动效只做插值展示）。
---   2. 同一控件的同一属性不并行两个 Tween：内部按「owner + 控件 + 属性」分键，起新动画前先销毁旧动画。
---   3. 一个 FTweenHandle 只允许 KillTween 一次（二次 Kill 会触发 Map.h:586 断言 → 客户端卡顿闪退），
---      故所有句柄统一包在「句柄组」{ Handle, Killed, Finished } 里，销毁前先判组，完成回调内只置空不销毁。
local UIMotionKit = {}

UIMotionKit.VERSION = "1.0.0"

-- 总开关与降级开关：减弱动效时直接落到终值（不做插值），供低端机与无障碍选项使用。
UIMotionKit.Enabled = true
UIMotionKit.ReducedMotion = false
-- 动效日志开关。默认**开启**：动效只在「启动/结束」时各打一条（不是每帧），开销可忽略；
-- 关闭日志会让 PIE 里完全看不到动效是否执行，排查成本极高（2026-09-17 实测教训）。
-- 确认动效稳定后如需降噪，在主 UI 初始化处调 UIMotionKit.SetDebug(false) 即可。
UIMotionKit.DEBUG = true

-- Tween 高级配置开关。官方 UGCTweenSystem 文档（TweenFloatValue 的 Config 参数）：
--   「高级配置（可用 UGCTweenSystem.MakeConfig() 创建，不传则使用默认值）」。
-- 实测（2026-09-17 PIE client LuaLog）：传入 MakeConfig 产出的对象后，引擎侧打印
--   ugc env:try to index /Script/UnrealTween.UnrealTweenConfig which does not exist in mt, maybe you want to f2ugc
-- 说明该配置类型在本工程的 UGC Lua 环境里未注册，存在 Tween 创建成功却不推进的风险。
-- 因此默认关闭：传 nil，让引擎使用默认配置（官方支持的用法）。
-- 若后续确认环境已注册该类型，置 UIMotionKit.UseTweenConfig = true 即可恢复高级配置能力。
UIMotionKit.UseTweenConfig = false

-- 动画令牌：时长与缓动。数值来源统一在此，调用点不得再写裸数字（后续接入 MotionConfigTable 时用 ApplyConfig 覆盖）。
local DEFAULT_TOKENS = {
    Instant = { Duration = 0.08, Easing = "QuadOut" },   -- 按下回压
    Fast    = { Duration = 0.15, Easing = "QuadOut" },   -- 悬停高亮、颜色/透明度过渡
    Bounce  = { Duration = 0.22, Easing = "BackOut" },   -- 点击释放回弹（唯一使用 Back 的场景）
    Base    = { Duration = 0.25, Easing = "QuadOut" },   -- 卡片入场、页签滑动、列表项
    Slow    = { Duration = 0.30, Easing = "CubicOut" },  -- 数值滚动、稀有揭晓（硬约束上限 300ms）
    Loop    = { Duration = 0.30, Easing = "SineInOut" }, -- 呼吸「单脉冲」；呼吸感由 yoyo 重复叠加，单段仍 ≤300ms
}

-- 位移/缩放等量值：与网页预览稿 ui-motion-preview.html 的 CSS 数值一一对应。
local DEFAULT_METRICS = {
    HoverScale        = 1.06,  -- 悬停放大
    PressScale        = 0.94,  -- 按下回压
    ReleaseScale      = 1.03,  -- 释放过冲
    CardHoverLift     = -4,    -- 卡片悬停上浮像素
    ListEnterOffset   = 12,    -- 列表项入场位移像素
    PanelEnterScale   = 0.86,  -- 弹窗入场起始缩放
    PanelExitScale    = 0.94,  -- 弹窗退场结束缩放
    PanelExitDuration = 0.18,  -- 弹窗退场时长（退快于进）
    SweepDuration     = 0.62,  -- 光扫单次时长
    SweepDistance     = 160,   -- 光扫位移幅度（像素）
    ListStaggerStep   = 0.04,  -- 列表错峰步长（秒/项）
    LoopMaxActive     = 8,     -- 循环类动效同时活跃上限
    LoopRepeatCount   = 2,     -- 呼吸类默认往返次数（0=只跑一次，避免无限循环堆积）
    SelectTickFromScale = 0.5, -- 选中对勾回弹的起始缩放（Bounce 从该值弹到 1.0）
    RewardFlyEndScale   = 0.6,  -- 奖励图标飞到目标后的收尾缩放
    FloatTextDistance   = 28,   -- 飘字上浮距离（像素）
    BannerOffset        = -120, -- 横幅从视口外滑入的起始 Y 偏移（像素）
    RedDotPulseScale    = 1.25, -- 红点呼吸脉冲峰值缩放
    GuideRingScale      = 1.18, -- 新手引导呼吸光圈峰值缩放
    NodeUnlockOvershoot = 1.15, -- 地图/节点解锁的过冲峰值缩放
    EntryUniformSize    = 100,  -- 主界面入口按钮统一等比 fit 的目标边长（像素）
}

local TOKENS = {}
local METRICS = {}
for k, v in pairs(DEFAULT_TOKENS) do TOKENS[k] = { Duration = v.Duration, Easing = v.Easing } end
for k, v in pairs(DEFAULT_METRICS) do METRICS[k] = v end

-- 缓动枚举解析：本地 API 枚举名为 QuadOut/BackOut 等，Wiki 示例写作 EaseOutQuad，两者冲突，故做别名兼容。
-- 解析结果缓存，避免每帧查表。
local EASING_CANDIDATES = {
    Linear      = { "Linear" },
    QuadIn      = { "QuadIn", "EaseInQuad" },
    QuadOut     = { "QuadOut", "EaseOutQuad" },
    QuadInOut   = { "QuadInOut", "EaseInOutQuad" },
    CubicIn     = { "CubicIn", "EaseInCubic" },
    CubicOut    = { "CubicOut", "EaseOutCubic" },
    CubicInOut  = { "CubicInOut", "EaseInOutCubic" },
    SineInOut   = { "SineInOut", "EaseInOutSine" },
    BackOut     = { "BackOut", "EaseOutBack" },
    ElasticOut  = { "ElasticOut", "EaseOutElastic" },
    BounceOut   = { "BounceOut", "EaseOutBounce" },
}
local EasingCache = {}
local EasingWarned = {}

-- 配置对象缓存：MakeConfig 每次调用都会新建对象，按 延迟/重复/往返 组合缓存，降低 GC 压力。
local ConfigCache = {}

-- 动效配置表接入状态：ConfigLoaded 表示「已尝试过加载」，ConfigLoadedOk 表示「加载并注入成功」。
-- 两个标记分开，避免加载失败后每次动效都重试读表；失败时本库继续使用 DEFAULT_TOKENS/DEFAULT_METRICS。
local ConfigLoaded = false
local ConfigLoadedOk = false

-- 循环类动效计数，用于 LoopMaxActive 限流。
local ActiveLoopCount = 0

-- 控件级状态登记：用弱键表按控件实例去重，不往 UButton/UImage 子控件上写 Lua 字段
-- （子控件的字段写入支持度未在本工程确认，宿主 UserWidget 才沿用 tipsUI 的 self 字段写法）。
local BoundButtons = setmetatable({}, { __mode = "k" })
local BoundCards = setmetatable({}, { __mode = "k" })
local SelectedCards = setmetatable({}, { __mode = "k" })

local function LogError(FuncName, Message)
    ugcprint("【UIMotionKit+" .. tostring(FuncName) .. "】错误: " .. tostring(Message))
end

local function LogWarn(FuncName, Message)
    ugcprint("【UIMotionKit+" .. tostring(FuncName) .. "】警告: " .. tostring(Message))
end

local function LogInfo(FuncName, Message)
    if UIMotionKit.DEBUG then
        ugcprint("【UIMotionKit+" .. tostring(FuncName) .. "】" .. tostring(Message))
    end
end

--- 判断调用端是否为客户端（Tween 只在客户端生效，服务端调用必须拦下并印原因，不得静默退出）。
local function IsClientContext(Owner)
    if not Owner then
        return true
    end
    if Owner.HasAuthority then
        local ok, HasAuthority = pcall(function() return Owner:HasAuthority() end)
        if ok and HasAuthority == true then
            return false
        end
    end
    return true
end

--- 控件有效性：UE.IsValid 存在时优先用它，避免对已销毁控件调用渲染接口。
local function IsWidgetValid(Widget)
    if not Widget then
        return false
    end
    if UE and UE.IsValid then
        local ok, Valid = pcall(function() return UE.IsValid(Widget) end)
        if ok then
            return Valid == true
        end
    end
    return true
end

-- 渲染接口缺失告警去重：同一接口只报一次，避免 Tween 每帧回调都刷同一条日志。
-- 必要性：SafeWidgetCall 原先在「控件为空 / 接口不存在」时直接静默 return false，
-- 表现是 Tween 正常跑满却不产生任何画面变化，且不落一条日志，无法定位。
local MissingMethodWarned = {}

--- 统一的安全控件调用：单个渲染接口不存在或报错时，不影响其它动效属性继续执行。
--- 只接受一个参数（本库全部渲染接口均为单参），不依赖 table.unpack（运行环境 Lua 版本未在本工程确认，故不引入该依赖）。
local function SafeWidgetCall(FuncName, Widget, MethodName, Arg)
    if not Widget then
        if not MissingMethodWarned["<nil_widget>"] then
            MissingMethodWarned["<nil_widget>"] = true
            LogWarn(FuncName, "控件为空，跳过渲染接口调用")
        end
        return false
    end
    -- 索引本身可能触发引擎侧 __index 异常（实测：UMG 控件上取 GetName 即抛
    -- LuaExtend_GetProp 异常，且该异常发生在元方法内、pcall 拦不住引擎日志），故用 pcall 包住。
    local IdxOk, Method = pcall(function() return Widget[MethodName] end)
    if not IdxOk or Method == nil then
        if not MissingMethodWarned[MethodName] then
            MissingMethodWarned[MethodName] = true
            LogWarn(FuncName, "控件上不存在渲染接口 " .. tostring(MethodName)
                .. "，该动效在此控件上不产生画面变化（索引 ok=" .. tostring(IdxOk)
                .. ", 值=" .. tostring(Method) .. "）")
        end
        return false
    end
    local ok, Err = pcall(function()
        Widget[MethodName](Widget, Arg)
    end)
    if not ok then
        LogError(FuncName, MethodName .. " 调用失败: " .. tostring(Err))
        return false
    end
    return true
end

local function MakeVector2D(X, Y)
    if UGCMathUtility and UGCMathUtility.MakeVector2D then
        local ok, V = pcall(function() return UGCMathUtility.MakeVector2D(X, Y) end)
        if ok and V then
            return V
        end
    end
    LogError("MakeVector2D", "UGCMathUtility.MakeVector2D 不可用，回退 Lua 表")
    return { X = X, Y = Y }
end

--- TweenVectorValue 需要 FVector，此处单独构造（UI 平移只用 X/Y，Z 恒为 0）。
local function MakeVector3D(X, Y)
    if UGCMathUtility and UGCMathUtility.MakeVector then
        local ok, V = pcall(function() return UGCMathUtility.MakeVector(X, Y, 0) end)
        if ok and V then
            return V
        end
    end
    LogError("MakeVector3D", "UGCMathUtility.MakeVector 不可用，回退 Lua 表")
    return { X = X, Y = Y, Z = 0 }
end

local function SetScale(FuncName, Widget, Scale)
    return SafeWidgetCall(FuncName, Widget, "SetRenderScale", MakeVector2D(Scale, Scale))
end

local function SetTranslation(FuncName, Widget, X, Y)
    return SafeWidgetCall(FuncName, Widget, "SetRenderTranslation", MakeVector2D(X, Y))
end

local function SetOpacity(FuncName, Widget, Opacity)
    return SafeWidgetCall(FuncName, Widget, "SetRenderOpacity", Opacity)
end

--- 设置渲染变换枢轴（归一化坐标）。缩放默认绕控件左上角发生，弹窗需「从中心放大」故把枢轴移到中心。
--- 官方依据：raw/docs/api/class/Others/UWidget.md#SetRenderTransformPivot（UWidget 方法，客户端生效）。
--- 工程先例：raw/docs/ai/2026-07-15_打工区3DUI挂载与显示距离修复.md（pcall + { X = 0.5, Y = 0.5 }）。
local function SetPivot(FuncName, Widget, X, Y)
    return SafeWidgetCall(FuncName, Widget, "SetRenderTransformPivot", MakeVector2D(X, Y))
end

--- 解析缓动枚举。返回 nil 表示运行环境里确实找不到任何候选名，此时调用方应记录并放弃该动效。
local function ResolveEasing(EasingName)
    local Cached = EasingCache[EasingName]
    if Cached ~= nil then
        return Cached
    end

    local Candidates = EASING_CANDIDATES[EasingName] or { EasingName }
    for _, Name in ipairs(Candidates) do
        local Value = nil
        if EEasingType and EEasingType[Name] ~= nil then
            Value = EEasingType[Name]
        elseif UE and UE.EEasingType and UE.EEasingType[Name] ~= nil then
            Value = UE.EEasingType[Name]
        end
        if Value ~= nil then
            EasingCache[EasingName] = Value
            return Value
        end
    end

    if not EasingWarned[EasingName] then
        EasingWarned[EasingName] = true
        LogError("ResolveEasing", "未找到缓动类型 " .. tostring(EasingName) .. "，请核对 EEasingType 枚举名")
    end
    EasingCache[EasingName] = false
    return nil
end

--- Tween 高级配置。RepeatCount 必须显式传（0=播一次，-1=无限），不能依赖引擎默认值 1。
--- Tween 高级配置。UnrealTweenConfig 类型在本工程 UGC 环境未注册（实测打印
--- ugc env:try to index /Script/UnrealTween.UnrealTweenConfig which does not exist），
--- 因此这里**不构造配置对象、恒返回 nil**（走官方「不传则使用默认值」分支），
--- 只把 Delay/RepeatCount/bYoyo 记到 PendingConfig，由 StartTween 在建句柄后用官方
--- ConfigureTween 以基础类型参数显式写回。
--- 直接返回 nil 会让引擎吃默认 RepeatCount=1，实测每个 Tween 播两遍、中途跳回起始值
--- （2026-09-18 PIE 实测：点击回弹终段延迟 478ms ≈ 2×Bounce 220ms），必须显式写回。
local PendingConfig = nil
local function GetConfig(Delay, RepeatCount, bYoyo)
    PendingConfig = { Delay = Delay or 0, RepeatCount = RepeatCount or 0, bYoyo = bYoyo == true }
    return nil
end

--- 用基础类型参数显式写回 Tween 的高级属性，不依赖未注册的 UnrealTweenConfig 类型。
local function ApplyTweenConfig(FuncName, Handle, Delay, RepeatCount, bYoyo)
    if not Handle then
        return false
    end
    if not UGCTweenSystem or not UGCTweenSystem.ConfigureTween then
        LogWarn(FuncName, "UGCTweenSystem.ConfigureTween 不可用，沿用引擎默认重复次数")
        return false
    end
    local ok, Err = pcall(function()
        UGCTweenSystem.ConfigureTween(Handle, Delay or 0, RepeatCount or 0, bYoyo == true, 0)
    end)
    if not ok then
        LogWarn(FuncName, "ConfigureTween 写入失败，沿用引擎默认重复次数: " .. tostring(Err))
        return false
    end
    return true
end

--- 生成控件级属性键，保证同一控件同一属性不并行两个 Tween。
--- 实测依据（2026-09-17 PIE client LuaLog，见知识库备份 20260917_动效未生效排查）：
---   UMG 控件（UImage 等）上不存在 GetName 属性，调用会触发引擎侧
---   LuaException: LuaExtend::Lua_GetPropertyValue Failed: Object [Image ...] PropName [GetName]: property not exist
---   该异常发生在 __index 元方法内部，pcall 只能拦住 Lua 层、拦不住引擎日志，
---   实测每次 PlayFade/PlayScale 都会刷两条 LuaException。
--- 故此处不再调用任何名称类接口，直接用 tostring(Widget) 的稳定对象描述作键。
local function MakeKey(Widget, Property)
    local Name = "unknown"
    if Widget then
        Name = tostring(Widget)
    end
    return Name .. ":" .. tostring(Property)
end

--- 控件「原始缩放」登记表：键与 MakeKey 同构（tostring(Widget)），值 = 蓝图设计时 RenderTransform.Scale。
--- 背景（2026-09-18 实测）：TianFu 面板天赋 Image 的设计缩放是 1.75（见
--- _JsonOutput/Asset/Blueprint/Prefabs/UI/TianFu/TianFu.json 导出项 [80..123]），
--- 而点击反馈链此前把终值写死 1.0，导致点一次就被压到原尺寸 57% 且永不恢复
--- （QJ 设计值本就是 1.0，故唯独它「正常」）。凡设计缩放 != 1.0 的控件必须先登记。
local BaseScales = {}

--- 登记控件的原始缩放。Scale 非法时不登记，返回 false 并记日志（不静默吞掉）。
function UIMotionKit.SetBaseScale(Widget, Scale)
    if not Widget then
        LogWarn("SetBaseScale", "控件为空，未登记原始缩放")
        return false
    end
    local Value = tonumber(Scale)
    if not Value or Value <= 0 then
        LogWarn("SetBaseScale", "原始缩放非法，未登记，入参=" .. tostring(Scale))
        return false
    end
    BaseScales[tostring(Widget)] = Value
    return true
end

--- 读取控件原始缩放，未登记时回落 1.0（蓝图默认）。
function UIMotionKit.GetBaseScale(Widget)
    if not Widget then
        return 1.0
    end
    return BaseScales[tostring(Widget)] or 1.0
end

local function GetGroupTable(Owner)
    if not Owner._UIMotionGroups then
        Owner._UIMotionGroups = {}
    end
    return Owner._UIMotionGroups
end

local InCompletionCallbackCount = 0
local DeferredKillHandles = {}
local DeferredKillScheduled = false

local function ResolveSafeTimerHost(Owner)
    if UGCGameSystem and UGCGameSystem.GameState and UGCObjectUtility and UGCObjectUtility.IsObjectValid and UGCObjectUtility.IsObjectValid(UGCGameSystem.GameState) then
        return UGCGameSystem.GameState
    end
    if STExtraGameplayStatics and Owner and UGCObjectUtility and UGCObjectUtility.IsObjectValid and UGCObjectUtility.IsObjectValid(Owner) then
        local okPc, pc = pcall(STExtraGameplayStatics.GetFirstPlayerController, Owner)
        if okPc and pc and UGCObjectUtility.IsObjectValid(pc) then
            return pc
        end
        return Owner
    end
    return nil
end

local function FlushDeferredKills()
    DeferredKillScheduled = false
    if #DeferredKillHandles == 0 then
        return
    end
    local pending = DeferredKillHandles
    DeferredKillHandles = {}
    for _, h in ipairs(pending) do
        if h and UGCTweenSystem and UGCTweenSystem.KillTween then
            local ok, Err = pcall(function() UGCTweenSystem.KillTween(h) end)
            if not ok then
                LogError("KillGroup", "延迟 KillTween 失败: " .. tostring(Err))
            end
        end
    end
end

local function ScheduleDeferredKills(Owner)
    if DeferredKillScheduled then
        return true
    end
    if not (UGCGameSystem and UGCGameSystem.SetTimer) then
        return false
    end
    local host = ResolveSafeTimerHost(Owner)
    if not host then
        return false
    end
    DeferredKillScheduled = true
    local ok = pcall(function()
        UGCGameSystem.SetTimer(host, FlushDeferredKills, 0.001, false)
    end)
    if not ok then
        DeferredKillScheduled = false
        return false
    end
    return true
end

--- 销毁句柄组：一个 FTweenHandle 只允许 KillTween 一次，Killed 标记是唯一防线（IsTweenValid 不可靠）。
local function KillGroup(Group)
    if not Group or Group.Killed then
        return false
    end
    Group.Killed = true
    local Handle = Group.Handle
    Group.Handle = nil
    if Group.TerminalWidget and Group.TerminalScale then
        SetScale("KillGroup", Group.TerminalWidget, Group.TerminalScale)
    end
    if Handle then
        if InCompletionCallbackCount > 0 then
            table.insert(DeferredKillHandles, Handle)
            if not ScheduleDeferredKills(Group.Owner) then
                table.remove(DeferredKillHandles)
                local ok, Err = pcall(function() UGCTweenSystem.KillTween(Handle) end)
                if not ok then
                    LogError("KillGroup", "KillTween 失败: " .. tostring(Err))
                end
            end
        else
            local ok, Err = pcall(function() UGCTweenSystem.KillTween(Handle) end)
            if not ok then
                LogError("KillGroup", "KillTween 失败: " .. tostring(Err))
            end
        end
    end
    if Group.IsLoop then
        Group.IsLoop = false
        ActiveLoopCount = math.max(0, ActiveLoopCount - 1)
    end
    local Owner = Group.Owner
    if Owner and Owner._UIMotionGroups and Owner._UIMotionGroups[Group.Key] == Group then
        Owner._UIMotionGroups[Group.Key] = nil
    end
    return true
end

local function KillByKey(Owner, Key)
    if not Owner or not Owner._UIMotionGroups then
        return false
    end
    local Group = Owner._UIMotionGroups[Key]
    if Group then
        return KillGroup(Group)
    end
    return false
end

--- 绑定完成回调。约定：回调内只做复位与清引用，绝不 Kill 自己（自毁会踩二次 Kill 断言）；
--- OnComplete 延后一帧执行，避免在 UGCTweenSystem C++ 遍历活跃 TMap 回调堆栈内同步 DestroyWidget/KillTween 触发 Map.h:640 断言。
local function BindCompletion(Group, OnComplete)
    if not Group or not Group.Handle then
        return
    end
    local Handle = Group.Handle
    local ok, Err = pcall(function()
        UGCTweenSystem.BindCompletedDelegate(Handle, function(Object, CompletedHandle)
            Group.Handle = nil
            Group.Finished = true
            if Group.IsLoop then
                Group.IsLoop = false
                ActiveLoopCount = math.max(0, ActiveLoopCount - 1)
            end
            local Owner = Group.Owner
            if Owner and Owner._UIMotionGroups and Owner._UIMotionGroups[Group.Key] == Group then
                Owner._UIMotionGroups[Group.Key] = nil
            end
            if OnComplete then
                local function runComplete()
                    local CallOk, CallErr = pcall(OnComplete)
                    if not CallOk then
                        LogError("BindCompletion", "完成回调执行失败: " .. tostring(CallErr))
                    end
                end
                local deferredOk = false
                local host = ResolveSafeTimerHost(Owner)
                if host and UGCGameSystem and UGCGameSystem.SetTimer then
                    deferredOk = pcall(function()
                        UGCGameSystem.SetTimer(host, runComplete, 0.001, false)
                    end)
                end
                if not deferredOk then
                    InCompletionCallbackCount = InCompletionCallbackCount + 1
                    pcall(runComplete)
                    InCompletionCallbackCount = math.max(0, InCompletionCallbackCount - 1)
                end
            end
        end)
    end)
    if not ok then
        LogError("BindCompletion", "BindCompletedDelegate 调用失败: " .. tostring(Err))
    end
end

--- 起一个 Tween：先销毁同键旧动画，再创建新句柄并登记句柄组。
--- CreateFn 必须返回 FTweenHandle；返回 nil 视为创建失败并记录。
local function StartTween(Owner, FuncName, Key, CreateFn, IsLoop, Terminal)
    if not IsWidgetValid(Owner) then
        LogError(FuncName, "owner 控件无效，跳过动效")
        return nil
    end
    if not UGCTweenSystem then
        LogError(FuncName, "UGCTweenSystem 不可用，跳过动效")
        return nil
    end

    KillByKey(Owner, Key)

    local ok, Handle = pcall(CreateFn)
    if not ok then
        LogError(FuncName, "创建 Tween 失败: " .. tostring(Handle))
        return nil
    end
    if not Handle then
        LogError(FuncName, "创建 Tween 返回空句柄，跳过动效（键 " .. tostring(Key) .. "）")
        return nil
    end

    -- 建句柄后立刻写回重复次数/往返：CreateFn 同步执行，PendingConfig 必为其内部最近一次 GetConfig
    local Cfg = PendingConfig
    PendingConfig = nil
    if Cfg then
        ApplyTweenConfig(FuncName, Handle, Cfg.Delay, Cfg.RepeatCount, Cfg.bYoyo)
    end

    local Group = { Key = Key, Handle = Handle, Killed = false, Finished = false, Owner = Owner, IsLoop = IsLoop == true }
    -- 终值兜底：本组被 Kill 时把控件写回该缩放值，杜绝「动画被打断 → 控件停在中间值」
    if Terminal and Terminal.Widget and Terminal.Scale then
        Group.TerminalWidget = Terminal.Widget
        Group.TerminalScale = Terminal.Scale
    end
    GetGroupTable(Owner)[Key] = Group
    if Group.IsLoop then
        ActiveLoopCount = ActiveLoopCount + 1
    end
    return Group
end

--- 令牌时长读取，带缺失保护。
local function GetDuration(TokenName)
    local Token = TOKENS[TokenName]
    if not Token then
        LogError("GetDuration", "未知动效令牌 " .. tostring(TokenName) .. "，回退 Fast")
        Token = TOKENS.Fast
    end
    if UIMotionKit.ReducedMotion then
        return 0.0
    end
    return Token.Duration
end

--- 动画时长缩放（时长令牌 × 倍率），供调试与低端机降档使用。
UIMotionKit.SpeedScale = 1.0

local function ScaledDuration(TokenName, ExtraScale)
    local Duration = GetDuration(TokenName)
    local Scale = (UIMotionKit.SpeedScale or 1.0) * (ExtraScale or 1.0)
    Duration = Duration * Scale
    if Duration < 0.01 then
        return 0.01
    end
    return Duration
end

-- ============================================================
-- 配置注入（配置表驱动入口）
-- ============================================================

--- 用外部字典覆盖令牌与量值。接入 MotionConfigTable 时，由配置加载器把表内容转成字典后调用本函数。
---@param Config table 形如 { Tokens = { Fast = { Duration = 0.15, Easing = "QuadOut" } }, Metrics = { HoverScale = 1.06 } }
function UIMotionKit.ApplyConfig(Config)
    if type(Config) ~= "table" then
        LogError("ApplyConfig", "入参不是表，忽略")
        return false
    end
    if type(Config.Tokens) == "table" then
        for Name, Token in pairs(Config.Tokens) do
            if TOKENS[Name] and type(Token) == "table" then
                TOKENS[Name].Duration = tonumber(Token.Duration) or TOKENS[Name].Duration
                TOKENS[Name].Easing = Token.Easing or TOKENS[Name].Easing
                EasingCache = {}
            else
                LogWarn("ApplyConfig", "忽略未知令牌 " .. tostring(Name))
            end
        end
    end
    if type(Config.Metrics) == "table" then
        for Name, Value in pairs(Config.Metrics) do
            if METRICS[Name] ~= nil then
                METRICS[Name] = tonumber(Value) or METRICS[Name]
            else
                LogWarn("ApplyConfig", "忽略未知量值 " .. tostring(Name))
            end
        end
    end
    LogInfo("ApplyConfig", "动效配置已覆盖")
    return true
end

--- 读取当前令牌/量值副本，供调试面板与测试用例核对。
function UIMotionKit.GetSnapshot()
    UIMotionKit.EnsureConfigLoaded()
    local Snapshot = { Tokens = {}, Metrics = {}, ActiveLoopCount = ActiveLoopCount }
    for Name, Token in pairs(TOKENS) do
        Snapshot.Tokens[Name] = { Duration = Token.Duration, Easing = Token.Easing }
    end
    for Name, Value in pairs(METRICS) do
        Snapshot.Metrics[Name] = Value
    end
    return Snapshot
end

--- 幂等接入动效配置表：首次调用时懒加载 MotionConfigLoader 并注入配置。
--- 设计说明：
---   1. 懒 require 而非模块级 require —— 避免 UIMotionKit 与加载器的模块级循环依赖；
---      若加载器文件缺失，本库仍可用内置默认值工作。
---   2. 每个公开动效入口都会调用本函数，成功后只剩一次布尔判断，避免每帧重复读表。
---      之所以在每个入口调用而非只在一处，是为了不依赖「哪个动效先被调用」的顺序假设。
---   3. 读取失败不抛错、不阻断动效：加载器内部已按行回退并打印原因，本库继续用 DEFAULT_TOKENS/DEFAULT_METRICS。
---@param ForceReload boolean|nil 传 true 时强制重读配置表（调试用）
---@return boolean applied 配置是否已成功注入
function UIMotionKit.EnsureConfigLoaded(ForceReload)
    if ConfigLoaded and ForceReload ~= true then
        return ConfigLoadedOk
    end

    -- 先置位再加载：加载器自身异常时不会导致后续每次动效都重试读表
    ConfigLoaded = true
    ConfigLoadedOk = false

    local Ok, LoaderOrErr = pcall(require, "Script.Function.MotionConfigLoader")
    if not Ok or type(LoaderOrErr) ~= "table" then
        LogError("EnsureConfigLoaded", "加载 MotionConfigLoader 失败，动效改用内置默认值: " .. tostring(LoaderOrErr))
        return false
    end
    if type(LoaderOrErr.EnsureApplied) ~= "function" then
        LogError("EnsureConfigLoaded", "MotionConfigLoader 缺少 EnsureApplied，动效改用内置默认值")
        return false
    end

    local ApplyOk, Applied = pcall(function()
        return LoaderOrErr.EnsureApplied(ForceReload == true and { ForceReload = true } or nil)
    end)
    if not ApplyOk then
        LogError("EnsureConfigLoaded", "EnsureApplied 异常，动效改用内置默认值: " .. tostring(Applied))
        return false
    end

    ConfigLoadedOk = Applied == true
    if ConfigLoadedOk then
        LogInfo("EnsureConfigLoaded", "动效配置表已接入")
    else
        LogError("EnsureConfigLoaded", "动效配置表接入未成功，动效使用内置默认值")
    end
    return ConfigLoadedOk
end

function UIMotionKit.SetEnabled(Enabled)
    UIMotionKit.Enabled = Enabled == true
    ugcprint("【UIMotionKit+SetEnabled】动效总开关 = " .. tostring(UIMotionKit.Enabled))
end

function UIMotionKit.SetReducedMotion(Reduced)
    UIMotionKit.ReducedMotion = Reduced == true
    ugcprint("【UIMotionKit+SetReducedMotion】减弱动效 = " .. tostring(UIMotionKit.ReducedMotion))
end

--- 动效日志开关。默认开启（见 UIMotionKit.DEBUG 处说明）；动效稳定后可调 false 降噪。
function UIMotionKit.SetDebug(Debug)
    UIMotionKit.DEBUG = Debug == true
    ugcprint("【UIMotionKit+SetDebug】动效日志 = " .. tostring(UIMotionKit.DEBUG))
end

-- ============================================================
-- 原子动效
-- ============================================================

--- 缩放动效。Duration 由令牌决定；ReducedMotion 下直接落终值。
---@param Owner userdata 宿主控件（用于生命周期归属与服务端拦截）
---@param Widget userdata 目标控件
---@param TargetScale number 目标缩放
---@param TokenName string 令牌名（Instant/Fast/Bounce/Base/Slow）
---@param ExtraKey string 可选附加键，区分同一控件的不同缩放语义
---@param OnComplete function 可选完成回调
---@param FromScale number 可选起始缩放，默认 1.0（保持悬停态等既有状态时传入）
function UIMotionKit.PlayScale(Owner, Widget, TargetScale, TokenName, ExtraKey, OnComplete, FromScale, Terminal)
    if not UIMotionKit.Enabled then
        return nil
    end
    if not IsClientContext(Owner) then
        LogError("PlayScale", "服务端不执行 UI 动效（Tween 只在客户端生效），已跳过")
        return nil
    end
    UIMotionKit.EnsureConfigLoaded() -- 首次动效调用时接入动效配置表，此后仅一次布尔判断
    if not IsWidgetValid(Widget) then
        LogError("PlayScale", "目标控件无效，跳过缩放动效")
        return nil
    end

    local Token = TOKENS[TokenName] or TOKENS.Fast
    local StartScale = tonumber(FromScale) or 1.0
    local Duration = ScaledDuration(TokenName)
    if UIMotionKit.ReducedMotion or Duration <= 0 then
        SetScale("PlayScale", Widget, TargetScale)
        if OnComplete then pcall(OnComplete) end
        return nil
    end

    local Easing = ResolveEasing(Token.Easing)
    if Easing == nil then
        SetScale("PlayScale", Widget, TargetScale)
        return nil
    end

    local Key = MakeKey(Widget, "scale:" .. tostring(ExtraKey or "default"))
    local Group = StartTween(Owner, "PlayScale", Key, function()
        return UGCTweenSystem.TweenFloatValue(StartScale, TargetScale, Duration, Easing, function(Object, Value)
            SetScale("PlayScale", Widget, Value)
        end, GetConfig(0, 0, false))
    end, nil, Terminal)
    if not Group then
        return nil
    end
    BindCompletion(Group, OnComplete)
    LogInfo("PlayScale", "缩放 → " .. tostring(TargetScale) .. "，时长 " .. string.format("%.3f", Duration)
        .. "，控件 " .. tostring(Widget))
    return Group
end

--- 透明度动效。
function UIMotionKit.PlayFade(Owner, Widget, FromOpacity, ToOpacity, TokenName, OnComplete)
    if not UIMotionKit.Enabled then
        return nil
    end
    if not IsClientContext(Owner) then
        LogError("PlayFade", "服务端不执行 UI 动效（Tween 只在客户端生效），已跳过")
        return nil
    end
    UIMotionKit.EnsureConfigLoaded() -- 首次动效调用时接入动效配置表，此后仅一次布尔判断
    if not IsWidgetValid(Widget) then
        LogError("PlayFade", "目标控件无效，跳过透明度动效")
        return nil
    end

    local Token = TOKENS[TokenName] or TOKENS.Fast
    -- 未传起始透明度时按 1 处理（透明度无读取接口，不做反查）
    local StartOpacity = tonumber(FromOpacity) or 1
    local EndOpacity = tonumber(ToOpacity) or 0
    SetOpacity("PlayFade", Widget, StartOpacity)
    local Duration = ScaledDuration(TokenName)
    if UIMotionKit.ReducedMotion or Duration <= 0 then
        SetOpacity("PlayFade", Widget, EndOpacity)
        if OnComplete then pcall(OnComplete) end
        return nil
    end

    local Easing = ResolveEasing(Token.Easing)
    if Easing == nil then
        SetOpacity("PlayFade", Widget, EndOpacity)
        return nil
    end

    local Key = MakeKey(Widget, "opacity")
    local Group = StartTween(Owner, "PlayFade", Key, function()
        return UGCTweenSystem.TweenFloatValue(StartOpacity, EndOpacity, Duration, Easing, function(Object, Value)
            SetOpacity("PlayFade", Widget, Value)
        end, GetConfig(0, 0, false))
    end)
    if not Group then
        return nil
    end
    BindCompletion(Group, OnComplete)
    return Group
end

--- 位移动效（渲染平移，不依赖 CanvasSlot，适配 Overlay/Box 等任意容器）。
function UIMotionKit.PlaySlide(Owner, Widget, FromX, FromY, ToX, ToY, TokenName, OnComplete)
    if not UIMotionKit.Enabled then
        return nil
    end
    if not IsClientContext(Owner) then
        LogError("PlaySlide", "服务端不执行 UI 动效（Tween 只在客户端生效），已跳过")
        return nil
    end
    UIMotionKit.EnsureConfigLoaded() -- 首次动效调用时接入动效配置表，此后仅一次布尔判断
    if not IsWidgetValid(Widget) then
        LogError("PlaySlide", "目标控件无效，跳过位移动效")
        return nil
    end

    SetTranslation("PlaySlide", Widget, FromX, FromY)
    local Duration = ScaledDuration(TokenName)
    if UIMotionKit.ReducedMotion or Duration <= 0 then
        SetTranslation("PlaySlide", Widget, ToX, ToY)
        if OnComplete then pcall(OnComplete) end
        return nil
    end

    local Token = TOKENS[TokenName] or TOKENS.Fast
    local Easing = ResolveEasing(Token.Easing)
    if Easing == nil then
        SetTranslation("PlaySlide", Widget, ToX, ToY)
        return nil
    end

    local Key = MakeKey(Widget, "translation")
    local Group = StartTween(Owner, "PlaySlide", Key, function()
        return UGCTweenSystem.TweenVectorValue(
            MakeVector3D(FromX, FromY), MakeVector3D(ToX, ToY), Duration, Easing,
            function(Object, Value)
                SetTranslation("PlaySlide", Widget, Value.X, Value.Y)
            end, GetConfig(0, 0, false))
    end)
    if not Group then
        return nil
    end
    BindCompletion(Group, OnComplete)
    return Group
end

--- 数值滚动：只做展示插值，终点必须由调用方传入服务端权威值。
---@param Options table { Duration, Format, OnComplete, EmphasisScale }
function UIMotionKit.PlayNumberRoll(Owner, TextWidget, FromValue, ToValue, Options)
    Options = Options or {}
    if not UIMotionKit.Enabled then
        return nil
    end
    if not IsClientContext(Owner) then
        LogError("PlayNumberRoll", "服务端不执行 UI 动效（Tween 只在客户端生效），已跳过")
        return nil
    end
    UIMotionKit.EnsureConfigLoaded() -- 首次动效调用时接入动效配置表，此后仅一次布尔判断
    if not IsWidgetValid(TextWidget) then
        LogError("PlayNumberRoll", "文本控件无效，跳过数值滚动")
        return nil
    end

    local Format = Options.Format or function(Value) return tostring(math.floor(Value + 0.5)) end
    local Duration = Options.Duration or ScaledDuration("Slow")
    if UIMotionKit.ReducedMotion then
        Duration = 0
    end

    -- 收尾统一写终值，避免插值末帧浮点误差导致显示 999 而非 1000。
    local function Finish()
        if TextWidget.SetText then
            SafeWidgetCall("PlayNumberRoll", TextWidget, "SetText", Format(ToValue))
        end
        local EmphasisScale = Options.EmphasisScale or METRICS.HoverScale
        UIMotionKit.PlayScale(Owner, TextWidget, EmphasisScale, "Fast", "number-emphasis", function()
            UIMotionKit.PlayScale(Owner, TextWidget, 1.0, "Fast", "number-emphasis")
        end)
        if Options.OnComplete then
            local ok, Err = pcall(Options.OnComplete)
            if not ok then
                LogError("PlayNumberRoll", "完成回调执行失败: " .. tostring(Err))
            end
        end
    end

    local Easing = ResolveEasing("CubicOut")
    if Easing == nil or Duration <= 0 then
        Finish()
        return nil
    end

    local Key = MakeKey(TextWidget, "number")
    local Group = StartTween(Owner, "PlayNumberRoll", Key, function()
        return UGCTweenSystem.TweenFloatValue(FromValue, ToValue, Duration, Easing, function(Object, Value)
            if TextWidget.SetText then
                SafeWidgetCall("PlayNumberRoll", TextWidget, "SetText", Format(Value))
            end
        end, GetConfig(0, 0, false))
    end)
    if not Group then
        Finish()
        return nil
    end
    BindCompletion(Group, Finish)
    LogInfo("PlayNumberRoll", "数值滚动 " .. tostring(FromValue) .. " → " .. tostring(ToValue))
    return Group
end

--- 光扫：一张斜向高光图从 -X 平移到 +X，单次播放，结束复位并隐藏。
function UIMotionKit.PlaySweep(Owner, SweepWidget, Options)
    Options = Options or {}
    if not UIMotionKit.Enabled then
        return nil
    end
    if not IsClientContext(Owner) then
        LogError("PlaySweep", "服务端不执行 UI 动效（Tween 只在客户端生效），已跳过")
        return nil
    end
    UIMotionKit.EnsureConfigLoaded() -- 首次动效调用时接入动效配置表，此后仅一次布尔判断
    if not IsWidgetValid(SweepWidget) then
        LogWarn("PlaySweep", "未提供光扫控件，跳过高光（可在 Options.SweepWidget 指定）")
        return nil
    end

    local Distance = tonumber(Options.SweepDistance) or METRICS.SweepDistance
    local Duration = tonumber(Options.SweepDuration) or ScaledDuration("Fast", METRICS.SweepDuration / TOKENS.Fast.Duration)
    if UIMotionKit.ReducedMotion then
        Duration = 0
    end

    local PeakOpacity = tonumber(Options.SweepOpacity) or 0.85
    SetTranslation("PlaySweep", SweepWidget, -Distance, 0)

    local function Finish()
        SetTranslation("PlaySweep", SweepWidget, -Distance, 0)
        SetOpacity("PlaySweep", SweepWidget, 0)
    end

    local Easing = ResolveEasing("QuadOut")
    if Easing == nil or Duration <= 0 then
        Finish()
        return nil
    end

    SetOpacity("PlaySweep", SweepWidget, PeakOpacity)
    local Key = MakeKey(SweepWidget, "sweep")
    local Group = StartTween(Owner, "PlaySweep", Key, function()
        return UGCTweenSystem.TweenFloatValue(-Distance, Distance, Duration, Easing, function(Object, Value)
            SetTranslation("PlaySweep", SweepWidget, Value, 0)
        end, GetConfig(0, 0, false))
    end)
    if not Group then
        Finish()
        return nil
    end
    BindCompletion(Group, Finish)
    return Group
end

--- 呼吸/待点提示：循环缩放，受 LoopMaxActive 限流，默认只往返有限次，避免无限循环堆积。
function UIMotionKit.PlayAttention(Owner, Widget, Options)
    Options = Options or {}
    if not UIMotionKit.Enabled then
        return nil
    end
    if not IsClientContext(Owner) then
        LogError("PlayAttention", "服务端不执行 UI 动效（Tween 只在客户端生效），已跳过")
        return nil
    end
    UIMotionKit.EnsureConfigLoaded() -- 首次动效调用时接入动效配置表，此后仅一次布尔判断
    if not IsWidgetValid(Widget) then
        LogError("PlayAttention", "目标控件无效，跳过呼吸动效")
        return nil
    end
    if ActiveLoopCount >= METRICS.LoopMaxActive then
        LogWarn("PlayAttention", "循环动效已达上限 " .. tostring(METRICS.LoopMaxActive) .. "，本次跳过")
        return nil
    end
    -- 原始缩放：设计缩放 != 1.0 的控件（TianFu 天赋图实测 1.75）必须以此为基准，
    -- 否则呼吸动效会把控件压到 1.0 并一直停在缩小态。
    local Base = tonumber(Options.BaseScale) or UIMotionKit.GetBaseScale(Widget)
    if UIMotionKit.ReducedMotion then
        SetScale("PlayAttention", Widget, Base)
        return nil
    end

    local PeakScale = tonumber(Options.PeakScale) or 1.03
    local RepeatCount = tonumber(Options.RepeatCount)
    if RepeatCount == nil then
        RepeatCount = METRICS.LoopRepeatCount
    end
    local Easing = ResolveEasing("SineInOut")
    if Easing == nil then
        return nil
    end

    -- ExtraKey 必须进键：旧实现固定用 "attention"，同一宿主下两个控件的呼吸动效会互相 Kill
    local Key = MakeKey(Widget, "attention:" .. tostring(Options.ExtraKey or "default"))
    local Group = StartTween(Owner, "PlayAttention", Key, function()
        return UGCTweenSystem.TweenFloatValue(Base, Base * PeakScale, ScaledDuration("Loop"), Easing, function(Object, Value)
            SetScale("PlayAttention", Widget, Value)
        end, GetConfig(0, RepeatCount, true))
    end, true)
    if not Group then
        return nil
    end
    BindCompletion(Group, function()
        -- 完成回调里只复位，不 Kill 自己
        SetScale("PlayAttention", Widget, Base)
    end)
    LogInfo("PlayAttention", "呼吸提示启动，往返 " .. tostring(RepeatCount) .. " 次")
    return Group
end

-- ============================================================
-- 组合动效：按钮 / 卡片 / 弹窗 / 页签 / 列表 / 加载
-- ============================================================

--- 绑定按钮四态反馈：悬停放大提亮 + 光扫、按下回压、释放回弹。
--- 兼容 UButton（OnHovered/OnUnhovered/OnPressed/OnReleased）；缺事件的控件会逐项记录并按可用事件降级。
---@param Options table { HoverScale, PressScale, SweepWidget, SweepDistance, ExtraKey }
function UIMotionKit.BindButton(Owner, Button, Options)
    Options = Options or {}
    if not UIMotionKit.Enabled then
        return false
    end
    if not IsClientContext(Owner) then
        LogError("BindButton", "服务端不执行 UI 动效，绑定已跳过")
        return false
    end
    UIMotionKit.EnsureConfigLoaded() -- 首次动效调用时接入动效配置表，此后仅一次布尔判断
    if not IsWidgetValid(Button) then
        LogError("BindButton", "按钮控件无效，绑定失败")
        return false
    end
    if BoundButtons[Button] then
        LogWarn("BindButton", "该控件已绑定过动效，跳过重复绑定（避免回调叠加）")
        return false
    end

    local HoverScale = tonumber(Options.HoverScale) or METRICS.HoverScale
    local PressScale = tonumber(Options.PressScale) or METRICS.PressScale
    local ExtraKey = Options.ExtraKey or "btn"
    local SweepWidget = Options.SweepWidget
    local IsHovered, IsPressed = false, false
    local BoundCount = 0

    local function ApplyScale(TargetScale, TokenName)
        UIMotionKit.PlayScale(Owner, Button, TargetScale, TokenName, ExtraKey)
    end

    local function OnHovered()
        IsHovered = true
        ApplyScale(HoverScale, "Fast")
        if SweepWidget then
            UIMotionKit.PlaySweep(Owner, SweepWidget, Options)
        end
    end

    local function OnUnhovered()
        IsHovered = false
        ApplyScale(1.0, "Fast")
    end

    local function OnPressed()
        IsPressed = true
        ApplyScale(PressScale, "Instant")
    end

    local function OnReleased()
        IsPressed = false
        -- 释放回弹：先过冲再回落，是「点击回弹」的主反馈
        ApplyScale(METRICS.ReleaseScale, "Bounce")
        UIMotionKit.PlayScale(Owner, Button, IsHovered and HoverScale or 1.0, "Fast", ExtraKey)
    end

    if Button.OnHovered and Button.OnHovered.Add then
        Button.OnHovered:Add(function() OnHovered() end, Owner)
        BoundCount = BoundCount + 1
    else
        LogWarn("BindButton", "按钮无 OnHovered（可能不是 UButton），悬停态降级为无反馈，键 " .. tostring(ExtraKey))
    end

    if Button.OnUnhovered and Button.OnUnhovered.Add then
        Button.OnUnhovered:Add(function() OnUnhovered() end, Owner)
        BoundCount = BoundCount + 1
    else
        LogWarn("BindButton", "按钮无 OnUnhovered，悬停复位降级")
    end

    if Button.OnPressed and Button.OnPressed.Add then
        Button.OnPressed:Add(function() OnPressed() end, Owner)
        BoundCount = BoundCount + 1
    else
        LogWarn("BindButton", "按钮无 OnPressed，按下回压降级")
    end

    if Button.OnReleased and Button.OnReleased.Add then
        Button.OnReleased:Add(function() OnReleased() end, Owner)
        BoundCount = BoundCount + 1
    else
        LogWarn("BindButton", "按钮无 OnReleased，释放回弹降级")
    end

    BoundButtons[Button] = true
    LogInfo("BindButton", "绑定完成，事件数 " .. tostring(BoundCount) .. "，键 " .. tostring(ExtraKey))
    return BoundCount > 0
end

--- 卡片：在按钮四态之上加「悬停上浮 + 选中态描边呼吸」。
---@param Options table { HoverScale, PressScale, SweepWidget, LiftWidget, SelectIndicator, ExtraKey }
function UIMotionKit.BindCard(Owner, Card, Options)
    Options = Options or {}
    UIMotionKit.EnsureConfigLoaded() -- 首次动效调用时接入动效配置表，此后仅一次布尔判断
    if not IsWidgetValid(Card) then
        LogError("BindCard", "卡片控件无效，绑定失败")
        return false
    end
    if BoundCards[Card] then
        LogWarn("BindCard", "该卡片已绑定过动效，跳过重复绑定")
        return false
    end

    local Bound = UIMotionKit.BindButton(Owner, Card, Options)
    BoundCards[Card] = true
    SelectedCards[Card] = false

    -- 悬停上浮与选中态需要单独记录悬停状态，故再挂一层位移回调（位移与缩放是不同属性，可并存）。
    local LiftWidget = Options.LiftWidget or Card
    local Lift = tonumber(Options.CardHoverLift) or METRICS.CardHoverLift
    if Card.OnHovered and Card.OnHovered.Add then
        Card.OnHovered:Add(function()
            UIMotionKit.PlaySlide(Owner, LiftWidget, 0, 0, 0, Lift, "Base")
        end, Owner)
    end
    if Card.OnUnhovered and Card.OnUnhovered.Add then
        Card.OnUnhovered:Add(function()
            -- 离开时统一落回 0；选中态由 SetCardSelected 单独驱动缩放/描边，不叠加位移
            UIMotionKit.PlaySlide(Owner, LiftWidget, 0, Lift, 0, 0, "Base")
        end, Owner)
    end

    LogInfo("BindCard", "卡片动效绑定完成，上浮 " .. tostring(Lift))
    return Bound
end

--- 切换卡片选中态：对勾回弹 + 描边呼吸（呼吸受循环限流）。
function UIMotionKit.SetCardSelected(Owner, Card, Selected, Options)
    Options = Options or {}
    UIMotionKit.EnsureConfigLoaded() -- 首次动效调用时接入动效配置表，此后仅一次布尔判断
    if not IsWidgetValid(Card) then
        LogError("SetCardSelected", "卡片控件无效")
        return false
    end

    SelectedCards[Card] = Selected == true
    local Indicator = Options.SelectIndicator
    if IsWidgetValid(Indicator) and Indicator.SetVisibility then
        if Selected then
            SafeWidgetCall("SetCardSelected", Indicator, "SetVisibility", 0)
            -- 同理必须显式传 FromScale，否则 1.0 → 1.0 不产生回弹。
            UIMotionKit.PlayScale(Owner, Indicator, 1.0, "Bounce", "select-tick",
                nil, METRICS.SelectTickFromScale)
        else
            SafeWidgetCall("SetCardSelected", Indicator, "SetVisibility", 1)
        end
    end

    if Selected and Options.BreatheWidget then
        UIMotionKit.PlayAttention(Owner, Options.BreatheWidget, { PeakScale = 1.02 })
    end

    LogInfo("SetCardSelected", "选中态 = " .. tostring(Selected))
    return true
end

--- 读取卡片当前选中态（登记在弱键表，控件销毁后自动回收）。
function UIMotionKit.IsCardSelected(Card)
    return SelectedCards[Card] == true
end


--- 弹窗入场：缩放 0.86 → 1.0（BackOut）+ 透明度 0 → 1；可选遮罩淡入。
function UIMotionKit.PlayPanelOpen(Owner, Panel, Options)
    Options = Options or {}
    if not UIMotionKit.Enabled then
        return nil
    end
    if not IsClientContext(Owner) then
        LogError("PlayPanelOpen", "服务端不执行 UI 动效，已跳过")
        return nil
    end
    UIMotionKit.EnsureConfigLoaded() -- 首次动效调用时接入动效配置表，此后仅一次布尔判断
    if not IsWidgetValid(Panel) then
        LogError("PlayPanelOpen", "弹窗控件无效，跳过入场动效")
        return nil
    end

    local StartScale = tonumber(Options.StartScale) or METRICS.PanelEnterScale
    -- 从中心放大：动画结束时缩放必回到 1.0，此时枢轴不影响观感，故无需复位。
    -- 传 Options.CenterPivot = false 可保留控件原有枢轴。
    if Options.CenterPivot ~= false then
        SetPivot("PlayPanelOpen", Panel, 0.5, 0.5)
    end
    SetScale("PlayPanelOpen", Panel, StartScale)
    SetOpacity("PlayPanelOpen", Panel, 0)

    local MaskWidget = Options.MaskWidget
    if IsWidgetValid(MaskWidget) then
        local MaskOpacity = tonumber(Options.MaskOpacity) or 0.6
        SetOpacity("PlayPanelOpen", MaskWidget, 0)
        UIMotionKit.PlayFade(Owner, MaskWidget, 0, MaskOpacity, "Base")
    end

    UIMotionKit.PlayFade(Owner, Panel, 0, 1, "Base")
    -- 缩放键与退场共用 "panel"（见 PlayPanelClose），保证退场能先杀掉入场缩放：
    -- 否则两个不同键的 Tween 会同时写 SetRenderScale，绕开「同属性不并行」防线。
    -- FromScale 必须显式传：PlayScale 内部 `tonumber(FromScale) or 1.0`，
    -- 不传就按 1.0 起算，而本函数在上一行已把缩放设成 StartScale，
    -- 于是 Tween 走 1.0 → 1.0，第一帧就把 0.86 覆盖掉 —— 缩放动效在数学上不存在（2026-09-17 实测定位）。
    local Group = UIMotionKit.PlayScale(Owner, Panel, 1.0, "Base", "panel", function()
        if Options.OnFinished then
            local ok, Err = pcall(Options.OnFinished)
            if not ok then
                LogError("PlayPanelOpen", "入场完成回调执行失败: " .. tostring(Err))
            end
        end
    end, StartScale)
    LogInfo("PlayPanelOpen", "弹窗入场，起始缩放 " .. tostring(StartScale))
    return Group
end

--- 弹窗退场：缩放 → 0.94 + 透明度 → 0（退快于进），完成后回调（通常在此 RemoveFromViewport）。
function UIMotionKit.PlayPanelClose(Owner, Panel, Options)
    Options = Options or {}
    UIMotionKit.EnsureConfigLoaded() -- 首次动效调用时接入动效配置表，此后仅一次布尔判断
    if not IsWidgetValid(Panel) then
        LogError("PlayPanelClose", "弹窗控件无效，退场动效降级为直接复位")
        if Options and Options.OnFinished then pcall(Options.OnFinished) end
        return nil
    end

    local EndScale = tonumber(Options.EndScale) or METRICS.PanelExitScale
    -- 与入场同一枢轴，保证「从中心收缩」；结束时缩放复位为 1.0，枢轴不残留观感影响。
    if Options.CenterPivot ~= false then
        SetPivot("PlayPanelClose", Panel, 0.5, 0.5)
    end
    local MaskWidget = Options.MaskWidget
    if IsWidgetValid(MaskWidget) then
        UIMotionKit.PlayFade(Owner, MaskWidget, nil, 0, "Fast")
    end

    local function Finish()
        SetScale("PlayPanelClose", Panel, 1.0)
        SetOpacity("PlayPanelClose", Panel, 1)
        if Options.OnFinished then
            local ok, Err = pcall(Options.OnFinished)
            if not ok then
                LogError("PlayPanelClose", "退场完成回调执行失败: " .. tostring(Err))
            end
        end
    end

    if not UIMotionKit.Enabled or UIMotionKit.ReducedMotion then
        Finish()
        return nil
    end

    -- 退场时长独立于令牌，默认 0.18s（快于入场 0.25s）
    local Duration = tonumber(Options.Duration) or METRICS.PanelExitDuration
    local Easing = ResolveEasing("QuadIn")
    if Easing == nil then
        Finish()
        return nil
    end

    UIMotionKit.PlayFade(Owner, Panel, nil, 0, "Fast")
    -- 与入场共用同一缩放键，确保退场先杀掉仍在跑的入场缩放（同属性不并行）
    local Key = MakeKey(Panel, "scale:panel")
    local Group = StartTween(Owner, "PlayPanelClose", Key, function()
        return UGCTweenSystem.TweenFloatValue(1.0, EndScale, Duration, Easing, function(Object, Value)
            SetScale("PlayPanelClose", Panel, Value)
        end, GetConfig(0, 0, false))
    end)
    if not Group then
        Finish()
        return nil
    end
    BindCompletion(Group, Finish)
    LogInfo("PlayPanelClose", "弹窗退场，时长 " .. string.format("%.3f", Duration))
    return Group
end

--- 列表错峰入场：每项透明度 0 → 1 且上移 12px → 0，延迟 = 序号 × ListStaggerStep。
function UIMotionKit.PlayListStagger(Owner, Widgets, Options)
    Options = Options or {}
    UIMotionKit.EnsureConfigLoaded() -- 首次动效调用时接入动效配置表，此后仅一次布尔判断
    if type(Widgets) ~= "table" then
        LogError("PlayListStagger", "入参不是控件数组")
        return 0
    end
    if not UIMotionKit.Enabled or UIMotionKit.ReducedMotion then
        for _, Widget in ipairs(Widgets) do
            SetOpacity("PlayListStagger", Widget, 1)
            SetTranslation("PlayListStagger", Widget, 0, 0)
        end
        return 0
    end

    local Step = tonumber(Options.StaggerStep) or METRICS.ListStaggerStep
    local Offset = tonumber(Options.EnterOffset) or METRICS.ListEnterOffset
    local Count = 0
    for Index, Widget in ipairs(Widgets) do
        if IsWidgetValid(Widget) then
            local Delay = (Index - 1) * Step
            SetOpacity("PlayListStagger", Widget, 0)
            SetTranslation("PlayListStagger", Widget, 0, Offset)

            local Easing = ResolveEasing("QuadOut")
            if Easing ~= nil then
                local Key = MakeKey(Widget, "opacity")
                StartTween(Owner, "PlayListStagger", Key, function()
                    return UGCTweenSystem.TweenFloatValue(0, 1, ScaledDuration("Base"), Easing, function(Object, Value)
                        SetOpacity("PlayListStagger", Widget, Value)
                    end, GetConfig(Delay, 0, false))
                end)
                UIMotionKit.PlaySlide(Owner, Widget, 0, Offset, 0, 0, "Base")
            end
            Count = Count + 1
        else
            LogWarn("PlayListStagger", "第 " .. tostring(Index) .. " 项控件无效，跳过")
        end
    end
    LogInfo("PlayListStagger", "列表入场项数 " .. tostring(Count) .. "，步长 " .. tostring(Step))
    return Count
end

--- 页签高亮滑动：高亮块平移到目标偏移，内容轻上移淡入。
function UIMotionKit.PlayTabSlide(Owner, Indicator, FromX, ToX, Options)
    Options = Options or {}
    UIMotionKit.EnsureConfigLoaded() -- 首次动效调用时接入动效配置表，此后仅一次布尔判断
    if not IsWidgetValid(Indicator) then
        LogError("PlayTabSlide", "高亮控件无效，跳过页签动效")
        return nil
    end
    local Group = UIMotionKit.PlaySlide(Owner, Indicator, FromX or 0, 0, ToX or 0, 0, "Base")
    local ContentWidget = Options.ContentWidget
    if IsWidgetValid(ContentWidget) then
        SetOpacity("PlayTabSlide", ContentWidget, 0)
        UIMotionKit.PlaySlide(Owner, ContentWidget, 0, 8, 0, 0, "Base")
        UIMotionKit.PlayFade(Owner, ContentWidget, 0, 1, "Base")
    end
    LogInfo("PlayTabSlide", "页签高亮 " .. tostring(FromX) .. " → " .. tostring(ToX))
    return Group
end

--- 点击反馈（适配 UImage 等非 UButton 控件）。
--- BindButton 依赖 OnHovered/OnPressed/OnReleased，仅 UButton 具备；本工程大量入口是
--- UImage + OnMouseButtonDownEvent，挂不上那套事件，故提供本函数由业务回调显式触发。
--- 时序：当前尺寸 → 回压 PressScale（Instant）→ 过冲 ReleaseScale（Bounce）→ 回落 1.0（Fast）。
---@param Owner userdata 动效宿主（通常是 UI 自身），用于分组与释放
---@param Widget userdata 被反馈的控件
---@param ExtraKey string 动效键后缀，同控件不同类型动效需区分
---@param OnComplete function|nil 回弹结束后回调
---@return boolean 是否成功启动
function UIMotionKit.PlayButtonTap(Owner, Widget, ExtraKey, OnComplete, BaseScale)
    if not UIMotionKit.Enabled then
        return false
    end
    if not IsClientContext(Owner) then
        LogError("PlayButtonTap", "服务端不执行 UI 动效，点击反馈已跳过")
        return false
    end
    UIMotionKit.EnsureConfigLoaded() -- 首次动效调用时接入动效配置表，此后仅一次布尔判断
    if not IsWidgetValid(Widget) then
        LogError("PlayButtonTap", "控件无效，点击反馈跳过")
        return false
    end

    local Key = ExtraKey or "tap"
    -- 原始缩放：优先用入参，其次查登记表，最后回落蓝图默认 1.0。
    -- 设计缩放 != 1.0 的控件（TianFu 天赋图实测 1.75）必须以此为终值，
    -- 否则点一次就被压到 1.0（原尺寸 57%）且不再恢复。
    local Base = tonumber(BaseScale) or UIMotionKit.GetBaseScale(Widget)
    -- 终值兜底表：本链任一相位被后续点击 Kill 时，由 KillGroup 把控件写回原始缩放，
    -- 杜绝「上一条链被打断 → 控件停在 0.94xBase 附近」的卡缩小问题。
    local Terminal = { Widget = Widget, Scale = Base }
    -- 相位必须串行：旧实现把相位 2 与相位 1 同步连发，相位 2 建柄时 KillByKey 会立刻
    -- 杀掉相位 1，按下回压完全不可见，整条链终值只能依赖完成回调。
    -- 绑定完成回调里已先把 Group 从表中摘除，故串行创建不会触发自 Kill。
    UIMotionKit.PlayScale(Owner, Widget, Base * METRICS.PressScale, "Instant", Key, function()
        -- 过冲：从 Base*PressScale 弹到 Base*ReleaseScale，Bounce 制造回弹手感
        UIMotionKit.PlayScale(Owner, Widget, Base * METRICS.ReleaseScale, "Bounce", Key, function()
            -- 落位：回到原始缩放 Base，避免控件停留在放大态；结束后再兜底写一次，
            -- 保证点击反馈终值必回原始尺寸（不依赖 Tween 最后一帧是否落到 End）
            UIMotionKit.PlayScale(Owner, Widget, Base, "Fast", Key, function()
                SetScale("PlayButtonTap", Widget, Base)
                if OnComplete then
                    local CallOk, CallErr = pcall(OnComplete)
                    if not CallOk then
                        LogError("PlayButtonTap", "点击反馈完成回调执行失败: " .. tostring(CallErr))
                    end
                end
            end, Base * METRICS.ReleaseScale, Terminal)
        end, Base * METRICS.PressScale, Terminal)
    end, Base, Terminal)
    LogInfo("PlayButtonTap", "点击反馈，键 " .. tostring(Key) .. "，控件 " .. tostring(Widget))
    return true
end

--- 奖励飞入：图标从起点平移到目标点，途中缩放收拢并淡出，到位后复位隐藏。
--- 仅做展示层位移，奖励结算仍以服务端下发为准，本函数不写任何权威数据。
---@param Owner userdata 动效宿主
---@param IconWidget userdata 飞行图标控件
---@param FromX number 起点 X
---@param FromY number 起点 Y
---@param ToX number 终点 X（通常是金币/背包图标位置）
---@param ToY number 终点 Y
---@param Options table|nil { Duration, EndScale, OnArrived }
---@return table|nil 句柄组
function UIMotionKit.PlayRewardFlyTo(Owner, IconWidget, FromX, FromY, ToX, ToY, Options)
    Options = Options or {}
    if not UIMotionKit.Enabled then
        return nil
    end
    if not IsClientContext(Owner) then
        LogError("PlayRewardFlyTo", "服务端不执行 UI 动效，已跳过")
        return nil
    end
    UIMotionKit.EnsureConfigLoaded()
    if not IsWidgetValid(IconWidget) then
        LogError("PlayRewardFlyTo", "飞行图标控件无效，跳过")
        return nil
    end

    local EndScale = tonumber(Options.EndScale) or METRICS.RewardFlyEndScale
    local Duration = tonumber(Options.Duration) or ScaledDuration("Base")
    if UIMotionKit.ReducedMotion then
        -- 降级：不做飞行，直接落到终点并隐藏，保证结果一致
        SetTranslation("PlayRewardFlyTo", IconWidget, ToX, ToY)
        SetOpacity("PlayRewardFlyTo", IconWidget, 0)
        if Options.OnArrived then Options.OnArrived() end
        return nil
    end

    SetTranslation("PlayRewardFlyTo", IconWidget, FromX, FromY)
    SetOpacity("PlayRewardFlyTo", IconWidget, 1)
    SetScale("PlayRewardFlyTo", IconWidget, 1.0)

    local Key = MakeKey(IconWidget, "translation")
    local Group = StartTween(Owner, "PlayRewardFlyTo", Key, function()
        return UGCTweenSystem.TweenFloatValue(0, 1, Duration, ResolveEasing("QuadIn"), function(Object, Value)
            -- 位移按进度线性插值，缩放与透明度同步收拢，视觉上形成"吸入"感
            SetTranslation("PlayRewardFlyTo", IconWidget,
                FromX + (ToX - FromX) * Value, FromY + (ToY - FromY) * Value)
            SetScale("PlayRewardFlyTo", IconWidget, 1.0 + (EndScale - 1.0) * Value)
        end, GetConfig(0, 0, false))
    end)
    if not Group then
        SetOpacity("PlayRewardFlyTo", IconWidget, 0)
        return nil
    end
    BindCompletion(Group, function()
        SetOpacity("PlayRewardFlyTo", IconWidget, 0)
        SetScale("PlayRewardFlyTo", IconWidget, 1.0)
        if Options.OnArrived then Options.OnArrived() end
    end)
    LogInfo("PlayRewardFlyTo", "奖励飞入 " .. string.format("%.0f,%.0f", FromX, FromY)
        .. " → " .. string.format("%.0f,%.0f", ToX, ToY))
    return Group
end

--- 飘字：文本上浮 FloatTextDistance 像素并淡出，用于奖励/伤害/经验提示。
---@param Owner userdata 动效宿主
---@param TextWidget userdata 飘字文本控件
---@param Options table|nil { Distance, Duration, OnComplete }
---@return table|nil 句柄组
function UIMotionKit.PlayFloatingText(Owner, TextWidget, Options)
    Options = Options or {}
    if not UIMotionKit.Enabled then
        return nil
    end
    if not IsClientContext(Owner) then
        LogError("PlayFloatingText", "服务端不执行 UI 动效，已跳过")
        return nil
    end
    UIMotionKit.EnsureConfigLoaded()
    if not IsWidgetValid(TextWidget) then
        LogError("PlayFloatingText", "飘字控件无效，跳过")
        return nil
    end

    local Distance = tonumber(Options.Distance) or METRICS.FloatTextDistance
    local Duration = tonumber(Options.Duration) or ScaledDuration("Base")
    if UIMotionKit.ReducedMotion then
        SetOpacity("PlayFloatingText", TextWidget, 0)
        if Options.OnComplete then Options.OnComplete() end
        return nil
    end

    SetTranslation("PlayFloatingText", TextWidget, 0, 0)
    SetOpacity("PlayFloatingText", TextWidget, 1)
    local Key = MakeKey(TextWidget, "translation")
    local Group = StartTween(Owner, "PlayFloatingText", Key, function()
        return UGCTweenSystem.TweenFloatValue(0, 1, Duration, ResolveEasing("QuadOut"), function(Object, Value)
            SetTranslation("PlayFloatingText", TextWidget, 0, -Distance * Value)
            -- 后段才开始淡出，避免文字刚出现就看不清
            SetOpacity("PlayFloatingText", TextWidget, Value < 0.6 and 1 or (1 - (Value - 0.6) / 0.4))
        end, GetConfig(0, 0, false))
    end)
    if not Group then
        SetOpacity("PlayFloatingText", TextWidget, 0)
        return nil
    end
    BindCompletion(Group, function()
        SetOpacity("PlayFloatingText", TextWidget, 0)
        SetTranslation("PlayFloatingText", TextWidget, 0, 0)
        if Options.OnComplete then Options.OnComplete() end
    end)
    LogInfo("PlayFloatingText", "飘字上浮 " .. tostring(Distance) .. "px")
    return Group
end

--- 横幅：成就解锁 / 任务完成提示。从视口外滑入 → 停留 → 滑出，全程不改业务数据。
--- 停留时长由 Options.HoldDuration 控制（停留不是动效，不受 300ms 约束）。
---@param Owner userdata 动效宿主
---@param BannerWidget userdata 横幅根控件
---@param Options table|nil { Offset, HoldDuration, OnComplete }
---@return table|nil 句柄组
function UIMotionKit.PlayBanner(Owner, BannerWidget, Options)
    Options = Options or {}
    if not UIMotionKit.Enabled then
        return nil
    end
    if not IsClientContext(Owner) then
        LogError("PlayBanner", "服务端不执行 UI 动效，已跳过")
        return nil
    end
    UIMotionKit.EnsureConfigLoaded()
    if not IsWidgetValid(BannerWidget) then
        LogError("PlayBanner", "横幅控件无效，跳过")
        return nil
    end

    local Offset = tonumber(Options.Offset) or METRICS.BannerOffset
    local HoldDuration = tonumber(Options.HoldDuration) or 1.2
    local function Hide()
        SetTranslation("PlayBanner", BannerWidget, 0, Offset)
        SetOpacity("PlayBanner", BannerWidget, 0)
    end
    if UIMotionKit.ReducedMotion then
        SetTranslation("PlayBanner", BannerWidget, 0, 0)
        SetOpacity("PlayBanner", BannerWidget, 1)
        UGCGameSystem.SetTimer(Owner, function()
            Hide()
            if Options.OnComplete then Options.OnComplete() end
        end, HoldDuration, false)
        return nil
    end

    SetTranslation("PlayBanner", BannerWidget, 0, Offset)
    SetOpacity("PlayBanner", BannerWidget, 1)
    -- 入场
    local Group = UIMotionKit.PlaySlide(Owner, BannerWidget, 0, Offset, 0, 0, "Base", function()
        -- 停留结束后滑出（停留是静止等待，不占用 Tween，故不阻塞主线程）
        UGCGameSystem.SetTimer(Owner, function()
            UIMotionKit.PlaySlide(Owner, BannerWidget, 0, 0, 0, Offset, "Fast", function()
                Hide()
                if Options.OnComplete then Options.OnComplete() end
            end)
        end, HoldDuration, false)
    end)
    LogInfo("PlayBanner", "横幅滑入并停留 " .. tostring(HoldDuration) .. "s")
    return Group
end

--- 红点呼吸：未读/可领取提示的脉冲缩放，单脉冲 ≤300ms，靠 yoyo 往返成呼吸。
---@param Owner userdata 动效宿主
---@param RedDotWidget userdata 红点控件
---@param Options table|nil { PeakScale, RepeatCount, OnComplete }
---@return table|nil 句柄组
function UIMotionKit.PlayRedDotPulse(Owner, RedDotWidget, Options)
    Options = Options or {}
    if not UIMotionKit.Enabled then
        return nil
    end
    if not IsClientContext(Owner) then
        LogError("PlayRedDotPulse", "服务端不执行 UI 动效，已跳过")
        return nil
    end
    UIMotionKit.EnsureConfigLoaded()
    if not IsWidgetValid(RedDotWidget) then
        LogError("PlayRedDotPulse", "红点控件无效，跳过")
        return nil
    end
    if ActiveLoopCount >= METRICS.LoopMaxActive then
        LogWarn("PlayRedDotPulse", "循环动效已达上限 " .. tostring(METRICS.LoopMaxActive) .. "，本次跳过")
        return nil
    end

    local PeakScale = tonumber(Options.PeakScale) or METRICS.RedDotPulseScale
    local RepeatCount = tonumber(Options.RepeatCount) or METRICS.LoopRepeatCount
    if UIMotionKit.ReducedMotion then
        SetScale("PlayRedDotPulse", RedDotWidget, 1.0)
        return nil
    end
    local Group = UIMotionKit.PlayScale(Owner, RedDotWidget, PeakScale, "Loop", "reddot", function()
        SetScale("PlayRedDotPulse", RedDotWidget, 1.0)
        if Options.OnComplete then Options.OnComplete() end
    end, 1.0)
    LogInfo("PlayRedDotPulse", "红点呼吸峰值 " .. tostring(PeakScale) .. "，往返 " .. tostring(RepeatCount) .. " 次")
    return Group
end

--- 新手引导：高亮遮罩淡入 + 目标位置呼吸光圈，引导点击。
--- 遮罩只做透明度过渡，不改变命中测试以外的任何业务逻辑。
---@param Owner userdata 动效宿主
---@param RingWidget userdata 呼吸光圈控件
---@param Options table|nil { MaskWidget, MaskOpacity, PeakScale }
---@return table|nil 句柄组
function UIMotionKit.PlayGuideSpotlight(Owner, RingWidget, Options)
    Options = Options or {}
    if not UIMotionKit.Enabled then
        return nil
    end
    if not IsClientContext(Owner) then
        LogError("PlayGuideSpotlight", "服务端不执行 UI 动效，已跳过")
        return nil
    end
    UIMotionKit.EnsureConfigLoaded()

    local MaskWidget = Options.MaskWidget
    if IsWidgetValid(MaskWidget) then
        UIMotionKit.PlayFade(Owner, MaskWidget, 0, tonumber(Options.MaskOpacity) or 0.6, "Fast")
    else
        LogWarn("PlayGuideSpotlight", "未提供遮罩控件，仅播放呼吸光圈")
    end
    if not IsWidgetValid(RingWidget) then
        LogError("PlayGuideSpotlight", "光圈控件无效，跳过")
        return nil
    end
    if ActiveLoopCount >= METRICS.LoopMaxActive then
        LogWarn("PlayGuideSpotlight", "循环动效已达上限，本次跳过")
        return nil
    end
    if UIMotionKit.ReducedMotion then
        SetScale("PlayGuideSpotlight", RingWidget, 1.0)
        SetOpacity("PlayGuideSpotlight", RingWidget, 1)
        return nil
    end
    local PeakScale = tonumber(Options.PeakScale) or METRICS.GuideRingScale
    local Group = UIMotionKit.PlayScale(Owner, RingWidget, PeakScale, "Loop", "guide", function()
        SetScale("PlayGuideSpotlight", RingWidget, 1.0)
    end, 1.0)
    LogInfo("PlayGuideSpotlight", "引导光圈启动，峰值 " .. tostring(PeakScale))
    return Group
end

--- 节点解锁：地图节点 / 天赋节点的解锁反馈，缩放过冲 + 淡入，一次性不循环。
---@param Owner userdata 动效宿主
---@param NodeWidget userdata 节点控件
---@param Options table|nil { Overshoot, OnComplete }
---@return table|nil 句柄组
function UIMotionKit.PlayNodeUnlock(Owner, NodeWidget, Options)
    Options = Options or {}
    if not UIMotionKit.Enabled then
        return nil
    end
    if not IsClientContext(Owner) then
        LogError("PlayNodeUnlock", "服务端不执行 UI 动效，已跳过")
        return nil
    end
    UIMotionKit.EnsureConfigLoaded()
    if not IsWidgetValid(NodeWidget) then
        LogError("PlayNodeUnlock", "节点控件无效，跳过")
        return nil
    end

    local Overshoot = tonumber(Options.Overshoot) or METRICS.NodeUnlockOvershoot
    if UIMotionKit.ReducedMotion then
        SetScale("PlayNodeUnlock", NodeWidget, 1.0)
        SetOpacity("PlayNodeUnlock", NodeWidget, 1)
        if Options.OnComplete then Options.OnComplete() end
        return nil
    end
    SetOpacity("PlayNodeUnlock", NodeWidget, 0)
    UIMotionKit.PlayFade(Owner, NodeWidget, 0, 1, "Fast")
    -- 缩放从 0.6 过冲到 Overshoot 再回落 1.0，形成"弹出解锁"手感
    local Group = UIMotionKit.PlayScale(Owner, NodeWidget, Overshoot, "Bounce", "unlock", function()
        UIMotionKit.PlayScale(Owner, NodeWidget, 1.0, "Fast", "unlock", Options.OnComplete, Overshoot)
    end, 0.6)
    LogInfo("PlayNodeUnlock", "节点解锁过冲 " .. tostring(Overshoot))
    return Group
end

--- 统一一组控件的渲染缩放，使它们等比 fit 进同一个目标正方形（用于修正主界面按钮大小不一）。
--- 只改 RenderTransform.Scale，不改变交互逻辑与数据流；受 Enabled/ReducedMotion 约束。
---@param Owner userdata 动效宿主
---@param Widgets table 控件数组
---@param TargetSize number|nil fit 目标边长（像素），默认 METRICS.EntryUniformSize
---@param ExtraKey string|nil 日志键
---@return number 成功处理的控件数
function UIMotionKit.UniformizeRenderScale(Owner, Widgets, TargetSize, ExtraKey)
    if not UIMotionKit.Enabled then
        return 0
    end
    if not IsClientContext(Owner) then
        LogError("UniformizeRenderScale", "服务端不执行 UI 动效，已跳过")
        return 0
    end
    UIMotionKit.EnsureConfigLoaded()
    if type(Widgets) ~= "table" then
        LogError("UniformizeRenderScale", "入参不是控件数组")
        return 0
    end

    TargetSize = tonumber(TargetSize) or METRICS.EntryUniformSize
    local Count = 0
    for _, Widget in ipairs(Widgets) do
        if IsWidgetValid(Widget) then
            local okDS, DS = pcall(function() return Widget:GetDesiredSize() end)
            if okDS and DS and tonumber(DS.X) > 0 and tonumber(DS.Y) > 0 then
                local Scale = math.min(TargetSize / DS.X, TargetSize / DS.Y)
                local okS, Err = pcall(function()
                    SetScale("UniformizeRenderScale", Widget, 1.0)
                    Widget:SetRenderScale(UGCMathUtility.MakeVector2D(Scale, Scale))
                end)
                if okS then
                    Count = Count + 1
                else
                    LogWarn("UniformizeRenderScale", "设置缩放失败: " .. tostring(Err))
                end
            else
                LogWarn("UniformizeRenderScale", "无法读取 DesiredSize: " .. tostring(DS))
            end
        end
    end
    LogInfo("UniformizeRenderScale", "统一 " .. tostring(Count) .. " 项尺寸到 " .. tostring(TargetSize))
    return Count
end

--- 加载进度：进度文本数值滚动 + 进度条宽度/缩放过渡。进度值必须来自真实加载进度。
function UIMotionKit.PlayLoadingProgress(Owner, TextWidget, BarWidget, FromPercent, ToPercent, Options)
    Options = Options or {}
    UIMotionKit.EnsureConfigLoaded() -- 首次动效调用时接入动效配置表，此后仅一次布尔判断
    if TextWidget then
        UIMotionKit.PlayNumberRoll(Owner, TextWidget, FromPercent, ToPercent, {
            Duration = Options.Duration or ScaledDuration("Base"),
            Format = function(Value) return string.format("%d%%", math.floor(Value + 0.5)) end,
        })
    end
    if IsWidgetValid(BarWidget) then
        local StartScale = math.max(0.001, (FromPercent or 0) / 100)
        local EndScale = math.max(0.001, (ToPercent or 0) / 100)
        SetScale("PlayLoadingProgress", BarWidget, StartScale)
        -- 同样必须显式传 FromScale（否则按 1.0 起算，第一帧覆盖掉刚设的 StartScale）。
        UIMotionKit.PlayScale(Owner, BarWidget, EndScale, "Base", "progress", nil, StartScale)
    end
    LogInfo("PlayLoadingProgress", "进度 " .. tostring(FromPercent) .. " → " .. tostring(ToPercent))
end

-- ============================================================
-- 生命周期清理
-- ============================================================

--- 停止该宿主下的全部动效并复位渲染状态。控件 Destruct/RemoveFromViewport 前必须调用。
function UIMotionKit.StopAll(Owner)
    if not Owner or not Owner._UIMotionGroups then
        LogInfo("StopAll", "无动效登记，跳过")
        return 0
    end
    local KilledCount = 0
    local Keys = {}
    for Key in pairs(Owner._UIMotionGroups) do
        Keys[#Keys + 1] = Key
    end
    for _, Key in ipairs(Keys) do
        local Group = Owner._UIMotionGroups[Key]
        if KillGroup(Group) then
            KilledCount = KilledCount + 1
        end
    end
    Owner._UIMotionGroups = {}
    LogInfo("StopAll", "已停止动效数 " .. tostring(KilledCount))
    return KilledCount
end

--- 复位指定控件的渲染状态（缩放/位移/透明度），用于界面重开前的状态归零。
--- BaseScale：控件原始缩放；未传则查登记表，再没有才回落 1.0（蓝图默认）。
function UIMotionKit.ResetWidgetRender(Widget, BaseScale)
    if not IsWidgetValid(Widget) then
        return false
    end
    SetScale("ResetWidgetRender", Widget, tonumber(BaseScale) or UIMotionKit.GetBaseScale(Widget))
    SetTranslation("ResetWidgetRender", Widget, 0, 0)
    SetOpacity("ResetWidgetRender", Widget, 1)
    return true
end

--- 释放宿主：停止动效并复位，用于控件销毁收尾。
function UIMotionKit.Release(Owner)
    local Count = UIMotionKit.StopAll(Owner)
    if IsWidgetValid(Owner) then
        UIMotionKit.ResetWidgetRender(Owner)
    end
    Owner._UIMotionGroups = nil
    LogInfo("Release", "宿主动效资源已释放，动效数 " .. tostring(Count))
    return Count
end

-- 共用现有补间生命周期，避免引导层自己逐帧 Tick。
function UIMotionKit.GuideLoop(owner, duration, update)
    local easing = ResolveEasing("Linear")
    if easing == nil then return nil end
    return StartTween(owner, "GuideLoop", "guide_paw", function()
        return UGCTweenSystem.TweenFloatValue(0, 1, duration, easing, function(_, t)
            update(t)
        end, GetConfig(0, -1, false))
    end, true)
end


-- 只接入宠物乐园主界面和场景快捷键，不给其他弹窗/原生 HUD 全局挂钩。
-- 点击图片常在同一帧就打开全屏页。用一枚不参与命中的短触点提示，不推迟原业务回调。
local HUD_PRESS_TIME, HUD_RING_TIME = 0.085, 0.14
UIMotionKit.HudPressTime = HUD_PRESS_TIME

local function hudReady(widget)
    if not IsWidgetValid(widget) or not widget:GetIsEnabled() then return false end
    local v = widget:GetVisibility()
    return v ~= ESlateVisibility.Collapsed and v ~= ESlateVisibility.Hidden
end

-- 复用工程现有「空 Canvas + 单张 Image_83」蓝图的新实例；不借用、不修改等级提示的实例。
-- 换掉贴图并锁定穿透后才允许挂入视口；整个主界面只建一个，空闲时收起。
local function hudRing(host)
    local layer = host._HudTapLayer
    if layer and IsWidgetValid(layer) then return layer end
    local pc = UGCGameSystem.GetLocalPlayerController()
    if not pc then return end
    local tex = UGCObjectUtility.LoadObject(UGCGameSystem.GetUGCResourcesFullPath(
        "Asset/UI/TutorialGuide/T_GuideRing.T_GuideRing"))
    if not tex then return end
    local cls = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath("Asset/UI/dengjibuzou.dengjibuzou_C"))
    if not cls then return end
    layer = UserWidget.NewWidgetObjectBP(pc, cls)
    if not layer or not layer.Image_83 or not layer.Image_83.Slot then return end
    local img = layer.Image_83
    layer:SetVisibility(ESlateVisibility.Collapsed)
    img:SetVisibility(ESlateVisibility.HitTestInvisible)
    img:SetBrushFromTexture(tex, false)
    img:SetRenderTransformPivot({X=.5, Y=.5})
    img.Slot:SetAutoSize(false)
    img.Slot:SetAnchors({Minimum={X=0,Y=0}, Maximum={X=0,Y=0}})
    img.Slot:SetAlignment({X=.5, Y=.5})
    if layer:AddToViewport(1100) == false then return end
    host._HudTapLayer = layer
    return layer
end

local function showHudRing(button)
    local host = _G._OpenShopWidget
    if not IsWidgetValid(host) or not UGCTweenSystem then return end
    local k = UGCWidgetManagerSystem or UGCWidgetUtility
    local viewport, g = k.GetViewportWidgetGeometry(), button:GetCachedGeometry()
    local p, s = k.GetAbsolutePosition(g), k.GetAbsoluteSize(g)
    local a = k.AbsoluteToLocal(viewport, p)
    local z = k.AbsoluteToLocal(viewport, {X=p.X+s.X, Y=p.Y+s.Y})
    local w, h = z.X-a.X, z.Y-a.Y
    if not (w >= 8 and h >= 8 and w <= 650 and h <= 350) then return end
    local x, y = (a.X+z.X)/2, (a.Y+z.Y)/2
    local origin,size = k.GetAbsolutePosition(viewport),k.GetAbsoluteSize(viewport)
    local edge = k.AbsoluteToLocal(viewport, {X=origin.X+size.X,Y=origin.Y+size.Y})
    if not (x>0 and x<edge.X and y>0 and y<edge.Y) then return end
    local easing = ResolveEasing("QuadOut")
    if not easing then return end
    local layer = hudRing(host)
    if not layer then return end
    local img = layer.Image_83
    local diameter = math.min(80, math.min(w,h)*.84)
    img.Slot:SetPosition({X=x,Y=y})
    img.Slot:SetSize({X=diameter,Y=diameter})
    local token = {}
    host._HudTapToken = token
    local function finish()
        if not IsWidgetValid(host) or host._HudTapToken ~= token then return end
        host._HudTapToken = nil
        if IsWidgetValid(layer) then layer:SetVisibility(ESlateVisibility.Collapsed) end
    end
    local function frame(v)
        if not IsWidgetValid(host) or host._HudTapToken ~= token or not IsWidgetValid(img) then return end
        local scale = .62 + .48*v
        img:SetRenderScale({X=scale,Y=scale})
        img:SetRenderOpacity(.86*(1-v*v))
    end
    -- 补间未启动时不亮圈；驱动中断也不能把触点留在下一页。
    local group = StartTween(host, "HudTap", "hud-contact", function()
        return UGCTweenSystem.TweenFloatValue(0, 1, HUD_RING_TIME, easing, function(_,v) frame(v) end, GetConfig(0, 0, false))
    end)
    if not group or not UGCGameSystem.SetTimer(host, finish, HUD_RING_TIME+.03, false) then
        finish()
        return
    end
    BindCompletion(group, finish)
    frame(0)
    layer:SetVisibility(ESlateVisibility.HitTestInvisible)
end

function UIMotionKit.RemoveHudRing(host)
    local layer = host._HudTapLayer
    host._HudTapLayer, host._HudTapToken = nil, nil
    KillByKey(host, "hud-contact")
    if IsWidgetValid(layer) then
        layer:SetVisibility(ESlateVisibility.Collapsed)
        layer:RemoveFromParent()
    end
end

-- 只改视觉，不动可点击控件的缩放、焦点、按钮状态或命中边界。短按也至少保留一个可见帧。
local function hudDown(owner, button, art)
    if not UIMotionKit.Enabled or not hudReady(owner) or not hudReady(button) then return end
    if button:GetVisibility() ~= ESlateVisibility.Visible then return end
    if not UIMotionKit.ReducedMotion then pcall(showHudRing, button) end
    if not IsWidgetValid(art) then return end
    local active = owner._HudPress or {}
    owner._HudPress = active
    local prev = active[button]
    local opacity = art:GetRenderOpacity()
    if prev and opacity == prev.dim then opacity = prev.base end
    if type(opacity) ~= "number" or opacity < .1 then return end
    local press = {base=opacity}
    local function restore()
        if not IsWidgetValid(owner) or active[button] ~= press then return end
        active[button] = nil
        if IsWidgetValid(art) and art:GetRenderOpacity() == press.dim then
            art:SetRenderOpacity(press.base)
        end
    end
    if not UGCGameSystem.SetTimer(owner, restore, HUD_PRESS_TIME, false) then return end
    active[button] = press
    art:SetRenderOpacity(opacity*.76)
    press.dim = art:GetRenderOpacity()
end

-- 主菜单按住期间保持压下，只缩放图案，按钮命中范围固定。
function UIMotionKit.SetMenuPressed(owner, art, base, down)
    if not IsWidgetValid(art) then return end
    local key = "menu-press"
    KillByKey(owner, MakeKey(art, "scale:" .. key))
    if not UIMotionKit.Enabled or UIMotionKit.ReducedMotion then
        SetScale("MenuPress", art, base)
        return
    end
    local pressed = base * METRICS.PressScale
    if down then
        SetScale("MenuPress", art, pressed)
        return
    end
    local function reset() SetScale("MenuPress", art, base) end
    local group = UIMotionKit.PlayScale(owner, art, base, "Bounce", key, reset,
        pressed, {Widget=art, Scale=base})
    if not group then reset() end
end

function UIMotionKit.HudTap(owner, button, art)
    pcall(hudDown, owner, button, art or button)
end

-- 不接管 OnClicked，不在 OnReleased 再播一次。短按/拖走/失焦一律自动回位。
function UIMotionKit.BindHudButton(owner, button, art)
    if not owner or not button then return end
    local bound = owner._HudBound or {}
    owner._HudBound = bound
    if bound[button] then return end
    button.OnPressed:Add(function() UIMotionKit.HudTap(owner, button, art) end, owner)
    bound[button] = true
end

return UIMotionKit
