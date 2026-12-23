---@class PetChoice_C:UUserWidget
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
---@field TextBox UEditableTextBox
---@field WorkCount int32
--Edit Below--
local CF_FWDRPC = require("Script.Blueprint.CF_FWDRPC") -- 复用购买月卡和季卡的 TiShi 提示分发器
local UIUtils = require("Script.Common.UI.UIUtils")
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）
local PetChoice = { bInitDoOnce = false }
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具
local PetMasterConfig = require("Script.Common.PetMasterConfig") -- 全 30 宠配置与仓库 36 槽常量真源
local PetScrollButtonCount = PetMasterConfig.WAREHOUSE_SLOT_COUNT -- 宠物滚动列表中的按钮总数，对应 Button_1~Button_36
local PreciseTapTouchMethod = 1 -- EButtonTouchMethod::PreciseTap，拖动时将触摸手势交给滚动列表
--- 读取仓库条目对应宠物的行为状态。
--- WarehouseData 结构体只有 PetActor / Name / TexturePath / UI3D 四个字段，**不含 Behavior**，
--- 直接写 PetData.Behavior 会触发 Lua_GetStructPropertyValue 异常并中断后续逻辑，
--- 因此行为状态必须从宠物 Actor 的属性系统读取，且读取失败时降级为 0。
---@param PetData table|nil 仓库条目
---@return number 行为状态（0=未知或空槽位）
function PetChoice:GetPetBehavior(PetData)
    if not PetData or not PetData.PetActor then
        return 0
    end
    local ReadOk, BehaviorValue = pcall(function()
        return UGCAttributeSystem.GetGameAttributeValue(PetData.PetActor, "Behavior")
    end)
    if not ReadOk then
        return 0
    end
    return tonumber(BehaviorValue) or 0
end

local GuideTargets = require("Script.Common.Utils.TutorialMissionTracker")
function PetChoice:Construct()
    pcall(function() require("Script.Common.UI.FullScreenHudGuard").Enter("PetChoice") end)
    UIUtils.ApplyPetChoiceHeader(self)
    GuideTargets.Choice("Work", self)
    if GuideTargets.Forced() then
        self.WorkCount=1
        self.TextBox:SetText("1")
    end
	self:InitMotion()
    --[[ output log disabled ]]
    LastSelected = 1
    PlayerControllers = UGCGameSystem.GetLocalPlayerController()
    self:LuaInit();
    --[[ output log disabled ]]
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
                ugcprint("【PetChoice+Construct】错误: 设置PreciseTap失败, ButtonIndex=" .. tostring(ButtonIndex) .. ", ScrollButton=" .. tostring(ScrollButton) .. ", Error=" .. tostring(SetError))
            end
        else
            FailedButtonCount = FailedButtonCount + 1
            ugcprint("【PetChoice+Construct】错误: 宠物按钮或SetTouchMethod无效, ButtonIndex=" .. tostring(ButtonIndex) .. ", ScrollButton=" .. tostring(ScrollButton))
        end
    end
    ugcprint("【PetChoice+Construct】分支: 滚动列表触摸模式配置完成, ConfiguredButtonCount=" .. tostring(ConfiguredButtonCount) .. ", FailedButtonCount=" .. tostring(FailedButtonCount) .. ", Result=" .. tostring(FailedButtonCount == 0))
    -- 额外绑定 OnTextChanged 监听输入时变化（蓝图未自动导出此事件）
    if self.TextBox and self.TextBox.OnTextChanged then
        self.TextBox.OnTextChanged:Add(self.TextBox_OnTextChanged, self);
    end
    self.Button_836.OnClicked:Add(self.Button_836_OnClicked, self);
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    self.DisplayPetIndexMap = {}
    --[[ output log disabled ]]
    local WarehouseCount = 0
    if PlayerControllers and PlayerControllers.WarehouseData then
        WarehouseCount = #PlayerControllers.WarehouseData
        --[[ output log disabled ]]
    else
        ugcprint("【PetChoice+Construct】错误: PlayerControllers或WarehouseData为空, WarehouseCount=0")
    end
    local DisplayIndex = 1
    --[[ output log disabled ]]
    for SourceIndex = 1, WarehouseCount do
        local PetData = PlayerControllers.WarehouseData[SourceIndex]
        local PetBehavior = self:GetPetBehavior(PetData) -- 行为状态来自宠物 Actor 属性，结构体无该字段
        --[[ output log disabled ]]
        if PetData == nil then
            ugcprint("【PetChoice+Construct】错误: PetData为空，跳过当前槽位, SourceIndex=" .. tostring(SourceIndex))
        else
            local button = self["Button_" .. DisplayIndex]
            local itemage = self["Image_" .. DisplayIndex]
            --[[ output log disabled ]]
            self.DisplayPetIndexMap[DisplayIndex] = SourceIndex
            local Texture = PetData.TexturePath
            --[[ output log disabled ]]
            if type(Texture) == "string" then
                --[[ output log disabled ]]
                local FullPath = UGCGameSystem.GetUGCResourcesFullPath(Texture)
                --[[ output log disabled ]]
                if FullPath then
                    Texture = UGCObjectUtility.LoadObject(FullPath)
                    --[[ output log disabled ]]
                else
                    ugcprint("【PetChoice+Construct】错误: FullPath为空, SourceIndex=" .. tostring(SourceIndex) .. ", TexturePath=" .. tostring(Texture))
                end
                if not Texture then
                    ugcprint("【PetChoice+Construct】警告: 无法加载纹理，SourceIndex=" .. tostring(SourceIndex))
                else
                    --[[ output log disabled ]]
                end
            elseif type(Texture) ~= "userdata" then
                --[[ output log disabled ]]
                Texture = nil
            else
                --[[ output log disabled ]]
            end
            if itemage and Texture then
                itemage:SetBrushFromTexture(Texture, true)
                --[[ output log disabled ]]
            elseif itemage then
                --[[ output log disabled ]]
            else
                ugcprint("【PetChoice+Construct】错误: itemage为空, DisplayIndex=" .. tostring(DisplayIndex))
            end
            if button then
                local BoundDisplayIndex = DisplayIndex
                local BoundSourceIndex = SourceIndex
                button.OnClicked:Add(function()
                    --[[ output log disabled ]]
                    if not GuideTargets.Pick(self, BoundSourceIndex, BoundDisplayIndex) then return end
                    self:OnItemSelected(BoundSourceIndex, BoundDisplayIndex)
                end)
                --[[ output log disabled ]]
            else
                ugcprint("【PetChoice+Construct】错误: button为空，无法绑定, DisplayIndex=" .. tostring(DisplayIndex))
            end
            if DisplayIndex == 1 and not GuideTargets.Forced() then
                --[[ output log disabled ]]
                self:OnItemSelected(SourceIndex, DisplayIndex)
            else
                --[[ output log disabled ]]
            end
            DisplayIndex = DisplayIndex + 1
            --[[ output log disabled ]]
        end
    end
    local EmptyStartIndex = DisplayIndex
    --[[ output log disabled ]]
    for i = EmptyStartIndex, PetScrollButtonCount do
        local itemage = self["Image_" .. i]
        --[[ output log disabled ]]
        local TexturePath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/TouMingDi.TouMingDi')
        --[[ output log disabled ]]
        if TexturePath then
            --[[ output log disabled ]]
        else
            ugcprint("【PetChoice+Construct】错误: 透明纹理路径不存在，索引=" .. tostring(i))
        end
        local Texture = UGCObjectUtility.LoadObject(TexturePath)
        --[[ output log disabled ]]
        if Texture then
            --[[ output log disabled ]]
        else
            ugcprint("【PetChoice+Construct】错误: 无法加载透明纹理: " .. tostring(TexturePath))
        end
        if itemage and Texture then
            itemage:SetBrushFromTexture(Texture, true)
            --[[ output log disabled ]]
        elseif itemage then
            --[[ output log disabled ]]
        else
            ugcprint("【PetChoice+Construct】错误: itemage为空, Index=" .. tostring(i))
        end
    end
    --[[ output log disabled ]]
end
function PetChoice:OnItemSelected(Index, DisplayIndex)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    local SelectDisplayIndex = DisplayIndex or Index
    --[[ output log disabled ]]
    -- 1. 调用RPC
    --[[ output log disabled ]]
    if not PlayerControllers then
        ugcprint("【PetChoice+OnItemSelected】错误: PlayerControllers为nil")
        return
    end
    local PetData = PlayerControllers.WarehouseData and PlayerControllers.WarehouseData[Index]
    local PetBehavior = self:GetPetBehavior(PetData) -- 行为状态来自宠物 Actor 属性，结构体无该字段
    --[[ output log disabled ]]
    if PetData == nil then
        ugcprint("【PetChoice+OnItemSelected】错误: PetData为空，阻止选择, Index=" .. tostring(Index))
        --[[ output log disabled ]]
        return
    elseif PetBehavior == 3 then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "OnItemSelected", Index)
    --[[ output log disabled ]]
    -- 2. 获取宠物纹理路径
    --[[ output log disabled ]]
    local IconPath2 = UGCGameSystem.GetUGCResourcesFullPath('TuPian/XuanZheCongWu/XZ8.XZ8')
    if not IconPath2 then
        ugcprint("[PetChoice] 错误: 默认图标路径无效")
        return
    end
    local Texture2 = UGCObjectUtility.LoadObject(IconPath2)
    if not Texture2 then
        ugcprint("[PetChoice] 错误: 无法加载默认图标")
        return
    end
    --[[ output log disabled ]]
    -- 6. 设置上次选中按钮图标
    --[[ output log disabled ]]
    local lastButtonImage = self["ButtonImage_" .. LastSelected]
    if not lastButtonImage then
        ugcprint("[PetChoice] 错误: ButtonImage_" .. tostring(LastSelected) .. "不存在")
        return
    end
    self["ButtonImage_" .. LastSelected]:SetBrushFromTexture(Texture2, true)
    local brush = self["ButtonImage_" .. LastSelected]:GetBrush()
    if brush then
        brush.ImageSize = { X = 221.0, Y = 221.0 }
        self["ButtonImage_" .. LastSelected]:SetBrush(brush)
    end
    --[[ output log disabled ]]
    -- 7. 更新LastSelected
    --[[ output log disabled ]]
    LastSelected = SelectDisplayIndex
    -- 8. 加载选中图标
    --[[ output log disabled ]]
    local IconPath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/XuanZheCongWu/XZ10.XZ10')
    if not IconPath then
        ugcprint("[PetChoice] 错误: 选中图标路径无效")
        return
    end
    local Texture = UGCObjectUtility.LoadObject(IconPath)
    if not Texture then
        ugcprint("[PetChoice] 错误: 无法加载选中图标")
        return
    end
    --[[ output log disabled ]]
    -- 9. 设置当前选中按钮图标
    local currentButtonImage = self["ButtonImage_" .. SelectDisplayIndex]
    if not currentButtonImage then
        ugcprint("[PetChoice] 错误: ButtonImage_" .. tostring(SelectDisplayIndex) .. "不存在")
        return
    end
    -- 设置纹理并指定大小为221x221（直接设置Brush的ImageSize）
    self["ButtonImage_" .. SelectDisplayIndex]:SetBrushFromTexture(Texture, true)
    local brush = self["ButtonImage_" .. SelectDisplayIndex]:GetBrush()
    if brush then
        brush.ImageSize = { X = 221.0, Y = 221.0 }
        self["ButtonImage_" .. SelectDisplayIndex]:SetBrush(brush)
    end
    --[[ output log disabled ]]
end
-- [Editor Generated Lua] function define Begin:
function PetChoice:LuaInit()
    if self.bInitDoOnce then
        return;
    end
    self.bInitDoOnce = true;
    -- [Editor Generated Lua] BindingProperty Begin:
    self.Image_283:BindingProperty("Brush", self.Image_283_Brush, self);
    self.Name:BindingProperty("Text", self.Name_Text, self);
    self.LV:BindingProperty("Text", self.LV_Text, self);
    self.Size:BindingProperty("Text", self.Size_Text, self);
    self.HP:BindingProperty("Text", self.HP_Text, self);
    self.HPTiao:BindingProperty("Percent", self.HPTiao_Percent, self);
    self.Mood:BindingProperty("Text", self.Mood_Text, self);
    self.MoodTiao:BindingProperty("Percent", self.MoodTiao_Percent, self);
    self.Hunge:BindingProperty("Text", self.Hunge_Text, self);
    self.HungeTiao:BindingProperty("Percent", self.HungeTiao_Percent, self);
    self.Clean:BindingProperty("Text", self.Clean_Text, self);
    self.CleanTiao:BindingProperty("Percent", self.CleanTiao_Percent, self);
    self.TextBox:BindingProperty("Text", self.TextBox_Text, self);
    -- [Editor Generated Lua] BindingProperty End;
    -- [Editor Generated Lua] BindingEvent Begin:
    self.TextBox.OnTextCommitted:Add(self.TextBox_OnTextCommitted, self);
    self.Button_112.OnReleased:Add(self.Button_112_OnReleased, self);
	-- [Editor Generated Lua] BindingEvent End;
end
function PetChoice:Close_OnClicked()
    if GuideTargets.Forced() then return end
    pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("PetChoice") end)
    UGCGameSystem.SetMouseCursorShowState(false)
    UGCWidgetManagerSystem.HideWidget(self)
    UGCWidgetManagerSystem.DestroyWidget(self)
    return nil;
end
function PetChoice:Image_283_Brush(ReturnValue)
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
            LimitedLog.Print(self, "Image_283_Brush_LoadFailed", "[PetChoice] 警告: 无法加载宠物图标: " .. tostring(TextureData))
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
function PetChoice:Name_Text(ReturnValue)
    local state = PlayerControllers and PlayerControllers.PetStateUI
    return state and state.Name or ""
end
function PetChoice:LV_Text(ReturnValue)
    return UIUtils.PetChoiceLevelText(PlayerControllers and PlayerControllers.PetStateUI)
end
function PetChoice:Size_Text(ReturnValue)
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
function PetChoice:GetOwnerPetMaxAdd(attrName)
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
function PetChoice:HP_Text(ReturnValue)
    local hp = PlayerControllers.PetStateUI.HP or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetHealthMaxAdd")
    local maxValue = maxAdd
    return string.format("%.2f", hp) .. "/" .. tostring(math.floor(maxValue))
end
-- HP进度条
function PetChoice:HPTiao_Percent(ReturnValue)
    local hp = PlayerControllers.PetStateUI.HP or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetHealthMaxAdd")
    local maxValue = maxAdd
    if maxValue <= 0 then return 0 end
    return hp / maxValue
end
-- 心情文本：当前值/最大值
function PetChoice:Mood_Text(ReturnValue)
    local mood = PlayerControllers.PetStateUI.Mood or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetMoodMaxAdd")
    local maxValue = maxAdd
    return string.format("%.2f", mood) .. "/" .. tostring(math.floor(maxValue))
end
-- 心情进度条
function PetChoice:MoodTiao_Percent(ReturnValue)
    local mood = PlayerControllers.PetStateUI.Mood or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetMoodMaxAdd")
    local maxValue = maxAdd
    if maxValue <= 0 then return 0 end
    return mood / maxValue
end
-- 饱食度文本：当前值/最大值
function PetChoice:Hunge_Text(ReturnValue)
    local hunger = PlayerControllers.PetStateUI.Hunger or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetHungerMaxAdd")
    local maxValue = maxAdd
    return string.format("%.2f", hunger) .. "/" .. tostring(math.floor(maxValue))
end
-- 饱食度进度条
function PetChoice:HungeTiao_Percent(ReturnValue)
    local hunger = PlayerControllers.PetStateUI.Hunger or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetHungerMaxAdd")
    local maxValue = maxAdd
    if maxValue <= 0 then return 0 end
    return hunger / maxValue
end
-- 清洁度文本：当前值/最大值
function PetChoice:Clean_Text(ReturnValue)
    local clean = PlayerControllers.PetStateUI.Clean or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetCleanMaxAdd")
    local maxValue = maxAdd
    return string.format("%.2f", clean) .. "/" .. tostring(math.floor(maxValue))
end
-- 清洁度进度条
function PetChoice:CleanTiao_Percent(ReturnValue)
    local clean = PlayerControllers.PetStateUI.Clean or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetCleanMaxAdd")
    local maxValue = maxAdd
    if maxValue <= 0 then return 0 end
    return clean / maxValue
end
--- 打工按钮点击：校验正整数和玩家打工次数上限后发起服务端RPC。
--- @return nil 无返回值
function PetChoice:Button_836_OnClicked()
    local picked=GuideTargets.Selected(self)
    if GuideTargets.Forced() and not picked then return end
    --[[ output log disabled ]]
    local inputText = tostring(self.WorkCount or "") -- 输入框提交的原始打工次数
    local workCount = tonumber(inputText) -- 转换后的打工次数
    local playerPawn = PlayerControllers and UGCGameSystem.GetPlayerPawnByPlayerController(PlayerControllers) -- 当前玩家Pawn
    local workMaxCount = playerPawn and tonumber(UGCAttributeSystem.GetGameAttributeValue(playerPawn, "WorkMaxCount")) or 0 -- 玩家属性中的打工次数上限
    --[[ output log disabled ]]
    if not PlayerControllers or not playerPawn or not (picked or (PlayerControllers.PetStateUI and PlayerControllers.PetStateUI.PetActor)) then
        ugcprint("【PetChoice+Button_836_OnClicked】错误: 玩家或选中宠物数据无效，无法提交打工")
        --[[ output log disabled ]]
    elseif not workCount or workCount <= 0 or workCount ~= math.floor(workCount) or not string.match(inputText, "^%d+$") then
        --[[ output log disabled ]]
        CF_FWDRPC("ClientShowTiShi", PlayerControllers, "请输入整数。")
        --[[ output log disabled ]]
    elseif workCount > workMaxCount then
        --[[ output log disabled ]]
        CF_FWDRPC("ClientShowTiShi", PlayerControllers, "目前打工次数可设置为1~" .. tostring(workMaxCount))
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
        UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "StartWork", PlayerControllers.WorkArea,
            workCount, picked or PlayerControllers.PetStateUI.PetActor)
        --[[ output log disabled ]]
    end
end
function PetChoice:Slider_87_Value(ReturnValue)
    return 0;
end
function PetChoice:TextBox_OnTextChanged(Text)
    --[[ output log disabled ]]
end

function PetChoice:TextBox_OnTextCommitted(Text, CommitMethod)
    --[[ output log disabled ]]
    self.WorkCount = Text;
    self.TextBox:SetText(self.WorkCount);
    return nil;
end
function PetChoice:TextBox_Text(ReturnValue)
    return "";
end
function PetChoice:Button_112_OnReleased()
    if GuideTargets.Forced() then return end
    UGCWidgetManagerSystem.HideWidget(self)
    UGCWidgetManagerSystem.DestroyWidget(self)
	return nil;
end

-- [Editor Generated Lua] function define End;
--- 动效初始化：面板入场缓动 + 交互反馈绑定。
--- 仅做展示层反馈：BindButton 内部用事件追加（Add）而非覆盖，不影响既有点击逻辑；
--- 面板入场只改渲染属性（缩放/透明度），不触碰任何业务数据。
function PetChoice:InitMotion()
	UIMotionKit.PlayPanelOpen(self, self)
	-- 宠物选择卡片数量较多，用循环绑定，避免重复代码
	for Index = 1, PetScrollButtonCount do
		local PetButton = self["Button_" .. tostring(Index)]
		if PetButton then
			UIMotionKit.BindButton(self, PetButton,
				{ ExtraKey = "pet" .. tostring(Index) })
		end
	end
end

--- 销毁时释放本界面动效句柄，避免控件销毁后 Tween 回调悬挂。
function PetChoice:Destruct()
    pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("PetChoice") end)
    GuideTargets.CloseChoice(self)
	UIMotionKit.Release(self)
end

return PetChoice
