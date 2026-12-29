---@class QueRenDJJB_C:UUserWidget
---@field Button_75 UButton
---@field Button_165 UButton
---@field Button_263 UButton
---@field Button_300 UButton
---@field Image_60 UImage
---@field Image_130 UImage
---@field Image_196 UImage
---@field Image_211 UImage
---@field JiaGe_JingBi JiaGe_JingBi_C
---@field TextBlock_96 UTextBlock
---@field TextBlock_183 UTextBlock
---@field TextBlock_251 UTextBlock
---@field TextBlock_299 UTextBlock
--Edit Below--
local CF_FWDRPC = require("Script.Blueprint.CF_FWDRPC")
local CommodityIconHelper = require("Script.Common.Utils.CommodityIconHelper") -- 绿洲币商品图标路径解析（官方二级确认弹窗用）
local BuyMax = require("Script.Blueprint.Prefabs.UI.ShanDian.QueRen.QueRen").BuyMax -- G8 最大数量统一工具（与 QueRen.lua 共用同一份实现）
local QueRenDJJB = { bInitDoOnce = false } 
function QueRenDJJB:Construct()
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Enter("QueRenDJJB") end)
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

-- end

-- [Editor Generated Lua] function define Begin:
function QueRenDJJB:LuaInit()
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
	self._currencyKind = BuyMax.CURRENCY_GOLD -- G8：本弹窗走金币（玩家属性 Gold），最大数量按金币余额算
	self._productPurchaseLimit = 0 -- G8：CoinShop 表 DailyPurchaseLimit（<=0 视为不限购）
	
	-- [Editor Generated Lua] BindingProperty Begin:
	self.Image_130:BindingProperty("Brush", self.Image_130_Brush, self);
	
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:

	-- [Editor Generated Lua] BindingEvent End;
end

--- 外部调用：根据商品行名加载数据并刷新UI显示
---@param RowName string 商品行名（如 "JYKX"、"WMDGK" 等）
function QueRenDJJB:LoadProductData(RowName)
	--[[ output log disabled ]]
	if not RowName or RowName == "" then
		ugcprint("【QueRenDJJB+LoadProductData】错误: RowName为空")
		return
	end
	self._productRowName = RowName
	
	-- 初始化数据表路径
	local DataTablePath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Data/Table/Customized/CoinShop.CoinShop')
	--[[ output log disabled ]]
	
	-- 从Shop数据表读取行数据
	local rowData = nil
	local success, result = pcall(function()
		return UGCGameSystem.GetTableDataByRowName(DataTablePath, RowName)
	end)
	if not success then
		ugcprint("【QueRenDJJB+LoadProductData】错误: pcall异常, error=" .. tostring(result))
		return
	end
	if not result then
		ugcprint("【QueRenDJJB+LoadProductData】错误: GetTableDataByRowName返回nil, RowName=" .. tostring(RowName))
		return
	end
	rowData = result
	--[[ output log disabled ]]
	
	-- 提取各列数据
	self._productItemID = rowData.ID or 0
	self._productPrice = rowData.Price or 0
	self._productIntroduction = rowData.Introduction or ""
	self._productCount = 1  -- 重置购买数量
	self._productPurchaseLimit = tonumber(rowData.DailyPurchaseLimit) or 0 -- G8：金币商城日限购列（<=0 视为不限购）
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
function QueRenDJJB:Image_130_Brush(ReturnValue)
	-- ugcprint("【QueRenDJJB+Image_130_Brush】返回纹理, Texture=" .. tostring(self._productTexture))
	return { ResourceObject = self._productTexture };
end

--- Button_263释放事件：增加购买数量，点一下加1（上限 = 限购剩余 / 货币可买 / 背包可容 的最小值）
function QueRenDJJB:Button_263_OnReleased()
	return BuyMax.StepCount(self, 1);
end

--- Button_300释放事件：减少购买数量，点一下减1（不能小于1）
function QueRenDJJB:Button_300_OnReleased()
	local newCount = (self._productCount or 1) - 1
	if newCount < BuyMax.MIN_COUNT then
		return nil
	end
	return BuyMax.StepCount(self, -1);
end

--- G8「最大」入口：数量直接拉到当前可买上限（由蓝图 Button_Max 或外部脚本调用）
function QueRenDJJB:MaxProductCount()
	return BuyMax.ApplyMaxCount(self);
end

local function CloseSelf(self)
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("QueRenDJJB") end)
	--[[ output log disabled ]]
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	--[[ output log disabled ]]
	--[[ output log disabled ]]
end

--- Button_75释放事件：使用金币购买CoinShop表中的道具
---客户端执行：获取Pawn→检查金币→调用服务端RPC扣除金币→添加物品→关闭UI
function QueRenDJJB:Button_75_OnReleased()
	--[[ output log disabled ]]

	-- 数据层：记录当前购买上下文
	--[[ output log disabled ]]




	-- 校验物品ID
	if not self._productItemID or self._productItemID <= 0 then
		ugcprint("【QueRen+Button_75_OnReleased】错误: 物品ID无效，无法购买")
		--[[ output log disabled ]]
		return
	end

	-- 获取玩家Controller和Pawn
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【QueRen+Button_75_OnReleased】错误: 无法获取PlayerController")
		--[[ output log disabled ]]
		return
	end

	local PlayerPawn = PlayerController:K2_GetPawn()
	if not PlayerPawn then
		ugcprint("【QueRen+Button_75_OnReleased】错误: 无法获取PlayerPawn")
		--[[ output log disabled ]]
		return
	end
	--[[ output log disabled ]]

	-- 计算总价
	local totalPrice = (self._productPrice or 0) * (self._productCount or 1)
	--[[ output log disabled ]]

	-- 客户端预检金币（双端GetGameAttributeValue可用）
	local currentGold = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "Gold") or 0
	--[[ output log disabled ]]
	if currentGold < totalPrice then
		--[[ output log disabled ]]
		CF_FWDRPC("ClientShowTiShi", PlayerController, "金币不足")
		--[[ output log disabled ]]
		return
	end

	-- 调用服务端RPC：扣除金币+添加物品
	local rpcResult = UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController,
		"KHDRPC_Call", "ServerRPC_BuyItemFromCoinShop",
		self._productItemID,
		self._productCount,
		totalPrice)
	--[[ output log disabled ]]

	-- 关闭确认购买UI
	CloseSelf(self)

	--[[ output log disabled ]]
	return nil;
end



--- Button_165释放事件：关闭自身UI
function QueRenDJJB:Button_165_OnReleased()
	ugcprint("【QueRenDJJB+Button_165_OnReleased】=== 开始[关闭UI按钮] ===")
	CloseSelf(self)
	ugcprint("【QueRenDJJB+Button_165_OnReleased】=== [关闭UI按钮]完毕 ===")
	return nil;
end

--- Image_211鼠标点击事件：关闭自身UI
function QueRenDJJB:Image_211_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【QueRenDJJB+Image_211_OnMouseButtonDownEvent】=== 开始[关闭UI按钮] ===")
	CloseSelf(self)
	ugcprint("【QueRenDJJB+Image_211_OnMouseButtonDownEvent】=== [关闭UI按钮]完毕 ===")
	return nil;
end

function QueRenDJJB:Destruct()
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("QueRenDJJB") end)
end

return QueRenDJJB