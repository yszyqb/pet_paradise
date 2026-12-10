---@class UseItemForPet_C:UUserWidget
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
---@field Button_263 UButton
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
---@field Close UButton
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
---@field Image_93 UImage
---@field Image_283 UImage
---@field Image_643 UImage
---@field QuantityLabel UTextBlock
---@field QuantityMaxButton UButton
---@field QuantityMinusButton UButton
---@field QuantityPlusButton UButton
---@field QuantityValueText UTextBlock
---@field TextBlock_41 UTextBlock
---@field TextBlock_134 UTextBlock
--Edit Below--
local UseItemForPet = { bInitDoOnce = false }
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具
local UIUtils = require("Script.Common.UI.UIUtils")

IsPetSelected = false -- 当前是否已选中宠物的兼容状态

--- 获取当前UI所属本地玩家控制器的端侧权限状态。
---@param self UseItemForPet_C 当前UI实例
---@return boolean hasAuthority 当前本地玩家控制器是否具有服务端权限
local PetMasterConfig = require("Script.Common.PetMasterConfig") -- 全 30 宠配置与仓库 36 槽常量真源
local MAX_WAREHOUSE_BUTTON_COUNT = PetMasterConfig.WAREHOUSE_SLOT_COUNT -- UseItemForPet 固定提供了 Button_1..Button_36

--- 安全读取 WarehouseData 数量（ULuaArrayHelper 必须用 :Num()，普通表回退 #）。
---@param controller userdata|nil 玩家控制器
---@return number 仓库宠物数量
local function GetWarehouseCount(controller)
    local warehouseData = controller and controller.WarehouseData or nil
    if not warehouseData then
        return 0
    end
    if warehouseData.Num then
        local ok, count = pcall(function()
            return warehouseData:Num()
        end)
        if ok and type(count) == "number" and count >= 0 then
            return count
        end
    end
    local ok, len = pcall(function()
        return #warehouseData
    end)
    return ok and type(len) == "number" and len >= 0 and len or 0
end

--- 安全获取槽位选中边框控件，兼容 ButtonImage_ / buttonimage_ 两种命名。
---@param widget UseItemForPet_C 当前 UI 实例
---@param index number 1 起始槽位索引
---@return UImage|nil
local function GetSlotButtonImage(widget, index)
    if not widget or type(index) ~= "number" then
        return nil
    end
    return widget["ButtonImage_" .. index] or widget["buttonimage_" .. index]
end

local function GetWidgetAuthority(self)
    local playerController = self and (self.PlayerController or PlayerControllers) or nil -- 当前UI关联的本地玩家控制器
    if playerController and playerController.HasAuthority then
        return playerController:HasAuthority() == true
    end
    return false
end

--- 按仓库索引同步「客户端」选中宠物，口径与仓库UI text1:OnItemSelected 一致。
--- PetStateUI 不是复制属性：服务端 KHDRPC.OnItemSelected 只修改服务端控制器上的 PetStateUI，
--- 客户端若不在本地同步，确认使用时 playerController.PetStateUI.PetActor 恒为 nil 或旧值，
--- 会被 Button_263_OnClicked 的「当前未选中有效宠物」拦下（表现为使用道具失败）。
---@param widget UseItemForPet_C 当前UI实例
---@param index number 宠物仓库索引
---@return AActor|nil petActor 本次选中的宠物Actor（本地权威数据 WarehouseData）
local function SyncSelectedPet(widget, index)
    local controller = widget and (widget.PlayerController or PlayerControllers) or nil -- 当前本地玩家控制器
    local warehouseData = controller and controller.WarehouseData or nil -- 当前玩家宠物仓库数据
    local entry = warehouseData and warehouseData[index] or nil -- 当前索引对应的仓库记录
    local petActor = entry and entry.PetActor or nil -- 本次选中的宠物Actor
    if widget then
        widget.SelectedPetIndex = index -- 当前客户端选中的仓库索引
        widget.SelectedPetActor = petActor -- 当前客户端选中的宠物Actor
    end
    if controller and controller.PetStateUI then
        controller.PetStateUI.TexturePath = entry and (entry.TexturePath or "") or ""
        controller.PetStateUI.Name = entry and (entry.Name or "") or ""
        controller.PetStateUI.PetActor = petActor
    end
    return petActor
end

--- 构造宠物道具使用UI并绑定数量选择交互。
---@return nil 无返回值
function UseItemForPet:Construct()
    LastSelected = 1 -- 默认选中的宠物索引
    --[[ output log disabled ]]
    self.Image_283:BindingProperty("Brush", self.Image_283_Brush, self);
    self.TextBlock_41:BindingProperty("Text", self.TextBlock_41_Text, self);
    self.Close.OnClicked:Add(self.CloseButtonOnClicked, self);
    self.Button_263.OnClicked:Add(self.Button_263_OnClicked, self);
    self.QuantityMinusButton.OnClicked:Add(self.QuantityMinusButton_OnClicked, self)
    self.QuantityPlusButton.OnClicked:Add(self.QuantityPlusButton_OnClicked, self)
    self.QuantityMaxButton.OnClicked:Add(self.QuantityMaxButton_OnClicked, self)
    self.SelectedUseCount = 1 -- 当前客户端选择的使用数量
    self.MaxUseCount = 1 -- 当前客户端可选择的最大使用数量
    self.AllowBatchUse = false -- 当前道具是否允许批量使用
    self.ItemType = nil -- 由 ClientOpenUseItem 下发的权威道具类型，禁止从UI文本反查
    self.SelectedPetIndex = 1 -- 当前客户端选中的仓库宠物索引
    self.SelectedPetActor = nil -- 当前客户端选中的宠物Actor（来自本地 WarehouseData）
    PlayerControllers = UGCGameSystem.GetLocalPlayerController() -- 当前本地玩家控制器兼容引用
    self.PlayerController = PlayerControllers -- 当前本地玩家控制器
    local hasAuthority = GetWidgetAuthority(self) -- 当前本地玩家控制器端侧权限状态
    --[[ output log disabled ]]
    self:RefreshQuantityUI()
    -- 与仓库 text1:OnItemSelected 同一选中口径：先同步客户端 PetStateUI，再发服务端 RPC。
    SyncSelectedPet(self, 1)
    UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "OnItemSelected", 1)
    local IconPath2 = UGCGameSystem.GetUGCResourcesFullPath('TuPian/XuanZheCongWu/XZ10.XZ10')
    local Texture2 = UGCObjectUtility.LoadObject(IconPath2)
    local firstButtonImage = GetSlotButtonImage(self, 1)
    if firstButtonImage then
        firstButtonImage:SetBrushFromTexture(Texture2, true)
        local brush1 = firstButtonImage:GetBrush()
        if brush1 then
            brush1.ImageSize = { X = 221.0, Y = 221.0 }
            firstButtonImage:SetBrush(brush1)
        end
    end
    local warehouseCount = GetWarehouseCount(PlayerControllers)
    local slotCount = math.min(warehouseCount, MAX_WAREHOUSE_BUTTON_COUNT)
    for i = 1, slotCount do
        local button = self["Button_" .. i]
        local itemage = self["Image_" .. i]
        if not PlayerControllers.WarehouseData or not PlayerControllers.WarehouseData[i] then
            break
        end
        local Texture = PlayerControllers.WarehouseData[i].TexturePath
        -- 如果是字符串路径，则加载为UObject；如果是UObject则直接使用；nil则跳过
        if type(Texture) == "string" then
            local FullPath = UGCGameSystem.GetUGCResourcesFullPath(Texture)
            if FullPath then
                Texture = UGCObjectUtility.LoadObject(FullPath)
            end
            if not Texture then
                ugcprint("[UseItemForPet] 警告: 无法加载纹理，索引=" .. tostring(i) .. ", path=" .. tostring(Texture))
            end
        elseif type(Texture) ~= "userdata" then
            Texture = nil  -- 无效类型，置nil跳过
        end

        -- 设置纹理到UI组件（Texture为nil时跳过）
        if itemage and Texture then
            itemage:SetBrushFromTexture(Texture, true)
        elseif not itemage then
            ugcprint("[UseItemForPet] 错误: itemage为nil")
        end
        -- 绑定点击事件：显式固化索引，避免多个按钮闭包共用循环变量导致选中项错位
        if button and button.OnClicked then
            local boundIndex = i
            button.OnClicked:Add(function()
                self:OnItemSelected(boundIndex)
            end)
        end
    end

    for emptyIndex = slotCount + 1, MAX_WAREHOUSE_BUTTON_COUNT do
        local itemage = self["Image_" .. emptyIndex]
        -- 获取纹理路径
        local TexturePath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/TouMingDi.TouMingDi')
        if not TexturePath then
            ugcprint("[UseItemForPet] 警告: 纹理路径不存在，索引=" .. tostring(i))
            return
        end

        local Texture = UGCObjectUtility.LoadObject(TexturePath)
        if not Texture then
            ugcprint("[UseItemForPet] 错误: 无法加载纹理: " .. tostring(TexturePath))
            return
        end

        -- 设置纹理到UI组件
        if itemage then
            itemage:SetBrushFromTexture(Texture, true)
        else
            ugcprint("[UseItemForPet] 错误: itemage为nil")
        end
    end
    --ugcprint("end")

    -- 设置显示层级为1（上层），在text1(层级0)上面显示
    pcall(function()
        UGCWidgetManagerSystem.AddToSlot(self, "UI.UISlot.MainUISlot_Low", 1)
        --[[ output log disabled ]]
    end)
    --[[ output log disabled ]]
    return nil
end

--- 初始化道具名称、数量上限和批量许可。
---@param itemType string 道具显示名称
---@param maxUseCount number 客户端当前可选最大数量
---@param allowBatchUse boolean 是否允许批量使用
---@return nil 无返回值
function UseItemForPet:InitBatchUseData(itemType, maxUseCount, allowBatchUse)
    --[[ output log disabled ]]
    local normalizedMaxUseCount = math.max(1, math.floor(tonumber(maxUseCount) or 1)) -- 规范化后的客户端最大可选数量
    local hasAuthority = GetWidgetAuthority(self) -- 当前本地玩家控制器端侧权限状态
    self.SelectedUseCount = 1 -- 每次打开UI默认使用一个
    self.MaxUseCount = normalizedMaxUseCount -- 本次UI可选择的最大数量
    self.AllowBatchUse = allowBatchUse == true and normalizedMaxUseCount > 1 -- 本次是否显示批量选择器
    self.ItemType = tostring(itemType or "") -- 缓存权威道具类型（与背包使用同一入口下发）
    self.TextBlock_134:SetText(self.ItemType)
    --[[ output log disabled ]]
    self:RefreshQuantityUI()
    --[[ output log disabled ]]
    return nil
end

--- 刷新数量文本和批量选择控件显隐。
---@return nil 无返回值
function UseItemForPet:RefreshQuantityUI()
    --[[ output log disabled ]]
    local selectedUseCount = math.max(1, math.floor(tonumber(self.SelectedUseCount) or 1)) -- 当前选择数量
    local maxUseCount = math.max(1, math.floor(tonumber(self.MaxUseCount) or 1)) -- 当前最大可选数量
    local hasAuthority = GetWidgetAuthority(self) -- 当前本地玩家控制器端侧权限状态
    self.SelectedUseCount = math.min(selectedUseCount, maxUseCount)
    self.QuantityValueText:SetText(tostring(self.SelectedUseCount))
    local quantityVisibility = self.AllowBatchUse and ESlateVisibility.Visible or ESlateVisibility.Collapsed -- 数量选择器目标可见性
    self.QuantityLabel:SetVisibility(quantityVisibility)
    self.QuantityMinusButton:SetVisibility(quantityVisibility)
    self.QuantityValueText:SetVisibility(quantityVisibility)
    self.QuantityPlusButton:SetVisibility(quantityVisibility)
    self.QuantityMaxButton:SetVisibility(quantityVisibility)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return nil
end

--- 修改当前选择数量并限制在1到最大数量之间。
---@param delta number 数量增量
---@return nil 无返回值
function UseItemForPet:ChangeUseCount(delta)
    --[[ output log disabled ]]
    local normalizedDelta = math.floor(tonumber(delta) or 0) -- 规范化后的数量增量
    local maxUseCount = math.max(1, math.floor(tonumber(self.MaxUseCount) or 1)) -- 当前最大可选数量
    local currentUseCount = math.max(1, math.floor(tonumber(self.SelectedUseCount) or 1)) -- 当前选择数量
    local hasAuthority = GetWidgetAuthority(self) -- 当前本地玩家控制器端侧权限状态
    self.SelectedUseCount = math.max(1, math.min(maxUseCount, currentUseCount + normalizedDelta))
    --[[ output log disabled ]]
    self:RefreshQuantityUI()
    --[[ output log disabled ]]
    return nil
end

--- 减少一个使用数量。
---@return nil 无返回值
function UseItemForPet:QuantityMinusButton_OnClicked()
    --[[ output log disabled ]]
    local result = self:ChangeUseCount(-1) -- 减少数量操作结果
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return result
end

--- 增加一个使用数量。
---@return nil 无返回值
function UseItemForPet:QuantityPlusButton_OnClicked()
    --[[ output log disabled ]]
    local result = self:ChangeUseCount(1) -- 增加数量操作结果
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return result
end

--- 将使用数量设置为当前客户端最大值。
---@return nil 无返回值
function UseItemForPet:QuantityMaxButton_OnClicked()
    --[[ output log disabled ]]
    self.SelectedUseCount = math.max(1, math.floor(tonumber(self.MaxUseCount) or 1)) -- 最大按钮设置后的选择数量
    local hasAuthority = GetWidgetAuthority(self) -- 当前本地玩家控制器端侧权限状态
    --[[ output log disabled ]]
    self:RefreshQuantityUI()
    --[[ output log disabled ]]
    return nil
end

function UseItemForPet:OnItemSelected(Index)
    --ugcprint("[text1] 开始执行OnItemSelected函数，Index=" .. tostring(Index))

    -- 与仓库 text1:OnItemSelected 同一选中口径：先在客户端同步选中宠物，再发服务端RPC。
    local selectedPetActor = SyncSelectedPet(self, Index)
    ugcprint("【UseItemForPet+OnItemSelected】数据: Index=" .. tostring(Index) .. ", PetActorValid=" .. tostring(selectedPetActor ~= nil))

    -- 1. 调用RPC
    if not PlayerControllers then
        --ugcprint("[text1] 错误: PlayerControllers为nil")
        return
    end
    UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "OnItemSelected", Index)
    -- 2. 获取宠物纹理路径

    local IconPath2 = UGCGameSystem.GetUGCResourcesFullPath('TuPian/XuanZheCongWu/XZ8.XZ8')
    if not IconPath2 then
        --ugcprint("[text1] 错误: 默认图标路径无效")
        return
    end
    local Texture2 = UGCObjectUtility.LoadObject(IconPath2)
    if not Texture2 then
        --ugcprint("[text1] 错误: 无法加载默认图标")
        return
    end

    -- 6. 设置上次选中按钮图标
    local lastButtonImage = GetSlotButtonImage(self, LastSelected)
    if lastButtonImage then
        lastButtonImage:SetBrushFromTexture(Texture2, true)
        local brushLast = lastButtonImage:GetBrush()
        if brushLast then
            brushLast.ImageSize = { X = 221.0, Y = 221.0 }
            lastButtonImage:SetBrush(brushLast)
        end
    end

    -- 7. 更新LastSelected
    LastSelected = Index

    -- 8. 加载选中图标
    local IconPath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/XuanZheCongWu/XZ10.XZ10')
    if not IconPath then
        --ugcprint("[UseItemForPet] 错误: 选中图标路径无效")
        return
    end
    local Texture = UGCObjectUtility.LoadObject(IconPath)
    if not Texture then
        --ugcprint("[UseItemForPet] 错误: 无法加载选中图标")
        return
    end

    -- 9. 设置当前选中按钮图标
    local currentButtonImage = GetSlotButtonImage(self, Index)
    if currentButtonImage then
        currentButtonImage:SetBrushFromTexture(Texture, true)
        local brushCur = currentButtonImage:GetBrush()
        if brushCur then
            brushCur.ImageSize = { X = 221.0, Y = 221.0 }
            currentButtonImage:SetBrush(brushCur)
        end
    end
end

--- 确认对当前选中宠物使用指定数量的道具。
---@return nil 无返回值
function UseItemForPet:Button_263_OnClicked()
    --[[ output log disabled ]]
    -- 道具类型以 ClientOpenUseItem 下发的 ItemType 为准（与背包使用同一入口），
    -- 不再依赖 TextBlock 文本；仅旧调用（无 InitBatchUseData）时退化读文本。
    local ItemName = self.ItemType
    if not ItemName or ItemName == "" then
        ItemName = self.TextBlock_134:GetText()
    end
    local selectedUseCount = math.max(1, math.floor(tonumber(self.SelectedUseCount) or 1)) -- 当前选择的使用数量
    local playerController = self.PlayerController or PlayerControllers -- 当前本地玩家控制器
    -- 目标宠物优先用本面板选中时缓存的本地权威Actor；退化到仓库选中状态，再退化到1号宠物。
    -- 不能只依赖非复制的 PetStateUI.PetActor：未打开过仓库时它恒为 nil。
    local petActor = self.SelectedPetActor or nil
    if not petActor and playerController and playerController.PetStateUI then
        petActor = playerController.PetStateUI.PetActor or nil
    end
    if not petActor and playerController and playerController.WarehouseData then
        petActor = playerController.WarehouseData[1] and playerController.WarehouseData[1].PetActor or nil
    end
    ugcprint("【UseItemForPet+Button_263_OnClicked】数据: ItemType=" .. tostring(ItemName) .. ", SelectedPetIndex=" .. tostring(self.SelectedPetIndex) .. ", PetActorValid=" .. tostring(petActor ~= nil) .. ", Count=" .. tostring(selectedUseCount))
    local hasAuthority = GetWidgetAuthority(self) -- 当前本地玩家控制器端侧权限状态
    --[[ output log disabled ]]
    if ItemName == "改名卡" then
        local Path = UGCGameSystem.GetUGCResourcesFullPath("Asset/UI/NameUI/NameUIInput.NameUIInput_C") -- 改名卡UI资源完整路径
        local Class = UGCObjectUtility.LoadClass(Path) -- 改名卡UI类
        if not Class then
            ugcprint("【UseItemForPet+Button_263_OnClicked】错误: 无法加载改名卡UI类, Path=" .. tostring(Path))
            ugcprint("【UseItemForPet+Button_263_OnClicked】=== [确认批量使用道具]完毕：改名UI加载失败 ===")
            return nil
        end
        local workingButton = UserWidget.NewWidgetObjectBP(playerController, Class) -- 新建的改名卡UI实例
        if not workingButton then
            ugcprint("【UseItemForPet+Button_263_OnClicked】错误: 改名卡UI实例创建失败")
            ugcprint("【UseItemForPet+Button_263_OnClicked】=== [确认批量使用道具]完毕：改名UI创建失败 ===")
            return nil
        end
        workingButton:AddToViewport(1000)
        UIUtils:RemoveUIInstance("UseItemForPet", self)
        --[[ output log disabled ]]
        return nil
    end
    if not playerController then
        ugcprint("【UseItemForPet+Button_263_OnClicked】错误: 本地玩家控制器为空，无法发送RPC")
        --[[ output log disabled ]]
        return nil
    end
    if not petActor then
        ugcprint("【UseItemForPet+Button_263_OnClicked】错误: 当前未选中有效宠物，拒绝发送RPC")
        --[[ output log disabled ]]
        return nil
    end
    -- 与背包使用完全相同的服务端结算入口：道具类型 + 目标宠物 + 数量；服务端仍做归属与库存权威校验。
    UnrealNetwork.CallUnrealRPC(playerController, playerController, "KHDRPC_Call", "ServerReceiveUseItem", ItemName, petActor, selectedUseCount)
    ugcprint("【UseItemForPet+Button_263_OnClicked】数据: ServerReceiveUseItem已发送, ItemType=" .. tostring(ItemName))
    --[[ output log disabled ]]
    UIUtils:RemoveUIInstance("UseItemForPet", self)
    --[[ output log disabled ]]
    return nil
end

-- [Editor Generated Lua] function define Begin:
function UseItemForPet:CloseButtonOnClicked()
    UIUtils:RemoveUIInstance("UseItemForPet", self)
    local ItemName = self.TextBlock_134:GetText()
    -- UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "NoUseItem", ItemName)
    return nil;
end

-- function UseItemForPet:ServerReceiveUseItem(Type, Actor)
--     --ugcprint("使用物品")
--     local Exp = UGCAttributeSystem.GetGameAttributeValue(Actor, "Experience")
--     if Type == "经验卡小" then
--         --ugcprint("使用经验卡小")
--         UGCAttributeSystem.SetGameAttributeValue(Actor, "Experience", Exp + 1000)
--     elseif Type == "经验卡中" then
--         UGCAttributeSystem.SetGameAttributeValue(Actor, "Experience", Exp + 5000)
--     elseif Type == "经验卡大" then
--         UGCAttributeSystem.SetGameAttributeValue(Actor, "Experience", Exp + 10000)
--     elseif Type == "全能营养" then
--         Actor:StatusChange(100, "Hunger")
--         Actor:StatusChange(100, "Cleanliness")
--         Actor:StatusChange(100, "HP")
--         Actor:StatusChange(100, "Mood")
--     elseif Type == "宠物急救" then
--         Actor:StatusChange(100, "HP")
--     elseif Type == "完美打工卡" then
--         local BuffPath = 'Asset/Blueprint/Prefabs/Buffs/PWc.PWc_C'
--         local BuffClass = UGCObjectUtility.LoadClass(BuffPath)
--         UGCPersistEffectSystem.AddBuffByClass(Actor, BuffClass)
--     end
-- end

-- function UseItemForPet:NoUseItem(ItemName)
--     ugcprint("取消使用物品" .. ItemName)
--     local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerControllers)
--     if ItemName == "经验卡小" then
--         UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310008, 1)
--     elseif ItemName == "经验卡中" then
--         UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310007, 1)
--     elseif ItemName == "经验卡大" then
--         UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310006, 1)
--     elseif ItemName == "全能营养" then
--         UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310009, 1)
--     elseif ItemName == "宠物急救" then
--         UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310011, 1)
--     elseif ItemName == "完美打工卡" then
--         UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310013, 1)
--     end
-- end

function UseItemForPet:Image_283_Brush(ReturnValue)
    local petStateUI = PlayerControllers and PlayerControllers.PetStateUI or nil
    local TextureData = petStateUI and petStateUI.TexturePath or nil
    LimitedLog.UpdateState(self, "Image_283_Brush_LoadFailed", TextureData)
    local Texture
    -- 如果TextureData是UObject，直接使用
    if type(TextureData) == "userdata" then
        Texture = TextureData
    elseif type(TextureData) == "string" and TextureData ~= "" then
        -- 字符串路径：加载纹理
        local IconPath = UGCGameSystem.GetUGCResourcesFullPath(TextureData)
        if IconPath then
            Texture = UGCObjectUtility.LoadObject(IconPath)
        end
        if not Texture then
            LimitedLog.Print(self, "Image_283_Brush_LoadFailed", "[UseItemForPet] 警告: 无法加载宠物图标: " .. tostring(TextureData))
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

function UseItemForPet:TextBlock_41_Text(ReturnValue)
    local petStateUI = PlayerControllers and PlayerControllers.PetStateUI or nil
    return (petStateUI and petStateUI.Name) or ""
end

-- [Editor Generated Lua] function define End;

return UseItemForPet
