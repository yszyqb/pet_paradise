---@class EntertainmentTrigger_C:StaticMeshActor
---@field CollisionComponent UBoxComponent
local CareZoneSkillHelper = require("Script.Common.Utils.CareZoneSkillHelper")

local EntertainmentTrigger = { bInitDoOnce = false }

local CARE_TYPE = CareZoneSkillHelper.CARE_TYPES.Interact

--- 成员进入本盒：贡献一次 Interact 护理区计数（旧 PC 失效时静默丢弃引用）。
local function EnterZone(playerController)
    if playerController and playerController.EnterCareZone then
        pcall(function()
            playerController:EnterCareZone(CARE_TYPE)
        end)
    end
end

--- 成员离开本盒：只扣一次本盒贡献的计数（旧 PC 失效时静默丢弃引用）。
local function LeaveZone(playerController)
    if playerController and playerController.LeaveCareZone then
        pcall(function()
            playerController:LeaveCareZone(CARE_TYPE)
        end)
    end
end

--- 同 PC 换 Pawn 仍在盒内：不重复计数，只刷新护理技能。
local function RefreshZone(playerController)
    if playerController and playerController.RefreshCareZoneSkill then
        pcall(function()
            playerController:RefreshCareZoneSkill()
        end)
    end
end

local ZONE_HANDLERS = {
    Enter = EnterZone,
    Exit = LeaveZone,
    Refresh = RefreshZone,
}

function EntertainmentTrigger:ReceiveBeginPlay()
    if EntertainmentTrigger.SuperClass and EntertainmentTrigger.SuperClass.ReceiveBeginPlay then
        EntertainmentTrigger.SuperClass.ReceiveBeginPlay(self)
    end

    self:LuaInit()
end

function EntertainmentTrigger:ReceiveEndPlay()
    self:LuaShutdown()

    if EntertainmentTrigger.SuperClass and EntertainmentTrigger.SuperClass.ReceiveEndPlay then
        EntertainmentTrigger.SuperClass.ReceiveEndPlay(self)
    end
end

function EntertainmentTrigger:LuaInit()
    if self.bInitDoOnce then
        return
    end
    self.bInitDoOnce = true

    if self:HasAuthority() ~= true then
        return
    end

    if not CareZoneSkillHelper.ResolveZoneSampleBox(self) then
        --[[ output log disabled ]]
        return
    end

    self.ZoneMembership = CareZoneSkillHelper.NewZoneMembership()
    self.ZoneSampleTimer = CareZoneSkillHelper.StartZoneSampler(self, function()
        self:SampleZone()
    end)
    self:SampleZone()
end

--- 服务端持续采样：只在成员进出变化时结算护理区计数。
function EntertainmentTrigger:SampleZone()
    if self.ZoneShutdown or self:HasAuthority() ~= true then
        return
    end

    local actors = CareZoneSkillHelper.QueryPlayersInZone(self)
    if not actors then
        if not self.ZoneSampleWarned then
            self.ZoneSampleWarned = true
            ugcprint("【EntertainmentTrigger】区域采样暂不可用，等待下一轮重试")
        end
        return
    end

    self.ZoneSampleWarned = false
    CareZoneSkillHelper.SyncZoneMembers(self.ZoneMembership, actors, ZONE_HANDLERS)
end

--- 停采样并结清本实例引用（重复销毁幂等）。
function EntertainmentTrigger:LuaShutdown()
    if self.ZoneShutdown then
        return
    end
    self.ZoneShutdown = true

    CareZoneSkillHelper.StopZoneSampler(self, self.ZoneSampleTimer)
    self.ZoneSampleTimer = nil
    CareZoneSkillHelper.ClearZoneMembers(self.ZoneMembership, LeaveZone)
    self.ZoneMembership = nil
end

return EntertainmentTrigger
