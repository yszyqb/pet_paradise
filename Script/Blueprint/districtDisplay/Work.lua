---@class Work_C:AActor
---@field DefaultSceneRoot USceneComponent
--Edit Below--
-- 旧 districtDisplay/Work 标记物：禁止再挂 3DUI，避免与 WorkingArea 本体挂载重复
local districtDisplayBox = {}

function districtDisplayBox:ReceiveBeginPlay()
    ugcprint("【districtDisplay.Work+ReceiveBeginPlay】=== 开始[旧Work标记物禁用挂载] ===")
    ugcprint("【districtDisplay.Work+ReceiveBeginPlay】数据: self=" .. tostring(self)
        .. ", 说明=不再调用 SuperClass，避免蓝图图节点二次挂载UI")
    -- 注意：不调用 SuperClass.ReceiveBeginPlay，防止蓝图事件图残留 AddObjectPositionUI
    ugcprint("【districtDisplay.Work+ReceiveBeginPlay】=== [旧Work标记物禁用挂载]完毕：成功 ===")
end

function districtDisplayBox:ReceiveEndPlay()
    ugcprint("【districtDisplay.Work+ReceiveEndPlay】=== 开始[旧Work标记物结束] ===")
    ugcprint("【districtDisplay.Work+ReceiveEndPlay】=== [旧Work标记物结束]完毕：成功 ===")
end

return districtDisplayBox
