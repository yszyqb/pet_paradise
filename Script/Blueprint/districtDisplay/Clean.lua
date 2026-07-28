---@class Clean_C:AActor
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local districtDisplayBox = {}

-- 旧标记物挂载已停用：清洗区 3DUI 改为挂在 QLQY 本体上，避免双 UI
function districtDisplayBox:ReceiveBeginPlay()
    ugcprint("【districtDisplay/Clean+ReceiveBeginPlay】分支: 旧标记物挂载已停用，跳过 SuperClass 与 AddObjectPositionUI")
end

function districtDisplayBox:ReceiveEndPlay()
    ugcprint("【districtDisplay/Clean+ReceiveEndPlay】分支: 旧标记物无 UI 可卸载")
end

return districtDisplayBox
