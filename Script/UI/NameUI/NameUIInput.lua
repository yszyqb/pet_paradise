---@class NameUIInput_C:UUserWidget
---@field Button_54 UButton
---@field CloseBtn UButton
---@field Image_192 UImage
---@field Image_390 UImage
---@field TextBox UEditableTextBox
---@field PetName FString
--Edit Below--
local CF_FWDRPC = require("Script.Blueprint.CF_FWDRPC")
local NameUIInput = { bInitDoOnce = false } 


function NameUIInput:Construct()
	self:LuaInit();
	
end


-- function NameUIInput:Tick(MyGeometry, InDeltaTime)

-- end

-- function NameUIInput:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function NameUIInput:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.TextBox:BindingProperty("Text", self.TextBox_Text, self);
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	self.Button_54.OnClicked:Add(self.Button_54_OnClicked, self);
	self.TextBox.OnTextCommitted:Add(self.TextBox_OnTextCommitted, self);
	self.CloseBtn.OnClicked:Add(self.CloseBtn_OnClicked, self);
	-- [Editor Generated Lua] BindingEvent End;
end

--- 确认改名按钮：限制宠物名最少1个字符，最多7个字符
function NameUIInput:Button_54_OnClicked()
	--[[ output log disabled ]]
	PlayerControllers = UGCGameSystem.GetLocalPlayerController();
	local nameLen = self.PetName and #self.PetName or 0
	--[[ output log disabled ]]
	if nameLen < 1 then
		ugcprint("【NameUIInput+Button_54_OnClicked】错误: 宠物名不能为空")
		CF_FWDRPC("ClientShowTiShi", PlayerControllers, "请输入宠物名")
		--[[ output log disabled ]]
		return nil
	end
	if nameLen > 7 then
		ugcprint("【NameUIInput+Button_54_OnClicked】错误: 宠物名过长(" .. tostring(nameLen) .. "字)，最大允许7个字符")
		CF_FWDRPC("ClientShowTiShi", PlayerControllers, "宠物名最多7个字符")
		--[[ output log disabled ]]
		return nil
	end
	UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "PetNameChange", self.PetName,
        PlayerControllers.PetStateUI.PetActor, false)
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	--[[ output log disabled ]]
	return nil;
end

--- 文本框输入回调：限制输入并显示当前长度
function NameUIInput:TextBox_OnTextCommitted(Text, CommitMethod)
	self.PetName = Text;
    self.TextBox:SetText(self.PetName);
	--[[ output log disabled ]]
    return nil;
end


function NameUIInput:TextBox_Text(ReturnValue)
	return "";
end

function NameUIInput:CloseBtn_OnClicked()
--[[ output log disabled ]]
UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	return nil;
end

-- [Editor Generated Lua] function define End;

return NameUIInput