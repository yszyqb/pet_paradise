---@class ShanDian_DJLZB_C:UUserWidget
---@field Button_78 UButton
---@field Button_201 UButton
---@field ChonWuButton_69 UButton
---@field DaoJuButton_172 UButton
---@field EWSYK UImage
---@field FuLiButton_173 UButton
---@field GJTGK UImage
---@field Image_0 UImage
---@field Image_84 UImage
---@field Image_92 UImage
---@field Image_93 UImage
---@field Image_94 UImage
---@field Image_95 UImage
---@field Image_96 UImage
---@field Image_97 UImage
---@field Image_98 UImage
---@field Image_99 UImage
---@field Image_106 UImage
---@field Image_206 UImage
---@field Image_207 UImage
---@field Image_323 UImage
---@field Image_406 UImage
---@field Image_686 UImage
---@field JiaGe_LvZhouBi JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_107 JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_164 JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_248 JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_318 JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_367 JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_427 JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_513 JiaGe_LvZhouBi_C
---@field JinBi UTextBlock
---@field JYKD UImage
---@field JYKX UImage
---@field JYKZ UImage
---@field LvZhuoBi UTextBlock
---@field SDK UImage
---@field WMDGK UImage
---@field YJTGK UImage
--Edit Below--
local WidgetLayoutHelper = require("Script.Common.Utils.WidgetLayoutHelper") -- 主界面布局统一切换器（幂等 + 失败重试 + 延迟兜底）
---@class ShanDian_DJLZB_C:UUserWidget
---@field Button_78 UButton
---@field Button_201 UButton
---@field ChonWuButton_69 UButton
---@field DaoJuButton_172 UButton
---@field EWSYK UImage
---@field FuLiButton_173 UButton
---@field GJTGK UImage
---@field Image_84 UImage
---@field Image_92 UImage
---@field Image_93 UImage
---@field Image_94 UImage
---@field Image_95 UImage
---@field Image_96 UImage
---@field Image_97 UImage
---@field Image_98 UImage
---@field Image_99 UImage
---@field Image_106 UImage
---@field Image_206 UImage
---@field Image_207 UImage
---@field Image_323 UImage
---@field Image_406 UImage
---@field Image_686 UImage
---@field JiaGe_LvZhouBi JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_107 JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_164 JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_248 JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_318 JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_367 JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_427 JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_513 JiaGe_LvZhouBi_C
---@field JinBi UTextBlock
---@field JYKD UImage
---@field JYKX UImage
---@field JYKZ UImage
---@field LvZhuoBi UTextBlock
---@field SDK UImage
---@field WMDGK UImage
---@field YJTGK UImage
local ShanDian_DJLZB = { bInitDoOnce = false }
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）
local CurrencyFormatter = require("Script.Common.Utils.CurrencyFormatter")
function ShanDian_DJLZB:Construct()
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
function ShanDian_DJLZB:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.JinBi:BindingProperty("Text", self.JinBi_Text, self);
	self.LvZhuoBi:BindingProperty("Text", self.LvZhuoBi_Text, self);
    self.Image_686.OnMouseButtonDownEvent:Bind(self.Image_686_OnMouseButtonDownEvent, self);
	self.JYKX.OnMouseButtonDownEvent:Bind(self.JYKX_OnMouseButtonDownEvent, self);
	self.JYKD.OnMouseButtonDownEvent:Bind(self.JYKD_OnMouseButtonDownEvent, self);
	self.SDK.OnMouseButtonDownEvent:Bind(self.SDK_OnMouseButtonDownEvent, self);
	self.GJTGK.OnMouseButtonDownEvent:Bind(self.GJTGK_OnMouseButtonDownEvent, self);
	self.YJTGK.OnMouseButtonDownEvent:Bind(self.YJTGK_OnMouseButtonDownEvent, self);
	self.EWSYK.OnMouseButtonDownEvent:Bind(self.EWSYK_OnMouseButtonDownEvent, self);
	self.WMDGK.OnMouseButtonDownEvent:Bind(self.WMDGK_OnMouseButtonDownEvent, self);
	self.JYKZ.OnMouseButtonDownEvent:Bind(self.JYKZ_OnMouseButtonDownEvent, self);
	self.Image_206.OnMouseButtonDownEvent:Bind(self.Image_206_OnMouseButtonDownEvent, self);
	self.Image_207.OnMouseButtonDownEvent:Bind(self.Image_207_OnMouseButtonDownEvent, self);
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	
	
	-- [Editor Generated Lua] BindingEvent End;
end
-- 获取玩家金币属性值
function ShanDian_DJLZB:JinBi_Text(ReturnValue)
	local ugcprint = LimitedLog.CreatePrinter(self, "JinBi_Text") -- 当前文本返回日志共计最多输出三条
	-- ugcprint("【ShanDian_DJLZB+JinBi_Text】=== 开始[读取金币属性] ===")
	local Gold = 0
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local PlayerPawn = PlayerController:K2_GetPawn()
		if PlayerPawn then
			Gold = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "Gold") or 0
		end
	end
	--[[ output log disabled ]]
	local GoldText = CurrencyFormatter.FormatGold(Gold)
	--[[ output log disabled ]]
	-- ugcprint("【ShanDian_DJLZB+JinBi_Text】=== [读取金币属性]完毕 ===")
	return GoldText
end
-- 获取玩家绿洲币数量（UGCCommoditySystem.GetTicket）
function ShanDian_DJLZB:LvZhuoBi_Text(ReturnValue)
	-- ugcprint("【ShanDian_DJLZB+LvZhuoBi_Text】=== 开始[读取绿洲币] ===")
	local Ticket = 0
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local PlayerKey = PlayerController.PlayerKey
		if PlayerKey then
			Ticket = UGCCommoditySystem.GetTicket(PlayerKey) or 0
			-- ugcprint("【ShanDian_DJLZB+LvZhuoBi_Text】PlayerKey=" .. tostring(PlayerKey) .. ", 绿洲币=" .. tostring(Ticket))
		else
			-- ugcprint("【ShanDian_DJLZB+LvZhuoBi_Text】警告: PlayerKey为空")
		end
	else
		-- ugcprint("【ShanDian_DJLZB+LvZhuoBi_Text】警告: PlayerController为空")
	end
	-- ugcprint("【ShanDian_DJLZB+LvZhuoBi_Text】=== [读取绿洲币]完毕 ===")
	return tostring(Ticket)
end
-- 宠物按钮 → 跳转宠物页 ShanDian_CWLZB
function ShanDian_DJLZB:ChonWuButton_69_OnClicked()
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【ShanDian_DJLZB+ChonWuButton_69_OnClicked】错误: PlayerController为空")
		return nil
	end
	local CWClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_CWJB.ShanDian_CWJB_C'))
	if not CWClass then
		ugcprint("【ShanDian_DJLZB+ChonWuButton_69_OnClicked】错误: 无法加载ShanDian_CWJB类")
		return nil
	end
	local CWUI = UserWidget.NewWidgetObjectBP(PlayerController, CWClass)
	if not CWUI then
		ugcprint("【ShanDian_DJLZB+ChonWuButton_69_OnClicked】错误: 无法创建ShanDian_CWJB实例")
		return nil
	end
	CWUI:AddToViewport(500)
	--[[ output log disabled ]]
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	--[[ output log disabled ]]
	return nil
end
-- 道具按钮（已在当前页，不跳转）
function ShanDian_DJLZB:DaoJuButton_172_OnClicked()
	--[[ output log disabled ]]
	return nil
end
-- 福利按钮 → 跳转福利页 ShanDian_FL
function ShanDian_DJLZB:FuLiButton_173_OnClicked()
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【ShanDian_DJLZB+FuLiButton_173_OnClicked】错误: PlayerController为空")
		return nil
	end
	local FLClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_FL.ShanDian_FL_C'))
	if not FLClass then
		ugcprint("【ShanDian_DJLZB+FuLiButton_173_OnClicked】错误: 无法加载ShanDian_FL类")
		return nil
	end
	local FLUI = UserWidget.NewWidgetObjectBP(PlayerController, FLClass)
	if not FLUI then
		ugcprint("【ShanDian_DJLZB+FuLiButton_173_OnClicked】错误: 无法创建ShanDian_FL实例")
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
function ShanDian_DJLZB:Image_686_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【ShanDian_DJLZB+Image_686_OnMouseButtonDownEvent】=== 开始[关闭当前UI] ===")
	-- 恢复默认主界面布局
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	WidgetLayoutHelper.SetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【ShanDian_DJLZB+Image_686_OnMouseButtonDownEvent】=== [关闭当前UI]完毕 ===")
	return nil
end
-- function ShanDian_DJLZB:Tick(MyGeometry, InDeltaTime)
-- end
-- function ShanDian_DJLZB:Destruct()
-- end
-- [Editor Generated Lua] function define Begin:
--- Button_201 → 跳转到下一页 ShanDian_DJ_2
function ShanDian_DJLZB:Button_201_OnReleased()
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【ShanDian_DJLZB+Button_201_OnReleased】错误: PlayerController为空")
		return nil
	end
	local NextClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_DJLZB_2.ShanDian_DJLZB_2_C'))
	if not NextClass then
		ugcprint("【ShanDian_DJLZB+Button_201_OnReleased】错误: 无法加载ShanDian_DJLZB_2类")
		return nil
	end
	local NextUI = UserWidget.NewWidgetObjectBP(PlayerController, NextClass)
	if not NextUI then
		ugcprint("【ShanDian_DJLZB+Button_201_OnReleased】错误: 无法创建ShanDian_DJLZB_2实例")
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
		ugcprint("【ShanDian_DJLZB+OpenQueRenUI】错误: PlayerController为空")
		return
	end
	local QueRenClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/QueRen/QueRen.QueRen_C'))
	if not QueRenClass then
		ugcprint("【ShanDian_DJLZB+OpenQueRenUI】错误: 无法加载QueRen类")
		return
	end
	local QueRenUI = UserWidget.NewWidgetObjectBP(PlayerController, QueRenClass)
	if not QueRenUI then
		ugcprint("【ShanDian_DJLZB+OpenQueRenUI】错误: 无法创建QueRen实例")
		return
	end
	QueRenUI:AddToViewport(501)
	-- 传入商品行名并加载数据
	QueRenUI:LoadProductData(RowName)
	-- 将QueRen叠加到DJLZB上面（ZOrder 501 > DJLZB的500）
	
	--[[ output log disabled ]]
	--[[ output log disabled ]]
end
--- JYKX（等级经验卡小）点击 → 打开确认购买UI
function ShanDian_DJLZB:JYKX_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
    ugcprint("【ShanDian_DJLZB+JYKX_OnMouseButtonDownEvent】=== 开始[打开确认购买UI] ===")
	OpenQueRenUI(self, "JYKX")
	ugcprint("【ShanDian_DJLZB+JYKX_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")
	return nil;
end
--- JYKD（等级经验卡大）点击 → 打开确认购买UI
function ShanDian_DJLZB:JYKD_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	OpenQueRenUI(self, "JYKD")
	ugcprint("【ShanDian_DJLZB+JYKD_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")
	return nil;
end
--- JCTGK（基础托管卡）点击 → 打开确认购买UI
function ShanDian_DJLZB:SDK_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	OpenQueRenUI(self, "SDK")
	ugcprint("【ShanDian_DJLZB+SDK_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")
	return nil;
end
--- GJTGK（高级托管卡）点击 → 打开确认购买UI
function ShanDian_DJLZB:GJTGK_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	OpenQueRenUI(self, "GJTGK")
	ugcprint("【ShanDian_DJLZB+GJTGK_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")
	return nil;
end
--- YJTGK（永久托管特权）点击 → 打开确认购买UI
function ShanDian_DJLZB:YJTGK_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	OpenQueRenUI(self, "YJTGK")
	ugcprint("【ShanDian_DJLZB+YJTGK_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")
	return nil;
end
--- EWSYK（打工收益卡）点击 → 打开确认购买UI
function ShanDian_DJLZB:EWSYK_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	OpenQueRenUI(self, "EWSYK")
	ugcprint("【ShanDian_DJLZB+EWSYK_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")
	return nil;
end
--- WMDGK（完美打工卡）点击 → 打开确认购买UI
function ShanDian_DJLZB:WMDGK_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	OpenQueRenUI(self, "WMDGK")
	ugcprint("【ShanDian_DJLZB+WMDGK_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")
	return nil;
end
--- JYKZ（等级经验卡中）点击 → 打开确认购买UI
function ShanDian_DJLZB:JYKZ_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	OpenQueRenUI(self, "JYKZ")
	ugcprint("【ShanDian_DJLZB+JYKZ_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")
	return nil;
end
function ShanDian_DJLZB:Image_206_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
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
		ugcprint("【ShanDian_CWJB+DaoJuButton_172_OnClicked】错误: 无法创建ShanDian_DJLZB实例")
		return nil  
	end
	DJUI:AddToViewport(500)
	--[[ output log disabled ]]
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	--[[ output log disabled ]]
	return nil;
end
function ShanDian_DJLZB:Image_207_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	return nil;
end
-- [Editor Generated Lua] function define End;
--- 动效初始化：面板入场缓动 + 交互反馈绑定。
--- 仅做展示层反馈：BindButton 内部用事件追加（Add）而非覆盖，不影响既有点击逻辑；
--- 面板入场只改渲染属性（缩放/透明度），不触碰任何业务数据。
function ShanDian_DJLZB:InitMotion()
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

--- 销毁时释放本界面动效句柄，避免控件销毁后 Tween 回调悬挂。
function ShanDian_DJLZB:Destruct()
	UIMotionKit.Release(self)
end

return ShanDian_DJLZB
