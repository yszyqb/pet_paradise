---@class TutorialMarker_C:ObjectPositionWidget
---@field Ring UImage
---@field Arrow UImage
---@field Label UTextBlock
--Edit Below--
-- 新手引导「场景目标标记」：挂在目标区域 Actor 头顶的 3DUI。
-- 与 districtDisplay/* 的常驻区域牌不同，本控件只在引导某一步显示，用来把玩家指向具体交互物。
local UIMotionKit = require("Script.Common.UI.UIMotionKit")

local TutorialMarker = {
    bInitDoOnce = false, -- 是否已完成一次初始化
    MaxShowDistance = 9000, -- 最大可见距离（厘米），引导目标通常在百米内
}

--- 写入 ObjectPositionWidget 的显示参数：引导标记要「远也能看见、被挡也不消失」。
--- @param self TutorialMarker_C 当前标记控件
local function ApplyShowParams(self)
    local ok, err = pcall(function()
        if self.ParamInfo then
            self.ParamInfo.MaxShowDistance = self.MaxShowDistance
            self.ParamInfo.BBeOcclusionHide = false
            self.ParamInfo.BOutScreenHide = false
        end
        self.DistanceThreshold = self.MaxShowDistance
    end)
    if not ok then
        ugcprint("【TutorialMarker+ApplyShowParams】错误: " .. tostring(err))
        return false
    end
    return true
end

--- 构造：写入显示参数并启动光圈呼吸。
function TutorialMarker:Construct()
    if self.bInitDoOnce then
        return
    end
    self.bInitDoOnce = true
    ApplyShowParams(self)
    if self.Ring then
        UIMotionKit.PlayGuideSpotlight(self, self.Ring)
    end
end

--- 设置标记文字（引导文案由 TutorialSceneGuide 按步骤传入）。
--- @param text string 目标提示文字，如「在这里投喂」
--- @return boolean ok 是否写入成功
function TutorialMarker:SetGuideText(text)
    if not self.Label or not self.Label.SetText then
        return false
    end
    local ok, err = pcall(function()
        self.Label:SetText(tostring(text or ""))
    end)
    if not ok then
        ugcprint("【TutorialMarker+SetGuideText】错误: " .. tostring(err))
        return false
    end
    return true
end

--- 销毁时释放本控件动效句柄。
function TutorialMarker:Destruct()
    UIMotionKit.Release(self)
end

return TutorialMarker
