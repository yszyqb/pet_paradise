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
---@field TextBlock_Title UTextBlock
--Edit Below--
local WidgetLayoutHelper = require("Script.Common.Utils.WidgetLayoutHelper") -- 主界面布局统一切换器（幂等 + 失败重试 + 延迟兜底）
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

--- 离线收益标题相关常量：标题控件在资产中默认位于原点且尺寸为0，需运行时摆放。
local OFFLINE_INCOME_TITLE_TEXT = "宠物离线收益" -- 离线收益面板标题文案
local OFFLINE_TITLE_POSITION = { X = -640, Y = -470 } -- 标题控件在画布中的位置，位于已处理状态文本上方
local OFFLINE_TITLE_SIZE = { X = 840, Y = 46 } -- 标题控件尺寸，与其他文本控件同宽

--- 运行时校正标题控件布局：资产中新增的 TextBlock_Title 默认位于原点且尺寸为0，需摆放后才能显示。
--- @param titleWidget userdata 标题文本控件
--- @param funcName string 调用方函数名，用于日志归属
--- @return boolean 是否完成布局校正
local function EnsureTitleLayout(titleWidget, funcName)
	local layoutReady = titleWidget and titleWidget._OfflineTitleLayoutReady == true -- 本次实例是否已经校正过布局
	if not (titleWidget and titleWidget.Slot) then
		ugcprint("【RevenueUI+" .. funcName .. "】分支: 标题控件或Slot不可用，跳过布局校正")
		return false
	end
	if layoutReady then
		return true
	end
	local slot = titleWidget.Slot -- 标题控件的画布槽位
	local ok, errorInfo = pcall(function() -- 布局校正的保护执行结果及错误信息
		if slot.SetAutoSize then
			slot:SetAutoSize(false)
		end
		if slot.SetPosition then
			slot:SetPosition(OFFLINE_TITLE_POSITION)
		end
		if slot.SetSize then
			slot:SetSize(OFFLINE_TITLE_SIZE)
		end
	end)
	titleWidget._OfflineTitleLayoutReady = ok == true
	ugcprint("【RevenueUI+" .. funcName .. "】数据: 标题布局校正 ok=" .. tostring(ok) .. ", error=" .. tostring(errorInfo))
	return ok == true
end

---@return nil 无返回值
function RevenueUI:Construct()
	local ShopLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C')
	WidgetLayoutHelper.SetLayout(ShopLayoutPath)
	self:LuaInit();
	local funcName = "Construct" -- 当前函数名
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	local ok, errorMessage = pcall(function() -- 初始化保护结果和错误信息
		self:UpdateOfflineIncome(0, 0, 0, 0, 0)
	end)
	ugcprint("【RevenueUI+" .. funcName .. "】数据: ok=" .. tostring(ok) .. ", error=" .. tostring(errorMessage))
	if ok then
		--[[ output log disabled ]]
	else
		ugcprint("【RevenueUI+" .. funcName .. "】错误: 默认文本初始化失败, error=" .. tostring(errorMessage))
	end
	--[[ output log disabled ]]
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
	--[[ output log disabled ]]
	--[[ output log disabled ]]





	local ok, errorMessage = pcall(function() -- 文本控件更新保护结果和错误信息
		if self.TextBlock_Title and self.TextBlock_Title.SetText then
			self.TextBlock_Title:SetText(OFFLINE_INCOME_TITLE_TEXT)
			EnsureTitleLayout(self.TextBlock_Title, funcName)
			--[[ output log disabled ]]
		else
			ugcprint("【RevenueUI+" .. funcName .. "】错误: TextBlock_Title 不可用")
		end
		if self.TextBlock_SettledCount and self.TextBlock_SettledCount.SetText then
			self.TextBlock_SettledCount:SetText("本次结算 " .. tostring(settledValue) .. " 次")
			--[[ output log disabled ]]
		else
			ugcprint("【RevenueUI+" .. funcName .. "】错误: TextBlock_SettledCount 不可用")
		end
		if self.TextBlock_Gold and self.TextBlock_Gold.SetText then
			self.TextBlock_Gold:SetText(" +" .. tostring(goldValue))
			--[[ output log disabled ]]
		else
			ugcprint("【RevenueUI+" .. funcName .. "】错误: TextBlock_Gold 不可用")
		end
		if self.TextBlock_Exp and self.TextBlock_Exp.SetText then
			self.TextBlock_Exp:SetText(" +" .. tostring(expValue))
			--[[ output log disabled ]]
		else
			ugcprint("【RevenueUI+" .. funcName .. "】错误: TextBlock_Exp 不可用")
		end
		if self.TextBlock_RemainingTime and self.TextBlock_RemainingTime.SetText then
			local remainingDurationText = FormatRemainingDuration(remainingValue) -- 时分秒格式的托管剩余时长
			self.TextBlock_RemainingTime:SetText("托管剩余时长 " .. remainingDurationText)
			--[[ output log disabled ]]
			--[[ output log disabled ]]
		else
			ugcprint("【RevenueUI+" .. funcName .. "】错误: TextBlock_RemainingTime 不可用")
		end
		if self.TextBlock_Status and self.TextBlock_Status.SetText then
			self.TextBlock_Status:SetText("已处理 " .. tostring(petValue) .. " 只宠物")
			--[[ output log disabled ]]
		else
			ugcprint("【RevenueUI+" .. funcName .. "】错误: TextBlock_Status 不可用")
		end
		if self.TextBlock_81 and self.TextBlock_81.SetText then
			self.TextBlock_81:SetText("登录后自动结算")
			--[[ output log disabled ]]
		else
			ugcprint("【RevenueUI+" .. funcName .. "】错误: TextBlock_81 不可用")
		end
	end)
	ugcprint("【RevenueUI+" .. funcName .. "】数据: updateOk=" .. tostring(ok) .. ", error=" .. tostring(errorMessage))
	if ok then
		--[[ output log disabled ]]
	else
		ugcprint("【RevenueUI+" .. funcName .. "】错误: 离线收益 UI 更新异常, error=" .. tostring(errorMessage))
	end
	--[[ output log disabled ]]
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
	local funcName = "Button_57_OnClicked" -- 当前函数名
	local alreadyClosed = self._OfflineIncomeClosed == true -- 本次实例是否已经执行过关闭流程
	ugcprint("【RevenueUI+" .. funcName .. "】入口: self=" .. tostring(self) .. ", alreadyClosed=" .. tostring(alreadyClosed))
	if alreadyClosed then
		ugcprint("【RevenueUI+" .. funcName .. "】分支: 面板已关闭，跳过重复的隐藏与销毁，避免访问失效控件")
		return nil
	end
	self._OfflineIncomeClosed = true
	local hideOk, hideError = pcall(function() -- 隐藏面板的保护执行结果
		UGCWidgetManagerSystem.HideWidget(self)
	end)
	local destroyOk, destroyError = pcall(function() -- 销毁面板的保护执行结果
		UGCWidgetManagerSystem.DestroyWidget(self)
	end)
	-- 关闭离线收益界面后必须恢复默认主界面布局，否则 HUD 会停留在 ShanDian（带攻击键的原生布局）。
	WidgetLayoutHelper.RestoreDefault("RevenueUI:Close")
	ugcprint("【RevenueUI+" .. funcName .. "】出口: hideOk=" .. tostring(hideOk) .. ", hideError=" .. tostring(hideError) .. ", destroyOk=" .. tostring(destroyOk) .. ", destroyError=" .. tostring(destroyError))
	return nil;
end

-- [Editor Generated Lua] function define End;

return RevenueUI
