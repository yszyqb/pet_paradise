--- 宠物魅力规则模块：根据宠物池类型计算基础魅力和等级成长值
local PetCharmConfig = {} -- 对外提供宠物魅力分类与计算函数的模块表

local GOLD_POOL_NAMES = { "DJCWD", "ZJCWD", "GJCWD" } -- 金币宠物池名称列表
local OASIS_POOL_NAMES = { "QLCWD", "BHCWD", "HLCWD", "CSCWD" } -- 绿洲币及活动宠物池名称列表
local GOLD_BASE_CHARM = 100 -- 金币宠物1级基础魅力
local GOLD_LEVEL_CHARM = 100 -- 金币宠物每提升1级增加的魅力
local OASIS_BASE_CHARM = 500 -- 绿洲币宠物1级基础魅力
local OASIS_LEVEL_CHARM = 150 -- 绿洲币宠物每提升1级增加的魅力
local petPathTypeCache = nil -- 宠物蓝图路径到宠物货币类型的缓存表

--- 将指定宠物池中的宠物路径写入类型缓存
--- @param poolNames table 宠物池名称列表
--- @param petType string 宠物类型，取值Gold或Oasis
--- @return nil 无返回值
local function CachePoolPetTypes(poolNames, petType)
    ugcprint("【PetCharmConfig+CachePoolPetTypes】=== 开始[缓存宠物池类型] ===")
    ugcprint("【PetCharmConfig+CachePoolPetTypes】数据: poolNames=" .. tostring(poolNames) .. ", petType=" .. tostring(petType))
    for _, poolName in ipairs(poolNames) do -- poolName为当前读取的宠物池名称
        local tablePath = UGCGameSystem.GetUGCResourcesFullPath("Asset/Data/Table/Customized/PetPool/" .. poolName .. "." .. poolName) -- 当前宠物池完整资源路径
        local rowCount = UGCGameSystem.GetTableCount(tablePath) or 0 -- 当前宠物池数据行数
        ugcprint("【PetCharmConfig+CachePoolPetTypes】数据: poolName=" .. tostring(poolName) .. ", tablePath=" .. tostring(tablePath) .. ", rowCount=" .. tostring(rowCount))
        if rowCount > 0 then
            ugcprint("【PetCharmConfig+CachePoolPetTypes】分支: 宠物池有效，开始缓存宠物路径")
            for rowIndex = 1, rowCount do -- rowIndex为当前宠物池数据行号
                local rowData = UGCGameSystem.GetTableDataByRowName(tablePath, rowIndex) -- 当前宠物池行数据
                if rowData and rowData.PetPath and rowData.PetPath ~= "" then
                    ugcprint("【PetCharmConfig+CachePoolPetTypes】分支: 行数据包含PetPath，写入类型缓存")
                    petPathTypeCache[rowData.PetPath] = petType
                else
                    ugcprint("【PetCharmConfig+CachePoolPetTypes】分支: 行数据为空或缺少PetPath，rowIndex=" .. tostring(rowIndex))
                end
            end
        else
            ugcprint("【PetCharmConfig+CachePoolPetTypes】分支: 宠物池为空或路径无效，poolName=" .. tostring(poolName))
        end
    end
    ugcprint("【PetCharmConfig+CachePoolPetTypes】=== [缓存宠物池类型]完毕：成功 ===")
end

--- 构建宠物路径类型缓存
--- @return nil 无返回值
local function EnsurePetTypeCache()
    ugcprint("【PetCharmConfig+EnsurePetTypeCache】=== 开始[构建宠物类型缓存] ===")
    ugcprint("【PetCharmConfig+EnsurePetTypeCache】数据: petPathTypeCache=" .. tostring(petPathTypeCache))
    if petPathTypeCache then
        ugcprint("【PetCharmConfig+EnsurePetTypeCache】分支: 缓存已存在，无需重复构建")
    else
        ugcprint("【PetCharmConfig+EnsurePetTypeCache】分支: 缓存不存在，开始读取全部宠物池")
        petPathTypeCache = {}
        CachePoolPetTypes(GOLD_POOL_NAMES, "Gold")
        CachePoolPetTypes(OASIS_POOL_NAMES, "Oasis")
    end
    ugcprint("【PetCharmConfig+EnsurePetTypeCache】=== [构建宠物类型缓存]完毕：成功 ===")
end

--- 获取宠物路径对应的魅力成长规则
--- @param petPath string 宠物蓝图路径
--- @return number baseCharm 1级基础魅力
--- @return number levelCharm 每提升1级增加的魅力
--- @return string petType 宠物类型
function PetCharmConfig.GetCharmRule(petPath)
    ugcprint("【PetCharmConfig+GetCharmRule】=== 开始[获取宠物魅力规则] ===")
    EnsurePetTypeCache()
    local petType = petPathTypeCache[petPath] or "Gold" -- 当前宠物路径对应的货币类型，未知旧数据保守按金币宠物处理
    ugcprint("【PetCharmConfig+GetCharmRule】数据: petPath=" .. tostring(petPath) .. ", petType=" .. tostring(petType))
    if petType == "Oasis" then
        ugcprint("【PetCharmConfig+GetCharmRule】分支: 使用绿洲币宠物魅力规则")
        ugcprint("【PetCharmConfig+GetCharmRule】=== [获取宠物魅力规则]完毕：成功 ===")
        return OASIS_BASE_CHARM, OASIS_LEVEL_CHARM, petType
    else
        ugcprint("【PetCharmConfig+GetCharmRule】分支: 使用金币宠物魅力规则")
        ugcprint("【PetCharmConfig+GetCharmRule】=== [获取宠物魅力规则]完毕：成功 ===")
        return GOLD_BASE_CHARM, GOLD_LEVEL_CHARM, petType
    end
end

--- 计算指定等级宠物按新规则应达到的最低魅力
--- @param petPath string 宠物蓝图路径
--- @param level number 宠物当前等级
--- @return number minimumCharm 当前等级最低魅力
function PetCharmConfig.GetMinimumCharm(petPath, level)
    ugcprint("【PetCharmConfig+GetMinimumCharm】=== 开始[计算宠物最低魅力] ===")
    local baseCharm, levelCharm, petType = PetCharmConfig.GetCharmRule(petPath) -- 当前宠物的基础魅力、成长值和类型
    local safeLevel = math.max(1, math.floor(tonumber(level) or 1)) -- 经过保护的宠物等级
    local minimumCharm = baseCharm + (safeLevel - 1) * levelCharm -- 当前等级按规则计算的最低魅力
    ugcprint("【PetCharmConfig+GetMinimumCharm】数据: petPath=" .. tostring(petPath) .. ", petType=" .. tostring(petType) .. ", level=" .. tostring(safeLevel) .. ", baseCharm=" .. tostring(baseCharm) .. ", levelCharm=" .. tostring(levelCharm) .. ", minimumCharm=" .. tostring(minimumCharm))
    ugcprint("【PetCharmConfig+GetMinimumCharm】=== [计算宠物最低魅力]完毕：成功 ===")
    return minimumCharm
end

return PetCharmConfig
