---@class ShanDian_DJLZB_2_C:UUserWidget
---@field Button_78 UButton
---@field Button_201 UButton
---@field ChonWuButton_69 UButton
---@field CWJJB UImage
---@field DaoJuButton_172 UButton
---@field DGFBK UImage
---@field DJLB UImage
---@field FuLiButton_173 UButton
---@field HS UImage
---@field Image_0 UImage
---@field Image_84 UImage
---@field Image_92 UImage
---@field Image_95 UImage
---@field Image_96 UImage
---@field Image_97 UImage
---@field Image_98 UImage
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
---@field LvZhuoBi UTextBlock
---@field QNYYJ UImage
--Edit Below--
---@class ShanDian_DJLZB_2_C:UUserWidget
---@field Button_78 UButton
---@field Button_201 UButton
---@field ChonWuButton_69 UButton
---@field CWJJB UImage
---@field DaoJuButton_172 UButton
---@field DGFBK UImage
---@field DJLB UImage
---@field FuLiButton_173 UButton
---@field HS UImage
---@field Image_84 UImage
---@field Image_92 UImage
---@field Image_95 UImage
---@field Image_96 UImage
---@field Image_97 UImage
---@field Image_98 UImage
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
---@field LvZhuoBi UTextBlock
---@field QNYYJ UImage
local ShanDian_DJLZB_2 = { bInitDoOnce = false }
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具
local CurrencyFormatter = require("Script.Common.Utils.CurrencyFormatter")

function ShanDian_DJLZB_2:Construct()
    ugcprint("【ShanDian_DJLZB_2+Construct】=== 开始[初始化UI组件] ===")
    self.ChonWuButton_69.OnClicked:Add(self.ChonWuButton_69_OnClicked, self);
	self.DaoJuButton_172.OnClicked:Add(self.DaoJuButton_172_OnClicked, self);
	self.FuLiButton_173.OnClicked:Add(self.FuLiButton_173_OnClicked, self);
	self.Button_201.OnReleased:Add(self.Button_201_OnReleased, self);
	self.Button_78.OnClicked:Add(self.Button_78_OnClicked, self);
	local ShopLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C')
	UGCWidgetManagerSystem.SetWidgetLayout(ShopLayoutPath)
	self:LuaInit();
    ugcprint("【ShanDian_DJLZB_2+Construct】=== [初始化UI组件]完毕 ===")
end


function ShanDian_DJLZB_2:LuaInit()
    --[[ output log disabled ]]
	if self.bInitDoOnce then
        --[[ output log disabled ]]
		return;
	end
	self.bInitDoOnce = true;
	self.JinBi:BindingProperty("Text", self.JinBi_Text, self);
	self.LvZhuoBi:BindingProperty("Text", self.LvZhuoBi_Text, self);
    self.Image_686.OnMouseButtonDownEvent:Bind(self.Image_686_OnMouseButtonDownEvent, self);
	self.Image_206.OnMouseButtonDownEvent:Bind(self.Image_206_OnMouseButtonDownEvent, self);
	self.Image_207.OnMouseButtonDownEvent:Bind(self.Image_207_OnMouseButtonDownEvent, self);
	self.DGFBK.OnMouseButtonDownEvent:Bind(self.DGFBK_OnMouseButtonDownEvent, self);
	self.DJLB.OnMouseButtonDownEvent:Bind(self.DJLB_OnMouseButtonDownEvent, self);
	self.HS.OnMouseButtonDownEvent:Bind(self.HS_OnMouseButtonDownEvent, self);
	self.CWJJB.OnMouseButtonDownEvent:Bind(self.CWJJB_OnMouseButtonDownEvent, self);
	self.QNYYJ.OnMouseButtonDownEvent:Bind(self.QNYYJ_OnMouseButtonDownEvent, self);
	self.GMK.OnMouseButtonDownEvent:Bind(self.GMK_OnMouseButtonDownEvent, self);
    --[[ output log disabled ]]
end

function ShanDian_DJLZB_2:JinBi_Text(ReturnValue)
	local ugcprint = LimitedLog.CreatePrinter(self, "JinBi_Text") -- 当前文本返回日志共计最多输出三条
    --[[ output log disabled ]]
	local Gold = 0
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
    --[[ output log disabled ]]
	if PlayerController then
		local PlayerPawn = PlayerController:K2_GetPawn()
		if PlayerPawn then
			Gold = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "Gold") or 0
		end
	end
    --[[ output log disabled ]]
    local GoldText = CurrencyFormatter.FormatGold(Gold)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
	return GoldText
end


function ShanDian_DJLZB_2:LvZhuoBi_Text(ReturnValue)
    -- ugcprint("【ShanDian_DJLZB_2+LvZhuoBi_Text】=== 开始[读取绿洲币] ===")
	local Ticket = 0
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
    -- ugcprint("【ShanDian_DJLZB_2+LvZhuoBi_Text】PlayerController=" .. tostring(PlayerController))
	if PlayerController then
		local PlayerKey = PlayerController.PlayerKey
		if PlayerKey then
			Ticket = UGCCommoditySystem.GetTicket(PlayerKey) or 0
            -- ugcprint("【ShanDian_DJLZB_2+LvZhuoBi_Text】PlayerKey=" .. tostring(PlayerKey) .. ", 绿洲币=" .. tostring(Ticket))
		else
            -- ugcprint("【ShanDian_DJLZB_2+LvZhuoBi_Text】警告: PlayerKey为空")
		end
	else
        -- ugcprint("【ShanDian_DJLZB_2+LvZhuoBi_Text】警告: PlayerController为空")
	end
    -- ugcprint("【ShanDian_DJLZB_2+LvZhuoBi_Text】=== [读取绿洲币]完毕 ===")
	return tostring(Ticket)
end


function ShanDian_DJLZB_2:ChonWuButton_69_OnClicked()
    --[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
        ugcprint("【ShanDian_DJLZB_2+ChonWuButton_69_OnClicked】错误: PlayerController为空")
		return nil
	end
	local CWClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_CWJB.ShanDian_CWJB_C'))
	if not CWClass then
        ugcprint("【ShanDian_DJLZB_2+ChonWuButton_69_OnClicked】错误: 无法加载ShanDian_CWJB类")
		return nil
	end
	local CWUI = UserWidget.NewWidgetObjectBP(PlayerController, CWClass)
	if not CWUI then
        ugcprint("【ShanDian_DJLZB_2+ChonWuButton_69_OnClicked】错误: 无法创建ShanDian_CWJB实例")
		return nil
	end
	CWUI:AddToViewport(500)
    --[[ output log disabled ]]
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
    --[[ output log disabled ]]
	return nil
end


function ShanDian_DJLZB_2:DaoJuButton_172_OnClicked()
    --[[ output log disabled ]]
	return nil
end


function ShanDian_DJLZB_2:FuLiButton_173_OnClicked()
    --[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
        ugcprint("【ShanDian_DJLZB_2+FuLiButton_173_OnClicked】错误: PlayerController为空")
		return nil
	end
	local FLClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_FL.ShanDian_FL_C'))
	if not FLClass then
        ugcprint("【ShanDian_DJLZB_2+FuLiButton_173_OnClicked】错误: 无法加载ShanDian_FL类")
		return nil
	end
	local FLUI = UserWidget.NewWidgetObjectBP(PlayerController, FLClass)
	if not FLUI then
        ugcprint("【ShanDian_DJLZB_2+FuLiButton_173_OnClicked】错误: 无法创建ShanDian_FL实例")
		return nil
	end
	FLUI:AddToViewport(500)
    --[[ output log disabled ]]
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
    --[[ output log disabled ]]
	return nil
end


function ShanDian_DJLZB_2:Image_686_OnMouseButtonDownEvent(_MyGeometry, _MouseEvent, _ReturnValue)
    ugcprint("【ShanDian_DJLZB_2+Image_686_OnMouseButtonDownEvent】=== 开始[关闭当前UI] ===")
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	UGCWidgetManagerSystem.SetWidgetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
    ugcprint("【ShanDian_DJLZB_2+Image_686_OnMouseButtonDownEvent】=== [关闭当前UI]完毕 ===")
	return nil
end


function ShanDian_DJLZB_2:Button_201_OnReleased()
    --[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
        ugcprint("【ShanDian_DJLZB_2+Button_201_OnReleased】错误: PlayerController为空")
		return nil
	end
	local NextClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_DJ_2.ShanDian_DJ_2_C'))
	if not NextClass then
        ugcprint("【ShanDian_DJLZB_2+Button_201_OnReleased】错误: 无法加载ShanDian_DJ_2类")
		return nil
	end
	local NextUI = UserWidget.NewWidgetObjectBP(PlayerController, NextClass)
	if not NextUI then
        ugcprint("【ShanDian_DJLZB_2+Button_201_OnReleased】错误: 无法创建ShanDian_DJ_2实例")
		return nil
	end
	NextUI:AddToViewport(500)
    --[[ output log disabled ]]
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
    --[[ output log disabled ]]
	return nil
end


function ShanDian_DJLZB_2:Image_206_OnMouseButtonDownEvent(_MyGeometry, _MouseEvent, _ReturnValue)
    --[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
        ugcprint("【ShanDian_DJLZB_2+Image_206_OnMouseButtonDownEvent】错误: PlayerController为空")
		return nil
	end
	local DJClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_DJJB.ShanDian_DJJB_C'))
	if not DJClass then
        ugcprint("【ShanDian_DJLZB_2+Image_206_OnMouseButtonDownEvent】错误: 无法加载ShanDian_DJJB类")
		return nil
	end
	local DJUI = UserWidget.NewWidgetObjectBP(PlayerController, DJClass)
	if not DJUI then
        ugcprint("【ShanDian_DJLZB_2+Image_206_OnMouseButtonDownEvent】错误: 无法创建ShanDian_DJJB实例")
		return nil
	end
	DJUI:AddToViewport(500)
    --[[ output log disabled ]]
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
    --[[ output log disabled ]]
	return nil
end


function ShanDian_DJLZB_2:Image_207_OnMouseButtonDownEvent(_MyGeometry, _MouseEvent, _ReturnValue)
    --[[ output log disabled ]]
	return nil
end



function ShanDian_DJLZB_2:Button_78_OnClicked()
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【ShanDian_DJLZB_2+Button_78_OnClicked】错误: PlayerController为空")
		return nil
	end
	local DJPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_DJLZB.ShanDian_DJLZB_C')
	local DJClass = UE.LoadClass(DJPath)
	if not DJClass then
		ugcprint("【ShanDian_DJLZB_2+Button_78_OnClicked】错误: 无法加载ShanDian_DJLZB类, Path=" .. tostring(DJPath))
		return nil
	end
	local DJUI = UserWidget.NewWidgetObjectBP(PlayerController, DJClass)
	if not DJUI then
		ugcprint("【ShanDian_DJLZB_2+Button_78_OnClicked】错误: 无法创建ShanDian_DJLZB实例")
		return nil
	end
	DJUI:AddToViewport(500)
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
function ShanDian_DJLZB_2:DGFBK_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	OpenQueRenUI(self, "DGFBK")
	ugcprint("【ShanDian_DJLZB+DGFBK_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")
	return nil;
end

function ShanDian_DJLZB_2:DJLB_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	OpenQueRenUI(self, "DJLB")
	ugcprint("【ShanDian_DJLZB+DJLB_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")
	return nil;
end

function ShanDian_DJLZB_2:HS_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	OpenQueRenUI(self, "HS")
	ugcprint("【ShanDian_DJLZB+HS_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")
	return nil;
end

function ShanDian_DJLZB_2:CWJJB_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	OpenQueRenUI(self, "CWJJB")
	ugcprint("【ShanDian_DJLZB+CWJJB_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")
	return nil;
end

function ShanDian_DJLZB_2:QNYYJ_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	OpenQueRenUI(self, "QNYYJ")
	ugcprint("【ShanDian_DJLZB+QNYYJ_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")
	return nil;
end

function ShanDian_DJLZB_2:GMK_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	OpenQueRenUI(self, "GMK")
	ugcprint("【ShanDian_DJLZB+GMK_OnMouseButtonDownEvent】=== [打开确认购买UI]完毕 ===")
	return nil;
end

-- [Editor Generated Lua] function define End;

return ShanDian_DJLZB_2
