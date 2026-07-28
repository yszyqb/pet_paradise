---@class TiaoloujiTrigger_C:StaticMeshActor
---@field Box UBoxComponent
---@field Sphere UStaticMeshComponent
--Edit Below--
local TiaoloujiTrigger = {}

local TIAOLOUJI_PLAY_UI_PATH = "Asset/UI/PlayUI/TiaoloujiPlayUI.TiaoloujiPlayUI_C" -- 跳楼机开始按钮 UI 资源路径
local EQUIPMENT_COOLING_PATH = "Asset/UI/EquipmentCooling.EquipmentCooling_C" -- 跳楼机运行中冷却提示 UI 资源路径
local PHASE_MONITOR_INTERVAL = 0.5 -- 客户端监听跳楼机阶段变化的时间间隔（秒）
local RidePetSelector = require("Script.Common.Ride.RidePetSelector") -- 骑乘宠物选择公共模块

--- 安全销毁指定 UI，并记录销毁结果。
--- @param widget UUserWidget|nil 待销毁 UI
--- @param widgetName string UI 名称
--- @return boolean 是否成功或原本为空
local function SafeDestroyWidget(widget, widgetName)
    --[[ output log disabled ]]
    local targetName = tostring(widgetName or "UnknownWidget") -- 待销毁 UI 的日志名称
    --[[ output log disabled ]]
    if widget then
        --[[ output log disabled ]]
        local destroyOk, destroyError = pcall(function() -- UI 隐藏和销毁的保护结果与错误信息
            UGCWidgetManagerSystem.HideWidget(widget)
            UGCWidgetManagerSystem.DestroyWidget(widget)
        end)
        if destroyOk then
            --[[ output log disabled ]]
            return true
        else
            ugcprint("【TiaoloujiTrigger+SafeDestroyWidget】错误: " .. tostring(destroyError))
            ugcprint("【TiaoloujiTrigger+SafeDestroyWidget】=== [安全销毁UI]完毕：失败 ===")
            return false
        end
    else
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return true
    end
end

--- 跳楼机触发器 BeginPlay，初始化 UI 状态、碰撞事件和跳楼机 Actor 引用。
--- @return nil 无返回值
function TiaoloujiTrigger:ReceiveBeginPlay()
    --[[ output log disabled ]]
    TiaoloujiTrigger.SuperClass.ReceiveBeginPlay(self)
    local hasAuthority = self:HasAuthority() -- 当前触发器是否具有服务端权限
    --[[ output log disabled ]]
    self.PlayUI = nil -- 当前跳楼机开始 UI 引用
    self.CloseUI = nil -- 当前跳楼机离开 UI 引用
    self.CoolingUI = nil -- 当前跳楼机运行中冷却 UI 引用
    self._PlayerInArea = false -- 本地玩家是否位于触发区域内
    self._PhaseMonitor = nil -- 客户端阶段轮询定时器句柄
    if self.Box then
        self.Box.OnComponentBeginOverlap:Add(self.Box_OnComponentBeginOverlap, self)
        self.Box.OnComponentEndOverlap:Add(self.Box_OnComponentEndOverlap, self)
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end

    if self.TiaoloujiActor then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
        local classPath = UGCMapInfoLib.GetRootLongPackagePath() .. "Asset/Blueprint/CG014_Version_2050_Transport01_Blueprint.CG014_Version_2050_Transport01_Blueprint_C" -- 跳楼机蓝图类完整路径
        local tiaoloujiClass = UGCObjectUtility.LoadClass(classPath) -- 运行时加载的跳楼机蓝图类
        --[[ output log disabled ]]
        if tiaoloujiClass then
            local actors = UGCActorComponentUtility.GetAllActorsOfClass(self, tiaoloujiClass) -- 场景中的跳楼机 Actor 数组
            local actorCount = actors and #actors or 0 -- 找到的跳楼机 Actor 数量
            --[[ output log disabled ]]
            if actorCount > 0 then
                self.TiaoloujiActor = actors[1]
                --[[ output log disabled ]]
            else
                --[[ output log disabled ]]
            end
        else
            ugcprint("【TiaoloujiTrigger+ReceiveBeginPlay】分支: 跳楼机蓝图类加载失败")
        end
    end
    if self.TiaoloujiActor then
        --[[ output log disabled ]]
    else
        ugcprint("【TiaoloujiTrigger+ReceiveBeginPlay】=== [初始化跳楼机触发器]完毕：失败，未找到跳楼机Actor ===")
    end
end

-- [Editor Generated Lua] function define Begin:
--- 初始化编辑器生成的绑定状态。
--- @return nil 无返回值
function TiaoloujiTrigger:LuaInit()
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if self.bInitDoOnce then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    else
        self.bInitDoOnce = true
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    end
end

--- 销毁触发器持有的全部阶段 UI，并清理宠物选择状态。
--- @return nil 无返回值
function TiaoloujiTrigger:DestroyAllUI()
    --[[ output log disabled ]]
    local hasAuthority = self:HasAuthority() -- 当前触发器是否具有服务端权限
    --[[ output log disabled ]]
    if hasAuthority then
        --[[ output log disabled ]]
        self.PlayUI = nil
        self.CloseUI = nil
        self.CoolingUI = nil
        --[[ output log disabled ]]
        return
    else
        --[[ output log disabled ]]
    end
    SafeDestroyWidget(self.PlayUI, "PlayUI")
    SafeDestroyWidget(self.CloseUI, "CloseUI")
    SafeDestroyWidget(self.CoolingUI, "CoolingUI")
    self.PlayUI = nil
    self.CloseUI = nil
    self.CoolingUI = nil
    RidePetSelector.ClosePetChoiceUI()
    RidePetSelector.ClearSelection()
    --[[ output log disabled ]]
    --[[ output log disabled ]]
end

--- 创建跳楼机开始 UI。
--- @return boolean 是否创建成功
function TiaoloujiTrigger:ShowPlayUI()
    --[[ output log disabled ]]
    local hasAuthority = self:HasAuthority() -- 当前触发器是否具有服务端权限
    --[[ output log disabled ]]
    if hasAuthority then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return false
    else
        --[[ output log disabled ]]
    end
    local playerController = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器
    local fullPath = UGCGameSystem.GetUGCResourcesFullPath(TIAOLOUJI_PLAY_UI_PATH) -- 跳楼机开始 UI 完整资源路径
    --[[ output log disabled ]]
    if playerController and fullPath then
        local uiClass = UGCObjectUtility.LoadClass(fullPath) -- 跳楼机开始 UI 类
        --[[ output log disabled ]]
        if uiClass then
            self.PlayUI = UserWidget.NewWidgetObjectBP(playerController, uiClass)
            if self.PlayUI then
                self.PlayUI:AddToViewport(1000)
                self.PlayUI.TiaoloujiActor = self.TiaoloujiActor
                self.PlayUI.TriggerOwner = self
                --[[ output log disabled ]]
                --[[ output log disabled ]]
                return true
            else
                ugcprint("【TiaoloujiTrigger+ShowPlayUI】分支: 开始UI实例创建失败")
            end
        else
            ugcprint("【TiaoloujiTrigger+ShowPlayUI】分支: 开始UI类加载失败")
        end
    elseif not playerController then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    ugcprint("【TiaoloujiTrigger+ShowPlayUI】=== [显示跳楼机开始UI]完毕：失败 ===")
    return false
end

--- 打开跳楼机宠物选择 UI，并传递骑乘类型和 Actor。
--- @return boolean 是否已显示或无需显示
function TiaoloujiTrigger:ShowPetChoice()
    --[[ output log disabled ]]
    local hasAuthority = self:HasAuthority() -- 当前触发器是否具有服务端权限
    --[[ output log disabled ]]
    if hasAuthority then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return false
    else
        --[[ output log disabled ]]
    end
    local requiresSelection = RidePetSelector.RequiresPetSelection("DropTower") -- 跳楼机是否要求选择宠物
    --[[ output log disabled ]]
    if requiresSelection then
        local petWidget = RidePetSelector.OpenPetChoiceUI() -- 当前打开或复用的宠物选择 UI
        --[[ output log disabled ]]
        if petWidget then
            petWidget.RideType = "DropTower"
            petWidget.RideActor = self.TiaoloujiActor
            petWidget.TriggerOwner = self
            --[[ output log disabled ]]
            --[[ output log disabled ]]
            return true
        else
            ugcprint("【TiaoloujiTrigger+ShowPetChoice】分支: 宠物选择UI打开失败")
            ugcprint("【TiaoloujiTrigger+ShowPetChoice】=== [显示跳楼机宠物选择UI]完毕：失败 ===")
            return false
        end
    else
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return true
    end
end

--- 创建跳楼机运行中冷却提示 UI。
--- @return boolean 是否创建成功
function TiaoloujiTrigger:ShowCoolingUI()
    --[[ output log disabled ]]
    local hasAuthority = self:HasAuthority() -- 当前触发器是否具有服务端权限
    --[[ output log disabled ]]
    if hasAuthority then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return false
    else
        --[[ output log disabled ]]
    end
    local playerController = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器
    local fullPath = UGCGameSystem.GetUGCResourcesFullPath(EQUIPMENT_COOLING_PATH) -- 冷却 UI 完整资源路径
    --[[ output log disabled ]]
    if playerController and fullPath then
        local uiClass = UGCObjectUtility.LoadClass(fullPath) -- 冷却 UI 类
        if uiClass then
            self.CoolingUI = UserWidget.NewWidgetObjectBP(playerController, uiClass)
            if self.CoolingUI then
                self.CoolingUI:AddToViewport(1000)
                self.CoolingUI.TriggerOwner = self
                --[[ output log disabled ]]
                --[[ output log disabled ]]
                return true
            else
                ugcprint("【TiaoloujiTrigger+ShowCoolingUI】分支: 冷却UI实例创建失败")
            end
        else
            ugcprint("【TiaoloujiTrigger+ShowCoolingUI】分支: 冷却UI类加载失败")
        end
    elseif not playerController then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    ugcprint("【TiaoloujiTrigger+ShowCoolingUI】=== [显示跳楼机冷却UI]完毕：失败 ===")
    return false
end

--- 根据复制到客户端的 Phase 刷新 UI，使玩家留在触发区时也能再次开始游玩。
--- @return nil 无返回值
function TiaoloujiTrigger:UpdateUIByPhase()
    --[[ output log disabled ]]
    local hasAuthority = self:HasAuthority() -- 当前触发器是否具有服务端权限
    --[[ output log disabled ]]
    if hasAuthority then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return
    else
        --[[ output log disabled ]]
    end
    local phase = self.TiaoloujiActor and self.TiaoloujiActor.Phase or nil -- 当前复制到客户端的跳楼机阶段
    --[[ output log disabled ]]
    if not self.TiaoloujiActor then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    elseif self.CloseUI then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    elseif phase == "idle" then
        --[[ output log disabled ]]
        if self.CoolingUI then
            SafeDestroyWidget(self.CoolingUI, "CoolingUI")
            self.CoolingUI = nil
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
        if self.PlayUI then
            --[[ output log disabled ]]
        else
            self:ShowPlayUI()
            --[[ output log disabled ]]
        end
        self:ShowPetChoice()
        --[[ output log disabled ]]
    elseif phase ~= nil then
        --[[ output log disabled ]]
        if self.PlayUI then
            SafeDestroyWidget(self.PlayUI, "PlayUI")
            self.PlayUI = nil
            RidePetSelector.ClosePetChoiceUI()
            RidePetSelector.ClearSelection()
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
        if self.CoolingUI then
            --[[ output log disabled ]]
        else
            self:ShowCoolingUI()
            --[[ output log disabled ]]
        end
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    end
end

--- 启动客户端 Phase 轮询定时器。
--- @return nil 无返回值
function TiaoloujiTrigger:StartPhaseMonitor()
    --[[ output log disabled ]]
    local hasAuthority = self:HasAuthority() -- 当前触发器是否具有服务端权限
    --[[ output log disabled ]]
    if hasAuthority then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return
    else
        --[[ output log disabled ]]
    end
    if self._PhaseMonitor then
        --[[ output log disabled ]]
    else
        self._PhaseMonitor = UGCGameSystem.SetTimer(self, function()
            if self._PlayerInArea then
                --[[ output log disabled ]]
                self:UpdateUIByPhase()
            else
                --[[ output log disabled ]]
                self:StopPhaseMonitor()
            end
        end, PHASE_MONITOR_INTERVAL, true)
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    --[[ output log disabled ]]
end

--- 停止客户端 Phase 轮询定时器。
--- @return nil 无返回值
function TiaoloujiTrigger:StopPhaseMonitor()
    --[[ output log disabled ]]
    local hasAuthority = self:HasAuthority() -- 当前触发器是否具有服务端权限
    --[[ output log disabled ]]
    if hasAuthority then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    if self._PhaseMonitor then
        UGCGameSystem.ClearTimer(self, self._PhaseMonitor)
        self._PhaseMonitor = nil
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
end

--- 本地玩家进入触发区时按当前 Phase 创建 UI 并持续监听阶段变化。
--- @param OverlappedComponent UPrimitiveComponent 触发组件
--- @param OtherActor AActor 进入触发区的 Actor
--- @param OtherComp UPrimitiveComponent 进入触发区的组件
--- @param OtherBodyIndex number 组件体索引
--- @param bFromSweep boolean 是否来自 Sweep
--- @param SweepResult FHitResult Sweep 结果
--- @return nil 无返回值
function TiaoloujiTrigger:Box_OnComponentBeginOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex, bFromSweep, SweepResult)
    --[[ output log disabled ]]
    local hasAuthority = self:HasAuthority() -- 当前触发器是否具有服务端权限
    --[[ output log disabled ]]
    if hasAuthority then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
        local playerController = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器
        local playerPawn = playerController and UGCGameSystem.GetPlayerPawnByPlayerController(playerController) or nil -- 本地玩家 Pawn
        --[[ output log disabled ]]
        if playerController and OtherActor == playerPawn then
            self._PlayerInArea = true
            --[[ output log disabled ]]
            self:DestroyAllUI()
            self:UpdateUIByPhase()
            self:StartPhaseMonitor()
            --[[ output log disabled ]]
        elseif not playerController then
            --[[ output log disabled ]]
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
            --[[ output log disabled ]]
        end
    end
end

--- 本地玩家离开触发区时停止监控；骑乘中的关闭 UI 保留，其余 UI 清理。
--- @param OverlappedComponent UPrimitiveComponent 触发组件
--- @param OtherActor AActor 离开触发区的 Actor
--- @param OtherComp UPrimitiveComponent 离开触发区的组件
--- @param OtherBodyIndex number 组件体索引
--- @return nil 无返回值
function TiaoloujiTrigger:Box_OnComponentEndOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex)
    --[[ output log disabled ]]
    local hasAuthority = self:HasAuthority() -- 当前触发器是否具有服务端权限
    --[[ output log disabled ]]
    if hasAuthority then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    else
        local playerController = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器
        local playerPawn = playerController and UGCGameSystem.GetPlayerPawnByPlayerController(playerController) or nil -- 本地玩家 Pawn
        --[[ output log disabled ]]
        if playerController and OtherActor == playerPawn then
            self._PlayerInArea = false
            self:StopPhaseMonitor()
            if self.CloseUI then
                --[[ output log disabled ]]
            else
                --[[ output log disabled ]]
                self:DestroyAllUI()
            end
            --[[ output log disabled ]]
        elseif not playerController then
            --[[ output log disabled ]]
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
            --[[ output log disabled ]]
        end
    end
end

--- 触发器 EndPlay 时清理阶段监控和全部 UI。
--- @return nil 无返回值
function TiaoloujiTrigger:ReceiveEndPlay()
    --[[ output log disabled ]]
    local hasAuthority = self:HasAuthority() -- 当前触发器是否具有服务端权限
    --[[ output log disabled ]]
    self._PlayerInArea = false
    self:StopPhaseMonitor()
    if hasAuthority then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
        self:DestroyAllUI()
    end
    --[[ output log disabled ]]
end

-- [Editor Generated Lua] function define End;

return TiaoloujiTrigger
