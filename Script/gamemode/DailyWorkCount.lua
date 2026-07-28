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
            ugcprint("属性变化：" .. AttrName .. "，值：" .. AttrValue)
            local GamePartActor = UGCGamePartSystem.GetGamePartGlobalActor("VirtualItemManager");
            GamePartActor:AddVirtualItem(PlayerController, 1024, 1)
        end
    )
    ugcprint("绑定属性变化函数：玩家KEy：" .. PlayerKey)
    UGCAttributeSystem.AddGameAttributeChangedDelegate(PlayerPawn, 'DaylityPerfectWorkCount',
        function(AttributeOwner, AttrName, AttrValue)
            ugcprint("属性变化：" .. AttrName .. "，值：" .. AttrValue)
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
                UGCBackpackSystemV2.AddItemV2(PlayerPawn, ItemID, 1)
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
