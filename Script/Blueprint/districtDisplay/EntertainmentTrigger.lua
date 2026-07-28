---@class EntertainmentTrigger_C:StaticMeshActor
---@field CollisionComponent UBoxComponent
local CareZoneSkillHelper = require("Script.Common.Utils.CareZoneSkillHelper")

local EntertainmentTrigger = { bInitDoOnce = false }

local ACTION_NAME = "EntertainmentTrigger"
local CARE_TYPE = CareZoneSkillHelper.CARE_TYPES.Interact

function EntertainmentTrigger:ReceiveBeginPlay()
    if EntertainmentTrigger.SuperClass and EntertainmentTrigger.SuperClass.ReceiveBeginPlay then
        EntertainmentTrigger.SuperClass.ReceiveBeginPlay(self)
    end

    self.OverlappingPlayerUIDs = self.OverlappingPlayerUIDs or {}
    self:LuaInit()
end

function EntertainmentTrigger:ReceiveEndPlay()
    self.OverlappingPlayerUIDs = {}

    if EntertainmentTrigger.SuperClass and EntertainmentTrigger.SuperClass.ReceiveEndPlay then
        EntertainmentTrigger.SuperClass.ReceiveEndPlay(self)
    end
end

function EntertainmentTrigger:LuaInit()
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

function EntertainmentTrigger:CollisionComponent_OnComponentBeginOverlap(OverlappedComponent, OtherActor, OtherComp,
                                                                         OtherBodyIndex,
                                                                         bFromSweep, SweepResult)
    if not self:HasAuthority() then
        return
    end

    local playerController, playerPawn, uid = CareZoneSkillHelper.ResolvePlayerContextByActor(OtherActor, ACTION_NAME)
    if not playerController then
        return
    end

    self.OverlappingPlayerUIDs = self.OverlappingPlayerUIDs or {}
    local currentCount = self.OverlappingPlayerUIDs[uid] or 0
    self.OverlappingPlayerUIDs[uid] = currentCount + 1

    if currentCount > 0 then
        return
    end

    playerController:EnterCareZone(CARE_TYPE)
    ugcprint(string.format("[%s] enter uid=%s count=%d", ACTION_NAME, tostring(uid),
        self.OverlappingPlayerUIDs[uid]))
end

function EntertainmentTrigger:CollisionComponent_OnComponentEndOverlap(OverlappedComponent, OtherActor, OtherComp,
                                                                       OtherBodyIndex)
    if not self:HasAuthority() then
        return
    end

    local playerController, playerPawn, uid = CareZoneSkillHelper.ResolvePlayerContextByActor(OtherActor, ACTION_NAME)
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
    playerController:LeaveCareZone(CARE_TYPE)
    ugcprint(string.format("[%s] leave uid=%s", ACTION_NAME, tostring(uid)))
end

return EntertainmentTrigger
