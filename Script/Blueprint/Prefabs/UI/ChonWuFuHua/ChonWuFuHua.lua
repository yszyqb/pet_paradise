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
    --[[ output log disabled ]]
    local playerController = UGCGameSystem.GetLocalPlayerController() -- 当前本地玩家控制器
    --[[ output log disabled ]]
    if not playerController then
        ugcprint("【ChonWuFuHua+" .. funcName .. "】错误: 无法获取本地玩家控制器，未启动新手引导")
        return false
    end

    local beginOk, beginResult = pcall(function() -- 领养结果关闭后的引导启动保护
        return NewPlayerTutorial.BeginAfterAdopt(playerController)
    end)
    --[[ output log disabled ]]
    if not beginOk then
        ugcprint("【ChonWuFuHua+" .. funcName .. "】错误: 新手引导启动调用失败, error=" .. tostring(beginResult))
        return false
    end
    --[[ output log disabled ]]
    return beginResult == true
end

--- 设置宠物模型名并加载对应的RenderTarget纹理（由父UI ChongWuChouQu 在定时器回调中调用）
--- RT路径格式: Asset/Pet3D/{modelName}2D
---@param modelName string 宠物模型名称
function ChonWuFuHua:SetModelName(modelName)
    --[[ output log disabled ]]
    --[[ output log disabled ]]

    self._modelName = modelName

    -- 构造RT路径: Asset/Pet3D/{modelName}2D
    local RTPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Pet3D/' .. modelName .. '2D')
    --[[ output log disabled ]]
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
        --[[ output log disabled ]]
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
    --[[ output log disabled ]]

    -- 创建3D展示模型（直接调用，在客户端本地执行）
    -- 注意：_G在PIE中被隔离，必须用直接调用而非CallUnrealRPC，使模型Actor存在客户端_G中
    -- 这样Tick直接调用旋转时才能在客户端_G中找到该模型
    local PlayerController = UGCGameSystem.GetLocalPlayerController()
    if PlayerController then
        CF_FWDRPC.ClientCreatePreviewModel(PlayerController, modelName)
        --[[ output log disabled ]]
    else
        ugcprint("【ChonWuFuHua+SetModelName】错误: 无法获取PlayerController")
    end

    --[[ output log disabled ]]
end

function ChonWuFuHua:Construct()
	self:LuaInit();
	-- 加载RenderTarget纹理并通过MID（材质实例动态）设置到Image_90
	--[[ output log disabled ]]
	local RTPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Pet3D/NewTextureRenderTarget2D')
	--[[ output log disabled ]]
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
				--[[ output log disabled ]]
			end
		end
	end
	
	-- 初始化旋转状态（3D模型由SetModelName触发创建）
	self.bRotatingRight = false  -- 是否按住向右旋转
	self.bRotatingLeft = false   -- 是否按住向左旋转
	self.RotateAccumulator = 0.0 -- 旋转时间累积器
	self.RotateInterval = 0.1    -- 旋转间隔（秒）
	self.RotateStepAngle = 15.0  -- 每次旋转角度
	--[[ output log disabled ]]
	--[[ output log disabled ]]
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
	--[[ output log disabled ]]
	self.bRotatingRight = true
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	return nil;
end

---松开向右旋转按钮：清除标记位，Tick检测到双false后停止发送RPC
function ChonWuFuHua:Button_245_OnReleased()
	--[[ output log disabled ]]
	self.bRotatingRight = false
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	return nil;
end

---按下向左旋转按钮：仅设置标记位，由Tick负责实际旋转RPC发送
function ChonWuFuHua:Button_97_OnPressed()
	--[[ output log disabled ]]
	self.bRotatingLeft = true
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	return nil;
end

---松开向左旋转按钮：清除标记位，Tick检测到双false后停止发送RPC
function ChonWuFuHua:Button_97_OnReleased()
	--[[ output log disabled ]]
	self.bRotatingLeft = false
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	return nil;
end

---UI关闭时销毁3D展示模型（直接调用，在客户端本地执行，与Create一致）
function ChonWuFuHua:Destruct()
	--[[ output log disabled ]]
	local PlayerController = UGCGameSystem.GetLocalPlayerController()
	if PlayerController then
		CF_FWDRPC.ClientDestroyPreviewModel(PlayerController)
		local resumeOk, resumeError = pcall(function() -- 预览销毁兜底恢复新手引导
			return NewPlayerTutorial.EndHatchSequence(PlayerController, "ChonWuFuHuaDestruct")
		end)
		ugcprint("【ChonWuFuHua+Destruct】数据: 孵化预览销毁恢复引导, resumeOk=" .. tostring(resumeOk) .. ", resumeError=" .. tostring(resumeError))
		--[[ output log disabled ]]
	end
	self.bRotatingRight = false
	self.bRotatingLeft = false
	self.RotateAccumulator = 0.0
	-- 清除UIUtils缓存（防止下次LoadUI返回已销毁的旧widget）
	local UIUtils = require("Script.Common.UI.UIUtils")
	UIUtils.LoadedUIWidgets["ChonWuFuHua"] = nil
	--[[ output log disabled ]]
	--[[ output log disabled ]]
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
	--[[ output log disabled ]]
	
	-- 重置旋转状态
	self.bRotatingRight = false
	self.bRotatingLeft = false
	self.RotateAccumulator = 0.0
	
	-- 先销毁3D展示模型（直接调用，与Create一致）
	local PlayerController = UGCGameSystem.GetLocalPlayerController()
	if PlayerController then
		CF_FWDRPC.ClientDestroyPreviewModel(PlayerController)
		--[[ output log disabled ]]
	end

	-- 清除自身UIUtils缓存（防止下次LoadUI返回已销毁的旧widget）
	local UIUtils = require("Script.Common.UI.UIUtils")
	UIUtils.LoadedUIWidgets["ChonWuFuHua"] = nil
	--[[ output log disabled ]]

	-- 关闭并销毁父UI ChongWuChouQu（从UIUtils缓存中获取）
	local parentUI = UIUtils.LoadedUIWidgets["ChongWuChouQu"]
	if parentUI then
		--[[ output log disabled ]]
		UGCWidgetManagerSystem.HideWidget(parentUI)
		UGCWidgetManagerSystem.DestroyWidget(parentUI)
		UIUtils.LoadedUIWidgets["ChongWuChouQu"] = nil
		--[[ output log disabled ]]
	else
		--[[ output log disabled ]]
	end
    local tutorialStarted = BeginTutorialAfterPreviewClose() -- 结果预览关闭后启动首次新手引导
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    local hatchResumeOk, hatchResumeError = pcall(function() -- 预览关闭后恢复孵化期间延迟的引导
        return NewPlayerTutorial.EndHatchSequence(PlayerController, "ChonWuFuHuaClose")
    end)
    ugcprint("【ChonWuFuHua+Image_126_OnMouseButtonDownEvent】数据: 孵化预览关闭恢复引导, resumeOk=" .. tostring(hatchResumeOk) .. ", resumeError=" .. tostring(hatchResumeError) .. ", tutorialStarted=" .. tostring(tutorialStarted))
	-- 隐藏并销毁自身UI
	UGCWidgetManagerSystem.HideWidget(self)
	--[[ output log disabled ]]
	UGCWidgetManagerSystem.DestroyWidget(self)
	--[[ output log disabled ]]
	--[[ output log disabled ]]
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
	--[[ output log disabled ]]
	self._petName = petName
end

function ChonWuFuHua:Image_0_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
    local tutorialStarted = BeginTutorialAfterPreviewClose() -- 结果预览关闭后启动首次新手引导
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    local playerController = UGCGameSystem.GetLocalPlayerController() -- 当前本地玩家控制器
    if playerController then
        local hatchResumeOk, hatchResumeError = pcall(function() -- 预览关闭后恢复孵化期间延迟的引导
            return NewPlayerTutorial.EndHatchSequence(playerController, "ChonWuFuHuaImageClose")
        end)
        ugcprint("【ChonWuFuHua+Image_0_OnMouseButtonDownEvent】数据: 孵化预览关闭恢复引导, resumeOk=" .. tostring(hatchResumeOk) .. ", resumeError=" .. tostring(hatchResumeError) .. ", tutorialStarted=" .. tostring(tutorialStarted))
    end
	-- 隐藏并销毁自身UI
	UGCWidgetManagerSystem.HideWidget(self)
	--[[ output log disabled ]]
	UGCWidgetManagerSystem.DestroyWidget(self)
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	return nil;
end

-- [Editor Generated Lua] function define End;

return ChonWuFuHua
