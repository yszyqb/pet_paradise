local OwnedPetHelper = {}
local ExpLevelUp = require("Script.gamemode.ExpLevelUp") -- 通用宠物登记后的经验权威入口

local function TryCall(callback, defaultValue)
    local ok, result = pcall(callback)
    if ok then
        return result
    end

    return defaultValue
end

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

local function GetArrayCount(arrayValue)
    if not arrayValue then
        return 0
    end

    local count = TryCall(function()
        return #arrayValue
    end, nil)
    if type(count) == "number" then
        return count
    end

    local num = TryCall(function()
        return arrayValue:Num()
    end, nil)
    if type(num) == "number" then
        return num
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
    if not arrayValue then
        return false
    end

    local added = TryCall(function()
        arrayValue:Add(value)
        return true
    end, false)
    if added then
        return true
    end

    table.insert(arrayValue, value)
    return true
end

local function NormalizeVector(vectorValue)
    if not vectorValue then
        return {
            X = 0,
            Y = 0,
            Z = 0,
            x = 0,
            y = 0,
            z = 0,
        }
    end

    local x = vectorValue.X or vectorValue.x or 0
    local y = vectorValue.Y or vectorValue.y or 0
    local z = vectorValue.Z or vectorValue.z or 0

    return {
        X = x,
        Y = y,
        Z = z,
        x = x,
        y = y,
        z = z,
    }
end

local function ResolveOwnerPawn(playerController, ownerPawn)
    if ownerPawn then
        return ownerPawn
    end

    ownerPawn = TryCall(function()
        return UGCGameSystem.GetPlayerPawnByPlayerController(playerController)
    end, nil)
    if ownerPawn then
        return ownerPawn
    end

    return TryCall(function()
        return UGCPlayerControllerSystem.GetPlayerCharacter(playerController)
    end, nil)
end

local function FindPetIndexByActor(arrayValue, petActor)
    if not arrayValue or not petActor then
        return nil
    end

    for index, value in pairs(arrayValue) do
        if value == petActor then
            return index
        end

        -- 数组元素可能是引擎 UStruct 句柄（userdata）或纯 Lua table，两种形态都按字段读取。
        local fieldOk, actorField = pcall(function()
            return value and (value.Actor or value.PetActor) or nil
        end)
        if fieldOk and actorField == petActor then
            return index
        end
    end

    return nil
end

local function SyncPetOwnerFields(petActor, ownerPawn)
    if not IsValidActor(petActor) or not ownerPawn then
        return
    end

    TryCall(function()
        UGCActorComponentUtility.SetOwner(petActor, ownerPawn)
    end)

    TryCall(function()
        petActor.Owner = ownerPawn
    end)

    TryCall(function()
        petActor.Player = ownerPawn
    end)
end

local function ApplyInitialAttributes(petActor, initialAttributes)
    if not IsValidActor(petActor) or type(initialAttributes) ~= "table" then
        return
    end

    local petStatusAttributes = { -- 需要统一通过Pet:StatusChange修改的四项宠物状态
        HP = true,
        Hunger = true,
        Mood = true,
        Cleanliness = true,
    }
    for attributeName, attributeValue in pairs(initialAttributes) do
        if petStatusAttributes[attributeName] then
            local currentValue = tonumber(TryCall(function()
                return UGCAttributeSystem.GetGameAttributeValue(petActor, attributeName)
            end, 0)) or 0 -- 宠物初始化前的当前状态值
            local statusChangeOk, statusChangeResult = pcall(function()
                if not petActor.StatusChange then
                    ugcprint("【OwnedPetHelper+ApplyInitialAttributes】错误: petActor缺少StatusChange，拒绝直接写入四项属性, Attribute=" .. tostring(attributeName))
                    error("petActor.StatusChange不存在")
                end
                return petActor:StatusChange(attributeValue - currentValue, attributeName)
            end)
            if not statusChangeOk or statusChangeResult == false then
                ugcprint("【OwnedPetHelper+ApplyInitialAttributes】错误: 通过StatusChange初始化宠物属性失败, Attribute=" .. tostring(attributeName) .. ", Error=" .. tostring(statusChangeResult))
            else
                --[[ output log disabled ]]
            end
        else
            TryCall(function()
                UGCAttributeSystem.SetGameAttributeValue(petActor, attributeName, attributeValue)
            end)
        end
    end
end

local function BuildPetRecord(petActor, options)
    local initialAttributes = options.initialAttributes or {}

    return {
        Location = NormalizeVector(options.spawnLocation),
        Path = options.path,
        Rotation = NormalizeVector(options.rotation),
        Scale = NormalizeVector(options.scale),
        Actor = petActor,
        PetActor = petActor,
        Name = options.displayName,
        TexturePath = options.texturePath or "",
        Hunger = initialAttributes.Hunger or 100,
        Cleanliness = initialAttributes.Cleanliness or 100,
        Mood = initialAttributes.Mood or 100,
        HP = initialAttributes.HP or 100,
        Level = initialAttributes.Level or 1,
        Experience = initialAttributes.Experience or 0,
        Size = initialAttributes.Size or 1,
        Reducing = initialAttributes.Reducing or 0,
        EXPMax = initialAttributes.EXPMax or initialAttributes.ExpMax or 100,
        ExpMax = initialAttributes.ExpMax or initialAttributes.EXPMax or 100,
        Canwork = initialAttributes.Canwork or 1,
        Behavior = initialAttributes.Behavior or 1,
        WorkCount = initialAttributes.WorkCount or 0,
    }
end

local function UpsertPetActorArray(playerController, petActor)
    local petActorArr = EnsureArrayField(playerController, "PetActorArr")
    local existingIndex = FindPetIndexByActor(petActorArr, petActor)
    if existingIndex then
        petActorArr[existingIndex] = petActor
        return existingIndex
    end

    AppendArrayValue(petActorArr, petActor)
    return GetArrayCount(petActorArr)
end

local function UpsertPetDataArray(playerController, petActor, petRecord)
    local petDataArr = EnsureArrayField(playerController, "PetDataArr")
    local existingIndex = FindPetIndexByActor(petDataArr, petActor)
    if existingIndex then
        petDataArr[existingIndex] = petRecord
        return existingIndex
    end

    AppendArrayValue(petDataArr, petRecord)
    return GetArrayCount(petDataArr)
end

local function UpsertWarehouseData(playerController, petActor, displayName, texturePath, ui3dName)
    local warehouseData = EnsureArrayField(playerController, "WarehouseData")
    local existingIndex = FindPetIndexByActor(warehouseData, petActor)
    if existingIndex then
        warehouseData[existingIndex] = {
            PetActor = petActor,
            Name = displayName,
            TexturePath = texturePath,
            UI3D = ui3dName,
        }
        return existingIndex
    end

    local usedAddWarehouseData = false
    if playerController.AddWarehouseData and warehouseData.Add then
        usedAddWarehouseData = TryCall(function()
            playerController:AddWarehouseData(petActor, displayName, texturePath, ui3dName)
            return true
        end, false) == true
    end

    if not usedAddWarehouseData then
        AppendArrayValue(warehouseData, {
            PetActor = petActor,
            Name = displayName,
            TexturePath = texturePath,
            UI3D = ui3dName,
        })
    end

    return GetArrayCount(warehouseData)
end

function OwnedPetHelper.RegisterOwnedPet(playerController, petActor, options)
    if not playerController or not IsValidActor(petActor) then
        return nil, "invalid_registration"
    end

    options = options or {}
    local petRecord = BuildPetRecord(petActor, options)

    local petIndex = UpsertWarehouseData(playerController, petActor, options.displayName, options.texturePath, options.ui3dName)
    UpsertPetActorArray(playerController, petActor)
    UpsertPetDataArray(playerController, petActor, petRecord)
    -- 通用登记入口同样进入权威表；重复登记同一实例只更新引用，不覆盖已有奖励。
    ExpLevelUp.RegisterProgress(playerController, petRecord, petActor, petRecord.Level, petRecord.Experience, petRecord.EXPMax)

    return petIndex, petRecord
end

function OwnedPetHelper.SpawnOwnedPet(playerController, options)
    if not playerController then
        return nil, "invalid_player_controller"
    end

    options = options or {}
    local ownerPawn = ResolveOwnerPawn(playerController, options.ownerPawn)
    if not ownerPawn then
        return nil, "missing_owner_pawn"
    end

    local resourcePath = TryCall(function()
        return UGCGameSystem.GetUGCResourcesFullPath(options.path)
    end, nil) or options.path
    local classRef = TryCall(function()
        return UGCObjectUtility.LoadClass(resourcePath)
    end, nil)
    if not classRef then
        return nil, "missing_pet_class"
    end

    local spawnContext = options.spawnContext or playerController
    local petActor = TryCall(function()
        return UGCActorComponentUtility.SpawnActor(
            spawnContext,
            classRef,
            NormalizeVector(options.spawnLocation),
            NormalizeVector(options.rotation),
            NormalizeVector(options.scale)
        )
    end, nil)
    if not IsValidActor(petActor) then
        return nil, "spawn_failed"
    end

    SyncPetOwnerFields(petActor, ownerPawn)
    -- 四维初始化可能先触发状态检查，先写入新宠体型。
    if petActor:HasAuthority() then
        local attrs = options.initialAttributes or {}
        UGCAttributeSystem.SetGameAttributeValue(petActor, "Level", attrs.Level or 1)
        UGCAttributeSystem.SetGameAttributeValue(petActor, "Size", attrs.Size or 1)
        UGCAttributeSystem.SetGameAttributeValue(petActor, "Reducing", attrs.Reducing or 0)
    end
    ApplyInitialAttributes(petActor, options.initialAttributes)

    local petIndex = OwnedPetHelper.RegisterOwnedPet(playerController, petActor, options)
    if not petIndex then
        return nil, "register_failed"
    end

    return petActor, petIndex
end

return OwnedPetHelper
