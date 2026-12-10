---@class Computer_Mail0_C:UUserWidget
---@field Border_SetTopTipsColor UBorder
---@field CanvasPanel_4 UCanvasPanel
---@field IgnoreInputImage UImage
---@field Image_Icon UImage
---@field NewButton_Close UNewButton
---@field NewButton_NextPage UNewButton
---@field NewButton_PreviousPage UNewButton
---@field TopTipsCommon UUTRichTextBlock
---@field UTRichTextBlock_CopyWiting2 UUTRichTextBlock
---@field TextureArray ULuaArrayHelper<FShowTextureInfo__pf3713741741>
--Edit Below--

local Computer_Mail0 = {
	bInitDoOnce = false,
	-- 变量
	CurrentPage = 0,           -- 当前页码
	TextureArray = {},         -- 纹理数组 (ShowTextureInfo结构体数组)
	UIIndex = 0,               -- UI索引
	DelayShowUI = 0,           -- 延迟显示时间
}

--- Construct - 构造函数，绑定按钮事件
function Computer_Mail0:Construct()
	ugcprint(string.format("[0622AAA] Computer_Mail0:Construct called! self=%s", tostring(self)))
	-- 用 _buttons_bound 标记防止重复 Add()（Remove(self) 对 C++ 层委托无效）
	if self._buttons_bound then
		ugcprint(string.format("[0622AAA] Computer_Mail0:Construct skipped (already bound), self=%s", tostring(self)))
		return
	end

	-- 绑定关闭按钮点击事件
	if UE.IsValid(self.NewButton_Close) then
		local bound = self.NewButton_Close.OnClicked:Add(self.OnClicked_NewButton_Close, self)
		ugcprint(string.format("[0622AAA] Computer_Mail0:Construct NewButton_Close bound=%s", tostring(bound)))
	end
	
	-- 绑定上一页按钮点击事件
	if UE.IsValid(self.NewButton_PreviousPage) then
		local bound = self.NewButton_PreviousPage.OnClicked:Add(self.OnClicked_NewButton_PreviousPage, self)
		ugcprint(string.format("[0622AAA] Computer_Mail0:Construct NewButton_PreviousPage bound=%s", tostring(bound)))
	end
	
	-- 绑定下一页按钮点击事件
	if UE.IsValid(self.NewButton_NextPage) then
		local bound = self.NewButton_NextPage.OnClicked:Add(self.OnClicked_NewButton_NextPage, self)
		ugcprint(string.format("[0622AAA] Computer_Mail0:Construct NewButton_NextPage bound=%s", tostring(bound)))
	end

	self._buttons_bound = true
end

--- Destruct - 析构函数，解绑按钮事件
function Computer_Mail0:Destruct()
	ugcprint(string.format("[0622AAA] Computer_Mail0:Destruct called! self=%s", tostring(self)))
	if UE.IsValid(self.NewButton_Close) then
		self.NewButton_Close.OnClicked:Remove(self.OnClicked_NewButton_Close, self)
		ugcprint(string.format("[0622AAA] Computer_Mail0:Destruct NewButton_Close removed"))
	end
	
	if UE.IsValid(self.NewButton_PreviousPage) then
		self.NewButton_PreviousPage.OnClicked:Remove(self.OnClicked_NewButton_PreviousPage, self)
		ugcprint(string.format("[0622AAA] Computer_Mail0:Destruct NewButton_PreviousPage removed"))
	end
	
	if UE.IsValid(self.NewButton_NextPage) then
		self.NewButton_NextPage.OnClicked:Remove(self.OnClicked_NewButton_NextPage, self)
		ugcprint(string.format("[0622AAA] Computer_Mail0:Destruct NewButton_NextPage removed"))
	end
end

--- 事件 Init BP
---@param Actor AActor 拥有者Actor
---@param InUIIndex number UI索引
function Computer_Mail0:InitBP(Actor, InUIIndex)
	self.UIIndex = InUIIndex or 0
	
	-- Delay 延迟后执行
	local delayTime = self.DelayShowUI or 0
	
	-- 使用定时器模拟 Delay 节点
	if delayTime > 0 then
		UE.UKismetSystemLibrary.Delay(self, delayTime, UE.FLatentActionInfo(0, 0, "OnDelayCompleted", self))
	else
		self:OnDelayCompleted()
	end
end

--- Delay 完成后的回调
function Computer_Mail0:OnDelayCompleted()
	-- 序列 Then 0: 调用 InitCustom
	self:InitCustom()
	
	-- 设置 IgnoreInputImage 可见性为 Hidden
	if UE.IsValid(self.IgnoreInputImage) then
		self.IgnoreInputImage:SetVisibility(UE.ESlateVisibility.Hidden)
	end
	
	-- 设置 CanvasPanel_4 可见性为 SelfHitTestInvisible
	if UE.IsValid(self.CanvasPanel_4) then
		self.CanvasPanel_4:SetVisibility(UE.ESlateVisibility.SelfHitTestInvisible)
	end
end

function Computer_Mail0:OnClicked_NewButton_Close()
	-- 检查 Owning Actor 是否有效
	local owningActor = self:GetOwningPlayerPawn()
	if not UE.IsValid(owningActor) then
		return
	end
	
	-- 调用 On Close UI 接口 (SimpleActivityUIEventInterface_C)
	-- 检查是否实现了接口
	if owningActor.OnCloseUI then
		owningActor:OnCloseUI(self.UIIndex)
	end
end

--- 上一页按钮点击事件
function Computer_Mail0:OnClicked_NewButton_PreviousPage()
	local prevIndex = self.CurrentPage - 1
	
	-- 分支条件：IS VALID INDEX (检查 CurrentPage - 1 是否是 TextureArray 的有效索引)
	local textureLength = #self.TextureArray
	local isValidIndex = (prevIndex >= 0) and (prevIndex < textureLength)
	
	if not isValidIndex then
		return
	end
	
	-- 获取 ShowTextureInfo 结构体 (Lua索引从1开始，所以 prevIndex + 1)
	local showTextureInfo = self.TextureArray[prevIndex + 1]
	if not showTextureInfo then
		return
	end
	
	-- IsValid 检查 Image_Icon 是否有效
	if UE.IsValid(self.Image_Icon) then
		-- 获取 ShowTextureInfo 中的 Image
		local texture = showTextureInfo.Image
		if UE.IsValid(texture) then
			-- Set Brush from Texture (Match Size = false)
			self.Image_Icon:SetBrushFromTexture(texture, false)
		end
	end
	
	-- 设置 CurrentPage = CurrentPage - 1
	self.CurrentPage = prevIndex
	
	-- 调用 SetImageSize
	self:SetImageSize()
	
	-- 序列 Then 0: 设置 NewButton_NextPage 可见
	if UE.IsValid(self.NewButton_NextPage) then
		self.NewButton_NextPage:SetVisibility(UE.ESlateVisibility.Visible)
	end
	
	-- 序列 Then 1: 判断 CurrentPage == 0
	if self.CurrentPage == 0 then
		-- true: NewButton_PreviousPage = Collapsed
		if UE.IsValid(self.NewButton_PreviousPage) then
			self.NewButton_PreviousPage:SetVisibility(UE.ESlateVisibility.Collapsed)
		end
	else
		-- false: NewButton_PreviousPage = Visible
		if UE.IsValid(self.NewButton_PreviousPage) then
			self.NewButton_PreviousPage:SetVisibility(UE.ESlateVisibility.Visible)
		end
	end
end

--- 下一页按钮点击事件
--- 蓝图流程：IS VALID INDEX(TextureArray, CurrentPage+1) -> GET -> IsValid(Image_Icon) -> SetBrushFromTexture -> Set CurrentPage
function Computer_Mail0:OnClicked_NewButton_NextPage()
	local nextIndex = self.CurrentPage + 1
	
	-- 分支条件：IS VALID INDEX (检查 CurrentPage + 1 是否是 TextureArray 的有效索引)
	local textureLength = #self.TextureArray
	local isValidIndex = (nextIndex >= 0) and (nextIndex < textureLength)
	
	if not isValidIndex then
		return
	end
	
	-- 获取 ShowTextureInfo 结构体 (Lua索引从1开始，所以 nextIndex + 1)
	local showTextureInfo = self.TextureArray[nextIndex + 1]
	if not showTextureInfo then
		return
	end
	
	-- IsValid 检查 Image_Icon 是否有效
	if UE.IsValid(self.Image_Icon) then
		local texture = showTextureInfo.Image
		if UE.IsValid(texture) then
			-- Set Brush from Texture (Match Size = false)
			self.Image_Icon:SetBrushFromTexture(texture, false)
		end
	end
	
	-- 设置 CurrentPage = CurrentPage + 1
	self.CurrentPage = nextIndex
	
	-- 调用 SetImageSize
	self:SetImageSize()
	
	-- 序列
	-- 设置 NewButton_PreviousPage 可见
	if UE.IsValid(self.NewButton_PreviousPage) then
		self.NewButton_PreviousPage:SetVisibility(UE.ESlateVisibility.Visible)
	end
	
	-- 判断 CurrentPage + 1 是否是有效索引 (即是否还有下一页)
	local hasNextPage = (self.CurrentPage + 1) < textureLength
	if not hasNextPage then
		-- 没有下一页: NewButton_NextPage = Collapsed
		if UE.IsValid(self.NewButton_NextPage) then
			self.NewButton_NextPage:SetVisibility(UE.ESlateVisibility.Collapsed)
		end
	else
		-- 有下一页: NewButton_NextPage = Visible
		if UE.IsValid(self.NewButton_NextPage) then
			self.NewButton_NextPage:SetVisibility(UE.ESlateVisibility.Visible)
		end
	end
end

function Computer_Mail0:InitCustom()
	local textureLength = #self.TextureArray
	
	-- 判断 TextureArray 的索引 0 是否有效
	if textureLength <= 0 then
		return
	end
	
	-- IS VALID INDEX: 检查索引 0 (Lua中是索引1)
	local showTextureInfo = self.TextureArray[1]
	if not showTextureInfo then
		return
	end
	
	-- 检查 Image_Icon 是否有效并设置 Brush
	if UE.IsValid(self.Image_Icon) then
		local texture = showTextureInfo.Image
		if UE.IsValid(texture) then
			self.Image_Icon:SetBrushFromTexture(texture, false)
		end
	end
	
	-- 设置 CurrentPage = 0
	self.CurrentPage = 0
	
	-- 调用 SetImageSize
	self:SetImageSize()
	
	-- 设置 NewButton_PreviousPage = Collapsed (因为在第一页)
	if UE.IsValid(self.NewButton_PreviousPage) then
		self.NewButton_PreviousPage:SetVisibility(UE.ESlateVisibility.Collapsed)
	end
	
	-- 判断 Length > 1 来决定 NextPage 按钮可见性
	if textureLength > 1 then
		-- 有多页，显示下一页按钮
		if UE.IsValid(self.NewButton_NextPage) then
			self.NewButton_NextPage:SetVisibility(UE.ESlateVisibility.Visible)
		end
	else
		-- 只有一页，隐藏下一页按钮
		if UE.IsValid(self.NewButton_NextPage) then
			self.NewButton_NextPage:SetVisibility(UE.ESlateVisibility.Collapsed)
		end
	end
end

--- 设置图片大小
function Computer_Mail0:SetImageSize()
	local textureLength = #self.TextureArray
	
	-- 判断 TextureArray[CurrentPage] 是否有效索引
	if self.CurrentPage < 0 or self.CurrentPage >= textureLength then
		return
	end
	
	-- 获取 ShowTextureInfo (Lua索引从1开始)
	local showTextureInfo = self.TextureArray[self.CurrentPage + 1]
	if not showTextureInfo then
		return
	end
	
	-- 获取 Size
	local size = showTextureInfo.Size
	if not size then
		return
	end
	
	-- 检查 Image_Icon 是否有效
	if not UE.IsValid(self.Image_Icon) then
		return
	end
	
	-- 获取 Image_Icon 的 Slot 并转换为 CanvasPanelSlot
	local slot = self.Image_Icon.Slot
	local canvasPanelSlot = UE.Cast(UE.UCanvasPanelSlot, slot)
	
	if UE.IsValid(canvasPanelSlot) then
		-- 设置 Size
		canvasPanelSlot:SetSize(size)
	end
end

return Computer_Mail0