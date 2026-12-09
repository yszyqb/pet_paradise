---@class DiningArea_C:StaticMeshActor
---@field Scene1 USceneComponent
---@field Scene USceneComponent
---@field Box UBoxComponent
---@field Sphere UStaticMeshComponent
---@field UsedNum int32
--Edit Below--
local CareZoneSkillHelper = require("Script.Common.Utils.CareZoneSkillHelper")
local WorkingArea = {}
local PlayerState = nil
local WorkingUIPath = 'Asset/Blueprint/Prefabs/UI/Dining/DiningAreaUI.DiningAreaUI_C' -- 用餐区按钮UI资源路径
local TipUIPath = "Asset/Blueprint/Prefabs/UI/TiShi.TiShi_C" -- 提示UI资源路径，用于"已有玩家使用"等提示
local AreaCareType = "Feed" -- 区域护理类型，用餐区用于宠物喂食
local AreaRideType = "" -- 区域游乐类型，用餐区无游乐设施
local MAX_USERS = 2 -- 用餐区最大同时使用人数

--- 确保 Actor 本体可见
--- @param self DiningArea_C
local function EnsureActorVisibleForUI(self)
	local ok, err = pcall(function()
		self:SetActorHiddenInGame(false)
		if self.Sphere and self.Sphere.SetHiddenInGame then
			self.Sphere:SetHiddenInGame(true, true)
		end
	end)
	if not ok then
		ugcprint("【DiningArea+EnsureActorVisibleForUI】错误: " .. tostring(err))
		return false
	end
	return true
end

function WorkingArea:ReceiveBeginPlay()
	EnsureActorVisibleForUI(self)
	PlayerState = UGCGameSystem.GetLocalPlayerState()

	local DelayDelegate = ObjectExtend.CreateDelegate(self,
		function()
			if self:HasAuthority() == true then
				self.WorkingLevel = self.WorkingLevel or 1
				UGCAttributeSystem.SetGameAttributeValue(self, "WorkingLevel", self.WorkingLevel)
				EnsureActorVisibleForUI(self)
			end
		end
	)
	KismetSystemLibrary.K2_SetTimerDelegateForLua(DelayDelegate, self, 1.0, false)

	if self:HasAuthority() ~= true then
		self:StartLocalZoneSampler()
	end
end

function WorkingArea:ReceiveEndPlay()
	ugcprint("【DiningArea+ReceiveEndPlay】=== 开始[卸载用餐区] ===")
	self:CleanupLocalZone()
	if WorkingArea.SuperClass and WorkingArea.SuperClass.ReceiveEndPlay then
		WorkingArea.SuperClass.ReceiveEndPlay(self)
	end
	ugcprint("【DiningArea+ReceiveEndPlay】=== [卸载用餐区]完毕 ===")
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

--- 客户端每轮取当前本地 PC/Pawn，仅本机在盒内时打开按钮或提示。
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
			ugcprint("【DiningArea】区域采样暂不可用，等待下一轮重试")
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
		if not self.WorkingBtn and not self.TipUi and not self.ZoneButtonBlocked then
			self:ShowZoneEntry(playerController)
		end
	else
		self.ZoneButtonBlocked = false
		self:HideZoneEntry()
	end
end

--- 进入用餐区：满员时提示，否则打开按钮UI并写入区域上下文。
---@param playerController UGCPlayerController_C 当前本地玩家控制器
function WorkingArea:ShowZoneEntry(playerController)
	-- 检查是否已满员
	local currentUsed = self.UsedNum or 0
	if currentUsed >= MAX_USERS then
		local Path = UGCGameSystem.GetUGCResourcesFullPath(TipUIPath)
		local Class = UGCObjectUtility.LoadClass(Path)
		if not Class then
			self.ZoneButtonBlocked = true
			ugcprint("【DiningArea】错误: 无法加载提示UI类: " .. tostring(Path))
			return
		end
		local TipUi = UserWidget.NewWidgetObjectBP(playerController, Class)
		if not TipUi then
			self.ZoneButtonBlocked = true
			ugcprint("【DiningArea】错误: 无法创建提示UI")
			return
		end
		self.TipUi = TipUi
		TipUi:InitUI("已有玩家使用")
		TipUi:AddToViewport(100)
		return
	end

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
	playerController:SetWorkArea(self)
	playerController.AreaCareType = AreaCareType
	playerController.AreaRideType = AreaRideType
end

--- 离开用餐区：清理本实例按钮与提示。
function WorkingArea:HideZoneEntry()
	if self.WorkingBtn then
		UGCWidgetManagerSystem.HideWidget(self.WorkingBtn)
		UGCWidgetManagerSystem.DestroyWidget(self.WorkingBtn)
		self.WorkingBtn = nil
	end
	if self.TipUi then
		UGCWidgetManagerSystem.HideWidget(self.TipUi)
		UGCWidgetManagerSystem.DestroyWidget(self.TipUi)
		self.TipUi = nil
	end
end

--- 停采样并清理本实例UI（重复销毁幂等）。
function WorkingArea:CleanupLocalZone()
	if self.ZoneShutdown then
		return
	end
	self.ZoneShutdown = true

	CareZoneSkillHelper.StopZoneSampler(self, self.ZoneSampleTimer)
	self.ZoneSampleTimer = nil
	self:HideZoneEntry()
end

-- [Editor Generated Lua] function define End;

return WorkingArea
