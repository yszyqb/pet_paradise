---@class RenWu_1_C:UUserWidget
---@field Button_54 UButton
---@field Button_98 UButton
---@field Image_0 UImage
---@field Image_48 UImage
---@field Image_386 UImage
---@field RenWuLan RenWuLan_C
---@field TextBlock_391 UTextBlock
--Edit Below--
local WidgetLayoutHelper = require("Script.Common.Utils.WidgetLayoutHelper") -- 主界面布局统一切换器（幂等 + 失败重试 + 延迟兜底）
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）
local NewPlayerTutorial = require("Script.Common.Utils.NewPlayerTutorial") -- 新手引导状态（新手任务页签的进度来源）
local RenWu_1 = { bInitDoOnce = false }

--- 获得道具提示卡配置（与网页稿 1:1：420x232 @(1350,403)，2.6s 自动收起，点卡片立即收起）。
--- 控件名与 RenWu_1 蓝图内控件一致；任一缺失只跳过提示卡，不影响领奖主流程。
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

--- 页签顺序：每日 → 每周 → 新手（新手固定放最后）。
local TAB_CONFIG = {
	{ Key = "Daily", Label = "每日任务" },
	{ Key = "Weekly", Label = "每周任务" },
	{ Key = "Newbie", Label = "新手任务" },
}
local TAB_ACTIVE_HEX = "DCAC61" -- 选中页签文字色（与底部金线同色）
local TAB_INACTIVE_HEX = "6E7F84" -- 未选中页签文字色

--- 领取判定哨兵值：服务端领取奖励后写入，与 CF_KHDRPC 的判定口径一致。
local CLAIMED_ATTRIBUTE_FLAG = 9999999
local BTN_TEXTURE_PROGRESS = 'Asset/UI/TaskList/TaskListBtnProgress.TaskListBtnProgress'
local BTN_TEXTURE_CLAIM = 'Asset/UI/TaskList/TaskListBtnClaim.TaskListBtnClaim'
local BTN_TEXTURE_DONE = 'Asset/UI/TaskList/TaskListBtnDone.TaskListBtnDone'

--- 每日任务：工程里真实只有这两条，属性与奖励口径与 CF_KHDRPC 完全一致。
--- 每日打工：金币 10000 + 打工翻倍卡 8310012 ×1；完美打工：金币 20000 + 同一张卡 ×1。
local DAILY_TASKS = {
	{
		Key = "DayWork", Name = "每日打工", Title = "完成打工10次",
		Desc = "每日完成 10 次打工即可领取奖励，跨天自动重置。",
		Attribute = "DaylityWorkCount", Target = 10,
		RPC = "ServerRPC_ClaimDayWorkReward", Gold = 10000,
	},
	{
		Key = "PerfectWork", Name = "每日完美打工", Title = "完成5次完美打工",
		Desc = "完美打工为宠物状态全在 90 以上完成打工时触发，本身就有额外收益；累计 5 次可再领取这份奖励。",
		Attribute = "DaylityPerfectWorkCount", Target = 5,
		RPC = "ServerRPC_ClaimPerfectWorkReward", Gold = 20000,
	},
}

--- 新手任务：7 条与 NewPlayerTutorial 的 TUTORIAL_MISSION_TEXT[1..7] 一一对应。
--- 引导步骤是自动完成的，没有领取环节，所以这一页只展示状态、不出现领取按钮。
local NEWBIE_TASKS = {
	{ Key = "N1", Name = "投喂宠物",
		Desc = "前往食品区，完成宠物投喂。走到宠物身边使用食盆，喂食后饱食度会明显回升。" },
	{ Key = "N2", Name = "清洁宠物",
		Desc = "前往清洁区，完成宠物清洁。使用浴盆做一次清洗，清洁度低于 60 时宠物会不开心。" },
	{ Key = "N3", Name = "乘坐摩天轮",
		Desc = "前往摩天轮，陪宠物玩一次。陪伴时间越长，亲密度提升越多。" },
	{ Key = "N4", Name = "挑选宠物",
		Desc = "前往初级打工区，挑选一只宠物开始打工。不同宠物的打工收益会有差异。" },
	{ Key = "N5", Name = "开始打工",
		Desc = "点击【开始打工】赚取收益。打工完成后收益会自动结算到金币。" },
	{ Key = "N6", Name = "惊喜礼盒",
		Desc = "前往惊喜礼盒，攻击获得金币。礼盒打碎后会掉落金币，记得第一时间拾取。" },
	{ Key = "N7", Name = "领取收益",
		Desc = "收益已到账，点击【继续】。这一步完成后新手引导结束，并发放完成奖励。" },
}

--- 新手任务完成奖励（TUTORIAL_COMPLETION_REWARD），按网页稿口径展示在每条步骤下。
local NEWBIE_COMPLETION_GOLD = 10000
local EMPTY_TAB_DESC = "每周任务还没有配置，配置后会在这里显示。"

--- 控件名表：非蓝图变量控件（本页新增的页签、选中条、单独奖励槽）靠 GetWidgetFromName 取。
local WIDGET_NAMES = {
	TabText = { "TextBlock_Tab1", "TextBlock_Tab2", "TextBlock_Tab3" },
	TabHot = { "Image_Tab1", "Image_Tab2", "Image_Tab3" },
	TabLine = { "Image_TabLine1", "Image_TabLine2", "Image_TabLine3" },
	Selected = {
		"Image_RowSelected", "Image_RowSelected2", "Image_RowSelected3", "Image_RowSelected4",
		"Image_RowSelected5", "Image_RowSelected6", "Image_RowSelected7",
	},
	Title = "TextBlock_67",
	Desc = "TextBlock_312",
	Counter = "TextBlock_391",
	RewardLabel = "TextBlock_RewardLabel",
	Reward1 = "Image_Reward1",
	Reward2 = "Image_Reward2",
	RewardCount1 = "TextBlock_Reward1Count",
	RewardCount2 = "TextBlock_Reward2Count",
	RewardSolo = "Image_RewardSolo",
	RewardSoloCount = "TextBlock_RewardSoloCount",
	ActionImage = "Image_386",
}

--- 安全设置文本：控件缺失时静默跳过。
local function SetTextSafe(Widget, Text)
	if Widget and Widget.SetText then
		Widget:SetText(tostring(Text or ""))
	end
end

--- 安全设置显隐。
local function SetVisibleSafe(Widget, bVisible, InvisibleVisibility)
	if not Widget or not Widget.SetVisibility then
		return
	end
	local Visibility = InvisibleVisibility or ESlateVisibility.Visible
	Widget:SetVisibility(bVisible and Visibility or ESlateVisibility.Collapsed)
end

--- 读取角色属性并归一到整数。
local function ReadCount(Pawn, AttributeName)
	if not Pawn then
		return 0
	end
	local Value = UGCAttributeSystem.GetGameAttributeValue(Pawn, AttributeName)
	return math.floor(tonumber(Value) or 0)
end

function RenWu_1:Construct()
	self:InitMotion()
	-- 切换到商店主界面布局
	local ShopLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C')
	WidgetLayoutHelper.SetLayout(ShopLayoutPath)
	self.Button_54.OnClicked:Add(self.Button_54_OnClicked, self);
	self.Button_98.OnClicked:Add(self.Button_98_OnClicked, self);
	self:LuaInit();
	self:BindItemGetCardClick();
	self:BindTabClicks();
	self:RefreshAll();
end

-- [Editor Generated Lua] function define Begin:
function RenWu_1:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	
	
	
	-- [Editor Generated Lua] BindingEvent End;

	-- 页签默认停在第一个（每日任务）
	self.ActiveTab = 1
	self.SelectedRow = 1

	-- 跨天检测：如果跨天了向服务端请求重置每日打工计数
	self:TryResetDailyWorkCount()

	-- 注入父UI引用到RenWuLan：列表只负责画行，页签与数据都在本页
	if self.RenWuLan then
		self.RenWuLan.ParentWidget = self
	end

	-- 每日两条任务的计数属性变化 → 整页重算
	self:RegisterTaskCountDelegates()
end
-- [Editor Generated Lua] function define End;

--- 取控件：优先用 UMG 变量字段，取不到时回退到按控件名查找，并缓存到字段。
--- 页签、选中条、单独奖励槽都不是蓝图变量，必须依赖这条回退路径。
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

--- 当前本地玩家角色（属性宿主）。
--- @return UObject|nil Pawn
function RenWu_1:GetPlayerPawn()
	local PlayerController = self:GetPlayerController()
	return PlayerController and PlayerController:K2_GetPawn() or nil
end

--- 取本地玩家控制器：优先 FirstPlayerController，取不到再退回自身 OwningPlayer。
--- 新手引导状态挂在 PlayerController 的 _NewPlayerTutorialState 上，必须拿到同一个控制器。
--- @return UGCPlayerController_C|nil
function RenWu_1:GetPlayerController()
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		return PlayerController
	end
	if self.GetOwningPlayer then
		local ok, Owner = pcall(function()
			return self:GetOwningPlayer()
		end)
		if ok then
			return Owner
		end
	end
	return nil
end

--- 绑定 3 个页签的点击热区。
--- @return nil
function RenWu_1:BindTabClicks()
	for Index = 1, #WIDGET_NAMES.TabHot do
		local HotZone = self:ResolveWidget(WIDGET_NAMES.TabHot[Index]) -- 页签点击热区（透明 Image）
		local MouseDownEvent = HotZone and HotZone.OnMouseButtonDownEvent or nil
		if MouseDownEvent and MouseDownEvent.Bind then
			MouseDownEvent:Bind(function(Self, MyGeometry, MouseEvent, ReturnValue)
				Self:OnTabClicked(Index)
				return nil
			end, self)
		else
			ugcprint("【RenWu_1+BindTabClicks】错误: 页签热区缺失, Index=" .. tostring(Index))
		end
	end
end

--- 切换页签：只重算数据并重画，不销毁重建整页（避免切页闪一下）。
--- @param Index number 页签序号（1 起）
--- @return nil
function RenWu_1:OnTabClicked(Index)
	if not TAB_CONFIG[Index] or Index == self.ActiveTab then
		return
	end
	self.ActiveTab = Index
	self.SelectedRow = 1
	self:RefreshAll()
end

--- 列表行点击（RenWuLan 转发）：选中该行并刷新右侧详情。
--- @param Index number 行号（1 起）
--- @return nil
function RenWu_1:OnTaskRowClicked(Index)
	local Rows = self.ActiveRows or {}
	if not Rows[Index] or Index == self.SelectedRow then
		return
	end
	self.SelectedRow = Index
	self:RenderSelectedBars()
	self:RenderDetail()
end

--- 收集每日两条任务的计数属性变化回调。
--- @return boolean 是否注册成功
function RenWu_1:RegisterTaskCountDelegates()
	self:UnregisterTaskCountDelegates()
	local PlayerPawn = self:GetPlayerPawn()
	if not PlayerPawn then
		ugcprint("【RenWu_1+RegisterTaskCountDelegates】错误: PlayerPawn为空")
		return false
	end
	self.CountDelegateOwner = PlayerPawn
	self.CountDelegates = {}
	local Registered = 0
	for _, Task in ipairs(DAILY_TASKS) do
		local registerOk, ChangedDelegate = pcall(function()
			return UGCAttributeSystem.AddGameAttributeChangedDelegate(PlayerPawn, Task.Attribute, function()
				self:RefreshAll()
			end)
		end)
		if registerOk and ChangedDelegate then
			self.CountDelegates[Task.Attribute] = ChangedDelegate
			Registered = Registered + 1
		else
			ugcprint("【RenWu_1+RegisterTaskCountDelegates】错误: 注册失败, Attribute=" .. tostring(Task.Attribute) .. ", Error=" .. tostring(ChangedDelegate))
		end
	end
	return Registered > 0
end

--- 移除每日任务计数属性回调，供所有销毁路径复用。
--- @return nil
function RenWu_1:UnregisterTaskCountDelegates()
	if not (self.CountDelegateOwner and self.CountDelegates) then
		return
	end
	for AttributeName, Delegate in pairs(self.CountDelegates) do
		local removeOk, removeError = pcall(function()
			UGCAttributeSystem.RemoveGameAttributeChangedDelegate(self.CountDelegateOwner, AttributeName, Delegate)
		end)
		if not removeOk then
			ugcprint("【RenWu_1+UnregisterTaskCountDelegates】错误: 移除委托失败, Attribute=" .. tostring(AttributeName) .. ", Error=" .. tostring(removeError))
		end
	end
	self.CountDelegateOwner = nil
	self.CountDelegates = nil
end

--- 每日任务跨天入口；实际重置已统一由服务端读档阶段基于 ExitTime 处理。
--- @return boolean 固定返回true，表示任务页无需请求重置
function RenWu_1:TryResetDailyWorkCount()
	ugcprint("【RenWu_1+TryResetDailyWorkCount】分支: 跨天计数已由PetActorDic.LoadPlayerArchive基于ExitTime处理，任务页不发送重置RPC")
	return true
end

--- 全量重算：数据 → 页签 → 列表 → 选中条 → 详情。
--- 进入界面、切页签、属性变化、领奖后都走这一条。
--- @return nil
function RenWu_1:RefreshAll()
	self.TabRows = self:BuildTabRows()
	self.ActiveRows = self.TabRows[TAB_CONFIG[self.ActiveTab].Key] or {}
	local RowCount = #self.ActiveRows
	if RowCount < 1 then
		self.SelectedRow = 0
	elseif self.SelectedRow < 1 or self.SelectedRow > RowCount then
		self.SelectedRow = 1
	end
	self:RenderTabs()
	self:RenderList()
	self:RenderSelectedBars()
	self:RenderDetail()
end

--- 按三个页签各自的真实数据源生成行数据。
--- 每周任务目前没有任何属性/奖励/RPC，保持空列表，不造假数据。
--- @return table 以页签 Key 为索引的行数组
function RenWu_1:BuildTabRows()
	local PlayerPawn = self:GetPlayerPawn()
	local Result = { Daily = {}, Weekly = {}, Newbie = {} }

	for _, Task in ipairs(DAILY_TASKS) do
		local Count = ReadCount(PlayerPawn, Task.Attribute)
		local bClaimed = Count >= CLAIMED_ATTRIBUTE_FLAG
		local bReached = Count >= Task.Target
		local DisplayCount = math.min(Count, Task.Target)
		Result.Daily[#Result.Daily + 1] = {
			Key = Task.Key, Name = Task.Name, Task = Task, Kind = "Daily",
			Count = DisplayCount,
			Claimed = bClaimed,
			Claimable = bReached and not bClaimed,
			Counter = string.format("(%d / %d)", DisplayCount, Task.Target),
		}
	end

	local PlayerController = self:GetPlayerController()
	local Progress = NewPlayerTutorial.GetMissionProgress(PlayerController) -- 新手引导 7 步完成状态
	-- 一次性诊断日志：确认新手引导状态确实读到了（不是永远全 false）
	if not self.TutorialProgressLogged then
		self.TutorialProgressLogged = true
		local Flags = {}
		for Index = 1, 7 do
			Flags[Index] = (Progress and Progress[Index] == true) and "1" or "0"
		end
		ugcprint("【RenWu_1+BuildTabRows】新手引导进度: controller=" .. tostring(PlayerController) ..
			", progress=" .. table.concat(Flags) ..
			", stage=" .. tostring(PlayerController and PlayerController._NewPlayerTutorialState and PlayerController._NewPlayerTutorialState.stage))
	end
	for Index, Task in ipairs(NEWBIE_TASKS) do
		local bDone = (Progress and Progress[Index] == true) and true or false
		Result.Newbie[#Result.Newbie + 1] = {
			Key = Task.Key, Name = Task.Name, Task = Task, Kind = "Newbie",
			Claimed = bDone,      -- 新手步骤自动完成、没有领取：完成即置灰
			Claimable = false,
			Counter = bDone and "(1 / 1)" or "(0 / 1)",
		}
	end

	return Result
end

--- 页签外观：选中金色 + 底部金线，未选中灰色无金线。
--- @return nil
function RenWu_1:RenderTabs()
	for Index = 1, #TAB_CONFIG do
		local TextWidget = self:ResolveWidget(WIDGET_NAMES.TabText[Index])
		local LineWidget = self:ResolveWidget(WIDGET_NAMES.TabLine[Index])
		local bActive = (Index == self.ActiveTab)
		if TextWidget and TextWidget.SetColorRGBStr then
			TextWidget:SetColorRGBStr(bActive and TAB_ACTIVE_HEX or TAB_INACTIVE_HEX)
		end
		SetVisibleSafe(LineWidget, bActive)
	end
end

--- 列表行：把当前页签的行数据交给 RenWuLan 重画。
--- @return nil
function RenWu_1:RenderList()
	local Rows = self.ActiveRows or {}
	local Specs = {}
	for Index, Row in ipairs(Rows) do
		Specs[Index] = { Name = Row.Name, Claimable = Row.Claimable, Claimed = Row.Claimed }
	end
	if self.RenWuLan and self.RenWuLan.ApplyRows then
		self.RenWuLan:ApplyRows(Specs)
	end
end

--- 选中条：每行一条静态提亮图，只切显隐（不闪烁）。
--- @return nil
function RenWu_1:RenderSelectedBars()
	local RowCount = #(self.ActiveRows or {})
	for Index = 1, #WIDGET_NAMES.Selected do
		local Bar = self:ResolveWidget(WIDGET_NAMES.Selected[Index])
		local bOn = (Index == self.SelectedRow) and (Index <= RowCount)
		SetVisibleSafe(Bar, bOn, ESlateVisibility.SelfHitTestInvisible)
	end
end

--- 右侧详情：标题 / 描述 / 进度 / 奖励槽 / 操作按钮，全部按当前选中行重填。
--- @return nil
function RenWu_1:RenderDetail()
	local Rows = self.ActiveRows or {}
	local Row = Rows[self.SelectedRow]
	local TitleWidget = self:ResolveWidget(WIDGET_NAMES.Title)
	local DescWidget = self:ResolveWidget(WIDGET_NAMES.Desc)
	local CounterWidget = self:ResolveWidget(WIDGET_NAMES.Counter)
	local EmptyLabel = self:ResolveWidget(WIDGET_NAMES.RewardLabel)

	if not Row then
		-- 空态：该页签没有任何任务（当前只有每周任务）
		SetTextSafe(TitleWidget, "暂无" .. tostring(TAB_CONFIG[self.ActiveTab].Label))
		SetTextSafe(DescWidget, EMPTY_TAB_DESC)
		SetVisibleSafe(CounterWidget, false)
		SetVisibleSafe(EmptyLabel, false)
		self:ApplyRewards(nil)
		self:ApplyActionButton(nil)
		return
	end

	SetTextSafe(TitleWidget, Row.Task.Title or Row.Name)
	SetTextSafe(DescWidget, Row.Task.Desc or "")
	SetTextSafe(CounterWidget, Row.Counter or "")
	self.DetailCounterText = Row.Counter or "" -- 属性绑定若被编辑器重新生成时也能返回正确文案
	SetVisibleSafe(CounterWidget, true)
	SetVisibleSafe(EmptyLabel, true)
	self:ApplyRewards(Row)
	self:ApplyActionButton(Row)
end

--- 奖励槽：每日显示「翻倍卡 + 金币」两格，新手只显示金币一格，空态全隐。
--- @param Row table|nil 当前选中行
--- @return nil
function RenWu_1:ApplyRewards(Row)
	local Reward1 = self:ResolveWidget(WIDGET_NAMES.Reward1)
	local Reward2 = self:ResolveWidget(WIDGET_NAMES.Reward2)
	local Count1 = self:ResolveWidget(WIDGET_NAMES.RewardCount1)
	local Count2 = self:ResolveWidget(WIDGET_NAMES.RewardCount2)
	local Solo = self:ResolveWidget(WIDGET_NAMES.RewardSolo)
	local SoloCount = self:ResolveWidget(WIDGET_NAMES.RewardSoloCount)

	local bDaily = Row ~= nil and Row.Kind == "Daily"
	local bNewbie = Row ~= nil and Row.Kind == "Newbie"

	SetVisibleSafe(Reward1, bDaily)
	SetVisibleSafe(Reward2, bDaily)
	SetVisibleSafe(Count1, bDaily)
	SetVisibleSafe(Count2, bDaily)
	SetVisibleSafe(Solo, bNewbie)
	SetVisibleSafe(SoloCount, bNewbie)

	if bDaily then
		SetTextSafe(Count1, "1")              -- 打工翻倍卡 ×1
		SetTextSafe(Count2, tostring(Row.Task.Gold))
	elseif bNewbie then
		SetTextSafe(SoloCount, tostring(NEWBIE_COMPLETION_GOLD))
	end
end

--- 操作按钮：每日三态（进行中/领取/已完成），新手与空态隐藏。
--- @param Row table|nil 当前选中行
--- @return nil
function RenWu_1:ApplyActionButton(Row)
	local Button = self.Button_98
	if not Button then
		return
	end
	if not Row or not Row.Task or not Row.Task.RPC then
		Button:SetVisibility(ESlateVisibility.Collapsed)
		return
	end
	Button:SetVisibility(ESlateVisibility.Visible)
	local TexturePath = BTN_TEXTURE_PROGRESS
	local bEnabled = false
	if Row.Claimed then
		TexturePath = BTN_TEXTURE_DONE
	elseif Row.Claimable then
		TexturePath = BTN_TEXTURE_CLAIM
		bEnabled = true
	end
	self:SetImageTexture(self:ResolveWidget(WIDGET_NAMES.ActionImage), TexturePath)
	Button:SetIsEnabled(bEnabled)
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

--- 领取按钮 → 按当前选中任务派发到对应服务端 RPC，并做乐观更新 + 获得道具提示。
--- @return nil
function RenWu_1:Button_98_OnClicked()
	local Rows = self.ActiveRows or {}
	local Row = Rows[self.SelectedRow]
	if not Row or not Row.Task or not Row.Task.RPC then
		return nil
	end
	if not Row.Claimable then
		return nil
	end
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【RenWu_1+Button_98_OnClicked】错误: PlayerController为空")
		return nil
	end
	-- 客户端复检：与服务端同一口径（已领取哨兵值 / 未达阈值都不发）
	local Count = ReadCount(PlayerController:K2_GetPawn(), Row.Task.Attribute)
	if Count < Row.Task.Target or Count >= CLAIMED_ATTRIBUTE_FLAG then
		return nil
	end

	UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "KHDRPC_Call", Row.Task.RPC)

	-- 乐观更新：先落到已完成，服务端回写属性后 delegate 会再刷一次（幂等）
	Row.Claimed = true
	Row.Claimable = false
	Row.Count = Row.Task.Target
	Row.Counter = string.format("(%d / %d)", Row.Task.Target, Row.Task.Target)
	self:RenderList()
	self:RenderSelectedBars()
	self:RenderDetail()
	self:PlayItemGetCard(Row)
	return nil
end

--- 属性绑定兜底：若编辑器重新生成 BindingProperty，这里返回当前选中行的进度文案。
--- 正常情况下文本由 RenderDetail 直接写入，不依赖每帧绑定。
function RenWu_1:TextBlock_391_Text(ReturnValue)
	return self.DetailCounterText or "(0 / 0)"
end

--- 关闭按钮 → 隐藏并销毁当前UI，恢复默认主界面布局
function RenWu_1:Button_54_OnClicked()
	local unregisterOk = self:UnregisterTaskCountDelegates() -- 主动关闭界面前的委托解绑结果。
	ugcprint("【RenWu_1+Button_54_OnReleased】关键数据: unregisterOk=" .. tostring(unregisterOk))
	-- 恢复默认主界面布局
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	WidgetLayoutHelper.SetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	return nil
end

--- 销毁界面前移除每日任务计数回调。
--- @return nil
function RenWu_1:Destruct()
	UIMotionKit.Release(self)
	-- 作废尚未触发的提示卡定时器回调（飘落延迟 / 2.6s 收起），避免界面销毁后再操作控件。
	self.ItemGetSerial = (self.ItemGetSerial or 0) + 1
	self:UnregisterTaskCountDelegates()
end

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
		ugcprint("【RenWu_1+GetItemGetWidgets】错误: 提示卡关键控件缺失，Wrapper=" .. tostring(Widgets.Wrapper) .. ", Card=" .. tostring(Widgets.Card))
		return nil
	end
	self.ItemGetWidgets = Widgets
	return Widgets
end

--- 播放「获得道具」提示卡（道具名与数量按本次领取的任务填写）。
--- 卡片：淡入 + 从右上枢轴放大 + 上移 14px 落位；两件道具：按网页延迟依次自上方飘落。
--- @param Row table|nil 本次领取的任务行
--- @return nil
function RenWu_1:PlayItemGetCard(Row)
	local Widgets = self:GetItemGetWidgets()
	if not Widgets then
		return
	end
	self:BindItemGetCardClick() -- Construct 时机控件若未就绪，这里补一次
	-- 两件道具的文案按任务口径填写（每日打工 10000 / 完美打工 20000）
	local Gold = (Row and Row.Task and Row.Task.Gold) or 10000
	SetTextSafe(self:ResolveWidget("TextBlock_ItemGetName1"), "打工翻倍卡")
	SetTextSafe(self:ResolveWidget("TextBlock_ItemGetCount1"), "×1")
	SetTextSafe(self:ResolveWidget("TextBlock_ItemGetName2"), "金币")
	SetTextSafe(self:ResolveWidget("TextBlock_ItemGetCount2"), "×" .. tostring(Gold))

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

--- 取消本页面的入场动效：页签切换或外部重建后落到最终态。
--- @return nil
function RenWu_1:CancelEnterMotion()
	UIMotionKit.StopAll(self)
	UIMotionKit.ResetWidgetRender(self)
	if self.RenWuLan and self.RenWuLan.CancelEnterMotion then
		self.RenWuLan:CancelEnterMotion()
	end
end

-- 任务中心只接管现有任务页；工程打包缺模块时仍可访问原有日常和引导。
local loaded, center = pcall(require, "Script.UI.Task.TaskCenter")
if loaded and type(center) == "table" and type(center.Attach) == "function" then
    center.Attach(RenWu_1)
else
    ugcprint("[RenWu_1] 任务中心未就绪，使用原有任务。")
end

return RenWu_1
