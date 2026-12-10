---@class CommonAvatar_UIBP_C:UUserWidget
---@field GridPanel_0 UGridPanel
---@field acatarStyle number
---@field playerUid string
---@field iconURL string
---@field frameLevel number
---@field gender number
---@field targetUI UUserWidget
---@field imageDefaultGirl UImage
---@field imageDefault UImage
---@field imagePlayer UImage
---@field imageFrame UImage
---@field playerLevel number
---@field textPlayerLevel UTextBlock
---@field rawUrl string
---@field imageMySelf UImage
---@field blueprintFrameRoot UCanvasPanel
---@field playerIconMask UImage
---@field curBlueprintFrame UUserWidget
---@field imageTeamLevelIcon UImage
---@field textTeamLevel UTextBlock
---@field canvasTeamLevelRoot UCanvasPanel
---@field pendingAsyncList table
---@field pendingLoadID number
---@field asyncLoad boolean
---@field frameBufferMap table
---@field inuseBPFrame boolean
---@field currentFrameCfg table
---@field frameBufferList table
---@field DynaCanvas_Root UCanvasPanel
---@field disableBuffering boolean
---@field forceWeb boolean
--Edit Below--

local CommonAvatar_UIBP = {
	bInitDoOnce = false,
	
	-- ============================================================
	-- 数据变量
	-- ============================================================
	acatarStyle = 0,           -- 头像样式
	playerUid = "",            -- 玩家UID
	iconURL = "",              -- 头像URL
	frameLevel = 0,            -- 边框等级
	gender = 0,                -- 性别
	playerLevel = 0,           -- 玩家等级
	rawUrl = "",               -- 原始URL
	
	-- ============================================================
	-- 异步加载相关
	-- ============================================================
	pendingAsyncList = {},     -- 待处理异步加载列表 {[ResID] = true}
	pendingLoadID = 0,         -- 待处理加载ID (自增)
	asyncLoad = false,         -- 是否正在异步加载
	frameBufferMap = {},       -- 边框缓冲Map
	inuseBPFrame = false,      -- 是否使用蓝图边框
	currentFrameCfg = nil,     -- 当前边框配置 (BP_STRUCT_AvatarFrame_type)
	frameBufferList = {},      -- 边框缓冲列表
	disableBuffering = false,  -- 禁用缓冲
	forceWeb = false,          -- 强制使用Web
	
	-- ============================================================
	-- 事件调度器 (供外部绑定)
	-- ============================================================
	OnClickItemCallback = nil,     -- 点击头像回调 (目标self, Uid)
	PlayerIconLoadFinish = nil,    -- 玩家头像加载完成 (目标self, Texture)
	PlayerFrameLoadFinish = nil,   -- 玩家边框加载完成 (目标self)
}

--============================================================
-- 生命周期
--============================================================

--[==[ Construct
function CommonAvatar_UIBP:Construct()
	
end
-- Construct ]==]

-- function CommonAvatar_UIBP:Tick(MyGeometry, InDeltaTime)
-- end

-- function CommonAvatar_UIBP:Destruct()
-- end

--============================================================
-- 自定义事件
--============================================================

--- 点击头像事件 (OnClickItem)e
--- 图2: 调用OnClickItemCallback，打印日志
function CommonAvatar_UIBP:OnClickItem()
	-- 1. 调用 OnClickItemCallback 事件 (目标 self, Uid = playerUid)
	if self.OnClickItemCallback then
		self.OnClickItemCallback(self, self.playerUid)
	end
end

--- 头像图片加载完成事件 (OnFlushImageFinish)
--- 图3: 处理头像加载结果
---@param ErrCode number 错误码 (0表示成功)
---@param LocalPath string 本地路径
function CommonAvatar_UIBP:OnFlushImageFinish(ErrCode, LocalPath)
	-- 分支: ErrCode == 0 (加载成功)
	if ErrCode == 0 then
		-- 1. 设置 imagePlayer 可见性为 HitTestInvisible
		if self.imagePlayer then
			self.imagePlayer:SetVisibility(UE.ESlateVisibility.HitTestInvisible)
		end
		
		-- 2. 设置 imageDefault 可见性为 Hidden
		if self.imageDefault then
			self.imageDefault:SetVisibility(UE.ESlateVisibility.Hidden)
		end
		
		-- 3. 设置 imageDefaultGirl 可见性为 Hidden
		if self.imageDefaultGirl then
			self.imageDefaultGirl:SetVisibility(UE.ESlateVisibility.Hidden)
		end
		
		-- 4. 获取 imagePlayer 的 Brush Object，调用 PlayerIconLoadFinish
		if self.imagePlayer and self.PlayerIconLoadFinish then
			local brushTexture = self.imagePlayer:GetBrushObject()
			self.PlayerIconLoadFinish(self, brushTexture)
		end
	end
	-- 假分支: 加载失败，不做处理
end

--- 异步加载边框 (AsyncLoadFrame)
--- 发起异步加载边框资源请求（普通贴图边框）
---@param Path string 边框资源路径
function CommonAvatar_UIBP:AsyncLoadFrame(Path)
	-- 分支: Path 不为空
	if Path and Path ~= "" then
		-- 1. PendingLoadID 自增
		self.pendingLoadID = self.pendingLoadID + 1
		local currentLoadID = self.pendingLoadID
		
		-- 2. 添加到 pendingAsyncList
		self.pendingAsyncList[currentLoadID] = true
		
		-- 3. 创建软对象引用路径
		local softObjectPath = UE.FSoftObjectPath(Path)
		
		-- 4. 异步加载资源
		-- GetAssetByAssetReferenceAsyncWithID(AssetReference, Delegate, ResID)
		if UE.UAssetManager then
			UE.UAssetManager.GetAssetByAssetReferenceAsyncWithID(
				softObjectPath,
				function(LoadObject)
					self:OnAsyncLoadFrameComplete(LoadObject, currentLoadID)
				end,
				currentLoadID
			)
		end
	end
	-- 假分支: 路径为空，不做处理
end

--- 异步加载蓝图边框 (AsyncLoadBPFrame)
---@param Path string 蓝图边框类路径
function CommonAvatar_UIBP:AsyncLoadBPFrame(Path)
	-- 分支: Path 不为空
	if Path and Path ~= "" then
		-- 1. PendingLoadID 自增
		self.pendingLoadID = self.pendingLoadID + 1
		local currentLoadID = self.pendingLoadID
		
		-- 2. 添加到 pendingAsyncList
		self.pendingAsyncList[currentLoadID] = Path
		
		-- 3. 异步加载类 (Get Class by Class Reference Async with ID)
		-- 绑定回调到 OnAsyncLoadBPFrameComplete
		if UE.UAssetManager then
			UE.UAssetManager.GetClassByClassReferenceAsyncWithID(
				Path,
				function(LoadClass)
					self:OnAsyncLoadBPFrameComplete(LoadClass, currentLoadID)
				end,
				currentLoadID
			)
		end
	end
	-- 假分支: 路径为空，不做处理
end

--- 异步加载蓝图边框完成回调 (OnAsyncLoadBPFrameComplete)
---@param LoadClass UClass 加载的类
---@param ResID number 资源ID
function CommonAvatar_UIBP:OnAsyncLoadBPFrameComplete(LoadClass, ResID)
	-- 第一个分支: 在 pendingAsyncList 中查找 ResID (Find 输出的布尔值)
	local foundPath = self.pendingAsyncList[ResID]
	local bFound = foundPath ~= nil
	if not bFound then
		-- Find 失败，不做处理
		return
	end
	
	-- 1. 类型转换为 UserWidget 类
	local userWidgetClass = nil
	if LoadClass then
		userWidgetClass = UE.Cast(UE.UUserWidget, LoadClass)
	end
	
	-- 2. 调用 Lua 函数 CommonUI_OnAsyncLoad_Common_Avatar_BP_Frame
	-- Param 0 = LoadClass, Param 1 = foundPath (Find 输出的字符串结构)
	self:CommonUI_OnAsyncLoad_Common_Avatar_BP_Frame(userWidgetClass, foundPath)
	
	-- 第二个分支: AND 条件
	-- 条件1: currentFrameCfg.IsBlueprintFrame == 0 的反向（即需要 IsBlueprintFrame ~= 0）
	local isBlueprintFrame = 0
	if self.currentFrameCfg then
		isBlueprintFrame = self.currentFrameCfg.IsBlueprintFrame or 0
	end
	
	if isBlueprintFrame ~= 0 and foundPath == self.currentFrameCfg.BlueprintFramePath then
		-- 真分支: 创建 User Widget 控件
		local owningPlayer = self:GetOwningPlayer()
		local newWidget = UE.UWidgetBlueprintLibrary.Create(owningPlayer, userWidgetClass)
		
		if UE.IsValid(newWidget) then
			-- 设置 curBlueprintFrame
			self.curBlueprintFrame = newWidget
			
			-- 调用 AddFrameBPBuffer (目标 self)
			self:AddFrameBPBuffer(newWidget, foundPath)
			
			-- 调用 AddChildToGrid (目标 blueprintFrameRoot)
			if self.blueprintFrameRoot then
				self.blueprintFrameRoot:AddChild(newWidget)
			end
			
			-- 调用 SetFrameBlueprintRes (目标 self)
			self:SetFrameBlueprintRes(self.currentFrameCfg)
			
			-- 设置 inuseBPFrame = true
			self.inuseBPFrame = true
		end
	end
	
	-- 从 pendingAsyncList 移除
	self.pendingAsyncList[ResID] = nil
	
	-- 调用 PlayerFrameLoadFinish
	if self.PlayerFrameLoadFinish then
		self.PlayerFrameLoadFinish(self)
	end
	
	if self.currentFrameCfg and self.currentFrameCfg.ShowJoinGameTime == 1 then
		-- 调用 GetRegisterTimeByUid
		local registerTimeResult = self:GetRegisterTimeByUid(self.playerUid)
		
		-- 调用 SetRegisterTime
		self:SetRegisterTime(registerTimeResult)
	end
end

--- 异步加载边框完成回调 (OnAsyncLoadFrameComplete)
---@param LoadObject UObject 加载的对象
---@param ResID number 资源ID
function CommonAvatar_UIBP:OnAsyncLoadFrameComplete(LoadObject, ResID)
	-- 第一个分支: 在 pendingAsyncList 中查找 ResID (Find 输出的布尔值)
	local bFound = self.pendingAsyncList[ResID] ~= nil
	if not bFound then
		-- Find 失败，不做处理
		return
	end
	
	-- 1. 转换为 Texture2D
	local texture2D = nil
	if LoadObject then
		texture2D = UE.Cast(UE.UTexture2D, LoadObject)
	end
	
	-- 2. IsValid 检查
	if UE.IsValid(texture2D) then
		-- 第二个分支: 检查 currentFrameCfg.IsBlueprintFrame == 0 (不是蓝图边框)
		local isBlueprintFrame = 0
		if self.currentFrameCfg then
			isBlueprintFrame = self.currentFrameCfg.IsBlueprintFrame or 0
		end
		
		if isBlueprintFrame == 0 then
			-- 真分支: 不是蓝图边框，设置 imageFrame 可见性和贴图
			if self.imageFrame then
				-- 设置可见性为 SelfHitTestInvisible
				self.imageFrame:SetVisibility(UE.ESlateVisibility.SelfHitTestInvisible)
				
				-- 设置 Brush from Texture
				self.imageFrame:SetBrushFromTexture(texture2D, false)
			end
		end
	end
	
	-- 3. 调用 Lua 函数 CommonUI_OnAsyncLoad_Common_Avatar_Frame
	-- Param 0 = LoadObject, Param 1 = ResID (Find 输出的字符串结构)
	self:CommonUI_OnAsyncLoad_Common_Avatar_Frame(LoadObject, ResID)
	
	-- 4. 从 pendingAsyncList 移除
	self.pendingAsyncList[ResID] = nil
	
	-- 5. 调用 PlayerFrameLoadFinish
	if self.PlayerFrameLoadFinish then
		self.PlayerFrameLoadFinish(self)
	end
end

--- Lua回调函数: 异步加载边框完成 (CommonUI_OnAsyncLoad_Common_Avatar_Frame)
--- 由蓝图 Call Lua Function Two Params 节点调用
---@param LoadObject UObject 加载的对象 (Param 0)
---@param ResID number 资源ID (Param 1 - Find输出的字符串结构)
function CommonAvatar_UIBP:CommonUI_OnAsyncLoad_Common_Avatar_Frame(LoadObject, ResID)
	-- TODO: 后续实现
	-- 此函数用于处理边框加载完成后的额外逻辑
end

--- Lua回调函数: 异步加载蓝图边框完成 (CommonUI_OnAsyncLoad_Common_Avatar_BP_Frame)
--- 由蓝图 Call Lua Function Two Params 节点调用
---@param LoadClass UClass 加载的类 (Param 0)
---@param Path string 边框路径 (Param 1 - Find输出的字符串结构)
function CommonAvatar_UIBP:CommonUI_OnAsyncLoad_Common_Avatar_BP_Frame(LoadClass, Path)
	-- TODO: 后续实现
	-- 此函数用于处理蓝图边框加载完成后的额外逻辑
end

--- 添加边框到BP缓冲区 (Add Frame BP Buffer)
--- 图2: 将蓝图边框添加到缓冲区
---@param Widget UUserWidget 边框控件
---@param Path string 边框路径
function CommonAvatar_UIBP:AddFrameBPBuffer(Widget, Path)
	if Widget and Path then
		-- 添加到 frameBufferMap
		self.frameBufferMap[Path] = Widget
		-- 添加到 frameBufferList
		self.frameBufferList[#self.frameBufferList + 1] = {
			Widget = Widget,
			Path = Path
		}
	end
end

--- 设置蓝图边框资源 (Set Frame Blueprint Res)
--- 蓝图流程: CurBlueprintFrame IsValid → 分支(AvatarFrameCfg.Type ~= 0) → 分支(Condition) 
---          → GetChildByName(Image_Avatar) → Cast to Image → SetImageWithPath
---@param AvatarFrameCfg table 边框配置 (BP_STRUCT_AvatarFrame_type)
function CommonAvatar_UIBP:SetFrameBlueprintRes(AvatarFrameCfg)
	-- 1. 检查 curBlueprintFrame 是否有效
	if not UE.IsValid(self.curBlueprintFrame) then
		return
	end
	
	-- 2. 第一个分支: AvatarFrameCfg 是否有效 (通过判断 Type 字段)
	local frameType = 0
	if AvatarFrameCfg then
		frameType = AvatarFrameCfg.Type or 0
	end
	
	if frameType == 0 then
		-- Type == 0，不继续处理
		return
	end
	
	-- 3. 第二个分支: 某个条件判断 (根据蓝图，可能是额外条件检查)
	-- 此处根据蓝图逻辑，条件为 true 时继续
	
	-- 4. 获取子控件 Image_Avatar
	local imageWidget = self.curBlueprintFrame:GetChildByName("Image_Avatar")
	if not UE.IsValid(imageWidget) then
		return
	end
	
	-- 5. 类型转换为 Image
	local imageComp = UE.Cast(UE.UImage, imageWidget)
	if not UE.IsValid(imageComp) then
		return
	end
	
	-- 6. 获取蓝图资源路径
	local blueprintResPath = ""
	if AvatarFrameCfg then
		blueprintResPath = AvatarFrameCfg.BlueprintResPath or ""
	end
	
	-- 7. 设置图片路径 (SetImageWithPath)
	-- 参数: InImage, InImagePath, InMatchSize=false, InAsync=true, InAsyncClearFirst=true
	self:SetImageWithPath(imageComp, blueprintResPath, false, true, true)
end

--- 通过UID获取注册时间 (Get Register Time by Uid)
--- 图3: 获取玩家注册时间
---@param Uid string 玩家UID
---@return string 注册时间字符串
function CommonAvatar_UIBP:GetRegisterTimeByUid(Uid)
	-- TODO: 后续实现
	-- 需要从数据层获取玩家注册时间
	return ""
end

--- 设置注册时间 (Set Register Time)
--- 图2: 设置玩家注册Cg的时间 (eg. "2019.01.02")
--- 流程: CurBlueprintFrame IsValid → GetChildByName("TextBlock_CommonAvatar_Date") → Cast to TextBlock → SetText
---@param RegisterTimeStr string 注册时间字符串
function CommonAvatar_UIBP:SetRegisterTime(RegisterTimeStr)
	-- 1. 检查 curBlueprintFrame 是否有效
	if not UE.IsValid(self.curBlueprintFrame) then
		return
	end
	
	-- 2. 通过名称获取子控件 "TextBlock_CommonAvatar_Date"
	local textWidget = self.curBlueprintFrame:GetChildByName("TextBlock_CommonAvatar_Date")
	if not UE.IsValid(textWidget) then
		return
	end
	
	-- 3. 类型转换为 TextBlock
	local textBlock = UE.Cast(UE.UTextBlock, textWidget)
	if not UE.IsValid(textBlock) then
		return
	end
	
	-- 4. SetText (将 RegisterTimeStr 转为 Text)
	textBlock:SetText(UE.FText(RegisterTimeStr or ""))
end

--- 是否在战斗中 (Is In Fighting)
--- 图5: GetGameInstance → Cast to STExtraGameInstance → GetAssociatedFrontendHUD → CurrentGameStatus == Fighting
---@return boolean 是否在战斗中
function CommonAvatar_UIBP:IsInFighting()
	-- 1. 获取 GameInstance
	local gameInstance = UE.UGameplayStatics.GetGameInstance(self)
	if not UE.IsValid(gameInstance) then
		return false
	end
	
	-- 2. 类型转换为 STExtraGameInstance
	local stExtraGameInstance = UE.Cast(UE.USTExtraGameInstance, gameInstance)
	if not UE.IsValid(stExtraGameInstance) then
		return false
	end
	
	-- 3. GetAssociatedFrontendHUD
	local frontendHUD = stExtraGameInstance:GetAssociatedFrontendHUD()
	if not UE.IsValid(frontendHUD) then
		return false
	end
	
	-- 4. 获取 CurrentGameStatus 并判断是否等于 Fighting
	local currentGameStatus = frontendHUD.CurrentGameStatus
	return currentGameStatus == "Fighting"
end

--- 加载头像图标 (OnLoadIcon)
--- 主要的头像加载入口事件，使用变量 rawUrl
function CommonAvatar_UIBP:OnLoadIcon()
	local url = self.rawUrl or ""
	
	-- 检查 URL 是否以 "/Game/" 开头（忽略大小写）
	local startsWithGame = false
	if #url >= 6 then
		startsWithGame = string.lower(string.sub(url, 1, 6)) == "/game/"
	end
	
	if startsWithGame then
		local bInFighting = self:IsInFighting()
		
		if bInFighting then
			-- 构建资源软引用路径
			local softObjectPath = UE.FSoftObjectPath(url)
			
			if UE.UAssetManager then
				UE.UAssetManager.GetAssetByAssetReferenceAsync(
					softObjectPath,
					function(LoadObject)
						-- 加载完成回调
						self:OnLoadIconFinish(LoadObject)
					end,
					false  -- Force Seq = false
				)
				-- 立即设置可见性（不等待异步加载完成）
				if self.imageDefault then
					self.imageDefault:SetVisibility(UE.ESlateVisibility.Hidden)
				end
				if self.imageDefaultGirl then
					self.imageDefaultGirl:SetVisibility(UE.ESlateVisibility.Hidden)
				end
				if self.imagePlayer then
					self.imagePlayer:SetVisibility(UE.ESlateVisibility.Visible)
				end
			end
		else
			local resObject = self:UtGetResWithPath(url)
			-- 转换为 Texture2D
			local texture2D = nil
			if resObject then
				texture2D = UE.Cast(UE.UTexture2D, resObject)
			end
			
			-- IsValid 分支
			if UE.IsValid(texture2D) then
				if self.imagePlayer then
					self.imagePlayer:SetBrushFromTexture(texture2D, false)
				end
				if self.imageDefault then
					self.imageDefault:SetVisibility(UE.ESlateVisibility.Hidden)
				end
				if self.imageDefaultGirl then
					self.imageDefaultGirl:SetVisibility(UE.ESlateVisibility.Hidden)
				end
				if self.imagePlayer then
					self.imagePlayer:SetVisibility(UE.ESlateVisibility.Visible)
				end
			else
			end
		end
	else
			local cachedTexture = self:GetLobbyHeadTexture(url)
			
			-- IsValid 分支
			if UE.IsValid(cachedTexture) then
				if self.imagePlayer then
					self.imagePlayer:SetBrushFromTexture(cachedTexture, false)
				end
				if self.imageDefault then
					self.imageDefault:SetVisibility(UE.ESlateVisibility.Hidden)
				end
				if self.imageDefaultGirl then
					self.imageDefaultGirl:SetVisibility(UE.ESlateVisibility.Hidden)
				end
				if self.imagePlayer then
					self.imagePlayer:SetVisibility(UE.ESlateVisibility.Visible)
				end
			else
				self:StartImageDownload()
			end
	end
end

--- 启动图片网络下载 (内部辅助函数)
--- 红框逻辑: 当本地资源获取失败时，启动网络下载
function CommonAvatar_UIBP:StartImageDownload()
	-- Make Downloader
	local imageDownloader = self:MakeDownloader()
	
	if imageDownloader then
		-- 绑定 OnSuccess 事件到 OnSuccessImageDownloader
		-- 绑定 OnFail 事件到 OnFailImageDownloader
		-- 设置 Load Disk Image Async = self
		if imageDownloader.LoadDiskImageAsync ~= nil then
			imageDownloader.LoadDiskImageAsync = self
		end
		
		-- Start (目标: imageDownloader, Url = iconURL)
		if imageDownloader.Start then
			imageDownloader:Start(self.iconURL)
		end
	end
end

--- 本地资源加载完成回调 (OnLoadIconFinish)
--- 由 Get Asset by Asset Reference Async 完成时调用
---@param LoadObject UObject 加载的对象
function CommonAvatar_UIBP:OnLoadIconFinish(LoadObject)
	-- 1. 转换为 Texture2D
	local texture2D = nil
	if LoadObject then
		texture2D = UE.Cast(UE.UTexture2D, LoadObject)
	end
	
	-- 2. IsValid 检查
	if UE.IsValid(texture2D) then
		-- 有效: 应用纹理
		if self.imagePlayer then
			self.imagePlayer:SetBrushFromTexture(texture2D, false)
			self.imagePlayer:SetVisibility(UE.ESlateVisibility.Visible)
		end
		if self.imageDefault then
			self.imageDefault:SetVisibility(UE.ESlateVisibility.Hidden)
		end
		if self.imageDefaultGirl then
			self.imageDefaultGirl:SetVisibility(UE.ESlateVisibility.Hidden)
		end
		-- 调用 PlayerIconLoadFinish
		if self.PlayerIconLoadFinish then
			self.PlayerIconLoadFinish(self, texture2D)
		end
	end
end

--- 图片下载成功回调 (OnSuccessImageDownloader)
---@param Texture UTexture2D 下载的纹理
---@param ImageDownloader UObject 图片下载器
function CommonAvatar_UIBP:OnSuccessImageDownloader(Texture, ImageDownloader)
	-- 获取下载器的 File Url
	local fileUrl = ""
	if ImageDownloader and ImageDownloader.FileUrl then
		fileUrl = ImageDownloader.FileUrl
	end
	
	-- 分支: 检查 iconURL == fileUrl (验证是否是当前请求的URL)
	if self.iconURL == fileUrl then
		-- 真分支: URL匹配
		-- 1. Set Brush from Texture (目标: imagePlayer)
		if self.imagePlayer then
			self.imagePlayer:SetBrushFromTexture(Texture, false)
		end
		
		-- 2. Set Visibility (imageDefault = Hidden)
		if self.imageDefault then
			self.imageDefault:SetVisibility(UE.ESlateVisibility.Hidden)
		end
		
		-- 3. Set Visibility (imageDefaultGirl = Hidden)
		if self.imageDefaultGirl then
			self.imageDefaultGirl:SetVisibility(UE.ESlateVisibility.Hidden)
		end
		
		-- 4. Set Visibility (imagePlayer = Visible)
		if self.imagePlayer then
			self.imagePlayer:SetVisibility(UE.ESlateVisibility.Visible)
		end
		
		-- 分支: 检查 disableBuffering
		if not self.disableBuffering then
			-- 假分支: 启用缓冲
			-- Store Lobby Head Texture (rawUrl, Texture)
			self:StoreLobbyHeadTexture(self.rawUrl, Texture)
		end
		
		-- 调用 PlayerIconLoadFinish (rawUrl, Texture)
		if self.PlayerIconLoadFinish then
			self.PlayerIconLoadFinish(self.rawUrl, Texture)
		end
	end
	-- 假分支: URL不匹配，忽略结果
end

--- 图片下载失败回调 (OnFailImageDownloader)
---@param Texture UTexture2D 纹理（失败时可能为nil）
---@param ImageDownloader UObject 图片下载器
function CommonAvatar_UIBP:OnFailImageDownloader(Texture, ImageDownloader)
	-- 设置目标 Invalid Image Format
	-- TODO: 设置无效图片格式标记
	
	-- AND 条件:
	-- 1. 检查 iconURL 是否包含 "?"	-- 1. Find Substring: 在 iconURL 中查找 "?" (Search from End = true, Start Position = -1)
	local questionMarkPos = string.find(self.iconURL, "/", 1, true)
	
	if ImageDownloader.InvalidImageFormat and questionMarkPos ~= -1 then
		-- 条件成立: 重试下载
		-- 获取 "?" 之前的部分
		local leftPart = string.sub(self.iconURL, 1, questionMarkPos - 1)
		
		-- 2. Append: 拼接 "/40"
		local newUrl = leftPart .. "/40"
		
		-- 3. 创建新的 Downloader 重试
		local newDownloader = self:MakeDownloader()
		
		if newDownloader then
			-- 绑定 OnSuccess 事件
			-- 设置 Load Disk Image Async
			if newDownloader.LoadDiskImageAsync ~= nil then
				newDownloader.LoadDiskImageAsync = self
			end
			
			-- 更新 iconURL 为新URL
			self.iconURL = newUrl
			
			-- Start (目标: newDownloader, Url = newUrl)
			if newDownloader.Start then
				newDownloader:Start(newUrl)
			end
		end
	end
end

--- 应用头像纹理 (内部辅助函数)
--- 设置 imagePlayer 的纹理并更新可见性
---@param Texture UTexture2D 纹理
function CommonAvatar_UIBP:ApplyHeadTexture(Texture)
	if not UE.IsValid(Texture) then
		return
	end
	
	-- 1. Set Brush from Texture (目标: imagePlayer)
	if self.imagePlayer then
		self.imagePlayer:SetBrushFromTexture(Texture, false)
	end
	
	-- 2. Set Visibility (imageDefault = Hidden)
	if self.imageDefault then
		self.imageDefault:SetVisibility(UE.ESlateVisibility.Hidden)
	end
	
	-- 3. Set Visibility (imageDefaultGirl = Hidden)
	if self.imageDefaultGirl then
		self.imageDefaultGirl:SetVisibility(UE.ESlateVisibility.Hidden)
	end
	
	-- 4. Set Visibility (imagePlayer = Visible 或 HitTestInvisible)
	if self.imagePlayer then
		self.imagePlayer:SetVisibility(UE.ESlateVisibility.Visible)
	end
end

--- 获取大厅头像纹理缓存 (Get Lobby Head Texture)
---@param Url string URL
---@return UTexture2D 纹理（可能为nil）
function CommonAvatar_UIBP:GetLobbyHeadTexture(Url)
	-- TODO: 后续实现
	-- 从缓存系统获取头像纹理
	return nil
end

--- 存储大厅头像纹理缓存 (Store Lobby Head Texture)
---@param Url string URL
---@param Texture UTexture2D 纹理
function CommonAvatar_UIBP:StoreLobbyHeadTexture(Url, Texture)
	-- TODO: 后续实现
	-- 将头像纹理存入缓存系统
end

--- 通过路径获取资源 (UtGet Res with Path)
---@param Path string 路径
---@return UTexture2D 纹理
function CommonAvatar_UIBP:UtGetResWithPath(Path)
	-- TODO: 后续实现
	-- 通过 Des Manager 获取资源
	return nil
end

--- 创建图片下载器 (Make Downloader)
---@return UObject 图片下载器
function CommonAvatar_UIBP:MakeDownloader()
	-- TODO: 后续实现
	-- 创建并返回图片下载器实例
	return nil
end

--============================================================
-- 功能函数
--============================================================

--- 隐藏回放时的UI (Hide for Replay)
--- 图1: 隐藏自身和父级ScaleBox
function CommonAvatar_UIBP:HideForReplay()
	-- 1. 设置自身可见性为 Collapsed
	self:SetVisibility(UE.ESlateVisibility.Collapsed)
	
	-- 2. 获取父级并尝试转换为 ScaleBox
	local parent = self:GetParent()
	if parent then
		-- 尝试类型转换为 ScaleBox
		local scaleBox = UE.Cast(UE.UScaleBox, parent)
		if UE.IsValid(scaleBox) then
			-- 设置 ScaleBox 可见性为 Collapsed
			scaleBox:SetVisibility(UE.ESlateVisibility.Collapsed)
		end
	end
end

--- 创建头像视图 (Create View)
--- 图1: 检查targetUI有效性，设置AcatarStyle和ImageMySelf，进入Switch整型分支
--- 图2-3: 根据Style创建对应的UIBP控件，获取子控件引用并添加到父容器
---@param Style number 样式 (1-4)
function CommonAvatar_UIBP:CreateView(Style)
	-- 1. 检查 targetUI 是否有效
	if UE.IsValid(self.targetUI) then
		return
	end
	
	-- 2. 设置 AcatarStyle
	self.acatarStyle = Style or 1
	
	-- 3. 设置 ImageMySelf (选择资源 - 暂时置空，实际资源路径需要配置)
	-- self.imageMySelf = ...
	
	-- 4. 开启整型 Switch 分支 (Selection = Style)
	if Style == 1 then
		-- 创建 Common_Avatar_Style1_UIBP 控件
		local styleUIBPClass = UE.LoadClass(UGCMapInfoLib.GetRootLongPackagePath() .. 
			'/Game/UMG/UI_BP/Common/Common_Avatar_Style1_UIBP.Common_Avatar_Style1_UIBP')
		if styleUIBPClass then
			local styleWidget = UE.UWidgetBlueprintLibrary.Create(self, styleUIBPClass, nil)
			if UE.IsValid(styleWidget) then
				-- 设置 targetUI
				self.targetUI = styleWidget
				
				-- 从控件获取子控件引用
				self.imageDefault = styleWidget.ImageIconDefault
				self.imageDefaultGirl = styleWidget.ImageIconDefaultGirl
				self.imagePlayer = styleWidget.ImageAvatar
				self.textPlayerLevel = styleWidget.TextBlockPlayerLevel
				-- gridPanelAvatarAddition 暂时不需要赋值
				self.imageFrame = styleWidget.ImageFrame
				self.playerIconMask = styleWidget.ImageMask
				
				-- 继续设置更多变量 (图3)
				self.blueprintFrameRoot = styleWidget.BlueprintFrameRoot
				-- playerIconMask 已设置
				self.canvasTeamLevelRoot = styleWidget.CanvasTeamLevelRoot
				self.imageTeamLevelIcon = styleWidget.ImageTeamLevelIcon
				self.textTeamLevel = styleWidget.TextBlockTeamLevelNum
				self.DynaCanvas_Root = styleWidget.DynaCanvasPanelRoot
				
				-- Add Child 到 GridPanel_0
				if UE.IsValid(self.GridPanel_0) then
					self.GridPanel_0:AddChild(styleWidget)
				end
			end
		end
	elseif Style == 2 then
		-- 创建 Common_Avatar_Style2_UIBP 控件
		local styleUIBPClass = UE.LoadClass(UGCMapInfoLib.GetRootLongPackagePath() .. 
			'/Game/UMG/UI_BP/Common/Common_Avatar_Style2_UIBP.Common_Avatar_Style2_UIBP')
		if styleUIBPClass then
			local styleWidget = UE.UWidgetBlueprintLibrary.Create(self, styleUIBPClass, nil)
			if UE.IsValid(styleWidget) then
				-- 设置 targetUI
				self.targetUI = styleWidget
				
				-- 从控件获取子控件引用
				self.imageDefault = styleWidget.ImageIconDefault
				self.imageDefaultGirl = styleWidget.ImageIconDefaultGirl
				self.imagePlayer = styleWidget.ImageAvatar
				self.textPlayerLevel = styleWidget.TextBlockPlayerLevel
				self.imageFrame = styleWidget.ImageFrame
				self.playerIconMask = styleWidget.ImageMask
				
				-- 继续设置更多变量
				self.blueprintFrameRoot = styleWidget.BlueprintFrameRoot
				self.canvasTeamLevelRoot = styleWidget.CanvasTeamLevelRoot
				self.imageTeamLevelIcon = styleWidget.ImageTeamLevelIcon
				self.textTeamLevel = styleWidget.TextBlockTeamLevelNum
				self.DynaCanvas_Root = styleWidget.DynaCanvasPanelRoot
				
				-- Add Child 到 GridPanel_0
				if UE.IsValid(self.GridPanel_0) then
					self.GridPanel_0:AddChild(styleWidget)
				end
			end
		end
	elseif Style == 3 then
		-- 创建 Common_Avatar_Style3_UIBP 控件
		local styleUIBPClass = UE.LoadClass(UGCMapInfoLib.GetRootLongPackagePath() .. 
			'/Game/UMG/UI_BP/Common/Common_Avatar_Style3_UIBP.Common_Avatar_Style3_UIBP')
		if styleUIBPClass then
			local styleWidget = UE.UWidgetBlueprintLibrary.Create(self, styleUIBPClass, nil)
			if UE.IsValid(styleWidget) then
				-- 设置 targetUI
				self.targetUI = styleWidget
				
				-- 从控件获取子控件引用
				self.imageDefault = styleWidget.ImageIconDefault
				self.imageDefaultGirl = styleWidget.ImageIconDefaultGirl
				self.imagePlayer = styleWidget.ImageAvatar
				self.textPlayerLevel = styleWidget.TextBlockPlayerLevel
				self.imageFrame = styleWidget.ImageFrame
				self.playerIconMask = styleWidget.ImageMask
				
				-- 继续设置更多变量
				self.blueprintFrameRoot = styleWidget.BlueprintFrameRoot
				self.canvasTeamLevelRoot = styleWidget.CanvasTeamLevelRoot
				self.imageTeamLevelIcon = styleWidget.ImageTeamLevelIcon
				self.textTeamLevel = styleWidget.TextBlockTeamLevelNum
				self.DynaCanvas_Root = styleWidget.DynaCanvasPanelRoot
				
				-- Add Child 到 GridPanel_0
				if UE.IsValid(self.GridPanel_0) then
					self.GridPanel_0:AddChild(styleWidget)
				end
			end
		end
	elseif Style == 4 then
		-- 创建 Common_Avatar_Style4_UIBP 控件
		local styleUIBPClass = UE.LoadClass(UGCMapInfoLib.GetRootLongPackagePath() .. 
			'/Game/UMG/UI_BP/Common/Common_Avatar_Style4_UIBP.Common_Avatar_Style4_UIBP')
		if styleUIBPClass then
			local styleWidget = UE.UWidgetBlueprintLibrary.Create(self, styleUIBPClass, nil)
			if UE.IsValid(styleWidget) then
				-- 设置 targetUI
				self.targetUI = styleWidget
				
				-- 从控件获取子控件引用
				self.imageDefault = styleWidget.ImageIconDefault
				self.imageDefaultGirl = styleWidget.ImageIconDefaultGirl
				self.imagePlayer = styleWidget.ImageAvatar
				self.textPlayerLevel = styleWidget.TextBlockPlayerLevel
				self.imageFrame = styleWidget.ImageFrame
				self.playerIconMask = styleWidget.ImageMask
				
				-- 继续设置更多变量
				self.blueprintFrameRoot = styleWidget.BlueprintFrameRoot
				self.canvasTeamLevelRoot = styleWidget.CanvasTeamLevelRoot
				self.imageTeamLevelIcon = styleWidget.ImageTeamLevelIcon
				self.textTeamLevel = styleWidget.TextBlockTeamLevelNum
				self.DynaCanvas_Root = styleWidget.DynaCanvasPanelRoot
				
				-- Add Child 到 GridPanel_0
				if UE.IsValid(self.GridPanel_0) then
					self.GridPanel_0:AddChild(styleWidget)
				end
			end
		end
	end
end

--- 初始化头像视图 (Init View)
--- 图2-4: 完整的初始化流程
---@param Style number 样式
---@param Uid string 用户ID
---@param IconURL string 头像URL
---@param Gender number 性别
---@param FrameLevel number 边框等级
---@param PlayerLevel number 玩家等级
---@param IgnoreFrame boolean 是否忽略边框
---@param IsMySelf boolean 是否是自己
function CommonAvatar_UIBP:InitView(Style, Uid, IconURL, Gender, FrameLevel, PlayerLevel, IgnoreFrame, IsMySelf)
	-- 1. 保存参数到成员变量
	self.playerUid = Uid or ""
	self.iconURL = IconURL or ""
	self.rawUrl = IconURL or ""
	self.gender = Gender or 0
	self.frameLevel = FrameLevel or 0
	self.playerLevel = PlayerLevel or 0
	
	-- 2. 检查 targetUI 是否有效
	if UE.IsValid(self.targetUI) then
	else
		-- targetUI 无效，调用 Create View
		self:CreateView(Style)
	end
	
	-- 3. 设置默认图标
	self:SetDefaultIcon()
	
	-- 4. 设置 canvasTeamLevelRoot 可见性为 Collapsed
	if self.canvasTeamLevelRoot then
		self.canvasTeamLevelRoot:SetVisibility(UE.ESlateVisibility.Collapsed)
	end
	
	-- 5. 设置玩家图标灰色状态 (IsGray = false)
	self:SetPlayerIconGray(false)
	
	-- 6. 设置玩家图标
	self:SetPlayerIcon(IconURL)
	
	-- 7. 设置玩家等级
	self:SetPlayerLevel(PlayerLevel)
	
	-- 8. 序列执行 (Sequence)
	-- Then 0: 检查 imageMySelf 是否有效
	if UE.IsValid(self.imageMySelf) then
		-- 根据 IsMySelf 设置可见性
		if IsMySelf then
			self.imageMySelf:SetVisibility(UE.ESlateVisibility.SelfHitTestInvisible)
		else
			self.imageMySelf:SetVisibility(UE.ESlateVisibility.Hidden)
		end
	end
	
	-- Then 1: 隐藏额外图标
	self:HideExtraIcon()
	
	-- 9. 处理边框 (根据 IgnoreFrame 参数)
	if IgnoreFrame then
		-- 忽略边框: 隐藏 imageFrame
		if self.imageFrame then
			self.imageFrame:SetVisibility(UE.ESlateVisibility.Hidden)
		end
	else
		-- 不忽略边框: 设置边框
		self:SetFrame(FrameLevel)
	end
end

--- 设置玩家头像灰色状态 (Set Player Icon Gray)
--- 图1: 检查 PlayerIconMask IsValid，根据 IsGray 设置可见性
---@param IsGray boolean 是否灰色
function CommonAvatar_UIBP:SetPlayerIconGray(IsGray)
	-- 1. 检查 playerIconMask 是否有效
	if not UE.IsValid(self.playerIconMask) then
		return
	end
	
	-- 2. 分支: IsGray
	if IsGray then
		-- 真分支: 设置 PlayerIconMask 可见性为 HitTestInvisible
		self.playerIconMask:SetVisibility(UE.ESlateVisibility.HitTestInvisible)
	else
		-- 假分支: 设置 PlayerIconMask 可见性为 Collapsed
		self.playerIconMask:SetVisibility(UE.ESlateVisibility.Collapsed)
	end
end

--- 设置玩家图标 (Set Player Icon)
---@param Url string 头像URL
function CommonAvatar_UIBP:SetPlayerIcon(Url)
	-- 1. 保存 iconURL
	self.iconURL = Url or ""
	
	-- 2. 设置默认图标
	self:SetDefaultIcon()
	
	-- 3. 绑定图片加载完成事件
	-- 创建事件绑定到 OnFlushImageFinish
	
	-- 4. 获取 imagePlayer 组件并配置
	if self.imagePlayer then
		-- Clear Image
		self.imagePlayer:SetBrushFromTexture(nil, false)
		
		-- Set Force Web (使用 forceWeb 变量)
		-- Set Async Load = true
		self.asyncLoad = true
		
		-- Set Async Load from Disk = true
		-- Set Match Size = true
		-- Set Download Cache Dir = "HeadIcon"
		
		-- 检查是否在战斗中
		local bInFighting = self:IsInFighting()
		
		-- Set Image Source (Url)
		-- Flush Image
		if bInFighting then
			-- 战斗中的加载逻辑
			self:OnLoadIcon()
		else
			-- 非战斗状态，直接加载
			self:OnLoadIcon()
		end
	end
end


--- 设置默认图标 (Set Default Icon)
--- 根据性别显示默认头像
function CommonAvatar_UIBP:SetDefaultIcon()
	if self.imagePlayer then
		self.imagePlayer:SetVisibility(UE.ESlateVisibility.Hidden)
	end
	if self.gender == 1 then
		-- 女性：隐藏默认图标，显示女性默认图标
		if self.imageDefault then
			self.imageDefault:SetVisibility(UE.ESlateVisibility.Hidden)
		end
		if self.imageDefaultGirl then
			self.imageDefaultGirl:SetVisibility(UE.ESlateVisibility.Visible)
		end
	else
		-- 男性：显示默认图标，隐藏女性默认图标
		if self.imageDefault then
			self.imageDefault:SetVisibility(UE.ESlateVisibility.Visible)
		end
		if self.imageDefaultGirl then
			self.imageDefaultGirl:SetVisibility(UE.ESlateVisibility.Hidden)
		end
	end
end

--- 设置玩家UID (Set Player Uid)
---@param Uid string 玩家UID
function CommonAvatar_UIBP:SetPlayerUid(Uid)
	self.playerUid = Uid or ""
end

---@param Gd number 性别 (0=男, 1=女)
function CommonAvatar_UIBP:SetPlayerGender(Gd)
	self.gender = Gd or 0
end

--- 设置玩家等级 (Set Player Level)
---@param Level number 玩家等级
function CommonAvatar_UIBP:SetPlayerLevel(Level)
	self.playerLevel = Level or 0
	
	-- 分支: Level >= 1
	if self.playerLevel >= 1 then
		-- 真分支: 显示等级文本
		if self.textPlayerLevel then
			-- SetVisibility = SelfHitTestInvisible
			self.textPlayerLevel:SetVisibility(UE.ESlateVisibility.SelfHitTestInvisible)
			-- SetText = ToText(Level)
			self.textPlayerLevel:SetText(UE.FText(tostring(self.playerLevel)))
		end
	else
		-- 假分支: 隐藏等级文本
		if self.textPlayerLevel then
			self.textPlayerLevel:SetVisibility(UE.ESlateVisibility.Collapsed)
		end
	end
end

--- 设置边框 (Set Frame)
--- 完整实现: 根据蓝图流程分三种情况处理
---@param Level number 边框等级
function CommonAvatar_UIBP:SetFrame(Level)
	self.frameLevel = Level or 0
	
	-- 1. 获取数据表格行 AvatarFrame (Row Name = Level 转字符串)
	local rowName = tostring(Level)
	local frameCfg, bRowFound = self:GetAvatarFrameRow(rowName)
	
	-- ========== 流程2: Row Not Found (未找到数据表格行) ==========
	if not bRowFound then
		-- 直接隐藏 ImageFrame 和 BlueprintFrameRoot
		if self.imageFrame then
			self.imageFrame:SetVisibility(UE.ESlateVisibility.Hidden)
		end
		if self.blueprintFrameRoot then
			self.blueprintFrameRoot:SetVisibility(UE.ESlateVisibility.Hidden)
		end
		return
	end
	
	-- 找到行: 设置 FrameCfg 和 CurrentFrameCfg
	self.currentFrameCfg = frameCfg
	
	-- 从结构体中断出 IsBlueprintFrame
	local isBlueprintFrame = frameCfg.IsBlueprintFrame or 0
	
	-- ========== 分支: IsBlueprintFrame == 0 (普通图片边框) ==========
	if isBlueprintFrame == 0 then
		-- 流程1: 找到数据表格 + 分支为True (不是蓝图边框)
		
		-- 1. 设置 可见性
        if self.imageFrame then
            self.imageFrame:SetVisibility(UE.ESlateVisibility.Collapsed)
        end
		if self.blueprintFrameRoot then
			self.blueprintFrameRoot:SetVisibility(UE.ESlateVisibility.Hidden)
		end
		
		-- 2. 获取边框纹理缓冲 (Get Frame Texture Buffer)
		local iconPath = frameCfg.Icon or ""
		local cachedTexture = self:GetFrameTextureBuffer(iconPath)
		
		-- 3. IsValid 分支
		if UE.IsValid(cachedTexture) then
			-- 纹理有效
            if self.imageFrame then
                self.imageFrame:SetVisibility(UE.ESlateVisibility.HitTestInvisible)
            end
            if self.imageFrame then
                self.imageFrame:SetBrushFromTexture(cachedTexture, false)
            end
            --纹理无效
		else
			if self.asyncLoad then
				-- True 分支: 异步加载边框
				self:AsyncLoadFrame(iconPath)
            else
                -- False 分支: 同步加载
				local resTexture = self:UtGetResWithPath(iconPath)
				local texture2D = nil
				if resTexture then
					texture2D = UE.Cast(UE.UTexture2D, resTexture)
				end
				
				if UE.IsValid(texture2D) then
					-- 设置 imageFrame 可见性为 HitTestInvisible
					if self.imageFrame then
						self.imageFrame:SetVisibility(UE.ESlateVisibility.HitTestInvisible)
                    end
                    -- 设置 Brush from Texture
					if self.imageFrame then
						self.imageFrame:SetBrushFromTexture(texture2D, false)
					end
				else
					if self.imageFrame then
						self.imageFrame:SetVisibility(UE.ESlateVisibility.Hidden)
					end
				end
			end
		end
	else
		-- ========== 流程3: IsBlueprintFrame ~= 0 (蓝图边框) ==========
		
		-- 1. 设置 ImageFrame 可见性为 Hidden
		if self.imageFrame then
			self.imageFrame:SetVisibility(UE.ESlateVisibility.Hidden)
		end
		
		-- 2. 设置 BlueprintFrameRoot 可见性为 HitTestInvisible
		if self.blueprintFrameRoot then
			self.blueprintFrameRoot:SetVisibility(UE.ESlateVisibility.HitTestInvisible)
		end
		
		-- 3. 从 FrameCfg 中断出 BlueprintFramePath 和 ShowJoinGameTime
		local blueprintFramePath = frameCfg.BlueprintFramePath or ""
		local showJoinGameTime = frameCfg.ShowJoinGameTime or 0
		
		-- 4. 设置 ThisBPFrame = BlueprintFramePath
		local thisBPFrame = blueprintFramePath
		
		-- 5. 获取 GetChildAt(0) 的结果
		local childWidget = nil
		if self.blueprintFrameRoot then
			childWidget = self.blueprintFrameRoot:GetChildAt(0)
		end
		local childIsValid = UE.IsValid(childWidget)
		
		-- 6. 分支1 (AND条件):
		-- 条件A: GetChildAt(0) IsValid
		-- 条件B: BlueprintFramePath == inuseBPFrame (相等判断)
		local andCondition = childIsValid and (blueprintFramePath == self.inuseBPFrame)
		
		if andCondition then
			-- ========== 分支1 = TRUE ==========
			-- Cast GetChildAt输出值为UserWidget → 设置 CurBlueprintFrame
			local asUserWidget = UE.Cast(UE.UUserWidget, childWidget)
			if UE.IsValid(asUserWidget) then
				self.curBlueprintFrame = asUserWidget
			end
			
			self:SetFrameBlueprintRes(frameCfg)
			
			-- 分支: ShowJoinGameTime == 1?
			if showJoinGameTime == 1 then
				local registerTimeResult = self:GetRegisterTimeByUid(self.playerUid)
				self:SetRegisterTime(registerTimeResult)
			end
		else
			-- ========== 分支1 = FALSE ==========
			-- ClearChildren(blueprintFrameRoot)
			if self.blueprintFrameRoot then
				self.blueprintFrameRoot:ClearChildren()
			end
			
			-- 分支2: Find(FrameBufferMap, ThisBPFrame) 布尔值
			local foundBPFrame = self.frameBufferMap[thisBPFrame]
			local bFoundInMap = foundBPFrame ~= nil
			
			if bFoundInMap then
				-- ========== 分支2 = TRUE ==========
				-- 设置 CurBlueprintFrame = Find输出的值
				self.curBlueprintFrame = foundBPFrame

				if self.blueprintFrameRoot and UE.IsValid(self.curBlueprintFrame) then
					self.blueprintFrameRoot:AddChild(self.curBlueprintFrame)
				end
				
				-- 设置 inuseBPFrame = ThisBPFrame
				self.inuseBPFrame = thisBPFrame
				
				-- SetFrameBlueprintRes
				self:SetFrameBlueprintRes(frameCfg)
				
				-- 分支: ShowJoinGameTime == 1?
				if showJoinGameTime == 1 then
					local registerTimeResult = self:GetRegisterTimeByUid(self.playerUid)
					self:SetRegisterTime(registerTimeResult)
				end
			else
				-- ========== 分支2 = FALSE ==========
				self:LoadAndCreateBPFrame(thisBPFrame, frameCfg)
			end
		end
	end
end

--- 加载并创建蓝图边框 (内部辅助函数)
---@param blueprintFramePath string 蓝图边框路径
---@param frameCfg table 边框配置
function CommonAvatar_UIBP:LoadAndCreateBPFrame(blueprintFramePath, frameCfg)
	local showJoinGameTime = frameCfg.ShowJoinGameTime or 0
	
	-- 1. Get Frame Blueprint Buffer (Path) → Class
	local cachedClass = self:GetFrameBlueprintBuffer(blueprintFramePath)
	
	-- 2. 分支: IsValidClass?
	if cachedClass and UE.IsValid(cachedClass) then
		-- True (缓存中有 Class): 创建 UserWidget 控件
		local owningPlayer = self:GetOwningPlayer()
		local newWidget = UE.UWidgetBlueprintLibrary.Create(owningPlayer, cachedClass)
		
		if UE.IsValid(newWidget) then
			-- 设置 CurBlueprintFrame = 新控件
			self.curBlueprintFrame = newWidget
			
			-- AddFrameBPBuffer(Widget, Path)
			self:AddFrameBPBuffer(newWidget, blueprintFramePath)
			
			-- AddChildToGrid(BlueprintFrameRoot, 新控件)
			if self.blueprintFrameRoot then
				self.blueprintFrameRoot:AddChild(newWidget)
			end
			
			-- 设置 inuseBPFrame = ThisBPFrame
			self.inuseBPFrame = blueprintFramePath
			
			-- SetFrameBlueprintRes
			self:SetFrameBlueprintRes(frameCfg)
			
			-- 分支: ShowJoinGameTime == 1?
			if showJoinGameTime == 1 then
				local registerTimeResult = self:GetRegisterTimeByUid(self.playerUid)
				self:SetRegisterTime(registerTimeResult)
			end
		end
	else
		-- False (需要异步加载)
		-- 分支: asyncLoad 变量
		if self.asyncLoad then
			-- True: AsyncLoadBPFrame(Path)
			self:AsyncLoadBPFrame(blueprintFramePath)
		else
			-- False: CreateWidgetByPathName(Path, self)
			local newWidget = self:CreateWidgetByPathName(blueprintFramePath)
			
			-- IsValid?
			if UE.IsValid(newWidget) then
				-- True: 设置 CurBlueprintFrame
				self.curBlueprintFrame = newWidget
				
				-- AddFrameBPBuffer
				self:AddFrameBPBuffer(newWidget, blueprintFramePath)
				
				-- AddChildToGrid
				if self.blueprintFrameRoot then
					self.blueprintFrameRoot:AddChild(newWidget)
				end
				
				-- 设置 inuseBPFrame = ThisBPFrame
				self.inuseBPFrame = blueprintFramePath
				
				-- SetFrameBlueprintRes
				self:SetFrameBlueprintRes(frameCfg)
				
				-- 分支: ShowJoinGameTime == 1?
				if showJoinGameTime == 1 then
					local registerTimeResult = self:GetRegisterTimeByUid(self.playerUid)
					self:SetRegisterTime(registerTimeResult)
				end
			end
		end
	end
end

--- 获取头像边框数据表格行 (Get Avatar Frame Row)
---@param RowName string 行名称 (等级转字符串)
---@return table|nil 边框配置, boolean 是否找到
function CommonAvatar_UIBP:GetAvatarFrameRow(RowName)
	-- TODO: 后续实现
	-- 从 AvatarFrame 数据表格中获取行数据
	-- 返回结构体: BP_STRUCT_AvatarFrame_type
	-- {
	--   Type = number,
	--   Desc = string,
	--   Icon = string,
	--   IsBlueprintFrame = number (0 or 1),
	--   BlueprintFramePath = string,
	--   ShowJoinGameTime = number (0 or 1)
	-- }
	return nil, false
end

--- 获取段位边框等级路径 (Get Rank Frame Level Path)
---@param FrameLevel number 边框等级
---@return string 边框图标路径 (失败返回空字符串)
function CommonAvatar_UIBP:GetRankFrameLevelPath(FrameLevel)
	-- 1. 将 FrameLevel 转为字符串作为 Row Name
	local rowName = tostring(FrameLevel or 0)
	
	-- 2. 获取数据表格行 AvatarFrame
	local frameCfg, bRowFound = self:GetAvatarFrameRow(rowName)
	
	-- 分支: Row Not Found
	if not bRowFound or not frameCfg then
		-- 未找到行，返回空路径
		return ""
	end
	
	-- 3. 从结构体中断出 Icon 路径 (BP_STRUCT_AvatarFrame_type)
	local iconPath = frameCfg.Icon or ""
	
	return iconPath
end

--- 设置边框纹理 (Set Frame Texture)
---@param Texture2D UTexture2D 边框纹理
function CommonAvatar_UIBP:SetFrameTexture(Texture2D)
	-- 分支: IsValid(Texture2D)
	if UE.IsValid(Texture2D) then
		-- 真分支: 纹理有效
		-- 1. 设置 imageFrame 可见性为 HitTestInvisible
		if self.imageFrame then
			self.imageFrame:SetVisibility(UE.ESlateVisibility.HitTestInvisible)
		end
		
		-- 2. 设置 Brush from Texture (目标: imageFrame)
		if self.imageFrame then
			self.imageFrame:SetBrushFromTexture(Texture2D, false)
		end
	else
		-- 假分支: 纹理无效，隐藏 imageFrame
		if self.imageFrame then
			self.imageFrame:SetVisibility(UE.ESlateVisibility.Hidden)
		end
	end
end

--- 设置边框纹理扩展 (Set Frame Texture Ext)
--- 根据边框等级和可选纹理设置边框显示
---@param FrameLevel number 边框等级
---@param Texture2D UTexture2D 边框纹理 (可选)
function CommonAvatar_UIBP:SetFrameTextureExt(FrameLevel, Texture2D)
	self.frameLevel = FrameLevel or 0
	
	-- 1. 获取数据表格行 AvatarFrame (Row Name = FrameLevel 转字符串)
	local rowName = tostring(FrameLevel)
	local frameCfg, bRowFound = self:GetAvatarFrameRow(rowName)
	
	-- ========== Not Found流程: 未找到数据表格行 ==========
	if not bRowFound then
		-- 隐藏 ImageFrame 和 BlueprintFrameRoot
		if self.imageFrame then
			self.imageFrame:SetVisibility(UE.ESlateVisibility.Hidden)
		end
		if self.blueprintFrameRoot then
			self.blueprintFrameRoot:SetVisibility(UE.ESlateVisibility.Hidden)
		end
		return
	end
	
	-- 找到行: 设置 FrameCfg 和 CurrentFrameCfg
	self.currentFrameCfg = frameCfg
	
	-- 从结构体中断出 IsBlueprintFrame
	local isBlueprintFrame = frameCfg.IsBlueprintFrame or 0
	
	-- ========== 分支1: IsBlueprintFrame == 0 (普通图片边框) ==========
	if isBlueprintFrame == 0 then
		-- 1. 隐藏 ImageFrame 和 BlueprintFrameRoot
		if self.imageFrame then
			self.imageFrame:SetVisibility(UE.ESlateVisibility.Hidden)
		end
		if self.blueprintFrameRoot then
			self.blueprintFrameRoot:SetVisibility(UE.ESlateVisibility.Hidden)
		end
		
		-- 2. 分支: IsValid(Texture2D)
		if UE.IsValid(Texture2D) then
			-- 调用 SetFrameTexture 并返回
			self:SetFrameTexture(Texture2D)
		end
		return
	end
	
	-- ========== 分支1 = FALSE: IsBlueprintFrame ~= 0 (蓝图边框) ==========
	
	-- 1. 设置 ImageFrame 可见性为 Hidden
	if self.imageFrame then
		self.imageFrame:SetVisibility(UE.ESlateVisibility.Hidden)
	end
	
	-- 2. 设置 BlueprintFrameRoot 可见性为 HitTestInvisible
	if self.blueprintFrameRoot then
		self.blueprintFrameRoot:SetVisibility(UE.ESlateVisibility.HitTestInvisible)
	end
	
	-- 3. 从 FrameCfg 中断出 BlueprintFramePath 和 ShowJoinGameTime
	local blueprintFramePath = frameCfg.BlueprintFramePath or ""
	local showJoinGameTime = frameCfg.ShowJoinGameTime or 0
	
	-- 4. 设置 ThisBPFrame = BlueprintFramePath
	local thisBPFrame = blueprintFramePath
	
	-- 5. 获取 GetChildAt(0) 的结果
	local childWidget = nil
	if self.blueprintFrameRoot then
		childWidget = self.blueprintFrameRoot:GetChildAt(0)
	end
	local childIsValid = UE.IsValid(childWidget)
	
	-- 6. 分支2 (AND条件):
	-- 条件A: GetChildAt(0) IsValid
	-- 条件B: ThisBPFrame == InuseBPFrame (相等判断)
	local andCondition = childIsValid and (thisBPFrame == self.inuseBPFrame)
	
	if andCondition then
		-- ========== 分支2 = TRUE ==========
		-- Cast GetChildAt输出值为UserWidget → 设置 CurBlueprintFrame
		local asUserWidget = UE.Cast(UE.UUserWidget, childWidget)
		if UE.IsValid(asUserWidget) then
			self.curBlueprintFrame = asUserWidget
		end
		
		-- 分支3: ShowJoinGameTime == 1?
		if showJoinGameTime == 1 then
			local registerTimeResult = self:GetRegisterTimeByUid(self.playerUid)
			self:SetRegisterTime(registerTimeResult)
		end
		return
	end
	
	-- ========== 分支2 = FALSE ==========
	-- ClearChildren(blueprintFrameRoot)
	if self.blueprintFrameRoot then
		self.blueprintFrameRoot:ClearChildren()
	end
	
	-- 分支3: IsValidClass(GetFrameBlueprintBuffer(ThisBPFrame).Class)
	local bufferResult = self:GetFrameBlueprintBuffer(thisBPFrame)
	local cachedClass = nil
	if bufferResult then
		cachedClass = bufferResult.Class
	end
	local isValidClass = cachedClass and UE.IsValid(cachedClass)
	
	if isValidClass then
		-- ========== 分支3 = TRUE (缓存中有有效的Class) ==========
		-- 创建 UserWidget 控件
		local owningPlayer = self:GetOwningPlayer()
		local newWidget = UE.UWidgetBlueprintLibrary.Create(owningPlayer, cachedClass)
		
		if UE.IsValid(newWidget) then
			-- 设置 CurBlueprintFrame = 新控件
			self.curBlueprintFrame = newWidget
			
			-- AddFrameBPBuffer(Widget, Path)
			self:AddFrameBPBuffer(newWidget, thisBPFrame)
			
			-- AddChildToGrid(BlueprintFrameRoot, 新控件)
			if self.blueprintFrameRoot then
				self.blueprintFrameRoot:AddChild(newWidget)
			end
			
			-- 设置 inuseBPFrame = ThisBPFrame
			self.inuseBPFrame = thisBPFrame
			
			-- SetFrameBlueprintRes
			self:SetFrameBlueprintRes(frameCfg)
			
			-- 分支: ShowJoinGameTime == 1?
			if showJoinGameTime == 1 then
				local registerTimeResult = self:GetRegisterTimeByUid(self.playerUid)
				self:SetRegisterTime(registerTimeResult)
			end
		end
	else
		-- ========== 分支3 = FALSE (需要加载Class) ==========
		-- 分支: asyncLoad 变量
		if self.asyncLoad then
			-- True: AsyncLoadBPFrame(Path)
			self:AsyncLoadBPFrame(thisBPFrame)
		else
			-- False: CreateWidgetByPathName(Path, self)
			local newWidget = self:CreateWidgetByPathName(thisBPFrame)
			
			-- IsValid?
			if UE.IsValid(newWidget) then
				-- 设置 CurBlueprintFrame = 新控件
				self.curBlueprintFrame = newWidget
				
				-- AddFrameBPBuffer(Widget, Path)
				self:AddFrameBPBuffer(newWidget, thisBPFrame)
				
				-- AddChildToGrid
				if self.blueprintFrameRoot then
					self.blueprintFrameRoot:AddChild(newWidget)
				end
				
				-- 设置 inuseBPFrame = ThisBPFrame
				self.inuseBPFrame = thisBPFrame
				
				-- SetFrameBlueprintRes
				self:SetFrameBlueprintRes(frameCfg)
				
				-- 分支: ShowJoinGameTime == 1?
				if showJoinGameTime == 1 then
					local registerTimeResult = self:GetRegisterTimeByUid(self.playerUid)
					self:SetRegisterTime(registerTimeResult)
				end
			end
		end
	end
end

--- 获取边框纹理缓冲 (Get Frame Texture Buffer)
---@param Path string 边框路径
---@return UTexture2D|nil 缓存的纹理
function CommonAvatar_UIBP:GetFrameTextureBuffer(Path)
	-- TODO: 后续实现
	-- 从缓存中获取边框纹理
	return nil
end

--- 获取蓝图边框缓冲 (Get Frame Blueprint Buffer)
---@param Path string 蓝图边框路径
---@return UClass|nil 缓存的类
function CommonAvatar_UIBP:GetFrameBlueprintBuffer(Path)
	-- TODO: 后续实现
	-- 从缓存中获取蓝图边框类
	if self.frameBufferMap and self.frameBufferMap[Path] then
		-- 这里存的是实例，需要另外存类
		return nil
	end
	return nil
end

--- 通过路径名创建控件 (Create Widget by Path Name)
---@param Path string 蓝图路径
---@return UUserWidget|nil 创建的控件
function CommonAvatar_UIBP:CreateWidgetByPathName(Path)
	-- TODO: 后续实现
	-- 同步加载并创建控件
	if not Path or Path == "" then
		return nil
	end
	
	local widgetClass = UE.LoadClass(Path)
	if UE.IsValid(widgetClass) then
		local owningPlayer = self:GetOwningPlayer()
		return UE.UWidgetBlueprintLibrary.Create(owningPlayer, widgetClass)
	end
	
	return nil
end

--- 隐藏额外图标 (Hide Extra Icon)
--- 蓝图流程: DynaCanvas_Root IsValid → SetDynaWidgetVisibility(DynaWidget_ExtraIcon, Collapsed)
function CommonAvatar_UIBP:HideExtraIcon()
	-- 1. 检查 DynaCanvas_Root 是否有效
	if not UE.IsValid(self.DynaCanvas_Root) then
		return
	end
	
	-- 2. 设置动态控件可见性为 Collapsed
	self:SetDynaWidgetVisibility("DynaWidget_ExtraIcon", UE.ESlateVisibility.Collapsed)
end

--- 显示额外图标 (Show Extra Icon)
--- 蓝图流程: DynaCanvas_Root IsValid → SetDynaWidgetVisibility(DynaWidget_ExtraIcon, HitTestInvisible) 
---          → GetDynaWidget(DynaWidget_ExtraIcon) → IsValid → Slot as Canvas Slot 
---          → SetPosition → SetSize → SetZOrder → GetChildByName(Image_ExtraIcon) 
---          → Cast to Image → SetImgWithPath(IconPath)
---@param IconPath string 图标路径
---@param Position FVector2D 位置
---@param Size FVector2D 大小
---@param ZOrder number 层级顺序
function CommonAvatar_UIBP:ShowExtraIcon(IconPath, Position, Size, ZOrder)
	-- 1. 检查 DynaCanvas_Root 是否有效
	if not UE.IsValid(self.DynaCanvas_Root) then
		return
	end
	
	-- 2. 设置动态控件可见性为 HitTestInvisible
	self:SetDynaWidgetVisibility("DynaWidget_ExtraIcon", UE.ESlateVisibility.HitTestInvisible)
	
	-- 3. 获取动态控件
	local widget = self:GetDynaWidget("DynaWidget_ExtraIcon", false)
	
	-- 4. 检查控件是否有效
	if not UE.IsValid(widget) then
		return
	end
	
	-- 5. 获取 Canvas Slot 并设置位置、大小、层级
	local slot = UE.UWidgetLayoutLibrary.SlotAsCanvasSlot(widget)
	if UE.IsValid(slot) then
		slot:SetPosition(Position)
		slot:SetSize(Size)
		slot:SetZOrder(ZOrder or 0)
	end
	
	-- 6. 获取子控件 Image_ExtraIcon
	local imageWidget = widget:GetChildByName("Image_ExtraIcon")
	if not UE.IsValid(imageWidget) then
		return
	end
	
	-- 7. 类型转换为 Image
	local imageComp = UE.Cast(UE.UImage, imageWidget)
	if not UE.IsValid(imageComp) then
		return
	end
	
	-- 8. 设置图片路径
	local success = self:SetImgWithPath(imageComp, IconPath, false)
	
	-- 9. 根据设置结果设置可见性
	if success then
		widget:SetVisibility(UE.ESlateVisibility.HitTestInvisible)
	else
		widget:SetVisibility(UE.ESlateVisibility.Collapsed)
	end
end

--- 跳过缓冲 (Skip Buffer)
--- 蓝图流程: 设置 disableBuffering = true
function CommonAvatar_UIBP:SkipBuffer()
	self.disableBuffering = true
end

--- 设置强制Web (Set Force Web)
--- 蓝图流程: 设置 forceWeb 变量
---@param InWeb boolean 是否强制使用Web
function CommonAvatar_UIBP:SetForceWeb(InWeb)
	self.forceWeb = InWeb or false
end

--- 设置团队竞技等级 (Set Team Level)
--- 图3/4: 设置团队竞技等级显示，包括文本和图标
---@param Level number 团队等级
function CommonAvatar_UIBP:SetTeamLevel(Level)
	Level = Level or 0
	
	-- 1. 设置 TextPlayerLevel 可见性为 Collapsed
	if self.textPlayerLevel then
		self.textPlayerLevel:SetVisibility(UE.ESlateVisibility.Collapsed)
	end
	
	-- 2. 设置 CanvasTeamLevelRoot 可见性为 SelfHitTestInvisible
	if self.canvasTeamLevelRoot then
		self.canvasTeamLevelRoot:SetVisibility(UE.ESlateVisibility.SelfHitTestInvisible)
	end
	
	-- 3. 设置 TextTeamLevel 文本 (Level 转为 Text)
	if self.textTeamLevel then
		self.textTeamLevel:SetText(UE.FText(tostring(Level)))
	end
	
	-- 4. 获取数据表格行 TeamFightLevelConfig
	local rowName = tostring(Level)
	local levelConfig, bRowFound = self:GetTeamFightLevelConfigRow(rowName)
	
	if not bRowFound or not levelConfig then
		return
	end
	
	-- 5. 从结构体中断出 LevelBigIconPath
	local levelBigIconPath = levelConfig.LevelBigIconPath or ""
	
	-- 6. 检查 ImageTeamLevelIcon 是否有效
	if not UE.IsValid(self.imageTeamLevelIcon) then
		return
	end
	
	-- 7. 创建软对象引用路径并设置图片
	local softObjectPath = UE.FSoftObjectPath(levelBigIconPath)
	self.imageTeamLevelIcon:SetBrushFromAssetReference(softObjectPath)
end

--- 获取团队竞技等级配置表格行 (Get Team Fight Level Config Row)
---@param RowName string 行名称 (等级转字符串)
---@return table|nil 等级配置, boolean 是否找到
function CommonAvatar_UIBP:GetTeamFightLevelConfigRow(RowName)
	-- TODO: 后续实现
	-- 从 TeamFightLevelConfig 数据表格中获取行数据
	-- 返回结构体: BP_STRUCT_TeamFightLevelConfig_type
	-- {
	--   LevelBigIconPath = string,
	--   LevelSmallIconPath = string,
	--   Exp = number
	-- }
	return nil, false
end

--- 加载图标完成 (Load Icon Finish)
--- 图6: 加载图标完成回调，不同于 OnLoadIconFinish
---@param Obj UObject 加载的对象
function CommonAvatar_UIBP:LoadIconFinish(Obj)
	-- 1. 类型转换为 Texture2D
	local texture2D = nil
	if Obj then
		texture2D = UE.Cast(UE.UTexture2D, Obj)
	end
	
	-- 2. IsValid 检查
	if not UE.IsValid(texture2D) then
		return
	end
	
	-- 3. 设置 imagePlayer 的 Brush from Texture
	if self.imagePlayer then
		self.imagePlayer:SetBrushFromTexture(texture2D, false)
	end
	
	-- 4. 设置 imagePlayer 可见性为 Visible
	if self.imagePlayer then
		self.imagePlayer:SetVisibility(UE.ESlateVisibility.Visible)
	end
	
	-- 5. 调用 PlayerIconLoadFinish (目标 self, Texture)
	if self.PlayerIconLoadFinish then
		self.PlayerIconLoadFinish(self, texture2D)
	end
end

--- 使用异步加载 (Use Async Load)
--- 图7: 设置 asyncLoad 变量
---@param Async boolean 是否使用异步加载
function CommonAvatar_UIBP:UseAsyncLoad(Async)
	self.asyncLoad = Async or false
end

--- 清空缓冲 (Clear Buffer)
--- 图8: 清空 FrameBufferMap 和 FrameBufferList
function CommonAvatar_UIBP:ClearBuffer()
	-- 1. 清空 frameBufferMap
	self.frameBufferMap = {}
	
	-- 2. 清空 frameBufferList
	self.frameBufferList = {}
end

--============================================================
-- 动态控件辅助函数
--============================================================

--- 设置动态控件可见性 (Set Dyna Widget Visibility)
--- 目标: DynaCanvas_Root (Dyna Canvas Panel)
---@param DynaWidgetName string 动态控件名称
---@param Visibility ESlateVisibility 可见性
function CommonAvatar_UIBP:SetDynaWidgetVisibility(DynaWidgetName, Visibility)
	if not UE.IsValid(self.DynaCanvas_Root) then
		return
	end
	
	-- 调用 DynaCanvasPanel 的 SetDynaWidgetVisibility 方法
	if self.DynaCanvas_Root.SetDynaWidgetVisibility then
		self.DynaCanvas_Root:SetDynaWidgetVisibility(DynaWidgetName, Visibility)
	end
end

--- 获取动态控件 (Get Dyna Widget)
--- 目标: DynaCanvas_Root (Dyna Canvas Panel)
---@param DynaWidgetName string 动态控件名称
---@param NotCreate boolean 是否不创建 (默认 false)
---@return UWidget|nil 动态控件
function CommonAvatar_UIBP:GetDynaWidget(DynaWidgetName, NotCreate)
	if not UE.IsValid(self.DynaCanvas_Root) then
		return nil
	end
	
	-- 调用 DynaCanvasPanel 的 GetDynaWidget 方法
	if self.DynaCanvas_Root.GetDynaWidget then
		return self.DynaCanvas_Root:GetDynaWidget(DynaWidgetName, NotCreate or false)
	end
	
	return nil
end

--- 设置图片路径 (Set Img With Path)
--- 使用路径设置图片
---@param ImgRef UImage 图片控件引用
---@param ImgPath string 图片路径
---@param IsMatchSize boolean 是否匹配大小
---@return boolean 是否设置成功
function CommonAvatar_UIBP:SetImgWithPath(ImgRef, ImgPath, IsMatchSize)
	if not UE.IsValid(ImgRef) then
		return false
	end
	
	if not ImgPath or ImgPath == "" then
		return false
	end
	
	-- 尝试加载图片资源
	local texture = UE.LoadObject(ImgPath)
	if not UE.IsValid(texture) then
		return false
	end
	
	-- 转换为 Texture2D
	local texture2D = UE.Cast(UE.UTexture2D, texture)
	if not UE.IsValid(texture2D) then
		return false
	end
	
	-- 设置 Brush from Texture
	ImgRef:SetBrushFromTexture(texture2D, IsMatchSize or false)
	
	return true
end

--- 设置图片路径 (Set Image With Path)
--- 扩展版本，支持异步加载
---@param InImage UImage 图片控件
---@param InImagePath string 图片路径
---@param InMatchSize boolean 是否匹配大小
---@param InAsync boolean 是否异步加载
---@param InAsyncClearFirst boolean 异步加载时是否先清除
---@return boolean 是否设置成功 (同步模式下) 或 true (异步模式下)
function CommonAvatar_UIBP:SetImageWithPath(InImage, InImagePath, InMatchSize, InAsync, InAsyncClearFirst)
	if not UE.IsValid(InImage) then
		return false
	end
	
	if not InImagePath or InImagePath == "" then
		return false
	end
	
	-- 异步加载时先清除
	if InAsyncClearFirst then
		InImage:SetBrushFromTexture(nil, false)
	end
	
	if InAsync then
		-- 异步加载模式
		local softObjectPath = UE.FSoftObjectPath(InImagePath)
		if UE.UAssetManager then
			UE.UAssetManager.GetAssetByAssetReferenceAsync(
				softObjectPath,
				function(LoadObject)
					if UE.IsValid(InImage) and UE.IsValid(LoadObject) then
						local texture2D = UE.Cast(UE.UTexture2D, LoadObject)
						if UE.IsValid(texture2D) then
							InImage:SetBrushFromTexture(texture2D, InMatchSize or false)
						end
					end
				end,
				false
			)
		end
		return true
	else
		-- 同步加载模式
		return self:SetImgWithPath(InImage, InImagePath, InMatchSize)
	end
end

return CommonAvatar_UIBP