---@class Gongzq_C:UUserWidget
---@field UTRichTextBlock_67 UUTRichTextBlock
--Edit Below--
local WorldPlate = require("Script.Common.UI.WorldPlateStyle")
local Gongzq = {}

function Gongzq:Construct()
	pcall(WorldPlate.Portal, self, self.UTRichTextBlock_67, "工作区传送门", "BCE5FF")
	-- 旧版右下角有一个未绑定的 TextBlock 占位符，防止大画布时露出。
	pcall(function()
		local placeholder = self:GetWidgetFromName("TextBlock_82")
		if placeholder then placeholder:SetVisibility(ESlateVisibility.Collapsed) end
	end)
end

return Gongzq
