local BackpackCapacityHelper = require("Script.Common.Utils.BackpackCapacityHelper") -- 【项5】背包容量统一守卫

local DailyWorkCount = {
    -- 可配置参数定义，参数将显示在Action配置面板
    -- 例：
    -- MyIntParameter = 0
    PlayerKey = 0,
}

-- 触发器激活时，将执行Action的Execute
function DailyWorkCount:Execute(...)
    local PlayerKey = self.PlayerKey
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerKey(PlayerKey)
    local PlayerController = UGCGameSystem.GetPlayerControllerByPlayerKey(PlayerKey)
    UGCAttributeSystem.AddGameAttributeChangedDelegate(PlayerPawn, 'DaylityWorkCount',
        function(AttributeOwner, AttrName, AttrValue)
            --[[ output log disabled ]]
            local GamePartActor = UGCGamePartSystem.GetGamePartGlobalActor("VirtualItemManager");
            GamePartActor:AddVirtualItem(PlayerController, 1024, 1)
        end
    )
    --[[ output log disabled ]]
    UGCAttributeSystem.AddGameAttributeChangedDelegate(PlayerPawn, 'DaylityPerfectWorkCount',
        function(AttributeOwner, AttrName, AttrValue)
            --[[ output log disabled ]]
            local GamePartActor = UGCGamePartSystem.GetGamePartGlobalActor("VirtualItemManager");
            GamePartActor:AddVirtualItem(PlayerController, 1025, 1)
        end
    )
    UGCAttributeSystem.AddGameAttributeChangedDelegate(PlayerPawn,
        'Level',
        function(AttributeOwner, AttrName, CurValue)
            if CurValue % 10 == 0 then
                local GamePartActor = UGCGamePartSystem.GetGamePartGlobalActor("VirtualItemManager");
                local ItemID = GamePartActor:GetMappedItemID(1016)
                -- 【项5】背包容量前置拦截：满包时提示玩家且不发奖励
                BackpackCapacityHelper.TryAddItem(PlayerPawn, ItemID, 1, "DailyWorkCount.LevelUpReward")
            end
        end
    )
    -- UGCAttributeSystem.AddGameAttributeChangedDelegate(PlayerPawn, 'Gold', function(AttributeOwner, AttrName, CurValue)
    --     local Count = UGCBackpackSystemV2.GetItemCountV2(AttributeOwner, 8310001)
    --     UGCBackpackSystemV2.RemoveItemV2(AttributeOwner, 8310001, Count)
    --     UGCBackpackSystemV2.AddItemV2(AttributeOwner, 8310001, CurValue)
    -- end)
    return true
end

--[[
-- 需要勾选Action的EnableTick，才会执行Update
-- 触发器激活后，将在每个tick执行Action的Update，直到self.bEnableActionTick为false
function DailyWorkCount:Update(DeltaSeconds)

end
]]

return DailyWorkCount
