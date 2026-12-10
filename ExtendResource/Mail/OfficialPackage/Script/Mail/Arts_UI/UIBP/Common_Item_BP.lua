---@class Common_Item_BP_C:UUserWidget
---@field BackImage UImage
---@field Down UImage
---@field FX_Light UCanvasPanel
---@field GridPanel_0 UGridPanel
---@field IconImage UImage
---@field ItemDetailButton UButton
---@field Left UImage
---@field Right UImage
---@field SizeBox_0 USizeBox
---@field Up UImage
--Edit Below--
local Common_Item_BP = { bInitDoOnce = false }

-- 获取邮箱组件模块（用于调用品质静态接口）
local UGCMailboxCMPT = UGCGameSystem.UGCRequire("ExtendResource.Mail.OfficialPackage." .. "Script.Mail.CMPT.UGCMailboxComponent")

-- 金币商店实体背包物品ID（来源 PlayerCompensationCatalog 中 Executor=BackpackItem 的 7 项）。
-- 这些ID不在虚拟物品映射表里，图标改走官方物品系统接口；范围严格限定，其余物品保持原逻辑。
local COIN_SHOP_ENTITY_ITEM_IDS = {
	[8310011] = true, -- 宠物急救包
	[8310014] = true, -- 宠物清理卡
	[8310008] = true, -- 低级经验卡
	[8310075] = true, -- 基础干粮
	[8310074] = true, -- 便捷毛刷（金币商店就是 8310074，不套虚拟 1028 的 8310072）
	[8310061] = true, -- 柔顺喷雾
	[8310076] = true, -- 精制罐头
}

function Common_Item_BP:Construct()
	ugcprint(string.format("[0622AAA] Common_Item_BP:Construct called! self=%s", tostring(self)))
	-- 标记：用于异步回调中判断是否已销毁
	self._bDestroying = false

	if self.ItemDetailButton then
		self.ItemDetailButton.IsFocusable = false
	end
end

function Common_Item_BP:Destruct()
	ugcprint(string.format("[0622AAA] Common_Item_BP:Destruct called! self=%s", tostring(self)))
	ugcprint("[0612Memory] Common_Item_BP Destruct called! Address: " .. tostring(self))
	-- 标记正在销毁，异步回调中检查此标记
	self._bDestroying = true
	
	-- 解绑按钮事件，用 RemoveAll() 确保清理干净（参考 UGC_TaskMain_UIBP 做法）
	if self.ItemDetailButton then
		self.ItemDetailButton.OnPressed:RemoveAll()
		self.ItemDetailButton.OnReleased:RemoveAll()
		self.ItemDetailButton.OnClicked:RemoveAll()
	end
	-- 清空图片 Brush 引用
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
	self.OnShowItemDetail = nil
	self.OnHideItemDetail = nil
end

--- 按钮按下回调：通知上层显示物品详情浮窗
function Common_Item_BP:_OnDetailBtnPressed()
	if not self._item_id or self._bDestroying then
		return
	end
	-- 计算当前控件在 Viewport 中的位置
	local geo = self:GetCachedGeometry()
	local absPos = SlateBlueprintLibrary.GetAbsolutePosition(geo)
	local viewGeo = WidgetLayoutLibrary.GetViewportWidgetGeometry(self)
	local localPos = SlateBlueprintLibrary.AbsoluteToLocal(viewGeo, absPos)
	-- 获取控件本地尺寸（高度用于 Tips 定位在上方）
	local localSize = SlateBlueprintLibrary.GetLocalSize(geo)
	local itemHeight = localSize and localSize.Y or 0
	-- 上层通过设置此回调来接收事件
	if self.OnShowItemDetail then
		self.OnShowItemDetail(self._item_id, localPos, itemHeight)
	else
	end
end

--- 按钮松开回调：通知上层隐藏物品详情浮窗
function Common_Item_BP:_OnDetailBtnReleased()
	if self._bDestroying then
		return
	end
	if self.OnHideItemDetail then
		self.OnHideItemDetail()
	else
	end
end

--- 按钮点击回调（诊断用）：确认按钮是否能接收到任何事件
function Common_Item_BP:_OnDetailBtnClicked()
end

--- 初始化物品图标控件，设置物品图标贴图和数量
---@param item_id number 物品 ID
---@param count number 物品数量
function Common_Item_BP:InitUI(item_id, count)
	if self._bDestroying then
		return
	end

	-- 【修复委托增长】按钮委托在 InitUI 里绑，但用标记防止重复 Add
	-- 原因：RemoveAll() 对 C++ 层按钮委托无效，每次 Add() 都在 C++ 层累积新委托对象
	-- 必须在 InitUI 里绑，因为回调依赖 item_id（虽通过 self._item_id 访问，但逻辑上应在此处绑）
	if self.ItemDetailButton and not self._delegates_bound then
		self.ItemDetailButton.OnPressed:Add(self._OnDetailBtnPressed, self)
		self.ItemDetailButton.OnReleased:Add(self._OnDetailBtnReleased, self)
		self.ItemDetailButton.OnClicked:Add(self._OnDetailBtnClicked, self)
		self._delegates_bound = true
		ugcprint(string.format("[0622AAA] Common_Item_BP %s: InitUI bound delegates", tostring(self)))
	else
		ugcprint(string.format("[0622AAA] Common_Item_BP %s: InitUI skip delegate binding (already bound)", tostring(self)))
	end

	self._item_id = item_id

	-- 设置所有重叠的控件为 SelfHitTestInvisible
	local hitTestInvis = ESlateVisibility.SelfHitTestInvisible
	if self.IconImage then self.IconImage:SetVisibility(hitTestInvis) end
	if self.BackImage then self.BackImage:SetVisibility(hitTestInvis) end
	if self.Up then self.Up:SetVisibility(hitTestInvis) end
	if self.Down then self.Down:SetVisibility(hitTestInvis) end
	if self.Left then self.Left:SetVisibility(hitTestInvis) end
	if self.Right then self.Right:SetVisibility(hitTestInvis) end
	if self.FX_Light then self.FX_Light:SetVisibility(hitTestInvis) end
	if self.GridPanel_0 then self.GridPanel_0:SetVisibility(hitTestInvis) end
	if self.SizeBox_0 then self.SizeBox_0:SetVisibility(hitTestInvis) end

	-- 从 UGCObject 表获取物品图标路径（不依赖物编接口）
	local icon_path = self:_GetItemIconPath(item_id)

	-- 品质贴图：通过邮箱组件静态接口获取（开发者注册后生效）
	-- 改为异步加载，避免同步加载导致低帧
	if UGCMailboxCMPT and UGCMailboxCMPT.S_GetItemQualityPath and self.BackImage then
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

	local useCoinShopIcon = COIN_SHOP_ENTITY_ITEM_IDS[item_id] == true -- 金币商店实体物品走官方图标接口
	if useCoinShopIcon and self.IconImage then
		-- 这里不清画刷：SetBrush 在热路径的参数语义未证；改用已证 SetVisibility 暂藏图标，
		-- 异步回调校验实例/销毁/物品ID后再设置纹理并恢复可见，避免复用列表先闪上一件物品的图。
		self.IconImage:SetVisibility(ESlateVisibility.Hidden)
	end

	if useCoinShopIcon then
		local softIconPath = nil -- 官方物品系统返回的图标软路径
		local iconOk, iconResult = pcall(function()
			return UGCItemSystemV2.GetItemIconTextureV2(item_id)
		end)
		if iconOk then
			softIconPath = iconResult
		else
			ugcprint("[Common_Item_BP:InitUI] 错误: 官方图标接口调用失败, ItemID=" .. tostring(item_id) .. ", Error=" .. tostring(iconResult))
		end
		if softIconPath then
			local selfRef = self -- 局部引用，用于在回调中检查
			local reqItemId = item_id
			UGCObjectUtility.AsyncLoadObjectBySoftPath(softIconPath, function(LoadedTexture)
				-- 校验：实例仍有效、未销毁、且当前绑定的物品仍是发起请求时的物品（防复用竞态）
				if LoadedTexture and UE.IsValid(selfRef) and not selfRef._bDestroying and selfRef.IconImage
					and selfRef._item_id == reqItemId then
					selfRef.IconImage:SetBrushFromTexture(LoadedTexture)
					selfRef.IconImage:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
				end
			end)
		end
	elseif icon_path then
		local selfRef = self  -- 局部引用，用于在回调中检查
		local reqItemId = item_id
		Common.LoadObjectAsync(icon_path, function(LoadObject)
			-- 校验：实例仍有效、未销毁、且当前绑定的物品仍是发起请求时的物品（防复用竞态）
			if LoadObject and UE.IsValid(selfRef) and not selfRef._bDestroying and selfRef.IconImage
				and selfRef._item_id == reqItemId then
				selfRef.IconImage:SetBrushFromTexture(LoadObject)
				selfRef.IconImage:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
			end
		end)
	end

	-- Up 控件显示数量（数量 > 1 时才显示，但用 SelfHitTestInvisible 代替 Visible）
	if self.Up then
		if count and count > 1 then
			self.Up:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
		else
			self.Up:SetVisibility(ESlateVisibility.Hidden)
		end
	end
end

--- 从 UGCObject 表获取物品图标路径（不依赖 Common 模块）
---@param item_id number 物品 ID
---@return string|nil 图标资源路径
function Common_Item_BP:_GetItemIconPath(item_id)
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

return Common_Item_BP
