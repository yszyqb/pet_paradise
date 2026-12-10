local DataCommands = {}

local ControllerExitGame = require("Script.gamemode.ControllerExitGame") -- 统一最终存档与UID级幂等状态管理模块
local PetActorDic = require("Script.gamemode.PetActorDic")
local PlayerGetMSCard = require("Script.gamemode.PlayerGetMSCard")
local PlayerExitGame = require("Script.gamemode.PlayerExitGame") -- 玩家属性统一名单，与存档/读档/监听保持一致
local ExpLevelUp = require("Script.gamemode.ExpLevelUp") -- GM 清档成功后废止旧权威进度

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
    --[[ output log disabled ]]
    local isServer = UGCGameSystem.IsServer() -- 当前GM指令是否运行在服务端
    --[[ output log disabled ]]
    if isServer then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return false
    end

    local commandSucceeded = false -- 本次GM模拟存档是否完成
    local success, err = pcall(function() -- GM统一存档与运行时属性重置的保护执行结果
        local controllerValid = PC and UGCObjectUtility.IsObjectValid(PC) or false -- 玩家控制器是否仍然有效
        --[[ output log disabled ]]
        if controllerValid then
            --[[ output log disabled ]]
        else
            ugcprint("【DataCommands+S_SavePlayerArchive】错误: 玩家控制器为空或已失效")
            return
        end

        local PlayerPawn = PC.Pawn -- 当前控制器关联的玩家Pawn，供统一存档抓取最新属性
        local playerUID = UGCGameSystem.GetUIDByPlayerController(PC) -- 当前GM目标玩家UID
        --[[ output log disabled ]]
        if PlayerPawn then
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end

        local resetBeforeSave = ControllerExitGame.ResetPlayerArchiveSaveState(playerUID, "GMManualSaveBefore") -- 清除上一次GM保存留下的Saved状态
        --[[ output log disabled ]]
        local saveResult, saveReason = ControllerExitGame.SaveAllPlayerArchive(PC, PlayerPawn, "GMManualOfflineSimulation") -- 与真实Controller离线一致的统一最终保存结果
        --[[ output log disabled ]]
        if saveResult then
            --[[ output log disabled ]]
            if PlayerPawn then
                --[[ output log disabled ]]
                for _, attrName in ipairs(PlayerAttrNames) do -- 遍历本次GM读档验证需要重置的玩家属性名
                    local resetAttrOk, resetAttrError = pcall(function() -- 当前玩家属性清零结果与错误信息
                        UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, attrName, 0)
                    end)
                    if resetAttrOk then
                        --[[ output log disabled ]]
                    else
                        ugcprint("【DataCommands+S_SavePlayerArchive】错误: 属性清零失败, attrName=" .. tostring(attrName) .. ", Error=" .. tostring(resetAttrError))
                    end
                end
            else
                --[[ output log disabled ]]
            end
            local resetAfterSave = ControllerExitGame.ResetPlayerArchiveSaveState(playerUID, "GMManualSaveAfter") -- 允许GM测试后真实离线再次保存最新数据
            --[[ output log disabled ]]
            commandSucceeded = true
        else
            ugcprint("【DataCommands+S_SavePlayerArchive】错误: 统一最终存档失败, saveReason=" .. tostring(saveReason))
        end
    end)

    if success then
        --[[ output log disabled ]]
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
    --[[ output log disabled ]]
    local isServer = UGCGameSystem.IsServer() -- 当前GM指令是否运行在服务端
    --[[ output log disabled ]]
    if isServer then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return false
    end

    local commandSucceeded = false -- 本次GM模拟登录读档是否完成
    local success, err = pcall(function() -- GM读档、状态重置与客户端刷新的保护执行结果
        local controllerValid = PC and UGCObjectUtility.IsObjectValid(PC) or false -- 玩家控制器是否仍然有效
        --[[ output log disabled ]]
        if controllerValid then
            --[[ output log disabled ]]
        else
            ugcprint("【DataCommands+S_LoadPlayerArchive】错误: 玩家控制器为空或已失效")
            return
        end

        local PlayerPawn = PC.Pawn -- 当前控制器关联的玩家Pawn，模拟登录时用于恢复玩家属性
        local playerUID = UGCGameSystem.GetUIDByPlayerController(PC) -- 当前GM目标玩家UID
        --[[ output log disabled ]]
        local loadResult, loadSummary = PetActorDic.LoadPlayerArchive(PlayerPawn, PC) -- 登录读档结果与恢复摘要
        --[[ output log disabled ]]
        if loadResult then
            local restoredPetCount = loadSummary and loadSummary.PetCount or 0 -- 本次实际恢复的宠物数量
            local restoredPlayerAttributes = loadSummary and loadSummary.HasPlayerAttributes or false -- 本次是否恢复了玩家属性表
            local emptyArchive = loadSummary and loadSummary.EmptyArchive or false -- 本次是否属于无历史存档的新玩家空档
            --[[ output log disabled ]]
            if restoredPetCount > 0 or restoredPlayerAttributes then
                --[[ output log disabled ]]
            else
                --[[ output log disabled ]]
            end
            local resetAfterLoad = ControllerExitGame.ResetPlayerArchiveSaveState(playerUID, "GMManualLoadAfter") -- 模拟新一轮登录后允许真实离线保存
            --[[ output log disabled ]]
            UGCGameSystem.SendModeCustomEvent("RefreshPetWarehouse", PC)
            --[[ output log disabled ]]
            commandSucceeded = true
        else
            ugcprint("【DataCommands+S_LoadPlayerArchive】错误: 读档恢复失败, loadSummary=" .. tostring(loadSummary))
        end
    end)

    if success then
        --[[ output log disabled ]]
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
    --[[ output log disabled ]]

    local success, err = pcall(function()
        UGCPlayerStateSystem.ClearPlayerArchiveData()
        ugcprint("【DataCommands+C_ClearPlayerArchiveData】ClearPlayerArchiveData 调用完成")
    end)

    if not success then
        ugcprint("【DataCommands+C_ClearPlayerArchiveData】错误: " .. tostring(err))
    end

    --[[ output log disabled ]]
end

--- 服务端：兜底清空玩家存档
--- 服务端覆盖写入空存档数据，同时清零运行时宠物属性
--- 生效范围：服务器端
--- @param self table GM对象
--- @param param string|nil 参数（当前未使用）
--- @param PC userdata 玩家控制器
function DataCommands.S_ClearPlayerArchiveData(self, param, PC)
    --[[ output log disabled ]]

    if not UGCGameSystem.IsServer() then
        --[[ output log disabled ]]
        return
    end

    local success, err = pcall(function()
        local playerUID = PC and UGCGameSystem.GetUIDByPlayerController(PC) or nil
        if not playerUID then
            error("无法获取玩家UID，未清档")
        end

        -- 同 UID 冻结退出批次未确认交接或玩家已进入退出封口时，清档必须等待：零清理、零提交。
        if (PC and PC._ArchiveExitStarted == true) or ControllerExitGame.HasUnresolvedPendingExitArchive(playerUID) then
            error("玩家已封口或退出冻结批次未确认交接，禁止清档")
        end

        -- 覆盖写入空存档；空档提交 throw/false 时保留原数组、账本与权威进度并失败。
        local emptyData = { PetData = {}, PlayerAttributes = {} }
        local bRet = UGCPlayerStateSystem.SavePlayerArchiveData(playerUID, emptyData)
        if bRet == false then
            error("空档提交明确失败，保留原数据与权威进度")
        end

        -- 现接口已成功后才废止旧权威 entry/pending，再清运行时；允许新宠重新登记，旧 Actor 不可复活。
        ExpLevelUp.ClearControllerProgress(PC, "GM_ClearArchiveSuccess")

        -- 清空控制器中的宠物数据数组
        if PC.PetDataStrct then
            while #PC.PetDataStrct > 0 do
                PC.PetDataStrct:RemoveAt(1)
            end
            --[[ output log disabled ]]
        end
        if PC.WarehouseData then
            while #PC.WarehouseData > 0 do
                PC.WarehouseData:RemoveAt(1)
            end
            --[[ output log disabled ]]
        end

        -- 清零玩家Pawn运行时属性（使用安全获取，防控制器销毁期间Pawn已清理）
        local PlayerPawn = PC.Pawn
        if PlayerPawn then
            for _, attrName in ipairs(PlayerAttrNames) do
                pcall(function()
                    UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, attrName, 0)
                end)
            end
            --[[ output log disabled ]]
        else
            ugcprint("【DataCommands+S_ClearPlayerArchiveData】警告: 未获取到有效Pawn，跳过运行时属性清零")
        end
    end)

    if not success then
        ugcprint("【DataCommands+S_ClearPlayerArchiveData】错误: " .. tostring(err))
    end

    --[[ output log disabled ]]
end

--- 服务端：手动触发月卡/季卡每日登录检测
--- 直接调用 PlayerGetMSCard:Execute() 复用现有登录检测逻辑
--- 生效范围：服务器端
--- @param self table GM对象
--- @param param string|nil 参数（未使用）
--- @param PC userdata 玩家控制器
function DataCommands.S_CheckMonthlySeasonCard(self, param, PC)
    --[[ output log disabled ]]

    if not UGCGameSystem.IsServer() then
        --[[ output log disabled ]]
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
        --[[ output log disabled ]]
    end)

    if not success then
        ugcprint("【DataCommands+S_CheckMonthlySeasonCard】错误: " .. tostring(err))
    end

    --[[ output log disabled ]]
end

return DataCommands
