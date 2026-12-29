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
	QLCWD = 1,   -- 青龙宠物购买标记
	BHCWD = 2,   -- 白虎宠物购买标记
	HLCWD = 4,   -- 九尾狐宠物购买标记
	-- bit 8 曾为奶泡蛙(9000053/NWCWD)历史保留位，已移除，不可复用
	WLCWD = 16,  -- 啸月狼宠物购买标记
	XWCWD = 32,  -- 玄武宠物购买标记
	KFCWD = 64,  -- 翠小羽宠物购买标记
	SYCWD = 128, -- 潮流鲨宠物购买标记
	XHCWD = 256, -- 香蕉猴宠物购买标记
	HXCWD = 512, -- 巧手浣熊宠物购买标记
	HBCWD = 1024, -- 波波海豹宠物购买标记
	MYCWD = 2048, -- 卷角云羊宠物购买标记
}
local PAYMENT_MODE_COIN = "coin" -- 金币（绿洲币）购买模式
local PAYMENT_MODE_VOUCHER = "voucher" -- 绿洲币宠物自选券兑换模式
local OASIS_VOUCHER_ITEM_ID = 8310078 -- 绿洲币宠物自选券实体物品ID（与服务端 CF_KHDRPC 券事务一致）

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

--- 把背包接口返回值归一化为可用的券数量；异常、非整数、负数一律视为未知态。
--- @param raw any GetItemCountV2 原始返回值
--- @return number|nil count 合法非负整数数量；nil 表示未知（不得当作 0）
local function NormalizeVoucherCount(raw)
	local count = tonumber(raw)
	if count == nil or count ~= count or count < 0 or count ~= math.floor(count) then
		return nil
	end
	return count
end

--- 读取本地玩家背包中的绿洲币宠物自选券数量（客户端只读）。
--- 只用于提交前的展示一致性与路由判断，权威扣券仍在服务端券事务内完成。
--- @return number|nil count 券数量；nil 表示读取失败或返回值异常
local function ReadOasisVoucherCount()
	local PlayerController = UGCGameSystem.GetLocalPlayerController() -- 当前本地玩家控制器
	if not PlayerController then
		return nil
	end
	local readOk, result = pcall(function()
		return UGCBackpackSystemV2.GetItemCountV2(PlayerController, OASIS_VOUCHER_ITEM_ID)
	end)
	if not readOk then
		ugcprint("【QueRenCWLZB+ReadOasisVoucherCount】警告: 自选券库存读取异常, Error=" .. tostring(result))
		return nil
	end
	local count = NormalizeVoucherCount(result) -- 归一化后的券数量
	if count == nil then
		ugcprint("【QueRenCWLZB+ReadOasisVoucherCount】警告: 自选券库存返回值异常，按未知处理, Result=" .. tostring(result))
	end
	return count
end

function QueRenCWLZB:Construct()
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Enter("QueRenCWLZB", self) end)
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
	self._productName = ""       -- 商品/宠物显示名（券模式取宠物池Name）
	self._paymentMode = PAYMENT_MODE_COIN -- 支付模式：新实例默认金币购买
	self._parentPage = nil       -- 打开本确认页的商城宠物页引用
	self._requestSent = false    -- 提交防双击标记
	self._loadFailed = false     -- 商品/宠物数据加载失败标记（失败禁止提交）
 
	
	-- [Editor Generated Lua] BindingProperty Begin:
	self.Image_130:BindingProperty("Brush", self.Image_130_Brush, self);
	
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:

	-- [Editor Generated Lua] BindingEvent End;
end

--- 外部调用：根据商品行名加载数据并刷新UI显示。
--- @param RowName string 商品行名/宠物池行名
--- @param paymentMode string 支付模式（coin/voucher），缺省为 coin
--- @param parentPage userdata 父级商城宠物页实例
function QueRenCWLZB:LoadProductData(RowName, paymentMode, parentPage)
	--[[ output log disabled ]]
	self._parentPage = parentPage
	self._requestSent = false
	self._loadFailed = true -- 默认禁止提交，数据完整加载成功后再放行
	local normalizedMode = paymentMode or PAYMENT_MODE_COIN
	if normalizedMode ~= PAYMENT_MODE_COIN and normalizedMode ~= PAYMENT_MODE_VOUCHER then
		self._paymentMode = normalizedMode
		if self.TextBlock_96 then
			self.TextBlock_96:SetText("加载失败，请关闭后重试")
		end
		ugcprint("【QueRenCWLZB+LoadProductData】错误: 非法支付模式，禁止提交, Mode=" .. tostring(paymentMode))
		return
	end
	self._paymentMode = normalizedMode
	if not RowName or RowName == "" then
		ugcprint("【QueRenCWLZB+LoadProductData】错误: RowName为空")
		return
	end
	self._productRowName = RowName
	if self._paymentMode == PAYMENT_MODE_VOUCHER then
		self:LoadVoucherProductData(RowName)
		return
	end
	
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
	
	-- 金币模式恢复绿洲币价格图标，避免同实例曾被切换为券模式后残留隐藏状态。
	if self.JiaGe_LvZhouBi then
		self.JiaGe_LvZhouBi:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
	end
	-- 设置文字显示（直接SetText）
	self.TextBlock_96:SetText(tostring(self._productIntroduction))
	self.TextBlock_299:SetText(tostring(self._productPrice))
	self.TextBlock_251:SetText(tostring(self._productCount))
	self.TextBlock_183:SetText(tostring(self._productPrice * self._productCount))
	self._loadFailed = false
	--[[ output log disabled ]]
	--[[ output log disabled ]]
end

--- 券模式数据加载：读取 Shop 行拿宠物图，读取宠物池首行拿宠物名，并替换确认文案。
--- 券兑换不涉及商品ID/价格/数量，因此 _productItemID 固定为 0，提交时走券专用 RPC。
--- @param RowName string 宠物池行名（QLCWD/BHCWD/HLCWD）
--- @return nil 无返回值
function QueRenCWLZB:LoadVoucherProductData(RowName)
	local dataTablePath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Data/Table/Customized/Shop.Shop') -- 商品展示表路径
	local shopReadOk, shopRowData = pcall(function()
		return UGCGameSystem.GetTableDataByRowName(dataTablePath, RowName)
	end)
	if not shopReadOk or not shopRowData then
		if self.TextBlock_96 then
			self.TextBlock_96:SetText("加载失败，请关闭后重试")
		end
		ugcprint("【QueRenCWLZB+LoadVoucherProductData】错误: Shop行读取失败，禁止提交, RowName=" .. tostring(RowName) .. ", Error=" .. tostring(shopRowData))
		return
	end

	local petPoolTablePath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Data/Table/Customized/PetPool/' .. RowName .. '.' .. RowName) -- 宠物池表路径
	local poolReadOk, poolRowData = pcall(function()
		return UGCGameSystem.GetTableDataByRowName(petPoolTablePath, 1)
	end)
	local petName = RowName -- 宠物池Name缺失时的兜底显示名
	if poolReadOk and poolRowData and poolRowData.Name and poolRowData.Name ~= "" then
		petName = poolRowData.Name
	else
		ugcprint("【QueRenCWLZB+LoadVoucherProductData】警告: 宠物池Name读取失败，使用行名显示, RowName=" .. tostring(RowName) .. ", Error=" .. tostring(poolRowData))
	end

	self._productName = petName
	self._productPrice = 1
	self._productCount = 1
	self._productItemID = 0
	local texObj = shopRowData.Texture
	self._productTexture = texObj
	self._productTexturePath = texObj and CommodityIconHelper.ResolveTexturePath(texObj) or ""

	if self.TextBlock_96 then
		self.TextBlock_96:SetText("使用1张绿洲币宠物自选券兑换【" .. tostring(petName) .. "】，不扣绿洲币")
	end
	if self.TextBlock_299 then
		self.TextBlock_299:SetText("1张")
	end
	if self.TextBlock_251 then
		self.TextBlock_251:SetText("1")
	end
	if self.TextBlock_183 then
		self.TextBlock_183:SetText("1张自选券")
	end
	-- 券模式同样保留绿洲币价格底板与左侧图标（价格文本由 TextBlock_183 独立显示“1张自选券”），
	-- 不再折叠整块 JiaGe_LvZhouBi_C，避免只剩孤立文字。
	if self.JiaGe_LvZhouBi then
		self.JiaGe_LvZhouBi:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
	end
	self._loadFailed = false
	ugcprint("【QueRenCWLZB+LoadVoucherProductData】出口: 券模式数据加载完成, RowName=" .. tostring(RowName) .. ", Pet=" .. tostring(petName))
end

--- 确认页当前展示绿洲币价格、提交前检测到自选券时调用：
--- 刷新为券模式文案并要求玩家基于新方式再次点击确认，不静默改动本次扣费方式。
--- 调用方不得在切换后置 _requestSent，否则会堵住玩家的第二次确认点击。
--- @return boolean switched 是否已成功切换为券模式文案
function QueRenCWLZB:SwitchToVoucherModeAfterVoucherDetected()
	local rowName = self._productRowName -- 当前确认页对应的宠物池行名
	if not rowName or rowName == "" then
		return false
	end
	self._loadFailed = true -- 文案刷新期间禁止提交，加载成功后由 LoadVoucherProductData 放行
	self:LoadVoucherProductData(rowName)
	if self._loadFailed then
		return false
	end
	self._paymentMode = PAYMENT_MODE_VOUCHER
	local petName = self._productName or "" -- 切换后显示的宠物名
	local tipText = "检测到绿洲币宠物自选券，已切换为1张券兑换" .. (petName ~= "" and ("【" .. tostring(petName) .. "】") or "") .. "，请再次确认"
	local TipPlayerController = UGCGameSystem.GetLocalPlayerController() -- 提示通道控制器
	if TipPlayerController then
		CF_FWDRPC.ClientShowTiShi(TipPlayerController, tipText)
	end
	ugcprint("【QueRenCWLZB+SwitchToVoucherModeAfterVoucherDetected】分支: 币价页提交前发现自选券，已切换券模式等待二次确认, RowName=" .. tostring(rowName))
	return true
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
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("QueRenCWLZB") end)
	--[[ output log disabled ]]
	-- 用户自行关闭时回填父页引用，避免父页持有已销毁的确认页。
	local parentPage = self._parentPage
	self._parentPage = nil
	if parentPage and UGCObjectUtility.IsObjectValid(parentPage) and parentPage.OnConfirmClosed then
		parentPage:OnConfirmClosed(self)
	end
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	--[[ output log disabled ]]
	--[[ output log disabled ]]
end

--- 父页关闭本确认页时调用：不回调父页，避免关闭流程递归。
--- @param reason string 关闭原因（日志用）
--- @return nil 无返回值
function QueRenCWLZB:CloseFromParent(reason)
	self._requestSent = true -- 父页已关闭，本页不得再提交
	self._parentPage = nil
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("QueRenCWLZB") end)
	ugcprint("【QueRenCWLZB+CloseFromParent】出口: 确认页随父页关闭, Reason=" .. tostring(reason))
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
end


---确认购买按钮释放事件
---使用BuyUGCCommodity2进行绿洲币购买，购买结果由BuyPetFromCoinShop.lua回调处理
function QueRenCWLZB:Button_75_OnReleased()
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if self._requestSent then
        ugcprint("【QueRenCWLZB+Button_75_OnReleased】分支: 重复提交已忽略")
        return nil
    end
    if self._loadFailed or (self._paymentMode ~= PAYMENT_MODE_COIN and self._paymentMode ~= PAYMENT_MODE_VOUCHER) then
        ugcprint("【QueRenCWLZB+Button_75_OnReleased】错误: 数据未加载或支付模式非法，禁止提交, Mode=" .. tostring(self._paymentMode) .. ", LoadFailed=" .. tostring(self._loadFailed))
        local TipPlayerController = UGCGameSystem.GetLocalPlayerController()
        if TipPlayerController then
            CF_FWDRPC.ClientShowTiShi(TipPlayerController, "商品数据异常，请关闭后重试")
        end
        CloseSelf(self)
        return nil
    end

    local LocalPlayerController = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器
    if not LocalPlayerController then
        ugcprint("【QueRenCWLZB+Button_75_OnReleased】错误: 未取到本地控制器，取消提交")
        return nil
    end
    local soldOut = IsOasisPetSoldOut(self, self._productRowName) -- 点击确认时再次校验商品售罄状态
    if soldOut then
        --[[ output log disabled ]]
        CloseSelf(self)
        --[[ output log disabled ]]
        return nil
    end

    -- 提交前库存复核：客户端读数只用于展示一致性与路由，权威扣券仍在服务端券事务。
    -- 读取失败或返回值异常属于未知态，不得当作 0 回退绿洲币购买，本次直接中止。
    local voucherCount = ReadOasisVoucherCount() -- 本次提交前的券数量
    if voucherCount == nil then
        ugcprint("【QueRenCWLZB+Button_75_OnReleased】错误: 自选券库存未知，中止本次提交, Mode=" .. tostring(self._paymentMode))
        CF_FWDRPC.ClientShowTiShi(LocalPlayerController, "背包状态异常，请稍后重试")
        return nil
    end

    if self._paymentMode == PAYMENT_MODE_COIN and voucherCount > 0 then
        -- 确认页展示的是绿洲币价格，提交前才检测到新增自选券：不静默改变扣费方式，
        -- 刷新为券模式文案并提示玩家基于新方式再次点击确认（不置 _requestSent）。
        if not self:SwitchToVoucherModeAfterVoucherDetected() then
            CF_FWDRPC.ClientShowTiShi(LocalPlayerController, "自选券状态确认失败，请关闭后重试")
            CloseSelf(self)
        end
        return nil
    end

    if self._paymentMode == PAYMENT_MODE_VOUCHER then
        if voucherCount <= 0 then
            ugcprint("【QueRenCWLZB+Button_75_OnReleased】分支: 自选券不足，拒绝提交且不回退绿洲币购买, Count=" .. tostring(voucherCount))
            CF_FWDRPC.ClientShowTiShi(LocalPlayerController, "没有可用的绿洲币宠物自选券，本次未提交")
            CloseSelf(self)
            return nil
        end
        -- 券兑换：只提交宠物池行名，权威扣券、永久位与发宠全部由服务端事务处理。
        -- 服务端失败只走提示通道，绝不回退为绿洲币购买，也不在此重复提交。
        self._requestSent = true
        UnrealNetwork.CallUnrealRPC(LocalPlayerController, LocalPlayerController, "KHDRPC_Call", "ServerRPC_ExchangeOasisPetWithVoucher", self._productRowName)
        local parentPage = self._parentPage
        self._parentPage = nil
        if parentPage and UGCObjectUtility.IsObjectValid(parentPage) then
            parentPage:ClosePage("VoucherSubmitted")
        else
            CloseSelf(self)
        end
        ugcprint("【QueRenCWLZB+Button_75_OnReleased】分支: 已提交券兑换并关闭页面, RowName=" .. tostring(self._productRowName))
        return nil
    end

    -- 检查ItemID是否有效
    if not self._productItemID or self._productItemID == 0 then
        ugcprint("【QueRenCWLZB+Button_75_OnReleased】错误: 商品ItemID无效(值为0)，请在CoinShop表中配置正确的ItemID")
        CloseSelf(self)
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

    self._requestSent = true -- 金币购买也只允许本页提交一次，防止双击重复下单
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

function QueRenCWLZB:Destruct()
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("QueRenCWLZB") end)
end

return QueRenCWLZB
