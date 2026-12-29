---@class NewUGCWidgetLayoutBlueprint_C:UserWidgetLayout
---@field MainUI_AimMode_16_C_0 MainUI_AimMode_16_C
---@field MainUI_BackPack_C_0 MainUI_BackPack_C
---@field MainUI_Bear_130_C_0 MainUI_Bear_130_C
---@field MainUI_Chat_15_C_0 MainUI_Chat_15_C
---@field MainUI_CountDown_54_C_0 MainUI_CountDown_54_C
---@field MainUI_Crawl_C_0 MainUI_Crawl_C
---@field MainUI_Crouch_C_0 MainUI_Crouch_C
---@field MainUI_Door_07_C_0 MainUI_Door_07_C
---@field MainUI_DrawBow_139_C_0 MainUI_DrawBow_139_C
---@field MainUI_ElerDriver_09_C_0 MainUI_ElerDriver_09_C
---@field MainUI_Emoji_33_C_0 MainUI_Emoji_33_C
---@field MainUI_Extend_V169_C_0 MainUI_Extend_V169_C
---@field MainUI_FireLeft_C_0 MainUI_FireLeft_C
---@field MainUI_FireRight_C_0 MainUI_FireRight_C
---@field MainUI_FirstAid_C_0 MainUI_FirstAid_C
---@field MainUI_FPS_TPS_Switch_C_0 MainUI_FPS_TPS_Switch_C
---@field MainUI_FriendsList_C_0 MainUI_FriendsList_C
---@field MainUI_Getoff_Vehicle_25_C_0 MainUI_Getoff_Vehicle_25_C
---@field MainUI_Joystick_C_0 MainUI_Joystick_C
---@field MainUI_Jump_C_0 MainUI_Jump_C
---@field MainUI_LeanSide_Left_22_C_0 MainUI_LeanSide_Left_22_C
---@field MainUI_LeanSide_Right_23_C_0 MainUI_LeanSide_Right_23_C
---@field MainUI_Like_124_C_0 MainUI_Like_124_C
---@field MainUI_LookAround_C_0 MainUI_LookAround_C
---@field MainUI_Map_C_0 MainUI_Map_C
---@field MainUI_Microphone_Btn_C_0 MainUI_Microphone_Btn_C
---@field MainUI_Navigator_C_0 MainUI_Navigator_C
---@field MainUI_Pickup_32_C_0 MainUI_Pickup_32_C
---@field MainUI_PickupBox_30_C_0 MainUI_PickupBox_30_C
---@field MainUI_Pistol_C_0 MainUI_Pistol_C
---@field MainUI_PlayerInfo_C_0 MainUI_PlayerInfo_C
---@field MainUI_ProjectCancle_35_C_0 MainUI_ProjectCancle_35_C
---@field MainUI_Projectile_C_0 MainUI_Projectile_C
---@field MainUI_QuickSign_55_C_0 MainUI_QuickSign_55_C
---@field MainUI_Reload_14_C_0 MainUI_Reload_14_C
---@field MainUI_Rescue_08_C_0 MainUI_Rescue_08_C
---@field MainUI_Rush_C_0 MainUI_Rush_C
---@field MainUI_Scope_29_C_0 MainUI_Scope_29_C
---@field MainUI_ScopeList_42_C_0 MainUI_ScopeList_42_C
---@field MainUI_ScopeSide_43_C_0 MainUI_ScopeSide_43_C
---@field MainUI_Setting_Btn_C_0 MainUI_Setting_Btn_C
---@field MainUI_SurviveInfo_C_0 MainUI_SurviveInfo_C
---@field MainUI_SutraIsland_Kill_184_C_0 MainUI_SutraIsland_Kill_184_C
---@field MainUI_Tandem_185_C_0 MainUI_Tandem_185_C
---@field MainUI_VehicleProbe_161_C_0 MainUI_VehicleProbe_161_C
---@field MainUI_Voice_Btn_C_0 MainUI_Voice_Btn_C
---@field MainUI_Weapon1_C_0 MainUI_Weapon1_C
---@field MainUI_Weapon2_C_0 MainUI_Weapon2_C
---@field MainUI_WinFlag_56_C_0 MainUI_WinFlag_56_C
--Edit Below--
local NativeHudHider = require("Script.Common.Utils.NativeHudHider")

local NewUGCWidgetLayoutBlueprint = { bInitDoOnce = false } 

--- 攻击（开火）按钮 UI 总开关。
--- 当前需求：玩家界面布局里的攻击按钮 UI 关闭，左右开火键一律隐藏且不再显示。
--- 需要恢复「装备武器后显示开火键」的旧行为时，把这里改成 true 即可（其余调用方无需改动）。
local FIRE_BTN_UI_ENABLED = false

--- 消耗品道具栏（MainUI_FirstAid）UI 总开关。
--- 当前需求：主界面不再显示竖排的道具快捷栏（含「空」格与展开箭头）。
--- 需要恢复显示时，把这里改成 true 即可（其余调用方无需改动）。
local FIRST_AID_UI_ENABLED = false

--- 被关闭 HUD 元素的兜底巡检间隔（秒）。
--- 原生 HUD 在武器/载具等状态变化时会直接改写控件可见性，单次隐藏会被覆盖，故周期性压回隐藏。
local HUD_HIDE_GUARD_INTERVAL = 1.0

--- 顶部方位标尺（罗盘条）UI 总开关。
--- 当前需求：主界面顶部不再显示方位刻度条（15/30/45… + 东北/东/东南/南 那一条）。
--- 需要恢复显示时，把这里改成 true 即可（其余调用方无需改动）。
local NAVIGATOR_UI_ENABLED = false

--- 把控件压成 Collapsed（SetVisibility 内部对同值有短路，不会产生额外脏标记）
---@param Widget UWidget 目标控件
local function CollapseWidget(Widget)
	-- 走 NativeHudHider 的统一口径：官方强制折叠计数 + 可见性 + UGC 隐藏接口
	NativeHudHider.Collapse(Widget)
end

function NewUGCWidgetLayoutBlueprint:Construct()
	-- 保存全局引用，供 PlayerController 与全屏守卫驱动原生 HUD 显隐
	if type(_G) == "table" then
		rawset(_G, "_UGCWidgetLayout", self)
	end
	-- 武器槽位和手枪武器UI不属于本地图玩法，创建HUD后直接隐藏。
	self:SetWeaponUIVisible(false)
	-- 攻击按钮UI关闭：创建HUD后立即隐藏，并由巡检定时器保证不会再冒出来
	self:SetFireBtnVisible(false)
	-- 顶部方位标尺（罗盘条）关闭：创建HUD后整条收起，并由巡检定时器保持隐藏
	self:SetNavigatorVisible(false)
	-- 消耗品道具栏关闭：创建HUD后立即隐藏，并由巡检定时器保证不会再冒出来
	self:SetFirstAidVisible(false)
	self:_StartHudHideGuard()
end

--- 控制武器槽位/手枪武器UI显隐
---@param bVisible boolean true=显示, false=隐藏
function NewUGCWidgetLayoutBlueprint:SetWeaponUIVisible(bVisible)
	local Visibility = bVisible and UE.ESlateVisibility.SelfHitTestInvisible or UE.ESlateVisibility.Collapsed
	if self.MainUI_Weapon1_C_0 then
		self.MainUI_Weapon1_C_0:SetVisibility(Visibility)
	end
	if self.MainUI_Weapon2_C_0 then
		self.MainUI_Weapon2_C_0:SetVisibility(Visibility)
	end
	if self.MainUI_Pistol_C_0 then
		self.MainUI_Pistol_C_0:SetVisibility(Visibility)
	end
end

--- 控制开火键显隐
--- FIRE_BTN_UI_ENABLED 为 false 时，无论传什么都只会隐藏。
---@param bVisible boolean true=显示, false=隐藏
function NewUGCWidgetLayoutBlueprint:SetFireBtnVisible(bVisible)
	local Show = FIRE_BTN_UI_ENABLED and bVisible
	local Visibility = Show and UE.ESlateVisibility.SelfHitTestInvisible or UE.ESlateVisibility.Collapsed
	if self.MainUI_FireLeft_C_0 then
		self.MainUI_FireLeft_C_0:SetVisibility(Visibility)
	end
	if self.MainUI_FireRight_C_0 then
		self.MainUI_FireRight_C_0:SetVisibility(Visibility)
	end
end

--- 查询开火键是否允许显示（其他脚本判断时统一走这里，不要各写一份开关）
---@return boolean true=允许显示, false=已关闭
function NewUGCWidgetLayoutBlueprint:IsFireBtnEnabled()
	return FIRE_BTN_UI_ENABLED
end

--- 控制消耗品道具栏（MainUI_FirstAid）显隐
--- FIRST_AID_UI_ENABLED 为 false 时，无论传什么都只会隐藏。
---@param bVisible boolean true=显示, false=隐藏
function NewUGCWidgetLayoutBlueprint:SetFirstAidVisible(bVisible)
	local Show = FIRST_AID_UI_ENABLED and bVisible
	local Visibility = Show and UE.ESlateVisibility.SelfHitTestInvisible or UE.ESlateVisibility.Collapsed
	if self.MainUI_FirstAid_C_0 then
		self.MainUI_FirstAid_C_0:SetVisibility(Visibility)
	end
end

--- 查询消耗品道具栏是否允许显示（其他脚本判断时统一走这里，不要各写一份开关）
---@return boolean true=允许显示, false=已关闭
function NewUGCWidgetLayoutBlueprint:IsFirstAidEnabled()
	return FIRST_AID_UI_ENABLED
end

--- 控制顶部方位标尺（罗盘条）显隐
--- 写法与消耗品道具栏（SetFirstAidVisible）保持一致：整条收起，不做子控件查找。
--- NAVIGATOR_UI_ENABLED 为 false 时，无论传什么都只会隐藏。
---@param bVisible boolean true=显示, false=隐藏
function NewUGCWidgetLayoutBlueprint:SetNavigatorVisible(bVisible)
	local Show = NAVIGATOR_UI_ENABLED and bVisible
	local Visibility = Show and UE.ESlateVisibility.SelfHitTestInvisible or UE.ESlateVisibility.Collapsed
	if self.MainUI_Navigator_C_0 then
		self.MainUI_Navigator_C_0:SetVisibility(Visibility)
	end
end

--- 查询顶部方位标尺是否允许显示（统一走这里，不要各写一份开关）
---@return boolean true=允许显示, false=已关闭
function NewUGCWidgetLayoutBlueprint:IsNavigatorEnabled()
	return NAVIGATOR_UI_ENABLED
end

--- 启动被关闭 HUD 元素的巡检：周期性把开火键与罗盘条压回隐藏，
--- 防止原生 HUD 在武器/载具等状态变化时把可见性改回来。
function NewUGCWidgetLayoutBlueprint:_StartHudHideGuard()
	if self._HudHideGuardDelegate then
		return
	end
	if FIRE_BTN_UI_ENABLED and NAVIGATOR_UI_ENABLED and FIRST_AID_UI_ENABLED then
		return
	end

	self._HudHideGuardDelegate = ObjectExtend.CreateDelegate(self, function()
		if UE and UE.IsValid and not UE.IsValid(self) then
			return
		end
		CollapseWidget(self.MainUI_FireLeft_C_0)
		CollapseWidget(self.MainUI_FireRight_C_0)
		if not NAVIGATOR_UI_ENABLED then
			self:SetNavigatorVisible(false)
		end
		if not FIRST_AID_UI_ENABLED then
			self:SetFirstAidVisible(false)
		end
	end)
	self._HudHideGuardTimerHandle = KismetSystemLibrary.K2_SetTimerDelegateForLua(self._HudHideGuardDelegate, self, HUD_HIDE_GUARD_INTERVAL, true)
end

function NewUGCWidgetLayoutBlueprint:Destruct()
	if self._HudHideGuardTimerHandle then
		pcall(function()
			if KismetSystemLibrary and KismetSystemLibrary.K2_ClearAndInvalidateTimerHandle then
				KismetSystemLibrary.K2_ClearAndInvalidateTimerHandle(self, self._HudHideGuardTimerHandle)
			elseif KismetSystemLibrary and KismetSystemLibrary.K2_ClearTimerHandle then
				KismetSystemLibrary.K2_ClearTimerHandle(self, self._HudHideGuardTimerHandle)
			end
		end)
		self._HudHideGuardTimerHandle = nil
	end
	self._HudHideGuardDelegate = nil
	if type(_G) == "table" and rawget(_G, "_UGCWidgetLayout") == self then
		rawset(_G, "_UGCWidgetLayout", nil)
	end
end

return NewUGCWidgetLayoutBlueprint
