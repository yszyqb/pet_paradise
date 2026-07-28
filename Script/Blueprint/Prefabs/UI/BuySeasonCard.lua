---@class BuySeasonCard_C:UUserWidget
---@field SeasonCardImage UImage
---@field SeasonDays UTextBlock
--Edit Below--
local BuySeasonCard = { bInitDoOnce = false }

local UIUtils = require('Script.Common.UI.UIUtils')

function BuySeasonCard:Construct()
	self:LuaInit()
end

-- function BuySeasonCard:Tick(MyGeometry, InDeltaTime)

-- end

-- function BuySeasonCard:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function BuySeasonCard:LuaInit()
	if self.bInitDoOnce then
		return
	end
	self.bInitDoOnce = true

	-- [Editor Generated Lua] BindingProperty Begin:
	self.SeasonCardImage.OnMouseButtonDownEvent:Bind(self.SeasonCardImage_OnMouseButtonDownEvent, self)
	-- [Editor Generated Lua] BindingProperty End;

	-- [Editor Generated Lua] BindingEvent Begin:
	-- [Editor Generated Lua] BindingEvent End;
end

-- function BuySeasonCard:Image_100_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
-- 	return nil;
-- end

function BuySeasonCard:SeasonCardImage_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	UIUtils:RemoveUI("BuySeasonCard")
	return nil
end

-- [Editor Generated Lua] function define End;

return BuySeasonCard
