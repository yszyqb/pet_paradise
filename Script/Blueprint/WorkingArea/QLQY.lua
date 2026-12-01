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
local WorkingArea = {}
local PlayerState = nil
local WorkingBtn = nil;
local TipUi = nil;
local WorkingUITrue = true;
local TipUITrue = true;
local WorkingUIPath = 'Asset/Blueprint/Prefabs/UI/AN_QXAN.AN_QXAN_C' -- 清洗区按钮UI资源路径
local TipUIPath = "Asset/UI/WorkingUI/WorkingTip.WorkingTip_c"
local PlayerController = nil
local PlayerPawn = nil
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
	--[[ output log disabled ]]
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
	--[[ output log disabled ]]
	return true
end

function WorkingArea:ReceiveBeginPlay()
	--[[ output log disabled ]]
	--[[ output log disabled ]]



	EnsureActorVisibleForUI(self)
	WorkingAreaDisplayMount.Register(self, AREA_ID, AREA_GROUP_ID, AREA_UI_PATH, AREA_UI_OFFSET)

	self.Box.OnComponentBeginOverlap:Add(self.Box_OnComponentBeginOverlap, self);
	self.Box.OnComponentEndOverlap:Add(self.Box_OnComponentEndOverlap, self);
	PlayerState = UGCGameSystem.GetLocalPlayerState()

	local DelayDelegate = ObjectExtend.CreateDelegate(self,
		function()
			if self:HasAuthority() == true then
				--[[ output log disabled ]]
				self.WorkingLevel = self.WorkingLevel or 1
				UGCAttributeSystem.SetGameAttributeValue(self, "WorkingLevel", self.WorkingLevel)
				EnsureActorVisibleForUI(self)
			else
				PlayerController = UGCGameSystem.GetLocalPlayerController();
				--[[ output log disabled ]]
				PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController);
				--[[ output log disabled ]]
				if not self.WorkDistrictUIMounted then
					WorkingAreaDisplayMount.Register(self, AREA_ID, AREA_GROUP_ID, AREA_UI_PATH, AREA_UI_OFFSET, true)
				end
			end
		end
	)
	KismetSystemLibrary.K2_SetTimerDelegateForLua(DelayDelegate, self, 1.0, false)
	--[[ output log disabled ]]
end

function WorkingArea:ReceiveEndPlay()
	ugcprint("【QLQY+ReceiveEndPlay】=== 开始[卸载清洗区3DUI] ===")
	WorkingAreaDisplayMount.Unregister(self, AREA_ID)
	if WorkingArea.SuperClass and WorkingArea.SuperClass.ReceiveEndPlay then
		WorkingArea.SuperClass.ReceiveEndPlay(self)
	end
	ugcprint("【QLQY+ReceiveEndPlay】=== [卸载清洗区3DUI]完毕 ===")
end

-- [Editor Generated Lua] function define Begin:

-- 进入等级足够初始化展示ui，否则提示等级不足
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
		if not WorkingBtn then
			ugcprint("[WorkingArea] 错误: 无法加载PetChoice类")
			return nil;
		end
		WorkingBtn.AreaCareType = AreaCareType
		WorkingBtn.AreaRideType = AreaRideType
		WorkingBtn:AddToViewport(50)
		--[[ output log disabled ]]
		PlayerController:SetWorkArea(self, false)
		PlayerController.AreaCareType = AreaCareType
		PlayerController.AreaRideType = AreaRideType
	end
end

function WorkingArea:Box_OnComponentEndOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex)
	if self:HasAuthority() == true then
	else
		--[[ output log disabled ]]
		if WorkingBtn then
			UGCWidgetManagerSystem.HideWidget(WorkingBtn)
			UGCWidgetManagerSystem.DestroyWidget(WorkingBtn)
			-- 已销毁的实例必须置空：否则再次结束重叠时仍会对 invalid 对象调用 HideWidget/DestroyWidget，
			-- 触发 "expect UWidget, got AN_QXAN_C(invalid)" 异常。
			WorkingBtn = nil
		end
	end
end

-- [Editor Generated Lua] function define End;

return WorkingArea
