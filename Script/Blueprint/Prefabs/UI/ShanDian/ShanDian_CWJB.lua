---@class ShanDian_CWJB_C:UUserWidget
---@field Button_78 UButton
---@field Button_201 UButton
---@field ChonWuButton_69 UButton
---@field DaoJuButton_172 UButton
---@field DJCWD UImage
---@field FuLiButton_173 UButton
---@field GJCWD UImage
---@field Image_55 UImage
---@field Image_84 UImage
---@field Image_92 UImage
---@field Image_98 UImage
---@field Image_99 UImage
---@field Image_106 UImage
---@field Image_206 UImage
---@field Image_207 UImage
---@field Image_323 UImage
---@field Image_406 UImage
---@field Image_686 UImage
---@field JiaGe_JingBi JiaGe_JingBi_C
---@field JiaGe_JingBi_117 JiaGe_JingBi_C
---@field JiaGe_JingBi_167 JiaGe_JingBi_C
---@field JinBi UTextBlock
---@field LvZhuoBi UTextBlock
---@field TextBlock_112 UTextBlock
---@field TextBlock_114 UTextBlock
---@field ZJCWD UImage
--Edit Below--
local WidgetLayoutHelper = require("Script.Common.Utils.WidgetLayoutHelper") -- 主界面布局统一切换器（幂等 + 失败重试 + 延迟兜底）
---@class ShanDian_CWJB_C:UUserWidget
---@field Button_78 UButton
---@field Button_201 UButton
---@field ChonWuButton_69 UButton
---@field CSCWD UImage
---@field DaoJuButton_172 UButton
---@field DJCWD UImage
---@field FuLiButton_173 UButton
---@field GJCWD UImage
---@field Image_84 UImage
---@field Image_92 UImage
---@field Image_97 UImage
---@field Image_98 UImage
---@field Image_99 UImage
---@field Image_106 UImage
---@field Image_206 UImage
---@field Image_207 UImage
---@field Image_323 UImage
---@field Image_406 UImage
---@field Image_686 UImage
---@field JiaGe_JingBi JiaGe_JingBi_C
---@field JiaGe_JingBi_117 JiaGe_JingBi_C
---@field JiaGe_JingBi_167 JiaGe_JingBi_C
---@field JiaGe_JingBi_273 JiaGe_JingBi_C
---@field JinBi UTextBlock
---@field LvZhuoBi UTextBlock
---@field TextBlock_112 UTextBlock
---@field TextBlock_114 UTextBlock
---@field ZJCWD UImage
local ShanDian_CWJB = { bInitDoOnce = false }
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）
local CurrencyFormatter = require("Script.Common.Utils.CurrencyFormatter")
local UGCEventSystem = require("Script.Common.Utils.UGCEventSystem")

local function GetPetEggPurchaseFlags(self)
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		return 0
	end
	return tonumber(PlayerController._petEggPurchaseFlags)
		or (PlayerController.CoinShop and tonumber(PlayerController.CoinShop.DJJYK))
		or 0
end

function ShanDian_CWJB:Construct()
	self:InitMotion()
    self.ChonWuButton_69.OnClicked:Add(self.ChonWuButton_69_OnClicked, self);
	self.DaoJuButton_172.OnClicked:Add(self.DaoJuButton_172_OnClicked, self);
	self.FuLiButton_173.OnClicked:Add(self.FuLiButton_173_OnClicked, self);
	self.Button_201.OnReleased:Add(self.Button_201_OnReleased, self);
	-- 切换到商店主界面布局
	local ShopLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C')
	WidgetLayoutHelper.SetLayout(ShopLayoutPath)
	self:LuaInit();
end
function ShanDian_CWJB:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.JinBi:BindingProperty("Text", self.JinBi_Text, self);
	self.LvZhuoBi:BindingProperty("Text", self.LvZhuoBi_Text, self);
    self.Image_686.OnMouseButtonDownEvent:Bind(self.Image_686_OnMouseButtonDownEvent, self);
	self.DJCWD.OnMouseButtonDownEvent:Bind(self.DJCWD_OnMouseButtonDownEvent, self);
	self.ZJCWD.OnMouseButtonDownEvent:Bind(self.ZJCWD_OnMouseButtonDownEvent, self);
	self.GJCWD.OnMouseButtonDownEvent:Bind(self.GJCWD_OnMouseButtonDownEvent, self);
	-- CSCWD is not present in the current coin-pet blueprint; keep this optional for older layouts.
	if self.CSCWD then
		self.CSCWD.OnMouseButtonDownEvent:Bind(self.CSCWD_OnMouseButtonDownEvent, self);
	end
	self.Image_206.OnMouseButtonDownEvent:Bind(self.Image_206_OnMouseButtonDownEvent, self);
	self.Image_207.OnMouseButtonDownEvent:Bind(self.Image_207_OnMouseButtonDownEvent, self);
	self.TextBlock_112:BindingProperty("Text", self.TextBlock_112_Text, self);
	self.TextBlock_114:BindingProperty("Text", self.TextBlock_114_Text, self);
	-- [Editor Generated Lua] BindingProperty End;

	UGCEventSystem:AddListener("PetEggPurchaseFlagsUpdated", self.OnPetEggPurchaseFlagsUpdated, self);
	
	-- [Editor Generated Lua] BindingEvent Begin:
	
	
	-- [Editor Generated Lua] BindingEvent End;
end

--- 购买标记同步后刷新宠物蛋限购价格文本。
---@param purchaseFlags number 客户端最新购买标记位
function ShanDian_CWJB:OnPetEggPurchaseFlagsUpdated(purchaseFlags)
	local refreshOk, refreshError = pcall(function()
		if self.TextBlock_112 then
			self.TextBlock_112:SetText(self:TextBlock_112_Text(nil))
		end
		if self.TextBlock_114 then
			self.TextBlock_114:SetText(self:TextBlock_114_Text(nil))
		end
	end)
	if not refreshOk then
		ugcprint("【ShanDian_CWJB+OnPetEggPurchaseFlagsUpdated】错误: 刷新宠物蛋限购文本失败, Error=" .. tostring(refreshError))
	end
end

function ShanDian_CWJB:Destruct()
	UIMotionKit.Release(self)
	UGCEventSystem:RemoveListener("PetEggPurchaseFlagsUpdated", self.OnPetEggPurchaseFlagsUpdated, self)
end
-- 获取玩家金币属性值
function ShanDian_CWJB:JinBi_Text(ReturnValue)
	local ugcprint = LimitedLog.CreatePrinter(self, "JinBi_Text") -- 当前文本返回日志共计最多输出三条
	-- ugcprint("【ShanDian_CWJB+JinBi_Text】=== 开始[读取金币属性] ===")
	local Gold = 0
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local PlayerPawn = PlayerController:K2_GetPawn()
		if PlayerPawn then
			Gold = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "Gold") or 0
		end
	end
	-- ugcprint("【ShanDian_CWJB+JinBi_Text】Gold=" .. tostring(Gold))
	local GoldText = CurrencyFormatter.FormatGold(Gold)
	--[[ output log disabled ]]
	-- ugcprint("【ShanDian_CWJB+JinBi_Text】=== [读取金币属性]完毕 ===")
	return GoldText
end
-- 获取玩家绿洲币数量（UGCCommoditySystem.GetTicket）
function ShanDian_CWJB:LvZhuoBi_Text(ReturnValue)
	local ugcprint = LimitedLog.CreatePrinter(self, "LvZhuoBi_Text") -- 当前文本返回日志共计最多输出三条
	-- ugcprint("【ShanDian_CWJB+LvZhuoBi_Text】=== 开始[读取绿洲币] ===")
	local Ticket = 0
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local PlayerKey = PlayerController.PlayerKey
		if PlayerKey then
			Ticket = UGCCommoditySystem.GetTicket(PlayerKey) or 0
			-- ugcprint("【ShanDian_CWJB+LvZhuoBi_Text】PlayerKey=" .. tostring(PlayerKey) .. ", 绿洲币=" .. tostring(Ticket))
		else
			ugcprint("【ShanDian_CWJB+LvZhuoBi_Text】警告: PlayerKey为空")
		end
	else
		ugcprint("【ShanDian_CWJB+LvZhuoBi_Text】警告: PlayerController为空")
	end
	-- ugcprint("【ShanDian_CWJB+LvZhuoBi_Text】=== [读取绿洲币]完毕 ===")
	return tostring(Ticket)
end
-- 宠物按钮（已在当前页，不跳转）
function ShanDian_CWJB:ChonWuButton_69_OnClicked()
	--[[ output log disabled ]]
	return nil
end
-- 道具按钮 → 跳转道具页 ShanDian_CWJB
function ShanDian_CWJB:DaoJuButton_172_OnClicked()
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【ShanDian_CWJB+DaoJuButton_172_OnClicked】错误: PlayerController为空")
		return nil
	end
	local DJClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_DJJB.ShanDian_DJJB_C'))
	if not DJClass then
		ugcprint("【ShanDian_CWJB+DaoJuButton_172_OnClicked】错误: 无法加载ShanDian_DJJB类")
		return nil
	end
	local DJUI = UserWidget.NewWidgetObjectBP(PlayerController, DJClass)
	if not DJUI then
		ugcprint("【ShanDian_CWJB+DaoJuButton_172_OnClicked】错误: 无法创建ShanDian_DJJB实例")
		return nil  
	end
	DJUI:AddToViewport(500)
	--[[ output log disabled ]]
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	--[[ output log disabled ]]
	return nil
end
-- 福利按钮 → 跳转福利页 ShanDian_FL
function ShanDian_CWJB:FuLiButton_173_OnClicked()
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【ShanDian_CWJB+FuLiButton_173_OnClicked】错误: PlayerController为空")
		return nil
	end
	local FLClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_FL.ShanDian_FL_C'))
	if not FLClass then
		ugcprint("【ShanDian_CWJB+FuLiButton_173_OnClicked】错误: 无法加载ShanDian_FL类")
		return nil
	end
	local FLUI = UserWidget.NewWidgetObjectBP(PlayerController, FLClass)
	if not FLUI then
		ugcprint("【ShanDian_CWJB+FuLiButton_173_OnClicked】错误: 无法创建ShanDian_FL实例")
		return nil
	end
	FLUI:AddToViewport(500)
	--[[ output log disabled ]]
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	--[[ output log disabled ]]
	return nil
end
--- 关闭按钮 → 隐藏并销毁当前UI，恢复默认主界面布局
function ShanDian_CWJB:Image_686_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【ShanDian_CWJB+Image_686_OnMouseButtonDownEvent】=== 开始[关闭当前UI] ===")
	-- 恢复默认主界面布局
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	WidgetLayoutHelper.SetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【ShanDian_CWJB+Image_686_OnMouseButtonDownEvent】=== [关闭当前UI]完毕 ===")
	return nil
end
-- function ShanDian_CWJB:Tick(MyGeometry, InDeltaTime)
-- end
-- function ShanDian_CWJB:Destruct()
-- end
-- [Editor Generated Lua] function define Begin:
--- Button_201 → 跳转到下一页 ShanDian_DJ_2
function ShanDian_CWJB:Button_201_OnReleased()
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【ShanDian_CWJB+Button_201_OnReleased】错误: PlayerController为空")
		return nil
	end
	local NextClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_DJ_2.ShanDian_DJ_2_C'))
	if not NextClass then
		ugcprint("【ShanDian_CWJB+Button_201_OnReleased】错误: 无法加载ShanDian_DJ_2类")
		return nil
	end
	local NextUI = UserWidget.NewWidgetObjectBP(PlayerController, NextClass)
	if not NextUI then
		ugcprint("【ShanDian_CWJB+Button_201_OnReleased】错误: 无法创建ShanDian_DJ_2实例")
		return nil
	end
	NextUI:AddToViewport(500)
	--[[ output log disabled ]]
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	--[[ output log disabled ]]
	return nil
end
--- 打开确认购买UI并加载商品数据（作为DJLZB的子UI）
---@param RowName string 商品行名
local function OpenQueRenUI(self, RowName)
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	--[[ output log disabled ]]
	if not PlayerController then
		ugcprint("【ShanDian_CWJB+OpenQueRenUI】错误: PlayerController为空")
		return
	end
	local QueRenClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/QueRen/QueRenCWJB.QueRenCWJB_C'))
	if not QueRenClass then
		ugcprint("【ShanDian_CWJB+OpenQueRenUI】错误: 无法加载QueRenCWJB类")
		return
	end
	local QueRenUI = UserWidget.NewWidgetObjectBP(PlayerController, QueRenClass)
	if not QueRenUI then
		ugcprint("【ShanDian_CWJB+OpenQueRenUI】错误: 无法创建QueRenCWJB实例")
		return
	end
	QueRenUI:AddToViewport(2000)
	-- 传入商品行名并加载数据
	QueRenUI:LoadProductData(RowName)
	-- 将QueRen叠加到DJLZB上面（ZOrder 2000 > DJLZB的500）
	
	--[[ output log disabled ]]
	--[[ output log disabled ]]
end
function ShanDian_CWJB:DJCWD_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	--[[ output log disabled ]]
	-- 客户端预检：DJCWD限购已购买则直接拦截
	local purchaseFlags = GetPetEggPurchaseFlags(self)
	if purchaseFlags % 2 == 1 then
		--[[ output log disabled ]]
		--[[ output log disabled ]]
		return nil;
	end
	OpenQueRenUI(self, "DJCWD")
	--[[ output log disabled ]]
	return nil;
end
function ShanDian_CWJB:ZJCWD_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	--[[ output log disabled ]]
	-- 客户端预检：ZJCWD限购已购买则直接拦截
	local purchaseFlags = GetPetEggPurchaseFlags(self)
	if math.floor(purchaseFlags / 2) % 2 == 1 then
		--[[ output log disabled ]]
		--[[ output log disabled ]]
		return nil;
	end
	OpenQueRenUI(self, "ZJCWD")
	--[[ output log disabled ]]
	return nil;
end
function ShanDian_CWJB:GJCWD_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【ShanDian_CWJB+GJCWD_OnMouseButtonDownEvent】=== 开始[打开确认购买UI] ===")
	OpenQueRenUI(self, "GJCWD")
	ugcprint("【ShanDian_CWJB+GJCWD_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")
	return nil;
end
function ShanDian_CWJB:CSCWD_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【ShanDian_CWJB+CSCWD_OnMouseButtonDownEvent】=== 开始[打开确认购买UI] ===")
	OpenQueRenUI(self, "CSCWD")
	ugcprint("【ShanDian_CWJB+CSCWD_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")	
	return nil;
end
function ShanDian_CWJB:Image_206_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	return nil;
end
function ShanDian_CWJB:Image_207_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【ShanDian_CWJB+DaoJuButton_172_OnClicked】错误: PlayerController为空")
		return nil
	end
	local DJClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_CWLZB.ShanDian_CWLZB_C'))
	if not DJClass then
		ugcprint("【ShanDian_CWJB+DaoJuButton_172_OnClicked】错误: 无法加载ShanDian_CWLZB类")
		return nil
	end
	local DJUI = UserWidget.NewWidgetObjectBP(PlayerController, DJClass)
	if not DJUI then
		ugcprint("【ShanDian_CWJB+DaoJuButton_172_OnClicked】错误: 无法创建ShanDian_CWLZB实例")
		return nil  
	end
	DJUI:AddToViewport(500)
	--[[ output log disabled ]]
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	--[[ output log disabled ]]
	return nil;
end
--- DJCWD文本绑定：检查是否已购买（CoinShop.DJJYK bit0=1），已购买则显示"已售罄"
function ShanDian_CWJB:TextBlock_112_Text(ReturnValue)
	local ugcprint = LimitedLog.CreatePrinter(self, "TextBlock_112_Text") -- 当前文本返回日志共计最多输出三条
	-- 检查DJCWD（低级宠物蛋）是否已购买限购
	local purchaseFlags = GetPetEggPurchaseFlags(self)
	if purchaseFlags % 2 == 1 then
		--[[ output log disabled ]]
		return "已售罄";
	end
	return "5000";
end

--- ZJCWD文本绑定：检查是否已购买（CoinShop.DJJYK bit1=2），已购买则显示"已售罄"
function ShanDian_CWJB:TextBlock_114_Text(ReturnValue)
	local ugcprint = LimitedLog.CreatePrinter(self, "TextBlock_114_Text") -- 当前文本返回日志共计最多输出三条
	-- 检查ZJCWD（中级宠物蛋）是否已购买限购
	local purchaseFlags = GetPetEggPurchaseFlags(self)
	if math.floor(purchaseFlags / 2) % 2 == 1 then
		--[[ output log disabled ]]
		return "已售罄";
	end
	return "50000";
end

-- [Editor Generated Lua] function define End;
--- 动效初始化：面板入场缓动 + 交互反馈绑定。
--- 仅做展示层反馈：BindButton 内部用事件追加（Add）而非覆盖，不影响既有点击逻辑；
--- 面板入场只改渲染属性（缩放/透明度），不触碰任何业务数据。
function ShanDian_CWJB:InitMotion()
	-- 商店面板淡入（不用缩放，避免商品列表一起被拉伸）
	UIMotionKit.PlayFade(self, self, 0, 1, "Base")
	if self.ChonWuButton_69 then
		UIMotionKit.BindButton(self, self.ChonWuButton_69, { ExtraKey = "chonwubutton_69" })
	end
	if self.DaoJuButton_172 then
		UIMotionKit.BindButton(self, self.DaoJuButton_172, { ExtraKey = "daojubutton_172" })
	end
	if self.FuLiButton_173 then
		UIMotionKit.BindButton(self, self.FuLiButton_173, { ExtraKey = "fulibutton_173" })
	end
end

return ShanDian_CWJB
