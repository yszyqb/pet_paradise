---@class AN_TZ_C:UAEUserWidget
---@field Button_73 UButton
--Edit Below--
local AN_TZ = { bInitDoOnce = false } -- AN_TZ界面脚本对象，记录按钮是否已完成初始化绑定
local DefaultAreaCareType = "Feed" -- 默认区域护理类型，停止时缺少上下文则按喂食处理
local DefaultAreaRideType = "" -- 默认游乐设施类型，非娱乐区为空

--- 判断控件是否仍然是可用对象。
--- 控件被销毁后，缓存在 PlayerController 或参数里的引用会变成 invalid 对象，
--- 此时再调用 SetVisibility / HideWidget / DestroyWidget 会抛
--- "expect UWidget, got Xxx_C(invalid)" 异常，必须先做有效性校验。
---@param Widget UUserWidget|nil 待校验的控件
---@return boolean 是否可用
local function IsWidgetValid(Widget)
if not Widget then
return false
end
local bCheckOk, bIsValid = pcall(function()
return UE.IsValid(Widget)
end)
if bCheckOk then
return bIsValid == true
end
-- UE.IsValid 不可用时按"非nil即有效"处理，保持原有行为
return true
end

--- 安全恢复入口按钮显示。
---@param EntryButtonWidget UUserWidget|nil 入口按钮UI实例，优先从停止按钮上下文读取
---@param PlayerController APlayerController|nil 本地玩家控制器，用于读取缓存入口按钮
---@return nil 无返回值
local function RestoreEntryButtonVisible(EntryButtonWidget, PlayerController)
--[[ output log disabled ]]
--[[ output log disabled ]]
local TargetEntryButtonWidget = EntryButtonWidget -- 待恢复显示的入口按钮UI实例
if TargetEntryButtonWidget then
--[[ output log disabled ]]
elseif PlayerController and PlayerController.CurrentAreaEntryButtonWidget then
--[[ output log disabled ]]
TargetEntryButtonWidget = PlayerController.CurrentAreaEntryButtonWidget
else
--[[ output log disabled ]]
end
--[[ output log disabled ]]
if IsWidgetValid(TargetEntryButtonWidget) then
--[[ output log disabled ]]
if TargetEntryButtonWidget.SetVisibility then
--[[ output log disabled ]]
TargetEntryButtonWidget:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
else
--[[ output log disabled ]]
UGCWidgetManagerSystem.ShowWidget(TargetEntryButtonWidget)
end
else
--[[ output log disabled ]]
end
--[[ output log disabled ]]
return nil
end

--- 安全销毁停止按钮UI，确保业务停止成功后即使前置恢复入口按钮失败也会尝试销毁。
---@param StopButtonWidget UUserWidget|nil 当前停止按钮UI实例
---@param PlayerController APlayerController|nil 本地玩家控制器，用于清理缓存引用
---@return nil 无返回值
local function DestroyStopButtonWidget(StopButtonWidget, PlayerController)
--[[ output log disabled ]]
--[[ output log disabled ]]
local TargetStopButtonWidget = StopButtonWidget -- 待销毁的停止按钮UI实例，默认使用当前self
if PlayerController and PlayerController.CurrentAreaStopButtonWidget then
--[[ output log disabled ]]
TargetStopButtonWidget = PlayerController.CurrentAreaStopButtonWidget
elseif TargetStopButtonWidget then
--[[ output log disabled ]]
else
--[[ output log disabled ]]
end
--[[ output log disabled ]]
if IsWidgetValid(TargetStopButtonWidget) then
--[[ output log disabled ]]
UGCWidgetManagerSystem.HideWidget(TargetStopButtonWidget)
UGCWidgetManagerSystem.DestroyWidget(TargetStopButtonWidget)
--[[ output log disabled ]]
else
--[[ output log disabled ]]
end
if PlayerController then
--[[ output log disabled ]]
PlayerController.CurrentAreaStopButtonWidget = nil
PlayerController.CurrentAreaEntryButtonWidget = nil
PlayerController.CurrentAreaCareType = nil
PlayerController.CurrentAreaRideType = nil
else
--[[ output log disabled ]]
end
--[[ output log disabled ]]
return nil
end

--- 安全设置入口按钮显示状态，避免直接索引userdata函数导致点击流程中断。
---@param EntryButtonWidget UUserWidget|nil 入口按钮UI实例
---@return nil 无返回值
local function SafeShowEntryButtonWidget(EntryButtonWidget)
--[[ output log disabled ]]
--[[ output log disabled ]]
if IsWidgetValid(EntryButtonWidget) then
--[[ output log disabled ]]
local bSetOk, SetErrorMessage = pcall(function()
EntryButtonWidget:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
end)
ugcprint("【AN_TZ+SafeShowEntryButtonWidget】数据: bSetOk=" .. tostring(bSetOk) .. ", SetErrorMessage=" .. tostring(SetErrorMessage))
if bSetOk then
--[[ output log disabled ]]
else
ugcprint("【AN_TZ+SafeShowEntryButtonWidget】分支: SetVisibility失败，尝试ShowWidget恢复入口按钮")
local bShowOk, ShowErrorMessage = pcall(function()
UGCWidgetManagerSystem.ShowWidget(EntryButtonWidget)
end)
ugcprint("【AN_TZ+SafeShowEntryButtonWidget】数据: bShowOk=" .. tostring(bShowOk) .. ", ShowErrorMessage=" .. tostring(ShowErrorMessage))
if bShowOk then
--[[ output log disabled ]]
else
ugcprint("【AN_TZ+SafeShowEntryButtonWidget】错误: " .. tostring(ShowErrorMessage))
end
end
else
--[[ output log disabled ]]
end
--[[ output log disabled ]]
return nil
end

--- 安全隐藏并销毁单个停止按钮实例。
---@param Widget UUserWidget|nil 停止按钮UI实例
---@param WidgetName string 停止按钮实例来源名称
---@return nil 无返回值
local function SafeDestroyStopButtonWidget(Widget, WidgetName)
--[[ output log disabled ]]
--[[ output log disabled ]]
if IsWidgetValid(Widget) then
--[[ output log disabled ]]
local bHideOk, HideErrorMessage = pcall(function()
UGCWidgetManagerSystem.HideWidget(Widget)
end)
ugcprint("【AN_TZ+SafeDestroyStopButtonWidget】数据: bHideOk=" .. tostring(bHideOk) .. ", HideErrorMessage=" .. tostring(HideErrorMessage))
local bDestroyOk, DestroyErrorMessage = pcall(function()
UGCWidgetManagerSystem.DestroyWidget(Widget)
end)
ugcprint("【AN_TZ+SafeDestroyStopButtonWidget】数据: bDestroyOk=" .. tostring(bDestroyOk) .. ", DestroyErrorMessage=" .. tostring(DestroyErrorMessage))
if bHideOk and bDestroyOk then
--[[ output log disabled ]]
else
ugcprint("【AN_TZ+SafeDestroyStopButtonWidget】错误: Hide或Destroy失败")
end
else
--[[ output log disabled ]]
end
--[[ output log disabled ]]
return nil
end

--- 初始化停止按钮UI，绑定停止按钮事件。
---@return nil 无返回值
function AN_TZ:Construct()
	pcall(require("Script.Common.UI.UIMotionKit").BindHudButton, self, self.Button_73, self)
--[[ output log disabled ]]
--[[ output log disabled ]]
local bOk, ErrorMessage = pcall(function()
--[[ output log disabled ]]
self:LuaInit()
end)
ugcprint("【AN_TZ+Construct】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
if bOk then
--[[ output log disabled ]]
else
ugcprint("【AN_TZ+Construct】错误: " .. tostring(ErrorMessage))
end
--[[ output log disabled ]]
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
--[[ output log disabled ]]
--[[ output log disabled ]]
if self.bInitDoOnce then
--[[ output log disabled ]]
else
--[[ output log disabled ]]
self.bInitDoOnce = true
if self.Button_73 then
--[[ output log disabled ]]
self.Button_73.OnClicked:Add(self.Button_73_OnClicked, self)
--[[ output log disabled ]]
else
ugcprint("【AN_TZ+LuaInit】错误: Button_73为空，无法绑定点击事件")
end
end
-- [Editor Generated Lua] BindingProperty Begin:
self.TextBlock_49:BindingProperty("Text", self.TextBlock_49_Text, self);
	-- [Editor Generated Lua] BindingProperty End;

-- [Editor Generated Lua] BindingEvent Begin:

-- [Editor Generated Lua] BindingEvent End;
--[[ output log disabled ]]
return nil
end

--- 点击停止按钮后停止当前护理行为、恢复玩家移动、恢复入口按钮并销毁停止按钮UI。
---@return nil 无返回值
function AN_TZ:Button_73_OnClicked()
--[[ output log disabled ]]
local PlayerController = nil -- 本地玩家控制器，用于发起停止护理RPC和清理UI缓存
local bShouldDestroyStopButton = true -- 是否应该执行停止按钮销毁流程，点击停止后始终置为true
local bOk, ErrorMessage = pcall(function()
PlayerController = UGCGameSystem.GetLocalPlayerController()
bShouldDestroyStopButton = true
--[[ output log disabled ]]
if PlayerController then
--[[ output log disabled ]]
local AreaCareType = self.AreaCareType or PlayerController.CurrentAreaCareType or DefaultAreaCareType -- 停止护理类型，优先使用按钮上下文
local AreaRideType = self.AreaRideType or PlayerController.CurrentAreaRideType or DefaultAreaRideType -- 停止游乐类型，优先使用按钮上下文
--[[ output log disabled ]]
UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "KHDRPC_Call", "ServerRPC_StopAreaCare", AreaCareType, AreaRideType)
--[[ output log disabled ]]
local TargetEntryButtonWidget = self.EntryButtonWidget or PlayerController.CurrentAreaEntryButtonWidget -- 待恢复显示的入口按钮UI实例，优先使用停止按钮上下文
--[[ output log disabled ]]
SafeShowEntryButtonWidget(TargetEntryButtonWidget)
else
ugcprint("【AN_TZ+Button_73_OnClicked】错误: PlayerController为空，无法发送停止护理RPC，但仍尝试销毁停止按钮UI")
end
pcall(function()
    local guard = require("Script.Common.UI.FullScreenHudGuard")
    guard.Exit("PetChoice1")
    guard.Exit("AreaPetChoice")
end)
UGCGameSystem.SetMouseCursorShowState(false)
--[[ output log disabled ]]
end)
ugcprint("【AN_TZ+Button_73_OnClicked】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage) .. ", bShouldDestroyStopButton=" .. tostring(bShouldDestroyStopButton))
if bOk then
--[[ output log disabled ]]
else
ugcprint("【AN_TZ+Button_73_OnClicked】错误: " .. tostring(ErrorMessage))
ugcprint("【AN_TZ+Button_73_OnClicked】分支: 停止流程异常，仍执行兜底销毁停止按钮UI")
end
if bShouldDestroyStopButton then
--[[ output log disabled ]]
local bDestroyOk, DestroyErrorMessage = pcall(function()
SafeDestroyStopButtonWidget(self, "self")
if PlayerController and PlayerController.CurrentAreaStopButtonWidget and PlayerController.CurrentAreaStopButtonWidget ~= self then
--[[ output log disabled ]]
SafeDestroyStopButtonWidget(PlayerController.CurrentAreaStopButtonWidget, "PlayerController.CurrentAreaStopButtonWidget")
else
--[[ output log disabled ]]
end
DestroyStopButtonWidget(self, PlayerController)
end)
ugcprint("【AN_TZ+Button_73_OnClicked】数据: bDestroyOk=" .. tostring(bDestroyOk) .. ", DestroyErrorMessage=" .. tostring(DestroyErrorMessage))
if bDestroyOk then
--[[ output log disabled ]]
else
ugcprint("【AN_TZ+Button_73_OnClicked】错误: " .. tostring(DestroyErrorMessage))
end
else
--[[ output log disabled ]]
end
--[[ output log disabled ]]
return nil
end

function AN_TZ:TextBlock_49_Text(ReturnValue)
	return "";
end

-- [Editor Generated Lua] function define End;

return AN_TZ
