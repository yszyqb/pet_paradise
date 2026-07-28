---@class ChongWuChouQu_C:UUserWidget
---@field Image_0 UImage
---@field Image_71 UImage
---@field Image_241 UImage
--Edit Below--
local CF_FWDRPC = require("Script.Blueprint.CF_FWDRPC")
local ChongWuChouQu = { bInitDoOnce = false }

--- 当前展示的宠物模型名（由 ClientRPC 传入）
--- FH材质资源（帧序列动画第一帧，MaterialInstanceConstant）
--- FH2材质资源（帧序列动画第二帧/静态图）
--- FH1纹理资源（FH材质内部包裹的Texture2D，作为Material加载失败时的回退）
--- 当前Image_241使用的材质/纹理对象（MaterialInstanceConstant或Texture2D）
--- Image_71是否可见
--- Image_241是否可见
--- ChonWuFuHua是否可见
--- 点击关闭是否已启用（定时器完成后设为true）

function ChongWuChouQu:Construct()
    ugcprint("【ChongWuChouQu+Construct】=== 开始[初始化抽取UI] ===")

    -- 状态变量初始值：Image_71可见，Image_241隐藏，ChonWuFuHua隐藏
    self._showImage71 = true
    self._showImage241 = false
    self._showChonWuFuHua = false
    self.bCanClose = false

    self:LuaInit()

    -- 切换到商店主界面布局（替换和平精英默认主界面控件）
    ugcprint("【ChongWuChouQu+Construct】分支: 保留当前商城主布局，仅初始化抽奖结果UI")

    -- 预加载FH材质（帧序列动画材质，基于MaterialInstanceConstant）
    -- 参照YueKa的YK1模式加载：主方案使用MaterialInstanceConstant，加载成功则直接使用
    -- 若Material加载失败（资产未正确烹饪），回退到FH1 Texture2D直接作为Brush纹理
    -- FH1是FH材质内部的Texture2D参数（参照FH.json的TextureParameterValues确认）
    local FHPath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/ShanDian/CWFH/FH.FH')
    self.FHMaterial = UGCObjectUtility.LoadObject(FHPath)
    ugcprint("【ChongWuChouQu+Construct】FH材质加载完成, FHPath=" .. tostring(FHPath) .. ", FHMaterial=" .. tostring(self.FHMaterial))

    if self.FHMaterial then
        -- 主方案：Material加载成功，使用帧序列动画材质
        self._currentImage241Material = self.FHMaterial
        ugcprint("【ChongWuChouQu+Construct】使用FH材质（MaterialInstanceConstant）")
    else
        -- 回退方案：Material加载失败，直接加载FH1纹理（FH包裹的Texture2D）
        ugcprint("【ChongWuChouQu+Construct】FH材质加载失败，尝试回退到FH1纹理")
        local FH1Path = UGCGameSystem.GetUGCResourcesFullPath('TuPian/ShanDian/CWFH/FH1.FH1')
        self.FH1Texture = UGCObjectUtility.LoadObject(FH1Path)
        ugcprint("【ChongWuChouQu+Construct】FH1纹理加载结果: FH1Texture=" .. tostring(self.FH1Texture))
        self._currentImage241Material = self.FH1Texture  -- Texture2D直接作为Brush ResourceObject
    end

    ugcprint("【ChongWuChouQu+Construct】=== [初始化抽取UI]完毕 ===")
end

function ChongWuChouQu:LuaInit()
    if self.bInitDoOnce then
        return;
    end
    self.bInitDoOnce = true;
    -- [Editor Generated Lua] BindingProperty Begin:
    self.Image_241.OnMouseButtonDownEvent:Bind(self.Image_241_OnMouseButtonDownEvent, self);
    self.Image_71.OnMouseButtonDownEvent:Bind(self.Image_71_OnMouseButtonDownEvent, self);
    self.Image_241:BindingProperty("Brush", self.Image_241_Brush, self);
    self.Image_241:BindingProperty("Visibility", self.Image_241_Visibility, self);
    self.Image_71:BindingProperty("Visibility", self.Image_71_Visibility, self);
	if self.TextBlock_63 then
		self.TextBlock_63:BindingProperty("Text", self.TextBlock_63_Text, self);
		ugcprint("【ChongWuChouQu+LuaInit】TextBlock_63绑定成功")
	else
		ugcprint("【ChongWuChouQu+LuaInit】警告: TextBlock_63为空，跳过文本绑定")
	end
	-- [Editor Generated Lua] BindingProperty End;

    -- [Editor Generated Lua] BindingEvent Begin:
    -- [Editor Generated Lua] BindingEvent End;
end

--- 设置展示的模型名和宠物名（由ClientRPC传入）
---@param modelName string 宠物模型名称
---@param petName string 宠物展示名称
function ChongWuChouQu:SetModelName(modelName, petName)
    ugcprint("【ChongWuChouQu+SetModelName】=== 开始[设置模型名和宠物名] ===")
    ugcprint("【ChongWuChouQu+SetModelName】modelName=" .. tostring(modelName) .. ", petName=" .. tostring(petName))
    self._modelName = modelName
    self._petName = petName or ""
    ugcprint("【ChongWuChouQu+SetModelName】=== [设置模型名和宠物名]完毕 ===")
end

--- Image_71点击事件：隐藏自身、展示Image_241（FH动画）、启动0.7秒定时器
---@param MyGeometry FGeometry 几何数据
---@param MouseEvent FPointerEvent 鼠标事件
---@param ReturnValue FEventReply 事件回复
function ChongWuChouQu:Image_71_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
    ugcprint("【ChongWuChouQu+Image_71_OnMouseButtonDownEvent】=== 开始[点击抽取] ===")
    ugcprint("【ChongWuChouQu+Image_71_OnMouseButtonDownEvent】数据层: bCanClose=" .. tostring(self.bCanClose) ..
        ", FHMaterial=" .. tostring(self.FHMaterial) .. ", _modelName=" .. tostring(self._modelName))

    -- 1. 隐藏Image_71，显示Image_241
    self._showImage71 = false
    self._showImage241 = true
    -- 刷新Image_71可视性绑定
    self.Image_71:BindingProperty("Visibility", nil)
    self.Image_71:BindingProperty("Visibility", self.Image_71_Visibility, self)
    -- 刷新Image_241可视性绑定
    self.Image_241:BindingProperty("Visibility", nil)
    self.Image_241:BindingProperty("Visibility", self.Image_241_Visibility, self)
    ugcprint("【ChongWuChouQu+Image_71_OnMouseButtonDownEvent】Image_71已隐藏，Image_241已显示（通过绑定刷新）")

    -- 2. 设置Image_241为FH材质（帧序列动画）
    -- Construct中已加载了FHMaterial或回退到FH1Texture，直接使用_currentImage241Material
    self._currentImage241Material = self._currentImage241Material or self.FH1Texture
    self.Image_241:BindingProperty("Brush", nil)
    self.Image_241:BindingProperty("Brush", self.Image_241_Brush, self)
    if self._currentImage241Material then
        ugcprint("【ChongWuChouQu+Image_71_OnMouseButtonDownEvent】Image_241已切换为材质, material=" .. tostring(self._currentImage241Material))
    else
        ugcprint("【ChongWuChouQu+Image_71_OnMouseButtonDownEvent】错误: FHMaterial/FH1Texture均加载失败，无法设置材质")
    end

    -- 3. 启动0.7秒一次性定时器
    local TimerDelegate = ObjectExtend.CreateDelegate(self, function()
        self:OnTimerComplete()
    end)
    KismetSystemLibrary.K2_SetTimerDelegateForLua(TimerDelegate, self, 0.8, false)
    ugcprint("【ChongWuChouQu+Image_71_OnMouseButtonDownEvent】1.0秒一次性定时器已启动")

    ugcprint("【ChongWuChouQu+Image_71_OnMouseButtonDownEvent】=== [点击抽取]完毕 ===")
    return nil;
end

--- 定时器回调：关闭自身并清理缓存，独立打开ChonWuFuHua（3D预览UI）
--- 先打开ChonWuFuHua（盖在GUI上方），再FH2切换（短暂一闪），最后销毁自身
function ChongWuChouQu:OnTimerComplete()
    ugcprint("【ChongWuChouQu+OnTimerComplete】=== 开始[定时器回调] ===")
    ugcprint("【ChongWuChouQu+OnTimerComplete】数据层: _modelName=" .. tostring(self._modelName))

    -- 1. 保存_modelName和_petName到局部变量（self即将被销毁）
    local modelName = self._modelName
    local petName = self._petName

    -- 2. 清除UIUtils缓存（否则第二次购买时LoadUI返回已销毁的旧widget）
    local UIUtils = require("Script.Common.UI.UIUtils")
    UIUtils.LoadedUIWidgets["ChongWuChouQu"] = nil
    ugcprint("【ChongWuChouQu+OnTimerComplete】已清除UIUtils缓存")

    -- 3. 在销毁自身前，先独立打开ChonWuFuHua（z-order=1000，盖在当前GUI上方）
    -- 必须先开新UI再销毁，因为DestroyWidget(self)后代码不执行（坑15）
    local PlayerController = UGCGameSystem.GetLocalPlayerController()
    if PlayerController and modelName then
        local chonWuFuHuaUI = UIUtils:LoadUI(PlayerController, "ChonWuFuHua", "ChonWuFuHua", 1000)
        if chonWuFuHuaUI then
            -- SetModelName会加载RT并调用客户端本地ClientCreatePreviewModel
            chonWuFuHuaUI:SetModelName(modelName)
            -- 传递宠物展示名到3D预览UI
            chonWuFuHuaUI:SetPetName(petName)
            ugcprint("【ChongWuChouQu+OnTimerComplete】ChonWuFuHua已打开，modelName=" .. tostring(modelName) .. ", petName=" .. tostring(petName))
        else
            ugcprint("【ChongWuChouQu+OnTimerComplete】错误: ChonWuFuHua打开失败")
        end
    else
        ugcprint("【ChongWuChouQu+OnTimerComplete】错误: 无法获取PlayerController或modelName为空")
    end

    -- 4. 切换Image_241为FH2材质（ChonWuFuHua已盖在上面，FH2一闪而过不会造成白屏）
    -- 主方案：MaterialInstanceConstant加载，回退：使用FH1纹理作为静态图
    local FH2Path = UGCGameSystem.GetUGCResourcesFullPath('TuPian/ShanDian/CWFH/FH2.FH2')
    local FH2Material = UGCObjectUtility.LoadObject(FH2Path)
    if FH2Material then
        self._currentImage241Material = FH2Material
        self.Image_241:BindingProperty("Brush", nil)
        self.Image_241:BindingProperty("Brush", self.Image_241_Brush, self)
        ugcprint("【ChongWuChouQu+OnTimerComplete】Image_241已切换为FH2材质")
    else
        ugcprint("【ChongWuChouQu+OnTimerComplete】FH2材质加载失败，使用FH1纹理作为回退")
        if self.FH1Texture then
            self._currentImage241Material = self.FH1Texture
            self.Image_241:BindingProperty("Brush", nil)
            self.Image_241:BindingProperty("Brush", self.Image_241_Brush, self)
            ugcprint("【ChongWuChouQu+OnTimerComplete】Image_241已回退为FH1纹理")
        else
            ugcprint("【ChongWuChouQu+OnTimerComplete】错误: 无法加载FH2材质，且无FH1纹理回退(" .. tostring(FH2Path) .. ")")
        end
    end



    -- 6. 关闭自身UI
    ugcprint("【ChongWuChouQu+OnTimerComplete】关闭自身UI")
    UGCWidgetManagerSystem.HideWidget(self)
    UGCWidgetManagerSystem.DestroyWidget(self)
    ugcprint("【ChongWuChouQu+OnTimerComplete】自身UI已销毁")

    ugcprint("【ChongWuChouQu+OnTimerComplete】=== [定时器回调]完毕 ===")
end

--- Image_241点击事件：仅在定时器完成后关闭自身UI
---@param MyGeometry FGeometry 几何数据
---@param MouseEvent FPointerEvent 鼠标事件
---@param ReturnValue FEventReply 事件回复
function ChongWuChouQu:Image_241_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
    ugcprint("【ChongWuChouQu+Image_241_OnMouseButtonDownEvent】=== 开始[Image_241点击] ===")
    ugcprint("【ChongWuChouQu+Image_241_OnMouseButtonDownEvent】数据层: bCanClose=" .. tostring(self.bCanClose))

    if not self.bCanClose then
        ugcprint("【ChongWuChouQu+Image_241_OnMouseButtonDownEvent】点击关闭未启用（0.7秒定时器未完成），忽略点击")
        ugcprint("【ChongWuChouQu+Image_241_OnMouseButtonDownEvent】=== [Image_241点击]完毕(忽略) ===")
        return nil;
    end

    ugcprint("【ChongWuChouQu+Image_241_OnMouseButtonDownEvent】点击关闭已启用，关闭抽取UI")
    -- 清除UIUtils缓存（防止下次购买时LoadUI返回已销毁的旧widget）
    local UIUtils = require("Script.Common.UI.UIUtils")
    UIUtils.LoadedUIWidgets["ChongWuChouQu"] = nil
    ugcprint("【ChongWuChouQu+Image_241_OnMouseButtonDownEvent】已清除UIUtils缓存")
    -- 先销毁当前客户端本地3D展示模型
    local PlayerController = UGCGameSystem.GetLocalPlayerController()
    if PlayerController then
        CF_FWDRPC.ClientDestroyPreviewModel(PlayerController)
        ugcprint("【ChongWuChouQu+Image_241_OnMouseButtonDownEvent】已调用ClientDestroyPreviewModel")
    end

    ugcprint("【ChongWuChouQu+Image_241_OnMouseButtonDownEvent】已恢复默认主界面控件布局")
    UGCWidgetManagerSystem.HideWidget(self)
    UGCWidgetManagerSystem.DestroyWidget(self)
    ugcprint("【ChongWuChouQu+Image_241_OnMouseButtonDownEvent】抽取UI已关闭")

    ugcprint("【ChongWuChouQu+Image_241_OnMouseButtonDownEvent】=== [Image_241点击]完毕(已关闭) ===")
    
    return nil;
end

--- Image_241画笔绑定：通过 _currentImage241Material 切换材质/纹理
---@param ReturnValue table 默认返回值
---@return table FSlateBrush
function ChongWuChouQu:Image_241_Brush(ReturnValue)
    return { ResourceObject = self._currentImage241Material };
end

--- ChonWuFuHua可视性绑定：通过 _showChonWuFuHua 控制，默认隐藏
---@param ReturnValue table 默认返回值
---@return number ESlateVisibility
function ChongWuChouQu:ChonWuFuHua_Visibility(ReturnValue)
    if self._showChonWuFuHua then
        return 0; -- ESlateVisibility.Visible
    end
    return 2; -- ESlateVisibility.Hidden
end

--- Image_241可视性绑定：通过 _showImage241 控制，默认隐藏
---@param ReturnValue table 默认返回值
---@return number ESlateVisibility
function ChongWuChouQu:Image_241_Visibility(ReturnValue)
    if self._showImage241 then
        return 0; -- ESlateVisibility.Visible
    end
    return 2; -- ESlateVisibility.Hidden
end

--- Image_71可视性绑定：通过 _showImage71 控制，默认显示
---@param ReturnValue table 默认返回值
---@return number ESlateVisibility
function ChongWuChouQu:Image_71_Visibility(ReturnValue)
    if self._showImage71 then
        return 0; -- ESlateVisibility.Visible
    end
    return 2; -- ESlateVisibility.Hidden
end

function ChongWuChouQu:TextBlock_63_Text(ReturnValue)
	return "";
end

-- [Editor Generated Lua] function define End;

-- [Editor Generated Lua] function define Begin:


return ChongWuChouQu
