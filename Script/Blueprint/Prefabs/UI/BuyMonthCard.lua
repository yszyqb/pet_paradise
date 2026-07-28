---@class BuyMonthCard_C:UUserWidget
---@field Button_117 UButton
---@field CardDays UTextBlock
--Edit Below--
local BuyMonthCard = { bInitDoOnce = false }
local UIUtils = require('Script.Common.UI.UIUtils')

function BuyMonthCard:Construct()
    self:Init()
end

-- function BuyMonthCard:Tick(MyGeometry, InDeltaTime)

-- end

-- function BuyMonthCard:Destruct()

-- end
function BuyMonthCard:Init()
    if self.bInitDoOnce then
        return
    end
    self.bInitDoOnce = true
    self.Button_117.OnClicked:Add(self.Button_117_OnClicked, self)
end

function BuyMonthCard:Button_117_OnClicked()
    UIUtils:RemoveUI("BuyMonthCard")
end

return BuyMonthCard
