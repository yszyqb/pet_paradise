local Warehouse = {
    Actor = {},
    Behavior = 0.0,
}

-- 触发器激活时，将执行Action的Execute
function Warehouse:Execute(...)
    --[[ output log disabled ]]
    
    if Warehouse.Behavior == 1 then
        --[[ output log disabled ]]
        UGCAttributeSystem.SetGameAttributeValue(Warehouse.Actor, "Behavior", 2)
        --[[ output log disabled ]]
		local TargetActor =  Warehouse.Actor -- 获取目标实体的代码  
        --[[ output log disabled ]]
        TargetActor:SetActorHiddenInGame(true)
        --[[ output log disabled ]]
        
	elseif Warehouse.Behavior == 2 then
        --[[ output log disabled ]]
        UGCAttributeSystem.SetGameAttributeValue(Warehouse.Actor, "Behavior", 1)
        --[[ output log disabled ]]
		local TargetActor =  Warehouse.Actor -- 获取目标实体的代码  
        --[[ output log disabled ]]
        TargetActor:SetActorHiddenInGame(false)
        --[[ output log disabled ]]
        
	elseif Warehouse.Behavior == 3 then
        --[[ output log disabled ]]
		
	else
        --[[ output log disabled ]]
    end
    
    --[[ output log disabled ]]
    return true
end

--[[
-- 需要勾选Action的EnableTick，才会执行Update
-- 触发器激活后，将在每个tick执行Action的Update，直到self.bEnableActionTick为false
function Warehouse:Update(DeltaSeconds)

end
]]

return Warehouse