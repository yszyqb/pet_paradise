local WorkDistrictDisplayRegistry = require("Script.Common.Utils.WorkDistrictDisplayRegistry")

local WorkDistrictDisplayActor = {}

function WorkDistrictDisplayActor.Create(workId, groupId, uiPath, offset)
    local actor = {}

    function actor:ReceiveBeginPlay()
        if actor.SuperClass and actor.SuperClass.ReceiveBeginPlay then
            actor.SuperClass.ReceiveBeginPlay(self)
        end

        WorkDistrictDisplayRegistry.Register(workId, groupId, self, uiPath, offset)
    end

    function actor:ReceiveEndPlay()
        WorkDistrictDisplayRegistry.Unregister(workId, self)

        if actor.SuperClass and actor.SuperClass.ReceiveEndPlay then
            actor.SuperClass.ReceiveEndPlay(self)
        end
    end

    return actor
end

return WorkDistrictDisplayActor
