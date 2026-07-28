---@class BP_BackpackUIComponentV2_Custom_C:BP_BackpackUIComponentV2_C
--Edit Below--
local BP_BackpackUIComponentV2_Custom = {}
--获取表格ID
function BP_BackpackUIComponentV2_Custom:GetGiftPackID(ItemID)
    local GiftPackData = UGCGameSystem.GetTableData(UGCGameSystem.GetUGCResourcesFullPath(
        'Asset/Data/Table/UGCGiftPack.UGCGiftPack'))
    if GiftPackData then
        for _, Data in pairs(GiftPackData) do
            if Data.ItemID == ItemID then
                return Data.ID
            end
        end
    end
    return 0
end

---开始运行时执行
function BP_BackpackUIComponentV2_Custom:ReceiveBeginPlay()
    BP_BackpackUIComponentV2_Custom.SuperClass.ReceiveBeginPlay(self)
end

---结束运行时执行
function BP_BackpackUIComponentV2_Custom:ReceiveEndPlay()
    BP_BackpackUIComponentV2_Custom.SuperClass.ReceiveEndPlay(self)
end

---默认背包模式OverrideDefaultMode可配置
---生效范围：客户端
---@return number @背包模式 [1-3]
-- function BP_BackpackUIComponentV2_Custom:GetDefaultMode()
-- end

---获取背包入口按钮控件
---生效范围：客户端
---@return UWidget @背包按钮控件
-- function BP_BackpackUIComponentV2_Custom:GetHUDBtn()
-- end

---显示背包入口按钮逻辑
---生效范围：客户端
-- function BP_BackpackUIComponentV2_Custom:ShowHUDBtn()
-- end

---关闭背包界面逻辑
---生效范围：客户端
-- function BP_BackpackUIComponentV2_Custom:CloseBattleMainPanel()
--     BP_BackpackUIComponentV2_Custom.SuperClass.CloseBattleMainPanel(self)
-- end

---打开背包界面逻辑
---生效范围：客户端
---@param Style number @0全屏，1半屏
---@param Mode number @1:背包+装备栏 2:背包+仓库 3:背包+装备栏+仓库
-- function BP_BackpackUIComponentV2_Custom:OpenBattleMainPanel(Style, Mode)
--     BP_BackpackUIComponentV2_Custom.SuperClass.OpenBattleMainPanel(self, Style, Mode)
-- end

---打开删除弹窗
---生效范围：客户端
---@param InstanceID number @物品实例ID
---@param type string @类型 是否销毁/丢弃/脱下背包
---@param AdditionData table @额外携带数据
-- function BP_BackpackUIComponentV2_Custom:OpenDeletePanel(InstanceID, type, AdditionData)
--     BP_BackpackUIComponentV2_Custom.SuperClass.OnOpenDeletePanel(self, InstanceID, type, AdditionData)
-- end

---点击未解锁物品格子响应
---生效范围：客户端
---@param DataType string @类型 [0:背包数据, 1:仓库数据]
-- function BP_BackpackUIComponentV2_Custom:OnClickLockBackpackItem(DataType)
-- end

---是否显示丢弃区域
---生效范围：客户端
---return boolean @是否显示丢弃区域
-- function BP_BackpackUIComponentV2_Custom:IsDiscardAreaVisible()
-- end

---RPC函数声明
---@return string[] @RPC函数列表
-- function BP_BackpackUIComponentV2_Custom:GetAvailableServerRPCs()
--     local rpcList = BP_BackpackUIComponentV2_Custom.SuperClass.GetAvailableServerRPCs(self)
--     table.insert(rpcList, "");

--     return table.unpack(rpcList)
-- end

---默认排序函数, 组件上配置
---生效范围: 客户端
---@param Data1 table @物品数据1
---@param Data2 table @物品数据2
---@return boolean @是否不交换
-- function BP_BackpackUIComponentV2_Custom.CompareQuality(Data1,Data2)
-- end
-- "使用"按钮显隐条件（委托给父类内置的 CheckUseItem）
--- 根据物品自定义类型决定是否显示使用按钮。
---@param DefineID userdata 物品DefineID。
---@param DataType number 背包数据类型。
---@return boolean 是否允许使用。
function BP_BackpackUIComponentV2_Custom:CheckUse(DefineID, DataType)
    local CustomType = UGCItemSystemV2.GetItemCustomizedTypeV2(DefineID.TypeSpecificID)
    if CustomType == "Fragment" then
        return false
    else
        return true
    end
end

function BP_BackpackUIComponentV2_Custom:Fragment(DefineID, DataType)
    local CustomType = UGCItemSystemV2.GetItemCustomizedTypeV2(DefineID.TypeSpecificID)
    if CustomType == "Fragment" then
        return true
    else
        return false
    end
end

--礼包按钮显隐
function BP_BackpackUIComponentV2_Custom:IsGiftButtonVisible(DefineID, DataType)
    local CustomType = UGCItemSystemV2.GetItemCustomizedTypeV2(DefineID.TypeSpecificID)
    if CustomType == "GiftPackage" then
        return true
    else
        return false
    end
end

--点击打开礼包按钮操作
function BP_BackpackUIComponentV2_Custom:OnClickGiftButton(DefineID, DataType)
    local GamePartActor = UGCGamePartSystem.GetGamePartGlobalActor("VirtualItemManager");
    local ItemID = GamePartActor:GetVirtualItemID(DefineID.TypeSpecificID)
    local GiftPackID = self:GetGiftPackID(ItemID)
    GiftPackManager:OpenGiftPack(GiftPackID)
end

return BP_BackpackUIComponentV2_Custom
