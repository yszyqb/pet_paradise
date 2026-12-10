---@class UGCPlayerPawn_C:BP_UGCPlayerPawn_C
---@field BP_PCWidgetCreateMgr BP_PCWidgetCreateMgr_C
---@field UGCAnimListCompWithGameplayTag UUGCAnimListCompWithGameplayTag
---@field AELobbyCharAnimListComp UAELobbyCharAnimListComp
---@field PlayerAttributeNames ULuaMapHelper<FString, float>
--Edit Below--
local UGCGameMode = require("Script.Blueprint.UGCGameMode")
---@class UGCPlayerPawn_C:BP_UGCPlayerPawn_C
local UGCEventSystem = require("Script.Common.Utils.UGCEventSystem")
local RankExclusiveTitle = require("Script.Common.Utils.RankExclusiveTitle")
local PlayerExitGame = require("Script.gamemode.PlayerExitGame")
local ExpLevelUp = require("Script.gamemode.ExpLevelUp") -- 会话 token 校验，拒绝旧 Pawn 回调污染新缓存

local UGCPlayerPawn = {}

--[[
    需要监听变化的玩家属性名列表（用于遍历注册/同步）
    与 PlayerExitGame.PlayerAttributeNames 保持一致，避免缓存缺字段导致存档/读档丢失
    注意：self.PlayerAttributeNames 是蓝图 ULuaMapHelper<FString, float> 变量，用于存储缓存值
--]]
local PlayerAttrNameList = PlayerExitGame.PlayerAttributeNames

UGCPlayerPawn.ExclusiveTitleInstance = nil
UGCPlayerPawn.InstanceIndex = nil
UGCPlayerPawn.RankDataDaily = nil
UGCPlayerPawn.RankDataWeekly = nil
UGCPlayerPawn.RankDataMonthly = nil
UGCPlayerPawn.PlayerUID = nil
UGCPlayerPawn.ExternalExclusiveTitleText = nil

local function GetPlayerUIDByPawn(playerPawn)
    local PlayerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(playerPawn)
    if not PlayerController then
        return nil
    end
    return UGCGameSystem.GetUIDByPlayerController(PlayerController)
end

function UGCPlayerPawn:ReceiveBeginPlay()
    local DelayDelegate = ObjectExtend.CreateDelegate(self,
        function()
            -- self:K2_SetActorLocation({X = 2723.0, Y = 8769.0, Z = 4815.0})
            local PlayerState = UGCGameSystem.GetPlayerStateByPlayerPawn(self)
            --[[ output log disabled ]]
            PlayerState:SetAdoptLocation({ X = 21450.0, Y = 28670.0, Z = 188.0 })

            local PetPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/Monsters/Pet.Pet_C')
            local PetClass = UGCObjectUtility.LoadClass(PetPath)
            -- local PetActor = UGCActorComponentUtility.SpawnActor(self, PetClass, {x = 21620.0, y = 28930.0, z = 192.200623}, {x = 0, y = 0, z = 0}, {x = 1, y = 1, z = 1}, self)
            --     PlayerState:SpawnPet("Asset/Blueprint/Prefabs/Monsters/Pet.Pet_C",{X = 0, Y = 0, Z = 0},
            -- {X = 1.0, Y = 1.0, Z = 1.0},"pig")
            --     ugcprint("生成宠物")
            --   UGCGameSystem.SendModeCustomEvent( "WorkGold", self, self)
            --   ugcprint("WorkGold")
        end
    )
    KismetSystemLibrary.K2_SetTimerDelegateForLua(DelayDelegate, self, 5, false)
    --     UGCBackpackSystemV2.AddItemV2(self, 8310016, 2)
    --
    -- local ExclusiveTitlePath = UGCGameSystem.GetUGCResourcesFullPath(
    --     'Asset/Blueprint/Prefabs/UI/ExclusiveTitle.ExclusiveTitle_C'
    -- )
    -- self.InstanceIndex = UGCWidgetManagerSystem.AddObjectPositionUI(
    --     self,
    --     ExclusiveTitlePath,
    --     { X = 0, Y = 0, Z = 120 },
    --     true,
    --     true,
    --     false,
    --     true
    -- )
    -- RevueUICreate = true
    UGCEventSystem:AddListener(RankExclusiveTitle.Events.RankDataChanged, self.OnRankDataChangedEvent, self)

    -- 称号3DUI不再在Pawn创建时挂载，改为选中称号时按需挂载对应名称的Widget
    -- 挂载逻辑见 SetActiveTitleWidget / ClearActiveTitleWidget
    local hasAuthority = self:HasAuthority() -- 当前 Pawn 是否为服务端权威实例
    if hasAuthority then
        self.RevueUICreate = false
        --[[ output log disabled ]]
    else
        self.RevueUICreate = true
        --[[ output log disabled ]]
    end

    -- 注册玩家属性变化监听（服务端），将属性值缓存到 Pawn 本地变量
    -- 确保玩家退出时属性组件清理后，仍能从缓存中读取正确的属性值进行存档
    self:RegisterPlayerAttributeListeners()


    local AttackModifyDelegate = ObjectExtend.CreateDelegate(self,
        function()
            --[[ output log disabled ]]
            self:ModifyPlayerAttack()
        end
    )
    KismetSystemLibrary.K2_SetTimerDelegateForLua(AttackModifyDelegate, self, 3, false)
    --[[ output log disabled ]]
end

-- 延迟回调：增加玩家攻击力
function UGCPlayerPawn:ModifyPlayerAttack()
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    local bOk, ErrorMessage = pcall(function()
        if self:HasAuthority() then
            --[[ output log disabled ]]
            local AttrSystem = self:GetUGCAttributeSystem()
            --[[ output log disabled ]]
            if AttrSystem then
                AttrSystem:ModifyAttribute(self, "Attack", 50) -- 增加50点攻击力
                --[[ output log disabled ]]
            else
                ugcprint("【UGCPlayerPawn+ModifyPlayerAttack】错误: 获取属性系统失败")
            end
        else
            --[[ output log disabled ]]
        end
        self.AttackModifyTimer = nil
        --[[ output log disabled ]]
    end)
    ugcprint("【UGCPlayerPawn+ModifyPlayerAttack】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        --[[ output log disabled ]]
    else
        ugcprint("【UGCPlayerPawn+ModifyPlayerAttack】错误: " .. tostring(ErrorMessage))
    end
    --[[ output log disabled ]]
end

function UGCPlayerPawn:ugcprint()
    --[[ output log disabled ]]
end

-- 称号 3DUI 蓝图目录（按称号名加载同名 Widget 蓝图）
local TITLE_WIDGET_DIR = 'Asset/Blueprint/Prefabs/UI/GeRenXingXi/ChenHao/'
-- 头顶留白（厘米）：取到头部骨骼时，称号锚点落在头部骨骼之上该高度
local TITLE_HEAD_MARGIN_Z = 40
-- 回退偏移高度（厘米）：取不到头部骨骼时，沿用相对 Actor 原点的固定高度
local TITLE_FALLBACK_OFFSET_Z = 120
-- 头部骨骼名，用于把称号锚点抬到角色头部高度
local TITLE_HEAD_SOCKET_NAME = "head"
-- 头部相对 Actor 原点的合理高度区间（厘米），超出视为取点异常并回退固定高度
local TITLE_HEAD_MIN_HEIGHT = 50
local TITLE_HEAD_MAX_HEIGHT = 350

--- 计算称号 3DUI 的头顶锚点偏移：优先用头部骨骼高度，失败或数值异常时回退固定高度
--- ObjectPositionWidget 的 Offset 相对 Actor 原点计算，因此这里换算为 Actor 原点到头顶的世界偏移
--- @param self UGCPlayerPawn_C 当前 Pawn
--- @return table 偏移表 { X = number, Y = number, Z = number }
function UGCPlayerPawn:ResolveTitleAnchorOffset()
    local offsetZ = TITLE_FALLBACK_OFFSET_Z -- 回退偏移高度
    local resolveOk, headDeltaZ = pcall(function()
        local mesh = self.Mesh or self.SkeletalMesh -- 角色骨骼网格组件
        if not mesh then
            return nil
        end
        local headLocation = mesh:GetSocketLocation(TITLE_HEAD_SOCKET_NAME) -- 头部骨骼世界坐标
        local actorLocation = self:K2_GetActorLocation() -- Pawn 根节点世界坐标
        if not headLocation or not actorLocation then
            return nil
        end
        local deltaZ = headLocation.Z - actorLocation.Z -- 头部相对 Actor 原点的高度差
        if deltaZ < TITLE_HEAD_MIN_HEIGHT or deltaZ > TITLE_HEAD_MAX_HEIGHT then
            return nil
        end
        return deltaZ
    end)
    if resolveOk and headDeltaZ then
        offsetZ = headDeltaZ + TITLE_HEAD_MARGIN_Z
        ugcprint("【UGCPlayerPawn+ResolveTitleAnchorOffset】分支: 使用头部骨骼锚点, HeadSocket=" .. TITLE_HEAD_SOCKET_NAME .. ", DeltaZ=" .. string.format("%.1f", headDeltaZ) .. ", OffsetZ=" .. string.format("%.1f", offsetZ))
    else
        ugcprint("【UGCPlayerPawn+ResolveTitleAnchorOffset】分支: 回退固定高度, OffsetZ=" .. tostring(offsetZ) .. ", ResolveOk=" .. tostring(resolveOk) .. ", HeadDeltaZ=" .. tostring(headDeltaZ))
    end
    return { X = 0, Y = 0, Z = offsetZ }
end

--- 挂载称号3DUI：清除旧Widget后，按TitleName加载同名Widget蓝图
--- 蓝图路径: Asset/Blueprint/Prefabs/UI/GeRenXingXi/ChenHao/{TitleName}.{TitleName}_C
--- @param TitleName string 称号名（如 "YueKa"、"PaiHangBan"），传空串则仅清除
function UGCPlayerPawn:SetActiveTitleWidget(TitleName)
    local hasAuthority = self:HasAuthority() -- 当前 Pawn 是否为服务端权威实例
    ugcprint("【UGCPlayerPawn+SetActiveTitleWidget】入口: self=" .. tostring(self) .. ", TitleName=" .. tostring(TitleName) .. ", HasAuthority=" .. tostring(hasAuthority))
    -- 先清除旧的称号Widget
    self:ClearActiveTitleWidget()
    if not TitleName or TitleName == "" then
        ugcprint("【UGCPlayerPawn+SetActiveTitleWidget】分支: 称号名为空，仅清除旧Widget")
        return
    end
    local WidgetPath = UGCGameSystem.GetUGCResourcesFullPath(
        TITLE_WIDGET_DIR .. TitleName .. '.' .. TitleName .. '_C'
    )
    local anchorOffset = self:ResolveTitleAnchorOffset() -- 本次挂载使用的头顶锚点偏移
    self.ActiveTitleWidgetIndex = UGCWidgetManagerSystem.AddObjectPositionUI(
        self, WidgetPath, anchorOffset, true, false, false, true
    )
    ugcprint("【UGCPlayerPawn+SetActiveTitleWidget】出口: TitleName=" .. tostring(TitleName) .. ", WidgetPath=" .. tostring(WidgetPath) .. ", InstanceIndex=" .. tostring(self.ActiveTitleWidgetIndex) .. ", OffsetZ=" .. string.format("%.1f", anchorOffset.Z))
end

--- 清除当前挂载的称号3DUI
function UGCPlayerPawn:ClearActiveTitleWidget()
    if self.ActiveTitleWidgetIndex then
        local removedIndex = self.ActiveTitleWidgetIndex -- 本次被卸载的实例索引
        UGCWidgetManagerSystem.RemoveObjectPositionUI(self, self.ActiveTitleWidgetIndex)
        self.ActiveTitleWidgetIndex = nil
        ugcprint("【UGCPlayerPawn+ClearActiveTitleWidget】出口: 已卸载称号Widget, InstanceIndex=" .. tostring(removedIndex))
    else
        ugcprint("【UGCPlayerPawn+ClearActiveTitleWidget】分支: 当前无已挂载称号Widget，跳过卸载")
    end
end

function UGCPlayerPawn:RefreshExclusiveTitleText()
    local ExclusiveTitleText = self.ExternalExclusiveTitleText
    if ExclusiveTitleText == nil then
        ExclusiveTitleText = RankExclusiveTitle.buildExclusiveTitleText(
            nil,
            self.RankDataDaily,
            self.RankDataWeekly,
            self.RankDataMonthly
        )
    end
    self:SetExclusiveTitleText(ExclusiveTitleText or "")
end

function UGCPlayerPawn:ApplyExternalExclusiveTitleText(TitleText)
    if TitleText == nil then
        self.ExternalExclusiveTitleText = nil
    else
        self.ExternalExclusiveTitleText = tostring(TitleText)
    end

    --[[ output log disabled ]]





    self:RefreshExclusiveTitleText()
end

function UGCPlayerPawn:OnRankDataChangedEvent(EventPlayerPawn, UID, RankID, RankingCycles, PlayerRankData)
    if RankingCycles and RankingCycles ~= 0 then
        return
    end

    local EventUID = tonumber(UID)
    local LocalUID = tonumber(self.PlayerUID)
    if not LocalUID or LocalUID <= 0 then
        LocalUID = tonumber(GetPlayerUIDByPawn(self))
    end

    --[[ output log disabled ]]










    if EventPlayerPawn and EventPlayerPawn ~= self then
        return
    elseif not EventPlayerPawn then
        if not LocalUID or LocalUID <= 0 then
            LocalUID = tonumber(GetPlayerUIDByPawn(self))
        end
        if not LocalUID or EventUID ~= LocalUID then
            return
        end
    end
    self.PlayerUID = LocalUID

    local RankIDs = RankExclusiveTitle.LeaderboardRankIDs
    if RankID == RankIDs.Daily then
        self.RankDataDaily = PlayerRankData or { Rank = -1 }
    elseif RankID == RankIDs.Weekly then
        self.RankDataWeekly = PlayerRankData or { Rank = -1 }
    elseif RankID == RankIDs.Monthly then
        self.RankDataMonthly = PlayerRankData or { Rank = -1 }
    else
        return
    end

    --[[ output log disabled ]]







    self:RefreshExclusiveTitleText()
end

function UGCPlayerPawn:OnExclusiveTitleConstructed(Widget)
    local TargetPawn = Widget:GetTargetActor()
    if not TargetPawn then return end
    local PawnPlayerState = UGCGameSystem.GetPlayerStateByPlayerPawn(TargetPawn)
    if not PawnPlayerState then return end

    -- ugcprint("OnExclusiveTitleConstructed")
    -- ugcprint(string.format(
    --     "[RankTitleDebug][TitleConstructed] self=%s targetPawn=%s localUID=%s widget=%s",
    --     tostring(self),
    --     tostring(TargetPawn),
    --     tostring(GetPlayerUIDByPawn(self)),
    --     tostring(Widget)
    -- ))

    self.ExclusiveTitleInstance = Widget
    self:RefreshExclusiveTitleText()
end

function UGCPlayerPawn:SetExclusiveTitleText(NewText)
    if not self.ExclusiveTitleInstance then return end
    local TitleWidget = UGCWidgetManagerSystem.GetSubWidget(self.ExclusiveTitleInstance, "title")
    -- ugcprint("SetExclusiveTitleText: " .. tostring(TitleWidget))
    if TitleWidget then
        local SafeText = tostring(NewText or "")
        TitleWidget:SetText(SafeText)
        if TitleWidget.SetVisibility then
            if SafeText == "" then
                TitleWidget:SetVisibility(ESlateVisibility.Collapsed)
            else
                TitleWidget:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
            end
        end
        --[[ output log disabled ]]





    end
end

--[[
    函数功能：注册玩家属性变化监听，将属性值实时缓存到 PlayerExitGame 模块级 PlayerAttributeCache
    参数：无
    返回值：无
    API 来源: UGCAttributeSystem.AddGameAttributeChangedDelegate
    生效范围：服务器&客户端（仅在服务端调用）
--]]
function UGCPlayerPawn:RegisterPlayerAttributeListeners()
    local funcName = "RegisterPlayerAttributeListeners"
    --[[ output log disabled ]]

    -- 服务端才需要监听属性变化（属性修改仅在服务端发生，自动同步到客户端）
    if not self:HasAuthority() then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return
    end
    --[[ output log disabled ]]

    -- 初始化委托句柄表（实例级别，避免不同玩家共享）
    self.AttributeDelegateHandles = self.AttributeDelegateHandles or {}

    -- 提前解析当前所有者控制器与 session token；回调时重新校验，旧 Pawn 不能用同 UID 污染新缓存。
    local PawnRef = self -- 捕获 Pawn 引用供回调内解析所有者
    local ownerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(PawnRef) -- 注册时绑定的控制器
    local ownerSessionToken = ownerController and ExpLevelUp.GetSessionToken(ownerController) or nil -- 注册时绑定的会话 token
    local function ResolveCurrentOwnerController()
        local currentController = UGCGameSystem.GetPlayerControllerByPlayerPawn(PawnRef)
        if not currentController or not UGCObjectUtility.IsObjectValid(currentController) then
            return nil
        end
        if ownerController ~= nil and currentController ~= ownerController then
            return nil
        end
        local currentPawn = UGCGameSystem.GetPlayerPawnByPlayerController(currentController)
        if currentPawn ~= PawnRef then
            return nil
        end
        if ownerSessionToken ~= nil and ExpLevelUp.GetSessionToken(currentController) ~= ownerSessionToken then
            return nil
        end
        if currentController._ArchiveExitStarted == true then
            return nil
        end
        return currentController
    end
    local playerUID = ownerController and UGCGameSystem.GetUIDByPlayerController(ownerController) or nil -- 当前所有者 UID
    --[[ output log disabled ]]

    -- 遍历需要监听的属性列表
    -- 写入目标：PlayerExitGame.SetCachedPlayerAttribute(playerUID, attrName, value)
    -- 模块级缓存不依赖 Pawn 引用/蓝图变量，Pawn 销毁后仍可读取
    for _, attrName in ipairs(PlayerAttrNameList) do
        --[[ output log disabled ]]

        -- 先尝试读取当前值写入模块级缓存；读失败或所有者已变化绝不写，避免污染后续存档合并
        if playerUID and ResolveCurrentOwnerController() ~= nil then
            local attributeValue, readError = PlayerExitGame.TryGetAttr(self, attrName) -- 仅接受真实读数
            if attributeValue ~= nil then
                PlayerExitGame.SetCachedPlayerAttribute(playerUID, attrName, attributeValue)
                --[[ output log disabled ]]

            else
                ugcprint(string.format("【UGCPlayerPawn+%s】警告: 属性 %s 初始值读取失败，跳过写缓存, reason=%s",
                    funcName, attrName, tostring(readError)))
            end
        else
            --[[ output log disabled ]]

        end

        -- 注册属性变化回调，每次属性变化时自动更新模块级缓存
        -- 回调内重新解析当前所有者控制器/UID/session；旧 Pawn 或旧会话一律跳过缓存写入。
        -- API: UGCAttributeSystem.AddGameAttributeChangedDelegate
        -- 生效范围：服务器&客户端
        -- 来源: docs/api/class/和平全局接口/角色系统/UGCAttributeSystem.md
        -- 回调签名: function(AttributeOwner, AttrName, CurValue) end
        local registerOk, delegate = pcall(function()
            return UGCAttributeSystem.AddGameAttributeChangedDelegate(self, attrName,
                function(_, CallbackAttrName, CurValue)
                    local currentController = ResolveCurrentOwnerController()
                    if not currentController then
                        ugcprint(string.format("【UGCPlayerPawn+OnAttributeChanged】警告: 当前所有者/会话已变化，跳过缓存写入, attr=%s, val=%s",
                            CallbackAttrName, tostring(CurValue)))
                        return
                    end
                    local uid = UGCGameSystem.GetUIDByPlayerController(currentController)
                    if not uid then
                        ugcprint(string.format("【UGCPlayerPawn+OnAttributeChanged】警告: 无法获取playerUID, 跳过缓存写入, attr=%s, val=%s",
                            CallbackAttrName, tostring(CurValue)))
                        return
                    end
                    --[[ output log disabled ]]

                    PlayerExitGame.SetCachedPlayerAttribute(uid, CallbackAttrName, CurValue)
                end
            )
        end)
        if registerOk and delegate then
            -- 存储委托句柄，用于后续注销
            self.AttributeDelegateHandles[attrName] = delegate
            --[[ output log disabled ]]
        else
            ugcprint(string.format("【UGCPlayerPawn+%s】错误: 属性 %s 监听注册失败 - %s",
                funcName, attrName, tostring(delegate)))
        end
    end

    --[[ output log disabled ]]

end

--[[
    函数功能：注销所有玩家属性变化监听，释放委托资源
    参数：无
    返回值：无
    API 来源: UGCAttributeSystem.RemoveGameAttributeChangedDelegate
    生效范围：服务器&客户端
--]]
function UGCPlayerPawn:RemovePlayerAttributeListeners()
    local funcName = "RemovePlayerAttributeListeners"
    --[[ output log disabled ]]

    if not self.AttributeDelegateHandles then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return
    end

    -- 遍历所有已注册的属性委托句柄，逐一注销
    -- API: UGCAttributeSystem.RemoveGameAttributeChangedDelegate
    -- 生效范围：服务器&客户端
    -- 来源: docs/api/class/和平全局接口/角色系统/UGCAttributeSystem.md
    for attrName, delegate in pairs(self.AttributeDelegateHandles) do
        local removeOk, removeErr = pcall(function()
            UGCAttributeSystem.RemoveGameAttributeChangedDelegate(self, attrName, delegate)
        end)
        if removeOk then
            --[[ output log disabled ]]
        else
            ugcprint(string.format("【UGCPlayerPawn+%s】错误: 属性 %s 监听注销失败 - %s",
                funcName, attrName, tostring(removeErr)))
        end
    end

    -- 清空句柄表
    self.AttributeDelegateHandles = {}
    --[[ output log disabled ]]
end

--[[
    函数功能：Pawn 销毁时触发，保存玩家数据并清理资源
    参数：无
    返回值：无
--]]
function UGCPlayerPawn:ReceiveEndPlay()
    local funcName = "ReceiveEndPlay" -- 当前生命周期函数名，用于资源清理日志上下文
    local hasAuthority = self and self:HasAuthority() or false -- 当前 Pawn 是否为服务端权威实例
    local Controller = UGCGameSystem.GetPlayerControllerByPlayerPawn(self) -- Pawn 销毁前仍可关联到的玩家控制器
    ugcprint("【UGCPlayerPawn+ReceiveEndPlay】入口: self=" .. tostring(self) .. ", Controller=" .. tostring(Controller) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", PlayerUID=" .. tostring(self and self.PlayerUID))

    -- 必须在清空 UID 和注销属性监听前抓取退出快照，供 Controller 最终存档合并。
    if hasAuthority then
        local eventOk, eventError = pcall(function() -- 退出快照模式事件的保护执行结果
            UGCGameSystem.SendModeCustomEvent("PlayerExitGame", self)
        end)
        if eventOk then
            ugcprint("【UGCPlayerPawn+ReceiveEndPlay】关键数据: PlayerExitGame退出快照事件发送完成, Controller=" .. tostring(Controller) .. ", PlayerUID=" .. tostring(self.PlayerUID))
        else
            ugcprint("【UGCPlayerPawn+ReceiveEndPlay】错误: 发送PlayerExitGame退出快照事件失败, Error=" .. tostring(eventError) .. ", Controller=" .. tostring(Controller) .. ", PlayerUID=" .. tostring(self.PlayerUID))
        end
    else
        ugcprint("【UGCPlayerPawn+ReceiveEndPlay】分支: 客户端不执行退出存档快照")
    end

    -- 注销排行榜事件监听
    UGCEventSystem:RemoveListener(RankExclusiveTitle.Events.RankDataChanged, self.OnRankDataChangedEvent, self)
    self.PlayerUID = nil

    --[[ output log disabled ]]
    -- 注销属性变化监听，释放委托资源，防止悬空回调
    self:RemovePlayerAttributeListeners()

    ugcprint("【UGCPlayerPawn+ReceiveEndPlay】=== [处理Pawn退出快照与资源清理]完毕 ===")
end

--- 显示并更新宠物离线收益 UI。
---@param totalGold number 离线结算金币
---@param totalExp number 离线结算经验
---@param settledCount number 离线结算次数
---@param remainingHours number 结算后剩余离线时长
---@param petCount number 本次处理的宠物数量
---@return nil 无返回值
function UGCPlayerPawn:RevueUIShow(totalGold, totalExp, settledCount, remainingHours, petCount)
    local funcName = "RevueUIShow" -- 当前函数名
    local hasAuthority = self and self:HasAuthority() or false -- 当前 Pawn 是否为服务端权威实例
    local goldValue = math.floor(tonumber(totalGold) or 0) -- 归一化后的金币收益
    local expValue = math.floor(tonumber(totalExp) or 0) -- 归一化后的经验收益
    local settledValue = math.floor(tonumber(settledCount) or 0) -- 归一化后的结算次数
    local remainingValue = math.max(tonumber(remainingHours) or 0, 0) -- 归一化后的剩余离线时长
    local petValue = math.max(math.floor(tonumber(petCount) or 0), 0) -- 归一化后的宠物数量
    --[[ output log disabled ]]
    --[[ output log disabled ]]






    if hasAuthority then
        --[[ output log disabled ]]
    else
        local showOk, showError = pcall(function() -- 客户端 UI 创建和刷新保护结果及错误信息
            local widget = self.RevueUI -- 当前 Pawn 缓存的离线收益 Widget
            local createdNow = false -- 本次调用是否新创建 Widget
            if not widget then
                --[[ output log disabled ]]
                local uiPath = "Asset/UI/WorkingUI/RevenueUI.RevenueUI_C" -- 离线收益 UI 蓝图路径
                local fullPath = UGCGameSystem.GetUGCResourcesFullPath(uiPath) -- UI 蓝图完整加载路径
                local uiClass = UE.LoadClass(fullPath) -- 离线收益 UI 蓝图类
                --[[ output log disabled ]]
                if uiClass then
                    widget = UserWidget.NewWidgetObjectBP(self, uiClass)
                    self.RevueUI = widget
                    self.RevueUICreate = false
                    createdNow = widget ~= nil
                    --[[ output log disabled ]]
                else
                    ugcprint("【UGCPlayerPawn+" .. funcName .. "】错误: 离线收益 UI 类加载失败")
                end
            else
                UGCWidgetManagerSystem.ShowWidget(widget)
                --[[ output log disabled ]]
            end
            if widget then
                if createdNow and widget.AddToViewport then
                    widget:AddToViewport(1000)
                    --[[ output log disabled ]]
                end
                if widget.UpdateOfflineIncome then
                    widget:UpdateOfflineIncome(goldValue, expValue, settledValue, remainingValue, petValue)
                    --[[ output log disabled ]]
                else
                    ugcprint("【UGCPlayerPawn+" .. funcName .. "】错误: Widget 缺少 UpdateOfflineIncome 函数")
                end
                self.RevueTimer = UGCGameSystem.SetTimer(self, self.RevueUIHide, 3, false)
                --[[ output log disabled ]]
            else
                ugcprint("【UGCPlayerPawn+" .. funcName .. "】错误: 离线收益 Widget 创建或获取失败")
            end
        end)
        ugcprint("【UGCPlayerPawn+" .. funcName .. "】数据: showOk=" .. tostring(showOk) .. ", error=" .. tostring(showError))
        if showOk then
            --[[ output log disabled ]]
        else
            ugcprint("【UGCPlayerPawn+" .. funcName .. "】错误: 客户端离线收益 UI 流程异常, error=" .. tostring(showError))
        end
    end
    --[[ output log disabled ]]
end

--- 隐藏宠物离线收益 UI。
---@return nil 无返回值
function UGCPlayerPawn:RevueUIHide()
    local funcName = "RevueUIHide" -- 当前函数名
    local hasAuthority = self and self:HasAuthority() or false -- 当前 Pawn 是否为服务端权威实例
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if hasAuthority then
        --[[ output log disabled ]]
    elseif self and self.RevueUI then
        local hideOk, hideError = pcall(function() -- 客户端 UI 隐藏保护结果及错误信息
            UGCWidgetManagerSystem.HideWidget(self.RevueUI)
        end)
        ugcprint("【UGCPlayerPawn+" .. funcName .. "】数据: hideOk=" .. tostring(hideOk) .. ", error=" .. tostring(hideError))
        if hideOk then
            --[[ output log disabled ]]
        else
            ugcprint("【UGCPlayerPawn+" .. funcName .. "】错误: 离线收益 UI 隐藏失败, error=" .. tostring(hideError))
        end
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
end

-- [Editor Generated Lua] function define Begin:
function UGCPlayerPawn:LuaInit()
    if self.bInitDoOnce then
        return;
    end
    self.bInitDoOnce = true;
    -- [Editor Generated Lua] BindingProperty Begin:
    -- [Editor Generated Lua] BindingProperty End;

    -- [Editor Generated Lua] BindingEvent Begin:
    self.AELobbyCharAnimListComp.OnComponentActivated:Add(self.AELobbyCharAnimListComp_OnComponentActivated, self);
    self.Box.OnComponentBeginOverlap:Add(self.Box_OnComponentBeginOverlap, self);
	-- [Editor Generated Lua] BindingEvent End;
end


-- [Editor Generated Lua] function define End;

return UGCPlayerPawn
