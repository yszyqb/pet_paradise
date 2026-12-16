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
    self:BindGuidePressEffects()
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

local function hitRect(widget,x,y,width,height)
    -- 统一到 1920×1080 画布左上坐标，确保旧透明点击层和可见标签重合。
    widget.Slot:SetAnchors({Minimum={X=0,Y=0},Maximum={X=0,Y=0}})
    widget.Slot:SetAlignment({X=0,Y=0})
    rect(widget,x,y,width,height)
end

-- 视觉只复用教程原生青金皮肤；可见装饰始终不参与命中。
local INK = {
    heading={R=.15,G=.042,B=.018,A=1}, body={R=.18,G=.085,B=.042,A=1},
    kicker={R=.33,G=.17,B=.06,A=1}, gold={R=1,G=.78,B=.36,A=1},
    light={R=.97,G=.98,B=.95,A=1}, secondary={R=.93,G=.97,B=.96,A=1},
}
local function textStyle(self, name, tone, size)
    local w=part(self,name)
    self.GuideTextStyles=self.GuideTextStyles or {}
    local key=tone..size
    if self.GuideTextStyles[name]~=key then
        w:SetColorAndOpacity({SpecifiedColor=INK[tone],ColorUseRule=0})
        local font=w.Font
        if font and w.SetFont then
            font.Size=size
            w:SetFont(font)
        end
        self.GuideTextStyles[name]=key
    end
    return w
end

local function skipSkin(self)
    if self.GuideSkipSkinReady then return end
    self.GuideSkipSkinReady=true
    local atlasPath="Asset/UI/TutorialGuide/T_GuideSkip.T_GuideSkip"
    if UGCObjectUtility and UGCObjectUtility.LoadObject then
        local ok,texture=pcall(function()
            local full=UGCGameSystem.GetUGCResourcesFullPath(atlasPath)
            if full then return UGCObjectUtility.LoadObject(full) end
        end)
        if ok and texture then part(self,"GuideSkip"):SetBrushFromTexture(texture,false) end
    end
end

local function pressLayer(self, which, down)
    if which=="main" then
        local face,label=part(self,"GuideNext"),part(self,"GuideGo")
        if face:GetVisibility()==ESlateVisibility.Collapsed then return end
        local scale=down and .975 or 1
        face:SetRenderScale({X=scale,Y=scale})
        label:SetRenderScale({X=scale,Y=scale})
        face:SetRenderOpacity(down and .88 or 1)
    else
        local face=part(self,"GuideSkip")
        if face:GetVisibility()==ESlateVisibility.Collapsed then return end
        local label=part(self,self.GuideSecondaryLabel or "GuideHint")
        local scale=down and .98 or 1
        face:SetRenderScale({X=scale,Y=scale})
        label:SetRenderScale({X=scale,Y=scale})
        face:SetRenderOpacity(down and 1 or .83)
    end
end

function NewPlayerTutorialPanelMCP:BindGuidePressEffects()
    local function bind(button, which)
        if not button then return end
        if button.OnPressed and button.OnPressed.Add then
            button.OnPressed:Add(function() pressLayer(self,which,true) end,self)
        end
        if button.OnReleased and button.OnReleased.Add then
            button.OnReleased:Add(function() pressLayer(self,which,false) end,self)
        end
        if button.OnUnhovered and button.OnUnhovered.Add then
            button.OnUnhovered:Add(function() pressLayer(self,which,false) end,self)
        end
    end
    bind(self.NextButton,"main")
    bind(self.SkipButton,"secondary")
end

local function skipButton(self, x,y,width,height, labelName,labelText,compact)
    skipSkin(self)
    local face=show(self,"GuideSkip",true)
    rect(face,x,y,width,height)
    face:SetRenderTransformPivot({X=.5,Y=.5})
    local label=show(self,labelName,true)
    textStyle(self,labelName,"secondary",compact and 24 or 27)
    rect(label,x,y,width,height)
    label:SetText(labelText)
    label:SetRenderTransformPivot({X=.5,Y=.5})
    self.GuideSecondaryLabel=labelName
    local button=show(self,"SkipButton",true,true)
    if compact then
        hitRect(button,x-7,y-14,width+14,height+28)
    else
        hitRect(button,x,y,width,height)
    end
    face.Slot:SetZOrder(18)
    label.Slot:SetZOrder(19)
    button.Slot:SetZOrder(20)
    pressLayer(self,"secondary",false)
end

local function nextAction(self, visible,message,confirm)
    local background=show(self,"GuideNext",visible)
    local label=show(self,"GuideGo",visible)
    local button=show(self,"NextButton",visible,true)
    label.Slot:SetZOrder(12)
    if not visible then
        label:SetRenderScale({X=1,Y=1})
        return
    end
    textStyle(self,"GuideGo","heading",confirm and 31 or 33)
    label:SetText(message)
    background:SetRenderTransformPivot({X=.5,Y=.5})
    label:SetRenderTransformPivot({X=.5,Y=.5})
    if confirm then
        rect(background,986,606,284,106)
        rect(label,1000,617,256,82)
        hitRect(button,1000,617,256,82)
    else
        rect(background,793,586,334,125)
        rect(label,813,602,294,94)
        hitRect(button,813,602,294,94)
    end
    pressLayer(self,"main",false)
end

local function modalCopy(self, headline, body, eyebrow)
    local step=show(self,"GuideExit",true)
    step:SetText(eyebrow)
    textStyle(self,"GuideExit","kicker",24)
    rect(step,704,396,512,34)
    local title=show(self,"GuideTitle",true)
    title:SetText(headline)
    textStyle(self,"GuideTitle","heading",43)
    rect(title,536,428,848,72)
    local main=show(self,"GuideBody",true)
    main:SetText(body)
    textStyle(self,"GuideBody","body",29)
    rect(main,554,500,812,78)
end

local function shade(self, x, y, r, b)
    local regions = x and {{0,0,1920,y},{0,b,1920,1080-b},{0,y,x,b-y},{r,y,1920-r,b-y}} or {}
    for i=1,4 do
        local a = regions[i]
        local w = show(self, "GuideShade"..(i-1), a ~= nil,true)
        if a then rect(w,a[1],a[2],a[3],a[4]) end
    end
end

local function cue(self,x,y,diameter)
    local paw = show(self,"GuidePaw",x ~= nil and not diameter)
    local ring = show(self,"GuideRing",x ~= nil)
    if not x then
        UIMotionKit.StopAll(self)
        self.PawRunning = nil
        return
    end
    if self.RingOnly~=diameter then
        UIMotionKit.StopAll(self)
        self.PawRunning=nil
        self.RingOnly=diameter
    end
    if diameter then
        rect(ring,x-diameter/2,y-diameter/2,diameter,diameter)
        if self.PawRunning then return end
        ring:SetRenderTransformPivot({X=.5,Y=.5})
        ring:SetRenderOpacity(1)
        self.PawRunning=UIMotionKit.GuideLoop(self,1.1,function(t)
            local pulse=.5-.5*math.cos(t*math.pi*2)
            local scale=.90+.16*pulse
            ring:SetRenderScale({X=scale,Y=scale})
            ring:SetRenderOpacity(1-.45*pulse)
        end)
        return
    end
    ring.Slot:SetSize({X=192,Y=112})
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
    return math.max(0,a.X),math.max(0,a.Y),math.min(1920,b.X),math.min(1080,b.Y)
end

-- 避开当前操作目标，其他时候居中。
local function banner(self,y)
    if self.BannerY==y then return end
    self.BannerY=y
    part(self,"GuideTask").Slot:SetPosition({X=600,Y=y})
    local count=textStyle(self,"GuideExit","gold",24)
    rect(count,620,y,120,82)
    textStyle(self,"GuideHint","light",26)
    rect(part(self,"GuideHint"),744,y,432,82)
    if self.GuideCanSkip and not self.GuidePending then
        skipButton(self,1192,y+20,114,42,"GuideGo","跳过",true)
    end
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
            step=selecting and 4 or 5
        end
        text=selecting and "选择一只宠物" or (area=="Work" and "点击【开始打工】" or "确认本次照料")
    elseif area=="Work" then
        step=4
        text="前往初级打工区，挑选打工宠物"
    end
    if pc.CurrentAreaStopButtonWidget and area~="Work" and area~="SurpriseBox" then
        button=pc.CurrentAreaStopButtonWidget.Button_73
        text="点击【停止】，结束本次游玩"
    end
    local hint=step.." / 8    "..text
    if self.LastHint~=hint then
        part(self,"GuideExit"):SetText(step.." / 8")
        part(self,"GuideHint"):SetText(text)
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
    local target=ok and x and r>x and b>y
    local overlap=target and x<1350 and r>570 and y<646 and b>455
    banner(self,overlap and (y>250 and 144 or 840) or (area=="SurpriseBox" and 320 or 499))
    if target then
        if self.LastSelecting==selecting and self.LastX==x and self.LastY==y and self.LastR==r and self.LastB==b then return end
        self.LastX,self.LastY,self.LastR,self.LastB=x,y,r,b
        self.LastSelecting=selecting
        shade(self,x,y,r,b)
        if selecting then
            cue(self,(x+r)/2,(y+b)/2,math.max(r-x,b-y)*1.16)
            return
        end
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
    self.GuideConfirmOpen=false
    self.GuideFrame={title,stepText,description,currentStep,totalSteps}
    self.CurrentStep=currentStep
    self.TotalSteps=totalSteps
    self.GuideMessage=description
    local modal=not self.GuideCompact
    local go=modal and not self.GuidePending and not self.GuideSkipRetry
    local skip=self.GuideCanSkip and not self.GuidePending
    shade(self)
    if modal then rect(show(self,"GuideShade0",true,true),0,0,1920,1080) end
    show(self,"GuideCard",modal)
    show(self,"GuideTitle",false)
    show(self,"GuideBody",false)
    nextAction(self,go,currentStep==1 and "出发" or "继续",false)
    show(self,"SkipButton",false)
    show(self,"GuideSkip",false)
    show(self,"GuideExit",not modal):SetText(currentStep.." / 8")
    show(self,"GuideTask",not modal)
    show(self,"GuideHint",not modal):SetText(description)
    self.BannerY=nil
    if modal then modalCopy(self,title,description,"宠物乐园 · 新手指南") end
    if modal and skip then
        skipButton(self,self.GuideSkipRetry and 846 or 1170,621,self.GuideSkipRetry and 228 or 192,68,"GuideHint",
            self.GuideSkipRetry and "重试跳过" or "跳过教程",false)
    end
    cue(self,go and 1084 or nil,688)
    return true
end

function NewPlayerTutorialPanelMCP:ShowTutorial()
    self:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
    if self.GuideCompact then
        refresh(self)
        self.GuideTimer=UGCGameSystem.SetTimer(self,function()
            if self.GuideTimer then refresh(self) end
        end,.12,true)
    end
    return true
end

function NewPlayerTutorialPanelMCP:HideTutorial()
    self.GuideConfirmOpen=false
    stop(self)
    self:SetVisibility(ESlateVisibility.Collapsed)
    return true
end


function NewPlayerTutorialPanelMCP:NextButton_OnClicked()
    if self.GuideConfirmOpen then
        if self.GuidePending or not self.GuideCanSkip
            or not IsClientWidget(self,"ConfirmSkip")
            or self:GetVisibility()==ESlateVisibility.Collapsed then return false end
        self.GuideConfirmOpen=false
        local ok, sent=pcall(self.SkipCallback,self,true)
        if not ok or not sent then
            local frame=self.GuideFrame
            self:UpdateStep(frame[1],frame[2],frame[3],frame[4],frame[5])
            self:ShowTutorial()
            if self.GuideOwner then
                require("Script.Common.UI.TipsPopupHelper").Show(self.GuideOwner,"跳过请求未发送，请稍后重试。",2,nil,1200)
            end
            return false
        end
        return true
    end
    if self.GuideCompact or self.GuidePending or self.GuideSkipRetry then return false end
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

-- 同一面板切换确认模式；不跑打开动画、不重新创建选宠界面。
function NewPlayerTutorialPanelMCP:SkipButton_OnClicked()
    if not IsClientWidget(self,"SkipButton_OnClicked") or self.GuidePending
        or not self.GuideCanSkip or not self.GuideFrame
        or self:GetVisibility()==ESlateVisibility.Collapsed then return false end
    if self.GuideConfirmOpen then
        local frame=self.GuideFrame
        self:UpdateStep(frame[1],frame[2],frame[3],frame[4],frame[5])
        return self:ShowTutorial()
    end
    self.GuideConfirmOpen=true
    stop(self)
    shade(self)
    rect(show(self,"GuideShade0",true,true),0,0,1920,1080)
    show(self,"GuideTask",false)
    show(self,"GuideExit",false)
    show(self,"GuideCard",true)
    modalCopy(self,"跳过新手教程？","确认后将结束当前引导，新手奖励仍按原规则发放。","宠物乐园 · 退出确认")
    nextAction(self,true,"确认跳过",true)
    skipButton(self,678,618,232,80,"GuideHint","取消",false)
    cue(self)
    return true
end

function NewPlayerTutorialPanelMCP:Destruct()
    stop(self)
    self.GuideOwner=nil
UIMotionKit.Release(self)
end

return NewPlayerTutorialPanelMCP
