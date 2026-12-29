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
local UIUtils = require("Script.Common.UI.UIUtils")
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）
local LastSelected = 1 -- 当前选中的宠物槽位索引，默认选择第1个槽位
local PlayerControllers = nil -- 本地玩家控制器缓存，用于读取宠物仓库数据与发起服务端RPC
local DefaultAreaCareType = "Feed" -- 默认区域护理类型，未传入上下文时按喂食处理
local DefaultAreaRideType = "" -- 默认游乐设施类型，非娱乐区为空
local StopButtonUIPath = 'Asset/Blueprint/Prefabs/UI/AN_TZ.AN_TZ_C' -- 停止按钮UI资源路径，用于护理行为中显示停止按钮
local PetMasterConfig = require("Script.Common.PetMasterConfig") -- 全 30 宠配置与仓库 36 槽常量真源
local MaxPetSlotCount = PetMasterConfig.WAREHOUSE_SLOT_COUNT -- 区域宠物选择UI可显示的最大宠物槽位数量，与蓝图中的 Button_1~Button_36、buttonimage_1~buttonimage_36 保持一致
local PreciseTapTouchMethod = 1 -- EButtonTouchMethod::PreciseTap，拖动时将触摸手势交给滚动列表

--- 初始化区域宠物选择UI，读取仓库数据、绑定槽位按钮并设置默认选中状态。
---@return nil 无返回值
local GuideTargets = require("Script.Common.Utils.TutorialMissionTracker")
function PetChoice1:Construct()
    pcall(function() require("Script.Common.UI.FullScreenHudGuard").Enter("PetChoice1", self) end)
    UIUtils.ApplyPetChoiceHeader(self)
    GuideTargets.Choice(self.AreaCareType or "Feed", self)
	self:InitMotion()
    --[[ output log disabled ]]
    local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态，用于确认本函数运行在客户端UI侧
    local bConstructSuccess = false -- 构造流程是否完成关键初始化
    local ConstructFailureReason = "未完成初始化" -- 构造失败原因，用于出口日志追踪
    --[[ output log disabled ]]

    local bOk, ErrorMessage = pcall(function() -- 保护区域宠物选择UI构造流程，避免单个控件异常导致整个UI静默失效
        LastSelected = 1
        self.AreaCareType = self.AreaCareType or DefaultAreaCareType
        self.AreaRideType = self.AreaRideType or DefaultAreaRideType
        PlayerControllers = UGCGameSystem.GetLocalPlayerController()
        --[[ output log disabled ]]

        if PlayerControllers then
            --[[ output log disabled ]]
        else
            ConstructFailureReason = "PlayerControllers为空"
            ugcprint("【PetChoice1+Construct】错误: PlayerControllers为空，属性绑定回调无法读取玩家宠物数据")
        end

        self:LuaInit()
        --[[ output log disabled ]]

        local ConfiguredButtonCount = 0 -- 成功设置为PreciseTap的宠物按钮数量
        local FailedButtonCount = 0 -- 设置PreciseTap失败或控件缺失的宠物按钮数量
        --[[ output log disabled ]]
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
            --[[ output log disabled ]]
        else
            ConstructFailureReason = "Button_836或OnClicked无效"
            ugcprint("【PetChoice1+Construct】错误: Button_836或OnClicked无效，无法绑定确认按钮")
        end

        local WarehouseData = PlayerControllers and PlayerControllers.WarehouseData or nil -- 当前玩家的宠物仓库数据
        local WarehouseCount = WarehouseData and #WarehouseData or 0 -- 当前仓库中的宠物数据数量
        local VisiblePetCount = math.min(WarehouseCount, MaxPetSlotCount) -- 本次实际显示并绑定的宠物槽位数量
        --[[ output log disabled ]]

        if WarehouseData then
            --[[ output log disabled ]]
        else
            ugcprint("【PetChoice1+Construct】错误: WarehouseData为空，将仅显示空槽位")
        end

        if PlayerControllers and VisiblePetCount > 0 then
            --[[ output log disabled ]]
            if not GuideTargets.Forced() then UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "OnItemSelected", 1) end
        elseif PlayerControllers then
            --[[ output log disabled ]]
        else
            ugcprint("【PetChoice1+Construct】错误: PlayerControllers为空，无法调用默认选中RPC")
        end

        local SelectedIconPath = UGCGameSystem.GetUGCResourcesFullPath(GuideTargets.Forced() and 'TuPian/XuanZheCongWu/XZ8.XZ8' or 'TuPian/XuanZheCongWu/XZ10.XZ10') -- 默认选中框纹理的完整资源路径
        local SelectedIconTexture = SelectedIconPath and UGCObjectUtility.LoadObject(SelectedIconPath) or nil -- 默认选中框纹理对象
        local FirstButtonImage = self["buttonimage_1"] -- 蓝图中第1个槽位的小写选中框控件引用
        --[[ output log disabled ]]
        if VisiblePetCount > 0 and FirstButtonImage and SelectedIconTexture then
            FirstButtonImage:SetBrushFromTexture(SelectedIconTexture, true)
            local FirstSelectedBrush = FirstButtonImage:GetBrush() -- 第1个槽位选中框当前Brush，用于统一显示尺寸
            --[[ output log disabled ]]
            if FirstSelectedBrush then
                FirstSelectedBrush.ImageSize = { X = 221.0, Y = 221.0 }
                FirstButtonImage:SetBrush(FirstSelectedBrush)
                --[[ output log disabled ]]
            else
                ugcprint("【PetChoice1+Construct】错误: FirstButtonImage的Brush为空，无法设置默认选中图标尺寸")
            end
        elseif VisiblePetCount <= 0 then
            --[[ output log disabled ]]
        else
            ugcprint("【PetChoice1+Construct】错误: buttonimage_1或SelectedIconTexture为空，无法显示默认选中框")
        end

        for SlotIndex = 1, VisiblePetCount do
            local PetData = WarehouseData and WarehouseData[SlotIndex] or nil -- 当前槽位对应的宠物数据
            local SlotButton = self["Button_" .. tostring(SlotIndex)] -- 当前宠物槽位的点击按钮
            local PetImage = self["Image_" .. tostring(SlotIndex)] -- 当前宠物槽位的头像图片控件
            --[[ output log disabled ]]

            if PetData then
                --[[ output log disabled ]]
                local PetTexture = PetData.TexturePath -- 当前宠物头像纹理对象或项目内资源相对路径
                local OriginalTexturePath = PetTexture -- 纹理加载前的原始路径，用于失败日志追踪
                --[[ output log disabled ]]
                if type(PetTexture) == "string" then
                    local PetTextureFullPath = UGCGameSystem.GetUGCResourcesFullPath(PetTexture) -- 当前宠物头像纹理的完整资源路径
                    --[[ output log disabled ]]
                    if PetTextureFullPath then
                        PetTexture = UGCObjectUtility.LoadObject(PetTextureFullPath)
                        --[[ output log disabled ]]
                    else
                        PetTexture = nil
                        ugcprint("【PetChoice1+Construct】错误: PetTextureFullPath为空, SlotIndex=" .. tostring(SlotIndex) .. ", OriginalTexturePath=" .. tostring(OriginalTexturePath))
                    end
                elseif type(PetTexture) == "userdata" then
                    --[[ output log disabled ]]
                else
                    PetTexture = nil
                    ugcprint("【PetChoice1+Construct】错误: PetTexture类型无效, SlotIndex=" .. tostring(SlotIndex) .. ", TextureType=" .. tostring(type(OriginalTexturePath)))
                end

                if PetImage and PetTexture then
                    PetImage:SetBrushFromTexture(PetTexture, true)
                    --[[ output log disabled ]]
                elseif PetImage then
                    ugcprint("【PetChoice1+Construct】错误: 宠物头像纹理加载失败, SlotIndex=" .. tostring(SlotIndex) .. ", OriginalTexturePath=" .. tostring(OriginalTexturePath))
                else
                    ugcprint("【PetChoice1+Construct】错误: Image_" .. tostring(SlotIndex) .. "不存在，无法设置宠物头像")
                end

                if SlotButton and SlotButton.OnClicked then
                    local BoundIndex = SlotIndex -- 当前按钮独立缓存的仓库索引，避免循环闭包读取到最终索引
                    -- 响应当前宠物槽位按钮点击并转发固定索引。
                    SlotButton.OnClicked:Add(function()
                        --[[ output log disabled ]]
                        --[[ output log disabled ]]
                        if not GuideTargets.Pick(self, BoundIndex, BoundIndex) then return end
                    self:OnItemSelected(BoundIndex)
                        --[[ output log disabled ]]
                    end)
                    --[[ output log disabled ]]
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
        --[[ output log disabled ]]
        if EmptyTexture then
            --[[ output log disabled ]]
        else
            ugcprint("【PetChoice1+Construct】错误: 空槽位透明纹理加载失败, EmptyTexturePath=" .. tostring(EmptyTexturePath))
        end

        for SlotIndex = EmptyStartIndex, MaxPetSlotCount do
            local EmptySlotImage = self["Image_" .. tostring(SlotIndex)] -- 当前待清空槽位的图片控件
            --[[ output log disabled ]]
            if EmptySlotImage and EmptyTexture then
                EmptySlotImage:SetBrushFromTexture(EmptyTexture, true)
                --[[ output log disabled ]]
            elseif EmptySlotImage then
                ugcprint("【PetChoice1+Construct】错误: EmptyTexture为空，无法清空槽位, SlotIndex=" .. tostring(SlotIndex))
            else
                ugcprint("【PetChoice1+Construct】错误: Image_" .. tostring(SlotIndex) .. "不存在，无法清空槽位")
            end
        end

        if PlayerControllers and self.Button_836 then
            bConstructSuccess = true
            ConstructFailureReason = ""
            --[[ output log disabled ]]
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
        --[[ output log disabled ]]
        --[[ output log disabled ]]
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
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    local bOk, ErrorMessage = pcall(function()
        if self.EntryButtonWidget then
            --[[ output log disabled ]]
            if self.EntryButtonWidget.SetVisibility then
                self.EntryButtonWidget:SetVisibility(ESlateVisibility.Collapsed)
                --[[ output log disabled ]]
            else
                UGCWidgetManagerSystem.HideWidget(self.EntryButtonWidget)
                --[[ output log disabled ]]
            end
        else
            --[[ output log disabled ]]
        end
        if PlayerControllers then
            --[[ output log disabled ]]
            local StopButtonPath = UGCGameSystem.GetUGCResourcesFullPath(StopButtonUIPath)
            --[[ output log disabled ]]
            local StopButtonClass = UGCObjectUtility.LoadClass(StopButtonPath)
            --[[ output log disabled ]]
            if StopButtonClass then
                --[[ output log disabled ]]
                if PlayerControllers.CurrentAreaStopButtonWidget then
                    --[[ output log disabled ]]
                    UGCWidgetManagerSystem.HideWidget(PlayerControllers.CurrentAreaStopButtonWidget)
                    UGCWidgetManagerSystem.DestroyWidget(PlayerControllers.CurrentAreaStopButtonWidget)
                    PlayerControllers.CurrentAreaStopButtonWidget = nil
                else
                    --[[ output log disabled ]]
                end
                local StopButtonWidget = UserWidget.NewWidgetObjectBP(PlayerControllers, StopButtonClass)
                --[[ output log disabled ]]
                if StopButtonWidget then
                    StopButtonWidget.AreaCareType = AreaCareType
                    StopButtonWidget.AreaRideType = AreaRideType
                    StopButtonWidget.EntryButtonWidget = self.EntryButtonWidget
                    StopButtonWidget:AddToViewport(50)
                    PlayerControllers.CurrentAreaStopButtonWidget = StopButtonWidget
                    PlayerControllers.CurrentAreaEntryButtonWidget = self.EntryButtonWidget
                    PlayerControllers.CurrentAreaCareType = AreaCareType
                    PlayerControllers.CurrentAreaRideType = AreaRideType
                    --[[ output log disabled ]]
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
        --[[ output log disabled ]]
    else
        ugcprint("【PetChoice1+ShowStopButtonAfterCareStarted】错误: " .. tostring(ErrorMessage))
    end
    --[[ output log disabled ]]
    return nil
end
--- 选择指定仓库宠物，通过KHDRPC分发器同步服务端选择，并更新本地选中框。
---@param Index number 仓库宠物索引
---@return nil 无返回值
function PetChoice1:OnItemSelected(Index)
    --[[ output log disabled ]]
    local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态，用于确认本函数在客户端UI侧执行
    local bSelectionSuccess = false -- 本次宠物选择是否完成RPC发送与选中框更新
    local SelectionFailureReason = "未完成选择" -- 本次选择失败原因，用于出口日志追踪
    --[[ output log disabled ]]

    local bOk, ErrorMessage = pcall(function() -- 保护选择与选中框更新流程，确保控件或资源异常可记录
        local NormalizedIndex = tonumber(Index) -- 规范化后的仓库宠物索引
        local WarehouseData = PlayerControllers and PlayerControllers.WarehouseData or nil -- 当前玩家宠物仓库数据
        local PetData = WarehouseData and NormalizedIndex and WarehouseData[NormalizedIndex] or nil -- 当前待选择宠物数据
        --[[ output log disabled ]]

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
            --[[ output log disabled ]]
            local UnselectedIconPath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/XuanZheCongWu/XZ8.XZ8') -- 未选中框纹理完整路径
            local SelectedIconPath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/XuanZheCongWu/XZ10.XZ10') -- 选中框纹理完整路径
            local UnselectedIconTexture = UnselectedIconPath and UGCObjectUtility.LoadObject(UnselectedIconPath) or nil -- 未选中框纹理对象
            local SelectedIconTexture = SelectedIconPath and UGCObjectUtility.LoadObject(SelectedIconPath) or nil -- 选中框纹理对象
            local LastButtonImage = self["buttonimage_" .. tostring(LastSelected)] -- 上一次选中槽位的小写选中框控件
            local CurrentButtonImage = self["buttonimage_" .. tostring(NormalizedIndex)] -- 当前选中槽位的小写选中框控件
            --[[ output log disabled ]]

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
                --[[ output log disabled ]]
                UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "OnItemSelected", NormalizedIndex)
                --[[ output log disabled ]]

                LastButtonImage:SetBrushFromTexture(UnselectedIconTexture, true)
                local LastButtonBrush = LastButtonImage:GetBrush() -- 上次选中框更新纹理后的Brush
                --[[ output log disabled ]]
                if LastButtonBrush then
                    LastButtonBrush.ImageSize = { X = 221.0, Y = 221.0 }
                    LastButtonImage:SetBrush(LastButtonBrush)
                    --[[ output log disabled ]]
                else
                    ugcprint("【PetChoice1+OnItemSelected】错误: 上次选中框Brush为空，纹理已设置但无法统一尺寸")
                end

                CurrentButtonImage:SetBrushFromTexture(SelectedIconTexture, true)
                local CurrentButtonBrush = CurrentButtonImage:GetBrush() -- 当前选中框更新纹理后的Brush
                --[[ output log disabled ]]
                if CurrentButtonBrush then
                    CurrentButtonBrush.ImageSize = { X = 221.0, Y = 221.0 }
                    CurrentButtonImage:SetBrush(CurrentButtonBrush)
                    --[[ output log disabled ]]
                else
                    ugcprint("【PetChoice1+OnItemSelected】错误: 当前选中框Brush为空，纹理已设置但无法统一尺寸")
                end

                LastSelected = NormalizedIndex
                bSelectionSuccess = true
                SelectionFailureReason = ""
                --[[ output log disabled ]]
            end
        end
    end)

    ugcprint("【PetChoice1+OnItemSelected】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage) .. ", bSelectionSuccess=" .. tostring(bSelectionSuccess) .. ", SelectionFailureReason=" .. tostring(SelectionFailureReason))
    if not bOk then
        ugcprint("【PetChoice1+OnItemSelected】错误: " .. tostring(ErrorMessage))
        ugcprint("【PetChoice1+OnItemSelected】=== [选择区域宠物]完毕：异常失败 ===")
    elseif bSelectionSuccess then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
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
    --[[ output log disabled ]]
    local HasAuthority = self and self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权限状态，用于定位绑定函数运行端
    local bInitSuccess = false -- 本次Lua绑定初始化是否成功完成
    local bAlreadyInitialized = false -- 当前UI实例是否已经执行过LuaInit
    --[[ output log disabled ]]

    local bOk, ErrorMessage = pcall(function() -- 保护蓝图控件绑定流程，确保缺失控件被日志捕获
        if self.bInitDoOnce then
            bAlreadyInitialized = true
            bInitSuccess = true
            --[[ output log disabled ]]
        else
            self.bInitDoOnce = true
            --[[ output log disabled ]]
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
            --[[ output log disabled ]]
            if self.TextBox then
                self.TextBox:BindingProperty("Text", self.TextBox_Text, self)
                --[[ output log disabled ]]
            else
                --[[ output log disabled ]]
            end
            -- [Editor Generated Lua] BindingProperty End;

            -- [Editor Generated Lua] BindingEvent Begin:
            if self.TextBox and self.TextBox.OnTextCommitted then
                self.TextBox.OnTextCommitted:Add(self.TextBox_OnTextCommitted, self)
                --[[ output log disabled ]]
            elseif self.TextBox then
                ugcprint("【PetChoice1+LuaInit】错误: TextBox存在但OnTextCommitted事件无效")
            else
                --[[ output log disabled ]]
            end

            if self.Button_112 and self.Button_112.OnReleased then
                self.Button_112.OnReleased:Add(self.Button_112_OnReleased, self)
                --[[ output log disabled ]]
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
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    elseif bInitSuccess then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    else
        ugcprint("【PetChoice1+LuaInit】分支: 必需事件绑定未完成，请根据上方错误日志检查蓝图控件")
        --[[ output log disabled ]]
    end
    return nil
end
function PetChoice1:Close_OnClicked()
    if GuideTargets.Forced() then return end
    pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("PetChoice1") end)
    pcall(function() GuideTargets.CloseChoice(self) end)
    pcall(function() UIMotionKit.Release(self) end)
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
    local state = PlayerControllers and PlayerControllers.PetStateUI
    return state and state.Name or ""
end
function PetChoice1:LV_Text(ReturnValue)
    return UIUtils.PetChoiceLevelText(PlayerControllers and PlayerControllers.PetStateUI)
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
    local picked=GuideTargets.Selected(self)
    if GuideTargets.Forced() and not picked then return end
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    local bOk, ErrorMessage = pcall(function()
        if PlayerControllers then
            --[[ output log disabled ]]
            local AreaCareType = self.AreaCareType or PlayerControllers.AreaCareType or DefaultAreaCareType
            local AreaRideType = self.AreaRideType or PlayerControllers.AreaRideType or DefaultAreaRideType
            local PetActor = nil
            if picked then
                PetActor = picked
            elseif PlayerControllers.PetStateUI then
                PetActor = PlayerControllers.PetStateUI.PetActor
                --[[ output log disabled ]]
            else
                ugcprint("【PetChoice1+Button_836_OnClicked】错误: PetStateUI为空")
            end
            if PetActor then
                --[[ output log disabled ]]
                UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "ServerRPC_ApplyAreaCare", AreaCareType, AreaRideType, PetActor)
                if AreaCareType == "Play" then
                    --[[ output log disabled ]]
                    self:ShowStopButtonAfterCareStarted(AreaCareType, AreaRideType)
                else
                    --[[ output log disabled ]]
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
                pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("PetChoice1") end)
                pcall(function() GuideTargets.CloseChoice(self) end)
                pcall(function() UIMotionKit.Release(self) end)
                UGCGameSystem.SetMouseCursorShowState(false)
                UGCWidgetManagerSystem.HideWidget(self)
                UGCWidgetManagerSystem.DestroyWidget(self)
                --[[ output log disabled ]]
            else
                ugcprint("【PetChoice1+Button_836_OnClicked】错误: PetActor为空，取消护理")
            end
        else
            ugcprint("【PetChoice1+Button_836_OnClicked】错误: PlayerControllers为空，无法确认护理")
        end
    end)
    ugcprint("【PetChoice1+Button_836_OnClicked】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        --[[ output log disabled ]]
    else
        ugcprint("【PetChoice1+Button_836_OnClicked】错误: " .. tostring(ErrorMessage))
    end
    --[[ output log disabled ]]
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
    return self:Close_OnClicked()
end

-- [Editor Generated Lua] function define End;
--- 动效初始化：面板入场缓动 + 交互反馈绑定。
--- 仅做展示层反馈：BindButton 内部用事件追加（Add）而非覆盖，不影响既有点击逻辑；
--- 面板入场只改渲染属性（缩放/透明度），不触碰任何业务数据。
function PetChoice1:InitMotion()
	UIMotionKit.PlayPanelOpen(self, self)
	-- 宠物选择卡片数量较多，用循环绑定，避免重复代码
	for Index = 1, MaxPetSlotCount do
		local PetButton = self["Button_" .. tostring(Index)]
		if PetButton then
			UIMotionKit.BindButton(self, PetButton,
				{ ExtraKey = "pet" .. tostring(Index) })
		end
	end
end

--- 销毁时释放本界面动效句柄，避免控件销毁后 Tween 回调悬挂。
function PetChoice1:Destruct()
    pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("PetChoice1") end)
    GuideTargets.CloseChoice(self)
	UIMotionKit.Release(self)
end

return PetChoice1
