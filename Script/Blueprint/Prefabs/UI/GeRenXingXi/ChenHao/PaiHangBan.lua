---@class PaiHangBan_C:ObjectPositionWidget
---@field Image_90 UImage
--Edit Below--
local PaiHangBan = { bInitDoOnce = false } 
local ReferenceDistance = 500

function PaiHangBan:Construct()
    self:LuaInit()
    -- 立即设定基准缩放，避免首帧闪现默认大小
    self.Image_90:SetRenderScale({ X = 1.0, Y = 1.0 })
    self._lastScale = 1.0
end

--- 每帧根据与摄像机距离动态缩放，使远处玩家头上称号不会随角色缩小而相对变大
function PaiHangBan:Tick(MyGeometry, InDeltaTime)
    local Pawn = self:GetTargetActor()
    if not Pawn then return end
    local TargetLocation = Pawn:K2_GetActorLocation()
    if not TargetLocation then return end
    -- 自己无效：本地玩家的摄像机紧贴角色，距离≈0，Scale恒为clamp值
    local LocalPC = UGCGameSystem.GetLocalPlayerController()
    if not LocalPC then return end
    local LocalPawn = LocalPC:K2_GetPawn()
    if LocalPawn and Pawn == LocalPawn then
        self.Image_90:SetRenderScale({ X = 1.0, Y = 1.0 })
        self._lastScale = 1.0
        return
    end
    -- 远程玩家：根据摄像机到目标角色距离反比缩放
    local CameraMgr = LocalPC.PlayerCameraManager
    if not CameraMgr then return end
    local CameraLocation = CameraMgr:GetCameraLocation()
    if not CameraLocation then return end
    local DX = TargetLocation.X - CameraLocation.X
    local DY = TargetLocation.Y - CameraLocation.Y
    local DZ = TargetLocation.Z - CameraLocation.Z
    local Distance = math.sqrt(DX*DX + DY*DY + DZ*DZ)
    if Distance <= 0 then return end
    local TargetScale = ReferenceDistance / Distance
    if TargetScale < 0.3 then TargetScale = 0.3 end
    if TargetScale > 3.0 then TargetScale = 3.0 end
    -- 限制每帧最大变化量（LastScale占位用，防止GetCameraLocation跳变导致的突闪）
    local MaxDelta = 0.3
    local PrevScale = self._lastScale or TargetScale
    if TargetScale > PrevScale + MaxDelta then
        TargetScale = PrevScale + MaxDelta
    elseif TargetScale < PrevScale - MaxDelta then
        TargetScale = PrevScale - MaxDelta
    end
    self._lastScale = TargetScale
    self.Image_90:SetRenderScale({ X = TargetScale, Y = TargetScale })
end

function PaiHangBan:LuaInit()
    if self.bInitDoOnce then return end
    self.bInitDoOnce = true
end

return PaiHangBan
