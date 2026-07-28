-- 游乐设施乘员统一登记与离线清理。
-- 仅在服务端维护：玩家进入设施后登记，点击离开或掉线时统一注销。
local RideOccupancyManager = {}

local PlayerRides = {} -- PC -> { RideType = string, Actor = AActor }

local function IsValidPlayerController(PC)
    return PC ~= nil
end

function RideOccupancyManager.RegisterPlayer(RideType, Actor, PC)
    if not IsValidPlayerController(PC) or not Actor then
        return false
    end

    local current = PlayerRides[PC]
    if current and current.Actor == Actor then
        return false -- 幂等：重复进入/重复RPC不重复登记
    end
    if current and current.Actor ~= Actor then
        ugcprint(string.format("[RideOccupancyManager] 玩家切换设施，清理旧登记 PC=%s oldType=%s newType=%s",
            tostring(PC), tostring(current.RideType), tostring(RideType)))
        PlayerRides[PC] = nil
    end

    PlayerRides[PC] = { RideType = RideType, Actor = Actor }
    ugcprint(string.format("[RideOccupancyManager] 登记乘员 PC=%s RideType=%s Actor=%s",
        tostring(PC), tostring(RideType), tostring(Actor)))
    return true
end

function RideOccupancyManager.UnregisterPlayer(PC, Actor)
    if not IsValidPlayerController(PC) then
        return false
    end
    local current = PlayerRides[PC]
    if not current then
        return false
    end
    if Actor and current.Actor ~= Actor then
        return false
    end
    PlayerRides[PC] = nil
    ugcprint(string.format("[RideOccupancyManager] 注销乘员 PC=%s RideType=%s Actor=%s",
        tostring(PC), tostring(current.RideType), tostring(current.Actor)))
    return true
end

function RideOccupancyManager.GetPlayerRide(PC)
    return PC and PlayerRides[PC] or nil
end

-- 玩家掉线时发送与点击离开按钮相同的LeavePlayer信号。
function RideOccupancyManager.RemovePlayerFromAllRides(PC, Reason)
    if not IsValidPlayerController(PC) then
        return false
    end

    local current = PlayerRides[PC]
    if not current then
        return false
    end

    -- 先移除登记，避免LeavePlayer内部再次触发清理时递归。
    PlayerRides[PC] = nil
    local actor = current.Actor
    local ok, err = pcall(function()
        if actor and actor.LeavePlayer then
            actor:LeavePlayer(PC)
        end
    end)
    ugcprint(string.format("[RideOccupancyManager] 离线/统一清理 PC=%s RideType=%s Reason=%s ok=%s err=%s",
        tostring(PC), tostring(current.RideType), tostring(Reason or "Unknown"), tostring(ok), tostring(err)))
    return ok
end

function RideOccupancyManager.GetSnapshot()
    local snapshot = {}
    for PC, ride in pairs(PlayerRides) do
        snapshot[PC] = ride
    end
    return snapshot
end

return RideOccupancyManager
