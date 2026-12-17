-- 二级打工区共用的客户端交互；复用低级区的盒体采样、工作牌与选宠入口。
-- 进出不结算，转生和等级仍由 WorkAreaSystem.CheckAssignment 检查所选宠物。
local Zone = {}
local Care = require("Script.Common.Utils.CareZoneSkillHelper")
local Mount = require("Script.Common.Utils.WorkingAreaDisplayMount")
local Areas = require("Script.Common.Utils.WorkAreaSystem")
local BUTTON = "Asset/Blueprint/Prefabs/UI/AN_DKDGQ.AN_DKDGQ_C"

local function hide(owner)
    local button = owner.WorkingBtn
    owner.WorkingBtn, owner.ZoneLocalPC, owner.ZoneLocalPawn = nil, nil, nil
    if button then
        pcall(UGCWidgetManagerSystem.HideWidget, button)
        pcall(UGCWidgetManagerSystem.DestroyWidget, button)
    end
end

local function show(owner, pc, pawn)
    local class = UGCObjectUtility.LoadClass(UGCGameSystem.GetUGCResourcesFullPath(BUTTON))
    local button = class and UserWidget.NewWidgetObjectBP(pc, class)
    if not button then
        -- 资源仍在加载时不对玩家永久封锁；限频到约每秒一次。
        owner.ZoneRetry = 10
        return
    end
    owner.WorkingBtn, owner.ZoneLocalPC, owner.ZoneLocalPawn = button, pc, pawn
    button:AddToViewport(50)
    pc:SetWorkArea(owner)
end

-- 工作牌属于本地可见端，不等于非 Authority（单机/监听主机自己也有画面）。
-- 控制器可能晚于 BeginPlay，牌也可能在视口重建后才失效。按秒补挂，
-- 复用与一级完全相同的 Mount / Work.Work_C；Mount 负责验证成员并避免重复实例。
local PLATE_PROBE_INTERVAL = 1
local PlateStates = setmetatable({}, { __mode = "k" })

local function isDedicatedServer(owner)
    local ok, dedicated = pcall(function()
        return KismetSystemLibrary.IsDedicatedServer(owner)
    end)
    -- 部分运行端若没有暴露该函数，仍由本地 PC 守门，不创建服务器 UI。
    return ok and dedicated == true
end

local function unmountPlate(owner)
    if owner.WorkDistrictUIEntryKey then
        Mount.Unregister(owner, owner.AreaId)
    end
    owner.WorkDistrictUIInstanceIndex = nil
end

local function startLocalPlate(owner, cfg)
    if PlateStates[owner] or isDedicatedServer(owner) then return end
    local offset = {X=0, Y=0, Z=cfg.PlateOffsetZ}
    local state = {}
    PlateStates[owner] = state
    local function tick()
        if owner.ZoneShutdown or PlateStates[owner] ~= state then return end
        local ok, err = pcall(function()
            local pc = UGCGameSystem.GetLocalPlayerController()
            if state.pc and pc ~= state.pc then
                unmountPlate(owner)
            end
            state.pc = pc
            if not pc then return end
            Mount.Register(owner, owner.AreaId, 2, nil, offset)
        end)
        if not ok and not state.probeFailed then
            ugcprint("【WorkingArea】本地打工牌将在下次重试：" .. tostring(owner.AreaId) .. " " .. tostring(err))
        end
        state.probeFailed = not ok
    end
    tick()
    -- 查询不到本地控制器仍保留补挂机会；专用服务器已在上面排除。
    local ok, timer = pcall(UGCGameSystem.SetTimer, owner, tick, PLATE_PROBE_INTERVAL, true)
    if ok and timer then
        state.timer = timer
    else
        ugcprint("【WorkingArea】本地打工牌定时器未建立：" .. tostring(owner.AreaId))
    end
end

local function stopLocalPlate(owner)
    local state = PlateStates[owner]
    PlateStates[owner] = nil -- 先使旧回调失效，再撤销定时器。
    if state then Care.StopZoneSampler(owner, state.timer) end
    unmountPlate(owner)
end

local function sample(owner)
    if owner.ZoneShutdown or owner:HasAuthority() then return end
    local pc = UGCGameSystem.GetLocalPlayerController()
    local pawn = pc and UGCGameSystem.GetPlayerPawnByPlayerController(pc)
    if owner.WorkingBtn and (pc ~= owner.ZoneLocalPC or pawn ~= owner.ZoneLocalPawn) then
        hide(owner)
    end
    if not pc then return end

    if not pawn then return end
    local actors = Care.QueryPlayersInZone(owner)
    if not actors then return end  -- 一次查询失败不当作离区，避免按钮闪烁
    for i = 1, #actors do
        if actors[i] == pawn then
            if not owner.WorkingBtn then
                if (owner.ZoneRetry or 0) > 0 then
                    owner.ZoneRetry = owner.ZoneRetry - 1
                else
                    show(owner, pc, pawn)
                end
            end
            return
        end
    end
    owner.ZoneRetry = nil
    if owner.WorkingBtn then hide(owner) end
end

local function setWorkingLevel(owner, level)
    -- 客户端只读门槛；写游戏属性是服务端接口。
    if owner:HasAuthority() then
        local ok = pcall(UGCAttributeSystem.SetGameAttributeValue, owner, "WorkingLevel", level)
        if not ok then ugcprint("【WorkingArea】打工等级写入失败：" .. tostring(owner.AreaId)) end
    end
end

function Zone.Begin(owner, index)
    if owner.ZoneLive then return end
    local cfg = Areas.GetAreaConfig(index)
    if not cfg or cfg.Index ~= index or cfg.IsLegacy then
        ugcprint("【WorkingArea】缺少打工区配置：" .. tostring(index))
        return
    end
    owner.AreaId = cfg.AreaId
    owner.Level, owner.WorkingLevel = cfg.WorkingLevelReq, cfg.WorkingLevelReq
    owner.BaseWorkGold, owner.BaseWorkExp = cfg.BaseGold, cfg.BaseExp
    owner.IsSupremeArea = cfg.IsSupremeArea == true
    owner.ZoneShutdown, owner.ZoneLive = false, true
    owner.ZoneRetry = nil
    -- 不隐藏整个区域 Actor；只隐藏调试用的 Sphere，保留 Box 检测及 3D 牌锚点。
    pcall(function() owner:SetActorHiddenInGame(false) end)
    pcall(function() if owner.Sphere then owner.Sphere:SetHiddenInGame(true, true) end end)
    startLocalPlate(owner, cfg)
    if owner:HasAuthority() then
        setWorkingLevel(owner, cfg.WorkingLevelReq)
        if index==11 then owner.ZoneSampleTimer=require("Script.Common.Utils.TaskCenterServer").WatchArea(owner,index) end
        -- 延迟回写的时机沿用各区旧值，禁止在 EndPlay 后继续回调。
        owner.ZoneLevelTimer = UGCGameSystem.SetTimer(owner, function()
            if not owner.ZoneShutdown then setWorkingLevel(owner, cfg.WorkingLevelReq) end
        end, index == 11 and 5 or 1, false)
        return
    end
    owner.ZoneSampleTimer = Care.StartZoneSampler(owner, function() sample(owner) end)
    sample(owner)
end

function Zone.EndPlay(owner)
    if owner.ZoneShutdown then return end
    owner.ZoneShutdown, owner.ZoneLive = true, false
    Care.StopZoneSampler(owner, owner.ZoneSampleTimer)
    Care.StopZoneSampler(owner, owner.ZoneLevelTimer)
    owner.ZoneSampleTimer, owner.ZoneLevelTimer = nil, nil
    hide(owner)
    stopLocalPlate(owner)
end

return Zone
