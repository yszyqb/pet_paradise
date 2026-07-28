---@class AN_YLAN_C:UAEUserWidget
---@field Button_73 UButton
--Edit Below--
local AN_YLAN = { bInitDoOnce = false } -- AN_YLAN界面脚本对象，记录按钮是否已完成初始化绑定
local PetChoiceUIPath = 'Asset/UI/PetChoice1.PetChoice1_C' -- 区域选择宠物UI资源路径，用于点击按钮后弹出选择宠物界面
local PetChoiceUI = nil -- 当前由AN_YLAN按钮创建的选择宠物UI实例，用于重复点击时先销毁旧实例

local function IsAnyUIOpen()
    local playerController = UGCGameSystem.GetLocalPlayerController()
    if not playerController then
        return false
    end
    if playerController.CurrentAreaStopButtonWidget then
        ugcprint("【AN_YLAN+IsAnyUIOpen】分支: 存在停止按钮UI，其他UI正在打开")
        return true
    end
    return false
end


--- 初始化打开打工区提示UI，绑定按钮事件。
---@return nil 无返回值
function AN_YLAN:Construct()
	ugcprint("【AN_YLAN+Construct】=== 开始[初始化打开打工区提示UI] ===")
	self.Button_73.OnClicked:Add(self.Button_73_OnClicked, self);
	ugcprint("【AN_YLAN+Construct】数据: self=" .. tostring(self) .. ", Button_73=" .. tostring(self.Button_73))
	local bOk, ErrorMessage = pcall(function()
		ugcprint("【AN_YLAN+Construct】分支: 交由LuaInit执行按钮事件绑定，避免重复绑定")
		self:LuaInit();
	end)
	ugcprint("【AN_YLAN+Construct】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
	if bOk then
		ugcprint("【AN_YLAN+Construct】分支: 初始化打开打工区提示UI执行成功")
	else
		ugcprint("【AN_YLAN+Construct】错误: " .. tostring(ErrorMessage))
	end
	ugcprint("【AN_YLAN+Construct】=== [初始化打开打工区提示UI]完毕 ===")
	return nil
end


-- function AN_YLAN:Tick(MyGeometry, InDeltaTime)

-- end

-- function AN_YLAN:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
--- 绑定AN_YLAN蓝图按钮点击事件。
---@return nil 无返回值
function AN_YLAN:LuaInit()
	ugcprint("【AN_YLAN+LuaInit】=== 开始[绑定按钮事件] ===")
	ugcprint("【AN_YLAN+LuaInit】数据: self=" .. tostring(self) .. ", bInitDoOnce=" .. tostring(self.bInitDoOnce) .. ", Button_73=" .. tostring(self.Button_73))
	if self.bInitDoOnce then
		ugcprint("【AN_YLAN+LuaInit】分支: 已完成初始化，跳过重复绑定")
		ugcprint("【AN_YLAN+LuaInit】=== [绑定按钮事件]完毕 ===")
		return nil;
	end
	self.bInitDoOnce = true;
	if self.Button_73 then
		ugcprint("【AN_YLAN+LuaInit】分支: Button_73有效，开始绑定点击事件")
		
	else
		ugcprint("【AN_YLAN+LuaInit】错误: Button_73为空，无法绑定点击事件")
	end
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	
	-- [Editor Generated Lua] BindingEvent End;
	ugcprint("【AN_YLAN+LuaInit】数据: Button_73点击事件绑定完成")
	ugcprint("【AN_YLAN+LuaInit】=== [绑定按钮事件]完毕 ===")
	return nil
end

--- 点击按钮后弹出进入打工区后原来的选择宠物UI。
---@return nil 无返回值
function AN_YLAN:Button_73_OnClicked()
	ugcprint("【AN_YLAN+Button_73_OnClicked】=== 开始[弹出选择宠物UI] ===")
		if IsAnyUIOpen() then
			ugcprint("【AN_YLAN+Button_73_OnClicked】分支: 其他UI正在打开，跳过弹出选择宠物UI")
			ugcprint("【AN_YLAN+Button_73_OnClicked】=== [弹出选择宠物UI]完毕 ===")
			return nil
		end
		local PlayerController = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器，用于创建选择宠物UI实例
		ugcprint("【AN_YLAN+Button_73_OnClicked】数据: PlayerController=" .. tostring(PlayerController))
		if PlayerController then
			local Path = UGCGameSystem.GetUGCResourcesFullPath(PetChoiceUIPath) -- 选择宠物UI完整资源路径，用于加载UI蓝图类
			ugcprint("【AN_YLAN+Button_73_OnClicked】数据: Path=" .. tostring(Path))
			local Class = UGCObjectUtility.LoadClass(Path) -- 选择宠物UI蓝图类，用于创建Widget实例
			ugcprint("【AN_YLAN+Button_73_OnClicked】数据: Class=" .. tostring(Class))
			PetChoiceUI = UserWidget.NewWidgetObjectBP(PlayerController, Class)
				ugcprint("【AN_YLAN+Button_73_OnClicked】数据: 新建PetChoiceUI=" .. tostring(PetChoiceUI))
				if PetChoiceUI then
					PetChoiceUI.AreaCareType = self.AreaCareType or PlayerController.AreaCareType or "Play"
					PetChoiceUI.AreaRideType = self.AreaRideType or PlayerController.AreaRideType or "FerrisWheel"
					PetChoiceUI.EntryButtonWidget = self
					PlayerController.CurrentAreaEntryButtonWidget = self
					ugcprint("【AN_YLAN+Button_73_OnClicked】数据: AreaCareType=" .. tostring(PetChoiceUI.AreaCareType) .. ", AreaRideType=" .. tostring(PetChoiceUI.AreaRideType))
					PetChoiceUI:AddToViewport(1001)
					ugcprint("【AN_YLAN+Button_73_OnClicked】分支: 选择宠物UI已添加到视口")
				else
					ugcprint("【AN_YLAN+Button_73_OnClicked】错误: 无法创建选择宠物UI实例")
				end
		else
			ugcprint("【AN_YLAN+Button_73_OnClicked】错误: PlayerController为空")
		end
	ugcprint("【AN_YLAN+Button_73_OnClicked】=== [弹出选择宠物UI]完毕 ===")
	return nil;
end

-- [Editor Generated Lua] function define End;

return AN_YLAN
