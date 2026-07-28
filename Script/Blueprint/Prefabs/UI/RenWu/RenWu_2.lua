---@class RenWu_2_C:UUserWidget
---@field Button_54 UButton
---@field Button_98 UButton
---@field Image_48 UImage
---@field Image_386 UImage
---@field RenWuLan RenWuLan_C
---@field TextBlock_95 UTextBlock
--Edit Below--
local RenWu_1 = { bInitDoOnce = false }
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具

local TimeUtils = require("Script.Common.Utils.TimeUtils") 


function RenWu_1:Construct()
	-- 切换到商店主界面布局
	local ShopLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C')
	UGCWidgetManagerSystem.SetWidgetLayout(ShopLayoutPath)
	self.Button_54.OnClicked:Add(self.Button_54_OnClicked, self);
	self.Button_98.OnClicked:Add(self.Button_98_OnClicked, self);
	self:LuaInit();
end


-- function RenWu_1:Tick(MyGeometry, InDeltaTime)

-- end

-- function RenWu_1:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function RenWu_1:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.TextBlock_95:BindingProperty("Text", self.TextBlock_95_Text, self);
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	
	-- [Editor Generated Lua] BindingEvent End;

	-- 跨天检测：如果跨天了向服务端请求重置每日打工计数
	self:TryResetDailyWorkCount()

	-- 初始化完美打工图标状态
	self:RefreshPerfectWorkState()

	-- 注入父UI引用到RenWuLan，供页面切换时关闭当前页
	if self.RenWuLan then
		self.RenWuLan.ParentWidget = self
	end
end

--- 设置Image控件纹理的工具函数
---@param ImageWidget UImage 图片控件
---@param RelativePath string 图片资源相对路径（如 'TuPian/RenWu/RW6.RW6'）
function RenWu_1:SetImageTexture(ImageWidget, RelativePath)
	if not ImageWidget or not RelativePath then
		return
	end
	local FullPath = UGCGameSystem.GetUGCResourcesFullPath(RelativePath)
	local Texture = UGCObjectUtility.LoadObject(FullPath)
	if Texture then
		ImageWidget:SetBrushFromTexture(Texture, true)
	end
end

--- 跨天检测：读取 DaylityResetDate 判断是否需要重置每日打工计数
--- 仅做客户端预判断，实际重置由服务端 RPC 处理（幂等安全）
function RenWu_1:TryResetDailyWorkCount()
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		--[[ output log disabled ]]
		--[[ output log disabled ]]
		return
	end
	local PlayerPawn = PlayerController:K2_GetPawn()
	if not PlayerPawn then
		--[[ output log disabled ]]
		--[[ output log disabled ]]
		return
	end
	-- 读取上次重置日期（GetGameAttributeValue 双端可用）
	local lastResetDate = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "DaylityResetDate") or 0
	lastResetDate = math.floor(lastResetDate)
	--[[ output log disabled ]]
	-- 获取当前UTC天数（使用TimeUtils统一时间）
	local currentDay = TimeUtils.GetCurrentDay()
	--[[ output log disabled ]]

	local lastResetValue = tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "DaylityResetDate")) or 0 -- 存档中的上次每日任务刷新时间。
	local lastResetTimestamp = lastResetValue -- 兼容新版本保存的服务器时间戳。
	if lastResetTimestamp > 0 and lastResetTimestamp < 1000000000 then
		lastResetTimestamp = math.floor(lastResetTimestamp) * 86400 -- 旧版本保存的是UTC天数，转换为当天零点时间戳。
	end
	local currentTimestamp = TimeUtils.GetCurrentTimeSec() -- 当前服务器时间戳。
	local elapsedSeconds = currentTimestamp - lastResetTimestamp -- 距离上次每日任务刷新的服务器时间差。
	local shouldReset = lastResetTimestamp <= 0 or elapsedSeconds >= 86400 -- 首次进入或满24小时才允许刷新。
	--[[ output log disabled ]]
	if shouldReset then
		--[[ output log disabled ]]
		UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "KHDRPC_Call", "ServerRPC_ResetDailyWorkCount")
	else
		--[[ output log disabled ]]
	end
	--[[ output log disabled ]]
end

--- 刷新完美打工任务状态（图标 + 按钮可用性）
function RenWu_1:RefreshPerfectWorkState()
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【RenWu_2+RefreshPerfectWorkState】错误: PlayerController为空")
		return
	end
	local PlayerPawn = PlayerController:K2_GetPawn()
	if not PlayerPawn then
		ugcprint("【RenWu_2+RefreshPerfectWorkState】错误: PlayerPawn为空")
		return
	end
	-- 检查是否已领取过（DaylityPerfectWorkCount=9999999为已领取标记）
	local DaylityPerfectWorkCount = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "DaylityPerfectWorkCount") or 0
	DaylityPerfectWorkCount = math.floor(DaylityPerfectWorkCount)
	if DaylityPerfectWorkCount >= 9999999 then
		--[[ output log disabled ]]
		self:SetImageTexture(self.Image_386, 'TuPian/RenWu/RW7.RW7')
		self.Button_98:SetIsEnabled(false)
		--[[ output log disabled ]]
		return
	end
	--[[ output log disabled ]]
	if DaylityPerfectWorkCount >= 5 then
		--[[ output log disabled ]]
		self:SetImageTexture(self.Image_386, 'TuPian/RenWu/RW6.RW6')
		self.Button_98:SetIsEnabled(true)
	else
		--[[ output log disabled ]]
		self.Button_98:SetIsEnabled(false)
	end
	--[[ output log disabled ]]
end

--- 完美打工领取按钮 → 通过RPC转到服务端领取奖励
function RenWu_1:Button_98_OnClicked()
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【RenWu_2+Button_98_OnClicked】错误: PlayerController为空")
		return nil
	end
	local PlayerPawn = PlayerController:K2_GetPawn()
	if not PlayerPawn then
		ugcprint("【RenWu_2+Button_98_OnClicked】错误: PlayerPawn为空")
		return nil
	end
	-- 客户端检查是否已领取（GetGameAttributeValue 双端可用）
	local DaylityPerfectWorkCount = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "DaylityPerfectWorkCount") or 0
	DaylityPerfectWorkCount = math.floor(DaylityPerfectWorkCount)
	--[[ output log disabled ]]
	if DaylityPerfectWorkCount >= 9999999 then
		--[[ output log disabled ]]
		return nil
	end
	if DaylityPerfectWorkCount < 5 then
		--[[ output log disabled ]]
		--[[ output log disabled ]]
		return nil
	end
	-- 通过RPC调用服务端领取奖励
	UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "KHDRPC_Call", "ServerRPC_ClaimPerfectWorkReward")
	--[[ output log disabled ]]
	-- 乐观更新：客户端先切换图片和按钮状态
	self:SetImageTexture(self.Image_386, 'TuPian/RenWu/RW7.RW7')
	self.Button_98:SetIsEnabled(false)
	--[[ output log disabled ]]
	return nil
end

-- 获取完美打工进度文本（格式：%d / 5）
function RenWu_1:TextBlock_95_Text(ReturnValue)
	local ugcprint = LimitedLog.CreatePrinter(self, "TextBlock_95_Text") -- 当前文本返回日志共计最多输出三条
	--[[ output log disabled ]]
	local DaylityPerfectWorkCount = 0
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if PlayerController then
		local PlayerPawn = PlayerController:K2_GetPawn()
		if PlayerPawn then
			DaylityPerfectWorkCount = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "DaylityPerfectWorkCount") or 0
		end
	end
	DaylityPerfectWorkCount = math.floor(DaylityPerfectWorkCount)
	if DaylityPerfectWorkCount > 5 then
		DaylityPerfectWorkCount = 5
	end
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	return string.format("(%d / 5)", DaylityPerfectWorkCount)
end

--- 关闭按钮 → 隐藏并销毁当前UI，恢复默认主界面布局
function RenWu_1:Button_54_OnClicked()
	ugcprint("【RenWu_2+Button_54_OnReleased】=== 开始[关闭当前UI] ===")
	-- 恢复默认主界面布局
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	UGCWidgetManagerSystem.SetWidgetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【RenWu_2+Button_54_OnReleased】=== [关闭当前UI]完毕 ===")
	return nil
end

-- [Editor Generated Lua] function define End;

return RenWu_1
