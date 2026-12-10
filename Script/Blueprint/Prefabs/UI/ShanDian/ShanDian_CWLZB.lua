---@class ShanDian_CWLZB_C:UUserWidget
---@field BHCWD UImage
---@field Btn_Slot4 UImage
---@field Btn_Slot5 UImage
---@field Btn_Slot6 UImage
---@field Btn_Slot7 UImage
---@field Btn_Slot8 UImage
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
---@field Image_Slot4 UImage
---@field Image_Slot5 UImage
---@field Image_Slot6 UImage
---@field Image_Slot7 UImage
---@field Image_Slot8 UImage
---@field JiaGe_LvZhouBi JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_4 JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_5 JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_6 JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_7 JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_8 JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_107 JiaGe_LvZhouBi_C
---@field JiaGe_LvZhouBi_318 JiaGe_LvZhouBi_C
---@field JinBi UTextBlock
---@field LvZhuoBi UTextBlock
---@field QLCWD UImage
---@field Text_Name4 UTextBlock
---@field Text_Name5 UTextBlock
---@field Text_Name6 UTextBlock
---@field Text_Name7 UTextBlock
---@field Text_Name8 UTextBlock
---@field Text_Price4 UTextBlock
---@field Text_Price5 UTextBlock
---@field Text_Price6 UTextBlock
---@field Text_Price7 UTextBlock
---@field Text_Price8 UTextBlock
---@field TextBlock_101 UTextBlock
---@field TextBlock_107 UTextBlock
---@field TextBlock_108 UTextBlock
---@field TextBlock_111 UTextBlock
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
local CF_FWDRPC = require("Script.Blueprint.CF_FWDRPC") -- 复用工程内客户端提示通道 ClientShowTiShi
local OASIS_PET_PURCHASE_BITS = {
	QLCWD = 1,   -- 青龙宠物购买标记
	BHCWD = 2,   -- 白虎宠物购买标记
	HLCWD = 4,   -- 九尾狐宠物购买标记
	NWCWD = 8,   -- 奶泡蛙宠物购买标记
	WLCWD = 16,  -- 啸月狼宠物购买标记
	XWCWD = 32,  -- 玄武宠物购买标记
	KFCWD = 64,  -- 翠小羽宠物购买标记
	SYCWD = 128, -- 潮流鲨宠物购买标记
	XHCWD = 256, -- 香蕉猴宠物购买标记
}
local OASIS_PET_PAGES = {
	{
		{ RowName = "QLCWD", DisplayName = "青龙宠物蛋", Price = 18, IconPath = "TuPian/ShanDian/CWFH/SD8.SD8" },
		{ RowName = "BHCWD", DisplayName = "白虎宠物蛋", Price = 18, IconPath = "TuPian/ShanDian/CWFH/SD10.SD10" },
		{ RowName = "HLCWD", DisplayName = "狐狸宠物蛋", Price = 18, IconPath = "TuPian/ShanDian/CWFH/SD9.SD9" },
		{ RowName = "NWCWD", DisplayName = "奶泡蛙宠物蛋", Price = 300, IconPath = "Asset/TuPian/TouXiang/T_Naiwa_Icon.T_Naiwa_Icon" },
		{ RowName = "WLCWD", DisplayName = "啸月狼宠物蛋", Price = 300, IconPath = "Asset/TuPian/TouXiang/T_Wolf_Icon.T_Wolf_Icon" },
		{ RowName = "XWCWD", DisplayName = "玄武宠物蛋", Price = 300, IconPath = "Asset/TuPian/TouXiang/T_Xuanwu_Icon.T_Xuanwu_Icon" },
		{ RowName = "KFCWD", DisplayName = "翠小羽宠物蛋", Price = 300, IconPath = "Asset/TuPian/TouXiang/T_Kingfisher_Icon.T_Kingfisher_Icon" },
		{ RowName = "SYCWD", DisplayName = "潮流鲨宠物蛋", Price = 300, IconPath = "Asset/TuPian/TouXiang/T_Shark_Icon.T_Shark_Icon" },
	},
	{
		{ RowName = "XHCWD", DisplayName = "香蕉猴宠物蛋", Price = 300, IconPath = "Asset/TuPian/TouXiang/T_BananaMonkey_Icon.T_BananaMonkey_Icon" },
	},
}
local PAYMENT_MODE_COIN = "coin" -- 金币（绿洲币）购买模式
local PAYMENT_MODE_VOUCHER = "voucher" -- 绿洲币宠物自选券兑换模式
local OASIS_VOUCHER_ITEM_ID = 8310078 -- 绿洲币宠物自选券实体物品ID（与服务端 CF_KHDRPC 券事务一致）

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
	if self.Button_78 then
		self.Button_78.OnReleased:Add(self.Button_78_OnReleased, self);
	end
	-- 切换到商店主界面布局
	local ShopLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C')
	WidgetLayoutHelper.SetLayout(ShopLayoutPath)
	-- 正常入口默认金币模式；券入口会在 AddToViewport 前先调用 SetPaymentMode("voucher")。
	-- Construct 只补默认值，不覆盖外部已设置的模式。
	if not self._paymentMode then
		self._paymentMode = PAYMENT_MODE_COIN
	end
	self._currentPage = 1
	self:LuaInit();
	self:RefreshVoucherAvailability()
	self:ApplyPageUI()
	self:ApplyPaymentModeUI()
	-- 控制器只保留一个商城宠物页引用：任何入口（正常/券）新建实例时都登记自身，
	-- 并关闭仍存活的旧实例及其确认页，避免多层叠加。
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local oldPage = PlayerController._oasisPetShopPage
		if oldPage and oldPage ~= self and UGCObjectUtility.IsObjectValid(oldPage) then
			if oldPage.ClosePage then
				oldPage:ClosePage("ReplacedByNewPage")
			else
				UGCWidgetManagerSystem.HideWidget(oldPage)
				UGCWidgetManagerSystem.DestroyWidget(oldPage)
			end
		end
		PlayerController._oasisPetShopPage = self
	end
end

--- 把背包接口返回值归一化为可用的券数量；异常、非整数、负数一律视为未知态。
--- @param raw any GetItemCountV2 原始返回值
--- @return number|nil count 合法非负整数数量；nil 表示未知（不得当作 0）
local function NormalizeVoucherCount(raw)
	local count = tonumber(raw)
	if count == nil or count ~= count or count < 0 or count ~= math.floor(count) then
		return nil
	end
	return count
end

--- 读取本地玩家背包中的绿洲币宠物自选券数量（客户端只读）。
--- 只用于价格展示与支付路由提示，权威扣券仍在服务端券事务内完成。
--- @return number|nil count 券数量；nil 表示读取失败或返回值异常
function ShanDian_CWLZB:ReadVoucherCount()
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self) -- 当前本地玩家控制器
	if not PlayerController then
		return nil
	end
	local readOk, result = pcall(function()
		return UGCBackpackSystemV2.GetItemCountV2(PlayerController, OASIS_VOUCHER_ITEM_ID)
	end)
	if not readOk then
		ugcprint("【ShanDian_CWLZB+ReadVoucherCount】警告: 自选券库存读取异常, Error=" .. tostring(result))
		return nil
	end
	local count = NormalizeVoucherCount(result) -- 归一化后的券数量
	if count == nil then
		ugcprint("【ShanDian_CWLZB+ReadVoucherCount】警告: 自选券库存返回值异常，按未知处理, Result=" .. tostring(result))
	end
	return count
end

--- 刷新券可用状态缓存并刷新价格展示。读取失败或返回值异常时保留未知态，不把失败当成 0。
--- @return boolean|nil available 券是否可用；nil 表示未知
function ShanDian_CWLZB:RefreshVoucherAvailability()
	local count = self:ReadVoucherCount()
	if count ~= nil then
		self._voucherAvailable = count > 0
	end
	return self._voucherAvailable
end

--- 当前是否按券方式展示：显式券模式（背包入口）始终展示券；普通入口仅明确有券时展示券。
--- @return boolean isVoucherDisplay 是否以券价格展示
function ShanDian_CWLZB:IsVoucherDisplayMode()
	if self:GetPaymentMode() == PAYMENT_MODE_VOUCHER then
		return true
	end
	return self._voucherAvailable == true
end

--- 获取当前页指定槽位配置（1..8），空槽位返回 nil。
--- @param slotIndex number 槽位索引
--- @return table|nil slotConfig 槽位配置表
function ShanDian_CWLZB:GetCurrentSlotConfig(slotIndex)
	local pageIndex = self._currentPage or 1
	local pageSlots = OASIS_PET_PAGES[pageIndex] or OASIS_PET_PAGES[1]
	return pageSlots[slotIndex]
end

--- 返回 8 个商品槽位对应的控件组。
--- @return table slotWidgets
function ShanDian_CWLZB:GetSlotWidgets()
	return {
		{ img = self.Image_92,    name = self.TextBlock_101, jg = self.JiaGe_LvZhouBi,     price = self.TextBlock_112, btn = self.QLCWD },
		{ img = self.Image_99,    name = self.TextBlock_108, jg = self.JiaGe_LvZhouBi_107, price = self.TextBlock_114, btn = self.BHCWD },
		{ img = self.Image_98,    name = self.TextBlock_107, jg = self.JiaGe_LvZhouBi_318, price = self.TextBlock_115, btn = self.HLCWD },
		{ img = self.Image_Slot4, name = self.Text_Name4,    jg = self.JiaGe_LvZhouBi_4,   price = self.Text_Price4,   btn = self.Btn_Slot4 },
		{ img = self.Image_Slot5, name = self.Text_Name5,    jg = self.JiaGe_LvZhouBi_5,   price = self.Text_Price5,   btn = self.Btn_Slot5 },
		{ img = self.Image_Slot6, name = self.Text_Name6,    jg = self.JiaGe_LvZhouBi_6,   price = self.Text_Price6,   btn = self.Btn_Slot6 },
		{ img = self.Image_Slot7, name = self.Text_Name7,    jg = self.JiaGe_LvZhouBi_7,   price = self.Text_Price7,   btn = self.Btn_Slot7 },
		{ img = self.Image_Slot8, name = self.Text_Name8,    jg = self.JiaGe_LvZhouBi_8,   price = self.Text_Price8,   btn = self.Btn_Slot8 },
	}
end

--- 获取指定槽位当前应展示的价格文本。
--- @param slotIndex number 槽位索引
--- @return string priceText
function ShanDian_CWLZB:GetSlotPriceText(slotIndex)
	local slot = self:GetCurrentSlotConfig(slotIndex)
	if not slot then
		return ""
	end
	local ugcprint = LimitedLog.CreateStatePrinter(self, "SlotPrice_" .. tostring(slotIndex), tostring(slot.RowName) .. ":" .. tostring(IsOasisPetSoldOut(self, slot.RowName)))
	if IsOasisPetSoldOut(self, slot.RowName) then
		return "已售罄"
	end
	return self:GetPriceText(slot.Price)
end

--- 当前价格文本：显式券模式或有券显示“1张自选券”，明确无券显示对应价格，未知显示“检查中”。
--- @param slotPrice number|nil 当前槽位绿洲币价格
--- @return string priceText 价格文本
function ShanDian_CWLZB:GetPriceText(slotPrice)
	if self:IsVoucherDisplayMode() then
		return "1张自选券"
	end
	if self._voucherAvailable == false then
		return tostring(slotPrice or 18)
	end
	return "检查中"
end

--- 刷新当前页的 8 个宠物槽位、页码与翻页按钮显隐（空槽整组隐藏）。
--- @return nil 无返回值
function ShanDian_CWLZB:ApplyPageUI()
	local pageIndex = self._currentPage or 1
	local pageSlots = OASIS_PET_PAGES[pageIndex] or OASIS_PET_PAGES[1]
	local slotWidgets = self:GetSlotWidgets()
	for idx = 1, 8 do
		local slot = pageSlots[idx]
		local widgets = slotWidgets[idx]
		if widgets then
			if slot then
				if widgets.img then
					widgets.img:SetVisibility(ESlateVisibility.Visible)
					if slot.IconPath then
						local fullPath = UGCGameSystem.GetUGCResourcesFullPath(slot.IconPath)
						local texObj = fullPath and UGCObjectUtility.LoadObject(fullPath) or nil
						if texObj and widgets.img.SetBrushFromTexture then
							widgets.img:SetBrushFromTexture(texObj, false)
						end
					end
				end
				if widgets.name then
					widgets.name:SetVisibility(ESlateVisibility.Visible)
					widgets.name:SetText(slot.DisplayName)
				end
				if widgets.jg then
					widgets.jg:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
				end
				if widgets.price then
					widgets.price:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
				end
				if widgets.btn then
					widgets.btn:SetVisibility(ESlateVisibility.Visible)
				end
			else
				if widgets.img then widgets.img:SetVisibility(ESlateVisibility.Collapsed) end
				if widgets.name then widgets.name:SetVisibility(ESlateVisibility.Collapsed) end
				if widgets.jg then widgets.jg:SetVisibility(ESlateVisibility.Collapsed) end
				if widgets.price then widgets.price:SetVisibility(ESlateVisibility.Collapsed) end
				if widgets.btn then widgets.btn:SetVisibility(ESlateVisibility.Collapsed) end
			end
		end
	end
	if self.TextBlock_111 then
		self.TextBlock_111:SetText(tostring(pageIndex))
	end
	if self.Button_78 then
		self.Button_78:SetVisibility(pageIndex > 1 and ESlateVisibility.Visible or ESlateVisibility.Collapsed)
	end
	if self.Button_201 then
		self.Button_201:SetVisibility(pageIndex < #OASIS_PET_PAGES and ESlateVisibility.Visible or ESlateVisibility.Collapsed)
	end
end

--- 设置支付模式。只接受 coin（金币购买）与 voucher（自选券兑换）两种合法值。
--- @param paymentMode string 目标支付模式
--- @return boolean 是否设置成功
function ShanDian_CWLZB:SetPaymentMode(paymentMode)
	if paymentMode ~= PAYMENT_MODE_COIN and paymentMode ~= PAYMENT_MODE_VOUCHER then
		ugcprint("【ShanDian_CWLZB+SetPaymentMode】错误: 非法支付模式, Mode=" .. tostring(paymentMode))
		return false
	end
	self._paymentMode = paymentMode
	if self.bInitDoOnce then
		self:ApplyPaymentModeUI()
	end
	return true
end

--- 读取当前支付模式，未设置时按金币模式处理。
--- @return string 当前支付模式
function ShanDian_CWLZB:GetPaymentMode()
	return self._paymentMode or PAYMENT_MODE_COIN
end

--- 按当前支付模式刷新宠物页展示：有商品的槽位展示底板与价格，空槽保持隐藏。
--- @return nil 无返回值
function ShanDian_CWLZB:ApplyPaymentModeUI()
	local slotWidgets = self:GetSlotWidgets()
	for idx = 1, 8 do
		local widgets = slotWidgets[idx]
		local slot = self:GetCurrentSlotConfig(idx)
		if widgets then
			if slot then
				if widgets.jg then
					widgets.jg:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
				end
				if widgets.price then
					widgets.price:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
					widgets.price:SetText(self:GetSlotPriceText(idx))
				end
			else
				if widgets.jg then widgets.jg:SetVisibility(ESlateVisibility.Collapsed) end
				if widgets.price then widgets.price:SetVisibility(ESlateVisibility.Collapsed) end
			end
		end
	end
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
	if self.Btn_Slot4 then self.Btn_Slot4.OnMouseButtonDownEvent:Bind(self.Btn_Slot4_OnMouseButtonDownEvent, self); end
	if self.Btn_Slot5 then self.Btn_Slot5.OnMouseButtonDownEvent:Bind(self.Btn_Slot5_OnMouseButtonDownEvent, self); end
	if self.Btn_Slot6 then self.Btn_Slot6.OnMouseButtonDownEvent:Bind(self.Btn_Slot6_OnMouseButtonDownEvent, self); end
	if self.Btn_Slot7 then self.Btn_Slot7.OnMouseButtonDownEvent:Bind(self.Btn_Slot7_OnMouseButtonDownEvent, self); end
	if self.Btn_Slot8 then self.Btn_Slot8.OnMouseButtonDownEvent:Bind(self.Btn_Slot8_OnMouseButtonDownEvent, self); end
	-- [Editor Generated Lua] BindingProperty End;

	UGCEventSystem:AddListener("OasisPetPurchaseFlagsUpdated", self.OnOasisPetPurchaseFlagsUpdated, self);
	
	-- [Editor Generated Lua] BindingEvent Begin:
	
	
	-- [Editor Generated Lua] BindingEvent End;
end

--- 购买标记同步后刷新绿洲币宠物价格文本。
---@param purchaseFlags number 客户端最新购买标记位
function ShanDian_CWLZB:OnOasisPetPurchaseFlagsUpdated(purchaseFlags)
	local refreshOk, refreshError = pcall(function()
		local slotWidgets = self:GetSlotWidgets()
		for idx = 1, 8 do
			local widgets = slotWidgets[idx]
			if widgets and widgets.price and self:GetCurrentSlotConfig(idx) then
				widgets.price:SetText(self:GetSlotPriceText(idx))
			end
		end
	end)
	if not refreshOk then
		ugcprint("【ShanDian_CWLZB+OnOasisPetPurchaseFlagsUpdated】错误: 刷新绿洲币宠物售罄文本失败, Error=" .. tostring(refreshError))
	end
end

--- 确认页自行关闭后回填：仅当父页记录的仍是该实例时清空引用。
--- @param confirmUI userdata 关闭的确认页实例
--- @return nil 无返回值
function ShanDian_CWLZB:OnConfirmClosed(confirmUI)
	if self._confirmUI == confirmUI then
		self._confirmUI = nil
	end
end

--- 关闭宠物页：同步关闭唯一确认页，并只在控制器引用仍指向自身时清空引用。
--- 不触碰服务端券兑换锁，锁的生命周期完全由 CF_KHDRPC 事务控制。
--- @param reason string 关闭原因（日志用）
--- @return nil 无返回值
function ShanDian_CWLZB:ClosePage(reason)
	local closeReason = tostring(reason or "ClosePage") -- 本次关闭原因
	local confirmUI = self._confirmUI -- 父页唯一的确认页实例
	self._confirmUI = nil
	if confirmUI and UGCObjectUtility.IsObjectValid(confirmUI) then
		if confirmUI.CloseFromParent then
			confirmUI:CloseFromParent(closeReason)
		else
			UGCWidgetManagerSystem.HideWidget(confirmUI)
			UGCWidgetManagerSystem.DestroyWidget(confirmUI)
		end
	end
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self) -- 创建本页的本地控制器
	if PlayerController and PlayerController._oasisPetShopPage == self then
		PlayerController._oasisPetShopPage = nil
	end
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【ShanDian_CWLZB+ClosePage】出口: 宠物页已关闭, Reason=" .. closeReason)
end

function ShanDian_CWLZB:Destruct()
	UIMotionKit.Release(self)
	UGCEventSystem:RemoveListener("OasisPetPurchaseFlagsUpdated", self.OnOasisPetPurchaseFlagsUpdated, self)
	-- 页面被外部销毁时仍要带走确认页，避免残留独立层级弹窗。
	local confirmUI = self._confirmUI
	self._confirmUI = nil
	if confirmUI and UGCObjectUtility.IsObjectValid(confirmUI) then
		if confirmUI.CloseFromParent then
			confirmUI:CloseFromParent("ParentDestruct")
		else
			UGCWidgetManagerSystem.HideWidget(confirmUI)
			UGCWidgetManagerSystem.DestroyWidget(confirmUI)
		end
	end
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self) -- 当前本地控制器
	if PlayerController and PlayerController._oasisPetShopPage == self then
		PlayerController._oasisPetShopPage = nil
	end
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

function ShanDian_CWLZB:TextBlock_112_Text(ReturnValue)
	return self:GetSlotPriceText(1)
end

function ShanDian_CWLZB:TextBlock_114_Text(ReturnValue)
	return self:GetSlotPriceText(2)
end

function ShanDian_CWLZB:TextBlock_115_Text(ReturnValue)
	return self:GetSlotPriceText(3)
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
	self:ClosePage("SwitchToDaoJu")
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
	self:ClosePage("SwitchToFuLi")
	--[[ output log disabled ]]
	return nil
end
--- 关闭按钮 → 隐藏并销毁当前UI，恢复默认主界面布局
function ShanDian_CWLZB:Image_686_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【ShanDian_CWLZB+Image_686_OnMouseButtonDownEvent】=== 开始[关闭当前UI] ===")
	-- 恢复默认主界面布局
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	WidgetLayoutHelper.SetLayout(DefaultLayoutPath)
	self:ClosePage("CloseButton")
	ugcprint("【ShanDian_CWLZB+Image_686_OnMouseButtonDownEvent】=== [关闭当前UI]完毕 ===")
	return nil
end
-- function ShanDian_DJLZB:Tick(MyGeometry, InDeltaTime)
-- end
-- function ShanDian_DJLZB:Destruct()
-- end
-- [Editor Generated Lua] function define Begin:
--- Button_78 → 上一页
function ShanDian_CWLZB:Button_78_OnReleased()
	local current = self._currentPage or 1
	if current > 1 then
		self._currentPage = current - 1
		self:ApplyPageUI()
		self:ApplyPaymentModeUI()
	end
	return nil
end

--- Button_201 → 下一页
function ShanDian_CWLZB:Button_201_OnReleased()
	local current = self._currentPage or 1
	if current < #OASIS_PET_PAGES then
		self._currentPage = current + 1
		self:ApplyPageUI()
		self:ApplyPaymentModeUI()
	end
	return nil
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
	self:ClosePage("SwitchToCWJB")
	--[[ output log disabled ]]
	return nil;
end

--- 打开确认购买UI并加载商品数据（作为DJLZB的子UI）
---@param RowName string 商品行名
local function OpenQueRenUI(self, RowName)
	local oldConfirmUI = self._confirmUI -- 父页唯一确认页实例
	self._confirmUI = nil
	if oldConfirmUI and UGCObjectUtility.IsObjectValid(oldConfirmUI) then
		if oldConfirmUI.CloseFromParent then
			oldConfirmUI:CloseFromParent("ReplaceConfirm")
		else
			UGCWidgetManagerSystem.HideWidget(oldConfirmUI)
			UGCWidgetManagerSystem.DestroyWidget(oldConfirmUI)
		end
	end
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【ShanDian_CWJB+OpenQueRenUI】错误: PlayerController为空")
		return
	end
	-- 普通入口打开确认页时按最新券库存决定支付方式：有券优先券，无券走官方绿洲币购买。
	-- 库存读取失败或返回值异常属于未知态，不得按 0 回退币购，直接提示并放弃本次打开。
	local paymentMode = self:GetPaymentMode() -- 本次确认页实际支付模式
	if paymentMode == PAYMENT_MODE_COIN then
		local voucherCount = self:ReadVoucherCount() -- 打开确认页瞬间的券数量
		if voucherCount == nil then
			ugcprint("【ShanDian_CWLZB+OpenQueRenUI】错误: 自选券库存未知，取消本次打开, RowName=" .. tostring(RowName))
			CF_FWDRPC.ClientShowTiShi(PlayerController, "背包状态异常，请稍后重试")
			return
		end
		self._voucherAvailable = voucherCount > 0
		self:ApplyPaymentModeUI() -- 页面价格与本次路由使用同一库存快照
		if voucherCount > 0 then
			paymentMode = PAYMENT_MODE_VOUCHER
		end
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
	self._confirmUI = QueRenUI
	QueRenUI:AddToViewport(501)
	-- 传入商品行名、本次确定的支付模式与父页引用；确认页据此决定币购或券兑换。
	QueRenUI:LoadProductData(RowName, paymentMode, self)
	-- 将QueRen叠加到DJLZB上面（ZOrder 501 > DJLZB的500）
	
	--[[ output log disabled ]]
	--[[ output log disabled ]]
end

function ShanDian_CWLZB:Image_207_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	return nil;
end
local function HandleSlotClick(self, slotIndex)
	local slot = self:GetCurrentSlotConfig(slotIndex)
	if not slot or IsOasisPetSoldOut(self, slot.RowName) then
		return nil
	end
	OpenQueRenUI(self, slot.RowName)
	return nil
end

function ShanDian_CWLZB:QLCWD_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	return HandleSlotClick(self, 1)
end

function ShanDian_CWLZB:BHCWD_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	return HandleSlotClick(self, 2)
end

function ShanDian_CWLZB:HLCWD_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	return HandleSlotClick(self, 3)
end

function ShanDian_CWLZB:Btn_Slot4_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	return HandleSlotClick(self, 4)
end

function ShanDian_CWLZB:Btn_Slot5_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	return HandleSlotClick(self, 5)
end

function ShanDian_CWLZB:Btn_Slot6_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	return HandleSlotClick(self, 6)
end

function ShanDian_CWLZB:Btn_Slot7_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	return HandleSlotClick(self, 7)
end

function ShanDian_CWLZB:Btn_Slot8_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	return HandleSlotClick(self, 8)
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
