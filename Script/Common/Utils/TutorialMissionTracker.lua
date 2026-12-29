--- 新手引导「当前任务」常驻提示。
--- 作用：把引导状态机产出的当前目标，常驻显示在主界面 OpenShop 的 NowMisson 文本块上。
--- 与 NewPlayerTutorialPanelMCP 的分工：
---   弹窗负责「一次性说明 + 继续/跳过按钮」；本模块负责「面板关掉后仍旧能看到下一步做什么」。
--- 生命周期：引导开始（Reset）→ 每步 SetMission → 跳过/完成（Finish）后本次对局不再展示。
--- 文本内容由 NewPlayerTutorial 单独维护，本模块只做「何时显示 + 写到哪个控件」。
local TutorialMissionTracker = {}

local WIDGET_NAME = "NowMisson" -- 主界面里承载当前任务的文本块名称
local VISIBLE_NO_HIT = 3 -- ESlateVisibility.SelfHitTestInvisible：显示但不拦截点击
local HIDDEN_COLLAPSED = 2 -- ESlateVisibility.Collapsed：不占位、不拦截

local Host = nil -- 当前登记的主界面（OpenShop）实例
local TextWidget = nil -- 已解析出的 NowMisson 文本块
local PendingText = "" -- 当前应显示的文本，空串表示不显示
local Visible = false -- 是否处于显示态
local Finished = false -- 是否已跳过/完成：置真后本次对局不再展示

--- 判断控件是否仍然可用（引擎对象可能已随界面销毁）。
--- @param widget UObject|nil 待校验的控件
--- @return boolean valid 是否可用
local function IsWidgetValid(widget)
    if not widget then
        return false
    end
    if UE and UE.IsValid then
        local ok, result = pcall(function() -- UE.IsValid 调用保护结果
            return UE.IsValid(widget)
        end)
        if ok then
            return result == true
        end
    end
    return true
end

--- 按名称解析 NowMisson 文本块，结果做缓存。
--- 该控件在设计期不是蓝图变量（bIsVariable=false），因此走 GetWidgetFromName / WidgetTree.FindWidget。
--- @return UTextBlock|nil widget 文本块
local function ResolveTextWidget()
    if IsWidgetValid(TextWidget) then
        return TextWidget
    end
    TextWidget = nil
    if not IsWidgetValid(Host) then
        return nil
    end

    local resolved = nil -- 本次解析结果
    if Host.GetWidgetFromName then
        local ok, result = pcall(function() -- 按名称取控件的结果
            return Host:GetWidgetFromName(WIDGET_NAME)
        end)
        if ok then
            resolved = result
        end
    end
    if not IsWidgetValid(resolved) and Host.WidgetTree and Host.WidgetTree.FindWidget then
        local ok, result = pcall(function() -- 退化到控件树查找
            return Host.WidgetTree:FindWidget(WIDGET_NAME)
        end)
        if ok then
            resolved = result
        end
    end

    if IsWidgetValid(resolved) and resolved.SetText then
        TextWidget = resolved
        return TextWidget
    end
    return nil
end

--- 计算当前实际要显示的文本（未激活或已结束时为空串）。
--- @return string text 要写进控件的文本
local function GetActiveText()
    if Finished or not Visible then
        return ""
    end
    return PendingText
end

--- 把当前状态写到 NowMisson 上；控件不可用时返回 false（登记宿主后会再补一次）。
--- @return boolean applied 是否写入成功
local function ApplyText()
    local widget = ResolveTextWidget()
    if not widget then
        return false
    end

    local text = GetActiveText() -- 本次要显示的文本
    local ok, errorMessage = pcall(function() -- 写文本与显隐的保护结果
        widget:SetText(text)
        if widget.SetVisibility then
            widget:SetVisibility(text == "" and HIDDEN_COLLAPSED or VISIBLE_NO_HIT)
        end
    end)
    if not ok then
        ugcprint("【TutorialMissionTracker+ApplyText】错误: 写入 NowMisson 失败, error=" .. tostring(errorMessage))
        TextWidget = nil -- 控件可能已失效，下次重新解析
        return false
    end
    return true
end

--- 登记主界面实例（OpenShop:Construct 调用），并立刻补上尚未显示的引导任务。
--- @param host UUserWidget OpenShop 主界面实例
--- @return boolean registered 是否完成登记
local guideMode, previousVisibility = false, nil

local function IsVisibilityHidden(vis)
    if vis == 1 or vis == 2 then
        return true
    end
    if ESlateVisibility then
        if vis == ESlateVisibility.Collapsed or vis == ESlateVisibility.Hidden then
            return true
        end
    end
    if UE and UE.ESlateVisibility then
        if vis == UE.ESlateVisibility.Collapsed or vis == UE.ESlateVisibility.Hidden then
            return true
        end
    end
    return false
end

local function GetDefaultHostVisibility()
    if ESlateVisibility and ESlateVisibility.SelfHitTestInvisible ~= nil then
        return ESlateVisibility.SelfHitTestInvisible
    end
    if UE and UE.ESlateVisibility and UE.ESlateVisibility.SelfHitTestInvisible ~= nil then
        return UE.ESlateVisibility.SelfHitTestInvisible
    end
    return 4
end

function TutorialMissionTracker.SetGuideMode(active)
    local wasGuideMode = guideMode
    guideMode = active == true
    if not IsWidgetValid(Host) then return end
    if guideMode then
        -- 严禁将全屏守卫已设置的 Collapsed/Hidden 存作恢复目标，否则教程结束后会把主界面永久设回隐藏态。
        if previousVisibility == nil or IsVisibilityHidden(previousVisibility) then
            local curVis = Host.GetVisibility and Host:GetVisibility() or nil
            if curVis ~= nil and not IsVisibilityHidden(curVis) then
                previousVisibility = curVis
            else
                previousVisibility = GetDefaultHostVisibility()
            end
        end
        Host:SetVisibility(ESlateVisibility.Collapsed)
    else
        local curVis = Host.GetVisibility and Host:GetVisibility() or nil
        if wasGuideMode or previousVisibility ~= nil or IsVisibilityHidden(curVis) then
            local targetVis = (previousVisibility ~= nil and not IsVisibilityHidden(previousVisibility))
                and previousVisibility or GetDefaultHostVisibility()
            local okGuard, guard = pcall(require, "Script.Common.UI.FullScreenHudGuard")
            if okGuard and guard and guard.IsActive and guard.IsActive() then
                if guard.DeferOpenShopRestore then
                    pcall(guard.DeferOpenShopRestore, targetVis)
                end
                previousVisibility = nil
                return
            end
            Host:SetVisibility(targetVis)
            previousVisibility = nil
            if Host.SyncMenuHits then
                pcall(Host.SyncMenuHits, Host)
            elseif Host.RefreshMenuHits then
                pcall(Host.RefreshMenuHits, Host)
            end
            ugcprint("【TutorialMissionTracker+SetGuideMode】已恢复主界面可见性, targetVis=" .. tostring(targetVis))
        end
    end
end

function TutorialMissionTracker.Register(host)
    if not IsWidgetValid(host) then
        ugcprint("【TutorialMissionTracker+Register】错误: 主界面实例无效，未登记")
        return false
    end
    if Host ~= host then previousVisibility = nil end
    Host = host
    TutorialMissionTracker.SetGuideMode(guideMode)
    TextWidget = nil -- 换了实例，控件缓存作废
    local applied = ApplyText() -- 补显示当前任务（已跳过/完成时会把控件收起）
    ugcprint("【TutorialMissionTracker+Register】数据: applied=" .. tostring(applied) .. ", text=" .. tostring(GetActiveText()) .. ", finished=" .. tostring(Finished))
    return true
end

--- 注销主界面实例（OpenShop:Destruct 调用），避免持有已销毁控件。
--- @param host UUserWidget OpenShop 主界面实例
--- @return boolean unregistered 是否完成注销
function TutorialMissionTracker.Unregister(host)
    if Host ~= nil and host ~= nil and Host ~= host then
        return false
    end
    Host = nil
    TextWidget = nil
    return true
end

--- 设置当前任务文本；跳过/完成后调用会被忽略。
--- @param text string 任务文本（含前缀）
--- @return boolean shown 是否已写入控件
function TutorialMissionTracker.SetMission(text)
    if Finished then
        return false
    end
    local safeText = tostring(text or "") -- 归一化后的文本
    if safeText == "" then
        return TutorialMissionTracker.Clear()
    end
    PendingText = safeText
    Visible = true
    return ApplyText()
end

--- 收起当前任务提示（保留文本，重新显示时无需重算）。
--- @return boolean hidden 是否已写入控件
function TutorialMissionTracker.Clear()
    Visible = false
    return ApplyText()
end

--- 结束本次引导：永久收起提示，直到下一次 Reset（新一局引导）。
--- @return boolean finished 是否已写入控件
function TutorialMissionTracker.Finish()
    Finished = true
    Visible = false
    PendingText = ""
    local applied = ApplyText() -- 立即把控件收起
    ugcprint("【TutorialMissionTracker+Finish】数据: applied=" .. tostring(applied) .. ", 本次对局不再展示新手任务提示")
    return applied
end

--- 重置为「引导未开始」状态（新一局引导启动时调用）。
--- @return boolean reset 是否完成重置
function TutorialMissionTracker.Reset()
    Finished = false
    Visible = false
    PendingText = ""
    return ApplyText()
end

--- 当前是否已跳过/完成。
--- @return boolean finished 是否已结束
function TutorialMissionTracker.IsFinished()
    return Finished
end

--- 当前应显示的文本（空串表示不显示），供调用方判断是否需要重复设置。
--- @return string text 当前文本
function TutorialMissionTracker.GetMission()
    return GetActiveText()
end

-- 由真实区域入口和选择界面登记目标，避免在屏幕上写死按钮坐标。
local entries = {}
local choice
function TutorialMissionTracker.Entry(area, widget)
    entries[area] = widget
end

function TutorialMissionTracker.RemoveEntry(area, widget)
    if entries[area] == widget then entries[area] = nil end
end

local activeArea
function TutorialMissionTracker.Focus(area)
    activeArea=area
    if choice and choice.area~=area then
        local old, oldArea = choice.widget, choice.area
        choice=nil
        local released = false
        pcall(function()
            local guard = require("Script.Common.UI.FullScreenHudGuard")
            if guard.ExitByOwner and guard.ExitByOwner(old) then
                released = true
            end
            if not released and guard.Exit then
                guard.Exit(oldArea == "Work" and "PetChoice" or "PetChoice1")
            end
        end)
        pcall(function()
            require("Script.Common.UI.UIMotionKit").Release(old)
        end)
        if IsWidgetValid(old) then pcall(function() old:RemoveFromParent() end) end
    end
end

local function visible(widget, page)
    if not IsWidgetValid(widget) then return false end
    local ok, shown=pcall(function()
        -- IsInViewport 仅属于 UUserWidget；读取普通 Button 上的同名属性也会产生 LuaException。
        if page and widget.IsInViewport and not widget:IsInViewport() then return false end
        local v=widget:GetVisibility()
        return v ~= ESlateVisibility.Collapsed and v ~= ESlateVisibility.Hidden
    end)
    return ok and shown
end

function TutorialMissionTracker.Allowed(area, entry)
    if not guideMode then return true end
    if area~=activeArea or (entry and entries[area]~=entry) then return false end
    -- 切场景时关闭的选宠页不一定走 Destruct，不能让失效引用永久拦住重新进入。
    if choice and not visible(choice.widget, true) then choice=nil end
    if choice then return false end
    if entry then
        local pc=UGCGameSystem.GetLocalPlayerController()
        local row=pc and pc.WarehouseData and pc.WarehouseData[1]
        if not row or not row.PetActor then
            -- 选宠页仅在 Construct 绑定已到账的宠物，避免抢开一个无法退出、也无法点击的空列表。
            require("Script.Common.UI.TipsPopupHelper").Show(pc,"宠物数据同步中，请稍后再点一次。",2,nil,1200)
            return false
        end
    end
    return true
end

function TutorialMissionTracker.Forced()
    return guideMode
end

function TutorialMissionTracker.Choice(area, widget)
    choice={area=area, widget=widget}
    if guideMode and widget.Button_836 then widget.Button_836:SetIsEnabled(false) end
end

-- 自动预览不能解锁确认。只接受当前高亮的第一格，打工列表按实际仓库下标发送。
function TutorialMissionTracker.Pick(widget, index, slot)
    if not guideMode then return true end
    if not choice or choice.widget~=widget or choice.area~=activeArea or choice.pet or slot~=1 then return false end
    local pc=UGCGameSystem.GetLocalPlayerController()
    local row=pc and pc.WarehouseData and pc.WarehouseData[index]
    if not row or not row.PetActor then return false end
    UnrealNetwork.CallUnrealRPC(pc,pc,"KHDRPC_Call","ServerRPC_TutorialPick",activeArea,index)
    choice.pet=row.PetActor
    widget.Button_836:SetIsEnabled(true)
    return true
end

function TutorialMissionTracker.Selected(widget)
    if guideMode and choice and choice.widget==widget and choice.area==activeArea then return choice.pet end
end

function TutorialMissionTracker.CloseChoice(widget)
    if choice and choice.widget == widget then choice=nil end
end

function TutorialMissionTracker.Target(area)
    if choice and visible(choice.widget, true) then
        if choice.area~=area then return nil end
        local w=choice.widget
        local selecting=not choice.pet
        local button=w.Button_836
        if selecting then button=w.Button_1 end
        if visible(button) then return button,selecting end
        return nil
    end
    local w=entries[area]
    if visible(w, true) and visible(w.Button_73) then
        if area=="Play" and w.AreaRideType and w.AreaRideType~="FerrisWheel" then return nil end
        return w.Button_73
    end
    return nil
end


return TutorialMissionTracker
