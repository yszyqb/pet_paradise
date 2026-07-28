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
local QueRenDJJB = { bInitDoOnce = false } 
function QueRenDJJB:Construct()
    ugcprint("QueRenDJJB:Construct")
	self:LuaInit();
	self.Button_263.OnReleased:Add(self.Button_263_OnReleased, self);
	self.Button_300.OnReleased:Add(self.Button_300_OnReleased, self);
	self.Button_75.OnReleased:Add(self.Button_75_OnReleased, self);
	self.Button_165.OnReleased:Add(self.Button_165_OnReleased, self);
	self.Image_211.OnMouseButtonDownEvent:Bind(self.Image_211_OnMouseButtonDownEvent, self);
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
	
	-- [Editor Generated Lua] BindingProperty Begin:
	self.Image_130:BindingProperty("Brush", self.Image_130_Brush, self);
	
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:

	-- [Editor Generated Lua] BindingEvent End;
end

--- 外部调用：根据商品行名加载数据并刷新UI显示
---@param RowName string 商品行名（如 "JYKX"、"WMDGK" 等）
function QueRenDJJB:LoadProductData(RowName)
	ugcprint("【QueRenDJJB+LoadProductData】=== 开始[加载商品数据] ===, RowName=" .. tostring(RowName))
	if not RowName or RowName == "" then
		ugcprint("【QueRenDJJB+LoadProductData】错误: RowName为空")
		return
	end
	self._productRowName = RowName
	
	-- 初始化数据表路径
	local DataTablePath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Data/Table/Customized/CoinShop.CoinShop')
	ugcprint("【QueRenDJJB+LoadProductData】DataTablePath=" .. tostring(DataTablePath))
	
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
	ugcprint("【QueRenDJJB+LoadProductData】数据表读取成功")
	
	-- 提取各列数据
	self._productItemID = rowData.ID or 0
	self._productPrice = rowData.Price or 0
	self._productIntroduction = rowData.Introduction or ""
	self._productCount = 1  -- 重置购买数量
	ugcprint("【QueRenDJJB+LoadProductData】数据层: ItemID=" .. tostring(self._productItemID) .. ", Price=" .. tostring(self._productPrice) .. ", Introduction=" .. tostring(self._productIntroduction))
	
	-- 设置纹理（rowData.Texture是UObject，通过Brush绑定显示）
	local texObj = rowData.Texture
	ugcprint("【QueRenDJJB+LoadProductData】Texture对象类型=" .. type(texObj) .. ", tostring=" .. tostring(texObj))
	self._productTexture = texObj
	if texObj then
		-- 从tostring中提取资产路径用于购买接口Icon参数
		-- tostring格式: ud_object[Texture2D /pet_paradise/.../X.X @0x...]
		local fullStr = tostring(texObj)
		local assetPath = string.match(fullStr, " ([%S]+) @")
		self._productTexturePath = assetPath or ""
		ugcprint("【QueRenDJJB+LoadProductData】纹理已记录, 资产路径=" .. tostring(self._productTexturePath))
	else
		self._productTexturePath = ""
		ugcprint("【QueRenDJJB+LoadProductData】Texture列为空")
	end
	
	-- 设置文字显示（直接SetText）
	self.TextBlock_96:SetText(tostring(self._productIntroduction))
	self.TextBlock_299:SetText(tostring(self._productPrice))
	self.TextBlock_251:SetText(tostring(self._productCount))
	self.TextBlock_183:SetText(tostring(self._productPrice * self._productCount))
	ugcprint("【QueRenDJJB+LoadProductData】商品数据显示已刷新")
	ugcprint("【QueRenDJJB+LoadProductData】=== [加载商品数据]完毕 ===")
end

--- Image_130画笔绑定：显示商品纹理（从_productTexture读取）
---@param ReturnValue table 默认返回值
---@return table FSlateBrush
function QueRenDJJB:Image_130_Brush(ReturnValue)
	-- ugcprint("【QueRenDJJB+Image_130_Brush】返回纹理, Texture=" .. tostring(self._productTexture))
	return { ResourceObject = self._productTexture };
end

--- Button_263释放事件：增加购买数量，点一下加1
function QueRenDJJB:Button_263_OnReleased()
	ugcprint("【QueRenDJJB+Button_263_OnReleased】=== 开始[增加购买数量] ===, 当前数量=" .. tostring(self._productCount))
	self._productCount = (self._productCount or 1) + 1
	-- 直接更新数量和总额文字
	self.TextBlock_251:SetText(tostring(self._productCount))
	self.TextBlock_183:SetText(tostring((self._productPrice or 0) * self._productCount))
	ugcprint("【QueRen+Button_263_OnReleased】数量已增加, 当前数量=" .. tostring(self._productCount))
	ugcprint("【QueRen+Button_263_OnReleased】=== [增加购买数量]完毕 ===")
	return nil;
end

--- Button_300释放事件：减少购买数量，点一下减1（不能小于1）
function QueRenDJJB:Button_300_OnReleased()
	ugcprint("【QueRenDJJB+Button_300_OnReleased】=== 开始[减少购买数量] ===, 当前数量=" .. tostring(self._productCount))
	local newCount = (self._productCount or 1) - 1
	if newCount < 1 then
		ugcprint("【QueRen+Button_300_OnReleased】数量已到最小值1，无法继续减少")
		ugcprint("【QueRen+Button_300_OnReleased】=== [减少购买数量]完毕(已达最小值) ===")
		return nil
	end
	self._productCount = newCount
	-- 直接更新数量和总额文字
	self.TextBlock_251:SetText(tostring(self._productCount))
	self.TextBlock_183:SetText(tostring((self._productPrice or 0) * self._productCount))
	ugcprint("【QueRen+Button_300_OnReleased】数量已减少, 当前数量=" .. tostring(self._productCount))
	ugcprint("【QueRen+Button_300_OnReleased】=== [减少购买数量]完毕 ===")
	return nil;
end

local function CloseSelf(self)
	ugcprint("【QueRen+CloseSelf】=== 开始[关闭确认购买UI] ===")
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【QueRen+CloseSelf】确认购买UI已关闭")
	ugcprint("【QueRen+CloseSelf】=== [关闭确认购买UI]完毕 ===")
end

--- Button_75释放事件：使用金币购买CoinShop表中的道具
---客户端执行：获取Pawn→检查金币→调用服务端RPC扣除金币→添加物品→关闭UI
function QueRenDJJB:Button_75_OnReleased()
	ugcprint("【QueRenDJJB+Button_75_OnReleased】=== 开始[确认购买道具] ===")

	-- 数据层：记录当前购买上下文
	ugcprint("【QueRen+Button_75_OnReleased】数据层: _productItemID=" .. tostring(self._productItemID) ..
		", _productCount=" .. tostring(self._productCount) ..
		", _productPrice=" .. tostring(self._productPrice) ..
		", _productRowName=" .. tostring(self._productRowName))

	-- 校验物品ID
	if not self._productItemID or self._productItemID <= 0 then
		ugcprint("【QueRen+Button_75_OnReleased】错误: 物品ID无效，无法购买")
		ugcprint("【QueRen+Button_75_OnReleased】=== [确认购买道具]完毕(物品ID无效) ===")
		return
	end

	-- 获取玩家Controller和Pawn
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【QueRen+Button_75_OnReleased】错误: 无法获取PlayerController")
		ugcprint("【QueRen+Button_75_OnReleased】=== [确认购买道具]完毕(无PlayerController) ===")
		return
	end

	local PlayerPawn = PlayerController:K2_GetPawn()
	if not PlayerPawn then
		ugcprint("【QueRen+Button_75_OnReleased】错误: 无法获取PlayerPawn")
		ugcprint("【QueRen+Button_75_OnReleased】=== [确认购买道具]完毕(无PlayerPawn) ===")
		return
	end
	ugcprint("【QueRen+Button_75_OnReleased】PlayerPawn=" .. tostring(PlayerPawn))

	-- 计算总价
	local totalPrice = (self._productPrice or 0) * (self._productCount or 1)
	ugcprint("【QueRen+Button_75_OnReleased】总价计算: " .. tostring(self._productPrice) .. " * " .. tostring(self._productCount) .. " = " .. tostring(totalPrice))

	-- 客户端预检金币（双端GetGameAttributeValue可用）
	local currentGold = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "Gold") or 0
	ugcprint("【QueRen+Button_75_OnReleased】当前金币=" .. tostring(currentGold) .. ", 需要=" .. tostring(totalPrice))
	if currentGold < totalPrice then
		ugcprint("【QueRen+Button_75_OnReleased】金币不足，购买取消")
		CF_FWDRPC("ClientShowTiShi", PlayerController, "金币不足")
		ugcprint("【QueRen+Button_75_OnReleased】=== [确认购买道具]完毕(金币不足) ===")
		return
	end

	-- 调用服务端RPC：扣除金币+添加物品
	local rpcResult = UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController,
		"KHDRPC_Call", "ServerRPC_BuyItemFromCoinShop",
		self._productItemID,
		self._productCount,
		totalPrice)
	ugcprint("【QueRen+Button_75_OnReleased】RPC调用结果=" .. tostring(rpcResult))

	-- 关闭确认购买UI
	CloseSelf(self)

	ugcprint("【QueRenDJJB+Button_75_OnReleased】=== [确认购买道具]完毕(成功) ===")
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

return QueRenDJJB