---@class Interact_C:SkillBase_C
--Edit Below--
local CareZoneSkillHelper = require("Script.Common.Utils.CareZoneSkillHelper")

local Interact = {}

local CARE_TYPE = CareZoneSkillHelper.CARE_TYPES.Interact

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
-- function Interact:CanUpdateItemCountV2(NewItemCount, OldItemCount)
--     return Interact.SuperClass.CanUpdateItemCountV2(self, NewItemCount, OldItemCount);
-- end

--- func 物品数量更新后回调，可重载并自定义(服务端生效)
---@param NewItemCount number 新物品数量
---@param OldItemCount number 旧物品数量
-- function Interact:OnUpdateItemCountV2(NewItemCount, OldItemCount)
--     Interact.SuperClass.OnUpdateItemCountV2(self, NewItemCount, OldItemCount);
-- end

--- func 能否使用物品，可重载并自定义(服务端生效)
---@return 物品是否能够被使用
-- function Interact:CanUseV2()
--     return Interact.SuperClass.CanUseV2(self);
-- end

--- func 当物品被使用回调，可重载并自定义(服务端生效)
-- function Interact:OnUseV2()
--     Interact.SuperClass.OnUseV2(self);
-- end

--- func 当物品被取消使用，与UseItem对应，用于清理状态，应当支持多次调用，不产生额外副作用，移除物品时自动调用，可重载并自定义(服务端生效)
-- function Interact:OnDisuseV2()
--     Interact.SuperClass.OnDisuseV2(self);
-- end

--- func 其他物品能否附加到此槽位(服务端生效)
---@param SlotName string 槽位名称
---@param ItemDefineID userdata 物品ID
-- function Interact:CanAttachToSlot(SlotName, ItemDefineID)
--     return Interact.SuperClass.CanAttachToSlot(self, SlotName, ItemDefineID);
-- end

--- func 当其他物品附加到此槽位(服务端生效)
---@param SlotName string 槽位名称
---@param ItemDefineID userdata 物品ID
-- function Interact:OnAttachToSlot(SlotName, ItemDefineID)
--     Interact.SuperClass.OnAttachToSlot(self, SlotName, ItemDefineID);
-- end

--- func 当物品从此槽位移除(服务端生效)
---@param SlotName string 槽位名称
---@param ItemDefineID userdata 物品ID
-- function Interact:OnDetachBySlot(SlotName, ItemDefineID)
--     Interact.SuperClass.OnDetachBySlot(self, SlotName, ItemDefineID);
-- end

--- func 能否Attach到Parent物品上, 如果Parent为空物品, 说明将被Attach到背包装备槽位(服务端生效)
---@param ParentDefineID userdata 父物品ID
---@param SlotName string 槽位名称
---@return bool 能否Attach
-- function Interact:CanAttach(ParentDefineID, SlotName)
--     return Interact.SuperClass.CanAttach(self, ParentDefineID, SlotName);
-- end

--- func 当Attach到Parent物品上, 如果Parent为空物品, 说明是被Attach到背包装备槽位(服务端生效)
---@param ParentDefineID userdata 父物品ID
---@param SlotName string 槽位名称
-- function Interact:OnAttach(ParentDefineID, SlotName)
--     Interact.SuperClass.OnAttach(self, ParentDefineID, SlotName);
-- end

--- func 当从Parent物品上解除Attach, 如果Parent为空物品, 说明是从背包装备槽位解除装备(服务端生效)
---@param ParentDefineID userdata 父物品ID
---@param SlotName string 槽位名称
-- function Interact:OnDetach(ParentDefineID, SlotName)
--     Interact.SuperClass.OnDetach(self, ParentDefineID, SlotName);
-- end

--- func 当物品被装备前，检查能否装备(服务端生效)
---@return bool 能否装备
-- function Interact:CanEquip()
--     return Interact.SuperClass.CanEquip(self);
-- end

--- func 当物品被装备回调(服务端生效)
-- function Interact:OnEquip()
--     Interact.SuperClass.OnEquip(self);
-- end

--- func 当物品被卸下回调(服务端生效)
-- function Interact:OnUnEquip()
--     Interact.SuperClass.OnUnEquip(self);
-- end

--- func 当物品在背包中被交换槽位前，检查能否交换(服务端生效)
---@param OldSlotName string 旧槽位名称
---@param NewSlotName string 新槽位名称
---@return 能否交换到新槽位
-- function Interact:CanSwapEquipSlot(OldSlotName, NewSlotName)
--     return Interact.SuperClass.CanSwapEquipSlot(self, OldSlotName, NewSlotName);
-- end

--- func 当物品被交换到新装备槽位后回调(服务端生效)
---@param OldSlotName string 旧槽位名称
---@param NewSlotName string 新槽位名称
-- function Interact:OnSwapEquipSlot(OldSlotName, NewSlotName)
--     Interact.SuperClass.OnSwapEquipSlot(self, OldSlotName, NewSlotName);
-- end

--- func 当物品开始使用时回调，可重载并自定义(服务端生效)
-- function Interact:UGC_OnStartUse()
--     Interact.SuperClass.UGC_OnStartUse(self)
-- end

--- func 当物品停止使用时回调，可重载并自定义(服务端生效)，在OnUseV2后调用
-- function Interact:UGC_OnStopUse(Reason)
    Interact.SuperClass.UGC_OnStopUse(self, Reason)
-- end
]]--

function Interact:OnEquip()
    if Interact.SuperClass and Interact.SuperClass.OnEquip then
        Interact.SuperClass.OnEquip(self)
    end

    SyncAdvancedCareState(self, true)
end

function Interact:OnUnEquip()
    if Interact.SuperClass and Interact.SuperClass.OnUnEquip then
        Interact.SuperClass.OnUnEquip(self)
    end

    SyncAdvancedCareState(self, false)
end

function Interact:OnAttachToSlot(SlotName, ItemDefineID)
    if Interact.SuperClass and Interact.SuperClass.OnAttachToSlot then
        Interact.SuperClass.OnAttachToSlot(self, SlotName, ItemDefineID)
    end

    if SlotName == CareZoneSkillHelper.EQUIP_SLOT then
        SyncAdvancedCareState(self, true)
    end
end

function Interact:OnDetachBySlot(SlotName, ItemDefineID)
    if Interact.SuperClass and Interact.SuperClass.OnDetachBySlot then
        Interact.SuperClass.OnDetachBySlot(self, SlotName, ItemDefineID)
    end

    if SlotName == CareZoneSkillHelper.EQUIP_SLOT then
        SyncAdvancedCareState(self, false)
    end
end

function Interact:OnAttach(ParentDefineID, SlotName)
    if Interact.SuperClass and Interact.SuperClass.OnAttach then
        Interact.SuperClass.OnAttach(self, ParentDefineID, SlotName)
    end

    if SlotName == CareZoneSkillHelper.EQUIP_SLOT then
        SyncAdvancedCareState(self, true)
    end
end

function Interact:OnDetach(ParentDefineID, SlotName)
    if Interact.SuperClass and Interact.SuperClass.OnDetach then
        Interact.SuperClass.OnDetach(self, ParentDefineID, SlotName)
    end

    if SlotName == CareZoneSkillHelper.EQUIP_SLOT then
        SyncAdvancedCareState(self, false)
    end
end

function Interact:OnSwapEquipSlot(OldSlotName, NewSlotName)
    if Interact.SuperClass and Interact.SuperClass.OnSwapEquipSlot then
        Interact.SuperClass.OnSwapEquipSlot(self, OldSlotName, NewSlotName)
    end

    if NewSlotName == CareZoneSkillHelper.EQUIP_SLOT then
        SyncAdvancedCareState(self, true)
    elseif OldSlotName == CareZoneSkillHelper.EQUIP_SLOT then
        SyncAdvancedCareState(self, false)
    end
end

return Interact
