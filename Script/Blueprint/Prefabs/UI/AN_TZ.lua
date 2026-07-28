---@class AN_TZ_C:UAEUserWidget
---@field Button_73 UButton
--Edit Below--
local AN_TZ = { bInitDoOnce = false } -- AN_TZ界面脚本对象，记录按钮是否已完成初始化绑定
local DefaultAreaCareType = "Feed" -- 默认区域护理类型，停止时缺少上下文则按喂食处理
local DefaultAreaRideType = "" -- 默认游乐设施类型，非娱乐区为空

--- 安全恢复入口按钮显示。
---@param EntryButtonWidget UUserWidget|nil 入口按钮UI实例，优先从停止按钮上下文读取
---@param PlayerController APlayerController|nil 本地玩家控制器，用于读取缓存入口按钮
---@return nil 无返回值
local function RestoreEntryButtonVisible(EntryButtonWidget, PlayerController)
ugcprint("【AN_TZ+RestoreEntryButtonVisible】=== 开始[恢复入口按钮显示] ===")
ugcprint("【AN_TZ+RestoreEntryButtonVisible】数据: EntryButtonWidget=" .. tostring(EntryButtonWidget) .. ", PlayerController=" .. tostring(PlayerController))
local TargetEntryButtonWidget = EntryButtonWidget -- 待恢复显示的入口按钮UI实例
if TargetEntryButtonWidget then
ugcprint("【AN_TZ+RestoreEntryButtonVisible】分支: 停止按钮上下文入口按钮有效")
elseif PlayerController and PlayerController.CurrentAreaEntryButtonWidget then
ugcprint("【AN_TZ+RestoreEntryButtonVisible】分支: 使用PlayerController缓存入口按钮")
TargetEntryButtonWidget = PlayerController.CurrentAreaEntryButtonWidget
else
ugcprint("【AN_TZ+RestoreEntryButtonVisible】分支: 无可恢复入口按钮")
end
ugcprint("【AN_TZ+RestoreEntryButtonVisible】数据: TargetEntryButtonWidget=" .. tostring(TargetEntryButtonWidget))
if TargetEntryButtonWidget then
ugcprint("【AN_TZ+RestoreEntryButtonVisible】分支: TargetEntryButtonWidget有效，开始恢复显示")
if TargetEntryButtonWidget.SetVisibility then
ugcprint("【AN_TZ+RestoreEntryButtonVisible】分支: 使用SetVisibility恢复入口按钮")
TargetEntryButtonWidget:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
else
ugcprint("【AN_TZ+RestoreEntryButtonVisible】分支: SetVisibility不可用，使用UGCWidgetManagerSystem.ShowWidget恢复入口按钮")
UGCWidgetManagerSystem.ShowWidget(TargetEntryButtonWidget)
end
else
ugcprint("【AN_TZ+RestoreEntryButtonVisible】分支: TargetEntryButtonWidget为空，跳过入口按钮恢复")
end
ugcprint("【AN_TZ+RestoreEntryButtonVisible】=== [恢复入口按钮显示]完毕：成功 ===")
return nil
end

--- 安全销毁停止按钮UI，确保业务停止成功后即使前置恢复入口按钮失败也会尝试销毁。
---@param StopButtonWidget UUserWidget|nil 当前停止按钮UI实例
---@param PlayerController APlayerController|nil 本地玩家控制器，用于清理缓存引用
---@return nil 无返回值
local function DestroyStopButtonWidget(StopButtonWidget, PlayerController)
ugcprint("【AN_TZ+DestroyStopButtonWidget】=== 开始[销毁停止按钮UI] ===")
ugcprint("【AN_TZ+DestroyStopButtonWidget】数据: StopButtonWidget=" .. tostring(StopButtonWidget) .. ", PlayerController=" .. tostring(PlayerController))
local TargetStopButtonWidget = StopButtonWidget -- 待销毁的停止按钮UI实例，默认使用当前self
if PlayerController and PlayerController.CurrentAreaStopButtonWidget then
ugcprint("【AN_TZ+DestroyStopButtonWidget】分支: PlayerController缓存停止按钮有效，优先销毁缓存实例")
TargetStopButtonWidget = PlayerController.CurrentAreaStopButtonWidget
elseif TargetStopButtonWidget then
ugcprint("【AN_TZ+DestroyStopButtonWidget】分支: PlayerController缓存为空，销毁当前self实例")
else
ugcprint("【AN_TZ+DestroyStopButtonWidget】分支: 停止按钮实例为空，无需销毁")
end
ugcprint("【AN_TZ+DestroyStopButtonWidget】数据: TargetStopButtonWidget=" .. tostring(TargetStopButtonWidget))
if TargetStopButtonWidget then
ugcprint("【AN_TZ+DestroyStopButtonWidget】分支: 先隐藏再销毁停止按钮UI")
UGCWidgetManagerSystem.HideWidget(TargetStopButtonWidget)
UGCWidgetManagerSystem.DestroyWidget(TargetStopButtonWidget)
ugcprint("【AN_TZ+DestroyStopButtonWidget】分支: HideWidget与DestroyWidget已调用")
else
ugcprint("【AN_TZ+DestroyStopButtonWidget】分支: TargetStopButtonWidget为空，跳过HideWidget与DestroyWidget")
end
if PlayerController then
ugcprint("【AN_TZ+DestroyStopButtonWidget】分支: PlayerController有效，清理区域护理缓存")
PlayerController.CurrentAreaStopButtonWidget = nil
PlayerController.CurrentAreaEntryButtonWidget = nil
PlayerController.CurrentAreaCareType = nil
PlayerController.CurrentAreaRideType = nil
else
ugcprint("【AN_TZ+DestroyStopButtonWidget】分支: PlayerController为空，无法清理控制器缓存")
end
ugcprint("【AN_TZ+DestroyStopButtonWidget】=== [销毁停止按钮UI]完毕：成功 ===")
return nil
end

--- 安全设置入口按钮显示状态，避免直接索引userdata函数导致点击流程中断。
---@param EntryButtonWidget UUserWidget|nil 入口按钮UI实例
---@return nil 无返回值
local function SafeShowEntryButtonWidget(EntryButtonWidget)
ugcprint("【AN_TZ+SafeShowEntryButtonWidget】=== 开始[安全显示入口按钮] ===")
ugcprint("【AN_TZ+SafeShowEntryButtonWidget】数据: EntryButtonWidget=" .. tostring(EntryButtonWidget))
if EntryButtonWidget then
ugcprint("【AN_TZ+SafeShowEntryButtonWidget】分支: EntryButtonWidget有效，优先尝试SetVisibility")
local bSetOk, SetErrorMessage = pcall(function()
EntryButtonWidget:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
end)
ugcprint("【AN_TZ+SafeShowEntryButtonWidget】数据: bSetOk=" .. tostring(bSetOk) .. ", SetErrorMessage=" .. tostring(SetErrorMessage))
if bSetOk then
ugcprint("【AN_TZ+SafeShowEntryButtonWidget】分支: SetVisibility恢复入口按钮成功")
else
ugcprint("【AN_TZ+SafeShowEntryButtonWidget】分支: SetVisibility失败，尝试ShowWidget恢复入口按钮")
local bShowOk, ShowErrorMessage = pcall(function()
UGCWidgetManagerSystem.ShowWidget(EntryButtonWidget)
end)
ugcprint("【AN_TZ+SafeShowEntryButtonWidget】数据: bShowOk=" .. tostring(bShowOk) .. ", ShowErrorMessage=" .. tostring(ShowErrorMessage))
if bShowOk then
ugcprint("【AN_TZ+SafeShowEntryButtonWidget】分支: ShowWidget恢复入口按钮成功")
else
ugcprint("【AN_TZ+SafeShowEntryButtonWidget】错误: " .. tostring(ShowErrorMessage))
end
end
else
ugcprint("【AN_TZ+SafeShowEntryButtonWidget】分支: EntryButtonWidget为空，跳过显示")
end
ugcprint("【AN_TZ+SafeShowEntryButtonWidget】=== [安全显示入口按钮]完毕：成功 ===")
return nil
end

--- 安全隐藏并销毁单个停止按钮实例。
---@param Widget UUserWidget|nil 停止按钮UI实例
---@param WidgetName string 停止按钮实例来源名称
---@return nil 无返回值
local function SafeDestroyStopButtonWidget(Widget, WidgetName)
ugcprint("【AN_TZ+SafeDestroyStopButtonWidget】=== 开始[安全销毁单个停止按钮] ===")
ugcprint("【AN_TZ+SafeDestroyStopButtonWidget】数据: Widget=" .. tostring(Widget) .. ", WidgetName=" .. tostring(WidgetName))
if Widget then
ugcprint("【AN_TZ+SafeDestroyStopButtonWidget】分支: Widget有效，执行HideWidget和DestroyWidget")
local bHideOk, HideErrorMessage = pcall(function()
UGCWidgetManagerSystem.HideWidget(Widget)
end)
ugcprint("【AN_TZ+SafeDestroyStopButtonWidget】数据: bHideOk=" .. tostring(bHideOk) .. ", HideErrorMessage=" .. tostring(HideErrorMessage))
local bDestroyOk, DestroyErrorMessage = pcall(function()
UGCWidgetManagerSystem.DestroyWidget(Widget)
end)
ugcprint("【AN_TZ+SafeDestroyStopButtonWidget】数据: bDestroyOk=" .. tostring(bDestroyOk) .. ", DestroyErrorMessage=" .. tostring(DestroyErrorMessage))
if bHideOk and bDestroyOk then
ugcprint("【AN_TZ+SafeDestroyStopButtonWidget】分支: 单个停止按钮销毁成功")
else
ugcprint("【AN_TZ+SafeDestroyStopButtonWidget】错误: Hide或Destroy失败")
end
else
ugcprint("【AN_TZ+SafeDestroyStopButtonWidget】分支: Widget为空，无需销毁")
end
ugcprint("【AN_TZ+SafeDestroyStopButtonWidget】=== [安全销毁单个停止按钮]完毕：成功 ===")
return nil
end

--- 初始化停止按钮UI，绑定停止按钮事件。
---@return nil 无返回值
function AN_TZ:Construct()
ugcprint("【AN_TZ+Construct】=== 开始[初始化停止按钮UI] ===")
ugcprint("【AN_TZ+Construct】数据: self=" .. tostring(self) .. ", Button_73=" .. tostring(self.Button_73) .. ", AreaCareType=" .. tostring(self.AreaCareType) .. ", AreaRideType=" .. tostring(self.AreaRideType) .. ", EntryButtonWidget=" .. tostring(self.EntryButtonWidget))
local bOk, ErrorMessage = pcall(function()
ugcprint("【AN_TZ+Construct】分支: 调用LuaInit执行按钮事件绑定")
self:LuaInit()
end)
ugcprint("【AN_TZ+Construct】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
if bOk then
ugcprint("【AN_TZ+Construct】分支: 初始化停止按钮UI执行成功")
else
ugcprint("【AN_TZ+Construct】错误: " .. tostring(ErrorMessage))
end
ugcprint("【AN_TZ+Construct】=== [初始化停止按钮UI]完毕：成功 ===")
return nil
end

-- function AN_TZ:Tick(MyGeometry, InDeltaTime)

-- end

-- function AN_TZ:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
--- 绑定AN_TZ蓝图按钮点击事件。
---@return nil 无返回值
function AN_TZ:LuaInit()
ugcprint("【AN_TZ+LuaInit】=== 开始[绑定按钮事件] ===")
ugcprint("【AN_TZ+LuaInit】数据: self=" .. tostring(self) .. ", bInitDoOnce=" .. tostring(self.bInitDoOnce) .. ", Button_73=" .. tostring(self.Button_73))
if self.bInitDoOnce then
ugcprint("【AN_TZ+LuaInit】分支: 已完成初始化，跳过重复绑定")
else
ugcprint("【AN_TZ+LuaInit】分支: 首次初始化，准备绑定按钮事件")
self.bInitDoOnce = true
if self.Button_73 then
ugcprint("【AN_TZ+LuaInit】分支: Button_73有效，开始绑定点击事件")
self.Button_73.OnClicked:Add(self.Button_73_OnClicked, self)
ugcprint("【AN_TZ+LuaInit】分支: Button_73点击事件绑定成功")
else
ugcprint("【AN_TZ+LuaInit】错误: Button_73为空，无法绑定点击事件")
end
end
-- [Editor Generated Lua] BindingProperty Begin:
self.TextBlock_49:BindingProperty("Text", self.TextBlock_49_Text, self);
	-- [Editor Generated Lua] BindingProperty End;

-- [Editor Generated Lua] BindingEvent Begin:

-- [Editor Generated Lua] BindingEvent End;
ugcprint("【AN_TZ+LuaInit】=== [绑定按钮事件]完毕：成功 ===")
return nil
end

--- 点击停止按钮后停止当前护理行为、恢复玩家移动、恢复入口按钮并销毁停止按钮UI。
---@return nil 无返回值
function AN_TZ:Button_73_OnClicked()
ugcprint("【AN_TZ+Button_73_OnClicked】=== 开始[停止当前护理行为] ===")
local PlayerController = nil -- 本地玩家控制器，用于发起停止护理RPC和清理UI缓存
local bShouldDestroyStopButton = true -- 是否应该执行停止按钮销毁流程，点击停止后始终置为true
local bOk, ErrorMessage = pcall(function()
PlayerController = UGCGameSystem.GetLocalPlayerController()
bShouldDestroyStopButton = true
ugcprint("【AN_TZ+Button_73_OnClicked】数据: self=" .. tostring(self) .. ", PlayerController=" .. tostring(PlayerController) .. ", AreaCareType=" .. tostring(self.AreaCareType) .. ", AreaRideType=" .. tostring(self.AreaRideType) .. ", EntryButtonWidget=" .. tostring(self.EntryButtonWidget))
if PlayerController then
ugcprint("【AN_TZ+Button_73_OnClicked】分支: PlayerController有效，调用停止护理RPC")
local AreaCareType = self.AreaCareType or PlayerController.CurrentAreaCareType or DefaultAreaCareType -- 停止护理类型，优先使用按钮上下文
local AreaRideType = self.AreaRideType or PlayerController.CurrentAreaRideType or DefaultAreaRideType -- 停止游乐类型，优先使用按钮上下文
ugcprint("【AN_TZ+Button_73_OnClicked】数据: ResolvedAreaCareType=" .. tostring(AreaCareType) .. ", ResolvedAreaRideType=" .. tostring(AreaRideType))
UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "KHDRPC_Call", "ServerRPC_StopAreaCare", AreaCareType, AreaRideType)
ugcprint("【AN_TZ+Button_73_OnClicked】分支: 停止护理RPC已发送")
local TargetEntryButtonWidget = self.EntryButtonWidget or PlayerController.CurrentAreaEntryButtonWidget -- 待恢复显示的入口按钮UI实例，优先使用停止按钮上下文
ugcprint("【AN_TZ+Button_73_OnClicked】数据: TargetEntryButtonWidget=" .. tostring(TargetEntryButtonWidget))
SafeShowEntryButtonWidget(TargetEntryButtonWidget)
else
ugcprint("【AN_TZ+Button_73_OnClicked】错误: PlayerController为空，无法发送停止护理RPC，但仍尝试销毁停止按钮UI")
end
UGCGameSystem.SetMouseCursorShowState(false)
ugcprint("【AN_TZ+Button_73_OnClicked】分支: 鼠标显示状态已关闭")
end)
ugcprint("【AN_TZ+Button_73_OnClicked】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage) .. ", bShouldDestroyStopButton=" .. tostring(bShouldDestroyStopButton))
if bOk then
ugcprint("【AN_TZ+Button_73_OnClicked】分支: 停止当前护理行为执行成功，开始兜底销毁停止按钮UI")
else
ugcprint("【AN_TZ+Button_73_OnClicked】错误: " .. tostring(ErrorMessage))
ugcprint("【AN_TZ+Button_73_OnClicked】分支: 停止流程异常，仍执行兜底销毁停止按钮UI")
end
if bShouldDestroyStopButton then
ugcprint("【AN_TZ+Button_73_OnClicked】分支: bShouldDestroyStopButton为true，调用DestroyStopButtonWidget")
local bDestroyOk, DestroyErrorMessage = pcall(function()
SafeDestroyStopButtonWidget(self, "self")
if PlayerController and PlayerController.CurrentAreaStopButtonWidget and PlayerController.CurrentAreaStopButtonWidget ~= self then
ugcprint("【AN_TZ+Button_73_OnClicked】分支: PlayerController缓存停止按钮与self不同，继续销毁缓存实例")
SafeDestroyStopButtonWidget(PlayerController.CurrentAreaStopButtonWidget, "PlayerController.CurrentAreaStopButtonWidget")
else
ugcprint("【AN_TZ+Button_73_OnClicked】分支: 缓存停止按钮为空或与self相同，无需重复销毁")
end
DestroyStopButtonWidget(self, PlayerController)
end)
ugcprint("【AN_TZ+Button_73_OnClicked】数据: bDestroyOk=" .. tostring(bDestroyOk) .. ", DestroyErrorMessage=" .. tostring(DestroyErrorMessage))
if bDestroyOk then
ugcprint("【AN_TZ+Button_73_OnClicked】分支: 停止按钮UI兜底销毁执行成功")
else
ugcprint("【AN_TZ+Button_73_OnClicked】错误: " .. tostring(DestroyErrorMessage))
end
else
ugcprint("【AN_TZ+Button_73_OnClicked】分支: bShouldDestroyStopButton为false，跳过销毁停止按钮UI")
end
ugcprint("【AN_TZ+Button_73_OnClicked】=== [停止当前护理行为]完毕：成功 ===")
return nil
end

function AN_TZ:TextBlock_49_Text(ReturnValue)
	return "";
end

-- [Editor Generated Lua] function define End;

return AN_TZ
