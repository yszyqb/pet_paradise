---@class Work11_C:AActor
---@field DefaultSceneRoot USceneComponent
--Edit Below--
-- 旧 districtDisplay 标记物：禁止再挂 3DUI，避免与 WorkingArea 本体挂载重复
local districtDisplayMarker = {}

function districtDisplayMarker:ReceiveBeginPlay()
    ugcprint("【Work11_C+ReceiveBeginPlay】=== 开始[旧标记物禁用挂载] ===")
    ugcprint("【Work11_C+ReceiveBeginPlay】数据: self=" .. tostring(self)
        .. ", 说明=不再调用 SuperClass，避免蓝图图节点二次挂载UI")
    -- 注意：不调用 SuperClass.ReceiveBeginPlay，防止蓝图事件图残留 AddObjectPositionUI
    ugcprint("【Work11_C+ReceiveBeginPlay】=== [旧标记物禁用挂载]完毕：成功 ===")
end

function districtDisplayMarker:ReceiveEndPlay()
    ugcprint("【Work11_C+ReceiveEndPlay】=== 开始[旧标记物结束] ===")
    ugcprint("【Work11_C+ReceiveEndPlay】=== [旧标记物结束]完毕：成功 ===")
end

return districtDisplayMarker
