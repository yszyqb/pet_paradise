---@class TutorialArrow_C:UserWidget
---@field Arrow UImage
---@field Dist UTextBlock
--Edit Below--
-- 新手引导「方向指引层」：纯 2D 屏幕 UI，不依赖 ProjectWorldLocationToScreen。
-- 原理：用「玩家朝向 vs 目标方向」的相对角度旋转箭头，箭头固定在屏幕中上方。
-- 目标在正前方时箭头朝上；在右侧顺时针转，在背后朝下。
-- 只在引导期间存在，由 TutorialSceneGuide 创建/销毁；没有目标时整层隐藏。
local TutorialArrow = {
    bInitDoOnce = false, -- 是否已完成一次初始化
    bLoggedFirstUpdate = false, -- 是否已打印过首帧日志
    UpdateInterval = 0.08, -- 刷新间隔（秒）
    TimerHandle = nil, -- 循环刷新定时器句柄
    TargetLocation = nil, -- 当前目标世界坐标 { X, Y, Z }
    TargetLabel = "", -- 目标名称，如「食品区」
    ArrowSize = 96, -- 箭头控件边长（像素）
    NearHideDistance = 120, -- 水平距离小于该值（厘米）时隐藏，避免糊在目标脸上
    FacingHideAngle = 22, -- 目标与朝向夹角小于该角度且距离足够近时，认为玩家已看到目标，弱化箭头
}

--- 隐藏箭头与文字。
function TutorialArrow:HideArrow()
    if self.Arrow then
        self.Arrow:SetVisibility(2)
    end
    if self.Dist then
        self.Dist:SetVisibility(2)
    end
end

--- 显示箭头与文字。
function TutorialArrow:ShowArrow()
    if self.Arrow then
        self.Arrow:SetVisibility(0)
    end
    if self.Dist then
        self.Dist:SetVisibility(0)
    end
end

--- 读取玩家朝向（Yaw）。优先控制器视角，失败退回 Pawn 朝向。
--- @param playerController UGCPlayerController_C 玩家控制器
--- @param playerPawn AActor|nil 玩家 Pawn
--- @return number yaw 朝向角
local function GetViewYaw(playerController, playerPawn)
    local yaw = nil
    if playerController then
        local ok, rotation = pcall(function()
            return playerController:GetControlRotation()
        end)
        if ok and rotation then
            yaw = tonumber(rotation.Yaw)
        end
    end
    if yaw == nil and playerPawn then
        local ok, rotation = pcall(function()
            return playerPawn:K2_GetActorRotation()
        end)
        if ok and rotation then
            yaw = tonumber(rotation.Yaw)
        end
    end
    return yaw or 0
end

--- 兼容 UGS Lua 运行时（无 math.atan2）的二维反正切计算。
--- @param y number Y 分量
--- @param x number X 分量
--- @return number rad 弧度值，范围 [-pi, pi]
local function SafeAtan2(y, x)
    if math.atan2 then
        return math.atan2(y, x)
    end
    if x > 0 then
        return math.atan(y / x)
    elseif x < 0 then
        if y >= 0 then
            return math.atan(y / x) + math.pi
        else
            return math.atan(y / x) - math.pi
        end
    else
        if y > 0 then
            return math.pi * 0.5
        elseif y < 0 then
            return -math.pi * 0.5
        else
            return 0
        end
    end
end

--- 计算并刷新方向箭头。
function TutorialArrow:UpdateArrow()
    local target = self.TargetLocation
    if not target then
        self:HideArrow()
        return
    end

    local playerController = self:GetOwningPlayer()
    if not playerController then
        self:HideArrow()
        return
    end

    local playerPawn = nil
    pcall(function()
        playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(playerController)
    end)
    if not playerPawn then
        self:HideArrow()
        return
    end

    local locOk, pawnLoc = pcall(function()
        return playerPawn:K2_GetActorLocation()
    end)
    if not locOk or not pawnLoc then
        self:HideArrow()
        return
    end

    local px = tonumber(pawnLoc.X) or 0 -- 玩家 X
    local py = tonumber(pawnLoc.Y) or 0 -- 玩家 Y
    local dx = target.X - px -- 目标相对玩家的 X 偏差
    local dy = target.Y - py -- 目标相对玩家的 Y 偏差
    local distanceMeters = math.sqrt(dx * dx + dy * dy) / 100 -- 水平距离（米）

    if distanceMeters <= self.NearHideDistance then
        self:HideArrow()
        return
    end

    -- UE 坐标系：X 前、Y 右，Yaw 从 +X 向 +Y 为正，atan2(dy, dx) 直接得到目标 Yaw
    local targetYaw = math.deg(SafeAtan2(dy, dx))
    local viewYaw = GetViewYaw(playerController, playerPawn)
    local relativeAngle = targetYaw - viewYaw -- 目标相对视角的角度
    while relativeAngle > 180 do
        relativeAngle = relativeAngle - 360
    end
    while relativeAngle < -180 do
        relativeAngle = relativeAngle + 360
    end

    -- 目标已在正前方且距离不远：玩家自己就能看见，弱化箭头（保留文字）
    local facingClose = math.abs(relativeAngle) <= self.FacingHideAngle and distanceMeters <= 30

    local viewX, viewY = 1920, 1080
    local sizeOk, viewportSize = pcall(function()
        return WidgetLayoutLibrary.GetViewportSize(self)
    end)
    if sizeOk and viewportSize then
        viewX = tonumber(viewportSize.X) or viewX
        viewY = tonumber(viewportSize.Y) or viewY
    end

    local anchorX = viewX * 0.5 -- 箭头固定屏幕水平中央
    local anchorY = viewY * 0.24 -- 箭头固定屏幕上方

    if self.Arrow then
        if facingClose then
            self.Arrow:SetVisibility(2)
        else
            self.Arrow:SetRenderTransformPivot({ X = 0.5, Y = 0.5 })
            self.Arrow:SetRenderTranslation({ X = anchorX - self.ArrowSize * 0.5, Y = anchorY - self.ArrowSize * 0.5 })
            self.Arrow:SetRenderAngle(relativeAngle)
            self.Arrow:SetVisibility(0)
        end
    end
    if self.Dist then
        local label = self.TargetLabel ~= "" and self.TargetLabel or "目标"
        self.Dist:SetText(string.format("%s · %d m", label, math.floor(distanceMeters + 0.5)))
        self.Dist:SetRenderTranslation({ X = anchorX - 160, Y = anchorY + self.ArrowSize * 0.5 + 12 })
        self.Dist:SetVisibility(0)
    end

    if not self.bLoggedFirstUpdate then
        self.bLoggedFirstUpdate = true
        ugcprint("【TutorialArrow+UpdateArrow】数据: 首帧方向 targetYaw=" .. tostring(targetYaw) .. ", viewYaw=" .. tostring(viewYaw) .. ", rel=" .. tostring(relativeAngle) .. ", distM=" .. tostring(distanceMeters) .. ", view=" .. tostring(viewX) .. "x" .. tostring(viewY) .. ", facingClose=" .. tostring(facingClose))
    end
end

--- 设置导航目标；传 nil 表示清除目标并隐藏。
--- @param x number|nil 目标世界坐标 X
--- @param y number|nil 目标世界坐标 Y
--- @param z number|nil 目标世界坐标 Z
--- @param label string|nil 目标名称
function TutorialArrow:SetTarget(x, y, z, label)
    if x == nil or y == nil or z == nil then
        self.TargetLocation = nil
        self.TargetLabel = ""
        self:HideArrow()
        return
    end
    self.TargetLocation = { X = x, Y = y, Z = z }
    self.TargetLabel = tostring(label or "")
    self:UpdateArrow()
end

--- 启动循环刷新定时器。
function TutorialArrow:StartTimer()
    if self.TimerHandle then
        UGCGameSystem.ClearTimer(self, self.TimerHandle)
        self.TimerHandle = nil
    end
    self.TimerHandle = UGCGameSystem.SetTimer(self, function()
        self:UpdateArrow()
    end, self.UpdateInterval, true)
end

--- 构造：默认隐藏，并启动刷新。
function TutorialArrow:Construct()
    if self.bInitDoOnce then
        return
    end
    self.bInitDoOnce = true
    self:HideArrow()
    self:StartTimer()
end

--- 销毁：停定时器。
function TutorialArrow:Destruct()
    if self.TimerHandle then
        UGCGameSystem.ClearTimer(self, self.TimerHandle)
        self.TimerHandle = nil
    end
    self.TargetLocation = nil
end

return TutorialArrow
