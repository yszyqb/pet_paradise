local BackgroundMusicCommands = {}

--- 客户端GM：切换当前玩家的背景音乐。
--- @param self table GM对象
--- @param param string|nil 未使用
--- @param PC UGCPlayerController_C 当前玩家控制器
function BackgroundMusicCommands.C_ToggleBackgroundMusic(self, param, PC)
    local playerController = PC
    if not playerController then
        ugcprint("【BackgroundMusicCommands+C_ToggleBackgroundMusic】错误: 当前玩家控制器为空")
        return
    end

    local enabled = _G.GM_BackgroundMusicEnabled ~= false
    local nextEnabled = not enabled
    local toggleOk, toggleResult = pcall(function()
        return playerController:SetGMBackgroundMusicEnabled(nextEnabled)
    end)
    if not toggleOk then
        ugcprint("【BackgroundMusicCommands+C_ToggleBackgroundMusic】切换失败, Error=" .. tostring(toggleResult))
        return
    end

    ugcprint("【BackgroundMusicCommands+C_ToggleBackgroundMusic】背景音乐已" .. (nextEnabled and "开启" or "关闭") .. ", Result=" .. tostring(toggleResult))
end

return BackgroundMusicCommands
