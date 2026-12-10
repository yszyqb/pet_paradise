local CF_KHDRPC = require("Script.Blueprint.CF_KHDRPC")
local ExpLevelUp = require("Script.gamemode.ExpLevelUp") -- GM 新宠经验权威登记入口
local Context = require("Script.utils.GMModules.Context")

local PetCommands = {}

local DEFAULT_TEST_PET_PATH = "Asset/Blueprint/Prefabs/Monsters/Dog/DogA.DogA_C"
local DEFAULT_TEST_PET_TEXTURE_PATH = "Asset/PhotoUI/Currency/BackPackCurrency_V2.BackPackCurrency_V2"
local DEFAULT_TEST_PET_NAME = "Test Pet"
local DEFAULT_TEST_PET_OFFSET = { X = 120, Y = 80, Z = 10 }
local DEFAULT_TEST_PET_ROTATION = { X = 0, Y = 0, Z = 0 }
local DEFAULT_TEST_PET_SCALE = { X = 1, Y = 1, Z = 1 }
local DEFAULT_TEST_PET_ATTRIBUTES = {
    HP = 100,
    Level = 1,
    Experience = 0,
    ExpMax = 100,
    Hunger = 100,
    Mood = 100,
    Cleanliness = 100,
    Behavior = 1,
    Size = 1,
    WorkCount = 0,
}

local function IsValidActor(actor)
    if not actor then
        return false
    end

    if UE and UE.IsValid then
        local ok, valid = pcall(function()
            return UE.IsValid(actor)
        end)
        if ok then
            return valid == true
        end
    end

    return true
end

local function MakeVector(X, Y, Z)
    return {
        X = X,
        Y = Y,
        Z = Z,
        x = X,
        y = Y,
        z = Z,
    }
end

local function GetArrayCount(arrayValue)
    if not arrayValue then
        return 0
    end

    local ok, count = pcall(function()
        return #arrayValue
    end)
    if ok and type(count) == "number" then
        return count
    end

    if arrayValue.Num then
        local numOk, num = pcall(function()
            return arrayValue:Num()
        end)
        if numOk and type(num) == "number" then
            return num
        end
    end

    return 0
end

local function EnsureArrayField(owner, fieldName)
    if not owner[fieldName] then
        owner[fieldName] = {}
    end

    return owner[fieldName]
end

local function AppendArrayValue(arrayValue, value)
    if arrayValue.Add then
        local ok = pcall(function()
            arrayValue:Add(value)
        end)
        if ok then
            return
        end
    end

    table.insert(arrayValue, value)
end

local function BuildTestPetSpawnLocation(playerPawn, offset)
    if not IsValidActor(playerPawn) then
        return nil
    end

    local ok, playerLocation = pcall(function()
        return playerPawn:K2_GetActorLocation()
    end)
    if not ok or not playerLocation then
        return nil
    end

    offset = offset or DEFAULT_TEST_PET_OFFSET
    return MakeVector(
        (playerLocation.X or playerLocation.x or 0) + (offset.X or offset.x or 0),
        (playerLocation.Y or playerLocation.y or 0) + (offset.Y or offset.y or 0),
        (playerLocation.Z or playerLocation.z or 0) + (offset.Z or offset.z or 0)
    )
end

local function InitializeTestPetAttributes(petActor)
    if not IsValidActor(petActor) then
        return
    end

    local petStatusAttributes = { -- 需要统一通过Pet:StatusChange修改的四项宠物状态
        HP = true,
        Hunger = true,
        Mood = true,
        Cleanliness = true,
    }
    for attributeName, attributeValue in pairs(DEFAULT_TEST_PET_ATTRIBUTES) do
        if petStatusAttributes[attributeName] then
            local currentValue = tonumber(UGCAttributeSystem.GetGameAttributeValue(petActor, attributeName)) or 0 -- 测试宠物初始化前的状态值
            local statusChangeOk, statusChangeResult = pcall(function()
                if not petActor.StatusChange then
                    ugcprint("【PetCommands+InitializeTestPetAttributes】错误: 测试宠物缺少StatusChange，拒绝直接写入四项属性, Attribute=" .. tostring(attributeName))
                    error("petActor.StatusChange不存在")
                end
                return petActor:StatusChange(attributeValue - currentValue, attributeName)
            end)
            if not statusChangeOk or statusChangeResult == false then
                ugcprint("【PetCommands+InitializeTestPetAttributes】错误: 通过StatusChange初始化测试宠物属性失败, Attribute=" .. tostring(attributeName) .. ", Error=" .. tostring(statusChangeResult))
            else
                --[[ output log disabled ]]
            end
        else
            local setOk, setError = pcall(function()
                UGCAttributeSystem.SetGameAttributeValue(petActor, attributeName, attributeValue)
            end)
            if not setOk then
                ugcprint("【PetCommands+InitializeTestPetAttributes】错误: 初始化非状态属性失败, Attribute=" .. tostring(attributeName) .. ", Error=" .. tostring(setError))
            end
        end
    end
end

local function SyncTestPetOwner(petActor, playerPawn)
    if not IsValidActor(petActor) or not IsValidActor(playerPawn) then
        return
    end

    pcall(function()
        UGCActorComponentUtility.SetOwner(petActor, playerPawn)
    end)
    pcall(function()
        petActor.Owner = playerPawn
    end)
    pcall(function()
        petActor.Player = playerPawn
    end)
end

local function RegisterTestPet(PC, petActor, displayName, texturePath)
    --[[ output log disabled ]]
    local controllerValid = PC ~= nil -- GM目标玩家控制器是否存在
    local petActorValid = IsValidActor(petActor) -- GM测试宠物Actor是否有效
    --[[ output log disabled ]]
    if not PC or not IsValidActor(petActor) then
        ugcprint("【PetCommands+RegisterTestPet】错误: PC为空或宠物Actor无效")
        ugcprint("【PetCommands+RegisterTestPet】=== [注册GM测试宠物]完毕：失败 ===")
        return nil
    else
        --[[ output log disabled ]]
    end

    local warehouseData = EnsureArrayField(PC, "WarehouseData") -- 当前玩家控制器的宠物仓库数组
    local petDataArr = EnsureArrayField(PC, "PetDataArr") -- 当前玩家控制器的宠物Actor追踪数组
    local petDataStruct = EnsureArrayField(PC, "PetDataStrct") -- 当前玩家控制器的宠物存档结构数组
    local petIndex = GetArrayCount(warehouseData) + 1 -- 新测试宠物在仓库中的一基索引
    local resolvedDisplayName = displayName or string.format("%s_%d", DEFAULT_TEST_PET_NAME, petIndex) -- 测试宠物最终显示名称
    local resolvedTexturePath = texturePath or DEFAULT_TEST_PET_TEXTURE_PATH -- 测试宠物最终纹理相对路径
    local locationOk, actorLocation = pcall(function() -- 测试宠物当前位置读取结果与位置
        return petActor:K2_GetActorLocation()
    end)
    local resolvedLocation = locationOk and actorLocation or MakeVector(0, 0, 0) -- 测试宠物最终写入存档的生成位置
    --[[ output log disabled ]]

    AppendArrayValue(petDataArr, petActor)
    AppendArrayValue(warehouseData, {
        PetActor = petActor,
        Name = resolvedDisplayName,
        TexturePath = resolvedTexturePath,
        UI3D = "",
    })
    local testPetRecord = {
        Location = resolvedLocation,
        Path = DEFAULT_TEST_PET_PATH,
        PetActor = petActor,
        Name = resolvedDisplayName,
        TexturePath = resolvedTexturePath,
        Hunger = DEFAULT_TEST_PET_ATTRIBUTES.Hunger,
        Cleanliness = DEFAULT_TEST_PET_ATTRIBUTES.Cleanliness,
        Mood = DEFAULT_TEST_PET_ATTRIBUTES.Mood,
        HP = DEFAULT_TEST_PET_ATTRIBUTES.HP,
        Level = DEFAULT_TEST_PET_ATTRIBUTES.Level,
        Experience = DEFAULT_TEST_PET_ATTRIBUTES.Experience,
        Size = DEFAULT_TEST_PET_ATTRIBUTES.Size,
        Reducing = 0,
        EXPMax = DEFAULT_TEST_PET_ATTRIBUTES.ExpMax,
        Canwork = 1,
        Behavior = DEFAULT_TEST_PET_ATTRIBUTES.Behavior,
        WorkPerfectTime = 0,
    }
    AppendArrayValue(petDataStruct, testPetRecord)
    -- GM 新宠同样登记权威进度，首级上限保留本条记录的实际值。
    ExpLevelUp.RegisterProgress(PC, testPetRecord, petActor, testPetRecord.Level, testPetRecord.Experience, testPetRecord.EXPMax)

    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return petIndex
end

local function CreateTestPet(PC)
    if not PC or not PC.SpawnPet then
        return nil, "invalid_player_controller"
    end

    local playerPawn = Context.GetPlayerPawnByPC(PC)
    if not IsValidActor(playerPawn) then
        return nil, "missing_player_pawn"
    end

    local spawnLocation = BuildTestPetSpawnLocation(playerPawn, DEFAULT_TEST_PET_OFFSET)
    if not spawnLocation then
        return nil, "missing_spawn_location"
    end

    local petActor = PC:SpawnPet(
        DEFAULT_TEST_PET_PATH,
        spawnLocation,
        MakeVector(
            DEFAULT_TEST_PET_ROTATION.X,
            DEFAULT_TEST_PET_ROTATION.Y,
            DEFAULT_TEST_PET_ROTATION.Z
        ),
        MakeVector(
            DEFAULT_TEST_PET_SCALE.X,
            DEFAULT_TEST_PET_SCALE.Y,
            DEFAULT_TEST_PET_SCALE.Z
        )
    )
    if not IsValidActor(petActor) then
        return nil, "spawn_failed"
    end

    SyncTestPetOwner(petActor, playerPawn)
    InitializeTestPetAttributes(petActor)

    local petIndex = RegisterTestPet(PC, petActor)
    if petActor.ApplyBehaviorFollowState then
        pcall(function()
            petActor:ApplyBehaviorFollowState()
        end)
    end
    if PC.RefreshOwnedPetsFollow then
        PC:RefreshOwnedPetsFollow()
    end
    if PC.PetStateUI and petIndex and PC.OnItemSelected then
        CF_KHDRPC("OnItemSelected", PC, petIndex)
    end

    return petActor, petIndex
end

local function BuildSpawnLog(ActionName, petActor, petIndex)
    local location = nil
    local ok, result = pcall(function()
        return petActor:K2_GetActorLocation()
    end)
    if ok then
        location = result
    end

    if location then
        return string.format(
            "[%s] spawned owned test pet index=%s actor=%s at=(%.1f, %.1f, %.1f)",
            ActionName,
            tostring(petIndex),
            tostring(petActor),
            location.X or location.x or 0,
            location.Y or location.y or 0,
            location.Z or location.z or 0
        )
    end

    return string.format(
        "[%s] spawned owned test pet index=%s actor=%s",
        ActionName,
        tostring(petIndex),
        tostring(petActor)
    )
end

--- 服务端生成并注册一只可参与真实存读档链路的GM测试宠物。
--- @param self table GM对象
--- @param param string|nil GM参数
--- @param PC userdata 玩家控制器
--- @return boolean 是否生成并注册成功
function PetCommands.S_SpawnTestPet(self, param, PC)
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

    if PC and PC.SpawnPet then
        --[[ output log disabled ]]
    else
        ugcprint("【PetCommands+S_SpawnTestPet】错误: 玩家控制器为空或缺少SpawnPet函数")
        ugcprint("【PetCommands+S_SpawnTestPet】=== [生成可存档GM测试宠物]完毕：失败 ===")
        return false
    end

    local petActor, petIndexOrError = CreateTestPet(PC) -- 新生成的测试宠物Actor及仓库索引或错误说明
    ugcprint("【PetCommands+S_SpawnTestPet】数据: petActor=" .. tostring(petActor) .. ", petIndexOrError=" .. tostring(petIndexOrError))
    if not petActor then
        ugcprint("【PetCommands+S_SpawnTestPet】错误: 测试宠物生成或注册失败, Reason=" .. tostring(petIndexOrError))
        ugcprint("【PetCommands+S_SpawnTestPet】=== [生成可存档GM测试宠物]完毕：失败 ===")
        return false
    else
        --[[ output log disabled ]]
    end

    PC.LastSpawnedTestPet = petActor
    PC.LastSpawnedTestPetIndex = petIndexOrError

    ugcprint("【PetCommands+S_SpawnTestPet】数据: " .. BuildSpawnLog("S_SpawnTestPet", petActor, petIndexOrError))
    --[[ output log disabled ]]
    return true
end

--- 服务端：清空玩家控制器上的 _ownedPetIds（已拥有宠物Id数组）
--- 用于宠物蛋购买调试，方便重复抽取同一宠物池的宠物
--- @param self table GM对象
--- @param param string|nil 参数（未使用）
--- @param PC userdata 玩家控制器
function PetCommands.S_ClearOwnedPetIds(self, param, PC)
    if not UGCGameSystem.IsServer() then
        return
    end
    --[[ output log disabled ]]
    --[[ output log disabled ]]

    if not PC then
        ugcprint("【PetCommands+S_ClearOwnedPetIds】错误: PC为空")
        return
    end

    local oldCount = #(PC._ownedPetIds or {})
    PC._ownedPetIds = {}
    --[[ output log disabled ]]
    --[[ output log disabled ]]
end

--- 服务端：为当前玩家的指定宠物增加经验，统一走权威 ExpLevelUp 结算入口。
--- 参数格式：宠物名,经验增量（正整数），例如 云球球,100；不支持负数、全体或指定其他玩家。
--- @param self table GM对象
--- @param param string|nil GM参数
--- @param PC userdata 玩家控制器
--- @return boolean 是否结算成功
function PetCommands.S_AddPetExperience(self, param, PC)
    if not UGCGameSystem.IsServer() then
        ugcprint("【PetCommands+S_AddPetExperience】错误: 非服务端调用，拒绝执行")
        return false
    end
    if not PC then
        ugcprint("【PetCommands+S_AddPetExperience】错误: 玩家控制器为空")
        return false
    end

    -- 解析 "宠物名,经验增量"，宠物名允许含空格，经验段必须为纯数字
    local petName, amountText = string.match(tostring(param or ""), "^%s*([^,]-)%s*,%s*([^,]-)%s*$")
    ugcprint("【PetCommands+S_AddPetExperience】数据: Param=" .. tostring(param)
        .. ", PetName=" .. tostring(petName) .. ", AmountText=" .. tostring(amountText))
    if not petName or petName == "" or not amountText or amountText == "" then
        ugcprint("【PetCommands+S_AddPetExperience】错误: 参数格式应为 宠物名,经验增量(正整数)，例如 云球球,100")
        return false
    end

    local amount = tonumber(amountText) -- 本次要增加的经验增量
    -- 拒绝 nil、NaN、inf、非正数与小数，并给出宽松上界防止溢出
    if not amount or amount ~= amount or amount <= 0 or amount >= 1e15 or math.floor(amount) ~= amount then
        ugcprint("【PetCommands+S_AddPetExperience】错误: 经验增量必须为有限正整数, AmountText=" .. tostring(amountText))
        return false
    end

    -- 定位目标宠物：仓库记录持有显示名与 PetActor，优先按显示名匹配
    local targetPet = nil -- 按名称命中的有效宠物Actor
    local nameMatchedButInvalid = false -- 名称命中但 PetActor 无效/尚未生成
    local warehouseCount = 0 -- 仓库宠物记录数（用于日志）
    local firstNames = {} -- 诊断用：前 3 个可用宠物名
    local seenNames = {} -- 诊断名去重表

    -- 主路径：PetDataArr 是 1 基、支持 # 的宠物 Actor 数组（GrayTestCommands.lua:24-38 已实测成功）
    local petDataArr = PC.PetDataArr -- 当前玩家宠物追踪数组（1 基，元素为宠物 Actor）
    if petDataArr then
        local ok, count = pcall(function()
            return #petDataArr
        end)
        if not ok or type(count) ~= "number" then
            count = 0
        end
        ugcprint("【PetCommands+S_AddPetExperience】数据: PetDataArrCount=" .. tostring(count))
        for i = 1, count do
            local pet = petDataArr[i]
            if pet then
                local nameOk, petActorName = pcall(function()
                    return pet.Name
                end)
                if nameOk and petActorName then
                    local n = tostring(petActorName)
                    -- 诊断名收集：最多 3 个且去重
                    if #firstNames < 3 and not seenNames[n] then
                        seenNames[n] = true
                        firstNames[#firstNames + 1] = n
                    end
                    if n == petName then
                        if IsValidActor(pet) then
                            targetPet = pet
                            break
                        end
                        nameMatchedButInvalid = true
                    end
                end
            end
        end
    end

    -- 兜底：遍历仓库记录（ULuaArrayHelper，必须冒号调用 :Num()），取 record.PetActor
    if not targetPet then
        local warehouseData = PC.WarehouseData -- ULuaArrayHelper，必须冒号调用 :Num()
        if warehouseData then
            local scanOk, scanErr = pcall(function()
                local numOk, count = pcall(function()
                    return warehouseData:Num()
                end)
                if numOk and type(count) == "number" then
                    warehouseCount = count
                    for i = 1, count do
                        local record = warehouseData[i]
                        if record then
                            local actorOk, actor = pcall(function()
                                return record.PetActor
                            end)
                            local nameOk, recordName = pcall(function()
                                return record.Name
                            end)
                            if nameOk and recordName then
                                local n = tostring(recordName)
                                if #firstNames < 3 and not seenNames[n] then
                                    seenNames[n] = true
                                    firstNames[#firstNames + 1] = n
                                end
                                if n == petName then
                                    if actorOk and IsValidActor(actor) then
                                        targetPet = actor
                                        break
                                    end
                                    nameMatchedButInvalid = true
                                end
                            end
                        end
                    end
                end
            end)
            if not scanOk then
                ugcprint("【PetCommands+S_AddPetExperience】错误: 遍历仓库宠物记录异常, PetName="
                    .. tostring(petName) .. ", Error=" .. tostring(scanErr))
            end
        end
    end
    if not targetPet then
        local availableNames = #firstNames > 0 and table.concat(firstNames, ",") or "无"
        if nameMatchedButInvalid then
            ugcprint("【PetCommands+S_AddPetExperience】错误: 宠物记录存在但 PetActor 无效或尚未生成, PetName="
                .. tostring(petName) .. ", WarehouseCount=" .. tostring(warehouseCount) .. ", 可用宠物: " .. availableNames)
        else
            ugcprint("【PetCommands+S_AddPetExperience】错误: 未找到指定名称的宠物, PetName="
                .. tostring(petName) .. ", WarehouseCount=" .. tostring(warehouseCount) .. ", 可用宠物: " .. availableNames)
        end
        return false
    end

    -- 权威结算：未登记 Actor 会在 ExpLevelUp 内部明确失败，此处不静默忽略
    local applied, detail = ExpLevelUp.ApplyExperience(PC, targetPet, amount)
    if not applied then
        ugcprint("【PetCommands+S_AddPetExperience】错误: 权威经验结算失败, PetName=" .. tostring(petName)
            .. ", Amount=" .. tostring(amount) .. ", Detail=" .. tostring(detail))
        return false
    end

    ugcprint("【PetCommands+S_AddPetExperience】成功: 已为宠物增加经验, PetName=" .. tostring(petName)
        .. ", Amount=" .. tostring(amount) .. ", Detail=" .. tostring(detail))
    return true
end

return PetCommands
