---@class ItemPadAgain_C:UUserWidget
---@field Image_73 UImage
---@field Image_304 UImage
---@field Image_530 UImage
--Edit Below--
local ItemPadAgain = { bInitDoOnce = false }


function ItemPadAgain:Construct()
    --[[ output log disabled ]]
end

-- function ItemPadAgain:Tick(MyGeometry, InDeltaTime)

-- end

-- function ItemPadAgain:Destruct()

-- end
function ItemPadAgain:InitData(DataTable)
    -- 异步加载物品图标纹理并设置到Image控件
    local weakSelf = WeakObjectPtr(self)
    --[[ output log disabled ]]
end

return ItemPadAgain
