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

function ShanDian_FL:Construct()
    self.ChonWuButton_173.OnClicked:Add(self.ChonWuButton_173_OnClicked, self);
	self.DaoJuButton_174.OnClicked:Add(self.DaoJuButton_174_OnClicked, self);
	self.FuLiButton_175.OnClicked:Add(self.FuLiButton_175_OnClicked, self);
	-- 切换到商店主界面布局
	local ShopLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C')
	UGCWidgetManagerSystem.SetWidgetLayout(ShopLayoutPath)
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
	ugcprint("【ShanDian_FL+JinBi_Text】=== 开始[读取金币属性] ===")
	local Gold = 0
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local PlayerPawn = PlayerController:K2_GetPawn()
		if PlayerPawn then
			Gold = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "Gold") or 0
		end
	end
	ugcprint("【ShanDian_FL+JinBi_Text】Gold=" .. tostring(Gold))
	local GoldText = CurrencyFormatter.FormatGold(Gold)
	ugcprint("【ShanDian_FL+JinBi_Text】数据层: GoldText=" .. tostring(GoldText))
	ugcprint("【ShanDian_FL+JinBi_Text】=== [读取金币属性]完毕 ===")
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
	ugcprint("【ShanDian_FL+ChonWuButton_173_OnClicked】=== 开始[跳转宠物页] ===")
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
	ugcprint("【ShanDian_FL+ChonWuButton_173_OnClicked】宠物页已打开，关闭当前页")
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【ShanDian_FL+ChonWuButton_173_OnClicked】=== [跳转宠物页]完毕 ===")
	return nil
end

-- 道具按钮 → 跳转道具页 ShanDian_DJ
function ShanDian_FL:DaoJuButton_174_OnClicked()
	ugcprint("【ShanDian_FL+DaoJuButton_174_OnClicked】=== 开始[跳转道具页] ===")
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
	ugcprint("【ShanDian_FL+DaoJuButton_174_OnClicked】道具页已打开，关闭当前页")
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【ShanDian_FL+DaoJuButton_174_OnClicked】=== [跳转道具页]完毕 ===")
	return nil
end

-- 福利按钮（已在当前页，不跳转）
function ShanDian_FL:FuLiButton_175_OnClicked()
	ugcprint("【ShanDian_FL+FuLiButton_175_OnClicked】已在福利页，忽略跳转")
	return nil
end

--- 月卡购买按钮 → 使用绿洲币购买月卡（ProductID=9000017）
function ShanDian_FL:Image_528_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【ShanDian_FL+Image_528_OnMouseButtonDownEvent】=== 开始[购买月卡] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【ShanDian_FL+Image_528_OnMouseButtonDownEvent】错误: PlayerController为空")
		return nil
	end
	-- 检查绿洲币是否足够（月卡价格=300）
	local PlayerKey = PlayerController.PlayerKey
	local MyTicket = 0
	if PlayerKey then
		MyTicket = UGCCommoditySystem.GetTicket(PlayerKey) or 0
	end
	ugcprint("【ShanDian_FL+Image_528_OnMouseButtonDownEvent】PlayerKey=" .. tostring(PlayerKey) .. ", 当前绿洲币=" .. tostring(MyTicket))
	if MyTicket < 300 then
		ugcprint("【ShanDian_FL+Image_528_OnMouseButtonDownEvent】绿洲币不足，需要300，当前" .. tostring(MyTicket))
		ugcprint("【ShanDian_FL+Image_528_OnMouseButtonDownEvent】=== [购买月卡]完毕(余额不足) ===")
		return nil
	end
	-- 发起购买（客户端接口，回调由PlayerGetMSCard.OnBuyMonthOrSeasonCard处理）
	local ItemIcon = '/pet_paradise/Asset/PhotoUI/CardOfReward/MonthCard.MonthCard'
	local ItemDesc = '所有打工区域基础收益永久 + 20%，打工经验永久 + 30%每日可免费领取 1 次全能营养剂'
	UGCCommoditySystem.BuyUGCCommodity2(9000017, ItemIcon, ItemDesc, 1)
	ugcprint("【ShanDian_FL+Image_528_OnMouseButtonDownEvent】购买月卡请求已发送")
	-- 打开月卡弹窗UI
	ugcprint("【ShanDian_FL+Image_528_OnMouseButtonDownEvent】=== [购买月卡]完毕 ===")
	return nil
end

--- 季卡购买按钮 → 使用绿洲币购买季卡（ProductID=9000018）
function ShanDian_FL:Image_582_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【ShanDian_FL+Image_582_OnMouseButtonDownEvent】=== 开始[购买季卡] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【ShanDian_FL+Image_582_OnMouseButtonDownEvent】错误: PlayerController为空")
		return nil
	end
	-- 检查绿洲币是否足够（季卡价格=880）
	local PlayerKey = PlayerController.PlayerKey
	local MyTicket = 0
	if PlayerKey then
		MyTicket = UGCCommoditySystem.GetTicket(PlayerKey) or 0
	end
	ugcprint("【ShanDian_FL+Image_582_OnMouseButtonDownEvent】PlayerKey=" .. tostring(PlayerKey) .. ", 当前绿洲币=" .. tostring(MyTicket))
	if MyTicket < 880 then
		ugcprint("【ShanDian_FL+Image_582_OnMouseButtonDownEvent】绿洲币不足，需要880，当前" .. tostring(MyTicket))
		ugcprint("【ShanDian_FL+Image_582_OnMouseButtonDownEvent】=== [购买季卡]完毕(余额不足) ===")
		return nil
	end
	-- 发起购买（客户端接口，回调由PlayerGetMSCard.OnBuyMonthOrSeasonCard处理）
	local ItemIcon = '/pet_paradise/Asset/PhotoUI/CardOfReward/SeasonCard.SeasonCard'
	local ItemDesc = '打工收益卡 1 张 + 高级托管卡 1 张；所有打工区域基础收益永久 + 50%，打工经验永久 + 60%'
	UGCCommoditySystem.BuyUGCCommodity2(9000018, ItemIcon, ItemDesc, 1)
	ugcprint("【ShanDian_FL+Image_582_OnMouseButtonDownEvent】购买季卡请求已发送")
	ugcprint("【ShanDian_FL+Image_582_OnMouseButtonDownEvent】=== [购买季卡]完毕 ===")
	return nil
end

--- 关闭按钮 → 隐藏并销毁当前UI，恢复默认主界面布局
function ShanDian_FL:Image_686_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【ShanDian_FL+Image_686_OnMouseButtonDownEvent】=== 开始[关闭当前UI] ===")
	-- 恢复默认主界面布局
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	UGCWidgetManagerSystem.SetWidgetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【ShanDian_FL+Image_686_OnMouseButtonDownEvent】=== [关闭当前UI]完毕 ===")
	return nil
end

-- function ShanDian_FL:Tick(MyGeometry, InDeltaTime)

-- end

-- function ShanDian_FL:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:

-- 获取玩家月卡天数（属性MonthlyCard），整数+天
function ShanDian_FL:TextBlock_230_Text(ReturnValue)
	local ugcprint = LimitedLog.CreatePrinter(self, "TextBlock_230_Text") -- 当前文本返回日志共计最多输出三条
	ugcprint("【ShanDian_FL+TextBlock_230_Text】=== 开始[读取月卡天数] ===")
	local MonthlyCard = 0
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local PlayerPawn = PlayerController:K2_GetPawn()
		if PlayerPawn then
			MonthlyCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "MonthlyCard") or 0
		end
	end
	MonthlyCard = math.floor(MonthlyCard)
	ugcprint("【ShanDian_FL+TextBlock_230_Text】月卡天数=" .. tostring(MonthlyCard))
	ugcprint("【ShanDian_FL+TextBlock_230_Text】=== [读取月卡天数]完毕 ===")
	return tostring(MonthlyCard) .. "天"
end

-- 获取玩家季卡天数（属性SeasonalCard），整数+天
function ShanDian_FL:TextBlock_314_Text(ReturnValue)
	local ugcprint = LimitedLog.CreatePrinter(self, "TextBlock_314_Text") -- 当前文本返回日志共计最多输出三条
	ugcprint("【ShanDian_FL+TextBlock_314_Text】=== 开始[读取季卡天数] ===")
	local SeasonalCard = 0
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local PlayerPawn = PlayerController:K2_GetPawn()
		if PlayerPawn then
			SeasonalCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "SeasonalCard") or 0
		end
	end
	SeasonalCard = math.floor(SeasonalCard)
	ugcprint("【ShanDian_FL+TextBlock_314_Text】季卡天数=" .. tostring(SeasonalCard))
	ugcprint("【ShanDian_FL+TextBlock_314_Text】=== [读取季卡天数]完毕 ===")
	return tostring(SeasonalCard) .. "天"
end

-- [Editor Generated Lua] function define End;

return ShanDian_FL
