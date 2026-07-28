---@class ChonWuFuHua_C:UUserWidget
---@field Button_97 UButton
---@field Button_245 UButton
---@field Image_0 UImage
---@field Image_90 UImage
---@field Image_126 UImage
---@field TextBlock_74 UTextBlock
--Edit Below--
local CF_FWDRPC = require("Script.Blueprint.CF_FWDRPC")
local NewPlayerTutorial = require("Script.Common.Utils.NewPlayerTutorial") -- 新手引导状态机
local ChonWuFuHua = { bInitDoOnce = false }

--- 在首次宠物结果预览关闭后启动新手引导。
--- @return boolean started 是否成功调用引导启动函数
local function BeginTutorialAfterPreviewClose()
    local funcName = "BeginTutorialAfterPreviewClose" -- 当前函数名
    ugcprint("【ChonWuFuHua+" .. funcName .. "】=== 开始[结果预览关闭后启动新手引导] ===")
    local playerController = UGCGameSystem.GetLocalPlayerController() -- 当前本地玩家控制器
    ugcprint("【ChonWuFuHua+" .. funcName .. "】数据: playerController=" .. tostring(playerController))
    if not playerController then
        ugcprint("【ChonWuFuHua+" .. funcName .. "】错误: 无法获取本地玩家控制器，未启动新手引导")
        return false
    end

    local beginOk, beginResult = pcall(function() -- 领养结果关闭后的引导启动保护
        return NewPlayerTutorial.BeginAfterAdopt(playerController)
    end)
    ugcprint("【ChonWuFuHua+" .. funcName .. "】数据: beginOk=" .. tostring(beginOk) .. ", beginResult=" .. tostring(beginResult))
    if not beginOk then
        ugcprint("【ChonWuFuHua+" .. funcName .. "】错误: 新手引导启动调用失败, error=" .. tostring(beginResult))
        return false
    end
    ugcprint("【ChonWuFuHua+" .. funcName .. "】=== [结果预览关闭后启动新手引导]完毕：成功 ===")
    return beginResult == true
end

--- 设置宠物模型名并加载对应的RenderTarget纹理（由父UI ChongWuChouQu 在定时器回调中调用）
--- RT路径格式: Asset/Pet3D/{modelName}2D
---@param modelName string 宠物模型名称
function ChonWuFuHua:SetModelName(modelName)
    ugcprint("【ChonWuFuHua+SetModelName】=== 开始[设置模型名并加载RT] ===")
    ugcprint("【ChonWuFuHua+SetModelName】modelName=" .. tostring(modelName))

    self._modelName = modelName

    -- 构造RT路径: Asset/Pet3D/{modelName}2D
    local RTPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Pet3D/' .. modelName .. '2D')
    ugcprint("【ChonWuFuHua+SetModelName】RTPath=" .. tostring(RTPath))
    local RT = UGCObjectUtility.LoadObject(RTPath)
    if not RT then
        ugcprint("【ChonWuFuHua+SetModelName】错误: 无法加载RenderTarget纹理(" .. tostring(RTPath) .. ")")
        ugcprint("【ChonWuFuHua+SetModelName】=== [设置模型名并加载RT]完毕(失败) ===")
        return
    end

    -- 加载父材质（引擎级材质，处理Alpha=1）
    local ParentMaterialPath = "/Game/UGC/Materials/UGC_Material_ItemCapture.UGC_Material_ItemCapture"
    local parentMaterial = UGCObjectUtility.LoadObject(ParentMaterialPath)
    if not parentMaterial then
        ugcprint("【ChonWuFuHua+SetModelName】错误: 无法加载父材质(" .. tostring(ParentMaterialPath) .. ")，回退到SetBrushFromTexture")
        self.Image_90:SetBrushFromTexture(RT, true)
        self.Image_90:SetColorAndOpacity({ R = 1.0, G = 1.0, B = 1.0, A = 1.0 })
        ugcprint("【ChonWuFuHua+SetModelName】=== [设置模型名并加载RT]完毕(回退) ===")
        return
    end

    -- 创建动态材质实例（MID）
    local MID = KismetMaterialLibrary.CreateDynamicMaterialInstance(self, parentMaterial)
    if not MID then
        ugcprint("【ChonWuFuHua+SetModelName】错误: 无法创建MID")
        ugcprint("【ChonWuFuHua+SetModelName】=== [设置模型名并加载RT]完毕(失败) ===")
        return
    end

    -- 将RenderTarget设给材质的MaPinTexture参数
    MID:SetTextureParameterValue("MainTexture", RT)
    -- 将材质设给UImage
    self.Image_90:SetBrushFromMaterial(MID)
    -- 强制不透明（安全兜底）
    self.Image_90:SetColorAndOpacity({ R = 1.0, G = 1.0, B = 1.0, A = 1.0 })
    ugcprint("【ChonWuFuHua+SetModelName】Image_90已通过MID加载RenderTarget纹理(modelName=" .. tostring(modelName) .. ")")

    -- 创建3D展示模型（直接调用，在客户端本地执行）
    -- 注意：_G在PIE中被隔离，必须用直接调用而非CallUnrealRPC，使模型Actor存在客户端_G中
    -- 这样Tick直接调用旋转时才能在客户端_G中找到该模型
    local PlayerController = UGCGameSystem.GetLocalPlayerController()
    if PlayerController then
        CF_FWDRPC.ClientCreatePreviewModel(PlayerController, modelName)
        ugcprint("【ChonWuFuHua+SetModelName】已通过CF_FWDRPC调用ClientCreatePreviewModel, modelName=" .. tostring(modelName))
    else
        ugcprint("【ChonWuFuHua+SetModelName】错误: 无法获取PlayerController")
    end

    ugcprint("【ChonWuFuHua+SetModelName】=== [设置模型名并加载RT]完毕(成功) ===")
end

function ChonWuFuHua:Construct()
	self:LuaInit();
	-- 加载RenderTarget纹理并通过MID（材质实例动态）设置到Image_90
	ugcprint("【ChonWuFuHua+Construct】=== 开始[构建] ===")
	local RTPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Pet3D/NewTextureRenderTarget2D')
	ugcprint("【ChonWuFuHua+Construct】默认RTPath=" .. tostring(RTPath))
	local RT = UGCObjectUtility.LoadObject(RTPath)
	if RT then
		local ParentMaterialPath = "/Game/UGC/Materials/UGC_Material_ItemCapture.UGC_Material_ItemCapture"
		local parentMaterial = UGCObjectUtility.LoadObject(ParentMaterialPath)
		if parentMaterial then
			local MID = KismetMaterialLibrary.CreateDynamicMaterialInstance(self, parentMaterial)
			if MID then
				MID:SetTextureParameterValue("MainTexture", RT)
				self.Image_90:SetBrushFromMaterial(MID)
				self.Image_90:SetColorAndOpacity({ R = 1.0, G = 1.0, B = 1.0, A = 1.0 })
				ugcprint("【ChonWuFuHua+Construct】默认RT已通过MID加载")
			end
		end
	end
	
	-- 初始化旋转状态（3D模型由SetModelName触发创建）
	self.bRotatingRight = false  -- 是否按住向右旋转
	self.bRotatingLeft = false   -- 是否按住向左旋转
	self.RotateAccumulator = 0.0 -- 旋转时间累积器
	self.RotateInterval = 0.1    -- 旋转间隔（秒）
	self.RotateStepAngle = 15.0  -- 每次旋转角度
	ugcprint("【ChonWuFuHua+Construct】旋转状态已初始化，HasAuthority=" .. tostring(self:HasAuthority()))
	ugcprint("【ChonWuFuHua+Construct】=== [构建]完毕 ===")
end

---Tick函数，每帧执行，检测按钮状态并限频发送旋转
---注意：不用CallUnrealRPC调用，因为SkeletalMesh组件变换不通过网络复制。
---直接调用函数在客户端本地执行旋转，确保立即生效（与temp工作版一致）。
---@param MyGeometry FGeometry 几何信息
---@param InDeltaTime float 帧时间
function ChonWuFuHua:Tick(MyGeometry, InDeltaTime)
	-- 没有按钮按住时跳过
	if not self.bRotatingRight and not self.bRotatingLeft then
		return
	end

	-- 累积时间
	self.RotateAccumulator = (self.RotateAccumulator or 0.0) + InDeltaTime

	-- 达到间隔阈值时发送旋转
	if self.RotateAccumulator >= (self.RotateInterval or 0.1) then
		local stepAngle = 0.0
		if self.bRotatingRight then
			stepAngle = self.RotateStepAngle or 15.0  -- 正数=向右
		elseif self.bRotatingLeft then
			stepAngle = -(self.RotateStepAngle or 15.0)  -- 负数=向左
		end

		local PlayerController = UGCGameSystem.GetLocalPlayerController()
		if PlayerController and stepAngle ~= 0.0 then
			-- 直接调用函数在客户端本地旋转SkeletalMesh（无需RPC路由到服务端）
			CF_FWDRPC.ClientRotatePreviewModel(PlayerController, stepAngle)
			-- ugcprint("【ChonWuFuHua+Tick】发送旋转, angle=" .. tostring(stepAngle))
		end

		-- 重置累积器（保留超出部分避免累积误差）
		self.RotateAccumulator = self.RotateAccumulator - (self.RotateInterval or 0.1)
	end
end

---按下向右旋转按钮：仅设置标记位，由Tick负责实际旋转RPC发送
function ChonWuFuHua:Button_245_OnPressed()
	ugcprint("【ChonWuFuHua+Button_245_OnPressed】=== 开始[按下向右旋转] ===")
	self.bRotatingRight = true
	ugcprint("【ChonWuFuHua+Button_245_OnPressed】bRotatingRight已设为true")
	ugcprint("【ChonWuFuHua+Button_245_OnPressed】=== [按下向右旋转]完毕 ===")
	return nil;
end

---松开向右旋转按钮：清除标记位，Tick检测到双false后停止发送RPC
function ChonWuFuHua:Button_245_OnReleased()
	ugcprint("【ChonWuFuHua+Button_245_OnReleased】=== 开始[松开向右旋转] ===")
	self.bRotatingRight = false
	ugcprint("【ChonWuFuHua+Button_245_OnReleased】bRotatingRight已设为false")
	ugcprint("【ChonWuFuHua+Button_245_OnReleased】=== [松开向右旋转]完毕 ===")
	return nil;
end

---按下向左旋转按钮：仅设置标记位，由Tick负责实际旋转RPC发送
function ChonWuFuHua:Button_97_OnPressed()
	ugcprint("【ChonWuFuHua+Button_97_OnPressed】=== 开始[按下向左旋转] ===")
	self.bRotatingLeft = true
	ugcprint("【ChonWuFuHua+Button_97_OnPressed】bRotatingLeft已设为true")
	ugcprint("【ChonWuFuHua+Button_97_OnPressed】=== [按下向左旋转]完毕 ===")
	return nil;
end

---松开向左旋转按钮：清除标记位，Tick检测到双false后停止发送RPC
function ChonWuFuHua:Button_97_OnReleased()
	ugcprint("【ChonWuFuHua+Button_97_OnReleased】=== 开始[松开向左旋转] ===")
	self.bRotatingLeft = false
	ugcprint("【ChonWuFuHua+Button_97_OnReleased】bRotatingLeft已设为false")
	ugcprint("【ChonWuFuHua+Button_97_OnReleased】=== [松开向左旋转]完毕 ===")
	return nil;
end

---UI关闭时销毁3D展示模型（直接调用，在客户端本地执行，与Create一致）
function ChonWuFuHua:Destruct()
	ugcprint("【ChonWuFuHua+Destruct】=== 开始[销毁3D展示模型] ===")
	local PlayerController = UGCGameSystem.GetLocalPlayerController()
	if PlayerController then
		CF_FWDRPC.ClientDestroyPreviewModel(PlayerController)
		ugcprint("【ChonWuFuHua+Destruct】已通过CF_FWDRPC调用ClientDestroyPreviewModel")
	end
	self.bRotatingRight = false
	self.bRotatingLeft = false
	self.RotateAccumulator = 0.0
	-- 清除UIUtils缓存（防止下次LoadUI返回已销毁的旧widget）
	local UIUtils = require("Script.Common.UI.UIUtils")
	UIUtils.LoadedUIWidgets["ChonWuFuHua"] = nil
	ugcprint("【ChonWuFuHua+Destruct】已清除UIUtils缓存")
	ugcprint("【ChonWuFuHua+Destruct】=== [销毁3D展示模型]完毕 ===")
end

-- [Editor Generated Lua] function define Begin:
function ChonWuFuHua:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.Image_126.OnMouseButtonDownEvent:Bind(self.Image_126_OnMouseButtonDownEvent, self);
	self.TextBlock_74:BindingProperty("Text", self.TextBlock_74_Text, self);
	self.Image_0.OnMouseButtonDownEvent:Bind(self.Image_0_OnMouseButtonDownEvent, self);
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	self.Button_245.OnPressed:Add(self.Button_245_OnPressed, self);
	self.Button_245.OnReleased:Add(self.Button_245_OnReleased, self);
	self.Button_97.OnPressed:Add(self.Button_97_OnPressed, self);
	self.Button_97.OnReleased:Add(self.Button_97_OnReleased, self);
	-- [Editor Generated Lua] BindingEvent End;
end

---点击关闭按钮，隐藏并销毁自身UI，同时通知服务端销毁3D展示模型
function ChonWuFuHua:Image_126_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【ChonWuFuHua+Image_126_OnMouseButtonDownEvent】=== 开始[关闭UI] ===")
	
	-- 重置旋转状态
	self.bRotatingRight = false
	self.bRotatingLeft = false
	self.RotateAccumulator = 0.0
	
	-- 先销毁3D展示模型（直接调用，与Create一致）
	local PlayerController = UGCGameSystem.GetLocalPlayerController()
	if PlayerController then
		CF_FWDRPC.ClientDestroyPreviewModel(PlayerController)
		ugcprint("【ChonWuFuHua+Image_126_OnMouseButtonDownEvent】已通过CF_FWDRPC调用ClientDestroyPreviewModel")
	end

	-- 清除自身UIUtils缓存（防止下次LoadUI返回已销毁的旧widget）
	local UIUtils = require("Script.Common.UI.UIUtils")
	UIUtils.LoadedUIWidgets["ChonWuFuHua"] = nil
	ugcprint("【ChonWuFuHua+Image_126_OnMouseButtonDownEvent】已清除自身UIUtils缓存")

	-- 关闭并销毁父UI ChongWuChouQu（从UIUtils缓存中获取）
	local parentUI = UIUtils.LoadedUIWidgets["ChongWuChouQu"]
	if parentUI then
		ugcprint("【ChonWuFuHua+Image_126_OnMouseButtonDownEvent】找到父UI ChongWuChouQu，关闭中...")
		UGCWidgetManagerSystem.HideWidget(parentUI)
		UGCWidgetManagerSystem.DestroyWidget(parentUI)
		UIUtils.LoadedUIWidgets["ChongWuChouQu"] = nil
		ugcprint("【ChonWuFuHua+Image_126_OnMouseButtonDownEvent】父UI ChongWuChouQu已关闭")
	else
		ugcprint("【ChonWuFuHua+Image_126_OnMouseButtonDownEvent】未找到父UI ChongWuChouQu")
	end
    local tutorialStarted = BeginTutorialAfterPreviewClose() -- 结果预览关闭后启动首次新手引导
    ugcprint("【ChonWuFuHua+Image_126_OnMouseButtonDownEvent】数据: tutorialStarted=" .. tostring(tutorialStarted))
    ugcprint("【ChonWuFuHua+Image_126_OnMouseButtonDownEvent】分支: 结果预览关闭，保留当前商城布局")
	-- 隐藏并销毁自身UI
	UGCWidgetManagerSystem.HideWidget(self)
	ugcprint("【ChonWuFuHua+Image_126_OnMouseButtonDownEvent】已HideWidget")
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【ChonWuFuHua+Image_126_OnMouseButtonDownEvent】已DestroyWidget")
	ugcprint("【ChonWuFuHua+Image_126_OnMouseButtonDownEvent】=== [关闭UI]完毕 ===")
	return nil;
end

--- TextBlock_74 文本绑定：返回宠物展示名称
---@param ReturnValue string 默认返回值
---@return string
function ChonWuFuHua:TextBlock_74_Text(ReturnValue)
	local petName = self._petName or ""
	-- ugcprint("【ChonWuFuHua+TextBlock_74_Text】返回宠物名=" .. tostring(petName))
	return petName;
end

--- 设置宠物展示名称（由父UI ChongWuChouQu 在打开时传入）
---@param petName string 宠物展示名称
function ChonWuFuHua:SetPetName(petName)
	ugcprint("【ChonWuFuHua+SetPetName】petName=" .. tostring(petName))
	self._petName = petName
end

function ChonWuFuHua:Image_0_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
    local tutorialStarted = BeginTutorialAfterPreviewClose() -- 结果预览关闭后启动首次新手引导
    ugcprint("【ChonWuFuHua+Image_0_OnMouseButtonDownEvent】数据: tutorialStarted=" .. tostring(tutorialStarted))
    ugcprint("【ChonWuFuHua+Image_0_OnMouseButtonDownEvent】分支: 结果预览关闭，保留当前商城布局")
	-- 隐藏并销毁自身UI
	UGCWidgetManagerSystem.HideWidget(self)
	ugcprint("【ChonWuFuHua+Image_0_OnMouseButtonDownEvent】已HideWidget")
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【ChonWuFuHua+Image_0_OnMouseButtonDownEvent】已DestroyWidget")
	ugcprint("【ChonWuFuHua+Image_0_OnMouseButtonDownEvent】=== [关闭UI]完毕 ===")
	return nil;
end

-- [Editor Generated Lua] function define End;

return ChonWuFuHua
