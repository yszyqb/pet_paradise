local Warehouse = {
    Actor = {},
    Behavior = 0.0,
}

-- 触发器激活时，将执行Action的Execute
function Warehouse:Execute(...)
    ugcprint("[Warehouse] 开始执行Execute函数，当前Behavior="..tostring(Warehouse.Behavior))
    
    if Warehouse.Behavior == 1 then
        ugcprint("[Warehouse] Behavior=1，开始隐藏Actor")
        UGCAttributeSystem.SetGameAttributeValue(Warehouse.Actor, "Behavior", 2)
        ugcprint("[Warehouse] 已设置Behavior属性为2")
		local TargetActor =  Warehouse.Actor -- 获取目标实体的代码  
        ugcprint("[Warehouse] 获取TargetActor: "..tostring(TargetActor))
        TargetActor:SetActorHiddenInGame(true)
        ugcprint("[Warehouse] 已隐藏Actor")
        
	elseif Warehouse.Behavior == 2 then
        ugcprint("[Warehouse] Behavior=2，开始显示Actor")
        UGCAttributeSystem.SetGameAttributeValue(Warehouse.Actor, "Behavior", 1)
        ugcprint("[Warehouse] 已设置Behavior属性为1")
		local TargetActor =  Warehouse.Actor -- 获取目标实体的代码  
        ugcprint("[Warehouse] 获取TargetActor: "..tostring(TargetActor))
        TargetActor:SetActorHiddenInGame(false)
        ugcprint("[Warehouse] 已显示Actor")
        
	elseif Warehouse.Behavior == 3 then
        ugcprint("[Warehouse] Behavior=3，无执行逻辑")
		
	else
        ugcprint("[Warehouse] 未知Behavior值: "..tostring(Warehouse.Behavior))
    end
    
    ugcprint("[Warehouse] Execute函数执行完成，返回true")
    return true
end

--[[
-- 需要勾选Action的EnableTick，才会执行Update
-- 触发器激活后，将在每个tick执行Action的Update，直到self.bEnableActionTick为false
function Warehouse:Update(DeltaSeconds)

end
]]

return Warehouse