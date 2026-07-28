local CF_KHDRPC = require("Script.Blueprint.CF_KHDRPC")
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
                ugcprint("【PetCommands+InitializeTestPetAttributes】分支: 已通过StatusChange初始化测试宠物属性, Attribute=" .. tostring(attributeName) .. ", Result=" .. tostring(statusChangeResult))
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
    ugcprint("【PetCommands+RegisterTestPet】=== 开始[注册GM测试宠物] ===")
    local controllerValid = PC ~= nil -- GM目标玩家控制器是否存在
    local petActorValid = IsValidActor(petActor) -- GM测试宠物Actor是否有效
    ugcprint("【PetCommands+RegisterTestPet】数据: PC=" .. tostring(PC) .. ", petActor=" .. tostring(petActor) .. ", displayName=" .. tostring(displayName) .. ", texturePath=" .. tostring(texturePath) .. ", controllerValid=" .. tostring(controllerValid) .. ", petActorValid=" .. tostring(petActorValid))
    if not PC or not IsValidActor(petActor) then
        ugcprint("【PetCommands+RegisterTestPet】错误: PC为空或宠物Actor无效")
        ugcprint("【PetCommands+RegisterTestPet】=== [注册GM测试宠物]完毕：失败 ===")
        return nil
    else
        ugcprint("【PetCommands+RegisterTestPet】分支: PC与宠物Actor有效，开始写入三个宠物数组")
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
    ugcprint("【PetCommands+RegisterTestPet】数据: petIndex=" .. tostring(petIndex) .. ", resolvedDisplayName=" .. tostring(resolvedDisplayName) .. ", resolvedTexturePath=" .. tostring(resolvedTexturePath) .. ", locationOk=" .. tostring(locationOk) .. ", resolvedLocation=" .. tostring(resolvedLocation))

    AppendArrayValue(petDataArr, petActor)
    AppendArrayValue(warehouseData, {
        PetActor = petActor,
        Name = resolvedDisplayName,
        TexturePath = resolvedTexturePath,
        UI3D = "",
    })
    AppendArrayValue(petDataStruct, {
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
    })

    ugcprint("【PetCommands+RegisterTestPet】数据: PetDataArrCount=" .. tostring(GetArrayCount(petDataArr)) .. ", WarehouseDataCount=" .. tostring(GetArrayCount(warehouseData)) .. ", PetDataStrctCount=" .. tostring(GetArrayCount(petDataStruct)))
    ugcprint("【PetCommands+RegisterTestPet】=== [注册GM测试宠物]完毕：成功 ===")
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
    ugcprint("【PetCommands+S_SpawnTestPet】=== 开始[生成可存档GM测试宠物] ===")
    local isServer = UGCGameSystem.IsServer() -- 当前GM指令是否运行在服务端
    ugcprint("【PetCommands+S_SpawnTestPet】数据: self=" .. tostring(self) .. ", param=" .. tostring(param) .. ", PC=" .. tostring(PC) .. ", IsServer=" .. tostring(isServer))
    if isServer then
        ugcprint("【PetCommands+S_SpawnTestPet】分支: 服务端开始生成测试宠物")
    else
        ugcprint("【PetCommands+S_SpawnTestPet】分支: 客户端不生成服务端权威宠物")
        ugcprint("【PetCommands+S_SpawnTestPet】=== [生成可存档GM测试宠物]完毕：非服务端 ===")
        return false
    end

    if PC and PC.SpawnPet then
        ugcprint("【PetCommands+S_SpawnTestPet】分支: 玩家控制器及SpawnPet函数有效")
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
        ugcprint("【PetCommands+S_SpawnTestPet】分支: 测试宠物生成并注册成功")
    end

    PC.LastSpawnedTestPet = petActor
    PC.LastSpawnedTestPetIndex = petIndexOrError

    ugcprint("【PetCommands+S_SpawnTestPet】数据: " .. BuildSpawnLog("S_SpawnTestPet", petActor, petIndexOrError))
    ugcprint("【PetCommands+S_SpawnTestPet】=== [生成可存档GM测试宠物]完毕：成功 ===")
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
    ugcprint("【PetCommands+S_ClearOwnedPetIds】=== 开始[清空已拥有宠物Id] ===")
    ugcprint("【PetCommands+S_ClearOwnedPetIds】PC=" .. tostring(PC))

    if not PC then
        ugcprint("【PetCommands+S_ClearOwnedPetIds】错误: PC为空")
        return
    end

    local oldCount = #(PC._ownedPetIds or {})
    PC._ownedPetIds = {}
    ugcprint("【PetCommands+S_ClearOwnedPetIds】已清空 _ownedPetIds，原数量=" .. tostring(oldCount) .. ", 当前数量=0")
    ugcprint("【PetCommands+S_ClearOwnedPetIds】=== [清空已拥有宠物Id]完毕 ===")
end

return PetCommands
