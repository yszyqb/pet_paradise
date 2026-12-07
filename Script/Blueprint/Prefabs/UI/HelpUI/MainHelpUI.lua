---@class MainHelpUI_C:UUserWidget
---@field 1 UImage
---@field 2 UImage
---@field 3 UImage
---@field 4 UImage
---@field 5 UImage
---@field 6 UImage
---@field 7 UImage
---@field Image_55 UImage
---@field Image_70 UImage
---@field Image_419 UImage
---@field Image_502 UImage
---@field Image_605 UImage
---@field Image_667 UImage
---@field Image_710 UImage
---@field TextBlock_112 UTextBlock
---@field TextBlock_303 UTextBlock
--Edit Below--
local MainHelpUI = { bInitDoOnce = false } -- 游戏百科UI的Lua模块表及初始化状态
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）
local WidgetLayoutHelper = require("Script.Common.Utils.WidgetLayoutHelper") -- 主界面布局统一切换器（幂等 + 失败重试 + 延迟兜底）
local HELP_SHOP_LAYOUT_PATH = 'Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C' -- 游戏百科打开期间使用的主界面布局
local MAIN_UI_WIDGET_LAYOUT_PATH = 'Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C' -- 教程打开百科关闭后恢复的游玩布局（与全工程 OBTimer / RestoreDefault 一致）
-- [Editor Generated Lua] function define Begin:
--

---构造游戏百科UI，完成事件绑定并默认选中第1页
---@return nil
function MainHelpUI:Construct()
	self:InitMotion()
	WidgetLayoutHelper.SetLayout(HELP_SHOP_LAYOUT_PATH, "MainHelpUI:Construct")
	local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态
	ugcprint("【MainHelpUI+Construct】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(HasAuthority))
	self:LuaInit()
	ugcprint("【MainHelpUI+Construct】出口: CurrentPage=" .. tostring(self.CurrentPage))
end

---初始化百科页码、资源、数据表和所有UI绑定
---@return nil
function MainHelpUI:LuaInit()
	local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态
	ugcprint("【MainHelpUI+LuaInit】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", bInitDoOnce=" .. tostring(self.bInitDoOnce))
	if self.bInitDoOnce then
		ugcprint("【MainHelpUI+LuaInit】分支: 已完成初始化，本次不重复绑定")
		ugcprint("【MainHelpUI+LuaInit】出口: 重复初始化已跳过")
		return
	end

	self.bInitDoOnce = true
	self.MinPage = 1
	self.MaxPage = 7
	self.CurrentPage = 1
	self.HelpTablePath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Data/Table/Customized/Help.Help')
	self.UnselectedCategoryPath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/Help/HELP1.HELP1')
	self.SelectedCategoryPath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/Help/HELP2.HELP2')
	ugcprint("【MainHelpUI+LuaInit】关键数据: MinPage=" .. tostring(self.MinPage) .. ", MaxPage=" .. tostring(self.MaxPage) .. ", HelpTablePath=" .. tostring(self.HelpTablePath))

	local LoadSuccess, LoadError = pcall(function() -- 分类栏纹理加载结果及错误信息
		self.UnselectedCategoryTexture = UGCObjectUtility.LoadObject(self.UnselectedCategoryPath)
		self.SelectedCategoryTexture = UGCObjectUtility.LoadObject(self.SelectedCategoryPath)
	end)
	if not LoadSuccess then
		ugcprint("【MainHelpUI+LuaInit】错误: 分类栏纹理加载异常, error=" .. tostring(LoadError) .. ", UnselectedPath=" .. tostring(self.UnselectedCategoryPath) .. ", SelectedPath=" .. tostring(self.SelectedCategoryPath))
	else
		ugcprint("【MainHelpUI+LuaInit】关键数据: UnselectedTexture=" .. tostring(self.UnselectedCategoryTexture) .. ", SelectedTexture=" .. tostring(self.SelectedCategoryTexture))
	end

	local CategoryHandlers = { -- 第1至第7页分类栏的点击回调列表
		self.Page1_OnMouseButtonDownEvent,
		self.Page2_OnMouseButtonDownEvent,
		self.Page3_OnMouseButtonDownEvent,
		self.Page4_OnMouseButtonDownEvent,
		self.Page5_OnMouseButtonDownEvent,
		self.Page6_OnMouseButtonDownEvent,
		self.Page7_OnMouseButtonDownEvent
	}
	for PageIndex = self.MinPage, self.MaxPage do -- PageIndex为当前绑定的分类页码
		local CategoryImage = self[tostring(PageIndex)] -- 当前页码对应的分类图片控件
		local CategoryHandler = CategoryHandlers[PageIndex] -- 当前页码对应的点击回调
		if CategoryImage and CategoryHandler then
			CategoryImage.OnMouseButtonDownEvent:Bind(CategoryHandler, self)
			ugcprint("【MainHelpUI+LuaInit】关键数据: 分类栏绑定成功, PageIndex=" .. tostring(PageIndex) .. ", CategoryImage=" .. tostring(CategoryImage))
		else
			ugcprint("【MainHelpUI+LuaInit】错误: 分类栏控件或回调为空, PageIndex=" .. tostring(PageIndex) .. ", CategoryImage=" .. tostring(CategoryImage) .. ", CategoryHandler=" .. tostring(CategoryHandler))
		end
	end

	self.Image_502.OnMouseButtonDownEvent:Bind(self.Image_502_OnMouseButtonDownEvent, self)
	self.Image_419.OnMouseButtonDownEvent:Bind(self.Image_419_OnMouseButtonDownEvent, self)
	self.Image_667.OnMouseButtonDownEvent:Bind(self.Image_667_OnMouseButtonDownEvent, self)
	self.TextBlock_112:BindingProperty("Text", self.TextBlock_112_Text, self)
	self.TextBlock_303:BindingProperty("Text", self.TextBlock_303_Text, self)
	self.Image_710:BindingProperty("Brush", self.Image_710_Brush, self)
	ugcprint("【MainHelpUI+LuaInit】关键数据: 翻页、关闭、文本和图片绑定完成")

	self:SetCurrentPage(self.MinPage, "LuaInit")
	ugcprint("【MainHelpUI+LuaInit】出口: CurrentPage=" .. tostring(self.CurrentPage) .. ", CurrentHelpText=" .. tostring(self.CurrentHelpText) .. ", CurrentHelpTexture=" .. tostring(self.CurrentHelpTexture))
end

---切换当前百科页，并同步刷新分类栏和表格内容
---@param Page number|string 目标页码
---@param Source string 切页来源
---@return boolean 是否成功刷新目标页
function MainHelpUI:SetCurrentPage(Page, Source)
	local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态
	local TargetPage = tonumber(Page) -- 转换后的目标页码
	local ChangeSource = Source or "Unknown" -- 本次切页来源
	ugcprint("【MainHelpUI+SetCurrentPage】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", Page=" .. tostring(Page) .. ", Source=" .. tostring(ChangeSource) .. ", CurrentPage=" .. tostring(self.CurrentPage))
	if not TargetPage then
		ugcprint("【MainHelpUI+SetCurrentPage】错误: 目标页码无法转换为数字, Page=" .. tostring(Page) .. ", Source=" .. tostring(ChangeSource))
		ugcprint("【MainHelpUI+SetCurrentPage】出口: 切页失败")
		return false
	end

	TargetPage = math.floor(TargetPage)
	if TargetPage < self.MinPage or TargetPage > self.MaxPage then
		ugcprint("【MainHelpUI+SetCurrentPage】分支: 目标页超出范围，保持当前页, TargetPage=" .. tostring(TargetPage) .. ", ValidRange=" .. tostring(self.MinPage) .. "-" .. tostring(self.MaxPage))
		ugcprint("【MainHelpUI+SetCurrentPage】出口: CurrentPage=" .. tostring(self.CurrentPage) .. ", 切页未执行")
		return false
	end

	self.CurrentPage = TargetPage
	local CategorySuccess = self:UpdateCategoryImages() -- 分类栏图片刷新结果
	local DataSuccess = self:LoadCurrentPageData() -- 当前页表格数据刷新结果
	-- 分类栏当前页动效高亮 + 内容区淡入（只影响展示层，不改数据）
	local ActiveCategory = self[tostring(TargetPage)]
	if ActiveCategory then
	-- METRICS 是 UIMotionKit.lua 内部的 local 表，外部模块索引不到（会得到 nil，
	-- 进而抛 "attempt to index a nil value" 并中断整个切页流程）。
	-- 这里直接使用其默认悬停缩放值 1.06（对应 DEFAULT_METRICS.HoverScale）。
	UIMotionKit.PlayScale(self, ActiveCategory, 1.06, "Fast", "help-cat")
	end
	if self.Image_710 then
		UIMotionKit.PlayFade(self, self.Image_710, 0, 1, "Fast")
	end
	ugcprint("【MainHelpUI+SetCurrentPage】关键数据: CurrentPage=" .. tostring(self.CurrentPage) .. ", CategorySuccess=" .. tostring(CategorySuccess) .. ", DataSuccess=" .. tostring(DataSuccess))
	ugcprint("【MainHelpUI+SetCurrentPage】出口: CurrentPage=" .. tostring(self.CurrentPage))
	return CategorySuccess and DataSuccess
end

---刷新第1至第7页分类栏图片，当前页使用HELP2，其余页使用HELP1
---@return boolean 是否全部刷新成功
function MainHelpUI:UpdateCategoryImages()
	local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态
	local AllSuccess = true -- 所有分类栏图片是否均刷新成功
	ugcprint("【MainHelpUI+UpdateCategoryImages】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", CurrentPage=" .. tostring(self.CurrentPage))
	for PageIndex = self.MinPage, self.MaxPage do -- PageIndex为当前刷新的分类页码
		local CategoryImage = self[tostring(PageIndex)] -- 当前页码对应的分类图片控件
		local CategoryTexture = PageIndex == self.CurrentPage and self.SelectedCategoryTexture or self.UnselectedCategoryTexture -- 当前分类栏应显示的纹理
		if CategoryImage and CategoryTexture then
			local SetSuccess, SetError = pcall(function() -- 当前分类栏Brush设置结果及错误信息
				CategoryImage:SetBrushFromTexture(CategoryTexture, false)
			end)
			if SetSuccess then
				ugcprint("【MainHelpUI+UpdateCategoryImages】关键数据: 分类栏刷新成功, PageIndex=" .. tostring(PageIndex) .. ", Selected=" .. tostring(PageIndex == self.CurrentPage) .. ", Texture=" .. tostring(CategoryTexture))
			else
				AllSuccess = false
				ugcprint("【MainHelpUI+UpdateCategoryImages】错误: SetBrushFromTexture异常, PageIndex=" .. tostring(PageIndex) .. ", error=" .. tostring(SetError))
			end
		else
			AllSuccess = false
			ugcprint("【MainHelpUI+UpdateCategoryImages】错误: 分类栏控件或纹理为空, PageIndex=" .. tostring(PageIndex) .. ", CategoryImage=" .. tostring(CategoryImage) .. ", CategoryTexture=" .. tostring(CategoryTexture))
		end
	end
	ugcprint("【MainHelpUI+UpdateCategoryImages】出口: CurrentPage=" .. tostring(self.CurrentPage) .. ", AllSuccess=" .. tostring(AllSuccess))
	return AllSuccess
end

---从Help数据表读取当前页的wenben和tupian列并缓存
---@return boolean 是否读取成功
function MainHelpUI:LoadCurrentPageData()
	local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态
	local RowName = tostring(self.CurrentPage or self.MinPage) -- 当前页对应的数据表行名
	ugcprint("【MainHelpUI+LoadCurrentPageData】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", RowName=" .. tostring(RowName) .. ", HelpTablePath=" .. tostring(self.HelpTablePath))

	local ReadSuccess, RowData = pcall(function() -- 当前行读取结果及行数据
		return UGCGameSystem.GetTableDataByRowName(self.HelpTablePath, RowName)
	end)
	if not ReadSuccess then
		self.CurrentHelpText = ""
		self.CurrentHelpTexture = nil
		ugcprint("【MainHelpUI+LoadCurrentPageData】错误: 读取Help表异常, RowName=" .. tostring(RowName) .. ", error=" .. tostring(RowData))
		ugcprint("【MainHelpUI+LoadCurrentPageData】出口: RowName=" .. tostring(RowName) .. ", ReadSuccess=false")
		return false
	end
	if not RowData then
		self.CurrentHelpText = ""
		self.CurrentHelpTexture = nil
		ugcprint("【MainHelpUI+LoadCurrentPageData】错误: Help表行不存在, RowName=" .. tostring(RowName) .. ", HelpTablePath=" .. tostring(self.HelpTablePath))
		ugcprint("【MainHelpUI+LoadCurrentPageData】出口: RowName=" .. tostring(RowName) .. ", ReadSuccess=false")
		return false
	end

	local HelpText = RowData.wenben or RowData["wenben_4_E925F48B4B1EE84561F1309EEE8B57EC"] or "" -- 当前行的百科正文
	local HelpTexture = RowData.tupian or RowData["tupian_5_24630049458AD309D74D2CACF0BCFBE7"] -- 当前行的百科图片纹理
	self.CurrentHelpText = tostring(HelpText)
	self.CurrentHelpTexture = HelpTexture
	if not HelpTexture then
		ugcprint("【MainHelpUI+LoadCurrentPageData】分支: 当前行tupian为空, RowName=" .. tostring(RowName))
	end
	ugcprint("【MainHelpUI+LoadCurrentPageData】关键数据: RowName=" .. tostring(RowName) .. ", HelpText=" .. tostring(self.CurrentHelpText) .. ", HelpTexture=" .. tostring(self.CurrentHelpTexture))
	ugcprint("【MainHelpUI+LoadCurrentPageData】出口: RowName=" .. tostring(RowName) .. ", ReadSuccess=true")
	return true
end

---第1页分类栏点击事件
---@param MyGeometry FGeometry 控件几何信息
---@param MouseEvent FPointerEvent 鼠标事件信息
---@param ReturnValue FEventReply 默认事件回复
---@return nil
function MainHelpUI:Page1_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	local CatImg1 = self["1"]
	if CatImg1 then
		UIMotionKit.PlayButtonTap(self, CatImg1, "help-page1")
	end
	local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态
	ugcprint("【MainHelpUI+Page1_OnMouseButtonDownEvent】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", MyGeometry=" .. tostring(MyGeometry) .. ", MouseEvent=" .. tostring(MouseEvent) .. ", ReturnValue=" .. tostring(ReturnValue))
	self:SetCurrentPage(1, "Category1")
	ugcprint("【MainHelpUI+Page1_OnMouseButtonDownEvent】出口: CurrentPage=" .. tostring(self.CurrentPage))
	return nil
end

---第2页分类栏点击事件
---@param MyGeometry FGeometry 控件几何信息
---@param MouseEvent FPointerEvent 鼠标事件信息
---@param ReturnValue FEventReply 默认事件回复
---@return nil
function MainHelpUI:Page2_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	local CatImg2 = self["2"]
	if CatImg2 then
		UIMotionKit.PlayButtonTap(self, CatImg2, "help-page2")
	end
	local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态
	ugcprint("【MainHelpUI+Page2_OnMouseButtonDownEvent】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", MyGeometry=" .. tostring(MyGeometry) .. ", MouseEvent=" .. tostring(MouseEvent) .. ", ReturnValue=" .. tostring(ReturnValue))
	self:SetCurrentPage(2, "Category2")
	ugcprint("【MainHelpUI+Page2_OnMouseButtonDownEvent】出口: CurrentPage=" .. tostring(self.CurrentPage))
	return nil
end

---第3页分类栏点击事件
---@param MyGeometry FGeometry 控件几何信息
---@param MouseEvent FPointerEvent 鼠标事件信息
---@param ReturnValue FEventReply 默认事件回复
---@return nil
function MainHelpUI:Page3_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	local CatImg3 = self["3"]
	if CatImg3 then
		UIMotionKit.PlayButtonTap(self, CatImg3, "help-page3")
	end
	local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态
	ugcprint("【MainHelpUI+Page3_OnMouseButtonDownEvent】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", MyGeometry=" .. tostring(MyGeometry) .. ", MouseEvent=" .. tostring(MouseEvent) .. ", ReturnValue=" .. tostring(ReturnValue))
	self:SetCurrentPage(3, "Category3")
	ugcprint("【MainHelpUI+Page3_OnMouseButtonDownEvent】出口: CurrentPage=" .. tostring(self.CurrentPage))
	return nil
end

---第4页分类栏点击事件
---@param MyGeometry FGeometry 控件几何信息
---@param MouseEvent FPointerEvent 鼠标事件信息
---@param ReturnValue FEventReply 默认事件回复
---@return nil
function MainHelpUI:Page4_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	local CatImg4 = self["4"]
	if CatImg4 then
		UIMotionKit.PlayButtonTap(self, CatImg4, "help-page4")
	end
	local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态
	ugcprint("【MainHelpUI+Page4_OnMouseButtonDownEvent】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", MyGeometry=" .. tostring(MyGeometry) .. ", MouseEvent=" .. tostring(MouseEvent) .. ", ReturnValue=" .. tostring(ReturnValue))
	self:SetCurrentPage(4, "Category4")
	ugcprint("【MainHelpUI+Page4_OnMouseButtonDownEvent】出口: CurrentPage=" .. tostring(self.CurrentPage))
	return nil
end

---第5页分类栏点击事件
---@param MyGeometry FGeometry 控件几何信息
---@param MouseEvent FPointerEvent 鼠标事件信息
---@param ReturnValue FEventReply 默认事件回复
---@return nil
function MainHelpUI:Page5_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	local CatImg5 = self["5"]
	if CatImg5 then
		UIMotionKit.PlayButtonTap(self, CatImg5, "help-page5")
	end
	local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态
	ugcprint("【MainHelpUI+Page5_OnMouseButtonDownEvent】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", MyGeometry=" .. tostring(MyGeometry) .. ", MouseEvent=" .. tostring(MouseEvent) .. ", ReturnValue=" .. tostring(ReturnValue))
	self:SetCurrentPage(5, "Category5")
	ugcprint("【MainHelpUI+Page5_OnMouseButtonDownEvent】出口: CurrentPage=" .. tostring(self.CurrentPage))
	return nil
end

---第6页分类栏点击事件
---@param MyGeometry FGeometry 控件几何信息
---@param MouseEvent FPointerEvent 鼠标事件信息
---@param ReturnValue FEventReply 默认事件回复
---@return nil
function MainHelpUI:Page6_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	local CatImg6 = self["6"]
	if CatImg6 then
		UIMotionKit.PlayButtonTap(self, CatImg6, "help-page6")
	end
	local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态
	ugcprint("【MainHelpUI+Page6_OnMouseButtonDownEvent】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", MyGeometry=" .. tostring(MyGeometry) .. ", MouseEvent=" .. tostring(MouseEvent) .. ", ReturnValue=" .. tostring(ReturnValue))
	self:SetCurrentPage(6, "Category6")
	ugcprint("【MainHelpUI+Page6_OnMouseButtonDownEvent】出口: CurrentPage=" .. tostring(self.CurrentPage))
	return nil
end

---第7页分类栏点击事件
---@param MyGeometry FGeometry 控件几何信息
---@param MouseEvent FPointerEvent 鼠标事件信息
---@param ReturnValue FEventReply 默认事件回复
---@return nil
function MainHelpUI:Page7_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	local CatImg7 = self["7"]
	if CatImg7 then
		UIMotionKit.PlayButtonTap(self, CatImg7, "help-page7")
	end
	local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态
	ugcprint("【MainHelpUI+Page7_OnMouseButtonDownEvent】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", MyGeometry=" .. tostring(MyGeometry) .. ", MouseEvent=" .. tostring(MouseEvent) .. ", ReturnValue=" .. tostring(ReturnValue))
	self:SetCurrentPage(7, "Category7")
	ugcprint("【MainHelpUI+Page7_OnMouseButtonDownEvent】出口: CurrentPage=" .. tostring(self.CurrentPage))
	return nil
end

---上一页图片点击事件，当前已是第1页时保持不变
---@param MyGeometry FGeometry 控件几何信息
---@param MouseEvent FPointerEvent 鼠标事件信息
---@param ReturnValue FEventReply 默认事件回复
---@return nil
function MainHelpUI:Image_502_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	local Img_502 = self.Image_502
	if Img_502 then
		UIMotionKit.PlayButtonTap(self, Img_502, "image_502-tap")
	end
	local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态
	local PreviousPage = (self.CurrentPage or self.MinPage) - 1 -- 计算出的上一页页码
	ugcprint("【MainHelpUI+Image_502_OnMouseButtonDownEvent】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", CurrentPage=" .. tostring(self.CurrentPage) .. ", PreviousPage=" .. tostring(PreviousPage) .. ", MyGeometry=" .. tostring(MyGeometry) .. ", MouseEvent=" .. tostring(MouseEvent) .. ", ReturnValue=" .. tostring(ReturnValue))
	if PreviousPage < self.MinPage then
		ugcprint("【MainHelpUI+Image_502_OnMouseButtonDownEvent】分支: 当前已是第1页，不再向前切换")
	else
		self:SetCurrentPage(PreviousPage, "Previous")
	end
	ugcprint("【MainHelpUI+Image_502_OnMouseButtonDownEvent】出口: CurrentPage=" .. tostring(self.CurrentPage))
	return nil
end

---下一页图片点击事件，当前已是第7页时保持不变
---@param MyGeometry FGeometry 控件几何信息
---@param MouseEvent FPointerEvent 鼠标事件信息
---@param ReturnValue FEventReply 默认事件回复
---@return nil
function MainHelpUI:Image_419_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	local Img_419 = self.Image_419
	if Img_419 then
		UIMotionKit.PlayButtonTap(self, Img_419, "image_419-tap")
	end
	local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态
	local NextPage = (self.CurrentPage or self.MinPage) + 1 -- 计算出的下一页页码
	ugcprint("【MainHelpUI+Image_419_OnMouseButtonDownEvent】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", CurrentPage=" .. tostring(self.CurrentPage) .. ", NextPage=" .. tostring(NextPage) .. ", MyGeometry=" .. tostring(MyGeometry) .. ", MouseEvent=" .. tostring(MouseEvent) .. ", ReturnValue=" .. tostring(ReturnValue))
	if NextPage > self.MaxPage then
		ugcprint("【MainHelpUI+Image_419_OnMouseButtonDownEvent】分支: 当前已是第7页，不再向后切换")
	else
		self:SetCurrentPage(NextPage, "Next")
	end
	ugcprint("【MainHelpUI+Image_419_OnMouseButtonDownEvent】出口: CurrentPage=" .. tostring(self.CurrentPage))
	return nil
end

---关闭图片点击事件，从父级和视口移除当前百科UI
---@param MyGeometry FGeometry 控件几何信息
---@param MouseEvent FPointerEvent 鼠标事件信息
---@param ReturnValue FEventReply 默认事件回复
---@return nil
function MainHelpUI:Image_667_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	local Img_667 = self.Image_667
	if Img_667 then
		UIMotionKit.PlayButtonTap(self, Img_667, "image_667-tap")
	end
	self:_ReleaseLayoutOnce("MainHelpUI:Close") -- 关闭百科：按实例归属恢复布局，关闭与销毁合计只释放一次
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
end

---页数文本绑定，返回“页数：当前页码”
---@param ReturnValue FText 默认文本值
---@return string 当前页数文本
function MainHelpUI:TextBlock_112_Text(ReturnValue)
	local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态
	local PageText = "页数：" .. tostring(self.CurrentPage or self.MinPage or 1) -- 当前页数显示文本
	ugcprint("【MainHelpUI+TextBlock_112_Text】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", ReturnValue=" .. tostring(ReturnValue))
	ugcprint("【MainHelpUI+TextBlock_112_Text】关键数据: PageText=" .. tostring(PageText))
	ugcprint("【MainHelpUI+TextBlock_112_Text】出口: PageText=" .. tostring(PageText))
	return PageText
end

---百科正文文本绑定，返回Help表当前页wenben列
---@param ReturnValue FText 默认文本值
---@return string 当前页百科正文
function MainHelpUI:TextBlock_303_Text(ReturnValue)
	local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态
	local HelpText = self.CurrentHelpText or "" -- 当前页百科正文文本
	ugcprint("【MainHelpUI+TextBlock_303_Text】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", ReturnValue=" .. tostring(ReturnValue))
	if HelpText == "" then
		ugcprint("【MainHelpUI+TextBlock_303_Text】分支: 当前页wenben为空, CurrentPage=" .. tostring(self.CurrentPage))
	end
	ugcprint("【MainHelpUI+TextBlock_303_Text】关键数据: CurrentPage=" .. tostring(self.CurrentPage) .. ", HelpText=" .. tostring(HelpText))
	ugcprint("【MainHelpUI+TextBlock_303_Text】出口: CurrentPage=" .. tostring(self.CurrentPage))
	return HelpText
end

---百科图片Brush绑定，返回Help表当前页tupian列纹理
---@param ReturnValue FSlateBrush 默认画刷值
---@return table 当前页百科图片画刷
function MainHelpUI:Image_710_Brush(ReturnValue)
	local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态
	local HelpTexture = self.CurrentHelpTexture -- 当前页百科图片纹理
	ugcprint("【MainHelpUI+Image_710_Brush】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", ReturnValue=" .. tostring(ReturnValue))
	if not HelpTexture then
		ugcprint("【MainHelpUI+Image_710_Brush】分支: 当前页tupian为空, CurrentPage=" .. tostring(self.CurrentPage))
		ugcprint("【MainHelpUI+Image_710_Brush】出口: 返回空Brush")
		return {}
	end
	ugcprint("【MainHelpUI+Image_710_Brush】关键数据: CurrentPage=" .. tostring(self.CurrentPage) .. ", HelpTexture=" .. tostring(HelpTexture))
	ugcprint("【MainHelpUI+Image_710_Brush】出口: 返回当前页图片Brush")
	return { ResourceObject = HelpTexture }
end

-- [Editor Generated Lua] function define End;

--- 动效初始化：面板入场缓动 + 交互反馈绑定。
--- 仅做展示层反馈：BindButton 内部用事件追加（Add）而非覆盖，不影响既有点击逻辑；
--- 面板入场只改渲染属性（缩放/透明度），不触碰任何业务数据。
function MainHelpUI:InitMotion()
	UIMotionKit.PlayPanelOpen(self, self)
	-- 帮助条目错峰入场
	UIMotionKit.PlayListStagger(self, { self.Image_55, self.Image_70, self.Image_419, self.Image_502, self.Image_605 })
end

--- 关闭/销毁共用的一次性布局释放：按实例归属决定恢复目标，并只清指向本实例的教程引用。
--- @param reason string 调用来源，仅用于日志
--- @return nil
function MainHelpUI:_ReleaseLayoutOnce(reason)
	if self._LayoutReleased then
		ugcprint("【MainHelpUI+_ReleaseLayoutOnce】分支: 已释放，跳过, reason=" .. tostring(reason))
		return
	end
	self._LayoutReleased = true

	local owner = self._TutorialOwnerController -- 教程创建时注入的控制器
	local tutorialOwned = self.TutorialOwned == true -- 本实例是否由教程打开
	if owner then
		local newer = owner._NewPlayerTutorialHelpUI -- 控制器当前记录的教程百科实例
		if newer and newer ~= self and UGCObjectUtility.IsObjectValid(newer) then
			local inViewportOk, inViewport = pcall(function()
				return newer:IsInViewport()
			end)
			if inViewportOk and inViewport then
				ugcprint("【MainHelpUI+_ReleaseLayoutOnce】分支: 新百科仍接管布局，跳过恢复, reason=" .. tostring(reason))
				if owner._NewPlayerTutorialHelpUI == self then
					owner._NewPlayerTutorialHelpUI = nil
				end
				return
			end
		end
	end

	if tutorialOwned then
		WidgetLayoutHelper.SetLayout(MAIN_UI_WIDGET_LAYOUT_PATH, reason) -- 教程打开：恢复 MainUIClass 核定的游玩布局
	else
		WidgetLayoutHelper.RestoreDefault(reason) -- 普通百科入口：保持原有默认布局恢复
	end
	if owner and owner._NewPlayerTutorialHelpUI == self then
		owner._NewPlayerTutorialHelpUI = nil -- 只清理指向本实例的引用，不覆盖新百科
	end
end

--- 销毁时释放本界面动效句柄，避免控件销毁后 Tween 回调悬挂。
function MainHelpUI:Destruct()
	UIMotionKit.Release(self)
	-- 兜底释放布局：无论玩家是点关闭、按返回键还是被强制销毁，
	-- 都不能让主界面停留在百科打开期间的 ShanDian 布局（带攻击键的原生 HUD）。
	self:_ReleaseLayoutOnce("MainHelpUI:Destruct")
end

return MainHelpUI
--Edit Above--
