---@class GeRenXinXi_C:UUserWidget
---@field ChenHao UImage
---@field ChenHao2 UTextBlock
---@field ChenHaoJieShao UTextBlock
---@field ChenHaoZT UImage
---@field Close UButton
---@field Common_Avatar_BP Common_Avatar_BP_C
---@field Image_2090 UImage
---@field Image_2235 UImage
---@field MingChen UTextBlock
---@field PaiHangBan UImage
---@field PaiHangBanZT UImage
---@field YueKa UImage
---@field YueKaZT UImage
--Edit Below--
local GeRenXinXi = { bInitDoOnce = false } 
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）
-- 缓存的ChenHaoLuJin DataTable路径
local DataTablePath = nil

--- 从ChenHaoLuJin表中读取指定RowName的指定列字符串
---@param RowName string 行名（如 "YueKa"）
---@param ColumnKey string 列名（如 "MingChen" / "HuoQuFangFa"）
---@return string 列字符串值，未找到返回空串
local function GetTitleStringFromTable(RowName, ColumnKey)
	if not DataTablePath then return "" end
	if not RowName or not ColumnKey then return "" end
	local success, rowData = pcall(function()
		return UGCGameSystem.GetTableDataByRowName(DataTablePath, RowName)
	end)
	if not success or not rowData then return "" end
	local value = rowData[ColumnKey]
	if value then
		return tostring(value)
	end
	return ""
end

--- 立即更新本地Pawn的称号3DUI（不等RPC回环）
---@param TitleName string|nil 选中称号名，nil表示取消
local function ApplyTitleWidgetToLocalPawn(TitleName)
	local LocalPC = UGCGameSystem.GetLocalPlayerController()
	if not LocalPC then return end
	local LocalPawn = LocalPC:K2_GetPawn()
	if not LocalPawn then return end
	if not LocalPawn.SetActiveTitleWidget then return end
	if TitleName and TitleName ~= "" then
		LocalPawn:SetActiveTitleWidget(TitleName)
	else
		LocalPawn:ClearActiveTitleWidget()
	end
end


function GeRenXinXi:Construct()
	self:InitMotion()
	self:LuaInit();
	self.Close.OnReleased:Add(self.Close_OnReleased, self);
	-- 初始化头像控件：显示玩家QQ/微信头像
	local PlayerController = UGCGameSystem.GetLocalPlayerController()
	if PlayerController then
		PlayerController._rankingTitleEligibilityConfirmed = false -- 本次打开界面的排行榜资格尚未由服务端确认。
		PlayerController._rankingTitleEligible = false -- 服务端返回前默认不可选择排行榜称号。
		ugcprint("【GeRenXinXi+Construct】关键数据: 重置排行榜称号资格并请求服务端检测, PlayerController=" .. tostring(PlayerController) .. ", HasAuthority=" .. tostring(PlayerController:HasAuthority()))
		local requestOk, requestError = pcall(function() -- 打开界面时请求服务端复核排行榜资格的保护结果。
			UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "KHDRPC_Call", "ServerRPC_RequestRankingTitleEligibility")
		end)
		if not requestOk then
			ugcprint("【GeRenXinXi+Construct】错误: 排行榜称号资格检测请求发送失败, Error=" .. tostring(requestError))
		end
		local PlayerState = UGCGameSystem.GetPlayerStateByPlayerController(PlayerController)
		if PlayerState and self.Common_Avatar_BP then
			-- Style=1, UID=PlayerKey, IconURL=头像URL, Gender=性别,
			-- FrameLevel=段位, PlayerLevel=等级, IgnoreFrame=true, IsMySelf=true
			local UID = PlayerState.PlayerKey or 0
			local IconURL = PlayerState.IconURL or ""
			local Gender = PlayerState.PlatformGender or 0
			local FrameLevel = PlayerState.SegmentLevel or 0
			local PlayerLevel = PlayerState.PlayerLevel or 0
			-- ugcprint("【GeRenXinXi+Construct】初始化头像: UID=" .. tostring(UID) .. ", IconURL=" .. tostring(IconURL))
			self.Common_Avatar_BP:InitView(1, UID, IconURL, Gender, FrameLevel, PlayerLevel, true, true)
		end
	end
	
	-- 加载ChenHaoLuJin DataTable路径
	pcall(function()
		DataTablePath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Data/Table/Customized/ChenHaoLuJin.ChenHaoLuJin')
		-- ugcprint("【GeRenXinXi+Construct】DataTablePath=" .. tostring(DataTablePath))
	end)
end


-- function GeRenXinXi:Tick(MyGeometry, InDeltaTime)

-- end

-- function GeRenXinXi:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function GeRenXinXi:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.PaiHangBanZT:BindingProperty("Visibility", self.PaiHangBanZT_Visibility, self);
	self.YueKaZT:BindingProperty("Visibility", self.YueKaZT_Visibility, self);
	self.MingChen:BindingProperty("Text", self.MingChen_Text, self);
	self.ChenHao:BindingProperty("Text", self.ChenHao_Text, self);
	self.PaiHangBan.OnMouseButtonDownEvent:Bind(self.PaiHangBan_OnMouseButtonDownEvent, self);
	self.YueKa.OnMouseButtonDownEvent:Bind(self.YueKa_OnMouseButtonDownEvent, self);
	self.PaiHangBanZT:BindingProperty("Brush", self.PaiHangBanZT_Brush, self);
	self.YueKaZT:BindingProperty("Brush", self.YueKaZT_Brush, self);
	self.ChenHao2:BindingProperty("Text", self.ChenHao2_Text, self);
	self.ChenHaoJieShao:BindingProperty("Text", self.ChenHaoJieShao_Text, self);
	self.ChenHaoZT:BindingProperty("Brush", self.ChenHaoZT_Brush, self);
	self.Image_2090.OnMouseButtonDownEvent:Bind(self.Image_2090_OnMouseButtonDownEvent, self);
	self.ChenHaoZT:BindingProperty("Visibility", self.ChenHaoZT_Visibility, self);
	self.ChenHao:BindingProperty("Brush", self.ChenHao_Brush, self);
	self.ChenHao:BindingProperty("Visibility", self.ChenHao_Visibility, self);
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	
	-- [Editor Generated Lua] BindingEvent End;
end

--- PaiHangBanZT可视性绑定：排行榜未激活时显示锁定标记，已激活且选中时显示选中标记
--- 未激活(PaiHangBan=false)→可见 已激活但未选中→隐藏 已激活且选中→可见
---@param ReturnValue table 默认返回值
---@return number ESlateVisibility
function GeRenXinXi:PaiHangBanZT_Visibility(ReturnValue)
	-- ugcprint("【GeRenXinXi+PaiHangBanZT_Visibility】=== 开始[排行榜状态可视性] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		-- ugcprint("【GeRenXinXi+PaiHangBanZT_Visibility】错误: PlayerController为空")
		return ESlateVisibility.Collapsed
	end
	local PaiHangBan = PlayerController._rankingTitleEligibilityConfirmed == true and PlayerController._rankingTitleEligible == true -- 服务端已确认的排行榜称号资格。
	local SelectedTitle = _G.GlobalSelectedTitle
	-- ugcprint("【GeRenXinXi+PaiHangBanZT_Visibility】PaiHangBan=" .. tostring(PaiHangBan) .. ", SelectedTitle=" .. tostring(SelectedTitle))
	if not PaiHangBan then
		-- ugcprint("【GeRenXinXi+PaiHangBanZT_Visibility】排行榜未激活，显示(仅可见)")
		-- ugcprint("【GeRenXinXi+PaiHangBanZT_Visibility】=== [排行榜状态可视性]完毕(未激活-可见) ===")
		return ESlateVisibility.SelfHitTestInvisible
	end
	if SelectedTitle == "PaiHangBan" then
		-- ugcprint("【GeRenXinXi+PaiHangBanZT_Visibility】排行榜已激活且选中，显示(仅可见)")
		-- ugcprint("【GeRenXinXi+PaiHangBanZT_Visibility】=== [排行榜状态可视性]完毕(激活且选中-可见) ===")
		return ESlateVisibility.SelfHitTestInvisible
	else
		-- ugcprint("【GeRenXinXi+PaiHangBanZT_Visibility】排行榜已激活但未选中，隐藏")
		-- ugcprint("【GeRenXinXi+PaiHangBanZT_Visibility】=== [排行榜状态可视性]完毕(激活未选中-隐藏) ===")
		return ESlateVisibility.Collapsed
	end
end

--- YueKaZT可视性绑定：月卡未激活时显示锁定标记，已激活且选中时显示选中标记
--- 未激活(YueKa=false)→可见 已激活但未选中→隐藏 已激活且选中→可见
---@param ReturnValue table 默认返回值
---@return number ESlateVisibility
function GeRenXinXi:YueKaZT_Visibility(ReturnValue)
	-- ugcprint("【GeRenXinXi+YueKaZT_Visibility】=== 开始[月卡状态可视性] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		-- ugcprint("【GeRenXinXi+YueKaZT_Visibility】错误: PlayerController为空")
		return ESlateVisibility.Collapsed
	end
	local YueKa = PlayerController.ChenHaoShuJu.YueKa or false
	local SelectedTitle = _G.GlobalSelectedTitle
	-- ugcprint("【GeRenXinXi+YueKaZT_Visibility】YueKa=" .. tostring(YueKa) .. ", SelectedTitle=" .. tostring(SelectedTitle))
	if not YueKa then
		-- ugcprint("【GeRenXinXi+YueKaZT_Visibility】月卡未激活，显示(仅可见)")
		-- ugcprint("【GeRenXinXi+YueKaZT_Visibility】=== [月卡状态可视性]完毕(未激活-可见) ===")
		return ESlateVisibility.SelfHitTestInvisible
	end
	if SelectedTitle == "YueKa" then
		-- ugcprint("【GeRenXinXi+YueKaZT_Visibility】月卡已激活且选中，显示(仅可见)")
		-- ugcprint("【GeRenXinXi+YueKaZT_Visibility】=== [月卡状态可视性]完毕(激活且选中-可见) ===")
		return ESlateVisibility.SelfHitTestInvisible
	else
		-- ugcprint("【GeRenXinXi+YueKaZT_Visibility】月卡已激活但未选中，隐藏")
		-- ugcprint("【GeRenXinXi+YueKaZT_Visibility】=== [月卡状态可视性]完毕(激活未选中-隐藏) ===")
		return ESlateVisibility.Collapsed
	end
end

--- PaiHangBan点击事件：排行榜激活时点击可选中/取消选中当前称号
--- 参照ChenHaoXuanZhe.lua的HandleTitleClick模式
---@param MyGeometry FGeometry
---@param MouseEvent FPointerEvent
---@param ReturnValue FEventReply
function GeRenXinXi:PaiHangBan_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	-- ugcprint("【GeRenXinXi+PaiHangBan_OnMouseButtonDownEvent】=== 开始[排行榜称号点击] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		-- ugcprint("【GeRenXinXi+PaiHangBan_OnMouseButtonDownEvent】错误: PlayerController为空")
		return nil
	end
	local eligibilityConfirmed = PlayerController._rankingTitleEligibilityConfirmed == true -- 本次界面打开后的服务端检测是否已返回。
	local PaiHangBan = eligibilityConfirmed and PlayerController._rankingTitleEligible == true -- 服务端确认后可使用的排行榜称号资格。
	ugcprint("【GeRenXinXi+PaiHangBan_OnMouseButtonDownEvent】入口: self=" .. tostring(self) .. ", PlayerController=" .. tostring(PlayerController) .. ", HasAuthority=" .. tostring(PlayerController:HasAuthority()) .. ", Confirmed=" .. tostring(eligibilityConfirmed) .. ", Eligible=" .. tostring(PaiHangBan))
	-- ugcprint("【GeRenXinXi+PaiHangBan_OnMouseButtonDownEvent】PaiHangBan=" .. tostring(PaiHangBan))
	-- 不论是否激活，都记录点击的称号（供ChenHao2/ChenHaoJieShao显示）
	_G.GlobalClickedTitle = "PaiHangBan"
	if not PaiHangBan then
		ugcprint("【GeRenXinXi+PaiHangBan_OnMouseButtonDownEvent】分支: 排行榜资格未确认或玩家不是第一名，拒绝选择, Confirmed=" .. tostring(eligibilityConfirmed) .. ", Eligible=" .. tostring(PaiHangBan))
		-- ugcprint("【GeRenXinXi+PaiHangBan_OnMouseButtonDownEvent】排行榜未激活，忽略点击")
		-- ugcprint("【GeRenXinXi+PaiHangBan_OnMouseButtonDownEvent】=== [排行榜称号点击]完毕(未激活) ===")
		return nil
	end
	local CurrentSelected = _G.GlobalSelectedTitle
	-- ugcprint("【GeRenXinXi+PaiHangBan_OnMouseButtonDownEvent】当前选中=" .. tostring(CurrentSelected))
	if CurrentSelected == "PaiHangBan" then
		-- ugcprint("【GeRenXinXi+PaiHangBan_OnMouseButtonDownEvent】取消选中PaiHangBan")
		_G.GlobalSelectedTitle = nil
		-- 立即清除本地Pawn称号Widget
		ApplyTitleWidgetToLocalPawn(nil)
		if PlayerController then
			UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "KHDRPC_Call", "ServerRPC_SetSelectedChenHao", "")
		end
		if PlayerController.PlayerKey then
			_G.GlobalSelectedTitleMap = _G.GlobalSelectedTitleMap or {}
			_G.GlobalSelectedTitleMap[PlayerController.PlayerKey] = nil
		end
	else
		-- ugcprint("【GeRenXinXi+PaiHangBan_OnMouseButtonDownEvent】选中PaiHangBan")
		_G.GlobalSelectedTitle = "PaiHangBan"
		-- 立即挂载本地Pawn称号Widget
		ApplyTitleWidgetToLocalPawn("PaiHangBan")
		if PlayerController then
			UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "KHDRPC_Call", "ServerRPC_SetSelectedChenHao", "PaiHangBan")
		end
		if PlayerController.PlayerKey then
			_G.GlobalSelectedTitleMap = _G.GlobalSelectedTitleMap or {}
			_G.GlobalSelectedTitleMap[PlayerController.PlayerKey] = "PaiHangBan"
		end
	end
	-- ugcprint("【GeRenXinXi+PaiHangBan_OnMouseButtonDownEvent】=== [排行榜称号点击]完毕 ===")
	return nil
end

--- YueKa点击事件：月卡激活时点击可选中/取消选中当前称号
--- 参照ChenHaoXuanZhe.lua的HandleTitleClick模式
---@param MyGeometry FGeometry
---@param MouseEvent FPointerEvent
---@param ReturnValue FEventReply
function GeRenXinXi:YueKa_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	-- ugcprint("【GeRenXinXi+YueKa_OnMouseButtonDownEvent】=== 开始[月卡称号点击] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		-- ugcprint("【GeRenXinXi+YueKa_OnMouseButtonDownEvent】错误: PlayerController为空")
		return nil
	end
	local YueKa = PlayerController.ChenHaoShuJu.YueKa or false
	-- ugcprint("【GeRenXinXi+YueKa_OnMouseButtonDownEvent】YueKa=" .. tostring(YueKa))
	-- 不论是否激活，都记录点击的称号（供ChenHao2/ChenHaoJieShao显示）
	_G.GlobalClickedTitle = "YueKa"
	if not YueKa then
		-- ugcprint("【GeRenXinXi+YueKa_OnMouseButtonDownEvent】月卡未激活，忽略点击")
		-- ugcprint("【GeRenXinXi+YueKa_OnMouseButtonDownEvent】=== [月卡称号点击]完毕(未激活) ===")
		return nil
	end
	local CurrentSelected = _G.GlobalSelectedTitle
	-- ugcprint("【GeRenXinXi+YueKa_OnMouseButtonDownEvent】当前选中=" .. tostring(CurrentSelected))
	if CurrentSelected == "YueKa" then
		-- ugcprint("【GeRenXinXi+YueKa_OnMouseButtonDownEvent】取消选中YueKa")
		_G.GlobalSelectedTitle = nil
		-- 立即清除本地Pawn称号Widget
		ApplyTitleWidgetToLocalPawn(nil)
		if PlayerController then
			UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "KHDRPC_Call", "ServerRPC_SetSelectedChenHao", "")
		end
		if PlayerController.PlayerKey then
			_G.GlobalSelectedTitleMap = _G.GlobalSelectedTitleMap or {}
			_G.GlobalSelectedTitleMap[PlayerController.PlayerKey] = nil
		end
	else
		-- ugcprint("【GeRenXinXi+YueKa_OnMouseButtonDownEvent】选中YueKa")
		_G.GlobalSelectedTitle = "YueKa"
		-- 立即挂载本地Pawn称号Widget
		ApplyTitleWidgetToLocalPawn("YueKa")
		if PlayerController then
			UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "KHDRPC_Call", "ServerRPC_SetSelectedChenHao", "YueKa")
		end
		if PlayerController.PlayerKey then
			_G.GlobalSelectedTitleMap = _G.GlobalSelectedTitleMap or {}
			_G.GlobalSelectedTitleMap[PlayerController.PlayerKey] = "YueKa"
		end
	end
	-- ugcprint("【GeRenXinXi+YueKa_OnMouseButtonDownEvent】=== [月卡称号点击]完毕 ===")
	return nil
end

--- PaiHangBanZT笔刷绑定：未激活时显示GR6，已激活且选中时显示GR9
---@param ReturnValue table 默认返回值
---@return table Brush结构体
function GeRenXinXi:PaiHangBanZT_Brush(ReturnValue)
	-- ugcprint("【GeRenXinXi+PaiHangBanZT_Brush】=== 开始[排行榜状态笔刷] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		-- ugcprint("【GeRenXinXi+PaiHangBanZT_Brush】错误: PlayerController为空")
		return {}
	end
	local PaiHangBan = PlayerController._rankingTitleEligibilityConfirmed == true and PlayerController._rankingTitleEligible == true -- 服务端已确认的排行榜称号资格。
	local SelectedTitle = _G.GlobalSelectedTitle
	-- ugcprint("【GeRenXinXi+PaiHangBanZT_Brush】PaiHangBan=" .. tostring(PaiHangBan) .. ", SelectedTitle=" .. tostring(SelectedTitle))
	local TexturePath = nil
	if not PaiHangBan then
		TexturePath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/GeRenXianQing/GR6.GR6')
		-- ugcprint("【GeRenXinXi+PaiHangBanZT_Brush】未激活，使用GR6")
	elseif SelectedTitle == "PaiHangBan" then
		TexturePath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/GeRenXianQing/GR9.GR9')
		-- ugcprint("【GeRenXinXi+PaiHangBanZT_Brush】已激活且选中，使用GR9")
	else
		-- ugcprint("【GeRenXinXi+PaiHangBanZT_Brush】已激活但未选中，无图片")
		-- ugcprint("【GeRenXinXi+PaiHangBanZT_Brush】=== [排行榜状态笔刷]完毕(空) ===")
		return {}
	end
	local Texture = UGCObjectUtility.LoadObject(TexturePath)
	if Texture then
		local Brush = {
			ResourceObject = Texture,
			DrawAs = ESlateBrushDrawType.RoundedBox,
		}
		-- ugcprint("【GeRenXinXi+PaiHangBanZT_Brush】=== [排行榜状态笔刷]完毕(有纹理) ===")
		return Brush
	end
	-- ugcprint("【GeRenXinXi+PaiHangBanZT_Brush】错误: 纹理加载失败")
	-- ugcprint("【GeRenXinXi+PaiHangBanZT_Brush】=== [排行榜状态笔刷]完毕(失败) ===")
	return {}
end

--- YueKaZT笔刷绑定：未激活时显示GR6，已激活且选中时显示GR9
---@param ReturnValue table 默认返回值
---@return table Brush结构体
function GeRenXinXi:YueKaZT_Brush(ReturnValue)
	-- ugcprint("【GeRenXinXi+YueKaZT_Brush】=== 开始[月卡状态笔刷] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		-- ugcprint("【GeRenXinXi+YueKaZT_Brush】错误: PlayerController为空")
		return {}
	end
	-- ugcprint("【GeRenXinXi+YueKaZT_Brush】PlayerController=" .. tostring(PlayerController))
	local YueKa = PlayerController.ChenHaoShuJu.YueKa or false
	-- ugcprint("【GeRenXinXi+YueKaZT_Brush】YueKa=" .. tostring(YueKa))
	local SelectedTitle = _G.GlobalSelectedTitle
	-- ugcprint("【GeRenXinXi+YueKaZT_Brush】YueKa=" .. tostring(YueKa) .. ", SelectedTitle=" .. tostring(SelectedTitle))
	local TexturePath = nil
	if not YueKa then
		TexturePath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/GeRenXianQing/GR6.GR6')
		-- ugcprint("【GeRenXinXi+YueKaZT_Brush】未激活，使用GR6")
	elseif SelectedTitle == "YueKa" then
		TexturePath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/GeRenXianQing/GR9.GR9')
		-- ugcprint("【GeRenXinXi+YueKaZT_Brush】已激活且选中，使用GR9")
	else
		-- ugcprint("【GeRenXinXi+YueKaZT_Brush】已激活但未选中，无图片")
		-- ugcprint("【GeRenXinXi+YueKaZT_Brush】=== [月卡状态笔刷]完毕(空) ===")
		return {}
	end
	local Texture = UGCObjectUtility.LoadObject(TexturePath)
	if not Texture then
		-- ugcprint("【GeRenXinXi+YueKaZT_Brush】错误: 纹理加载失败")
		-- ugcprint("【GeRenXinXi+YueKaZT_Brush】=== [月卡状态笔刷]完毕(失败) ===")
		return {}
	end
	-- ugcprint("【GeRenXinXi+YueKaZT_Brush】=== [月卡状态笔刷]完毕 ===")
	return {
		ResourceObject = Texture,
		ImageSize = { X = 50, Y = 50 }
	}
end


--- 玩家名称绑定：获取当前玩家的游戏昵称
---@param ReturnValue table 默认返回值
---@return string 玩家昵称
function GeRenXinXi:MingChen_Text(ReturnValue)
	-- ugcprint("【GeRenXinXi+MingChen_Text】=== 开始[玩家昵称] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		-- ugcprint("【GeRenXinXi+MingChen_Text】错误: PlayerController为空")
		return ""
	end
	local PlayerPawn = PlayerController:K2_GetPawn()
	if not PlayerPawn then
		-- ugcprint("【GeRenXinXi+MingChen_Text】错误: PlayerPawn为空")
		return ""
	end
	local PlayerName = UGCPawnAttrSystem.GetPlayerName(PlayerPawn) or ""
	-- ugcprint("【GeRenXinXi+MingChen_Text】PlayerName=" .. tostring(PlayerName))
	-- ugcprint("【GeRenXinXi+MingChen_Text】=== [玩家昵称]完毕 ===")
	return PlayerName
end


--- 称号名称绑定2：从ChenHaoLuJin表读取最近点击称号的MingChen列（不论解锁状态）
---@param ReturnValue table 默认返回值
---@return string 称号名称
function GeRenXinXi:ChenHao2_Text(ReturnValue)
	-- ugcprint("【GeRenXinXi+ChenHao2_Text】=== 开始[称号名称2] ===")
	local SelectedTitle = _G.GlobalClickedTitle
	-- ugcprint("【GeRenXinXi+ChenHao2_Text】GlobalClickedTitle=" .. tostring(SelectedTitle))
	if not SelectedTitle then
		-- ugcprint("【GeRenXinXi+ChenHao2_Text】无点击过的称号，返回空")
		-- ugcprint("【GeRenXinXi+ChenHao2_Text】=== [称号名称2]完毕(空) ===")
		return ""
	end
	local result = GetTitleStringFromTable(SelectedTitle, "MingChen")
	-- ugcprint("【GeRenXinXi+ChenHao2_Text】result=" .. result)
	-- ugcprint("【GeRenXinXi+ChenHao2_Text】=== [称号名称2]完毕 ===")
	return result
end

--- 称号获取方式绑定：从ChenHaoLuJin表读取最近点击称号的HuoQuFangFa列（不论解锁状态）
---@param ReturnValue table 默认返回值
---@return string 称号获取方式描述
function GeRenXinXi:ChenHaoJieShao_Text(ReturnValue)
	-- ugcprint("【GeRenXinXi+ChenHaoJieShao_Text】=== 开始[称号获取方式] ===")
	local SelectedTitle = _G.GlobalClickedTitle
	-- ugcprint("【GeRenXinXi+ChenHaoJieShao_Text】GlobalClickedTitle=" .. tostring(SelectedTitle))
	if not SelectedTitle then
		-- ugcprint("【GeRenXinXi+ChenHaoJieShao_Text】无点击过的称号，返回空")
		-- ugcprint("【GeRenXinXi+ChenHaoJieShao_Text】=== [称号获取方式]完毕(空) ===")
		return ""
	end
	local result = GetTitleStringFromTable(SelectedTitle, "HuoQuFangFa")
	-- ugcprint("【GeRenXinXi+ChenHaoJieShao_Text】result=" .. result)
	-- ugcprint("【GeRenXinXi+ChenHaoJieShao_Text】=== [称号获取方式]完毕 ===")
	return result
end

--- ChenHaoZT笔刷绑定：点击称号时显示对应图标，已解锁→GR4，未解锁→GR5
---@param ReturnValue table 默认返回值
---@return table Brush结构体
function GeRenXinXi:ChenHaoZT_Brush(ReturnValue)
	-- ugcprint("【GeRenXinXi+ChenHaoZT_Brush】=== 开始[称号图标笔刷] ===")
	local ClickedTitle = _G.GlobalClickedTitle
	-- ugcprint("【GeRenXinXi+ChenHaoZT_Brush】GlobalClickedTitle=" .. tostring(ClickedTitle))
	if not ClickedTitle then
		-- ugcprint("【GeRenXinXi+ChenHaoZT_Brush】无点击过的称号，返回空")
		-- ugcprint("【GeRenXinXi+ChenHaoZT_Brush】=== [称号图标笔刷]完毕(无点击) ===")
		return {}
	end
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		-- ugcprint("【GeRenXinXi+ChenHaoZT_Brush】错误: PlayerController为空")
		return {}
	end
	-- 通过ChenHaoShuJu判断该称号是否已解锁
	local IsUnlocked = false
	if PlayerController.ChenHaoShuJu then
		IsUnlocked = PlayerController.ChenHaoShuJu[ClickedTitle] == true
	end
	-- ugcprint("【GeRenXinXi+ChenHaoZT_Brush】ClickedTitle=" .. ClickedTitle .. ", IsUnlocked=" .. tostring(IsUnlocked))
	local TexturePath = nil
	if IsUnlocked then
		TexturePath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/GeRenXianQing/GR4.GR4')
		-- ugcprint("【GeRenXinXi+ChenHaoZT_Brush】已解锁，使用GR4")
	else
		TexturePath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/GeRenXianQing/GR5.GR5')
		-- ugcprint("【GeRenXinXi+ChenHaoZT_Brush】未解锁，使用GR5")
	end
	local Texture = UGCObjectUtility.LoadObject(TexturePath)
	if Texture then
		local Brush = {
			ResourceObject = Texture,
			DrawAs = ESlateBrushDrawType.RoundedBox,
		}
		-- ugcprint("【GeRenXinXi+ChenHaoZT_Brush】=== [称号图标笔刷]完毕(有纹理) ===")
		return Brush
	end
	-- ugcprint("【GeRenXinXi+ChenHaoZT_Brush】错误: 纹理加载失败")
	-- ugcprint("【GeRenXinXi+ChenHaoZT_Brush】=== [称号图标笔刷]完毕(失败) ===")
	return {}
end

--- 关闭图片点击 → 隐藏并销毁当前UI
function GeRenXinXi:Image_2090_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	-- ugcprint("【GeRenXinXi+Image_2090_OnMouseButtonDownEvent】=== 开始[关闭个人信息UI] ===")
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	-- ugcprint("【GeRenXinXi+Image_2090_OnMouseButtonDownEvent】=== [关闭个人信息UI]完毕 ===")
	return nil
end

--- ChenHaoZT可视性绑定：初始隐藏，点击称号后显示
---@param ReturnValue table 默认返回值
---@return number ESlateVisibility
function GeRenXinXi:ChenHaoZT_Visibility(ReturnValue)
	-- ugcprint("【GeRenXinXi+ChenHaoZT_Visibility】=== 开始[称号图标可视性] ===")
	local ClickedTitle = _G.GlobalClickedTitle
	-- ugcprint("【GeRenXinXi+ChenHaoZT_Visibility】GlobalClickedTitle=" .. tostring(ClickedTitle))
	if ClickedTitle then
		-- ugcprint("【GeRenXinXi+ChenHaoZT_Visibility】有点击记录，显示")
		-- ugcprint("【GeRenXinXi+ChenHaoZT_Visibility】=== [称号图标可视性]完毕(显示) ===")
		return ESlateVisibility.Visible
	else
		-- ugcprint("【GeRenXinXi+ChenHaoZT_Visibility】无点击记录，隐藏")
		-- ugcprint("【GeRenXinXi+ChenHaoZT_Visibility】=== [称号图标可视性]完毕(隐藏) ===")
		return ESlateVisibility.Collapsed
	end
end

--- ChenHao图片笔刷绑定：有选中称号时显示对应表中的图片纹理，无选中时隐藏
---@param ReturnValue table 默认返回值
---@return table Brush结构体
function GeRenXinXi:ChenHao_Brush(ReturnValue)
	-- ugcprint("【GeRenXinXi+ChenHao_Brush】=== 开始[选中称号图片笔刷] ===")
	local SelectedTitle = _G.GlobalSelectedTitle
	-- ugcprint("【GeRenXinXi+ChenHao_Brush】GlobalSelectedTitle=" .. tostring(SelectedTitle))
	if not SelectedTitle then
		-- ugcprint("【GeRenXinXi+ChenHao_Brush】无选中称号，返回空")
		-- ugcprint("【GeRenXinXi+ChenHao_Brush】=== [选中称号图片笔刷]完毕(无选中) ===")
		return {}
	end
	-- 从ChenHaoLuJin表读取该称号行的MemberVar_0(UTexture)
	local Texture = nil
	pcall(function()
		local rowData = UGCGameSystem.GetTableDataByRowName(DataTablePath, SelectedTitle)
		if rowData then
			Texture = rowData.MemberVar_0
			-- ugcprint("【GeRenXinXi+ChenHao_Brush】从表读取纹理: " .. tostring(Texture))
		end
	end)
	if Texture then
		local Brush = {
			ResourceObject = Texture,
			DrawAs = ESlateBrushDrawType.RoundedBox,
		}
		-- ugcprint("【GeRenXinXi+ChenHao_Brush】=== [选中称号图片笔刷]完毕(有纹理) ===")
		return Brush
	end
	-- ugcprint("【GeRenXinXi+ChenHao_Brush】错误: 未找到对应纹理")
	-- ugcprint("【GeRenXinXi+ChenHao_Brush】=== [选中称号图片笔刷]完毕(失败) ===")
	return {}
end

--- ChenHao可视性绑定：有选中(已解锁)称号时显示，无选中时隐藏
---@param ReturnValue table 默认返回值
---@return number ESlateVisibility
function GeRenXinXi:ChenHao_Visibility(ReturnValue)
	-- ugcprint("【GeRenXinXi+ChenHao_Visibility】=== 开始[选中称号可视性] ===")
	local SelectedTitle = _G.GlobalSelectedTitle
	-- ugcprint("【GeRenXinXi+ChenHao_Visibility】GlobalSelectedTitle=" .. tostring(SelectedTitle))
	if SelectedTitle then
		-- ugcprint("【GeRenXinXi+ChenHao_Visibility】有选中称号，显示")
		-- ugcprint("【GeRenXinXi+ChenHao_Visibility】=== [选中称号可视性]完毕(显示) ===")
		return ESlateVisibility.Visible
	else
		-- ugcprint("【GeRenXinXi+ChenHao_Visibility】无选中称号，隐藏")
		-- ugcprint("【GeRenXinXi+ChenHao_Visibility】=== [选中称号可视性]完毕(隐藏) ===")
		return ESlateVisibility.Collapsed
	end
end

-- [Editor Generated Lua] function define End;
--- 关闭按钮 → 隐藏并销毁当前UI
function GeRenXinXi:Close_OnReleased()
	-- ugcprint("【GeRenXinXi+Close_OnReleased】=== 开始[关闭个人信息UI] ===")
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	-- ugcprint("【GeRenXinXi+Close_OnReleased】=== [关闭个人信息UI]完毕 ===")
	return nil
end

--- 动效初始化：面板入场缓动 + 交互反馈绑定。
--- 仅做展示层反馈：BindButton 内部用事件追加（Add）而非覆盖，不影响既有点击逻辑；
--- 面板入场只改渲染属性（缩放/透明度），不触碰任何业务数据。
function GeRenXinXi:InitMotion()
	UIMotionKit.PlayPanelOpen(self, self)
	if self.Close then
		UIMotionKit.BindButton(self, self.Close, { ExtraKey = "close" })
	end
	-- 个人信息分区错峰入场
	UIMotionKit.PlayListStagger(self, { self.ChenHao, self.PaiHangBan, self.YueKa })
end

--- 销毁时释放本界面动效句柄，避免控件销毁后 Tween 回调悬挂。
function GeRenXinXi:Destruct()
	UIMotionKit.Release(self)
end

return GeRenXinXi
