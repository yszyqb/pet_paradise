local DataCommands = {}

local ControllerExitGame = require("Script.gamemode.ControllerExitGame") -- 统一最终存档与UID级幂等状态管理模块
local PetActorDic = require("Script.gamemode.PetActorDic")
local PlayerGetMSCard = require("Script.gamemode.PlayerGetMSCard")
local PlayerExitGame = require("Script.gamemode.PlayerExitGame") -- 玩家属性统一名单，与存档/读档/监听保持一致

--[[
    玩家属性名列表（与 PlayerExitGame.PlayerAttributeNames 保持一致）
    用于 GM 存档/清档时批量操作属性系统
--]]
local PlayerAttrNames = PlayerExitGame.PlayerAttributeNames

--- 服务端：手动触发玩家离线存档保存
--- 保存当前玩家宠物数据+Pawn属性到跨局存档
--- 生效范围：服务器端
--- @param self table GM对象
--- @param param string|nil 参数（当前未使用）
--- @param PC userdata 玩家控制器
function DataCommands.S_SavePlayerArchive(self, param, PC)
    ugcprint("【DataCommands+S_SavePlayerArchive】=== 开始[模拟真实离线统一存档] ===")
    local isServer = UGCGameSystem.IsServer() -- 当前GM指令是否运行在服务端
    ugcprint("【DataCommands+S_SavePlayerArchive】数据: self=" .. tostring(self) .. ", param=" .. tostring(param) .. ", PC=" .. tostring(PC) .. ", IsServer=" .. tostring(isServer))
    if isServer then
        ugcprint("【DataCommands+S_SavePlayerArchive】分支: 服务端开始执行统一最终存档")
    else
        ugcprint("【DataCommands+S_SavePlayerArchive】分支: 客户端不调用服务端存档API")
        ugcprint("【DataCommands+S_SavePlayerArchive】=== [模拟真实离线统一存档]完毕：非服务端 ===")
        return false
    end

    local commandSucceeded = false -- 本次GM模拟存档是否完成
    local success, err = pcall(function() -- GM统一存档与运行时属性重置的保护执行结果
        local controllerValid = PC and UGCObjectUtility.IsObjectValid(PC) or false -- 玩家控制器是否仍然有效
        ugcprint("【DataCommands+S_SavePlayerArchive】数据: controllerValid=" .. tostring(controllerValid))
        if controllerValid then
            ugcprint("【DataCommands+S_SavePlayerArchive】分支: 玩家控制器有效")
        else
            ugcprint("【DataCommands+S_SavePlayerArchive】错误: 玩家控制器为空或已失效")
            return
        end

        local PlayerPawn = PC.Pawn -- 当前控制器关联的玩家Pawn，供统一存档抓取最新属性
        local playerUID = UGCGameSystem.GetUIDByPlayerController(PC) -- 当前GM目标玩家UID
        ugcprint("【DataCommands+S_SavePlayerArchive】数据: PlayerPawn=" .. tostring(PlayerPawn) .. ", playerUID=" .. tostring(playerUID) .. ", HasAuthority=" .. tostring(PC:HasAuthority()))
        if PlayerPawn then
            ugcprint("【DataCommands+S_SavePlayerArchive】分支: 玩家Pawn有效，将抓取最新属性")
        else
            ugcprint("【DataCommands+S_SavePlayerArchive】分支: 玩家Pawn为空，统一存档将使用UID级属性缓存或既有存档")
        end

        local resetBeforeSave = ControllerExitGame.ResetPlayerArchiveSaveState(playerUID, "GMManualSaveBefore") -- 清除上一次GM保存留下的Saved状态
        ugcprint("【DataCommands+S_SavePlayerArchive】数据: resetBeforeSave=" .. tostring(resetBeforeSave))
        local saveResult, saveReason = ControllerExitGame.SaveAllPlayerArchive(PC, PlayerPawn, "GMManualOfflineSimulation") -- 与真实Controller离线一致的统一最终保存结果
        ugcprint("【DataCommands+S_SavePlayerArchive】数据: saveResult=" .. tostring(saveResult) .. ", saveReason=" .. tostring(saveReason))
        if saveResult then
            ugcprint("【DataCommands+S_SavePlayerArchive】分支: 统一最终存档成功，开始模拟登录前运行时属性状态")
            if PlayerPawn then
                ugcprint("【DataCommands+S_SavePlayerArchive】分支: 玩家Pawn有效，开始清零GM读档验证属性")
                for _, attrName in ipairs(PlayerAttrNames) do -- 遍历本次GM读档验证需要重置的玩家属性名
                    local resetAttrOk, resetAttrError = pcall(function() -- 当前玩家属性清零结果与错误信息
                        UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, attrName, 0)
                    end)
                    if resetAttrOk then
                        ugcprint("【DataCommands+S_SavePlayerArchive】分支: 属性清零成功, attrName=" .. tostring(attrName))
                    else
                        ugcprint("【DataCommands+S_SavePlayerArchive】错误: 属性清零失败, attrName=" .. tostring(attrName) .. ", Error=" .. tostring(resetAttrError))
                    end
                end
            else
                ugcprint("【DataCommands+S_SavePlayerArchive】分支: 玩家Pawn为空，不执行运行时属性清零")
            end
            local resetAfterSave = ControllerExitGame.ResetPlayerArchiveSaveState(playerUID, "GMManualSaveAfter") -- 允许GM测试后真实离线再次保存最新数据
            ugcprint("【DataCommands+S_SavePlayerArchive】数据: resetAfterSave=" .. tostring(resetAfterSave))
            commandSucceeded = true
        else
            ugcprint("【DataCommands+S_SavePlayerArchive】错误: 统一最终存档失败, saveReason=" .. tostring(saveReason))
        end
    end)

    if success then
        ugcprint("【DataCommands+S_SavePlayerArchive】分支: GM存档保护调用执行完成")
    else
        ugcprint("【DataCommands+S_SavePlayerArchive】错误: " .. tostring(err))
    end
    ugcprint("【DataCommands+S_SavePlayerArchive】=== [模拟真实离线统一存档]完毕：" .. (commandSucceeded and "成功" or "失败") .. " ===")
    return commandSucceeded
end

--- 服务端：手动触发玩家读档恢复
--- 从跨局存档读取宠物数据，重新生成宠物Actor并恢复玩家Pawn属性
--- 读档完成后发送RefreshPetWarehouse事件通知客户端
--- 生效范围：服务器端
--- @param self table GM对象
--- @param param string|nil 参数（当前未使用）
--- @param PC userdata 玩家控制器
function DataCommands.S_LoadPlayerArchive(self, param, PC)
    ugcprint("【DataCommands+S_LoadPlayerArchive】=== 开始[模拟真实登录读档] ===")
    local isServer = UGCGameSystem.IsServer() -- 当前GM指令是否运行在服务端
    ugcprint("【DataCommands+S_LoadPlayerArchive】数据: self=" .. tostring(self) .. ", param=" .. tostring(param) .. ", PC=" .. tostring(PC) .. ", IsServer=" .. tostring(isServer))
    if isServer then
        ugcprint("【DataCommands+S_LoadPlayerArchive】分支: 服务端开始执行登录读档")
    else
        ugcprint("【DataCommands+S_LoadPlayerArchive】分支: 客户端不调用服务端读档API")
        ugcprint("【DataCommands+S_LoadPlayerArchive】=== [模拟真实登录读档]完毕：非服务端 ===")
        return false
    end

    local commandSucceeded = false -- 本次GM模拟登录读档是否完成
    local success, err = pcall(function() -- GM读档、状态重置与客户端刷新的保护执行结果
        local controllerValid = PC and UGCObjectUtility.IsObjectValid(PC) or false -- 玩家控制器是否仍然有效
        ugcprint("【DataCommands+S_LoadPlayerArchive】数据: controllerValid=" .. tostring(controllerValid))
        if controllerValid then
            ugcprint("【DataCommands+S_LoadPlayerArchive】分支: 玩家控制器有效")
        else
            ugcprint("【DataCommands+S_LoadPlayerArchive】错误: 玩家控制器为空或已失效")
            return
        end

        local PlayerPawn = PC.Pawn -- 当前控制器关联的玩家Pawn，模拟登录时用于恢复玩家属性
        local playerUID = UGCGameSystem.GetUIDByPlayerController(PC) -- 当前GM目标玩家UID
        ugcprint("【DataCommands+S_LoadPlayerArchive】数据: PlayerPawn=" .. tostring(PlayerPawn) .. ", playerUID=" .. tostring(playerUID) .. ", HasAuthority=" .. tostring(PC:HasAuthority()))
        local loadResult, loadSummary = PetActorDic.LoadPlayerArchive(PlayerPawn, PC) -- 登录读档结果与恢复摘要
        ugcprint("【DataCommands+S_LoadPlayerArchive】数据: loadResult=" .. tostring(loadResult) .. ", loadSummary=" .. tostring(loadSummary))
        if loadResult then
            local restoredPetCount = loadSummary and loadSummary.PetCount or 0 -- 本次实际恢复的宠物数量
            local restoredPlayerAttributes = loadSummary and loadSummary.HasPlayerAttributes or false -- 本次是否恢复了玩家属性表
            local emptyArchive = loadSummary and loadSummary.EmptyArchive or false -- 本次是否属于无历史存档的新玩家空档
            ugcprint("【DataCommands+S_LoadPlayerArchive】数据: restoredPetCount=" .. tostring(restoredPetCount) .. ", restoredPlayerAttributes=" .. tostring(restoredPlayerAttributes) .. ", emptyArchive=" .. tostring(emptyArchive))
            if restoredPetCount > 0 or restoredPlayerAttributes then
                ugcprint("【DataCommands+S_LoadPlayerArchive】分支: 存档包含业务数据，宠物与玩家属性按摘要恢复完成")
            else
                ugcprint("【DataCommands+S_LoadPlayerArchive】分支: 存档不含宠物和玩家属性，已准确恢复为空运行时状态")
            end
            local resetAfterLoad = ControllerExitGame.ResetPlayerArchiveSaveState(playerUID, "GMManualLoadAfter") -- 模拟新一轮登录后允许真实离线保存
            ugcprint("【DataCommands+S_LoadPlayerArchive】数据: resetAfterLoad=" .. tostring(resetAfterLoad))
            UGCGameSystem.SendModeCustomEvent("RefreshPetWarehouse", PC)
            ugcprint("【DataCommands+S_LoadPlayerArchive】分支: 已发送RefreshPetWarehouse事件到客户端")
            commandSucceeded = true
        else
            ugcprint("【DataCommands+S_LoadPlayerArchive】错误: 读档恢复失败, loadSummary=" .. tostring(loadSummary))
        end
    end)

    if success then
        ugcprint("【DataCommands+S_LoadPlayerArchive】分支: GM读档保护调用执行完成")
    else
        ugcprint("【DataCommands+S_LoadPlayerArchive】错误: " .. tostring(err))
    end
    ugcprint("【DataCommands+S_LoadPlayerArchive】=== [模拟真实登录读档]完毕：" .. (commandSucceeded and "成功" or "失败") .. " ===")
    return commandSucceeded
end

--- 客户端：清空玩家跨局存档数据
--- 调用 ClearPlayerArchiveData API 清空全部存档数据（含宠物/签到等）
--- 生效范围：客户端（API为客户端接口）
--- @param self table GM对象
--- @param param string|nil 参数（当前未使用）
--- @param PC userdata 玩家控制器
function DataCommands.C_ClearPlayerArchiveData(self, param, PC)
    ugcprint("【DataCommands+C_ClearPlayerArchiveData】=== 开始清空玩家存档(客户端) ===")

    local success, err = pcall(function()
        UGCPlayerStateSystem.ClearPlayerArchiveData()
        ugcprint("【DataCommands+C_ClearPlayerArchiveData】ClearPlayerArchiveData 调用完成")
    end)

    if not success then
        ugcprint("【DataCommands+C_ClearPlayerArchiveData】错误: " .. tostring(err))
    end

    ugcprint("【DataCommands+C_ClearPlayerArchiveData】=== 客户端清空存档操作执行完毕 ===")
end

--- 服务端：兜底清空玩家存档
--- 服务端覆盖写入空存档数据，同时清零运行时宠物属性
--- 生效范围：服务器端
--- @param self table GM对象
--- @param param string|nil 参数（当前未使用）
--- @param PC userdata 玩家控制器
function DataCommands.S_ClearPlayerArchiveData(self, param, PC)
    ugcprint("【DataCommands+S_ClearPlayerArchiveData】=== 开始清空玩家存档(服务端兜底) ===")

    if not UGCGameSystem.IsServer() then
        ugcprint("【DataCommands+S_ClearPlayerArchiveData】当前不是服务器端，跳过")
        return
    end

    local success, err = pcall(function()
        local playerUID = UGCGameSystem.GetUIDByPlayerController(PC)
        ugcprint("【DataCommands+S_ClearPlayerArchiveData】获取玩家UID成功, playerUID=" .. tostring(playerUID))

        -- 覆盖写入空存档
        local emptyData = { PetData = {}, PlayerAttributes = {} }
        local bRet = UGCPlayerStateSystem.SavePlayerArchiveData(playerUID, emptyData)
        ugcprint("【DataCommands+S_ClearPlayerArchiveData】空存档写入结果=" .. tostring(bRet))

        -- 清空控制器中的宠物数据数组
        if PC.PetDataStrct then
            while #PC.PetDataStrct > 0 do
                PC.PetDataStrct:RemoveAt(1)
            end
            ugcprint("【DataCommands+S_ClearPlayerArchiveData】已清空PetDataStrct")
        end
        if PC.WarehouseData then
            while #PC.WarehouseData > 0 do
                PC.WarehouseData:RemoveAt(1)
            end
            ugcprint("【DataCommands+S_ClearPlayerArchiveData】已清空WarehouseData")
        end

        -- 清零玩家Pawn运行时属性（使用安全获取，防控制器销毁期间Pawn已清理）
        local PlayerPawn = PC.Pawn
        if PlayerPawn then
            for _, attrName in ipairs(PlayerAttrNames) do
                pcall(function()
                    UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, attrName, 0)
                end)
            end
            ugcprint("【DataCommands+S_ClearPlayerArchiveData】玩家Pawn运行时属性已清零")
        else
            ugcprint("【DataCommands+S_ClearPlayerArchiveData】警告: 未获取到有效Pawn，跳过运行时属性清零")
        end
    end)

    if not success then
        ugcprint("【DataCommands+S_ClearPlayerArchiveData】错误: " .. tostring(err))
    end

    ugcprint("【DataCommands+S_ClearPlayerArchiveData】=== 服务端兜底清空操作执行完毕 ===")
end

--- 服务端：手动触发月卡/季卡每日登录检测
--- 直接调用 PlayerGetMSCard:Execute() 复用现有登录检测逻辑
--- 生效范围：服务器端
--- @param self table GM对象
--- @param param string|nil 参数（未使用）
--- @param PC userdata 玩家控制器
function DataCommands.S_CheckMonthlySeasonCard(self, param, PC)
    ugcprint("【DataCommands+S_CheckMonthlySeasonCard】=== 开始月卡/季卡每日检测 ===")

    if not UGCGameSystem.IsServer() then
        ugcprint("【DataCommands+S_CheckMonthlySeasonCard】当前不是服务器端，跳过")
        return
    end

    local success, err = pcall(function()
        if not PC then
            ugcprint("【DataCommands+S_CheckMonthlySeasonCard】错误: 玩家控制器无效")
            return
        end

        local PlayerKey = UGCGameSystem.GetPlayerKeyByPlayerController(PC)
        if not PlayerKey or PlayerKey < 0 then
            ugcprint("【DataCommands+S_CheckMonthlySeasonCard】错误: 无法获取PlayerKey")
            return
        end

        -- 设置 PlayerKey 后直接调用现成的 Execute 逻辑
        PlayerGetMSCard.PlayerKey = PlayerKey
        PlayerGetMSCard:Execute()
        ugcprint("【DataCommands+S_CheckMonthlySeasonCard】PlayerGetMSCard:Execute() 调用完成")
    end)

    if not success then
        ugcprint("【DataCommands+S_CheckMonthlySeasonCard】错误: " .. tostring(err))
    end

    ugcprint("【DataCommands+S_CheckMonthlySeasonCard】=== 月卡/季卡每日检测完毕 ===")
end

return DataCommands
