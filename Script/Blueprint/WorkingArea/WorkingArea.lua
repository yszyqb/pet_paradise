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
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	self.Box.OnComponentBeginOverlap:Add(self.Box_OnComponentBeginOverlap, self);
	self.Box.OnComponentEndOverlap:Add(self.Box_OnComponentEndOverlap, self);
	PlayerState = UGCGameSystem.GetLocalPlayerState()
	local DelayDelegate = ObjectExtend.CreateDelegate(self,
		function()
			--[[ output log disabled ]]
			--[[ output log disabled ]]
			--   ugcprint("WorkingArea:ReceiveBeginPlay"..tostring(self))
			--   ugcprint("WorkingArea:ReceiveBeginPlay WorkGold"..tostring(UGCAttributeSystem.GetGameAttributeValue(self, "BaseWorkGold")))
			--   UGCGameSystem.SendModeCustomEvent( "WorkGold", self, self)
			--   ugcprint("WorkGold")
			if self:HasAuthority() == true then
				--[[ output log disabled ]]
				UGCAttributeSystem.SetGameAttributeValue(self, "WorkingLevel", 1)
				self:SetActorHiddenInGame(true)
				self.SelfPetCount = 0
				--[[ output log disabled ]]
			else
				--[[ output log disabled ]]
				PlayerController = UGCGameSystem.GetLocalPlayerController();
				PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController);
				--[[ output log disabled ]]
			end
			--[[ output log disabled ]]
		end
	)
	KismetSystemLibrary.K2_SetTimerDelegateForLua(DelayDelegate, self, 5, false)
	--[[ output log disabled ]]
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
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	if self:HasAuthority() == true then
		--[[ output log disabled ]]
		local bOk, ErrorMessage = pcall(function()
			local TargetPlayerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(OtherActor)
			--[[ output log disabled ]]
			if TargetPlayerController then
				--[[ output log disabled ]]
				UnrealNetwork.CallUnrealRPC(TargetPlayerController, TargetPlayerController, "FWDRPC_Call", "ClientOpenWorkingAreaUI", self, WorkingUIPath)
			else
				ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】错误: 未找到OtherActor对应PlayerController")
			end
		end)
		ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】数据: 服务端bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
		if bOk then
			--[[ output log disabled ]]
		else
			ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】错误: " .. tostring(ErrorMessage))
		end
	else
		--[[ output log disabled ]]
		PlayerController = UGCGameSystem.GetLocalPlayerController()
		PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController)
		--[[ output log disabled ]]
		if PlayerPawn == OtherActor then
			--[[ output log disabled ]]
			local bOk, ErrorMessage = pcall(function()
				local Path = UGCGameSystem.GetUGCResourcesFullPath(WorkingUIPath)
				--[[ output log disabled ]]
				local Class = UGCObjectUtility.LoadClass(Path)
				--[[ output log disabled ]]
				if Class and PlayerController then
					if WorkingBtn then
						--[[ output log disabled ]]
						UGCWidgetManagerSystem.HideWidget(WorkingBtn)
						UGCWidgetManagerSystem.DestroyWidget(WorkingBtn)
						WorkingBtn = nil
					else
						--[[ output log disabled ]]
					end
					WorkingBtn = UserWidget.NewWidgetObjectBP(PlayerController, Class)
					--[[ output log disabled ]]
					if WorkingBtn then
						WorkingBtn:AddToViewport(50)
						PlayerController:SetWorkArea(self)
						--[[ output log disabled ]]
					else
						ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】错误: 无法创建DKDGQ UI实例")
					end
				else
					ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】错误: Class或PlayerController为空, Class=" .. tostring(Class) .. ", PlayerController=" .. tostring(PlayerController))
				end
			end)
			ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
			if bOk then
				--[[ output log disabled ]]
			else
				ugcprint("【WorkingArea+Box_OnComponentBeginOverlap】错误: " .. tostring(ErrorMessage))
			end
		else
			--[[ output log disabled ]]
		end
	end
	--[[ output log disabled ]]
end

function WorkingArea:Box_OnComponentEndOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex)
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	if self:HasAuthority() == true then
		--[[ output log disabled ]]
		local bOk, ErrorMessage = pcall(function()
			local TargetPlayerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(OtherActor)
			--[[ output log disabled ]]
			if TargetPlayerController then
				--[[ output log disabled ]]
				UnrealNetwork.CallUnrealRPC(TargetPlayerController, TargetPlayerController, "FWDRPC_Call", "ClientCloseWorkingAreaUI", self)
			else
				ugcprint("【WorkingArea+Box_OnComponentEndOverlap】错误: 未找到OtherActor对应PlayerController")
			end
		end)
		ugcprint("【WorkingArea+Box_OnComponentEndOverlap】数据: 服务端bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
		if bOk then
			--[[ output log disabled ]]
		else
			ugcprint("【WorkingArea+Box_OnComponentEndOverlap】错误: " .. tostring(ErrorMessage))
		end
	else
		--[[ output log disabled ]]
		if WorkingBtn then
			UGCWidgetManagerSystem.HideWidget(WorkingBtn)
			UGCWidgetManagerSystem.DestroyWidget(WorkingBtn)
			WorkingBtn = nil
			--[[ output log disabled ]]
		else
			--[[ output log disabled ]]
		end
	end
	--[[ output log disabled ]]
end

-- [Editor Generated Lua] function define End;

return WorkingArea
