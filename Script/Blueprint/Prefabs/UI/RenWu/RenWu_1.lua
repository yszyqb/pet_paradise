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
local RenWu_1 = { bInitDoOnce = false }
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）

function RenWu_1:Construct()
	self:InitMotion()
	-- 切换到商店主界面布局
	local ShopLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C')
	WidgetLayoutHelper.SetLayout(ShopLayoutPath)
	self.Button_54.OnClicked:Add(self.Button_54_OnClicked, self);
	self.Button_98.OnClicked:Add(self.Button_98_OnClicked, self);
	self:LuaInit();
	
end

--- 注册每日打工计数变化回调，并在客户端属性同步后立即刷新界面。
--- @return boolean 是否注册成功
function RenWu_1:RegisterDayWorkCountChangedDelegate()
	ugcprint("【RenWu_1+RegisterDayWorkCountChangedDelegate】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self.HasAuthority and self:HasAuthority() or "Unavailable"))
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self) -- 当前本地玩家控制器。
	local PlayerPawn = PlayerController and PlayerController:K2_GetPawn() or nil -- 当前本地玩家角色。
	if not PlayerPawn then
		ugcprint("【RenWu_1+RegisterDayWorkCountChangedDelegate】错误: PlayerPawn为空, PlayerController=" .. tostring(PlayerController))
		return false
	end
	local registerOk, changedDelegate = pcall(function() -- 属性变化委托注册结果与代理句柄。
		return UGCAttributeSystem.AddGameAttributeChangedDelegate(PlayerPawn, "DaylityWorkCount", function(AttributeOwner, AttrName, CurValue)
			ugcprint("【RenWu_1+OnDayWorkCountChanged】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(AttributeOwner and AttributeOwner:HasAuthority()) .. ", AttributeOwner=" .. tostring(AttributeOwner) .. ", AttrName=" .. tostring(AttrName) .. ", CurValue=" .. tostring(CurValue))
			local normalizedValue = math.floor(tonumber(CurValue) or 0) -- 客户端界面使用的整数计数。
			local displayValue = math.min(normalizedValue, 10) -- 文本展示上限。
			self.TextBlock_391:SetText(string.format("(%d / 10)", displayValue))
			self:RefreshDayWorkState()
			ugcprint("【RenWu_1+OnDayWorkCountChanged】出口: normalizedValue=" .. tostring(normalizedValue) .. ", displayValue=" .. tostring(displayValue))
		end)
	end)
	if not registerOk or not changedDelegate then
		ugcprint("【RenWu_1+RegisterDayWorkCountChangedDelegate】错误: 注册失败, Error=" .. tostring(changedDelegate))
		return false
	end
	self.DayWorkCountChangedOwner = PlayerPawn -- 委托所属角色，销毁界面时用于解绑。
	self.DayWorkCountChangedDelegate = changedDelegate -- 属性变化代理句柄。
	ugcprint("【RenWu_1+RegisterDayWorkCountChangedDelegate】出口: 注册成功, PlayerPawn=" .. tostring(PlayerPawn) .. ", Delegate=" .. tostring(changedDelegate))
	return true
end

--- 移除每日打工计数变化回调，供所有界面销毁路径复用。
--- @return boolean 是否移除成功
function RenWu_1:UnregisterDayWorkCountChangedDelegate()
	ugcprint("【RenWu_1+UnregisterDayWorkCountChangedDelegate】入口: self=" .. tostring(self) .. ", Delegate=" .. tostring(self.DayWorkCountChangedDelegate))
	if self.DayWorkCountChangedOwner and self.DayWorkCountChangedDelegate then
		local removeOk, removeError = pcall(function() -- 属性变化委托移除结果与错误信息。
			UGCAttributeSystem.RemoveGameAttributeChangedDelegate(self.DayWorkCountChangedOwner, "DaylityWorkCount", self.DayWorkCountChangedDelegate)
		end)
		if not removeOk then
			ugcprint("【RenWu_1+UnregisterDayWorkCountChangedDelegate】错误: 移除委托失败, Error=" .. tostring(removeError))
			return false
		else
			ugcprint("【RenWu_1+UnregisterDayWorkCountChangedDelegate】关键数据: 每日打工计数委托已移除")
		end
	else
		ugcprint("【RenWu_1+UnregisterDayWorkCountChangedDelegate】分支: 无已注册委托, 跳过移除")
	end
	self.DayWorkCountChangedOwner = nil
	self.DayWorkCountChangedDelegate = nil
	ugcprint("【RenWu_1+UnregisterDayWorkCountChangedDelegate】出口: 移除成功")
	return true
end

--- 销毁界面前移除每日打工计数变化回调。
--- @return nil
function RenWu_1:Destruct()
	UIMotionKit.Release(self)
	ugcprint("【RenWu_1+Destruct】入口: self=" .. tostring(self))
	local unregisterOk = self:UnregisterDayWorkCountChangedDelegate() -- 销毁事件触发时的委托解绑结果。
	ugcprint("【RenWu_1+Destruct】出口: unregisterOk=" .. tostring(unregisterOk))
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
	self.TextBlock_391:BindingProperty("Text", self.TextBlock_391_Text, self);
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	
	
	
	-- [Editor Generated Lua] BindingEvent End;

	-- 跨天检测：如果跨天了向服务端请求重置每日打工计数
	self:TryResetDailyWorkCount()

	-- 初始化每日任务图标状态
	self:RefreshDayWorkState()
	self:RegisterDayWorkCountChangedDelegate()

	-- 注入父UI引用到RenWuLan，供页面切换时关闭当前页
	if self.RenWuLan then
		self.RenWuLan.ParentWidget = self
	end
end

--- 设置Image控件纹理的工具函数
---@param ImageWidget UImage 图片控件
---@param RelativePath string 图片资源相对路径（如 'TuPian/RenWu/RW6.RW6'）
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
	ugcprint("【RenWu_1+TryResetDailyWorkCount】入口: self=" .. tostring(self) .. ", PlayerController=" .. tostring(PlayerController) .. ", HasAuthority=" .. tostring(hasAuthority))
	ugcprint("【RenWu_1+TryResetDailyWorkCount】分支: 跨天计数已由PetActorDic.LoadPlayerArchive基于ExitTime处理，任务页不发送重置RPC")
	ugcprint("【RenWu_1+TryResetDailyWorkCount】出口: resetRequested=false")
	return true
end

--- 刷新每日任务状态（图标 + 按钮可用性）
function RenWu_1:RefreshDayWorkState()
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【RenWu_1+RefreshDayWorkState】错误: PlayerController为空")
		return
	end
	local PlayerPawn = PlayerController:K2_GetPawn()
	if not PlayerPawn then
		ugcprint("【RenWu_1+RefreshDayWorkState】错误: PlayerPawn为空")
		return
	end
	-- 检查是否已领取过（DaylityWorkCount=9999999为已领取标记）
	local DaylityWorkCount = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "DaylityWorkCount") or 0
	DaylityWorkCount = math.floor(DaylityWorkCount)
	if DaylityWorkCount >= 9999999 then
		--[[ output log disabled ]]
		self:SetImageTexture(self.Image_386, 'TuPian/RenWu/RW7.RW7')
		self.Button_98:SetIsEnabled(false)
		--[[ output log disabled ]]
		return
	end
	--[[ output log disabled ]]
	if DaylityWorkCount >= 10 then
		--[[ output log disabled ]]
		self:SetImageTexture(self.Image_386, 'TuPian/RenWu/RW6.RW6')
		self.Button_98:SetIsEnabled(true)
	else
		--[[ output log disabled ]]
		self.Button_98:SetIsEnabled(false)
	end
	--[[ output log disabled ]]
end

--- 每日任务领取按钮 → 通过RPC转到服务端领取奖励
function RenWu_1:Button_98_OnClicked()
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【RenWu_1+Button_98_OnClicked】错误: PlayerController为空")
		return nil
	end
	local PlayerPawn = PlayerController:K2_GetPawn()
	if not PlayerPawn then
		ugcprint("【RenWu_1+Button_98_OnClicked】错误: PlayerPawn为空")
		return nil
	end
	-- 客户端检查是否已领取（GetGameAttributeValue 双端可用）
	local DaylityWorkCount = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "DaylityWorkCount") or 0
	DaylityWorkCount = math.floor(DaylityWorkCount)
	--[[ output log disabled ]]
	if DaylityWorkCount >= 9999999 then
		--[[ output log disabled ]]
		return nil
	end
	if DaylityWorkCount < 10 then
		--[[ output log disabled ]]
		--[[ output log disabled ]]
		return nil
	end
	-- 通过RPC调用服务端领取奖励（AddGameAttributeValue/AddItemV2/SetGameAttributeValue均为服务端API）
	UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "KHDRPC_Call", "ServerRPC_ClaimDayWorkReward")
	--[[ output log disabled ]]
	-- 乐观更新：客户端先切换图片和按钮状态
	self:SetImageTexture(self.Image_386, 'TuPian/RenWu/RW7.RW7')
	self.Button_98:SetIsEnabled(false)
	--[[ output log disabled ]]
	return nil
end

function RenWu_1:TextBlock_391_Text(ReturnValue)
	--[[ output log disabled ]]
	local DaylityWorkCount = 0
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local PlayerPawn = PlayerController:K2_GetPawn()
		if PlayerPawn then
			DaylityWorkCount = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "DaylityWorkCount") or 0
		end
	end
	DaylityWorkCount = math.floor(DaylityWorkCount)
	if DaylityWorkCount > 10 then
		DaylityWorkCount = 10
	end
	LimitedLog.UpdateState(self, "TextBlock_391_Text_Entry", DaylityWorkCount)
	LimitedLog.UpdateState(self, "TextBlock_391_Text_Data", DaylityWorkCount)
	LimitedLog.UpdateState(self, "TextBlock_391_Text_Exit", DaylityWorkCount)
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	return string.format("(%d / 10)", DaylityWorkCount)
end

--- 关闭按钮 → 隐藏并销毁当前UI，恢复默认主界面布局
function RenWu_1:Button_54_OnClicked()
	ugcprint("【RenWu_1+Button_54_OnReleased】=== 开始[关闭当前UI] ===")
	local unregisterOk = self:UnregisterDayWorkCountChangedDelegate() -- 主动关闭界面前的委托解绑结果。
	ugcprint("【RenWu_1+Button_54_OnReleased】关键数据: unregisterOk=" .. tostring(unregisterOk))
	-- 恢复默认主界面布局
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	WidgetLayoutHelper.SetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【RenWu_1+Button_54_OnReleased】=== [关闭当前UI]完毕 ===")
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

return RenWu_1
