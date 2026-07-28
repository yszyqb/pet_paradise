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
            ugcprint("生成宠物中")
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
        ugcprint("【UGCPlayerPawn+ReceiveBeginPlay】分支: 服务端不初始化离线收益UI创建标记")
    else
        self.RevueUICreate = true
        ugcprint("【UGCPlayerPawn+ReceiveBeginPlay】分支: 客户端初始化离线收益UI创建标记")
    end

    -- 注册玩家属性变化监听（服务端），将属性值缓存到 Pawn 本地变量
    -- 确保玩家退出时属性组件清理后，仍能从缓存中读取正确的属性值进行存档
    self:RegisterPlayerAttributeListeners()


    local AttackModifyDelegate = ObjectExtend.CreateDelegate(self,
        function()
            ugcprint("【UGCPlayerPawn+ReceiveBeginPlay】分支: 攻击力修改委托触发, self=" .. tostring(self))
            self:ModifyPlayerAttack()
        end
    )
    KismetSystemLibrary.K2_SetTimerDelegateForLua(AttackModifyDelegate, self, 3, false)
    ugcprint("【UGCPlayerPawn+ReceiveBeginPlay】攻击力修改定时器已设置（3秒后触发）")
end

-- 延迟回调：增加玩家攻击力
function UGCPlayerPawn:ModifyPlayerAttack()
    ugcprint("【UGCPlayerPawn+ModifyPlayerAttack】=== 开始[修改玩家攻击力] ===")
    ugcprint("【UGCPlayerPawn+ModifyPlayerAttack】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()))
    local bOk, ErrorMessage = pcall(function()
        if self:HasAuthority() then
            ugcprint("【UGCPlayerPawn+ModifyPlayerAttack】分支: 服务端执行攻击力修改")
            local AttrSystem = self:GetUGCAttributeSystem()
            ugcprint("【UGCPlayerPawn+ModifyPlayerAttack】数据: AttrSystem=" .. tostring(AttrSystem) .. ", AttributeName=Attack, ModifyValue=50")
            if AttrSystem then
                AttrSystem:ModifyAttribute(self, "Attack", 50) -- 增加50点攻击力
                ugcprint("【UGCPlayerPawn+ModifyPlayerAttack】分支: 攻击力增加50点成功")
            else
                ugcprint("【UGCPlayerPawn+ModifyPlayerAttack】错误: 获取属性系统失败")
            end
        else
            ugcprint("【UGCPlayerPawn+ModifyPlayerAttack】分支: 客户端不执行攻击力修改")
        end
        self.AttackModifyTimer = nil
        ugcprint("【UGCPlayerPawn+ModifyPlayerAttack】数据: AttackModifyTimer=" .. tostring(self.AttackModifyTimer))
    end)
    ugcprint("【UGCPlayerPawn+ModifyPlayerAttack】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        ugcprint("【UGCPlayerPawn+ModifyPlayerAttack】分支: 修改玩家攻击力流程执行成功")
    else
        ugcprint("【UGCPlayerPawn+ModifyPlayerAttack】错误: " .. tostring(ErrorMessage))
    end
    ugcprint("【UGCPlayerPawn+ModifyPlayerAttack】=== [修改玩家攻击力]完毕 ===")
end

function UGCPlayerPawn:ugcprint()
    ugcprint("print")
end

--- 挂载称号3DUI：清除旧Widget后，按TitleName加载同名Widget蓝图
--- 蓝图路径: Asset/Blueprint/Prefabs/UI/GeRenXingXi/ChenHao/{TitleName}.{TitleName}_C
--- @param TitleName string 称号名（如 "YueKa"、"PaiHangBan"），传空串则仅清除
function UGCPlayerPawn:SetActiveTitleWidget(TitleName)
    -- 先清除旧的称号Widget
    self:ClearActiveTitleWidget()
    if not TitleName or TitleName == "" then
        return
    end
    local WidgetPath = UGCGameSystem.GetUGCResourcesFullPath(
        'Asset/Blueprint/Prefabs/UI/GeRenXingXi/ChenHao/' .. TitleName .. '.' .. TitleName .. '_C'
    )
    self.ActiveTitleWidgetIndex = UGCWidgetManagerSystem.AddObjectPositionUI(
        self, WidgetPath, { X = 0, Y = 0, Z = 120 }, true, false, false, true
    )
    -- ugcprint("【UGCPlayerPawn+SetActiveTitleWidget】挂载称号Widget: TitleName=" .. TitleName .. ", InstanceIndex=" .. tostring(self.ActiveTitleWidgetIndex))
end

--- 清除当前挂载的称号3DUI
function UGCPlayerPawn:ClearActiveTitleWidget()
    if self.ActiveTitleWidgetIndex then
        UGCWidgetManagerSystem.RemoveObjectPositionUI(self, self.ActiveTitleWidgetIndex)
        -- ugcprint("【UGCPlayerPawn+ClearActiveTitleWidget】清除称号Widget: InstanceIndex=" .. tostring(self.ActiveTitleWidgetIndex))
        self.ActiveTitleWidgetIndex = nil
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

    ugcprint(string.format(
        "[RankTitleDebug][ApplyExternalTitle] self=%s localUID=%s text=%s",
        tostring(self),
        tostring(GetPlayerUIDByPawn(self)),
        tostring(self.ExternalExclusiveTitleText)
    ))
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

    ugcprint(string.format(
        "[RankTitleDebug][PawnRankEvent] self=%s eventPawn=%s localUID=%s eventUID=%s rankID=%s rank=%s score=%s",
        tostring(self),
        tostring(EventPlayerPawn),
        tostring(LocalUID),
        tostring(EventUID),
        tostring(RankID),
        tostring(PlayerRankData and PlayerRankData.Rank or nil),
        tostring(PlayerRankData and PlayerRankData.Score or nil)
    ))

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

    ugcprint(string.format(
        "[RankTitleDebug][PawnRankEventApply] self=%s localUID=%s daily=%s weekly=%s monthly=%s",
        tostring(self),
        tostring(self.PlayerUID),
        tostring(self.RankDataDaily and self.RankDataDaily.Rank or nil),
        tostring(self.RankDataWeekly and self.RankDataWeekly.Rank or nil),
        tostring(self.RankDataMonthly and self.RankDataMonthly.Rank or nil)
    ))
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
        ugcprint(string.format(
            "[RankTitleDebug][SetTitleText] self=%s titleWidget=%s text=%s",
            tostring(self),
            tostring(TitleWidget),
            SafeText
        ))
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
    ugcprint(string.format("【UGCPlayerPawn+%s】=== 开始[注册属性变化监听] ===", funcName))

    -- 服务端才需要监听属性变化（属性修改仅在服务端发生，自动同步到客户端）
    if not self:HasAuthority() then
        ugcprint(string.format("【UGCPlayerPawn+%s】客户端，跳过注册属性监听", funcName))
        ugcprint(string.format("【UGCPlayerPawn+%s】=== [注册属性变化监听]完毕(客户端跳过) ===", funcName))
        return
    end
    ugcprint(string.format("【UGCPlayerPawn+%s】服务端，开始注册 %d 个属性监听", funcName, #PlayerAttrNameList))

    -- 初始化委托句柄表（实例级别，避免不同玩家共享）
    self.AttributeDelegateHandles = self.AttributeDelegateHandles or {}

    -- 提前获取 playerUID，供初始值写入使用（回调内延迟解析，不依赖此值）
    local playerUID = GetPlayerUIDByPawn(self)
    ugcprint(string.format("【UGCPlayerPawn+%s】playerUID=%s（注册阶段）", funcName, tostring(playerUID)))

    -- 遍历需要监听的属性列表
    -- 写入目标：PlayerExitGame.SetCachedPlayerAttribute(playerUID, attrName, value)
    -- 模块级缓存不依赖 Pawn 引用/蓝图变量，Pawn 销毁后仍可读取
    for _, attrName in ipairs(PlayerAttrNameList) do
        ugcprint(string.format("【UGCPlayerPawn+%s】正在注册属性监听: %s", funcName, attrName))

        -- 先尝试读取当前值写入模块级缓存；读失败绝不写 0，避免污染后续存档合并
        if playerUID then
            local attributeValue, readError = PlayerExitGame.TryGetAttr(self, attrName) -- 仅接受真实读数
            if attributeValue ~= nil then
                PlayerExitGame.SetCachedPlayerAttribute(playerUID, attrName, attributeValue)
                ugcprint(string.format("【UGCPlayerPawn+%s】属性 %s 初始值=%s",
                    funcName, attrName, tostring(attributeValue)))
            else
                ugcprint(string.format("【UGCPlayerPawn+%s】警告: 属性 %s 初始值读取失败，跳过写缓存, reason=%s",
                    funcName, attrName, tostring(readError)))
            end
        else
            ugcprint(string.format("【UGCPlayerPawn+%s】playerUID=nil，跳过属性 %s 初始值写入，由回调延迟处理",
                funcName, attrName))
        end

        -- 注册属性变化回调，每次属性变化时自动更新模块级缓存
        -- 【关键修复】回调内延迟解析 playerUID，而非注册阶段闭包捕获
        -- 原因：ReceiveBeginPlay 阶段 GetPlayerUIDByPawn 可能返回 nil（Controller 尚未就绪）
        -- API: UGCAttributeSystem.AddGameAttributeChangedDelegate
        -- 生效范围：服务器&客户端
        -- 来源: docs/api/class/和平全局接口/角色系统/UGCAttributeSystem.md
        -- 回调签名: function(AttributeOwner, AttrName, CurValue) end
        local PawnRef = self  -- 捕获 Pawn 引用供回调内解析 UID
        local registerOk, delegate = pcall(function()
            return UGCAttributeSystem.AddGameAttributeChangedDelegate(self, attrName,
                function(_, CallbackAttrName, CurValue)
                    -- 延迟解析：属性变化时 Controller 已就绪，GetPlayerUIDByPawn 必定成功
                    local uid = GetPlayerUIDByPawn(PawnRef)
                    if not uid then
                        ugcprint(string.format("【UGCPlayerPawn+OnAttributeChanged】警告: 无法获取playerUID, 跳过缓存写入, attr=%s, val=%s",
                            CallbackAttrName, tostring(CurValue)))
                        return
                    end
                    ugcprint(string.format("【UGCPlayerPawn+OnAttributeChanged】属性变化: %s=%s, playerUID=%s",
                        CallbackAttrName, tostring(CurValue), tostring(uid)))
                    PlayerExitGame.SetCachedPlayerAttribute(uid, CallbackAttrName, CurValue)
                end
            )
        end)
        if registerOk and delegate then
            -- 存储委托句柄，用于后续注销
            self.AttributeDelegateHandles[attrName] = delegate
            ugcprint(string.format("【UGCPlayerPawn+%s】属性 %s 监听注册成功", funcName, attrName))
        else
            ugcprint(string.format("【UGCPlayerPawn+%s】错误: 属性 %s 监听注册失败 - %s",
                funcName, attrName, tostring(delegate)))
        end
    end

    ugcprint(string.format("【UGCPlayerPawn+%s】=== [注册属性变化监听]完毕, 共注册 %d 个监听 ===",
        funcName, #PlayerAttrNameList))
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
    ugcprint(string.format("【UGCPlayerPawn+%s】=== 开始[注销属性变化监听] ===", funcName))

    if not self.AttributeDelegateHandles then
        ugcprint(string.format("【UGCPlayerPawn+%s】无注册的委托句柄，跳过注销", funcName))
        ugcprint(string.format("【UGCPlayerPawn+%s】=== [注销属性变化监听]完毕(无句柄) ===", funcName))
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
            ugcprint(string.format("【UGCPlayerPawn+%s】属性 %s 监听已注销", funcName, attrName))
        else
            ugcprint(string.format("【UGCPlayerPawn+%s】错误: 属性 %s 监听注销失败 - %s",
                funcName, attrName, tostring(removeErr)))
        end
    end

    -- 清空句柄表
    self.AttributeDelegateHandles = {}
    ugcprint(string.format("【UGCPlayerPawn+%s】=== [注销属性变化监听]完毕 ===", funcName))
end

--[[
    函数功能：Pawn 销毁时触发，保存玩家数据并清理资源
    参数：无
    返回值：无
--]]
function UGCPlayerPawn:ReceiveEndPlay()
    local funcName = "ReceiveEndPlay"
    ugcprint(string.format("【UGCPlayerPawn+%s】=== 开始[Pawn销毁处理] ===", funcName))

    -- 注销排行榜事件监听
    UGCEventSystem:RemoveListener(RankExclusiveTitle.Events.RankDataChanged, self.OnRankDataChangedEvent, self)
    self.PlayerUID = nil

    ugcprint("【UGCPlayerPawn+%s】RevueUIHide")
    -- 注销属性变化监听，释放委托资源，防止悬空回调
    self:RemovePlayerAttributeListeners()

    -- 获取 Controller 引用，用于发送模式编辑器事件
    local Controller = UGCGameSystem.GetPlayerControllerByPlayerPawn(self)
    ugcprint(string.format("【UGCPlayerPawn+%s】Controller=%s, HasAuthority=%s",
        funcName, tostring(Controller), tostring(self:HasAuthority())))

    -- Pawn销毁时通过SendModeCustomEvent通知模式编辑器触发 PlayerExitGame（属性存档）
    -- PlayerExitGame.SavePlayerArchive 负责保存玩家属性，不禁用 Controller 的 PetData/Warehouse
    -- 宠物数据存档由 ControllerExitGame（Controller 销毁时触发）负责
    if self:HasAuthority() then
        UGCGameSystem.SendModeCustomEvent("PlayerExitGame", self)
        ugcprint(string.format("【UGCPlayerPawn+%s】SendModeCustomEvent(PlayerExitGame)已发送, Pawn=%s",
            funcName, tostring(self)))
    else
        ugcprint(string.format("【UGCPlayerPawn+%s】客户端，跳过存档操作", funcName))
    end

    ugcprint(string.format("【UGCPlayerPawn+%s】=== [Pawn销毁处理]完毕 ===", funcName))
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
    ugcprint("【UGCPlayerPawn+" .. funcName .. "】=== 开始[显示离线收益UI] ===")
    ugcprint("【UGCPlayerPawn+" .. funcName .. "】数据: self=" .. tostring(self)
        .. ", HasAuthority=" .. tostring(hasAuthority)
        .. ", totalGold=" .. tostring(goldValue)
        .. ", totalExp=" .. tostring(expValue)
        .. ", settledCount=" .. tostring(settledValue)
        .. ", remainingHours=" .. tostring(remainingValue)
        .. ", petCount=" .. tostring(petValue))
    if hasAuthority then
        ugcprint("【UGCPlayerPawn+" .. funcName .. "】分支: 服务端不访问客户端 UI API")
    else
        local showOk, showError = pcall(function() -- 客户端 UI 创建和刷新保护结果及错误信息
            local widget = self.RevueUI -- 当前 Pawn 缓存的离线收益 Widget
            local createdNow = false -- 本次调用是否新创建 Widget
            if not widget then
                ugcprint("【UGCPlayerPawn+" .. funcName .. "】分支: Widget 缓存为空，开始加载离线收益 UI")
                local uiPath = "Asset/UI/WorkingUI/RevenueUI.RevenueUI_C" -- 离线收益 UI 蓝图路径
                local fullPath = UGCGameSystem.GetUGCResourcesFullPath(uiPath) -- UI 蓝图完整加载路径
                local uiClass = UE.LoadClass(fullPath) -- 离线收益 UI 蓝图类
                ugcprint("【UGCPlayerPawn+" .. funcName .. "】数据: uiPath=" .. tostring(uiPath) .. ", fullPath=" .. tostring(fullPath) .. ", uiClass=" .. tostring(uiClass))
                if uiClass then
                    widget = UserWidget.NewWidgetObjectBP(self, uiClass)
                    self.RevueUI = widget
                    self.RevueUICreate = false
                    createdNow = widget ~= nil
                    ugcprint("【UGCPlayerPawn+" .. funcName .. "】分支: 离线收益 Widget 创建完成, widget=" .. tostring(widget))
                else
                    ugcprint("【UGCPlayerPawn+" .. funcName .. "】错误: 离线收益 UI 类加载失败")
                end
            else
                UGCWidgetManagerSystem.ShowWidget(widget)
                ugcprint("【UGCPlayerPawn+" .. funcName .. "】分支: 复用并显示已创建的离线收益 Widget")
            end
            if widget then
                if createdNow and widget.AddToViewport then
                    widget:AddToViewport(1000)
                    ugcprint("【UGCPlayerPawn+" .. funcName .. "】分支: 离线收益 Widget 已添加到视口")
                end
                if widget.UpdateOfflineIncome then
                    widget:UpdateOfflineIncome(goldValue, expValue, settledValue, remainingValue, petValue)
                    ugcprint("【UGCPlayerPawn+" .. funcName .. "】分支: 离线收益数据已传入 Widget")
                else
                    ugcprint("【UGCPlayerPawn+" .. funcName .. "】错误: Widget 缺少 UpdateOfflineIncome 函数")
                end
                self.RevueTimer = UGCGameSystem.SetTimer(self, self.RevueUIHide, 3, false)
                ugcprint("【UGCPlayerPawn+" .. funcName .. "】分支: 离线收益 UI 自动隐藏定时器已设置")
            else
                ugcprint("【UGCPlayerPawn+" .. funcName .. "】错误: 离线收益 Widget 创建或获取失败")
            end
        end)
        ugcprint("【UGCPlayerPawn+" .. funcName .. "】数据: showOk=" .. tostring(showOk) .. ", error=" .. tostring(showError))
        if showOk then
            ugcprint("【UGCPlayerPawn+" .. funcName .. "】分支: 客户端离线收益 UI 流程成功")
        else
            ugcprint("【UGCPlayerPawn+" .. funcName .. "】错误: 客户端离线收益 UI 流程异常, error=" .. tostring(showError))
        end
    end
    ugcprint("【UGCPlayerPawn+" .. funcName .. "】=== [显示离线收益UI]完毕 ===")
end

--- 隐藏宠物离线收益 UI。
---@return nil 无返回值
function UGCPlayerPawn:RevueUIHide()
    local funcName = "RevueUIHide" -- 当前函数名
    local hasAuthority = self and self:HasAuthority() or false -- 当前 Pawn 是否为服务端权威实例
    ugcprint("【UGCPlayerPawn+" .. funcName .. "】=== 开始[隐藏离线收益UI] ===")
    ugcprint("【UGCPlayerPawn+" .. funcName .. "】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", widget=" .. tostring(self and self.RevueUI))
    if hasAuthority then
        ugcprint("【UGCPlayerPawn+" .. funcName .. "】分支: 服务端不访问客户端 UI API")
    elseif self and self.RevueUI then
        local hideOk, hideError = pcall(function() -- 客户端 UI 隐藏保护结果及错误信息
            UGCWidgetManagerSystem.HideWidget(self.RevueUI)
        end)
        ugcprint("【UGCPlayerPawn+" .. funcName .. "】数据: hideOk=" .. tostring(hideOk) .. ", error=" .. tostring(hideError))
        if hideOk then
            ugcprint("【UGCPlayerPawn+" .. funcName .. "】分支: 离线收益 UI 已隐藏")
        else
            ugcprint("【UGCPlayerPawn+" .. funcName .. "】错误: 离线收益 UI 隐藏失败, error=" .. tostring(hideError))
        end
    else
        ugcprint("【UGCPlayerPawn+" .. funcName .. "】分支: 客户端 Widget 为空，无需隐藏")
    end
    ugcprint("【UGCPlayerPawn+" .. funcName .. "】=== [隐藏离线收益UI]完毕 ===")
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
