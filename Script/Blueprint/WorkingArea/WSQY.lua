---@class WSQY_C:StaticMeshActor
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
local WorkingArea = {} -- 喂食区域脚本对象，用于处理玩家进入区域后的按钮UI显示
local PlayerState = nil -- 本地玩家状态缓存，用于保留原脚本初始化数据
local WorkingUIPath = 'Asset/Blueprint/Prefabs/UI/AN_WSAN.AN_WSAN_C' -- 喂食区按钮UI资源路径
local AreaCareType = "Feed" -- 区域护理类型，喂食区用于恢复宠物Hunger
local AreaRideType = "" -- 区域游乐类型，喂食区不触发游乐设施

-- 与打工区一致：本体挂载 3DUI
local AREA_ID = "WSQY"
local AREA_GROUP_ID = 3
local AREA_UI_PATH = "Asset/Blueprint/Prefabs/UI/districtDisplay/Feed.Feed_C"
local AREA_UI_OFFSET = { X = 0, Y = 0, Z = 500 }

--- 确保 Actor 本体可见（ObjectPositionUI 依赖目标 Actor 不整体 Hidden）
--- @param self WSQY_C
local function EnsureActorVisibleForUI(self)
	local ok, err = pcall(function()
		self:SetActorHiddenInGame(false)
		if self.Sphere and self.Sphere.SetHiddenInGame then
			self.Sphere:SetHiddenInGame(true, true)
		end
	end)
	if not ok then
		ugcprint("【WSQY+EnsureActorVisibleForUI】错误: " .. tostring(err))
		return false
	end
	return true
end

--- 初始化喂食区等级属性、3DUI 与客户端区域采样。
---@return nil 无返回值
function WorkingArea:ReceiveBeginPlay()
	local bOk, ErrorMessage = pcall(function()
		-- 先挂 3DUI：常驻 + Z=500，不修改 UI 文本
		EnsureActorVisibleForUI(self)
		WorkingAreaDisplayMount.Register(self, AREA_ID, AREA_GROUP_ID, AREA_UI_PATH, AREA_UI_OFFSET)

		if not (UGCGameSystem and UGCGameSystem.IsServer and UGCGameSystem.IsServer()) then
			PlayerState = UGCGameSystem.GetLocalPlayerState()
		end
		if self:HasAuthority() == true then
			self.WorkingLevel = self.WorkingLevel or 1
			UGCAttributeSystem.SetGameAttributeValue(self, "WorkingLevel", self.WorkingLevel)
			-- 禁止 SetActorHiddenInGame(true)：整 Actor 隐藏会导致 3DUI 不可见
			EnsureActorVisibleForUI(self)
		else
			-- 客户端补挂（BeginPlay 时 PC 未就绪时）
			if not self.WorkDistrictUIMounted then
				WorkingAreaDisplayMount.Register(self, AREA_ID, AREA_GROUP_ID, AREA_UI_PATH, AREA_UI_OFFSET, true)
			end
		end
	end)

	ugcprint("【WSQY+ReceiveBeginPlay】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
	if not bOk then
		ugcprint("【WSQY+ReceiveBeginPlay】错误: " .. tostring(ErrorMessage))
	end

	if self:HasAuthority() ~= true then
		self:StartLocalZoneSampler()
	end
	return nil
end

function WorkingArea:ReceiveEndPlay()
	ugcprint("【WSQY+ReceiveEndPlay】=== 开始[卸载喂食区3DUI] ===")
	self:CleanupLocalZone()
	WorkingAreaDisplayMount.Unregister(self, AREA_ID)
	if WorkingArea.SuperClass and WorkingArea.SuperClass.ReceiveEndPlay then
		WorkingArea.SuperClass.ReceiveEndPlay(self)
	end
	ugcprint("【WSQY+ReceiveEndPlay】=== [卸载喂食区3DUI]完毕 ===")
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
			ugcprint("【WSQY】区域采样暂不可用，等待下一轮重试")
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

--- 打开喂食区按钮UI并写入区域上下文。
---@param playerController UGCPlayerController_C 当前本地玩家控制器
function WorkingArea:ShowZoneButton(playerController)
	local bOk, ErrorMessage = pcall(function()
		local Path = UGCGameSystem.GetUGCResourcesFullPath(WorkingUIPath)
		local Class = UGCObjectUtility.LoadClass(Path)
		if not Class then
			self.ZoneButtonBlocked = true
			ugcprint("【WSQY+ShowZoneButton】错误: 无法加载UI类: " .. tostring(Path))
			return
		end
		local WorkingBtn = UserWidget.NewWidgetObjectBP(playerController, Class)
		if not WorkingBtn then
			self.ZoneButtonBlocked = true
			ugcprint("【WSQY+ShowZoneButton】错误: WorkingBtn创建失败")
			return
		end
		self.WorkingBtn = WorkingBtn
		WorkingBtn.AreaCareType = AreaCareType
		WorkingBtn.AreaRideType = AreaRideType
		WorkingBtn:AddToViewport(50)
		playerController:SetWorkArea(self, false)
		playerController.AreaCareType = AreaCareType
		playerController.AreaRideType = AreaRideType
	end)
	if not bOk then
		self.ZoneButtonBlocked = true
		ugcprint("【WSQY+ShowZoneButton】错误: " .. tostring(ErrorMessage))
	end
end

--- 关闭本实例的喂食区按钮UI。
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
