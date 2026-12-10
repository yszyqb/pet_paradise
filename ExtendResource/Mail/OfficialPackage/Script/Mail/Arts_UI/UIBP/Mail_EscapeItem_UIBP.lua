---@class Mail_EscapeItem_UIBP_C:UUserWidget
---@field BackImage UImage
---@field CanvasPanel_Get UCanvasPanel
---@field IconImage UImage
--Edit Below--

local UGCMailboxCMPT = UGCGameSystem.UGCRequire("ExtendResource.Mail.OfficialPackage." .. "Script.Mail.CMPT.UGCMailboxComponent")

local Mail_EscapeItem_UIBP = { bInitDoOnce = false }

function Mail_EscapeItem_UIBP:Construct()
	ugcprint("[0612Memory] Mail_EscapeItem_UIBP Construct called! Address: " .. tostring(self))
	-- 标记：用于异步回调中判断是否已销毁
	self._bDestroying = false
	-- 每个实例独立的数据表缓存（不共享）
	self._object_datas = nil
end

function Mail_EscapeItem_UIBP:Destruct()
	ugcprint("[0612Memory] Mail_EscapeItem_UIBP Destruct called! Address: " .. tostring(self))
	-- 标记正在销毁，异步回调中检查此标记
	self._bDestroying = true
	
	-- 清空图片 Brush 引用，让贴图资源能被 GC 回收
	if self.BackImage then
		self.BackImage:SetBrush(nil)
		self.BackImage = nil
	end
	if self.IconImage then
		self.IconImage:SetBrush(nil)
		self.IconImage = nil
	end
	-- 清理数据表引用
	self._object_datas = nil
	self._item_id = nil
end

--- 初始化附件物品子项，直接通过 IconImage 显示图标
---@param item_id number 物品 ID
---@param count number 物品数量
---@param isReceived boolean 附件是否已领取
function Mail_EscapeItem_UIBP:InitUI(item_id, count, isReceived)
	-- 如果正在销毁，跳过初始化
	if self._bDestroying then
		return
	end
	
	-- 【临时调试】打印本控件实际渲染的物品ID，用于验证列表项复用时附件图标是否跟着刷新
	ugcprint(string.format("[Mail_EscapeItem] InitUI self=%s item_id=%s count=%s", tostring(self), tostring(item_id), tostring(count)))
	
	-- 品质贴图：通过邮箱组件静态接口获取（开发者注册后生效）
	-- 改为异步加载，避免同步加载导致低帧
	if UGCMailboxCMPT and UGCMailboxCMPT.S_GetItemQualityPath and self.BackImage and item_id then
		local bg_path, bar_path = UGCMailboxCMPT.S_GetItemQualityPath(item_id)
		if bg_path and bg_path ~= "" then
			local selfRef = self  -- 局部引用，用于在回调中检查
			Common.LoadObjectAsync(bg_path, function(LoadObject)
				-- 检查 self 是否仍然有效且未销毁
				if LoadObject and UE.IsValid(selfRef) and not selfRef._bDestroying and selfRef.BackImage then
					selfRef.BackImage:SetBrushFromTexture(LoadObject)
				end
			end)
		end
	end

	-- 记录当前绑定的物品ID，供异步回调校验，防止复用竞态导致图标错乱
	self._item_id = item_id

	-- 从 UGCObject 表获取物品图标路径（不依赖物编接口和 Common 模块）
	if self.IconImage and item_id then
		local icon_path = self:_GetItemIconPath(item_id)
		if icon_path then
			local selfRef = self  -- 局部引用，用于在回调中检查
			local reqItemId = item_id
			Common.LoadObjectAsync(icon_path, function(LoadObject)
				-- 校验：实例仍有效、未销毁、且当前绑定的物品仍是发起请求时的物品（防复用竞态）
				if LoadObject and UE.IsValid(selfRef) and not selfRef._bDestroying and selfRef.IconImage
					and selfRef._item_id == reqItemId then
					selfRef.IconImage:SetBrushFromTexture(LoadObject)
				end
			end)
		end
	end

	-- 已领取显示领取蒙版，未领取隐藏
	if self.CanvasPanel_Get then
		local visibility = isReceived and ESlateVisibility.Visible or ESlateVisibility.Hidden
		self.CanvasPanel_Get:SetVisibility(visibility)
	end
end

--- 从 UGCObject 表获取物品图标路径（不依赖 Common 模块）
---@param item_id number 物品 ID
---@return string|nil 图标资源路径
function Mail_EscapeItem_UIBP:_GetItemIconPath(item_id)
	if not item_id then
		return nil
	end
	-- 懒加载 UGCObject 表（每个实例独立缓存）
	if not self._object_datas then
		local Table = UGCGameSystem.GetTableData("Data/Table/UGCObject")
		self._object_datas = {}
		if Table then
			for _, Data in pairs(Table) do
				local item = {}
				item.ItemID   = Data["ItemID"]
				item.ItemIcon = KismetSystemLibrary.BreakSoftObjectPath(Data["ItemSmallIcon"])
				self._object_datas[item.ItemID] = item
			end
		end
	end
	local data = self._object_datas[item_id]
	return data and data.ItemIcon
end

return Mail_EscapeItem_UIBP
