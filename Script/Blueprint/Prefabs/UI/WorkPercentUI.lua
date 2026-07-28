---@class WorkPercentUI_C:ObjectPositionWidget
---@field ProgressBar_149 UProgressBar
---@field Percent float
--Edit Below--
local WorkPercentUI = { bInitDoOnce = false }

--- 打工进度 3DUI 最大显示距离（厘米）
local UI_MAX_SHOW_DISTANCE = 3000

--- 写入 ObjectPositionWidget 显示距离参数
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

function WorkPercentUI:Construct()
    ugcprint("【Pet+EnsureWorkPercentWidget】WorkPercentUI构造开始")
    self:LuaInit()
    ApplyShowDistanceParams(self)
    pcall(function()
        self:SetRenderTransformPivot({ X = 0.5, Y = 0.5 })
        if self.ProgressBar_149 then
            self.ProgressBar_149:SetFillColorAndOpacity(1.0, 0.0, 0.0, 1.0)
            self.ProgressBar_149.Percent = 0.0
        end
    end)
    ugcprint("【Pet+EnsureWorkPercentWidget】WorkPercentUI构造完成")
end

--- 仿照 text1 GetPetAttribute：通过属性系统读 WorkPercent
function WorkPercentUI:ProgressBar_149_Percent(ReturnValue)
    local pet = self:GetTargetActor()
    if pet then
        local val = UGCAttributeSystem.GetGameAttributeValue(pet, "WorkingPercent") or 0
        self.Percent = 0.5
        ugcprint(string.format("【Pet+EnsureWorkPercentWidget】WorkingPercent属性值=%.3f", self.Percent))
        return val
        -- ugcprint(string.format("【Pet+EnsureWorkPercentWidget】WorkingPercent属性值=%.3f", val))
        -- return val
    end
    return 0
end

function WorkPercentUI:Destruct()
    ugcprint("【Pet+EnsureWorkPercentWidget】WorkPercentUI销毁")
end

-- [Editor Generated Lua] function define Begin:
function WorkPercentUI:LuaInit()
    if self.bInitDoOnce then return end
    self.bInitDoOnce = true
    -- [Editor Generated Lua] BindingProperty Begin:
    -- [Editor Generated Lua] BindingProperty End
end
-- [Editor Generated Lua] function define End

return WorkPercentUI
