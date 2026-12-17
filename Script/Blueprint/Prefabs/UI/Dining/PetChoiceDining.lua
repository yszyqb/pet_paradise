---@class PetChoiceDining_C:UUserWidget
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
local PetChoiceDining = { bInitDoOnce = false } -- 区域宠物选择UI脚本对象，用于选择宠物并确认执行喂食、清洗或娱乐效果
local UIUtils = require("Script.Common.UI.UIUtils")
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）
local LastSelected = 1 -- 当前选中的宠物槽位索引，默认选择第1个槽位
local PlayerControllers = nil -- 本地玩家控制器缓存，用于读取宠物仓库数据与发起服务端RPC
local DefaultAreaCareType = "Feed" -- 默认区域护理类型，未传入上下文时按喂食处理
local DefaultAreaRideType = "" -- 默认游乐设施类型，非娱乐区为空
local StopButtonUIPath = 'Asset/Blueprint/Prefabs/UI/AN_TZ.AN_TZ_C' -- 停止按钮UI资源路径，用于护理行为中显示停止按钮
local PetMasterConfig = require("Script.Common.PetMasterConfig") -- 全 30 宠配置与仓库 36 槽常量真源
local MaxPetSlotCount = PetMasterConfig.WAREHOUSE_SLOT_COUNT -- 36 槽上限
local GuideTargets = require("Script.Common.Utils.TutorialMissionTracker")
function PetChoiceDining:Construct()
    UIUtils.ApplyPetChoiceHeader(self)
    GuideTargets.Choice("Feed", self)
	self:InitMotion()
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    LastSelected = 1
    self.AreaCareType = self.AreaCareType or DefaultAreaCareType
    self.AreaRideType = self.AreaRideType or DefaultAreaRideType
    self:LuaInit();
    --[[ output log disabled ]]
    self.Button_836.OnClicked:Add(self.Button_836_OnClicked, self);
    --[[ output log disabled ]]
    PlayerControllers = UGCGameSystem.GetLocalPlayerController()
    --[[ output log disabled ]]
    if PlayerControllers then
        --[[ output log disabled ]]
        if not GuideTargets.Forced() then UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "OnItemSelected", 1) end
    else
        ugcprint("【PetChoiceDining+Construct】错误: PlayerControllers为空，无法默认选中宠物")
    end
    local IconPath2 = UGCGameSystem.GetUGCResourcesFullPath(GuideTargets.Forced() and 'TuPian/XuanZheCongWu/XZ8.XZ8' or 'TuPian/XuanZheCongWu/XZ10.XZ10')
    local Texture2 = UGCObjectUtility.LoadObject(IconPath2)
    --[[ output log disabled ]]
    if self["ButtonImage_" .. 1] and Texture2 then
        --[[ output log disabled ]]
        self["ButtonImage_" .. 1]:SetBrushFromTexture(Texture2, true)
        local brush = self["ButtonImage_" .. 1]:GetBrush()
        if brush then
            brush.ImageSize = { X = 221.0, Y = 221.0 }
            self["ButtonImage_" .. 1]:SetBrush(brush)
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
    else
        ugcprint("【PetChoiceDining+Construct】错误: ButtonImage_1或Texture2为空")
    end
    local WarehouseCount = 0
    if PlayerControllers and PlayerControllers.WarehouseData then
        WarehouseCount = #PlayerControllers.WarehouseData
        --[[ output log disabled ]]
    else
        ugcprint("【PetChoiceDining+Construct】错误: WarehouseData无效, WarehouseCount=0")
    end
    local visibleCount = math.min(WarehouseCount, MaxPetSlotCount)
    for i = 1, visibleCount do
        local button = self["Button_" .. i]
        local itemage = self["Image_" .. i]
        --[[ output log disabled ]]
        if PlayerControllers.WarehouseData and PlayerControllers.WarehouseData[i] then
            --[[ output log disabled ]]
        else
            ugcprint("【PetChoiceDining+Construct】错误: WarehouseData槽位无效, Index=" .. tostring(i))
        end
        local Texture = PlayerControllers.WarehouseData[i].TexturePath
        if type(Texture) == "string" then
            --[[ output log disabled ]]
            local FullPath = UGCGameSystem.GetUGCResourcesFullPath(Texture)
            if FullPath then
                --[[ output log disabled ]]
                Texture = UGCObjectUtility.LoadObject(FullPath)
            else
                ugcprint("【PetChoiceDining+Construct】错误: FullPath为空, Texture=" .. tostring(Texture))
            end
            if not Texture then
                ugcprint("【PetChoiceDining+Construct】错误: 无法加载纹理，索引=" .. tostring(i) .. ", path=" .. tostring(Texture))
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
        elseif not itemage then
            ugcprint("【PetChoiceDining+Construct】错误: itemage为nil, Index=" .. tostring(i))
        else
            --[[ output log disabled ]]
        end
        if button then
            button.OnClicked:Add(function()
                if not GuideTargets.Pick(self, i, i) then return end
                    self:OnItemSelected(i)
            end)
            --[[ output log disabled ]]
        else
            ugcprint("【PetChoiceDining+Construct】错误: button为空，无法绑定, Index=" .. tostring(i))
        end
    end
    local i = visibleCount + 1
    for i = i, MaxPetSlotCount do
        local itemage = self["Image_" .. i]
        --[[ output log disabled ]]
        local TexturePath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/TouMingDi.TouMingDi')
        if not TexturePath then
            ugcprint("【PetChoiceDining+Construct】错误: 透明纹理路径不存在，索引=" .. tostring(i))
        else
            --[[ output log disabled ]]
        end
        local Texture = UGCObjectUtility.LoadObject(TexturePath)
        if not Texture then
            ugcprint("【PetChoiceDining+Construct】错误: 无法加载纹理: " .. tostring(TexturePath))
        else
            --[[ output log disabled ]]
        end
        if itemage and Texture then
            itemage:SetBrushFromTexture(Texture, true)
            --[[ output log disabled ]]
        elseif itemage then
            --[[ output log disabled ]]
        else
            ugcprint("【PetChoiceDining+Construct】错误: itemage为nil, Index=" .. tostring(i))
        end
    end
    --[[ output log disabled ]]
    return nil
end

--- 护理开始后隐藏入口按钮并显示停止按钮UI。
---@param AreaCareType string 区域护理类型
---@param AreaRideType string 区域游乐类型
---@return nil 无返回值
function PetChoiceDining:ShowStopButtonAfterCareStarted(AreaCareType, AreaRideType)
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
                    ugcprint("【PetChoiceDining+ShowStopButtonAfterCareStarted】错误: 停止按钮UI创建失败")
                end
            else
                ugcprint("【PetChoiceDining+ShowStopButtonAfterCareStarted】错误: 停止按钮UI类加载失败")
            end
        else
            ugcprint("【PetChoiceDining+ShowStopButtonAfterCareStarted】错误: PlayerControllers为空，无法创建停止按钮UI")
        end
    end)
    ugcprint("【PetChoiceDining+ShowStopButtonAfterCareStarted】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        --[[ output log disabled ]]
    else
        ugcprint("【PetChoiceDining+ShowStopButtonAfterCareStarted】错误: " .. tostring(ErrorMessage))
    end
    --[[ output log disabled ]]
    return nil
end
function PetChoiceDining:OnItemSelected(Index)
    --[[ output log disabled ]]
    -- 1. 调用RPC
    --[[ output log disabled ]]
    if not PlayerControllers then
        ugcprint("[PetChoiceDining] 错误: PlayerControllers为nil")
        return
    end
    UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "OnItemSelected", Index)
    --[[ output log disabled ]]
    -- 2. 获取宠物纹理路径
    --[[ output log disabled ]]
    local IconPath2 = UGCGameSystem.GetUGCResourcesFullPath('TuPian/XuanZheCongWu/XZ8.XZ8')
    if not IconPath2 then
        ugcprint("[PetChoiceDining] 错误: 默认图标路径无效")
        return
    end
    local Texture2 = UGCObjectUtility.LoadObject(IconPath2)
    if not Texture2 then
        ugcprint("[PetChoiceDining] 错误: 无法加载默认图标")
        return
    end
    --[[ output log disabled ]]
    -- 6. 设置上次选中按钮图标
    --[[ output log disabled ]]
    local lastButtonImage = self["ButtonImage_" .. LastSelected]
    if not lastButtonImage then
        ugcprint("[PetChoiceDining] 错误: ButtonImage_" .. tostring(LastSelected) .. "不存在")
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
    LastSelected = Index
    -- 8. 加载选中图标
    --[[ output log disabled ]]
    local IconPath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/XuanZheCongWu/XZ10.XZ10')
    if not IconPath then
        ugcprint("[PetChoiceDining] 错误: 选中图标路径无效")
        return
    end
    local Texture = UGCObjectUtility.LoadObject(IconPath)
    if not Texture then
        ugcprint("[PetChoiceDining] 错误: 无法加载选中图标")
        return
    end
    --[[ output log disabled ]]
    -- 9. 设置当前选中按钮图标
    local currentButtonImage = self["ButtonImage_" .. Index]
    if not currentButtonImage then
        ugcprint("[PetChoiceDining] 错误: ButtonImage_" .. tostring(Index) .. "不存在")
        return
    end
    -- 设置纹理并指定大小为221x221（直接设置Brush的ImageSize）
    self["ButtonImage_" .. Index]:SetBrushFromTexture(Texture, true)
    local brush = self["ButtonImage_" .. Index]:GetBrush()
    if brush then
        brush.ImageSize = { X = 221.0, Y = 221.0 }
        self["ButtonImage_" .. Index]:SetBrush(brush)
    end
end
-- [Editor Generated Lua] function define Begin:
function PetChoiceDining:LuaInit()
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
function PetChoiceDining:Close_OnClicked()
    if GuideTargets.Forced() then return end
    UGCGameSystem.SetMouseCursorShowState(false)
    UGCWidgetManagerSystem.HideWidget(self)
    UGCWidgetManagerSystem.DestroyWidget(self)
    return nil;
end
function PetChoiceDining:Image_283_Brush(ReturnValue)
    local TextureData = PlayerControllers.PetStateUI.TexturePath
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
            ugcprint("[PetChoiceDining] 警告: 无法加载宠物图标: " .. tostring(TextureData))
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
function PetChoiceDining:Name_Text(ReturnValue)
    local state = PlayerControllers and PlayerControllers.PetStateUI
    return state and state.Name or ""
end
function PetChoiceDining:LV_Text(ReturnValue)
    return UIUtils.PetChoiceLevelText(PlayerControllers and PlayerControllers.PetStateUI)
end
function PetChoiceDining:Size_Text(ReturnValue)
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
-- 获取宠物拥有者玩家的属性上限加成值
---@param attrName string 玩家属性名称（如 PetHealthMaxAdd）
---@return number 加成值（默认0）
function PetChoiceDining:GetOwnerPetMaxAdd(attrName)
    local petActor = PlayerControllers.PetStateUI.PetActor
    if not petActor then
        return 0
    end
    local owner = UGCActorComponentUtility.GetOwner(petActor)
    if not owner then
        return 0
    end
    local ok, result = pcall(function()
        return UGCAttributeSystem.GetGameAttributeValue(owner, attrName)
    end)
    if ok and result ~= nil then
        return result
    end
    return 0
end

-- HP文本：当前值/最大值
function PetChoiceDining:HP_Text(ReturnValue)
    local hp = PlayerControllers.PetStateUI.HP or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetHealthMaxAdd")
    local maxValue = maxAdd
    return string.format("%.2f", hp) .. "/" .. tostring(math.floor(maxValue))
end
-- HP进度条
function PetChoiceDining:HPTiao_Percent(ReturnValue)
    local hp = PlayerControllers.PetStateUI.HP or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetHealthMaxAdd")
    local maxValue = maxAdd
    if maxValue <= 0 then return 0 end
    return hp / maxValue
end
-- 心情文本：当前值/最大值
function PetChoiceDining:Mood_Text(ReturnValue)
    local mood = PlayerControllers.PetStateUI.Mood or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetMoodMaxAdd")
    local maxValue = maxAdd
    return string.format("%.2f", mood) .. "/" .. tostring(math.floor(maxValue))
end
-- 心情进度条
function PetChoiceDining:MoodTiao_Percent(ReturnValue)
    local mood = PlayerControllers.PetStateUI.Mood or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetMoodMaxAdd")
    local maxValue = maxAdd
    if maxValue <= 0 then return 0 end
    return mood / maxValue
end
-- 饱食度文本：当前值/最大值
function PetChoiceDining:Hunge_Text(ReturnValue)
    local hunger = PlayerControllers.PetStateUI.Hunger or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetHungerMaxAdd")
    local maxValue = maxAdd
    return string.format("%.2f", hunger) .. "/" .. tostring(math.floor(maxValue))
end
-- 饱食度进度条
function PetChoiceDining:HungeTiao_Percent(ReturnValue)
    local hunger = PlayerControllers.PetStateUI.Hunger or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetHungerMaxAdd")
    local maxValue = maxAdd
    if maxValue <= 0 then return 0 end
    return hunger / maxValue
end
-- 清洁度文本：当前值/最大值
function PetChoiceDining:Clean_Text(ReturnValue)
    local clean = PlayerControllers.PetStateUI.Clean or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetCleanMaxAdd")
    local maxValue = maxAdd
    return string.format("%.2f", clean) .. "/" .. tostring(math.floor(maxValue))
end
-- 清洁度进度条
function PetChoiceDining:CleanTiao_Percent(ReturnValue)
    local clean = PlayerControllers.PetStateUI.Clean or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetCleanMaxAdd")
    local maxValue = maxAdd
    if maxValue <= 0 then return 0 end
    return clean / maxValue
end
--- 点击确认按钮后对当前选择宠物执行区域护理效果。
---@return nil 无返回值
function PetChoiceDining:Button_836_OnClicked()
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
                ugcprint("【PetChoiceDining+Button_836_OnClicked】错误: PetStateUI为空")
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
                        ugcprint("【PetChoiceDining+Button_836_OnClicked】数据: EntryButtonHideOk=" .. tostring(hideOk) .. ", EntryButtonHideError=" .. tostring(hideError))
                    else
                        ugcprint("【PetChoiceDining+Button_836_OnClicked】错误: EntryButtonWidget为空，自动完成后无法恢复入口按钮")
                    end
                end
                UGCGameSystem.SetMouseCursorShowState(false)
                UGCWidgetManagerSystem.HideWidget(self)
                UGCWidgetManagerSystem.DestroyWidget(self)
                --[[ output log disabled ]]
            else
                ugcprint("【PetChoiceDining+Button_836_OnClicked】错误: PetActor为空，取消护理")
            end
        else
            ugcprint("【PetChoiceDining+Button_836_OnClicked】错误: PlayerControllers为空，无法确认护理")
        end
    end)
    ugcprint("【PetChoiceDining+Button_836_OnClicked】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        --[[ output log disabled ]]
    else
        ugcprint("【PetChoiceDining+Button_836_OnClicked】错误: " .. tostring(ErrorMessage))
    end
    --[[ output log disabled ]]
    return nil
end
function PetChoiceDining:Slider_87_Value(ReturnValue)
    return 0;
end
function PetChoiceDining:TextBox_OnTextCommitted(Text, CommitMethod)
    self.WorkCount = Text;
    self.TextBox:SetText(self.WorkCount);
    return nil;
end
function PetChoiceDining:TextBox_Text(ReturnValue)
    return "";
end
function PetChoiceDining:Button_112_OnReleased()
    if GuideTargets.Forced() then return end
    UGCWidgetManagerSystem.HideWidget(self)
    UGCWidgetManagerSystem.DestroyWidget(self)
	return nil;
end

-- [Editor Generated Lua] function define End;
--- 动效初始化：面板入场缓动 + 交互反馈绑定。
--- 仅做展示层反馈：BindButton 内部用事件追加（Add）而非覆盖，不影响既有点击逻辑；
--- 面板入场只改渲染属性（缩放/透明度），不触碰任何业务数据。
function PetChoiceDining:InitMotion()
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
function PetChoiceDining:Destruct()
    GuideTargets.CloseChoice(self)
	UIMotionKit.Release(self)
end

return PetChoiceDining
