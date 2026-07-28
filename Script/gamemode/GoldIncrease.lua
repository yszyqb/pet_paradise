local GoldIncrease = {
    Player = {};
    GoldIncrease = 0.0;
}

-- 触发器激活时，将执行Action的Execute 
function GoldIncrease:Execute(...)
    ugcprint("GoldIncrease:Execute"..tostring(self.GoldIncrease))
    local Gold = "Gold"
     local NewGold = UGCAttributeSystem.GetGameAttributeValue(self.Player, Gold) + self.GoldIncrease  
        UGCAttributeSystem.SetGameAttributeValue(self.Player, Gold, NewGold) 
        self.Player:ClientRPC("SyncGold", NewGold)
    return true
end


--[[
-- 需要勾选Action的EnableTick，才会执行Update
-- 触发器激活后，将在每个tick执行Action的Update，直到self.bEnableActionTick为false
function GoldIncrease:Update(DeltaSeconds)

end
]]

return GoldIncrease