---@class Mail_UIBP_C:UUserWidget
---@field Button_Sys UButton
---@field CanvasPanel_System UCanvasPanel
---@field CloseButton UButton
---@field DeleteAllButton UButton
---@field EmptyTip UCanvasPanel
---@field EmptyTipText UTextBlock
---@field Image_Mail_System UImage
---@field Image_SystemDian UImage
---@field ImageRedPointSys UImage
---@field MailItemDetail_UIBP MailItemDetail_UIBP_C
---@field MailList UGC_ReuseList2_C
---@field MailNumText UTextBlock
---@field MailTipText UTextBlock
---@field ReadAllButton UButton
---@field ReceiveAllButton UButton
---@field ScaleBox_IPX UScaleBox
---@field TextBlock_Sys UTextBlock
---@field TextRedPointSys UTextBlock
---@field ItemTipUIClassPath FSoftClassPath
--Edit Below--
local Mail_UIBP = { bInitDoOnce = false } 

--- 启用/禁用指定标签页按钮（设置选中/未选中样式）
---@param IsEnable boolean 是否启用（选中状态）
---@param Name string 标签页名称: "Sys"
function Mail_UIBP:EnableTabButton(IsEnable, Name)
	local btn = nil
	local txt = nil
	local img = nil

	-- 根据名称获取对应的控件引用
	if Name == "Sys" then
		btn = self.Button_Sys
		txt = self.TextBlock_Sys
		img = self.Image_Mail_System
	end
	
	-- 统一设置样式（使用 pcall 安全调用，避免 UGC 环境不支持某些 API）
	if txt and img then
		-- 尝试设置可见性
		local visibility = nil
		if ESlateVisibility and ESlateVisibility.HitTestInvisible then
			visibility = ESlateVisibility.HitTestInvisible
		elseif UE and UE.ESlateVisibility and UE.ESlateVisibility.HitTestInvisible then
			visibility = UE.ESlateVisibility.HitTestInvisible
		end
		
		if IsEnable then
			-- 选中状态：白色高亮
			-- 尝试创建 FSlateColor（可能在 UGC 环境不支持）
			local success, whiteColor = pcall(function()
				if UE and UE.FSlateColor then
					local color = UE.FSlateColor()
					color.SpecifiedColor = UE.FLinearColor(1.0, 1.0, 1.0, 1.0)
					return color
				end
				return nil
			end)
			
			if success and whiteColor then
				pcall(function() txt:SetColorAndOpacity(whiteColor) end)
			end
			
			if visibility then
				pcall(function() txt:SetVisibility(visibility) end)
			end
			
			-- Image 可以直接用 FLinearColor
			pcall(function()
				if UE and UE.FLinearColor then
					img:SetColorAndOpacity(UE.FLinearColor(1.0, 1.0, 1.0, 1.0))
				end
			end)
			
			if visibility then
				pcall(function() img:SetVisibility(visibility) end)
			end
		else
			-- 未选中状态：灰色 (R=65, G=58, B=57, A=255)
			local success, grayColor = pcall(function()
				if UE and UE.FSlateColor then
					local color = UE.FSlateColor()
					color.SpecifiedColor = UE.FLinearColor(65/255, 58/255, 57/255, 1.0)
					return color
				end
				return nil
			end)
			
			if success and grayColor then
				pcall(function() txt:SetColorAndOpacity(grayColor) end)
			end
			
			if visibility then
				pcall(function() txt:SetVisibility(visibility) end)
			end
			
			pcall(function()
				if UE and UE.FLinearColor then
					img:SetColorAndOpacity(UE.FLinearColor(65/255, 58/255, 57/255, 1.0))
				end
			end)
			
			if visibility then
				pcall(function() img:SetVisibility(visibility) end)
			end
		end
	end
end

function Mail_UIBP:Construct()
	-- TODO: 蓝图函数库中的UI函数，需要在Construct中调用
	-- SetAdaptationLobby(self.ScaleBox_IPX)
end

-- function Mail_UIBP:Tick(MyGeometry, InDeltaTime)

-- end

function Mail_UIBP:Destruct()
	-- 解绑邮件列表事件
	if self.MailList then
		if self.MailList.OnUpdateItem then
			self.MailList.OnUpdateItem:RemoveAll()
		end
		-- OnItemRecycle 属性可能不存在，忽略
	end

	-- 解绑按钮事件（如果有动态绑定的）
	if self.CloseButton then
		self.CloseButton.OnClicked:RemoveAll()
	end
	if self.DeleteAllButton then
		self.DeleteAllButton.OnClicked:RemoveAll()
	end
	if self.ReceiveAllButton then
		self.ReceiveAllButton.OnClicked:RemoveAll()
	end
	if self.ReadAllButton then
		self.ReadAllButton.OnClicked:RemoveAll()
	end

	-- 解绑邮件详情按钮事件
	if self.MailItemDetail_UIBP then
		if self.MailItemDetail_UIBP.Button_Close then
			self.MailItemDetail_UIBP.Button_Close.OnClicked:RemoveAll()
		end
		if self.MailItemDetail_UIBP.Button_Recv then
			self.MailItemDetail_UIBP.Button_Recv.OnClicked:RemoveAll()
		end
		if self.MailItemDetail_UIBP.Button_Delete then
			self.MailItemDetail_UIBP.Button_Delete.OnClicked:RemoveAll()
		end
		if self.MailItemDetail_UIBP.Button_View then
			self.MailItemDetail_UIBP.Button_View.OnClicked:RemoveAll()
		end
		if self.MailItemDetail_UIBP.Button_Go then
			self.MailItemDetail_UIBP.Button_Go.OnClicked:RemoveAll()
		end
		if self.MailItemDetail_UIBP.Button_Bug then
			self.MailItemDetail_UIBP.Button_Bug.OnClicked:RemoveAll()
		end
	end

	-- 清空引用
	self.MailList = nil
	self.MailItemDetail_UIBP = nil
	self.CloseButton = nil
	self.DeleteAllButton = nil
	self.ReceiveAllButton = nil
	self.ReadAllButton = nil
end

return Mail_UIBP