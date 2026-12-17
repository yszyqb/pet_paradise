-- 任务入口与任务页只认同一份已校验的服务端快照，含未打开的页签和活跃宝箱。
local DailyTaskRedDot = {}
local Bridge = require("Script.Common.Utils.TaskCenterBridge")
local WIDGET_NAME = "Image_RenWuRedDot"
local POLL_INTERVAL = 12
local Host, RedDotWidget, Controller, RebornController, Timer, Reborn, RefreshTimer
local Claimable = false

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

local function anyReady(view)
    if not view.ready or view.testing or view.claimPending then return false end
    for _,group in ipairs({"daily","weekly","guide","dailyBoxes","weeklyBoxes"}) do
        for _,row in ipairs(view[group] or {}) do
            if row.claimable and not row.claimed and not row.locked and not row.unavailable then
                return true
            end
        end
    end
    return false
end

function DailyTaskRedDot.Refresh()
    if not Host then return false end
    Host._renWuRedDotWantShow=Claimable
    local widget=ResolveRedDotWidget()
    local show=Claimable and Host.bMenuExpanded~=false
    local ok=widget and pcall(function()
        widget:SetVisibility(show and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed)
    end)
    if not ok then RedDotWidget=nil end
    if Host.RefreshCollapseToggleRedDot then pcall(Host.RefreshCollapseToggleRedDot,Host) end
    return ok==true
end

local function observe(pc,view)
    if not Host or pc~=UGCGameSystem.GetLocalPlayerController() then return end
    Controller=pc
    Claimable=anyReady(view)
    DailyTaskRedDot.Refresh()
    if view.entryReady~=nil then
        Host._entryRedDotWantShow=view.entryReady
        Host._entryHintCost=view.entryCost
    end
    if view.entryReady~=nil and Host.RefreshSystemDots then Host:RefreshSystemDots() end
end

local function observeReborn(pc,ready,cost)
    if not Host or pc~=UGCGameSystem.GetLocalPlayerController() then return end
    RebornController=pc
    Host._rebornRedDotWantShow,Host._rebornHintCost=ready,cost
    if Host.RefreshSystemDots then Host:RefreshSystemDots() end
end

local function clearController()
    Controller,RebornController,Claimable=nil,nil,false
    if Host then
        Host._entryRedDotWantShow,Host._entryHintCost=false,nil
        Host._rebornRedDotWantShow,Host._rebornHintCost=false,nil
        DailyTaskRedDot.Refresh()
        if Host.RefreshSystemDots then pcall(Host.RefreshSystemDots,Host) end
    end
end

-- 合并转生、洗练和余额跨档的刷新请求，不抢前台任务查询。
function DailyTaskRedDot.AfterPetChange()
    local host=Host
    if not host or RefreshTimer then return end
    local retries=0
    local function refresh()
        if Host~=host then return end
        RefreshTimer=nil
        local pc=UGCGameSystem.GetLocalPlayerController()
        if pc and not Bridge.PollHud(pc) and retries<2 then
            retries=retries+1
            RefreshTimer=UGCGameSystem.SetTimer(host,refresh,0.6,false)
        end
    end
    RefreshTimer=UGCGameSystem.SetTimer(host,refresh,0.5,false)
end

local function onMaterialsSynced(host)
    if host==Host then DailyTaskRedDot.AfterPetChange() end
end

local function onReborn(host,pet,code)
    if host==Host and Reborn and code==Reborn.RESULT_OK then DailyTaskRedDot.AfterPetChange() end
end

function DailyTaskRedDot.Unregister(host)
    if not Host or host~=Host then return end
    Bridge.SetHudObserver(nil)
    Bridge.SetRebornHudObserver(nil)
    if UGCEventSystem then pcall(UGCEventSystem.RemoveListener,UGCEventSystem,"Phase2StateSynced",onMaterialsSynced,host) end
    if Reborn then pcall(Reborn.RemoveResultListener,onReborn,host) end
    if RefreshTimer then pcall(UGCGameSystem.ClearTimer,host,RefreshTimer) end
    Reborn,RefreshTimer=nil,nil
    if Timer then pcall(UGCGameSystem.ClearTimer,Host,Timer) end
    clearController()
    Host,RedDotWidget,Timer=nil,nil,nil
end

function DailyTaskRedDot.Register(host)
    if not host then return end
    if Host==host then return DailyTaskRedDot.Refresh() end
    DailyTaskRedDot.Unregister(Host)
    Host=host
    local ok,module=pcall(require,"Script.Common.Utils.RebornSystem")
    if ok and type(module)=="table" and module.AddResultListener then
        if pcall(module.AddResultListener,onReborn,host) then Reborn=module end
    end
    Bridge.SetHudObserver(observe)
    Bridge.SetRebornHudObserver(observeReborn)
    if UGCEventSystem then pcall(UGCEventSystem.AddListener,UGCEventSystem,"Phase2StateSynced",onMaterialsSynced,host) end
    DailyTaskRedDot.Refresh()
    local function poll()
        if Host~=host then return end
        local pc=UGCGameSystem.GetLocalPlayerController()
        if (Controller and Controller~=pc) or (RebornController and RebornController~=pc) then clearController() end
        if pc then Bridge.PollHud(pc) end
    end
    -- 读档完成前短暂重查，正常时低频巡检，页面同步或领取回包则立即更新。
    local function schedule()
        if Host~=host then return end
        pcall(poll)
        if Host==host then
            Timer=UGCGameSystem.SetTimer(host,schedule,Controller and POLL_INTERVAL or 2,false)
        end
    end
    schedule()
end

function DailyTaskRedDot.HasClaimable()
    return Claimable
end

return DailyTaskRedDot
