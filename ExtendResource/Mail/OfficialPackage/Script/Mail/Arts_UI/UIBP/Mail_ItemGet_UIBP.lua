---@class Mail_ItemGet_UIBP_C:UUserWidget
---@field DX_Parachute UWidgetAnimation
---@field DX_GXHD UWidgetAnimation
---@field ConfirmButton UNewButton
---@field ItemList UGC_ReuseList2_C
--Edit Below--

local UGCMailboxCMPT = UGCGameSystem.UGCRequire("ExtendResource.Mail.OfficialPackage." .. "Script.Mail.CMPT.UGCMailboxComponent")
local okHudGuard, FullScreenHudGuard = pcall(require, "Script.Common.UI.FullScreenHudGuard")
local HUD_GUARD_TAG = "Mail_ItemGet"

local Mail_ItemGet_UIBP = { bInitDoOnce = false }

function Mail_ItemGet_UIBP:Construct()
    ugcprint(string.format("[0622AAA] Mail_ItemGet_UIBP:Construct called! self=%s", tostring(self)))
    -- 每个实例独立的数据缓存（不共享）
    self._object_datas = nil
    -- 标记：用于异步回调中判断是否已销毁
    self._bDestroying = false

    -- 【修复委托增长】用 _bound 标记防止重复 Add()
    -- RemoveAll() 对 C++ 层委托无效，每次 Add() 都会累积新委托对象
    if not self._bound then
        if self.ItemList and self.ItemList.OnUpdateItem then
            self.ItemList.OnUpdateItem:Add(self.OnUpdateItem, self)
            ugcprint(string.format("[0622AAA] Mail_ItemGet_UIBP:Construct OnUpdateItem bound, self=%s", tostring(self)))
        end
        if self.ConfirmButton then
            self.ConfirmButton.OnClicked:Add(self.OnConfirmClick, self)
            ugcprint(string.format("[0622AAA] Mail_ItemGet_UIBP:Construct ConfirmButton.OnClicked bound, self=%s", tostring(self)))
        end
        self._bound = true
    else
        ugcprint(string.format("[0622AAA] Mail_ItemGet_UIBP:Construct skipped (already bound), self=%s", tostring(self)))
    end

    -- 异步加载音效
    local soundPath = "/Game/WwiseEvent/UI_hall/Play_UI_hall_Shopping_Get.Play_UI_hall_Shopping_Get"
    local selfRef = self  -- 局部引用，用于在回调中检查
    Common.LoadObjectAsync(soundPath, function(LoadObject)
        -- 回调时检查 self 是否仍然有效（防止弹窗已销毁）
        if LoadObject and UE.IsValid(selfRef) and not selfRef._bDestroying and selfRef:GetParent() ~= nil then
            selfRef.Sound = LoadObject
        end
    end)
end

function Mail_ItemGet_UIBP:OnConfirmClick()
    ugcprint(string.format("[0622AAA] Mail_ItemGet_UIBP:OnConfirmClick called! self=%s", tostring(self)))
    -- 清理物品列表，销毁 item 实例（防止 ReuseList2 累积 item 导致 Mail_Item_UIBP_C 增长）
    if self.ItemList then
        self.ItemList:Reload(0)
        ugcprint(string.format("[0622AAA] Mail_ItemGet_UIBP:OnConfirmClick ItemList:Reload(0) called, self=%s", tostring(self)))
    end
    -- 隐藏弹窗（复用widget，不销毁）
    self:SetVisibility(ESlateVisibility.Collapsed)
    if okHudGuard and FullScreenHudGuard and FullScreenHudGuard.Exit then
        pcall(FullScreenHudGuard.Exit, HUD_GUARD_TAG)
    end
    ugcprint(string.format("[0622AAA] Mail_ItemGet_UIBP:OnConfirmClick hidden (Collapsed), self=%s", tostring(self)))
end

function Mail_ItemGet_UIBP:Destruct()
    ugcprint(string.format("[0622AAA] Mail_ItemGet_UIBP:Destruct called! self=%s", tostring(self)))
    -- 标记正在销毁，异步回调中检查此标记
    self._bDestroying = true
    if okHudGuard and FullScreenHudGuard and FullScreenHudGuard.Exit then
        pcall(FullScreenHudGuard.Exit, HUD_GUARD_TAG)
    end
    
    -- 解绑事件，用 RemoveAll() 确保清理干净
    if self.ItemList then
        self.ItemList.OnUpdateItem:RemoveAll()
        ugcprint(string.format("[0622AAA] Mail_ItemGet_UIBP:Destruct OnUpdateItem RemoveAll()"))
    end
    if self.ConfirmButton then
        self.ConfirmButton.OnClicked:RemoveAll()
        ugcprint(string.format("[0622AAA] Mail_ItemGet_UIBP:Destruct ConfirmButton.OnClicked RemoveAll()"))
    end
    -- 清理引用
    self.Sound = nil
    self._attachList = nil
    self._object_datas = nil
end

--- 从 UGCObject 表获取物品数据（图标、名称等）
---@param item_id number
---@return table|nil { ItemID, ItemName, ItemIcon }
function Mail_ItemGet_UIBP:_GetItemData(item_id)
    if not item_id then return nil end
    if not self._object_datas then
        local Table = UGCGameSystem.GetTableData("Data/Table/UGCObject")
        self._object_datas = {}
        if Table then
            for _, Data in pairs(Table) do
                local item = {}
                item.ItemID   = Data["ItemID"]
                item.ItemName = Data["ItemName"]
                item.ItemIcon = KismetSystemLibrary.BreakSoftObjectPath(Data["ItemSmallIcon"])
                self._object_datas[item.ItemID] = item
            end
        end
    end
    return self._object_datas[item_id]
end

--- 弹出获得物品界面（支持多物品）
---@param attachments table 附件列表，每项 { ItemID=xx, Count=xx }
function Mail_ItemGet_UIBP:Popup(attachments)
	if not attachments or #attachments == 0 then
		return
	end
	local newCount = #attachments
		self._attachList = attachments
		self.ItemList:Reload(newCount)
    if CheckObjectContainsField(self, "DX_GXHD") then
        self:PlayAnimation(self.DX_GXHD, 0, 1, EUMGSequencePlayMode.Forward, 1)
    end

    if self.Sound ~= nil then
        UGCSoundManagerSystem.PlaySound2D(self.Sound)
    else
        local soundPath = "/Game/WwiseEvent/UI_hall/Play_UI_hall_Shopping_Get.Play_UI_hall_Shopping_Get"
        local selfRef = self  -- 局部引用，用于在回调中检查
        Common.LoadObjectAsync(soundPath, function(LoadObject)
            if LoadObject and UE.IsValid(selfRef) and not selfRef._bDestroying then
                selfRef.Sound = LoadObject
                UGCSoundManagerSystem.PlaySound2D(LoadObject)
            end
        end)
    end
    
    -- 关键修复：设置可见性，否则弹窗不会显示！同时接入全屏 HUD 守卫隐藏玩法名称/视检/聊天入口
    if okHudGuard and FullScreenHudGuard and FullScreenHudGuard.Enter then
        pcall(FullScreenHudGuard.Enter, HUD_GUARD_TAG)
    end
    self:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
end

--- ReuseList2 子项更新回调（Item 是 Mail_Item_UIBP_C 实例）
function Mail_ItemGet_UIBP:OnUpdateItem(Item, Idx)
    if self._bDestroying then
        return
    end
    local att = self._attachList and self._attachList[Idx + 1]
    if not att or not Item then
        return
    end

    if Item.InitUI then
        local overrideName = att.ItemName or att.Name
        if not overrideName then
            local data = self:_GetItemData(att.ItemID)
            overrideName = data and data.ItemName or nil
        end
        Item:InitUI(att.ItemID, att.Count or 1, true, overrideName)
        if Item.Image_iconGet then
            Item.Image_iconGet:SetVisibility(ESlateVisibility.Collapsed)
        end
        if Item.CanvasPanel_Get then
            Item.CanvasPanel_Get:SetVisibility(ESlateVisibility.Collapsed)
        end
    end
end

function Mail_ItemGet_UIBP:OnAnimationFinished(Animation)
    if CheckObjectContainsField(self, "DX_Parachute") then
        self:PlayAnimation(self.DX_Parachute, 0, 0, EUMGSequencePlayMode.Forward, 1)
    end
end

return Mail_ItemGet_UIBP
