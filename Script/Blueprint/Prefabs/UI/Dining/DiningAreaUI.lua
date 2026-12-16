---@class DiningAreaUI_C:UAEUserWidget
---@field Button_73 UButton
--Edit Below--
local DiningAreaUI = { bInitDoOnce = false } -- DiningAreaUI界面脚本对象，记录按钮是否已完成初始化绑定
local PetChoiceUIPath = 'Asset/UI/PetChoice1.PetChoice1_C' -- 区域选择宠物UI资源路径，用于点击按钮后弹出选择宠物界面
local PetChoiceUI = nil -- 当前由DiningAreaUI按钮创建的选择宠物UI实例，用于重复点击时先销毁旧实例

local function IsAnyUIOpen()
    local playerController = UGCGameSystem.GetLocalPlayerController()
    if not playerController then
        return false
    end
    if playerController.CurrentAreaStopButtonWidget then
        --[[ output log disabled ]]
        return true
    end
    return false
end


--- 初始化打开打工区提示UI，绑定按钮事件。
---@return nil 无返回值
local GuideTargets = require("Script.Common.Utils.TutorialMissionTracker")
function DiningAreaUI:Construct()
	pcall(require("Script.Common.UI.UIMotionKit").BindHudButton, self, self.Button_73, self)
    GuideTargets.Entry("Feed", self)
	--[[ output log disabled ]]
	self.Button_73.OnClicked:Add(self.Button_73_OnClicked, self);
	--[[ output log disabled ]]
	local bOk, ErrorMessage = pcall(function()
		--[[ output log disabled ]]
		self:LuaInit();
	end)
	ugcprint("【DiningAreaUI+Construct】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
	if bOk then
		--[[ output log disabled ]]
	else
		ugcprint("【DiningAreaUI+Construct】错误: " .. tostring(ErrorMessage))
	end
	--[[ output log disabled ]]
	return nil
end


-- function DiningAreaUI:Tick(MyGeometry, InDeltaTime)

-- end

-- function DiningAreaUI:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
--- 绑定DiningAreaUI蓝图按钮点击事件。
---@return nil 无返回值
function DiningAreaUI:LuaInit()
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	if self.bInitDoOnce then
		--[[ output log disabled ]]
		--[[ output log disabled ]]
		return nil;
	end
	self.bInitDoOnce = true;
	if self.Button_73 then
		--[[ output log disabled ]]
		
	else
		ugcprint("【DiningAreaUI+LuaInit】错误: Button_73为空，无法绑定点击事件")
	end
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	
	-- [Editor Generated Lua] BindingEvent End;
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	return nil
end

--- 点击按钮后弹出进入打工区后原来的选择宠物UI。
---@return nil 无返回值
function DiningAreaUI:Button_73_OnClicked()
    -- 试玩中途替换脚本可能仍引用旧版引导模块；不能调用缺失接口，也不能绕过选宠校验。
    if not GuideTargets.Allowed or not GuideTargets.Forced or not GuideTargets.Selected then
        require("Script.Common.UI.TipsPopupHelper").Show(UGCGameSystem.GetLocalPlayerController(),"引导已更新，请退出本局后重新进入。",3,nil,1200)
        return
    end
    if not GuideTargets.Allowed("Feed", self) then return end
	--[[ output log disabled ]]
		if IsAnyUIOpen() then
			--[[ output log disabled ]]
			--[[ output log disabled ]]
			return nil
		end
		local PlayerController = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器，用于创建选择宠物UI实例
		--[[ output log disabled ]]
		if PlayerController then
			local Path = UGCGameSystem.GetUGCResourcesFullPath(PetChoiceUIPath) -- 选择宠物UI完整资源路径，用于加载UI蓝图类
			--[[ output log disabled ]]
			local Class = UGCObjectUtility.LoadClass(Path) -- 选择宠物UI蓝图类，用于创建Widget实例
			--[[ output log disabled ]]
			PetChoiceUI = UserWidget.NewWidgetObjectBP(PlayerController, Class)
				--[[ output log disabled ]]
				if PetChoiceUI then
					PetChoiceUI.AreaCareType = GuideTargets.Forced() and "Feed" or (self.AreaCareType or PlayerController.AreaCareType or "Play")
					PetChoiceUI.AreaRideType = GuideTargets.Forced() and "" or (self.AreaRideType or PlayerController.AreaRideType or "FerrisWheel")
					PetChoiceUI.EntryButtonWidget = self
					PlayerController.CurrentAreaEntryButtonWidget = self
					--[[ output log disabled ]]
					PetChoiceUI:AddToViewport(1001)
					--[[ output log disabled ]]
				else
					ugcprint("【DiningAreaUI+Button_73_OnClicked】错误: 无法创建选择宠物UI实例")
				end
		else
			ugcprint("【DiningAreaUI+Button_73_OnClicked】错误: PlayerController为空")
		end
	--[[ output log disabled ]]
	return nil;
end

-- [Editor Generated Lua] function define End;

function DiningAreaUI:Destruct()
    GuideTargets.RemoveEntry("Feed", self)
end

return DiningAreaUI
