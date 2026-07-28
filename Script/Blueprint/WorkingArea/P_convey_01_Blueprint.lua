---@class P_convey_01_Blueprint_C:Emitter
---@field Widget UWidgetComponent
---@field BP_PCWidgetCreateMgr BP_PCWidgetCreateMgr_C
---@field Box UBoxComponent
---@field TargetPortal AActor
--Edit Below--
--[[
    脚本名称：P_convey_01_Blueprint
    功能描述：传送点蓝图（类型1），检测玩家进入传送区域并通过 RPC 触发传送逻辑
--]]
local P_convey_01_Blueprint = {}

--[[
    函数功能：蓝图开始运行时触发，绑定碰撞重叠事件
    参数：无
    返回值：无
--]]
function P_convey_01_Blueprint:ReceiveBeginPlay()
    local funcName = "ReceiveBeginPlay"
    ugcprint(string.format("【P_convey_01_Blueprint+%s】=== 开始[绑定重叠事件] ===", funcName))

    -- 调用父类ReceiveBeginPlay
    P_convey_01_Blueprint.SuperClass.ReceiveBeginPlay(self)
    -- 绑定Box组件的Overlap事件回调
    self.Box.OnComponentBeginOverlap:Add(self.Box_OnComponentBeginOverlap, self)

    ugcprint(string.format("【P_convey_01_Blueprint+%s】=== [绑定重叠事件]完毕 ===", funcName))
end

--[[
函数 P_convey_01_Blueprint:ReceiveTick 已注释，当前未启用
--]]

--[[
函数 P_convey_01_Blueprint:ReceiveEndPlay 已注释，当前未启用
--]]

--[[
函数 P_convey_01_Blueprint:GetReplicatedProperties 已注释，当前未启用
--]]

--[[
函数 P_convey_01_Blueprint:GetAvailableServerRPCs 已注释，当前未启用
--]]

-- [Editor Generated Lua] function define Begin:
--[[
    函数功能：编辑器生成的初始化函数，保证组件事件只绑定一次
    参数：无
    返回值：无
--]]
function P_convey_01_Blueprint:LuaInit()
    local funcName = "LuaInit"
    --[[ output log disabled ]]

    -- 防止重复初始化
    if self.bInitDoOnce then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return
    end
    self.bInitDoOnce = true

    -- [Editor Generated Lua] BindingProperty Begin:
    -- [Editor Generated Lua] BindingProperty End;

    -- [Editor Generated Lua] BindingEvent Begin:
    -- 绑定Box组件的Overlap事件回调
    self.Box.OnComponentBeginOverlap:Add(self.Box_OnComponentBeginOverlap, self)
    -- [Editor Generated Lua] BindingEvent End;

    --[[ output log disabled ]]
end

--[[
    函数功能：Box组件碰撞重叠回调，玩家进入传送区域时触发
    参数：
        OverlappedComponent - 被重叠的组件
        OtherActor           - 进入触发区域的其他Actor（玩家Pawn）
        OtherComp            - OtherActor上发生重叠的组件
        OtherBodyIndex       - 碰撞体索引
        bFromSweep           - 是否来自扫描
        SweepResult          - 扫描结果
    返回值：nil
--]]
function P_convey_01_Blueprint:Box_OnComponentBeginOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex, bFromSweep, SweepResult)
    local funcName = "Box_OnComponentBeginOverlap"
    --[[ output log disabled ]]
    -- 输出关键上下文数据
    --[[ output log disabled ]]


    -- 服务端处理传送逻辑
    
        --[[ output log disabled ]]

        -- 通过PlayerPawn获取目标PlayerController
        -- API: UGCGameSystem.GetPlayerControllerByPlayerPawn 生效范围：服务器&客户端
        -- 来源: docs/api/class/和平全局接口/基础功能/UGCGameSystem.md
        local PlayerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(OtherActor)
        --[[ output log disabled ]]


        if PlayerController then
            -- 使用pcall保护RPC调用，防止异常崩溃
            -- API: UnrealNetwork.CallUnrealRPC 发送可靠单播RPC
            -- 来源: docs/api/class/和平全局接口/基础功能/UnrealNetwork.md
            local callOk, callErr = pcall(function()
                UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "KHDRPC_Call", "Map", 1)
            end)
            if not callOk then
                ugcprint(string.format("【P_convey_01_Blueprint+%s】错误: RPC调用失败=%s",
                    funcName, tostring(callErr)))
            else
                --[[ output log disabled ]]
            end
        else
            -- PlayerController为空时的警告
            ugcprint(string.format("【P_convey_01_Blueprint+%s】警告: PlayerController为nil，无法触发传送",
                funcName))
        end


    --[[ output log disabled ]]
    return nil
end
-- [Editor Generated Lua] function define End;

return P_convey_01_Blueprint
