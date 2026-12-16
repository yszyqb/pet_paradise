---@class ditu_C:UUserWidget
---@field Button_93 UButton
---@field Button_162 UButton
---@field Button_260 UButton
---@field Button_353 UButton
---@field Button_413 UButton
---@field Image_0 UImage
---@field Img_Carousel UImage
---@field Img_DropTower UImage
---@field Img_Ferris UImage
---@field Img_Island UImage
--Edit Below--
local WidgetLayoutHelper = require("Script.Common.Utils.WidgetLayoutHelper") -- 主界面布局统一切换器（幂等 + 失败重试 + 延迟兜底）
local ditu = { bInitDoOnce = false } 
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）
-- 两层地图的布局、美术、点击区域均在原生 ditu 蓝图。脚本只负责切页、填充配置和走原传送流程。
local WorkAreaConfig = require("Script.Common.Utils.WorkAreaConfig")
local legacyNames = {
    "初级打工区", "入门打工区", "进阶打工区", "精英工作区", "高级打工区",
    "资深打工区", "专家打工区", "大师打工区", "宗师打工区", "王者打工区",
}
local function destination(index)
    if legacyNames[index] then
        -- 老 1..10 区原生 Level 为打工等级，对应 floor(宠物等级 / 10) + 1。
        return legacyNames[index], "宠物 " .. math.max(1, (index - 1) * 10) .. " 级"
    end
    local cfg = WorkAreaConfig.Get(index)
    if not cfg or not cfg.Name or not cfg.LevelReq or not cfg.RebornReq then return end
    return cfg.Name, string.format("宠物 %d 级", cfg.LevelReq)
end

local function levelColor(unlocked,isName)
    local c
    if unlocked == nil then
        c = {R=.242,G=.142,B=.072,A=1}
    elseif unlocked then
        c = isName and {R=.106,G=.042,B=.011,A=1} or {R=.215,G=.105,B=.020,A=1}
    else
        c = {R=.20,G=.165,B=.125,A=1}
    end
    return {SpecifiedColor=c,ColorUseRule=0}
end

local function updateLevels(self)
    local ui = self.AtlasView
    local page = self.AtlasPage
    if not ui or (page ~= "Desert" and page ~= "Forest") then return end
    local start = page == "Desert" and 0 or 10
    ui.Title:SetText(start == 0 and "沙漠遗迹  ·  传送点" or "矿坑森林  ·  传送点")
    for i=1,10 do
        local index = start + i
        local name, requirement = destination(index)
        local unlocked = nil
        if self.AtlasUnlockMask ~= nil then
            unlocked = math.floor(self.AtlasUnlockMask / (2 ^ (index-1))) % 2 == 1
        end
        ui["Name"..i]:SetText(name or "暂未开放")
        ui["Need"..i]:SetText(requirement or "")
        ui["Name"..i]:SetColorAndOpacity(levelColor(unlocked,true))
        ui["Need"..i]:SetColorAndOpacity(levelColor(unlocked,false))
    end
end

local function requestUnlocks(self)
    local pc = UGCGameSystem.GetLocalPlayerController()
    if not pc or self.AtlasUnlockPending or self.AtlasUnlockMask ~= nil then return end
    pc._AtlasUnlockSeq = ((pc._AtlasUnlockSeq or 0) % 1048576) + 1
    self.AtlasUnlockPC = pc
    self.AtlasUnlockSeq = pc._AtlasUnlockSeq
    self.AtlasUnlockPending = true
    pc._AtlasUnlockCallback = function(mask)
        if not self.AtlasClosing then
            self.AtlasUnlockPending = false
            self.AtlasUnlockMask = mask
            updateLevels(self)
        end
    end
    local ok = pcall(UnrealNetwork.CallUnrealRPC,pc,pc,"KHDRPC_Call","MapAtlasWorkUnlocks",self.AtlasUnlockSeq)
    if not ok then self.AtlasUnlockPending = false end
end

local function switchAtlas(self, page)
    local ui = self.AtlasView
    if not ui or self.AtlasClosing then return end
    self.AtlasPage = page
    if page == "Desert" or page == "Forest" then
        updateLevels(self)
        requestUnlocks(self)
    end
    local V = ESlateVisibility
    ui.Home:SetVisibility(page == "Home" and V.SelfHitTestInvisible or V.Collapsed)
    ui.List:SetVisibility((page == "Desert" or page == "Forest") and V.SelfHitTestInvisible or V.Collapsed)
    ui.Center:SetVisibility(page == "Center" and V.SelfHitTestInvisible or V.Collapsed)
    ui.BackPanel:SetVisibility(page ~= "Home" and V.SelfHitTestInvisible or V.Collapsed)
end

local function travel(self, number)
    if self.AtlasClosing then return end
    local pc = UGCGameSystem.GetLocalPlayerController()
    if not pc then return end
    self.AtlasClosing = true
    UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "Map", number)
    self:Button_93_OnClicked()
end

local function installAtlas(self)
    local ui = {}
    local function find(key)
        local w = self:GetWidgetFromName("Atlas"..key)
        if not w then error("Missing native map widget: "..key) end
        ui[key] = w
    end
    for _,key in ipairs({"Pages","Home","List","Center","Title","BackPanel","Close","Back",
        "Island","Mine","Ruin","RuinLabelHit","Clean","Feed","Play"}) do find(key) end
    for i=1,10 do
        for _,prefix in ipairs({"Card","Name","Need"}) do find(prefix..i) end
    end
    self.AtlasView = ui
    self.AtlasClosing = false
    self.AtlasUnlockMask = nil
    self.AtlasUnlockPending = false
    local function bind(key, fn)
        local widget = ui[key]
        widget.OnMouseButtonDownEvent:Bind(fn,self)
    end
    bind("Close", function(owner) if not owner.AtlasClosing then owner.AtlasClosing=true; owner:Button_93_OnClicked() end end)
    bind("Back", function(owner) switchAtlas(owner,"Home") end)
    bind("Island", function(owner) switchAtlas(owner,"Center") end)
    bind("Ruin", function(owner) switchAtlas(owner,"Desert") end)
    bind("RuinLabelHit", function(owner) switchAtlas(owner,"Desert") end)
    bind("Mine", function(owner) switchAtlas(owner,"Forest") end)
    -- 中心岛：建筑和名牌都可点。摩天轮直达入口，木马和跳楼机仍使用原游玩区传送。
    -- 兼容旧资源包：额外控件缺失时不影响原本的三张传送牌及其他地图页。
    local function bindIsland(key, number)
        if not ui[key] then
            local ok, widget = pcall(self.GetWidgetFromName, self, "Atlas"..key)
            if not ok or not widget then return end
            ui[key] = widget
        end
        bind(key, function(owner)
            if owner.AtlasPage == "Center" then travel(owner, number) end
        end)
    end
    bindIsland("Clean", 2)
    bindIsland("BathPoi", 2)
    bindIsland("Feed", 3)
    bindIsland("DinerPoi", 3)
    bindIsland("WheelLabel", 5)
    bindIsland("WheelPoi", 5)
    for _,key in ipairs({"Play","CarouselPoi","DropLabel","DropPoi"}) do
        bindIsland(key, 4)
    end
    for i=1,10 do
        local slot = i
        bind("Card"..i,function(owner)
            if owner.AtlasPage~="Desert" and owner.AtlasPage~="Forest" then return end
            local index = slot + (owner.AtlasPage=="Forest" and 10 or 0)
            if destination(index) then travel(owner,100 + index) end
        end)
    end
    switchAtlas(self,"Home")
    ui.Pages:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
end

local function tryAtlas(self)
    local ok = pcall(installAtlas, self)
    if ok then return end
    -- 混合版本、资源更新途中或查找失败时，让原有地图继续工作。
    self.AtlasView = nil
    pcall(function()
        local layer = self:GetWidgetFromName("AtlasPages")
        if layer then layer:SetVisibility(ESlateVisibility.Collapsed) end
    end)
    for _,key in ipairs({"Button_93","Button_162","Button_260","Button_353","Button_413",
        "Image_0","Img_Island","Img_Carousel","Img_DropTower","Img_Ferris"}) do
        local old = self[key]
        if old then old:SetVisibility(ESlateVisibility.Visible) end
    end
end

function ditu:Construct()
	self:InitMotion()
	self:LuaInit();
	local ShopLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/ShanDian/ShanDianZhuUI.ShanDianZhuUI_C')
	WidgetLayoutHelper.SetLayout(ShopLayoutPath)
	PlayerControllers = UGCGameSystem.GetLocalPlayerController()
	tryAtlas(self)
end
-- function ditu:Tick(MyGeometry, InDeltaTime)
-- end
-- function ditu:Destruct()
-- end
-- [Editor Generated Lua] function define Begin:
function ditu:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	self.Button_93.OnClicked:Add(self.Button_93_OnClicked, self);
	self.Button_162.OnClicked:Add(self.Button_162_OnClicked, self);
	self.Button_260.OnClicked:Add(self.Button_260_OnClicked, self);
	self.Button_353.OnClicked:Add(self.Button_353_OnClicked, self);
	self.Button_413.OnClicked:Add(self.Button_413_OnClicked, self);
	-- [Editor Generated Lua] BindingEvent End;
end
function ditu:Button_93_OnClicked()
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	WidgetLayoutHelper.SetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	return nil;
end
function ditu:Button_162_OnClicked()
	UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "Map", 1);
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	WidgetLayoutHelper.SetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	return nil;
end
function ditu:Button_260_OnClicked()
	UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "Map", 2);
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	WidgetLayoutHelper.SetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	return nil;
end
function ditu:Button_353_OnClicked()
	UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "Map", 3);
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	WidgetLayoutHelper.SetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	return nil;
end
function ditu:Button_413_OnClicked()
	UnrealNetwork.CallUnrealRPC(PlayerControllers, PlayerControllers, "KHDRPC_Call", "Map", 4);
	local DefaultLayoutPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/NewUGCWidgetLayoutBlueprint.NewUGCWidgetLayoutBlueprint_C')
	WidgetLayoutHelper.SetLayout(DefaultLayoutPath)
	UGCWidgetManagerSystem.HideWidget(self)
	UGCWidgetManagerSystem.DestroyWidget(self)
	return nil;
end
-- [Editor Generated Lua] function define End;
--- 动效初始化：面板入场缓动 + 交互反馈绑定。
--- 仅做展示层反馈：BindButton 内部用事件追加（Add）而非覆盖，不影响既有点击逻辑；
--- 面板入场只改渲染属性（缩放/透明度），不触碰任何业务数据。
function ditu:InitMotion()
	UIMotionKit.PlayPanelOpen(self, self)
	if self.Button_93 then
		UIMotionKit.BindButton(self, self.Button_93, { ExtraKey = "button_93" })
	end
	if self.Button_162 then
		UIMotionKit.BindButton(self, self.Button_162, { ExtraKey = "button_162" })
	end
	if self.Button_260 then
		UIMotionKit.BindButton(self, self.Button_260, { ExtraKey = "button_260" })
	end
	if self.Button_353 then
		UIMotionKit.BindButton(self, self.Button_353, { ExtraKey = "button_353" })
	end
	if self.Button_413 then
		UIMotionKit.BindButton(self, self.Button_413, { ExtraKey = "button_413" })
	end
	self:BindPlayAreaDecor()
end

--- 游玩区（Button_413）悬停 / 按下时，让摩天轮与木马的装饰图整体等比放大，松开复原。
--- 比例取自 UIMotionKit 的量值表，与其余区域按钮的悬停放大保持同一档；
--- 只改渲染缩放，不动布局坐标、不碰传送逻辑（点击仍走 Button_413_OnClicked）。
function ditu:BindPlayAreaDecor()
	local Button = self.Button_413
	if not Button then
		return
	end

	local Decorations = {}
	if self.Img_Ferris then
		Decorations[#Decorations + 1] = self.Img_Ferris
	end
	if self.Img_Carousel then
		Decorations[#Decorations + 1] = self.Img_Carousel
	end
	if #Decorations == 0 then
		return
	end

	local Snapshot = UIMotionKit.GetSnapshot()
	local HoverScale = (Snapshot and Snapshot.Metrics and Snapshot.Metrics.HoverScale) or 1.06

	local function ApplyScale(Scale, TokenName)
		for Index, Widget in ipairs(Decorations) do
			UIMotionKit.PlayScale(self, Widget, Scale, TokenName, "playarea_decor_" .. Index)
		end
	end

	local Hovered = false
	if Button.OnHovered and Button.OnHovered.Add then
		Button.OnHovered:Add(function()
			Hovered = true
			ApplyScale(HoverScale, "Fast")
		end, self)
	end
	if Button.OnUnhovered and Button.OnUnhovered.Add then
		Button.OnUnhovered:Add(function()
			Hovered = false
			ApplyScale(1.0, "Fast")
		end, self)
	end
	if Button.OnPressed and Button.OnPressed.Add then
		Button.OnPressed:Add(function()
			ApplyScale(HoverScale, "Instant")
		end, self)
	end
	if Button.OnReleased and Button.OnReleased.Add then
		Button.OnReleased:Add(function()
			ApplyScale(Hovered and HoverScale or 1.0, "Fast")
		end, self)
	end
end

--- 销毁时释放本界面动效句柄，避免控件销毁后 Tween 回调悬挂。
function ditu:Destruct()
    local pc = self.AtlasUnlockPC
    if pc and self.AtlasUnlockSeq == pc._AtlasUnlockSeq then pc._AtlasUnlockCallback = nil end
    self.AtlasUnlockPC = nil
	self.AtlasClosing = true
	self.AtlasView = nil
	UIMotionKit.Release(self)
end

return ditu