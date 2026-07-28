---@class AreaPetChoice_C:UUserWidget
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
local AreaPetChoice = { bInitDoOnce = false }
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具
local RidePetSelector = require("Script.Common.Ride.RidePetSelector")
function AreaPetChoice:Construct()
    ugcprint("[AreaPetChoice] 构造函数调用")
    LastSelected = 1
    -- 必须先初始化 PlayerControllers，再调用 LuaInit（LuaInit 中的绑定回调会立即读取 PlayerControllers）
    PlayerControllers = UGCGameSystem.GetLocalPlayerController()
    self:LuaInit();
    ugcprint("[AreaPetChoice] LuaInit完成")
    self.Button_836.OnClicked:Add(self.Button_836_OnClicked, self);
    ugcprint("[AreaPetChoice] Button_836绑定完成")
    UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "OnItemSelected", 1)
    ugcprint("[AreaPetChoice] RPC调用完成，默认选中索引=1")
    -- 游乐设施选宠标记（摩天轮等设施通过此标记判断是否已选宠）
    _G._RideSelectedPet = 1
    local IconPath2 = UGCGameSystem.GetUGCResourcesFullPath('TuPian/XuanZheCongWu/XZ10.XZ10')
    local Texture2 = UGCObjectUtility.LoadObject(IconPath2)
    self["ButtonImage_" .. 1]:SetBrushFromTexture(Texture2, true)
    local brush = self["ButtonImage_" .. 1]:GetBrush()
    if brush then
        brush.ImageSize = { X = 221.0, Y = 221.0 }
        self["ButtonImage_" .. 1]:SetBrush(brush)
    end
    ugcprint("[AreaPetChoice] 设置按钮图片")
    for i = 1, #PlayerControllers.WarehouseData do
        local warehouseItem = PlayerControllers.WarehouseData[i] -- 当前仓库槽位数据
        if not warehouseItem then
            ugcprint("[AreaPetChoice] 跳过空槽位，索引=" .. tostring(i))
        else
            local button = self["Button_" .. i] -- 当前宠物选择按钮
            local itemage = self["Image_" .. i] -- 当前宠物图像组件
            if not button then
                ugcprint("[AreaPetChoice] 警告: Button_" .. tostring(i) .. " 不存在，跳过")
            else
                -- 获取纹理路径
                ugcprint("[AreaPetChoice] 获取纹理路径，索引=" .. tostring(i))
                local Texture = warehouseItem.TexturePath -- 当前宠物纹理资源
                -- 如果是字符串路径，则加载为UObject；如果是UObject则直接使用；nil则跳过
                if type(Texture) == "string" then
                    local FullPath = UGCGameSystem.GetUGCResourcesFullPath(Texture) -- 当前纹理完整路径
                    if FullPath then
                        Texture = UGCObjectUtility.LoadObject(FullPath)
                    end
                    if not Texture then
                        ugcprint("[AreaPetChoice] 警告: 无法加载纹理，索引=" .. tostring(i) .. ", path=" .. tostring(Texture))
                    end
                elseif type(Texture) ~= "userdata" then
                    Texture = nil  -- 无效类型，置nil跳过
                end
                -- 设置纹理到UI组件（Texture为nil时跳过）
                if itemage and Texture then
                    itemage:SetBrushFromTexture(Texture, true)
                elseif not itemage then
                    ugcprint("[AreaPetChoice] 错误: itemage为nil")
                end
                -- 绑定点击事件
                button.OnClicked:Add(function()
                    self:OnItemSelected(i)
                end)
            end
        end
    end
    -- 空槽位用透明纹理填充（只处理 Image_1 ~ Image_27）
    local startIdx = #PlayerControllers.WarehouseData + 1
    for i = startIdx, 27 do
        local itemage = self["Image_" .. i] -- 当前空槽位图像组件
        if not itemage then
            ugcprint("[AreaPetChoice] 警告: 空槽位Image组件不存在，索引=" .. tostring(i))
        else
            local TexturePath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/TouMingDi.TouMingDi') -- 透明纹理完整路径
            if not TexturePath then
                ugcprint("[AreaPetChoice] 警告: 透明纹理路径不存在")
            else
                local Texture = UGCObjectUtility.LoadObject(TexturePath) -- 透明纹理资源
                if not Texture then
                    ugcprint("[AreaPetChoice] 警告: 无法加载透明纹理")
                else
                    itemage:SetBrushFromTexture(Texture, true)
                end
            end
        end
    end
end
function AreaPetChoice:OnItemSelected(Index)
    ugcprint("[AreaPetChoice] 开始执行OnItemSelected函数，Index=" .. tostring(Index))
    -- 1. 调用RPC
    ugcprint("[AreaPetChoice] 调用OnItemSelected RPC")
    if not PlayerControllers then
        ugcprint("[AreaPetChoice] 错误: PlayerControllers为nil")
        return
    end
    UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "OnItemSelected", Index)
    ugcprint("[AreaPetChoice] RPC调用完成")
    -- 游乐设施选宠标记
    _G._RideSelectedPet = Index
    ugcprint(string.format("[AreaPetChoice] 更新游乐设施选宠标记: _G._RideSelectedPet=%d", Index))
    -- 2. 获取宠物纹理路径
    ugcprint("[AreaPetChoice] 加载默认图标")
    local IconPath2 = UGCGameSystem.GetUGCResourcesFullPath('TuPian/XuanZheCongWu/XZ8.XZ8')
    if not IconPath2 then
        ugcprint("[AreaPetChoice] 错误: 默认图标路径无效")
        return
    end
    local Texture2 = UGCObjectUtility.LoadObject(IconPath2)
    if not Texture2 then
        ugcprint("[AreaPetChoice] 错误: 无法加载默认图标")
        return
    end
    ugcprint("[AreaPetChoice] 成功加载默认图标")
    -- 6. 设置上次选中按钮图标
    ugcprint("[AreaPetChoice] 设置上次选中按钮图标，LastSelected=" .. tostring(LastSelected))
    local lastButtonImage = self["ButtonImage_" .. LastSelected]
    if not lastButtonImage then
        ugcprint("[AreaPetChoice] 错误: ButtonImage_" .. tostring(LastSelected) .. "不存在")
        return
    end
    self["ButtonImage_" .. LastSelected]:SetBrushFromTexture(Texture2, true)
    local brush = self["ButtonImage_" .. LastSelected]:GetBrush()
    if brush then
        brush.ImageSize = { X = 221.0, Y = 221.0 }
        self["ButtonImage_" .. LastSelected]:SetBrush(brush)
    end
    ugcprint("[AreaPetChoice] 成功设置上次选中按钮图标")
    -- 7. 更新LastSelected
    ugcprint("[AreaPetChoice] 更新LastSelected为" .. tostring(Index))
    LastSelected = Index
    -- 8. 加载选中图标
    ugcprint("[AreaPetChoice] 加载选中图标")
    local IconPath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/XuanZheCongWu/XZ10.XZ10')
    if not IconPath then
        ugcprint("[AreaPetChoice] 错误: 选中图标路径无效")
        return
    end
    local Texture = UGCObjectUtility.LoadObject(IconPath)
    if not Texture then
        ugcprint("[AreaPetChoice] 错误: 无法加载选中图标")
        return
    end
    ugcprint("[AreaPetChoice] 成功加载选中图标")
    -- 9. 设置当前选中按钮图标
    local currentButtonImage = self["ButtonImage_" .. Index]
    if not currentButtonImage then
        ugcprint("[AreaPetChoice] 错误: ButtonImage_" .. tostring(Index) .. "不存在")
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
function AreaPetChoice:LuaInit()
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
    if self.TextBox then
        self.TextBox:BindingProperty("Text", self.TextBox_Text, self);
    end
    -- [Editor Generated Lua] BindingProperty End;
    -- [Editor Generated Lua] BindingEvent Begin:
    if self.TextBox then
        self.TextBox.OnTextCommitted:Add(self.TextBox_OnTextCommitted, self);
    end
    self.Button_112.OnReleased:Add(self.Button_112_OnReleased, self);
	-- [Editor Generated Lua] BindingEvent End;
end
function AreaPetChoice:Close_OnClicked()
    ugcprint("[AreaPetChoice] 关闭按钮点击，清理选宠标记")
    _G._RideSelectedPet = nil
    _G._RidePetChoiceWidget = nil
    ugcprint("[AreaPetChoice] 已清除游乐设施选宠标记")
    UGCGameSystem.SetMouseCursorShowState(false)
    UGCWidgetManagerSystem.HideWidget(self)
    UGCWidgetManagerSystem.DestroyWidget(self)
    return nil;
end
function AreaPetChoice:Image_283_Brush(ReturnValue)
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
            LimitedLog.Print(self, "Image_283_Brush_LoadFailed", "[AreaPetChoice] 警告: 无法加载宠物图标: " .. tostring(TextureData))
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
function AreaPetChoice:Name_Text(ReturnValue)
    return PlayerControllers.PetStateUI.Name
end
function AreaPetChoice:LV_Text(ReturnValue)
    local PetData = tostring(PlayerControllers.PetStateUI.Level)
    return PetData
end
function AreaPetChoice:Size_Text(ReturnValue)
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
function AreaPetChoice:GetOwnerPetMaxAdd(attrName)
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
function AreaPetChoice:HP_Text(ReturnValue)
    local hp = PlayerControllers.PetStateUI.HP or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetHealthMaxAdd")
    local maxValue = maxAdd
    return string.format("%.2f", hp) .. "/" .. tostring(math.floor(maxValue))
end
-- HP进度条
function AreaPetChoice:HPTiao_Percent(ReturnValue)
    local hp = PlayerControllers.PetStateUI.HP or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetHealthMaxAdd")
    local maxValue = maxAdd
    if maxValue <= 0 then return 0 end
    return hp / maxValue
end
-- 心情文本：当前值/最大值
function AreaPetChoice:Mood_Text(ReturnValue)
    local mood = PlayerControllers.PetStateUI.Mood or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetMoodMaxAdd")
    local maxValue = maxAdd
    return string.format("%.2f", mood) .. "/" .. tostring(math.floor(maxValue))
end
-- 心情进度条
function AreaPetChoice:MoodTiao_Percent(ReturnValue)
    local mood = PlayerControllers.PetStateUI.Mood or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetMoodMaxAdd")
    local maxValue = maxAdd
    if maxValue <= 0 then return 0 end
    return mood / maxValue
end
-- 饱食度文本：当前值/最大值
function AreaPetChoice:Hunge_Text(ReturnValue)
    local hunger = PlayerControllers.PetStateUI.Hunger or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetHungerMaxAdd")
    local maxValue = maxAdd
    return string.format("%.2f", hunger) .. "/" .. tostring(math.floor(maxValue))
end
-- 饱食度进度条
function AreaPetChoice:HungeTiao_Percent(ReturnValue)
    local hunger = PlayerControllers.PetStateUI.Hunger or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetHungerMaxAdd")
    local maxValue = maxAdd
    if maxValue <= 0 then return 0 end
    return hunger / maxValue
end
-- 清洁度文本：当前值/最大值
function AreaPetChoice:Clean_Text(ReturnValue)
    local clean = PlayerControllers.PetStateUI.Clean or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetCleanMaxAdd")
    local maxValue = maxAdd
    return string.format("%.2f", clean) .. "/" .. tostring(math.floor(maxValue))
end
-- 清洁度进度条
function AreaPetChoice:CleanTiao_Percent(ReturnValue)
    local clean = PlayerControllers.PetStateUI.Clean or 0
    local maxAdd = self:GetOwnerPetMaxAdd("PetCleanMaxAdd")
    local maxValue = maxAdd
    if maxValue <= 0 then return 0 end
    return clean / maxValue
end
function AreaPetChoice:Button_836_OnClicked()
    ugcprint("[AreaPetChoice] 确认乘坐，选中宠物索引=" .. tostring(LastSelected))

    -- 1. 设置选宠标记
    _G._RideSelectedPet = LastSelected
    ugcprint(string.format("[AreaPetChoice] 已更新选宠标记 _G._RideSelectedPet=%d", LastSelected))

    -- 2. 关闭宠物选择UI
    _G._RidePetChoiceWidget = nil
    UGCGameSystem.SetMouseCursorShowState(false)
    UGCWidgetManagerSystem.HideWidget(self)
    UGCWidgetManagerSystem.DestroyWidget(self)

    -- 3. 启动设施
    local PC = PlayerControllers
    if not PC then
        ugcprint("[AreaPetChoice] 错误: PlayerControllers为nil，无法启动设施")
        return
    end

    local RideType = self.RideType or "FerrisWheel"

    -- 判断设施是否已在运行中，选择 Start 或 Join RPC
    -- 注意: bIsRunning 是所有设施的蓝图变量，Phase 只有部分设施（木马）有
    local isRunning = self.RideActor and (self.RideActor.bIsRunning or (self.RideActor.Phase and self.RideActor.Phase ~= "" and self.RideActor.Phase ~= "idle"))
    local RPCName
    if isRunning then
        RPCName = RidePetSelector.GetJoinRPC(RideType)
        ugcprint(string.format("[AreaPetChoice] 设施运行中(bIsRunning=%s, Phase=%s)，调用加入RPC: %s",
            tostring(self.RideActor.bIsRunning), tostring(self.RideActor.Phase), tostring(RPCName)))
    else
        RPCName = RidePetSelector.GetStartRPC(RideType)
        ugcprint(string.format("[AreaPetChoice] 设施未运行(bIsRunning=%s, Phase=%s)，调用启动RPC: %s",
            tostring(self.RideActor and self.RideActor.bIsRunning), tostring(self.RideActor and self.RideActor.Phase), tostring(RPCName)))
    end

    if RPCName then
        UnrealNetwork.CallUnrealRPC(PC, PC, "KHDRPC_Call", RPCName)
        ugcprint(string.format("[AreaPetChoice] 已调用%s", RPCName))
    else
        ugcprint(string.format("[AreaPetChoice] 警告: 未知RideType=%s，未调用RPC", tostring(RideType)))
    end

    -- 4. 销毁触发盒上的开启UI并清理引用
    local SavedTriggerOwner = self.TriggerOwner
    local SavedRideActor = self.RideActor
    if SavedTriggerOwner then
        if SavedTriggerOwner.PlayUI then
            pcall(function()
                UGCWidgetManagerSystem.HideWidget(SavedTriggerOwner.PlayUI)
                UGCWidgetManagerSystem.DestroyWidget(SavedTriggerOwner.PlayUI)
            end)
        end
        SavedTriggerOwner.PlayUI = nil
        ugcprint("[AreaPetChoice] 已销毁开启UI并清理TriggerOwner.PlayUI")
    end

    -- 5. 创建关闭UI
    local CloseUIPath = RidePetSelector.GetCloseUIPath(RideType)
    if CloseUIPath then
        local FullPath = UGCGameSystem.GetUGCResourcesFullPath(CloseUIPath)
        if FullPath then
            local UIClass = UGCObjectUtility.LoadClass(FullPath)
            if UIClass then
                local CloseUI = UserWidget.NewWidgetObjectBP(PC, UIClass)
                if CloseUI then
                    CloseUI:AddToViewport(1000)
                    -- 根据设施类型设置对应的Actor字段
                    local ActorField = RidePetSelector.GetRideActorField(RideType)
                    if ActorField then
                        CloseUI[ActorField] = SavedRideActor
                    end
                    CloseUI.TriggerOwner = SavedTriggerOwner
                    ugcprint("[AreaPetChoice] 已切换到关闭UI")
                end
            end
        end
    end
end
function AreaPetChoice:Slider_87_Value(ReturnValue)
    return 0;
end
function AreaPetChoice:TextBox_OnTextCommitted(Text, CommitMethod)
    self.WorkCount = Text;
    self.TextBox:SetText(self.WorkCount);
    return nil;
end
function AreaPetChoice:TextBox_Text(ReturnValue)
    return "";
end
function AreaPetChoice:Button_112_OnReleased()
    self:Close_OnClicked()
	return nil;
end

-- [Editor Generated Lua] function define End;
return AreaPetChoice
