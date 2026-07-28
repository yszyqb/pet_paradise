local Context = {}

function Context.GetGlobalActor()
    if UGCGamePartSystem.IsGamePartLoaded("RankingListManager") then
        return UGCGamePartSystem.GetGamePartGlobalActor("RankingListManager")
    end

    return nil
end

function Context.GetPCByUID(UID)
    if not UID or UID <= 0 then
        return nil
    end

    return UGCGameSystem.GetPlayerControllerByUID(UID)
end

function Context.GetPlayerCharacterByPC(PC)
    if not PC then
        return nil
    end

    return UGCPlayerControllerSystem.GetPlayerCharacter(PC)
end

function Context.GetPlayerPawnByPC(PC)
    if not PC then
        return nil
    end

    local PlayerPawn = UGCPlayerControllerSystem.GetPlayerCharacter(PC)
    if PlayerPawn then
        return PlayerPawn
    end

    return UGCGameSystem.GetPlayerPawnByPlayerController(PC)
end

return Context
