---@class WBP_EntryExample_C:UUserWidget
---@field OpenBut UButton
---@field Image_MailUnreadDot UImage
--Edit Below--
local WBP_EntryExample = { bInitDoOnce = false } 

local RED_DOT_WIDGET_NAME = "Image_MailUnreadDot"

--- 获取 UGCMailboxComponent（沿用点击打开邮箱的同一取用路径）
---@return UObject|nil
local function GetMailboxComponent()
    local component = UGCMailboxComponent and UGCMailboxComponent._ClientInstance
    if UE.IsValid(component) then
        return component
    end

    local PC = UGCGameSystem.GetLocalPlayerController()
    if not UE.IsValid(PC) then
        return nil
    end

    local compPath = UGCGameSystem.GetUGCResourcesFullPath("ExtendResource/Mail/OfficialPackage/" .. "Asset/Mail/CMPT/UGCMailboxComponent.UGCMailboxComponent_C")
    local compClass = compPath and UE.LoadClass(compPath) or nil
    local fallbackComponent = compClass and PC:GetComponentByClass(compClass) or nil
    return UE.IsValid(fallbackComponent) and fallbackComponent or nil
end

function WBP_EntryExample:Construct()
    ugcprint("[WBP_EntryExample:Construct] 快捷按钮UI已创建")
    
    -- 绑定按钮点击事件
    if self.OpenBut then
        self.OpenBut.OnClicked:Add(function()
            ugcprint("[WBP_EntryExample] 点击打开邮箱按钮")
            self:OnOpenMailClicked()
        end)
    else
        ugcprint("[WBP_EntryExample:Construct] WARNING: OpenBut is nil")
    end

    -- 绑定红点：先订阅委托，再读官方红点状态初值（不轮询）
    self:BindMailRedDot()
end

--- 点击打开邮箱按钮
function WBP_EntryExample:OnOpenMailClicked()
    local component = GetMailboxComponent()
    if component then
        component:OpenMailUI()
        ugcprint("[WBP_EntryExample:OnOpenMailClicked] 调用 OpenMailUI 成功")
    else
        ugcprint("[WBP_EntryExample:OnOpenMailClicked] ERROR: 无法获取 UGCMailboxComponent")
    end
end

--- 读取组件官方红点状态（官方 HasRedDot：has_new_mail or has_claimable_mail）
---@param component UObject UGCMailboxComponent 实例
---@return boolean|nil 官方红点状态；组件缺少官方接口时返回 nil
local function GetComponentRedDotState(component)
    if component.HasRedDot then
        local ok, result = pcall(component.HasRedDot, component)
        if ok and result ~= nil then
            return result == true
        end
        ugcprint("[WBP_EntryExample:GetComponentRedDotState] WARNING: HasRedDot 调用失败: " .. tostring(result))
        return nil
    end

    -- 旧版组件无 HasRedDot 时按官方字段组合（与 UpdateRedDotState 同一口径）
    if component.has_new_mail ~= nil or component.has_claimable_mail ~= nil then
        return component.has_new_mail == true or component.has_claimable_mail == true
    end
    return nil
end

--- 解析红点控件（优先蓝图变量，退回控件名查找）
---@return UWidget|nil
function WBP_EntryExample:GetRedDotWidget()
    if self.Image_MailUnreadDot and UE.IsValid(self.Image_MailUnreadDot) then
        return self.Image_MailUnreadDot
    end
    if self.GetWidgetFromName then
        local ok, widget = pcall(self.GetWidgetFromName, self, RED_DOT_WIDGET_NAME)
        if ok and UE.IsValid(widget) then
            return widget
        end
    end
    return nil
end

--- 按官方红点状态设置可见性：未读或待领附件任一存在即显示，均无则隐藏；显示态不参与点击命中
---@param showRedDot boolean|nil 官方 show_red_dot / HasRedDot
---@return boolean applied 是否成功写入
function WBP_EntryExample:ApplyRedDot(showRedDot)
    local dot = self:GetRedDotWidget()
    if not dot then
        ugcprint("[WBP_EntryExample:ApplyRedDot] WARNING: 未找到控件 " .. RED_DOT_WIDGET_NAME .. "，跳过红点显示")
        return false
    end

    local visibility = showRedDot == true and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed
    local ok, err = pcall(function()
        dot:SetVisibility(visibility)
    end)
    if not ok then
        ugcprint("[WBP_EntryExample:ApplyRedDot] ERROR: 设置红点可见性失败: " .. tostring(err))
        return false
    end
    return true
end

--- 从已绑定组件读取官方红点初值并刷新
---@return boolean applied 是否成功写入
function WBP_EntryExample:RefreshRedDot()
    local component = self._mailRedDotComponent
    if not UE.IsValid(component) then
        return false
    end
    local show = GetComponentRedDotState(component)
    if show == nil then
        ugcprint("[WBP_EntryExample:RefreshRedDot] WARNING: 组件缺少官方红点状态接口，跳过初值刷新")
        return false
    end
    return self:ApplyRedDot(show)
end

--- 红点状态变化回调（UGCMailboxComponent.OnRedDotChangeDelegate）
--- 采用官方 show_red_dot：未读或待领附件任一存在即显示
---@param show_red_dot boolean 官方红点状态
---@param _unread_count number 未读邮件数（官方附带，不采用）
---@param _unclaimed_count number 未领取附件数（官方附带，不采用）
function WBP_EntryExample:OnMailRedDotChanged(show_red_dot, _unread_count, _unclaimed_count)
    self:ApplyRedDot(show_red_dot)
end

--- 绑定邮件组件红点委托并立即读初值；重复 Construct 不会累积监听
function WBP_EntryExample:BindMailRedDot()
    self:UnbindMailRedDot()

    local component = GetMailboxComponent()
    if not component then
        ugcprint("[WBP_EntryExample:BindMailRedDot] WARNING: 未获取到 UGCMailboxComponent，跳过红点绑定")
        return
    end
    if not component.OnRedDotChangeDelegate then
        ugcprint("[WBP_EntryExample:BindMailRedDot] WARNING: OnRedDotChangeDelegate 缺失，跳过红点绑定")
        return
    end

    -- 先 Remove 再 Add：官方 Delegate 的 Add 不保证去重
    local ok, err = pcall(function()
        component.OnRedDotChangeDelegate:Remove(self.OnMailRedDotChanged, self)
        component.OnRedDotChangeDelegate:Add(self.OnMailRedDotChanged, self)
    end)
    if not ok then
        ugcprint("[WBP_EntryExample:BindMailRedDot] ERROR: 绑定 OnRedDotChangeDelegate 失败: " .. tostring(err))
        return
    end

    self._mailRedDotComponent = component
    self:RefreshRedDot()
end

--- 解绑本 widget 添加的红点委托（对绑定时记录的同一组件、同一函数 + self）
function WBP_EntryExample:UnbindMailRedDot()
    local component = self._mailRedDotComponent
    self._mailRedDotComponent = nil
    if not component or not component.OnRedDotChangeDelegate then
        return
    end
    local ok, err = pcall(function()
        component.OnRedDotChangeDelegate:Remove(self.OnMailRedDotChanged, self)
    end)
    if not ok then
        ugcprint("[WBP_EntryExample:UnbindMailRedDot] WARNING: 解绑 OnRedDotChangeDelegate 失败: " .. tostring(err))
    end
end

function WBP_EntryExample:Destruct()
    ugcprint("[WBP_EntryExample:Destruct] 快捷按钮UI已销毁")
    
    -- 清理按钮委托
    if self.OpenBut then
        self.OpenBut.OnClicked:RemoveAll()
    end

    -- 解绑红点委托，避免组件继续回调已销毁的 widget
    self:UnbindMailRedDot()
end

return WBP_EntryExample
