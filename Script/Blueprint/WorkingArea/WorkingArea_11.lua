---@class WorkingArea_11_C:StaticMeshActor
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
local PlayerController = nil
local PlayerPawn = nil

function WorkingArea:ReceiveBeginPlay()
	WorkingAreaDisplayMount.Register(self, 11, 2)
	self.Box.OnComponentBeginOverlap:Add(self.Box_OnComponentBeginOverlap, self);
	self.Box.OnComponentEndOverlap:Add(self.Box_OnComponentEndOverlap, self);
	PlayerState = UGCGameSystem.GetLocalPlayerState()
	local DelayDelegate = ObjectExtend.CreateDelegate(self,
		function()
			--   ugcprint("WorkingArea:ReceiveBeginPlay"..tostring(self))
			--   ugcprint("WorkingArea:ReceiveBeginPlay WorkGold"..tostring(UGCAttributeSystem.GetGameAttributeValue(self, "BaseWorkGold")))
			--   UGCGameSystem.SendModeCustomEvent( "WorkGold", self, self)
			--   ugcprint("WorkGold")
			if self:HasAuthority() == true then
				ugcprint("【WorkingArea_11+ReceiveBeginPlay】分支: 服务端初始化WorkingLevel并隐藏Actor")
				UGCAttributeSystem.SetGameAttributeValue(self, "WorkingLevel", 1)
				self:SetActorHiddenInGame(true)
			else
				PlayerController = UGCGameSystem.GetLocalPlayerController();
				ugcprint(tostring(PlayerController) .. "PlayerController")
				PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController);
				ugcprint(tostring(PlayerPawn) .. "PlayerPawn")
			end
		end
	)
	KismetSystemLibrary.K2_SetTimerDelegateForLua(DelayDelegate, self, 5, false)
end

--[[
function WorkingArea:ReceiveTick(DeltaTime)
    WorkingArea.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

function WorkingArea:ReceiveEndPlay()
	ugcprint("【WorkingArea+ReceiveEndPlay】=== 开始[卸载打工区3DUI] ===")
	WorkingAreaDisplayMount.Unregister(self, 11)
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
	if PlayerPawn == OtherActor then
		ugcprint("PlayerPawn is OtherActor")
	else
		return
	end
	if self:HasAuthority() == true then
	else
		local Path = UGCGameSystem.GetUGCResourcesFullPath(WorkingUIPath)
		ugcprint("ui创建前" .. Path)
		local Class = UGCObjectUtility.LoadClass(Path)
		if not Class then
			ugcprint("[UGCPlayerState] 错误: 无法加载UI类: " .. tostring(Path))
			return
		end
		WorkingBtn = UserWidget.NewWidgetObjectBP(PlayerController, Class)
		ugcprint("ui创建 " .. tostring(Path))
		WorkingBtn:AddToViewport(50)
		ugcprint("ui创建成功 " .. tostring(Path))
		PlayerController:SetWorkArea(self)
		if not WorkingBtn then
			ugcprint("[WorkingArea] 错误: 无法加载PetChoice类")
			return nil;
		end
	end
end

function WorkingArea:Box_OnComponentEndOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex)
	if self:HasAuthority() == true then
	else
		ugcprint("出")
		if WorkingBtn then
			UGCWidgetManagerSystem.HideWidget(WorkingBtn)
			UGCWidgetManagerSystem.DestroyWidget(WorkingBtn)
		end
	end
end

-- [Editor Generated Lua] function define End;

return WorkingArea
