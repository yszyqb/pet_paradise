---@class RevenueUI_C:UUserWidget
---@field Button_57 UButton
---@field Image_180 UImage
---@field Image_242 UImage
---@field TextBlock_81 UTextBlock
---@field TextBlock_Exp UTextBlock
---@field TextBlock_Gold UTextBlock
---@field TextBlock_RemainingTime UTextBlock
---@field TextBlock_SettledCount UTextBlock
---@field TextBlock_Status UTextBlock
--Edit Below--
local RevenueUI = { bInitDoOnce = false } -- 离线收益 UI 脚本实例

--- 将托管剩余小时数格式化为时分秒，避免向玩家展示小数小时。
---@param remainingHours number 托管剩余小时数
---@return string 时分秒格式的剩余时长文本
local function FormatRemainingDuration(remainingHours)
	local totalSeconds = math.max(math.floor((tonumber(remainingHours) or 0) * 3600), 0) -- 归一化后的剩余秒数
	local hours = math.floor(totalSeconds / 3600) -- 完整小时数
	local minutes = math.floor((totalSeconds % 3600) / 60) -- 剩余完整分钟数
	local seconds = totalSeconds % 60 -- 剩余秒数
	return string.format("%02d:%02d:%02d", hours, minutes, seconds)
end

---初始化离线收益 UI 的默认文本。
---@return nil 无返回值
function RevenueUI:Construct()
	local ShopLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C')
	UGCWidgetManagerSystem.SetWidgetLayout(ShopLayoutPath)
	self:LuaInit();
	local funcName = "Construct" -- 当前函数名
	ugcprint("【RevenueUI+" .. funcName .. "】=== 开始[初始化离线收益UI] ===")
	ugcprint("【RevenueUI+" .. funcName .. "】数据: self=" .. tostring(self))
	local ok, errorMessage = pcall(function() -- 初始化保护结果和错误信息
		self:UpdateOfflineIncome(0, 0, 0, 0, 0)
	end)
	ugcprint("【RevenueUI+" .. funcName .. "】数据: ok=" .. tostring(ok) .. ", error=" .. tostring(errorMessage))
	if ok then
		ugcprint("【RevenueUI+" .. funcName .. "】分支: 默认文本初始化成功")
	else
		ugcprint("【RevenueUI+" .. funcName .. "】错误: 默认文本初始化失败, error=" .. tostring(errorMessage))
	end
	ugcprint("【RevenueUI+" .. funcName .. "】=== [初始化离线收益UI]完毕 ===")
end

--- 更新宠物离线结算汇总文本。
---@param totalGold number 离线结算金币
---@param totalExp number 离线结算经验
---@param settledCount number 离线结算次数
---@param remainingHours number 结算后剩余离线时长
---@param petCount number 本次处理的宠物数量
---@return nil 无返回值
function RevenueUI:UpdateOfflineIncome(totalGold, totalExp, settledCount, remainingHours, petCount)
	local funcName = "UpdateOfflineIncome" -- 当前函数名
	local goldValue = math.floor(tonumber(totalGold) or 0) -- 归一化后的金币收益
	local expValue = math.floor(tonumber(totalExp) or 0) -- 归一化后的经验收益
	local settledValue = math.floor(tonumber(settledCount) or 0) -- 归一化后的结算次数
	local remainingValue = math.max(tonumber(remainingHours) or 0, 0) -- 归一化后的剩余时长
	local petValue = math.max(math.floor(tonumber(petCount) or 0), 0) -- 归一化后的宠物数量
	ugcprint("【RevenueUI+" .. funcName .. "】=== 开始[更新离线收益UI] ===")
	ugcprint("【RevenueUI+" .. funcName .. "】数据: self=" .. tostring(self)
		.. ", totalGold=" .. tostring(goldValue)
		.. ", totalExp=" .. tostring(expValue)
		.. ", settledCount=" .. tostring(settledValue)
		.. ", remainingHours=" .. tostring(remainingValue)
		.. ", petCount=" .. tostring(petValue))
	local ok, errorMessage = pcall(function() -- 文本控件更新保护结果和错误信息
		if self.TextBlock_Title and self.TextBlock_Title.SetText then
			self.TextBlock_Title:SetText("宠物离线收益")
			ugcprint("【RevenueUI+" .. funcName .. "】分支: 标题文本已更新")
		else
			ugcprint("【RevenueUI+" .. funcName .. "】错误: TextBlock_Title 不可用")
		end
		if self.TextBlock_SettledCount and self.TextBlock_SettledCount.SetText then
			self.TextBlock_SettledCount:SetText("本次结算 " .. tostring(settledValue) .. " 次")
			ugcprint("【RevenueUI+" .. funcName .. "】分支: 结算次数文本已更新")
		else
			ugcprint("【RevenueUI+" .. funcName .. "】错误: TextBlock_SettledCount 不可用")
		end
		if self.TextBlock_Gold and self.TextBlock_Gold.SetText then
			self.TextBlock_Gold:SetText(" +" .. tostring(goldValue))
			ugcprint("【RevenueUI+" .. funcName .. "】分支: 金币文本已更新")
		else
			ugcprint("【RevenueUI+" .. funcName .. "】错误: TextBlock_Gold 不可用")
		end
		if self.TextBlock_Exp and self.TextBlock_Exp.SetText then
			self.TextBlock_Exp:SetText(" +" .. tostring(expValue))
			ugcprint("【RevenueUI+" .. funcName .. "】分支: 经验文本已更新")
		else
			ugcprint("【RevenueUI+" .. funcName .. "】错误: TextBlock_Exp 不可用")
		end
		if self.TextBlock_RemainingTime and self.TextBlock_RemainingTime.SetText then
			local remainingDurationText = FormatRemainingDuration(remainingValue) -- 时分秒格式的托管剩余时长
			self.TextBlock_RemainingTime:SetText("托管剩余时长 " .. remainingDurationText)
			ugcprint("【RevenueUI+" .. funcName .. "】数据: remainingDurationText=" .. tostring(remainingDurationText))
			ugcprint("【RevenueUI+" .. funcName .. "】分支: 剩余时长文本已更新")
		else
			ugcprint("【RevenueUI+" .. funcName .. "】错误: TextBlock_RemainingTime 不可用")
		end
		if self.TextBlock_Status and self.TextBlock_Status.SetText then
			self.TextBlock_Status:SetText("已处理 " .. tostring(petValue) .. " 只宠物")
			ugcprint("【RevenueUI+" .. funcName .. "】分支: 状态文本已更新")
		else
			ugcprint("【RevenueUI+" .. funcName .. "】错误: TextBlock_Status 不可用")
		end
		if self.TextBlock_81 and self.TextBlock_81.SetText then
			self.TextBlock_81:SetText("登录后自动结算")
			ugcprint("【RevenueUI+" .. funcName .. "】分支: 辅助提示文本已更新")
		else
			ugcprint("【RevenueUI+" .. funcName .. "】错误: TextBlock_81 不可用")
		end
	end)
	ugcprint("【RevenueUI+" .. funcName .. "】数据: updateOk=" .. tostring(ok) .. ", error=" .. tostring(errorMessage))
	if ok then
		ugcprint("【RevenueUI+" .. funcName .. "】分支: 离线收益 UI 更新成功")
	else
		ugcprint("【RevenueUI+" .. funcName .. "】错误: 离线收益 UI 更新异常, error=" .. tostring(errorMessage))
	end
	ugcprint("【RevenueUI+" .. funcName .. "】=== [更新离线收益UI]完毕 ===")
end

-- function RevenueUI:Tick(MyGeometry, InDeltaTime)

-- end

-- function RevenueUI:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function RevenueUI:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	self.Button_57.OnClicked:Add(self.Button_57_OnClicked, self);
	-- [Editor Generated Lua] BindingEvent End;
end

function RevenueUI:Button_57_OnClicked()
	UGCWidgetManagerSystem.HideWidget(self)
    UGCWidgetManagerSystem.DestroyWidget(self)
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	return nil;
end

-- [Editor Generated Lua] function define End;

return RevenueUI
