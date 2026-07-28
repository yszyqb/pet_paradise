---@class Work10_C:AActor
---@field DefaultSceneRoot USceneComponent
--Edit Below--
-- 旧 districtDisplay 标记物：禁止再挂 3DUI，避免与 WorkingArea 本体挂载重复
local districtDisplayMarker = {}

function districtDisplayMarker:ReceiveBeginPlay()
    --[[ output log disabled ]]
    --[[ output log disabled ]]

    -- 注意：不调用 SuperClass.ReceiveBeginPlay，防止蓝图事件图残留 AddObjectPositionUI
    --[[ output log disabled ]]
end

function districtDisplayMarker:ReceiveEndPlay()
    ugcprint("【Work10_C+ReceiveEndPlay】=== 开始[旧标记物结束] ===")
    ugcprint("【Work10_C+ReceiveEndPlay】=== [旧标记物结束]完毕：成功 ===")
end

return districtDisplayMarker
