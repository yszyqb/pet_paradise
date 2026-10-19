---@class UGC_RankingList_Set_Popup_UIBP_C:UUserWidget
---@field BtnClose UButton
---@field Button_Help UButton
---@field Button_SwitcherBut UButton
---@field Button_Yes UButton
---@field Common_PopupsBg_Small_UIBP UCommon_PopupsBg_Small_UIBP_C
---@field Common_UIPopupBG UCommon_UIPopupBG_C
---@field HorizontalBox_Won UHorizontalBox
---@field TextBlock_Details UTextBlock
---@field Title UTextBlock
---@field WidgetSwitcher_But UWidgetSwitcher
---@field WidgetSwitcher_Confirm UWidgetSwitcher
--Edit Below--
local UGC_RankingList_Set_Popup_UIBP = { bInitDoOnce = false } 

-- 【项目侧补丁】排行榜匿名设置桥接工程侧存储
-- 背景：官方链路为「客户端 RankingListComponent:SetPrivacyState -> 引擎 RPC Server_SetRankListPrivacy」，
-- 在缺少 AreaID 的环境（DS 日志「[RankingListManagerGamePart] Server_SetRankListPrivacy AreaID is Nil」，PIE/外研线）
-- 服务端会丢弃该设置，引擎值恒为 0，导致「开启匿名 -> 关闭弹窗 -> 重新打开」显示关闭，且跨局无法保留。
-- 这里保留官方读写链路，额外接入工程侧 RankPrivacyHelper（进程内缓存 + 玩家存档）作为展示与持久化来源。

--- 懒加载工程侧匿名状态助手，失败时回退官方链路。
--- @return table|nil helper 工程侧匿名助手
local function GetRankPrivacyHelper()
    local ok, helper = pcall(require, "Script.Common.Utils.RankPrivacyHelper")
    if ok and helper then
        return helper
    end
    ugcprint("【UGC_RankingList_Set_Popup_UIBP+GetRankPrivacyHelper】分支: 工程侧匿名助手加载失败，回退官方链路, Error=" .. tostring(helper))
    return nil
end

--- 解析弹窗应展示的匿名状态：工程侧记录优先，其次回退官方引擎值。
--- @param widget UGC_RankingList_Set_Popup_UIBP_C 当前弹窗控件
--- @return number state 0=非匿名上榜，1=匿名上榜
local function ResolveDisplayPrivacyState(widget)
    local engineState = RankingListManager:GetSelfPrivacySetting() -- 官方引擎侧匿名状态
    local helper = GetRankPrivacyHelper() -- 工程侧匿名助手
    if helper then
        local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(widget) -- 本地玩家控制器
        if PlayerController then
            local projectState = helper.ResolveDisplayState(PlayerController) -- 工程侧解析结果
            if projectState ~= nil then
                ugcprint("【UGC_RankingList_Set_Popup_UIBP+ResolveDisplayPrivacyState】分支: 采用工程侧匿名状态, State=" .. tostring(projectState) .. ", EngineState=" .. tostring(engineState))
                return projectState
            end
        end
    end
    ugcprint("【UGC_RankingList_Set_Popup_UIBP+ResolveDisplayPrivacyState】分支: 回退官方引擎状态, State=" .. tostring(engineState))
    return engineState
end

--- 把玩家在弹窗中确认的选择提交到服务端工程侧存储（官方写入保持不动）。
--- @param widget UGC_RankingList_Set_Popup_UIBP_C 当前弹窗控件
--- @param state number 玩家确认的匿名状态
--- @return boolean sent 是否完成提交
local function NotifyRankPrivacyChoice(widget, state)
    local helper = GetRankPrivacyHelper() -- 工程侧匿名助手
    local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(widget) -- 本地玩家控制器
    if not helper or not PlayerController then
        ugcprint("【UGC_RankingList_Set_Popup_UIBP+NotifyRankPrivacyChoice】分支: 工程侧助手或控制器不可用，仅保留官方写入, State=" .. tostring(state))
        return false
    end
    helper.SetLocalState(PlayerController, state) -- 先落本地缓存，保证弹窗重开显示与玩家选择一致
    local sent = false -- 服务端提交是否成功
    local ok, err = pcall(function()
        UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "KHDRPC_Call", "ServerRPC_SetRankPrivacyState", state)
        sent = true
    end)
    if not ok then
        ugcprint("【UGC_RankingList_Set_Popup_UIBP+NotifyRankPrivacyChoice】错误: 提交服务端匿名设置失败, Error=" .. tostring(err) .. ", State=" .. tostring(state))
    end
    ugcprint("【UGC_RankingList_Set_Popup_UIBP+NotifyRankPrivacyChoice】出口: Sent=" .. tostring(sent) .. ", State=" .. tostring(state))
    return sent
end

function UGC_RankingList_Set_Popup_UIBP:Construct()
    self.Button_SwitcherBut.OnClicked:Add(self.Select, self);
    self.BtnClose.OnClicked:Add(self.Close, self);
    self.Button_Yes.OnClicked:Add(self.Confirm, self);
end

function UGC_RankingList_Set_Popup_UIBP:Select()
    ugcprint("UGC_RankingList_Set_Popup_UIBP:Select");
    local Index = self.WidgetSwitcher_But:GetActiveWidgetIndex();
    ugcprint(string.format("%s", self.IsNoname));
    if Index == 0 then
        self.WidgetSwitcher_But:SetActiveWidgetIndex(1);
        self.IsNoname = 0; 
    elseif Index == 1 then
        self.WidgetSwitcher_But:SetActiveWidgetIndex(0);
        self.IsNoname = 1; 
    end

    if self.IsNoname ~= ResolveDisplayPrivacyState(self) then
        self.WidgetSwitcher_Confirm:SetActiveWidgetIndex(1);
    else
        self.WidgetSwitcher_Confirm:SetActiveWidgetIndex(0);
    end
end

function UGC_RankingList_Set_Popup_UIBP:Close()
    self:SetVisibility(ESlateVisibility.Collapsed);
end

function UGC_RankingList_Set_Popup_UIBP:Confirm()
    --- 把配置发到DS，关闭界面
    self:Close();
    RankingListManager:SetPrivacyState(self.IsNoname);
    NotifyRankPrivacyChoice(self, self.IsNoname);
end

-- function UGC_RankingList_Set_Popup_UIBP:Tick(MyGeometry, InDeltaTime)

-- end

-- function UGC_RankingList_Set_Popup_UIBP:Destruct()

-- end

function UGC_RankingList_Set_Popup_UIBP:InitUI()
    --- 从PlayerData中读取当前玩家的隐私设置
    local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self);
    local UID = PlayerController:GetInt64UID();
    self.IsNoname = ResolveDisplayPrivacyState(self);
    if self.IsNoname == 1 then
        self.WidgetSwitcher_But:SetActiveWidgetIndex(0);
    elseif self.IsNoname == 0 then
        self.WidgetSwitcher_But:SetActiveWidgetIndex(1);
    end
    self.WidgetSwitcher_Confirm:SetActiveWidgetIndex(0);
    self.TextBlock_Details:SetText("开启匿名上榜后, 在本玩法所有排行榜的排名不变, 但头像、ID会被神秘玩家代替(仅在 设置-隐私设置-允许他人查看绿洲启元玩法排行榜信息 为【开启】时生效)");
end

return UGC_RankingList_Set_Popup_UIBP
