---@class NewPlayerTutorialPanelMCP_C:UUserWidget
---@field background UImage
---@field Image_55 UImage
---@field NextButton UButton
---@field SkipButton UButton
---@field text UTextBlock
---@field TutorialProgress UProgressBar
---@field TutorialStep UTextBlock
---@field TutorialTitle UTextBlock
--Edit Below--

local NewPlayerTutorialPanelMCP = { -- 新手引导面板脚本实例
    bInitDoOnce = false, -- 是否已经完成事件绑定
    CurrentStep = 1, -- 当前引导步骤
    TotalSteps = 8, -- 引导总步骤数
    NextCallback = nil, -- 继续按钮业务回调
    SkipCallback = nil, -- 跳过按钮业务回调
    CanProceedCallback = nil, -- 强引导推进校验回调：返回 false 时点继续只提示、不推进
}
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）

local function IsClientWidget(widget, functionName)
    local funcName = tostring(functionName or "IsClientWidget") -- 当前函数名
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if not widget then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: widget为空")
        return false
    end
    local ownerOk, owner = pcall(function() -- 获取所属控制器的结果及错误信息
        return widget:GetOwningPlayer()
    end)
    --[[ output log disabled ]]
    if not ownerOk or not owner then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: OwningPlayer不可用")
        return false
    end
    local authorityOk, hasAuthority = pcall(function() -- 读取控制器权限的结果及错误信息
        return owner:HasAuthority()
    end)
    --[[ output log disabled ]]
    if not authorityOk then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: HasAuthority调用失败")
        return false
    end
    if hasAuthority then
        --[[ output log disabled ]]
        return false
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    return true
end

--- 初始化继续和跳过按钮事件。
--- @return boolean initialized 是否完成初始化
function NewPlayerTutorialPanelMCP:LuaInit()
    local funcName = "LuaInit" -- 当前函数名
    --[[ output log disabled ]]
    if self.bInitDoOnce then
        --[[ output log disabled ]]
        return true
    end
    local bindOk, bindError = pcall(function() -- 按钮绑定保护结果及错误信息
        if self.NextButton and self.NextButton.OnClicked then
            self.NextButton.OnClicked:Add(self.NextButton_OnClicked, self)
            --[[ output log disabled ]]
        else
            ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: NextButton不可用")
        end
        if self.SkipButton and self.SkipButton.OnClicked then
            self.SkipButton.OnClicked:Add(self.SkipButton_OnClicked, self)
            --[[ output log disabled ]]
        else
            ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: SkipButton不可用")
        end
    end)
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】数据: bindOk=" .. tostring(bindOk) .. ", error=" .. tostring(bindError))
    if not bindOk then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 按钮事件绑定失败")
        return false
    end
    self.bInitDoOnce = true
    --[[ output log disabled ]]
    return true
end

--- 控件构造时初始化面板并默认隐藏。
--- @return boolean constructed 是否完成构造
function NewPlayerTutorialPanelMCP:Construct()
    local funcName = "Construct" -- 当前函数名
    --[[ output log disabled ]]
    if not IsClientWidget(self, funcName) then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 端侧校验未通过，未构造面板")
        return false
    end
    local initOk, initError = pcall(function() -- 面板初始化保护结果及错误信息
        self:LuaInit()

        self:SetVisibility(ESlateVisibility.Collapsed)
    end)
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】数据: initOk=" .. tostring(initOk) .. ", error=" .. tostring(initError))
    if not initOk then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 面板构造失败")
        return false
    end
    --[[ output log disabled ]]
    return true
end

--- 设置继续和跳过按钮的业务回调。
--- @param nextCallback function|nil 继续按钮回调
--- @param skipCallback function|nil 跳过按钮回调
--- @param canProceedCallback function|nil 强引导推进校验回调，返回 false 表示当前步骤未完成
--- @return boolean bound 是否完成设置
function NewPlayerTutorialPanelMCP:SetCallbacks(nextCallback, skipCallback, canProceedCallback)
    local funcName = "SetCallbacks" -- 当前函数名
    --[[ output log disabled ]]
    if not IsClientWidget(self, funcName) then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 端侧校验未通过，未设置回调")
        return false
    end
    self.NextCallback = nextCallback -- 保存继续按钮回调
    self.SkipCallback = skipCallback -- 保存跳过按钮回调
    self.CanProceedCallback = canProceedCallback -- 保存强引导推进校验回调
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return true
end

--- 更新面板标题、步骤、说明和进度条。
--- @param title string 面板标题
--- @param stepText string 当前步骤文本
--- @param description string 任务说明
--- @param currentStep number 当前步骤序号
--- @param totalSteps number 总步骤数
--- @return boolean updated 是否完成更新
local Tracker = require("Script.Common.Utils.TutorialMissionTracker")
local Scene = require("Script.Common.Utils.TutorialSceneGuide")
local function part(self, name)
    local w = self[name]
    if not w and self.GetWidgetFromName then w=self:GetWidgetFromName(name) end
    if not w and self.WidgetTree and self.WidgetTree.FindWidget then w=self.WidgetTree:FindWidget(name) end
    assert(w, name)
    return w
end

local function show(self, name, on, clickable)
    local w = part(self, name)
    w:SetVisibility(on and (clickable and ESlateVisibility.Visible or ESlateVisibility.HitTestInvisible) or ESlateVisibility.Collapsed)
    return w
end

local function rect(w, x, y, width, height)
    w.Slot:SetPosition({X=x, Y=y})
    w.Slot:SetSize({X=width, Y=height})
end

local function shade(self, x, y, r, b)
    local regions = x and {{0,0,1920,y},{0,b,1920,1080-b},{0,y,x,b-y},{r,y,1920-r,b-y}} or {}
    for i=1,4 do
        local a = regions[i]
        local w = show(self, "GuideShade"..(i-1), a ~= nil)
        if a then rect(w,a[1],a[2],a[3],a[4]) end
    end
end

local function cue(self,x,y)
    local paw = show(self,"GuidePaw",x ~= nil)
    local ring = show(self,"GuideRing",x ~= nil)
    if not x then
        UIMotionKit.StopAll(self)
        self.PawRunning = nil
        return
    end
    paw.Slot:SetPosition({X=x-112,Y=y-99})
    ring.Slot:SetPosition({X=x-96,Y=y-56})
    if self.PawRunning then return end
    ring:SetRenderOpacity(0)
    paw:SetRenderTransformPivot({X=.5,Y=.70})
    local keys={{0,-15,1,1,-8},{.30,-24,1,1,-10},{.45,0,1.12,.83,0},
        {.60,0,1.03,.97,0},{.728,-21,.96,1.06,-6},{.85,-15,1,1,-8},{1.4,-15,1,1,-8}}
    self.PawRunning = UIMotionKit.GuideLoop(self,1.4,function(t)
        local sec=t*1.4
        for i=2,#keys do
            local a,b=keys[i-1],keys[i]
            if sec<=b[1] then
                local f=(sec-a[1])/(b[1]-a[1])
                f=f*f*(3-2*f)
                local function lerp(j) return a[j]+(b[j]-a[j])*f end
                paw:SetRenderTranslation({X=0,Y=lerp(2)})
                paw:SetRenderScale({X=lerp(3),Y=lerp(4)})
                paw:SetRenderAngle(lerp(5))
                break
            end
        end
        local p=math.max(0,math.min(1,(sec-.45)/.4))
        local size=.25+.87*p
        ring:SetRenderScale({X=size,Y=size})
        ring:SetRenderOpacity(p>0 and math.min(1,p*16,(1-p)*1.6) or 0)
    end)
end

-- 转到教程的 1920×1080 画布，避免不同 ScaleBox 下直接套用 Slot 坐标。
local function bounds(self,button)
    local m=UGCWidgetManagerSystem
    local canvas=part(self,"CanvasPanel_0"):GetCachedGeometry()
    local g=button:GetCachedGeometry()
    local pos=m.GetAbsolutePosition(g)
    local size=m.GetAbsoluteSize(g)
    if size.X<2 or size.Y<2 then return end
    local a=m.AbsoluteToLocal(canvas,pos)
    local b=m.AbsoluteToLocal(canvas,{X=pos.X+size.X,Y=pos.Y+size.Y})
    if b.X<=0 or b.Y<=0 or a.X>=1920 or a.Y>=1080 then return end
    return math.max(0,a.X-6),math.max(0,a.Y-6),math.min(1920,b.X+6),math.min(1080,b.Y+6)
end

local function refresh(self)
    local pc=self.GuideOwner
    local state=pc._NewPlayerTutorialState
    local area=state.guideArea
    local button,selecting=Tracker.Target(area)
    local step=self.CurrentStep
    local text=self.GuideMessage
    if selecting ~= nil then
        if area=="Work" then
            step=5
            if state.guideStep==4 then
                state.guideStep=5
                UnrealNetwork.CallUnrealRPC(pc,pc,"KHDRPC_Call","ServerRPC_TutorialWorkChoice")
            end
        end
        text=selecting and "选择一只宠物" or (area=="Work" and "点击【开始打工】" or "确认本次照料")
    elseif area=="Work" then
        step=4
        text="前往初级打工区，挑选打工宠物"
    end
    if pc.CurrentAreaStopButtonWidget and area~="Work" and area~="SurpriseBox" then
        button=nil
        text="照料中，完成后自动进入下一步"
    end
    local hint=step.." / 8    "..text
    if self.LastHint~=hint then
        part(self,"GuideHint"):SetText(hint)
        self.LastHint=hint
    end
    local arrow=not button and not pc.CurrentAreaStopButtonWidget and area or nil
    if self.ArrowArea~=arrow and (not arrow or not self.ArrowRetry or self.ArrowRetry<=0) then
        Scene.Hide(pc)
        self.ArrowArea=nil
        if arrow and Scene.ShowStep(pc,arrow) then
            self.ArrowArea=arrow
        else
            self.ArrowRetry=arrow and 16 or nil
        end
    elseif self.ArrowRetry then
        self.ArrowRetry=self.ArrowRetry-1
    end
    local ok,x,y,r,b=false,nil,nil,nil,nil
    if button then ok,x,y,r,b=pcall(bounds,self,button) end
    if ok and x and r>x and b>y then
        if self.LastX==x and self.LastY==y and self.LastR==r and self.LastB==b then return end
        self.LastX,self.LastY,self.LastR,self.LastB=x,y,r,b
        shade(self,x,y,r,b)
        cue(self,math.max(56,math.min(1860,r-math.min(49,(r-x)*.28))),math.max(110,math.min(1030,b-18)))
    elseif self.LastX then
        self.LastX=nil
        shade(self)
        cue(self)
    end
end

local function stop(self)
    if self.GuideTimer then UGCGameSystem.ClearTimer(self,self.GuideTimer) end
    self.GuideTimer=nil
    self.ArrowRetry=nil
    self.LastHint,self.LastX,self.ArrowArea,self.PawRunning=nil,nil,nil,nil
    UIMotionKit.StopAll(self)
    if self.GuideOwner then Scene.Hide(self.GuideOwner) end
end

function NewPlayerTutorialPanelMCP:UpdateStep(title, stepText, description, currentStep, totalSteps)
    stop(self)
    self.CurrentStep=currentStep
    self.TotalSteps=totalSteps
    self.GuideMessage=description
    local modal=not self.GuideCompact
    local go=modal and not self.GuidePending and not self.GuideSkipRetry
    local exit=(currentStep<7 or self.GuideSkipRetry) and not self.GuidePending
    shade(self)
    if modal then rect(show(self,"GuideShade0",true,true),0,0,1920,1080) end
    show(self,"GuideCard",modal)
    show(self,"GuideTitle",modal):SetText(title)
    show(self,"GuideBody",modal):SetText(description)
    show(self,"GuideNext",go)
    show(self,"GuideGo",go):SetText(currentStep==1 and "出发" or "继续")
    show(self,"NextButton",go,true)
    show(self,"SkipButton",exit,true)
    show(self,"GuideExit",exit):SetText(self.GuideSkipRetry and "重试跳过" or "跳过引导 »")
    show(self,"GuideSkip",exit)
    show(self,"GuideTask",not modal)
    show(self,"GuideHint",not modal):SetText(currentStep.." / 8    "..description)
    cue(self,go and 1094 or (exit and modal and 1812 or nil),go and 718 or 115)
    return true
end

function NewPlayerTutorialPanelMCP:ShowTutorial()
    self:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
    if self.GuideCompact then
        self.GuideTimer=UGCGameSystem.SetTimer(self,function()
            if self.GuideTimer then refresh(self) end
        end,.12,true)
    end
    return true
end

function NewPlayerTutorialPanelMCP:HideTutorial()
    stop(self)
    self:SetVisibility(ESlateVisibility.Collapsed)
    return true
end


function NewPlayerTutorialPanelMCP:NextButton_OnClicked()
    local funcName = "NextButton_OnClicked" -- 当前函数名
    --[[ output log disabled ]]
    if not IsClientWidget(self, funcName) then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 端侧校验未通过，未处理按钮")
        return false
    end

    -- 1) 强引导校验：未完成当前步骤时不允许推进
    local allowProceed = true -- 是否允许推进
    if self.CanProceedCallback then
        local checkOk, checkResult = pcall(function() -- 推进校验保护结果及返回值
            return self.CanProceedCallback(self)
        end)
        if not checkOk then
            ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 推进校验异常, error=" .. tostring(checkResult))
            allowProceed = false
        elseif checkResult == false then
            allowProceed = false
        end
    end
    if not allowProceed then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】分支: 当前步骤未完成，保留引导面板")
        return true
    end

    -- 2) 隐藏旧面板并执行推进
    local hideOk = self:HideTutorial() -- 当前提示隐藏结果
    local callback = self.NextCallback -- 继续按钮回调
    if callback then
        local callbackOk, callbackError = pcall(function() -- 继续回调保护结果及错误信息
            callback(self)
        end)
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】数据: callbackOk=" .. tostring(callbackOk) .. ", error=" .. tostring(callbackError))
    else
        --[[ output log disabled ]]
    end
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】=== [处理继续按钮]完毕：" .. (hideOk and "成功" or "失败") .. " ===")
    return hideOk
end

--- 处理跳过按钮点击并调用业务回调。
--- @return boolean handled 是否完成处理
function NewPlayerTutorialPanelMCP:SkipButton_OnClicked()
    local funcName = "SkipButton_OnClicked" -- 当前函数名
    --[[ output log disabled ]]
    if not IsClientWidget(self, funcName) then
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 端侧校验未通过，未处理按钮")
        return false
    end
    local hideOk = self:HideTutorial() -- 跳过后面板隐藏结果
    local callback = self.SkipCallback -- 跳过按钮回调
    if callback then
        local callbackOk, callbackError = pcall(function() -- 跳过回调保护结果及错误信息
            callback(self)
        end)
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】数据: callbackOk=" .. tostring(callbackOk) .. ", error=" .. tostring(callbackError))
    else
        ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】错误: 未配置跳过回调")
    end
    ugcprint("【NewPlayerTutorialPanelMCP+" .. funcName .. "】=== [处理跳过按钮]完毕：" .. (hideOk and "成功" or "失败") .. " ===")
    return hideOk
end

--- 动效初始化：面板入场缓动 + 交互反馈绑定。
--- 仅做展示层反馈：BindButton 内部用事件追加（Add）而非覆盖，不影响既有点击逻辑；
--- 面板入场只改渲染属性（缩放/透明度），不触碰任何业务数据。
function NewPlayerTutorialPanelMCP:Destruct()
    stop(self)
    self.GuideOwner=nil
UIMotionKit.Release(self)
end

return NewPlayerTutorialPanelMCP
