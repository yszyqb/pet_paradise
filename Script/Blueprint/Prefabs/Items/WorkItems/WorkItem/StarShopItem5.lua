---@class StarShopItem5_C:Template_ItemHandle_C
--Edit Below--
local StarShopItem5 = {}
--- 只在服务端读取真实持有人，扣除和效果由统一服务处理。
function StarShopItem5:UGC_OnStartUse()
    if not UGCGameSystem.IsServer() then return end
    local ok,err=pcall(function()
        local bag=assert(UGCItemSystemV2.GetOwnBackpackComponent(self))
        require("Script.Common.ShopItemService").Use(bag:GetOwner(),5)
    end)
    if not ok then ugcprint("【StarShopItem5+UGC_OnStartUse】错误 error="..tostring(err)) end
end
return StarShopItem5
