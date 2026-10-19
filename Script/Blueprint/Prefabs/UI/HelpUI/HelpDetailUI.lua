---@class HelpDetailUI_C:UUserWidget
---@field HelpImg UImage
---@field ReturnBtn UImage
---@field WorkingBtn UButton
--Edit Below--
local HelpDetailUI = { bInitDoOnce = false } 
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）


function HelpDetailUI:Construct()
	self:InitMotion()
	ugcprint("【HelpDetailUI+Construct】开始构造帮助详情界面, self=" .. tostring(self))
	self:LuaInit();
	ugcprint("【HelpDetailUI+Construct】帮助详情界面初始化完成")
end


-- function HelpDetailUI:Tick(MyGeometry, InDeltaTime)

-- end

-- function HelpDetailUI:Destruct()

-- end

--- 设置帮助图片（由 MainHelpUI 创建后调用）
--- @param imagePath string 图片资源路径，如 "TuPian/HelpImg/2petWork.2petWork"
function HelpDetailUI:SetHelpImage(imagePath)
    --[[ output log disabled ]]
    if not self.HelpImg then
        ugcprint("【HelpDetailUI+SetHelpImage】错误: HelpImg控件为空")
        return
    end
    local fullPath = UGCGameSystem.GetUGCResourcesFullPath(imagePath)
    --[[ output log disabled ]]
    if not fullPath then
        ugcprint("【HelpDetailUI+SetHelpImage】错误: 图片路径无效")
        return
    end
    local Texture = UGCObjectUtility.LoadObject(fullPath)
    --[[ output log disabled ]]
    if not Texture then
        ugcprint("【HelpDetailUI+SetHelpImage】错误: 无法加载图片资源, fullPath=" .. tostring(fullPath))
        return
    end
    self.HelpImg:SetBrushFromTexture(Texture, true)
    --[[ output log disabled ]]
end

-- [Editor Generated Lua] function define Begin:
function HelpDetailUI:LuaInit()
	if self.bInitDoOnce then
		--[[ output log disabled ]]
		return;
	end
	self.bInitDoOnce = true;
	ugcprint("【HelpDetailUI+LuaInit】开始绑定返回按钮和工作按钮")
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	self.WorkingBtn.OnClicked:Add(self.WorkingBtn_OnClicked, self);
	self.ReturnBtn.OnMouseButtonDownEvent:Bind(self.ReturnBtn_OnMouseButtonDownEvent, self);
	-- [Editor Generated Lua] BindingEvent End;
end

function HelpDetailUI:WorkingBtn_OnClicked()
	
return nil;
end

function HelpDetailUI:ReturnBtn_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	return nil
end

-- [Editor Generated Lua] function define End;

--- 动效初始化：面板入场缓动 + 交互反馈绑定。
--- 仅做展示层反馈：BindButton 内部用事件追加（Add）而非覆盖，不影响既有点击逻辑；
--- 面板入场只改渲染属性（缩放/透明度），不触碰任何业务数据。
function HelpDetailUI:InitMotion()
	UIMotionKit.PlayPanelOpen(self, self)
	if self.WorkingBtn then
		UIMotionKit.BindButton(self, self.WorkingBtn, { ExtraKey = "workingbtn" })
	end
end

--- 销毁时释放本界面动效句柄，避免控件销毁后 Tween 回调悬挂。
function HelpDetailUI:Destruct()
	UIMotionKit.Release(self)
end

return HelpDetailUI
