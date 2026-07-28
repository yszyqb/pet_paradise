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
local WorkingArea = {} -- 喂食区域脚本对象，用于处理玩家进入区域后的按钮UI显示
local PlayerState = nil -- 本地玩家状态缓存，用于保留原脚本初始化数据
local WorkingBtn = nil -- 当前喂食区按钮UI实例，用于离开区域时销毁
local WorkingUIPath = 'Asset/Blueprint/Prefabs/UI/AN_WSAN.AN_WSAN_C' -- 喂食区按钮UI资源路径
local PlayerController = nil -- 本地玩家控制器缓存，用于创建UI和保存区域上下文
local PlayerPawn = nil -- 本地玩家Pawn缓存，用于判断碰撞对象是否为本地玩家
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
	ugcprint("【WSQY+EnsureActorVisibleForUI】=== 开始[确保Actor可见] ===")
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
	ugcprint("【WSQY+EnsureActorVisibleForUI】=== [确保Actor可见]完毕：成功 ===")
	return true
end

--- 初始化喂食区碰撞监听并挂载 3DUI。
---@return nil 无返回值
function WorkingArea:ReceiveBeginPlay()
	ugcprint("【WSQY+ReceiveBeginPlay】=== 开始[初始化喂食区域] ===")
	ugcprint("【WSQY+ReceiveBeginPlay】数据: self=" .. tostring(self)
		.. ", HasAuthority=" .. tostring(self:HasAuthority())
		.. ", Box=" .. tostring(self.Box)
		.. ", WorkingLevel=" .. tostring(self.WorkingLevel))

	local bOk, ErrorMessage = pcall(function()
		-- 先挂 3DUI：常驻 + Z=500，不修改 UI 文本
		EnsureActorVisibleForUI(self)
		WorkingAreaDisplayMount.Register(self, AREA_ID, AREA_GROUP_ID, AREA_UI_PATH, AREA_UI_OFFSET)

		self.Box.OnComponentBeginOverlap:Add(self.Box_OnComponentBeginOverlap, self)
		self.Box.OnComponentEndOverlap:Add(self.Box_OnComponentEndOverlap, self)
		PlayerState = UGCGameSystem.GetLocalPlayerState()
		ugcprint("【WSQY+ReceiveBeginPlay】数据: PlayerState=" .. tostring(PlayerState))

		if self:HasAuthority() == true then
			ugcprint("【WSQY+ReceiveBeginPlay】分支: 服务端初始化 WorkingLevel 字段与属性")
			self.WorkingLevel = self.WorkingLevel or 1
			UGCAttributeSystem.SetGameAttributeValue(self, "WorkingLevel", self.WorkingLevel)
			-- 禁止 SetActorHiddenInGame(true)：整 Actor 隐藏会导致 3DUI 不可见
			EnsureActorVisibleForUI(self)
			ugcprint("【WSQY+ReceiveBeginPlay】数据: WorkingLevel=" .. tostring(self.WorkingLevel))
		else
			ugcprint("【WSQY+ReceiveBeginPlay】分支: 客户端缓存本地玩家控制器和Pawn")
			PlayerController = UGCGameSystem.GetLocalPlayerController()
			PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController)
			ugcprint("【WSQY+ReceiveBeginPlay】数据: PlayerController=" .. tostring(PlayerController)
				.. ", PlayerPawn=" .. tostring(PlayerPawn))
			-- 客户端补挂（BeginPlay 时 PC 未就绪时）
			if not self.WorkDistrictUIMounted then
				WorkingAreaDisplayMount.Register(self, AREA_ID, AREA_GROUP_ID, AREA_UI_PATH, AREA_UI_OFFSET, true)
			end
		end
	end)

	ugcprint("【WSQY+ReceiveBeginPlay】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
	if bOk then
		ugcprint("【WSQY+ReceiveBeginPlay】分支: 初始化喂食区域成功")
	else
		ugcprint("【WSQY+ReceiveBeginPlay】错误: " .. tostring(ErrorMessage))
	end
	ugcprint("【WSQY+ReceiveBeginPlay】=== [初始化喂食区域]完毕 ===")
	return nil
end

function WorkingArea:ReceiveEndPlay()
	ugcprint("【WSQY+ReceiveEndPlay】=== 开始[卸载喂食区3DUI] ===")
	WorkingAreaDisplayMount.Unregister(self, AREA_ID)
	if WorkingArea.SuperClass and WorkingArea.SuperClass.ReceiveEndPlay then
		WorkingArea.SuperClass.ReceiveEndPlay(self)
	end
	ugcprint("【WSQY+ReceiveEndPlay】=== [卸载喂食区3DUI]完毕 ===")
end

-- [Editor Generated Lua] function define Begin:

--- 玩家进入喂食区时打开喂食按钮UI并写入区域上下文。
---@param OverlappedComponent UPrimitiveComponent 触发碰撞的区域组件
---@param OtherActor AActor 进入区域的Actor
---@param OtherComp UPrimitiveComponent 进入区域Actor的组件
---@param OtherBodyIndex int32 碰撞体索引
---@param bFromSweep bool 是否来自Sweep检测
---@param SweepResult FHitResult Sweep检测结果
---@return nil 无返回值
function WorkingArea:Box_OnComponentBeginOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex, bFromSweep, SweepResult)
	ugcprint("【WSQY+Box_OnComponentBeginOverlap】=== 开始[玩家进入喂食区域] ===")
	ugcprint("【WSQY+Box_OnComponentBeginOverlap】数据: self=" .. tostring(self)
		.. ", HasAuthority=" .. tostring(self:HasAuthority())
		.. ", OtherActor=" .. tostring(OtherActor)
		.. ", PlayerPawn=" .. tostring(PlayerPawn)
		.. ", OtherActorIsPlayerPawn=" .. tostring(PlayerPawn == OtherActor))
	local bOk, ErrorMessage = pcall(function()
		if self:HasAuthority() == true then
			ugcprint("【WSQY+Box_OnComponentBeginOverlap】分支: 服务端收到碰撞事件，不创建客户端UI")
		else
			ugcprint("【WSQY+Box_OnComponentBeginOverlap】分支: 客户端处理碰撞UI")
			if PlayerPawn == OtherActor then
				ugcprint("【WSQY+Box_OnComponentBeginOverlap】分支: 碰撞Actor是本地玩家，开始创建喂食按钮UI")
				local Path = UGCGameSystem.GetUGCResourcesFullPath(WorkingUIPath)
				ugcprint("【WSQY+Box_OnComponentBeginOverlap】数据: WorkingUIPath=" .. tostring(WorkingUIPath) .. ", FullPath=" .. tostring(Path))
				local Class = UGCObjectUtility.LoadClass(Path)
				ugcprint("【WSQY+Box_OnComponentBeginOverlap】数据: Class=" .. tostring(Class))
				if Class then
					ugcprint("【WSQY+Box_OnComponentBeginOverlap】分支: UI类加载成功，开始创建Widget")
					WorkingBtn = UserWidget.NewWidgetObjectBP(PlayerController, Class)
					ugcprint("【WSQY+Box_OnComponentBeginOverlap】数据: WorkingBtn=" .. tostring(WorkingBtn))
					if WorkingBtn then
						WorkingBtn.AreaCareType = AreaCareType
						WorkingBtn.AreaRideType = AreaRideType
						WorkingBtn:AddToViewport(50)
						PlayerController:SetWorkArea(self)
						PlayerController.AreaCareType = AreaCareType
						PlayerController.AreaRideType = AreaRideType
						ugcprint("【WSQY+Box_OnComponentBeginOverlap】分支: 喂食按钮UI创建成功并已写入区域上下文")
					else
						ugcprint("【WSQY+Box_OnComponentBeginOverlap】错误: WorkingBtn创建失败")
					end
				else
					ugcprint("【WSQY+Box_OnComponentBeginOverlap】错误: 无法加载UI类: " .. tostring(Path))
				end
			else
				ugcprint("【WSQY+Box_OnComponentBeginOverlap】分支: 碰撞Actor不是本地玩家，不创建UI")
			end
		end
	end)
	ugcprint("【WSQY+Box_OnComponentBeginOverlap】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
	if bOk then
		ugcprint("【WSQY+Box_OnComponentBeginOverlap】分支: 玩家进入喂食区域处理成功")
	else
		ugcprint("【WSQY+Box_OnComponentBeginOverlap】错误: " .. tostring(ErrorMessage))
	end
	ugcprint("【WSQY+Box_OnComponentBeginOverlap】=== [玩家进入喂食区域]完毕 ===")
	return nil
end

--- 玩家离开喂食区时关闭喂食按钮UI。
---@param OverlappedComponent UPrimitiveComponent 触发离开的区域组件
---@param OtherActor AActor 离开区域的Actor
---@param OtherComp UPrimitiveComponent 离开区域Actor的组件
---@param OtherBodyIndex int32 碰撞体索引
---@return nil 无返回值
function WorkingArea:Box_OnComponentEndOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex)
	ugcprint("【WSQY+Box_OnComponentEndOverlap】=== 开始[玩家离开喂食区域] ===")
	ugcprint("【WSQY+Box_OnComponentEndOverlap】数据: self=" .. tostring(self)
		.. ", HasAuthority=" .. tostring(self:HasAuthority())
		.. ", OtherActor=" .. tostring(OtherActor)
		.. ", PlayerPawn=" .. tostring(PlayerPawn)
		.. ", OtherActorIsPlayerPawn=" .. tostring(PlayerPawn == OtherActor)
		.. ", WorkingBtn=" .. tostring(WorkingBtn))
	local bOk, ErrorMessage = pcall(function()
		if self:HasAuthority() == true then
			ugcprint("【WSQY+Box_OnComponentEndOverlap】分支: 服务端收到离开事件，不处理客户端UI")
		else
			ugcprint("【WSQY+Box_OnComponentEndOverlap】分支: 客户端处理离开区域UI清理")
			if PlayerPawn == OtherActor then
				ugcprint("【WSQY+Box_OnComponentEndOverlap】分支: 本地玩家离开，开始清理喂食按钮UI")
				if WorkingBtn then
					UGCWidgetManagerSystem.HideWidget(WorkingBtn)
					UGCWidgetManagerSystem.DestroyWidget(WorkingBtn)
					WorkingBtn = nil
					ugcprint("【WSQY+Box_OnComponentEndOverlap】分支: 喂食按钮UI已销毁")
				else
					ugcprint("【WSQY+Box_OnComponentEndOverlap】分支: WorkingBtn为空，无需销毁")
				end
			else
				ugcprint("【WSQY+Box_OnComponentEndOverlap】分支: 离开Actor不是本地玩家，不清理UI")
			end
		end
	end)
	ugcprint("【WSQY+Box_OnComponentEndOverlap】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
	if bOk then
		ugcprint("【WSQY+Box_OnComponentEndOverlap】分支: 玩家离开喂食区域处理成功")
	else
		ugcprint("【WSQY+Box_OnComponentEndOverlap】错误: " .. tostring(ErrorMessage))
	end
	ugcprint("【WSQY+Box_OnComponentEndOverlap】=== [玩家离开喂食区域]完毕 ===")
	return nil
end

-- [Editor Generated Lua] function define End;

return WorkingArea
