---@class ItemPadAgain_C:UUserWidget
---@field Image_73 UImage
---@field Image_304 UImage
---@field Image_530 UImage
--Edit Below--
local ItemPadAgain = { bInitDoOnce = false }


function ItemPadAgain:Construct()
    ugcprint("ItemPadAgain:Construct")
end

-- function ItemPadAgain:Tick(MyGeometry, InDeltaTime)

-- end

-- function ItemPadAgain:Destruct()

-- end
function ItemPadAgain:InitData(DataTable)
    -- 异步加载物品图标纹理并设置到Image控件
    local weakSelf = WeakObjectPtr(self)
    ugcprint("观看礼包")
end

return ItemPadAgain
