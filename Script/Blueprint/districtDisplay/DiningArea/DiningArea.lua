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
	--[[ output log disabled ]]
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
	--[[ output log disabled ]]
	return true
end

function WorkingArea:ReceiveBeginPlay()
	--[[ output log disabled ]]
	--[[ output log disabled ]]



	EnsureActorVisibleForUI(self)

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
			end
		end
	)
	KismetSystemLibrary.K2_SetTimerDelegateForLua(DelayDelegate, self, 1.0, false)
	--[[ output log disabled ]]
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
		--[[ output log disabled ]]
	else
		return
	end
	if self:HasAuthority() == true then
	else
		-- 检查是否已满员
		local currentUsed = self.UsedNum or 0
		--[[ output log disabled ]]
		if currentUsed >= MAX_USERS then
			--[[ output log disabled ]]
			local Path = UGCGameSystem.GetUGCResourcesFullPath(TipUIPath)
			local Class = UGCObjectUtility.LoadClass(Path)
			if Class then
				TipUi = UserWidget.NewWidgetObjectBP(PlayerController, Class)
				if TipUi then
					TipUi:InitUI("已有玩家使用")
					TipUi:AddToViewport(100)
					--[[ output log disabled ]]
				else
					ugcprint("【DiningArea】错误: 无法创建提示UI")
				end
			else
				ugcprint("【DiningArea】错误: 无法加载提示UI类: " .. tostring(Path))
			end
			return
		end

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
		PlayerController:SetWorkArea(self)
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
