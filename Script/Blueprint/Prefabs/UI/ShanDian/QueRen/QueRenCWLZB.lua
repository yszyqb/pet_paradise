---@class QueRenCWLZB_C:UUserWidget
---@field Button_75 UButton
---@field Button_165 UButton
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
local QueRenCWLZB = { bInitDoOnce = false }
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具
local OASIS_PET_PURCHASE_BITS = {
	QLCWD = 1, -- 青龙宠物购买标记
	BHCWD = 2, -- 白虎宠物购买标记
	HLCWD = 4, -- 九尾狐宠物购买标记
}

--- 检查确认购买窗口中的商品是否已经售罄。
--- @param self QueRenCWLZB_C 确认购买窗口实例
--- @param rowName string 商品行名
--- @return boolean soldOut 是否已经售罄
local function IsOasisPetSoldOut(self, rowName)
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self) -- 当前本地玩家控制器
	local purchaseBit = OASIS_PET_PURCHASE_BITS[rowName] -- 当前商品对应的购买标记位
	local purchaseFlags = PlayerController and tonumber(PlayerController._oasisPetPurchaseFlags) or 0 -- 客户端同步到的三宠购买标记
	if not purchaseBit then
		return false
	end
	return math.floor(purchaseFlags / purchaseBit) % 2 == 1
end

function QueRenCWLZB:Construct()
    ugcprint("QueRenCWLZB:Construct")
	self:LuaInit();
	self.Button_75.OnReleased:Add(self.Button_75_OnReleased, self);
	self.Button_165.OnReleased:Add(self.Button_165_OnReleased, self);
	self.Image_211.OnMouseButtonDownEvent:Bind(self.Image_211_OnMouseButtonDownEvent, self);
end


-- function QueRenCWLZB:Tick(MyGeometry, InDeltaTime)

-- end

-- function QueRenCWLZB:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function QueRenCWLZB:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	self._productTexture = nil
	self._productIntroduction = ""
	self._productPrice = 0
	self._productItemID = 0      -- 商品ItemID（对应Shop表/CoinShop表的ItemID，用于BuyUGCCommodity2购买）
	self._productRowName = ""
 
	
	-- [Editor Generated Lua] BindingProperty Begin:
	self.Image_130:BindingProperty("Brush", self.Image_130_Brush, self);
	
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:

	-- [Editor Generated Lua] BindingEvent End;
end

--- 外部调用：根据商品行名加载数据并刷新UI显示
---@param RowName string 商品行名（如 "JYKX"、"WMDGK" 等）
function QueRenCWLZB:LoadProductData(RowName)
	ugcprint("【QueRenCWLZB+LoadProductData】=== 开始[加载商品数据] ===, RowName=" .. tostring(RowName))
	if not RowName or RowName == "" then
		ugcprint("【QueRenCWLZB+LoadProductData】错误: RowName为空")
		return
	end
	self._productRowName = RowName
	
	-- 初始化数据表路径（Shop表，RowName与宠物池表名一致）
	local DataTablePath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Data/Table/Customized/Shop.Shop')
	ugcprint("【QueRenCWLZB+LoadProductData】DataTablePath=" .. tostring(DataTablePath))
	
	-- 从Shop数据表读取行数据
	local rowData = nil
	local success, result = pcall(function()
		return UGCGameSystem.GetTableDataByRowName(DataTablePath, RowName)
	end)
	if not success then
		ugcprint("【QueRenCWLZB+LoadProductData】错误: pcall异常, error=" .. tostring(result))
		return
	end
	if not result then
		ugcprint("【QueRenCWLZB+LoadProductData】错误: GetTableDataByRowName返回nil, RowName=" .. tostring(RowName))
		return
	end
	rowData = result
	ugcprint("【QueRenCWLZB+LoadProductData】数据表读取成功")
	
	-- 提取各列数据
	self._productPrice = rowData.Price or 0
	self._productIntroduction = rowData.Introduction or ""
	self._productItemID = rowData.ItemID or 0  -- ItemID（用作BuyUGCCommodity2的ProductID）
	self._productCount = 1  -- 重置购买数量
	ugcprint("【QueRenCWLZB+LoadProductData】数据层: ItemID=" .. tostring(self._productItemID) .. ", Price=" .. tostring(self._productPrice) .. ", Introduction=" .. tostring(self._productIntroduction))
	
	-- 设置纹理（rowData.Texture是UObject，通过Brush绑定显示）
	local texObj = rowData.Texture
	ugcprint("【QueRenCWLZB+LoadProductData】Texture对象类型=" .. type(texObj) .. ", tostring=" .. tostring(texObj))
	self._productTexture = texObj
	if texObj then
		-- 从tostring中提取资产路径用于购买接口Icon参数
		-- tostring格式: ud_object[Texture2D /pet_paradise/.../X.X @0x...]
		local fullStr = tostring(texObj)
		local assetPath = string.match(fullStr, " ([%S]+) @")
		self._productTexturePath = assetPath or ""
		ugcprint("【QueRenCWLZB+LoadProductData】纹理已记录, 资产路径=" .. tostring(self._productTexturePath))
	else
		self._productTexturePath = ""
		ugcprint("【QueRenCWLZB+LoadProductData】Texture列为空")
	end
	
	-- 设置文字显示（直接SetText）
	self.TextBlock_96:SetText(tostring(self._productIntroduction))
	self.TextBlock_299:SetText(tostring(self._productPrice))
	self.TextBlock_251:SetText(tostring(self._productCount))
	self.TextBlock_183:SetText(tostring(self._productPrice * self._productCount))
	ugcprint("【QueRenCWLZB+LoadProductData】商品数据显示已刷新")
	ugcprint("【QueRenCWLZB+LoadProductData】=== [加载商品数据]完毕 ===")
end

--- Image_130画笔绑定：显示商品纹理（从_productTexture读取）
---@param ReturnValue table 默认返回值
---@return table FSlateBrush
function QueRenCWLZB:Image_130_Brush(ReturnValue)
	local ugcprint = LimitedLog.CreatePrinter(self, "Image_130_Brush") -- 当前图片返回日志共计最多输出三条
	-- ugcprint("【QueRenCWLZB+Image_130_Brush】返回纹理, Texture=" .. tostring(self._productTexture))
	return { ResourceObject = self._productTexture };
end


local function CloseSelf(self)
	ugcprint("【QueRenCWLZB+CloseSelf】=== 开始[关闭确认购买UI] ===")
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【QueRenCWLZB+CloseSelf】确认购买UI已关闭")
	ugcprint("【QueRenCWLZB+CloseSelf】=== [关闭确认购买UI]完毕 ===")
end


---确认购买按钮释放事件
---使用BuyUGCCommodity2进行绿洲币购买，购买结果由BuyPetFromCoinShop.lua回调处理
function QueRenCWLZB:Button_75_OnReleased()
    ugcprint("【QueRenCWLZB+Button_75_OnReleased】=== 开始[确认购买] ===")
    ugcprint("【QueRenCWLZB+Button_75_OnReleased】_productRowName=" .. tostring(self._productRowName) ..
        ", _productItemID=" .. tostring(self._productItemID) ..
        ", _productPrice=" .. tostring(self._productPrice))

    -- 检查ItemID是否有效
    if not self._productItemID or self._productItemID == 0 then
        ugcprint("【QueRenCWLZB+Button_75_OnReleased】错误: 商品ItemID无效(值为0)，请在CoinShop表中配置正确的ItemID")
        CloseSelf(self)
        return nil
    end

    local soldOut = IsOasisPetSoldOut(self, self._productRowName) -- 点击确认时再次校验商品售罄状态
    if soldOut then
        ugcprint("【QueRenCWLZB+Button_75_OnReleased】分支: 商品已售罄，拒绝再次调用购买接口, RowName=" .. tostring(self._productRowName))
        CloseSelf(self)
        ugcprint("【QueRenCWLZB+Button_75_OnReleased】=== [确认购买]完毕(已售罄) ===")
        return nil
    end

    -- 绿洲币购买：调用BuyUGCCommodity2（参照QueRen.lua模式）
    ugcprint("【QueRenCWLZB+Button_75_OnReleased】调用BuyUGCCommodity2, ProductID=" .. tostring(self._productItemID) ..
        ", Icon=" .. tostring(self._productTexturePath) ..
        ", Desc=" .. tostring(self._productIntroduction) ..
        ", Count=1")
    UGCCommoditySystem.BuyUGCCommodity2(self._productItemID, self._productTexturePath, self._productIntroduction, 1)

    -- 关闭确认购买UI
    CloseSelf(self)
    ugcprint("【QueRenCWLZB+Button_75_OnReleased】=== [确认购买]完毕 ===")
    return nil
end



--- Button_165释放事件：关闭自身UI
function QueRenCWLZB:Button_165_OnReleased()
	ugcprint("【QueRenCWLZB+Button_165_OnReleased】=== 开始[关闭UI按钮] ===")
	CloseSelf(self)
	ugcprint("【QueRenCWLZB+Button_165_OnReleased】=== [关闭UI按钮]完毕 ===")
	return nil;
end

--- Image_211鼠标点击事件：关闭自身UI
function QueRenCWLZB:Image_211_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【QueRenCWLZB+Image_211_OnMouseButtonDownEvent】=== 开始[关闭UI按钮] ===")
	CloseSelf(self)
	ugcprint("【QueRenCWLZB+Image_211_OnMouseButtonDownEvent】=== [关闭UI按钮]完毕 ===")
	return nil;
end



-- [Editor Generated Lua] function define End;

return QueRenCWLZB
