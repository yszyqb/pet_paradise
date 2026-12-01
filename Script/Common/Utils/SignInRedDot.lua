--- 主界面「签到入口红点」。
--- 作用：签到活动存在「今日可签到但尚未签到」的活动时，
---       在主界面 OpenShop 的签到图标右下角显示红点（控件 Image_QianDaoRedDot）。
--- 判定口径与签到界面 Tab 上的红点保持一致（SignInEvent_Main_UIBP:RefreshTabMenuButton：
---       Common.GetCurrentTime() > 该活动 NextDayTime），但补两条约束，避免常亮：
---       ① 活动必须在有效期内（StartTime <= 现在 < EndTime，EndTime=0 视为不限）；
---       ② 累计天数未达上限（DayNum < #Awards），否则全部领完后 NextDayTime 会永远早于当前时间。
--- 刷新时机：签到组件数据变化（签到成功 / 跨天补签重置 → OnUpdateSignInEventDataDelegate）、
---       配置加载完成（OnConfigDataLoaded）、以及界面停留期间跨零点（低频定时器兜底）。

local SignInRedDot = {}

local WIDGET_NAME = "Image_QianDaoRedDot" -- OpenShop 里签到图标右下角的红点控件
local RETRY_INTERVAL = 1.0 -- 签到组件 / 控件未就绪时的重试间隔（秒）
local MAX_RETRY_ATTEMPTS = 10 -- 重试上限，避免常驻定时器
local POLL_INTERVAL = 60.0 -- 界面停留期间的可签到状态巡检间隔（秒），用于跨零点刷新

local Host = nil -- 当前登记的主界面（OpenShop）实例
local RedDotWidget = nil -- 已解析出的红点控件
local Component = nil -- 已挂委托的签到组件（SignInEventComponent）
local DataDelegateAdded = false -- 是否已挂数据变化回调
local ConfigDelegateAdded = false -- 是否已挂配置加载完成回调
local RetryTimer = nil -- 初始化重试定时器句柄
local RetryAttempt = 0 -- 已重试次数
local PollTimer = nil -- 巡检定时器句柄

--- 取签到管理器（ExtendResource 官方模板提供的全局对象，可能尚未加载）。
---@return table|nil manager 签到管理器
local function GetManager()
    local ok, manager = pcall(function()
        return SignInEventManager
    end)
    if not ok or not manager then
        return nil
    end
    return manager
end

--- 取签到组件（客户端本地玩家的 SignInEventComponent）。
---@return UObject|nil component 签到组件
local function GetComponent()
    local manager = GetManager()
    if not manager or not manager.GetLocalComponent then
        return nil
    end
    local ok, comp = pcall(function()
        return manager:GetLocalComponent()
    end)
    if not ok then
        return nil
    end
    return comp
end

--- 取当前时间戳；优先用签到模板的 Common.GetCurrentTime（含 GM 时间偏移），退化为 os.time。
---@return number timestamp 当前时间戳（秒）
local function GetNow()
    local ok, now = pcall(function()
        if Common and Common.GetCurrentTime then
            return Common.GetCurrentTime(false)
        end
        return os.time()
    end)
    if ok and tonumber(now) then
        return tonumber(now)
    end
    return os.time()
end

--- 某活动当前是否可签到。
---@param manager table 签到管理器
---@param comp UObject 签到组件
---@param eventID number 签到活动 ID
---@param config table 活动配置
---@param now number 当前时间戳
---@return boolean claimable 是否可签到
local function IsEventClaimable(manager, comp, eventID, config, now)
    local startTime = tonumber(config and config.StartTime) or 0
    local endTime = tonumber(config and config.EndTime) or 0
    if now < startTime then
        return false
    end
    if endTime ~= 0 and now >= endTime then
        return false
    end
    local readOk, data = pcall(function()
        return comp:GetEventData(eventID)
    end)
    if not readOk or not data then
        return false
    end
    local dayNum = math.floor(tonumber(data.DayNum) or 0)
    local nextDayTime = tonumber(data.NextDayTime) or 0
    if nextDayTime <= 0 then
        nextDayTime = 0 -- 尚未签到过的活动 NextDayTime=0，视为可签
    end
    if now <= nextDayTime then
        return false -- 今日已签到（NextDayTime 指向下一个自然日 0 点）
    end
    local maxDays = 0
    if type(config.Awards) == "table" then
        maxDays = #config.Awards
    end
    if maxDays > 0 and dayNum >= maxDays then
        return false -- 该活动奖励已全部领完
    end
    return true
end

--- 是否存在「今日可签到」的活动。
---@return boolean claimable 是否需要亮红点
local function HasClaimableSignIn()
    local manager = GetManager()
    if not manager or type(manager.ConfigDatas) ~= "table" then
        return false
    end
    local comp = Component or GetComponent()
    if not comp then
        return false
    end
    local now = GetNow()
    for eventID, config in pairs(manager.ConfigDatas) do
        if config then
            if IsEventClaimable(manager, comp, eventID, config, now) then
                return true
            end
        end
    end
    return false
end

--- 按名称解析红点控件。该控件不是蓝图变量，只能走 GetWidgetFromName，
--- 再退化到 WidgetTree.FindWidget。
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

--- 解绑签到组件上的委托，界面销毁路径必须调用。
---@return nil
local function UnregisterDelegates()
    if Component then
        if DataDelegateAdded and Component.OnUpdateSignInEventDataDelegate then
            pcall(function()
                Component.OnUpdateSignInEventDataDelegate:Remove(SignInRedDot.OnSignInDataChanged, SignInRedDot)
            end)
        end
        if ConfigDelegateAdded and Component.OnConfigDataLoaded then
            pcall(function()
                Component.OnConfigDataLoaded:Remove(SignInRedDot.OnConfigLoaded, SignInRedDot)
            end)
        end
    end
    DataDelegateAdded = false
    ConfigDelegateAdded = false
    Component = nil
end

--- 把当前状态写到红点控件。
---@return boolean applied 是否成功写入（组件 / 控件未就绪时返回 false）
local function ApplyVisibility()
    local widget = ResolveRedDotWidget()
    if not widget then
        return false
    end
    if not GetComponent() then
        return false
    end
    local show = HasClaimableSignIn()
    local visibility = show and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed
    local setOk, setError = pcall(function() -- 红点不参与点击命中，避免挡住签到按钮。
        widget:SetVisibility(visibility)
    end)
    if not setOk then
        ugcprint("【SignInRedDot+ApplyVisibility】错误: " .. tostring(setError))
        RedDotWidget = nil -- 控件可能已失效，下次重新解析
        return false
    end
    return true
end

--- 签到组件数据变化回调：签到成功 / 跨天重置后立即刷新红点。
--- 保持「模块方法 + 模块实例」形式，与 Delegate:Add(callable, obj) 的官方用法一致。
---@return nil
function SignInRedDot.OnSignInDataChanged()
    ApplyVisibility()
end

--- 签到配置表加载完成回调：配置到位后补判一次。
---@return nil
function SignInRedDot.OnConfigLoaded()
    ApplyVisibility()
end

--- 挂签到组件的委托：数据变化 / 配置加载完成后立即刷新红点。
---@param comp UObject 签到组件
---@return nil
local function RegisterDelegates(comp)
    UnregisterDelegates()
    Component = comp
    if comp.OnUpdateSignInEventDataDelegate then
        local ok, err = pcall(function()
            comp.OnUpdateSignInEventDataDelegate:Add(SignInRedDot.OnSignInDataChanged, SignInRedDot)
        end)
        if ok then
            DataDelegateAdded = true
        else
            ugcprint("【SignInRedDot+RegisterDelegates】错误: 注册数据委托失败, Error=" .. tostring(err))
        end
    end
    if comp.OnConfigDataLoaded then
        local ok, err = pcall(function()
            comp.OnConfigDataLoaded:Add(SignInRedDot.OnConfigLoaded, SignInRedDot)
        end)
        if ok then
            ConfigDelegateAdded = true
        else
            ugcprint("【SignInRedDot+RegisterDelegates】错误: 注册配置委托失败, Error=" .. tostring(err))
        end
    end
end

--- 启动低频巡检：界面停留期间跨零点时也要把红点亮/灭过来。
---@return nil
local function StartPollTimer()
    if PollTimer or not Host then
        return
    end
    PollTimer = UGCGameSystem.SetTimer(Host, function()
        PollTimer = nil
        if not Host then
            return
        end
        ApplyVisibility()
        StartPollTimer()
    end, POLL_INTERVAL, false)
end

--- 停止巡检定时器。
---@return nil
local function StopPollTimer()
    if PollTimer and Host then
        pcall(function()
            UGCGameSystem.ClearTimer(Host, PollTimer)
        end)
    end
    PollTimer = nil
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
    local comp = GetComponent()
    if not comp then
        return false
    end
    if Component ~= comp then
        RegisterDelegates(comp)
    end
    ApplyVisibility()
    StartPollTimer()
    return true
end

--- 控件 / 签到组件晚于主界面就绪时，按固定间隔重试，成功或达到上限后停止。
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
    StopPollTimer()
    UnregisterDelegates()
    RedDotWidget = nil
end

--- 登记主界面宿主，由 OpenShop:Construct 调用。
---@param host UUserWidget 主界面实例
---@return nil
function SignInRedDot.Register(host)
    if not host then
        return
    end
    if Host == host then
        SignInRedDot.Refresh()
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
function SignInRedDot.Unregister(host)
    if host and Host ~= host then
        return
    end
    Reset()
    Host = nil
end

--- 外部主动刷新（例如签到成功后立即刷新）。
---@return boolean applied 是否写入成功
function SignInRedDot.Refresh()
    return ApplyVisibility()
end

return SignInRedDot
