---@class Mail_ItemDeatilTips_C:UUserWidget
---@field ItemDesc UUTRichTextBlock
---@field ItemIcon UImage
---@field ItemName UTextBlock
---@field UTRichTextBlock_13 UUTRichTextBlock
--Edit Below--
local Mail_ItemDeatilTips = { bInitDoOnce = false, _object_datas = nil }

function Mail_ItemDeatilTips:Construct()
	ugcprint("[TipsDebug][Mail_ItemDeatilTips] Construct called, self=" .. tostring(self))
end

-- function Mail_ItemDeatilTips:Tick(MyGeometry, InDeltaTime)

-- end

function Mail_ItemDeatilTips:Destruct()
	ugcprint("[TipsDebug][Mail_ItemDeatilTips] Destruct called")
end

--- 从 UGCObject 表获取物品数据
---@param item_id number 物品 ID
---@return table|nil 物品数据（ItemID, ItemName, ItemDesc, ItemIcon）
function Mail_ItemDeatilTips:_GetObjectData(item_id)
	if not item_id then return nil end
	if not self._object_datas then
		local Table = UGCGameSystem.GetTableData("Data/Table/UGCObject")
		self._object_datas = {}
		if Table then
			for _, Data in pairs(Table) do
				local item = {}
				item.ItemID   = Data["ItemID"]
				item.ItemName = Data["ItemName"]
				item.ItemDesc = Data["ItemDesc"]
				item.ItemIcon = KismetSystemLibrary.BreakSoftObjectPath(Data["ItemSmallIcon"])
				self._object_datas[item.ItemID] = item
			end
		end
	end
	return self._object_datas[item_id]
end

--- 初始化物品详情浮窗内容（图标、名称、描述）
---@param item_id number 物品 ID
function Mail_ItemDeatilTips:InitUI(item_id)
	ugcprint("[TipsDebug][Mail_ItemDeatilTips] InitUI item_id=" .. tostring(item_id))
	if not item_id then return end

	local ItemData = self:_GetObjectData(item_id)
	if not ItemData then
		ugcprint("[TipsDebug][Mail_ItemDeatilTips] WARNING: ItemData not found for id=" .. tostring(item_id))
		return
	end

	-- 设置物品名称
	if self.ItemName and ItemData.ItemName then
		self.ItemName:SetText(ItemData.ItemName)
		ugcprint("[TipsDebug][Mail_ItemDeatilTips] ItemName set to: " .. tostring(ItemData.ItemName))
	end

	-- 设置物品描述
	if self.ItemDesc and ItemData.ItemDesc then
		self.ItemDesc:SetText(ItemData.ItemDesc)
		ugcprint("[TipsDebug][Mail_ItemDeatilTips] ItemDesc set to: " .. tostring(ItemData.ItemDesc))
	end

	-- 设置物品图标（同步加载，参考 Common_Item_BP 的做法）
	if self.ItemIcon and ItemData.ItemIcon and ItemData.ItemIcon ~= "" then
		local icon_texture = UE.LoadObject(ItemData.ItemIcon)
		if icon_texture then
			self.ItemIcon:SetBrushFromTexture(icon_texture)
			ugcprint("[TipsDebug][Mail_ItemDeatilTips] ItemIcon texture loaded OK")
		else
			ugcprint("[TipsDebug][Mail_ItemDeatilTips] WARNING: Failed to load icon from: " .. tostring(ItemData.ItemIcon))
		end
	end
end

--- 设置浮窗位置（在物品控件上方显示，带边界检测）
---@param position table {X, Y} 物品控件左上角的 Viewport 坐标
---@param itemHeight number 物品控件的高度（用于计算偏移）
function Mail_ItemDeatilTips:SetPosition(position, itemHeight)
	ugcprint(string.format("[TipsDebug][Mail_ItemDeatilTips] SetPosition X=%s Y=%s itemHeight=%s",
		tostring(position.X), tostring(position.Y), tostring(itemHeight)))

	-- 强制布局预计算，确保能拿到正确尺寸
	self:ForceLayoutPrepass()

	-- 获取 Tips 自身的期望尺寸
	local desiredSize = self:GetDesiredSize()
	local tipHeight = desiredSize and desiredSize.Y or 150
	local tipWidth = desiredSize and desiredSize.X or 200
	ugcprint(string.format("[TipsDebug][Mail_ItemDeatilTips] desiredSize W=%s H=%s",
		tostring(tipWidth), tostring(tipHeight)))

	-- 目标位置：物品控件的上方，偏移 10 像素
	local targetX = position.X
	local targetY = position.Y - tipHeight - 10

	-- 边界检测
	local ViewportSize = WidgetLayoutLibrary.GetViewportSize(self)
	local ViewportScale = WidgetLayoutLibrary.GetViewportScale(self)
	if ViewportSize and ViewportScale then
		local maxX = ViewportSize.X
		local maxY = ViewportSize.Y

		-- 右边界
		if (targetX + tipWidth) * ViewportScale > maxX then
			targetX = targetX - ((targetX + tipWidth) * ViewportScale - maxX) / ViewportScale
		end
		-- 左边界
		if targetX < 0 then
			targetX = 0
		end
		-- 上边界溢出时改为显示在物品下方
		if targetY < 0 then
			targetY = position.Y + (itemHeight or 0) + 10
		end
	end

	ugcprint(string.format("[TipsDebug][Mail_ItemDeatilTips] final position X=%s Y=%s",
		tostring(targetX), tostring(targetY)))

	self:SetRenderTranslation({ X = targetX, Y = targetY })
end

return Mail_ItemDeatilTips