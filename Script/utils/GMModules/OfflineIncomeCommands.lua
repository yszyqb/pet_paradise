local OfflineIncomeCommands = {} -- 离线收益测试GM命令集合

local PlayerLogin = require("Script.gamemode.PlayerLogin") -- 真实离线收益结算模块
local TimeUtils = require("Script.Common.Utils.TimeUtils") -- 服务器时间工具，用于构造模拟退出时间

local SECONDS_PER_HOUR = 3600 -- 小时与秒的换算常量

--- 解析GM离线收益测试参数，支持“小时”或“小时,自动准备次数”。
--- @param param string|number GM输入参数
--- @return number|nil offlineHours 模拟离线时长（小时）
--- @return number|nil workCount 无打工宠物时自动准备的次数
local function ParseOfflineIncomeTestParam(param)
    --[[ output log disabled ]]
    local rawParam = tostring(param or "") -- GM输入的原始文本
    local hoursText, workCountText = string.match(rawParam, "^%s*([^,]+)%s*,?%s*(.-)%s*$") -- 拆分小时和可选准备次数
    local offlineHours = tonumber(hoursText) -- 解析后的离线小时数
    local workCount = workCountText ~= "" and tonumber(workCountText) or 1 -- 未填写次数时默认准备1次
    --[[ output log disabled ]]
    if not offlineHours or offlineHours ~= offlineHours or offlineHours < 0 then
        ugcprint("【OfflineIncomeCommands+ParseOfflineIncomeTestParam】错误: 离线小时数无效")
        ugcprint("【OfflineIncomeCommands+ParseOfflineIncomeTestParam】=== [解析离线收益测试参数]完毕：失败 ===")
        return nil, nil
    end
    if not workCount or workCount ~= workCount or workCount < 1 or workCount ~= math.floor(workCount) then
        ugcprint("【OfflineIncomeCommands+ParseOfflineIncomeTestParam】错误: 自动准备次数无效，必须为正整数")
        ugcprint("【OfflineIncomeCommands+ParseOfflineIncomeTestParam】=== [解析离线收益测试参数]完毕：失败 ===")
        return nil, nil
    end
    --[[ output log disabled ]]
    return offlineHours, workCount
end

--- 确保GM测试至少有一只可供离线结算的宠物，允许测试命令重复使用。
--- @param playerController userdata 玩家控制器
--- @param workCount number 无工作中宠物时自动准备的打工次数
--- @return boolean 是否已有或已准备有效打工宠物
local function EnsureTestWorkingPet(playerController, workCount)
    --[[ output log disabled ]]
    local petArray = playerController and playerController.PetDataArr -- 当前玩家运行时宠物Actor数组
    local petCount = petArray and #petArray or 0 -- 当前玩家宠物数量
    --[[ output log disabled ]]
    if not petArray or petCount <= 0 then
        ugcprint("【OfflineIncomeCommands+EnsureTestWorkingPet】错误: 当前玩家没有可用于测试的宠物")
        ugcprint("【OfflineIncomeCommands+EnsureTestWorkingPet】=== [准备可重复离线测试宠物]完毕：失败 ===")
        return false
    end

    local selectedPet = nil -- 本次用于离线测试的宠物Actor
    for petIndex = 1, petCount do
        local petActor = petArray[petIndex] -- 当前遍历到的宠物Actor
        local behavior = petActor and tonumber(UGCAttributeSystem.GetGameAttributeValue(petActor, "Behavior")) or 0 -- 当前宠物行为状态
        local remainingWorkCount = petActor and tonumber(UGCAttributeSystem.GetGameAttributeValue(petActor, "WorkCount")) or 0 -- 当前宠物剩余打工次数
        if behavior == 3 and remainingWorkCount and remainingWorkCount > 0 then
            selectedPet = petActor
            --[[ output log disabled ]]
            break
        end
    end

    if not selectedPet then
        for petIndex = 1, petCount do
            local petActor = petArray[petIndex] -- 当前候选的宠物Actor
            if petActor then
                selectedPet = petActor
                --[[ output log disabled ]]
                break
            end
        end
    end

    if not selectedPet then
        ugcprint("【OfflineIncomeCommands+EnsureTestWorkingPet】错误: 宠物数组中没有有效Actor")
        ugcprint("【OfflineIncomeCommands+EnsureTestWorkingPet】=== [准备可重复离线测试宠物]完毕：失败 ===")
        return false
    end

    local prepareOk, prepareError = pcall(function() -- 自动准备宠物打工状态的保护执行结果
        local behavior = tonumber(UGCAttributeSystem.GetGameAttributeValue(selectedPet, "Behavior")) or 0 -- 准备前行为状态
        local currentWorkCount = tonumber(UGCAttributeSystem.GetGameAttributeValue(selectedPet, "WorkCount")) or 0 -- 准备前剩余次数
        if behavior ~= 3 or currentWorkCount <= 0 then
            UGCAttributeSystem.SetGameAttributeValue(selectedPet, "Behavior", 3)
            UGCAttributeSystem.SetGameAttributeValue(selectedPet, "WorkCount", workCount)
            UGCAttributeSystem.SetGameAttributeValue(selectedPet, "WorkYou", 1)
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
    end)
    ugcprint("【OfflineIncomeCommands+EnsureTestWorkingPet】数据: prepareOk=" .. tostring(prepareOk) .. ", prepareError=" .. tostring(prepareError) .. ", selectedPet=" .. tostring(selectedPet))
    if not prepareOk then
        ugcprint("【OfflineIncomeCommands+EnsureTestWorkingPet】错误: 自动准备打工状态失败")
        ugcprint("【OfflineIncomeCommands+EnsureTestWorkingPet】=== [准备可重复离线测试宠物]完毕：失败 ===")
        return false
    end
    --[[ output log disabled ]]
    return true
end

--- 安全读取玩家离线收益时长。
--- @param playerPawn userdata 玩家 Pawn
--- @return number 当前离线收益时长（小时）
local function GetOfflineIncomeHours(playerPawn)
    --[[ output log disabled ]]
    local hasAuthority = playerPawn and playerPawn:HasAuthority() or false -- 玩家Pawn当前是否为服务端权威实例
    --[[ output log disabled ]]

    if playerPawn then
        local readOk, valueOrError = pcall(function() -- 离线收益属性读取结果或错误信息
            return UGCAttributeSystem.GetGameAttributeValue(playerPawn, "OfflineIncomeTime")
        end)
        if readOk then
            local offlineHours = math.max(tonumber(valueOrError) or 0, 0) -- 归一化后的离线收益小时数
            --[[ output log disabled ]]
            --[[ output log disabled ]]
            return offlineHours
        else
            ugcprint("【OfflineIncomeCommands+GetOfflineIncomeHours】错误: " .. tostring(valueOrError))
        end
    else
        --[[ output log disabled ]]
    end

    --[[ output log disabled ]]
    return 0
end

--- 服务端：仅设置模拟退出时间，并使用玩家当前真实托管时间和永久特权调用离线收益结算流程。
--- @param self table GM对象
--- @param param string|number 模拟离线收益时长，单位为小时
--- @param PC userdata 当前玩家控制器
--- @return boolean 是否成功进入真实离线收益结算流程
function OfflineIncomeCommands.S_TestOfflineIncome(self, param, PC)
    local isServer = UGCGameSystem.IsServer() -- 当前GM指令是否运行在服务端
    local controllerHasAuthority = PC and PC.HasAuthority and PC:HasAuthority() or false -- 玩家控制器当前是否具有服务端权限
    ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】入口: self=" .. tostring(self) .. ", param=" .. tostring(param) .. ", PC=" .. tostring(PC) .. ", IsServer=" .. tostring(isServer) .. ", HasAuthority=" .. tostring(controllerHasAuthority))

    if isServer then
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】分支: 服务端执行GM离线收益模拟")
    else
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】错误: 当前不是服务端，拒绝写入模拟离线数据")
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】=== [测试宠物离线收益]完毕：端侧错误 ===")
        return false
    end

    local offlineHours, workCount = ParseOfflineIncomeTestParam(param) -- GM输入的模拟离线小时和无宠物时自动准备次数
    if not offlineHours then
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】错误: 参数格式错误，期望“小时”或“小时,正整数次数”，param=" .. tostring(param))
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】=== [测试宠物离线收益]完毕：参数错误 ===")
        return false
    end

    if not PC then
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】错误: 玩家控制器PC为空，无法定位测试玩家")
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】=== [测试宠物离线收益]完毕：控制器无效 ===")
        return false
    end
    if not controllerHasAuthority then
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】错误: 玩家控制器不在服务端权威端，拒绝执行模拟")
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】=== [测试宠物离线收益]完毕：控制器端侧错误 ===")
        return false
    end

    local pawnOk, playerPawnOrError = pcall(function() -- 根据控制器获取玩家Pawn的结果或错误信息
        return UGCGameSystem.GetPlayerPawnByPlayerController(PC)
    end)
    if not pawnOk then
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】错误: 获取玩家Pawn失败，Error=" .. tostring(playerPawnOrError))
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】=== [测试宠物离线收益]完毕：获取Pawn失败 ===")
        return false
    end

    local playerPawn = playerPawnOrError -- 当前测试玩家Pawn
    local pawnHasAuthority = playerPawn and playerPawn:HasAuthority() or false -- 玩家Pawn当前是否具有服务端权限
    --[[ output log disabled ]]
    if not playerPawn then
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】错误: 未获取到玩家Pawn，无法设置模拟ExitTime")
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】=== [测试宠物离线收益]完毕：Pawn无效 ===")
        return false
    end
    if not pawnHasAuthority then
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】错误: 玩家Pawn不在服务端权威端，拒绝写入属性")
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】=== [测试宠物离线收益]完毕：端侧错误 ===")
        return false
    end

    local playerController = PC -- 当前测试玩家控制器
    local workingPetReady = EnsureTestWorkingPet(playerController, workCount) -- 确保本次测试可重复执行
    if not workingPetReady then
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】错误: 没有可用于离线结算的宠物")
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】=== [测试宠物离线收益]完毕：宠物准备失败 ===")
        return false
    end

    local oldOfflineHours = GetOfflineIncomeHours(playerPawn) -- 测试前的离线收益小时数
    local currentTime = TimeUtils.GetCurrentTimeSec() -- 当前服务器时间戳
    local simulatedElapsedSeconds = offlineHours * SECONDS_PER_HOUR -- GM输入换算后的模拟离线秒数
    local simulatedExitTime = currentTime - simulatedElapsedSeconds -- 用于真实登录结算流程的模拟退出时间戳
    ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】关键数据: simulatedOfflineHours=" .. tostring(offlineHours) .. ", workCount=" .. tostring(workCount) .. ", currentTime=" .. tostring(currentTime) .. ", simulatedElapsedSeconds=" .. tostring(simulatedElapsedSeconds) .. ", simulatedExitTime=" .. tostring(simulatedExitTime) .. ", realOfflineIncomeTime=" .. tostring(oldOfflineHours))
    if currentTime <= 0 or simulatedExitTime <= 0 then
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】错误: 当前服务器时间或模拟退出时间无效，无法构造离线时长")
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】=== [测试宠物离线收益]完毕：时间无效 ===")
        return false
    end

    local setOk, setError = pcall(function() -- 仅设置模拟退出时间的结果及错误信息
        UGCAttributeSystem.SetGameAttributeValue(playerPawn, "ExitTime", simulatedExitTime)
    end)
    if not setOk then
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】错误: 设置模拟ExitTime失败，realOfflineIncomeTime=" .. tostring(oldOfflineHours) .. ", ExitTime=" .. tostring(simulatedExitTime) .. ", Error=" .. tostring(setError))
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】=== [测试宠物离线收益]完毕：设置失败 ===")
        return false
    end

    local verifyOk, verifyResultOrError = pcall(function() -- 模拟退出时间及真实结算资格的回读校验结果
        local verifiedOfflineHours = tonumber(UGCAttributeSystem.GetGameAttributeValue(playerPawn, "OfflineIncomeTime")) or 0 -- 玩家当前真实托管时长
        local verifiedPermanentPrivilege = tonumber(UGCAttributeSystem.GetGameAttributeValue(playerPawn, "PermanentTrustPrivilege")) or 0 -- 玩家当前真实永久托管特权
        local verifiedExitTime = tonumber(UGCAttributeSystem.GetGameAttributeValue(playerPawn, "ExitTime")) or 0 -- 回读到的模拟退出时间
        return { OfflineIncomeTime = verifiedOfflineHours, PermanentTrustPrivilege = verifiedPermanentPrivilege, ExitTime = verifiedExitTime }
    end)
    if not verifyOk then
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】错误: 回读模拟离线属性失败，Error=" .. tostring(verifyResultOrError))
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】=== [测试宠物离线收益]完毕：回读失败 ===")
        return false
    end

    local verifiedOfflineHours = verifyResultOrError.OfflineIncomeTime -- 回读确认后的托管时长
    local verifiedPermanentPrivilege = verifyResultOrError.PermanentTrustPrivilege -- 回读确认后的永久托管特权
    local verifiedExitTime = verifyResultOrError.ExitTime -- 回读确认后的模拟退出时间
    local hasOfflineIncomeEligibility = verifiedOfflineHours > 0 or verifiedPermanentPrivilege ~= 0 -- 玩家是否凭真实属性具备离线收益资格
    ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】回读验证: realOfflineIncomeTime=" .. tostring(verifiedOfflineHours) .. ", PermanentTrustPrivilege=" .. tostring(verifiedPermanentPrivilege) .. ", hasOfflineIncomeEligibility=" .. tostring(hasOfflineIncomeEligibility) .. ", ExitTime=" .. tostring(verifiedExitTime) .. ", expectedExitTime=" .. tostring(simulatedExitTime))
    if verifiedExitTime <= 0 then
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】错误: 模拟ExitTime回读为无效值，停止结算")
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】=== [测试宠物离线收益]完毕：回读值无效 ===")
        return false
    end
    if hasOfflineIncomeEligibility then
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】分支: 玩家具备真实托管时间或永久特权，进入真实结算流程")
    else
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】分支: 玩家无托管时间且无永久特权，进入真实结算流程验证应结算0次")
    end

    local testContext = { Player = playerPawn, IsManualTest = true, PreciseExitTime = simulatedExitTime } -- 复用真实登录事件并直接传递未经过Float属性的精确模拟退出时间
    local executeOk, executeResultOrError = pcall(function() -- 真实离线结算流程的结果或错误信息
        return PlayerLogin.Execute(testContext)
    end)
    if executeOk then
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】数据: PlayerLogin.ExecuteResult=" .. tostring(executeResultOrError))
        if executeResultOrError then
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
    else
        ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】错误: 调用PlayerLogin.Execute发生异常，Error=" .. tostring(executeResultOrError))
    end

    ugcprint("【OfflineIncomeCommands+S_TestOfflineIncome】=== [测试宠物离线收益]完毕：" .. (executeOk and "调用完成" or "调用失败") .. " ===")
    return executeOk and executeResultOrError == true
end

return OfflineIncomeCommands
