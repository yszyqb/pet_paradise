---@class UGCPlayerController_C:BP_UGCPlayerController_C
---@field UGCMailboxComponent UGCMailboxComponent_C
---@field TaskTemplateComponent TaskTemplateComponent_C
---@field SignInEventComponent SignInEventComponent_C
---@field RankingListComponent RankingListComponent_C
---@field GiftPackComponent GiftPackComponent_C
---@field ShopV2Component ShopV2Component_C
---@field PetStateUI FPetStateUI__pf2203198694
---@field WarehouseData ULuaArrayHelper<FWarehouseData__pf2203198694>
---@field WorkArea AActor
---@field PetDataArr ULuaArrayHelper<AActor>
---@field PetDataStrct ULuaArrayHelper<FPetDataStrct__pf2203198694>
---@field ChenHaoShuJu FChenHaoShuJu__pf2203198694
---@field PetId ULuaArrayHelper<int32>
---@field CoinShop FCoinShop__pf2203198694
---@field FirstAdoptPet bool
--Edit Below--

local RankExclusiveTitle = require("Script.Common.Utils.RankExclusiveTitle")
local AttributeHelper = require("Script.Common.Attribute.AttributeHelper")
local StatusChange = require("Script.gamemode.StatusChange")
local PetSkillTargetHelper = require("Script.Common.Utils.PetSkillTargetHelper")
local PaidCareSkillHelper = require("Script.Blueprint.Prefabs.Skills.Advanced.PaidCareSkillHelper")
local TimeUtils = require("Script.Common.Utils.TimeUtils")
local UIUtils = require("Script.Common.UI.UIUtils")
local TipsPopupHelper = require("Script.Common.UI.TipsPopupHelper")
local CareZoneSkillHelper = require("Script.Common.Utils.CareZoneSkillHelper")
local WorkDistrictDisplayRegistry = require("Script.Common.Utils.WorkDistrictDisplayRegistry")
local ExpLevelUp = require("Script.gamemode.ExpLevelUp") -- 战力/等级判断的权威等级来源
local UGCEventSystem = require("Script.Common.Utils.UGCEventSystem")
-- RPC 分发脚本
local CF_KHDRPC = require("Script.Blueprint.CF_KHDRPC")
local CF_FWDRPC = require("Script.Blueprint.CF_FWDRPC")
local ControllerExitGame = require("Script.gamemode.ControllerExitGame") -- 统一最终存档与UID幂等状态模块
local RideOccupancyManager = require("Script.Common.Ride.RideOccupancyManager")
local CleanPetSlotManager = require("Script.Common.Utils.CleanPetSlotManager") -- 清洗区四角站位占用管理
local GamePartAccessor = require("Script.Common.Utils.GamePartAccessor") -- 排行榜 GamePart 与安全调用公共入口
local WidgetLayoutHelper = require("Script.Common.Utils.WidgetLayoutHelper") -- 主界面布局统一切换器（幂等 + 失败重试 + 延迟兜底）
local ShopUseTipSuppressor = require("Script.Common.Utils.ShopUseTipSuppressor") -- 商城虚拟物品自动转背包时屏蔽误导性「使用道具成功」弹窗
local PetProgressionCalc = require("Script.Common.Utils.PetProgressionCalc") -- 表 21 防崩坏统一数值加算池算子
local Phase2ArchiveHelper = require("Script.Common.Utils.Phase2ArchiveHelper") -- （2）期纯 Lua 运行时宠物元数据注册表
--- 获取排行榜管理全局 Actor。
--- @return AActor|nil GlobalActor 排行榜管理全局 Actor，未加载时返回 nil。
local GetGlobalActor = GamePartAccessor.GetRankingListGlobalActor -- 保留原调用名，统一走公共实现

--- 安全执行回调函数，并在失败时返回默认值。
--- @param callback function 需要通过 pcall 保护执行的回调函数。
--- @param defaultValue any 回调执行失败时返回的默认值。
--- @return any result 回调成功时返回执行结果，失败时返回 defaultValue。
local TryCall = GamePartAccessor.TryCall -- 保留原调用名，统一走公共实现

local UGCPlayerController = {}

local BACKGROUND_MUSIC_PATH = "Asset/WwiseEvent/BackgroudMusic.BackgroudMusic" -- 玩家本地循环背景音乐资源路径
_G.GM_BackgroundMusicEnabled = _G.GM_BackgroundMusicEnabled ~= false -- GM调试开关：false时禁止播放背景音乐

--- 客户端启动本地背景音乐，声音挂载到当前玩家控制器，避免广播给其他玩家。
function UGCPlayerController:StartLocalBackgroundMusic()
    if self:HasAuthority() or self._BackgroundMusicStarted or _G.GM_BackgroundMusicEnabled == false then
        return self._BackgroundMusicStarted == true
    end

    local localPlayerController = UGCGameSystem.GetLocalPlayerController()
    if localPlayerController and localPlayerController ~= self then
        return false
    end

    local soundPath = UGCGameSystem.GetUGCResourcesFullPath(BACKGROUND_MUSIC_PATH)
    local soundEvent = soundPath and UGCObjectUtility.LoadObject(soundPath) or nil
    if not soundEvent then
        ugcprint("【UGCPlayerController+StartLocalBackgroundMusic】背景音乐资源加载失败, Path=" .. tostring(soundPath))
        return false
    end

    local playOk, soundIdOrError = pcall(function()
        return UGCSoundManagerSystem.PlaySoundAttachActor(soundEvent, self, true)
    end)
    if not playOk then
        ugcprint("【UGCPlayerController+StartLocalBackgroundMusic】背景音乐播放失败, Error=" .. tostring(soundIdOrError))
        return false
    end

    self._BackgroundMusicStarted = true
    self._BackgroundMusicSoundId = soundIdOrError
    return true
end

--- GM调试：切换当前客户端背景音乐开关。
--- @param enabled boolean true=允许播放，false=停止并禁止播放
function UGCPlayerController:SetGMBackgroundMusicEnabled(enabled)
    if self:HasAuthority() then
        return false
    end
    _G.GM_BackgroundMusicEnabled = enabled == true
    if _G.GM_BackgroundMusicEnabled then
        self:ScheduleLocalBackgroundMusic(1.0)
        return true
    end
    self:StopLocalBackgroundMusic()
    return false
end

--- 延迟启动本地背景音乐，给领养完成后的客户端资源和界面留出初始化时间。
function UGCPlayerController:ScheduleLocalBackgroundMusic(delaySeconds)
    if self:HasAuthority() or _G.GM_BackgroundMusicEnabled == false then
        return false
    end

    if self._BackgroundMusicStarted then
        return true
    end
    if self._BackgroundMusicStartTimer then
        pcall(function()
            UGCGameSystem.ClearTimer(self, self._BackgroundMusicStartTimer)
        end)
        self._BackgroundMusicStartTimer = nil
    end

    local delayedStartDelegate = ObjectExtend.CreateDelegate(self, function()
        self._BackgroundMusicStartTimer = nil
        self:StartLocalBackgroundMusic()
    end)
    self._BackgroundMusicStartTimer = KismetSystemLibrary.K2_SetTimerDelegateForLua(
        delayedStartDelegate,
        self,
        tonumber(delaySeconds) or 1.0,
        false
    )
    return true
end

--- 停止当前玩家控制器上挂载的本地背景音乐。
function UGCPlayerController:StopLocalBackgroundMusic()
    if self._BackgroundMusicStartTimer then
        pcall(function()
            UGCGameSystem.ClearTimer(self, self._BackgroundMusicStartTimer)
        end)
        self._BackgroundMusicStartTimer = nil
    end
    if not self._BackgroundMusicStarted then
        return
    end

    pcall(function()
        UGCSoundManagerSystem.StopSoundByActor(self)
    end)
    self._BackgroundMusicStarted = nil
    self._BackgroundMusicSoundId = nil
end

--- 获取护理区域逻辑使用的玩家 Pawn。
--- @param self UGCPlayerController 当前玩家控制器实例。
--- @return AActor|nil playerPawn 玩家角色 Pawn，获取失败时返回 nil。
local function GetCareZonePlayerPawn(self)
    local playerPawn = UGCPlayerControllerSystem.GetPlayerCharacter(self)
    if not playerPawn then
        playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
    end
    return playerPawn
end

--- 确保护理区域相关状态表已初始化。
--- @param self UGCPlayerController 当前玩家控制器实例。
--- @return nil 无返回值。
local function EnsureCareZoneState(self)
    self.ActiveCareZoneCounts = self.ActiveCareZoneCounts or {}
    self.AdvancedCareEquipped = self.AdvancedCareEquipped or {}
    self.CareZoneEnterSerials = self.CareZoneEnterSerials or {}
    self.CareZoneEnterSequence = self.CareZoneEnterSequence or 0
    for _, careType in ipairs(CareZoneSkillHelper.CARE_TYPE_ORDER) do
        if self.ActiveCareZoneCounts[careType] == nil then
            self.ActiveCareZoneCounts[careType] = 0
        end
        if self.AdvancedCareEquipped[careType] == nil then
            self.AdvancedCareEquipped[careType] = false
        end
        if self.CareZoneEnterSerials[careType] == nil then
            self.CareZoneEnterSerials[careType] = 0
        end
    end
end

--- 设置基础打工经验值。
--- @param exp number 基础打工经验值。
--- @return nil 无返回值。
function UGCPlayerController:SetBaseWorkExp(exp)
    self.BaseWorkExp = exp
    --[[ output log disabled ]]
end

--- 设置基础打工金币值。
--- @param gold number 基础打工金币值。
--- @return nil 无返回值。
function UGCPlayerController:SetBaseWorkGold(gold)
    self.BaseWorkGold = gold
    --[[ output log disabled ]]
end

--- 设置当前区域 Actor，并按需在所有宠物打工等级均不足时显示提示。
--- @param workArea AActor 当前区域对象。
--- @param shouldCheckWorkLevel boolean|nil 是否检查普通打工区域等级，默认检查。
--- @return nil 无返回值。
function UGCPlayerController:SetWorkArea(workArea, shouldCheckWorkLevel)
    local funcName = "SetWorkArea" -- 当前函数名，用于统一日志前缀
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器是否具有服务端权限
    local needCheckWorkLevel = shouldCheckWorkLevel ~= false -- 是否需要执行普通打工区域宠物等级检查
    local requiredWorkingLevel = 1 -- 当前打工区域要求的打工等级
    local requiredLevelSource = "default" -- 当前打工区域等级的读取来源
    local highestPetWorkingLevel = 0 -- 玩家全部宠物中的最高打工等级
    local petCount = 0 -- 本次参与等级检查的有效宠物数量
    local petListCount = 0 -- 本次用于等级检查的候选宠物数量
    local areaLevelReadOk = false -- 打工区域属性读取是否成功
    local areaLevelReadError = nil -- 打工区域属性读取失败时的错误信息
    ugcprint("【UGCPlayerController+" .. funcName .. "】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", workArea=" .. tostring(workArea) .. ", needCheckWorkLevel=" .. tostring(needCheckWorkLevel))
    if workArea then
        local areaLevelField = tonumber(workArea.Level) -- 实际开始打工校验使用的区域等级字段
        local areaLevelValue = nil -- 当前打工区域通过属性系统读取到的等级
        if areaLevelField and areaLevelField > 0 then
            requiredWorkingLevel = areaLevelField
            requiredLevelSource = "field_Level"
        else
            areaLevelReadOk, areaLevelValue = pcall(function()
                return UGCAttributeSystem.GetGameAttributeValue(workArea, "WorkingLevel")
            end)
            if areaLevelReadOk and tonumber(areaLevelValue) and tonumber(areaLevelValue) > 0 then
                requiredWorkingLevel = tonumber(areaLevelValue) or 1
                requiredLevelSource = "attribute_WorkingLevel"
            else
                requiredWorkingLevel = tonumber(workArea.WorkingLevel) or 1
                requiredLevelSource = "field_WorkingLevel_fallback"
                areaLevelReadError = areaLevelValue
            end
        end
    end
    ugcprint("【UGCPlayerController+" .. funcName .. "】关键数据: requiredWorkingLevel=" .. tostring(requiredWorkingLevel) .. ", requiredLevelSource=" .. tostring(requiredLevelSource) .. ", areaLevelReadOk=" .. tostring(areaLevelReadOk) .. ", areaLevelReadError=" .. tostring(areaLevelReadError))
    self.WorkArea = workArea
    local cfg = needCheckWorkLevel and require("Script.Common.Utils.WorkAreaSystem").GetNewArea(workArea)
    if hasAuthority then
        ugcprint("【UGCPlayerController+" .. funcName .. "】分支: 服务端仅记录打工区域，不调用客户端UI")
    elseif cfg then
        -- 客户端不一定已同步宠物转生档，只展示要求，派遣时由服务端检查所选宠物。
        CF_FWDRPC("ClientShowTiShi", self, string.format("%s  需要%d转、%d级", cfg.DisplayName, cfg.RebornReq, cfg.LevelReq))
    elseif not needCheckWorkLevel then
        ugcprint("【UGCPlayerController+" .. funcName .. "】分支: 当前为清洁、喂食或娱乐区域，跳过普通打工等级提示")
    else
        local petList = {} -- 从宠物追踪列表和仓库数据合并得到的候选宠物列表
        local petListReadOk, petListOrError = pcall(function()
            return PetSkillTargetHelper.GetPetActorList(self)
        end)
        if petListReadOk and type(petListOrError) == "table" then
            petList = petListOrError
        else
            ugcprint("【UGCPlayerController+" .. funcName .. "】错误: 宠物候选列表读取失败, Error=" .. tostring(petListOrError))
        end
        petListCount = #petList
        ugcprint("【UGCPlayerController+" .. funcName .. "】关键数据: petListCount=" .. tostring(petListCount) .. ", source=PetSkillTargetHelper.GetPetActorList")
        local checkOk, checkError = pcall(function() -- 宠物打工等级检查的保护结果及错误信息
            for petIndex, petActor in ipairs(petList) do
                if petActor then
                    local authPetLevel = ExpLevelUp.GetAuthoritativeValues(self, nil, petActor) -- 权威等级优先，避免投影量化影响打工区等级判断
                    local petLevel = tonumber(authPetLevel) or tonumber(UGCAttributeSystem.GetGameAttributeValue(petActor, "Level")) or 0 -- 当前宠物等级
                    local petWorkingLevel = 0 -- 根据宠物等级计算得到的打工等级
                    if petLevel > 0 then
                        petWorkingLevel = math.floor(petLevel / 10) + 1
                        petCount = petCount + 1
                        highestPetWorkingLevel = math.max(highestPetWorkingLevel, petWorkingLevel)
                        ugcprint("【UGCPlayerController+" .. funcName .. "】关键数据: petIndex=" .. tostring(petIndex) .. ", petActor=" .. tostring(petActor) .. ", petLevel=" .. tostring(petLevel) .. ", petWorkingLevel=" .. tostring(petWorkingLevel))
                    else
                        ugcprint("【UGCPlayerController+" .. funcName .. "】错误: 宠物等级无效，跳过该宠物, petIndex=" .. tostring(petIndex) .. ", petActor=" .. tostring(petActor) .. ", petLevel=" .. tostring(petLevel))
                    end
                else
                    ugcprint("【UGCPlayerController+" .. funcName .. "】分支: petIndex=" .. tostring(petIndex) .. " 对应宠物为空，继续检查其他宠物")
                end
            end
        end)
        ugcprint("【UGCPlayerController+" .. funcName .. "】关键数据: requiredWorkingLevel=" .. tostring(requiredWorkingLevel) .. ", highestPetWorkingLevel=" .. tostring(highestPetWorkingLevel) .. ", petCount=" .. tostring(petCount) .. ", petListCount=" .. tostring(petListCount) .. ", checkOk=" .. tostring(checkOk))
        if not checkOk then
            ugcprint("【UGCPlayerController+" .. funcName .. "】错误: 宠物打工等级检查失败, Error=" .. tostring(checkError))
        elseif petCount <= 0 then
            ugcprint("【UGCPlayerController+" .. funcName .. "】分支: 当前没有读取到有效宠物等级，可能仍在同步，跳过最高等级不足提示")
        elseif highestPetWorkingLevel < requiredWorkingLevel then
            ugcprint("【UGCPlayerController+" .. funcName .. "】分支: 最高宠物打工等级未达到区域要求，显示TiShiUI")
            CF_FWDRPC("ClientShowTiShi", self, "最高等级的宠物未达到打工要求")
        else
            ugcprint("【UGCPlayerController+" .. funcName .. "】分支: 至少一只宠物达到区域打工要求，无需提示")
        end
    end
    ugcprint("【UGCPlayerController+" .. funcName .. "】出口: WorkArea=" .. tostring(self.WorkArea) .. ", highestPetWorkingLevel=" .. tostring(highestPetWorkingLevel) .. ", requiredWorkingLevel=" .. tostring(requiredWorkingLevel))
    return nil
end

--- 刷新当前玩家已拥有宠物的跟随行为状态。
--- @return number petCount 已处理的宠物数量。
function UGCPlayerController:RefreshOwnedPetsFollow()
    local petList = PetSkillTargetHelper.GetPetActorList(self)
    for petIndex, petActor in ipairs(petList) do
        if petActor and petActor.ApplyBehaviorFollowState then
            TryCall(function()
                petActor:ApplyBehaviorFollowState(petIndex, true)
            end, false)
        end
    end
    return #petList
end

--- 记录当前正在打工的宠物、打工区域和打工次数。
--- @param workArea AActor 当前打工区域对象。
--- @param workCount number|string 当前打工次数。
--- @param petActor AActor 当前打工宠物 Actor。
--- @return nil 无返回值。
function UGCPlayerController:SetCurrentWorkingPet(workArea, workCount, petActor)
    self.CurrentWorkingPetActor = petActor
    self.CurrentWorkingWorkArea = workArea
    self.CurrentWorkingWorkCount = tonumber(workCount) or 0
    --[[ output log disabled ]]

end

--- 清理当前正在打工的宠物记录。
--- @param petActor AActor|nil 需要清理的宠物 Actor，为 nil 时强制清理当前记录。
--- @return boolean cleared 是否成功清理当前打工宠物记录。
function UGCPlayerController:ClearCurrentWorkingPet(petActor)
    if petActor and self.CurrentWorkingPetActor ~= petActor then
        return false
    end
    --[[ output log disabled ]]

    self.CurrentWorkingPetActor = nil
    self.CurrentWorkingWorkArea = nil
    self.CurrentWorkingWorkCount = 0
    return true
end

--- 获取当前正在打工的宠物信息。
--- @return AActor|nil CurrentWorkingPetActor 当前打工宠物 Actor。
--- @return AActor|nil CurrentWorkingWorkArea 当前打工区域 Actor。
--- @return number CurrentWorkingWorkCount 当前打工次数。
function UGCPlayerController:GetCurrentWorkingPet()
    return self.CurrentWorkingPetActor, self.CurrentWorkingWorkArea, self.CurrentWorkingWorkCount
end

--- 清理当前护理区域技能实例和相关缓存。
--- @return nil 无返回值。
function UGCPlayerController:ClearCurrentCareSkill()
    local currentPawn = self.CurrentCareSkillPawn or GetCareZonePlayerPawn(self)
    CareZoneSkillHelper.ClearSkillInstance(currentPawn, self.CurrentCareSkillInstance)
    self.CurrentCareSkillType = nil
    self.CurrentCareSkillInstance = nil
    self.CurrentCareSkillPawn = nil
end

--- 根据当前护理区域和高级护理装备状态刷新玩家护理技能。
--- @return any skillInstance 当前生效的护理技能实例，刷新失败时返回 nil。
function UGCPlayerController:RefreshCareZoneSkill()
    if not self:HasAuthority() then
        return nil
    end
    EnsureCareZoneState(self)
    local playerPawn = GetCareZonePlayerPawn(self)
    if not playerPawn then
        --[[ output log disabled ]]
        self:ClearCurrentCareSkill()
        return nil
    end
    local activeCareZone = CareZoneSkillHelper.ResolveCurrentActiveCareZone(self)
    if not activeCareZone then
        self:ClearCurrentCareSkill()
        return nil
    end
    local isAdvanced = self.AdvancedCareEquipped[activeCareZone] == true
    local skillPath = CareZoneSkillHelper.GetCareSkillPath(activeCareZone, isAdvanced)
    if not skillPath then
        --[[ output log disabled ]]
        self:ClearCurrentCareSkill()
        return nil
    end
    local targetSkillType = string.format("%s:%s", tostring(activeCareZone), isAdvanced and "Advanced" or "Basic")
    if self.CurrentCareSkillInstance and self.CurrentCareSkillPawn == playerPawn and self.CurrentCareSkillType == targetSkillType then
        return self.CurrentCareSkillInstance
    end
    self:ClearCurrentCareSkill()
    local skillInstance = UGCPersistEffectSystem.AddSkillByClass(playerPawn, skillPath)
    if not skillInstance then
        ugcprint(string.format("[CareZone] failed to grant skill careType=%s advanced=%s path=%s", tostring(activeCareZone), tostring(isAdvanced), tostring(skillPath)))
        return nil
    end
    self.CurrentCareSkillType = targetSkillType
    self.CurrentCareSkillInstance = skillInstance
    self.CurrentCareSkillPawn = playerPawn
    --[[ output log disabled ]]
    return skillInstance
end

--- 处理玩家进入指定护理区域，并刷新护理技能。
--- @param careType string 护理区域类型。
--- @return nil 无返回值。
function UGCPlayerController:EnterCareZone(careType)
    if not self:HasAuthority() or not CareZoneSkillHelper.GetCareConfig(careType) then
        return
    end
    EnsureCareZoneState(self)
    self.CareZoneEnterSequence = (tonumber(self.CareZoneEnterSequence) or 0) + 1
    self.ActiveCareZoneCounts[careType] = (self.ActiveCareZoneCounts[careType] or 0) + 1
    self.CareZoneEnterSerials[careType] = self.CareZoneEnterSequence
    self.LastEnteredCareZone = careType
    self:RefreshCareZoneSkill()
end

--- 处理玩家离开指定护理区域，并刷新护理技能。
--- @param careType string 护理区域类型。
--- @return nil 无返回值。
function UGCPlayerController:LeaveCareZone(careType)
    if not self:HasAuthority() or not CareZoneSkillHelper.GetCareConfig(careType) then
        return
    end
    EnsureCareZoneState(self)
    local currentCount = self.ActiveCareZoneCounts[careType] or 0
    if currentCount > 0 then
        self.ActiveCareZoneCounts[careType] = currentCount - 1
    else
        self.ActiveCareZoneCounts[careType] = 0
    end
    if self.LastEnteredCareZone == careType and self.ActiveCareZoneCounts[careType] <= 0 then
        self.LastEnteredCareZone = nil
    end
    self.LastEnteredCareZone = CareZoneSkillHelper.ResolveCurrentActiveCareZone(self)
    self:RefreshCareZoneSkill()
end

--- 设置指定护理类型的高级护理装备状态，并刷新护理技能。
--- @param careType string 护理区域类型。
--- @param isEquipped boolean 是否已装备对应高级护理道具。
--- @return nil 无返回值。
function UGCPlayerController:SetAdvancedCareEquipped(careType, isEquipped)
    if not self:HasAuthority() or not CareZoneSkillHelper.GetCareConfig(careType) then
        return
    end
    EnsureCareZoneState(self)
    self.AdvancedCareEquipped[careType] = (isEquipped == true)
    self:RefreshCareZoneSkill()
end

--- 从玩家当前装备重新同步高级护理装备状态。
--- @return nil 无返回值。
function UGCPlayerController:ResyncAdvancedCareEquipmentState()
    if not self:HasAuthority() then
        return
    end
    EnsureCareZoneState(self)
    for _, careType in ipairs(CareZoneSkillHelper.CARE_TYPE_ORDER) do
        self.AdvancedCareEquipped[careType] = false
    end
    local playerPawn = GetCareZonePlayerPawn(self)
    if not playerPawn then
        --[[ output log disabled ]]
        return
    end
    local equippedCareType, equippedItemId = CareZoneSkillHelper.TryGetEquippedAdvancedCareType(playerPawn)
    if equippedCareType then
        self.AdvancedCareEquipped[equippedCareType] = true
    elseif equippedItemId == nil then
        --[[ output log disabled ]]
    end
    self:RefreshCareZoneSkill()
end



--- 向仓库数据列表追加一条宠物展示数据。
--- @param PetActor AActor 宠物 Actor 引用。
--- @param Name string 宠物显示名称。
--- @param TexturePath string 宠物图标贴图路径。
--- @param UI3D any 宠物 3D UI 展示数据。
--- @return nil 无返回值。
function UGCPlayerController:AddWarehouseData(PetActor, Name, TexturePath, UI3D)
    ugcprint("添加仓库数据开始: " .. tostring(Name) .. " " .. tostring(TexturePath) .. " UI3D=" .. tostring(UI3D))
    self.WarehouseData:Add({ PetActor = PetActor, Name = Name, TexturePath = TexturePath, UI3D = UI3D })
end

----------------------------------------------------------------------
-- RPC 分发器：通过 CF_KHDRPC / CF_FWDRPC 派发
----------------------------------------------------------------------
--- 声明当前控制器允许客户端调用的 RPC 分发器名称（客户端→服务端）。
--- @return string KHDRPC_Call 服务端 RPC 分发器名称。
function UGCPlayerController:GetAvailableServerRPCs()
    return "KHDRPC_Call"
end

--- 声明当前控制器允许服务端调用的 RPC 分发器名称（服务端→客户端）。
--- @return string FWDRPC_Call 客户端 RPC 分发器名称。
function UGCPlayerController:GetAvailableClientRPCs()
    return "FWDRPC_Call"
end
--- 服务端 RPC 分发器：按函数名派发到 CF_KHDRPC。
--- 退出封口后服务端拒绝新的游戏操作，客户端通知分发不受影响。
--- @param funcName string 需要派发执行的 CF_KHDRPC 函数名。
--- @param ... any 透传给目标 RPC 函数的参数。
--- @return nil 无返回值。
function UGCPlayerController:KHDRPC_Call(funcName, ...)
    if self:HasAuthority() then
        local ControllerExitGame = require("Script.gamemode.ControllerExitGame") -- 统一业务门禁
        local businessBlocked, businessBlockReason = ControllerExitGame.IsPlayerBusinessBlocked(self)
        if businessBlocked then
            ugcprint("【UGCPlayerController+KHDRPC_Call】分支: 玩家业务门禁阻断，拒绝新的游戏RPC, Func=" .. tostring(funcName) .. ", Reason=" .. tostring(businessBlockReason))
            return
        end
    end
    CF_KHDRPC(funcName, self, ...)
end

--- 客户端 RPC 分发器：按函数名派发到 CF_FWDRPC。
--- @param funcName string 需要派发执行的 CF_FWDRPC 函数名。
--- @param ... any 透传给目标 RPC 函数的参数。
--- @return nil 无返回值。
function UGCPlayerController:FWDRPC_Call(funcName, ...)
    CF_FWDRPC(funcName, self, ...)
end



--- 控制器 BeginPlay 生命周期入口，初始化护理状态、称号广播、DS 关闭监听、武器监听、排行榜同步和登录加载逻辑。
--- @return nil 无返回值。
function UGCPlayerController:ReceiveBeginPlay()
    --[[ output log disabled ]]
    self.SuperClass.ReceiveBeginPlay(self)
    ExpLevelUp.BeginSession(self) -- 真实登录开始新的 Lua session token，旧 session 迟到回调/释放不得影响本代宠物
    self._PlayerArchiveLoaded = false -- 新一轮控制器登录前清理宠物读档完成标记
    self._ArchiveExitStarted = false -- 新一轮控制器：服务端退出流程未开始，运行期进度快照仍可参与
    self._ExitArchiveAttempt = nil -- 新一轮控制器清理上一代退出尝试缓存，不沿用旧目标/旧结果
    self._LoadedArchiveExitTime = nil -- 新一轮控制器登录前清理上轮精确退出时间戳缓存
    self._OfflineIncomeLoginSettled = false -- 新一轮控制器登录前清理离线结算幂等标记
    self._OfflineIncomeLoginRetryCount = nil -- 新一轮控制器登录前清理离线结算重试次数
    self._OfflineIncomeLoginRetryScheduled = false -- 新一轮控制器登录前清理离线结算重试定时器标记
    --[[ output log disabled ]]
    EnsureCareZoneState(self)
    local hasAuthority = self:HasAuthority() -- 当前玩家控制器是否具有服务端权限
    --[[ output log disabled ]]

    if hasAuthority then
        --[[ output log disabled ]]
        local playerUID = UGCGameSystem.GetUIDByPlayerController(self) -- 当前新控制器对应的玩家 UID
        -- 签到奖励1036→宠物：读档前先绑定到账监听，到账先入内存队列，读档完整成功后才发放。
        local item1036Ok, item1036Error = pcall(function()
            require("Script.gamemode.VirtualItem1036ToPet"):Bind(self)
        end)
        if not item1036Ok then
            ugcprint("【UGCPlayerController+ReceiveBeginPlay】错误: 绑定虚拟物品1036宠物转换失败, Error=" .. tostring(item1036Error))
        end
        local resetOk = ControllerExitGame.ResetPlayerArchiveSaveState(playerUID, "ControllerReceiveBeginPlay") -- 本轮 UID 存档状态重置结果
        local registerOk = ControllerExitGame.RegisterConnectedController(self) -- 当前服务端控制器注册结果
        local connectedControllers = ControllerExitGame.GetConnectedControllersSnapshot() -- 当前有效在线控制器快照
        --[[ output log disabled ]]

        for _, otherPC in ipairs(connectedControllers) do
            if otherPC ~= self and otherPC.SelectedChenHao and otherPC.SelectedChenHao ~= "" then
                local otherPlayerKey = otherPC.PlayerKey
                -- ugcprint("【UGCPlayerController+ReceiveBeginPlay】重广播称号: PlayerKey=" .. tostring(otherPlayerKey) .. ", TitleName=" .. tostring(otherPC.SelectedChenHao))
                UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientBroadcastSelectedChenHao", otherPlayerKey, otherPC.SelectedChenHao)
                --[[ output log disabled ]]
            else
                --[[ output log disabled ]]
            end
            if otherPC ~= self and otherPC._ChaosSupremeAuraActive == true then
                local otherPlayerKey = otherPC.PlayerKey
                UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientBroadcastChaosSupremeAura", otherPlayerKey, true)
            end
        end

        -- 武器事件监听（第二版本）
        UGCGenericMessageSystem.ListenGlobalMessage(
            UGCGameSystem.GameState,
            UGCGenericMessageSystem.Messages.UGC.Weapon.PostEquipWeapon,
            self,
            function(bIsEquip, Player, Weapon)
                local MyPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
                if MyPawn and Player == MyPawn then
                    --[[ output log disabled ]]
                    if bIsEquip and Weapon then
                        self:ApplyWeaponConfig(self._combatPower)
                    end
                    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientSetFireBtnVisible", bIsEquip)
                end
            end
        )
    else
        --[[ output log disabled ]]
        -- 孵化展示队列按控制器隔离：新控制器开始时清理上一实例可能残留的队列与定时器。
        local hatchQueueOk, PetHatchQueue = pcall(require, "Script.Common.Utils.PetHatchQueue")
        if hatchQueueOk and type(PetHatchQueue) == "table" then
            PetHatchQueue.Reset(self)
        end
        local dexSvcOk, PetDexService = pcall(require, "Script.Common.Service.PetDexService")
        if dexSvcOk and type(PetDexService) == "table" then
            PetDexService.ResetClientCache()
        end
        -- 客户端称号与混沌至尊光环Widget刷新定时器
        local refreshDelegate = ObjectExtend.CreateDelegate(self, function()
            CF_FWDRPC.RefreshTitleWidgets(self)
            CF_FWDRPC.RefreshChaosSupremeAuras(self)
        end)
        KismetSystemLibrary.K2_SetTimerDelegateForLua(refreshDelegate, self, 10.0, true)
        -- 商城购买虚拟物品自动转背包时抑制底层 UseUGCCommodity 误弹的「使用道具成功」提示框
        ShopUseTipSuppressor.Bind(self)
        --[[ output log disabled ]]
    end

    -- Gold 属性变化监听（排行榜同步）
    local PlayerCharacter = UGCPlayerControllerSystem.GetPlayerCharacter(self)
    self._prevGold = AttributeHelper.getValue(PlayerCharacter, "Gold")
    self.OnGoldChangedDelegate = AttributeHelper.onChange(PlayerCharacter, "Gold", function()
        local CurrentGold = AttributeHelper.getValue(PlayerCharacter, "Gold")
        local PrevGold = self._prevGold
        if PrevGold == nil then
            PrevGold = CurrentGold
        end
        self._prevGold = CurrentGold
        local DeltaGold = CurrentGold - PrevGold
        if self:HasAuthority() or DeltaGold <= 0 then
            return
        end
        UnrealNetwork.CallUnrealRPC(self, self, "KHDRPC_Call", "OnGoldChanged", DeltaGold)
    end)

    local OBTimerDelegate = ObjectExtend.CreateDelegate(self, function()
        -- 开局统一回到项目默认主界面布局（仅客户端）：按真实实例核验，
        -- 避免被初始模板 MainWidget 覆盖或与活跃全屏 UI 互相冲突。
        if not self:HasAuthority() then
            local hudGuardOk, FullScreenHudGuard = pcall(require, "Script.Common.UI.FullScreenHudGuard")
            if not (hudGuardOk and FullScreenHudGuard and FullScreenHudGuard.IsActive and FullScreenHudGuard.IsActive()) then
                local layoutApplied, layoutError = WidgetLayoutHelper.EnsureDefaultLayout("UGCPlayerController:OBTimer")
                if not layoutApplied then
                    ugcprint("【UGCPlayerController+OBTimer】错误: 默认主界面布局应用失败, error=" .. tostring(layoutError))
                end
            else
                ugcprint("【UGCPlayerController+OBTimer】分支: 当前存在活跃全屏UI，补齐隐藏布局并跳过默认主界面布局重置")
                if FullScreenHudGuard.ReapplyIfActive then
                    pcall(FullScreenHudGuard.ReapplyIfActive, "UGCPlayerController:OBTimer")
                end
            end
        end
        -- 登录后主界面已就绪：恢复此前因 HUD 未就绪而延后的孵化展示（无排队项时安全返回）。
        local hatchQueueOk, PetHatchQueue = pcall(require, "Script.Common.Utils.PetHatchQueue")
        if hatchQueueOk and type(PetHatchQueue) == "table" and not self:HasAuthority() then
            PetHatchQueue.Resume(self, "ControllerOBTimer")
        end

        if self:HasAuthority() then
            local PlayerPawn = self:GetPlayerCharacterSafety()
            self:ResyncAdvancedCareEquipmentState()
            _G.GM_PlayerInvincible = true
            --[[ output log disabled ]]

            -- 初始计算玩家战力并配发武器（第二版本）
            -- 注意：宠物存档未就绪时上面这次调用会被门禁拦下（不会用半初始化数据覆盖月榜），
            -- 武器改由读档完成后的 RefreshTotalCharmValue 链路配发。
            self:RefreshPlayerCombatPower()
            -- 宠物存档异步恢复兜底：只有可信读档成功、当前所有者/代次未变且无 pending/封口时才允许补算；
            -- 已知旧档坏读或未知空引导不得在15秒后强行放开就绪门禁。
            if not self:IsPetArchiveReady() then
                local petArchiveFallback = ObjectExtend.CreateDelegate(self, function()
                    if self:IsPetArchiveReady() then
                        return
                    end
                    local fallbackUID = UGCGameSystem.GetUIDByPlayerController(self) -- 就绪兜底使用的玩家 UID
                    local currentToken = ExpLevelUp.GetSessionToken(self) -- 当前控制器 session token
                    local trusted = self._PlayerArchiveTrusted == true
                        and self._PlayerArchiveLoaded == true
                        and fallbackUID ~= nil
                        and tostring(self._PlayerArchiveTrustedUID or "") == tostring(fallbackUID)
                        and (self._PlayerArchiveTrustedToken == nil or currentToken == self._PlayerArchiveTrustedToken)
                        and self._ArchiveExitStarted ~= true
                    if not trusted then
                        ugcprint("【UGCPlayerController+OBTimer】警告: 存档未取得可信读取，保持保护中，不强制放开就绪门禁, UID=" .. tostring(fallbackUID))
                        pcall(function()
                            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "存档保护中，请稍后重新进入")
                        end)
                        return
                    end
                    if ControllerExitGame.HasUnresolvedPendingExitArchive(fallbackUID) or ControllerExitGame.GetFinalTarget(fallbackUID) ~= nil then
                        ugcprint("【UGCPlayerController+OBTimer】分支: 退出冻结批次未确认交接或已有最终目标，跳过就绪超时补算")
                        return
                    end
                    ugcprint("【UGCPlayerController+OBTimer】分支: 宠物存档可信且无未解批次，就绪超时按当前数据补算战力与魅力")
                    self._PetArchiveReady = true
                    self:RefreshTotalCharmValue()
                end)
                KismetSystemLibrary.K2_SetTimerDelegateForLua(petArchiveFallback, self, 15.0, false)
            end

            UGCGameSystem.SendModeCustomEvent("PlayerLogin", PlayerPawn)
            self:CheckPlayerRankingFirstPlace()
            local rankingRefreshDelegate = ObjectExtend.CreateDelegate(self, function() -- 排行榜数据异步加载后的服务端称号复核回调。
                self:CheckPlayerRankingFirstPlace()
            end)
            KismetSystemLibrary.K2_SetTimerDelegateForLua(rankingRefreshDelegate, self, 3.0, false)
            --[[ output log disabled ]]

            -- 同步宠物蛋限购状态到客户端（来自第一版本）
            local purchaseFlags = self.CoinShop and self.CoinShop.DJJYK or 0
            if purchaseFlags > 0 then
                UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientSyncPetEggPurchaseFlags", purchaseFlags)
                --[[ output log disabled ]]
            end
            local oasisPetPurchaseFlags = tonumber(self._oasisPetPurchaseFlags) or 0 -- 三只绿洲币宠物的永久购买标记位
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientSyncOasisPetPurchaseFlags", oasisPetPurchaseFlags)
            --[[ output log disabled ]]

            -- 检查FirstAdoptPet标记，若为true则通知客户端弹出首次领养UI
            if self.FirstAdoptPet then
                --[[ output log disabled ]]
                UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientOpenFirstAdoptPet")
            else
                --[[ output log disabled ]]
            end
        end
    end)
    KismetSystemLibrary.K2_SetTimerDelegateForLua(OBTimerDelegate, self, 2, false)

    UnrealNetwork.CallUnrealRPC(self, self, "KHDRPC_Call", "Server_SendLoad")
    --[[ output log disabled ]]
    --[[ output log disabled ]]
end

--- 控制器 EndPlay 生命周期入口，服务端直接执行统一最终存档，再清理监听与运行时资源。
--- @return nil 无返回值。
function UGCPlayerController:ReceiveEndPlay()
    --[[ output log disabled ]]
    local hasAuthority = self:HasAuthority() -- 当前控制器是否具有服务端权限
    if not hasAuthority then
        self:StopLocalBackgroundMusic()
        ShopUseTipSuppressor.Unbind(self)
        -- 购买回执弹窗：客户端退出立即置关闭标记并移除独立实例，禁止退出后再弹。
        self._ShopReceiptClientClosed = true
        local shopReceiptPopup = self._ShopReceiptPopup
        if shopReceiptPopup and UE.IsValid(shopReceiptPopup) then
            local removeOk, removeError = pcall(function()
                shopReceiptPopup:RemoveFromParent()
            end)
            if not removeOk then
                ugcprint("【UGCPlayerController+ReceiveEndPlay】错误: 移除购买回执弹窗失败, Error=" .. tostring(removeError))
            end
        end
        self._ShopReceiptPopup = nil
        self._ShopReceiptItems = nil
        self._ShopReceiptLastSequence = nil
        -- 孵化展示队列：控制器结束时清理定时器与队列，避免跨控制器复用残留。
        local hatchQueueOk, PetHatchQueue = pcall(require, "Script.Common.Utils.PetHatchQueue")
        if hatchQueueOk and type(PetHatchQueue) == "table" then
            PetHatchQueue.Reset(self)
        end
        local dexSvcOk, PetDexService = pcall(require, "Script.Common.Service.PetDexService")
        if dexSvcOk and type(PetDexService) == "table" then
            PetDexService.ResetClientCache()
        end
        CF_FWDRPC.ClearChaosSupremeAuras()
    end
    local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self) -- 控制器结束时仍可获取到的玩家 Pawn
    --[[ output log disabled ]]
    if hasAuthority then
        --[[ output log disabled ]]
        self._ArchiveExitStarted = true -- 服务端退出流程开始：先置位，进度快照不得再参与，最终存档仍照常执行
        -- 签到奖励1036→宠物：退出封口后、最终保存前解绑，迟到到账/加载回调不再处理。
        local item1036UnbindOk, item1036UnbindError = pcall(function()
            require("Script.gamemode.VirtualItem1036ToPet"):Unbind(self)
        end)
        if not item1036UnbindOk then
            ugcprint("【UGCPlayerController+ReceiveEndPlay】错误: 解绑虚拟物品1036宠物转换失败, Error=" .. tostring(item1036UnbindError))
        end
        -- 购买到账回执：服务端生命周期结束解绑官方委托，避免控制器销毁后仍收到回调。
        if self._ShopReceiptDelegateBound and self._ShopReceiptManager then
            local unbindOk, unbindError = pcall(function()
                self._ShopReceiptManager.AddItemResultDelegate:Remove(CF_KHDRPC.OnShopPurchaseVirtualItemResult, self)
            end)
            if not unbindOk then
                ugcprint("【UGCPlayerController+ReceiveEndPlay】错误: 解绑购买到账委托失败, Error=" .. tostring(unbindError))
            end
        end
        self._ShopReceiptDelegateBound = false
        self._ShopReceiptManager = nil
        RideOccupancyManager.RemovePlayerFromAllRides(self, "ControllerReceiveEndPlay")
        local releasedCleanSlots = CleanPetSlotManager.ReleaseByController(self, "ControllerReceiveEndPlay") -- 玩家离场回收其名下清洗位
        if releasedCleanSlots > 0 then
            ugcprint("【UGCPlayerController+ReceiveEndPlay】数据: 清洗位回收数量=" .. tostring(releasedCleanSlots))
        end
        local saveOk, saveMessage = ControllerExitGame.RunExitArchiveFlow(self, playerPawn, "ControllerReceiveEndPlay") -- 与模式退出事件共用的退出存档分流：先保存，再销毁宠物
        --[[ output log disabled ]]
        if saveOk then
            --[[ output log disabled ]]
        else
            ugcprint("【UGCPlayerController+ReceiveEndPlay】分支: 最终保存失败，保留属性缓存等待DS系统兜底, Reason=" .. tostring(saveMessage))
        end
        -- 永恒保姆契约：退出时清理 5 秒巡检定时器，防止跨局或销毁后触发空指针
        local templeOk, PetTempleService = pcall(require, "Script.Common.PetTempleService")
        if templeOk and type(PetTempleService) == "table" and PetTempleService.StopAutoCarePatrol then
            PetTempleService.StopAutoCarePatrol(self)
        end
        self:RemovePetAttributeChangedListeners()
        self:ClearCurrentCareSkill()
        -- 宠物是独立复制 Actor，玩家 Pawn 销毁不会带它们一起消失，必须在服务端显式销毁才能让所有客户端同步移除。
        local petsDestroyedOk, destroyedPetCount = ControllerExitGame.DestroyPlayerPets(self, "ControllerReceiveEndPlay") -- 宠物销毁结果与实际销毁数量
        ugcprint("【UGCPlayerController+ReceiveEndPlay】数据: 宠物销毁OK=" .. tostring(petsDestroyedOk) .. ", 数量=" .. tostring(destroyedPetCount))
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end

    if hasAuthority then
        --[[ output log disabled ]]
        local unregisterOk = ControllerExitGame.UnregisterConnectedController(self) -- 在线控制器注销结果
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end

    if self.OnGoldChangedDelegate then
        local playerCharacter = UGCPlayerControllerSystem.GetPlayerCharacter(self) -- 当前玩家角色，用于注销金币监听
        AttributeHelper.offChange(playerCharacter, "Gold", self.OnGoldChangedDelegate)
        self.OnGoldChangedDelegate = nil
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
end

local PetPoolProductMap = {
    [9000047] = "QLCWD",
    [9000048] = "BHCWD",
    [9000049] = "HLCWD",
    [9000054] = "WLCWD",
    [9000055] = "XWCWD",
    [9000056] = "KFCWD",
    [9000057] = "SYCWD",
    [9000058] = "XHCWD",
    [9000059] = "HXCWD",
    [9000060] = "HBCWD",
    [9000061] = "MYCWD",
}

local OasisPetPurchaseBitMap = {
    [9000047] = 1,   -- 青龙宠物购买标记
    [9000048] = 2,   -- 白虎宠物购买标记
    [9000049] = 4,   -- 九尾狐宠物购买标记
    -- bit 8 曾为奶泡蛙(9000053/NWCWD)历史保留位，已移除，不可复用
    [9000054] = 16,  -- 啸月狼宠物购买标记
    [9000055] = 32,  -- 玄武宠物购买标记
    [9000056] = 64,  -- 翠小羽宠物购买标记
    [9000057] = 128, -- 潮流鲨宠物购买标记
    [9000058] = 256, -- 香蕉猴宠物购买标记
    [9000059] = 512,  -- 巧手浣熊宠物购买标记
    [9000060] = 1024, -- 波波海豹宠物购买标记
    [9000061] = 2048, -- 卷角云羊宠物购买标记
}

--- 处理宠物商品购买回调，包含改名卡自动使用、宠物池抽取和抽取 UI 通知。
--- @param bSucceeded boolean 购买是否成功。
--- @param PlayerKey int64 购买玩家 PlayerKey。
--- @param CommodityID int64 商品 ID。
--- @param Count number 购买数量。
--- @param UID int64 购买玩家 UID。
--- @param ProductID int64 产品 ID。
--- @return nil 无返回值。
function UGCPlayerController:OnBuyPet(bSucceeded, PlayerKey, CommodityID, Count, UID, ProductID)
    --[[ output log disabled ]]
    if not bSucceeded then
        return
    end
    if not UGCGameSystem.IsServer() then
        return
    end
    local selfPlayerKey = UGCGameSystem.GetPlayerKeyByPlayerController(self)
    if tonumber(selfPlayerKey) ~= tonumber(PlayerKey) then
        return
    end
    -- 仅在官方购买成功时累计，不依赖各商品的发货分支，计数异常也不能中断发货。
    local pid = tonumber(ProductID)
    if bSucceeded==true and self:HasAuthority() and tonumber(selfPlayerKey) and tonumber(selfPlayerKey)>0 then
        local called,recorded,why=pcall(function()
            return require("Script.Common.Utils.TitleSystem").RecordShopPurchase(self,tonumber(UID),pid,Count)
        end)
        if not called or not recorded then
            ugcprint("【OnBuyPet】消费称号累计未确认 商品="..tostring(pid).." 原因="..tostring(called and why or recorded))
        end
    end
    if pid and ((pid>=9000101 and pid<=9000106) or (pid>=9000111 and pid<=9000116) or (pid>=9000121 and pid<=9000132)) then
        local ok,handled=pcall(function() return require("Script.Common.ShopDelivery").Handle(self,pid,Count) end)
        if not ok or not handled then
            ugcprint("【UGCPlayerController+OnBuyPet】商城异常 error="..tostring(handled))
            ControllerExitGame.MarkExternalTransactionUnresolved(self,"StarShopCallback_"..pid)
        end
        return
    end
    local wheelOk, wheelHandled = pcall(function()
        local PetWheelService = require("Script.Common.PetWheelService")
        return PetWheelService.HandleVoucherPurchaseCallback(self, ProductID, Count)
    end)
    if not wheelOk then
        ugcprint("【UGCPlayerController+OnBuyPet】错误: PetWheelService.HandleVoucherPurchaseCallback 异常, ProductID=" .. tostring(ProductID) .. ", Err=" .. tostring(wheelHandled))
    elseif wheelHandled == true then
        return
    end
    local templeOk, templeHandled = pcall(function()
        local PetTempleService = require("Script.Common.PetTempleService")
        return PetTempleService.HandleTemplePurchaseCallback(self, ProductID, CommodityID, Count, UID)
    end)
    if not templeOk then
        ugcprint("【UGCPlayerController+OnBuyPet】错误: PetTempleService.HandleTemplePurchaseCallback 异常, ProductID=" .. tostring(ProductID) .. ", Err=" .. tostring(templeHandled))
    elseif templeHandled == true then
        return
    end
    if self._ArchiveExitStarted == true then
        -- 封口后到达的已付款购买回调不得静默丢弃或直接发完：标记外部交易待核对并阻断 GameOver。
        ControllerExitGame.MarkExternalTransactionUnresolved(self, "OnBuyPetAfterArchiveFreeze")
        ugcprint("【UGCPlayerController+OnBuyPet】警告: 退出封口后收到已付款购买回调，标记待核对，不发放不提示, ProductID=" .. tostring(ProductID))
        return
    end

    -- 改名卡购买处理
    if ProductID == 9000046 then
        --[[ output log disabled ]]
        local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
        if PlayerPawn then
            local currentNameCount = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "NameCount") or 0
            local newNameCount = currentNameCount + Count
            UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "NameCount", newNameCount)
            local UIPet = self._currentPetActor
            if UIPet then
                local PetNameCount = UGCAttributeSystem.GetGameAttributeValue(UIPet, "NameCount") or 0
                local CanChangeName = PetNameCount > 0 or newNameCount > 0
                UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientUpdateCanChangeName", CanChangeName)
            end
            local SelfRef = self
            Timer.InsertTimer(0.1, function()
                local count = UGCBackpackSystemV2.GetItemCountV2(SelfRef, 8310056)
                if count and count > 0 then
                    UGCBackpackSystemV2.RemoveItemV2(SelfRef, 8310056, count)
                end
            end, false, "DeferredNameCardRemove", 0)
        end
        return
    end

    local petPoolTableName = PetPoolProductMap[ProductID]
    if not petPoolTableName then
        ugcprint("【UGCPlayerController+OnBuyPet】警告: ProductID=" .. tostring(ProductID) .. " 未配置宠物池映射")
        return
    end
    local petPoolTablePath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Data/Table/Customized/PetPool/' .. petPoolTableName .. '.' .. petPoolTableName)
    if not petPoolTablePath then
        ugcprint("【UGCPlayerController+OnBuyPet】错误: 宠物池表路径无效")
        return
    end
    local rowCount = UGCGameSystem.GetTableCount(petPoolTablePath) or 0
    if rowCount <= 0 then
        ugcprint("【UGCPlayerController+OnBuyPet】错误: 宠物池为空")
        return
    end
    local availablePets = {}
    for i = 1, rowCount do
        local rowData = UGCGameSystem.GetTableDataByRowName(petPoolTablePath, i)
        if rowData and rowData.Id then
            table.insert(availablePets, rowData)
        end
    end
    math.randomseed(UGCGameSystem.GetServerTimeSec())
    local randomIndex = math.random(1, #availablePets)
    local selectedPet = availablePets[randomIndex]
    local petPath = selectedPet.PetPath or ""
    local iconTexture = selectedPet.Texture or ""
    local petName = selectedPet.Name or ""
    local modelName = selectedPet.ModelName or ""

    local PlayerState = UGCGameSystem.GetPlayerStateByPlayerKey(PlayerKey)
    if not PlayerState then
        ugcprint("【UGCPlayerController+OnBuyPet】错误: 无法获取PlayerState")
        return
    end
    local spawnedPetActor = PlayerState:SpawnPet(petPath, { X = 0, Y = 0, Z = 0 }, { X = 1.0, Y = 1.0, Z = 1.0 }, petName, iconTexture, nil, modelName) -- 本次购买成功生成并注册的宠物Actor
    if not spawnedPetActor then
        ugcprint("【UGCPlayerController+OnBuyPet】错误: 宠物生成或注册失败，不写入售罄标记, ProductID=" .. tostring(ProductID))
        return
    end
    local purchaseBit = OasisPetPurchaseBitMap[ProductID] -- 当前绿洲币宠物对应的购买标记位
    if not purchaseBit then
        ugcprint("【UGCPlayerController+OnBuyPet】错误: 商品缺少售罄标记配置, ProductID=" .. tostring(ProductID))
        return
    end
    local oldPurchaseFlags = tonumber(self._oasisPetPurchaseFlags) or 0 -- 写入前的三宠购买标记位
    local alreadySoldOut = math.floor(oldPurchaseFlags / purchaseBit) % 2 == 1 -- 当前商品是否已经记录为售罄
    local newPurchaseFlags = oldPurchaseFlags -- 写入后的三宠购买标记位
    if alreadySoldOut then
        --[[ output log disabled ]]
    else
        newPurchaseFlags = oldPurchaseFlags + purchaseBit
        self._oasisPetPurchaseFlags = newPurchaseFlags
        --[[ output log disabled ]]
    end
    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientSyncOasisPetPurchaseFlags", newPurchaseFlags)
    --[[ output log disabled ]]
    -- 绿洲币买蛋开蛋：来源标志=false，关闭孵化界面不启动新手引导
    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientOpenChongWuChouQu", modelName, petName, false)
end

--- 按资源路径生成宠物 Actor，并尝试绑定玩家 Pawn 归属关系。
--- @param Path string 宠物蓝图资源相对路径。
--- @param Location FVector 生成位置。
--- @param Rotation FRotator 生成旋转。
--- @param Scale FVector 生成缩放。
--- @return AActor|nil petActor 生成的宠物 Actor，失败时返回 nil。
function UGCPlayerController:SpawnPet(Path, Location, Rotation, Scale)
    local path = UGCGameSystem.GetUGCResourcesFullPath(Path)
    local Class = UGCObjectUtility.LoadClass(path)
    local petActor = UGCActorComponentUtility.SpawnActor(self, Class, Location, Rotation, Scale)
    local ownerPawn = GetCareZonePlayerPawn(self)
    if petActor and ownerPawn then
        TryCall(function() UGCActorComponentUtility.SetOwner(petActor, ownerPawn) end, false)
        TryCall(function() petActor.Owner = ownerPawn end, false)
        TryCall(function() petActor.Player = ownerPawn end, false)
    end
    return petActor
end

--- 检查玩家是否在金币日榜、周榜或月榜中排名第一，并记录排行榜称号状态。
--- @return boolean isFirstPlace 当前排行榜缓存中是否至少有一个第一名。
function UGCPlayerController:CheckPlayerRankingFirstPlace()
    local hasAuthority = self and self:HasAuthority() or false -- 当前检查是否在服务端执行
    local function SyncEligibilityToClient(isEligible) -- 将本次服务端检测结果同步给所属客户端。
        local syncValue = isEligible == true -- 需要同步的严格布尔资格值。
        local syncOk, syncError = pcall(function() -- 客户端 RPC 调用保护结果与错误信息。
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientSyncRankingTitleEligibility", syncValue)
        end)
        if syncOk then
            ugcprint("【UGCPlayerController+CheckPlayerRankingFirstPlace】关键数据: 客户端资格同步已发送, IsEligible=" .. tostring(syncValue))
        else
            ugcprint("【UGCPlayerController+CheckPlayerRankingFirstPlace】错误: 客户端资格同步失败, IsEligible=" .. tostring(syncValue) .. ", Error=" .. tostring(syncError))
        end
    end
    ugcprint("【UGCPlayerController+CheckPlayerRankingFirstPlace】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
    if hasAuthority then
        local globalActor = GetGlobalActor() -- 排行榜模板的服务端全局 Actor
        local uid = UGCGameSystem.GetUIDByPlayerController(self) -- 当前控制器对应的玩家 UID
        if globalActor and uid and uid > 0 then
            local checkRankIDs = { 1, 2, 3 } -- 金币日榜、周榜和月榜的排行榜 ID
            local isFirstPlace = false -- 当前缓存中是否至少有一个榜单排名第一
            for _, rankID in ipairs(checkRankIDs) do
                local queryOk, playerRankData = pcall(globalActor.GetPlayerRankData, globalActor, uid, rankID, 0) -- 单个当期榜单查询结果或错误信息
                if queryOk and playerRankData then
                    pcall(function() require("Script.Common.PetShopRecommendation").Rank(self,globalActor,rankID,playerRankData) end)
                end
                local rank = queryOk and playerRankData and tonumber(playerRankData.Rank) or -1 -- 当前榜单缓存中的玩家名次
                ugcprint("【UGCPlayerController+CheckPlayerRankingFirstPlace】关键数据: UID=" .. tostring(uid) .. ", RankID=" .. tostring(rankID) .. ", QueryOk=" .. tostring(queryOk) .. ", Rank=" .. tostring(rank))
                if not queryOk then
                    ugcprint("【UGCPlayerController+CheckPlayerRankingFirstPlace】错误: 查询排行榜失败, UID=" .. tostring(uid) .. ", RankID=" .. tostring(rankID) .. ", Error=" .. tostring(playerRankData))
                elseif rank == 1 then
                    isFirstPlace = true
                    ugcprint("【UGCPlayerController+CheckPlayerRankingFirstPlace】分支: 当前缓存判定为第一名, UID=" .. tostring(uid) .. ", RankID=" .. tostring(rankID))
                    break
                end
            end
            if self.ChenHaoShuJu then
                self.ChenHaoShuJu.PaiHangBan = isFirstPlace
            else
                ugcprint("【UGCPlayerController+CheckPlayerRankingFirstPlace】错误: ChenHaoShuJu为空，无法写入排行榜称号状态, UID=" .. tostring(uid))
                isFirstPlace = false
            end
            ugcprint("【UGCPlayerController+CheckPlayerRankingFirstPlace】出口: UID=" .. tostring(uid) .. ", IsFirstPlace=" .. tostring(isFirstPlace))
            SyncEligibilityToClient(isFirstPlace)
            return isFirstPlace
        elseif not globalActor then
            ugcprint("【UGCPlayerController+CheckPlayerRankingFirstPlace】错误: 排行榜GlobalActor为空, self=" .. tostring(self))
        else
            ugcprint("【UGCPlayerController+CheckPlayerRankingFirstPlace】错误: UID无效, UID=" .. tostring(uid))
        end
    else
        ugcprint("【UGCPlayerController+CheckPlayerRankingFirstPlace】错误: 客户端禁止执行服务端排行榜资格检查, self=" .. tostring(self))
    end
    if hasAuthority then
        SyncEligibilityToClient(false)
    end
    ugcprint("【UGCPlayerController+CheckPlayerRankingFirstPlace】出口: IsFirstPlace=false")
    return false
end

--- 宠物等级提升的统一魅力成长副作用（幂等）。
--- 权威等级提交时显式调用；Float Level 属性委托只作为兼容兜底，不会重复加魅力。
--- @param petActor userdata 宠物 Actor
--- @param previousLevel number 变化前等级
--- @param currentLevel number 变化后等级
--- @return nil 无返回值
function UGCPlayerController:HandlePetLevelCharmGrowth(petActor, previousLevel, currentLevel)
    if not petActor or not self:HasAuthority() then
        return
    end
    self.PetCharmLevelState = self.PetCharmLevelState or {}
    local petKey = tostring(petActor)
    local recordedLevel = tonumber(self.PetCharmLevelState[petKey])
    local fromLevel = recordedLevel or tonumber(previousLevel) or 1
    local toLevel = tonumber(currentLevel) or fromLevel
    local levelIncrease = math.max(0, toLevel - fromLevel)
    self.PetCharmLevelState[petKey] = math.max(fromLevel, toLevel)
    if levelIncrease <= 0 then
        return
    end
    local PetCharmConfig = require("Script.Common.Utils.PetCharmConfig") -- 统一宠物魅力基础值与等级成长规则模块
    local petPath = petActor.PetPath or ""
    local runtimeMeta = Phase2ArchiveHelper.GetPetRuntimeMeta(self, petActor)
    local resolvedPetKey = (runtimeMeta and runtimeMeta.PetKey) or petActor.PetKey
    local currentCharm = tonumber(UGCAttributeSystem.GetGameAttributeValue(petActor, "CharmValue")) or 0
    local _, charmPerLevel = PetCharmConfig.GetCharmRule(petPath, resolvedPetKey)
    local minCharmAtLevel = PetCharmConfig.GetMinimumCharm(petPath, toLevel, resolvedPetKey)
    local newCharm = math.max(currentCharm + (tonumber(charmPerLevel) or 0) * levelIncrease, minCharmAtLevel)
    UGCAttributeSystem.SetGameAttributeValue(petActor, "CharmValue", newCharm)
    PetProgressionCalc.SyncPetStatusMaxAttributes(self, petActor)
    self:RefreshPlayerCombatPower()
end

--- 服务端：刷新名下全部宠物的打工倍率缓存（切仓/召唤/召回导致 UR 光环变更时调用）。
--- @return nil
function UGCPlayerController:RefreshAllPetWorkRates()
    if not self:HasAuthority() then
        return
    end
    local seen = {}
    if self.PetDataArr then
        for i = 1, #self.PetDataArr do
            local pet = self.PetDataArr[i]
            if pet and not seen[pet] and type(pet.CalculateWorkRates) == "function" then
                seen[pet] = true
                pcall(function()
                    pet:CalculateWorkRates()
                end)
            end
        end
    end
    local watched = self._rateSourceActor
    if watched and not seen[watched] and UGCObjectUtility.IsObjectValid(watched)
        and type(watched.CalculateWorkRates) == "function" then
        pcall(function()
            watched:CalculateWorkRates()
        end)
    end
end

--- 服务端：宠物在场/仓库状态（Behavior）变更时的统一联动入口，使账号光环与单宠被动即时生效与注销。
--- @param petActor userdata|nil 发生状态变化的宠物 Actor
--- @param newBehavior number|nil 新 Behavior（1=跟随, 2=仓库, 3=打工）
--- @return nil
function UGCPlayerController:OnPetBehaviorChanged(petActor, newBehavior)
    if not self:HasAuthority() or self._InOnPetBehaviorChanged then
        return
    end
    self._InOnPetBehaviorChanged = true
    pcall(function()
        if petActor then
            local resolvedBehavior = tonumber(newBehavior)
            if resolvedBehavior == nil then
                resolvedBehavior = tonumber(UGCAttributeSystem.GetGameAttributeValue(petActor, "Behavior")) or 1
            end
            Phase2ArchiveHelper.UpdatePetRuntimeBehavior(self, petActor, resolvedBehavior)
        end
        self:RefreshAllPetWorkRates()
        if self:IsPetArchiveReady() then
            self:RefreshTotalCharmValue()
        end
    end)
    self._InOnPetBehaviorChanged = nil
end

--- 注册玩家宠物的魅力值和等级属性变化监听，仅服务端执行且可重复调用。
--- @return nil 无返回值。
function UGCPlayerController:RegisterPetAttributeChangedListeners()
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if self:HasAuthority() then
        --[[ output log disabled ]]
        self.PetAttributeChangedDelegates = self.PetAttributeChangedDelegates or {}  -- 宠物属性监听代理表，按宠物对象字符串键保存
        if self.PetDataArr then
            --[[ output log disabled ]]
            for i = 1, #self.PetDataArr do
                local pet = self.PetDataArr[i]  -- 当前遍历的宠物 Actor，用于注册属性监听
                local petKey = tostring(pet)  -- 宠物对象唯一字符串键，用于保证重复注册幂等
                if pet then
                    if self.PetAttributeChangedDelegates[petKey] then
                        --[[ output log disabled ]]
                    else
                        --[[ output log disabled ]]
                        local initialPetLevel = UGCAttributeSystem.GetGameAttributeValue(pet, "Level") or 1 -- 注册监听时宠物当前等级，用于后续计算实际升级级数
                        self.PetCharmLevelState = self.PetCharmLevelState or {} -- 按宠物记录的统一魅力成长高水位，避免委托与权威提交重复加魅力
                        self.PetCharmLevelState[petKey] = tonumber(initialPetLevel) or 1
                        local delegateData = { Pet = pet, LastLevel = initialPetLevel }  -- 当前宠物的监听记录，保存对象、上次等级和两个属性代理
                        local charmOk, charmDelegate = pcall(function()
                            return UGCAttributeSystem.AddGameAttributeChangedDelegate(pet, "CharmValue", function(attributeOwner, attrName, curValue)
                                --[[ output log disabled ]]
                                --[[ output log disabled ]]
                                if self:HasAuthority() then
                                    --[[ output log disabled ]]
                                    self:RefreshTotalCharmValue()
                                else
                                    --[[ output log disabled ]]
                                end
                                --[[ output log disabled ]]
                            end)
                        end)
                        if charmOk and charmDelegate then
                            delegateData.CharmValue = charmDelegate
                            --[[ output log disabled ]]
                        else
                            ugcprint("【UGCPlayerController+RegisterPetAttributeChangedListeners】错误: CharmValue监听注册失败, Pet=" .. petKey .. ", Error=" .. tostring(charmDelegate))
                        end
                        local levelOk, levelDelegate = pcall(function()
                            return UGCAttributeSystem.AddGameAttributeChangedDelegate(pet, "Level", function(attributeOwner, attrName, curValue)
                                --[[ output log disabled ]]
                                --[[ output log disabled ]]
                                if self:HasAuthority() then
                                    --[[ output log disabled ]]
                                    local previousLevel = tonumber(delegateData.LastLevel) or 1 -- 本次等级变化前记录的宠物等级
                                    local currentLevel = tonumber(curValue) or previousLevel -- 本次回调传入的宠物最新等级
                                    delegateData.LastLevel = currentLevel
                                    self:HandlePetLevelCharmGrowth(attributeOwner, previousLevel, currentLevel)
                                else
                                    --[[ output log disabled ]]
                                end
                                --[[ output log disabled ]]
                            end)
                        end)
                        if levelOk and levelDelegate then
                            delegateData.Level = levelDelegate
                            --[[ output log disabled ]]
                        else
                            ugcprint("【UGCPlayerController+RegisterPetAttributeChangedListeners】错误: Level监听注册失败, Pet=" .. petKey .. ", Error=" .. tostring(levelDelegate))
                        end
                        if delegateData.CharmValue or delegateData.Level then
                            self.PetAttributeChangedDelegates[petKey] = delegateData
                            --[[ output log disabled ]]
                        else
                            ugcprint("【UGCPlayerController+RegisterPetAttributeChangedListeners】分支: 两个监听均注册失败，不保存记录, Pet=" .. petKey)
                        end
                    end
                else
                    --[[ output log disabled ]]
                end
            end
        else
            --[[ output log disabled ]]
        end
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
end

--- 注销当前控制器持有的全部宠物属性变化监听。
--- @return nil 无返回值。
function UGCPlayerController:RemovePetAttributeChangedListeners()
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if self:HasAuthority() then
        --[[ output log disabled ]]
        if self.PetAttributeChangedDelegates then
            for petKey, delegateData in pairs(self.PetAttributeChangedDelegates) do
                local pet = delegateData.Pet  -- 监听所属宠物 Actor，用于注销属性代理
                if pet and delegateData.CharmValue then
                    local removeCharmOk, removeCharmError = pcall(UGCAttributeSystem.RemoveGameAttributeChangedDelegate, pet, "CharmValue", delegateData.CharmValue)
                    if removeCharmOk then
                        --[[ output log disabled ]]
                    else
                        ugcprint("【UGCPlayerController+RemovePetAttributeChangedListeners】错误: " .. tostring(removeCharmError))
                    end
                else
                    --[[ output log disabled ]]
                end
                if pet and delegateData.Level then
                    local removeLevelOk, removeLevelError = pcall(UGCAttributeSystem.RemoveGameAttributeChangedDelegate, pet, "Level", delegateData.Level)
                    if removeLevelOk then
                        --[[ output log disabled ]]
                    else
                        ugcprint("【UGCPlayerController+RemovePetAttributeChangedListeners】错误: " .. tostring(removeLevelError))
                    end
                else
                    --[[ output log disabled ]]
                end
            end
            self.PetAttributeChangedDelegates = {}  -- 已注销监听后的空代理表，避免保留失效引用
        else
            --[[ output log disabled ]]
        end
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
end

--- 判断宠物存档是否已完整恢复到运行时。
--- 背景（2026-12-01）：月榜每月 1 号 0 点重置，本期分数只能靠登录后的上报重建；
--- 而开局 2 秒的 OBTimer 会先跑 RefreshPlayerCombatPower，此时 PetDataArr 可能为空，
--- 或只完成 SpawnPet（CharmValue 已是基础 100、Level 尚未写入），会把「0 / 100」这组
--- 半初始化值覆盖进月榜，表现为战力榜与魅力榜同时变成 100。
--- 此门禁保证只有宠物读档完成后，才允许写玩家属性与上报排行榜。
--- @return boolean ready 宠物存档是否已就绪
function UGCPlayerController:IsPetArchiveReady()
    return self._PetArchiveReady == true
end

--- 汇总玩家所有宠物魅力值，写入玩家属性并同步魅力排行榜。
--- @return nil 无返回值。
function UGCPlayerController:RefreshTotalCharmValue()
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if self:HasAuthority() then
        --[[ output log disabled ]]
        self:RegisterPetAttributeChangedListeners()
        if not self:IsPetArchiveReady() then
            ugcprint("【UGCPlayerController+RefreshTotalCharmValue】分支: 宠物存档尚未恢复完成，跳过属性写入与魅力榜上报")
            return
        end
        local workOk, workError = pcall(function()
            local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)  -- 当前玩家 Pawn，用于写入总魅力属性
            if playerPawn then
                --[[ output log disabled ]]
                local maxCharm = 0  -- 所有宠物有效魅力的最大值，用于玩家属性和魅力排行榜
                if self.PetDataArr then
                    --[[ output log disabled ]]
                    for i = 1, #self.PetDataArr do
                        local pet = self.PetDataArr[i]  -- 当前参与魅力汇总的宠物 Actor
                        if pet then
                            local rawCharm = UGCAttributeSystem.GetGameAttributeValue(pet, "CharmValue") or 0  -- 当前宠物魅力基础值
                            local authLevel = ExpLevelUp.GetAuthoritativeValues(self, nil, pet)
                            local petLevel = tonumber(authLevel) or UGCAttributeSystem.GetGameAttributeValue(pet, "Level") or 1
                            local effectiveCharm = PetProgressionCalc.GetPetEffectiveCharm(self, pet, rawCharm, petLevel)
                            maxCharm = math.max(maxCharm, effectiveCharm)
                            --[[ output log disabled ]]
                        else
                            --[[ output log disabled ]]
                        end
                    end
                else
                    --[[ output log disabled ]]
                end
                UGCAttributeSystem.SetGameAttributeValue(playerPawn, "CharmValue", maxCharm)
                --[[ output log disabled ]]
                local globalActor = GetGlobalActor()  -- 排行榜管理全局 Actor，用于更新 RankID=4 魅力榜
                if globalActor then
                    local uid = UGCGameSystem.GetUIDByPlayerController(self)  -- 当前玩家 UID，用于写入排行榜
                    if uid and uid > 0 then
                        globalActor:UpdateScore(self, uid, 4, maxCharm, false)
                        --[[ output log disabled ]]
                    else
                        --[[ output log disabled ]]
                    end
                else
                    --[[ output log disabled ]]
                end
                self:RefreshPlayerCombatPower()
            else
                --[[ output log disabled ]]
            end
        end)
        if not workOk then
            ugcprint("【UGCPlayerController+RefreshTotalCharmValue】错误: " .. tostring(workError))
            ugcprint("【UGCPlayerController+RefreshTotalCharmValue】=== 汇总宠物魅力值完毕：失败 ===")
            return
        end
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
end

-- 以下为第二版本新增的战力/武器系统
--- 汇总宠物等级和魅力计算玩家战力，写入玩家 CP 属性、战力排行榜并刷新武器配置。
--- @return nil 无返回值。
function UGCPlayerController:RefreshPlayerCombatPower()
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if self:HasAuthority() then
        --[[ output log disabled ]]
        -- 存档门禁只约束「战力/宠物属性」这类依赖存档数据的写入；
        -- 发枪是独立保底逻辑（武器 ID 硬编码、不依赖宠物数据），
        -- 不能因为存档未就绪就让玩家空手开局，因此这里只跳过战力部分，继续往下走。
        local archiveReady = self:IsPetArchiveReady() -- 宠物存档是否已恢复完成
        if not archiveReady then
            ugcprint("【UGCPlayerController+RefreshPlayerCombatPower】分支: 宠物存档尚未恢复完成，跳过战力属性写入与战力榜上报，但仍执行保底发枪")
        end
        local workOk, workError = pcall(function()
            local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)  -- 当前玩家 Pawn，用于写入 CP 属性
            if playerPawn then
                local combatPower = self._combatPower or 0  -- 玩家总战力，未就绪时沿用旧值
                if archiveReady then
                    local totalLevel = 0  -- 所有宠物等级累计值，用于战力计算
                    local totalCharm = 0  -- 所有宠物魅力累计值，用于战力计算
                    if self.PetDataArr then
                        --[[ output log disabled ]]
                        for i = 1, #self.PetDataArr do
                            local pet = self.PetDataArr[i]  -- 当前参与战力计算的宠物 Actor
                            if pet then
                                local authLevel = ExpLevelUp.GetAuthoritativeValues(self, nil, pet) -- 权威等级优先，避免 Actor float 投影影响战力
                                local level = tonumber(authLevel) or UGCAttributeSystem.GetGameAttributeValue(pet, "Level") or 0  -- 当前宠物等级
                                local rawCharm = UGCAttributeSystem.GetGameAttributeValue(pet, "CharmValue") or 0  -- 当前宠物魅力基础值
                                local effectiveCharm = PetProgressionCalc.GetPetEffectiveCharm(self, pet, rawCharm, math.max(1, level))
                                totalLevel = totalLevel + level
                                totalCharm = totalCharm + effectiveCharm
                                --[[ output log disabled ]]
                            else
                                --[[ output log disabled ]]
                            end
                        end
                    else
                        --[[ output log disabled ]]
                    end
                    local oldCP = totalLevel * 10 + totalCharm * 1  -- 原口径基础战力
                    combatPower = PetProgressionCalc.ComputeFinalCP(self, oldCP) -- 表 21 + 表 17 统一战力 CP
                    --[[ output log disabled ]]
                    if self._combatPower ~= combatPower then
                        --[[ output log disabled ]]
                        self._combatPower = combatPower
                        pcall(function() require("Script.Common.Utils.TaskCenterServer").RecordEvent(self,"cp",math.floor(combatPower)) end)
                    else
                        --[[ output log disabled ]]
                    end
                    UGCAttributeSystem.SetGameAttributeValue(playerPawn, "CP", combatPower)
                    --[[ output log disabled ]]
                    local globalActor = GetGlobalActor()  -- 排行榜管理全局 Actor，用于更新 RankID=5 战力榜
                    if globalActor then
                        local uid = UGCGameSystem.GetUIDByPlayerController(self)  -- 当前玩家 UID，用于写入战力排行榜
                        if uid and uid > 0 then
                            globalActor:UpdateScore(self, uid, 5, combatPower, false)
                            --[[ output log disabled ]]
                        else
                            --[[ output log disabled ]]
                        end
                    else
                        --[[ output log disabled ]]
                    end
                else
                    ugcprint("【UGCPlayerController+RefreshPlayerCombatPower】分支: 存档未就绪，仅执行保底发枪，战力沿用旧值=" .. tostring(combatPower))
                end
                -- 发枪与存档门禁解耦：无论存档是否恢复，都必须保证玩家手上有武器
                self:ApplyWeaponByCombatPower(combatPower)
            else
                --[[ output log disabled ]]
            end
        end)
        if not workOk then
            ugcprint("【UGCPlayerController+RefreshPlayerCombatPower】错误: " .. tostring(workError))
            ugcprint("【UGCPlayerController+RefreshPlayerCombatPower】=== 刷新玩家战力完毕：失败 ===")
            return
        end
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
end

local WEAPON_EQUIP_FALLBACK_DELAY = 1.5 -- 武器兜底检查延时（秒）：等引擎自动装备落地后，再确认玩家手上是否真的缺枪

--- 判断物品当前能否装进任意槽位。
--- 接口不存在、抛错或返回非布尔值时一律按「可以装」处理，保持旧行为不回退。
--- @param PlayerPawn userdata 玩家Pawn
--- @param ItemID number 物品ID
--- @return boolean 是否可以装备
function UGCPlayerController:CanEquipItemSafely(PlayerPawn, ItemID)
    if not UGCBackpackSystemV2.CheckCanEquipItemToAnySlotV2 then
        return true
    end
    local CheckOk, Result = pcall(UGCBackpackSystemV2.CheckCanEquipItemToAnySlotV2, PlayerPawn, ItemID)
    if CheckOk and type(Result) == "boolean" then
        return Result
    end
    return true
end

--- 兜底：确认武器真的在手上，确实缺枪才补装一次。
--- ? 核心结论（2026-11-24 查证）：UGCBattleItem 表里 8310059（UZI 冲锋枪）配置了
--- AutoEquipAndDrop=True，AddItemV2 之后引擎已经把武器自动装到主武器槽。
--- 此时再调 EquipItemToAnySlotV2 属于「重复装备」，官方判定失败并弹原生「装备失败！」。
--- 因此这里先查当前武器：手上已有武器就什么都不做；只有真的空手才提交一次装备。
--- 单次提交、不重试、不强制——强制装备只会把失败变成弹窗。
--- @param PlayerPawn userdata 玩家Pawn
--- @param DefineID userdata 物品DefineID
--- @return nil
function UGCPlayerController:EnsureWeaponEquipped(PlayerPawn, DefineID)
    if not PlayerPawn or not DefineID then
        return
    end
    local PawnValid = false -- 玩家Pawn是否仍然有效
    pcall(function()
        PawnValid = UGCObjectUtility.IsObjectValid(PlayerPawn)
    end)
    if not PawnValid then
        return
    end
    local CurrentWeapon = nil -- 玩家当前手上的武器
    pcall(function()
        CurrentWeapon = UGCWeaponManagerSystem.GetCurrentWeapon(PlayerPawn)
    end)
    if CurrentWeapon then
        ugcprint("【UGCPlayerController+EnsureWeaponEquipped】分支: 手上已有武器，跳过装备, CurrentWeapon=" .. tostring(CurrentWeapon))
        return
    end
    local ItemID = nil -- 武器物品ID，仅用于日志定位
    pcall(function()
        ItemID = DefineID.TypeSpecificID
    end)
    if not self:CanEquipItemSafely(PlayerPawn, ItemID) then
        ugcprint("【UGCPlayerController+EnsureWeaponEquipped】分支: 官方判定当前不可装备，跳过以免弹「装备失败！」, ItemID=" .. tostring(ItemID))
        return
    end
    pcall(UGCBackpackSystemV2.EquipItemToAnySlotV2, PlayerPawn, DefineID)
    ugcprint("【UGCPlayerController+EnsureWeaponEquipped】分支: 空手，已提交武器兜底装备, ItemID=" .. tostring(ItemID))
end

--- 根据当前战力确保玩家拥有并装备指定武器。
--- @param combatPower number 当前玩家战力。
--- @return nil 无返回值。
function UGCPlayerController:ApplyWeaponByCombatPower(combatPower)
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
    if not PlayerPawn then
        return
    end
    if not self._bpListenerRegistered then
        self._bpListenerRegistered = true
        local BackpackComp = UGCBackpackSystemV2.GetBackpackComponentV2(PlayerPawn)
        if BackpackComp and BackpackComp.ItemOperationInfoDelegateV2 then
            BackpackComp.ItemOperationInfoDelegateV2:Add(function(Obj, Info)
                if Info.ItemOperationType == EItemOperationTypeV2.Equip then
                    local cp = self._combatPower
                    if not cp or cp <= 0 then
                        cp = self._lastWeaponCombatPower or 0
                    end
                    self:ApplyWeaponConfig(cp)
                end
            end, self)
        end
    end
    self._lastWeaponCombatPower = combatPower
    local weaponItemID = 8310059
    local existingCount = UGCBackpackSystemV2.GetItemCountV2(PlayerPawn, weaponItemID) -- 背包里已有的该武器数量
    local CapturedDefineID = nil -- 新发武器的 DefineID，留给延时兜底检查用
    local needEquipCheck = false -- 是否需要执行「手上是否真的持枪」的兜底检查
    if existingCount and existingCount > 0 then
        -- 背包里已经有这把枪，但仍可能没装到手上（例如自动装备被跳过、或上个 Pawn 的装备状态没继承），
        -- 旧逻辑在这里直接 return 会让玩家空手开局，因此改为继续做持枪兜底检查。
        needEquipCheck = true
        local defineOk, defineList = pcall(UGCBackpackSystemV2.GetItemDefineIDsByIDV2, PlayerPawn, weaponItemID)
        if defineOk and defineList and #defineList > 0 then
            CapturedDefineID = defineList[1] -- 已有武器的 DefineID，供空手兜底装备使用
        end
        ugcprint("【UGCPlayerController+ApplyWeaponByCombatPower】分支: 背包已有武器，跳过发放，仅做持枪兜底检查, ItemID=" .. tostring(weaponItemID) .. ", Count=" .. tostring(existingCount) .. ", HasDefineID=" .. tostring(CapturedDefineID ~= nil))
    else
        local pcallOk, addCount, defineIDs = pcall(UGCBackpackSystemV2.AddItemV2, PlayerPawn, weaponItemID, 1)
        if pcallOk and addCount and addCount > 0 then
            needEquipCheck = true
            if defineIDs and #defineIDs > 0 then
                -- ? 这里刻意不调 EquipItemToAnySlotV2：UGCBattleItem 表里 8310059 配了
                -- AutoEquipAndDrop=True，AddItemV2 之后引擎已经自动装备到主武器槽。
                -- 再手动装一次是「重复装备」，官方直接判失败并弹原生「装备失败！」——
                -- 这就是进游戏弹提示的真正来源（不是同帧竞态）。
                CapturedDefineID = defineIDs[1]
                ugcprint("【UGCPlayerController+ApplyWeaponByCombatPower】分支: 武器由 AutoEquipAndDrop 自动装备，跳过手动装备, ItemID=" .. tostring(weaponItemID))
            end
        else
            ugcprint("【UGCPlayerController+ApplyWeaponByCombatPower】错误: 发放武器失败, ItemID=" .. tostring(weaponItemID) .. ", pcallOk=" .. tostring(pcallOk) .. ", addCount=" .. tostring(addCount))
        end
    end
    if needEquipCheck then
        local SelfRef = self
        local CapturedCombatPower = combatPower
        local SwitchWeaponDelegate = ObjectExtend.CreateDelegate(self, function()
            if not UGCObjectUtility.IsObjectValid(SelfRef) then
                return
            end
            local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(SelfRef)
            if Pawn then
                local CurrentWeapon = UGCWeaponManagerSystem.GetCurrentWeapon(Pawn)
                if not CurrentWeapon then
                    local WeaponSlots = {
                        ESurviveWeaponPropSlot.SWPS_MainShootWeapon1,
                        ESurviveWeaponPropSlot.SWPS_MainShootWeapon2,
                        ESurviveWeaponPropSlot.SWPS_SubShootWeapon,
                        ESurviveWeaponPropSlot.SWPS_MeleeWeapon,
                    }
                    local FoundSlotWeapon = false -- 是否有任意槽位已经放了武器
                    for _, slot in ipairs(WeaponSlots) do
                        local Weapon = UGCWeaponManagerSystem.GetWeaponBySlot(Pawn, slot)
                        if Weapon then
                            pcall(UGCWeaponManagerSystem.SwitchWeaponBySlot, Pawn, slot, true)
                            FoundSlotWeapon = true
                            break
                        end
                    end
                    if not FoundSlotWeapon and CapturedDefineID then
                        -- 自动装备没生效、所有槽位都空，才补装一次，避免玩家空手开局
                        SelfRef:EnsureWeaponEquipped(Pawn, CapturedDefineID)
                    end
                end
            end
            SelfRef:ApplyWeaponConfig(CapturedCombatPower)
            -- 攻击按钮UI已关闭（开关见 NewUGCWidgetLayoutBlueprint 的 FIRE_BTN_UI_ENABLED），
            -- 原先在武器装备完成后显示开火键的逻辑已不再执行，避免把隐藏结果覆盖掉。
        end)
        KismetSystemLibrary.K2_SetTimerDelegateForLua(SwitchWeaponDelegate, self, WEAPON_EQUIP_FALLBACK_DELAY, false)
    end
end

--- 根据战力应用当前武器配置，包括射击间隔、子弹消耗和无限子弹。
--- @param combatPower number 当前玩家战力。
--- @return nil 无返回值。
function UGCPlayerController:ApplyWeaponConfig(combatPower)
    if not self:HasAuthority() then
        return
    end
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
    if not PlayerPawn then
        return
    end
    local disableAutoAimOk, disableAutoAimError = pcall(UnrealNetwork.CallUnrealRPC, self, self, "FWDRPC_Call", "ClientDisableAutoAim") -- 通知客户端关闭官方辅助瞄准
    ugcprint("【UGCPlayerController+ApplyWeaponConfig】关键数据: disableAutoAimOk=" .. tostring(disableAutoAimOk) .. ", disableAutoAimError=" .. tostring(disableAutoAimError))
    if not disableAutoAimOk then
        ugcprint("【UGCPlayerController+ApplyWeaponConfig】错误: ClientDisableAutoAim RPC发送失败, error=" .. tostring(disableAutoAimError))
    end
    local CurrentWeapon = UGCWeaponManagerSystem.GetCurrentWeapon(PlayerPawn)
    if not CurrentWeapon then
        ugcprint("【UGCPlayerController+ApplyWeaponConfig】分支: 当前武器为空，跳过武器参数配置, PlayerPawn=" .. tostring(PlayerPawn))
        return
    end
    pcall(UGCGunSystem.SetShootIntervalTime, CurrentWeapon, 1/3)
    pcall(UGCGunSystem.SetBulletCostScale, CurrentWeapon, 0)
    pcall(UGCGunSystem.EnableInfiniteBullets, CurrentWeapon, true)
end

return UGCPlayerController
