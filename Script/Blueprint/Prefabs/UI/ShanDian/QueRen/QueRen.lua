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

function QueRen:Construct()
    ugcprint("QueRen:Construct")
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
	
	-- [Editor Generated Lua] BindingProperty Begin:
	self.Image_130:BindingProperty("Brush", self.Image_130_Brush, self);
	
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:

	-- [Editor Generated Lua] BindingEvent End;
end

--- 外部调用：根据商品行名加载数据并刷新UI显示
---@param RowName string 商品行名（如 "JYKX"、"WMDGK" 等）
function QueRen:LoadProductData(RowName)
	ugcprint("【QueRen+LoadProductData】=== 开始[加载商品数据] ===, RowName=" .. tostring(RowName))
	if not RowName or RowName == "" then
		ugcprint("【QueRen+LoadProductData】错误: RowName为空")
		return
	end
	self._productRowName = RowName
	
	-- 初始化数据表路径
	local DataTablePath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Data/Table/Customized/Shop.Shop')
	ugcprint("【QueRen+LoadProductData】DataTablePath=" .. tostring(DataTablePath))
	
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
	ugcprint("【QueRen+LoadProductData】数据表读取成功")
	
	-- 提取各列数据
	self._productItemID = rowData.ItemID or 0
	self._productPrice = rowData.Price or 0
	self._productIntroduction = rowData.Introduction or ""
	self._productCount = 1  -- 重置购买数量
	ugcprint("【QueRen+LoadProductData】数据层: ItemID=" .. tostring(self._productItemID) .. ", Price=" .. tostring(self._productPrice) .. ", Introduction=" .. tostring(self._productIntroduction))
	
	-- 设置纹理（rowData.Texture是UObject，通过Brush绑定显示）
	local texObj = rowData.Texture
	ugcprint("【QueRen+LoadProductData】Texture对象类型=" .. type(texObj) .. ", tostring=" .. tostring(texObj))
	self._productTexture = texObj
	if texObj then
		-- 从tostring中提取资产路径用于购买接口Icon参数
		-- tostring格式: ud_object[Texture2D /pet_paradise/.../X.X @0x...]
		local fullStr = tostring(texObj)
		local assetPath = string.match(fullStr, " ([%S]+) @")
		self._productTexturePath = assetPath or ""
		ugcprint("【QueRen+LoadProductData】纹理已记录, 资产路径=" .. tostring(self._productTexturePath))
	else
		self._productTexturePath = ""
		ugcprint("【QueRen+LoadProductData】Texture列为空")
	end
	
	-- 设置文字显示（直接SetText）
	self.TextBlock_96:SetText(tostring(self._productIntroduction))
	self.TextBlock_299:SetText(tostring(self._productPrice))
	self.TextBlock_251:SetText(tostring(self._productCount))
	self.TextBlock_183:SetText(tostring(self._productPrice * self._productCount))
	ugcprint("【QueRen+LoadProductData】商品数据显示已刷新")
	ugcprint("【QueRen+LoadProductData】=== [加载商品数据]完毕 ===")
end

--- Image_130画笔绑定：显示商品纹理（从_productTexture读取）
---@param ReturnValue table 默认返回值
---@return table FSlateBrush
function QueRen:Image_130_Brush(ReturnValue)
	LimitedLog.UpdateState(self, "Image_130_Brush_Return", self._productTexture)
	LimitedLog.Print(self, "Image_130_Brush_Return", "【QueRen+Image_130_Brush】返回纹理, Texture=" .. tostring(self._productTexture))
	return { ResourceObject = self._productTexture };
end

--- Button_263释放事件：增加购买数量，点一下加1
function QueRen:Button_263_OnReleased()
	ugcprint("【QueRen+Button_263_OnReleased】=== 开始[增加购买数量] ===, 当前数量=" .. tostring(self._productCount))
	self._productCount = (self._productCount or 1) + 1
	-- 直接更新数量和总额文字
	self.TextBlock_251:SetText(tostring(self._productCount))
	self.TextBlock_183:SetText(tostring((self._productPrice or 0) * self._productCount))
	ugcprint("【QueRen+Button_263_OnReleased】数量已增加, 当前数量=" .. tostring(self._productCount))
	ugcprint("【QueRen+Button_263_OnReleased】=== [增加购买数量]完毕 ===")
	return nil;
end

--- Button_300释放事件：减少购买数量，点一下减1（不能小于1）
function QueRen:Button_300_OnReleased()
	ugcprint("【QueRen+Button_300_OnReleased】=== 开始[减少购买数量] ===, 当前数量=" .. tostring(self._productCount))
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

--- Button_75释放事件：使用BuyUGCPrivilegeCommodity2进行绿洲币购买
function QueRen:Button_75_OnReleased()
	ugcprint("【QueRen+Button_75_OnReleased】=== 开始[购买商品] ===, ItemID=" .. tostring(self._productItemID) .. ", Price=" .. tostring(self._productPrice))
	if self._productItemID == 0 or self._productItemID == nil then
		ugcprint("【QueRen+Button_75_OnReleased】错误: 商品ItemID无效，无法购买")
		return nil
	end
	-- 调用绿洲商品购买接口（客户端），参照ShanDian_FL模式
	UGCCommoditySystem.BuyUGCCommodity2(self._productItemID, self._productTexturePath, self._productIntroduction, self._productCount or 1)
	ugcprint("【QueRen+Button_75_OnReleased】购买请求已发送, ProductID=" .. tostring(self._productItemID) .. ", Icon=" .. tostring(self._productTexturePath) .. ", Desc=" .. tostring(self._productIntroduction) .. ", Count=" .. tostring(self._productCount))
	-- 购买完成后关闭自身UI
	CloseSelf(self)
	ugcprint("【QueRen+Button_75_OnReleased】=== [购买商品]完毕 ===")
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

return QueRen
