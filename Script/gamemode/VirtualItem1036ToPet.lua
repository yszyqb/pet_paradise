-- 监听玩家获得虚拟物品ID=1036，自动从仓鼠宠物池(CSCWD)随机抽取一只未拥有的宠物赠送给玩家
-- 添加宠物逻辑参照商店购买宠物蛋(ServerRPC_BuyPetFromPool)
-- 到账队列只存在内存：读档完成前只入队，读档完整成功后（登录完成点或在线已就绪当场）立即发放。
-- 历史漏领自动补发：登录读档完成后若检测到签到累计天数 DayNum >= 7 且玩家尚未拥有任何仓鼠池(CSCWD)宠物，自动补发 1 只。
local VirtualItem1036ToPet = {
    -- 可配置参数，参数将显示在Action配置面板
    PlayerKey = 0,
}

local ITEM_ID = 1036
local PET_POOL_TABLE_NAME = "CSCWD"
local GAMEPART_NAME = "VirtualItemManager"

--- 获取 GamePart 加载完成消息索引（延迟取值，避免模块加载期消息表尚未就绪）。
--- @return string|nil 消息索引
local function GetGamePartLoadedMessage()
    if UGCGenericMessageSystem == nil or UGCGenericMessageSystem.Messages == nil then
        return nil
    end
    local GamePartMessages = UGCGenericMessageSystem.Messages.UGC
    if GamePartMessages == nil or GamePartMessages.GamePart == nil then
        return nil
    end
    return GamePartMessages.GamePart.GamePartLoadedForPlayer
end

--- 获取虚拟物品管理器实例
--- @return VirtualItemManager|nil 已加载的管理器，未加载时返回 nil
local function GetVirtualItemManager()
    if UGCGamePartSystem == nil then
        return nil
    end
    local ok, manager = pcall(function()
        return UGCGamePartSystem.GetGamePartGlobalActor(GAMEPART_NAME)
    end)
    if not ok then
        return nil
    end
    return manager
end

--- 收集玩家已拥有的宠物唯一键（路径优先，旧版本运行时ID兼容）。
--- 来源：PetDataStrct.Path、PetDataArr.PetPath、WarehouseData.PetActor.PetPath 以及本模块成功缓存。
--- 参照 CF_KHDRPC.lua:1776-1813 的 BuildOwnedPetKeys。
--- @param PlayerController UGCPlayerController_C 玩家控制器
--- @return table<string, boolean> 已拥有唯一键集合
local function BuildOwnedPetKeys(PlayerController)
    local ownedPetKeys = {}

    local function AddPathKey(petPath)
        if petPath and petPath ~= "" then
            ownedPetKeys["path:" .. tostring(petPath)] = true
        end
    end

    local ownedPetIds = PlayerController._ownedPetIds
    if ownedPetIds then
        for _, ownedId in ipairs(ownedPetIds) do
            ownedPetKeys["id:" .. tostring(ownedId)] = true
        end
    end

    local grantedKeys = PlayerController._Pet1036GrantedKeys
    if grantedKeys then
        for key in pairs(grantedKeys) do
            ownedPetKeys[key] = true
        end
    end

    local PetDataStrct = PlayerController.PetDataStrct
    if PetDataStrct then
        for index = 1, #PetDataStrct do
            local petData = PetDataStrct[index]
            AddPathKey(petData and petData.Path)
        end
    end

    local PetDataArr = PlayerController.PetDataArr
    if PetDataArr then
        for index = 1, #PetDataArr do
            local petActor = PetDataArr[index]
            AddPathKey(petActor and petActor.PetPath)
        end
    end

    local WarehouseData = PlayerController.WarehouseData
    if WarehouseData then
        for _, warehouseData in ipairs(WarehouseData) do
            local petActor = warehouseData and warehouseData.PetActor
            AddPathKey(petActor and petActor.PetPath)
        end
    end

    return ownedPetKeys
end

--- 虚拟物品到账回调：只接受当前控制器的成功回执，把1036正整数数量累加到内存待处理队列。
--- 绑定对象固定为 PlayerController（Add 的第二参数），因此 self 即当前控制器。
--- @param PlayerController UGCPlayerController_C 当前玩家控制器
--- @param Result VirtualItemAddItemResult 添加结果
local function HandleAddItemResult(PlayerController, Result)
    if PlayerController == nil or PlayerController._Pet1036Sealed == true then
        return
    end
    if Result == nil or Result.bSucceeded ~= true then
        return
    end

    local itemCount = Result.ItemList and Result.ItemList[ITEM_ID] or 0
    if type(itemCount) ~= "number" or itemCount <= 0 or itemCount % 1 ~= 0 then
        return
    end

    local currentPlayerKey = UGCGameSystem.GetPlayerKeyByPlayerController(PlayerController)
    if currentPlayerKey == nil or currentPlayerKey == 0 then
        currentPlayerKey = PlayerController.PlayerKey
    end
    if currentPlayerKey == nil or currentPlayerKey == 0 or Result.PlayerKey ~= currentPlayerKey then
        return
    end

    PlayerController._Pet1036PendingCount = (PlayerController._Pet1036PendingCount or 0) + itemCount
    ugcprint("【VirtualItem1036ToPet+HandleAddItemResult】数据: 1036到账入队, Add=" .. tostring(itemCount)
        .. ", Pending=" .. tostring(PlayerController._Pet1036PendingCount))

    -- 玩家已处于读档完成且宠物存档就绪状态时，当场触发一次发放，避免在线签到第 7 天卡在内存队列。
    local archiveReady = (PlayerController._PlayerArchiveLoaded == true)
        and (PlayerController._ArchiveExitStarted ~= true)
        and (PlayerController._Pet1036Sealed ~= true)
        and (PlayerController._Pet1036Flushing ~= true)
        and (PlayerController.IsPetArchiveReady ~= nil)
        and (PlayerController:IsPetArchiveReady() == true)
    if archiveReady then
        local flushOk, flushError = pcall(function()
            VirtualItem1036ToPet:FlushPending(PlayerController)
        end)
        if not flushOk then
            ugcprint("【VirtualItem1036ToPet+HandleAddItemResult】错误: 在线即时发放异常, Error=" .. tostring(flushError))
        end
    end
end

--- 服务端绑定当前控制器：先监听 GamePart 加载消息，再立即尝试现管理器。
--- 同一控制器重复调用幂等，只保留一份委托与一份监听。
--- @param PlayerController UGCPlayerController_C 玩家控制器
--- @return boolean 是否处于已绑定状态
function VirtualItem1036ToPet:Bind(PlayerController)
    if PlayerController == nil then
        return false
    end
    if UGCGameSystem.IsServer() ~= true then
        return false
    end
    if PlayerController._Pet1036Sealed == true then
        return false
    end

    if PlayerController._Pet1036Bound == true then
        self:TryAttachManager(PlayerController)
        return true
    end
    PlayerController._Pet1036Bound = true

    local message = GetGamePartLoadedMessage()
    if message ~= nil then
        local listenOk, listenError = pcall(function()
            UGCGenericMessageSystem.ListenGlobalMessage(
                PlayerController,
                message,
                PlayerController,
                function(GamePart, LoadedController)
                    -- 封口后迟到的 GamePart 回调一律不处理
                    if PlayerController._Pet1036Sealed == true then
                        return
                    end
                    if GamePart ~= GAMEPART_NAME then
                        return
                    end
                    if LoadedController ~= nil and LoadedController ~= PlayerController then
                        return
                    end
                    VirtualItem1036ToPet:TryAttachManager(PlayerController)
                end
            )
        end)
        if not listenOk then
            ugcprint("【VirtualItem1036ToPet+Bind】错误: 监听GamePart加载消息失败, Error=" .. tostring(listenError))
        end
    else
        ugcprint("【VirtualItem1036ToPet+Bind】警告: 未取得GamePart加载消息索引，仅尝试当前管理器")
    end

    self:TryAttachManager(PlayerController)
    return true
end

--- 尝试把到账委托挂到已存在的管理器上；同一控制器只挂一次。
--- @param PlayerController UGCPlayerController_C 玩家控制器
--- @return boolean 是否已挂上
function VirtualItem1036ToPet:TryAttachManager(PlayerController)
    if PlayerController == nil or PlayerController._Pet1036Sealed == true then
        return false
    end
    if PlayerController._Pet1036ManagerBound == true then
        return true
    end

    local manager = GetVirtualItemManager()
    if manager == nil then
        return false
    end

    local attachOk, attachError = pcall(function()
        manager.AddItemResultDelegate:Add(HandleAddItemResult, PlayerController)
    end)
    if not attachOk then
        ugcprint("【VirtualItem1036ToPet+TryAttachManager】错误: 绑定到账委托失败, Error=" .. tostring(attachError))
        return false
    end

    PlayerController._Pet1036Manager = manager
    PlayerController._Pet1036ManagerBound = true
    ugcprint("【VirtualItem1036ToPet+TryAttachManager】数据: 已绑定虚拟物品到账委托")
    return true
end

--- 服务端解绑当前控制器：先封口，再移除到账委托与消息监听，记录未处理数量并清空内存状态。
--- @param PlayerController UGCPlayerController_C 玩家控制器
--- @return nil 无返回值
function VirtualItem1036ToPet:Unbind(PlayerController)
    if PlayerController == nil then
        return
    end

    -- 先封口：之后迟到的到账/加载回调一律不处理
    PlayerController._Pet1036Sealed = true

    local manager = PlayerController._Pet1036Manager
    if manager ~= nil and PlayerController._Pet1036ManagerBound == true then
        local removeOk, removeError = pcall(function()
            manager.AddItemResultDelegate:Remove(HandleAddItemResult, PlayerController)
        end)
        if not removeOk then
            ugcprint("【VirtualItem1036ToPet+Unbind】错误: 解绑到账委托失败, Error=" .. tostring(removeError))
        end
    end

    local message = GetGamePartLoadedMessage()
    if message ~= nil then
        local unlistenOk, unlistenError = pcall(function()
            UGCGenericMessageSystem.UnListenMessage(PlayerController, message)
        end)
        if not unlistenOk then
            ugcprint("【VirtualItem1036ToPet+Unbind】错误: 解除GamePart加载监听失败, Error=" .. tostring(unlistenError))
        end
    end

    local unprocessedCount = PlayerController._Pet1036PendingCount or 0
    local failedCount = PlayerController._Pet1036FailedCount or 0
    if unprocessedCount > 0 or failedCount > 0 then
        ugcprint("【VirtualItem1036ToPet+Unbind】数据: 未处理1036数量=" .. tostring(unprocessedCount)
            .. ", 已记录失败数量=" .. tostring(failedCount))
    end

    PlayerController._Pet1036PendingCount = 0
    PlayerController._Pet1036FailedCount = 0
    PlayerController._Pet1036GrantedKeys = nil
    PlayerController._Pet1036Manager = nil
    PlayerController._Pet1036ManagerBound = false
    PlayerController._Pet1036Bound = false
    PlayerController._Pet1036Flushing = false
    PlayerController._SignIn1036HamsterChecked = nil
end

--- 触发器激活时执行：解析 PlayerKey 后走统一 Bind。
--- @param ... any 可变参数
--- @return boolean 是否绑定成功
function VirtualItem1036ToPet:Execute(...)
    local PlayerController = UGCGameSystem.GetPlayerControllerByPlayerKey(self.PlayerKey)
    if not PlayerController then
        ugcprint("【VirtualItem1036ToPet+Execute】错误: 无法获取PlayerController")
        return false
    end
    return self:Bind(PlayerController)
end

--- 读档完整成功后按到账数量发放：逐只抽取并生成，失败立即停止并记入内存失败记录。
--- 要求服务端、未退出、_PlayerArchiveLoaded==true 且 IsPetArchiveReady()==true；防重入。
--- @param PlayerController UGCPlayerController_C 玩家控制器
--- @return boolean 是否已处理完当前待处理数量
function VirtualItem1036ToPet:FlushPending(PlayerController)
    if PlayerController == nil then
        return false
    end
    if UGCGameSystem.IsServer() ~= true then
        return false
    end
    if PlayerController._ArchiveExitStarted == true then
        return false
    end
    if PlayerController._Pet1036Sealed == true then
        return false
    end
    if PlayerController._PlayerArchiveLoaded ~= true then
        return false
    end
    if not (PlayerController.IsPetArchiveReady and PlayerController:IsPetArchiveReady()) then
        return false
    end
    if PlayerController._Pet1036Flushing == true then
        return false
    end

    local pendingCount = PlayerController._Pet1036PendingCount or 0
    if pendingCount <= 0 then
        return true
    end

    PlayerController._Pet1036Flushing = true
    local givenCount = 0
    local flushOk, flushError = pcall(function()
        while (PlayerController._Pet1036PendingCount or 0) > 0 do
            if PlayerController._Pet1036Sealed == true or PlayerController._ArchiveExitStarted == true then
                break
            end
            local grantOk, grantResult = pcall(function()
                return VirtualItem1036ToPet:GivePetFromCSCWDPool(PlayerController)
            end)
            if grantOk and grantResult == true then
                PlayerController._Pet1036PendingCount = PlayerController._Pet1036PendingCount - 1
                givenCount = givenCount + 1
            else
                -- 失败不再自动重试：数量移入内存失败记录，等待下一次显式读档/动作入口
                PlayerController._Pet1036PendingCount = PlayerController._Pet1036PendingCount - 1
                PlayerController._Pet1036FailedCount = (PlayerController._Pet1036FailedCount or 0) + 1
                ugcprint("【VirtualItem1036ToPet+FlushPending】错误: 赠送失败，保留失败记录不自动重试, Ok="
                    .. tostring(grantOk) .. ", Result=" .. tostring(grantResult))
                break
            end
        end
    end)
    PlayerController._Pet1036Flushing = false

    if not flushOk then
        ugcprint("【VirtualItem1036ToPet+FlushPending】错误: 发放过程异常, Error=" .. tostring(flushError))
    end
    ugcprint("【VirtualItem1036ToPet+FlushPending】数据: 发放完成, Given=" .. tostring(givenCount)
        .. ", Pending=" .. tostring(PlayerController._Pet1036PendingCount or 0)
        .. ", Failed=" .. tostring(PlayerController._Pet1036FailedCount or 0))
    return (PlayerController._Pet1036PendingCount or 0) <= 0
end

--- 从CSCWD仓鼠宠物池随机抽取一只未拥有的宠物，生成宠物Actor并通知客户端
--- 逻辑参照 UGCPlayerController:ServerRPC_BuyPetFromPool
--- @param PlayerController UGCPlayerController_C 玩家控制器
--- @return boolean 是否成功生成并记录
function VirtualItem1036ToPet:GivePetFromCSCWDPool(PlayerController)
    if PlayerController == nil then
        ugcprint("【VirtualItem1036ToPet+GivePetFromCSCWDPool】错误: PlayerController为空")
        return false
    end
    if PlayerController._Pet1036Sealed == true then
        return false
    end

    local PlayerState = UGCGameSystem.GetPlayerStateByPlayerController(PlayerController)
    if not PlayerState then
        ugcprint("【VirtualItem1036ToPet+GivePetFromCSCWDPool】错误: 无法获取PlayerState")
        return false
    end

    -- 构建CSCWD宠物池DataTable完整路径
    -- 表结构: UGCTemplateRowStruct_GJCWD (含 Name/Id/Texture/ModelName/PetPath)
    local petPoolTablePath = UGCGameSystem.GetUGCResourcesFullPath(
        'Asset/Data/Table/Customized/PetPool/' .. PET_POOL_TABLE_NAME .. '.' .. PET_POOL_TABLE_NAME)
    local rowCount = UGCGameSystem.GetTableCount(petPoolTablePath) or 0
    if rowCount <= 0 then
        ugcprint("【VirtualItem1036ToPet+GivePetFromCSCWDPool】错误: CSCWD宠物池为空或无法读取")
        return false
    end

    PlayerController._ownedPetIds = PlayerController._ownedPetIds or {}
    local ownedPetKeys = BuildOwnedPetKeys(PlayerController)

    -- 遍历宠物池所有行，筛选出未拥有的宠物（路径优先、ID兼容）
    local availablePets = {}
    for i = 1, rowCount do
        local rowData = UGCGameSystem.GetTableDataByRowName(petPoolTablePath, i)
        if rowData and rowData.Id then
            local petPathKey = rowData.PetPath and ("path:" .. tostring(rowData.PetPath)) or nil
            local petIdKey = "id:" .. tostring(rowData.Id)
            local bOwned = (petPathKey ~= nil and ownedPetKeys[petPathKey] == true) or ownedPetKeys[petIdKey] == true
            if not bOwned then
                table.insert(availablePets, rowData)
            end
        else
            ugcprint("【VirtualItem1036ToPet+GivePetFromCSCWDPool】警告: 第" ..
                tostring(i) .. "行数据为空或缺少Id字段")
        end
    end

    if #availablePets <= 0 then
        ugcprint("【VirtualItem1036ToPet+GivePetFromCSCWDPool】错误: CSCWD宠物池已全部拥有")
        return false
    end

    -- 从可用列表中随机选取一个（参照ServerRPC_BuyPetFromPool使用服务端时间种子）
    math.randomseed(UGCGameSystem.GetServerTimeSec())
    local selectedPet = availablePets[math.random(1, #availablePets)]

    local petPath = selectedPet.PetPath or ""
    local iconTexture = selectedPet.Texture or ""
    local petName = selectedPet.Name or ""
    local modelName = selectedPet.ModelName or ""
    -- CSCWD暂未配置魅力值（参照ServerRPC_BuyPetFromPool中CSCWD的处理方式）
    local charmValue = 0

    -- 生成宠物Actor：只有返回有效 Actor 才认为成功
    local spawnOk, spawnedPetActor = pcall(function()
        return PlayerState:SpawnPet(petPath, { X = 0, Y = 0, Z = 0 }, { X = 1.0, Y = 1.0, Z = 1.0 },
            petName, iconTexture, charmValue, modelName)
    end)
    if not spawnOk then
        ugcprint("【VirtualItem1036ToPet+GivePetFromCSCWDPool】错误: 生成宠物异常, Error=" .. tostring(spawnedPetActor))
        return false
    end
    if not spawnedPetActor then
        ugcprint("【VirtualItem1036ToPet+GivePetFromCSCWDPool】错误: 宠物生成失败, PetPath=" .. tostring(petPath))
        return false
    end

    -- 有效 Actor 后才记录成功缓存，防止重复赠送
    local grantedKeys = PlayerController._Pet1036GrantedKeys or {}
    PlayerController._Pet1036GrantedKeys = grantedKeys
    if petPath ~= "" then
        grantedKeys["path:" .. tostring(petPath)] = true
    end
    grantedKeys["id:" .. tostring(selectedPet.Id)] = true
    table.insert(PlayerController._ownedPetIds, selectedPet.Id)

    -- 通知客户端打开抽取UI；通知异常不得重发宠物
    if modelName and modelName ~= "" then
        local notifyOk, notifyError = pcall(function()
            UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController,
                "FWDRPC_Call", "ClientOpenChongWuChouQu", modelName, petName, false)
        end)
        if not notifyOk then
            ugcprint("【VirtualItem1036ToPet+GivePetFromCSCWDPool】错误: 客户端孵化通知失败(宠物已生成，不重发), Error="
                .. tostring(notifyError))
        end
    else
        ugcprint("【VirtualItem1036ToPet+GivePetFromCSCWDPool】警告: 宠物缺少ModelName，跳过客户端孵化通知")
    end

    return true
end

--- 从玩家整档表提取最大累计签到天数（兼容数字键 1 与 JSON 字符串键 "1"）。
--- @param ArchiveData table|nil 玩家归一化存档表
--- @return number maxDayNum 最大累计签到天数（无有效签到记录时返回 0）
local function ExtractSignInMaxDayNum(ArchiveData)
    if type(ArchiveData) ~= "table" then
        return 0
    end
    local signInEvent = ArchiveData.SignInEvent
    if type(signInEvent) ~= "table" then
        return 0
    end

    local maxDayNum = 0
    for _, eventEntry in pairs(signInEvent) do
        if type(eventEntry) == "table" then
            local dayNum = math.floor(tonumber(eventEntry.DayNum) or 0)
            if dayNum > maxDayNum then
                maxDayNum = dayNum
            end
        end
    end
    return maxDayNum
end

--- 判断玩家是否已拥有 CSCWD 仓鼠池中的任意一只宠物，同时返回配置表行数。
--- @param PlayerController UGCPlayerController_C 玩家控制器
--- @return boolean hasHamster 是否已拥有至少一只仓鼠池宠物
--- @return number rowCount CSCWD 宠物池有效配置行数
local function HasAnyCSCWDPet(PlayerController)
    local petPoolTablePath = UGCGameSystem.GetUGCResourcesFullPath(
        'Asset/Data/Table/Customized/PetPool/' .. PET_POOL_TABLE_NAME .. '.' .. PET_POOL_TABLE_NAME)
    local rowCount = petPoolTablePath and (UGCGameSystem.GetTableCount(petPoolTablePath) or 0) or 0
    if rowCount <= 0 then
        return false, 0
    end

    local ownedPetKeys = BuildOwnedPetKeys(PlayerController)
    for i = 1, rowCount do
        local rowData = UGCGameSystem.GetTableDataByRowName(petPoolTablePath, i)
        if rowData then
            local petPathKey = rowData.PetPath and ("path:" .. tostring(rowData.PetPath)) or nil
            local petIdKey = rowData.Id and ("id:" .. tostring(rowData.Id)) or nil
            if (petPathKey ~= nil and ownedPetKeys[petPathKey] == true)
                or (petIdKey ~= nil and ownedPetKeys[petIdKey] == true) then
                return true, rowCount
            end
        end
    end
    return false, rowCount
end

--- 登录读档后自动补发签到第 7 天漏领的仓鼠池宠物。
--- 条件：服务端、读档与宠物存档就绪、签到累计天数 DayNum >= 7、且当前未拥有任何 CSCWD 池宠物。
--- 幂等保障：一旦玩家拥有任意仓鼠池宠物（含刚由 FlushPending 发放）或本局已检查完毕，不再重复发放。
--- @param PlayerController UGCPlayerController_C 玩家控制器
--- @param ArchiveData table|nil 玩家归一化存档表
--- @return boolean granted 本次是否实际补发了 1 只仓鼠宠物
--- @return string reason 结果原因码
function VirtualItem1036ToPet:RecoverMissingSignInHamsterPet(PlayerController, ArchiveData)
    if PlayerController == nil then
        return false, "NilController"
    end
    if UGCGameSystem.IsServer() ~= true then
        return false, "NotServer"
    end
    if PlayerController._ArchiveExitStarted == true or PlayerController._Pet1036Sealed == true then
        return false, "SealedOrExiting"
    end
    if PlayerController._PlayerArchiveLoaded ~= true then
        return false, "ArchiveNotLoaded"
    end
    if not (PlayerController.IsPetArchiveReady and PlayerController:IsPetArchiveReady()) then
        return false, "PetArchiveNotReady"
    end
    if PlayerController._SignIn1036HamsterChecked == true then
        return false, "AlreadyCheckedInSession"
    end

    local maxDayNum = ExtractSignInMaxDayNum(ArchiveData)
    if maxDayNum < 7 then
        PlayerController._SignIn1036HamsterChecked = true
        return false, "SignInDayLessThan7"
    end

    local hasHamster, rowCount = HasAnyCSCWDPet(PlayerController)
    if rowCount <= 0 then
        return false, "CSCWDPoolEmpty"
    end
    if hasHamster then
        PlayerController._SignIn1036HamsterChecked = true
        return false, "AlreadyOwnedHamster"
    end

    local grantOk, grantResult = pcall(function()
        return self:GivePetFromCSCWDPool(PlayerController)
    end)
    if grantOk and grantResult == true then
        PlayerController._SignIn1036HamsterChecked = true
        ugcprint("【VirtualItem1036ToPet+RecoverMissingSignInHamsterPet】关键数据: 签到DayNum="
            .. tostring(maxDayNum) .. "且缺少仓鼠宠物，已自动补发1只CSCWD宠物")
        return true, "Recovered"
    end

    ugcprint("【VirtualItem1036ToPet+RecoverMissingSignInHamsterPet】错误: 自动补发仓鼠宠物失败, DayNum="
        .. tostring(maxDayNum) .. ", Ok=" .. tostring(grantOk) .. ", Result=" .. tostring(grantResult))
    return false, "GrantFailed"
end

return VirtualItem1036ToPet
