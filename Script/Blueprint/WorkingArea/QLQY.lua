---@class QLQY_C:StaticMeshActor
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
local WorkingUIPath = 'Asset/Blueprint/Prefabs/UI/AN_QXAN.AN_QXAN_C' -- 清洗区按钮UI资源路径
local AreaCareType = "Clean" -- 区域护理类型，清洗区用于恢复宠物Cleanliness
local AreaRideType = "" -- 区域游乐类型，清洗区不触发游乐设施

-- 与打工区一致：本体挂载 3DUI
local AREA_ID = "QLQY"
local AREA_GROUP_ID = 3
local AREA_UI_PATH = "Asset/Blueprint/Prefabs/UI/districtDisplay/Clean.Clean_C"
local AREA_UI_OFFSET = { X = 0, Y = 0, Z = 500 }

--- 确保 Actor 本体可见
--- @param self QLQY_C
local function EnsureActorVisibleForUI(self)
	local ok, err = pcall(function()
		self:SetActorHiddenInGame(false)
		if self.Sphere and self.Sphere.SetHiddenInGame then
			self.Sphere:SetHiddenInGame(true, true)
		end
	end)
	if not ok then
		ugcprint("【QLQY+EnsureActorVisibleForUI】错误: " .. tostring(err))
		return false
	end
	return true
end

function WorkingArea:ReceiveBeginPlay()
	EnsureActorVisibleForUI(self)
	WorkingAreaDisplayMount.Register(self, AREA_ID, AREA_GROUP_ID, AREA_UI_PATH, AREA_UI_OFFSET)

	if not (UGCGameSystem and UGCGameSystem.IsServer and UGCGameSystem.IsServer()) then
		PlayerState = UGCGameSystem.GetLocalPlayerState()
	end

	local DelayDelegate = ObjectExtend.CreateDelegate(self,
		function()
			if self:HasAuthority() == true then
				self.WorkingLevel = self.WorkingLevel or 1
				UGCAttributeSystem.SetGameAttributeValue(self, "WorkingLevel", self.WorkingLevel)
				EnsureActorVisibleForUI(self)
			else
				if not self.WorkDistrictUIMounted then
					WorkingAreaDisplayMount.Register(self, AREA_ID, AREA_GROUP_ID, AREA_UI_PATH, AREA_UI_OFFSET, true)
				end
			end
		end
	)
	KismetSystemLibrary.K2_SetTimerDelegateForLua(DelayDelegate, self, 1.0, false)

	if self:HasAuthority() ~= true then
		self:StartLocalZoneSampler()
	end
end

function WorkingArea:ReceiveEndPlay()
	ugcprint("【QLQY+ReceiveEndPlay】=== 开始[卸载清洗区3DUI] ===")
	self:CleanupLocalZone()
	WorkingAreaDisplayMount.Unregister(self, AREA_ID)
	if WorkingArea.SuperClass and WorkingArea.SuperClass.ReceiveEndPlay then
		WorkingArea.SuperClass.ReceiveEndPlay(self)
	end
	ugcprint("【QLQY+ReceiveEndPlay】=== [卸载清洗区3DUI]完毕 ===")
end

-- [Editor Generated Lua] function define Begin:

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
			ugcprint("【QLQY】区域采样暂不可用，等待下一轮重试")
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

--- 打开清洗区按钮UI并写入区域上下文。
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
	WorkingBtn.AreaCareType = AreaCareType
	WorkingBtn.AreaRideType = AreaRideType
	WorkingBtn:AddToViewport(50)
	playerController:SetWorkArea(self, false)
	playerController.AreaCareType = AreaCareType
	playerController.AreaRideType = AreaRideType
end

--- 关闭本实例的清洗区按钮UI。
function WorkingArea:HideZoneButton()
	if not self.WorkingBtn then
		return
	end
	UGCWidgetManagerSystem.HideWidget(self.WorkingBtn)
	UGCWidgetManagerSystem.DestroyWidget(self.WorkingBtn)
	-- 已销毁的实例必须置空：否则再次结束重叠时仍会对 invalid 对象调用 HideWidget/DestroyWidget，
	-- 触发 "expect UWidget, got AN_QXAN_C(invalid)" 异常。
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
