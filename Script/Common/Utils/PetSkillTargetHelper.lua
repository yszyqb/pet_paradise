local PetSkillTargetHelper = {}

local DEFAULT_MAX_DISTANCE_SQR = 180 * 180

local function TryCall(callback)
    local success, result = pcall(callback)
    if success then
        return result
    end

    return nil
end

local function NormalizeOwner(candidate)
    if not candidate then
        return nil
    end

    local playerPawn = TryCall(function()
        return UGCGameSystem.GetPlayerPawnByPlayerController(candidate)
    end)
    if playerPawn then
        return playerPawn
    end

    playerPawn = TryCall(function()
        return UGCPlayerControllerSystem.GetPlayerCharacter(candidate)
    end)
    if playerPawn then
        return playerPawn
    end

    return candidate
end

function PetSkillTargetHelper.ResolveSkillOwnerPawn(skill)
    if not skill then
        return nil
    end

    local owner = nil

    if skill.GetOwner then
        owner = NormalizeOwner(TryCall(function()
            return skill:GetOwner()
        end))
        if owner then
            return owner
        end
    end

    owner = NormalizeOwner(TryCall(function()
        return UGCActorComponentUtility.GetOwner(skill)
    end))
    if owner then
        return owner
    end

    owner = NormalizeOwner(skill.Owner)
    if owner then
        return owner
    end

    return NormalizeOwner(skill.Pawn)
end

function PetSkillTargetHelper.ResolveOwnerController(playerPawn)
    if not playerPawn then
        return nil
    end

    return TryCall(function()
        return UGCGameSystem.GetPlayerControllerByPlayerPawn(playerPawn)
    end)
end

local function AddPetCandidate(petList, seen, candidate)
    if not candidate or seen[candidate] then
        return
    end

    seen[candidate] = true
    petList[#petList + 1] = candidate
end

function PetSkillTargetHelper.GetPetActorList(playerController)
    local petList = {}
    local seen = {}

    if not playerController then
        return petList
    end

    if playerController.PetActorArr then
        for _, petActor in pairs(playerController.PetActorArr) do
            AddPetCandidate(petList, seen, petActor)
        end
    end

    if playerController.PetDataArr then
        for _, petData in pairs(playerController.PetDataArr) do
            if petData then
                local actor = TryCall(function()
                    return petData.Actor
                end)
                local petActor = TryCall(function()
                    return petData.PetActor
                end)

                if actor then
                    AddPetCandidate(petList, seen, actor)
                elseif petActor then
                    AddPetCandidate(petList, seen, petActor)
                else
                    AddPetCandidate(petList, seen, petData)
                end
            end
        end
    end

    if playerController.WarehouseData then
        for _, warehousePetData in pairs(playerController.WarehouseData) do
            if warehousePetData and warehousePetData.PetActor then
                AddPetCandidate(petList, seen, warehousePetData.PetActor)
            end
        end
    end

    return petList
end

function PetSkillTargetHelper.FindNearestPetForPawn(playerPawn, options)
    if not playerPawn then
        return nil, nil
    end

    options = options or {}
    local maxDistanceSqr = options.maxDistanceSqr or DEFAULT_MAX_DISTANCE_SQR
    local ownerOnly = options.ownerOnly == true

    local candidateControllers = {}
    if ownerOnly then
        local ownerController = PetSkillTargetHelper.ResolveOwnerController(playerPawn)
        if ownerController then
            candidateControllers[1] = ownerController
        end
    else
        candidateControllers = UGCGameSystem.GetAllPlayerController() or {}
    end

    local bestPet = nil
    local bestDistanceSqr = nil

    for _, playerController in ipairs(candidateControllers) do
        local petActorArr = PetSkillTargetHelper.GetPetActorList(playerController)
        for _, petActor in ipairs(petActorArr) do
            local distSqr = TryCall(function()
                return playerPawn:GetSquaredDistanceTo(petActor)
            end)
            if distSqr and distSqr <= maxDistanceSqr then
                if not bestDistanceSqr or distSqr < bestDistanceSqr then
                    bestPet = petActor
                    bestDistanceSqr = distSqr
                end
            end
        end
    end

    return bestPet, bestDistanceSqr
end

function PetSkillTargetHelper.ResolveNearestPetForSkill(skill, options)
    local ownerPawn = PetSkillTargetHelper.ResolveSkillOwnerPawn(skill)
    if not ownerPawn then
        return nil, nil, nil
    end

    local targetPet, distanceSqr = PetSkillTargetHelper.FindNearestPetForPawn(ownerPawn, options)
    return targetPet, ownerPawn, distanceSqr
end

return PetSkillTargetHelper
