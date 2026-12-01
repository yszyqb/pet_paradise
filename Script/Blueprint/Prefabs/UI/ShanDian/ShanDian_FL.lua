---@class ShanDian_FL_C:UUserWidget
---@field ChonWuButton_173 UButton
---@field DaoJuButton_174 UButton
---@field FuLiButton_175 UButton
---@field Image_0 UImage
---@field Image_323 UImage
---@field Image_406 UImage
---@field Image_528 UImage
---@field Image_582 UImage
---@field Image_635 UImage
---@field Image_686 UImage
---@field JinBi UTextBlock
---@field LvZhuoBi UTextBlock
---@field TextBlock_230 UTextBlock
---@field TextBlock_314 UTextBlock
--Edit Below--
local WidgetLayoutHelper = require("Script.Common.Utils.WidgetLayoutHelper") -- 主界面布局统一切换器（幂等 + 失败重试 + 延迟兜底）
---@class ShanDian_FL_C:UUserWidget
---@field ChonWuButton_173 UButton
---@field DaoJuButton_174 UButton
---@field FuLiButton_175 UButton
---@field Image_323 UImage
---@field Image_406 UImage
---@field Image_528 UImage
---@field Image_582 UImage
---@field Image_635 UImage
---@field Image_686 UImage
---@field JinBi UTextBlock
---@field LvZhuoBi UTextBlock
---@field TextBlock_230 UTextBlock
---@field TextBlock_314 UTextBlock
local ShanDian_FL = { bInitDoOnce = false }
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具
local CurrencyFormatter = require("Script.Common.Utils.CurrencyFormatter")
local SeasonCardBenefitConfig = require("Script.Common.SeasonCardBenefitConfig") -- 季卡权益集中配置（含商城详情文案）
local MonthCardBenefitConfig = require("Script.Common.MonthCardBenefitConfig") -- 月卡权益集中配置（含商城详情文案）
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- 统一 UI 动效库（令牌由 MotionConfigTable 驱动）
local BackpackCapacityHelper = require("Script.Common.Utils.BackpackCapacityHelper") -- 【项5】背包容量统一守卫
local CommodityIconHelper = require("Script.Common.Utils.CommodityIconHelper") -- 绿洲币商品图标路径解析（官方二级确认弹窗用）

-- 绿洲币不足的处理口径（2026-11-26 用户确认）：月卡/季卡与商城普通商品完全一致——
-- 不在本地预检余额、也不自己弹提示/自己拉起充值界面，直接走
-- CommodityIconHelper.Buy → UGCCommoditySystem.BuyUGCCommodity2。
-- 官方文档《UGC商业化接口库》明确：BuyUGCCommodity2「自动检查玩家绿洲币余额，
-- 余额不足时显示充值提示」（非灰度且已开启充值权限时会弹充值界面；灰度用户直接返回余额不足错误）。
-- 因此本地余额校验与 ShowRechargeEntryUI 调用全部移除，避免和官方二次确认弹窗抢流程。

function ShanDian_FL:Construct()
	self:InitMotion()
    self.ChonWuButton_173.OnClicked:Add(self.ChonWuButton_173_OnClicked, self);
	self.DaoJuButton_174.OnClicked:Add(self.DaoJuButton_174_OnClicked, self);
	self.FuLiButton_175.OnClicked:Add(self.FuLiButton_175_OnClicked, self);
	-- 顶栏三页签动效绑定：悬停放大提亮 + 按下回压 + 释放回弹，三键共用同一套令牌与状态矩阵
	-- 说明：本界面三键点击后即销毁自身（跳转其它页或原地无操作），因此必须在 Destruct 里 Release，
	--       否则释放回弹/悬停缩放的 Tween 句柄会在控件销毁后悬挂。
	local CWBound = UIMotionKit.BindButton(self, self.ChonWuButton_173, { ExtraKey = "tab-cw" })
	local DJBound = UIMotionKit.BindButton(self, self.DaoJuButton_174, { ExtraKey = "tab-dj" })
	local FLBound = UIMotionKit.BindButton(self, self.FuLiButton_175, { ExtraKey = "tab-fl" })
	ugcprint("【ShanDian_FL+Construct】页签动效绑定结果: ChonWu=" .. tostring(CWBound)
		.. ", DaoJu=" .. tostring(DJBound) .. ", FuLi=" .. tostring(FLBound))
	-- 切换到商店主界面布局
	local ShopLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C')
	WidgetLayoutHelper.SetLayout(ShopLayoutPath)
	self:LuaInit();
end


function ShanDian_FL:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.JinBi:BindingProperty("Text", self.JinBi_Text, self);
	self.LvZhuoBi:BindingProperty("Text", self.LvZhuoBi_Text, self);
    self.Image_686.OnMouseButtonDownEvent:Bind(self.Image_686_OnMouseButtonDownEvent, self);
    self.Image_528.OnMouseButtonDownEvent:Bind(self.Image_528_OnMouseButtonDownEvent, self);
    self.Image_582.OnMouseButtonDownEvent:Bind(self.Image_582_OnMouseButtonDownEvent, self);
	self.TextBlock_230:BindingProperty("Text", self.TextBlock_230_Text, self);
	self.TextBlock_314:BindingProperty("Text", self.TextBlock_314_Text, self);
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	
	-- [Editor Generated Lua] BindingEvent End;
end


-- 获取玩家金币属性值
function ShanDian_FL:JinBi_Text(ReturnValue)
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
function ShanDian_FL:LvZhuoBi_Text(ReturnValue)
	-- ugcprint("【ShanDian_FL+LvZhuoBi_Text】=== 开始[读取绿洲币] ===")
	local Ticket = 0
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local PlayerKey = PlayerController.PlayerKey
		if PlayerKey then
			Ticket = UGCCommoditySystem.GetTicket(PlayerKey) or 0
			-- ugcprint("【ShanDian_FL+LvZhuoBi_Text】PlayerKey=" .. tostring(PlayerKey) .. ", 绿洲币=" .. tostring(Ticket))
		else
			-- ugcprint("【ShanDian_FL+LvZhuoBi_Text】警告: PlayerKey为空")
		end
	else
		-- ugcprint("【ShanDian_FL+LvZhuoBi_Text】警告: PlayerController为空")
	end
	-- ugcprint("【ShanDian_FL+LvZhuoBi_Text】=== [读取绿洲币]完毕 ===")
	return tostring(Ticket)
end

-- 宠物按钮 → 跳转宠物页 ShanDian_CW
function ShanDian_FL:ChonWuButton_173_OnClicked()
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【ShanDian_FL+ChonWuButton_173_OnClicked】错误: PlayerController为空")
		return nil
	end
	local CWClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_CWJB.ShanDian_CWJB_C'))
	if not CWClass then
		ugcprint("【ShanDian_FL+ChonWuButton_173_OnClicked】错误: 无法加载ShanDian_CWJB类")
		return nil
	end
	local CWUI = UserWidget.NewWidgetObjectBP(PlayerController, CWClass)
	if not CWUI then
		ugcprint("【ShanDian_FL+ChonWuButton_173_OnClicked】错误: 无法创建ShanDian_CWLZB实例")
		return nil
	end
	CWUI:AddToViewport(500)
	--[[ output log disabled ]]
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	--[[ output log disabled ]]
	return nil
end

-- 道具按钮 → 跳转道具页 ShanDian_DJ
function ShanDian_FL:DaoJuButton_174_OnClicked()
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【ShanDian_FL+DaoJuButton_174_OnClicked】错误: PlayerController为空")
		return nil
	end
	local DJClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_DJJB.ShanDian_DJJB_C'))
	if not DJClass then
		ugcprint("【ShanDian_FL+DaoJuButton_174_OnClicked】错误: 无法加载ShanDian_DJJB类")
		return nil
	end
	local DJUI = UserWidget.NewWidgetObjectBP(PlayerController, DJClass)
	if not DJUI then
		ugcprint("【ShanDian_FL+DaoJuButton_174_OnClicked】错误: 无法创建ShanDian_DJ实例")
		return nil
	end
	DJUI:AddToViewport(500)
	--[[ output log disabled ]]
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	--[[ output log disabled ]]
	return nil
end

-- 福利按钮（已在当前页，不跳转）
function ShanDian_FL:FuLiButton_175_OnClicked()
	--[[ output log disabled ]]
	return nil
end

--- 月卡购买按钮 → 使用绿洲币购买月卡（ProductID=9000017）
function ShanDian_FL:Image_528_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【ShanDian_FL+Image_528_OnMouseButtonDownEvent】错误: PlayerController为空")
		return nil
	end
	-- 绿洲币余额由官方二次确认弹窗自行校验：不足时会弹充值界面，与普通商品购买一致
	-- 发起购买（客户端接口，回调由PlayerGetMSCard.OnBuyMonthOrSeasonCard处理）
	-- 【项5】购买前置容量拦截：背包已满时提示且不发起扣币，避免扣币不到账
	local monthCapacityBlocked, monthCapacityTip = BackpackCapacityHelper.CheckGrantBlocked(PlayerController, 9000017)
	if monthCapacityBlocked then
		ugcprint("【ShanDian_FL+Image_528_OnMouseButtonDownEvent】分支: 背包已满或状态异常，拦截月卡购买")
		BackpackCapacityHelper.NotifyTip(PlayerController, monthCapacityTip)
		return nil
	end
	local ItemIcon = '/pet_paradise/Asset/PhotoUI/CardOfReward/MonthCard.MonthCard'
	-- 【文案集中维护】月卡商品详情改为从月卡权益配置读取，不再就地硬编码：
	-- 原硬编码只写「基础收益+20%、经验+30%、每日营养剂」，漏掉了购买礼包的两件道具
	-- （打工翻倍卡 8310012 + 基础托管卡 8310005），与实际发放口径脱节。
	local ItemDesc = MonthCardBenefitConfig.GetShopDetailText()
	ugcprint("【ShanDian_FL+Image_528_OnMouseButtonDownEvent】关键数据: 月卡商品详情文案=" .. tostring(ItemDesc))
	CommodityIconHelper.Buy(9000017, ItemIcon, ItemDesc, 1, "ShanDian_FL_MonthCard")
	--[[ output log disabled ]]
	-- 打开月卡弹窗UI
	--[[ output log disabled ]]
	return nil
end

--- 季卡购买按钮 → 使用绿洲币购买季卡（ProductID=9000018）
function ShanDian_FL:Image_582_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【ShanDian_FL+Image_582_OnMouseButtonDownEvent】错误: PlayerController为空")
		return nil
	end
	-- 绿洲币余额由官方二次确认弹窗自行校验：不足时会弹充值界面，与普通商品购买一致
	-- 发起购买（客户端接口，回调由PlayerGetMSCard.OnBuyMonthOrSeasonCard处理）
	-- 【项5】购买前置容量拦截：背包已满时提示且不发起扣币，避免扣币不到账
	local seasonCapacityBlocked, seasonCapacityTip = BackpackCapacityHelper.CheckGrantBlocked(PlayerController, 9000018)
	if seasonCapacityBlocked then
		ugcprint("【ShanDian_FL+Image_582_OnMouseButtonDownEvent】分支: 背包已满或状态异常，拦截季卡购买")
		BackpackCapacityHelper.NotifyTip(PlayerController, seasonCapacityTip)
		return nil
	end
	local ItemIcon = '/pet_paradise/Asset/PhotoUI/CardOfReward/SeasonCard.SeasonCard'
	-- 【项1】季卡商品详情文案改为从季卡权益集中配置读取，不再就地硬编码：
	-- 原硬编码字符串漏写了每日奖励条目（每日 1 张完美打工卡 + 每日 8 小时离线托管），
	-- 与配置表 UGCObject.1021.ItemDesc 脱节，导致商城季卡详情看不到每日奖励。
	local ItemDesc = SeasonCardBenefitConfig.GetShopDetailText()
	ugcprint("【ShanDian_FL+Image_582_OnMouseButtonDownEvent】关键数据: 季卡商品详情文案=" .. tostring(ItemDesc))
	CommodityIconHelper.Buy(9000018, ItemIcon, ItemDesc, 1, "ShanDian_FL_SeasonCard")
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	return nil
end

--- 关闭按钮 → 隐藏并销毁当前UI，恢复默认主界面布局
function ShanDian_FL:Image_686_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【ShanDian_FL+Image_686_OnMouseButtonDownEvent】=== 开始[关闭当前UI] ===")
	-- 恢复默认主界面布局
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	WidgetLayoutHelper.SetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【ShanDian_FL+Image_686_OnMouseButtonDownEvent】=== [关闭当前UI]完毕 ===")
	return nil
end

-- function ShanDian_FL:Tick(MyGeometry, InDeltaTime)

-- end

-- 控件销毁收尾：停掉本宿主下全部 Tween 并复位渲染状态，避免句柄悬挂（Map.h:586 断言风险）
function ShanDian_FL:Destruct()
	local Released = UIMotionKit.Release(self)
	ugcprint("【ShanDian_FL+Destruct】已释放宿主动效资源，动效数=" .. tostring(Released))
end

-- [Editor Generated Lua] function define Begin:

-- 获取玩家月卡天数（属性MonthlyCard），整数+天
function ShanDian_FL:TextBlock_230_Text(ReturnValue)
	local ugcprint = LimitedLog.CreatePrinter(self, "TextBlock_230_Text") -- 当前文本返回日志共计最多输出三条
	--[[ output log disabled ]]
	local MonthlyCard = 0
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local PlayerPawn = PlayerController:K2_GetPawn()
		if PlayerPawn then
			MonthlyCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "MonthlyCard") or 0
		end
	end
	MonthlyCard = math.floor(MonthlyCard)
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	return tostring(MonthlyCard) .. "天"
end

-- 获取玩家季卡天数（属性SeasonalCard），整数+天
function ShanDian_FL:TextBlock_314_Text(ReturnValue)
	local ugcprint = LimitedLog.CreatePrinter(self, "TextBlock_314_Text") -- 当前文本返回日志共计最多输出三条
	--[[ output log disabled ]]
	local SeasonalCard = 0
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local PlayerPawn = PlayerController:K2_GetPawn()
		if PlayerPawn then
			SeasonalCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "SeasonalCard") or 0
		end
	end
	SeasonalCard = math.floor(SeasonalCard)
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	return tostring(SeasonalCard) .. "天"
end

-- [Editor Generated Lua] function define End;

--- 动效初始化：面板入场缓动 + 交互反馈绑定。
--- 仅做展示层反馈：BindButton 内部用事件追加（Add）而非覆盖，不影响既有点击逻辑；
--- 面板入场只改渲染属性（缩放/透明度），不触碰任何业务数据。
function ShanDian_FL:InitMotion()
	UIMotionKit.PlayPanelOpen(self, self)
	if self.ChonWuButton_173 then
		UIMotionKit.BindButton(self, self.ChonWuButton_173, { ExtraKey = "chonwubutton_173" })
	end
	if self.DaoJuButton_174 then
		UIMotionKit.BindButton(self, self.DaoJuButton_174, { ExtraKey = "daojubutton_174" })
	end
	if self.FuLiButton_175 then
		UIMotionKit.BindButton(self, self.FuLiButton_175, { ExtraKey = "fulibutton_175" })
	end
end

return ShanDian_FL
