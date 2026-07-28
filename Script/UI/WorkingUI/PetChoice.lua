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
---@field Button_28 UButton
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
---@field buttonimage_28 UImage
---@field Close UButton
---@field ExcTiao UProgressBar
---@field Image_0 UImage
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
---@field Image_28 UImage
---@field Image_283 UImage
---@field Image_381 UImage
---@field Image_668 UImage
---@field Image_897 UImage
---@field Image_1012 UImage
---@field Image_1190 UImage
---@field Image_1313 UImage
---@field Image_1377 UImage
---@field Image_1378 UImage
---@field Image_1379 UImage
---@field Image_1380 UImage
---@field Image_1474 UImage
---@field Image_1571 UImage
---@field Name UTextBlock
---@field ProgressBar_110 UProgressBar
---@field ProgressBar_111 UProgressBar
---@field ProgressBar_112 UProgressBar
---@field ProgressBar_113 UProgressBar
--Edit Below--
local PetChoice = { bInitDoOnce = false } 
LastSelected = 1
function PetChoice:Construct()
	self:LuaInit();
    self.Button_836.OnClicked:Add(self.Button_836_OnClicked, self);
    self.Close.OnClicked:Add(self.Close_OnClicked, self);
	self.Name:BindingProperty("Text", self.TextBlock_117_Text, self);
	self.Name:BindingProperty("Text", self.Name_Text, self);
  PlayerControllers = UGCGameSystem.GetLocalPlayerController()
  UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "OnItemSelected", 1)
    local IconPath2 = UGCGameSystem.GetUGCResourcesFullPath('Asset/PhotoUI/PetState/xuanzhon.xuanzhon')
    local Texture2 = UGCObjectUtility.LoadObject(IconPath2)
    self["ButtonImage_" .. 1]:SetBrushFromTexture(Texture2, true)
  for i = 1, #PlayerControllers.WarehouseData do
        local button = self["Button_" .. i]
        local itemage = self["Image_" .. i]
        -- 获取纹理路径
        -- ugcprint("[PetChoice] 获取纹理路径，索引=" .. tostring(i))
        if not PlayerControllers.WarehouseData or not PlayerControllers.WarehouseData[i] then
            -- ugcprint("[PetChoice] 错误: WarehouseData或WarehouseData[" .. tostring(i) .. "]不存在")
            return
        end
        local TextureData = PlayerControllers.WarehouseData[i].TexturePath
   
        local Texture
        -- 如果TextureData是UObject，直接使用
        if type(TextureData) == "userdata" then
            Texture = TextureData
        elseif type(TextureData) == "string" and TextureData ~= "" then
            -- 字符串路径：加载纹理
            Texture = UGCObjectUtility.LoadObject(TextureData)
            if not Texture then
                -- ugcprint("[PetChoice] 警告: 无法加载纹理: " .. tostring(TextureData))
            end
        else
            -- nil或空值，跳过
            Texture = nil
        end
        
        -- 设置纹理到UI组件（Texture为nil时跳过）
        if itemage and Texture then
            itemage:SetBrushFromTexture(Texture, true)
        elseif not itemage then
            -- ugcprint("[PetChoice] 错误: itemage为nil")
        end
        
        
        
        
        -- 绑定点击事件
        button.OnClicked:Add(function()
            self:OnItemSelected(i)
        end)
    end
    local i = #PlayerControllers.WarehouseData + 1
    for i = i, 28 do
        local itemage = self["Image_" .. i]
        -- 获取纹理路径
        local TexturePath = UGCGameSystem.GetUGCResourcesFullPath('Asset/PhotoUI/Warehouse/13.13')
        if not TexturePath then
            -- ugcprint("[PetChoice] 警告: 纹理路径不存在，索引=" .. tostring(i))
            return
        end
   
        local Texture = UGCObjectUtility.LoadObject(TexturePath)
        if not Texture then
            -- ugcprint("[PetChoice] 错误: 无法加载纹理: " .. tostring(TexturePath))
            return
        end
        
        -- 设置纹理到UI组件
        if itemage then
            itemage:SetBrushFromTexture(Texture, true)
        else
            -- ugcprint("[PetChoice] 错误: itemage为nil")
        end
    end
end
function PetChoice:OnItemSelected(Index)
    -- ugcprint("[PetChoice] 开始执行OnItemSelected函数，Index=" .. tostring(Index))
    
    -- 1. 调用RPC
    -- ugcprint("[PetChoice] 调用OnItemSelected RPC")
    if not PlayerControllers then
        -- ugcprint("[PetChoice] 错误: PlayerControllers为nil")
        return
    end
	UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "OnItemSelected", Index)
    -- ugcprint("[PetChoice] RPC调用完成")
    -- 2. 获取宠物纹理路径
    
    -- ugcprint("[PetChoice] 加载默认图标")
    local IconPath2 = UGCGameSystem.GetUGCResourcesFullPath('Asset/PhotoUI/PetState/moren.moren')
    if not IconPath2 then
        -- ugcprint("[PetChoice] 错误: 默认图标路径无效")
        return
    end
    local Texture2 = UGCObjectUtility.LoadObject(IconPath2)
    if not Texture2 then
        -- ugcprint("[PetChoice] 错误: 无法加载默认图标")
        return
    end
    -- ugcprint("[PetChoice] 成功加载默认图标")
    
    -- 6. 设置上次选中按钮图标
    -- ugcprint("[PetChoice] 设置上次选中按钮图标，LastSelected=" .. tostring(LastSelected))
    local lastButtonImage = self["ButtonImage_" .. LastSelected]
    if not lastButtonImage then
        -- ugcprint("[PetChoice] 错误: ButtonImage_" .. tostring(LastSelected) .. "不存在")
        return
    end
    self["ButtonImage_" .. LastSelected]:SetBrushFromTexture(Texture2, true)
    -- ugcprint("[PetChoice] 成功设置上次选中按钮图标")
    
    -- 7. 更新LastSelected
    -- ugcprint("[PetChoice] 更新LastSelected为" .. tostring(Index))
    LastSelected = Index
    
    -- 8. 加载选中图标
    -- ugcprint("[PetChoice] 加载选中图标")
    local IconPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/PhotoUI/PetState/xuanzhon.xuanzhon')
    if not IconPath then
        -- ugcprint("[PetChoice] 错误: 选中图标路径无效")
        return
    end
    local Texture = UGCObjectUtility.LoadObject(IconPath)
    if not Texture then
        -- ugcprint("[PetChoice] 错误: 无法加载选中图标")
        return
    end
    -- ugcprint("[PetChoice] 成功加载选中图标")
    
    -- 9. 设置当前选中按钮图标
    local currentButtonImage = self["ButtonImage_" .. Index]
    if not currentButtonImage then
        -- ugcprint("[PetChoice] 错误: ButtonImage_" .. tostring(Index) .. "不存在")
        return
    end
    self["ButtonImage_" .. Index]:SetBrushFromTexture(Texture, true)
  
    end
-- function PetChoice:Tick(MyGeometry, InDeltaTime)
-- end
-- function PetChoice:Destruct()
-- end
-- [Editor Generated Lua] function define Begin:
function PetChoice:LuaInit()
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
	self.TextBlock_626:BindingProperty("Text", self.TextBlock_626_Text, self);
	self.Image_283:BindingProperty("Brush", self.Image_283_Brush, self);
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	
	
	-- [Editor Generated Lua] BindingEvent End;
end

function PetChoice:Name_Text(ReturnValue)
	return PlayerControllers.PetStateUI.Name
end

function PetChoice:Close_OnClicked()
    UGCWidgetManagerSystem.HideWidget(self)
    UGCWidgetManagerSystem.DestroyWidget(self)
    return nil;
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

--- 读取当前宠物Actor上的宠物状态上限
--- @param self PetChoice_C 宠物选择界面实例
--- @param maxAttributeName string 宠物状态上限属性名
--- @return number 有效的宠物状态上限，读取失败时返回100
function PetChoice:GetPlayerPetMaxValue(maxAttributeName)
	local funcName = "GetPlayerPetMaxValue" -- 当前函数名，用于统一日志前缀
	local fallbackMaxValue = 100 -- 宠物Actor或属性读取失败时使用的安全上限
	local hasAuthority = self.HasAuthority and self:HasAuthority() or false -- 当前UI对象的端侧权威状态
	ugcprint(string.format("【PetChoice+%s】=== 开始[读取当前宠物状态上限] ===", funcName))
	ugcprint(string.format("【PetChoice+%s】数据层: self=%s, HasAuthority=%s, PlayerControllers=%s, maxAttributeName=%s",
		funcName, tostring(self), tostring(hasAuthority), tostring(PlayerControllers), tostring(maxAttributeName)))

	local petStateUI = PlayerControllers and PlayerControllers.PetStateUI -- 当前宠物状态UI数据
	local petActor = petStateUI and petStateUI.PetActor -- 当前选中的宠物Actor
	if not petActor then
		ugcprint(string.format("【PetChoice+%s】错误: 当前宠物Actor为空，使用默认上限", funcName))
	else
		local attrOk, attributeValueOrError = pcall(function() -- 宠物Actor状态上限读取结果或错误信息
			return UGCAttributeSystem.GetGameAttributeValue(petActor, maxAttributeName)
		end)
		if attrOk then
			local maxValue = tonumber(attributeValueOrError) -- 转换后的宠物状态上限
			if maxValue and maxValue > 0 then
				ugcprint(string.format("【PetChoice+%s】数据层: PetActor=%s, maxAttributeName=%s, maxValue=%s", funcName, tostring(petActor), tostring(maxAttributeName), tostring(maxValue)))
				ugcprint(string.format("【PetChoice+%s】=== [读取当前宠物状态上限]完毕：成功 ===", funcName))
				return maxValue
			else
				ugcprint(string.format("【PetChoice+%s】分支: 宠物Actor上限为空或非正数，使用默认上限，attributeValue=%s", funcName, tostring(attributeValueOrError)))
			end
		else
			ugcprint(string.format("【PetChoice+%s】错误: 宠物Actor上限读取异常，maxAttributeName=%s, Error=%s", funcName, tostring(maxAttributeName), tostring(attributeValueOrError)))
		end
	end

	ugcprint(string.format("【PetChoice+%s】数据层: fallbackMaxValue=%s", funcName, tostring(fallbackMaxValue)))
	ugcprint(string.format("【PetChoice+%s】=== [读取当前宠物状态上限]完毕：使用默认值 ===", funcName))
	return fallbackMaxValue
end

--- 生成宠物状态当前值与动态上限文本
--- @param self PetChoice_C 宠物选择界面实例
--- @param currentValue number 宠物当前状态值
--- @param maxAttributeName string 玩家宠物状态上限属性名
--- @param statusName string 状态中文名称，用于日志
--- @return string 状态显示文本
function PetChoice:BuildPetStatusText(currentValue, maxAttributeName, statusName)
	local funcName = "BuildPetStatusText" -- 当前函数名，用于统一日志前缀
	local safeCurrentValue = tonumber(currentValue) or 0 -- 转换后的宠物当前状态值
	local maxValue = self:GetPlayerPetMaxValue(maxAttributeName) -- 当前状态对应的玩家天赋上限
	local displayText = tostring(safeCurrentValue) .. "/" .. tostring(math.floor(maxValue)) -- 当前状态最终显示文本
	ugcprint(string.format("【PetChoice+%s】=== 开始[生成宠物状态文本] ===", funcName))
	ugcprint(string.format("【PetChoice+%s】数据层: statusName=%s, currentValue=%s, maxAttributeName=%s, maxValue=%s, displayText=%s",
		funcName, tostring(statusName), tostring(safeCurrentValue), tostring(maxAttributeName), tostring(maxValue), tostring(displayText)))
	ugcprint(string.format("【PetChoice+%s】=== [生成宠物状态文本]完毕：成功 ===", funcName))
	return displayText
end

--- 计算宠物状态进度条比例
--- @param self PetChoice_C 宠物选择界面实例
--- @param currentValue number 宠物当前状态值
--- @param maxAttributeName string 玩家宠物状态上限属性名
--- @param statusName string 状态中文名称，用于日志
--- @return number 限制在0至1之间的进度条比例
function PetChoice:BuildPetStatusPercent(currentValue, maxAttributeName, statusName)
	local funcName = "BuildPetStatusPercent" -- 当前函数名，用于统一日志前缀
	local safeCurrentValue = tonumber(currentValue) or 0 -- 转换后的宠物当前状态值
	local maxValue = self:GetPlayerPetMaxValue(maxAttributeName) -- 当前状态对应的玩家天赋上限
	local percentValue = 0 -- 当前状态最终进度条比例
	ugcprint(string.format("【PetChoice+%s】=== 开始[计算宠物状态进度] ===", funcName))
	ugcprint(string.format("【PetChoice+%s】数据层: statusName=%s, currentValue=%s, maxAttributeName=%s, maxValue=%s",
		funcName, tostring(statusName), tostring(safeCurrentValue), tostring(maxAttributeName), tostring(maxValue)))
	if maxValue > 0 then
		ugcprint(string.format("【PetChoice+%s】分支: 动态上限有效，计算并裁剪进度比例", funcName))
		percentValue = math.max(0, math.min(safeCurrentValue / maxValue, 1))
	else
		ugcprint(string.format("【PetChoice+%s】分支: 动态上限无效，进度比例保持0", funcName))
	end
	ugcprint(string.format("【PetChoice+%s】数据层: percentValue=%s", funcName, tostring(percentValue)))
	ugcprint(string.format("【PetChoice+%s】=== [计算宠物状态进度]完毕：成功 ===", funcName))
	return percentValue
end

--- 获取健康值显示文本
--- @param self PetChoice_C 宠物选择界面实例
--- @param ReturnValue any 绑定回调占位参数
--- @return string 健康值与动态上限文本
function PetChoice:HP_Text(ReturnValue)
	ugcprint("【PetChoice+HP_Text】=== 开始[获取健康值文本] ===")
	local currentValue = PlayerControllers and PlayerControllers.PetStateUI and PlayerControllers.PetStateUI.HP or 0 -- 当前选中宠物健康值
	local displayText = self:BuildPetStatusText(currentValue, "PetHealthMaxAdd", "健康值") -- 健康值最终显示文本
	ugcprint("【PetChoice+HP_Text】数据层: ReturnValue=" .. tostring(ReturnValue) .. ", currentValue=" .. tostring(currentValue) .. ", displayText=" .. tostring(displayText))
	ugcprint("【PetChoice+HP_Text】=== [获取健康值文本]完毕：成功 ===")
	return displayText
end

--- 获取健康值进度比例
--- @param self PetChoice_C 宠物选择界面实例
--- @param ReturnValue any 绑定回调占位参数
--- @return number 健康值进度比例
function PetChoice:HPTi_Percent(ReturnValue)
	ugcprint("【PetChoice+HPTi_Percent】=== 开始[获取健康值进度] ===")
	local currentValue = PlayerControllers and PlayerControllers.PetStateUI and PlayerControllers.PetStateUI.HP or 0 -- 当前选中宠物健康值
	local percentValue = self:BuildPetStatusPercent(currentValue, "PetHealthMaxAdd", "健康值") -- 健康值最终进度比例
	ugcprint("【PetChoice+HPTi_Percent】数据层: ReturnValue=" .. tostring(ReturnValue) .. ", currentValue=" .. tostring(currentValue) .. ", percentValue=" .. tostring(percentValue))
	ugcprint("【PetChoice+HPTi_Percent】=== [获取健康值进度]完毕：成功 ===")
	return percentValue
end

--- 获取心情值显示文本
--- @param self PetChoice_C 宠物选择界面实例
--- @param ReturnValue any 绑定回调占位参数
--- @return string 心情值与动态上限文本
function PetChoice:Mood_Text(ReturnValue)
	ugcprint("【PetChoice+Mood_Text】=== 开始[获取心情值文本] ===")
	local currentValue = PlayerControllers and PlayerControllers.PetStateUI and PlayerControllers.PetStateUI.Mood or 0 -- 当前选中宠物心情值
	local displayText = self:BuildPetStatusText(currentValue, "PetMoodMaxAdd", "心情值") -- 心情值最终显示文本
	ugcprint("【PetChoice+Mood_Text】数据层: ReturnValue=" .. tostring(ReturnValue) .. ", currentValue=" .. tostring(currentValue) .. ", displayText=" .. tostring(displayText))
	ugcprint("【PetChoice+Mood_Text】=== [获取心情值文本]完毕：成功 ===")
	return displayText
end

--- 获取心情值进度比例
--- @param self PetChoice_C 宠物选择界面实例
--- @param ReturnValue any 绑定回调占位参数
--- @return number 心情值进度比例
function PetChoice:MoodTi_Percent(ReturnValue)
	ugcprint("【PetChoice+MoodTi_Percent】=== 开始[获取心情值进度] ===")
	local currentValue = PlayerControllers and PlayerControllers.PetStateUI and PlayerControllers.PetStateUI.Mood or 0 -- 当前选中宠物心情值
	local percentValue = self:BuildPetStatusPercent(currentValue, "PetMoodMaxAdd", "心情值") -- 心情值最终进度比例
	ugcprint("【PetChoice+MoodTi_Percent】数据层: ReturnValue=" .. tostring(ReturnValue) .. ", currentValue=" .. tostring(currentValue) .. ", percentValue=" .. tostring(percentValue))
	ugcprint("【PetChoice+MoodTi_Percent】=== [获取心情值进度]完毕：成功 ===")
	return percentValue
end

--- 获取饥饿值显示文本
--- @param self PetChoice_C 宠物选择界面实例
--- @param ReturnValue any 绑定回调占位参数
--- @return string 饥饿值与动态上限文本
function PetChoice:Hunger_Text(ReturnValue)
	ugcprint("【PetChoice+Hunger_Text】=== 开始[获取饥饿值文本] ===")
	local currentValue = PlayerControllers and PlayerControllers.PetStateUI and PlayerControllers.PetStateUI.Hunger or 0 -- 当前选中宠物饥饿值
	local displayText = self:BuildPetStatusText(currentValue, "PetHungerMaxAdd", "饥饿值") -- 饥饿值最终显示文本
	ugcprint("【PetChoice+Hunger_Text】数据层: ReturnValue=" .. tostring(ReturnValue) .. ", currentValue=" .. tostring(currentValue) .. ", displayText=" .. tostring(displayText))
	ugcprint("【PetChoice+Hunger_Text】=== [获取饥饿值文本]完毕：成功 ===")
	return displayText
end

--- 获取饥饿值进度比例
--- @param self PetChoice_C 宠物选择界面实例
--- @param ReturnValue any 绑定回调占位参数
--- @return number 饥饿值进度比例
function PetChoice:HungerTi_Percent(ReturnValue)
	ugcprint("【PetChoice+HungerTi_Percent】=== 开始[获取饥饿值进度] ===")
	local currentValue = PlayerControllers and PlayerControllers.PetStateUI and PlayerControllers.PetStateUI.Hunger or 0 -- 当前选中宠物饥饿值
	local percentValue = self:BuildPetStatusPercent(currentValue, "PetHungerMaxAdd", "饥饿值") -- 饥饿值最终进度比例
	ugcprint("【PetChoice+HungerTi_Percent】数据层: ReturnValue=" .. tostring(ReturnValue) .. ", currentValue=" .. tostring(currentValue) .. ", percentValue=" .. tostring(percentValue))
	ugcprint("【PetChoice+HungerTi_Percent】=== [获取饥饿值进度]完毕：成功 ===")
	return percentValue
end

--- 获取清洁值显示文本
--- @param self PetChoice_C 宠物选择界面实例
--- @param ReturnValue any 绑定回调占位参数
--- @return string 清洁值与动态上限文本
function PetChoice:Clean_Text(ReturnValue)
	ugcprint("【PetChoice+Clean_Text】=== 开始[获取清洁值文本] ===")
	local currentValue = PlayerControllers and PlayerControllers.PetStateUI and PlayerControllers.PetStateUI.Clean or 0 -- 当前选中宠物清洁值
	local displayText = self:BuildPetStatusText(currentValue, "PetCleanMaxAdd", "清洁值") -- 清洁值最终显示文本
	ugcprint("【PetChoice+Clean_Text】数据层: ReturnValue=" .. tostring(ReturnValue) .. ", currentValue=" .. tostring(currentValue) .. ", displayText=" .. tostring(displayText))
	ugcprint("【PetChoice+Clean_Text】=== [获取清洁值文本]完毕：成功 ===")
	return displayText
end

--- 获取清洁值进度比例
--- @param self PetChoice_C 宠物选择界面实例
--- @param ReturnValue any 绑定回调占位参数
--- @return number 清洁值进度比例
function PetChoice:CleanTi_Percent(ReturnValue)
	ugcprint("【PetChoice+CleanTi_Percent】=== 开始[获取清洁值进度] ===")
	local currentValue = PlayerControllers and PlayerControllers.PetStateUI and PlayerControllers.PetStateUI.Clean or 0 -- 当前选中宠物清洁值
	local percentValue = self:BuildPetStatusPercent(currentValue, "PetCleanMaxAdd", "清洁值") -- 清洁值最终进度比例
	ugcprint("【PetChoice+CleanTi_Percent】数据层: ReturnValue=" .. tostring(ReturnValue) .. ", currentValue=" .. tostring(currentValue) .. ", percentValue=" .. tostring(percentValue))
	ugcprint("【PetChoice+CleanTi_Percent】=== [获取清洁值进度]完毕：成功 ===")
	return percentValue
end

function PetChoice:Behavior_Text(ReturnValue)
	local PetData = PlayerControllers.PetStateUI.Behavior
	if PetData == 1 then
		return "贴身陪伴"
	elseif PetData == 2 then
		return "安心小憩"
	elseif PetData == 3 then
		return "努力打工"
	else
		return "未知"
	end
end
function PetChoice:Exc_Text(ReturnValue)
	local PetData = tostring(PlayerControllers.PetStateUI.Exp).."/"..tostring(PlayerControllers.PetStateUI.ExpMax)
		return PetData
end
function PetChoice:ExcTiao_Percent(ReturnValue)
	local PetData = PlayerControllers.PetStateUI.Exp
	return PetData / PlayerControllers.PetStateUI.ExpMax
end

function PetChoice:Leve_Text(ReturnValue)
	local PetData = "LV :" .. tostring(PlayerControllers.PetStateUI.Level)
		return PetData
end
function PetChoice:TextBlock_626_Text(ReturnValue)
	local PetData = PlayerControllers.PetStateUI.Behavior
	if PetData == 1 then
		return "放回休息"
	elseif PetData == 2 then
		return "带在身边"
	elseif PetData == 3 then
		return "请先取消打工"
	else
		return "未知"
	end
end
function PetChoice:Button_836_OnClicked()
    -- ugcprint("点击了按钮")
	UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "Warehouse", PlayerControllers.PetStateUI.Behavior, PlayerControllers.PetStateUI.PetActor)
    -- ugcprint("点击了按钮事件发送成功")
end

function PetChoice:Image_283_Brush(ReturnValue)
    local TextureData = PlayerControllers.PetStateUI.TexturePath
    local Texture
    -- 如果TextureData是UObject，直接使用
    if type(TextureData) == "userdata" then
        Texture = TextureData
    elseif type(TextureData) == "string" and TextureData ~= "" then
        -- 字符串路径：加载纹理
        Texture = UGCObjectUtility.LoadObject(TextureData)
    else
        -- nil或空值：使用默认占位图
        local DefaultPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/PhotoUI/Warehouse/t13.t13')
        if DefaultPath then
            Texture = UGCObjectUtility.LoadObject(DefaultPath)
        end
    end
    return {
        ResourceObject = Texture,
        ImageSize = { X=100, Y=100 }
    }
end

-- [Editor Generated Lua] function define End;
return PetChoice
