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

local function sample(owner)
    if owner.ZoneShutdown or owner:HasAuthority() then return end
    local pc = UGCGameSystem.GetLocalPlayerController()
    local pawn = pc and UGCGameSystem.GetPlayerPawnByPlayerController(pc)
    if owner.WorkingBtn and (pc ~= owner.ZoneLocalPC or pawn ~= owner.ZoneLocalPawn) then
        hide(owner)
    end
    if not pc then return end

    -- PC 可能晚于 BeginPlay。仅补挂缺失的实例，不碰有效牌匾或别区的实例。
    if owner.WorkDistrictUIInstanceIndex == nil then
        if (owner.PlateRetry or 0) <= 0 then
            Mount.Register(owner, owner.AreaId, 2)
            owner.PlateRetry = 10
        else
            owner.PlateRetry = owner.PlateRetry - 1
        end
    end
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
    owner.PlateRetry, owner.ZoneRetry = nil, nil
    -- 不隐藏整个区域 Actor；只隐藏调试用的 Sphere，保留 Box 检测及 3D 牌锚点。
    pcall(function() owner:SetActorHiddenInGame(false) end)
    pcall(function() if owner.Sphere then owner.Sphere:SetHiddenInGame(true, true) end end)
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
    if owner.WorkDistrictUIEntryKey then
        Mount.Unregister(owner, owner.AreaId)
    end
    owner.WorkDistrictUIInstanceIndex = nil
end

return Zone
