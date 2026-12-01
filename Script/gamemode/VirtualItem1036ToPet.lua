-- 监听玩家获得虚拟物品ID=1036，自动从仓鼠宠物池(CSCWD)随机抽取一只未拥有的宠物赠送给玩家
-- 添加宠物逻辑参照商店购买宠物蛋(ServerRPC_BuyPetFromPool)
local VirtualItem1036ToPet = {
    -- 可配置参数，参数将显示在Action配置面板
    PlayerKey = 0,
}

-- 虚拟物品1036对应的监听回调函数名，用于动态绑定
local LISTENER_KEY = "VirtualItem1036ToPet_OnAdd"

--- 获取虚拟物品管理器实例
--- @return VirtualItemManager|nil
local function GetVirtualItemManager()
    local VIMgr = UGCGamePartSystem.GetGamePartGlobalActor("VirtualItemManager")
    return VIMgr
end

-- 触发器激活时执行
function VirtualItem1036ToPet:Execute(...)
    --[[ output log disabled ]]
    --[[ output log disabled ]]

    local PlayerController = UGCGameSystem.GetPlayerControllerByPlayerKey(self.PlayerKey)
    if not PlayerController then
        ugcprint("【VirtualItem1036ToPet+Execute】错误: 无法获取PlayerController")
        ugcprint("【VirtualItem1036ToPet+Execute】=== [注册虚拟物品1036监听]完毕(错误) ===")
        return false
    end
    --[[ output log disabled ]]


    -- 注册虚拟物品添加回调（服务端+客户端双端触发）
    local VIMgr = GetVirtualItemManager()
    if not VIMgr then
        ugcprint("【VirtualItem1036ToPet+Execute】错误: 无法获取VirtualItemManager")
        ugcprint("【VirtualItem1036ToPet+Execute】=== [注册虚拟物品1036监听]完毕(错误) ===")
        return false
    end
    VIMgr.AddItemResultDelegate:Add(self.OnAddVirtualItem1036, self)
    --[[ output log disabled ]]

    --[[ output log disabled ]]
    return true
end

--- 虚拟物品添加结果回调
--- 当任意虚拟物品添加时触发，过滤出ItemID=1036并在服务端执行宠物赠送
--- @param Result VirtualItemAddItemResult 添加结果
---   - bSucceeded bool  是否添加成功
---   - PlayerKey int    添加玩家的PlayerKey
---   - ItemList table   添加的物品列表，以[ItemID]=Number为形式的table
---   - RequestMark string 发起添加物品请求的标记
---   - Source EVirtualItemAddItemSource 添加物品的来源
function VirtualItem1036ToPet:OnAddVirtualItem1036(Result)
    --[[ output log disabled ]]
    --[[ output log disabled ]]





    -- 校验添加是否成功
    if not Result.bSucceeded then
        ugcprint("【VirtualItem1036ToPet+OnAddVirtualItem1036】添加失败，跳过处理")
        ugcprint("【VirtualItem1036ToPet+OnAddVirtualItem1036】=== [虚拟物品添加回调]完毕(添加失败) ===")
        return
    end

    -- 检查是否包含虚拟物品ID 1036
    local itemCount = 0
    if Result.ItemList then
        itemCount = Result.ItemList[1036] or 0
    end
    --[[ output log disabled ]]
    if itemCount <= 0 then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return
    end

    -- 过滤：只处理配置的PlayerKey
    if Result.PlayerKey ~= self.PlayerKey then
        --[[ output log disabled ]]

        --[[ output log disabled ]]
        return
    end

    -- 仅在服务端执行宠物创建逻辑
    if UGCGameSystem.IsServer() then
        --[[ output log disabled ]]
        local success, err = pcall(function()
            self:GivePetFromCSCWDPool(Result.PlayerKey)
        end)
        if not success then
            ugcprint("【VirtualItem1036ToPet+OnAddVirtualItem1036】错误: 赠送宠物过程异常: " .. tostring(err))
        end
    else
        --[[ output log disabled ]]
    end

    --[[ output log disabled ]]
end

--- 从CSCWD仓鼠宠物池随机抽取一只未拥有的宠物，生成宠物Actor并通知客户端
--- 逻辑参照 UGCPlayerController:ServerRPC_BuyPetFromPool
--- @param PlayerKey number 玩家PlayerKey
function VirtualItem1036ToPet:GivePetFromCSCWDPool(PlayerKey)
    --[[ output log disabled ]]
    --[[ output log disabled ]]


    -- 获取玩家Controller和PlayerState
    local PlayerController = UGCGameSystem.GetPlayerControllerByPlayerKey(PlayerKey)
    if not PlayerController then
        ugcprint("【VirtualItem1036ToPet+GivePetFromCSCWDPool】错误: 无法获取PlayerController")
        ugcprint("【VirtualItem1036ToPet+GivePetFromCSCWDPool】=== [从CSCWD池赠送宠物]完毕(错误) ===")
        return
    end
    local PlayerState = UGCGameSystem.GetPlayerStateByPlayerKey(PlayerKey)
    if not PlayerState then
        ugcprint("【VirtualItem1036ToPet+GivePetFromCSCWDPool】错误: 无法获取PlayerState")
        ugcprint("【VirtualItem1036ToPet+GivePetFromCSCWDPool】=== [从CSCWD池赠送宠物]完毕(错误) ===")
        return
    end
    --[[ output log disabled ]]


    -- 构建CSCWD宠物池DataTable完整路径
    -- 表结构: UGCTemplateRowStruct_GJCWD (含 Name/Id/Texture/ModelName/PetPath)
    local PET_POOL_TABLE_NAME = "CSCWD"
    local petPoolTablePath = UGCGameSystem.GetUGCResourcesFullPath(
        'Asset/Data/Table/Customized/PetPool/' .. PET_POOL_TABLE_NAME .. '.' .. PET_POOL_TABLE_NAME)
    --[[ output log disabled ]]

    -- 获取宠物池行数
    local rowCount = UGCGameSystem.GetTableCount(petPoolTablePath) or 0
    --[[ output log disabled ]]
    if rowCount <= 0 then
        ugcprint("【VirtualItem1036ToPet+GivePetFromCSCWDPool】错误: CSCWD宠物池为空或无法读取")
        ugcprint("【VirtualItem1036ToPet+GivePetFromCSCWDPool】=== [从CSCWD池赠送宠物]完毕(错误) ===")
        return
    end

    -- 获取玩家已拥有的宠物Id集合（从PlayerController读取）
    PlayerController._ownedPetIds = PlayerController._ownedPetIds or {}
    --[[ output log disabled ]]


    -- 遍历宠物池所有行，筛选出未拥有的宠物
    local availablePets = {}
    for i = 1, rowCount do
        local rowData = UGCGameSystem.GetTableDataByRowName(petPoolTablePath, i)
        if rowData and rowData.Id then
            -- 检查该Id是否已拥有
            local bOwned = false
            for _, ownedId in ipairs(PlayerController._ownedPetIds) do
                if ownedId == rowData.Id then
                    bOwned = true
                    --[[ output log disabled ]]

                    break
                end
            end
            if not bOwned then
                table.insert(availablePets, rowData)
                --[[ output log disabled ]]

            end
        else
            ugcprint("【VirtualItem1036ToPet+GivePetFromCSCWDPool】警告: 第" ..
                tostring(i) .. "行数据为空或缺少Id字段")
        end
    end

    -- 检查是否有可用宠物
    if #availablePets <= 0 then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return
    end

    -- 从可用列表中随机选取一个（参照ServerRPC_BuyPetFromPool使用服务端时间种子）
    math.randomseed(UGCGameSystem.GetServerTimeSec())
    local randomIndex = math.random(1, #availablePets)
    local selectedPet = availablePets[randomIndex]
    --[[ output log disabled ]]





    -- 提取宠物关键属性
    local petPath = selectedPet.PetPath or ""
    local iconTexture = selectedPet.Texture or ""
    local petName = selectedPet.Name or ""
    local modelName = selectedPet.ModelName or ""
    -- CSCWD暂未配置魅力值（参照ServerRPC_BuyPetFromPool中CSCWD的处理方式）
    local charmValue = 0
    --[[ output log disabled ]]






    -- 生成宠物Actor（参照商店购买流程 UGCPlayerState:SpawnPet）
    PlayerState:SpawnPet(petPath, { X = 0, Y = 0, Z = 0 }, { X = 1.0, Y = 1.0, Z = 1.0 },
        petName, iconTexture, charmValue, modelName)
    --[[ output log disabled ]]

    -- 将Id加入已拥有列表，防止重复赠送
    table.insert(PlayerController._ownedPetIds, selectedPet.Id)
    --[[ output log disabled ]]


    -- 通知客户端打开抽取UI（传入modelName和petName；来源标志=false，关闭孵化界面不启动新手引导）
    if modelName and modelName ~= "" then
        local rpcResult = UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController,
            "FWDRPC_Call", "ClientOpenChongWuChouQu", modelName, petName, false)
        --[[ output log disabled ]]



    else
        --[[ output log disabled ]]
    end

    --[[ output log disabled ]]
end

return VirtualItem1036ToPet
