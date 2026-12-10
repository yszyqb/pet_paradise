---@class MailListItem_UIBP_C:UUserWidget
---@field CanvasPanel_Surplus UCanvasPanel
---@field CanvasPanel_System_Left UCanvasPanel
---@field CanvasPanel_System_Right UCanvasPanel
---@field HorizontalBox_List UHorizontalBox
---@field Image_3 UImage
---@field Image_4 UImage
---@field Image_5 UImage
---@field Image_24 UImage
---@field Image_50 UImage
---@field Image_Mask02 UImage
---@field MailClose UImage
---@field MailOpen UImage
---@field NewButton_click UNewButton
---@field ReuseList2_EscapeList ReuseList2_C
---@field Root UCanvasPanel
---@field SetTop UImage
---@field SizeBox_2 USizeBox
---@field Text_SetTop UTextBlock
---@field TextBlock_SurplusNum UTextBlock
---@field TextBlockAttNum UTextBlock
---@field TextBlockLeftTime UTextBlock
---@field TextBlockTime UTextBlock
---@field TextBlockTitle UTextBlock
---@field WidgetSwitcher_MailListItem UWidgetSwitcher
--Edit Below--
local MailListItem_UIBP = {
	bInitDoOnce = false,
	
	-- 数据变量
	Inviter_UID = "",      -- 邀请者UID
	Apply_UID = "",        -- 申请者UID
	Mail_Id = "",          -- 邮件ID
	Is_Clan_Invitation = false, -- 是否是公会邀请
	_pendingHaveRead = nil,     -- 待应用的已读状态（Construct 前被调用时暂存）
	
	-- 定时器句柄
	InviteTimerHandle = nil,
	
	-- 自定义事件委托 (供外部绑定)
	OnClickedApply = nil,      -- 点击申请按钮事件
	OnClickedInvite = nil,     -- 点击邀请按钮事件
	OnSetRemarkName = nil,     -- 设置备注名事件
	OnClickItem = nil,         -- 点击Item事件
	OnClicked_0 = nil,         -- 点击事件 (外部绑定)
	OnInviteTimeOver = nil,    -- 邀请超时事件
}

--============================================================
-- 生命周期
--============================================================

function MailListItem_UIBP:Construct()
	ugcprint("[0622AAA] MailListItem_UIBP:Construct called! self=" .. tostring(self))
	-- 标记：用于异步回调中判断是否已销毁
	self._bDestroying = false

	if self.NewButton_click then
	   self.NewButton_click.IsFocusable = false
	end
	
	-- 【修复委托增长】按钮委托改在 Construct 里绑一次，不在 InitUI 里反复 Add
	-- 原因：RemoveAll() 对 C++ 层委托无效，导致每次 InitUI 的 Add() 都在 C++ 层累积新委托对象
	if not self._button_delegates_bound then
		if self.Button_Apply then
			self.Button_Apply.OnClicked:RemoveAll()
			self.Button_Apply.OnClicked:Add(self.OnButtonApplyClicked, self)
		end
		if self.Button_Invite then
			self.Button_Invite.OnClicked:RemoveAll()
			self.Button_Invite.OnClicked:Add(self.OnButtonInviteClicked, self)
		end
		if self.Button_marks then
			self.Button_marks.OnClicked:RemoveAll()
			self.Button_marks.OnClicked:Add(self.OnButtonMarksClicked, self)
		end
		if self.NewButton_click then
			self.NewButton_click.OnClicked:RemoveAll()
			self.NewButton_click.OnClicked:Add(self.OnNewButtonClickClicked, self)
		end
		self._button_delegates_bound = true
		ugcprint(string.format("[0622AAA] MailListItem_UIBP:Construct bound all button delegates, self=%s", tostring(self)))
	end
	
	-- 控件初始化完成后，补刷已读状态
	if self._pendingHaveRead ~= nil then
		self:UpdateRead(self._pendingHaveRead)
		self._pendingHaveRead = nil
	end
	
	-- 隐藏置顶相关控件（不使用置顶功能）
	if self.SetTop then
		self.SetTop:SetVisibility(ESlateVisibility.Collapsed)
	end
	if self.Text_SetTop then
		self.Text_SetTop:SetVisibility(ESlateVisibility.Collapsed)
	end
	if self.Image_2 then
		self.Image_2:SetVisibility(ESlateVisibility.Collapsed)
	end
	if self.TextBlock_1 then
		self.TextBlock_1:SetVisibility(ESlateVisibility.Collapsed)
	end
end

function MailListItem_UIBP:InitUI()
	-- 【修复委托增长】按钮委托已改在 Construct() 里绑一次，这里不再绑定
	-- 原因：RemoveAll() 对 C++ 层委托无效，每次 InitUI 的 Add() 都在 C++ 层累积新委托对象
	ugcprint(string.format("[0622AAA] MailListItem_UIBP:InitUI skip delegate binding (already done in Construct), self=%s", tostring(self)))
end

function MailListItem_UIBP:Destruct()
	ugcprint(string.format("[0622AAA] MailListItem_UIBP:Destruct called! self=%s", tostring(self)))
	-- 清理定时器
	if self.InviteTimerHandle then
		Timer.RemoveTimer(self.InviteTimerHandle)
		self.InviteTimerHandle = nil
	end
	
	-- 解绑按钮事件（用 RemoveAll() 确保清理干净，Remove(handler, self) 无法可靠匹配）
	if self.Button_Apply then
		self.Button_Apply.OnClicked:RemoveAll()
		ugcprint(string.format("[0622AAA] MailListItem_UIBP:Destruct Button_Apply.OnClicked RemoveAll()"))
	end
	if self.Button_Invite then
		self.Button_Invite.OnClicked:RemoveAll()
		ugcprint(string.format("[0622AAA] MailListItem_UIBP:Destruct Button_Invite.OnClicked RemoveAll()"))
	end
	if self.Button_marks then
		self.Button_marks.OnClicked:RemoveAll()
		ugcprint(string.format("[0622AAA] MailListItem_UIBP:Destruct Button_marks.OnClicked RemoveAll()"))
	end
	if self.NewButton_click then
		self.NewButton_click.OnClicked:RemoveAll()
		ugcprint(string.format("[0622AAA] MailListItem_UIBP:Destruct NewButton_click.OnClicked RemoveAll()"))
	end
	
	-- 【修复】清理 ReuseList2_EscapeList 及其子项，防止 Visual 泄漏
	if self.ReuseList2_EscapeList then
		-- 清理 OnUpdateItem 委托
		if self.ReuseList2_EscapeList.OnUpdateItem then
			self.ReuseList2_EscapeList.OnUpdateItem:RemoveAll()
			ugcprint(string.format("[0622AAA] MailListItem_UIBP:Destruct ReuseList2_EscapeList.OnUpdateItem RemoveAll()"))
		end
		-- 销毁所有子项（通过 Reload(0) 触发 Destruct）
		if self.ReuseList2_EscapeList.Reload then
			self.ReuseList2_EscapeList:Reload(0)
			ugcprint(string.format("[0622AAA] MailListItem_UIBP:Destruct ReuseList2_EscapeList:Reload(0) called"))
		end
		self.ReuseList2_EscapeList = nil
	end
	
	-- 清理自定义委托 (解除绑定)
	self.OnClickedApply = nil
	self.OnClickedInvite = nil
	self.OnSetRemarkName = nil
	self.OnClickItem = nil
	self.OnClicked_0 = nil
	self.OnInviteTimeOver = nil
	ugcprint(string.format("[0622AAA] MailListItem_UIBP:Destruct done, self=%s", tostring(self)))
end

--============================================================
-- 按钮点击事件
--============================================================

--- Button_Apply 点击事件
function MailListItem_UIBP:OnButtonApplyClicked()
	-- 调用 OnClickedApply 事件 (目标 self, Uid = Inviter_UID)
	if self.OnClickedApply then
		self.OnClickedApply(self.Inviter_UID)
	end
	
	-- 播放点击音效
	self:PlaySoundClickButton()
    -- 调用 ShowClock
	self:ShowClock()
    	
	if self.InviteTimerHandle then
		Timer.RemoveTimer(self.InviteTimerHandle)
	end
	self.InviteTimerHandle = Timer.InsertTimer(10.0, function()
		self:HideClock()
	end, false)
end

--- Button_Invite 点击事件
function MailListItem_UIBP:OnButtonInviteClicked()
	-- 调用 OnClickedInvite 事件 (目标 self, Uid = Inviter_UID)
	if self.OnClickedInvite then
		self.OnClickedInvite(self.Inviter_UID)
	end
	
	-- 播放点击音效
	self:PlaySoundClickButton()
	
	-- 调用 ShowClock
	self:ShowClock()
    	
	if self.InviteTimerHandle then
		Timer.RemoveTimer(self.InviteTimerHandle)
	end
	self.InviteTimerHandle = Timer.InsertTimer(10.0, function()
		self:HideClock()
	end, false)
end

--- Button_marks 点击事件
function MailListItem_UIBP:OnButtonMarksClicked()
	-- 调用 OnSetRemarkName 事件 (目标 self, Uid = Apply_UID)
	if self.OnSetRemarkName then
		self.OnSetRemarkName(self.Apply_UID)
	end
	
	-- 播放点击音效
	self:PlaySoundClickButton()
end

--- NewButton_click 点击事件
function MailListItem_UIBP:OnNewButtonClickClicked()
	ugcprint(string.format("[MailListItem_UIBP] OnNewButtonClickClicked called, Mail_Id=%s", tostring(self.Mail_Id)))

	-- 调用 OnClicked_0 事件 (目标 self, MailId, Item)
	if self.OnClicked_0 then
		ugcprint("[MailListItem_UIBP] Calling OnClicked_0 callback...")
		self.OnClicked_0(self.Mail_Id, self)
	else
		ugcprint("[MailListItem_UIBP] WARNING: OnClicked_0 is nil, no callback bound!")
	end

end

--============================================================
-- 自定义事件
--============================================================

--- 显示时钟 (ShowClock 事件)
function MailListItem_UIBP:ShowClock()
	-- 1. 设置 WidgetSwitcher_IfInvitePlayer Index = 1
	if self.WidgetSwitcher_IfInvitePlayer then
		self.WidgetSwitcher_IfInvitePlayer:SetActiveWidgetIndex(1)
	end
	
	-- 2. 设置 WidgetSwitcher_IfApplyJoin Index = 1
	if self.WidgetSwitcher_IfApplyJoin then
		self.WidgetSwitcher_IfApplyJoin:SetActiveWidgetIndex(1)
	end

end

--- 隐藏时钟 (HideClock 事件)
function MailListItem_UIBP:HideClock()
	-- 1. 设置 WidgetSwitcher_IfInvitePlayer Index = 0
	if self.WidgetSwitcher_IfInvitePlayer then
		self.WidgetSwitcher_IfInvitePlayer:SetActiveWidgetIndex(0)
	end
	
	-- 2. 设置 WidgetSwitcher_IfApplyJoin Index = 0
	if self.WidgetSwitcher_IfApplyJoin then
		self.WidgetSwitcher_IfApplyJoin:SetActiveWidgetIndex(0)
	end
	
	-- 3. 调用 OnInviteTimerOver 事件 (目标 self, Uid = Inviter_UID)
	if self.OnInviteTimeOver then
		self.OnInviteTimeOver(self.Inviter_UID)
	end
	
	-- 清理定时器句柄
	self.InviteTimerHandle = nil
end

--============================================================
-- 功能函数
--============================================================

--- 更新已读状态 (Update Read 函数)
---@param HaveRead boolean 是否已读
	function MailListItem_UIBP:UpdateRead(HaveRead)
	if not self.MailOpen or not self.MailClose then
		self._pendingHaveRead = HaveRead
		return
	end

	-- 定义颜色（使用 pcall 安全包装，因为 FSlateColor 在 UGC 环境可能不存在）
	local readColor, unreadColor
	local ok, err = pcall(function()
		-- 已读颜色 (浅色/灰色)
		readColor = UE.FSlateColor()
		readColor.SpecifiedColor = UE.FLinearColor(0.017642, 0.021219, 0.033105, 1.0)
		
		-- 未读颜色 (深色/白色)
		unreadColor = UE.FSlateColor()
		unreadColor.SpecifiedColor = UE.FLinearColor(0.017642, 0.021219, 0.033105, 1.0)
	end)
	
	-- 如果 FSlateColor 不可用，跳过颜色设置，只处理 WidgetSwitcher
	local canSetColor = ok and readColor and unreadColor
	
	if HaveRead then
		-- 已读状态
		-- 1. 设置 WidgetSwitcher_MailListItem Index = 0
		if self.WidgetSwitcher_MailListItem then
			self.WidgetSwitcher_MailListItem:SetActiveWidgetIndex(0)
		end
		
		-- 2. 已读图标：MailOpen 显示，MailClose 隐藏
		if self.MailOpen then
			self.MailOpen:SetVisibility(ESlateVisibility.HitTestInvisible)
		end
		if self.MailClose then
			self.MailClose:SetVisibility(ESlateVisibility.Collapsed)
		end
		
		-- 2. 设置多个 TextBlock 的颜色为已读颜色 (浅色)
		-- 只有在颜色可用时才设置
		if canSetColor then
			if self.TextBlock_Title then
				self.TextBlock_Title:SetColorAndOpacity(readColor)
			end
			if self.TextBlockPlayerName then
				self.TextBlockPlayerName:SetColorAndOpacity(readColor)
			end
			if self.TextBlockAttNum then
				self.TextBlockAttNum:SetColorAndOpacity(readColor)
			end
			if self.TextBlockTime then
				self.TextBlockTime:SetColorAndOpacity(readColor)
			end
			if self.TextBlock_3 then
				self.TextBlock_3:SetColorAndOpacity(readColor)
			end
			if self.TextBlockLeftTime then
				self.TextBlockLeftTime:SetColorAndOpacity(readColor)
			end
		end
	else
		-- 未读状态
		-- 分支判断: Is_Clan_Invitation
		if self.Is_Clan_Invitation then
			if self.WidgetSwitcher_MailListItem then
				self.WidgetSwitcher_MailListItem:SetActiveWidgetIndex(2)
			end
		else
			if self.WidgetSwitcher_MailListItem then
				self.WidgetSwitcher_MailListItem:SetActiveWidgetIndex(1)
			end
		end
		
		-- 未读图标：MailClose 显示，MailOpen 隐藏
		if self.MailClose then
			self.MailClose:SetVisibility(ESlateVisibility.HitTestInvisible)
		end
		if self.MailOpen then
			self.MailOpen:SetVisibility(ESlateVisibility.Collapsed)
		end
		
		-- 设置多个 TextBlock 的颜色为未读颜色
		-- 只有在颜色可用时才设置
		if canSetColor then
			if self.TextBlock_Title then
				self.TextBlock_Title:SetColorAndOpacity(unreadColor)
			end
			if self.TextBlockPlayerName then
				self.TextBlockPlayerName:SetColorAndOpacity(unreadColor)
			end
			if self.TextBlockAttNum then
				self.TextBlockAttNum:SetColorAndOpacity(unreadColor)
			end
			if self.TextBlockTime then
				self.TextBlockTime:SetColorAndOpacity(unreadColor)
			end
			if self.TextBlock_3 then
				self.TextBlock_3:SetColorAndOpacity(unreadColor)
			end
			if self.TextBlockLeftTime then
				self.TextBlockLeftTime:SetColorAndOpacity(unreadColor)
			end
		end
	end
end

--- 更新邀请信息 (Update Invite 函数)
---@param Time number 邀请剩余时间
function MailListItem_UIBP:UpdateInvite(Time)
	-- 分支判断: Time > 0
	local timeValue = tonumber(Time) or 0
	
	if timeValue > 0 then
		-- 真分支: 有剩余时间
		-- 1. 设置 WidgetSwitcher_IfInvitePlayer Index = 1
		if self.WidgetSwitcher_IfInvitePlayer then
			self.WidgetSwitcher_IfInvitePlayer:SetActiveWidgetIndex(1)
		end
		
		-- 2. 设置定时器，Time秒后调用 HideClock
		if self.InviteTimerHandle then
			Timer.RemoveTimer(self.InviteTimerHandle)
		end
		self.InviteTimerHandle = Timer.InsertTimer(timeValue, function()
			self:HideClock()
		end, false)
	else
		-- 假分支: 无剩余时间
		-- 设置 WidgetSwitcher_IfInvitePlayer Index = 0
		if self.WidgetSwitcher_IfInvitePlayer then
			self.WidgetSwitcher_IfInvitePlayer:SetActiveWidgetIndex(0)
		end
	end
end

--============================================================
-- 辅助函数
--============================================================

--- 播放点击按钮音效
function MailListItem_UIBP:PlaySoundClickButton()
	-- TODO: 播放点击音效
	-- Play Sound Click Button
end

--- 设置邮件ID
---@param MailId string 邮件ID
function MailListItem_UIBP:SetMailId(MailId)
	self.Mail_Id = MailId or ""
end

--- 设置是否是公会邀请
---@param bIsClanInvitation boolean 是否是公会邀请
function MailListItem_UIBP:SetIsClanInvitation(bIsClanInvitation)
	self.Is_Clan_Invitation = bIsClanInvitation or false
end

return MailListItem_UIBP