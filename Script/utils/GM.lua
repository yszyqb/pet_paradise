local GM = {}

local MenuRegistry = require("Script.utils.GMModules.MenuRegistry")

local CommandModules = {
    require("Script.utils.GMModules.RankCommands"),
    require("Script.utils.GMModules.ItemCommands"),
    require("Script.utils.GMModules.PetCommands"),
    require("Script.utils.GMModules.GoldCommands"),
    require("Script.utils.GMModules.TipsCommands"),
    require("Script.utils.GMModules.BackgroundMusicCommands"),
    require("Script.utils.GMModules.DataCommands"),
    require("Script.utils.GMModules.AttrCommands"),
    require("Script.utils.GMModules.ChenHaoCommands"),
    require("Script.utils.GMModules.TimeCommands"),
    require("Script.utils.GMModules.RideCommands"),
    require("Script.utils.GMModules.SpawnBoxCommands"),
    require("Script.utils.GMModules.OfflineIncomeCommands"),
    require("Script.utils.GMModules.GrayTestCommands"),
    require("Script.Function.GameSessionTestService"),
}

local function BindCommands(Target, CommandSet)
    for CommandName, CommandFunc in pairs(CommandSet) do
        Target[CommandName] = CommandFunc
    end
end

for _, CommandSet in ipairs(CommandModules) do
    BindCommands(GM, CommandSet)
end

function GM:Register(DebugUI)
    return MenuRegistry.BuildMenu(DebugUI)
end

return GM
