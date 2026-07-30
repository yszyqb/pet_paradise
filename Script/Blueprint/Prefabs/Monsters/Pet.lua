---@class Pet_C:BP_UGC_GenericMobPawn_Base_C
---@field UITrigger UBoxComponent
---@field Box UBoxComponent
---@field VelocitySimulatorSmoothComp UVelocitySimulatorSmoothComp
---@field HitBox UCapsuleComponent
---@field Name FString
---@field PetPath FString
---@field Player BP_PlayerPawn_C
---@field time FTimerHandle
--Edit Below--
local PetHeadDisplay = require("Script.Common.Utils.PetHeadDisplay")
local AttributeHelper = require("Script.Common.Attribute.AttributeHelper")
local UGCEventSystem = require("Script.Common.Utils.UGCEventSystem")
local TimeUtils = require("Script.Common.Utils.TimeUtils")
-- 宠物助力管理器：负责查询玩家对指定宠物的助力状态。
local PowerCharmManager = require("Script.Common.Utils.PowerCharmManager")
local Pet = {}
local PET_STAGE_BASE_SCALE_MAP = { -- 五个宠物阶段对应的基础模型缩放值
    [1] = 1.0, -- 第一阶段基础模型缩放
    [2] = 1.25, -- 第二阶段基础模型缩放
    [3] = 1.5, -- 第三阶段基础模型缩放
    [4] = 2.0, -- 第四阶段基础模型缩放
    [5] = 2.5, -- 第五阶段基础模型缩放
}
local UGCPlayerState = nil
local EXCLUSIVE_TITLE_PATH = "Asset/Blueprint/Prefabs/UI/ExclusiveTitle.ExclusiveTitle_C"
-- 宠物3DUI基础高度（按类型区分，1倍大小时的值，保存在UIHight属性中服务端写入，客户端读取同步）
local PET_UI_HIGHT_MAP = {
    rabbit = -20,  -- 云球球/蛋黄黄
    DUCK   =  0,   -- 云绒绒/奶嘟嘟
    chick  =  0,   -- 云踏踏/墨咩咩 (匹配 chicken_C, chickA_C)
    Cat    =  0,   -- 咩棕棕/棕糖糖
    Dog    =  0,   -- 墨坨坨/角角羊
    Goat   =  0,   -- 墨羊羊/奶绒绒/小猪
    sheep  = -17,  -- 棕团团/灰糯仔/红咕咕
    Alpace = 15,   -- 桃绵绵/绿丫丫
    horse  = 12,   -- 花糯咪/黄咕咕
    COW    =  0,   -- 棕小马
    PIG    =  0,   -- 白糯糯
    CSA    = 23,   -- 仓鼠
    QLA    = 12,   -- 麒麟
    BHA    = 12,   -- 白虎
    HLA    = 12,   -- 狐狸
}
local EXCLUSIVE_TITLE_OFFSET = { X = 0, Y = 0, Z = 30 }   -- 中上：称号
local PET_DISPLAY_UI_PATH = "Asset/Blueprint/Prefabs/UI/districtDisplay/PetNameUI.PetNameUI_C"
local PET_DISPLAY_UI_OFFSET = { X = 0, Y = 0, Z = 15 }   -- 最下：名字（缩小一半，放称号下方）
local PET_POWER_UI_PATH = "Asset/Blueprint/Prefabs/UI/PetPowerUI.PetPowerUI_C"
local PET_POWER_UI_OFFSET = { X = 0, Y = 0, Z = 45 }   -- 最上：助力
local WORK_PERCENT_PATH = "Asset/Blueprint/Prefabs/UI/PercentTestUI.PercentTestUI_C"
local WORK_PERCENT_OFFSET = { X = 0, Y = 0, Z = 70 }   -- 最上：打工进度条
local HEAD_DISPLAY_REFRESH_INTERVAL = 1.0
local FOLLOW_REFRESH_RETRY_DELAY = 0.5
local FOLLOW_REFRESH_MAX_RETRIES = 1
local PET_BEHAVIOR_TREE_PATH = "/Game/UGC/UGCGame/NPC/Mob_Base/BehaviorTree/BT_UGC_GenericMob_MainTree.BT_UGC_GenericMob_MainTree"
local PET_PARTICLE_EFFECT_PATHS = {
    LevelUp = "Asset/Particles/LevelUP.LevelUP",
    Clean = "Asset/Particles/Clean.Clean",
    Work = "Asset/Particles/Work.Work",
}
local PET_BEHAVIOR_PARTICLE_EFFECT_MAP = {
    [5] = "Clean",
}

-- 旧宠物打工动作继续使用各自的 *_Anim_Attack AnimSequence。
local LEGACY_WORK_ANIMATION_PATHS = {
    chicken_C = "animals/chike/chicken/Chicken_Anim_Attack.Chicken_Anim_Attack",
    chickA_C = "animals/chike/chickA/Chick_Anim_Attack.Chick_Anim_Attack",
    horseA_C = "animals/horse/horseA/Horse_Anim_Attack.Horse_Anim_Attack",
    horseB_C = "animals/horse/horseB/HorseB_Anim_Attack.HorseB_Anim_Attack",
    rabbitA_C = "animals/rabbit/rabbitA/Rabbit_Anim_Attack.Rabbit_Anim_Attack",
    sheepA_C = "animals/sheep/sheepA/Sheep_Anim_Attack.Sheep_Anim_Attack",
    sheepC_C = "animals/sheep/sheepC/SheepC_Anim_Attack.SheepC_Anim_Attack",
    COW_C = "animals/COW/COW/Cow_Anim_Attack.Cow_Anim_Attack",
    CatA_C = "animals/cat/catA/Cat_Anim_Attack.Cat_Anim_Attack",
    CatB_C = "animals/cat/catB/CatB_Anim_Attack.CatB_Anim_Attack",
    AlpaceA_C = "animals/Alpaca/alpacaA/Alpaca_Anim_Attack.Alpaca_Anim_Attack",
    AlpaceB_C = "animals/Alpaca/alpacaB/AlpacaB_Anim_Attack.AlpacaB_Anim_Attack",
}

-- 旧宠物使用各自的 *_Anim_Eat / *_Anim_Eat AnimSequence。
local LEGACY_CARE_ANIMATION_PATHS = {
    chicken_C = { Feed = "animals/chike/chicken/Chicken_Anim_Eat.Chicken_Anim_Eat", Clean = "animals/chike/chicken/Chicken_Anim_Eat.Chicken_Anim_Eat" },
    chickA_C = { Feed = "animals/chike/chickA/Chick_Anim_Eat.Chick_Anim_Eat", Clean = "animals/chike/chickA/Chick_Anim_Eat.Chick_Anim_Eat" },
    horseA_C = { Feed = "animals/horse/horseA/Horse_Anim_Eat.Horse_Anim_Eat", Clean = "animals/horse/horseA/Horse_Anim_Eat.Horse_Anim_Eat" },
    horseB_C = { Feed = "animals/horse/horseB/HorseB_Anim_Eat.HorseB_Anim_Eat", Clean = "animals/horse/horseB/HorseB_Anim_Eat.HorseB_Anim_Eat" },
    rabbitA_C = { Feed = "animals/rabbit/rabbitA/Rabbit_Anim_Eat.Rabbit_Anim_Eat", Clean = "animals/rabbit/rabbitA/Rabbit_Anim_Eat.Rabbit_Anim_Eat" },
    sheepA_C = { Feed = "animals/sheep/sheepA/Sheep_Anim_Eat.Sheep_Anim_Eat", Clean = "animals/sheep/sheepA/Sheep_Anim_Eat.Sheep_Anim_Eat" },
    sheepC_C = { Feed = "animals/sheep/sheepC/SheepC_Anim_Eat.SheepC_Anim_Eat", Clean = "animals/sheep/sheepC/SheepC_Anim_Eat.SheepC_Anim_Eat" },
    COW_C = { Feed = "animals/COW/COW/Cow_Anim_Eat.Cow_Anim_Eat", Clean = "animals/COW/COW/Cow_Anim_Eat.Cow_Anim_Eat" },
    CatA_C = { Feed = "animals/cat/catA/Cat_Anim_Eat.Cat_Anim_Eat", Clean = "animals/cat/catA/Cat_Anim_Eat.Cat_Anim_Eat" },
    CatB_C = { Feed = "animals/cat/catB/CatB_Anim_Eat.CatB_Anim_Eat", Clean = "animals/cat/catB/CatB_Anim_Eat.CatB_Anim_Eat" },
    AlpaceA_C = { Feed = "animals/Alpaca/alpacaA/Alpaca_Anim_Eat.Alpaca_Anim_Eat", Clean = "animals/Alpaca/alpacaA/Alpaca_Anim_Eat.Alpaca_Anim_Eat" },
    AlpaceB_C = { Feed = "animals/Alpaca/alpacaB/AlpacaB_Anim_Eat.AlpacaB_Anim_Eat" },
}

-- 新宠物统一使用各自目录下的 Eat / Clean AnimSequence。
local NEW_CARE_ANIMATION_PATHS = {
    BHA_C = { Feed = "animals/Baihu/Eat.Eat", Clean = "animals/Baihu/Clean.Clean" },
    CSA_C = { Feed = "animals/CS/Eat.Eat", Clean = "animals/CS/Clean.Clean" },
    HLA_C = { Feed = "animals/JWH/Eat.Eat", Clean = "animals/JWH/Clean.Clean" },
    QLA_C = { Feed = "animals/QL/Eat.Eat", Clean = "animals/QL/Clean.Clean" },
}

-- JSON 中使用 AnimationSingleNode 的旧宠物，护理结束后恢复其蓝图默认 Idle 循环。
-- 这些宠物没有可直接复用的通用 AnimBlueprint，不能统一切到 AnimationBlueprint。
local LEGACY_IDLE_ANIMATION_PATHS = {
    chicken_C = "animals/chike/chicken/Chicken_Anim_Idle.Chicken_Anim_Idle",
    chickA_C = "animals/chike/chickA/Chick_Anim_Idle.Chick_Anim_Idle",
    horseA_C = "animals/horse/horseA/Horse_Anim_Idle.Horse_Anim_Idle",
    horseB_C = "animals/horse/horseB/HorseB_Anim_Idle.HorseB_Anim_Idle",
    rabbitA_C = "animals/rabbit/rabbitA/Rabbit_Anim_Idle.Rabbit_Anim_Idle",
    sheepA_C = "animals/sheep/sheepA/Sheep_Anim_Idle.Sheep_Anim_Idle",
    sheepC_C = "animals/sheep/sheepC/SheepC_Anim_Idle.SheepC_Anim_Idle",
    COW_C = "animals/COW/COW/Cow_Anim_Idle.Cow_Anim_Idle",
    CatA_C = "animals/cat/catA/Cat_Anim_Idle.Cat_Anim_Idle",
    CatB_C = "animals/cat/catB/CatB_Anim_Idle.CatB_Anim_Idle",
    AlpaceA_C = "animals/Alpaca/alpacaA/Alpaca_Anim_Idle.Alpaca_Anim_Idle",
    AlpaceB_C = "animals/Alpaca/alpacaB/AlpacaB_Anim_Idle.AlpacaB_Anim_Idle",
}

-- PetPath 是生成宠物时写入 Actor 的完整蓝图路径，客户端 GetClass 可能为空，优先用路径识别宠物。
local PET_PATH_ANIMATION_KEYS = {
    { "monsters/chike/chicken", "chicken_C" },
    { "monsters/chike/chicka", "chickA_C" },
    { "monsters/horse/horsea", "horseA_C" },
    { "monsters/horse/horseb", "horseB_C" },
    { "monsters/rabbit/rabbita", "rabbitA_C" },
    { "monsters/sheep/sheepa", "sheepA_C" },
    { "monsters/sheep/sheepc", "sheepC_C" },
    { "monsters/cow/cow", "COW_C" },
    { "monsters/cat/cata", "CatA_C" },
    { "monsters/cat/catb", "CatB_C" },
    { "monsters/alpaca/alpacea", "AlpaceA_C" },
    { "monsters/alpaca/alpaceb", "AlpaceB_C" },
    { "monsters/bh/bha", "BHA_C" },
    { "monsters/cs/csa", "CSA_C" },
    { "monsters/hl/hla", "HLA_C" },
    { "monsters/ql/qla", "QLA_C" },
}

local function GetPetPath(petActor)
    local petPath = ""
    pcall(function()
        petPath = petActor.PetPath or ""
    end)
    return tostring(petPath or "")
end

local function ResolvePetAnimationKey(petActor, className, petPathOverride)
    local petPath = tostring(petPathOverride or "")
    if petPath == "" then
        petPath = GetPetPath(petActor)
    end
    petPath = string.lower(petPath)
    for _, pathEntry in ipairs(PET_PATH_ANIMATION_KEYS) do
        if string.find(petPath, pathEntry[1], 1, true) then
            ugcprint("【Pet+ResolvePetAnimationKey】路径匹配, petPath=" .. petPath .. ", key=" .. pathEntry[2])
            return pathEntry[2]
        end
    end
    ugcprint("【Pet+ResolvePetAnimationKey】路径未匹配, petPath=" .. petPath .. ", className=" .. tostring(className))
    return className
end

local function GetPetClassName(petActor)
    local className = nil
    local actorText = tostring(petActor)
    ugcprint("【Pet+GetPetClassName】开始解析, actor=" .. actorText)
    local getClassOk, getClassError = pcall(function()
        local classObject = petActor:GetClass()
        if classObject then
            className = classObject:GetName()
        end
    end)
    if not className or tostring(className) == "" then
        pcall(function()
            className = petActor:GetName()
        end)
    end
    if not className or tostring(className) == "" then
        -- 客户端部分 UGC Actor 不暴露 GetClass，使用 ud_object[ClassName /Path] 格式兜底解析。
        className = string.match(actorText, "ud_object%[([%w_]+)")
        if not className or tostring(className) == "" then
            className = string.match(actorText, "/([%w_]+_C)[_%d]*/")
        end
        if not className or tostring(className) == "" then
            local classMaps = { NEW_CARE_ANIMATION_PATHS, LEGACY_CARE_ANIMATION_PATHS, LEGACY_WORK_ANIMATION_PATHS }
            for _, animationMap in ipairs(classMaps) do
                for knownClassName, _ in pairs(animationMap) do
                    if string.find(actorText, knownClassName, 1, true) then
                        className = knownClassName
                        break
                    end
                end
                if className then
                    break
                end
            end
        end
    end
    ugcprint("【Pet+GetPetClassName】解析结果, getClassOk=" .. tostring(getClassOk) .. ", error=" .. tostring(getClassError) .. ", className=" .. tostring(className))
    return className
end

local function GetAnimationPath(className, animationMap, careType)
    if not className then
        return nil
    end
    local animationValue = animationMap[className]
    if animationValue then
        if type(animationValue) == "table" then
            return animationValue[careType]
        end
        return animationValue
    end
    for classPrefix, classAnimationValue in pairs(animationMap) do
        if string.find(className, classPrefix, 1, true) == 1 then
            if type(classAnimationValue) == "table" then
                return classAnimationValue[careType]
            end
            return classAnimationValue
        end
    end
    return nil
end

local function GetSkeletalMeshAnimationClass(SkeletalMesh)
    local animationClass = nil
    pcall(function()
        animationClass = SkeletalMesh.AnimClass
    end)
    if animationClass then
        return animationClass
    end
    pcall(function()
        local animInstance = SkeletalMesh:GetAnimInstance()
        if animInstance then
            animationClass = animInstance:GetClass()
        end
    end)
    return animationClass
end

local function IsAnimationSingleNodeMode(animationMode)
    local modeText = string.lower(tostring(animationMode or ""))
    return animationMode == 1
        or string.find(modeText, "animationsinglenode", 1, true) ~= nil
end

local function CacheWorkAnimationRestoreState(self, SkeletalMesh, animationKey)
    if self._WorkAnimationOriginalMode ~= nil then
        return
    end

    local modeOk, originalMode = pcall(function()
        return SkeletalMesh:GetAnimationMode()
    end)
    if modeOk then
        self._WorkAnimationOriginalMode = originalMode
    end
    self._WorkAnimationOriginalAnimInstanceClass = GetSkeletalMeshAnimationClass(SkeletalMesh)
    if IsAnimationSingleNodeMode(self._WorkAnimationOriginalMode) then
        self._WorkAnimationRestoreIdlePath = GetAnimationPath(animationKey, LEGACY_IDLE_ANIMATION_PATHS)
    end
    ugcprint("【Pet+CacheWorkAnimationRestoreState】缓存, mode=" .. tostring(self._WorkAnimationOriginalMode)
        .. ", animClass=" .. tostring(self._WorkAnimationOriginalAnimInstanceClass)
        .. ", idlePath=" .. tostring(self._WorkAnimationRestoreIdlePath)
        .. ", animationKey=" .. tostring(animationKey))
end

local function PlaySequenceAnimation(self, animationPath, animationLogName)
    local SkeletalMesh = self.Mesh or self.SkeletalMesh
    if not SkeletalMesh then
        ugcprint("【Pet+PlaySequenceAnimation】失败: SkeletalMesh为空, name=" .. tostring(animationLogName))
        return false, "SkeletalMesh为空"
    end

    local fullPath = UGCGameSystem.GetUGCResourcesFullPath(animationPath)
    ugcprint("【Pet+PlaySequenceAnimation】开始加载, name=" .. tostring(animationLogName) .. ", relativePath=" .. tostring(animationPath) .. ", fullPath=" .. tostring(fullPath))
    local AnimAsset = fullPath and UGCObjectUtility.LoadObject(fullPath) or nil
    if AnimAsset then
        ugcprint("【Pet+PlaySequenceAnimation】资源加载成功, name=" .. tostring(animationLogName) .. ", asset=" .. tostring(AnimAsset))
        CacheWorkAnimationRestoreState(self, SkeletalMesh, GetPetClassName(self))
        local playOk, playError = pcall(function()
            SkeletalMesh:PlayAnimation(AnimAsset, false)
        end)
        ugcprint("【Pet+PlaySequenceAnimation】播放结果, name=" .. tostring(animationLogName) .. ", playOk=" .. tostring(playOk) .. ", error=" .. tostring(playError))
        if playOk then
            return true, animationLogName
        end
        ugcprint("【Pet+PlaySequenceAnimation】动画序列播放失败，name=" .. tostring(animationLogName) .. ", error=" .. tostring(playError))
    else
        ugcprint("【Pet+PlaySequenceAnimation】动画序列加载失败，name=" .. tostring(animationLogName) .. ", path=" .. tostring(fullPath))
    end
    return false, "sequence_play_failed"
end

-- 播放宠物打工动作：旧宠物使用 *_Anim_Attack，新宠物继续使用通用 Montage。
function Pet:PlayWorkAnimation()
    local className = GetPetClassName(self)
    local animationKey = ResolvePetAnimationKey(self, className)
    local workAnimationPath = GetAnimationPath(animationKey, LEGACY_WORK_ANIMATION_PATHS)
    if workAnimationPath then
        local SkeletalMesh = self.Mesh or self.SkeletalMesh
        if SkeletalMesh then
            CacheWorkAnimationRestoreState(self, SkeletalMesh, animationKey)
        end
        return PlaySequenceAnimation(self, workAnimationPath, "work_attack:" .. tostring(animationKey))
    end

    local SkeletalMesh = self.Mesh or self.SkeletalMesh
    if not SkeletalMesh then
        return false, "SkeletalMesh为空"
    end
    local tagNames = { "GenericCharacterAnim.ExtendAnim", "GenericCharacterAnim.ExtendAnim.x" }
    for _, tagName in ipairs(tagNames) do
        local tagOk, tag = pcall(function()
            return UGCGameplayTagSystem.RequestGameplayTag(tagName)
        end)
        if tagOk and tag then
            local playOk, playError = pcall(function()
                UGCGenericCharacterSystem.PlayAnimMontageByTag(self, tag, 2)
            end)
            if playOk then
                return true, "work_montage_tag:" .. tagName
            end
            ugcprint("【Pet+PlayWorkAnimation】Montage播放失败，tag=" .. tostring(tagName) .. ", error=" .. tostring(playError))
        end
    end
    return false, "no_work_animation"
end

-- 播放护理动作：Feed使用Eat，Clean使用Damage/Clean。
function Pet:PlayCareAnimation(careType, petPathOverride)
    local className = GetPetClassName(self)
    local animationKey = ResolvePetAnimationKey(self, className, petPathOverride)
    local normalizedCareType = tostring(careType or "Feed")
    if string.lower(normalizedCareType) == "clean" then
        normalizedCareType = "Clean"
    else
        normalizedCareType = "Feed"
    end
    ugcprint("【Pet+PlayCareAnimation】开始, className=" .. tostring(className) .. ", animationKey=" .. tostring(animationKey) .. ", careType=" .. normalizedCareType)
    local careAnimationMap = NEW_CARE_ANIMATION_PATHS
    local careAnimationPath = GetAnimationPath(animationKey, careAnimationMap, normalizedCareType)
    if not careAnimationPath then
        careAnimationPath = GetAnimationPath(animationKey, LEGACY_CARE_ANIMATION_PATHS, normalizedCareType)
    end
    if careAnimationPath then
        ugcprint("【Pet+PlayCareAnimation】映射成功, animationKey=" .. tostring(animationKey) .. ", careType=" .. normalizedCareType .. ", path=" .. tostring(careAnimationPath))
        local SkeletalMesh = self.Mesh or self.SkeletalMesh
        if SkeletalMesh then
            CacheWorkAnimationRestoreState(self, SkeletalMesh, animationKey)
        end
        return PlaySequenceAnimation(self, careAnimationPath, "care_" .. normalizedCareType .. ":" .. tostring(animationKey))
    end
    ugcprint("【Pet+PlayCareAnimation】映射失败, animationKey=" .. tostring(animationKey) .. ", careType=" .. normalizedCareType)
    return false, "no_care_animation"
end

-- 兼容旧调用：不传类型时按打工动作处理。
function Pet:PlayWorkAnimationLegacy(careType)
    if careType == "Feed" or careType == "Clean" then
        return self:PlayCareAnimation(careType)
    end
    return self:PlayWorkAnimation()
end

function Pet:StopWorkAnimation()
    local SkeletalMesh = self.Mesh or self.SkeletalMesh
    if not SkeletalMesh then
        self._WorkAnimationOriginalMode = nil
        return
    end
    local originalMode = self._WorkAnimationOriginalMode
    local originalAnimInstanceClass = self._WorkAnimationOriginalAnimInstanceClass
    local restoreIdlePath = self._WorkAnimationRestoreIdlePath
    if originalMode == nil and originalAnimInstanceClass == nil and restoreIdlePath == nil then
        -- 护理动画未成功播放时，不要停止当前走路状态或凭空切换蓝图配置。
        ugcprint("【Pet+StopWorkAnimation】没有缓存恢复配置，跳过停止和恢复")
        return
    end
    pcall(function() SkeletalMesh:Stop() end)
    local classRestoreOk, classRestoreError = true, nil
    local modeRestoreOk, modeRestoreError = true, nil
    local animListResetOk, animListResetError = true, nil

    -- AnimationSingleNode 宠物按 JSON 的默认 Idle 资源恢复，避免切到不兼容的通用 AnimBP。
    if restoreIdlePath then
        local idleFullPath = UGCGameSystem.GetUGCResourcesFullPath(restoreIdlePath)
        local idleAsset = idleFullPath and UGCObjectUtility.LoadObject(idleFullPath) or nil
        if idleAsset then
            modeRestoreOk, modeRestoreError = pcall(function()
                SkeletalMesh:SetAnimationMode(1)
                SkeletalMesh:PlayAnimation(idleAsset, true)
            end)
        else
            modeRestoreOk, modeRestoreError = false, "idle_asset_load_failed:" .. tostring(idleFullPath)
            pcall(function()
                if originalMode ~= nil then
                    SkeletalMesh:SetAnimationMode(originalMode)
                end
            end)
        end
    else
        -- 通用宠物继承 Pet.json 的 ABP_UGC_MobMainAnimInstance_C。
        local restoreMode = originalMode
        if restoreMode == nil then
            restoreMode = 0
        end
        classRestoreOk, classRestoreError = pcall(function()
            if originalAnimInstanceClass then
                SkeletalMesh:SetAnimInstanceClass(originalAnimInstanceClass, true)
            end
            SkeletalMesh:SetAnimationMode(restoreMode)
        end)
        modeRestoreOk = classRestoreOk
        modeRestoreError = classRestoreError
        if classRestoreOk then
            if self.AnimListComp and self.AnimListComp.ResetAnim then
                -- HorseA 等宠物的移动 BlendSpace 配置保存在 AnimListComp；AnimBP 重建后需要重新灌入映射。
                animListResetOk, animListResetError = pcall(function()
                    self.AnimListComp:ResetAnim()
                end)
            else
                animListResetOk = false
                animListResetError = "AnimListComp.ResetAnim unavailable"
            end
        end
    end
    local currentMode = nil
    local currentAnimInstanceClass = nil
    pcall(function()
        currentMode = SkeletalMesh:GetAnimationMode()
        local currentAnimInstance = SkeletalMesh:GetAnimInstance()
        if currentAnimInstance then
            currentAnimInstanceClass = currentAnimInstance:GetClass()
        end
    end)
    ugcprint("【Pet+StopWorkAnimation】恢复动画配置, classOk=" .. tostring(classRestoreOk)
        .. ", classError=" .. tostring(classRestoreError)
        .. ", modeOk=" .. tostring(modeRestoreOk)
        .. ", modeError=" .. tostring(modeRestoreError)
        .. ", animListResetOk=" .. tostring(animListResetOk)
        .. ", animListResetError=" .. tostring(animListResetError)
        .. ", originalMode=" .. tostring(originalMode)
        .. ", originalAnimClass=" .. tostring(originalAnimInstanceClass)
        .. ", currentMode=" .. tostring(currentMode)
        .. ", currentAnimClass=" .. tostring(currentAnimInstanceClass)
        .. ", idlePath=" .. tostring(restoreIdlePath))
    self._WorkAnimationOriginalMode = nil
    self._WorkAnimationOriginalAnimInstanceClass = nil
    self._WorkAnimationRestoreIdlePath = nil
end

local function IsValidActor(actor)
    if not actor then
        return false
    end

    if UE and UE.IsValid then
        local ok, valid = pcall(function()
            return UE.IsValid(actor)
        end)
        if ok then
            return valid == true
        end
    end

    return true
end

-- [Editor Generated Lua] function define Begin:
function Pet:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	
	-- [Editor Generated Lua] BindingEvent End;
end

--- 服务端：玩家进入实际助力范围时创建并按条件显示宠物助力 3DUI。
--- @param OverlappedComponent UBoxComponent 触发助力范围的 Box 组件
--- @param OtherActor AActor 进入范围的 Actor
--- @param OtherComp UPrimitiveComponent 进入 Actor 的碰撞组件
--- @param OtherBodyIndex integer 碰撞体索引
--- @param bFromSweep boolean 是否由 Sweep 触发
--- @param SweepResult FHitResult Sweep 结果
--- @return nil
function Pet:Box_OnComponentBeginOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex, bFromSweep, SweepResult)
    --[[ output log disabled ]]
    --[[ output log disabled ]]



    if self and self:HasAuthority() then
        if not OtherActor then
            --[[ output log disabled ]]
            ugcprint("【Pet+Box_OnComponentBeginOverlap】=== [处理助力范围进入]完毕：失败原因=OtherActor为空 ===")
        elseif OtherActor == self then
            --[[ output log disabled ]]
            --[[ output log disabled ]]
        else
            local playerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(OtherActor) -- 进入范围玩家的控制器
            if not playerController then
                --[[ output log disabled ]]
                --[[ output log disabled ]]
            else
                self._playersInPowerRange = self._playersInPowerRange or {} -- 当前处于助力范围内的玩家集合
                local playerKey = tostring(playerController) -- 范围集合的玩家键
                if self._playersInPowerRange[playerKey] then
                    --[[ output log disabled ]]
                    --[[ output log disabled ]]
                else
                    self._playersInPowerRange[playerKey] = true
                    local canBoost = PowerCharmManager.CanBoost(self, playerController) -- 服务端助力资格校验结果
                    local petName = self.Name or "" -- 复制到客户端的宠物名称
                    local isWorking = self.IsWorking == true -- 宠物是否正在打工
                    --[[ output log disabled ]]



                    -- 助力只属于正在打工的宠物；清洁/喂食区域不能打开助力按钮。
                    if isWorking and canBoost then
                        -- 3DUI 负责世界提示，PawnPower 负责点击助力按钮；两者同时保留。
                        UnrealNetwork.CallUnrealRPC(playerController, playerController, "FWDRPC_Call", "ClientShowAllPetUIs", self, isWorking, petName)
                        UnrealNetwork.CallUnrealRPC(playerController, playerController, "FWDRPC_Call", "ClientOpenPowerCharm", self)
                        --[[ output log disabled ]]
                    else
                        --[[ output log disabled ]]
                    end
                    --[[ output log disabled ]]
                end
            end
        end
    else
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    end
    return nil
end

--- 服务端：玩家离开实际助力范围时移除宠物 3DUI。
--- @param OverlappedComponent UBoxComponent 触发助力范围的 Box 组件
--- @param OtherActor AActor 离开范围的 Actor
--- @param OtherComp UPrimitiveComponent 离开 Actor 的碰撞组件
--- @param OtherBodyIndex integer 碰撞体索引
--- @return nil
function Pet:Box_OnComponentEndOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex)
    --[[ output log disabled ]]
    --[[ output log disabled ]]



    if self and self:HasAuthority() then
        if not OtherActor then
            --[[ output log disabled ]]
            ugcprint("【Pet+Box_OnComponentEndOverlap】=== [处理助力范围离开]完毕：失败原因=OtherActor为空 ===")
        elseif OtherActor == self then
            --[[ output log disabled ]]
            --[[ output log disabled ]]
        else
            local playerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(OtherActor) -- 离开范围玩家的控制器
            if not playerController then
                --[[ output log disabled ]]
                --[[ output log disabled ]]
            else
                local playerKey = tostring(playerController) -- 范围集合的玩家键
                if self._playersInPowerRange then
                    self._playersInPowerRange[playerKey] = nil
                    --[[ output log disabled ]]
                else
                    --[[ output log disabled ]]
                end
                UnrealNetwork.CallUnrealRPC(playerController, playerController, "FWDRPC_Call", "ClientHidePetPowerUI", self)
                UnrealNetwork.CallUnrealRPC(playerController, playerController, "FWDRPC_Call", "ClientClosePowerCharm")
                --[[ output log disabled ]]
                --[[ output log disabled ]]
            end
        end
    else
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    end
    return nil
end
function Pet:UITrigger_OnComponentBeginOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex, bFromSweep, SweepResult)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if self:HasAuthority() then
        if not OtherActor then
            ugcprint("【Pet+UITrigger_OnComponentBeginOverlap】错误: OtherActor为空")
        else
            local playerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(OtherActor)
            --[[ output log disabled ]]
            if playerController then
                self._playersInUITrigger = self._playersInUITrigger or {}
                local playerKey = tostring(playerController)
                if self._playersInUITrigger[playerKey] then
                    --[[ output log disabled ]]
                else
                    self._playersInUITrigger[playerKey] = playerController
                    local petName = ""
                    local ownerPawn = self.Player
                    if ownerPawn then
                        local ownerPC = UGCGameSystem.GetPlayerControllerByPlayerPawn(ownerPawn)
                        if ownerPC and ownerPC.WarehouseData then
                            for _, data in ipairs(ownerPC.WarehouseData) do
                                if data.PetActor == self then
                                    petName = data.Name or ""
                                    break
                                end
                            end
                        end
                    end
                    --[[ output log disabled ]]
                    UnrealNetwork.CallUnrealRPC(playerController, playerController, "FWDRPC_Call", "ClientShowAllPetUIs", self, self.IsWorking or false, petName)
                end
            else
                ugcprint("【Pet+UITrigger_OnComponentBeginOverlap】错误: 未找到玩家控制器")
            end
        end
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    return nil
end

function Pet:UITrigger_OnComponentEndOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex)
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    if self:HasAuthority() then
        if not OtherActor then
            ugcprint("【Pet+UITrigger_OnComponentEndOverlap】错误: OtherActor为空")
        else
            local playerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(OtherActor)
            --[[ output log disabled ]]
            if playerController then
                local playerKey = tostring(playerController)
                if self._playersInUITrigger then
                    self._playersInUITrigger[playerKey] = nil
                    --[[ output log disabled ]]
                else
                    --[[ output log disabled ]]
                end
                UnrealNetwork.CallUnrealRPC(playerController, playerController, "FWDRPC_Call", "ClientHidePetPowerUI", self)
                UnrealNetwork.CallUnrealRPC(playerController, playerController, "FWDRPC_Call", "ClientClosePowerCharm")
                --[[ output log disabled ]]
            else
                ugcprint("【Pet+UITrigger_OnComponentEndOverlap】错误: 未找到玩家控制器")
            end
        end
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
    return nil
end
-- [Editor Generated Lua] function define End;

local function GetOwnerPawn(pet)
    if not pet then
        return nil
    end

    if IsValidActor(pet.Player) then
        return pet.Player
    end

    local okOwner, owner = pcall(function()
        return UGCActorComponentUtility.GetOwner(pet)
    end)
    if okOwner and IsValidActor(owner) then
        return owner
    end

    local okLocalState, localState = pcall(function()
        return UGCGameSystem.GetLocalPlayerState()
    end)
    if okLocalState and localState and IsValidActor(localState.PlayerPawn) then
        return localState.PlayerPawn
    end

    return nil
end

function Pet:GetUnlockedWorkAreaLevel()
    local level = PetHeadDisplay.GetPetLevel(self)
    return PetHeadDisplay.GetUnlockedWorkAreaLevelByLevel(level)
end

function Pet:GetHeadUIOffset(baseOffset, scaleValue)
    local finalScale = tonumber(scaleValue) or tonumber(self.LastFinalScale) or 1
    if finalScale < 1 then
        finalScale = 1
    end
    -- 优先用属性值（网络复制），没有则用本地字段
    local baseHight = UGCAttributeSystem.GetGameAttributeValue(self, "UIHight") or self._BaseUIHight or 0
    return {
        X = (baseOffset.X or 0) * finalScale,
        Y = (baseOffset.Y or 0) * finalScale,
        Z = (baseHight + (baseOffset.Z or 0)) * finalScale
    }
end

-- 根据宠物类名确定UIHight并设为属性 + 本地字段
function Pet:UpdateUIHight()
    local className = ""
    pcall(function()
        className = self:GetClass():GetName()
    end)
    local baseHight = 0
    for prefix, hight in pairs(PET_UI_HIGHT_MAP) do
        if string.find(className, prefix, 1, true) == 1 then
            baseHight = hight
            break
        end
    end
    -- 服务端写入属性（自动网络复制到客户端）
    if self:HasAuthority() then
        UGCAttributeSystem.SetGameAttributeValue(self, "UIHight", baseHight)
    end
    -- 本地字段，客户端不用等复制立即可用
    self._BaseUIHight = baseHight
end

function Pet:RemoveHeadDisplayWidget()
    if self.HeadDisplayInstanceIndex ~= nil then
        pcall(function()
            UGCWidgetManagerSystem.RemoveObjectPositionUI(self, self.HeadDisplayInstanceIndex)
        end)
        self.HeadDisplayInstanceIndex = nil
        self.HeadDisplayInstance = nil
    end
end

-- 确保称号UI显示（如果实例不存在则创建）
---@return nil
function Pet:EnsureHeadDisplayWidget()
    -- ugcprint("【Pet+EnsureHeadDisplayWidget】=== 开始确保称号UI ===")
    -- ugcprint("【Pet+EnsureHeadDisplayWidget】 HasAuthority=" .. tostring(self:HasAuthority()))
    
    if self.HeadDisplayInstanceIndex ~= nil then
        -- ugcprint("【Pet+EnsureHeadDisplayWidget】 已有实例，跳过")
        -- ugcprint("【Pet+EnsureHeadDisplayWidget】=== 确保称号UI完毕 ===")
        return
    end

    local headDisplayPath = UGCGameSystem.GetUGCResourcesFullPath(EXCLUSIVE_TITLE_PATH)
    -- ugcprint("【Pet+EnsureHeadDisplayWidget】 EXCLUSIVE_TITLE_PATH=" .. EXCLUSIVE_TITLE_PATH)
    -- ugcprint("【Pet+EnsureHeadDisplayWidget】 完整路径=" .. tostring(headDisplayPath))
    
    local headDisplayOffset = self:GetHeadUIOffset(EXCLUSIVE_TITLE_OFFSET, self.LastFinalScale)
    -- ugcprint("【Pet+EnsureHeadDisplayWidget】 偏移量=(" .. tostring(headDisplayOffset.X) .. "," .. tostring(headDisplayOffset.Y) .. "," .. tostring(headDisplayOffset.Z) .. ")")
    
    local ok, index = pcall(function()
        return UGCWidgetManagerSystem.AddObjectPositionUI(
            self,
            headDisplayPath,
            headDisplayOffset,
            true,
            true,
            false,
            true
        )
    end)
    
    if ok then
        self.HeadDisplayInstanceIndex = index
        -- ugcprint("【Pet+EnsureHeadDisplayWidget】 添加成功，index=" .. tostring(index))
    else
        -- ugcprint("【Pet+EnsureHeadDisplayWidget】错误: 添加失败 - " .. tostring(index))
        -- ugcprint("【Pet+EnsureHeadDisplayWidget】错误: 可能是ExclusiveTitle蓝图配置了无效的HintUIType")
        -- ugcprint("【Pet+EnsureHeadDisplayWidget】错误: 请检查ExclusiveTitle蓝图的SkillHintUIConfig配置")
    end
    
    -- ugcprint("【Pet+EnsureHeadDisplayWidget】=== 确保称号UI完毕 ===")
end

function Pet:RemovePetDisplayWidget()
    if self.PetDisplayUIInstanceIndex ~= nil then
        pcall(function()
            UGCWidgetManagerSystem.RemoveObjectPositionUI(self, self.PetDisplayUIInstanceIndex)
        end)
        self.PetDisplayUIInstanceIndex = nil
    end
end

-- 打工进度值（客户端模拟，0.0~1.0），供 WorkPercent 3DUI 实时读取
function Pet:GetWorkProgress()
    return self._WorkProgress or 0
end

-- 客户端加载 Asset/Particles 下的原生 UParticleSystem，优先使用 UGC 完整资源路径。
function Pet:LoadPetParticleSystem(effectType)
    local assetPath = PET_PARTICLE_EFFECT_PATHS[effectType]
    if not assetPath then
        return nil
    end

    local candidatePaths = {}
    local fullPath = nil
    pcall(function()
        fullPath = UGCGameSystem.GetUGCResourcesFullPath(assetPath)
    end)
    if fullPath then
        table.insert(candidatePaths, fullPath)
    end
    table.insert(candidatePaths, assetPath)

    for _, candidatePath in ipairs(candidatePaths) do
        local loadOk, particleSystem = pcall(function()
            return UGCObjectUtility.LoadObject(candidatePath)
        end)
        if loadOk and particleSystem then
            ugcprint("【Pet+LoadPetParticleSystem】粒子资源加载成功，effectType=" .. tostring(effectType) .. ", path=" .. tostring(candidatePath))
            return particleSystem
        end
    end

    ugcprint("【Pet+LoadPetParticleSystem】粒子资源加载失败，effectType=" .. tostring(effectType) .. ", path=" .. tostring(assetPath))
    return nil
end

-- 停止客户端当前持续护理粒子。
function Pet:StopBehaviorParticleEffect()
    if self._BehaviorParticleEffectRestartDelegate then
        pcall(function() ObjectExtend.DestroyDelegate(self._BehaviorParticleEffectRestartDelegate) end)
        self._BehaviorParticleEffectRestartDelegate = nil
    end
    local component = self._BehaviorParticleEffectComponent or self._CareParticleEffectComponent
    self._BehaviorParticleEffectComponent = nil
    self._CareParticleEffectComponent = nil
    self._BehaviorParticleEffectType = nil
    if component then
        pcall(function() component:DeactivateSystem() end)
        pcall(function() component:Deactivate() end)
        pcall(function() component:SetActive(false) end)
        pcall(function() component:DestroyComponent(false) end)
    end
end

-- 持续粒子资源本身未设置 Looping 时，按资源实际时长重新激活，保持蓝图原始发射数量和缩放。
function Pet:ScheduleBehaviorParticleRestart(effectType, emitterComponent, particleSystem)
    local duration = 0
    pcall(function()
        duration = tonumber(emitterComponent:GetDuration()) or 0
    end)
    if duration <= 0 and particleSystem then
        pcall(function()
            duration = tonumber(particleSystem:GetDuration()) or 0
        end)
    end
    if duration <= 0 then
        -- 资源未返回有限时长时，按蓝图循环/持续系统处理，不人为按固定秒数重启。
        return false
    end

    local restartDelegate = nil
    restartDelegate = ObjectExtend.CreateDelegate(self, function()
        ObjectExtend.DestroyDelegate(restartDelegate)
        self._BehaviorParticleEffectRestartDelegate = nil
        if self._BehaviorParticleEffectComponent ~= emitterComponent
            or self._BehaviorParticleEffectType ~= effectType then
            return
        end
        self:StopBehaviorParticleEffect()
        self:PlayPetParticleEffect(effectType, true)
    end)
    self._BehaviorParticleEffectRestartDelegate = restartDelegate
    local timerOk, timerError = pcall(function()
        KismetSystemLibrary.K2_SetTimerDelegateForLua(restartDelegate, self, duration, false)
    end)
    if not timerOk then
        pcall(function() ObjectExtend.DestroyDelegate(restartDelegate) end)
        self._BehaviorParticleEffectRestartDelegate = nil
        ugcprint("【Pet+ScheduleBehaviorParticleRestart】持续粒子重播定时器创建失败，effectType=" .. tostring(effectType) .. ", error=" .. tostring(timerError))
    else
        ugcprint("【Pet+ScheduleBehaviorParticleRestart】已安排持续粒子重播，effectType=" .. tostring(effectType) .. ", duration=" .. tostring(duration))
    end
end

-- 客户端在宠物身上播放指定粒子；Clean 为持续特效，LevelUp/Work 为一次性特效。
function Pet:PlayPetParticleEffect(effectType, bPersistent)
    if self:HasAuthority() then
        return false
    end
    local particleSystem = self:LoadPetParticleSystem(effectType)
    if not particleSystem then
        return false
    end

    local rootComponent = nil
    local rootOk, rootResult = pcall(function() return self:K2_GetRootComponent() end)
    if rootOk then
        rootComponent = rootResult
    end
    if not rootComponent then
        --[[ output log disabled ]]
        return false
    end
    local persistent = bPersistent == true or bPersistent == 1 or tostring(bPersistent) == "true" -- 兼容 RPC/属性传入的布尔值
    local bAutoDestroy = not persistent -- 持续喂食/清洁由行为结束时手动销毁，一次性特效播放完自动销毁
    if persistent then
        -- 先清理旧护理粒子，再生成新的 Clean 组件，避免重复引用。
        self:StopBehaviorParticleEffect()
    end
    local particleScale = { X = 1, Y = 1, Z = 1 } -- 保持粒子资源蓝图中的原始尺寸，不叠加脚本缩放
    local particleRotation = effectType == "Clean"
        and { X = 0, Y = 0, Z = 180 }
        or { X = 0, Y = 0, Z = 0 }
    ugcprint("【Pet+PlayPetParticleEffect】开始生成粒子，effectType=" .. tostring(effectType)
        .. ", bPersistent=" .. tostring(persistent) .. ", bAutoDestroy=" .. tostring(bAutoDestroy)
        .. ", rotationZ=" .. tostring(particleRotation.Z))
    local spawnOk, emitterComponent = pcall(function()
        return UGCGameSystem.SpawnEmitterAttached(
            particleSystem,
            rootComponent,
            "None",
            { X = 0, Y = 0, Z = 0 },
            particleRotation,
            particleScale,
            EAttachLocation.KeepRelativeOffset,
            false
        )
    end)
    if not spawnOk or not emitterComponent then
        ugcprint("【Pet+PlayPetParticleEffect】粒子生成失败，effectType=" .. tostring(effectType) .. ", error=" .. tostring(emitterComponent))
        return false
    end

    if persistent then
        self._BehaviorParticleEffectComponent = emitterComponent
        self._CareParticleEffectComponent = emitterComponent
        self._BehaviorParticleEffectType = effectType
        self:ScheduleBehaviorParticleRestart(effectType, emitterComponent, particleSystem)
    end
    --[[ output log disabled ]]
    return true
end

-- 护理开始时按明确的护理类型切换粒子，避免客户端收到延迟 Behavior 事件后播放错误特效。
function Pet:SetCareParticleEffect(careType)
    if self:HasAuthority() then
        return false
    end
    local effectType = tostring(careType or "Feed") == "Clean" and "Clean" or nil
    self._CareParticleEffectType = effectType
    self._CareParticleEffectSuppressed = false
    self:StopBehaviorParticleEffect()
    if not effectType then
        -- 喂食仅播放宠物护理动作，不再生成 Eat 粒子。
        return false
    end
    return self:PlayPetParticleEffect(effectType, true)
end

-- 护理结束时立即停止粒子，并抑制尚未到达的旧 Behavior 事件重新生成特效。
function Pet:StopCareParticleEffect()
    if self:HasAuthority() then
        return
    end
    self._CareParticleEffectSuppressed = true
    self:StopBehaviorParticleEffect()
end

-- 按宠物 Behavior 同步喂食/清洁持续粒子。
function Pet:RefreshBehaviorParticleEffect(currentBehavior)
    if self:HasAuthority() then
        return
    end
    local behavior = tonumber(currentBehavior)
    if behavior == nil then
        behavior = tonumber(UGCAttributeSystem.GetGameAttributeValue(self, "Behavior")) or 0
    end
    if behavior == 4 then
        -- 喂食行为只播放护理动画，不再生成 Eat 粒子。
        self._CareParticleEffectType = nil
        self:StopBehaviorParticleEffect()
        return
    end
    local effectType = PET_BEHAVIOR_PARTICLE_EFFECT_MAP[behavior]
    if behavior ~= 4 and behavior ~= 5 then
        self._CareParticleEffectType = nil
        self._CareParticleEffectSuppressed = false
    elseif self._CareParticleEffectSuppressed then
        self:StopBehaviorParticleEffect()
        return
    elseif self._CareParticleEffectType then
        effectType = self._CareParticleEffectType
    end
    if not effectType then
        self:StopBehaviorParticleEffect()
        return
    end
    if self._BehaviorParticleEffectType == effectType and self._BehaviorParticleEffectComponent then
        return
    end
    self:StopBehaviorParticleEffect()
    self:PlayPetParticleEffect(effectType, true)
end

-- 服务端广播升级/打工完成的一次性宠物粒子给所有在线客户端。
function Pet:BroadcastPetParticleEffect(effectType)
    if not self:HasAuthority() then
        return false
    end
    local allPCs = UGCGameSystem.GetAllPlayerController() or {}
    local sentCount = 0
    for _, playerController in pairs(allPCs) do
        if playerController then
            local callOk = pcall(function()
                UnrealNetwork.CallUnrealRPC(
                    playerController,
                    playerController,
                    "FWDRPC_Call",
                    "ClientPlayPetParticleEffect",
                    self,
                    effectType
                )
            end)
            if callOk then
                sentCount = sentCount + 1
            end
        end
    end
    --[[ output log disabled ]]
    return sentCount > 0
end

-- 确保打工进度 3DUI 挂载（仅打工时显示）
function Pet:EnsureWorkPercentWidget()
    if self.WorkPercentInstanceIndex ~= nil then
        return
    end
    local workPercentFullPath = UGCGameSystem.GetUGCResourcesFullPath(WORK_PERCENT_PATH)
    if not workPercentFullPath then
        ugcprint("【Pet+EnsureWorkPercentWidget】错误: 无法获取WorkPercent路径")
        return
    end
    local workPercentOffset = self:GetHeadUIOffset(WORK_PERCENT_OFFSET, self.LastFinalScale)
    local ok, index = pcall(function()
        return UGCWidgetManagerSystem.AddObjectPositionUI(
            self,
            workPercentFullPath,
            workPercentOffset,
            true,
            true,
            false,
            true
        )
    end)
    --[[ output log disabled ]]
    if ok then
        self.WorkPercentInstanceIndex = index
        --[[ output log disabled ]]
    else
        ugcprint("【Pet+EnsureWorkPercentWidget】错误: 添加失败 - " .. tostring(index))
    end
end

-- 移除打工进度 3DUI
function Pet:RemoveWorkPercentWidget()
    if self.WorkPercentInstanceIndex ~= nil then
        pcall(function()
            UGCWidgetManagerSystem.RemoveObjectPositionUI(self, self.WorkPercentInstanceIndex)
        end)
        self.WorkPercentInstanceIndex = nil
    end
end

-- 移除助力头顶显示
function Pet:RemovePowerCharmWidget()
    --[[ output log disabled ]]
    --[[ output log disabled ]]


    if self.PowerUIInstanceIndex ~= nil then
        pcall(function()
            UGCWidgetManagerSystem.RemoveObjectPositionUI(self, self.PowerUIInstanceIndex)
        end)
        self.PowerUIInstanceIndex = nil
        self.PowerUIInstance = nil
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
end

-- 确保助力头顶显示（可助力/已助力）；ShowSelf=false，默认不显示，由业务事件控制显隐
function Pet:EnsurePowerCharmWidget()
    --[[ output log disabled ]]
    --[[ output log disabled ]]



    if self.PowerUIInstanceIndex ~= nil then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return
    end
    local powerUIFullPath = UGCGameSystem.GetUGCResourcesFullPath(PET_POWER_UI_PATH)
    if not powerUIFullPath then
        ugcprint("【Pet+EnsurePowerCharmWidget】错误: 无法获取PetPowerUI路径")
        ugcprint("【Pet+EnsurePowerCharmWidget】=== [挂载助力3DUI]完毕：失败 ===")
        return
    end
    --[[ output log disabled ]]
    local powerUIOffset = self:GetHeadUIOffset(PET_POWER_UI_OFFSET, self.LastFinalScale)
    local ok, index = pcall(function()
        return UGCWidgetManagerSystem.AddObjectPositionUI(
            self,
            powerUIFullPath,
            powerUIOffset,
            true,
            true,
            false,
            false
        )
    end)
    --[[ output log disabled ]]



    if ok then
        self.PowerUIInstanceIndex = index
        --[[ output log disabled ]]
    else
        ugcprint("【Pet+EnsurePowerCharmWidget】错误: 添加失败 - " .. tostring(index))
        ugcprint("【Pet+EnsurePowerCharmWidget】=== [挂载助力3DUI]完毕：失败 ===")
    end
end

-- 确保宠物名称UI显示（如果实例不存在则创建）
---@return nil
function Pet:EnsurePetDisplayWidget()
    -- ugcprint("【Pet+EnsurePetDisplayWidget】=== 开始确保宠物名称UI ===")
    -- ugcprint("【Pet+EnsurePetDisplayWidget】 HasAuthority=" .. tostring(self:HasAuthority()))
    
    if self.PetDisplayUIInstanceIndex ~= nil then
        -- ugcprint("【Pet+EnsurePetDisplayWidget】 已有实例，跳过")
        -- ugcprint("【Pet+EnsurePetDisplayWidget】=== 确保宠物名称UI完毕 ===")
        return
    end
    
    local displayUIFullPath = UGCGameSystem.GetUGCResourcesFullPath(PET_DISPLAY_UI_PATH)
    -- ugcprint("【Pet+EnsurePetDisplayWidget】 PET_DISPLAY_UI_PATH=" .. PET_DISPLAY_UI_PATH)
    -- ugcprint("【Pet+EnsurePetDisplayWidget】 完整路径=" .. tostring(displayUIFullPath))
    
    if displayUIFullPath then
        local petDisplayOffset = self:GetHeadUIOffset(PET_DISPLAY_UI_OFFSET, self.LastFinalScale)
        -- ugcprint("【Pet+EnsurePetDisplayWidget】 偏移量=(" .. tostring(petDisplayOffset.X) .. "," .. tostring(petDisplayOffset.Y) .. "," .. tostring(petDisplayOffset.Z) .. ")")
        
        local ok, index = pcall(function()
            return UGCWidgetManagerSystem.AddObjectPositionUI(
                self,
                displayUIFullPath,
                petDisplayOffset,
                true,
                true,
                false,
                true
            )
        end)
        
        if ok then
            self.PetDisplayUIInstanceIndex = index
            -- ugcprint("【Pet+EnsurePetDisplayWidget】 添加成功，index=" .. tostring(index))
        else
            ugcprint("【Pet+EnsurePetDisplayWidget】错误: 添加失败 - " .. tostring(index))
            ugcprint("【Pet+EnsurePetDisplayWidget】错误: 可能是PetNameUI蓝图配置了无效的HintUIType")
            ugcprint("【Pet+EnsurePetDisplayWidget】错误: 请检查PetNameUI蓝图的SkillHintUIConfig配置")
        end
    else
        ugcprint("【Pet+EnsurePetDisplayWidget】错误: displayUIFullPath为空")
    end
    
    -- ugcprint("【Pet+EnsurePetDisplayWidget】=== 确保宠物名称UI完毕 ===")
end

function Pet:RefreshHeadUIPosition(finalScale)
    --[[ output log disabled ]]
    --[[ output log disabled ]]



    self.LastFinalScale = tonumber(finalScale) or tonumber(self.LastFinalScale) or 1
    self:RemoveHeadDisplayWidget()
    self:EnsureHeadDisplayWidget()
    self:RefreshHeadDisplay(true)
    self:RemovePetDisplayWidget()
    self:EnsurePetDisplayWidget()
    -- 打工进度 3DUI：打工时重建，不打工时移除
    self:RemoveWorkPercentWidget()
    if self.IsWorking then
        self:EnsureWorkPercentWidget()
    end
    -- 助力 UI 禁止无条件重建：仅打工中 + 本地在 UI 范围 + 非主人 + 可助力 + 未助力
    self:RemovePowerCharmWidget()
    local shouldShowPower = false -- 是否满足助力 3DUI 业务显示条件
    if self.IsWorking and self._bLocalPlayerInUIRange then
        local localPC = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器
        if localPC then
            local isOwner = false -- 本地是否是宠物主人
            local ownerPawn = UGCActorComponentUtility.GetOwner(self)
            if ownerPawn then
                local ownerPC = UGCGameSystem.GetPlayerControllerByPlayerPawn(ownerPawn)
                if ownerPC and ownerPC == localPC then
                    isOwner = true
                end
            end
            local hasBoosted = PowerCharmManager.HasBoosted(self, localPC)
            local canBoost = PowerCharmManager.CanBoost(self, localPC)
            --[[ output log disabled ]]


            if (not isOwner) and (not hasBoosted) and canBoost then
                shouldShowPower = true
            end
        else
            --[[ output log disabled ]]
        end
    else
        --[[ output log disabled ]]
    end
    if shouldShowPower then
        self._bPendingShowPowerUI = true
        self:EnsurePowerCharmWidget()
        UGCEventSystem:SendEvent("ShowPetPowerUI", self)
        --[[ output log disabled ]]
    else
        UGCEventSystem:SendEvent("HidePetPowerUI", self)
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
end

-- 属性值变化处理：修改指定属性值后，根据四项状态（饥饿/清洁/健康/心情）判定并更新 CanWork、Sick、体型缩小/复原状态
---@param value number 属性变化量（正数为增加，负数为减少）
---@param Attribute string 属性名称（如 "Hunger"、"Cleanliness"、"HP"、"Mood"）
---@return boolean 始终返回true
function Pet:StatusChange(value, Attribute)
    --[[ output log disabled ]]

    if self:HasAuthority() then
        --[[ output log disabled ]]

        local numericValue = tonumber(value) -- 规范化后的属性变化量
        if numericValue == nil then
            ugcprint("【Pet+StatusChange】错误: value不是有效数字，拒绝修改 Attribute=" .. tostring(Attribute) .. ", value=" .. tostring(value))
            ugcprint("【Pet+StatusChange】=== [属性值变化处理]完毕：失败-value无效 ===")
            return false
        else
            --[[ output log disabled ]]
        end

        -- 变更前旧属性值
        local oldValue = 0
        local getOldOk, getOldResult = pcall(function()
            return UGCAttributeSystem.GetGameAttributeValue(self, Attribute)
        end)
        if getOldOk then
            oldValue = getOldResult or 0
            --[[ output log disabled ]]
        else
            ugcprint("【Pet+StatusChange】错误: 读取旧属性失败 Attribute=" .. tostring(Attribute) .. " err=" .. tostring(getOldResult))
            ugcprint("【Pet+StatusChange】=== [属性值变化处理]完毕：失败-旧值读取失败 ===")
            return false
        end

        local actualValue = numericValue -- 经过上限裁剪后实际提交给属性系统的变化量
        local maxAttributeName = nil -- 当前四项属性对应的宠物上限属性名
        local maxValue = nil -- 当前四项属性允许达到的最大值
        if Attribute == "HP" then
            maxAttributeName = "PetHealthMaxAdd"
        elseif Attribute == "Hunger" then
            maxAttributeName = "PetHungerMaxAdd"
        elseif Attribute == "Mood" then
            maxAttributeName = "PetMoodMaxAdd"
        elseif Attribute == "Cleanliness" then
            maxAttributeName = "PetCleanMaxAdd"
        else
            --[[ output log disabled ]]
        end

        if maxAttributeName then
            local maxOk, maxResult = pcall(function()
                return UGCAttributeSystem.GetGameAttributeValue(self, maxAttributeName)
            end)
            maxValue = maxOk and tonumber(maxResult) or nil
            if maxValue == nil or maxValue <= 0 then
                maxValue = 100
                --[[ output log disabled ]]
            else
                --[[ output log disabled ]]
            end

            local requestedValue = oldValue + numericValue -- 本次变化后的请求值
            if requestedValue > maxValue then
                actualValue = maxValue - oldValue
                --[[ output log disabled ]]
            else
                --[[ output log disabled ]]
            end
        end

        -- 通过官方属性系统叠加经过裁剪的属性变化量
        local addOk, addErr = pcall(function()
            UGCAttributeSystem.AddGameAttributeValue(self, Attribute, actualValue)
        end)
        if not addOk then
            ugcprint("【Pet+StatusChange】错误: 添加属性值失败 Attribute=" .. tostring(Attribute) .. " value=" .. tostring(actualValue) .. " err=" .. tostring(addErr))
            ugcprint("【Pet+StatusChange】=== [属性值变化处理]完毕：失败-添加属性失败 ===")
            return false
        end
        local currentValue = 0 -- 写入后的当前属性值
        local getCurrentOk, getCurrentResult = pcall(function()
            return UGCAttributeSystem.GetGameAttributeValue(self, Attribute)
        end)
        if getCurrentOk then
            currentValue = getCurrentResult or 0
            --[[ output log disabled ]]
        else
            ugcprint("【Pet+StatusChange】错误: 写入后读取属性失败 Attribute=" .. tostring(Attribute) .. " err=" .. tostring(getCurrentResult))
            currentValue = oldValue + actualValue
        end

        -- 读取四项核心状态
        local hunger = 0 -- 饥饿值
        local cleanliness = 0 -- 清洁值
        local health = 0 -- 健康值(HP)
        local mood = 0 -- 心情值
        local getStateOk, getStateErr = pcall(function()
            hunger = UGCAttributeSystem.GetGameAttributeValue(self, "Hunger") or 0
            cleanliness = UGCAttributeSystem.GetGameAttributeValue(self, "Cleanliness") or 0
            health = UGCAttributeSystem.GetGameAttributeValue(self, "HP") or 0
            mood = UGCAttributeSystem.GetGameAttributeValue(self, "Mood") or 0
        end)
        if getStateOk then
            --[[ output log disabled ]]
        else
            ugcprint("【Pet+StatusChange】错误: 读取四项状态失败 err=" .. tostring(getStateErr))
        end

        -- 体型缩小 / CanWork 判定
        if hunger < 30 and cleanliness < 30 and health < 30 then
            --[[ output log disabled ]]
            self:PreReduce(true)
        else
            --[[ output log disabled ]]
            self:PreReduce(false)
        end

        -- CanWork只在四项状态有任一项降到0时置为不可工作；大于0即可保持可工作。
        if hunger <= 0 or cleanliness <= 0 or health <= 0 or mood <= 0 then
            --[[ output log disabled ]]
            local setCanWorkOk, setCanWorkErr = pcall(function()
                UGCAttributeSystem.SetGameAttributeValue(self, "CanWork", 2)
            end)
            if not setCanWorkOk then
                ugcprint("【Pet+StatusChange】错误: 设置CanWork=2失败 err=" .. tostring(setCanWorkErr))
            end
        else
            --[[ output log disabled ]]
            local setCanWorkOk, setCanWorkErr = pcall(function()
                UGCAttributeSystem.SetGameAttributeValue(self, "CanWork", 1)
            end)
            if not setCanWorkOk then
                ugcprint("【Pet+StatusChange】错误: 设置CanWork=1失败 err=" .. tostring(setCanWorkErr))
            end
        end

        -- 健康状态切换
        local healhStatus = UGCAttributeSystem.GetGameAttributeValue(self, "HealhStatus") or 0 -- 健康状态标记
        --[[ output log disabled ]]
        if hunger < 60 or cleanliness < 60 then
            --[[ output log disabled ]]
            if healhStatus == 1 then
                --[[ output log disabled ]]
                self:PreHealth(true)
                UGCAttributeSystem.SetGameAttributeValue(self, "HealhStatus", 0)
            else
                --[[ output log disabled ]]
            end
        else
            --[[ output log disabled ]]
            if healhStatus == 0 then
                --[[ output log disabled ]]
                self:PreHealth(false)
                UGCAttributeSystem.SetGameAttributeValue(self, "HealhStatus", 1)
            else
                --[[ output log disabled ]]
            end
        end

        -- 生病标记
        if health < 60 then
            --[[ output log disabled ]]
            local setSickOk, setSickErr = pcall(function()
                UGCAttributeSystem.SetGameAttributeValue(self, "Sick", 2)
            end)
            if not setSickOk then
                ugcprint("【Pet+StatusChange】错误: 设置Sick=2失败 err=" .. tostring(setSickErr))
            end
        else
            --[[ output log disabled ]]
            local setSickOk, setSickErr = pcall(function()
                UGCAttributeSystem.SetGameAttributeValue(self, "Sick", 1)
            end)
            if not setSickOk then
                ugcprint("【Pet+StatusChange】错误: 设置Sick=1失败 err=" .. tostring(setSickErr))
            end
        end

        -- 缩小状态复原判定
        local reducing = 0 -- 是否处于缩小中
        local getReducingOk, getReducingErr = pcall(function()
            reducing = UGCAttributeSystem.GetGameAttributeValue(self, "Reducing") or 0
        end)
        if not getReducingOk then
            ugcprint("【Pet+StatusChange】错误: 读取Reducing失败 err=" .. tostring(getReducingErr))
        end
        local shouldReset = (hunger >= 90 and cleanliness >= 90 and health >= 90 and mood >= 90 and reducing == 1) -- 是否需要复原体型
        --[[ output log disabled ]]

        if shouldReset then
            --[[ output log disabled ]]
            UGCAttributeSystem.SetGameAttributeValue(self, "Reducing", 0)

            local level = 0 -- 宠物等级
            local getLevelOk, getLevelErr = pcall(function()
                level = UGCAttributeSystem.GetGameAttributeValue(self, "Level") or 1
            end)
            if not getLevelOk then
                ugcprint("【Pet+StatusChange】错误: 读取Level失败 err=" .. tostring(getLevelErr))
            end
            local newSize = (math.floor((level - 1) / 20) + 1) / 1.0 -- 按等级计算的体型
            --[[ output log disabled ]]

            local scaleOk, scaleErr = pcall(function()
                self:ApplyPetScale(newSize)
            end)
            if scaleOk then
                --[[ output log disabled ]]
            else
                ugcprint("【Pet+StatusChange】错误: ApplyPetScale失败 err=" .. tostring(scaleErr))
            end
        else
            --[[ output log disabled ]]
        end

        -- 若当前选中该宠物状态UI，刷新工作效率
        local ownerPlayer = UGCActorComponentUtility.GetOwner(self) -- 宠物归属玩家
        if ownerPlayer then
            --[[ output log disabled ]]
            local playerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(ownerPlayer) -- 归属玩家Controller
            if playerController and playerController.PetStateUI and playerController.PetStateUI.PetActor == self then
                --[[ output log disabled ]]
                self:CalculateWorkRates()
            else
                --[[ output log disabled ]]
            end
        else
            --[[ output log disabled ]]
        end

        --[[ output log disabled ]]
        return true
    else
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return true
    end
end

function Pet:OnPetHeadInfoConstructed(widget)
    --[[ output log disabled ]]
    if not widget then
        --[[ output log disabled ]]
        return
    end

    -- 拒绝 PetPowerUI 覆盖称号实例
    local className = tostring(widget)
    if string.find(className, "PetPowerUI", 1, true) then
        --[[ output log disabled ]]
        return
    end

    local targetPet = widget:GetTargetActor()
    if targetPet and targetPet ~= self then
        --[[ output log disabled ]]
        return
    end

    self.HeadDisplayInstance = widget
    self:RefreshHeadDisplay(true)
    --[[ output log disabled ]]
end

function Pet:OnExclusiveTitleConstructed(widget)
    self:OnPetHeadInfoConstructed(widget)
end

function Pet:SetHeadDisplayText(newText)
    if not self.HeadDisplayInstance then
        return false
    end

    -- 优先直接用 widget.title，再回退 GetSubWidget
    local titleWidget = self.HeadDisplayInstance.title
    if not titleWidget then
        titleWidget = UGCWidgetManagerSystem.GetSubWidget(self.HeadDisplayInstance, "title")
    end
    if not titleWidget then
        --[[ output log disabled ]]
        return false
    end

    titleWidget:SetText(newText)
    return true
end

function Pet:RefreshHeadDisplay(forceRefresh)
    local level = PetHeadDisplay.GetPetLevel(self)
    local displayText = PetHeadDisplay.BuildHeadDisplayTextByLevel(level)

    if not forceRefresh and self.LastDisplayLevel == level and self.LastDisplayText == displayText then
        return
    end

    self.LastDisplayLevel = level
    self.LastDisplayText = displayText
    self:SetHeadDisplayText(displayText)
end

function Pet:StartHeadDisplayWatch()
    if self.HeadDisplayWatchTimer then
        UGCGameSystem.ClearTimer(self, self.HeadDisplayWatchTimer)
        self.HeadDisplayWatchTimer = nil
    end

    self.HeadDisplayWatchTimer = UGCGameSystem.SetTimer(self, function()
        self:RefreshHeadDisplay(false)
    end, HEAD_DISPLAY_REFRESH_INTERVAL, true)
end

function Pet:ApplyBehaviorFollowState()
    --[[ output log disabled ]]
    if not self:HasAuthority() then
        --[[ output log disabled ]]
        return
    end
    local behavior = tonumber(AttributeHelper.getValue(self, "Behavior")) or 1
    local bb = AIBlueprintHelperLibrary.GetBlackboard(self)
    --[[ output log disabled ]]
    if behavior == 1 then
        -- 跟随模式：启用移动 + 重启行为树（确保巡逻不会覆盖跟随）
        --[[ output log disabled ]]
        -- 先停止当前行为树，确保清除巡逻等残留状态
        pcall(function()
            UGCGenericCharacterSystem.StopBehavior(self, "StopBeforeFollow")
            --[[ output log disabled ]]
        end)
        -- 启用移动能力
        pcall(function()
            UGCGenericCharacterSystem.EnableMovement(self)
            --[[ output log disabled ]]
        end)
        -- 重新运行行为树
        pcall(function()
            UGCGenericCharacterSystem.RunBehavior(self, PET_BEHAVIOR_TREE_PATH)
            --[[ output log disabled ]]
        end)
        -- 设置跟随目标
        if bb then
            local owner = self:GetOwner()
            bb:SetValueAsObject("Target", owner)
            --[[ output log disabled ]]
        else
            ugcprint("【Pet+ApplyBehaviorFollowState】错误: Blackboard为空，无法设置Target")
        end
        --[[ output log disabled ]]
    else
        -- 非跟随模式（空闲/打工）：停止行为树 + 禁用移动
        --[[ output log disabled ]]
        -- 停止行为树（完全停止，巡逻不会触发）
        pcall(function()
            UGCGenericCharacterSystem.StopBehavior(self, "NonFollowMode")
            --[[ output log disabled ]]
        end)
        -- 清空黑板的跟随目标
        if bb then
            bb:SetValueAsObject("Target", nil)
            --[[ output log disabled ]]
        else
            ugcprint("【Pet+ApplyBehaviorFollowState】错误: Blackboard为空，跳过设置Target")
        end
        -- 禁用移动能力
        pcall(function()
            UGCGenericCharacterSystem.DisableMovement(self)
            --[[ output log disabled ]]
        end)
        -- 强制停止当前移动
        pcall(function()
            UGCGenericCharacterSystem.StopMove(self)
            --[[ output log disabled ]]
        end)
        -- CharacterMovement速度归零
        pcall(function()
            local moveComp = self.CharacterMovement -- 宠物蓝图已有的移动组件
            if moveComp then
                moveComp:SetVelocity({ X = 0, Y = 0, Z = 0 })
                --[[ output log disabled ]]
            end
        end)
        --[[ output log disabled ]]
    end
end

function Pet:BindBehaviorFollowListener()
    if not self:HasAuthority() or self.BehaviorChangedDelegate then
        return self.BehaviorChangedDelegate
    end

    self.BehaviorChangedDelegate = AttributeHelper.onChange(self, "Behavior", function()
        self:ApplyBehaviorFollowState()
    end)

    return self.BehaviorChangedDelegate
end

function Pet:BindBehaviorParticleEffectListener()
    if self:HasAuthority() or self.BehaviorParticleChangedDelegate then
        return self.BehaviorParticleChangedDelegate
    end
    local delegateOk, delegate = pcall(function()
        return UGCAttributeSystem.AddGameAttributeChangedDelegate(self, "Behavior", function(_, _, currentValue)
            self:RefreshBehaviorParticleEffect(currentValue)
        end)
    end)
    if delegateOk then
        self.BehaviorParticleChangedDelegate = delegate
        self:RefreshBehaviorParticleEffect()
    else
        ugcprint("【Pet+BindBehaviorParticleEffectListener】Behavior粒子监听注册失败，error=" .. tostring(delegate))
    end
    return self.BehaviorParticleChangedDelegate
end

function Pet:RPC_StartWork(bool)
    --[[ output log disabled ]]
    -- 客户端需要同步打工状态，体型变化重建头顶 UI 时才能恢复进度条。
    self.IsWorking = bool == true or bool == 1 or tostring(bool) == "true"
    local clientHasAuthority = self:HasAuthority() -- 当前宠物是否处于服务端权威侧
    ugcprint("【Pet+RPC_StartWork】入口: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(clientHasAuthority) .. ", bool=" .. tostring(bool) .. ", IsWorking=" .. tostring(self.IsWorking))
    if self.IsWorking then
        local restoreGravityOk, restoreGravityError = pcall(function() -- 客户端恢复打工宠物重力的执行结果
            local moveComp = self.CharacterMovement -- 宠物蓝图已有的客户端移动组件
            self:K2_DetachFromActor(1, 1, 1)
            self:SetActorEnableCollision(true)
            self:SetReplicateMovement(true)
            if moveComp then
                moveComp.GravityScale = 1
                moveComp:SetMovementMode(3)
                moveComp:SetVelocity({ X = 0, Y = 0, Z = 0 })
                ugcprint("【Pet+RPC_StartWork】关键数据: 客户端游乐设施状态已清理, GravityScale=" .. tostring(moveComp.GravityScale) .. ", MovementMode=" .. tostring(moveComp.MovementMode))
            else
                ugcprint("【Pet+RPC_StartWork】错误: 客户端未找到UCharacterMovementComponent")
            end
        end)
        if not restoreGravityOk then
            ugcprint("【Pet+RPC_StartWork】错误: 客户端恢复重力失败, error=" .. tostring(restoreGravityError))
        end
    else
        ugcprint("【Pet+RPC_StartWork】分支: IsWorking=false，不执行打工重力恢复")
    end
    self.AnimTimer = UGCGameSystem.SetTimer(self, function()
        local playOk, playResult = self:PlayWorkAnimation()
        if not playOk then
            ugcprint("[Pet+RPC_StartWork] 动画播放失败: " .. tostring(playResult))
        end
    end, 3, true)
    pcall(function() table.insert(self.RuntimeTimerHandles, self.AnimTimer) end)
    -- ugcprint("[Pet+RPC_StartWork] 完成, AnimTimer=" .. tostring(self.AnimTimer))

    -- 客户端进度模拟：每1s递增（引擎SetTimer最小间隔1s）
    self._WorkProgress = 0
    self:EnsureWorkPercentWidget()
    local okCreate, errCreate = pcall(function()
        if self._WorkProgressTimer then
            UGCGameSystem.ClearTimer(self, self._WorkProgressTimer)
            self._WorkProgressTimer = nil
        end
        local petWorkTimeReduceTotal = 0
        local pc = UGCGameSystem.GetLocalPlayerController()
        if pc and pc.Pawn then
            petWorkTimeReduceTotal = UGCAttributeSystem.GetGameAttributeValue(pc.Pawn, "PetWorkTimeReduceTotal") or 0
        end
        local workDuration = math.max(15 - petWorkTimeReduceTotal, 1)
        local increment = 1.0 / workDuration
        self._WorkProgressTimer = UGCGameSystem.SetTimer(self, function()
            self._WorkProgress = math.min((self._WorkProgress or 0) + increment, 1.0)
            --[[ output log disabled ]]
        end, 1.0, true)
        --[[ output log disabled ]]
    end)
    if not okCreate then
        ugcprint("【Pet+EnsureWorkPercentWidget】进度Timer创建失败: " .. tostring(errCreate))
    end
end

function Pet:StartWork(workArea, count)
    --[[ output log disabled ]]
    --[[ output log disabled ]]

    if self:HasAuthority() then
        -- 如果宠物已在打工状态，原地重新开始（不清除位置）
        local wasWorking = self.IsWorking
    if wasWorking then
        --[[ output log disabled ]]
        -- 仅清除定时器，不传送位置
        pcall(function() UGCGameSystem.ClearTimer(self, self.SetWorkTimer) end)
        pcall(function() UGCGameSystem.ClearTimer(self, self.SetModeTimer) end)
        pcall(function() UGCGameSystem.ClearTimer(self, self.AnimTimer) end)
        self.SetWorkTimer = nil
        self.SetModeTimer = nil
        self.AnimTimer = nil
        self.TimerCount = 0.0
        UGCAttributeSystem.SetGameAttributeValue(self, "WorkCount", 0)
        UGCAttributeSystem.SetGameAttributeValue(self, "WorkYou", 0)
    else
        --[[ output log disabled ]]
    end

    if not workArea then
        ugcprint("[Pet+StartWork] 错误: workArea为nil")
        return
    end
    --[[ output log disabled ]]

    self.PlayerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(self:GetOwner())
    --[[ output log disabled ]]
    
    local workingLevel = (math.floor((UGCAttributeSystem.GetGameAttributeValue(self, "Level") ) / 10) + 1) / 1.0
    --[[ output log disabled ]]

    if workingLevel < workArea.Level then
        UnrealNetwork.CallUnrealRPC(self.PlayerController, self.PlayerController, "FWDRPC_Call", "ClientDengjibuzou", 1)
        --[[ output log disabled ]]
        return
    end

    --[[ output log disabled ]]
    UnrealNetwork.CallUnrealRPC(self.PlayerController, self, "RPC_StartWork", "true")
    --[[ output log disabled ]]

        -- 服务端属性、定时器、位置与附近玩家通知流程
        --[[ output log disabled ]]
        local SupremeAreaValue = 0
        if workArea.IsSupremeArea == true or tonumber(workArea.IsSupremeArea) == 1 then
            SupremeAreaValue = 1
            --[[ output log disabled ]]
        else
            SupremeAreaValue = 0
            --[[ output log disabled ]]
        end
        --[[ output log disabled ]]
        local setAttrOk, setAttrErr = pcall(function()
            UGCAttributeSystem.SetGameAttributeValue(self, "Behavior", 3)
            UGCAttributeSystem.SetGameAttributeValue(self, "WorkCount", tonumber(count) or 0)
            UGCAttributeSystem.SetGameAttributeValue(self, "BaseWorkGold", tonumber(workArea.BaseWorkGold) or 0)
            UGCAttributeSystem.SetGameAttributeValue(self, "BaseWorkExp", tonumber(workArea.BaseWorkExp) or 0)
            UGCAttributeSystem.SetGameAttributeValue(self, "IsSupremeArea", SupremeAreaValue)
            UGCAttributeSystem.SetGameAttributeValue(self, "WorkingLevel", tonumber(workArea.WorkingLevel) or 1)
            UGCAttributeSystem.SetGameAttributeValue(self, "WorkYou", 1)
            UGCAttributeSystem.SetGameAttributeValue(self, "WorkingPercent", 0)
        end)
        --[[ output log disabled ]]
        if setAttrOk then
            --[[ output log disabled ]]
        else
            ugcprint("【Pet+StartWork】错误: " .. tostring(setAttrErr))
        end
        --[[ output log disabled ]]
        
        --[[ output log disabled ]]
        self:ApplyBehaviorFollowState()
        
        --[[ output log disabled ]]
        pcall(function()
            local moveComp = self.CharacterMovement -- 宠物蓝图已有的移动组件
            if moveComp then
                moveComp:SetVelocity({ X = 0, Y = 0, Z = 0 })
                --[[ output log disabled ]]
            end
        end)

        --[[ output log disabled ]]
        
        self.WorkArea = workArea
        self.TimerCount = 0.0
        --[[ output log disabled ]]

        -- 根据工作区当前宠物数计算环形位置（3圈×6个=最多18只）
        -- 三圈半径：150（内圈）、290（中圈）、435（外圈，直径870封顶）
        -- 放在Behavior设置之后，避免AI行为树覆盖旋转
        -- 不在打工中才修改位置和旋转（重新开始时不移动）
        if not wasWorking then
        local transformW = UGCActorComponentUtility.GetActorTransform(workArea).Translation
        local centerX = transformW.X
        local centerY = transformW.Y
        local centerZ = transformW.Z
        local petIndex = (workArea.SelfPetCount or 0) + 1  -- 当前是第几只宠物（从1开始）
        --[[ output log disabled ]]
        local radii = {300,450,600}
        local circleIndex = math.min(math.floor((petIndex - 1) / 6) + 1, 3)
        local posInCircle = (petIndex - 1) % 6
        local angleRad = math.rad(posInCircle * 60)
        --[[ output log disabled ]]
        local posX = centerX + radii[circleIndex] * math.cos(angleRad)
        local posY = centerY + radii[circleIndex] * math.sin(angleRad)
        --[[ output log disabled ]]
        local restoreGravityOk, restoreGravityError = pcall(function() -- 服务端清理游乐设施状态并恢复重力的执行结果
            local moveComp = self.CharacterMovement -- 宠物蓝图已有的服务端移动组件
            self:K2_DetachFromActor(1, 1, 1)
            self:SetActorEnableCollision(true)
            self:SetReplicateMovement(true)
            UGCGenericCharacterSystem.EnableMovement(self)
            if moveComp then
                moveComp.GravityScale = 1
                moveComp:SetMovementMode(3)
                moveComp:SetVelocity({ X = 0, Y = 0, Z = 0 })
                ugcprint("【Pet+StartWork】关键数据: 服务端游乐设施状态已清理, self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", GravityScale=" .. tostring(moveComp.GravityScale) .. ", MovementMode=" .. tostring(moveComp.MovementMode))
            else
                ugcprint("【Pet+StartWork】错误: 服务端未找到CharacterMovement, self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()))
            end
        end)
        if not restoreGravityOk then
            ugcprint("【Pet+StartWork】错误: 服务端清理游乐设施状态失败, self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", error=" .. tostring(restoreGravityError))
        end
        self:K2_SetActorLocation({ X = posX, Y = posY, Z = centerZ }, false)
        --[[ output log disabled ]]
        local alignWorkBottomOk = self:PreserveBottomAtZ(centerZ) -- 将不同体型宠物底部对齐到打工区高度
        --[[ output log disabled ]]
        ugcprint("【Pet+StartWork】关键数据: 打工落点校正完成, alignWorkBottomOk=" .. tostring(alignWorkBottomOk) .. ", targetZ=" .. tostring(centerZ))
        -- 旋转宠物朝向工作区中心（手动计算atan2，math.atan2在UGC Lua中不存在）
        local dx = centerX - posX
        local dy = centerY - posY
        --[[ output log disabled ]]
        local dirToCenter = 0
        if dx == 0 and dy == 0 then
            dirToCenter = 0
        elseif dx == 0 then
            dirToCenter = dy > 0 and 90 or -90
        else
            dirToCenter = math.deg(math.atan(dy / dx))
            if dx < 0 then
                dirToCenter = dirToCenter + 180
            end
        end
        -- ugcprint("[Pet+StartWork] 计算朝向结果: dirToCenter=" .. tostring(dirToCenter))
        local setRotOk, setRotErr = pcall(function()
            self:K2_SetActorRotation({ Roll = 0, Pitch = 0, Yaw = dirToCenter }, true)
        end)
        -- ugcprint("[Pet+StartWork] K2_SetActorRotation: ok=" .. tostring(setRotOk) .. ", err=" .. tostring(setRotErr))
        -- ugcprint("[Pet+StartWork] 工作区位置计算: 第" .. tostring(petIndex) .. "只宠物, 第" .. tostring(circleIndex) .. "圈, 位置" .. tostring(posInCircle) .. ", 半径" .. tostring(radii[circleIndex]) .. ", pos=(" .. string.format("%.1f", posX) .. ", " .. string.format("%.1f", posY) .. ", " .. string.format("%.1f", centerZ) .. "), 朝向=" .. string.format("%.1f", dirToCenter))
        end
        self.IsWorking = true

        -- 60秒间隔检查体型复原
        -- ugcprint("[Pet+StartWork] 步骤2: 创建SetModeTimer")
        local setModeOk, setModeErr = pcall(function()
            self.SetModeTimer = UGCGameSystem.SetTimer(self, function()
                self:CheckResetSize()
            end, 60, true)
        end)
        -- ugcprint("[Pet+StartWork] 步骤2完成, ok=" .. tostring(setModeOk) .. ", timer=" .. tostring(self.SetModeTimer))

        -- ugcprint("[Pet+StartWork] 步骤3: table.insert SetModeTimer")
        if type(self.RuntimeTimerHandles) ~= "table" then
            -- ugcprint("【Pet+StartWork】分支: RuntimeTimerHandles不是table，重新初始化定时器数组")
            self.RuntimeTimerHandles = {}
        else
            -- ugcprint("【Pet+StartWork】分支: RuntimeTimerHandles是table，可插入SetModeTimer")
        end
        local insertModeOk, insertModeErr = pcall(function()
            table.insert(self.RuntimeTimerHandles, self.SetModeTimer)
        end)
        -- ugcprint("[Pet+StartWork] 步骤3完成, ok=" .. tostring(insertModeOk) .. ", err=" .. tostring(insertModeErr))

        -- 0.6秒间隔更新打工进度
        -- ugcprint("[Pet+StartWork] 步骤4: 创建SetWorkTimer")
        local setWorkOk, setWorkErr = pcall(function()
            self.SetWorkTimer = UGCGameSystem.SetTimer(self, function()
                self:Timer()
            end, 0.6, true)
        end)
        -- ugcprint("[Pet+StartWork] 步骤4完成, ok=" .. tostring(setWorkOk) .. ", timer=" .. tostring(self.SetWorkTimer))

        -- ugcprint("[Pet+StartWork] 步骤5: table.insert SetWorkTimer")
        if type(self.RuntimeTimerHandles) ~= "table" then
            -- ugcprint("【Pet+StartWork】分支: RuntimeTimerHandles不是table，重新初始化定时器数组")
            self.RuntimeTimerHandles = {}
        else
            -- ugcprint("【Pet+StartWork】分支: RuntimeTimerHandles是table，可插入SetWorkTimer")
        end
        local insertWorkOk, insertWorkErr = pcall(function()
            table.insert(self.RuntimeTimerHandles, self.SetWorkTimer)
        end)
        -- ugcprint("[Pet+StartWork] 步骤5完成, ok=" .. tostring(insertWorkOk) .. ", err=" .. tostring(insertWorkErr))

        -- 工作区宠物计数+1
        pcall(function()
            if self.WorkArea then
                self.WorkArea.SelfPetCount = (self.WorkArea.SelfPetCount or 0) + 1
                -- ugcprint("[Pet+StartWork] 工作区宠物计数+1, 当前=" .. tostring(self.WorkArea.SelfPetCount))
            end
        end)

        --[[ output log disabled ]]
        local petLocation = self:K2_GetActorLocation()
        local petName = ""
        local ownerPawn = self.Player
        local ownerPC = ownerPawn and UGCGameSystem.GetPlayerControllerByPlayerPawn(ownerPawn) or self.PlayerController
        --[[ output log disabled ]]
        if ownerPC and ownerPC.WarehouseData then
            --[[ output log disabled ]]
            for _, data in ipairs(ownerPC.WarehouseData) do
                if data.PetActor == self then
                    petName = data.Name or ""
                    --[[ output log disabled ]]
                    break
                end
            end
        else
            --[[ output log disabled ]]
        end
        local allPCs = UGCGameSystem.GetAllPlayerController()
        --[[ output log disabled ]]
        if allPCs and petLocation then
            --[[ output log disabled ]]
            for _, pc in ipairs(allPCs) do
                if pc and pc ~= self.PlayerController then
                    local playerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(pc)
                    if playerPawn then
                        local playerLocation = playerPawn:K2_GetActorLocation()
                        if playerLocation then
                            local deltaX = (petLocation.X or 0) - (playerLocation.X or 0)
                            local deltaY = (petLocation.Y or 0) - (playerLocation.Y or 0)
                            local deltaZ = (petLocation.Z or 0) - (playerLocation.Z or 0)
                            local distance = math.sqrt(deltaX * deltaX + deltaY * deltaY + deltaZ * deltaZ)
                            local playerKey = tostring(pc)
                            local bInUITrigger = self._playersInUITrigger and self._playersInUITrigger[playerKey] ~= nil
                            --[[ output log disabled ]]
                            if distance <= 1667 then
                                --[[ output log disabled ]]
                                UnrealNetwork.CallUnrealRPC(pc, pc, "FWDRPC_Call", "ClientShowAllPetUIs", self, true, petName)
                            else
                                --[[ output log disabled ]]
                            end
                        else
                            ugcprint("【Pet+StartWork】错误: playerLocation为空, pc=" .. tostring(pc))
                        end
                    else
                        ugcprint("【Pet+StartWork】错误: 未找到玩家Pawn, pc=" .. tostring(pc))
                    end
                elseif pc then
                    --[[ output log disabled ]]
                else
                    --[[ output log disabled ]]
                end
            end
        else
            ugcprint("【Pet+StartWork】错误: allPCs或petLocation为空，无法通知附近玩家")
        end
        --[[ output log disabled ]]

        -- 通知宠物拥有者显示打工开始提示
        if self.PlayerController and petName ~= "" then
            --[[ output log disabled ]]
            UnrealNetwork.CallUnrealRPC(self.PlayerController, self.PlayerController, "FWDRPC_Call", "ClientShowTiShi", petName .. "开始打工")
            --[[ output log disabled ]]
        end

        -- 离线收益 UI 仅由登录结算 RPC 打开，打工开始时不显示零收益汇总
        local ownerPawn = self.Player -- 当前宠物拥有者 Pawn
        local ownerHasAuthority = ownerPawn and ownerPawn:HasAuthority() or false -- 拥有者 Pawn 是否为服务端权威实例
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    end
end

-- 检查并重置体型（公共方法，避免重复代码）
function Pet:CheckResetSize()
    local hunger = UGCAttributeSystem.GetGameAttributeValue(self, "Hunger")
    local cleanliness = UGCAttributeSystem.GetGameAttributeValue(self, "Cleanliness")
    local health = UGCAttributeSystem.GetGameAttributeValue(self, "HP")
    local mood = UGCAttributeSystem.GetGameAttributeValue(self, "Mood")
    local reducing = UGCAttributeSystem.GetGameAttributeValue(self, "Reducing")
    local Reset = (hunger >= 90 and cleanliness >= 90 and health >= 90 and mood >= 90 and reducing == 1)
    if Reset then
        -- ugcprint("[Pet+CheckResetSize] 体型复原触发")
        UGCAttributeSystem.SetGameAttributeValue(self, "Reducing", 0)
        local level = UGCAttributeSystem.GetGameAttributeValue(self, "Level")
        local newSize = (math.floor((level - 1) / 20) + 1) / 1.0
        pcall(function()
            self:ApplyPetScale(newSize)
        end)
        -- ugcprint("[Pet+CheckResetSize] 体型已复原至 " .. tostring(newSize))
    end
end

--- 根据宠物阶段编号获取基础模型缩放值。
---@param stageIndex number 宠物阶段编号，范围为1到5
---@return number 基础模型缩放值
function Pet:GetBaseModelScale(stageIndex)
    local safeStageIndex = math.floor(tonumber(stageIndex) or 1) -- 经过数值化和取整的阶段编号
    if safeStageIndex < 1 then
        --[[ output log disabled ]]
        safeStageIndex = 1
    elseif safeStageIndex > 5 then
        --[[ output log disabled ]]
        safeStageIndex = 5
    end
    local baseModelScale = PET_STAGE_BASE_SCALE_MAP[safeStageIndex] or 1.0 -- 当前阶段对应的基础模型缩放
    --[[ output log disabled ]]
    return baseModelScale
end

-- 计算最终缩放值 = 阶段基础模型缩放 + 宠物拥有者玩家的 PetSizeAddRate 属性
---@param stageIndex number 宠物阶段编号，范围为1到5
---@return number 最终缩放值
function Pet:GetFinalScale(stageIndex)
    local baseModelScale = self:GetBaseModelScale(stageIndex) -- 当前阶段的基础模型缩放
    local player = UGCActorComponentUtility.GetOwner(self) -- 宠物拥有者玩家Pawn
    local petSizeAddRate = 0 -- 玩家宠物体型加成比例
    if player then
        petSizeAddRate = tonumber(UGCAttributeSystem.GetGameAttributeValue(player, "PetSizeAddRate")) or 0
    else
        --[[ output log disabled ]]
    end
    local finalScale = baseModelScale + petSizeAddRate -- 叠加玩家体型加成后的最终模型缩放
    --[[ output log disabled ]]
    return finalScale
end

-- 读取宠物 Actor 当前包围盒的底部世界 Z，用于缩放时保持脚底锚点不变
---@param actor AActor 宠物 Actor
---@return number|nil 包围盒底部世界 Z；读取失败返回 nil
local function GetActorBottomZ(actor)
    --[[ output log disabled ]]
    local actorRef = actor -- 当前待读取包围盒的 Actor
    if not actorRef then
        ugcprint("【Pet+GetActorBottomZ】错误: actor为空，无法读取包围盒")
        ugcprint("【Pet+GetActorBottomZ】=== [读取Actor包围盒底部]完毕：失败-Actor为空 ===")
        return nil
    end

    local boundsOk, boundsOrigin, boundsExtent = pcall(function() -- GetActorBounds输出结果与异常保护
        return actorRef:GetActorBounds(false)
    end)
    if not boundsOk then
        ugcprint("【Pet+GetActorBottomZ】错误: GetActorBounds调用失败, error=" .. tostring(boundsOrigin))
        ugcprint("【Pet+GetActorBottomZ】=== [读取Actor包围盒底部]完毕：失败-API异常 ===")
        return nil
    end
    if not boundsOrigin or not boundsExtent then
        ugcprint("【Pet+GetActorBottomZ】错误: GetActorBounds未返回Origin或BoxExtent, origin=" .. tostring(boundsOrigin) .. ", extent=" .. tostring(boundsExtent))
        ugcprint("【Pet+GetActorBottomZ】=== [读取Actor包围盒底部]完毕：失败-输出为空 ===")
        return nil
    end

    local originZ = boundsOrigin.Z or boundsOrigin.z -- 包围盒原点世界 Z
    local extentZ = boundsExtent.Z or boundsExtent.z -- 包围盒 Z 半范围
    if type(originZ) ~= "number" or type(extentZ) ~= "number" then
        ugcprint("【Pet+GetActorBottomZ】错误: 包围盒Z字段不是number, originZ=" .. tostring(originZ) .. ", extentZ=" .. tostring(extentZ))
        ugcprint("【Pet+GetActorBottomZ】=== [读取Actor包围盒底部]完毕：失败-Z字段无效 ===")
        return nil
    end

    local bottomZ = originZ - extentZ -- 包围盒底部世界 Z
    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return bottomZ
end

-- 将缩放后的宠物 Actor 底部恢复到指定世界 Z，避免模型随体型放大向地面下沉
---@param actor AActor 宠物 Actor
---@param targetBottomZ number 缩放前应保持的底部世界 Z
---@return boolean 是否完成底部校正
local function PreserveActorBottomZ(actor, targetBottomZ)
    --[[ output log disabled ]]
    local actorRef = actor -- 当前待校正底部的 Actor
    local anchorZ = tonumber(targetBottomZ) -- 缩放前记录的底部世界 Z
    if not actorRef or not anchorZ then
        ugcprint("【Pet+PreserveActorBottomZ】错误: actor或targetBottomZ无效, actor=" .. tostring(actorRef) .. ", targetBottomZ=" .. tostring(targetBottomZ))
        ugcprint("【Pet+PreserveActorBottomZ】=== [保持宠物底部锚点]完毕：失败-参数无效 ===")
        return false
    end

    local currentBottomZ = GetActorBottomZ(actorRef) -- 缩放后的当前包围盒底部世界 Z
    if not currentBottomZ then
        ugcprint("【Pet+PreserveActorBottomZ】错误: 无法读取缩放后底部，停止位置校正")
        ugcprint("【Pet+PreserveActorBottomZ】=== [保持宠物底部锚点]完毕：失败-底部读取失败 ===")
        return false
    end

    local deltaZ = anchorZ - currentBottomZ -- 为保持底部不变需要补偿的世界 Z
    --[[ output log disabled ]]
    if math.abs(deltaZ) <= 0.1 then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
        return true
    end

    local locationOk, currentLocation = pcall(function() -- 当前Actor世界位置与异常保护
        return actorRef:K2_GetActorLocation()
    end)
    if not locationOk or not currentLocation then
        ugcprint("【Pet+PreserveActorBottomZ】错误: K2_GetActorLocation失败, error=" .. tostring(currentLocation))
        ugcprint("【Pet+PreserveActorBottomZ】=== [保持宠物底部锚点]完毕：失败-位置读取失败 ===")
        return false
    end

    local newLocation = { -- 保持XY不变并补偿世界Z的位置
        X = currentLocation.X or currentLocation.x or 0,
        Y = currentLocation.Y or currentLocation.y or 0,
        Z = (currentLocation.Z or currentLocation.z or 0) + deltaZ,
    }
    local moveOk, moveError = pcall(function() -- Actor位置校正与异常保护
        actorRef:K2_SetActorLocation(newLocation, false, nil, true)
    end)
    if not moveOk then
        ugcprint("【Pet+PreserveActorBottomZ】错误: K2_SetActorLocation底部校正失败, error=" .. tostring(moveError))
        ugcprint("【Pet+PreserveActorBottomZ】=== [保持宠物底部锚点]完毕：失败-位置校正异常 ===")
        return false
    end

    --[[ output log disabled ]]
    --[[ output log disabled ]]
    return true
end

-- 将宠物底部对齐到指定世界 Z，供打工区落位和缩放流程复用
---@param targetBottomZ number 目标底部世界 Z
---@return boolean 是否完成底部对齐
function Pet:PreserveBottomAtZ(targetBottomZ)
    --[[ output log disabled ]]
    local targetZ = tonumber(targetBottomZ) -- 目标底部世界 Z
    local alignOk = PreserveActorBottomZ(self, targetZ) -- 底部对齐结果
    --[[ output log disabled ]]
    ugcprint("【Pet+PreserveBottomAtZ】=== [对齐宠物底部]完毕：" .. (alignOk and "成功" or "失败") .. " ===")
    return alignOk
end

-- 统一应用宠物体型缩放（碰撞体 + AvatarDisplayProxy显示网格 + 所有骨骼网格兜底）
---@param baseScale number 宠物阶段编号
function Pet:ApplyPetScale(baseScale)
    --[[ output log disabled ]]
    local finalScale = self:GetFinalScale(baseScale) -- 叠加玩家加成后的最终缩放值
    local hasAuthority = self and self:HasAuthority() or false -- 当前宠物实例是否具有服务端权限
    local bottomAnchorZ = GetActorBottomZ(self) -- 缩放前的宠物底部世界 Z
    self.LastFinalScale = finalScale
    --[[ output log disabled ]]

    -- 1. 缩放根组件（控制碰撞体）
    local actorScaleOk, actorScaleError = pcall(function()
        self:SetActorScale3D({ X = finalScale, Y = finalScale, Z = finalScale })
    end)
    if actorScaleOk then
        --[[ output log disabled ]]
    else
        ugcprint("【Pet+ApplyPetScale】错误: Actor根缩放设置失败, error=" .. tostring(actorScaleError))
    end

    if hasAuthority then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
        local MeshClass = nil -- 客户端骨骼网格组件类型，用于兜底缩放
        local findClassOk, findClassError = pcall(function()
            MeshClass = UGCObjectUtility.FindClass("SkeletalMeshComponent")
        end)
        if findClassOk and MeshClass then
            --[[ output log disabled ]]
        else
            ugcprint("【Pet+ApplyPetScale】错误: 获取SkeletalMeshComponent类型失败, error=" .. tostring(findClassError))
        end

        local proxyOk, proxyComp = pcall(function()
            return self.AvatarDisplayProxyComp
        end) -- 显示代理组件读取结果与组件引用
        local meshScaled = false -- CachedMasterPoseComponent 是否已完成缩放
        if proxyOk and proxyComp then
            --[[ output log disabled ]]
            local masterOk, masterComp = pcall(function()
                return proxyComp.CachedMasterPoseComponent
            end) -- 显示网格弱指针读取结果与弱指针
            if masterOk and masterComp then
                --[[ output log disabled ]]
                local weakResolveOk, realMasterComp = pcall(function()
                    return UGCObjectUtility.GetObjectFromWeakObjectPtr(masterComp)
                end) -- 从弱指针解析出的实际显示组件与解析结果
                if weakResolveOk and realMasterComp then
                    --[[ output log disabled ]]
                    local compScaled = pcall(function()
                        realMasterComp:SetRelativeScale3D({ X = finalScale, Y = finalScale, Z = finalScale })
                    end) -- 显示组件方法缩放是否成功
                    if not compScaled then
                        ugcprint("【Pet+ApplyPetScale】分支: SetRelativeScale3D失败，尝试属性赋值兜底")
                        compScaled = pcall(function()
                            realMasterComp.RelativeScale3D = { X = finalScale, Y = finalScale, Z = finalScale }
                        end)
                    else
                        --[[ output log disabled ]]
                    end
                    if compScaled then
                        meshScaled = true
                        --[[ output log disabled ]]
                    else
                        ugcprint("【Pet+ApplyPetScale】错误: 显示组件缩放失败")
                    end
                elseif weakResolveOk then
                    --[[ output log disabled ]]
                else
                    ugcprint("【Pet+ApplyPetScale】错误: 显示组件弱指针解析失败，稍后重试")
                end
            else
                --[[ output log disabled ]]
            end
        else
            --[[ output log disabled ]]
        end

        if MeshClass then
            --[[ output log disabled ]]
            local listOk, compList = pcall(function()
                return self:GetComponentsByClass(MeshClass)
            end) -- 骨骼网格组件列表读取结果与列表
            if listOk and compList then
                local scaledCount = 0 -- 兜底缩放成功的骨骼网格组件数量
                for componentIndex, comp in ipairs(compList) do
                    if comp then
                        local fallbackScaleOk, fallbackScaleError = pcall(function()
                            comp:SetWorldScale3D({ X = finalScale, Y = finalScale, Z = finalScale })
                        end) -- 当前骨骼网格兜底缩放结果与错误
                        if fallbackScaleOk then
                            scaledCount = scaledCount + 1
                            --[[ output log disabled ]]
                        else
                            ugcprint("【Pet+ApplyPetScale】错误: 骨骼网格兜底缩放失败, componentIndex=" .. tostring(componentIndex) .. ", error=" .. tostring(fallbackScaleError))
                        end
                    else
                        --[[ output log disabled ]]
                    end
                end
                --[[ output log disabled ]]
            else
                ugcprint("【Pet+ApplyPetScale】错误: 获取骨骼网格组件列表失败")
            end
        else
            --[[ output log disabled ]]
        end

        if meshScaled then
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
            if self.ScaleRetryTimer then
                --[[ output log disabled ]]
                UGCGameSystem.ClearTimer(self, self.ScaleRetryTimer)
                self.ScaleRetryTimer = nil
            else
                --[[ output log disabled ]]
            end
            self.ScaleRetryTimer = UGCGameSystem.SetTimer(self, function()
                self:RetryScaleDisplayMesh(finalScale, 1)
            end, 1, false)
        end
        self:RefreshHeadUIPosition(finalScale)
    end
    if bottomAnchorZ then
        local preserveBottomOk = PreserveActorBottomZ(self, bottomAnchorZ) -- 缩放完成后的底部位置校正结果
        --[[ output log disabled ]]
    else
        ugcprint("【Pet+ApplyPetScale】错误: 缩放前无法读取底部锚点，跳过Z轴底部校正")
    end
    --[[ output log disabled ]]
end

-- 延迟重试缩放AvatarDisplayProxyComp的显示网格（处理CachedMasterPoseComponent延迟创建问题）
---@param finalScale number 目标缩放值
---@param retryCount number 当前重试次数
function Pet:RetryScaleDisplayMesh(finalScale, retryCount)
    --[[ output log disabled ]]
    local hasAuthority = self and self:HasAuthority() or false -- 当前宠物实例是否具有服务端权限
    local currentRetryCount = tonumber(retryCount) or 1 -- 当前缩放重试次数
    local retrySucceeded = false -- 本次是否成功缩放显示组件
    --[[ output log disabled ]]
    if hasAuthority then
        self.ScaleRetryTimer = nil
        --[[ output log disabled ]]
    elseif currentRetryCount > 5 then
        self.ScaleRetryTimer = nil
        ugcprint("【Pet+RetryScaleDisplayMesh】错误: 客户端显示组件连续5次未就绪，停止重试")
    else
        --[[ output log disabled ]]
        local retryBottomAnchorZ = GetActorBottomZ(self) -- 本次显示网格重试前的底部世界 Z
        local proxyOk, proxyComp = pcall(function()
            return self.AvatarDisplayProxyComp
        end) -- 显示代理组件读取结果与组件引用
        if proxyOk and proxyComp then
            --[[ output log disabled ]]
            local masterOk, masterComp = pcall(function()
                return proxyComp.CachedMasterPoseComponent
            end) -- 显示网格弱指针读取结果与弱指针
            if masterOk and masterComp then
                --[[ output log disabled ]]
                local weakResolveOk, realMasterComp = pcall(function()
                    return UGCObjectUtility.GetObjectFromWeakObjectPtr(masterComp)
                end) -- 弱指针解析出的实际显示组件与解析结果
                if weakResolveOk and realMasterComp then
                    --[[ output log disabled ]]
                    retrySucceeded = pcall(function()
                        realMasterComp:SetRelativeScale3D({ X = finalScale, Y = finalScale, Z = finalScale })
                    end)
                    if retrySucceeded then
                        self.ScaleRetryTimer = nil
                        --[[ output log disabled ]]
                    else
                        ugcprint("【Pet+RetryScaleDisplayMesh】分支: SetRelativeScale3D失败，尝试属性赋值")
                        retrySucceeded = pcall(function()
                            realMasterComp.RelativeScale3D = { X = finalScale, Y = finalScale, Z = finalScale }
                        end)
                        if retrySucceeded then
                            self.ScaleRetryTimer = nil
                            --[[ output log disabled ]]
                        else
                            ugcprint("【Pet+RetryScaleDisplayMesh】分支: 本次显示组件缩放失败")
                        end
                    end
                elseif weakResolveOk then
                    --[[ output log disabled ]]
                else
                    ugcprint("【Pet+RetryScaleDisplayMesh】错误: 显示组件弱指针解析失败")
                end
            else
                --[[ output log disabled ]]
            end
        else
            --[[ output log disabled ]]
        end
        if retrySucceeded then
            if retryBottomAnchorZ then
                local preserveRetryBottomOk = PreserveActorBottomZ(self, retryBottomAnchorZ) -- 重试缩放完成后的底部位置校正结果
                --[[ output log disabled ]]
            else
                ugcprint("【Pet+RetryScaleDisplayMesh】错误: 重试缩放前无法读取底部锚点，跳过Z轴底部校正")
            end
            --[[ output log disabled ]]
        else
            --[[ output log disabled ]]
            self.ScaleRetryTimer = UGCGameSystem.SetTimer(self, function()
                self:RetryScaleDisplayMesh(finalScale, currentRetryCount + 1)
            end, 1, false)
        end
    end
    if retrySucceeded then
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end
end

-- 注册PetSizeAddRate属性变化监听（含客户端重试机制，解决客户端Owner延迟复制问题）
function Pet:RegisterPetSizeAddRateDelegate()
    if self.PetSizeAddRateDelegate then
        -- ugcprint("[Pet+RegisterPetSizeAddRateDelegate] 已注册, 跳过")
        return
    end
    local owner = UGCActorComponentUtility.GetOwner(self)
    if owner then
        self.PetSizeAddRateDelegate = UGCAttributeSystem.AddGameAttributeChangedDelegate(owner, "PetSizeAddRate", function()
            local currentSize = UGCAttributeSystem.GetGameAttributeValue(self, "Size") or 1
            self:ApplyPetScale(currentSize)
            -- ugcprint("[Pet+PetSizeAddRateChanged] PetSizeAddRate变化, 已更新缩放, currentSize=" .. tostring(currentSize))
        end)
        -- ugcprint("[Pet+RegisterPetSizeAddRateDelegate] 注册成功, owner=" .. tostring(owner))
    else
        ugcprint("[Pet+RegisterPetSizeAddRateDelegate] 错误: Owner不可用, 1秒后重试")
        self.RegisterPetSizeAddRateRetry = UGCGameSystem.SetTimer(self, function()
            self.RegisterPetSizeAddRateRetry = nil
            self:RegisterPetSizeAddRateDelegate()
        end, 1, false)
    end
end

-- 服务端监听打工中的四项状态；任一状态降到0时立即结束打工。
function Pet:RegisterWorkStatusStopDelegates()
    if not self:HasAuthority() or self.WorkStatusStopDelegates then
        return
    end

    self.WorkStatusStopDelegates = {}
    local statusAttributes = { "Mood", "Cleanliness", "Hunger", "HP" }
    for _, attributeName in ipairs(statusAttributes) do
        local addOk, delegateOrError = pcall(function()
            return UGCAttributeSystem.AddGameAttributeChangedDelegate(self, attributeName, function(_, _, currentValue)
                if self.IsWorking ~= true or self._EndingWork then
                    return
                end

                local numericValue = tonumber(currentValue)
                if numericValue == nil then
                    numericValue = tonumber(UGCAttributeSystem.GetGameAttributeValue(self, attributeName))
                end
                if numericValue and numericValue <= 0 then
                    self._StopWorkReason = "StatusCritical"
                    local endOk, endError = pcall(function()
                        self:EndWork()
                    end)
                    if not endOk then
                        ugcprint("【Pet+WorkStatusChanged】状态归零后结束打工失败, Attribute=" .. tostring(attributeName) .. ", Error=" .. tostring(endError))
                    end
                end
            end)
        end)

        if addOk and delegateOrError then
            self.WorkStatusStopDelegates[attributeName] = delegateOrError
        else
            ugcprint("【Pet+RegisterWorkStatusStopDelegates】注册失败, Attribute=" .. tostring(attributeName) .. ", Error=" .. tostring(delegateOrError))
        end
    end
end

-- 计算并存储打工金倍率和经验倍率（无需参数，内部获取主人属性，仅服务端执行）
function Pet:CalculateWorkRates()
    --ugcprint("【Pet+CalculateWorkRates】=== 开始[计算宠物打工倍率] ===")
    local hasAuthority = self and self:HasAuthority() or false -- 宠物当前是否为服务端权威实例
    --[[ output log disabled ]]
    if hasAuthority then
        --ugcprint("【Pet+CalculateWorkRates】分支: 服务端开始计算宠物打工倍率")

    local player = UGCActorComponentUtility.GetOwner(self)
    if player then
        --ugcprint("【Pet+CalculateWorkRates】分支: 已获取宠物主人，继续计算倍率")

    -- 读取宠物基础属性
    local hunger = UGCAttributeSystem.GetGameAttributeValue(self, "Hunger") or 0
    local cleanliness = UGCAttributeSystem.GetGameAttributeValue(self, "Cleanliness") or 0
    local health = UGCAttributeSystem.GetGameAttributeValue(self, "HP") or 0
    local mood = UGCAttributeSystem.GetGameAttributeValue(self, "Mood") or 0
    local size = UGCAttributeSystem.GetGameAttributeValue(self, "Size") or 1
    local level = UGCAttributeSystem.GetGameAttributeValue(self, "Level") or 1
    local reducing = UGCAttributeSystem.GetGameAttributeValue(self, "Reducing") or 0
    local isSupremeAreaValue = UGCAttributeSystem.GetGameAttributeValue(self, "IsSupremeArea") or 0 -- 宠物离线前所在打工区的至尊区数值标记
    local isSupremeArea = tonumber(isSupremeAreaValue) == 1 -- 归一化后的至尊区布尔状态，避免Lua将数值0视为真
    -- ugcprint("[Pet+CalculateWorkRates] 宠物属性: hunger=" .. hunger .. ", clean=" .. cleanliness .. ", hp=" .. health .. ", mood=" .. mood .. ", size=" .. size .. ", level=" .. level .. ", reducing=" .. reducing .. ", isSupremeArea=" .. tostring(isSupremeArea))

    -- 读取玩家特权属性
    local monthlyCard = UGCAttributeSystem.GetGameAttributeValue(player, "MonthlyCard") or 0
    local seasonalCard = UGCAttributeSystem.GetGameAttributeValue(player, "SeasonalCard") or 0
    local advTrust = UGCAttributeSystem.GetGameAttributeValue(player, "AdvTrust") or 0
    local permTrust = UGCAttributeSystem.GetGameAttributeValue(player, "PermTrust") or 0
    local luxuryGiftBag = UGCAttributeSystem.GetGameAttributeValue(player, "LuxuryGiftBag") or 0
    local topGiftBag = UGCAttributeSystem.GetGameAttributeValue(player, "TopGiftBag") or 0
    local workIncome = UGCAttributeSystem.GetGameAttributeValue(player, "WorkIncome") or 0
    local workDouble = UGCAttributeSystem.GetGameAttributeValue(player, "WorkDouble") or 0
    local petWorkIncomeRateAdd = UGCAttributeSystem.GetGameAttributeValue(player, "PetWorkIncomeRateAdd") or 0
    -- ugcprint("[Pet+CalculateWorkRates] 玩家特权: monthlyCard=" .. monthlyCard .. ", seasonalCard=" .. seasonalCard .. ", advTrust=" .. advTrust .. ", permTrust=" .. permTrust .. ", luxuryGiftBag=" .. luxuryGiftBag .. ", topGiftBag=" .. topGiftBag .. ", workIncome=" .. workIncome .. ", workDouble=" .. tostring(workDouble) .. ", petWorkIncomeRateAdd=" .. tostring(petWorkIncomeRateAdd))

    local permGoldRate = 1.0
    local permExpRate = 1.0
    local otherGoldRate = 1.0
    local otherExpRate = 1.0

    -- 乘区A：永久特权加成；各种礼包卡
    if monthlyCard ~= 0 then
        permGoldRate = permGoldRate + 0.2
        permExpRate = permExpRate + 0.3
        -- ugcprint("[Pet+CalculateWorkRates] 月卡加成: permGoldRate=" .. permGoldRate .. ", permExpRate=" .. permExpRate)
    end
    if seasonalCard ~= 0 then
        permGoldRate = permGoldRate + 0.5
        permExpRate = permExpRate + 0.6
        -- ugcprint("[Pet+CalculateWorkRates] 季卡加成: permGoldRate=" .. permGoldRate .. ", permExpRate=" .. permExpRate)
    end
    if luxuryGiftBag == 1 then
        permGoldRate = permGoldRate + 0.3
        -- ugcprint("[Pet+CalculateWorkRates] 豪华礼包加成: permGoldRate=" .. permGoldRate)
    end
    if permTrust == 1 then
        permGoldRate = permGoldRate + 0.2
        -- ugcprint("[Pet+CalculateWorkRates] 永久信任加成: permGoldRate=" .. permGoldRate)
    end
    if topGiftBag == 1 and isSupremeArea then
        permGoldRate = permGoldRate + 0.0
        -- ugcprint("[Pet+CalculateWorkRIsPerfectes] 顶级礼包+至尊区加成: permGoldRate=" .. permGoldRate)
    end
    -- ugcprint("[Pet+CalculateWorkRates] 乘区A结束: permGoldRate=" .. permGoldRate .. ", permExpRate=" .. permExpRate)

    -- 乘区B：其他收益等级加成
    local levelBonus = (level - 1) * 0.02
    otherGoldRate = otherGoldRate + levelBonus
    otherExpRate = otherExpRate + levelBonus
    -- ugcprint("[Pet+CalculateWorkRates] 等级加成: levelBonus=" .. levelBonus .. ", otherGoldRate=" .. otherGoldRate .. ", otherExpRate=" .. otherExpRate)
    
    -- B2. 完美打工
    local isPerfect = hunger >= 90 and cleanliness >= 90 and health >= 90 and mood >= 90
    -- ugcprint("isPerfect=")
    if isPerfect then
        -- ugcprint("petcalculate perfect work")
        UGCAttributeSystem.SetGameAttributeValue(self, "IsPerfect", 1)
    else
        -- ugcprint("petcalculate not perfect work")
        UGCAttributeSystem.SetGameAttributeValue(self, "IsPerfect", 0)
    
    end
    
    -- ugcprint("[Pet+CalculateWorkRates] 完美打工判定: isPerfect=" .. tostring(isPerfect) .. " (hunger=" .. hunger .. ">=90, clean=" .. cleanliness .. ">=90, hp=" .. health .. ">=90, mood=" .. mood .. ">=90)")
    if isPerfect then
        local perfectGoldMul = 0.5
        local dayWorkCount = UGCAttributeSystem.GetGameAttributeValue(player, "DaylityPerfectWorkCount") or 0
        -- UGCAttributeSystem.SetGameAttributeValue(player, "DaylityPerfectWorkCount", dayWorkCount + 1)
        if seasonalCard ~= 0 then
            perfectGoldMul = math.max(perfectGoldMul, 1.5)
        end
        if topGiftBag == 1 and isSupremeArea then
            perfectGoldMul = math.max(perfectGoldMul, 2.0)
        end
        if size == 5 then
            perfectGoldMul = math.max(perfectGoldMul, 1.0)
        end
        otherGoldRate = otherGoldRate + perfectGoldMul
        -- ugcprint("[Pet+CalculateWorkRates] 完美打工加成: perfectGoldMul=" .. perfectGoldMul .. ", otherGoldRate=" .. otherGoldRate)
    end

    -- B3. 体型加成
    if size == 4 then
        otherExpRate = otherExpRate + 0.2
        -- ugcprint("[Pet+CalculateWorkRates] 体型4加成: otherExpRate=" .. otherExpRate)
    end
    if size == 5 then
        otherGoldRate = otherGoldRate + 0.3
        -- ugcprint("[Pet+CalculateWorkRates] 体型5加成: otherGoldRate=" .. otherGoldRate)
    end
    local nowSec = TimeUtils.GetCurrentTimeSec()
    local incomeDeadline = UGCAttributeSystem.GetGameAttributeValue(player, "WorkIncomeTime")
    -- B4. 打工收益卡
    if nowSec <= incomeDeadline then
        otherGoldRate = otherGoldRate + 0.5
        otherExpRate = otherExpRate + 0.5
        -- ugcprint("[Pet+CalculateWorkRates] 打工收益卡加成: otherGoldRate=" .. otherGoldRate .. ", otherExpRate=" .. otherExpRate)
    end

    -- B5. 高级托管卡
    if advTrust ~= 0 then
        otherExpRate = otherExpRate + 0.3
        -- ugcprint("[Pet+CalculateWorkRates] 高级托管卡加成: otherExpRate=" .. otherExpRate)
    end

    -- B6. 翻倍卡
    if workDouble and workDouble > 0 then
        otherGoldRate = otherGoldRate + 1
        otherExpRate = otherExpRate + 1
        -- ugcprint("[Pet+CalculateWorkRates] 翻倍卡加成: otherGoldRate=" .. otherGoldRate .. ", otherExpRate=" .. otherExpRate)
    end

    -- B7. 体型缩小惩罚
    if reducing == 1 then
        otherGoldRate = otherGoldRate - 0.5
        otherExpRate = otherExpRate - 0.5
        -- ugcprint("[Pet+CalculateWorkRates] 缩小惩罚: otherGoldRate=" .. otherGoldRate .. ", otherExpRate=" .. otherExpRate)
    end

    -- B8. 打工收益倍率加成属性（来自装备/道具等外部系统）
    if petWorkIncomeRateAdd ~= 0 then
        otherGoldRate = otherGoldRate + petWorkIncomeRateAdd
        otherExpRate = otherExpRate + petWorkIncomeRateAdd
        -- ugcprint("[Pet+CalculateWorkRates] 打工收益倍率加成: petWorkIncomeRateAdd=" .. tostring(petWorkIncomeRateAdd) .. ", otherGoldRate=" .. otherGoldRate .. ", otherExpRate=" .. otherExpRate)
    end
    -- ugcprint("[Pet+CalculateWorkRates] 乘区B结束: otherGoldRate=" .. otherGoldRate .. ", otherExpRate=" .. otherExpRate)

    local finalGoldRate = permGoldRate + otherGoldRate - 1
    local finalExpRate = permExpRate + otherExpRate - 1
    --ugcprint("【Pet+CalculateWorkRates】数据: player=" .. tostring(player) .. ", IsSupremeArea=" .. tostring(isSupremeArea) .. ", PermGoldRate=" .. tostring(permGoldRate) .. ", OtherGoldRate=" .. tostring(otherGoldRate) .. ", PermExpRate=" .. tostring(permExpRate) .. ", OtherExpRate=" .. tostring(otherExpRate) .. ", FinalGoldRate=" .. tostring(finalGoldRate) .. ", FinalExpRate=" .. tostring(finalExpRate))

    UGCAttributeSystem.SetGameAttributeValue(self, "GoldRate", finalGoldRate)
    UGCAttributeSystem.SetGameAttributeValue(self, "ExpRate", finalExpRate)
    --ugcprint("【Pet+CalculateWorkRates】分支: GoldRate与ExpRate属性写入成功")
    --ugcprint("【Pet+CalculateWorkRates】=== [计算宠物打工倍率]完毕：成功 ===")
    else
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    end
    else
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    end
end

local function GetCurrentTimeSec()
    return TimeUtils.GetCurrentTimeSec()
end

-- 打工进度更新定时器（实例级别，每个宠物独立计数）
-- 每次打工时长 = 15s - 宠物拥有者玩家的 PetWorkTimeReduceTotal 属性值（最低1秒）
function Pet:Timer()
    --[[ output log disabled ]]
    -- ugcprint("[Pet+Timer]=== 开始打工计时 ===")
    -- ugcprint("[Pet+Timer] HasAuthority=" .. tostring(self:HasAuthority()))

    -- SetGameAttributeValue是服务器API，仅在服务端执行打工结算
    if not self:HasAuthority() then
        -- ugcprint("[Pet+Timer] 非服务端，跳过结算逻辑")
        return
    end

    -- 获取宠物拥有者玩家，读取打工时间缩减属性
    local player = UGCActorComponentUtility.GetOwner(self)
    local petWorkTimeReduceTotal = 0
    if player then
        petWorkTimeReduceTotal = UGCAttributeSystem.GetGameAttributeValue(player, "PetWorkTimeReduceTotal") or 0
    end
    -- ugcprint("[Pet+Timer] player=" .. tostring(player) .. ", PetWorkTimeReduceTotal=" .. tostring(petWorkTimeReduceTotal))

    -- 基础打工时长15秒，减去缩减时间，最低保底1秒
    local workDuration = math.max(15 - petWorkTimeReduceTotal, 1)
    -- 每0.6秒的递增步长 = 0.6 / workDuration，使TimerCount在workDuration秒后达到1.0
    local increment = 0.6 / workDuration
    -- ugcprint("[Pet+Timer] workDuration=" .. tostring(workDuration) .. "s, increment=" .. tostring(increment))

    self.TimerCount = self.TimerCount + increment
    -- 用 TimerCount 作为进度值同步到客户端（每次 Tick 更新，与打工结算步调一致）
    UGCAttributeSystem.SetGameAttributeValue(self, "WorkingPercent", math.min(self.TimerCount, 1.0))
    --[[ output log disabled ]]

    if self.TimerCount >= 1.0 then
        self.TimerCount = self.TimerCount - 1.0

        -- 检查体型复原
        self:CheckResetSize()

        -- 结算本轮打工
        UGCGameSystem.SendModeCustomEvent("WorkGold", self)
        self:BroadcastPetParticleEffect("Work")
        -- ugcprint("[Pet+Timer] WorkGold事件已发送")

        -- 原子递减打工次数（使用AddGameAttributeValue替代Get+Set，避免pcall静默吞错导致永不终止）
        local workCountBefore = UGCAttributeSystem.GetGameAttributeValue(self, "WorkCount")
        -- ugcprint("[Pet+Timer] 递减前 WorkCount=" .. tostring(workCountBefore))
        local addOk, addErr = pcall(function()
            UGCAttributeSystem.AddGameAttributeValue(self, "WorkCount", -1)
        end)
        if not addOk then
            -- ugcprint("[Pet+Timer] AddGameAttributeValue WorkCount-1 失败: " .. tostring(addErr))
        end
        local workCountAfter = tonumber(UGCAttributeSystem.GetGameAttributeValue(self, "WorkCount")) or 0 -- 递减后的剩余打工次数
        -- ugcprint("[Pet+Timer] 递减后 WorkCount=" .. tostring(workCountAfter))

        local mood = UGCAttributeSystem.GetGameAttributeValue(self, "Mood") -- 打工结束前的宠物心情值
        local moodChangeOk, moodChangeResult = pcall(function()
            return self:StatusChange(-1, "Mood")
        end)
        if moodChangeOk and moodChangeResult ~= false then
            --[[ output log disabled ]]
        else
            ugcprint("【Pet+Timer】错误: 通过StatusChange扣除Mood失败，Before=" .. tostring(mood) .. ", Error=" .. tostring(moodChangeResult))
        end
        local canWorkAfter = tonumber(UGCAttributeSystem.GetGameAttributeValue(self, "CanWork")) or 0 -- StatusChange后宠物当前能否继续打工
        local hungerAfter = tonumber(UGCAttributeSystem.GetGameAttributeValue(self, "Hunger")) or 0 -- 结算后宠物饥饿值
        local cleanlinessAfter = tonumber(UGCAttributeSystem.GetGameAttributeValue(self, "Cleanliness")) or 0 -- 结算后宠物清洁值
        local healthAfter = tonumber(UGCAttributeSystem.GetGameAttributeValue(self, "HP")) or 0 -- 结算后宠物生命值
        local moodAfter = tonumber(UGCAttributeSystem.GetGameAttributeValue(self, "Mood")) or 0 -- 结算后宠物心情值
        local statusAllowsContinue = hungerAfter > 0 and cleanlinessAfter > 0 and healthAfter > 0 and moodAfter > 0 -- 打工中四项状态均大于0才允许继续
        if canWorkAfter == 2 and statusAllowsContinue then
            UGCAttributeSystem.SetGameAttributeValue(self, "CanWork", 1)
            canWorkAfter = 1
            --[[ output log disabled ]]
        end
        --[[ output log disabled ]]
        if (workCountAfter <= 0 or not statusAllowsContinue) and self.IsWorking == true then
            --[[ output log disabled ]]
            if not statusAllowsContinue then
                self._StopWorkReason = "StatusCritical"
            end
            self:EndWork()
        else
            --[[ output log disabled ]]
        end
    end
end

function Pet:EndWork()
    --[[ output log disabled ]]

    if self._EndingWork then
        return
    end
    self._EndingWork = true
    local stopWorkReason = self._StopWorkReason
    self._StopWorkReason = nil

    -- if not self.IsWorking then
    --     -- ugcprint("[Pet+EndWork] 当前未在打工，跳过")
    --     return
    -- end
    self.IsWorking = false
    -- 清除打工相关定时器（ClearTimer需要两个参数f: Object, TimerHandle）
    pcall(function() UGCGameSystem.ClearTimer(self, self.SetWorkTimer) end)
    pcall(function() UGCGameSystem.ClearTimer(self, self.SetModeTimer) end)
    pcall(function() UGCGameSystem.ClearTimer(self, self.AnimTimer) end)
    self.SetWorkTimer = nil
    self.SetModeTimer = nil
    self.AnimTimer = nil
    --[[ output log disabled ]]

    if self:HasAuthority() then
        -- 服务端：重置打工相关属性
        self.TimerCount = 0.0
        -- self.IsWorking = false
        UGCAttributeSystem.SetGameAttributeValue(self, "WorkCount", 0)
        UGCAttributeSystem.SetGameAttributeValue(self, "WorkYou", 0) -- 标记宠物不在打工
        UGCAttributeSystem.SetGameAttributeValue(self, "Behavior", 2)
        UGCAttributeSystem.SetGameAttributeValue(self, "WorkingPercent", 0)
        --[[ output log disabled ]]

        -- 传送宠物回出生点（与仓库手动终止保持一致）
        local TeleportLocation = {
            X = 22477.068359,
            Y = 33969.707031,
            Z = -802.678345
        }
        pcall(function()
            self:K2_SetActorLocation(TeleportLocation, false, false, false)
            --[[ output log disabled ]]
        end)

        -- 工作区宠物计数-1
        pcall(function()
            if self.WorkArea then
                local count = self.WorkArea.SelfPetCount or 0
                if count > 0 then
                    self.WorkArea.SelfPetCount = count - 1
                    --[[ output log disabled ]]
                else
                     --[[ output log disabled ]]
                end
            else
                 --[[ output log disabled ]]
            end
        end)

        --[[ output log disabled ]]
        --[[ output log disabled ]]
        if self._playersInUITrigger then
            for playerKey, pc in pairs(self._playersInUITrigger) do
                if pc then
                    local expectedKey = tostring(pc)
                    --[[ output log disabled ]]
                    if playerKey == expectedKey then
                        --[[ output log disabled ]]
                        UnrealNetwork.CallUnrealRPC(pc, pc, "FWDRPC_Call", "ClientNotifyWorkEnd", self)
                    else
                        --[[ output log disabled ]]
                    end
                else
                    ugcprint("【Pet+EndWork】错误: 范围记录中的玩家控制器为空, playerKey=" .. tostring(playerKey))
                end
            end
        else
            --[[ output log disabled ]]
        end
        if stopWorkReason == "StatusCritical" then
            local ownerPC = self.PlayerController
            if not ownerPC then
                local ownerPawn = self.Player or UGCActorComponentUtility.GetOwner(self)
                if ownerPawn then
                    ownerPC = UGCGameSystem.GetPlayerControllerByPlayerPawn(ownerPawn)
                end
            end
            if ownerPC then
                local petName = tostring(self.Name or "")
                if petName == "" then
                    petName = "宠物"
                end
                local notifyOk, notifyError = pcall(function()
                    UnrealNetwork.CallUnrealRPC(ownerPC, ownerPC, "FWDRPC_Call", "ClientShowStopWorkUI", petName)
                end)
                ugcprint("【Pet+EndWork】状态极差提示UI通知: petName=" .. petName .. ", ok=" .. tostring(notifyOk) .. ", error=" .. tostring(notifyError))
            else
                ugcprint("【Pet+EndWork】状态极差提示UI通知失败: 未找到宠物主人控制器")
            end
        end
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end

    -- 通知客户端结束动画
    pcall(function()
        local pc = self.PlayerController 
        if pc then
            UnrealNetwork.CallUnrealRPC(pc, self, "RPC_EndAnimer")
            --[[ output log disabled ]]
        end
    end)
    self._EndingWork = nil
    --[[ output log disabled ]]
end

function Pet:RPC_EndAnimer()
    ugcprint("[Pet+RPC_EndAnimer] 客户端结束动画")
    pcall(function()
        if self.AnimTimer then
            UGCGameSystem.ClearTimer(self, self.AnimTimer)
            self.AnimTimer = nil
            --[[ output log disabled ]]
        end
        self:StopWorkAnimation()
    end)
    -- 清理打工进度 3DUI 和进度模拟定时器
    pcall(function()
        self._WorkProgress = 0 -- 客户端进度缓存，结束打工时立即归零，避免下次绑定沿用100%
        self:RemoveWorkPercentWidget()
        if self._WorkProgressTimer then
            UGCGameSystem.ClearTimer(self, self._WorkProgressTimer)
            self._WorkProgressTimer = nil
        end
        --[[ output log disabled ]]
    end)
end

-- 健康值定时器控制（实例级别）
function Pet:PreHealth(condition)
    -- ugcprint("[Pet+PreHealth] condition=" .. tostring(condition))
    if condition then
         pcall(function()
            if self.HealthTimer then
                UGCGameSystem.ClearTimer(self, self.HealthTimer)
                self.HealthTimer = nil
                -- ugcprint("[Pet+PreHealth] HealthTimer已清除")
            end
        end)
        self.HealthTimer = UGCGameSystem.SetTimer(self, function()
            -- ugcprint("[Pet+HealthReduceTimer] 健康值衰减触发")
            local curHP = UGCAttributeSystem.GetGameAttributeValue(self, "HP") -- 健康衰减前的当前HP
            local hpChangeOk, hpChangeResult = pcall(function()
                return self:StatusChange(-0.2, "HP")
            end)
            if hpChangeOk and hpChangeResult ~= false then
                --[[ output log disabled ]]
            else
                ugcprint("【Pet+HealthReduceTimer】错误: 通过StatusChange扣除HP失败，Before=" .. tostring(curHP) .. ", Error=" .. tostring(hpChangeResult))
            end
        end, 10, true)
        pcall(function() table.insert(self.RuntimeTimerHandles, self.HealthTimer) end)
        -- ugcprint("[Pet+PreHealth] HealthTimer已创建")
    else
        pcall(function()
            if self.HealthTimer then
                UGCGameSystem.ClearTimer(self, self.HealthTimer)
                self.HealthTimer = nil
                -- ugcprint("[Pet+PreHealth] HealthTimer已清除")
            end
        end)
        self.HealthTimer = UGCGameSystem.SetTimer(self, function()
            -- ugcprint("[Pet+HealthReduceTimer] 健康值衰减触发")
            local curHP = UGCAttributeSystem.GetGameAttributeValue(self, "HP") -- 健康恢复前的当前HP
            local hpChangeOk, hpChangeResult = pcall(function()
                return self:StatusChange(0.2, "HP")
            end)
            if hpChangeOk and hpChangeResult ~= false then
                --[[ output log disabled ]]
            else
                ugcprint("【Pet+HealthReduceTimer】错误: 通过StatusChange增加HP失败，Before=" .. tostring(curHP) .. ", Error=" .. tostring(hpChangeResult))
            end
        end, 10, true)
        pcall(function() table.insert(self.RuntimeTimerHandles, self.HealthTimer) end)
        -- ugcprint("[Pet+PreHealth] HealthTimer已创建")
    end
end

-- 缩小定时器控制（实例级别）
function Pet:PreReduce(condition)
    -- ugcprint("[Pet+PreReduce] condition=" .. tostring(condition))
    if condition then
        pcall(function()
            if self.ReduceTimer then
                UGCGameSystem.ClearTimer(self, self.ReduceTimer)
                self.ReduceTimer = nil
            end
        end)
        self.ReduceTimer = UGCGameSystem.SetTimer(self, function()
            -- ugcprint("[Pet+ReduceTimer] 缩小触发")
            local Size = UGCAttributeSystem.GetGameAttributeValue(self, "Size")
            local NewSize = Size - 1
            if NewSize <= 0 then
                NewSize = 1
            end
            -- ugcprint("[Pet+ReduceTimer] Size=" .. tostring(Size) .. ", NewSize=" .. tostring(NewSize))
            pcall(function()
                self:ApplyPetScale(NewSize)
            end)
            UGCAttributeSystem.SetGameAttributeValue(self, "Size", NewSize)
        end, 3, false)
        pcall(function() table.insert(self.RuntimeTimerHandles, self.ReduceTimer) end)
        -- ugcprint("[Pet+PreReduce] ReduceTimer已创建")
    else
        pcall(function()
            if self.ReduceTimer then
                UGCGameSystem.ClearTimer(self, self.ReduceTimer)
                self.ReduceTimer = nil
                -- ugcprint("[Pet+PreReduce] ReduceTimer已清除")
            end
        end)
    end
end

-- 保持宠物饥饿度或清洁度定时器控制（实例级别）
function Pet:StatusKeep(Attribute, Condition)
    -- ugcprint("[Pet+StatusKeep] Attribute=" .. tostring(Attribute) .. ", Condition=" .. tostring(Condition))
    if not self.TimeDic then
        self.TimeDic = {}
    end
    local StatusTimer = self.TimeDic[Attribute]
    if Condition then
        if StatusTimer then
            pcall(function() UGCGameSystem.ClearTimer(self, StatusTimer) end)
        end
        local interval = (Attribute == "Hunger") and 360 or 480
        StatusTimer = UGCGameSystem.SetTimer(self, function()
            self:StatusChange(-5, Attribute)
        end, interval, true)
        self.TimeDic[Attribute] = StatusTimer
        pcall(function() table.insert(self.RuntimeTimerHandles, StatusTimer) end)
        -- ugcprint("[Pet+StatusKeep] " .. tostring(Attribute) .. "定时器已创建, 间隔=" .. tostring(interval))
    else
        pcall(function()
            if StatusTimer then
                UGCGameSystem.ClearTimer(self, StatusTimer)
                self.TimeDic[Attribute] = nil
                -- ugcprint("[Pet+StatusKeep] " .. tostring(Attribute) .. "定时器已清除")
            end
        end)
    end
end

-- 初始化
function Pet:ReceiveBeginPlay()
    self.Box.OnComponentBeginOverlap:Add(self.Box_OnComponentBeginOverlap, self);
	self.Box.OnComponentEndOverlap:Add(self.Box_OnComponentEndOverlap, self);
	self.UITrigger.OnComponentBeginOverlap:Add(self.UITrigger_OnComponentBeginOverlap, self);
	self.UITrigger.OnComponentEndOverlap:Add(self.UITrigger_OnComponentEndOverlap, self);
	self.UITrigger:SetCollisionEnabled(3)
    -- ugcprint("ReceiveBeginPlay 开始初始化")

    -- 初始化 Lua 运行时定时器数组，避免占用蓝图中名为 time 的 FTimerHandle 字段。
    self.RuntimeTimerHandles = {}
    -- ugcprint("【Pet+ReceiveBeginPlay】RuntimeTimerHandles已初始化")

    UGCPlayerState = UGCGameSystem.GetLocalPlayerState()
    if UGCPlayerState then
        self.Player = UGCPlayerState.PlayerPawn
    end
    self.Player = GetOwnerPawn(self)
    self.IsWorking = false
    self._playersInUITrigger = {} -- 记录当前处于UI触发器范围内的玩家控制器。
    self:RegisterWorkStatusStopDelegates()
    self.LastFinalScale = self:GetFinalScale(UGCAttributeSystem.GetGameAttributeValue(self, "Size") or 1)
    self:UpdateUIHight() -- 初始化UIHight属性（按宠物类型）
    self:BindBehaviorFollowListener()
    self:ApplyBehaviorFollowState()
    self:BindBehaviorParticleEffectListener()
    -- 名称/称号可在本地端预挂；助力 UI 禁止在 BeginPlay 常驻挂载（仅打工+可助力+范围内显示）
    self:EnsureHeadDisplayWidget()
    self:RefreshHeadDisplay(true)
    self:StartHeadDisplayWatch()
    self:EnsurePetDisplayWidget()
    --[[ output log disabled ]]

    local DelayDelegate = ObjectExtend.CreateDelegate(self,
        function()
            -- ugcprint("[Pet+ReceiveBeginPlay+DelayDelegate] 延迟初始化开始")

            -- 步骤1: 创建饥饿值定时器
            -- ugcprint("[Pet+ReceiveBeginPlay+DelayDelegate] 步骤1: 创建HungerTimer")
            pcall(function()
                self.HungerTimer = UGCGameSystem.SetTimer(self,
                    function() self:StatusChange(-0.14, "Hunger") end, 10, true)
                if self.RuntimeTimerHandles then
                    table.insert(self.RuntimeTimerHandles, self.HungerTimer)
                end
                -- ugcprint("【Pet+ReceiveBeginPlay】HungerTimer已加入RuntimeTimerHandles")
            end)

            -- 步骤2: 创建清洁度定时器
            -- ugcprint("[Pet+ReceiveBeginPlay+DelayDelegate] 步骤2: 创建CleanTimer")
            pcall(function()
                self.CleanTimer = UGCGameSystem.SetTimer(self,
                    function() self:StatusChange(-0.1, "Cleanliness") end, 10, true)
                if self.RuntimeTimerHandles then
                    table.insert(self.RuntimeTimerHandles, self.CleanTimer)
                end
                -- ugcprint("[Pet+ReceiveBeginPlay+DelayDelegate] CleanTimer已创建, id=" .. tostring(self.CleanTimer))
            end)

            -- 步骤3: 获取玩家拥有者（服务端用GetOwner，客户端用GetOwnerPawn兜底）
            -- ugcprint("[Pet+ReceiveBeginPlay+DelayDelegate] 步骤3: 获取玩家拥有者, 当前self.Player=" .. tostring(self.Player))
            pcall(function()
                local owner = UGCActorComponentUtility.GetOwner(self)
                if owner then
                    self.Player = owner
                    -- ugcprint("[Pet+ReceiveBeginPlay+DelayDelegate] 宠物拥有者(GetOwner)=" .. tostring(self.Player))
                elseif not self.Player then
                    -- GetOwner返回nil且当前self.Player也为nil，用GetOwnerPawn兜底
                    self.Player = GetOwnerPawn(self)
                    -- ugcprint("[Pet+ReceiveBeginPlay+DelayDelegate] 宠物拥有者(GetOwnerPawn兜底)=" .. tostring(self.Player))
                else
                    -- ugcprint("[Pet+ReceiveBeginPlay+DelayDelegate] 宠物拥有者保持原值=" .. tostring(self.Player))
                end
            end)

            -- 步骤4: 监听玩家PetSizeAddRate属性变化，动态更新宠物体型缩放（含客户端重试机制）
            pcall(function()
                self:RegisterPetSizeAddRateDelegate()
            end)

            -- ugcprint("[Pet+ReceiveBeginPlay+DelayDelegate] 延迟初始化完成")
        end
    )
    KismetSystemLibrary.K2_SetTimerDelegateForLua(DelayDelegate, self, 5, false)
    -- ugcprint("[Pet+ReceiveBeginPlay] DelayDelegate已设置")

    -- 初始化属性定时器字典（实例级别）
    self.TimeDic = {}
    -- ugcprint("[Pet+ReceiveBeginPlay] TimeDic已初始化")

    -- 注册Size属性变化回调（服务端和客户端均生效），同步缩放视觉模型
    self.SizeChangedDelegate = UGCAttributeSystem.AddGameAttributeChangedDelegate(self, "Size", function(owner, attrName, curValue)
        -- ugcprint("[Pet+OnSizeChanged] Size属性变化, 新值=" .. tostring(curValue))
        self:ApplyPetScale(curValue)
        -- ugcprint("[Pet+OnSizeChanged] 缩放完成")
    end)
    -- ugcprint("[Pet+ReceiveBeginPlay] SizeChangedDelegate已注册")

    -- 注册切换宠物事件监听（切换宠物时重新计算打工倍率）
    self.WorkRateRecalcFunc = function(listenerObj, petActor)
        -- ugcprint("[Pet+ReceiveBeginPlay+RecalculateWorkRates] 收到切换事件, listenerObj=" .. tostring(listenerObj) .. ", petActor=" .. tostring(petActor))
        if petActor == listenerObj then
            listenerObj:CalculateWorkRates()
        end
    end
    self.WorkRateRecalcObject = self
    UGCEventSystem:AddListener("RecalculateWorkRates", self.WorkRateRecalcFunc, self.WorkRateRecalcObject)
    -- ugcprint("[Pet+ReceiveBeginPlay] WorkRateRecalcHandler已注册, self=" .. tostring(self))

    -- 已移除 WorkDistrictDisplayRegistry 注册：宠物名称 UI 仅通过 EnsurePetDisplayWidget 挂载
    -- ugcprint("[Pet+ReceiveBeginPlay] 初始化完成")
end

-- function Pet:ReceiveTick(DeltaTime)
--     Pet.SuperClass.ReceiveTick(self, DeltaTime)
-- end

--- 清理宠物结束运行时持有的定时器、属性代理和界面对象。
--- @return nil 无返回值
function Pet:ReceiveEndPlay()
    --[[ output log disabled ]]
    local hasAuthority = self and self:HasAuthority() or false -- 当前宠物实例是否具有服务端权限
    local runtimeTimerType = type(self.RuntimeTimerHandles) -- Lua 运行时定时器集合的实际类型
    --[[ output log disabled ]]

    -- 清理所有通过 RuntimeTimerHandles 数组管理的定时器。
    if runtimeTimerType == "table" then
        --[[ output log disabled ]]
        local cleanedCount = 0 -- 已成功调用清理接口的定时器数量
        for timerIndex, timer in ipairs(self.RuntimeTimerHandles) do
            if timer then
                --[[ output log disabled ]]
                local clearOk, clearError = pcall(function()
                    UGCGameSystem.ClearTimer(self, timer)
                end)
                if clearOk then
                    cleanedCount = cleanedCount + 1
                    --[[ output log disabled ]]
                else
                    ugcprint("【Pet+ReceiveEndPlay】错误: 定时器清理失败, timerIndex=" .. tostring(timerIndex) .. ", error=" .. tostring(clearError))
                end
            else
                --[[ output log disabled ]]
            end
        end
        self.RuntimeTimerHandles = nil
        --[[ output log disabled ]]
    else
        --[[ output log disabled ]]
    end

    -- 清理头部显示定时器
    if self.HeadDisplayWatchTimer then
        UGCGameSystem.ClearTimer(self, self.HeadDisplayWatchTimer)
        self.HeadDisplayWatchTimer = nil
    end

    -- 清理缩放重试定时器
    if self.ScaleRetryTimer then
        UGCGameSystem.ClearTimer(self, self.ScaleRetryTimer)
        self.ScaleRetryTimer = nil
    end

    -- 清理PetSizeAddRate注册重试定时器
    if self.RegisterPetSizeAddRateRetry then
        UGCGameSystem.ClearTimer(self, self.RegisterPetSizeAddRateRetry)
        self.RegisterPetSizeAddRateRetry = nil
    end

    -- 清理宠物头顶3D显示UI
    self:RemovePetDisplayWidget()

    -- 清理助力头顶UI
    self:RemovePowerCharmWidget()
    self._playersInPowerRange = nil
    self._playersInUITrigger = nil

    -- 清理打工进度 3DUI 和进度模拟定时器
    self:RemoveWorkPercentWidget()
    if self._WorkProgressTimer then
        UGCGameSystem.ClearTimer(self, self._WorkProgressTimer)
        self._WorkProgressTimer = nil
    end
    self._WorkProgress = nil

    -- 清理行为变化代理
    if self.BehaviorChangedDelegate then
        AttributeHelper.offChange(self, "Behavior", self.BehaviorChangedDelegate)
        self.BehaviorChangedDelegate = nil
    end

    -- 清理客户端 Behavior 粒子监听和持续特效。
    if self.BehaviorParticleChangedDelegate then
        UGCAttributeSystem.RemoveGameAttributeChangedDelegate(self, "Behavior", self.BehaviorParticleChangedDelegate)
        self.BehaviorParticleChangedDelegate = nil
    end
    self:StopBehaviorParticleEffect()

    -- 清理Size属性变化代理
    if self.SizeChangedDelegate then
        UGCAttributeSystem.RemoveGameAttributeChangedDelegate(self, "Size", self.SizeChangedDelegate)
        self.SizeChangedDelegate = nil
    end

    -- 清理服务端打工状态归零监听
    if self.WorkStatusStopDelegates then
        for attributeName, delegate in pairs(self.WorkStatusStopDelegates) do
            if delegate then
                pcall(function()
                    UGCAttributeSystem.RemoveGameAttributeChangedDelegate(self, attributeName, delegate)
                end)
            end
        end
        self.WorkStatusStopDelegates = nil
    end

    -- 清理PetSizeAddRate属性变化代理
    if self.PetSizeAddRateDelegate then
        if self.Player then
            UGCAttributeSystem.RemoveGameAttributeChangedDelegate(self.Player, "PetSizeAddRate", self.PetSizeAddRateDelegate)
        end
        self.PetSizeAddRateDelegate = nil
        -- ugcprint("[Pet+ReceiveEndPlay] PetSizeAddRateDelegate已清理")
    end

    -- 清理切换宠物事件监听
    if self.WorkRateRecalcFunc and self.WorkRateRecalcObject then
        UGCEventSystem:RemoveListener("RecalculateWorkRates", self.WorkRateRecalcFunc, self.WorkRateRecalcObject)
        self.WorkRateRecalcFunc = nil
        self.WorkRateRecalcObject = nil
        -- ugcprint("[Pet+ReceiveEndPlay] WorkRateRecalcHandler已清理")
    end

    -- 已移除 WorkDistrictDisplayRegistry 注销：宠物不再占用打工区注册表

    self:RemoveHeadDisplayWidget()

    -- 清理仓库数据：宠物销毁时从 WarehouseData 中移除，防止脏数据累积
    local owner = UGCActorComponentUtility.GetOwner(self) or self.Player
    if owner then
        local PC = UGCGameSystem.GetPlayerControllerByPlayerPawn(owner)
        if PC and PC.WarehouseData then
            for wi = #PC.WarehouseData, 1, -1 do
                local entry = PC.WarehouseData[wi]
                if entry and entry.PetActor == self then
                    PC.WarehouseData:RemoveAt(wi)
                    --[[ output log disabled ]]
                    break
                end
            end
        end
    end

    if Pet.SuperClass and Pet.SuperClass.ReceiveEndPlay then
        --[[ output log disabled ]]
        Pet.SuperClass.ReceiveEndPlay(self)
    else
        --[[ output log disabled ]]
    end
    --[[ output log disabled ]]
end

--- 声明需要从服务端复制到客户端的宠物业务字段。
--- @return table string[] 需要复制的字段名称列表
function Pet:GetReplicatedProperties()
    --[[ output log disabled ]]
    local replicatedProperties = { "Name", "PetPath" } -- 名称和蓝图路径供客户端显示及护理动画识别。
    --[[ output log disabled ]]


    --[[ output log disabled ]]
    return replicatedProperties
end

-- ---受击前置事件
-- ---生效范围：服务器
-- ---@param Damage float 伤害值
-- ---@param EventInstigator AController 伤害来源的Controller
-- ---@param DamageCauser AActor 伤害来源
-- ---@param DamageContext FGameMagnitudeContext  伤害上下文
-- function Pet:PreTakeDamageEvent(Damage, EventInstigator, DamageCauser, DamageContext)

-- end

-- ---受击后置事件
-- ---生效范围：服务器
-- ---@param Damage float 伤害值
-- ---@param EventInstigator AController 伤害来源的Controller
-- ---@param DamageCauser AActor 伤害来源
-- ---@param DamageContext FGameMagnitudeContext  伤害上下文
-- function Pet:PostTakeDamageEvent(Damage, EventInstigator, DamageCauser, DamageContext)

-- end

-- ---受击前置伤害修改
-- ---生效范围：服务器
-- ---@param Damage float 伤害值
-- ---@param EventInstigator AController 伤害来源的Controller
-- ---@param DamageCauser AActor 伤害来源
-- ---@param DamageContext FGameMagnitudeContext  伤害上下文
-- ---@return float 修改后的伤害值
-- function Pet:PreOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
--     return Damage
-- end

-- ---受击后置伤害修改
-- ---生效范围：服务器
-- ---@param Damage float 伤害值
-- ---@param EventInstigator AController 伤害来源的Controller
-- ---@param DamageCauser AActor 伤害来源
-- ---@param DamageContext FGameMagnitudeContext  伤害上下文
-- ---@return float 修改后的伤害值
-- function Pet:PostOverrideDamage(Damage, EventInstigator, DamageCauser, DamageContext)
--     return Damage
-- end

---角色死亡事件
---生效范围：服务器&客户端
---@param Damage float 伤害值
---@param EventInstigator AController 伤害来源的Controller
---@param DamageCauser AActor 伤害来源
---@param FDamageEvent DamageEvent 伤害事件
---@param DamageTypeID int32 伤害类型
function Pet:BPDie(KillingDamage, EventInstigator, DamageCauser, DamageEvent, DamageTypeID)
    if self:HasAuthority() then
        -- 只有服务端才可以掉落
        self.UGCPresetCommonDropItemComponent:StartDrop(self, EventInstigator, {})
    end
end

-- ---状态进入事件
-- ---生效范围：服务器&客户端
-- ---@param DynamicState FGameplayTag 进入的状态
-- function Pet:OnEnterTagState_BP(DynamicState)
--     local Tag = BlueprintGameplayTagLibrary.GetTagName(DynamicState)
--     ugcprint('OnEnterTagState_BP: ' .. Tag)
-- end

-- ---状态退出事件
-- ---生效范围：服务器&客户端
-- ---@param DynamicState FGameplayTag 退出的状态
-- function Pet:OnLeaveTagState_BP(DynamicState)
--     local Tag = BlueprintGameplayTagLibrary.GetTagName(DynamicState)
--     ugcprint('OnLeaveTagState_BP: ' .. Tag)
-- end

-- ---状态打断事件
-- ---生效范围：服务器&客户端
-- ---@param DynamicState FGameplayTag 打断的状态
-- function Pet:OnInterruptTagState_BP(DynamicState)
--     local Tag = BlueprintGameplayTagLibrary.GetTagName(DynamicState)
--     ugcprint('OnInterruptTagState_BP' .. Tag)
-- end

-- ---行为树消息
-- ---生效范围：服务器
-- ---@param NotifyMsg string 消息
-- function Pet:OnBehaviorNotify_BP(NotifyMsg)
--     ugcprint('OnBehaviorNotify_BP: ' .. NotifyMsg)
-- end

-- ---怪物的目标发生变化事件
-- ---生效范围：服务器&客户端
-- ---@param OldTarget AActor 旧目标
-- ---@param NewTarget AActor 新目标
-- function Pet:OnTargetChange_BP(OldTarget, NewTarget)

-- end

return Pet
