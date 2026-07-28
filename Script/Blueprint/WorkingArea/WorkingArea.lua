---@class WorkingArea_C:StaticMeshActor
---@field Box UBoxComponent
---@field Sphere UStaticMeshComponent
---@field Level int32
---@field BaseWorkGold float
---@field BaseWorkExp float
---@field IsSupremeArea bool
---@field WorkingLevel int32
--Edit Below--
local WorkingAreaDisplayMount = require("Script.Common.Utils.WorkingAreaDisplayMount")
local WorkingArea = {}
local PlayerState = nil
local WorkingBtn = nil;
local TipUi = nil;
local WorkingUITrue = true;
local TipUITrue = true;
local WorkingUIPath = "Asset/Blueprint/Prefabs/UI/AN_DKDGQ.AN_DKDGQ_C" -- 进入打工区后弹出的DKDGQ提示UI资源路径
local TipUIPath = "Asset/UI/WorkingUI/WorkingTip.WorkingTip_c"

function WorkingArea:ReceiveBeginPlay()
	WorkingAreaDisplayMount.Register(self, 1, 1)
	ugcprint("【WorkingArea+ReceiveBeginPlay】=== 开始[初始化打工区] ===")
	ugcprint("【WorkingArea+ReceiveBeginPlay】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", Box=" .. tostring(self.Box))
	self.Box.OnComponentBeginOverlap:Add(self.Box_OnComponentBeginOverlap, self);
	self.Box.OnComponentEndOverlap:Add(self.Box_OnComponentEndOverlap, self);
	PlayerState = UGCGameSystem.GetLocalPlayerState()
	local DelayDelegate = ObjectExtend.CreateDelegate(self,
		function()
			ugcprint("【WorkingArea+ReceiveBeginPlay】=== 开始[延迟初始化打工区] ===")
			ugcprint("【WorkingArea+ReceiveBeginPlay】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", PlayerState=" .. tostring(PlayerState))
			--   ugcprint("WorkingArea:ReceiveBeginPlay"..tostring(self))
			--   ugcprint("WorkingArea:ReceiveBeginPlay WorkGold"..tostring(UGCAttributeSystem.GetGameAttributeValue(self, "BaseWorkGold")))
			--   UGCGameSystem.SendModeCustomEvent( "WorkGold", self, self)
			--   ugcprint("WorkGold")
			if self:HasAuthority() == true then
				ugcprint("【WorkingArea+ReceiveBeginPlay】分支: 服务端初始化WorkingLevel、隐藏Actor、宠物计数")
				UGCAttributeSystem.SetGameAttributeValue(self, "WorkingLevel", 1)
				self:SetActorHiddenInGame(true)
				self.SelfPetCount = 0
				ugcprint("【WorkingArea+ReceiveBeginPlay】数据: WorkingLevel=1, SelfPetCount=" .. tostring(self.SelfPetCount))
			else
				ugcprint("【WorkingArea+ReceiveBeginPlay】分支: 客户端缓存本地PlayerController与PlayerPawn，不写服务端属性")
				PlayerController = UGCGameSystem.GetLocalPlayerController();
				PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController);
				ugcprint("【WorkingArea+ReceiveBeginPlay】数据: PlayerController=" .. tostring(PlayerController) .. ", PlayerPawn=" .. tostring(PlayerPawn))
			end
			ugcprint("【WorkingArea+ReceiveBeginPlay】=== [延迟初始化打工区]完毕 ===")
		end
	)
	KismetSystemLibrary.K2_SetTimerDelegateForLua(DelayDelegate, self, 5, false)
	ugcprint("【WorkingArea+ReceiveBeginPlay】=== [初始化打工区]完毕 ===")
end

--[[
function WorkingArea:ReceiveTick(DeltaTime)
    WorkingArea.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

function WorkingArea:ReceiveEndPlay()
	ugcprint("【WorkingArea+ReceiveEndPlay】=== 开始[卸载打工区3DUI] ===")
	WorkingAreaDisplayMount.Unregister(self, 1)
	if WorkingArea.SuperClass and WorkingArea.SuperClass.ReceiveEndPlay then
		WorkingArea.SuperClass.ReceiveEndPlay(self)
	end
	ugcprint("【WorkingArea+ReceiveEndPlay】=== [卸载打工区3DUI]完毕 ===")
end

--[[
function WorkingArea:GetReplicatedProperties()
    return
end
--]]

--[[
function WorkingArea:GetAvailableServerRPCs()
    return
end
--]]

-- [Editor Generated Lua] function define Begin:

-- function WorkingArea:GetBaseWorkExp()
--     self.BaseWorkExp = exp
--     ugcprint("SetBaseWorkExp"..tostring(exp))
-- end

-- function WorkingArea:SetBaseWorkGold(gold)
--     self.BaseWorkGold = gold
--     ugcprint("SetBaseWorkGold"..tostring(gold))
-- end

-- function WorkingArea:SetWorkArea(workArea)
--     self.WorkArea = workArea
-- end

-- 进入等级足够初始化展示ui，否则提示等级不足
function WorkingArea:Box_OnComponentBeginOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex, bFromSweep,
												 SweepResult)
	ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】=== 开始[进入打工区碰撞] ===")
	ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", OverlappedComponent=" .. tostring(OverlappedComponent) .. ", OtherActor=" .. tostring(OtherActor) .. ", OtherComp=" .. tostring(OtherComp) .. ", OtherBodyIndex=" .. tostring(OtherBodyIndex) .. ", bFromSweep=" .. tostring(bFromSweep) .. ", PlayerPawn=" .. tostring(PlayerPawn))
	if self:HasAuthority() == true then
		ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】分支: 服务端处理碰撞并通知对应客户端打开UI")
		local bOk, ErrorMessage = pcall(function()
			local TargetPlayerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(OtherActor)
			ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】数据: TargetPlayerController=" .. tostring(TargetPlayerController) .. ", OtherActor=" .. tostring(OtherActor))
			if TargetPlayerController then
				ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】分支: 找到碰撞玩家控制器，发送ClientOpenWorkingAreaUI")
				UnrealNetwork.CallUnrealRPC(TargetPlayerController, TargetPlayerController, "FWDRPC_Call", "ClientOpenWorkingAreaUI", self, WorkingUIPath)
			else
				ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】错误: 未找到OtherActor对应PlayerController")
			end
		end)
		ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】数据: 服务端bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
		if bOk then
			ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】分支: 服务端通知客户端打开UI流程执行成功")
		else
			ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】错误: " .. tostring(ErrorMessage))
		end
	else
		ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】分支: 客户端处理本地碰撞UI兜底")
		PlayerController = UGCGameSystem.GetLocalPlayerController()
		PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController)
		ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】数据: 实时PlayerController=" .. tostring(PlayerController) .. ", 实时PlayerPawn=" .. tostring(PlayerPawn) .. ", OtherActorIsPlayerPawn=" .. tostring(PlayerPawn == OtherActor))
		if PlayerPawn == OtherActor then
			ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】分支: OtherActor是本地PlayerPawn，客户端兜底创建UI")
			local bOk, ErrorMessage = pcall(function()
				local Path = UGCGameSystem.GetUGCResourcesFullPath(WorkingUIPath)
				ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】数据: WorkingUIPath=" .. tostring(WorkingUIPath) .. ", Path=" .. tostring(Path))
				local Class = UGCObjectUtility.LoadClass(Path)
				ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】数据: Class=" .. tostring(Class) .. ", PlayerController=" .. tostring(PlayerController))
				if Class and PlayerController then
					if WorkingBtn then
						ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】分支: 已存在WorkingBtn，先隐藏并销毁旧实例")
						UGCWidgetManagerSystem.HideWidget(WorkingBtn)
						UGCWidgetManagerSystem.DestroyWidget(WorkingBtn)
						WorkingBtn = nil
					else
						ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】分支: 当前没有已缓存WorkingBtn")
					end
					WorkingBtn = UserWidget.NewWidgetObjectBP(PlayerController, Class)
					ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】数据: WorkingBtn=" .. tostring(WorkingBtn))
					if WorkingBtn then
						WorkingBtn:AddToViewport(50)
						PlayerController:SetWorkArea(self)
						ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】分支: DKDGQ UI创建并添加视口成功")
					else
						ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】错误: 无法创建DKDGQ UI实例")
					end
				else
					ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】错误: Class或PlayerController为空, Class=" .. tostring(Class) .. ", PlayerController=" .. tostring(PlayerController))
				end
			end)
			ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
			if bOk then
				ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】分支: 客户端创建DKDGQ UI流程执行成功")
			else
				ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】错误: " .. tostring(ErrorMessage))
			end
		else
			ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】分支: 客户端OtherActor不是本地PlayerPawn，不创建UI")
		end
	end
	ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】=== [进入打工区碰撞]完毕 ===")
end

function WorkingArea:Box_OnComponentEndOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex)
	ugcprint("【WorkingArea+Box_OnComponentEndOverlap】=== 开始[离开打工区碰撞] ===")
	ugcprint("【WorkingArea+Box_OnComponentEndOverlap】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", OverlappedComponent=" .. tostring(OverlappedComponent) .. ", OtherActor=" .. tostring(OtherActor) .. ", OtherComp=" .. tostring(OtherComp) .. ", OtherBodyIndex=" .. tostring(OtherBodyIndex) .. ", WorkingBtn=" .. tostring(WorkingBtn))
	if self:HasAuthority() == true then
		ugcprint("【WorkingArea+Box_OnComponentEndOverlap】分支: 服务端处理离开碰撞并通知对应客户端关闭UI")
		local bOk, ErrorMessage = pcall(function()
			local TargetPlayerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(OtherActor)
			ugcprint("【WorkingArea+Box_OnComponentEndOverlap】数据: TargetPlayerController=" .. tostring(TargetPlayerController) .. ", OtherActor=" .. tostring(OtherActor))
			if TargetPlayerController then
				ugcprint("【WorkingArea+Box_OnComponentEndOverlap】分支: 找到碰撞玩家控制器，发送ClientCloseWorkingAreaUI")
				UnrealNetwork.CallUnrealRPC(TargetPlayerController, TargetPlayerController, "FWDRPC_Call", "ClientCloseWorkingAreaUI", self)
			else
				ugcprint("【WorkingArea+Box_OnComponentEndOverlap】错误: 未找到OtherActor对应PlayerController")
			end
		end)
		ugcprint("【WorkingArea+Box_OnComponentEndOverlap】数据: 服务端bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
		if bOk then
			ugcprint("【WorkingArea+Box_OnComponentEndOverlap】分支: 服务端通知客户端关闭UI流程执行成功")
		else
			ugcprint("【WorkingArea+Box_OnComponentEndOverlap】错误: " .. tostring(ErrorMessage))
		end
	else
		ugcprint("【WorkingArea+Box_OnComponentEndOverlap】分支: 客户端处理离开打工区UI销毁")
		if WorkingBtn then
			UGCWidgetManagerSystem.HideWidget(WorkingBtn)
			UGCWidgetManagerSystem.DestroyWidget(WorkingBtn)
			WorkingBtn = nil
			ugcprint("【WorkingArea+Box_OnComponentEndOverlap】分支: WorkingBtn已隐藏并销毁")
		else
			ugcprint("【WorkingArea+Box_OnComponentEndOverlap】分支: WorkingBtn为空，无需销毁")
		end
	end
	ugcprint("【WorkingArea+Box_OnComponentEndOverlap】=== [离开打工区碰撞]完毕 ===")
end

-- [Editor Generated Lua] function define End;

return WorkingArea
