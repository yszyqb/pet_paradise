---@class MotianlunTrigger_C:StaticMeshActor
---@field Box UBoxComponent
---@field Sphere UStaticMeshComponent
---@field MotianlunActor AActor
--Edit Below--
local MotianlunTrigger = {}
local RidePetSelector = require("Script.Common.Ride.RidePetSelector")

local MOTIANLUN_PLAY_UI_PATH = "Asset/UI/PlayUI/MoTianLunPlay.MoTianLunPlay_C"
local EQUIPMENT_COOLING_PATH = "Asset/UI/EquipmentCooling.EquipmentCooling_C"

function MotianlunTrigger:ReceiveBeginPlay()
    MotianlunTrigger.SuperClass.ReceiveBeginPlay(self)

    self.PlayUI = nil
    self.CloseUI = nil
	self.Box.OnComponentBeginOverlap:Add(self.Box_OnComponentBeginOverlap, self);
	self.Box.OnComponentEndOverlap:Add(self.Box_OnComponentEndOverlap, self);
    -- 如果蓝图没有设置MotianlunActor引用，则运行时查找
    if not self.MotianlunActor then
        local MotianlunClassPath = UGCMapInfoLib.GetRootLongPackagePath() .. "Asset/Blueprint/motianlunNew.motianlunNew_C"
        local MotianlunClass = UGCObjectUtility.LoadClass(MotianlunClassPath)
        if MotianlunClass then
            local Actors = UGCActorComponentUtility.GetAllActorsOfClass(self, MotianlunClass)
            if Actors and #Actors > 0 then
                self.MotianlunActor = Actors[1]
                --[[ output log disabled ]]
            end
        end
    end

    if not self.MotianlunActor then
        ugcprint("[MotianlunTrigger] 警告: 未找到摩天轮Actor，请在蓝图设置MotianlunActor引用")
    end
end

-- [Editor Generated Lua] function define Begin:
function MotianlunTrigger:LuaInit()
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

function MotianlunTrigger:Box_OnComponentBeginOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex, bFromSweep, SweepResult)
	-- 仅在客户端创建UI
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

	-- 销毁旧的UI实例（用pcall保护，防止悬挂引用异常）
	if self.PlayUI then
		pcall(function()
			UGCWidgetManagerSystem.DestroyWidget(self.PlayUI)
		end)
		self.PlayUI = nil
	end
	if self.CloseUI then
		pcall(function()
			UGCWidgetManagerSystem.DestroyWidget(self.CloseUI)
		end)
		self.CloseUI = nil
	end
	if self.CoolingUI then
		pcall(function()
			UGCWidgetManagerSystem.DestroyWidget(self.CoolingUI)
		end)
		self.CoolingUI = nil
	end

	-- 检查摩天轮是否在运行中（读取Actor复制属性）
	--[[ output log disabled ]]
	if self.MotianlunActor and (self.MotianlunActor._MotionStarted or self.MotianlunActor.bIsRunning) then
		-- 运行中：显示冷却UI（设备运行中/冷却中）
		local FullPath = UGCGameSystem.GetUGCResourcesFullPath(EQUIPMENT_COOLING_PATH)
		if FullPath then
			local UIClass = UGCObjectUtility.LoadClass(FullPath)
			if UIClass then
				self.CoolingUI = UserWidget.NewWidgetObjectBP(PlayerController, UIClass)
				if self.CoolingUI then
					self.CoolingUI:AddToViewport(1000)
					self.CoolingUI.TriggerOwner = self
					--[[ output log disabled ]]
				end
			end
		end
		return
	end

	-- 加载并显示摩天轮开启UI
	local FullPath = UGCGameSystem.GetUGCResourcesFullPath(MOTIANLUN_PLAY_UI_PATH)
	if not FullPath then
		return
	end

	local UIClass = UGCObjectUtility.LoadClass(FullPath)
	if not UIClass then
		--[[ output log disabled ]]
		return
	end

	self.PlayUI = UserWidget.NewWidgetObjectBP(PlayerController, UIClass)
	if self.PlayUI then
		self.PlayUI:AddToViewport(1000)
		self.PlayUI.MotianlunActor = self.MotianlunActor
		self.PlayUI.TriggerOwner = self  -- 持有触发盒引用，供PlayCloseUI注册
		--[[ output log disabled ]]
	end

	-- 打开宠物选择 UI（摩天轮要求选宠后才能启动）
	if RidePetSelector.RequiresPetSelection("FerrisWheel") then
		local PetWidget = RidePetSelector.OpenPetChoiceUI()
		if PetWidget then
			PetWidget.RideType = "FerrisWheel"
			PetWidget.RideActor = self.MotianlunActor
			PetWidget.TriggerOwner = self
			--[[ output log disabled ]]
		end
	end
end

function MotianlunTrigger:Box_OnComponentEndOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex)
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

	-- 如果关闭UI存在（摩天轮运行中），保留UI
	if self.CloseUI then
		--[[ output log disabled ]]
		return
	end

	-- 如果冷却UI存在，清理
	if self.CoolingUI then
		pcall(function()
			UGCWidgetManagerSystem.DestroyWidget(self.CoolingUI)
		end)
		self.CoolingUI = nil
	end

	-- 否则销毁开启UI
	if self.PlayUI then
		UGCWidgetManagerSystem.HideWidget(self.PlayUI)
		UGCWidgetManagerSystem.DestroyWidget(self.PlayUI)
		self.PlayUI = nil
		--[[ output log disabled ]]
	end

	-- 关闭宠物选择 UI
	RidePetSelector.ClosePetChoiceUI()
	RidePetSelector.ClearSelection()
	--[[ output log disabled ]]
end

-- [Editor Generated Lua] function define End;

return MotianlunTrigger
