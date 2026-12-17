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
local CareZoneSkillHelper = require("Script.Common.Utils.CareZoneSkillHelper")
local WorkingArea = {}
local PlayerState = nil
local WorkingUIPath = "Asset/Blueprint/Prefabs/UI/AN_DKDGQ.AN_DKDGQ_C" -- 进入打工区后弹出的DKDGQ提示UI资源路径

local WORK_AREA_ID = 1
local WORK_AREA_GROUP_ID = 1
local FWDRPC_NAME = "FWDRPC_Call"

--- 通知目标客户端打开打工区UI。
local function OpenWorkAreaUI(playerController, workArea)
    if not playerController then
        return
    end

    pcall(function()
        UnrealNetwork.CallUnrealRPC(
            playerController,
            playerController,
            FWDRPC_NAME,
            "ClientOpenWorkingAreaUI",
            workArea,
            WorkingUIPath
        )
    end)
end

--- 通知目标客户端关闭打工区UI。
local function CloseWorkAreaUI(playerController, workArea)
    if not playerController then
        return
    end

    pcall(function()
        UnrealNetwork.CallUnrealRPC(
            playerController,
            playerController,
            FWDRPC_NAME,
            "ClientCloseWorkingAreaUI",
            workArea
        )
    end)
end

function WorkingArea:ReceiveBeginPlay()
	WorkingAreaDisplayMount.Register(self, WORK_AREA_ID, WORK_AREA_GROUP_ID)
	if not (UGCGameSystem and UGCGameSystem.IsServer and UGCGameSystem.IsServer()) then
		PlayerState = UGCGameSystem.GetLocalPlayerState()
	end
	local DelayDelegate = ObjectExtend.CreateDelegate(self,
		function()
			if self:HasAuthority() == true then
				UGCAttributeSystem.SetGameAttributeValue(self, "WorkingLevel", 1)
				self:SetActorHiddenInGame(true)
				self.SelfPetCount = 0
			end
		end
	)
	KismetSystemLibrary.K2_SetTimerDelegateForLua(DelayDelegate, self, 5, false)

	if self:HasAuthority() == true then
		self:StartServerZoneSampler()
	end
end

function WorkingArea:ReceiveEndPlay()
	ugcprint("【WorkingArea+ReceiveEndPlay】=== 开始[卸载打工区3DUI] ===")
	self:CleanupServerZone()
	WorkingAreaDisplayMount.Unregister(self, WORK_AREA_ID)
	if WorkingArea.SuperClass and WorkingArea.SuperClass.ReceiveEndPlay then
		WorkingArea.SuperClass.ReceiveEndPlay(self)
	end
	ugcprint("【WorkingArea+ReceiveEndPlay】=== [卸载打工区3DUI]完毕 ===")
end

-- [Editor Generated Lua] function define Begin:

--- 启动服务端持续区域采样，只保留服务器采样→既有开关RPC。
function WorkingArea:StartServerZoneSampler()
	if self.ZoneSampleTimer or self.ZoneShutdown then
		return
	end

	self.ZoneHandlers = {
		Enter = function(playerController)
			OpenWorkAreaUI(playerController, self)
		end,
		Exit = function(playerController)
			CloseWorkAreaUI(playerController, self)
		end,
	}
	self.ZoneMembership = CareZoneSkillHelper.NewZoneMembership()
	self.ZoneSampleTimer = CareZoneSkillHelper.StartZoneSampler(self, function()
		self:SampleServerZone()
	end)
	self:SampleServerZone()
end

--- 服务端持续采样：成员进出时按本区域实例发开关RPC。
function WorkingArea:SampleServerZone()
	if self.ZoneShutdown or self:HasAuthority() ~= true then
		return
	end

	local actors = CareZoneSkillHelper.QueryPlayersInZone(self)
	if not actors then
		if not self.ZoneSampleWarned then
			self.ZoneSampleWarned = true
			ugcprint("【WorkingArea】区域采样暂不可用，等待下一轮重试")
		end
		return
	end

	self.ZoneSampleWarned = false
	CareZoneSkillHelper.SyncZoneMembers(self.ZoneMembership, actors, self.ZoneHandlers)
end

--- 停采样并结清本实例引用（重复销毁幂等）。
function WorkingArea:CleanupServerZone()
	if self.ZoneShutdown then
		return
	end
	self.ZoneShutdown = true

	CareZoneSkillHelper.StopZoneSampler(self, self.ZoneSampleTimer)
	self.ZoneSampleTimer = nil
	CareZoneSkillHelper.ClearZoneMembers(self.ZoneMembership, self.ZoneHandlers and self.ZoneHandlers.Exit)
	self.ZoneMembership = nil
	self.ZoneHandlers = nil
end

-- [Editor Generated Lua] function define End;

return WorkingArea
