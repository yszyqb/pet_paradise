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

function QueRen:Construct()
	self:InitMotion()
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
	UIMotionKit.Release(self)
end

return QueRen
