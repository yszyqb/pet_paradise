-- CF_FWDRPC.lua - 服务端→客户端 RPC 分发脚本
-- 所有客户端执行的 RPC 函数实现集中于此
-- 外部调用方式: CF_FWDRPC("函数名", self, ...)

local UIUtils = require("Script.Common.UI.UIUtils")
local UGCEventSystem = require("Script.Common.Utils.UGCEventSystem")
local TipsPopupHelper = require("Script.Common.UI.TipsPopupHelper")
local WorkDistrictDisplayRegistry = require("Script.Common.Utils.WorkDistrictDisplayRegistry")
local PowerCharmManager = require("Script.Common.Utils.PowerCharmManager")
local NewPlayerTutorial = require("Script.Common.Utils.NewPlayerTutorial") -- 新手引导状态机
local BatchUseItemConfig = require("Script.Common.BatchUseItemConfig") -- 背包批量使用道具共享配置

local CF_FWDRPC = {}

--- 客户端处理DS正常结束断开，避免DS关闭后继续检测长连接。
--- @param self UGCPlayerController_C 控制器实例
--- @param reason string 断开原因
--- @return nil 无返回值
function CF_FWDRPC.ClientDisconnectForGameEnd(self, reason)
    ugcprint("【CF_FWDRPC+ClientDisconnectForGameEnd】=== 开始[断开正常结束客户端连接] ===")
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器是否具有服务端权限
    local disconnectReason = tostring(reason or "DSCloseNotify") -- 本次客户端断开原因
    ugcprint("【CF_FWDRPC+ClientDisconnectForGameEnd】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", reason=" .. disconnectReason)
    if hasAuthority == false then
        ugcprint("【CF_FWDRPC+ClientDisconnectForGameEnd】分支: 客户端调用DisconnectClient")
        local disconnectOk, disconnectError = pcall(function() -- 客户端断开连接执行结果及错误信息
            UGCGameSystem.DisconnectClient()
        end)
        if disconnectOk then
            ugcprint("【CF_FWDRPC+ClientDisconnectForGameEnd】分支: DisconnectClient调用成功")
            ugcprint("【CF_FWDRPC+ClientDisconnectForGameEnd】=== [断开正常结束客户端连接]完毕：成功 ===")
        else
            ugcprint("【CF_FWDRPC+ClientDisconnectForGameEnd】错误: " .. tostring(disconnectError))
            ugcprint("【CF_FWDRPC+ClientDisconnectForGameEnd】=== [断开正常结束客户端连接]完毕：失败 ===")
        end
    else
        ugcprint("【CF_FWDRPC+ClientDisconnectForGameEnd】分支: 服务端不执行客户端DisconnectClient")
        ugcprint("【CF_FWDRPC+ClientDisconnectForGameEnd】=== [断开正常结束客户端连接]完毕：非客户端 ===")
    end
    return nil
end

--- 客户端：打开打工区UI
--- @param self UGCPlayerController_C 控制器实例
--- @param WorkArea AActor 打工区域
--- @param UIPath string UI路径（可选）
function CF_FWDRPC.ClientOpenWorkingAreaUI(self, WorkArea, UIPath)
    ugcprint("【CF_FWDRPC+ClientOpenWorkingAreaUI】=== 开始[打开打工区UI] ===")
    ugcprint("【CF_FWDRPC+ClientOpenWorkingAreaUI】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", WorkArea=" .. tostring(WorkArea) .. ", UIPath=" .. tostring(UIPath) .. ", CurrentWorkingAreaBtn=" .. tostring(self.CurrentWorkingAreaBtn))
    local bOk, ErrorMessage = pcall(function()
        if self:HasAuthority() == true then
            ugcprint("【CF_FWDRPC+ClientOpenWorkingAreaUI】分支: 服务端不创建客户端UI")
        else
            ugcprint("【CF_FWDRPC+ClientOpenWorkingAreaUI】分支: 客户端创建打工区UI")
            local TargetUIPath = UIPath or "Asset/Blueprint/Prefabs/UI/DKDGQ.DKDGQ_C"
            local Path = UGCGameSystem.GetUGCResourcesFullPath(TargetUIPath)
            ugcprint("【CF_FWDRPC+ClientOpenWorkingAreaUI】数据: TargetUIPath=" .. tostring(TargetUIPath) .. ", Path=" .. tostring(Path))
            local Class = UGCObjectUtility.LoadClass(Path)
            ugcprint("【CF_FWDRPC+ClientOpenWorkingAreaUI】数据: Class=" .. tostring(Class))
            if Class then
                ugcprint("【CF_FWDRPC+ClientOpenWorkingAreaUI】分支: UI类有效，准备创建Widget")
                if self.CurrentWorkingAreaBtn then
                    ugcprint("【CF_FWDRPC+ClientOpenWorkingAreaUI】分支: 已存在打工区UI，先隐藏并销毁旧实例")
                    UGCWidgetManagerSystem.HideWidget(self.CurrentWorkingAreaBtn)
                    UGCWidgetManagerSystem.DestroyWidget(self.CurrentWorkingAreaBtn)
                    self.CurrentWorkingAreaBtn = nil
                else
                    ugcprint("【CF_FWDRPC+ClientOpenWorkingAreaUI】分支: 当前没有已缓存打工区UI")
                end
                self.CurrentWorkingAreaBtn = UserWidget.NewWidgetObjectBP(self, Class)
                ugcprint("【CF_FWDRPC+ClientOpenWorkingAreaUI】数据: CurrentWorkingAreaBtn=" .. tostring(self.CurrentWorkingAreaBtn))
                if self.CurrentWorkingAreaBtn then
                    self.CurrentWorkingAreaBtn:AddToViewport(50)
                    self:SetWorkArea(WorkArea)
                    ugcprint("【CF_FWDRPC+ClientOpenWorkingAreaUI】分支: 打工区UI创建并添加视口成功")
                else
                    ugcprint("【CF_FWDRPC+ClientOpenWorkingAreaUI】错误: 打工区UI创建失败")
                end
            else
                ugcprint("【CF_FWDRPC+ClientOpenWorkingAreaUI】错误: UI类加载失败, Path=" .. tostring(Path))
            end
        end
    end)
    ugcprint("【CF_FWDRPC+ClientOpenWorkingAreaUI】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        ugcprint("【CF_FWDRPC+ClientOpenWorkingAreaUI】分支: 打开打工区UI流程执行成功")
    else
        ugcprint("【CF_FWDRPC+ClientOpenWorkingAreaUI】错误: " .. tostring(ErrorMessage))
    end
    ugcprint("【CF_FWDRPC+ClientOpenWorkingAreaUI】=== [打开打工区UI]完毕 ===")
    return nil
end

--- 客户端：关闭打工区UI
--- @param self UGCPlayerController_C 控制器实例
--- @param WorkArea AActor 打工区域
function CF_FWDRPC.ClientCloseWorkingAreaUI(self, WorkArea)
    ugcprint("【CF_FWDRPC+ClientCloseWorkingAreaUI】=== 开始[关闭打工区UI] ===")
    ugcprint("【CF_FWDRPC+ClientCloseWorkingAreaUI】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", WorkArea=" .. tostring(WorkArea) .. ", CurrentWorkingAreaBtn=" .. tostring(self.CurrentWorkingAreaBtn))
    local bOk, ErrorMessage = pcall(function()
        if self:HasAuthority() == true then
            ugcprint("【CF_FWDRPC+ClientCloseWorkingAreaUI】分支: 服务端不关闭客户端UI")
        else
            ugcprint("【CF_FWDRPC+ClientCloseWorkingAreaUI】分支: 客户端关闭打工区UI")
            if self.CurrentWorkingAreaBtn then
                UGCWidgetManagerSystem.HideWidget(self.CurrentWorkingAreaBtn)
                UGCWidgetManagerSystem.DestroyWidget(self.CurrentWorkingAreaBtn)
                self.CurrentWorkingAreaBtn = nil
                ugcprint("【CF_FWDRPC+ClientCloseWorkingAreaUI】分支: 打工区UI已隐藏并销毁")
            else
                ugcprint("【CF_FWDRPC+ClientCloseWorkingAreaUI】分支: CurrentWorkingAreaBtn为空，无需销毁")
            end
        end
    end)
    ugcprint("【CF_FWDRPC+ClientCloseWorkingAreaUI】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        ugcprint("【CF_FWDRPC+ClientCloseWorkingAreaUI】分支: 关闭打工区UI流程执行成功")
    else
        ugcprint("【CF_FWDRPC+ClientCloseWorkingAreaUI】错误: " .. tostring(ErrorMessage))
    end
    ugcprint("【CF_FWDRPC+ClientCloseWorkingAreaUI】=== [关闭打工区UI]完毕 ===")
    return nil
end

--- 客户端：设置工作区域显示可见性
--- @param self UGCPlayerController_C 控制器实例
--- @param groupId int 工作组ID
--- @param visible boolean 是否可见
function CF_FWDRPC.ClientSetWorkDistrictDisplayVisible(self, groupId, visible)
    ugcprint("【CF_FWDRPC+ClientSetWorkDistrictDisplayVisible】=== 开始[设置打工区3DUI可见性] ===")
    ugcprint("【CF_FWDRPC+ClientSetWorkDistrictDisplayVisible】数据: self=" .. tostring(self)
        .. ", HasAuthority=" .. tostring(self and self.HasAuthority and self:HasAuthority())
        .. ", groupId=" .. tostring(groupId)
        .. ", visible=" .. tostring(visible))
    if visible == true then
        ugcprint("【CF_FWDRPC+ClientSetWorkDistrictDisplayVisible】分支: 显示分组 groupId=" .. tostring(groupId))
        WorkDistrictDisplayRegistry.ShowGroup(groupId)
    else
        ugcprint("【CF_FWDRPC+ClientSetWorkDistrictDisplayVisible】分支: 隐藏分组 groupId=" .. tostring(groupId))
        WorkDistrictDisplayRegistry.HideGroup(groupId)
    end
    ugcprint("【CF_FWDRPC+ClientSetWorkDistrictDisplayVisible】=== [设置打工区3DUI可见性]完毕：成功 ===")
end

--- 客户端：为指定Pawn应用专属称号
--- @param self UGCPlayerController_C 控制器实例
--- @param TargetPawn APawn 目标Pawn
--- @param TitleText string 称号文本
function CF_FWDRPC.ClientApplyExclusiveTitleForPawn(self, TargetPawn, TitleText)
    if self:HasAuthority() or not TargetPawn then
        return
    end
    if TargetPawn.ApplyExternalExclusiveTitleText then
        TargetPawn:ApplyExternalExclusiveTitleText(TitleText)
    elseif TargetPawn.SetExclusiveTitleText then
        TargetPawn:SetExclusiveTitleText(TitleText)
    end
end

--- 客户端：打开使用物品UI，并按客户端当前库存初始化数量选择器。
--- @param self UGCPlayerController_C 控制器实例
--- @param ItemType string 物品类型名称
--- @param ServerInventoryCount number 服务端在开始使用时读取的库存数量
--- @return nil 无返回值
function CF_FWDRPC.ClientOpenUseItem(self, ItemType, ServerInventoryCount)
    ugcprint("【CF_FWDRPC+ClientOpenUseItem】=== 开始[打开批量使用道具UI] ===")
    local hasAuthority = self and self:HasAuthority() == true -- 当前控制器是否具有服务端权限
    local itemConfig = BatchUseItemConfig.GetConfig(ItemType) -- 当前道具批量使用配置
    ugcprint("【CF_FWDRPC+ClientOpenUseItem】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", ItemType=" .. tostring(ItemType) .. ", ItemConfig=" .. tostring(itemConfig))
    if hasAuthority then
        ugcprint("【CF_FWDRPC+ClientOpenUseItem】错误: 当前为服务端，拒绝打开客户端道具UI")
        ugcprint("【CF_FWDRPC+ClientOpenUseItem】=== [打开批量使用道具UI]完毕：端侧错误 ===")
        return nil
    end
    if not itemConfig then
        ugcprint("【CF_FWDRPC+ClientOpenUseItem】错误: 未找到道具配置, ItemType=" .. tostring(ItemType))
        ugcprint("【CF_FWDRPC+ClientOpenUseItem】=== [打开批量使用道具UI]完毕：配置缺失 ===")
        return nil
    end

    local serverInventoryNumber = tonumber(ServerInventoryCount) -- 服务端传来的开始使用时库存
    local inventoryCallOk = serverInventoryNumber ~= nil -- 是否已直接取得服务端库存
    local inventoryResult = nil -- 客户端库存查询结果或跳过原因
    local clientInventoryCount = 0 -- 客户端缓存库存，仅用于诊断
    if serverInventoryNumber == nil then
        local clientCountCallOk, clientCountResult = pcall(function() -- 客户端库存查询是否成功及查询结果
            return UGCBackpackSystemV2.GetItemCountV2(self, itemConfig.ItemID)
        end)
        inventoryCallOk = clientCountCallOk -- 记录客户端查询结果
        inventoryResult = clientCountResult -- 记录客户端查询值或错误信息
        clientInventoryCount = clientCountCallOk and math.max(0, math.floor(tonumber(clientCountResult) or 0)) or 0 -- 客户端缓存库存，仅用于诊断
    else
        inventoryResult = "使用服务端入口库存，跳过客户端查询" -- 服务端库存已提供时不调用可能未绑定的客户端接口
    end
    local inventoryCount = serverInventoryNumber and math.max(0, math.floor(serverInventoryNumber)) or clientInventoryCount -- UI使用的权威优先库存
    local displayInventoryCount = math.max(1, inventoryCount) -- 客户端库存同步延迟时仍允许打开选择界面
    local maxSelectableCount = BatchUseItemConfig.GetMaxSelectableCount(ItemType, displayInventoryCount) -- 客户端数量选择器上限
    ugcprint("【CF_FWDRPC+ClientOpenUseItem】数据: ItemID=" .. tostring(itemConfig.ItemID) .. ", InventoryCallOk=" .. tostring(inventoryCallOk) .. ", ClientInventoryCount=" .. tostring(clientInventoryCount) .. ", ServerInventoryCount=" .. tostring(ServerInventoryCount) .. ", InventoryCount=" .. tostring(inventoryCount) .. ", AllowBatch=" .. tostring(itemConfig.AllowBatch) .. ", MaxSelectableCount=" .. tostring(maxSelectableCount))
    if not inventoryCallOk then
        ugcprint("【CF_FWDRPC+ClientOpenUseItem】错误: 客户端库存查询异常, Error=" .. tostring(inventoryResult))
    end
    if itemConfig.AllowBatch ~= true then
        maxSelectableCount = 1
        ugcprint("【CF_FWDRPC+ClientOpenUseItem】分支: 单次道具按1个初始化UI，实际库存由服务端结算校验")
    elseif maxSelectableCount <= 0 then
        maxSelectableCount = 1
        ugcprint("【CF_FWDRPC+ClientOpenUseItem】分支: 库存同步未完成，按1个打开批量UI，实际库存由服务端结算校验")
    end

    UGCBackpackSystemV2.CloseBackpackPanel()
    local useItemUI = UIUtils:LoadUI(self, "UseItemForPet", nil, 1) -- 批量使用道具UI实例
    if not useItemUI then
        ugcprint("【CF_FWDRPC+ClientOpenUseItem】错误: UseItemForPet UI加载失败")
        ugcprint("【CF_FWDRPC+ClientOpenUseItem】=== [打开批量使用道具UI]完毕：UI加载失败 ===")
        return nil
    end
    if useItemUI.InitBatchUseData then
        useItemUI:InitBatchUseData(ItemType, maxSelectableCount, itemConfig.AllowBatch == true)
        ugcprint("【CF_FWDRPC+ClientOpenUseItem】分支: 已初始化数量选择器")
    else
        useItemUI.TextBlock_134:SetText(ItemType)
        ugcprint("【CF_FWDRPC+ClientOpenUseItem】错误: UI缺少InitBatchUseData，已回退为单个使用显示")
    end
    ugcprint("【CF_FWDRPC+ClientOpenUseItem】=== [打开批量使用道具UI]完毕：成功 ===")
    return nil
end

--- 客户端：打开宠物抽取UI
--- @param self UGCPlayerController_C 控制器实例
--- @param modelName string 模型名称
--- @param petName string 宠物名称
function CF_FWDRPC.ClientOpenChongWuChouQu(self, modelName, petName)
    ugcprint("【CF_FWDRPC+ClientOpenChongWuChouQu】=== 开始[打开抽取UI] ===")
    local shopUI = UIUtils:GetLoadedUI("ShanDian_CWJB")

    local UI = UIUtils:LoadUI(self, "ChongWuChouQu", "ShanDian/QueRen", 1000)
    if UI and modelName and UI.SetModelName then
        UI:SetModelName(modelName, petName)
        ugcprint("【CF_FWDRPC+ClientOpenChongWuChouQu】modelName=" .. tostring(modelName) .. ", petName=" .. tostring(petName) .. " 已传给UI，等待结果预览关闭后启动新手引导")
    end
end

--- 客户端：打开首次领养宠物UI（FirstAdoptPet）
--- 玩家登录时若FirstAdoptPet为true，服务端调用此RPC展示UI
--- @param self UGCPlayerController_C 控制器实例
function CF_FWDRPC.ClientOpenFirstAdoptPet(self)
    ugcprint("【CF_FWDRPC+ClientOpenFirstAdoptPet】=== 开始[打开首次领养UI] === self:", self, "HasAuthority:", self:HasAuthority())
    if self:HasAuthority() == true then
        ugcprint("【CF_FWDRPC+ClientOpenFirstAdoptPet】分支: 服务端收到RPC，跳过客户端首次领养UI")
    else
    local bOk, ErrorMessage = pcall(function()
        -- 加载FirstAdoptPet UI
        local UIPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/FirstAdoptPet.FirstAdoptPet_C')
        ugcprint("【CF_FWDRPC+ClientOpenFirstAdoptPet】UIPath=" .. tostring(UIPath))
        if not UIPath then
            ugcprint("【CF_FWDRPC+ClientOpenFirstAdoptPet】错误: 无法获取UI路径")
            return
        end
        local UClass = UE.LoadClass(UIPath)
        if not UClass then
            ugcprint("【CF_FWDRPC+ClientOpenFirstAdoptPet】错误: 无法加载UI类")
            return
        end
        local UIWidget = UserWidget.NewWidgetObjectBP(self, UClass)
        if UIWidget then
            UIWidget:AddToViewport(10000)
            local tutorialOk, tutorialError = pcall(function() -- 首次领养候选标记保护
                return NewPlayerTutorial.MarkFirstAdoptPrompt(self)
            end)
            ugcprint("【CF_FWDRPC+ClientOpenFirstAdoptPet】数据: tutorialOk=" .. tostring(tutorialOk) .. ", tutorialResult=" .. tostring(tutorialError))
            if not tutorialOk then
                ugcprint("【CF_FWDRPC+ClientOpenFirstAdoptPet】错误: 标记首次领养引导候选失败，error=" .. tostring(tutorialError))
            end
            ugcprint("【CF_FWDRPC+ClientOpenFirstAdoptPet】UI已添加到视口")
        else
            ugcprint("【CF_FWDRPC+ClientOpenFirstAdoptPet】错误: UI创建失败")
        end
    end)
    if not bOk then
        ugcprint("【CF_FWDRPC+ClientOpenFirstAdoptPet】错误: " .. tostring(ErrorMessage))
    end
    ugcprint("【CF_FWDRPC+ClientOpenFirstAdoptPet】=== [打开首次领养UI]完毕 ===")
    end
end

--- 客户端：接收服务端确认的护理完成事件并推动新手引导。
--- @param self UGCPlayerController_C 当前玩家控制器
--- @param careType string 护理类型
--- @return nil 无返回值
function CF_FWDRPC.ClientTutorialCareCompleted(self, careType)
    ugcprint("【CF_FWDRPC+ClientTutorialCareCompleted】=== 开始[同步护理引导进度] ===")
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器是否具有服务端权限
    ugcprint("【CF_FWDRPC+ClientTutorialCareCompleted】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", careType=" .. tostring(careType))
    if hasAuthority then
        ugcprint("【CF_FWDRPC+ClientTutorialCareCompleted】分支: 异常服务端端侧，禁止访问客户端引导UI")
    else
        local tutorialOk, tutorialError = pcall(function() -- 新手引导护理进度处理保护
            return NewPlayerTutorial.OnCareCompleted(self, careType)
        end)
        ugcprint("【CF_FWDRPC+ClientTutorialCareCompleted】数据: tutorialOk=" .. tostring(tutorialOk) .. ", tutorialResult=" .. tostring(tutorialError))
        if not tutorialOk then
            ugcprint("【CF_FWDRPC+ClientTutorialCareCompleted】错误: 处理护理引导进度失败，error=" .. tostring(tutorialError))
        end
    end
    ugcprint("【CF_FWDRPC+ClientTutorialCareCompleted】=== [同步护理引导进度]完毕 ===")
end

--- 客户端：区域护理停止或自动完成后恢复入口UI并清理停止按钮。
---@param self UGCPlayerController_C 当前玩家控制器
---@param careType string 已停止的区域护理类型
---@return nil 无返回值
function CF_FWDRPC.ClientAreaCareStopped(self, careType)
    local hasAuthority = self and self:HasAuthority() == true -- 当前控制器是否具有服务端权限
    local entryButton = self and self.CurrentAreaEntryButtonWidget or nil -- 当前区域入口按钮
    local stopButton = self and self.CurrentAreaStopButtonWidget or nil -- 当前区域停止按钮
    ugcprint("【CF_FWDRPC+ClientAreaCareStopped】=== 开始[清理区域护理客户端状态] ===")
    ugcprint("【CF_FWDRPC+ClientAreaCareStopped】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", CareType=" .. tostring(careType) .. ", EntryButton=" .. tostring(entryButton) .. ", StopButton=" .. tostring(stopButton))
    if not self then
        ugcprint("【CF_FWDRPC+ClientAreaCareStopped】错误: self为空，无法清理客户端区域护理状态")
        return
    end
    if hasAuthority then
        ugcprint("【CF_FWDRPC+ClientAreaCareStopped】分支: 服务端收到客户端回调，跳过客户端UI操作")
        return
    end

    local bOk, errorMessage = pcall(function()
        if stopButton then
            local hideOk, hideError = pcall(function() UGCWidgetManagerSystem.HideWidget(stopButton) end) -- 停止按钮隐藏结果
            local destroyOk, destroyError = pcall(function() UGCWidgetManagerSystem.DestroyWidget(stopButton) end) -- 停止按钮销毁结果
            ugcprint("【CF_FWDRPC+ClientAreaCareStopped】数据: StopButtonHideOk=" .. tostring(hideOk) .. ", StopButtonHideError=" .. tostring(hideError) .. ", StopButtonDestroyOk=" .. tostring(destroyOk) .. ", StopButtonDestroyError=" .. tostring(destroyError))
        else
            ugcprint("【CF_FWDRPC+ClientAreaCareStopped】分支: 当前没有停止按钮，符合喂食/清洁自动完成路径")
        end
        if entryButton then
            local showOk, showError = pcall(function()
                if entryButton.SetVisibility then
                    entryButton:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
                else
                    UGCWidgetManagerSystem.ShowWidget(entryButton)
                end
            end) -- 区域入口按钮恢复结果
            ugcprint("【CF_FWDRPC+ClientAreaCareStopped】数据: EntryButtonShowOk=" .. tostring(showOk) .. ", EntryButtonShowError=" .. tostring(showError))
        else
            ugcprint("【CF_FWDRPC+ClientAreaCareStopped】分支: 当前无入口按钮缓存，跳过入口UI恢复")
        end
        UGCGameSystem.SetMouseCursorShowState(false)
        self.CurrentAreaStopButtonWidget = nil
        self.CurrentAreaEntryButtonWidget = nil
        self.CurrentAreaCareType = nil
        self.CurrentAreaRideType = nil
    end)
    ugcprint("【CF_FWDRPC+ClientAreaCareStopped】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(errorMessage))
    if not bOk then
        ugcprint("【CF_FWDRPC+ClientAreaCareStopped】错误: " .. tostring(errorMessage))
    end
    ugcprint("【CF_FWDRPC+ClientAreaCareStopped】=== [清理区域护理客户端状态]完毕 ===")
end

--- 客户端：新手引导传送完成后恢复玩家移动输入和移动组件。
--- @param wasInRide boolean 传送前是否处于娱乐设施，仅用于诊断日志
function CF_FWDRPC.ClientRestoreMovementAfterTutorialTeleport(self, wasInRide)
    ugcprint("【CF_FWDRPC+ClientRestoreMovementAfterTutorialTeleport】=== 开始[恢复传送后玩家移动] wasInRide=" .. tostring(wasInRide) .. " ===")
    if not self then
        ugcprint("【CF_FWDRPC+ClientRestoreMovementAfterTutorialTeleport】错误: self为空")
        return
    end
    if self:HasAuthority() then
        ugcprint("【CF_FWDRPC+ClientRestoreMovementAfterTutorialTeleport】服务端收到客户端RPC，跳过客户端逻辑")
        return
    end

    local bOk, ErrorMessage = pcall(function()
        local PlayerPawn = UGCPlayerControllerSystem.GetPlayerCharacter(self)
        if not PlayerPawn then
            PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
        end
        pcall(function() self:SetIgnoreLookInput(false) end)
        self:SetIgnoreMoveInput(false)
        if PlayerPawn and PlayerPawn.CharacterMovement then
            PlayerPawn.CharacterMovement:SetMovementMode(1)
            PlayerPawn.CharacterMovement.GravityScale = 1
            PlayerPawn.CharacterMovement.bOrientRotationToMovement = false
            PlayerPawn.CharacterMovement.bUseControllerDesiredRotation = true
            if PlayerPawn.bUseControllerRotationYaw ~= nil then
                PlayerPawn.bUseControllerRotationYaw = false
            end
            ugcprint("【CF_FWDRPC+ClientRestoreMovementAfterTutorialTeleport】已恢复MovementMode=1和镜头朝向配置，wasInRide=" .. tostring(wasInRide))
        elseif PlayerPawn then
            ugcprint("【CF_FWDRPC+ClientRestoreMovementAfterTutorialTeleport】CharacterMovement为空，仅恢复输入")
        else
            ugcprint("【CF_FWDRPC+ClientRestoreMovementAfterTutorialTeleport】PlayerPawn为空，仅恢复输入")
        end

        -- 传送会直接打断喂食/清洁动作，需要停止骨骼动画并恢复原动画模式。
        if PlayerPawn then
            local SkeletalMesh = PlayerPawn.Mesh or PlayerPawn.SkeletalMesh
            if SkeletalMesh then
                pcall(function() SkeletalMesh:Stop() end)
                local restoreAnimationMode = self._FeedAnimationOriginalMode
                if restoreAnimationMode == nil then
                    restoreAnimationMode = 0
                end
                pcall(function() SkeletalMesh:SetAnimationMode(restoreAnimationMode) end)
            end
        end
        self._FeedAnimationOriginalMode = nil

        -- 传送后不能保留旧区域的“停止当前行为”按钮和上下文。
        local stopButton = self.CurrentAreaStopButtonWidget
        if stopButton then
            pcall(function() UGCWidgetManagerSystem.HideWidget(stopButton) end)
            pcall(function() UGCWidgetManagerSystem.DestroyWidget(stopButton) end)
        end
        self.CurrentAreaStopButtonWidget = nil
        self.CurrentAreaEntryButtonWidget = nil
        self.CurrentAreaCareType = nil
        self.CurrentAreaRideType = nil
    end)
    if not bOk then
        ugcprint("【CF_FWDRPC+ClientRestoreMovementAfterTutorialTeleport】错误: " .. tostring(ErrorMessage))
    end
    ugcprint("【CF_FWDRPC+ClientRestoreMovementAfterTutorialTeleport】=== [恢复传送后玩家移动]完毕 ===")
end

--- 客户端：在指定宠物上播放一次性升级/打工完成粒子。
--- @param self UGCPlayerController_C 玩家控制器
--- @param PetActor AActor 目标宠物
--- @param effectType string 粒子类型：LevelUp 或 Work
function CF_FWDRPC.ClientPlayPetParticleEffect(self, PetActor, effectType)
    if not self or self:HasAuthority() then
        return
    end
    if not PetActor then
        ugcprint("【CF_FWDRPC+ClientPlayPetParticleEffect】目标宠物为空，跳过，effectType=" .. tostring(effectType))
        return
    end
    local playOk, playError = pcall(function()
        if PetActor.PlayPetParticleEffect then
            PetActor:PlayPetParticleEffect(effectType, false)
        end
    end)
    ugcprint("【CF_FWDRPC+ClientPlayPetParticleEffect】一次性粒子播放结果，effectType=" .. tostring(effectType) .. ", ok=" .. tostring(playOk) .. ", error=" .. tostring(playError))
end

--- 客户端：接收服务端确认的打工开始事件并推动新手引导。
--- @param self UGCPlayerController_C 当前玩家控制器
--- @return nil 无返回值
function CF_FWDRPC.ClientTutorialWorkStarted(self)
    ugcprint("【CF_FWDRPC+ClientTutorialWorkStarted】=== 开始[同步打工开始引导] ===")
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器是否具有服务端权限
    ugcprint("【CF_FWDRPC+ClientTutorialWorkStarted】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
    if hasAuthority then
        ugcprint("【CF_FWDRPC+ClientTutorialWorkStarted】分支: 异常服务端端侧，禁止访问客户端引导UI")
    else
        local tutorialOk, tutorialError = pcall(function() -- 新手引导打工开始处理保护
            return NewPlayerTutorial.OnWorkStarted(self)
        end)
        ugcprint("【CF_FWDRPC+ClientTutorialWorkStarted】数据: tutorialOk=" .. tostring(tutorialOk) .. ", tutorialResult=" .. tostring(tutorialError))
        if not tutorialOk then
            ugcprint("【CF_FWDRPC+ClientTutorialWorkStarted】错误: 处理打工开始引导失败，error=" .. tostring(tutorialError))
        end
    end
    ugcprint("【CF_FWDRPC+ClientTutorialWorkStarted】=== [同步打工开始引导]完毕 ===")
end

--- 客户端：显示 TiShi 提示 UI。
--- @param self UGCPlayerController_C 控制器实例
--- @param TipText string 提示文本
--- @return nil
function CF_FWDRPC.ClientShowTiShi(self, TipText)
    ugcprint("【CF_FWDRPC+ClientShowTiShi】=== 开始[显示提示UI] ===")
    local hasAuthority = self and self:HasAuthority() -- 当前控制器是否具有服务端权限
    local tipMessage = tostring(TipText or "") -- 需要显示的提示文本
    ugcprint("【CF_FWDRPC+ClientShowTiShi】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", TipText=" .. tipMessage)
    if hasAuthority then
        ugcprint("【CF_FWDRPC+ClientShowTiShi】分支: 当前为服务端，不显示客户端TiShi提示UI")
        ugcprint("【CF_FWDRPC+ClientShowTiShi】=== [显示提示UI]完毕：非客户端 ===")
    else
        ugcprint("【CF_FWDRPC+ClientShowTiShi】分支: 当前为客户端，加载TiShi提示UI，层级=100000")
        local loadOk, uiOrError = pcall(function()
            return UIUtils:LoadUI(self, "TiShi", nil, 100000)
        end) -- 加载提示UI是否成功及返回的UI或错误信息
        if not loadOk then
            ugcprint("【CF_FWDRPC+ClientShowTiShi】错误: " .. tostring(uiOrError))
            ugcprint("【CF_FWDRPC+ClientShowTiShi】=== [显示提示UI]完毕：加载失败 ===")
        elseif uiOrError then
            ugcprint("【CF_FWDRPC+ClientShowTiShi】分支: TiShi提示UI加载成功，初始化提示文本")
            local initOk, initError = pcall(function()
                uiOrError:InitUI(tipMessage)
            end) -- 提示UI初始化是否成功及错误信息
            if initOk then
                ugcprint("【CF_FWDRPC+ClientShowTiShi】分支: TiShi提示UI初始化成功")
                ugcprint("【CF_FWDRPC+ClientShowTiShi】=== [显示提示UI]完毕：成功 ===")
            else
                ugcprint("【CF_FWDRPC+ClientShowTiShi】错误: " .. tostring(initError))
                ugcprint("【CF_FWDRPC+ClientShowTiShi】=== [显示提示UI]完毕：初始化失败 ===")
            end
        else
            ugcprint("【CF_FWDRPC+ClientShowTiShi】分支: TiShi提示UI加载结果为空")
            ugcprint("【CF_FWDRPC+ClientShowTiShi】=== [显示提示UI]完毕：UI为空 ===")
        end
    end
end

--- 客户端：同步宠物蛋购买标记（金币商城限购状态）
--- @param self UGCPlayerController_C 控制器实例
--- @param flags table 购买标记位数据
function CF_FWDRPC.ClientSyncPetEggPurchaseFlags(self, flags)
    if self:HasAuthority() then
        return
    end
    ugcprint("【CF_FWDRPC+ClientSyncPetEggPurchaseFlags】flags=" .. tostring(flags))
    self._petEggPurchaseFlags = flags
end

--- 客户端：同步青龙、白虎和九尾狐三只绿洲币宠物的售罄标记。
--- @param self UGCPlayerController_C 控制器实例
--- @param flags number 三只宠物的购买标记位
--- @return nil 无返回值
function CF_FWDRPC.ClientSyncOasisPetPurchaseFlags(self, flags)
    ugcprint("【CF_FWDRPC+ClientSyncOasisPetPurchaseFlags】=== 开始[同步绿洲币宠物售罄状态] ===")
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器是否错误运行在服务端
    local safeFlags = tonumber(flags) or 0 -- 归一化后的三宠购买标记位
    ugcprint("【CF_FWDRPC+ClientSyncOasisPetPurchaseFlags】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", flags=" .. tostring(safeFlags))
    if hasAuthority then
        ugcprint("【CF_FWDRPC+ClientSyncOasisPetPurchaseFlags】分支: 服务端不写客户端售罄缓存")
    else
        self._oasisPetPurchaseFlags = safeFlags
        ugcprint("【CF_FWDRPC+ClientSyncOasisPetPurchaseFlags】分支: 客户端售罄缓存已更新")
    end
    ugcprint("【CF_FWDRPC+ClientSyncOasisPetPurchaseFlags】=== [同步绿洲币宠物售罄状态]完毕 ===")
end

--- 客户端：显示离线打工收益汇总 UI 和金币提示。
---@param self UGCPlayerController_C 控制器实例
---@param totalGold number 总金币收益数
---@param totalExp number 总经验收益数
---@param totalSettledCount number 总结算次数
---@param remainingOfflineHours number 结算后剩余离线时长
---@param petCount number 本次处理的宠物数量
---@return nil 无返回值
function CF_FWDRPC.C_ShowOfflineWorkGoldTips(self, totalGold, totalExp, totalSettledCount, remainingOfflineHours, petCount)
    local funcName = "C_ShowOfflineWorkGoldTips" -- 当前函数名
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器是否为服务端权威实例
    local goldValue = math.floor(tonumber(totalGold) or 0) -- 归一化后的金币收益
    local expValue = math.floor(tonumber(totalExp) or 0) -- 归一化后的经验收益
    local settledValue = math.floor(tonumber(totalSettledCount) or 0) -- 归一化后的结算次数
    local remainingValue = math.max(tonumber(remainingOfflineHours) or 0, 0) -- 归一化后的剩余离线时长
    local petValue = math.max(math.floor(tonumber(petCount) or 0), 0) -- 归一化后的宠物数量
    ugcprint("【CF_FWDRPC+" .. funcName .. "】=== 开始[显示离线收益汇总] ===")
    ugcprint("【CF_FWDRPC+" .. funcName .. "】数据: self=" .. tostring(self)
        .. ", HasAuthority=" .. tostring(hasAuthority)
        .. ", totalGold=" .. tostring(goldValue)
        .. ", totalExp=" .. tostring(expValue)
        .. ", settledCount=" .. tostring(settledValue)
        .. ", remainingHours=" .. tostring(remainingValue)
        .. ", petCount=" .. tostring(petValue))
    if hasAuthority then
        ugcprint("【CF_FWDRPC+" .. funcName .. "】分支: 异常服务端端侧，禁止访问客户端 UI API")
    else
        local uiOk, uiError = pcall(function() -- 客户端离线收益 UI 调用保护结果及错误信息
            local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self) -- 当前玩家 Pawn
            ugcprint("【CF_FWDRPC+" .. funcName .. "】数据: playerPawn=" .. tostring(playerPawn))
            if playerPawn and playerPawn.RevueUIShow then
                playerPawn:RevueUIShow(goldValue, expValue, settledValue, remainingValue, petValue)
                ugcprint("【CF_FWDRPC+" .. funcName .. "】分支: 已调用 Pawn.RevueUIShow 更新离线收益 UI")
            else
                ugcprint("【CF_FWDRPC+" .. funcName .. "】错误: playerPawn 为空或缺少 RevueUIShow")
            end
            if goldValue > 0 then
                TipsPopupHelper.Show(self, "离线打工总收益：+" .. tostring(goldValue) .. " 金币", 3)
                ugcprint("【CF_FWDRPC+" .. funcName .. "】分支: 金币提示已显示")
            else
                ugcprint("【CF_FWDRPC+" .. funcName .. "】分支: 金币收益为0，跳过金币提示但保留汇总UI")
            end
        end)
        ugcprint("【CF_FWDRPC+" .. funcName .. "】数据: uiOk=" .. tostring(uiOk) .. ", error=" .. tostring(uiError))
        if uiOk then
            ugcprint("【CF_FWDRPC+" .. funcName .. "】分支: 客户端离线收益汇总处理成功")
        else
            ugcprint("【CF_FWDRPC+" .. funcName .. "】错误: 客户端离线收益汇总处理异常, error=" .. tostring(uiError))
        end
    end
    ugcprint("【CF_FWDRPC+" .. funcName .. "】=== [显示离线收益汇总]完毕 ===")
end

--- 客户端：同步调试用时间偏移量
--- @param self UGCPlayerController_C 控制器实例
--- @param offset number 时间偏移量（秒）
function CF_FWDRPC.C_SyncTimeOffsetForDebug(self, offset)
    local TimeUtils = require("Script.Common.Utils.TimeUtils")
    TimeUtils.SetTimeOffset(offset)
    TimeUtils.DebugPrintTimeInfo()
    ugcprint("【CF_FWDRPC+C_SyncTimeOffsetForDebug】客户端时间偏移已同步: " .. tostring(offset) .. " 秒")
end

--- 客户端：接收服务端同步的 DS 剩余时间，并写入 OpenShop UI。
---@param self UGCPlayerController_C 控制器实例。
---@param remainingSeconds number 服务端读取的 DS 剩余秒数。
---@return nil 无返回值。
function CF_FWDRPC.ClientUpdateServerRemainingTime(self, remainingSeconds)
    local hasAuthority = self:HasAuthority() -- 当前控制器是否具有服务端权限。
    -- ugcprint("【CF_FWDRPC+ClientUpdateServerRemainingTime】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", RemainingSeconds=" .. tostring(remainingSeconds))
    if hasAuthority then
        -- ugcprint("【CF_FWDRPC+ClientUpdateServerRemainingTime】错误: FWDRPC 在服务端执行，拒绝写入客户端 UI")
        -- ugcprint("【CF_FWDRPC+ClientUpdateServerRemainingTime】出口: 异常端结束")
        return nil
    end

    local normalizedSeconds = tonumber(remainingSeconds) -- 转换为客户端可显示的剩余秒数。
    if not normalizedSeconds then
        -- ugcprint("【CF_FWDRPC+ClientUpdateServerRemainingTime】错误: 剩余时间不是有效数字")
        -- ugcprint("【CF_FWDRPC+ClientUpdateServerRemainingTime】出口: 保留客户端原值")
        return nil
    end

    normalizedSeconds = math.max(math.floor(normalizedSeconds), 0) -- 防止显示负数倒计时。
    local openShopUI = UIUtils:GetLoadedUI("OpenShop") -- 获取客户端已加载的 OpenShop 实例。
    if not openShopUI then
        -- ugcprint("【CF_FWDRPC+ClientUpdateServerRemainingTime】错误: OpenShop UI 尚未加载，无法写入剩余时间")
        -- ugcprint("【CF_FWDRPC+ClientUpdateServerRemainingTime】出口: 等待下一次服务端同步")
        return nil
    end

    openShopUI.ServerRemainingSeconds = normalizedSeconds -- 保存服务端同步的剩余秒数。
    -- ugcprint("【CF_FWDRPC+ClientUpdateServerRemainingTime】关键数据: NormalizedSeconds=" .. tostring(normalizedSeconds) .. ", OpenShop=" .. tostring(openShopUI))
    -- ugcprint("【CF_FWDRPC+ClientUpdateServerRemainingTime】出口: 客户端 UI 数据写入成功")
    return nil
end

--- 客户端：更新玩家能否修改宠物名字的状态（通过事件广播）
--- @param self UGCPlayerController_C 控制器实例
--- @param CanChangeName boolean 能否修改名字
function CF_FWDRPC.ClientUpdateCanChangeName(self, CanChangeName)
    if self:HasAuthority() then
        return
    end
    UGCEventSystem:SendEvent("CanChangeNameUpdated", CanChangeName)
end

--- 客户端：更新宠物工作效率（金币和经验倍率）
--- @param self UGCPlayerController_C 控制器实例
--- @param GoldRate number 金币倍率
--- @param ExpRate number 经验倍率
function CF_FWDRPC.ClientUpdateWorkRates(self, GoldRate, ExpRate)
    if self:HasAuthority() then
        return
    end
    if self.PetStateUI then
        self.PetStateUI.GoldRate = GoldRate
        self.PetStateUI.ExpRate = ExpRate
    end
end

--- 客户端：在本地创建3D预览模型
--- @param self UGCPlayerController_C 控制器实例
--- @param modelName string 3D模型资源名称
--- @return AActor|nil 创建成功的本地预览 Actor
function CF_FWDRPC.ClientCreatePreviewModel(self, modelName)
    ugcprint("【CF_FWDRPC+ClientCreatePreviewModel】=== 开始[客户端创建3D预览模型] ===")
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器是否具有服务端权限
    ugcprint("【CF_FWDRPC+ClientCreatePreviewModel】数据: self=" .. tostring(self) ..
        ", HasAuthority=" .. tostring(hasAuthority) .. ", modelName=" .. tostring(modelName))
    if hasAuthority == false then
        ugcprint("【CF_FWDRPC+ClientCreatePreviewModel】分支: 客户端本地创建预览模型")
        local ownerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self) -- 本地预览空间的定位 Pawn 与 Actor Owner
        local Pet3DDisplayManager = require("Script.Pet3D.Pet3DDisplayManager") -- 客户端3D预览模型管理模块
        local createOk, modelActor = pcall(function() -- 本地预览 Actor 创建结果及异常信息
            return Pet3DDisplayManager.SpawnPreviewModel(self, ownerPawn, modelName)
        end)
        if createOk and modelActor then
            ugcprint("【CF_FWDRPC+ClientCreatePreviewModel】分支: 本地预览模型创建成功, modelActor=" .. tostring(modelActor))
            ugcprint("【CF_FWDRPC+ClientCreatePreviewModel】=== [客户端创建3D预览模型]完毕：成功 ===")
            return modelActor
        elseif createOk then
            ugcprint("【CF_FWDRPC+ClientCreatePreviewModel】错误: 管理器返回空modelActor, modelName=" .. tostring(modelName))
            ugcprint("【CF_FWDRPC+ClientCreatePreviewModel】=== [客户端创建3D预览模型]完毕：失败(Actor为空) ===")
            return nil
        else
            ugcprint("【CF_FWDRPC+ClientCreatePreviewModel】错误: " .. tostring(modelActor))
            ugcprint("【CF_FWDRPC+ClientCreatePreviewModel】=== [客户端创建3D预览模型]完毕：失败(pcall异常) ===")
            return nil
        end
    else
        ugcprint("【CF_FWDRPC+ClientCreatePreviewModel】分支: 服务端不执行客户端本地预览创建")
        ugcprint("【CF_FWDRPC+ClientCreatePreviewModel】=== [客户端创建3D预览模型]完毕：非客户端 ===")
        return nil
    end
end

--- 客户端：销毁本地3D预览模型
--- @param self UGCPlayerController_C 控制器实例
--- @return boolean 是否成功销毁
function CF_FWDRPC.ClientDestroyPreviewModel(self)
    ugcprint("【CF_FWDRPC+ClientDestroyPreviewModel】=== 开始[客户端销毁3D预览模型] ===")
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器是否具有服务端权限
    ugcprint("【CF_FWDRPC+ClientDestroyPreviewModel】数据: self=" .. tostring(self) ..
        ", HasAuthority=" .. tostring(hasAuthority))
    if hasAuthority == false then
        ugcprint("【CF_FWDRPC+ClientDestroyPreviewModel】分支: 客户端本地销毁预览模型")
        local Pet3DDisplayManager = require("Script.Pet3D.Pet3DDisplayManager") -- 客户端3D预览模型管理模块
        local destroyOk, destroyResult = pcall(function() -- 本地预览 Actor 销毁结果及异常信息
            return Pet3DDisplayManager.DestroyPreviewModel(self)
        end)
        if destroyOk then
            ugcprint("【CF_FWDRPC+ClientDestroyPreviewModel】分支: 管理器销毁调用完成, destroyResult=" .. tostring(destroyResult))
            ugcprint("【CF_FWDRPC+ClientDestroyPreviewModel】=== [客户端销毁3D预览模型]完毕：成功 ===")
            return destroyResult == true
        else
            ugcprint("【CF_FWDRPC+ClientDestroyPreviewModel】错误: " .. tostring(destroyResult))
            ugcprint("【CF_FWDRPC+ClientDestroyPreviewModel】=== [客户端销毁3D预览模型]完毕：失败(pcall异常) ===")
            return false
        end
    else
        ugcprint("【CF_FWDRPC+ClientDestroyPreviewModel】分支: 服务端不执行客户端本地预览销毁")
        ugcprint("【CF_FWDRPC+ClientDestroyPreviewModel】=== [客户端销毁3D预览模型]完毕：非客户端 ===")
        return false
    end
end

--- 客户端：旋转本地3D预览模型
--- @param self UGCPlayerController_C 控制器实例
--- @param yawDelta number 偏航角度增量
--- @return boolean 是否成功旋转
function CF_FWDRPC.ClientRotatePreviewModel(self, yawDelta)
    ugcprint("【CF_FWDRPC+ClientRotatePreviewModel】=== 开始[客户端旋转3D预览模型] ===")
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器是否具有服务端权限
    ugcprint("【CF_FWDRPC+ClientRotatePreviewModel】数据: self=" .. tostring(self) ..
        ", HasAuthority=" .. tostring(hasAuthority) .. ", yawDelta=" .. tostring(yawDelta))
    if hasAuthority == false then
        ugcprint("【CF_FWDRPC+ClientRotatePreviewModel】分支: 客户端本地旋转预览模型")
        local Pet3DDisplayManager = require("Script.Pet3D.Pet3DDisplayManager") -- 客户端3D预览模型管理模块
        local rotateOk, rotateResult = pcall(function() -- 本地预览 Actor 旋转结果及异常信息
            return Pet3DDisplayManager.RotatePreviewModel(self, yawDelta)
        end)
        if rotateOk then
            ugcprint("【CF_FWDRPC+ClientRotatePreviewModel】分支: 管理器旋转调用完成, rotateResult=" .. tostring(rotateResult))
            ugcprint("【CF_FWDRPC+ClientRotatePreviewModel】=== [客户端旋转3D预览模型]完毕：成功 ===")
            return rotateResult == true
        else
            ugcprint("【CF_FWDRPC+ClientRotatePreviewModel】错误: " .. tostring(rotateResult))
            ugcprint("【CF_FWDRPC+ClientRotatePreviewModel】=== [客户端旋转3D预览模型]完毕：失败(pcall异常) ===")
            return false
        end
    else
        ugcprint("【CF_FWDRPC+ClientRotatePreviewModel】分支: 服务端不执行客户端本地预览旋转")
        ugcprint("【CF_FWDRPC+ClientRotatePreviewModel】=== [客户端旋转3D预览模型]完毕：非客户端 ===")
        return false
    end
end

--- 客户端：更新3D展示模型（销毁旧模型后加载新模型）
--- @param self UGCPlayerController_C 控制器实例
--- @param ui3dName string 3D模型资源名称
function CF_FWDRPC.ClientUpdateUI3D(self, ui3dName)
    ugcprint("【CF_FWDRPC+ClientUpdateUI3D】=== 开始[客户端更新3D展示模型] ===")
    local hasAuthority = self and self:HasAuthority() or false -- 当前控制器是否具有服务端权限
    ugcprint("【CF_FWDRPC+ClientUpdateUI3D】数据: self=" .. tostring(self) ..
        ", HasAuthority=" .. tostring(hasAuthority) .. ", ui3dName=" .. tostring(ui3dName))
    if hasAuthority then
        ugcprint("【CF_FWDRPC+ClientUpdateUI3D】分支: 服务端不执行客户端3D展示更新")
        ugcprint("【CF_FWDRPC+ClientUpdateUI3D】=== [客户端更新3D展示模型]完毕：非客户端 ===")
    elseif not ui3dName or ui3dName == "" then
        ugcprint("【CF_FWDRPC+ClientUpdateUI3D】分支: ui3dName为空，不创建预览模型")
        ugcprint("【CF_FWDRPC+ClientUpdateUI3D】=== [客户端更新3D展示模型]完毕：失败(模型名为空) ===")
    else
        ugcprint("【CF_FWDRPC+ClientUpdateUI3D】分支: 客户端先销毁旧预览，再加载新预览")
        local destroyResult = CF_FWDRPC.ClientDestroyPreviewModel(self) -- 旧客户端本地预览模型销毁结果
        local warehouseUI = UIUtils.LoadedUIWidgets["text1"] -- 当前已打开的仓库 UI 实例
        ugcprint("【CF_FWDRPC+ClientUpdateUI3D】数据: destroyResult=" .. tostring(destroyResult) ..
            ", warehouseUI=" .. tostring(warehouseUI))
        if warehouseUI and warehouseUI.UI3D and warehouseUI.UI3D.SetModelName then
            ugcprint("【CF_FWDRPC+ClientUpdateUI3D】分支: 仓库UI及UI3D有效，设置新模型")
            warehouseUI.UI3D:SetModelName(ui3dName)
            ugcprint("【CF_FWDRPC+ClientUpdateUI3D】=== [客户端更新3D展示模型]完毕：成功 ===")
        else
            ugcprint("【CF_FWDRPC+ClientUpdateUI3D】错误: 仓库UI、UI3D或SetModelName无效")
            ugcprint("【CF_FWDRPC+ClientUpdateUI3D】=== [客户端更新3D展示模型]完毕：失败(UI无效) ===")
        end
    end
    return nil
end

--- 客户端：广播玩家选中的称号给所有客户端（刷新头顶Widget）
--- @param self UGCPlayerController_C 控制器实例
--- @param PlayerKey int 玩家Key
--- @param TitleName string 称号名称（空字符串则清除）
function CF_FWDRPC.ClientBroadcastSelectedChenHao(self, PlayerKey, TitleName)
    if self:HasAuthority() then
        return
    end
    _G.GlobalSelectedTitleMap = _G.GlobalSelectedTitleMap or {}
    local strKey = tostring(PlayerKey)
    if TitleName and TitleName ~= "" then
        _G.GlobalSelectedTitleMap[strKey] = TitleName
    else
        _G.GlobalSelectedTitleMap[strKey] = nil
    end
    local Pawn = UGCGameSystem.GetPlayerPawnByPlayerKey(tonumber(strKey))
    if Pawn and Pawn.SetActiveTitleWidget then
        if TitleName and TitleName ~= "" then
            Pawn:SetActiveTitleWidget(TitleName)
        else
            Pawn:ClearActiveTitleWidget()
        end
    end
end

--- 客户端：刷新所有已存储的称号Widget显示
--- @param self UGCPlayerController_C 控制器实例
function CF_FWDRPC.RefreshTitleWidgets(self)
    if self:HasAuthority() then
        return
    end
    _G.GlobalSelectedTitleMap = _G.GlobalSelectedTitleMap or {}
    for strKey, titleName in pairs(_G.GlobalSelectedTitleMap) do
        if titleName and titleName ~= "" then
            local Pawn = UGCGameSystem.GetPlayerPawnByPlayerKey(tonumber(strKey))
            if Pawn and Pawn.SetActiveTitleWidget then
                Pawn:SetActiveTitleWidget(titleName)
            end
        end
    end
end

--- 客户端：设置射击按钮可见性
--- @param self UGCPlayerController_C 控制器实例
--- @param bShow boolean true=显示 / false=隐藏
function CF_FWDRPC.ClientSetFireBtnVisible(self, bShow)
    if _G._UGCWidgetLayout then
        _G._UGCWidgetLayout:SetFireBtnVisible(bShow)
    end
    self:ShowFireBtn(bShow)
end

--- 客户端：打开宠物助力UI
--- @param self UGCPlayerController_C 控制器实例
--- @param PetActor AActor 宠物Actor
function CF_FWDRPC.ClientOpenPowerCharm(self, PetActor)
    ugcprint("【CF_FWDRPC+ClientOpenPowerCharm】被调用 PetActor=" .. tostring(PetActor))
    if self:HasAuthority() then
        ugcprint("【CF_FWDRPC+ClientOpenPowerCharm】是服务端，跳过")
        return
    end
    if not PetActor then
        ugcprint("【CF_FWDRPC+ClientOpenPowerCharm】PetActor为空")
        return
    end
    -- RPC 可能因传送/重叠事件乱序到达，客户端再次验证完整业务条件。
    local localPC = UGCGameSystem.GetLocalPlayerController()
    local canBoost = localPC and PetActor.IsWorking == true
        and PowerCharmManager.CanBoost(PetActor, localPC) or false
    if not canBoost then
        ugcprint("【CF_FWDRPC+ClientOpenPowerCharm】分支: 当前不可助力，拒绝打开按钮")
        CF_FWDRPC.ClientClosePowerCharm(self)
        return
    end
    -- 全局按钮只有一个实例，切换宠物/传送时先销毁旧实例，避免残留按钮继续指向旧宠物。
    if _G._PowerCharmWidget then
        UGCWidgetManagerSystem.HideWidget(_G._PowerCharmWidget)
        UGCWidgetManagerSystem.DestroyWidget(_G._PowerCharmWidget)
        _G._PowerCharmWidget = nil
    end
    _G._PowerCharmCurrentPet = PetActor
    ugcprint("【CF_FWDRPC+ClientOpenPowerCharm】设置 _G._PowerCharmCurrentPet=" .. tostring(PetActor))
    local path = UGCGameSystem.GetUGCResourcesFullPath("Asset/UI/PowerCharm/PawnPower.PawnPower_C")
    ugcprint("【CF_FWDRPC+ClientOpenPowerCharm】资源路径=" .. tostring(path))
    local PawnPowerClass = UE.LoadClass(path)
    if not PawnPowerClass then
        ugcprint("【CF_FWDRPC+ClientOpenPowerCharm】无法加载PawnPower UI类")
        return
    end
    ugcprint("【CF_FWDRPC+ClientOpenPowerCharm】类加载成功")
    local PawnPowerWidget = UserWidget.NewWidgetObjectBP(self, PawnPowerClass)
    if PawnPowerWidget then
        ugcprint("【CF_FWDRPC+ClientOpenPowerCharm】Widget创建成功")
        PawnPowerWidget:AddToViewport(10001)
        _G._PowerCharmWidget = PawnPowerWidget
        ugcprint("【CF_FWDRPC+ClientOpenPowerCharm】Widget已添加到视口")
    else
        ugcprint("【CF_FWDRPC+ClientOpenPowerCharm】Widget创建失败")
    end
end

--- 客户端：关闭宠物助力UI并清理全局引用
--- @param self UGCPlayerController_C 控制器实例
function CF_FWDRPC.ClientClosePowerCharm(self)
    if self:HasAuthority() then
        return
    end
    _G._PowerCharmCurrentPet = nil
    if _G._PowerCharmWidget then
        UGCWidgetManagerSystem.HideWidget(_G._PowerCharmWidget)
        UGCWidgetManagerSystem.DestroyWidget(_G._PowerCharmWidget)
        _G._PowerCharmWidget = nil
    end
end

--- 客户端：标记指定宠物已助力（本地缓存，刷新头顶显示用）
--- @param self UGCPlayerController_C 控制器实例
--- @param PetActor AActor 已助力的宠物Actor
function CF_FWDRPC.ClientMarkPetBoosted(self, PetActor)
    if self:HasAuthority() then
        return
    end
    if not PetActor then
        return
    end
    _G._LocalBoostedPets = _G._LocalBoostedPets or {}
    _G._LocalBoostedPets[tostring(PetActor)] = true
end

--- 客户端：清空本地助力标记数据
--- @param self UGCPlayerController_C 控制器实例
function CF_FWDRPC.ClientClearPowerCharmData(self)
    if self:HasAuthority() then
        return
    end
    _G._LocalBoostedPets = {}
end

--- 客户端：显示宠物头顶可助力UI
--- @param self UGCPlayerController_C 控制器实例
--- @param PetActor AActor 宠物Actor
function CF_FWDRPC.ClientShowPetPowerUI(self, PetActor)
    if self:HasAuthority() then
        return
    end
    UGCGameSystem.SendModeCustomEvent("ShowPetPowerUIFromTrigger", PetActor)
end

--- 客户端：隐藏宠物头顶可助力UI
--- @param self UGCPlayerController_C 控制器实例
--- @param PetActor AActor 宠物Actor
function CF_FWDRPC.ClientHidePetPowerUI(self, PetActor)
    if self:HasAuthority() then
        return
    end
    UGCGameSystem.SendModeCustomEvent("HidePetPowerUIFromTrigger", PetActor)
end

--- 客户端：进入宠物UI范围后显示名称、等级和可助力头顶UI。
--- @param self UGCPlayerController_C 控制器实例
--- @param PetActor AActor 宠物Actor
--- @param bIsWorking boolean 宠物是否正在打工
--- @param petName string 宠物名称
--- @return nil 无返回值
function CF_FWDRPC.ClientShowAllPetUIs(self, PetActor, bIsWorking, petName)
    ugcprint("【CF_FWDRPC+ClientShowAllPetUIs】=== 开始[显示宠物全部头顶UI] ===")
    ugcprint("【CF_FWDRPC+ClientShowAllPetUIs】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", PetActor=" .. tostring(PetActor) .. ", bIsWorking=" .. tostring(bIsWorking) .. ", petName=" .. tostring(petName))
    local bOk, ErrorMessage = pcall(function()
        if self:HasAuthority() then
            ugcprint("【CF_FWDRPC+ClientShowAllPetUIs】分支: 服务端不执行客户端头顶UI逻辑")
        else
            ugcprint("【CF_FWDRPC+ClientShowAllPetUIs】分支: 客户端开始显示宠物头顶UI")
            if PetActor then
                local bAlreadyInUIRange = PetActor._bLocalPlayerInUIRange or false -- 记录本地玩家进入前是否已在UI范围。
                PetActor._bLocalPlayerInUIRange = true -- 标记本地玩家已进入该宠物UI范围。
                local cachedPetName = petName or "" -- 缓存到宠物Actor的名称文本。
                PetActor._CachedPetName = cachedPetName
                ugcprint("【CF_FWDRPC+ClientShowAllPetUIs】数据: bAlreadyInUIRange=" .. tostring(bAlreadyInUIRange) .. ", bLocalPlayerInUIRange=" .. tostring(PetActor._bLocalPlayerInUIRange) .. ", cachedPetName=" .. tostring(cachedPetName))
                if not bAlreadyInUIRange then
                    ugcprint("【CF_FWDRPC+ClientShowAllPetUIs】分支: 首次进入UI范围，确保名称和等级头顶UI存在")
                    PetActor:EnsureHeadDisplayWidget()
                    PetActor:EnsurePetDisplayWidget()
                else
                    ugcprint("【CF_FWDRPC+ClientShowAllPetUIs】分支: 已在UI范围内，跳过重复创建名称和等级头顶UI")
                end
                if cachedPetName ~= "" then
                    ugcprint("【CF_FWDRPC+ClientShowAllPetUIs】分支: 发送PetNameUpdated事件")
                    UGCEventSystem:SendEvent("PetNameUpdated", PetActor, cachedPetName)
                else
                    ugcprint("【CF_FWDRPC+ClientShowAllPetUIs】分支: 宠物名称为空，跳过PetNameUpdated事件")
                end
                if bIsWorking then
                    local localPC = UGCGameSystem.GetLocalPlayerController() -- 当前客户端的本地玩家控制器。
                    local hasBoosted = localPC and PowerCharmManager.HasBoosted(PetActor, localPC) or false -- 本地玩家是否已助力该宠物。
                    local canBoost = localPC and PowerCharmManager.CanBoost(PetActor, localPC) or false -- 本地玩家是否可助力该宠物。
                    -- 同步打工状态到客户端 Actor，供 PetPowerUI 业务判断
                    PetActor.IsWorking = true
                    ugcprint("【CF_FWDRPC+ClientShowAllPetUIs】数据: localPC=" .. tostring(localPC)
                        .. ", hasBoosted=" .. tostring(hasBoosted)
                        .. ", canBoost=" .. tostring(canBoost)
                        .. ", IsWorking=" .. tostring(PetActor.IsWorking))
                    if not hasBoosted and canBoost then
                        PetActor._bPendingShowPowerUI = true
                        PetActor:EnsurePowerCharmWidget()
                        UGCEventSystem:SendEvent("ShowPetPowerUI", PetActor)
                        ugcprint("【CF_FWDRPC+ClientShowAllPetUIs】分支: 打工中且可助力，已请求显示助力UI")
                    else
                        -- 不满足业务条件时确保隐藏/卸载
                        UGCEventSystem:SendEvent("HidePetPowerUI", PetActor)
                        CF_FWDRPC.ClientClosePowerCharm(self)
                        ugcprint("【CF_FWDRPC+ClientShowAllPetUIs】分支: 不满足助力条件，隐藏助力UI")
                    end
                else
                    PetActor.IsWorking = false
                    UGCEventSystem:SendEvent("HidePetPowerUI", PetActor)
                    CF_FWDRPC.ClientClosePowerCharm(self)
                    ugcprint("【CF_FWDRPC+ClientShowAllPetUIs】分支: 宠物未打工，强制隐藏助力UI")
                end
            else
                ugcprint("【CF_FWDRPC+ClientShowAllPetUIs】错误: PetActor无效，无法显示宠物头顶UI")
            end
        end
    end)
    ugcprint("【CF_FWDRPC+ClientShowAllPetUIs】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        ugcprint("【CF_FWDRPC+ClientShowAllPetUIs】分支: 显示宠物全部头顶UI流程执行完成")
    else
        ugcprint("【CF_FWDRPC+ClientShowAllPetUIs】错误: " .. tostring(ErrorMessage))
    end
    ugcprint("【CF_FWDRPC+ClientShowAllPetUIs】=== [显示宠物全部头顶UI]完毕：成功 ===")
    return nil
end

--- 客户端：离开宠物UI范围后移除所有宠物头顶UI。
--- @param self UGCPlayerController_C 控制器实例
--- @param PetActor AActor 宠物Actor
--- @return nil 无返回值
function CF_FWDRPC.ClientHideAllPetUIs(self, PetActor)
    ugcprint("【CF_FWDRPC+ClientHideAllPetUIs】=== 开始[隐藏宠物全部头顶UI] ===")
    ugcprint("【CF_FWDRPC+ClientHideAllPetUIs】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", PetActor=" .. tostring(PetActor))
    local bOk, ErrorMessage = pcall(function()
        if self:HasAuthority() then
            ugcprint("【CF_FWDRPC+ClientHideAllPetUIs】分支: 服务端不执行客户端头顶UI移除逻辑")
        else
            ugcprint("【CF_FWDRPC+ClientHideAllPetUIs】分支: 客户端开始隐藏宠物头顶UI")
            if PetActor then
                PetActor._bLocalPlayerInUIRange = false -- 标记本地玩家已离开该宠物UI范围。
                ugcprint("【CF_FWDRPC+ClientHideAllPetUIs】数据: bLocalPlayerInUIRange=" .. tostring(PetActor._bLocalPlayerInUIRange))
                PetActor:RemoveHeadDisplayWidget()
                PetActor:RemovePetDisplayWidget()
                PetActor:RemovePowerCharmWidget()
                ugcprint("【CF_FWDRPC+ClientHideAllPetUIs】分支: 已移除称号、名称和助力头顶UI")
            else
                ugcprint("【CF_FWDRPC+ClientHideAllPetUIs】错误: PetActor无效，无法隐藏宠物头顶UI")
            end
        end
    end)
    ugcprint("【CF_FWDRPC+ClientHideAllPetUIs】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        ugcprint("【CF_FWDRPC+ClientHideAllPetUIs】分支: 隐藏宠物全部头顶UI流程执行完成")
    else
        ugcprint("【CF_FWDRPC+ClientHideAllPetUIs】错误: " .. tostring(ErrorMessage))
    end
    ugcprint("【CF_FWDRPC+ClientHideAllPetUIs】=== [隐藏宠物全部头顶UI]完毕：成功 ===")
    return nil
end

--- 客户端：收到宠物结束打工通知后仅隐藏助力头顶UI。
--- @param self UGCPlayerController_C 控制器实例
--- @param PetActor AActor 宠物Actor
--- @return nil 无返回值
function CF_FWDRPC.ClientNotifyWorkEnd(self, PetActor)
    ugcprint("【CF_FWDRPC+ClientNotifyWorkEnd】=== 开始[处理宠物结束打工] ===")
    ugcprint("【CF_FWDRPC+ClientNotifyWorkEnd】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", PetActor=" .. tostring(PetActor))
    local bOk, ErrorMessage = pcall(function()
        if self:HasAuthority() then
            ugcprint("【CF_FWDRPC+ClientNotifyWorkEnd】分支: 服务端不执行客户端助力UI隐藏逻辑")
        else
            ugcprint("【CF_FWDRPC+ClientNotifyWorkEnd】分支: 客户端开始隐藏助力UI并保留名称和等级UI")
            if PetActor then
                PetActor.IsWorking = false
                PetActor._bPendingShowPowerUI = nil
                UGCEventSystem:SendEvent("HidePetPowerUI", PetActor)
                if PetActor.RemovePowerCharmWidget then
                    PetActor:RemovePowerCharmWidget()
                end
                ugcprint("【CF_FWDRPC+ClientNotifyWorkEnd】分支: 已清打工标记、隐藏并卸载助力UI，保留名称和称号")
            else
                ugcprint("【CF_FWDRPC+ClientNotifyWorkEnd】错误: PetActor无效，无法隐藏助力UI")
            end
        end
    end)
    ugcprint("【CF_FWDRPC+ClientNotifyWorkEnd】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        ugcprint("【CF_FWDRPC+ClientNotifyWorkEnd】分支: 处理宠物结束打工流程执行完成")
    else
        ugcprint("【CF_FWDRPC+ClientNotifyWorkEnd】错误: " .. tostring(ErrorMessage))
    end
    ugcprint("【CF_FWDRPC+ClientNotifyWorkEnd】=== [处理宠物结束打工]完毕：成功 ===")
    return nil
end

--- 客户端：播放喂食动画（在玩家角色骨骼网格上播放WSDH动画）
--- 服务端在喂食护理成功后通过FWDRPC调用此函数
--- @param self UGCPlayerController_C 控制器实例
--- @param PetActor AActor 宠物Actor（保留参数，实际动画在玩家角色上播放）
function CF_FWDRPC.ClientPlayFeedAnimation(self, PetActor)
    ugcprint("【CF_FWDRPC+ClientPlayFeedAnimation】=== 开始[播放喂食动画] ===")
    ugcprint("【CF_FWDRPC+ClientPlayFeedAnimation】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", PetActor=" .. tostring(PetActor))
    if self:HasAuthority() then
        ugcprint("【CF_FWDRPC+ClientPlayFeedAnimation】分支: 服务端收到RPC，跳过")
        return
    end
    local bOk, ErrorMessage = pcall(function()
        -- 获取本地玩家角色
        local PlayerPawn = UGCPlayerControllerSystem.GetPlayerCharacter(self)
        if not PlayerPawn then
            PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
        end
        ugcprint("【CF_FWDRPC+ClientPlayFeedAnimation】数据: PlayerPawn=" .. tostring(PlayerPawn))
        if not PlayerPawn then
            ugcprint("【CF_FWDRPC+ClientPlayFeedAnimation】错误: 无法获取玩家角色")
            return
        end
        -- 获取玩家角色的骨骼网格组件
        local SkeletalMesh = PlayerPawn.Mesh
        if not SkeletalMesh then
            SkeletalMesh = PlayerPawn.SkeletalMesh
        end
        if not SkeletalMesh then
            ugcprint("【CF_FWDRPC+ClientPlayFeedAnimation】错误: 玩家角色没有SkeletalMesh/Mesh组件")
            return
        end
        local AnimPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/PwanDH/WSDH.WSDH')
        ugcprint("【CF_FWDRPC+ClientPlayFeedAnimation】数据: AnimPath=" .. tostring(AnimPath))
        local AnimAsset = UGCObjectUtility.LoadObject(AnimPath)
        if not AnimAsset then
            ugcprint("【CF_FWDRPC+ClientPlayFeedAnimation】错误: 无法加载WSDH动画资源")
            return
        end
        local bGetModeOk, OriginalAnimationMode = pcall(function() return SkeletalMesh:GetAnimationMode() end) -- 播放前缓存玩家角色原动画模式
        ugcprint("【CF_FWDRPC+ClientPlayFeedAnimation】数据: bGetModeOk=" .. tostring(bGetModeOk) .. ", OriginalAnimationMode=" .. tostring(OriginalAnimationMode))
        if bGetModeOk then
            ugcprint("【CF_FWDRPC+ClientPlayFeedAnimation】分支: 原动画模式缓存成功")
            self._FeedAnimationOriginalMode = OriginalAnimationMode
        else
            ugcprint("【CF_FWDRPC+ClientPlayFeedAnimation】分支: 原动画模式缓存失败，停止时使用AnimationBlueprint模式0兜底恢复")
            self._FeedAnimationOriginalMode = nil
        end
        ugcprint("【CF_FWDRPC+ClientPlayFeedAnimation】分支: 动画资源加载成功，开始播放")
        SkeletalMesh:PlayAnimation(AnimAsset, false)
        ugcprint("【CF_FWDRPC+ClientPlayFeedAnimation】分支: 动画播放指令已执行")
    end)
    if not bOk then
        ugcprint("【CF_FWDRPC+ClientPlayFeedAnimation】错误: " .. tostring(ErrorMessage))
    end
    ugcprint("【CF_FWDRPC+ClientPlayFeedAnimation】=== [播放喂食动画]完毕 ===")
end

--- 客户端：停止喂食动画（在玩家角色骨骼网格上停止动画）
--- 服务端在停止喂食护理时通过FWDRPC调用此函数
--- @param self UGCPlayerController_C 控制器实例
--- @param PetActor AActor 宠物Actor（保留参数，实际动画在玩家角色上停止）
function CF_FWDRPC.ClientStopFeedAnimation(self, PetActor)
    ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】=== 开始[停止喂食动画] ===")
    ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", PetActor=" .. tostring(PetActor))
    if self:HasAuthority() then
        ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】分支: 服务端收到RPC，跳过")
        return
    end
    local bOk, ErrorMessage = pcall(function()
        -- 获取本地玩家角色
        local PlayerPawn = UGCPlayerControllerSystem.GetPlayerCharacter(self)
        if not PlayerPawn then
            PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
        end
        ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】数据: PlayerPawn=" .. tostring(PlayerPawn))
        self:SetIgnoreMoveInput(false)
        ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】分支: 已调用SetIgnoreMoveInput(false)恢复玩家移动输入")
        if PlayerPawn and PlayerPawn.CharacterMovement then
            ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】分支: CharacterMovement有效，准备设置MovementMode=1")
            PlayerPawn.CharacterMovement:SetMovementMode(1)
            ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】分支: 已设置MovementMode=1恢复玩家行动")
        elseif PlayerPawn then
            ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】分支: CharacterMovement为空，仅恢复移动输入")
        else
            ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】分支: PlayerPawn为空，仅恢复移动输入")
        end
        if not PlayerPawn then
            ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】错误: 无法获取玩家角色")
            return
        end
        -- 获取玩家角色的骨骼网格组件
        local SkeletalMesh = PlayerPawn.Mesh
        if not SkeletalMesh then
            SkeletalMesh = PlayerPawn.SkeletalMesh
        end
        if not SkeletalMesh then
            ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】错误: 玩家角色没有SkeletalMesh/Mesh组件")
            return
        end
        SkeletalMesh:Stop()
        ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】分支: 动画已停止")
        local RestoreAnimationMode = self._FeedAnimationOriginalMode -- 播放喂食动画前缓存的玩家原动画模式
        ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】数据: RestoreAnimationMode=" .. tostring(RestoreAnimationMode))
        if RestoreAnimationMode == nil then
            ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】分支: 未缓存原动画模式，使用AnimationBlueprint模式0兜底恢复")
            RestoreAnimationMode = 0
        else
            ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】分支: 使用缓存的原动画模式恢复")
        end
        local bRestoreOk, RestoreErrorMessage = pcall(function() SkeletalMesh:SetAnimationMode(RestoreAnimationMode) end) -- 恢复动画模式执行结果
        ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】数据: bRestoreOk=" .. tostring(bRestoreOk) .. ", RestoreErrorMessage=" .. tostring(RestoreErrorMessage))
        if bRestoreOk then
            ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】分支: 动画模式已恢复，玩家原本动作蓝图应恢复")
        else
            ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】错误: " .. tostring(RestoreErrorMessage))
        end
        self._FeedAnimationOriginalMode = nil
        ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】分支: 已清空喂食动画原模式缓存")
    end)
    if not bOk then
        ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】错误: " .. tostring(ErrorMessage))
    end
    ugcprint("【CF_FWDRPC+ClientStopFeedAnimation】=== [停止喂食动画]完毕 ===")
end

--- 客户端：播放宠物打工动作（喂食时播放一次）
--- 服务端在喂食护理成功后通过FWDRPC调用此函数
--- @param self UGCPlayerController_C 控制器实例
--- @param PetActor AActor 宠物Actor，在其骨骼网格上播放打工动画
function CF_FWDRPC.ClientPlayPetWorkAnimation(self, PetActor)
    ugcprint("【CF_FWDRPC+ClientPlayPetWorkAnimation】=== 开始[播放宠物打工动画] ===")
    ugcprint("【CF_FWDRPC+ClientPlayPetWorkAnimation】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", PetActor=" .. tostring(PetActor))
    if self:HasAuthority() then
        ugcprint("【CF_FWDRPC+ClientPlayPetWorkAnimation】分支: 服务端收到RPC，跳过")
        return
    end
    local bOk, ErrorMessage = pcall(function()
        if not PetActor then
            ugcprint("【CF_FWDRPC+ClientPlayPetWorkAnimation】错误: PetActor为空")
            return
        end
        -- 喂食开始时将叫声绑定到宠物Actor，声音位置会随宠物移动。
        local SoundPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/WwiseEvent/dogjiaochuan.dogjiaochuan')
        local SoundEvent = SoundPath and UGCObjectUtility.LoadObject(SoundPath) or nil
        if SoundEvent then
            local soundOk, soundResult = pcall(function()
                return UGCSoundManagerSystem.PlaySoundAttachActor(SoundEvent, PetActor, true)
            end)
            ugcprint(string.format("【CF_FWDRPC+ClientPlayPetWorkAnimation】喂食音效播放: SoundPath=%s, PetActor=%s, soundOk=%s, SoundID=%s",
                tostring(SoundPath), tostring(PetActor), tostring(soundOk), tostring(soundResult)))
        else
            ugcprint("【CF_FWDRPC+ClientPlayPetWorkAnimation】错误: 无法加载喂食音效, SoundPath=" .. tostring(SoundPath))
        end
        local CritTag = UGCGameplayTagSystem.RequestGameplayTag("GenericCharacterAnim.ExtendAnim")
        ugcprint("【CF_FWDRPC+ClientPlayPetWorkAnimation】数据: CritTag=" .. tostring(CritTag))
        if CritTag then
            UGCGenericCharacterSystem.PlayAnimMontageByTag(PetActor, CritTag, 2)
            ugcprint("【CF_FWDRPC+ClientPlayPetWorkAnimation】分支: 宠物打工动画已播放")
        else
            ugcprint("【CF_FWDRPC+ClientPlayPetWorkAnimation】错误: 无法获取GenericCharacterAnim.ExtendAnim标签")
        end
    end)
    if not bOk then
        ugcprint("【CF_FWDRPC+ClientPlayPetWorkAnimation】错误: " .. tostring(ErrorMessage))
    end
    ugcprint("【CF_FWDRPC+ClientPlayPetWorkAnimation】=== [播放宠物打工动画]完毕 ===")
end

--- 客户端：弹出等级不足或通用提示 UI，在短延迟后自动销毁
--- @param self UGCPlayerController_C 控制器实例
--- @param num number 提示类型，1 表示等级不足 UI，其他值表示通用提示 UI
function CF_FWDRPC.ClientDengjibuzou(self, num)
    ugcprint("【CF_FWDRPC+ClientDengjibuzou】=== 开始[等级不足提示] === self:", self, "HasAuthority:", self:HasAuthority())
    if self:HasAuthority() == true then
        ugcprint("【CF_FWDRPC+ClientDengjibuzou】分支: 服务端收到RPC，跳过客户端UI")
        return
    end
    local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
    local PetStateUIClass = nil
    if num == 1 then
        PetStateUIClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/dengjibuzou.dengjibuzou_C'))
    else
        PetStateUIClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/yi.yi_C'))
    end
    if not PetStateUIClass then
        ugcprint("【CF_FWDRPC+ClientDengjibuzou】错误: 无法加载UI类")
        return
    end
    local PetStateUI = UserWidget.NewWidgetObjectBP(PlayerController, PetStateUIClass)
    if not PetStateUI then
        ugcprint("【CF_FWDRPC+ClientDengjibuzou】错误: 无法创建UI实例")
        return
    end
    PetStateUI:AddToViewport(10001)
    local OBTimerDelegate = ObjectExtend.CreateDelegate(self, function()
        UGCWidgetManagerSystem.HideWidget(PetStateUI)
        UGCWidgetManagerSystem.DestroyWidget(PetStateUI)
    end)
    KismetSystemLibrary.K2_SetTimerDelegateForLua(OBTimerDelegate, self, 2, false)
    ugcprint("【CF_FWDRPC+ClientDengjibuzou】=== [等级不足提示]完毕 === ")
end

--- 客户端跳楼机附着失败时恢复玩家输入、移动和碰撞
--- @param Controller UGCPlayerController_C 玩家控制器
--- @param Pawn APawn 本地玩家 Pawn
--- @return boolean 是否恢复成功
local function RestoreDropTowerClientPawnAfterAttachFailure(Controller, Pawn)
    ugcprint("【CF_FWDRPC+RestoreDropTowerClientPawnAfterAttachFailure】=== 开始[恢复附着失败的本地玩家] ===")
    ugcprint(string.format("【CF_FWDRPC+RestoreDropTowerClientPawnAfterAttachFailure】数据: Controller=%s Pawn=%s", tostring(Controller), tostring(Pawn)))
    local restoreOk, restoreError = pcall(function() -- 恢复玩家状态的执行结果与错误信息
        Controller:ResetIgnoreLookInput()
        Controller:SetIgnoreMoveInput(false)
        Pawn:K2_DetachFromActor(1, 1, 1)
        if Pawn.CharacterMovement then
            ugcprint("【CF_FWDRPC+RestoreDropTowerClientPawnAfterAttachFailure】分支: 恢复本地Pawn移动组件")
            Pawn.CharacterMovement:SetMovementMode(1)
            Pawn.CharacterMovement.GravityScale = 1
            Pawn.CharacterMovement.bOrientRotationToMovement = false
            Pawn.CharacterMovement.bUseControllerDesiredRotation = true
            if Pawn.bUseControllerRotationYaw ~= nil then
                Pawn.bUseControllerRotationYaw = false
            end
        else
            ugcprint("【CF_FWDRPC+RestoreDropTowerClientPawnAfterAttachFailure】分支: 本地Pawn无CharacterMovement，跳过移动组件恢复")
        end
        Pawn:SetActorEnableCollision(true)
    end)
    if restoreOk then
        ugcprint("【CF_FWDRPC+RestoreDropTowerClientPawnAfterAttachFailure】分支: 玩家输入、移动和碰撞恢复成功")
        ugcprint("【CF_FWDRPC+RestoreDropTowerClientPawnAfterAttachFailure】=== [恢复附着失败的本地玩家]完毕：成功 ===")
    else
        ugcprint("【CF_FWDRPC+RestoreDropTowerClientPawnAfterAttachFailure】错误: " .. tostring(restoreError))
        ugcprint("【CF_FWDRPC+RestoreDropTowerClientPawnAfterAttachFailure】=== [恢复附着失败的本地玩家]完毕：失败 ===")
    end
    return restoreOk
end

--- 客户端跳楼机宠物附着失败时恢复宠物移动和碰撞
--- @param PetActor AActor 宠物 Actor
--- @return boolean 是否恢复成功
local function RestoreDropTowerClientPetAfterAttachFailure(PetActor)
    ugcprint("【CF_FWDRPC+RestoreDropTowerClientPetAfterAttachFailure】=== 开始[恢复附着失败的客户端宠物] ===")
    ugcprint("【CF_FWDRPC+RestoreDropTowerClientPetAfterAttachFailure】数据: PetActor=" .. tostring(PetActor))
    local restoreOk, restoreError = pcall(function() -- 恢复宠物状态的执行结果与错误信息
        PetActor:K2_DetachFromActor(1, 1, 1)
        if PetActor.CharacterMovement then
            ugcprint("【CF_FWDRPC+RestoreDropTowerClientPetAfterAttachFailure】分支: 恢复宠物CharacterMovement")
            PetActor.CharacterMovement:SetMovementMode(1)
            PetActor.CharacterMovement.GravityScale = 1
            PetActor.CharacterMovement.bOrientRotationToMovement = true
        else
            ugcprint("【CF_FWDRPC+RestoreDropTowerClientPetAfterAttachFailure】分支: 宠物无CharacterMovement，跳过移动组件恢复")
        end
        PetActor:SetActorEnableCollision(true)
    end)
    if restoreOk then
        ugcprint("【CF_FWDRPC+RestoreDropTowerClientPetAfterAttachFailure】分支: 宠物移动和碰撞恢复成功")
        ugcprint("【CF_FWDRPC+RestoreDropTowerClientPetAfterAttachFailure】=== [恢复附着失败的客户端宠物]完毕：成功 ===")
    else
        ugcprint("【CF_FWDRPC+RestoreDropTowerClientPetAfterAttachFailure】错误: " .. tostring(restoreError))
        ugcprint("【CF_FWDRPC+RestoreDropTowerClientPetAfterAttachFailure】=== [恢复附着失败的客户端宠物]完毕：失败 ===")
    end
    return restoreOk
end

--- 客户端将本地玩家显式附着到跳楼机，补偿本地玩家未及时应用自动附着复制的情况
--- @param self UGCPlayerController_C 玩家控制器
--- @param DropTowerActor AActor 跳楼机 Actor
--- @param seatIndex number 座椅序号
--- @param worldX number 座椅世界坐标 X
--- @param worldY number 座椅世界坐标 Y
--- @param worldZ number 座椅世界坐标 Z
--- @param pitch number 座椅世界旋转 Pitch
--- @param yaw number 座椅世界旋转 Yaw
--- @param roll number 座椅世界旋转 Roll
--- @return nil 无返回值
function CF_FWDRPC.ClientAttachDropTowerPawn(self, DropTowerActor, seatIndex, worldX, worldY, worldZ, pitch, yaw, roll)
    ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】=== 开始[客户端附着玩家到跳楼机] ===")
    ugcprint(string.format("【CF_FWDRPC+ClientAttachDropTowerPawn】数据: self=%s HasAuthority=%s DropTowerActor=%s seatIndex=%s WorldLoc=(%s,%s,%s) WorldRot=(%s,%s,%s)",
        tostring(self), tostring(self and self:HasAuthority()), tostring(DropTowerActor), tostring(seatIndex),
        tostring(worldX), tostring(worldY), tostring(worldZ), tostring(pitch), tostring(yaw), tostring(roll)))
    if self:HasAuthority() then
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】分支: 服务端不执行客户端本地附着")
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】=== [客户端附着玩家到跳楼机]完毕：失败-非客户端 ===")
        return nil
    else
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】分支: 客户端执行本地玩家附着")
    end
    if not DropTowerActor or not seatIndex or worldX == nil or worldY == nil or worldZ == nil then
        ugcprint(string.format("【CF_FWDRPC+ClientAttachDropTowerPawn】错误: 参数不足 DropTowerActor=%s seatIndex=%s worldX=%s worldY=%s worldZ=%s",
            tostring(DropTowerActor), tostring(seatIndex), tostring(worldX), tostring(worldY), tostring(worldZ)))
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】=== [客户端附着玩家到跳楼机]完毕：失败-参数不足 ===")
        return nil
    else
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】分支: 参数有效，继续获取本地Pawn")
    end

    local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(self) -- 当前客户端需要附着到跳楼机的本地玩家 Pawn
    if not Pawn then
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】错误: 本地Pawn为空")
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】=== [客户端附着玩家到跳楼机]完毕：失败-Pawn为空 ===")
        return nil
    else
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】分支: 本地Pawn有效 Pawn=" .. tostring(Pawn))
    end

    local worldLoc = { X = worldX, Y = worldY, Z = worldZ } -- 服务端下发的座椅世界坐标
    local worldRot = { Pitch = pitch or 0, Yaw = yaw or 0, Roll = roll or 0 } -- 服务端下发的座椅世界旋转
    local attachOk, attachError = pcall(function() -- 客户端本地附着执行结果与错误信息
        self:ResetIgnoreLookInput()
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】分支: 已重置本地视角输入锁定栈，保持视角输入开启")
        self:SetIgnoreMoveInput(true)
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】分支: 禁用本地玩家移动输入")
        if Pawn.CharacterMovement then
            ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】分支: 禁用本地Pawn移动组件")
            Pawn.CharacterMovement:SetMovementMode(0)
            Pawn.CharacterMovement.GravityScale = 0
            Pawn.CharacterMovement.bOrientRotationToMovement = false
        else
            ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】分支: 本地Pawn无CharacterMovement，跳过移动组件设置")
        end
        Pawn:SetActorEnableCollision(false)
        Pawn:K2_DetachFromActor(1, 1, 1)
        Pawn:K2_SetActorLocation(worldLoc, false, nil, true)
        Pawn:K2_SetActorRotation(worldRot, true)
        Pawn:K2_AttachToActor(DropTowerActor, nil, 1, 1, 1, true)
    end)
    if not attachOk then
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】错误: " .. tostring(attachError))
        RestoreDropTowerClientPawnAfterAttachFailure(self, Pawn)
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】=== [客户端附着玩家到跳楼机]完毕：失败-pcall异常 ===")
        return nil
    else
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】分支: 客户端本地附着调用完成")
    end

    local parentQueryOk, attachParentOrError = pcall(function() -- 客户端附着父级回读结果与父级/错误信息
        return Pawn:GetAttachParentActor()
    end)
    if not parentQueryOk then
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】错误: 查询客户端附着父级失败 ErrorMessage=" .. tostring(attachParentOrError))
        RestoreDropTowerClientPawnAfterAttachFailure(self, Pawn)
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】=== [客户端附着玩家到跳楼机]完毕：失败-父级查询异常 ===")
    elseif attachParentOrError == DropTowerActor then
        DropTowerActor._ClientAttachedPawn = Pawn
        DropTowerActor._ClientAttachedSeatIndex = seatIndex
        DropTowerActor._ClientSeatSyncActive = true
        self._DropTowerActor = DropTowerActor
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】分支: 已启用客户端本地Pawn逐帧座位同步")
        ugcprint(string.format("【CF_FWDRPC+ClientAttachDropTowerPawn】分支: 客户端真实附着父级验证成功 AttachParent=%s seatIndex=%s", tostring(attachParentOrError), tostring(seatIndex)))
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】=== [客户端附着玩家到跳楼机]完毕：成功 ===")
    else
        ugcprint(string.format("【CF_FWDRPC+ClientAttachDropTowerPawn】错误: 客户端附着父级不一致 AttachParent=%s ExpectedParent=%s", tostring(attachParentOrError), tostring(DropTowerActor)))
        RestoreDropTowerClientPawnAfterAttachFailure(self, Pawn)
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPawn】=== [客户端附着玩家到跳楼机]完毕：失败-父级不一致 ===")
    end
    return nil
end

--- 客户端将宠物显式附着到跳楼机并启用逐帧座位同步
--- @param self UGCPlayerController_C 玩家控制器
--- @param DropTowerActor AActor 跳楼机 Actor
--- @param PetActor AActor 宠物 Actor
--- @param seatIndex number 宠物对应的玩家座椅序号
--- @param worldX number 宠物世界坐标 X
--- @param worldY number 宠物世界坐标 Y
--- @param worldZ number 宠物世界坐标 Z
--- @param pitch number 宠物世界旋转 Pitch
--- @param yaw number 宠物世界旋转 Yaw
--- @param roll number 宠物世界旋转 Roll
--- @return nil 无返回值
function CF_FWDRPC.ClientAttachDropTowerPet(self, DropTowerActor, PetActor, seatIndex, worldX, worldY, worldZ, pitch, yaw, roll)
    ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】=== 开始[客户端附着宠物到跳楼机] ===")
    ugcprint(string.format("【CF_FWDRPC+ClientAttachDropTowerPet】数据: self=%s HasAuthority=%s DropTowerActor=%s PetActor=%s seatIndex=%s WorldLoc=(%s,%s,%s) WorldRot=(%s,%s,%s)",
        tostring(self), tostring(self and self:HasAuthority()), tostring(DropTowerActor), tostring(PetActor), tostring(seatIndex),
        tostring(worldX), tostring(worldY), tostring(worldZ), tostring(pitch), tostring(yaw), tostring(roll)))
    if self:HasAuthority() then
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】分支: 服务端不执行客户端宠物附着")
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】=== [客户端附着宠物到跳楼机]完毕：失败-非客户端 ===")
        return nil
    else
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】分支: 客户端执行宠物附着")
    end
    if not DropTowerActor or not PetActor or not seatIndex or worldX == nil or worldY == nil or worldZ == nil then
        ugcprint(string.format("【CF_FWDRPC+ClientAttachDropTowerPet】错误: 参数不足 DropTowerActor=%s PetActor=%s seatIndex=%s worldX=%s worldY=%s worldZ=%s",
            tostring(DropTowerActor), tostring(PetActor), tostring(seatIndex), tostring(worldX), tostring(worldY), tostring(worldZ)))
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】=== [客户端附着宠物到跳楼机]完毕：失败-参数不足 ===")
        return nil
    else
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】分支: 参数有效，开始客户端宠物附着")
    end

    local petWorldLoc = { X = worldX, Y = worldY, Z = worldZ } -- 服务端下发的宠物世界坐标
    local petWorldRot = { Pitch = pitch or 0, Yaw = yaw or 0, Roll = roll or 0 } -- 服务端下发的宠物世界旋转
    local attachOk, attachError = pcall(function() -- 客户端宠物附着执行结果与错误信息
        PetActor:K2_DetachFromActor(1, 1, 1)
        PetActor:SetActorEnableCollision(false)
        if PetActor.CharacterMovement then
            ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】分支: 冻结客户端宠物CharacterMovement")
            PetActor.CharacterMovement:SetMovementMode(0)
            PetActor.CharacterMovement.GravityScale = 0
            PetActor.CharacterMovement.bOrientRotationToMovement = false
        else
            ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】分支: 宠物无CharacterMovement，跳过客户端移动组件冻结")
        end
        PetActor:K2_SetActorLocation(petWorldLoc, false, nil, true)
        PetActor:K2_SetActorRotation(petWorldRot, true)
        PetActor:K2_AttachToActor(DropTowerActor, nil, 1, 1, 1, true)
    end)
    if not attachOk then
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】错误: " .. tostring(attachError))
        RestoreDropTowerClientPetAfterAttachFailure(PetActor)
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】=== [客户端附着宠物到跳楼机]完毕：失败-pcall异常 ===")
        return nil
    else
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】分支: 客户端宠物附着调用完成")
    end

    local parentQueryOk, attachParentOrError = pcall(function() -- 客户端宠物附着父级回读结果与父级/错误信息
        return PetActor:GetAttachParentActor()
    end)
    if not parentQueryOk then
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】错误: 查询宠物附着父级失败 ErrorMessage=" .. tostring(attachParentOrError))
        RestoreDropTowerClientPetAfterAttachFailure(PetActor)
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】=== [客户端附着宠物到跳楼机]完毕：失败-父级查询异常 ===")
    elseif attachParentOrError == DropTowerActor then
        DropTowerActor._ClientAttachedPet = PetActor
        DropTowerActor._ClientPetBaseWorldLoc = petWorldLoc
        DropTowerActor._ClientPetWorldRot = petWorldRot
        DropTowerActor._ClientPetSeatSyncActive = true
        self._DropTowerActor = DropTowerActor
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】分支: 已启用客户端宠物逐帧座位同步")
        ugcprint(string.format("【CF_FWDRPC+ClientAttachDropTowerPet】分支: 客户端宠物真实附着父级验证成功 AttachParent=%s seatIndex=%s", tostring(attachParentOrError), tostring(seatIndex)))
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】=== [客户端附着宠物到跳楼机]完毕：成功 ===")
    else
        ugcprint(string.format("【CF_FWDRPC+ClientAttachDropTowerPet】错误: 宠物附着父级不一致 AttachParent=%s ExpectedParent=%s", tostring(attachParentOrError), tostring(DropTowerActor)))
        RestoreDropTowerClientPetAfterAttachFailure(PetActor)
        ugcprint("【CF_FWDRPC+ClientAttachDropTowerPet】=== [客户端附着宠物到跳楼机]完毕：失败-父级不一致 ===")
    end
    return nil
end

--- 客户端显式附着本地玩家到木马，并启用木马本地位置兜底同步。
function CF_FWDRPC.ClientAttachMumaPawn(self, MumaActor, HorseActor, worldX, worldY, worldZ, pitch, yaw, roll)
    if self:HasAuthority() or not MumaActor or not HorseActor then
        return nil
    end
    local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
    if not Pawn then
        return nil
    end
    local WorldLoc = { X = worldX, Y = worldY, Z = worldZ }
    local WorldRot = { Pitch = pitch or 0, Yaw = yaw or 0, Roll = roll or 0 }
    local ok, err = pcall(function()
        self:ResetIgnoreLookInput()
        self:SetIgnoreMoveInput(true)
        if Pawn.CharacterMovement then
            Pawn.CharacterMovement:SetMovementMode(0)
            Pawn.CharacterMovement.GravityScale = 0
            Pawn.CharacterMovement.bOrientRotationToMovement = false
        end
        MumaActor._ClientFacingOldValues = {
            UseTurniinPlace = Pawn.UseTurniinPlace,
            bShouldDisableFaceRotation = Pawn.bShouldDisableFaceRotation,
            SmoothRotateMeshYawSpeed = Pawn.SmoothRotateMeshYawSpeed,
            bIsSkipCheckMeshRotate = Pawn.bIsSkipCheckMeshRotate,
        }
        if Pawn.UseTurniinPlace ~= nil then Pawn.UseTurniinPlace = false end
        if Pawn.bShouldDisableFaceRotation ~= nil then Pawn.bShouldDisableFaceRotation = true end
        if Pawn.SmoothRotateMeshYawSpeed ~= nil then Pawn.SmoothRotateMeshYawSpeed = 0 end
        if Pawn.bIsSkipCheckMeshRotate ~= nil then Pawn.bIsSkipCheckMeshRotate = true end
        Pawn:SetActorEnableCollision(false)
        Pawn:SetReplicateMovement(false)
        Pawn:K2_DetachFromActor(1, 1, 1)
        Pawn:K2_SetActorLocation(WorldLoc, false, nil, true)
        Pawn:K2_SetActorRotation(WorldRot, true)
        Pawn:K2_AttachToActor(HorseActor, nil, 2, 2, 0, true)
        Pawn:K2_SetActorRelativeLocation({ X = 0, Y = 0, Z = 250 }, false, nil, true)
        Pawn:K2_SetActorRelativeRotation({ Pitch = 0, Yaw = -90, Roll = 0 }, false, nil, true)
    end)
    if ok then
        self._MumaActor = MumaActor
        MumaActor._ClientAttachedPawn = Pawn
        MumaActor._ClientAttachedHorse = HorseActor
    else
        ugcprint("[CF_FWDRPC+ClientAttachMumaPawn] 客户端附着失败: " .. tostring(err))
    end
    return nil
end

--- 客户端解除本地玩家与木马的附着并恢复移动。
function CF_FWDRPC.ClientDetachMumaPawn(self, worldX, worldY, worldZ)
    if self:HasAuthority() then
        return nil
    end
    local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(self)
    local MumaActor = self._MumaActor
    if Pawn then
        pcall(function()
            Pawn:K2_DetachFromActor(1, 1, 1)
            Pawn:SetReplicateMovement(true)
            Pawn:SetActorEnableCollision(true)
            if Pawn.CharacterMovement then
                Pawn.CharacterMovement:SetMovementMode(1)
                Pawn.CharacterMovement.GravityScale = 1
                Pawn.CharacterMovement.bOrientRotationToMovement = false
                Pawn.CharacterMovement.bUseControllerDesiredRotation = true
                if Pawn.bUseControllerRotationYaw ~= nil then
                    Pawn.bUseControllerRotationYaw = false
                end
            end
            local old = MumaActor and MumaActor._ClientFacingOldValues
            if old then
                if old.UseTurniinPlace ~= nil then Pawn.UseTurniinPlace = old.UseTurniinPlace end
                if old.bShouldDisableFaceRotation ~= nil then Pawn.bShouldDisableFaceRotation = old.bShouldDisableFaceRotation end
                if old.SmoothRotateMeshYawSpeed ~= nil then Pawn.SmoothRotateMeshYawSpeed = old.SmoothRotateMeshYawSpeed end
                if old.bIsSkipCheckMeshRotate ~= nil then Pawn.bIsSkipCheckMeshRotate = old.bIsSkipCheckMeshRotate end
            end
            Pawn:K2_SetActorLocation({ X = worldX, Y = worldY, Z = worldZ }, false, nil, true)
        end)
    end
    self:SetIgnoreMoveInput(false)
    self:ResetIgnoreLookInput()
    if MumaActor then
        MumaActor._ClientAttachedPawn = nil
        MumaActor._ClientAttachedHorse = nil
        MumaActor._ClientFacingOldValues = nil
    end
    self._MumaActor = nil
    return nil
end

--- 客户端解除本地玩家与跳楼机的附着并恢复移动
--- @param self UGCPlayerController_C 玩家控制器
--- @param worldX number 下车世界坐标 X
--- @param worldY number 下车世界坐标 Y
--- @param worldZ number 下车世界坐标 Z
--- @return nil 无返回值
function CF_FWDRPC.ClientDetachDropTowerPawn(self, worldX, worldY, worldZ)
    ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】=== 开始[客户端解除跳楼机附着] ===")
    ugcprint(string.format("【CF_FWDRPC+ClientDetachDropTowerPawn】数据: self=%s HasAuthority=%s DismountLoc=(%s,%s,%s)",
        tostring(self), tostring(self and self:HasAuthority()), tostring(worldX), tostring(worldY), tostring(worldZ)))
    if self:HasAuthority() then
        ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】分支: 服务端不执行客户端本地分离")
        ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】=== [客户端解除跳楼机附着]完毕：失败-非客户端 ===")
        return nil
    else
        ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】分支: 客户端执行本地玩家分离")
    end
    if worldX == nil or worldY == nil or worldZ == nil then
        ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】错误: 下车坐标参数不足")
        ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】=== [客户端解除跳楼机附着]完毕：失败-参数不足 ===")
        return nil
    else
        ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】分支: 下车坐标有效，继续获取本地Pawn")
    end

    local Pawn = UGCGameSystem.GetPlayerPawnByPlayerController(self) -- 当前客户端需要解除附着的本地玩家 Pawn
    if not Pawn then
        ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】错误: 本地Pawn为空")
        ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】=== [客户端解除跳楼机附着]完毕：失败-Pawn为空 ===")
        return nil
    else
        ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】分支: 本地Pawn有效 Pawn=" .. tostring(Pawn))
    end

    local dismountLoc = { X = worldX, Y = worldY, Z = worldZ } -- 服务端下发的下车世界坐标
    local detachOk, detachError = pcall(function() -- 客户端本地分离执行结果与错误信息
        local DropTowerActor = self._DropTowerActor -- 当前客户端缓存的跳楼机 Actor
        if DropTowerActor then
            ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】分支: 清理客户端本地Pawn逐帧座位同步状态")
            local ClientPetActor = DropTowerActor._ClientAttachedPet -- 当前客户端缓存的跳楼机宠物 Actor
            if ClientPetActor then
                ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】分支: 分离并恢复客户端宠物")
                ClientPetActor:K2_DetachFromActor(1, 1, 1)
                if ClientPetActor.CharacterMovement then
                    ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】分支: 恢复客户端宠物CharacterMovement")
                    ClientPetActor.CharacterMovement:SetMovementMode(1)
                    ClientPetActor.CharacterMovement.GravityScale = 1
                    ClientPetActor.CharacterMovement.bOrientRotationToMovement = true
                else
                    ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】分支: 宠物无CharacterMovement，跳过客户端移动组件恢复")
                end
                ClientPetActor:SetActorEnableCollision(true)
                ClientPetActor:K2_SetActorLocation(dismountLoc, false, nil, false)
            else
                ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】分支: 无客户端宠物缓存，跳过宠物分离")
            end
            DropTowerActor._ClientSeatSyncActive = false
            DropTowerActor._ClientAttachedPawn = nil
            DropTowerActor._ClientAttachedSeatIndex = nil
            DropTowerActor._ClientPetSeatSyncActive = false
            DropTowerActor._ClientAttachedPet = nil
            DropTowerActor._ClientPetBaseWorldLoc = nil
            DropTowerActor._ClientPetWorldRot = nil
            self._DropTowerActor = nil
        else
            ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】分支: 无客户端跳楼机缓存，跳过座位同步状态清理")
        end
        self:ResetIgnoreLookInput()
        self:SetIgnoreMoveInput(false)
        Pawn:K2_DetachFromActor(1, 1, 1)
        if Pawn.CharacterMovement then
            ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】分支: 恢复本地Pawn移动组件")
            Pawn.CharacterMovement:SetMovementMode(1)
            Pawn.CharacterMovement.GravityScale = 1
            Pawn.CharacterMovement.bOrientRotationToMovement = false
            Pawn.CharacterMovement.bUseControllerDesiredRotation = true
            if Pawn.bUseControllerRotationYaw ~= nil then
                Pawn.bUseControllerRotationYaw = false
            end
        else
            ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】分支: 本地Pawn无CharacterMovement，跳过移动组件恢复")
        end
        Pawn:SetActorEnableCollision(true)
        Pawn:K2_SetActorLocation(dismountLoc, false, nil, false)
    end)
    if detachOk then
        ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】分支: 客户端本地分离和移动恢复成功")
        ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】=== [客户端解除跳楼机附着]完毕：成功 ===")
    else
        ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】错误: " .. tostring(detachError))
        ugcprint("【CF_FWDRPC+ClientDetachDropTowerPawn】=== [客户端解除跳楼机附着]完毕：失败-pcall异常 ===")
    end
    return nil
end
--- 客户端：显示宠物打工收益提示UI（在主界面OpenShop的TipsUI中展示）
--- 触发方式：WorkGold完成计算后通过KHDRPC在服务端调用此RPC
--- @param self UGCPlayerController_C 控制器实例
--- @param petName string 宠物名称
--- @param finalGold number 获得金币数
--- @param finalExp number 获得经验数
function CF_FWDRPC.ClientNotifyWorkReward(self, petName, finalGold, finalExp)
    if self:HasAuthority() then
        ugcprint("【CF_FWDRPC+ClientNotifyWorkReward】分支: 当前为服务端，禁止执行客户端收益提示和新手引导UI")
        return
    end
    local tutorialOk, tutorialError = pcall(function() -- 打工收益到账后的新手引导完成处理保护
        return NewPlayerTutorial.OnWorkRewardClaimed(self, finalGold, finalExp)
    end)
    ugcprint("【CF_FWDRPC+ClientNotifyWorkReward】数据: tutorialOk=" .. tostring(tutorialOk) .. ", tutorialResult=" .. tostring(tutorialError))
    if not tutorialOk then
        ugcprint("【CF_FWDRPC+ClientNotifyWorkReward】错误: 处理新手引导完成状态失败，error=" .. tostring(tutorialError))
    end
    ugcprint("【CF_FWDRPC+ClientNotifyWorkReward】petName=" .. tostring(petName) .. ", gold=" .. tostring(finalGold) .. ", exp=" .. tostring(finalExp))
    -- 直接创建 TipsUI 显示打工收益，不依赖 OpenShop
    local message = "【" .. tostring(petName) .. "】完成一次打工，获得" .. tostring(finalGold) .. "金币，" .. tostring(finalExp) .. "经验"
    local ok, tipsUI = pcall(function()
        local TipsUIClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/TipsUI.TipsUI_C'))
        if not TipsUIClass then ugcprint("【CF_FWDRPC+ClientNotifyWorkReward】错误: TipsUIClass 加载失败") return nil end
        local ui = UserWidget.NewWidgetObjectBP(self, TipsUIClass)
        if not ui then ugcprint("【CF_FWDRPC+ClientNotifyWorkReward】错误: 创建 TipsUI 控件失败") return nil end
        local rewardUiZOrder = 2000 -- 收益提示高于仓库UI当前使用的1000层级
        ui:AddToViewport(rewardUiZOrder)
        local slotOk, slotError = pcall(function() -- 收益提示挂载到高于仓库的UI槽位保护
            UGCWidgetManagerSystem.AddToSlot(ui, "UI.UISlot.MainUISlot_Low", 2)
        end)
        ugcprint("【CF_FWDRPC+ClientNotifyWorkReward】数据: RewardUIZOrder=" .. tostring(rewardUiZOrder) .. ", SlotOk=" .. tostring(slotOk) .. ", SlotError=" .. tostring(slotError))
        -- 延迟一帧等布局完成后设置位置（屏幕上方三分之一处居中）
        UGCGameSystem.SetTimer(ui, function()
            if not UE.IsValid(ui) then return end
            local viewportSize = WidgetLayoutLibrary.GetViewportSize(ui)
            local posX = (viewportSize and viewportSize.X or 1920) * 0.1
            local posY = (viewportSize and viewportSize.Y or 1080) * 0.067
            ugcprint("【CF_FWDRPC+ClientNotifyWorkReward】数据: posX=" .. tostring(posX) .. ", posY=" .. tostring(posY))    
            ui:SetRenderTranslation({ X = posX, Y = posY })
        end, 0.05, false)
        return ui
    end)
    if ok and tipsUI then
        tipsUI:Show(message, 2.0, nil)
        ugcprint("【CF_FWDRPC+ClientNotifyWorkReward】=== [显示收益提示]完毕 === ")
    else
        ugcprint("【CF_FWDRPC+ClientNotifyWorkReward】错误: TipsUI 创建/显示失败")
    end
end

local _functionList = nil
function CF_FWDRPC.GetFunctionNames()
    if not _functionList then
        _functionList = {}
        for k, v in pairs(CF_FWDRPC) do
            if type(v) == "function" and k ~= "GetFunctionNames" then
                table.insert(_functionList, k)
            end
        end
    end
    return _functionList
end

setmetatable(CF_FWDRPC, {
    __call = function(t, funcName, ...)
        local fn = t[funcName]
        if fn then
            fn(...)
        else
            ugcprint("[CF_FWDRPC] 未知函数: " .. tostring(funcName))
        end
    end
})

return CF_FWDRPC
