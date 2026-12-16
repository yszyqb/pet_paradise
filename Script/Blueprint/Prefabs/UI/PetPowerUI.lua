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
    --[[ output log disabled ]]
    local ok, err = pcall(function()
        if self.ParamInfo then
            self.ParamInfo.MaxShowDistance = UI_MAX_SHOW_DISTANCE
            self.ParamInfo.BBeOcclusionHide = false
            self.ParamInfo.BOutScreenHide = false
            --[[ output log disabled ]]

        else
            --[[ output log disabled ]]
        end
        self.DistanceThreshold = UI_MAX_SHOW_DISTANCE
    end)
    if not ok then
        ugcprint("【PetPowerUI+ApplyShowDistanceParams】错误: " .. tostring(err))
        return false
    end
    --[[ output log disabled ]]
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
            self._LastPowerDisplayText = nil -- 重进范围时相同文案仍要恢复
        end
    end)
    --[[ output log disabled ]]
end

--- 是否满足业务显示条件：打工中 + 范围内 + 非主人 + 未助力 + 可助力
--- @param petActor any 宠物 Actor
--- @param bPrintLog boolean 是否输出本次判定分支日志
--- @return boolean 是否可显示
local function CheckCanShow(petActor, bPrintLog)
    bPrintLog = bPrintLog == true
    if not petActor then
        if bPrintLog then
            --[[ output log disabled ]]
        end
        return false
    end
    if not petActor.IsWorking then
        if bPrintLog then
            --[[ output log disabled ]]
        end
        return false
    end
    if not petActor._bLocalPlayerInUIRange then
        if bPrintLog then
            --[[ output log disabled ]]
        end
        return false
    end
    local localPC = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器
    if not localPC then
        if bPrintLog then
            --[[ output log disabled ]]
        end
        return false
    end
    local ownerPawn = UGCActorComponentUtility.GetOwner(petActor) -- 宠物主人 Pawn
    if ownerPawn then
        local ownerPC = UGCGameSystem.GetPlayerControllerByPlayerPawn(ownerPawn) -- 宠物主人控制器
        if ownerPC and ownerPC == localPC then
            if bPrintLog then
                --[[ output log disabled ]]
            end
            return false
        end
    end
    if PowerCharmManager.HasBoosted(petActor, localPC) then
        if bPrintLog then
            --[[ output log disabled ]]
        end
        return false
    end
    if not PowerCharmManager.CanBoost(petActor, localPC) then
        if bPrintLog then
            --[[ output log disabled ]]
        end
        return false
    end
    if bPrintLog then
        --[[ output log disabled ]]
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
        local rich = ""
        if displayText ~= "" then
            rich = string.format('<font src="/Engine/EngineFonts/Roboto.Roboto" size="14" color="FFDF83" use_shadow="1" shadow_color="28313BFF" shadow_offset="1;1">%s</>', displayText)
        end
        widget.title:SetText(rich)
        widget._LastPowerDisplayText = displayText
        --[[ output log disabled ]]
    end
end

--- 按业务条件刷新显隐
--- @param self PetPowerUI_C
--- @param reason string
local function RefreshVisibility(self, reason)
    --[[ output log disabled ]]
    local petActor = self.TargetPawn
    if not petActor then
        ForceHide(self, "no_target")
        return
    end
    if CheckCanShow(petActor) then
        self:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
        UpdateDisplayText(self)
        --[[ output log disabled ]]
    else
        ForceHide(self, "check_failed")
    end
    --[[ output log disabled ]]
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
    --[[ output log disabled ]]
    local ok, err = pcall(function()
        ApplyShowDistanceParams(self)
        local Pawn = self:GetTargetActor()
        --[[ output log disabled ]]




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
            --[[ output log disabled ]]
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
            --[[ output log disabled ]]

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
        --[[ output log disabled ]]
    end)
    if not ok then
        ugcprint("【PetPowerUI+Event_InitParamEnd】错误: " .. tostring(err))
    end
    --[[ output log disabled ]]
end

function PetPowerUI:Tick(MyGeometry, InDeltaTime)
    local logState = tostring(self.TargetPawn and self.TargetPawn.IsWorking) .. ":" .. tostring(self.TargetPawn and self.TargetPawn._bLocalPlayerInUIRange) .. ":" .. tostring(self._bLastTickCanShow) -- 当前助力 UI 业务状态
    local ugcprint = LimitedLog.CreateStatePrinter(self, "Tick", logState) -- 状态不变最多输出三条，状态变化后重新放行
    -- 每帧实时判定业务显隐；显示距离仍由 ParamInfo.MaxShowDistance 控制
    --[[ output log disabled ]]
    --[[ output log disabled ]]




    local ok, err = pcall(function()
        if not self.TargetPawn then
            local okGet, got = pcall(function()
                return self:GetTargetActor()
            end)
            if okGet then
                self.TargetPawn = got
                --[[ output log disabled ]]
            else
                ugcprint("【PetPowerUI+Tick】错误: GetTargetActor失败=" .. tostring(got))
            end
        end
        local canShow = false -- 当前帧是否满足助力显示条件
        if self.TargetPawn then
            canShow = CheckCanShow(self.TargetPawn, false)
        else
            --[[ output log disabled ]]
        end
        --[[ output log disabled ]]
        -- 只在状态变化时切换可见性；实时判定仍会每帧执行
        if canShow ~= self._bLastTickCanShow then
            if canShow then
                self:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
                UpdateDisplayText(self)
                --[[ output log disabled ]]
            else
                ForceHide(self, self.TargetPawn and "realtime_check_failed" or "realtime_no_target")
                --[[ output log disabled ]]
            end
            self._bLastTickCanShow = canShow
        elseif canShow then
            UpdateDisplayText(self)
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
    end)
    if not ok then
        ugcprint("【PetPowerUI+Tick】错误: " .. tostring(err))
        ugcprint("【PetPowerUI+Tick】=== 实时刷新助力显隐完毕：失败 ===")
    else
        --[[ output log disabled ]]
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
    --[[ output log disabled ]]
end

return PetPowerUI
