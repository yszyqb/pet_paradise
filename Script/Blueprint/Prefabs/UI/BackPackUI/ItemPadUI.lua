---@class ItemPadUI_C:UUserWidget
---@field Image_44 UImage
--Edit Below--
local ItemPadUI = { bInitDoOnce = false }


function ItemPadUI:Construct()
    ugcprint("增加背包成功")
end

function ItemPadUI:InitData(DataTable)
    --[[ output log disabled ]]
    local weakSelf = WeakObjectPtr(self)
    local ItemID = DataTable.ItemDefineID.TypeSpecificID
    UGCObjectUtility.AsyncLoadObjectBySoftPath(
        UGCItemSystemV2.GetItemIconTextureV2(ItemID),
        function(LoadedTexture)
            if weakSelf:IsValid() and LoadedTexture then
                weakSelf:Get().Image_44:SetBrushFromTexture(LoadedTexture, true)
            end
        end
    )
end

-- function ItemPadUI:Tick(MyGeometry, InDeltaTime)

-- end

-- function ItemPadUI:Destruct()

-- end

return ItemPadUI
