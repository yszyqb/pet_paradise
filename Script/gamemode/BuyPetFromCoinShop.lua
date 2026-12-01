---购买宠物蛋（CoinShop-绿洲币版）回调处理脚本
---⚠ 当前回调逻辑已集成到 UGCPlayerController:OnBuyPet 中（自动注册，无需触发器）
---  此脚本保留作为参考，不注册 Delegate 避免重复处理
---  若需启用此脚本，请取消下方 Execute 的 delegate:Add 注释，并移除 UGCPlayerController:OnBuyPet 中的逻辑
local BuyPetFromCoinShop = {
    PlayerKey = 0,
}

-- ============================================================
--  ProductID(ItemID) → 宠物池表名 映射
--  已在 UGCPlayerController:OnBuyPet 中使用，此处仅作参考
-- ============================================================
-- local PetPoolProductMap = {
--     [9000047] = "QLCWD",
--     [9000048] = "BHCWD",
--     [9000049] = "HLCWD",
-- }

-- 触发器激活时执行
function BuyPetFromCoinShop:Execute(...)
    ugcprint("【BuyPetFromCoinShop+Execute】=== 开始[注册购买回调] ===, PlayerKey=" .. tostring(self.PlayerKey))

    -- 已迁移到 UGCPlayerController:OnBuyPet 中注册
    -- UGCCommoditySystem.BuyUGCCommodityResultDelegate:Add(self.OnBuyPetFromCoinShop, self)

    ugcprint("【BuyPetFromCoinShop+Execute】=== [注册购买回调]完毕 ===")
    return true
end

---BuyUGCCommodityResultDelegate回调：购买宠物蛋后处理宠物池随机抽取
---@param bSucceeded boolean 购买是否成功
---@param PlayerKey number 玩家PlayerKey
---@param CommodityID number 物品ID（UGCObject表ID）
---@param Count number 购买数量
---@param UID number 玩家UID
---@param ProductID number 商品ID（即BuyUGCCommodity2传入的ProductID=ItemID）
function BuyPetFromCoinShop:OnBuyPetFromCoinShop(bSucceeded, PlayerKey, CommodityID, Count, UID, ProductID)
    --[[ output log disabled ]]
    --[[ output log disabled ]]






    if not bSucceeded then
        ugcprint("【BuyPetFromCoinShop+OnBuyPetFromCoinShop】购买失败，直接返回")
        ugcprint("【BuyPetFromCoinShop+OnBuyPetFromCoinShop】=== [宠物池购买回调]完毕(失败) ===")
        return
    end

    -- 只在服务端执行宠物池逻辑
    if not UGCGameSystem.IsServer() then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return
    end
    --[[ output log disabled ]]

    -- 获取PlayerController
    local PlayerController = UGCGameSystem.GetPlayerControllerByPlayerKey(PlayerKey)
    if not PlayerController then
        ugcprint("【BuyPetFromCoinShop+OnBuyPetFromCoinShop】错误: 无法获取PlayerController, PlayerKey=" .. tostring(PlayerKey))
        return
    end
    --[[ output log disabled ]]

    -- 根据ProductID获取宠物池表名
    local petPoolTableName = PetPoolProductMap[ProductID]
    if not petPoolTableName then
        ugcprint("【BuyPetFromCoinShop+OnBuyPetFromCoinShop】警告: ProductID=" .. tostring(ProductID) .. " 未配置宠物池映射，尝试通过回调注册商品映射")
        -- 尝试从已注册的购买协议反向查找（若使用了RegBuyCMD注册的方式）
        -- 如仍未配置，请检查PetPoolProductMap映射表
        ugcprint("【BuyPetFromCoinShop+OnBuyPetFromCoinShop】错误: 无法找到ProductID=" .. tostring(ProductID) .. "对应的宠物池表名，请配置PetPoolProductMap")
        return
    end
    --[[ output log disabled ]]

    -- 构建宠物池表路径
    local petPoolTablePath = UGCGameSystem.GetUGCResourcesFullPath('Data/Table/Customized/PetPool/' .. petPoolTableName .. '.' .. petPoolTableName)
    --[[ output log disabled ]]

    -- 获取宠物池表格行数
    local rowCount = UGCGameSystem.GetTableCount(petPoolTablePath) or 0
    --[[ output log disabled ]]
    if rowCount <= 0 then
        ugcprint("【BuyPetFromCoinShop+OnBuyPetFromCoinShop】错误: 宠物池为空")
        return
    end

    -- 获取玩家已拥有的宠物Id集合（存储在PlayerController上）
    PlayerController._ownedPetIds = PlayerController._ownedPetIds or {}
    --[[ output log disabled ]]

    -- 遍历宠物池，筛选出未拥有的宠物
    local availablePets = {}
    for i = 1, rowCount do
        local rowData = UGCGameSystem.GetTableDataByRowName(petPoolTablePath, i)
        if rowData and rowData.Id then
            -- 检查该Id是否已拥有
            local owned = false
            for _, ownedId in ipairs(PlayerController._ownedPetIds) do
                if ownedId == rowData.Id then
                    owned = true
                    --[[ output log disabled ]]

                    break
                end
            end
            if not owned then
                table.insert(availablePets, rowData)
                --[[ output log disabled ]]

            end
        end
    end

    -- 检查是否有可用宠物
    if #availablePets <= 0 then
        ugcprint("【BuyPetFromCoinShop+OnBuyPetFromCoinShop】所有宠物已拥有，购买失败")
        UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "FWDRPC_Call", "ClientShowTiShi", "这个宠物蛋中所有已拥有")
        --[[ output log disabled ]]
        return
    end

    -- 从可用列表中随机选一个
    math.randomseed(UGCGameSystem.GetServerTimeSec())
    local randomIndex = math.random(1, #availablePets)
    local selectedPet = availablePets[randomIndex]
    --[[ output log disabled ]]



    -- （去除原金币扣除逻辑：此处不扣金币，绿洲币已在BuyUGCCommodity2中扣除）

    -- 从宠物池行数据直接获取PetPath（字符串）和Texture（字符串路径），无需查PetData表
    local petPath = selectedPet.PetPath or ""
    local iconTexture = selectedPet.Texture  -- PetPool表中Texture为字符串路径
    local petName = selectedPet.Name or ""
    local modelName = selectedPet.ModelName or ""
    --[[ output log disabled ]]


    -- 生成宠物
    local PlayerState = UGCGameSystem.GetPlayerStateByPlayerKey(PlayerKey)
    if not PlayerState then
        ugcprint("【BuyPetFromCoinShop+OnBuyPetFromCoinShop】错误: 无法获取PlayerState, PlayerKey=" .. tostring(PlayerKey))
        return
    end
    PlayerState:SpawnPet(petPath, { X = 0, Y = 0, Z = 0 }, { X = 1.0, Y = 1.0, Z = 1.0 },
        petName, iconTexture)
    --[[ output log disabled ]]

    -- 将Id加入已拥有列表
    table.insert(PlayerController._ownedPetIds, selectedPet.Id)
    --[[ output log disabled ]]


    -- 通知客户端打开抽取UI并传入modelName和petName
    -- 来源标志=false：买蛋开蛋，关闭孵化界面不启动新手引导
    UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "FWDRPC_Call", "ClientOpenChongWuChouQu", modelName, petName, false)
    --[[ output log disabled ]]

    --[[ output log disabled ]]
end

return BuyPetFromCoinShop
