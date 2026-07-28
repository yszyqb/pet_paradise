---@class Pet_C:BP_UGC_GenericMobPawn_Base_C
---@field UITrigger UBoxComponent
---@field Box UBoxComponent
---@field VelocitySimulatorSmoothComp UVelocitySimulatorSmoothComp
---@field HitBox UCapsuleComponent
---@field Name FString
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
    Feed = "/Game/Arts_Effect/ParticleSystems/Share/P_dan_djf01.P_dan_djf01",
    LevelUp = "/Game/Arts_Effect/ParticleSystems/Share/P_levelup_01.P_levelup_01",
    Clean = "/Game/Arts_Effect/ParticleSystems/Share/P_Water_down_01.P_Water_down_01",
    Work = "/Game/Arts_Effect/ParticleSystems/Share/lobbyRoleEffect/P_Team_Season.P_Team_Season",
}
local PET_BEHAVIOR_PARTICLE_EFFECT_MAP = {
    [4] = "Feed",
    [5] = "Clean",
}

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
    ugcprint("【Pet+Box_OnComponentBeginOverlap】=== 开始[处理助力范围进入] ===")
    ugcprint("【Pet+Box_OnComponentBeginOverlap】数据: self=" .. tostring(self)
        .. ", HasAuthority=" .. tostring(self and self:HasAuthority())
        .. ", OtherActor=" .. tostring(OtherActor)
        .. ", OverlappedComponent=" .. tostring(OverlappedComponent))
    if self and self:HasAuthority() then
        if not OtherActor then
            ugcprint("【Pet+Box_OnComponentBeginOverlap】分支: OtherActor为空，无法处理范围进入")
            ugcprint("【Pet+Box_OnComponentBeginOverlap】=== [处理助力范围进入]完毕：失败原因=OtherActor为空 ===")
        elseif OtherActor == self then
            ugcprint("【Pet+Box_OnComponentBeginOverlap】分支: OtherActor为宠物自身，正常忽略自身重叠")
            ugcprint("【Pet+Box_OnComponentBeginOverlap】=== [处理助力范围进入]完毕：成功（忽略自身Actor） ===")
        else
            local playerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(OtherActor) -- 进入范围玩家的控制器
            if not playerController then
                ugcprint("【Pet+Box_OnComponentBeginOverlap】分支: 未找到玩家控制器，忽略非玩家 Actor")
                ugcprint("【Pet+Box_OnComponentBeginOverlap】=== [处理助力范围进入]完毕：成功（忽略非玩家Actor） ===")
            else
                self._playersInPowerRange = self._playersInPowerRange or {} -- 当前处于助力范围内的玩家集合
                local playerKey = tostring(playerController) -- 范围集合的玩家键
                if self._playersInPowerRange[playerKey] then
                    ugcprint("【Pet+Box_OnComponentBeginOverlap】分支: 玩家已在助力范围内，跳过重复通知")
                    ugcprint("【Pet+Box_OnComponentBeginOverlap】=== [处理助力范围进入]完毕：成功 ===")
                else
                    self._playersInPowerRange[playerKey] = true
                    local canBoost = PowerCharmManager.CanBoost(self, playerController) -- 服务端助力资格校验结果
                    local petName = self.Name or "" -- 复制到客户端的宠物名称
                    local isWorking = self.IsWorking == true -- 宠物是否正在打工
                    ugcprint("【Pet+Box_OnComponentBeginOverlap】数据: playerKey=" .. tostring(playerKey)
                        .. ", CanBoost=" .. tostring(canBoost)
                        .. ", IsWorking=" .. tostring(isWorking)
                        .. ", petName=" .. tostring(petName))
                    -- 助力只属于正在打工的宠物；清洁/喂食区域不能打开助力按钮。
                    if isWorking and canBoost then
                        -- 3DUI 负责世界提示，PawnPower 负责点击助力按钮；两者同时保留。
                        UnrealNetwork.CallUnrealRPC(playerController, playerController, "FWDRPC_Call", "ClientShowAllPetUIs", self, isWorking, petName)
                        UnrealNetwork.CallUnrealRPC(playerController, playerController, "FWDRPC_Call", "ClientOpenPowerCharm", self)
                        ugcprint("【Pet+Box_OnComponentBeginOverlap】分支: 已通知客户端创建助力3DUI并打开助力按钮UI")
                    else
                        ugcprint("【Pet+Box_OnComponentBeginOverlap】分支: 宠物未打工或助力资格不足，不创建助力UI")
                    end
                    ugcprint("【Pet+Box_OnComponentBeginOverlap】=== [处理助力范围进入]完毕：成功 ===")
                end
            end
        end
    else
        ugcprint("【Pet+Box_OnComponentBeginOverlap】分支: 当前非服务端，不执行服务端范围与RPC逻辑")
        ugcprint("【Pet+Box_OnComponentBeginOverlap】=== [处理助力范围进入]完毕：非服务端 ===")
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
    ugcprint("【Pet+Box_OnComponentEndOverlap】=== 开始[处理助力范围离开] ===")
    ugcprint("【Pet+Box_OnComponentEndOverlap】数据: self=" .. tostring(self)
        .. ", HasAuthority=" .. tostring(self and self:HasAuthority())
        .. ", OtherActor=" .. tostring(OtherActor)
        .. ", OverlappedComponent=" .. tostring(OverlappedComponent))
    if self and self:HasAuthority() then
        if not OtherActor then
            ugcprint("【Pet+Box_OnComponentEndOverlap】分支: OtherActor为空，无法处理范围离开")
            ugcprint("【Pet+Box_OnComponentEndOverlap】=== [处理助力范围离开]完毕：失败原因=OtherActor为空 ===")
        elseif OtherActor == self then
            ugcprint("【Pet+Box_OnComponentEndOverlap】分支: OtherActor为宠物自身，正常忽略自身重叠")
            ugcprint("【Pet+Box_OnComponentEndOverlap】=== [处理助力范围离开]完毕：成功（忽略自身Actor） ===")
        else
            local playerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(OtherActor) -- 离开范围玩家的控制器
            if not playerController then
                ugcprint("【Pet+Box_OnComponentEndOverlap】分支: 未找到玩家控制器，忽略非玩家 Actor")
                ugcprint("【Pet+Box_OnComponentEndOverlap】=== [处理助力范围离开]完毕：成功（忽略非玩家Actor） ===")
            else
                local playerKey = tostring(playerController) -- 范围集合的玩家键
                if self._playersInPowerRange then
                    self._playersInPowerRange[playerKey] = nil
                    ugcprint("【Pet+Box_OnComponentEndOverlap】分支: 已清除助力范围记录，playerKey=" .. tostring(playerKey))
                else
                    ugcprint("【Pet+Box_OnComponentEndOverlap】分支: 助力范围记录为空，仍通知客户端清理UI")
                end
                UnrealNetwork.CallUnrealRPC(playerController, playerController, "FWDRPC_Call", "ClientHidePetPowerUI", self)
                UnrealNetwork.CallUnrealRPC(playerController, playerController, "FWDRPC_Call", "ClientClosePowerCharm")
                ugcprint("【Pet+Box_OnComponentEndOverlap】分支: 已通知客户端隐藏助力UI并关闭助力按钮UI，保留名称和称号UI")
                ugcprint("【Pet+Box_OnComponentEndOverlap】=== [处理助力范围离开]完毕：成功 ===")
            end
        end
    else
        ugcprint("【Pet+Box_OnComponentEndOverlap】分支: 当前非服务端，不执行服务端范围与RPC逻辑")
        ugcprint("【Pet+Box_OnComponentEndOverlap】=== [处理助力范围离开]完毕：非服务端 ===")
    end
    return nil
end
function Pet:UITrigger_OnComponentBeginOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex, bFromSweep, SweepResult)
    ugcprint("【Pet+UITrigger_OnComponentBeginOverlap】=== 开始处理UI触发器进入 ===")
    ugcprint("【Pet+UITrigger_OnComponentBeginOverlap】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", OtherActor=" .. tostring(OtherActor))
    if self:HasAuthority() then
        if not OtherActor then
            ugcprint("【Pet+UITrigger_OnComponentBeginOverlap】错误: OtherActor为空")
        else
            local playerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(OtherActor)
            ugcprint("【Pet+UITrigger_OnComponentBeginOverlap】数据: playerController=" .. tostring(playerController))
            if playerController then
                self._playersInUITrigger = self._playersInUITrigger or {}
                local playerKey = tostring(playerController)
                if self._playersInUITrigger[playerKey] then
                    ugcprint("【Pet+UITrigger_OnComponentBeginOverlap】分支: 玩家已在UI触发器范围内, playerKey=" .. playerKey)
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
                    ugcprint("【Pet+UITrigger_OnComponentBeginOverlap】分支: 服务端通知客户端显示UI, IsWorking=" .. tostring(self.IsWorking or false) .. ", petName=" .. tostring(petName))
                    UnrealNetwork.CallUnrealRPC(playerController, playerController, "FWDRPC_Call", "ClientShowAllPetUIs", self, self.IsWorking or false, petName)
                end
            else
                ugcprint("【Pet+UITrigger_OnComponentBeginOverlap】错误: 未找到玩家控制器")
            end
        end
    else
        ugcprint("【Pet+UITrigger_OnComponentBeginOverlap】分支: 客户端不执行服务端范围记录与RPC")
    end
    ugcprint("【Pet+UITrigger_OnComponentBeginOverlap】=== 处理UI触发器进入完毕：成功 ===")
    return nil
end

function Pet:UITrigger_OnComponentEndOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex)
    ugcprint("【Pet+UITrigger_OnComponentEndOverlap】=== 开始处理UI触发器离开 ===")
    ugcprint("【Pet+UITrigger_OnComponentEndOverlap】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", OtherActor=" .. tostring(OtherActor))
    if self:HasAuthority() then
        if not OtherActor then
            ugcprint("【Pet+UITrigger_OnComponentEndOverlap】错误: OtherActor为空")
        else
            local playerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(OtherActor)
            ugcprint("【Pet+UITrigger_OnComponentEndOverlap】数据: playerController=" .. tostring(playerController))
            if playerController then
                local playerKey = tostring(playerController)
                if self._playersInUITrigger then
                    self._playersInUITrigger[playerKey] = nil
                    ugcprint("【Pet+UITrigger_OnComponentEndOverlap】分支: 已移除范围记录, playerKey=" .. playerKey)
                else
                    ugcprint("【Pet+UITrigger_OnComponentEndOverlap】分支: 范围记录表为空")
                end
                UnrealNetwork.CallUnrealRPC(playerController, playerController, "FWDRPC_Call", "ClientHidePetPowerUI", self)
                UnrealNetwork.CallUnrealRPC(playerController, playerController, "FWDRPC_Call", "ClientClosePowerCharm")
                ugcprint("【Pet+UITrigger_OnComponentEndOverlap】分支: 已通知客户端隐藏助力UI并关闭助力按钮UI，保留名称和称号UI")
            else
                ugcprint("【Pet+UITrigger_OnComponentEndOverlap】错误: 未找到玩家控制器")
            end
        end
    else
        ugcprint("【Pet+UITrigger_OnComponentEndOverlap】分支: 客户端不执行服务端范围记录与RPC")
    end
    ugcprint("【Pet+UITrigger_OnComponentEndOverlap】=== 处理UI触发器离开完毕：成功 ===")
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

-- 客户端加载宠物粒子资源；优先使用用户提供的 /Game 全路径，兼容 UGC 资源转换路径。
function Pet:LoadPetParticleSystem(effectType)
    local assetPath = PET_PARTICLE_EFFECT_PATHS[effectType]
    if not assetPath then
        return nil
    end

    local candidatePaths = { assetPath }
    local relativePath = string.gsub(assetPath, "^/Game/", "")
    local fullPath = nil
    pcall(function()
        fullPath = UGCGameSystem.GetUGCResourcesFullPath(relativePath)
    end)
    if fullPath and fullPath ~= assetPath then
        table.insert(candidatePaths, fullPath)
    end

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
    local component = self._BehaviorParticleEffectComponent
    self._BehaviorParticleEffectComponent = nil
    self._BehaviorParticleEffectType = nil
    if component then
        pcall(function() component:DestroyComponent(false) end)
    end
end

-- 客户端在宠物身上播放指定粒子；Feed/Clean 为持续特效，LevelUp/Work 为一次性特效。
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
        ugcprint("【Pet+PlayPetParticleEffect】根组件为空，跳过粒子，effectType=" .. tostring(effectType))
        return false
    end

    local spawnOk, emitterComponent = pcall(function()
        return UGCGameSystem.SpawnEmitterAttached(
            particleSystem,
            rootComponent,
            "None",
            { X = 0, Y = 0, Z = 0 },
            { X = 0, Y = 0, Z = 0 },
            { X = 1, Y = 1, Z = 1 },
            0
        )
    end)
    if not spawnOk or not emitterComponent then
        ugcprint("【Pet+PlayPetParticleEffect】粒子生成失败，effectType=" .. tostring(effectType) .. ", error=" .. tostring(emitterComponent))
        return false
    end

    if bPersistent then
        self:StopBehaviorParticleEffect()
        self._BehaviorParticleEffectComponent = emitterComponent
        self._BehaviorParticleEffectType = effectType
    end
    ugcprint("【Pet+PlayPetParticleEffect】粒子生成成功，effectType=" .. tostring(effectType) .. ", persistent=" .. tostring(bPersistent))
    return true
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
    local effectType = PET_BEHAVIOR_PARTICLE_EFFECT_MAP[behavior]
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
    ugcprint("【Pet+BroadcastPetParticleEffect】已广播一次性粒子，effectType=" .. tostring(effectType) .. ", sentCount=" .. tostring(sentCount))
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
    ugcprint("【Pet+EnsureWorkPercentWidget】路径: " .. tostring(workPercentFullPath) .. ", 偏移: X=" .. tostring(workPercentOffset.X) .. " Y=" .. tostring(workPercentOffset.Y) .. " Z=" .. tostring(workPercentOffset.Z))
    if ok then
        self.WorkPercentInstanceIndex = index
        ugcprint("【Pet+EnsureWorkPercentWidget】添加成功 index=" .. tostring(index))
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
    ugcprint("【Pet+RemovePowerCharmWidget】=== 开始[移除助力3DUI] ===")
    ugcprint("【Pet+RemovePowerCharmWidget】数据: PowerUIInstanceIndex=" .. tostring(self.PowerUIInstanceIndex)
        .. ", IsWorking=" .. tostring(self.IsWorking)
        .. ", inRange=" .. tostring(self._bLocalPlayerInUIRange))
    if self.PowerUIInstanceIndex ~= nil then
        pcall(function()
            UGCWidgetManagerSystem.RemoveObjectPositionUI(self, self.PowerUIInstanceIndex)
        end)
        self.PowerUIInstanceIndex = nil
        self.PowerUIInstance = nil
        ugcprint("【Pet+RemovePowerCharmWidget】分支: 已移除助力3DUI实例")
    else
        ugcprint("【Pet+RemovePowerCharmWidget】分支: 无助力3DUI实例，跳过")
    end
    ugcprint("【Pet+RemovePowerCharmWidget】=== [移除助力3DUI]完毕：成功 ===")
end

-- 确保助力头顶显示（可助力/已助力）；ShowSelf=false，默认不显示，由业务事件控制显隐
function Pet:EnsurePowerCharmWidget()
    ugcprint("【Pet+EnsurePowerCharmWidget】=== 开始[挂载助力3DUI] ===")
    ugcprint("【Pet+EnsurePowerCharmWidget】数据: PowerUIInstanceIndex=" .. tostring(self.PowerUIInstanceIndex)
        .. ", IsWorking=" .. tostring(self.IsWorking)
        .. ", inRange=" .. tostring(self._bLocalPlayerInUIRange)
        .. ", pending=" .. tostring(self._bPendingShowPowerUI))
    if self.PowerUIInstanceIndex ~= nil then
        ugcprint("【Pet+EnsurePowerCharmWidget】分支: 已有实例，跳过重复挂载")
        ugcprint("【Pet+EnsurePowerCharmWidget】=== [挂载助力3DUI]完毕：已存在 ===")
        return
    end
    local powerUIFullPath = UGCGameSystem.GetUGCResourcesFullPath(PET_POWER_UI_PATH)
    if not powerUIFullPath then
        ugcprint("【Pet+EnsurePowerCharmWidget】错误: 无法获取PetPowerUI路径")
        ugcprint("【Pet+EnsurePowerCharmWidget】=== [挂载助力3DUI]完毕：失败 ===")
        return
    end
    ugcprint("【Pet+EnsurePowerCharmWidget】数据: 完整路径=" .. tostring(powerUIFullPath))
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
    ugcprint("【Pet+EnsurePowerCharmWidget】数据: 偏移量=("
        .. tostring(powerUIOffset.X) .. ","
        .. tostring(powerUIOffset.Y) .. ","
        .. tostring(powerUIOffset.Z) .. "), ok=" .. tostring(ok) .. ", index=" .. tostring(index))
    if ok then
        self.PowerUIInstanceIndex = index
        ugcprint("【Pet+EnsurePowerCharmWidget】=== [挂载助力3DUI]完毕：成功 ===")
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
    ugcprint("【Pet+RefreshHeadUIPosition】=== 开始[刷新头顶UI位置] ===")
    ugcprint("【Pet+RefreshHeadUIPosition】数据: finalScale=" .. tostring(finalScale)
        .. ", IsWorking=" .. tostring(self.IsWorking)
        .. ", inRange=" .. tostring(self._bLocalPlayerInUIRange)
        .. ", HasAuthority=" .. tostring(self:HasAuthority()))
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
            ugcprint("【Pet+RefreshHeadUIPosition】数据: isOwner=" .. tostring(isOwner)
                .. ", hasBoosted=" .. tostring(hasBoosted)
                .. ", canBoost=" .. tostring(canBoost))
            if (not isOwner) and (not hasBoosted) and canBoost then
                shouldShowPower = true
            end
        else
            ugcprint("【Pet+RefreshHeadUIPosition】分支: 无本地PC，不挂载助力UI")
        end
    else
        ugcprint("【Pet+RefreshHeadUIPosition】分支: 未打工或不在范围，不挂载助力UI")
    end
    if shouldShowPower then
        self._bPendingShowPowerUI = true
        self:EnsurePowerCharmWidget()
        UGCEventSystem:SendEvent("ShowPetPowerUI", self)
        ugcprint("【Pet+RefreshHeadUIPosition】分支: 业务条件满足，已重建并请求显示助力UI")
    else
        UGCEventSystem:SendEvent("HidePetPowerUI", self)
        ugcprint("【Pet+RefreshHeadUIPosition】分支: 业务条件不满足，仅隐藏不挂载助力UI")
    end
    ugcprint("【Pet+RefreshHeadUIPosition】=== [刷新头顶UI位置]完毕：成功 ===")
end

-- 属性值变化处理：修改指定属性值后，根据四项状态（饥饿/清洁/健康/心情）判定并更新 CanWork、Sick、体型缩小/复原状态
---@param value number 属性变化量（正数为增加，负数为减少）
---@param Attribute string 属性名称（如 "Hunger"、"Cleanliness"、"HP"、"Mood"）
---@return boolean 始终返回true
function Pet:StatusChange(value, Attribute)
    ugcprint("【Pet+StatusChange】=== 开始[属性值变化处理] === self:" .. tostring(self) .. "HasAuthority:" .. tostring(self and self:HasAuthority()) .. " Attribute:" .. tostring(Attribute) .. " value:" .. tostring(value))

    if self:HasAuthority() then
        ugcprint("【Pet+StatusChange】分支: 服务端执行属性变更与状态判定")

        local numericValue = tonumber(value) -- 规范化后的属性变化量
        if numericValue == nil then
            ugcprint("【Pet+StatusChange】错误: value不是有效数字，拒绝修改 Attribute=" .. tostring(Attribute) .. ", value=" .. tostring(value))
            ugcprint("【Pet+StatusChange】=== [属性值变化处理]完毕：失败-value无效 ===")
            return false
        else
            ugcprint("【Pet+StatusChange】数据: numericValue=" .. tostring(numericValue))
        end

        -- 变更前旧属性值
        local oldValue = 0
        local getOldOk, getOldResult = pcall(function()
            return UGCAttributeSystem.GetGameAttributeValue(self, Attribute)
        end)
        if getOldOk then
            oldValue = getOldResult or 0
            ugcprint("【Pet+StatusChange】读取旧属性成功 Attribute=" .. tostring(Attribute) .. " oldValue=" .. tostring(oldValue))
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
            ugcprint("【Pet+StatusChange】分支: 非四项宠物核心属性，不执行宠物上限裁剪 Attribute=" .. tostring(Attribute))
        end

        if maxAttributeName then
            local maxOk, maxResult = pcall(function()
                return UGCAttributeSystem.GetGameAttributeValue(self, maxAttributeName)
            end)
            maxValue = maxOk and tonumber(maxResult) or nil
            if maxValue == nil or maxValue <= 0 then
                maxValue = 100
                ugcprint("【Pet+StatusChange】分支: 宠物上限读取无效，回退默认上限100 MaxAttribute=" .. tostring(maxAttributeName) .. ", RawMax=" .. tostring(maxResult) .. ", ReadOk=" .. tostring(maxOk))
            else
                ugcprint("【Pet+StatusChange】数据: 宠物上限读取成功 MaxAttribute=" .. tostring(maxAttributeName) .. ", MaxValue=" .. tostring(maxValue))
            end

            local requestedValue = oldValue + numericValue -- 本次变化后的请求值
            if requestedValue > maxValue then
                actualValue = maxValue - oldValue
                ugcprint("【Pet+StatusChange】分支: 请求值超过宠物上限，裁剪变化量 Attribute=" .. tostring(Attribute) .. ", RequestedValue=" .. tostring(requestedValue) .. ", MaxValue=" .. tostring(maxValue) .. ", ActualDelta=" .. tostring(actualValue))
            else
                ugcprint("【Pet+StatusChange】分支: 请求值未超过宠物上限 Attribute=" .. tostring(Attribute) .. ", RequestedValue=" .. tostring(requestedValue) .. ", MaxValue=" .. tostring(maxValue))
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
            ugcprint("【Pet+StatusChange】添加属性成功 Attribute=" .. tostring(Attribute) .. " requestedDelta=" .. tostring(numericValue) .. " actualDelta=" .. tostring(actualValue) .. " oldValue=" .. tostring(oldValue) .. " currentValue=" .. tostring(currentValue) .. " maxValue=" .. tostring(maxValue))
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
            ugcprint("【Pet+StatusChange】四项状态 Hunger=" .. tostring(hunger) .. " Cleanliness=" .. tostring(cleanliness) .. " HP=" .. tostring(health) .. " Mood=" .. tostring(mood))
        else
            ugcprint("【Pet+StatusChange】错误: 读取四项状态失败 err=" .. tostring(getStateErr))
        end

        -- 体型缩小 / CanWork 判定
        if hunger < 30 and cleanliness < 30 and health < 30 then
            ugcprint("【Pet+StatusChange】分支: 三项均<30，触发PreReduce(true)")
            self:PreReduce(true)
        else
            ugcprint("【Pet+StatusChange】分支: 未触发缩小条件，PreReduce(false)")
            self:PreReduce(false)

            if hunger < 60 or cleanliness < 60 or health < 60 or mood < 60 then
                ugcprint("【Pet+StatusChange】分支: 存在状态<60，设置CanWork=2")
                local setCanWorkOk, setCanWorkErr = pcall(function()
                    UGCAttributeSystem.SetGameAttributeValue(self, "CanWork", 2)
                end)
                if not setCanWorkOk then
                    ugcprint("【Pet+StatusChange】错误: 设置CanWork=2失败 err=" .. tostring(setCanWorkErr))
                end
            end
            if hunger >= 60 and cleanliness >= 60 and health >= 60 and mood >= 60 then
                ugcprint("【Pet+StatusChange】分支: 四项均>=60，设置CanWork=1")
                local setCanWorkOk, setCanWorkErr = pcall(function()
                    UGCAttributeSystem.SetGameAttributeValue(self, "CanWork", 1)
                end)
                if not setCanWorkOk then
                    ugcprint("【Pet+StatusChange】错误: 设置CanWork=1失败 err=" .. tostring(setCanWorkErr))
                end
            end
        end

        -- 健康状态切换
        local healhStatus = UGCAttributeSystem.GetGameAttributeValue(self, "HealhStatus") or 0 -- 健康状态标记
        ugcprint("【Pet+StatusChange】HealhStatus=" .. tostring(healhStatus))
        if hunger < 60 or cleanliness < 60 then
            ugcprint("【Pet+StatusChange】分支: 饥饿或清洁<60")
            if healhStatus == 1 then
                ugcprint("【Pet+StatusChange】分支: HealhStatus=1，进入不健康 PreHealth(true)")
                self:PreHealth(true)
                UGCAttributeSystem.SetGameAttributeValue(self, "HealhStatus", 0)
            else
                ugcprint("【Pet+StatusChange】分支: HealhStatus!=1，无需切换不健康")
            end
        else
            ugcprint("【Pet+StatusChange】分支: 饥饿与清洁均>=60")
            if healhStatus == 0 then
                ugcprint("【Pet+StatusChange】分支: HealhStatus=0，恢复健康 PreHealth(false)")
                self:PreHealth(false)
                UGCAttributeSystem.SetGameAttributeValue(self, "HealhStatus", 1)
            else
                ugcprint("【Pet+StatusChange】分支: HealhStatus!=0，无需切换健康")
            end
        end

        -- 生病标记
        if health < 60 then
            ugcprint("【Pet+StatusChange】分支: HP<60，设置Sick=2")
            local setSickOk, setSickErr = pcall(function()
                UGCAttributeSystem.SetGameAttributeValue(self, "Sick", 2)
            end)
            if not setSickOk then
                ugcprint("【Pet+StatusChange】错误: 设置Sick=2失败 err=" .. tostring(setSickErr))
            end
        else
            ugcprint("【Pet+StatusChange】分支: HP>=60，设置Sick=1")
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
        ugcprint("【Pet+StatusChange】Reducing=" .. tostring(reducing) .. " shouldReset=" .. tostring(shouldReset))

        if shouldReset then
            ugcprint("【Pet+StatusChange】分支: 四项均>=90且Reducing=1，开始复原体型")
            UGCAttributeSystem.SetGameAttributeValue(self, "Reducing", 0)

            local level = 0 -- 宠物等级
            local getLevelOk, getLevelErr = pcall(function()
                level = UGCAttributeSystem.GetGameAttributeValue(self, "Level") or 1
            end)
            if not getLevelOk then
                ugcprint("【Pet+StatusChange】错误: 读取Level失败 err=" .. tostring(getLevelErr))
            end
            local newSize = (math.floor((level - 1) / 20) + 1) / 1.0 -- 按等级计算的体型
            ugcprint("【Pet+StatusChange】复原体型 level=" .. tostring(level) .. " newSize=" .. tostring(newSize))

            local scaleOk, scaleErr = pcall(function()
                self:ApplyPetScale(newSize)
            end)
            if scaleOk then
                ugcprint("【Pet+StatusChange】ApplyPetScale成功 newSize=" .. tostring(newSize))
            else
                ugcprint("【Pet+StatusChange】错误: ApplyPetScale失败 err=" .. tostring(scaleErr))
            end
        else
            ugcprint("【Pet+StatusChange】分支: 无需复原体型")
        end

        -- 若当前选中该宠物状态UI，刷新工作效率
        local ownerPlayer = UGCActorComponentUtility.GetOwner(self) -- 宠物归属玩家
        if ownerPlayer then
            ugcprint("【Pet+StatusChange】分支: 找到归属玩家 ownerPlayer=" .. tostring(ownerPlayer))
            local playerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(ownerPlayer) -- 归属玩家Controller
            if playerController and playerController.PetStateUI and playerController.PetStateUI.PetActor == self then
                ugcprint("【Pet+StatusChange】分支: 当前PetStateUI指向本宠物，调用CalculateWorkRates")
                self:CalculateWorkRates()
            else
                ugcprint("【Pet+StatusChange】分支: PetStateUI未指向本宠物，跳过CalculateWorkRates pc=" .. tostring(playerController))
            end
        else
            ugcprint("【Pet+StatusChange】分支: 未找到归属玩家，跳过CalculateWorkRates")
        end

        ugcprint("【Pet+StatusChange】=== [属性值变化处理]完毕：成功 ===")
        return true
    else
        ugcprint("【Pet+StatusChange】分支: 客户端跳过服务端属性变更逻辑")
        ugcprint("【Pet+StatusChange】=== [属性值变化处理]完毕：成功-客户端跳过 ===")
        return true
    end
end

function Pet:OnPetHeadInfoConstructed(widget)
    ugcprint("【Pet+OnPetHeadInfoConstructed】=== 开始[绑定称号Widget] ===")
    if not widget then
        ugcprint("【Pet+OnPetHeadInfoConstructed】分支: widget 为空")
        return
    end

    -- 拒绝 PetPowerUI 覆盖称号实例
    local className = tostring(widget)
    if string.find(className, "PetPowerUI", 1, true) then
        ugcprint("【Pet+OnPetHeadInfoConstructed】分支: 拒绝 PetPowerUI 覆盖 HeadDisplayInstance")
        return
    end

    local targetPet = widget:GetTargetActor()
    if targetPet and targetPet ~= self then
        ugcprint("【Pet+OnPetHeadInfoConstructed】分支: target 不匹配")
        return
    end

    self.HeadDisplayInstance = widget
    self:RefreshHeadDisplay(true)
    ugcprint("【Pet+OnPetHeadInfoConstructed】=== [绑定称号Widget]完毕：成功 ===")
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
        ugcprint("【Pet+SetHeadDisplayText】分支: title 控件为空")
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
    ugcprint("【Pet+ApplyBehaviorFollowState】=== 开始应用跟随状态 ===")
    if not self:HasAuthority() then
        ugcprint("【Pet+ApplyBehaviorFollowState】非服务端，跳过")
        return
    end
    local behavior = tonumber(AttributeHelper.getValue(self, "Behavior")) or 1
    local bb = AIBlueprintHelperLibrary.GetBlackboard(self)
    ugcprint("【Pet+ApplyBehaviorFollowState】数据: Behavior=" .. tostring(behavior) .. ", HasBlackboard=" .. tostring(bb ~= nil))
    if behavior == 1 then
        -- 跟随模式：启用移动 + 重启行为树（确保巡逻不会覆盖跟随）
        ugcprint("【Pet+ApplyBehaviorFollowState】分支: 跟随模式")
        -- 先停止当前行为树，确保清除巡逻等残留状态
        pcall(function()
            UGCGenericCharacterSystem.StopBehavior(self, "StopBeforeFollow")
            ugcprint("【Pet+ApplyBehaviorFollowState】旧行为树已停止")
        end)
        -- 启用移动能力
        pcall(function()
            UGCGenericCharacterSystem.EnableMovement(self)
            ugcprint("【Pet+ApplyBehaviorFollowState】EnableMovement已调用")
        end)
        -- 重新运行行为树
        pcall(function()
            UGCGenericCharacterSystem.RunBehavior(self, PET_BEHAVIOR_TREE_PATH)
            ugcprint("【Pet+ApplyBehaviorFollowState】行为树已重新启动")
        end)
        -- 设置跟随目标
        if bb then
            local owner = self:GetOwner()
            bb:SetValueAsObject("Target", owner)
            ugcprint("【Pet+ApplyBehaviorFollowState】数据: Target已设置为Owner=" .. tostring(owner))
        else
            ugcprint("【Pet+ApplyBehaviorFollowState】错误: Blackboard为空，无法设置Target")
        end
        ugcprint("【Pet+ApplyBehaviorFollowState】=== 应用跟随状态完毕（成功-跟随模式）===")
    else
        -- 非跟随模式（空闲/打工）：停止行为树 + 禁用移动
        ugcprint("【Pet+ApplyBehaviorFollowState】分支: 非跟随模式（Behavior=" .. tostring(behavior) .. "）")
        -- 停止行为树（完全停止，巡逻不会触发）
        pcall(function()
            UGCGenericCharacterSystem.StopBehavior(self, "NonFollowMode")
            ugcprint("【Pet+ApplyBehaviorFollowState】行为树已停止")
        end)
        -- 清空黑板的跟随目标
        if bb then
            bb:SetValueAsObject("Target", nil)
            ugcprint("【Pet+ApplyBehaviorFollowState】数据: Target已清空")
        else
            ugcprint("【Pet+ApplyBehaviorFollowState】错误: Blackboard为空，跳过设置Target")
        end
        -- 禁用移动能力
        pcall(function()
            UGCGenericCharacterSystem.DisableMovement(self)
            ugcprint("【Pet+ApplyBehaviorFollowState】DisableMovement已调用")
        end)
        -- 强制停止当前移动
        pcall(function()
            UGCGenericCharacterSystem.StopMove(self)
            ugcprint("【Pet+ApplyBehaviorFollowState】StopMove已调用")
        end)
        -- CharacterMovement速度归零
        pcall(function()
            local moveComp = UGCObjectUtility.GetComponentByClass(self, "UCharacterMovementComponent")
            if moveComp then
                moveComp:SetVelocity({ X = 0, Y = 0, Z = 0 })
                ugcprint("【Pet+ApplyBehaviorFollowState】CharacterMovement速度已归零")
            end
        end)
        ugcprint("【Pet+ApplyBehaviorFollowState】=== 应用跟随状态完毕（成功-非跟随模式）===")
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
    ugcprint("【Pet+EnsureWorkPercentWidget】RPC_StartWork 被调用，bool=" .. tostring(bool))
    -- 客户端需要同步打工状态，体型变化重建头顶 UI 时才能恢复进度条。
    self.IsWorking = bool == true or bool == 1 or tostring(bool) == "true"
    self.AnimTimer = UGCGameSystem.SetTimer(self, function()
        local CritTag = UGCGameplayTagSystem.RequestGameplayTag("GenericCharacterAnim.ExtendAnim")
        UGCGenericCharacterSystem.PlayAnimMontageByTag(self, CritTag, 2)
        ugcprint("[Pet+RPC_StartWork] 动画播放完成")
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
        local workDuration = math.max(60 - petWorkTimeReduceTotal, 1)
        local increment = 1.0 / workDuration
        self._WorkProgressTimer = UGCGameSystem.SetTimer(self, function()
            self._WorkProgress = math.min((self._WorkProgress or 0) + increment, 1.0)
            ugcprint(string.format("【Pet+EnsureWorkPercentWidget】计时器触发 progress=%.3f", self._WorkProgress))
        end, 1.0, true)
        ugcprint(string.format("【Pet+EnsureWorkPercentWidget】进度Timer创建 time=%d increment=%.4f timer=%s", workDuration, increment, tostring(self._WorkProgressTimer)))
    end)
    if not okCreate then
        ugcprint("【Pet+EnsureWorkPercentWidget】进度Timer创建失败: " .. tostring(errCreate))
    end
end

function Pet:StartWork(workArea, count)
    ugcprint("【Pet+StartWork】=== 开始处理宠物打工 ===")
    ugcprint("【Pet+StartWork】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", IsWorking=" .. tostring(self.IsWorking) .. ", workArea=" .. tostring(workArea) .. ", count=" .. tostring(count))

    if self:HasAuthority() then
        -- 如果宠物已在打工状态，原地重新开始（不清除位置）
        local wasWorking = self.IsWorking
    if wasWorking then
        ugcprint("[Pet+StartWork] 宠物已在打工中，原地重新开始")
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
        ugcprint("[Pet+StartWork] 开始新的打工")
    end

    if not workArea then
        ugcprint("[Pet+StartWork] 错误: workArea为nil")
        return
    end
    ugcprint("[Pet+StartWork] 工作区等级=" .. tostring(workArea.Level))

    self.PlayerController = UGCGameSystem.GetPlayerControllerByPlayerPawn(self:GetOwner())
    ugcprint("[Pet+StartWork] PlayerController=" .. tostring(self.PlayerController))
    
    local workingLevel = (math.floor((UGCAttributeSystem.GetGameAttributeValue(self, "Level") - 1) / 10) + 1) / 1.0
    ugcprint("[Pet+StartWork] 宠物工作等级=" .. tostring(workingLevel) .. ", 工作区等级=" .. tostring(workArea.Level))

    if workingLevel < workArea.Level then
        UnrealNetwork.CallUnrealRPC(self.PlayerController, self.PlayerController, "FWDRPC_Call", "ClientDengjibuzou", 1)
        ugcprint("[Pet+StartWork] 等级不足, 取消打工")
        return
    end

    ugcprint("[Pet+StartWork] 发送RPC_StartWork")
    UnrealNetwork.CallUnrealRPC(self.PlayerController, self, "RPC_StartWork", "true")
    ugcprint("[Pet+StartWork] RPC_StartWork已发送") 

        -- 服务端属性、定时器、位置与附近玩家通知流程
        ugcprint("【Pet+StartWork】=== 开始[服务端启动打工属性设置] ===")
        local SupremeAreaValue = 0
        if workArea.IsSupremeArea == true or tonumber(workArea.IsSupremeArea) == 1 then
            SupremeAreaValue = 1
            ugcprint("【Pet+StartWork】分支: workArea.IsSupremeArea为true或1，转换为数值1")
        else
            SupremeAreaValue = 0
            ugcprint("【Pet+StartWork】分支: workArea.IsSupremeArea不是true或1，转换为数值0")
        end
        ugcprint("【Pet+StartWork】数据: Behavior=3, WorkCount=" .. tostring(count) .. ", BaseWorkGold=" .. tostring(workArea.BaseWorkGold) .. ", BaseWorkExp=" .. tostring(workArea.BaseWorkExp) .. ", IsSupremeAreaRaw=" .. tostring(workArea.IsSupremeArea) .. ", SupremeAreaValue=" .. tostring(SupremeAreaValue) .. ", WorkingLevel=" .. tostring(workArea.WorkingLevel))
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
        ugcprint("【Pet+StartWork】数据: setAttrOk=" .. tostring(setAttrOk) .. ", setAttrErr=" .. tostring(setAttrErr))
        if setAttrOk then
            ugcprint("【Pet+StartWork】分支: 服务端属性设置成功, WorkCount=" .. tostring(count) .. ", WorkYou=1")
        else
            ugcprint("【Pet+StartWork】错误: " .. tostring(setAttrErr))
        end
        ugcprint("【Pet+StartWork】=== [服务端启动打工属性设置]完毕 ===")
        
        ugcprint("[Pet+StartWork] 调用ApplyBehaviorFollowState停止AI移动")
        self:ApplyBehaviorFollowState()
        
        ugcprint("[Pet+StartWork] 强制停止AI移动，设置Velocity为0")
        pcall(function()
            local moveComp = UGCObjectUtility.GetComponentByClass(self, "UCharacterMovementComponent")
            if moveComp then
                moveComp:SetVelocity({ X = 0, Y = 0, Z = 0 })
                ugcprint("[Pet+StartWork] 已设置CharacterMovement速度为0")
            end
        end)

        ugcprint("[Pet+StartWork] 步骤1: 设置IsWorking/WorkArea/TimerCount")
        
        self.WorkArea = workArea
        self.TimerCount = 0.0
        ugcprint("[Pet+StartWork] 步骤1完成")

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
        ugcprint("[Pet+StartWork] 开始计算位置: petIndex=" .. tostring(petIndex))
        local radii = {300,450,600}
        local circleIndex = math.min(math.floor((petIndex - 1) / 6) + 1, 3)
        local posInCircle = (petIndex - 1) % 6
        local angleRad = math.rad(posInCircle * 60)
        ugcprint(radii[circleIndex].."当前弧长")
        local posX = centerX + radii[circleIndex] * math.cos(angleRad)
        local posY = centerY + radii[circleIndex] * math.sin(angleRad)
        ugcprint("[Pet+StartWork] K2_SetActorLocation 开始")
        self:K2_SetActorLocation({ X = posX, Y = posY, Z = centerZ }, false)
        ugcprint("[Pet+StartWork] K2_SetActorLocation 完成")
        local alignWorkBottomOk = self:PreserveBottomAtZ(centerZ) -- 将不同体型宠物底部对齐到打工区高度
        ugcprint("【Pet+StartWork】数据: workGroundZ=" .. tostring(centerZ) .. ", alignWorkBottomOk=" .. tostring(alignWorkBottomOk))
        -- 旋转宠物朝向工作区中心（手动计算atan2，math.atan2在UGC Lua中不存在）
        local dx = centerX - posX
        local dy = centerY - posY
        ugcprint("[Pet+StartWork] 计算朝向: dx=" .. tostring(dx) .. ", dy=" .. tostring(dy))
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

        ugcprint("【Pet+StartWork】=== 开始[通知附近非拥有者显示宠物UI] ===")
        local petLocation = self:K2_GetActorLocation()
        local petName = ""
        local ownerPawn = self.Player
        local ownerPC = ownerPawn and UGCGameSystem.GetPlayerControllerByPlayerPawn(ownerPawn) or self.PlayerController
        ugcprint("【Pet+StartWork】数据: petLocation=" .. tostring(petLocation) .. ", ownerPC=" .. tostring(ownerPC) .. ", ownerPawn=" .. tostring(ownerPawn))
        if ownerPC and ownerPC.WarehouseData then
            ugcprint("【Pet+StartWork】分支: 开始从WarehouseData查询宠物名称")
            for _, data in ipairs(ownerPC.WarehouseData) do
                if data.PetActor == self then
                    petName = data.Name or ""
                    ugcprint("【Pet+StartWork】分支: 已找到宠物名称, petName=" .. tostring(petName))
                    break
                end
            end
        else
            ugcprint("【Pet+StartWork】分支: ownerPC或WarehouseData为空，使用空宠物名称")
        end
        local allPCs = UGCGameSystem.GetAllPlayerController()
        ugcprint("【Pet+StartWork】数据: allPCs=" .. tostring(allPCs) .. ", petName=" .. tostring(petName))
        if allPCs and petLocation then
            ugcprint("【Pet+StartWork】分支: 开始遍历在线玩家进行距离检测")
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
                            ugcprint("【Pet+StartWork】数据: pc=" .. tostring(pc) .. ", playerKey=" .. playerKey .. ", distance=" .. tostring(distance) .. ", bInUITrigger=" .. tostring(bInUITrigger))
                            if distance <= 1667 then
                                ugcprint("【Pet+StartWork】分支: 玩家在通知半径内，发送ClientShowAllPetUIs")
                                UnrealNetwork.CallUnrealRPC(pc, pc, "FWDRPC_Call", "ClientShowAllPetUIs", self, true, petName)
                            else
                                ugcprint("【Pet+StartWork】分支: 玩家不在通知半径内")
                            end
                        else
                            ugcprint("【Pet+StartWork】错误: playerLocation为空, pc=" .. tostring(pc))
                        end
                    else
                        ugcprint("【Pet+StartWork】错误: 未找到玩家Pawn, pc=" .. tostring(pc))
                    end
                elseif pc then
                    ugcprint("【Pet+StartWork】分支: 当前玩家为宠物拥有者，跳过通知")
                else
                    ugcprint("【Pet+StartWork】分支: 玩家控制器为空，跳过通知")
                end
            end
        else
            ugcprint("【Pet+StartWork】错误: allPCs或petLocation为空，无法通知附近玩家")
        end
        ugcprint("【Pet+StartWork】=== [通知附近非拥有者显示宠物UI]完毕：成功 ===")

        -- 通知宠物拥有者显示打工开始提示
        if self.PlayerController and petName ~= "" then
            ugcprint("【Pet+StartWork】发送ClientShowTiShi，内容=" .. tostring(petName .. "开始打工"))
            UnrealNetwork.CallUnrealRPC(self.PlayerController, self.PlayerController, "FWDRPC_Call", "ClientShowTiShi", petName .. "开始打工")
            ugcprint("【Pet+StartWork】ClientShowTiShi已发送")
        end

        -- 离线收益 UI 仅由登录结算 RPC 打开，打工开始时不显示零收益汇总
        local ownerPawn = self.Player -- 当前宠物拥有者 Pawn
        local ownerHasAuthority = ownerPawn and ownerPawn:HasAuthority() or false -- 拥有者 Pawn 是否为服务端权威实例
        ugcprint("【Pet+StartWork】分支: 打工开始不显示离线收益UI，等待登录结算RPC, ownerPawn=" .. tostring(ownerPawn) .. ", HasAuthority=" .. tostring(ownerHasAuthority))
        ugcprint("【Pet+StartWork】=== 处理宠物打工完毕：成功 ===")
    else
        ugcprint("【Pet+StartWork】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(self:HasAuthority()) .. ", IsWorking=" .. tostring(self.IsWorking) .. ", workArea=" .. tostring(workArea) .. ", count=" .. tostring(count))
        ugcprint("【Pet+StartWork】=== 处理宠物打工完毕：客户端不执行服务端打工流程 ===")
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
        ugcprint("【Pet+GetBaseModelScale】分支: 阶段编号小于1，按第一阶段处理, stageIndex=" .. tostring(stageIndex))
        safeStageIndex = 1
    elseif safeStageIndex > 5 then
        ugcprint("【Pet+GetBaseModelScale】分支: 阶段编号大于5，按第五阶段处理, stageIndex=" .. tostring(stageIndex))
        safeStageIndex = 5
    end
    local baseModelScale = PET_STAGE_BASE_SCALE_MAP[safeStageIndex] or 1.0 -- 当前阶段对应的基础模型缩放
    ugcprint("【Pet+GetBaseModelScale】数据: self=" .. tostring(self) .. ", stageIndex=" .. tostring(stageIndex) .. ", safeStageIndex=" .. tostring(safeStageIndex) .. ", baseModelScale=" .. tostring(baseModelScale))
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
        ugcprint("【Pet+GetFinalScale】分支: 未找到宠物拥有者，体型加成按0处理")
    end
    local finalScale = baseModelScale + petSizeAddRate -- 叠加玩家体型加成后的最终模型缩放
    ugcprint("【Pet+GetFinalScale】数据: self=" .. tostring(self) .. ", stageIndex=" .. tostring(stageIndex) .. ", baseModelScale=" .. tostring(baseModelScale) .. ", PetSizeAddRate=" .. tostring(petSizeAddRate) .. ", finalScale=" .. tostring(finalScale))
    return finalScale
end

-- 读取宠物 Actor 当前包围盒的底部世界 Z，用于缩放时保持脚底锚点不变
---@param actor AActor 宠物 Actor
---@return number|nil 包围盒底部世界 Z；读取失败返回 nil
local function GetActorBottomZ(actor)
    ugcprint("【Pet+GetActorBottomZ】=== 开始[读取Actor包围盒底部] ===")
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
    ugcprint("【Pet+GetActorBottomZ】数据: originZ=" .. tostring(originZ) .. ", extentZ=" .. tostring(extentZ) .. ", bottomZ=" .. tostring(bottomZ))
    ugcprint("【Pet+GetActorBottomZ】=== [读取Actor包围盒底部]完毕：成功 ===")
    return bottomZ
end

-- 将缩放后的宠物 Actor 底部恢复到指定世界 Z，避免模型随体型放大向地面下沉
---@param actor AActor 宠物 Actor
---@param targetBottomZ number 缩放前应保持的底部世界 Z
---@return boolean 是否完成底部校正
local function PreserveActorBottomZ(actor, targetBottomZ)
    ugcprint("【Pet+PreserveActorBottomZ】=== 开始[保持宠物底部锚点] ===")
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
    ugcprint("【Pet+PreserveActorBottomZ】数据: targetBottomZ=" .. tostring(anchorZ) .. ", currentBottomZ=" .. tostring(currentBottomZ) .. ", deltaZ=" .. tostring(deltaZ))
    if math.abs(deltaZ) <= 0.1 then
        ugcprint("【Pet+PreserveActorBottomZ】分支: 底部误差在0.1以内，无需移动")
        ugcprint("【Pet+PreserveActorBottomZ】=== [保持宠物底部锚点]完毕：成功-无需移动 ===")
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

    ugcprint("【Pet+PreserveActorBottomZ】分支: 已校正Actor位置, newZ=" .. tostring(newLocation.Z))
    ugcprint("【Pet+PreserveActorBottomZ】=== [保持宠物底部锚点]完毕：成功 ===")
    return true
end

-- 将宠物底部对齐到指定世界 Z，供打工区落位和缩放流程复用
---@param targetBottomZ number 目标底部世界 Z
---@return boolean 是否完成底部对齐
function Pet:PreserveBottomAtZ(targetBottomZ)
    ugcprint("【Pet+PreserveBottomAtZ】=== 开始[对齐宠物底部] ===")
    local targetZ = tonumber(targetBottomZ) -- 目标底部世界 Z
    local alignOk = PreserveActorBottomZ(self, targetZ) -- 底部对齐结果
    ugcprint("【Pet+PreserveBottomAtZ】数据: targetZ=" .. tostring(targetZ) .. ", alignOk=" .. tostring(alignOk))
    ugcprint("【Pet+PreserveBottomAtZ】=== [对齐宠物底部]完毕：" .. (alignOk and "成功" or "失败") .. " ===")
    return alignOk
end

-- 统一应用宠物体型缩放（碰撞体 + AvatarDisplayProxy显示网格 + 所有骨骼网格兜底）
---@param baseScale number 宠物阶段编号
function Pet:ApplyPetScale(baseScale)
    ugcprint("【Pet+ApplyPetScale】=== 开始[应用宠物体型缩放] ===")
    local finalScale = self:GetFinalScale(baseScale) -- 叠加玩家加成后的最终缩放值
    local hasAuthority = self and self:HasAuthority() or false -- 当前宠物实例是否具有服务端权限
    local bottomAnchorZ = GetActorBottomZ(self) -- 缩放前的宠物底部世界 Z
    self.LastFinalScale = finalScale
    ugcprint("【Pet+ApplyPetScale】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", baseScale=" .. tostring(baseScale) .. ", finalScale=" .. tostring(finalScale) .. ", bottomAnchorZ=" .. tostring(bottomAnchorZ))

    -- 1. 缩放根组件（控制碰撞体）
    local actorScaleOk, actorScaleError = pcall(function()
        self:SetActorScale3D({ X = finalScale, Y = finalScale, Z = finalScale })
    end)
    if actorScaleOk then
        ugcprint("【Pet+ApplyPetScale】分支: Actor根缩放设置成功")
    else
        ugcprint("【Pet+ApplyPetScale】错误: Actor根缩放设置失败, error=" .. tostring(actorScaleError))
    end

    if hasAuthority then
        ugcprint("【Pet+ApplyPetScale】分支: 服务端仅设置Actor根缩放，不访问客户端显示代理")
    else
        ugcprint("【Pet+ApplyPetScale】分支: 客户端开始缩放显示网格")
        local MeshClass = nil -- 客户端骨骼网格组件类型，用于兜底缩放
        local findClassOk, findClassError = pcall(function()
            MeshClass = UGCObjectUtility.FindClass("SkeletalMeshComponent")
        end)
        if findClassOk and MeshClass then
            ugcprint("【Pet+ApplyPetScale】分支: 已获取SkeletalMeshComponent类型")
        else
            ugcprint("【Pet+ApplyPetScale】错误: 获取SkeletalMeshComponent类型失败, error=" .. tostring(findClassError))
        end

        local proxyOk, proxyComp = pcall(function()
            return self.AvatarDisplayProxyComp
        end) -- 显示代理组件读取结果与组件引用
        local meshScaled = false -- CachedMasterPoseComponent 是否已完成缩放
        if proxyOk and proxyComp then
            ugcprint("【Pet+ApplyPetScale】分支: AvatarDisplayProxyComp有效")
            local masterOk, masterComp = pcall(function()
                return proxyComp.CachedMasterPoseComponent
            end) -- 显示网格弱指针读取结果与弱指针
            if masterOk and masterComp then
                ugcprint("【Pet+ApplyPetScale】分支: CachedMasterPoseComponent字段可读")
                local weakResolveOk, realMasterComp = pcall(function()
                    return UGCObjectUtility.GetObjectFromWeakObjectPtr(masterComp)
                end) -- 从弱指针解析出的实际显示组件与解析结果
                if weakResolveOk and realMasterComp then
                    ugcprint("【Pet+ApplyPetScale】分支: 显示组件弱指针有效，开始设置缩放")
                    local compScaled = pcall(function()
                        realMasterComp:SetRelativeScale3D({ X = finalScale, Y = finalScale, Z = finalScale })
                    end) -- 显示组件方法缩放是否成功
                    if not compScaled then
                        ugcprint("【Pet+ApplyPetScale】分支: SetRelativeScale3D失败，尝试属性赋值兜底")
                        compScaled = pcall(function()
                            realMasterComp.RelativeScale3D = { X = finalScale, Y = finalScale, Z = finalScale }
                        end)
                    else
                        ugcprint("【Pet+ApplyPetScale】分支: SetRelativeScale3D调用成功")
                    end
                    if compScaled then
                        meshScaled = true
                        ugcprint("【Pet+ApplyPetScale】分支: 显示组件缩放成功")
                    else
                        ugcprint("【Pet+ApplyPetScale】错误: 显示组件缩放失败")
                    end
                elseif weakResolveOk then
                    ugcprint("【Pet+ApplyPetScale】分支: 显示组件尚未创建，稍后重试")
                else
                    ugcprint("【Pet+ApplyPetScale】错误: 显示组件弱指针解析失败，稍后重试")
                end
            else
                ugcprint("【Pet+ApplyPetScale】分支: CachedMasterPoseComponent尚不可用，稍后重试, masterOk=" .. tostring(masterOk))
            end
        else
            ugcprint("【Pet+ApplyPetScale】分支: AvatarDisplayProxyComp尚不可用，稍后重试, proxyOk=" .. tostring(proxyOk))
        end

        if MeshClass then
            ugcprint("【Pet+ApplyPetScale】分支: 开始执行骨骼网格兜底缩放")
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
                            ugcprint("【Pet+ApplyPetScale】分支: 骨骼网格兜底缩放成功, componentIndex=" .. tostring(componentIndex))
                        else
                            ugcprint("【Pet+ApplyPetScale】错误: 骨骼网格兜底缩放失败, componentIndex=" .. tostring(componentIndex) .. ", error=" .. tostring(fallbackScaleError))
                        end
                    else
                        ugcprint("【Pet+ApplyPetScale】分支: 骨骼网格组件为空，跳过, componentIndex=" .. tostring(componentIndex))
                    end
                end
                ugcprint("【Pet+ApplyPetScale】数据: fallbackScaledCount=" .. tostring(scaledCount))
            else
                ugcprint("【Pet+ApplyPetScale】错误: 获取骨骼网格组件列表失败")
            end
        else
            ugcprint("【Pet+ApplyPetScale】分支: 无骨骼网格类型，跳过兜底缩放")
        end

        if meshScaled then
            ugcprint("【Pet+ApplyPetScale】分支: 显示组件已缩放，无需创建重试定时器")
        else
            ugcprint("【Pet+ApplyPetScale】分支: 显示组件尚未就绪，创建客户端重试定时器")
            if self.ScaleRetryTimer then
                ugcprint("【Pet+ApplyPetScale】分支: 清理已有缩放重试定时器")
                UGCGameSystem.ClearTimer(self, self.ScaleRetryTimer)
                self.ScaleRetryTimer = nil
            else
                ugcprint("【Pet+ApplyPetScale】分支: 当前没有旧缩放重试定时器")
            end
            self.ScaleRetryTimer = UGCGameSystem.SetTimer(self, function()
                self:RetryScaleDisplayMesh(finalScale, 1)
            end, 1, false)
        end
        self:RefreshHeadUIPosition(finalScale)
    end
    if bottomAnchorZ then
        local preserveBottomOk = PreserveActorBottomZ(self, bottomAnchorZ) -- 缩放完成后的底部位置校正结果
        ugcprint("【Pet+ApplyPetScale】数据: preserveBottomOk=" .. tostring(preserveBottomOk))
    else
        ugcprint("【Pet+ApplyPetScale】错误: 缩放前无法读取底部锚点，跳过Z轴底部校正")
    end
    ugcprint("【Pet+ApplyPetScale】=== [应用宠物体型缩放]完毕：成功 ===")
end

-- 延迟重试缩放AvatarDisplayProxyComp的显示网格（处理CachedMasterPoseComponent延迟创建问题）
---@param finalScale number 目标缩放值
---@param retryCount number 当前重试次数
function Pet:RetryScaleDisplayMesh(finalScale, retryCount)
    ugcprint("【Pet+RetryScaleDisplayMesh】=== 开始[重试宠物显示网格缩放] ===")
    local hasAuthority = self and self:HasAuthority() or false -- 当前宠物实例是否具有服务端权限
    local currentRetryCount = tonumber(retryCount) or 1 -- 当前缩放重试次数
    local retrySucceeded = false -- 本次是否成功缩放显示组件
    ugcprint("【Pet+RetryScaleDisplayMesh】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", finalScale=" .. tostring(finalScale) .. ", retryCount=" .. tostring(currentRetryCount))
    if hasAuthority then
        self.ScaleRetryTimer = nil
        ugcprint("【Pet+RetryScaleDisplayMesh】分支: 服务端不访问客户端显示代理，停止重试")
    elseif currentRetryCount > 5 then
        self.ScaleRetryTimer = nil
        ugcprint("【Pet+RetryScaleDisplayMesh】错误: 客户端显示组件连续5次未就绪，停止重试")
    else
        ugcprint("【Pet+RetryScaleDisplayMesh】分支: 客户端执行第" .. tostring(currentRetryCount) .. "次显示组件缩放")
        local retryBottomAnchorZ = GetActorBottomZ(self) -- 本次显示网格重试前的底部世界 Z
        local proxyOk, proxyComp = pcall(function()
            return self.AvatarDisplayProxyComp
        end) -- 显示代理组件读取结果与组件引用
        if proxyOk and proxyComp then
            ugcprint("【Pet+RetryScaleDisplayMesh】分支: AvatarDisplayProxyComp有效")
            local masterOk, masterComp = pcall(function()
                return proxyComp.CachedMasterPoseComponent
            end) -- 显示网格弱指针读取结果与弱指针
            if masterOk and masterComp then
                ugcprint("【Pet+RetryScaleDisplayMesh】分支: CachedMasterPoseComponent字段可读")
                local weakResolveOk, realMasterComp = pcall(function()
                    return UGCObjectUtility.GetObjectFromWeakObjectPtr(masterComp)
                end) -- 弱指针解析出的实际显示组件与解析结果
                if weakResolveOk and realMasterComp then
                    ugcprint("【Pet+RetryScaleDisplayMesh】分支: 显示组件弱指针有效，开始重试缩放")
                    retrySucceeded = pcall(function()
                        realMasterComp:SetRelativeScale3D({ X = finalScale, Y = finalScale, Z = finalScale })
                    end)
                    if retrySucceeded then
                        self.ScaleRetryTimer = nil
                        ugcprint("【Pet+RetryScaleDisplayMesh】分支: 显示组件重试缩放成功")
                    else
                        ugcprint("【Pet+RetryScaleDisplayMesh】分支: SetRelativeScale3D失败，尝试属性赋值")
                        retrySucceeded = pcall(function()
                            realMasterComp.RelativeScale3D = { X = finalScale, Y = finalScale, Z = finalScale }
                        end)
                        if retrySucceeded then
                            self.ScaleRetryTimer = nil
                            ugcprint("【Pet+RetryScaleDisplayMesh】分支: 属性赋值重试缩放成功")
                        else
                            ugcprint("【Pet+RetryScaleDisplayMesh】分支: 本次显示组件缩放失败")
                        end
                    end
                elseif weakResolveOk then
                    ugcprint("【Pet+RetryScaleDisplayMesh】分支: 显示组件弱指针尚未就绪")
                else
                    ugcprint("【Pet+RetryScaleDisplayMesh】错误: 显示组件弱指针解析失败")
                end
            else
                ugcprint("【Pet+RetryScaleDisplayMesh】分支: CachedMasterPoseComponent尚不可用, masterOk=" .. tostring(masterOk))
            end
        else
            ugcprint("【Pet+RetryScaleDisplayMesh】分支: AvatarDisplayProxyComp尚不可用, proxyOk=" .. tostring(proxyOk))
        end
        if retrySucceeded then
            if retryBottomAnchorZ then
                local preserveRetryBottomOk = PreserveActorBottomZ(self, retryBottomAnchorZ) -- 重试缩放完成后的底部位置校正结果
                ugcprint("【Pet+RetryScaleDisplayMesh】数据: preserveRetryBottomOk=" .. tostring(preserveRetryBottomOk))
            else
                ugcprint("【Pet+RetryScaleDisplayMesh】错误: 重试缩放前无法读取底部锚点，跳过Z轴底部校正")
            end
            ugcprint("【Pet+RetryScaleDisplayMesh】分支: 本次已成功，不再创建重试定时器")
        else
            ugcprint("【Pet+RetryScaleDisplayMesh】分支: 本次未成功，安排下一次重试")
            self.ScaleRetryTimer = UGCGameSystem.SetTimer(self, function()
                self:RetryScaleDisplayMesh(finalScale, currentRetryCount + 1)
            end, 1, false)
        end
    end
    if retrySucceeded then
        ugcprint("【Pet+RetryScaleDisplayMesh】=== [重试宠物显示网格缩放]完毕：成功 ===")
    else
        ugcprint("【Pet+RetryScaleDisplayMesh】=== [重试宠物显示网格缩放]完毕：等待或停止 ===")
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

-- 计算并存储打工金倍率和经验倍率（无需参数，内部获取主人属性，仅服务端执行）
function Pet:CalculateWorkRates()
    --ugcprint("【Pet+CalculateWorkRates】=== 开始[计算宠物打工倍率] ===")
    local hasAuthority = self and self:HasAuthority() or false -- 宠物当前是否为服务端权威实例
    ugcprint("【Pet+CalculateWorkRates】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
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
        ugcprint("【Pet+CalculateWorkRates】分支: 无法获取宠物主人，不计算倍率")
        ugcprint("【Pet+CalculateWorkRates】=== [计算宠物打工倍率]完毕：主人无效 ===")
    end
    else
        ugcprint("【Pet+CalculateWorkRates】分支: 当前为客户端，不执行服务端倍率计算")
        ugcprint("【Pet+CalculateWorkRates】=== [计算宠物打工倍率]完毕：客户端跳过 ===")
    end
end

local function GetCurrentTimeSec()
    return TimeUtils.GetCurrentTimeSec()
end

-- 打工进度更新定时器（实例级别，每个宠物独立计数）
-- 每次打工时长 = 60s - 宠物拥有者玩家的 PetWorkTimeReduceTotal 属性值（最低1秒）
function Pet:Timer()
    ugcprint("Pet Timer 开始")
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

    -- 基础打工时长60秒，减去缩减时间，最低保底1秒
    local workDuration = math.max(60 - petWorkTimeReduceTotal, 1)
    -- 每0.6秒的递增步长 = 0.6 / workDuration，使TimerCount在workDuration秒后达到1.0
    local increment = 0.6 / workDuration
    -- ugcprint("[Pet+Timer] workDuration=" .. tostring(workDuration) .. "s, increment=" .. tostring(increment))

    self.TimerCount = self.TimerCount + increment
    -- 用 TimerCount 作为进度值同步到客户端（每次 Tick 更新，与打工结算步调一致）
    UGCAttributeSystem.SetGameAttributeValue(self, "WorkingPercent", math.min(self.TimerCount, 1.0))
    ugcprint(string.format("【Pet+Timer】WorkingPercent=%.3f", math.min(self.TimerCount, 1.0)))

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
            ugcprint("【Pet+Timer】分支: 打工结束已通过StatusChange扣除Mood，Before=" .. tostring(mood) .. ", Result=" .. tostring(moodChangeResult))
        else
            ugcprint("【Pet+Timer】错误: 通过StatusChange扣除Mood失败，Before=" .. tostring(mood) .. ", Error=" .. tostring(moodChangeResult))
        end
        local canWorkAfter = tonumber(UGCAttributeSystem.GetGameAttributeValue(self, "CanWork")) or 0 -- StatusChange后宠物当前能否继续打工
        local hungerAfter = tonumber(UGCAttributeSystem.GetGameAttributeValue(self, "Hunger")) or 0 -- 结算后宠物饥饿值
        local cleanlinessAfter = tonumber(UGCAttributeSystem.GetGameAttributeValue(self, "Cleanliness")) or 0 -- 结算后宠物清洁值
        local healthAfter = tonumber(UGCAttributeSystem.GetGameAttributeValue(self, "HP")) or 0 -- 结算后宠物生命值
        local moodAfter = tonumber(UGCAttributeSystem.GetGameAttributeValue(self, "Mood")) or 0 -- 结算后宠物心情值
        local statusAllowsContinue = hungerAfter >= 60 and cleanlinessAfter >= 60 and healthAfter >= 60 and moodAfter >= 60 -- 四项状态是否仍满足继续打工条件
        if canWorkAfter == 2 and statusAllowsContinue then
            UGCAttributeSystem.SetGameAttributeValue(self, "CanWork", 1)
            canWorkAfter = 1
            ugcprint("【Pet+Timer】分支: CanWork旧值与四项状态不一致，已恢复CanWork=1并继续打工")
        end
        ugcprint("【Pet+Timer】数据: WorkCountBefore=" .. tostring(workCountBefore) .. ", WorkCountAfter=" .. tostring(workCountAfter) .. ", CanWorkAfter=" .. tostring(canWorkAfter) .. ", HungerAfter=" .. tostring(hungerAfter) .. ", CleanlinessAfter=" .. tostring(cleanlinessAfter) .. ", HPAfter=" .. tostring(healthAfter) .. ", MoodAfter=" .. tostring(moodAfter) .. ", StatusAllowsContinue=" .. tostring(statusAllowsContinue))
        if workCountAfter <= 0 or not statusAllowsContinue then
            ugcprint("【Pet+Timer】分支: 结算后满足停止条件，调用EndWork, CanWorkAfter=" .. tostring(canWorkAfter) .. ", WorkCountAfter=" .. tostring(workCountAfter) .. ", StatusAllowsContinue=" .. tostring(statusAllowsContinue))
            self:EndWork()
        else
            ugcprint("【Pet+Timer】分支: 结算后仍可继续打工, RemainingWorkCount=" .. tostring(workCountAfter))
        end
    end
end

function Pet:EndWork()
    ugcprint("[Pet+EndWork] 结束打工, HasAuthority=" .. tostring(self:HasAuthority()) .. ", IsWorking=" .. tostring(self.IsWorking))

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
    ugcprint("[Pet+EndWork] 定时器已清除")

    if self:HasAuthority() then
        -- 服务端：重置打工相关属性
        self.TimerCount = 0.0
        -- self.IsWorking = false
        UGCAttributeSystem.SetGameAttributeValue(self, "WorkCount", 0)
        UGCAttributeSystem.SetGameAttributeValue(self, "WorkYou", 0) -- 标记宠物不在打工
        UGCAttributeSystem.SetGameAttributeValue(self, "Behavior", 2)
        UGCAttributeSystem.SetGameAttributeValue(self, "WorkingPercent", 0)
        ugcprint("[Pet+EndWork] 服务端属性已重置, WorkCount=0, WorkYou=0, Behavior=2, WorkingPercent=0")

        -- 传送宠物回出生点（与仓库手动终止保持一致）
        local TeleportLocation = {
            X = 4920.0,
            Y = -8690.0,
            Z = 450.0
        }
        pcall(function()
            self:K2_SetActorLocation(TeleportLocation, false, false, false)
            ugcprint("[Pet+EndWork] 宠物已传送回家")
        end)

        -- 工作区宠物计数-1
        pcall(function()
            if self.WorkArea then
                local count = self.WorkArea.SelfPetCount or 0
                if count > 0 then
                    self.WorkArea.SelfPetCount = count - 1
                    ugcprint("[Pet+EndWork] 工作区宠物计数-1, 当前=" .. tostring(self.WorkArea.SelfPetCount))
                else
                     ugcprint("[Pet+EndWork] 工作区宠物计数已是0, 跳过减1")
                end
            else
                 ugcprint("[Pet+EndWork] WorkArea为空, 跳过计数-1")
            end
        end)

        ugcprint("【Pet+EndWork】=== 开始[通知范围玩家隐藏助力UI] ===")
        ugcprint("【Pet+EndWork】数据: playersInUITrigger=" .. tostring(self._playersInUITrigger))
        if self._playersInUITrigger then
            for playerKey, pc in pairs(self._playersInUITrigger) do
                if pc then
                    local expectedKey = tostring(pc)
                    ugcprint("【Pet+EndWork】数据: playerKey=" .. tostring(playerKey) .. ", expectedKey=" .. expectedKey .. ", pc=" .. tostring(pc))
                    if playerKey == expectedKey then
                        ugcprint("【Pet+EndWork】分支: 范围记录有效，发送ClientNotifyWorkEnd并保留名称和等级UI")
                        UnrealNetwork.CallUnrealRPC(pc, pc, "FWDRPC_Call", "ClientNotifyWorkEnd", self)
                    else
                        ugcprint("【Pet+EndWork】分支: 范围记录键不匹配，跳过该记录")
                    end
                else
                    ugcprint("【Pet+EndWork】错误: 范围记录中的玩家控制器为空, playerKey=" .. tostring(playerKey))
                end
            end
        else
            ugcprint("【Pet+EndWork】分支: _playersInUITrigger为空，无范围玩家需要通知")
        end
        ugcprint("【Pet+EndWork】=== [通知范围玩家隐藏助力UI]完毕：成功 ===")
    else
        ugcprint("【Pet+EndWork】分支: 客户端不执行服务端状态重置和范围玩家通知")
    end

    -- 通知客户端结束动画
    pcall(function()
        local pc = self.PlayerController 
        if pc then
            UnrealNetwork.CallUnrealRPC(pc, self, "RPC_EndAnimer")
            ugcprint("[Pet+EndWork] RPC_EndAnimer已发送")
        end
    end)
    ugcprint("[Pet+EndWork] 打工状态已重置")
end

function Pet:RPC_EndAnimer()
    ugcprint("[Pet+RPC_EndAnimer] 客户端结束动画")
    pcall(function()
        if self.AnimTimer then
            UGCGameSystem.ClearTimer(self, self.AnimTimer)
            self.AnimTimer = nil
            ugcprint("[Pet+RPC_EndAnimer] AnimTimer已清除")
        end
    end)
    -- 清理打工进度 3DUI 和进度模拟定时器
    pcall(function()
        self._WorkProgress = 0 -- 客户端进度缓存，结束打工时立即归零，避免下次绑定沿用100%
        self:RemoveWorkPercentWidget()
        if self._WorkProgressTimer then
            UGCGameSystem.ClearTimer(self, self._WorkProgressTimer)
            self._WorkProgressTimer = nil
        end
        ugcprint("【Pet+RPC_EndAnimer】客户端进度缓存已归零并移除打工进度UI")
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
                ugcprint("【Pet+HealthReduceTimer】分支: 已通过StatusChange扣除HP，Before=" .. tostring(curHP) .. ", Result=" .. tostring(hpChangeResult))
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
                ugcprint("【Pet+HealthReduceTimer】分支: 已通过StatusChange增加HP，Before=" .. tostring(curHP) .. ", Result=" .. tostring(hpChangeResult))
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
    ugcprint("【Pet+ReceiveBeginPlay】分支: 跳过 EnsurePowerCharmWidget，等待业务显隐")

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
    ugcprint("【Pet+ReceiveEndPlay】=== 开始[清理宠物运行时资源] ===")
    local hasAuthority = self and self:HasAuthority() or false -- 当前宠物实例是否具有服务端权限
    local runtimeTimerType = type(self.RuntimeTimerHandles) -- Lua 运行时定时器集合的实际类型
    ugcprint("【Pet+ReceiveEndPlay】数据: self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority) .. ", RuntimeTimerHandlesType=" .. tostring(runtimeTimerType))

    -- 清理所有通过 RuntimeTimerHandles 数组管理的定时器。
    if runtimeTimerType == "table" then
        ugcprint("【Pet+ReceiveEndPlay】分支: RuntimeTimerHandles为Lua数组，开始逐项清理")
        local cleanedCount = 0 -- 已成功调用清理接口的定时器数量
        for timerIndex, timer in ipairs(self.RuntimeTimerHandles) do
            if timer then
                ugcprint("【Pet+ReceiveEndPlay】分支: 定时器句柄有效，开始清理, timerIndex=" .. tostring(timerIndex) .. ", timer=" .. tostring(timer))
                local clearOk, clearError = pcall(function()
                    UGCGameSystem.ClearTimer(self, timer)
                end)
                if clearOk then
                    cleanedCount = cleanedCount + 1
                    ugcprint("【Pet+ReceiveEndPlay】分支: 定时器清理调用成功, timerIndex=" .. tostring(timerIndex))
                else
                    ugcprint("【Pet+ReceiveEndPlay】错误: 定时器清理失败, timerIndex=" .. tostring(timerIndex) .. ", error=" .. tostring(clearError))
                end
            else
                ugcprint("【Pet+ReceiveEndPlay】分支: 定时器句柄为空，跳过, timerIndex=" .. tostring(timerIndex))
            end
        end
        self.RuntimeTimerHandles = nil
        ugcprint("【Pet+ReceiveEndPlay】数据: cleanedCount=" .. tostring(cleanedCount))
    else
        ugcprint("【Pet+ReceiveEndPlay】分支: RuntimeTimerHandles不是Lua数组，无需遍历, type=" .. tostring(runtimeTimerType))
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
                    ugcprint(string.format("【Pet+ReceiveEndPlay】从 WarehouseData 移除脏数据, 索引=%d", wi))
                    break
                end
            end
        end
    end

    if Pet.SuperClass and Pet.SuperClass.ReceiveEndPlay then
        ugcprint("【Pet+ReceiveEndPlay】分支: 调用父类ReceiveEndPlay")
        Pet.SuperClass.ReceiveEndPlay(self)
    else
        ugcprint("【Pet+ReceiveEndPlay】分支: 父类ReceiveEndPlay不存在")
    end
    ugcprint("【Pet+ReceiveEndPlay】=== [清理宠物运行时资源]完毕：成功 ===")
end

--- 声明需要从服务端复制到客户端的宠物业务字段。
--- @return table string[] 需要复制的字段名称列表
function Pet:GetReplicatedProperties()
    ugcprint("【Pet+GetReplicatedProperties】=== 开始[声明宠物复制字段] ===")
    local replicatedProperties = { "Name" } -- 宠物权威显示名称，供旁观客户端的名称3DUI实时读取。
    ugcprint("【Pet+GetReplicatedProperties】数据: self=" .. tostring(self)
        .. ", HasAuthority=" .. tostring(self:HasAuthority())
        .. ", properties=" .. tostring(replicatedProperties[1]))
    ugcprint("【Pet+GetReplicatedProperties】=== [声明宠物复制字段]完毕：成功 ===")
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
