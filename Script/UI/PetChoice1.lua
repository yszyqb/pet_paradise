---@class PetChoice1_C:UUserWidget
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
---@field Button_112 UButton
---@field Button_836 UButton
---@field buttonimage_1 UImage
---@field buttonimage_2 UImage
---@field buttonimage_3 UImage
---@field buttonimage_4 UImage
---@field buttonimage_5 UImage
---@field buttonimage_6 UImage
---@field buttonimage_7 UImage
---@field buttonimage_8 UImage
---@field buttonimage_9 UImage
---@field buttonimage_10 UImage
---@field buttonimage_11 UImage
---@field buttonimage_12 UImage
---@field buttonimage_13 UImage
---@field buttonimage_14 UImage
---@field buttonimage_15 UImage
---@field buttonimage_16 UImage
---@field buttonimage_17 UImage
---@field buttonimage_18 UImage
---@field buttonimage_19 UImage
---@field buttonimage_20 UImage
---@field buttonimage_21 UImage
---@field buttonimage_22 UImage
---@field buttonimage_23 UImage
---@field buttonimage_24 UImage
---@field buttonimage_25 UImage
---@field buttonimage_26 UImage
---@field buttonimage_27 UImage
---@field Clean UTextBlock
---@field CleanTiao UProgressBar
---@field HP UTextBlock
---@field HPTiao UProgressBar
---@field Hunge UTextBlock
---@field HungeTiao UProgressBar
---@field Image_1 UImage
---@field Image_2 UImage
---@field Image_3 UImage
---@field Image_4 UImage
---@field Image_5 UImage
---@field Image_6 UImage
---@field Image_7 UImage
---@field Image_8 UImage
---@field Image_9 UImage
---@field Image_10 UImage
---@field Image_11 UImage
---@field Image_12 UImage
---@field Image_13 UImage
---@field Image_14 UImage
---@field Image_15 UImage
---@field Image_16 UImage
---@field Image_17 UImage
---@field Image_18 UImage
---@field Image_19 UImage
---@field Image_20 UImage
---@field Image_21 UImage
---@field Image_22 UImage
---@field Image_23 UImage
---@field Image_24 UImage
---@field Image_25 UImage
---@field Image_26 UImage
---@field Image_27 UImage
---@field Image_83 UImage
---@field Image_141 UImage
---@field Image_215 UImage
---@field Image_237 UImage
---@field Image_283 UImage
---@field Image_643 UImage
---@field LV UTextBlock
---@field Mood UTextBlock
---@field MoodTiao UProgressBar
---@field Name UTextBlock
---@field Size UTextBlock
---@field WorkCount int32
--Edit Below--
local PetChoice1 = { bInitDoOnce = false } -- 区域宠物选择UI脚本对象，用于选择宠物并确认执行喂食、清洗或娱乐效果
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具
local LastSelected = 1 -- 当前选中的宠物槽位索引，默认选择第1个槽位
local PlayerControllers = nil -- 本地玩家控制器缓存，用于读取宠物仓库数据与发起服务端RPC
local DefaultAreaCareType = "Feed" -- 默认区域护理类型，未传入上下文时按喂食处理
local DefaultAreaRideType = "" -- 默认游乐设施类型，非娱乐区为空
local StopButtonUIPath = 'Asset/Blueprint/Prefabs/UI/AN_TZ.AN_TZ_C' -- 停止按钮UI资源路径，用于护理行为中显示停止按钮
local MaxPetSlotCount = 27 -- 区域宠物选择UI可显示的最大宠物槽位数量，与蓝图中的 Button_1~Button_27、buttonimage_1~buttonimage_27 保持一致
local PreciseTapTouchMethod = 1 -- EButtonTouchMethod::PreciseTap，拖动时将触摸手势交给滚动列表

--- 初始化区域宠物选择UI，读取仓库数据、绑定槽位按钮并设置默认选中状态。
---@return nil 无返回值
function PetChoice1:Construct()
    ugcprint("【PetChoice1+Construct】=== 开始[初始化区域宠物选择UI] ===")
    local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态，用于确认本函数运行在客户端UI侧
    local bConstructSuccess = false -- 构造流程是否完成关键初始化
    local ConstructFailureReason = "未完成初始化" -- 构造失败原因，用于出口日志追踪
    ugcprint("【PetChoice1+Construct】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", AreaCareType=" .. tostring(self.AreaCareType) .. ", AreaRideType=" .. tostring(self.AreaRideType))

    local bOk, ErrorMessage = pcall(function() -- 保护区域宠物选择UI构造流程，避免单个控件异常导致整个UI静默失效
        LastSelected = 1
        self.AreaCareType = self.AreaCareType or DefaultAreaCareType
        self.AreaRideType = self.AreaRideType or DefaultAreaRideType
        PlayerControllers = UGCGameSystem.GetLocalPlayerController()
        ugcprint("【PetChoice1+Construct】数据: PlayerControllers=" .. tostring(PlayerControllers) .. ", LastSelected=" .. tostring(LastSelected) .. ", AreaCareType=" .. tostring(self.AreaCareType) .. ", AreaRideType=" .. tostring(self.AreaRideType))

        if PlayerControllers then
            ugcprint("【PetChoice1+Construct】分支: PlayerControllers有效，允许初始化属性绑定与仓库数据")
        else
            ConstructFailureReason = "PlayerControllers为空"
            ugcprint("【PetChoice1+Construct】错误: PlayerControllers为空，属性绑定回调无法读取玩家宠物数据")
        end

        self:LuaInit()
        ugcprint("【PetChoice1+Construct】数据: LuaInit调用完成, bInitDoOnce=" .. tostring(self.bInitDoOnce))

        local ConfiguredButtonCount = 0 -- 成功设置为PreciseTap的宠物按钮数量
        local FailedButtonCount = 0 -- 设置PreciseTap失败或控件缺失的宠物按钮数量
        ugcprint("【PetChoice1+Construct】数据: 开始配置滚动列表触摸模式, self=" .. tostring(self) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", ButtonCount=" .. tostring(MaxPetSlotCount) .. ", TouchMethod=" .. tostring(PreciseTapTouchMethod))
        for ButtonIndex = 1, MaxPetSlotCount do
            local ScrollButton = self["Button_" .. tostring(ButtonIndex)] -- 当前需要配置触摸模式的宠物按钮
            if ScrollButton and ScrollButton.SetTouchMethod then
                local bSetOk, SetError = pcall(function() -- 保护单个按钮的触摸模式设置，避免一个控件异常中断整个UI构造
                    ScrollButton:SetTouchMethod(PreciseTapTouchMethod)
                end)
                if bSetOk then
                    ConfiguredButtonCount = ConfiguredButtonCount + 1
                else
                    FailedButtonCount = FailedButtonCount + 1
                    ugcprint("【PetChoice1+Construct】错误: 设置PreciseTap失败, ButtonIndex=" .. tostring(ButtonIndex) .. ", ScrollButton=" .. tostring(ScrollButton) .. ", Error=" .. tostring(SetError))
                end
            else
                FailedButtonCount = FailedButtonCount + 1
                ugcprint("【PetChoice1+Construct】错误: 宠物按钮或SetTouchMethod无效, ButtonIndex=" .. tostring(ButtonIndex) .. ", ScrollButton=" .. tostring(ScrollButton))
            end
        end
        ugcprint("【PetChoice1+Construct】分支: 滚动列表触摸模式配置完成, ConfiguredButtonCount=" .. tostring(ConfiguredButtonCount) .. ", FailedButtonCount=" .. tostring(FailedButtonCount) .. ", Result=" .. tostring(FailedButtonCount == 0))

        if self.Button_836 and self.Button_836.OnClicked then
            self.Button_836.OnClicked:Add(self.Button_836_OnClicked, self)
            ugcprint("【PetChoice1+Construct】分支: Button_836点击事件绑定完成")
        else
            ConstructFailureReason = "Button_836或OnClicked无效"
            ugcprint("【PetChoice1+Construct】错误: Button_836或OnClicked无效，无法绑定确认按钮")
        end

        local WarehouseData = PlayerControllers and PlayerControllers.WarehouseData or nil -- 当前玩家的宠物仓库数据
        local WarehouseCount = WarehouseData and #WarehouseData or 0 -- 当前仓库中的宠物数据数量
        local VisiblePetCount = math.min(WarehouseCount, MaxPetSlotCount) -- 本次实际显示并绑定的宠物槽位数量
        ugcprint("【PetChoice1+Construct】数据: WarehouseData=" .. tostring(WarehouseData) .. ", WarehouseCount=" .. tostring(WarehouseCount) .. ", VisiblePetCount=" .. tostring(VisiblePetCount) .. ", MaxPetSlotCount=" .. tostring(MaxPetSlotCount))

        if WarehouseData then
            ugcprint("【PetChoice1+Construct】分支: WarehouseData有效，开始初始化宠物槽位")
        else
            ugcprint("【PetChoice1+Construct】错误: WarehouseData为空，将仅显示空槽位")
        end

        if PlayerControllers and VisiblePetCount > 0 then
            ugcprint("【PetChoice1+Construct】分支: 仓库存在宠物，调用KHDRPC_Call默认选中第1只宠物")
            UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "OnItemSelected", 1)
        elseif PlayerControllers then
            ugcprint("【PetChoice1+Construct】分支: PlayerControllers有效但仓库没有宠物，不调用默认选中RPC")
        else
            ugcprint("【PetChoice1+Construct】错误: PlayerControllers为空，无法调用默认选中RPC")
        end

        local SelectedIconPath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/XuanZheCongWu/XZ10.XZ10') -- 默认选中框纹理的完整资源路径
        local SelectedIconTexture = SelectedIconPath and UGCObjectUtility.LoadObject(SelectedIconPath) or nil -- 默认选中框纹理对象
        local FirstButtonImage = self["buttonimage_1"] -- 蓝图中第1个槽位的小写选中框控件引用
        ugcprint("【PetChoice1+Construct】数据: SelectedIconPath=" .. tostring(SelectedIconPath) .. ", SelectedIconTexture=" .. tostring(SelectedIconTexture) .. ", FirstButtonImage=" .. tostring(FirstButtonImage))
        if VisiblePetCount > 0 and FirstButtonImage and SelectedIconTexture then
            FirstButtonImage:SetBrushFromTexture(SelectedIconTexture, true)
            local FirstSelectedBrush = FirstButtonImage:GetBrush() -- 第1个槽位选中框当前Brush，用于统一显示尺寸
            ugcprint("【PetChoice1+Construct】分支: 默认选中图标控件与纹理有效, FirstSelectedBrush=" .. tostring(FirstSelectedBrush))
            if FirstSelectedBrush then
                FirstSelectedBrush.ImageSize = { X = 221.0, Y = 221.0 }
                FirstButtonImage:SetBrush(FirstSelectedBrush)
                ugcprint("【PetChoice1+Construct】分支: 默认选中图标与尺寸设置完成")
            else
                ugcprint("【PetChoice1+Construct】错误: FirstButtonImage的Brush为空，无法设置默认选中图标尺寸")
            end
        elseif VisiblePetCount <= 0 then
            ugcprint("【PetChoice1+Construct】分支: 当前没有可选宠物，不显示默认选中框")
        else
            ugcprint("【PetChoice1+Construct】错误: buttonimage_1或SelectedIconTexture为空，无法显示默认选中框")
        end

        for SlotIndex = 1, VisiblePetCount do
            local PetData = WarehouseData and WarehouseData[SlotIndex] or nil -- 当前槽位对应的宠物数据
            local SlotButton = self["Button_" .. tostring(SlotIndex)] -- 当前宠物槽位的点击按钮
            local PetImage = self["Image_" .. tostring(SlotIndex)] -- 当前宠物槽位的头像图片控件
            ugcprint("【PetChoice1+Construct】数据: SlotIndex=" .. tostring(SlotIndex) .. ", PetData=" .. tostring(PetData) .. ", SlotButton=" .. tostring(SlotButton) .. ", PetImage=" .. tostring(PetImage))

            if PetData then
                ugcprint("【PetChoice1+Construct】分支: 当前槽位宠物数据有效, SlotIndex=" .. tostring(SlotIndex))
                local PetTexture = PetData.TexturePath -- 当前宠物头像纹理对象或项目内资源相对路径
                local OriginalTexturePath = PetTexture -- 纹理加载前的原始路径，用于失败日志追踪
                ugcprint("【PetChoice1+Construct】数据: SlotIndex=" .. tostring(SlotIndex) .. ", OriginalTexturePath=" .. tostring(OriginalTexturePath) .. ", TextureType=" .. tostring(type(PetTexture)))
                if type(PetTexture) == "string" then
                    local PetTextureFullPath = UGCGameSystem.GetUGCResourcesFullPath(PetTexture) -- 当前宠物头像纹理的完整资源路径
                    ugcprint("【PetChoice1+Construct】分支: PetTexture为字符串路径, PetTextureFullPath=" .. tostring(PetTextureFullPath))
                    if PetTextureFullPath then
                        PetTexture = UGCObjectUtility.LoadObject(PetTextureFullPath)
                        ugcprint("【PetChoice1+Construct】分支: 已执行宠物头像纹理加载, PetTexture=" .. tostring(PetTexture))
                    else
                        PetTexture = nil
                        ugcprint("【PetChoice1+Construct】错误: PetTextureFullPath为空, SlotIndex=" .. tostring(SlotIndex) .. ", OriginalTexturePath=" .. tostring(OriginalTexturePath))
                    end
                elseif type(PetTexture) == "userdata" then
                    ugcprint("【PetChoice1+Construct】分支: PetTexture已是UObject，直接使用")
                else
                    PetTexture = nil
                    ugcprint("【PetChoice1+Construct】错误: PetTexture类型无效, SlotIndex=" .. tostring(SlotIndex) .. ", TextureType=" .. tostring(type(OriginalTexturePath)))
                end

                if PetImage and PetTexture then
                    PetImage:SetBrushFromTexture(PetTexture, true)
                    ugcprint("【PetChoice1+Construct】分支: 宠物槽位图片设置成功, SlotIndex=" .. tostring(SlotIndex))
                elseif PetImage then
                    ugcprint("【PetChoice1+Construct】错误: 宠物头像纹理加载失败, SlotIndex=" .. tostring(SlotIndex) .. ", OriginalTexturePath=" .. tostring(OriginalTexturePath))
                else
                    ugcprint("【PetChoice1+Construct】错误: Image_" .. tostring(SlotIndex) .. "不存在，无法设置宠物头像")
                end

                if SlotButton and SlotButton.OnClicked then
                    local BoundIndex = SlotIndex -- 当前按钮独立缓存的仓库索引，避免循环闭包读取到最终索引
                    -- 响应当前宠物槽位按钮点击并转发固定索引。
                    SlotButton.OnClicked:Add(function()
                        ugcprint("【PetChoice1+Construct】=== 开始[响应宠物槽位点击] ===")
                        ugcprint("【PetChoice1+Construct】数据: BoundIndex=" .. tostring(BoundIndex) .. ", self=" .. tostring(self))
                        self:OnItemSelected(BoundIndex)
                        ugcprint("【PetChoice1+Construct】=== [响应宠物槽位点击]完毕：已转发选择 ===")
                    end)
                    ugcprint("【PetChoice1+Construct】分支: 槽位按钮绑定成功, BoundIndex=" .. tostring(BoundIndex))
                else
                    ugcprint("【PetChoice1+Construct】错误: Button_" .. tostring(SlotIndex) .. "或OnClicked不存在，无法绑定宠物选择事件")
                end
            else
                ugcprint("【PetChoice1+Construct】错误: 当前槽位宠物数据为空, SlotIndex=" .. tostring(SlotIndex))
            end
        end

        local EmptyTexturePath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/TouMingDi.TouMingDi') -- 空槽位使用的透明纹理完整路径
        local EmptyTexture = EmptyTexturePath and UGCObjectUtility.LoadObject(EmptyTexturePath) or nil -- 空槽位使用的透明纹理对象
        local EmptyStartIndex = VisiblePetCount + 1 -- 第一个需要清空显示的槽位索引
        ugcprint("【PetChoice1+Construct】数据: EmptyTexturePath=" .. tostring(EmptyTexturePath) .. ", EmptyTexture=" .. tostring(EmptyTexture) .. ", EmptyStartIndex=" .. tostring(EmptyStartIndex))
        if EmptyTexture then
            ugcprint("【PetChoice1+Construct】分支: 空槽位透明纹理加载成功")
        else
            ugcprint("【PetChoice1+Construct】错误: 空槽位透明纹理加载失败, EmptyTexturePath=" .. tostring(EmptyTexturePath))
        end

        for SlotIndex = EmptyStartIndex, MaxPetSlotCount do
            local EmptySlotImage = self["Image_" .. tostring(SlotIndex)] -- 当前待清空槽位的图片控件
            ugcprint("【PetChoice1+Construct】数据: 清空槽位 SlotIndex=" .. tostring(SlotIndex) .. ", EmptySlotImage=" .. tostring(EmptySlotImage))
            if EmptySlotImage and EmptyTexture then
                EmptySlotImage:SetBrushFromTexture(EmptyTexture, true)
                ugcprint("【PetChoice1+Construct】分支: 空槽位透明图设置成功, SlotIndex=" .. tostring(SlotIndex))
            elseif EmptySlotImage then
                ugcprint("【PetChoice1+Construct】错误: EmptyTexture为空，无法清空槽位, SlotIndex=" .. tostring(SlotIndex))
            else
                ugcprint("【PetChoice1+Construct】错误: Image_" .. tostring(SlotIndex) .. "不存在，无法清空槽位")
            end
        end

        if PlayerControllers and self.Button_836 then
            bConstructSuccess = true
            ConstructFailureReason = ""
            ugcprint("【PetChoice1+Construct】分支: 本地控制器与确认按钮均有效，关键初始化完成")
        elseif PlayerControllers then
            ConstructFailureReason = "Button_836无效"
            ugcprint("【PetChoice1+Construct】错误: PlayerControllers有效但Button_836无效")
        else
            ConstructFailureReason = "PlayerControllers为空"
            ugcprint("【PetChoice1+Construct】错误: PlayerControllers为空，关键初始化未完成")
        end
    end)

    ugcprint("【PetChoice1+Construct】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage) .. ", bConstructSuccess=" .. tostring(bConstructSuccess) .. ", ConstructFailureReason=" .. tostring(ConstructFailureReason))
    if not bOk then
        ugcprint("【PetChoice1+Construct】错误: " .. tostring(ErrorMessage))
        ugcprint("【PetChoice1+Construct】=== [初始化区域宠物选择UI]完毕：异常失败 ===")
    elseif bConstructSuccess then
        ugcprint("【PetChoice1+Construct】分支: 区域宠物选择UI构造流程成功")
        ugcprint("【PetChoice1+Construct】=== [初始化区域宠物选择UI]完毕：成功 ===")
    else
        ugcprint("【PetChoice1+Construct】分支: 区域宠物选择UI构造流程未完成, 原因=" .. tostring(ConstructFailureReason))
        ugcprint("【PetChoice1+Construct】=== [初始化区域宠物选择UI]完毕：" .. tostring(ConstructFailureReason) .. " ===")
    end
    return nil
end

--- 护理开始后隐藏入口按钮并显示停止按钮UI。
---@param AreaCareType string 区域护理类型
---@param AreaRideType string 区域游乐类型
---@return nil 无返回值
function PetChoice1:ShowStopButtonAfterCareStarted(AreaCareType, AreaRideType)
    ugcprint("【PetChoice1+ShowStopButtonAfterCareStarted】=== 开始[显示停止按钮并隐藏入口按钮] ===")
    ugcprint("【PetChoice1+ShowStopButtonAfterCareStarted】数据: self=" .. tostring(self) .. ", AreaCareType=" .. tostring(AreaCareType) .. ", AreaRideType=" .. tostring(AreaRideType) .. ", EntryButtonWidget=" .. tostring(self.EntryButtonWidget) .. ", PlayerControllers=" .. tostring(PlayerControllers))
    local bOk, ErrorMessage = pcall(function()
        if self.EntryButtonWidget then
            ugcprint("【PetChoice1+ShowStopButtonAfterCareStarted】分支: EntryButtonWidget有效，隐藏入口按钮UI")
            if self.EntryButtonWidget.SetVisibility then
                self.EntryButtonWidget:SetVisibility(ESlateVisibility.Collapsed)
                ugcprint("【PetChoice1+ShowStopButtonAfterCareStarted】分支: 已通过SetVisibility隐藏入口按钮UI")
            else
                UGCWidgetManagerSystem.HideWidget(self.EntryButtonWidget)
                ugcprint("【PetChoice1+ShowStopButtonAfterCareStarted】分支: 已通过HideWidget隐藏入口按钮UI")
            end
        else
            ugcprint("【PetChoice1+ShowStopButtonAfterCareStarted】分支: EntryButtonWidget为空，无入口按钮可隐藏")
        end
        if PlayerControllers then
            ugcprint("【PetChoice1+ShowStopButtonAfterCareStarted】分支: PlayerControllers有效，开始创建停止按钮UI")
            local StopButtonPath = UGCGameSystem.GetUGCResourcesFullPath(StopButtonUIPath)
            ugcprint("【PetChoice1+ShowStopButtonAfterCareStarted】数据: StopButtonUIPath=" .. tostring(StopButtonUIPath) .. ", StopButtonPath=" .. tostring(StopButtonPath))
            local StopButtonClass = UGCObjectUtility.LoadClass(StopButtonPath)
            ugcprint("【PetChoice1+ShowStopButtonAfterCareStarted】数据: StopButtonClass=" .. tostring(StopButtonClass))
            if StopButtonClass then
                ugcprint("【PetChoice1+ShowStopButtonAfterCareStarted】分支: 停止按钮UI类加载成功")
                if PlayerControllers.CurrentAreaStopButtonWidget then
                    ugcprint("【PetChoice1+ShowStopButtonAfterCareStarted】分支: 已存在停止按钮UI，先销毁旧实例")
                    UGCWidgetManagerSystem.HideWidget(PlayerControllers.CurrentAreaStopButtonWidget)
                    UGCWidgetManagerSystem.DestroyWidget(PlayerControllers.CurrentAreaStopButtonWidget)
                    PlayerControllers.CurrentAreaStopButtonWidget = nil
                else
                    ugcprint("【PetChoice1+ShowStopButtonAfterCareStarted】分支: 当前没有旧停止按钮UI")
                end
                local StopButtonWidget = UserWidget.NewWidgetObjectBP(PlayerControllers, StopButtonClass)
                ugcprint("【PetChoice1+ShowStopButtonAfterCareStarted】数据: StopButtonWidget=" .. tostring(StopButtonWidget))
                if StopButtonWidget then
                    StopButtonWidget.AreaCareType = AreaCareType
                    StopButtonWidget.AreaRideType = AreaRideType
                    StopButtonWidget.EntryButtonWidget = self.EntryButtonWidget
                    StopButtonWidget:AddToViewport(50)
                    PlayerControllers.CurrentAreaStopButtonWidget = StopButtonWidget
                    PlayerControllers.CurrentAreaEntryButtonWidget = self.EntryButtonWidget
                    PlayerControllers.CurrentAreaCareType = AreaCareType
                    PlayerControllers.CurrentAreaRideType = AreaRideType
                    ugcprint("【PetChoice1+ShowStopButtonAfterCareStarted】分支: 停止按钮UI创建并显示成功")
                else
                    ugcprint("【PetChoice1+ShowStopButtonAfterCareStarted】错误: 停止按钮UI创建失败")
                end
            else
                ugcprint("【PetChoice1+ShowStopButtonAfterCareStarted】错误: 停止按钮UI类加载失败")
            end
        else
            ugcprint("【PetChoice1+ShowStopButtonAfterCareStarted】错误: PlayerControllers为空，无法创建停止按钮UI")
        end
    end)
    ugcprint("【PetChoice1+ShowStopButtonAfterCareStarted】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        ugcprint("【PetChoice1+ShowStopButtonAfterCareStarted】分支: 停止按钮显示流程执行成功")
    else
        ugcprint("【PetChoice1+ShowStopButtonAfterCareStarted】错误: " .. tostring(ErrorMessage))
    end
    ugcprint("【PetChoice1+ShowStopButtonAfterCareStarted】=== [显示停止按钮并隐藏入口按钮]完毕 ===")
    return nil
end
--- 选择指定仓库宠物，通过KHDRPC分发器同步服务端选择，并更新本地选中框。
---@param Index number 仓库宠物索引
---@return nil 无返回值
function PetChoice1:OnItemSelected(Index)
    ugcprint("【PetChoice1+OnItemSelected】=== 开始[选择区域宠物] ===")
    local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态，用于确认本函数在客户端UI侧执行
    local bSelectionSuccess = false -- 本次宠物选择是否完成RPC发送与选中框更新
    local SelectionFailureReason = "未完成选择" -- 本次选择失败原因，用于出口日志追踪
    ugcprint("【PetChoice1+OnItemSelected】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", Index=" .. tostring(Index) .. ", LastSelected=" .. tostring(LastSelected) .. ", PlayerControllers=" .. tostring(PlayerControllers))

    local bOk, ErrorMessage = pcall(function() -- 保护选择与选中框更新流程，确保控件或资源异常可记录
        local NormalizedIndex = tonumber(Index) -- 规范化后的仓库宠物索引
        local WarehouseData = PlayerControllers and PlayerControllers.WarehouseData or nil -- 当前玩家宠物仓库数据
        local PetData = WarehouseData and NormalizedIndex and WarehouseData[NormalizedIndex] or nil -- 当前待选择宠物数据
        ugcprint("【PetChoice1+OnItemSelected】数据: NormalizedIndex=" .. tostring(NormalizedIndex) .. ", WarehouseData=" .. tostring(WarehouseData) .. ", PetData=" .. tostring(PetData))

        if not PlayerControllers then
            SelectionFailureReason = "PlayerControllers为空"
            ugcprint("【PetChoice1+OnItemSelected】错误: PlayerControllers为空，无法发送选择RPC")
        elseif not NormalizedIndex or NormalizedIndex < 1 or NormalizedIndex > MaxPetSlotCount then
            SelectionFailureReason = "Index超出有效槽位范围"
            ugcprint("【PetChoice1+OnItemSelected】错误: Index无效, Index=" .. tostring(Index) .. ", NormalizedIndex=" .. tostring(NormalizedIndex) .. ", MaxPetSlotCount=" .. tostring(MaxPetSlotCount))
        elseif not PetData then
            SelectionFailureReason = "仓库宠物数据为空"
            ugcprint("【PetChoice1+OnItemSelected】错误: WarehouseData对应宠物为空, NormalizedIndex=" .. tostring(NormalizedIndex))
        else
            ugcprint("【PetChoice1+OnItemSelected】分支: 控制器、索引与宠物数据有效，开始准备选中框资源")
            local UnselectedIconPath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/XuanZheCongWu/XZ8.XZ8') -- 未选中框纹理完整路径
            local SelectedIconPath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/XuanZheCongWu/XZ10.XZ10') -- 选中框纹理完整路径
            local UnselectedIconTexture = UnselectedIconPath and UGCObjectUtility.LoadObject(UnselectedIconPath) or nil -- 未选中框纹理对象
            local SelectedIconTexture = SelectedIconPath and UGCObjectUtility.LoadObject(SelectedIconPath) or nil -- 选中框纹理对象
            local LastButtonImage = self["buttonimage_" .. tostring(LastSelected)] -- 上一次选中槽位的小写选中框控件
            local CurrentButtonImage = self["buttonimage_" .. tostring(NormalizedIndex)] -- 当前选中槽位的小写选中框控件
            ugcprint("【PetChoice1+OnItemSelected】数据: UnselectedIconPath=" .. tostring(UnselectedIconPath) .. ", SelectedIconPath=" .. tostring(SelectedIconPath) .. ", UnselectedIconTexture=" .. tostring(UnselectedIconTexture) .. ", SelectedIconTexture=" .. tostring(SelectedIconTexture) .. ", LastButtonImage=" .. tostring(LastButtonImage) .. ", CurrentButtonImage=" .. tostring(CurrentButtonImage))

            if not UnselectedIconTexture then
                SelectionFailureReason = "未选中框纹理加载失败"
                ugcprint("【PetChoice1+OnItemSelected】错误: 未选中框纹理加载失败, UnselectedIconPath=" .. tostring(UnselectedIconPath))
            elseif not SelectedIconTexture then
                SelectionFailureReason = "选中框纹理加载失败"
                ugcprint("【PetChoice1+OnItemSelected】错误: 选中框纹理加载失败, SelectedIconPath=" .. tostring(SelectedIconPath))
            elseif not LastButtonImage then
                SelectionFailureReason = "上次选中框控件不存在"
                ugcprint("【PetChoice1+OnItemSelected】错误: buttonimage_" .. tostring(LastSelected) .. "不存在，请检查蓝图控件名称")
            elseif not CurrentButtonImage then
                SelectionFailureReason = "当前选中框控件不存在"
                ugcprint("【PetChoice1+OnItemSelected】错误: buttonimage_" .. tostring(NormalizedIndex) .. "不存在，请检查蓝图控件名称")
            else
                ugcprint("【PetChoice1+OnItemSelected】分支: 选中框资源与控件均有效，调用KHDRPC_Call.OnItemSelected")
                UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "OnItemSelected", NormalizedIndex)
                ugcprint("【PetChoice1+OnItemSelected】数据: 选择RPC已发送, RPCDispatcher=KHDRPC_Call, RPCFunction=OnItemSelected, NormalizedIndex=" .. tostring(NormalizedIndex))

                LastButtonImage:SetBrushFromTexture(UnselectedIconTexture, true)
                local LastButtonBrush = LastButtonImage:GetBrush() -- 上次选中框更新纹理后的Brush
                ugcprint("【PetChoice1+OnItemSelected】数据: LastButtonBrush=" .. tostring(LastButtonBrush))
                if LastButtonBrush then
                    LastButtonBrush.ImageSize = { X = 221.0, Y = 221.0 }
                    LastButtonImage:SetBrush(LastButtonBrush)
                    ugcprint("【PetChoice1+OnItemSelected】分支: 上次选中框已恢复未选中状态, LastSelected=" .. tostring(LastSelected))
                else
                    ugcprint("【PetChoice1+OnItemSelected】错误: 上次选中框Brush为空，纹理已设置但无法统一尺寸")
                end

                CurrentButtonImage:SetBrushFromTexture(SelectedIconTexture, true)
                local CurrentButtonBrush = CurrentButtonImage:GetBrush() -- 当前选中框更新纹理后的Brush
                ugcprint("【PetChoice1+OnItemSelected】数据: CurrentButtonBrush=" .. tostring(CurrentButtonBrush))
                if CurrentButtonBrush then
                    CurrentButtonBrush.ImageSize = { X = 221.0, Y = 221.0 }
                    CurrentButtonImage:SetBrush(CurrentButtonBrush)
                    ugcprint("【PetChoice1+OnItemSelected】分支: 当前选中框设置完成, NormalizedIndex=" .. tostring(NormalizedIndex))
                else
                    ugcprint("【PetChoice1+OnItemSelected】错误: 当前选中框Brush为空，纹理已设置但无法统一尺寸")
                end

                LastSelected = NormalizedIndex
                bSelectionSuccess = true
                SelectionFailureReason = ""
                ugcprint("【PetChoice1+OnItemSelected】分支: LastSelected更新完成, LastSelected=" .. tostring(LastSelected))
            end
        end
    end)

    ugcprint("【PetChoice1+OnItemSelected】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage) .. ", bSelectionSuccess=" .. tostring(bSelectionSuccess) .. ", SelectionFailureReason=" .. tostring(SelectionFailureReason))
    if not bOk then
        ugcprint("【PetChoice1+OnItemSelected】错误: " .. tostring(ErrorMessage))
        ugcprint("【PetChoice1+OnItemSelected】=== [选择区域宠物]完毕：异常失败 ===")
    elseif bSelectionSuccess then
        ugcprint("【PetChoice1+OnItemSelected】分支: 宠物选择与选中框更新成功")
        ugcprint("【PetChoice1+OnItemSelected】=== [选择区域宠物]完毕：成功 ===")
    else
        ugcprint("【PetChoice1+OnItemSelected】分支: 宠物选择未完成, 原因=" .. tostring(SelectionFailureReason))
        ugcprint("【PetChoice1+OnItemSelected】=== [选择区域宠物]完毕：" .. tostring(SelectionFailureReason) .. " ===")
    end
    return nil
end
-- [Editor Generated Lua] function define Begin:

--- 初始化蓝图导出的属性绑定与按钮事件；不存在的可选TextBox仅记录日志，不中断UI。
---@return nil 无返回值
function PetChoice1:LuaInit()
    ugcprint("【PetChoice1+LuaInit】=== 开始[初始化蓝图属性与事件绑定] ===")
    local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态，用于定位绑定函数运行端
    local bInitSuccess = false -- 本次Lua绑定初始化是否成功完成
    local bAlreadyInitialized = false -- 当前UI实例是否已经执行过LuaInit
    ugcprint("【PetChoice1+LuaInit】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", bInitDoOnce=" .. tostring(self.bInitDoOnce) .. ", PlayerControllers=" .. tostring(PlayerControllers))

    local bOk, ErrorMessage = pcall(function() -- 保护蓝图控件绑定流程，确保缺失控件被日志捕获
        if self.bInitDoOnce then
            bAlreadyInitialized = true
            bInitSuccess = true
            ugcprint("【PetChoice1+LuaInit】分支: 当前UI实例已完成绑定，本次不重复添加事件")
        else
            self.bInitDoOnce = true
            ugcprint("【PetChoice1+LuaInit】分支: 首次初始化，开始绑定属性")
            -- [Editor Generated Lua] BindingProperty Begin:
            self.Image_283:BindingProperty("Brush", self.Image_283_Brush, self)
            self.Name:BindingProperty("Text", self.Name_Text, self)
            self.LV:BindingProperty("Text", self.LV_Text, self)
            self.Size:BindingProperty("Text", self.Size_Text, self)
            self.HP:BindingProperty("Text", self.HP_Text, self)
            self.HPTiao:BindingProperty("Percent", self.HPTiao_Percent, self)
            self.Mood:BindingProperty("Text", self.Mood_Text, self)
            self.MoodTiao:BindingProperty("Percent", self.MoodTiao_Percent, self)
            self.Hunge:BindingProperty("Text", self.Hunge_Text, self)
            self.HungeTiao:BindingProperty("Percent", self.HungeTiao_Percent, self)
            self.Clean:BindingProperty("Text", self.Clean_Text, self)
            self.CleanTiao:BindingProperty("Percent", self.CleanTiao_Percent, self)
            ugcprint("【PetChoice1+LuaInit】数据: 必需属性绑定完成，TextBox=" .. tostring(self.TextBox))
            if self.TextBox then
                self.TextBox:BindingProperty("Text", self.TextBox_Text, self)
                ugcprint("【PetChoice1+LuaInit】分支: TextBox存在，已绑定Text属性")
            else
                ugcprint("【PetChoice1+LuaInit】分支: 当前PetChoice1蓝图没有TextBox，按可选控件跳过Text属性绑定")
            end
            -- [Editor Generated Lua] BindingProperty End;

            -- [Editor Generated Lua] BindingEvent Begin:
            if self.TextBox and self.TextBox.OnTextCommitted then
                self.TextBox.OnTextCommitted:Add(self.TextBox_OnTextCommitted, self)
                ugcprint("【PetChoice1+LuaInit】分支: TextBox存在，已绑定OnTextCommitted事件")
            elseif self.TextBox then
                ugcprint("【PetChoice1+LuaInit】错误: TextBox存在但OnTextCommitted事件无效")
            else
                ugcprint("【PetChoice1+LuaInit】分支: 当前PetChoice1蓝图没有TextBox，按可选控件跳过OnTextCommitted事件绑定")
            end

            if self.Button_112 and self.Button_112.OnReleased then
                self.Button_112.OnReleased:Add(self.Button_112_OnReleased, self)
                ugcprint("【PetChoice1+LuaInit】分支: Button_112的OnReleased事件绑定完成")
                bInitSuccess = true
            elseif self.Button_112 then
                ugcprint("【PetChoice1+LuaInit】错误: Button_112存在但OnReleased事件无效")
            else
                ugcprint("【PetChoice1+LuaInit】错误: Button_112不存在，无法绑定关闭事件")
            end
	        -- [Editor Generated Lua] BindingEvent End;
        end
    end)

    ugcprint("【PetChoice1+LuaInit】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage) .. ", bInitSuccess=" .. tostring(bInitSuccess) .. ", bAlreadyInitialized=" .. tostring(bAlreadyInitialized))
    if not bOk then
        ugcprint("【PetChoice1+LuaInit】错误: " .. tostring(ErrorMessage))
        ugcprint("【PetChoice1+LuaInit】=== [初始化蓝图属性与事件绑定]完毕：异常失败 ===")
    elseif bInitSuccess and bAlreadyInitialized then
        ugcprint("【PetChoice1+LuaInit】分支: 已初始化实例无需重复绑定")
        ugcprint("【PetChoice1+LuaInit】=== [初始化蓝图属性与事件绑定]完毕：已初始化 ===")
    elseif bInitSuccess then
        ugcprint("【PetChoice1+LuaInit】分支: 必需属性与事件绑定成功")
        ugcprint("【PetChoice1+LuaInit】=== [初始化蓝图属性与事件绑定]完毕：成功 ===")
    else
        ugcprint("【PetChoice1+LuaInit】分支: 必需事件绑定未完成，请根据上方错误日志检查蓝图控件")
        ugcprint("【PetChoice1+LuaInit】=== [初始化蓝图属性与事件绑定]完毕：绑定不完整 ===")
    end
    return nil
end
function PetChoice1:Close_OnClicked()
    UGCGameSystem.SetMouseCursorShowState(false)
    UGCWidgetManagerSystem.HideWidget(self)
    UGCWidgetManagerSystem.DestroyWidget(self)
    return nil;
end
function PetChoice1:Image_283_Brush(ReturnValue)
    local TextureData = PlayerControllers.PetStateUI.TexturePath
    LimitedLog.UpdateState(self, "Image_283_Brush_LoadFailed", TextureData)
    local Texture
    -- 如果TextureData是UObject，直接使用
    if type(TextureData) == "userdata" then
        Texture = TextureData
    elseif type(TextureData) == "string" and TextureData ~= "" then
        -- 字符串路径：加载纹理
        local IconPath = UGCGameSystem.GetUGCResourcesFullPath(TextureData)
        if IconPath and IconPath ~= "/pet_paradise/" then
            Texture = UGCObjectUtility.LoadObject(IconPath)
        end
        if not Texture then
            LimitedLog.Print(self, "Image_283_Brush_LoadFailed", "[PetChoice1] 警告: 无法加载宠物图标: " .. tostring(TextureData))
        end
    else
        -- nil或空值：使用默认占位图
        local DefaultPath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/TouMingDi.TouMingDi')
        if DefaultPath then
            Texture = UGCObjectUtility.LoadObject(DefaultPath)
        end
    end
    return {
        ResourceObject = Texture,
        ImageSize = { X = 100, Y = 100 }
    }
end
function PetChoice1:Name_Text(ReturnValue)
    return PlayerControllers.PetStateUI.Name
end
function PetChoice1:LV_Text(ReturnValue)
    local PetData = tostring(PlayerControllers.PetStateUI.Level)
    return PetData
end
function PetChoice1:Size_Text(ReturnValue)
    local PetData = PlayerControllers.PetStateUI.Size
    if PetData == 1 then
        return "幼崽期"
    elseif PetData == 2 then
        return "成长期"
    elseif PetData == 3 then
        return "壮年期"
    elseif PetData == 4 then
        return "成熟期"
    else
        return "完全期"
    end
end
-- 获取当前宠物Actor的属性上限值
---@param attrName string 宠物上限属性名称（如 PetHealthMaxAdd）
---@return number 宠物上限值（默认0）
function PetChoice1:GetOwnerPetMaxAdd(attrName)
    local petActor = PlayerControllers.PetStateUI.PetActor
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
function PetChoice1:HP_Text(ReturnValue)
    local hp = PlayerControllers.PetStateUI.HP or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetHealthMaxAdd")
    local maxValue = maxAdd
    return string.format("%.2f", hp) .. "/" .. tostring(math.floor(maxValue))
end
-- HP进度条
function PetChoice1:HPTiao_Percent(ReturnValue)
    local hp = PlayerControllers.PetStateUI.HP or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetHealthMaxAdd")
    local maxValue = maxAdd
    if maxValue <= 0 then return 0 end
    return hp / maxValue
end
-- 心情文本：当前值/最大值
function PetChoice1:Mood_Text(ReturnValue)
    local mood = PlayerControllers.PetStateUI.Mood or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetMoodMaxAdd")
    local maxValue = maxAdd
    return string.format("%.2f", mood) .. "/" .. tostring(math.floor(maxValue))
end
-- 心情进度条
function PetChoice1:MoodTiao_Percent(ReturnValue)
    local mood = PlayerControllers.PetStateUI.Mood or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetMoodMaxAdd")
    local maxValue = maxAdd
    if maxValue <= 0 then return 0 end
    return mood / maxValue
end
-- 饱食度文本：当前值/最大值
function PetChoice1:Hunge_Text(ReturnValue)
    local hunger = PlayerControllers.PetStateUI.Hunger or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetHungerMaxAdd")
    local maxValue = maxAdd
    return string.format("%.2f", hunger) .. "/" .. tostring(math.floor(maxValue))
end
-- 饱食度进度条
function PetChoice1:HungeTiao_Percent(ReturnValue)
    local hunger = PlayerControllers.PetStateUI.Hunger or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetHungerMaxAdd")
    local maxValue = maxAdd
    if maxValue <= 0 then return 0 end
    return hunger / maxValue
end
-- 清洁度文本：当前值/最大值
function PetChoice1:Clean_Text(ReturnValue)
    local clean = PlayerControllers.PetStateUI.Clean or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetCleanMaxAdd")
    local maxValue = maxAdd
    return string.format("%.2f", clean) .. "/" .. tostring(math.floor(maxValue))
end
-- 清洁度进度条
function PetChoice1:CleanTiao_Percent(ReturnValue)
    local clean = PlayerControllers.PetStateUI.Clean or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetCleanMaxAdd")
    local maxValue = maxAdd
    if maxValue <= 0 then return 0 end
    return clean / maxValue
end
--- 点击确认按钮后对当前选择宠物执行区域护理效果。
---@return nil 无返回值
function PetChoice1:Button_836_OnClicked()
    ugcprint("【PetChoice1+Button_836_OnClicked】=== 开始[确认区域宠物护理] ===")
    ugcprint("【PetChoice1+Button_836_OnClicked】数据: self=" .. tostring(self) .. ", LastSelected=" .. tostring(LastSelected) .. ", AreaCareType=" .. tostring(self.AreaCareType) .. ", AreaRideType=" .. tostring(self.AreaRideType) .. ", PlayerControllers=" .. tostring(PlayerControllers))
    local bOk, ErrorMessage = pcall(function()
        if PlayerControllers then
            ugcprint("【PetChoice1+Button_836_OnClicked】分支: PlayerControllers有效，准备调用服务端护理RPC")
            local AreaCareType = self.AreaCareType or PlayerControllers.AreaCareType or DefaultAreaCareType
            local AreaRideType = self.AreaRideType or PlayerControllers.AreaRideType or DefaultAreaRideType
            local PetActor = nil
            if PlayerControllers.PetStateUI then
                PetActor = PlayerControllers.PetStateUI.PetActor
                ugcprint("【PetChoice1+Button_836_OnClicked】分支: PetStateUI有效，PetActor=" .. tostring(PetActor))
            else
                ugcprint("【PetChoice1+Button_836_OnClicked】错误: PetStateUI为空")
            end
            if PetActor then
                ugcprint("【PetChoice1+Button_836_OnClicked】分支: PetActor有效，调用ServerRPC_ApplyAreaCare")
                UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "ServerRPC_ApplyAreaCare", AreaCareType, AreaRideType, PetActor)
                if AreaCareType == "Play" then
                    ugcprint("【PetChoice1+Button_836_OnClicked】分支: 娱乐区保留玩家手动停止按钮")
                    self:ShowStopButtonAfterCareStarted(AreaCareType, AreaRideType)
                else
                    ugcprint("【PetChoice1+Button_836_OnClicked】分支: 喂食/清洁区取消手动停止按钮，等待服务端定时完成")
                    PlayerControllers.CurrentAreaEntryButtonWidget = self.EntryButtonWidget -- 缓存自动完成后需要恢复的区域入口按钮
                    PlayerControllers.CurrentAreaCareType = AreaCareType -- 缓存自动完成中的护理类型
                    PlayerControllers.CurrentAreaRideType = AreaRideType -- 缓存自动完成中的游乐类型
                    if self.EntryButtonWidget then
                        local hideOk, hideError = pcall(function()
                            if self.EntryButtonWidget.SetVisibility then
                                self.EntryButtonWidget:SetVisibility(ESlateVisibility.Collapsed)
                            else
                                UGCWidgetManagerSystem.HideWidget(self.EntryButtonWidget)
                            end
                        end) -- 自动护理期间隐藏入口按钮的执行结果
                        ugcprint("【PetChoice1+Button_836_OnClicked】数据: EntryButtonHideOk=" .. tostring(hideOk) .. ", EntryButtonHideError=" .. tostring(hideError))
                    else
                        ugcprint("【PetChoice1+Button_836_OnClicked】错误: EntryButtonWidget为空，自动完成后无法恢复入口按钮")
                    end
                end
                UGCGameSystem.SetMouseCursorShowState(false)
                UGCWidgetManagerSystem.HideWidget(self)
                UGCWidgetManagerSystem.DestroyWidget(self)
                ugcprint("【PetChoice1+Button_836_OnClicked】分支: 已发送护理RPC并关闭选择UI")
            else
                ugcprint("【PetChoice1+Button_836_OnClicked】错误: PetActor为空，取消护理")
            end
        else
            ugcprint("【PetChoice1+Button_836_OnClicked】错误: PlayerControllers为空，无法确认护理")
        end
    end)
    ugcprint("【PetChoice1+Button_836_OnClicked】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        ugcprint("【PetChoice1+Button_836_OnClicked】分支: 确认区域宠物护理流程执行成功")
    else
        ugcprint("【PetChoice1+Button_836_OnClicked】错误: " .. tostring(ErrorMessage))
    end
    ugcprint("【PetChoice1+Button_836_OnClicked】=== [确认区域宠物护理]完毕 ===")
    return nil
end
function PetChoice1:Slider_87_Value(ReturnValue)
    return 0;
end
function PetChoice1:TextBox_OnTextCommitted(Text, CommitMethod)
    self.WorkCount = Text;
    self.TextBox:SetText(self.WorkCount);
    return nil;
end
function PetChoice1:TextBox_Text(ReturnValue)
    return "";
end
function PetChoice1:Button_112_OnReleased()
    UGCWidgetManagerSystem.HideWidget(self)
    UGCWidgetManagerSystem.DestroyWidget(self)
	return nil;
end

-- [Editor Generated Lua] function define End;
return PetChoice1
