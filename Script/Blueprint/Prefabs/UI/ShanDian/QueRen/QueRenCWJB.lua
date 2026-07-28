---@class QueRenCWJB_C:UUserWidget
---@field Button_75 UButton
---@field Button_165 UButton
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
local QueRenCWJB = { bInitDoOnce = false }
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具

function QueRenCWJB:Construct()
    ugcprint("QueRenCWJB:Construct")
	self:LuaInit();
	self.Button_75.OnReleased:Add(self.Button_75_OnReleased, self);
	self.Button_165.OnReleased:Add(self.Button_165_OnReleased, self);
	self.Image_211.OnMouseButtonDownEvent:Bind(self.Image_211_OnMouseButtonDownEvent, self);
end


-- function QueRenCWJB:Tick(MyGeometry, InDeltaTime)

-- end

-- function QueRenCWJB:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function QueRenCWJB:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	self._productTexture = nil
	self._productIntroduction = ""
	self._productPrice = 0
	self._productItemID = 0
	self._productRowName = ""
 
	
	-- [Editor Generated Lua] BindingProperty Begin:
	self.Image_130:BindingProperty("Brush", self.Image_130_Brush, self);
	
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:

	-- [Editor Generated Lua] BindingEvent End;
end

--- 外部调用：根据商品行名加载数据并刷新UI显示
---@param RowName string 商品行名（如 "JYKX"、"WMDGK" 等）
function QueRenCWJB:LoadProductData(RowName)
	ugcprint("【QueRenCWJB+LoadProductData】=== 开始[加载商品数据] ===, RowName=" .. tostring(RowName))
	if not RowName or RowName == "" then
		ugcprint("【QueRenCWJB+LoadProductData】错误: RowName为空")
		return
	end
	self._productRowName = RowName
	
	-- 初始化数据表路径
	local DataTablePath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Data/Table/Customized/CoinShop.CoinShop')
	ugcprint("【QueRenCWJB+LoadProductData】DataTablePath=" .. tostring(DataTablePath))
	
	-- 从Shop数据表读取行数据
	local rowData = nil
	local success, result = pcall(function()
		return UGCGameSystem.GetTableDataByRowName(DataTablePath, RowName)
	end)
	if not success then
		ugcprint("【QueRenCWJB+LoadProductData】错误: pcall异常, error=" .. tostring(result))
		return
	end
	if not result then
		ugcprint("【QueRenCWJB+LoadProductData】错误: GetTableDataByRowName返回nil, RowName=" .. tostring(RowName))
		return
	end
	rowData = result
	ugcprint("【QueRenCWJB+LoadProductData】数据表读取成功")
	
	-- 提取各列数据
	self._productPrice = rowData.Price or 0
	self._productIntroduction = rowData.Introduction or ""
	self._productCount = 1  -- 重置购买数量
	ugcprint("【QueRenCWJB+LoadProductData】数据层: ItemID=" .. tostring(self._productItemID) .. ", Price=" .. tostring(self._productPrice) .. ", Introduction=" .. tostring(self._productIntroduction))
	
	-- 设置纹理（rowData.Texture是UObject，通过Brush绑定显示）
	local texObj = rowData.Texture
	ugcprint("【QueRenCWJB+LoadProductData】Texture对象类型=" .. type(texObj) .. ", tostring=" .. tostring(texObj))
	self._productTexture = texObj
	if texObj then
		-- 从tostring中提取资产路径用于购买接口Icon参数
		-- tostring格式: ud_object[Texture2D /pet_paradise/.../X.X @0x...]
		local fullStr = tostring(texObj)
		local assetPath = string.match(fullStr, " ([%S]+) @")
		self._productTexturePath = assetPath or ""
		ugcprint("【QueRenCWJB+LoadProductData】纹理已记录, 资产路径=" .. tostring(self._productTexturePath))
	else
		self._productTexturePath = ""
		ugcprint("【QueRenCWJB+LoadProductData】Texture列为空")
	end
	
	-- 设置文字显示（直接SetText）
	self.TextBlock_96:SetText(tostring(self._productIntroduction))
	self.TextBlock_299:SetText(tostring(self._productPrice))
	self.TextBlock_251:SetText(tostring(self._productCount))
	self.TextBlock_183:SetText(tostring(self._productPrice * self._productCount))
	ugcprint("【QueRenCWJB+LoadProductData】商品数据显示已刷新")
	ugcprint("【QueRenCWJB+LoadProductData】=== [加载商品数据]完毕 ===")
end

--- Image_130画笔绑定：显示商品纹理（从_productTexture读取）
---@param ReturnValue table 默认返回值
---@return table FSlateBrush
function QueRenCWJB:Image_130_Brush(ReturnValue)
	local ugcprint = LimitedLog.CreatePrinter(self, "Image_130_Brush") -- 当前图片返回日志共计最多输出三条
	-- ugcprint("【QueRenCWJB+Image_130_Brush】返回纹理, Texture=" .. tostring(self._productTexture))
	return { ResourceObject = self._productTexture };
end


local function CloseSelf(self)
	ugcprint("【QueRenCWJB+CloseSelf】=== 开始[关闭确认购买UI] ===")
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【QueRenCWJB+CloseSelf】确认购买UI已关闭")
	ugcprint("【QueRenCWJB+CloseSelf】=== [关闭确认购买UI]完毕 ===")
end


---确认购买按钮释放事件
---若商品为宠物蛋（DJCWD/ZJCWD/GJCWD或CWDDJ/CWWDZJ/CWWDGJ），走宠物池随机抽取逻辑（服务端处理）
function QueRenCWJB:Button_75_OnReleased()
    ugcprint("【QueRenCWJB+Button_75_OnReleased】=== 开始[确认购买] ===")
    ugcprint("【QueRenCWJB+Button_75_OnReleased】_productRowName=" .. tostring(self._productRowName) ..
        ", _productPrice=" .. tostring(self._productPrice))

    -- 映射商品行名到宠物池表名
    local petPoolTableName = nil
    if self._productRowName == "DJCWD" or self._productRowName == "ZJCWD" or self._productRowName == "GJCWD" or self._productRowName == "CSCWD" then
        petPoolTableName = self._productRowName  -- 直接使用PetShop行名
    elseif self._productRowName == "CWDDJ" then
        petPoolTableName = "DJCWD"  -- CoinShop行名 → 低级宠物蛋
    elseif self._productRowName == "CWWDZJ" then
        petPoolTableName = "ZJCWD"  -- CoinShop行名 → 中级宠物蛋
    elseif self._productRowName == "CWWDGJ" then
        petPoolTableName = "GJCWD"  -- CoinShop行名 → 高级宠物蛋
	elseif self._productRowName == "CSCWD" then
        petPoolTableName = "CSCWD"  -- CoinShop行名 → 仓鼠宠物蛋
    end
    ugcprint("【QueRenCWJB+Button_75_OnReleased】petPoolTableName=" .. tostring(petPoolTableName))

    if petPoolTableName then
        -- 宠物蛋商品：发送RPC到服务端处理扣金币+随机抽宠+生成
        local PlayerController = UGCGameSystem.GetLocalPlayerController()
        if not PlayerController then
            ugcprint("【QueRenCWJB+Button_75_OnReleased】错误: 无法获取PlayerController")
            CloseSelf(self)
            return nil
        end
        ugcprint("【QueRenCWJB+Button_75_OnReleased】调用ServerRPC_BuyPetFromPool, petPoolTableName=" ..
            tostring(petPoolTableName) .. ", Price=" .. tostring(self._productPrice))
        UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "KHDRPC_Call", "ServerRPC_BuyPetFromPool", petPoolTableName)
    else
        -- 普通商品：暂不支持
        ugcprint("【QueRenCWJB+Button_75_OnReleased】非宠物蛋商品，暂不支持购买")
        -- TODO: 添加普通商品金币购买逻辑
    end

    -- 关闭确认购买UI
    CloseSelf(self)
    ugcprint("【QueRenCWJB+Button_75_OnReleased】=== [确认购买]完毕 ===")
    return nil
end



--- Button_165释放事件：关闭自身UI
function QueRenCWJB:Button_165_OnReleased()
	ugcprint("【QueRenCWJB+Button_165_OnReleased】=== 开始[关闭UI按钮] ===")
	CloseSelf(self)
	ugcprint("【QueRenCWJB+Button_165_OnReleased】=== [关闭UI按钮]完毕 ===")
	return nil;
end

--- Image_211鼠标点击事件：关闭自身UI
function QueRenCWJB:Image_211_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【QueRenCWJB+Image_211_OnMouseButtonDownEvent】=== 开始[关闭UI按钮] ===")
	CloseSelf(self)
	ugcprint("【QueRenCWJB+Image_211_OnMouseButtonDownEvent】=== [关闭UI按钮]完毕 ===")
	return nil;
end



-- [Editor Generated Lua] function define End;

return QueRenCWJB
