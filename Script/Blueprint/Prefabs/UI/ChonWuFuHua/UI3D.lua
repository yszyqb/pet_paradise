---@class UI3D_C:UUserWidget
---@field Button_97 UButton
---@field Button_245 UButton
---@field Image_90 UImage
--Edit Below--
local CF_FWDRPC = require("Script.Blueprint.CF_FWDRPC")
local UI3D = { bInitDoOnce = false }

--- 设置宠物模型名并加载对应的RenderTarget纹理（由父UI ChongWuChouQu 在定时器回调中调用）
--- RT路径格式: Asset/Pet3D/{modelName}2D
---@param modelName string 宠物模型名称
function UI3D:SetModelName(modelName)
    ugcprint("【UI3D+SetModelName】=== 开始[设置模型名并加载RT] ===")
    ugcprint("【UI3D+SetModelName】modelName=" .. tostring(modelName))

    self._modelName = modelName

    -- 构造RT路径: Asset/Pet3D/{modelName}2D
    local RTPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Pet3D/' .. modelName .. '2D')
    ugcprint("【UI3D+SetModelName】RTPath=" .. tostring(RTPath))
    local RT = UGCObjectUtility.LoadObject(RTPath)
    if not RT then
        ugcprint("【UI3D+SetModelName】错误: 无法加载RenderTarget纹理(" .. tostring(RTPath) .. ")")
        ugcprint("【UI3D+SetModelName】=== [设置模型名并加载RT]完毕(失败) ===")
        return
    end

    -- 加载父材质（引擎级材质，处理Alpha=1）
    local ParentMaterialPath = "/Game/UGC/Materials/UGC_Material_ItemCapture.UGC_Material_ItemCapture"
    local parentMaterial = UGCObjectUtility.LoadObject(ParentMaterialPath)
    if not parentMaterial then
        ugcprint("【UI3D+SetModelName】错误: 无法加载父材质(" .. tostring(ParentMaterialPath) .. ")，回退到SetBrushFromTexture")
        self.Image_90:SetBrushFromTexture(RT, true)
        self.Image_90:SetColorAndOpacity({ R = 1.0, G = 1.0, B = 1.0, A = 1.0 })
        ugcprint("【UI3D+SetModelName】=== [设置模型名并加载RT]完毕(回退) ===")
        return
    end

    -- 创建动态材质实例（MID）
    local MID = KismetMaterialLibrary.CreateDynamicMaterialInstance(self, parentMaterial)
    if not MID then
        ugcprint("【UI3D+SetModelName】错误: 无法创建MID")
        ugcprint("【UI3D+SetModelName】=== [设置模型名并加载RT]完毕(失败) ===")
        return
    end

    -- 将RenderTarget设给材质的MaPinTexture参数
    MID:SetTextureParameterValue("MainTexture", RT)
    -- 将材质设给UImage
    self.Image_90:SetBrushFromMaterial(MID)
    -- 强制不透明（安全兜底）
    self.Image_90:SetColorAndOpacity({ R = 1.0, G = 1.0, B = 1.0, A = 1.0 })
    ugcprint("【UI3D+SetModelName】Image_90已通过MID加载RenderTarget纹理(modelName=" .. tostring(modelName) .. ")")

    -- 创建3D展示模型（直接调用，在客户端本地执行）
    -- 注意：_G在PIE中被隔离，必须用直接调用而非CallUnrealRPC，使模型Actor存在客户端_G中
    -- 这样Tick直接调用旋转时才能在客户端_G中找到该模型
    local PlayerController = UGCGameSystem.GetLocalPlayerController()
    if PlayerController then
        CF_FWDRPC.ClientCreatePreviewModel(PlayerController, modelName)
        ugcprint("【UI3D+SetModelName】已通过CF_FWDRPC调用ClientCreatePreviewModel, modelName=" .. tostring(modelName))
    else
        ugcprint("【UI3D+SetModelName】错误: 无法获取PlayerController")
    end

    ugcprint("【UI3D+SetModelName】=== [设置模型名并加载RT]完毕(成功) ===")
end

--- 绑定旋转按钮事件，使用bRotationButtonsBound标志防止重复绑定
--- 此为独立函数，供Construct和父Widget（如text1）显式调用，解决子Widget Construct不触发的问题
function UI3D:BindRotationButtons()
    if self.bRotationButtonsBound then
        return
    end
    self.bRotationButtonsBound = true
    ugcprint("【UI3D+BindRotationButtons】绑定旋转按钮事件")
    self.Button_245.OnPressed:Add(self.Button_245_OnPressed, self);
    self.Button_245.OnReleased:Add(self.Button_245_OnReleased, self);
    self.Button_97.OnPressed:Add(self.Button_97_OnPressed, self);
    self.Button_97.OnReleased:Add(self.Button_97_OnReleased, self);
end

function UI3D:Construct()
	self:LuaInit();
	self:BindRotationButtons()
	-- 加载RenderTarget纹理并通过MID（材质实例动态）设置到Image_90
	ugcprint("【UI3D+Construct】=== 开始[构建] ===")
	local RTPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Pet3D/NewTextureRenderTarget2D')
	ugcprint("【UI3D+Construct】默认RTPath=" .. tostring(RTPath))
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
				ugcprint("【UI3D+Construct】默认RT已通过MID加载")
			end
		end
	end
	
	-- 初始化旋转状态（3D模型由SetModelName触发创建）
	self.bRotatingRight = false  -- 是否按住向右旋转
	self.bRotatingLeft = false   -- 是否按住向左旋转
	self.RotateAccumulator = 0.0 -- 旋转时间累积器
	self.RotateInterval = 0.1    -- 旋转间隔（秒）
	self.RotateStepAngle = 15.0  -- 每次旋转角度
	ugcprint("【UI3D+Construct】旋转状态已初始化，HasAuthority=" .. tostring(self:HasAuthority()))
	ugcprint("【UI3D+Construct】=== [构建]完毕 ===")
end

---Tick函数，每帧执行，检测按钮状态并限频发送旋转
---注意：不用CallUnrealRPC调用，因为SkeletalMesh组件变换不通过网络复制。
---直接调用函数在客户端本地执行旋转，确保立即生效（与temp工作版一致）。
---@param MyGeometry FGeometry 几何信息
---@param InDeltaTime float 帧时间
function UI3D:Tick(MyGeometry, InDeltaTime)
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
			-- ugcprint("【UI3D+Tick】发送旋转, angle=" .. tostring(stepAngle))
		end

		-- 重置累积器（保留超出部分避免累积误差）
		self.RotateAccumulator = self.RotateAccumulator - (self.RotateInterval or 0.1)
	end
end

---按下向右旋转按钮：仅设置标记位，由Tick负责实际旋转RPC发送
function UI3D:Button_245_OnPressed()
	ugcprint("【UI3D+Button_245_OnPressed】=== 开始[按下向右旋转] ===")
	self.bRotatingRight = true
	ugcprint("【UI3D+Button_245_OnPressed】bRotatingRight已设为true")
	ugcprint("【UI3D+Button_245_OnPressed】=== [按下向右旋转]完毕 ===")
	return nil;
end

---松开向右旋转按钮：清除标记位，Tick检测到双false后停止发送RPC
function UI3D:Button_245_OnReleased()
	ugcprint("【UI3D+Button_245_OnReleased】=== 开始[松开向右旋转] ===")
	self.bRotatingRight = false
	ugcprint("【UI3D+Button_245_OnReleased】bRotatingRight已设为false")
	ugcprint("【UI3D+Button_245_OnReleased】=== [松开向右旋转]完毕 ===")
	return nil;
end

---按下向左旋转按钮：仅设置标记位，由Tick负责实际旋转RPC发送
function UI3D:Button_97_OnPressed()
	ugcprint("【UI3D+Button_97_OnPressed】=== 开始[按下向左旋转] ===")
	self.bRotatingLeft = true
	ugcprint("【UI3D+Button_97_OnPressed】bRotatingLeft已设为true")
	ugcprint("【UI3D+Button_97_OnPressed】=== [按下向左旋转]完毕 ===")
	return nil;
end

---松开向左旋转按钮：清除标记位，Tick检测到双false后停止发送RPC
function UI3D:Button_97_OnReleased()
	ugcprint("【UI3D+Button_97_OnReleased】=== 开始[松开向左旋转] ===")
	self.bRotatingLeft = false
	ugcprint("【UI3D+Button_97_OnReleased】bRotatingLeft已设为false")
	ugcprint("【UI3D+Button_97_OnReleased】=== [松开向左旋转]完毕 ===")
	return nil;
end

---UI关闭时销毁3D展示模型（直接调用，在客户端本地执行，与Create一致）
function UI3D:Destruct()
	ugcprint("【UI3D+Destruct】=== 开始[销毁3D展示模型] ===")
	local PlayerController = UGCGameSystem.GetLocalPlayerController()
	if PlayerController then
		CF_FWDRPC.ClientDestroyPreviewModel(PlayerController)
		ugcprint("【UI3D+Destruct】已通过CF_FWDRPC调用ClientDestroyPreviewModel")
	end
	self.bRotatingRight = false
	self.bRotatingLeft = false
	self.RotateAccumulator = 0.0
	-- 清除UIUtils缓存（防止下次LoadUI返回已销毁的旧widget）
	local UIUtils = require("Script.Common.UI.UIUtils")
	UIUtils.LoadedUIWidgets["UI3D"] = nil
	ugcprint("【UI3D+Destruct】已清除UIUtils缓存")
	ugcprint("【UI3D+Destruct】=== [销毁3D展示模型]完毕 ===")
end

-- [Editor Generated Lua] function define Begin:
function UI3D:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.Image_126.OnMouseButtonDownEvent:Bind(self.Image_126_OnMouseButtonDownEvent, self);
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:

	-- [Editor Generated Lua] BindingEvent End;
end

---点击关闭按钮，隐藏并销毁自身UI，同时通知服务端销毁3D展示模型
function UI3D:Image_126_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	ugcprint("【UI3D+Image_126_OnMouseButtonDownEvent】=== 开始[关闭UI] ===")
	
	-- 重置旋转状态
	self.bRotatingRight = false
	self.bRotatingLeft = false
	self.RotateAccumulator = 0.0
	
	-- 先销毁3D展示模型（直接调用，与Create一致）
	local PlayerController = UGCGameSystem.GetLocalPlayerController()
	if PlayerController then
		CF_FWDRPC.ClientDestroyPreviewModel(PlayerController)
		ugcprint("【UI3D+Image_126_OnMouseButtonDownEvent】已通过CF_FWDRPC调用ClientDestroyPreviewModel")
	end

	-- 清除自身UIUtils缓存（防止下次LoadUI返回已销毁的旧widget）
	local UIUtils = require("Script.Common.UI.UIUtils")
	UIUtils.LoadedUIWidgets["UI3D"] = nil
	ugcprint("【UI3D+Image_126_OnMouseButtonDownEvent】已清除自身UIUtils缓存")

	-- 关闭并销毁父UI ChongWuChouQu（从UIUtils缓存中获取）
	local parentUI = UIUtils.LoadedUIWidgets["ChongWuChouQu"]
	if parentUI then
		ugcprint("【UI3D+Image_126_OnMouseButtonDownEvent】找到父UI ChongWuChouQu，关闭中...")
		UGCWidgetManagerSystem.HideWidget(parentUI)
		UGCWidgetManagerSystem.DestroyWidget(parentUI)
		UIUtils.LoadedUIWidgets["ChongWuChouQu"] = nil
		ugcprint("【UI3D+Image_126_OnMouseButtonDownEvent】父UI ChongWuChouQu已关闭")
	else
		ugcprint("【UI3D+Image_126_OnMouseButtonDownEvent】未找到父UI ChongWuChouQu")
	end

	-- 隐藏并销毁自身UI
	UGCWidgetManagerSystem.HideWidget(self)
	ugcprint("【UI3D+Image_126_OnMouseButtonDownEvent】已HideWidget")
	UGCWidgetManagerSystem.DestroyWidget(self)
	ugcprint("【UI3D+Image_126_OnMouseButtonDownEvent】已DestroyWidget")
	ugcprint("【UI3D+Image_126_OnMouseButtonDownEvent】=== [关闭UI]完毕 ===")
	return nil;
end

-- [Editor Generated Lua] function define End;

return UI3D
