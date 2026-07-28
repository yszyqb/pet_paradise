local SkillItemGrantHelper = {}

-- 存储原始相对路径，使用时再通过 GetUGCResourcesFullPath 解析完整路径
local SKILL_PATHS = {
    Feed = "Asset/Blueprint/Prefabs/Skills/Feed.Feed_C",
    Clean = "Asset/Blueprint/Prefabs/Skills/Clean.Clean_C",
    Interact = "Asset/Blueprint/Prefabs/Skills/Interact.Interact_C",
    AdvancedFeed = "Asset/Blueprint/Prefabs/Skills/Advanced/Feed.Feed_C",
    AdvancedClean = "Asset/Blueprint/Prefabs/Skills/Advanced/Clean.Clean_C",
    AdvancedInteract = "Asset/Blueprint/Prefabs/Skills/Advanced/Interact.Interact_C",
}

local function TryCall(callback)
    local success, result = pcall(callback)
    if success then
        return result
    end

    return nil
end

local function NormalizePlayerPawn(candidate)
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

local function ResolveOwnerPawn(itemHandle)
    local backpackComponent = TryCall(function()
        return UGCItemSystemV2.GetOwnBackpackComponent(itemHandle)
    end)
    if not backpackComponent then
        return nil
    end

    local owner = TryCall(function()
        return backpackComponent:GetOwner()
    end)
    if not owner then
        return nil
    end

    return NormalizePlayerPawn(owner)
end

function SkillItemGrantHelper.RevokeGrantedSkill(itemHandle)
    if not itemHandle then
        return
    end

    local skillInstance = itemHandle._SkillItemGrantedSkillInstance
    local ownerPawn = itemHandle._SkillItemGrantedSkillPawn

    if skillInstance and ownerPawn then
        pcall(function()
            UGCPersistEffectSystem.RemoveSkillInstance(ownerPawn, skillInstance)
        end)
    end

    itemHandle._SkillItemGrantedSkillInstance = nil
    itemHandle._SkillItemGrantedSkillPawn = nil
    itemHandle._SkillItemGrantedSkillKey = nil
end

function SkillItemGrantHelper.GrantSkillForEquippedItem(itemHandle, skillKey)
    if not itemHandle then
        return nil
    end

    local rawPath = SKILL_PATHS[skillKey]
    if not rawPath then
        return nil
    end

    local skillPath = UGCGameSystem.GetUGCResourcesFullPath(rawPath)
    if not skillPath then
        return nil
    end

    local ownerPawn = ResolveOwnerPawn(itemHandle)
    if not ownerPawn then
        return nil
    end

    local currentInstance = itemHandle._SkillItemGrantedSkillInstance
    local currentPawn = itemHandle._SkillItemGrantedSkillPawn
    local currentKey = itemHandle._SkillItemGrantedSkillKey
    if currentInstance and currentPawn == ownerPawn and currentKey == skillKey then
        return currentInstance
    end

    SkillItemGrantHelper.RevokeGrantedSkill(itemHandle)

    local skillInstance = UGCPersistEffectSystem.AddSkillByClass(ownerPawn, skillPath)
    if not skillInstance then
        return nil
    end

    itemHandle._SkillItemGrantedSkillInstance = skillInstance
    itemHandle._SkillItemGrantedSkillPawn = ownerPawn
    itemHandle._SkillItemGrantedSkillKey = skillKey

    return skillInstance
end

return SkillItemGrantHelper
