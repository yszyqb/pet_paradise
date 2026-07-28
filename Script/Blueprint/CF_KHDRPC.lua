-- CF_KHDRPC.lua - 客户端→服务端 RPC 分发脚本
-- 所有服务器端执行的 RPC 函数实现集中于此
-- 外部调用方式: CF_KHDRPC("函数名", self, ...)

local PetSkillTargetHelper = require("Script.Common.Utils.PetSkillTargetHelper")
local AttributeHelper = require("Script.Common.Attribute.AttributeHelper")
local TimeUtils = require("Script.Common.Utils.TimeUtils")
local UIUtils = require("Script.Common.UI.UIUtils")
local TipsPopupHelper = require("Script.Common.UI.TipsPopupHelper")
local CareZoneSkillHelper = require("Script.Common.Utils.CareZoneSkillHelper")
local PaidCareSkillHelper = require("Script.Blueprint.Prefabs.Skills.Advanced.PaidCareSkillHelper")
local RankExclusiveTitle = require("Script.Common.Utils.RankExclusiveTitle")
local UGCEventSystem = require("Script.Common.Utils.UGCEventSystem")
local ControllerExitGame = require("Script.gamemode.ControllerExitGame") -- 最终存档幂等状态与在线控制器管理模块
local BatchUseItemConfig = require("Script.Common.BatchUseItemConfig") -- 背包批量使用道具共享配置

-- 模块级变量
local _connectedControllers = {}
local _dsListenerRegistered = false
local TUTORIAL_TELEPORT_POSITIONS = { -- 新手引导四个任务区域的服务端目标坐标
    Feed = { X = 24345.447266, Y = 41148.839844, Z = 318.397278 }, -- 喂食区坐标
    Clean = { X = 21507.720703, Y = 37026.683594, Z = 623.875061 }, -- 清洁区坐标
    Play = { X = 17629.4375, Y = 36343.65625, Z = 913.72467 }, -- 摩天轮坐标
    Work = { X = -34971.035156, Y = -6508.415039, Z = 37.869751 }, -- 打工区坐标
}
local TUTORIAL_TELEPORT_GRID_SIZE = 5 -- 多人传送偏移网格边长
local TUTORIAL_TELEPORT_SPACING = 150.0 -- 多人传送偏移间距
local AREA_CARE_BEHAVIOR_MAP = {
    Feed = 4,
    Clean = 5,
    Play = 6,
}

--- 根据服务端 PlayerId 计算稳定的多人传送偏移。
--- @param self UGCPlayerController_C 玩家控制器
--- @return number offsetX X轴偏移
--- @return number offsetY Y轴偏移
--- @return number playerId 用于日志的PlayerId
--- @return number slotIndex 偏移网格槽位
local function GetTutorialTeleportOffset(self)
    local playerState = UGCGameSystem.GetPlayerStateByPlayerController(self) -- 当前玩家PlayerState
    local playerId = 0 -- 当前玩家唯一网络编号
    if playerState then
        playerId = tonumber(playerState.PlayerId) or 0
    else
        ugcprint("【CF_KHDRPC+GetTutorialTeleportOffset】错误: 无法获取PlayerState，使用默认偏移槽位0")
    end

    local slotCount = TUTORIAL_TELEPORT_GRID_SIZE * TUTORIAL_TELEPORT_GRID_SIZE -- 偏移网格总槽位数
    local slotIndex = math.abs(math.floor(playerId)) % slotCount -- 将PlayerId映射到偏移槽位
    local column = slotIndex % TUTORIAL_TELEPORT_GRID_SIZE -- 偏移网格列号
    local row = math.floor(slotIndex / TUTORIAL_TELEPORT_GRID_SIZE) -- 偏移网格行号
    local centerIndex = math.floor(TUTORIAL_TELEPORT_GRID_SIZE / 2) -- 偏移网格中心索引
    local offsetX = (column - centerIndex) * TUTORIAL_TELEPORT_SPACING -- X轴多人分散偏移
    local offsetY = (row - centerIndex) * TUTORIAL_TELEPORT_SPACING -- Y轴多人分散偏移
    ugcprint("【CF_KHDRPC+GetTutorialTeleportOffset】数据: self=" .. tostring(self) .. ", playerId=" .. tostring(playerId) .. ", slotIndex=" .. tostring(slotIndex) .. ", offsetX=" .. tostring(offsetX) .. ", offsetY=" .. tostring(offsetY))
    return offsetX, offsetY, playerId, slotIndex
end

--- 获取排行榜管理GamePart的全局Actor。
--- @return AActor|nil globalActor 排行榜管理全局Actor，未加载时返回nil
local function GetGlobalActor()
    if UGCGamePartSystem.IsGamePartLoaded("RankingListManager") then
        return UGCGamePartSystem.GetGamePartGlobalActor("RankingListManager");
    end
    return nil;
end

--- 安全执行回调函数，失败时返回默认值。
--- @param callback function 需要被pcall保护执行的回调函数
--- @param defaultValue any 回调执行失败时返回的默认值
--- @return any result 回调成功时返回执行结果，失败时返回defaultValue
local function TryCall(callback, defaultValue)
    local success, result = pcall(callback) -- 回调执行是否成功以及回调返回值
    if success then
        return result
    end
    return defaultValue
end

--- 根据玩家UID构建排行榜专属称号文本。
--- @param globalActor AActor 排行榜管理全局Actor
--- @param uid number 玩家UID
--- @return string titleText 专属称号文本，无法构建时返回空字符串
local function BuildExclusiveTitleTextByUID(globalActor, uid)
    if not globalActor or not uid or uid <= 0 then
        return ""
    end
    local rankIDs = RankExclusiveTitle.LeaderboardRankIDs -- 排行榜ID配置表
    local dailyRankData = globalActor:GetPlayerRankData(uid, rankIDs.Daily, 0) -- 玩家日榜排行数据
    local weeklyRankData = globalActor:GetPlayerRankData(uid, rankIDs.Weekly, 0) -- 玩家周榜排行数据
    local monthlyRankData = globalActor:GetPlayerRankData(uid, rankIDs.Monthly, 0) -- 玩家月榜排行数据
    return RankExclusiveTitle.buildExclusiveTitleText(nil, dailyRankData, weeklyRankData, monthlyRankData) or ""
end

--- 向所有客户端广播指定玩家Pawn的专属称号文本。
--- @param uid number|string 目标玩家UID
--- @param titleText string 专属称号文本
--- @return nil 无返回值
local function BroadcastExclusiveTitleTextToClients(uid, titleText)
    uid = tonumber(uid)
    if not uid or uid <= 0 then
        return
    end
    local targetController = UGCGameSystem.GetPlayerControllerByUID(uid) -- 目标玩家控制器
    if not targetController then
        return
    end
    -- 目标玩家Pawn，优先通过GetPlayerCharacter获取，失败时通过Controller获取Pawn
    local targetPawn = TryCall(function()
        return UGCPlayerControllerSystem.GetPlayerCharacter(targetController)
    end, nil) or TryCall(function()
        return UGCGameSystem.GetPlayerPawnByPlayerController(targetController)
    end, nil)
    if not targetPawn then
        return
    end
    local playerControllers = TryCall(function()
        return UGCGameSystem.GetAllPlayerController()
    end, {}) or {} -- 当前所有在线玩家控制器列表
    for _, playerController in pairs(playerControllers) do
        if playerController then
            UnrealNetwork.CallUnrealRPC(playerController, playerController, "FWDRPC_Call", "ClientApplyExclusiveTitleForPawn", targetPawn, titleText or "")
        end
    end
end

--- 获取护理区域当前控制器对应的玩家Pawn。
--- @param self UGCPlayerController_C 玩家控制器对象
--- @return AActor|nil playerPawn 玩家Pawn，获取失败时返回nil
local function GetCareZonePlayerPawn(self)
    local playerPawn = UGCPlayerControllerSystem.GetPlayerCharacter(self) -- 当前控制器对应的玩家角色
    if not playerPawn then
        playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
    end
    return playerPawn
end

--- 确保护理区域相关运行状态表已初始化。
--- @param self UGCPlayerController_C 玩家控制器对象
--- @return nil 无返回值
local function EnsureCareZoneState(self)
    self.ActiveCareZoneCounts = self.ActiveCareZoneCounts or {} -- 各护理区域当前进入计数表
    self.AdvancedCareEquipped = self.AdvancedCareEquipped or {} -- 各护理类型高级护理是否装备的状态表
    self.CareZoneEnterSerials = self.CareZoneEnterSerials or {} -- 各护理区域进入序号记录表
    self.CareZoneEnterSequence = self.CareZoneEnterSequence or 0 -- 护理区域进入事件全局递增序号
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

--- 校验并解析玩家拥有的宠物Actor。
--- @param self UGCPlayerController_C 玩家控制器对象
--- @param petActor AActor 待校验的宠物Actor
--- @return AActor|nil ownedPet 已确认归属当前玩家的宠物Actor，未匹配时返回nil
local function ResolveOwnedPetActor(self, petActor)
    if not self or not petActor then
        return nil
    end
    local petList = PetSkillTargetHelper.GetPetActorList(self) -- 当前玩家拥有的宠物Actor列表
    for _, ownedPet in ipairs(petList) do
        if ownedPet == petActor then
            return ownedPet
        end
    end
    return nil
end

--- 根据护理区域类型获取需要恢复的宠物属性名。
--- @param AreaCareType string 护理区域类型，Feed/Clean/Play分别对应喂食/清洗/娱乐
--- @return string attributeName 宠物属性名
local function GetAreaCareAttributeName(AreaCareType)
    if AreaCareType == "Feed" then
        ugcprint("【CF_KHDRPC+GetAreaCareAttributeName】分支: 喂食区恢复Hunger")
        return "Hunger"
    elseif AreaCareType == "Clean" then
        ugcprint("【CF_KHDRPC+GetAreaCareAttributeName】分支: 清洗区恢复Cleanliness")
        return "Cleanliness"
    elseif AreaCareType == "Play" then
        ugcprint("【CF_KHDRPC+GetAreaCareAttributeName】分支: 娱乐区恢复Mood")
        return "Mood"
    else
        ugcprint("【CF_KHDRPC+GetAreaCareAttributeName】分支: 未知区域类型按Hunger处理, AreaCareType=" .. tostring(AreaCareType))
        return "Hunger"
    end
end

--- 根据护理区域类型获取最大属性加成字段名。
--- @param AreaCareType string 护理区域类型，Feed/Clean/Play分别对应喂食/清洗/娱乐
--- @return string maxAttributeName 最大属性加成字段名
local function GetAreaCareMaxAttributeName(AreaCareType)
    if AreaCareType == "Feed" then
        ugcprint("【CF_KHDRPC+GetAreaCareMaxAttributeName】分支: 喂食区读取PetHungerMaxAdd")
        return "PetHungerMaxAdd"
    elseif AreaCareType == "Clean" then
        ugcprint("【CF_KHDRPC+GetAreaCareMaxAttributeName】分支: 清洗区读取PetCleanMaxAdd")
        return "PetCleanMaxAdd"
    elseif AreaCareType == "Play" then
        ugcprint("【CF_KHDRPC+GetAreaCareMaxAttributeName】分支: 娱乐区读取PetMoodMaxAdd")
        return "PetMoodMaxAdd"
    else
        ugcprint("【CF_KHDRPC+GetAreaCareMaxAttributeName】分支: 未知区域类型按PetHungerMaxAdd处理, AreaCareType=" .. tostring(AreaCareType))
        return "PetHungerMaxAdd"
    end
end

--- 根据游乐设施区域类型获取启动用服务端RPC函数名。
--- @param AreaRideType string 游乐设施区域类型，FerrisWheel/Muma/Tiaolouji分别对应摩天轮/旋转木马/跳楼机
--- @return string|nil rpcName 启动RPC函数名，无需启动时返回nil
local function GetAreaRideStartRPC(AreaRideType)
    if AreaRideType == "FerrisWheel" then
        ugcprint("【CF_KHDRPC+GetAreaRideStartRPC】分支: 摩天轮启动RPC")
        return "ServerRPC_StartMotianlun"
    elseif AreaRideType == "Muma" then
        ugcprint("【CF_KHDRPC+GetAreaRideStartRPC】分支: 旋转木马启动RPC")
        return "ServerRPC_StartMuma"
    elseif AreaRideType == "Tiaolouji" then
        ugcprint("【CF_KHDRPC+GetAreaRideStartRPC】分支: 跳楼机启动RPC")
        return "ServerRPC_StartTiaolouji"
    else
        ugcprint("【CF_KHDRPC+GetAreaRideStartRPC】分支: 无需启动游乐设施, AreaRideType=" .. tostring(AreaRideType))
        return nil
    end
end

--- 根据游乐设施区域类型获取停止用服务端RPC函数名。
--- @param AreaRideType string 游乐设施区域类型，FerrisWheel/Muma/Tiaolouji分别对应摩天轮/旋转木马/跳楼机
--- @return string|nil rpcName 停止RPC函数名，无需停止时返回nil
local function GetAreaRideStopRPC(AreaRideType)
    if AreaRideType == "FerrisWheel" then
        ugcprint("【CF_KHDRPC+GetAreaRideStopRPC】分支: 摩天轮停止RPC")
        return "ServerRPC_StopMotianlun"
    elseif AreaRideType == "Muma" then
        ugcprint("【CF_KHDRPC+GetAreaRideStopRPC】分支: 旋转木马停止RPC")
        return "ServerRPC_StopMuma"
    elseif AreaRideType == "Tiaolouji" then
        ugcprint("【CF_KHDRPC+GetAreaRideStopRPC】分支: 跳楼机停止RPC")
        return "ServerRPC_StopTiaolouji"
    else
        ugcprint("【CF_KHDRPC+GetAreaRideStopRPC】分支: 无需停止游乐设施, AreaRideType=" .. tostring(AreaRideType))
        return nil
    end
end

--- 将喂食/清洗开始时选中的宠物传送到玩家身边。
---@param self UGCPlayerController_C 玩家控制器对象
---@param PlayerPawn AActor 玩家Pawn对象
---@param ResolvedPetActor AActor 已通过归属校验的宠物Actor
---@param AreaCareType string 区域护理类型，Feed表示喂食，Clean表示清洗
---@return boolean bSuccess 是否完成传送或无需传送
local function TeleportCarePetToPlayerSide(self, PlayerPawn, ResolvedPetActor, AreaCareType)
    ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】=== 开始[传送护理宠物到玩家身边] ===")
    ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self and self:HasAuthority()) .. ", PlayerPawn=" .. tostring(PlayerPawn) .. ", ResolvedPetActor=" .. tostring(ResolvedPetActor) .. ", AreaCareType=" .. tostring(AreaCareType))
    local bSuccess = false -- 本次传送是否成功或无需执行的结果标记
    if self and self:HasAuthority() == true then
        ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】分支: 服务端允许执行Actor传送")
        if AreaCareType == "Feed" or AreaCareType == "Clean" then
            ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】分支: 当前是喂食/清洗，需要传送宠物")
            if PlayerPawn and ResolvedPetActor then
                ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】分支: PlayerPawn与ResolvedPetActor均有效，开始读取玩家位置")
                local bLocationOk, PlayerLocation = pcall(function()
                    local CurrentPlayerLocation = PlayerPawn:K2_GetActorLocation() -- 玩家当前世界坐标，用于计算宠物传送目标点
                    return CurrentPlayerLocation
                end)
                ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】数据: bLocationOk=" .. tostring(bLocationOk) .. ", PlayerLocation=" .. tostring(PlayerLocation))
                if bLocationOk and PlayerLocation then
                    ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】分支: 玩家位置读取成功，计算玩家身边目标点")
                    local TargetLocation = { X = (PlayerLocation.X or 0) + 120, Y = PlayerLocation.Y or 0, Z = PlayerLocation.Z or 0 } -- 宠物传送目标点，默认放在玩家X轴前方约120单位
                    ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】数据: TargetLocation.X=" .. tostring(TargetLocation.X) .. ", TargetLocation.Y=" .. tostring(TargetLocation.Y) .. ", TargetLocation.Z=" .. tostring(TargetLocation.Z))
                    local bTeleportOk, TeleportErrorMessage = pcall(function()
                        ResolvedPetActor:K2_SetActorLocation(TargetLocation, false, nil, true)
                    end)
                    ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】数据: bTeleportOk=" .. tostring(bTeleportOk) .. ", TeleportErrorMessage=" .. tostring(TeleportErrorMessage))
                    if bTeleportOk then
                        ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】分支: 宠物传送到玩家身边成功")
                        bSuccess = true
                    else
                        ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】错误: " .. tostring(TeleportErrorMessage))
                        bSuccess = false
                    end
                else
                    ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】错误: 读取玩家位置失败，PlayerLocation=" .. tostring(PlayerLocation))
                    bSuccess = false
                end
            else
                ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】错误: PlayerPawn或ResolvedPetActor为空，无法传送, PlayerPawn=" .. tostring(PlayerPawn) .. ", ResolvedPetActor=" .. tostring(ResolvedPetActor))
                bSuccess = false
            end
        else
            ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】分支: 非喂食/清洗区域，无需传送宠物, AreaCareType=" .. tostring(AreaCareType))
            bSuccess = true
        end
    else
        ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】分支: 客户端或self为空，不执行服务端传送逻辑")
        bSuccess = false
    end
    ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】=== [传送护理宠物到玩家身边]完毕：" .. tostring(bSuccess and "成功" or "失败") .. " ===")
    return bSuccess
end

local PET_STATUS_DISPLAY_NAME_MAP = { -- 宠物四项属性对应的提示文本名称
    HP = "健康值",
    Hunger = "饥饿值",
    Mood = "心情值",
    Cleanliness = "清洁值",
}

--- 向当前玩家客户端发送宠物属性恢复 TiShi 提示。
---@param self UGCPlayerController_C 当前玩家控制器
---@param petActor AActor 已恢复属性的宠物Actor
---@param attributeName string 已恢复的宠物属性名
---@param restoreAmount number|nil 实际恢复数值，旧调用不传时保持兼容文本
---@return boolean bSent 是否成功发出提示RPC
local function NotifyPetStatusRestored(self, petActor, attributeName, restoreAmount)
    ugcprint("【CF_KHDRPC+NotifyPetStatusRestored】=== 开始[发送宠物属性恢复提示] ===")
    local hasAuthority = self and self:HasAuthority() == true -- 当前控制器是否具有服务端权限
    local displayAttributeName = PET_STATUS_DISPLAY_NAME_MAP[attributeName] -- 当前属性对应的中文显示名称
    local petName = petActor and tostring(petActor.Name or "") or "" -- 宠物Actor的权威显示名称
    local numericRestoreAmount = tonumber(restoreAmount) -- 实际恢复数值
    ugcprint("【CF_KHDRPC+NotifyPetStatusRestored】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", petActor=" .. tostring(petActor) .. ", petName=" .. tostring(petName) .. ", AttributeName=" .. tostring(attributeName) .. ", DisplayAttributeName=" .. tostring(displayAttributeName) .. ", RestoreAmount=" .. tostring(numericRestoreAmount))
    if not hasAuthority then
        ugcprint("【CF_KHDRPC+NotifyPetStatusRestored】错误: 当前不是服务端，拒绝发送服务端到客户端提示RPC")
        ugcprint("【CF_KHDRPC+NotifyPetStatusRestored】=== [发送宠物属性恢复提示]完毕：非服务端 ===")
        return false
    end
    if not displayAttributeName then
        ugcprint("【CF_KHDRPC+NotifyPetStatusRestored】错误: 未知宠物属性，拒绝发送提示, AttributeName=" .. tostring(attributeName))
        ugcprint("【CF_KHDRPC+NotifyPetStatusRestored】=== [发送宠物属性恢复提示]完毕：属性未知 ===")
        return false
    end
    if petName == "" and self.PetStateUI then
        petName = tostring(self.PetStateUI.Name or "") -- 宠物Actor名称为空时使用当前选择宠物名称兜底
        ugcprint("【CF_KHDRPC+NotifyPetStatusRestored】分支: 宠物Actor名称为空，使用PetStateUI.Name兜底, petName=" .. tostring(petName))
    end
    if petName == "" then
        petName = "宠物" -- 所有名称来源为空时使用可读兜底名称
        ugcprint("【CF_KHDRPC+NotifyPetStatusRestored】分支: 宠物名称仍为空，使用默认名称宠物")
    end
    local tipText = petName .. "的" .. displayAttributeName .. "已恢复" -- TiShiUI最终显示文本，旧调用的兼容兜底
    if numericRestoreAmount and numericRestoreAmount > 0 then
        tipText = petName .. "的" .. displayAttributeName .. "恢复了" .. string.format("%.2f", numericRestoreAmount) .. "点" -- 区域护理实际恢复数值提示，固定保留两位小数
    end
    local callOk, callError = pcall(function()
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", tipText)
    end) -- 保护服务端到客户端提示RPC调用
    if callOk then
        ugcprint("【CF_KHDRPC+NotifyPetStatusRestored】分支: TiShi提示RPC发送成功, TipText=" .. tostring(tipText))
        ugcprint("【CF_KHDRPC+NotifyPetStatusRestored】=== [发送宠物属性恢复提示]完毕：成功 ===")
        return true
    end
    ugcprint("【CF_KHDRPC+NotifyPetStatusRestored】错误: TiShi提示RPC发送失败, TipText=" .. tostring(tipText) .. ", Error=" .. tostring(callError))
    ugcprint("【CF_KHDRPC+NotifyPetStatusRestored】=== [发送宠物属性恢复提示]完毕：失败 ===")
    return false
end

local CF_KHDRPC = {}

local AREA_CARE_COMPLETE_DELAY = 3.0 -- 喂食/清洁行为完成前的等待秒数
local AREA_PLAY_MOOD_INTERVAL = 1.0 -- 娱乐区心情恢复的循环间隔秒数
local AREA_CARE_STATUS_DELTA = 20 -- 喂食/清洁完成时恢复的对应属性点数
local PET_STATUS_MAX_ATTRIBUTE_MAP = { -- 宠物四项当前属性到宠物Actor上限属性的映射
    HP = "PetHealthMaxAdd",
    Hunger = "PetHungerMaxAdd",
    Mood = "PetMoodMaxAdd",
    Cleanliness = "PetCleanMaxAdd",
}

--- 清理当前区域护理定时器并推进定时器序号。
---@param self UGCPlayerController_C 玩家控制器
---@param reason string 清理原因
---@return boolean cleared 是否完成清理
local function ClearAreaCareTimer(self, reason)
    local timerHandle = self and self._AreaCareTimer or nil -- 当前区域护理定时器句柄
    local clearReason = tostring(reason or "未说明") -- 当前定时器清理原因
    ugcprint("【CF_KHDRPC+ClearAreaCareTimer】=== 开始[清理区域护理定时器] ===")
    ugcprint("【CF_KHDRPC+ClearAreaCareTimer】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self and self:HasAuthority()) .. ", TimerHandle=" .. tostring(timerHandle) .. ", Reason=" .. clearReason)
    if not self then
        ugcprint("【CF_KHDRPC+ClearAreaCareTimer】错误: self为空，无法清理区域护理定时器")
        return false
    end

    self._AreaCareTimer = nil
    self._AreaCareTimerToken = (tonumber(self._AreaCareTimerToken) or 0) + 1
    if not timerHandle then
        ugcprint("【CF_KHDRPC+ClearAreaCareTimer】分支: 当前没有有效定时器，仅推进定时器序号")
        return true
    end

    local clearOk, clearError = pcall(function()
        UGCGameSystem.ClearTimer(self, timerHandle)
    end)
    ugcprint("【CF_KHDRPC+ClearAreaCareTimer】数据: ClearTimerOk=" .. tostring(clearOk) .. ", ClearTimerError=" .. tostring(clearError) .. ", Reason=" .. clearReason)
    if not clearOk then
        ugcprint("【CF_KHDRPC+ClearAreaCareTimer】错误: 清理区域护理定时器失败, Error=" .. tostring(clearError))
    end
    ugcprint("【CF_KHDRPC+ClearAreaCareTimer】=== [清理区域护理定时器]完毕 ===")
    return clearOk
end

--- 同步服务端区域护理后的宠物状态到当前控制器缓存。
---@param self UGCPlayerController_C 玩家控制器
---@param petActor AActor 发生属性变化的宠物Actor
---@return nil 无返回值
local function SyncAreaCarePetStateUI(self, petActor)
    ugcprint("【CF_KHDRPC+SyncAreaCarePetStateUI】=== 开始[同步区域护理宠物状态缓存] ===")
    ugcprint("【CF_KHDRPC+SyncAreaCarePetStateUI】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self and self:HasAuthority()) .. ", PetActor=" .. tostring(petActor))
    if not self or not petActor then
        ugcprint("【CF_KHDRPC+SyncAreaCarePetStateUI】错误: self或petActor为空，跳过状态缓存同步")
        return
    end
    if self.PetStateUI and self.PetStateUI.PetActor == petActor then
        local petStateUI = self.PetStateUI -- 当前控制器的宠物状态缓存
        petStateUI.Hunger = UGCAttributeSystem.GetGameAttributeValue(petActor, "Hunger") or 0 -- 同步饥饿值
        petStateUI.Clean = UGCAttributeSystem.GetGameAttributeValue(petActor, "Cleanliness") or 0 -- 同步清洁值
        petStateUI.Mood = UGCAttributeSystem.GetGameAttributeValue(petActor, "Mood") or 0 -- 同步心情值
        petStateUI.HP = UGCAttributeSystem.GetGameAttributeValue(petActor, "HP") or 0 -- 同步健康值
        ugcprint("【CF_KHDRPC+SyncAreaCarePetStateUI】分支: PetStateUI已同步 Hunger=" .. tostring(petStateUI.Hunger) .. ", Clean=" .. tostring(petStateUI.Clean) .. ", Mood=" .. tostring(petStateUI.Mood) .. ", HP=" .. tostring(petStateUI.HP))
    else
        ugcprint("【CF_KHDRPC+SyncAreaCarePetStateUI】分支: PetStateUI不匹配当前宠物，不更新缓存")
    end
    ugcprint("【CF_KHDRPC+SyncAreaCarePetStateUI】=== [同步区域护理宠物状态缓存]完毕 ===")
end

--- 按增量修改宠物指定状态，属性写入仅允许在服务端执行。
---@param self UGCPlayerController_C 玩家控制器
---@param petActor AActor 目标宠物Actor
---@param attributeName string 目标属性名
---@param delta number 属性增量
---@param source string 本次修改来源
---@return boolean success 是否修改成功
local function ApplyAreaCareStatusDelta(self, petActor, attributeName, delta, source)
    local hasAuthority = self and self:HasAuthority() == true -- 当前控制器是否具有服务端权限
    local numericDelta = tonumber(delta) -- 规范化后的属性增量
    local changeSource = tostring(source or "区域护理") -- 本次属性变化来源
    ugcprint("【CF_KHDRPC+ApplyAreaCareStatusDelta】=== 开始[执行区域护理属性增量] ===")
    ugcprint("【CF_KHDRPC+ApplyAreaCareStatusDelta】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", PetActor=" .. tostring(petActor) .. ", AttributeName=" .. tostring(attributeName) .. ", Delta=" .. tostring(delta) .. ", Source=" .. changeSource)
    if not hasAuthority then
        ugcprint("【CF_KHDRPC+ApplyAreaCareStatusDelta】错误: 当前不是服务端，拒绝修改宠物属性")
        return false
    end
    if not petActor or not petActor.StatusChange then
        ugcprint("【CF_KHDRPC+ApplyAreaCareStatusDelta】错误: petActor为空或缺少StatusChange，拒绝修改属性")
        return false
    end
    if not attributeName or not numericDelta then
        ugcprint("【CF_KHDRPC+ApplyAreaCareStatusDelta】错误: 属性名或增量无效，拒绝修改 AttributeName=" .. tostring(attributeName) .. ", Delta=" .. tostring(delta))
        return false
    end

    local oldValue = tonumber(UGCAttributeSystem.GetGameAttributeValue(petActor, attributeName)) or 0 -- 修改前属性值
    local changeOk, changeResult = pcall(function()
        return petActor:StatusChange(numericDelta, attributeName)
    end)
    if not changeOk or changeResult == false then
        ugcprint("【CF_KHDRPC+ApplyAreaCareStatusDelta】错误: StatusChange执行失败, AttributeName=" .. tostring(attributeName) .. ", Delta=" .. tostring(numericDelta) .. ", Error=" .. tostring(changeResult))
        return false
    end
    local newValue = tonumber(UGCAttributeSystem.GetGameAttributeValue(petActor, attributeName)) or oldValue -- 修改后属性值
    local appliedDelta = newValue - oldValue -- 本次实际生效的属性增量，已包含上限裁剪结果
    SyncAreaCarePetStateUI(self, petActor)
    local maxAttributeName = PET_STATUS_MAX_ATTRIBUTE_MAP[attributeName] -- 当前属性对应的宠物上限属性名
    local maxValue = maxAttributeName and tonumber(UGCAttributeSystem.GetGameAttributeValue(petActor, maxAttributeName)) or nil -- 当前宠物属性上限
    local moodFull = attributeName == "Mood" and changeSource == "Play 1秒心情恢复" and maxValue and newValue >= maxValue -- 娱乐区心情是否已回满
    if moodFull then
        if not self._moodFullTipSent then
            local tipOk, tipError = pcall(function() -- 娱乐区满心情提示发送保护
                UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "宠物心情已回满")
            end)
            self._moodFullTipSent = true -- 本次娱乐行为已发送满心情提示
            ugcprint("【CF_KHDRPC+ApplyAreaCareStatusDelta】分支: 娱乐区心情已回满, TipOk=" .. tostring(tipOk) .. ", TipError=" .. tostring(tipError) .. ", Mood=" .. tostring(newValue) .. ", MoodMax=" .. tostring(maxValue))
        else
            ugcprint("【CF_KHDRPC+ApplyAreaCareStatusDelta】分支: 娱乐区心情已回满，已发送过提示，跳过重复提示")
        end
    elseif appliedDelta > 0 then
        local tipSent = NotifyPetStatusRestored(self, petActor, attributeName, appliedDelta) -- 只为实际增加的属性发送带数值提示
        ugcprint("【CF_KHDRPC+ApplyAreaCareStatusDelta】分支: 属性恢复提示已发送, TipSent=" .. tostring(tipSent) .. ", AppliedDelta=" .. tostring(appliedDelta))
    else
        ugcprint("【CF_KHDRPC+ApplyAreaCareStatusDelta】分支: 实际属性增量为0，跳过恢复提示, AppliedDelta=" .. tostring(appliedDelta))
    end
    ugcprint("【CF_KHDRPC+ApplyAreaCareStatusDelta】数据: OldValue=" .. tostring(oldValue) .. ", NewValue=" .. tostring(newValue) .. ", RequestedDelta=" .. tostring(numericDelta) .. ", AppliedDelta=" .. tostring(appliedDelta) .. ", Source=" .. changeSource)
    ugcprint("【CF_KHDRPC+ApplyAreaCareStatusDelta】=== [执行区域护理属性增量]完毕：成功 ===")
    return true
end

--- 启动喂食、清洁或娱乐区域的服务端定时器。
---@param self UGCPlayerController_C 玩家控制器
---@param areaCareType string 区域护理类型
---@param areaRideType string 游乐设施类型
---@param petActor AActor 当前护理宠物Actor
---@return boolean started 是否成功创建定时器
local function StartAreaCareTimer(self, areaCareType, areaRideType, petActor)
    local hasAuthority = self and self:HasAuthority() == true -- 当前控制器是否具有服务端权限
    local careAttribute = GetAreaCareAttributeName(areaCareType) -- 当前护理类型对应的宠物属性名
    ugcprint("【CF_KHDRPC+StartAreaCareTimer】=== 开始[启动区域护理定时器] ===")
    ugcprint("【CF_KHDRPC+StartAreaCareTimer】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", AreaCareType=" .. tostring(areaCareType) .. ", AreaRideType=" .. tostring(areaRideType) .. ", PetActor=" .. tostring(petActor) .. ", AttributeName=" .. tostring(careAttribute))
    if not hasAuthority then
        ugcprint("【CF_KHDRPC+StartAreaCareTimer】错误: 当前不是服务端，拒绝创建区域护理定时器")
        return false
    end
    if not petActor or not careAttribute then
        ugcprint("【CF_KHDRPC+StartAreaCareTimer】错误: petActor或属性名无效，拒绝创建定时器")
        return false
    end

    ClearAreaCareTimer(self, "启动新区域护理定时器前清理旧句柄")
    self._AreaCarePetActor = petActor -- 当前定时器绑定的宠物Actor
    self._AreaCareTimerToken = (tonumber(self._AreaCareTimerToken) or 0) + 1
    local timerToken = self._AreaCareTimerToken -- 当前定时器唯一序号
    local isAutoCompleteCare = areaCareType == "Feed" or areaCareType == "Clean" -- 是否为3秒后自动完成的护理类型
    local timerInterval = isAutoCompleteCare and AREA_CARE_COMPLETE_DELAY or AREA_PLAY_MOOD_INTERVAL -- 当前定时器间隔
    local isLooping = not isAutoCompleteCare -- 娱乐区循环恢复心情，喂食/清洁只执行一次
    local timerCallback = function()
        local callbackHasAuthority = self and self:HasAuthority() == true -- 回调执行时的服务端权限
        local activeCareMatches = self and self.CurrentAreaCareType == areaCareType -- 当前护理类型是否仍匹配
        local activePetMatches = self and self._AreaCarePetActor == petActor -- 当前护理宠物是否仍匹配
        local tokenMatches = self and self._AreaCareTimerToken == timerToken -- 当前定时器序号是否仍匹配
        ugcprint("【CF_KHDRPC+StartAreaCareTimer.Callback】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(callbackHasAuthority) .. ", AreaCareType=" .. tostring(areaCareType) .. ", ActiveCareMatches=" .. tostring(activeCareMatches) .. ", ActivePetMatches=" .. tostring(activePetMatches) .. ", TokenMatches=" .. tostring(tokenMatches) .. ", PetActor=" .. tostring(petActor))
        if not callbackHasAuthority or not activeCareMatches or not activePetMatches or not tokenMatches then
            ugcprint("【CF_KHDRPC+StartAreaCareTimer.Callback】分支: 护理状态已失效或端侧异常，不执行属性恢复")
            return
        end

        if isAutoCompleteCare then
            self._AreaCareTimer = nil
            local restoreOk = ApplyAreaCareStatusDelta(self, petActor, careAttribute, AREA_CARE_STATUS_DELTA, areaCareType .. " 3秒完成") -- 喂食/清洁完成时恢复20点
            ugcprint("【CF_KHDRPC+StartAreaCareTimer.Callback】分支: " .. tostring(areaCareType) .. " 3秒计时结束, RestoreOk=" .. tostring(restoreOk) .. ", Delta=" .. tostring(AREA_CARE_STATUS_DELTA))
            CF_KHDRPC.ServerRPC_StopAreaCare(self, areaCareType, areaRideType)
        else
            local restoreOk = ApplyAreaCareStatusDelta(self, petActor, careAttribute, 1, "Play 1秒心情恢复") -- 娱乐区每秒恢复1点心情
            ugcprint("【CF_KHDRPC+StartAreaCareTimer.Callback】分支: 娱乐区1秒心情恢复完成, RestoreOk=" .. tostring(restoreOk))
            if not restoreOk then
                ClearAreaCareTimer(self, "娱乐区属性恢复失败")
                CF_KHDRPC.ServerRPC_StopAreaCare(self, areaCareType, areaRideType)
            end
        end
    end

    local timerOk, timerResult = pcall(function()
        return UGCGameSystem.SetTimer(self, timerCallback, timerInterval, isLooping)
    end)
    if not timerOk or not timerResult then
        ugcprint("【CF_KHDRPC+StartAreaCareTimer】错误: SetTimer创建失败, Error=" .. tostring(timerResult))
        self._AreaCareTimer = nil
        return false
    end
    self._AreaCareTimer = timerResult
    ugcprint("【CF_KHDRPC+StartAreaCareTimer】数据: TimerHandle=" .. tostring(timerResult) .. ", Interval=" .. tostring(timerInterval) .. ", IsLooping=" .. tostring(isLooping) .. ", TimerToken=" .. tostring(timerToken))
    ugcprint("【CF_KHDRPC+StartAreaCareTimer】=== [启动区域护理定时器]完毕：成功 ===")
    return true
end


----------------------------------------------------------------------
-- 区域护理 RPC
----------------------------------------------------------------------

--- 服务端RPC：执行区域宠物护理（喂食/清洗/娱乐）
--- 校验宠物归属 → 传送宠物到玩家身边 → 恢复属性 → 禁止玩家移动 → 启动游乐设施
--- @param self UGCPlayerController_C 玩家控制器
--- @param AreaCareType string 护理类型："Feed"喂食 / "Clean"清洗 / "Play"娱乐
--- @param AreaRideType string 游乐设施类型（仅Play时使用）："FerrisWheel"摩天轮 / "Muma"木马 / "Tiaolouji"跳楼机
--- @param PetActor AActor 待护理的宠物Actor
function CF_KHDRPC.ServerRPC_ApplyAreaCare(self, AreaCareType, AreaRideType, PetActor)
    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】=== 开始[执行区域宠物护理] ===")
    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", AreaCareType=" .. tostring(AreaCareType) .. ", AreaRideType=" .. tostring(AreaRideType) .. ", PetActor=" .. tostring(PetActor))
    local bOk, ErrorMessage = pcall(function()
        if self:HasAuthority() == true then
            ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 服务端执行护理逻辑")
            ClearAreaCareTimer(self, "开始新的区域护理行为")
            self._AreaCarePetActor = nil -- 清理旧护理宠物缓存，避免旧回调误命中新行为
            self.CurrentAreaCareType = AreaCareType
            self.CurrentAreaRideType = AreaRideType
            local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
            local ResolvedPetActor = ResolveOwnedPetActor(self, PetActor)
            ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】数据: PlayerPawn=" .. tostring(PlayerPawn) .. ", ResolvedPetActor=" .. tostring(ResolvedPetActor))
            if ResolvedPetActor then
                ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 宠物归属校验通过")
                if AreaCareType == "Feed" and self.WorkArea and (tonumber(self.WorkArea.UsedNum) or 0) >= 2 then
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】错误: 用餐区已满，护理未启动，不创建3秒定时器")
                    self.CurrentAreaCareType = nil
                    self.CurrentAreaRideType = nil
                    return
                end
                -- 检查宠物是否正在打工（Behavior==3），如果是则先停止打工再执行护理
                local BehaviorValue = UGCAttributeSystem.GetGameAttributeValue(ResolvedPetActor, "Behavior") or 0
                ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】数据: ResolvedPetActor当前Behavior=" .. tostring(BehaviorValue))
                if BehaviorValue == 3 or ResolvedPetActor.IsWorking == true then
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 宠物正在打工，先停止打工再执行护理")
                    UGCAttributeSystem.SetGameAttributeValue(ResolvedPetActor, "Behavior", 2)
                    UGCAttributeSystem.SetGameAttributeValue(ResolvedPetActor, "WorkCount", 0)
                    UGCAttributeSystem.SetGameAttributeValue(ResolvedPetActor, "WorkYou", 0)
                    if ResolvedPetActor.EndWork then
                        ResolvedPetActor:EndWork()
                        ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 已调用EndWork()停止打工")
                    else
                        ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: ResolvedPetActor无EndWork方法，跳过")
                    end
                    self:ClearCurrentWorkingPet(ResolvedPetActor)
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 宠物打工已停止")
                else
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 宠物未在打工（Behavior=" .. tostring(BehaviorValue) .. "），无需停止")
                end
                local bTeleportCarePetSuccess = TeleportCarePetToPlayerSide(self, PlayerPawn, ResolvedPetActor, AreaCareType) -- 喂食/清洗开始时宠物传送结果，用于日志追踪
                ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】数据: bTeleportCarePetSuccess=" .. tostring(bTeleportCarePetSuccess))
                local AttributeName = GetAreaCareAttributeName(AreaCareType) -- 当前区域护理对应的宠物属性名
                self._AreaCarePetActor = ResolvedPetActor -- 绑定当前区域护理定时器的宠物Actor
                ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 已记录护理宠物，属性恢复改为定时增量, AttributeName=" .. tostring(AttributeName) .. ", FeedCleanDelta=" .. tostring(AREA_CARE_STATUS_DELTA))
                -- 喂食区：分配椅子位置、传送玩家到椅子、递增使用人数
                if AreaCareType == "Feed" then
                    local WorkArea = self.WorkArea
                    if WorkArea then
                        local UsedNum = WorkArea.UsedNum or 0
                        ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】喂食区UsedNum=" .. tostring(UsedNum))
                        if UsedNum >= 2 then
                            ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】错误: 用餐区已满，拒绝护理")
                            return
                        end
                        -- 根据当前已使用人数分配椅子：0→Scene(椅子1), 1→Scene1(椅子2)
                        local ChairComp = (UsedNum == 0) and WorkArea.Scene or WorkArea.Scene1
                        local TargetLocation = nil
                        if ChairComp and PlayerPawn then
                            TargetLocation = ChairComp:GetComponentLocation()
                            PlayerPawn:SetActorLocation(TargetLocation, false)
                            ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】玩家已传送到椅子位置, ChairSlot=" .. tostring(UsedNum + 1))
                        end
                        -- 面向用餐区中心
                        if WorkArea and PlayerPawn then
                            local CenterLocation = WorkArea:GetActorLocation()
                            local PlayerLoc = TargetLocation or PlayerPawn:GetActorLocation()
                            local LookAtRot = UKismetMathLibrary.FindLookAtRotation(PlayerLoc, CenterLocation)
                            PlayerPawn:K2_SetActorRotation(LookAtRot, true)
                            ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】玩家已面向用餐区中心, Yaw=" .. tostring(LookAtRot.Yaw))
                        end
                        -- 递增使用人数
                        WorkArea.UsedNum = UsedNum + 1
                        ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】用餐区UsedNum已递增至: " .. tostring(WorkArea.UsedNum))
                    else
                        ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】警告: self.WorkArea为空，无法分配用餐区椅子")
                    end
                end
                if PlayerPawn then
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 禁止玩家移动")
                    self:SetIgnoreMoveInput(true)
                    if PlayerPawn.CharacterMovement then
                        PlayerPawn.CharacterMovement:SetMovementMode(0)
                        ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 已设置MovementMode=0")
                    else
                        ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: CharacterMovement为空，仅使用SetIgnoreMoveInput")
                    end
                else
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】错误: PlayerPawn为空，无法禁止玩家移动")
                end
                if AreaCareType == "Play" then
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 娱乐区，准备启动对应游乐设施")
                    local StartRPC = GetAreaRideStartRPC(AreaRideType)
                    if StartRPC and CF_KHDRPC[StartRPC] then
                        ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 找到启动RPC，开始调用 " .. tostring(StartRPC))
                        CF_KHDRPC[StartRPC](self)
                    else
                        ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 未找到启动RPC或不需要启动, StartRPC=" .. tostring(StartRPC))
                    end
                else
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 非娱乐区，仅完成属性恢复和移动限制")
                end
                -- 记录区域护理/娱乐行为状态，供传送清理和状态恢复使用
                local careBehavior = AREA_CARE_BEHAVIOR_MAP[AreaCareType]
                if careBehavior then
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 设置宠物Behavior=" .. tostring(careBehavior) .. "（" .. tostring(AreaCareType) .. "）")
                    UGCAttributeSystem.SetGameAttributeValue(ResolvedPetActor, "Behavior", careBehavior)
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 宠物Behavior已设置")
                end
                if ResolvedPetActor.CheckResetSize then
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 调用宠物CheckResetSize")
                    ResolvedPetActor:CheckResetSize()
                else
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 宠物无CheckResetSize方法")
                end
                -- 喂食护理成功后，通知客户端播放喂食动画
                if AreaCareType == "Feed" then
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 喂食护理成功，通知客户端播放喂食动画和宠物打工动画")
                    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientPlayFeedAnimation", ResolvedPetActor)
                    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientPlayPetWorkAnimation", ResolvedPetActor)
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 喂食动画和宠物打工动画RPC已发送")
                else
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 非喂食护理，不触发喂食动画")
                end
                local timerStarted = StartAreaCareTimer(self, AreaCareType, AreaRideType, ResolvedPetActor) -- 创建区域护理属性恢复定时器
                if not timerStarted then
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】错误: 区域护理定时器创建失败，立即清理当前护理状态")
                    CF_KHDRPC.ServerRPC_StopAreaCare(self, AreaCareType, AreaRideType)
                else
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 区域护理定时器启动成功, AreaCareType=" .. tostring(AreaCareType))
                end
            else
                ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】错误: 宠物归属校验失败，拒绝执行护理")
            end
        else
            ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 客户端收到RPC函数调用，不执行服务端逻辑")
        end
    end)
    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】分支: 区域宠物护理执行成功")
    else
        ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】错误: " .. tostring(ErrorMessage))
    end
    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】=== [执行区域宠物护理]完毕 ===")
    return nil
end

--- 服务端RPC：停止区域护理行为
--- 恢复玩家移动输入 → 恢复MovementMode → 停止对应游乐设施
--- @param self UGCPlayerController_C 玩家控制器
--- @param AreaCareType string 护理类型
--- @param AreaRideType string 游乐设施类型
function CF_KHDRPC.ServerRPC_StopAreaCare(self, AreaCareType, AreaRideType)
    ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】=== 开始[停止区域护理行为] ===")
    ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", AreaCareType=" .. tostring(AreaCareType) .. ", AreaRideType=" .. tostring(AreaRideType))
    local bOk, ErrorMessage = pcall(function()
        if self:HasAuthority() == true then
            ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】分支: 服务端恢复玩家移动并停止当前行为")
            ClearAreaCareTimer(self, "手动或自动停止区域护理行为")
            local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
            ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】数据: PlayerPawn=" .. tostring(PlayerPawn))
            self:SetIgnoreMoveInput(false)
            if PlayerPawn then
                ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】分支: PlayerPawn有效，尝试恢复MovementMode")
                if PlayerPawn.CharacterMovement then
                    PlayerPawn.CharacterMovement:SetMovementMode(1)
                    ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】分支: 已设置MovementMode=1恢复移动")
                else
                    ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】分支: CharacterMovement为空，仅恢复IgnoreMoveInput")
                end
            else
                ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】错误: PlayerPawn为空，仅恢复IgnoreMoveInput")
            end
            if AreaCareType == "Play" then
                ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】分支: 娱乐行为，准备停止对应游乐设施")
                local StopRPC = GetAreaRideStopRPC(AreaRideType)
                if StopRPC and CF_KHDRPC[StopRPC] then
                    ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】分支: 找到停止RPC，开始调用 " .. tostring(StopRPC))
                    CF_KHDRPC[StopRPC](self)
                else
                    ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】分支: 未找到停止RPC或不需要停止, StopRPC=" .. tostring(StopRPC))
                end
            else
                ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】分支: 非娱乐行为，不调用游乐设施停止RPC")
            end
            -- 停止喂食行为时，通知客户端停止喂食动画
            if AreaCareType == "Feed" then
                ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】分支: 停止喂食，通知客户端停止喂食动画")
                local CurrentPetActor = self._AreaCarePetActor or self._currentPetActor -- 优先使用本次护理绑定的宠物Actor
                if CurrentPetActor then
                    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientStopFeedAnimation", CurrentPetActor)
                    ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】分支: 停止喂食动画RPC已发送, CurrentPetActor=" .. tostring(CurrentPetActor))
                else
                    ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】错误: self._currentPetActor为空，无法停止喂食动画")
                end
            else
                ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】分支: 非喂食行为，不停止喂食动画")
            end
            -- 喂食区：递减用餐区使用人数
            if AreaCareType == "Feed" then
                local WorkArea = self.WorkArea
                if WorkArea and WorkArea.UsedNum and WorkArea.UsedNum > 0 then
                    WorkArea.UsedNum = WorkArea.UsedNum - 1
                    ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】用餐区UsedNum已递减至: " .. tostring(WorkArea.UsedNum))
                else
                    ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】警告: WorkArea无效或UsedNum<=0，无需递减")
                end
            end
            -- 正常停止护理恢复跟随Behavior=1；地图传送时由统一清理流程收起为Behavior=2
            if AreaCareType == "Feed" or AreaCareType == "Clean" or AreaCareType == "Play" then
                local CurrentPetActor = self._AreaCarePetActor or self._currentPetActor -- 当前需要恢复跟随的宠物Actor
                if CurrentPetActor then
                    local currentBehavior = tonumber(UGCAttributeSystem.GetGameAttributeValue(CurrentPetActor, "Behavior")) or 0
                    if currentBehavior == 3 or CurrentPetActor.IsWorking == true then
                        ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】分支: 宠物正在打工，跳过Behavior=1恢复，保留打工状态")
                    else
                        ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】分支: 设置宠物Behavior=1（恢复跟随）")
                        UGCAttributeSystem.SetGameAttributeValue(CurrentPetActor, "Behavior", 1)
                        ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】分支: 宠物Behavior已清理")
                    end
                else
                    ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】错误: self._currentPetActor为空，无法清理宠物Behavior")
                end
            end
            -- 服务端停止后通知客户端恢复入口UI并销毁残留的停止按钮
            if AreaCareType == "Feed" or AreaCareType == "Clean" or AreaCareType == "Play" then
                UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientAreaCareStopped", AreaCareType)
                ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】分支: 已通知客户端清理区域护理UI, AreaCareType=" .. tostring(AreaCareType))
            end
            -- 只有玩家点击停止行为或自动计时完成后，才推进新手引导并传送到下一区域
            if AreaCareType == "Feed" or AreaCareType == "Clean" or AreaCareType == "Play" then
                UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientTutorialCareCompleted", AreaCareType)
                ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】分支: 停止行为完成后同步新手引导护理完成，AreaCareType=" .. tostring(AreaCareType))
            else
                ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】警告: 非新手引导护理类型，不同步新手引导，AreaCareType=" .. tostring(AreaCareType))
            end
            self._AreaCarePetActor = nil
            self.CurrentAreaCareType = nil
            self.CurrentAreaRideType = nil
        else
            ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】分支: 客户端收到RPC函数调用，不执行服务端逻辑")
        end
    end)
    ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】分支: 停止区域护理行为执行成功")
    else
        ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】错误: " .. tostring(ErrorMessage))
    end
    ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】=== [停止区域护理行为]完毕 ===")
    return nil
end

----------------------------------------------------------------------
-- 物品使用 RPC
----------------------------------------------------------------------

--- 将宠物指定状态恢复到宠物Actor记录的上限。
---@param petActor AActor 目标宠物Actor
---@param attributeName string 当前状态属性名
---@return boolean success 是否恢复成功
local function RestorePetStatusToMax(petActor, attributeName)
    ugcprint("【CF_KHDRPC+RestorePetStatusToMax】=== 开始[完整恢复宠物状态] === petActor=" .. tostring(petActor) .. ", Attribute=" .. tostring(attributeName) .. ", HasAuthority=" .. tostring(petActor and petActor:HasAuthority()))
    local maxAttributeName = PET_STATUS_MAX_ATTRIBUTE_MAP[attributeName] -- 当前状态对应的宠物上限属性名
    if not maxAttributeName then
        ugcprint("【CF_KHDRPC+RestorePetStatusToMax】错误: 未知宠物状态属性，拒绝恢复 Attribute=" .. tostring(attributeName))
        return false
    end
    if not petActor then
        ugcprint("【CF_KHDRPC+RestorePetStatusToMax】错误: petActor为空，拒绝恢复 Attribute=" .. tostring(attributeName))
        return false
    end
    if not petActor:HasAuthority() then
        ugcprint("【CF_KHDRPC+RestorePetStatusToMax】分支: 当前为客户端，拒绝调用服务端属性恢复 API")
        return false
    end
    if not petActor.StatusChange then
        ugcprint("【CF_KHDRPC+RestorePetStatusToMax】错误: 宠物Actor缺少StatusChange，拒绝直接写入 Attribute=" .. tostring(attributeName))
        return false
    end

    local readOk, readResult = pcall(function()
        local currentValue = tonumber(UGCAttributeSystem.GetGameAttributeValue(petActor, attributeName)) or 0 -- 当前宠物状态值
        local maxValue = tonumber(UGCAttributeSystem.GetGameAttributeValue(petActor, maxAttributeName)) or 100 -- 宠物Actor记录的状态上限
        return { currentValue = currentValue, maxValue = maxValue }
    end)
    if not readOk then
        ugcprint("【CF_KHDRPC+RestorePetStatusToMax】错误: 读取宠物状态或上限失败，Attribute=" .. tostring(attributeName) .. ", MaxAttribute=" .. tostring(maxAttributeName) .. ", Error=" .. tostring(readResult))
        return false
    end

    local currentValue = tonumber(readResult.currentValue) or 0 -- 当前宠物状态值
    local maxValue = tonumber(readResult.maxValue) or 100 -- 宠物状态上限
    if maxValue <= 0 then
        maxValue = 100
        ugcprint("【CF_KHDRPC+RestorePetStatusToMax】分支: 宠物上限无效，回退100，Attribute=" .. tostring(attributeName) .. ", MaxAttribute=" .. tostring(maxAttributeName))
    end
    local restoreDelta = maxValue - currentValue -- 恢复到宠物上限所需的增量
    ugcprint("【CF_KHDRPC+RestorePetStatusToMax】数据: Attribute=" .. tostring(attributeName) .. ", CurrentValue=" .. tostring(currentValue) .. ", MaxValue=" .. tostring(maxValue) .. ", RestoreDelta=" .. tostring(restoreDelta))

    local changeOk, changeResult = pcall(function()
        return petActor:StatusChange(restoreDelta, attributeName)
    end)
    if not changeOk or changeResult == false then
        ugcprint("【CF_KHDRPC+RestorePetStatusToMax】错误: StatusChange恢复失败，Attribute=" .. tostring(attributeName) .. ", Error=" .. tostring(changeResult))
        return false
    end

    local verifyOk, verifyResult = pcall(function()
        return tonumber(UGCAttributeSystem.GetGameAttributeValue(petActor, attributeName)) or 0
    end)
    if not verifyOk then
        ugcprint("【CF_KHDRPC+RestorePetStatusToMax】错误: 恢复后读取状态失败，Attribute=" .. tostring(attributeName) .. ", Error=" .. tostring(verifyResult))
        return false
    end
    local restoredValue = tonumber(verifyResult) or 0 -- 恢复后的宠物状态值
    local success = restoredValue >= maxValue and restoredValue <= maxValue
    ugcprint("【CF_KHDRPC+RestorePetStatusToMax】出口: Attribute=" .. tostring(attributeName) .. ", RestoredValue=" .. tostring(restoredValue) .. ", MaxValue=" .. tostring(maxValue) .. ", Success=" .. tostring(success))
    return success
end

--- 恢复宠物指定属性并在校验成功后发送 TiShi 提示。
---@param self UGCPlayerController_C 当前玩家控制器
---@param petActor AActor 目标宠物Actor
---@param attributeName string 当前状态属性名
---@return boolean bSuccess 是否恢复成功
local function RestorePetStatusAndNotify(self, petActor, attributeName)
    ugcprint("【CF_KHDRPC+RestorePetStatusAndNotify】=== 开始[恢复属性并发送提示] ===")
    ugcprint("【CF_KHDRPC+RestorePetStatusAndNotify】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self and self:HasAuthority()) .. ", petActor=" .. tostring(petActor) .. ", AttributeName=" .. tostring(attributeName))
    local restoreSuccess = RestorePetStatusToMax(petActor, attributeName) -- 通过宠物StatusChange恢复到宠物自身上限
    if restoreSuccess then
        local tipSent = NotifyPetStatusRestored(self, petActor, attributeName) -- 属性恢复成功后发送客户端TiShi提示
        ugcprint("【CF_KHDRPC+RestorePetStatusAndNotify】分支: 属性恢复成功, TipSent=" .. tostring(tipSent) .. ", AttributeName=" .. tostring(attributeName))
    else
        ugcprint("【CF_KHDRPC+RestorePetStatusAndNotify】错误: 属性恢复失败，不发送TiShi提示, AttributeName=" .. tostring(attributeName))
    end
    ugcprint("【CF_KHDRPC+RestorePetStatusAndNotify】=== [恢复属性并发送提示]完毕：" .. tostring(restoreSuccess and "成功" or "失败") .. " ===")
    return restoreSuccess
end

--- 校验目标宠物Actor是否属于当前玩家控制器，防止客户端提交其他玩家宠物进行结算。
---@param playerController UGCPlayerController_C 玩家控制器
---@param petActor AActor 待校验的目标宠物Actor
---@return boolean isOwnedPet 目标宠物是否属于当前玩家
local function IsOwnedPetActor(playerController, petActor)
    ugcprint("【CF_KHDRPC+IsOwnedPetActor】=== 开始[校验宠物归属] ===")
    local hasAuthority = playerController and playerController:HasAuthority() == true -- 当前控制器是否具有服务端权限
    ugcprint("【CF_KHDRPC+IsOwnedPetActor】数据: PlayerController=" .. tostring(playerController) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", PetActor=" .. tostring(petActor))
    if not hasAuthority or not petActor then
        ugcprint("【CF_KHDRPC+IsOwnedPetActor】错误: 控制器端侧或宠物Actor无效")
        ugcprint("【CF_KHDRPC+IsOwnedPetActor】=== [校验宠物归属]完毕：失败 ===")
        return false
    end

    local petDataArr = playerController.PetDataArr -- 当前玩家控制器维护的宠物Actor追踪数组
    if petDataArr then
        local petCount = #petDataArr -- 宠物Actor追踪数组数量
        ugcprint("【CF_KHDRPC+IsOwnedPetActor】分支: 检查PetDataArr, PetCount=" .. tostring(petCount))
        for petIndex = 1, petCount do -- petIndex为当前校验的宠物Actor追踪数组下标
            local ownedPetActor = petDataArr[petIndex] -- 当前遍历到的玩家宠物Actor
            if ownedPetActor == petActor then
                ugcprint("【CF_KHDRPC+IsOwnedPetActor】数据: PetDataArr命中, PetIndex=" .. tostring(petIndex) .. ", OwnedPetActor=" .. tostring(ownedPetActor))
                ugcprint("【CF_KHDRPC+IsOwnedPetActor】=== [校验宠物归属]完毕：成功 ===")
                return true
            end
        end
    else
        ugcprint("【CF_KHDRPC+IsOwnedPetActor】分支: PetDataArr为空，继续检查WarehouseData")
    end

    local warehouseData = playerController.WarehouseData -- 当前玩家控制器维护的宠物仓库数据
    if warehouseData then
        local warehouseCount = #warehouseData -- 宠物仓库数据数量
        ugcprint("【CF_KHDRPC+IsOwnedPetActor】分支: 检查WarehouseData, WarehouseCount=" .. tostring(warehouseCount))
        for warehouseIndex = 1, warehouseCount do -- warehouseIndex为当前校验的宠物仓库数据下标
            local warehouseEntry = warehouseData[warehouseIndex] -- 当前遍历到的宠物仓库记录
            local ownedPetActor = warehouseEntry and warehouseEntry.PetActor or nil -- 当前仓库记录引用的玩家宠物Actor
            if ownedPetActor == petActor then
                ugcprint("【CF_KHDRPC+IsOwnedPetActor】数据: WarehouseData命中, WarehouseIndex=" .. tostring(warehouseIndex) .. ", OwnedPetActor=" .. tostring(ownedPetActor))
                ugcprint("【CF_KHDRPC+IsOwnedPetActor】=== [校验宠物归属]完毕：成功 ===")
                return true
            end
        end
    else
        ugcprint("【CF_KHDRPC+IsOwnedPetActor】分支: WarehouseData为空")
    end

    ugcprint("【CF_KHDRPC+IsOwnedPetActor】错误: 目标宠物不属于当前玩家，拒绝结算")
    ugcprint("【CF_KHDRPC+IsOwnedPetActor】=== [校验宠物归属]完毕：失败 ===")
    return false
end

--- 服务端RPC：按服务端实时库存批量使用道具，并一次性结算效果与扣除。
--- @param self UGCPlayerController_C 玩家控制器
--- @param Type string 物品类型名称
--- @param Actor AActor 目标宠物Actor
--- @param RequestedCount number 客户端请求使用数量
--- @return nil 无返回值
function CF_KHDRPC.ServerReceiveUseItem(self, Type, Actor, RequestedCount)
    local hasAuthority = self and self:HasAuthority() == true -- 当前控制器是否具有服务端权限
    ugcprint("【CF_KHDRPC+ServerReceiveUseItem】=== 开始[服务端批量使用道具] ===")
    ugcprint("【CF_KHDRPC+ServerReceiveUseItem】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", Type=" .. tostring(Type) .. ", Actor=" .. tostring(Actor) .. ", RequestedCount=" .. tostring(RequestedCount))
    if not hasAuthority then
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 当前不是服务端，拒绝执行道具效果与扣除道具")
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】=== [服务端批量使用道具]完毕：客户端跳过 ===")
        return nil
    end
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self) -- 当前玩家Pawn，用于扣除已使用道具
    local itemConfig = BatchUseItemConfig.GetConfig(Type) -- 当前道具的服务端批量使用配置
    if not PlayerPawn then
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 玩家Pawn为空，拒绝结算")
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "玩家数据未就绪")
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】=== [服务端批量使用道具]完毕：玩家无效 ===")
        return nil
    end
    if not Actor then
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 目标宠物Actor为空，拒绝结算")
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "请选择有效宠物")
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】=== [服务端批量使用道具]完毕：宠物无效 ===")
        return nil
    end
    local isOwnedPetActor = IsOwnedPetActor(self, Actor) -- 目标宠物是否属于当前玩家
    if not isOwnedPetActor then
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 目标宠物归属校验失败，拒绝扣除与结算")
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "只能对自己的宠物使用道具")
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】=== [服务端批量使用道具]完毕：宠物归属无效 ===")
        return nil
    end
    if not itemConfig then
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 不支持的道具类型, Type=" .. tostring(Type))
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "该道具暂不支持使用")
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】=== [服务端批量使用道具]完毕：配置缺失 ===")
        return nil
    end

    local inventoryCallOk, inventoryResult = pcall(function() -- 服务端实时库存查询是否成功及查询结果
        return UGCBackpackSystemV2.GetItemCountV2(PlayerPawn, itemConfig.ItemID)
    end)
    local inventoryCount = inventoryCallOk and math.max(0, math.floor(tonumber(inventoryResult) or 0)) or 0 -- 服务端实时库存数量
    local actualUseCount = BatchUseItemConfig.ClampUseCount(Type, RequestedCount, inventoryCount) -- 服务端最终允许使用数量
    ugcprint("【CF_KHDRPC+ServerReceiveUseItem】数据: ItemID=" .. tostring(itemConfig.ItemID) .. ", InventoryCallOk=" .. tostring(inventoryCallOk) .. ", InventoryCount=" .. tostring(inventoryCount) .. ", ActualUseCount=" .. tostring(actualUseCount) .. ", AllowBatch=" .. tostring(itemConfig.AllowBatch))
    if not inventoryCallOk then
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 查询服务端实时库存异常, Error=" .. tostring(inventoryResult))
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "库存查询失败，请重试")
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】=== [服务端批量使用道具]完毕：库存查询失败 ===")
        return nil
    end
    if actualUseCount <= 0 then
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 服务端实时库存不足，不执行效果与扣除")
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "道具数量不足")
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】=== [服务端批量使用道具]完毕：库存不足 ===")
        return nil
    end

    local preparedBuffClass = nil -- 完美打工卡预加载的Buff类
    if itemConfig.PerfectWorkSecondsPerItem then
        local buffPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/Buffs/PWc.PWc_C') -- 完美打工卡Buff资源完整路径
        preparedBuffClass = UGCObjectUtility.LoadClass(buffPath)
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】数据: BuffPath=" .. tostring(buffPath) .. ", PreparedBuffClass=" .. tostring(preparedBuffClass))
        if not preparedBuffClass then
            ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 完美打工卡BuffClass预加载失败，不扣除库存")
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "道具资源未就绪，请重试")
            ugcprint("【CF_KHDRPC+ServerReceiveUseItem】=== [服务端批量使用道具]完毕：资源失败 ===")
            return nil
        end
    end
    if itemConfig.WorkRewardMultiplier then
        local behavior = UGCAttributeSystem.GetGameAttributeValue(Actor, "Behavior") -- 当前宠物行为状态
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】数据: WorkItemBehavior=" .. tostring(behavior))
        if behavior ~= 3 then
            ugcprint("【CF_KHDRPC+ServerReceiveUseItem】分支: 宠物未在打工，不扣除十倍打工卡")
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "该宠物未在打工")
            ugcprint("【CF_KHDRPC+ServerReceiveUseItem】=== [服务端批量使用道具]完毕：前置条件失败 ===")
            return nil
        end
    end

    local removeCallOk, removeError = pcall(function() -- 服务端批量扣除调用是否成功及错误信息
        UGCBackpackSystemV2.RemoveItemV2(PlayerPawn, itemConfig.ItemID, actualUseCount)
    end)
    ugcprint("【CF_KHDRPC+ServerReceiveUseItem】数据: RemoveCallOk=" .. tostring(removeCallOk) .. ", RemoveError=" .. tostring(removeError) .. ", RequestedRemoveCount=" .. tostring(actualUseCount))
    if not removeCallOk then
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 批量扣除调用异常，不执行道具效果")
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "道具扣除失败，请重试")
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】=== [服务端批量使用道具]完毕：扣除调用失败 ===")
        return nil
    end

    local afterCountCallOk, afterCountResult = pcall(function() -- 扣除后服务端库存查询是否成功及查询结果
        return UGCBackpackSystemV2.GetItemCountV2(PlayerPawn, itemConfig.ItemID)
    end)
    local afterInventoryCount = afterCountCallOk and math.max(0, math.floor(tonumber(afterCountResult) or 0)) or inventoryCount -- 扣除后的服务端实时库存
    local removedCount = afterCountCallOk and math.max(0, inventoryCount - afterInventoryCount) or 0 -- 服务端实际扣除数量
    local effectUseCount = math.min(actualUseCount, removedCount) -- 本次允许结算效果的实际扣除数量
    ugcprint("【CF_KHDRPC+ServerReceiveUseItem】数据: AfterCountCallOk=" .. tostring(afterCountCallOk) .. ", AfterCountResult=" .. tostring(afterCountResult) .. ", AfterInventoryCount=" .. tostring(afterInventoryCount) .. ", RemovedCount=" .. tostring(removedCount) .. ", EffectUseCount=" .. tostring(effectUseCount))
    if not afterCountCallOk or effectUseCount <= 0 then
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 无法确认服务端实际扣除数量，不执行道具效果")
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "道具扣除未确认，请检查背包")
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】=== [服务端批量使用道具]完毕：扣除未确认 ===")
        return nil
    end

    local effectSuccess = false -- 本次道具效果是否完整执行成功
    local effectCallOk, effectError = pcall(function() -- 道具效果执行是否发生Lua异常及错误信息
        if itemConfig.ExpPerItem then
            local totalExp = itemConfig.ExpPerItem * effectUseCount -- 本次批量增加的宠物经验
            UGCGameSystem.SendModeCustomEvent("ExpLevelUp", Actor, totalExp)
            ugcprint("【CF_KHDRPC+ServerReceiveUseItem】分支: 批量经验卡结算, TotalExp=" .. tostring(totalExp))
            effectSuccess = true
        elseif itemConfig.RestoreAttributes then
            local allRestoreSuccess = true -- 所有宠物状态恢复是否成功
            for _, attributeName in ipairs(itemConfig.RestoreAttributes) do -- attributeName为当前需要恢复到上限的宠物属性名
                local restoreSuccess = RestorePetStatusAndNotify(self, Actor, attributeName) -- 当前属性恢复结果
                if not restoreSuccess then
                    allRestoreSuccess = false
                end
            end
            effectSuccess = allRestoreSuccess
            ugcprint("【CF_KHDRPC+ServerReceiveUseItem】分支: 宠物状态恢复结算, AllRestoreSuccess=" .. tostring(allRestoreSuccess))
        elseif itemConfig.PerfectWorkSecondsPerItem then
            local timeStamp = TimeUtils.GetCurrentTimeSec() -- 当前服务端时间戳
            local currentExpireTime = tonumber(UGCAttributeSystem.GetGameAttributeValue(Actor, "WorkPerfectCard")) or 0 -- 当前完美打工卡到期时间
            local baseExpireTime = currentExpireTime < timeStamp and timeStamp or currentExpireTime -- 续期计算基准时间
            local addedSeconds = itemConfig.PerfectWorkSecondsPerItem * effectUseCount -- 本次批量增加的持续秒数
            local newExpireTime = baseExpireTime + addedSeconds -- 批量使用后的到期时间
            UGCAttributeSystem.SetGameAttributeValue(Actor, "WorkPerfectCard", newExpireTime)
            UGCPersistEffectSystem.AddBuffByClass(Actor, preparedBuffClass)
            effectSuccess = true
            ugcprint("【CF_KHDRPC+ServerReceiveUseItem】分支: 完美打工卡批量续期成功, AddedSeconds=" .. tostring(addedSeconds) .. ", NewExpireTime=" .. tostring(newExpireTime))
        elseif itemConfig.WorkRewardMultiplier then
            local baseGold = tonumber(UGCAttributeSystem.GetGameAttributeValue(Actor, "BaseWorkGold")) or 0 -- 宠物基础打工金币
            local baseExp = tonumber(UGCAttributeSystem.GetGameAttributeValue(Actor, "BaseWorkExp")) or 0 -- 宠物基础打工经验
            local goldRate = tonumber(UGCAttributeSystem.GetGameAttributeValue(Actor, "GoldRate")) or 1 -- 宠物金币倍率
            local expRate = tonumber(UGCAttributeSystem.GetGameAttributeValue(Actor, "ExpRate")) or 1 -- 宠物经验倍率
            local totalGold = math.floor(baseGold * goldRate * itemConfig.WorkRewardMultiplier * effectUseCount) -- 本次批量获得金币
            local totalExp = math.floor(baseExp * expRate * itemConfig.WorkRewardMultiplier * effectUseCount) -- 本次批量获得宠物经验
            local playerGold = tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "Gold")) or 0 -- 玩家当前金币
            UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "Gold", playerGold + totalGold)
            UGCGameSystem.SendModeCustomEvent("ExpLevelUp", Actor, totalExp)
            local petName = "" -- 本次扫荡收益对应的宠物名称
            if self.WarehouseData then
                for _, warehouseData in ipairs(self.WarehouseData) do
                    if warehouseData and warehouseData.PetActor == Actor then
                        petName = warehouseData.Name or ""
                        break
                    end
                end
            end
            local rewardNotifyOk, rewardNotifyError = pcall(function() -- 扫荡收益提示RPC调用保护
                UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientNotifyWorkReward", petName, totalGold, totalExp)
            end)
            effectSuccess = true
            ugcprint("【CF_KHDRPC+ServerReceiveUseItem】分支: 扫荡卡批量结算并发送收益提示, PetName=" .. tostring(petName) .. ", TotalGold=" .. tostring(totalGold) .. ", TotalExp=" .. tostring(totalExp) .. ", RewardNotifyOk=" .. tostring(rewardNotifyOk) .. ", RewardNotifyError=" .. tostring(rewardNotifyError))
        elseif itemConfig.CharmPerItem then
            local totalCharm = itemConfig.CharmPerItem * effectUseCount -- 本次批量增加的魅力值
            Actor:StatusChange(totalCharm, "CharmValue")
            effectSuccess = true
            ugcprint("【CF_KHDRPC+ServerReceiveUseItem】分支: 鲜花批量结算, TotalCharm=" .. tostring(totalCharm))
        else
            ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 道具配置没有可执行效果, Type=" .. tostring(Type))
        end
    end)
    ugcprint("【CF_KHDRPC+ServerReceiveUseItem】数据: EffectCallOk=" .. tostring(effectCallOk) .. ", EffectSuccess=" .. tostring(effectSuccess) .. ", EffectError=" .. tostring(effectError))
    if not effectCallOk or not effectSuccess then
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 道具已扣除但效果执行失败，请检查上下文日志")
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "道具效果异常，请联系管理员")
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】=== [服务端批量使用道具]完毕：效果失败 ===")
        return nil
    end
    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "成功使用" .. tostring(effectUseCount) .. "个" .. tostring(Type))
    ugcprint("【CF_KHDRPC+ServerReceiveUseItem】=== [服务端批量使用道具]完毕：成功 ===")
    return nil
end

----------------------------------------------------------------------
-- 道具/宠物相关 RPC
----------------------------------------------------------------------

--- 服务端RPC：按生产ID掉落道具到玩家位置
--- 在玩家当前位置上方80单位处生成掉落物
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerDropByProduceID(self)
    if not self:HasAuthority() then
        ugcprint("[ServerDropByProduceID] 非服务端调用，拒绝执行")
        return
    end
    local PlayerCharacter = UGCPlayerControllerSystem.GetPlayerCharacter(self)
    if not PlayerCharacter then
        ugcprint("[ServerDropByProduceID] 找不到玩家角色")
        return
    end
    local ProduceID = 1016
    local Location = PlayerCharacter:K2_GetActorLocation()
    local DropLocation = { X = Location.X, Y = Location.Y, Z = Location.Z + 80 }
    UGCItemSystemV2.StartCustomizeDrop(DropLocation, ProduceID, -1, EUGCGenerateItemEntityType.GenerateItemEntity_WrapperActor, PlayerCharacter)
end

--- 服务端RPC：在指定位置生成一只宠物Actor
--- @param self UGCPlayerController_C 玩家控制器
--- @param Path string 宠物蓝图资源路径
--- @param Location table 生成位置坐标 {X, Y, Z}
--- @param Rotation table 旋转值
--- @param Scale table 缩放值
function CF_KHDRPC.ServerRPC_CreatePet(self, Path, Location, Rotation, Scale)
    local path = UGCGameSystem.GetUGCResourcesFullPath(Path)
    local Class = UGCObjectUtility.LoadClass(path)
    UGCActorComponentUtility.SpawnActor(self, Class, Location, Rotation, Scale)
end

--- 服务端RPC：玩家加载完成后的初始化，并在 UID 确认就绪后重置本轮最终存档状态。
--- @param self UGCPlayerController_C 玩家控制器
--- @return nil 无返回值
function CF_KHDRPC.Server_SendLoad(self)
    ugcprint("【CF_KHDRPC+Server_SendLoad】=== 开始[处理玩家加载完成] ===")
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器是否具有服务端权限
    ugcprint("【CF_KHDRPC+Server_SendLoad】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
    if hasAuthority then
        ugcprint("【CF_KHDRPC+Server_SendLoad】分支: 服务端执行加载完成初始化")
        local selfPlayerKey = UGCGameSystem.GetPlayerKeyByPlayerController(self) -- 当前玩家 PlayerKey
        local playerUID = UGCGameSystem.GetUIDByPlayerController(self) -- 加载完成阶段已就绪的玩家 UID
        local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self) -- 当前玩家 Pawn
        local resetOk = ControllerExitGame.ResetPlayerArchiveSaveState(playerUID, "CF_KHDRPC.Server_SendLoad") -- UID 就绪后的本轮存档状态重置结果
        ugcprint("【CF_KHDRPC+Server_SendLoad】数据: selfPlayerKey=" .. tostring(selfPlayerKey) .. ", playerUID=" .. tostring(playerUID) .. ", PlayerPawn=" .. tostring(PlayerPawn) .. ", resetOk=" .. tostring(resetOk))
        UGCGameSystem.SendModeCustomEvent("PlayerMSEvent", selfPlayerKey)
        UGCGameSystem.SendModeCustomEvent("PlayerComeBack", selfPlayerKey)
        UGCCommoditySystem.BuyUGCCommodityResultDelegate:Add(self.OnBuyPet, self)
        if PlayerPawn then
            UGCPlayerPawnSystem.SetIsInvincible(PlayerPawn, true)
            ugcprint("【CF_KHDRPC+Server_SendLoad】分支: 玩家Pawn有效，已设置无敌")
        else
            ugcprint("【CF_KHDRPC+Server_SendLoad】分支: 玩家Pawn未就绪，跳过设置无敌并保留日志")
        end
        if resetOk then
            ugcprint("【CF_KHDRPC+Server_SendLoad】分支: 真实UID的本轮最终存档状态已重置")
        else
            ugcprint("【CF_KHDRPC+Server_SendLoad】分支: UID仍未就绪，未创建0键；后续保存失败日志将暴露该问题")
        end
        ugcprint("【CF_KHDRPC+Server_SendLoad】=== [处理玩家加载完成]完毕：成功 ===")
    else
        ugcprint("【CF_KHDRPC+Server_SendLoad】分支: 客户端不执行服务端加载完成逻辑")
        ugcprint("【CF_KHDRPC+Server_SendLoad】=== [处理玩家加载完成]完毕：非服务端 ===")
    end
end

--- 服务端RPC：从宠物池随机抽取并购买宠物
--- 限购检查 → 金币校验 → 随机选取未拥有宠物 → 扣除金币 → 生成宠物 → 持久化限购标记
--- @param self UGCPlayerController_C 玩家控制器
--- @param RowName string 宠物池表名（DJCWD低价格 / ZJCWD中价格 / GJCWD高价格）
--- @param Price number 购买价格
--- 收集玩家已经拥有的宠物路径和旧版本运行时ID。
---@param Controller userdata 玩家控制器。
---@return table 已拥有宠物唯一键集合。
local function BuildOwnedPetKeys(Controller)
    local ownedPetKeys = {} -- 宠物路径或旧版本ID到true的集合。
    local ownedPetIds = Controller._ownedPetIds or {} -- 兼容当前会话缓存中的旧版本ID。
    for _, ownedId in ipairs(ownedPetIds) do
        ownedPetKeys["id:" .. tostring(ownedId)] = true
    end
    if Controller.PetDataStrct then
        for index = 1, #Controller.PetDataStrct do
            local petData = Controller.PetDataStrct[index] -- 已恢复宠物的持久化记录。
            local petPath = petData and petData.Path or nil -- 已恢复宠物蓝图路径。
            if petPath and petPath ~= "" then
                ownedPetKeys["path:" .. tostring(petPath)] = true
            end
        end
    end
    if Controller.PetDataArr then
        for index = 1, #Controller.PetDataArr do
            local petActor = Controller.PetDataArr[index] -- 已恢复宠物Actor。
            local petPath = petActor and petActor.PetPath or nil -- 已恢复宠物Actor蓝图路径。
            if petPath and petPath ~= "" then
                ownedPetKeys["path:" .. tostring(petPath)] = true
            end
        end
    end
    if Controller.WarehouseData then
        for _, warehouseData in ipairs(Controller.WarehouseData) do
            local petActor = warehouseData and warehouseData.PetActor or nil -- 仓库记录中的宠物Actor。
            local petPath = petActor and petActor.PetPath or nil -- 仓库宠物蓝图路径。
            if petPath and petPath ~= "" then
                ownedPetKeys["path:" .. tostring(petPath)] = true
            end
        end
    end
    ugcprint("【CF_KHDRPC+BuildOwnedPetKeys】数据: Controller=" .. tostring(Controller) .. ", OwnedPetKeyCount=" .. tostring(#ownedPetIds) .. ")")
    return ownedPetKeys
end

--- 服务端按所有宠物统一池随机购买，过滤已拥有宠物。
---@param self UGCPlayerController_C 玩家控制器。
---@param RowName string 请求的宠物蛋类型。
---@return nil 无返回值。
function CF_KHDRPC.ServerRPC_BuyPetFromPool(self, RowName)
    ugcprint("【CF_KHDRPC+ServerRPC_BuyPetFromPool】入口: self=" .. tostring(self) .. ", RowName=" .. tostring(RowName))
    if not self then
        ugcprint("【CF_KHDRPC+ServerRPC_BuyPetFromPool】错误: self为空，拒绝购买")
        return
    end
    local hasAuthority = self:HasAuthority() -- 当前RPC是否在服务端执行。
    ugcprint("【CF_KHDRPC+ServerRPC_BuyPetFromPool】端侧: HasAuthority=" .. tostring(hasAuthority))
    if not hasAuthority then
        ugcprint("【CF_KHDRPC+ServerRPC_BuyPetFromPool】错误: 客户端调用服务端RPC，拒绝执行")
        return
    end
    local validPetEggRows = { DJCWD = true, ZJCWD = true, GJCWD = true, CSCWD = true } -- 允许购买的金币宠物蛋行名白名单。
    if not validPetEggRows[RowName] then
        ugcprint("【CF_KHDRPC+ServerRPC_BuyPetFromPool】错误: 宠物蛋行名不在白名单，拒绝购买, RowName=" .. tostring(RowName))
        return
    end
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
    if not PlayerPawn then
        ugcprint("【CF_KHDRPC+ServerRPC_BuyPetFromPool】错误: 无法获取PlayerPawn，拒绝购买")
        return
    end

    local coinShopPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Data/Table/Customized/CoinShop.CoinShop') -- 服务端价格表路径。
    local priceReadOk, coinShopRowData = pcall(function()
        return UGCGameSystem.GetTableDataByRowName(coinShopPath, RowName)
    end)
    ugcprint("【CF_KHDRPC+ServerRPC_BuyPetFromPool】价格读取: ok=" .. tostring(priceReadOk) .. ", rowData=" .. tostring(coinShopRowData))
    if not priceReadOk or not coinShopRowData then
        ugcprint("【CF_KHDRPC+ServerRPC_BuyPetFromPool】错误: CoinShop行读取失败，拒绝购买, RowName=" .. tostring(RowName))
        return
    end
    local serverPrice = tonumber(coinShopRowData.Price) -- 服务端从CoinShop读取的权威单价。
    if not serverPrice or serverPrice <= 0 then
        ugcprint("【CF_KHDRPC+ServerRPC_BuyPetFromPool】错误: CoinShop价格无效，拒绝购买, Price=" .. tostring(coinShopRowData.Price))
        return
    end
    ugcprint("【CF_KHDRPC+ServerRPC_BuyPetFromPool】价格校验通过: ServerPrice=" .. tostring(serverPrice))

    -- 限购检查（DJCWD / ZJCWD）
    if RowName == "DJCWD" or RowName == "ZJCWD" then
        local purchaseFlags = self.CoinShop and self.CoinShop.DJJYK or 0
        local targetFlag = (RowName == "DJCWD") and 1 or 2
        if purchaseFlags % (targetFlag * 2) >= targetFlag then
            ugcprint("【CF_KHDRPC+ServerRPC_BuyPetFromPool】" .. tostring(RowName) .. " 已购买过，拒绝重复购买")
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "该商品已售罄")
            return
        end
    end

    local currentGold = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "Gold") or 0
    if currentGold < serverPrice then
        ugcprint("【CF_KHDRPC+ServerRPC_BuyPetFromPool】分支: 金币不足, CurrentGold=" .. tostring(currentGold) .. ", ServerPrice=" .. tostring(serverPrice))
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "金币不足")
        return
    end

    local petPoolTableName = (RowName == "CSCWD") and "CSCWD" or "GJCWD" -- 低级、中级和高级金币蛋统一使用高级池，仓鼠蛋保留独立宠物池。
    ugcprint("【CF_KHDRPC+ServerRPC_BuyPetFromPool】数据: RequestedPool=" .. tostring(RowName) .. ", SelectionPool=" .. tostring(petPoolTableName))
    local petPoolTablePath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Data/Table/Customized/PetPool/' .. petPoolTableName .. '.' .. petPoolTableName)
    local rowCount = UGCGameSystem.GetTableCount(petPoolTablePath) or 0
    if rowCount <= 0 then
        return
    end

    self._ownedPetIds = self._ownedPetIds or {} -- 当前会话兼容缓存，不作为持久化去重依据。
    local ownedPetKeys = BuildOwnedPetKeys(self) -- 从已恢复宠物记录重建跨登录去重集合。
    local availablePets = {}
    for i = 1, rowCount do
        local rowData = UGCGameSystem.GetTableDataByRowName(petPoolTablePath, i)
        if rowData and rowData.Id then
            local petPathKey = rowData.PetPath and "path:" .. tostring(rowData.PetPath) or nil -- 当前宠物路径唯一键。
            local petIdKey = "id:" .. tostring(rowData.Id) -- 当前宠物ID兼容唯一键。
            local owned = (petPathKey and ownedPetKeys[petPathKey]) or ownedPetKeys[petIdKey] -- 路径优先、ID兼容的已拥有判断。
            if not owned then
                table.insert(availablePets, rowData)
                ugcprint("【CF_KHDRPC+ServerRPC_BuyPetFromPool】分支: 宠物可抽取, Id=" .. tostring(rowData.Id) .. ", PetPath=" .. tostring(rowData.PetPath))
            else
                ugcprint("【CF_KHDRPC+ServerRPC_BuyPetFromPool】分支: 宠物已拥有，跳过, Id=" .. tostring(rowData.Id) .. ", PetPath=" .. tostring(rowData.PetPath))
            end
        end
    end
    if #availablePets <= 0 then
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "这个宠物蛋中所有已拥有")
        return
    end

    math.randomseed(UGCGameSystem.GetServerTimeSec())
    local randomIndex = math.random(1, #availablePets)
    local selectedPet = availablePets[randomIndex]

    local petPath = selectedPet.PetPath or ""
    local iconTexture = selectedPet.Texture
    local petName = selectedPet.Name or ""
    local modelName = selectedPet.ModelName or ""
    local charmValue = 0
    if RowName == "DJCWD" then
        charmValue = 15
    elseif RowName == "ZJCWD" then
        charmValue = 25
    elseif RowName == "GJCWD" then
        charmValue = 35
    end

    local PlayerState = UGCGameSystem.GetPlayerStateByPlayerController(self)
    if not PlayerState then
        return
    end
    local spawnedPetActor = PlayerState:SpawnPet(petPath, { X = 0, Y = 0, Z = 0 }, { X = 1.0, Y = 1.0, Z = 1.0 }, petName, iconTexture, charmValue, modelName) -- 本次购买生成的宠物Actor。
    if not spawnedPetActor then
        ugcprint("【CF_KHDRPC+ServerRPC_BuyPetFromPool】错误: 宠物生成失败，未扣除金币, PetPath=" .. tostring(petPath))
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "宠物生成失败，请稍后重试")
        return
    end

    local newGold = currentGold - serverPrice -- 宠物生成成功后的扣款结果。
    UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "Gold", newGold)

    table.insert(self._ownedPetIds, selectedPet.Id)
    if selectedPet.PetPath and selectedPet.PetPath ~= "" then
        ownedPetKeys["path:" .. tostring(selectedPet.PetPath)] = true
    end
    ownedPetKeys["id:" .. tostring(selectedPet.Id)] = true

    -- 限购持久化
    if RowName == "DJCWD" then
        self.CoinShop.DJJYK = (self.CoinShop.DJJYK or 0) + 1
    elseif RowName == "ZJCWD" then
        self.CoinShop.DJJYK = (self.CoinShop.DJJYK or 0) + 2
    end
    local currentFlags = self.CoinShop and self.CoinShop.DJJYK or 0
    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientSyncPetEggPurchaseFlags", currentFlags)

    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientOpenChongWuChouQu", modelName, petName)
end

local function RestoreMovementBeforeTutorialTeleport(self)
    if not self then
        return
    end

    ugcprint("【CF_KHDRPC+RestoreMovementBeforeTutorialTeleport】恢复传送前玩家移动状态")
    pcall(function() self:SetIgnoreLookInput(false) end)
    self:SetIgnoreMoveInput(false)
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
    if PlayerPawn and PlayerPawn.CharacterMovement then
        PlayerPawn.CharacterMovement:SetMovementMode(1)
        PlayerPawn.CharacterMovement.GravityScale = 1
        PlayerPawn.CharacterMovement.bOrientRotationToMovement = true
        ugcprint("【CF_KHDRPC+RestoreMovementBeforeTutorialTeleport】已恢复MovementMode=1和移动组件")
    elseif PlayerPawn then
        ugcprint("【CF_KHDRPC+RestoreMovementBeforeTutorialTeleport】CharacterMovement为空，仅恢复输入")
    else
        ugcprint("【CF_KHDRPC+RestoreMovementBeforeTutorialTeleport】PlayerPawn为空，仅恢复输入")
    end
end

-- 传送前清理所有护理/娱乐/打工状态，避免宠物和玩家动作残留在原区域。
local function ResetPetsAndCareStateForMapTeleport(self)
    if not self or not self:HasAuthority() then
        return
    end

    ClearAreaCareTimer(self, "地图传送前清理区域护理")
    local activeCareType = self.CurrentAreaCareType
    if activeCareType == "Play" then
        local stopRPC = GetAreaRideStopRPC(self.CurrentAreaRideType)
        if stopRPC and CF_KHDRPC[stopRPC] then
            pcall(function() CF_KHDRPC[stopRPC](self) end)
        end
    end
    if activeCareType == "Feed" then
        local workArea = self.WorkArea -- 当前玩家对应的用餐区Actor
        local usedNum = workArea and tonumber(workArea.UsedNum) or 0 -- 传送前用餐区已占用座位数
        if workArea and usedNum > 0 then
            workArea.UsedNum = usedNum - 1
            ugcprint("【CF_KHDRPC+ResetPetsAndCareStateForMapTeleport】分支: 传送中断喂食，已释放用餐区座位, UsedNum=" .. tostring(workArea.UsedNum))
        else
            ugcprint("【CF_KHDRPC+ResetPetsAndCareStateForMapTeleport】分支: 传送中断喂食时无可释放座位, WorkArea=" .. tostring(workArea) .. ", UsedNum=" .. tostring(usedNum))
        end
    end
    self.CurrentAreaCareType = nil
    self.CurrentAreaRideType = nil

    if self.ClearCurrentCareSkill then
        pcall(function() self:ClearCurrentCareSkill() end)
    end
    if self.ActiveCareZoneCounts then
        for careType in pairs(self.ActiveCareZoneCounts) do
            self.ActiveCareZoneCounts[careType] = 0
        end
    end
    self.LastEnteredCareZone = nil

    local workingPet = self.CurrentWorkingPetActor -- 当前正在打工的宠物Actor
    local areaCarePet = self._AreaCarePetActor -- 当前区域护理绑定的宠物Actor
    local keptWorkingPet = false -- 是否保留当前打工宠物及控制器引用
    local resetPets = {}
    local function resetPet(petActor)
        if not petActor or resetPets[petActor] then
            return
        end
        resetPets[petActor] = true
        local resetOk, resetError = pcall(function()
            local behavior = tonumber(UGCAttributeSystem.GetGameAttributeValue(petActor, "Behavior")) or 0
                        -- Behavior=1 跟随，Behavior=2 仓库，Behavior=3 打工。
            -- 仓库和打工宠物都不参与传送清理；打工宠物即使出现在选中宠物或护理缓存中，也不能被带走。
            if behavior == 2 then
                ugcprint("【CF_KHDRPC+ResetPetsAndCareStateForMapTeleport】分支: 跳过仓库宠物，不触发传送清理, Behavior=2, Pet=" .. tostring(petActor))
                return
            end
            local isWorkingPet = petActor.IsWorking == true or behavior == 3
            if isWorkingPet then
                if petActor == workingPet then
                    keptWorkingPet = true
                end
                ugcprint("【CF_KHDRPC+ResetPetsAndCareStateForMapTeleport】分支: 跳过打工宠物，不结束打工/不改Behavior, Behavior=" .. tostring(behavior) .. ", Pet=" .. tostring(petActor))
                return
            end
            -- Behavior=1（跟随）和 Behavior=2（仓库）不处理：跟随宠物继续跟随玩家传送。
            if behavior == 4 or behavior == 5 or behavior == 6 then
                UGCAttributeSystem.SetGameAttributeValue(petActor, "WorkCount", 0)
                UGCAttributeSystem.SetGameAttributeValue(petActor, "WorkYou", 0)
                UGCAttributeSystem.SetGameAttributeValue(petActor, "Behavior", 2)
            end
        end)
        if not resetOk then
            ugcprint("【CF_KHDRPC+ResetPetsAndCareStateForMapTeleport】宠物状态清理失败: " .. tostring(resetError))
        end
    end

    if self.PetDataArr then
        for _, petActor in pairs(self.PetDataArr) do
            resetPet(petActor)
        end
    end
    resetPet(areaCarePet)
    resetPet(workingPet)
    resetPet(self._currentPetActor)
    self._AreaCarePetActor = nil
    if self.PetStateUI then
        resetPet(self.PetStateUI.PetActor)
    end
        -- 只有本次没有保留打工宠物时才清空控制器中的打工引用。
    if self.ClearCurrentWorkingPet and not keptWorkingPet then
        self:ClearCurrentWorkingPet()
        elseif keptWorkingPet then
        ugcprint("【CF_KHDRPC+ResetPetsAndCareStateForMapTeleport】分支: 保留当前打工宠物引用，不随玩家传送")
    end
end

--- 服务端执行新手引导区域传送，并按PlayerId添加多人分散偏移。
--- @param self UGCPlayerController_C 玩家控制器
--- @param areaName string 目标区域名称，支持Feed、Clean、Play、Work
--- @return boolean teleported 是否完成传送调用
function CF_KHDRPC.ServerRPC_TutorialTeleport(self, areaName)
    ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】=== 开始[新手引导区域传送] ===")
    ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】数据: self=" .. tostring(self) .. ", areaName=" .. tostring(areaName))
    if not self then
        ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】错误: self为空，无法执行传送")
        return false
    end

    local authorityOk, hasAuthority = pcall(function() -- 读取当前RPC端侧权限
        return self:HasAuthority()
    end)
    ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】数据: authorityOk=" .. tostring(authorityOk) .. ", HasAuthority=" .. tostring(hasAuthority))
    if not authorityOk then
        ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】错误: HasAuthority读取失败，拒绝传送")
        return false
    elseif hasAuthority then
        ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】分支: 服务端执行传送逻辑")
    else
        ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】分支: 异常客户端端侧，禁止执行服务端传送API")
        return false
    end

    local targetPosition = TUTORIAL_TELEPORT_POSITIONS[areaName] -- 当前区域基础坐标
    if not targetPosition then
        ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】错误: 未知目标区域，areaName=" .. tostring(areaName))
        return false
    end

    RestoreMovementBeforeTutorialTeleport(self)
    ResetPetsAndCareStateForMapTeleport(self)
    local offsetX, offsetY, playerId, slotIndex = GetTutorialTeleportOffset(self) -- 当前玩家多人分散偏移
    local targetX = targetPosition.X + offsetX -- 加偏移后的X坐标
    local targetY = targetPosition.Y + offsetY -- 加偏移后的Y坐标
    local targetZ = targetPosition.Z -- Z坐标保持策划提供的区域高度
    local teleportOk, teleportError = pcall(function() -- 服务端官方传送API保护
        UGCPlayerControllerSystem.TeleportTo(self, targetX, targetY, targetZ)
    end)
    ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】数据: areaName=" .. tostring(areaName) .. ", playerId=" .. tostring(playerId) .. ", slotIndex=" .. tostring(slotIndex) .. ", targetX=" .. tostring(targetX) .. ", targetY=" .. tostring(targetY) .. ", targetZ=" .. tostring(targetZ) .. ", teleportOk=" .. tostring(teleportOk) .. ", teleportError=" .. tostring(teleportError))
    if not teleportOk then
        ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】错误: UGCPlayerControllerSystem.TeleportTo调用失败")
        return false
    end
    local clientRestoreOk, clientRestoreError = pcall(function()
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientRestoreMovementAfterTutorialTeleport")
    end)
    ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】客户端移动状态恢复RPC: ok=" .. tostring(clientRestoreOk) .. ", error=" .. tostring(clientRestoreError))
    ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】=== [新手引导区域传送]完毕：成功 ===")
    return true
end

--- 服务端RPC：首次领养宠物（从DJCWD低级宠物池免费随机抽取一只）
--- 客户端点击FirstAdoptPet的Button_39时调用 → 免费抽宠 → 设置FirstAdoptPet=false → 立即存档 → 通知客户端打开抽取UI
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_FirstAdoptPet(self)
    ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】=== 开始[首次领养宠物] === self:", self, "HasAuthority:", self:HasAuthority())
    if not self:HasAuthority() then
        ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】非服务端调用，跳过执行")
        ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】=== [首次领养宠物]完毕(非服务端) ===")
        return
    end
    ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】服务端开始处理首次领养")

    -- 使用DJCWD（低级宠物蛋）宠物池
    local petPoolTablePath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Data/Table/Customized/PetPool/DJCWD.DJCWD')
    if not petPoolTablePath then
        ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】错误: 宠物池表路径无效")
        return
    end
    local rowCount = UGCGameSystem.GetTableCount(petPoolTablePath) or 0
    if rowCount <= 0 then
        ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】错误: 宠物池为空")
        return
    end

    -- 收集可用宠物（首次领养也跳过已拥有宠物，避免重复）
    self._ownedPetIds = self._ownedPetIds or {}
    local availablePets = {}
    for i = 1, rowCount do
        local rowData = UGCGameSystem.GetTableDataByRowName(petPoolTablePath, i)
        if rowData and rowData.Id then
            local owned = false
            for _, ownedId in ipairs(self._ownedPetIds) do
                if ownedId == rowData.Id then
                    owned = true
                    ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】Id=" .. tostring(rowData.Id) .. " 已拥有，跳过")
                    break
                end
            end
            if not owned then
                table.insert(availablePets, rowData)
                ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】Id=" .. tostring(rowData.Id) .. " 可用")
            end
        end
    end
    if #availablePets <= 0 then
        ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】所有宠物已拥有")
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "所有宠物已拥有")
        ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】=== [首次领养宠物]完毕(无可领养宠物) ===")
        return
    end

    -- 随机选取一只宠物
    math.randomseed(UGCGameSystem.GetServerTimeSec())
    local randomIndex = math.random(1, #availablePets)
    local selectedPet = availablePets[randomIndex]
    ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】选中宠物: Id=" .. tostring(selectedPet.Id) .. ", Name=" .. tostring(selectedPet.Name))

    local petPath = selectedPet.PetPath or ""
    local iconTexture = selectedPet.Texture or ""
    local petName = selectedPet.Name or ""
    local modelName = selectedPet.ModelName or ""
    -- 低级宠物(DJCWD)魅力值15
    local charmValue = 15

    -- 通过PlayerState生成宠物
    local PlayerState = UGCGameSystem.GetPlayerStateByPlayerController(self)
    if not PlayerState then
        ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】错误: 无法获取PlayerState")
        return
    end
    PlayerState:SpawnPet(petPath, { X = 0, Y = 0, Z = 0 }, { X = 1.0, Y = 1.0, Z = 1.0 }, petName, iconTexture, charmValue, modelName)
    ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】宠物已生成: Path=" .. tostring(petPath) .. ", Name=" .. tostring(petName))

    -- 将Id加入已拥有列表
    table.insert(self._ownedPetIds, selectedPet.Id)
    ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】已拥有宠物数=" .. tostring(#self._ownedPetIds))

    -- 设置FirstAdoptPet=false并立即存档
    self.FirstAdoptPet = false
    local playerUID = UGCGameSystem.GetUIDByPlayerController(self)
    if playerUID then
        local PlayerData = UGCPlayerStateSystem.GetPlayerArchiveData(playerUID)
        if PlayerData then
            PlayerData["FirstAdoptPet"] = false
            local bSave = UGCPlayerStateSystem.SavePlayerArchiveData(playerUID, PlayerData)
            ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】FirstAdoptPet存档结果=" .. tostring(bSave))
        else
            ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】警告: 存档数据为空，跳过立即存档")
        end
    end
    ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】FirstAdoptPet已设为false")

    -- 通知客户端打开抽取UI
    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientOpenChongWuChouQu", modelName, petName)
    ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】已通知客户端打开抽取UI, modelName=" .. tostring(modelName) .. ", petName=" .. tostring(petName))

    ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】=== [首次领养宠物]完毕：成功 ===")
end

--- 服务端RPC：从金币商城购买物品
--- 金币校验 → 扣除金币 → 添加物品到背包
--- @param self UGCPlayerController_C 玩家控制器
--- @param ItemID number 物品ID
--- @param Count number 购买数量
--- @param TotalPrice number 总价
function CF_KHDRPC.ServerRPC_BuyItemFromCoinShop(self, ItemID, Count, TotalPrice)
    ugcprint("【CF_KHDRPC+ServerRPC_BuyItemFromCoinShop】ItemID=" .. tostring(ItemID) .. ", Count=" .. tostring(Count) .. ", TotalPrice=" .. tostring(TotalPrice))
    if not self:HasAuthority() then
        return
    end
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
    if not PlayerPawn then
        return
    end
    local currentGold = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "Gold") or 0
    if currentGold < TotalPrice then
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "金币不足")
        return
    end
    local newGold = currentGold - TotalPrice
    UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "Gold", newGold)
    pcall(UGCBackpackSystemV2.AddItemV2, PlayerPawn, ItemID, Count)
end

----------------------------------------------------------------------
-- 护理技能 RPC
----------------------------------------------------------------------

--- 服务端RPC：应用高级护理（付费技能恢复）
--- @param self UGCPlayerController_C 玩家控制器
--- @param careType string 护理类型
--- @param targetActor AActor 目标宠物Actor
--- @return boolean 是否成功应用
function CF_KHDRPC.ServerRPC_ApplyAdvancedCare(self, careType, targetActor)
    if not self:HasAuthority() then
        return false
    end
    local config = PaidCareSkillHelper.GetAdvancedCareConfig(careType)
    if not config then
        ugcprint("[ServerRPC_ApplyAdvancedCare] invalid care type: " .. tostring(careType))
        return false
    end
    local playerPawn = GetCareZonePlayerPawn(self)
    if not playerPawn then
        ugcprint("[ServerRPC_ApplyAdvancedCare] missing player pawn")
        return false
    end
    return PaidCareSkillHelper.TryApplyPaidRecoveryForTarget(playerPawn, targetActor, config)
end

--- 服务端RPC：应用基础护理（免费基础恢复）
--- @param self UGCPlayerController_C 玩家控制器
--- @param careType string 护理类型
--- @param targetActor AActor 目标宠物Actor
--- @return boolean 是否成功应用
function CF_KHDRPC.ServerRPC_ApplyBasicCare(self, careType, targetActor)
    if not self:HasAuthority() then
        return false
    end
    local config = PaidCareSkillHelper.GetBasicCareConfig(careType)
    if not config then
        ugcprint("[ServerRPC_ApplyBasicCare] invalid care type: " .. tostring(careType))
        return false
    end
    return PaidCareSkillHelper.TryApplyBasicCareForTarget(targetActor, config)
end

----------------------------------------------------------------------
-- 打工奖励 RPC
----------------------------------------------------------------------

--- 服务端RPC：领取每日打工奖励（打工次数≥10时，领取500金币+1完美打工卡）
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_ClaimDayWorkReward(self)
    if not self:HasAuthority() then
        return
    end
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
    if not PlayerPawn then
        return
    end
    local DaylityWorkCount = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "DaylityWorkCount") or 0
    DaylityWorkCount = math.floor(DaylityWorkCount)
    if DaylityWorkCount >= 9999999 then
        return
    end
    if DaylityWorkCount < 10 then
        return
    end
    UGCAttributeSystem.AddGameAttributeValue(PlayerPawn, "Gold", 500)
    UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310012, 1)
    UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "DaylityWorkCount", 9999999)
end

--- 服务端RPC：领取完美打工奖励（完美打工次数≥5时，领取500金币+1完美打工卡）
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_ClaimPerfectWorkReward(self)
    if not self:HasAuthority() then
        return
    end
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
    if not PlayerPawn then
        return
    end
    local DaylityPerfectWorkCount = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "DaylityPerfectWorkCount") or 0
    DaylityPerfectWorkCount = math.floor(DaylityPerfectWorkCount)
    if DaylityPerfectWorkCount >= 9999999 then
        return
    end
    if DaylityPerfectWorkCount < 5 then
        return
    end
    UGCAttributeSystem.AddGameAttributeValue(PlayerPawn, "Gold", 500)
    UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310012, 1)
    UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "DaylityPerfectWorkCount", 9999999)
end

--- 服务端RPC：重置每日打工计数（跨天时自动归零）
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_ResetDailyWorkCount(self)
    if not self:HasAuthority() then
        return
    end
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
    if not PlayerPawn then
        return
    end
    local lastResetValue = tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "DaylityResetDate")) or 0 -- 存档中的上次每日任务刷新时间。
    local lastResetTimestamp = lastResetValue -- 兼容新版本保存的服务器时间戳。
    if lastResetTimestamp > 0 and lastResetTimestamp < 1000000000 then
        lastResetTimestamp = math.floor(lastResetTimestamp) * 86400 -- 旧版本保存的是UTC天数，转换为当天零点时间戳。
    end
    local currentTimestamp = TimeUtils.GetCurrentTimeSec() -- 当前服务器时间戳。
    local elapsedSeconds = currentTimestamp - lastResetTimestamp -- 距离上次每日任务刷新的服务器时间差。
    local shouldReset = lastResetTimestamp <= 0 or elapsedSeconds >= 86400 -- 首次进入或满24小时才允许刷新。
    ugcprint("【CF_KHDRPC+ServerRPC_ResetDailyWorkCount】数据: LastResetTimestamp=" .. tostring(lastResetTimestamp) .. ", CurrentTimestamp=" .. tostring(currentTimestamp) .. ", ElapsedSeconds=" .. tostring(elapsedSeconds) .. ", ShouldReset=" .. tostring(shouldReset))
    if not shouldReset then
        ugcprint("【CF_KHDRPC+ServerRPC_ResetDailyWorkCount】分支: 距离上次刷新未满24小时，拒绝重复刷新")
        return
    end
    UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "DaylityWorkCount", 0)
    UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "DaylityPerfectWorkCount", 0)
    UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "DaylityResetDate", currentTimestamp)
    ugcprint("【CF_KHDRPC+ServerRPC_ResetDailyWorkCount】分支: 每日任务已重置并写入服务器时间戳=" .. tostring(currentTimestamp))
end

----------------------------------------------------------------------
-- 宠物生成 RPC
----------------------------------------------------------------------

--- 服务端：生成宠物并设置归属Owner
--- @param self UGCPlayerController_C 玩家控制器
--- @param Path string 宠物蓝图资源路径
--- @param Location table 生成位置
--- @param Rotation table 旋转值
--- @param Scale table 缩放值
--- @return AActor 生成的宠物Actor
function CF_KHDRPC.SpawnPet(self, Path, Location, Rotation, Scale)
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

--- 服务端RPC：通过PlayerState生成宠物（带名字和纹理）
--- @param self UGCPlayerController_C 玩家控制器
--- @param Path string 宠物蓝图资源路径
--- @param Rotation table 旋转值
--- @param Scale table 缩放值
--- @param Name string 宠物名称
--- @param Texture string 纹理路径
function CF_KHDRPC.SpawnPetRPC(self, Path, Rotation, Scale, Name, Texture)
    local playerState = UGCGameSystem.GetPlayerStateByPlayerController(self)
    playerState:SpawnPet(Path, Rotation, Scale, Name, Texture)
end

----------------------------------------------------------------------
-- 金币/道具操作 RPC
----------------------------------------------------------------------

--- 服务端：金币变动回调，同步到排行榜并广播称号更新
--- @param self UGCPlayerController_C 玩家控制器
--- @param DeltaGold number 金币变动量
function CF_KHDRPC.OnGoldChanged(self, DeltaGold)
    if not self:HasAuthority() or not DeltaGold or DeltaGold <= 0 then
        return
    end
    local GlobalActor = GetGlobalActor()
    if not GlobalActor then
        ugcprint("[OnGoldChanged] 排行榜管理器未加载，跳过同步")
        return
    end
    local UID = UGCGameSystem.GetUIDByPlayerController(self)
    local Score = DeltaGold
    local RankIDs = RankExclusiveTitle.LeaderboardRankIDs
    local goldRankIDs = { RankIDs.Daily, RankIDs.Weekly, RankIDs.Monthly }
    for _, RankID in ipairs(goldRankIDs) do
        GlobalActor:UpdateScore(self, UID, RankID, Score, true)
    end
    local TargetUID = UID
    UGCGameSystem.SetTimer(self, function()
        local ExclusiveTitleText = BuildExclusiveTitleTextByUID(GlobalActor, TargetUID)
        BroadcastExclusiveTitleTextToClients(TargetUID, ExclusiveTitleText)
    end, 1.0, false)
    self:CheckPlayerRankingFirstPlace()
end

--- 服务端：仓库选择宠物回调，更新UI显示数据并同步3D预览
--- @param self UGCPlayerController_C 玩家控制器
--- @param Index number 仓库数据索引
--- @param PetStateUI table 宠物状态UI对象
function CF_KHDRPC.OnItemSelected(self, Index, PetStateUI)
    -- nil保护：检查 WarehouseData[Index] 和 PetActor 是否有效
    if not self.WarehouseData or not self.WarehouseData[Index] or not self.WarehouseData[Index].PetActor then
        ugcprint(string.format("【CF_KHDRPC+OnItemSelected】警告: WarehouseData[%s] 或 PetActor 无效, 跳过选中", tostring(Index)))
        if self.PetStateUI then
            self.PetStateUI.PetActor = nil
            self.PetStateUI.Name = "（空）"
        end
        return
    end

    local UIPet = self.WarehouseData[Index].PetActor
    self._currentPetActor = UIPet
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
    local PetNameCount = UGCAttributeSystem.GetGameAttributeValue(UIPet, "NameCount") or 0
    local PlayerNameCount = PlayerPawn and (UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "NameCount") or 0) or 0
    local CanChangeName = PetNameCount > 0 or PlayerNameCount > 0
    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientUpdateCanChangeName", CanChangeName)

    if not self.PetStateUI then
        return
    end

    self.PetStateUI.Name = self.WarehouseData[Index].Name or ""
    self.PetStateUI.TexturePath = self.WarehouseData[Index].TexturePath or "TuPian/TouMingDi.TouMingDi"
    self.PetStateUI.PetActor = self.WarehouseData[Index].PetActor
    if self.PetStateUI.PetActor then
        UGCEventSystem:SendEvent("RecalculateWorkRates", self.PetStateUI.PetActor)
    else
        return
    end

    self.PetStateUI.Level = UGCAttributeSystem.GetGameAttributeValue(self.PetStateUI.PetActor, "Level") or 0
    self.PetStateUI.HP = UGCAttributeSystem.GetGameAttributeValue(self.PetStateUI.PetActor, "HP") or 0
    self.PetStateUI.Exp = UGCAttributeSystem.GetGameAttributeValue(self.PetStateUI.PetActor, "Experience") or 0
    self.PetStateUI.Size = UGCAttributeSystem.GetGameAttributeValue(self.PetStateUI.PetActor, "Size") or 0
    self.PetStateUI.Hunger = UGCAttributeSystem.GetGameAttributeValue(self.PetStateUI.PetActor, "Hunger") or 0
    self.PetStateUI.Mood = UGCAttributeSystem.GetGameAttributeValue(self.PetStateUI.PetActor, "Mood") or 0
    self.PetStateUI.Clean = UGCAttributeSystem.GetGameAttributeValue(self.PetStateUI.PetActor, "Cleanliness") or 0
    self.PetStateUI.Behavior = UGCAttributeSystem.GetGameAttributeValue(self.PetStateUI.PetActor, "Behavior") or 0
    self.PetStateUI.ExpMax = UGCAttributeSystem.GetGameAttributeValue(self.PetStateUI.PetActor, "ExpMax") or 0

    local ui3dName = self.WarehouseData[Index].UI3D
    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientUpdateUI3D", ui3dName)
end

----------------------------------------------------------------------
-- 仓库/打工/地图 RPC
----------------------------------------------------------------------

--- 服务端：管理宠物仓库行为（收入/放出/终止打工）
--- @param self UGCPlayerController_C 玩家控制器
--- @param behavior number 1=收入仓库 / 2=放出 / 3=终止打工
--- @param actor AActor 目标宠物Actor
function CF_KHDRPC.Warehouse(self, behavior, actor)
    ugcprint("【CF_KHDRPC+Warehouse】=== 开始管理宠物仓库行为 ===")
    ugcprint("【CF_KHDRPC+Warehouse】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", behavior=" .. tostring(behavior) .. ", actor=" .. tostring(actor))
    if self:HasAuthority() then
        if not actor then
            ugcprint("【CF_KHDRPC+Warehouse】错误: actor为空，无法处理仓库行为")
        elseif behavior == 1 then
            ugcprint("【CF_KHDRPC+Warehouse】分支: 收入仓库")
            UGCAttributeSystem.SetGameAttributeValue(actor, "Behavior", 2)
            local TeleportLocation = { X = 22058.283203, Y = 34191.171875, Z = -812.594116 }
            actor:K2_SetActorLocation(TeleportLocation, false, false, false)
        elseif behavior == 2 then
            ugcprint("【CF_KHDRPC+Warehouse】分支: 放出宠物")
            UGCAttributeSystem.SetGameAttributeValue(actor, "Behavior", 1)
            local PlayerCharacter = UGCPlayerControllerSystem.GetPlayerCharacter(self)
            local TeleportLocation = nil
            if PlayerCharacter then
                TeleportLocation = PlayerCharacter:K2_GetActorLocation()
                actor:K2_SetActorLocation(TeleportLocation)
                ugcprint("【CF_KHDRPC+Warehouse】数据: 宠物放出位置=" .. tostring(TeleportLocation))
            else
                ugcprint("【CF_KHDRPC+Warehouse】错误: PlayerCharacter为空，无法放出宠物")
            end
            if TeleportLocation then
                local petName = ""
                if self.WarehouseData then
                    for _, data in ipairs(self.WarehouseData) do
                        if data.PetActor == actor then
                            petName = data.Name or ""
                            break
                        end
                    end
                end
                local bIsWorking = (UGCAttributeSystem.GetGameAttributeValue(actor, "Behavior") or 1) == 3
                local allPCs = UGCGameSystem.GetAllPlayerController()
                ugcprint("【CF_KHDRPC+Warehouse】数据: petName=" .. tostring(petName) .. ", bIsWorking=" .. tostring(bIsWorking) .. ", allPCs=" .. tostring(allPCs))
                if allPCs then
                    for _, pc in ipairs(allPCs) do
                        if pc and pc ~= self then
                            local pawn = UGCGameSystem.GetPlayerPawnByPlayerController(pc)
                            if pawn then
                                local playerLoc = pawn:K2_GetActorLocation()
                                local diff = { X = playerLoc.X - TeleportLocation.X, Y = playerLoc.Y - TeleportLocation.Y, Z = playerLoc.Z - TeleportLocation.Z }
                                local dist = math.sqrt(diff.X * diff.X + diff.Y * diff.Y + diff.Z * diff.Z)
                                ugcprint("【CF_KHDRPC+Warehouse】数据: 放出距离检测 pc=" .. tostring(pc) .. ", dist=" .. tostring(dist))
                                if dist <= 1667 then
                                    UnrealNetwork.CallUnrealRPC(pc, pc, "FWDRPC_Call", "ClientShowAllPetUIs", actor, bIsWorking, petName)
                                    ugcprint("【CF_KHDRPC+Warehouse】分支: 已通知附近非拥有者显示宠物UI")
                                else
                                    ugcprint("【CF_KHDRPC+Warehouse】分支: 非拥有者不在UI范围内")
                                end
                            else
                                ugcprint("【CF_KHDRPC+Warehouse】错误: 未找到非拥有者Pawn, pc=" .. tostring(pc))
                            end
                        end
                    end
                else
                    ugcprint("【CF_KHDRPC+Warehouse】错误: 获取所有玩家控制器失败")
                end
            else
                ugcprint("【CF_KHDRPC+Warehouse】分支: 未获得放出位置，跳过附近玩家UI通知")
            end
        elseif behavior == 3 then
            ugcprint("【CF_KHDRPC+Warehouse】分支: 手动终止打工")
            UGCAttributeSystem.SetGameAttributeValue(actor, "Behavior", 2)
            UGCAttributeSystem.SetGameAttributeValue(actor, "WorkCount", 0)
            UGCAttributeSystem.SetGameAttributeValue(actor, "WorkYou", 0)
            actor:EndWork()
            local bTeleportOk, ErrorMessage = pcall(function()
                local TeleportLocation = { X = 22058.283203, Y = 34191.171875, Z = -812.594116 }
                actor:K2_SetActorLocation(TeleportLocation, false, false, false)
            end)
            if not bTeleportOk then
                ugcprint("【CF_KHDRPC+Warehouse】错误: " .. tostring(ErrorMessage))
            end
        else
            ugcprint("【CF_KHDRPC+Warehouse】分支: 未知behavior，不执行处理")
        end
        if actor and self.PetStateUI then
            self.PetStateUI.Behavior = UGCAttributeSystem.GetGameAttributeValue(actor, "Behavior")
            ugcprint("【CF_KHDRPC+Warehouse】数据: 已更新PetStateUI.Behavior=" .. tostring(self.PetStateUI.Behavior))
        else
            ugcprint("【CF_KHDRPC+Warehouse】分支: PetStateUI或actor为空，跳过UI缓存同步")
        end
    else
        ugcprint("【CF_KHDRPC+Warehouse】分支: 客户端不执行服务端仓库逻辑")
    end
    ugcprint("【CF_KHDRPC+Warehouse】=== 管理宠物仓库行为完毕：成功 ===")
end

--- 服务端：开始打工（发送宠物到指定工作区域）
--- @param self UGCPlayerController_C 玩家控制器
--- @param WorkArea AActor 工作区域
--- @param WorkCount number 打工次数
--- @param PetActor AActor 要打工的宠物Actor
--- @return boolean 是否成功开始打工
function CF_KHDRPC.StartWork(self, WorkArea, WorkCount, PetActor)
    ugcprint("【CF_KHDRPC+StartWork】=== 开始[服务端提交宠物打工] ===")
    ugcprint("【CF_KHDRPC+StartWork】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self and self:HasAuthority()) .. ", WorkArea=" .. tostring(WorkArea) .. ", WorkCount=" .. tostring(WorkCount) .. ", PetActor=" .. tostring(PetActor))
    if self and self:HasAuthority() then
        local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self) -- 当前控制器所属玩家Pawn
        local resolvedPetActor = ResolveOwnedPetActor(self, PetActor) -- 归属校验后的宠物Actor
        local requestedWorkCount = tonumber(WorkCount) -- 客户端请求的打工次数
        local workMaxCount = playerPawn and tonumber(UGCAttributeSystem.GetGameAttributeValue(playerPawn, "WorkMaxCount")) or 0 -- 玩家权威打工次数上限
        ugcprint("【CF_KHDRPC+StartWork】数据: playerPawn=" .. tostring(playerPawn) .. ", resolvedPetActor=" .. tostring(resolvedPetActor) .. ", requestedWorkCount=" .. tostring(requestedWorkCount) .. ", workMaxCount=" .. tostring(workMaxCount))
        if not playerPawn then
            ugcprint("【CF_KHDRPC+StartWork】分支: 玩家Pawn为空，拒绝开始打工")
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "玩家数据无效。")
            ugcprint("【CF_KHDRPC+StartWork】=== [服务端提交宠物打工]完毕：玩家无效 ===")
            return false
        elseif not WorkArea then
            ugcprint("【CF_KHDRPC+StartWork】分支: WorkArea为空，拒绝开始打工")
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "当前打工区域无效。")
            ugcprint("【CF_KHDRPC+StartWork】=== [服务端提交宠物打工]完毕：区域无效 ===")
            return false
        elseif not resolvedPetActor then
            ugcprint("【CF_KHDRPC+StartWork】分支: 宠物归属校验失败，拒绝开始打工")
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "宠物数据无效。")
            ugcprint("【CF_KHDRPC+StartWork】=== [服务端提交宠物打工]完毕：宠物无效 ===")
            return false
        elseif not requestedWorkCount or requestedWorkCount <= 0 or requestedWorkCount ~= math.floor(requestedWorkCount) or requestedWorkCount > workMaxCount then
            ugcprint("【CF_KHDRPC+StartWork】分支: 打工次数未通过权威校验，requestedWorkCount=" .. tostring(requestedWorkCount) .. ", workMaxCount=" .. tostring(workMaxCount))
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "目前打工次数可设置为1~" .. tostring(workMaxCount))
            ugcprint("【CF_KHDRPC+StartWork】=== [服务端提交宠物打工]完毕：次数无效 ===")
            return false
        elseif resolvedPetActor.IsWorking == true and resolvedPetActor.WorkArea == WorkArea then
            ugcprint("【CF_KHDRPC+StartWork】分支: 宠物已在当前WorkArea打工，拒绝重复开始")
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "宠物已在当前区域打工。")
            ugcprint("【CF_KHDRPC+StartWork】=== [服务端提交宠物打工]完毕：宠物已在当前区域 ===")
            return false
        elseif resolvedPetActor.IsWorking == true then
            ugcprint("【CF_KHDRPC+StartWork】分支: 宠物正在其他WorkArea打工，先结束当前打工")
            local endWorkOk, endWorkError = pcall(function()
                resolvedPetActor:EndWork()
            end)
            if not endWorkOk then
                ugcprint("【CF_KHDRPC+StartWork】错误: " .. tostring(endWorkError))
                UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "宠物结束当前打工失败。")
                ugcprint("【CF_KHDRPC+StartWork】=== [服务端提交宠物打工]完毕：结束旧打工失败 ===")
                return false
            end
            ugcprint("【CF_KHDRPC+StartWork】分支: 宠物已结束其他WorkArea打工，继续开始当前区域打工")
        else
            ugcprint("【CF_KHDRPC+StartWork】分支: 宠物未在打工，直接开始当前区域打工")
        end
        resolvedPetActor.Player = playerPawn
        ugcprint("【CF_KHDRPC+StartWork】数据: BaseWorkGold=" .. tostring(self.BaseWorkGold) .. ", BaseWorkExp=" .. tostring(self.BaseWorkExp))
        local startWorkOk, startWorkError = pcall(function()
            resolvedPetActor:StartWork(WorkArea, requestedWorkCount, self.BaseWorkGold, self.BaseWorkExp)
        end) -- 宠物开始打工调用结果及错误信息
        if not startWorkOk then
            ugcprint("【CF_KHDRPC+StartWork】错误: " .. tostring(startWorkError))
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "宠物开始打工失败。")
            ugcprint("【CF_KHDRPC+StartWork】=== [服务端提交宠物打工]完毕：开始打工失败 ===")
            return false
        end
        ugcprint("【CF_KHDRPC+StartWork】分支: 宠物开始当前区域打工成功，记录当前打工状态")
        self:SetCurrentWorkingPet(WorkArea, requestedWorkCount, resolvedPetActor)
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientTutorialWorkStarted")
        ugcprint("【CF_KHDRPC+StartWork】分支: 已通过FWDRPC_Call同步新手引导打工开始")
        ugcprint("【CF_KHDRPC+StartWork】=== [服务端提交宠物打工]完毕：成功 ===")
        return true
    else
        ugcprint("【CF_KHDRPC+StartWork】分支: 当前不是服务端，不执行权威打工逻辑")
        ugcprint("【CF_KHDRPC+StartWork】=== [服务端提交宠物打工]完毕：非服务端 ===")
        return false
    end
end

--- 服务端：传送玩家到指定地图地点
--- @param self UGCPlayerController_C 玩家控制器
--- @param num number 1=打工 / 2=清洗 / 3=用餐区 / 4=娱乐区
function CF_KHDRPC.Map(self, num)
    if self and self:HasAuthority() then
        RestoreMovementBeforeTutorialTeleport(self)
        ResetPetsAndCareStateForMapTeleport(self)
    end
    local PlayerCharacter = UGCPlayerControllerSystem.GetPlayerCharacter(self)
    if not PlayerCharacter then
        return
    end
    if num == 1 then
        PlayerCharacter:K2_SetActorLocation({ X = -36492.949219, Y = -10778.742188, Z = -2.572693 })
    elseif num == 2 then
        PlayerCharacter:K2_SetActorLocation({ X = 21372.585938, Y = 37403.554688, Z = 524.444702 })
    elseif num == 3 then
        PlayerCharacter:K2_SetActorLocation({ X = 24050.417969, Y = 40459.285156, Z = 300 })
    elseif num == 4 then
        PlayerCharacter:K2_SetActorLocation({ X = 19119.066406, Y = 37994.769531, Z = 275.316925 })
    end
    if self and self:HasAuthority() then
        local clientRestoreOk, clientRestoreError = pcall(function()
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientRestoreMovementAfterTutorialTeleport")
        end)
        ugcprint("【CF_KHDRPC+Map】地图传送后客户端移动状态恢复RPC: ok=" .. tostring(clientRestoreOk) .. ", error=" .. tostring(clientRestoreError))
    end
end

----------------------------------------------------------------------
-- 宠物改名/称号 RPC
----------------------------------------------------------------------

--- 服务端：宠物改名（扣除改名次数，同步到所有数据缓存）
--- @param self UGCPlayerController_C 玩家控制器
--- @param Name string 新名称
--- @param Actor AActor 目标宠物Actor
--- @param IsBag boolean 是否背包操作
function CF_KHDRPC.PetNameChange(self, Name, Actor, IsBag)
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
    local PetNameCount = UGCAttributeSystem.GetGameAttributeValue(Actor, "NameCount") or 0
    local PlayerNameCount = 0
    if PlayerPawn then
        PlayerNameCount = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "NameCount") or 0
    end
    if PetNameCount > 0 then
        UGCAttributeSystem.SetGameAttributeValue(Actor, "NameCount", PetNameCount - 1)
    elseif PlayerNameCount > 0 then
        UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "NameCount", PlayerNameCount - 1)
    else
        return
    end
    self.PetStateUI.Name = Name
    local NewPetNameCount = UGCAttributeSystem.GetGameAttributeValue(Actor, "NameCount") or 0
    local NewPlayerNameCount = PlayerPawn and (UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "NameCount") or 0) or 0
    local CanChangeName = NewPetNameCount > 0 or NewPlayerNameCount > 0
    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientUpdateCanChangeName", CanChangeName)

    for _, Pet in pairs(self.PetDataArr) do
        if Pet.Actor == Actor then
            Pet.Name = Name
        end
    end
    for _, Pet in pairs(self.WarehouseData) do
        if Pet.PetActor == Actor then
            Pet.Name = Name
        end
    end
end

--- 服务端RPC：设置玩家选中的称号并广播给所有客户端
--- @param self UGCPlayerController_C 玩家控制器
--- @param TitleName string 称号名称
function CF_KHDRPC.ServerRPC_SetSelectedChenHao(self, TitleName)
    if not self:HasAuthority() then
        return
    end
    local PlayerKey = self.PlayerKey
    self.SelectedChenHao = TitleName
    local allPCs = UGCGameSystem.GetAllPlayerController()
    for _, pc in pairs(allPCs) do
        if pc then
            UnrealNetwork.CallUnrealRPC(pc, pc, "FWDRPC_Call", "ClientBroadcastSelectedChenHao", PlayerKey, TitleName or "")
        end
    end
end

----------------------------------------------------------------------
-- 游乐设施 - 设施蓝图类路径
----------------------------------------------------------------------

local RIDE_CLASS_PATHS = {
    Motianlun = "Asset/Blueprint/motianlunNew.motianlunNew_C",
    Muma      = "Asset/Blueprint/muma_Blueprint.muma_Blueprint_C",
    Tiaolouji = "Asset/Blueprint/CG014_Version_2050_Transport01_Blueprint.CG014_Version_2050_Transport01_Blueprint_C",
}

--- 按类路径查找场景中的设施 Actor（服务端）
local function FindRideActor(self, rideType)
    local classPath = RIDE_CLASS_PATHS[rideType]
    if not classPath then
        ugcprint(string.format("[CF_KHDRPC] FindRideActor: 未知设施类型 %s", tostring(rideType)))
        return nil
    end
    local fullPath = UGCMapInfoLib.GetRootLongPackagePath() .. classPath
    local Class = UGCObjectUtility.LoadClass(fullPath)
    if not Class then
        ugcprint(string.format("[CF_KHDRPC] FindRideActor: 无法加载类 %s", fullPath))
        return nil
    end
    local Actors = UGCActorComponentUtility.GetAllActorsOfClass(self, Class)
    if not Actors or #Actors == 0 then
        ugcprint(string.format("[CF_KHDRPC] FindRideActor: 未找到 %s Actor", rideType))
        return nil
    end
    return Actors[1]
end

----------------------------------------------------------------------
-- 游乐设施 - 启动/停止 RPC
----------------------------------------------------------------------

--- 启动摩天轮
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_StartMotianlun(self)
    if self:HasAuthority() == true then
        ugcprint("[CF_KHDRPC] ServerRPC_StartMotianlun")
        local actor = FindRideActor(self, "Motianlun")
        if actor and actor.StartAllTimers then
            actor:StartAllTimers(self)
        else
            ugcprint("[CF_KHDRPC] 错误: 未找到摩天轮Actor或缺少StartAllTimers方法")
        end
    else
        ugcprint("【CF_KHDRPC+ServerRPC_StartMotianlun】分支: 客户端不执行服务端摩天轮启动逻辑")
    end
end

--- 停止摩天轮
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_StopMotianlun(self)
    if self:HasAuthority() == true then
        ugcprint("[CF_KHDRPC] ServerRPC_StopMotianlun")
        local actor = FindRideActor(self, "Motianlun")
        if actor and actor.LeavePlayer then
            actor:LeavePlayer(self)
        else
            ugcprint("[CF_KHDRPC] 错误: 未找到摩天轮Actor或缺少LeavePlayer方法")
        end
    else
        ugcprint("【CF_KHDRPC+ServerRPC_StopMotianlun】分支: 客户端不执行服务端摩天轮停止逻辑")
    end
end

--- 服务端RPC：启动摩天轮12号运动器（测试用）
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_StartMotion12(self)
    if not self:HasAuthority() then
        return
    end
    ugcprint("[CF_KHDRPC] ServerRPC_StartMotion12")
    local actor = FindRideActor(self, "Motianlun")
    if actor and actor.StartMotion12 then
        actor:StartMotion12()
    else
        ugcprint("[CF_KHDRPC] 错误: 未找到摩天轮Actor或缺少StartMotion12方法")
    end
end

--- 服务端RPC：停止摩天轮12号运动器（测试用）
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_StopMotion12(self)
    if not self:HasAuthority() then
        return
    end
    ugcprint("[CF_KHDRPC] ServerRPC_StopMotion12")
    local actor = FindRideActor(self, "Motianlun")
    if actor and actor.StopMotion12 then
        actor:StopMotion12()
    else
        ugcprint("[CF_KHDRPC] 错误: 未找到摩天轮Actor或缺少StopMotion12方法")
    end
end

--- 启动木马
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_StartMuma(self)
    if self:HasAuthority() == true then
        ugcprint("[CF_KHDRPC] ServerRPC_StartMuma")
        local actor = FindRideActor(self, "Muma")
        if actor and actor.StartAllTimers then
            actor:StartAllTimers(self)
        else
            ugcprint("[CF_KHDRPC] 错误: 未找到木马Actor或缺少StartAllTimers方法")
        end
    else
        ugcprint("【CF_KHDRPC+ServerRPC_StartMuma】分支: 客户端不执行服务端木马启动逻辑")
    end
end

--- 停止木马
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_StopMuma(self)
    if self:HasAuthority() == true then
        ugcprint("[CF_KHDRPC] ServerRPC_StopMuma")
        local actor = FindRideActor(self, "Muma")
        if actor and actor.LeavePlayer then
            actor:LeavePlayer(self)
        else
            ugcprint("[CF_KHDRPC] 错误: 未找到木马Actor或缺少LeavePlayer方法")
        end
    else
        ugcprint("【CF_KHDRPC+ServerRPC_StopMuma】分支: 客户端不执行服务端木马停止逻辑")
    end
end

--- 启动跳楼机
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_StartTiaolouji(self)
    ugcprint("【CF_KHDRPC+ServerRPC_StartTiaolouji】=== 收到启动跳楼机请求 ===")
    if self:HasAuthority() == true then
        ugcprint("【CF_KHDRPC+ServerRPC_StartTiaolouji】分支: 服务端处理 HasAuthority=true")
        local actor = FindRideActor(self, "Tiaolouji")
        if actor and actor.StartAllTimers then
            ugcprint(string.format("【CF_KHDRPC+ServerRPC_StartTiaolouji】找到跳楼机Actor，调用StartAllTimers PC=%s", tostring(self)))
            actor:StartAllTimers(self)
            ugcprint("【CF_KHDRPC+ServerRPC_StartTiaolouji】=== StartAllTimers 调用完毕 ===")
        else
            ugcprint("【CF_KHDRPC+ServerRPC_StartTiaolouji】错误: 未找到跳楼机Actor或缺少StartAllTimers方法")
        end
    else
        ugcprint("【CF_KHDRPC+ServerRPC_StartTiaolouji】分支: 客户端不执行服务端跳楼机启动逻辑")
    end
end

--- 停止跳楼机（单玩家离开，参照摩天轮模式）
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_StopTiaolouji(self)
    ugcprint("【CF_KHDRPC+ServerRPC_StopTiaolouji】=== 收到停止跳楼机请求 ===")
    if self:HasAuthority() == true then
        ugcprint("【CF_KHDRPC+ServerRPC_StopTiaolouji】分支: 服务端处理 HasAuthority=true")
        local actor = FindRideActor(self, "Tiaolouji")
        if actor and actor.LeavePlayer then
            ugcprint(string.format("【CF_KHDRPC+ServerRPC_StopTiaolouji】找到跳楼机Actor，调用LeavePlayer PC=%s", tostring(self)))
            actor:LeavePlayer(self)
            ugcprint("【CF_KHDRPC+ServerRPC_StopTiaolouji】=== LeavePlayer 调用完毕 ===")
        else
            ugcprint("【CF_KHDRPC+ServerRPC_StopTiaolouji】错误: 未找到跳楼机Actor或缺少LeavePlayer方法")
        end
    else
        ugcprint("【CF_KHDRPC+ServerRPC_StopTiaolouji】分支: 客户端不执行服务端跳楼机停止逻辑")
    end
end

----------------------------------------------------------------------
-- 天赋升级 RPC
----------------------------------------------------------------------

--- 服务端同步全部已拥有宠物的状态上限，并延迟恢复对应当前属性
--- @param self UGCPlayerController_C 发起升级的玩家控制器
--- @param maxAttributeName string 宠物状态上限属性名
--- @param currentAttributeName string 宠物当前状态属性名
--- @param increment number 本次天赋升级增加值
--- @param newMaxValue number 升级后的状态上限值
--- @return boolean 是否成功为全部有效宠物安排恢复
local function RestoreAllPetCurrentAttributes(self, maxAttributeName, currentAttributeName, increment, newMaxValue)
	local funcName = "RestoreAllPetCurrentAttributes" -- 当前函数名，用于统一日志前缀
	local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否运行在服务端权威端
	local allSucceeded = true -- 是否成功为全部有效宠物同步上限并安排恢复
	local successCount = 0 -- 成功安排恢复的宠物数量
	local failureCount = 0 -- 处理失败的宠物数量
	local skipCount = 0 -- 因Actor为空而跳过的宠物数量
	ugcprint(string.format("【CF_KHDRPC+%s】=== 开始[同步宠物上限并恢复当前属性] ===", funcName))
	ugcprint(string.format("【CF_KHDRPC+%s】数据层: self=%s, HasAuthority=%s, maxAttributeName=%s, currentAttributeName=%s, increment=%s, newMaxValue=%s, PetDataArr=%s",
		funcName, tostring(self), tostring(hasAuthority), tostring(maxAttributeName), tostring(currentAttributeName),
		tostring(increment), tostring(newMaxValue), tostring(self and self.PetDataArr)))

	if hasAuthority then
		ugcprint(string.format("【CF_KHDRPC+%s】分支: 当前为服务端，允许修改宠物属性", funcName))
		if self.PetDataArr then
			local petCount = #self.PetDataArr -- 当前玩家已拥有的宠物数量
			ugcprint(string.format("【CF_KHDRPC+%s】分支: PetDataArr有效，petCount=%s", funcName, tostring(petCount)))
			for petIndex = 1, petCount do -- petIndex为当前处理的宠物数组下标
				local petActor = self.PetDataArr[petIndex] -- 当前需要同步上限并恢复状态的宠物Actor
				if petActor then
					ugcprint(string.format("【CF_KHDRPC+%s】分支: 宠物Actor有效，petIndex=%s, petActor=%s", funcName, tostring(petIndex), tostring(petActor)))
					local petOk, petError = pcall(function() -- 单只宠物上限同步和定时器创建结果与错误信息
						local scheduledPetActor = petActor -- 当前延迟恢复回调固定引用的宠物Actor
						local scheduledPetIndex = petIndex -- 当前延迟恢复回调固定引用的宠物数组下标
						local oldMaxValue = UGCAttributeSystem.GetGameAttributeValue(petActor, maxAttributeName) -- 宠物升级前的状态上限，仅用于日志
						local oldCurrentValue = UGCAttributeSystem.GetGameAttributeValue(petActor, currentAttributeName) -- 宠物恢复前的当前状态值，仅用于日志
						ugcprint(string.format("【CF_KHDRPC+%s】数据层: petIndex=%s, oldMaxValue=%s, oldCurrentValue=%s",
							funcName, tostring(petIndex), tostring(oldMaxValue), tostring(oldCurrentValue)))
						UGCAttributeSystem.SetGameAttributeValue(petActor, maxAttributeName, newMaxValue)
						local timerOk, timerError = pcall(function() -- 等待上限生效后恢复当前属性的定时器创建结果与错误信息
							UGCGameSystem.SetTimer(scheduledPetActor, function()
								ugcprint(string.format("【CF_KHDRPC+%s】=== 开始[执行延迟宠物当前属性恢复] ===", funcName))
								local restoreOk, restoreError = pcall(function() -- 延迟恢复宠物当前属性的执行结果与错误信息
									if scheduledPetActor.StatusChange then
										ugcprint(string.format("【CF_KHDRPC+%s】分支: StatusChange有效，petIndex=%s", funcName, tostring(scheduledPetIndex)))
										local statusChangeResult = scheduledPetActor:StatusChange(increment, currentAttributeName) -- 项目宠物状态变化函数执行结果
										if statusChangeResult == false then
											ugcprint(string.format("【CF_KHDRPC+%s】分支: StatusChange返回false，petIndex=%s", funcName, tostring(scheduledPetIndex)))
											error("StatusChange恢复失败")
										else
											ugcprint(string.format("【CF_KHDRPC+%s】分支: StatusChange执行完成，petIndex=%s, result=%s", funcName, tostring(scheduledPetIndex), tostring(statusChangeResult)))
										end
									else
										ugcprint(string.format("【CF_KHDRPC+%s】错误: StatusChange不存在，拒绝直接写入四项宠物属性，petIndex=%s, currentAttributeName=%s", funcName, tostring(scheduledPetIndex), tostring(currentAttributeName)))
										error("宠物StatusChange不存在")
									end
								end)
								if restoreOk then
									local observedCurrentValue = UGCAttributeSystem.GetGameAttributeValue(scheduledPetActor, currentAttributeName) -- 延迟恢复后的当前属性观察值
									ugcprint(string.format("【CF_KHDRPC+%s】数据层: petIndex=%s, currentAttributeName=%s, observedCurrentValue=%s",
										funcName, tostring(scheduledPetIndex), tostring(currentAttributeName), tostring(observedCurrentValue)))
									ugcprint(string.format("【CF_KHDRPC+%s】=== [执行延迟宠物当前属性恢复]完毕：成功 ===", funcName))
								else
									ugcprint(string.format("【CF_KHDRPC+%s】错误: 延迟恢复失败，petIndex=%s, Error=%s", funcName, tostring(scheduledPetIndex), tostring(restoreError)))
									ugcprint(string.format("【CF_KHDRPC+%s】=== [执行延迟宠物当前属性恢复]完毕：失败 ===", funcName))
								end
							end, 0.1, false)
						end)
						if timerOk then
							ugcprint(string.format("【CF_KHDRPC+%s】分支: 延迟恢复定时器创建成功，petIndex=%s", funcName, tostring(petIndex)))
						else
							ugcprint(string.format("【CF_KHDRPC+%s】错误: 定时器创建失败，改为通过StatusChange即时恢复，petIndex=%s, Error=%s", funcName, tostring(petIndex), tostring(timerError)))
							local fallbackOk, fallbackResult = pcall(function()
								if not petActor.StatusChange then
									ugcprint(string.format("【CF_KHDRPC+%s】错误: 即时恢复时StatusChange不存在，拒绝直接写入四项宠物属性，petIndex=%s", funcName, tostring(petIndex)))
									error("宠物StatusChange不存在")
								end
								return petActor:StatusChange(increment, currentAttributeName)
							end)
							if not fallbackOk or fallbackResult == false then
								ugcprint(string.format("【CF_KHDRPC+%s】错误: StatusChange即时恢复失败，petIndex=%s, Result=%s", funcName, tostring(petIndex), tostring(fallbackResult)))
							else
								ugcprint(string.format("【CF_KHDRPC+%s】分支: StatusChange即时恢复成功，petIndex=%s, Result=%s", funcName, tostring(petIndex), tostring(fallbackResult)))
							end
						end
					end)
					if petOk then
						successCount = successCount + 1
						ugcprint(string.format("【CF_KHDRPC+%s】分支: 单只宠物处理成功，petIndex=%s", funcName, tostring(petIndex)))
					else
						allSucceeded = false
						failureCount = failureCount + 1
						ugcprint(string.format("【CF_KHDRPC+%s】错误: 单只宠物处理失败，petIndex=%s, Error=%s", funcName, tostring(petIndex), tostring(petError)))
					end
				else
					allSucceeded = false
					skipCount = skipCount + 1
					ugcprint(string.format("【CF_KHDRPC+%s】分支: 宠物Actor为空，跳过处理，petIndex=%s", funcName, tostring(petIndex)))
				end
			end
		else
			allSucceeded = false
			ugcprint(string.format("【CF_KHDRPC+%s】分支: PetDataArr为空，无法恢复宠物当前属性", funcName))
		end
	else
		allSucceeded = false
		ugcprint(string.format("【CF_KHDRPC+%s】分支: 当前非服务端，不执行宠物属性写入", funcName))
	end

	ugcprint(string.format("【CF_KHDRPC+%s】数据层: successCount=%s, failureCount=%s, skipCount=%s, allSucceeded=%s",
		funcName, tostring(successCount), tostring(failureCount), tostring(skipCount), tostring(allSucceeded)))
	ugcprint(string.format("【CF_KHDRPC+%s】=== [同步宠物上限并恢复当前属性]完毕：%s ===", funcName, allSucceeded and "成功" or "存在失败或跳过"))
	return allSucceeded
end

--- 服务端RPC：升级天赋（校验金币 → 扣除金币 → 增加属性）
--- 由客户端TianFu天赋UI通过 UnrealNetwork.CallUnrealRPC 调用
--- 支持多种天赋属性
--- @param self UGCPlayerController_C 发起天赋升级请求的玩家控制器
--- @param attrName string 天赋属性名
--- @return nil 无返回值
function CF_KHDRPC.ServerRPC_UpgradeTalent(self, attrName)
    local funcName = "ServerRPC_UpgradeTalent" -- 当前RPC函数名，用于统一日志前缀
    local hasAuthority = self and self:HasAuthority() -- 当前调用是否运行在服务端权威端
    ugcprint(string.format("【CF_KHDRPC+%s】=== 开始[升级天赋] ===", funcName))
    ugcprint(string.format("【CF_KHDRPC+%s】数据层: self=%s, HasAuthority=%s, attrName=%s",
        funcName, tostring(self), tostring(hasAuthority), tostring(attrName)))

    if hasAuthority then
        ugcprint(string.format("【CF_KHDRPC+%s】分支: 当前为服务端，开始校验天赋升级请求", funcName))
        local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self) -- 发起升级请求的玩家Pawn
        ugcprint(string.format("【CF_KHDRPC+%s】数据层: PlayerPawn=%s", funcName, tostring(PlayerPawn)))
        if PlayerPawn then
            ugcprint(string.format("【CF_KHDRPC+%s】分支: PlayerPawn有效，读取天赋配置", funcName))
            local talentConfig = { -- 服务端天赋升级配置，负责校验增量、初始值、上限和独立基础价格
                PetSizeAddRate          = { increment = 0.01, initialValue = 0,   maxLimit = nil },
                PetWorkIncomeRateAdd    = { increment = 0.01, initialValue = 0,   maxLimit = nil },
                PetHealthMaxAdd         = { increment = 1,    initialValue = 100, maxLimit = nil, currentAttribute = "HP" },
                PetHungerMaxAdd         = { increment = 1,    initialValue = 100, maxLimit = nil, currentAttribute = "Hunger" },
                PetMoodMaxAdd           = { increment = 1,    initialValue = 100, maxLimit = nil, currentAttribute = "Mood" },
                PetCleanMaxAdd          = { increment = 1,    initialValue = 100, maxLimit = nil, currentAttribute = "Cleanliness" },
                PetWorkTimeReduceTotal  = { increment = 1,    initialValue = 0,   maxLimit = 55, basePrice = 1000000 },
                PlayerDamageRateAdd     = { increment = 0.01, initialValue = 0,   maxLimit = nil },
            }
            local config = talentConfig[attrName] -- 当前请求属性对应的服务端天赋配置
            ugcprint(string.format("【CF_KHDRPC+%s】数据层: config=%s", funcName, tostring(config)))
            if config then
                ugcprint(string.format("【CF_KHDRPC+%s】分支: 找到天赋配置，开始计算等级与价格", funcName))
                local currentValue = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, attrName) or config.initialValue -- 升级前天赋属性值
                local newValue = currentValue + config.increment -- 本次升级后的目标天赋属性值
                local level = math.floor((currentValue - config.initialValue) / config.increment + 0.5) -- 当前天赋等级
                local basePrice = config.basePrice or 10000 -- 当前天赋基础升级价格，缩短打工时间天赋单独从1000000金币起步
                local price = math.floor(basePrice * (1.1 ^ level)) -- 当前等级本次升级所需金币
                local currentGold = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "Gold") or 0 -- 玩家升级前持有金币
                ugcprint(string.format("【CF_KHDRPC+%s】数据层: currentValue=%s, newValue=%s, increment=%s, maxLimit=%s, level=%s, basePrice=%s, price=%s, currentGold=%s",
                    funcName, tostring(currentValue), tostring(newValue), tostring(config.increment), tostring(config.maxLimit),
                    tostring(level), tostring(basePrice), tostring(price), tostring(currentGold)))

                if config.maxLimit and newValue > config.maxLimit then
                    ugcprint(string.format("【CF_KHDRPC+%s】分支: 天赋已达上限，attrName=%s, newValue=%s, maxLimit=%s",
                        funcName, tostring(attrName), tostring(newValue), tostring(config.maxLimit)))
                    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", attrName .. "已达上限")
                    ugcprint(string.format("【CF_KHDRPC+%s】=== [升级天赋]完毕：失败原因=已达上限 ===", funcName))
                elseif currentGold < price then
                    ugcprint(string.format("【CF_KHDRPC+%s】分支: 金币不足，currentGold=%s, price=%s",
                        funcName, tostring(currentGold), tostring(price)))
                    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "金币不足")
                    ugcprint(string.format("【CF_KHDRPC+%s】=== [升级天赋]完毕：失败原因=金币不足 ===", funcName))
				else
					ugcprint(string.format("【CF_KHDRPC+%s】分支: 校验通过，开始扣除金币并更新天赋属性", funcName))
					local ok, err = pcall(function() -- 属性写入保护结果与失败错误信息
						UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "Gold", currentGold - price)
						UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, attrName, newValue)
						if config.currentAttribute then
							ugcprint(string.format("【CF_KHDRPC+%s】分支: 当前为宠物状态天赋，开始同步上限并恢复当前属性，currentAttribute=%s",
								funcName, tostring(config.currentAttribute)))
							local petRestoreSucceeded = RestoreAllPetCurrentAttributes(self, attrName, config.currentAttribute, config.increment, newValue) -- 全部宠物状态上限同步和当前属性恢复安排结果
							if petRestoreSucceeded then
								ugcprint(string.format("【CF_KHDRPC+%s】分支: 全部宠物上限同步与当前属性恢复已安排", funcName))
							else
								ugcprint(string.format("【CF_KHDRPC+%s】分支: 部分宠物恢复安排失败，保留玩家天赋升级并根据错误日志排查", funcName))
							end
						else
							ugcprint(string.format("【CF_KHDRPC+%s】分支: 当前天赋不对应宠物状态，无需恢复宠物当前属性", funcName))
						end
					end)
					if ok then
						ugcprint(string.format("【CF_KHDRPC+%s】分支: 升级成功，attrName=%s, value=%s->%s, Gold=%s->%s",
							funcName, tostring(attrName), tostring(currentValue), tostring(newValue),
							tostring(currentGold), tostring(currentGold - price)))
						ugcprint(string.format("【CF_KHDRPC+%s】=== [升级天赋]完毕：成功 ===", funcName))
					else
						ugcprint(string.format("【CF_KHDRPC+%s】错误: %s", funcName, tostring(err)))
						ugcprint(string.format("【CF_KHDRPC+%s】=== [升级天赋]完毕：失败原因=属性写入异常 ===", funcName))
					end
                end
            else
                ugcprint(string.format("【CF_KHDRPC+%s】分支: 未找到天赋配置，attrName=%s", funcName, tostring(attrName)))
                ugcprint(string.format("【CF_KHDRPC+%s】=== [升级天赋]完毕：失败原因=未知天赋属性 ===", funcName))
            end
        else
            ugcprint(string.format("【CF_KHDRPC+%s】错误: PlayerPawn为空，self=%s", funcName, tostring(self)))
            ugcprint(string.format("【CF_KHDRPC+%s】=== [升级天赋]完毕：失败原因=PlayerPawn为空 ===", funcName))
        end
    else
        ugcprint(string.format("【CF_KHDRPC+%s】分支: 当前非服务端，不执行服务端天赋升级逻辑", funcName))
        ugcprint(string.format("【CF_KHDRPC+%s】=== [升级天赋]完毕：失败原因=非服务端调用 ===", funcName))
    end
end

----------------------------------------------------------------------
-- 游乐设施 Join/Leave Server RPC
----------------------------------------------------------------------

--- 服务端RPC：玩家加入摩天轮（非首个玩家）
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_JoinMotianlun(self)
    local funcName = "ServerRPC_JoinMotianlun" -- 当前RPC函数名
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否运行在服务端权威端
    local actionSuccess = false -- 玩家加入摩天轮是否成功
    ugcprint("【CF_KHDRPC+" .. funcName .. "】=== 开始[玩家加入摩天轮] ===")
    ugcprint("【CF_KHDRPC+" .. funcName .. "】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
    if hasAuthority then
        ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: 服务端开始查找摩天轮Actor")
        local actor = FindRideActor(self, "Motianlun") -- 当前摩天轮Actor
        if actor and actor.JoinPlayer then
            ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: 摩天轮Actor和JoinPlayer有效")
            local actionOk, actionError = pcall(function() -- 加入摩天轮调用的保护执行结果与错误信息
                actor:JoinPlayer(self)
            end)
            if actionOk then
                actionSuccess = true
                ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: JoinPlayer调用成功")
            else
                ugcprint("【CF_KHDRPC+" .. funcName .. "】错误: JoinPlayer调用失败，Error=" .. tostring(actionError))
            end
        else
            ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: 未找到摩天轮Actor或缺少JoinPlayer方法")
        end
    else
        ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: 当前为客户端，不执行服务端加入摩天轮逻辑")
    end
    ugcprint("【CF_KHDRPC+" .. funcName .. "】=== [玩家加入摩天轮]完毕：" .. (actionSuccess and "成功" or "失败") .. " ===")
end

--- 服务端RPC：玩家离开摩天轮
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_LeaveMotianlun(self)
    local funcName = "ServerRPC_LeaveMotianlun" -- 当前RPC函数名
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否运行在服务端权威端
    local actionSuccess = false -- 玩家离开摩天轮是否成功
    ugcprint("【CF_KHDRPC+" .. funcName .. "】=== 开始[玩家离开摩天轮] ===")
    ugcprint("【CF_KHDRPC+" .. funcName .. "】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
    if hasAuthority then
        ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: 服务端开始查找摩天轮Actor")
        local actor = FindRideActor(self, "Motianlun") -- 当前摩天轮Actor
        if actor and actor.LeavePlayer then
            ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: 摩天轮Actor和LeavePlayer有效")
            local actionOk, actionError = pcall(function() -- 离开摩天轮调用的保护执行结果与错误信息
                actor:LeavePlayer(self)
            end)
            if actionOk then
                actionSuccess = true
                ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: LeavePlayer调用成功")
            else
                ugcprint("【CF_KHDRPC+" .. funcName .. "】错误: LeavePlayer调用失败，Error=" .. tostring(actionError))
            end
        else
            ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: 未找到摩天轮Actor或缺少LeavePlayer方法")
        end
    else
        ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: 当前为客户端，不执行服务端离开摩天轮逻辑")
    end
    ugcprint("【CF_KHDRPC+" .. funcName .. "】=== [玩家离开摩天轮]完毕：" .. (actionSuccess and "成功" or "失败") .. " ===")
end

--- 服务端RPC：玩家加入旋转木马
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_JoinMuma(self)
    local funcName = "ServerRPC_JoinMuma" -- 当前RPC函数名
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否运行在服务端权威端
    local actionSuccess = false -- 玩家加入旋转木马是否成功
    ugcprint("【CF_KHDRPC+" .. funcName .. "】=== 开始[玩家加入旋转木马] ===")
    ugcprint("【CF_KHDRPC+" .. funcName .. "】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
    if hasAuthority then
        local actor = FindRideActor(self, "Muma") -- 当前旋转木马Actor
        if actor and actor.JoinPlayer then
            ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: 旋转木马Actor和JoinPlayer有效")
            local actionOk, actionError = pcall(function() -- 加入旋转木马调用的保护执行结果与错误信息
                actor:JoinPlayer(self)
            end)
            if actionOk then
                actionSuccess = true
                ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: JoinPlayer调用成功")
            else
                ugcprint("【CF_KHDRPC+" .. funcName .. "】错误: JoinPlayer调用失败，Error=" .. tostring(actionError))
            end
        else
            ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: 未找到旋转木马Actor或缺少JoinPlayer方法")
        end
    else
        ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: 当前为客户端，不执行服务端加入旋转木马逻辑")
    end
    ugcprint("【CF_KHDRPC+" .. funcName .. "】=== [玩家加入旋转木马]完毕：" .. (actionSuccess and "成功" or "失败") .. " ===")
end

--- 服务端RPC：玩家离开旋转木马
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_LeaveMuma(self)
    local funcName = "ServerRPC_LeaveMuma" -- 当前RPC函数名
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否运行在服务端权威端
    local actionSuccess = false -- 玩家离开旋转木马是否成功
    ugcprint("【CF_KHDRPC+" .. funcName .. "】=== 开始[玩家离开旋转木马] ===")
    ugcprint("【CF_KHDRPC+" .. funcName .. "】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
    if hasAuthority then
        local actor = FindRideActor(self, "Muma") -- 当前旋转木马Actor
        if actor and actor.LeavePlayer then
            ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: 旋转木马Actor和LeavePlayer有效")
            local actionOk, actionError = pcall(function() -- 离开旋转木马调用的保护执行结果与错误信息
                actor:LeavePlayer(self)
            end)
            if actionOk then
                actionSuccess = true
                ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: LeavePlayer调用成功")
            else
                ugcprint("【CF_KHDRPC+" .. funcName .. "】错误: LeavePlayer调用失败，Error=" .. tostring(actionError))
            end
        else
            ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: 未找到旋转木马Actor或缺少LeavePlayer方法")
        end
    else
        ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: 当前为客户端，不执行服务端离开旋转木马逻辑")
    end
    ugcprint("【CF_KHDRPC+" .. funcName .. "】=== [玩家离开旋转木马]完毕：" .. (actionSuccess and "成功" or "失败") .. " ===")
end

--- 服务端RPC：玩家加入跳楼机
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_JoinTiaolouji(self)
    local funcName = "ServerRPC_JoinTiaolouji" -- 当前RPC函数名
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否运行在服务端权威端
    local actionSuccess = false -- 玩家加入跳楼机是否成功
    ugcprint("【CF_KHDRPC+" .. funcName .. "】=== 开始[玩家加入跳楼机] ===")
    ugcprint("【CF_KHDRPC+" .. funcName .. "】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
    if hasAuthority then
        local actor = FindRideActor(self, "Tiaolouji") -- 当前跳楼机Actor
        if actor and actor.JoinPlayer then
            ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: 跳楼机Actor和JoinPlayer有效")
            local actionOk, actionError = pcall(function() -- 加入跳楼机调用的保护执行结果与错误信息
                actor:JoinPlayer(self)
            end)
            if actionOk then
                actionSuccess = true
                ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: JoinPlayer调用成功")
            else
                ugcprint("【CF_KHDRPC+" .. funcName .. "】错误: JoinPlayer调用失败，Error=" .. tostring(actionError))
            end
        else
            ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: 未找到跳楼机Actor或缺少JoinPlayer方法")
        end
    else
        ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: 当前为客户端，不执行服务端加入跳楼机逻辑")
    end
    ugcprint("【CF_KHDRPC+" .. funcName .. "】=== [玩家加入跳楼机]完毕：" .. (actionSuccess and "成功" or "失败") .. " ===")
end

--- 服务端RPC：玩家离开跳楼机
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_LeaveTiaolouji(self)
    local funcName = "ServerRPC_LeaveTiaolouji" -- 当前RPC函数名
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否运行在服务端权威端
    local actionSuccess = false -- 玩家离开跳楼机是否成功
    ugcprint("【CF_KHDRPC+" .. funcName .. "】=== 开始[玩家离开跳楼机] ===")
    ugcprint("【CF_KHDRPC+" .. funcName .. "】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
    if hasAuthority then
        local actor = FindRideActor(self, "Tiaolouji") -- 当前跳楼机Actor
        if actor and actor.LeavePlayer then
            ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: 跳楼机Actor和LeavePlayer有效")
            local actionOk, actionError = pcall(function() -- 离开跳楼机调用的保护执行结果与错误信息
                actor:LeavePlayer(self)
            end)
            if actionOk then
                actionSuccess = true
                ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: LeavePlayer调用成功")
            else
                ugcprint("【CF_KHDRPC+" .. funcName .. "】错误: LeavePlayer调用失败，Error=" .. tostring(actionError))
            end
        else
            ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: 未找到跳楼机Actor或缺少LeavePlayer方法")
        end
    else
        ugcprint("【CF_KHDRPC+" .. funcName .. "】分支: 当前为客户端，不执行服务端离开跳楼机逻辑")
    end
    ugcprint("【CF_KHDRPC+" .. funcName .. "】=== [玩家离开跳楼机]完毕：" .. (actionSuccess and "成功" or "失败") .. " ===")
end

----------------------------------------------------------------------
-- 助力系统 Server RPC
----------------------------------------------------------------------

--- 服务端RPC：玩家助力指定宠物（权限校验 → 记录助力 → 发放金币奖励 → 通知客户端刷新头顶显示）
--- @param self UGCPlayerController_C 玩家控制器
--- @param PetActor AActor 被助力的宠物Actor
function CF_KHDRPC.ServerRPC_BoostPet(self, PetActor)
    if not self:HasAuthority() then
        return
    end
    if not PetActor then
        ugcprint("[ServerRPC_BoostPet] 参数为空")
        return
    end
    if PetActor.IsWorking ~= true then
        ugcprint("[ServerRPC_BoostPet] 当前宠物未打工，拒绝助力")
        return
    end
    local PowerCharmManager = require("Script.Common.Utils.PowerCharmManager")
    -- 权限校验
    if not PowerCharmManager.CanBoost(PetActor, self) then
        local pawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
        local bn = pawn and UGCAttributeSystem.GetGameAttributeValue(pawn, "BoostNum") or -1
        ugcprint("[助力] ServerRPC 权限校验失败 CanBoost=false BoostNum=" .. tostring(bn))
        return
    end
    -- 记录助力
    local ok = PowerCharmManager.BoostPet(PetActor, self)
    if not ok then
        ugcprint("[ServerRPC_BoostPet] 助力记录失败")
        return
    end
    -- 给助力玩家发金币奖励：宠物GoldRate × 区域基础金币 × 50%
    local goldRate = UGCAttributeSystem.GetGameAttributeValue(PetActor, "GoldRate") or 1.0
    local baseGold = UGCAttributeSystem.GetGameAttributeValue(PetActor, "BaseWorkGold") or 0
    ugcprint(string.format("[ServerRPC_BoostPet] 助力宠物 %s, goldRate=%s, baseGold=%s", tostring(PetActor), tostring(goldRate), tostring(baseGold)))
    local boosterGold = math.floor(goldRate * baseGold * 0.5)
    if boosterGold > 0 then
        local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
        if playerPawn then
            UGCAttributeSystem.AddGameAttributeValue(playerPawn, "Gold", boosterGold) -- 增加助力金币奖励
        end
    end
    ugcprint(string.format("[ServerRPC_BoostPet] 助力成功: pet=%s, boosterGold=%s", tostring(PetActor), tostring(boosterGold)))
    -- 通知客户端标记已助力状态（刷新头顶显示）
    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientMarkPetBoosted", PetActor)
    -- 通知对应宠物更新头顶显示
    UGCGameSystem.SendModeCustomEvent("RefreshPetPowerUI", PetActor)
end

----------------------------------------------------------------------
-- 模块元表与导出
----------------------------------------------------------------------

local _functionList = nil
function CF_KHDRPC.GetFunctionNames()
    if not _functionList then
        _functionList = {}
        for k, v in pairs(CF_KHDRPC) do
            if type(v) == "function" and k ~= "GetFunctionNames" then
                table.insert(_functionList, k)
            end
        end
    end
    return _functionList
end

setmetatable(CF_KHDRPC, {
    __call = function(t, funcName, ...)
        local fn = t[funcName]
        if fn then
            fn(...)
        else
            ugcprint("[CF_KHDRPC] 未知函数: " .. tostring(funcName))
        end
    end
})

return CF_KHDRPC
