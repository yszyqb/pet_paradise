---@class OpenShop_C:UUserWidget
---@field BeiBao UImage
---@field Button_90 UButton
---@field ChanKu UImage
---@field ChenHao UButton
---@field Common_Avatar_BP Common_Avatar_BP_C
---@field DiTu UImage
---@field HelpBtn UImage
---@field Image_36 UImage
---@field Image_69 UImage
---@field Image_125 UImage
---@field Image_133 UImage
---@field Image_158 UImage
---@field Image_203 UImage
---@field Image_314 UImage
---@field Image_380 UImage
---@field PaiHangBan UImage
---@field QianDao UImage
---@field RenWu UImage
---@field Shangcheng UImage
---@field TextBlock_0 UTextBlock
---@field TextBlock_55 UTextBlock
---@field TextBlock_79 UTextBlock
---@field TextBlock_125 UTextBlock
---@field TextBlock_177 UTextBlock
---@field TextBlock_234 UTextBlock
--Edit Below--
---@class OpenShop_C:UUserWidget
---@field BeiBao UImage
---@field Button_90 UButton
---@field ChanKu UImage
---@field ChenHao UButton
---@field Common_Avatar_BP Common_Avatar_BP_C
---@field DiTu UImage
---@field Image_36 UImage
---@field Image_125 UImage
---@field Image_133 UImage
---@field Image_158 UImage
---@field PaiHangBan UImage
---@field QianDao UImage
---@field RenWu UImage
---@field Shangcheng UImage
---@field TextBlock_55 UTextBlock
---@field TextBlock_79 UTextBlock
---@field TextBlock_125 UTextBlock
local OpenShop = { bInitDoOnce = false }
local CurrencyFormatter = require("Script.Common.Utils.CurrencyFormatter")
local AVATAR_RETRY_INTERVAL = 1.0 -- 玩家头像数据未就绪时的重试间隔（秒）
local AVATAR_MAX_ATTEMPTS = 10 -- 玩家头像初始化最大尝试次数
--- 安全隐藏区按钮（入口按钮/停止按钮/打工按钮），避免这些视口按钮盖住OpenShop。
--- 遵循PetChoice1隐藏入口按钮的既有模式（SetVisibility降级HideWidget）。
---@param Widget UUserWidget|nil 待隐藏的按钮控件
---@param WidgetName string 按钮名称（仅日志用）
---@return boolean 是否成功隐藏
local function HideAreaButton(Widget, WidgetName)
    ugcprint("【OpenShop+HideAreaButton】=== 开始[隐藏区域按钮] ===")
    local TargetName = tostring(WidgetName or "UnknownWidget") -- 待隐藏区域按钮的日志名称。
    ugcprint("【OpenShop+HideAreaButton】数据: Widget=" .. tostring(Widget) .. ", WidgetName=" .. TargetName)
    if not Widget then
        ugcprint("【OpenShop+HideAreaButton】分支: Widget为空，无法隐藏")
        ugcprint("【OpenShop+HideAreaButton】=== [隐藏区域按钮]完毕：失败-Widget为空 ===")
        return false
    else
        ugcprint("【OpenShop+HideAreaButton】分支: Widget有效，开始隐藏")
    end
    local bOk, ErrorMessage = pcall(function() -- 区域按钮隐藏操作结果与错误信息。
        if Widget.SetVisibility then
            ugcprint("【OpenShop+HideAreaButton】分支: 使用SetVisibility(Collapsed)隐藏")
            Widget:SetVisibility(ESlateVisibility.Collapsed)
        else
            ugcprint("【OpenShop+HideAreaButton】分支: SetVisibility不可用，使用HideWidget隐藏")
            UGCWidgetManagerSystem.HideWidget(Widget)
        end
    end)
    ugcprint("【OpenShop+HideAreaButton】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        ugcprint("【OpenShop+HideAreaButton】分支: 区域按钮隐藏成功")
        ugcprint("【OpenShop+HideAreaButton】=== [隐藏区域按钮]完毕：成功 ===")
    else
        ugcprint("【OpenShop+HideAreaButton】错误: " .. tostring(ErrorMessage))
        ugcprint("【OpenShop+HideAreaButton】=== [隐藏区域按钮]完毕：失败 ===")
    end
    return bOk
end
--- 安全恢复区按钮显示（入口按钮/停止按钮/打工按钮），在OpenShop销毁时恢复。
--- 遵循AN_TZ恢复入口按钮的既有模式（SetVisibility降级ShowWidget）。
---@param Widget UUserWidget|nil 待恢复的按钮控件
---@param WidgetName string 按钮名称（仅日志用）
---@return boolean 是否成功恢复
local function ShowAreaButton(Widget, WidgetName)
    ugcprint("【OpenShop+ShowAreaButton】=== 开始[恢复区域按钮] ===")
    local TargetName = tostring(WidgetName or "UnknownWidget") -- 待恢复区域按钮的日志名称。
    ugcprint("【OpenShop+ShowAreaButton】数据: Widget=" .. tostring(Widget) .. ", WidgetName=" .. TargetName)
    if not Widget then
        ugcprint("【OpenShop+ShowAreaButton】分支: Widget为空，无法恢复")
        ugcprint("【OpenShop+ShowAreaButton】=== [恢复区域按钮]完毕：失败-Widget为空 ===")
        return false
    else
        ugcprint("【OpenShop+ShowAreaButton】分支: Widget有效，开始恢复")
    end
    local bOk, ErrorMessage = pcall(function() -- 区域按钮恢复操作结果与错误信息。
        if Widget.SetVisibility then
            ugcprint("【OpenShop+ShowAreaButton】分支: 使用SetVisibility(SelfHitTestInvisible)恢复")
            Widget:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
        else
            ugcprint("【OpenShop+ShowAreaButton】分支: SetVisibility不可用，使用ShowWidget恢复")
            UGCWidgetManagerSystem.ShowWidget(Widget)
        end
    end)
    ugcprint("【OpenShop+ShowAreaButton】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        ugcprint("【OpenShop+ShowAreaButton】分支: 区域按钮恢复成功")
        ugcprint("【OpenShop+ShowAreaButton】=== [恢复区域按钮]完毕：成功 ===")
    else
        ugcprint("【OpenShop+ShowAreaButton】错误: " .. tostring(ErrorMessage))
        ugcprint("【OpenShop+ShowAreaButton】=== [恢复区域按钮]完毕：失败 ===")
    end
    return bOk
end
--- 初始化本地玩家头像控件，仅在客户端 UI 中读取本地玩家状态。
--- @param AttemptIndex number 当前尝试次数
--- @return boolean 是否成功初始化头像
function OpenShop:InitLocalAvatar(AttemptIndex)
	ugcprint("【OpenShop+InitLocalAvatar】=== 开始初始化本地玩家头像 ===")
	local CurrentAttempt = tonumber(AttemptIndex) or 1 -- 当前头像初始化尝试次数。
	local HasAuthority = "不可用" -- 当前 UI 对象的 Authority 状态，用于日志追踪。
	if self and self.HasAuthority then
		HasAuthority = self:HasAuthority()
		ugcprint("【OpenShop+InitLocalAvatar】分支: HasAuthority 可安全调用")
	else
		ugcprint("【OpenShop+InitLocalAvatar】分支: HasAuthority 不可用，当前按客户端 UI 流程继续")
	end
	ugcprint("【OpenShop+InitLocalAvatar】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", CurrentAttempt=" .. tostring(CurrentAttempt) .. ", MaxAttempts=" .. tostring(AVATAR_MAX_ATTEMPTS))
	local PlayerController = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器，用于获取本地玩家状态。
	ugcprint("【OpenShop+InitLocalAvatar】数据: PlayerController=" .. tostring(PlayerController))
	if not PlayerController then
		ugcprint("【OpenShop+InitLocalAvatar】分支: 本地 PlayerController 不可用")
		ugcprint("【OpenShop+InitLocalAvatar】=== 初始化本地玩家头像完毕：失败，PlayerController 不可用 ===")
		return false
	end
	local PlayerState = UGCGameSystem.GetPlayerStateByPlayerController(PlayerController) -- 本地玩家状态，提供头像展示数据。
	ugcprint("【OpenShop+InitLocalAvatar】数据: PlayerState=" .. tostring(PlayerState) .. ", Common_Avatar_BP=" .. tostring(self.Common_Avatar_BP))
	if not PlayerState then
		ugcprint("【OpenShop+InitLocalAvatar】分支: PlayerState 不可用")
		ugcprint("【OpenShop+InitLocalAvatar】=== 初始化本地玩家头像完毕：失败，PlayerState 不可用 ===")
		return false
	elseif not self.Common_Avatar_BP then
		ugcprint("【OpenShop+InitLocalAvatar】分支: Common_Avatar_BP 不可用")
		ugcprint("【OpenShop+InitLocalAvatar】=== 初始化本地玩家头像完毕：失败，Common_Avatar_BP 不可用 ===")
		return false
	else
		ugcprint("【OpenShop+InitLocalAvatar】分支: PlayerState 与 Common_Avatar_BP 均可用")
	end
	local PlayerKey = UGCGameSystem.GetPlayerKeyByPlayerController(PlayerController) -- 本地玩家 PlayerKey，用于换取头像控件要求的 UID。
	ugcprint("【OpenShop+InitLocalAvatar】数据: APIPlayerKey=" .. tostring(PlayerKey) .. ", PlayerStatePlayerKey=" .. tostring(PlayerState.PlayerKey))
	if tonumber(PlayerKey) == nil or tonumber(PlayerKey) <= 0 then
		ugcprint("【OpenShop+InitLocalAvatar】分支: API返回的PlayerKey未就绪，回退读取PlayerState.PlayerKey")
		PlayerKey = PlayerState.PlayerKey or 0
	else
		ugcprint("【OpenShop+InitLocalAvatar】分支: API返回的PlayerKey有效")
	end
	local UID = 0 -- 本地玩家平台 UID，默认保持无效值，仅在 PlayerKey 有效且接口调用成功时更新。
	if tonumber(PlayerKey) ~= nil and tonumber(PlayerKey) > 0 then
		ugcprint("【OpenShop+InitLocalAvatar】分支: PlayerKey有效，开始安全获取UID")
		local bUIDSuccess, UIDResult = pcall(function() -- UID接口调用是否成功及其返回结果，用于保护Lua绑定层异常。
			return UGCGameSystem.GetUIDByPlayerKey(PlayerKey)
		end)
		ugcprint("【OpenShop+InitLocalAvatar】数据: bUIDSuccess=" .. tostring(bUIDSuccess) .. ", UIDResult=" .. tostring(UIDResult))
		if bUIDSuccess then
			ugcprint("【OpenShop+InitLocalAvatar】分支: UID接口调用成功")
			UID = UIDResult or 0
		else
			ugcprint("【OpenShop+InitLocalAvatar】分支: UID接口调用失败")
			ugcprint("【OpenShop+InitLocalAvatar】错误: " .. tostring(UIDResult))
		end
	else
		ugcprint("【OpenShop+InitLocalAvatar】分支: PlayerKey无效，不调用GetUIDByPlayerKey")
	end
	local IconURL = PlayerState.IconURL or "" -- 玩家平台头像 URL，传入头像控件。
	local Gender = PlayerState.PlatformGender or 0 -- 玩家平台性别，传入头像控件。
	local FrameLevel = PlayerState.SegmentLevel or 0 -- 玩家段位等级，传入头像控件。
	local PlayerLevel = PlayerState.PlayerLevel or 0 -- 玩家等级，传入头像控件。
	local bPlatformAvatarReady = true -- 平台头像数据是否完整，用于决定初始化后是否继续重试。
	ugcprint("【OpenShop+InitLocalAvatar】数据: PlayerKey=" .. tostring(PlayerKey) .. ", UID=" .. tostring(UID) .. ", IconURL=" .. tostring(IconURL) .. ", Gender=" .. tostring(Gender) .. ", FrameLevel=" .. tostring(FrameLevel) .. ", PlayerLevel=" .. tostring(PlayerLevel))
	if tonumber(UID) == nil or tonumber(UID) <= 0 then
		bPlatformAvatarReady = false
		ugcprint("【OpenShop+InitLocalAvatar】分支: UID尚未就绪，按个人信息界面现有方式同步当前数据，并保留重试；实际显示待PIE验证")
	elseif tostring(IconURL) == "" then
		bPlatformAvatarReady = false
		ugcprint("【OpenShop+InitLocalAvatar】分支: IconURL尚未就绪，按个人信息界面现有方式同步当前数据，并保留重试；实际显示待PIE验证")
	else
		ugcprint("【OpenShop+InitLocalAvatar】分支: UID与IconURL均已就绪")
	end
	local bInitSuccess, ErrorMessage = pcall(function() -- 头像控件初始化结果与失败原因，用于保护 UI 调用。
		self.Common_Avatar_BP:InitView(1, UID, IconURL, Gender, FrameLevel, PlayerLevel, true, true)
	end)
	ugcprint("【OpenShop+InitLocalAvatar】数据: bInitSuccess=" .. tostring(bInitSuccess) .. ", bPlatformAvatarReady=" .. tostring(bPlatformAvatarReady) .. ", ErrorMessage=" .. tostring(ErrorMessage))
	if bInitSuccess and bPlatformAvatarReady then
		ugcprint("【OpenShop+InitLocalAvatar】分支: Common_Avatar_BP.InitView 调用成功，平台头像数据完整")
		ugcprint("【OpenShop+InitLocalAvatar】=== 初始化本地玩家头像完毕：成功 ===")
		return true
	elseif bInitSuccess then
		ugcprint("【OpenShop+InitLocalAvatar】分支: Common_Avatar_BP.InitView 调用完成，但平台头像数据未就绪，实际显示待PIE验证并继续重试")
		ugcprint("【OpenShop+InitLocalAvatar】=== 初始化本地玩家头像完毕：已提交当前数据，等待平台数据 ===")
		return false
	else
		ugcprint("【OpenShop+InitLocalAvatar】分支: Common_Avatar_BP.InitView 调用失败")
		ugcprint("【OpenShop+InitLocalAvatar】错误: " .. tostring(ErrorMessage))
		ugcprint("【OpenShop+InitLocalAvatar】=== 初始化本地玩家头像完毕：失败，InitView 调用异常 ===")
		return false
	end
end
--- 按固定间隔继续尝试初始化头像，成功或达到最大次数后停止。
--- @return nil 无返回值
function OpenShop:ScheduleAvatarInitRetry()
	ugcprint("【OpenShop+ScheduleAvatarInitRetry】=== 开始安排头像初始化重试 ===")
	local CurrentAttempt = tonumber(self._AvatarInitAttempt) or 0 -- 已执行的头像初始化尝试次数。
	ugcprint("【OpenShop+ScheduleAvatarInitRetry】数据: self=" .. tostring(self) .. ", CurrentAttempt=" .. tostring(CurrentAttempt) .. ", MaxAttempts=" .. tostring(AVATAR_MAX_ATTEMPTS) .. ", ExistingTimer=" .. tostring(self._AvatarInitRetryTimer))
	if CurrentAttempt >= AVATAR_MAX_ATTEMPTS then
		ugcprint("【OpenShop+ScheduleAvatarInitRetry】分支: 已达到最大尝试次数，停止重试")
		ugcprint("【OpenShop+ScheduleAvatarInitRetry】=== 安排头像初始化重试完毕：达到上限 ===")
	elseif self._AvatarInitRetryTimer then
		ugcprint("【OpenShop+ScheduleAvatarInitRetry】分支: 已存在重试定时器，跳过重复创建")
		ugcprint("【OpenShop+ScheduleAvatarInitRetry】=== 安排头像初始化重试完毕：定时器已存在 ===")
	else
		ugcprint("【OpenShop+ScheduleAvatarInitRetry】分支: 创建下一次头像初始化定时器")
		self._AvatarInitRetryTimer = UGCGameSystem.SetTimer(self, function()
			ugcprint("【OpenShop+ScheduleAvatarInitRetry】=== 开始执行头像初始化重试回调 ===")
			self._AvatarInitRetryTimer = nil -- 当前头像重试回调已触发，清空定时器句柄。
			self._AvatarInitAttempt = (tonumber(self._AvatarInitAttempt) or 0) + 1 -- 当前头像初始化尝试次数。
			local RetrySuccess = self:InitLocalAvatar(self._AvatarInitAttempt) -- 本次头像初始化是否成功。
			ugcprint("【OpenShop+ScheduleAvatarInitRetry】数据: Attempt=" .. tostring(self._AvatarInitAttempt) .. ", RetrySuccess=" .. tostring(RetrySuccess))
			if RetrySuccess then
				ugcprint("【OpenShop+ScheduleAvatarInitRetry】分支: 头像初始化成功，停止后续重试")
				ugcprint("【OpenShop+ScheduleAvatarInitRetry】=== 执行头像初始化重试回调完毕：成功 ===")
			elseif self._AvatarInitAttempt < AVATAR_MAX_ATTEMPTS then
				ugcprint("【OpenShop+ScheduleAvatarInitRetry】分支: 头像数据仍未就绪，安排下一次重试")
				self:ScheduleAvatarInitRetry()
				ugcprint("【OpenShop+ScheduleAvatarInitRetry】=== 执行头像初始化重试回调完毕：继续重试 ===")
			else
				ugcprint("【OpenShop+ScheduleAvatarInitRetry】分支: 达到最大次数仍未就绪，保留日志供排查")
				ugcprint("【OpenShop+ScheduleAvatarInitRetry】=== 执行头像初始化重试回调完毕：最终失败 ===")
			end
		end, AVATAR_RETRY_INTERVAL, false) -- 下一次头像初始化重试定时器句柄。
		ugcprint("【OpenShop+ScheduleAvatarInitRetry】数据: NewTimer=" .. tostring(self._AvatarInitRetryTimer) .. ", RetryInterval=" .. tostring(AVATAR_RETRY_INTERVAL))
		ugcprint("【OpenShop+ScheduleAvatarInitRetry】=== 安排头像初始化重试完毕：成功 ===")
	end
end
--- 初始化 OpenShop 界面，并在头像平台数据未就绪时执行有上限的延迟重试。
--- @return nil 无返回值
function OpenShop:Construct()
	ugcprint("【OpenShop+Construct】=== 开始初始化 OpenShop 界面 ===")
	self._AvatarInitAttempt = 1 -- 当前头像初始化尝试次数，从首次立即尝试开始计数。
	local AvatarInitSuccess = self:InitLocalAvatar(self._AvatarInitAttempt) -- 首次头像初始化结果。
	ugcprint("【OpenShop+Construct】数据: AvatarInitAttempt=" .. tostring(self._AvatarInitAttempt) .. ", AvatarInitSuccess=" .. tostring(AvatarInitSuccess))
	if AvatarInitSuccess then
		ugcprint("【OpenShop+Construct】分支: 首次头像初始化成功，无需重试")
	else
		ugcprint("【OpenShop+Construct】分支: 首次头像数据未就绪，安排有上限的延迟重试")
		self:ScheduleAvatarInitRetry()
	end
	self.ChenHao.OnClicked:Add(self.Button_0_OnClicked, self);
	local PlayerController = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器，用于缓存并隐藏区按钮。
	ugcprint("【OpenShop+Construct】数据: PlayerController=" .. tostring(PlayerController))
	if PlayerController then
		ugcprint("【OpenShop+Construct】分支: 本地 PlayerController 可用，缓存并隐藏区按钮")
		-- 隐藏所有区按钮，防止盖住OpenShop
		self._SavedEntryBtn = PlayerController.CurrentAreaEntryButtonWidget
		self._SavedStopBtn = PlayerController.CurrentAreaStopButtonWidget
		self._SavedWorkBtn = PlayerController.CurrentWorkingAreaBtn
		-- ugcprint(string.format("【OpenShop+Construct】缓存区按钮: EntryBtn=%s, StopBtn=%s, WorkBtn=%s",
		-- 	tostring(self._SavedEntryBtn), tostring(self._SavedStopBtn), tostring(self._SavedWorkBtn)))
		HideAreaButton(self._SavedEntryBtn, "EntryBtn")
		HideAreaButton(self._SavedStopBtn, "StopBtn")
		HideAreaButton(self._SavedWorkBtn, "WorkBtn")
	else
		ugcprint("【OpenShop+Construct】分支: 本地 PlayerController 不可用，跳过区按钮缓存与隐藏")
	end
	self:LuaInit();
	ugcprint("【OpenShop+Construct】=== 初始化 OpenShop 界面完毕：成功 ===")
end
-- function OpenShop:Tick(MyGeometry, InDeltaTime)
-- end
--- 销毁 OpenShop 界面，并清理头像重试定时器及恢复区按钮。
function OpenShop:Destruct()
	ugcprint("【OpenShop+Destruct】=== 开始销毁 OpenShop 界面 ===")
	ugcprint("【OpenShop+Destruct】数据: AvatarInitRetryTimer=" .. tostring(self._AvatarInitRetryTimer))
	if self._AvatarInitRetryTimer then
		ugcprint("【OpenShop+Destruct】分支: 清理头像初始化重试定时器")
		UGCGameSystem.ClearTimer(self, self._AvatarInitRetryTimer)
		self._AvatarInitRetryTimer = nil -- 头像初始化重试定时器句柄，销毁时清空以避免 UI 销毁后回调。
		ugcprint("【OpenShop+Destruct】数据: AvatarInitRetryTimer 已清空")
	else
		ugcprint("【OpenShop+Destruct】分支: 无头像初始化重试定时器需要清理")
	end
	self._AvatarInitAttempt = nil -- UI 销毁时清空头像初始化尝试次数。
	ugcprint("【OpenShop+Destruct】数据: AvatarInitAttempt 已清空")
	-- 恢复之前隐藏的区按钮
	local PlayerController = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器，用于恢复先前隐藏的区按钮。
	ugcprint("【OpenShop+Destruct】数据: PlayerController=" .. tostring(PlayerController))
	if PlayerController then
		ugcprint("【OpenShop+Destruct】分支: 本地 PlayerController 可用，恢复区按钮")
		-- 从缓存恢复入口/停止按钮（仅当PlayerController缓存仍指向同一实例时恢复）
		if self._SavedEntryBtn and PlayerController.CurrentAreaEntryButtonWidget == self._SavedEntryBtn then
			ugcprint("【OpenShop+Destruct】分支: 恢复 EntryBtn")
			ShowAreaButton(self._SavedEntryBtn, "EntryBtn")
		else
			ugcprint("【OpenShop+Destruct】分支: EntryBtn 无需恢复")
		end
		if self._SavedStopBtn and PlayerController.CurrentAreaStopButtonWidget == self._SavedStopBtn then
			ugcprint("【OpenShop+Destruct】分支: 恢复 StopBtn")
			ShowAreaButton(self._SavedStopBtn, "StopBtn")
		else
			ugcprint("【OpenShop+Destruct】分支: StopBtn 无需恢复")
		end
		if self._SavedWorkBtn and PlayerController.CurrentWorkingAreaBtn == self._SavedWorkBtn then
			ugcprint("【OpenShop+Destruct】分支: 恢复 WorkBtn")
			ShowAreaButton(self._SavedWorkBtn, "WorkBtn")
		else
			ugcprint("【OpenShop+Destruct】分支: WorkBtn 无需恢复")
		end
	else
		ugcprint("【OpenShop+Destruct】分支: 本地 PlayerController 不可用，跳过区按钮恢复")
	end
	self._SavedEntryBtn = nil
	self._SavedStopBtn = nil
	self._SavedWorkBtn = nil
	ugcprint("【OpenShop+Destruct】=== 销毁 OpenShop 界面完毕：成功 ===")
end
-- [Editor Generated Lua] function define Begin:
function OpenShop:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.RenWu.OnMouseButtonDownEvent:Bind(self.Image_62_OnMouseButtonDownEvent, self);
	self.QianDao.OnMouseButtonDownEvent:Bind(self.Image_117_OnMouseButtonDownEvent, self);
	self.ChanKu.OnMouseButtonDownEvent:Bind(self.Image_119_OnMouseButtonDownEvent, self);
	self.BeiBao.OnMouseButtonDownEvent:Bind(self.Image_120_OnMouseButtonDownEvent, self);
	self.DiTu.OnMouseButtonDownEvent:Bind(self.Image_0_OnMouseButtonDownEvent, self);
	self.PaiHangBan.OnMouseButtonDownEvent:Bind(self.PaiHangBan_OnMouseButtonDownEvent, self);
	self.TextBlock_55:BindingProperty("Text", self.TextBlock_55_Text, self);
	self.TextBlock_125:BindingProperty("Text", self.TextBlock_125_Text, self);
	self.TextBlock_79:BindingProperty("Text", self.TextBlock_79_Text, self);
	self.Image_36.OnMouseButtonDownEvent:Bind(self.Image_36_OnMouseButtonDownEvent, self);
	self.TextBlock_0:BindingProperty("Text", self.TextBlock_0_Text, self);
	self.Image_69.OnMouseButtonDownEvent:Bind(self.Image_69_OnMouseButtonDownEvent, self);
	self.Shangcheng.OnMouseButtonDownEvent:Bind(self.Shangcheng_OnMouseButtonDownEvent, self);
	self.HelpBtn.OnMouseButtonDownEvent:Bind(self.HelpBtn_OnMouseButtonDownEvent, self);
	self.TextBlock_177:BindingProperty("Text", self.TextBlock_177_Text, self);
	self.Image_203:BindingProperty("Visibility", self.Image_203_Visibility, self);
	self.Image_380:BindingProperty("Visibility", self.Image_380_Visibility, self);
	self.Image_314:BindingProperty("Visibility", self.Image_314_Visibility, self);
	self.TextBlock_234:BindingProperty("Visibility", self.TextBlock_234_Visibility, self);
	self.TextBlock_234:BindingProperty("Text", self.TextBlock_234_Text, self);
	-- [Editor Generated Lua] BindingProperty End;
	-- [Editor Generated Lua] BindingEvent Begin:
	
	
	
	-- [Editor Generated Lua] BindingEvent End;
	
end
function OpenShop:Image_56_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ShopV2Manager:OpenMainUI();
end
--- 打开任务界面 RenWu_1
function OpenShop:Image_62_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	-- ugcprint("[OpenShop+Image_62_OnMouseButtonDownEvent] === 开始[打开任务界面] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		-- ugcprint("[OpenShop+Image_62_OnMouseButtonDownEvent] 错误: PlayerController为空")
		return nil
	end
	local RWClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/RenWu/RenWu_1.RenWu_1_C'))
	if not RWClass then
		-- ugcprint("[OpenShop+Image_62_OnMouseButtonDownEvent] 错误: 无法加载RenWu_1类")
		return nil
	end
	local RWUI = UserWidget.NewWidgetObjectBP(PlayerController, RWClass)
	if not RWUI then
		-- ugcprint("[OpenShop+Image_62_OnMouseButtonDownEvent] 错误: 无法创建RenWu_1实例")
		return nil
	end
	RWUI:AddToViewport(1000)
	-- ugcprint("[OpenShop+Image_62_OnMouseButtonDownEvent] === [打开任务界面]完毕 ===")
	return nil
end
function OpenShop:Image_117_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	SignInEventManager:OpenMainUI();
end
function OpenShop:Image_119_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self);
	-- ugcprint("OpenWarehouse 创建text1实例成功")
	local PetStateUIClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/text1.text1_C'));
	if not PetStateUIClass then
		-- ugcprint("[OpenWarehouse] 错误: 无法加载text1类")
		return nil;
	end
	local PetStateUI = UserWidget.NewWidgetObjectBP(PlayerController, PetStateUIClass);
	if not PetStateUI then
		-- ugcprint("[OpenWarehouse] 错误: 无法创建text1实例")
		return nil;
	end
	
	PetStateUI:AddToViewport(1000);
end
function OpenShop:Image_120_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	-- 默认打开背包+装备栏，不自动展开仓库；仓库仍可在背包界面内手动切换
	UGCBackpackSystemV2.OpenBackpackPanelStyle(0, 1)
end
function OpenShop:ProfitImg_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	local TimeItemClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/TimeItem.TimeItem_C'))
	if not TimeItemClass then
		-- ugcprint("[OpenShop] 错误: 无法加载TimeItem类")
		return nil
	end
	local TimeItemUI = UserWidget.NewWidgetObjectBP(PlayerController, TimeItemClass)
	if not TimeItemUI then
		-- ugcprint("[OpenShop] 错误: 无法创建TimeItem实例")
		return nil
	end
	TimeItemUI:AddToViewport(1000)
	return nil
end
function OpenShop:Image_0_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
    local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self);
	local PetStateUIClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/ditu.ditu_C'));
	if not PetStateUIClass then
		-- ugcprint("[OpenWarehouse] 错误: 无法加载text1类")
		return nil;
	end
	local PetStateUI = UserWidget.NewWidgetObjectBP(PlayerController, PetStateUIClass);
	if not PetStateUI then
		-- ugcprint("[OpenWarehouse] 错误: 无法创建text1实例")
		return nil;
	end
	PetStateUI:AddToViewport(1000);
	return nil;
end
function OpenShop:MonthCard_Text(ReturnValue)
	return "MonthCard";
end
function OpenShop:SeaSonCard_Text(ReturnValue)
	return "SeaSonCard";
end
function OpenShop:WorkDouble_Text(ReturnValue)
	return "WorkDouble";
end
function OpenShop:WorkIncome_Text(ReturnValue)
	return "WorkIncome";
end
--- 打开称号选择界面 ChenHaoXuanZhe
function OpenShop:Button_0_OnClicked()
	-- ugcprint("[OpenShop+Button_0_OnClicked] === 开始[打开称号选择界面] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self);
	local ChenHaoUIClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/GeRenXingXi/GeRenXinXi.GeRenXinXi_C'));
	if not ChenHaoUIClass then
		-- ugcprint("[OpenShop+Button_0_OnClicked] 错误: 无法加载ChenHaoXuanZhe类")
		return nil;
	end
	local ChenHaoUI = UserWidget.NewWidgetObjectBP(PlayerController, ChenHaoUIClass);
	if not ChenHaoUI then
		-- ugcprint("[OpenShop+Button_0_OnClicked] 错误: 无法创建ChenHaoXuanZhe实例")
		return nil;
	end
	ChenHaoUI:AddToViewport(1000);
	-- ugcprint("[OpenShop+Button_0_OnClicked] === [打开称号选择界面]完毕 ===")
	return nil;
end
--- 打开商店页面 ShanDian_CW
function OpenShop:Shangcheng_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	-- ugcprint("[OpenShop+Shangcheng_OnMouseButtonDownEvent] === 开始[打开商店宠物页] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		-- ugcprint("[OpenShop+Shangcheng_OnMouseButtonDownEvent] 错误: PlayerController为空")
		return nil
	end
	local CWClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDian_CWJB.ShanDian_CWJB_C'))
	if not CWClass then
		-- ugcprint("[OpenShop+Shangcheng_OnMouseButtonDownEvent] 错误: 无法加载ShanDian_CWJB类")
		return nil
	end
	local CWUI = UserWidget.NewWidgetObjectBP(PlayerController, CWClass)
	if not CWUI then
		-- ugcprint("[OpenShop+Shangcheng_OnMouseButtonDownEvent] 错误: 无法创建ShanDian_CW实例")
		return nil
	end
	CWUI:AddToViewport(1000)
	-- 全局缓存商店UI引用，供抽取UI（ChongWuChouQu）关闭商店用
	_G["_ShanDianCWJB"] = CWUI
	-- ugcprint("[OpenShop+Shangcheng_OnMouseButtonDownEvent] === [打开商店宠物页]完毕 ===")
	return nil
end
--- 保留旧按钮事件入口，兼容已有蓝图事件引用。
function OpenShop:Button_90_OnClicked()
	return self:Shangcheng_OnMouseButtonDownEvent()
end
function OpenShop:PaiHangBan_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
    -- ugcprint("【OpenShop+PaiHangBan_OnMouseButtonDownEvent】=== 开始打开排行榜 ===")
    local success, err = pcall(function()
        RankingListManager:OpenRankingList()
        -- ugcprint("【OpenShop+PaiHangBan_OnMouseButtonDownEvent】排行榜已打开")
    end)
    if not success then
        -- ugcprint("【OpenShop+PaiHangBan_OnMouseButtonDownEvent】错误: " .. tostring(err))
    end
    -- ugcprint("【OpenShop+PaiHangBan_OnMouseButtonDownEvent】=== 完毕 ===")
    return nil
end
--- TextBlock_55文本绑定：显示当前玩家昵称
---@param ReturnValue string 默认返回值
---@return string 玩家昵称
function OpenShop:TextBlock_55_Text(ReturnValue)
	-- ugcprint("【OpenShop+TextBlock_55_Text】=== 开始[玩家昵称] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		-- ugcprint("【OpenShop+TextBlock_55_Text】错误: PlayerController为空")
		-- ugcprint("【OpenShop+TextBlock_55_Text】=== [玩家昵称]完毕(失败) ===")
		return ""
	end
	local PlayerPawn = PlayerController:K2_GetPawn()
	if not PlayerPawn then
		-- ugcprint("【OpenShop+TextBlock_55_Text】错误: PlayerPawn为空")
		-- ugcprint("【OpenShop+TextBlock_55_Text】=== [玩家昵称]完毕(失败) ===")
		return ""
	end
	local PlayerName = UGCPawnAttrSystem.GetPlayerName(PlayerPawn) or ""
	-- ugcprint("【OpenShop+TextBlock_55_Text】PlayerName=" .. tostring(PlayerName))
	-- ugcprint("【OpenShop+TextBlock_55_Text】=== [玩家昵称]完毕 ===")
	return PlayerName
end
--- TextBlock_125文本绑定：显示玩家总魅力值（CharmValue）
---@param ReturnValue string 默认返回值
---@return string 战力值文本
function OpenShop:TextBlock_125_Text(ReturnValue)
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		return ""
	end
	local PlayerPawn = PlayerController:K2_GetPawn()
	if not PlayerPawn then
		return ""
	end
	local CPValue = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "CP") or 0  -- 玩家当前战力值，用于主界面展示
	local CPText = CurrencyFormatter.FormatGold(CPValue)  -- 按既有金币单位规则换算后的战力文本
	return CPText
end
--- TextBlock_79文本绑定：显示玩家金币（Gold）
---@param ReturnValue string 默认返回值
---@return string 金币文本
function OpenShop:TextBlock_79_Text(ReturnValue)
	-- ugcprint("【OpenShop+TextBlock_79_Text】=== 开始[获取玩家金币文本] ===")
	local PlayerController = UGCGameSystem.GetLocalPlayerController()
	if not PlayerController then
		-- ugcprint("【OpenShop+TextBlock_79_Text】数据层: PlayerController=nil")
		-- ugcprint("【OpenShop+TextBlock_79_Text】分支: 玩家控制器为空，返回空字符串")
		-- ugcprint("【OpenShop+TextBlock_79_Text】=== [获取玩家金币文本]完毕 ===")
		return "";
	end
	local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController)
	if not PlayerPawn then
		-- ugcprint("【OpenShop+TextBlock_79_Text】数据层: PlayerController=" .. tostring(PlayerController) .. ", PlayerPawn=nil")
		-- ugcprint("【OpenShop+TextBlock_79_Text】分支: 玩家Pawn为空，返回空字符串")
		-- ugcprint("【OpenShop+TextBlock_79_Text】=== [获取玩家金币文本]完毕 ===")
		return "";
	end
	local gold = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "Gold") or 0
	local goldText = CurrencyFormatter.FormatGold(gold)
	-- ugcprint("【OpenShop+TextBlock_79_Text】数据层: PlayerController=" .. tostring(PlayerController) .. ", PlayerPawn=" .. tostring(PlayerPawn) .. ", gold=" .. tostring(gold) .. ", goldText=" .. tostring(goldText))
	-- ugcprint("【OpenShop+TextBlock_79_Text】=== [获取玩家金币文本]完毕 ===")
	return goldText;
end
--- 打开天赋加点界面 TianFu
function OpenShop:Image_36_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	-- ugcprint("[OpenShop+Image_36_OnMouseButtonDownEvent] === 开始[打开天赋加点界面] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		-- ugcprint("[OpenShop+Image_36_OnMouseButtonDownEvent] 错误: PlayerController为空")
		-- ugcprint("[OpenShop+Image_36_OnMouseButtonDownEvent] === [打开天赋加点界面]完毕(错误) ===")
		return nil
	end
	local TianFuClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/TianFu/TianFu.TianFu_C'))
	if not TianFuClass then
		-- ugcprint("[OpenShop+Image_36_OnMouseButtonDownEvent] 错误: 无法加载TianFu类")
		-- ugcprint("[OpenShop+Image_36_OnMouseButtonDownEvent] === [打开天赋加点界面]完毕(错误) ===")
		return nil
	end
	local TianFuUI = UserWidget.NewWidgetObjectBP(PlayerController, TianFuClass)
	if not TianFuUI then
		-- ugcprint("[OpenShop+Image_36_OnMouseButtonDownEvent] 错误: 无法创建TianFu实例")
		-- ugcprint("[OpenShop+Image_36_OnMouseButtonDownEvent] === [打开天赋加点界面]完毕(错误) ===")
		return nil
	end
	TianFuUI:AddToViewport(1000)
	-- ugcprint("[OpenShop+Image_36_OnMouseButtonDownEvent] === [打开天赋加点界面]完毕 ===")
	return nil;
end
function OpenShop:TextBlock_0_Text(ReturnValue)
	local PlayerController = UGCGameSystem.GetLocalPlayerController()
	if not PlayerController then
		-- ugcprint("【OpenShop+TextBlock_79_Text】数据层: PlayerController=nil")
		-- ugcprint("【OpenShop+TextBlock_79_Text】分支: 玩家控制器为空，返回空字符串")
		-- ugcprint("【OpenShop+TextBlock_79_Text】=== [获取玩家金币文本]完毕 ===")
		return "";
	end
	local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController)
	if not PlayerPawn then
		-- ugcprint("【OpenShop+TextBlock_79_Text】数据层: PlayerController=" .. tostring(PlayerController) .. ", PlayerPawn=nil")
		-- ugcprint("【OpenShop+TextBlock_79_Text】分支: 玩家Pawn为空，返回空字符串")
		-- ugcprint("【OpenShop+TextBlock_79_Text】=== [获取玩家金币文本]完毕 ===")
		return "";
	end
	local BoostNum = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "BoostNum") or 0
	local BoostNumText = CurrencyFormatter.FormatGold(BoostNum)
	-- ugcprint("【OpenShop+TextBlock_79_Text】数据层: PlayerController=" .. tostring(PlayerController) .. ", PlayerPawn=" .. tostring(PlayerPawn) .. ", gold=" .. tostring(gold) .. ", goldText=" .. tostring(goldText))
	-- ugcprint("【OpenShop+TextBlock_79_Text】=== [获取玩家金币文本]完毕 ===")
	return "今日剩余助力次数："..BoostNumText;
end
function OpenShop:Image_69_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【OpenShop+Button_0_OnClicked】开始打开玩家属性详情界面")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self) -- 当前玩家控制器
	ugcprint("【OpenShop+Button_0_OnClicked】PlayerController=" .. tostring(PlayerController))
	if not PlayerController then
		ugcprint("【OpenShop+Button_0_OnClicked】错误：PlayerController为空，无法创建界面")
		ugcprint("【OpenShop+Button_0_OnClicked】结束：打开失败")
		return nil
	else
		ugcprint("【OpenShop+Button_0_OnClicked】PlayerController有效，继续加载界面类")
	end
	local UIClassPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/PlayerAttributeDetail/PlayerAttributeDetailUI.PlayerAttributeDetailUI_C') -- 玩家属性详情界面类路径
	ugcprint("【OpenShop+Button_0_OnClicked】UIClassPath=" .. tostring(UIClassPath))
	local UIClass = UE.LoadClass(UIClassPath) -- 玩家属性详情界面类
	ugcprint("【OpenShop+Button_0_OnClicked】UIClass=" .. tostring(UIClass))
	if not UIClass then
		ugcprint("【OpenShop+Button_0_OnClicked】错误：无法加载玩家属性详情界面类")
		ugcprint("【OpenShop+Button_0_OnClicked】结束：打开失败")
		return nil
	else
		ugcprint("【OpenShop+Button_0_OnClicked】界面类加载成功，继续创建实例")
	end
	local UI = UserWidget.NewWidgetObjectBP(PlayerController, UIClass) -- 玩家属性详情界面实例
	ugcprint("【OpenShop+Button_0_OnClicked】UI=" .. tostring(UI))
	if not UI then
		ugcprint("【OpenShop+Button_0_OnClicked】错误：无法创建玩家属性详情界面实例")
		ugcprint("【OpenShop+Button_0_OnClicked】结束：打开失败")
		return nil
	else
		ugcprint("【OpenShop+Button_0_OnClicked】界面实例创建成功，继续添加到视口")
	end
	local bAdded, AddError = pcall(function() -- 添加界面到视口并捕获引擎异常
		UI:AddToViewport(1000)
	end)
	ugcprint("【OpenShop+Button_0_OnClicked】AddToViewport结果=" .. tostring(bAdded) .. ", AddError=" .. tostring(AddError))
	if bAdded then
		ugcprint("【OpenShop+Button_0_OnClicked】结束：玩家属性详情界面打开成功")
	else
		ugcprint("【OpenShop+Button_0_OnClicked】错误：玩家属性详情界面添加到视口失败")
		ugcprint("【OpenShop+Button_0_OnClicked】结束：打开失败")
	end	
	return nil;
end
function OpenShop:HelpBtn_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【OpenShop+HelpBtn】点击帮助按钮")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【OpenShop+HelpBtn】错误: PlayerController为空")
		return nil
	end
	local fullPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/HelpUI/MainHelpUI.MainHelpUI_C')
	ugcprint("【OpenShop+HelpBtn】路径: " .. tostring(fullPath))
	local HelpUIClass = UE.LoadClass(fullPath)
	if not HelpUIClass then
		ugcprint("【OpenShop+HelpBtn】错误: 无法加载MainHelpUI类")
		return nil
	end
	local HelpUI = UserWidget.NewWidgetObjectBP(PlayerController, HelpUIClass)
	if not HelpUI then
		ugcprint("【OpenShop+HelpBtn】错误: 无法创建MainHelpUI实例")
		return nil
	end
	HelpUI:AddToViewport(1000)
	ugcprint("【OpenShop+HelpBtn】成功: MainHelpUI已添加到视口")
	return nil
end

--- 返回服务端同步的 DS 剩余时间文本。
---@param ReturnValue FText|nil 引擎传入的绑定返回值，占位参数。
---@return string 服务器剩余时间文本。
function OpenShop:TextBlock_177_Text(ReturnValue)
	local remainingSeconds = tonumber(self.ServerRemainingSeconds) -- 客户端收到的服务端剩余秒数。
	if not remainingSeconds then
		if not self._ServerRemainingTimeWaitLogged then
			ugcprint("【OpenShop+TextBlock_177_Text】入口: self=" .. tostring(self) .. ", ReturnValue=" .. tostring(ReturnValue) .. ", ServerRemainingSeconds=nil")
			ugcprint("【OpenShop+TextBlock_177_Text】分支: 等待服务端剩余时间同步")
			self._ServerRemainingTimeWaitLogged = true -- 等待状态只记录一次，避免绑定刷新刷屏。
		end
		return "服务器剩余时间：获取中";
	end

	remainingSeconds = math.max(math.floor(remainingSeconds), 0) -- 防止客户端显示负数倒计时。
	local remainingDays = math.floor(remainingSeconds / 86400) -- 剩余天数。
	local remainingHours = math.floor((remainingSeconds % 86400) / 3600) -- 剩余小时数。
	local remainingMinutes = math.floor((remainingSeconds % 3600) / 60) -- 剩余分钟数。
	local remainingSecondsOnly = remainingSeconds % 60 -- 剩余秒数。
	local remainingText = nil -- 最终显示文本。
	if remainingDays > 0 then
		remainingText = string.format("服务器剩余时间：%d天 %02d:%02d:%02d", remainingDays, remainingHours, remainingMinutes, remainingSecondsOnly)
	else
		remainingText = string.format("服务器剩余时间：%02d:%02d:%02d", remainingHours, remainingMinutes, remainingSecondsOnly)
	end

	if self._LastServerRemainingText ~= remainingText then
		ugcprint("【OpenShop+TextBlock_177_Text】关键数据: RemainingSeconds=" .. tostring(remainingSeconds) .. ", RemainingText=" .. remainingText)
		self._LastServerRemainingText = remainingText -- 仅在显示文本变化时记录日志。
	end
	return remainingText;
end

--- 获取当前玩家正在执行的宠物区域行为类型。
--- @return string|nil 当前行为类型，支持 Feed、Clean、Play；无行为时返回 nil
local function GetOpenShopCurrentAreaCareType(WidgetSelf)
	ugcprint("【OpenShop+GetOpenShopCurrentAreaCareType】=== 开始获取当前宠物区域行为 ===")
	local BindingSelf = WidgetSelf -- 当前绑定回调所属控件
	local PlayerController = nil -- 本地玩家控制器
	local CurrentAreaCareType = nil -- 当前区域行为类型
	local HasAuthority = "不可用" -- 当前控制器权限状态，仅用于日志追踪
	local bOk, ErrorMessage = pcall(function()
		PlayerController = UGCGameSystem.GetLocalPlayerController()
		if PlayerController then
			CurrentAreaCareType = PlayerController.CurrentAreaCareType
			if PlayerController.HasAuthority then
				HasAuthority = PlayerController:HasAuthority()
			else
				ugcprint("【OpenShop+GetOpenShopCurrentAreaCareType】分支: PlayerController.HasAuthority不可用，仅读取区域行为状态")
			end
		else
			ugcprint("【OpenShop+GetOpenShopCurrentAreaCareType】分支: 本地PlayerController不可用")
		end
	end)
	ugcprint("【OpenShop+GetOpenShopCurrentAreaCareType】数据: self=" .. tostring(BindingSelf) .. ", PlayerController=" .. tostring(PlayerController) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", CurrentAreaCareType=" .. tostring(CurrentAreaCareType) .. ", bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
	if not bOk then
		ugcprint("【OpenShop+GetOpenShopCurrentAreaCareType】错误: 获取当前区域行为失败, Error=" .. tostring(ErrorMessage))
		CurrentAreaCareType = nil
	else
		ugcprint("【OpenShop+GetOpenShopCurrentAreaCareType】分支: 当前区域行为读取完成")
	end
	ugcprint("【OpenShop+GetOpenShopCurrentAreaCareType】=== 获取当前宠物区域行为完毕 ===")
	return CurrentAreaCareType
end

--- 返回喂食中图片的可视性；非喂食状态隐藏。
--- @param ReturnValue any 编辑器绑定回调预留参数
--- @return ESlateVisibility 图片可视性
function OpenShop:Image_203_Visibility(ReturnValue)
	ugcprint("【OpenShop+Image_203_Visibility】=== 开始更新喂食中图片可视性 ===")
	local CurrentAreaCareType = GetOpenShopCurrentAreaCareType(self) -- 当前区域行为类型
	local Visibility = CurrentAreaCareType == "Feed" and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Hidden -- 喂食状态显示，否则隐藏
	ugcprint("【OpenShop+Image_203_Visibility】数据: self=" .. tostring(self) .. ", CurrentAreaCareType=" .. tostring(CurrentAreaCareType) .. ", Visibility=" .. tostring(Visibility))
	ugcprint("【OpenShop+Image_203_Visibility】=== 喂食中图片可视性更新完毕 ===")
	return Visibility;
end

--- 返回清洗中图片的可视性；非清洗状态隐藏。
--- @param ReturnValue any 编辑器绑定回调预留参数
--- @return ESlateVisibility 图片可视性
function OpenShop:Image_380_Visibility(ReturnValue)
	ugcprint("【OpenShop+Image_380_Visibility】=== 开始更新清洗中图片可视性 ===")
	local CurrentAreaCareType = GetOpenShopCurrentAreaCareType(self) -- 当前区域行为类型
	local Visibility = CurrentAreaCareType == "Clean" and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Hidden -- 清洗状态显示，否则隐藏
	ugcprint("【OpenShop+Image_380_Visibility】数据: self=" .. tostring(self) .. ", CurrentAreaCareType=" .. tostring(CurrentAreaCareType) .. ", Visibility=" .. tostring(Visibility))
	ugcprint("【OpenShop+Image_380_Visibility】=== 清洗中图片可视性更新完毕 ===")
	return Visibility;
end

--- 返回娱乐中图片的可视性；非娱乐状态隐藏。
--- @param ReturnValue any 编辑器绑定回调预留参数
--- @return ESlateVisibility 图片可视性
function OpenShop:Image_314_Visibility(ReturnValue)
	ugcprint("【OpenShop+Image_314_Visibility】=== 开始更新娱乐中图片可视性 ===")
	local CurrentAreaCareType = GetOpenShopCurrentAreaCareType(self) -- 当前区域行为类型
	local Visibility = CurrentAreaCareType == "Play" and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Hidden -- 娱乐状态显示，否则隐藏
	ugcprint("【OpenShop+Image_314_Visibility】数据: self=" .. tostring(self) .. ", CurrentAreaCareType=" .. tostring(CurrentAreaCareType) .. ", Visibility=" .. tostring(Visibility))
	ugcprint("【OpenShop+Image_314_Visibility】=== 娱乐中图片可视性更新完毕 ===")
	return Visibility;
end

--- 返回宠物当前行为文本的可视性；任一区域行为中显示，否则隐藏。
--- @param ReturnValue any 编辑器绑定回调预留参数
--- @return ESlateVisibility 文本可视性
function OpenShop:TextBlock_234_Visibility(ReturnValue)
	ugcprint("【OpenShop+TextBlock_234_Visibility】=== 开始更新宠物当前行为文本可视性 ===")
	local CurrentAreaCareType = GetOpenShopCurrentAreaCareType(self) -- 当前区域行为类型
	local bIsAreaCareActive = CurrentAreaCareType == "Feed" or CurrentAreaCareType == "Clean" or CurrentAreaCareType == "Play" -- 是否处于有效区域行为
	local Visibility = bIsAreaCareActive and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Hidden -- 有效行为显示，否则隐藏
	ugcprint("【OpenShop+TextBlock_234_Visibility】数据: self=" .. tostring(self) .. ", CurrentAreaCareType=" .. tostring(CurrentAreaCareType) .. ", bIsAreaCareActive=" .. tostring(bIsAreaCareActive) .. ", Visibility=" .. tostring(Visibility))
	ugcprint("【OpenShop+TextBlock_234_Visibility】=== 宠物当前行为文本可视性更新完毕 ===")
	return Visibility;
end

--- 返回宠物当前区域行为文本。
--- @param ReturnValue any 编辑器绑定回调预留参数
--- @return string 宠物当前行为文本
function OpenShop:TextBlock_234_Text(ReturnValue)
	ugcprint("【OpenShop+TextBlock_234_Text】=== 开始更新宠物当前行为文本 ===")
	local CurrentAreaCareType = GetOpenShopCurrentAreaCareType(self) -- 当前区域行为类型
	local BehaviorText = "" -- 当前行为显示文本
	if CurrentAreaCareType == "Feed" then
		BehaviorText = "宠物喂食中"
		ugcprint("【OpenShop+TextBlock_234_Text】分支: 当前为喂食行为")
	elseif CurrentAreaCareType == "Clean" then
		BehaviorText = "宠物清洗中"
		ugcprint("【OpenShop+TextBlock_234_Text】分支: 当前为清洗行为")
	elseif CurrentAreaCareType == "Play" then
		local PlayerController = UGCGameSystem.GetLocalPlayerController() -- 当前本地玩家控制器。
		local PlayerPawn = PlayerController and UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController) or nil -- 当前本地玩家Pawn。
		local PetActor = PlayerController and (PlayerController._AreaCarePetActor or PlayerController._currentPetActor) or nil -- 当前娱乐区域宠物Actor。
		local currentMood = PetActor and tonumber(UGCAttributeSystem.GetGameAttributeValue(PetActor, "Mood")) or nil -- 宠物当前心情值。
		local moodMaxAdd = PlayerPawn and tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "PetMoodMaxAdd")) or nil -- 玩家提供的心情上限值。
		local moodMax = moodMaxAdd and moodMaxAdd > 0 and moodMaxAdd or 100 -- 当前宠物心情上限。
		if currentMood and currentMood >= moodMax then
			BehaviorText = "宠物心情已回满"
			ugcprint("【OpenShop+TextBlock_234_Text】分支: 娱乐区宠物心情已回满, Mood=" .. tostring(currentMood) .. ", MoodMax=" .. tostring(moodMax))
		else
			BehaviorText = "宠物娱乐中"
			ugcprint("【OpenShop+TextBlock_234_Text】分支: 当前为娱乐行为且心情未满, Mood=" .. tostring(currentMood) .. ", MoodMax=" .. tostring(moodMax))
		end
	else
		ugcprint("【OpenShop+TextBlock_234_Text】分支: 当前无有效区域行为，返回空文本")
	end
	ugcprint("【OpenShop+TextBlock_234_Text】数据: self=" .. tostring(self) .. ", CurrentAreaCareType=" .. tostring(CurrentAreaCareType) .. ", BehaviorText=" .. BehaviorText)
	ugcprint("【OpenShop+TextBlock_234_Text】=== 宠物当前行为文本更新完毕 ===")
	return BehaviorText;
end
-- [Editor Generated Lua] function define End;
return OpenShop
