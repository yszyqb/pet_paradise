---@class Feed_C:AActor
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local districtDisplayBox = {}

-- 旧标记物挂载已停用：喂食区 3DUI 改为挂在 WSQY 本体上，避免双 UI
function districtDisplayBox:ReceiveBeginPlay()
    --[[ output log disabled ]]
    -- 不调用 SuperClass，防止蓝图图再次挂 UI
end

function districtDisplayBox:ReceiveEndPlay()
    --[[ output log disabled ]]
end

return districtDisplayBox
