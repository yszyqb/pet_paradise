-- CF_KHDRPC.lua - 客户端→服务端 RPC 分发脚本
-- 所有服务器端执行的 RPC 函数实现集中于此
-- 外部调用方式: CF_KHDRPC("函数名", self, ...)

local PetSkillTargetHelper = require("Script.Common.Utils.PetSkillTargetHelper")
local AttributeHelper = require("Script.Common.Attribute.AttributeHelper")
local TimeUtils = require("Script.Common.Utils.TimeUtils")
local UIUtils = require("Script.Common.UI.UIUtils")
local TipsPopupHelper = require("Script.Common.UI.TipsPopupHelper")
local CareZoneSkillHelper = require("Script.Common.Utils.CareZoneSkillHelper")
local CleanPetSlotManager = require("Script.Common.Utils.CleanPetSlotManager") -- 清洗区站位占用管理（中心优先、逐圈向外）
local PaidCareSkillHelper = require("Script.Blueprint.Prefabs.Skills.Advanced.PaidCareSkillHelper")
local RankExclusiveTitle = require("Script.Common.Utils.RankExclusiveTitle")
local UGCEventSystem = require("Script.Common.Utils.UGCEventSystem")
local ControllerExitGame = require("Script.gamemode.ControllerExitGame") -- 最终存档幂等状态与在线控制器管理模块
local ExpLevelUp = require("Script.gamemode.ExpLevelUp") -- 宠物经验唯一同端权威结算入口
local BatchUseItemConfig = require("Script.Common.BatchUseItemConfig") -- 背包批量使用道具共享配置
local NewPlayerTutorialRewardState = require("Script.Function.NewPlayerTutorialRewardState") -- 新手教程奖励持久状态（宠物/金币独立幂等）
local WorkTimedCardHelper = require("Script.Common.Utils.WorkTimedCardHelper") -- 打工收益卡/宠物清理卡等限时卡的存档续期模块
local BackpackCapacityHelper = require("Script.Common.Utils.BackpackCapacityHelper") -- 【项5】背包容量统一守卫
local GamePartAccessor = require("Script.Common.Utils.GamePartAccessor") -- 排行榜 GamePart 与安全调用公共入口
local PlayerCompensationCatalog = require("Script.Common.PlayerCompensationCatalog") -- 商品目录：虚拟物品与实体背包的唯一映射来源
local PetProgressionCalc = require("Script.Common.Utils.PetProgressionCalc") -- 表 21 防崩坏统一数值加算池算子

-- 模块级变量
local SHOP_RECEIPT_ADD_SOURCE_BUY = 1 -- EVirtualItemAddItemSource.Buy：商业化购买触发的虚拟物品到账
local _shopReceiptMap = nil -- 购买回执展示映射缓存（虚拟ID集合/金币实体集合，两套编号不互转）

--- 构建购买回执展示映射：两个来源各用各自编号域，不互相转换、不调用任何执行器。
--- 虚拟事件只认目录原 VirtualItemID；金币实体只认 Executor=BackpackItem 的 7 个 BackpackItemID。
--- @return table 映射 { VirtualSet = table, BackpackSet = table }
local function GetShopReceiptMap()
    if _shopReceiptMap then
        return _shopReceiptMap
    end
    local map = { VirtualSet = {}, BackpackSet = {} }
    for _, compensationID in ipairs(PlayerCompensationCatalog.AllIDs()) do
        local definition = PlayerCompensationCatalog.Get(compensationID) -- 单个商品的稳定定义
        if definition and definition.Executor == PlayerCompensationCatalog.EXECUTOR_VIRTUAL then
            local virtualItemID = tonumber(definition.VirtualItemID) -- 官方虚拟物品ID（到账事件的原键，保持原编号域）
            if virtualItemID then
                map.VirtualSet[virtualItemID] = true
            end
        elseif definition and definition.Executor == PlayerCompensationCatalog.EXECUTOR_BACKPACK then
            local backpackItemID = tonumber(definition.BackpackItemID) -- 金币商店实体背包物品ID
            if backpackItemID then
                map.BackpackSet[backpackItemID] = true
            end
        end
    end
    _shopReceiptMap = map
    return map
end

--- 将官方虚拟物品到账结果转为获得弹窗条目：只接原虚拟ID与原实收数量，不转实体、不再乘份数。
--- @param itemList table 官方结果 ItemList（key=虚拟物品ID，value=实收数量）
--- @return table 展示条目列表，每项 { ItemID = 虚拟物品ID, Count = 实收数量 }
local function BuildShopReceiptItems(itemList)
    local items = {}
    if type(itemList) ~= "table" then
        return items
    end
    local map = GetShopReceiptMap()
    for rawItemID, rawCount in pairs(itemList) do
        local itemID = tonumber(rawItemID) -- 官方结果中的物品ID（虚拟物品ID）
        local count = tonumber(rawCount) -- 本次官方实收数量
        if itemID and map.VirtualSet[itemID] and count and count > 0 and count == math.floor(count) then
            items[#items + 1] = { ItemID = itemID, Count = math.floor(count) }
        end
    end
    table.sort(items, function(a, b) return a.ItemID < b.ItemID end)
    return items
end

--- 发送一次纯展示购买回执；服务端序号只用于丢弃乱序重复的客户端载荷。
--- @param self UGCPlayerController_C 服务端控制器
--- @param items table 展示条目列表
--- @return nil 无返回值
local function SendShopPurchaseReceipt(self, items)
    if type(items) ~= "table" or #items == 0 then
        return
    end
    local itemIDs = {} -- 物品ID平行数组（按来源为官方虚拟ID或金币实体ID；只传标量，避免嵌套表序列化差异）
    local counts = {} -- 实收数量平行数组
    for index, entry in ipairs(items) do
        itemIDs[index] = entry.ItemID
        counts[index] = entry.Count
    end
    self._ShopReceiptSequence = (tonumber(self._ShopReceiptSequence) or 0) + 1 -- 本控制器回执序号
    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowShopPurchaseReceipt", itemIDs, counts, self._ShopReceiptSequence)
end

local _connectedControllers = {}
local _dsListenerRegistered = false
local TUTORIAL_TELEPORT_POSITIONS = { -- 新手引导任务区域的服务端目标坐标与可选旋转
    -- 一般规则：X/Y 应落在区域触发盒（BoxComponent）中心的水平范围内，否则不会触发 OnComponentBeginOverlap，
    -- 区域入口按钮（如清洗区的「开始清洗」）就不会出现。护理类区域盒半长实测仅 25（2026-09-18 MCP 实测）。
    -- 例外：Clean 按需求改为站到水池北侧平台，落在盒外（原因与影响见该项注释）。
    Feed = { X = 24354.0, Y = 41313.1, Z = 318.397278 }, -- 喂食区触发盒中心（WSQY_18），Z 实测正是「地面+88」，已是 Actor 中心
    -- 清洁区：站在水池北侧平台上（Box画刷9 顶面 Z=557.097046，即需求给的 Z），该值表示脚底站立面，
    -- 由 ZIsStandingSurface 自动补上玩家胶囊半高 88，避免胶囊嵌进平台后被物理顶起来。
    -- 注意：该点水平距 QLQY_11 触发盒中心约 276（盒半长仅 25），传送后不会立刻进入清洁触发盒，
    -- 需玩家向西南走进触发盒才会授予清洁技能，详见 ServerRPC_TutorialTeleport 的运行日志。
    Clean = { X = 21463.474609, Y = 37284.859375, Z = 557.097046, ZIsStandingSurface = true },
    Play = { X = 17565.4, Y = 36154.3, Z = 913.724670 }, -- 摩天轮触发盒中心（YLQY_MoTianLun_8）
    Work = { X = -34971.035156, Y = -6508.415039, Z = 37.869751 }, -- 打工区坐标
    SurpriseBox = { X = -36718.597656, Y = -5246.166504, Z = -130.08313, Roll = 0, Pitch = 0, Yaw = 0, ApplyPlayerOffset = false }, -- 惊喜礼盒攻击区精确坐标与旋转
}
local TUTORIAL_TELEPORT_GRID_SIZE = 3 -- 多人传送偏移网格边长
local TUTORIAL_TELEPORT_SPACING = 20.0 -- 多人传送偏移间距
local TUTORIAL_TELEPORT_MAX_OFFSET = 20.0 -- 多人传送偏移上限，必须小于区域触发盒半长，否则落点出盒
local AREA_CARE_BEHAVIOR_MAP = {
    Feed = 4,
    Clean = 5,
    Play = 6,
}
-- 清洗落位：占位表给出的 Z 是「站立面（水面）高度」，不是 Actor 中心。
-- 宠物是 Character，由胶囊落地：中心 = 站立面 + 胶囊半高×体型缩放（PetBase 的 CollisionCylinder 实测半高 88，
-- 且 ApplyPetScale 用 SetActorScale3D 缩放整个 Actor，胶囊会跟着缩放）。
-- 直接把中心放在站立面 Z 上会让宠物下沉约一个半高（表现为「先沉在水里、做动作时被顶回水面」）。
local CLEAN_PET_CAPSULE_HALF_HEIGHT = 88 -- 宠物胶囊半高（未缩放），仅在读不到缩放时也按 1 倍处理
local CLEAN_PET_LAND_EPSILON = 2 -- 落位时在站立面之上留的极小余量，避免正好嵌入碰撞面引起抖动
local PLAYER_CAPSULE_HALF_HEIGHT = 88 -- 玩家胶囊半高（UGCPlayerPawn_C 的 CollisionCylinder 实测 Radius=40 / HalfHeight=88）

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
    --[[ output log disabled ]]
    return offsetX, offsetY, playerId, slotIndex
end

--- 获取排行榜管理GamePart的全局Actor。
--- @return AActor|nil globalActor 排行榜管理全局Actor，未加载时返回nil
local GetGlobalActor = GamePartAccessor.GetRankingListGlobalActor -- 保留原调用名，统一走公共实现

--- 安全执行回调函数，失败时返回默认值。
--- @param callback function 需要被pcall保护执行的回调函数
--- @param defaultValue any 回调执行失败时返回的默认值
--- @return any result 回调成功时返回执行结果，失败时返回defaultValue
local TryCall = GamePartAccessor.TryCall -- 保留原调用名，统一走公共实现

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
        --[[ output log disabled ]]
        return "Hunger"
    elseif AreaCareType == "Clean" then
        --[[ output log disabled ]]
        return "Cleanliness"
    elseif AreaCareType == "Play" then
        --[[ output log disabled ]]
        return "Mood"
    else
        --[[ output log disabled ]]
        return "Hunger"
    end
end

--- 根据护理区域类型获取最大属性加成字段名。
--- @param AreaCareType string 护理区域类型，Feed/Clean/Play分别对应喂食/清洗/娱乐
--- @return string maxAttributeName 最大属性加成字段名
local function GetAreaCareMaxAttributeName(AreaCareType)
    if AreaCareType == "Feed" then
        --[[ output log disabled ]]
        return "PetHungerMaxAdd"
    elseif AreaCareType == "Clean" then
        --[[ output log disabled ]]
        return "PetCleanMaxAdd"
    elseif AreaCareType == "Play" then
        --[[ output log disabled ]]
        return "PetMoodMaxAdd"
    else
        --[[ output log disabled ]]
        return "PetHungerMaxAdd"
    end
end

--- 根据游乐设施区域类型获取启动用服务端RPC函数名。
--- @param AreaRideType string 游乐设施区域类型，FerrisWheel/Muma/Tiaolouji分别对应摩天轮/旋转木马/跳楼机
--- @return string|nil rpcName 启动RPC函数名，无需启动时返回nil
local function GetAreaRideStartRPC(AreaRideType)
    if AreaRideType == "FerrisWheel" then
        --[[ output log disabled ]]
        return "ServerRPC_StartMotianlun"
    elseif AreaRideType == "Muma" then
        --[[ output log disabled ]]
        return "ServerRPC_StartMuma"
    elseif AreaRideType == "Tiaolouji" then
        --[[ output log disabled ]]
        return "ServerRPC_StartTiaolouji"
    else
        --[[ output log disabled ]]
        return nil
    end
end

--- 根据游乐设施区域类型获取停止用服务端RPC函数名。
--- @param AreaRideType string 游乐设施区域类型，FerrisWheel/Muma/Tiaolouji分别对应摩天轮/旋转木马/跳楼机
--- @return string|nil rpcName 停止RPC函数名，无需停止时返回nil
local function GetAreaRideStopRPC(AreaRideType)
    if AreaRideType == "FerrisWheel" then
        --[[ output log disabled ]]
        return "ServerRPC_StopMotianlun"
    elseif AreaRideType == "Muma" then
        --[[ output log disabled ]]
        return "ServerRPC_StopMuma"
    elseif AreaRideType == "Tiaolouji" then
        --[[ output log disabled ]]
        return "ServerRPC_StopTiaolouji"
    else
        --[[ output log disabled ]]
        return nil
    end
end

--- 将喂食/清洗开始时选中的宠物移动到落点：喂食落在玩家面朝方向100处，清洗落在服务端分配的清洗位。
---@param self UGCPlayerController_C 玩家控制器对象
---@param PlayerPawn AActor 玩家Pawn对象
---@param ResolvedPetActor AActor 已通过归属校验的宠物Actor
---@param AreaCareType string 区域护理类型，Feed表示喂食，Clean表示清洗（清洗由 CleanPetSlotManager 按中心优先分配站位）
---@return boolean bSuccess 是否完成传送或无需传送
local function TeleportCarePetToPlayerSide(self, PlayerPawn, ResolvedPetActor, AreaCareType)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    local bSuccess = false -- 本次传送是否成功或无需执行的结果标记
    if self and self:HasAuthority() == true then
        --[[ output log disabled ]]
        if AreaCareType == "Clean" then
            -- 清洗：向服务端占位管理器申请站位（中心优先、逐圈向外），再把宠物放到该站位（不再按玩家朝向推算）
            if ResolvedPetActor then
                local ReferenceLocation = nil -- 玩家坐标，仅作为日志参考写入；选位始终全局中心优先，不按参考点就近挑位
                local bReferenceOk, referenceError = pcall(function()
                    if PlayerPawn then
                        ReferenceLocation = PlayerPawn:K2_GetActorLocation()
                    else
                        ReferenceLocation = ResolvedPetActor:K2_GetActorLocation()
                    end
                end)
                if not bReferenceOk then
                    ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】警告: 读取玩家坐标失败，参考点置空（选位仍按全局中心优先，参考点仅用于日志）, error=" .. tostring(referenceError))
                    ReferenceLocation = nil
                end
                local SlotIndex, SlotLocation, IsOverflow, ReusedSlot = CleanPetSlotManager.AcquireSlot(ResolvedPetActor, self, ReferenceLocation)
                if not SlotLocation then
                    ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】错误: 清洗位分配失败，放弃本次传送, Pet=" .. tostring(ResolvedPetActor))
                    return false
                end
                local SurfaceZ = tonumber(SlotLocation.Z) or 0 -- 站位站立面（水面）世界 Z，宠物胶囊底部应贴住它
                -- 站立面不是 Actor 中心：宠物是 Character，由胶囊落地，中心 = 站立面 + 胶囊世界半高。
                -- ApplyPetScale 用 SetActorScale3D 缩放整个 Actor，胶囊会跟着缩放，所以必须乘上当前缩放。
                local CapsuleHalfHeightWorld = CLEAN_PET_CAPSULE_HALF_HEIGHT -- 宠物胶囊世界半高（默认按未缩放）
                local PetScaleZ = 1 -- 宠物当前 Z 向缩放，优先从 Actor 缩放属性读，读不到再退回方法
                local bScaleOk = false -- 是否成功读到缩放
                local scaleError = nil -- 缩放读取失败原因
                bScaleOk, scaleError = pcall(function()
                    local actorScale = ResolvedPetActor.ActorScale3D -- 项目里 ApplyPetScale 通过 SetActorScale3D 写入该属性
                    local scaleZ = actorScale and tonumber(actorScale.Z) or nil
                    if not scaleZ or scaleZ <= 0 then
                        actorScale = ResolvedPetActor:GetActorScale3D() -- 属性读不到时尝试方法接口
                        scaleZ = actorScale and tonumber(actorScale.Z) or nil
                    end
                    if not scaleZ or scaleZ <= 0 then
                        error("ActorScale3D 不可用")
                    end
                    PetScaleZ = scaleZ
                end)
                if bScaleOk then
                    CapsuleHalfHeightWorld = CLEAN_PET_CAPSULE_HALF_HEIGHT * PetScaleZ
                else
                    ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】警告: 读取宠物缩放失败，胶囊半高按未缩放处理, error=" .. tostring(scaleError))
                end
                local TargetLocation = {
                    X = SlotLocation.X,
                    Y = SlotLocation.Y,
                    Z = SurfaceZ + CapsuleHalfHeightWorld + CLEAN_PET_LAND_EPSILON, -- 中心高度：胶囊底部刚好落在站立面之上
                }
                ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】分支: 清洗使用占位站位, slotIndex=" .. tostring(SlotIndex)
                    .. ", isOverflow=" .. tostring(IsOverflow) .. ", reused=" .. tostring(ReusedSlot)
                    .. ", surfaceZ=" .. tostring(SurfaceZ) .. ", capsuleHalfWorld=" .. tostring(CapsuleHalfHeightWorld)
                    .. ", targetLocation=(" .. tostring(TargetLocation.X) .. "," .. tostring(TargetLocation.Y) .. "," .. tostring(TargetLocation.Z) .. ")")
                local bTeleportOk, TeleportErrorMessage = pcall(function()
                    ResolvedPetActor:K2_SetActorLocation(TargetLocation, false, nil, true)
                end)
                ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】数据: bTeleportOk=" .. tostring(bTeleportOk) .. ", TeleportErrorMessage=" .. tostring(TeleportErrorMessage))
                bSuccess = bTeleportOk == true
                if not bSuccess then
                    -- 落位失败时立刻交还站位，避免占着位置却没有任何宠物在那里
                    local releasedOnFail = CleanPetSlotManager.ReleasePet(ResolvedPetActor, "TeleportFailed")
                    ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】分支: 传送失败回收站位 result=" .. tostring(releasedOnFail) .. ", slotIndex=" .. tostring(SlotIndex))
                else
                    -- 落位后清掉残余速度，避免下一帧重力/惯性把刚摆好的位置再拖一截（宠物此时胶囊底部已贴住站立面）
                    pcall(function()
                        local moveComp = ResolvedPetActor.CharacterMovement
                        if moveComp and moveComp.StopMovementImmediately then
                            moveComp:StopMovementImmediately()
                        end
                    end)
                end
                local LandedLocation = nil
                local bLandedOk, LandedError = pcall(function()
                    LandedLocation = ResolvedPetActor:K2_GetActorLocation()
                end)
                if bLandedOk and LandedLocation then
                    local DeltaX = (tonumber(LandedLocation.X) or 0) - SlotLocation.X
                    local DeltaY = (tonumber(LandedLocation.Y) or 0) - SlotLocation.Y
                    -- 站立面校验用的是「包围盒底部」而不是中心：中心差约等于半高属正常
                    local BottomDeltaZ = nil -- 宠物脚底相对站立面的偏差
                    pcall(function()
                        local boundsOrigin, boundsExtent = ResolvedPetActor:GetActorBounds(false)
                        if boundsOrigin and boundsExtent then
                            BottomDeltaZ = (tonumber(boundsOrigin.Z) or 0) - (tonumber(boundsExtent.Z) or 0) - SurfaceZ
                        end
                    end)
                    local CenterDeltaZ = (tonumber(LandedLocation.Z) or 0) - SurfaceZ -- 宠物中心相对站立面的高度差，正常应约等于半高
                    ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】数据: 清洗落点回读 deltaXY=(" .. tostring(DeltaX) .. "," .. tostring(DeltaY)
                        .. "), centerDeltaZ=" .. tostring(CenterDeltaZ) .. ", bottomDeltaZ=" .. tostring(BottomDeltaZ)
                        .. ", surfaceZ=" .. tostring(SurfaceZ))
                else
                    ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】错误: 清洗落点回读失败, error=" .. tostring(LandedError))
                end
            else
                ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】错误: ResolvedPetActor为空，无法传送到清洗站位")
                bSuccess = false
            end
        elseif AreaCareType == "Feed" then
            --[[ output log disabled ]]
            if PlayerPawn and ResolvedPetActor then
                --[[ output log disabled ]]
                local bLocationOk, PlayerLocation = pcall(function()
                    local CurrentPlayerLocation = PlayerPawn:K2_GetActorLocation() -- 玩家当前世界坐标，用于计算宠物传送目标点
                    return CurrentPlayerLocation
                end)
                --[[ output log disabled ]]
                if bLocationOk and PlayerLocation then
                    local playerRotation = nil
                    local bRotationOk, rotationError = pcall(function()
                        playerRotation = PlayerPawn:K2_GetActorRotation()
                    end)
                    if not bRotationOk or not playerRotation then
                        ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】错误: 读取玩家朝向失败, error=" .. tostring(rotationError))
                        bSuccess = false
                    else
                        local yaw = tonumber(playerRotation.Yaw) or 0
                        local yawRadians = math.rad(yaw)
                        local forwardX = math.cos(yawRadians)
                        local forwardY = math.sin(yawRadians)
                        local targetDistance = 100
                        local TargetLocation = {
                            X = (PlayerLocation.X or 0) + forwardX * targetDistance,
                            Y = (PlayerLocation.Y or 0) + forwardY * targetDistance,
                            Z = PlayerLocation.Z or 0,
                        }
                        ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】目标位置: playerLocation=(" .. tostring(PlayerLocation.X) .. "," .. tostring(PlayerLocation.Y) .. "," .. tostring(PlayerLocation.Z) .. "), playerYaw=" .. tostring(yaw) .. ", distance=" .. tostring(targetDistance) .. ", targetLocation=(" .. tostring(TargetLocation.X) .. "," .. tostring(TargetLocation.Y) .. "," .. tostring(TargetLocation.Z) .. ")")
                        local bTeleportOk, TeleportErrorMessage = pcall(function()
                            ResolvedPetActor:K2_SetActorLocation(TargetLocation, false, nil, true)
                        end)
                        ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】数据: bTeleportOk=" .. tostring(bTeleportOk) .. ", TeleportErrorMessage=" .. tostring(TeleportErrorMessage))
                        if bTeleportOk then
                            --[[ output log disabled ]]
                            bSuccess = true
                        else
                            ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】错误: " .. tostring(TeleportErrorMessage))
                            bSuccess = false
                        end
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
            --[[ output log disabled ]]
            bSuccess = true
        end
    else
        --[[ output log disabled ]]
        bSuccess = false
    end
    ugcprint("【CF_KHDRPC+TeleportCarePetToPlayerSide】=== [传送护理宠物到固定/玩家侧位置]完毕：" .. tostring(bSuccess and "成功" or "失败") .. " ===")
    return bSuccess
end

local function CalculateYaw(fromLocation, toLocation)
    local dx = (toLocation.X or 0) - (fromLocation.X or 0)
    local dy = (toLocation.Y or 0) - (fromLocation.Y or 0)
    if dx == 0 and dy == 0 then
        return 0
    end
    if dx == 0 then
        return dy > 0 and 90 or -90
    end
    local yaw = math.deg(math.atan(dy / dx))
    if dx < 0 then
        yaw = yaw + 180
    end
    return yaw
end

local WORK_CENTERS = {
    [1] = {X=-34786.25, Y=-6631.14},
    [2] = {X=-38581.06, Y=-6688.07},
    [3] = {X=-34737.77, Y=-4163.88},
    [4] = {X=-38577, Y=-4145.92},
    [5] = {X=-34072.73, Y=-378.96},
    [6] = {X=-39190.42, Y=-329.2},
    [7] = {X=-34103.52, Y=2940.42},
    [8] = {X=-39220.14, Y=2944.8},
    [9] = {X=-36669.83, Y=1920.54},
    [10] = {X=-36559.24, Y=11447.75},
    [11] = {X=-35734.12, Y=55791.43},
    [12] = {X=-37386.92, Y=65207.68},
    [13] = {X=-41632.91, Y=65440.25},
    [14] = {X=-39890.92, Y=55874.29},
    [15] = {X=-46256.58, Y=55891.31},
    [16] = {X=-46149.57, Y=65780.52},
    [17] = {X=-50873.83, Y=65618.74},
    [18] = {X=-58462.55, Y=65826.52},
    [19] = {X=-58484.14, Y=58605.88},
    [20] = {X=-68533.73, Y=61612.56},
}

local function FaceWorkCenter(controller, pawn, index, position)
    local center = WORK_CENTERS[index]
    if not center or not position or (position.X == center.X and position.Y == center.Y) then return end
    local yaw = CalculateYaw(position, center)
    local rotation = {Roll=0, Pitch=0, Yaw=yaw}
    if pawn then pcall(function() pawn:K2_SetActorRotation(rotation, true) end) end
    pcall(UGCPlayerControllerSystem.SetControlRotation, controller, rotation)
    return yaw
end

local function RestoreClientAfterTeleport(controller, workYaw)
    if workYaw then
        UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientRestoreMovementAfterTutorialTeleport", false, workYaw)
    else
        UnrealNetwork.CallUnrealRPC(controller, controller, "FWDRPC_Call", "ClientRestoreMovementAfterTutorialTeleport")
    end
end

-- 护理开始前只让宠物朝向玩家，玩家保持点击瞬间的原始朝向。
local function FacePlayerAndCarePet(PlayerPawn, PetActor)
    if not PlayerPawn or not PetActor then
        return false
    end
    local playerLocation = nil
    local petLocation = nil
    local locationOk, locationError = pcall(function()
        playerLocation = PlayerPawn:K2_GetActorLocation()
        petLocation = PetActor:K2_GetActorLocation()
    end)
    if not locationOk or not playerLocation or not petLocation then
        ugcprint("【CF_KHDRPC+FacePlayerAndCarePet】错误: 读取玩家/宠物位置失败, error=" .. tostring(locationError))
        return false
    end

    local playerYaw = CalculateYaw(playerLocation, petLocation)
    local petRotation = { Pitch = 0, Yaw = CalculateYaw(petLocation, playerLocation), Roll = 0 }
    local function SetRotationCompat(actor, rotation)
        local k2Ok, k2Error = pcall(function()
            actor:K2_SetActorRotation(rotation, true)
        end)
        if k2Ok then
            return true, nil
        end
        local setOk, setError = pcall(function()
            actor:SetActorRotation(rotation, false)
        end)
        if setOk then
            return true, "K2_SetActorRotation failed: " .. tostring(k2Error)
        end
        return false, "K2_SetActorRotation=" .. tostring(k2Error) .. "; SetActorRotation=" .. tostring(setError)
    end
    local petSetOk, petSetError = SetRotationCompat(PetActor, petRotation)
    ugcprint("【CF_KHDRPC+FacePlayerAndCarePet】护理开始仅设置宠物朝向玩家: ok=" .. tostring(petSetOk) .. ", error=" .. tostring(petSetError)
        .. ", playerTargetYaw未应用=" .. tostring(playerYaw) .. ", petYaw=" .. tostring(petRotation.Yaw))
    return petSetOk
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
---@param currentValue number|nil 恢复后的宠物当前属性值
---@return boolean bSent 是否成功发出提示RPC
local function NotifyPetStatusRestored(self, petActor, attributeName, restoreAmount, currentValue)
    --[[ output log disabled ]]
    local hasAuthority = self and self:HasAuthority() == true -- 当前控制器是否具有服务端权限
    local displayAttributeName = PET_STATUS_DISPLAY_NAME_MAP[attributeName] -- 当前属性对应的中文显示名称
    local petName = petActor and tostring(petActor.Name or "") or "" -- 宠物Actor的权威显示名称
    local numericRestoreAmount = tonumber(restoreAmount) -- 实际恢复数值
    local numericCurrentValue = tonumber(currentValue) -- 恢复后的宠物当前属性值
    --[[ output log disabled ]]
    if not hasAuthority then
        ugcprint("【CF_KHDRPC+NotifyPetStatusRestored】错误: 当前不是服务端，拒绝发送服务端到客户端提示RPC")
        --[[ output log disabled ]]
        return false
    end
    if not displayAttributeName then
        ugcprint("【CF_KHDRPC+NotifyPetStatusRestored】错误: 未知宠物属性，拒绝发送提示, AttributeName=" .. tostring(attributeName))
        --[[ output log disabled ]]
        return false
    end
    if petName == "" and self.PetStateUI then
        petName = tostring(self.PetStateUI.Name or "") -- 宠物Actor名称为空时使用当前选择宠物名称兜底
        --[[ output log disabled ]]
    end
    if petName == "" then
        petName = "宠物" -- 所有名称来源为空时使用可读兜底名称
        --[[ output log disabled ]]
    end
    if numericCurrentValue == nil then
        local currentReadOk, currentReadResult = pcall(function() -- 读取恢复后宠物当前属性的保护结果
            return UGCAttributeSystem.GetGameAttributeValue(petActor, attributeName)
        end)
        if currentReadOk then
            numericCurrentValue = tonumber(currentReadResult)
        else
            ugcprint("【CF_KHDRPC+NotifyPetStatusRestored】错误: 读取恢复后宠物当前属性失败, AttributeName=" .. tostring(attributeName) .. ", Error=" .. tostring(currentReadResult))
        end
    end
    local currentValueText = numericCurrentValue and string.format("当前%s=%.2f", displayAttributeName, numericCurrentValue) or "当前属性值读取失败" -- 提示中展示的恢复后当前属性文本
    local tipText = petName .. "的" .. displayAttributeName .. "已恢复，" .. currentValueText -- TiShiUI最终显示文本，始终包含恢复后的当前属性
    if numericRestoreAmount and numericRestoreAmount > 0 then
        tipText = petName .. "的" .. displayAttributeName .. "恢复了" .. string.format("%.2f", numericRestoreAmount) .. "点，" .. currentValueText -- 区域护理实际恢复数值与最新当前属性提示
    end
    local callOk, callError = pcall(function()
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", tipText)
    end) -- 保护服务端到客户端提示RPC调用
    if callOk then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return true
    end
    ugcprint("【CF_KHDRPC+NotifyPetStatusRestored】错误: TiShi提示RPC发送失败, TipText=" .. tostring(tipText) .. ", Error=" .. tostring(callError))
    ugcprint("【CF_KHDRPC+NotifyPetStatusRestored】=== [发送宠物属性恢复提示]完毕：失败 ===")
    return false
end

local WORK_INTERRUPTED_TIP_SUFFIX = "已中断打工" -- 宠物被护理流程打断打工时的提示后缀，最终文本为「宠物名 + 该后缀」

--- 向宠物主人客户端发送「已中断打工」TiShi 提示。
--- 只在宠物确实处于打工状态、被清洁/食品/娱乐区域的护理流程打断时调用；
--- 文本只描述中断事实，不携带属性数值，避免与随后属性恢复提示的内容重复。
--- 复用工程唯一的 TiShi 控件：控件层有「单条提示至少展示 1 秒」的保护（TiShi.TIPS_MIN_VISIBLE_DURATION），
--- 娱乐区 1 秒一次的心情恢复提示若撞在本提示展示不满 1 秒时到达，会排队到满 1 秒后再显示，
--- 因此本提示至少能完整看到 1 秒，后续提示各自的展示时长也不会被吃掉。
---@param self UGCPlayerController_C 当前玩家控制器
---@param petActor AActor 被打断打工的宠物Actor
---@return boolean bSent 是否成功发出提示RPC
local function NotifyPetWorkInterrupted(self, petActor)
    local hasAuthority = self and self:HasAuthority() == true -- 当前控制器是否具有服务端权限
    if not hasAuthority then
        ugcprint("【CF_KHDRPC+NotifyPetWorkInterrupted】错误: 当前不是服务端，拒绝发送中断打工提示")
        return false
    end
    local petName = petActor and tostring(petActor.Name or "") or "" -- 宠物Actor的权威显示名称
    if petName == "" and self.PetStateUI then
        petName = tostring(self.PetStateUI.Name or "") -- 宠物Actor名称为空时使用当前选择宠物名称兜底
    end
    if petName == "" then
        petName = "宠物" -- 所有名称来源为空时使用可读兜底名称
    end
    local tipText = petName .. WORK_INTERRUPTED_TIP_SUFFIX -- TiShiUI最终显示文本
    local callOk, callError = pcall(function()
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", tipText)
    end) -- 保护服务端到客户端提示RPC调用
    if callOk then
        ugcprint("【CF_KHDRPC+NotifyPetWorkInterrupted】数据: 已发送中断打工提示, TipText=" .. tostring(tipText))
        return true
    end
    ugcprint("【CF_KHDRPC+NotifyPetWorkInterrupted】错误: TiShi提示RPC发送失败, TipText=" .. tostring(tipText) .. ", Error=" .. tostring(callError))
    return false
end

local CF_KHDRPC = {}

local AREA_CARE_COMPLETE_DELAY = 3.0 -- 喂食/清洁行为完成前的等待秒数
local AREA_PLAY_MOOD_INTERVAL = 1.0 -- 娱乐区心情恢复的循环间隔秒数
local AREA_CARE_STATUS_DELTA = 30 -- 喂食/清洁完成时恢复的对应属性点数（商业化测试用例：食品区投喂恢复饥饿30点，洗澡区普通清洁恢复清洁30点）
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
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if not self then
        ugcprint("【CF_KHDRPC+ClearAreaCareTimer】错误: self为空，无法清理区域护理定时器")
        return false
    end

    self._AreaCareTimer = nil
    self._AreaCareTimerToken = (tonumber(self._AreaCareTimerToken) or 0) + 1
    if not timerHandle then
        --[[ output log disabled ]]
        return true
    end

    local clearOk, clearError = pcall(function()
        UGCGameSystem.ClearTimer(self, timerHandle)
    end)
    ugcprint("【CF_KHDRPC+ClearAreaCareTimer】数据: ClearTimerOk=" .. tostring(clearOk) .. ", ClearTimerError=" .. tostring(clearError) .. ", Reason=" .. clearReason)
    if not clearOk then
        ugcprint("【CF_KHDRPC+ClearAreaCareTimer】错误: 清理区域护理定时器失败, Error=" .. tostring(clearError))
    end
    --[[ output log disabled ]]
    return clearOk
end

--- 同步服务端区域护理后的宠物状态到当前控制器缓存。
---@param self UGCPlayerController_C 玩家控制器
---@param petActor AActor 发生属性变化的宠物Actor
---@return nil 无返回值
local function SyncAreaCarePetStateUI(self, petActor)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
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
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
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
    --[[ output log disabled ]]
    --[[ output log disabled ]]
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
                NotifyPetStatusRestored(self, petActor, attributeName)
            end)
            self._moodFullTipSent = true -- 本次娱乐行为已发送满心情提示
            ugcprint("【CF_KHDRPC+ApplyAreaCareStatusDelta】分支: 娱乐区心情已回满, TipOk=" .. tostring(tipOk) .. ", TipError=" .. tostring(tipError) .. ", Mood=" .. tostring(newValue) .. ", MoodMax=" .. tostring(maxValue))
        else
            --[[ output log disabled ]]
        end
    elseif appliedDelta > 0 then
        local tipSent = NotifyPetStatusRestored(self, petActor, attributeName, appliedDelta, newValue) -- 只为实际增加的属性发送带最新当前值提示
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    --[[ output log disabled ]]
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
    --[[ output log disabled ]]
    --[[ output log disabled ]]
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
        --[[ output log disabled ]]
        if not callbackHasAuthority or not activeCareMatches or not activePetMatches or not tokenMatches then
            ugcprint("【CF_KHDRPC+StartAreaCareTimer.Callback】分支: 护理状态已失效或端侧异常，不执行属性恢复")
            return
        end

        if isAutoCompleteCare then
            self._AreaCareTimer = nil
            local extra = require("Script.Common.Utils.TitleSystem").GetProgressionBonuses(self).effects.CareRestoreAdd or 0
            local restoreOk = ApplyAreaCareStatusDelta(self, petActor, careAttribute, AREA_CARE_STATUS_DELTA + extra, areaCareType .. " 3秒完成")
            --[[ output log disabled ]]
            CF_KHDRPC.ServerRPC_StopAreaCare(self, areaCareType, areaRideType)
        else
            local restoreOk = ApplyAreaCareStatusDelta(self, petActor, careAttribute, 5, "Play 1秒心情恢复") -- 娱乐区每秒恢复5点心情
            --[[ output log disabled ]]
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
    --[[ output log disabled ]]
    --[[ output log disabled ]]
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
--- @param afterMovementDelay boolean 是否已完成点击后的0.2秒等待
function CF_KHDRPC.ServerRPC_ApplyAreaCare(self, AreaCareType, AreaRideType, PetActor, afterMovementDelay)
    if not NewPlayerTutorialRewardState.CanSubmit(self, AreaCareType, PetActor) then return false end
    if NewPlayerTutorialRewardState.RequiredStep(self) and AreaCareType == "Play" and AreaRideType ~= "FerrisWheel" then return false end
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    local bOk, ErrorMessage = pcall(function()
        if self:HasAuthority() == true then
            --[[ output log disabled ]]
            ClearAreaCareTimer(self, "开始新的区域护理行为")
            local PreviousAreaCarePet = self._AreaCarePetActor -- 换宠/换区域前的上一只护理宠物，需要交还其清洗位
            self._AreaCarePetActor = nil -- 清理旧护理宠物缓存，避免旧回调误命中新行为
            if PreviousAreaCarePet and PreviousAreaCarePet ~= PetActor then
                local releasedPreviousSlot = CleanPetSlotManager.ReleasePet(PreviousAreaCarePet, "ApplyAreaCare.换宠或换区域") -- 上一只宠物清洗位回收结果
                ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】数据: 回收上一只护理宠物清洗位 result=" .. tostring(releasedPreviousSlot)
                    .. ", PreviousPet=" .. tostring(PreviousAreaCarePet) .. ", NewPet=" .. tostring(PetActor))
                -- 站位已交还，必须同步结束它的清洗行为，否则它会停在原地却仍是 Behavior=5，把已回收的位置视觉占住
                local abandonOk, abandonError = pcall(function()
                    local previousBehavior = tonumber(UGCAttributeSystem.GetGameAttributeValue(PreviousAreaCarePet, "Behavior")) or 0 -- 上一只宠物当前行为
                    if previousBehavior == 5 and PreviousAreaCarePet.IsWorking ~= true then
                        UGCAttributeSystem.SetGameAttributeValue(PreviousAreaCarePet, "Behavior", 1)
                        ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】数据: 上一只宠物退出清洗状态并恢复跟随, Pet=" .. tostring(PreviousAreaCarePet))
                    end
                end)
                if not abandonOk then
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】错误: 上一只宠物清洗状态回退失败, error=" .. tostring(abandonError))
                end
            end
            self.CurrentAreaCareType = AreaCareType
            self.CurrentAreaRideType = AreaRideType
            local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
            local ResolvedPetActor = ResolveOwnedPetActor(self, PetActor)
            --[[ output log disabled ]]
            if ResolvedPetActor then
                --[[ output log disabled ]]
                if AreaCareType == "Feed" and self.WorkArea and (tonumber(self.WorkArea.UsedNum) or 0) >= 2 then
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】错误: 用餐区已满，护理未启动，不创建3秒定时器")
                    self.CurrentAreaCareType = nil
                    self.CurrentAreaRideType = nil
                    return
                end
                if (AreaCareType == "Feed" or AreaCareType == "Clean") and afterMovementDelay ~= true then
                    self._AreaCareStartToken = (tonumber(self._AreaCareStartToken) or 0) + 1
                    local startToken = self._AreaCareStartToken
                    if PlayerPawn then
                        pcall(function()
                            self._AreaCareLockedPlayerRotationServer = PlayerPawn:K2_GetActorRotation()
                        end)
                        self:SetIgnoreMoveInput(true)
                        if PlayerPawn.CharacterMovement then
                            PlayerPawn.CharacterMovement:SetMovementMode(0)
                        end
                    end
                    local clientLockOk, clientLockError = pcall(function()
                        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientBeginAreaCareMovementLock", AreaCareType)
                    end)
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】客户端移动锁定RPC: ok=" .. tostring(clientLockOk) .. ", error=" .. tostring(clientLockError) .. ", AreaCareType=" .. tostring(AreaCareType))
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】玩家点击护理，立即禁止移动，0.2秒后传送宠物: AreaCareType=" .. tostring(AreaCareType) .. ", token=" .. tostring(startToken)
                        .. ", lockedYaw=" .. tostring(self._AreaCareLockedPlayerRotationServer and self._AreaCareLockedPlayerRotationServer.Yaw))
                    local timerOk, timerHandle = pcall(function()
                        return UGCGameSystem.SetTimer(self, function()
                            if self._AreaCareStartToken ~= startToken then
                                ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】0.2秒延迟回调已失效，跳过旧护理请求: token=" .. tostring(startToken))
                                return
                            end
                            ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】0.2秒延迟结束，开始传送宠物和后续护理流程: AreaCareType=" .. tostring(AreaCareType) .. ", token=" .. tostring(startToken))
                            CF_KHDRPC.ServerRPC_ApplyAreaCare(self, AreaCareType, AreaRideType, ResolvedPetActor, true)
                        end, 0.2, false)
                    end)
                    if not timerOk or not timerHandle then
                        ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】错误: 0.2秒护理启动定时器创建失败，恢复玩家移动")
                        self:SetIgnoreMoveInput(false)
                        if PlayerPawn and PlayerPawn.CharacterMovement then
                            PlayerPawn.CharacterMovement:SetMovementMode(1)
                        end
                        self.CurrentAreaCareType = nil
                        self.CurrentAreaRideType = nil
                    end
                    return
                end
                -- 检查宠物是否正在打工（Behavior==3），如果是则先停止打工再执行护理
                local BehaviorValue = UGCAttributeSystem.GetGameAttributeValue(ResolvedPetActor, "Behavior") or 0
                --[[ output log disabled ]]
                if BehaviorValue == 3 or ResolvedPetActor.IsWorking == true then
                    --[[ output log disabled ]]
                    UGCAttributeSystem.SetGameAttributeValue(ResolvedPetActor, "Behavior", 2)
                    UGCAttributeSystem.SetGameAttributeValue(ResolvedPetActor, "WorkCount", 0)
                    UGCAttributeSystem.SetGameAttributeValue(ResolvedPetActor, "WorkYou", 0)
                    if ResolvedPetActor.EndWork then
                        ResolvedPetActor:EndWork()
                        --[[ output log disabled ]]
                    else
                        --[[ output log disabled ]]
                    end
                    self:ClearCurrentWorkingPet(ResolvedPetActor)
                    -- 护理流程已真正打断打工：立即提示「宠物名已中断打工」，让玩家知道打工已停止
                    local interruptTipOk = NotifyPetWorkInterrupted(self, ResolvedPetActor) -- 中断打工提示发送结果
                    if not interruptTipOk then
                        ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】错误: 中断打工提示发送失败, AreaCareType=" .. tostring(AreaCareType) .. ", PetActor=" .. tostring(ResolvedPetActor))
                    end
                else
                    --[[ output log disabled ]]
                end
                local AttributeName = GetAreaCareAttributeName(AreaCareType) -- 当前区域护理对应的宠物属性名
                self._AreaCarePetActor = ResolvedPetActor -- 绑定当前区域护理定时器的宠物Actor
                --[[ output log disabled ]]
                -- 喂食区：分配椅子位置、传送玩家到椅子、递增使用人数
                if AreaCareType == "Feed" then
                    local WorkArea = self.WorkArea
                    if WorkArea then
                        local UsedNum = WorkArea.UsedNum or 0
                        --[[ output log disabled ]]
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
                            --[[ output log disabled ]]
                        end
                        -- 喂食时不再强制旋转玩家，保留玩家当前镜头/朝向。
                        ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】喂食玩家位置已设置，保持玩家原有朝向")
                        -- 递增使用人数
                        WorkArea.UsedNum = UsedNum + 1
                        --[[ output log disabled ]]
                    else
                        ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】警告: self.WorkArea为空，无法分配用餐区椅子")
                    end
                end
                if PlayerPawn and self._AreaCareLockedPlayerRotationServer then
                    local restorePlayerRotationOk, restorePlayerRotationError = pcall(function()
                        PlayerPawn:K2_SetActorRotation(self._AreaCareLockedPlayerRotationServer, true)
                    end)
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】宠物传送前保持玩家原朝向: ok=" .. tostring(restorePlayerRotationOk)
                        .. ", error=" .. tostring(restorePlayerRotationError)
                        .. ", yaw=" .. tostring(self._AreaCareLockedPlayerRotationServer.Yaw))
                end
                local bTeleportCarePetSuccess = TeleportCarePetToPlayerSide(self, PlayerPawn, ResolvedPetActor, AreaCareType) -- 玩家最终落位后，将宠物传送到玩家面朝方向100单位处
                ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】宠物传送到玩家面朝位置结果: success=" .. tostring(bTeleportCarePetSuccess) .. ", AreaCareType=" .. tostring(AreaCareType))
                if AreaCareType == "Feed" or AreaCareType == "Clean" then
                    local faceOk = FacePlayerAndCarePet(PlayerPawn, ResolvedPetActor)
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】护理开始宠物朝向玩家结果: ok=" .. tostring(faceOk) .. ", 玩家保持原朝向, AreaCareType=" .. tostring(AreaCareType))
                end
                if PlayerPawn then
                    --[[ output log disabled ]]
                    self:SetIgnoreMoveInput(true)
                    if PlayerPawn.CharacterMovement then
                        PlayerPawn.CharacterMovement:SetMovementMode(0)
                        --[[ output log disabled ]]
                    else
                        --[[ output log disabled ]]
                    end
                else
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】错误: PlayerPawn为空，无法禁止玩家移动")
                end
                if AreaCareType == "Play" then
                    --[[ output log disabled ]]
                    local StartRPC = GetAreaRideStartRPC(AreaRideType)
                    if StartRPC and CF_KHDRPC[StartRPC] then
                        --[[ output log disabled ]]
                        CF_KHDRPC[StartRPC](self)
                    else
                        --[[ output log disabled ]]
                    end
                else
                    --[[ output log disabled ]]
                end
                -- 记录区域护理/娱乐行为状态，供传送清理和状态恢复使用
                local careBehavior = AREA_CARE_BEHAVIOR_MAP[AreaCareType]
                if careBehavior then
                    --[[ output log disabled ]]
                    UGCAttributeSystem.SetGameAttributeValue(ResolvedPetActor, "Behavior", careBehavior)
                    --[[ output log disabled ]]
                end
                if ResolvedPetActor.CheckResetSize then
                    --[[ output log disabled ]]
                    ResolvedPetActor:CheckResetSize()
                else
                    --[[ output log disabled ]]
                end
                pcall(function() require("Script.Common.Utils.TaskCenterServer").RecordEvent(self, "care", 1) end)
                -- 喂食/清洁护理成功后，通知客户端播放对应护理动画
                if AreaCareType == "Feed" or AreaCareType == "Clean" then
                    --[[ output log disabled ]]
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】发送护理动画RPC, AreaCareType=" .. tostring(AreaCareType) .. ", PetActor=" .. tostring(ResolvedPetActor))
                    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientPlayFeedAnimation", ResolvedPetActor, AreaCareType)
                    local resolvedPetPath = ""
                    pcall(function()
                        resolvedPetPath = ResolvedPetActor.PetPath or ""
                    end)
                    if tostring(resolvedPetPath) == "" then
                        -- 兼容旧存档/旧 Actor 未复制 PetPath 的情况，至少把类路径传给客户端做动画映射。
                        pcall(function()
                            local petClass = ResolvedPetActor:GetClass()
                            if petClass then
                                resolvedPetPath = petClass:GetPathName()
                            end
                        end)
                        if tostring(resolvedPetPath) == "" then
                            -- GetClass 在 UGC 的 Lua 绑定中未导出（会抛 property not exist），
                            -- 再退一级用 Actor 名称，名称自带类名前缀（如 chickA_C_0），
                            -- 足以让客户端做动画映射，避免这里传空串。
                            pcall(function()
                                resolvedPetPath = tostring(ResolvedPetActor:GetName() or "")
                            end)
                        end
                    end
                    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientPlayPetWorkAnimation", ResolvedPetActor, AreaCareType, resolvedPetPath)
                    --[[ output log disabled ]]
                else
                    --[[ output log disabled ]]
                end
                local timerStarted = StartAreaCareTimer(self, AreaCareType, AreaRideType, ResolvedPetActor) -- 创建区域护理属性恢复定时器
                if not timerStarted then
                    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】错误: 区域护理定时器创建失败，立即清理当前护理状态")
                    CF_KHDRPC.ServerRPC_StopAreaCare(self, AreaCareType, AreaRideType)
                else
                    --[[ output log disabled ]]
                end
            else
                ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】错误: 宠物归属校验失败，拒绝执行护理")
            end
        else
            --[[ output log disabled ]]
        end
    end)
    ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        --[[ output log disabled ]]
    else
        ugcprint("【CF_KHDRPC+ServerRPC_ApplyAreaCare】错误: " .. tostring(ErrorMessage))
    end
    --[[ output log disabled ]]
    return nil
end

--- 服务端RPC：停止区域护理行为
--- 恢复玩家移动输入 → 恢复MovementMode → 停止对应游乐设施
--- @param self UGCPlayerController_C 玩家控制器
--- @param AreaCareType string 护理类型
--- @param AreaRideType string 游乐设施类型
function CF_KHDRPC.ServerRPC_StopAreaCare(self, AreaCareType, AreaRideType)
    if NewPlayerTutorialRewardState.RequiredStep(self) and (self.CurrentAreaCareType ~= AreaCareType or not self._AreaCarePetActor or (AreaCareType ~= "Play" and self._AreaCareTimer)) then return false end
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    local bOk, ErrorMessage = pcall(function()
        if self:HasAuthority() == true then
            --[[ output log disabled ]]
            ClearAreaCareTimer(self, "手动或自动停止区域护理行为")
            -- 清洗结束（手动停止/3秒自动完成/异常中断都走这里）交还站位，避免位置被永久占用
            if AreaCareType == "Clean" then
                local SlotPetActor = self._AreaCarePetActor or self._currentPetActor -- 本次清洗占位的宠物
                local releasedSlot = false -- 按宠物回收是否命中
                if SlotPetActor then
                    releasedSlot = CleanPetSlotManager.ReleasePet(SlotPetActor, "StopAreaCare") == true
                    ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】数据: 清洗位回收 result=" .. tostring(releasedSlot) .. ", Pet=" .. tostring(SlotPetActor))
                else
                    ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】警告: 无法确定清洗宠物，改为按玩家兜底回收")
                end
                if not releasedSlot then
                    local releasedByController = CleanPetSlotManager.ReleaseByController(self, "StopAreaCare.按宠物未命中") -- 按玩家兜底回收数量
                    ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】数据: 按玩家兜底回收清洗位 count=" .. tostring(releasedByController))
                end
            end
            local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
            --[[ output log disabled ]]
            self:SetIgnoreMoveInput(false)
            if PlayerPawn then
                --[[ output log disabled ]]
                if PlayerPawn.CharacterMovement then
                    PlayerPawn.CharacterMovement:SetMovementMode(1)
                    --[[ output log disabled ]]
                else
                    --[[ output log disabled ]]
                end
            else
                ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】错误: PlayerPawn为空，仅恢复IgnoreMoveInput")
            end
            if PlayerPawn and self._AreaCareLockedPlayerRotationServer then
                local restoreRotationOk, restoreRotationError = pcall(function()
                    PlayerPawn:K2_SetActorRotation(self._AreaCareLockedPlayerRotationServer, true)
                end)
                ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】护理结束保持玩家原朝向: ok=" .. tostring(restoreRotationOk)
                    .. ", error=" .. tostring(restoreRotationError)
                    .. ", yaw=" .. tostring(self._AreaCareLockedPlayerRotationServer.Yaw))
            end
            self._AreaCareLockedPlayerRotationServer = nil
            if AreaCareType == "Play" then
                --[[ output log disabled ]]
                local StopRPC = GetAreaRideStopRPC(AreaRideType)
                if StopRPC and CF_KHDRPC[StopRPC] then
                    --[[ output log disabled ]]
                    CF_KHDRPC[StopRPC](self)
                else
                    --[[ output log disabled ]]
                end
            else
                --[[ output log disabled ]]
            end
            -- 停止喂食/清洁行为时，通知客户端停止护理动画
            if AreaCareType == "Feed" or AreaCareType == "Clean" then
                --[[ output log disabled ]]
                local CurrentPetActor = self._AreaCarePetActor or self._currentPetActor -- 优先使用本次护理绑定的宠物Actor
                if CurrentPetActor then
                    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientStopFeedAnimation", CurrentPetActor)
                    --[[ output log disabled ]]
                else
                    ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】错误: self._currentPetActor为空，无法停止喂食动画")
                end
            else
                --[[ output log disabled ]]
            end
            -- 喂食区：递减用餐区使用人数
            if AreaCareType == "Feed" then
                local WorkArea = self.WorkArea
                if WorkArea and WorkArea.UsedNum and WorkArea.UsedNum > 0 then
                    WorkArea.UsedNum = WorkArea.UsedNum - 1
                    --[[ output log disabled ]]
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
                        --[[ output log disabled ]]
                    else
                        --[[ output log disabled ]]
                        UGCAttributeSystem.SetGameAttributeValue(CurrentPetActor, "Behavior", 1)
                        --[[ output log disabled ]]
                    end
                else
                    ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】错误: self._currentPetActor为空，无法清理宠物Behavior")
                end
            end
            -- 服务端停止后通知客户端恢复入口UI并销毁残留的停止按钮
            if AreaCareType == "Feed" or AreaCareType == "Clean" or AreaCareType == "Play" then
                UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientAreaCareStopped", AreaCareType)
                --[[ output log disabled ]]
            end
            -- 只有玩家点击停止行为或自动计时完成后，才推进新手引导并传送到下一区域
            if AreaCareType == "Feed" or AreaCareType == "Clean" or AreaCareType == "Play" then
                if self.CurrentAreaCareType == AreaCareType and self._AreaCarePetActor then
                    NewPlayerTutorialRewardState.Checkpoint(self, AreaCareType)
                    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientTutorialCareCompleted", AreaCareType)
                end
                --[[ output log disabled ]]
            else
                ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】警告: 非新手引导护理类型，不同步新手引导，AreaCareType=" .. tostring(AreaCareType))
            end
            self._AreaCarePetActor = nil
            self.CurrentAreaCareType = nil
            self.CurrentAreaRideType = nil
        else
            --[[ output log disabled ]]
        end
    end)
    ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        --[[ output log disabled ]]
    else
        ugcprint("【CF_KHDRPC+ServerRPC_StopAreaCare】错误: " .. tostring(ErrorMessage))
    end
    --[[ output log disabled ]]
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
    --[[ output log disabled ]]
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
        --[[ output log disabled ]]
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
        --[[ output log disabled ]]
    end
    local restoreDelta = maxValue - currentValue -- 恢复到宠物上限所需的增量
    --[[ output log disabled ]]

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
    --[[ output log disabled ]]
    return success
end

--- 恢复宠物指定属性并在校验成功后发送 TiShi 提示。
---@param self UGCPlayerController_C 当前玩家控制器
---@param petActor AActor 目标宠物Actor
---@param attributeName string 当前状态属性名
---@return boolean bSuccess 是否恢复成功
local function RestorePetStatusAndNotify(self, petActor, attributeName)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    local restoreSuccess = RestorePetStatusToMax(petActor, attributeName) -- 通过宠物StatusChange恢复到宠物自身上限
    if restoreSuccess then
        local tipSent = NotifyPetStatusRestored(self, petActor, attributeName) -- 属性恢复成功后发送客户端TiShi提示
        --[[ output log disabled ]]
    else
        ugcprint("【CF_KHDRPC+RestorePetStatusAndNotify】错误: 属性恢复失败，不发送TiShi提示, AttributeName=" .. tostring(attributeName))
    end
    ugcprint("【CF_KHDRPC+RestorePetStatusAndNotify】=== [恢复属性并发送提示]完毕：" .. tostring(restoreSuccess and "成功" or "失败") .. " ===")
    return restoreSuccess
end

--- 按配置表固定点数增加宠物指定状态，增量不得超过宠物Actor记录的上限。
---@param petActor AActor 目标宠物Actor
---@param attributeName string 当前状态属性名
---@param addValue number 需要增加的点数（已按使用数量累计后的总点数）
---@return boolean success 是否增加成功
local function AddPetStatusByValue(petActor, attributeName, addValue)
    local maxAttributeName = PET_STATUS_MAX_ATTRIBUTE_MAP[attributeName] -- 当前状态对应的宠物上限属性名
    if not maxAttributeName then
        ugcprint("【CF_KHDRPC+AddPetStatusByValue】错误: 未知宠物状态属性，拒绝恢复 Attribute=" .. tostring(attributeName))
        return false
    end
    if not petActor then
        ugcprint("【CF_KHDRPC+AddPetStatusByValue】错误: petActor为空，拒绝恢复 Attribute=" .. tostring(attributeName))
        return false
    end
    if not petActor:HasAuthority() then
        ugcprint("【CF_KHDRPC+AddPetStatusByValue】错误: 当前不是服务端，拒绝恢复 Attribute=" .. tostring(attributeName))
        return false
    end
    if not petActor.StatusChange then
        ugcprint("【CF_KHDRPC+AddPetStatusByValue】错误: 宠物Actor缺少StatusChange，拒绝直接写入 Attribute=" .. tostring(attributeName))
        return false
    end

    local readOk, readResult = pcall(function()
        local currentValue = tonumber(UGCAttributeSystem.GetGameAttributeValue(petActor, attributeName)) or 0 -- 当前宠物状态值
        local maxValue = tonumber(UGCAttributeSystem.GetGameAttributeValue(petActor, maxAttributeName)) or 100 -- 宠物状态上限
        return { currentValue = currentValue, maxValue = maxValue }
    end)
    if not readOk then
        ugcprint("【CF_KHDRPC+AddPetStatusByValue】错误: 读取宠物状态或上限失败，Attribute=" .. tostring(attributeName) .. ", Error=" .. tostring(readResult))
        return false
    end

    local currentValue = tonumber(readResult.currentValue) or 0 -- 当前宠物状态值
    local maxValue = tonumber(readResult.maxValue) or 100 -- 宠物状态上限
    if maxValue <= 0 then
        maxValue = 100
    end
    local requestedAdd = tonumber(addValue) or 0 -- 配置表要求的恢复点数
    local actualAdd = math.min(requestedAdd, maxValue - currentValue) -- 实际可增加点数，超过上限部分截断
    if actualAdd < 0 then
        actualAdd = 0
    end
    ugcprint("【CF_KHDRPC+AddPetStatusByValue】关键数据: Attribute=" .. tostring(attributeName) .. ", CurrentValue=" .. tostring(currentValue) .. ", MaxValue=" .. tostring(maxValue) .. ", RequestedAdd=" .. tostring(requestedAdd) .. ", ActualAdd=" .. tostring(actualAdd))
    if actualAdd <= 0 then
        ugcprint("【CF_KHDRPC+AddPetStatusByValue】分支: 宠物状态已满或无有效恢复点数，跳过写入 Attribute=" .. tostring(attributeName))
        return true
    end

    local changeOk, changeResult = pcall(function()
        return petActor:StatusChange(actualAdd, attributeName)
    end)
    if not changeOk or changeResult == false then
        ugcprint("【CF_KHDRPC+AddPetStatusByValue】错误: StatusChange增量恢复失败，Attribute=" .. tostring(attributeName) .. ", Error=" .. tostring(changeResult))
        return false
    end
    ugcprint("【CF_KHDRPC+AddPetStatusByValue】出口: 增量恢复成功 Attribute=" .. tostring(attributeName) .. ", ActualAdd=" .. tostring(actualAdd))
    return true
end

--- 按配置表固定点数恢复宠物指定属性并在成功后发送 TiShi 提示。
---@param self UGCPlayerController_C 当前玩家控制器
---@param petActor AActor 目标宠物Actor
---@param attributeName string 当前状态属性名
---@param addValue number 需要增加的点数
---@return boolean bSuccess 是否恢复成功
local function AddPetStatusAndNotify(self, petActor, attributeName, addValue)
    local addSuccess = AddPetStatusByValue(petActor, attributeName, addValue) -- 按配置点数的属性恢复结果
    if addSuccess then
        local tipSent = NotifyPetStatusRestored(self, petActor, attributeName) -- 属性恢复成功后发送客户端TiShi提示
        ugcprint("【CF_KHDRPC+AddPetStatusAndNotify】数据: TipSent=" .. tostring(tipSent) .. ", Attribute=" .. tostring(attributeName))
    else
        ugcprint("【CF_KHDRPC+AddPetStatusAndNotify】错误: 属性增量恢复失败，不发送TiShi提示, Attribute=" .. tostring(attributeName))
    end
    ugcprint("【CF_KHDRPC+AddPetStatusAndNotify】=== [按点恢复属性并发送提示]完毕：" .. tostring(addSuccess and "成功" or "失败") .. " ===")
    return addSuccess
end

--- 校验目标宠物Actor是否属于当前玩家控制器，防止客户端提交其他玩家宠物进行结算。
---@param playerController UGCPlayerController_C 玩家控制器
---@param petActor AActor 待校验的目标宠物Actor
---@return boolean isOwnedPet 目标宠物是否属于当前玩家
local function IsOwnedPetActor(playerController, petActor)
    --[[ output log disabled ]]
    local hasAuthority = playerController and playerController:HasAuthority() == true -- 当前控制器是否具有服务端权限
    --[[ output log disabled ]]
    if not hasAuthority or not petActor then
        ugcprint("【CF_KHDRPC+IsOwnedPetActor】错误: 控制器端侧或宠物Actor无效")
        ugcprint("【CF_KHDRPC+IsOwnedPetActor】=== [校验宠物归属]完毕：失败 ===")
        return false
    end

    local petDataArr = playerController.PetDataArr -- 当前玩家控制器维护的宠物Actor追踪数组
    if petDataArr then
        local petCount = #petDataArr -- 宠物Actor追踪数组数量
        --[[ output log disabled ]]
        for petIndex = 1, petCount do -- petIndex为当前校验的宠物Actor追踪数组下标
            local ownedPetActor = petDataArr[petIndex] -- 当前遍历到的玩家宠物Actor
            if ownedPetActor == petActor then
                --[[ output log disabled ]]
                --[[ output log disabled ]]
                return true
            end
        end
    else
        --[[ output log disabled ]]
    end

    local warehouseData = playerController.WarehouseData -- 当前玩家控制器维护的宠物仓库数据
    if warehouseData then
        local warehouseCount = #warehouseData -- 宠物仓库数据数量
        --[[ output log disabled ]]
        for warehouseIndex = 1, warehouseCount do -- warehouseIndex为当前校验的宠物仓库数据下标
            local warehouseEntry = warehouseData[warehouseIndex] -- 当前遍历到的宠物仓库记录
            local ownedPetActor = warehouseEntry and warehouseEntry.PetActor or nil -- 当前仓库记录引用的玩家宠物Actor
            if ownedPetActor == petActor then
                --[[ output log disabled ]]
                --[[ output log disabled ]]
                return true
            end
        end
    else
        --[[ output log disabled ]]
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
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if not hasAuthority then
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 当前不是服务端，拒绝执行道具效果与扣除道具")
        --[[ output log disabled ]]
        return nil
    end
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self) -- 当前玩家Pawn，用于扣除已使用道具
    local itemConfig = BatchUseItemConfig.GetConfig(Type) -- 当前道具的服务端批量使用配置
    if not PlayerPawn then
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 玩家Pawn为空，拒绝结算")
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "玩家数据未就绪")
        --[[ output log disabled ]]
        return nil
    end
    if not Actor then
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 目标宠物Actor为空，拒绝结算")
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "请选择有效宠物")
        --[[ output log disabled ]]
        return nil
    end
    local isOwnedPetActor = IsOwnedPetActor(self, Actor) -- 目标宠物是否属于当前玩家
    if not isOwnedPetActor then
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 目标宠物归属校验失败，拒绝扣除与结算")
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "只能对自己的宠物使用道具")
        --[[ output log disabled ]]
        return nil
    end
    if not itemConfig then
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 不支持的道具类型, Type=" .. tostring(Type))
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "该道具暂不支持使用")
        --[[ output log disabled ]]
        return nil
    end

    local inventoryCallOk, inventoryResult = pcall(function() -- 服务端实时库存查询是否成功及查询结果
        return UGCBackpackSystemV2.GetItemCountV2(PlayerPawn, itemConfig.ItemID)
    end)
    local inventoryCount = inventoryCallOk and math.max(0, math.floor(tonumber(inventoryResult) or 0)) or 0 -- 服务端实时库存数量
    local actualUseCount = BatchUseItemConfig.ClampUseCount(Type, RequestedCount, inventoryCount) -- 服务端最终允许使用数量
    --[[ output log disabled ]]
    if not inventoryCallOk then
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 查询服务端实时库存异常, Error=" .. tostring(inventoryResult))
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "库存查询失败，请重试")
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】=== [服务端批量使用道具]完毕：库存查询失败 ===")
        return nil
    end
    if actualUseCount <= 0 then
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 服务端实时库存不足，不执行效果与扣除")
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "道具数量不足")
        --[[ output log disabled ]]
        return nil
    end

    local preparedBuffClass = nil -- 完美打工卡预加载的Buff类
    if itemConfig.PerfectWorkSecondsPerItem then
        local buffPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/Buffs/PWc.PWc_C') -- 完美打工卡Buff资源完整路径
        preparedBuffClass = UGCObjectUtility.LoadClass(buffPath)
        --[[ output log disabled ]]
        if not preparedBuffClass then
            ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 完美打工卡BuffClass预加载失败，不扣除库存")
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "道具资源未就绪，请重试")
            ugcprint("【CF_KHDRPC+ServerReceiveUseItem】=== [服务端批量使用道具]完毕：资源失败 ===")
            return nil
        end
    end
    if itemConfig.WorkRewardMultiplier then
        local behavior = UGCAttributeSystem.GetGameAttributeValue(Actor, "Behavior") -- 当前宠物行为状态
        --[[ output log disabled ]]
        if behavior ~= 3 then
            --[[ output log disabled ]]
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "该宠物未在打工")
            ugcprint("【CF_KHDRPC+ServerReceiveUseItem】=== [服务端批量使用道具]完毕：前置条件失败 ===")
            return nil
        end
    end

    -- 经验类道具在扣除库存前检查权威绑定：未知/旧会话 Actor 明确失败，不扣卡。
    if (itemConfig.ExpPerItem or itemConfig.WorkRewardMultiplier) and not ExpLevelUp.IsRegistered(self, Actor) then
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 经验类道具目标宠物未在当前会话登记权威进度，不扣除库存, Type=" .. tostring(Type))
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "宠物数据未就绪，请重试")
        return nil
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
    --[[ output log disabled ]]
    if not afterCountCallOk or effectUseCount <= 0 then
        ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 无法确认服务端实际扣除数量，不执行道具效果")
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "道具扣除未确认，请检查背包")
        --[[ output log disabled ]]
        return nil
    end

    local effectSuccess = false -- 本次道具效果是否完整执行成功
    local effectCallOk, effectError = pcall(function() -- 道具效果执行是否发生Lua异常及错误信息
        if itemConfig.ExpPerItem then
            local totalExp = itemConfig.ExpPerItem * effectUseCount -- 本次批量增加的宠物经验
            -- 经验卡统一走权威经验结算：宠物等级没有硬性上限（100 级后按 GetRequiredExp 线性成长），
            -- 不再按旧版 100 级截断折算金币，否则 100 级以上使用经验卡会既不升级也不加经验。
            local expApplied, expDetail = ExpLevelUp.ApplyExperience(self, Actor, totalExp)
            if not expApplied then
                ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 宠物经验权威结算未完成, Detail=" .. tostring(expDetail) .. ", TotalExp=" .. tostring(totalExp))
            end
            local petLevel = tonumber((ExpLevelUp.GetAuthoritativeValues(self, nil, Actor))) or tonumber(UGCAttributeSystem.GetGameAttributeValue(Actor, "Level")) or 1 -- 结算后的宠物等级（权威优先，Actor 仅最后兜底），仅用于日志
            ugcprint("【CF_KHDRPC+ServerReceiveUseItem】数据: 经验卡使用, PetLevel=" .. tostring(petLevel) .. ", TotalExp=" .. tostring(totalExp) .. ", ExpApplied=" .. tostring(expApplied) .. ", Detail=" .. tostring(expDetail))
            effectSuccess = expApplied == true
        elseif itemConfig.RestoreAttributes then
            local allRestoreSuccess = true -- 所有宠物状态恢复是否成功
            local restoreValuePerItem = tonumber(itemConfig.RestoreValuePerItem) or 0 -- 配置表要求的单个恢复点数，为0表示恢复到上限
            for _, attributeName in ipairs(itemConfig.RestoreAttributes) do -- attributeName为当前需要恢复的宠物属性名
                local restoreSuccess -- 当前属性恢复结果
                if restoreValuePerItem > 0 then
                    local totalAddValue = restoreValuePerItem * effectUseCount -- 按使用数量累计的配置恢复点数
                    restoreSuccess = AddPetStatusAndNotify(self, Actor, attributeName, totalAddValue)
                else
                    restoreSuccess = RestorePetStatusAndNotify(self, Actor, attributeName) -- 未配置点数时维持恢复到上限的旧行为
                end
                if not restoreSuccess then
                    allRestoreSuccess = false
                end
            end
            effectSuccess = allRestoreSuccess
            --[[ output log disabled ]]
        elseif itemConfig.ShitAutoCleanSecondsPerItem then
            local addSeconds = itemConfig.ShitAutoCleanSecondsPerItem * effectUseCount -- 本次批量续期的秒数
            local activateOk, activateEndTime = WorkTimedCardHelper.ActivateShitAutoCleanCard(PlayerPawn, addSeconds) -- 宠物清理卡激活结果
            ugcprint("【CF_KHDRPC+ServerReceiveUseItem】数据: ShitAutoCleanActivateOk=" .. tostring(activateOk) .. ", EndTime=" .. tostring(activateEndTime) .. ", AddSeconds=" .. tostring(addSeconds))
            effectSuccess = activateOk == true
            if effectSuccess then
                UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", WorkTimedCardHelper.PET_CLEAN_CARD_ACTIVE_TIP)
                pcall(function()
                    local PetWheelService = require("Script.Common.PetWheelService")
                    if PetWheelService and PetWheelService.BuildClientSyncPayload then
                        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientSyncPhase2State", PetWheelService.BuildClientSyncPayload(self))
                    end
                end)
            else
                UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", WorkTimedCardHelper.PET_CLEAN_CARD_FAIL_TIP)
            end
        elseif itemConfig.PerfectWorkSecondsPerItem then
            local timeStamp = TimeUtils.GetCurrentTimeSec() -- 当前服务端时间戳
            local currentExpireTime = tonumber(UGCAttributeSystem.GetGameAttributeValue(Actor, "WorkPerfectCard")) or 0 -- 当前完美打工卡到期时间
            local baseExpireTime = currentExpireTime < timeStamp and timeStamp or currentExpireTime -- 续期计算基准时间
            local addedSeconds = itemConfig.PerfectWorkSecondsPerItem * effectUseCount -- 本次批量增加的持续秒数
            local newExpireTime = baseExpireTime + addedSeconds -- 批量使用后的到期时间
            UGCAttributeSystem.SetGameAttributeValue(Actor, "WorkPerfectCard", newExpireTime)
            UGCPersistEffectSystem.AddBuffByClass(Actor, preparedBuffClass)
            effectSuccess = true
            --[[ output log disabled ]]
        elseif itemConfig.WorkRewardMultiplier then
            local baseGold = tonumber(UGCAttributeSystem.GetGameAttributeValue(Actor, "BaseWorkGold")) or 0 -- 宠物基础打工金币
            local baseExp = tonumber(UGCAttributeSystem.GetGameAttributeValue(Actor, "BaseWorkExp")) or 0 -- 宠物基础打工经验
            local goldRate = tonumber(UGCAttributeSystem.GetGameAttributeValue(Actor, "GoldRate")) or 1 -- 宠物金币倍率
            local expRate = tonumber(UGCAttributeSystem.GetGameAttributeValue(Actor, "ExpRate")) or 1 -- 宠物经验倍率
            local sweepMultiplier = itemConfig.WorkRewardMultiplier * effectUseCount
            local totalGold, totalExp = PetProgressionCalc.ComputeFinalWorkReward(
                self,
                Actor,
                baseGold * sweepMultiplier,
                baseExp * sweepMultiplier,
                goldRate,
                expRate,
                1.0,
                { isOffline = false, allowTemple3Crit = false }
            ) -- 本次批量扫荡获得金币与经验（同源表 21 算子）
            local playerGold = tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "Gold")) or 0 -- 玩家当前金币
            UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "Gold", playerGold + totalGold)
            local sweepExpApplied, sweepExpDetail = ExpLevelUp.ApplyExperience(self, Actor, totalExp)
            if not sweepExpApplied then
                ugcprint("【CF_KHDRPC+ServerReceiveUseItem】错误: 扫荡经验权威结算未完成, Detail=" .. tostring(sweepExpDetail) .. ", TotalExp=" .. tostring(totalExp))
            end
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
            --[[ output log disabled ]]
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
    --[[ output log disabled ]]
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
        --[[ output log disabled ]]
        return
    end
    local PlayerCharacter = UGCPlayerControllerSystem.GetPlayerCharacter(self)
    if not PlayerCharacter then
        --[[ output log disabled ]]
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
    --[[ output log disabled ]]
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器是否具有服务端权限
    --[[ output log disabled ]]
    if hasAuthority then
        --[[ output log disabled ]]
        local selfPlayerKey = UGCGameSystem.GetPlayerKeyByPlayerController(self) -- 当前玩家 PlayerKey
        local playerUID = UGCGameSystem.GetUIDByPlayerController(self) -- 加载完成阶段已就绪的玩家 UID
        local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self) -- 当前玩家 Pawn
        local resetOk = ControllerExitGame.ResetPlayerArchiveSaveState(playerUID, "CF_KHDRPC.Server_SendLoad") -- UID 就绪后的本轮存档状态重置结果
        --[[ output log disabled ]]
        UGCGameSystem.SendModeCustomEvent("PlayerMSEvent", selfPlayerKey)
        UGCGameSystem.SendModeCustomEvent("PlayerComeBack", selfPlayerKey)
        if not self._OnBuyPetDelegateBound then
            UGCCommoditySystem.BuyUGCCommodityResultDelegate:Add(self.OnBuyPet, self)
            self._OnBuyPetDelegateBound = true
        end
        -- 购买到账回执：每个控制器只绑定一次官方虚拟物品结果委托，重复 Server_SendLoad 不重绑。
        if not self._ShopReceiptDelegateBound then
            local virtualItemManager = UGCGamePartSystem.GetGamePartGlobalActor("VirtualItemManager") -- 官方虚拟物品全局管理器
            local delegateBound = false -- 本次绑定是否成功
            if virtualItemManager and virtualItemManager.AddItemResultDelegate then
                local bindOk, bindError = pcall(function()
                    virtualItemManager.AddItemResultDelegate:Add(CF_KHDRPC.OnShopPurchaseVirtualItemResult, self)
                end)
                if bindOk then
                    delegateBound = true
                    self._ShopReceiptManager = virtualItemManager
                else
                    ugcprint("【CF_KHDRPC+Server_SendLoad】错误: 绑定购买到账委托失败, Error=" .. tostring(bindError))
                end
            else
                ugcprint("【CF_KHDRPC+Server_SendLoad】分支: VirtualItemManager 未就绪，购买回执暂不可用")
            end
            self._ShopReceiptDelegateBound = delegateBound
        end
        if PlayerPawn then
            UGCPlayerPawnSystem.SetIsInvincible(PlayerPawn, true)
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
        if resetOk then
            CF_KHDRPC.ServerRPC_TitleBook(self, "sync", "")
            local title = require("Script.Common.Utils.TitleSystem").GetProgressionBonuses(self)
            if title.effects.GlobalBroadcast and PlayerPawn and not self.TitleArrivalSent then
                self.TitleArrivalSent = true
                local name = TryCall(function() return UGCPawnAttrSystem.GetPlayerName(PlayerPawn) end, "宠物训练师")
                for _, pc in pairs(UGCGameSystem.GetAllPlayerController() or {}) do
                    UnrealNetwork.CallUnrealRPC(pc, pc, "FWDRPC_Call", "ClientShowTiShi", "欢迎「星海大亨」" .. tostring(name) .. " 来到宠物乐园")
                end
            end
            --[[ output log disabled ]]
        else
            ugcprint("【CF_KHDRPC+Server_SendLoad】分支: UID仍未就绪，未创建0键；后续保存失败日志将暴露该问题")
        end
        pcall(function()
            local PetWheelService = require("Script.Common.PetWheelService")
            local payload = PetWheelService.BuildClientSyncPayload(self)
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientSyncPhase2State", payload)
        end)
        pcall(function()
            local offers=require("Script.Common.PetShopRecommendation")
            offers.Push(self,{Kind="Init",Committed=true})
            offers.Area(self)
            require("Script.Common.ShopItemService").Login(self)
        end)
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
        --[[ output log disabled ]]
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
    --[[ output log disabled ]]
    return ownedPetKeys
end

--- 服务端按所有宠物统一池随机购买，过滤已拥有宠物。
---@param self UGCPlayerController_C 玩家控制器。
---@param RowName string 请求的宠物蛋类型。
---@return nil 无返回值。
function CF_KHDRPC.ServerRPC_BuyPetFromPool(self, RowName)
    --[[ output log disabled ]]
    if not self then
        ugcprint("【CF_KHDRPC+ServerRPC_BuyPetFromPool】错误: self为空，拒绝购买")
        return
    end
    local hasAuthority = self:HasAuthority() -- 当前RPC是否在服务端执行。
    --[[ output log disabled ]]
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
    --[[ output log disabled ]]
    if not priceReadOk or not coinShopRowData then
        ugcprint("【CF_KHDRPC+ServerRPC_BuyPetFromPool】错误: CoinShop行读取失败，拒绝购买, RowName=" .. tostring(RowName))
        return
    end
    local serverPrice = tonumber(coinShopRowData.Price) -- 服务端从CoinShop读取的权威单价。
    if not serverPrice or serverPrice <= 0 then
        ugcprint("【CF_KHDRPC+ServerRPC_BuyPetFromPool】错误: CoinShop价格无效，拒绝购买, Price=" .. tostring(coinShopRowData.Price))
        return
    end
    --[[ output log disabled ]]

    -- 限购检查（DJCWD / ZJCWD）
    if RowName == "DJCWD" or RowName == "ZJCWD" then
        local purchaseFlags = self.CoinShop and self.CoinShop.DJJYK or 0
        local targetFlag = (RowName == "DJCWD") and 1 or 2
        if purchaseFlags % (targetFlag * 2) >= targetFlag then
            --[[ output log disabled ]]
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "该商品已售罄")
            return
        end
    end

    local currentGold = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "Gold") or 0
    if currentGold < serverPrice then
        --[[ output log disabled ]]
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "金币不足")
        return
    end

    local petPoolTableName = (RowName == "CSCWD") and "CSCWD" or "GJCWD" -- 低级、中级和高级金币蛋统一使用高级池，仓鼠蛋保留独立宠物池。
    --[[ output log disabled ]]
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
                --[[ output log disabled ]]
            else
                --[[ output log disabled ]]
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

    -- 买蛋开蛋：来源标志=false，关闭孵化界面不启动新手引导
    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientOpenChongWuChouQu", modelName, petName, false)
end

local function RestoreMovementBeforeTutorialTeleport(self)
    if not self then
        return
    end

    --[[ output log disabled ]]
    pcall(function() self:SetIgnoreLookInput(false) end)
    self:SetIgnoreMoveInput(false)
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
    if PlayerPawn and PlayerPawn.CharacterMovement then
        PlayerPawn.CharacterMovement:SetMovementMode(1)
        PlayerPawn.CharacterMovement.GravityScale = 1
        PlayerPawn.CharacterMovement.bOrientRotationToMovement = true
        --[[ output log disabled ]]
    elseif PlayerPawn then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
end

-- 记录传送前处于跟随状态的宠物及其稳定槽位。
-- 传送接口只移动玩家Pawn，不会自动移动宠物Actor，因此需要在传送完成后补回位置。
local function CaptureFollowPetsForMapTeleport(self)
    if not self or not self:HasAuthority() then
        return {}
    end

    local playerPawn = GetCareZonePlayerPawn(self)
    if not playerPawn then
        ugcprint("【CF_KHDRPC+CaptureFollowPetsForMapTeleport】错误: 无法获取玩家Pawn")
        return {}
    end

    local playerLocation = nil
    local locationOk = pcall(function()
        playerLocation = playerPawn:K2_GetActorLocation()
    end)
    if not locationOk or not playerLocation then
        ugcprint("【CF_KHDRPC+CaptureFollowPetsForMapTeleport】错误: 无法读取玩家位置")
        return {}
    end

    local captured = {}
    local seen = {}
    local function capturePet(petActor, slotIndex)
        if not petActor or seen[petActor] then
            return
        end
        seen[petActor] = true
        local behavior = tonumber(UGCAttributeSystem.GetGameAttributeValue(petActor, "Behavior")) or 0
        if behavior ~= 1 or petActor.IsWorking == true then
            return
        end
        local petLocation = nil
        local petLocationOk = pcall(function()
            petLocation = petActor:K2_GetActorLocation()
        end)
        if not petLocation then
            ugcprint("【CF_KHDRPC+CaptureFollowPetsForMapTeleport】错误: 无法读取跟随宠物位置, Pet=" .. tostring(petActor) .. ", ok=" .. tostring(petLocationOk))
            return
        end
        table.insert(captured, {
            Actor = petActor,
            SlotIndex = slotIndex,
        })
        ugcprint("【CF_KHDRPC+CaptureFollowPetsForMapTeleport】记录跟随宠物: Pet=" .. tostring(petActor) .. ", Behavior=1, SlotIndex=" .. tostring(slotIndex))
    end

    local petList = PetSkillTargetHelper.GetPetActorList(self)
    for petIndex, petActor in ipairs(petList) do
        capturePet(petActor, petIndex)
    end
    capturePet(self._currentPetActor, nil)
    if self.PetStateUI then
        capturePet(self.PetStateUI.PetActor, nil)
    end
    return captured
end

-- 玩家传送完成后，将传送前记录的跟随宠物放到玩家的新位置附近，并恢复跟随行为树。
local function TeleportCapturedFollowPets(self, capturedPets, playerLocation)
    if not self or not self:HasAuthority() or not capturedPets or #capturedPets == 0 or not playerLocation then
        return
    end
    for _, entry in ipairs(capturedPets) do
        local petActor = entry.Actor
        local behavior = tonumber(UGCAttributeSystem.GetGameAttributeValue(petActor, "Behavior")) or 0
        if petActor and behavior == 1 and petActor.IsWorking ~= true then
            local moveOk, moveError = pcall(function()
                petActor:ApplyBehaviorFollowState(entry.SlotIndex, true, true, playerLocation)
            end)
            ugcprint("【CF_KHDRPC+TeleportCapturedFollowPets】跟随宠物恢复队形: Pet=" .. tostring(petActor) .. ", Behavior=" .. tostring(behavior) .. ", SlotIndex=" .. tostring(entry.SlotIndex) .. ", ok=" .. tostring(moveOk) .. ", error=" .. tostring(moveError))
        end
    end
end

-- 传送前清理所有护理/娱乐/打工状态，避免宠物和玩家动作残留在原区域。
local function ResetPetsAndCareStateForMapTeleport(self)
    if not self or not self:HasAuthority() then
        return
    end

    ClearAreaCareTimer(self, "地图传送前清理区域护理")
    local releasedCleanSlots = CleanPetSlotManager.ReleaseByController(self, "MapTeleport") -- 传送前回收本玩家全部清洗位
    if releasedCleanSlots > 0 then
        ugcprint("【CF_KHDRPC+ResetPetsAndCareStateForMapTeleport】数据: 清洗位回收数量=" .. tostring(releasedCleanSlots))
    end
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
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
    end
    self.CurrentAreaCareType = nil
    self.CurrentAreaRideType = nil

    -- 传送不再按位置派发清空护理区资格：护理区计数已改由持续性盒采样结算，
    -- 同盒传送或传送失败不应人工清空 ActiveCareZoneCounts、LastEnteredCareZone 与当前护理技能。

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
                --[[ output log disabled ]]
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
        --[[ output log disabled ]]
    end
end

--- 服务端执行新手引导区域传送，并按区域配置决定是否添加多人分散偏移及设置旋转。
--- @param self UGCPlayerController_C 玩家控制器
--- @param areaName string 目标区域名称，支持Feed、Clean、Play、Work、SurpriseBox
--- @return boolean teleported 是否完成传送调用
function CF_KHDRPC.ServerRPC_TutorialTeleport(self, areaName)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if not self then
        ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】错误: self为空，无法执行传送")
        return false
    end

    local authorityOk, hasAuthority = pcall(function() -- 读取当前RPC端侧权限
        return self:HasAuthority()
    end)
    --[[ output log disabled ]]
    if not authorityOk then
        ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】错误: HasAuthority读取失败，拒绝传送")
        return false
    elseif hasAuthority then
        --[[ output log disabled ]]
    else
        ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】分支: 异常客户端端侧，禁止执行服务端传送API")
        return false
    end

    if not NewPlayerTutorialRewardState.CanTravel(self, areaName) then return false end
    local targetPosition = TUTORIAL_TELEPORT_POSITIONS[areaName] -- 当前区域基础坐标
    if not targetPosition then
        ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】错误: 未知目标区域，areaName=" .. tostring(areaName))
        return false
    end

    RestoreMovementBeforeTutorialTeleport(self)
    local capturedFollowPets = CaptureFollowPetsForMapTeleport(self)
    ResetPetsAndCareStateForMapTeleport(self)
    local offsetX, offsetY, playerId, slotIndex = GetTutorialTeleportOffset(self) -- 当前玩家多人分散偏移
    local applyPlayerOffset = targetPosition.ApplyPlayerOffset ~= false -- 当前区域是否应用多人分散偏移
    local maxOffset = tonumber(targetPosition.MaxOffset) or TUTORIAL_TELEPORT_MAX_OFFSET -- 当前区域允许的偏移上限
    local clampedOffsetX = math.max(-maxOffset, math.min(maxOffset, offsetX or 0)) -- 钳制后的X偏移
    local clampedOffsetY = math.max(-maxOffset, math.min(maxOffset, offsetY or 0)) -- 钳制后的Y偏移
    local targetX = targetPosition.X + (applyPlayerOffset and clampedOffsetX or 0) -- 按区域配置计算最终X坐标
    local targetY = targetPosition.Y + (applyPlayerOffset and clampedOffsetY or 0) -- 按区域配置计算最终Y坐标
    local targetZ = targetPosition.Z -- 目标 Actor 中心 Z（区域表里默认给的已是中心高度）
    local standSurfaceZ = nil -- 区域表若给的是「脚底站立面」，这里记录原始值用于日志核对
    if targetPosition.ZIsStandingSurface == true then
        -- 站立面高度不是 Actor 中心高度：玩家胶囊半高 88，直接把中心放到站立面上会让胶囊嵌进地面，
        -- 表现为「先沉下去、下一帧被物理顶上来」（与清洗宠物落位同一个坑，勿改回直接使用该 Z）。
        standSurfaceZ = tonumber(targetPosition.Z) or 0
        targetZ = standSurfaceZ + PLAYER_CAPSULE_HALF_HEIGHT
    end
    local teleportOk, teleportError = pcall(function() -- 服务端官方传送API保护
        UGCPlayerControllerSystem.TeleportTo(self, targetX, targetY, targetZ)
        if targetPosition.Roll ~= nil and targetPosition.Pitch ~= nil and targetPosition.Yaw ~= nil then
            local targetRotation = Rotator.New(targetPosition.Roll, targetPosition.Pitch, targetPosition.Yaw) -- 策划指定的目标控制旋转
            UGCPlayerControllerSystem.SetControlRotation(self, targetRotation)
        end
    end)
    ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】数据: self=" .. tostring(self) .. ", HasAuthority=true, areaName=" .. tostring(areaName) .. ", playerId=" .. tostring(playerId) .. ", slotIndex=" .. tostring(slotIndex) .. ", applyPlayerOffset=" .. tostring(applyPlayerOffset) .. ", targetX=" .. tostring(targetX) .. ", targetY=" .. tostring(targetY) .. ", targetZ=" .. tostring(targetZ) .. ", standSurfaceZ=" .. tostring(standSurfaceZ) .. ", targetRoll=" .. tostring(targetPosition.Roll) .. ", targetPitch=" .. tostring(targetPosition.Pitch) .. ", targetYaw=" .. tostring(targetPosition.Yaw) .. ", teleportOk=" .. tostring(teleportOk) .. ", teleportError=" .. tostring(teleportError))
    if not teleportOk then
        ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】错误: UGCPlayerControllerSystem.TeleportTo调用失败")
        return false
    end
    if areaName == "Feed" then NewPlayerTutorialRewardState.Checkpoint(self, "Start") end
    local playerPawnAfterTeleport = GetCareZonePlayerPawn(self)
    local playerLocationAfterTeleport = nil
    if playerPawnAfterTeleport then
        pcall(function()
            playerLocationAfterTeleport = playerPawnAfterTeleport:K2_GetActorLocation()
        end)
    end
    local workYaw
    if areaName == "Work" then
        workYaw = FaceWorkCenter(self, playerPawnAfterTeleport, 1, playerLocationAfterTeleport or {X=targetX,Y=targetY})
    end
    if playerLocationAfterTeleport then
        local dx = tonumber(playerLocationAfterTeleport.X) - targetX -- 落点与目标X偏差
        local dy = tonumber(playerLocationAfterTeleport.Y) - targetY -- 落点与目标Y偏差
        local flatDist = math.sqrt((dx or 0) * (dx or 0) + (dy or 0) * (dy or 0)) -- 落点与目标水平距离
        ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】数据: 传送后实际落点 X=" .. tostring(playerLocationAfterTeleport.X)
            .. ", Y=" .. tostring(playerLocationAfterTeleport.Y) .. ", Z=" .. tostring(playerLocationAfterTeleport.Z)
            .. ", 目标X=" .. tostring(targetX) .. ", 目标Y=" .. tostring(targetY)
            .. ", 水平偏差=" .. tostring(flatDist))
        if standSurfaceZ ~= nil then
            -- 站立面区域：回读玩家胶囊底部，应正好落在站立面上（偏差≈0 说明没有被平台顶起来）
            local landedBottomZ = (tonumber(playerLocationAfterTeleport.Z) or 0) - PLAYER_CAPSULE_HALF_HEIGHT -- 回读的胶囊底部
            ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】数据: 清洁区落点核对 standSurfaceZ=" .. tostring(standSurfaceZ)
                .. ", 回读胶囊底部Z=" .. tostring(landedBottomZ)
                .. ", 底部相对站立面偏差=" .. tostring(landedBottomZ - standSurfaceZ))
        end
        if areaName == "Clean" then
            ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】提示: 清洁区传送点在 QLQY_11 触发盒外约 276 单位（盒半长 25），需玩家向西南走进触发盒才会出现清洁技能")
        end
    else
        ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】错误: 传送后无法读取玩家实际落点，无法核对是否在区域触发盒内")
    end
    TeleportCapturedFollowPets(self, capturedFollowPets, playerLocationAfterTeleport or { X = targetX, Y = targetY, Z = targetZ })
    local clientRestoreOk, clientRestoreError = pcall(function()
        RestoreClientAfterTeleport(self, workYaw)
    end)
    ugcprint("【CF_KHDRPC+ServerRPC_TutorialTeleport】客户端移动状态恢复RPC: ok=" .. tostring(clientRestoreOk) .. ", error=" .. tostring(clientRestoreError))
    --[[ output log disabled ]]
    return true
end

--- 服务端RPC：首次领养宠物（从DJCWD低级宠物池免费随机抽取一只）
--- 客户端点击FirstAdoptPet的Button_39时调用 → 免费抽宠 → 设置FirstAdoptPet=false → 立即存档 → 通知客户端打开抽取UI
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_FirstAdoptPet(self)
    --[[ output log disabled ]]
    if not self:HasAuthority() then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return
    end
    if self.FirstAdoptPet ~= true then
        ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】分支: 首次领养资格已使用，拒绝重复领养及重复建立教程奖励资格, self=" .. tostring(self) .. ", HasAuthority=true, FirstAdoptPet=" .. tostring(self.FirstAdoptPet))
        return
    end
    --[[ output log disabled ]]

    -- 首次领养随机结果在首次持久化前冻结：同会话重试必须复用同一只，不能重抽或再生成第二只。
    local frozenSelection = self._FirstAdoptSelection -- 已冻结的首次领养选择
    local selectedPet = nil -- 本次使用的宠物池行
    if type(frozenSelection) == "table" and tostring(frozenSelection.PetPath or "") ~= "" then
        selectedPet = frozenSelection
        ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】分支: 复用已冻结的首次领养选择, Id=" .. tostring(frozenSelection.Id) .. ", Path=" .. tostring(frozenSelection.PetPath))
    else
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
                        break
                    end
                end
                if not owned then
                    table.insert(availablePets, rowData)
                end
            end
        end
        if #availablePets <= 0 then
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "所有宠物已拥有")
            return
        end

        -- 初始抽奖恢复为随机抽取；如需临时固定宠物，可在此处增加指定路径匹配逻辑。
        math.randomseed(UGCGameSystem.GetServerTimeSec())
        local randomIndex = math.random(1, #availablePets)
        selectedPet = availablePets[randomIndex]
        self._FirstAdoptSelection = {
            Id = selectedPet.Id,
            PetPath = selectedPet.PetPath or "",
            Texture = selectedPet.Texture or "",
            Name = selectedPet.Name or "",
            ModelName = selectedPet.ModelName or "",
        }
        ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】关键数据: 已冻结首次领养选择, Id=" .. tostring(selectedPet.Id) .. ", Path=" .. tostring(selectedPet.PetPath))
    end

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
    local spawnOk, petActor = pcall(function() -- 首次宠物生成及仓库登记保护
        return PlayerState:SpawnPet(petPath, { X = 0, Y = 0, Z = 0 }, { X = 1.0, Y = 1.0, Z = 1.0 }, petName, iconTexture, charmValue, modelName)
    end)
    if not spawnOk or not petActor then
        -- 关键修复：首次宠物没有确认登记时不得写 FirstAdoptPet=false，也不得继续开蛋。
        ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】错误: 首次宠物生成失败，保持首次领养资格, SpawnOk=" .. tostring(spawnOk) .. ", PetActor=" .. tostring(petActor) .. ", Error=" .. tostring(petActor) .. ", petPath=" .. tostring(petPath))
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "首次领养失败，请稍后重试")
        return
    end
    self._TutorialFirstPetPath = petPath
    ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】关键数据: 首次宠物已登记, PetActor=" .. tostring(petActor) .. ", Path=" .. tostring(petPath))

    -- 将Id加入已拥有列表
    if selectedPet.Id ~= nil then
        table.insert(self._ownedPetIds, selectedPet.Id)
    end
    --[[ output log disabled ]]

    -- 设置FirstAdoptPet=false并立即存档（通过 IncludeFirstPet 保证首宠快照与教程状态原子提交）
    self.FirstAdoptPet = false
    local adopted = NewPlayerTutorialRewardState.NewAdopted(nil)
    NewPlayerTutorialRewardState.SetControllerState(self, adopted)
    self._NewPlayerTutorialRewardGranted = false -- 本局新手教程奖励是否已经发放
    local archiveUpdateOk, archiveUpdateReason = ControllerExitGame.UpdatePlayerArchive(self, "FirstAdoptPet", function(PlayerData, playerUID)
        PlayerData["FirstAdoptPet"] = false
        if not NewPlayerTutorialRewardState.IncludeFirstPet(self, PlayerData) then return false end
        if not PlayerData.NewPlayerTutorialState then PlayerData.NewPlayerTutorialState = adopted end
        ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】关键数据: UID=" .. tostring(playerUID) .. ", FirstAdoptPet=false")
        return true
    end) -- 首次领养状态的串行存档更新结果
    if archiveUpdateOk then
        self._TutorialFirstPetPath = nil
        self._FirstAdoptSelection = nil
    else
        ugcprint("【CF_KHDRPC+ServerRPC_FirstAdoptPet】错误: 首次领养状态存档失败，本局保留运行态与冻结选择供重试, reason=" .. tostring(archiveUpdateReason))
    end
    --[[ output log disabled ]]

    -- 通知客户端打开抽取UI（首次领养来源标志=true：孵化结果关闭后才允许启动新手引导）
    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientOpenChongWuChouQu", modelName, petName, true)
    --[[ output log disabled ]]

    --[[ output log disabled ]]
end

--- 服务端RPC：完成或跳过新手教程后发放一次性金币奖励。
--- @param self UGCPlayerController_C 玩家控制器
--- @param claimReason string 领奖原因，支持complete或skip
--- @return boolean granted 是否成功发放奖励
function CF_KHDRPC.ServerRPC_ClaimTutorialReward(self, claimReason)
    if not self or not self:HasAuthority() or self._TutorialClaimBusy then return false end
    local step = NewPlayerTutorialRewardState.RequiredStep(self)
    if claimReason == "skip" then
        -- 仅为确实存在的新手状态开放结束或幂等重试；完整通关检查不变。
        if not NewPlayerTutorialRewardState.Get(self) then return false end
    else
        if claimReason ~= "complete" or (step and step ~= 7) then return false end
    end
    self._TutorialClaimBusy = true
    local called, ok, reason, pet, gold = pcall(NewPlayerTutorialRewardState.Claim, self, claimReason, "TutorialPanel")
    self._TutorialClaimBusy = nil
    if not called then
        ugcprint("【Tutorial+Claim】" .. tostring(ok))
        ok, reason = false, "ClaimError"
    end
    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientTutorialRewardResult",
        ok == true, tostring(reason or ""), tostring(pet or ""), tostring(gold or ""))
    return ok == true
end

function CF_KHDRPC.ServerRPC_TutorialPick(self, area, index)
    return NewPlayerTutorialRewardState.Pick(self, area, index)
end

--- 服务端RPC：从金币商城购买物品
--- 金币校验 → 扣除金币 → 添加物品到背包
--- @param self UGCPlayerController_C 玩家控制器
--- @param ItemID number 物品ID
--- @param Count number 购买数量
--- @param TotalPrice number 总价
function CF_KHDRPC.ServerRPC_BuyItemFromCoinShop(self, ItemID, Count, TotalPrice)
    --[[ output log disabled ]]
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
    -- 【项5】购买前置容量拦截：背包已满且无目标堆叠时禁止扣金币，避免扣币不到账
    local buyBlocked, buyTip = BackpackCapacityHelper.CheckGrantBlocked(PlayerPawn, ItemID)
    if buyBlocked then
        ugcprint("【CF_KHDRPC+ServerRPC_BuyItemFromCoinShop】分支: 背包已满或状态异常，拦截金币购买, ItemID=" .. tostring(ItemID) .. ", Count=" .. tostring(Count))
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", buyTip)
        return
    end
    local newGold = currentGold - TotalPrice
    UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "Gold", newGold)
    -- 先记发放前数量，AddItemV2 官方返回缺失时用它做前后差，避免假报成功。
    local beforeCount = nil -- 发放前背包数量
    local beforeOk, beforeResult = pcall(function()
        return UGCBackpackSystemV2.GetItemCountV2(PlayerPawn, ItemID)
    end)
    if beforeOk then
        beforeCount = tonumber(beforeResult)
    end
    -- 金币商店走实体背包发放：回执只按金币实体 BackpackItemID 集合匹配，不参与官方虚拟事件。
    -- 官方 AddItemV2 是否会同步触发 Source=Buy 委托没有运行时证据，本批不假设；虚拟回执只认原 VirtualItemID，
    -- 实体ID 不会落入虚拟集合，因此不做全局时间抑制也不会把金币购买误判成虚拟到账。
    local addOk, addResult = pcall(UGCBackpackSystemV2.AddItemV2, PlayerPawn, ItemID, Count) -- 官方发放结果
    if not addOk then
        ugcprint("【CF_KHDRPC+ServerRPC_BuyItemFromCoinShop】错误: AddItemV2执行异常，不展示获得弹窗, ItemID=" .. tostring(ItemID) .. ", Error=" .. tostring(addResult))
        return
    end
    local addedCount = tonumber(addResult) -- 官方返回的实际添加数量
    if addedCount == nil then
        local afterOk, afterResult = pcall(function()
            return UGCBackpackSystemV2.GetItemCountV2(PlayerPawn, ItemID)
        end)
        local afterCount = afterOk and tonumber(afterResult) or nil
        if beforeCount ~= nil and afterCount ~= nil then
            addedCount = afterCount - beforeCount
        end
    end
    if addedCount == nil or addedCount < 0 or addedCount > Count then
        ugcprint("【CF_KHDRPC+ServerRPC_BuyItemFromCoinShop】错误: 到账数量不可确认，不展示获得弹窗, ItemID=" .. tostring(ItemID) .. ", Count=" .. tostring(Count) .. ", AddedCount=" .. tostring(addedCount) .. ", BeforeCount=" .. tostring(beforeCount))
        return
    end
    local actualCount = math.floor(addedCount) -- 本次真实到账数量
    if actualCount <= 0 then
        ugcprint("【CF_KHDRPC+ServerRPC_BuyItemFromCoinShop】分支: 实际到账为0，不展示获得弹窗, ItemID=" .. tostring(ItemID))
        return
    end
    local receiptMap = GetShopReceiptMap()
    if receiptMap.BackpackSet[ItemID] then
        SendShopPurchaseReceipt(self, { { ItemID = ItemID, Count = actualCount } })
    else
        ugcprint("【CF_KHDRPC+ServerRPC_BuyItemFromCoinShop】分支: 非普通商品，跳过获得弹窗, ItemID=" .. tostring(ItemID))
    end
    if actualCount < Count then
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", string.format("本次实收%d/%d，背包已满部分未到账", actualCount, Count))
    end
end

--- 官方虚拟物品到账回调：只把商业化购买的普通商品转成一次客户端纯展示回执。
--- @param self UGCPlayerController_C 服务端控制器
--- @param Result table 官方结果（bSucceeded/PlayerKey/ItemList/Source）
--- @return nil 无返回值
function CF_KHDRPC.OnShopPurchaseVirtualItemResult(self, Result)
    if type(Result) ~= "table" or not self then
        return
    end
    local serverOk, isServer = pcall(function()
        return UGCGameSystem.IsServer()
    end)
    if not serverOk or isServer ~= true then
        return
    end
    if Result.bSucceeded ~= true then
        return
    end
    if tonumber(Result.Source) ~= SHOP_RECEIPT_ADD_SOURCE_BUY then
        return -- 只处理商业化（绿洲币）购买，邮件/补偿/兑换不弹获得窗
    end
    local playerKey = tonumber(Result.PlayerKey) -- 到账玩家PlayerKey
    local selfPlayerKey = tonumber(self.PlayerKey) -- 当前控制器PlayerKey
    if not selfPlayerKey or selfPlayerKey <= 0 then
        local keyOk, keyResult = pcall(function()
            return UGCGameSystem.GetPlayerKeyByPlayerController(self)
        end)
        if keyOk then
            selfPlayerKey = tonumber(keyResult)
        end
    end
    if not playerKey or not selfPlayerKey or selfPlayerKey ~= playerKey then
        return
    end
    if self._ArchiveExitStarted then
        return -- 服务端退出流程已开始，不再展示
    end
    local currentController = UGCGameSystem.GetPlayerControllerByPlayerKey(playerKey) -- 当前PlayerKey对应的有效控制器
    if not currentController or currentController ~= self then
        return
    end
    local items = BuildShopReceiptItems(Result.ItemList)
    if #items == 0 then
        return -- 没有可展示的普通商品（宠物/权益/蛋等专用结算）
    end
    SendShopPurchaseReceipt(self, items)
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
    if NewPlayerTutorialRewardState.RequiredStep(self) then return false end
    if not self:HasAuthority() then
        return false
    end
    local config = PaidCareSkillHelper.GetAdvancedCareConfig(careType)
    if not config then
        --[[ output log disabled ]]
        return false
    end
    local playerPawn = GetCareZonePlayerPawn(self)
    if not playerPawn then
        --[[ output log disabled ]]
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
    if NewPlayerTutorialRewardState.RequiredStep(self) then return false end
    if not self:HasAuthority() then
        return false
    end
    local config = PaidCareSkillHelper.GetBasicCareConfig(careType)
    if not config then
        --[[ output log disabled ]]
        return false
    end
    return PaidCareSkillHelper.TryApplyBasicCareForTarget(targetActor, config)
end

----------------------------------------------------------------------
-- 打工奖励 RPC
----------------------------------------------------------------------

--- 服务端RPC：领取每日打工奖励（打工次数≥10时，领取10000金币+1完美打工卡）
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
    -- 【项5】领取前置容量拦截：背包满时提示且不消耗领取资格（不改计数，清理背包后可再次领取）
    local claimBlocked, claimTip = BackpackCapacityHelper.CheckGrantBlocked(PlayerPawn, 8310012)
    if claimBlocked then
        ugcprint("【CF_KHDRPC+ServerRPC_ClaimDayWorkReward】分支: 背包已满，拦截领取, DaylityWorkCount=" .. tostring(DaylityWorkCount))
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", claimTip)
        return
    end
    UGCAttributeSystem.AddGameAttributeValue(PlayerPawn, "Gold", 10000)
    UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310012, 1)
    UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "DaylityWorkCount", 9999999)
end

--- 服务端RPC：领取完美打工奖励（完美打工次数≥5时，领取20000金币+1完美打工卡）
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
    -- 【项5】领取前置容量拦截：背包满时提示且不消耗领取资格（不改计数，清理背包后可再次领取）
    local claimBlocked2, claimTip2 = BackpackCapacityHelper.CheckGrantBlocked(PlayerPawn, 8310012)
    if claimBlocked2 then
        ugcprint("【CF_KHDRPC+ServerRPC_ClaimPerfectWorkReward】分支: 背包已满，拦截领取, DaylityPerfectWorkCount=" .. tostring(DaylityPerfectWorkCount))
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", claimTip2)
        return
    end
    UGCAttributeSystem.AddGameAttributeValue(PlayerPawn, "Gold", 20000)
    UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310012, 1)
    UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "DaylityPerfectWorkCount", 9999999)
end

--- 服务端RPC：重置每日打工计数（跨天时自动归零）
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_ResetDailyWorkCount(self)
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否位于服务端权威实例。
    ugcprint("【CF_KHDRPC+ServerRPC_ResetDailyWorkCount】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
    if hasAuthority then
        -- 服务端继续校验并执行重置。
    else
        ugcprint("【CF_KHDRPC+ServerRPC_ResetDailyWorkCount】错误: 非服务端调用，拒绝重置")
        return false
    end
    ugcprint("【CF_KHDRPC+ServerRPC_ResetDailyWorkCount】分支: 兼容旧客户端请求，跨天重置由PetActorDic.LoadPlayerArchive基于ExitTime统一处理")
    ugcprint("【CF_KHDRPC+ServerRPC_ResetDailyWorkCount】出口: resetExecuted=false")
    return true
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
        --[[ output log disabled ]]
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
        local wearing = require("Script.Common.Utils.TitleSystem").GetWearing(self)
        local chosen = require("Script.Common.Utils.TitleConfig").Get(wearing)
        if chosen then ExclusiveTitleText = "" end
        BroadcastExclusiveTitleTextToClients(TargetUID, ExclusiveTitleText)
    end, 1.0, false)
    self:CheckPlayerRankingFirstPlace()
end

--- 服务端：仓库选择宠物回调，更新UI显示数据并同步3D预览
--- @param self UGCPlayerController_C 玩家控制器
--- @param Index number 仓库数据索引
--- @param PetStateUI table 宠物状态UI对象
function CF_KHDRPC.OnItemSelected(self, Index, PetStateUI, selectionToken)
    if not self or not self:HasAuthority() or type(Index) ~= "number" or Index < 1 or Index ~= math.floor(Index) then
        ugcprint("【CF_KHDRPC+OnItemSelected】错误：端侧或原槽无效 index=" .. tostring(Index))
        return
    end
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
    -- 只使用玩家自身仓库原槽内的 Actor，客户端不能提交倍率数值。
    local okWatch, watchError = pcall(function()
        if selectionToken and UIPet then
            require("Script.Function.WorkRateSnapshot").Select(self, UIPet, Index, selectionToken)
        end
    end)
    if not okWatch then ugcprint("【CF_KHDRPC+OnItemSelected】订阅失败 error=" .. tostring(watchError)) end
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
    self.PetStateUI.ExpMax = UGCAttributeSystem.GetGameAttributeValue(self.PetStateUI.PetActor, "EXPMax") or 0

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
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if self:HasAuthority() then
        if not actor then
            ugcprint("【CF_KHDRPC+Warehouse】错误: actor为空，无法处理仓库行为")
        elseif behavior == 1 then
            actor._ManualRecalledFromWork = true
            actor._AutoCareLastWorkArea = nil
            local okMeta, Phase2ArchiveHelper = pcall(require, "Script.Common.Utils.Phase2ArchiveHelper")
            if okMeta and Phase2ArchiveHelper and Phase2ArchiveHelper.UpdatePetRuntimeBehavior then
                Phase2ArchiveHelper.UpdatePetRuntimeBehavior(self, actor, 2)
            end
            UGCAttributeSystem.SetGameAttributeValue(actor, "Behavior", 2)
            local TeleportLocation = { X = 22058.283203, Y = 34191.171875, Z = -812.594116 }
            actor:K2_SetActorLocation(TeleportLocation, false, false, false)
        elseif behavior == 2 then
            local okMeta, Phase2ArchiveHelper = pcall(require, "Script.Common.Utils.Phase2ArchiveHelper")
            if okMeta and Phase2ArchiveHelper and Phase2ArchiveHelper.UpdatePetRuntimeBehavior then
                Phase2ArchiveHelper.UpdatePetRuntimeBehavior(self, actor, 1)
            end
            UGCAttributeSystem.SetGameAttributeValue(actor, "Behavior", 1)
            local PlayerCharacter = UGCPlayerControllerSystem.GetPlayerCharacter(self)
            local TeleportLocation = nil
            if PlayerCharacter then
                TeleportLocation = PlayerCharacter:K2_GetActorLocation()
                actor:K2_SetActorLocation(TeleportLocation)
                --[[ output log disabled ]]
            else
                ugcprint("【CF_KHDRPC+Warehouse】错误: PlayerCharacter为空，无法放出宠物")
            end
            if TeleportLocation then
                -- 放出宠物使用独立槽位偏移，避免所有宠物重叠在玩家原点。
                pcall(function()
                    actor:ApplyBehaviorFollowState(nil, true, true, TeleportLocation)
                end)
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
                --[[ output log disabled ]]
                if allPCs then
                    for _, pc in ipairs(allPCs) do
                        if pc and pc ~= self then
                            local pawn = UGCGameSystem.GetPlayerPawnByPlayerController(pc)
                            if pawn then
                                local playerLoc = pawn:K2_GetActorLocation()
                                local diff = { X = playerLoc.X - TeleportLocation.X, Y = playerLoc.Y - TeleportLocation.Y, Z = playerLoc.Z - TeleportLocation.Z }
                                local dist = math.sqrt(diff.X * diff.X + diff.Y * diff.Y + diff.Z * diff.Z)
                                --[[ output log disabled ]]
                                if dist <= 1667 then
                                    UnrealNetwork.CallUnrealRPC(pc, pc, "FWDRPC_Call", "ClientShowAllPetUIs", actor, bIsWorking, petName)
                                    --[[ output log disabled ]]
                                else
                                    --[[ output log disabled ]]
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
                --[[ output log disabled ]]
            end
        elseif behavior == 3 then
            --[[ output log disabled ]]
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
            --[[ output log disabled ]]
        end
        if actor and self.PetStateUI then
            self.PetStateUI.Behavior = UGCAttributeSystem.GetGameAttributeValue(actor, "Behavior")
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
        if actor and self.OnPetBehaviorChanged then
            local currentActorBehavior = UGCAttributeSystem.GetGameAttributeValue(actor, "Behavior")
            self:OnPetBehaviorChanged(actor, currentActorBehavior)
        end
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
end

--- 服务端：开始打工（发送宠物到指定工作区域）
--- @param self UGCPlayerController_C 玩家控制器
--- @param WorkArea AActor 工作区域
--- @param WorkCount number 打工次数
--- @param PetActor AActor 要打工的宠物Actor
--- @return boolean 是否成功开始打工
function CF_KHDRPC.StartWork(self, WorkArea, WorkCount, PetActor)
    if not NewPlayerTutorialRewardState.CanSubmit(self, "Work", PetActor) then return false end
    if NewPlayerTutorialRewardState.RequiredStep(self) and (not WorkArea or (tonumber(WorkArea.Level) or 1) > 1) then return false end
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否位于服务端权威端
    ugcprint("【CF_KHDRPC+StartWork】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", WorkArea=" .. tostring(WorkArea) .. ", WorkCount=" .. tostring(WorkCount) .. ", PetActor=" .. tostring(PetActor))
    if hasAuthority then
        local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self) -- 当前控制器所属玩家Pawn
        local resolvedPetActor = ResolveOwnedPetActor(self, PetActor) -- 归属校验后的宠物Actor
        local requestedWorkCount = tonumber(WorkCount) -- 客户端请求的打工次数
        local baseWorkMaxCount = playerPawn and tonumber(UGCAttributeSystem.GetGameAttributeValue(playerPawn, "WorkMaxCount")) or 0 -- 玩家基础打工次数上限
        local accPools = PetProgressionCalc.GetAccountPools(self)
        local workMaxCount = baseWorkMaxCount + (accPools and accPools.workMaxCountAdd or 0) -- 叠加羁绊额外派遣上限
        --[[ output log disabled ]]
        if not playerPawn then
            --[[ output log disabled ]]
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "玩家数据无效。")
            --[[ output log disabled ]]
            return false
        elseif not WorkArea then
            --[[ output log disabled ]]
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "当前打工区域无效。")
            --[[ output log disabled ]]
            return false
        elseif not resolvedPetActor then
            ugcprint("【CF_KHDRPC+StartWork】分支: 宠物归属校验失败，拒绝开始打工")
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "宠物数据无效。")
            --[[ output log disabled ]]
            return false
        elseif not requestedWorkCount or requestedWorkCount <= 0 or requestedWorkCount ~= math.floor(requestedWorkCount) or requestedWorkCount > workMaxCount then
            --[[ output log disabled ]]
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "目前打工次数可设置为1~" .. tostring(workMaxCount))
            --[[ output log disabled ]]
            return false
        else
            local petStatusThreshold = 0 -- 宠物允许开始打工的四项状态最低阈值（四项均需大于0）
            local petStatusValues = {} -- 服务端权威读取到的宠物四项状态值
            local readStatusOk, readStatusError = pcall(function() -- 宠物状态读取结果及错误信息
                petStatusValues.HP = tonumber(UGCAttributeSystem.GetGameAttributeValue(resolvedPetActor, "HP")) or 0 -- 宠物健康值
                petStatusValues.Hunger = tonumber(UGCAttributeSystem.GetGameAttributeValue(resolvedPetActor, "Hunger")) or 0 -- 宠物饱食度
                petStatusValues.Cleanliness = tonumber(UGCAttributeSystem.GetGameAttributeValue(resolvedPetActor, "Cleanliness")) or 0 -- 宠物清洁度
                petStatusValues.Mood = tonumber(UGCAttributeSystem.GetGameAttributeValue(resolvedPetActor, "Mood")) or 0 -- 宠物心情值
            end)
            ugcprint("【CF_KHDRPC+StartWork】关键数据: PetActor=" .. tostring(resolvedPetActor) .. ", HP=" .. tostring(petStatusValues.HP) .. ", Hunger=" .. tostring(petStatusValues.Hunger) .. ", Cleanliness=" .. tostring(petStatusValues.Cleanliness) .. ", Mood=" .. tostring(petStatusValues.Mood) .. ", Threshold=" .. tostring(petStatusThreshold) .. ", ReadStatusOk=" .. tostring(readStatusOk))
            if not readStatusOk then
                ugcprint("【CF_KHDRPC+StartWork】错误: 读取宠物四项状态失败，拒绝开始打工, Error=" .. tostring(readStatusError))
                UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "宠物状态读取失败，请重试")
                ugcprint("【CF_KHDRPC+StartWork】出口: result=false, reason=宠物状态读取失败")
                return false
            end
            local allPetStatusesAboveThreshold = petStatusValues.HP > petStatusThreshold
                and petStatusValues.Hunger > petStatusThreshold
                and petStatusValues.Cleanliness > petStatusThreshold
                and petStatusValues.Mood > petStatusThreshold -- 四项状态是否都大于0
            if not allPetStatusesAboveThreshold then
                ugcprint("【CF_KHDRPC+StartWork】分支: 宠物至少一项状态已降到0，拒绝开始打工")
                UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "宠物状态为0不能打工")
                ugcprint("【CF_KHDRPC+StartWork】出口: result=false, reason=宠物状态不足")
                return false
            end
            ugcprint("【CF_KHDRPC+StartWork】分支: 宠物四项状态均大于0，继续开始打工流程")
        end
        -- 换区前先检查，拒绝派遣时保留原任务。
        local allowed, reason = require("Script.Common.Utils.WorkAreaSystem").CheckAssignment(self, resolvedPetActor, WorkArea)
        if not allowed then
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", reason)
            return false
        end
        if resolvedPetActor.IsWorking == true and resolvedPetActor.WorkArea == WorkArea then
            --[[ output log disabled ]]
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "宠物已在当前区域打工。")
            --[[ output log disabled ]]
            return false
        elseif resolvedPetActor.IsWorking == true then
            --[[ output log disabled ]]
            local endWorkOk, endWorkError = pcall(function()
                resolvedPetActor:EndWork()
            end)
            if not endWorkOk then
                ugcprint("【CF_KHDRPC+StartWork】错误: " .. tostring(endWorkError))
                UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "宠物结束当前打工失败。")
                ugcprint("【CF_KHDRPC+StartWork】=== [服务端提交宠物打工]完毕：结束旧打工失败 ===")
                return false
            end
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
        resolvedPetActor.Player = playerPawn
        --[[ output log disabled ]]
        local startWorkOk, startWorkError = pcall(function()
            return resolvedPetActor:StartWork(WorkArea, requestedWorkCount, self.BaseWorkGold, self.BaseWorkExp)
        end) -- 宠物开始打工调用结果及错误信息
        if startWorkOk and startWorkError == false then return false end
        if not startWorkOk then
            ugcprint("【CF_KHDRPC+StartWork】错误: " .. tostring(startWorkError))
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "宠物开始打工失败。")
            ugcprint("【CF_KHDRPC+StartWork】=== [服务端提交宠物打工]完毕：开始打工失败 ===")
            return false
        end
        --[[ output log disabled ]]
        self:SetCurrentWorkingPet(WorkArea, requestedWorkCount, resolvedPetActor)
        NewPlayerTutorialRewardState.Checkpoint(self, "Work")
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientTutorialWorkStarted")
        --[[ output log disabled ]]
        ugcprint("【CF_KHDRPC+StartWork】出口: result=true, PetActor=" .. tostring(resolvedPetActor) .. ", WorkCount=" .. tostring(requestedWorkCount))
        return true
    else
        ugcprint("【CF_KHDRPC+StartWork】错误: 非服务端权威端调用，拒绝开始打工, self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
        ugcprint("【CF_KHDRPC+StartWork】出口: result=false, reason=端侧错误")
        return false
    end
end

-- UGCmap 按蓝图类号读取的 Box 世界中心；实例后缀与区号不同。
-- 打工区地图落点来自已核对的《打工区位置.txt》，只接受区号，不接受网络坐标。
local ATLAS_WORK_POINTS = {
    [1] = {X=-35933.007812,Y=-6717.389648,Z=-22.189941},
    [2] = {X=-37521.152344,Y=-6717.389648,Z=-22.189941},
    [3] = {X=-36137.015625,Y=-4452.572266,Z=-22.189941},
    [4] = {X=-37379.378906,Y=-4452.572266,Z=-22.189941},
    [5] = {X=-35330.359375,Y=-180.594238,Z=476.404053},
    [6] = {X=-38080.003906,Y=-180.594238,Z=476.404541},
    [7] = {X=-35160.085938,Y=2711.019043,Z=476.404785},
    [8] = {X=-36883.640625,Y=-593.536255,Z=724.638550},
    [9] = {X=-38055.511719,Y=2711.019043,Z=476.404785},
    [10] = {X=-36710.292969,Y=9581.191406,Z=1940.498779},
    [11] = {X=-35409.054688,Y=58714.343750,Z=3403.336670},
    [12] = {X=-37249.691406,Y=62705.523438,Z=3403.336426},
    [13] = {X=-41283.078125,Y=62389.093750,Z=3403.336426},
    [14] = {X=-40361.156250,Y=58693.445312,Z=3403.334473},
    [15] = {X=-44890.746094,Y=58693.445312,Z=3403.334473},
    [16] = {X=-46040.546875,Y=62437.871094,Z=3403.334717},
    [17] = {X=-50301.359375,Y=62437.871094,Z=3403.334717},
    [18] = {X=-58807.410156,Y=62951.234375,Z=3403.334717},
    [19] = {X=-58807.410156,Y=61363.523438,Z=3403.334717},
    [20] = {X=-63258.582031,Y=62198.214844,Z=3403.334717},
}

-- 打工门槛只影响地图牌文字色；传送不派遣宠物，也不改变既有门槛。
-- 只返回 20 位状态，不返回宠物档案，不拼接不同宠物的等级和转生。
local function AtlasUnlockMask(pets, getProgress, config)
    local maxLevel = 0
    local unlocked = {}
    for _, pet in ipairs(pets) do
        local level, reborn = getProgress(pet)
        level = tonumber(level) or 0
        if level > 0 then
            maxLevel = math.max(level, maxLevel)
            reborn = tonumber(reborn) or 0
            for n = 11,20 do
                local cfg = config.Get(n)
                if cfg and level >= cfg.LevelReq and reborn >= cfg.RebornReq then unlocked[n] = true end
            end
        end
    end
    local mask = 0
    for n = 1,20 do
        if (n <= 10 and maxLevel >= math.max(1, (n - 1) * 10)) or unlocked[n] then
            mask = mask + 2 ^ (n - 1)
        end
    end
    return mask
end

function CF_KHDRPC.MapAtlasWorkUnlocks(self, seq)
    if not self or not self:HasAuthority() or type(seq) ~= "number" or
        seq < 1 or seq > 1048576 or seq ~= math.floor(seq) then return end
    local now = UGCGameSystem.GetServerTimeSec()
    if self._AtlasUnlockLastQuery and now - self._AtlasUnlockLastQuery < 0.5 then return end
    self._AtlasUnlockLastQuery = now
    if self._PlayerArchiveLoaded ~= true then return end
    local pets = require("Script.Common.Utils.PetSkillTargetHelper").GetPetActorList(self)
    local config = require("Script.Common.Utils.WorkAreaConfig")
    local exp = require("Script.gamemode.ExpLevelUp")
    local reborn = require("Script.Common.Utils.RebornSystem")
    local mask = AtlasUnlockMask(pets,function(pet)
        local actor = ResolveOwnedPetActor(self,pet)
        if not actor then return end
        local level = exp.GetAuthoritativeValues(self,nil,actor)
        if not level then return end
        return level, reborn.GetRebornCount(actor)
    end,config)
    UnrealNetwork.CallUnrealRPC(self,self,"FWDRPC_Call","ClientMapAtlasWorkUnlocks",seq,mask)
end

--- 服务端：传送玩家到指定地图地点
--- @param self UGCPlayerController_C 玩家控制器
--- @param num number 1=原打工入口 / 2=清洗 / 3=用餐区 / 4=娱乐区 / 5=摩天轮 / 101..120=打工区 1..20
function CF_KHDRPC.Map(self, num)
    if not self or not self:HasAuthority() or type(num) ~= "number" or num ~= math.floor(num) then return end
    local capturedFollowPets = nil
    local mapTargetLocation = ATLAS_WORK_POINTS[num - 100]
    if not mapTargetLocation and (num < 1 or num > 5) then return end
    if self and self:HasAuthority() then
        RestoreMovementBeforeTutorialTeleport(self)
        capturedFollowPets = CaptureFollowPetsForMapTeleport(self)
        ResetPetsAndCareStateForMapTeleport(self)
    end
    local PlayerCharacter = UGCPlayerControllerSystem.GetPlayerCharacter(self)
    if not PlayerCharacter then
        return
    end
    if num == 1 then
        mapTargetLocation = { X = -36492.949219, Y = -10778.742188, Z = -2.572693 }
    elseif num == 2 then
        mapTargetLocation = { X = 21372.585938, Y = 37403.554688, Z = 524.444702 }
    elseif num == 3 then
        mapTargetLocation = { X = 24050.417969, Y = 40459.285156, Z = 300 }
    elseif num == 4 then
        mapTargetLocation = { X = 19119.066406, Y = 37994.769531, Z = 275.316925 }
    elseif num == 5 then
        -- 复用现有新手引导的摩天轮入口坐标，落在当前摩天轮触发盒内。
        local point = TUTORIAL_TELEPORT_POSITIONS.Play
        mapTargetLocation = { X = point.X, Y = point.Y, Z = point.Z }
    end
    if mapTargetLocation then
        PlayerCharacter:K2_SetActorLocation(mapTargetLocation)
    end
    if self and self:HasAuthority() then
        local playerLocationAfterTeleport = nil
        pcall(function()
            playerLocationAfterTeleport = PlayerCharacter:K2_GetActorLocation()
        end)
        local workYaw = FaceWorkCenter(self, PlayerCharacter, num - 100, playerLocationAfterTeleport or mapTargetLocation)
        TeleportCapturedFollowPets(self, capturedFollowPets, playerLocationAfterTeleport or mapTargetLocation)
        local clientRestoreOk, clientRestoreError = pcall(function()
            RestoreClientAfterTeleport(self, workYaw)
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
--- 服务端响应称号选择界面打开事件，重新检测并同步排行榜称号资格。
--- @param self UGCPlayerController_C 玩家控制器。
--- @return nil 无返回值。
function CF_KHDRPC.ServerRPC_RequestRankingTitleEligibility(self)
    local hasAuthority = self and self:HasAuthority() or false -- 当前请求是否在服务端执行。
    ugcprint("【CF_KHDRPC+ServerRPC_RequestRankingTitleEligibility】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
    if hasAuthority then
        local checkOk, checkResult = pcall(function() -- 排行榜资格检测保护结果与返回值。
            return self:CheckPlayerRankingFirstPlace()
        end)
        if checkOk then
            ugcprint("【CF_KHDRPC+ServerRPC_RequestRankingTitleEligibility】关键数据: CheckResult=" .. tostring(checkResult))
        else
            ugcprint("【CF_KHDRPC+ServerRPC_RequestRankingTitleEligibility】错误: 排行榜资格检测异常, Error=" .. tostring(checkResult))
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientSyncRankingTitleEligibility", false)
        end
    else
        ugcprint("【CF_KHDRPC+ServerRPC_RequestRankingTitleEligibility】错误: 非服务端收到客户端到服务端 RPC, self=" .. tostring(self))
    end
    ugcprint("【CF_KHDRPC+ServerRPC_RequestRankingTitleEligibility】出口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
    return nil
end

function CF_KHDRPC.ServerRPC_SetSelectedChenHao(self, TitleName)
    local hasAuthority = self and self:HasAuthority() or false -- 当前 RPC 是否在服务端执行
    local requestedTitle = tostring(TitleName or "") -- 客户端请求选择的称号名称
    ugcprint("【CF_KHDRPC+ServerRPC_SetSelectedChenHao】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", TitleName=" .. requestedTitle)
    if hasAuthority then
        local validateOk, validateResult = pcall(function() -- 服务端称号资格校验结果与错误信息
            local allowedTitles = { [""] = true, YueKa = true, PaiHangBan = true } -- 服务端允许选择的称号白名单
            if allowedTitles[requestedTitle] ~= true then
                ugcprint("【CF_KHDRPC+ServerRPC_SetSelectedChenHao】错误: 请求了未知称号, TitleName=" .. requestedTitle)
                return false
            end
            local rankValidated = false -- 排行榜称号是否通过本次服务端重新查询
            if requestedTitle == "PaiHangBan" then
                if self.CheckPlayerRankingFirstPlace then
                    rankValidated = self:CheckPlayerRankingFirstPlace() == true
                else
                    ugcprint("【CF_KHDRPC+ServerRPC_SetSelectedChenHao】错误: 缺少排行榜资格检查函数, TitleName=" .. requestedTitle)
                end
            end
            local titleData = self.ChenHaoShuJu -- 服务端控制器上的权威称号解锁数据
            local isUnlocked = requestedTitle == "" or (requestedTitle == "PaiHangBan" and rankValidated) or (requestedTitle == "YueKa" and titleData and titleData.YueKa == true) -- 请求称号是否通过对应服务端资格校验
            ugcprint("【CF_KHDRPC+ServerRPC_SetSelectedChenHao】关键数据: TitleName=" .. requestedTitle .. ", IsUnlocked=" .. tostring(isUnlocked) .. ", RankValidated=" .. tostring(rankValidated) .. ", PaiHangBan=" .. tostring(titleData and titleData.PaiHangBan) .. ", YueKa=" .. tostring(titleData and titleData.YueKa))
            return isUnlocked
        end)
        local accepted = validateOk and validateResult == true -- 本次服务端是否接受称号选择请求
        -- 旧个人资料页通过原资格检查后，也走图鉴的存档和广播流程。
        -- 拒绝请求时只回传实际佩戴位，撤回客户端预览。
        if accepted then
            CF_KHDRPC.ServerRPC_TitleBook(self, "wear", requestedTitle)
        else
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientBroadcastSelectedChenHao",
                self.PlayerKey, self.SelectedChenHao or "")
        end
    else
        ugcprint("【CF_KHDRPC+ServerRPC_SetSelectedChenHao】错误: 非服务端收到客户端到服务端 RPC, self=" .. tostring(self) .. ", TitleName=" .. requestedTitle)
    end
    return nil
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
        --[[ output log disabled ]]
        return nil
    end
    local fullPath = UGCMapInfoLib.GetRootLongPackagePath() .. classPath
    local Class = UGCObjectUtility.LoadClass(fullPath)
    if not Class then
        --[[ output log disabled ]]
        return nil
    end
    local Actors = UGCActorComponentUtility.GetAllActorsOfClass(self, Class)
    if not Actors or #Actors == 0 then
        --[[ output log disabled ]]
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
        --[[ output log disabled ]]
        local actor = FindRideActor(self, "Motianlun")
        if actor and actor.StartAllTimers then
            actor:StartAllTimers(self)
        else
            ugcprint("[CF_KHDRPC] 错误: 未找到摩天轮Actor或缺少StartAllTimers方法")
        end
    else
        --[[ output log disabled ]]
    end
end

--- 停止摩天轮
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_StopMotianlun(self)
    if self:HasAuthority() == true then
        --[[ output log disabled ]]
        local actor = FindRideActor(self, "Motianlun")
        if actor and actor.LeavePlayer then
            actor:LeavePlayer(self)
        else
            ugcprint("[CF_KHDRPC] 错误: 未找到摩天轮Actor或缺少LeavePlayer方法")
        end
    else
        --[[ output log disabled ]]
    end
end

--- 服务端RPC：启动摩天轮12号运动器（测试用）
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_StartMotion12(self)
    if not self:HasAuthority() then
        return
    end
    --[[ output log disabled ]]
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
    --[[ output log disabled ]]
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
        --[[ output log disabled ]]
        local actor = FindRideActor(self, "Muma")
        if actor and actor.StartAllTimers then
            actor:StartAllTimers(self)
        else
            ugcprint("[CF_KHDRPC] 错误: 未找到木马Actor或缺少StartAllTimers方法")
        end
    else
        --[[ output log disabled ]]
    end
end

--- 停止木马
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_StopMuma(self)
    if self:HasAuthority() == true then
        --[[ output log disabled ]]
        local actor = FindRideActor(self, "Muma")
        if actor and actor.LeavePlayer then
            actor:LeavePlayer(self)
        else
            ugcprint("[CF_KHDRPC] 错误: 未找到木马Actor或缺少LeavePlayer方法")
        end
    else
        --[[ output log disabled ]]
    end
end

--- 启动跳楼机
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_StartTiaolouji(self)
    --[[ output log disabled ]]
    if self:HasAuthority() == true then
        --[[ output log disabled ]]
        local actor = FindRideActor(self, "Tiaolouji")
        if actor and actor.StartAllTimers then
            --[[ output log disabled ]]
            actor:StartAllTimers(self)
            --[[ output log disabled ]]
        else
            ugcprint("【CF_KHDRPC+ServerRPC_StartTiaolouji】错误: 未找到跳楼机Actor或缺少StartAllTimers方法")
        end
    else
        --[[ output log disabled ]]
    end
end

--- 停止跳楼机（单玩家离开，参照摩天轮模式）
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_StopTiaolouji(self)
    --[[ output log disabled ]]
    if self:HasAuthority() == true then
        --[[ output log disabled ]]
        local actor = FindRideActor(self, "Tiaolouji")
        if actor and actor.LeavePlayer then
            --[[ output log disabled ]]
            actor:LeavePlayer(self)
            --[[ output log disabled ]]
        else
            ugcprint("【CF_KHDRPC+ServerRPC_StopTiaolouji】错误: 未找到跳楼机Actor或缺少LeavePlayer方法")
        end
    else
        --[[ output log disabled ]]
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
	--[[ output log disabled ]]
	--[[ output log disabled ]]



	if hasAuthority then
		--[[ output log disabled ]]
		if self.PetDataArr then
			local petCount = #self.PetDataArr -- 当前玩家已拥有的宠物数量
			--[[ output log disabled ]]
			for petIndex = 1, petCount do -- petIndex为当前处理的宠物数组下标
				local petActor = self.PetDataArr[petIndex] -- 当前需要同步上限并恢复状态的宠物Actor
				if petActor then
					--[[ output log disabled ]]
					local petOk, petError = pcall(function() -- 单只宠物上限同步和定时器创建结果与错误信息
						local scheduledPetActor = petActor -- 当前延迟恢复回调固定引用的宠物Actor
						local scheduledPetIndex = petIndex -- 当前延迟恢复回调固定引用的宠物数组下标
						local oldMaxValue = UGCAttributeSystem.GetGameAttributeValue(petActor, maxAttributeName) -- 宠物升级前的状态上限，仅用于日志
						local oldCurrentValue = UGCAttributeSystem.GetGameAttributeValue(petActor, currentAttributeName) -- 宠物恢复前的当前状态值，仅用于日志
						--[[ output log disabled ]]

						-- 合并档次/跨10级/图鉴四维上限与玩家最新天赋上限，绝不把高档次宠物的上限倒扣回玩家基础天赋值
						local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
						local statusMaxMap = PetProgressionCalc and PetProgressionCalc.GetPetStatusMax and PetProgressionCalc.GetPetStatusMax(self, petActor, playerPawn) or nil
						local tierMaxValue = statusMaxMap and tonumber(statusMaxMap[currentAttributeName]) or nil
						local resolvedMaxValue = math.max(tonumber(oldMaxValue) or 100, tonumber(newMaxValue) or 100, tierMaxValue or 100)
						UGCAttributeSystem.SetGameAttributeValue(petActor, maxAttributeName, resolvedMaxValue)
						local timerOk, timerError = pcall(function() -- 等待上限生效后恢复当前属性的定时器创建结果与错误信息
							UGCGameSystem.SetTimer(scheduledPetActor, function()
								--[[ output log disabled ]]
								local restoreOk, restoreError = pcall(function() -- 延迟恢复宠物当前属性的执行结果与错误信息
									if scheduledPetActor.StatusChange then
										--[[ output log disabled ]]
										local statusChangeResult = scheduledPetActor:StatusChange(increment, currentAttributeName) -- 项目宠物状态变化函数执行结果
										if statusChangeResult == false then
											--[[ output log disabled ]]
											error("StatusChange恢复失败")
										else
											--[[ output log disabled ]]
										end
									else
										ugcprint(string.format("【CF_KHDRPC+%s】错误: StatusChange不存在，拒绝直接写入四项宠物属性，petIndex=%s, currentAttributeName=%s", funcName, tostring(scheduledPetIndex), tostring(currentAttributeName)))
										error("宠物StatusChange不存在")
									end
								end)
								if restoreOk then
									local observedCurrentValue = UGCAttributeSystem.GetGameAttributeValue(scheduledPetActor, currentAttributeName) -- 延迟恢复后的当前属性观察值
									--[[ output log disabled ]]

									--[[ output log disabled ]]
								else
									ugcprint(string.format("【CF_KHDRPC+%s】错误: 延迟恢复失败，petIndex=%s, Error=%s", funcName, tostring(scheduledPetIndex), tostring(restoreError)))
									ugcprint(string.format("【CF_KHDRPC+%s】=== [执行延迟宠物当前属性恢复]完毕：失败 ===", funcName))
								end
							end, 0.1, false)
						end)
						if timerOk then
							--[[ output log disabled ]]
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
								--[[ output log disabled ]]
							end
						end
					end)
					if petOk then
						successCount = successCount + 1
						--[[ output log disabled ]]
					else
						allSucceeded = false
						failureCount = failureCount + 1
						ugcprint(string.format("【CF_KHDRPC+%s】错误: 单只宠物处理失败，petIndex=%s, Error=%s", funcName, tostring(petIndex), tostring(petError)))
					end
				else
					allSucceeded = false
					skipCount = skipCount + 1
					--[[ output log disabled ]]
				end
			end
		else
			allSucceeded = false
			--[[ output log disabled ]]
		end
	else
		allSucceeded = false
		--[[ output log disabled ]]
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
    --[[ output log disabled ]]
    --[[ output log disabled ]]


    if hasAuthority then
        --[[ output log disabled ]]
        local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self) -- 发起升级请求的玩家Pawn
        --[[ output log disabled ]]
        if PlayerPawn then
            --[[ output log disabled ]]
            local talentConfig = { -- 服务端天赋升级配置，负责校验增量、初始值、上限和独立基础价格
                PetSizeAddRate          = { increment = 0.01, initialValue = 0,   maxLimit = nil },
                PetWorkIncomeRateAdd    = { increment = 0.05, initialValue = 0,   maxLimit = nil },
                PetHealthMaxAdd         = { increment = 1,    initialValue = 100, maxLimit = nil, currentAttribute = "HP" },
                PetHungerMaxAdd         = { increment = 1,    initialValue = 100, maxLimit = nil, currentAttribute = "Hunger" },
                PetMoodMaxAdd           = { increment = 1,    initialValue = 100, maxLimit = nil, currentAttribute = "Mood" },
                PetCleanMaxAdd          = { increment = 1,    initialValue = 100, maxLimit = nil, currentAttribute = "Cleanliness" },
                PetWorkTimeReduceTotal  = { increment = 1,    initialValue = 0,   maxLimit = 10, basePrice = 1000000, priceMultiplier = 10 },
                PlayerDamageRateAdd     = { increment = 0.01, initialValue = 0,   maxLimit = nil },
            }
            local config = talentConfig[attrName] -- 当前请求属性对应的服务端天赋配置
            --[[ output log disabled ]]
            if config then
                --[[ output log disabled ]]
                local currentValue = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, attrName) or config.initialValue -- 升级前天赋属性值
                local newValue = currentValue + config.increment -- 本次升级后的目标天赋属性值
                local level = math.floor((currentValue - config.initialValue) / config.increment + 0.5) -- 当前天赋等级
                local basePrice = config.basePrice or 10000 -- 当前天赋基础升级价格，缩短打工时间天赋单独从1000000金币起步
                local priceMultiplier = config.priceMultiplier or 1.1 -- 当前天赋每级价格倍率，极速工作每级追加一个0
                local price = math.floor(basePrice * (priceMultiplier ^ level)) -- 当前等级本次升级所需金币
                local currentGold = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "Gold") or 0 -- 玩家升级前持有金币
                --[[ output log disabled ]]



                if config.maxLimit and newValue > config.maxLimit then
                    --[[ output log disabled ]]

                    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", attrName .. "已达上限")
                    ugcprint(string.format("【CF_KHDRPC+%s】=== [升级天赋]完毕：失败原因=已达上限 ===", funcName))
                elseif currentGold < price then
                    --[[ output log disabled ]]

                    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", "金币不足")
                    ugcprint(string.format("【CF_KHDRPC+%s】=== [升级天赋]完毕：失败原因=金币不足 ===", funcName))
				else
					--[[ output log disabled ]]
					local ok, err = pcall(function() -- 属性写入保护结果与失败错误信息
						UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "Gold", currentGold - price)
						UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, attrName, newValue)
						pcall(function() require("Script.Common.Utils.TaskCenterServer").RecordEvent(self, "talent", 1) end)
						if config.currentAttribute then
							--[[ output log disabled ]]

							local petRestoreSucceeded = RestoreAllPetCurrentAttributes(self, attrName, config.currentAttribute, config.increment, newValue) -- 全部宠物状态上限同步和当前属性恢复安排结果
							if petRestoreSucceeded then
								--[[ output log disabled ]]
							else
								ugcprint(string.format("【CF_KHDRPC+%s】分支: 部分宠物恢复安排失败，保留玩家天赋升级并根据错误日志排查", funcName))
							end
						else
							--[[ output log disabled ]]
						end
					end)
					if ok then
						--[[ output log disabled ]]


						--[[ output log disabled ]]
					else
						ugcprint(string.format("【CF_KHDRPC+%s】错误: %s", funcName, tostring(err)))
						ugcprint(string.format("【CF_KHDRPC+%s】=== [升级天赋]完毕：失败原因=属性写入异常 ===", funcName))
					end
                end
            else
                --[[ output log disabled ]]
                ugcprint(string.format("【CF_KHDRPC+%s】=== [升级天赋]完毕：失败原因=未知天赋属性 ===", funcName))
            end
        else
            ugcprint(string.format("【CF_KHDRPC+%s】错误: PlayerPawn为空，self=%s", funcName, tostring(self)))
            ugcprint(string.format("【CF_KHDRPC+%s】=== [升级天赋]完毕：失败原因=PlayerPawn为空 ===", funcName))
        end
    else
        --[[ output log disabled ]]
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
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if hasAuthority then
        --[[ output log disabled ]]
        local actor = FindRideActor(self, "Motianlun") -- 当前摩天轮Actor
        if actor and actor.JoinPlayer then
            --[[ output log disabled ]]
            local actionOk, actionError = pcall(function() -- 加入摩天轮调用的保护执行结果与错误信息
                actor:JoinPlayer(self)
            end)
            if actionOk then
                actionSuccess = true
                --[[ output log disabled ]]
            else
                ugcprint("【CF_KHDRPC+" .. funcName .. "】错误: JoinPlayer调用失败，Error=" .. tostring(actionError))
            end
        else
            --[[ output log disabled ]]
        end
    else
        --[[ output log disabled ]]
    end
    ugcprint("【CF_KHDRPC+" .. funcName .. "】=== [玩家加入摩天轮]完毕：" .. (actionSuccess and "成功" or "失败") .. " ===")
end

--- 服务端RPC：玩家离开摩天轮
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_LeaveMotianlun(self)
    local funcName = "ServerRPC_LeaveMotianlun" -- 当前RPC函数名
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否运行在服务端权威端
    local actionSuccess = false -- 玩家离开摩天轮是否成功
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if hasAuthority then
        --[[ output log disabled ]]
        local actor = FindRideActor(self, "Motianlun") -- 当前摩天轮Actor
        if actor and actor.LeavePlayer then
            --[[ output log disabled ]]
            local actionOk, actionError = pcall(function() -- 离开摩天轮调用的保护执行结果与错误信息
                actor:LeavePlayer(self)
            end)
            if actionOk then
                actionSuccess = true
                --[[ output log disabled ]]
            else
                ugcprint("【CF_KHDRPC+" .. funcName .. "】错误: LeavePlayer调用失败，Error=" .. tostring(actionError))
            end
        else
            --[[ output log disabled ]]
        end
    else
        --[[ output log disabled ]]
    end
    ugcprint("【CF_KHDRPC+" .. funcName .. "】=== [玩家离开摩天轮]完毕：" .. (actionSuccess and "成功" or "失败") .. " ===")
end

--- 服务端RPC：玩家加入旋转木马
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_JoinMuma(self)
    local funcName = "ServerRPC_JoinMuma" -- 当前RPC函数名
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否运行在服务端权威端
    local actionSuccess = false -- 玩家加入旋转木马是否成功
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if hasAuthority then
        local actor = FindRideActor(self, "Muma") -- 当前旋转木马Actor
        if actor and actor.JoinPlayer then
            --[[ output log disabled ]]
            local actionOk, actionError = pcall(function() -- 加入旋转木马调用的保护执行结果与错误信息
                actor:JoinPlayer(self)
            end)
            if actionOk then
                actionSuccess = true
                --[[ output log disabled ]]
            else
                ugcprint("【CF_KHDRPC+" .. funcName .. "】错误: JoinPlayer调用失败，Error=" .. tostring(actionError))
            end
        else
            --[[ output log disabled ]]
        end
    else
        --[[ output log disabled ]]
    end
    ugcprint("【CF_KHDRPC+" .. funcName .. "】=== [玩家加入旋转木马]完毕：" .. (actionSuccess and "成功" or "失败") .. " ===")
end

--- 服务端RPC：玩家离开旋转木马
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_LeaveMuma(self)
    local funcName = "ServerRPC_LeaveMuma" -- 当前RPC函数名
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否运行在服务端权威端
    local actionSuccess = false -- 玩家离开旋转木马是否成功
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if hasAuthority then
        local actor = FindRideActor(self, "Muma") -- 当前旋转木马Actor
        if actor and actor.LeavePlayer then
            --[[ output log disabled ]]
            local actionOk, actionError = pcall(function() -- 离开旋转木马调用的保护执行结果与错误信息
                actor:LeavePlayer(self)
            end)
            if actionOk then
                actionSuccess = true
                --[[ output log disabled ]]
            else
                ugcprint("【CF_KHDRPC+" .. funcName .. "】错误: LeavePlayer调用失败，Error=" .. tostring(actionError))
            end
        else
            --[[ output log disabled ]]
        end
    else
        --[[ output log disabled ]]
    end
    ugcprint("【CF_KHDRPC+" .. funcName .. "】=== [玩家离开旋转木马]完毕：" .. (actionSuccess and "成功" or "失败") .. " ===")
end

--- 服务端RPC：玩家加入跳楼机
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_JoinTiaolouji(self)
    local funcName = "ServerRPC_JoinTiaolouji" -- 当前RPC函数名
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否运行在服务端权威端
    local actionSuccess = false -- 玩家加入跳楼机是否成功
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if hasAuthority then
        local actor = FindRideActor(self, "Tiaolouji") -- 当前跳楼机Actor
        if actor and actor.JoinPlayer then
            --[[ output log disabled ]]
            local actionOk, actionError = pcall(function() -- 加入跳楼机调用的保护执行结果与错误信息
                actor:JoinPlayer(self)
            end)
            if actionOk then
                actionSuccess = true
                --[[ output log disabled ]]
            else
                ugcprint("【CF_KHDRPC+" .. funcName .. "】错误: JoinPlayer调用失败，Error=" .. tostring(actionError))
            end
        else
            --[[ output log disabled ]]
        end
    else
        --[[ output log disabled ]]
    end
    ugcprint("【CF_KHDRPC+" .. funcName .. "】=== [玩家加入跳楼机]完毕：" .. (actionSuccess and "成功" or "失败") .. " ===")
end

--- 服务端RPC：玩家离开跳楼机
--- @param self UGCPlayerController_C 玩家控制器
function CF_KHDRPC.ServerRPC_LeaveTiaolouji(self)
    local funcName = "ServerRPC_LeaveTiaolouji" -- 当前RPC函数名
    local hasAuthority = self and self:HasAuthority() or false -- 当前调用是否运行在服务端权威端
    local actionSuccess = false -- 玩家离开跳楼机是否成功
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if hasAuthority then
        local actor = FindRideActor(self, "Tiaolouji") -- 当前跳楼机Actor
        if actor and actor.LeavePlayer then
            --[[ output log disabled ]]
            local actionOk, actionError = pcall(function() -- 离开跳楼机调用的保护执行结果与错误信息
                actor:LeavePlayer(self)
            end)
            if actionOk then
                actionSuccess = true
                --[[ output log disabled ]]
            else
                ugcprint("【CF_KHDRPC+" .. funcName .. "】错误: LeavePlayer调用失败，Error=" .. tostring(actionError))
            end
        else
            --[[ output log disabled ]]
        end
    else
        --[[ output log disabled ]]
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
        --[[ output log disabled ]]
        return
    end
    if PetActor.IsWorking ~= true then
        --[[ output log disabled ]]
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
    pcall(function() require("Script.Common.Utils.TaskCenterServer").RecordEvent(self, "assist", 1) end)
    -- 给助力玩家发金币奖励：商业化测试用例「帮助助力方：获得对方宠物当次打工同等金币奖励」
    -- 即 宠物GoldRate × 区域基础金币 × 1.0，比例常量由 PowerCharmManager.GetBoosterGoldRate 提供。
    local goldRate = UGCAttributeSystem.GetGameAttributeValue(PetActor, "GoldRate") or 1.0
    local baseGold = UGCAttributeSystem.GetGameAttributeValue(PetActor, "BaseWorkGold") or 0
    local boosterGoldRate = PowerCharmManager.GetBoosterGoldRate() -- 助力方金币比例
    local bonuses = require("Script.Common.Utils.TitleSystem").GetProgressionBonuses(self)
    boosterGoldRate = boosterGoldRate * (1 + (bonuses.effects.AssistGold or 0))
    ugcprint("[助力] 助力方金币结算: GoldRate=" .. tostring(goldRate) .. ", BaseWorkGold=" .. tostring(baseGold) .. ", BoosterGoldRate=" .. tostring(boosterGoldRate))
    local boosterGold = math.floor(goldRate * baseGold * boosterGoldRate)
    if boosterGold > 0 then
        local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
        if playerPawn then
            UGCAttributeSystem.AddGameAttributeValue(playerPawn, "Gold", boosterGold) -- 增加助力金币奖励
        end
    end
    --[[ output log disabled ]]
    -- 通知客户端标记已助力状态（刷新头顶显示）+ 即时 3D 飘字反馈（G6）
    local boosterPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self) -- 助力方 Pawn，用于取昵称
    local boosterName = "" -- 助力方昵称；取不到时传空串，飘字只显示加成不显示名字
    if boosterPawn then
        local okName, nameOrError = pcall(function()
            return UGCPawnAttrSystem.GetPlayerName(boosterPawn)
        end)
        if okName and nameOrError ~= nil then
            boosterName = tostring(nameOrError)
        end
    end
    -- 叠加次数只存在服务端会话数据里，客户端读不到，必须随 RPC 下发
    local boostStack = PowerCharmManager.GetBoostCount(PetActor) or 0
    UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientMarkPetBoosted", PetActor, boosterName, boostStack)
    -- 通知对应宠物更新头顶显示
    UGCGameSystem.SendModeCustomEvent("RefreshPetPowerUI", PetActor)
end

----------------------------------------------------------------------
-- 绿洲币宠物自选券兑换（服务端权威事务）
----------------------------------------------------------------------

local OASIS_VOUCHER_ITEM_ID = 8310078 -- 绿洲币宠物自选券的实体物品ID（UGCBattleItem 8310078）
local OASIS_VOUCHER_LOCK_KEY = "_oasisVoucherExchangeInProgress" -- 三只绿洲币宠物共用的玩家级券兑换锁
local OASIS_VOUCHER_HALT_KEY = "_oasisVoucherExchangeHalted" -- 券扣减/存档状态异常后的停新兑换标记
local OASIS_VOUCHER_CONFIG = {
    QLCWD = { ProductID = 9000047, PurchaseBit = 1, DisplayName = "青龙" }, -- 青龙：官方商品9000047，永久位1
    BHCWD = { ProductID = 9000048, PurchaseBit = 2, DisplayName = "白虎" }, -- 白虎：官方商品9000048，永久位2
    HLCWD = { ProductID = 9000049, PurchaseBit = 4, DisplayName = "九尾狐" }, -- 九尾狐：官方商品9000049，永久位4
    NWCWD = { ProductID = 9000053, PurchaseBit = 8, DisplayName = "奶泡蛙" }, -- 奶泡蛙：官方商品9000053，永久位8
    WLCWD = { ProductID = 9000054, PurchaseBit = 16, DisplayName = "啸月狼" }, -- 啸月狼：官方商品9000054，永久位16
    XWCWD = { ProductID = 9000055, PurchaseBit = 32, DisplayName = "玄武" }, -- 玄武：官方商品9000055，永久位32
    KFCWD = { ProductID = 9000056, PurchaseBit = 64, DisplayName = "翠小羽" }, -- 翠小羽：官方商品9000056，永久位64
    SYCWD = { ProductID = 9000057, PurchaseBit = 128, DisplayName = "潮流鲨" }, -- 潮流鲨：官方商品9000057，永久位128
    XHCWD = { ProductID = 9000058, PurchaseBit = 256, DisplayName = "香蕉猴" }, -- 香蕉猴：官方商品9000058，永久位256
    HXCWD = { ProductID = 9000059, PurchaseBit = 512, DisplayName = "巧手浣熊" }, -- 巧手浣熊：官方商品9000059，永久位512
    HBCWD = { ProductID = 9000060, PurchaseBit = 1024, DisplayName = "波波海豹" }, -- 波波海豹：官方商品9000060，永久位1024
    MYCWD = { ProductID = 9000061, PurchaseBit = 2048, DisplayName = "卷角云羊" }, -- 卷角云羊：官方商品9000061，永久位2048
}

--- 向客户端显示一条提示文本。
--- @param self UGCPlayerController_C 玩家控制器
--- @param tipText string 提示文本
--- @return nil 无返回值
local function ShowOasisVoucherTip(self, tipText)
    local tipOk, tipError = pcall(function()
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientShowTiShi", tostring(tipText))
    end)
    if not tipOk then
        ugcprint("【CF_KHDRPC+ShowOasisVoucherTip】警告: 客户端提示发送失败, Error=" .. tostring(tipError))
    end
end

--- 服务端：使用1张绿洲币宠物自选券兑换指定宠物。
--- 只接受宠物池行名（QLCWD/BHCWD/HLCWD），客户端不得传入商品ID、价格、数量或宠物路径。
--- 事务顺序：白名单/就绪/已拥有校验 -> 读券 -> 扣券并回读差恰1 -> 写永久位并合并存档 -> 只生成一次宠物。
--- 失败处置：差0拒绝本次；读失败或异常差停新兑换且不盲退重扣；生成失败不返券、不重发，保留权益待重登补发。
--- @param self UGCPlayerController_C 服务端玩家控制器
--- @param RowName string 宠物池行名（QLCWD/BHCWD/HLCWD）
--- @return nil 无返回值
function CF_KHDRPC.ServerRPC_ExchangeOasisPetWithVoucher(self, RowName)
    if not self then
        ugcprint("【CF_KHDRPC+ServerRPC_ExchangeOasisPetWithVoucher】错误: self为空，拒绝兑换")
        return
    end
    local hasAuthority = self:HasAuthority() -- 当前RPC是否在服务端执行
    if not hasAuthority then
        ugcprint("【CF_KHDRPC+ServerRPC_ExchangeOasisPetWithVoucher】错误: 客户端调用服务端RPC，拒绝执行")
        return
    end

    local config = OASIS_VOUCHER_CONFIG[RowName] -- 当前请求对应的宠物池配置
    if not config then
        ugcprint("【CF_KHDRPC+ServerRPC_ExchangeOasisPetWithVoucher】错误: 行名不在白名单，拒绝兑换, RowName=" .. tostring(RowName))
        ShowOasisVoucherTip(self, "无效的兑换请求")
        return
    end

    if self[OASIS_VOUCHER_HALT_KEY] == true then
        ugcprint("【CF_KHDRPC+ServerRPC_ExchangeOasisPetWithVoucher】错误: 券兑换处于停用状态，拒绝新兑换, RowName=" .. tostring(RowName))
        ShowOasisVoucherTip(self, "自选券兑换暂不可用，请稍后重试")
        return
    end
    if self[OASIS_VOUCHER_LOCK_KEY] == true then
        ugcprint("【CF_KHDRPC+ServerRPC_ExchangeOasisPetWithVoucher】错误: 玩家券兑换锁已占用，拒绝并发兑换, RowName=" .. tostring(RowName))
        ShowOasisVoucherTip(self, "兑换处理中，请稍候")
        return
    end

    local archiveReady = self.IsPetArchiveReady and self:IsPetArchiveReady() or (self._PetArchiveReady == true) -- 宠物存档是否已恢复完成
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self) -- 当前玩家Pawn
    local PlayerState = UGCGameSystem.GetPlayerStateByPlayerController(self) -- 当前玩家状态（宠物生成入口）
    local petDataArrReady = self.PetDataArr ~= nil -- 运行时宠物数组是否已初始化
    local petDataStrctReady = self.PetDataStrct ~= nil -- 持久化宠物记录数组是否已初始化
    local warehouseReady = self.WarehouseData ~= nil -- 仓库数据数组是否已初始化
    if archiveReady ~= true or not PlayerPawn or not PlayerState or not petDataArrReady or not petDataStrctReady or not warehouseReady then
        ugcprint("【CF_KHDRPC+ServerRPC_ExchangeOasisPetWithVoucher】错误: 玩家档案/宠物/背包未就绪，拒绝兑换, ArchiveReady=" .. tostring(archiveReady) .. ", Pawn=" .. tostring(PlayerPawn) .. ", PlayerState=" .. tostring(PlayerState) .. ", PetDataArr=" .. tostring(petDataArrReady) .. ", PetDataStrct=" .. tostring(petDataStrctReady) .. ", Warehouse=" .. tostring(warehouseReady))
        ShowOasisVoucherTip(self, "数据加载中，请稍后重试")
        return
    end

    local oldFlags = tonumber(self._oasisPetPurchaseFlags) or 0 -- 当前三只绿洲币宠物的永久购买标记位
    local alreadyPurchased = math.floor(oldFlags / config.PurchaseBit) % 2 == 1 -- 目标宠物是否已有永久购买位
    if alreadyPurchased then
        ugcprint("【CF_KHDRPC+ServerRPC_ExchangeOasisPetWithVoucher】错误: 目标宠物已有永久购买位，拒绝兑换, RowName=" .. tostring(RowName) .. ", Flags=" .. tostring(oldFlags))
        ShowOasisVoucherTip(self, "该宠物已拥有，请选择其他宠物")
        return
    end

    local petPoolTablePath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Data/Table/Customized/PetPool/' .. RowName .. '.' .. RowName) -- 目标宠物池表完整路径
    local rowCount = petPoolTablePath and (UGCGameSystem.GetTableCount(petPoolTablePath) or 0) or 0 -- 宠物池配置行数
    local rowData = rowCount == 1 and UGCGameSystem.GetTableDataByRowName(petPoolTablePath, 1) or nil -- 宠物池首行配置（三池各恰一条）
    if not rowData then
        ugcprint("【CF_KHDRPC+ServerRPC_ExchangeOasisPetWithVoucher】错误: 宠物池行数不是1或读取失败，拒绝兑换, RowName=" .. tostring(RowName) .. ", RowCount=" .. tostring(rowCount))
        ShowOasisVoucherTip(self, "宠物配置异常，请联系管理员")
        return
    end
    local petPath = rowData.PetPath or "" -- 目标宠物蓝图路径
    if petPath == "" then
        ugcprint("【CF_KHDRPC+ServerRPC_ExchangeOasisPetWithVoucher】错误: 宠物池PetPath为空，拒绝兑换, RowName=" .. tostring(RowName))
        ShowOasisVoucherTip(self, "宠物配置异常，请联系管理员")
        return
    end

    local ownedPetKeys = BuildOwnedPetKeys(self) -- 已拥有宠物路径/ID集合（跨运行时数组与仓库）
    if ownedPetKeys["path:" .. tostring(petPath)] then
        ugcprint("【CF_KHDRPC+ServerRPC_ExchangeOasisPetWithVoucher】错误: 目标宠物路径已拥有，拒绝兑换, RowName=" .. tostring(RowName) .. ", PetPath=" .. tostring(petPath))
        ShowOasisVoucherTip(self, "该宠物已拥有，请选择其他宠物")
        return
    end

    local countReadOk, countResult = pcall(function()
        return UGCBackpackSystemV2.GetItemCountV2(self, OASIS_VOUCHER_ITEM_ID)
    end)
    local beforeCount = countReadOk and tonumber(countResult) or nil -- 扣券前自选券数量
    if beforeCount == nil then
        self[OASIS_VOUCHER_HALT_KEY] = true
        ugcprint("【CF_KHDRPC+ServerRPC_ExchangeOasisPetWithVoucher】错误: 扣券前背包读取失败，停止新兑换, Error=" .. tostring(countResult))
        ShowOasisVoucherTip(self, "背包状态异常，已暂停自选券兑换")
        return
    end
    if beforeCount <= 0 then
        ugcprint("【CF_KHDRPC+ServerRPC_ExchangeOasisPetWithVoucher】分支: 自选券不足，拒绝兑换, Count=" .. tostring(beforeCount))
        ShowOasisVoucherTip(self, "没有可用的绿洲币宠物自选券")
        return
    end

    self[OASIS_VOUCHER_LOCK_KEY] = true
    local transactionOk, transactionError = pcall(function()
        local removeOk, removeError = pcall(function()
            UGCBackpackSystemV2.RemoveItemV2(self, OASIS_VOUCHER_ITEM_ID, 1)
        end)
        if not removeOk then
            ugcprint("【CF_KHDRPC+ServerRPC_ExchangeOasisPetWithVoucher】警告: 扣券调用异常，继续回读确认是否已扣, Error=" .. tostring(removeError))
        end

        local afterReadOk, afterResult = pcall(function()
            return UGCBackpackSystemV2.GetItemCountV2(self, OASIS_VOUCHER_ITEM_ID)
        end)
        local afterCount = afterReadOk and tonumber(afterResult) or nil -- 扣券后自选券数量
        if afterCount == nil then
            self[OASIS_VOUCHER_HALT_KEY] = true
            ugcprint("【CF_KHDRPC+ServerRPC_ExchangeOasisPetWithVoucher】错误: 扣券后背包回读失败，停止新兑换且不盲目退券, Error=" .. tostring(afterResult))
            ShowOasisVoucherTip(self, "背包状态异常，已暂停自选券兑换")
            return
        end
        local consumedCount = beforeCount - afterCount -- 本次实际扣减数量
        if consumedCount == 0 then
            ugcprint("【CF_KHDRPC+ServerRPC_ExchangeOasisPetWithVoucher】分支: 券数量未变化，判定未扣除，拒绝本次兑换, Before=" .. tostring(beforeCount) .. ", After=" .. tostring(afterCount))
            ShowOasisVoucherTip(self, "自选券扣除失败，请稍后重试")
            return
        end
        if consumedCount ~= 1 then
            self[OASIS_VOUCHER_HALT_KEY] = true
            ugcprint("【CF_KHDRPC+ServerRPC_ExchangeOasisPetWithVoucher】错误: 券扣减数量异常，停止新兑换且不盲目退券, Before=" .. tostring(beforeCount) .. ", After=" .. tostring(afterCount) .. ", Consumed=" .. tostring(consumedCount))
            ShowOasisVoucherTip(self, "背包状态异常，已暂停自选券兑换")
            return
        end

        -- 扣券已由前后差值恰1确认：立即写永久购买位并基于最新存档整表合并。
        local newFlags = oldFlags + config.PurchaseBit -- 本次兑换后的三宠永久购买标记位
        self._oasisPetPurchaseFlags = newFlags
        local archiveUpdateOk, archiveUpdateReason = ControllerExitGame.UpdatePlayerArchive(self, "OasisVoucherExchange", function(PlayerData, playerUID)
            PlayerData["OasisPetPurchaseFlags"] = newFlags
            ugcprint("【CF_KHDRPC+ServerRPC_ExchangeOasisPetWithVoucher】关键数据: UID=" .. tostring(playerUID) .. ", OasisPetPurchaseFlags=" .. tostring(newFlags))
            return true
        end)
        if not archiveUpdateOk then
            self[OASIS_VOUCHER_HALT_KEY] = true
            ugcprint("【CF_KHDRPC+ServerRPC_ExchangeOasisPetWithVoucher】错误: 购买位存档失败，保留本局权益并停止新兑换, Reason=" .. tostring(archiveUpdateReason))
        end

        local petName = rowData.Name or config.DisplayName -- 宠物显示名称
        local iconTexture = rowData.Texture or "" -- 宠物图标纹理路径
        local modelName = rowData.ModelName or "" -- 宠物3D展示模型名
        local spawnOk, spawnedPetActor = pcall(function()
            return PlayerState:SpawnPet(petPath, { X = 0, Y = 0, Z = 0 }, { X = 1.0, Y = 1.0, Z = 1.0 }, petName, iconTexture, nil, modelName)
        end)
        if not spawnOk or not spawnedPetActor then
            self[OASIS_VOUCHER_HALT_KEY] = true
            ugcprint("【CF_KHDRPC+ServerRPC_ExchangeOasisPetWithVoucher】错误: 宠物生成失败或返回nil，可能已有部分副作用；保留权益待重登补发，不返券不重发, RowName=" .. tostring(RowName) .. ", Ok=" .. tostring(spawnOk) .. ", Result=" .. tostring(spawnedPetActor))
            UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientSyncOasisPetPurchaseFlags", newFlags)
            ShowOasisVoucherTip(self, "兑换已受理，宠物发放异常，请重新登录后查看")
            return
        end

        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientSyncOasisPetPurchaseFlags", newFlags)
        ugcprint("【CF_KHDRPC+ServerRPC_ExchangeOasisPetWithVoucher】出口: 券兑换成功, RowName=" .. tostring(RowName) .. ", Pet=" .. tostring(petName) .. ", Flags=" .. tostring(newFlags))
        ShowOasisVoucherTip(self, "兑换成功：" .. tostring(petName))
    end)
    if not transactionOk then
        self[OASIS_VOUCHER_HALT_KEY] = true
        ugcprint("【CF_KHDRPC+ServerRPC_ExchangeOasisPetWithVoucher】错误: 券兑换事务异常，停止新兑换, Error=" .. tostring(transactionError))
        ShowOasisVoucherTip(self, "兑换异常，请稍后重试")
    end
    self[OASIS_VOUCHER_LOCK_KEY] = false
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

--- 【排行榜匿名设置】服务端接收玩家在排行榜匿名弹窗中确认的选择。
--- 官方链路是客户端 RankingListComponent:SetPrivacyState -> 引擎 RPC Server_SetRankListPrivacy，
--- 但在缺少 AreaID 的环境（DS 日志「[RankingListManagerGamePart] Server_SetRankListPrivacy AreaID is Nil」，
--- PIE/外研线）服务端会丢弃该设置，引擎值恒为 0，表现为弹窗重开显示关闭且跨局无法保留。
--- 本 RPC 保留官方写入尝试，同时把玩家选择落到工程侧（进程内缓存 + 玩家存档）。
--- @param self UGCPlayerController_C 服务端玩家控制器
--- @param state number 玩家确认的匿名状态（0=非匿名上榜，1=匿名上榜）
function CF_KHDRPC.ServerRPC_SetRankPrivacyState(self, state)
    if self == nil then
        ugcprint("【CF_KHDRPC+ServerRPC_SetRankPrivacyState】错误: self 为空，无法处理匿名设置")
        return
    end
    local hasAuthority = false -- 端侧权威校验结果
    pcall(function()
        hasAuthority = self:HasAuthority()
    end)
    if hasAuthority ~= true then
        ugcprint("【CF_KHDRPC+ServerRPC_SetRankPrivacyState】错误: 非服务端调用，拒绝处理匿名设置, HasAuthority=" .. tostring(hasAuthority))
        return
    end

    local RankPrivacyHelper = require("Script.Common.Utils.RankPrivacyHelper") -- 匿名状态工程侧存储
    local saved = RankPrivacyHelper.SetLocalState(self, state) -- 工程侧缓存写入结果
    if saved ~= true then
        ugcprint("【CF_KHDRPC+ServerRPC_SetRankPrivacyState】错误: 工程侧匿名状态写入失败，放弃本次设置, State=" .. tostring(state))
        return
    end

    local writeOk = RankPrivacyHelper.WriteToGlobalActor(self, state) -- 官方引擎写入尝试结果
    local readBack = RankPrivacyHelper.ReadFromGlobalActor(self) -- 回读引擎值用于核对是否真正落地
    if readBack ~= tonumber(state) then
        ugcprint("【CF_KHDRPC+ServerRPC_SetRankPrivacyState】错误: 引擎侧匿名状态未落地，疑似榜单 GamePart 缺少 AreaID，已仅保留工程侧记录, Expected=" .. tostring(state) .. ", ReadBack=" .. tostring(readBack))
    end
    RankPrivacyHelper.SyncToAllClients(self) -- 把控权后的状态同步给所有榜单查看客户端
    ugcprint("【CF_KHDRPC+ServerRPC_SetRankPrivacyState】出口: State=" .. tostring(state) .. ", EngineWriteOk=" .. tostring(writeOk) .. ", EngineReadBack=" .. tostring(readBack) .. ", Broadcast=true")
end

-- 只允许操作发送者自己的佩戴位，所有属性和可用性由服务端决定。
function CF_KHDRPC.ServerRPC_TitleBook(self, action, key, clicked)
    if not self:HasAuthority() then return end
    if action=="viewed" then
        if type(key)~="number" or key<1 or key>=math.huge or key~=math.floor(key) then return end
        local titles=require("Script.Common.Utils.TitleSystem")
        local called,confirmed=pcall(titles.SyncViewed,self,key,nil,clicked)
        if called and confirmed then titles.SendSnapshot(self,action,true) end
        return
    end
    if action=="open" then
        if type(key)~="number" or key<1 or key>2147483647 or key~=math.floor(key) then return end
    elseif action~="sync" and action~="wear" then return end
    local config = require("Script.Common.Utils.TitleConfig")
    local titles = require("Script.Common.Utils.TitleSystem")
    local uid = UGCGameSystem.GetUIDByPlayerController(self)
    if not uid or tonumber(uid) == 0 then return end
    -- 三个榜独立校验，客户端不能提交称号归属或名次。
    local actor = TryCall(GetGlobalActor, nil)
    local held, confirmed = {}, {}
    for _, entry in ipairs(config.DYNAMIC_LIST) do
        local data = TryCall(function()
            return actor and actor:GetPlayerRankData(uid, entry.RankSlot, 0)
        end, nil)
        local rank = data and tonumber(data.Rank)
        local score = data and tonumber(data.Score)
        -- 空榜可能返回占位第一名。缺少积分时不覆盖原有佩戴存档。
        if rank and (rank ~= 1 or score) then confirmed[entry.Key] = true end
        if rank == 1 and score and score > 0 then held[entry.Key] = true end
    end
    local before = titles.GetWearing(self)
    local ok = titles.RefreshDynamic(self, held, confirmed, true)
    if ok then pcall(titles.SyncViewed,self,nil,confirmed) end
    if action == "wear" then
        ok = ok and type(key) == "string" and (key == "" or config.Has(key)) and titles.SetWearing(self, key)
    end
    local current = titles.GetWearing(self) or ""
    local item = config.Get(current)
    titles.SendSnapshot(self,action,ok,action=="open" and key or nil)
    -- 广播服务端实际佩戴位，兼容迟加入玩家的 SelectedChenHao 重放。
    if before ~= current or self.SelectedChenHao ~= current or action == "wear" then
        self.SelectedChenHao = current
        for _, pc in pairs(UGCGameSystem.GetAllPlayerController() or {}) do
            if pc then
                UnrealNetwork.CallUnrealRPC(pc, pc, "FWDRPC_Call", "ClientBroadcastSelectedChenHao", self.PlayerKey, current)
            end
        end
        if before ~= current or item then BroadcastExclusiveTitleTextToClients(uid, "") end
    end
end

-- 启动期即声明允许的精确键，首次请求再加载模块，避免依赖客户端触发服务端初始化。
-- 不注册旧宠跃迁；词条只查询，正式洗练扣费不在此路径。
function CF_KHDRPC.ServerRPC_QueryReborn(self, pet, requestId)
    return require("Script.Common.Utils.RebornSystem").ServerRPC_QueryReborn(self, pet, requestId)
end

function CF_KHDRPC.ServerRPC_Reborn(self, pet, keep, expected, requestId)
    return require("Script.Common.Utils.RebornSystem").ServerRPC_Reborn(self, pet, keep, expected, requestId)
end

function CF_KHDRPC.ServerRPC_PolishPetEntry(self, pet, seq, choice)
    return require("Script.Common.Utils.PetEntrySystem").ServerRPC_PolishPetEntry(self, pet, seq, choice)
end

function CF_KHDRPC.ServerRPC_QueryPetEntry(self, pet, seq, reviewQuote)
    local entries = require("Script.Common.Utils.PetEntrySystem")
    if type(entries.ServerRPC_QueryPetEntry) == "function" then
        return entries.ServerRPC_QueryPetEntry(self, pet, seq, reviewQuote)
    end
end

----------------------------------------------------------------------
-- （2）期宠物抽奖轮盘 / 星砂商店 / 自选箱与状态同步 RPC
----------------------------------------------------------------------

--- 服务端RPC：同步（2）期轮盘保底、虚拟账本、图鉴与仓库槽位 PetKey 元数据到客户端。
--- @param self UGCPlayerController_C 服务端玩家控制器
function CF_KHDRPC.ServerRPC_RequestPhase2Sync(self)
    if not self or not self:HasAuthority() then
        return
    end
    local PetWheelService = require("Script.Common.PetWheelService")
    local payload = PetWheelService.BuildClientSyncPayload(self)
    pcall(function()
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientSyncPhase2State", payload)
    end)
    local PetDexService = require("Script.Common.Service.PetDexService")
    PetDexService.RefreshChaosSupremeAura(self)
    PetDexService.SyncToClient(self)
    pcall(function()
        local PetStarService = require("Script.Common.PetStarService")
        PetStarService.SyncAllPetStarAurasToClient(self)
    end)
end

--- 三秒内的多次点击合并。只修改可信最新档内已有宠物的心爱字段，不用显示顺序推测存档位置。
local function QueueFavoriteSave(controller, changes)
    local tag = "【CF_KHDRPC+QueueFavoriteSave】"
    ugcprint(tag .. "入口 self=" .. tostring(controller) .. " HasAuthority=" .. tostring(controller:HasAuthority()))
    if changes.pending then
        ugcprint(tag .. "分支: 合并到已排队的心爱更新")
        return
    end
    changes.pending = true
    local scheduled, scheduleError = pcall(UGCGameSystem.SetTimer, controller, function()
        changes.pending = nil
        local ok, submitted, reason = pcall(function()
            if not controller:HasAuthority() or controller._WarehouseFavoriteByEntry ~= changes
                or controller._PlayerArchiveLoaded ~= true or controller._PlayerArchiveTrusted ~= true
                or ControllerExitGame.IsPlayerBusinessBlocked(controller) then
                return false, "会话已变化、存档未就绪或正在退出"
            end
            local original = controller._LoadedPetDataSnapshot -- 只读登录时原始槽，不修改原始快照。
            if type(original) ~= "table" then return false, "缺少原始宠物快照" end
            local targets = {} -- 仅选取本次登录时已存在、来源唯一的记录。
            local seen = {}
            for _, progress in ipairs(ExpLevelUp.GetProgressEntries(controller) or {}) do
                local source = progress.OriginIndex
                if source and original[source] then
                    if seen[source] then return false, "重复来源槽" end
                    seen[source] = true
                    if type(changes[progress]) == "boolean" then
                        targets[source] = changes[progress]
                    end
                end
            end
            if not next(targets) then return false, "新增宠物随统一快照保存" end
            return ControllerExitGame.UpdatePlayerArchive(controller, "WarehouseFavorite", function(latest)
                local pets = latest.PetData
                if type(pets) ~= "table" or #pets < #original then return false end
                local changed = false
                for source, flag in pairs(targets) do
                    local row, old = pets[source], original[source]
                    if type(row) ~= "table" or type(old) ~= "table" or type(old.Path) ~= "string"
                        or old.Path == "" or row.Path ~= old.Path
                        or (old.PetKey and row.PetKey and old.PetKey ~= row.PetKey) then
                        ugcprint(tag .. "拒绝提交: 原始槽身份不一致 slot=" .. tostring(source))
                        return false
                    end
                    if (row.IsFavorite == true) ~= flag then changed = true end
                end
                if not changed then return false end
                for source, flag in pairs(targets) do pets[source].IsFavorite = flag end
                return true
            end, true)
        end)
        if not ok then
            ugcprint(tag .. "错误: 保留统一快照路径 error=" .. tostring(submitted))
        else
            ugcprint(tag .. "出口: 心爱字段提交=" .. tostring(submitted) .. " 原因=" .. tostring(reason))
        end
    end, 3, false)
    if not scheduled then
        changes.pending = nil
        ugcprint(tag .. "定时器失败，保留统一快照路径 error=" .. tostring(scheduleError))
    end
end

--- 服务端设置单只仓库宠物的心爱状态，客户端传入原始槽位和点按时的宠物实例。
function CF_KHDRPC.ServerRPC_SetWarehouseFavorite(self, slot, favorite, expectedActor)
    local tag = "【CF_KHDRPC+ServerRPC_SetWarehouseFavorite】" -- 本次操作日志前缀
    local authority = self and self:HasAuthority() == true
    ugcprint(tag .. "入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(authority)
        .. ", slot=" .. tostring(slot) .. ", favorite=" .. tostring(favorite) .. ", actor=" .. tostring(expectedActor))
    if not authority or type(slot) ~= "number" or slot < 1 or slot > 36 or slot ~= math.floor(slot)
        or type(favorite) ~= "boolean" or not expectedActor then
        ugcprint(tag .. "错误出口: 端侧或参数无效，拒绝操作")
        return
    end
    -- 只改实例元数据，统一由宠物快照保存，避免快速切换时反复整写玩家存档。
    local ok, result = pcall(function()
        if self._PlayerArchiveLoaded ~= true or self._ArchiveExitStarted == true then
            return "存档未就绪或已退出"
        end
        local warehouse = self.WarehouseData -- 服务端实际仓库
        local entry = warehouse and slot <= #warehouse and warehouse[slot] or nil
        if not entry or entry.PetActor ~= expectedActor or not IsOwnedPetActor(self, expectedActor) then
            return "原槽或归属不符"
        end
        local helper = require("Script.Common.Utils.Phase2ArchiveHelper")
        local blocked, reason = ControllerExitGame.IsPlayerBusinessBlocked(self)
        if blocked then return "存档忙: " .. tostring(reason) end
        local target = nil -- 原槽可能随仓库变化，按 Actor 找到唯一权威进度条目。
        for _, progress in ipairs(ExpLevelUp.GetProgressEntries(self) or {}) do
            if progress.Actor == expectedActor then
                if target then return "重复宠物进度条目" end
                target = progress
            end
        end
        if not target then return "宠物进度尚未绑定" end
        local merged = helper.SetPetRuntimeMeta(self, expectedActor, { IsFavorite = favorite })
        if not merged or merged.IsFavorite ~= favorite then
            return "心爱标记回读不符"
        end
        self._WarehouseFavoriteByEntry = self._WarehouseFavoriteByEntry or {}
        self._WarehouseFavoriteByEntry[target] = favorite -- Actor 提前销毁后仍可按权威条目保存。
        QueueFavoriteSave(self, self._WarehouseFavoriteByEntry)
        ugcprint(tag .. "关键数据: 原槽=" .. tostring(slot) .. ", IsFavorite=" .. tostring(merged.IsFavorite))
        local service = require("Script.Common.PetWheelService")
        local payload = service.BuildClientSyncPayload(self) -- 仅回传本人权威状态。
        UnrealNetwork.CallUnrealRPC(self, self, "FWDRPC_Call", "ClientSyncPhase2State", payload)
        return true
    end)
    if not ok or result ~= true then
        ugcprint(tag .. "错误出口: slot=" .. tostring(slot) .. ", error=" .. tostring(result))
        return
    end
    ugcprint(tag .. "出口: 已下发仓库状态, slot=" .. tostring(slot) .. ", favorite=" .. tostring(favorite))
end

--- 服务端RPC：领取 6 大图鉴羁绊首集齐一次性奖励。
--- @param self UGCPlayerController_C 服务端玩家控制器
--- @param bondIndex number 1..6
function CF_KHDRPC.ServerRPC_ClaimDexBondReward(self, bondIndex)
    if not self or not self:HasAuthority() then
        return
    end
    local PetDexService = require("Script.Common.Service.PetDexService")
    PetDexService.ClaimBondReward(self, bondIndex)
end

--- 服务端RPC：领取 1~15 级图鉴总积分里程碑奖励。
--- @param self UGCPlayerController_C 服务端玩家控制器
--- @param milestoneLevel number 1..15
function CF_KHDRPC.ServerRPC_ClaimDexMilestone(self, milestoneLevel)
    if not self or not self:HasAuthority() then
        return
    end
    local PetDexService = require("Script.Common.Service.PetDexService")
    PetDexService.ClaimMilestoneReward(self, milestoneLevel)
end

--- 服务端RPC：宠物抽奖轮盘抽取（1 抽 / 10 抽）。
--- @param self UGCPlayerController_C 服务端玩家控制器
--- @param drawCount number 1 | 10
function CF_KHDRPC.ServerRPC_SpinPetWheel(self, drawCount)
    if not self or not self:HasAuthority() then
        return
    end
    local PetWheelService = require("Script.Common.PetWheelService")
    PetWheelService.HandleSpinRequest(self, drawCount)
end

--- 服务端RPC：幸运星砂商店兑换。
--- @param self UGCPlayerController_C 服务端玩家控制器
--- @param shopItemId string 商品ID
--- @param buyCount number|nil 购买份数（默认1）
function CF_KHDRPC.ServerRPC_BuySandShopItem(self, shopItemId, buyCount)
    if not self or not self:HasAuthority() then
        return
    end
    local PetWheelService = require("Script.Common.PetWheelService")
    PetWheelService.HandleBuySandShopItem(self, shopItemId, buyCount)
end

--- 服务端RPC：打开 SSR / UR 自选箱确认选择。
--- @param self UGCPlayerController_C 服务端玩家控制器
--- @param boxItemId number 8320031 | 8320032
--- @param targetPetKey string 目标宠物 PetKey
function CF_KHDRPC.ServerRPC_OpenPetSelectBox(self, boxItemId, targetPetKey)
    if not self or not self:HasAuthority() then
        return
    end
    local PetWheelService = require("Script.Common.PetWheelService")
    PetWheelService.HandleOpenPetSelectBox(self, boxItemId, targetPetKey)
end

----------------------------------------------------------------------
-- （2）期神宠圣殿直购预检 & 单宠星魂突破 / UR 2.5:1 兑换 RPC
----------------------------------------------------------------------

--- 服务端RPC：神宠圣殿逐阶直购预检（防跳买校验通过后通知客户端发起直购）
function CF_KHDRPC.ServerRPC_RequestTempleBuyCheck(self, templeId, targetTier)
    if not self or not self:HasAuthority() then
        return
    end
    local PetTempleService = require("Script.Common.PetTempleService")
    PetTempleService.HandleRequestBuyCheck(self, templeId, targetTier)
end

--- 服务端RPC：单宠星魂突破（1~5 星）
function CF_KHDRPC.ServerRPC_PetStarUp(self, petSlotIndex, useUniversal)
    if not self or not self:HasAuthority() then
        return
    end
    local PetStarService = require("Script.Common.PetStarService")
    PetStarService.HandlePetStarUp(self, petSlotIndex, useUniversal)
end

--- 服务端RPC：万能碎片 2.5:1 兑换已拥有 UR 专属碎片（5 万能 → 2 专属）
function CF_KHDRPC.ServerRPC_ConvertUniversalToURShard(self, urPetKey, groupCount)
    if not self or not self:HasAuthority() then
        return
    end
    local PetStarService = require("Script.Common.PetStarService")
    PetStarService.HandleConvertUniversalToURShard(self, urPetKey, groupCount)
end

setmetatable(CF_KHDRPC, {
    __call = function(t, funcName, ...)
        local fn = t[funcName]
        if fn then
            fn(...)
        else
            --[[ output log disabled ]]
        end
    end
})

--- 只允许本人刷新当前订阅的原槽宠物，客户端不传入任何结算数据。
function CF_KHDRPC.ServerRPC_RefreshWorkRateSource(self, token)
    if not self:HasAuthority() or type(token) ~= "number" or self._rateSourceToken ~= token then
        ugcprint("【CF_KHDRPC+ServerRPC_RefreshWorkRateSource】忽略无效代次 token=" .. tostring(token))
        return
    end
    local ok, result = pcall(function()
        local actor = self._rateSourceActor
        if not actor or not UGCObjectUtility.IsObjectValid(actor) then return "宠物失效" end
        local watch = actor._workRateWatch
        if not watch or watch.owner ~= self or watch.token ~= token or not self.WarehouseData
            or watch.slot < 1 or watch.slot > self.WarehouseData:Num() then return "订阅已变更" end
        local entry = self.WarehouseData[watch.slot]
        if not entry or entry.PetActor ~= actor then return "原槽已变更" end
        local now = TimeUtils.GetCurrentTimeSec()
        if watch.requestAt == now then return "同秒合并" end
        watch.requestAt = now
        watch.last = nil -- 主动请求必须能补收首次丢失的相同快照。
        actor:CalculateWorkRates()
        return "已刷新"
    end)
    ugcprint("【CF_KHDRPC+ServerRPC_RefreshWorkRateSource】出口 self=" .. tostring(self) .. " HasAuthority=true token="
        .. tostring(token) .. (ok and " result=" or " error=") .. tostring(result))
end

--- 只释放当前请求对应的仓库订阅，延迟关闭不能误伤新选择。
function CF_KHDRPC.ServerRPC_EndWorkRateSource(self, token)
    if not self or not self:HasAuthority() or type(token) ~= "number" or self._rateSourceToken ~= token then
        ugcprint("【CF_KHDRPC+ServerRPC_EndWorkRateSource】忽略无效或过时代次 token=" .. tostring(token))
        return
    end
    local ok, err = pcall(function()
        require("Script.Function.WorkRateSnapshot").Select(self, nil)
    end)
    ugcprint("【CF_KHDRPC+ServerRPC_EndWorkRateSource】出口 self=" .. tostring(self) .. " HasAuthority=true token="
        .. tostring(token) .. " ok=" .. tostring(ok) .. " error=" .. tostring(err))
end

--- 背包每次请求仅打开一个已登记的商城实体礼包，奖励与库存由服务端判定。
function CF_KHDRPC.ServerRPC_OpenShopGift(self, itemID)
    local authority = self and self:HasAuthority() == true
    local prefix = "【CF_KHDRPC+ServerRPC_OpenShopGift】self=" .. tostring(self) .. " HasAuthority=" .. tostring(authority) .. " ItemID=" .. tostring(itemID)
    ugcprint(prefix .. " 入口")
    if not authority or type(itemID) ~= "number" or itemID <= 0 or itemID % 1 ~= 0 then
        ugcprint(prefix .. " 错误退出 error=非权威端或编号非法")
        return
    end
    local ok, result, reason = pcall(function()
        for _, physicalID in pairs(require("Script.Common.ShopGiftIDs")) do
            if physicalID == itemID then
                return require("Script.Common.ShopDelivery").Open(self, itemID)
            end
        end
        return false, "未登记的商城礼包"
    end)
    ugcprint(prefix .. (ok and " 出口 result=" or " 错误退出 error=") .. tostring(result) .. " reason=" .. tostring(reason))
end

--- 本人查询仅传序号。领取另传类别、目标和页面日周键，桥接层校验参数及当前周期。
function CF_KHDRPC.ServerRPC_QueryTaskProgressV2(self, seq, ...)
    return require("Script.Common.Utils.TaskCenterBridge").ServerRPC_QueryTaskProgressV2(self, seq, ...)
end

return CF_KHDRPC
