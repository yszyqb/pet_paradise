---@class MailItemDetail_UIBP_C:UUserWidget
---@field Button_Close UButton
---@field Button_Delete UButton
---@field Button_Recv UButton
---@field Button_View UButton
---@field Canvas_WithContent UCanvasPanel
---@field HorizontalBoxList UHorizontalBox
---@field Image_HeadPortrait UImage
---@field Image_Logo UImage
---@field NewButton_Bug UNewButton
---@field NewButton_Go UNewButton
---@field ReuseList2 ReuseList2_C
---@field SingleLineTextRoot USizeBox
---@field TextBlock_1 UTextBlock
---@field TextBlock_2 UTextBlock
---@field TextBlock_3 UTextBlock
---@field TextBlock_AttachDesc1 UCanvasPanel
---@field TextBlock_AttachDesc2 UTextBlock
---@field TextBlock_BtnText UTextBlock
---@field TextBlock_Bug UTextBlock
---@field TextBlock_name UTextBlock
---@field TextBlock_Title UTextBlock
---@field TextBlock_view UTextBlock
---@field TextBlockDel UTextBlock
---@field TextBlockRecv UTextBlock
---@field TY_PopupsBg_Text TY_PopupsBg_Text_C
---@field UTRichTextBlockContent UUTRichTextBlock
---@field UTRichTextBlockSingleLine UUTRichTextBlock
---@field ItemDetailTipsClass FSoftClassPath
--Edit Below--
local MailItemDetail_UIBP = { bInitDoOnce = false }

--[==[ Construct
function MailItemDetail_UIBP:Construct()
	-- OnAfterNewItem 不在 Construct 里绑，因为此时 self.ReuseList2 可能还是 nil
	-- 改为在 InitUI() 里绑（InitUI 被调用时子控件一定已初始化）
	ugcprint("[TipsDebug][MailItemDetail_UIBP] Construct called")
end
-- Construct ]==]

-- function MailItemDetail_UIBP:Tick(MyGeometry, InDeltaTime)

-- end

--- 清理资源
function MailItemDetail_UIBP:Destruct()
	ugcprint("[TipsDebug][MailItemDetail_UIBP] Destruct called!")

	-- 清理 ReuseList2 委托
	if self.ReuseList2 then
		if self.ReuseList2.OnAfterNewItem then
			self.ReuseList2.OnAfterNewItem:Clear()
			ugcprint("[TipsDebug][MailItemDetail_UIBP] Destruct: OnAfterNewItem cleared")
		end
		self.ReuseList2 = nil
	end

	-- 隐藏并清理 TipsUI
	if self._tipWidget then
		self._tipWidget:SetVisibility(ESlateVisibility.Collapsed)
		self._tipWidget:RemoveFromParent()
		self._tipWidget = nil
		ugcprint("[TipsDebug][MailItemDetail_UIBP] Destruct: tipWidget removed")
	end

	-- 清理引用
	self._attachList = nil
	self._isReceived = nil

	ugcprint("[TipsDebug][MailItemDetail_UIBP] Destruct done")
end

--- 附件列表子项创建回调
---@param Widget userdata 子项控件
---@param Idx number 索引（从0开始）
	function MailItemDetail_UIBP:OnDetailItemAfterNewItem(Widget, Idx)
	local idxNum = tonumber(Idx) or 0
	local att = self._attachList and self._attachList[idxNum + 1]
	ugcprint(string.format("[TipsDebug][MailItemDetail_UIBP] OnDetailItemAfterNewItem Idx=%s att=%s Widget=%s",
		tostring(Idx), tostring(att), tostring(Widget)))
	if att and Widget then
		ugcprint(string.format("[TipsDebug][MailItemDetail_UIBP] OnDetailItemAfterNewItem calling Widget:InitUI ItemID=%s Count=%s",
			tostring(att.ItemID), tostring(att.Count)))
		Widget:InitUI(att.ItemID, att.Count, self._isReceived)

		--- 先清理旧回调，防止闭包累积导致 MailItemDetail_UIBP 无法被GC回收
		Widget.OnShowItemDetail = nil
		Widget.OnHideItemDetail = nil

		--- 绑定物品详情浮窗回调（使用闭包，直接捕获 self）
		--- 注意：这里必须用局部变量 selfRef 捕获 self，避免闭包持有已被废弃的 self
		local selfRef = self
		Widget.OnShowItemDetail = function(item_id, localPos, itemHeight)
			if not selfRef or not selfRef._ShowItemDetailTips then
				ugcprint("[TipsDebug][MailItemDetail_UIBP] OnShowItemDetail: selfRef is invalid, skipping")
				return
			end
			ugcprint(string.format("[TipsDebug][MailItemDetail_UIBP] OnShowItemDetail item_id=%s", tostring(item_id)))
			selfRef:_ShowItemDetailTips(item_id, localPos, itemHeight)
		end
		Widget.OnHideItemDetail = function()
			if not selfRef or not selfRef._HideItemDetailTips then
				ugcprint("[TipsDebug][MailItemDetail_UIBP] OnHideItemDetail: selfRef is invalid, skipping")
				return
			end
			ugcprint("[TipsDebug][MailItemDetail_UIBP] OnHideItemDetail fired")
			selfRef:_HideItemDetailTips()
		end
		ugcprint(string.format("[TipsDebug][MailItemDetail_UIBP] OnDetailItemAfterNewItem Widget[%d] callbacks bindOK", idxNum))
	else
		ugcprint(string.format("[TipsDebug][MailItemDetail_UIBP] OnDetailItemAfterNewItem SKIP: att=%s Widget=%s", tostring(att), tostring(Widget)))
	end
end

--- 确保 TipsUI 已创建（懒加载，只创建一次）
function MailItemDetail_UIBP:_EnsureTipWidget()
	if self._tipWidget then
		return true
	end

	if not self.ItemDetailTipsClass then
		ugcprint("[MailItemDetail_UIBP] WARNING: ItemDetailTipsClass is nil")
		return false
	end

	-- BreakSoftObjectPath 得到的是资产路径（如 "/OfficialPackage/.../Mail_ItemDeatilTips"）
	local tipPath = KismetSystemLibrary.BreakSoftObjectPath(self.ItemDetailTipsClass)
	if not tipPath or tipPath == "" then
		ugcprint("[MailItemDetail_UIBP] WARNING: ItemDetailTipsClass path is empty")
		return false
	end
	ugcprint("[TipsDebug][MailItemDetail_UIBP] _EnsureTipWidget tipPath=" .. tostring(tipPath))

	local classPath = tipPath
	-- 如果路径不以 _C 结尾，自动补上 _C 后缀
	if not string.find(classPath, "_C$") then
		-- 从路径里提取资产名（最后一个 / 或 . 后面的部分）
		local assetName = string.match(classPath, "([^/%.]+)$")
		if assetName then
			classPath = classPath .. "." .. assetName .. "_C"
		end
	end
	ugcprint("[TipsDebug][MailItemDetail_UIBP] _EnsureTipWidget classPath=" .. tostring(classPath))

	local tipClass = UE.LoadClass(classPath)
	if not tipClass then
		ugcprint("[MailItemDetail_UIBP] WARNING: Failed to LoadClass from: " .. tostring(classPath))
		return false
	end

	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	local tipWidget = UserWidget.NewWidgetObjectBP(PlayerController, tipClass)
	if not tipWidget then
		ugcprint("[MailItemDetail_UIBP] WARNING: Failed to create tip widget")
		return false
	end

	tipWidget:AddToViewport(30000)
	tipWidget:SetVisibility(ESlateVisibility.Collapsed)

	self._tipWidget = tipWidget
	ugcprint("[TipsDebug][MailItemDetail_UIBP] _EnsureTipWidget tipWidget created OK")
	return true
end

--- 显示物品详情浮窗（持有复用，只改位置+显示）
---@param item_id number 物品 ID
---@param position table {X, Y} Viewport 坐标（物品控件左上角）
---@param itemHeight number 物品控件高度（可选）
function MailItemDetail_UIBP:_ShowItemDetailTips(item_id, position, itemHeight)
	if not self:_EnsureTipWidget() then
		return
	end

	-- 更新物品信息（图标、名称、描述）
	self._tipWidget:InitUI(item_id)
	-- 显示（先显示再定位，确保 ForceLayoutPrepass 能拿到正确尺寸）
	self._tipWidget:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
	-- 定位到物品控件上方
	self._tipWidget:SetPosition(position, itemHeight or 0)
end

--- 隐藏物品详情浮窗（只隐藏，不销毁）
function MailItemDetail_UIBP:_HideItemDetailTips()
	if self._tipWidget then
		self._tipWidget:SetVisibility(ESlateVisibility.Collapsed)
	end
end

--- 初始化详情页附件列表
---@param attachList table 附件列表，每项包含 ItemID 和 Count
---@param isReceived boolean 附件是否已领取（Mail_Attachtag）
	function MailItemDetail_UIBP:InitUI(attachList, isReceived)
	attachList = attachList or {}
	local count = #attachList

	self._attachList = attachList
	self._isReceived = isReceived == true

	ugcprint(string.format("[TipsDebug][MailItemDetail_UIBP] InitUI attachCount=%d isReceived=%s",
			count, tostring(isReceived)))

	-- 【修复委托增长】OnAfterNewItem 在 InitUI 里绑，用标记防止重复 Add()
	-- InitUI 被调用时子控件一定已初始化，ReuseList2 不会是 nil
	if self.ReuseList2 and self.ReuseList2.OnAfterNewItem then
		if not self._on_after_new_item_bound then
			self.ReuseList2.OnAfterNewItem:Add(self.OnDetailItemAfterNewItem, self)
			self._on_after_new_item_bound = true
			ugcprint("[TipsDebug][MailItemDetail_UIBP] InitUI: OnAfterNewItem bound")
		else
			ugcprint("[TipsDebug][MailItemDetail_UIBP] InitUI: OnAfterNewItem already bound, skip")
		end
	else
		ugcprint("[TipsDebug][MailItemDetail_UIBP] InitUI WARNING: ReuseList2 or OnAfterNewItem is nil!")
	end

	-- 刷新列表
	if self.ReuseList2 then
		ugcprint(string.format("[TipsDebug][MailItemDetail_UIBP] calling Reload(%d)", count))
		self.ReuseList2:Reload(count)
		ugcprint("[TipsDebug][MailItemDetail_UIBP] Reload done")
	else
		ugcprint("[TipsDebug][MailItemDetail_UIBP] WARNING: ReuseList2 is nil, cannot Reload!")
	end
end

return MailItemDetail_UIBP