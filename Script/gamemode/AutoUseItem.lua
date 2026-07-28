local AutoUseItem = {
    Player = {},
    Pet = {},
}

-- 触发器激活时，将执行Action的Execute
function AutoUseItem:Execute(...)
    local PlayerDefineIDs = UGCBackpackSystemV2.GetItemDefineIDsByIDV2(self.Player)
    if PlayerDefineIDs ~= nil then
    UGCBackpackSystemV2.UseItemV2(self.Player,PlayerDefineIDs[1])
    end
    return true
end

--[[
-- 需要勾选Action的EnableTick，才会执行Update
-- 触发器激活后，将在每个tick执行Action的Update，直到self.bEnableActionTick为false
function AutoUseItem:Update(DeltaSeconds)

end
]]

return AutoUseItem