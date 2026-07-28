---@class DiningArea_C:StaticMeshActor
---@field Scene1 USceneComponent
---@field Scene USceneComponent
---@field Box UBoxComponent
---@field Sphere UStaticMeshComponent
---@field UsedNum int32
--Edit Below--
local WorkingArea = {}
local PlayerState = nil
local WorkingBtn = nil;
local TipUi = nil;
local WorkingUITrue = true;
local TipUITrue = true;
local WorkingUIPath = 'Asset/Blueprint/Prefabs/UI/Dining/DiningAreaUI.DiningAreaUI_C' -- 用餐区按钮UI资源路径
local TipUIPath = "Asset/Blueprint/Prefabs/UI/TiShi.TiShi_C" -- 提示UI资源路径，用于"已有玩家使用"等提示
local PlayerController = nil
local PlayerPawn = nil
local AreaCareType = "Feed" -- 区域护理类型，用餐区用于宠物喂食
local AreaRideType = "" -- 区域游乐类型，用餐区无游乐设施
local MAX_USERS = 2 -- 用餐区最大同时使用人数

--- 确保 Actor 本体可见
--- @param self DiningArea_C
local function EnsureActorVisibleForUI(self)
	ugcprint("【DiningArea+EnsureActorVisibleForUI】=== 开始[确保Actor可见] ===")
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
	ugcprint("【DiningArea+EnsureActorVisibleForUI】=== [确保Actor可见]完毕：成功 ===")
	return true
end

function WorkingArea:ReceiveBeginPlay()
	ugcprint("【DiningArea+ReceiveBeginPlay】=== 开始[初始化用餐区] ===")
	ugcprint("【DiningArea+ReceiveBeginPlay】数据: self=" .. tostring(self)
		.. ", HasAuthority=" .. tostring(self:HasAuthority())
		.. ", WorkingLevel=" .. tostring(self.WorkingLevel))

	EnsureActorVisibleForUI(self)

	self.Box.OnComponentBeginOverlap:Add(self.Box_OnComponentBeginOverlap, self);
	self.Box.OnComponentEndOverlap:Add(self.Box_OnComponentEndOverlap, self);
	PlayerState = UGCGameSystem.GetLocalPlayerState()
	local DelayDelegate = ObjectExtend.CreateDelegate(self,
		function()
			if self:HasAuthority() == true then
				ugcprint("【DiningArea+ReceiveBeginPlay】分支: 服务端初始化 WorkingLevel，禁止整Actor隐藏")
				self.WorkingLevel = self.WorkingLevel or 1
				UGCAttributeSystem.SetGameAttributeValue(self, "WorkingLevel", self.WorkingLevel)
				EnsureActorVisibleForUI(self)
			else
				PlayerController = UGCGameSystem.GetLocalPlayerController();
				ugcprint("【DiningArea+ReceiveBeginPlay】数据: PlayerController=" .. tostring(PlayerController))
				PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController);
				ugcprint("【DiningArea+ReceiveBeginPlay】数据: PlayerPawn=" .. tostring(PlayerPawn))
			end
		end
	)
	KismetSystemLibrary.K2_SetTimerDelegateForLua(DelayDelegate, self, 1.0, false)
	ugcprint("【DiningArea+ReceiveBeginPlay】=== [初始化用餐区]完毕 ===")
end

function WorkingArea:ReceiveEndPlay()
	ugcprint("【DiningArea+ReceiveEndPlay】=== 开始[卸载用餐区] ===")
	if WorkingArea.SuperClass and WorkingArea.SuperClass.ReceiveEndPlay then
		WorkingArea.SuperClass.ReceiveEndPlay(self)
	end
	ugcprint("【DiningArea+ReceiveEndPlay】=== [卸载用餐区]完毕 ===")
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
		-- 检查是否已满员
		local currentUsed = self.UsedNum or 0
		ugcprint("【DiningArea】当前使用人数: " .. tostring(currentUsed) .. "/" .. tostring(MAX_USERS))
		if currentUsed >= MAX_USERS then
			ugcprint("【DiningArea】用餐区已满，显示提示UI")
			local Path = UGCGameSystem.GetUGCResourcesFullPath(TipUIPath)
			local Class = UGCObjectUtility.LoadClass(Path)
			if Class then
				TipUi = UserWidget.NewWidgetObjectBP(PlayerController, Class)
				if TipUi then
					TipUi:InitUI("已有玩家使用")
					TipUi:AddToViewport(100)
					ugcprint("【DiningArea】提示UI创建成功")
				else
					ugcprint("【DiningArea】错误: 无法创建提示UI")
				end
			else
				ugcprint("【DiningArea】错误: 无法加载提示UI类: " .. tostring(Path))
			end
			return
		end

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
			WorkingBtn = nil
		end
		if TipUi then
			UGCWidgetManagerSystem.HideWidget(TipUi)
			UGCWidgetManagerSystem.DestroyWidget(TipUi)
			TipUi = nil
		end
	end
end

-- [Editor Generated Lua] function define End;

return WorkingArea
