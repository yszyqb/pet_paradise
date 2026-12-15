---@class PlayerAttributeDetailUI_C:UAEUserWidget
---@field BoostLimitText UTextBlock
---@field BoostNumText UTextBlock
---@field CharmValueText UTextBlock
---@field CloseButton UButton
---@field CloseButtonText UTextBlock
---@field Common_Avatar_BP Common_Avatar_BP_C
---@field CPText UTextBlock
---@field DaylityPerfectWorkCountText UTextBlock
---@field DaylityResetDateText UTextBlock
---@field DaylityWorkCountText UTextBlock
---@field GoldText UTextBlock
---@field Image_102 UImage
---@field Image_103 UImage
---@field MonthlyCardText UTextBlock
---@field NameCountText UTextBlock
---@field OfflineIncomeTimeText UTextBlock
---@field PermanentTrustPrivilegeText UTextBlock
---@field PetCleanMaxAddText UTextBlock
---@field PetCountText UTextBlock
---@field PetHealthMaxAddText UTextBlock
---@field PetHungerMaxAddText UTextBlock
---@field PetMaxCharmText UTextBlock
---@field PetMaxLevelText UTextBlock
---@field PetMoodMaxAddText UTextBlock
---@field PetSizeAddRateText UTextBlock
---@field PetWorkIncomeRateAddText UTextBlock
---@field PetWorkNumText UTextBlock
---@field PetWorkTimeReduceTotalText UTextBlock
---@field PlayerAttributeTitle UTextBlock
---@field PlayerDamageRateAddText UTextBlock
---@field PlayerNameText UTextBlock
---@field PlayerUIDText UTextBlock
---@field SeasonalCardText UTextBlock
---@field WorkDoubleText UTextBlock
---@field WorkIncomeText UTextBlock
---@field WorkingLevelText UTextBlock
---@field WorkMaxCountText UTextBlock
---@field WorkPerfectCardText UTextBlock
--Edit Below--
local WidgetLayoutHelper = require("Script.Common.Utils.WidgetLayoutHelper") -- 主界面布局统一切换器（幂等 + 失败重试 + 延迟兜底）

local PlayerAttributeDetailUI = { bInitDoOnce = false } -- 玩家属性详情UI脚本实例。
local ProfileData = require("Script.Function.ProfileData") -- 只读个人档案
local Dex = require("Script.Common.Service.PetDexService") -- 账号数据到达后刷新

local function BuildPlayerIdentity(PlayerController, PlayerPawn)
    local funcName = "BuildPlayerIdentity" -- 当前函数名。
    local identity = { PlayerState = nil, PlayerName = "未读取", PlayerUID = "未读取", AvatarUID = 0 } -- 玩家身份结果。
    --[[ output log disabled ]]
    if not PlayerController then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: PlayerController为空")
        return identity
    end
    local stateOk, stateOrError = pcall(function() -- 玩家状态读取结果。
        return UGCGameSystem.GetPlayerStateByPlayerController(PlayerController)
    end)
    if stateOk and stateOrError then
        identity.PlayerState = stateOrError
        --[[ output log disabled ]]
    elseif not stateOk then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: PlayerState读取失败, Error=" .. tostring(stateOrError))
    else
        --[[ output log disabled ]]
    end
    if identity.PlayerState then
        local stateNameOk, stateNameOrError = pcall(function() -- PlayerState名称字段读取结果。
            return identity.PlayerState.PlayerName or identity.PlayerState.NickName or identity.PlayerState.PlayerNickName
        end)
        if stateNameOk and stateNameOrError then
            identity.PlayerName = tostring(stateNameOrError)
            --[[ output log disabled ]]
        elseif not stateNameOk then
            ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: PlayerState名称字段读取失败, Error=" .. tostring(stateNameOrError))
        end
        local playerKeyOk, playerKeyOrError = pcall(function() -- PlayerKey读取结果。
            return identity.PlayerState.PlayerKey
        end)
        if playerKeyOk and playerKeyOrError then
            identity.PlayerUID = tostring(playerKeyOrError)
            identity.AvatarUID = tonumber(playerKeyOrError) or 0
        elseif not playerKeyOk then
            ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: PlayerKey读取失败, Error=" .. tostring(playerKeyOrError))
        end
    end
    if identity.PlayerName == "未读取" and PlayerPawn then
        local nameOk, nameOrError = pcall(function() -- 兼容项目现有玩家名称接口的读取结果。
            return UGCPawnAttrSystem.GetPlayerName(PlayerPawn)
        end)
        if nameOk and nameOrError then
            identity.PlayerName = tostring(nameOrError)
            --[[ output log disabled ]]
        elseif not nameOk then
            ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: 玩家名称读取失败, Error=" .. tostring(nameOrError))
        end
    end
    local uidOk, uidOrError = pcall(function() -- 官方UID接口读取结果。
        return UGCGameSystem.GetUIDByPlayerController(PlayerController)
    end)
    if uidOk and tonumber(uidOrError) and tonumber(uidOrError) > 0 then
        identity.PlayerUID = tostring(uidOrError)
        identity.AvatarUID = tonumber(uidOrError)
        --[[ output log disabled ]]
    elseif not uidOk then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: UID读取失败, Error=" .. tostring(uidOrError))
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    return identity
end

local function IsClientUI(FunctionName)
    local funcName = tostring(FunctionName or "IsClientUI") -- 当前函数名。
    local playerController = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器。
    --[[ output log disabled ]]
    if not playerController then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: PlayerController为空")
        return false
    end
    local authorityOk, hasAuthority = pcall(function() -- 控制器权限读取结果。
        return playerController:HasAuthority()
    end)
    --[[ output log disabled ]]
    if not authorityOk then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: HasAuthority读取失败")
        return false
    end
    if hasAuthority then
        --[[ output log disabled ]]
        return false
    end
    --[[ output log disabled ]]
    return true
end


-- 兼容未导出成变量的蓝图控件，按实例缓存。
local function widget(ui, name)
    local cache = ui._profileWidgets
    if not cache[name] then
        cache[name] = ui[name] or ui:GetWidgetFromName(name)
        assert(cache[name], "档案控件不可用 " .. name)
    end
    return cache[name]
end

-- 只更新实际变化的数据，倒计时不重复设置其它字段。
local function value(ui, name, text)
    if ui._profileText[name] ~= text then
        widget(ui, name):SetText(text)
        ui._profileText[name] = text
    end
end

-- 复用十四行，切换短页时清空末尾残留。
local function refresh(ui)
    if not ui._profileOpen then return end
    local ok, err = pcall(function()
        local pc = UGCGameSystem.GetLocalPlayerController()
        if not pc or pc:HasAuthority() then error("客户端控制器失效") end
        local pawn = UGCGameSystem.GetPlayerPawnByPlayerController(pc)
        local pages, power, date = ProfileData.Build(pc, pawn)
        local rows = pages[ui._profilePage]
        value(ui, "CPText", power)
        value(ui, "ProfileDate", ui._profilePage == 2 and date or "")
        for i = 1, 14 do
            local pair = rows[i]
            value(ui, "ProfileLabel" .. i, pair and pair[1] or "")
            value(ui, "ProfileValue" .. i, pair and pair[2] or "")
        end
    end)
    if not ok and ui._profileError ~= tostring(err) then
        ugcprint("【PlayerAttributeDetailUI+refresh】错误 self=" .. tostring(ui) .. " error=" .. tostring(err))
    end
    ui._profileError = not ok and tostring(err) or nil
end

-- 切换页签只改变运行时选中态。
local function selectPage(ui, page)
    if not ui._profileOpen then return end
    local ok, err = pcall(function()
        ui._profilePage = page
        for i = 1, 4 do
            local vis = i == page and ESlateVisibility.HitTestInvisible or ESlateVisibility.Collapsed
            widget(ui, "ProfileOn" .. i):SetVisibility(vis)
            widget(ui, "ProfileLit" .. i):SetVisibility(vis)
        end
        refresh(ui)
    end)
    ugcprint("【PlayerAttributeDetailUI+selectPage】出口 self=" .. tostring(ui) .. " HasAuthority=false page=" .. page
        .. " ok=" .. tostring(ok) .. " error=" .. tostring(err))
end

-- 关闭按钮与外部销毁共用回收逻辑，避免旧窗口继续响应。
local function release(ui)
    ui._profileOpen = false
    if ui._profileListener then
        Dex.UnregisterClientListener(ui._profileListener)
        ui._profileListener = nil
    end
    if ui._profileTimer then
        local ok, err = pcall(UGCGameSystem.ClearTimer, ui, ui._profileTimer)
        if not ok then ugcprint("【PlayerAttributeDetailUI+release】清理失败 error=" .. tostring(err)) end
        ui._profileTimer = nil
    end
end

function PlayerAttributeDetailUI:Construct()
    if not IsClientUI("Construct") then return false end
    if self._profileOpen then return true end
    local pc = UGCGameSystem.GetLocalPlayerController()
    ugcprint("【PlayerAttributeDetailUI+Construct】入口 self=" .. tostring(self) .. " HasAuthority=false")
    self._profileOpen, self._profilePage = true, 1
    self._profileWidgets, self._profileText = {}, {}
    local ok, err = pcall(function()
        local close = widget(self, "CloseButton")
        if self._boundProfileClose ~= close then
            close.OnClicked:Add(self.CloseButton_OnClicked, self)
            self._boundProfileClose = close
        end
        local layout = UGCGameSystem.GetUGCResourcesFullPath("Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C")
        WidgetLayoutHelper.SetLayout(layout)
        self._profileTabs = self._profileTabs or {}
        for i = 1, 4 do
            local page, button = i, widget(self, "ProfileTab" .. i)
            if self._profileTabs[i] ~= button then
                button.OnClicked:Add(function() selectPage(self, page) end)
                self._profileTabs[i] = button
            end
        end
        local identity = BuildPlayerIdentity(pc, UGCGameSystem.GetPlayerPawnByPlayerController(pc))
        value(self, "PlayerNameText", identity.PlayerName)
        value(self, "PlayerUIDText", "UID " .. identity.PlayerUID)
        local state = identity.PlayerState
        if state then
            local avatarOK, avatarErr = pcall(function()
                widget(self, "Common_Avatar_BP"):InitView(1, state.PlayerKey or 0, state.IconURL or "",
                    state.PlatformGender or 0, state.SegmentLevel or 0, state.PlayerLevel or 0, true, true)
            end)
            if not avatarOK then ugcprint("【PlayerAttributeDetailUI+Construct】头像错误 error=" .. tostring(avatarErr)) end
        end
        selectPage(self, 1)
        self._profileListener = "Profile:" .. tostring(self)
        Dex.RegisterClientListener(self._profileListener, function() refresh(self) end)
        self._profileTimer = UGCGameSystem.SetTimer(self, function() refresh(self) end, 1, true)
        -- 图鉴简版消息不含神殿，每次新开窗口请求一次完整账号信息。
        UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_RequestPhase2Sync")
    end)
    ugcprint("【PlayerAttributeDetailUI+Construct】出口 self=" .. tostring(self) .. " ok=" .. tostring(ok) .. " error=" .. tostring(err))
    if not ok then release(self) end
    return ok
end

function PlayerAttributeDetailUI:Destruct()
    release(self)
end

function PlayerAttributeDetailUI:CloseButton_OnClicked()
    local funcName = "CloseButton_OnClicked" -- 当前函数名。
    --[[ output log disabled ]]
    if not IsClientUI(funcName) then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: 客户端端侧校验未通过，未关闭UI")
        return nil
    end
    release(self)
    local closeOk, closeError = pcall(function() -- UI隐藏和销毁结果。
        local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	    WidgetLayoutHelper.SetLayout(DefaultLayoutPath)
        UGCWidgetManagerSystem.HideWidget(self)
        UGCWidgetManagerSystem.DestroyWidget(self)
    end)
    ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】数据: closeOk=" .. tostring(closeOk) .. ", Error=" .. tostring(closeError))
    if not closeOk then
        ugcprint("【PlayerAttributeDetailUI+" .. funcName .. "】错误: UI关闭或销毁失败")
    else
        --[[ output log disabled ]]
    end
    return nil
end

return PlayerAttributeDetailUI
