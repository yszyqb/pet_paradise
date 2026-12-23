---@class Mail_Item_UIBP_C:UUserWidget
---@field CanvasPanel_Get UCanvasPanel
---@field Common_Item_BP Common_Item_BP_C
---@field Image_iconGet UImage
---@field TextBlockValid UTextBlock
--Edit Below--
local Mail_Item_UIBP = { bInitDoOnce = false }

function Mail_Item_UIBP:Construct()
    ugcprint("[0612Memory] Mail_Item_UIBP Construct called! Address: " .. tostring(self))
end

-- Construct ]==]

-- function Mail_Item_UIBP:Tick(MyGeometry, InDeltaTime)
-- end

function Mail_Item_UIBP:Destruct()
	ugcprint("[0612Memory] Mail_Item_UIBP Destruct called! Address: " .. tostring(self))
	-- 清理 Common_Item_BP 的回调引用，防止闭包持有 Mail_Item_UIBP 实例
	if self.Common_Item_BP then
		self.Common_Item_BP.OnShowItemDetail = nil
		self.Common_Item_BP.OnHideItemDetail = nil
	end
	-- 清理自身回调
	self.OnShowItemDetail = nil
	self.OnHideItemDetail = nil
end

local _itemNameCache = nil

local function ResolveItemDisplayName(itemID)
	local id = tonumber(itemID)
	if not id then return "" end
	if not _itemNameCache then
		_itemNameCache = {}
		pcall(function()
			local t = UGCGameSystem and UGCGameSystem.GetTableData and UGCGameSystem.GetTableData("Data/Table/UGCObject")
			if t then
				for _, d in pairs(t) do
					local iid = tonumber(d["ItemID"])
					if iid and d["ItemName"] and tostring(d["ItemName"]) ~= "" then
						_itemNameCache[iid] = tostring(d["ItemName"])
					end
				end
			end
		end)
		pcall(function()
			local b = UGCGameSystem and UGCGameSystem.GetTableData and UGCGameSystem.GetTableData("Data/Table/UGCBattleItem")
			if b then
				for _, d in pairs(b) do
					local iid = tonumber(d["ItemID"])
					if iid and not _itemNameCache[iid] and d["ItemName"] and tostring(d["ItemName"]) ~= "" and tostring(d["ItemName"]) ~= "请输入您的物品名称" then
						_itemNameCache[iid] = tostring(d["ItemName"])
					end
				end
			end
		end)
	end
	return _itemNameCache[id] or ""
end

--- 初始化附件物品控件
---@param itemID number 物品 ID
---@param count number 物品数量
---@param isReceived boolean 是否已领取
---@param overrideName string|nil 可选外部传入名称
function Mail_Item_UIBP:InitUI(itemID, count, isReceived, overrideName)
	-- 先清理旧的回调闭包，防止累积导致委托泄漏
	if self.Common_Item_BP then
		self.Common_Item_BP.OnShowItemDetail = nil
		self.Common_Item_BP.OnHideItemDetail = nil
	end
	self.OnShowItemDetail = nil
	self.OnHideItemDetail = nil

	-- 确保 Mail_Item_UIBP 自身以及 TextBlockValid 不阻拦点击
	self:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
	if self.TextBlockValid then
		self.TextBlockValid:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
	end

	-- 显示物品图标
	if self.Common_Item_BP then
		self.Common_Item_BP:InitUI(itemID, count)

		-- 设置回调：按下按钮 → 通知上层显示详情浮窗
		local selfRef = self  -- 捕获 self，避免闭包持有旧的 self
		self.Common_Item_BP.OnShowItemDetail = function(item_id, localPos, itemHeight)
			if selfRef and selfRef.OnShowItemDetail then
				selfRef.OnShowItemDetail(item_id, localPos, itemHeight)
			end
		end

		-- 设置回调：松开按钮 → 通知上层隐藏详情浮窗
		self.Common_Item_BP.OnHideItemDetail = function()
			if selfRef and selfRef.OnHideItemDetail then
				selfRef.OnHideItemDetail()
			end
		end
	else
	end

	-- 显示数量
	if self.TextBlockValid then
		self.TextBlockValid:SetText(string.format("x%d", count or 0))
	end

	-- 显示道具名称（支持蓝图暴露字段或 GetWidgetFromName 兜底）
	local nameWidget = self.TextBlock_ItemName
	if not nameWidget and self.GetWidgetFromName then
		pcall(function() nameWidget = self:GetWidgetFromName("TextBlock_ItemName") end)
		if nameWidget then self.TextBlock_ItemName = nameWidget end
	end
	if nameWidget then
		local displayName = (type(overrideName) == "string" and overrideName ~= "") and overrideName or ResolveItemDisplayName(itemID)
		pcall(function()
			nameWidget:SetVisibility(ESlateVisibility.HitTestInvisible)
			nameWidget:SetText(displayName)
		end)
	end

	-- 已领取显示遮罩画板，未领取隐藏（Image_iconGet 不再由代码控制）
	local collapsedVisibility = isReceived and ESlateVisibility.Visible or ESlateVisibility.Collapsed

	if self.CanvasPanel_Get then
		self.CanvasPanel_Get:SetVisibility(collapsedVisibility)
	end
end

return Mail_Item_UIBP
