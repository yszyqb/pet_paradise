-- OpenShop 全屏子页路由。只维护一份当前实例；页面关闭或外部销毁都走同一条回程。
local Router = {}
local Guard = require("Script.Common.UI.FullScreenHudGuard")
local TAG = "OpenShop.PetSystems"
local ENTRY = "Asset/UI/Entry/PetEntryUI.PetEntryUI_C"
local TITLE = "Asset/Blueprint/Prefabs/UI/Title/TitleUI.TitleUI_C"
local OLD_PERSONAL = "Asset/Blueprint/Prefabs/UI/GeRenXingXi/GeRenXinXi.GeRenXinXi_C"
local REBORN = "Asset/Blueprint/Prefabs/UI/Reborn/RebornUI.RebornUI_C"
local paths = {entry=ENTRY,reborn=REBORN,title=TITLE,legacy=TITLE}
local active

local function valid(o)
    if not o then return false end
    if UGCObjectUtility and UGCObjectUtility.IsObjectValid then
        local ok, live = pcall(UGCObjectUtility.IsObjectValid, o)
        if ok then return live == true end
    end
    return true
end

local function release(state)
    if active ~= state or state.closing then return end
    state.closing = true
    if state.guard then
        local ok = pcall(Guard.Exit, TAG)
        -- 只恢复发起本次操作的同一主菜单，不重建界面，也不覆盖其他全屏页的 HUD 锁。
        if state.owner == _G._OpenShopWidget and valid(state.owner) and not Guard.IsActive() then
            pcall(function()
                local vis = state.visibility or ESlateVisibility.SelfHitTestInvisible
                state.owner:SetVisibility(vis)
                if state.focused and valid(state.button) then state.button:SetUserFocus(state.pc) end
            end)
        end
        if not ok then ugcprint("[PetMenuRouter] HUD 还原异常") end
    end
    active = nil
end

function Router.Returned(widget)
    local state = active
    if not state or not widget or state.page ~= widget then return false end
    release(state)
    return true
end

function Router.OwnerRemoved(owner)
    local state = active
    if state and state.owner == owner then
        release(state)
        if valid(state.page) then pcall(function() state.page:RemoveFromParent() end) end
    end
end

local function load(path)
    local full = UGCGameSystem.GetUGCResourcesFullPath(path)
    if not full or full == "" then return nil end
    return UE.LoadClass(full)
end

local function create(state)
    local pc = STExtraGameplayStatics.GetFirstPlayerController(state.owner)
    if not pc then return false end
    state.pc = pc
    local cls = load(paths[state.mode])
    -- 仅保留原「成就」按钮已有的兼容回退。新「称号」缺资源时绝不误打开个人信息。
    if not cls and state.mode == "legacy" then
        cls = load(OLD_PERSONAL)
        state.personal = true
    end
    if not cls then return false end
    local page = UserWidget.NewWidgetObjectBP(pc, cls)
    if not valid(page) then return false end
    state.page = page
    if state.mode == "entry" then
        -- 明确指定模式，空仓也不能把词条页降级为模拟洗练。
        local entry = require("Script.UI.Entry.PetEntryUI")
        if not entry.SetMenuMode(page, state.mode, nil) then return false end
    end
    if not state.personal then
        pcall(function() state.visibility = state.owner:GetVisibility() end)
        pcall(function() state.focused = state.button:HasUserFocus(pc) end)
        state.guard = true
        Guard.Enter(TAG)
        if active ~= state then return false end
    end
    if page:AddToViewport(1000) == false or active ~= state then return false end
    if state.personal then release(state) end
    return true
end

function Router.Open(owner, mode, button)
    if not paths[mode] or not valid(owner) or owner ~= _G._OpenShopWidget or owner.bMenuExpanded == false then
        return nil
    end
    if active and active.page and not active.closing and not valid(active.page) then release(active) end
    if active or Guard.IsActive() then return nil end
    local state = {owner=owner, mode=mode, button=button}
    active = state
    local ok, opened = pcall(create, state)
    if ok and opened then return state.page end
    if active == state then
        if valid(state.page) then pcall(function() state.page:RemoveFromParent() end) end
        release(state)
    end
    if UGCWidgetManagerSystem and UGCWidgetManagerSystem.ShowTipsUI then
        local label = mode == "entry" and "词条" or (mode == "reborn" and "转生" or "称号")
        pcall(UGCWidgetManagerSystem.ShowTipsUI, label .. "页面暂时无法打开，请重试")
    end
    ugcprint("[PetMenuRouter] 页面未打开，保留原菜单：" .. tostring(mode))
    return nil
end

return Router
