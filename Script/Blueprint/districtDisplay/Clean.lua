---@class Clean_C:AActor
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local districtDisplayBox = {}

-- 旧标记物挂载已停用：清洗区 3DUI 改为挂在 QLQY 本体上，避免双 UI
function districtDisplayBox:ReceiveBeginPlay()
    --[[ output log disabled ]]
end

function districtDisplayBox:ReceiveEndPlay()
    --[[ output log disabled ]]
end

return districtDisplayBox
