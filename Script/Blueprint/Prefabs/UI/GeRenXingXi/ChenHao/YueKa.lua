---@class YueKa_C:ObjectPositionWidget
---@field Image_90 UImage
--Edit Below--
local YueKa = { bInitDoOnce = false } 
local Plate = require("Script.Common.UI.TitlePlate")
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）
-- 称号 3DUI 最大显示距离（厘米），与打工区/宠物头顶 UI 口径一致
local TITLE_MAX_SHOW_DISTANCE = 3000
-- 距离缩放基准距离（厘米）：摄像机距离等于该值时缩放为 1.0
local TITLE_REFERENCE_DISTANCE = 500
-- 缩放上下限，避免极近/极远时尺寸失控
local TITLE_MIN_SCALE = 0.54
local TITLE_MAX_SCALE = 1.2
-- 每帧缩放最大变化量，抑制摄像机跳变造成的突闪
local TITLE_MAX_SCALE_DELTA = 0.085
-- Tick 日志节流间隔（秒），避免每帧刷屏
local TITLE_LOG_INTERVAL = 1.0

--- 写入 ObjectPositionWidget 显示参数：远距离显隐交给引擎 MaxShowDistance，不做手动 SetVisibility
--- @param self YueKa_C
--- @return boolean 是否写入成功
local function ApplyShowDistanceParams(self)
    local ok, err = pcall(function()
        if self.ParamInfo then
            self.ParamInfo.MaxShowDistance = TITLE_MAX_SHOW_DISTANCE
            self.ParamInfo.BBeOcclusionHide = false
            self.ParamInfo.BOutScreenHide = false
        end
    end)
    if not ok then
        ugcprint("【YueKa+ApplyShowDistanceParams】错误: 写入显示参数失败, Error=" .. tostring(err))
        return false
    end
    return true
end

--- 修正缩放轴心：对子控件 SetRenderScale 时若轴心不是中心，距离越远视觉偏移越明显
--- @param self YueKa_C
--- @return boolean 是否设置成功
local function ApplyCenterPivot(self)
    local ok, err = pcall(function()
        self:SetRenderTransformPivot({ X = 0.5, Y = 0.5 })
        if self.Image_90 then
            self.Image_90:SetRenderTransformPivot({ X = 0.5, Y = 0.5 })
        end
    end)
    if not ok then
        ugcprint("【YueKa+ApplyCenterPivot】错误: 设置缩放轴心失败, Error=" .. tostring(err))
        return false
    end
    return true
end

function YueKa:Construct()
    -- 头顶牌保持稳定，贴图自身的逐帧动效仍由 Plate 驱动。
    self:LuaInit()
    ApplyShowDistanceParams(self)
    ApplyCenterPivot(self)
    -- 立即设定基准缩放，避免首帧闪现默认大小
    pcall(function()
        if self.Image_90 then
            self.Image_90:SetRenderScale({ X = 1.0, Y = 1.0 })
            self.Image_90.Slot:SetPosition({X=58,Y=18})
            self.Image_90.Slot:SetSize({X=240,Y=96})
            self.Image_90:SetVisibility(ESlateVisibility.Collapsed)
            self.plateState = nil
        end
    end)
    self._lastScale = 1.0
    self._logAccum = 0
    ugcprint("【YueKa+Construct】出口: MaxShowDistance=" .. tostring(self.ParamInfo and self.ParamInfo.MaxShowDistance) .. ", HasImage=" .. tostring(self.Image_90 ~= nil))
end

--- 每帧根据与摄像机距离动态缩放，使远处玩家头上称号不会随角色缩小而相对变大
function YueKa:Tick(MyGeometry, InDeltaTime)
    local ok, err = pcall(function()
        local Image = self.Image_90 -- 实际参与缩放的子控件
        if not Image then
            return
        end
        local Pawn = self:GetTargetActor()
        if not Pawn then
            return
        end
        if not self.plateState or self.plateState.key ~= Pawn.ActivePlateKey then
            self.plateState = Plate.Bind(Image,Pawn.ActivePlateKey)
            if not self.plateState then
                Image:SetVisibility(ESlateVisibility.Collapsed)
                return
            end
        end
        Plate.Update(self.plateState,InDeltaTime)
        local TargetLocation = Pawn:K2_GetActorLocation()
        if not TargetLocation then
            return
        end
        local LocalPC = UGCGameSystem.GetLocalPlayerController()
        if not LocalPC then
            return
        end
        -- 自己无效：本地玩家的摄像机紧贴角色，距离≈0，Scale恒为clamp值
        local LocalPawn = LocalPC:K2_GetPawn()
        if LocalPawn and Pawn == LocalPawn then
            Image:SetRenderScale({ X = 1.0, Y = 1.0 })
            self._lastScale = 1.0
            return
        end
        -- 远程玩家：根据摄像机到目标角色距离反比缩放
        local CameraMgr = LocalPC.PlayerCameraManager
        if not CameraMgr then
            return
        end
        local CameraLocation = CameraMgr:GetCameraLocation()
        if not CameraLocation then
            return
        end
        local DX = TargetLocation.X - CameraLocation.X
        local DY = TargetLocation.Y - CameraLocation.Y
        local DZ = TargetLocation.Z - CameraLocation.Z
        local Distance = math.sqrt(DX*DX + DY*DY + DZ*DZ)
        if Distance <= 0 then
            return
        end
        local TargetScale = TITLE_REFERENCE_DISTANCE / Distance
        if TargetScale < TITLE_MIN_SCALE then
            TargetScale = TITLE_MIN_SCALE
        elseif TargetScale > TITLE_MAX_SCALE then
            TargetScale = TITLE_MAX_SCALE
        end
        -- 按帧时插值；长帧/切镜时限定单步，不因距离小抖动反复重排。
        local prev = self._lastScale or TargetScale
        local dt = math.max(0, tonumber(InDeltaTime) or 0)
        local delta = (TargetScale - prev) * (1 - math.exp(-13 * dt))
        local nextScale = prev + math.max(-TITLE_MAX_SCALE_DELTA, math.min(TITLE_MAX_SCALE_DELTA, delta))
        if math.abs(TargetScale - prev) < 0.003 then nextScale = TargetScale end
        if math.abs(nextScale - prev) >= 0.001 then
            Image:SetRenderScale({ X = nextScale, Y = nextScale })
            self._lastScale = nextScale
        end
        -- 关键数据日志按秒节流，便于 PIE 核对距离与缩放
        self._logAccum = (self._logAccum or 0) + (tonumber(InDeltaTime) or 0)
        if self._logAccum >= TITLE_LOG_INTERVAL then
            self._logAccum = 0
            ugcprint("【YueKa+Tick】关键数据: Distance=" .. string.format("%.1f", Distance) .. ", Scale=" .. string.format("%.3f", self._lastScale) .. ", IsSelf=false")
        end
    end)
    if not ok then
        ugcprint("【YueKa+Tick】错误: " .. tostring(err))
    end
end

--- 引擎初始化参数完成后再写一次：InitParam 之后 ParamInfo 可能被引擎刷新
function YueKa:Event_InitParamEnd()
    local ok, err = pcall(function()
        ApplyShowDistanceParams(self)
        ApplyCenterPivot(self)
    end)
    if not ok then
        ugcprint("【YueKa+Event_InitParamEnd】错误: " .. tostring(err))
        return
    end
    ugcprint("【YueKa+Event_InitParamEnd】出口: MaxShowDistance=" .. tostring(self.ParamInfo and self.ParamInfo.MaxShowDistance) .. ", TargetActor=" .. tostring(self:GetTargetActor()))
end

function YueKa:LuaInit()
    if self.bInitDoOnce then return end
    self.bInitDoOnce = true
end

--- 动效初始化：面板入场缓动 + 交互反馈绑定。
--- 仅做展示层反馈：BindButton 内部用事件追加（Add）而非覆盖，不影响既有点击逻辑；
--- 面板入场只改渲染属性（缩放/透明度），不触碰任何业务数据。
function YueKa:InitMotion()
    -- 兼容老入口，不对已包含 16 帧动效的称号再套全屏入场。
end

--- 销毁时释放本界面动效句柄，避免控件销毁后 Tween 回调悬挂。
function YueKa:Destruct()
    self.plateState = nil
	UIMotionKit.Release(self)
end

return YueKa
