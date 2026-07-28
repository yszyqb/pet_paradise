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
local WorkingArea = {}
local WorkingBtn = nil
local WorkingUIPath = "Asset/Blueprint/Prefabs/UI/AN_DKDGQ.AN_DKDGQ_C"
local PlayerController = nil
local PlayerPawn = nil

-- 使用字符串 ID，避开历史数字 workId=10 冲突残留
local WORK_AREA_ID = "WorkingArea_10"
local WORK_GROUP_ID = 2
-- 与其它打工区统一高度
local WORK_UI_OFFSET = { X = 0, Y = 0, Z = 1000 }

--- 确保 Actor 本体可见（ObjectPositionUI 依赖目标 Actor 不整体 Hidden）
--- @param self WorkingArea_10_C
local function EnsureActorVisibleForUI(self)
	--[[ output log disabled ]]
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
	--[[ output log disabled ]]
	return true
end

--- 挂载 10 号 3DUI
--- @param self WorkingArea_10_C
--- @param force boolean|nil
local function MountWorkUI(self, force)
	--[[ output log disabled ]]
	--[[ output log disabled ]]






	EnsureActorVisibleForUI(self)

	-- 清理历史数字 key 残留
	pcall(function()
		WorkDistrictDisplayRegistry.Unregister("WorkArea_10", self)
		WorkDistrictDisplayRegistry.Unregister(10, self)
	end)
	--[[ output log disabled ]]

	local ok = WorkingAreaDisplayMount.Register(
		self,
		WORK_AREA_ID,
		WORK_GROUP_ID,
		nil,
		WORK_UI_OFFSET,
		force == true
	)

	--[[ output log disabled ]]


	--[[ output log disabled ]]
	return ok
end

function WorkingArea:ReceiveBeginPlay()
	--[[ output log disabled ]]
	--[[ output log disabled ]]





	-- 立即挂载
	MountWorkUI(self, false)

	self.Box.OnComponentBeginOverlap:Add(self.Box_OnComponentBeginOverlap, self)
	self.Box.OnComponentEndOverlap:Add(self.Box_OnComponentEndOverlap, self)

	-- 仅延迟一次：补等级字段 + 客户端本地 PC 引用；不再反复 forceRemount 抖动 UI
	local DelayDelegate = ObjectExtend.CreateDelegate(self, function()
		--[[ output log disabled ]]

		if self.WorkingLevel == nil then
			self.WorkingLevel = 1
		end
		local okAttr, errAttr = pcall(function()
			UGCAttributeSystem.SetGameAttributeValue(self, "WorkingLevel", self.WorkingLevel)
		end)
		--[[ output log disabled ]]


		EnsureActorVisibleForUI(self)

		-- 仅当未挂载成功时才补挂，避免反复卸载/重挂
		if not self.WorkDistrictUIMounted or self.WorkDistrictUIInstanceIndex == nil then
			--[[ output log disabled ]]
			MountWorkUI(self, true)
		else
			--[[ output log disabled ]]

		end

		if not self:HasAuthority() then
			PlayerController = UGCGameSystem.GetLocalPlayerController()
			--[[ output log disabled ]]
			if PlayerController then
				PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController)
				--[[ output log disabled ]]
			else
				--[[ output log disabled ]]
			end
		else
			--[[ output log disabled ]]
		end

		--[[ output log disabled ]]
	end)
	KismetSystemLibrary.K2_SetTimerDelegateForLua(DelayDelegate, self, 1.0, false)

	--[[ output log disabled ]]
end

function WorkingArea:ReceiveEndPlay()
	ugcprint("【WorkingArea_10+ReceiveEndPlay】=== 开始[卸载打工区3DUI] ===")
	WorkingAreaDisplayMount.Unregister(self, WORK_AREA_ID)
	if WorkingArea.SuperClass and WorkingArea.SuperClass.ReceiveEndPlay then
		WorkingArea.SuperClass.ReceiveEndPlay(self)
	end
	ugcprint("【WorkingArea_10+ReceiveEndPlay】=== [卸载打工区3DUI]完毕 ===")
end

function WorkingArea:Box_OnComponentBeginOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex, bFromSweep,
												 SweepResult)
	if PlayerPawn == OtherActor then
		--[[ output log disabled ]]
	else
		return
	end
	if self:HasAuthority() == true then
	else
		local Path = UGCGameSystem.GetUGCResourcesFullPath(WorkingUIPath)
		--[[ output log disabled ]]
		local Class = UGCObjectUtility.LoadClass(Path)
		if not Class then
			ugcprint("[UGCPlayerState] 错误: 无法加载UI类: " .. tostring(Path))
			return
		end
		WorkingBtn = UserWidget.NewWidgetObjectBP(PlayerController, Class)
		--[[ output log disabled ]]
		WorkingBtn:AddToViewport(50)
		--[[ output log disabled ]]
		PlayerController:SetWorkArea(self)
		if not WorkingBtn then
			ugcprint("[WorkingArea] 错误: 无法加载PetChoice类")
			return nil
		end
	end
end

function WorkingArea:Box_OnComponentEndOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex)
	if self:HasAuthority() == true then
	else
		--[[ output log disabled ]]
		if WorkingBtn then
			UGCWidgetManagerSystem.HideWidget(WorkingBtn)
			UGCWidgetManagerSystem.DestroyWidget(WorkingBtn)
		end
	end
end

return WorkingArea
