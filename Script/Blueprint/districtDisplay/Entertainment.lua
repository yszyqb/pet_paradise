---@class Entertainment_C:AActor
---@field DefaultSceneRoot USceneComponent
--Edit Below--
local Entertainment = {}

-- 旧标记物挂载已停用：娱乐区 3DUI 改为挂在 YLQY_* 本体上，避免双 UI
function Entertainment:ReceiveBeginPlay()
    ugcprint("【districtDisplay/Entertainment+ReceiveBeginPlay】分支: 旧标记物挂载已停用，跳过 SuperClass 与 AddObjectPositionUI")
end

function Entertainment:ReceiveEndPlay()
    ugcprint("【districtDisplay/Entertainment+ReceiveEndPlay】分支: 旧标记物无 UI 可卸载")
end

return Entertainment
