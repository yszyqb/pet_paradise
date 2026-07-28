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
    ugcprint("【TiaoloujiTrigger+SafeDestroyWidget】=== 开始[安全销毁UI] ===")
    local targetName = tostring(widgetName or "UnknownWidget") -- 待销毁 UI 的日志名称
    ugcprint("【TiaoloujiTrigger+SafeDestroyWidget】数据: widget=" .. tostring(widget) .. ", widgetName=" .. targetName)
    if widget then
        ugcprint("【TiaoloujiTrigger+SafeDestroyWidget】分支: UI有效，执行隐藏与销毁")
        local destroyOk, destroyError = pcall(function() -- UI 隐藏和销毁的保护结果与错误信息
            UGCWidgetManagerSystem.HideWidget(widget)
            UGCWidgetManagerSystem.DestroyWidget(widget)
        end)
        if destroyOk then
            ugcprint("【TiaoloujiTrigger+SafeDestroyWidget】=== [安全销毁UI]完毕：成功 ===")
            return true
        else
            ugcprint("【TiaoloujiTrigger+SafeDestroyWidget】错误: " .. tostring(destroyError))
            ugcprint("【TiaoloujiTrigger+SafeDestroyWidget】=== [安全销毁UI]完毕：失败 ===")
            return false
        end
    else
        ugcprint("【TiaoloujiTrigger+SafeDestroyWidget】分支: UI为空，无需销毁")
        ugcprint("【TiaoloujiTrigger+SafeDestroyWidget】=== [安全销毁UI]完毕：无需处理 ===")
        return true
    end
end

--- 跳楼机触发器 BeginPlay，初始化 UI 状态、碰撞事件和跳楼机 Actor 引用。
--- @return nil 无返回值
function TiaoloujiTrigger:ReceiveBeginPlay()
    ugcprint("【TiaoloujiTrigger+ReceiveBeginPlay】=== 开始[初始化跳楼机触发器] ===")
    TiaoloujiTrigger.SuperClass.ReceiveBeginPlay(self)
    local hasAuthority = self:HasAuthority() -- 当前触发器是否具有服务端权限
    ugcprint("【TiaoloujiTrigger+ReceiveBeginPlay】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", Box=" .. tostring(self.Box) .. ", TiaoloujiActor=" .. tostring(self.TiaoloujiActor))
    self.PlayUI = nil -- 当前跳楼机开始 UI 引用
    self.CloseUI = nil -- 当前跳楼机离开 UI 引用
    self.CoolingUI = nil -- 当前跳楼机运行中冷却 UI 引用
    self._PlayerInArea = false -- 本地玩家是否位于触发区域内
    self._PhaseMonitor = nil -- 客户端阶段轮询定时器句柄
    if self.Box then
        self.Box.OnComponentBeginOverlap:Add(self.Box_OnComponentBeginOverlap, self)
        self.Box.OnComponentEndOverlap:Add(self.Box_OnComponentEndOverlap, self)
        ugcprint("【TiaoloujiTrigger+ReceiveBeginPlay】分支: 已绑定触发盒进入与离开事件")
    else
        ugcprint("【TiaoloujiTrigger+ReceiveBeginPlay】分支: Box为空，无法绑定重叠事件")
    end

    if self.TiaoloujiActor then
        ugcprint("【TiaoloujiTrigger+ReceiveBeginPlay】分支: 已配置跳楼机Actor引用")
    else
        ugcprint("【TiaoloujiTrigger+ReceiveBeginPlay】分支: 未配置引用，开始运行时查找跳楼机Actor")
        local classPath = UGCMapInfoLib.GetRootLongPackagePath() .. "Asset/Blueprint/CG014_Version_2050_Transport01_Blueprint.CG014_Version_2050_Transport01_Blueprint_C" -- 跳楼机蓝图类完整路径
        local tiaoloujiClass = UGCObjectUtility.LoadClass(classPath) -- 运行时加载的跳楼机蓝图类
        ugcprint("【TiaoloujiTrigger+ReceiveBeginPlay】数据: classPath=" .. tostring(classPath) .. ", tiaoloujiClass=" .. tostring(tiaoloujiClass))
        if tiaoloujiClass then
            local actors = UGCActorComponentUtility.GetAllActorsOfClass(self, tiaoloujiClass) -- 场景中的跳楼机 Actor 数组
            local actorCount = actors and #actors or 0 -- 找到的跳楼机 Actor 数量
            ugcprint("【TiaoloujiTrigger+ReceiveBeginPlay】数据: actorCount=" .. tostring(actorCount))
            if actorCount > 0 then
                self.TiaoloujiActor = actors[1]
                ugcprint("【TiaoloujiTrigger+ReceiveBeginPlay】分支: 已找到并缓存跳楼机Actor")
            else
                ugcprint("【TiaoloujiTrigger+ReceiveBeginPlay】分支: 场景中未找到跳楼机Actor")
            end
        else
            ugcprint("【TiaoloujiTrigger+ReceiveBeginPlay】分支: 跳楼机蓝图类加载失败")
        end
    end
    if self.TiaoloujiActor then
        ugcprint("【TiaoloujiTrigger+ReceiveBeginPlay】=== [初始化跳楼机触发器]完毕：成功 ===")
    else
        ugcprint("【TiaoloujiTrigger+ReceiveBeginPlay】=== [初始化跳楼机触发器]完毕：失败，未找到跳楼机Actor ===")
    end
end

-- [Editor Generated Lua] function define Begin:
--- 初始化编辑器生成的绑定状态。
--- @return nil 无返回值
function TiaoloujiTrigger:LuaInit()
    ugcprint("【TiaoloujiTrigger+LuaInit】=== 开始[初始化Lua绑定] ===")
    ugcprint("【TiaoloujiTrigger+LuaInit】数据: self=" .. tostring(self) .. ", bInitDoOnce=" .. tostring(self.bInitDoOnce))
    if self.bInitDoOnce then
        ugcprint("【TiaoloujiTrigger+LuaInit】分支: 已初始化，跳过重复绑定")
        ugcprint("【TiaoloujiTrigger+LuaInit】=== [初始化Lua绑定]完毕：已初始化 ===")
    else
        self.bInitDoOnce = true
        ugcprint("【TiaoloujiTrigger+LuaInit】分支: 首次初始化，已设置bInitDoOnce")
        ugcprint("【TiaoloujiTrigger+LuaInit】=== [初始化Lua绑定]完毕：成功 ===")
    end
end

--- 销毁触发器持有的全部阶段 UI，并清理宠物选择状态。
--- @return nil 无返回值
function TiaoloujiTrigger:DestroyAllUI()
    ugcprint("【TiaoloujiTrigger+DestroyAllUI】=== 开始[销毁跳楼机全部UI] ===")
    local hasAuthority = self:HasAuthority() -- 当前触发器是否具有服务端权限
    ugcprint("【TiaoloujiTrigger+DestroyAllUI】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", PlayUI=" .. tostring(self.PlayUI) .. ", CloseUI=" .. tostring(self.CloseUI) .. ", CoolingUI=" .. tostring(self.CoolingUI))
    if hasAuthority then
        ugcprint("【TiaoloujiTrigger+DestroyAllUI】分支: 服务端不销毁客户端UI，仅清空本地引用")
        self.PlayUI = nil
        self.CloseUI = nil
        self.CoolingUI = nil
        ugcprint("【TiaoloujiTrigger+DestroyAllUI】=== [销毁跳楼机全部UI]完毕：服务端引用已清理 ===")
        return
    else
        ugcprint("【TiaoloujiTrigger+DestroyAllUI】分支: 客户端执行UI销毁和宠物选择清理")
    end
    SafeDestroyWidget(self.PlayUI, "PlayUI")
    SafeDestroyWidget(self.CloseUI, "CloseUI")
    SafeDestroyWidget(self.CoolingUI, "CoolingUI")
    self.PlayUI = nil
    self.CloseUI = nil
    self.CoolingUI = nil
    RidePetSelector.ClosePetChoiceUI()
    RidePetSelector.ClearSelection()
    ugcprint("【TiaoloujiTrigger+DestroyAllUI】分支: 已清理UI引用与宠物选择状态")
    ugcprint("【TiaoloujiTrigger+DestroyAllUI】=== [销毁跳楼机全部UI]完毕：成功 ===")
end

--- 创建跳楼机开始 UI。
--- @return boolean 是否创建成功
function TiaoloujiTrigger:ShowPlayUI()
    ugcprint("【TiaoloujiTrigger+ShowPlayUI】=== 开始[显示跳楼机开始UI] ===")
    local hasAuthority = self:HasAuthority() -- 当前触发器是否具有服务端权限
    ugcprint("【TiaoloujiTrigger+ShowPlayUI】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
    if hasAuthority then
        ugcprint("【TiaoloujiTrigger+ShowPlayUI】分支: 服务端不创建客户端开始UI")
        ugcprint("【TiaoloujiTrigger+ShowPlayUI】=== [显示跳楼机开始UI]完毕：非客户端 ===")
        return false
    else
        ugcprint("【TiaoloujiTrigger+ShowPlayUI】分支: 客户端继续创建开始UI")
    end
    local playerController = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器
    local fullPath = UGCGameSystem.GetUGCResourcesFullPath(TIAOLOUJI_PLAY_UI_PATH) -- 跳楼机开始 UI 完整资源路径
    ugcprint("【TiaoloujiTrigger+ShowPlayUI】数据: PlayerController=" .. tostring(playerController) .. ", fullPath=" .. tostring(fullPath) .. ", TiaoloujiActor=" .. tostring(self.TiaoloujiActor))
    if playerController and fullPath then
        local uiClass = UGCObjectUtility.LoadClass(fullPath) -- 跳楼机开始 UI 类
        ugcprint("【TiaoloujiTrigger+ShowPlayUI】数据: uiClass=" .. tostring(uiClass))
        if uiClass then
            self.PlayUI = UserWidget.NewWidgetObjectBP(playerController, uiClass)
            if self.PlayUI then
                self.PlayUI:AddToViewport(1000)
                self.PlayUI.TiaoloujiActor = self.TiaoloujiActor
                self.PlayUI.TriggerOwner = self
                ugcprint("【TiaoloujiTrigger+ShowPlayUI】分支: 跳楼机开始UI创建并显示成功")
                ugcprint("【TiaoloujiTrigger+ShowPlayUI】=== [显示跳楼机开始UI]完毕：成功 ===")
                return true
            else
                ugcprint("【TiaoloujiTrigger+ShowPlayUI】分支: 开始UI实例创建失败")
            end
        else
            ugcprint("【TiaoloujiTrigger+ShowPlayUI】分支: 开始UI类加载失败")
        end
    elseif not playerController then
        ugcprint("【TiaoloujiTrigger+ShowPlayUI】分支: 本地PlayerController为空")
    else
        ugcprint("【TiaoloujiTrigger+ShowPlayUI】分支: 开始UI资源路径无效")
    end
    ugcprint("【TiaoloujiTrigger+ShowPlayUI】=== [显示跳楼机开始UI]完毕：失败 ===")
    return false
end

--- 打开跳楼机宠物选择 UI，并传递骑乘类型和 Actor。
--- @return boolean 是否已显示或无需显示
function TiaoloujiTrigger:ShowPetChoice()
    ugcprint("【TiaoloujiTrigger+ShowPetChoice】=== 开始[显示跳楼机宠物选择UI] ===")
    local hasAuthority = self:HasAuthority() -- 当前触发器是否具有服务端权限
    ugcprint("【TiaoloujiTrigger+ShowPetChoice】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
    if hasAuthority then
        ugcprint("【TiaoloujiTrigger+ShowPetChoice】分支: 服务端不创建客户端宠物选择UI")
        ugcprint("【TiaoloujiTrigger+ShowPetChoice】=== [显示跳楼机宠物选择UI]完毕：非客户端 ===")
        return false
    else
        ugcprint("【TiaoloujiTrigger+ShowPetChoice】分支: 客户端继续创建宠物选择UI")
    end
    local requiresSelection = RidePetSelector.RequiresPetSelection("DropTower") -- 跳楼机是否要求选择宠物
    ugcprint("【TiaoloujiTrigger+ShowPetChoice】数据: requiresSelection=" .. tostring(requiresSelection) .. ", TiaoloujiActor=" .. tostring(self.TiaoloujiActor))
    if requiresSelection then
        local petWidget = RidePetSelector.OpenPetChoiceUI() -- 当前打开或复用的宠物选择 UI
        ugcprint("【TiaoloujiTrigger+ShowPetChoice】数据: petWidget=" .. tostring(petWidget))
        if petWidget then
            petWidget.RideType = "DropTower"
            petWidget.RideActor = self.TiaoloujiActor
            petWidget.TriggerOwner = self
            ugcprint("【TiaoloujiTrigger+ShowPetChoice】分支: 宠物选择UI已设置DropTower上下文")
            ugcprint("【TiaoloujiTrigger+ShowPetChoice】=== [显示跳楼机宠物选择UI]完毕：成功 ===")
            return true
        else
            ugcprint("【TiaoloujiTrigger+ShowPetChoice】分支: 宠物选择UI打开失败")
            ugcprint("【TiaoloujiTrigger+ShowPetChoice】=== [显示跳楼机宠物选择UI]完毕：失败 ===")
            return false
        end
    else
        ugcprint("【TiaoloujiTrigger+ShowPetChoice】分支: 当前规则无需选择宠物")
        ugcprint("【TiaoloujiTrigger+ShowPetChoice】=== [显示跳楼机宠物选择UI]完毕：无需处理 ===")
        return true
    end
end

--- 创建跳楼机运行中冷却提示 UI。
--- @return boolean 是否创建成功
function TiaoloujiTrigger:ShowCoolingUI()
    ugcprint("【TiaoloujiTrigger+ShowCoolingUI】=== 开始[显示跳楼机冷却UI] ===")
    local hasAuthority = self:HasAuthority() -- 当前触发器是否具有服务端权限
    ugcprint("【TiaoloujiTrigger+ShowCoolingUI】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
    if hasAuthority then
        ugcprint("【TiaoloujiTrigger+ShowCoolingUI】分支: 服务端不创建客户端冷却UI")
        ugcprint("【TiaoloujiTrigger+ShowCoolingUI】=== [显示跳楼机冷却UI]完毕：非客户端 ===")
        return false
    else
        ugcprint("【TiaoloujiTrigger+ShowCoolingUI】分支: 客户端继续创建冷却UI")
    end
    local playerController = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器
    local fullPath = UGCGameSystem.GetUGCResourcesFullPath(EQUIPMENT_COOLING_PATH) -- 冷却 UI 完整资源路径
    ugcprint("【TiaoloujiTrigger+ShowCoolingUI】数据: PlayerController=" .. tostring(playerController) .. ", fullPath=" .. tostring(fullPath))
    if playerController and fullPath then
        local uiClass = UGCObjectUtility.LoadClass(fullPath) -- 冷却 UI 类
        if uiClass then
            self.CoolingUI = UserWidget.NewWidgetObjectBP(playerController, uiClass)
            if self.CoolingUI then
                self.CoolingUI:AddToViewport(1000)
                self.CoolingUI.TriggerOwner = self
                ugcprint("【TiaoloujiTrigger+ShowCoolingUI】分支: 冷却UI创建并显示成功")
                ugcprint("【TiaoloujiTrigger+ShowCoolingUI】=== [显示跳楼机冷却UI]完毕：成功 ===")
                return true
            else
                ugcprint("【TiaoloujiTrigger+ShowCoolingUI】分支: 冷却UI实例创建失败")
            end
        else
            ugcprint("【TiaoloujiTrigger+ShowCoolingUI】分支: 冷却UI类加载失败")
        end
    elseif not playerController then
        ugcprint("【TiaoloujiTrigger+ShowCoolingUI】分支: 本地PlayerController为空")
    else
        ugcprint("【TiaoloujiTrigger+ShowCoolingUI】分支: 冷却UI资源路径无效")
    end
    ugcprint("【TiaoloujiTrigger+ShowCoolingUI】=== [显示跳楼机冷却UI]完毕：失败 ===")
    return false
end

--- 根据复制到客户端的 Phase 刷新 UI，使玩家留在触发区时也能再次开始游玩。
--- @return nil 无返回值
function TiaoloujiTrigger:UpdateUIByPhase()
    ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】=== 开始[按阶段刷新跳楼机UI] ===")
    local hasAuthority = self:HasAuthority() -- 当前触发器是否具有服务端权限
    ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
    if hasAuthority then
        ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】分支: 服务端不刷新客户端阶段UI")
        ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】=== [按阶段刷新跳楼机UI]完毕：非客户端 ===")
        return
    else
        ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】分支: 客户端按复制Phase刷新UI")
    end
    local phase = self.TiaoloujiActor and self.TiaoloujiActor.Phase or nil -- 当前复制到客户端的跳楼机阶段
    ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】数据: TiaoloujiActor=" .. tostring(self.TiaoloujiActor) .. ", Phase=" .. tostring(phase) .. ", PlayerInArea=" .. tostring(self._PlayerInArea) .. ", PlayUI=" .. tostring(self.PlayUI) .. ", CloseUI=" .. tostring(self.CloseUI) .. ", CoolingUI=" .. tostring(self.CoolingUI))
    if not self.TiaoloujiActor then
        ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】分支: 跳楼机Actor为空，等待下次轮询")
        ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】=== [按阶段刷新跳楼机UI]完毕：等待Actor ===")
    elseif self.CloseUI then
        ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】分支: 本地玩家仍在骑乘，保留关闭UI")
        ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】=== [按阶段刷新跳楼机UI]完毕：保留骑乘UI ===")
    elseif phase == "idle" then
        ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】分支: 跳楼机空闲，恢复开始UI与宠物选择UI")
        if self.CoolingUI then
            SafeDestroyWidget(self.CoolingUI, "CoolingUI")
            self.CoolingUI = nil
            ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】分支: 已清理上一轮冷却UI")
        else
            ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】分支: 无冷却UI需要清理")
        end
        if self.PlayUI then
            ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】分支: 开始UI已存在，跳过重复创建")
        else
            self:ShowPlayUI()
            ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】分支: 已请求创建开始UI")
        end
        self:ShowPetChoice()
        ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】=== [按阶段刷新跳楼机UI]完毕：空闲UI已刷新 ===")
    elseif phase ~= nil then
        ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】分支: 跳楼机运行中且本地玩家未骑乘，显示冷却提示")
        if self.PlayUI then
            SafeDestroyWidget(self.PlayUI, "PlayUI")
            self.PlayUI = nil
            RidePetSelector.ClosePetChoiceUI()
            RidePetSelector.ClearSelection()
            ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】分支: 已清理空闲阶段UI与宠物选择")
        else
            ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】分支: 无开始UI需要清理")
        end
        if self.CoolingUI then
            ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】分支: 冷却UI已存在，跳过重复创建")
        else
            self:ShowCoolingUI()
            ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】分支: 已请求创建冷却UI")
        end
        ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】=== [按阶段刷新跳楼机UI]完毕：运行中UI已刷新 ===")
    else
        ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】分支: Phase尚未复制，保留当前状态等待下次轮询")
        ugcprint("【TiaoloujiTrigger+UpdateUIByPhase】=== [按阶段刷新跳楼机UI]完毕：等待Phase ===")
    end
end

--- 启动客户端 Phase 轮询定时器。
--- @return nil 无返回值
function TiaoloujiTrigger:StartPhaseMonitor()
    ugcprint("【TiaoloujiTrigger+StartPhaseMonitor】=== 开始[启动阶段监控] ===")
    local hasAuthority = self:HasAuthority() -- 当前触发器是否具有服务端权限
    ugcprint("【TiaoloujiTrigger+StartPhaseMonitor】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", PhaseMonitor=" .. tostring(self._PhaseMonitor) .. ", PlayerInArea=" .. tostring(self._PlayerInArea))
    if hasAuthority then
        ugcprint("【TiaoloujiTrigger+StartPhaseMonitor】分支: 服务端不创建客户端阶段监控定时器")
        ugcprint("【TiaoloujiTrigger+StartPhaseMonitor】=== [启动阶段监控]完毕：非客户端 ===")
        return
    else
        ugcprint("【TiaoloujiTrigger+StartPhaseMonitor】分支: 客户端允许创建阶段监控定时器")
    end
    if self._PhaseMonitor then
        ugcprint("【TiaoloujiTrigger+StartPhaseMonitor】分支: 阶段监控已存在，跳过重复创建")
    else
        self._PhaseMonitor = UGCGameSystem.SetTimer(self, function()
            if self._PlayerInArea then
                ugcprint("【TiaoloujiTrigger+StartPhaseMonitor】分支: 本地玩家仍在区域内，刷新阶段UI")
                self:UpdateUIByPhase()
            else
                ugcprint("【TiaoloujiTrigger+StartPhaseMonitor】分支: 本地玩家已离开区域，停止阶段监控")
                self:StopPhaseMonitor()
            end
        end, PHASE_MONITOR_INTERVAL, true)
        ugcprint("【TiaoloujiTrigger+StartPhaseMonitor】分支: 已创建阶段监控定时器")
    end
    ugcprint("【TiaoloujiTrigger+StartPhaseMonitor】数据: PhaseMonitor=" .. tostring(self._PhaseMonitor))
    ugcprint("【TiaoloujiTrigger+StartPhaseMonitor】=== [启动阶段监控]完毕：成功 ===")
end

--- 停止客户端 Phase 轮询定时器。
--- @return nil 无返回值
function TiaoloujiTrigger:StopPhaseMonitor()
    ugcprint("【TiaoloujiTrigger+StopPhaseMonitor】=== 开始[停止阶段监控] ===")
    local hasAuthority = self:HasAuthority() -- 当前触发器是否具有服务端权限
    ugcprint("【TiaoloujiTrigger+StopPhaseMonitor】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", PhaseMonitor=" .. tostring(self._PhaseMonitor))
    if hasAuthority then
        ugcprint("【TiaoloujiTrigger+StopPhaseMonitor】分支: 服务端无客户端阶段监控定时器需要停止")
    else
        ugcprint("【TiaoloujiTrigger+StopPhaseMonitor】分支: 客户端检查并停止阶段监控定时器")
    end
    if self._PhaseMonitor then
        UGCGameSystem.ClearTimer(self, self._PhaseMonitor)
        self._PhaseMonitor = nil
        ugcprint("【TiaoloujiTrigger+StopPhaseMonitor】分支: 已清理阶段监控定时器")
    else
        ugcprint("【TiaoloujiTrigger+StopPhaseMonitor】分支: 无阶段监控定时器需要清理")
    end
    ugcprint("【TiaoloujiTrigger+StopPhaseMonitor】=== [停止阶段监控]完毕：成功 ===")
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
    ugcprint("【TiaoloujiTrigger+Box_OnComponentBeginOverlap】=== 开始[处理玩家进入跳楼机区域] ===")
    local hasAuthority = self:HasAuthority() -- 当前触发器是否具有服务端权限
    ugcprint("【TiaoloujiTrigger+Box_OnComponentBeginOverlap】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", OverlappedComponent=" .. tostring(OverlappedComponent) .. ", OtherActor=" .. tostring(OtherActor) .. ", OtherComp=" .. tostring(OtherComp) .. ", OtherBodyIndex=" .. tostring(OtherBodyIndex) .. ", bFromSweep=" .. tostring(bFromSweep) .. ", SweepResult=" .. tostring(SweepResult))
    if hasAuthority then
        ugcprint("【TiaoloujiTrigger+Box_OnComponentBeginOverlap】分支: 服务端不创建客户端UI")
        ugcprint("【TiaoloujiTrigger+Box_OnComponentBeginOverlap】=== [处理玩家进入跳楼机区域]完毕：服务端已记录 ===")
    else
        ugcprint("【TiaoloujiTrigger+Box_OnComponentBeginOverlap】分支: 客户端验证是否为本地玩家")
        local playerController = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器
        local playerPawn = playerController and UGCGameSystem.GetPlayerPawnByPlayerController(playerController) or nil -- 本地玩家 Pawn
        ugcprint("【TiaoloujiTrigger+Box_OnComponentBeginOverlap】数据: PlayerController=" .. tostring(playerController) .. ", PlayerPawn=" .. tostring(playerPawn))
        if playerController and OtherActor == playerPawn then
            self._PlayerInArea = true
            ugcprint("【TiaoloujiTrigger+Box_OnComponentBeginOverlap】分支: 本地玩家进入，清理旧UI并按Phase刷新")
            self:DestroyAllUI()
            self:UpdateUIByPhase()
            self:StartPhaseMonitor()
            ugcprint("【TiaoloujiTrigger+Box_OnComponentBeginOverlap】=== [处理玩家进入跳楼机区域]完毕：成功 ===")
        elseif not playerController then
            ugcprint("【TiaoloujiTrigger+Box_OnComponentBeginOverlap】分支: 本地PlayerController为空，忽略本次重叠")
            ugcprint("【TiaoloujiTrigger+Box_OnComponentBeginOverlap】=== [处理玩家进入跳楼机区域]完毕：控制器未就绪 ===")
        else
            ugcprint("【TiaoloujiTrigger+Box_OnComponentBeginOverlap】分支: 进入Actor不是本地玩家，忽略")
            ugcprint("【TiaoloujiTrigger+Box_OnComponentBeginOverlap】=== [处理玩家进入跳楼机区域]完毕：非本地玩家 ===")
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
    ugcprint("【TiaoloujiTrigger+Box_OnComponentEndOverlap】=== 开始[处理玩家离开跳楼机区域] ===")
    local hasAuthority = self:HasAuthority() -- 当前触发器是否具有服务端权限
    ugcprint("【TiaoloujiTrigger+Box_OnComponentEndOverlap】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", OverlappedComponent=" .. tostring(OverlappedComponent) .. ", OtherActor=" .. tostring(OtherActor) .. ", OtherComp=" .. tostring(OtherComp) .. ", OtherBodyIndex=" .. tostring(OtherBodyIndex))
    if hasAuthority then
        ugcprint("【TiaoloujiTrigger+Box_OnComponentEndOverlap】分支: 服务端不处理客户端UI")
        ugcprint("【TiaoloujiTrigger+Box_OnComponentEndOverlap】=== [处理玩家离开跳楼机区域]完毕：服务端已记录 ===")
    else
        local playerController = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器
        local playerPawn = playerController and UGCGameSystem.GetPlayerPawnByPlayerController(playerController) or nil -- 本地玩家 Pawn
        ugcprint("【TiaoloujiTrigger+Box_OnComponentEndOverlap】数据: PlayerController=" .. tostring(playerController) .. ", PlayerPawn=" .. tostring(playerPawn))
        if playerController and OtherActor == playerPawn then
            self._PlayerInArea = false
            self:StopPhaseMonitor()
            if self.CloseUI then
                ugcprint("【TiaoloujiTrigger+Box_OnComponentEndOverlap】分支: 本地玩家正在骑乘，保留关闭UI")
            else
                ugcprint("【TiaoloujiTrigger+Box_OnComponentEndOverlap】分支: 本地玩家未骑乘，清理全部区域UI")
                self:DestroyAllUI()
            end
            ugcprint("【TiaoloujiTrigger+Box_OnComponentEndOverlap】=== [处理玩家离开跳楼机区域]完毕：成功 ===")
        elseif not playerController then
            ugcprint("【TiaoloujiTrigger+Box_OnComponentEndOverlap】分支: 本地PlayerController为空，忽略本次重叠")
            ugcprint("【TiaoloujiTrigger+Box_OnComponentEndOverlap】=== [处理玩家离开跳楼机区域]完毕：控制器未就绪 ===")
        else
            ugcprint("【TiaoloujiTrigger+Box_OnComponentEndOverlap】分支: 离开Actor不是本地玩家，忽略")
            ugcprint("【TiaoloujiTrigger+Box_OnComponentEndOverlap】=== [处理玩家离开跳楼机区域]完毕：非本地玩家 ===")
        end
    end
end

--- 触发器 EndPlay 时清理阶段监控和全部 UI。
--- @return nil 无返回值
function TiaoloujiTrigger:ReceiveEndPlay()
    ugcprint("【TiaoloujiTrigger+ReceiveEndPlay】=== 开始[清理跳楼机触发器] ===")
    local hasAuthority = self:HasAuthority() -- 当前触发器是否具有服务端权限
    ugcprint("【TiaoloujiTrigger+ReceiveEndPlay】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", PlayerInArea=" .. tostring(self._PlayerInArea))
    self._PlayerInArea = false
    self:StopPhaseMonitor()
    if hasAuthority then
        ugcprint("【TiaoloujiTrigger+ReceiveEndPlay】分支: 服务端仅清理运行时引用")
    else
        ugcprint("【TiaoloujiTrigger+ReceiveEndPlay】分支: 客户端清理全部跳楼机UI")
        self:DestroyAllUI()
    end
    ugcprint("【TiaoloujiTrigger+ReceiveEndPlay】=== [清理跳楼机触发器]完毕：成功 ===")
end

-- [Editor Generated Lua] function define End;

return TiaoloujiTrigger
