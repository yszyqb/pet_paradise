---@class WorkPercent_C:UUserWidget
---@field ProgressBar_149 UProgressBar
--Edit Below--
local WorkPercent = { bInitDoOnce = false, _WorkProgress = 0 }

--- 打工进度 3DUI 最大显示距离（厘米）
local UI_MAX_SHOW_DISTANCE = 3000

local UGCEventSystem = require("Script.Common.Utils.UGCEventSystem")

--- 显示距离参数
local function ApplyShowDistanceParams(self)
    pcall(function()
        if self.ParamInfo then
            self.ParamInfo.MaxShowDistance = UI_MAX_SHOW_DISTANCE
            self.ParamInfo.BBeOcclusionHide = false
            self.ParamInfo.BOutScreenHide = false
        end
        self.DistanceThreshold = UI_MAX_SHOW_DISTANCE
    end)
end

function WorkPercent:Construct()
    ugcprint("【Pet+EnsureWorkPercentWidget】WorkPercent构造开始")
    self:LuaInit()
    ApplyShowDistanceParams(self)
    pcall(function()
        if self.ProgressBar_149 then
            ugcprint("【Pet+EnsureWorkPercentWidget】ProgressBar_149变量绑定正常，设置红色")
            self.ProgressBar_149:SetFillColorAndOpacity(1.0, 0.0, 0.0, 1.0)
            self.ProgressBar_149.Percent = 0.0
        else
            ugcprint("【Pet+EnsureWorkPercentWidget】警告: ProgressBar_149变量为nil")
        end
    end)
    -- 监听打工进度推送
    UGCEventSystem:AddListener("UpdateWorkProgress", self.OnUpdateWorkProgress, self)
    ugcprint("【Pet+EnsureWorkPercentWidget】WorkPercent构造完成，已监听UpdateWorkProgress事件")
end

function WorkPercent:Event_InitParamEnd()
    pcall(function()
        local Pawn = self:GetTargetActor()
        if Pawn then
            self.TargetPawn = Pawn
        end
    end)
end

--- Pet定时器推送进度时回调
function WorkPercent:OnUpdateWorkProgress(progress)
    self._WorkProgress = progress or 0
    ugcprint(string.format("【Pet+EnsureWorkPercentWidget】WorkPercent收到进度事件: %.3f", self._WorkProgress))
end

--- 蓝图绑定的Percent回调（引擎每帧自动调用）
function WorkPercent:ProgressBar_149_Percent(ReturnValue)
    return self._WorkProgress or 0
end

function WorkPercent:Destruct()
    UGCEventSystem:RemoveListener("UpdateWorkProgress", self.OnUpdateWorkProgress, self)
    ugcprint("【Pet+EnsureWorkPercentWidget】WorkPercent销毁，已移除事件监听")
    self.TargetPawn = nil
end

-- [Editor Generated Lua] function define Begin:
function WorkPercent:LuaInit()
    if self.bInitDoOnce then return end
    self.bInitDoOnce = true
    -- [Editor Generated Lua] BindingProperty Begin:
    self.ProgressBar_149:BindingProperty("Percent", self.ProgressBar_149_Percent, self)
    -- [Editor Generated Lua] BindingProperty End
end
-- [Editor Generated Lua] function define End

return WorkPercent
