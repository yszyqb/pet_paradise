---@class SpawnBox_Blueprint_C:AActor
---@field DefaultSceneRoot1 USceneComponent
--Edit Below--
local SpawnBox_Blueprint = {
    SpawnedBox = nil,      -- 当前管理的Box实例
    BoxClassPath = nil,    -- Box蓝图路径
    BoxClass = nil,        -- Box蓝图类
    OriginLocation = nil,  -- Box初始生成位置
    OriginRotation = nil,  -- Box初始生成旋转
}

function SpawnBox_Blueprint:ReceiveBeginPlay()
    SpawnBox_Blueprint.SuperClass.ReceiveBeginPlay(self)

    -- 注册为全局管理器，方便Box死亡时通知
    _G.SpawnBoxManager = self

    -- 加载TargetDummy蓝图类
    self.BoxClassPath = UGCGameSystem.GetUGCResourcesFullPath("Asset/Blueprint/Prefabs/LevelEntities/TargetDummy.TargetDummy_C")
    self.BoxClass = UGCObjectUtility.LoadClass(self.BoxClassPath)

    -- 记录初始位置
    self.OriginLocation = self:K2_GetActorLocation()
    self.OriginRotation = self:K2_GetActorRotation()

    -- 仅在服务端初始生成Box，客户端等待复制
    if self:HasAuthority() then
        self:SpawnBox()
    end
end

--- 打印当前场景中Box的数量
function SpawnBox_Blueprint:PrintBoxCount()
    local BoxList = UGCGameSystem.GetAllActorsOfClass(self.BoxClass)
    local Count = 0
    if BoxList then
        Count = #BoxList
    end
    ugcprint(string.format("SpawnBox_Blueprint -- 当前场景Box数量: %d", Count))
end

--- 获取固定生成位置
function SpawnBox_Blueprint:GetSpawnLocation()
    return Vector.New(18807.416016, 38164.175781, 250.909698)
end

--- 生成一个新的Box
function SpawnBox_Blueprint:SpawnBox()
    if not self.BoxClass then
        self.BoxClass = UGCObjectUtility.LoadClass(self.BoxClassPath)
        if not self.BoxClass then
            ugcprint("SpawnBox_Blueprint:SpawnBox -- 加载Box类失败")
            return nil
        end
    end

    -- self:PrintBoxCount()
    local SpawnLocation = self:GetSpawnLocation()

    local NewBox = UGCActorComponentUtility.SpawnActor(self, self.BoxClass, SpawnLocation, self.OriginRotation, Vector.New(1,1,1), nil)
    if NewBox then
        self.SpawnedBox = NewBox
        ugcprint("SpawnBox_Blueprint:SpawnBox -- 生成Box成功")
    else
        ugcprint("SpawnBox_Blueprint:SpawnBox -- 生成Box失败")
    end

    -- self:PrintBoxCount()
    return NewBox
end

--- Box死亡回调，3秒后复活
---@param BoxActor AActor 死亡的Box
function SpawnBox_Blueprint:OnBoxDied(BoxActor)
    if not self:HasAuthority() then
        return
    end

    ugcprint("SpawnBox_Blueprint:OnBoxDied -- Box死亡, 3秒后复活")

    local SelfRef = self
    local RespawnDelegate = ObjectExtend.CreateDelegate(self, function()
        if UGCObjectUtility.IsObjectValid(SelfRef) then
            SelfRef:SpawnBox()
            ugcprint("SpawnBox_Blueprint:OnBoxDied -- Box复活完成")
        end
        ObjectExtend.DestroyDelegate(RespawnDelegate)
    end)
    KismetSystemLibrary.K2_SetTimerDelegateForLua(RespawnDelegate, self, 3.0, false)
end

--- GM调试：手动立即重生Box
function SpawnBox_Blueprint:GMRespawnBox()
    if not self:HasAuthority() then
        return
    end

    -- 销毁现有Box（如果存在）
    if self.SpawnedBox and UGCObjectUtility.IsObjectValid(self.SpawnedBox) then
        UGCActorComponentUtility.DestroyActor(self.SpawnedBox)
        self.SpawnedBox = nil
        ugcprint("SpawnBox_Blueprint:GMRespawnBox -- 销毁旧Box")
    end

    self:SpawnBox()
    ugcprint("SpawnBox_Blueprint:GMRespawnBox -- GM手动重生Box完成")
end

function SpawnBox_Blueprint:GetReplicatedProperties()
    return
end

return SpawnBox_Blueprint
