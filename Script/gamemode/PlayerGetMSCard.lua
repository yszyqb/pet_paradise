local PlayerGetMSCard = {
    -- 可配置参数定义，参数将显示在Action配置面板
    -- 例：
    -- MyIntParameter = 0
    PlayerKey = 0,
}

local TimeUtils = require("Script.Common.Utils.TimeUtils")

--- 解锁月卡对应的“打工皇帝”称号，并同步到当前存档表。
--- @param PlayerController UGCPlayerController_C 购买月卡的玩家控制器
--- @param PlayerData table 当前玩家完整存档表
--- @return boolean unlocked 是否成功写入运行时称号数据
local function UnlockMonthlyCardTitle(PlayerController, PlayerData)
    --[[ output log disabled ]]
    local hasAuthority = PlayerController and PlayerController:HasAuthority() or false -- 当前控制器是否处于服务端权威端
    local unlocked = false -- 本次是否成功写入控制器称号结构
    --[[ output log disabled ]]
    if PlayerController and hasAuthority then
        if PlayerController.ChenHaoShuJu then
            local writeOk, writeError = pcall(function() -- 写入蓝图称号结构的保护结果与错误信息
                PlayerController.ChenHaoShuJu.YueKa = true
            end)
            if writeOk then
                unlocked = PlayerController.ChenHaoShuJu.YueKa == true
                --[[ output log disabled ]]
            else
                ugcprint("【PlayerGetMSCard+UnlockMonthlyCardTitle】错误: 写入运行时称号失败, Error=" .. tostring(writeError))
            end
        else
            ugcprint("【PlayerGetMSCard+UnlockMonthlyCardTitle】错误: PlayerController.ChenHaoShuJu为空")
        end
        PlayerData.ChenHaoShuJu = PlayerData.ChenHaoShuJu or {} -- 当前存档中的称号解锁数据
        PlayerData.ChenHaoShuJu.YueKa = true
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    return unlocked
end

local function GetCurrentDateInfo()
    -- 从时间戳通过数学公式计算UTC年/月/日（不依赖 os.date 或蓝图API）
    local nowTimeStamp = TimeUtils.GetCurrentTimeSec()
    local z = math.floor(nowTimeStamp / 86400) + 719468  -- 从0000-03-01起的天数
    local era = math.floor(z / 146097)
    local doe = z - era * 146097  -- 纪元内天数 [0, 146096]
    local yoe = math.floor((doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365)
    local y = yoe + era * 400
    local doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100))  -- 年内天数 [0, 365]
    local mp = math.floor((5 * doy + 2) / 153)  -- 月偏移 [0, 11]
    local day = doy - math.floor((153 * mp + 2) / 5) + 1  -- 日 [1, 31]
    local month = mp + (mp < 10 and 3 or -9)  -- 月 [1, 12]
    local year = y + (month <= 2 and 1 or 0)  -- 年
    local dateInfo = { year = year, month = month, day = day }
    local dateStr = string.format("%04d-%02d-%02d", year, month, day)
    return dateInfo, dateStr
end

-- 触发器激活时，将执行Action的Execute
function PlayerGetMSCard:Execute(...)
    local PlayerController = UGCGameSystem.GetPlayerControllerByPlayerKey(self.PlayerKey)
    -- 监听月卡/季卡购买结果
    UGCCommoditySystem.BuyUGCCommodityResultDelegate:Add(self.OnBuyMonthOrSeasonCard, self)
    --监听购买宠物结果
    --UGCCommoditySystem.BuyUGCCommodityResultDelegate:Add(self.OnBuyPet, self)
    local PlayerKey = self.PlayerKey
    local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerKey(PlayerKey)
    local PlayerUID = UGCGameSystem.GetUIDByPlayerKey(PlayerKey)
    local PlayerData = UGCPlayerStateSystem.GetPlayerArchiveData(PlayerUID)
    local NowDateInfo, NowDateStr = GetCurrentDateInfo()
    --[[ output log disabled ]]
    local GameState = UGCGameSystem.GetGameState()
    -- 月卡每日领取
    local MonthlyCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, 'MonthlyCard')
    local MonthlyCardGetTime = PlayerData.MonthlyCardGetTime or { year = 0, month = 0, day = 0 }
    local SavedMonthlyDateStr = string.format("%04d-%02d-%02d", MonthlyCardGetTime.year, MonthlyCardGetTime.month,
        MonthlyCardGetTime.day)
    --[[ output log disabled ]]
    if SavedMonthlyDateStr ~= NowDateStr and MonthlyCard > 0 then
        UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310012, 1)
        UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310005, 1)
        MonthlyCard = MonthlyCard - 1 -- 今天已消耗1天
        PlayerData.MonthlyCardGetTime = NowDateInfo
        UnrealNetwork.CallUnrealRPC(PlayerController, GameState, "OnMonthlyCardChanged", MonthlyCard)
        UGCPlayerStateSystem.SavePlayerArchiveData(PlayerUID, PlayerData)
        UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, 'MonthlyCard', MonthlyCard)
    end
    -- 季卡每日领取
    local SeasonalCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, 'SeasonalCard')
    --[[ output log disabled ]]
    local SeasonalCardGetTime = PlayerData.SeasonalCardGetTime or { year = 0, month = 0, day = 0 }
    local SavedSeasonalDateStr = string.format("%04d-%02d-%02d", SeasonalCardGetTime.year, SeasonalCardGetTime.month,
        SeasonalCardGetTime.day)
    if SavedSeasonalDateStr ~= NowDateStr and SeasonalCard > 0 then
        UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310013, 1)
        UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310015, 1)
        UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310003, 1)
        SeasonalCard = SeasonalCard - 1 -- 今天已消耗1天
        PlayerData.SeasonalCardGetTime = NowDateInfo
        UnrealNetwork.CallUnrealRPC(PlayerController, GameState, "OnSeasonalCardChanged", SeasonalCard)
        UGCPlayerStateSystem.SavePlayerArchiveData(PlayerUID, PlayerData)
        UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, 'SeasonalCard', SeasonalCard)
    end
    return true
end

--[[
-- 需要勾选Action的EnableTick，才会执行Update
-- 触发器激活后，将在每个tick执行Action的Update，直到self.bEnableActionTick为false
function PlayerGetMSCard:Update(DeltaSeconds)

end
]]


--[[
    ========== 购买月卡/季卡回调（服务端 + 客户端共用） ==========
    bSucceeded   : 购买是否成功
    PlayerKey     : 玩家标识
    CommodityID   : 商品ID（1020=月卡，1021=季卡）
    Count         : 购买数量
    UID           : 玩家UID
    ProductID     : 商品配置ID
]]
--- 处理月卡或季卡商品购买结果，并在服务端发放权益和保存领取状态
--- @param self PlayerGetMSCard 月卡季卡购买处理实例
--- @param bSucceeded boolean 商品购买是否成功
--- @param PlayerKey number 购买玩家Key
--- @param CommodityID number 商品ID，1020为月卡、1021为季卡
--- @param Count number 购买数量
--- @param UID number 玩家UID
--- @param ProductID number 商品配置ID
--- @return nil 无返回值
function PlayerGetMSCard:OnBuyMonthOrSeasonCard(bSucceeded, PlayerKey, CommodityID, Count, UID, ProductID)
    --[[ output log disabled ]]
    local PlayerController = UGCGameSystem.GetPlayerControllerByPlayerKey(PlayerKey) -- 本次购买结果所属玩家控制器
    local hasAuthority = PlayerController and PlayerController:HasAuthority() or false -- 本次回调是否运行在玩家服务端权威控制器
    --[[ output log disabled ]]

    if bSucceeded then
        --[[ output log disabled ]]
        if PlayerController and hasAuthority then
            --[[ output log disabled ]]
            local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController) -- 购买玩家Pawn，用于写入卡天数、上限与发放物品
            if PlayerPawn then
                --[[ output log disabled ]]
                local NowDateInfo, NowDateStr = GetCurrentDateInfo() -- 当前日期结构与格式化日期字符串
                --[[ output log disabled ]]

        -- 读取玩家存档（获取上次领取时间）
        local PlayerData = UGCPlayerStateSystem.GetPlayerArchiveData(UID) -- 当前玩家月卡/季卡领取与属性存档数据
        --[[ output log disabled ]]
        if not PlayerData then
            --[[ output log disabled ]]
            PlayerData = {}
        else
            --[[ output log disabled ]]
        end
        if CommodityID == 1020 then
            --[[ output log disabled ]]
            -- ========== 月卡：先判断是否发奖励，再统一赋值 ==========
            local MonthlyCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, 'MonthlyCard') or 0 -- 购买前玩家剩余月卡天数
            --[[ output log disabled ]]
            local NewMonthlyCard = MonthlyCard + 30 * Count -- 本次购买叠加后的月卡天数
            --[[ output log disabled ]]
            PlayerData.EverBoughtMonthlyCard = true
            -- 检查月卡今天是否已领取（只判断日期，不判断天数）
            local MonthlyCardGetTime = PlayerData.MonthlyCardGetTime or { year = 0, month = 0, day = 0 } -- 玩家上次领取月卡奖励的日期结构
            local SavedMonthlyDateStr = string.format("%04d-%02d-%02d", MonthlyCardGetTime.year, MonthlyCardGetTime
                .month, MonthlyCardGetTime.day) -- 格式化后的上次月卡领取日期
            --[[ output log disabled ]]
            if SavedMonthlyDateStr ~= NowDateStr then
                UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310012, Count)
                UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310005, Count)
                --[[ output log disabled ]]
                NewMonthlyCard = NewMonthlyCard - 1 -- 今天已消耗1天
                --[[ output log disabled ]]
                PlayerData.MonthlyCardGetTime = NowDateInfo
                -- 购买月卡成功，弹出TiShi提示
                UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "FWDRPC_Call", "ClientShowTiShi", "成功购买月卡")
            else
                UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "FWDRPC_Call", "ClientShowTiShi", "成功购买月卡")
            end
            -- 统一赋值，只触发一次回调
            UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, 'MonthlyCard', NewMonthlyCard)
            --[[ output log disabled ]]
            local titleUnlocked = UnlockMonthlyCardTitle(PlayerController, PlayerData) -- 本次月卡购买对应称号解锁结果
            --[[ output log disabled ]]
            -- 确保存档保存
            UGCPlayerStateSystem.SavePlayerArchiveData(UID, PlayerData)
            --[[ output log disabled ]]
        elseif CommodityID == 1021 then
            --[[ output log disabled ]]
            -- ========== 季卡：先判断是否发奖励，再统一赋值 ==========
            local SeasonalCard = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, 'SeasonalCard') or 0 -- 购买前玩家剩余季卡天数
            --[[ output log disabled ]]
            local NewSeasonalCard = SeasonalCard + 90 * Count -- 本次购买叠加后的季卡天数
            --[[ output log disabled ]]

            -- 检查季卡今天是否已领取
            local SeasonalCardGetTime = PlayerData.SeasonalCardGetTime or { year = 0, month = 0, day = 0 } -- 玩家上次领取季卡奖励的日期结构
            local SavedSeasonalDateStr = string.format("%04d-%02d-%02d", SeasonalCardGetTime.year,
                SeasonalCardGetTime.month, SeasonalCardGetTime.day) -- 格式化后的上次季卡领取日期
            --[[ output log disabled ]]

            if SavedSeasonalDateStr ~= NowDateStr then
                --[[ output log disabled ]]
                UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310013, 1)
                UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310015, 1)
                UGCBackpackSystemV2.AddItemV2(PlayerPawn, 8310003, 1)
                NewSeasonalCard = NewSeasonalCard - 1 -- 今天已消耗1天
                --[[ output log disabled ]]
                PlayerData.SeasonalCardGetTime = NowDateInfo
                -- 购买季卡成功，弹出TiShi提示
                UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "FWDRPC_Call", "ClientShowTiShi", "成功购买季卡")
            else
                UnrealNetwork.CallUnrealRPC(PlayerController, PlayerController, "FWDRPC_Call", "ClientShowTiShi", "成功购买季卡")
            end
            -- 统一赋值，只触发一次回调
            UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, 'SeasonalCard', NewSeasonalCard)
            --[[ output log disabled ]]
            local currentWorkMaxCount = tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "WorkMaxCount")) or 100 -- 购买前的打工次数上限，未初始化时按基础值100迁移
            if currentWorkMaxCount <= 0 then
                --[[ output log disabled ]]
                currentWorkMaxCount = 100
            else
                --[[ output log disabled ]]
            end
            local seasonWorkMaxCount = 500 -- 季卡生效时的固定打工次数上限，基础100加季卡权益400
            local newWorkMaxCount = math.max(currentWorkMaxCount, seasonWorkMaxCount) -- 购买后的打工次数上限，重复购买不重复叠加
            --[[ output log disabled ]]
            UGCAttributeSystem.SetGameAttributeValue(PlayerPawn, "WorkMaxCount", newWorkMaxCount)
            --[[ output log disabled ]]

            PlayerData.PlayerAttributes = PlayerData.PlayerAttributes or {} -- 本次立即保存使用的玩家属性存档表
            PlayerData.PlayerAttributes.WorkMaxCount = newWorkMaxCount
            PlayerData.PlayerAttributes.SeasonalCard = NewSeasonalCard
            --[[ output log disabled ]]

            -- 保存季卡数据
            UGCPlayerStateSystem.SavePlayerArchiveData(UID, PlayerData)
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
        end
            else
                ugcprint("【PlayerGetMSCard+OnBuyMonthOrSeasonCard】错误: PlayerPawn为空，无法发放卡权益")
            end
        else
            --[[ output log disabled ]]
        end
    else
        ugcprint("【PlayerGetMSCard+OnBuyMonthOrSeasonCard】分支: 商品购买失败，不发放任何权益")
    end
    --[[ output log disabled ]]
end

-- 商品ID(CommodityID) -> 宠物资产路径 映射表
local PetPathMap = {
    [1031] = { Path = "Asset/Blueprint/Prefabs/Monsters/rabbit/rabbitA/rabbitA_C", Icon = "Image/Pet/CloudBall", Name = "云球球" },
    [1032] = { Path = "Asset/Blueprint/Prefabs/Monsters/DUCK/DUCKA/DUCKA_C", Icon = "Image/Pet/CloudFluff", Name = "云绒绒" },
    [1033] = { Path = "Asset/Blueprint/Prefabs/Monsters/chike/chicken/chicken_C", Icon = "Image/Pet/CloudHop", Name = "云踏踏" },
    [1034] = { Path = "Asset/Blueprint/Prefabs/Monsters/Cat/CatB/CatB_C", Icon = "Image/Pet/BrownBall", Name = "咩棕棕" },
    [1035] = { Path = "Asset/Blueprint/Prefabs/Monsters/chike/chickA/chickA_C", Icon = "Image/Pet/InkBall", Name = "墨咩咩" },
    [1036] = { Path = "Asset/Blueprint/Prefabs/Monsters/Dog/DogB/DogB_C", Icon = "Image/Pet/InkLamb", Name = "墨坨坨" },
    [1037] = { Path = "Asset/Blueprint/Prefabs/Monsters/Goat/GoatB/GoatB_C", Icon = "Image/Pet/InkSheep", Name = "墨羊羊" },
    [1038] = { Path = "Asset/Blueprint/Prefabs/Monsters/DUCK/DUCKB/DUCKB_C", Icon = "Image/Pet/MilkBaby", Name = "奶嘟嘟" },
    [1039] = { Path = "Asset/Blueprint/Prefabs/Monsters/Goat/GoatA/GoatA_C", Icon = "Image/Pet/MilkFluff", Name = "奶绒绒" },
    [1040] = { Path = "Asset/Blueprint/Prefabs/Monsters/Goat/GoatC/GoatC_C", Icon = "Image/Pet/PiggyProfile", Name = "小猪" },
    [1041] = { Path = "Asset/Blueprint/Prefabs/Monsters/Alpaca/AlpaceB/AlpaceB_C", Icon = "Image/Pet/PeachFluff", Name = "桃绵绵" },
    [1042] = { Path = "Asset/Blueprint/Prefabs/Monsters/sheep/sheepC/sheepC_C", Icon = "Image/Pet/BrownLamb", Name = "棕团团" },
    [1043] = { Path = "Asset/Blueprint/Prefabs/Monsters/COW/COW/COW_C", Icon = "Image/Pet/BrownPony", Name = "棕小马" },
    [1044] = { Path = "Asset/Blueprint/Prefabs/Monsters/Cat/CatA/CatA_C", Icon = "Image/Pet/BrownCandy", Name = "棕糖糖" },
    [1045] = { Path = "Asset/Blueprint/Prefabs/Monsters/sheep/sheepA/sheepA_C", Icon = "Image/Pet/GrayGlutinous", Name = "灰糯仔" },
    [1046] = { Path = "Asset/Blueprint/Prefabs/Monsters/PIG/PIGA/PIGA_C", Icon = "Image/Pet/WhiteGlutinous", Name = "白糯糯" },
    [1047] = { Path = "Asset/Blueprint/Prefabs/Monsters/sheep/sheepB/sheepB_C", Icon = "Image/Pet/RedCuckoo", Name = "红咕咕" },
    [1048] = { Path = "Asset/Blueprint/Prefabs/Monsters/Alpaca/AlpaceA/AlpaceA_C", Icon = "Image/Pet/GreenSprout", Name = "绿丫丫" },
    [1049] = { Path = "Asset/Blueprint/Prefabs/Monsters/horse/horseB/horseB_C", Icon = "Image/Pet/FlowerGlutinous", Name = "花糯咪" },
    [1050] = { Path = "Asset/Blueprint/Prefabs/Monsters/rabbit/rabbitB/rabbitB_C", Icon = "Image/Pet/YolkYolk", Name = "蛋黄黄" },
    [1051] = { Path = "Asset/Blueprint/Prefabs/Monsters/Dog/DogA/DogA_C", Icon = "Image/Pet/HornSheep", Name = "角角羊" },
    [1052] = { Path = "Asset/Blueprint/Prefabs/Monsters/horse/horseA/horseA_C", Icon = "Image/Pet/YellowCuckoo", Name = "黄咕咕" },
}

-- bSucceeded   : 购买是否成功
-- PlayerKey     : 玩家标识
-- CommodityID   : 商品ID
-- Count         : 购买数量
-- UID           : 玩家UID
-- ProductID     : 商品配置ID（用于映射宠物路径）
function PlayerGetMSCard:OnBuyPet(bSucceeded, PlayerKey, CommodityID, Count, UID, ProductID)
    --[[ output log disabled ]]
    --[[ output log disabled ]]


    if not bSucceeded then
        ugcprint("购买失败，直接返回")
        return
    end
    if UGCGameSystem.IsServer() then
        local PlayerState = UGCGameSystem.GetPlayerStateByPlayerKey(PlayerKey)
        if not PlayerState then
            ugcprint("[OnBuyPet] 错误: 无法获取PlayerState")
            return
        end
        local PetInfo = PetPathMap[CommodityID]
        if not PetInfo then
            ugcprint("[OnBuyPet] 警告: CommodityID " .. tostring(CommodityID) .. " 未配置宠物路径，跳过生成")
            return
        end
        --[[ output log disabled ]]
        if PlayerKey ~= self.PlayerKey then
            return
        end
        local ItemData = UGCGameSystem.GetTableDataByRowName(
            UGCGameSystem.GetUGCResourcesFullPath('Asset/Data/Table/Customized/PetData.PetData'), tostring(CommodityID))
        --[[ output log disabled ]]
        PlayerState:SpawnPet(ItemData.PetPath, { X = 0, Y = 0, Z = 0 }, { X = 1.0, Y = 1.0, Z = 1.0 }, ItemData.Name,
            ItemData.IconPath)
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
end

return PlayerGetMSCard
