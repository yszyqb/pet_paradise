local TipsCommands = {}

local TipsPopupHelper = require("Script.Common.UI.TipsPopupHelper")

local GM_DEBUG_TIPS_ZORDER = 1000
local GM_DEBUG_TIPS_DURATION = 1.8

local DEBUG_TIPS_MESSAGE = "测试显示文本"

function TipsCommands:OnGMDebugTipsWidgetClosed(widget)
    if widget and self._gmDebugTipsWidget == widget then
        self._gmDebugTipsWidget = nil
    end
end

function TipsCommands.C_ShowGMDebugTips(self, param, PC)
    TipsCommands._gmDebugTipsWidget = TipsPopupHelper.Show(
        PC,
        DEBUG_TIPS_MESSAGE,
        GM_DEBUG_TIPS_DURATION,
        TipsCommands,
        GM_DEBUG_TIPS_ZORDER
    )
end

return TipsCommands
