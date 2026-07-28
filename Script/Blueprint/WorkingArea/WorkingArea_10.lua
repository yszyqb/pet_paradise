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
	ugcprint("【WorkingArea_10+EnsureActorVisibleForUI】=== 开始[确保Actor可见] ===")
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
	ugcprint("【WorkingArea_10+EnsureActorVisibleForUI】=== [确保Actor可见]完毕：成功 ===")
	return true
end

--- 挂载 10 号 3DUI
--- @param self WorkingArea_10_C
--- @param force boolean|nil
local function MountWorkUI(self, force)
	ugcprint("【WorkingArea_10+MountWorkUI】=== 开始[挂载10号3DUI] ===")
	ugcprint("【WorkingArea_10+MountWorkUI】数据: force=" .. tostring(force)
		.. ", HasAuthority=" .. tostring(self:HasAuthority())
		.. ", mounted=" .. tostring(self.WorkDistrictUIMounted)
		.. ", entryKey=" .. tostring(self.WorkDistrictUIEntryKey)
		.. ", InstanceIndex=" .. tostring(self.WorkDistrictUIInstanceIndex)
		.. ", WorkingLevel=" .. tostring(self.WorkingLevel))

	EnsureActorVisibleForUI(self)

	-- 清理历史数字 key 残留
	pcall(function()
		WorkDistrictDisplayRegistry.Unregister("WorkArea_10", self)
		WorkDistrictDisplayRegistry.Unregister(10, self)
	end)
	ugcprint("【WorkingArea_10+MountWorkUI】分支: 已清理旧数字 key 残留 WorkArea_10 / 10")

	local ok = WorkingAreaDisplayMount.Register(
		self,
		WORK_AREA_ID,
		WORK_GROUP_ID,
		nil,
		WORK_UI_OFFSET,
		force == true
	)

	ugcprint("【WorkingArea_10+MountWorkUI】数据: Register结果=" .. tostring(ok)
		.. ", entryKey=" .. tostring(self.WorkDistrictUIEntryKey)
		.. ", InstanceIndex=" .. tostring(self.WorkDistrictUIInstanceIndex))
	ugcprint("【WorkingArea_10+MountWorkUI】=== [挂载10号3DUI]完毕 ===")
	return ok
end

function WorkingArea:ReceiveBeginPlay()
	ugcprint("【WorkingArea_10+ReceiveBeginPlay】=== 开始[打工区10初始化] ===")
	ugcprint("【WorkingArea_10+ReceiveBeginPlay】数据: self=" .. tostring(self)
		.. ", HasAuthority=" .. tostring(self:HasAuthority())
		.. ", WorkingLevel字段=" .. tostring(self.WorkingLevel)
		.. ", BaseWorkExp=" .. tostring(self.BaseWorkExp)
		.. ", BaseWorkGold=" .. tostring(self.BaseWorkGold))

	-- 立即挂载
	MountWorkUI(self, false)

	self.Box.OnComponentBeginOverlap:Add(self.Box_OnComponentBeginOverlap, self)
	self.Box.OnComponentEndOverlap:Add(self.Box_OnComponentEndOverlap, self)

	-- 仅延迟一次：补等级字段 + 客户端本地 PC 引用；不再反复 forceRemount 抖动 UI
	local DelayDelegate = ObjectExtend.CreateDelegate(self, function()
		ugcprint("【WorkingArea_10+DelayInit】=== 开始[延迟初始化] ===")

		if self.WorkingLevel == nil then
			self.WorkingLevel = 1
		end
		local okAttr, errAttr = pcall(function()
			UGCAttributeSystem.SetGameAttributeValue(self, "WorkingLevel", self.WorkingLevel)
		end)
		ugcprint("【WorkingArea_10+DelayInit】数据: WorkingLevel=" .. tostring(self.WorkingLevel)
			.. ", setAttrOk=" .. tostring(okAttr) .. ", err=" .. tostring(errAttr))

		EnsureActorVisibleForUI(self)

		-- 仅当未挂载成功时才补挂，避免反复卸载/重挂
		if not self.WorkDistrictUIMounted or self.WorkDistrictUIInstanceIndex == nil then
			ugcprint("【WorkingArea_10+DelayInit】分支: 未挂载成功，补挂 3DUI")
			MountWorkUI(self, true)
		else
			ugcprint("【WorkingArea_10+DelayInit】分支: 已挂载成功，跳过重挂 InstanceIndex="
				.. tostring(self.WorkDistrictUIInstanceIndex))
		end

		if not self:HasAuthority() then
			PlayerController = UGCGameSystem.GetLocalPlayerController()
			ugcprint("【WorkingArea_10+DelayInit】数据: PlayerController=" .. tostring(PlayerController))
			if PlayerController then
				PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController)
				ugcprint("【WorkingArea_10+DelayInit】数据: PlayerPawn=" .. tostring(PlayerPawn))
			else
				ugcprint("【WorkingArea_10+DelayInit】分支: 本地 PlayerController 仍为空")
			end
		else
			ugcprint("【WorkingArea_10+DelayInit】分支: 服务端/主机，完成等级与可见性处理")
		end

		ugcprint("【WorkingArea_10+DelayInit】=== [延迟初始化]完毕 ===")
	end)
	KismetSystemLibrary.K2_SetTimerDelegateForLua(DelayDelegate, self, 1.0, false)

	ugcprint("【WorkingArea_10+ReceiveBeginPlay】=== [打工区10初始化]完毕 ===")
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
			return nil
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

return WorkingArea
