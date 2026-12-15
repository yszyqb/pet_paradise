---@class UGCPlayerState_C:BP_UGCPlayerState_C
---@field UIDictionary ULuaMapHelper<FString, UUserWidget>
---@field Class UClass
--Edit Below--

-- 设置UGC日志开关
-- UGC_DEV_LOG = true
-- _G.bEnableUGCDebugLog = 1

local UGCPlayerState = {}
local ExpLevelUp = require("Script.gamemode.ExpLevelUp") -- 新宠经验权威登记入口
local PetMasterConfig = require("Script.Common.PetMasterConfig") -- 全 30 宠统一主配置真源
local PetProgressionCalc = require("Script.Common.Utils.PetProgressionCalc") -- 表 21 数值加算池与四维上限算子
local Phase2ArchiveHelper = require("Script.Common.Utils.Phase2ArchiveHelper") -- （2）期运行时元数据注册表

AdoptLocation = {}

function UGCPlayerState:ReceiveBeginPlay()
	--[[ output log disabled ]]
	local hasAuthority = self and self:HasAuthority() or false -- 当前玩家状态实例是否运行在服务端权威端
	--[[ output log disabled ]]
	-- self:SpawnPet("Asset/PetWorkingArea/Cube_Blueprint.Cube_Blueprint_c",{X = 21020.0, Y = 29020.0, Z = 100.0},
	--     {X = 0, Y = 0, Z = 0},
	--     {X = 1.0, Y = 1.0, Z = 1.0})
	-- UGCGameSystem.SetTimer(self,self.CallBack,5,false)
	-- self:UICreate("Asset/UI/Test.Test_c","TestUI")
	-- self:UICreate("Asset/UI/AdoptUI.AdoptUI_c","AdoptUI")
	-- self:UICreate("Asset/UI/WorkingUI/ChoosePet/ChoosePet_c","TestUI")
	if hasAuthority then
		--[[ output log disabled ]]
		AdoptLocation = { X = 22130.0, Y = 34190.0, Z = -1010.0 }
	else
		--[[ output log disabled ]]
	end
	--[[ output log disabled ]]
	-- 礼包测试按钮
	-- local GiftPackUIClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath(
	-- 	"ExtendResource/GiftPack/OfficialPackage/Asset/GiftPack/Blueprint/WBP_GiftPackBtn.WBP_GiftPackBtn_C"))
	-- local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	-- local GiftPackUI = UserWidget.NewWidgetObjectBP(PlayerController, GiftPackUIClass)
	-- -- GiftPackUI:AddToViewport(12000)
	-- self:UICreate("Asset/UI/CreateUI/TestButton.TestButton_c","TestButton")
end

-- UI初始化创建管理
function UGCPlayerState:UICreate(UIPath, UIName)
	if self:HasAuthority() then
	else
		--[[ output log disabled ]]
		local Path = UGCGameSystem.GetUGCResourcesFullPath(UIPath)
		--[[ output log disabled ]]
		local Class = UGCObjectUtility.LoadClass(Path)
		if not Class then
			ugcprint("[UGCPlayerState] 错误: 无法加载UI类: " .. tostring(Path))
			return
		end
		local UI = UGCWidgetManagerSystem.CreateWidget(Class)
		if not UI then
			ugcprint("[UGCPlayerState] 错误: 无法创建UI实例")
			return
		end
		--[[ output log disabled ]]
		-- self.UIDictionary:Add(UIName, UI)
		UI:AddToViewport()
		--[[ output log disabled ]]
		return UI
	end
end

function UGCPlayerState:Print()
	if self:HasAuthority() then
		--[[ output log disabled ]]
	else
		--[[ output log disabled ]]
	end
end

function UGCPlayerState:SetAdoptLocation(Location)
	if not self:HasAuthority() then
		AdoptLocation = Location
	end
end

-- 首次生成宠物,赋予名字，加入存档数组中；
---@param self UGCPlayerState_C 玩家状态实例
---@param Path string 宠物蓝图路径
---@param Rotation table 旋转
---@param Scale table 缩放
---@param Name string 宠物名称
---@param Texture UObject 纹理对象（PetPool表中的Texture列）
---@param CharmValue number 可选，宠物魅力值（仅购蛋时传入，宠物池档次决定）
---@param ModelName string 可选，宠物3D展示模型蓝图名（用于WarehouseData.UI3D）
---@param PetKey string 可选，宠物逻辑主键（研发期占位代理识别用）
---@return AActor|nil PetActor 成功时返回生成的宠物Actor，失败或非服务端时返回nil
function UGCPlayerState:SpawnPet(Path, Rotation, Scale, Name, Texture, CharmValue, ModelName, PetKey)
	local hasAuthority = self and self:HasAuthority() or false -- 当前玩家状态实例是否运行在服务端权威端
	local spawnedPetActor = nil -- 本函数成功生成并完成注册的宠物Actor
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	if hasAuthority then
		--[[ output log disabled ]]
		local spawnOk, spawnError = pcall(function() -- 宠物生成、属性初始化及控制器注册的保护执行结果
			local PetCharmConfig = require("Script.Common.Utils.PetCharmConfig") -- 统一宠物魅力基础值与成长规则模块
			local path = UGCGameSystem.GetUGCResourcesFullPath(Path) -- 宠物蓝图完整资源路径
			local PetClass = UGCObjectUtility.LoadClass(path) -- 根据资源路径加载的宠物蓝图类
			--[[ output log disabled ]]
			if PetClass then
				--[[ output log disabled ]]
				local PetActor = UGCActorComponentUtility.SpawnActor(self, PetClass, AdoptLocation, Rotation, Scale) -- 新生成的宠物Actor
				if PetActor then
					--[[ output log disabled ]]
					local ownerPawn = UGCGameSystem.GetPlayerPawnByPlayerState(self) -- 新宠物归属的玩家Pawn
					if not ownerPawn then
						ugcprint("【UGCPlayerState+SpawnPet】错误: OwnerPawn为空，无法保证新宠物四项属性等于玩家上限，终止本次生成")
						local destroyOk, destroyError = pcall(function() -- OwnerPawn缺失时清理孤立宠物Actor的保护执行结果与错误信息
							UGCActorComponentUtility.DestroyActor(PetActor)
						end)
						if destroyOk then
							--[[ output log disabled ]]
						else
							ugcprint("【UGCPlayerState+SpawnPet】错误: OwnerPawn缺失时清理宠物Actor失败，Error=" .. tostring(destroyError))
						end
						error("OwnerPawn为空，无法初始化新宠物")
					else
						--[[ output log disabled ]]
						local setOwnerOk, setOwnerError = pcall(function() -- 设置新宠物Owner的保护执行结果与错误信息
							UGCActorComponentUtility.SetOwner(PetActor, ownerPawn)
						end)
						if setOwnerOk then
							--[[ output log disabled ]]
						else
							ugcprint("【UGCPlayerState+SpawnPet】错误: 新宠物Owner设置失败，OwnerPawn=" .. tostring(ownerPawn) .. ", Error=" .. tostring(setOwnerError))
						end
					end
					local Controller = UGCGameSystem.GetPlayerControllerByPlayerState(self) -- 新宠物所属玩家控制器
					local resolvedPetKey = (type(PetKey) == "string" and PetKey ~= "") and PetKey or nil
					if not resolvedPetKey then
						local cfgByPathOrModel = PetMasterConfig.GetByPetPath(Path) or PetMasterConfig.GetByModelName(ModelName)
						if cfgByPathOrModel and type(cfgByPathOrModel.PetKey) == "string" and cfgByPathOrModel.PetKey ~= "" then
							resolvedPetKey = cfgByPathOrModel.PetKey
						end
					end
					PetActor.Name = Name or ""
					PetActor.PetPath = Path or ""
					PetActor.PlayerController = Controller
					if resolvedPetKey then
						PetActor.PetKey = resolvedPetKey
					end
					local tierStatusMaxMap = PetProgressionCalc.GetPetStatusMax(Controller, {
						Path = Path or "",
						PetKey = resolvedPetKey,
						Level = 1,
						StarLevel = 0,
						RebirthLevel = 0,
					}, ownerPawn)
					-- 在第一次 StatusChange 之前初始化，避免继承蓝图的缩小标记。
					UGCAttributeSystem.SetGameAttributeValue(PetActor, "Level", 1)
					UGCAttributeSystem.SetGameAttributeValue(PetActor, "Size", 1)
					UGCAttributeSystem.SetGameAttributeValue(PetActor, "Reducing", 0)
					ugcprint("【UGCPlayerState+SpawnPet】新宠初始化 self=" .. tostring(self) .. " HasAuthority=true Reducing=" .. tostring(UGCAttributeSystem.GetGameAttributeValue(PetActor, "Reducing")))
					local petMaxAttributeMap = { -- 玩家四项宠物上限属性到宠物当前状态属性的映射表
						PetHealthMaxAdd = "HP",
						PetHungerMaxAdd = "Hunger",
						PetMoodMaxAdd = "Mood",
						PetCleanMaxAdd = "Cleanliness",
					}
					local resolvedPetCurrentValues = { HP = 100, Hunger = 100, Mood = 100, Cleanliness = 100 } -- 新宠物四项当前状态最终初始值
					--[[ output log disabled ]]
					for maxAttributeName, currentAttributeName in pairs(petMaxAttributeMap) do -- 遍历玩家上限属性名与宠物当前状态属性名
						local ownerMaxValue = tonumber(UGCAttributeSystem.GetGameAttributeValue(ownerPawn, maxAttributeName)) or 100 -- 主人当前对应宠物属性上限
						if ownerMaxValue <= 0 then
							--[[ output log disabled ]]
							ownerMaxValue = 100
						else
							--[[ output log disabled ]]
						end
						ownerMaxValue = math.max(ownerMaxValue, (tierStatusMaxMap and tierStatusMaxMap[currentAttributeName]) or 100)
						UGCAttributeSystem.SetGameAttributeValue(PetActor, maxAttributeName, ownerMaxValue)
						local currentBeforeStatusChange = tonumber(UGCAttributeSystem.GetGameAttributeValue(PetActor, currentAttributeName)) or 0 -- 写入前的宠物当前状态值
						local statusChangeOk, statusChangeResult = pcall(function()
							if not PetActor.StatusChange then
								ugcprint("【UGCPlayerState+SpawnPet】错误: PetActor缺少StatusChange，拒绝直接写入四项宠物属性, CurrentAttribute=" .. tostring(currentAttributeName))
								error("PetActor.StatusChange不存在")
							end
							return PetActor:StatusChange(ownerMaxValue - currentBeforeStatusChange, currentAttributeName)
						end)
						if not statusChangeOk or statusChangeResult == false then
							ugcprint("【UGCPlayerState+SpawnPet】错误: 通过StatusChange初始化宠物当前属性失败, CurrentAttribute=" .. tostring(currentAttributeName) .. ", Error=" .. tostring(statusChangeResult))
						else
							--[[ output log disabled ]]
						end
						resolvedPetCurrentValues[currentAttributeName] = ownerMaxValue
						--[[ output log disabled ]]
					end
					local restoreTimerOk, restoreTimerError = pcall(function() -- 新宠物四项上限生效后再次回满当前值的定时器创建结果与错误信息
						UGCGameSystem.SetTimer(PetActor, function()
							--[[ output log disabled ]]
							local delayedRestoreOk, delayedRestoreError = pcall(function() -- 新宠物四项属性延迟回满执行结果与错误信息
								local delayedTierMaxMap = PetProgressionCalc.GetPetStatusMax(Controller, {
									Path = Path or "",
									PetKey = resolvedPetKey,
									Level = 1,
									StarLevel = 0,
									RebirthLevel = 0,
								}, ownerPawn)
								for maxAttributeName, currentAttributeName in pairs(petMaxAttributeMap) do -- 再次遍历玩家上限与宠物当前属性映射
									local delayedOwnerMaxValue = tonumber(UGCAttributeSystem.GetGameAttributeValue(ownerPawn, maxAttributeName)) or resolvedPetCurrentValues[currentAttributeName] or 100 -- 延迟回调执行时玩家最新的对应上限
									if delayedOwnerMaxValue <= 0 then
										--[[ output log disabled ]]
										delayedOwnerMaxValue = 100
									else
										--[[ output log disabled ]]
									end
									delayedOwnerMaxValue = math.max(delayedOwnerMaxValue, (delayedTierMaxMap and delayedTierMaxMap[currentAttributeName]) or 100)
									UGCAttributeSystem.SetGameAttributeValue(PetActor, maxAttributeName, delayedOwnerMaxValue)
									local delayedCurrentBeforeStatusChange = tonumber(UGCAttributeSystem.GetGameAttributeValue(PetActor, currentAttributeName)) or 0 -- 延迟恢复前的宠物当前状态值
									local delayedStatusChangeOk, delayedStatusChangeResult = pcall(function()
										if not PetActor.StatusChange then
											ugcprint("【UGCPlayerState+SpawnPet】错误: 延迟初始化时PetActor缺少StatusChange，拒绝直接写入四项宠物属性, CurrentAttribute=" .. tostring(currentAttributeName))
											error("PetActor.StatusChange不存在")
										end
										return PetActor:StatusChange(delayedOwnerMaxValue - delayedCurrentBeforeStatusChange, currentAttributeName)
									end)
									if not delayedStatusChangeOk or delayedStatusChangeResult == false then
										ugcprint("【UGCPlayerState+SpawnPet】错误: 延迟通过StatusChange初始化宠物当前属性失败, CurrentAttribute=" .. tostring(currentAttributeName) .. ", Error=" .. tostring(delayedStatusChangeResult))
									else
										--[[ output log disabled ]]
									end
									local observedCurrentValue = UGCAttributeSystem.GetGameAttributeValue(PetActor, currentAttributeName) -- 延迟回满后的宠物当前属性观察值
									if tonumber(observedCurrentValue) and tonumber(observedCurrentValue) >= delayedOwnerMaxValue then
										--[[ output log disabled ]]
									else
										ugcprint("【UGCPlayerState+SpawnPet】错误: 延迟回满观察值未达到目标，CurrentAttribute=" .. tostring(currentAttributeName) .. ", observedValue=" .. tostring(observedCurrentValue) .. ", targetValue=" .. tostring(delayedOwnerMaxValue))
									end
								end
							end)
							if delayedRestoreOk then
								--[[ output log disabled ]]
							else
								ugcprint("【UGCPlayerState+SpawnPet】错误: 新宠物四项属性延迟回满异常，Error=" .. tostring(delayedRestoreError))
								ugcprint("【UGCPlayerState+SpawnPet】=== [执行新宠物四项属性延迟回满]完毕：失败 ===")
							end
						end, 0.1, false)
					end)
					if restoreTimerOk then
						--[[ output log disabled ]]
					else
						ugcprint("【UGCPlayerState+SpawnPet】错误: 新宠物四项属性延迟回满定时器创建失败，保留同帧初始化结果，Error=" .. tostring(restoreTimerError))
					end
					local minimumCharm = PetCharmConfig.GetMinimumCharm(Path, 1, resolvedPetKey) -- 新宠物1级时按档次计算的基础魅力
					local resolvedCharm = math.max(tonumber(CharmValue) or 0, minimumCharm) -- 兼容旧参数且不低于新基础魅力的最终魅力
					UGCAttributeSystem.SetGameAttributeValue(PetActor, "CharmValue", resolvedCharm)

					local texturePathStr = "" -- 用于存档和网络复制的纹理资源相对路径
					if type(Texture) == "string" then
						--[[ output log disabled ]]
						texturePathStr = Texture
					elseif type(Texture) == "userdata" then
						--[[ output log disabled ]]
						local fullTextureString = tostring(Texture) -- Texture对象转换后的完整描述字符串
						local fullTexturePath = string.match(fullTextureString, " ([%S]+) @") or "" -- 从对象描述中提取的完整纹理路径
						texturePathStr = string.gsub(fullTexturePath, "^/[^/]+/", "")
					else
						--[[ output log disabled ]]
					end

					local Pet = { -- 新宠物写入控制器结构数组的初始快照
						Location = AdoptLocation, Path = Path, PetActor = PetActor, Name = Name, TexturePath = texturePathStr,
						Hunger = resolvedPetCurrentValues.Hunger,
						Cleanliness = resolvedPetCurrentValues.Cleanliness,
						Mood = resolvedPetCurrentValues.Mood,
						HP = resolvedPetCurrentValues.HP,
						Level = 1, Experience = 0,
						Size = 1, Reducing = 0, EXPMax = 100, Canwork = 1, Behavior = 1, CharmValue = resolvedCharm,
						StarLevel = 0, RebirthLevel = 0,
					}
					if resolvedPetKey then
						Pet.PetKey = resolvedPetKey
					end
					--[[ output log disabled ]]
					if Controller and Controller.PetDataArr and Controller.PetDataStrct then
						--[[ output log disabled ]]
						Phase2ArchiveHelper.SetPetRuntimeMeta(Controller, PetActor, {
							PetKey = resolvedPetKey,
							StarLevel = 0,
							RebirthLevel = 0,
							Path = Path or "",
							Behavior = 1,
						})
						Controller:AddWarehouseData(PetActor, Name, texturePathStr, ModelName)
						Controller.PetDataArr:Add(PetActor)
						Controller.PetDataStrct:Add(Pet)
						-- 新宠首级等级/经验/上限来自本条结构记录，保留实际首级上限，不拿 Actor 默认值覆盖。
						ExpLevelUp.RegisterProgress(Controller, Pet, PetActor, Pet.Level, Pet.Experience, Pet.EXPMax)
						-- （2）期图鉴：任何途径获得新宠立即只增不减点亮图鉴并同步客户端红点
						local dexOk, dexErr = pcall(function()
							local PetDexService = require("Script.Common.Service.PetDexService")
							PetDexService.RecordPetProgress(Controller, resolvedPetKey or Path, 0, 0, {
								modelName = ModelName,
								persist = false,
								skipCharmRefresh = true,
								playerPawn = ownerPawn,
							})
						end)
						if not dexOk then
							ugcprint("【UGCPlayerState+SpawnPet】警告: 点亮图鉴记录失败, Error=" .. tostring(dexErr))
						end
						if Controller.OnPetBehaviorChanged then
							Controller:OnPetBehaviorChanged(PetActor, 1)
						elseif Controller.RefreshTotalCharmValue then
							Controller:RefreshTotalCharmValue()
						end
						spawnedPetActor = PetActor
					else
						ugcprint("【UGCPlayerState+SpawnPet】错误: 控制器或宠物数组为空，Controller=" .. tostring(Controller))
					end
				else
					ugcprint("【UGCPlayerState+SpawnPet】错误: 宠物Actor生成失败，Path=" .. tostring(path))
				end
			else
				ugcprint("【UGCPlayerState+SpawnPet】错误: 宠物类加载失败，Path=" .. tostring(path))
			end
		end)
		if spawnOk then
			--[[ output log disabled ]]
		else
			ugcprint("【UGCPlayerState+SpawnPet】错误: " .. tostring(spawnError))
		end
	else
		--[[ output log disabled ]]
	end
	if spawnedPetActor then
		--[[ output log disabled ]]
	else
		ugcprint("【UGCPlayerState+SpawnPet】=== [生成宠物]完毕：失败或非服务端 ===")
	end
	return spawnedPetActor
end

return UGCPlayerState
