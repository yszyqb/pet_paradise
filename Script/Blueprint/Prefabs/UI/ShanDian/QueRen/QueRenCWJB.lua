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
local CommodityIconHelper = require("Script.Common.Utils.CommodityIconHelper") -- 绿洲币商品图标路径解析（官方二级确认弹窗用）

function QueRenCWJB:Construct()
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Enter("QueRenCWJB") end)
    --[[ output log disabled ]]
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
	--[[ output log disabled ]]
	if not RowName or RowName == "" then
		ugcprint("【QueRenCWJB+LoadProductData】错误: RowName为空")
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
		ugcprint("【QueRenCWJB+LoadProductData】错误: pcall异常, error=" .. tostring(result))
		return
	end
	if not result then
		ugcprint("【QueRenCWJB+LoadProductData】错误: GetTableDataByRowName返回nil, RowName=" .. tostring(RowName))
		return
	end
	rowData = result
	--[[ output log disabled ]]
	
	-- 提取各列数据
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
function QueRenCWJB:Image_130_Brush(ReturnValue)
	local ugcprint = LimitedLog.CreatePrinter(self, "Image_130_Brush") -- 当前图片返回日志共计最多输出三条
	-- ugcprint("【QueRenCWJB+Image_130_Brush】返回纹理, Texture=" .. tostring(self._productTexture))
	return { ResourceObject = self._productTexture };
end


local function CloseSelf(self)
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("QueRenCWJB") end)
	--[[ output log disabled ]]
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	--[[ output log disabled ]]
	--[[ output log disabled ]]
end


---确认购买按钮释放事件
---若商品为宠物蛋（DJCWD/ZJCWD/GJCWD或CWDDJ/CWWDZJ/CWWDGJ），走宠物池随机抽取逻辑（服务端处理）
function QueRenCWJB:Button_75_OnReleased()
    --[[ output log disabled ]]
    --[[ output log disabled ]]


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
    --[[ output log disabled ]]

    if petPoolTableName then
        -- 宠物蛋商品：发送RPC到服务端处理扣金币+随机抽宠+生成
        local PlayerController = UGCGameSystem.GetLocalPlayerController()
        if not PlayerController then
            ugcprint("【QueRenCWJB+Button_75_OnReleased】错误: 无法获取PlayerController")
            CloseSelf(self)
            return nil
        end
        --[[ output log disabled ]]

        UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "KHDRPC_Call", "ServerRPC_BuyPetFromPool", petPoolTableName)
    else
        -- 普通商品：暂不支持
        --[[ output log disabled ]]
        -- TODO: 添加普通商品金币购买逻辑
    end

    -- 关闭确认购买UI
    CloseSelf(self)
    --[[ output log disabled ]]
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

function QueRenCWJB:Destruct()
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("QueRenCWJB") end)
end

return QueRenCWJB
