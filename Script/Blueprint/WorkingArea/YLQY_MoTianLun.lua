---@class YLQY_MoTianLun_C:StaticMeshActor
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
local WorkingUIPath = 'Asset/Blueprint/Prefabs/UI/AN_YLAN.AN_YLAN_C' -- 娱乐区按钮UI资源路径
local TipUIPath = "Asset/UI/WorkingUI/WorkingTip.WorkingTip_c"
local PlayerController = nil
local PlayerPawn = nil
local AreaCareType = "Play" -- 区域护理类型，娱乐区用于恢复宠物Mood
local AreaRideType = "FerrisWheel" -- 区域游乐类型，摩天轮用于触发摩天轮RPC

-- 与打工区一致：本体挂载 3DUI
local AREA_ID = "YLQY_MoTianLun"
local AREA_GROUP_ID = 3
local AREA_UI_PATH = "Asset/Blueprint/Prefabs/UI/districtDisplay/Entertainment_MTL.Entertainment_MTL_C"
local AREA_UI_OFFSET = { X = 0, Y = 0, Z = 500 }

--- 确保 Actor 本体可见
--- @param self YLQY_MoTianLun_C
local function EnsureActorVisibleForUI(self)
	ugcprint("【YLQY_MoTianLun+EnsureActorVisibleForUI】=== 开始[确保Actor可见] ===")
	local ok, err = pcall(function()
		self:SetActorHiddenInGame(false)
		if self.Sphere and self.Sphere.SetHiddenInGame then
			self.Sphere:SetHiddenInGame(true, true)
		end
	end)
	if not ok then
		ugcprint("【YLQY_MoTianLun+EnsureActorVisibleForUI】错误: " .. tostring(err))
		return false
	end
	ugcprint("【YLQY_MoTianLun+EnsureActorVisibleForUI】=== [确保Actor可见]完毕：成功 ===")
	return true
end

function WorkingArea:ReceiveBeginPlay()
	ugcprint("【YLQY_MoTianLun+ReceiveBeginPlay】=== 开始[初始化摩天轮区] ===")
	ugcprint("【YLQY_MoTianLun+ReceiveBeginPlay】数据: self=" .. tostring(self)
		.. ", HasAuthority=" .. tostring(self:HasAuthority())
		.. ", WorkingLevel=" .. tostring(self.WorkingLevel))

	EnsureActorVisibleForUI(self)
	WorkingAreaDisplayMount.Register(self, AREA_ID, AREA_GROUP_ID, AREA_UI_PATH, AREA_UI_OFFSET)

	self.Box.OnComponentBeginOverlap:Add(self.Box_OnComponentBeginOverlap, self);
	self.Box.OnComponentEndOverlap:Add(self.Box_OnComponentEndOverlap, self);
	PlayerState = UGCGameSystem.GetLocalPlayerState()
	local DelayDelegate = ObjectExtend.CreateDelegate(self,
		function()
			if self:HasAuthority() == true then
				ugcprint("【YLQY_MoTianLun+ReceiveBeginPlay】分支: 服务端初始化 WorkingLevel，禁止整Actor隐藏")
				self.WorkingLevel = self.WorkingLevel or 1
				UGCAttributeSystem.SetGameAttributeValue(self, "WorkingLevel", self.WorkingLevel)
				EnsureActorVisibleForUI(self)
			else
				PlayerController = UGCGameSystem.GetLocalPlayerController();
				ugcprint("【YLQY_MoTianLun+ReceiveBeginPlay】数据: PlayerController=" .. tostring(PlayerController))
				PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController);
				ugcprint("【YLQY_MoTianLun+ReceiveBeginPlay】数据: PlayerPawn=" .. tostring(PlayerPawn))
				if not self.WorkDistrictUIMounted then
					WorkingAreaDisplayMount.Register(self, AREA_ID, AREA_GROUP_ID, AREA_UI_PATH, AREA_UI_OFFSET, true)
				end
			end
		end
	)
	KismetSystemLibrary.K2_SetTimerDelegateForLua(DelayDelegate, self, 1.0, false)
	ugcprint("【YLQY_MoTianLun+ReceiveBeginPlay】=== [初始化摩天轮区]完毕 ===")
end

function WorkingArea:ReceiveEndPlay()
	ugcprint("【YLQY_MoTianLun+ReceiveEndPlay】=== 开始[卸载摩天轮区3DUI] ===")
	WorkingAreaDisplayMount.Unregister(self, AREA_ID)
	if WorkingArea.SuperClass and WorkingArea.SuperClass.ReceiveEndPlay then
		WorkingArea.SuperClass.ReceiveEndPlay(self)
	end
	ugcprint("【YLQY_MoTianLun+ReceiveEndPlay】=== [卸载摩天轮区3DUI]完毕 ===")
end

-- [Editor Generated Lua] function define Begin:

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
		if not WorkingBtn then
			ugcprint("[WorkingArea] 错误: 无法加载PetChoice类")
			return nil;
		end
		WorkingBtn.AreaCareType = AreaCareType
		WorkingBtn.AreaRideType = AreaRideType
		WorkingBtn:AddToViewport(50)
		ugcprint("ui创建成功 " .. tostring(Path))
		PlayerController:SetWorkArea(self)
		PlayerController.AreaCareType = AreaCareType
		PlayerController.AreaRideType = AreaRideType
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

-- [Editor Generated Lua] function define End;

return WorkingArea
