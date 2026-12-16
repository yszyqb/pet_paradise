---@class WorkingArea_18_C:StaticMeshActor
---@field Box UBoxComponent
---@field Sphere UStaticMeshComponent
---@field Level int32
---@field BaseWorkGold float
---@field BaseWorkExp float
---@field IsSupremeArea bool
---@field WorkingLevel int32
--Edit Below--
-- 【C 组·打工区 11~20】18 区绑定脚本（v5 策划 14 页）
-- 数值只认 WorkAreaConfig：BeginPlay 把配置写进 Actor，服务端 Pet:StartWork 直接读这些字段结算。
-- 蓝图实例默认值只作占位；要改数值请改 WorkAreaConfig.lua，不要改本文件。
local WorkingAreaDisplayMount = require("Script.Common.Utils.WorkingAreaDisplayMount")
local WorkDistrictDisplayRegistry = require("Script.Common.Utils.WorkDistrictDisplayRegistry")
local WorkAreaSystem = require("Script.Common.Utils.WorkAreaSystem")
local WorkingArea = {}
local WorkingBtn = nil
local WorkingUIPath = "Asset/Blueprint/Prefabs/UI/AN_DKDGQ.AN_DKDGQ_C"
local PlayerController = nil
local PlayerPawn = nil

-- 使用字符串 ID，避开历史数字 workId 冲突残留
local WORK_AREA_ID = "WorkingArea_18"
local WORK_GROUP_ID = 2
-- 与其它打工区统一高度
local WORK_UI_OFFSET = { X = 0, Y = 0, Z = 300 }

--- 确保 Actor 本体可见（ObjectPositionUI 依赖目标 Actor 不整体 Hidden）
--- @param self WorkingArea_18_C
--- @return boolean
local function EnsureActorVisibleForUI(self)
	local ok = pcall(function()
		self:SetActorHiddenInGame(false)
		if self.Sphere and self.Sphere.SetHiddenInGame then
			-- 只藏调试网格，不藏整个 Actor
			self.Sphere:SetHiddenInGame(true, true)
		end
	end)
	if not ok then
		ugcprint("【" .. WORK_AREA_ID .. "+EnsureActorVisibleForUI】错误: 设置可见性失败")
		return false
	end
	return true
end

--- 把 v5 配置写进 Actor
--- Level / WorkingLevel 是旧系统的「打工等级」门槛（= floor(等级门槛/10)+1），
--- Pet:StartWork 与 UGCPlayerController:SetWorkArea 都按这个字段比对。
--- @param self WorkingArea_18_C
--- @return boolean
local function ApplyAreaConfig(self)
	local cfg = WorkAreaSystem.GetAreaConfig(WORK_AREA_ID)
	if cfg == nil then
		ugcprint("【" .. WORK_AREA_ID .. "+ApplyAreaConfig】错误: WorkAreaConfig 缺少该区配置")
		return false
	end
	self.Level = cfg.WorkingLevelReq
	self.WorkingLevel = cfg.WorkingLevelReq
	self.BaseWorkGold = cfg.BaseGold
	self.BaseWorkExp = cfg.BaseExp
	self.IsSupremeArea = cfg.IsSupremeArea == true
	self.AreaId = cfg.AreaId
	pcall(function()
		UGCAttributeSystem.SetGameAttributeValue(self, "WorkingLevel", cfg.WorkingLevelReq)
	end)
	return true
end

--- 挂载 18 号 3DUI
--- @param self WorkingArea_18_C
--- @param force boolean|nil
--- @return boolean
local function MountWorkUI(self, force)
	EnsureActorVisibleForUI(self)
	-- 清理历史数字 key 残留
	pcall(function()
		WorkDistrictDisplayRegistry.Unregister("WorkArea_18", self)
		WorkDistrictDisplayRegistry.Unregister(18, self)
	end)
	return WorkingAreaDisplayMount.Register(self, WORK_AREA_ID, WORK_GROUP_ID, nil, WORK_UI_OFFSET, force == true)
end

function WorkingArea:ReceiveBeginPlay()
	ApplyAreaConfig(self)

	if self.Box == nil then
		ugcprint("【" .. WORK_AREA_ID .. "+ReceiveBeginPlay】错误: Box 组件缺失，无法绑定进入事件")
		return
	end

	-- 立即挂载
	MountWorkUI(self, false)

	self.Box.OnComponentBeginOverlap:Add(self.Box_OnComponentBeginOverlap, self)
	self.Box.OnComponentEndOverlap:Add(self.Box_OnComponentEndOverlap, self)

	-- 仅延迟一次：补等级字段 + 客户端本地 PC 引用；不反复 forceRemount 抖动 UI
	local DelayDelegate = ObjectExtend.CreateDelegate(self, function()
		if self.WorkingLevel == nil then
			self.WorkingLevel = WorkAreaSystem.GetWorkingLevelReq(WORK_AREA_ID)
		end
		pcall(function()
			UGCAttributeSystem.SetGameAttributeValue(self, "WorkingLevel", self.WorkingLevel)
		end)

		EnsureActorVisibleForUI(self)

		-- 仅当未挂载成功时才补挂，避免反复卸载/重挂
		if not self.WorkDistrictUIMounted or self.WorkDistrictUIInstanceIndex == nil then
			MountWorkUI(self, true)
		end

		if not self:HasAuthority() then
			PlayerController = UGCGameSystem.GetLocalPlayerController()
			if PlayerController then
				PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController)
			end
		end
	end)
	KismetSystemLibrary.K2_SetTimerDelegateForLua(DelayDelegate, self, 1.0, false)
end

function WorkingArea:ReceiveEndPlay()
	ugcprint("【" .. WORK_AREA_ID .. "+ReceiveEndPlay】=== 开始[卸载打工区3DUI] ===")
	WorkingAreaDisplayMount.Unregister(self, WORK_AREA_ID)
	if WorkingArea.SuperClass and WorkingArea.SuperClass.ReceiveEndPlay then
		WorkingArea.SuperClass.ReceiveEndPlay(self)
	end
	ugcprint("【" .. WORK_AREA_ID .. "+ReceiveEndPlay】=== [卸载打工区3DUI]完毕 ===")
end

function WorkingArea:Box_OnComponentBeginOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex, bFromSweep,
												 SweepResult)
	if self:HasAuthority() or WorkingBtn then return end
	-- 刚加载就进入区域时，延迟回调尚未获取本地角色。
	PlayerController = UGCGameSystem.GetLocalPlayerController()
	PlayerPawn = PlayerController and UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController)
	if not PlayerPawn or OtherActor ~= PlayerPawn then return end

	local Path = UGCGameSystem.GetUGCResourcesFullPath(WorkingUIPath)
	local Class = UGCObjectUtility.LoadClass(Path)
	if not Class then
		ugcprint("【" .. WORK_AREA_ID .. "+Box_OnComponentBeginOverlap】错误: 无法加载UI类: " .. tostring(Path))
		return
	end
	WorkingBtn = UserWidget.NewWidgetObjectBP(PlayerController, Class)
	if not WorkingBtn then
		ugcprint("【" .. WORK_AREA_ID .. "+Box_OnComponentBeginOverlap】错误: 无法创建打工提示UI")
		return
	end
	WorkingBtn:AddToViewport(50)
	PlayerController:SetWorkArea(self)
end

function WorkingArea:Box_OnComponentEndOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex)
	if self:HasAuthority() or OtherActor ~= PlayerPawn then return end
	if WorkingBtn then
		UGCWidgetManagerSystem.HideWidget(WorkingBtn)
		UGCWidgetManagerSystem.DestroyWidget(WorkingBtn)
		WorkingBtn = nil
	end
end

return WorkingArea
