---@class UGCPlayerController_C:BP_UGCPlayerController_C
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
local UGCEventSystem = require("Script.Common.Utils.UGCEventSystem")
-- RPC 分发脚本
local CF_KHDRPC = require("Script.Blueprint.CF_KHDRPC")
local CF_FWDRPC = require("Script.Blueprint.CF_FWDRPC")
local ControllerExitGame = require("Script.gamemode.ControllerExitGame") -- 统一最终存档与UID幂等状态模块

--- 获取排行榜管理全局 Actor。
--- @return AActor|nil GlobalActor 排行榜管理全局 Actor，未加载时返回 nil。
local function GetGlobalActor()
    if UGCGamePartSystem.IsGamePartLoaded("RankingListManager") then
        return UGCGamePartSystem.GetGamePartGlobalActor("RankingListManager");
    end
    return nil;
end

--- 安全执行回调函数，并在失败时返回默认值。
--- @param callback function 需要通过 pcall 保护执行的回调函数。
--- @param defaultValue any 回调执行失败时返回的默认值。
--- @return any result 回调成功时返回执行结果，失败时返回 defaultValue。
local function TryCall(callback, defaultValue)
    local success, result = pcall(callback)
    if success then
        return result
    end
    return defaultValue
end

local UGCPlayerController = {}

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
    ugcprint("SetBaseWorkExp" .. tostring(exp))
end

--- 设置基础打工金币值。
--- @param gold number 基础打工金币值。
--- @return nil 无返回值。
function UGCPlayerController:SetBaseWorkGold(gold)
    self.BaseWorkGold = gold
    ugcprint("SetBaseWorkGold" .. tostring(gold))
end

--- 设置当前打工区域 Actor。
--- @param workArea AActor 当前打工区域对象。
--- @return nil 无返回值。
function UGCPlayerController:SetWorkArea(workArea)
    self.WorkArea = workArea
end

--- 刷新当前玩家已拥有宠物的跟随行为状态。
--- @return number petCount 已处理的宠物数量。
function UGCPlayerController:RefreshOwnedPetsFollow()
    local petList = PetSkillTargetHelper.GetPetActorList(self)
    for _, petActor in ipairs(petList) do
        if petActor and petActor.ApplyBehaviorFollowState then
            TryCall(function()
                petActor:ApplyBehaviorFollowState()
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
    ugcprint(string.format("[UGCPlayerController] set current working pet pc=%s pet=%s workArea=%s workCount=%s",
        tostring(self), tostring(petActor), tostring(workArea), tostring(self.CurrentWorkingWorkCount)))
end

--- 清理当前正在打工的宠物记录。
--- @param petActor AActor|nil 需要清理的宠物 Actor，为 nil 时强制清理当前记录。
--- @return boolean cleared 是否成功清理当前打工宠物记录。
function UGCPlayerController:ClearCurrentWorkingPet(petActor)
    if petActor and self.CurrentWorkingPetActor ~= petActor then
        return false
    end
    ugcprint(string.format("[UGCPlayerController] clear current working pet pc=%s pet=%s current=%s",
        tostring(self), tostring(petActor), tostring(self.CurrentWorkingPetActor)))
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
        ugcprint("[CareZone] missing player pawn while refreshing care skill")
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
        ugcprint(string.format("[CareZone] missing skill path careType=%s advanced=%s", tostring(activeCareZone), tostring(isAdvanced)))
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
    ugcprint(string.format("[CareZone] refreshed skill careType=%s advanced=%s path=%s", tostring(activeCareZone), tostring(isAdvanced), tostring(skillPath)))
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
        ugcprint("[CareZone] missing player pawn while resyncing advanced care equipment")
        return
    end
    local equippedCareType, equippedItemId = CareZoneSkillHelper.TryGetEquippedAdvancedCareType(playerPawn)
    if equippedCareType then
        self.AdvancedCareEquipped[equippedCareType] = true
    elseif equippedItemId == nil then
        ugcprint("[CareZone] no equipped advanced care item detected during resync")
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
--- @param funcName string 需要派发执行的 CF_KHDRPC 函数名。
--- @param ... any 透传给目标 RPC 函数的参数。
--- @return nil 无返回值。
function UGCPlayerController:KHDRPC_Call(funcName, ...)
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
    ugcprint("【UGCPlayerController+ReceiveBeginPlay】=== 开始[初始化玩家控制器] ===")
    self.SuperClass.ReceiveBeginPlay(self)
    self._PlayerArchiveLoaded = false -- 新一轮控制器登录前清理宠物读档完成标记
    self._OfflineIncomeLoginSettled = false -- 新一轮控制器登录前清理离线结算幂等标记
    self._OfflineIncomeLoginRetryCount = nil -- 新一轮控制器登录前清理离线结算重试次数
    self._OfflineIncomeLoginRetryScheduled = false -- 新一轮控制器登录前清理离线结算重试定时器标记
    ugcprint("【UGCPlayerController+ReceiveBeginPlay】分支: 已重置本轮宠物读档与离线结算状态")
    EnsureCareZoneState(self)
    local hasAuthority = self:HasAuthority() -- 当前玩家控制器是否具有服务端权限
    ugcprint("【UGCPlayerController+ReceiveBeginPlay】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", GameState=" .. tostring(UGCGameSystem.GameState))

    if hasAuthority then
        ugcprint("【UGCPlayerController+ReceiveBeginPlay】分支: 服务端注册在线控制器并重置本轮存档幂等状态")
        local playerUID = UGCGameSystem.GetUIDByPlayerController(self) -- 当前新控制器对应的玩家 UID
        local resetOk = ControllerExitGame.ResetPlayerArchiveSaveState(playerUID, "ControllerReceiveBeginPlay") -- 本轮 UID 存档状态重置结果
        local registerOk = ControllerExitGame.RegisterConnectedController(self) -- 当前服务端控制器注册结果
        local connectedControllers = ControllerExitGame.GetConnectedControllersSnapshot() -- 当前有效在线控制器快照
        ugcprint("【UGCPlayerController+ReceiveBeginPlay】数据: playerUID=" .. tostring(playerUID) .. ", resetOk=" .. tostring(resetOk) .. ", registerOk=" .. tostring(registerOk) .. ", onlineCount=" .. tostring(#connectedControllers))

        for _, otherPC in ipairs(connectedControllers) do
            if otherPC ~= self and otherPC.SelectedChenHao and otherPC.SelectedChenHao ~= "" then
                local otherPlayerKey = otherPC.PlayerKey
                -- ugcprint("【UGCPlayerController+ReceiveBeginPlay】重广播称号: PlayerKey=" .. tostring(otherPlayerKey) .. ", TitleName=" .. tostring(otherPC.SelectedChenHao))
                UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientBroadcastSelectedChenHao", otherPlayerKey, otherPC.SelectedChenHao)
                ugcprint("【UGCPlayerController+ReceiveBeginPlay】分支: 已向新玩家重广播其他玩家称号, otherPlayerKey=" .. tostring(otherPlayerKey))
            else
                ugcprint("【UGCPlayerController+ReceiveBeginPlay】分支: 当前在线控制器无需重广播称号, otherPC=" .. tostring(otherPC))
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
                    ugcprint(string.format("【UGCPlayerController】武器事件 PostEquipWeapon: bIsEquip=%s", tostring(bIsEquip)))
                    if bIsEquip and Weapon then
                        self:ApplyWeaponConfig(self._combatPower)
                    end
                    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientSetFireBtnVisible", bIsEquip)
                end
            end
        )
    else
        ugcprint("【UGCPlayerController+ReceiveBeginPlay】分支: 客户端初始化称号Widget刷新定时器")
        -- 客户端称号Widget刷新定时器
        local refreshDelegate = ObjectExtend.CreateDelegate(self, function()
            CF_FWDRPC.RefreshTitleWidgets(self)
        end)
        KismetSystemLibrary.K2_SetTimerDelegateForLua(refreshDelegate, self, 10.0, true)
        ugcprint("【UGCPlayerController+ReceiveBeginPlay】分支: 客户端称号Widget刷新定时器已创建")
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
        local WidgetLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
        UGCWidgetManagerSystem.SetWidgetLayout(WidgetLayoutPath)

        if self:HasAuthority() then
            local PlayerPawn = self:GetPlayerCharacterSafety()
            self:ResyncAdvancedCareEquipmentState()
            _G.GM_PlayerInvincible = true
            ugcprint("【UGCPlayerController+ReceiveBeginPlay】已启用玩家无敌")

            -- 初始计算玩家战力并配发武器（第二版本）
            self:RefreshPlayerCombatPower()

            UGCGameSystem.SendModeCustomEvent("PlayerLogin", PlayerPawn)
            self:CheckPlayerRankingFirstPlace()
            local rankingRefreshDelegate = ObjectExtend.CreateDelegate(self, function() -- 排行榜数据异步加载后的服务端称号复核回调。
                self:CheckPlayerRankingFirstPlace()
            end)
            KismetSystemLibrary.K2_SetTimerDelegateForLua(rankingRefreshDelegate, self, 3.0, false)
            ugcprint("【UGCPlayerController+ReceiveBeginPlay】分支: 已创建排行榜称号延迟复核定时器")

            -- 同步宠物蛋限购状态到客户端（来自第一版本）
            local purchaseFlags = self.CoinShop and self.CoinShop.DJJYK or 0
            if purchaseFlags > 0 then
                UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientSyncPetEggPurchaseFlags", purchaseFlags)
                ugcprint("【UGCPlayerController+ReceiveBeginPlay】已同步宠物蛋限购状态到客户端, flags=" .. tostring(purchaseFlags))
            end
            local oasisPetPurchaseFlags = tonumber(self._oasisPetPurchaseFlags) or 0 -- 三只绿洲币宠物的永久购买标记位
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientSyncOasisPetPurchaseFlags", oasisPetPurchaseFlags)
            ugcprint("【UGCPlayerController+ReceiveBeginPlay】已同步绿洲币宠物售罄状态到客户端, flags=" .. tostring(oasisPetPurchaseFlags))

            -- 检查FirstAdoptPet标记，若为true则通知客户端弹出首次领养UI
            if self.FirstAdoptPet then
                ugcprint("【UGCPlayerController+ReceiveBeginPlay】FirstAdoptPet=true，通知客户端弹出首次领养UI")
                UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientOpenFirstAdoptPet")
            else
                ugcprint("【UGCPlayerController+ReceiveBeginPlay】FirstAdoptPet=false，跳过首次领养UI")
            end
        end
    end)
    KismetSystemLibrary.K2_SetTimerDelegateForLua(OBTimerDelegate, self, 2, false)

    UnrealNetwork.CallUnrealRPC(self, self, "KHDRPC_Call", "Server_SendLoad")
    ugcprint("【UGCPlayerController+ReceiveBeginPlay】分支: 已通过KHDRPC_Call请求服务端加载完成初始化")
    ugcprint("【UGCPlayerController+ReceiveBeginPlay】=== [初始化玩家控制器]完毕：成功 ===")
end

--- 控制器 EndPlay 生命周期入口，服务端直接执行统一最终存档，再清理监听与运行时资源。
--- @return nil 无返回值。
function UGCPlayerController:ReceiveEndPlay()
    ugcprint("【UGCPlayerController+ReceiveEndPlay】=== 开始[控制器结束处理] ===")
    local hasAuthority = self:HasAuthority() -- 当前控制器是否具有服务端权限
    local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self) -- 控制器结束时仍可获取到的玩家 Pawn
    ugcprint("【UGCPlayerController+ReceiveEndPlay】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", playerPawn=" .. tostring(playerPawn))
    if hasAuthority then
        ugcprint("【UGCPlayerController+ReceiveEndPlay】分支: 服务端直接执行统一最终存档")
        local saveOk, saveMessage = ControllerExitGame.SaveAllPlayerArchive(self, playerPawn, "ControllerReceiveEndPlay") -- Controller EndPlay最终存档结果与说明
        ugcprint("【UGCPlayerController+ReceiveEndPlay】数据: saveOk=" .. tostring(saveOk) .. ", saveMessage=" .. tostring(saveMessage))
        if saveOk then
            ugcprint("【UGCPlayerController+ReceiveEndPlay】分支: 最终保存成功或已最终保存，继续清理服务端监听")
        else
            ugcprint("【UGCPlayerController+ReceiveEndPlay】分支: 最终保存失败，保留属性缓存等待DS系统兜底, Reason=" .. tostring(saveMessage))
        end
        self:RemovePetAttributeChangedListeners()
        self:ClearCurrentCareSkill()
        ugcprint("【UGCPlayerController+ReceiveEndPlay】分支: 已注销宠物属性监听并清理护理技能")
    else
        ugcprint("【UGCPlayerController+ReceiveEndPlay】分支: 客户端不调用服务端存档API，仅清理客户端资源")
    end

    if hasAuthority then
        ugcprint("【UGCPlayerController+ReceiveEndPlay】分支: 服务端注销在线控制器，DS监听由UGCGameState统一管理")
        local unregisterOk = ControllerExitGame.UnregisterConnectedController(self) -- 在线控制器注销结果
        ugcprint("【UGCPlayerController+ReceiveEndPlay】数据: unregisterOk=" .. tostring(unregisterOk))
    else
        ugcprint("【UGCPlayerController+ReceiveEndPlay】分支: 客户端不维护服务端在线控制器列表")
    end

    if self.OnGoldChangedDelegate then
        local playerCharacter = UGCPlayerControllerSystem.GetPlayerCharacter(self) -- 当前玩家角色，用于注销金币监听
        AttributeHelper.offChange(playerCharacter, "Gold", self.OnGoldChangedDelegate)
        self.OnGoldChangedDelegate = nil
        ugcprint("【UGCPlayerController+ReceiveEndPlay】分支: 已注销金币属性监听")
    else
        ugcprint("【UGCPlayerController+ReceiveEndPlay】分支: 无金币属性监听需要注销")
    end
    ugcprint("【UGCPlayerController+ReceiveEndPlay】=== [控制器结束处理]完毕：成功 ===")
end

local PetPoolProductMap = {
    [9000047] = "QLCWD",
    [9000048] = "BHCWD",
    [9000049] = "HLCWD",
}

local OasisPetPurchaseBitMap = {
    [9000047] = 1, -- 青龙宠物购买标记
    [9000048] = 2, -- 白虎宠物购买标记
    [9000049] = 4, -- 九尾狐宠物购买标记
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
    ugcprint("【UGCPlayerController+OnBuyPet】bSucceeded=" .. tostring(bSucceeded) .. ", PlayerKey=" .. tostring(PlayerKey) .. ", ProductID=" .. tostring(ProductID))
    if not bSucceeded then
        return
    end
    if not UGCGameSystem.IsServer() then
        return
    end
    local selfPlayerKey = UGCGameSystem.GetPlayerKeyByPlayerController(self)
    if PlayerKey ~= selfPlayerKey then
        return
    end

    -- 改名卡购买处理
    if ProductID == 9000046 then
        ugcprint("【UGCPlayerController+OnBuyPet】检测到改名卡购买，自动使用")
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
        ugcprint("【UGCPlayerController+OnBuyPet】分支: 商品已存在售罄标记，保持原值, ProductID=" .. tostring(ProductID) .. ", flags=" .. tostring(oldPurchaseFlags))
    else
        newPurchaseFlags = oldPurchaseFlags + purchaseBit
        self._oasisPetPurchaseFlags = newPurchaseFlags
        ugcprint("【UGCPlayerController+OnBuyPet】分支: 宠物购买成功，已写入售罄标记, ProductID=" .. tostring(ProductID) .. ", oldFlags=" .. tostring(oldPurchaseFlags) .. ", newFlags=" .. tostring(newPurchaseFlags))
    end
    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientSyncOasisPetPurchaseFlags", newPurchaseFlags)
    ugcprint("【UGCPlayerController+OnBuyPet】数据: 已同步绿洲币宠物售罄状态, flags=" .. tostring(newPurchaseFlags))
    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientOpenChongWuChouQu", modelName, petName)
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

--- 检查玩家是否在指定排行榜中排名第一，并记录排行榜称号状态。
--- @return nil 无返回值。
function UGCPlayerController:CheckPlayerRankingFirstPlace()
    if not self:HasAuthority() then
        return
    end
    local GlobalActor = GetGlobalActor()
    if not GlobalActor then
        return
    end
    local UID = UGCGameSystem.GetUIDByPlayerController(self)
    if not UID or UID <= 0 then
        return
    end
    local checkRankIDs = { 1, 2, 3 }
    local isFirstPlace = false
    for _, rankID in ipairs(checkRankIDs) do
        local PlayerRankData = GlobalActor:GetPlayerRankData(UID, rankID, 0)
        if PlayerRankData and PlayerRankData.Rank == 1 then
            isFirstPlace = true
            break
        end
    end
    if self.ChenHaoShuJu then
        self.ChenHaoShuJu.PaiHangBan = isFirstPlace -- 每次重算都覆盖称号状态，避免第一名状态残留。
        ugcprint("【UGCPlayerController+CheckPlayerRankingFirstPlace】数据: UID=" .. tostring(UID) .. ", IsFirstPlace=" .. tostring(isFirstPlace) .. ", PaiHangBan=" .. tostring(self.ChenHaoShuJu.PaiHangBan))
    else
        ugcprint("【UGCPlayerController+CheckPlayerRankingFirstPlace】错误: ChenHaoShuJu为空，无法写入排行榜称号状态, UID=" .. tostring(UID))
    end
end

--- 注册玩家宠物的魅力值和等级属性变化监听，仅服务端执行且可重复调用。
--- @return nil 无返回值。
function UGCPlayerController:RegisterPetAttributeChangedListeners()
    ugcprint("【UGCPlayerController+RegisterPetAttributeChangedListeners】=== 开始注册宠物属性监听 ===")
    ugcprint("【UGCPlayerController+RegisterPetAttributeChangedListeners】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", PetDataArr=" .. tostring(self.PetDataArr))
    if self:HasAuthority() then
        ugcprint("【UGCPlayerController+RegisterPetAttributeChangedListeners】分支: 服务端注册宠物属性监听")
        self.PetAttributeChangedDelegates = self.PetAttributeChangedDelegates or {}  -- 宠物属性监听代理表，按宠物对象字符串键保存
        if self.PetDataArr then
            ugcprint("【UGCPlayerController+RegisterPetAttributeChangedListeners】分支: PetDataArr有效，开始遍历宠物")
            for i = 1, #self.PetDataArr do
                local pet = self.PetDataArr[i]  -- 当前遍历的宠物 Actor，用于注册属性监听
                local petKey = tostring(pet)  -- 宠物对象唯一字符串键，用于保证重复注册幂等
                if pet then
                    if self.PetAttributeChangedDelegates[petKey] then
                        ugcprint("【UGCPlayerController+RegisterPetAttributeChangedListeners】分支: 宠物监听已存在，跳过重复注册, Pet=" .. petKey)
                    else
                        ugcprint("【UGCPlayerController+RegisterPetAttributeChangedListeners】分支: 注册新宠物监听, Index=" .. tostring(i) .. ", Pet=" .. petKey)
                        local initialPetLevel = UGCAttributeSystem.GetGameAttributeValue(pet, "Level") or 1 -- 注册监听时宠物当前等级，用于后续计算实际升级级数
                        local delegateData = { Pet = pet, LastLevel = initialPetLevel }  -- 当前宠物的监听记录，保存对象、上次等级和两个属性代理
                        local charmOk, charmDelegate = pcall(function()
                            return UGCAttributeSystem.AddGameAttributeChangedDelegate(pet, "CharmValue", function(attributeOwner, attrName, curValue)
                                ugcprint("【UGCPlayerController+CharmValueChanged】=== 开始处理宠物魅力变化 ===")
                                ugcprint("【UGCPlayerController+CharmValueChanged】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", AttributeOwner=" .. tostring(attributeOwner) .. ", AttrName=" .. tostring(attrName) .. ", CurValue=" .. tostring(curValue))
                                if self:HasAuthority() then
                                    ugcprint("【UGCPlayerController+CharmValueChanged】分支: 服务端汇总魅力、更新魅力榜并刷新战力")
                                    self:RefreshTotalCharmValue()
                                else
                                    ugcprint("【UGCPlayerController+CharmValueChanged】分支: 客户端不执行服务端聚合与排行榜写入")
                                end
                                ugcprint("【UGCPlayerController+CharmValueChanged】=== 处理宠物魅力变化完毕：成功 ===")
                            end)
                        end)
                        if charmOk and charmDelegate then
                            delegateData.CharmValue = charmDelegate
                            ugcprint("【UGCPlayerController+RegisterPetAttributeChangedListeners】分支: CharmValue监听注册成功, Pet=" .. petKey)
                        else
                            ugcprint("【UGCPlayerController+RegisterPetAttributeChangedListeners】错误: CharmValue监听注册失败, Pet=" .. petKey .. ", Error=" .. tostring(charmDelegate))
                        end
                        local levelOk, levelDelegate = pcall(function()
                            return UGCAttributeSystem.AddGameAttributeChangedDelegate(pet, "Level", function(attributeOwner, attrName, curValue)
                                ugcprint("【UGCPlayerController+LevelChanged】=== 开始处理宠物等级变化 ===")
                                ugcprint("【UGCPlayerController+LevelChanged】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", AttributeOwner=" .. tostring(attributeOwner) .. ", AttrName=" .. tostring(attrName) .. ", CurValue=" .. tostring(curValue))
                                if self:HasAuthority() then
                                    ugcprint("【UGCPlayerController+LevelChanged】分支: 服务端按实际升级级数增加宠物魅力并刷新玩家战力")
                                    local PetCharmConfig = require("Script.Common.Utils.PetCharmConfig") -- 统一宠物魅力基础值与等级成长规则模块
                                    local petPath = attributeOwner and attributeOwner.PetPath or "" -- 等级变化宠物的来源蓝图路径
                                    local currentCharm = attributeOwner and UGCAttributeSystem.GetGameAttributeValue(attributeOwner, "CharmValue") or 0 -- 等级变化时宠物当前魅力
                                    local previousLevel = tonumber(delegateData.LastLevel) or 1 -- 本次等级变化前记录的宠物等级
                                    local currentLevel = tonumber(curValue) or previousLevel -- 本次回调传入的宠物最新等级
                                    local levelIncrease = math.max(0, currentLevel - previousLevel) -- 本次实际提升的宠物等级数量
                                    local _, charmPerLevel, petType = PetCharmConfig.GetCharmRule(petPath) -- 当前宠物类型对应的每级魅力成长值
                                    local charmIncrease = charmPerLevel * levelIncrease -- 本次等级提升应增加的魅力值
                                    local newCharm = currentCharm + charmIncrease -- 等级成长后的宠物魅力值
                                    ugcprint("【UGCPlayerController+LevelChanged】数据: PetPath=" .. tostring(petPath) .. ", PetType=" .. tostring(petType) .. ", PreviousLevel=" .. tostring(previousLevel) .. ", CurrentLevel=" .. tostring(currentLevel) .. ", LevelIncrease=" .. tostring(levelIncrease) .. ", CharmPerLevel=" .. tostring(charmPerLevel) .. ", CurrentCharm=" .. tostring(currentCharm) .. ", CharmIncrease=" .. tostring(charmIncrease) .. ", NewCharm=" .. tostring(newCharm))
                                    if attributeOwner and levelIncrease > 0 then
                                        ugcprint("【UGCPlayerController+LevelChanged】分支: 宠物等级提升，写入成长后的魅力")
                                        delegateData.LastLevel = currentLevel
                                        UGCAttributeSystem.SetGameAttributeValue(attributeOwner, "CharmValue", newCharm)
                                    else
                                        ugcprint("【UGCPlayerController+LevelChanged】分支: 宠物等级未提升或发生下降，不增加魅力且保留历史最高等级")
                                    end
                                    self:RefreshPlayerCombatPower()
                                else
                                    ugcprint("【UGCPlayerController+LevelChanged】分支: 客户端不执行服务端战力刷新")
                                end
                                ugcprint("【UGCPlayerController+LevelChanged】=== 处理宠物等级变化完毕：成功 ===")
                            end)
                        end)
                        if levelOk and levelDelegate then
                            delegateData.Level = levelDelegate
                            ugcprint("【UGCPlayerController+RegisterPetAttributeChangedListeners】分支: Level监听注册成功, Pet=" .. petKey)
                        else
                            ugcprint("【UGCPlayerController+RegisterPetAttributeChangedListeners】错误: Level监听注册失败, Pet=" .. petKey .. ", Error=" .. tostring(levelDelegate))
                        end
                        if delegateData.CharmValue or delegateData.Level then
                            self.PetAttributeChangedDelegates[petKey] = delegateData
                            ugcprint("【UGCPlayerController+RegisterPetAttributeChangedListeners】分支: 已保存宠物监听记录, Pet=" .. petKey)
                        else
                            ugcprint("【UGCPlayerController+RegisterPetAttributeChangedListeners】分支: 两个监听均注册失败，不保存记录, Pet=" .. petKey)
                        end
                    end
                else
                    ugcprint("【UGCPlayerController+RegisterPetAttributeChangedListeners】分支: PetDataArr存在空宠物，跳过注册, Index=" .. tostring(i))
                end
            end
        else
            ugcprint("【UGCPlayerController+RegisterPetAttributeChangedListeners】分支: PetDataArr为空，暂无宠物需要注册")
        end
    else
        ugcprint("【UGCPlayerController+RegisterPetAttributeChangedListeners】分支: 客户端不注册服务端宠物属性监听")
    end
    ugcprint("【UGCPlayerController+RegisterPetAttributeChangedListeners】=== 注册宠物属性监听完毕：成功 ===")
end

--- 注销当前控制器持有的全部宠物属性变化监听。
--- @return nil 无返回值。
function UGCPlayerController:RemovePetAttributeChangedListeners()
    ugcprint("【UGCPlayerController+RemovePetAttributeChangedListeners】=== 开始注销宠物属性监听 ===")
    ugcprint("【UGCPlayerController+RemovePetAttributeChangedListeners】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", Delegates=" .. tostring(self.PetAttributeChangedDelegates))
    if self:HasAuthority() then
        ugcprint("【UGCPlayerController+RemovePetAttributeChangedListeners】分支: 服务端注销宠物属性监听")
        if self.PetAttributeChangedDelegates then
            for petKey, delegateData in pairs(self.PetAttributeChangedDelegates) do
                local pet = delegateData.Pet  -- 监听所属宠物 Actor，用于注销属性代理
                if pet and delegateData.CharmValue then
                    local removeCharmOk, removeCharmError = pcall(UGCAttributeSystem.RemoveGameAttributeChangedDelegate, pet, "CharmValue", delegateData.CharmValue)
                    if removeCharmOk then
                        ugcprint("【UGCPlayerController+RemovePetAttributeChangedListeners】分支: CharmValue监听注销成功, Pet=" .. tostring(petKey))
                    else
                        ugcprint("【UGCPlayerController+RemovePetAttributeChangedListeners】错误: " .. tostring(removeCharmError))
                    end
                else
                    ugcprint("【UGCPlayerController+RemovePetAttributeChangedListeners】分支: 无CharmValue监听可注销, Pet=" .. tostring(petKey))
                end
                if pet and delegateData.Level then
                    local removeLevelOk, removeLevelError = pcall(UGCAttributeSystem.RemoveGameAttributeChangedDelegate, pet, "Level", delegateData.Level)
                    if removeLevelOk then
                        ugcprint("【UGCPlayerController+RemovePetAttributeChangedListeners】分支: Level监听注销成功, Pet=" .. tostring(petKey))
                    else
                        ugcprint("【UGCPlayerController+RemovePetAttributeChangedListeners】错误: " .. tostring(removeLevelError))
                    end
                else
                    ugcprint("【UGCPlayerController+RemovePetAttributeChangedListeners】分支: 无Level监听可注销, Pet=" .. tostring(petKey))
                end
            end
            self.PetAttributeChangedDelegates = {}  -- 已注销监听后的空代理表，避免保留失效引用
        else
            ugcprint("【UGCPlayerController+RemovePetAttributeChangedListeners】分支: 无宠物监听记录，无需注销")
        end
    else
        ugcprint("【UGCPlayerController+RemovePetAttributeChangedListeners】分支: 客户端不注销服务端宠物属性监听")
    end
    ugcprint("【UGCPlayerController+RemovePetAttributeChangedListeners】=== 注销宠物属性监听完毕：成功 ===")
end

--- 汇总玩家所有宠物魅力值，写入玩家属性并同步魅力排行榜。
--- @return nil 无返回值。
function UGCPlayerController:RefreshTotalCharmValue()
    ugcprint("【UGCPlayerController+RefreshTotalCharmValue】=== 开始汇总宠物魅力值 ===")
    ugcprint("【UGCPlayerController+RefreshTotalCharmValue】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", PetDataArr=" .. tostring(self.PetDataArr))
    if self:HasAuthority() then
        ugcprint("【UGCPlayerController+RefreshTotalCharmValue】分支: 服务端汇总魅力并更新排行榜")
        self:RegisterPetAttributeChangedListeners()
        local workOk, workError = pcall(function()
            local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)  -- 当前玩家 Pawn，用于写入总魅力属性
            if playerPawn then
                ugcprint("【UGCPlayerController+RefreshTotalCharmValue】分支: 玩家Pawn有效，开始汇总宠物魅力, PlayerPawn=" .. tostring(playerPawn))
                local maxCharm = 0  -- 所有宠物 CharmValue 的最大值，用于玩家属性和魅力排行榜
                if self.PetDataArr then
                    ugcprint("【UGCPlayerController+RefreshTotalCharmValue】分支: PetDataArr有效，遍历宠物魅力取最大值")
                    for i = 1, #self.PetDataArr do
                        local pet = self.PetDataArr[i]  -- 当前参与魅力汇总的宠物 Actor
                        if pet then
                            local charm = UGCAttributeSystem.GetGameAttributeValue(pet, "CharmValue") or 0  -- 当前宠物魅力值
                            maxCharm = math.max(maxCharm, charm)
                            ugcprint("【UGCPlayerController+RefreshTotalCharmValue】数据: Index=" .. tostring(i) .. ", Pet=" .. tostring(pet) .. ", CharmValue=" .. tostring(charm) .. ", MaxCharm=" .. tostring(maxCharm))
                        else
                            ugcprint("【UGCPlayerController+RefreshTotalCharmValue】分支: 存在空宠物，跳过魅力读取, Index=" .. tostring(i))
                        end
                    end
                else
                    ugcprint("【UGCPlayerController+RefreshTotalCharmValue】分支: PetDataArr为空，最大魅力保持为0")
                end
                UGCAttributeSystem.SetGameAttributeValue(playerPawn, "CharmValue", maxCharm)
                ugcprint("【UGCPlayerController+RefreshTotalCharmValue】数据: 已写入玩家CharmValue=" .. tostring(maxCharm))
                local globalActor = GetGlobalActor()  -- 排行榜管理全局 Actor，用于更新 RankID=4 魅力榜
                if globalActor then
                    local uid = UGCGameSystem.GetUIDByPlayerController(self)  -- 当前玩家 UID，用于写入排行榜
                    if uid and uid > 0 then
                        globalActor:UpdateScore(self, uid, 4, maxCharm, false)
                        ugcprint("【UGCPlayerController+RefreshTotalCharmValue】数据: 已更新RankID=4魅力榜, UID=" .. tostring(uid) .. ", Score=" .. tostring(maxCharm))
                    else
                        ugcprint("【UGCPlayerController+RefreshTotalCharmValue】分支: UID无效，跳过RankID=4魅力榜更新, UID=" .. tostring(uid))
                    end
                else
                    ugcprint("【UGCPlayerController+RefreshTotalCharmValue】分支: 排行榜管理器未加载，跳过RankID=4魅力榜更新")
                end
                self:RefreshPlayerCombatPower()
            else
                ugcprint("【UGCPlayerController+RefreshTotalCharmValue】分支: 玩家Pawn为空，跳过魅力汇总与排行榜更新")
            end
        end)
        if not workOk then
            ugcprint("【UGCPlayerController+RefreshTotalCharmValue】错误: " .. tostring(workError))
            ugcprint("【UGCPlayerController+RefreshTotalCharmValue】=== 汇总宠物魅力值完毕：失败 ===")
            return
        end
    else
        ugcprint("【UGCPlayerController+RefreshTotalCharmValue】分支: 客户端不执行服务端魅力汇总与排行榜写入")
    end
    ugcprint("【UGCPlayerController+RefreshTotalCharmValue】=== 汇总宠物魅力值完毕：成功 ===")
end

-- 以下为第二版本新增的战力/武器系统
--- 汇总宠物等级和魅力计算玩家战力，写入玩家 CP 属性、战力排行榜并刷新武器配置。
--- @return nil 无返回值。
function UGCPlayerController:RefreshPlayerCombatPower()
    ugcprint("【UGCPlayerController+RefreshPlayerCombatPower】=== 开始刷新玩家战力 ===")
    ugcprint("【UGCPlayerController+RefreshPlayerCombatPower】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", PetDataArr=" .. tostring(self.PetDataArr))
    if self:HasAuthority() then
        ugcprint("【UGCPlayerController+RefreshPlayerCombatPower】分支: 服务端计算战力并更新RankID=5")
        local workOk, workError = pcall(function()
            local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)  -- 当前玩家 Pawn，用于写入 CP 属性
            if playerPawn then
                local totalLevel = 0  -- 所有宠物等级累计值，用于战力计算
                local totalCharm = 0  -- 所有宠物魅力累计值，用于战力计算
                if self.PetDataArr then
                    ugcprint("【UGCPlayerController+RefreshPlayerCombatPower】分支: PetDataArr有效，遍历宠物等级和魅力")
                    for i = 1, #self.PetDataArr do
                        local pet = self.PetDataArr[i]  -- 当前参与战力计算的宠物 Actor
                        if pet then
                            local level = UGCAttributeSystem.GetGameAttributeValue(pet, "Level") or 0  -- 当前宠物等级
                            local charm = UGCAttributeSystem.GetGameAttributeValue(pet, "CharmValue") or 0  -- 当前宠物魅力值
                            totalLevel = totalLevel + level
                            totalCharm = totalCharm + charm
                            ugcprint("【UGCPlayerController+RefreshPlayerCombatPower】数据: Index=" .. tostring(i) .. ", Pet=" .. tostring(pet) .. ", Level=" .. tostring(level) .. ", CharmValue=" .. tostring(charm))
                        else
                            ugcprint("【UGCPlayerController+RefreshPlayerCombatPower】分支: 存在空宠物，跳过战力读取, Index=" .. tostring(i))
                        end
                    end
                else
                    ugcprint("【UGCPlayerController+RefreshPlayerCombatPower】分支: PetDataArr为空，战力按0计算")
                end
                local combatPower = totalLevel * 10 + totalCharm * 1  -- 玩家总战力，等级权重10、魅力权重100
                ugcprint("【UGCPlayerController+RefreshPlayerCombatPower】数据: TotalLevel=" .. tostring(totalLevel) .. ", TotalCharm=" .. tostring(totalCharm) .. ", CombatPower=" .. tostring(combatPower))
                if self._combatPower ~= combatPower then
                    ugcprint(string.format("【UGCPlayerController+RefreshPlayerCombatPower】分支: 战力变化: %s → %d", tostring(self._combatPower), combatPower))
                    self._combatPower = combatPower
                else
                    ugcprint("【UGCPlayerController+RefreshPlayerCombatPower】分支: 战力未变化，CombatPower=" .. tostring(combatPower))
                end
                UGCAttributeSystem.SetGameAttributeValue(playerPawn, "CP", combatPower)
                ugcprint("【UGCPlayerController+RefreshPlayerCombatPower】数据: 已写入玩家CP=" .. tostring(combatPower))
                local globalActor = GetGlobalActor()  -- 排行榜管理全局 Actor，用于更新 RankID=5 战力榜
                if globalActor then
                    local uid = UGCGameSystem.GetUIDByPlayerController(self)  -- 当前玩家 UID，用于写入战力排行榜
                    if uid and uid > 0 then
                        globalActor:UpdateScore(self, uid, 5, combatPower, false)
                        ugcprint("【UGCPlayerController+RefreshPlayerCombatPower】数据: 已更新RankID=5战力榜, UID=" .. tostring(uid) .. ", Score=" .. tostring(combatPower))
                    else
                        ugcprint("【UGCPlayerController+RefreshPlayerCombatPower】分支: UID无效，跳过RankID=5战力榜更新, UID=" .. tostring(uid))
                    end
                else
                    ugcprint("【UGCPlayerController+RefreshPlayerCombatPower】分支: 排行榜管理器未加载，跳过RankID=5战力榜更新")
                end
                self:ApplyWeaponByCombatPower(combatPower)
            else
                ugcprint("【UGCPlayerController+RefreshPlayerCombatPower】分支: 玩家Pawn为空，跳过CP和RankID=5更新")
            end
        end)
        if not workOk then
            ugcprint("【UGCPlayerController+RefreshPlayerCombatPower】错误: " .. tostring(workError))
            ugcprint("【UGCPlayerController+RefreshPlayerCombatPower】=== 刷新玩家战力完毕：失败 ===")
            return
        end
    else
        ugcprint("【UGCPlayerController+RefreshPlayerCombatPower】分支: 客户端不执行服务端战力计算、CP及排行榜写入")
    end
    ugcprint("【UGCPlayerController+RefreshPlayerCombatPower】=== 刷新玩家战力完毕：成功 ===")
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
    local existingCount = UGCBackpackSystemV2.GetItemCountV2(PlayerPawn, weaponItemID)
    if existingCount and existingCount > 0 then
        return
    end
    local oldCount = UGCBackpackSystemV2.GetItemCountV2(PlayerPawn, weaponItemID)
    if oldCount and oldCount > 0 then
        pcall(UGCBackpackSystemV2.RemoveItemV2, PlayerPawn, weaponItemID, oldCount)
    end
    local pcallOk, addCount, defineIDs = pcall(UGCBackpackSystemV2.AddItemV2, PlayerPawn, weaponItemID, 1)
    if pcallOk and addCount and addCount > 0 then
        if defineIDs and #defineIDs > 0 then
            for _, defineID in ipairs(defineIDs) do
                pcall(UGCBackpackSystemV2.EquipItemToAnySlotV2, PlayerPawn, defineID)
            end
        end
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
                    for _, slot in ipairs(WeaponSlots) do
                        local Weapon = UGCWeaponManagerSystem.GetWeaponBySlot(Pawn, slot)
                        if Weapon then
                            pcall(UGCWeaponManagerSystem.SwitchWeaponBySlot, Pawn, slot, true)
                            break
                        end
                    end
                end
            end
            SelfRef:ApplyWeaponConfig(CapturedCombatPower)
            if _G._UGCWidgetLayout then
                _G._UGCWidgetLayout:SetFireBtnVisible(true)
            end
        end)
        KismetSystemLibrary.K2_SetTimerDelegateForLua(SwitchWeaponDelegate, self, 1.5, false)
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
    local CurrentWeapon = UGCWeaponManagerSystem.GetCurrentWeapon(PlayerPawn)
    if not CurrentWeapon then
        return
    end
    pcall(UGCGunSystem.SetShootIntervalTime, CurrentWeapon, 1/3)
    pcall(UGCGunSystem.SetBulletCostScale, CurrentWeapon, 0)
    pcall(UGCGunSystem.EnableInfiniteBullets, CurrentWeapon, true)
end

return UGCPlayerController
