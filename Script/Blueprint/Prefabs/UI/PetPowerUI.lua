---@class PetPowerUI_C:ObjectPositionWidget
---@field title UUTRichTextBlock
--Edit Below--
local PetPowerUI = { TargetPawn = nil }
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具
local PowerCharmManager = require("Script.Common.Utils.PowerCharmManager")
local UGCEventSystem = require("Script.Common.Utils.UGCEventSystem")

--- 助力 3DUI 最大显示距离（厘米）
local UI_MAX_SHOW_DISTANCE = 1000

--- 写入 ObjectPositionWidget 显示距离参数
--- @param self PetPowerUI_C
local function ApplyShowDistanceParams(self)
    ugcprint("【PetPowerUI+ApplyShowDistanceParams】=== 开始[设置显示距离] ===")
    local ok, err = pcall(function()
        if self.ParamInfo then
            self.ParamInfo.MaxShowDistance = UI_MAX_SHOW_DISTANCE
            self.ParamInfo.BBeOcclusionHide = false
            self.ParamInfo.BOutScreenHide = false
            ugcprint("【PetPowerUI+ApplyShowDistanceParams】分支: MaxShowDistance="
                .. tostring(self.ParamInfo.MaxShowDistance))
        else
            ugcprint("【PetPowerUI+ApplyShowDistanceParams】分支: ParamInfo 为空")
        end
        self.DistanceThreshold = UI_MAX_SHOW_DISTANCE
    end)
    if not ok then
        ugcprint("【PetPowerUI+ApplyShowDistanceParams】错误: " .. tostring(err))
        return false
    end
    ugcprint("【PetPowerUI+ApplyShowDistanceParams】=== [设置显示距离]完毕：成功 ===")
    return true
end

--- 强制隐藏助力 UI
--- @param self PetPowerUI_C
--- @param reason string
local function ForceHide(self, reason)
    pcall(function()
        self:SetVisibility(ESlateVisibility.Collapsed)
        if self.title then
            self.title:SetText("")
        end
    end)
    ugcprint("【PetPowerUI+ForceHide】分支: 隐藏 reason=" .. tostring(reason))
end

--- 是否满足业务显示条件：打工中 + 范围内 + 非主人 + 未助力 + 可助力
--- @param petActor any 宠物 Actor
--- @param bPrintLog boolean 是否输出本次判定分支日志
--- @return boolean 是否可显示
local function CheckCanShow(petActor, bPrintLog)
    bPrintLog = bPrintLog == true
    if not petActor then
        if bPrintLog then
            ugcprint("【PetPowerUI+CheckCanShow】分支: petActor 为空 → false")
        end
        return false
    end
    if not petActor.IsWorking then
        if bPrintLog then
            ugcprint("【PetPowerUI+CheckCanShow】分支: 未打工 → false")
        end
        return false
    end
    if not petActor._bLocalPlayerInUIRange then
        if bPrintLog then
            ugcprint("【PetPowerUI+CheckCanShow】分支: 不在 UITrigger 范围 → false")
        end
        return false
    end
    local localPC = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器
    if not localPC then
        if bPrintLog then
            ugcprint("【PetPowerUI+CheckCanShow】分支: 无本地PC → false")
        end
        return false
    end
    local ownerPawn = UGCActorComponentUtility.GetOwner(petActor) -- 宠物主人 Pawn
    if ownerPawn then
        local ownerPC = UGCGameSystem.GetPlayerControllerByPlayerPawn(ownerPawn) -- 宠物主人控制器
        if ownerPC and ownerPC == localPC then
            if bPrintLog then
                ugcprint("【PetPowerUI+CheckCanShow】分支: 本地是主人 → false")
            end
            return false
        end
    end
    if PowerCharmManager.HasBoosted(petActor, localPC) then
        if bPrintLog then
            ugcprint("【PetPowerUI+CheckCanShow】分支: 已助力 → false")
        end
        return false
    end
    if not PowerCharmManager.CanBoost(petActor, localPC) then
        if bPrintLog then
            ugcprint("【PetPowerUI+CheckCanShow】分支: CanBoost=false → false")
        end
        return false
    end
    if bPrintLog then
        ugcprint("【PetPowerUI+CheckCanShow】分支: 全部条件满足 → true")
    end
    return true
end

--- 更新头顶显示文本（可助力/已助力）
--- @param widget PetPowerUI_C 助力 Widget
--- @return nil
local function UpdateDisplayText(widget)
    if not widget or not widget.title then
        return
    end
    local petActor = widget.TargetPawn or widget:GetTargetActor() -- 当前宠物 Actor
    local localPC = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器
    if not petActor or not localPC then
        return
    end
    local displayText = "" -- 当前应显示的助力文本
    if PowerCharmManager.HasBoosted(petActor, localPC) then
        displayText = "已助力"
    elseif PowerCharmManager.CanBoost(petActor, localPC) then
        displayText = "可助力"
    end
    if widget._LastPowerDisplayText ~= displayText then
        widget.title:SetText(displayText)
        widget._LastPowerDisplayText = displayText
        ugcprint("【PetPowerUI+UpdateDisplayText】分支: 实时文本已更新=" .. tostring(displayText))
    end
end

--- 按业务条件刷新显隐
--- @param self PetPowerUI_C
--- @param reason string
local function RefreshVisibility(self, reason)
    ugcprint("【PetPowerUI+RefreshVisibility】=== 开始[刷新显隐] reason=" .. tostring(reason) .. " ===")
    local petActor = self.TargetPawn
    if not petActor then
        ForceHide(self, "no_target")
        return
    end
    if CheckCanShow(petActor) then
        self:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
        UpdateDisplayText(self)
        ugcprint("【PetPowerUI+RefreshVisibility】分支: 显示助力UI")
    else
        ForceHide(self, "check_failed")
    end
    ugcprint("【PetPowerUI+RefreshVisibility】=== [刷新显隐]完毕 ===")
end

function PetPowerUI:Construct()
    ugcprint("【PetPowerUI+Construct】=== 开始[助力3DUI Construct] ===")
    ApplyShowDistanceParams(self)
    pcall(function()
        self:SetRenderTransformPivot({ X = 0.5, Y = 0.5 })
        if self.title then
            self.title.Justification = 1 -- Center
        end
    end)
    ForceHide(self, "construct_default")
    ugcprint("【PetPowerUI+Construct】=== [助力3DUI Construct]完毕 ===")
end

function PetPowerUI:Event_InitParamEnd()
    ugcprint("【PetPowerUI+Event_InitParamEnd】=== 开始[初始化助力3DUI] ===")
    local ok, err = pcall(function()
        ApplyShowDistanceParams(self)
        local Pawn = self:GetTargetActor()
        ugcprint("【PetPowerUI+Event_InitParamEnd】数据: Pawn=" .. tostring(Pawn)
            .. ", IsWorking=" .. tostring(Pawn and Pawn.IsWorking)
            .. ", inRange=" .. tostring(Pawn and Pawn._bLocalPlayerInUIRange)
            .. ", pending=" .. tostring(Pawn and Pawn._bPendingShowPowerUI))

        -- 默认强制隐藏，避免靠近即显
        ForceHide(self, "init_default")

        if Pawn then
            self.TargetPawn = Pawn
            -- 禁止覆盖称号实例
            Pawn.PowerUIInstance = self

            -- 仅当已有“待显示”标记时再评估（由 ShowPetPowerUI / 打工事件写入）
            if Pawn._bPendingShowPowerUI then
                Pawn._bPendingShowPowerUI = nil
                RefreshVisibility(self, "pending_show")
            else
                ForceHide(self, "no_pending_show")
            end
        else
            ugcprint("【PetPowerUI+Event_InitParamEnd】分支: targetPawn 为空")
        end

        self._OnRefreshPowerUI = function(listenerObj, petActor)
            if petActor == self.TargetPawn then
                RefreshVisibility(self, "RefreshPetPowerUI")
            end
        end

        self._OnShowPowerUI = function(listenerObj, petActor)
            if petActor ~= self.TargetPawn then
                return
            end
            ugcprint("【PetPowerUI+ShowPetPowerUI】数据: IsWorking=" .. tostring(petActor.IsWorking)
                .. ", inRange=" .. tostring(petActor._bLocalPlayerInUIRange))
            -- 事件到达时标记待显示，再按完整业务条件判断
            petActor._bPendingShowPowerUI = true
            RefreshVisibility(self, "ShowPetPowerUI")
            petActor._bPendingShowPowerUI = nil
        end

        self._OnHidePowerUI = function(listenerObj, petActor)
            if petActor == self.TargetPawn then
                ForceHide(self, "HidePetPowerUI")
            end
        end

        UGCEventSystem:AddListener("RefreshPetPowerUI", self._OnRefreshPowerUI, self)
        UGCEventSystem:AddListener("ShowPetPowerUI", self._OnShowPowerUI, self)
        UGCEventSystem:AddListener("HidePetPowerUI", self._OnHidePowerUI, self)
        ugcprint("【PetPowerUI+Event_InitParamEnd】分支: 已注册业务显隐监听")
    end)
    if not ok then
        ugcprint("【PetPowerUI+Event_InitParamEnd】错误: " .. tostring(err))
    end
    ugcprint("【PetPowerUI+Event_InitParamEnd】=== [初始化助力3DUI]完毕 ===")
end

function PetPowerUI:Tick(MyGeometry, InDeltaTime)
    local logState = tostring(self.TargetPawn and self.TargetPawn.IsWorking) .. ":" .. tostring(self.TargetPawn and self.TargetPawn._bLocalPlayerInUIRange) .. ":" .. tostring(self._bLastTickCanShow) -- 当前助力 UI 业务状态
    local ugcprint = LimitedLog.CreateStatePrinter(self, "Tick", logState) -- 状态不变最多输出三条，状态变化后重新放行
    -- 每帧实时判定业务显隐；显示距离仍由 ParamInfo.MaxShowDistance 控制
    ugcprint("【PetPowerUI+Tick】=== 开始实时刷新助力显隐 ===")
    ugcprint("【PetPowerUI+Tick】数据: self=" .. tostring(self)
        .. ", TargetPawn=" .. tostring(self.TargetPawn)
        .. ", TargetHasAuthority=" .. tostring(self.TargetPawn and self.TargetPawn:HasAuthority())
        .. ", IsWorking=" .. tostring(self.TargetPawn and self.TargetPawn.IsWorking)
        .. ", inRange=" .. tostring(self.TargetPawn and self.TargetPawn._bLocalPlayerInUIRange))
    local ok, err = pcall(function()
        if not self.TargetPawn then
            local okGet, got = pcall(function()
                return self:GetTargetActor()
            end)
            if okGet then
                self.TargetPawn = got
                ugcprint("【PetPowerUI+Tick】分支: 已实时获取目标宠物=" .. tostring(got))
            else
                ugcprint("【PetPowerUI+Tick】错误: GetTargetActor失败=" .. tostring(got))
            end
        end
        local canShow = false -- 当前帧是否满足助力显示条件
        if self.TargetPawn then
            canShow = CheckCanShow(self.TargetPawn, false)
        else
            ugcprint("【PetPowerUI+Tick】分支: 目标宠物为空，判定为隐藏")
        end
        ugcprint("【PetPowerUI+Tick】数据: canShow=" .. tostring(canShow))
        -- 只在状态变化时切换可见性；实时判定仍会每帧执行
        if canShow ~= self._bLastTickCanShow then
            if canShow then
                self:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
                UpdateDisplayText(self)
                ugcprint("【PetPowerUI+Tick】分支: 实时判定满足条件，显示助力UI")
            else
                ForceHide(self, self.TargetPawn and "realtime_check_failed" or "realtime_no_target")
                ugcprint("【PetPowerUI+Tick】分支: 实时判定不满足条件，隐藏助力UI")
            end
            self._bLastTickCanShow = canShow
        elseif canShow then
            UpdateDisplayText(self)
            ugcprint("【PetPowerUI+Tick】分支: 显隐状态未变化，实时同步助力文本")
        else
            ugcprint("【PetPowerUI+Tick】分支: 隐藏状态未变化")
        end
    end)
    if not ok then
        ugcprint("【PetPowerUI+Tick】错误: " .. tostring(err))
        ugcprint("【PetPowerUI+Tick】=== 实时刷新助力显隐完毕：失败 ===")
    else
        ugcprint("【PetPowerUI+Tick】=== 实时刷新助力显隐完毕：成功 ===")
    end
end

function PetPowerUI:Destruct()
    UGCEventSystem:RemoveListener("RefreshPetPowerUI", self._OnRefreshPowerUI, self)
    UGCEventSystem:RemoveListener("ShowPetPowerUI", self._OnShowPowerUI, self)
    UGCEventSystem:RemoveListener("HidePetPowerUI", self._OnHidePowerUI, self)
    if self.TargetPawn and self.TargetPawn.PowerUIInstance == self then
        self.TargetPawn.PowerUIInstance = nil
    end
    self.TargetPawn = nil
    ugcprint("【PetPowerUI+Destruct】已清理监听器")
end

return PetPowerUI
