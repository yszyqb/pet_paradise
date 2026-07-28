---@class TianFu_C:UAEUserWidget
---@field DGSC UImage
---@field DGSC_1 UImage
---@field DGSY UImage
---@field DGSY_1 UImage
---@field Image_0 UImage
---@field Image_118 UImage
---@field Image_225 UImage
---@field Image_305 UImage
---@field Image_422 UImage
---@field Image_569 UImage
---@field JE UImage
---@field JE_1 UImage
---@field JK UImage
---@field JK_1 UImage
---@field PetCleanMaxAddDJ UTextBlock
---@field PetHealthMaxAddDJ UTextBlock
---@field PetHungerMaxAddDJ UTextBlock
---@field PetMoodMaxAddDJ UTextBlock
---@field PetSizeAddRateDJ UTextBlock
---@field PetWorkIncomeRateAddDJ UTextBlock
---@field PetWorkTimeReduceTotalDJ UTextBlock
---@field PlayerDamageRateAddDJ UTextBlock
---@field QJ UImage
---@field QJ_1 UImage
---@field SH UImage
---@field SH_1 UImage
---@field TextBlock_138 UTextBlock
---@field TextBlock_181 UTextBlock
---@field TextBlock_201 UTextBlock
---@field TextBlock_305 UTextBlock
---@field TX UImage
---@field TX_1 UImage
---@field XQ UImage
---@field XQ_1 UImage
--Edit Below--
---@class TianFu_C:UAEUserWidget
---@field DGSC UImage
---@field DGSC_1 UImage
---@field DGSY UImage
---@field DGSY_1 UImage
---@field Image_118 UImage
---@field Image_225 UImage
---@field Image_305 UImage
---@field Image_422 UImage
---@field Image_569 UImage
---@field JE UImage
---@field JE_1 UImage
---@field JK UImage
---@field JK_1 UImage
---@field PetCleanMaxAddDJ UTextBlock
---@field PetHealthMaxAddDJ UTextBlock
---@field PetHungerMaxAddDJ UTextBlock
---@field PetMoodMaxAddDJ UTextBlock
---@field PetSizeAddRateDJ UTextBlock
---@field PetWorkIncomeRateAddDJ UTextBlock
---@field PetWorkTimeReduceTotalDJ UTextBlock
---@field PlayerDamageRateAddDJ UTextBlock
---@field QJ UImage
---@field QJ_1 UImage
---@field SH UImage
---@field SH_1 UImage
---@field TextBlock_138 UTextBlock
---@field TextBlock_181 UTextBlock
---@field TextBlock_201 UTextBlock
---@field TextBlock_305 UTextBlock
---@field TX UImage
---@field TX_1 UImage
---@field XQ UImage
---@field XQ_1 UImage
local CF_FWDRPC = require("Script.Blueprint.CF_FWDRPC")
local TianFu = { bInitDoOnce = false }
local CurrencyFormatter = require("Script.Common.Utils.CurrencyFormatter")

-- 天赋配置表
-- increment: 每次升级的属性增量
-- initialValue: 属性初始值（用于计算等级）
-- maxLimit: 属性上限（nil表示无上限）
local TALENT_CONFIG = {
	PetSizeAddRate			= { increment = 0.01, initialValue = 0,   maxLimit = nil },
	PetWorkIncomeRateAdd	= { increment = 0.05, initialValue = 0,   maxLimit = nil },
	PetHealthMaxAdd			= { increment = 1,    initialValue = 100, maxLimit = nil },
	PetHungerMaxAdd			= { increment = 1,    initialValue = 100, maxLimit = nil },
	PetMoodMaxAdd			= { increment = 1,    initialValue = 100, maxLimit = nil },
	PetCleanMaxAdd			= { increment = 1,    initialValue = 100, maxLimit = nil },
	PetWorkTimeReduceTotal	= { increment = 1,    initialValue = 0,   maxLimit = 55, basePrice = 1000000 },
	PlayerDamageRateAdd		= { increment = 0.01, initialValue = 0,   maxLimit = nil },
}

-- 基础升级价格（金币）
local BASE_PRICE = 10000

local TALENT_ROW_DATA = {
	TX = { Name = "神兽体魄", Introduction = "每一等级宠物体型提升1%", PropertyName = "PetSizeAddRate" },
	DGSY = { Name = "勤劳努力", Introduction = "每一等级宠物打工收益提升10%", PropertyName = "PetWorkIncomeRateAdd" },
	JK = { Name = "强健体质", Introduction = "所有每一等级宠物健康上限提升1", PropertyName = "PetHealthMaxAdd" },
	JE = { Name = "饱腹储备", Introduction = "所有每一等级宠物饥饿提升1", PropertyName = "PetHungerMaxAdd" },
	XQ = { Name = "欢乐心境", Introduction = "所有每一等级宠物心情提升1", PropertyName = "PetMoodMaxAdd" },
	QJ = { Name = "洁净习性", Introduction = "所有每一等级宠物清洁提升1", PropertyName = "PetCleanMaxAdd" },
	DGSC = { Name = "极速工作", Introduction = "所有每一等级宠物打工用时减少1秒", PropertyName = "PetWorkTimeReduceTotal" },
	SH = { Name = "巨兽打击", Introduction = "每一等级玩家造成的伤害提升1%", PropertyName = "PlayerDamageRateAdd" },
}


function TianFu:Construct()
	--ugcprint("【TianFu+Construct】=== 开始[天赋UI构建] ===")
	local shopLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C')
	--ugcprint(string.format("【TianFu+Construct】数据层: shopLayoutPath=%s", tostring(shopLayoutPath)))
	UGCWidgetManagerSystem.SetWidgetLayout(shopLayoutPath)
	--ugcprint("【TianFu+Construct】分支: 已切换和平主界面控件布局")

	self.PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if self.PlayerController then
		self.PlayerPawn = self.PlayerController:K2_GetPawn()
	end
	--ugcprint(string.format("【TianFu+Construct】PlayerController=%s, PlayerPawn=%s",tostring(self.PlayerController), tostring(self.PlayerPawn)))
		

	self.TalentCache = {}
	self.SelectedTalentImageName = "TX"
	self.SelectedTalentInfo = TALENT_ROW_DATA.TX

	self:LuaInit();

	self:RefreshTalentDisplay()

	self:CheckPetWorkTimeMaxState()
	self:SelectTalent("TX")

	--ugcprint("【TianFu+Construct】=== [天赋UI构建]完毕 ===")
end


-- [Editor Generated Lua] function define Begin:
function TianFu:LuaInit()
	if self.bInitDoOnce then
		--ugcprint(string.format("【TianFu+LuaInit】分支: 已初始化，跳过重复绑定, bInitDoOnce=%s", tostring(self.bInitDoOnce)))
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.SH_1:BindingProperty("Visibility", self.SH_1_Visibility, self);
	self.DGSC_1:BindingProperty("Visibility", self.DGSC_1_Visibility, self);
	self.QJ_1:BindingProperty("Visibility", self.QJ_1_Visibility, self);
	self.XQ_1:BindingProperty("Visibility", self.XQ_1_Visibility, self);
	self.JE_1:BindingProperty("Visibility", self.JE_1_Visibility, self);
	self.JK_1:BindingProperty("Visibility", self.JK_1_Visibility, self);
	self.DGSY_1:BindingProperty("Visibility", self.DGSY_1_Visibility, self);
	self.TextBlock_138:BindingProperty("Text", self.TextBlock_138_Text, self);
	self.TextBlock_181:BindingProperty("Text", self.TextBlock_181_Text, self);
	self.TX.OnMouseButtonDownEvent:Bind(self.TX_OnMouseButtonDownEvent, self);
	self.SH.OnMouseButtonDownEvent:Bind(self.SH_OnMouseButtonDownEvent, self);
	self.QJ.OnMouseButtonDownEvent:Bind(self.QJ_OnMouseButtonDownEvent, self);
	self.DGSC.OnMouseButtonDownEvent:Bind(self.DGSC_OnMouseButtonDownEvent, self);
	self.XQ.OnMouseButtonDownEvent:Bind(self.XQ_OnMouseButtonDownEvent, self);
	self.JE.OnMouseButtonDownEvent:Bind(self.JE_OnMouseButtonDownEvent, self);
	self.JK.OnMouseButtonDownEvent:Bind(self.JK_OnMouseButtonDownEvent, self);
	self.DGSY.OnMouseButtonDownEvent:Bind(self.DGSY_OnMouseButtonDownEvent, self);
	self.TX_1:BindingProperty("Visibility", self.TX_1_Visibility, self);
	self.Image_422.OnMouseButtonDownEvent:Bind(self.Image_422_OnMouseButtonDownEvent, self);
	self.Image_118.OnMouseButtonDownEvent:Bind(self.Image_118_OnMouseButtonDownEvent, self);
	self.TextBlock_305:BindingProperty("Text", self.TextBlock_305_Text, self);
	self.TextBlock_201:BindingProperty("Text", self.TextBlock_201_Text, self);
	self.TextBlock_201:BindingProperty("ColorAndOpacity", self.TextBlock_201_ColorAndOpacity, self);
	self.PetWorkTimeReduceTotalDJ:BindingProperty("Text", self.PetWorkTimeReduceTotalDJ_Text, self);
	self.PetSizeAddRateDJ:BindingProperty("Text", self.PetSizeAddRateDJ_Text, self);
	self.PetWorkIncomeRateAddDJ:BindingProperty("Text", self.PetWorkIncomeRateAddDJ_Text, self);
	self.PlayerDamageRateAddDJ:BindingProperty("Text", self.PlayerDamageRateAddDJ_Text, self);
	self.PetHealthMaxAddDJ:BindingProperty("Text", self.PetHealthMaxAddDJ_Text, self);
	self.PetHungerMaxAddDJ:BindingProperty("Text", self.PetHungerMaxAddDJ_Text, self);
	self.PetMoodMaxAddDJ:BindingProperty("Text", self.PetMoodMaxAddDJ_Text, self);
	self.PetCleanMaxAddDJ:BindingProperty("Text", self.PetCleanMaxAddDJ_Text, self);
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	-- [Editor Generated Lua] BindingEvent End;
end


--- 通用天赋升级处理函数
--- 计算当前等级和价格，校验金币，调用服务端RPC执行升级
--- @param self TianFu_C 天赋升级界面实例
--- @param attrName string 天赋属性名
--- @return nil 无返回值
function TianFu:HandleTalentUpgrade(attrName)
	local funcName = "HandleTalentUpgrade" -- 当前函数名，用于统一日志前缀
	ugcprint(string.format("【TianFu+%s】=== 开始[天赋升级处理] ===", funcName))
	local hasAuthority = self.HasAuthority and self:HasAuthority() or false -- 当前天赋UI对象的端侧权威状态
	ugcprint(string.format("【TianFu+%s】数据层: self=%s, HasAuthority=%s, attrName=%s, PlayerPawn=%s, PlayerController=%s",
		funcName, tostring(self), tostring(hasAuthority), tostring(attrName), tostring(self.PlayerPawn), tostring(self.PlayerController)))

	if not self.PlayerPawn then
		ugcprint(string.format("【TianFu+%s】分支: PlayerPawn为空，取消客户端升级请求", funcName))
		ugcprint(string.format("【TianFu+%s】错误: PlayerPawn为空，不可升级", funcName))
		ugcprint(string.format("【TianFu+%s】=== [天赋升级处理]完毕：失败原因=PlayerPawn为空 ===", funcName))
		return nil
	else
		ugcprint(string.format("【TianFu+%s】分支: PlayerPawn有效，继续校验天赋配置", funcName))
	end

	local config = TALENT_CONFIG[attrName] -- 当前待升级天赋的客户端配置
	if not config then
		ugcprint(string.format("【TianFu+%s】分支: 未找到天赋配置，attrName=%s", funcName, tostring(attrName)))
		ugcprint(string.format("【TianFu+%s】错误: 未知天赋属性 %s", funcName, tostring(attrName)))
		ugcprint(string.format("【TianFu+%s】=== [天赋升级处理]完毕：失败原因=未知天赋属性 ===", funcName))
		return nil
	else
		ugcprint(string.format("【TianFu+%s】分支: 找到天赋配置，config=%s", funcName, tostring(config)))
	end

	local currentValue = UGCAttributeSystem.GetGameAttributeValue(self.PlayerPawn, attrName) or config.initialValue -- 当前天赋属性值
	ugcprint(string.format("【TianFu+%s】当前%s=%s", funcName, attrName, tostring(currentValue)))

	if config.maxLimit then
		ugcprint(string.format("【TianFu+%s】分支: 当前天赋存在上限，maxLimit=%s", funcName, tostring(config.maxLimit)))
		local nextValue = currentValue + config.increment -- 本次升级后的预期天赋属性值
		if nextValue > config.maxLimit then
			ugcprint(string.format("【TianFu+%s】分支: 下一属性值超过上限，nextValue=%s", funcName, tostring(nextValue)))
			ugcprint(string.format("【TianFu+%s】%s已达上限%s，不可继续升级", funcName, attrName, tostring(config.maxLimit)))
			ugcprint(string.format("【TianFu+%s】=== [天赋升级处理]完毕：失败原因=已达上限 ===", funcName))
			return nil
		else
			ugcprint(string.format("【TianFu+%s】分支: 下一属性值未超过上限，nextValue=%s", funcName, tostring(nextValue)))
		end
	else
		ugcprint(string.format("【TianFu+%s】分支: 当前天赋无等级上限", funcName))
	end

	local level = math.floor((currentValue - config.initialValue) / config.increment + 0.5) -- 当前天赋等级
	ugcprint(string.format("【TianFu+%s】当前等级=%s", funcName, tostring(level)))

	local basePrice = config.basePrice or BASE_PRICE -- 当前天赋的基础升级价格，缩短打工时间天赋单独从1000000金币起步
	local price = math.floor(basePrice * (1.1 ^ level)) -- 当前等级本次升级所需金币
	ugcprint(string.format("【TianFu+%s】升级价格=%s（等级%s）", funcName, tostring(price), tostring(level)))

	local currentGold = UGCAttributeSystem.GetGameAttributeValue(self.PlayerPawn, "Gold") or 0 -- 玩家当前持有金币
	ugcprint(string.format("【TianFu+%s】当前金币=%s, 需要=%s", funcName, tostring(currentGold), tostring(price)))
	if currentGold < price then
		ugcprint(string.format("【TianFu+%s】分支: 当前金币不足，取消升级", funcName))
		ugcprint(string.format("【TianFu+%s】金币不足，升级取消", funcName))
		if self.PlayerController then
			ugcprint(string.format("【TianFu+%s】分支: PlayerController有效，显示金币不足提示", funcName))
			CF_FWDRPC("ClientShowTiShi", self.PlayerController, "金币不足")
		else
			ugcprint(string.format("【TianFu+%s】分支: PlayerController为空，无法显示金币不足提示", funcName))
		end
		ugcprint(string.format("【TianFu+%s】=== [天赋升级处理]完毕：失败原因=金币不足 ===", funcName))
		return nil
	else
		ugcprint(string.format("【TianFu+%s】分支: 当前金币充足，继续发送服务端升级请求", funcName))
	end

	if not self.PlayerController then
		ugcprint(string.format("【TianFu+%s】分支: PlayerController为空，取消RPC请求", funcName))
		ugcprint(string.format("【TianFu+%s】错误: PlayerController为空", funcName))
		ugcprint(string.format("【TianFu+%s】=== [天赋升级处理]完毕：失败原因=PlayerController为空 ===", funcName))
		return nil
	else
		ugcprint(string.format("【TianFu+%s】分支: PlayerController有效，准备调用KHDRPC_Call", funcName))
	end

	local rpcCallOk, rpcResult = pcall(function() -- RPC保护调用结果与CallUnrealRPC返回值或错误信息
		return UnrealNetwork.CallUnrealRPC(self.PlayerController, self.PlayerController,
			"KHDRPC_Call", "ServerRPC_UpgradeTalent", attrName)
	end)
	if rpcCallOk then
		ugcprint(string.format("【TianFu+%s】分支: RPC请求发送完成，rpcResult=%s", funcName, tostring(rpcResult)))
	else
		ugcprint(string.format("【TianFu+%s】错误: %s", funcName, tostring(rpcResult)))
		ugcprint(string.format("【TianFu+%s】=== [天赋升级处理]完毕：失败原因=RPC调用异常 ===", funcName))
		return nil
	end

	ugcprint(string.format("【TianFu+%s】分支: RPC发送后保留本地乐观缓存，等待服务端属性复制，避免旧Pawn值覆盖新等级", funcName))

	if self.TalentCache then
		ugcprint(string.format("【TianFu+%s】分支: TalentCache有效，执行客户端乐观缓存更新", funcName))
		local newLevel = level + 1 -- 乐观更新后的天赋等级
		local newValue = currentValue + config.increment -- 乐观更新后的天赋属性值
		local newPrice = math.floor(basePrice * (1.1 ^ newLevel)) -- 下一级升级所需金币
		local isNewMaxed = (config.maxLimit and newValue >= config.maxLimit) or false -- 乐观更新后是否达到天赋上限
		self.TalentCache[attrName] = {
			level = newLevel,
			price = newPrice,
			isMaxed = isNewMaxed,
		}
		ugcprint(string.format("【TianFu+%s】乐观更新缓存: %s level=%s price=%s isMaxed=%s",funcName, attrName, tostring(newLevel), tostring(newPrice), tostring(isNewMaxed)))
	else
		ugcprint(string.format("【TianFu+%s】分支: TalentCache为空，跳过客户端乐观缓存更新", funcName))
	end

	if attrName == "PetWorkTimeReduceTotal" then
		ugcprint(string.format("【TianFu+%s】分支: 当前为缩短打工时间天赋，刷新上限状态", funcName))
		self:CheckPetWorkTimeMaxState()
	else
		ugcprint(string.format("【TianFu+%s】分支: 当前不是缩短打工时间天赋，无需刷新其上限状态", funcName))
	end

	ugcprint(string.format("【TianFu+%s】=== [天赋升级处理]完毕：RPC请求已发送 ===", funcName))
	return nil
end


--- 检测PetWorkTimeReduceTotal是否已达上限（55），若已达上限则切换图片并禁用升级按钮
--- 每次打开UI时执行，每次升级PetWorkTimeReduceTotal后立即执行
function TianFu:CheckPetWorkTimeMaxState()
	local funcName = "CheckPetWorkTimeMaxState" -- 当前函数名，用于统一日志前缀
	local hasAuthority = self.HasAuthority and self:HasAuthority() or false -- 当前天赋界面对象的端侧权威状态
	local checkOk, checkResult = false, false -- 上限检测保护调用结果与业务结果
	ugcprint(string.format("【TianFu+%s】=== 开始[检测打工用时缩减上限] ===", funcName))
	ugcprint(string.format("【TianFu+%s】数据层: self=%s, HasAuthority=%s, PlayerPawn=%s", funcName, tostring(self), tostring(hasAuthority), tostring(self.PlayerPawn)))
	checkOk, checkResult = pcall(function() -- 上限检测及界面状态判断的保护执行结果
		if not self.PlayerPawn then
			ugcprint(string.format("【TianFu+%s】分支: PlayerPawn为空，无法检测打工用时缩减上限", funcName))
			return false
		else
			ugcprint(string.format("【TianFu+%s】分支: PlayerPawn有效，读取打工用时缩减属性", funcName))
		end

		local currentValue = UGCAttributeSystem.GetGameAttributeValue(self.PlayerPawn, "PetWorkTimeReduceTotal") or 0 -- 当前打工用时缩减天赋值
		local maxLimit = 55 -- 打工用时缩减天赋上限
		ugcprint(string.format("【TianFu+%s】数据层: currentValue=%s, maxLimit=%s", funcName, tostring(currentValue), tostring(maxLimit)))
		if currentValue >= maxLimit then
			ugcprint(string.format("【TianFu+%s】分支: 当前值已达上限，currentValue=%s", funcName, tostring(currentValue)))
		else
			ugcprint(string.format("【TianFu+%s】分支: 当前值未达上限，currentValue=%s", funcName, tostring(currentValue)))
		end
		return true
	end)
	if not checkOk then
		ugcprint(string.format("【TianFu+%s】错误: %s", funcName, tostring(checkResult)))
		ugcprint(string.format("【TianFu+%s】=== [检测打工用时缩减上限]完毕：失败原因=保护调用异常 ===", funcName))
	elseif checkResult then
		ugcprint(string.format("【TianFu+%s】=== [检测打工用时缩减上限]完毕：成功 ===", funcName))
	else
		ugcprint(string.format("【TianFu+%s】=== [检测打工用时缩减上限]完毕：失败原因=PlayerPawn为空 ===", funcName))
	end
end


--- 刷新所有天赋的DJ（等级）和JG（价格）显示
--- 从玩家属性读取当前值，计算等级和价格，存入 TalentCache 供绑定回调使用
--- @param self TianFu_C 天赋升级界面实例
--- @return nil 无返回值
function TianFu:RefreshTalentDisplay()
	local funcName = "RefreshTalentDisplay" -- 当前函数名，用于统一日志前缀
	local hasAuthority = self.HasAuthority and self:HasAuthority() or false -- 当前天赋UI对象的端侧权威状态
	ugcprint(string.format("【TianFu+%s】=== 开始[刷新天赋显示] ===", funcName))
	ugcprint(string.format("【TianFu+%s】数据层: self=%s, HasAuthority=%s, PlayerPawn=%s, TalentCache=%s",
		funcName, tostring(self), tostring(hasAuthority), tostring(self.PlayerPawn), tostring(self.TalentCache)))

	local refreshOk, refreshResult = pcall(function() -- 天赋显示读取与缓存刷新保护执行结果
		if not self.PlayerPawn then
			ugcprint(string.format("【TianFu+%s】分支: PlayerPawn为空，无法读取天赋属性", funcName))
			return false
		else
			ugcprint(string.format("【TianFu+%s】分支: PlayerPawn有效，开始刷新天赋缓存", funcName))
		end

		if not self.TalentCache then
			ugcprint(string.format("【TianFu+%s】分支: TalentCache为空，创建缓存表", funcName))
			self.TalentCache = {}
		else
			ugcprint(string.format("【TianFu+%s】分支: TalentCache已存在，复用当前缓存表", funcName))
		end

		for attrName, config in pairs(TALENT_CONFIG) do -- attrName为天赋属性名，config为对应的客户端天赋配置
			local currentValue = UGCAttributeSystem.GetGameAttributeValue(self.PlayerPawn, attrName) or config.initialValue -- 当前遍历天赋的属性值
			local level = math.floor((currentValue - config.initialValue) / config.increment + 0.5) -- 当前遍历天赋的等级
			local basePrice = config.basePrice or BASE_PRICE -- 当前天赋的基础升级价格，用于生成界面价格缓存
			local price = math.floor(basePrice * (1.1 ^ level)) -- 当前遍历天赋本次升级所需金币
			local isMaxed = false -- 当前遍历天赋是否已达到属性上限
			if config.maxLimit and currentValue >= config.maxLimit then
				ugcprint(string.format("【TianFu+%s】分支: attrName=%s已达上限，currentValue=%s, maxLimit=%s",
					funcName, tostring(attrName), tostring(currentValue), tostring(config.maxLimit)))
				isMaxed = true
			else
				ugcprint(string.format("【TianFu+%s】分支: attrName=%s未达上限或无上限，currentValue=%s, maxLimit=%s",
					funcName, tostring(attrName), tostring(currentValue), tostring(config.maxLimit)))
			end

			self.TalentCache[attrName] = {
				level = level,
				price = price,
				isMaxed = isMaxed,
			}
			ugcprint(string.format("【TianFu+%s】数据层: attrName=%s, currentValue=%s, level=%s, basePrice=%s, price=%s, isMaxed=%s",
				funcName, tostring(attrName), tostring(currentValue), tostring(level), tostring(basePrice), tostring(price), tostring(isMaxed)))
		end
		return true
	end)
	if not refreshOk then
		ugcprint(string.format("【TianFu+%s】错误: %s", funcName, tostring(refreshResult)))
		ugcprint(string.format("【TianFu+%s】=== [刷新天赋显示]完毕：失败原因=保护调用异常 ===", funcName))
	elseif refreshResult then
		ugcprint(string.format("【TianFu+%s】=== [刷新天赋显示]完毕：成功 ===", funcName))
	else
		ugcprint(string.format("【TianFu+%s】=== [刷新天赋显示]完毕：失败原因=PlayerPawn为空 ===", funcName))
	end
end


--- 选择指定天赋并更新详情区域，不用尚未复制的Pawn旧值覆盖现有等级缓存
--- @param self TianFu_C 天赋升级界面实例
--- @param imageName string 天赋图片控件名称
--- @return nil 无返回值
function TianFu:SelectTalent(imageName)
	local funcName = "SelectTalent" -- 当前函数名，用于统一日志前缀
	local hasAuthority = self.HasAuthority and self:HasAuthority() or false -- 当前天赋UI对象的端侧权威状态
	local talentInfo = TALENT_ROW_DATA[imageName] -- 当前图片名称对应的天赋详情配置
	ugcprint(string.format("【TianFu+%s】=== 开始[选择天赋] ===", funcName))
	ugcprint(string.format("【TianFu+%s】数据层: self=%s, HasAuthority=%s, imageName=%s, talentInfo=%s, oldSelectedTalentImageName=%s, TalentCache=%s",
		funcName, tostring(self), tostring(hasAuthority), tostring(imageName), tostring(talentInfo),
		tostring(self.SelectedTalentImageName), tostring(self.TalentCache)))

	local selectOk, selectResult = pcall(function() -- 选择天赋保护执行结果与业务结果
		if talentInfo then
			ugcprint(string.format("【TianFu+%s】分支: 找到天赋数据，更新当前选中信息", funcName))
			self.SelectedTalentImageName = imageName
			self.SelectedTalentInfo = talentInfo
			if self.TalentCache then
				ugcprint(string.format("【TianFu+%s】分支: TalentCache有效，保留现有缓存，避免属性复制前的旧Pawn值覆盖升级等级", funcName))
			else
				ugcprint(string.format("【TianFu+%s】分支: TalentCache为空，执行首次天赋显示刷新", funcName))
				self:RefreshTalentDisplay()
			end
			return true
		else
			ugcprint(string.format("【TianFu+%s】分支: 未找到天赋数据，imageName=%s", funcName, tostring(imageName)))
			return false
		end
	end)

	if not selectOk then
		ugcprint(string.format("【TianFu+%s】错误: %s", funcName, tostring(selectResult)))
		ugcprint(string.format("【TianFu+%s】=== [选择天赋]完毕：失败原因=保护调用异常 ===", funcName))
	elseif selectResult then
		ugcprint(string.format("【TianFu+%s】数据层: newSelectedTalentImageName=%s, SelectedTalentInfo=%s",
			funcName, tostring(self.SelectedTalentImageName), tostring(self.SelectedTalentInfo)))
		ugcprint(string.format("【TianFu+%s】=== [选择天赋]完毕：成功 ===", funcName))
	else
		ugcprint(string.format("【TianFu+%s】错误: 未找到天赋数据，imageName=%s", funcName, tostring(imageName)))
		ugcprint(string.format("【TianFu+%s】=== [选择天赋]完毕：失败原因=未知天赋 ===", funcName))
	end
	return nil
end

function TianFu:GetTalentSelectedVisibility(imageName)
	--ugcprint("【TianFu+GetTalentSelectedVisibility】=== 开始[获取天赋选中可视性] ===")
	local isSelected = self.SelectedTalentImageName == imageName
	--ugcprint(string.format("【TianFu+GetTalentSelectedVisibility】数据层: imageName=%s, SelectedTalentImageName=%s, isSelected=%s", tostring(imageName), tostring(self.SelectedTalentImageName), tostring(isSelected)))
	if isSelected then
		--ugcprint("【TianFu+GetTalentSelectedVisibility】分支: 当前图片已选中，返回全穿透")
		--ugcprint("【TianFu+GetTalentSelectedVisibility】=== [获取天赋选中可视性]完毕 ===")
		return ESlateVisibility.HitTestInvisible
	else
		--ugcprint("【TianFu+GetTalentSelectedVisibility】分支: 当前图片未选中，返回隐藏")
		--ugcprint("【TianFu+GetTalentSelectedVisibility】=== [获取天赋选中可视性]完毕 ===")
		return ESlateVisibility.Hidden
	end
end

function TianFu:GetPlayerGoldValue()
	--ugcprint("【TianFu+GetPlayerGoldValue】=== 开始[获取玩家金币] ===")
	--ugcprint(string.format("【TianFu+GetPlayerGoldValue】数据层: self=%s, HasAuthority=%s, PlayerPawn=%s", tostring(self), tostring(self.HasAuthority and self:HasAuthority()), tostring(self.PlayerPawn)))
	if self.PlayerPawn then
		local goldValue = UGCAttributeSystem.GetGameAttributeValue(self.PlayerPawn, "Gold") or 0
		--ugcprint(string.format("【TianFu+GetPlayerGoldValue】分支: PlayerPawn有效, goldValue=%s", tostring(goldValue)))
		--ugcprint("【TianFu+GetPlayerGoldValue】=== [获取玩家金币]完毕 ===")
		return goldValue
	else
		--ugcprint("【TianFu+GetPlayerGoldValue】错误: PlayerPawn为空，返回0")
		--ugcprint("【TianFu+GetPlayerGoldValue】=== [获取玩家金币]完毕 ===")
		return 0
	end
end

function TianFu:GetSelectedTalentPrice()
	--ugcprint("【TianFu+GetSelectedTalentPrice】=== 开始[获取当前天赋价格] ===")
	local selectedInfo = self.SelectedTalentInfo
	local attrName = selectedInfo and selectedInfo.PropertyName or nil
	local cache = attrName and self.TalentCache and self.TalentCache[attrName] or nil
	--ugcprint(string.format("【TianFu+GetSelectedTalentPrice】数据层: selectedInfo=%s, attrName=%s, cache=%s", tostring(selectedInfo), tostring(attrName), tostring(cache)))
	if cache then
		if cache.isMaxed then
			--ugcprint("【TianFu+GetSelectedTalentPrice】分支: 当前天赋已满")
			--ugcprint("【TianFu+GetSelectedTalentPrice】=== [获取当前天赋价格]完毕 ===")
			return cache.price or BASE_PRICE, true
		else
			--ugcprint(string.format("【TianFu+GetSelectedTalentPrice】分支: 当前天赋可升级, price=%s", tostring(cache.price)))
			--ugcprint("【TianFu+GetSelectedTalentPrice】=== [获取当前天赋价格]完毕 ===")
			return cache.price or BASE_PRICE, false
		end
	else
		--ugcprint("【TianFu+GetSelectedTalentPrice】分支: 无缓存，返回基础价格")
		--ugcprint("【TianFu+GetSelectedTalentPrice】=== [获取当前天赋价格]完毕 ===")
		return BASE_PRICE, false
	end
end

function TianFu:GetTalentLevelText(attrName)
	--ugcprint("【TianFu+GetTalentLevelText】=== 开始[获取天赋等级文本] ===")
	local cache = self.TalentCache and self.TalentCache[attrName] or nil
	local level = cache and cache.level or 0
	--ugcprint(string.format("【TianFu+GetTalentLevelText】数据层: attrName=%s, TalentCache=%s, cache=%s, level=%s", tostring(attrName), tostring(self.TalentCache), tostring(cache), tostring(level)))
	if cache then
		--ugcprint("【TianFu+GetTalentLevelText】分支: 存在等级缓存")
	else
		--ugcprint("【TianFu+GetTalentLevelText】分支: 等级缓存不存在，返回0")
	end
	--ugcprint("【TianFu+GetTalentLevelText】=== [获取天赋等级文本]完毕 ===")
	return tostring(level)
end

function TianFu:TextBlock_201_Text(ReturnValue)
	--ugcprint("【TianFu+TextBlock_201_Text】=== 开始[获取当前天赋升级价格] ===")
	local price = nil
	local isMaxed = nil
	price, isMaxed = self:GetSelectedTalentPrice()
	price = CurrencyFormatter.FormatGold(price)
	--ugcprint(string.format("【TianFu+TextBlock_201_Text】数据层: price=%s, isMaxed=%s", tostring(price), tostring(isMaxed)))
	if isMaxed then
		--ugcprint("【TianFu+TextBlock_201_Text】分支: 当前天赋已满")
		--ugcprint("【TianFu+TextBlock_201_Text】=== [获取当前天赋升级价格]完毕 ===")
		return "将消耗：已满"
	else
		--ugcprint("【TianFu+TextBlock_201_Text】分支: 当前天赋未满")
		--ugcprint("【TianFu+TextBlock_201_Text】=== [获取当前天赋升级价格]完毕 ===")
		return "将消耗：" .. tostring(price)
	end
end

function TianFu:SH_1_Visibility(ReturnValue)
	return self:GetTalentSelectedVisibility("SH")
end

function TianFu:DGSC_1_Visibility(ReturnValue)
	return self:GetTalentSelectedVisibility("DGSC")
end

function TianFu:QJ_1_Visibility(ReturnValue)
	return self:GetTalentSelectedVisibility("QJ")
end

function TianFu:XQ_1_Visibility(ReturnValue)
	return self:GetTalentSelectedVisibility("XQ")
end

function TianFu:JE_1_Visibility(ReturnValue)
	return self:GetTalentSelectedVisibility("JE")
end

function TianFu:JK_1_Visibility(ReturnValue)
	return self:GetTalentSelectedVisibility("JK")
end

function TianFu:DGSY_1_Visibility(ReturnValue)
	return self:GetTalentSelectedVisibility("DGSY")
end

function TianFu:TX_1_Visibility(ReturnValue)
	return self:GetTalentSelectedVisibility("TX")
end

function TianFu:TextBlock_138_Text(ReturnValue)
	--ugcprint("【TianFu+TextBlock_138_Text】=== 开始[获取当前天赋名称] ===")
	local selectedInfo = self.SelectedTalentInfo
	local name = selectedInfo and selectedInfo.Name or ""
	--ugcprint(string.format("【TianFu+TextBlock_138_Text】数据层: selectedInfo=%s, name=%s", tostring(selectedInfo), tostring(name)))
	--ugcprint("【TianFu+TextBlock_138_Text】=== [获取当前天赋名称]完毕 ===")
	return name
end

function TianFu:TextBlock_181_Text(ReturnValue)
	--ugcprint("【TianFu+TextBlock_181_Text】=== 开始[获取当前天赋介绍] ===")
	local selectedInfo = self.SelectedTalentInfo
	local introduction = selectedInfo and selectedInfo.Introduction or ""
	--ugcprint(string.format("【TianFu+TextBlock_181_Text】数据层: selectedInfo=%s, introduction=%s", tostring(selectedInfo), tostring(introduction)))
	--ugcprint("【TianFu+TextBlock_181_Text】=== [获取当前天赋介绍]完毕 ===")
	return introduction
end

function TianFu:TX_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	--ugcprint(string.format("【TianFu+TX_OnMouseButtonDownEvent】=== 开始[选择TX天赋] ===, MyGeometry=%s, MouseEvent=%s, ReturnValue=%s", tostring(MyGeometry), tostring(MouseEvent), tostring(ReturnValue)))
	self:SelectTalent("TX")
	--ugcprint("【TianFu+TX_OnMouseButtonDownEvent】=== [选择TX天赋]完毕 ===")
	return nil
end

function TianFu:SH_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint(string.format("【TianFu+SH_OnMouseButtonDownEvent】=== 开始[选择SH天赋] ===, MyGeometry=%s, MouseEvent=%s, ReturnValue=%s", tostring(MyGeometry), tostring(MouseEvent), tostring(ReturnValue)))
	self:SelectTalent("SH")
	ugcprint("【TianFu+SH_OnMouseButtonDownEvent】=== [选择SH天赋]完毕 ===")
	return nil
end

function TianFu:QJ_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint(string.format("【TianFu+QJ_OnMouseButtonDownEvent】=== 开始[选择QJ天赋] ===, MyGeometry=%s, MouseEvent=%s, ReturnValue=%s", tostring(MyGeometry), tostring(MouseEvent), tostring(ReturnValue)))
	self:SelectTalent("QJ")
	ugcprint("【TianFu+QJ_OnMouseButtonDownEvent】=== [选择QJ天赋]完毕 ===")
	return nil
end

function TianFu:DGSC_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint(string.format("【TianFu+DGSC_OnMouseButtonDownEvent】=== 开始[选择DGSC天赋] ===, MyGeometry=%s, MouseEvent=%s, ReturnValue=%s", tostring(MyGeometry), tostring(MouseEvent), tostring(ReturnValue)))
	self:SelectTalent("DGSC")
	ugcprint("【TianFu+DGSC_OnMouseButtonDownEvent】=== [选择DGSC天赋]完毕 ===")
	return nil
end

function TianFu:XQ_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint(string.format("【TianFu+XQ_OnMouseButtonDownEvent】=== 开始[选择XQ天赋] ===, MyGeometry=%s, MouseEvent=%s, ReturnValue=%s", tostring(MyGeometry), tostring(MouseEvent), tostring(ReturnValue)))
	self:SelectTalent("XQ")
	ugcprint("【TianFu+XQ_OnMouseButtonDownEvent】=== [选择XQ天赋]完毕 ===")
	return nil
end

function TianFu:JE_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint(string.format("【TianFu+JE_OnMouseButtonDownEvent】=== 开始[选择JE天赋] ===, MyGeometry=%s, MouseEvent=%s, ReturnValue=%s", tostring(MyGeometry), tostring(MouseEvent), tostring(ReturnValue)))
	self:SelectTalent("JE")
	ugcprint("【TianFu+JE_OnMouseButtonDownEvent】=== [选择JE天赋]完毕 ===")
	return nil
end

function TianFu:JK_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint(string.format("【TianFu+JK_OnMouseButtonDownEvent】=== 开始[选择JK天赋] ===, MyGeometry=%s, MouseEvent=%s, ReturnValue=%s", tostring(MyGeometry), tostring(MouseEvent), tostring(ReturnValue)))
	self:SelectTalent("JK")
	ugcprint("【TianFu+JK_OnMouseButtonDownEvent】=== [选择JK天赋]完毕 ===")
	return nil
end

function TianFu:DGSY_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	--ugcprint(string.format("【TianFu+DGSY_OnMouseButtonDownEvent】=== 开始[选择DGSY天赋] ===, MyGeometry=%s, MouseEvent=%s, ReturnValue=%s", tostring(MyGeometry), tostring(MouseEvent), tostring(ReturnValue)))
	self:SelectTalent("DGSY")
	--ugcprint("【TianFu+DGSY_OnMouseButtonDownEvent】=== [选择DGSY天赋]完毕 ===")
	return nil
end

function TianFu:Image_422_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	--ugcprint(string.format("【TianFu+Image_422_OnMouseButtonDownEvent】=== 开始[关闭天赋UI] ===, MyGeometry=%s, MouseEvent=%s, ReturnValue=%s", tostring(MyGeometry), tostring(MouseEvent), tostring(ReturnValue)))
	local defaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	--ugcprint(string.format("【TianFu+Image_422_OnMouseButtonDownEvent】数据层: defaultLayoutPath=%s", tostring(defaultLayoutPath)))
	UGCWidgetManagerSystem.SetWidgetLayout(defaultLayoutPath)
	--ugcprint("【TianFu+Image_422_OnMouseButtonDownEvent】分支: 已恢复默认主界面控件布局")
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	--ugcprint("【TianFu+Image_422_OnMouseButtonDownEvent】=== [关闭天赋UI]完毕 ===")
	return nil
end


function TianFu:Image_118_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint(string.format("【TianFu+Image_118_OnMouseButtonDownEvent】=== 开始[提升当前选中天赋] ===, MyGeometry=%s, MouseEvent=%s, ReturnValue=%s", tostring(MyGeometry), tostring(MouseEvent), tostring(ReturnValue)))
	local selectedInfo = self.SelectedTalentInfo
	local attrName = selectedInfo and selectedInfo.PropertyName or nil
	ugcprint(string.format("【TianFu+Image_118_OnMouseButtonDownEvent】数据层: SelectedTalentImageName=%s, selectedInfo=%s, attrName=%s", tostring(self.SelectedTalentImageName), tostring(selectedInfo), tostring(attrName)))
	if attrName and attrName ~= "" then
		ugcprint("【TianFu+Image_118_OnMouseButtonDownEvent】分支: 已选中天赋，执行升级")
		self:HandleTalentUpgrade(attrName)
	else
		ugcprint("【TianFu+Image_118_OnMouseButtonDownEvent】分支: 未选中有效天赋，取消升级")
	end
	ugcprint("【TianFu+Image_118_OnMouseButtonDownEvent】=== [提升当前选中天赋]完毕 ===")
	return nil
end


function TianFu:TextBlock_305_Text(ReturnValue)
	--ugcprint("【TianFu+TextBlock_305_Text】=== 开始[获取玩家金币文本] ===")
	local goldValue = self:GetPlayerGoldValue()
	local goldText = CurrencyFormatter.FormatGold(goldValue)
	--ugcprint(string.format("【TianFu+TextBlock_305_Text】数据层: goldValue=%s, goldText=%s", tostring(goldValue), tostring(goldText)))
	--ugcprint("【TianFu+TextBlock_305_Text】=== [获取玩家金币文本]完毕 ===")
	return goldText
end

function TianFu:TextBlock_201_ColorAndOpacity(ReturnValue)
	--ugcprint("【TianFu+TextBlock_201_ColorAndOpacity】=== 开始[获取升级价格颜色] ===")
	local goldValue = self:GetPlayerGoldValue()
	local price = nil
	local isMaxed = nil
	price, isMaxed = self:GetSelectedTalentPrice()
	local canUpgrade = (not isMaxed) and goldValue >= price
	--ugcprint(string.format("【TianFu+TextBlock_201_ColorAndOpacity】数据层: goldValue=%s, price=%s, isMaxed=%s, canUpgrade=%s", tostring(goldValue), tostring(price), tostring(isMaxed), tostring(canUpgrade)))
	if canUpgrade then
		--ugcprint("【TianFu+TextBlock_201_ColorAndOpacity】分支: 金币足够，返回白色")
		--ugcprint("【TianFu+TextBlock_201_ColorAndOpacity】=== [获取升级价格颜色]完毕 ===")
		return { SpecifiedColor = { R = 1, G = 1, B = 1, A = 1 }, ColorUseRule = 0 }
	else
		--ugcprint("【TianFu+TextBlock_201_ColorAndOpacity】分支: 金币不足或天赋已满，返回红色")
		--ugcprint("【TianFu+TextBlock_201_ColorAndOpacity】=== [获取升级价格颜色]完毕 ===")
		return { SpecifiedColor = { R = 1, G = 0, B = 0, A = 1 }, ColorUseRule = 0 }
	end
end

function TianFu:PetWorkTimeReduceTotalDJ_Text(ReturnValue)
	--ugcprint("【TianFu+PetWorkTimeReduceTotalDJ_Text】=== 开始[获取打工总缩减秒数等级] ===")
	local levelText = self:GetTalentLevelText("PetWorkTimeReduceTotal")
	--ugcprint(string.format("【TianFu+PetWorkTimeReduceTotalDJ_Text】数据层: levelText=%s", tostring(levelText)))
	--ugcprint("【TianFu+PetWorkTimeReduceTotalDJ_Text】=== [获取打工总缩减秒数等级]完毕 ===")
	return levelText
end

function TianFu:PetSizeAddRateDJ_Text(ReturnValue)
	--ugcprint("【TianFu+PetSizeAddRateDJ_Text】=== 开始[获取体型增幅比例等级] ===")
	local levelText = self:GetTalentLevelText("PetSizeAddRate")
	--ugcprint(string.format("【TianFu+PetSizeAddRateDJ_Text】数据层: levelText=%s", tostring(levelText)))
	--ugcprint("【TianFu+PetSizeAddRateDJ_Text】=== [获取体型增幅比例等级]完毕 ===")
	return levelText
end

function TianFu:PetWorkIncomeRateAddDJ_Text(ReturnValue)
	--ugcprint("【TianFu+PetWorkIncomeRateAddDJ_Text】=== 开始[获取打工收益加成等级] ===")
	local levelText = self:GetTalentLevelText("PetWorkIncomeRateAdd")
	--ugcprint(string.format("【TianFu+PetWorkIncomeRateAddDJ_Text】数据层: levelText=%s", tostring(levelText)))
	--ugcprint("【TianFu+PetWorkIncomeRateAddDJ_Text】=== [获取打工收益加成等级]完毕 ===")
	return levelText
end

function TianFu:PlayerDamageRateAddDJ_Text(ReturnValue)
	--ugcprint("【TianFu+PlayerDamageRateAddDJ_Text】=== 开始[获取玩家伤害加成等级] ===")
	local levelText = self:GetTalentLevelText("PlayerDamageRateAdd")
	--ugcprint(string.format("【TianFu+PlayerDamageRateAddDJ_Text】数据层: levelText=%s", tostring(levelText)))
	--ugcprint("【TianFu+PlayerDamageRateAddDJ_Text】=== [获取玩家伤害加成等级]完毕 ===")
	return levelText
end

function TianFu:PetHealthMaxAddDJ_Text(ReturnValue)
	--ugcprint("【TianFu+PetHealthMaxAddDJ_Text】=== 开始[获取宠物健康上限等级] ===")
	local levelText = self:GetTalentLevelText("PetHealthMaxAdd")
	--ugcprint(string.format("【TianFu+PetHealthMaxAddDJ_Text】数据层: levelText=%s", tostring(levelText)))
	--ugcprint("【TianFu+PetHealthMaxAddDJ_Text】=== [获取宠物健康上限等级]完毕 ===")
	return levelText
end

function TianFu:PetHungerMaxAddDJ_Text(ReturnValue)
	--ugcprint("【TianFu+PetHungerMaxAddDJ_Text】=== 开始[获取宠物饥饿上限等级] ===")
	local levelText = self:GetTalentLevelText("PetHungerMaxAdd")
	--ugcprint(string.format("【TianFu+PetHungerMaxAddDJ_Text】数据层: levelText=%s", tostring(levelText)))
	--ugcprint("【TianFu+PetHungerMaxAddDJ_Text】=== [获取宠物饥饿上限等级]完毕 ===")
	return levelText
end

function TianFu:PetMoodMaxAddDJ_Text(ReturnValue)
	--ugcprint("【TianFu+PetMoodMaxAddDJ_Text】=== 开始[获取宠物心情上限等级] ===")
	local levelText = self:GetTalentLevelText("PetMoodMaxAdd")
	--ugcprint(string.format("【TianFu+PetMoodMaxAddDJ_Text】数据层: levelText=%s", tostring(levelText)))
	--ugcprint("【TianFu+PetMoodMaxAddDJ_Text】=== [获取宠物心情上限等级]完毕 ===")
	return levelText
end

function TianFu:PetCleanMaxAddDJ_Text(ReturnValue)
	--ugcprint("【TianFu+PetCleanMaxAddDJ_Text】=== 开始[获取宠物清洁上限等级] ===")
	local levelText = self:GetTalentLevelText("PetCleanMaxAdd")
	--ugcprint(string.format("【TianFu+PetCleanMaxAddDJ_Text】数据层: levelText=%s", tostring(levelText)))
	--ugcprint("【TianFu+PetCleanMaxAddDJ_Text】=== [获取宠物清洁上限等级]完毕 ===")
	return levelText
end

-- [Editor Generated Lua] function define End;

return TianFu
