---@class ZhuChen_C:UUserWidget
---@field UTRichTextBlock_82 UUTRichTextBlock
--Edit Below--
local WorldPlate = require("Script.Common.UI.WorldPlateStyle")
local ZhuChen = {}

function ZhuChen:Construct()
	pcall(WorldPlate.Portal, self, self.UTRichTextBlock_82, "主城传送门", "FFE2A0")
end

return ZhuChen
