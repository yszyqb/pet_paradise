---@class WorkingArea_10_C:StaticMeshActor
---@field Box UBoxComponent
---@field Sphere UStaticMeshComponent
---@field Level int32
---@field BaseWorkGold float
---@field BaseWorkExp float
---@field IsSupremeArea bool
---@field WorkingLevel int32
--Edit Below--
local WorkingAreaDisplayMount = require("Script.Common.Utils.WorkingAreaDisplayMount")
local WorkDistrictDisplayRegistry = require("Script.Common.Utils.WorkDistrictDisplayRegistry")
local CareZoneSkillHelper = require("Script.Common.Utils.CareZoneSkillHelper")
local WorkingArea = {}
local WorkingUIPath = "Asset/Blueprint/Prefabs/UI/AN_DKDGQ.AN_DKDGQ_C"

-- 使用字符串 ID，避开历史数字 workId=10 冲突残留
local WORK_AREA_ID = "WorkingArea_10"
local WORK_GROUP_ID = 2
-- 与其它打工区统一高度
local WORK_UI_OFFSET = { X = 0, Y = 0, Z = 1000 }

--- 确保 Actor 本体可见（ObjectPositionUI 依赖目标 Actor 不整体 Hidden）
--- @param self WorkingArea_10_C
local function EnsureActorVisibleForUI(self)
	local ok, err = pcall(function()
		self:SetActorHiddenInGame(false)
		if self.Sphere and self.Sphere.SetHiddenInGame then
			-- 只藏调试网格，不藏整个 Actor
			self.Sphere:SetHiddenInGame(true, true)
		end
	end)
	if not ok then
		ugcprint("【WorkingArea_10+EnsureActorVisibleForUI】错误: " .. tostring(err))
		ugcprint("【WorkingArea_10+EnsureActorVisibleForUI】=== [确保Actor可见]完毕：失败 ===")
		return false
	end
	return true
end

--- 挂载 10 号 3DUI
--- @param self WorkingArea_10_C
--- @param force boolean|nil
local function MountWorkUI(self, force)
	EnsureActorVisibleForUI(self)

	-- 清理历史数字 key 残留
	pcall(function()
		WorkDistrictDisplayRegistry.Unregister("WorkArea_10", self)
		WorkDistrictDisplayRegistry.Unregister(10, self)
	end)

	local ok = WorkingAreaDisplayMount.Register(
		self,
		WORK_AREA_ID,
		WORK_GROUP_ID,
		nil,
		WORK_UI_OFFSET,
		force == true
	)

	return ok
end

function WorkingArea:ReceiveBeginPlay()
	-- 立即挂载
	MountWorkUI(self, false)

	-- 仅延迟一次：补等级字段 + 客户端本地 PC 引用；不再反复 forceRemount 抖动 UI
	local DelayDelegate = ObjectExtend.CreateDelegate(self, function()
		if self:HasAuthority() == true then
			if self.WorkingLevel == nil then
				self.WorkingLevel = 1
			end
			local okAttr, errAttr = pcall(function()
				UGCAttributeSystem.SetGameAttributeValue(self, "WorkingLevel", self.WorkingLevel)
			end)
		end
		--[[ output log disabled ]]

		EnsureActorVisibleForUI(self)

		-- 仅当未挂载成功时才补挂，避免反复卸载/重挂
		if not self.WorkDistrictUIMounted or self.WorkDistrictUIInstanceIndex == nil then
			MountWorkUI(self, true)
		end
	end)
	KismetSystemLibrary.K2_SetTimerDelegateForLua(DelayDelegate, self, 1.0, false)

	if self:HasAuthority() ~= true then
		self:StartLocalZoneSampler()
	end
end

function WorkingArea:ReceiveEndPlay()
	ugcprint("【WorkingArea_10+ReceiveEndPlay】=== 开始[卸载打工区3DUI] ===")
	self:CleanupLocalZone()
	WorkingAreaDisplayMount.Unregister(self, WORK_AREA_ID)
	if WorkingArea.SuperClass and WorkingArea.SuperClass.ReceiveEndPlay then
		WorkingArea.SuperClass.ReceiveEndPlay(self)
	end
	ugcprint("【WorkingArea_10+ReceiveEndPlay】=== [卸载打工区3DUI]完毕 ===")
end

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
			ugcprint("【WorkingArea_10】区域采样暂不可用，等待下一轮重试")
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
---@param currentController UGCPlayerController_C 当前本地玩家控制器
function WorkingArea:ShowZoneButton(currentController)
	local Path = UGCGameSystem.GetUGCResourcesFullPath(WorkingUIPath)
	local Class = UGCObjectUtility.LoadClass(Path)
	if not Class then
		self.ZoneButtonBlocked = true
		ugcprint("[UGCPlayerState] 错误: 无法加载UI类: " .. tostring(Path))
		return
	end
	local WorkingBtn = UserWidget.NewWidgetObjectBP(currentController, Class)
	if not WorkingBtn then
		self.ZoneButtonBlocked = true
		ugcprint("[WorkingArea] 错误: 无法加载PetChoice类")
		return
	end
	self.WorkingBtn = WorkingBtn
	WorkingBtn:AddToViewport(50)
	currentController:SetWorkArea(self)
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

return WorkingArea
