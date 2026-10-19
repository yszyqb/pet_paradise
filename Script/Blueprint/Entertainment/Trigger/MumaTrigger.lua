---@class MumaTrigger_C:StaticMeshActor
---@field Box UBoxComponent
---@field Sphere UStaticMeshComponent
--Edit Below--
local MumaTrigger = {}

local MUMA_PLAY_UI_PATH = "Asset/UI/PlayUI/MumaPlay.MumaPlay_C"
local EQUIPMENT_COOLING_PATH = "Asset/UI/EquipmentCooling.EquipmentCooling_C"
local RidePetSelector = require("Script.Common.Ride.RidePetSelector")
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 限次日志：0.5秒轮询下避免刷屏

function MumaTrigger:ReceiveBeginPlay()
    MumaTrigger.SuperClass.ReceiveBeginPlay(self)

    self.PlayUI = nil
    self.CloseUI = nil
    self.CoolingUI = nil
    self._PlayerInArea = false
    self._PhaseMonitor = nil
	self.Box.OnComponentBeginOverlap:Add(self.Box_OnComponentBeginOverlap, self);
	self.Box.OnComponentEndOverlap:Add(self.Box_OnComponentEndOverlap, self);

    -- 运行时查找木马Actor
    if not self.MumaActor then
        local ClassPath = UGCMapInfoLib.GetRootLongPackagePath() .. "Asset/Blueprint/muma_Blueprint.muma_Blueprint_C"
        local MumaClass = UGCObjectUtility.LoadClass(ClassPath)
        if MumaClass then
            local Actors = UGCActorComponentUtility.GetAllActorsOfClass(self, MumaClass)
            if Actors and #Actors > 0 then
                self.MumaActor = Actors[1]
                --[[ output log disabled ]]
            end
        end
    end

    if not self.MumaActor then
        ugcprint("[MumaTrigger] 警告: 未找到木马Actor，请在蓝图设置MumaActor引用")
    end
end

-- [Editor Generated Lua] function define Begin:
function MumaTrigger:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;

	-- [Editor Generated Lua] BindingEvent Begin:
	-- self.Box.OnComponentBeginOverlap:Add(self.Box_OnComponentBeginOverlap, self);
	-- self.Box.OnComponentEndOverlap:Add(self.Box_OnComponentEndOverlap, self);
	-- [Editor Generated Lua] BindingEvent End;
end

--- 安全销毁单个Widget
local function safeDestroyWidget(widget)
    if widget then
        pcall(function()
            UGCWidgetManagerSystem.HideWidget(widget)
            UGCWidgetManagerSystem.DestroyWidget(widget)
        end)
    end
end

--- 销毁当前所有UI
function MumaTrigger:DestroyAllUI()
    if self.PlayUI then
        safeDestroyWidget(self.PlayUI)
        self.PlayUI = nil
    end
    if self.CloseUI then
        safeDestroyWidget(self.CloseUI)
        self.CloseUI = nil
    end
    if self.CoolingUI then
        safeDestroyWidget(self.CoolingUI)
        self.CoolingUI = nil
    end
    RidePetSelector.ClosePetChoiceUI()
    RidePetSelector.ClearSelection()
    --[[ output log disabled ]]
end

--- 显示PlayUI（木马运行中/可加入时）
function MumaTrigger:ShowPlayUI()
    local PC = UGCGameSystem.GetLocalPlayerController()
    if not PC then return end

    local FullPath = UGCGameSystem.GetUGCResourcesFullPath(MUMA_PLAY_UI_PATH)
    if not FullPath then return end

    local UIClass = UGCObjectUtility.LoadClass(FullPath)
    if not UIClass then return end

    self.PlayUI = UserWidget.NewWidgetObjectBP(PC, UIClass)
    if self.PlayUI then
        self.PlayUI:AddToViewport(1002)
        self.PlayUI.MumaActor = self.MumaActor
        self.PlayUI.TriggerOwner = self
        --[[ output log disabled ]]
    else
        ugcprint("[MumaTrigger] PlayUI创建失败")
    end
end

--- 显示宠物选择UI
function MumaTrigger:ShowPetChoice()
    if RidePetSelector.RequiresPetSelection("Carousel") then
        local PetWidget = RidePetSelector.OpenPetChoiceUI()
        if PetWidget then
            PetWidget.RideType = "Carousel"
            PetWidget.RideActor = self.MumaActor
            PetWidget.TriggerOwner = self
            --[[ output log disabled ]]
        end
    end
end

--- 显示冷却UI
function MumaTrigger:ShowCoolingUI()
    local PC = UGCGameSystem.GetLocalPlayerController()
    if not PC then return end

    local FullPath = UGCGameSystem.GetUGCResourcesFullPath(EQUIPMENT_COOLING_PATH)
    if not FullPath then return end

    local UIClass = UGCObjectUtility.LoadClass(FullPath)
    if not UIClass then return end

    self.CoolingUI = UserWidget.NewWidgetObjectBP(PC, UIClass)
    if self.CoolingUI then
        self.CoolingUI:AddToViewport(1000)
        self.CoolingUI.TriggerOwner = self
        --[[ output log disabled ]]
    end
end

--- 根据Phase刷新UI
function MumaTrigger:UpdateUIByPhase()
    if not self.MumaActor then
        --[[ output log disabled ]]
        return
    end
    local phase = self.MumaActor.Phase
    --[[ output log disabled ]]

    -- 玩家已进入设施（关闭UI已建立）时不再切换任何 UI：
    -- 与 TiaoloujiTrigger:UpdateUIByPhase 的 CloseUI 早退分支行为一致，
    -- 避免每 0.5 秒重复走分支、重复销毁重建面板。
    if self.CloseUI then
        LimitedLog.Print(self, "MumaPhaseMonitorCloseUI", "[MumaTrigger+UpdateUIByPhase] 分支: 玩家已进入设施，跳过UI切换, phase=" .. tostring(phase))
        return
    end

    if phase == "decelerating" then
        -- 减速中 → 冷却UI
        if not self.CoolingUI and not self.CloseUI then
            --[[ output log disabled ]]
            self:DestroyAllUI()
            self:ShowCoolingUI()
        end

    elseif phase == "accelerating" or phase == "maintaining" then
        -- 运行中 → 宠物选择（PetChoice会检测运行状态自动调用JoinRPC）
        -- 关键修复（2026-09-17）：原判断只有 not self.CloseUI，而 DestroyAllUI 内部会
        -- ClosePetChoiceUI()+ClearSelection() 并把面板销毁，导致 Phase 监控每 0.5 秒
        -- 「销毁→重建」一次选宠面板：界面反复闪烁（抽搐）、玩家点确认易落在已销毁控件上
        -- 而丢点击（像按钮失效）、_G._RideSelectedPet 被反复清空使开始按钮反复只弹面板。
        -- 因此补充「面板尚未展示」才切换，已有面板则保持不动。
        if not RidePetSelector.IsPetChoiceUIOpen() then
            --[[ output log disabled ]]
            self:DestroyAllUI()
            self:ShowPetChoice()
        else
            -- 命中即代表"已显示、不再重建"这条修复生效（限次输出，不刷屏）
            LimitedLog.Print(self, "MumaKeepPetChoiceUI", "[MumaTrigger+UpdateUIByPhase] 分支: 选宠面板已在视口，跳过销毁重建, phase=" .. tostring(phase))
        end

    elseif phase == "idle" then
        -- 完全停止 → 宠物选择（不需要MumaPlay，选中宠物后自动启动）
        --[[ output log disabled ]]
        if self.CoolingUI then
            -- 从冷却切换过来
            self:DestroyAllUI()
            self:ShowPetChoice()
        elseif not self.CloseUI then
            self:ShowPetChoice()
        end

    else
        -- Phase为nil（未复制到客户端），保守处理：什么都不显示，等定时器0.5s后重试
        --[[ output log disabled ]]
    end
end

--- 启动Phase监控定时器（每0.5秒检查一次）
function MumaTrigger:StartPhaseMonitor()
    if self._PhaseMonitor then return end
    self._PhaseMonitor = UGCGameSystem.SetTimer(self, function()
        if not self._PlayerInArea then
            self:StopPhaseMonitor()
            return
        end
        self:UpdateUIByPhase()
    end, 0.5, true)
    --[[ output log disabled ]]
end

function MumaTrigger:StopPhaseMonitor()
    if self._PhaseMonitor then
        UGCGameSystem.ClearTimer(self, self._PhaseMonitor)
        self._PhaseMonitor = nil
        --[[ output log disabled ]]
    end
end

function MumaTrigger:Box_OnComponentBeginOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex, bFromSweep, SweepResult)
    if self:HasAuthority() then
        return
    end
    --[[ output log disabled ]]
    if not self.MumaActor then
        --[[ output log disabled ]]
        return
    end

    local PlayerController = UGCGameSystem.GetLocalPlayerController()
    if not PlayerController then
        return
    end

    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController)
    if OtherActor ~= PlayerPawn then
        return
    end

    self._PlayerInArea = true

    -- 根据Phase决定显示什么UI
    self:DestroyAllUI()
    self:UpdateUIByPhase()

    -- 启动Phase监控，让已在区域内的玩家感知阶段变化
    self:StartPhaseMonitor()
end

function MumaTrigger:Box_OnComponentEndOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex)
    --[[ output log disabled ]]
    if self:HasAuthority() then
        return
    end

    local PlayerController = UGCGameSystem.GetLocalPlayerController()
    if not PlayerController then
        return
    end

    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController)
    if OtherActor ~= PlayerPawn then
        return
    end

    self._PlayerInArea = false
    self:StopPhaseMonitor()

    -- 有关闭UI（运行中）则保留
    if self.CloseUI then
        --[[ output log disabled ]]
        return
    end

    self:DestroyAllUI()
end

-- [Editor Generated Lua] function define End;

return MumaTrigger
