---@class ShanDian_DJJB_C:UUserWidget
---@field BJMS UImage
---@field Button_78 UButton
---@field Button_201 UButton
---@field ChonWuButton_69 UButton
---@field CWJJB UImage
---@field CWQLK UImage
---@field DaoJuButton_172 UButton
---@field DJJYK UImage
---@field FuLiButton_173 UButton
---@field Image_0 UImage
---@field Image_1 UImage
---@field Image_2 UImage
---@field Image_3 UImage
---@field Image_4 UImage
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
---@field JCGL UImage
---@field JiaGe_JingBi JiaGe_JingBi_C
---@field JiaGe_JingBi_117 JiaGe_JingBi_C
---@field JiaGe_JingBi_167 JiaGe_JingBi_C
---@field JiaGe_JingBi_273 JiaGe_JingBi_C
---@field JiaGe_JingBi_C_0 JiaGe_JingBi_C
---@field JiaGe_JingBi_C_1 JiaGe_JingBi_C
---@field JiaGe_JingBi_C_2 JiaGe_JingBi_C
---@field JiaGe_JingBi_C_3 JiaGe_JingBi_C
---@field JinBi UTextBlock
---@field JZGT UImage
---@field LSPW UImage
---@field LvZhuoBi UTextBlock
--Edit Below--
---@class ShanDian_DJJB_C:UUserWidget
---@field BJMS UImage
---@field Button_78 UButton
---@field Button_201 UButton
---@field ChonWuButton_69 UButton
---@field CWJJB UImage
---@field CWQLK UImage
---@field DaoJuButton_172 UButton
---@field DJJYK UImage
---@field FuLiButton_173 UButton
---@field Image_0 UImage
---@field Image_1 UImage
---@field Image_2 UImage
---@field Image_3 UImage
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
---@field JCGL UImage
---@field JiaGe_JingBi JiaGe_JingBi_C
---@field JiaGe_JingBi_117 JiaGe_JingBi_C
---@field JiaGe_JingBi_167 JiaGe_JingBi_C
---@field JiaGe_JingBi_273 JiaGe_JingBi_C
---@field JiaGe_JingBi_C_0 JiaGe_JingBi_C
---@field JiaGe_JingBi_C_1 JiaGe_JingBi_C
---@field JiaGe_JingBi_C_2 JiaGe_JingBi_C
---@field JiaGe_JingBi_C_3 JiaGe_JingBi_C
---@field JinBi UTextBlock
---@field JZGT UImage
---@field LSPW UImage
---@field LvZhuoBi UTextBlock
local ShanDian_DJJB = { bInitDoOnce = false }
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具
local CurrencyFormatter = require("Script.Common.Utils.CurrencyFormatter")
function ShanDian_DJJB:Construct()
    self.ChonWuButton_69.OnClicked:Add(self.ChonWuButton_69_OnClicked, self);
	self.DaoJuButton_172.OnClicked:Add(self.DaoJuButton_172_OnClicked, self);
	self.FuLiButton_173.OnClicked:Add(self.FuLiButton_173_OnClicked, self);
	self.Button_201.OnReleased:Add(self.Button_201_OnReleased, self);
	-- 切换到商店主界面布局
	local ShopLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C')
	UGCWidgetManagerSystem.SetWidgetLayout(ShopLayoutPath)
	self:LuaInit();
end
function ShanDian_DJJB:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.JinBi:BindingProperty("Text", self.JinBi_Text, self);
	self.LvZhuoBi:BindingProperty("Text", self.LvZhuoBi_Text, self);
    self.Image_686.OnMouseButtonDownEvent:Bind(self.Image_686_OnMouseButtonDownEvent, self);
	self.CWJJB.OnMouseButtonDownEvent:Bind(self.CWJJB_OnMouseButtonDownEvent, self);
	self.DJJYK.OnMouseButtonDownEvent:Bind(self.DJJYK_OnMouseButtonDownEvent, self);
	self.CWQLK.OnMouseButtonDownEvent:Bind(self.CWQLK_OnMouseButtonDownEvent, self);
	self.Image_206.OnMouseButtonDownEvent:Bind(self.Image_206_OnMouseButtonDownEvent, self);
	self.Image_207.OnMouseButtonDownEvent:Bind(self.Image_207_OnMouseButtonDownEvent, self);
	self.LSPW.OnMouseButtonDownEvent:Bind(self.LSPW_OnMouseButtonDownEvent, self);
	self.BJMS.OnMouseButtonDownEvent:Bind(self.BJMS_OnMouseButtonDownEvent, self);
	self.JZGT.OnMouseButtonDownEvent:Bind(self.JZGT_OnMouseButtonDownEvent, self);
	self.JCGL.OnMouseButtonDownEvent:Bind(self.JCGL_OnMouseButtonDownEvent, self);
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	
	
	-- [Editor Generated Lua] BindingEvent End;
end
-- 获取玩家金币属性值
function ShanDian_DJJB:JinBi_Text(ReturnValue)
	local ugcprint = LimitedLog.CreatePrinter(self, "JinBi_Text") -- 当前文本返回日志共计最多输出三条
	-- ugcprint("【ShanDian_DJJB+JinBi_Text】=== 开始[读取金币属性] ===")
	local Gold = 0
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local PlayerPawn = PlayerController:K2_GetPawn()
		if PlayerPawn then
			Gold = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "Gold") or 0
		end
	end
	-- ugcprint("【ShanDian_DJJB+JinBi_Text】Gold=" .. tostring(Gold))
	local GoldText = CurrencyFormatter.FormatGold(Gold)
	ugcprint("【ShanDian_DJJB+JinBi_Text】数据层: Gold=" .. tostring(Gold) .. ", GoldText=" .. tostring(GoldText))
	-- ugcprint("【ShanDian_DJJB+JinBi_Text】=== [读取金币属性]完毕 ===")
	return GoldText
end
-- 获取玩家绿洲币数量（UGCCommoditySystem.GetTicket）
function ShanDian_DJJB:LvZhuoBi_Text(ReturnValue)
	local ugcprint = LimitedLog.CreatePrinter(self, "LvZhuoBi_Text") -- 当前文本返回日志共计最多输出三条
	-- ugcprint("【ShanDian_DJJB+LvZhuoBi_Text】=== 开始[读取绿洲币] ===")
	local Ticket = 0
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local PlayerKey = PlayerController.PlayerKey
		if PlayerKey then
			Ticket = UGCCommoditySystem.GetTicket(PlayerKey) or 0
			-- ugcprint("【ShanDian_DJJB+LvZhuoBi_Text】PlayerKey=" .. tostring(PlayerKey) .. ", 绿洲币=" .. tostring(Ticket))
		else
			ugcprint("【ShanDian_DJJB+LvZhuoBi_Text】警告: PlayerKey为空")
		end
	else
		ugcprint("【ShanDian_DJJB+LvZhuoBi_Text】警告: PlayerController为空")
	end
	-- ugcprint("【ShanDian_DJJB+LvZhuoBi_Text】=== [读取绿洲币]完毕 ===")
	return tostring(Ticket)
end
-- 宠物按钮（已在当前页，不跳转）
function ShanDian_DJJB:ChonWuButton_69_OnClicked()
	ugcprint("【ShanDian_DJJB+DaoJuButton_172_OnClicked】=== 开始[跳转道具页] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【ShanDian_DJJB+DaoJuButton_172_OnClicked】错误: PlayerController为空")
		return nil
	end
	local DJClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_CWJB.ShanDian_CWJB_C'))
	if not DJClass then
		ugcprint("【ShanDian_DJJB+DaoJuButton_172_OnClicked】错误: 无法加载ShanDian_CWJB类")
		return nil
	end
	local DJUI = UserWidget.NewWidgetObjectBP(PlayerController, DJClass)
	if not DJUI then
		ugcprint("【ShanDian_CWJB+DaoJuButton_172_OnClicked】错误: 无法创建ShanDian_CWJB实例")
		return nil  
	end
	DJUI:AddToViewport(500)
	ugcprint("【ShanDian_DJJB+DaoJuButton_172_OnClicked】道具页已打开，关闭当前页")
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【ShanDian_DJJB+DaoJuButton_172_OnClicked】=== [跳转道具页]完毕 ===")
	return nil
end
-- 道具按钮 → 跳转道具页 ShanDian_DJJB
function ShanDian_DJJB:DaoJuButton_172_OnClicked()
	
	return nil
end
-- 福利按钮 → 跳转福利页 ShanDian_FL
function ShanDian_DJJB:FuLiButton_173_OnClicked()
	ugcprint("【ShanDian_DJJB+FuLiButton_173_OnClicked】=== 开始[跳转福利页] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【ShanDian_DJJB+FuLiButton_173_OnClicked】错误: PlayerController为空")
		return nil
	end
	local FLClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_FL.ShanDian_FL_C'))
	if not FLClass then
		ugcprint("【ShanDian_DJJB+FuLiButton_173_OnClicked】错误: 无法加载ShanDian_FL类")
		return nil
	end
	local FLUI = UserWidget.NewWidgetObjectBP(PlayerController, FLClass)
	if not FLUI then
		ugcprint("【ShanDian_DJJB+FuLiButton_173_OnClicked】错误: 无法创建ShanDian_FL实例")
		return nil
	end
	FLUI:AddToViewport(500)
	ugcprint("【ShanDian_DJJB+FuLiButton_173_OnClicked】福利页已打开，关闭当前页")
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【ShanDian_DJJB+FuLiButton_173_OnClicked】=== [跳转福利页]完毕 ===")
	return nil
end
--- 关闭按钮 → 隐藏并销毁当前UI，恢复默认主界面布局
function ShanDian_DJJB:Image_686_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【ShanDian_DJJB+Image_686_OnMouseButtonDownEvent】=== 开始[关闭当前UI] ===")
	-- 恢复默认主界面布局
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	UGCWidgetManagerSystem.SetWidgetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【ShanDian_DJJB+Image_686_OnMouseButtonDownEvent】=== [关闭当前UI]完毕 ===")
	return nil
end
function ShanDian_DJJB:Image_206_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	return nil;
end
--- Image_207 → 跳转绿洲币道具页 ShanDian_DJLZB
function ShanDian_DJJB:Image_207_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【ShanDian_DJJB+DaoJuButton_17_OnClicked】=== 开始[跳转道具页] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【ShanDian_DJJB+DaoJuButton_17_OnClicked】错误: PlayerController为空")
		return nil
	end
	local DJClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_DJLZB.ShanDian_DJLZB_C'))
	if not DJClass then
		ugcprint("【ShanDian_DJJB+DaoJuButton_17_OnClicked】错误: 无法加载ShanDian_DJLZB类")
		return nil
	end
	local DJUI = UserWidget.NewWidgetObjectBP(PlayerController, DJClass)
	if not DJUI then
		ugcprint("【ShanDian_DJJB+DaoJuButton_17_OnClicked】错误: 无法创建ShanDian_DJLZB实例")
		return nil  
	end
	DJUI:AddToViewport(500)
	ugcprint("【ShanDian_DJJB+DaoJuButton_17_OnClicked】道具页已打开，关闭当前页")
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【ShanDian_DJJB+DaoJuButton_17_OnClicked】=== [跳转道具页]完毕 ===")
	return nil;
end
-- function ShanDian_DJJB:Tick(MyGeometry, InDeltaTime)
-- end
-- function ShanDian_DJJB:Destruct()
-- end
-- [Editor Generated Lua] function define Begin:
--- Button_201 → 跳转到下一页 ShanDian_DJ_2
function ShanDian_DJJB:Button_201_OnReleased()
	ugcprint("【ShanDian_DJJB+Button_201_OnReleased】=== 开始[跳转下一页] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【ShanDian_DJJB+Button_201_OnReleased】错误: PlayerController为空")
		return nil
	end
	local NextClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_DJ_2.ShanDian_DJ_2_C'))
	if not NextClass then
		ugcprint("【ShanDian_DJJB+Button_201_OnReleased】错误: 无法加载ShanDian_DJ_2类")
		return nil
	end
	local NextUI = UserWidget.NewWidgetObjectBP(PlayerController, NextClass)
	if not NextUI then
		ugcprint("【ShanDian_DJJB+Button_201_OnReleased】错误: 无法创建ShanDian_DJ_2实例")
		return nil
	end
	NextUI:AddToViewport(500)
	ugcprint("【ShanDian_DJJB+Button_201_OnReleased】下一页已打开，关闭当前页")
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【ShanDian_DJJB+Button_201_OnReleased】=== [跳转下一页]完毕 ===")
	return nil
end
--- 打开确认购买UI并加载商品数据（作为DJLZB的子UI）
---@param RowName string 商品行名
local function OpenQueRenUI(self, RowName)
	ugcprint("【ShanDian_DJJB+OpenQueRenUI】=== 开始[打开确认购买UI] ===, RowName=" .. tostring(RowName))
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	ugcprint("【ShanDian_DJJB+OpenQueRenUI】PlayerController=" .. tostring(PlayerController))
	if not PlayerController then
		ugcprint("【ShanDian_DJJB+OpenQueRenUI】错误: PlayerController为空")
		return
	end
	local QueRenClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/QueRen/QueRenDJJB.QueRenDJJB_C'))
	if not QueRenClass then
		ugcprint("【ShanDian_DJJB+OpenQueRenUI】错误: 无法加载QueRenDJJB类")
		return
	end
	local QueRenUI = UserWidget.NewWidgetObjectBP(PlayerController, QueRenClass)
	if not QueRenUI then
		ugcprint("【ShanDian_DJJB+OpenQueRenUI】错误: 无法创建QueRenDJJB实例")
		return
	end
	QueRenUI:AddToViewport(501)
	-- 传入商品行名并加载数据
	QueRenUI:LoadProductData(RowName)
	-- 将QueRen叠加到DJLZB上面（ZOrder 501 > DJLZB的500）
	
	ugcprint("【ShanDian_DJJB+OpenQueRenUI】确认购买UI已打开, RowName=" .. tostring(RowName))
	ugcprint("【ShanDian_DJJB+OpenQueRenUI】=== [打开确认购买UI]完毕 ===")
end
function ShanDian_DJJB:CWJJB_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【ShanDian_DJJB+CWJJB_OnMouseButtonDownEvent】=== 开始[打开确认购买UI] ===")
	OpenQueRenUI(self, "CWJJB")
	ugcprint("【ShanDian_DJJB+CWJJB_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")
	return nil;
end
function ShanDian_DJJB:DJJYK_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【ShanDian_DJJB+DJJYK_OnMouseButtonDownEvent】=== 开始[打开确认购买UI] ===")
	OpenQueRenUI(self, "DJJYK")
	ugcprint("【ShanDian_DJJB+DJJYK_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")
	return nil;
end
function ShanDian_DJJB:CWQLK_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【ShanDian_DJJB+CWQLK_OnMouseButtonDownEvent】=== 开始[打开确认购买UI] ===")
	OpenQueRenUI(self, "CWQLK")
	ugcprint("【ShanDian_DJJB+CWQLK_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")
	return nil;
end
function ShanDian_DJJB:JZGT_Visibility(ReturnValue)

	return 0;
end

function ShanDian_DJJB:JCGL_Visibility(ReturnValue)
	return 0;
end

function ShanDian_DJJB:LSPW_Visibility(ReturnValue)
	return 0;
end

function ShanDian_DJJB:BJMS_Visibility(ReturnValue)
	return 0;
end

function ShanDian_DJJB:LSPW_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【ShanDian_DJJB+LSPW_OnMouseButtonDownEvent】=== 开始[打开确认购买UI] ===")
	OpenQueRenUI(self, "LSPW")
	ugcprint("【ShanDian_DJJB+LSPW_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")
	return nil;
end

function ShanDian_DJJB:BJMS_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【ShanDian_DJJB+BJMS_OnMouseButtonDownEvent】=== 开始[打开确认购买UI] ===")
	OpenQueRenUI(self, "BJMS")
	ugcprint("【ShanDian_DJJB+BJMS_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")
	return nil;
end

function ShanDian_DJJB:JZGT_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【ShanDian_DJJB+JZGT_OnMouseButtonDownEvent】=== 开始[打开确认购买UI] ===")
	OpenQueRenUI(self, "JZGT")
	ugcprint("【ShanDian_DJJB+JZGT_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")
	return nil;
end

function ShanDian_DJJB:JCGL_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【ShanDian_DJJB+JCGL_OnMouseButtonDownEvent】=== 开始[打开确认购买UI] ===")
	OpenQueRenUI(self, "JCGL")
	ugcprint("【ShanDian_DJJB+JCGL_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")
	return nil;
end

-- [Editor Generated Lua] function define End;
return ShanDian_DJJB
