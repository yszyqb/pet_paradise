---@class ExclusiveTitle_C:ObjectPositionWidget
---@field title UUTRichTextBlock
--Edit Below--
local ExclusiveTitle = { TargetPawn = nil }
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）

--- 专属称号 3DUI 最大显示距离（厘米），与区域 3DUI 方案一致
local UI_MAX_SHOW_DISTANCE = 3000

--- 写入 ObjectPositionWidget 显示距离参数（不做手动 SetVisibility 距离裁剪）
--- @param self ExclusiveTitle_C
local function ApplyShowDistanceParams(self)
    -- ugcprint("【ExclusiveTitle+ApplyShowDistanceParams】=== 开始[设置显示距离] ===")
    local ok, err = pcall(function()
        if self.ParamInfo then
            self.ParamInfo.MaxShowDistance = UI_MAX_SHOW_DISTANCE
            self.ParamInfo.BBeOcclusionHide = false
            self.ParamInfo.BOutScreenHide = false
            -- ugcprint("【ExclusiveTitle+ApplyShowDistanceParams】分支: MaxShowDistance="
            --     .. tostring(self.ParamInfo.MaxShowDistance)
            --     .. ", BBeOcclusionHide=false, BOutScreenHide=false")
        else
            -- ugcprint("【ExclusiveTitle+ApplyShowDistanceParams】分支: ParamInfo 为空")
        end
        self.DistanceThreshold = UI_MAX_SHOW_DISTANCE
    end)
    if not ok then
        -- ugcprint("【ExclusiveTitle+ApplyShowDistanceParams】错误: " .. tostring(err))
        return false
    end
    -- ugcprint("【ExclusiveTitle+ApplyShowDistanceParams】=== [设置显示距离]完毕：成功 ===")
    return true
end

function ExclusiveTitle:Construct()
	self:InitMotion()
    -- ugcprint("【ExclusiveTitle+Construct】=== 开始[专属称号3DUI Construct] ===")
    ApplyShowDistanceParams(self)
    pcall(function()
        self:SetRenderTransformPivot({ X = 0.5, Y = 0.5 })
        if self.title then
            self.title.Justification = 1 -- Center
        end
    end)
    -- ugcprint("【ExclusiveTitle+Construct】=== [专属称号3DUI Construct]完毕 ===")
end

function ExclusiveTitle:Event_InitParamEnd()
    -- ugcprint("【ExclusiveTitle+Event_InitParamEnd】=== 开始[初始化专属称号3DUI] ===")
    local ok, err = pcall(function()
        ApplyShowDistanceParams(self)
        local Pawn = self:GetTargetActor()
        -- ugcprint("【ExclusiveTitle+Event_InitParamEnd】数据: Pawn=" .. tostring(Pawn)
        --     .. ", DistanceToPlayer=" .. tostring(self.DistanceToPlayer))
        if Pawn and Pawn.OnExclusiveTitleConstructed then
            self.TargetPawn = Pawn
            Pawn:OnExclusiveTitleConstructed(self)
            -- ugcprint("【ExclusiveTitle+Event_InitParamEnd】分支: 已回调 OnExclusiveTitleConstructed")
        else
            -- ugcprint("【ExclusiveTitle+Event_InitParamEnd】分支: Pawn 为空或未实现回调")
        end
    end)
    if not ok then
        -- ugcprint("【ExclusiveTitle+Event_InitParamEnd】错误: " .. tostring(err))
    end
    -- ugcprint("【ExclusiveTitle+Event_InitParamEnd】=== [初始化专属称号3DUI]完毕 ===")
end

function ExclusiveTitle:Tick(MyGeometry, InDeltaTime)
    -- 每帧实时读取宠物等级并刷新称号文本；距离显隐由 ParamInfo.MaxShowDistance 控制
    -- ugcprint("【ExclusiveTitle+Tick】=== 开始实时刷新专属称号 ===")
    -- ugcprint("【ExclusiveTitle+Tick】数据: self=" .. tostring(self)
    --     .. ", TargetPawn=" .. tostring(self.TargetPawn)
    --     .. ", TargetHasAuthority=" .. tostring(self.TargetPawn and self.TargetPawn:HasAuthority()))
    local ok, err = pcall(function()
        local targetPawn = self.TargetPawn or self:GetTargetActor() -- 当前绑定宠物
        if targetPawn and targetPawn.RefreshHeadDisplay then
            self.TargetPawn = targetPawn
            targetPawn:RefreshHeadDisplay(false)
            -- ugcprint("【ExclusiveTitle+Tick】分支: 已实时刷新称号，TargetPawn=" .. tostring(targetPawn))
        else
            -- ugcprint("【ExclusiveTitle+Tick】分支: 目标宠物为空或无 RefreshHeadDisplay，当前帧跳过")
        end
    end)
    if not ok then
        -- ugcprint("【ExclusiveTitle+Tick】错误: " .. tostring(err))
        -- ugcprint("【ExclusiveTitle+Tick】=== 实时刷新专属称号完毕：失败 ===")
    else
        --  ugcprint("【ExclusiveTitle+Tick】=== 实时刷新专属称号完毕：成功 ===")
    end
end

function ExclusiveTitle:Destruct()
	UIMotionKit.Release(self)
    self.TargetPawn = nil
end

--- 动效初始化：面板入场缓动 + 交互反馈绑定。
--- 仅做展示层反馈：BindButton 内部用事件追加（Add）而非覆盖，不影响既有点击逻辑；
--- 面板入场只改渲染属性（缩放/透明度），不触碰任何业务数据。
function ExclusiveTitle:InitMotion()
	UIMotionKit.PlayPanelOpen(self, self)
end

return ExclusiveTitle
