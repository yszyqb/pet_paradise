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
local CommodityIconHelper = require("Script.Common.Utils.CommodityIconHelper") -- 绿洲币商品图标路径解析（官方二级确认弹窗用）
local CF_FWDRPC = require("Script.Blueprint.CF_FWDRPC") -- 复用工程内客户端提示通道 ClientShowTiShi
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
    --[[ output log disabled ]]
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
	--[[ output log disabled ]]
	if not RowName or RowName == "" then
		ugcprint("【QueRenCWLZB+LoadProductData】错误: RowName为空")
		return
	end
	self._productRowName = RowName
	
	-- 初始化数据表路径（Shop表，RowName与宠物池表名一致）
	local DataTablePath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Data/Table/Customized/Shop.Shop')
	--[[ output log disabled ]]
	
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
	--[[ output log disabled ]]
	
	-- 提取各列数据
	self._productPrice = rowData.Price or 0
	self._productIntroduction = rowData.Introduction or ""
	self._productItemID = rowData.ItemID or 0  -- ItemID（用作BuyUGCCommodity2的ProductID）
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
function QueRenCWLZB:Image_130_Brush(ReturnValue)
	local ugcprint = LimitedLog.CreatePrinter(self, "Image_130_Brush") -- 当前图片返回日志共计最多输出三条
	-- ugcprint("【QueRenCWLZB+Image_130_Brush】返回纹理, Texture=" .. tostring(self._productTexture))
	return { ResourceObject = self._productTexture };
end


local function CloseSelf(self)
	--[[ output log disabled ]]
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	--[[ output log disabled ]]
	--[[ output log disabled ]]
end


---确认购买按钮释放事件
---使用BuyUGCCommodity2进行绿洲币购买，购买结果由BuyPetFromCoinShop.lua回调处理
function QueRenCWLZB:Button_75_OnReleased()
    --[[ output log disabled ]]
    --[[ output log disabled ]]



    -- 检查ItemID是否有效
    if not self._productItemID or self._productItemID == 0 then
        ugcprint("【QueRenCWLZB+Button_75_OnReleased】错误: 商品ItemID无效(值为0)，请在CoinShop表中配置正确的ItemID")
        CloseSelf(self)
        return nil
    end

    local soldOut = IsOasisPetSoldOut(self, self._productRowName) -- 点击确认时再次校验商品售罄状态
    if soldOut then
        --[[ output log disabled ]]
        CloseSelf(self)
        --[[ output log disabled ]]
        return nil
    end

    -- 购买前容量检测：背包格子已满时直接拦截，避免"扣币不到账"。
    -- 官方依据：UGCBackpackSystemV2.IsCellCapacityFull(Player)，生效范围 服务器&客户端。
    local PlayerController = UGCGameSystem.GetLocalPlayerController()
    if not PlayerController then
        ugcprint("【QueRenCWLZB+Button_75_OnReleased】错误: 未取到本地控制器，取消购买, itemID=" .. tostring(self._productItemID))
        return nil
    end
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController)
    if not PlayerPawn then
        ugcprint("【QueRenCWLZB+Button_75_OnReleased】错误: 未取到玩家Pawn，取消购买, itemID=" .. tostring(self._productItemID))
        return nil
    end

    local capacityOk, isFull = pcall(function()
        return UGCBackpackSystemV2.IsCellCapacityFull(PlayerPawn)
    end)
    if not capacityOk then
        -- 容量查询失败属于严重前置异常，必须中断购买并打印原因，禁止静默继续扣币
        ugcprint("【QueRenCWLZB+Button_75_OnReleased】错误: 背包容量查询失败，已中断购买, itemID=" .. tostring(self._productItemID) .. ", error=" .. tostring(isFull))
        CF_FWDRPC.ClientShowTiShi(PlayerController, "背包状态异常，请稍后重试")
        return nil
    end
    if isFull == true then
        ugcprint("【QueRenCWLZB+Button_75_OnReleased】分支: 背包已满，拦截购买, itemID=" .. tostring(self._productItemID))
        CF_FWDRPC.ClientShowTiShi(PlayerController, "背包已满，请先清理背包再购买")
        return nil
    end

    -- 绿洲币购买：调用BuyUGCCommodity2（参照QueRen.lua模式）
    --[[ output log disabled ]]
    ugcprint("【QueRenCWLZB+Button_75_OnReleased】关键数据: 容量校验通过，发起购买, itemID=" .. tostring(self._productItemID))

    CommodityIconHelper.Buy(self._productItemID, self._productTexture, self._productIntroduction, 1, "QueRenCWLZB")

    -- 关闭确认购买UI
    CloseSelf(self)
    --[[ output log disabled ]]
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
