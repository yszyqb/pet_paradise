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
local LastSelected = 1 -- 当前选中的宠物槽位索引，默认选择第1个槽位
local PlayerControllers = nil -- 本地玩家控制器缓存，用于读取宠物仓库数据与发起服务端RPC
local DefaultAreaCareType = "Feed" -- 默认区域护理类型，未传入上下文时按喂食处理
local DefaultAreaRideType = "" -- 默认游乐设施类型，非娱乐区为空
local StopButtonUIPath = 'Asset/Blueprint/Prefabs/UI/AN_TZ.AN_TZ_C' -- 停止按钮UI资源路径，用于护理行为中显示停止按钮
function PetChoiceDining:Construct()
    ugcprint("【PetChoiceDining+Construct】=== 开始[初始化区域宠物选择UI] ===")
    ugcprint("【PetChoiceDining+Construct】数据: self=" .. tostring(self) .. ", AreaCareType=" .. tostring(self.AreaCareType) .. ", AreaRideType=" .. tostring(self.AreaRideType))
    LastSelected = 1
    self.AreaCareType = self.AreaCareType or DefaultAreaCareType
    self.AreaRideType = self.AreaRideType or DefaultAreaRideType
    self:LuaInit();
    ugcprint("【PetChoiceDining+Construct】数据: LuaInit调用完成, LastSelected=" .. tostring(LastSelected))
    self.Button_836.OnClicked:Add(self.Button_836_OnClicked, self);
    ugcprint("【PetChoiceDining+Construct】数据: Button_836点击事件绑定完成")
    PlayerControllers = UGCGameSystem.GetLocalPlayerController()
    ugcprint("【PetChoiceDining+Construct】数据: PlayerControllers=" .. tostring(PlayerControllers))
    if PlayerControllers then
        ugcprint("【PetChoiceDining+Construct】分支: PlayerControllers有效，调用默认选中RPC")
        UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "OnItemSelected", 1)
    else
        ugcprint("【PetChoiceDining+Construct】错误: PlayerControllers为空，无法默认选中宠物")
    end
    local IconPath2 = UGCGameSystem.GetUGCResourcesFullPath('TuPian/XuanZheCongWu/XZ10.XZ10')
    local Texture2 = UGCObjectUtility.LoadObject(IconPath2)
    ugcprint("【PetChoiceDining+Construct】数据: IconPath2=" .. tostring(IconPath2) .. ", Texture2=" .. tostring(Texture2))
    if self["ButtonImage_" .. 1] and Texture2 then
        ugcprint("【PetChoiceDining+Construct】分支: 默认选中图标可用，开始设置")
        self["ButtonImage_" .. 1]:SetBrushFromTexture(Texture2, true)
        local brush = self["ButtonImage_" .. 1]:GetBrush()
        if brush then
            brush.ImageSize = { X = 221.0, Y = 221.0 }
            self["ButtonImage_" .. 1]:SetBrush(brush)
            ugcprint("【PetChoiceDining+Construct】分支: 默认选中图标尺寸设置完成")
        else
            ugcprint("【PetChoiceDining+Construct】分支: 默认选中图标Brush为空")
        end
    else
        ugcprint("【PetChoiceDining+Construct】错误: ButtonImage_1或Texture2为空")
    end
    local WarehouseCount = 0
    if PlayerControllers and PlayerControllers.WarehouseData then
        WarehouseCount = #PlayerControllers.WarehouseData
        ugcprint("【PetChoiceDining+Construct】分支: WarehouseData有效, WarehouseCount=" .. tostring(WarehouseCount))
    else
        ugcprint("【PetChoiceDining+Construct】错误: WarehouseData无效, WarehouseCount=0")
    end
    for i = 1, WarehouseCount do
        local button = self["Button_" .. i]
        local itemage = self["Image_" .. i]
        ugcprint("【PetChoiceDining+Construct】数据: 遍历宠物槽位, Index=" .. tostring(i) .. ", button=" .. tostring(button) .. ", itemage=" .. tostring(itemage))
        if PlayerControllers.WarehouseData and PlayerControllers.WarehouseData[i] then
            ugcprint("【PetChoiceDining+Construct】分支: WarehouseData槽位有效")
        else
            ugcprint("【PetChoiceDining+Construct】错误: WarehouseData槽位无效, Index=" .. tostring(i))
        end
        local Texture = PlayerControllers.WarehouseData[i].TexturePath
        if type(Texture) == "string" then
            ugcprint("【PetChoiceDining+Construct】分支: Texture为字符串路径, Texture=" .. tostring(Texture))
            local FullPath = UGCGameSystem.GetUGCResourcesFullPath(Texture)
            if FullPath then
                ugcprint("【PetChoiceDining+Construct】分支: FullPath有效, FullPath=" .. tostring(FullPath))
                Texture = UGCObjectUtility.LoadObject(FullPath)
            else
                ugcprint("【PetChoiceDining+Construct】错误: FullPath为空, Texture=" .. tostring(Texture))
            end
            if not Texture then
                ugcprint("【PetChoiceDining+Construct】错误: 无法加载纹理，索引=" .. tostring(i) .. ", path=" .. tostring(Texture))
            else
                ugcprint("【PetChoiceDining+Construct】分支: 纹理加载成功, Texture=" .. tostring(Texture))
            end
        elseif type(Texture) ~= "userdata" then
            ugcprint("【PetChoiceDining+Construct】分支: Texture类型无效，置空跳过, TextureType=" .. tostring(type(Texture)))
            Texture = nil
        else
            ugcprint("【PetChoiceDining+Construct】分支: Texture已是UObject")
        end
        if itemage and Texture then
            itemage:SetBrushFromTexture(Texture, true)
            ugcprint("【PetChoiceDining+Construct】分支: 宠物槽位图片设置成功, Index=" .. tostring(i))
        elseif not itemage then
            ugcprint("【PetChoiceDining+Construct】错误: itemage为nil, Index=" .. tostring(i))
        else
            ugcprint("【PetChoiceDining+Construct】分支: Texture为空，跳过图片设置, Index=" .. tostring(i))
        end
        if button then
            button.OnClicked:Add(function()
                self:OnItemSelected(i)
            end)
            ugcprint("【PetChoiceDining+Construct】分支: 槽位按钮绑定成功, Index=" .. tostring(i))
        else
            ugcprint("【PetChoiceDining+Construct】错误: button为空，无法绑定, Index=" .. tostring(i))
        end
    end
    local i = WarehouseCount + 1
    for i = i, 28 do
        local itemage = self["Image_" .. i]
        ugcprint("【PetChoiceDining+Construct】数据: 空槽位填充, Index=" .. tostring(i) .. ", itemage=" .. tostring(itemage))
        local TexturePath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/TouMingDi.TouMingDi')
        if not TexturePath then
            ugcprint("【PetChoiceDining+Construct】错误: 透明纹理路径不存在，索引=" .. tostring(i))
        else
            ugcprint("【PetChoiceDining+Construct】分支: 透明纹理路径有效, TexturePath=" .. tostring(TexturePath))
        end
        local Texture = UGCObjectUtility.LoadObject(TexturePath)
        if not Texture then
            ugcprint("【PetChoiceDining+Construct】错误: 无法加载纹理: " .. tostring(TexturePath))
        else
            ugcprint("【PetChoiceDining+Construct】分支: 透明纹理加载成功")
        end
        if itemage and Texture then
            itemage:SetBrushFromTexture(Texture, true)
            ugcprint("【PetChoiceDining+Construct】分支: 空槽位透明图设置成功, Index=" .. tostring(i))
        elseif itemage then
            ugcprint("【PetChoiceDining+Construct】分支: itemage有效但Texture为空，跳过设置, Index=" .. tostring(i))
        else
            ugcprint("【PetChoiceDining+Construct】错误: itemage为nil, Index=" .. tostring(i))
        end
    end
    ugcprint("【PetChoiceDining+Construct】=== [初始化区域宠物选择UI]完毕 ===")
    return nil
end

--- 护理开始后隐藏入口按钮并显示停止按钮UI。
---@param AreaCareType string 区域护理类型
---@param AreaRideType string 区域游乐类型
---@return nil 无返回值
function PetChoiceDining:ShowStopButtonAfterCareStarted(AreaCareType, AreaRideType)
    ugcprint("【PetChoiceDining+ShowStopButtonAfterCareStarted】=== 开始[显示停止按钮并隐藏入口按钮] ===")
    ugcprint("【PetChoiceDining+ShowStopButtonAfterCareStarted】数据: self=" .. tostring(self) .. ", AreaCareType=" .. tostring(AreaCareType) .. ", AreaRideType=" .. tostring(AreaRideType) .. ", EntryButtonWidget=" .. tostring(self.EntryButtonWidget) .. ", PlayerControllers=" .. tostring(PlayerControllers))
    local bOk, ErrorMessage = pcall(function()
        if self.EntryButtonWidget then
            ugcprint("【PetChoiceDining+ShowStopButtonAfterCareStarted】分支: EntryButtonWidget有效，隐藏入口按钮UI")
            if self.EntryButtonWidget.SetVisibility then
                self.EntryButtonWidget:SetVisibility(ESlateVisibility.Collapsed)
                ugcprint("【PetChoiceDining+ShowStopButtonAfterCareStarted】分支: 已通过SetVisibility隐藏入口按钮UI")
            else
                UGCWidgetManagerSystem.HideWidget(self.EntryButtonWidget)
                ugcprint("【PetChoiceDining+ShowStopButtonAfterCareStarted】分支: 已通过HideWidget隐藏入口按钮UI")
            end
        else
            ugcprint("【PetChoiceDining+ShowStopButtonAfterCareStarted】分支: EntryButtonWidget为空，无入口按钮可隐藏")
        end
        if PlayerControllers then
            ugcprint("【PetChoiceDining+ShowStopButtonAfterCareStarted】分支: PlayerControllers有效，开始创建停止按钮UI")
            local StopButtonPath = UGCGameSystem.GetUGCResourcesFullPath(StopButtonUIPath)
            ugcprint("【PetChoiceDining+ShowStopButtonAfterCareStarted】数据: StopButtonUIPath=" .. tostring(StopButtonUIPath) .. ", StopButtonPath=" .. tostring(StopButtonPath))
            local StopButtonClass = UGCObjectUtility.LoadClass(StopButtonPath)
            ugcprint("【PetChoiceDining+ShowStopButtonAfterCareStarted】数据: StopButtonClass=" .. tostring(StopButtonClass))
            if StopButtonClass then
                ugcprint("【PetChoiceDining+ShowStopButtonAfterCareStarted】分支: 停止按钮UI类加载成功")
                if PlayerControllers.CurrentAreaStopButtonWidget then
                    ugcprint("【PetChoiceDining+ShowStopButtonAfterCareStarted】分支: 已存在停止按钮UI，先销毁旧实例")
                    UGCWidgetManagerSystem.HideWidget(PlayerControllers.CurrentAreaStopButtonWidget)
                    UGCWidgetManagerSystem.DestroyWidget(PlayerControllers.CurrentAreaStopButtonWidget)
                    PlayerControllers.CurrentAreaStopButtonWidget = nil
                else
                    ugcprint("【PetChoiceDining+ShowStopButtonAfterCareStarted】分支: 当前没有旧停止按钮UI")
                end
                local StopButtonWidget = UserWidget.NewWidgetObjectBP(PlayerControllers, StopButtonClass)
                ugcprint("【PetChoiceDining+ShowStopButtonAfterCareStarted】数据: StopButtonWidget=" .. tostring(StopButtonWidget))
                if StopButtonWidget then
                    StopButtonWidget.AreaCareType = AreaCareType
                    StopButtonWidget.AreaRideType = AreaRideType
                    StopButtonWidget.EntryButtonWidget = self.EntryButtonWidget
                    StopButtonWidget:AddToViewport(50)
                    PlayerControllers.CurrentAreaStopButtonWidget = StopButtonWidget
                    PlayerControllers.CurrentAreaEntryButtonWidget = self.EntryButtonWidget
                    PlayerControllers.CurrentAreaCareType = AreaCareType
                    PlayerControllers.CurrentAreaRideType = AreaRideType
                    ugcprint("【PetChoiceDining+ShowStopButtonAfterCareStarted】分支: 停止按钮UI创建并显示成功")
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
        ugcprint("【PetChoiceDining+ShowStopButtonAfterCareStarted】分支: 停止按钮显示流程执行成功")
    else
        ugcprint("【PetChoiceDining+ShowStopButtonAfterCareStarted】错误: " .. tostring(ErrorMessage))
    end
    ugcprint("【PetChoiceDining+ShowStopButtonAfterCareStarted】=== [显示停止按钮并隐藏入口按钮]完毕 ===")
    return nil
end
function PetChoiceDining:OnItemSelected(Index)
    ugcprint("[PetChoiceDining] 开始执行OnItemSelected函数，Index=" .. tostring(Index))
    -- 1. 调用RPC
    ugcprint("[PetChoiceDining] 调用OnItemSelected RPC")
    if not PlayerControllers then
        ugcprint("[PetChoiceDining] 错误: PlayerControllers为nil")
        return
    end
    UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "OnItemSelected", Index)
    ugcprint("[PetChoiceDining] RPC调用完成")
    -- 2. 获取宠物纹理路径
    ugcprint("[PetChoiceDining] 加载默认图标")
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
    ugcprint("[PetChoiceDining] 成功加载默认图标")
    -- 6. 设置上次选中按钮图标
    ugcprint("[PetChoiceDining] 设置上次选中按钮图标，LastSelected=" .. tostring(LastSelected))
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
    ugcprint("[PetChoiceDining] 成功设置上次选中按钮图标")
    -- 7. 更新LastSelected
    ugcprint("[PetChoiceDining] 更新LastSelected为" .. tostring(Index))
    LastSelected = Index
    -- 8. 加载选中图标
    ugcprint("[PetChoiceDining] 加载选中图标")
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
    ugcprint("[PetChoiceDining] 成功加载选中图标")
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
    return PlayerControllers.PetStateUI.Name
end
function PetChoiceDining:LV_Text(ReturnValue)
    local PetData = tostring(PlayerControllers.PetStateUI.Level)
    return PetData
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
    ugcprint("【PetChoiceDining+Button_836_OnClicked】=== 开始[确认区域宠物护理] ===")
    ugcprint("【PetChoiceDining+Button_836_OnClicked】数据: self=" .. tostring(self) .. ", LastSelected=" .. tostring(LastSelected) .. ", AreaCareType=" .. tostring(self.AreaCareType) .. ", AreaRideType=" .. tostring(self.AreaRideType) .. ", PlayerControllers=" .. tostring(PlayerControllers))
    local bOk, ErrorMessage = pcall(function()
        if PlayerControllers then
            ugcprint("【PetChoiceDining+Button_836_OnClicked】分支: PlayerControllers有效，准备调用服务端护理RPC")
            local AreaCareType = self.AreaCareType or PlayerControllers.AreaCareType or DefaultAreaCareType
            local AreaRideType = self.AreaRideType or PlayerControllers.AreaRideType or DefaultAreaRideType
            local PetActor = nil
            if PlayerControllers.PetStateUI then
                PetActor = PlayerControllers.PetStateUI.PetActor
                ugcprint("【PetChoiceDining+Button_836_OnClicked】分支: PetStateUI有效，PetActor=" .. tostring(PetActor))
            else
                ugcprint("【PetChoiceDining+Button_836_OnClicked】错误: PetStateUI为空")
            end
            if PetActor then
                ugcprint("【PetChoiceDining+Button_836_OnClicked】分支: PetActor有效，调用ServerRPC_ApplyAreaCare")
                UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "ServerRPC_ApplyAreaCare", AreaCareType, AreaRideType, PetActor)
                if AreaCareType == "Play" then
                    ugcprint("【PetChoiceDining+Button_836_OnClicked】分支: 娱乐区保留玩家手动停止按钮")
                    self:ShowStopButtonAfterCareStarted(AreaCareType, AreaRideType)
                else
                    ugcprint("【PetChoiceDining+Button_836_OnClicked】分支: 喂食/清洁区取消手动停止按钮，等待服务端定时完成")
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
                ugcprint("【PetChoiceDining+Button_836_OnClicked】分支: 已发送护理RPC并关闭选择UI")
            else
                ugcprint("【PetChoiceDining+Button_836_OnClicked】错误: PetActor为空，取消护理")
            end
        else
            ugcprint("【PetChoiceDining+Button_836_OnClicked】错误: PlayerControllers为空，无法确认护理")
        end
    end)
    ugcprint("【PetChoiceDining+Button_836_OnClicked】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        ugcprint("【PetChoiceDining+Button_836_OnClicked】分支: 确认区域宠物护理流程执行成功")
    else
        ugcprint("【PetChoiceDining+Button_836_OnClicked】错误: " .. tostring(ErrorMessage))
    end
    ugcprint("【PetChoiceDining+Button_836_OnClicked】=== [确认区域宠物护理]完毕 ===")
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
    UGCWidgetManagerSystem.HideWidget(self)
    UGCWidgetManagerSystem.DestroyWidget(self)
	return nil;
end

-- [Editor Generated Lua] function define End;
return PetChoiceDining
