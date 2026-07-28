---@class Work_C:AActor
---@field DefaultSceneRoot USceneComponent
--Edit Below--
-- 旧 districtDisplay/Work 标记物：禁止再挂 3DUI，避免与 WorkingArea 本体挂载重复
local districtDisplayBox = {}

function districtDisplayBox:ReceiveBeginPlay()
    --[[ output log disabled ]]
    --[[ output log disabled ]]

    -- 注意：不调用 SuperClass.ReceiveBeginPlay，防止蓝图事件图残留 AddObjectPositionUI
    --[[ output log disabled ]]
end

function districtDisplayBox:ReceiveEndPlay()
    ugcprint("【districtDisplay.Work+ReceiveEndPlay】=== 开始[旧Work标记物结束] ===")
    ugcprint("【districtDisplay.Work+ReceiveEndPlay】=== [旧Work标记物结束]完毕：成功 ===")
end

return districtDisplayBox
