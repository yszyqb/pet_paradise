---@class Clean_C:SkillBase_C
--Edit Below--
local CareZoneSkillHelper = require("Script.Common.Utils.CareZoneSkillHelper")

local Clean = {}

local CARE_TYPE = CareZoneSkillHelper.CARE_TYPES.Clean

local function SyncAdvancedCareState(itemHandle, isEquipped)
    local playerController = CareZoneSkillHelper.ResolveItemOwnerController(itemHandle)
    if not playerController or not playerController.SetAdvancedCareEquipped then
        return
    end

    playerController:SetAdvancedCareEquipped(CARE_TYPE, isEquipped == true)
end

--[[V2背包事件]]--
--[[
--- func 能否更新此物品实例，可重载并自定义(服务端生效)
---@param NewItemCount number 新物品数量
---@param OldItemCount number 旧物品数量
---@return 是否允许物品数量更新，若不允许，物品添加或移除操作可能失败
-- function Clean:CanUpdateItemCountV2(NewItemCount, OldItemCount)
--     return Clean.SuperClass.CanUpdateItemCountV2(self, NewItemCount, OldItemCount);
-- end

--- func 物品数量更新后回调，可重载并自定义(服务端生效)
---@param NewItemCount number 新物品数量
---@param OldItemCount number 旧物品数量
-- function Clean:OnUpdateItemCountV2(NewItemCount, OldItemCount)
--     Clean.SuperClass.OnUpdateItemCountV2(self, NewItemCount, OldItemCount);
-- end

--- func 能否使用物品，可重载并自定义(服务端生效)
---@return 物品是否能够被使用
-- function Clean:CanUseV2()
--     return Clean.SuperClass.CanUseV2(self);
-- end

--- func 当物品被使用回调，可重载并自定义(服务端生效)
-- function Clean:OnUseV2()
--     Clean.SuperClass.OnUseV2(self);
-- end

--- func 当物品被取消使用，与UseItem对应，用于清理状态，应当支持多次调用，不产生额外副作用，移除物品时自动调用，可重载并自定义(服务端生效)
-- function Clean:OnDisuseV2()
--     Clean.SuperClass.OnDisuseV2(self);
-- end

--- func 其他物品能否附加到此槽位(服务端生效)
---@param SlotName string 槽位名称
---@param ItemDefineID userdata 物品ID
-- function Clean:CanAttachToSlot(SlotName, ItemDefineID)
--     return Clean.SuperClass.CanAttachToSlot(self, SlotName, ItemDefineID);
-- end

--- func 当其他物品附加到此槽位(服务端生效)
---@param SlotName string 槽位名称
---@param ItemDefineID userdata 物品ID
-- function Clean:OnAttachToSlot(SlotName, ItemDefineID)
--     Clean.SuperClass.OnAttachToSlot(self, SlotName, ItemDefineID);
-- end

--- func 当物品从此槽位移除(服务端生效)
---@param SlotName string 槽位名称
---@param ItemDefineID userdata 物品ID
-- function Clean:OnDetachBySlot(SlotName, ItemDefineID)
--     Clean.SuperClass.OnDetachBySlot(self, SlotName, ItemDefineID);
-- end

--- func 能否Attach到Parent物品上, 如果Parent为空物品, 说明将被Attach到背包装备槽位(服务端生效)
---@param ParentDefineID userdata 父物品ID
---@param SlotName string 槽位名称
---@return bool 能否Attach
-- function Clean:CanAttach(ParentDefineID, SlotName)
--     return Clean.SuperClass.CanAttach(self, ParentDefineID, SlotName);
-- end

--- func 当Attach到Parent物品上, 如果Parent为空物品, 说明是被Attach到背包装备槽位(服务端生效)
---@param ParentDefineID userdata 父物品ID
---@param SlotName string 槽位名称
-- function Clean:OnAttach(ParentDefineID, SlotName)
--     Clean.SuperClass.OnAttach(self, ParentDefineID, SlotName);
-- end

--- func 当从Parent物品上解除Attach, 如果Parent为空物品, 说明是从背包装备槽位解除装备(服务端生效)
---@param ParentDefineID userdata 父物品ID
---@param SlotName string 槽位名称
-- function Clean:OnDetach(ParentDefineID, SlotName)
--     Clean.SuperClass.OnDetach(self, ParentDefineID, SlotName);
-- end

--- func 当物品被装备前，检查能否装备(服务端生效)
---@return bool 能否装备
-- function Clean:CanEquip()
--     return Clean.SuperClass.CanEquip(self);
-- end

--- func 当物品被装备回调(服务端生效)
-- function Clean:OnEquip()
--     Clean.SuperClass.OnEquip(self);
-- end

--- func 当物品被卸下回调(服务端生效)
-- function Clean:OnUnEquip()
--     Clean.SuperClass.OnUnEquip(self);
-- end

--- func 当物品在背包中被交换槽位前，检查能否交换(服务端生效)
---@param OldSlotName string 旧槽位名称
---@param NewSlotName string 新槽位名称
---@return 能否交换到新槽位
-- function Clean:CanSwapEquipSlot(OldSlotName, NewSlotName)
--     return Clean.SuperClass.CanSwapEquipSlot(self, OldSlotName, NewSlotName);
-- end

--- func 当物品被交换到新装备槽位后回调(服务端生效)
---@param OldSlotName string 旧槽位名称
---@param NewSlotName string 新槽位名称
-- function Clean:OnSwapEquipSlot(OldSlotName, NewSlotName)
--     Clean.SuperClass.OnSwapEquipSlot(self, OldSlotName, NewSlotName);
-- end

--- func 当物品开始使用时回调，可重载并自定义(服务端生效)
-- function Clean:UGC_OnStartUse()
--     Clean.SuperClass.UGC_OnStartUse(self)
-- end

--- func 当物品停止使用时回调，可重载并自定义(服务端生效)，在OnUseV2后调用
-- function Clean:UGC_OnStopUse(Reason)
    Clean.SuperClass.UGC_OnStopUse(self, Reason)
-- end
]]--

function Clean:OnEquip()
    if Clean.SuperClass and Clean.SuperClass.OnEquip then
        Clean.SuperClass.OnEquip(self)
    end

    SyncAdvancedCareState(self, true)
end

function Clean:OnUnEquip()
    if Clean.SuperClass and Clean.SuperClass.OnUnEquip then
        Clean.SuperClass.OnUnEquip(self)
    end

    SyncAdvancedCareState(self, false)
end

function Clean:OnAttachToSlot(SlotName, ItemDefineID)
    if Clean.SuperClass and Clean.SuperClass.OnAttachToSlot then
        Clean.SuperClass.OnAttachToSlot(self, SlotName, ItemDefineID)
    end

    if SlotName == CareZoneSkillHelper.EQUIP_SLOT then
        SyncAdvancedCareState(self, true)
    end
end

function Clean:OnDetachBySlot(SlotName, ItemDefineID)
    if Clean.SuperClass and Clean.SuperClass.OnDetachBySlot then
        Clean.SuperClass.OnDetachBySlot(self, SlotName, ItemDefineID)
    end

    if SlotName == CareZoneSkillHelper.EQUIP_SLOT then
        SyncAdvancedCareState(self, false)
    end
end

function Clean:OnAttach(ParentDefineID, SlotName)
    if Clean.SuperClass and Clean.SuperClass.OnAttach then
        Clean.SuperClass.OnAttach(self, ParentDefineID, SlotName)
    end

    if SlotName == CareZoneSkillHelper.EQUIP_SLOT then
        SyncAdvancedCareState(self, true)
    end
end

function Clean:OnDetach(ParentDefineID, SlotName)
    if Clean.SuperClass and Clean.SuperClass.OnDetach then
        Clean.SuperClass.OnDetach(self, ParentDefineID, SlotName)
    end

    if SlotName == CareZoneSkillHelper.EQUIP_SLOT then
        SyncAdvancedCareState(self, false)
    end
end

function Clean:OnSwapEquipSlot(OldSlotName, NewSlotName)
    if Clean.SuperClass and Clean.SuperClass.OnSwapEquipSlot then
        Clean.SuperClass.OnSwapEquipSlot(self, OldSlotName, NewSlotName)
    end

    if NewSlotName == CareZoneSkillHelper.EQUIP_SLOT then
        SyncAdvancedCareState(self, true)
    elseif OldSlotName == CareZoneSkillHelper.EQUIP_SLOT then
        SyncAdvancedCareState(self, false)
    end
end

--- func 当物品被使用回调，可重载并自定义(服务端生效)
function Clean:OnUseV2()
    if Clean.SuperClass and Clean.SuperClass.OnUseV2 then
        Clean.SuperClass.OnUseV2(self)
    end
    if UGCGameSystem.IsServer() then
        local ownBackpackComponent = UGCItemSystemV2.GetOwnBackpackComponent(self) -- 当前物品所属背包组件
        local playerController = ownBackpackComponent and ownBackpackComponent:GetOwner() or nil -- 当前玩家控制器
        local itemId = self and self.DefineID and self.DefineID.TypeSpecificID or nil -- 当前物品实际ID
        local countReadOk, countResult = pcall(function() -- 服务端库存读取保护
            return UGCBackpackSystemV2.GetItemCountV2(playerController, itemId)
        end)
        local serverInventoryCount = countReadOk and math.max(0, math.floor(tonumber(countResult) or 0)) or 0 -- 打开UI时的服务端库存
        ugcprint("【Clean.lua+OnUseV2】数据: self=" .. tostring(self) .. ", PlayerController=" .. tostring(playerController) .. ", ItemID=" .. tostring(itemId) .. ", ServerInventoryCount=" .. tostring(serverInventoryCount) .. ", CountReadOk=" .. tostring(countReadOk))
        ugcprint("【Clean.lua+OnUseV2】分支: 服务端打开柔顺喷雾批量使用UI")
        if playerController then
            UnrealNetwork.CallUnrealRPC(playerController, playerController, "FWDRPC_Call", "ClientOpenUseItem", "柔顺喷雾", serverInventoryCount)
        else
            ugcprint("【Clean.lua+OnUseV2】错误: PlayerController为空，无法打开选择UI")
        end
        return
    end
    ugcprint("【Clean.lua+OnUseV2】分支: 当前为客户端，不执行服务端打开UI逻辑")
end

return Clean
