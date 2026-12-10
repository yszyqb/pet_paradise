---@class text1_C:UUserWidget
---@field Behavior UTextBlock
---@field Button_1 UButton
---@field Button_2 UButton
---@field Button_3 UButton
---@field Button_4 UButton
---@field Button_5 UButton
---@field Button_6 UButton
---@field Button_7 UButton
---@field Button_8 UButton
---@field Button_9 UButton
---@field Button_10 UButton
---@field Button_11 UButton
---@field Button_12 UButton
---@field Button_13 UButton
---@field Button_14 UButton
---@field Button_15 UButton
---@field Button_16 UButton
---@field Button_17 UButton
---@field Button_18 UButton
---@field Button_19 UButton
---@field Button_20 UButton
---@field Button_21 UButton
---@field Button_22 UButton
---@field Button_23 UButton
---@field Button_24 UButton
---@field Button_25 UButton
---@field Button_26 UButton
---@field Button_27 UButton
---@field Button_80 UButton
---@field Button_100 UButton
---@field Clean UTextBlock
---@field CleanTi UProgressBar
---@field Close UButton
---@field Exc UTextBlock
---@field ExcTiao UProgressBar
---@field ExpRateBlock UTextBlock
---@field GoldRateBlock UTextBlock
---@field HP UTextBlock
---@field HPTi UProgressBar
---@field Hunger UTextBlock
---@field HungerTi UProgressBar
---@field Image_0 UImage
---@field Image_81 UImage
---@field Image_149 UImage
---@field Image_172 UImage
---@field Image_873 UImage
---@field Image_946 UImage
---@field Image_947 UImage
---@field Image_948 UImage
---@field Image_949 UImage
---@field Image_950 UImage
---@field Image_951 UImage
---@field Image_952 UImage
---@field Image_953 UImage
---@field Image_954 UImage
---@field Image_955 UImage
---@field Image_956 UImage
---@field Image_957 UImage
---@field Image_958 UImage
---@field Image_959 UImage
---@field Image_960 UImage
---@field Image_961 UImage
---@field Image_962 UImage
---@field Image_963 UImage
---@field Image_964 UImage
---@field Image_965 UImage
---@field Image_966 UImage
---@field Image_967 UImage
---@field Image_968 UImage
---@field Image_969 UImage
---@field Image_970 UImage
---@field Image_971 UImage
---@field Image_972 UImage
---@field Image_1018 UImage
---@field Leve UTextBlock
---@field Mood UTextBlock
---@field MoodTi UProgressBar
---@field Name UTextBlock
---@field PerfectText UTextBlock
---@field Size UTextBlock
---@field TextBlock_91 UTextBlock
---@field UI3D UI3D_C
--Edit Below--
local CF_FWDRPC = require("Script.Blueprint.CF_FWDRPC")
local text1 = { bInitDoOnce = false }
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具
local UIUtils = require("Script.Common.UI.UIUtils")
local UGCEventSystem = require("Script.Common.Utils.UGCEventSystem")
local PetHeadDisplay = require("Script.Common.Utils.PetHeadDisplay") -- 头像尺寸统一推导入口（G12）
local CurrencyFormatter = require("Script.Common.Utils.CurrencyFormatter") -- 金币/数字缩写（G12）
local PetScrollButtonCount = 27 -- 宠物滚动列表中的按钮总数，对应 Button_1~Button_27
local PreciseTapTouchMethod = 1 -- EButtonTouchMethod::PreciseTap，拖动时将触摸手势交给滚动列表
local PlayerControllers = nil -- 当前客户端控制器，必须在属性绑定前初始化
-- 仓库数字展示模式（G12）：头像尺寸已改为「由容器高度推导」，本文件不再写死像素。
-- 数字展示两档：Full = 完整数字（服务端原值，不丢精度）；Abbrev = 走 CurrencyFormatter 的万/亿缩写。
local NUMBER_MODE_FULL = "Full"
local NUMBER_MODE_ABBREV = "Abbrev"
local NUMBER_ABBREV_THRESHOLD = 10000 -- 达到该值才缩写，小数值保持原有格式（含两位小数）
local CurrentNumberDisplayMode = NUMBER_MODE_FULL -- 当前展示模式；切换后下一次属性绑定求值即生效

local ActiveInstance = nil -- 当前生效的仓库UI实例，用于单实例守卫的快速判断
local WAREHOUSE_UI_CLASS_PATH = 'Asset/UI/text1.text1_C' -- 仓库UI蓝图类路径，用于枚举全部存活实例

--- 回收除 self 以外的所有仓库UI实例。
--- iPad 上出现过两个 text1 同时存活：宠物列表变成两列（左侧一列被屏幕裁掉）、
--- 标题面板 LEVEL 与右上关闭按钮各出现两份，玩家看到的就是"页面重叠"。
--- 仓库UI的创建入口不止一处，各自只清理自己认识的实例，任何一处漏掉就会叠窗口；
--- 因此在 Construct 统一兜底：最新的实例胜出，其余全部回收，保证屏幕上只有一份。
--- @param self userdata 当前正在构造的仓库UI实例
local function RetireOtherWarehouseInstances(self)
    local ReclaimedCount = 0 -- 本次回收掉的其它仓库UI实例数量
    -- 快路径：模块内登记的实例仍然有效时直接回收
    if ActiveInstance and ActiveInstance ~= self then
        local Valid = false
        pcall(function()
            Valid = UGCObjectUtility.IsObjectValid(ActiveInstance)
        end)
        if Valid then
            pcall(function() UGCWidgetManagerSystem.HideWidget(ActiveInstance) end)
            pcall(function() UGCWidgetManagerSystem.RemoveFromSlot(ActiveInstance) end)
            pcall(function() ActiveInstance:RemoveFromViewport() end)
            pcall(function() UGCWidgetManagerSystem.DestroyWidget(ActiveInstance) end)
            ReclaimedCount = ReclaimedCount + 1
        end
    end
    -- 慢路径：按类名枚举存活实例，覆盖未经本模块登记、由其它入口创建的残留窗口
    local ScanOk = pcall(function()
        local WidgetClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath(WAREHOUSE_UI_CLASS_PATH))
        if not WidgetClass then
            return
        end
        local AllWidgets = UGCWidgetUtility.GetAllWidgetsOfClass(WidgetClass, false)
        if type(AllWidgets) ~= "table" then
            return
        end
        for _, Widget in ipairs(AllWidgets) do
            if Widget and Widget ~= self and UIUtils:IsWidgetValid(Widget) then
                pcall(function() UGCWidgetManagerSystem.HideWidget(Widget) end)
                pcall(function() UGCWidgetManagerSystem.RemoveFromSlot(Widget) end)
                pcall(function() Widget:RemoveFromViewport() end)
                pcall(function() UGCWidgetManagerSystem.DestroyWidget(Widget) end)
                ReclaimedCount = ReclaimedCount + 1
            end
        end
    end)
    ActiveInstance = self
    -- 缓存里若还指着别的实例，统一改指当前实例，避免下次点击复用已销毁的旧窗口
    if UIUtils.LoadedUIWidgets then
        UIUtils.LoadedUIWidgets["text1"] = self
    end
    if ReclaimedCount > 0 or not ScanOk then
        ugcprint("【text1+Construct】分支: 回收重复仓库UI实例, Reclaimed=" .. tostring(ReclaimedCount) .. ", ScanOk=" .. tostring(ScanOk))
    end
end

--- 从容器高度统一推导头像尺寸（G12）：不再写死像素，也不再让贴图尺寸决定控件尺寸。
--- 容器 = 该格子对应的按钮；Construct 期布局未就绪时由 PetHeadDisplay 内部安排一次 0.05s 延迟重试（非 Tick）。
--- @param owner userdata UI 实例（作为重试定时器宿主）
--- @param iconWidget userdata 头像 Image 控件（Image_946..Image_972）
--- @param containerWidget userdata 格子容器（Button_1..Button_27）
local function ApplyPetHeadIconSize(owner, iconWidget, containerWidget)
    if not iconWidget then
        return
    end
    PetHeadDisplay.ScheduleApplyHeadIconSize(owner, iconWidget, containerWidget, { HeightRatio = 1.0 })
end

local function GetPlayerControllerAndPetState()
    if not PlayerControllers then
        PlayerControllers = UGCGameSystem.GetLocalPlayerController()
    end
    return PlayerControllers, PlayerControllers and PlayerControllers.PetStateUI or nil
end

--- 客户端直接刷新宠物3D预览。
--- 背景：KHDRPC.OnItemSelected 是服务端 RPC，DS 上控制器的 PetStateUI 为空会提前返回，
--- 因此不能只依赖服务端回调；仓库页打开与点击切宠时都在客户端本地刷新一次，保证默认展示第一只宠物。
---@param self userdata 仓库UI实例
---@param ui3dName string 宠物3D模型名
local function RefreshPreview(self, ui3dName)
    if not self or not self.UI3D or not self.UI3D.SetModelName then
        return
    end
    if not ui3dName or ui3dName == "" then
        return
    end
    local ok, err = pcall(function()
        local pc = UGCGameSystem.GetLocalPlayerController()
        if pc then
            CF_FWDRPC.ClientDestroyPreviewModel(pc)
        end
        self.UI3D:SetModelName(ui3dName)
    end)
    if not ok then
        ugcprint("[text1+RefreshPreview] 警告: 3D预览刷新失败, Error=" .. tostring(err))
    end
end

function text1:Construct()
    -- 单实例守卫：先回收其它存活的仓库UI实例，再继续构造，避免两份窗口叠在一起（iPad 上表现为页面重叠）
    pcall(function()
        RetireOtherWarehouseInstances(self)
    end)
    -- 注册到UIUtils缓存，使ClientUpdateUI3D RPC能通过UIUtils找到此UI
    PlayerControllers = UGCGameSystem.GetLocalPlayerController()
    self:LuaInit();
    local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态，用于确认触摸配置运行端
    local ConfiguredButtonCount = 0 -- 成功设置为PreciseTap的宠物按钮数量
    local FailedButtonCount = 0 -- 设置PreciseTap失败或控件缺失的宠物按钮数量
    --[[ output log disabled ]]
    for ButtonIndex = 1, PetScrollButtonCount do
        local ScrollButton = self["Button_" .. tostring(ButtonIndex)] -- 当前需要配置触摸模式的宠物按钮
        if ScrollButton and ScrollButton.SetTouchMethod then
            local bSetOk, SetError = pcall(function() -- 保护单个按钮的触摸模式设置，避免一个控件异常中断整个UI构造
                ScrollButton:SetTouchMethod(PreciseTapTouchMethod)
            end)
            if bSetOk then
                ConfiguredButtonCount = ConfiguredButtonCount + 1
            else
                FailedButtonCount = FailedButtonCount + 1
                ugcprint("【text1+Construct】错误: 设置PreciseTap失败, ButtonIndex=" .. tostring(ButtonIndex) .. ", ScrollButton=" .. tostring(ScrollButton) .. ", Error=" .. tostring(SetError))
            end
        else
            FailedButtonCount = FailedButtonCount + 1
            ugcprint("【text1+Construct】错误: 宠物按钮或SetTouchMethod无效, ButtonIndex=" .. tostring(ButtonIndex) .. ", ScrollButton=" .. tostring(ScrollButton))
        end
    end
    ugcprint("【text1+Construct】分支: 滚动列表触摸模式配置完成, ConfiguredButtonCount=" .. tostring(ConfiguredButtonCount) .. ", FailedButtonCount=" .. tostring(FailedButtonCount) .. ", Result=" .. tostring(FailedButtonCount == 0))
    -- 绑定UI3D旋转按钮事件（UI3D作为子Widget时Construct可能不触发，需显式绑定）
    if self.UI3D and self.UI3D.BindRotationButtons then
        pcall(function()
            self.UI3D:BindRotationButtons()
        end)
    end
    if self.Close and self.Close.OnClicked then
        local closeBound, closeError = pcall(function()
            self.Close.OnClicked:Add(self.Close_OnClicked, self)
        end)
        if not closeBound then
            ugcprint("[text1+Construct] 错误: 关闭按钮事件绑定失败, Error=" .. tostring(closeError))
        end
    else
        ugcprint("[text1+Construct] 警告: Close控件或OnClicked事件不存在")
    end
    -- 数字展示切换开关（G12）：蓝图里加一个名为 NumberSwitchBtn 的按钮即可启用；
    -- 控件不存在时静默跳过，不影响仓库其它逻辑（切换也可由外部直接调 text1:ToggleNumberDisplayMode）
    if self.NumberSwitchBtn and self.NumberSwitchBtn.OnClicked then
        local switchBound, switchError = pcall(function()
            self.NumberSwitchBtn.OnClicked:Add(self.ToggleNumberDisplayMode, self)
        end)
        if not switchBound then
            ugcprint("[text1+Construct] 错误: 数字展示切换按钮绑定失败, Error=" .. tostring(switchError))
        end
    end
    if self.Name then
        self.Name:BindingProperty("Text", self.Name_Text, self);
    end
    UIUtils.LoadedUIWidgets["text1"] = self
    -- 预填充PetStateUI数据，确保BindingProperty首次求值时有正确数据
    if PlayerControllers and PlayerControllers.PetStateUI and PlayerControllers.WarehouseData and PlayerControllers.WarehouseData[1] then
        local firstData = PlayerControllers.WarehouseData[1]
        --[[ output log disabled ]]
        PlayerControllers.PetStateUI.TexturePath = firstData.TexturePath or ""
        PlayerControllers.PetStateUI.Name = firstData.Name or ""
        PlayerControllers.PetStateUI.PetActor = firstData.PetActor
    else
        ugcprint("[text1+Construct] 警告: WarehouseData为空或没有数据，索引=1")
    end
    -- 页面打开默认展示第一只宠物：客户端直接刷新3D预览，不依赖服务端 RPC（DS 上 PetStateUI 为空会提前返回）
    if PlayerControllers and PlayerControllers.WarehouseData and PlayerControllers.WarehouseData[1] then
        RefreshPreview(self, PlayerControllers.WarehouseData[1].UI3D)
    end
    if PlayerControllers then
        UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "OnItemSelected", 1)
    end
    if self.NameBtn then
        self.NameBtn:SetVisibility(ESlateVisibility.Visible)
    end
    UGCEventSystem:AddListener("CanChangeNameUpdated", self.OnCanChangeNameUpdated, self)
    local WarehouseData = PlayerControllers and PlayerControllers.WarehouseData or {}
    for i = 1, #WarehouseData do
        --[[ output log disabled ]]
        --[[ output log disabled ]]




        local itemagenuber = i + 945
        local button = self["Button_" .. i]
        local itemage = self["Image_" .. itemagenuber]
        -- 获取纹理路径
        --[[ output log disabled ]]
        if not WarehouseData[i] then
            ugcprint("[text1] 错误: WarehouseData或WarehouseData[" .. tostring(i) .. "]不存在")
            return
        end
        local Texture = WarehouseData[i].TexturePath
        -- 如果是字符串路径，则加载为UObject；如果是UObject则直接使用；nil则跳过
        if type(Texture) == "string" then
            local FullPath = UGCGameSystem.GetUGCResourcesFullPath(Texture)
            if FullPath then
                Texture = UGCObjectUtility.LoadObject(FullPath)
            end
            if not Texture then
                ugcprint("[text1] 警告: 无法加载纹理，索引=" .. tostring(i) .. ", path=" .. tostring(Texture))
            end
        elseif type(Texture) ~= "userdata" then
            Texture = nil  -- 无效类型，置nil跳过
        end
        -- 设置纹理到UI组件（Texture为nil时跳过）
        if itemage and Texture then
            itemage:SetBrushFromTexture(Texture, false)
            -- 尺寸：不再写死像素，统一由「容器（格子按钮）高度」推导（G12）
            ApplyPetHeadIconSize(self, itemage, button)
        elseif not itemage then
            ugcprint("[text1] 错误: itemage为nil")
        end
        -- 绑定点击事件
        if button and button.OnClicked then
            button.OnClicked:Add(function()
                -- 点击埋点：用于区分"点击没到控件"与"点击到了但业务没走"
                ugcprint("[text1+PetButton] 收到点击, 索引=" .. tostring(i) .. ", PetName=" .. tostring(WarehouseData[i] and WarehouseData[i].Name))
                self:OnItemSelected(i)
            end)
        end
    end
    local i = #WarehouseData + 1
    for i = i, 28 do
        local itemagenuber = i + 945
        local itemage = self["Image_" .. itemagenuber]
        local button = self["Button_" .. i] -- 该空槽位对应的格子容器，头像尺寸按它推导
        -- 获取纹理路径
        local TexturePath = UGCGameSystem.GetUGCResourcesFullPath('Asset/PhotoUI/WareHouse2/WH2.WH2')
        if not TexturePath then
            ugcprint("[text1] 警告: 纹理路径不存在，索引=" .. tostring(itemagenuber))
            return
        end
        local Texture = UGCObjectUtility.LoadObject(TexturePath)
        if not Texture then
            ugcprint("[text1] 错误: 无法加载纹理: " .. tostring(TexturePath))
            return
        end
        -- 设置纹理到UI组件s
        if itemage then
            itemage:SetBrushFromTexture(Texture, false)
            -- 同上：尺寸统一由容器推导，不再写死像素
            ApplyPetHeadIconSize(self, itemage, button)
        else
            ugcprint("[text1] 错误: itemage为nil")
        end
    end
    -- 设置显示层级为0（底层），确保UseItemForPet(层级1)在上面
    pcall(function()
        UGCWidgetManagerSystem.AddToSlot(self, "UI.UISlot.MainUISlot_Low", 0)
        --[[ output log disabled ]]
    end)
end
function text1:OnItemSelected(Index)
    --[[ output log disabled ]]
    local Controller, PetState = GetPlayerControllerAndPetState()
    if not Controller or not PetState then
        ugcprint("[text1+OnItemSelected] 错误: PlayerControllers为nil")
        return
    end
    -- 1. 先从本地WarehouseData同步PetStateUI，保证界面立即刷新
    if Controller.WarehouseData and Controller.WarehouseData[Index] then
        local selectedData = Controller.WarehouseData[Index]
        --[[ output log disabled ]]
        PetState.TexturePath = selectedData.TexturePath or ""
        PetState.Name = selectedData.Name or ""
        PetState.PetActor = selectedData.PetActor
        -- 点击切宠时客户端直接刷新3D预览，与默认展示同一口径
        RefreshPreview(self, selectedData.UI3D)
    else
        ugcprint("[text1+OnItemSelected] 警告: WarehouseData[" .. tostring(Index) .. "]不存在")
    end
    -- 2. 调用RPC同步到服务端
    --[[ output log disabled ]]
    UnrealNetwork.CallUnrealRPC(Controller, Controller, "KHDRPC_Call", "OnItemSelected", Index)
    --[[ output log disabled ]]
end
-- function text1:Tick(MyGeometry, InDeltaTime)
-- end
function text1:Destruct()
    --[[ output log disabled ]]
    -- 销毁3D展示预览模型
    local PlayerController = UGCGameSystem.GetLocalPlayerController()
    if PlayerController then
        CF_FWDRPC.ClientDestroyPreviewModel(PlayerController)
        --[[ output log disabled ]]
    end
    UGCEventSystem:RemoveListener("CanChangeNameUpdated", self.OnCanChangeNameUpdated, self)
    -- 单实例守卫：只有自己仍是当前实例时才注销，避免回收旧实例时把新实例的登记清掉
    if ActiveInstance == self then
        ActiveInstance = nil
    end
    -- 清除UIUtils缓存（仅当缓存指向自己）
    if UIUtils.LoadedUIWidgets and UIUtils.LoadedUIWidgets["text1"] == self then
        UIUtils.LoadedUIWidgets["text1"] = nil
    end
    --[[ output log disabled ]]
end
-- [Editor Generated Lua] function define Begin:
function text1:LuaInit()
    if self.bInitDoOnce then
        return;
    end
    self.bInitDoOnce = true;
    -- [Editor Generated Lua] BindingProperty Begin:
    self.Size:BindingProperty("Text", self.Size_Text, self);
    self.HP:BindingProperty("Text", self.HP_Text, self);
    self.HPTi:BindingProperty("Percent", self.HPTi_Percent, self);
    self.Mood:BindingProperty("Text", self.Mood_Text, self);
    self.MoodTi:BindingProperty("Percent", self.MoodTi_Percent, self);
    self.Hunger:BindingProperty("Text", self.Hunger_Text, self);
    self.HungerTi:BindingProperty("Percent", self.HungerTi_Percent, self);
    self.Clean:BindingProperty("Text", self.Clean_Text, self);
    self.CleanTi:BindingProperty("Percent", self.CleanTi_Percent, self);
    self.Behavior:BindingProperty("Text", self.Behavior_Text, self);
    self.Exc:BindingProperty("Text", self.Exc_Text, self);
    self.ExcTiao:BindingProperty("Percent", self.ExcTiao_Percent, self);
    self.Leve:BindingProperty("Text", self.Leve_Text, self);
	self.Image_1018:BindingProperty("Brush", self.Image_1018_Brush, self);
    self.GoldRateBlock:BindingProperty("Text", self.GoldRateBlock_Text, self);
	self.ExpRateBlock:BindingProperty("Text", self.ExpRateBlock_Text, self);
	self.PerfectText:BindingProperty("Text", self.PerfectText_Text, self);
	self.Close:BindingProperty("Visibility", self.Close_Visibility, self);
	self.TextBlock_91:BindingProperty("Text", self.TextBlock_91_Text, self);
	self.UI3D:BindingProperty("Visibility", self.UI3D_Visibility, self);
	-- [Editor Generated Lua] BindingProperty End;
    -- [Editor Generated Lua] BindingEvent Begin:
    self.Button_80.OnClicked:Add(self.Button_80_OnClicked, self);
	self.Button_100.OnClicked:Add(self.Button_100_OnClicked, self);
    if self.NameBtn and self.NameBtn.OnClicked then
        self.NameBtn.OnClicked:Add(self.NameBtn_OnClicked, self);
    end
	-- self.BackBtn.OnClicked:Add(self.BackBtn_OnClicked, self);
	-- [Editor Generated Lua] BindingEvent End;
end
-- 安全读取PetActor的属性值，失败时返回默认值
---@param AttributeName string 属性名称
---@param default number 默认值
---@return number 属性值
function text1:GetPetAttribute(AttributeName, default)
    local _, PetState = GetPlayerControllerAndPetState()
    local PetActor = PetState and PetState.PetActor
    if not PetActor then
        return default or 0
    end
    local ok, result = pcall(function()
        return UGCAttributeSystem.GetGameAttributeValue(PetActor, AttributeName)
    end)
    if ok and result ~= nil then
        return result
    end
    ugcprint("[text1+GetPetAttribute] 警告: 无法获取属性 " .. tostring(AttributeName) .. ", 使用默认值=" .. tostring(default or 0))
    return default or 0
end
function text1:Name_Text(ReturnValue)
    local _, PetState = GetPlayerControllerAndPetState()
    return PetState and PetState.Name or ""
end
function text1:Close_OnClicked()
    ugcprint("[text1] 开始执行Close_OnClicked函数")
    -- 1. 关闭仓库前，先处理残留的UseItemForPet：取道具名→调用NoUseItem返还→再销毁
    pcall(function()
        -- local itemUI = UIUtils.LoadedUIWidgets["UseItemForPet"]
        -- if itemUI then
        --     -- UseItemForPet还没手动关闭，需要先返还道具
        --     local itemName = ""
        --     pcall(function()
        --         if itemUI.TextBlock_134 then
        --             itemName = itemUI.TextBlock_134:GetText()
        --             ugcprint("[text1+Close_OnClicked] 获取道具名: " .. tostring(itemName))
        --         end
        --     end)
        --     -- 调用NoUseItem RPC返还道具
        --     if itemName and itemName ~= "" then
        --         pcall(function()
        --             UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "NoUseItem", itemName)
        --             ugcprint("[text1+Close_OnClicked] NoUseItem已调用, 道具名: " .. tostring(itemName))
        --         end)
        --     end
        -- end
        -- 通过UIUtils正常关闭
        UIUtils:RemoveUI("UseItemForPet")
        --[[ output log disabled ]]
    end)
    -- 2. 扫描挂点销毁全部残留UseItemForPet（防止RemoveUI未覆盖的孤儿实例）
    pcall(function()
        local itemUIClassPath = "Asset/Blueprint/Prefabs/UI/UseItemForPet.UseItemForPet_C"
        local itemUIClass = UGCObjectUtility.LoadClass(UGCGameSystem.GetUGCResourcesFullPath(itemUIClassPath))
        if itemUIClass then
            local allWidgets = UGCWidgetManagerSystem.GetAllWidgetsOfClass(itemUIClass, true)
            if allWidgets then
                for _, w in ipairs(allWidgets) do
                    if w and w ~= self and UIUtils:IsWidgetValid(w) then
                        pcall(function() UGCWidgetManagerSystem.HideWidget(w) end)
                        pcall(function() UGCWidgetManagerSystem.RemoveFromSlot(w) end)
                        pcall(function() w:RemoveFromViewport() end)
                        pcall(function() UGCWidgetManagerSystem.DestroyWidget(w) end)
                        --[[ output log disabled ]]
                    end
                end
            end
        else
            --[[ output log disabled ]]
        end
    end)
    UGCEventSystem:RemoveListener("CanChangeNameUpdated", self.OnCanChangeNameUpdated, self)
    -- 销毁3D展示预览模型（Destruct可能因蓝图事件未绑定而不触发，此处同步清理）
    local pc = UGCGameSystem.GetLocalPlayerController()
    if pc then
        -- 销毁当前客户端本地预览模型
        CF_FWDRPC.ClientDestroyPreviewModel(pc)
        --[[ output log disabled ]]
    end
    UGCGameSystem.SetMouseCursorShowState(false)
    -- 必须先从官方挂点摘除：本UI用 AddToSlot(self,"UI.UISlot.MainUISlot_Low",0) 挂载，
    -- 只 HideWidget+DestroyWidget 会在挂点上残留已销毁控件；重建的新实例与残留控件同 ZOrder(=0)，
    -- 同层排序不确定，新实例可能被压在残留控件之下 —— 表现为"仓库UI打开了却点不动"。
    local RemoveFromSlotOk, RemoveFromSlotErr = pcall(function()
        UGCWidgetManagerSystem.RemoveFromSlot(self)
    end)
    ugcprint("[text1+Close_OnClicked] 分支: 从UI挂点摘除, ok=" .. tostring(RemoveFromSlotOk) .. ", err=" .. tostring(RemoveFromSlotErr))
    -- 关闭时必须同步清除UIUtils缓存：Destruct依赖蓝图事件，实测未触发（LuaLog中【text1+Destruct】计数为0），
    -- 残留的已销毁实例会让下次点击仓库进入"复用现有实例"分支，对无效控件ShowWidget后没有任何界面弹出。
    UIUtils.LoadedUIWidgets["text1"] = nil
    ugcprint("[text1+Close_OnClicked] 分支: 已清除仓库UI缓存, 下次点击将重建实例")
    UGCWidgetManagerSystem.HideWidget(self)
    UGCWidgetManagerSystem.DestroyWidget(self)
    return nil;
end
function text1:Size_Text(ReturnValue)
    local _, PetState = GetPlayerControllerAndPetState()
    local pet = PetState and PetState.PetActor
    local size = pet and UGCAttributeSystem.GetGameAttributeValue(pet, "Size") or 1
    if size == 1 then
        return "幼崽期"
    elseif size == 2 then
        return "成长期"
    elseif size == 3 then
        return "壮年期"
    elseif size == 4 then
        return "成熟期"
    else
        return "完全期"
    end
end
-- ============================================================
-- 仓库数字展示（G12）：完整 / 缩写 两档切换
-- 缩写能力复用 Common/Utils/CurrencyFormatter（万/亿/兆…）；完整档输出服务端原值，不丢精度。
-- ============================================================

--- 设置数字展示模式。
--- @param mode string "Full"（完整）或 "Abbrev"（缩写）
--- @return string 实际生效的模式
function text1:SetNumberDisplayMode(mode)
    local nextMode = tostring(mode or "")
    if nextMode ~= NUMBER_MODE_FULL and nextMode ~= NUMBER_MODE_ABBREV then
        ugcprint("【text1+SetNumberDisplayMode】警告: 非法模式 " .. nextMode .. "，保持当前模式 " .. tostring(CurrentNumberDisplayMode))
        return CurrentNumberDisplayMode
    end
    CurrentNumberDisplayMode = nextMode
    ugcprint("【text1+SetNumberDisplayMode】分支: 仓库数字展示模式 = " .. tostring(CurrentNumberDisplayMode))
    return CurrentNumberDisplayMode
end

--- 读取当前数字展示模式。
--- @return string 当前模式（Full / Abbrev）
function text1:GetNumberDisplayMode()
    return CurrentNumberDisplayMode
end

--- 切换数字展示模式（完整 ↔ 缩写），返回切换后的模式。
--- @return string 切换后的模式
function text1:ToggleNumberDisplayMode()
    local nextMode = NUMBER_MODE_FULL
    if CurrentNumberDisplayMode == NUMBER_MODE_FULL then
        nextMode = NUMBER_MODE_ABBREV
    end
    return self:SetNumberDisplayMode(nextMode)
end

--- 按当前模式格式化一个数字。
--- 小数位：小数值沿用各文本原有精度（传 decimals）；缩写档只用于 ≥1 万的量级，且只输出整数缩写，不做四舍五入放大。
--- @param value number|string 原始数值
--- @param decimals number|nil 完整档保留的小数位（0 = 整数）
--- @return string 格式化文本
function text1:FormatNumberDisplay(value, decimals)
    local numberValue = tonumber(value) or 0
    local digits = tonumber(decimals) or 0
    if CurrentNumberDisplayMode == NUMBER_MODE_ABBREV and numberValue >= NUMBER_ABBREV_THRESHOLD then
        -- 缩写档：向下取整后再缩写，避免 9999.6 → 1万 这类「显示值超过实际值」
        return CurrencyFormatter.FormatGold(math.floor(numberValue))
    end
    if digits <= 0 then
        return tostring(math.floor(numberValue))
    end
    return string.format("%." .. tostring(digits) .. "f", numberValue)
end

--- 获取当前宠物Actor的属性上限值
---@param attrName string 宠物上限属性名称
---@return number 宠物上限值（默认0）
function text1:GetPlayerMaxAdd(attrName)
    local _, PetState = GetPlayerControllerAndPetState()
    local petActor = PetState and PetState.PetActor
    if not petActor then
        return 0
    end
    local ok, result = pcall(function()
        return UGCAttributeSystem.GetGameAttributeValue(petActor, attrName)
    end)
    if ok and result ~= nil then
        return result
    end
    return 0
end

-- HP文本：当前值/最大值
function text1:HP_Text(ReturnValue)
    local hp = self:GetPetAttribute("HP", 0)
    local maxAdd = self:GetPlayerMaxAdd("PetHealthMaxAdd")
    local maxValue = maxAdd
    return self:FormatNumberDisplay(hp, 2) .. "/" .. self:FormatNumberDisplay(maxValue, 0)
end
-- HP进度条
function text1:HPTi_Percent(ReturnValue)
    local hp = self:GetPetAttribute("HP", 0)
    local maxAdd = self:GetPlayerMaxAdd("PetHealthMaxAdd")
    local maxValue = maxAdd
    if maxValue <= 0 then return 0 end
    return hp / maxValue
end
-- 心情文本：当前值/最大值
function text1:Mood_Text(ReturnValue)
    local mood = self:GetPetAttribute("Mood", 0)
    local maxAdd = self:GetPlayerMaxAdd("PetMoodMaxAdd")
    local maxValue = maxAdd
    return self:FormatNumberDisplay(mood, 2) .. "/" .. self:FormatNumberDisplay(maxValue, 0)
end
-- 心情进度条
function text1:MoodTi_Percent(ReturnValue)
    local mood = self:GetPetAttribute("Mood", 0)
    local maxAdd = self:GetPlayerMaxAdd("PetMoodMaxAdd")
    local maxValue = maxAdd
    if maxValue <= 0 then return 0 end
    return mood / maxValue
end
-- 饱食度文本：当前值/最大值
function text1:Hunger_Text(ReturnValue)
    local hunger = self:GetPetAttribute("Hunger", 0)
    local maxAdd = self:GetPlayerMaxAdd("PetHungerMaxAdd")
    local maxValue = maxAdd
    return self:FormatNumberDisplay(hunger, 2) .. "/" .. self:FormatNumberDisplay(maxValue, 0)
end
-- 饱食度进度条
function text1:HungerTi_Percent(ReturnValue)
    local hunger = self:GetPetAttribute("Hunger", 0)
    local maxAdd = self:GetPlayerMaxAdd("PetHungerMaxAdd")
    local maxValue = maxAdd
    if maxValue <= 0 then return 0 end
    return hunger / maxValue
end
-- 清洁度文本：当前值/最大值
function text1:Clean_Text(ReturnValue)
    local clean = self:GetPetAttribute("Cleanliness", 0)
    local maxAdd = self:GetPlayerMaxAdd("PetCleanMaxAdd")
    local maxValue = maxAdd
    return self:FormatNumberDisplay(clean, 2) .. "/" .. self:FormatNumberDisplay(maxValue, 0)
end
-- 清洁度进度条
function text1:CleanTi_Percent(ReturnValue)
    local clean = self:GetPetAttribute("Cleanliness", 0)
    local maxAdd = self:GetPlayerMaxAdd("PetCleanMaxAdd")
    local maxValue = maxAdd
    if maxValue <= 0 then return 0 end
    return clean / maxValue
end
-- 行为状态文本（无需实时读取，Behavior变化频率低）
function text1:Behavior_Text(ReturnValue)
    local _, PetState = GetPlayerControllerAndPetState()
    local pet = PetState and PetState.PetActor
    local behavior = pet and UGCAttributeSystem.GetGameAttributeValue(pet, "Behavior") or 0
    if behavior == 1 then
        return "贴身陪伴"
    elseif behavior == 2 then
        return "安心小憩"
    elseif behavior == 3 then
        return "努力打工"
    else
        return "未知"
    end
end
-- 经验文本：实时读取PetActor的Experience和ExpMax属性，保留两位小数
function text1:Exc_Text(ReturnValue)
    local exp = self:GetPetAttribute("Experience", 0)
    local expMax = self:GetPetAttribute("ExpMax", 0)
    return self:FormatNumberDisplay(exp, 2) .. "/" .. self:FormatNumberDisplay(expMax, 2)
end
-- 经验进度条：实时读取PetActor的Experience和ExpMax属性
function text1:ExcTiao_Percent(ReturnValue)
    local exp = self:GetPetAttribute("Experience", 0)
    local expMax = self:GetPetAttribute("ExpMax", 1)
    if expMax <= 0 then
        return 0
    end
    return exp / expMax
end
-- 等级文本（PK模式不再使用当前写法）
function text1:Leve_Text(ReturnValue)
    local level = self:GetPetAttribute("Level", 1)
    return tostring(level)
end
function text1:GoldRateBlock_Text(ReturnValue)
    local _, PetState = GetPlayerControllerAndPetState()
    local PetActor = PetState and PetState.PetActor
    local rate = PetActor and UGCAttributeSystem.GetGameAttributeValue(PetActor, "GoldRate") or 1
    if rate then
        return "x" .. string.format("%.2f", rate)
    end
    return "x1.00"
end
function text1:ExpRateBlock_Text(ReturnValue)
    local _, PetState = GetPlayerControllerAndPetState()
    local PetActor = PetState and PetState.PetActor
    local rate = PetActor and UGCAttributeSystem.GetGameAttributeValue(PetActor, "ExpRate") or 1
    if rate then
        return "x" .. string.format("%.2f", rate)
    end
    return "x1.00"
end
-- function text1:Image_283_Brush(ReturnValue)
--     -- 默认占位纹理路径（空槽位图片）
--     local DefaultPlaceholderPath = 'Asset/PhotoUI/WareHouse2/WH9.WH9'
--     local success, result = pcall(function()
--         local TextureData = PlayerControllers.PetStateUI.TexturePath
--         ugcprint("[text1+Image_283_Brush] TextureData = " .. tostring(TextureData))
--         local Texture
--         -- 如果TextureData是UObject，直接使用
--         if type(TextureData) == "userdata" then
--             Texture = TextureData
--         elseif TextureData == "" or not TextureData then
--             -- TextureData为空时使用默认占位图
--             ugcprint("[text1+Image_283_Brush] TextureData为空，使用默认占位图")
--             local IconPath = UGCGameSystem.GetUGCResourcesFullPath(DefaultPlaceholderPath)
--             if IconPath then
--                 Texture = UGCObjectUtility.LoadObject(IconPath)
--             end
--         else
--             -- 字符串路径：加载纹理
--             local IconPath = UGCGameSystem.GetUGCResourcesFullPath(TextureData)
--             if IconPath then
--                 Texture = UGCObjectUtility.LoadObject(IconPath)
--             end
--         end
--         if not Texture then
--             ugcprint("[text1+Image_283_Brush] 错误: 无法加载纹理")
--             -- 尝试加载默认占位图
--             local FallbackPath = UGCGameSystem.GetUGCResourcesFullPath(DefaultPlaceholderPath)
--             if FallbackPath then
--                 Texture = UGCObjectUtility.LoadObject(FallbackPath)
--             end
--         end
--         return {
--             ResourceObject = Texture,
--             ImageSize = { X = 100, Y = 100 }
--         }
--     end)
--     if not success then
--         ugcprint("[text1+Image_283_Brush] 错误: " .. tostring(result))
--         -- 出错时返回默认占位图
--         local FallbackPath = UGCGameSystem.GetUGCResourcesFullPath(DefaultPlaceholderPath)
--         if FallbackPath then
--             local FallbackTexture = UGCObjectUtility.LoadObject(FallbackPath)
--             return {
--                 ResourceObject = FallbackTexture,
--                 ImageSize = { X = 100, Y = 100 }
--             }
--         end
--         return ReturnValue
--     end
--     return result
-- end
function text1:Image_1018_Brush(ReturnValue)
    -- 默认占位纹理路径
    local DefaultPlaceholderPath = 'Asset/PhotoUI/WareHouse2/WH3.WH3'
    local success, result = pcall(function()
        local _, PetState = GetPlayerControllerAndPetState()
        local PetData = PetState and PetState.Behavior or 0
        LimitedLog.UpdateState(self, "Image_1018_Brush_Default", PetData)
        LimitedLog.UpdateState(self, "Image_1018_Brush_InvalidBehavior", PetData)
        LimitedLog.UpdateState(self, "Image_1018_Brush_PathFailed", PetData)
        LimitedLog.UpdateState(self, "Image_1018_Brush_LoadFailed", PetData)
        -- ugcprint("[text1+Image_1018_Brush] Behavior = " .. tostring(PetData))
        local IconPath
        if PetData == 1 then
            -- 贴身陪伴：显示行走状态图标
            IconPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/PhotoUI/WareHouse2/WH3.WH3')
        elseif PetData == 2 then
            -- 安心小憩：显示休息状态图标
            IconPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/PhotoUI/WareHouse2/WH4.WH4')
        elseif PetData == 3 then
            -- 努力打工：使用默认占位图
            --[[ output log disabled ]]
            IconPath = UGCGameSystem.GetUGCResourcesFullPath(DefaultPlaceholderPath)
        else
            -- 没有宠物或未知行为：使用默认占位图
            --[[ output log disabled ]]
            IconPath = UGCGameSystem.GetUGCResourcesFullPath(DefaultPlaceholderPath)
        end
        if not IconPath then
            LimitedLog.Print(self, "Image_1018_Brush_PathFailed", "[text1+Image_1018_Brush] 警告: 无法获取资源完整路径，使用默认占位图")
            IconPath = UGCGameSystem.GetUGCResourcesFullPath(DefaultPlaceholderPath)
        end
        local Texture = UGCObjectUtility.LoadObject(IconPath)
        if not Texture then
            LimitedLog.Print(self, "Image_1018_Brush_LoadFailed", "[text1+Image_1018_Brush] 错误: 无法加载纹理: " .. tostring(IconPath))
            local FallbackPath = UGCGameSystem.GetUGCResourcesFullPath(DefaultPlaceholderPath)
            if FallbackPath then
                Texture = UGCObjectUtility.LoadObject(FallbackPath)
            end
        end
        return {
            ResourceObject = Texture,
            ImageSize = { X = 100, Y = 100 }
        }
    end)
    if not success then
        LimitedLog.Print(self, "Image_1018_Brush_Error", "[text1+Image_1018_Brush] 错误: " .. tostring(result))
        local FallbackPath = UGCGameSystem.GetUGCResourcesFullPath(DefaultPlaceholderPath)
        if FallbackPath then
            local FallbackTexture = UGCObjectUtility.LoadObject(FallbackPath)
            return {
                ResourceObject = FallbackTexture,
                ImageSize = { X = 100, Y = 100 }
            }
        end
        return ReturnValue
    end
    return result
end
function text1:Button_80_OnClicked()
    --[[ output log disabled ]]
    local Controller, PetState = GetPlayerControllerAndPetState()
    if not Controller or not PetState then
        return nil
    end
    UnrealNetwork.CallUnrealRPC(Controller, Controller, "KHDRPC_Call", "Warehouse", PetState.Behavior, PetState.PetActor)
	return nil;
end
function text1:Button_100_OnClicked()
    --[[ output log disabled ]]
    
    local openOk, openErr = pcall(function()
        UGCBackpackSystemV2.OpenBackpackPanel(4)
    end)
    if openOk then
        --[[ output log disabled ]]
    else
        ugcprint("[text1+Button_100_OnClicked] 打开背包失败: " .. tostring(openErr))
    end
    --[[ output log disabled ]]
	return nil;
end

--- 打开确认购买UI并加载商品数据（作为DJLZB的子UI）
---@param RowName string 商品行名
local function OpenQueRenUI(self, RowName)
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	--[[ output log disabled ]]
	if not PlayerController then
		ugcprint("【ShanDian_DJLZB+OpenQueRenUI】错误: PlayerController为空")
		return
	end
	local QueRenClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/QueRen/QueRen.QueRen_C'))
	if not QueRenClass then
		ugcprint("【ShanDian_DJLZB+OpenQueRenUI】错误: 无法加载QueRen类")
		return
	end
	local QueRenUI = UserWidget.NewWidgetObjectBP(PlayerController, QueRenClass)
	if not QueRenUI then
		ugcprint("【ShanDian_DJLZB+OpenQueRenUI】错误: 无法创建QueRen实例")
		return
	end
	QueRenUI:AddToViewport(1000)
	-- 将QueRen添加到高优先级插槽，确保显示在仓库(text1)之上
	pcall(function()
		UGCWidgetManagerSystem.AddToSlot(QueRenUI, "UI.UISlot.MainUISlot_Low", 2)
	end)
	-- 传入商品行名并加载数据
	QueRenUI:LoadProductData(RowName)
	
	--[[ output log disabled ]]
	--[[ output log disabled ]]
end
function text1:OnCanChangeNameUpdated(CanChangeName)
    --[[ output log disabled ]]
    self._canChangeName = CanChangeName  -- 存储改名权限状态，供NameBtn_OnClicked判断
    if CanChangeName then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
        
    end
end
function text1:NameBtn_OnClicked()
    --[[ output log disabled ]]
    -- 检查改名权限，无权改名时不加载改名UI
    if not self._canChangeName then
        OpenQueRenUI(self, "GMK")
        --[[ output log disabled ]]
        return nil;
    end
    local Path = UGCGameSystem.GetUGCResourcesFullPath("Asset/UI/NameUI/NameUIInput.NameUIInput_C")
    --[[ output log disabled ]]
    local Class = UGCObjectUtility.LoadClass(Path)
    if not Class then
        ugcprint("[text1+NameBtn_OnClicked] 错误: 无法加载UI类: " .. tostring(Path))
        return nil;
    end
    local Controller = GetPlayerControllerAndPetState()
    if not Controller then
        ugcprint("[text1+NameBtn_OnClicked] 错误: PlayerController为空")
        return nil
    end
    WorkingBtn = UserWidget.NewWidgetObjectBP(Controller, Class)
    --[[ output log disabled ]]
    WorkingBtn:AddToViewport(2000)
    -- 将改名UI添加到高优先级插槽，确保显示在仓库(text1)之上
    pcall(function()
        UGCWidgetManagerSystem.AddToSlot(WorkingBtn, "UI.UISlot.MainUISlot_Low", 2)
    end)
    return nil;
end 
function text1:PerfectText_Text(ReturnValue)
    local _, PetState = GetPlayerControllerAndPetState()
    local PetActor = PetState and PetState.PetActor
    if not PetActor then
        if self.PerfectImg then
            self.PerfectImg:SetVisibility(ESlateVisibility.Collapsed)
        end
        return "非完美打工状态"
    end
    local isPerfect = UGCAttributeSystem.GetGameAttributeValue(PetActor, "IsPerfect")
    if isPerfect==1 then
        if self.PerfectImg then
            self.PerfectImg:SetVisibility(ESlateVisibility.Visible)
        end
        return "处于完美打工状态"
    else
        if self.PerfectImg then
            self.PerfectImg:SetVisibility(ESlateVisibility.Collapsed)
        end
        return "非完美打工状态";
    end
end
--- Close按钮可视性绑定：UseItemForPet打开时隐藏，关闭时显示
---@param ReturnValue number 默认返回值
---@return number ESlateVisibility (0=Visible, 2=Hidden)
function text1:Close_Visibility(ReturnValue)
	-- UseItemForPet打开时隐藏关闭按钮，防止误关
	if UIUtils.LoadedUIWidgets["UseItemForPet"] then
		return 2;  -- ESlateVisibility.Hidden
	end
	return 0;  -- ESlateVisibility.Visible
end

--- TextBlock_91文本绑定：显示当前选中宠物的魅力值（CharmValue）
---@param ReturnValue string 默认返回值
---@return string 魅力值文本
function text1:TextBlock_91_Text(ReturnValue)
	local _, PetState = GetPlayerControllerAndPetState()
	local PetActor = PetState and PetState.PetActor
	if not PetActor then
		return "";
	end
	local charmValue = UGCAttributeSystem.GetGameAttributeValue(PetActor, "CharmValue") or 0
	return self:FormatNumberDisplay(charmValue, 0);
end

--- UI3D可视性绑定：有选中宠物时可见，无宠物时隐藏
---@param ReturnValue number 默认返回值
---@return number ESlateVisibility (0=Visible, 2=Collapsed)
function text1:UI3D_Visibility(ReturnValue)
	if PlayerControllers and PlayerControllers.PetStateUI and PlayerControllers.PetStateUI.PetActor then
		return 0;  -- ESlateVisibility.Visible
	end
	return 2;  -- ESlateVisibility.Collapsed
end

-- [Editor Generated Lua] function define End;
return text1
