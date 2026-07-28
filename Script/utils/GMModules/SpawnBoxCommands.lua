local Context = require("Script.utils.GMModules.Context")

local SpawnBoxCommands = {}

--- 在玩家当前位置生成SpawnBox管理器，并打印位置信息
function SpawnBoxCommands.S_SpawnSpawnBox(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local PlayerCharacter = Context.GetPlayerCharacterByPC(PC)
    if not PlayerCharacter then
        ugcprint("[S_SpawnSpawnBox] 找不到玩家角色")
        return
    end

    -- 获取玩家位置
    local PlayerLocation = PlayerCharacter:K2_GetActorLocation()
    ugcprint(string.format("[S_SpawnSpawnBox] 玩家当前位置: X=%.2f, Y=%.2f, Z=%.2f",
        PlayerLocation.X, PlayerLocation.Y, PlayerLocation.Z))

    -- 加载SpawnBox蓝图类
    local BoxPath = UGCGameSystem.GetUGCResourcesFullPath("Asset/Blueprint/Prefabs/LevelEntities/SpawnBox_Blueprint.SpawnBox_Blueprint_C")
    local BoxClass = UGCObjectUtility.LoadClass(BoxPath)
    if not BoxClass then
        ugcprint("[S_SpawnSpawnBox] 加载SpawnBox蓝图类失败")
        return
    end

    -- 在玩家位置偏移生成（Z+100避免卡地）
    local SpawnLocation = {
        X = PlayerLocation.X,
        Y = PlayerLocation.Y,
        Z = PlayerLocation.Z + 100.0
    }
    local SpawnRotation = { Pitch = 0, Yaw = 0, Roll = 0 }
    local SpawnScale = { X = 1.0, Y = 1.0, Z = 1.0 }

    local NewBox = UGCActorComponentUtility.SpawnActor(
        PC, BoxClass, SpawnLocation, SpawnRotation, SpawnScale, nil
    )

    if NewBox then
        ugcprint(string.format("[S_SpawnSpawnBox] SpawnBox管理器生成成功！位置: X=%.2f, Y=%.2f, Z=%.2f",
            SpawnLocation.X, SpawnLocation.Y, SpawnLocation.Z))
        ugcprint(string.format("[S_SpawnSpawnBox] 提示: SpawnBox已在玩家附近生成，自动开始管理TargetDummy标靶"))
    else
        ugcprint("[S_SpawnSpawnBox] SpawnBox管理器生成失败")
    end
end

--- 设置玩家战力，直接触发对应等级的武器更换
--- 格式: 战力值（如 5000）
function SpawnBoxCommands.S_SetCombatPower(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end

    local combatPower = tonumber(param)
    if not combatPower or combatPower < 0 then
        ugcprint("[S_SetCombatPower] 无效的战力值: " .. tostring(param))
        return
    end

    if not PC or not PC.ApplyWeaponByCombatPower then
        ugcprint("[S_SetCombatPower] 获取玩家Controller失败")
        return
    end

    ugcprint(string.format("[S_SetCombatPower] 设置战力=%d，触发武器更换", combatPower))

    -- 先保存战力到 Controller 侧车变量
    PC._combatPower = combatPower

    -- 再写入 Pawn 的属性系统，供 UGCGlobalDamageCalculation 读取
    local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(PC)
    if Pawn then
        local setOk, setErr = pcall(UGCAttributeSystem.SetGameAttributeValue, Pawn, "CP", combatPower)
        local readBack = UGCAttributeSystem.GetGameAttributeValue(Pawn, "CP") or -1
        ugcprint(string.format("[S_SetCombatPower] CP属性写入Pawn: setOk=%s, readBack=%d, 期望=%d",
            tostring(setOk), readBack, combatPower))
    end

    PC:ApplyWeaponByCombatPower(combatPower)
end

return SpawnBoxCommands
