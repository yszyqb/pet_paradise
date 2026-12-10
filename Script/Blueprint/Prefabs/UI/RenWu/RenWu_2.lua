---@class RenWu_2_C:UUserWidget
---@field Button_54 UButton
---@field Button_98 UButton
---@field Image_48 UImage
---@field Image_386 UImage
---@field RenWuLan RenWuLan_C
---@field TextBlock_95 UTextBlock
--Edit Below--
local WidgetLayoutHelper = require("Script.Common.Utils.WidgetLayoutHelper") -- 主界面布局统一切换器（幂等 + 失败重试 + 延迟兜底）
local RenWu_1 = { bInitDoOnce = false }
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）

--- 获得道具提示卡配置（与网页稿 1:1：420x232 @(1350,403)，2.6s 自动收起，点卡片立即收起）。
--- 控件名与 RenWu_2 蓝图内控件一致；任一缺失只跳过提示卡，不影响领奖主流程。
local ITEM_GET_WIDGET_NAMES = {
	Wrapper = "CanvasPanel_ItemGet",         -- 全屏空容器，只负责整块显隐
	Card = "CanvasPanel_ItemGetCard",        -- 卡片本体，动效作用在这一层
	Item1 = "CanvasPanel_ItemGetItem1",      -- 左侧道具块（翻倍卡）
	Item2 = "CanvasPanel_ItemGetItem2",      -- 右侧道具块（金币）
	ClickTarget = "Image_ItemGetCard",       -- 卡片底图，点击立即收起
}
local ITEM_GET_HOLD_SECONDS = 2.6 -- 停留时长，与网页 GET_HOLD_MS 一致
local ITEM_GET_ITEM_DELAYS = { 0.24, 0.36 } -- 两件道具的飘落起始延迟，与网页 .gitem animation-delay 一致
local ITEM_GET_CARD_FROM_SCALE = 0.86 -- 卡片入场起始缩放（网页 scale(.96) + 透视翻牌，UMG 无 3D 旋转，用放大替代）
local ITEM_GET_CARD_OFFSET_Y = -14 -- 卡片入场起始纵向偏移（像素）
local ITEM_GET_ITEM_FROM_SCALE = 0.88 -- 道具飘落起始缩放
local ITEM_GET_ITEM_OFFSET_Y = -90 -- 道具飘落起始纵向偏移（像素）

function RenWu_1:Construct()
	self:InitMotion()
	-- 切换到商店主界面布局
	local ShopLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C')
	WidgetLayoutHelper.SetLayout(ShopLayoutPath)
	self.Button_54.OnClicked:Add(self.Button_54_OnClicked, self);
	self.Button_98.OnClicked:Add(self.Button_98_OnClicked, self);
	self:LuaInit();
	self:BindItemGetCardClick();
end

--- 注册每日完美打工计数变化回调，并在客户端属性同步后立即刷新界面。
--- @return boolean 是否注册成功
function RenWu_1:RegisterPerfectWorkCountChangedDelegate()
	ugcprint("【RenWu_2+RegisterPerfectWorkCountChangedDelegate】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self.HasAuthority and self:HasAuthority() or "Unavailable"))
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self) -- 当前本地玩家控制器。
	local PlayerPawn = PlayerController and PlayerController:K2_GetPawn() or nil -- 当前本地玩家角色。
	if not PlayerPawn then
		ugcprint("【RenWu_2+RegisterPerfectWorkCountChangedDelegate】错误: PlayerPawn为空, PlayerController=" .. tostring(PlayerController))
		return false
	end
	local registerOk, changedDelegate = pcall(function() -- 属性变化委托注册结果与代理句柄。
		return UGCAttributeSystem.AddGameAttributeChangedDelegate(PlayerPawn, "DaylityPerfectWorkCount", function(AttributeOwner, AttrName, CurValue)
			ugcprint("【RenWu_2+OnPerfectWorkCountChanged】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(AttributeOwner and AttributeOwner:HasAuthority()) .. ", AttributeOwner=" .. tostring(AttributeOwner) .. ", AttrName=" .. tostring(AttrName) .. ", CurValue=" .. tostring(CurValue))
			local normalizedValue = math.floor(tonumber(CurValue) or 0) -- 客户端界面使用的整数计数。
			local displayValue = math.min(normalizedValue, 5) -- 文本展示上限。
			self.TextBlock_95:SetText(string.format("(%d / 5)", displayValue))
			self:RefreshPerfectWorkState()
			ugcprint("【RenWu_2+OnPerfectWorkCountChanged】出口: normalizedValue=" .. tostring(normalizedValue) .. ", displayValue=" .. tostring(displayValue))
		end)
	end)
	if not registerOk or not changedDelegate then
		ugcprint("【RenWu_2+RegisterPerfectWorkCountChangedDelegate】错误: 注册失败, Error=" .. tostring(changedDelegate))
		return false
	end
	self.PerfectWorkCountChangedOwner = PlayerPawn -- 委托所属角色，销毁界面时用于解绑。
	self.PerfectWorkCountChangedDelegate = changedDelegate -- 属性变化代理句柄。
	ugcprint("【RenWu_2+RegisterPerfectWorkCountChangedDelegate】出口: 注册成功, PlayerPawn=" .. tostring(PlayerPawn) .. ", Delegate=" .. tostring(changedDelegate))
	return true
end

--- 移除每日完美打工计数变化回调，供所有界面销毁路径复用。
--- @return boolean 是否移除成功
function RenWu_1:UnregisterPerfectWorkCountChangedDelegate()
	ugcprint("【RenWu_2+UnregisterPerfectWorkCountChangedDelegate】入口: self=" .. tostring(self) .. ", Delegate=" .. tostring(self.PerfectWorkCountChangedDelegate))
	if self.PerfectWorkCountChangedOwner and self.PerfectWorkCountChangedDelegate then
		local removeOk, removeError = pcall(function() -- 属性变化委托移除结果与错误信息。
			UGCAttributeSystem.RemoveGameAttributeChangedDelegate(self.PerfectWorkCountChangedOwner, "DaylityPerfectWorkCount", self.PerfectWorkCountChangedDelegate)
		end)
		if not removeOk then
			ugcprint("【RenWu_2+UnregisterPerfectWorkCountChangedDelegate】错误: 移除委托失败, Error=" .. tostring(removeError))
			return false
		else
			ugcprint("【RenWu_2+UnregisterPerfectWorkCountChangedDelegate】关键数据: 每日完美打工计数委托已移除")
		end
	else
		ugcprint("【RenWu_2+UnregisterPerfectWorkCountChangedDelegate】分支: 无已注册委托, 跳过移除")
	end
	self.PerfectWorkCountChangedOwner = nil
	self.PerfectWorkCountChangedDelegate = nil
	ugcprint("【RenWu_2+UnregisterPerfectWorkCountChangedDelegate】出口: 移除成功")
	return true
end

--- 销毁界面前移除每日完美打工计数变化回调。
--- @return nil
function RenWu_1:Destruct()
	UIMotionKit.Release(self)
	-- 作废尚未触发的提示卡定时器回调（飘落延迟 / 2.6s 收起），避免界面销毁后再操作控件。
	self.ItemGetSerial = (self.ItemGetSerial or 0) + 1
	ugcprint("【RenWu_2+Destruct】入口: self=" .. tostring(self))
	local unregisterOk = self:UnregisterPerfectWorkCountChangedDelegate() -- 销毁事件触发时的委托解绑结果。
	ugcprint("【RenWu_2+Destruct】出口: unregisterOk=" .. tostring(unregisterOk))
end


-- function RenWu_1:Tick(MyGeometry, InDeltaTime)

-- end

-- function RenWu_1:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function RenWu_1:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.TextBlock_95:BindingProperty("Text", self.TextBlock_95_Text, self);
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	
	-- [Editor Generated Lua] BindingEvent End;

	-- 跨天检测：如果跨天了向服务端请求重置每日打工计数
	self:TryResetDailyWorkCount()

	-- 初始化完美打工图标状态
	self:RefreshPerfectWorkState()
	self:RegisterPerfectWorkCountChangedDelegate()

	-- 注入父UI引用到RenWuLan，供页面切换时关闭当前页
	if self.RenWuLan then
		self.RenWuLan.ParentWidget = self
	end
end

--- 设置Image控件纹理的工具函数
---@param ImageWidget UImage 图片控件
---@param RelativePath string 图片资源相对路径（如 'Asset/UI/TaskList/TaskListBtnClaim.TaskListBtnClaim'）
function RenWu_1:SetImageTexture(ImageWidget, RelativePath)
	if not ImageWidget or not RelativePath then
		return
	end
	local FullPath = UGCGameSystem.GetUGCResourcesFullPath(RelativePath)
	local Texture = UGCObjectUtility.LoadObject(FullPath)
	if Texture then
		ImageWidget:SetBrushFromTexture(Texture, true)
	end
end

--- 每日任务跨天入口；实际重置已统一由服务端读档阶段基于 ExitTime 处理。
--- @return boolean 固定返回true，表示任务页无需请求重置
function RenWu_1:TryResetDailyWorkCount()
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self) -- 当前本地玩家控制器，仅用于日志上下文。
	local hasAuthority = PlayerController and PlayerController:HasAuthority() or false -- 当前界面所属控制器端侧。
	ugcprint("【RenWu_2+TryResetDailyWorkCount】入口: self=" .. tostring(self) .. ", PlayerController=" .. tostring(PlayerController) .. ", HasAuthority=" .. tostring(hasAuthority))
	ugcprint("【RenWu_2+TryResetDailyWorkCount】分支: 跨天计数已由PetActorDic.LoadPlayerArchive基于ExitTime处理，任务页不发送重置RPC")
	ugcprint("【RenWu_2+TryResetDailyWorkCount】出口: resetRequested=false")
	return true
end

--- 刷新完美打工任务状态（图标 + 按钮可用性）
function RenWu_1:RefreshPerfectWorkState()
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【RenWu_2+RefreshPerfectWorkState】错误: PlayerController为空")
		return
	end
	local PlayerPawn = PlayerController:K2_GetPawn()
	if not PlayerPawn then
		ugcprint("【RenWu_2+RefreshPerfectWorkState】错误: PlayerPawn为空")
		return
	end
	-- 检查是否已领取过（DaylityPerfectWorkCount=9999999为已领取标记）
	local DaylityPerfectWorkCount = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "DaylityPerfectWorkCount") or 0
	DaylityPerfectWorkCount = math.floor(DaylityPerfectWorkCount)
	if DaylityPerfectWorkCount >= 9999999 then
		--[[ output log disabled ]]
		self:SetImageTexture(self.Image_386, 'Asset/UI/TaskList/TaskListBtnDone.TaskListBtnDone')
		self.Button_98:SetIsEnabled(false)
		--[[ output log disabled ]]
		return
	end
	--[[ output log disabled ]]
	if DaylityPerfectWorkCount >= 5 then
		--[[ output log disabled ]]
		self:SetImageTexture(self.Image_386, 'Asset/UI/TaskList/TaskListBtnClaim.TaskListBtnClaim')
		self.Button_98:SetIsEnabled(true)
	else
		--[[ output log disabled ]]
		self:SetImageTexture(self.Image_386, 'Asset/UI/TaskList/TaskListBtnProgress.TaskListBtnProgress')
		self.Button_98:SetIsEnabled(false)
	end
	--[[ output log disabled ]]
end

--- 完美打工领取按钮 → 通过RPC转到服务端领取奖励
function RenWu_1:Button_98_OnClicked()
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【RenWu_2+Button_98_OnClicked】错误: PlayerController为空")
		return nil
	end
	local PlayerPawn = PlayerController:K2_GetPawn()
	if not PlayerPawn then
		ugcprint("【RenWu_2+Button_98_OnClicked】错误: PlayerPawn为空")
		return nil
	end
	-- 客户端检查是否已领取（GetGameAttributeValue 双端可用）
	local DaylityPerfectWorkCount = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "DaylityPerfectWorkCount") or 0
	DaylityPerfectWorkCount = math.floor(DaylityPerfectWorkCount)
	--[[ output log disabled ]]
	if DaylityPerfectWorkCount >= 9999999 then
		--[[ output log disabled ]]
		return nil
	end
	if DaylityPerfectWorkCount < 5 then
		--[[ output log disabled ]]
		--[[ output log disabled ]]
		return nil
	end
	-- 通过RPC调用服务端领取奖励
	UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "KHDRPC_Call", "ServerRPC_ClaimPerfectWorkReward")
	--[[ output log disabled ]]
	-- 乐观更新：客户端先切换图片和按钮状态
	self:SetImageTexture(self.Image_386, 'Asset/UI/TaskList/TaskListBtnDone.TaskListBtnDone')
	self.Button_98:SetIsEnabled(false)
	-- 获得道具提示（与网页稿一致：卡片翻出 + 两件道具依次飘落，2.6s 自动收起）
	self:PlayItemGetCard()
	--[[ output log disabled ]]
	return nil
end

-- 获取完美打工进度文本（格式：%d / 5）
function RenWu_1:TextBlock_95_Text(ReturnValue)
	local ugcprint = LimitedLog.CreatePrinter(self, "TextBlock_95_Text") -- 当前文本返回日志共计最多输出三条
	--[[ output log disabled ]]
	local DaylityPerfectWorkCount = 0
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local PlayerPawn = PlayerController:K2_GetPawn()
		if PlayerPawn then
			DaylityPerfectWorkCount = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "DaylityPerfectWorkCount") or 0
		end
	end
	DaylityPerfectWorkCount = math.floor(DaylityPerfectWorkCount)
	if DaylityPerfectWorkCount > 5 then
		DaylityPerfectWorkCount = 5
	end
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	return string.format("(%d / 5)", DaylityPerfectWorkCount)
end

--- 关闭按钮 → 隐藏并销毁当前UI，恢复默认主界面布局
function RenWu_1:Button_54_OnClicked()
	ugcprint("【RenWu_2+Button_54_OnReleased】=== 开始[关闭当前UI] ===")
	local unregisterOk = self:UnregisterPerfectWorkCountChangedDelegate() -- 主动关闭界面前的委托解绑结果。
	ugcprint("【RenWu_2+Button_54_OnReleased】关键数据: unregisterOk=" .. tostring(unregisterOk))
	-- 恢复默认主界面布局
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	WidgetLayoutHelper.SetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【RenWu_2+Button_54_OnReleased】=== [关闭当前UI]完毕 ===")
	return nil
end

-- [Editor Generated Lua] function define End;

--- 动效初始化：面板入场缓动 + 交互反馈绑定。
--- 仅做展示层反馈：BindButton 内部用事件追加（Add）而非覆盖，不影响既有点击逻辑；
--- 面板入场只改渲染属性（缩放/透明度），不触碰任何业务数据。
function RenWu_1:InitMotion()
	UIMotionKit.PlayPanelOpen(self, self)
	if self.Button_54 then
		UIMotionKit.BindButton(self, self.Button_54, { ExtraKey = "button_54" })
	end
	if self.Button_98 then
		UIMotionKit.BindButton(self, self.Button_98, { ExtraKey = "button_98" })
	end
end

--- 取控件：优先用 UMG 变量字段，取不到时回退到按控件名查找，并缓存到字段。
--- 提示卡控件不是蓝图变量，必须依赖这条回退路径。
--- @param WidgetName string 控件名
--- @return UWidget|nil 控件
function RenWu_1:ResolveWidget(WidgetName)
	local Widget = self[WidgetName]
	if Widget then
		return Widget
	end
	if self.GetWidgetFromName then
		local queryOk, FoundWidget = pcall(function()
			return self:GetWidgetFromName(WidgetName)
		end)
		if queryOk and FoundWidget then
			self[WidgetName] = FoundWidget
			return FoundWidget
		end
	end
	return nil
end

--- 收集提示卡控件（首次调用后缓存；缺关键控件返回 nil，调用方直接跳过）。
--- @return table|nil 控件表
function RenWu_1:GetItemGetWidgets()
	if self.ItemGetWidgets then
		return self.ItemGetWidgets
	end
	local Widgets = {}
	for Key, WidgetName in pairs(ITEM_GET_WIDGET_NAMES) do
		Widgets[Key] = self:ResolveWidget(WidgetName)
	end
	if not (Widgets.Wrapper and Widgets.Card) then
		ugcprint("【RenWu_2+GetItemGetWidgets】错误: 提示卡关键控件缺失，Wrapper=" .. tostring(Widgets.Wrapper) .. ", Card=" .. tostring(Widgets.Card))
		return nil
	end
	self.ItemGetWidgets = Widgets
	return Widgets
end

--- 播放「获得道具」提示卡。
--- 卡片：淡入 + 从右上枢轴放大 + 上移 14px 落位；两件道具：按网页延迟依次自上方飘落。
--- 重复调用（理论上按钮已禁用）会先作废旧序号，再用新序号重播，不会叠加。
--- @return nil
function RenWu_1:PlayItemGetCard()
	local Widgets = self:GetItemGetWidgets()
	if not Widgets then
		return
	end
	self:BindItemGetCardClick() -- Construct 时机控件若未就绪，这里补一次
	self.ItemGetSerial = (self.ItemGetSerial or 0) + 1
	local Serial = self.ItemGetSerial
	Widgets.Wrapper:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
	UIMotionKit.PlayFade(self, Widgets.Card, 0, 1, "Slow")
	UIMotionKit.PlayScale(self, Widgets.Card, 1.0, "Slow", "itemget_card", nil, ITEM_GET_CARD_FROM_SCALE)
	UIMotionKit.PlaySlide(self, Widgets.Card, 0, ITEM_GET_CARD_OFFSET_Y, 0, 0, "Slow")
	local Items = { Widgets.Item1, Widgets.Item2 }
	for Index = 1, #Items do
		local ItemWidget = Items[Index]
		local Delay = ITEM_GET_ITEM_DELAYS[Index] or 0
		if ItemWidget then
			UGCGameSystem.SetTimer(self, function()
				if self.ItemGetSerial ~= Serial then
					return
				end
				UIMotionKit.PlayFade(self, ItemWidget, 0, 1, "Slow")
				UIMotionKit.PlayScale(self, ItemWidget, 1.0, "Slow", "itemget_item" .. Index, nil, ITEM_GET_ITEM_FROM_SCALE)
				UIMotionKit.PlaySlide(self, ItemWidget, 0, ITEM_GET_ITEM_OFFSET_Y, 0, 0, "Slow")
			end, Delay, false)
		end
	end
	UGCGameSystem.SetTimer(self, function()
		if self.ItemGetSerial ~= Serial then
			return
		end
		self:HideItemGetCard()
	end, ITEM_GET_HOLD_SECONDS, false)
end

--- 收起提示卡：2.6s 到时与点击卡片共用。
--- @return nil
function RenWu_1:HideItemGetCard()
	local Widgets = self.ItemGetWidgets
	if not Widgets then
		return
	end
	self.ItemGetSerial = (self.ItemGetSerial or 0) + 1
	UIMotionKit.PlayFade(self, Widgets.Card, nil, 0, "Fast", function()
		Widgets.Wrapper:SetVisibility(ESlateVisibility.Collapsed)
		UIMotionKit.ResetWidgetRender(Widgets.Card)
	end)
end

--- 绑定「点卡片立即收起」；控件或其事件缺失时静默跳过（不挡领奖）。
--- 只绑一次：Construct 时机若控件还没就绪，首次播放提示卡时会再试一次。
--- @return nil
function RenWu_1:BindItemGetCardClick()
	if self.ItemGetClickBound then
		return
	end
	local ClickTarget = self:ResolveWidget(ITEM_GET_WIDGET_NAMES.ClickTarget)
	if not ClickTarget then
		return
	end
	local MouseDownEvent = ClickTarget.OnMouseButtonDownEvent
	if MouseDownEvent and MouseDownEvent.Bind then
		MouseDownEvent:Bind(self.Image_ItemGetCard_OnMouseButtonDown, self)
		self.ItemGetClickBound = true
	end
end

--- 点提示卡片 → 立即收起。
function RenWu_1:Image_ItemGetCard_OnMouseButtonDown(MyGeometry, MouseEvent, ReturnValue)
	self:HideItemGetCard()
	return nil
end

--- 取消本页面的入场动效：页签切换时由 RenWuLan 在 AddToViewport 后立刻调用。
--- 整屏淡入 + 缩放 + 列表错峰在切换页签时会被当成"闪一下"，直接落定即可。
--- @return nil
function RenWu_1:CancelEnterMotion()
	UIMotionKit.StopAll(self)
	UIMotionKit.ResetWidgetRender(self)
	if self.RenWuLan and self.RenWuLan.CancelEnterMotion then
		self.RenWuLan:CancelEnterMotion()
	end
end

return RenWu_1
