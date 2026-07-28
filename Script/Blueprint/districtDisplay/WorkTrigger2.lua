---@class WorkTrigger2_C:StaticMeshActor
---@field CollisionComponent UBoxComponent
local WorkTrigger2 = { bInitDoOnce = false }

local ACTION_NAME = "WorkTrigger2"
local GROUP_ID = 2
local SET_WORK_DISPLAY_VISIBLE_RPC = "FWDRPC_Call"

local function ResolvePlayerContext(otherActor)
    if not otherActor then
        return nil
    end

    local playerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(otherActor)
    if not playerController then
        ugcprint(string.format("[%s] player resolve failed actor=%s", ACTION_NAME, tostring(otherActor)))
        return nil
    end

    local uid = UGCGameSystem.GetUIDByPlayerController(playerController)
    if not uid or uid <= 0 then
        ugcprint(string.format("[%s] player context invalid uid=%s", ACTION_NAME, tostring(uid)))
        return nil
    end

    return playerController, uid
end

local function SetWorkDistrictDisplayVisible(playerController, groupId, visible)
    if not playerController then
        return
    end

    UnrealNetwork.CallUnrealRPC(
        playerController,
        playerController,
        SET_WORK_DISPLAY_VISIBLE_RPC,
        "ClientSetWorkDistrictDisplayVisible",
        groupId,
        visible == true
    )
end

function WorkTrigger2:ReceiveBeginPlay()
    if WorkTrigger2.SuperClass and WorkTrigger2.SuperClass.ReceiveBeginPlay then
        WorkTrigger2.SuperClass.ReceiveBeginPlay(self)
    end

    self.OverlappingPlayerUIDs = self.OverlappingPlayerUIDs or {}
    self:LuaInit()
end

function WorkTrigger2:ReceiveEndPlay()
    if self.OverlappingPlayerUIDs and self.HasAuthority and self:HasAuthority() then
        for uid, count in pairs(self.OverlappingPlayerUIDs) do
            if count and count > 0 then
                local playerController = UGCGameSystem.GetPlayerControllerByUID(uid)
                SetWorkDistrictDisplayVisible(playerController, GROUP_ID, false)
            end
        end
    end
    self.OverlappingPlayerUIDs = {}

    if WorkTrigger2.SuperClass and WorkTrigger2.SuperClass.ReceiveEndPlay then
        WorkTrigger2.SuperClass.ReceiveEndPlay(self)
    end
end

function WorkTrigger2:LuaInit()
    if self.bInitDoOnce then
        return
    end
    self.bInitDoOnce = true

    if not self.CollisionComponent then
        ugcprint(string.format("[%s] missing CollisionComponent", ACTION_NAME))
        return
    end

    self.CollisionComponent.OnComponentBeginOverlap:Add(self.CollisionComponent_OnComponentBeginOverlap, self)
    self.CollisionComponent.OnComponentEndOverlap:Add(self.CollisionComponent_OnComponentEndOverlap, self)
end

function WorkTrigger2:CollisionComponent_OnComponentBeginOverlap(OverlappedComponent, OtherActor, OtherComp,
                                                                 OtherBodyIndex, bFromSweep,
                                                                 SweepResult)
    if not self:HasAuthority() then
        return
    end

    local playerController, uid = ResolvePlayerContext(OtherActor)
    if not playerController then
        return
    end

    self.OverlappingPlayerUIDs = self.OverlappingPlayerUIDs or {}
    local currentCount = self.OverlappingPlayerUIDs[uid] or 0
    self.OverlappingPlayerUIDs[uid] = currentCount + 1

    if currentCount > 0 then
        return
    end

    SetWorkDistrictDisplayVisible(playerController, GROUP_ID, true)
    ugcprint(string.format("[%s] enter uid=%s count=%d", ACTION_NAME, tostring(uid),
        self.OverlappingPlayerUIDs[uid]))
end

function WorkTrigger2:CollisionComponent_OnComponentEndOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex)
    if not self:HasAuthority() then
        return
    end

    local playerController, uid = ResolvePlayerContext(OtherActor)
    if not playerController then
        return
    end

    self.OverlappingPlayerUIDs = self.OverlappingPlayerUIDs or {}
    local currentCount = self.OverlappingPlayerUIDs[uid] or 0
    if currentCount <= 0 then
        return
    end

    currentCount = currentCount - 1
    self.OverlappingPlayerUIDs[uid] = currentCount

    if currentCount > 0 then
        return
    end

    self.OverlappingPlayerUIDs[uid] = nil
    SetWorkDistrictDisplayVisible(playerController, GROUP_ID, false)
    ugcprint(string.format("[%s] leave uid=%s", ACTION_NAME, tostring(uid)))
end

return WorkTrigger2
