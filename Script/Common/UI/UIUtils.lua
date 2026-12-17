---@module 'UIUtils'
---@author 玩家自定义
---@description UI管理工具类，提供通用的UI加载、管理和销毁功能
local UIUtils = {}

local VISIBILITY = {
    VISIBLE = 0,
    HIDDEN = 1,
    COLLAPSED = 2,
}

local DEFAULT_ZORDER = 0

local PATH_TEMPLATE = {
    WITH_TYPE = "Asset/Blueprint/Prefabs/UI/%s/%s.%s_C",
    WITHOUT_TYPE = "Asset/Blueprint/Prefabs/UI/%s.%s_C",
}

UIUtils.LoadedUIWidgets = {}
UIUtils.CachedUIClasses = {}
UIUtils.CachedAssets = {}

local function GenerateUIPath(UIName, UIPathOrType)
    if UIPathOrType and type(UIPathOrType) == "string" then
        if string.find(UIPathOrType, '%.') then
            return UIPathOrType
        end
        return string.format(PATH_TEMPLATE.WITH_TYPE, UIPathOrType, UIName, UIName)
    end
    return string.format(PATH_TEMPLATE.WITHOUT_TYPE, UIName, UIName)
end

local function IsServer(Context)
    return Context and Context.HasAuthority and Context:HasAuthority()
end

local function GetLocalPlayerController()
    local PC = UGCGameSystem.GetLocalPlayerController()
    if not PC then
        --[[ output log disabled ]]
    end
    return PC
end

local function LoadUIClass(uiPath)
    local UIClass = UIUtils.CachedUIClasses[uiPath]
    if UIClass then
        return UIClass
    end
    
    local fullPath = UGCGameSystem.GetUGCResourcesFullPath(uiPath)
    UIClass = UE.LoadClass(fullPath)
    
    if UIClass then
        UIUtils.CachedUIClasses[uiPath] = UIClass
    else
        ugcprint("[UIUtils] 加载UI类失败: " .. tostring(fullPath))
    end
    
    return UIClass
end

local function CreateUIWidget(UIClass, zOrder)
    local PC = GetLocalPlayerController()
    if not PC then
        return nil
    end
    
    local UIWidget = UserWidget.NewWidgetObjectBP(PC, UIClass)
    if not UIWidget then
        ugcprint("[UIUtils] 创建UI实例失败")
        return nil
    end
    
    UIWidget:AddToViewport(tonumber(zOrder) or DEFAULT_ZORDER)
    return UIWidget
end

function UIUtils:LoadUI(Context, UIName, UIPathOrType, zOrder)
    if not Context or not UIName or type(UIName) ~= "string" then
        --[[ output log disabled ]]
        return nil
    end
    
    if IsServer(Context) then
        return nil
    end
    
    local existingUI = self.LoadedUIWidgets[UIName]
    if existingUI then
        local existingUIValid = false
        local existingUICallOk = pcall(function()
            if existingUI.SetVisibility then
                existingUI:SetVisibility(VISIBILITY.VISIBLE)
                existingUIValid = true
            end
        end)
        if existingUICallOk and existingUIValid then
            return existingUI
        end
        --[[ output log disabled ]]
        self.LoadedUIWidgets[UIName] = nil
    end
    
    local uiPath = GenerateUIPath(UIName, UIPathOrType)
    local UIClass = LoadUIClass(uiPath)
    if not UIClass then
        return nil
    end
    
    local UIWidget = CreateUIWidget(UIClass, zOrder)
    if not UIWidget then
        return nil
    end
    
    self.LoadedUIWidgets[UIName] = UIWidget
    return UIWidget
end

function UIUtils:PreloadUI(UIName, UIPathOrType)
    if not UIName or type(UIName) ~= "string" then
        --[[ output log disabled ]]
        return false
    end
    
    local uiPath = GenerateUIPath(UIName, UIPathOrType)
    
    if self.CachedUIClasses[uiPath] then
        return true
    end
    
    local UIClass = LoadUIClass(uiPath)
    return UIClass ~= nil
end

function UIUtils:PreloadUIs(configs)
    if type(configs) ~= "table" then
        return 0, 0
    end
    
    local totalCount = #configs
    local successCount = 0
    
    for _, config in ipairs(configs) do
        if self:PreloadUI(config.name, config.type) then
            successCount = successCount + 1
        end
    end
    
    return successCount, totalCount
end

function UIUtils:PreloadAssetByPath(assetPath)
    if not assetPath or type(assetPath) ~= "string" then
        --[[ output log disabled ]]
        return false
    end
    
    if self.CachedAssets[assetPath] then
        return true
    end
    
    local fullPath = UGCGameSystem.GetUGCResourcesFullPath(assetPath)
    local loadedAsset = UE.LoadClass(fullPath)
    
    if loadedAsset then
        self.CachedAssets[assetPath] = loadedAsset
        return true
    end
    
    ugcprint("[UIUtils] PreloadAssetByPath: 加载失败: " .. tostring(fullPath))
    return false
end

function UIUtils:GetLoadedUI(UIName)
    if type(UIName) ~= "string" then
        return nil
    end
    return self.LoadedUIWidgets[UIName]
end

function UIUtils:IsUILoaded(UIName)
    return self.LoadedUIWidgets[UIName] ~= nil
end

function UIUtils:SetUIVisibility(UIName, visible)
    local ui = self:GetLoadedUI(UIName)
    if not ui or not ui.SetVisibility then
        return false
    end
    
    ui:SetVisibility(visible and VISIBILITY.VISIBLE or VISIBILITY.HIDDEN)
    return true
end

function UIUtils:ShowUI(UIName)
    return self:SetUIVisibility(UIName, true)
end

function UIUtils:HideUI(UIName)
    return self:SetUIVisibility(UIName, false)
end

--- 按UI名称和指定实例安全销毁控件，避免重复销毁或误销毁其他实例。
---@param UIName string UI名称。
---@param UIWidget userdata|nil 指定UI实例。
---@return boolean 是否处理了UI实例。
function UIUtils:RemoveUIInstance(UIName, UIWidget)
    if type(UIName) ~= "string" then
        return false
    end

    local cachedUIWidget = self.LoadedUIWidgets[UIName]
    if UIWidget and cachedUIWidget and cachedUIWidget ~= UIWidget then
        --[[ output log disabled ]]
        return false
    end
    UIWidget = UIWidget or cachedUIWidget
    if not UIWidget then
        return false
    end

    if cachedUIWidget == UIWidget then
        self.LoadedUIWidgets[UIName] = nil
    end

    -- 1. 先隐藏控件
    pcall(function()
        UGCWidgetManagerSystem.HideWidget(UIWidget)
    end)
    -- 2. 从挂点槽移除
    pcall(function()
        UGCWidgetManagerSystem.RemoveFromSlot(UIWidget)
    end)
    -- 3. 从视口移除
    pcall(function()
        UIWidget:RemoveFromViewport()
    end)
    -- 4. 销毁控件实例
    pcall(function()
        UGCWidgetManagerSystem.DestroyWidget(UIWidget)
    end)
    return true
end

--- 按UI名称销毁当前缓存实例。
---@param UIName string UI名称。
---@return boolean 是否处理了UI实例。
function UIUtils:RemoveUI(UIName)
    return self:RemoveUIInstance(UIName, nil)
end

--- 检查控件实例是否仍可调用，供清理残留控件时使用。
---@param UIWidget userdata 控件实例。
---@return boolean 控件是否有效。
function UIUtils:IsWidgetValid(UIWidget)
    if not UIWidget then
        return false
    end
    -- 纯查询：直接返回UE.IsValid结果，不再用SetVisibility探测。
    -- 旧实现每次判定都会把控件设为HIDDEN(1，实际为Collapsed)；仓库定时器每秒调用一次，
    -- 导致仍挂在UI挂点上的窗口被反复折叠，表现为"仓库打开了却看不到"。
    -- 实测对已销毁的text1_C(invalid)调用SetVisibility只打日志不抛错、pcall仍返回true，
    -- 所以不能把"调用不报错"当作有效。
    if UE and UE.IsValid then
        local validOk, valid = pcall(function() return UE.IsValid(UIWidget) end)
        if validOk then
            return valid == true
        end
    end
    -- UE.IsValid不可用或查询异常时，退回已核实的UGCObjectUtility.IsObjectValid；两者都不可用则按无效处理。
    local objectValidOk, objectValid = pcall(function()
        return UGCObjectUtility.IsObjectValid(UIWidget)
    end)
    return objectValidOk and objectValid == true
end

function UIUtils:RemoveAllUI()
    local count = 0
    
    for UIName in pairs(self.LoadedUIWidgets) do
        if self:RemoveUI(UIName) then
            count = count + 1
        end
    end
    
    return count
end

function UIUtils:ClearAllCache()
    self.CachedUIClasses = {}
    self.CachedAssets = {}
end

--- 选宠卡只缩短显示，不截断角色等级、升级计算或存档。
function UIUtils.PetChoiceLevelText(state)
    local level = tonumber(state and state.Level)
    if not level or level ~= level or level < 0 then return "Lv. --" end
    if level >= 100000 then return "Lv. 99999+" end
    return "Lv. " .. tostring(math.floor(level))
end

--- 四个选宠页的 Image_237 都是 428×83，旧 XZ5 将 LEVEL、EXP 和横线烘在一起。
--- 在首帧绑定之前换同套无字底板；保持原卡尺寸和深灰色，不改共享纹理。
function UIUtils.ApplyPetChoiceHeader(view)
    local panel = view.Image_237
    if panel then
        local ok = pcall(function()
            local path = UGCGameSystem.GetUGCResourcesFullPath("TuPian/XuanZheCongWu/XZ7.XZ7")
            local plate = path and UGCObjectUtility.LoadObject(path)
            if not plate then error("XZ7") end
            panel:SetBrushFromTexture(plate, false)
            panel:SetColorAndOpacity({R=0.098, G=0.109, B=0.130, A=1})
        end)
        if ok then
            pcall(function() panel:SetVisibility(ESlateVisibility.HitTestInvisible) end)
        else
            -- 资源未载入时也不能把旧 EXP 暴露出来。
            pcall(function() panel:SetVisibility(ESlateVisibility.Collapsed) end)
            ugcprint("[PetChoice] 无字底板加载失败")
        end
    end

    local function place(widget, x, y, width, size)
        if not widget then return end
        local ok, err = pcall(function()
            local font = widget.Font
            if font.Size ~= size then
                font.Size = size
                widget:SetFont(font)
            end
            local slot = widget.Slot
            slot:SetSize({X=width, Y=44})
            slot:SetPosition({X=x, Y=y})
        end)
        if not ok then ugcprint("[PetChoice] 选宠卡排版失败: " .. tostring(err)) end
    end
    place(view.LV, 1328, 168, 160, 18)
    place(view.Name, 1496, 164, 224, 22)
end

return UIUtils
