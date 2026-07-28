local UGCGameMode = require("Script.Blueprint.UGCGameMode")
local UGCAttributeGroup_Character = {}
local EXPTable ={200,300,400,500}
--[[
function UGCAttributeGroup_Character:ReceiveBeginPlay()
    UGCAttributeGroup_Character.SuperClass.ReceiveBeginPlay(self)
end
--]]

--[[
function UGCAttributeGroup_Character:ReceiveTick(DeltaTime)
    UGCAttributeGroup_Character.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function UGCAttributeGroup_Character:ReceiveEndPlay()
    UGCAttributeGroup_Character.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function UGCAttributeGroup_Character:GetReplicatedProperties()
    return
end
--]]

--[[
function UGCAttributeGroup_Character:GetAvailableServerRPCs()
    return
end
--]]



--升级函数；变化体型和玩家解锁打工区等级
function UGCAttributeGroup_Character:GetLevel_Override(OriginalValue, AttributeOwnerActor)
    -- local NewSize = math.floor((OriginalValue - 1) // 20) + 1
    -- local CurrentSize = UGCAttributeSystem.GetGameAttributeValue(AttributeOwnerActor, "Size")
    -- if NewSize ~= CurrentSize then
    --     UGCAttributeSystem.SetGameAttributeValue(AttributeOwnerActor, "Size", NewSize)
    -- end
    -- local Controller = UGCGameSystem.GetLocalPlayerController()
    -- local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(Controller)
    -- local WorkingLevel = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "WorkingLevel")
    -- local NewWorkingLevel = math.floor((OriginalValue - 1) // 10) + 1
    -- if WorkingLevel < NewWorkingLevel then
    --     ugcprint("NewWorkingLevel:" .. tostring(NewWorkingLevel))
    --     UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "WorkingLevel", NewWorkingLevel)
    -- end
	return OriginalValue;
end


-- -- 经验升级函数
function UGCAttributeGroup_Character:GetExperience_Override(OriginalValue, AttributeOwnerActor)
    -- UGCAttributeSystem.GetGameAttributeValue(AttributeOwnerActor, "Experience")
    -- local Level = UGCAttributeSystem.GetGameAttributeValue(AttributeOwnerActor, "Level")
    -- local MaxExp = UGCAttributeSystem.GetGameAttributeValue(AttributeOwnerActor, "MaxExp")
    -- -- local EXPMax =  EXPTable[Level]
    -- ugcprint("经验值:" .. tostring(OriginalValue))
    -- ugcprint("当前等级:" .. tostring(Level))
    -- if OriginalValue >= MaxExp then
    --     OriginalValue = OriginalValue - MaxExp
    --     UGCAttributeSystem.SetGameAttributeValue(AttributeOwnerActor, "Level", Level + 1)
    -- end
    -- ugcprint("经验值:" .. tostring(OriginalValue))
    
	return OriginalValue;
end

-- 新工作区解锁
function UGCAttributeGroup_Character:GetWorkingLevel_Override(OriginalValue, AttributeOwnerActor)
    
    -- local PlayerPawn = UGCActorComponentUtility.GetOwner(AttributeOwnerActor)
    -- local WorkingLevel = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "WorkingLevel")
    -- ugcprint( tostring(UGCAttributeSystem.GetGameAttributeValue(self, "WorkingLevel")))
    -- if WorkingLevel < OriginalValue then
        
    --     UGCGameSystem.SendModeCustomEvent( "WorkingAreaGenenate", PlayerPawn, math.floor(OriginalValue))
    --     ugcprint( tostring(UGCAttributeSystem.GetGameAttributeValue(self, "GetWorkingLevel")))
    -- end
	return OriginalValue;
end

function UGCAttributeGroup_Character:GetCleadliness_Override(OriginalValue, AttributeOwnerActor)
    
	return OriginalValue;
end

function UGCAttributeGroup_Character:GetHunger_Override(OriginalValue, AttributeOwnerActor)
    
	return OriginalValue;
end

function UGCAttributeGroup_Character:GetMood_Override(OriginalValue, AttributeOwnerActor)
	return OriginalValue;
end

function UGCAttributeGroup_Character:GetHP_Override(OriginalValue, AttributeOwnerActor)
	return OriginalValue;
end

function UGCAttributeGroup_Character:GetPetWorkNum_Override(OriginalValue, AttributeOwnerActor)
	return OriginalValue;
end

function UGCAttributeGroup_Character:GetCleanliness_Override(OriginalValue, AttributeOwnerActor)
	return OriginalValue;
end

return UGCAttributeGroup_Character