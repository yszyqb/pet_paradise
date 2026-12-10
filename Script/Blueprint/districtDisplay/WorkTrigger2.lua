---@class WorkTrigger2_C:StaticMeshActor
---@field CollisionComponent UBoxComponent
local CareZoneSkillHelper = require("Script.Common.Utils.CareZoneSkillHelper")

local WorkTrigger2 = { bInitDoOnce = false }

local GROUP_ID = 2
local SET_WORK_DISPLAY_VISIBLE_RPC = "FWDRPC_Call"

local function SetWorkDistrictDisplayVisible(playerController, groupId, visible)
    if not playerController then
        return
    end

    pcall(function()
        UnrealNetwork.CallUnrealRPC(
            playerController,
            playerController,
            SET_WORK_DISPLAY_VISIBLE_RPC,
            "ClientSetWorkDistrictDisplayVisible",
            groupId,
            visible == true
        )
    end)
end

--- 进入本盒：同 PC 同组引用 0→1 时才通知显示。
local function EnterGroupZone(playerController)
    CareZoneSkillHelper.AcquireWorkGroupVisibility(playerController, GROUP_ID, SetWorkDistrictDisplayVisible)
end

--- 离开本盒：同组最后一个盒退出（1→0）时才通知隐藏。
local function LeaveGroupZone(playerController)
    CareZoneSkillHelper.ReleaseWorkGroupVisibility(playerController, GROUP_ID, SetWorkDistrictDisplayVisible)
end

local ZONE_HANDLERS = {
    Enter = EnterGroupZone,
    Exit = LeaveGroupZone,
}

function WorkTrigger2:ReceiveBeginPlay()
    if WorkTrigger2.SuperClass and WorkTrigger2.SuperClass.ReceiveBeginPlay then
        WorkTrigger2.SuperClass.ReceiveBeginPlay(self)
    end

    self:LuaInit()
end

function WorkTrigger2:ReceiveEndPlay()
    self:LuaShutdown()

    if WorkTrigger2.SuperClass and WorkTrigger2.SuperClass.ReceiveEndPlay then
        WorkTrigger2.SuperClass.ReceiveEndPlay(self)
    end
end

function WorkTrigger2:LuaInit()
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

--- 服务端持续采样：只控制 group 展示，不开始工作。
function WorkTrigger2:SampleZone()
    if self.ZoneShutdown or self:HasAuthority() ~= true then
        return
    end

    local actors = CareZoneSkillHelper.QueryPlayersInZone(self)
    if not actors then
        if not self.ZoneSampleWarned then
            self.ZoneSampleWarned = true
            ugcprint("【WorkTrigger2】区域采样暂不可用，等待下一轮重试")
        end
        return
    end

    self.ZoneSampleWarned = false
    CareZoneSkillHelper.SyncZoneMembers(self.ZoneMembership, actors, ZONE_HANDLERS)
end

--- 停采样并结清本实例引用（重复销毁幂等）。
function WorkTrigger2:LuaShutdown()
    if self.ZoneShutdown then
        return
    end
    self.ZoneShutdown = true

    CareZoneSkillHelper.StopZoneSampler(self, self.ZoneSampleTimer)
    self.ZoneSampleTimer = nil
    CareZoneSkillHelper.ClearZoneMembers(self.ZoneMembership, LeaveGroupZone)
    self.ZoneMembership = nil
end

return WorkTrigger2
