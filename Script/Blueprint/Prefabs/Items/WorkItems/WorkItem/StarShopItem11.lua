---@class StarShopItem11_C:Template_ItemHandle_C
--Edit Below--
local StarShopItem11 = {}
--- 只在服务端读取真实持有人，扣除和效果由统一服务处理。
function StarShopItem11:UGC_OnStartUse()
    if not UGCGameSystem.IsServer() then return end
    local ok,err=pcall(function()
        local bag=assert(UGCItemSystemV2.GetOwnBackpackComponent(self))
        require("Script.Common.ShopItemService").Use(bag:GetOwner(),11)
    end)
    if not ok then ugcprint("【StarShopItem11+UGC_OnStartUse】错误 error="..tostring(err)) end
end
return StarShopItem11
