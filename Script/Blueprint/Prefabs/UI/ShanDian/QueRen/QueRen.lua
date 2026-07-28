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
    --[[ output log disabled ]]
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
		-- 从tostring中提取资产路径用于购买接口Icon参数
		-- tostring格式: ud_object[Texture2D /pet_paradise/.../X.X @0x...]
		local fullStr = tostring(texObj)
		local assetPath = string.match(fullStr, " ([%S]+) @")
		self._productTexturePath = assetPath or ""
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

--- Button_263释放事件：增加购买数量，点一下加1
function QueRen:Button_263_OnReleased()
	--[[ output log disabled ]]
	self._productCount = (self._productCount or 1) + 1
	-- 直接更新数量和总额文字
	self.TextBlock_251:SetText(tostring(self._productCount))
	self.TextBlock_183:SetText(tostring((self._productPrice or 0) * self._productCount))
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	return nil;
end

--- Button_300释放事件：减少购买数量，点一下减1（不能小于1）
function QueRen:Button_300_OnReleased()
	--[[ output log disabled ]]
	local newCount = (self._productCount or 1) - 1
	if newCount < 1 then
		--[[ output log disabled ]]
		--[[ output log disabled ]]
		return nil
	end
	self._productCount = newCount
	-- 直接更新数量和总额文字
	self.TextBlock_251:SetText(tostring(self._productCount))
	self.TextBlock_183:SetText(tostring((self._productPrice or 0) * self._productCount))
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	return nil;
end

local function CloseSelf(self)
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
	-- 调用绿洲商品购买接口（客户端），参照ShanDian_FL模式
	UGCCommoditySystem.BuyUGCCommodity2(self._productItemID, self._productTexturePath, self._productIntroduction, self._productCount or 1)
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

return QueRen
