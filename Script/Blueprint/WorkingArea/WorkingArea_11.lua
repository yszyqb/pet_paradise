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
local CareZoneSkillHelper = require("Script.Common.Utils.CareZoneSkillHelper")
local WorkAreaSystem = require("Script.Common.Utils.WorkAreaSystem")
local WorkingArea = {}
local PlayerState = nil
local WorkingUIPath = "Asset/Blueprint/Prefabs/UI/AN_DKDGQ.AN_DKDGQ_C" -- 进入打工区后弹出的DKDGQ提示UI资源路径
local TipUIPath = "Asset/UI/WorkingUI/WorkingTip.WorkingTip_c"

function WorkingArea:ReceiveBeginPlay()
	local cfg = WorkAreaSystem.GetAreaConfig("WorkingArea_11")
	self.AreaId = cfg.AreaId
	self.Level = cfg.WorkingLevelReq
	self.WorkingLevel = cfg.WorkingLevelReq
	self.BaseWorkGold = cfg.BaseGold
	self.BaseWorkExp = cfg.BaseExp
	self.IsSupremeArea = cfg.IsSupremeArea == true
	if self:HasAuthority() then
		UGCAttributeSystem.SetGameAttributeValue(self, "WorkingLevel", cfg.WorkingLevelReq)
	end
	WorkingAreaDisplayMount.Register(self, 11, 2)
	PlayerState = UGCGameSystem.GetLocalPlayerState()
	local DelayDelegate = ObjectExtend.CreateDelegate(self,
		function()
			if self:HasAuthority() == true then
				UGCAttributeSystem.SetGameAttributeValue(self, "WorkingLevel", cfg.WorkingLevelReq)
				if self.Sphere then
					self.Sphere:SetHiddenInGame(true, true)
				end
			end
		end
	)
	KismetSystemLibrary.K2_SetTimerDelegateForLua(DelayDelegate, self, 5, false)

	if self:HasAuthority() ~= true then
		self:StartLocalZoneSampler()
	end
end

--[[
function WorkingArea:ReceiveTick(DeltaTime)
    WorkingArea.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

function WorkingArea:ReceiveEndPlay()
	ugcprint("【WorkingArea+ReceiveEndPlay】=== 开始[卸载打工区3DUI] ===")
	self:CleanupLocalZone()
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

-- 进入等级足够初始化展示ui，否则提示等级不足
--- 启动客户端持续区域采样。
function WorkingArea:StartLocalZoneSampler()
	if self.ZoneSampleTimer or self.ZoneShutdown then
		return
	end
	self.ZoneSampleTimer = CareZoneSkillHelper.StartZoneSampler(self, function()
		self:SampleLocalZone()
	end)
	self:SampleLocalZone()
end

--- 客户端每轮取当前本地 PC/Pawn，仅本机在盒内时打开按钮。
function WorkingArea:SampleLocalZone()
	if self.ZoneShutdown or self:HasAuthority() == true then
		return
	end

	local playerController = UGCGameSystem.GetLocalPlayerController()
	local playerPawn = nil
	if playerController then
		playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(playerController)
	end
	if not playerController or not playerPawn then
		return
	end

	local actors = CareZoneSkillHelper.QueryPlayersInZone(self)
	if not actors then
		if not self.ZoneSampleWarned then
			self.ZoneSampleWarned = true
			ugcprint("【WorkingArea_11】区域采样暂不可用，等待下一轮重试")
		end
		return
	end
	self.ZoneSampleWarned = false

	local inside = false
	for index = 1, #actors do
		if actors[index] == playerPawn then
			inside = true
			break
		end
	end

	if inside then
		if not self.WorkingBtn and not self.ZoneButtonBlocked then
			self:ShowZoneButton(playerController)
		end
	else
		self.ZoneButtonBlocked = false
		if self.WorkingBtn then
			self:HideZoneButton()
		end
	end
end

--- 打开打工区按钮UI并写入区域上下文。
---@param playerController UGCPlayerController_C 当前本地玩家控制器
function WorkingArea:ShowZoneButton(playerController)
	local Path = UGCGameSystem.GetUGCResourcesFullPath(WorkingUIPath)
	local Class = UGCObjectUtility.LoadClass(Path)
	if not Class then
		self.ZoneButtonBlocked = true
		ugcprint("[UGCPlayerState] 错误: 无法加载UI类: " .. tostring(Path))
		return
	end
	local WorkingBtn = UserWidget.NewWidgetObjectBP(playerController, Class)
	if not WorkingBtn then
		self.ZoneButtonBlocked = true
		ugcprint("[WorkingArea] 错误: 无法加载PetChoice类")
		return
	end
	self.WorkingBtn = WorkingBtn
	WorkingBtn:AddToViewport(50)
	playerController:SetWorkArea(self)
end

--- 关闭本实例的打工区按钮UI。
function WorkingArea:HideZoneButton()
	if not self.WorkingBtn then
		return
	end
	UGCWidgetManagerSystem.HideWidget(self.WorkingBtn)
	UGCWidgetManagerSystem.DestroyWidget(self.WorkingBtn)
	self.WorkingBtn = nil
end

--- 停采样并清理本实例按钮（重复销毁幂等）。
function WorkingArea:CleanupLocalZone()
	if self.ZoneShutdown then
		return
	end
	self.ZoneShutdown = true

	CareZoneSkillHelper.StopZoneSampler(self, self.ZoneSampleTimer)
	self.ZoneSampleTimer = nil
	self:HideZoneButton()
end

-- [Editor Generated Lua] function define End;

return WorkingArea
