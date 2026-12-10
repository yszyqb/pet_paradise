-- WorkMotion.lua - 【④ 表现块 / G7】打工流程 UI 动效
-- 职责：把「待机 → 开始 → 工作中 → 完成 → 领奖」五个相位统一定义成令牌 + 时长 + 调用封装，供打工 UI 侧调用。
-- 硬约束：
--   1. 只做 UI 侧动效定义。**不碰宠物网格动画**：AnimationBlueprint 模式下 PlayAnimation() 会空转，
--      网格动作由 Pet.lua 的既有链路负责，本文件一行都不改。
--   2. 全部走 UIMotionKit（UGCTweenSystem 令牌体系），本文件不建 Tick、不建逐帧循环。
--   3. 单段 Tween 时长 ≤ 300ms（UIMotionKit 硬约束）。「完成 0.5s」由 0.3s + 0.2s 两段串行拼成，不是一段 0.5s。
--   4. 权威数值（金币 / 经验）以服务端结算值为准：数字滚动只做展示插值，终值必须由调用方传入。
--   5. 相位时长集中在本文件的 PHASES 表，调用点不得再写裸数字。

local WorkMotion = {}

local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）

WorkMotion.VERSION = "1.0.0"

-- ============================================================
-- 五相位定义（令牌 + 时长）
-- ============================================================

--- 相位表。字段含义：
---   Token        : UIMotionKit 令牌名（Instant/Fast/Bounce/Base/Slow/Loop）
---   Duration     : 该相位主段落时长（秒）= 对应令牌时长，单段不超过 0.30
---   TailToken    : 追加段令牌（只有「完成」用），尾段与主段串行播放
---   TailDuration : 追加段时长（秒）
---   ScaleFrom    : 入场起始缩放
---   PeakScale    : 循环类呼吸峰值缩放
---   TotalDuration: 该相位从开始到完全结束的总时长（供 UI 侧排文本 / 排按钮解锁时间）
WorkMotion.PHASES = {
    Idle = {
        Key = "Idle",
        Label = "待机",
        Token = "Base",
        Duration = 0.25,
        TotalDuration = 0.25,
    },
    Start = {
        Key = "Start",
        Label = "开始",
        Token = "Slow",
        Duration = 0.30,
        ScaleFrom = 0.90,
        TotalDuration = 0.30,
    },
    Working = {
        Key = "Working",
        Label = "工作中",
        Token = "Loop",
        Duration = 0.30,
        PeakScale = 1.04,
        TotalDuration = 0, -- 循环相位不按固定时长收尾，由 Stop 收
    },
    Done = {
        Key = "Done",
        Label = "完成",
        Token = "Slow",
        Duration = 0.30,
        TailToken = "Fast",
        TailDuration = 0.20,
        PeakScale = 1.08,
        TotalDuration = 0.50, -- 0.30 弹出 + 0.20 落位
    },
    Reward = {
        Key = "Reward",
        Label = "领奖",
        Token = "Slow",
        Duration = 0.30,
        RollToken = "Slow",
        TotalDuration = 0.30,
    },
}

--- 循环相位同时呼吸的控件上限。
--- 依据：UIMotionKit 的 METRICS.LoopMaxActive = 8 是全局循环限流，打工 UI 只占其中一小部分，
--- 避免把主界面常驻呼吸（红点 / 入口）挤掉。
WorkMotion.WORKING_MAX_WIDGETS = 4

-- ============================================================
-- 内部工具
-- ============================================================

--- 取相位定义副本（防止调用方改写常量表）。
--- @param phaseName string 相位名（Idle/Start/Working/Done/Reward）
--- @return table|nil 相位定义副本
function WorkMotion.GetPhase(phaseName)
    local phase = WorkMotion.PHASES[tostring(phaseName or "")]
    if not phase then
        ugcprint("【WorkMotion+GetPhase】错误: 未定义相位 " .. tostring(phaseName))
        return nil
    end
    local copy = {}
    for key, value in pairs(phase) do
        copy[key] = value
    end
    return copy
end

--- 取相位总时长（秒）。循环相位返回 0，表示由 Stop 收尾。
--- @param phaseName string 相位名
--- @return number 总时长
function WorkMotion.GetPhaseDuration(phaseName)
    local phase = WorkMotion.GetPhase(phaseName)
    if not phase then
        return 0
    end
    return tonumber(phase.TotalDuration) or 0
end

--- 按数组重置一组控件的渲染状态（缩放 / 位移 / 透明度）。
--- @param widgets table|nil 控件数组
--- @return number 实际复位数量
local function ResetWidgets(widgets)
    if type(widgets) ~= "table" then
        return 0
    end
    local count = 0
    for _, widget in ipairs(widgets) do
        if widget then
            local ok = UIMotionKit.ResetWidgetRender(widget)
            if ok then
                count = count + 1
            end
        end
    end
    return count
end

-- ============================================================
-- 各相位播放
-- ============================================================

--- 待机：把打工 UI 复位到静止态（开始前的干净状态），不播任何插值。
--- @param Owner userdata 动效宿主（打工 UI 自身）
--- @param Context table|nil { Widgets = { 控件... }, Panel = 面板 }
--- @return boolean 是否有控件被复位
function WorkMotion.PlayIdle(Owner, Context)
    Context = Context or {}
    local resetCount = ResetWidgets(Context.Widgets)
    if Context.Panel then
        -- 面板淡到全不透明、无位移，保证「待机」是确定的静止态
        UIMotionKit.PlayFade(Owner, Context.Panel, nil, 1, "Instant")
        UIMotionKit.PlaySlide(Owner, Context.Panel, 0, 0, 0, 0, "Instant")
    end
    ugcprint("【WorkMotion+PlayIdle】出口: 复位控件数=" .. tostring(resetCount))
    return resetCount > 0
end

--- 开始（0.3s）：面板从 ScaleFrom 放大到基准缩放 + 淡入。
--- @param Owner userdata 动效宿主
--- @param Context table|nil { Panel = 面板, BaseScale = 设计基准缩放(默认1.0), OnFinished = 回调 }
--- @return boolean 是否成功启动
function WorkMotion.PlayStart(Owner, Context)
    Context = Context or {}
    local phase = WorkMotion.GetPhase("Start")
    local panel = Context.Panel
    if not phase or not panel then
        ugcprint("【WorkMotion+PlayStart】警告: 缺少面板控件，开始相位跳过")
        return false
    end

    -- 设计缩放 != 1.0 的面板必须显式给基准值，否则动效结束会把面板压到 1.0（UIMotionKit.SetBaseScale 的同一坑）
    local baseScale = tonumber(Context.BaseScale) or 1.0
    if Context.BaseScale then
        UIMotionKit.SetBaseScale(panel, baseScale)
    end
    local scaleRatio = tonumber(Context.ScaleFrom) or phase.ScaleFrom
    local startScale = baseScale * scaleRatio
    UIMotionKit.PlayFade(Owner, panel, 0, 1, phase.Token)
    -- 显式传 FromScale：不传会被 UIMotionKit 按 1.0 起算，缩放动效在数学上不存在
    local group = UIMotionKit.PlayScale(Owner, panel, baseScale, phase.Token, "work-start", function()
        if Context.OnFinished then
            local ok, err = pcall(Context.OnFinished)
            if not ok then
                ugcprint("【WorkMotion+PlayStart】错误: 完成回调失败, Error=" .. tostring(err))
            end
        end
    end, startScale)
    ugcprint("【WorkMotion+PlayStart】分支: 开始相位启动, Duration=" .. tostring(phase.Duration)
        .. ", FromScale=" .. tostring(startScale) .. ", BaseScale=" .. tostring(baseScale))
    return group ~= nil
end

--- 工作中（循环）：对给定控件做循环呼吸，不逐帧 Tick。
--- 循环相位由 WorkMotion.Stop 收尾，不要重复调用 PlayWorking（会被同键 Kill）。
--- @param Owner userdata 动效宿主
--- @param Context table|nil {
---     Widgets = { 控件... }, PeakScale = 峰值, RepeatCount = 往返次数(-1=无限),
---     BaseScale = 设计基准缩放(默认1.0)
--- }
--- @return number 成功启动的控件数
function WorkMotion.PlayWorking(Owner, Context)
    Context = Context or {}
    local phase = WorkMotion.GetPhase("Working")
    local widgets = Context.Widgets
    if not phase or type(widgets) ~= "table" or #widgets == 0 then
        ugcprint("【WorkMotion+PlayWorking】警告: 未提供循环控件，工作中相位跳过")
        return 0
    end

    local peakScale = tonumber(Context.PeakScale) or phase.PeakScale
    local repeatCount = tonumber(Context.RepeatCount)
    if repeatCount == nil then
        repeatCount = -1 -- 默认整段打工期间持续呼吸，由 Stop 收掉
    end
    local baseScale = tonumber(Context.BaseScale) or 1.0

    local count = 0
    local limit = math.min(#widgets, WorkMotion.WORKING_MAX_WIDGETS)
    for index = 1, limit do
        local widget = widgets[index]
        if widget then
            -- 登记原始缩放：否则呼吸结束会把设计缩放 != 1.0 的控件压到 1.0
            if Context.BaseScale then
                UIMotionKit.SetBaseScale(widget, baseScale)
            end
            -- ExtraKey 必须逐控件区分：同一控件键相同会被 Kill，不同控件同键也会互相干扰
            local group = UIMotionKit.PlayAttention(Owner, widget, {
                ExtraKey = "work-loop-" .. tostring(index),
                PeakScale = peakScale,
                RepeatCount = repeatCount,
                BaseScale = baseScale,
            })
            if group ~= nil then
                count = count + 1
            end
        end
    end
    ugcprint("【WorkMotion+PlayWorking】出口: 呼吸控件数=" .. tostring(count) .. "/" .. tostring(#widgets)
        .. ", RepeatCount=" .. tostring(repeatCount))
    return count
end

--- 完成（0.5s = 0.3s 弹出 + 0.2s 落位）：过冲后回正，结束回调里再交给领奖相位。
--- @param Owner userdata 动效宿主
--- @param Context table|nil { Panel = 面板, BaseScale = 设计基准缩放(默认1.0), OnFinished = 回调 }
--- @return boolean 是否成功启动
function WorkMotion.PlayDone(Owner, Context)
    Context = Context or {}
    local phase = WorkMotion.GetPhase("Done")
    local panel = Context.Panel
    if not phase or not panel then
        ugcprint("【WorkMotion+PlayDone】警告: 缺少面板控件，完成相位跳过")
        return false
    end

    local baseScale = tonumber(Context.BaseScale) or 1.0
    if Context.BaseScale then
        UIMotionKit.SetBaseScale(panel, baseScale)
    end
    local peakRatio = tonumber(Context.PeakScale) or phase.PeakScale
    local peakScale = baseScale * peakRatio
    local started = UIMotionKit.PlayScale(Owner, panel, peakScale, phase.Token, "work-done", function()
        -- 尾段：过冲回正，走 TailToken（0.2s）
        UIMotionKit.PlayScale(Owner, panel, baseScale, phase.TailToken, "work-done", function()
            if Context.OnFinished then
                local ok, err = pcall(Context.OnFinished)
                if not ok then
                    ugcprint("【WorkMotion+PlayDone】错误: 完成回调失败, Error=" .. tostring(err))
                end
            end
        end, peakScale)
    end, baseScale)
    ugcprint("【WorkMotion+PlayDone】分支: 完成相位启动, Total=" .. tostring(phase.TotalDuration)
        .. "s (主段 " .. tostring(phase.Duration) .. " + 尾段 " .. tostring(phase.TailDuration) .. ")")
    return started ~= nil
end

--- 领奖：数字滚动到服务端结算值；可选金币图标飞入。
--- 数字滚动只做展示插值，终值必须是服务端权威值（由调用方传入 ToValue）。
--- @param Owner userdata 动效宿主
--- @param Context table|nil {
---     TextWidget = 数字文本控件, FromValue = 起始值, ToValue = 服务端结算值,
---     Format = 自定义格式化, FlyWidget = 飞行图标, FromX/FromY/ToX/ToY = 飞行起终点,
---     OnFinished = 回调
--- }
--- @return boolean 是否至少启动了数字滚动
function WorkMotion.PlayReward(Owner, Context)
    Context = Context or {}
    local phase = WorkMotion.GetPhase("Reward")
    local textWidget = Context.TextWidget
    if not phase then
        return false
    end

    local fromValue = tonumber(Context.FromValue) or 0
    local toValue = tonumber(Context.ToValue)
    if toValue == nil then
        ugcprint("【WorkMotion+PlayReward】警告: 未提供 ToValue（服务端结算值），领奖相位跳过")
        return false
    end

    local rollStarted = false
    if textWidget then
        local speedScale = tonumber(UIMotionKit.SpeedScale) or 1
        local options = {
            Duration = phase.Duration * speedScale,
            Format = Context.Format,
            OnComplete = Context.OnFinished,
        }
        local group = UIMotionKit.PlayNumberRoll(Owner, textWidget, fromValue, toValue, options)
        -- PlayNumberRoll 在降级 / 关闭时会返回 nil 但已完成终值写入，故这里不把它当失败
        rollStarted = (group ~= nil) or (UIMotionKit.Enabled == false) or (UIMotionKit.ReducedMotion == true)
    else
        ugcprint("【WorkMotion+PlayReward】警告: 未提供数字文本控件，仅保留飞行段")
    end

    -- 金币飞入：起点一般是领取按钮 / 成果图标，终点是金币栏
    local flyWidget = Context.FlyWidget
    if flyWidget and Context.FromX and Context.FromY and Context.ToX and Context.ToY then
        UIMotionKit.PlayRewardFlyTo(Owner, flyWidget,
            Context.FromX, Context.FromY, Context.ToX, Context.ToY, {
                EndScale = Context.EndScale,
                OnArrived = Context.OnArrived,
            })
    end

    ugcprint("【WorkMotion+PlayReward】出口: 数字滚动=" .. tostring(rollStarted)
        .. ", From=" .. tostring(fromValue) .. ", To=" .. tostring(toValue)
        .. ", Fly=" .. tostring(flyWidget ~= nil))
    return rollStarted
end

--- 统一入口：按相位名分发。
--- @param Owner userdata 动效宿主
--- @param phaseName string 相位名（Idle/Start/Working/Done/Reward）
--- @param Context table|nil 各相位的上下文
--- @return boolean 是否成功
function WorkMotion.Play(Owner, phaseName, Context)
    local name = tostring(phaseName or "")
    if name == "Idle" then
        return WorkMotion.PlayIdle(Owner, Context)
    elseif name == "Start" then
        return WorkMotion.PlayStart(Owner, Context)
    elseif name == "Working" then
        return WorkMotion.PlayWorking(Owner, Context) > 0
    elseif name == "Done" then
        return WorkMotion.PlayDone(Owner, Context)
    elseif name == "Reward" then
        return WorkMotion.PlayReward(Owner, Context)
    end
    ugcprint("【WorkMotion+Play】错误: 未知相位 " .. name)
    return false
end

--- 停止该宿主下的全部打工动效并复位控件（打工结束 / UI 销毁前必须调用）。
--- 循环相位（Working）只能靠这里收，否则呼吸会一直挂在控件上。
--- @param Owner userdata 动效宿主
--- @param Widgets table|nil 需要额外复位的控件数组
--- @return number 被停止的动效数
function WorkMotion.Stop(Owner, Widgets)
    local stopped = UIMotionKit.StopAll(Owner)
    ResetWidgets(Widgets)
    ugcprint("【WorkMotion+Stop】出口: 停止动效数=" .. tostring(stopped))
    return stopped
end

return WorkMotion
