---@class CombatBox_C:ObjectPositionWidget
---@field UTRichTextBlock_0 UUTRichTextBlock
---@field UTRichTextBlock_34 UUTRichTextBlock
--Edit Below--
local WorldPlate = require("Script.Common.UI.WorldPlateStyle")
local CombatBox = {}

function CombatBox:Construct()
	pcall(WorldPlate.Area, self, "CombatBox", self.UTRichTextBlock_0, self.UTRichTextBlock_34)
end

return CombatBox
