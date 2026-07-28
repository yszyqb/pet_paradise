---@class HelpDetailUI_C:UUserWidget
---@field HelpImg UImage
---@field ReturnBtn UImage
---@field WorkingBtn UButton
--Edit Below--
local HelpDetailUI = { bInitDoOnce = false } 


function HelpDetailUI:Construct()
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
    ugcprint("【HelpDetailUI+SetHelpImage】开始设置帮助图片, imagePath=" .. tostring(imagePath) .. ", self=" .. tostring(self))
    if not self.HelpImg then
        ugcprint("【HelpDetailUI+SetHelpImage】错误: HelpImg控件为空")
        return
    end
    local fullPath = UGCGameSystem.GetUGCResourcesFullPath(imagePath)
    ugcprint("【HelpDetailUI+SetHelpImage】图片路径转换结果=" .. tostring(fullPath))
    if not fullPath then
        ugcprint("【HelpDetailUI+SetHelpImage】错误: 图片路径无效")
        return
    end
    local Texture = UGCObjectUtility.LoadObject(fullPath)
    ugcprint("【HelpDetailUI+SetHelpImage】图片资源加载结果=" .. tostring(Texture))
    if not Texture then
        ugcprint("【HelpDetailUI+SetHelpImage】错误: 无法加载图片资源, fullPath=" .. tostring(fullPath))
        return
    end
    self.HelpImg:SetBrushFromTexture(Texture, true)
    ugcprint("【HelpDetailUI+SetHelpImage】帮助图片设置完成")
end

-- [Editor Generated Lua] function define Begin:
function HelpDetailUI:LuaInit()
	if self.bInitDoOnce then
		ugcprint("【HelpDetailUI+LuaInit】已初始化，跳过重复绑定")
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

return HelpDetailUI
