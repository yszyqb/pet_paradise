---@class QueRen_C:UUserWidget
---@field Button_75 UButton
---@field Button_165 UButton
---@field Button_263 UButton
---@field Button_300 UButton
---@field Image_60 UImage
---@field Image_130 UImage
---@field Image_196 UImage
---@field Image_211 UImage
---@field JiaGe_LvZhouBi JiaGe_LvZhouBi_C
---@field TextBlock_96 UTextBlock
---@field TextBlock_183 UTextBlock
---@field TextBlock_251 UTextBlock
---@field TextBlock_299 UTextBlock
--Edit Below--
local QueRen = { bInitDoOnce = false } 
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具
local CommodityIconHelper = require("Script.Common.Utils.CommodityIconHelper") -- 绿洲币商品图标路径解析（官方二级确认弹窗用）
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）
local CF_FWDRPC = require("Script.Blueprint.CF_FWDRPC") -- 复用工程内客户端提示通道 ClientShowTiShi

-- ============================================================================
-- G8 商城「最大数量」统一工具（QueRen 系列弹窗共用，实现只此一份，禁止各文件复制）
-- 引用方式：local BuyMax = require("Script.Blueprint.Prefabs.UI.ShanDian.QueRen.QueRen").BuyMax
--   ① LuaInit 里指定 self._currencyKind（Ticket=绿洲币 / Gold=金币）
--   ② Construct 里调 BuyMax.BindMaxButton(self)（蓝图存在候选控件才真正绑定）
--   ③ +1 / -1 按钮改调 BuyMax.StepCount(self, ±1)，并定义 self:MaxProductCount()
-- 最大值公式：min(限购剩余, floor(货币余额 / 实际单价), 背包可容纳份数)
-- ============================================================================
local BuyMax = {}

BuyMax.MIN_COUNT = 1 -- 购买数量下限（沿用既有规则：不能小于 1）
BuyMax.CURRENCY_TICKET = "Ticket" -- 绿洲币（UGCCommoditySystem.GetTicket）
BuyMax.CURRENCY_GOLD = "Gold" -- 金币（玩家属性 Gold）
BuyMax.MAX_BUTTON_NAMES = { "Button_Max", "Button_MaxCount", "Button_MaxBuy", "Button_MaxPurchase" } -- 「最大」按钮候选控件名，蓝图里有哪个就绑哪个

--- 安全读取控件实例（控件不存在时返回 nil，不抛错）
local function SafeGetWidget(self, name)
	if not self or type(name) ~= "string" or name == "" then
		return nil
	end
	local ok, widget = pcall(function()
		return self[name]
	end)
	if ok then
		return widget
	end
	return nil
end

--- 取本地玩家控制器与 Pawn（取不到返回 nil，不抛错）
function BuyMax.GetLocalPlayer(self)
	local controller = nil
	local ok, value = pcall(function()
		return UGCGameSystem.GetLocalPlayerController()
	end)
	if ok and value then
		controller = value
	else
		ok, value = pcall(function()
			return STExtraGameplayStatics.GetFirstPlayerController(self)
		end)
		if ok then
			controller = value
		end
	end
	local pawn = nil
	if controller then
		ok, value = pcall(function()
			return UGCGameSystem.GetPlayerPawnByPlayerController(controller)
		end)
		if ok then
			pawn = value
		end
	end
	return controller, pawn
end

--- 当前弹窗使用的货币类型（默认金币；弹窗在 LuaInit 里显式指定）
function BuyMax.GetCurrencyKind(self)
	return self._currencyKind or BuyMax.CURRENCY_GOLD
end

--- 读取货币余额；失败返回 0 并带上原因（不弹任何提示）
function BuyMax.GetCurrencyBalance(self)
	local kind = BuyMax.GetCurrencyKind(self)
	local controller, pawn = BuyMax.GetLocalPlayer(self)
	if kind == BuyMax.CURRENCY_TICKET then
		local playerKey = nil
		if controller then
			local ok, key = pcall(function()
				return controller.PlayerKey
			end)
			if ok then
				playerKey = key
			end
		end
		if not playerKey then
			return 0, "ticket_no_playerkey"
		end
		local ok, ticket = pcall(function()
			return UGCCommoditySystem.GetTicket(playerKey)
		end)
		if not ok then
			return 0, "ticket_api_error"
		end
		return tonumber(ticket) or 0, nil
	end
	if not pawn then
		return 0, "gold_no_pawn"
	end
	local ok, gold = pcall(function()
		return UGCAttributeSystem.GetGameAttributeValue(pawn, "Gold")
	end)
	if not ok then
		return 0, "gold_api_error"
	end
	return tonumber(gold) or 0, nil
end

--- 实际单价：只用于算最大份数；界面上的单价/总价仍按表价显示（不改既有文案口径）
function BuyMax.GetPayableUnitPrice(self)
	local tablePrice = tonumber(self._productPrice) or 0
	if BuyMax.GetCurrencyKind(self) ~= BuyMax.CURRENCY_TICKET then
		return tablePrice
	end
	local productID = tonumber(self._productItemID)
	if not productID or productID <= 0 then
		return tablePrice
	end
	-- 官方口径：绿洲币售价要用 GetSellingPriceAfterDiscount（可能带折扣）；取不到就回落表价
	local ok, price = pcall(function()
		return UGCCommoditySystem.GetSellingPriceAfterDiscount(productID)
	end)
	if ok and tonumber(price) and tonumber(price) > 0 then
		return tonumber(price)
	end
	return tablePrice
end

--- 背包还能放多少「份」该商品；无法判定时返回 nil（表示该项不参与限制）
function BuyMax.GetBackpackRoomUnits(self)
	local itemID = tonumber(self._productItemID)
	if not itemID or itemID <= 0 then
		return nil
	end
	local _, pawn = BuyMax.GetLocalPlayer(self)
	if not pawn then
		return nil
	end
	local okCapacity, capacity = pcall(function()
		return UGCBackpackSystemV2.GetCellCapacity(pawn)
	end)
	local okUsed, used = pcall(function()
		return UGCBackpackSystemV2.GetCellItemCount(pawn)
	end)
	capacity = okCapacity and tonumber(capacity) or nil
	used = okUsed and tonumber(used) or nil
	if not capacity or not used then
		return nil
	end
	local freeCells = math.max(math.floor(capacity) - math.floor(used), 0) -- 空格子数
	-- 最大堆叠数查不到时返回 nil（该商品 ID 可能不是背包物品 ID，例如绿洲币用商品 ID 9000xxx）：
	-- 宁可让「背包容量」这项不参与限制，也不要按「每格 1 个」硬算而把最大数量算小。
	local okStack, maxStack = pcall(function()
		return UGCItemSystemV2.GetItemMaxNumberOfStacksV2(itemID)
	end)
	if not okStack or not tonumber(maxStack) or tonumber(maxStack) < 1 then
		return nil
	end
	local stack = math.floor(tonumber(maxStack))
	local current = 0
	local okCount, count = pcall(function()
		return UGCBackpackSystemV2.GetItemCountV2(pawn, itemID)
	end)
	if okCount and tonumber(count) and tonumber(count) > 0 then
		current = math.floor(tonumber(count))
	end
	local partialRoom = 0 -- 已有未满堆叠里还能塞的数量
	local remainder = current % stack
	if remainder ~= 0 then
		partialRoom = stack - remainder
	end
	return freeCells * stack + partialRoom
end

--- 绿洲币商品限购剩余次数：兼容字典键与数组结构 GetUGCProductList()
function BuyMax.GetTicketLimitRemain(self)
	local productID = tonumber(self._productItemID)
	if not productID or productID <= 0 then
		return nil
	end
	local ok, list = pcall(function()
		return UGCCommoditySystem.GetUGCProductList()
	end)
	if not ok or type(list) ~= "table" then
		return nil
	end
	local entry = list[productID] or list[tostring(productID)]
	if type(entry) ~= "table" then
		for _, v in ipairs(list) do
			if type(v) == "table" and tonumber(v.ProductID) == productID then
				entry = v
				break
			end
		end
	end
	if type(entry) ~= "table" then
		return nil -- 不在限购列表内 → 视为不限购
	end
	local remain = tonumber(entry.BuyProductLimitCount)
	if remain == nil then
		return nil
	end
	return math.max(math.floor(remain), 0)
end

--- 限购剩余：绿洲币走官方接口；金币商城走表里 DailyPurchaseLimit（<=0 视为不限购）
function BuyMax.GetLimitRemain(self)
	if BuyMax.GetCurrencyKind(self) == BuyMax.CURRENCY_TICKET then
		return BuyMax.GetTicketLimitRemain(self)
	end
	local configured = tonumber(self._productPurchaseLimit)
	if configured and configured > 0 then
		return math.floor(configured)
	end
	return nil
end

--- 计算当前可买的最大份数，返回 (数量, 明细)；没有上限的项不参与比较
function BuyMax.ComputeMaxCount(self)
	local detail = { Currency = 0, UnitPrice = 0, Afford = nil, Backpack = nil, Limit = nil, Reason = "" }
	local unitPrice = BuyMax.GetPayableUnitPrice(self)
	detail.UnitPrice = unitPrice
	local currency, currencyError = BuyMax.GetCurrencyBalance(self)
	detail.Currency = currency

	local maxCount = nil
	if unitPrice > 0 then
		local afford = math.floor(currency / unitPrice)
		detail.Afford = afford
		maxCount = afford
	else
		detail.Reason = currencyError or "unit_price_invalid"
	end

	local backpackRoom = BuyMax.GetBackpackRoomUnits(self)
	detail.Backpack = backpackRoom
	if backpackRoom ~= nil and (maxCount == nil or backpackRoom < maxCount) then
		maxCount = backpackRoom
	end

	local limitRemain = BuyMax.GetLimitRemain(self)
	detail.Limit = limitRemain
	if limitRemain ~= nil and (maxCount == nil or limitRemain < maxCount) then
		maxCount = limitRemain
	end

	if maxCount == nil then
		if detail.Reason == "" then
			detail.Reason = "no_upper_bound"
		end
		return BuyMax.MIN_COUNT, detail
	end
	maxCount = math.floor(maxCount)
	if maxCount < BuyMax.MIN_COUNT then
		-- 货币不足 / 背包满：数量保持下限 1，不弹失败提示，交给原有购买流程兜底
		if detail.Reason == "" then
			detail.Reason = "cannot_afford_or_full"
		end
		return BuyMax.MIN_COUNT, detail
	end
	return maxCount, detail
end

--- 统一刷新数量与总价文本（总价沿用「表价 × 数量」，与改动前显示口径一致）
function BuyMax.RefreshCountDisplay(self, count)
	count = math.floor(tonumber(count) or BuyMax.MIN_COUNT)
	if count < BuyMax.MIN_COUNT then
		count = BuyMax.MIN_COUNT
	end
	self._productCount = count
	if self.TextBlock_251 then
		self.TextBlock_251:SetText(tostring(count))
	end
	if self.TextBlock_183 then
		self.TextBlock_183:SetText(tostring((tonumber(self._productPrice) or 0) * count))
	end
	return count
end

--- +1 / -1 统一入口：结果夹在 [下限, 最大可买]
function BuyMax.StepCount(self, delta)
	local maxCount = BuyMax.ComputeMaxCount(self)
	local nextCount = (tonumber(self._productCount) or BuyMax.MIN_COUNT) + (tonumber(delta) or 0)
	if nextCount > maxCount then
		nextCount = maxCount
	end
	if nextCount < BuyMax.MIN_COUNT then
		nextCount = BuyMax.MIN_COUNT
	end
	return BuyMax.RefreshCountDisplay(self, nextCount)
end

--- 「最大」统一入口：数量直接拉到当前可买上限
function BuyMax.ApplyMaxCount(self)
	local maxCount, detail = BuyMax.ComputeMaxCount(self)
	ugcprint("【BuyMax+ApplyMaxCount】数据: Row=" .. tostring(self._productRowName) .. ", CurrencyKind=" .. tostring(BuyMax.GetCurrencyKind(self)) .. ", 余额=" .. tostring(detail.Currency) .. ", 单价=" .. tostring(detail.UnitPrice) .. ", 可买=" .. tostring(detail.Afford) .. ", 背包=" .. tostring(detail.Backpack) .. ", 限购=" .. tostring(detail.Limit) .. ", Max=" .. tostring(maxCount) .. ", Reason=" .. tostring(detail.Reason))
	return BuyMax.RefreshCountDisplay(self, maxCount)
end

--- 绑定「最大」按钮：蓝图存在候选控件名才绑，不存在不影响既有逻辑
function BuyMax.BindMaxButton(self)
	for _, name in ipairs(BuyMax.MAX_BUTTON_NAMES) do
		local widget = SafeGetWidget(self, name)
		if widget then
			local ok, err = pcall(function()
				widget.OnReleased:Add(self.MaxProductCount, self)
			end)
			if ok then
				ugcprint("【BuyMax+BindMaxButton】出口: 已绑定最大按钮 " .. tostring(name))
			else
				ugcprint("【BuyMax+BindMaxButton】错误: 最大按钮绑定失败 " .. tostring(name) .. ", Error=" .. tostring(err))
			end
		end
	end
end

function QueRen:Construct()
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Enter("QueRen") end)
	self:InitMotion()
    --[[ output log disabled ]]
	self:LuaInit();
	self.Button_263.OnReleased:Add(self.Button_263_OnReleased, self);
	self.Button_300.OnReleased:Add(self.Button_300_OnReleased, self);
	self.Button_75.OnReleased:Add(self.Button_75_OnReleased, self);
	self.Button_165.OnReleased:Add(self.Button_165_OnReleased, self);
	self.Image_211.OnMouseButtonDownEvent:Bind(self.Image_211_OnMouseButtonDownEvent, self);
	BuyMax.BindMaxButton(self); -- G8：蓝图存在 Button_Max 时才绑定「最大」按钮
end


-- function QueRen:Tick(MyGeometry, InDeltaTime)

-- end

-- function QueRen:Destruct()
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("QueRen") end)

-- end

-- [Editor Generated Lua] function define Begin:
function QueRen:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	self._productTexture = nil
	self._productIntroduction = ""
	self._productPrice = 0
	self._productItemID = 0
	self._productRowName = ""
	self._productCount = 1  -- 购买数量，初始为1
	self._currencyKind = BuyMax.CURRENCY_TICKET -- G8：本弹窗走绿洲币（UGCCommoditySystem），最大数量按绿洲币余额算
	self._productPurchaseLimit = 0 -- G8：Shop 表无限购列，绿洲币限购改走官方 GetUGCProductList
	
	-- [Editor Generated Lua] BindingProperty Begin:
	self.Image_130:BindingProperty("Brush", self.Image_130_Brush, self);
	
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:

	-- [Editor Generated Lua] BindingEvent End;
end

--- 外部调用：根据商品行名加载数据并刷新UI显示
---@param RowName string 商品行名（如 "JYKX"、"WMDGK" 等）
function QueRen:LoadProductData(RowName)
	--[[ output log disabled ]]
	if not RowName or RowName == "" then
		ugcprint("【QueRen+LoadProductData】错误: RowName为空")
		return
	end
	self._productRowName = RowName
	
	-- 初始化数据表路径
	local DataTablePath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Data/Table/Customized/Shop.Shop')
	--[[ output log disabled ]]
	
	-- 从Shop数据表读取行数据
	local rowData = nil
	local success, result = pcall(function()
		return UGCGameSystem.GetTableDataByRowName(DataTablePath, RowName)
	end)
	if not success then
		ugcprint("【QueRen+LoadProductData】错误: pcall异常, error=" .. tostring(result))
		return
	end
	if not result then
		ugcprint("【QueRen+LoadProductData】错误: GetTableDataByRowName返回nil, RowName=" .. tostring(RowName))
		return
	end
	rowData = result
	--[[ output log disabled ]]
	
	-- 提取各列数据
	self._productItemID = rowData.ItemID or 0
	self._productPrice = rowData.Price or 0
	self._productIntroduction = rowData.Introduction or ""
	self._productCount = 1  -- 重置购买数量
	--[[ output log disabled ]]
	
	-- 设置纹理（rowData.Texture是UObject，通过Brush绑定显示）
	local texObj = rowData.Texture
	--[[ output log disabled ]]
	self._productTexture = texObj
	if texObj then
		-- 从 Texture 对象解析资产路径，供官方二级确认弹窗的 Icon 参数使用。
		-- 旧写法 `string.match(tostring(texObj), " ([%S]+) @")` 依赖对象描述串的具体格式，
		-- 格式一变就静默拿到 ""，官方弹窗随即回落成 UGCObject.ItemSmallIcon，
		-- 于是自定义确认弹窗（Brush 直接绑 Texture 对象）与官方弹窗显示两张不同的图。
		-- 统一改走 CommodityIconHelper：优先引擎 GetPathName 接口，tostring 只作最后兜底。
		self._productTexturePath = CommodityIconHelper.ResolveTexturePath(texObj)
		--[[ output log disabled ]]
	else
		self._productTexturePath = ""
		--[[ output log disabled ]]
	end
	
	-- 设置文字显示（直接SetText）
	self.TextBlock_96:SetText(tostring(self._productIntroduction))
	self.TextBlock_299:SetText(tostring(self._productPrice))
	self.TextBlock_251:SetText(tostring(self._productCount))
	self.TextBlock_183:SetText(tostring(self._productPrice * self._productCount))
	--[[ output log disabled ]]
	--[[ output log disabled ]]
end

--- Image_130画笔绑定：显示商品纹理（从_productTexture读取）
---@param ReturnValue table 默认返回值
---@return table FSlateBrush
function QueRen:Image_130_Brush(ReturnValue)
	LimitedLog.UpdateState(self, "Image_130_Brush_Return", self._productTexture)
	--[[ output log disabled ]]
	return { ResourceObject = self._productTexture };
end

--- Button_263释放事件：增加购买数量，点一下加1（上限 = 限购剩余 / 货币可买 / 背包可容 的最小值）
function QueRen:Button_263_OnReleased()
	return BuyMax.StepCount(self, 1);
end

--- Button_300释放事件：减少购买数量，点一下减1（不能小于1）
function QueRen:Button_300_OnReleased()
	local newCount = (self._productCount or 1) - 1
	if newCount < BuyMax.MIN_COUNT then
		return nil
	end
	return BuyMax.StepCount(self, -1);
end

--- G8「最大」入口：数量直接拉到当前可买上限（由蓝图 Button_Max 或外部脚本调用）
function QueRen:MaxProductCount()
	return BuyMax.ApplyMaxCount(self);
end

local function CloseSelf(self)
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("QueRen") end)
	--[[ output log disabled ]]
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	--[[ output log disabled ]]
	--[[ output log disabled ]]
end

--- Button_75释放事件：使用BuyUGCPrivilegeCommodity2进行绿洲币购买
function QueRen:Button_75_OnReleased()
	--[[ output log disabled ]]
	if self._productItemID == 0 or self._productItemID == nil then
		ugcprint("【QueRen+Button_75_OnReleased】错误: 商品ItemID无效，无法购买")
		return nil
	end

	-- 购买前容量检测：背包格子已满时直接拦截，避免"扣币不到账"。
	-- 官方依据：UGCBackpackSystemV2.IsCellCapacityFull(Player)，生效范围 服务器&客户端。
	local PlayerController = UGCGameSystem.GetLocalPlayerController()
	if not PlayerController then
		ugcprint("【QueRen+Button_75_OnReleased】错误: 未取到本地控制器，取消购买, itemID=" .. tostring(self._productItemID))
		return nil
	end
	local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController)
	if not PlayerPawn then
		ugcprint("【QueRen+Button_75_OnReleased】错误: 未取到玩家Pawn，取消购买, itemID=" .. tostring(self._productItemID))
		return nil
	end

	local capacityOk, isFull = pcall(function()
		return UGCBackpackSystemV2.IsCellCapacityFull(PlayerPawn)
	end)
	if not capacityOk then
		-- 容量查询失败属于严重前置异常，必须中断购买并打印原因，禁止静默继续扣币
		ugcprint("【QueRen+Button_75_OnReleased】错误: 背包容量查询失败，已中断购买, itemID=" .. tostring(self._productItemID) .. ", error=" .. tostring(isFull))
		CF_FWDRPC.ClientShowTiShi(PlayerController, "背包状态异常，请稍后重试")
		return nil
	end
	if isFull == true then
		ugcprint("【QueRen+Button_75_OnReleased】分支: 背包已满，拦截购买, itemID=" .. tostring(self._productItemID) .. ", count=" .. tostring(self._productCount or 1))
		CF_FWDRPC.ClientShowTiShi(PlayerController, "背包已满，请先清理背包再购买")
		return nil
	end

	-- 调用绿洲商品购买接口（客户端），参照ShanDian_FL模式
	ugcprint("【QueRen+Button_75_OnReleased】关键数据: 容量校验通过，发起购买, itemID=" .. tostring(self._productItemID) .. ", count=" .. tostring(self._productCount or 1))
	CommodityIconHelper.Buy(self._productItemID, self._productTexture, self._productIntroduction, self._productCount or 1, "QueRen")
	--[[ output log disabled ]]
	-- 购买完成后关闭自身UI
	CloseSelf(self)
	--[[ output log disabled ]]
	return nil;
end



--- Button_165释放事件：关闭自身UI
function QueRen:Button_165_OnReleased()
	ugcprint("【QueRen+Button_165_OnReleased】=== 开始[关闭UI按钮] ===")
	CloseSelf(self)
	ugcprint("【QueRen+Button_165_OnReleased】=== [关闭UI按钮]完毕 ===")
	return nil;
end

--- Image_211鼠标点击事件：关闭自身UI
function QueRen:Image_211_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【QueRen+Image_211_OnMouseButtonDownEvent】=== 开始[关闭UI按钮] ===")
	CloseSelf(self)
	ugcprint("【QueRen+Image_211_OnMouseButtonDownEvent】=== [关闭UI按钮]完毕 ===")
	return nil;
end

--- 动效初始化：面板入场缓动 + 交互反馈绑定。
--- 仅做展示层反馈：BindButton 内部用事件追加（Add）而非覆盖，不影响既有点击逻辑；
--- 面板入场只改渲染属性（缩放/透明度），不触碰任何业务数据。
function QueRen:InitMotion()
	UIMotionKit.PlayPanelOpen(self, self)
	if self.Button_75 then
		UIMotionKit.BindButton(self, self.Button_75, { ExtraKey = "button_75" })
	end
	if self.Button_165 then
		UIMotionKit.BindButton(self, self.Button_165, { ExtraKey = "button_165" })
	end
	if self.Button_263 then
		UIMotionKit.BindButton(self, self.Button_263, { ExtraKey = "button_263" })
	end
	if self.Button_300 then
		UIMotionKit.BindButton(self, self.Button_300, { ExtraKey = "button_300" })
	end
end

--- 销毁时释放本界面动效句柄，避免控件销毁后 Tween 回调悬挂。
function QueRen:Destruct()
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("QueRen") end)
	UIMotionKit.Release(self)
end

--- 导出 G8 最大数量工具：QueRen 系列其它弹窗 require 本文件后取 .BuyMax，共用同一套实现
QueRen.BuyMax = BuyMax

return QueRen
