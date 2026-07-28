---@class Entertainment_C:AActor
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local Entertainment = {}

-- 旧标记物挂载已停用：娱乐区 3DUI 改为挂在 YLQY_* 本体上，避免双 UI
function Entertainment:ReceiveBeginPlay()
    --[[ output log disabled ]]
end

function Entertainment:ReceiveEndPlay()
    --[[ output log disabled ]]
end

return Entertainment
