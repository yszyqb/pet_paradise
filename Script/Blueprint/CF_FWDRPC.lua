-- CF_FWDRPC.lua - 服务端→客户端 RPC 分发脚本
-- 所有客户端执行的 RPC 函数实现集中于此
-- 外部调用方式: CF_FWDRPC("函数名", self, ...)

local UIUtils = require("Script.Common.UI.UIUtils")
local UGCEventSystem = require("Script.Common.Utils.UGCEventSystem")
local TipsPopupHelper = require("Script.Common.UI.TipsPopupHelper")
local WorkDistrictDisplayRegistry = require("Script.Common.Utils.WorkDistrictDisplayRegistry")
local PowerCharmManager = require("Script.Common.Utils.PowerCharmManager")
local NewPlayerTutorial = require("Script.Common.Utils.NewPlayerTutorial") -- 新手引导状态机
local RidePetSelector = require("Script.Common.Ride.RidePetSelector") -- 游乐设施体型还原
local BatchUseItemConfig = require("Script.Common.BatchUseItemConfig") -- 背包批量使用道具共享配置

local CF_FWDRPC = {}

local TUTORIAL_HATCH_UI_ZORDER = 1200 -- 新手教程宠物孵化UI层级，覆盖百科说明UI
local WORK_REWARD_TIP_DURATION = 2.0 -- 单条打工收益提示的可见时长。
local WORK_REWARD_TIP_QUEUE_GAP = 0.3 -- 单条提示结束后等待动画清理的间隔。
local workRewardTipQueues = {} -- 按客户端控制器保存打工收益提示队列。

--- 获取指定客户端控制器的打工收益提示队列。
---@param playerController UGCPlayerController_C 客户端控制器实例。
---@return table queue 打工收益提示队列状态。
local function GetWorkRewardTipQueue(playerController)
    local queue = workRewardTipQueues[playerController] -- 当前控制器对应的提示队列。
    if not queue then
        queue = {
            Messages = {}, -- 等待展示的提示文本列表。
            IsShowing = false, -- 当前是否已有提示正在展示。
            CurrentUI = nil, -- 当前正在展示的收益提示控件。
            Timer = nil, -- 当前队列推进定时器。
        }
        workRewardTipQueues[playerController] = queue
    end
    return queue
end

--- 延迟推进打工收益提示队列，确保前一条提示已完成退出动画。
---@param playerController UGCPlayerController_C 客户端控制器实例。
---@param queue table 打工收益提示队列状态。
---@param delay number 延迟秒数。
---@param advanceFunction function 队列推进函数。
---@return boolean success 是否成功创建推进定时器。
local function ScheduleWorkRewardTipAdvance(playerController, queue, delay, advanceFunction)
    local timerOk, timerHandle = pcall(function() -- 队列推进定时器的调用结果与句柄。
        return UGCGameSystem.SetTimer(playerController, function()
            queue.Timer = nil
            queue.IsShowing = false
            queue.CurrentUI = nil
            ugcprint("【CF_FWDRPC+ScheduleWorkRewardTipAdvance】分支: 当前提示周期结束，已释放展示状态并推进队列, playerController=" .. tostring(playerController) .. ", pendingCount=" .. tostring(#queue.Messages))
            advanceFunction(playerController, queue)
        end, delay, false)
    end) -- 队列推进定时器创建保护。
    if timerOk and timerHandle then
        queue.Timer = timerHandle
        ugcprint("【CF_FWDRPC+ScheduleWorkRewardTipAdvance】数据: playerController=" .. tostring(playerController) .. ", delay=" .. tostring(delay) .. ", timerHandle=" .. tostring(timerHandle))
        return true
    end
    ugcprint("【CF_FWDRPC+ScheduleWorkRewardTipAdvance】错误: 收益提示队列定时器创建失败, playerController=" .. tostring(playerController) .. ", delay=" .. tostring(delay) .. ", timerOk=" .. tostring(timerOk) .. ", timerError=" .. tostring(timerHandle))
    return false
end

--- 串行展示一条打工收益提示，并在退出后继续展示下一条。
---@param playerController UGCPlayerController_C 客户端控制器实例。
---@param queue table 打工收益提示队列状态。
---@return nil 无返回值。
local function AdvanceWorkRewardTipQueue(playerController, queue)
    if queue.IsShowing then
        ugcprint("【CF_FWDRPC+AdvanceWorkRewardTipQueue】分支: 当前已有收益提示展示中，等待当前定时器, playerController=" .. tostring(playerController) .. ", pendingCount=" .. tostring(#queue.Messages))
        return nil
    end

    local message = table.remove(queue.Messages, 1) -- 从队列头取出下一条收益提示文本。
    if not message then
        ugcprint("【CF_FWDRPC+AdvanceWorkRewardTipQueue】出口: 队列为空，无需创建提示, playerController=" .. tostring(playerController))
        return nil
    end

    queue.IsShowing = true
    local ok, uiOrError = pcall(function() -- 收益提示控件创建结果与控件或错误信息。
        local tipsUIClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath("Asset/Blueprint/Prefabs/UI/TipsUI.TipsUI_C")) -- 收益提示控件类。
        if not tipsUIClass then
            error("TipsUIClass 加载失败")
        end
        local ui = UserWidget.NewWidgetObjectBP(playerController, tipsUIClass) -- 新建当前收益提示控件。
        if not ui then
            error("TipsUI 控件创建失败")
        end
        local rewardUiZOrder = 2000 -- 收益提示高于仓库 UI 的层级。
        ui:AddToViewport(rewardUiZOrder)
        local slotOk, slotError = pcall(function() -- 收益提示挂载到主界面低层槽位的保护结果。
            UGCWidgetManagerSystem.AddToSlot(ui, "UI.UISlot.MainUISlot_Low", 2)
        end)
        ugcprint("【CF_FWDRPC+AdvanceWorkRewardTipQueue】数据: RewardUIZOrder=" .. tostring(rewardUiZOrder) .. ", SlotOk=" .. tostring(slotOk) .. ", SlotError=" .. tostring(slotError) .. ", message=" .. tostring(message))

        UGCGameSystem.SetTimer(ui, function()
            local valid = false -- 延迟定位时的控件有效性结果。
            local validOk, validResult = pcall(function() -- 控件有效性查询结果与返回值。
                return UE.IsValid(ui)
            end)
            valid = validOk and validResult == true
            if not valid then
                ugcprint("【CF_FWDRPC+AdvanceWorkRewardTipQueue】错误: 延迟定位时收益提示控件无效, validOk=" .. tostring(validOk) .. ", validResult=" .. tostring(validResult) .. ", ui=" .. tostring(ui))
                return
            end
            local viewportSize = WidgetLayoutLibrary.GetViewportSize(ui) -- 当前客户端视口尺寸。
            local posX = (viewportSize and viewportSize.X or 1920) * 0.1 -- 收益提示 X 位置。
            local posY = (viewportSize and viewportSize.Y or 1080) * 0.067 -- 收益提示 Y 位置。
            ui:SetRenderTranslation({ X = posX, Y = posY })
            ugcprint("【CF_FWDRPC+AdvanceWorkRewardTipQueue】数据: UI位置设置完成, posX=" .. tostring(posX) .. ", posY=" .. tostring(posY) .. ", message=" .. tostring(message))
        end, 0.05, false)
        return ui
    end)

    if not ok or not uiOrError then
        queue.IsShowing = false
        ugcprint("【CF_FWDRPC+AdvanceWorkRewardTipQueue】错误: 收益提示创建失败, playerController=" .. tostring(playerController) .. ", message=" .. tostring(message) .. ", error=" .. tostring(uiOrError))
        if #queue.Messages > 0 then
            ScheduleWorkRewardTipAdvance(playerController, queue, 0.05, AdvanceWorkRewardTipQueue)
        end
        return nil
    end

    queue.CurrentUI = uiOrError
    local showOk, showError = pcall(function() -- 收益提示展示结果与错误信息。
        uiOrError:Show(message, WORK_REWARD_TIP_DURATION, nil)
    end) -- 收益提示文本与动画展示保护。
    if not showOk then
        queue.IsShowing = false
        queue.CurrentUI = nil
        ugcprint("【CF_FWDRPC+AdvanceWorkRewardTipQueue】错误: 收益提示展示失败, playerController=" .. tostring(playerController) .. ", message=" .. tostring(message) .. ", showError=" .. tostring(showError))
        pcall(function()
            uiOrError:HideAndCleanup(true)
        end)
        if #queue.Messages > 0 then
            ScheduleWorkRewardTipAdvance(playerController, queue, 0.05, AdvanceWorkRewardTipQueue)
        end
        return nil
    end

    local advanceOk = ScheduleWorkRewardTipAdvance(playerController, queue, WORK_REWARD_TIP_DURATION + WORK_REWARD_TIP_QUEUE_GAP, AdvanceWorkRewardTipQueue) -- 当前提示完成后推进队列的结果。
    if not advanceOk then
        queue.IsShowing = false
        queue.CurrentUI = nil
        ugcprint("【CF_FWDRPC+AdvanceWorkRewardTipQueue】错误: 无法安排下一条收益提示，当前提示强制清理, playerController=" .. tostring(playerController) .. ", pendingCount=" .. tostring(#queue.Messages))
        pcall(function()
            uiOrError:HideAndCleanup(true)
        end)
        if #queue.Messages > 0 then
            AdvanceWorkRewardTipQueue(playerController, queue)
        end
        return nil
    end

    ugcprint("【CF_FWDRPC+AdvanceWorkRewardTipQueue】出口: 当前收益提示已展示, playerController=" .. tostring(playerController) .. ", pendingCount=" .. tostring(#queue.Messages))
    return nil
end

local FEED_EFFECT_ACTOR_PATH = "Asset/Particles/EatActor.EatActor_C" -- 喂食时在玩家手部生成的实体

local function DestroyClientFeedEffectActor(playerController)
    if not playerController then
        return
    end
    local effectActor = playerController._ActiveCareEffectActor
    playerController._ActiveCareEffectActor = nil
    if effectActor then
        pcall(function()
            UGCActorComponentUtility.DestroyActor(effectActor)
        end)
    end
end

local function SpawnClientFeedEffectBetweenPlayerAndPet(playerController, playerPawn, petActor)
    if not playerController or not playerPawn or not petActor then
        return nil
    end
    if playerController._ActiveCareEffectActor then
        return playerController._ActiveCareEffectActor
    end
    local playerLocation = nil
    local petLocation = nil
    local locationOk, locationError = pcall(function()
        playerLocation = playerPawn:K2_GetActorLocation()
        petLocation = petActor:K2_GetActorLocation()
    end)
    if not locationOk or not playerLocation or not petLocation then
        ugcprint("【CF_FWDRPC+SpawnClientFeedEffectBetweenPlayerAndPet】错误: 读取玩家/宠物位置失败, error=" .. tostring(locationError))
        return nil
    end
    local midpoint = {
        X = ((playerLocation.X or 0) + (petLocation.X or 0)) * 0.5,
        Y = ((playerLocation.Y or 0) + (petLocation.Y or 0)) * 0.5,
        Z = ((playerLocation.Z or 0) + (petLocation.Z or 0)) * 0.5,
    }
    local classPath = UGCGameSystem.GetUGCResourcesFullPath(FEED_EFFECT_ACTOR_PATH)
    local effectClass = classPath and UGCObjectUtility.LoadClass(classPath) or nil
    if not effectClass then
        ugcprint("【CF_FWDRPC+SpawnClientFeedEffectBetweenPlayerAndPet】错误: EatActor类加载失败, path=" .. tostring(classPath))
        return nil
    end
    local rotation = { Pitch = 0, Yaw = 0, Roll = 0 }
    pcall(function() rotation = playerPawn:K2_GetActorRotation() or rotation end)
    local spawnOk, effectActor = pcall(function()
        return UGCActorComponentUtility.SpawnActor(
            playerController,
            effectClass,
            midpoint,
            rotation,
            { X = 1, Y = 1, Z = 1 }
        )
    end)
    if not spawnOk or not effectActor then
        ugcprint("【CF_FWDRPC+SpawnClientFeedEffectBetweenPlayerAndPet】错误: EatActor生成失败, error=" .. tostring(effectActor))
        return nil
    end
    local collisionOk, collisionError = pcall(function()
        effectActor:SetActorEnableCollision(false)
        local rootComponent = effectActor:K2_GetRootComponent()
        if rootComponent and rootComponent.SetCollisionEnabled then
            rootComponent:SetCollisionEnabled(0)
        end
    end)
    playerController._ActiveCareEffectActor = effectActor
    ugcprint("【CF_FWDRPC+SpawnClientFeedEffectBetweenPlayerAndPet】喂食实体已创建在玩家与宠物中间: actor=" .. tostring(effectActor)
        .. ", location=(" .. tostring(midpoint.X) .. "," .. tostring(midpoint.Y) .. "," .. tostring(midpoint.Z)
        .. "), collisionDisabled=true, collisionOk=" .. tostring(collisionOk) .. ", collisionError=" .. tostring(collisionError)
        .. ", playerLocation=(" .. tostring(playerLocation.X) .. "," .. tostring(playerLocation.Y) .. "," .. tostring(playerLocation.Z)
        .. "), petLocation=(" .. tostring(petLocation.X) .. "," .. tostring(petLocation.Y) .. "," .. tostring(petLocation.Z) .. ")")
    return effectActor
end

-- 客户端护理开始时只让宠物朝向玩家，玩家保持点击瞬间的原始朝向。
local function FacePlayerAndCarePetClient(playerPawn, petActor)
    if not playerPawn or not petActor then
        return false
    end
    local playerLocation = nil
    local petLocation = nil
    local locationOk, locationError = pcall(function()
        playerLocation = playerPawn:K2_GetActorLocation()
        petLocation = petActor:K2_GetActorLocation()
    end)
    if not locationOk or not playerLocation or not petLocation then
        ugcprint("【CF_FWDRPC+FacePlayerAndCarePetClient】错误: 读取玩家/宠物位置失败, error=" .. tostring(locationError))
        return false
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
    local petSetOk, petSetError = SetRotationCompat(petActor, petRotation)
    ugcprint("【CF_FWDRPC+FacePlayerAndCarePetClient】护理开始宠物朝向玩家: ok=" .. tostring(petSetOk) .. ", error=" .. tostring(petSetError)
        .. ", playerTargetYaw未应用=" .. tostring(playerYaw) .. ", petYaw=" .. tostring(petRotation.Yaw))
    return petSetOk
end

local function RestoreAreaCarePlayerRotation(playerController, playerPawn, context)
    local lockedRotation = playerController and playerController._AreaCareLockedPlayerRotation or nil
    if not lockedRotation or not playerPawn then
        return false
    end
    local restoreOk, restoreError = pcall(function()
        playerPawn:K2_SetActorRotation(lockedRotation, true)
    end)
    if not restoreOk then
        restoreOk, restoreError = pcall(function()
            playerPawn:SetActorRotation(lockedRotation, false)
        end)
    end
    ugcprint("【CF_FWDRPC+RestoreAreaCarePlayerRotation】保持护理玩家原朝向: ok=" .. tostring(restoreOk)
        .. ", error=" .. tostring(restoreError) .. ", context=" .. tostring(context)
        .. ", yaw=" .. tostring(lockedRotation.Yaw))
    return restoreOk
end

-- 给旋转提交留出0.5秒，再开始护理实体/动画逻辑。
local function ScheduleClientCareAfterFacing(owner, callback)
    ugcprint("【CF_FWDRPC+ScheduleClientCareAfterFacing】已完成初始朝向，0.5秒后开始护理后续逻辑")
    local callbackWrapper = function()
        ugcprint("【CF_FWDRPC+ScheduleClientCareAfterFacing】0.5秒延迟结束，开始播放护理动作")
        local callbackOk, callbackError = pcall(callback)
        if not callbackOk then
            ugcprint("【CF_FWDRPC+ScheduleClientCareAfterFacing】护理后续逻辑执行失败: " .. tostring(callbackError))
        end
    end
    local timerOk, timerHandle = pcall(function()
        return UGCGameSystem.SetTimer(owner, callbackWrapper, 0.5, false)
    end)
    if not timerOk or not timerHandle then
        -- 定时器不可用时仍执行一次，避免护理动画丢失。
        callbackWrapper()
        return false
    end
    return true
end

-- 动画模式枚举值：0=AnimationBlueprint，1=AnimationSingleNode，2=AnimationCustomMode
local PLAYER_ANIM_MODE_BLUEPRINT = 0
local PLAYER_ANIM_MODE_SINGLE_NODE = 1

--- 恢复玩家骨骼网格的动画模式，并在切回动画蓝图时校验动画实例是否存活。
--- 🔴 只做模式切换；对「本来就在动画蓝图模式」的网格绝不调用 Stop()/SetAnimInstanceClass()：
--- 玩家网格（CH_Base_AnimBP）挂着 20+ 个子动画实例（IK/换弹/受击/上下半身插槽等），
--- 强制重建后子实例会停在「已销毁未重建」的状态，模型会一直保持参考姿势（双臂平举、无动作），
--- 且客户端无法自行恢复，只能重进对局重建 Pawn。
--- @param playerController UGCPlayerController_C 客户端控制器
--- @param playerPawn AActor 本地玩家角色，可为 nil（内部会重新取）
--- @param context string 调用场景，仅用于日志定位
--- @param targetMode number 目标动画模式，缺省 0（动画蓝图）
--- @param cachedAnimClass UClass 兜底重建用的动画类，可为 nil
--- @return boolean 是否已处于可用的目标状态
local function RestorePlayerAnimationMode(playerController, playerPawn, context, targetMode, cachedAnimClass)
    local pawn = playerPawn
    if not pawn and playerController then
        pawn = UGCPlayerControllerSystem.GetPlayerCharacter(playerController)
        if not pawn then
            pawn = UGCGameSystem.GetPlayerPawnByPlayerController(playerController)
        end
    end
    if not pawn then
        ugcprint("【CF_FWDRPC+RestorePlayerAnimationMode】跳过: 玩家角色为空, context=" .. tostring(context))
        return false
    end
    local skeletalMesh = pawn.Mesh or pawn.SkeletalMesh
    if not skeletalMesh then
        ugcprint("【CF_FWDRPC+RestorePlayerAnimationMode】跳过: 骨骼网格为空, context=" .. tostring(context))
        return false
    end
    local target = targetMode
    if target == nil then
        target = PLAYER_ANIM_MODE_BLUEPRINT
    end
    local modeOk, currentMode = pcall(function() return skeletalMesh:GetAnimationMode() end)
    local switchOk, switchError = true, nil
    if modeOk and currentMode ~= nil and currentMode ~= target then
        switchOk, switchError = pcall(function()
            skeletalMesh:SetAnimationMode(target)
        end)
    end
    local instanceOk, animInstance = pcall(function() return skeletalMesh:GetAnimInstance() end)
    local rebuilt = false
    if target == PLAYER_ANIM_MODE_BLUEPRINT and instanceOk and animInstance == nil and switchOk then
        -- 只有动画实例确实缺失时才兜底重建一次，属于异常自愈，正常流程不会走到。
        local animClass = cachedAnimClass
        if not animClass then
            local classOk, classValue = pcall(function() return skeletalMesh.AnimClass end)
            if classOk then
                animClass = classValue
            end
        end
        if animClass then
            local rebuildOk, rebuildError = pcall(function()
                skeletalMesh:SetAnimInstanceClass(animClass, true)
            end)
            rebuilt = rebuildOk
            ugcprint("【CF_FWDRPC+RestorePlayerAnimationMode】动画实例缺失，按 AnimClass 兜底重建: ok="
                .. tostring(rebuildOk) .. ", error=" .. tostring(rebuildError))
        else
            ugcprint("【CF_FWDRPC+RestorePlayerAnimationMode】错误: 动画实例缺失且拿不到 AnimClass，无法自愈")
        end
    end
    local restored = switchOk and instanceOk
        and (target ~= PLAYER_ANIM_MODE_BLUEPRINT or animInstance ~= nil or rebuilt)
    ugcprint("【CF_FWDRPC+RestorePlayerAnimationMode】数据: context=" .. tostring(context)
        .. ", targetMode=" .. tostring(target)
        .. ", modeOk=" .. tostring(modeOk) .. ", currentMode=" .. tostring(currentMode)
        .. ", switchOk=" .. tostring(switchOk) .. ", switchError=" .. tostring(switchError)
        .. ", hasAnimInstance=" .. tostring(animInstance ~= nil) .. ", rebuilt=" .. tostring(rebuilt)
        .. ", restored=" .. tostring(restored))

    -- 切回蓝图模式后，引擎重建动画实例是延迟的，立刻读可能还是空；这里再校验一次，
    -- 只有实例确实仍为空时才兜底重建，避免出现「模型无动作且客户端无法自愈」。
    if restored and target == PLAYER_ANIM_MODE_BLUEPRINT and playerController then
        local timerOk = pcall(function()
            UGCGameSystem.SetTimer(playerController, function()
                local checkOk, verifyInstance = pcall(function() return skeletalMesh:GetAnimInstance() end)
                if not checkOk then
                    return
                end
                if verifyInstance ~= nil then
                    ugcprint("【CF_FWDRPC+RestorePlayerAnimationMode】延迟校验通过: context=" .. tostring(context))
                    return
                end
                local animClass = cachedAnimClass
                if not animClass then
                    local classOk, classValue = pcall(function() return skeletalMesh.AnimClass end)
                    if classOk then
                        animClass = classValue
                    end
                end
                if animClass then
                    local rebuildOk, rebuildError = pcall(function()
                        skeletalMesh:SetAnimInstanceClass(animClass, true)
                    end)
                    ugcprint("【CF_FWDRPC+RestorePlayerAnimationMode】延迟校验失败，兜底重建: context=" .. tostring(context)
                        .. ", ok=" .. tostring(rebuildOk) .. ", error=" .. tostring(rebuildError))
                else
                    ugcprint("【CF_FWDRPC+RestorePlayerAnimationMode】延迟校验失败且无 AnimClass，无法自愈: context=" .. tostring(context))
                end
            end, 0.3, false)
        end)
        if not timerOk then
            ugcprint("【CF_FWDRPC+RestorePlayerAnimationMode】延迟校验定时器创建失败: context=" .. tostring(context))
        end
    end
    return restored
end

--- 客户端处理DS正常结束：断开长连接检测并主动返回大厅，避免客户端停留在对局界面。
--- @param self UGCPlayerController_C 控制器实例
--- @param reason string 断开原因
--- @return nil 无返回值
function CF_FWDRPC.ClientDisconnectForGameEnd(self, reason)
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器是否具有服务端权限
    local disconnectReason = tostring(reason or "DSCloseNotify") -- 本次客户端断开原因
    ugcprint("【CF_FWDRPC+ClientDisconnectForGameEnd】入口: self=" .. tostring(self) .. ", Reason=" .. tostring(disconnectReason) .. ", HasAuthority=" .. tostring(hasAuthority))
    if hasAuthority == false then
        local disconnectOk, disconnectError = pcall(function() -- 客户端断开连接执行结果及错误信息
            UGCGameSystem.DisconnectClient()
        end)
        if disconnectOk then
            ugcprint("【CF_FWDRPC+ClientDisconnectForGameEnd】分支: DisconnectClient 调用完成, Reason=" .. tostring(disconnectReason))
        else
            ugcprint("【CF_FWDRPC+ClientDisconnectForGameEnd】错误: " .. tostring(disconnectError))
        end

        -- 实机验证结论：仅断开长连接不会结束本地对局；必须继续调用 ReturnToLobby 才能真正返回大厅。
        local lobbyOk, lobbyError = pcall(function() -- 客户端主动返回大厅保护结果及错误信息
            UGCGameSystem.ReturnToLobby()
        end)
        if lobbyOk then
            ugcprint("【CF_FWDRPC+ClientDisconnectForGameEnd】出口: DisconnectClient + ReturnToLobby 已调用, Reason=" .. tostring(disconnectReason))
        else
            ugcprint("【CF_FWDRPC+ClientDisconnectForGameEnd】错误: ReturnToLobby 调用失败, Error=" .. tostring(lobbyError) .. ", Reason=" .. tostring(disconnectReason))
            ugcprint("【CF_FWDRPC+ClientDisconnectForGameEnd】出口: 客户端结束收尾失败")
        end
    else
        ugcprint("【CF_FWDRPC+ClientDisconnectForGameEnd】错误: 客户端结束 RPC 在服务端执行，拒绝调用客户端接口, Reason=" .. tostring(disconnectReason))
        ugcprint("【CF_FWDRPC+ClientDisconnectForGameEnd】出口: 异常端结束")
    end
    return nil
end

--- 客户端：打开打工区UI
--- @param self UGCPlayerController_C 控制器实例
--- @param WorkArea AActor 打工区域
--- @param UIPath string UI路径（可选）
function CF_FWDRPC.ClientOpenWorkingAreaUI(self, WorkArea, UIPath)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    local bOk, ErrorMessage = pcall(function()
        if self:HasAuthority() == true then
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
            local TargetUIPath = UIPath or "Asset/Blueprint/Prefabs/UI/DKDGQ.DKDGQ_C"
            local Path = UGCGameSystem.GetUGCResourcesFullPath(TargetUIPath)
            --[[ output log disabled ]]
            local Class = UGCObjectUtility.LoadClass(Path)
            --[[ output log disabled ]]
            if Class then
                --[[ output log disabled ]]
                if self.CurrentWorkingAreaBtn then
                    --[[ output log disabled ]]
                    UGCWidgetManagerSystem.HideWidget(self.CurrentWorkingAreaBtn)
                    UGCWidgetManagerSystem.DestroyWidget(self.CurrentWorkingAreaBtn)
                    self.CurrentWorkingAreaBtn = nil
                else
                    --[[ output log disabled ]]
                end
                self.CurrentWorkingAreaBtn = UserWidget.NewWidgetObjectBP(self, Class)
                --[[ output log disabled ]]
                if self.CurrentWorkingAreaBtn then
                    self.CurrentWorkingAreaBtn:AddToViewport(50)
                    self:SetWorkArea(WorkArea)
                    --[[ output log disabled ]]
                else
                    ugcprint("【CF_FWDRPC+ClientOpenWorkingAreaUI】错误: 打工区UI创建失败")
                end
            else
                ugcprint("【CF_FWDRPC+ClientOpenWorkingAreaUI】错误: UI类加载失败, Path=" .. tostring(Path))
            end
        end
    end)
    ugcprint("【CF_FWDRPC+ClientOpenWorkingAreaUI】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        --[[ output log disabled ]]
    else
        ugcprint("【CF_FWDRPC+ClientOpenWorkingAreaUI】错误: " .. tostring(ErrorMessage))
    end
    --[[ output log disabled ]]
    return nil
end

--- 客户端：关闭打工区UI
--- @param self UGCPlayerController_C 控制器实例
--- @param WorkArea AActor 打工区域
function CF_FWDRPC.ClientCloseWorkingAreaUI(self, WorkArea)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    local bOk, ErrorMessage = pcall(function()
        if self:HasAuthority() == true then
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
            if self.CurrentWorkingAreaBtn then
                UGCWidgetManagerSystem.HideWidget(self.CurrentWorkingAreaBtn)
                UGCWidgetManagerSystem.DestroyWidget(self.CurrentWorkingAreaBtn)
                self.CurrentWorkingAreaBtn = nil
                --[[ output log disabled ]]
            else
                --[[ output log disabled ]]
            end
        end
    end)
    ugcprint("【CF_FWDRPC+ClientCloseWorkingAreaUI】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        --[[ output log disabled ]]
    else
        ugcprint("【CF_FWDRPC+ClientCloseWorkingAreaUI】错误: " .. tostring(ErrorMessage))
    end
    --[[ output log disabled ]]
    return nil
end

--- 客户端：设置工作区域显示可见性
--- @param self UGCPlayerController_C 控制器实例
--- @param groupId int 工作组ID
--- @param visible boolean 是否可见
function CF_FWDRPC.ClientSetWorkDistrictDisplayVisible(self, groupId, visible)
    --[[ output log disabled ]]
    --[[ output log disabled ]]



    if visible == true then
        --[[ output log disabled ]]
        WorkDistrictDisplayRegistry.ShowGroup(groupId)
    else
        --[[ output log disabled ]]
        WorkDistrictDisplayRegistry.HideGroup(groupId)
    end
    --[[ output log disabled ]]
end

--- 客户端：为指定Pawn应用专属称号
--- @param self UGCPlayerController_C 控制器实例
--- @param TargetPawn APawn 目标Pawn
--- @param TitleText string 称号文本
function CF_FWDRPC.ClientApplyExclusiveTitleForPawn(self, TargetPawn, TitleText)
    if self:HasAuthority() or not TargetPawn then
        return
    end
    if TargetPawn.ApplyExternalExclusiveTitleText then
        TargetPawn:ApplyExternalExclusiveTitleText(TitleText)
    elseif TargetPawn.SetExclusiveTitleText then
        TargetPawn:SetExclusiveTitleText(TitleText)
    end
end

--- 客户端：打开使用物品UI，并按客户端当前库存初始化数量选择器。
--- @param self UGCPlayerController_C 控制器实例
--- @param ItemType string 物品类型名称
--- @param ServerInventoryCount number 服务端在开始使用时读取的库存数量
--- @return nil 无返回值
function CF_FWDRPC.ClientOpenUseItem(self, ItemType, ServerInventoryCount)
    --[[ output log disabled ]]
    local hasAuthority = self and self:HasAuthority() == true -- 当前控制器是否具有服务端权限
    local itemConfig = BatchUseItemConfig.GetConfig(ItemType) -- 当前道具批量使用配置
    --[[ output log disabled ]]
    if hasAuthority then
        ugcprint("【CF_FWDRPC+ClientOpenUseItem】错误: 当前为服务端，拒绝打开客户端道具UI")
        ugcprint("【CF_FWDRPC+ClientOpenUseItem】=== [打开批量使用道具UI]完毕：端侧错误 ===")
        return nil
    end
    if not itemConfig then
        ugcprint("【CF_FWDRPC+ClientOpenUseItem】错误: 未找到道具配置, ItemType=" .. tostring(ItemType))
        --[[ output log disabled ]]
        return nil
    end

    local serverInventoryNumber = tonumber(ServerInventoryCount) -- 服务端传来的开始使用时库存
    local inventoryCallOk = serverInventoryNumber ~= nil -- 是否已直接取得服务端库存
    local inventoryResult = nil -- 客户端库存查询结果或跳过原因
    local clientInventoryCount = 0 -- 客户端缓存库存，仅用于诊断
    if serverInventoryNumber == nil then
        local clientCountCallOk, clientCountResult = pcall(function() -- 客户端库存查询是否成功及查询结果
            return UGCBackpackSystemV2.GetItemCountV2(self, itemConfig.ItemID)
        end)
        inventoryCallOk = clientCountCallOk -- 记录客户端查询结果
        inventoryResult = clientCountResult -- 记录客户端查询值或错误信息
        clientInventoryCount = clientCountCallOk and math.max(0, math.floor(tonumber(clientCountResult) or 0)) or 0 -- 客户端缓存库存，仅用于诊断
    else
        inventoryResult = "使用服务端入口库存，跳过客户端查询" -- 服务端库存已提供时不调用可能未绑定的客户端接口
    end
    local inventoryCount = serverInventoryNumber and math.max(0, math.floor(serverInventoryNumber)) or clientInventoryCount -- UI使用的权威优先库存
    local displayInventoryCount = math.max(1, inventoryCount) -- 客户端库存同步延迟时仍允许打开选择界面
    local maxSelectableCount = BatchUseItemConfig.GetMaxSelectableCount(ItemType, displayInventoryCount) -- 客户端数量选择器上限
    --[[ output log disabled ]]
    if not inventoryCallOk then
        ugcprint("【CF_FWDRPC+ClientOpenUseItem】错误: 客户端库存查询异常, Error=" .. tostring(inventoryResult))
    end
    if itemConfig.AllowBatch ~= true then
        maxSelectableCount = 1
        --[[ output log disabled ]]
    elseif maxSelectableCount <= 0 then
        maxSelectableCount = 1
        --[[ output log disabled ]]
    end

    UGCBackpackSystemV2.CloseBackpackPanel()
    -- 仓库 text1 关闭时会扫描销毁残留的 UseItemForPet，但不会清 UIUtils 缓存；
    -- LoadUI 对已销毁控件只做 SetVisibility 探测（不抛错），会复用僵尸实例，
    -- 表现为主UI/背包点道具后「选择宠物」界面打不开或按钮无响应。
    -- 此处先彻底清一次，保证每条入口都拿到全新实例，再统一走背包使用的结算链路。
    UIUtils:RemoveUI("UseItemForPet")
    local useItemUI = UIUtils:LoadUI(self, "UseItemForPet", nil, 1) -- 批量使用道具UI实例
    if not useItemUI then
        ugcprint("【CF_FWDRPC+ClientOpenUseItem】错误: UseItemForPet UI加载失败")
        ugcprint("【CF_FWDRPC+ClientOpenUseItem】=== [打开批量使用道具UI]完毕：UI加载失败 ===")
        return nil
    end
    if useItemUI.InitBatchUseData then
        useItemUI:InitBatchUseData(ItemType, maxSelectableCount, itemConfig.AllowBatch == true)
        --[[ output log disabled ]]
    else
        useItemUI.TextBlock_134:SetText(ItemType)
        ugcprint("【CF_FWDRPC+ClientOpenUseItem】错误: UI缺少InitBatchUseData，已回退为单个使用显示")
    end
    --[[ output log disabled ]]
    return nil
end

--- 客户端：打开宠物抽取UI（统一入队入口）
--- 收到 RPC 时只入队，由 PetHatchQueue 串行播放：连续多只不会互相覆盖，HUD 未就绪时延后。
--- @param self UGCPlayerController_C 控制器实例
--- @param modelName string 模型名称
--- @param petName string 宠物名称
--- @param isFirstAdopt boolean 本次开蛋是否来自首次领养流程（买蛋/道具/奖励开蛋一律为 false）
--- @param hatchEventID string|nil 展示事件稳定 ID（补偿账本给出；旧三参数调用不传时本地生成）
function CF_FWDRPC.ClientOpenChongWuChouQu(self, modelName, petName, isFirstAdopt, hatchEventID)
    if not self then
        return nil
    end
    local queueOk, PetHatchQueue = pcall(require, "Script.Common.Utils.PetHatchQueue")
    if not queueOk or type(PetHatchQueue) ~= "table" then
        ugcprint("【CF_FWDRPC+ClientOpenChongWuChouQu】警告: 孵化队列模块不可用，回退为直接播放单只动画")
        return CF_FWDRPC.StartHatchUI(self, modelName, petName, isFirstAdopt, hatchEventID)
    end
    local enqueueOk, enqueueResult = pcall(function()
        return PetHatchQueue.Enqueue(self, modelName, petName, isFirstAdopt == true, hatchEventID)
    end)
    if not enqueueOk or enqueueResult ~= true then
        ugcprint("【CF_FWDRPC+ClientOpenChongWuChouQu】分支: 孵化展示未入队, modelName=" .. tostring(modelName) .. ", petName=" .. tostring(petName) .. ", Result=" .. tostring(enqueueResult))
    end
    return nil
end

--- 客户端：真正加载并播放一次开蛋展示（由 PetHatchQueue 出队时调用；队列不可用时作为回退入口）。
--- 只负责展示，不发放宠物、不改账本；返回 true 表示已成功开始播放。
--- @param self UGCPlayerController_C 控制器实例
--- @param modelName string 模型名称
--- @param petName string 宠物名称
--- @param isFirstAdopt boolean 本次开蛋是否来自首次领养流程
--- @param hatchEventID string|nil 展示事件稳定 ID
--- @return boolean started 是否成功开始播放
function CF_FWDRPC.StartHatchUI(self, modelName, petName, isFirstAdopt, hatchEventID)
    if not self then
        return false
    end
    ugcprint("【CF_FWDRPC+StartHatchUI】=== 开始[打开抽取UI] ===")
    -- 记录本次开蛋来源，供孵化结果关闭时判断是否启动新手引导。
    -- 只有真正出队播放时才写，避免排队期间多只开蛋互相覆盖来源标志。
    self._NewPlayerTutorialEggIsFirstAdopt = isFirstAdopt == true -- 本次开蛋是否来自首次领养
    local displayModelName = modelName -- 当前开蛋结果使用的3D展示模型名
    if (not displayModelName or displayModelName == "") and petName == "牛来" then
        displayModelName = "nuilai1"
        ugcprint("【CF_FWDRPC+StartHatchUI】分支: 牛来modelName为空，使用固定展示模型名=" .. displayModelName)
    end
    ugcprint("【CF_FWDRPC+StartHatchUI】数据: modelName=" .. tostring(modelName) .. ", displayModelName=" .. tostring(displayModelName) .. ", petName=" .. tostring(petName) .. ", hatchEventID=" .. tostring(hatchEventID) .. ", HasAuthority=" .. tostring(self and self:HasAuthority() or false))

    local hatchSequenceStarted = false -- 本次开蛋是否成功进入引导暂停状态
    local hatchBeginOk, hatchBeginResult = pcall(function() -- 开蛋期间暂停/延迟新手引导
        return NewPlayerTutorial.BeginHatchSequence(self, "ClientOpenChongWuChouQu")
    end)
    if hatchBeginOk and hatchBeginResult == true then
        hatchSequenceStarted = true
    else
        ugcprint("【CF_FWDRPC+StartHatchUI】警告: 开蛋序列暂停新手引导失败, hatchBeginOk=" .. tostring(hatchBeginOk) .. ", hatchBeginResult=" .. tostring(hatchBeginResult))
    end

    -- 开蛋界面缓存预检：已销毁实例调用 SetVisibility 不抛错，LoadUI 内部探活会误判有效并复用。
    -- 这里按 UE.IsValid 三态判定：明确无效且缓存仍指向旧实例时只清该键让 LoadUI 新建；
    -- 查询异常时不复用、不销毁未知实例、不叠层新建，按加载失败走下方 not UI 收尾。
    local hatchUICacheUncertain = false -- 开蛋界面缓存有效性是否无法确认
    local cachedHatchUI = UIUtils.LoadedUIWidgets["ChongWuChouQu"] -- 旧开蛋界面缓存实例
    if cachedHatchUI then
        local cachedHatchValidOk, cachedHatchValid = pcall(function() -- 旧缓存有效性查询结果与返回值
            return UE.IsValid(cachedHatchUI)
        end)
        if not cachedHatchValidOk then
            hatchUICacheUncertain = true
            ugcprint("【CF_FWDRPC+StartHatchUI】错误: 旧开蛋UI缓存有效性查询异常，本轮不复用也不清缓存, Error=" .. tostring(cachedHatchValid))
        elseif cachedHatchValid == false then
            if UIUtils.LoadedUIWidgets["ChongWuChouQu"] == cachedHatchUI then
                UIUtils.LoadedUIWidgets["ChongWuChouQu"] = nil
                ugcprint("【CF_FWDRPC+StartHatchUI】数据: 清理已失效开蛋UI缓存")
            end
        end
    end
    local UI = nil -- 本次加载的开蛋界面实例
    if not hatchUICacheUncertain then
        UI = UIUtils:LoadUI(self, "ChongWuChouQu", "ShanDian/QueRen", TUTORIAL_HATCH_UI_ZORDER)
    end
    if UI then
        -- 事件 ID 交给 UI，用于结果预览关闭时幂等完成当前队列事件。
        UI._hatchEventID = tostring(hatchEventID or "")
    end
    if UI and displayModelName and displayModelName ~= "" and UI.SetModelName then
        UI:SetModelName(displayModelName, petName)
        --[[ output log disabled ]]
    elseif UI and (not displayModelName or displayModelName == "") then
        ugcprint("【CF_FWDRPC+StartHatchUI】错误: 展示模型名为空，仅播放ChongWuChouQu开蛋帧动画, petName=" .. tostring(petName))
    elseif UI and not UI.SetModelName then
        ugcprint("【CF_FWDRPC+StartHatchUI】错误: ChongWuChouQu缺少SetModelName，无法创建3D展示模型, displayModelName=" .. tostring(displayModelName))
        return false
    elseif not UI then
        if hatchSequenceStarted then
            local hatchEndOk, hatchEndError = pcall(function() -- 开蛋UI加载失败时恢复新手引导
                return NewPlayerTutorial.EndHatchSequence(self, "ClientOpenChongWuChouQuLoadFailed")
            end)
            ugcprint("【CF_FWDRPC+StartHatchUI】数据: 开蛋UI加载失败，恢复引导结果 hatchEndOk=" .. tostring(hatchEndOk) .. ", hatchEndError=" .. tostring(hatchEndError))
        end
        ugcprint("【CF_FWDRPC+StartHatchUI】错误: ChongWuChouQu加载失败，无法展示宠物模型, displayModelName=" .. tostring(displayModelName))
        return false
    end
    local musicScheduleOk, musicScheduleResult = pcall(function()
        return self:ScheduleLocalBackgroundMusic(1.0)
    end)
    if not musicScheduleOk then
        ugcprint("【CF_FWDRPC+StartHatchUI】背景音乐延迟挂载失败, Error=" .. tostring(musicScheduleResult))
    end
    return true
end

--- 客户端：打开首次领养宠物UI（FirstAdoptPet）
--- 玩家登录时若FirstAdoptPet为true，服务端调用此RPC展示UI
--- @param self UGCPlayerController_C 控制器实例
function CF_FWDRPC.ClientOpenFirstAdoptPet(self)
    --[[ output log disabled ]]
    if self:HasAuthority() == true then
        --[[ output log disabled ]]
    else
    local bOk, ErrorMessage = pcall(function()
        -- 加载FirstAdoptPet UI
        local UIPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/FirstAdoptPet.FirstAdoptPet_C')
        --[[ output log disabled ]]
        if not UIPath then
            ugcprint("【CF_FWDRPC+ClientOpenFirstAdoptPet】错误: 无法获取UI路径")
            return
        end
        local UClass = UE.LoadClass(UIPath)
        if not UClass then
            ugcprint("【CF_FWDRPC+ClientOpenFirstAdoptPet】错误: 无法加载UI类")
            return
        end
        local UIWidget = UserWidget.NewWidgetObjectBP(self, UClass)
        if UIWidget then
            UIWidget:AddToViewport(10000)
            local tutorialOk, tutorialError = pcall(function() -- 首次领养候选标记保护
                return NewPlayerTutorial.MarkFirstAdoptPrompt(self)
            end)
            ugcprint("【CF_FWDRPC+ClientOpenFirstAdoptPet】数据: tutorialOk=" .. tostring(tutorialOk) .. ", tutorialResult=" .. tostring(tutorialError))
            if not tutorialOk then
                ugcprint("【CF_FWDRPC+ClientOpenFirstAdoptPet】错误: 标记首次领养引导候选失败，error=" .. tostring(tutorialError))
            end
            --[[ output log disabled ]]
        else
            ugcprint("【CF_FWDRPC+ClientOpenFirstAdoptPet】错误: UI创建失败")
        end
    end)
    if not bOk then
        ugcprint("【CF_FWDRPC+ClientOpenFirstAdoptPet】错误: " .. tostring(ErrorMessage))
    end
    --[[ output log disabled ]]
    end
end

--- 客户端：接收服务端确认的护理完成事件并推动新手引导。
--- @param self UGCPlayerController_C 当前玩家控制器
--- @param careType string 护理类型
--- @return nil 无返回值
function CF_FWDRPC.ClientTutorialCareCompleted(self, careType)
    --[[ output log disabled ]]
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器是否具有服务端权限
    --[[ output log disabled ]]
    if hasAuthority then
        ugcprint("【CF_FWDRPC+ClientTutorialCareCompleted】分支: 异常服务端端侧，禁止访问客户端引导UI")
    else
        local tutorialOk, tutorialError = pcall(function() -- 新手引导护理进度处理保护
            return NewPlayerTutorial.OnCareCompleted(self, careType)
        end)
        ugcprint("【CF_FWDRPC+ClientTutorialCareCompleted】数据: tutorialOk=" .. tostring(tutorialOk) .. ", tutorialResult=" .. tostring(tutorialError))
        if not tutorialOk then
            ugcprint("【CF_FWDRPC+ClientTutorialCareCompleted】错误: 处理护理引导进度失败，error=" .. tostring(tutorialError))
        end
    end
    --[[ output log disabled ]]
end

--- 客户端：区域护理停止或自动完成后恢复入口UI并清理停止按钮。
---@param self UGCPlayerController_C 当前玩家控制器
---@param careType string 已停止的区域护理类型
---@return nil 无返回值
function CF_FWDRPC.ClientAreaCareStopped(self, careType)
    local hasAuthority = self and self:HasAuthority() == true -- 当前控制器是否具有服务端权限
    local entryButton = self and self.CurrentAreaEntryButtonWidget or nil -- 当前区域入口按钮
    local stopButton = self and self.CurrentAreaStopButtonWidget or nil -- 当前区域停止按钮
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if not self then
        ugcprint("【CF_FWDRPC+ClientAreaCareStopped】错误: self为空，无法清理客户端区域护理状态")
        return
    end
    if hasAuthority then
        --[[ output log disabled ]]
        return
    end

    if careType == "Feed" then
        DestroyClientFeedEffectActor(self)
    end

    -- 无论玩家动画恢复是否成功，护理结束都必须先销毁客户端记录的宠物粒子。
    if careType == "Feed" or careType == "Clean" then
        local activePetActor = self._ActiveCarePetActor or self._AreaCarePetActor or self._currentPetActor
        if activePetActor and activePetActor.StopCareParticleEffect then
            pcall(function() activePetActor:StopCareParticleEffect() end)
        end
        self._ActiveCarePetActor = nil
    end

    local bOk, errorMessage = pcall(function()
        if stopButton then
            local hideOk, hideError = pcall(function() UGCWidgetManagerSystem.HideWidget(stopButton) end) -- 停止按钮隐藏结果
            local destroyOk, destroyError = pcall(function() UGCWidgetManagerSystem.DestroyWidget(stopButton) end) -- 停止按钮销毁结果
            ugcprint("【CF_FWDRPC+ClientAreaCareStopped】数据: StopButtonHideOk=" .. tostring(hideOk) .. ", StopButtonHideError=" .. tostring(hideError) .. ", StopButtonDestroyOk=" .. tostring(destroyOk) .. ", StopButtonDestroyError=" .. tostring(destroyError))
        else
            --[[ output log disabled ]]
        end
        if entryButton then
            local showOk, showError = pcall(function()
                if entryButton.SetVisibility then
                    entryButton:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
                else
                    UGCWidgetManagerSystem.ShowWidget(entryButton)
                end
            end) -- 区域入口按钮恢复结果
            ugcprint("【CF_FWDRPC+ClientAreaCareStopped】数据: EntryButtonShowOk=" .. tostring(showOk) .. ", EntryButtonShowError=" .. tostring(showError))
        else
            --[[ output log disabled ]]
        end
        pcall(function()
            local guard = require("Script.Common.UI.FullScreenHudGuard")
            guard.Exit("PetChoice1")
            guard.Exit("AreaPetChoice")
        end)
        UGCGameSystem.SetMouseCursorShowState(false)
        self.CurrentAreaStopButtonWidget = nil
        self.CurrentAreaEntryButtonWidget = nil
        self.CurrentAreaCareType = nil
        self.CurrentAreaRideType = nil
    end)
    ugcprint("【CF_FWDRPC+ClientAreaCareStopped】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(errorMessage))
    if not bOk then
        ugcprint("【CF_FWDRPC+ClientAreaCareStopped】错误: " .. tostring(errorMessage))
    end
    --[[ output log disabled ]]
end

--- 客户端：护理点击后立即锁定玩家移动，等待服务端0.2秒传送宠物。
function CF_FWDRPC.ClientBeginAreaCareMovementLock(self, careType)
    if not self or self:HasAuthority() then
        return
    end
    local PlayerPawn = UGCPlayerControllerSystem.GetPlayerCharacter(self)
    if not PlayerPawn then
        PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
    end
    local lockOk, lockError = pcall(function()
        if PlayerPawn then
            self._AreaCareLockedPlayerRotation = PlayerPawn:K2_GetActorRotation()
        end
        self:SetIgnoreMoveInput(true)
        if PlayerPawn and PlayerPawn.CharacterMovement then
            PlayerPawn.CharacterMovement:SetMovementMode(0)
        end
        RestoreAreaCarePlayerRotation(self, PlayerPawn, "ClientBeginAreaCareMovementLock")
    end)
    ugcprint("【CF_FWDRPC+ClientBeginAreaCareMovementLock】客户端立即锁定移动: ok=" .. tostring(lockOk) .. ", error=" .. tostring(lockError) .. ", CareType=" .. tostring(careType) .. ", PlayerPawn=" .. tostring(PlayerPawn)
        .. ", lockedYaw=" .. tostring(self._AreaCareLockedPlayerRotation and self._AreaCareLockedPlayerRotation.Yaw))
end

--- 客户端：新手引导传送完成后恢复玩家移动输入和移动组件。
--- @param wasInRide boolean 传送前是否处于娱乐设施，仅用于诊断日志
--- @param workYaw number|nil 打工区传送方向，由服务端按落点计算
function CF_FWDRPC.ClientRestoreMovementAfterTutorialTeleport(self, wasInRide, workYaw)
    --[[ output log disabled ]]
    if not self then
        ugcprint("【CF_FWDRPC+ClientRestoreMovementAfterTutorialTeleport】错误: self为空")
        return
    end
    if self:HasAuthority() then
        --[[ output log disabled ]]
        return
    end
    DestroyClientFeedEffectActor(self)

    local bOk, ErrorMessage = pcall(function()
        local PlayerPawn = UGCPlayerControllerSystem.GetPlayerCharacter(self)
        if not PlayerPawn then
            PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
        end
        pcall(function() self:SetIgnoreLookInput(false) end)
        self:SetIgnoreMoveInput(false)
        if PlayerPawn and PlayerPawn.CharacterMovement then
            PlayerPawn.CharacterMovement:SetMovementMode(1)
            PlayerPawn.CharacterMovement.GravityScale = 1
            PlayerPawn.CharacterMovement.bOrientRotationToMovement = false
            PlayerPawn.CharacterMovement.bUseControllerDesiredRotation = true
            if PlayerPawn.bUseControllerRotationYaw ~= nil then
                PlayerPawn.bUseControllerRotationYaw = false
            end
            --[[ output log disabled ]]
        elseif PlayerPawn then
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end

        if type(workYaw) == "number" then
            local rotation = {Roll=0, Pitch=0, Yaw=workYaw}
            if PlayerPawn then pcall(function() PlayerPawn:K2_SetActorRotation(rotation, true) end) end
            pcall(UGCPlayerControllerSystem.SetControlRotation, self, rotation)
        end

        -- 传送会打断护理动作，只需保证动画仍由动画蓝图驱动。
        -- 🔴 不要 Stop()：它会让本地玩家网格丢掉当前的动画驱动；
        -- 也不要重建 AnimInstance，否则子实例树可能回不来，模型会停在参考姿势。
        if PlayerPawn then
            RestorePlayerAnimationMode(self, PlayerPawn, "ClientRestoreMovementAfterTutorialTeleport")
        end

        -- 传送后不能保留旧区域的“停止当前行为”按钮和上下文。
        local stopButton = self.CurrentAreaStopButtonWidget
        if stopButton then
            pcall(function() UGCWidgetManagerSystem.HideWidget(stopButton) end)
            pcall(function() UGCWidgetManagerSystem.DestroyWidget(stopButton) end)
        end
        self.CurrentAreaStopButtonWidget = nil
        self.CurrentAreaEntryButtonWidget = nil
        self.CurrentAreaCareType = nil
        self.CurrentAreaRideType = nil
        pcall(function()
            local guard = require("Script.Common.UI.FullScreenHudGuard")
            guard.Exit("PetChoice1")
            guard.Exit("AreaPetChoice")
            guard.Exit("PetChoice")
        end)
    end)
    if not bOk then
        ugcprint("【CF_FWDRPC+ClientRestoreMovementAfterTutorialTeleport】错误: " .. tostring(ErrorMessage))
    end
    --[[ output log disabled ]]
end

--- 客户端：在指定宠物上播放一次性升级/打工完成粒子。
--- @param self UGCPlayerController_C 玩家控制器
--- @param PetActor AActor 目标宠物
--- @param effectType string 粒子类型：LevelUp 或 Work
function CF_FWDRPC.ClientPlayPetParticleEffect(self, PetActor, effectType)
    if not self or self:HasAuthority() then
        return
    end
    if not PetActor then
        --[[ output log disabled ]]
        return
    end
    local playOk, playError = pcall(function()
        if PetActor.PlayPetParticleEffect then
            PetActor:PlayPetParticleEffect(effectType, false)
        end
    end)
    ugcprint("【CF_FWDRPC+ClientPlayPetParticleEffect】一次性粒子播放结果，effectType=" .. tostring(effectType) .. ", ok=" .. tostring(playOk) .. ", error=" .. tostring(playError))
end

--- 客户端：接收服务端确认的打工开始事件并推动新手引导。
--- @param self UGCPlayerController_C 当前玩家控制器
--- @return nil 无返回值
function CF_FWDRPC.ClientTutorialWorkStarted(self)
    --[[ output log disabled ]]
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器是否具有服务端权限
    --[[ output log disabled ]]
    if hasAuthority then
        ugcprint("【CF_FWDRPC+ClientTutorialWorkStarted】分支: 异常服务端端侧，禁止访问客户端引导UI")
    else
        local tutorialOk, tutorialError = pcall(function() -- 新手引导打工开始处理保护
            return NewPlayerTutorial.OnWorkStarted(self)
        end)
        ugcprint("【CF_FWDRPC+ClientTutorialWorkStarted】数据: tutorialOk=" .. tostring(tutorialOk) .. ", tutorialResult=" .. tostring(tutorialError))
        if not tutorialOk then
            ugcprint("【CF_FWDRPC+ClientTutorialWorkStarted】错误: 处理打工开始引导失败，error=" .. tostring(tutorialError))
        end
    end
    --[[ output log disabled ]]
end

--- 客户端：接收服务端确认的惊喜礼盒金币收益，在玩家身上播放金币粒子并推动新手引导。
--- @param self UGCPlayerController_C 当前玩家控制器
--- @param rewardGold number 本次惊喜礼盒金币收益
--- @return nil 无返回值
function CF_FWDRPC.ClientTutorialSurpriseBoxReward(self, rewardGold)
    ugcprint("【CF_FWDRPC+ClientTutorialSurpriseBoxReward】=== [处理惊喜礼盒收益表现与引导]开始 ===")
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器是否具有服务端权限
    local goldValue = math.max(math.floor(tonumber(rewardGold) or 0), 0) -- 归一化后的惊喜礼盒金币收益
    ugcprint("【CF_FWDRPC+ClientTutorialSurpriseBoxReward】数据: rewardGold=" .. tostring(goldValue) .. ", self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
    if hasAuthority then
        ugcprint("【CF_FWDRPC+ClientTutorialSurpriseBoxReward】分支: 异常服务端端侧，禁止播放客户端金币粒子和访问引导UI")
    else
        local pawnOk, pawnResult = pcall(function() -- 获取当前客户端玩家Pawn的保护结果与返回值
            return UGCGameSystem.GetPlayerPawnByPlayerController(self)
        end)
        local playerPawn = pawnOk and pawnResult or nil -- 播放金币粒子的当前客户端玩家Pawn
        ugcprint("【CF_FWDRPC+ClientTutorialSurpriseBoxReward】数据: pawnOk=" .. tostring(pawnOk) .. ", playerPawn=" .. tostring(playerPawn) .. ", pawnResult=" .. tostring(pawnResult))
        if not playerPawn then
            ugcprint("【CF_FWDRPC+ClientTutorialSurpriseBoxReward】错误: 无法获取当前玩家Pawn，跳过金币粒子播放")
        else
            local effectRelativePath = "Asset/Particles/COIN.COIN" -- 金币粒子工程内相对资源路径
            local pathOk, pathResult = pcall(function() -- 获取金币粒子完整路径的保护结果与返回值
                return UGCGameSystem.GetUGCResourcesFullPath(effectRelativePath)
            end)
            local effectFullPath = pathOk and pathResult or nil -- 金币粒子完整资源路径
            ugcprint("【CF_FWDRPC+ClientTutorialSurpriseBoxReward】数据: pathOk=" .. tostring(pathOk) .. ", effectRelativePath=" .. tostring(effectRelativePath) .. ", effectFullPath=" .. tostring(effectFullPath) .. ", pathResult=" .. tostring(pathResult))
            if not effectFullPath then
                ugcprint("【CF_FWDRPC+ClientTutorialSurpriseBoxReward】错误: 无法获取金币粒子完整资源路径")
            else
                local loadOk, loadResult = pcall(function() -- 加载金币粒子的保护结果与返回值
                    return UGCObjectUtility.LoadObject(effectFullPath)
                end)
                local particleSystem = loadOk and loadResult or nil -- 加载完成的金币粒子系统
                ugcprint("【CF_FWDRPC+ClientTutorialSurpriseBoxReward】数据: loadOk=" .. tostring(loadOk) .. ", particleSystem=" .. tostring(particleSystem) .. ", loadResult=" .. tostring(loadResult))
                if not particleSystem then
                    ugcprint("【CF_FWDRPC+ClientTutorialSurpriseBoxReward】错误: 金币粒子资源加载失败, effectFullPath=" .. tostring(effectFullPath))
                else
                    local rootOk, rootResult = pcall(function() -- 获取玩家根组件的保护结果与返回值
                        return playerPawn:K2_GetRootComponent()
                    end)
                    local attachComponent = rootOk and rootResult or nil -- 金币粒子附加的玩家根组件
                    if not attachComponent then
                        ugcprint("【CF_FWDRPC+ClientTutorialSurpriseBoxReward】错误: 无法获取玩家根组件，跳过金币粒子播放, rootOk=" .. tostring(rootOk) .. ", rootResult=" .. tostring(rootResult))
                    else
                        local spawnOk, spawnResult = pcall(function() -- 在玩家身上生成金币粒子的保护结果与返回组件
                            return UGCGameSystem.SpawnEmitterAttached(
                                particleSystem,
                                attachComponent,
                                "None",
                                { X = 0, Y = 0, Z = 80 },
                                { X = 0, Y = 0, Z = 0 },
                                { X = 5, Y = 5, Z = 5 },
                                EAttachLocation.KeepRelativeOffset,
                                true
                            )
                        end)
                        local emitterComponent = spawnOk and spawnResult or nil -- 已生成的金币粒子组件
                        ugcprint("【CF_FWDRPC+ClientTutorialSurpriseBoxReward】数据: spawnOk=" .. tostring(spawnOk) .. ", emitterComponent=" .. tostring(emitterComponent) .. ", spawnResult=" .. tostring(spawnResult) .. ", attachComponent=" .. tostring(attachComponent))
                        if not emitterComponent then
                            ugcprint("【CF_FWDRPC+ClientTutorialSurpriseBoxReward】错误: 金币粒子生成失败")
                        else
                            ugcprint("【CF_FWDRPC+ClientTutorialSurpriseBoxReward】分支: 金币粒子已在当前玩家身上播放")
                        end
                    end
                end
            end
        end

        local tutorialOk, tutorialResult = pcall(function() -- 惊喜礼盒收益引导处理结果
            return NewPlayerTutorial.OnSurpriseBoxReward(self, goldValue)
        end)
        ugcprint("【CF_FWDRPC+ClientTutorialSurpriseBoxReward】数据: tutorialOk=" .. tostring(tutorialOk) .. ", tutorialResult=" .. tostring(tutorialResult))
        if not tutorialOk then
            ugcprint("【CF_FWDRPC+ClientTutorialSurpriseBoxReward】错误: 处理惊喜礼盒收益引导失败, error=" .. tostring(tutorialResult))
        end
    end
    ugcprint("【CF_FWDRPC+ClientTutorialSurpriseBoxReward】=== [处理惊喜礼盒收益表现与引导]完毕 ===")
end

--- 客户端：显示 TiShi 提示 UI。
--- @param self UGCPlayerController_C 控制器实例
--- @param TipText string 提示文本
--- @return nil
function CF_FWDRPC.ClientShowTiShi(self, TipText)
    --[[ output log disabled ]]
    local hasAuthority = self and self:HasAuthority() -- 当前控制器是否具有服务端权限
    local tipMessage = tostring(TipText or "") -- 需要显示的提示文本
    --[[ output log disabled ]]
    if hasAuthority then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
        local loadOk, uiOrError = pcall(function()
            return UIUtils:LoadUI(self, "TiShi", nil, 100000)
        end) -- 加载提示UI是否成功及返回的UI或错误信息
        if not loadOk then
            ugcprint("【CF_FWDRPC+ClientShowTiShi】错误: " .. tostring(uiOrError))
            ugcprint("【CF_FWDRPC+ClientShowTiShi】=== [显示提示UI]完毕：加载失败 ===")
        elseif uiOrError then
            --[[ output log disabled ]]
            local initOk, initError = pcall(function()
                uiOrError:InitUI(tipMessage)
            end) -- 提示UI初始化是否成功及错误信息
            if initOk then
                --[[ output log disabled ]]
                --[[ output log disabled ]]
            else
                ugcprint("【CF_FWDRPC+ClientShowTiShi】错误: " .. tostring(initError))
                ugcprint("【CF_FWDRPC+ClientShowTiShi】=== [显示提示UI]完毕：初始化失败 ===")
            end
        else
            --[[ output log disabled ]]
            --[[ output log disabled ]]
        end
    end
end

--- 客户端：同步宠物蛋购买标记（金币商城限购状态）
--- @param self UGCPlayerController_C 控制器实例
--- @param flags table 购买标记位数据
function CF_FWDRPC.ClientSyncPetEggPurchaseFlags(self, flags)
    if self:HasAuthority() then
        return
    end
    --[[ output log disabled ]]
    local purchaseFlags = tonumber(flags) or 0
    self._petEggPurchaseFlags = purchaseFlags
    UGCEventSystem:SendEvent("PetEggPurchaseFlagsUpdated", purchaseFlags)
end

--- 客户端：同步青龙、白虎和九尾狐三只绿洲币宠物的售罄标记。
--- @param self UGCPlayerController_C 控制器实例
--- @param flags number 三只宠物的购买标记位
--- @return nil 无返回值
function CF_FWDRPC.ClientSyncOasisPetPurchaseFlags(self, flags)
    --[[ output log disabled ]]
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器是否错误运行在服务端
    local safeFlags = tonumber(flags) or 0 -- 归一化后的三宠购买标记位
    --[[ output log disabled ]]
    if hasAuthority then
        --[[ output log disabled ]]
    else
        self._oasisPetPurchaseFlags = safeFlags
        UGCEventSystem:SendEvent("OasisPetPurchaseFlagsUpdated", safeFlags)
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
end

--- 客户端：打开绿洲币宠物自选券页面。
--- 先关闭背包与控制器上已有的商城宠物页，再创建全新的 ShanDian_CWJB 实例并设为券模式；
--- 不使用 UIUtils 缓存，避免复用到已销毁或已设为金币模式的历史实例。
--- @param self UGCPlayerController_C 客户端控制器实例
--- @return nil 无返回值
function CF_FWDRPC.ClientOpenOasisPetVoucherPage(self)
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器端侧
    if not self or hasAuthority then
        ugcprint("【CF_FWDRPC+ClientOpenOasisPetVoucherPage】错误: 端侧校验失败, Self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
        return nil
    end

    local backpackCloseOk, backpackCloseError = pcall(function()
        UGCBackpackSystemV2.CloseBackpackPanel()
    end)
    if not backpackCloseOk then
        ugcprint("【CF_FWDRPC+ClientOpenOasisPetVoucherPage】警告: 关闭背包失败, Error=" .. tostring(backpackCloseError))
    end

    local oldPage = self._oasisPetShopPage -- 控制器上现有的商城宠物页引用
    if oldPage and UGCObjectUtility.IsObjectValid(oldPage) then
        local oldCloseOk, oldCloseError = pcall(function()
            oldPage:ClosePage("VoucherEntry")
        end)
        if not oldCloseOk then
            ugcprint("【CF_FWDRPC+ClientOpenOasisPetVoucherPage】警告: 关闭旧商城宠物页失败, Error=" .. tostring(oldCloseError))
        end
    end
    self._oasisPetShopPage = nil

    require("Script.Common.ShopController").LoadPage(self, "voucher")
    return nil
end

--- 客户端：显示离线打工收益汇总 UI 和金币提示。
---@param self UGCPlayerController_C 控制器实例
---@param totalGold number 总金币收益数
---@param totalExp number 总经验收益数
---@param totalSettledCount number 总结算次数
---@param remainingOfflineHours number 结算后剩余离线时长
---@param petCount number 本次处理的宠物数量
---@return nil 无返回值
function CF_FWDRPC.C_ShowOfflineWorkGoldTips(self, totalGold, totalExp, totalSettledCount, remainingOfflineHours, petCount, isProcessing)
    local funcName = "C_ShowOfflineWorkGoldTips" -- 当前函数名
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器是否为服务端权威实例
    if not hasAuthority and isProcessing == true then
        TipsPopupHelper.Show(self, "离线收益结算中...", 2)
        return
    end
    local goldValue = math.floor(tonumber(totalGold) or 0) -- 归一化后的金币收益
    local expValue = math.floor(tonumber(totalExp) or 0) -- 归一化后的经验收益
    local settledValue = math.floor(tonumber(totalSettledCount) or 0) -- 归一化后的结算次数
    local remainingValue = math.max(tonumber(remainingOfflineHours) or 0, 0) -- 归一化后的剩余离线时长
    local petValue = math.max(math.floor(tonumber(petCount) or 0), 0) -- 归一化后的宠物数量
    --[[ output log disabled ]]
    --[[ output log disabled ]]






    if hasAuthority then
        ugcprint("【CF_FWDRPC+" .. funcName .. "】分支: 异常服务端端侧，禁止访问客户端 UI API")
    else
        local uiOk, uiError = pcall(function() -- 客户端离线收益 UI 调用保护结果及错误信息
            local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self) -- 当前玩家 Pawn
            --[[ output log disabled ]]
            if playerPawn and playerPawn.RevueUIShow then
                playerPawn:RevueUIShow(goldValue, expValue, settledValue, remainingValue, petValue)
                --[[ output log disabled ]]
            else
                ugcprint("【CF_FWDRPC+" .. funcName .. "】错误: playerPawn 为空或缺少 RevueUIShow")
            end
            if goldValue > 0 then
                TipsPopupHelper.Show(self, "离线打工总收益：+" .. tostring(goldValue) .. " 金币", 3)
                --[[ output log disabled ]]
            else
                --[[ output log disabled ]]
            end
        end)
        ugcprint("【CF_FWDRPC+" .. funcName .. "】数据: uiOk=" .. tostring(uiOk) .. ", error=" .. tostring(uiError))
        if uiOk then
            --[[ output log disabled ]]
        else
            ugcprint("【CF_FWDRPC+" .. funcName .. "】错误: 客户端离线收益汇总处理异常, error=" .. tostring(uiError))
        end
    end
    --[[ output log disabled ]]
end

--- 客户端：同步调试用时间偏移量
--- @param self UGCPlayerController_C 控制器实例
--- @param offset number 时间偏移量（秒）
function CF_FWDRPC.C_SyncTimeOffsetForDebug(self, offset)
    -- TimeUtils 偏移已改为全局共享存储（_G），require 与 UGCRequire 任意实例读写同一偏移
    local TimeUtils = require("Script.Common.Utils.TimeUtils")
    TimeUtils.SetTimeOffset(offset)
    -- 签到官方组件通过 UGCRequire 加载 TimeUtils，全局共享后无需再单独设置，这里仅做兼容兜底
    local ugcTimeUtils = UGCGameSystem.UGCRequire("Script.Common.Utils.TimeUtils")
    if ugcTimeUtils and ugcTimeUtils ~= TimeUtils then
        ugcTimeUtils.SetTimeOffset(offset)
    end
    ugcprint("【CF_FWDRPC+C_SyncTimeOffsetForDebug】客户端已设置偏移=" .. tostring(offset) .. ", 当前时间=" .. os.date("%Y-%m-%d %H:%M:%S", TimeUtils.GetCurrentTimeSec()))
    -- 时间模拟可能使活动从不可见变为可见；强制重新打开并刷新签到主界面。
    pcall(function()
        local SignInEventManager = UGCGameSystem.UGCRequire("ExtendResource.SignInEvent.OfficialPackage.Script.SignInEvent.SignInEventManager")
        local Comp = SignInEventManager and SignInEventManager:GetLocalComponent()
        if Comp and Comp.RefreshMainUI then
            Comp:RefreshMainUI(true)
        end
    end)
end

--- 客户端：接收服务端同步的 DS 剩余时间，并写入 OpenShop UI。
---@param self UGCPlayerController_C 控制器实例。
---@param remainingSeconds number 服务端读取的 DS 剩余秒数。
---@return nil 无返回值。
function CF_FWDRPC.ClientUpdateServerRemainingTime(self, remainingSeconds)
    local hasAuthority = self:HasAuthority() -- 当前控制器是否具有服务端权限。
    -- ugcprint("【CF_FWDRPC+ClientUpdateServerRemainingTime】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", RemainingSeconds=" .. tostring(remainingSeconds))
    if hasAuthority then
        -- ugcprint("【CF_FWDRPC+ClientUpdateServerRemainingTime】错误: FWDRPC 在服务端执行，拒绝写入客户端 UI")
        -- ugcprint("【CF_FWDRPC+ClientUpdateServerRemainingTime】出口: 异常端结束")
        return nil
    end

    local normalizedSeconds = tonumber(remainingSeconds) -- 转换为客户端可显示的剩余秒数。
    if not normalizedSeconds then
        -- ugcprint("【CF_FWDRPC+ClientUpdateServerRemainingTime】错误: 剩余时间不是有效数字")
        -- ugcprint("【CF_FWDRPC+ClientUpdateServerRemainingTime】出口: 保留客户端原值")
        return nil
    end

    normalizedSeconds = math.max(math.floor(normalizedSeconds), 0) -- 防止显示负数倒计时。
    local openShopUI = UIUtils:GetLoadedUI("OpenShop") -- 获取客户端已加载的 OpenShop 实例。
    if not openShopUI then
        -- ugcprint("【CF_FWDRPC+ClientUpdateServerRemainingTime】错误: OpenShop UI 尚未加载，无法写入剩余时间")
        -- ugcprint("【CF_FWDRPC+ClientUpdateServerRemainingTime】出口: 等待下一次服务端同步")
        return nil
    end

    openShopUI.ServerRemainingSeconds = normalizedSeconds -- 保存服务端同步的剩余秒数。
    -- ugcprint("【CF_FWDRPC+ClientUpdateServerRemainingTime】关键数据: NormalizedSeconds=" .. tostring(normalizedSeconds) .. ", OpenShop=" .. tostring(openShopUI))
    -- ugcprint("【CF_FWDRPC+ClientUpdateServerRemainingTime】出口: 客户端 UI 数据写入成功")
    return nil
end

--- 客户端：更新玩家能否修改宠物名字的状态（通过事件广播）
--- @param self UGCPlayerController_C 控制器实例
--- @param CanChangeName boolean 能否修改名字
function CF_FWDRPC.ClientUpdateCanChangeName(self, CanChangeName)
    if self:HasAuthority() then
        return
    end
    UGCEventSystem:SendEvent("CanChangeNameUpdated", CanChangeName)
end

--- 客户端：更新宠物工作效率（金币和经验倍率）
--- @param self UGCPlayerController_C 控制器实例
--- @param GoldRate number 金币倍率
--- @param ExpRate number 经验倍率
function CF_FWDRPC.ClientUpdateWorkRates(self, GoldRate, ExpRate)
    if self:HasAuthority() then
        return
    end
    if self.PetStateUI then
        self.PetStateUI.GoldRate = GoldRate
        self.PetStateUI.ExpRate = ExpRate
    end
end

--- 客户端：在本地创建3D预览模型
--- @param self UGCPlayerController_C 控制器实例
--- @param modelName string 3D模型资源名称
--- @return AActor|nil 创建成功的本地预览 Actor
function CF_FWDRPC.ClientCreatePreviewModel(self, modelName)
    --[[ output log disabled ]]
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器是否具有服务端权限
    --[[ output log disabled ]]

    if hasAuthority == false then
        --[[ output log disabled ]]
        local ownerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self) -- 本地预览空间的定位 Pawn 与 Actor Owner
        local Pet3DDisplayManager = require("Script.Pet3D.Pet3DDisplayManager") -- 客户端3D预览模型管理模块
        local createOk, modelActor = pcall(function() -- 本地预览 Actor 创建结果及异常信息
            return Pet3DDisplayManager.SpawnPreviewModel(self, ownerPawn, modelName)
        end)
        if createOk and modelActor then
            --[[ output log disabled ]]
            --[[ output log disabled ]]
            return modelActor
        elseif createOk then
            ugcprint("【CF_FWDRPC+ClientCreatePreviewModel】错误: 管理器返回空modelActor, modelName=" .. tostring(modelName))
            ugcprint("【CF_FWDRPC+ClientCreatePreviewModel】=== [客户端创建3D预览模型]完毕：失败(Actor为空) ===")
            return nil
        else
            ugcprint("【CF_FWDRPC+ClientCreatePreviewModel】错误: " .. tostring(modelActor))
            ugcprint("【CF_FWDRPC+ClientCreatePreviewModel】=== [客户端创建3D预览模型]完毕：失败(pcall异常) ===")
            return nil
        end
    else
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return nil
    end
end

--- 客户端：销毁本地3D预览模型
--- @param self UGCPlayerController_C 控制器实例
--- @return boolean 是否成功销毁
function CF_FWDRPC.ClientDestroyPreviewModel(self)
    --[[ output log disabled ]]
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器是否具有服务端权限
    --[[ output log disabled ]]

    if hasAuthority == false then
        --[[ output log disabled ]]
        local Pet3DDisplayManager = require("Script.Pet3D.Pet3DDisplayManager") -- 客户端3D预览模型管理模块
        local destroyOk, destroyResult = pcall(function() -- 本地预览 Actor 销毁结果及异常信息
            return Pet3DDisplayManager.DestroyPreviewModel(self)
        end)
        if destroyOk then
            --[[ output log disabled ]]
            --[[ output log disabled ]]
            return destroyResult == true
        else
            ugcprint("【CF_FWDRPC+ClientDestroyPreviewModel】错误: " .. tostring(destroyResult))
            ugcprint("【CF_FWDRPC+ClientDestroyPreviewModel】=== [客户端销毁3D预览模型]完毕：失败(pcall异常) ===")
            return false
        end
    else
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return false
    end
end

--- 客户端：旋转本地3D预览模型
--- @param self UGCPlayerController_C 控制器实例
--- @param yawDelta number 偏航角度增量
--- @return boolean 是否成功旋转
function CF_FWDRPC.ClientRotatePreviewModel(self, yawDelta)
    --[[ output log disabled ]]
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器是否具有服务端权限
    --[[ output log disabled ]]

    if hasAuthority == false then
        --[[ output log disabled ]]
        local Pet3DDisplayManager = require("Script.Pet3D.Pet3DDisplayManager") -- 客户端3D预览模型管理模块
        local rotateOk, rotateResult = pcall(function() -- 本地预览 Actor 旋转结果及异常信息
            return Pet3DDisplayManager.RotatePreviewModel(self, yawDelta)
        end)
        if rotateOk then
            --[[ output log disabled ]]
            --[[ output log disabled ]]
            return rotateResult == true
        else
            ugcprint("【CF_FWDRPC+ClientRotatePreviewModel】错误: " .. tostring(rotateResult))
            ugcprint("【CF_FWDRPC+ClientRotatePreviewModel】=== [客户端旋转3D预览模型]完毕：失败(pcall异常) ===")
            return false
        end
    else
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return false
    end
end

--- 客户端：更新3D展示模型（销毁旧模型后加载新模型）
--- @param self UGCPlayerController_C 控制器实例
--- @param ui3dName string 3D模型资源名称
function CF_FWDRPC.ClientUpdateUI3D(self, ui3dName)
    --[[ output log disabled ]]
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器是否具有服务端权限
    --[[ output log disabled ]]

    if hasAuthority then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    elseif not ui3dName or ui3dName == "" then
        --[[ output log disabled ]]
        ugcprint("【CF_FWDRPC+ClientUpdateUI3D】=== [客户端更新3D展示模型]完毕：失败(模型名为空) ===")
    else
        --[[ output log disabled ]]
        local destroyResult = CF_FWDRPC.ClientDestroyPreviewModel(self) -- 旧客户端本地预览模型销毁结果
        local warehouseUI = UIUtils.LoadedUIWidgets["text1"] -- 当前已打开的仓库 UI 实例
        --[[ output log disabled ]]

        if not warehouseUI then
            return nil
        end

        if warehouseUI.UI3D and warehouseUI.UI3D.SetModelName then
            --[[ output log disabled ]]
            warehouseUI.UI3D:SetModelName(ui3dName)
            --[[ output log disabled ]]
        else
            local reasonText = warehouseUI.UI3D and "SetModelName无效" or "UI3D无效"
            ugcprint("【CF_FWDRPC+ClientUpdateUI3D】错误: 仓库UI已打开但" .. reasonText)
            ugcprint("【CF_FWDRPC+ClientUpdateUI3D】=== [客户端更新3D展示模型]完毕：失败(UI无效) ===")
        end
    end
    return nil
end

--- 客户端：广播玩家选中的称号给所有客户端（刷新头顶Widget）
--- @param self UGCPlayerController_C 控制器实例
--- @param PlayerKey int 玩家Key
--- @param TitleName string 称号名称（空字符串则清除）
function CF_FWDRPC.ClientBroadcastSelectedChenHao(self, PlayerKey, TitleName)
    local hasAuthority = self and self:HasAuthority() or false -- 当前 RPC 是否错误地在服务端执行
    local effectiveTitle = tostring(TitleName or "") -- 服务端确认后的权威称号名称
    ugcprint("【CF_FWDRPC+ClientBroadcastSelectedChenHao】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", PlayerKey=" .. tostring(PlayerKey) .. ", TitleName=" .. effectiveTitle)
    if hasAuthority then
        ugcprint("【CF_FWDRPC+ClientBroadcastSelectedChenHao】错误: 服务端收到服务端到客户端 RPC, PlayerKey=" .. tostring(PlayerKey))
    else
        _G.GlobalSelectedTitleMap = _G.GlobalSelectedTitleMap or {}
        local strKey = tostring(PlayerKey) -- 用于称号映射表的标准字符串 PlayerKey
        -- 旧个人信息界面还会写入数字键，避免定时刷新复活已卸下的称号。
        if tonumber(strKey) then _G.GlobalSelectedTitleMap[tonumber(strKey)] = nil end
        if effectiveTitle ~= "" then
            _G.GlobalSelectedTitleMap[strKey] = effectiveTitle
        else
            _G.GlobalSelectedTitleMap[strKey] = nil
        end
        local localPlayerKey = self and tostring(self.PlayerKey) or "" -- 当前客户端自己的 PlayerKey
        if localPlayerKey ~= "" and localPlayerKey == strKey then
            _G.GlobalSelectedTitle = effectiveTitle ~= "" and effectiveTitle or nil
            ugcprint("【CF_FWDRPC+ClientBroadcastSelectedChenHao】关键数据: 已回写本地权威选择, LocalPlayerKey=" .. localPlayerKey .. ", EffectiveTitle=" .. effectiveTitle)
        end
        local pawn = UGCGameSystem.GetPlayerPawnByPlayerKey(tonumber(strKey)) -- 需要刷新头顶称号的玩家 Pawn
        if pawn and pawn.SetActiveTitleWidget then
            if effectiveTitle ~= "" then
                pawn:SetActiveTitleWidget(effectiveTitle)
            else
                pawn:ClearActiveTitleWidget()
            end
        else
            ugcprint("【CF_FWDRPC+ClientBroadcastSelectedChenHao】分支: Pawn 或称号接口暂不可用, PlayerKey=" .. strKey .. ", Pawn=" .. tostring(pawn))
        end
        ugcprint("【CF_FWDRPC+ClientBroadcastSelectedChenHao】出口: PlayerKey=" .. strKey .. ", EffectiveTitle=" .. effectiveTitle)
    end
    return nil
end

--- 客户端：刷新所有已存储的称号Widget显示
--- @param self UGCPlayerController_C 控制器实例
function CF_FWDRPC.RefreshTitleWidgets(self)
    if self:HasAuthority() then
        return
    end
    _G.GlobalSelectedTitleMap = _G.GlobalSelectedTitleMap or {}
    for strKey, titleName in pairs(_G.GlobalSelectedTitleMap) do
        if titleName and titleName ~= "" then
            local Pawn = UGCGameSystem.GetPlayerPawnByPlayerKey(tonumber(strKey))
            if Pawn and Pawn.SetActiveTitleWidget then
                Pawn:SetActiveTitleWidget(titleName)
            end
        end
    end
end

--- 客户端：设置射击按钮可见性
--- 攻击按钮UI已按需求关闭（开关在 NewUGCWidgetLayoutBlueprint 的 FIRE_BTN_UI_ENABLED），
--- 所以这里不再按 bShow 显示，只做隐藏；bShow 保留仅为兼容既有调用方签名。
--- @param self UGCPlayerController_C 控制器实例
--- @param bShow boolean true=显示 / false=隐藏（当前已被总开关屏蔽）
function CF_FWDRPC.ClientSetFireBtnVisible(self, bShow)
    if _G._UGCWidgetLayout then
        _G._UGCWidgetLayout:SetFireBtnVisible(false)
    end
    -- 原生 ShowFireBtn 直接改写 HUD 可见性，必须显式传 false，否则会把布局侧的隐藏覆盖掉
    self:ShowFireBtn(false)
end

--- 客户端：关闭官方辅助瞄准，避免持续射击时准星被其他玩家吸附。
--- @param self UGCPlayerController_C 控制器实例
function CF_FWDRPC.ClientDisableAutoAim(self)
    if self:HasAuthority() then
        ugcprint("【CF_FWDRPC+ClientDisableAutoAim】错误: FWDRPC在服务端执行, self=" .. tostring(self))
        return
    end

    local PlayerPawn = UGCPlayerControllerSystem.GetPlayerCharacter(self)
    if not PlayerPawn then
        ugcprint("【CF_FWDRPC+ClientDisableAutoAim】错误: PlayerPawn为空, self=" .. tostring(self))
        return
    end

    local getOk, beforeEnabled = pcall(UGCGunSystem.GetIsAutoAimEnabled, PlayerPawn)
    local setOk, setError = pcall(UGCGunSystem.SetIsAutoAimEnabled, PlayerPawn, false)
    ugcprint("【CF_FWDRPC+ClientDisableAutoAim】关键数据: self=" .. tostring(self)
        .. ", PlayerPawn=" .. tostring(PlayerPawn)
        .. ", getOk=" .. tostring(getOk)
        .. ", beforeEnabled=" .. tostring(beforeEnabled)
        .. ", setOk=" .. tostring(setOk)
        .. ", setError=" .. tostring(setError))
    if not setOk then
        ugcprint("【CF_FWDRPC+ClientDisableAutoAim】错误: SetIsAutoAimEnabled调用失败, error=" .. tostring(setError))
    end
end

--- 客户端：打开宠物助力UI
--- @param self UGCPlayerController_C 控制器实例
--- @param PetActor AActor 宠物Actor
function CF_FWDRPC.ClientOpenPowerCharm(self, PetActor)
    --[[ output log disabled ]]
    if self:HasAuthority() then
        --[[ output log disabled ]]
        return
    end
    if not PetActor then
        --[[ output log disabled ]]
        return
    end
    -- RPC 可能因传送/重叠事件乱序到达，客户端再次验证完整业务条件。
    local localPC = UGCGameSystem.GetLocalPlayerController()
    local canBoost = localPC and PetActor.IsWorking == true
        and PowerCharmManager.CanBoost(PetActor, localPC) or false
    if not canBoost then
        --[[ output log disabled ]]
        CF_FWDRPC.ClientClosePowerCharm(self)
        return
    end
    -- 全局按钮只有一个实例，切换宠物/传送时先销毁旧实例，避免残留按钮继续指向旧宠物。
    if _G._PowerCharmWidget then
        UGCWidgetManagerSystem.HideWidget(_G._PowerCharmWidget)
        UGCWidgetManagerSystem.DestroyWidget(_G._PowerCharmWidget)
        _G._PowerCharmWidget = nil
    end
    _G._PowerCharmCurrentPet = PetActor
    --[[ output log disabled ]]
    local path = UGCGameSystem.GetUGCResourcesFullPath("Asset/UI/PowerCharm/PawnPower.PawnPower_C")
    --[[ output log disabled ]]
    local PawnPowerClass = UE.LoadClass(path)
    if not PawnPowerClass then
        --[[ output log disabled ]]
        return
    end
    --[[ output log disabled ]]
    local PawnPowerWidget = UserWidget.NewWidgetObjectBP(self, PawnPowerClass)
    if PawnPowerWidget then
        --[[ output log disabled ]]
        PawnPowerWidget:AddToViewport(10001)
        _G._PowerCharmWidget = PawnPowerWidget
        --[[ output log disabled ]]
    else
        ugcprint("【CF_FWDRPC+ClientOpenPowerCharm】Widget创建失败")
    end
end

--- 客户端：关闭宠物助力UI并清理全局引用
--- @param self UGCPlayerController_C 控制器实例
function CF_FWDRPC.ClientClosePowerCharm(self)
    if self:HasAuthority() then
        return
    end
    _G._PowerCharmCurrentPet = nil
    if _G._PowerCharmWidget then
        UGCWidgetManagerSystem.HideWidget(_G._PowerCharmWidget)
        UGCWidgetManagerSystem.DestroyWidget(_G._PowerCharmWidget)
        _G._PowerCharmWidget = nil
    end
end

--- 客户端：标记指定宠物已助力（本地缓存，刷新头顶显示用）
--- @param self UGCPlayerController_C 控制器实例
--- @param PetActor AActor 已助力的宠物Actor
function CF_FWDRPC.ClientMarkPetBoosted(self, PetActor, boosterName, boostStack)
    if self:HasAuthority() then
        return
    end
    if not PetActor then
        return
    end
    _G._LocalBoostedPets = _G._LocalBoostedPets or {}
    _G._LocalBoostedPets[tostring(PetActor)] = true

    -- 【G6】即时助力反馈：宠物头顶飘字「助力 +5%（N/10）」
    -- 飘字资源缺失时 BoostFeedback 内部自动降级为屏幕提示，不阻断助力主流程。
    local okRequire, BoostFeedback = pcall(require, "Script.Common.UI.BoostFeedback")
    if okRequire and type(BoostFeedback) == "table" and type(BoostFeedback.Play) == "function" then
        local okPlay, playError = pcall(BoostFeedback.Play, PetActor, boosterName, boostStack)
        if not okPlay then
            ugcprint("【CF_FWDRPC+ClientMarkPetBoosted】错误: 助力飘字播放失败, error=" .. tostring(playError))
        end
    end
end

--- 客户端：清空本地助力标记数据
--- @param self UGCPlayerController_C 控制器实例
function CF_FWDRPC.ClientClearPowerCharmData(self)
    if self:HasAuthority() then
        return
    end
    _G._LocalBoostedPets = {}
end

--- 客户端：显示宠物头顶可助力UI
--- @param self UGCPlayerController_C 控制器实例
--- @param PetActor AActor 宠物Actor
function CF_FWDRPC.ClientShowPetPowerUI(self, PetActor)
    if self:HasAuthority() then
        return
    end
    -- SendModeCustomEvent 为仅服务端 API，客户端不再直调以免触发 UGCApiEnvCheck traceback；
    -- 如工程内存在客户端事件总线则透传，否则保持静默（助力UI由 ClientShowAllPetUIs 负责）。
    if UGCEventSystem and UGCEventSystem.SendEvent then
        pcall(UGCEventSystem.SendEvent, UGCEventSystem, "ShowPetPowerUIFromTrigger", PetActor)
    end
end

--- 客户端：隐藏宠物头顶可助力UI
--- @param self UGCPlayerController_C 控制器实例
--- @param PetActor AActor 宠物Actor
function CF_FWDRPC.ClientHidePetPowerUI(self, PetActor)
    if self:HasAuthority() then
        return
    end
    if UGCEventSystem and UGCEventSystem.SendEvent then
        pcall(UGCEventSystem.SendEvent, UGCEventSystem, "HidePetPowerUIFromTrigger", PetActor)
    end
end

--- 客户端：进入宠物UI范围后显示名称、等级和可助力头顶UI。
--- @param self UGCPlayerController_C 控制器实例
--- @param PetActor AActor 宠物Actor
--- @param bIsWorking boolean 宠物是否正在打工
--- @param petName string 宠物名称
--- @return nil 无返回值
function CF_FWDRPC.ClientShowAllPetUIs(self, PetActor, bIsWorking, petName)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    local bOk, ErrorMessage = pcall(function()
        if self:HasAuthority() then
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
            if PetActor then
                local bAlreadyInUIRange = PetActor._bLocalPlayerInUIRange or false -- 记录本地玩家进入前是否已在UI范围。
                PetActor._bLocalPlayerInUIRange = true -- 标记本地玩家已进入该宠物UI范围。
                local cachedPetName = petName or "" -- 缓存到宠物Actor的名称文本。
                PetActor._CachedPetName = cachedPetName
                --[[ output log disabled ]]
                if not bAlreadyInUIRange then
                    --[[ output log disabled ]]
                    PetActor:EnsureHeadDisplayWidget()
                    PetActor:EnsurePetDisplayWidget()
                else
                    --[[ output log disabled ]]
                end
                if cachedPetName ~= "" then
                    --[[ output log disabled ]]
                    UGCEventSystem:SendEvent("PetNameUpdated", PetActor, cachedPetName)
                else
                    --[[ output log disabled ]]
                end
                if bIsWorking then
                    local localPC = UGCGameSystem.GetLocalPlayerController() -- 当前客户端的本地玩家控制器。
                    local hasBoosted = localPC and PowerCharmManager.HasBoosted(PetActor, localPC) or false -- 本地玩家是否已助力该宠物。
                    local canBoost = localPC and PowerCharmManager.CanBoost(PetActor, localPC) or false -- 本地玩家是否可助力该宠物。
                    -- 同步打工状态到客户端 Actor，供 PetPowerUI 业务判断
                    PetActor.IsWorking = true
                    --[[ output log disabled ]]



                    if not hasBoosted and canBoost then
                        PetActor._bPendingShowPowerUI = true
                        PetActor:EnsurePowerCharmWidget()
                        UGCEventSystem:SendEvent("ShowPetPowerUI", PetActor)
                        --[[ output log disabled ]]
                    else
                        -- 不满足业务条件时确保隐藏/卸载
                        UGCEventSystem:SendEvent("HidePetPowerUI", PetActor)
                        CF_FWDRPC.ClientClosePowerCharm(self)
                        --[[ output log disabled ]]
                    end
                else
                    PetActor.IsWorking = false
                    UGCEventSystem:SendEvent("HidePetPowerUI", PetActor)
                    CF_FWDRPC.ClientClosePowerCharm(self)
                    --[[ output log disabled ]]
                end
            else
                ugcprint("【CF_FWDRPC+ClientShowAllPetUIs】错误: PetActor无效，无法显示宠物头顶UI")
            end
        end
    end)
    ugcprint("【CF_FWDRPC+ClientShowAllPetUIs】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        --[[ output log disabled ]]
    else
        ugcprint("【CF_FWDRPC+ClientShowAllPetUIs】错误: " .. tostring(ErrorMessage))
    end
    --[[ output log disabled ]]
    return nil
end

--- 客户端：离开宠物UI范围后移除所有宠物头顶UI。
--- @param self UGCPlayerController_C 控制器实例
--- @param PetActor AActor 宠物Actor
--- @return nil 无返回值
function CF_FWDRPC.ClientHideAllPetUIs(self, PetActor)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    local bOk, ErrorMessage = pcall(function()
        if self:HasAuthority() then
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
            if PetActor then
                PetActor._bLocalPlayerInUIRange = false -- 标记本地玩家已离开该宠物UI范围。
                --[[ output log disabled ]]
                PetActor:RemoveHeadDisplayWidget()
                PetActor:RemovePetDisplayWidget()
                PetActor:RemovePowerCharmWidget()
                --[[ output log disabled ]]
            else
                ugcprint("【CF_FWDRPC+ClientHideAllPetUIs】错误: PetActor无效，无法隐藏宠物头顶UI")
            end
        end
    end)
    ugcprint("【CF_FWDRPC+ClientHideAllPetUIs】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        --[[ output log disabled ]]
    else
        ugcprint("【CF_FWDRPC+ClientHideAllPetUIs】错误: " .. tostring(ErrorMessage))
    end
    --[[ output log disabled ]]
    return nil
end

--- 客户端：收到宠物结束打工通知后仅隐藏助力头顶UI。
--- @param self UGCPlayerController_C 控制器实例
--- @param PetActor AActor 宠物Actor
--- @return nil 无返回值
function CF_FWDRPC.ClientNotifyWorkEnd(self, PetActor)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    local bOk, ErrorMessage = pcall(function()
        if self:HasAuthority() then
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
            if PetActor then
                PetActor.IsWorking = false
                PetActor._bPendingShowPowerUI = nil
                UGCEventSystem:SendEvent("HidePetPowerUI", PetActor)
                if PetActor.RemovePowerCharmWidget then
                    PetActor:RemovePowerCharmWidget()
                end
                -- 打工结束同步移除头顶打工进度条：观战/旁观的客户端只收到本通知，
                -- 若只置 IsWorking 不删控件，进度条会一直留在宠物头顶。
                if PetActor.RemoveWorkPercentWidget then
                    PetActor:RemoveWorkPercentWidget()
                end
                --[[ output log disabled ]]
            else
                ugcprint("【CF_FWDRPC+ClientNotifyWorkEnd】错误: PetActor无效，无法隐藏助力UI")
            end
        end
    end)
    ugcprint("【CF_FWDRPC+ClientNotifyWorkEnd】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        --[[ output log disabled ]]
    else
        ugcprint("【CF_FWDRPC+ClientNotifyWorkEnd】错误: " .. tostring(ErrorMessage))
    end
    --[[ output log disabled ]]
    return nil
end

--- 客户端：宠物因状态归零停止打工时显示提示。
--- @param self UGCPlayerController_C 宠物主人控制器
--- @param PetName string 宠物名称
function CF_FWDRPC.ClientShowStopWorkUI(self, PetName)
    if not self or self:HasAuthority() then
        return nil
    end
    local petName = tostring(PetName or "宠物")
    if petName == "" then
        petName = "宠物"
    end
    local tipText = petName .. "状态极差，停止打工"
    local loadOk, uiOrError = pcall(function()
        return UIUtils:LoadUI(self, "StopWorkUI", "Asset/Blueprint/Prefabs/UI/StopWorkUI.StopWorkUI_C", 100000)
    end)
    if not loadOk then
        ugcprint("【CF_FWDRPC+ClientShowStopWorkUI】错误: 加载UI失败, error=" .. tostring(uiOrError))
        return nil
    end
    if not uiOrError then
        ugcprint("【CF_FWDRPC+ClientShowStopWorkUI】错误: UI实例为空")
        return nil
    end
    local initOk, initError = pcall(function()
        uiOrError:InitUI(tipText)
    end)
    ugcprint("【CF_FWDRPC+ClientShowStopWorkUI】显示停止打工提示: text=" .. tipText .. ", loadOk=" .. tostring(loadOk) .. ", initOk=" .. tostring(initOk) .. ", error=" .. tostring(initError))
    return nil
end

--- 客户端：播放护理动作（Feed 用 WSDH，Clean 用 DDDZ，均为 CH_Base_SK 骨架的 AnimSequence）。
--- 服务端在喂食/清洁护理成功后通过FWDRPC调用此函数；客户端负责朝向、手部粒子与单节点动画播放。
--- @param self UGCPlayerController_C 控制器实例
--- @param PetActor AActor 宠物Actor（保留参数，实际动画在玩家角色上播放）
--- @param CareType string 护理类型：Feed/Clean
function CF_FWDRPC.ClientPlayFeedAnimation(self, PetActor, CareType)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if self:HasAuthority() then
        --[[ output log disabled ]]
        return
    end
    local bOk, ErrorMessage = pcall(function()
        local careType = tostring(CareType or "Feed")
        if careType == "Feed" then
            self._ActiveCarePetActor = PetActor
        end
        ugcprint("【CF_FWDRPC+ClientPlayFeedAnimation】收到护理动画RPC, CareType=" .. tostring(CareType) .. ", PetActor=" .. tostring(PetActor))
        -- 获取本地玩家角色
        local PlayerPawn = UGCPlayerControllerSystem.GetPlayerCharacter(self)
        if not PlayerPawn then
            PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
        end
        --[[ output log disabled ]]
        if not PlayerPawn then
            ugcprint("【CF_FWDRPC+ClientPlayFeedAnimation】错误: 无法获取玩家角色")
            return
        end
        RestoreAreaCarePlayerRotation(self, PlayerPawn, "ClientPlayFeedAnimation.BeforeDelay")
        if careType == "Feed" or careType == "Clean" then
            FacePlayerAndCarePetClient(PlayerPawn, PetActor)
        end
        ScheduleClientCareAfterFacing(self, function()
            RestoreAreaCarePlayerRotation(self, PlayerPawn, "ClientPlayFeedAnimation.BeforePlay")
            FacePlayerAndCarePetClient(PlayerPawn, PetActor)
            if careType == "Feed" then
                SpawnClientFeedEffectBetweenPlayerAndPet(self, PlayerPawn, PetActor)
            end
            -- 获取玩家角色的骨骼网格组件
            local SkeletalMesh = PlayerPawn.Mesh or PlayerPawn.SkeletalMesh
            if not SkeletalMesh then
                ugcprint("【CF_FWDRPC+ClientPlayFeedAnimation】错误: 玩家角色没有SkeletalMesh/Mesh组件")
                return
            end
            -- 🔴 必须先切到 AnimationSingleNode 再播：
            -- 玩家网格默认是 AnimationBlueprint 模式，此模式下 PlayAnimation 内部的 Play()
            -- 只会打印 “Currently in Animation Blueprint mode” 然后直接返回，动画不播。
            -- 这里只切动画模式（引擎会自行管理实例），停止护理时再用 RestorePlayerAnimationMode
            -- 切回蓝图模式；绝不调用 Stop()/SetAnimInstanceClass() 去重建玩家动画实例。
            local careAnimationPath = careType == "Clean"
                and 'Asset/Blueprint/PwanDH/DDDZ.DDDZ'
                or 'Asset/Blueprint/PwanDH/WSDH.WSDH'
            local AnimPath = UGCGameSystem.GetUGCResourcesFullPath(careAnimationPath)
            local AnimAsset = UGCObjectUtility.LoadObject(AnimPath)
            if not AnimAsset then
                ugcprint("【CF_FWDRPC+ClientPlayFeedAnimation】错误: 无法加载护理动画资源, CareType=" .. careType .. ", path=" .. tostring(AnimPath))
                return
            end
            -- 只记录「首次」的真实动画模式：护理可能连续触发多次，第二次读到的已经是
            -- 我们切过去的 SingleNode，若把它当成原始模式，收尾时就永远回不到动画蓝图。
            local modeOk, currentMode = pcall(function() return SkeletalMesh:GetAnimationMode() end)
            if not modeOk then
                currentMode = nil
            end
            local originalMode = self._FeedAnimationOriginalMode
            if originalMode == nil then
                originalMode = currentMode
                if originalMode == nil then
                    originalMode = PLAYER_ANIM_MODE_BLUEPRINT
                end
                self._FeedAnimationOriginalMode = originalMode
            end
            if self._FeedAnimationOriginalAnimClass == nil then
                pcall(function()
                    self._FeedAnimationOriginalAnimClass = SkeletalMesh.AnimClass
                end)
            end
            local playOk, playError = pcall(function()
                if currentMode ~= PLAYER_ANIM_MODE_SINGLE_NODE then
                    SkeletalMesh:SetAnimationMode(PLAYER_ANIM_MODE_SINGLE_NODE)
                end
                SkeletalMesh:PlayAnimation(AnimAsset, false)
            end)
            ugcprint("【CF_FWDRPC+ClientPlayFeedAnimation】玩家护理动画播放: CareType=" .. careType
                .. ", currentMode=" .. tostring(currentMode) .. ", originalMode=" .. tostring(originalMode)
                .. ", animAsset=" .. tostring(AnimAsset)
                .. ", playOk=" .. tostring(playOk) .. ", error=" .. tostring(playError))
            RestoreAreaCarePlayerRotation(self, PlayerPawn, "ClientPlayFeedAnimation.AfterPlay")
        end)
        --[[ output log disabled ]]
    end)
    if not bOk then
        ugcprint("【CF_FWDRPC+ClientPlayFeedAnimation】错误: " .. tostring(ErrorMessage))
    end
    --[[ output log disabled ]]
end

--- 客户端：结束护理（恢复移动输入、移动组件与动画蓝图状态，并清理护理粒子）
--- 服务端在停止喂食/清洁护理时通过FWDRPC调用此函数
--- @param self UGCPlayerController_C 控制器实例
--- @param PetActor AActor 宠物Actor（保留参数，实际动画在玩家角色上停止）
function CF_FWDRPC.ClientStopFeedAnimation(self, PetActor)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if self:HasAuthority() then
        --[[ output log disabled ]]
        return
    end
    DestroyClientFeedEffectActor(self)
    local activeCarePetActor = PetActor or self._ActiveCarePetActor or self._AreaCarePetActor or self._currentPetActor
    if activeCarePetActor and activeCarePetActor.StopCareParticleEffect then
        pcall(function() activeCarePetActor:StopCareParticleEffect() end)
    end
    self._ActiveCarePetActor = nil
    local bOk, ErrorMessage = pcall(function()
        -- 获取本地玩家角色
        local PlayerPawn = UGCPlayerControllerSystem.GetPlayerCharacter(self)
        if not PlayerPawn then
            PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
        end
        --[[ output log disabled ]]
        self:SetIgnoreMoveInput(false)
        --[[ output log disabled ]]
        if PlayerPawn and PlayerPawn.CharacterMovement then
            --[[ output log disabled ]]
            PlayerPawn.CharacterMovement:SetMovementMode(1)
            --[[ output log disabled ]]
        elseif PlayerPawn then
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
        if not PlayerPawn then
            ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】错误: 无法获取玩家角色")
            return
        end
        -- 获取玩家角色的骨骼网格组件
        local SkeletalMesh = PlayerPawn.Mesh
        if not SkeletalMesh then
            SkeletalMesh = PlayerPawn.SkeletalMesh
        end
        if not SkeletalMesh then
            ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】错误: 玩家角色没有SkeletalMesh/Mesh组件")
            return
        end
        -- 护理结束：把动画模式切回播放前的模式（正常是动画蓝图 0），并校验动画实例。
        -- 🔴 不调用 Stop()、也不调用 SetAnimInstanceClass() 重建实例，
        -- 否则玩家动画蓝图的整棵子实例树可能回不来。
        local animationRestoreOk = RestorePlayerAnimationMode(self, PlayerPawn, "ClientStopFeedAnimation",
            self._FeedAnimationOriginalMode, self._FeedAnimationOriginalAnimClass)
        if not animationRestoreOk then
            ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】错误: 玩家动画状态恢复失败，若模型不动需重进对局")
        end
        self._FeedAnimationOriginalMode = nil
        self._FeedAnimationOriginalAnimClass = nil
        RestoreAreaCarePlayerRotation(self, PlayerPawn, "ClientStopFeedAnimation")
        self._AreaCareLockedPlayerRotation = nil
        if PetActor and PetActor.StopWorkAnimation then
            pcall(function() PetActor:StopWorkAnimation() end)
        end
        --[[ output log disabled ]]
    end)
    if not bOk then
        ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】错误: " .. tostring(ErrorMessage))
    end
    --[[ output log disabled ]]
end

--- 客户端：播放宠物护理动作（喂食/清洁时播放一次）
--- 服务端在喂食/清洁护理成功后通过FWDRPC调用此函数
--- @param self UGCPlayerController_C 控制器实例
--- @param PetActor AActor 宠物Actor，在其骨骼网格上播放护理动作
--- @param CareType string 护理类型：Feed/Clean
--- @param PetPath string 宠物蓝图路径（用于客户端无法读取 GetClass 时识别动画）
function CF_FWDRPC.ClientPlayPetWorkAnimation(self, PetActor, CareType, PetPath)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if self:HasAuthority() then
        --[[ output log disabled ]]
        return
    end
    local bOk, ErrorMessage = pcall(function()
        if not PetActor then
            ugcprint("【CF_FWDRPC+ClientPlayPetWorkAnimation】错误: PetActor为空")
            return
        end
        if PetPath and tostring(PetPath) ~= "" then
            pcall(function() PetActor.PetPath = PetPath end)
        end
        local careType = tostring(CareType or "Feed")
        self._ActiveCarePetActor = PetActor -- 记录本次护理宠物，停止 RPC 缺少 Actor 时用于兜底销毁粒子
        local PlayerPawn = UGCPlayerControllerSystem.GetPlayerCharacter(self)
        if not PlayerPawn then
            PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
        end
        if careType == "Feed" or careType == "Clean" then
            FacePlayerAndCarePetClient(PlayerPawn, PetActor)
        end
        ScheduleClientCareAfterFacing(self, function()
            FacePlayerAndCarePetClient(PlayerPawn, PetActor)
            if careType == "Feed" then
                local soundPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/WwiseEvent/dogjiaochuan.dogjiaochuan')
                local soundEvent = soundPath and UGCObjectUtility.LoadObject(soundPath) or nil
                if soundEvent then
                    pcall(function() UGCSoundManagerSystem.PlaySoundAttachActor(soundEvent, PetActor, true) end)
                end
            end
            ugcprint("【CF_FWDRPC+ClientPlayPetWorkAnimation】收到宠物护理动画RPC, CareType=" .. careType .. ", PetPath=" .. tostring(PetPath) .. ", PetActor=" .. tostring(PetActor))
            if careType ~= "Feed" and PetActor.SetCareParticleEffect then
                local particleOk, particleResult = pcall(function()
                    return PetActor:SetCareParticleEffect(careType)
                end)
                ugcprint("【CF_FWDRPC+ClientPlayPetWorkAnimation】护理粒子切换, CareType=" .. careType .. ", ok=" .. tostring(particleOk) .. ", result=" .. tostring(particleResult))
            end
            local playOk, playResult = false, nil
            if PetActor.PlayCareAnimation then
                playOk, playResult = PetActor:PlayCareAnimation(careType, PetPath)
            elseif PetActor.PlayWorkAnimation then
                playOk, playResult = PetActor:PlayWorkAnimation()
            else
                local CritTag = UGCGameplayTagSystem.RequestGameplayTag("GenericCharacterAnim.ExtendAnim")
                if CritTag then
                    playOk, playResult = pcall(function()
                        return UGCGenericCharacterSystem.PlayAnimMontageByTag(PetActor, CritTag, 2)
                    end)
                end
            end
            if not playOk then
                ugcprint("【CF_FWDRPC+ClientPlayPetWorkAnimation】错误: 宠物打工动画播放失败, result=" .. tostring(playResult))
            else
                ugcprint("【CF_FWDRPC+ClientPlayPetWorkAnimation】宠物护理动画播放成功, CareType=" .. careType .. ", result=" .. tostring(playResult))
            end
        end)
    end)
    if not bOk then
        ugcprint("【CF_FWDRPC+ClientPlayPetWorkAnimation】错误: " .. tostring(ErrorMessage))
    end
    --[[ output log disabled ]]
end

--- 客户端：弹出等级不足或通用提示 UI，在短延迟后自动销毁
--- @param self UGCPlayerController_C 控制器实例
--- @param num number 提示类型，1 表示等级不足 UI，其他值表示通用提示 UI
function CF_FWDRPC.ClientDengjibuzou(self, num)
    --[[ output log disabled ]]
    if self:HasAuthority() == true then
        --[[ output log disabled ]]
        return
    end
    local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
    local PetStateUIClass = nil
    if num == 1 then
        PetStateUIClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/dengjibuzou.dengjibuzou_C'))
    else
        PetStateUIClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/yi.yi_C'))
    end
    if not PetStateUIClass then
        ugcprint("【CF_FWDRPC+ClientDengjibuzou】错误: 无法加载UI类")
        return
    end
    local PetStateUI = UserWidget.NewWidgetObjectBP(PlayerController, PetStateUIClass)
    if not PetStateUI then
        ugcprint("【CF_FWDRPC+ClientDengjibuzou】错误: 无法创建UI实例")
        return
    end
    PetStateUI:AddToViewport(10001)
    local OBTimerDelegate = ObjectExtend.CreateDelegate(self, function()
        UGCWidgetManagerSystem.HideWidget(PetStateUI)
        UGCWidgetManagerSystem.DestroyWidget(PetStateUI)
    end)
    KismetSystemLibrary.K2_SetTimerDelegateForLua(OBTimerDelegate, self, 2, false)
    --[[ output log disabled ]]
end

--- 客户端跳楼机附着失败时恢复玩家输入、移动和碰撞
--- @param Controller UGCPlayerController_C 玩家控制器
--- @param Pawn APawn 本地玩家 Pawn
--- @return boolean 是否恢复成功
local function RestoreDropTowerClientPawnAfterAttachFailure(Controller, Pawn)
    ugcprint("【CF_FWDRPC+RestoreDropTowerClientPawnAfterAttachFailure】=== 开始[恢复附着失败的本地玩家] ===")
    ugcprint(string.format("【CF_FWDRPC+RestoreDropTowerClientPawnAfterAttachFailure】数据: Controller=%s Pawn=%s", tostring(Controller), tostring(Pawn)))
    local restoreOk, restoreError = pcall(function() -- 恢复玩家状态的执行结果与错误信息
        Controller:ResetIgnoreLookInput()
        Controller:SetIgnoreMoveInput(false)
        Pawn:K2_DetachFromActor(1, 1, 1)
        RidePetSelector.RestorePawnScale(Pawn) -- 附着失败回滚时同样还原体型
        if Pawn.CharacterMovement then
            ugcprint("【CF_FWDRPC+RestoreDropTowerClientPawnAfterAttachFailure】分支: 恢复本地Pawn移动组件")
            Pawn.CharacterMovement:SetMovementMode(1)
            Pawn.CharacterMovement.GravityScale = 1
            Pawn.CharacterMovement.bOrientRotationToMovement = false
            Pawn.CharacterMovement.bUseControllerDesiredRotation = true
            if Pawn.bUseControllerRotationYaw ~= nil then
                Pawn.bUseControllerRotationYaw = false
            end
        else
            ugcprint("【CF_FWDRPC+RestoreDropTowerClientPawnAfterAttachFailure】分支: 本地Pawn无CharacterMovement，跳过移动组件恢复")
        end
        Pawn:SetActorEnableCollision(true)
    end)
    if restoreOk then
        ugcprint("【CF_FWDRPC+RestoreDropTowerClientPawnAfterAttachFailure】分支: 玩家输入、移动和碰撞恢复成功")
        ugcprint("【CF_FWDRPC+RestoreDropTowerClientPawnAfterAttachFailure】=== [恢复附着失败的本地玩家]完毕：成功 ===")
    else
        ugcprint("【CF_FWDRPC+RestoreDropTowerClientPawnAfterAttachFailure】错误: " .. tostring(restoreError))
        ugcprint("【CF_FWDRPC+RestoreDropTowerClientPawnAfterAttachFailure】=== [恢复附着失败的本地玩家]完毕：失败 ===")
    end
    return restoreOk
end

--- 客户端跳楼机宠物附着失败时恢复宠物移动和碰撞
--- @param PetActor AActor 宠物 Actor
--- @return boolean 是否恢复成功
local function RestoreDropTowerClientPetAfterAttachFailure(PetActor)
    ugcprint("【CF_FWDRPC+RestoreDropTowerClientPetAfterAttachFailure】=== 开始[恢复附着失败的客户端宠物] ===")
    ugcprint("【CF_FWDRPC+RestoreDropTowerClientPetAfterAttachFailure】数据: PetActor=" .. tostring(PetActor))
    local restoreOk, restoreError = pcall(function() -- 恢复宠物状态的执行结果与错误信息
        PetActor:K2_DetachFromActor(1, 1, 1)
        RidePetSelector.RestorePetScale(PetActor) -- 附着失败回滚时同样还原宠物体型
        if PetActor.CharacterMovement then
            ugcprint("【CF_FWDRPC+RestoreDropTowerClientPetAfterAttachFailure】分支: 恢复宠物CharacterMovement")
            PetActor.CharacterMovement:SetMovementMode(1)
            PetActor.CharacterMovement.GravityScale = 1
            PetActor.CharacterMovement.bOrientRotationToMovement = true
        else
            ugcprint("【CF_FWDRPC+RestoreDropTowerClientPetAfterAttachFailure】分支: 宠物无CharacterMovement，跳过移动组件恢复")
        end
        PetActor:SetActorEnableCollision(true)
    end)
    if restoreOk then
        ugcprint("【CF_FWDRPC+RestoreDropTowerClientPetAfterAttachFailure】分支: 宠物移动和碰撞恢复成功")
        ugcprint("【CF_FWDRPC+RestoreDropTowerClientPetAfterAttachFailure】=== [恢复附着失败的客户端宠物]完毕：成功 ===")
    else
        ugcprint("【CF_FWDRPC+RestoreDropTowerClientPetAfterAttachFailure】错误: " .. tostring(restoreError))
        ugcprint("【CF_FWDRPC+RestoreDropTowerClientPetAfterAttachFailure】=== [恢复附着失败的客户端宠物]完毕：失败 ===")
    end
    return restoreOk
end

--- 客户端将本地玩家显式附着到跳楼机，补偿本地玩家未及时应用自动附着复制的情况
--- @param self UGCPlayerController_C 玩家控制器
--- @param DropTowerActor AActor 跳楼机 Actor
--- @param seatIndex number 座椅序号
--- @param worldX number 座椅世界坐标 X
--- @param worldY number 座椅世界坐标 Y
--- @param worldZ number 座椅世界坐标 Z
--- @param pitch number 座椅世界旋转 Pitch
--- @param yaw number 座椅世界旋转 Yaw
--- @param roll number 座椅世界旋转 Roll
--- @return nil 无返回值
function CF_FWDRPC.ClientAttachDropTowerPawn(self, DropTowerActor, seatIndex, worldX, worldY, worldZ, pitch, yaw, roll)
    --[[ output log disabled ]]
    --[[ output log disabled ]]


    if self:HasAuthority() then
        --[[ output log disabled ]]
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】=== [客户端附着玩家到跳楼机]完毕：失败-非客户端 ===")
        return nil
    else
        --[[ output log disabled ]]
    end
    if not DropTowerActor or not seatIndex or worldX == nil or worldY == nil or worldZ == nil then
        ugcprint(string.format("【CF_FWDRPC+ClientAttachDropTowerPawn】错误: 参数不足 DropTowerActor=%s seatIndex=%s worldX=%s worldY=%s worldZ=%s",
            tostring(DropTowerActor), tostring(seatIndex), tostring(worldX), tostring(worldY), tostring(worldZ)))
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】=== [客户端附着玩家到跳楼机]完毕：失败-参数不足 ===")
        return nil
    else
        --[[ output log disabled ]]
    end

    local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(self) -- 当前客户端需要附着到跳楼机的本地玩家 Pawn
    if not Pawn then
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】错误: 本地Pawn为空")
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】=== [客户端附着玩家到跳楼机]完毕：失败-Pawn为空 ===")
        return nil
    else
        --[[ output log disabled ]]
    end

    local worldLoc = { X = worldX, Y = worldY, Z = worldZ } -- 服务端下发的座椅世界坐标
    local worldRot = { Pitch = pitch or 0, Yaw = yaw or 0, Roll = roll or 0 } -- 服务端下发的座椅世界旋转
    local attachOk, attachError = pcall(function() -- 客户端本地附着执行结果与错误信息
        self:ResetIgnoreLookInput()
        --[[ output log disabled ]]
        self:SetIgnoreMoveInput(true)
        --[[ output log disabled ]]
        if Pawn.CharacterMovement then
            --[[ output log disabled ]]
            Pawn.CharacterMovement:SetMovementMode(0)
            Pawn.CharacterMovement.GravityScale = 0
            Pawn.CharacterMovement.bOrientRotationToMovement = false
        else
            --[[ output log disabled ]]
        end
        Pawn:SetActorEnableCollision(false)
        Pawn:K2_DetachFromActor(1, 1, 1)
        Pawn:K2_SetActorLocation(worldLoc, false, nil, true)
        Pawn:K2_SetActorRotation(worldRot, true)
        Pawn:K2_AttachToActor(DropTowerActor, nil, 1, 1, 1, true)
    end)
    if not attachOk then
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】错误: " .. tostring(attachError))
        RestoreDropTowerClientPawnAfterAttachFailure(self, Pawn)
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】=== [客户端附着玩家到跳楼机]完毕：失败-pcall异常 ===")
        return nil
    else
        --[[ output log disabled ]]
    end

    local parentQueryOk, attachParentOrError = pcall(function() -- 客户端附着父级回读结果与父级/错误信息
        return Pawn:GetAttachParentActor()
    end)
    if not parentQueryOk then
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】错误: 查询客户端附着父级失败 ErrorMessage=" .. tostring(attachParentOrError))
        RestoreDropTowerClientPawnAfterAttachFailure(self, Pawn)
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】=== [客户端附着玩家到跳楼机]完毕：失败-父级查询异常 ===")
    elseif attachParentOrError == DropTowerActor then
        DropTowerActor._ClientAttachedPawn = Pawn
        DropTowerActor._ClientAttachedSeatIndex = seatIndex
        DropTowerActor._ClientSeatSyncActive = true
        self._DropTowerActor = DropTowerActor
        --[[ output log disabled ]]
        ugcprint(string.format("【CF_FWDRPC+ClientAttachDropTowerPawn】分支: 客户端真实附着父级验证成功 AttachParent=%s seatIndex=%s", tostring(attachParentOrError), tostring(seatIndex)))
        --[[ output log disabled ]]
    else
        ugcprint(string.format("【CF_FWDRPC+ClientAttachDropTowerPawn】错误: 客户端附着父级不一致 AttachParent=%s ExpectedParent=%s", tostring(attachParentOrError), tostring(DropTowerActor)))
        RestoreDropTowerClientPawnAfterAttachFailure(self, Pawn)
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】=== [客户端附着玩家到跳楼机]完毕：失败-父级不一致 ===")
    end
    return nil
end

--- 客户端将宠物显式附着到跳楼机并启用逐帧座位同步
--- @param self UGCPlayerController_C 玩家控制器
--- @param DropTowerActor AActor 跳楼机 Actor
--- @param PetActor AActor 宠物 Actor
--- @param seatIndex number 宠物对应的玩家座椅序号
--- @param worldX number 宠物世界坐标 X
--- @param worldY number 宠物世界坐标 Y
--- @param worldZ number 宠物世界坐标 Z
--- @param pitch number 宠物世界旋转 Pitch
--- @param yaw number 宠物世界旋转 Yaw
--- @param roll number 宠物世界旋转 Roll
--- @return nil 无返回值
function CF_FWDRPC.ClientAttachDropTowerPet(self, DropTowerActor, PetActor, seatIndex, worldX, worldY, worldZ, pitch, yaw, roll)
    --[[ output log disabled ]]
    --[[ output log disabled ]]


    if self:HasAuthority() then
        --[[ output log disabled ]]
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】=== [客户端附着宠物到跳楼机]完毕：失败-非客户端 ===")
        return nil
    else
        --[[ output log disabled ]]
    end
    if not DropTowerActor or not PetActor or not seatIndex or worldX == nil or worldY == nil or worldZ == nil then
        ugcprint(string.format("【CF_FWDRPC+ClientAttachDropTowerPet】错误: 参数不足 DropTowerActor=%s PetActor=%s seatIndex=%s worldX=%s worldY=%s worldZ=%s",
            tostring(DropTowerActor), tostring(PetActor), tostring(seatIndex), tostring(worldX), tostring(worldY), tostring(worldZ)))
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】=== [客户端附着宠物到跳楼机]完毕：失败-参数不足 ===")
        return nil
    else
        --[[ output log disabled ]]
    end

    local petWorldLoc = { X = worldX, Y = worldY, Z = worldZ } -- 服务端下发的宠物世界坐标
    local petWorldRot = { Pitch = pitch or 0, Yaw = yaw or 0, Roll = roll or 0 } -- 服务端下发的宠物世界旋转
    local attachOk, attachError = pcall(function() -- 客户端宠物附着执行结果与错误信息
        PetActor:K2_DetachFromActor(1, 1, 1)
        PetActor:SetActorEnableCollision(false)
        if PetActor.CharacterMovement then
            --[[ output log disabled ]]
            PetActor.CharacterMovement:SetMovementMode(0)
            PetActor.CharacterMovement.GravityScale = 0
            PetActor.CharacterMovement.bOrientRotationToMovement = false
        else
            --[[ output log disabled ]]
        end
        PetActor:K2_SetActorLocation(petWorldLoc, false, nil, true)
        PetActor:K2_SetActorRotation(petWorldRot, true)
        PetActor:K2_AttachToActor(DropTowerActor, nil, 1, 1, 1, true)
    end)
    if not attachOk then
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】错误: " .. tostring(attachError))
        RestoreDropTowerClientPetAfterAttachFailure(PetActor)
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】=== [客户端附着宠物到跳楼机]完毕：失败-pcall异常 ===")
        return nil
    else
        --[[ output log disabled ]]
    end

    local parentQueryOk, attachParentOrError = pcall(function() -- 客户端宠物附着父级回读结果与父级/错误信息
        return PetActor:GetAttachParentActor()
    end)
    if not parentQueryOk then
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】错误: 查询宠物附着父级失败 ErrorMessage=" .. tostring(attachParentOrError))
        RestoreDropTowerClientPetAfterAttachFailure(PetActor)
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】=== [客户端附着宠物到跳楼机]完毕：失败-父级查询异常 ===")
    elseif attachParentOrError == DropTowerActor then
        DropTowerActor._ClientAttachedPet = PetActor
        DropTowerActor._ClientPetBaseWorldLoc = petWorldLoc
        DropTowerActor._ClientPetWorldRot = petWorldRot
        DropTowerActor._ClientPetSeatSyncActive = true
        self._DropTowerActor = DropTowerActor
        --[[ output log disabled ]]
        ugcprint(string.format("【CF_FWDRPC+ClientAttachDropTowerPet】分支: 客户端宠物真实附着父级验证成功 AttachParent=%s seatIndex=%s", tostring(attachParentOrError), tostring(seatIndex)))
        --[[ output log disabled ]]
    else
        ugcprint(string.format("【CF_FWDRPC+ClientAttachDropTowerPet】错误: 宠物附着父级不一致 AttachParent=%s ExpectedParent=%s", tostring(attachParentOrError), tostring(DropTowerActor)))
        RestoreDropTowerClientPetAfterAttachFailure(PetActor)
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】=== [客户端附着宠物到跳楼机]完毕：失败-父级不一致 ===")
    end
    return nil
end

--- 客户端显式附着本地玩家到木马，并启用木马本地位置兜底同步。
function CF_FWDRPC.ClientAttachMumaPawn(self, MumaActor, HorseActor, worldX, worldY, worldZ, pitch, yaw, roll)
    if self:HasAuthority() or not MumaActor or not HorseActor then
        return nil
    end
    local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
    if not Pawn then
        return nil
    end
    local WorldLoc = { X = worldX, Y = worldY, Z = worldZ }
    local WorldRot = { Pitch = pitch or 0, Yaw = yaw or 0, Roll = roll or 0 }
    local ok, err = pcall(function()
        self:ResetIgnoreLookInput()
        self:SetIgnoreMoveInput(true)
        if Pawn.CharacterMovement then
            Pawn.CharacterMovement:SetMovementMode(0)
            Pawn.CharacterMovement.GravityScale = 0
            Pawn.CharacterMovement.bOrientRotationToMovement = false
        end
        MumaActor._ClientFacingOldValues = {
            UseTurniinPlace = Pawn.UseTurniinPlace,
            bShouldDisableFaceRotation = Pawn.bShouldDisableFaceRotation,
            SmoothRotateMeshYawSpeed = Pawn.SmoothRotateMeshYawSpeed,
            bIsSkipCheckMeshRotate = Pawn.bIsSkipCheckMeshRotate,
        }
        if Pawn.UseTurniinPlace ~= nil then Pawn.UseTurniinPlace = false end
        if Pawn.bShouldDisableFaceRotation ~= nil then Pawn.bShouldDisableFaceRotation = true end
        if Pawn.SmoothRotateMeshYawSpeed ~= nil then Pawn.SmoothRotateMeshYawSpeed = 0 end
        if Pawn.bIsSkipCheckMeshRotate ~= nil then Pawn.bIsSkipCheckMeshRotate = true end
        Pawn:SetActorEnableCollision(false)
        Pawn:SetReplicateMovement(false)
        Pawn:K2_DetachFromActor(1, 1, 1)
        Pawn:K2_SetActorLocation(WorldLoc, false, nil, true)
        Pawn:K2_SetActorRotation(WorldRot, true)
        Pawn:K2_AttachToActor(HorseActor, nil, 2, 2, 1, true) -- ScaleRule=1(KeepWorld)：木马缩放不得写进人物 Actor
        Pawn:K2_SetActorRelativeLocation({ X = 0, Y = 0, Z = 250 }, false, nil, true)
        Pawn:K2_SetActorRelativeRotation({ Pitch = 0, Yaw = -90, Roll = 0 }, false, nil, true)
    end)
    if ok then
        self._MumaActor = MumaActor
        MumaActor._ClientAttachedPawn = Pawn
        MumaActor._ClientAttachedHorse = HorseActor
    else
        ugcprint("[CF_FWDRPC+ClientAttachMumaPawn] 客户端附着失败: " .. tostring(err))
    end
    return nil
end

--- 客户端解除本地玩家与木马的附着并恢复移动。
function CF_FWDRPC.ClientDetachMumaPawn(self, worldX, worldY, worldZ)
    if self:HasAuthority() then
        return nil
    end
    local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
    local MumaActor = self._MumaActor
    if Pawn then
        pcall(function()
            Pawn:K2_DetachFromActor(1, 1, 1)
            RidePetSelector.RestorePawnScale(Pawn) -- 下车还原人物体型，防止木马缩放累积放大
            Pawn:SetReplicateMovement(true)
            Pawn:SetActorEnableCollision(true)
            if Pawn.CharacterMovement then
                Pawn.CharacterMovement:SetMovementMode(1)
                Pawn.CharacterMovement.GravityScale = 1
                Pawn.CharacterMovement.bOrientRotationToMovement = false
                Pawn.CharacterMovement.bUseControllerDesiredRotation = true
                if Pawn.bUseControllerRotationYaw ~= nil then
                    Pawn.bUseControllerRotationYaw = false
                end
            end
            local old = MumaActor and MumaActor._ClientFacingOldValues
            if old then
                if old.UseTurniinPlace ~= nil then Pawn.UseTurniinPlace = old.UseTurniinPlace end
                if old.bShouldDisableFaceRotation ~= nil then Pawn.bShouldDisableFaceRotation = old.bShouldDisableFaceRotation end
                if old.SmoothRotateMeshYawSpeed ~= nil then Pawn.SmoothRotateMeshYawSpeed = old.SmoothRotateMeshYawSpeed end
                if old.bIsSkipCheckMeshRotate ~= nil then Pawn.bIsSkipCheckMeshRotate = old.bIsSkipCheckMeshRotate end
            end
            Pawn:K2_SetActorLocation({ X = worldX, Y = worldY, Z = worldZ }, false, nil, true)
            -- 恢复本地移动组件 Tick（骑乘期间被停用，必须在这里恢复，否则下车后无法移动）
            local tickRestoreOk = pcall(function()
                Pawn.CharacterMovement:SetComponentTickEnabled(true)
            end)
            if not tickRestoreOk then
                ugcprint("【CF_FWDRPC+ClientDetachMotianlunPawn】警告: 恢复本地移动组件Tick失败，将由摩天轮Tick兜底重试")
            end
        end)
    end
    self:SetIgnoreMoveInput(false)
    self:ResetIgnoreLookInput()
    -- 客户端同步分离宠物并恢复移动组件（骑乘期间被 ClientAttachMumaPet 冻结）
    local clientPet = MumaActor and MumaActor._ClientAttachedPet
    if clientPet then
        pcall(function()
            clientPet:K2_DetachFromActor(1, 1, 1)
            RidePetSelector.RestorePetScale(clientPet) -- 按体型权威值还原宠物缩放
            clientPet:SetReplicateMovement(true)
            clientPet:SetActorEnableCollision(true)
            local petMove = clientPet.CharacterMovement
            if petMove then
                petMove.GravityScale = 1
                petMove:SetMovementMode(1)
            end
        end)
    end
    if MumaActor then
        MumaActor._ClientAttachedPawn = nil
        MumaActor._ClientAttachedHorse = nil
        MumaActor._ClientAttachedPet = nil
        MumaActor._ClientFacingOldValues = nil
    end
    self._MumaActor = nil
    return nil
end

--- 客户端显式把本地玩家的宠物附着到木马座位，并冻结本地移动组件。
--- 与 ClientAttachDropTowerPet 同一套思路：木马原先只有玩家版附着 RPC，
--- 宠物在客户端只能靠 AttachmentReplication 兜底，本地 CharacterMovement 仍在 Tick，
--- 服务端座位锁定又以 20Hz 写入相对位姿，两端互相覆盖 → 宠物模型持续抖动。
--- @param self UGCPlayerController_C 玩家控制器
--- @param MumaActor AActor 木马 Actor
--- @param HorseActor AActor 目标木马（子 Actor）
--- @param PetActor AActor 宠物 Actor
--- @param relX number 相对木马位置 X
--- @param relY number 相对木马位置 Y
--- @param relZ number 相对木马位置 Z
--- @param pitch number 相对旋转 Pitch
--- @param yaw number 相对旋转 Yaw
--- @param roll number 相对旋转 Roll
--- @return nil 无返回值
function CF_FWDRPC.ClientAttachMumaPet(self, MumaActor, HorseActor, PetActor, relX, relY, relZ, pitch, yaw, roll)
    if self:HasAuthority() or not MumaActor or not HorseActor or not PetActor then
        return nil
    end
    local relLoc = { X = relX or 0, Y = relY or 0, Z = relZ or 0 }
    local relRot = { Pitch = pitch or 0, Yaw = yaw or 0, Roll = roll or 0 }
    local ok, err = pcall(function()
        PetActor:K2_DetachFromActor(1, 1, 1)
        PetActor:SetActorEnableCollision(false)
        PetActor:SetReplicateMovement(false)
        local moveComp = PetActor.CharacterMovement
        if moveComp then
            -- 本地移动组件不再按世界空间模拟，宠物只跟随木马父级变换
            moveComp:SetMovementMode(0)
            moveComp.GravityScale = 0
            moveComp.bOrientRotationToMovement = false
            if moveComp.StopMovementImmediately then
                moveComp:StopMovementImmediately()
            end
        end
        -- ScaleRule 与服务端 AttachPetToHorse 保持一致（1=KeepWorld，保持世界缩放），避免父级缩放写进宠物 Actor
        PetActor:K2_AttachToActor(HorseActor, nil, 2, 2, 1, true)
        PetActor:K2_SetActorRelativeLocation(relLoc, false, nil, true)
        PetActor:K2_SetActorRelativeRotation(relRot, false, nil, true)
    end)
    if ok then
        MumaActor._ClientAttachedPet = PetActor
    else
        ugcprint("[CF_FWDRPC+ClientAttachMumaPet] 客户端宠物附着失败: " .. tostring(err))
    end
    return nil
end

--- 客户端显式附着本地玩家到摩天轮轿厢，并启用摩天轮本地每帧锁位兜底。
--- 与木马 ClientAttachMumaPawn 同一套思路：服务端附着完成后立即在所属客户端建立同样的附着关系，
--- 避免客户端 Pawn 被本地角色移动组件带离轿厢后，在下一次 AttachmentReplication 到达时发生大跳变
--- （真机日志证据：骑乘期间 Pawn 附着复制约 12 次/秒重发，世界坐标单次跳变约 6000 单位）。
--- @param self UGCPlayerController_C 客户端玩家控制器
--- @param MotianlunActor AActor 摩天轮 Actor
--- @param CabinActor AActor 目标轿厢 Actor
--- @param relX number 相对轿厢位置 X（服务端与客户端共用同一常量）
--- @param relY number 相对轿厢位置 Y
--- @param relZ number 相对轿厢位置 Z
--- @param relPitch number 相对轿厢旋转 Pitch
--- @param relYaw number 相对轿厢旋转 Yaw
--- @param relRoll number 相对轿厢旋转 Roll
--- @return nil 无返回值
function CF_FWDRPC.ClientAttachMotianlunPawn(self, MotianlunActor, CabinActor, relX, relY, relZ, relPitch, relYaw, relRoll)
    if self:HasAuthority() then
        ugcprint("【CF_FWDRPC+ClientAttachMotianlunPawn】=== [客户端附着玩家到摩天轮]完毕：失败-非客户端 ===")
        return nil
    end
    if not MotianlunActor or not CabinActor or relX == nil or relY == nil or relZ == nil then
        ugcprint(string.format("【CF_FWDRPC+ClientAttachMotianlunPawn】错误: 参数不足 MotianlunActor=%s CabinActor=%s rel=(%s,%s,%s)",
            tostring(MotianlunActor), tostring(CabinActor), tostring(relX), tostring(relY), tostring(relZ)))
        ugcprint("【CF_FWDRPC+ClientAttachMotianlunPawn】=== [客户端附着玩家到摩天轮]完毕：失败-参数不足 ===")
        return nil
    end
    local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(self) -- 当前客户端本地玩家 Pawn
    if not Pawn then
        ugcprint("【CF_FWDRPC+ClientAttachMotianlunPawn】错误: 本地Pawn为空")
        ugcprint("【CF_FWDRPC+ClientAttachMotianlunPawn】=== [客户端附着玩家到摩天轮]完毕：失败-Pawn为空 ===")
        return nil
    end

    local seatRelativeLoc = { X = relX, Y = relY, Z = relZ } -- 本地锁位使用的相对位置
    local seatRelativeRot = { Pitch = relPitch or 0, Yaw = relYaw or 0, Roll = relRoll or 0 } -- 本地锁位使用的相对旋转
    ugcprint(string.format("【CF_FWDRPC+ClientAttachMotianlunPawn】入口: Pawn=%s Cabin=%s rel=(%.2f,%.2f,%.2f)",
        tostring(Pawn), tostring(CabinActor), relX, relY, relZ))

    local attachOk, attachError = pcall(function() -- 客户端本地附着执行结果与错误信息
        -- 仅锁定移动输入（视角锁由服务端 SetIgnoreLookInput 负责，客户端不再叠加计数，避免计数栈无法归零）
        self:SetIgnoreMoveInput(true)
        if Pawn.CharacterMovement then
            Pawn.CharacterMovement:SetMovementMode(0, 0)
            Pawn.CharacterMovement.GravityScale = 0
            Pawn.CharacterMovement.bOrientRotationToMovement = false
        end
        Pawn:SetActorEnableCollision(false)
        Pawn:SetReplicateMovement(false)
        Pawn:K2_DetachFromActor(1, 1, 1)
        Pawn:K2_AttachToActor(CabinActor, nil, 2, 2, 1, true) -- ScaleRule=1(KeepWorld)：轿厢缩放不得写进人物 Actor
        Pawn:K2_SetActorRelativeLocation(seatRelativeLoc, false, nil, true)
        Pawn:K2_SetActorRelativeRotation(seatRelativeRot, false, nil, true)
        -- 客户端本地锁位依赖摩天轮 ReceiveTick，这里确保本端 Tick 处于开启状态
        if MotianlunActor.SetActorTickEnabled then
            MotianlunActor:SetActorTickEnabled(true)
        end
    end)
    if not attachOk then
        ugcprint("【CF_FWDRPC+ClientAttachMotianlunPawn】错误: " .. tostring(attachError))
        ugcprint("【CF_FWDRPC+ClientAttachMotianlunPawn】=== [客户端附着玩家到摩天轮]完毕：失败-pcall异常 ===")
        return nil
    end

    local parentQueryOk, attachParentOrError = pcall(function() -- 客户端附着父级回读结果
        return Pawn:GetAttachParentActor()
    end)
    if not parentQueryOk then
        ugcprint("【CF_FWDRPC+ClientAttachMotianlunPawn】错误: 查询客户端附着父级失败 ErrorMessage=" .. tostring(attachParentOrError))
        ugcprint("【CF_FWDRPC+ClientAttachMotianlunPawn】=== [客户端附着玩家到摩天轮]完毕：失败-父级查询异常 ===")
        return nil
    end
    if attachParentOrError ~= CabinActor then
        ugcprint(string.format("【CF_FWDRPC+ClientAttachMotianlunPawn】错误: 客户端附着父级不一致 AttachParent=%s ExpectedParent=%s",
            tostring(attachParentOrError), tostring(CabinActor)))
        ugcprint("【CF_FWDRPC+ClientAttachMotianlunPawn】=== [客户端附着玩家到摩天轮]完毕：失败-父级不一致 ===")
        return nil
    end

    -- 真机 DS 日志实测：骑乘期间客户端持续上报 ServerMove（896 次），服务端据此判定
    -- LocDiff≈2550 并强制拉回本地 Pawn；这里停掉本地移动组件 Tick 从源头阻断。
    -- 单独 pcall 包裹：即使该接口不可用也不能影响上面的附着结果。
    if Pawn.CharacterMovement then
        local tickDisabled = false -- 本地移动组件 Tick 是否成功停用
        local tickOk, tickError = pcall(function()
            Pawn.CharacterMovement:SetComponentTickEnabled(false)
            tickDisabled = true
        end)
        MotianlunActor._ClientMovementTickDisableAttempted = true -- 标记本次骑乘已尝试过，避免摩天轮逐帧重复尝试
        if tickOk and tickDisabled then
            MotianlunActor._ClientMovementTickDisabledPawn = Pawn
            ugcprint("【CF_FWDRPC+ClientAttachMotianlunPawn】分支: 已停用本地移动组件Tick，阻断ServerMove上报")
        else
            ugcprint("【CF_FWDRPC+ClientAttachMotianlunPawn】警告: 停用本地移动组件Tick失败，退回逐帧锁位兜底 Error=" .. tostring(tickError))
        end
    end

    MotianlunActor._ClientAttachedPawn = Pawn
    MotianlunActor._ClientAttachedCabin = CabinActor
    MotianlunActor._ClientSeatRelativeLoc = seatRelativeLoc
    MotianlunActor._ClientSeatRelativeRot = seatRelativeRot
    self._MotianlunActor = MotianlunActor
    ugcprint(string.format("【CF_FWDRPC+ClientAttachMotianlunPawn】出口: 客户端本地附着成功 AttachParent=%s", tostring(attachParentOrError)))
    ugcprint("【CF_FWDRPC+ClientAttachMotianlunPawn】=== [客户端附着玩家到摩天轮]完毕：成功 ===")
    return nil
end

--- 客户端解除本地玩家与摩天轮的附着并恢复移动。
--- @param self UGCPlayerController_C 客户端玩家控制器
--- @param worldX number 下车世界坐标 X
--- @param worldY number 下车世界坐标 Y
--- @param worldZ number 下车世界坐标 Z
--- @return nil 无返回值
function CF_FWDRPC.ClientDetachMotianlunPawn(self, worldX, worldY, worldZ)
    if self:HasAuthority() then
        return nil
    end
    local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(self) -- 当前客户端本地玩家 Pawn
    local MotianlunActor = self._MotianlunActor -- 当前客户端缓存的摩天轮 Actor
    -- 先恢复本地移动组件 Tick：骑乘期间被停用，任何分支都不能把玩家留在无法移动的状态
    local tickRestoreOk = true -- 本地移动组件 Tick 是否恢复成功
    local tickWasDisabled = (MotianlunActor and MotianlunActor._ClientMovementTickDisabledPawn == Pawn) -- 骑乘期间是否确实停用过本地 Tick
    if tickWasDisabled and Pawn and Pawn.CharacterMovement then
        tickRestoreOk = pcall(function()
            Pawn.CharacterMovement:SetComponentTickEnabled(true)
        end)
        if not tickRestoreOk then
            ugcprint("【CF_FWDRPC+ClientDetachMotianlunPawn】警告: 恢复本地移动组件Tick失败，交由摩天轮Tick兜底重试")
        end
    end
    if worldX == nil or worldY == nil or worldZ == nil then
        ugcprint("【CF_FWDRPC+ClientDetachMotianlunPawn】错误: 下车坐标参数不足")
        ugcprint("【CF_FWDRPC+ClientDetachMotianlunPawn】=== [客户端解除摩天轮附着]完毕：失败-参数不足 ===")
        return nil
    end
    local detachSuccess = true -- 客户端本地分离是否成功（失败时仅记日志，仍继续清理缓存）
    if Pawn then
        local detachOk, detachError = pcall(function() -- 客户端本地分离执行结果与错误信息
            Pawn:K2_DetachFromActor(1, 1, 1)
            RidePetSelector.RestorePawnScale(Pawn) -- 下车还原人物体型，防止轿厢缩放累积放大
            Pawn:SetReplicateMovement(true)
            Pawn:SetActorEnableCollision(true)
            if Pawn.CharacterMovement then
                Pawn.CharacterMovement:SetMovementMode(1, 0)
                Pawn.CharacterMovement.GravityScale = 1
                Pawn.CharacterMovement.bOrientRotationToMovement = false
                Pawn.CharacterMovement.bUseControllerDesiredRotation = true
                if Pawn.bUseControllerRotationYaw ~= nil then
                    Pawn.bUseControllerRotationYaw = false
                end
            end
            Pawn:K2_SetActorLocation({ X = worldX, Y = worldY, Z = worldZ }, false, nil, true)
        end)
        if not detachOk then
            detachSuccess = false
            ugcprint("【CF_FWDRPC+ClientDetachMotianlunPawn】错误: " .. tostring(detachError))
            ugcprint("【CF_FWDRPC+ClientDetachMotianlunPawn】=== [客户端解除摩天轮附着]完毕：失败-pcall异常 ===")
        end
    else
        detachSuccess = false
        ugcprint("【CF_FWDRPC+ClientDetachMotianlunPawn】错误: 本地Pawn为空")
    end
    self:SetIgnoreMoveInput(false)
    if MotianlunActor then
        MotianlunActor._ClientAttachedPawn = nil
        MotianlunActor._ClientAttachedCabin = nil
        MotianlunActor._ClientSeatRelativeLoc = nil
        MotianlunActor._ClientSeatRelativeRot = nil
        if tickRestoreOk then
            MotianlunActor._ClientMovementTickDisabledPawn = nil
        else
            -- 恢复失败时保留引用，交给摩天轮每帧兜底继续恢复
            MotianlunActor._ClientMovementTickDisabledPawn = Pawn
        end
    end
    self._MotianlunActor = nil
    ugcprint("【CF_FWDRPC+ClientDetachMotianlunPawn】出口: 客户端本地附着已清理")
    ugcprint("【CF_FWDRPC+ClientDetachMotianlunPawn】=== [客户端解除摩天轮附着]完毕：" .. (detachSuccess and "成功" or "失败") .. " ===")
    return nil
end

--- 客户端解除本地玩家与跳楼机的附着并恢复移动
--- @param self UGCPlayerController_C 玩家控制器
--- @param worldX number 下车世界坐标 X
--- @param worldY number 下车世界坐标 Y
--- @param worldZ number 下车世界坐标 Z
--- @return nil 无返回值
function CF_FWDRPC.ClientDetachDropTowerPawn(self, worldX, worldY, worldZ)
    --[[ output log disabled ]]
    --[[ output log disabled ]]

    if self:HasAuthority() then
        --[[ output log disabled ]]
        ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】=== [客户端解除跳楼机附着]完毕：失败-非客户端 ===")
        return nil
    else
        --[[ output log disabled ]]
    end
    if worldX == nil or worldY == nil or worldZ == nil then
        ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】错误: 下车坐标参数不足")
        ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】=== [客户端解除跳楼机附着]完毕：失败-参数不足 ===")
        return nil
    else
        --[[ output log disabled ]]
    end

    local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(self) -- 当前客户端需要解除附着的本地玩家 Pawn
    if not Pawn then
        ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】错误: 本地Pawn为空")
        ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】=== [客户端解除跳楼机附着]完毕：失败-Pawn为空 ===")
        return nil
    else
        --[[ output log disabled ]]
    end

    local dismountLoc = { X = worldX, Y = worldY, Z = worldZ } -- 服务端下发的下车世界坐标
    local detachOk, detachError = pcall(function() -- 客户端本地分离执行结果与错误信息
        local DropTowerActor = self._DropTowerActor -- 当前客户端缓存的跳楼机 Actor
        if DropTowerActor then
            --[[ output log disabled ]]
            local ClientPetActor = DropTowerActor._ClientAttachedPet -- 当前客户端缓存的跳楼机宠物 Actor
            if ClientPetActor then
                --[[ output log disabled ]]
                ClientPetActor:K2_DetachFromActor(1, 1, 1)
                RidePetSelector.RestorePetScale(ClientPetActor) -- 按体型权威值还原宠物缩放
                if ClientPetActor.CharacterMovement then
                    --[[ output log disabled ]]
                    ClientPetActor.CharacterMovement:SetMovementMode(1)
                    ClientPetActor.CharacterMovement.GravityScale = 1
                    ClientPetActor.CharacterMovement.bOrientRotationToMovement = true
                else
                    --[[ output log disabled ]]
                end
                ClientPetActor:SetActorEnableCollision(true)
                ClientPetActor:K2_SetActorLocation(dismountLoc, false, nil, false)
            else
                --[[ output log disabled ]]
            end
            DropTowerActor._ClientSeatSyncActive = false
            DropTowerActor._ClientAttachedPawn = nil
            DropTowerActor._ClientAttachedSeatIndex = nil
            DropTowerActor._ClientPetSeatSyncActive = false
            DropTowerActor._ClientAttachedPet = nil
            DropTowerActor._ClientPetBaseWorldLoc = nil
            DropTowerActor._ClientPetWorldRot = nil
            self._DropTowerActor = nil
        else
            --[[ output log disabled ]]
        end
        self:ResetIgnoreLookInput()
        self:SetIgnoreMoveInput(false)
        Pawn:K2_DetachFromActor(1, 1, 1)
        RidePetSelector.RestorePawnScale(Pawn) -- 下车还原人物体型，防止设施缩放累积放大
        if Pawn.CharacterMovement then
            --[[ output log disabled ]]
            Pawn.CharacterMovement:SetMovementMode(1)
            Pawn.CharacterMovement.GravityScale = 1
            Pawn.CharacterMovement.bOrientRotationToMovement = false
            Pawn.CharacterMovement.bUseControllerDesiredRotation = true
            if Pawn.bUseControllerRotationYaw ~= nil then
                Pawn.bUseControllerRotationYaw = false
            end
        else
            --[[ output log disabled ]]
        end
        Pawn:SetActorEnableCollision(true)
        Pawn:K2_SetActorLocation(dismountLoc, false, nil, false)
    end)
    if detachOk then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    else
        ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】错误: " .. tostring(detachError))
        ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】=== [客户端解除跳楼机附着]完毕：失败-pcall异常 ===")
    end
    return nil
end
--- 客户端：显示宠物打工收益提示UI（在主界面OpenShop的TipsUI中展示）
--- 触发方式：WorkGold完成计算后通过KHDRPC在服务端调用此RPC
--- @param self UGCPlayerController_C 控制器实例
--- @param petName string 宠物名称
--- @param finalGold number 获得金币数
--- @param finalExp number 获得经验数
function CF_FWDRPC.ClientNotifyWorkReward(self, petName, finalGold, finalExp)
    if self:HasAuthority() then
        ugcprint("【CF_FWDRPC+ClientNotifyWorkReward】错误: 收益提示 RPC 在服务端执行，已拒绝, self=" .. tostring(self) .. ", HasAuthority=true")
        return
    end
    local message = "【" .. tostring(petName) .. "】完成一次打工，获得" .. tostring(finalGold) .. "金币，" .. tostring(finalExp) .. "经验" -- 本次打工收益提示文本。
    local queue = GetWorkRewardTipQueue(self) -- 当前客户端控制器的收益提示队列。
    table.insert(queue.Messages, message)
    ugcprint("【CF_FWDRPC+ClientNotifyWorkReward】入口: 收到打工收益提示, self=" .. tostring(self) .. ", HasAuthority=false, petName=" .. tostring(petName) .. ", finalGold=" .. tostring(finalGold) .. ", finalExp=" .. tostring(finalExp) .. ", pendingCount=" .. tostring(#queue.Messages) .. ", isShowing=" .. tostring(queue.IsShowing))
    if not queue.IsShowing then
        AdvanceWorkRewardTipQueue(self, queue)
    else
        ugcprint("【CF_FWDRPC+ClientNotifyWorkReward】分支: 当前已有提示展示，已加入队列等待, self=" .. tostring(self) .. ", pendingCount=" .. tostring(#queue.Messages))
    end
    ugcprint("【CF_FWDRPC+ClientNotifyWorkReward】出口: 收益提示已进入串行队列, self=" .. tostring(self) .. ", pendingCount=" .. tostring(#queue.Messages) .. ", isShowing=" .. tostring(queue.IsShowing))
end

--- 客户端接收服务端确认的排行榜称号资格。
--- @param self UGCPlayerController_C 客户端控制器实例。
--- @param IsEligible boolean 当前玩家是否为任一目标榜单第一名。
--- @return nil 无返回值。
function CF_FWDRPC.ClientSyncRankingTitleEligibility(self, IsEligible)
    local hasAuthority = self and self:HasAuthority() or false -- 当前 RPC 是否错误地在服务端执行。
    local isEligible = IsEligible == true -- 服务端下发的排行榜称号资格布尔值。
    ugcprint("【CF_FWDRPC+ClientSyncRankingTitleEligibility】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", IsEligible=" .. tostring(IsEligible))
    if hasAuthority then
        ugcprint("【CF_FWDRPC+ClientSyncRankingTitleEligibility】错误: 客户端 RPC 在服务端执行，拒绝写入, self=" .. tostring(self))
    else
        local syncOk, syncError = pcall(function() -- 客户端资格状态写入保护结果与错误信息。
            self._rankingTitleEligibilityConfirmed = true
            self._rankingTitleEligible = isEligible
        end)
        if syncOk then
            ugcprint("【CF_FWDRPC+ClientSyncRankingTitleEligibility】关键数据: Confirmed=true, Eligible=" .. tostring(isEligible))
        else
            ugcprint("【CF_FWDRPC+ClientSyncRankingTitleEligibility】错误: 客户端资格状态写入失败, Error=" .. tostring(syncError))
        end
    end
    ugcprint("【CF_FWDRPC+ClientSyncRankingTitleEligibility】出口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", Eligible=" .. tostring(isEligible))
    return nil
end

-- 商城购买获得弹窗：独立实例使用邮箱官方 Mail_ItemGet 控件，不占用 Mail_BP 的 _itemGetPopup，也不依赖打开邮箱。
local SHOP_RECEIPT_WIDGET_CLASS_PATH = "ExtendResource/Mail/OfficialPackage/Asset/Mail/Arts_UI/UIBP/Mail_ItemGet_UIBP.Mail_ItemGet_UIBP_C"
local SHOP_RECEIPT_WIDGET_Z_ORDER = 1500 -- 需盖住商城/主界面但低于 TipsUI 的 2000

--- 获取或创建本客户端的购买获得弹窗独立实例。
--- @param self UGCPlayerController_C 本机客户端控制器
--- @return userdata|nil popup 弹窗控件实例
local function GetOrCreateShopReceiptPopup(self)
    local popup = self._ShopReceiptPopup -- 当前客户端缓存的独立弹窗
    if popup and UE.IsValid(popup) then
        return popup
    end
    local classPath = UGCGameSystem.GetUGCResourcesFullPath(SHOP_RECEIPT_WIDGET_CLASS_PATH) -- 邮箱官方获得物品弹窗类路径
    local widgetClass = classPath and UGCObjectUtility.LoadClass(classPath) or nil
    if not widgetClass then
        ugcprint("【CF_FWDRPC+GetOrCreateShopReceiptPopup】错误: 购买获得弹窗类加载失败, Path=" .. tostring(classPath))
        return nil
    end
    local newWidget = UserWidget.NewWidgetObjectBP(self, widgetClass) -- 本机控制器下的独立控件实例
    if not newWidget then
        ugcprint("【CF_FWDRPC+GetOrCreateShopReceiptPopup】错误: 购买获得弹窗实例创建失败")
        return nil
    end
    local addOk, addError = pcall(function()
        newWidget:AddToViewport(SHOP_RECEIPT_WIDGET_Z_ORDER)
    end)
    if not addOk then
        ugcprint("【CF_FWDRPC+GetOrCreateShopReceiptPopup】错误: 购买获得弹窗挂载失败, Error=" .. tostring(addError))
        return nil
    end
    newWidget:SetVisibility(ESlateVisibility.Collapsed)
    self._ShopReceiptPopup = newWidget
    return newWidget
end

--- 客户端纯展示 RPC：把服务端确认的实收商品合并进独立获得弹窗。
--- @param self UGCPlayerController_C 客户端控制器
--- @param itemIDs table 物品ID平行数组（按来源为官方虚拟ID或金币实体ID）
--- @param counts table 实收数量平行数组
--- @param sequence number 服务端回执序号，仅用于丢弃乱序重复载荷
--- @return nil 无返回值
function CF_FWDRPC.ClientShowShopPurchaseReceipt(self, itemIDs, counts, sequence)
    if self == nil then
        return
    end
    local authorityOk, hasAuthority = pcall(function()
        return self:HasAuthority()
    end)
    if not authorityOk or hasAuthority then
        return -- 只允许客户端执行
    end
    local localPlayerController = UGCGameSystem.GetLocalPlayerController() -- 本机玩家控制器
    if not localPlayerController or localPlayerController ~= self then
        return
    end
    if self._ShopReceiptClientClosed then
        return -- 客户端已进入退出流程
    end
    if type(itemIDs) ~= "table" or type(counts) ~= "table" then
        return
    end
    local sequenceNumber = tonumber(sequence)
    if sequenceNumber and sequenceNumber > 0 then
        local lastSequence = tonumber(self._ShopReceiptLastSequence) or 0
        if sequenceNumber <= lastSequence then
            ugcprint("【CF_FWDRPC+ClientShowShopPurchaseReceipt】分支: 丢弃重复或乱序回执, Seq=" .. tostring(sequenceNumber) .. ", LastSeq=" .. tostring(lastSequence))
            return
        end
        self._ShopReceiptLastSequence = sequenceNumber
    end
    local incoming = {} -- 校验后的本次到账条目
    local incomingCount = math.min(#itemIDs, #counts)
    for index = 1, incomingCount do
        local itemID = tonumber(itemIDs[index])
        local count = tonumber(counts[index])
        if itemID and itemID > 0 and count and count > 0 then
            incoming[#incoming + 1] = { ItemID = math.floor(itemID), Count = math.floor(count) }
        end
    end
    if #incoming == 0 then
        return
    end
    local popup = self._ShopReceiptPopup
    local popupVisible = false -- 当前弹窗是否仍在展示
    if popup and UE.IsValid(popup) then
        local visibilityOk, visibility = pcall(function()
            return popup:GetVisibility()
        end)
        popupVisible = visibilityOk and visibility ~= ESlateVisibility.Collapsed
    end
    local displayItems = {} -- 本次最终展示列表
    if popupVisible and type(self._ShopReceiptItems) == "table" then
        for _, entry in ipairs(self._ShopReceiptItems) do
            displayItems[#displayItems + 1] = { ItemID = entry.ItemID, Count = entry.Count }
        end
    end
    local mergedIndex = {} -- 展示列表中相同物品的下标，用于连续购买合并
    for index, entry in ipairs(displayItems) do
        mergedIndex[entry.ItemID] = index
    end
    for _, entry in ipairs(incoming) do
        local existingIndex = mergedIndex[entry.ItemID]
        if existingIndex then
            displayItems[existingIndex].Count = displayItems[existingIndex].Count + entry.Count
        else
            displayItems[#displayItems + 1] = { ItemID = entry.ItemID, Count = entry.Count }
            mergedIndex[entry.ItemID] = #displayItems
        end
    end
    self._ShopReceiptItems = displayItems
    local popupWidget = popup
    if not popupWidget or not UE.IsValid(popupWidget) then
        popupWidget = GetOrCreateShopReceiptPopup(self)
    end
    if not popupWidget then
        return
    end
    local popupOk, popupError = pcall(function()
        popupWidget:Popup(displayItems)
    end)
    if not popupOk then
        ugcprint("【CF_FWDRPC+ClientShowShopPurchaseReceipt】错误: 购买获得弹窗展示失败, Error=" .. tostring(popupError))
    end
end

local _functionList = nil
function CF_FWDRPC.GetFunctionNames()
    if not _functionList then
        _functionList = {}
        for k, v in pairs(CF_FWDRPC) do
            if type(v) == "function" and k ~= "GetFunctionNames" then
                table.insert(_functionList, k)
            end
        end
    end
    return _functionList
end

--- 【排行榜匿名设置】服务端把控权后的匿名状态同步给客户端，供匿名设置弹窗展示。
--- @param self UGCPlayerController_C 客户端玩家控制器
--- @param uid number 玩家 UID
--- @param state number 匿名状态（0=非匿名上榜，1=匿名上榜）
function CF_FWDRPC.ClientSyncRankPrivacyState(self, uid, state)
    if self == nil then
        ugcprint("【CF_FWDRPC+ClientSyncRankPrivacyState】错误: self 为空，无法同步匿名状态")
        return
    end
    local RankPrivacyHelper = require("Script.Common.Utils.RankPrivacyHelper") -- 匿名状态工程侧存储
    local effectiveUID = uid -- 广播状态所属玩家 UID
    local effectiveState = state -- 广播状态
    if effectiveState == nil then
        effectiveUID = nil
        effectiveState = uid
    end
    local saved = false -- 客户端缓存写入结果
    if effectiveUID ~= nil then
        saved = RankPrivacyHelper.SetStateByUID(effectiveUID, effectiveState)
    else
        saved = RankPrivacyHelper.SetLocalState(self, effectiveState)
    end
    ugcprint("【CF_FWDRPC+ClientSyncRankPrivacyState】出口: UID=" .. tostring(effectiveUID) .. ", State=" .. tostring(effectiveState) .. ", Saved=" .. tostring(saved))
end

function CF_FWDRPC.ClientTitleBook(self, key, ok, action, ownedKeys, unread, revision, request, assists, unseen, offer, spent)
    if self:HasAuthority() or type(revision)~="number" or revision~=math.floor(revision)
        or revision<1 or revision>=math.huge or revision<=(self._TitleSnapshotRevision or 0) then return end
    self._TitleSnapshotRevision=revision
    local titles = require("Script.Common.Utils.TitleSystem")
    -- 查询失败不能把未读和已持有集合误清空。仍通知页面结束等待。
    if not ok then
        local view = self.TitleBookView
        if view and action~="viewed" then view:ReceiveTitle(titles.GetWearing(self),false,action,revision,request) end
        return
    end
    local config = require("Script.Common.Utils.TitleConfig")
    if type(ownedKeys)~="string" or type(unread)~="boolean" then return end
    local unlocked, held = {}, {}
    for name in ownedKeys:gmatch("[^,]+") do
        local entry = config.Get(name)
        if entry then
            if entry.Dynamic then held[name]=true else unlocked[name]=true end
        end
    end
    if not titles.ApplySnapshot(self,{Unlocked=unlocked,Wearing=key},held) then return end
    self._TitleAssistCount = tonumber(assists) or 0
    self._TitleShopSpendCoins = type(spent)=="number" and spent>=0 and spent or nil
    local remaining={}
    if type(unseen)=="string" then
        for name in unseen:gmatch("[^,]+") do
            if unlocked[name] or held[name] then remaining[name]=true end
        end
    end
    self._TitleUnreadKeys=remaining
    self._TitleClickOffer=type(offer)=="number" and offer>0 and offer or nil
    local changed = self._TitleUnread ~= unread
    self._TitleUnread = unread
    if changed then
        local hud = _G._OpenShopWidget
        if hud and hud.RefreshSystemDots then pcall(hud.RefreshSystemDots,hud) end
    end
    local view = self.TitleBookView
    if view then view:ReceiveTitle(titles.GetWearing(self), true, action,revision,request) end
end

-- 与服务端显式白名单对应，冷启动时即能接收查询回执。
function CF_FWDRPC.ClientRebornResult(self, pet, code, errText, count, level, balances)
    return require("Script.Common.Utils.RebornSystem").ClientRebornResult(self, pet, code, errText, count, level, balances)
end

function CF_FWDRPC.ClientPetEntryState(self, pet, ok, errText, reborn, data, pity, seq)
    local entries = require("Script.Common.Utils.PetEntrySystem")
    if type(entries.ClientPetEntryState) == "function" then
        return entries.ClientPetEntryState(self, pet, ok, errText, reborn, data, pity, seq)
    end
end

function CF_FWDRPC.ClientResumeTutorialAfterAdopt(self, step, income)
    if self and not self:HasAuthority() then NewPlayerTutorial.ResumeAfterAdopt(self, step, income) end
end

function CF_FWDRPC.ClientTutorialRewardResult(self, success, reason, pet, gold)
    if self and not self:HasAuthority() then NewPlayerTutorial.OnRewardResult(self, success, reason, pet, gold) end
end

--- 客户端：同步（2）期轮盘保底、星砂账本、图鉴与仓库槽位 PetKey 元数据。
--- @param self UGCPlayerController_C 客户端控制器
--- @param payload table 服务端下发的同步快照
function CF_FWDRPC.ClientSyncPhase2State(self, payload)
    if not self or type(payload) ~= "table" then
        return
    end
    local hasAuth = false
    pcall(function() hasAuth = self:HasAuthority() == true end)
    if hasAuth then
        return
    end
    self._Phase2State = self._Phase2State or {}
    self._Phase2State.TempleLevels = payload.TempleLevels or self._Phase2State.TempleLevels
    self._Phase2State.WheelPity = payload.WheelPity or self._Phase2State.WheelPity
    self._Phase2State.SoulWallet = payload.SoulWallet or self._Phase2State.SoulWallet
    self._Phase2State.PetDexUnlocked = payload.PetDexUnlocked or self._Phase2State.PetDexUnlocked
    self._Phase2SyncSnapshot = payload
    if type(payload.TicketCounts) == "table" then
        self._ClientTicketCounts = {
            single = math.max(0, math.floor(tonumber(payload.TicketCounts.single) or 0)),
            ten = math.max(0, math.floor(tonumber(payload.TicketCounts.ten) or 0)),
        }
    end
    self._ClientPetMetaBySlot = type(payload.PetMetaBySlot) == "table" and payload.PetMetaBySlot or {}
    self._ClientOwnedPetKeys = type(payload.OwnedPetKeys) == "table" and payload.OwnedPetKeys or {}
    local prevLimits = type(self._ClientShopLimits) == "table" and self._ClientShopLimits or {}
    local nextLimits = type(payload.ShopLimits) == "table" and payload.ShopLimits or {}
    self._ClientShopLimits = nextLimits
    local nowClock = (os and os.clock and os.clock()) or 0
    self._ClientShopLimitBumps = self._ClientShopLimitBumps or {}
    for k, v in pairs(nextLimits) do
        local prevV = tonumber(prevLimits[k]) or 0
        local nextV = tonumber(v) or 0
        if nextV > prevV then
            self._ClientShopLimitBumps[tostring(k)] = { delta = nextV - prevV, at = nowClock }
            if self._ClientSessionShopBought then
                self._ClientSessionShopBought[tonumber(k) or k] = nil
            end
        end
    end

    local okEvt, UGCEventSystem = pcall(require, "Script.Common.Utils.UGCEventSystem")
    if okEvt and UGCEventSystem then
        UGCEventSystem:SendEvent("Phase2StateSynced", payload)
    end
    local okDex, PetDexService = pcall(require, "Script.Common.Service.PetDexService")
    if okDex and PetDexService and PetDexService.ApplyPhase2StateTable then
        PetDexService.ApplyPhase2StateTable(self._Phase2State)
    end
end

--- 客户端：购券到账通知（供 WBP_PetWheel 自动联动开抽）。
function CF_FWDRPC.ClientNotifyWheelVoucherPurchased(self, productId, ticketItemId, grantStatus, grantedCount, queuedCount)
    if not self then return end
    local okEvt, UGCEventSystem = pcall(require, "Script.Common.Utils.UGCEventSystem")
    if okEvt and UGCEventSystem then
        UGCEventSystem:SendEvent("WheelVoucherPurchased", {
            productId = tonumber(productId) or 0,
            ticketItemId = tonumber(ticketItemId) or 0,
            grantStatus = tostring(grantStatus or ""),
            grantedCount = tonumber(grantedCount) or 0,
            queuedCount = tonumber(queuedCount) or 0,
        })
    end
end

--- 客户端：抽奖券不足提示服务端推荐购买的商品 ID（30/100/900）。
function CF_FWDRPC.ClientNotifyWheelNeedPurchase(self, drawCount, suggestedProductId)
    if not self then return end
    local okEvt, UGCEventSystem = pcall(require, "Script.Common.Utils.UGCEventSystem")
    if okEvt and UGCEventSystem then
        UGCEventSystem:SendEvent("WheelNeedPurchase", {
            drawCount = tonumber(drawCount) or 1,
            suggestedProductId = tonumber(suggestedProductId) or 9000232,
        })
    end
end

--- 客户端：轮盘抽奖结果通知（优先交给已打开的 WBP_PetWheel 播放动画与弹窗；若未打开则兜底播新宠孵化）。
function CF_FWDRPC.ClientNotifyWheelResult(self, results, pitySnapshot, sandBalance, queuedItemHint)
    if not self or type(results) ~= "table" then return end
    local hasAuth = false
    pcall(function() hasAuth = self:HasAuthority() == true end)
    if hasAuth then return end

    local wheelUI = UIUtils and UIUtils.LoadedUIWidgets and UIUtils.LoadedUIWidgets["WBP_PetWheel"] or nil
    local wheelValid = false
    if wheelUI then
        pcall(function() wheelValid = UE.IsValid(wheelUI) == true end)
    end

    if wheelValid then
        local okEvt, UGCEventSystem = pcall(require, "Script.Common.Utils.UGCEventSystem")
        if okEvt and UGCEventSystem then
            UGCEventSystem:SendEvent("WheelSpinResult", {
                results = results,
                pitySnapshot = pitySnapshot,
                sandBalance = tonumber(sandBalance) or 0,
                queuedItemHint = queuedItemHint == true,
            })
            return
        end
    end

    -- 兜底：若玩家已关闭轮盘窗口，直接把新宠推入 PetHatchQueue 避免漏播孵化
    for _, r in ipairs(results) do
        if type(r) == "table" and r.isNewPet and type(r.hatchInfo) == "table" then
            CF_FWDRPC.ClientOpenChongWuChouQu(self, r.hatchInfo.modelName, r.hatchInfo.petName, false)
        end
    end
end

--- 客户端：从背包使用抽奖券时关闭背包并打开宠物轮盘界面。
function CF_FWDRPC.ClientOpenPetWheelFromBackpack(self)
    if not self then return end
    local hasAuth = false
    pcall(function() hasAuth = self:HasAuthority() == true end)
    if hasAuth then return end
    pcall(function() UGCBackpackSystemV2.CloseBackpackPanel() end)
    local wheelClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath("Asset/UI/Wheel/WBP_PetWheel.WBP_PetWheel_C"))
    if not wheelClass then
        ugcprint("【CF_FWDRPC+ClientOpenPetWheelFromBackpack】错误: 无法加载 WBP_PetWheel")
        return
    end
    local existing = UIUtils.LoadedUIWidgets and UIUtils.LoadedUIWidgets["WBP_PetWheel"] or nil
    if existing and UIUtils:IsWidgetValid(existing) then
        pcall(function() existing:SetVisibility(ESlateVisibility.Visible) end)
        return
    end
    local widget = UserWidget.NewWidgetObjectBP(self, wheelClass)
    if widget then
        UIUtils.LoadedUIWidgets["WBP_PetWheel"] = widget
        widget:AddToViewport(1000)
    end
end

--- 客户端：从背包使用 8310106/8310107 自选箱时关闭背包并弹出 WBP_PetSelectBox。
function CF_FWDRPC.ClientOpenPetSelectBox(self, boxItemId)
    if not self then
        ugcprint("【CF_FWDRPC+ClientOpenPetSelectBox】跳过: self 为空")
        return
    end
    local hasAuth = false
    pcall(function() hasAuth = self:HasAuthority() == true end)
    if hasAuth then
        ugcprint("【CF_FWDRPC+ClientOpenPetSelectBox】跳过: 服务端不打开 UI, HasAuthority=true")
        return
    end
    local resolvedBoxId = tonumber(boxItemId) or 8310106
    ugcprint("【CF_FWDRPC+ClientOpenPetSelectBox】入口: BoxItemId=" .. tostring(resolvedBoxId) .. ", raw=" .. tostring(boxItemId))
    pcall(function() UGCBackpackSystemV2.CloseBackpackPanel() end)
    local boxClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath("Asset/UI/Wheel/WBP_PetSelectBox.WBP_PetSelectBox_C"))
    if not boxClass then
        ugcprint("【CF_FWDRPC+ClientOpenPetSelectBox】错误: 无法加载 WBP_PetSelectBox")
        return
    end
    local existing = UIUtils.LoadedUIWidgets and UIUtils.LoadedUIWidgets["WBP_PetSelectBox"] or nil
    if existing and UIUtils:IsWidgetValid(existing) then
        pcall(function()
            UGCWidgetManagerSystem.HideWidget(existing)
            UGCWidgetManagerSystem.DestroyWidget(existing)
        end)
        UIUtils.LoadedUIWidgets["WBP_PetSelectBox"] = nil
    end
    local widget = UserWidget.NewWidgetObjectBP(self, boxClass)
    if not widget then
        ugcprint("【CF_FWDRPC+ClientOpenPetSelectBox】错误: NewWidgetObjectBP 返回空, BoxItemId=" .. tostring(resolvedBoxId))
        return
    end
    UIUtils.LoadedUIWidgets["WBP_PetSelectBox"] = widget
    -- 先写入道具 ID（不触发子控件查找），再 AddToViewport 构建 WidgetTree 与执行 Construct
    widget._boxItemId = resolvedBoxId
    ugcprint("【CF_FWDRPC+ClientOpenPetSelectBox】挂载前: 已写入 _boxItemId=" .. tostring(resolvedBoxId) .. ", 准备 AddToViewport(1100)")
    widget:AddToViewport(1100)
    -- 兜底：若 Construct 已完成但 _boxItemId 未同步，再调用 SetBoxItemId
    if widget._isConstructed and widget._boxItemId ~= resolvedBoxId and widget.SetBoxItemId then
        widget:SetBoxItemId(resolvedBoxId)
    end
    ugcprint("【CF_FWDRPC+ClientOpenPetSelectBox】出口: BoxItemId=" .. tostring(resolvedBoxId) .. ", isConstructed=" .. tostring(widget._isConstructed))
end

--- 客户端：自选箱兑换结果通知。
function CF_FWDRPC.ClientNotifySelectBoxResult(self, ok, msg, boxItemId, targetPetKey)
    if not self then return end
    local okEvt, UGCEventSystem = pcall(require, "Script.Common.Utils.UGCEventSystem")
    if okEvt and UGCEventSystem then
        UGCEventSystem:SendEvent("PetSelectBoxResult", {
            ok = ok == true,
            msg = tostring(msg or ""),
            boxItemId = tonumber(boxItemId) or 0,
            targetPetKey = tostring(targetPetKey or ""),
        })
    end
end

----------------------------------------------------------------------
-- （2）期：宠物图鉴客户端同步与「混沌至尊录」黄金脚底光环
----------------------------------------------------------------------

local CHAOS_AURA_ASSET_PATH = "Asset/Particles/texiao.texiao"
local CHAOS_AURA_FALLBACK_PATH = "Asset/Particles/COIN.COIN"
local _chaosAuraComponents = {} -- [playerKeyStr] = UParticleSystemComponent

local function DestroyChaosAuraForKey(strKey)
    local comp = _chaosAuraComponents[strKey]
    _chaosAuraComponents[strKey] = nil
    if comp then
        pcall(function()
            if comp.DeactivateSystem then
                comp:DeactivateSystem()
            end
            if comp.K2_DestroyComponent then
                comp:K2_DestroyComponent(comp)
            end
        end)
    end
end

local function ApplyChaosAuraToPawn(strKey, pawn)
    if not pawn then
        return false
    end
    local existing = _chaosAuraComponents[strKey]
    if existing then
        local valid = false
        pcall(function()
            valid = UE.IsValid(existing) and existing:GetOwner() == pawn
        end)
        if valid then
            return true
        end
        DestroyChaosAuraForKey(strKey)
    end

    local rootComp = nil
    pcall(function()
        rootComp = pawn:K2_GetRootComponent()
    end)
    if not rootComp then
        return false
    end

    local particleSys = nil
    for _, relPath in ipairs({ CHAOS_AURA_ASSET_PATH, CHAOS_AURA_FALLBACK_PATH }) do
        local fullPath = UGCGameSystem.GetUGCResourcesFullPath(relPath)
        if fullPath then
            local ok, obj = pcall(function()
                return UGCObjectUtility.LoadObject(fullPath)
            end)
            if ok and obj then
                particleSys = obj
                break
            end
        end
    end
    if not particleSys then
        return false
    end

    local spawnOk, emitter = pcall(function()
        return UGCGameSystem.SpawnEmitterAttached(
            particleSys,
            rootComp,
            "None",
            { X = 0, Y = 0, Z = -88 },
            { X = 0, Y = 0, Z = 0 },
            { X = 1.6, Y = 1.6, Z = 1.6 },
            EAttachLocation.KeepRelativeOffset,
            false
        )
    end)
    if spawnOk and emitter then
        _chaosAuraComponents[strKey] = emitter
        return true
    end
    return false
end

--- 客户端：接收服务端紧凑同步的宠物图鉴状态快照
function CF_FWDRPC.ClientSyncPetDexState(self, payloadStr)
    if self and self.HasAuthority and self:HasAuthority() then
        return
    end
    local PetDexService = require("Script.Common.Service.PetDexService")
    PetDexService.ApplyClientPayload(payloadStr)
end

--- 客户端：同步主城「万兽之王」黄金脚底粒子光环状态
function CF_FWDRPC.ClientBroadcastChaosSupremeAura(self, PlayerKey, bActive)
    if self and self.HasAuthority and self:HasAuthority() then
        return
    end
    _G.GlobalChaosSupremeAuraMap = _G.GlobalChaosSupremeAuraMap or {}
    local strKey = tostring(PlayerKey or "")
    if strKey == "" then
        return
    end
    local active = bActive == true
    _G.GlobalChaosSupremeAuraMap[strKey] = active
    if active then
        local pawn = nil
        pcall(function()
            pawn = UGCGameSystem.GetPlayerPawnByPlayerKey(tonumber(strKey))
        end)
        ApplyChaosAuraToPawn(strKey, pawn)
    else
        DestroyChaosAuraForKey(strKey)
    end
end

--- 客户端：定时刷新所有已激活混沌至尊录玩家的黄金脚底光环（兜底延迟进房/Pawn 重建）
function CF_FWDRPC.RefreshChaosSupremeAuras(self)
    if self and self.HasAuthority and self:HasAuthority() then
        return
    end
    local map = _G.GlobalChaosSupremeAuraMap
    if type(map) ~= "table" then
        return
    end
    for strKey, active in pairs(map) do
        if active == true then
            local pawn = nil
            pcall(function()
                pawn = UGCGameSystem.GetPlayerPawnByPlayerKey(tonumber(strKey))
            end)
            if pawn then
                ApplyChaosAuraToPawn(strKey, pawn)
            end
        else
            DestroyChaosAuraForKey(strKey)
        end
    end
end

--- 客户端：控制器结束时清理本机缓存的光环粒子引用
function CF_FWDRPC.ClearChaosSupremeAuras()
    local keys = {}
    for k in pairs(_chaosAuraComponents) do
        keys[#keys + 1] = k
    end
    for _, k in ipairs(keys) do
        DestroyChaosAuraForKey(k)
    end
    _G.GlobalChaosSupremeAuraMap = nil
end

----------------------------------------------------------------------
-- （2）期：神宠圣殿直购确认、升阶通知、星魂突破与星环同步 RPC
----------------------------------------------------------------------

--- 客户端：收到服务端圣殿逐阶预检通过后发起 UGCShop 直购
function CF_FWDRPC.ClientConfirmTemplePurchase(self, productId, iconPath, desc, templeId, targetTier)
    if not self then return end
    local okEvt, UGCEventSystem = pcall(require, "Script.Common.Utils.UGCEventSystem")
    if okEvt and UGCEventSystem then
        UGCEventSystem:SendEvent("TemplePurchaseConfirmed", {
            productId = tonumber(productId) or 0,
            iconPath = tostring(iconPath or ""),
            desc = tostring(desc or ""),
            templeId = tonumber(templeId) or 0,
            targetTier = tonumber(targetTier) or 0,
        })
    end
end

--- 客户端：圣殿升阶到账通知
function CF_FWDRPC.ClientNotifyTempleUpgraded(self, templeId, newTier, displayName)
    if not self then return end
    local okEvt, UGCEventSystem = pcall(require, "Script.Common.Utils.UGCEventSystem")
    if okEvt and UGCEventSystem then
        UGCEventSystem:SendEvent("TempleUpgraded", {
            templeId = tonumber(templeId) or 0,
            newTier = tonumber(newTier) or 0,
            displayName = tostring(displayName or ""),
        })
    end
end

--- 客户端：单宠星魂突破结果通知
function CF_FWDRPC.ClientNotifyStarUpResult(self, ok, msg, slotIndex, newStar, failCode, universalShortage)
    if not self then return end
    local okEvt, UGCEventSystem = pcall(require, "Script.Common.Utils.UGCEventSystem")
    if okEvt and UGCEventSystem then
        UGCEventSystem:SendEvent("PetStarUpResult", {
            ok = ok == true,
            msg = tostring(msg or ""),
            slotIndex = tonumber(slotIndex) or 0,
            newStar = tonumber(newStar) or 0,
            failCode = failCode ~= nil and tostring(failCode) or "",
            universalShortage = math.max(0, math.floor(tonumber(universalShortage) or 0)),
        })
    end
end

--- 客户端：万能碎片 2.5:1 兑换 UR 专属碎片结果通知
function CF_FWDRPC.ClientNotifyURShardConverted(self, ok, msg, urPetKey, gainedCount, failCode, universalShortage)
    if not self then return end
    local okEvt, UGCEventSystem = pcall(require, "Script.Common.Utils.UGCEventSystem")
    if okEvt and UGCEventSystem then
        UGCEventSystem:SendEvent("URShardConverted", {
            ok = ok == true,
            msg = tostring(msg or ""),
            urPetKey = tostring(urPetKey or ""),
            gainedCount = tonumber(gainedCount) or 0,
            failCode = failCode ~= nil and tostring(failCode) or "",
            universalShortage = math.max(0, math.floor(tonumber(universalShortage) or 0)),
        })
    end
end

--- 客户端：同步单只宠物的 1~5 星专属星环粒子特效
function CF_FWDRPC.ClientSyncPetStarAura(self, petActor, starLevel)
    if not self then return end
    local hasAuth = false
    pcall(function() hasAuth = self:HasAuthority() == true end)
    if hasAuth or not petActor then
        return
    end
    pcall(function()
        if petActor.RefreshStarAuraEffect then
            petActor:RefreshStarAuraEffect(tonumber(starLevel) or 0)
        end
    end)
end

setmetatable(CF_FWDRPC, {
    __call = function(t, funcName, ...)
        local fn = t[funcName]
        if fn then
            fn(...)
        else
            --[[ output log disabled ]]
        end
    end
})

--- 服务端定向发送的选宠倍率明细，只在本地客户端交给当前仓库。
function CF_FWDRPC.ClientWorkRateSourceSnapshot(self, petActor, selectionToken, snapshot)
    local tag = "【CF_FWDRPC+ClientWorkRateSourceSnapshot】"
    if not self or self:HasAuthority() then
        ugcprint(tag .. "错误：拒绝非客户端调用")
        return
    end
    ugcprint(tag .. "入口 self=" .. tostring(self) .. " HasAuthority=false token=" .. tostring(selectionToken))
    local ok, err = pcall(function()
        require("Script.Function.WorkRateDetail").Receive(self, petActor, selectionToken, snapshot)
    end)
    if not ok then ugcprint(tag .. "错误 error=" .. tostring(err)) return end
    ugcprint(tag .. "出口 token=" .. tostring(selectionToken))
end

--- 客户端展示推荐，关闭后不自动支付。
function CF_FWDRPC.ClientStarShopOffer(self,id,missing)
    local tag="【CF_FWDRPC+ClientStarShopOffer】"
    if not self or self:HasAuthority() then ugcprint(tag.."错误 端侧异常") return end
    local ok,err=pcall(function()
        ugcprint(tag.."入口 self="..tostring(self).." HasAuthority=false ID="..tostring(id))
        self._shopMissingSSR=missing==true
        if not id or id==0 then return end
        require("Script.Common.ShopController").LoadPage(self, "offer", nil, id)
    end)
    ugcprint(tag..(ok and "出口" or "错误 error="..tostring(err)))
end

--- 仅响应本控制器尚未完成的任务中心请求，不合并客户端暂存进度。
function CF_FWDRPC.ClientTaskProgressV2(self, seq, status, wire)
    return require("Script.Common.Utils.TaskCenterBridge").ClientTaskProgressV2(self, seq, status, wire)
end

--- 仅当前本地地图实例可消费服务器发来的打工门槛快照。
function CF_FWDRPC.ClientMapAtlasWorkUnlocks(self,seq,mask)
    if not self or self:HasAuthority() or self ~= UGCGameSystem.GetLocalPlayerController() then return end
    if type(mask) ~= "number" or mask < 0 or mask > 1048575 or mask ~= math.floor(mask) then return end
    local receive = self._AtlasUnlockCallback
    if receive and seq == self._AtlasUnlockSeq then receive(mask) end
end

return CF_FWDRPC
