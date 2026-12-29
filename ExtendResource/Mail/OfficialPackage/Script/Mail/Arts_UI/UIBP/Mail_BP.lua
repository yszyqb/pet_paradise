---@class Mail_BP_C:UUserWidget
---@field Mail_UIBP UGC_MailMainUI_UIBP_C
--Edit Below--

-- ============================================================
-- UGC 环境兼容：定义 ESlateVisibility 枚举
-- ============================================================
local ESlateVisibility = UE.ESlateVisibility or {
	Visible = 0,
	Collapsed = 1,
	Hidden = 2,
	HitTestInvisible = 3,
	SelfHitTestInvisible = 4,
}

-- 安全播放动画辅助函数（UGC 环境中动画 API 不可用）
local function SafePlayAnimation(widget, animation, startTime, loopCount, playMode, playbackSpeed)
	if not widget or not animation then
		return false
	end
	
	-- 检查 PlayAnimation 方法是否存在
	if not widget.PlayAnimation then
		return false
	end
	
	-- 检查 EUMGSequencePlayMode 是否存在
	if not UE.EUMGSequencePlayMode then
		return false
	end
	
	-- 使用 pcall 安全调用
	local success, err = pcall(function()
		widget:PlayAnimation(animation, startTime or 0.0, loopCount or 1, playMode or UE.EUMGSequencePlayMode.Forward, playbackSpeed or 1.0)
	end)
	
	if not success then
		ugcprint("[Mail_BP] PlayAnimation failed: " .. tostring(err))
	end
	
	return success
end

-- 截断字符串（支持中英文混合，中文按2字符计算）
-- @param str string 原始字符串
-- @param maxLen number 最大字符数（中文算1个字符）
-- @return string 截断后的字符串
local function TruncateText(str, maxLen)
	if not str or str == "" then
		return str or ""
	end
	local result = {}
	local count = 0
	local i = 1
	local bytes = { string.byte(str, 1, #str) }
	while i <= #bytes do
		local byte = bytes[i]
		local charLen = 1
		if byte >= 0xF0 then
			charLen = 4
		elseif byte >= 0xE0 then
			charLen = 3
		elseif byte >= 0xC0 then
			charLen = 2
		end
		if count >= maxLen then
			return table.concat(result)
		end
		for j = i, i + charLen - 1 do
			result[#result + 1] = string.char(bytes[j])
		end
		count = count + 1
		i = i + charLen
	end
	return table.concat(result)
end

local Mail_BP = {
	bInitDoOnce = false,
	

	-- 动画播放记录 (21/09/06新增: 每个item第一次刷新时会播放动画)
	HavePlayedAni = {},            -- 记录已播放过动画的Item (用于避免重复播放)
	
	-- UGCMailboxComponent 组件引用（邮件业务层交互）
	MailboxComponent = nil,
}

--============================================================
-- 生命周期
--============================================================




function Mail_BP:Construct()
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Enter("Mail_BP", self) end)
	-- 记录实例ID，用于追踪 Construct 调用次数
	self._instance_id = tostring(self) .. "_" .. tostring(os.clock())
	ugcprint("[0612Memory] Mail_BP Construct called! Address: " .. tostring(self) .. ", InstanceID: " .. self._instance_id)
	ugcprint("[Mail_BP] ===============================================")
	ugcprint("[Mail_BP] Construct started...")
	ugcprint("[Mail_BP] ===============================================")

	-- ============================================================
	-- 调试日志：检查关键控件是否存在
	-- ============================================================
	ugcprint("[Mail_BP] Mail_UIBP = " .. tostring(self.Mail_UIBP))
	ugcprint("[Mail_BP]   MailList = " .. tostring(self.Mail_UIBP and self.Mail_UIBP.MailList))
	ugcprint("[Mail_BP]   CloseButton = " .. tostring(self.Mail_UIBP and self.Mail_UIBP.CloseButton))
	ugcprint("[Mail_BP]   Button_Sys = " .. tostring(self.Mail_UIBP and self.Mail_UIBP.Button_Sys))
	
	-- ============================================================
	-- 初始化 UI 层状态变量
	-- ============================================================
	self.Mail_Filter_Type = "sys"              -- 邮件筛选类型: sys（已删除 friend/notice/gift/gift_share/safe）
	self.Mail_Select_ID = nil                  -- 当前选中的邮件ID
	
	
	self:InitUI()
	
	-- 获取并绑定 UGCMailboxComponent 组件
	self:BindMailboxComponent()
	
	-- 【修复委托增长】主界面按钮委托只绑一次，用 _main_buttons_bound 标记
	-- 原因：RemoveAll() 对 C++ 层委托无效，每次 Add() 都在 C++ 层累积新委托对象
	if not self._main_buttons_bound then
		-- 绑定关闭按钮事件
		if self.Mail_UIBP and self.Mail_UIBP.CloseButton then
			self.Mail_UIBP.CloseButton.OnClicked:RemoveAll()
			local bound = self.Mail_UIBP.CloseButton.OnClicked:Add(self.OnClickClose, self)
			ugcprint(string.format("[0622AAA] Mail_BP Construct CloseButton.OnClicked bound=%s, self=%s", tostring(bound), tostring(self)))
		end
		
		-- 绑定各功能按钮事件
		if self.Mail_UIBP then
		-- Button Sys - 系统消息按钮
		if self.Mail_UIBP.Button_Sys then
				self.Mail_UIBP.Button_Sys.OnClicked:RemoveAll()
				local bound = self.Mail_UIBP.Button_Sys.OnClicked:Add(self.OnClickButtonSys, self)
				ugcprint(string.format("[0622AAA] Mail_BP Construct Button_Sys.OnClicked bound=%s", tostring(bound)))
			end

		-- Delete All Button - 全部删除按钮
		if self.Mail_UIBP.DeleteAllButton then
				self.Mail_UIBP.DeleteAllButton.OnClicked:RemoveAll()
				local bound = self.Mail_UIBP.DeleteAllButton.OnClicked:Add(self.OnClickButtonDeleteAll, self)
				ugcprint(string.format("[0622AAA] Mail_BP Construct DeleteAllButton.OnClicked bound=%s", tostring(bound)))
			end
			
		-- Receive All Button - 全部领取按钮
		if self.Mail_UIBP.ReceiveAllButton then
				self.Mail_UIBP.ReceiveAllButton.OnClicked:RemoveAll()
				local bound = self.Mail_UIBP.ReceiveAllButton.OnClicked:Add(self.OnClickButtonReceiveAll, self)
				ugcprint(string.format("[0622AAA] Mail_BP Construct ReceiveAllButton.OnClicked bound=%s", tostring(bound)))
			end
			
		-- Read All Button - 一键已读按钮
		if self.Mail_UIBP.ReadAllButton then
				self.Mail_UIBP.ReadAllButton.OnClicked:RemoveAll()
				local bound = self.Mail_UIBP.ReadAllButton.OnClicked:Add(self.OnClickButtonOneKey, self)
				ugcprint(string.format("[0622AAA] Mail_BP Construct ReadAllButton.OnClicked bound=%s", tostring(bound)))
			else
				ugcprint(string.format("[0622AAA] Mail_BP Construct WARNING: ReadAllButton is nil"))
			end
		end  -- 关闭 if self.Mail_UIBP then (145行)
		
		-- 绑定邮件详情相关按钮事件（也在 _main_buttons_bound 保护块内）
		if self.Mail_UIBP and self.Mail_UIBP.MailItemDetail_UIBP then
		local detailPanel = self.Mail_UIBP.MailItemDetail_UIBP
		
		-- Button Close (邮件详情关闭按钮，区别于主界面关闭按钮)
		if detailPanel.Button_Close then
				detailPanel.Button_Close.OnClicked:RemoveAll()
				local bound = detailPanel.Button_Close.OnClicked:Add(self.OnCloseMailDetail, self)
				ugcprint(string.format("[0622AAA] Mail_BP Construct detailPanel.Button_Close bound=%s", tostring(bound)))
			end
			
		-- Button Recv - 领取附件按钮
		if detailPanel.Button_Recv then
				detailPanel.Button_Recv.OnClicked:RemoveAll()
				local bound = detailPanel.Button_Recv.OnClicked:Add(self.OnRecvAtt, self)
				ugcprint(string.format("[0622AAA] Mail_BP Construct detailPanel.Button_Recv bound=%s", tostring(bound)))
			end
	
		-- Button Delete - 删除邮件按钮
		if detailPanel.Button_Delete then
			detailPanel.Button_Delete.OnClicked:RemoveAll()
			local bound = detailPanel.Button_Delete.OnClicked:Add(self.OnDelMail, self)
			ugcprint(string.format("[0622AAA] Mail_BP Construct detailPanel.Button_Delete bound=%s", tostring(bound)))
		end
		
		-- Button View - 查看按钮
		if detailPanel.Button_View then
			detailPanel.Button_View.OnClicked:RemoveAll()
			local bound = detailPanel.Button_View.OnClicked:Add(self.OnViewClick, self)
			ugcprint(string.format("[0622AAA] Mail_BP Construct detailPanel.Button_View bound=%s", tostring(bound)))
		end
		
		-- Button Go - 跳转按钮 (共用 OnViewClick 事件)
		if detailPanel.Button_Go then
			detailPanel.Button_Go.OnClicked:RemoveAll()
			local bound = detailPanel.Button_Go.OnClicked:Add(self.OnViewClick, self)
			ugcprint(string.format("[0622AAA] Mail_BP Construct detailPanel.Button_Go bound=%s", tostring(bound)))
		end
		
		-- Button Bug - Bug反馈按钮
		if detailPanel.Button_Bug then
			detailPanel.Button_Bug.OnClicked:RemoveAll()
			local bound = detailPanel.Button_Bug.OnClicked:Add(self.OnBugBtnClicked, self)
			ugcprint(string.format("[0622AAA] Mail_BP Construct detailPanel.Button_Bug bound=%s", tostring(bound)))
		end
		end
		
		self._main_buttons_bound = true
		end  -- 关闭 if not self._main_buttons_bound then (136行)
	
	-- 更新本地化文本
	self:UpdateLocalText()
	
	-- 绑定邮件列表事件
	self:BindMailListEvents()
	
end

function Mail_BP:Destruct()
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("Mail_BP") end)
	ugcprint(string.format("[0622AAA] Mail_BP:Destruct called! self=%s", tostring(self)))
	-- 解绑 UGCMailboxComponent 组件委托
	self:UnbindMailboxComponent()
	
	-- 解绑按钮事件（Destruct 中用 RemoveAll 彻底清理）
	if self.Mail_UIBP then
	-- 关闭按钮
	if self.Mail_UIBP.CloseButton then
			self.Mail_UIBP.CloseButton.OnClicked:RemoveAll()
			ugcprint(string.format("[0622AAA] Mail_BP:Destruct CloseButton.OnClicked removed"))
		end

	-- 各功能按钮
	if self.Mail_UIBP.Button_Sys then
			self.Mail_UIBP.Button_Sys.OnClicked:RemoveAll()
			ugcprint(string.format("[0622AAA] Mail_BP:Destruct Button_Sys.OnClicked removed"))
		end
	if self.Mail_UIBP.DeleteAllButton then
			self.Mail_UIBP.DeleteAllButton.OnClicked:RemoveAll()
			ugcprint(string.format("[0622AAA] Mail_BP:Destruct DeleteAllButton.OnClicked removed"))
		end
	if self.Mail_UIBP.ReceiveAllButton then
			self.Mail_UIBP.ReceiveAllButton.OnClicked:RemoveAll()
			ugcprint(string.format("[0622AAA] Mail_BP:Destruct ReceiveAllButton.OnClicked removed"))
		end
	if self.Mail_UIBP.ReadAllButton then
			self.Mail_UIBP.ReadAllButton.OnClicked:RemoveAll()
			ugcprint(string.format("[0622AAA] Mail_BP:Destruct ReadAllButton.OnClicked removed"))
		end
		
	-- 邮件详情相关按钮
	if self.Mail_UIBP.MailItemDetail_UIBP then
			local detailPanel = self.Mail_UIBP.MailItemDetail_UIBP
			if detailPanel.Button_Close then
				detailPanel.Button_Close.OnClicked:RemoveAll()
				ugcprint(string.format("[0622AAA] Mail_BP:Destruct detailPanel.Button_Close removed"))
			end
			if detailPanel.Button_Recv then
				detailPanel.Button_Recv.OnClicked:RemoveAll()
				ugcprint(string.format("[0622AAA] Mail_BP:Destruct detailPanel.Button_Recv removed"))
			end
			if detailPanel.Button_Delete then
				detailPanel.Button_Delete.OnClicked:RemoveAll()
				ugcprint(string.format("[0622AAA] Mail_BP:Destruct detailPanel.Button_Delete removed"))
			end
			if detailPanel.Button_View then
				detailPanel.Button_View.OnClicked:RemoveAll()
				ugcprint(string.format("[0622AAA] Mail_BP:Destruct detailPanel.Button_View removed"))
			end
			if detailPanel.Button_Go then
				detailPanel.Button_Go.OnClicked:RemoveAll()
				ugcprint(string.format("[0622AAA] Mail_BP:Destruct detailPanel.Button_Go removed"))
			end
			if detailPanel.Button_Bug then
				detailPanel.Button_Bug.OnClicked:RemoveAll()
				ugcprint(string.format("[0622AAA] Mail_BP:Destruct detailPanel.Button_Bug removed"))
			end
		end
	end
	
	-- 解绑邮件列表事件
	self:UnbindMailListEvents()

	-- 清空动画播放记录，防止 Lua 层内存泄漏
	self.HavePlayedAni = nil
	-- 清空组件引用，打断循环引用
	self.MailBoxComponent = nil
	
	-- 清空 Mail_UIBP 引用，防止子控件树无法被 GC
	if self.Mail_UIBP then
		self.Mail_UIBP = nil
	end
	
	-- 清空弹窗引用，销毁弹窗（主widget销毁时）
	if self._itemGetPopup then
		if UE.IsValid(self._itemGetPopup) then
			self._itemGetPopup:RemoveFromParent()
			ugcprint(string.format("[0622AAA] Mail_BP:Destruct _itemGetPopup destroyed, self=%s", tostring(self)))
		end
		self._itemGetPopup = nil
	end
end

--- 重新绑定按钮委托（供 OpenMailUI 调用）
--- 注意：C++ 组件委托（OnMailListUpdateDelegate 等）在 Construct 时绑一次就够了，
--- 因为 CloseMailUI 用 Collapsed 复用 Widget，Widget 未销毁，C++ 委托绑定仍然有效。
--- 这里只重新绑定按钮委托（UE 层 OnClicked，RemoveAll 有效）和列表事件（OnUpdateItem 用 RemoveAll 清理后重绑）
function Mail_BP:RebindAllDelegates()
    -- 【修复委托增长】按钮委托在 Construct() 里已绑好，且 Mail_BP 用 Collapsed 复用，无需重绑
    -- RemoveAll() 对 C++ 层委托无效，每次 RebindAllDelegates 调用都会累积新委托对象
    -- 直接跳过，不做任何绑定操作
    ugcprint(string.format("[0622AAA] Mail_BP:RebindAllDelegates skipped (buttons already bound in Construct), self=%s", tostring(self)))
end

--- 清理所有按钮委托（供 CloseMailUI 调用）
--- 注意：不清理 C++ 组件委托（OnMailListUpdateDelegate 等），因为 CloseMailUI 用 Collapsed 复用 Widget，
---       Widget 未销毁，C++ 委托绑定仍然有效。清理后无法重新绑定（BindMailboxComponent 不在 RebindAllDelegates 中调用）。
function Mail_BP:CleanupAllDelegates()
    ugcprint(string.format("[0622AAA] Mail_BP:CleanupAllDelegates called! self=%s", tostring(self)))
    -- 【修复根因】不清理 C++ 层委托（OnUpdateItem 等），因为：
    -- 1. RemoveAll() 对 C++ 委托无效，调用了也白调
    -- 2. Widget 未销毁（Collapsed 复用），Construct 中的绑定持久有效
    -- 3. 之前错误地在 CleanupAllDelegates 里调用 UnbindMailListEvents，
    --    导致 _mail_list_bindings_done 被重置，下次 RebindAllDelegates 又 Add() 累积
    -- self:UnbindMailboxComponent()  -- 不调用，保留 C++ 组件委托绑定
    -- self:UnbindMailListEvents()     -- 不调用，OnUpdateItem 是 C++ 委托，RemoveAll 无效
    
    -- 只清理按钮委托（UI 层 OnClicked，RemoveAll() 对其有效）
    local ui = self.Mail_UIBP
    if not ui then return end
    
    -- 关闭按钮
    if ui.CloseButton then
        ui.CloseButton.OnClicked:RemoveAll()
        ugcprint(string.format("[0622AAA] Mail_BP:CleanupAllDelegates CloseButton.OnClicked RemoveAll(), self=%s", tostring(self)))
    end
    -- 各功能按钮
    if ui.Button_Sys then
        ui.Button_Sys.OnClicked:RemoveAll()
    end
    -- 删除/领取/已读按钮
    if ui.DeleteAllButton then
        ui.DeleteAllButton.OnClicked:RemoveAll()
    end
    if ui.ReceiveAllButton then
        ui.ReceiveAllButton.OnClicked:RemoveAll()
    end
    if ui.ReadAllButton then
        ui.ReadAllButton.OnClicked:RemoveAll()
    end
    
    -- 邮件详情相关按钮
    local detailPanel = ui.MailItemDetail_UIBP
    if detailPanel then
        if detailPanel.Button_Close then
            detailPanel.Button_Close.OnClicked:RemoveAll()
        end
        if detailPanel.Button_Recv then
            detailPanel.Button_Recv.OnClicked:RemoveAll()
        end
        if detailPanel.Button_Delete then
            detailPanel.Button_Delete.OnClicked:RemoveAll()
        end
        if detailPanel.Button_View then
            detailPanel.Button_View.OnClicked:RemoveAll()
        end
        if detailPanel.Button_Go then
            detailPanel.Button_Go.OnClicked:RemoveAll()
        end
        if detailPanel.Button_Bug then
            detailPanel.Button_Bug.OnClicked:RemoveAll()
        end
    end
    
    ugcprint(string.format("[0622AAA] Mail_BP:CleanupAllDelegates done (C++ delegates preserved), self=%s", tostring(self)))
end


--============================================================
-- 初始化
--============================================================

--- 初始化UI
function Mail_BP:InitUI()
	if self.Mail_UIBP then
		-- Mail Item Detail UIBP 设为隐藏
		if self.Mail_UIBP.MailItemDetail_UIBP then
			self.Mail_UIBP.MailItemDetail_UIBP:SetVisibility(ESlateVisibility.Hidden)
		end

		-- 已删除好友/通知/礼物/礼物分享/安全邮件页签（2026.06.23）
		-- 只需要保留系统邮件页签（默认已显示）
	end

	-- 预创建物品获取弹窗
	self:PreCreateItemGetPopup()
end

--- 获取 UGCMailboxComponent 组件
---@return UGCMailboxComponent|nil
function Mail_BP:GetMailboxComponent()
	if self.MailboxComponent and UE.IsValid(self.MailboxComponent) then
		return self.MailboxComponent
	end	
	return nil
end

--- 从 PlayerController 获取 UGCMailboxComponent 组件
---@return UGCMailboxComponent|nil
function Mail_BP:FindMailboxComponent()
	ugcprint("[Mail_BP] FindMailboxComponent: Looking for component...")
	
	-- 获取本地玩家控制器
	local PC = UGCGameSystem.GetLocalPlayerController()
	if not UE.IsValid(PC) then
		ugcprint("[Mail_BP] FindMailboxComponent: ERROR - LocalPlayerController is invalid")
		return nil
	end
	ugcprint("[Mail_BP] FindMailboxComponent: PC found = " .. tostring(PC))
	
	-- 方式1：直接通过属性名访问（如果蓝图中有定义）
	-- 组件挂载后，可以通过属性名直接访问
	if PC.UGCMailboxComponent then
		ugcprint("[Mail_BP] FindMailboxComponent: Found via PC.UGCMailboxComponent")
		if UE.IsValid(PC.UGCMailboxComponent) then
			return PC.UGCMailboxComponent
		end
	end
	
	-- 方式2：尝试其他可能的属性名
	if PC.MailboxComponent then
		ugcprint("[Mail_BP] FindMailboxComponent: Found via PC.MailboxComponent")
		if UE.IsValid(PC.MailboxComponent) then
			return PC.MailboxComponent
		end
	end
	
	-- 方式3：通过 GetComponentByClass (需要知道正确的类)
	local success, result = pcall(function()
		-- 尝试加载组件类
		local componentClass = UE.LoadClass(
			UGCMapInfoLib.GetRootLongPackagePath() .. 
			'Script/Mail/CMPT/UGCMailboxComponent.UGCMailboxComponent_C'
		)
		if componentClass then
			local comp = PC:GetComponentByClass(componentClass)
			if UE.IsValid(comp) then
				ugcprint("[Mail_BP] FindMailboxComponent: Found via GetComponentByClass")
				return comp
			end
		end
		return nil
	end)
	
	if success and result then
		return result
	end
	
	ugcprint("[Mail_BP] FindMailboxComponent: Component NOT found on PC")
	ugcprint("[Mail_BP] FindMailboxComponent: Will use UI test data instead")
	return nil
end

--- 绑定 UGCMailboxComponent 组件委托
function Mail_BP:BindMailboxComponent()
	-- 先尝试从 PlayerController 获取组件
	self.MailboxComponent = self:FindMailboxComponent()
	
	local component = self.MailboxComponent
	if not component then
		ugcprint("[Mail_BP] Warning: UGCMailboxComponent not found on PlayerController")
		ugcprint("[Mail_BP] Note: Will use test data for UI testing")
		-- 没有组件，使用测试数据
		self:SyncMailListFromComponent()
		return
	end
	
	ugcprint("[Mail_BP] UGCMailboxComponent found, binding delegates...")
	
	-- 检查是否已绑定，防止重复绑定导致委托累积
	if self._bindings_done then
		ugcprint("[Mail_BP] BindMailboxComponent: bindings already done, skipping")
		self:SyncMailListFromComponent()
		return
	end
	
	-- 绑定邮件列表更新委托
	-- 注意：C++ 委托的 Add() 可能不返回值（返回 nil），这不代表绑定失败
	if component.OnMailListUpdateDelegate then
		component.OnMailListUpdateDelegate:Remove(self.OnMailListChanged, self)
		component.OnMailListUpdateDelegate:Add(self.OnMailListChanged, self)
		ugcprint(string.format("[0622AAA] Mail_BP:BindMailboxComponent OnMailListUpdateDelegate bound (ignore nil return), self=%s", tostring(self)))
	end
	
	-- 绑定红点变化委托
	if component.OnRedDotChangeDelegate then
		component.OnRedDotChangeDelegate:Remove(self.OnRedDotChanged, self)
		component.OnRedDotChangeDelegate:Add(self.OnRedDotChanged, self)
		ugcprint(string.format("[0622AAA] Mail_BP:BindMailboxComponent OnRedDotChangeDelegate bound (ignore nil return), self=%s", tostring(self)))
	end
	
	-- 绑定领取结果委托
	if component.OnClaimResultDelegate then
		component.OnClaimResultDelegate:Remove(self.OnClaimResult, self)
		component.OnClaimResultDelegate:Add(self.OnClaimResult, self)
		ugcprint(string.format("[0622AAA] Mail_BP:BindMailboxComponent OnClaimResultDelegate bound (ignore nil return), self=%s", tostring(self)))
	end
	
	-- 标记已绑定
	self._bindings_done = true
	
	-- 从组件同步邮件列表数据到 UI
	self:SyncMailListFromComponent()
	
	ugcprint("[Mail_BP] UGCMailboxComponent delegates bound successfully")
end

--- 从 UGCMailboxComponent 同步邮件列表数据
--- 此函数现在只触发 UI 刷新，数据通过 GetMailListFromComponent 获取
function Mail_BP:SyncMailListFromComponent()
	local component = self:GetMailboxComponent()
	
	if component then
		-- 有组件，检查是否有数据
		local mail_list = nil
		if component.GetSortedMailList then
			mail_list = component:GetSortedMailList()
		elseif component.GetMailList then
			mail_list = component:GetMailList()
		elseif component.local_mail_list then
			mail_list = component.local_mail_list
		end
		
		if mail_list and #mail_list > 0 then
			ugcprint(string.format("[Mail_BP] Component has %d mails, refreshing UI", #mail_list))
			-- 刷新 UI（数据通过 GetMailListFromComponent 获取）
			self:RefreshUI()
			return
		end
		
		-- 组件存在但数据为空
		local PlayerController = component:GetOwner()
		local bIsServer = PlayerController and PlayerController:HasAuthority()
		if not bIsServer then
			-- 本地无后端：兜底填充模拟数据
			ugcprint("[Mail_BP] No backend, filling mock data as fallback...")
			if component.UseMockData then
				component:UseMockData()
				self:RefreshUI()
				return
			end
		else
			-- 有后端：等待服务端 RPC 同步，不用模拟数据
			ugcprint("[Mail_BP] Has backend, waiting for server RPC sync...")
		end
	end
	
	-- 没有组件或组件中没有数据，打印警告
	ugcprint("[Mail_BP] WARNING: No component or no data! Please ensure UGCMailboxComponent is properly attached.")
	ugcprint("[Mail_BP] Data should come from component, not UI layer")
	
	-- 刷新 UI（会显示空列表）
	self:RefreshUI()
end

--- 解绑 UGCMailboxComponent 组件委托
--- 注意：只清理委托绑定，不清空 self.MailboxComponent 引用（component 持久存在，且 C++ 委托的 Remove 可能不生效，绑定仍然有效）
function Mail_BP:UnbindMailboxComponent()
	local component = self.MailboxComponent
	if not component then
		ugcprint(string.format("[0622AAA] Mail_BP:UnbindMailboxComponent component is nil, self=%s", tostring(self)))
		return
	end
	
	local function try_remove(dlg, handler, obj)
		if not dlg then return end
		local ok = pcall(function() dlg:Remove(handler, obj) end)
		return ok
	end
	
	try_remove(component.OnMailListUpdateDelegate, self.OnMailListChanged, self)
	ugcprint(string.format("[0622AAA] Mail_BP:UnbindMailboxComponent OnMailListUpdateDelegate Remove tried, self=%s", tostring(self)))
	
	try_remove(component.OnRedDotChangeDelegate, self.OnRedDotChanged, self)
	ugcprint(string.format("[0622AAA] Mail_BP:UnbindMailboxComponent OnRedDotChangeDelegate Remove tried, self=%s", tostring(self)))
	
	try_remove(component.OnClaimResultDelegate, self.OnClaimResult, self)
	ugcprint(string.format("[0622AAA] Mail_BP:UnbindMailboxComponent OnClaimResultDelegate Remove tried, self=%s", tostring(self)))
	

	self._bindings_done = nil
	self._mail_list_bindings_done = nil
	ugcprint(string.format("[0622AAA] Mail_BP:UnbindMailboxComponent done, bindings reset (component ref kept), self=%s", tostring(self)))
end

--- 邮件列表变化回调（来自 UGCMailboxComponent）
---@param mail_list table 邮件列表
function Mail_BP:OnMailListChanged(mail_list)
	ugcprint("[Mail_BP] OnMailListChanged, count=" .. tostring(mail_list and #mail_list or 0))
	
	self:RefreshUI(false)
end

--- 红点变化回调（来自 UGCMailboxComponent）
---@param show_red_dot boolean 是否显示红点
---@param unread_count number 未读数量
---@param unclaimed_count number 未领取数量
function Mail_BP:OnRedDotChanged(show_red_dot, unread_count, unclaimed_count)
	ugcprint(string.format("[Mail_BP] OnRedDotChanged: show=%s, unread=%d, unclaimed=%d",
		tostring(show_red_dot), unread_count or 0, unclaimed_count or 0))
	
	-- 更新标签红点显示
	self:UpdateTabRedpoint()
end

--- 领取结果回调（来自 UGCMailboxComponent）
---@param item_list table 获得的物品列表（attachments 格式：{ItemID=xx, Count=xx}）
---@param claimed_ids table 已领取的邮件ID列表
---@param failed_results table 失败的结果
function Mail_BP:OnClaimResult(item_list, claimed_ids, failed_results)
	self:RefreshUI(false)
	
	-- 隐藏邮件详情（如果当前邮件已被领取）
	local currentMailId = self.Mail_SELECT_ID or self.Mail_Select_ID
	if currentMailId and claimed_ids then
		for _, id in ipairs(claimed_ids) do
			if id == currentMailId then
				self:HideMailDetail()
				break
			end
		end
	end

	if item_list and #item_list > 0 then
		self:ShowItemGetPopup(item_list)
	end
end

--- 预创建获得物品弹窗
--- 在 InitUI 中调用，提前把弹窗创建好并隐藏
	function Mail_BP:PreCreateItemGetPopup()
	-- 如果已存在且有效，直接复用（不重新创建）
	if UGCObjectUtility.IsObjectValid(self._itemGetPopup) then
		ugcprint(string.format("[0622AAA] Mail_BP:PreCreateItemGetPopup popup already exists, reusing it, self=%s", tostring(self)))
		return
	end
	local fullPath = self.ItemGetUIClassPath
	if not fullPath or fullPath == "" then
		return
	end
	-- 使用 LoadObjectWithSoftPathAsync 正确加载 SoftClassPath
	Common.LoadObjectWithSoftPathAsync(fullPath, function(Object)
		if not UGCObjectUtility.IsObjectValid(self) or not Object then
			return
		end
		-- 再次检查，防止异步回调时已经创建
		if UGCObjectUtility.IsObjectValid(self._itemGetPopup) then
			return
		end
		-- 使用 NewWidgetObjectBP 创建
		local PC = UGCGameSystem.GetLocalPlayerController()
		if PC then
			self._itemGetPopup = UserWidget.NewWidgetObjectBP(PC, Object)
			if self._itemGetPopup then
				UGCWidgetManagerSystem.AddToSlot(self._itemGetPopup, "UI.UISlot.MainUISlot_High", 20)
				self._itemGetPopup:SetVisibility(ESlateVisibility.Collapsed)
			end
		end
	end)
end

--- 显示获得物品弹窗（复用预创建的弹窗实例）
---@param attachments table 附件列表，每项 {ItemID=xx, Count=xx}
function Mail_BP:ShowItemGetPopup(attachments)
	if not attachments or #attachments == 0 then
		return
	end
	if UGCObjectUtility.IsObjectValid(self._itemGetPopup) then
		self._itemGetPopup:Popup(attachments)
	else
		ugcprint("[Mail_BP:ShowItemGetPopup] WARNING: _itemGetPopup is not ready, call PreCreateItemGetPopup first")
	end
end

--- 转换邮件列表格式（UGCMailboxComponent 格式 -> ThisBP 格式）
---@param mail_list table UGCMailboxComponent 的邮件列表
---@return table 转换后的邮件列表
function Mail_BP:ConvertMailListFormat(mail_list)
	if not mail_list then
		return {}
	end
	
	-- 邮件类型字符串到数字的映射（已删除 friend/notice/gift/safe/giftshare）
	local typeStringToNumber = {
		["sys"] = 1,
		["system"] = 1,
	}

	local result = {}
	for idx, mail in ipairs(mail_list) do
		-- ========== 调试日志：打印转换前的原始字段 ==========
		local rawFields = {}
		for k, v in pairs(mail) do
			local vStr = tostring(v)
			if type(v) == "string" and #v > 40 then vStr = string.sub(v, 1, 40) .. "..." end
			table.insert(rawFields, string.format("[%s](%s)=%s", tostring(k), type(k), vStr))
		end
		ugcprint(string.format("[Mail_BP:Convert] 邮件[%d] 原始字段(%d个): %s", idx, #rawFields, table.concat(rawFields, " | ")))
		-- ========== 调试日志结束 ==========

		-- 转换邮件类型：字符串 -> 数字
		local mailTypeValue = mail.Type or mail.type or mail.Mail_Type
		local mailTypeNum = 1  -- 默认为系统邮件
		if type(mailTypeValue) == "string" then
			mailTypeNum = typeStringToNumber[mailTypeValue:lower()] or 1
		elseif type(mailTypeValue) == "number" then
			mailTypeNum = mailTypeValue
		end
		
		-- 保留原始发送时间戳（不再预计算时间字符串，改为 UI 显示时实时计算）
		-- 兼容大写 SendTime 和小写 createTime
		local mailTime = mail.SendTime or mail.sendTime or mail.createTime or mail.Mail_Time
		-- mailTime 保持原始数字时间戳，如果已经是字符串就保持不变
		
		-- 调试：如果 mailTime 为 nil，打印该邮件的所有键，帮助排查字段名
		if mailTime == nil then
			local keys = {}
			for k, v in pairs(mail) do
				table.insert(keys, string.format("%s(%s)", tostring(k), type(v)))
			end
			ugcprint(string.format("[Mail_BP] WARNING: Mail_Time is nil for mail ID=%s, available keys: %s",
				tostring(mail.ID or mail.id or "unknown"), table.concat(keys, ", ")))
		end
		
		-- 转换已读状态（兼容大写 Status 和小写 status）
		local mailStatus = mail.Status or mail.status
		local isRead = false
		if mailStatus ~= nil then
			isRead = (mailStatus == 1 or mailStatus == 2)
		else
			isRead = mail.Mail_Readtag or mail.MailReadtag or false
		end
		
		-- 保留原始过期时间戳（不再预计算剩余时间字符串，改为 UI 显示时实时计算）
		-- 兼容大写 ExpireTime 和小写 expireTime
		local expireTime = mail.ExpireTime or mail.expireTime or mail.Mail_Lefttime
		
		-- 转换附件格式：后端可能是 {[ItemID]=Count} map 格式，UI 需要 {{ItemID=x, Count=y}} 数组格式
		local rawAttachments = mail.Attachments or mail.attachments or mail.BP_ARRAY_Mail_Attach_List or {}
		local attachList = {}
		if rawAttachments then
			if #rawAttachments > 0 then
				-- 已经是数组格式 {{ItemID=x, Count=y}, ...}
				attachList = rawAttachments
			else
				-- map 格式 {[ItemID]=Count, ...}，转换为数组
				for itemID, count in pairs(rawAttachments) do
					table.insert(attachList, {ItemID = itemID, Count = count})
				end
			end
		end
		local hasAttach = #attachList > 0

		-- 转换单封邮件的格式（兼容大写和小写字段名）
		local converted_mail = {
			Mail_Id = mail.ID or mail.id or mail.Mail_Id or "",
			Mail_Title = mail.Title or mail.title or mail.Mail_Title or "",
			Mail_Content = mail.Content or mail.content or mail.text or mail.Mail_Content or "",
			Mail_Sender = mail.Sender or mail.sender or mail.Mail_Sender or "",
			Mail_Sendername = mail.SenderName or mail.senderName or mail.Mail_Sendername or "系统邮件",
			Mail_Time = mailTime,  -- 原始时间戳（数字），UI 显示时实时计算"X前"
			Mail_Readtag = isRead,
			Mail_Attachtag = (mailStatus == 2) or mail.Mail_Attachtag or false,
			Mail_Withattach = hasAttach or mail.Mail_Withattach or false,
			Mail_Type = mailTypeNum,
			Mail_Subtype = mail.SubType or mail.Mail_Subtype or 0,
			Mail_Top = mail.Top or mail.Mail_Top or false,
			Mail_Lefttime = expireTime,  -- 原始过期时间戳（数字），UI 显示时实时计算"剩余X"
			BP_ARRAY_Mail_Attach_List = attachList,
			-- 发送者相关字段
			Mail_Sender_Uid = mail.SenderUID or mail.Mail_Sender_Uid or "",
			Mail_Sender_Icon_Url = mail.SenderAvatar or mail.Mail_Sender_Icon_Url or "",
			Mail_Sender_Gender = mail.SenderGender or mail.Mail_Sender_Gender or 0,
			-- MailReadtag 字段用于 OnClickMailItem 中的已读状态判断
			MailReadtag = isRead,
		}
		
		table.insert(result, converted_mail)

		-- ========== 调试日志：打印转换后的关键字段 ==========
		ugcprint(string.format("[Mail_BP:Convert] 邮件[%d] 转换后: Id=%s Title=[%s] Content=[%s] Sender=[%s] Time=[%s] Attach=%d Read=%s",
			idx,
			tostring(converted_mail.Mail_Id),
			tostring(converted_mail.Mail_Title),
			string.sub(tostring(converted_mail.Mail_Content), 1, 30),
			tostring(converted_mail.Mail_Sendername),
			tostring(converted_mail.Mail_Time),
			#(converted_mail.BP_ARRAY_Mail_Attach_List or {}),
			tostring(converted_mail.Mail_Readtag)))
		-- ========== 调试日志结束 ==========
	end
	
	return result
end

--- 通过 UGCMailboxComponent 读取邮件
---@param mail_id string|number 邮件ID
function Mail_BP:ReadMailViaComponent(mail_id)
	local component = self:GetMailboxComponent()
	if component then
		component:ReadMail(mail_id)
	end
end

--- 当筛选类型改变时调用此函数刷新UI
function Mail_BP:EventSwitchMailFilterType()
	ugcprint("[Mail_BP] EventSwitchMailFilterType called, type = " .. tostring(self.Mail_Filter_Type))
	
	-- 刷新UI（数据从组件获取）
	self:RefreshUI()
end

--- 从组件获取当前筛选类型的邮件列表
--- UI 层获取邮件数据的统一入口
---@return table 转换后的邮件列表（UI 格式）
function Mail_BP:GetMailListFromComponent()
	local component = self:GetMailboxComponent()
	if not component then
		ugcprint("[Mail_BP] GetMailListFromComponent: No component!")
		return {}
	end
	
	-- 获取当前筛选类型
	local filterType = self.Mail_Filter_Type or "sys"
	
	-- 从组件获取按类型筛选的邮件
	local mail_list = nil
	if component.GetMailListByType then
		mail_list = component:GetMailListByType(filterType)
	elseif component.GetSortedMailList then
		mail_list = component:GetSortedMailList()
	elseif component.local_mail_list then
		mail_list = component.local_mail_list
	end
	
	if not mail_list then
		return {}
	end
	
	-- 转换为 UI 格式并返回
	return self:ConvertMailListFormat(mail_list)
end

--- 检查邮件类型是否匹配筛选类型
---@param mailType string 邮件类型
---@param filterType string 筛选类型
---@return boolean
function Mail_BP:MailTypeMatchesFilterType(mailType, filterType)
	-- 类型映射（已删除 friend/notice/gift/safe/giftshare）
	-- 现在只支持 sys 筛选类型，其他类型都返回 true（显示所有）
	local typeMapping = {
		sys = {"sys", "system"},
	}

	local acceptedTypes = typeMapping[filterType]
	if not acceptedTypes then
		return true  -- 未知筛选类型，显示所有
	end

	local mailTypeStr = tostring(mailType or ""):lower()
	for _, t in ipairs(acceptedTypes) do
		if mailTypeStr == t then
			return true
		end
	end

	return false
end

--- 刷新UI (Refresh UI 事件)
---@param bScrollToTop boolean|nil 是否滚动到列表顶部，默认 true；邮件状态变更(已读/领取)时传 false 以保持滚动位置
function Mail_BP:RefreshUI(bScrollToTop)
	-- 未传参时默认滚到顶部（兼容所有原有调用点）
	if bScrollToTop == nil then
		bScrollToTop = true
	end
	
	ugcprint(string.format("[Mail_BP] RefreshUI called, bScrollToTop=%s", tostring(bScrollToTop)))
	
	if not self.Mail_UIBP then
		ugcprint("[Mail_BP] RefreshUI: Mail_UIBP is nil, returning")
		return
	end
	
	-- 1. 清空已播放动画的邮件记录
	self.HavePlayedAni = {}
	
	-- 2. 获取邮件列表控件 
	local mailListWidget = self.Mail_UIBP.MailList
	if not mailListWidget then
		ugcprint("[Mail_BP] RefreshUI: MailList widget is nil, returning")
		return
	end
	
	-- 3. 从组件获取邮件数据（核心变化：不再使用 ThisBP.BP_ARRAY_Mail_List）
	local mailList = self:GetMailListFromComponent()
	local itemCount = mailList and #mailList or 0
	
	-- 缓存当前邮件列表供 OnUpdateMailItem 使用
	self._currentMailList = mailList
	
	-- 预计算所有邮件的时间显示字符串，同时移除在此刻刚过期的邮件
	-- 这能处理打开 UI 加载过程中恰好过期的边界情况
	if mailList then
		local i = #mailList
		while i >= 1 do
			local mailData = mailList[i]
			mailData._Mail_Time_Text = self:CalcSendTimeText(mailData.Mail_Time)
			mailData._Mail_Lefttime_Text = self:CalcLeftTimeText(mailData.Mail_Lefttime)
			-- 如果预计算时发现已过期，从列表中移除（避免用户看到已过期邮件）
			if mailData._Mail_Lefttime_Text == "已过期" then
				table.remove(mailList, i)
				ugcprint(string.format("[Mail_BP] RefreshUI: 移除打开时刚过期的邮件, ID=%s", tostring(mailData.Mail_ID)))
			end
			i = i - 1
		end
		-- 更新 itemCount（移除过期邮件后数量可能变化）
		itemCount = #mailList
	end
	
	ugcprint(string.format("[Mail_BP] RefreshUI: itemCount = %d", itemCount))
	
	-- 4. 重新加载列表 (Reload)
	if mailListWidget.Reload then
		mailListWidget:Reload(itemCount)
	end
	
	-- 5. 仅在需要时滚动到列表开头（切换标签/删除/初始进入等场景）
	--    点击邮件只是状态变更，不应重置滚动位置
	if bScrollToTop and mailListWidget.ScrollToStart then
		mailListWidget:ScrollToStart()
	end
	
	-- 6. 更新邮件数量显示
	self:UpdateMailNum()
	
	-- 7. 更新标签按钮状态
	self:UpdateTabBtn()
	
	-- 8. 更新标签红点
	self:UpdateTabRedpoint()
	
	-- 9. 更新接收/删除全部按钮状态
	self:UpdateRecvDelAllBtn(self.Mail_Filter_Type)
end

--- 显示UI (Show UI 事件)
function Mail_BP:ShowUI()
	-- 显示自身，应该是函数库中的函数
	--Show (目标是UAEUserWidget)
	
	-- 确保内部子控件 Mail_UIBP 可见（关闭时可能被隐藏）
	if self.Mail_UIBP then
		self.Mail_UIBP:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
	end
	
	-- 刷新UI
	self:RefreshUI()
	
	-- 播放入场动画（使用安全函数）
	SafePlayAnimation(self, self.Mail_UIBP and self.Mail_UIBP.DXTransitionsEnter)
end

--- 隐藏UI (Hide UI 事件)
function Mail_BP:HideUI()
	-- 1. 设置 CanvasPanelMailDetail 可见性为 Visible
	if self.Mail_UIBP and self.Mail_UIBP.CanvasPanelMailDetail then
		self.Mail_UIBP.CanvasPanelMailDetail:SetVisibility(ESlateVisibility.Visible)
	end
	
	-- 2. 调用 Hide
	--self:Hide()
	--该函数目标是UAEUserWidget
end

--============================================================
-- 按钮点击事件
--============================================================

--- 关闭按钮点击事件 (序列1绑定的事件)
function Mail_BP:OnClickClose()
    pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("Mail_BP") end)
    -- 通过 Component 统一管理关闭，清理 mail_ui_ref 引用
    if self.MailboxComponent and UE.IsValid(self.MailboxComponent) then
        ugcprint("[Mail_BP:OnClickClose] 通过Component关闭UI")
        self.MailboxComponent:CloseMailUI()
    else
        -- 兜底：直接移除（Component不存在时）
        if UE.IsValid(self) then
            ugcprint("[Mail_BP:OnClickClose] Component不存在，直接移除")
            self:RemoveFromParent()
        end
    end
end


--- 系统消息按钮点击
function Mail_BP:OnClickButtonSys()
	ugcprint("[Mail_BP] OnClickButtonSys clicked")
	
	-- 1. 播放按钮动画	
	-- 1. 播放按钮动画（UGC 环境中可能不可用，使用安全函数）
	SafePlayAnimation(self.Mail_UIBP, self.Mail_UIBP and self.Mail_UIBP.DXButton01)
	
	-- 2. 设置邮件筛选类型为 sys
	self.Mail_Filter_Type = "sys"
	-- TODO: self.ThisBP.Mail_Filter_Type = "sys"
	
	-- 3. 同步属性到数据层
	-- TODO: self.ThisBP.Generated_ScriptContext:PushOneScriptPropertyValues("Mail_Filter_Type")
	
	-- 4. 触发切换筛选类型事件
	self:EventSwitchMailFilterType()
	
	-- TODO: Play Sound Tab Button (全局函数库函数)
	
	-- 5. 更新接收/删除全部按钮状态
	self:UpdateRecvDelAllBtn(self.Mail_Filter_Type)
	-- TODO: self:UpdateRecvDelAllBtn(self.ThisBP.Mail_Filter_Type)
	
	-- 6. 隐藏礼物消息中心
	-- TODO: if self.ThisBP and self.ThisBP.EventHideGiftMsgCenterNoFetch then
	-- TODO:     self.ThisBP:EventHideGiftMsgCenterNoFetch()
	-- TODO: end
	
	-- 7. 隐藏安全邮件
	-- TODO: if self.ThisBP and self.ThisBP.EventHideSafeMailNoFetch then
	-- TODO:     self.ThisBP:EventHideSafeMailNoFetch()
	-- TODO: end
	
	-- 8. 设置邮件详情面板可见
	if self.CanvasPanel_MailDetail then
		self.CanvasPanel_MailDetail:SetVisibility(ESlateVisibility.Visible)
	end
end

--- 安全按钮点击（已删除：安全邮件功能已下线）
--- 原 OnClickButtonSafe 函数已删除（2026.06.23）


--- 全部删除按钮点击
function Mail_BP:OnClickButtonDeleteAll()
	ugcprint("[Mail_BP] OnClickButtonDeleteAll called - 删除已读按钮被点击")
	
	-- 通过 UGCMailboxComponent 批量删除已读邮件
	local component = self:GetMailboxComponent()
	if component then
		ugcprint("[Mail_BP] OnClickButtonDeleteAll: component found, calling DeleteAllReadMails...")
		component:DeleteAllReadMails()
		
		-- 刷新 UI
		self:RefreshUI()
		ugcprint("[Mail_BP] OnClickButtonDeleteAll: DeleteAllReadMails completed, UI refreshed")
	else
		ugcprint("[Mail_BP] OnClickButtonDeleteAll: ERROR - component not found!")
	end
	
	-- 播放按钮音效
	self:PlaySoundClickButton()
end

--- 全部领取按钮点击
function Mail_BP:OnClickButtonReceiveAll()
	-- 通过 UGCMailboxComponent 一键领取所有附件
	local component = self:GetMailboxComponent()
	if component then
		component:ClaimAllAttachments()
	end
	
	-- 播放按钮音效
	self:PlaySoundClickButton()
end

--- 一键按钮点击（一键已读）
function Mail_BP:OnClickButtonOneKey()
	ugcprint("[Mail_BP] OnClickButtonOneKey called - 一键已读按钮被点击")
	
	-- 通过 UGCMailboxComponent 批量标记所有邮件为已读
	local component = self:GetMailboxComponent()
	if component then
		ugcprint("[Mail_BP] OnClickButtonOneKey: component found, calling ReadAllMails...")
		component:ReadAllMails()
		
		-- 刷新UI（保持滚动位置，一键已读不需要跳到顶部）
		self:RefreshUI(false)
		ugcprint("[Mail_BP] OnClickButtonOneKey: ReadAllMails completed, UI refreshed")
	else
		ugcprint("[Mail_BP] OnClickButtonOneKey: ERROR - component not found!")
	end
	
	-- 播放按钮音效
	self:PlaySoundClickButton()
end

--============================================================
-- 按钮点击事件 (邮件详情相关)
--============================================================

--- 关闭邮件详情按钮点击
function Mail_BP:OnCloseMailDetail()
	-- 1. 隐藏邮件详情
	self:HideMailDetail()
	
	-- 2. 隐藏IDIP成功邮件
	self:HideIDIPSuccessMail()
end

--- 领取附件按钮点击
function Mail_BP:OnRecvAtt()
	ugcprint("[Mail_BP] OnRecvAtt called")
	
	-- 获取当前选中的邮件ID
	-- TODO: 原本从 ThisBP 获取: self.ThisBP.Mail_Select_ID
	local mailId = self.Mail_Select_ID
	if mailId then
		local component = self:GetMailboxComponent()
		if component then
			component:ClaimMail(mailId)
		end
	end
end

--- 删除邮件按钮点击
function Mail_BP:OnDelMail()
	ugcprint("[Mail_BP] OnDelMail called")
	
	-- 获取当前选中的邮件ID
	-- TODO: 原本从 ThisBP 获取: self.ThisBP.Mail_Select_ID
	local mailId = self.Mail_Select_ID
	if mailId then
		ugcprint(string.format("[Mail_BP] OnDelMail: deleting mail %s", tostring(mailId)))
		local component = self:GetMailboxComponent()
		if component then
			component:DeleteReadMail(mailId)
		end
	else
		ugcprint("[Mail_BP] OnDelMail: no mail selected")
	end
	
	-- 隐藏邮件详情
	self:HideMailDetail()
	
	-- 刷新 UI（保持滚动位置）
	self:RefreshUI(false)
end

--- 查看按钮点击 (Button View 和 New Button Go 共用)
function Mail_BP:OnViewClick()
	-- 1. 调用 Event Mail View Btn Click (目标是 BP Mail)
	
	-- 2. 隐藏邮件详情
	self:HideMailDetail()
	
	-- 3. 隐藏IDIP成功邮件
	self:HideIDIPSuccessMail()
end

--- Bug按钮点击
function Mail_BP:OnBugBtnClicked()
	-- 调用 Event Bug Show Jump (目标是  Bp Mail)
	-- TODO: Event Bug Show Jump (数据部分先空着)
end

--============================================================
-- 邮件列表相关
--============================================================

--- 绑定邮件列表事件 (序列7)
--- 参考其他项目（UGC_TaskMain_UIBP）用法：Destruct 时 RemoveAll()，绑定时直接 Add()
function Mail_BP:BindMailListEvents()
	ugcprint("[Mail_BP] BindMailListEvents called")
	
	-- 根因修复：C++ 层委托 RemoveAll() 无效，必须用标记防止 Add() 累积
	if self._mail_list_bindings_done then
		ugcprint(string.format("[0622AAA] Mail_BP:BindMailListEvents skipped (already done), self=%s", tostring(self)))
		return
	end
	
	if self.Mail_UIBP and self.Mail_UIBP.MailList then
		local bound = self.Mail_UIBP.MailList.OnUpdateItem:Add(self.OnUpdateMailItem, self)
		self._mail_list_bindings_done = true
		ugcprint(string.format("[0622AAA] Mail_BP:BindMailListEvents OnUpdateItem bound=%s, self=%s", tostring(bound), tostring(self)))
	else
		ugcprint(string.format("[Mail_BP] BindMailListEvents: FAILED - Mail_UIBP=%s, MailList=%s", 
				tostring(self.Mail_UIBP ~= nil), tostring(self.Mail_UIBP and self.Mail_UIBP.MailList ~= nil)))
	end
end

--- 解绑邮件列表事件
--- 参考其他项目（UGC_TaskMain_UIBP）用法：用 RemoveAll() 清理委托
function Mail_BP:UnbindMailListEvents()
	if self.Mail_UIBP and self.Mail_UIBP.MailList then
		self.Mail_UIBP.MailList.OnUpdateItem:RemoveAll()
		ugcprint(string.format("[0622AAA] Mail_BP:UnbindMailListEvents OnUpdateItem RemoveAll(), self=%s", tostring(self)))
	end
	self._mail_list_bindings_done = nil
end

--- 更新邮件列表项 (Update Mail Item 事件)
---@param Widget UUserWidget 列表项控件
---@param Idx number 列表索引
function Mail_BP:OnUpdateMailItem(Widget, Idx)
	ugcprint(string.format("[Mail_BP] OnUpdateMailItem called, Idx=%d", Idx or -1))
	
	-- 1. 将 Widget 转换为 MailListItem_UIBP
	-- TODO: 实际类型转换，暂用假设的方式
	local MailListItem = Widget  -- Cast to MailListItem_UIBP
	
	if not MailListItem then
		ugcprint("[Mail_BP] OnUpdateMailItem: Widget is nil, returning")
		return
	end
	
	ugcprint(string.format("[Mail_BP] OnUpdateMailItem: Widget valid, checking NewButton_click=%s", tostring(MailListItem.NewButton_click)))
	
	-- 1.5. 初始化列表项的按钮委托（Remove() + Add() 防止累积）
	if MailListItem.InitUI then
		MailListItem:InitUI()
	end
	
	-- 2. 从缓存的邮件列表获取数据
	-- TODO: 原本从 ThisBP 获取: self.ThisBP.BP_ARRAY_Mail_List
	local mailList = self._currentMailList or self:GetMailListFromComponent()
	local MailData = mailList and mailList[Idx + 1] or nil  -- Lua索引从1开始
	
	if MailData then
		ugcprint(string.format("[Mail_BP] OnUpdateMailItem: MailData found, Mail_Id=%s, Mail_Title=%s", 
			tostring(MailData.Mail_Id), tostring(MailData.Mail_Title)))
		
		-- 3. 获取邮件ID，用于事件绑定
		local mailId = MailData.Mail_Id
		
		-- 4. 绑定邮件列表项的点击事件
		if MailListItem.SetMailId then
			MailListItem:SetMailId(mailId)
		end
		local capturedMailId = mailId
		local capturedItem = MailListItem
		MailListItem.OnClicked_0 = function(clickedMailId, item)
			local finalMailId = clickedMailId or capturedMailId
			local finalItem = item or capturedItem
	
			self:OnClickMailItem(finalMailId, finalItem)
		end
		
		ugcprint(string.format("[Mail_BP] OnUpdateMailItem: OnClicked_0 bound for mailId=%s", tostring(mailId)))
		
		-- 同时直接设置 Mail_Id 字段，双重保险
		MailListItem.Mail_Id = mailId
		
		-- 5. 设置邮件列表项数据
		self:SetMailItemData(MailListItem, MailData, Idx)
	else
		ugcprint(string.format("[Mail_BP] OnUpdateMailItem: No MailData found for Idx=%d", Idx or -1))
	end
end

--- 邮件列表项点击回调
---@param MailId string 邮件ID
---@param MailListItem any 邮件列表项控件
function Mail_BP:OnClickMailItem(MailId, MailListItem)
	ugcprint(string.format("[Mail_BP] OnClickMailItem called, MailId=%s", tostring(MailId)))
	
	-- 1. 设置当前选中的邮件ID
	self.Mail_Select_ID = MailId
	-- TODO: self.ThisBP.Mail_Select_ID = MailId
	-- TODO: self.ThisBP.Generated_ScriptContext:PushOneScriptPropertyValues("Mail_Select_ID")
	
	-- 2. 通过 UGCMailboxComponent 标记邮件为已读
	self:ReadMailViaComponent(MailId)
	
	-- 4. 查找邮件信息
	local MailInfo, MailIdx = self:FindMailInfoData(MailId)
	
	if not MailInfo then
		ugcprint(string.format("[Mail_BP] OnClickMailItem: MailInfo not found for MailId=%s", tostring(MailId)))
		return
	end
	
	ugcprint(string.format("[Mail_BP] OnClickMailItem: MailInfo found, Mail_Type=%d, Mail_Subtype=%d", 
		MailInfo.Mail_Type or 0, MailInfo.Mail_Subtype or 0))
	
	-- 同步更新缓存中的已读标记，避免 UI 缓存与组件数据不一致
	MailInfo.MailReadtag = true
	MailInfo.Mail_Readtag = true

	-- 5. 更新标签红点
	self:UpdateTabRedpoint()
	
	-- 6. 根据 Mail_Subtype 或其他字段判断显示哪种详情
	local SubType = MailInfo.Mail_Subtype or 0
	
	if SubType == 30 then
		-- 显示公会邀请
		self:ShowClanInvitation(MailInfo)
	elseif SubType == 98 then
		-- 显示和平生活
		self:ShowPeaceLife(MailInfo)
	else
		-- 显示普通邮件详情
		self:ShowMailDetail(MailInfo)
	end
	
	-- 7. 播放选中音效
	self:PlaySoundSelectButton()
end

--- 查找邮件信息数据
---@param MailId string 邮件ID
---@return table|nil MailInfo 邮件信息 (BP_STRUCT_MailInfo)
---@return number|nil Idx 邮件索引
function Mail_BP:FindMailInfoData(MailId)
	-- 从缓存的邮件列表获取
	-- TODO: 原本从 ThisBP 获取: self.ThisBP.BP_ARRAY_Mail_List
	local mailList = self._currentMailList or self:GetMailListFromComponent()
	if not mailList then
		return nil, nil
	end
	
	-- 遍历查找匹配的邮件
	for idx, mailInfo in ipairs(mailList) do
		if mailInfo and mailInfo.Mail_Id == MailId then
			return mailInfo, idx
		end
	end
	return nil, nil
end

--- 设置邮件列表项数据
---@param Item any 邮件列表项控件 (MailListItem_UIBP)
---@param Data table 邮件数据 (BP_STRUCT_MailInfo)
---@param Idx number 索引
function Mail_BP:SetMailItemData(Item, Data, Idx)
	if not Item or not Data then
		return
	end
	
	-- 1. 解构邮件数据 (中断 BP_STRUCT_MailInfo)
	local MailTitle = Data.Mail_Title or ""
	local MailId = Data.Mail_Id or ""
	local MailType = Data.Mail_Type or 0
	local MailMsgcenterMsgtype = Data.Mail_Msgcenter_Msgtype or 0
	
	-- 2. 设置 Item 的 Mail Id
	if Item.SetMailId then
		Item:SetMailId(MailId)
	elseif Item.Mail_Id ~= nil then
		Item.Mail_Id = MailId
	end
	
	-- 3. 初始化邮件列表项数据类型
	self:InitMailItemDataType(Item, MailType)
	
	-- 4. 设置是否是公会邀请 (Mail_Msgcenter_Msgtype == 30)
	local bIsClanInvitation = (MailMsgcenterMsgtype == 30)
	if Item.SetIsClanInvitation then
		Item:SetIsClanInvitation(bIsClanInvitation)
	elseif Item.Is_Clan_Invitation ~= nil then
		Item.Is_Clan_Invitation = bIsClanInvitation
	end
	
	-- 5. 根据邮件类型 (Mail Type) Switch 处理
	if MailType == 1 then
		-- Selection 1: 系统邮件
		self:SetSystemMailItemData(Item, Data)
	elseif MailType == 3 then
		-- Selection 3: 消息中心邮件（已删除好友邮件功能 2026.06.23）
		self:SetMsgcenterMailItemData(Item, Data)
	elseif MailType == 4 then
		self:SetSystemMailItemData(Item, Data)
	else
	end
	
	-- 6. 尝试播放入场动画 (21/09/06新增: 每个item第一次刷新时会播放动画)
	-- 所有分支结束后都要执行此逻辑
	if not self.HavePlayedAni[Idx] then
		-- 没有播放过动画，检查是否正在播放
		local DXTransitionsEnter = Item.DXTransitionsEnter or Item.DX_Transitions_Enter
		
		if DXTransitionsEnter then
			-- 检查动画是否正在播放
			local bIsPlaying = false
			if Item.IsAnimationPlaying then
				local success, result = pcall(function()
					return Item:IsAnimationPlaying(DXTransitionsEnter)
				end)
				if success then
					bIsPlaying = result
				end
			end
			
			-- 如果没有在播放，则播放动画（使用安全函数）
			if not bIsPlaying then
				SafePlayAnimation(Item, DXTransitionsEnter, 0.0, 1, nil, 1.3)
			end
		end
		
		-- 记录已播放动画 (ADD)
		self.HavePlayedAni[Idx] = true
	end
end

--- 设置消息中心邮件列表项数据
---@param Item any 邮件列表项控件
---@param Data table 邮件数据 (BP_STRUCT_MailInfo)
function Mail_BP:SetMsgcenterMailItemData(Item, Data)
	if not Item or not Data then
		return
	end
	
	-- 获取消息类型
	local msgType = Data.Mail_Msgcenter_Msgtype or 0
	
	-- 首先判断是否为好友同意消息 (msgType == 17)
	if msgType == 17 then
		-- 好友同意消息分支 (msgType == 17)
		
		-- 1. 解除绑定 OnClicked_0 事件
		Item.OnClicked_0 = nil 
		
		-- 2. 设置 Item.Inviter_UID
		if Item then
			Item.Inviter_UID = Data.Mail_Msgcenter_Team_Inviterid or ""
		end
		
		-- 3. 设置 Widget Switcher Index
		if Item.WidgetSwitcherMsgcenterLeft then
			Item.WidgetSwitcherMsgcenterLeft:SetActiveWidgetIndex(1)
		end
		if Item.WidgetSwitcherMsgcenterRight then
			Item.WidgetSwitcherMsgcenterRight:SetActiveWidgetIndex(1)
		end
		
		-- 4. 设置邮件时间（使用预计算缓存）
		self:SetMailItemDataTime(Item, Data.Mail_Time, Data._Mail_Time_Text)
		
		-- 5. 设置已读状态
		self:SetMsgcenterItemDataRead(Item, Data.Mail_Readtag)
		
		-- 6. 查找邀请信息数据
		local inviteData = self:FindMailInviteInfoData(Data.Data.Mail_Msgcenter_Team_Inviterid)
		
		self:SetMsgcenterItemDataRead(Item, inviteData.Mail_Readtag)

		self:SetMsgcenterItemInviteLeft(Item, inviteData, Data.Mail_Source or "")
		

		self:SetMsgcenterItemInviteRight(Item, inviteData)
	elseif (msgType == 24) or (msgType == 36) then
		-- 组队邀请分支 (msgType == 24 OR 36)
		
		-- 1. 解除绑定 OnClicked_0 事件
		Item.OnClicked_0 = nil 
	
		
		-- 2. 设置 Widget Switcher Index
		if Item.WidgetSwitcherMsgcenterLeft then
			Item.WidgetSwitcherMsgcenterLeft:SetActiveWidgetIndex(1)
		end
		if Item.WidgetSwitcherMsgcenterRight then
			Item.WidgetSwitcherMsgcenterRight:SetActiveWidgetIndex(2)
		end
		
		-- 4. 设置邮件时间（使用预计算缓存）
		self:SetMailItemDataTime(Item, Data.Mail_Time, Data._Mail_Time_Text)
		
		-- 5. 查找邀请信息数据
		local inviteData = self:FindMailInviteInfoData(Data.Mail_Msgcenter_Friendapply_Uid)
		
		-- 6. 设置已读状态
		self:SetMsgcenterItemDataRead(Item, Data.Mail_Readtag)

	else
		-- 非组队邀请类型 (其他消息类型)
		
		-- 1. 设置 Widget Switcher Index
		-- Widget Switcher Msgcenter Left Index = 0
		-- Widget Switcher Msgcenter Right Index = 0
		if Item.WidgetSwitcherMsgcenterLeft then
			Item.WidgetSwitcherMsgcenterLeft:SetActiveWidgetIndex(0)
		end
		if Item.WidgetSwitcherMsgcenterRight then
			Item.WidgetSwitcherMsgcenterRight:SetActiveWidgetIndex(0)
		end
		
		-- 2. 设置邮件时间（使用预计算缓存）
		self:SetMailItemDataTime(Item, Data.Mail_Time, Data._Mail_Time_Text)
		
		-- 3. 设置已读状态
		self:SetMsgcenterItemDataRead(Item, Data.Mail_Readtag)
		
		-- 4. 设置标题
		self:SetMsgcenterItemDataTitle(Item, Data.Mail_Title)
		
		-- 6. 设置剩余时间
		self:SetMsgcenterItemDataLeftTime(Item, Data.Mail_Lefttime, Data._Mail_Lefttime_Text)
	end
end



--- 设置消息中心列表项已读状态
---@param Item any 邮件列表项控件
---@param bRead boolean 是否已读
function Mail_BP:SetMsgcenterItemDataRead(Item, bRead)
	if not Item then
		return
	end
	
	-- 1. 调用 Item 的 UpdateRead 方法 (目标是 MailListItem UIBP)
	if Item.UpdateRead then
		Item:UpdateRead(bRead)
	end
	
	-- 2. 根据已读状态设置图标显示
	if bRead then
		-- 已读状态
		-- Image_Msgcenter_alliance_mailclose = Hidden
		if Item.Image_Msgcenter_alliance_mailclose then
			Item.Image_Msgcenter_alliance_mailclose:SetVisibility(ESlateVisibility.Hidden)
		end
		-- Image_Msgcenter_alliance_mailopen = SelfHitTestInvisible
		if Item.Image_Msgcenter_alliance_mailopen then
			Item.Image_Msgcenter_alliance_mailopen:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
		end
		-- NewButton_click = Visible
		if Item.NewButton_click then
			Item.NewButton_click:SetVisibility(ESlateVisibility.Visible)
		end
		-- NewButton_click SetShowHover = false
		if Item.NewButton_click and Item.NewButton_click.SetShowHover then
			Item.NewButton_click:SetShowHover(false)
		end
	else
		-- 未读状态
		-- Image_Msgcenter_alliance_mailclose = SelfHitTestInvisible
		if Item.Image_Msgcenter_alliance_mailclose then
			Item.Image_Msgcenter_alliance_mailclose:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
		end
		-- Image_Msgcenter_alliance_mailopen = Hidden
		if Item.Image_Msgcenter_alliance_mailopen then
			Item.Image_Msgcenter_alliance_mailopen:SetVisibility(ESlateVisibility.Hidden)
		end
		-- NewButton_click = Visible
		if Item.NewButton_click then
			Item.NewButton_click:SetVisibility(ESlateVisibility.Visible)
		end
		-- NewButton_click SetShowHover = true
		if Item.NewButton_click and Item.NewButton_click.SetShowHover then
			Item.NewButton_click:SetShowHover(true)
		end
	end
end

--- 更新标签红点
--- 根据各类型邮件未读数量更新标签页上的红点显示
--- 蓝图中未读数变量是从 ThisBP 获取的
function Mail_BP:UpdateTabRedpoint()
	if not self.Mail_UIBP then
		return
	end
	
	-- 辅助函数：简单红点更新 (用于 Friend、Notice)
	-- 条件: count > 0
	-- @param unreadCount 未读数量
	-- @param imageRedPoint 红点图片控件
	-- @param textRedPoint 红点文本控件
	-- @param imageDian 点图片控件（可选）
	local function updateRedpointSimple(unreadCount, imageRedPoint, textRedPoint, imageDian)
		local hasUnread = (unreadCount > 0)
		local visibleState = hasUnread and ESlateVisibility.Visible or ESlateVisibility.Collapsed
		
		-- 设置红点图片可见性
		if imageRedPoint then
			imageRedPoint:SetVisibility(visibleState)
		end
		
		-- 设置红点文本可见性和内容
		if textRedPoint then
			textRedPoint:SetVisibility(visibleState)
			if hasUnread then
				textRedPoint:SetText(tostring(unreadCount))
			end
		end
		
		-- 设置点图片可见性（与红点相反）
		if imageDian then
			local dianVisibleState = hasUnread and ESlateVisibility.Collapsed or ESlateVisibility.Visible
			imageDian:SetVisibility(dianVisibleState)
		end
	end
	
	-- 辅助函数：复杂红点更新 (用于 Gift、GiftShare、Safe)
	-- ImageRedPoint 条件: NOT(count 在 [0, 100] 范围内) AND (count > 0)，即 count > 100
	-- TextRedPoint 条件: count > 0
	-- @param unreadCount 未读数量
	-- @param imageRedPoint 红点图片控件
	-- @param textRedPoint 红点文本控件
	-- @param imageDian 点图片控件（可选）
	local function updateRedpointComplex(unreadCount, imageRedPoint, textRedPoint, imageDian)
		local hasUnread = (unreadCount > 0)
		local showImage = (unreadCount > 100)  -- 红点图片需要 count > 100 才显示
		
		-- 设置红点图片可见性 (count > 100)
		if imageRedPoint then
			local imageVisibleState = showImage and ESlateVisibility.Visible or ESlateVisibility.Collapsed
			imageRedPoint:SetVisibility(imageVisibleState)
		end
		
		-- 设置红点文本可见性和内容 (count > 0)
		if textRedPoint then
			local textVisibleState = hasUnread and ESlateVisibility.Visible or ESlateVisibility.Collapsed
			textRedPoint:SetVisibility(textVisibleState)
			if hasUnread then
				textRedPoint:SetText(tostring(unreadCount))
			end
		end
		
		-- 设置点图片可见性（与红点图片相反）
		if imageDian then
			local dianVisibleState = showImage and ESlateVisibility.Collapsed or ESlateVisibility.Visible
			imageDian:SetVisibility(dianVisibleState)
		end
	end
	
	local uibp = self.Mail_UIBP
	
	-- 从组件获取未读数量
	-- TODO: 原本从 ThisBP 获取: self.ThisBP.MailSysUnreadCount, self.ThisBP.MailFriendUnReadCount 等
	local component = self:GetMailboxComponent()
	local unreadCounts = {
		sys = 0,
	}
	
	-- 如果有组件，统计各类型的未读数量
	if component and component.local_mail_list then
		for _, mail in ipairs(component.local_mail_list) do
			local mailType = mail.Type or "sys"
			local isUnread = (mail.Status == 0)  -- Status 0 = 未读
			if isUnread then
				if unreadCounts[mailType] then
					unreadCounts[mailType] = unreadCounts[mailType] + 1
				end
			end
		end
	end
	
	-- Then 0: 系统邮件红点 (Sys)
	local sysCount = unreadCounts.sys or 0
	local showSysRedpoint = (sysCount > 0)
	local sysVisibleState = showSysRedpoint and ESlateVisibility.Visible or ESlateVisibility.Collapsed
	
	if uibp.ImageRedPointSys then
		uibp.ImageRedPointSys:SetVisibility(sysVisibleState)
	end
	if uibp.TextRedPointSys then
		uibp.TextRedPointSys:SetVisibility(sysVisibleState)
		if showSysRedpoint then
			uibp.TextRedPointSys:SetText(tostring(sysCount))
		end
	end
	if uibp.Image_SystemDian then
		local dianVisibleState = showSysRedpoint and ESlateVisibility.Collapsed or ESlateVisibility.Visible
		uibp.Image_SystemDian:SetVisibility(dianVisibleState)
	end
end

--- 显示公会邀请详情
---@param MailInfo table 邮件信息 (BP_STRUCT_MailInfo)
function Mail_BP:ShowClanInvitation(MailInfo)
	if not MailInfo then
		return
	end
	
	-- 1. 中断结构体获取 Mail_Id
	local Mail_Id = MailInfo.Mail_Id or ""
	
	-- 2. 设置当前选中邮件ID
	self.Mail_Select_ID = Mail_Id
	-- TODO: self.ThisBP.Mail_Select_ID = Mail_Id
	-- TODO: self.ThisBP.Generated_ScriptContext:PushOneScriptPropertyValues("Mail_Select_ID")
	
	-- 3. 战队邀请功能在 UGC 环境暂不支持
	ugcprint(string.format("[Mail_BP] ShowClanInvitation: UGC not supported, Mail_Id=%s", tostring(Mail_Id)))
end

--- 显示和平生活详情（UGC 暂不支持）
---@param MailInfo table 邮件信息 (BP_STRUCT_MailInfo)
function Mail_BP:ShowPeaceLife(MailInfo)
	if not MailInfo then
		return
	end
	
	-- 1. 中断结构体获取 Mail_Id
	local Mail_Id = MailInfo.Mail_Id or ""
	
	-- 2. 设置当前选中邮件ID
	self.Mail_Select_ID = Mail_Id
	-- TODO: self.ThisBP.Mail_Select_ID = Mail_Id
	-- TODO: self.ThisBP.Generated_ScriptContext:PushOneScriptPropertyValues("Mail_Select_ID")
	
	-- 3. 和平精英生活功能在 UGC 环境暂不支持
	ugcprint(string.format("[Mail_BP] ShowPeaceLife: UGC not supported, Mail_Id=%s", tostring(Mail_Id)))
end

--- 显示普通邮件详情 (Show Mail Detail 事件)
--- 根据邮件类型显示详情面板，设置标题、内容、按钮可见性等
---@param MailInfo table 邮件信息 (BP_STRUCT_MailInfo)
function Mail_BP:ShowMailDetail(MailInfo)
	if not MailInfo then
		return
	end
	
	if not self.Mail_UIBP or not self.Mail_UIBP.MailItemDetail_UIBP then
		return
	end
	
	local detailPanel = self.Mail_UIBP.MailItemDetail_UIBP
	
	--============================================================
	-- 函数入口部分
	--============================================================
	-- 1. Push 属性 BP_Mail_DetailType (数据同步，UGC暂时跳过)
	-- TODO: PushOneScriptPropertyValues("BP_Mail_DetailType")
	
	-- 2. 分支判断: BP Mail Detail Type == 0
	-- 真分支 -> 触发 Event Mail Show Detail by Type No Fetch (目标是 This BP)
	-- TODO: Event Mail Show Detail by Type No Fetch
	
	--============================================================
	-- 中断 BP_STRUCT_MailInfo 结构体，提取所有字段
	--============================================================
	local Mail_Title = MailInfo.Mail_Title or ""
	local Mail_Id = MailInfo.Mail_Id or ""
	local Mail_Sender = MailInfo.Mail_Sender or ""
	local Mail_Withattach = MailInfo.Mail_Withattach or false
	local Mail_Attachtag = MailInfo.Mail_Attachtag or false
	local Mail_Readtag = MailInfo.Mail_Readtag or false
	local Mail_Content = MailInfo.Mail_Content or ""
	local Mail_Time = MailInfo.Mail_Time or 0  -- 原始时间戳（数字）
	local Mail_Sort = MailInfo.Mail_Sort or 0
	local BP_ARRAY_Mail_Attach_List = MailInfo.BP_ARRAY_Mail_Attach_List or {}
	local Mail_Top = MailInfo.Mail_Top or false
	local Mail_Lefttime = MailInfo.Mail_Lefttime or 0  -- 原始过期时间戳（数字）
	local Mail_Type = MailInfo.Mail_Type or 0
	local Mail_Subtype = MailInfo.Mail_Subtype or 0
	local Mail_Sender_Presentedcoin = MailInfo.Mail_Sender_Presentedcoin or ""
	local Mail_Sender_Uid = MailInfo.Mail_Sender_Uid or ""
	local Mail_Sender_Icon_Url = MailInfo.Mail_Sender_Icon_Url or ""
	local Mail_Sender_Gender = MailInfo.Mail_Sender_Gender or 0
	local Mail_Sendername = MailInfo.Mail_Sendername or ""
	local Mail_Msgcenter_Msgtype = MailInfo.Mail_Msgcenter_Msgtype or 0
	local Mail_Msgcenter_Styletype = MailInfo.Mail_Msgcenter_Styletype or 0
	local Mail_Msgcenter_Btntype = MailInfo.Mail_Msgcenter_Btntype or 0
	local Mail_Msgcenter_Golink = MailInfo.Mail_Msgcenter_Golink or ""
	local Mail_Msgcenter_Finish_Flag = MailInfo.Mail_Msgcenter_Finish_Flag or false
	local Mail_Msgcenter_Can_Invalid = MailInfo.Mail_Msgcenter_Can_Invalid or false
	local Mail_Msgcenter_Team_Inviterid = MailInfo.Mail_Msgcenter_Team_Inviterid or ""
	local Mail_Msgcenter_Btntext = MailInfo.Mail_Msgcenter_Btntext or ""
	local Mail_Jump_Uid = MailInfo.Mail_Jump_Uid or ""
	local Mail_Source = MailInfo.Mail_Source or ""
	local Mail_Source_Type = MailInfo.Mail_Source_Type or 0
	local Mail_Sender_Level = MailInfo.Mail_Sender_Level or 0
	local Mail_Sender_Framelevel = MailInfo.Mail_Sender_Framelevel or 0
	local Mail_Msgcenter_Friendapply_From = MailInfo.Mail_Msgcenter_Friendapply_From or ""
	local Mail_Msgcenter_Friendapply_Uid = MailInfo.Mail_Msgcenter_Friendapply_Uid or ""
	local Mail_Sys_Id = MailInfo.Mail_Sys_Id or ""
	local Mail_Msgcenter_Alliance_Team_Name = MailInfo.Mail_Msgcenter_Alliance_Team_Name or ""
	local Mail_Msgcenter_Alliance_Teamwork_Value = MailInfo.Mail_Msgcenter_Alliance_Teamwork_Value or ""
	local Mail_Msgcenter_Alliance_Invite_Name = MailInfo.Mail_Msgcenter_Alliance_Invite_Name or ""
	local Mail_Msgcenter_Alliance_Announcement = MailInfo.Mail_Msgcenter_Alliance_Announcement or ""
	local Mail_Msgcenter_Alliance_Team_Id = MailInfo.Mail_Msgcenter_Alliance_Team_Id or ""
	local Mail_Msgcenter_Alliance_Finish_Flag = MailInfo.Mail_Msgcenter_Alliance_Finish_Flag or false
	local Mail_Msgcenter_Alliance_Captain_Name = MailInfo.Mail_Msgcenter_Alliance_Captain_Name or ""
	local Mail_Msgcenter_Alliance_Bonus = MailInfo.Mail_Msgcenter_Alliance_Bonus or ""
	local Mail_GM_Name = MailInfo.Mail_GM_Name or ""
	local Mail_GM_Profile = MailInfo.Mail_GM_Profile or ""
	local Mail_Msgcenter_Clan_Inviter_Uid = MailInfo.Mail_Msgcenter_Clan_Inviter_Uid or ""
	local Mail_Msgcenter_Clan_Name = MailInfo.Mail_Msgcenter_Clan_Name or ""
	local Mail_Msgcenter_Clan_Id = MailInfo.Mail_Msgcenter_Clan_Id or ""
	local Mail_Msgcenter_Clan_Icon = MailInfo.Mail_Msgcenter_Clan_Icon or ""
	local Mail_Msgcenter_Achive_Id = MailInfo.Mail_Msgcenter_Achive_Id or ""
	
	-- 设置 MailItemDetail_UIBP 可见性为 Visible
	detailPanel:SetVisibility(ESlateVisibility.Visible)
	
	-- 2. 设置 MailItemDetail_UIBP.New_Button_Go 可见性为 Collapsed
	if detailPanel.New_Button_Go then
		detailPanel.New_Button_Go:SetVisibility(ESlateVisibility.Collapsed)
	end
	
	-- 3. Set Local Text (Id = 102025) - 目标是 Mail BP
	-- TODO: Set Local Text (Id = 102025)
	
	-- 根据邮件类型设置标题
	if Mail_Type == 1 then
		-- Selection 1: Set Local Text (Id = 102004)
		-- TODO: Set Local Text (Id = 102004)
	elseif Mail_Type == 2 then
		-- Selection 2: Set Local Text (Id = 102005)
		-- TODO: Set Local Text (Id = 102005)
	elseif Mail_Type == 3 then
		-- Selection 3: Set Local Text (Id = 102006)
		-- TODO: Set Local Text (Id = 102006)
	elseif Mail_Type == 4 then
		-- Selection 4: (待补充)
		-- TODO: Set Local Text
	else
		-- Default: (待补充)
		-- TODO: Set Local Text
	end
	
	-- 设置标题文本（TextBlock_3 是标题控件）
	if detailPanel.TextBlock_3 then
		detailPanel.TextBlock_3:SetText(TruncateText(Mail_Title, 20))
	end

	-- TextBlock_Title 默认显示"系统邮件"，UI上已固定，无需代码设置
	
	-- 2. 类型转换为 GameFrontendHUD (通过 Get Owning Frontend HUD 获取)
	-- 3. Set Game Frontend HUD - 目标是 MailItemDetail_UIBP.UTRichTextBlockContent
	-- 4. Set Game Frontend HUD - 目标是 MailItemDetail_UIBP.UTRichTextBlockSingleLine
	-- TODO: 获取 GameFrontendHUD 并设置富文本控件
	-- local FrontendHUD = self:GetOwningFrontendHUD()  -- 需要确认API
	-- if FrontendHUD then
	--     if detailPanel.UTRichTextBlockContent and detailPanel.UTRichTextBlockContent.SetGameFrontendHUD then
	--         detailPanel.UTRichTextBlockContent:SetGameFrontendHUD(FrontendHUD)
	--     end
	--     if detailPanel.UTRichTextBlockSingleLine and detailPanel.UTRichTextBlockSingleLine.SetGameFrontendHUD then
	--         detailPanel.UTRichTextBlockSingleLine:SetGameFrontendHUD(FrontendHUD)
	--     end
	-- end
	
	-- 设置富文本内容
	local contentText = TruncateText(tostring(Mail_Content or ""), 500)
	
	-- 1. Set Text - 目标是 MailItemDetail_UIBP.UTRichTextBlockContent
	if detailPanel.UTRichTextBlockContent then
		if detailPanel.UTRichTextBlockContent.SetText then
			detailPanel.UTRichTextBlockContent:SetText(contentText)
		end
	end
	
	-- 2. Set Text - 目标是 MailItemDetail_UIBP.UTRichTextBlockSingleLine
	if detailPanel.UTRichTextBlockSingleLine then
		if detailPanel.UTRichTextBlockSingleLine.SetText then
			detailPanel.UTRichTextBlockSingleLine:SetText(contentText)
		end
	end
	
	-- 根据条件设置可见性
	local bUseMultiLine = true
	
	if bUseMultiLine then
		-- 条件为真: 使用多行文本
		-- UTRichTextBlockContent 的父容器 → SelfHitTestInvisible
		if detailPanel.UTRichTextBlockContent then
			detailPanel.UTRichTextBlockContent:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
		end
		-- SingleLineTextRoot → Collapsed
		if detailPanel.SingleLineTextRoot then
			detailPanel.SingleLineTextRoot:SetVisibility(ESlateVisibility.Collapsed)
		end
	else
		-- 条件为假: 使用单行文本
		-- UTRichTextBlockContent → Collapsed
		if detailPanel.UTRichTextBlockContent then
			detailPanel.UTRichTextBlockContent:SetVisibility(ESlateVisibility.Collapsed)
		end
		-- SingleLineTextRoot → SelfHitTestInvisible
		if detailPanel.SingleLineTextRoot then
			detailPanel.SingleLineTextRoot:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
		end
	end
	
	-- 附件和按钮可见性
	-- 调用 UpdateAtt 更新附件显示
	self:UpdateAtt(MailInfo)
	
	-- 2. 第一个分支: BP_ARRAY_Mail_Attach_List 数组长度是否大于0
	local hasAttach = (#BP_ARRAY_Mail_Attach_List > 0)
	
	-- 3. 第二个分支: Mail_Attachtag 布尔值 (附件是否已领取)
	local attachReceived = Mail_Attachtag
	
	if hasAttach then
		-- 有附件：显示附件描述文本
		if detailPanel.TextBlock_AttachDesc2 then
			detailPanel.TextBlock_AttachDesc2:SetVisibility(ESlateVisibility.Visible)
		end
		-- 有附件时不显示查看按钮
		if detailPanel.Button_View then
			detailPanel.Button_View:SetVisibility(ESlateVisibility.Collapsed)
		end
		if attachReceived then
			-- 附件已领取
			-- Button_Recv → Hidden
			if detailPanel.Button_Recv then
				detailPanel.Button_Recv:SetVisibility(ESlateVisibility.Hidden)
			end
			-- Button_Delete → Visible
			if detailPanel.Button_Delete then
				detailPanel.Button_Delete:SetVisibility(ESlateVisibility.Visible)
			end
		else
			-- 附件未领取
			-- Button_Recv → Visible
			if detailPanel.Button_Recv then
				detailPanel.Button_Recv:SetVisibility(ESlateVisibility.Visible)
			end
			-- Button_Delete → Hidden
			if detailPanel.Button_Delete then
				detailPanel.Button_Delete:SetVisibility(ESlateVisibility.Hidden)
			end
		end
	else
		-- 无附件：隐藏附件描述文本
		if detailPanel.TextBlock_AttachDesc2 then
			detailPanel.TextBlock_AttachDesc2:SetVisibility(ESlateVisibility.Collapsed)
		end
		-- Button_Recv → Hidden
		if detailPanel.Button_Recv then
			detailPanel.Button_Recv:SetVisibility(ESlateVisibility.Hidden)
		end
		-- Button_Delete → Visible
		if detailPanel.Button_Delete then
			detailPanel.Button_Delete:SetVisibility(ESlateVisibility.Visible)
		end
	end
	
	-- 设置领取按钮文本
	-- 获取 TextBlock_Recv 控件
	local textBlockRecv = detailPanel.TextBlock_Recv
	
	-- 2. 调用 IsPresentedCoin 函数判断是否是赠送金币类型
	local bIsPresentedCoin = self:IsPresentedCoin(MailInfo)
	
	-- 3. 根据判断结果设置本地化文本
	if bIsPresentedCoin then
		-- 真分支: SetLocalText(Id=102021)
		self:SetLocalText(102021, textBlockRecv)
	else
		-- 假分支: SetLocalText(Id=102025)
		self:SetLocalText(102025, textBlockRecv)
	end
	
	-- 根据邮件类型设置按钮可见性
	if Mail_Type == 3 then
		-- 真分支: 消息中心类型邮件
		-- 开启整型 (Switch on Mail_Msgcenter_Btntype)
		if Mail_Msgcenter_Btntype == 1 then
			-- Selection 1:
			-- Button_View → Visible
			if detailPanel.Button_View then
				detailPanel.Button_View:SetVisibility(ESlateVisibility.Visible)
			end
			-- Button_Recv → Visible
			if detailPanel.Button_Recv then
				detailPanel.Button_Recv:SetVisibility(ESlateVisibility.Visible)
			end
			-- Button_Delete → Visible
			if detailPanel.Button_Delete then
				detailPanel.Button_Delete:SetVisibility(ESlateVisibility.Visible)
			end
			-- SetText: Text_Block_View 设置为 Mail_Msgcenter_Btntext
			if detailPanel.Text_Block_View then
				local btnText = tostring(Mail_Msgcenter_Btntext or "")
				detailPanel.Text_Block_View:SetText(btnText)
			end
		elseif Mail_Msgcenter_Btntype == 2 then
			-- Selection 2:
			-- Button_View → Visible
			if detailPanel.Button_View then
				detailPanel.Button_View:SetVisibility(ESlateVisibility.Visible)
			end
			-- Button_Recv → Collapsed
			if detailPanel.Button_Recv then
				detailPanel.Button_Recv:SetVisibility(ESlateVisibility.Collapsed)
			end
			-- Button_Delete → Visible
			if detailPanel.Button_Delete then
				detailPanel.Button_Delete:SetVisibility(ESlateVisibility.Visible)
			end
			-- SetText: Text_Block_View 设置为 Mail_Msgcenter_Btntext
			if detailPanel.Text_Block_View then
				local btnText = tostring(Mail_Msgcenter_Btntext or "")
				detailPanel.Text_Block_View:SetText(btnText)
			end
		elseif Mail_Msgcenter_Btntype == 3 then
			-- Selection 3:
			-- Button_View → Visible
			if detailPanel.Button_View then
				detailPanel.Button_View:SetVisibility(ESlateVisibility.Visible)
			end
			-- Button_Recv → Collapsed
			if detailPanel.Button_Recv then
				detailPanel.Button_Recv:SetVisibility(ESlateVisibility.Collapsed)
			end
			-- Button_Delete → Visible
			if detailPanel.Button_Delete then
				detailPanel.Button_Delete:SetVisibility(ESlateVisibility.Visible)
			end
			-- SetText: Text_Block_View 设置为 Mail_Msgcenter_Btntext
			if detailPanel.Text_Block_View then
				local btnText = tostring(Mail_Msgcenter_Btntext or "")
				detailPanel.Text_Block_View:SetText(btnText)
			end
		else
			-- Default:
			-- Button_View → Collapsed
			if detailPanel.Button_View then
				detailPanel.Button_View:SetVisibility(ESlateVisibility.Collapsed)
			end
			-- Button_Recv → Collapsed
			if detailPanel.Button_Recv then
				detailPanel.Button_Recv:SetVisibility(ESlateVisibility.Collapsed)
			end
			-- Button_Delete → Visible
			if detailPanel.Button_Delete then
				detailPanel.Button_Delete:SetVisibility(ESlateVisibility.Visible)
			end
		end
	else
		-- 假分支: 非消息中心类型邮件（Mail_Type != 3）
		-- Button_View 不需要显示
		if detailPanel.Button_View then
			detailPanel.Button_View:SetVisibility(ESlateVisibility.Collapsed)
		end
		-- Button_Recv 和 Button_Delete 已在上方 hasAttach 分支中正确设置，此处不再覆盖
	end
	
	-- 根据邮件类型设置发送者信息可见性
	-- Mail_Type: 1=系统邮件, 2=好友邮件, 3=消息中心, 4=礼物邮件
	local bShowSenderInfo = (Mail_Type == 4) or (Mail_Type == 1) or (Mail_Type == 2)
	
	if bShowSenderInfo then
		-- 真分支: 显示发送者信息
		-- TextBlock_name → SelfHitTestInvisible
		if detailPanel.TextBlock_name then
			detailPanel.TextBlock_name:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
		end
		-- Image_Head_Portrait → Collapsed
		if detailPanel.Image_Head_Portrait then
			detailPanel.Image_Head_Portrait:SetVisibility(ESlateVisibility.Collapsed)
		end
		
		-- 设置发送者名称 (Mail_Sendername)
		if detailPanel.TextBlock_name then
			detailPanel.TextBlock_name:SetText(tostring(Mail_Sendername or ""))
		end
		
		-- 3. 设置头像贴图 (类型转换为 Texture2D -> Set Brush from Texture)
		-- TODO: 加载头像贴图并设置
		-- local texture = UE.LoadObject(Mail_GM_Profile)  -- Mail_GM_Profile 可能是贴图路径
		-- if texture and detailPanel.Image_Head_Portrait then
		--     detailPanel.Image_Head_Portrait:SetBrushFromTexture(texture, false)
		-- end
	else
		-- 假分支: 隐藏发送者信息
		-- TextBlock_name → Collapsed
		if detailPanel.TextBlock_name then
			detailPanel.TextBlock_name:SetVisibility(ESlateVisibility.Collapsed)
		end
		-- Image_Head_Portrait → Collapsed
		if detailPanel.Image_Head_Portrait then
			detailPanel.Image_Head_Portrait:SetVisibility(ESlateVisibility.Collapsed)
		end
	end
	
	-- 根据 Mail_Sys_Id 设置 New_Button_Bug 可见性
	local bShowBugButton = (Mail_Sys_Id == 15)
	
	-- 2. 获取 New_Button_Bug 控件
	local newButtonBug = detailPanel.New_Button_Bug
	
	if newButtonBug then
		if bShowBugButton then
			-- 真分支: 显示 Bug 反馈按钮
			newButtonBug:SetVisibility(ESlateVisibility.Visible)
		else
			-- 假分支: 隐藏 Bug 反馈按钮
			newButtonBug:SetVisibility(ESlateVisibility.Collapsed)
		end
	end
	
	--============================================================
	-- ShowMailDetail 函数完成
	--============================================================
end

--- 根据按钮类型更新详情面板按钮可见性
---@param detailPanel any 邮件详情面板控件
---@param btnType number 按钮类型 (Mail_Msgcenter_Btntype)
---@param mailInfo table 邮件信息
function Mail_BP:UpdateDetailButtonsByBtnType(detailPanel, btnType, mailInfo)
	if not detailPanel then
		return
	end
	
	-- 默认隐藏所有可选按钮
	local buttonConfigs = {
		Button_Recv = false,
		Button_Delete = false,
		Button_View = false,
		Button_Go = false,
		New_Button_Go = false,
		Button_Bug = false,
	}
	
	-- 根据 btnType Switch 处理 (0-7分支)
	if btnType == 0 then
		-- Selection 0: 默认 - 显示删除按钮
		buttonConfigs.Button_Delete = true
	elseif btnType == 1 then
		-- Selection 1: 显示领取和删除
		buttonConfigs.Button_Recv = true
		buttonConfigs.Button_Delete = true
	elseif btnType == 2 then
		-- Selection 2: 显示查看按钮
		buttonConfigs.Button_View = true
		buttonConfigs.Button_Delete = true
	elseif btnType == 3 then
		-- Selection 3: 显示跳转按钮
		buttonConfigs.Button_Go = true
		buttonConfigs.Button_Delete = true
	elseif btnType == 4 then
		-- Selection 4: 显示新跳转按钮
		buttonConfigs.New_Button_Go = true
		buttonConfigs.Button_Delete = true
	elseif btnType == 5 then
		-- Selection 5: 
		buttonConfigs.Button_Delete = true
	elseif btnType == 6 then
		-- Selection 6: 
		buttonConfigs.Button_Delete = true
	elseif btnType == 7 then
		-- Selection 7: 
		buttonConfigs.Button_Delete = true
	else
		-- Default: 显示删除按钮
		buttonConfigs.Button_Delete = true
	end
	
	-- 应用按钮配置
	for btnName, bVisible in pairs(buttonConfigs) do
		local button = detailPanel[btnName]
		if button then
			button:SetVisibility(bVisible and ESlateVisibility.Visible or ESlateVisibility.Collapsed)
		end
	end
	
	-- 设置领取按钮文本 (TextBlock_Recv)
	if detailPanel.TextBlock_Recv then
		-- TODO: 根据邮件类型设置本地化文本
		-- Set Local Text (Id = 102021 或 102025 等)
	end
end

--- 更新附件信息
---@param mailInfo table 邮件信息
	function Mail_BP:UpdateAtt(mailInfo)
	if not mailInfo then
		return
	end
	
	if not self.Mail_UIBP or not self.Mail_UIBP.MailItemDetail_UIBP then
		return
	end
	
	local detailPanel = self.Mail_UIBP.MailItemDetail_UIBP
	local attachList = mailInfo.BP_ARRAY_Mail_Attach_List or {}
	local hasAttach = #attachList > 0

	-- 调试日志：打印详情页拿到的附件列表
	ugcprint(string.format("[Mail_BP:UpdateAtt] mailId=%s attachCount=%d isReceived=%s",
		tostring(mailInfo.Mail_Id or mailInfo.ID), #attachList, tostring(mailInfo.Mail_Attachtag)))
	for i, att in ipairs(attachList) do
		ugcprint(string.format("[Mail_BP:UpdateAtt]   attach[%d]: ItemID=%s Count=%s", i, tostring(att.ItemID), tostring(att.Count)))
	end
	
	-- 附件描述文本可见性
	if detailPanel.TextBlock_Attach_Desc_1 then
		detailPanel.TextBlock_Attach_Desc_1:SetVisibility(hasAttach and ESlateVisibility.Visible or ESlateVisibility.Collapsed)
	end
	
	-- 附件列表容器可见性 (Horizontal Box List)
	if detailPanel.Horizontal_Box_List then
		detailPanel.Horizontal_Box_List:SetVisibility(hasAttach and ESlateVisibility.Visible or ESlateVisibility.Collapsed)
	end
	
	-- 驱动 ReuseList2 显示附件物品图标列表
	if detailPanel.InitUI then
		detailPanel:InitUI(attachList, mailInfo.Mail_Attachtag)
	end
end

--- 更新领取按钮可见性
---@param detailPanel any 详情面板
---@param hasAttach boolean 是否有附件
---@param attachReceived boolean 附件是否已领取
---@param attachList table 附件列表
function Mail_BP:UpdateRecvButtonVisibility(detailPanel, hasAttach, attachReceived, attachList)
	if not detailPanel then
		return
	end
	
	-- 领取按钮：有附件 且 附件未领取 时显示
	local bShowRecv = hasAttach and (not attachReceived) and (#attachList > 0)
	
	if detailPanel.Button_Recv then
		detailPanel.Button_Recv:SetVisibility(bShowRecv and ESlateVisibility.Visible or ESlateVisibility.Collapsed)
	end
end

--- 更新删除按钮可见性
---@param detailPanel any 详情面板
---@param hasAttach boolean 是否有附件
---@param attachReceived boolean 附件是否已领取
function Mail_BP:UpdateDeleteButtonVisibility(detailPanel, hasAttach, attachReceived)
	if not detailPanel then
		return
	end
	
	-- 删除按钮：无附件 或 附件已领取 时显示
	local bShowDelete = (not hasAttach) or attachReceived
	
	if detailPanel.Button_Delete then
		detailPanel.Button_Delete:SetVisibility(bShowDelete and ESlateVisibility.Visible or ESlateVisibility.Collapsed)
	end
end

--- 更新查看/跳转按钮可见性
---@param detailPanel any 详情面板
---@param goLink string 跳转链接
---@param btnType number 按钮类型
function Mail_BP:UpdateViewGoButtonVisibility(detailPanel, goLink, btnType)
	if not detailPanel then
		return
	end
	
	-- 有跳转链接时显示跳转按钮
	local bHasGoLink = goLink and goLink ~= ""
	
	if detailPanel.Button_View then
		local bShowView = (btnType == 2)
		detailPanel.Button_View:SetVisibility(bShowView and ESlateVisibility.Visible or ESlateVisibility.Collapsed)
	end
	
	if detailPanel.Button_Go then
		local bShowGo = (btnType == 3) and bHasGoLink
		detailPanel.Button_Go:SetVisibility(bShowGo and ESlateVisibility.Visible or ESlateVisibility.Collapsed)
	end
	
	if detailPanel.New_Button_Go then
		local bShowNewGo = (btnType == 4) and bHasGoLink
		detailPanel.New_Button_Go:SetVisibility(bShowNewGo and ESlateVisibility.Visible or ESlateVisibility.Collapsed)
	end
end

--- 播放选中按钮音效
function Mail_BP:PlaySoundSelectButton()
	-- TODO: 播放选中音效
	-- Play Sound Select Button
end

--- 播放Tab按钮音效
function Mail_BP:PlaySoundTabButton()
	-- TODO: 播放Tab按钮音效
	-- Play Sound Tab Button
end

--- 播放点击按钮音效
function Mail_BP:PlaySoundClickButton()
	-- TODO: 播放点击按钮音效
	-- Play Sound Click Button
end

--============================================================
-- 自定义事件（UGC 环境暂不支持，已注释）
--============================================================

--- 点击头像事件（UGC 暂不支持）
---@param GID string
function Mail_BP:OnClickHead(GID)
	-- UGC 环境不支持查看玩家信息，暂时注释
	-- self.BP_Mail_Click_Head_UID = GID
	ugcprint("[Mail_BP] OnClickHead: UGC not supported, GID=" .. tostring(GID))
end

--- 点击邀请事件（UGC 暂不支持）
---@param Uid string
function Mail_BP:OnClickInvite(Uid)
	-- UGC 环境不支持邀请功能，暂时注释
	ugcprint("[Mail_BP] OnClickInvite: UGC not supported, Uid=" .. tostring(Uid))
end

--- 点击申请/加入事件（UGC 暂不支持）
---@param Uid string
function Mail_BP:OnClickApply(Uid)
	-- UGC 环境不支持申请功能，暂时注释
	ugcprint("[Mail_BP] OnClickApply: UGC not supported, Uid=" .. tostring(Uid))
end

--- 邀请超时事件（UGC 暂不支持）
---@param Uid string
function Mail_BP:OnInviteTimeOver(Uid)
	-- UGC 环境不支持邀请功能，暂时注释
	ugcprint("[Mail_BP] OnInviteTimeOver: UGC not supported, Uid=" .. tostring(Uid))
end

--- 【转发】供 MailListItem_UIBP.OnClickedInvite 回调使用
function Mail_BP:OnItemInviteClicked(uid)
	self:OnClickInvite(uid)
end

--- 【转发】供 MailListItem_UIBP.OnInviteTimeOver 回调使用
function Mail_BP:OnItemInviteTimerOver(uid)
	self:OnInviteTimeOver(uid)
end

--- 设置备注名事件（UGC 暂不支持）
---@param Uid string
function Mail_BP:OnSetRemarkName(Uid)
	-- UGC 环境不支持备注功能，暂时注释
	ugcprint("[Mail_BP] OnSetRemarkName: UGC not supported, Uid=" .. tostring(Uid))
end

--============================================================
-- 辅助函数
--============================================================

--- 隐藏邮件详情
function Mail_BP:HideMailDetail()
	if self.Mail_UIBP and self.Mail_UIBP.MailItemDetail_UIBP then
		self.Mail_UIBP.MailItemDetail_UIBP:SetVisibility(ESlateVisibility.Hidden)
	end
end

--- 隐藏IDIP成功邮件（UGC 暂不支持）
function Mail_BP:HideIDIPSuccessMail()
	-- UGC 环境不支持 IDIP 邮件系统，此函数暂时为空
	ugcprint("[Mail_BP] HideIDIPSuccessMail: UGC not supported")
end

--- 设置本地化文本
---@param Id number 本地化文本ID (Row Name)
---@param TextWidget any 文本控件
function Mail_BP:SetLocalText(Id, TextWidget)
	if not TextWidget then
		return
	end
	
	-- 从 LocalizeRes 数据表格获取行
	-- TODO: 需要定义 LocalizeRes 数据表格
	-- 数据表格结构: BP_STRUCT_LocalizeRes_type { Text_Value, Text_Id }
	local LocalizeResTable = self.LocalizeRes  -- 数据表格引用，需要后期定义
	if not LocalizeResTable then
		-- 临时回退：使用硬编码映射表
		local localTextMap = {
			[102004] = "系统邮件",
			[102005] = "好友邮件",
			[102006] = "消息中心",
			[102016] = "全部已读",
			[102017] = "全部删除",
			[102018] = "领取全部",
			[102019] = "删除",
			[102020] = "删除邮件",
			[102021] = "领取",
			[102022] = "发件人",
			[102023] = "正文",
			[102024] = "附件说明",
			[102025] = "领取附件",
		}
		local text = localTextMap[Id] or ""
		if TextWidget.SetText then
			TextWidget:SetText(text)
		end
		return
	end
	
	-- 获得数据表格行 LocalizeRes
	-- Row Name = Id (转为字符串作为行名)
	local rowName = tostring(Id)
	local rowData = LocalizeResTable[rowName]
	
	if rowData then
		-- 中断 BP_STRUCT_LocalizeRes_type 获取 Text_Value
		local textValue = rowData.Text_Value or ""
		
		-- ToText(string) -> 设置到 TextWidget
		if TextWidget.SetText then
			TextWidget:SetText(textValue)
		end
	end
end

--- 更新本地化文本 (序列6)
function Mail_BP:UpdateLocalText()
	-- 更新UI中的本地化文本
	if not self.Mail_UIBP then
		return
	end
	
	--============================================================
	-- 从 Mail_UIBP 获取 TextBlock 并设置本地化文本
	--============================================================
	-- TextBlockSys -> 102004
	if self.Mail_UIBP.TextBlockSys then
		self:SetLocalText(102004, self.Mail_UIBP.TextBlockSys)
	end
	
	-- TextBlock7 -> 102016
	if self.Mail_UIBP.TextBlock7 then
		self:SetLocalText(102016, self.Mail_UIBP.TextBlock7)
	end
	
	-- TextBlock6 -> 102017
	if self.Mail_UIBP.TextBlock6 then
		self:SetLocalText(102017, self.Mail_UIBP.TextBlock6)
	end
	
	-- TextBlock4 -> 102018
	if self.Mail_UIBP.TextBlock4 then
		self:SetLocalText(102018, self.Mail_UIBP.TextBlock4)
	end
	
	--============================================================
	-- 从 Mail_UIBP.MailItemDetail_UIBP 获取 TextBlock 并设置本地化文本
	--============================================================
	local mailItemDetail = self.Mail_UIBP.MailItemDetail_UIBP
	if mailItemDetail then
		-- TextBlock4 -> 102018
		if mailItemDetail.TextBlock4 then
			self:SetLocalText(102018, mailItemDetail.TextBlock4)
		end
		
		-- TextBlock5 -> 102019
		if mailItemDetail.TextBlock5 then
			self:SetLocalText(102019, mailItemDetail.TextBlock5)
		end
		
		-- TextBlock1 -> 102022
		if mailItemDetail.TextBlock1 then
			self:SetLocalText(102022, mailItemDetail.TextBlock1)
		end
		
		-- TextBlock2 -> 102023
		if mailItemDetail.TextBlock2 then
			self:SetLocalText(102023, mailItemDetail.TextBlock2)
		end
		
		-- TextBlockDel -> 102020
		if mailItemDetail.TextBlockDel then
			self:SetLocalText(102020, mailItemDetail.TextBlockDel)
		end
		
		-- TextBlockAttachDesc2 -> 102024
		if mailItemDetail.TextBlockAttachDesc2 then
			self:SetLocalText(102024, mailItemDetail.TextBlockAttachDesc2)
		end
	end
end

--- 更新邮件数量显示
function Mail_BP:UpdateMailNum()
	if not self.Mail_UIBP then
		return
	end
	
	-- 从组件获取邮件数量
	-- TODO: 原本从 ThisBP 获取: self.ThisBP.MailCount, self.ThisBP.MailMaxCount
	local component = self:GetMailboxComponent()
	local mailCount = 0
	local mailMaxCount = 100  -- 默认最大100封
	
	if component and component.local_mail_list then
		mailCount = #component.local_mail_list
	else
		-- 从缓存获取
		local mailList = self._currentMailList or {}
		mailCount = #mailList
	end
	
	-- 获取控件
	local textBlockEmptyTips = self.Mail_UIBP.Text_Block_Empty_Tips
	local emptyPanel = self.Mail_UIBP.Empty
	local textBlockTotalCount = self.Mail_UIBP.MailNumText
	
	--============================================================
	-- 分支1: 判断邮件数量是否为0
	--============================================================
	if mailCount == 0 then
		-- 真分支: 邮件数为0，显示空提示
		if textBlockEmptyTips then
			textBlockEmptyTips:SetVisibility(ESlateVisibility.Visible)
		end
		if emptyPanel then
			emptyPanel:SetVisibility(ESlateVisibility.HitTestInvisible)
		end
		-- 调用 SetMailEmptyTips
		self:SetMailEmptyTips()
	else
		-- 假分支: 有邮件，隐藏空提示
		if emptyPanel then
			emptyPanel:SetVisibility(ESlateVisibility.Hidden)
		end
		if textBlockEmptyTips then
			textBlockEmptyTips:SetVisibility(ESlateVisibility.Hidden)
		end
	end
	
	--============================================================
	-- 格式化文本: {n}/{nmax}
	--============================================================
	local formattedText = string.format("%d/%d", mailCount, mailMaxCount)
	if textBlockTotalCount and textBlockTotalCount.SetText then
		textBlockTotalCount:SetText(formattedText)
	end
	
	--============================================================
	-- 分支2: 判断邮件是否已满，设置文本颜色
	--============================================================
	if textBlockTotalCount and textBlockTotalCount.SetColorAndOpacity and UE and UE.FLinearColor then
		if mailCount >= mailMaxCount then
			-- 真分支: 邮件已满，设置为偏蓝/紫色 RGB(106, 106, 255)
			local fullColor = UE.FLinearColor(106/255, 106/255, 1.0, 1.0)
			textBlockTotalCount:SetColorAndOpacity(fullColor)
		else
			-- 假分支: 邮件未满，设置为白色 RGB(255, 255, 255)
			local normalColor = UE.FLinearColor(1.0, 1.0, 1.0, 1.0)
			textBlockTotalCount:SetColorAndOpacity(normalColor)
		end
	end
end

--- 设置邮件空提示文本
--- 根据当前筛选类型显示不同的空提示
function Mail_BP:SetMailEmptyTips()
	if not self.Mail_UIBP then
		return
	end
	
	local textBlock = self.Mail_UIBP.Text_Block_Empty_Tips
	if not textBlock then
		return
	end
	
	-- TODO: 原本从 ThisBP 获取: self.ThisBP.Mail_Filter_Type
	local localizeId = 102033  -- 已删除 notice 筛选类型（2026.06.23）
	
	-- GetLocalizeString 并设置文本
	-- TODO: 需要确认获取本地化字符串的 API
	local localizedText = ""
	if UGCUISystem and UGCUISystem.GetLocalizeString then
		localizedText = UGCUISystem.GetLocalizeString(localizeId) or ""
	elseif GetLocalizeString then
		localizedText = GetLocalizeString(localizeId) or ""
	end
	
	textBlock:SetText(tostring(localizedText))
end

--- 更新标签按钮状态
--- 根据当前邮件筛选类型，更新所有标签按钮的选中/未选中状态
function Mail_BP:UpdateTabBtn()
	if not self.Mail_UIBP then
		return
	end
	
	-- 获取当前邮件筛选类型
	-- TODO: 原本从 ThisBP 获取: self.ThisBP.Mail_Filter_Type
	local filterType = self.Mail_Filter_Type or ""
	
	-- 只保留系统邮件页签，始终保持选中状态
	if self.Mail_UIBP.EnableTabButton then
		self.Mail_UIBP:EnableTabButton(true, "Sys")
	end
end

--============================================================
-- 邮件列表项数据设置函数
--============================================================

--- 设置邮件列表项的标题
---@param item userdata 邮件列表项控件
---@param title string 标题字符串
function Mail_BP:SetMailItemDataTitle(item, title)
	if not item then
		ugcprint("[Mail_BP] SetMailItemDataTitle: item is nil")
		return
	end
	
	local textBlockTitle = item.TextBlockTitle
	ugcprint("[Mail_BP] SetMailItemDataTitle: title=" .. tostring(title) .. ", TextBlockTitle=" .. tostring(textBlockTitle))
	if textBlockTitle and textBlockTitle.SetText then
		local titleStr = TruncateText(tostring(title or ""), 20)
		textBlockTitle:SetText(titleStr)
		ugcprint("[Mail_BP] SetMailItemDataTitle: SetText called successfully")
	else
		ugcprint("[Mail_BP] SetMailItemDataTitle: TextBlockTitle not found or SetText not available")
	end
end

--- 计算"XX前"显示文本
--- 委托给 UGCMailboxComponent 组件层的 CalcSendTimeText 方法
--- 如果组件不可用则在 UI 层本地计算（兼容 fallback）
---@param sendTimeRaw number|string|nil 原始发送时间戳（Unix 秒）或已格式化字符串
---@return string 显示文本
function Mail_BP:CalcSendTimeText(sendTimeRaw)
	-- 优先使用组件层的计算方法
	local component = self:GetMailboxComponent()
	if component and component.CalcSendTimeText then
		return component:CalcSendTimeText(sendTimeRaw)
	end
	
	-- Fallback：组件不可用时本地计算
	if type(sendTimeRaw) == "number" and sendTimeRaw > 0 then
		local current_time = UGCGameSystem and UGCGameSystem.GetServerTimeSec and UGCGameSystem.GetServerTimeSec() or os.time()
		local diff_seconds = current_time - sendTimeRaw
		
		if diff_seconds < 0 then
			diff_seconds = 0
		end
		
		if diff_seconds < 60 then
			local secs = math.max(1, math.floor(diff_seconds))
			return string.format("%d秒前", secs)
		elseif diff_seconds < 3600 then
			return string.format("%d分钟前", math.floor(diff_seconds / 60))
		elseif diff_seconds < 86400 then
			return string.format("%d小时前", math.floor(diff_seconds / 3600))
		else
			return string.format("%d天前", math.floor(diff_seconds / 86400))
		end
	elseif type(sendTimeRaw) == "string" and sendTimeRaw ~= "" then
		return tostring(sendTimeRaw)
	end
	return ""
end

--- 计算"剩余XX"显示文本
--- 委托给 UGCMailboxComponent 组件层的 CalcLeftTimeText 方法
---@param expireTimeRaw number|string|nil 原始过期时间戳（Unix 秒）或已格式化字符串
---@return string 显示文本
function Mail_BP:CalcLeftTimeText(expireTimeRaw)
	-- 优先使用组件层的计算方法
	local component = self:GetMailboxComponent()
	if component and component.CalcLeftTimeText then
		return component:CalcLeftTimeText(expireTimeRaw)
	end
	
	-- Fallback：组件不可用时本地计算
	if type(expireTimeRaw) == "number" and expireTimeRaw > 0 then
		local current_time = UGCGameSystem and UGCGameSystem.GetServerTimeSec and UGCGameSystem.GetServerTimeSec() or os.time()
		local remaining_seconds = expireTimeRaw - current_time
		
		if remaining_seconds <= 0 then
			return "已过期"
		elseif remaining_seconds < 3600 then
			local minutes = math.ceil(remaining_seconds / 60)
			return string.format("剩余%d分钟", minutes)
		elseif remaining_seconds < 86400 then
			local hours = math.ceil(remaining_seconds / 3600)
			return string.format("剩余%d小时", hours)
		else
			-- >= 24 小时：按零点切天计算天数
			local today = os.date("*t", current_time)
			local tomorrow_midnight = os.time({
				year = today.year, month = today.month, day = today.day + 1,
				hour = 0, min = 0, sec = 0
			})
			local seconds_after_midnight = expireTimeRaw - tomorrow_midnight
			if seconds_after_midnight <= 0 then
				local hours = math.ceil(remaining_seconds / 3600)
				return string.format("剩余%d小时", hours)
			else
				local days_from_today_midnight = math.ceil(seconds_after_midnight / 86400)
				return string.format("剩余%d天", days_from_today_midnight)
			end
		end
	elseif type(expireTimeRaw) == "string" and expireTimeRaw ~= "" then
		return "剩余" .. tostring(expireTimeRaw)
	end
	return ""
end

--- 设置邮件列表项的剩余时间
--- 从缓存的 _Mail_Lefttime_Text 读取显示文本（在 RefreshUI 时已预计算）
--- 若无缓存则回退实时计算
---@param item userdata 邮件列表项控件
---@param expireTimeRaw number|string|nil 原始过期时间戳或已缓存的显示字符串
---@param cachedText string|nil 预计算好的显示字符串（可选）
function Mail_BP:SetMailItemDataLeftTime(item, expireTimeRaw, cachedText)
	if not item then
		return
	end
	
	local displayText = cachedText or self:CalcLeftTimeText(expireTimeRaw)
	
	local textBlockLeftTime = item.TextBlockLeftTime
	if textBlockLeftTime and textBlockLeftTime.SetText then
		textBlockLeftTime:SetText(displayText)
	end
end

--- 设置邮件列表项的时间
--- 从缓存的 _Mail_Time_Text 读取显示文本（在 RefreshUI 时已预计算）
--- 若无缓存则回退实时计算
---@param item userdata 邮件列表项控件
---@param sendTimeRaw number|string|nil 原始发送时间戳或已格式化字符串
---@param cachedText string|nil 预计算好的显示字符串（可选）
function Mail_BP:SetMailItemDataTime(item, sendTimeRaw, cachedText)
	if not item then
		return
	end
	
	local displayText = cachedText or self:CalcSendTimeText(sendTimeRaw)
	
	local textBlockTime = item.TextBlockTime
	if textBlockTime and textBlockTime.SetText then
		textBlockTime:SetText(displayText)
	end
end

--- 附件列表子项创建回调
---@param Widget userdata 子项控件
---@param Idx number 索引（从0开始）
--- 设置邮件列表项的附件显示
---@param item userdata 邮件列表项控件
---@param data table BP_STRUCT_MailInfo 结构体
function Mail_BP:SetMailItemDataAttach(item, data)
	if not item or not data then
		ugcprint("[Mail_BP:SetMailItemDataAttach] item or data is nil, item=" .. tostring(item) .. " data=" .. tostring(data))
		return
	end
	
	-- 获取控件
	local image50 = item.Image_50
	local textBlockAttNum = item.TextBlockAttNum
	ugcprint("[Mail_BP:SetMailItemDataAttach] image50=" .. tostring(image50) .. " textBlockAttNum=" .. tostring(textBlockAttNum))
	
	-- 分支条件: NOT(Mail_ReadFlag) AND (LENGTH(BP_ARRAY_Mail_Attach_List) > 0)
	-- 即: 邮件未读 且 有附件
	local mailReadFlag = data.Mail_ReadFlag or false
	local attachList = data.BP_ARRAY_Mail_Attach_List or {}
	local attachCount = #attachList
	ugcprint("[Mail_BP:SetMailItemDataAttach] mailReadFlag=" .. tostring(mailReadFlag) .. " attachCount=" .. tostring(attachCount) .. " Mail_Withattach=" .. tostring(data.Mail_Withattach))
	
	-- 打印附件列表内容
	for i, att in ipairs(attachList) do
		ugcprint("[Mail_BP:SetMailItemDataAttach] attachList[" .. i .. "]=" .. tostring(att) .. " ItemID=" .. tostring(att.ItemID) .. " Count=" .. tostring(att.Count))
	end
	
	local showAttach = (not mailReadFlag) and (attachCount > 0)
	ugcprint("[Mail_BP:SetMailItemDataAttach] showAttach=" .. tostring(showAttach))
	
	if showAttach then
		-- 真分支: 有未读附件，显示附件图标和数量
		if image50 then
			image50:SetVisibility(ESlateVisibility.Visible)
			ugcprint("[Mail_BP:SetMailItemDataAttach] image50 SetVisibility Visible OK")
		else
			ugcprint("[Mail_BP:SetMailItemDataAttach] image50 is nil, cannot SetVisibility")
		end
		if textBlockAttNum then
			textBlockAttNum:SetVisibility(ESlateVisibility.Visible)
			textBlockAttNum:SetText(string.format("x%d", attachCount))
			ugcprint("[Mail_BP:SetMailItemDataAttach] textBlockAttNum SetText x" .. attachCount .. " OK")
		else
			ugcprint("[Mail_BP:SetMailItemDataAttach] textBlockAttNum is nil, cannot SetText")
		end

		-- 驱动 ReuseList2_EscapeList 显示附件物品图标列表（最多显示4个）
		local MAX_SHOW_COUNT = 4
		local escapeList = item.ReuseList2_EscapeList
		local canvasPanelSurplus = item.CanvasPanel_Surplus
		local textBlockSurplusNum = item.TextBlock_SurplusNum

		-- 超出4个时，列表只显示4个，剩余数量用 +N 标注
		local showCount = math.min(attachCount, MAX_SHOW_COUNT)
		local surplusCount = attachCount - showCount

		if escapeList then
			-- 闭包捕获附件数据，防止 self._escapeListAttachList 被后续邮件覆盖
			local capturedAttachList = attachList
			local capturedIsReceived = (data.Mail_Attachtag == true)

			-- 绑定 OnUpdateItem：列表项被复用去显示另一封邮件时也会触发，
			-- 确保附件图标跟着刷新（OnAfterNewItem 仅在新建时触发，复用会导致图标停留在上一封邮件）
			escapeList.OnUpdateItem:RemoveAll()
			escapeList.OnUpdateItem:Add(function(widget, idx)
				local idxNum = tonumber(idx) or 0
				local att = capturedAttachList and capturedAttachList[idxNum + 1]
				if att and widget and widget.InitUI then
					widget:InitUI(att.ItemID, att.Count, capturedIsReceived)
				end
			end)

			escapeList:Reload(showCount)
			ugcprint("[Mail_BP:SetMailItemDataAttach] ReuseList2_EscapeList Reload showCount=" .. showCount .. " surplusCount=" .. surplusCount)
		else
			ugcprint("[Mail_BP:SetMailItemDataAttach] ReuseList2_EscapeList is nil")
		end

		-- 超出部分显示 +N 提示
		if surplusCount > 0 then
			if canvasPanelSurplus then
				canvasPanelSurplus:SetVisibility(ESlateVisibility.Visible)
			end
			if textBlockSurplusNum then
				textBlockSurplusNum:SetText(string.format("+%d", surplusCount))
			end
		else
			if canvasPanelSurplus then
				canvasPanelSurplus:SetVisibility(ESlateVisibility.Collapsed)
			end
		end
	else
		-- 假分支: 已读或无附件，隐藏附件图标和数量
		if image50 then
			image50:SetVisibility(ESlateVisibility.Hidden)
		end
		if textBlockAttNum then
			textBlockAttNum:SetVisibility(ESlateVisibility.Hidden)
		end

		-- 清空附件图标列表，防止 Item 复用时残留其他邮件的附件图标
		local escapeList = item.ReuseList2_EscapeList
		if escapeList then
			escapeList.OnUpdateItem:RemoveAll()
			escapeList:Reload(0)
			ugcprint(string.format("[0622AAA] Mail_BP:SetMailItemDataAttach false branch: OnUpdateItem cleared, self=%s", tostring(self)))
		end

		-- 隐藏超出数量提示
		local canvasPanelSurplus = item.CanvasPanel_Surplus
		if canvasPanelSurplus then
			canvasPanelSurplus:SetVisibility(ESlateVisibility.Collapsed)
		end
	end
end

--- 初始化邮件列表项的类型显示
--- 根据邮件类型显示不同的面板（现在只支持系统邮件）
---@param item userdata MailListItem_UIBP 控件
---@param mailType number 邮件类型 (1=系统, 4=系统)
function Mail_BP:InitMailItemDataType(item, mailType)
	if not item then
		return
	end

	-- 获取系统面板控件
	local canvasPanelSystemLeft = item.CanvasPanel_System_Left
	local canvasPanelSystemRight = item.CanvasPanel_System_Right

	-- 根据类型设置可见性（已删除好友/消息中心邮件类型）
	local bIsSystem = (mailType == 1) or (mailType == 4)

	-- 设置系统面板可见性
	self:SetWidgetVisible(canvasPanelSystemLeft, bIsSystem)
	self:SetWidgetVisible(canvasPanelSystemRight, bIsSystem)
end

--- 设置邮件列表项的已读状态显示
---@param item userdata MailListItem_UIBP 控件
---@param bRead boolean 是否已读
function Mail_BP:SetMailItemDataRead(item, bRead)
	if not item then
		return
	end

	ugcprint(string.format("[Mail_BP] SetMailItemDataRead: bRead=%s, UpdateRead=%s", tostring(bRead), tostring(item.UpdateRead ~= nil)))

	-- 调用 MailListItem_UIBP 的 UpdateRead 方法（内部已处理 MailOpen/MailClose 控件）
	if item.UpdateRead then
		item:UpdateRead(bRead)
	end
end

--- 更新单个邮件项
--- 更新单个邮件项 (Update One Mail Item 事件)
--- UGC 环境暂不支持此功能
function Mail_BP:UpdateOneMailItem()
	self:RefreshUI(false)
end

--- 打开URL (Open Url 事件)
--- UGC 环境暂不支持
function Mail_BP:OpenUrl()
	-- UGC 环境暂不支持打开 URL
end

--- 显示物品提示信息 (Show Item Tip Info 事件)
---@param Bp any 蓝图对象，包含 ButtonItem
---@param St any 物品信息 (Item Info)
function Mail_BP:ShowItemTipInfo(Bp, St)
	if not Bp then
		return
	end
	
	-- 从 Bp 获取 ButtonItem
	local buttonItem = Bp.ButtonItem
	
	-- 调用 ShowItemTipsWithItemInfo
	-- TODO: ShowItemTipsWithItemInfo(Button, ItemInfo, IgnoreJump)
	-- ShowItemTipsWithItemInfo(buttonItem, St, false)
end

--- 隐藏物品提示 (Hide Item Tip 事件)
function Mail_BP:HideItemTip()
	-- 调用 JustCloseItemTips
	-- TODO: JustCloseItemTips()
end

--- 设置控件可见性 (Set Widget Visible 事件)
---@param Widget any 目标控件
---@param Visible boolean 是否可见
function Mail_BP:SetWidgetVisible(Widget, Visible)
	if not Widget then
		return
	end
	
	if Visible then
		-- 真分支: 尝试类型转换为 Button
		-- TODO: 需要 UE 的 Cast 函数
		local asButton = Widget  -- Cast<UButton>(Widget)
		local castSuccess = false  -- 类型转换是否成功
		
		if castSuccess and asButton then
			-- 转换成功: Widget 设置 Visible, AsButton 设置 SelfHitTestInvisible
			Widget:SetVisibility(ESlateVisibility.Visible)
			asButton:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
		else
			-- 转换失败: Widget 设置 Visible
			Widget:SetVisibility(ESlateVisibility.Visible)
		end
	else
		-- 假分支: Widget 设置 Collapsed
		Widget:SetVisibility(ESlateVisibility.Collapsed)
	end
end

--- 设置系统邮件项数据 (Set System Mail Item Data 事件)
---@param Item any 邮件列表项控件
---@param Data table 邮件信息 (BP_STRUCT_MailInfo)
function Mail_BP:SetSystemMailItemData(Item, Data)
	if not Item or not Data then
		return
	end
	
	
	-- 中断 BP_STRUCT_MailInfo 获取各字段并设置
	-- 1. 设置时间（使用预计算的缓存文本，避免滚动列表时重新计算）
	self:SetMailItemDataTime(Item, Data.Mail_Time, Data._Mail_Time_Text)
	
	-- 2. 设置已读状态
	self:SetMailItemDataRead(Item, Data.Mail_Readtag)
	
	-- 3. 设置标题（TextBlock_3）
	self:SetMailItemDataTitle(Item, Data.Mail_Title)

	-- 4. 设置来源（TextBlock_Title）
	local titleBlock = Item.TextBlock_Title
	if titleBlock and titleBlock.SetText then
		titleBlock:SetText(tostring(Data.Mail_Sendername or ""))
	end

	-- 5. 设置附件 (传入整个 Data)
	self:SetMailItemDataAttach(Item, Data)
	
	-- 6. 设置剩余时间（使用预计算的缓存文本，避免滚动列表时重新计算）
	self:SetMailItemDataLeftTime(Item, Data.Mail_Lefttime, Data._Mail_Lefttime_Text)
end

--- 设置好友邮件项数据 (Set Friend Mail Item Data 事件)【已删除：好友邮件功能已下线】
---@param Item any 邮件列表项控件
---@param Data table 邮件信息 (BP_STRUCT_MailInfo)
function Mail_BP:SetFriendMailItemData(Item, Data)
	-- 已删除（2026.06.23）
end

--- 设置邮件发送者数据 (Set Mail Data Sender 事件)
---@param Item any 邮件列表项控件
---@param Data table 邮件信息 (BP_STRUCT_MailInfo)
function Mail_BP:SetMailDataSender(Item, Data)
	if not Item or not Data then
		return
	end
	
	-- 从 Item 获取 Text Block Player Name 和 Common Avatar BP
	local textBlockPlayerName = Item.TextBlockPlayerName
	local commonAvatarBP = Item.CommonAvatarBP
	
	-- 中断 BP_STRUCT_MailInfo 获取发送者名称
	local senderName = Data.Mail_Sendername or ""
	
	-- 设置发送者名称文本
	if textBlockPlayerName then
		textBlockPlayerName:SetText(tostring(senderName))
	end
	
	-- 调用 Common Avatar BP 的 InitView 方法
	if commonAvatarBP then
		commonAvatarBP:InitView(
			3,                              -- Style
			Data.Mail_Sender_Uid or "",     -- Uid
			Data.Mail_Sender_Icon_Url or "", -- Icon URL
			Data.Mail_Sender_Gender or 0,   -- Gender
			0,                              -- Frame Level (默认值)
			0,                              -- Player Level (默认值)
			false,                          -- Ignore Frame
			false                           -- Is My Self
		)
		
		-- 绑定事件到 OnClickItemCallback，事件签名 OnClickHead(GID)
		-- TODO: commonAvatarBP.OnClickItemCallback:Add(self.OnClickHead, self)
	end
end

--- 判断是否是赠送金币邮件 (Is Presented Coin 函数)
---@param Data table 邮件信息 (BP_STRUCT_MailInfo)
---@return boolean 是否是赠送金币邮件
function Mail_BP:IsPresentedCoin(Data)
	if not Data then
		return false
	end
	
	-- 中断 BP_STRUCT_MailInfo 获取 Mail_Type 和 Mail_Sender_Presentedcoin
	local mailType = Data.Mail_Type
	local presentedCoin = Data.Mail_Sender_Presentedcoin
	
	-- 分支条件: Mail_Type == 2 AND Mail_Sender_Presentedcoin == 1
	if mailType == 2 and presentedCoin == 1 then
		return true
	else
		return false
	end
end

--- 更新接收/删除全部按钮可见性 (Update Recv Del All Btn 事件)
---@param Type string 邮件类型
function Mail_BP:UpdateRecvDelAllBtn(Type)
	-- 从缓存获取邮件列表
	-- TODO: 原本从 ThisBP 获取: self.ThisBP.BP_ARRAY_Mail_List
	local mailList = self._currentMailList or self:GetMailListFromComponent()
	local listLength = mailList and #mailList or 0
	
	-- 条件1: listLength > 0
	local condition1 = (listLength > 0)
	
	-- 条件2: 基于 condition1 继续判断 (图片中两个 AND 节点)
	local condition2 = condition1
	
	-- 从 Mail_UIBP 获取按钮并设置可见性
	if self.Mail_UIBP then
		-- ButtonReceiveAll 可见性由 condition1 控制
		if self.Mail_UIBP.ButtonReceiveAll then
			self:SetWidgetVisible(self.Mail_UIBP.ButtonReceiveAll, condition1)
		end
		
		-- ButtonDeleteAll 可见性由 condition1 控制
		if self.Mail_UIBP.ButtonDeleteAll then
			self:SetWidgetVisible(self.Mail_UIBP.ButtonDeleteAll, condition1)
		end
		
		-- ButtonOncKey 可见性由 condition2 控制
		if self.Mail_UIBP.ButtonOncKey then
			self:SetWidgetVisible(self.Mail_UIBP.ButtonOncKey, condition2)
		end
	end
end

--============================================================
-- 消息中心邮件辅助函数
--============================================================

--- 查找邮件邀请信息数据 (Find Mail Invite Info Data)
--- UGC 环境暂不支持邀请功能
---@param Uid string 用户UID
---@return table|nil Invite Data (BP_STRUCT_InviteInfo)
function Mail_BP:FindMailInviteInfoData(Uid)
	-- UGC 环境不支持邀请功能，直接返回 nil
	return nil
end

--- 设置好友申请消息 (Set Friend Apply Msg)
---@param Item any 邮件列表项控件 (MailListItem_UIBP)
---@param RoleInfo table 角色信息 (BP_STRUCT_InviteInfo)
---@param From string 来源 (Mail_Msgcenter_Friendapply_From)
---@param Content string 内容 (Mail_Content)
function Mail_BP:SetFriendApplyMsg(Item, RoleInfo, From, Content)
	if not Item then
		return
	end
	
	-- 1. 分支判断: RoleInfo == 0 (或 RoleInfo == nil)
	if not RoleInfo or RoleInfo.Gender ~= 0 then
		if Item.WidgetSwitcher_PlayerGender then
			Item.WidgetSwitcher_PlayerGender:SetActiveWidgetIndex(RoleInfo.Gender-1)
		end
	else
		if Item.WidgetSwitcher_PlayerGender then
			Item.WidgetSwitcher_PlayerGender:SetVisibility(ESlateVisibility.Hidden)
		end
		
		-- 设置 Text_Block_Mail_Come_from_Where 文本为 From (ToText)
		if Item.TextBlock_Mail_ComeFromWhere then
			Item.TextBlock_Mail_ComeFromWhere:SetText(tostring(From or ""))
		end
		
		-- 设置 Horizontal_Box_Mail_Come_From 可见性为 SelfHitTestInvisible
		if Item.HorizontalBox_Mail_ComeFrom then
			Item.HorizontalBox_Mail_ComeFrom:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
		end
	end
	
	-- 2. 设置 Text_Block_Player_Name 文本为 Content (ToText)
	if Item.TextBlock_PlayerName then
		Item.TextBlock_PlayerName:SetText(tostring(RoleInfo.Name or ""))
	end
	
	-- 3. 调用 InitView (目标 Common_Avatar_BP_C_0)
	local avatarBP = Item.Common_Avatar_BP_C_0
	if avatarBP and avatarBP.InitView and RoleInfo then
		avatarBP:InitView(
			3,                                      -- Style = 3
			RoleInfo.Uid or "",                     -- Uid
			RoleInfo.Icon_Url or "",                -- Icon URL
			RoleInfo.Gender or 0,                   -- Gender
			RoleInfo.Frame_Level or 0,              -- Frame Level
			RoleInfo.Player_Level or 0,             -- Player Level
			false,                                  -- Ignore Frame = false
			false                                   -- Is My Self = false
		)
	end
	
	-- 4. 绑定 OnClickItemCallback 到 OnClickHead(GID)（用 _clickHeadBound 防止重复 Add）
	if avatarBP and avatarBP.OnClickItemCallback then
		if not avatarBP._clickHeadBound then
			avatarBP.OnClickItemCallback:Add(self.OnClickHead, self)
			avatarBP._clickHeadBound = true
			ugcprint(string.format("[0622AAA] Mail_BP:SetMailDataSender OnClickItemCallback bound, avatarBP=%s", tostring(avatarBP)))
		else
			ugcprint(string.format("[0622AAA] Mail_BP:SetMailDataSender OnClickItemCallback already bound, skip", tostring(avatarBP)))
		end
	end
	
	-- 5. 设置 Text_Invitingteams 文本 (ToText of RoleInfo.Name 或其他字段)
	if Item.Text_Invitingteams and Content then
		Item.Text_Invitingteams:SetText(tostring(Content or ""))
	end
	
	-- 6. 设置 Apply_UID 
	if Item and RoleInfo then
		Item.Apply_UID = RoleInfo.Uid or ""
	end
	
	-- 7. 绑定 OnSetRemarkName 事件到 OnSetRemarkName(Uid)（用 _remarkBound 防止重复 Add）
	if avatarBP and avatarBP.OnSetRemarkName then
		if not avatarBP._remarkBound then
			avatarBP.OnSetRemarkName:Add(self.OnSetRemarkName, self)
			avatarBP._remarkBound = true
			ugcprint(string.format("[0622AAA] Mail_BP:SetMailDataSender OnSetRemarkName bound, avatarBP=%s", tostring(avatarBP)))
		else
			ugcprint(string.format("[0622AAA] Mail_BP:SetMailDataSender OnSetRemarkName already bound, skip", tostring(avatarBP)))
		end
	end
end

--- 设置消息中心列表项邀请左侧信息 (Set Msgcenter Item Invite Left)
--- 传参结构体: BP_STRUCT_InviteInfo
--- 字段: Name, Uid, Gender, Current_Team_Amount, Player_Level, Online, Frame_Level,
---       Max_Team_Amount, Icon_Url, Team_State, Invite_Time, Eff_Teammate,
---       Allow_Show_Sex_Stranger, Intimacy_Icon, Allow_Show_Intimacy, Intimacy_Level
---@param Item any 邮件列表项控件 (MailListItem_UIBP)
---@param InviteData table 邀请数据 (BP_STRUCT_InviteInfo)
---@param InviteSource string 邀请来源
function Mail_BP:SetMsgcenterItemInviteLeft(Item, InviteData, InviteSource)
	if not Item then
		return
	end
	
	-- 1. 设置 Text_Invitingteams 的文本为 "暂请您组队未处理"
	if Item.Text_Invitingteams then
		Item.Text_Invitingteams:SetText("暂请您组队未处理")
	end
	
	-- 2. 第一个分支判断: Gender ~= 0
	if InviteData and InviteData.Gender ~= 0 then
		if Item.WidgetSwitcher_PlayerGender then
			Item.WidgetSwitcher_PlayerGender:SetActiveWidgetIndex(InviteData.Gender - 1)
		end
	else
		if Item.WidgetSwitcher_PlayerGender then
			Item.WidgetSwitcher_PlayerGender:SetVisibility(ESlateVisibility.Hidden)
		end
	end
	
	-- 3. 第二个分支判断: InviteSource 不等于空
	if InviteSource and InviteSource ~= "" then
		-- 真分支: 设置 Text_Block_Mail_Come_from_Where 文本为 InviteSource
		if Item.TextBlock_Mail_ComeFromWhere then
			Item.TextBlock_Mail_ComeFromWhere:SetText(tostring(InviteSource))
		end
		-- 设置 Horizontal_Box_Mail_Come_From 可见性为 Self Hit Test Invisible
		if Item.HorizontalBox_Mail_ComeFrom then
			Item.HorizontalBox_Mail_ComeFrom:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
		end
	end
	-- 假分支: 直接继续执行下面的代码
	
	-- 4. 设置 Text_Block_Player_Name 控件文本为结构体中的 Name 字段
	if Item.TextBlock_PlayerName and InviteData then
		Item.TextBlock_PlayerName:SetText(tostring(InviteData.Name or ""))
	end
	
	-- 5. 调用 UpdateInvite (目标是 MailListItem UIBP)，传入 Invite_Time
	if Item.UpdateInvite then
		Item:UpdateInvite(InviteData and InviteData.Invite_Time or "")
	end
	
	-- 6. 调用 InitView (目标 Common Avatar BP)
	-- Common_Avatar_BP_C_0 控件
	local avatarBP = Item.Common_Avatar_BP_C_0
	if avatarBP and avatarBP.InitView and InviteData then
		avatarBP:InitView(
			3,                                      -- Style = 3
			InviteData.Uid or "",                   -- Uid
			InviteData.Icon_Url or "",              -- Icon URL
			InviteData.Gender or 0,                 -- Gender
			InviteData.Frame_Level or 0,            -- Frame Level
			InviteData.Player_Level or 0,           -- Player Level
			false,                                  -- Ignore Frame = false
			false                                   -- Is My Self = false
		)
	end
	
	-- 7. 绑定创建事件 OnClickHead(GID) 到 OnClickItemCallback（避免重复绑定）
	if avatarBP and avatarBP.OnClickItemCallback then
		if not avatarBP._clickHeadBound then
			avatarBP.OnClickItemCallback:Add(self.OnClickHead, self)
			avatarBP._clickHeadBound = true
		end
	end
	
	-- 8. 调用 BPSet Uid and Refresh UI (目标 Common Intimacy UIBP)
	if Item.Common_Intimacy_UIBP and Item.Common_Intimacy_UIBP.BPSetUidAndRefreshUI and InviteData then
	   Item.Common_Intimacy_UIBP:BPSetUidAndRefreshUI(InviteData.Uid, Item.Text_Block_Intimacy)
	end
	
	-- 9. 分支判断 "是否为在线状态" (Online == 1)
	-- 根据结果调用 SetPlayerIconGray
	if avatarBP and avatarBP.SetPlayerIconGray and InviteData then
		if InviteData.Online == 1 then
			-- 在线: IsGray = false
			avatarBP:SetPlayerIconGray(false)
		else
			-- 离线: IsGray = true
			avatarBP:SetPlayerIconGray(true)
		end
	end
end

--- 设置消息中心列表项邀请右侧信息 (Set Msgcenter Item Invite Right)
---@param Item any 邮件列表项控件
---@param InviteData table 邀请数据 (BP_STRUCT_InviteInfo)
function Mail_BP:SetMsgcenterItemInviteRight(Item, InviteData)
	-- 已删除（2026.06.23）
end

--- 设置消息中心列表项标题
--- 设置消息中心列表项标题 (Set Msgcenter Item Data Title)
---@param Item any 邮件列表项控件
---@param Title string 邮件标题
function Mail_BP:SetMsgcenterItemDataTitle(Item, Title)
	-- 已删除（2026.06.23）
end

--- 设置消息中心列表项剩余时间
--- 从缓存的 _Mail_Lefttime_Text 读取显示文本（在 RefreshUI 时已预计算）
--- 若无缓存则回退调用 CalcLeftTimeText 实时计算
---@param Item any 邮件列表项控件
---@param expireTimeRaw number|string|nil 原始过期时间戳（Unix 秒）或已格式化字符串
---@param cachedText string|nil 预计算好的显示字符串（可选）
function Mail_BP:SetMsgcenterItemDataLeftTime(Item, expireTimeRaw, cachedText)
	-- 已删除（2026.06.23）
end

--============================================================
-- 礼物UI相关函数
--============================================================

--- 显示礼物UI (Show Gift UI)
--- UGC 版本简化实现
function Mail_BP:ShowGiftUI()
	-- 已删除（2026.06.23）
end

--- 播放超链接点击音效 (Play Hp Link Sound Click)
--- 只调用 PlaySoundClickButton
function Mail_BP:PlayHpLinkSoundClick()
	self:PlaySoundClickButton()
end

--- 显示IDIP成功邮件 (Show IDIP Success Mail)
--- UGC 环境暂不支持 IDIP 邮件系统
function Mail_BP:ShowIDIPSuccessMail()
	-- UGC 环境不支持 IDIP 邮件，此函数暂时为空
end
	

-- 以下事件通过 ThisBP 调用，UGC 环境暂不支持

--- 邮件筛选类型变更事件 (Event Mail Change Filter Type)
--- 目标: Bp_Mail (ThisBP)
function Mail_BP:EventMailChangeFilterType()
	-- TODO: self.ThisBP:EventMailChangeFilterType()
	-- 数据部分先空着
end

--- 显示礼物消息中心无拉取事件 (Event Show Gift Msg Center No Fetch)
--- 目标: Bp_Mail (ThisBP)
function Mail_BP:EventShowGiftMsgCenterNoFetch()
	-- 已删除（2026.06.23）
end

--- 隐藏IDIP成功邮件事件 (Event Mail Hide IDIP Success Mail)
--- 目标: Bp_Mail (ThisBP)
function Mail_BP:EventMailHideIDIPSuccessMail()
	-- TODO: self.ThisBP:EventMailHideIDIPSuccessMail()
	-- 数据部分先空着
end

--- 邮件领取附件事件 (Event Mail Receive Attach)
--- 目标: Bp_Mail (ThisBP)
function Mail_BP:EventMailReceiveAttach()
	-- TODO: self.ThisBP:EventMailReceiveAttach()
	-- 数据部分先空着
end

--- 邮件删除事件 (Event Mail Delete)
--- 目标: Bp_Mail (ThisBP)
function Mail_BP:EventMailDelete()
	-- TODO: self.ThisBP:EventMailDelete()
	-- 数据部分先空着
end

--- 主视图按钮事件 (Event Main View But)
--- 目标: Bp_Mail (ThisBP)
function Mail_BP:EventMainViewBut()
	-- TODO: self.ThisBP:EventMainViewBut()
	-- 数据部分先空着
end

--- 邮件删除全部事件 (Event Mail Delete All)
--- 目标: Bp_Mail (ThisBP) 
function Mail_BP:EventMailDeleteAll()
	-- TODO: self.ThisBP:EventMailDeleteAll()
	-- 数据部分先空着
end

--- 邮件全部领取事件 (Event Mail Receive All)
--- 目标: Bp_Mail (ThisBP) 
function Mail_BP:EventMailReceiveAll()
	-- TODO: self.ThisBP:EventMailReceiveAll()
	-- 数据部分先空着
end

--- 邮件全部已读事件 (Event Mail Read All)
--- 目标: Bp_Mail (ThisBP) 
function Mail_BP:EventMailReadAll()
	-- TODO: self.ThisBP:EventMailReadAll()
	-- 数据部分先空着
end

--- 邮件关闭事件 (Event Mail Close)
--- 目标: Bp_Mail (ThisBP)
function Mail_BP:EventMailClose()
	-- TODO: self.ThisBP:EventMailClose()
	-- 数据部分先空着
end

--- Bug显示跳转事件 (Event Bug Show Jump)
--- 目标: Bp_Mail (ThisBP) 
function Mail_BP:EventBugShowJump()
	-- TODO: self.ThisBP:EventBugShowJump()
	-- 数据部分先空着
end

--- 隐藏安全邮件无拉取事件 (Event Hide Safe Mail No Fetch)
--- 目标: Bp_Mail (ThisBP) 
function Mail_BP:EventHideSafeMailNoFetch()
	-- 已删除（2026.06.23）
end

--- 显示安全邮件无拉取事件 (Event Show Safe Mail No Fetch)
--- 目标: Bp_Mail (ThisBP) 
function Mail_BP:EventShowSafeMailNoFetch()
	-- 已删除（2026.06.23）
end

--- 隐藏礼物消息中心无拉取事件 (Event Hide Gift Msg Center No Fetch)
--- 目标: Bp_Mail (ThisBP)
function Mail_BP:EventHideGiftMsgCenterNoFetch()
	-- 已删除（2026.06.23）
end

--- 按类型显示邮件详情无拉取事件 (Event Mail Show Detail by Type No Fetch)
--- 目标: Bp_Mail (ThisBP)
function Mail_BP:EventMailShowDetailByTypeNoFetch()
	-- TODO: self.ThisBP:EventMailShowDetailByTypeNoFetch()
	-- 数据部分先空着
end

--- 隐藏IDIP成功邮件事件 (Event Hide IDIP Success Mail)
--- 目标: Bp_Mail (ThisBP)
function Mail_BP:EventHideIDIPSuccessMail()
	-- TODO: self.ThisBP:EventHideIDIPSuccessMail()
	-- 数据部分先空着
end

--- 打开和平生活无拉取事件 (Event Open Peace Life No Fetch)
--- 目标: Bp_Mail (ThisBP)
function Mail_BP:EventOpenPeaceLifeNoFetch()
	-- TODO: self.ThisBP:EventOpenPeaceLifeNoFetch()
	-- 数据部分先空着
end


--- 预览头像 (Preview Avatar)
---@param Bp any 蓝图对象 (未使用)
---@param St table BP_STRUCT_CommonItemData 结构体
function Mail_BP:PreviewAvatar(Bp, St)
	if not St then
		return
	end
	
	-- 中断结构体获取 Res_Id 字段
	local Res_Id = St.Res_Id or ""
	
	-- 调用函数库中的PreviewAvatarInfo方法
	-- GlobalUIFunctionLibrary:PreviewAvatarInfo(Res_Id)
end


return Mail_BP
