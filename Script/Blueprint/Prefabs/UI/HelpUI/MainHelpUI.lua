---@class MainHelpUI_C:UUserWidget
---@field Btn1 UButton
---@field Btn2 UButton
---@field Btn3 UButton
---@field CloseBtn UImage
---@field Image_198 UImage
--Edit Below--
local MainHelpUI = { bInitDoOnce = false } 
local HelpDetailUIPath ='Asset/Blueprint/Prefabs/UI/HelpUI/HelpDetailUI.HelpDetailUI_C'

--- 帮助详情图片映射表（按钮索引 -> 图片资源路径）
--- 后续新增图片只需在此列表追加条目
local HelpImageMap = {
    [1] = "TuPian/HelpImg/2petWork.2petWork",
    [2] = "TuPian/HelpImg/3_PetProfit.3_PetProfit",
    [3] = "TuPian/HelpImg/4_Area.4_Area",
}

--- 创建并显示帮助详情界面，同时设置对应的帮助图片
--- @param imageIndex number 图片映射表中的索引
local function ShowHelpDetail(OwnerWidget, imageIndex)
    ugcprint("【MainHelpUI+ShowHelpDetail】开始加载帮助详情, imageIndex=" .. tostring(imageIndex) .. ", owner=" .. tostring(OwnerWidget))
    local imagePath = HelpImageMap[imageIndex]
    if not imagePath then
        ugcprint("【MainHelpUI+ShowHelpDetail】错误: 未找到图片映射, imageIndex=" .. tostring(imageIndex))
        return nil
    end
    ugcprint("【MainHelpUI+ShowHelpDetail】图片映射路径=" .. tostring(imagePath))

    local pathOk, Path = pcall(function()
        return UGCGameSystem.GetUGCResourcesFullPath(HelpDetailUIPath)
    end)
    ugcprint("【MainHelpUI+ShowHelpDetail】详情UI路径转换, ok=" .. tostring(pathOk) .. ", path=" .. tostring(Path))
    if not pathOk or not Path then
        ugcprint("【MainHelpUI+ShowHelpDetail】错误: HelpDetailUI路径无效")
        return nil
    end

    local pcOk, PlayerController = pcall(function()
        return STExtraGameplayStatics.GetFirstPlayerController(OwnerWidget)
    end)
    ugcprint("【MainHelpUI+ShowHelpDetail】获取玩家控制器, ok=" .. tostring(pcOk) .. ", controller=" .. tostring(PlayerController))
    if not pcOk or not PlayerController then
        ugcprint("【MainHelpUI+ShowHelpDetail】错误: 无法获取玩家控制器")
        return nil
    end

    local classOk, Class = pcall(function()
        return UE.LoadClass(Path)
    end)
    ugcprint("【MainHelpUI+ShowHelpDetail】加载详情UI类, ok=" .. tostring(classOk) .. ", class=" .. tostring(Class))
    if not classOk or not Class then
        ugcprint("【MainHelpUI+ShowHelpDetail】错误: 无法加载HelpDetailUI类, path=" .. tostring(Path))
        return nil
    end

    ugcprint("【MainHelpUI+ShowHelpDetail】准备创建详情UI实例, controller=" .. tostring(PlayerController) .. ", class=" .. tostring(Class))
    local createOk, DetailUI = pcall(function()
        return UserWidget.NewWidgetObjectBP(PlayerController, Class)
    end)
    ugcprint("【MainHelpUI+ShowHelpDetail】创建详情UI实例, ok=" .. tostring(createOk) .. ", ui=" .. tostring(DetailUI))
    if not createOk or not DetailUI then
        ugcprint("【MainHelpUI+ShowHelpDetail】错误: 无法创建HelpDetailUI实例")
        return nil
    end
    -- 先添加视口，再设置帮助图片
    local viewportOk, viewportError = pcall(function()
        DetailUI:AddToViewport(1500)
    end)
    ugcprint("【MainHelpUI+ShowHelpDetail】详情UI添加到视口, ok=" .. tostring(viewportOk) .. ", error=" .. tostring(viewportError))
    if not viewportOk then
        ugcprint("【MainHelpUI+ShowHelpDetail】错误: 详情UI添加到视口失败")
        return nil
    end

    local setImageOk, setImageError = pcall(function()
        if not DetailUI.SetHelpImage then
            error("HelpDetailUI缺少SetHelpImage方法")
        end
        DetailUI:SetHelpImage(imagePath)
    end)
    ugcprint("【MainHelpUI+ShowHelpDetail】设置帮助图片, ok=" .. tostring(setImageOk) .. ", error=" .. tostring(setImageError))
    return nil
end


function MainHelpUI:Construct()
	ugcprint("【MainHelpUI+Construct】开始构造帮助主界面, self=" .. tostring(self))
	self:LuaInit();
	ugcprint("【MainHelpUI+Construct】帮助主界面初始化完成")
end


-- function MainHelpUI:Tick(MyGeometry, InDeltaTime)

-- end

function MainHelpUI:Destruct()
	self.bInitDoOnce = false
end

-- [Editor Generated Lua] function define Begin:
function MainHelpUI:LuaInit()
	if self.bInitDoOnce then
		ugcprint("【MainHelpUI+LuaInit】已初始化，跳过重复绑定")
		return;
	end
	self.bInitDoOnce = true;
	ugcprint("【MainHelpUI+LuaInit】开始绑定三个帮助按钮和关闭按钮")
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	local bind1Ok, bind1Error = pcall(function()
		if not self.Btn1 or not self.Btn1.OnClicked then error("Btn1或OnClicked为空") end
		self.Btn1.OnClicked:Add(self.Btn1_OnClicked, self)
	end)
	ugcprint("【MainHelpUI+LuaInit】Btn1绑定, ok=" .. tostring(bind1Ok) .. ", error=" .. tostring(bind1Error))
	local bind2Ok, bind2Error = pcall(function()
		if not self.Btn2 or not self.Btn2.OnClicked then error("Btn2或OnClicked为空") end
		self.Btn2.OnClicked:Add(self.Btn2_OnClicked, self)
	end)
	ugcprint("【MainHelpUI+LuaInit】Btn2绑定, ok=" .. tostring(bind2Ok) .. ", error=" .. tostring(bind2Error))
	local bind3Ok, bind3Error = pcall(function()
		if not self.Btn3 or not self.Btn3.OnClicked then error("Btn3或OnClicked为空") end
		self.Btn3.OnClicked:Add(self.Btn3_OnClicked, self)
	end)
	ugcprint("【MainHelpUI+LuaInit】Btn3绑定, ok=" .. tostring(bind3Ok) .. ", error=" .. tostring(bind3Error))
	local closeOk, closeError = pcall(function()
		if not self.CloseBtn or not self.CloseBtn.OnMouseButtonDownEvent then error("CloseBtn或OnMouseButtonDownEvent为空") end
		self.CloseBtn.OnMouseButtonDownEvent:Bind(self.CloseBtn_OnMouseButtonDownEvent, self)
	end)
	ugcprint("【MainHelpUI+LuaInit】CloseBtn绑定, ok=" .. tostring(closeOk) .. ", error=" .. tostring(closeError))
	-- [Editor Generated Lua] BindingEvent End;
end

function MainHelpUI:Btn1_OnClicked()
	ugcprint("【MainHelpUI+Btn1_OnClicked】点击帮助按钮1")
	ShowHelpDetail(self, 1)
return nil;
end

function MainHelpUI:Btn2_OnClicked()
	ugcprint("【MainHelpUI+Btn2_OnClicked】点击帮助按钮2")
	ShowHelpDetail(self, 2)
return nil;
end

function MainHelpUI:Btn3_OnClicked()
	ugcprint("【MainHelpUI+Btn3_OnClicked】点击帮助按钮3")
	ShowHelpDetail(self, 3)
return nil;
end

function MainHelpUI:CloseBtn_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	return nil
end

-- [Editor Generated Lua] function define End;

return MainHelpUI
