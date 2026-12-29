---@class ChongWuChouQu_C:UUserWidget
---@field Image_0 UImage
---@field Image_71 UImage
---@field Image_241 UImage
--Edit Below--
local CF_FWDRPC = require("Script.Blueprint.CF_FWDRPC")
local ChongWuChouQu = { bInitDoOnce = false }
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）
local NewPlayerTutorial = require("Script.Common.Utils.NewPlayerTutorial") -- 新手引导暂停/恢复状态机
local HATCH_RESULT_UI_ZORDER = 1200 -- 孵化结果UI层级，覆盖游戏百科说明UI

local HatchQueueModule = nil -- 孵化队列模块缓存（失败时记住失败，避免每次 require）
--- 惰性获取孵化展示队列；模块不可用时返回 nil，界面仍按单只流程播放。
local function GetHatchQueue()
    if HatchQueueModule == nil then
        local ok, module = pcall(require, "Script.Common.Utils.PetHatchQueue")
        HatchQueueModule = (ok and type(module) == "table") and module or false
    end
    return HatchQueueModule or nil
end

--- 只清理指向自己的 UIUtils 缓存，避免延迟析构把下一只的新控件误清。
local function ClearOwnUICache(uiName, widget)
    local UIUtils = require("Script.Common.UI.UIUtils")
    if UIUtils.LoadedUIWidgets[uiName] == widget then
        UIUtils.LoadedUIWidgets[uiName] = nil
    end
end

--- 当前展示的宠物模型名（由 ClientRPC 传入）
--- FH材质资源（帧序列动画第一帧，MaterialInstanceConstant）
--- FH2材质资源（帧序列动画第二帧/静态图）
--- FH1纹理资源（FH材质内部包裹的Texture2D，作为Material加载失败时的回退）
--- 当前Image_241使用的材质/纹理对象（MaterialInstanceConstant或Texture2D）
--- Image_71是否可见
--- Image_241是否可见
--- ChonWuFuHua是否可见
--- 点击关闭是否已启用（定时器完成后设为true）

function ChongWuChouQu:Construct()
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Enter("ChongWuChouQu") end)
	self:InitMotion()
    --[[ output log disabled ]]

    -- 状态变量初始值：Image_71可见，Image_241隐藏，ChonWuFuHua隐藏
    self._showImage71 = true
    self._showImage241 = false
    self._showChonWuFuHua = false
    self.bCanClose = false
    -- 孵化队列交接状态：Egg 阶段由本界面负责收尾，Preview 阶段移交结果预览 UI。
    self._hatchEventID = ""
    self._hatchPhase = "Egg"
    self._hatchTimerStarted = false
    self._hatchTimerDone = false
    self._destroyed = false

    self:LuaInit()

    -- 切换到商店主界面布局（替换和平精英默认主界面控件）
    --[[ output log disabled ]]

    -- 异步预加载 FH 材质（帧序列动画材质），避免在 Construct/PostLoad 期间同步 LoadObject 引发卡顿或 IsRoutingPostLoad 断言
    local FHPath = UGCGameSystem.GetUGCResourcesFullPath('TuPian/ShanDian/CWFH/FH.FH')
    local FH1Path = UGCGameSystem.GetUGCResourcesFullPath('TuPian/ShanDian/CWFH/FH1.FH1')
    local FH2Path = UGCGameSystem.GetUGCResourcesFullPath('TuPian/ShanDian/CWFH/FH2.FH2')

    local function applyImage241IfActive()
        if self._hatchTimerStarted and self._showImage241 and not self._hatchTimerDone and self.Image_241 then
            self.Image_241:BindingProperty("Brush", nil)
            self.Image_241:BindingProperty("Brush", self.Image_241_Brush, self)
        end
    end

    local function asyncLoadFH1Fallback()
        pcall(UGCObjectUtility.AsyncLoadObject, FH1Path, function(loadedTex)
            if self._destroyed or not UGCObjectUtility.IsObjectValid(self) then
                return
            end
            if loadedTex then
                self.FH1Texture = loadedTex
                if not self._currentImage241Material then
                    self._currentImage241Material = loadedTex
                    applyImage241IfActive()
                end
            end
        end, nil)
    end

    local okFH, errFH = pcall(UGCObjectUtility.AsyncLoadObject, FHPath, function(loadedMat)
        if self._destroyed or not UGCObjectUtility.IsObjectValid(self) then
            return
        end
        if loadedMat then
            self.FHMaterial = loadedMat
            self._currentImage241Material = loadedMat
            applyImage241IfActive()
        else
            ugcprint("【ChongWuChouQu+Construct】FH材质异步加载失败，回退到FH1纹理")
            asyncLoadFH1Fallback()
        end
    end, nil)
    if not okFH then
        ugcprint("【ChongWuChouQu+Construct】FH材质异步加载异常: " .. tostring(errFH))
        asyncLoadFH1Fallback()
    end

    -- 异步预加载 FH2 静态切换材质，避免 OnTimerComplete 销毁前同步 LoadObject 阻塞
    pcall(UGCObjectUtility.AsyncLoadObject, FH2Path, function(loadedFH2)
        if self._destroyed or not UGCObjectUtility.IsObjectValid(self) then
            return
        end
        if loadedFH2 then
            self.FH2Material = loadedFH2
        end
    end, nil)

    --[[ output log disabled ]]
end

function ChongWuChouQu:LuaInit()
    if self.bInitDoOnce then
        return;
    end
    self.bInitDoOnce = true;
    -- [Editor Generated Lua] BindingProperty Begin:
    self.Image_241.OnMouseButtonDownEvent:Bind(self.Image_241_OnMouseButtonDownEvent, self);
    self.Image_71.OnMouseButtonDownEvent:Bind(self.Image_71_OnMouseButtonDownEvent, self);
    self.Image_241:BindingProperty("Brush", self.Image_241_Brush, self);
    self.Image_241:BindingProperty("Visibility", self.Image_241_Visibility, self);
    self.Image_71:BindingProperty("Visibility", self.Image_71_Visibility, self);
	if self.TextBlock_63 then
		self.TextBlock_63:BindingProperty("Text", self.TextBlock_63_Text, self);
		ugcprint("【ChongWuChouQu+LuaInit】TextBlock_63绑定成功")
	else
		ugcprint("【ChongWuChouQu+LuaInit】警告: TextBlock_63为空，跳过文本绑定")
	end
	-- [Editor Generated Lua] BindingProperty End;

    -- [Editor Generated Lua] BindingEvent Begin:
    -- [Editor Generated Lua] BindingEvent End;
end

--- 设置展示的模型名和宠物名（由ClientRPC传入）
---@param modelName string 宠物模型名称
---@param petName string 宠物展示名称
function ChongWuChouQu:SetModelName(modelName, petName)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    self._modelName = modelName
    self._petName = petName or ""
    --[[ output log disabled ]]
end

--- Image_71点击事件：隐藏自身、展示Image_241（FH动画）、启动0.7秒定时器
---@param MyGeometry FGeometry 几何数据
---@param MouseEvent FPointerEvent 鼠标事件
---@param ReturnValue FEventReply 事件回复
function ChongWuChouQu:Image_71_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
    --[[ output log disabled ]]
    --[[ output log disabled ]]

    if self._hatchTimerStarted then
        -- 防重复点击：同一次开蛋只启动一次 0.8 秒定时器
        return nil;
    end
    self._hatchTimerStarted = true

    -- 1. 隐藏Image_71，显示Image_241
    self._showImage71 = false
    self._showImage241 = true
    -- 刷新Image_71可视性绑定
    self.Image_71:BindingProperty("Visibility", nil)
    self.Image_71:BindingProperty("Visibility", self.Image_71_Visibility, self)
    -- 刷新Image_241可视性绑定
    self.Image_241:BindingProperty("Visibility", nil)
    self.Image_241:BindingProperty("Visibility", self.Image_241_Visibility, self)
    --[[ output log disabled ]]

    -- 2. 设置Image_241为FH材质（帧序列动画）
    -- Construct中已加载了FHMaterial或回退到FH1Texture，直接使用_currentImage241Material
    self._currentImage241Material = self._currentImage241Material or self.FH1Texture
    self.Image_241:BindingProperty("Brush", nil)
    self.Image_241:BindingProperty("Brush", self.Image_241_Brush, self)
    if self._currentImage241Material then
        --[[ output log disabled ]]
    else
        ugcprint("【ChongWuChouQu+Image_71_OnMouseButtonDownEvent】错误: FHMaterial/FH1Texture均加载失败，无法设置材质")
    end

    -- 3. 启动0.7秒一次性定时器
    local TimerDelegate = ObjectExtend.CreateDelegate(self, function()
        self:OnTimerComplete()
    end)
    KismetSystemLibrary.K2_SetTimerDelegateForLua(TimerDelegate, self, 0.8, false)
    --[[ output log disabled ]]

    --[[ output log disabled ]]
    return nil;
end

--- 定时器回调：关闭自身并清理缓存，独立打开ChonWuFuHua（3D预览UI）
--- 先打开ChonWuFuHua（盖在GUI上方），再FH2切换（短暂一闪），最后销毁自身
function ChongWuChouQu:OnTimerComplete()
    --[[ output log disabled ]]
    --[[ output log disabled ]]

    if self._hatchTimerDone then
        -- 防重复 timer 完成：同一次开蛋只处理一次
        return
    end
    self._hatchTimerDone = true

    -- 1. 保存_modelName和_petName到局部变量（self即将被销毁）
    local modelName = self._modelName
    local petName = self._petName
    local hatchEventID = tostring(self._hatchEventID or "")

    -- 2. 只清理指向自己的缓存（否则延迟析构会清掉下一只的新控件）
    local UIUtils = require("Script.Common.UI.UIUtils")
    ClearOwnUICache("ChongWuChouQu", self)
    --[[ output log disabled ]]

    -- 3. 在销毁自身前，先独立打开ChonWuFuHua（z-order=1200，盖在百科说明上方）
    -- 必须先开新UI再销毁，因为DestroyWidget(self)后代码不执行（坑15）
    local PlayerController = UGCGameSystem.GetLocalPlayerController()
    local previewOpened = false
    if PlayerController and modelName and modelName ~= "" then
        -- 结果预览缓存预检：已销毁实例会让 LoadUI 的 SetVisibility 探活误判有效。
        -- 明确无效且缓存仍指向旧实例时只清该键新建；查询异常不复用、不清未知实例、不叠层新建。
        local previewCacheUncertain = false -- ChonWuFuHua缓存有效性是否无法确认
        local cachedPreviewUI = UIUtils.LoadedUIWidgets["ChonWuFuHua"] -- 旧结果预览缓存实例
        if cachedPreviewUI then
            local cachedPreviewValidOk, cachedPreviewValid = pcall(function() -- 旧缓存有效性查询结果与返回值
                return UE.IsValid(cachedPreviewUI)
            end)
            if not cachedPreviewValidOk then
                previewCacheUncertain = true
                ugcprint("【ChongWuChouQu+OnTimerComplete】错误: 旧ChonWuFuHua缓存有效性查询异常，本轮不复用也不清缓存, Error=" .. tostring(cachedPreviewValid))
            elseif cachedPreviewValid == false then
                if UIUtils.LoadedUIWidgets["ChonWuFuHua"] == cachedPreviewUI then
                    UIUtils.LoadedUIWidgets["ChonWuFuHua"] = nil
                    ugcprint("【ChongWuChouQu+OnTimerComplete】数据: 清理已失效ChonWuFuHua缓存")
                end
            end
        end
        local chonWuFuHuaUI = nil -- 本次加载的结果预览实例
        if not previewCacheUncertain then
            chonWuFuHuaUI = UIUtils:LoadUI(PlayerController, "ChonWuFuHua", "ChonWuFuHua", HATCH_RESULT_UI_ZORDER)
        end
        if chonWuFuHuaUI then
            -- 事件 ID 交给结果预览：它的任何关闭路径都落到同一幂等 Complete。
            chonWuFuHuaUI._hatchEventID = hatchEventID
            -- SetModelName会加载RT并调用客户端本地ClientCreatePreviewModel
            chonWuFuHuaUI:SetModelName(modelName)
            -- 传递宠物展示名到3D预览UI
            chonWuFuHuaUI:SetPetName(petName)
            previewOpened = true
            --[[ output log disabled ]]
        else
            ugcprint("【ChongWuChouQu+OnTimerComplete】错误: ChonWuFuHua打开失败")
        end
    else
        ugcprint("【ChongWuChouQu+OnTimerComplete】分支: modelName为空，保留开蛋帧动画并跳过不存在的3D预览, PlayerController=" .. tostring(PlayerController))
    end

    -- 3.1 阶段移交：开蛋帧动画 -> 结果预览。移交后不推进队列，必须等结果 UI 关闭。
    if previewOpened then
        self._hatchPhase = "Preview"
        local hatchQueue = GetHatchQueue()
        if hatchQueue then
            hatchQueue.OnEggTransition(PlayerController, hatchEventID)
        end
    end

    -- 4. 切换Image_241为已预加载的FH2材质（ChonWuFuHua已盖在上面，避免销毁前同步LoadObject）
    local FH2Material = self.FH2Material
    if FH2Material then
        self._currentImage241Material = FH2Material
        self.Image_241:BindingProperty("Brush", nil)
        self.Image_241:BindingProperty("Brush", self.Image_241_Brush, self)
        --[[ output log disabled ]]
    elseif self.FH1Texture then
        self._currentImage241Material = self.FH1Texture
        self.Image_241:BindingProperty("Brush", nil)
        self.Image_241:BindingProperty("Brush", self.Image_241_Brush, self)
        --[[ output log disabled ]]
    end

    -- 6. 关闭自身UI
    if PlayerController and (not modelName or modelName == "") then
        -- 无 3D 预览：FH 动画结束即本次事件播放完成（推进队列），随后保留原首次领养引导逻辑。
        local hatchQueue = GetHatchQueue()
        if hatchQueue then
            hatchQueue.Complete(PlayerController, hatchEventID, "Egg", "NoPreview")
        end
        -- 首次领养抽到的宠物若没有 3D 预览（modelName 为空），孵化结果不会经过 ChonWuFuHua，
        -- 需在这里按同样的来源判断启动引导；买蛋/道具/奖励开蛋会因来源标志为 false 被跳过。
        local tutorialStartOk, tutorialStartResult = pcall(function() -- 无3D预览时按开蛋来源启动引导
            return NewPlayerTutorial.BeginAfterAdopt(PlayerController)
        end)
        ugcprint("【ChongWuChouQu+OnTimerComplete】数据: 无3D预览尝试启动首次领养引导, startOk=" .. tostring(tutorialStartOk) .. ", startResult=" .. tostring(tutorialStartResult))
        local resumeOk, resumeError = pcall(function() -- 无3D预览时恢复新手引导
            return NewPlayerTutorial.EndHatchSequence(PlayerController, "ChongWuChouQuNoPreview")
        end)
        ugcprint("【ChongWuChouQu+OnTimerComplete】数据: 无3D预览结束孵化序列, resumeOk=" .. tostring(resumeOk) .. ", resumeError=" .. tostring(resumeError))
    end
    --[[ output log disabled ]]
    pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("ChongWuChouQu") end)
    UGCWidgetManagerSystem.HideWidget(self)
    UGCWidgetManagerSystem.DestroyWidget(self)
    --[[ output log disabled ]]

    --[[ output log disabled ]]
end

--- Image_241点击事件：仅在定时器完成后关闭自身UI
---@param MyGeometry FGeometry 几何数据
---@param MouseEvent FPointerEvent 鼠标事件
---@param ReturnValue FEventReply 事件回复
function ChongWuChouQu:Image_241_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
    --[[ output log disabled ]]
    --[[ output log disabled ]]

    if not self.bCanClose then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return nil;
    end

    --[[ output log disabled ]]
    -- 清除UIUtils缓存（防止下次购买时LoadUI返回已销毁的旧widget）；只清自己
    ClearOwnUICache("ChongWuChouQu", self)
    --[[ output log disabled ]]
    -- 先销毁当前客户端本地3D展示模型
    local PlayerController = UGCGameSystem.GetLocalPlayerController()
    if PlayerController then
        CF_FWDRPC.ClientDestroyPreviewModel(PlayerController)
        --[[ output log disabled ]]
    end

    --[[ output log disabled ]]
    pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("ChongWuChouQu") end)
    UGCWidgetManagerSystem.HideWidget(self)
    UGCWidgetManagerSystem.DestroyWidget(self)
    --[[ output log disabled ]]

    --[[ output log disabled ]]

    return nil;
end

--- Image_241画笔绑定：通过 _currentImage241Material 切换材质/纹理
---@param ReturnValue table 默认返回值
---@return table FSlateBrush
function ChongWuChouQu:Image_241_Brush(ReturnValue)
    return { ResourceObject = self._currentImage241Material };
end

--- ChonWuFuHua可视性绑定：通过 _showChonWuFuHua 控制，默认隐藏
---@param ReturnValue table 默认返回值
---@return number ESlateVisibility
function ChongWuChouQu:ChonWuFuHua_Visibility(ReturnValue)
    if self._showChonWuFuHua then
        return 0; -- ESlateVisibility.Visible
    end
    return 2; -- ESlateVisibility.Hidden
end

--- Image_241可视性绑定：通过 _showImage241 控制，默认隐藏
---@param ReturnValue table 默认返回值
---@return number ESlateVisibility
function ChongWuChouQu:Image_241_Visibility(ReturnValue)
    if self._showImage241 then
        return 0; -- ESlateVisibility.Visible
    end
    return 2; -- ESlateVisibility.Hidden
end

--- Image_71可视性绑定：通过 _showImage71 控制，默认显示
---@param ReturnValue table 默认返回值
---@return number ESlateVisibility
function ChongWuChouQu:Image_71_Visibility(ReturnValue)
    if self._showImage71 then
        return 0; -- ESlateVisibility.Visible
    end
    return 2; -- ESlateVisibility.Hidden
end

function ChongWuChouQu:TextBlock_63_Text(ReturnValue)
	return "";
end

-- [Editor Generated Lua] function define End;

-- [Editor Generated Lua] function define Begin:


--- 动效初始化：面板入场缓动 + 交互反馈绑定。
--- 仅做展示层反馈：BindButton 内部用事件追加（Add）而非覆盖，不影响既有点击逻辑；
--- 面板入场只改渲染属性（缩放/透明度），不触碰任何业务数据。
function ChongWuChouQu:InitMotion()
	UIMotionKit.PlayPanelOpen(self, self)
	-- 抽取结果揭晓：节点解锁式过冲（控件存在时才播，不影响抽取逻辑）
	if self.Image_0 then
		UIMotionKit.PlayNodeUnlock(self, self.Image_0)
	end
end

--- 销毁时释放本界面动效句柄，避免控件销毁后 Tween 回调悬挂。
--- 异常/外部销毁（未移交结果预览）时，按自己的 EventID 完成当前队列事件；已移交 Preview 则不重复推进。
function ChongWuChouQu:Destruct()
	pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("ChongWuChouQu") end)
	self._destroyed = true
	UIMotionKit.Release(self)
    ClearOwnUICache("ChongWuChouQu", self)
    local hatchEventID = tostring(self._hatchEventID or "")
    if hatchEventID == "" or self._hatchPhase ~= "Egg" then
        return
    end
    local hatchQueue = GetHatchQueue()
    local PlayerController = UGCGameSystem.GetLocalPlayerController()
    if hatchQueue and PlayerController then
        hatchQueue.Complete(PlayerController, hatchEventID, "Egg", "ChongWuChouQuDestroyed")
    end
end

return ChongWuChouQu
