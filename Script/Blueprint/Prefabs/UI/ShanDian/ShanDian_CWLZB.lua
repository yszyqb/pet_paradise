---@class ShanDian_CWLZB_C:UUserWidget
---@field BHCWD UImage
---@field Button_78 UButton
---@field Button_201 UButton
---@field ChonWuButton_69 UButton
---@field DaoJuButton_172 UButton
---@field FuLiButton_173 UButton
---@field HLCWD UImage
---@field Image_0 UImage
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
---@field JiaGe_LvZhouBi JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_107 JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_318 JiaGe_LvZhouBi_C
---@field JinBi UTextBlock
---@field LvZhuoBi UTextBlock
---@field QLCWD UImage
---@field TextBlock_112 UTextBlock
---@field TextBlock_114 UTextBlock
---@field TextBlock_115 UTextBlock
--Edit Below--
local WidgetLayoutHelper = require("Script.Common.Utils.WidgetLayoutHelper") -- 主界面布局统一切换器（幂等 + 失败重试 + 延迟兜底）
---@class ShanDian_CWLZB_C:UUserWidget
---@field BHCWD UImage
---@field Button_78 UButton
---@field Button_201 UButton
---@field ChonWuButton_69 UButton
---@field DaoJuButton_172 UButton
---@field FuLiButton_173 UButton
---@field HLCWD UImage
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
---@field JiaGe_LvZhouBi JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_107 JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_318 JiaGe_LvZhouBi_C
---@field JinBi UTextBlock
---@field LvZhuoBi UTextBlock
---@field QLCWD UImage
local ShanDian_CWLZB = { bInitDoOnce = false }
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）
local CurrencyFormatter = require("Script.Common.Utils.CurrencyFormatter")
local UGCEventSystem = require("Script.Common.Utils.UGCEventSystem")
local OASIS_PET_PURCHASE_BITS = {
	QLCWD = 1, -- 青龙宠物购买标记
	BHCWD = 2, -- 白虎宠物购买标记
	HLCWD = 4, -- 九尾狐宠物购买标记
}

--- 检查当前客户端是否已购买指定绿洲币宠物。
--- @param self ShanDian_CWLZB_C 商城宠物页实例
--- @param rowName string 商品行名
--- @return boolean soldOut 是否已经售罄
local function IsOasisPetSoldOut(self, rowName)
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self) -- 当前本地玩家控制器
	local purchaseBit = OASIS_PET_PURCHASE_BITS[rowName] -- 当前商品对应的购买标记位
	local purchaseFlags = PlayerController and tonumber(PlayerController._oasisPetPurchaseFlags) or 0 -- 客户端同步到的三宠购买标记
	if not purchaseBit then
		return false
	end
	return math.floor(purchaseFlags / purchaseBit) % 2 == 1
end

function ShanDian_CWLZB:Construct()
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
function ShanDian_CWLZB:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.JinBi:BindingProperty("Text", self.JinBi_Text, self);
	self.LvZhuoBi:BindingProperty("Text", self.LvZhuoBi_Text, self);
	self.TextBlock_112:BindingProperty("Text", self.TextBlock_112_Text, self);
	self.TextBlock_114:BindingProperty("Text", self.TextBlock_114_Text, self);
	self.TextBlock_115:BindingProperty("Text", self.TextBlock_115_Text, self);
    self.Image_686.OnMouseButtonDownEvent:Bind(self.Image_686_OnMouseButtonDownEvent, self);
	self.Image_206.OnMouseButtonDownEvent:Bind(self.Image_206_OnMouseButtonDownEvent, self);
	self.Image_207.OnMouseButtonDownEvent:Bind(self.Image_207_OnMouseButtonDownEvent, self);
	self.QLCWD.OnMouseButtonDownEvent:Bind(self.QLCWD_OnMouseButtonDownEvent, self);
	self.BHCWD.OnMouseButtonDownEvent:Bind(self.BHCWD_OnMouseButtonDownEvent, self);
	self.HLCWD.OnMouseButtonDownEvent:Bind(self.HLCWD_OnMouseButtonDownEvent, self);
	-- [Editor Generated Lua] BindingProperty End;

	UGCEventSystem:AddListener("OasisPetPurchaseFlagsUpdated", self.OnOasisPetPurchaseFlagsUpdated, self);
	
	-- [Editor Generated Lua] BindingEvent Begin:
	
	
	-- [Editor Generated Lua] BindingEvent End;
end

--- 购买标记同步后刷新绿洲币宠物价格文本。
---@param purchaseFlags number 客户端最新购买标记位
function ShanDian_CWLZB:OnOasisPetPurchaseFlagsUpdated(purchaseFlags)
	local refreshOk, refreshError = pcall(function()
		if self.TextBlock_112 then
			self.TextBlock_112:SetText(self:TextBlock_112_Text(nil))
		end
		if self.TextBlock_114 then
			self.TextBlock_114:SetText(self:TextBlock_114_Text(nil))
		end
		if self.TextBlock_115 then
			self.TextBlock_115:SetText(self:TextBlock_115_Text(nil))
		end
	end)
	if not refreshOk then
		ugcprint("【ShanDian_CWLZB+OnOasisPetPurchaseFlagsUpdated】错误: 刷新绿洲币宠物售罄文本失败, Error=" .. tostring(refreshError))
	end
end

function ShanDian_CWLZB:Destruct()
	UIMotionKit.Release(self)
	UGCEventSystem:RemoveListener("OasisPetPurchaseFlagsUpdated", self.OnOasisPetPurchaseFlagsUpdated, self)
end
-- 获取玩家金币属性值
function ShanDian_CWLZB:JinBi_Text(ReturnValue)
	local ugcprint = LimitedLog.CreatePrinter(self, "JinBi_Text") -- 当前文本返回日志共计最多输出三条
	--[[ output log disabled ]]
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
	--[[ output log disabled ]]
	return GoldText
end
-- 获取玩家绿洲币数量（UGCCommoditySystem.GetTicket）
function ShanDian_CWLZB:LvZhuoBi_Text(ReturnValue)
	-- ugcprint("【ShanDian_CWLZB+LvZhuoBi_Text】=== 开始[读取绿洲币] ===")
	local Ticket = 0
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local PlayerKey = PlayerController.PlayerKey
		if PlayerKey then
			Ticket = UGCCommoditySystem.GetTicket(PlayerKey) or 0
			-- ugcprint("【ShanDian_CWLZB+LvZhuoBi_Text】PlayerKey=" .. tostring(PlayerKey) .. ", 绿洲币=" .. tostring(Ticket))
		else
			-- ugcprint("【ShanDian_CWLZB+LvZhuoBi_Text】警告: PlayerKey为空")
		end
	else
		-- ugcprint("【ShanDian_CWLZB+LvZhuoBi_Text】警告: PlayerController为空")
	end
	-- ugcprint("【ShanDian_CWLZB+LvZhuoBi_Text】=== [读取绿洲币]完毕 ===")
	return tostring(Ticket)
end

--- 青龙价格文本绑定：购买成功后显示“已售罄”。
--- @param ReturnValue string 蓝图默认返回值
--- @return string priceText 当前价格或售罄文本
function ShanDian_CWLZB:TextBlock_112_Text(ReturnValue)
	local ugcprint = LimitedLog.CreateStatePrinter(self, "TextBlock_112_Text", tostring(IsOasisPetSoldOut(self, "QLCWD"))) -- 青龙售罄状态变化日志
	local soldOut = IsOasisPetSoldOut(self, "QLCWD") -- 青龙是否已经购买
	--[[ output log disabled ]]
	return soldOut and "已售罄" or "18"
end

--- 白虎价格文本绑定：购买成功后显示“已售罄”。
--- @param ReturnValue string 蓝图默认返回值
--- @return string priceText 当前价格或售罄文本
function ShanDian_CWLZB:TextBlock_114_Text(ReturnValue)
	local ugcprint = LimitedLog.CreateStatePrinter(self, "TextBlock_114_Text", tostring(IsOasisPetSoldOut(self, "BHCWD"))) -- 白虎售罄状态变化日志
	local soldOut = IsOasisPetSoldOut(self, "BHCWD") -- 白虎是否已经购买
	--[[ output log disabled ]]
	return soldOut and "已售罄" or "18"
end

--- 九尾狐价格文本绑定：购买成功后显示“已售罄”。
--- @param ReturnValue string 蓝图默认返回值
--- @return string priceText 当前价格或售罄文本
function ShanDian_CWLZB:TextBlock_115_Text(ReturnValue)
	local ugcprint = LimitedLog.CreateStatePrinter(self, "TextBlock_115_Text", tostring(IsOasisPetSoldOut(self, "HLCWD"))) -- 九尾狐售罄状态变化日志
	local soldOut = IsOasisPetSoldOut(self, "HLCWD") -- 九尾狐是否已经购买
	--[[ output log disabled ]]
	return soldOut and "已售罄" or "18"
end
-- 宠物按钮（已在当前页，不跳转）
function ShanDian_CWLZB:ChonWuButton_69_OnClicked()
	--[[ output log disabled ]]
	return nil
end
-- 道具按钮 → 跳转道具页 ShanDian_DJLZB
function ShanDian_CWLZB:DaoJuButton_172_OnClicked()
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【ShanDian_CWLZB+DaoJuButton_172_OnClicked】错误: PlayerController为空")
		return nil
	end
	local DJClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_DJJB.ShanDian_DJJB_C'))
	if not DJClass then
		ugcprint("【ShanDian_CWLZB+DaoJuButton_172_OnClicked】错误: 无法加载ShanDian_DJJB类")
		return nil
	end
	local DJUI = UserWidget.NewWidgetObjectBP(PlayerController, DJClass)
	if not DJUI then
		ugcprint("【ShanDian_CWLZB+DaoJuButton_172_OnClicked】错误: 无法创建ShanDian_DJJB实例")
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
function ShanDian_CWLZB:FuLiButton_173_OnClicked()
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【ShanDian_CWLZB+FuLiButton_173_OnClicked】错误: PlayerController为空")
		return nil
	end
	local FLClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_FL.ShanDian_FL_C'))
	if not FLClass then
		ugcprint("【ShanDian_CWLZB+FuLiButton_173_OnClicked】错误: 无法加载ShanDian_FL类")
		return nil
	end
	local FLUI = UserWidget.NewWidgetObjectBP(PlayerController, FLClass)
	if not FLUI then
		ugcprint("【ShanDian_CWLZB+FuLiButton_173_OnClicked】错误: 无法创建ShanDian_FL实例")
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
function ShanDian_CWLZB:Image_686_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【ShanDian_CWLZB+Image_686_OnMouseButtonDownEvent】=== 开始[关闭当前UI] ===")
	-- 恢复默认主界面布局
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	WidgetLayoutHelper.SetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【ShanDian_CWLZB+Image_686_OnMouseButtonDownEvent】=== [关闭当前UI]完毕 ===")
	return nil
end
-- function ShanDian_DJLZB:Tick(MyGeometry, InDeltaTime)
-- end
-- function ShanDian_DJLZB:Destruct()
-- end
-- [Editor Generated Lua] function define Begin:
--- Button_201 → 跳转到下一页 ShanDian_DJ_2
function ShanDian_CWLZB:Button_201_OnReleased()
	-- ugcprint("【ShanDian_CWLZB+Button_201_OnReleased】=== 开始[跳转下一页] ===")
	-- local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	-- if not PlayerController then
	-- 	ugcprint("【ShanDian_CWLZB+Button_201_OnReleased】错误: PlayerController为空")
	-- 	return nil
	-- end
	-- local NextClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_DJ_2.ShanDian_DJ_2_C'))
	-- if not NextClass then
	-- 	ugcprint("【ShanDian_CWLZB+Button_201_OnReleased】错误: 无法加载ShanDian_DJ_2类")
	-- 	return nil
	-- end
	-- local NextUI = UserWidget.NewWidgetObjectBP(PlayerController, NextClass)
	-- if not NextUI then
	-- 	ugcprint("【ShanDian_CWLZB+Button_201_OnReleased】错误: 无法创建ShanDian_DJ_2实例")
	-- 	return nil
	-- end
	-- NextUI:AddToViewport(500)
	-- ugcprint("【ShanDian_CWLZB+Button_201_OnReleased】下一页已打开，关闭当前页")
	-- UGCWidgetManagerSystem.HideWidget(self)
	-- UGCWidgetManagerSystem.DestroyWidget(self)
	-- ugcprint("【ShanDian_CWLZB+Button_201_OnReleased】=== [跳转下一页]完毕 ===")
	-- return nil
end
function ShanDian_CWLZB:Image_206_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【ShanDian_CWJB+DaoJuButton_172_OnClicked】错误: PlayerController为空")
		return nil
	end
	local DJClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_CWJB.ShanDian_CWJB_C'))
	if not DJClass then
		ugcprint("【ShanDian_CWJB+DaoJuButton_172_OnClicked】错误: 无法加载ShanDian_CWJB类")
		return nil
	end
	local DJUI = UserWidget.NewWidgetObjectBP(PlayerController, DJClass)
	if not DJUI then
		ugcprint("【ShanDian_CWLZB+DaoJuButton_172_OnClicked】错误: 无法创建ShanDian_CWJB实例")
		return nil  
	end
	DJUI:AddToViewport(500)
	--[[ output log disabled ]]
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	--[[ output log disabled ]]
	return nil;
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
	local QueRenClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/QueRen/QueRenCWLZB.QueRenCWLZB_C'))
	if not QueRenClass then
		ugcprint("【ShanDian_CWJB+OpenQueRenUI】错误: 无法加载QueRenCWLZB类")
		return
	end
	local QueRenUI = UserWidget.NewWidgetObjectBP(PlayerController, QueRenClass)
	if not QueRenUI then
		ugcprint("【ShanDian_CWLZB+OpenQueRenUI】错误: 无法创建QueRenCWLZB实例")
		return
	end
	QueRenUI:AddToViewport(501)
	-- 传入商品行名并加载数据
	QueRenUI:LoadProductData(RowName)
	-- 将QueRen叠加到DJLZB上面（ZOrder 501 > DJLZB的500）
	
	--[[ output log disabled ]]
	--[[ output log disabled ]]
end

function ShanDian_CWLZB:Image_207_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	return nil;
end
function ShanDian_CWLZB:QLCWD_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	--[[ output log disabled ]]
	if IsOasisPetSoldOut(self, "QLCWD") then
		--[[ output log disabled ]]
		return nil
	end
	OpenQueRenUI(self, "QLCWD")
	--[[ output log disabled ]]
	return nil;
end

function ShanDian_CWLZB:BHCWD_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	--[[ output log disabled ]]
	if IsOasisPetSoldOut(self, "BHCWD") then
		--[[ output log disabled ]]
		return nil
	end
	OpenQueRenUI(self, "BHCWD")
	--[[ output log disabled ]]
	return nil;
end

function ShanDian_CWLZB:HLCWD_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	--[[ output log disabled ]]
	if IsOasisPetSoldOut(self, "HLCWD") then
		--[[ output log disabled ]]
		return nil
	end
	OpenQueRenUI(self, "HLCWD")
	--[[ output log disabled ]]
	return nil;
end

-- [Editor Generated Lua] function define End;
--- 动效初始化：面板入场缓动 + 交互反馈绑定。
--- 仅做展示层反馈：BindButton 内部用事件追加（Add）而非覆盖，不影响既有点击逻辑；
--- 面板入场只改渲染属性（缩放/透明度），不触碰任何业务数据。
function ShanDian_CWLZB:InitMotion()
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

return ShanDian_CWLZB
