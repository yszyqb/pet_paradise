-- BoostFeedback.lua - 【④ 表现块 / G6】助力即时反馈
-- 职责：玩家对宠物助力成功时，在宠物头顶弹一次「助力 +5%（N/10）」飘字，并给本地玩家一条一次性提示。
-- 硬约束：
--   1. 只做客户端表现；服务端（无本地玩家控制器）调用直接返回 false —— Tween 只在客户端生效。
--   2. 飘字走 UIMotionKit.PlayFloatingText（令牌体系），本文件不建 Tick、不建逐帧循环。
--   3. 不修改 CF_FWDRPC / CF_KHDRPC（共享文件）：调用点由骨架负责人统一挂接，见交付说明。
--   4. 头顶飘字需要一张 3DUI 蓝图（子控件名 title，文本控件）；资源未就绪时自动降级为「仅屏幕提示」，
--      不报错、不刷屏（用 LimitedLog 限次），也不阻塞助力主流程。
--   5. 助力次数与上限唯一来源是 PowerCharmManager，本文件不复制数值常量。

local BoostFeedback = {}

local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- 飘字统一入口（令牌 + 单句柄，仅客户端生效）
local TipsPopupHelper = require("Script.Common.UI.TipsPopupHelper") -- 一次性屏幕提示（复用现成 TiShi 控件）
local PowerCharmManager = require("Script.Common.Utils.PowerCharmManager") -- 助力次数 / 叠加上限
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 日志限次，避免每次助力刷屏

BoostFeedback.VERSION = "1.0.0"

-- ============================================================
-- 可调参数（集中在此，调用点不得再写裸数字）
-- ============================================================

--- 头顶飘字 3DUI 蓝图路径（待美术/蓝图产出：一个 ObjectPositionWidget 蓝图，含名为 title 的文本子控件）。
--- 产出后可改这里，或调用 BoostFeedback.SetFloatUIPath 覆盖，不必改业务代码。
BoostFeedback.FLOAT_UI_PATH = "Asset/Blueprint/Prefabs/UI/BoostFloatUI.BoostFloatUI_C"

BoostFeedback.FLOAT_TEXT_WIDGET = "title" -- 飘字文本子控件名（与 ExclusiveTitle / PetPowerUI 的命名保持一致）
BoostFeedback.FLOAT_Z_OFFSET = 120        -- 相对宠物头顶 UI 基座高度的额外抬升（与助力按钮 45 / 进度条 70 错开）
BoostFeedback.FLOAT_DURATION = 0.9        -- 单次飘字时长（秒），内部仍受 UIMotionKit 令牌与全局降级开关约束
BoostFeedback.FLOAT_DISTANCE = 46         -- 飘字上浮像素
BoostFeedback.TIP_DURATION = 1.5          -- 屏幕一次性提示停留时长（秒），停留不是动效，不受 300ms 限制
BoostFeedback.MIN_INTERVAL = 0.15         -- 同一宠物两次飘字最小间隔（秒），防连点刷屏

local FALLBACK_HEAD_OFFSET = { X = 0, Y = 0, Z = 120 } -- 宠物未实现 GetHeadUIOffset 时的兜底头顶偏移

-- 3DUI 实例缓存：key = 宠物 Actor（弱键，Actor 销毁后自动回收）
local FloatInstances = setmetatable({}, { __mode = "k" })
-- 上次飘字时间：key = 宠物 Actor（弱键），用于最小间隔判定
local LastPlayTimes = setmetatable({}, { __mode = "k" })

-- ============================================================
-- 内部工具
-- ============================================================

--- 对象有效性判定：优先 UE.IsValid，缺失时按「非空即可用」处理。
--- @param object userdata|nil 待判定对象
--- @return boolean 是否有效
local function IsObjectValid(object)
    if not object then
        return false
    end
    if UE and UE.IsValid then
        local ok, valid = pcall(function()
            return UE.IsValid(object)
        end)
        if ok then
            return valid == true
        end
    end
    return true
end

--- 生成飘字 / 提示文案。助力满 10 次时改为「已满」表述（验收：10 次后飘字显示「已满 10/10」）。
--- @param stack number 本次助力后的累计次数
--- @param maxStack number 单场打工助力叠加上限
--- @return string 文案
--- @return boolean 是否已满
local function BuildBoostText(stack, maxStack)
    local maxCount = math.max(tonumber(maxStack) or 0, 1)
    local count = math.max(tonumber(stack) or 0, 0)
    if count > maxCount then
        count = maxCount
    end
    if count >= maxCount then
        return string.format("助力已满 %d/%d", maxCount, maxCount), true
    end
    return string.format("助力 +5%%（%d/%d）", count, maxCount), false
end

--- 计算头顶偏移：优先复用宠物自身的 GetHeadUIOffset（会叠加体型缩放与 UIHight），否则用兜底值。
--- @param petActor userdata 宠物 Actor
--- @return table { X, Y, Z } 世界偏移
local function ResolveHeadOffset(petActor)
    if petActor and petActor.GetHeadUIOffset then
        local ok, offset = pcall(function()
            return petActor:GetHeadUIOffset(
                { X = 0, Y = 0, Z = BoostFeedback.FLOAT_Z_OFFSET },
                petActor.LastFinalScale
            )
        end)
        if ok and type(offset) == "table" and offset.Z ~= nil then
            return offset
        end
    end
    return { X = FALLBACK_HEAD_OFFSET.X, Y = FALLBACK_HEAD_OFFSET.Y, Z = FALLBACK_HEAD_OFFSET.Z }
end

--- 取（或创建）宠物头顶的飘字 3DUI 实例。
--- @param petActor userdata 宠物 Actor
--- @return userdata|nil 3DUI 控件实例
--- @return number|nil 实例索引
local function EnsureFloatInstance(petActor)
    local cached = FloatInstances[petActor]
    if cached and cached.Index ~= nil then
        local okGet, widget = pcall(function()
            return UGCWidgetManagerSystem.GetObjectPositionUI(petActor, cached.Index)
        end)
        if okGet and IsObjectValid(widget) then
            return widget, cached.Index
        end
        -- 缓存失效（区域卸载 / 重建）→ 先摘掉旧挂点再重建，避免挂点上留死控件
        pcall(function()
            UGCWidgetManagerSystem.RemoveObjectPositionUI(petActor, cached.Index)
        end)
        FloatInstances[petActor] = nil
    end

    local fullPath = UGCGameSystem.GetUGCResourcesFullPath(BoostFeedback.FLOAT_UI_PATH)
    if not fullPath then
        LimitedLog.Print(BoostFeedback, "BoostFeedback_PathMissing",
            "【BoostFeedback+EnsureFloatInstance】警告: 飘字3DUI路径不可用，本轮仅出屏幕提示, Path="
            .. tostring(BoostFeedback.FLOAT_UI_PATH))
        return nil, nil
    end

    local offset = ResolveHeadOffset(petActor)
    -- AddObjectPositionUI(Actor, Path, Offset, SizeAutoContent, OutViewHide, BeOcclusionHide, ShowSelf)
    -- 出屏即隐藏（OutViewHide=false 表示不因出屏保留），不因遮挡隐藏，便于头顶飘字始终可见
    local okAdd, index = pcall(function()
        return UGCWidgetManagerSystem.AddObjectPositionUI(petActor, fullPath, offset, true, false, false, true)
    end)
    if not okAdd or index == nil then
        LimitedLog.Print(BoostFeedback, "BoostFeedback_AddFailed",
            "【BoostFeedback+EnsureFloatInstance】警告: 飘字3DUI创建失败，本轮仅出屏幕提示, Error=" .. tostring(index))
        return nil, nil
    end
    FloatInstances[petActor] = { Index = index }

    local okGet, widget = pcall(function()
        return UGCWidgetManagerSystem.GetObjectPositionUI(petActor, index)
    end)
    if not okGet or not IsObjectValid(widget) then
        return nil, index
    end
    return widget, index
end

--- 销毁宠物头顶飘字 3DUI（飘字结束后调用；宠物销毁时也应调用 Release）。
--- @param petActor userdata 宠物 Actor
--- @return boolean 是否实际摘除
local function DestroyFloatInstance(petActor)
    local cached = FloatInstances[petActor]
    if not cached or cached.Index == nil then
        return false
    end
    pcall(function()
        UGCWidgetManagerSystem.RemoveObjectPositionUI(petActor, cached.Index)
    end)
    FloatInstances[petActor] = nil
    return true
end

--- 取 3DUI 上的飘字文本控件。
--- @param floatWidget userdata 飘字 3DUI 实例
--- @return userdata|nil 文本控件
local function ResolveTextWidget(floatWidget)
    if not floatWidget then
        return nil
    end
    local textWidget = nil
    local name = BoostFeedback.FLOAT_TEXT_WIDGET
    local okDirect, direct = pcall(function()
        return floatWidget[name]
    end)
    if okDirect and direct ~= nil then
        textWidget = direct
    elseif UGCWidgetManagerSystem and UGCWidgetManagerSystem.GetSubWidget then
        local okSub, sub = pcall(function()
            return UGCWidgetManagerSystem.GetSubWidget(floatWidget, name)
        end)
        if okSub then
            textWidget = sub
        end
    end
    return textWidget
end

--- 展示屏幕一次性提示（复用现成 TiShi 控件；失败退到引擎原生提示）。
--- @param tipText string 提示文案
--- @return boolean 是否成功展示
local function ShowTip(tipText)
    local localPC = nil
    pcall(function()
        localPC = UGCGameSystem.GetLocalPlayerController()
    end)
    local okShow, widget = pcall(function()
        return TipsPopupHelper.Show(localPC, tipText, BoostFeedback.TIP_DURATION)
    end)
    if okShow and widget ~= nil then
        return true
    end
    local okFallback = pcall(function()
        if UGCWidgetManagerSystem and UGCWidgetManagerSystem.ShowTipsUI then
            UGCWidgetManagerSystem.ShowTipsUI(tipText)
        end
    end)
    return okFallback == true
end

-- ============================================================
-- 公开接口
-- ============================================================

--- 覆盖飘字 3DUI 蓝图路径（美术/蓝图改名后可由集成方替换，不必改本文件）。
--- @param path string 项目内相对资源路径
function BoostFeedback.SetFloatUIPath(path)
    if type(path) ~= "string" or path == "" then
        LimitedLog.Print(BoostFeedback, "BoostFeedback_BadPath", "【BoostFeedback+SetFloatUIPath】错误: 路径非法，忽略")
        return false
    end
    BoostFeedback.FLOAT_UI_PATH = path
    return true
end

--- 播放一次助力反馈：头顶飘字 + 一次性提示。
--- @param petActor userdata 被助力的宠物 Actor
--- @param boosterName string|nil 助力玩家名（用于屏幕提示，可为空）
--- @param stack number|nil 本次助力后的累计次数；不传则从 PowerCharmManager 读取
--- @return boolean 是否至少有一种反馈播放成功
function BoostFeedback.Play(petActor, boosterName, stack)
    if not IsObjectValid(petActor) then
        LimitedLog.Print(BoostFeedback, "BoostFeedback_NilPet", "【BoostFeedback+Play】警告: 宠物Actor无效，跳过助力反馈")
        return false
    end
    -- 只有存在本地玩家控制器时才做表现（纯服务端/DS 无渲染能力）
    local localPC = nil
    pcall(function()
        localPC = UGCGameSystem.GetLocalPlayerController()
    end)
    if not localPC then
        LimitedLog.Print(BoostFeedback, "BoostFeedback_NoLocalPC",
            "【BoostFeedback+Play】分支: 无本地玩家控制器（服务端），跳过助力反馈")
        return false
    end

    -- 最小间隔：同一宠物短时间连点只播一次，避免飘字互相覆盖。
    -- 注意：时间接口不可用时（返回 0）不做间隔裁剪，否则会永久拦住后续助力反馈。
    local now = 0
    pcall(function()
        now = UGCGameSystem.GetTimeSeconds(petActor) or 0
    end)
    local hasTime = now ~= nil and now > 0
    local last = LastPlayTimes[petActor]
    if hasTime and last ~= nil and (now - last) < BoostFeedback.MIN_INTERVAL then
        return false
    end
    if hasTime then
        LastPlayTimes[petActor] = now
    end

    local count = tonumber(stack)
    if count == nil then
        local okCount, readCount = pcall(function()
            return PowerCharmManager.GetBoostCount(petActor)
        end)
        count = okCount and readCount or 0
    end
    local maxStack = PowerCharmManager.GetMaxBoostStackPerWork()
    local text, isFull = BuildBoostText(count, maxStack)

    -- 1) 头顶飘字
    local floatOk = false
    local floatWidget, instanceIndex = EnsureFloatInstance(petActor)
    if floatWidget then
        local textWidget = ResolveTextWidget(floatWidget)
        if textWidget then
            pcall(function()
                textWidget:SetText(text)
            end)
            pcall(function()
                floatWidget:SetVisibility(4) -- 4 = SelfHitTestInvisible，只显示不参与点击
            end)
            local okFloat, group = pcall(function()
                return UIMotionKit.PlayFloatingText(floatWidget, textWidget, {
                    Distance = BoostFeedback.FLOAT_DISTANCE,
                    Duration = BoostFeedback.FLOAT_DURATION,
                    OnComplete = function()
                        DestroyFloatInstance(petActor)
                    end,
                })
            end)
            if okFloat and group ~= nil then
                floatOk = true
            else
                -- 动效被总开关/降级关闭时不会回调，兜底用定时器收掉 3DUI（非逐帧）
                pcall(function()
                    UGCGameSystem.SetTimer(petActor, function()
                        DestroyFloatInstance(petActor)
                    end, BoostFeedback.FLOAT_DURATION + 0.2, false)
                end)
                LimitedLog.Print(BoostFeedback, "BoostFeedback_FloatDegraded",
                    "【BoostFeedback+Play】分支: 飘字动效未启动（总开关/降级），走兜底清理, Error=" .. tostring(group))
            end
        else
            -- 蓝图缺少 title 文本控件：3DUI 建了但没内容，直接摘掉，避免空挂点
            DestroyFloatInstance(petActor)
            LimitedLog.Print(BoostFeedback, "BoostFeedback_NoTextWidget",
                "【BoostFeedback+Play】警告: 飘字3DUI缺少文本子控件 " .. tostring(BoostFeedback.FLOAT_TEXT_WIDGET)
                .. "，请检查蓝图, InstanceIndex=" .. tostring(instanceIndex))
        end
    end

    -- 2) 一次性提示（带助力玩家名；无名时与飘字同文案）
    local tipText = text
    if boosterName ~= nil and tostring(boosterName) ~= "" then
        tipText = tostring(boosterName) .. "：" .. text
    end
    local tipOk = ShowTip(tipText)

    ugcprint("【BoostFeedback+Play】出口: Pet=" .. tostring(petActor) .. ", Stack=" .. tostring(count)
        .. "/" .. tostring(maxStack) .. ", IsFull=" .. tostring(isFull)
        .. ", Float=" .. tostring(floatOk) .. ", Tip=" .. tostring(tipOk) .. ", Text=" .. tostring(text))
    return floatOk or tipOk
end

--- 释放某宠物的飘字 3DUI（宠物销毁 / 区域卸载时调用，防止挂点残留）。
--- @param petActor userdata 宠物 Actor
--- @return boolean 是否实际摘除
function BoostFeedback.Release(petActor)
    local removed = DestroyFloatInstance(petActor)
    LastPlayTimes[petActor] = nil
    return removed
end

return BoostFeedback
