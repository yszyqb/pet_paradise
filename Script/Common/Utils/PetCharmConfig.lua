--- 宠物魅力规则模块：根据宠物池类型计算基础魅力和等级成长值
local PetCharmConfig = {} -- 对外提供宠物魅力分类与计算函数的模块表

local GOLD_POOL_NAMES = { "DJCWD", "ZJCWD", "GJCWD" } -- 金币宠物池名称列表
local OASIS_POOL_NAMES = { "QLCWD", "BHCWD", "HLCWD", "CSCWD", "NWCWD", "WLCWD", "XWCWD", "KFCWD", "SYCWD", "XHCWD" } -- 绿洲币及活动宠物池名称列表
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
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    for _, poolName in ipairs(poolNames) do -- poolName为当前读取的宠物池名称
        local tablePath = UGCGameSystem.GetUGCResourcesFullPath("Asset/Data/Table/Customized/PetPool/" .. poolName .. "." .. poolName) -- 当前宠物池完整资源路径
        local rowCount = UGCGameSystem.GetTableCount(tablePath) or 0 -- 当前宠物池数据行数
        --[[ output log disabled ]]
        if rowCount > 0 then
            --[[ output log disabled ]]
            for rowIndex = 1, rowCount do -- rowIndex为当前宠物池数据行号
                local rowData = UGCGameSystem.GetTableDataByRowName(tablePath, rowIndex) -- 当前宠物池行数据
                if rowData and rowData.PetPath and rowData.PetPath ~= "" then
                    --[[ output log disabled ]]
                    petPathTypeCache[rowData.PetPath] = petType
                else
                    --[[ output log disabled ]]
                end
            end
        else
            --[[ output log disabled ]]
        end
    end
    --[[ output log disabled ]]
end

--- 构建宠物路径类型缓存
--- @return nil 无返回值
local function EnsurePetTypeCache()
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if petPathTypeCache then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
        petPathTypeCache = {}
        CachePoolPetTypes(GOLD_POOL_NAMES, "Gold")
        CachePoolPetTypes(OASIS_POOL_NAMES, "Oasis")
    end
    --[[ output log disabled ]]
end

--- 获取宠物路径对应的魅力成长规则
--- @param petPath string 宠物蓝图路径
--- @return number baseCharm 1级基础魅力
--- @return number levelCharm 每提升1级增加的魅力
--- @return string petType 宠物类型
function PetCharmConfig.GetCharmRule(petPath)
    --[[ output log disabled ]]
    EnsurePetTypeCache()
    local petType = petPathTypeCache[petPath] or "Gold" -- 当前宠物路径对应的货币类型，未知旧数据保守按金币宠物处理
    --[[ output log disabled ]]
    if petType == "Oasis" then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return OASIS_BASE_CHARM, OASIS_LEVEL_CHARM, petType
    else
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return GOLD_BASE_CHARM, GOLD_LEVEL_CHARM, petType
    end
end

--- 计算指定等级宠物按新规则应达到的最低魅力
--- @param petPath string 宠物蓝图路径
--- @param level number 宠物当前等级
--- @return number minimumCharm 当前等级最低魅力
function PetCharmConfig.GetMinimumCharm(petPath, level)
    --[[ output log disabled ]]
    local baseCharm, levelCharm, petType = PetCharmConfig.GetCharmRule(petPath) -- 当前宠物的基础魅力、成长值和类型
    local safeLevel = math.max(1, math.floor(tonumber(level) or 1)) -- 经过保护的宠物等级
    local minimumCharm = baseCharm + (safeLevel - 1) * levelCharm -- 当前等级按规则计算的最低魅力
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return minimumCharm
end

return PetCharmConfig
