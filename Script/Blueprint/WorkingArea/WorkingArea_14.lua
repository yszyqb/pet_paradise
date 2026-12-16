---@class WorkingArea_14_C:StaticMeshActor
---@field Box UBoxComponent
---@field Sphere UStaticMeshComponent
---@field Level int32
---@field BaseWorkGold float
---@field BaseWorkExp float
---@field IsSupremeArea bool
---@field WorkingLevel int32
--Edit Below--
local Zone = require("Script.Common.Utils.WorkingAreaZone")
local WorkingArea = {}

function WorkingArea:ReceiveBeginPlay()
    Zone.Begin(self, 14)
end

function WorkingArea:ReceiveEndPlay()
    Zone.EndPlay(self)
    if WorkingArea.SuperClass and WorkingArea.SuperClass.ReceiveEndPlay then
        WorkingArea.SuperClass.ReceiveEndPlay(self)
    end
end

-- [Editor Generated Lua] function define Begin:
-- [Editor Generated Lua] function define End;
return WorkingArea
