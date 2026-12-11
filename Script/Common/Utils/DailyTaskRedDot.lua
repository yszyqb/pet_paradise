--- 主界面「任务入口红点」。
--- 作用：每日任务（每日打工 10 次 / 每日完美打工 5 次）已达成但尚未领取时，
---       在主界面 OpenShop 的任务图标右下角显示红点（控件 Image_RenWuRedDot）。
--- 与任务页内的红点分工：任务页 RenWuLan 的条目红点继续保留，两处并存、共用同一判定口径；
--- 各自独立注册属性变化委托（引擎委托为多播，不会互相覆盖）。
--- 判定口径与 RenWu_1 / RenWu_2 的领取条件保持一致：
---       计数 >= 目标 且 计数 < 9999999（服务端领取后写入的哨兵值）。
--- 数据来源是玩家角色属性，属性变化（打工计数增长 / 领取回写 / 跨天重置）会自动刷新。

local DailyTaskRedDot = {}

local WIDGET_NAME = "Image_RenWuRedDot" -- OpenShop 里任务图标右下角的红点控件
local CLAIMED_ATTRIBUTE_FLAG = 9999999 -- 与 RenWu_1 / RenWu_2 的已领取判定一致
local RETRY_INTERVAL = 1.0 -- Pawn / 控件未就绪时的重试间隔（秒）
local MAX_RETRY_ATTEMPTS = 10 -- 重试上限，避免常驻定时器

local TASKS = {
    { AttributeName = "DaylityWorkCount", TargetCount = 10 }, -- 每日打工
    { AttributeName = "DaylityPerfectWorkCount", TargetCount = 5 }, -- 每日完美打工
}

local Host = nil -- 当前登记的主界面（OpenShop）实例
local RedDotWidget = nil -- 已解析出的红点控件
local DelegateOwner = nil -- 属性委托所属角色
local Delegates = {} -- 属性名 → 委托句柄
local RetryTimer = nil -- 初始化重试定时器句柄
local RetryAttempt = 0 -- 已重试次数

--- 按名称解析红点控件。该控件不是蓝图变量（bIsVariable=false），
--- 只能走 GetWidgetFromName，再退化到 WidgetTree.FindWidget。
---@return UImage|nil widget 红点控件
local function ResolveRedDotWidget()
    if RedDotWidget then
        return RedDotWidget
    end
    if not Host then
        return nil
    end
    local widget = nil
    local ok, result = pcall(function() -- 变量字段未必生成，读失败不能影响主流程。
        return Host[WIDGET_NAME]
    end)
    if ok then
        widget = result
    end
    if not widget and Host.GetWidgetFromName then
        local queryOk, found = pcall(function()
            return Host:GetWidgetFromName(WIDGET_NAME)
        end)
        if queryOk then
            widget = found
        end
    end
    if not widget and Host.WidgetTree and Host.WidgetTree.FindWidget then
        local findOk, found = pcall(function()
            return Host.WidgetTree:FindWidget(WIDGET_NAME)
        end)
        if findOk then
            widget = found
        end
    end
    RedDotWidget = widget or nil
    return RedDotWidget
end

--- 取本地玩家角色（任务计数属性宿主）。
---@return APawn|nil pawn 玩家角色
local function GetLocalPawn()
    if not Host then
        return nil
    end
    local controller = STExtraGameplayStatics.GetFirstPlayerController(Host)
    if not controller then
        return nil
    end
    return controller:K2_GetPawn()
end

--- 是否存在「已达成且未领取」的每日任务。
---@param pawn APawn 属性宿主
---@return boolean claimable 是否需要亮红点
local function HasClaimableDailyTask(pawn)
    for _, config in ipairs(TASKS) do
        local readOk, rawValue = pcall(function()
            return UGCAttributeSystem.GetGameAttributeValue(pawn, config.AttributeName)
        end)
        local count = math.floor(tonumber(readOk and rawValue or nil) or 0)
        if count >= config.TargetCount and count < CLAIMED_ATTRIBUTE_FLAG then
            return true
        end
    end
    return false
end

--- 解绑属性变化委托，界面销毁路径必须调用。
---@return nil
local function UnregisterDelegates()
    if DelegateOwner then
        for attributeName, delegate in pairs(Delegates) do
            local removeOk, removeError = pcall(function()
                UGCAttributeSystem.RemoveGameAttributeChangedDelegate(DelegateOwner, attributeName, delegate)
            end)
            if not removeOk then
                ugcprint("【DailyTaskRedDot+UnregisterDelegates】错误: 移除委托失败, Attribute=" ..
                    tostring(attributeName) .. ", Error=" .. tostring(removeError))
            end
        end
    end
    DelegateOwner = nil
    Delegates = {}
end

--- 把当前状态写到红点控件。
---@return boolean applied 是否成功写入（Pawn / 控件未就绪时返回 false）
local function ApplyVisibility()
    local widget = ResolveRedDotWidget()
    if not widget then
        return false
    end
    local pawn = GetLocalPawn()
    if not pawn then
        return false
    end
    local show = HasClaimableDailyTask(pawn)
    if Host then
        Host._renWuRedDotWantShow = show
    end
    local effectiveShow = show and (not Host or Host.bMenuExpanded ~= false)
    local visibility = effectiveShow and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed
    local setOk, setError = pcall(function() -- 红点不参与点击命中，避免挡住任务按钮。
        widget:SetVisibility(visibility)
    end)
    if not setOk then
        ugcprint("【DailyTaskRedDot+ApplyVisibility】错误: " .. tostring(setError))
        RedDotWidget = nil -- 控件可能已失效，下次重新解析
        return false
    end
    if Host and Host.RefreshCollapseToggleRedDot then
        pcall(function()
            Host:RefreshCollapseToggleRedDot()
        end)
    end
    return true
end

--- 注册任务计数属性变化回调，让红点随打工进度 / 领取回写实时刷新。
---@param pawn APawn 属性宿主
---@return nil
local function RegisterDelegates(pawn)
    UnregisterDelegates()
    DelegateOwner = pawn
    for _, config in ipairs(TASKS) do
        local registerOk, delegate = pcall(function()
            return UGCAttributeSystem.AddGameAttributeChangedDelegate(pawn, config.AttributeName, function()
                ApplyVisibility()
            end)
        end)
        if registerOk and delegate then
            Delegates[config.AttributeName] = delegate
        else
            ugcprint("【DailyTaskRedDot+RegisterDelegates】错误: 注册失败, Attribute=" ..
                tostring(config.AttributeName) .. ", Error=" .. tostring(delegate))
        end
    end
end

--- 完成一次初始化：解析控件 → 挂委托 → 立即判定一次。
---@return boolean ready 初始化是否完成
local function TryInit()
    if not Host then
        return false
    end
    if not ResolveRedDotWidget() then
        return false
    end
    local pawn = GetLocalPawn()
    if not pawn then
        return false
    end
    RegisterDelegates(pawn)
    ApplyVisibility()
    return true
end

--- Pawn / 控件晚于主界面就绪时，按固定间隔重试，成功或达到上限后停止。
---@return nil
local function ScheduleRetry()
    if not Host or RetryTimer or RetryAttempt >= MAX_RETRY_ATTEMPTS then
        return
    end
    RetryTimer = UGCGameSystem.SetTimer(Host, function()
        RetryTimer = nil
        if not Host then
            return
        end
        RetryAttempt = RetryAttempt + 1
        if not TryInit() and RetryAttempt < MAX_RETRY_ATTEMPTS then
            ScheduleRetry()
        end
    end, RETRY_INTERVAL, false)
end

--- 清理全部状态（定时器 / 委托 / 控件缓存）。
---@return nil
local function Reset()
    if RetryTimer and Host then
        pcall(function()
            UGCGameSystem.ClearTimer(Host, RetryTimer)
        end)
    end
    RetryTimer = nil
    RetryAttempt = 0
    UnregisterDelegates()
    RedDotWidget = nil
end

--- 登记主界面宿主，由 OpenShop:Construct 调用。
---@param host UUserWidget 主界面实例
---@return nil
function DailyTaskRedDot.Register(host)
    if not host then
        return
    end
    if Host == host then
        DailyTaskRedDot.Refresh()
        return
    end
    Reset()
    Host = host
    RetryAttempt = 0
    if not TryInit() then
        ScheduleRetry()
    end
end

--- 注销宿主，由 OpenShop:Destruct 调用。
---@param host UUserWidget|nil 主界面实例（省略表示无条件注销）
---@return nil
function DailyTaskRedDot.Unregister(host)
    if host and Host ~= host then
        return
    end
    Reset()
    Host = nil
end

--- 外部主动刷新（例如领取奖励后立即刷新）。
---@return boolean applied 是否写入成功
function DailyTaskRedDot.Refresh()
    return ApplyVisibility()
end

--- 查询当前是否存在已达成且未领取的每日任务（用于折叠开关汇总红点判定）。
---@return boolean claimable
function DailyTaskRedDot.HasClaimable()
    local pawn = GetLocalPawn()
    if not pawn then
        return false
    end
    return HasClaimableDailyTask(pawn)
end

return DailyTaskRedDot
