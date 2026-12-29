---@class OpenShop_C:UUserWidget
---@field BeiBao UImage
---@field Button_90 UButton
---@field Button_PetDex UImage
---@field Button_PetTemple UImage
---@field Button_PetWheel UImage
---@field ChanKu UImage
---@field ChenHao UButton
---@field Common_Avatar_BP Common_Avatar_BP_C
---@field DiTu UImage
---@field GKBG UImage
---@field HelpBtn UImage
---@field Image_36 UImage
---@field Image_69 UImage
---@field Image_125 UImage
---@field Image_133 UImage
---@field Image_158 UImage
---@field Image_203 UImage
---@field Image_314 UImage
---@field Image_380 UImage
---@field Image_PetDexRedDot UImage
---@field Image_PetTempleRedDot UImage
---@field Image_PetWheelRedDot UImage
---@field Image_QianDaoRedDot UImage
---@field Image_RenWuRedDot UImage
---@field Image_ShouQiRedDot UImage
---@field PaiHangBan UImage
---@field QianDao UImage
---@field RenWu UImage
---@field Shangcheng UImage
---@field ShouQiZhanKai UImage
---@field TextBlock_0 UTextBlock
---@field TextBlock_55 UTextBlock
---@field TextBlock_79 UTextBlock
---@field TextBlock_125 UTextBlock
---@field TextBlock_177 UTextBlock
---@field TextBlock_234 UTextBlock
--Edit Below--
---@class OpenShop_C:UUserWidget
---@field BeiBao UImage
---@field Button_90 UButton
---@field ChanKu UImage
---@field ChenHao UButton
---@field Common_Avatar_BP Common_Avatar_BP_C
---@field DiTu UImage
---@field Image_36 UImage
---@field Image_125 UImage
---@field Image_133 UImage
---@field Image_158 UImage
---@field PaiHangBan UImage
---@field QianDao UImage
---@field RenWu UImage
---@field Shangcheng UImage
---@field TextBlock_55 UTextBlock
---@field TextBlock_79 UTextBlock
---@field TextBlock_125 UTextBlock
local OpenShop = { bInitDoOnce = false }
local PetMenuRouter = require("Script.Common.UI.PetMenuRouter")
local CurrencyFormatter = require("Script.Common.Utils.CurrencyFormatter")
local UIUtils = require("Script.Common.UI.UIUtils") -- 【项9】仓库UI实例缓存，用于防重复打开
local UIMotionKit = require("Script.Common.UI.UIMotionKit") -- UI 动效统一入口（仅客户端生效）
local TutorialMissionTracker = require("Script.Common.Utils.TutorialMissionTracker") -- 新手引导「当前任务」常驻提示（本界面 NowMisson）
local DailyTaskRedDot = require("Script.Common.Utils.DailyTaskRedDot") -- 任务和活跃宝箱共用任务入口红点
local SignInRedDot = require("Script.Common.Utils.SignInRedDot") -- 签到可签到时，在签到入口图标右下角显示红点
local PetDexService = require("Script.Common.Service.PetDexService") -- 宠物图鉴：红点监听与客户端缓存
local AVATAR_RETRY_INTERVAL = 1.0 -- 玩家头像数据未就绪时的重试间隔（秒）
local AVATAR_MAX_ATTEMPTS = 10 -- 玩家头像初始化最大尝试次数

--- 判断 UObject 是否仍然可用；UE.IsValid 不可用时按"非 nil 即有效"处理。
---@param Object UObject|nil 待校验对象
---@return boolean valid 是否可用
local function IsMailDotObjectValid(Object)
	if not Object then
		return false
	end
	local Ok, Valid = pcall(function()
		return UE.IsValid(Object)
	end)
	if Ok then
		return Valid == true
	end
	return true
end

--- 按名称兜底解析控件：支持蓝图变量、GetWidgetFromName 与 WidgetTree.FindWidget。
---@param Owner userdata|table 宿主界面
---@param WidgetName string 控件名
---@return userdata|table|nil widget 控件
local function ResolveOpenShopWidget(Owner, WidgetName)
	if not Owner then
		return nil
	end
	local OkField, FieldWidget = pcall(function() return Owner[WidgetName] end)
	if OkField and FieldWidget then
		return FieldWidget
	end
	if Owner.GetWidgetFromName then
		local OkName, NamedWidget = pcall(function() return Owner:GetWidgetFromName(WidgetName) end)
		if OkName and NamedWidget then
			return NamedWidget
		end
	end
	if Owner.WidgetTree and Owner.WidgetTree.FindWidget then
		local OkTree, TreeWidget = pcall(function() return Owner.WidgetTree:FindWidget(WidgetName) end)
		if OkTree and TreeWidget then
			return TreeWidget
		end
	end
	return nil
end

-- System menu coordinates are relative to the existing top-right canvas anchor.
-- Column 1 is the rightmost. The textures already share the same painted frame;
-- scale the cell, the artwork and its native hit target independently of DPI.
local MENU_SIZE, MENU_RIGHT, MENU_TOP = 100, -216, 4
local MENU_DOT_SIZE, MENU_DOT_INSET = 21, 20
local MENU_ROWS = {
    {"ChanKu", "BeiBao", "HelpBtn", "DiTu", "Shangcheng", "QianDao"},
    {"PaiHangBan", "Image_36", "Image_69", "RenWu", "Button_PetTemple", "Button_PetDex"},
    {"Button_PetWheel", "Button_MenuPetPolish", "Button_MenuTitle", "Button_MenuPetEntry", "Button_23"},
}
local MENU_DOTS = {
    QianDao="Image_QianDaoRedDot", RenWu="Image_RenWuRedDot",
    Button_PetTemple="Image_PetTempleRedDot", Button_PetDex="Image_PetDexRedDot",
    Button_PetWheel="Image_PetWheelRedDot", Button_23="Image_MailUnreadDot",
}
local function PlaceMenuCell(owner, name, widget, row, col)
    local x, y = MENU_RIGHT - (col-1)*MENU_SIZE, MENU_TOP + (row-1)*MENU_SIZE
    widget.Slot:SetSize({X=MENU_SIZE,Y=MENU_SIZE})
    widget.Slot:SetPosition({X=x,Y=y})
    local dot = MENU_DOTS[name] and ResolveOpenShopWidget(owner, MENU_DOTS[name])
    if dot and dot.Slot then
        dot.Slot:SetSize({X=MENU_DOT_SIZE,Y=MENU_DOT_SIZE})
        dot.Slot:SetPosition({X=x,Y=y+MENU_SIZE-MENU_DOT_INSET})
    end
end


-- 图片只支持指针按下。复用转生按钮的原生类型接收按下、释放与点击，
-- 原图仍留在原 Canvas 槽位供引导、红点和折叠布局使用。
local function SyncMenuHits(owner)
    for _, item in pairs(owner._MenuHits or {}) do
        local icon, hit = item.icon, item.hit
        local visible = icon:GetVisibility() == ESlateVisibility.Visible
        if visible then
            hit.Slot:SetLayout(icon.Slot:GetLayout())
        elseif item.down then
            item.release()
        end
        hit:SetVisibility(visible and ESlateVisibility.Visible or ESlateVisibility.Collapsed)
    end
end

function OpenShop:SyncMenuHits()
    return SyncMenuHits(self)
end

local function BindMenuPress(owner, item)
    local function press()
        if item.down then return end
        item.down = true
        if item.action then pcall(UIMotionKit.HudTap, owner, item.icon) end
        pcall(UIMotionKit.SetMenuPressed, owner, item.icon, item.base, true)
    end
    local function release()
        if not item.down then return end
        item.down = false
        pcall(UIMotionKit.SetMenuPressed, owner, item.icon, item.base, false)
    end
    item.press, item.release = press, release
    item.hit.OnPressed:Add(press, owner)
    item.hit.OnReleased:Add(release, owner)
end

local function BindMenuImages(owner)
    if owner._MenuHits then return end
    local sample = ResolveOpenShopWidget(owner, "Button_MenuPetPolish")
    if not sample then return end
    local outer = UGCObjectUtility.GetObjectOuter(sample)
    local class = UGCObjectUtility.GetObjectClass(sample)
    if not outer or not class then return end
    owner._MenuHits = {}
    local entries = {
        {"QianDao", owner.Image_117_OnMouseButtonDownEvent},
        {"Shangcheng", owner.Shangcheng_OnMouseButtonDownEvent},
        {"Image_36", owner.Image_36_OnMouseButtonDownEvent},
        {"HelpBtn", owner.HelpBtn_OnMouseButtonDownEvent},
        {"BeiBao", owner.Image_120_OnMouseButtonDownEvent},
        {"ChanKu", owner.Image_119_OnMouseButtonDownEvent},
        {"Button_PetDex", owner.OnPetDexClicked},
        {"Button_PetTemple", owner.OnPetTempleClicked},
        {"RenWu", owner.Image_62_OnMouseButtonDownEvent},
        {"Image_69", owner.Image_69_OnMouseButtonDownEvent},
        {"DiTu", owner.Image_0_OnMouseButtonDownEvent},
        {"PaiHangBan", owner.PaiHangBan_OnMouseButtonDownEvent},
        {"Button_PetWheel", owner.OnPetWheelClicked},
        {"ShouQiZhanKai", owner.ShouQiZhanKai_OnMouseButtonDownEvent},
    }
    for _, entry in ipairs(entries) do
        local name, action = entry[1], entry[2]
        local icon = ResolveOpenShopWidget(owner, name)
        if icon and icon.Slot and action then
            local hit
            local ok, err = pcall(function()
                hit = UGCObjectUtility.NewObject(outer, class, "")
                hit:SetVisibility(ESlateVisibility.Collapsed)
                hit:SetBackgroundColor({R=1,G=1,B=1,A=0})
                hit:SetRenderScale({X=1,Y=1})
                local slot = icon:GetParent():AddChildToCanvas(hit)
                slot:SetLayout(icon.Slot:GetLayout())
                slot:SetZOrder(icon.Slot:GetZOrder()+1)
                local item = {hit=hit, icon=icon, base=1, action=action}
                BindMenuPress(owner, item)
                item.click = function()
                    if owner == _G._OpenShopWidget and icon:GetVisibility() == ESlateVisibility.Visible
                        and icon:GetIsEnabled() then item.action(owner) end
                end
                hit.OnClicked:Add(item.click, owner)
                -- 已由透明 UButton 接管点击后解绑底层 Image 的 OnMouseButtonDownEvent，避免按下+抬手双触发
                if icon.OnMouseButtonDownEvent and icon.OnMouseButtonDownEvent.Unbind then
                    pcall(function() icon.OnMouseButtonDownEvent:Unbind() end)
                end
                hit:SetVisibility(icon:GetVisibility())
                owner._MenuHits[name] = item
            end)
            if not ok then
                if hit then pcall(function() hit:RemoveFromParent() end) end
                ugcprint("[OpenShop] 原生按钮创建失败，保留原图片入口 "..name.." "..tostring(err))
            end
        end
    end
end

-- 原生按钮在按下时已经反馈，只有未绑定的旧图片入口需要在此补播。
-- 不用计时器保存开页函数或指针事件；即使动效、控件查询失败也不能拦住导航。
local function PlayEntryFeedback(owner, name)
	if name ~= "DiTu" and owner._atlasRequest then owner._atlasRequest.open = false end
	if owner._MenuHits and owner._MenuHits[name] then return end
	if owner ~= _G._OpenShopWidget then return end
	pcall(function()
		local icon = ResolveOpenShopWidget(owner, name)
		if icon then UIMotionKit.HudTap(owner, icon) end
	end)
end

--- 图鉴、轮盘、圣殿在蓝图中都是 Image，不能读取 OnClicked。
---@param Owner table OpenShop 实例
---@param WidgetName string 控件名
---@param BoundFlag string 防重复标记字段名
---@param Handler function 回调函数
local function BindEntryClickByName(Owner, WidgetName, BoundFlag, Handler)
	if Owner[BoundFlag] then
		return
	end
	local w = ResolveOpenShopWidget(Owner, WidgetName)
	if not w then
		return
	end
	-- 先按控件绑定属性区分 UButton 与 UImage，避免直接访问 Image.GetClass/OnClicked 触发 C++ LuaExtend_GetProp 错误日志
	if w.OnMouseButtonDownEvent then
		Owner[BoundFlag] = pcall(function() w.OnMouseButtonDownEvent:Bind(Handler, Owner) end)
	elseif w.OnClicked then
		Owner[BoundFlag] = pcall(function() w.OnClicked:Add(Handler, Owner) end)
	end
end
--- 安全隐藏区按钮（入口按钮/停止按钮/打工按钮），避免这些视口按钮盖住OpenShop。
--- 遵循PetChoice1隐藏入口按钮的既有模式（SetVisibility降级HideWidget）。
---@param Widget UUserWidget|nil 待隐藏的按钮控件
---@param WidgetName string 按钮名称（仅日志用）
---@return boolean 是否成功隐藏
local function HideAreaButton(Widget, WidgetName)
    --[[ output log disabled ]]
    local TargetName = tostring(WidgetName or "UnknownWidget") -- 待隐藏区域按钮的日志名称。
    --[[ output log disabled ]]
    if not Widget then
        --[[ output log disabled ]]
        ugcprint("【OpenShop+HideAreaButton】=== [隐藏区域按钮]完毕：失败-Widget为空 ===")
        return false
    else
        --[[ output log disabled ]]
    end
    local bOk, ErrorMessage = pcall(function() -- 区域按钮隐藏操作结果与错误信息。
        if Widget.SetVisibility then
            --[[ output log disabled ]]
            Widget:SetVisibility(ESlateVisibility.Collapsed)
        else
            --[[ output log disabled ]]
            UGCWidgetManagerSystem.HideWidget(Widget)
        end
    end)
    ugcprint("【OpenShop+HideAreaButton】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    else
        ugcprint("【OpenShop+HideAreaButton】错误: " .. tostring(ErrorMessage))
        ugcprint("【OpenShop+HideAreaButton】=== [隐藏区域按钮]完毕：失败 ===")
    end
    return bOk
end
--- 安全恢复区按钮显示（入口按钮/停止按钮/打工按钮），在OpenShop销毁时恢复。
--- 遵循AN_TZ恢复入口按钮的既有模式（SetVisibility降级ShowWidget）。
---@param Widget UUserWidget|nil 待恢复的按钮控件
---@param WidgetName string 按钮名称（仅日志用）
---@return boolean 是否成功恢复
local function ShowAreaButton(Widget, WidgetName)
    --[[ output log disabled ]]
    local TargetName = tostring(WidgetName or "UnknownWidget") -- 待恢复区域按钮的日志名称。
    --[[ output log disabled ]]
    if not Widget then
        --[[ output log disabled ]]
        ugcprint("【OpenShop+ShowAreaButton】=== [恢复区域按钮]完毕：失败-Widget为空 ===")
        return false
    else
        --[[ output log disabled ]]
    end
    local bOk, ErrorMessage = pcall(function() -- 区域按钮恢复操作结果与错误信息。
        if Widget.SetVisibility then
            --[[ output log disabled ]]
            Widget:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
        else
            --[[ output log disabled ]]
            UGCWidgetManagerSystem.ShowWidget(Widget)
        end
    end)
    ugcprint("【OpenShop+ShowAreaButton】数据: bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
    if bOk then
        --[[ output log disabled ]]
        --[[ output log disabled ]]
    else
        ugcprint("【OpenShop+ShowAreaButton】错误: " .. tostring(ErrorMessage))
        ugcprint("【OpenShop+ShowAreaButton】=== [恢复区域按钮]完毕：失败 ===")
    end
    return bOk
end
--- 初始化本地玩家头像控件，仅在客户端 UI 中读取本地玩家状态。
--- @param AttemptIndex number 当前尝试次数
--- @return boolean 是否成功初始化头像
function OpenShop:InitLocalAvatar(AttemptIndex)
	--[[ output log disabled ]]
	local CurrentAttempt = tonumber(AttemptIndex) or 1 -- 当前头像初始化尝试次数。
	local HasAuthority = "不可用" -- 当前 UI 对象的 Authority 状态，用于日志追踪。
	if self and self.HasAuthority then
		HasAuthority = self:HasAuthority()
		--[[ output log disabled ]]
	else
		--[[ output log disabled ]]
	end
	--[[ output log disabled ]]
	local PlayerController = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器，用于获取本地玩家状态。
	--[[ output log disabled ]]
	if not PlayerController then
		--[[ output log disabled ]]
		ugcprint("【OpenShop+InitLocalAvatar】=== 初始化本地玩家头像完毕：失败，PlayerController 不可用 ===")
		return false
	end
	local PlayerState = UGCGameSystem.GetPlayerStateByPlayerController(PlayerController) -- 本地玩家状态，提供头像展示数据。
	--[[ output log disabled ]]
	if not PlayerState then
		--[[ output log disabled ]]
		ugcprint("【OpenShop+InitLocalAvatar】=== 初始化本地玩家头像完毕：失败，PlayerState 不可用 ===")
		return false
	elseif not self.Common_Avatar_BP then
		--[[ output log disabled ]]
		ugcprint("【OpenShop+InitLocalAvatar】=== 初始化本地玩家头像完毕：失败，Common_Avatar_BP 不可用 ===")
		return false
	else
		--[[ output log disabled ]]
	end
	local PlayerKey = UGCGameSystem.GetPlayerKeyByPlayerController(PlayerController) -- 本地玩家 PlayerKey，用于换取头像控件要求的 UID。
	--[[ output log disabled ]]
	if tonumber(PlayerKey) == nil or tonumber(PlayerKey) <= 0 then
		--[[ output log disabled ]]
		PlayerKey = PlayerState.PlayerKey or 0
	else
		--[[ output log disabled ]]
	end
	local UID = 0 -- 本地玩家平台 UID，默认保持无效值，仅在 PlayerKey 有效且接口调用成功时更新。
	if tonumber(PlayerKey) ~= nil and tonumber(PlayerKey) > 0 then
		--[[ output log disabled ]]
		local bUIDSuccess, UIDResult = pcall(function() -- UID接口调用是否成功及其返回结果，用于保护Lua绑定层异常。
			return UGCGameSystem.GetUIDByPlayerKey(PlayerKey)
		end)
		--[[ output log disabled ]]
		if bUIDSuccess then
			--[[ output log disabled ]]
			UID = UIDResult or 0
		else
			ugcprint("【OpenShop+InitLocalAvatar】分支: UID接口调用失败")
			ugcprint("【OpenShop+InitLocalAvatar】错误: " .. tostring(UIDResult))
		end
	else
		--[[ output log disabled ]]
	end
	local IconURL = PlayerState.IconURL or "" -- 玩家平台头像 URL，传入头像控件。
	local Gender = PlayerState.PlatformGender or 0 -- 玩家平台性别，传入头像控件。
	local FrameLevel = PlayerState.SegmentLevel or 0 -- 玩家段位等级，传入头像控件。
	local PlayerLevel = PlayerState.PlayerLevel or 0 -- 玩家等级，传入头像控件。
	local bPlatformAvatarReady = true -- 平台头像数据是否完整，用于决定初始化后是否继续重试。
	--[[ output log disabled ]]
	if tonumber(UID) == nil or tonumber(UID) <= 0 then
		bPlatformAvatarReady = false
		--[[ output log disabled ]]
	elseif tostring(IconURL) == "" then
		bPlatformAvatarReady = false
		--[[ output log disabled ]]
	else
		--[[ output log disabled ]]
	end
	local bInitSuccess, ErrorMessage = pcall(function() -- 头像控件初始化结果与失败原因，用于保护 UI 调用。
		self.Common_Avatar_BP:InitView(1, UID, IconURL, Gender, FrameLevel, PlayerLevel, true, true)
	end)
	ugcprint("【OpenShop+InitLocalAvatar】数据: bInitSuccess=" .. tostring(bInitSuccess) .. ", bPlatformAvatarReady=" .. tostring(bPlatformAvatarReady) .. ", ErrorMessage=" .. tostring(ErrorMessage))
	if bInitSuccess and bPlatformAvatarReady then
		--[[ output log disabled ]]
		--[[ output log disabled ]]
		return true
	elseif bInitSuccess then
		--[[ output log disabled ]]
		--[[ output log disabled ]]
		return false
	else
		ugcprint("【OpenShop+InitLocalAvatar】分支: Common_Avatar_BP.InitView 调用失败")
		ugcprint("【OpenShop+InitLocalAvatar】错误: " .. tostring(ErrorMessage))
		ugcprint("【OpenShop+InitLocalAvatar】=== 初始化本地玩家头像完毕：失败，InitView 调用异常 ===")
		return false
	end
end
--- 按固定间隔继续尝试初始化头像，成功或达到最大次数后停止。
--- @return nil 无返回值
function OpenShop:ScheduleAvatarInitRetry()
	--[[ output log disabled ]]
	local CurrentAttempt = tonumber(self._AvatarInitAttempt) or 0 -- 已执行的头像初始化尝试次数。
	--[[ output log disabled ]]
	if CurrentAttempt >= AVATAR_MAX_ATTEMPTS then
		--[[ output log disabled ]]
		--[[ output log disabled ]]
	elseif self._AvatarInitRetryTimer then
		--[[ output log disabled ]]
		--[[ output log disabled ]]
	else
		--[[ output log disabled ]]
		self._AvatarInitRetryTimer = UGCGameSystem.SetTimer(self, function()
			--[[ output log disabled ]]
			self._AvatarInitRetryTimer = nil -- 当前头像重试回调已触发，清空定时器句柄。
			self._AvatarInitAttempt = (tonumber(self._AvatarInitAttempt) or 0) + 1 -- 当前头像初始化尝试次数。
			local RetrySuccess = self:InitLocalAvatar(self._AvatarInitAttempt) -- 本次头像初始化是否成功。
			--[[ output log disabled ]]
			if RetrySuccess then
				--[[ output log disabled ]]
				--[[ output log disabled ]]
			elseif self._AvatarInitAttempt < AVATAR_MAX_ATTEMPTS then
				--[[ output log disabled ]]
				self:ScheduleAvatarInitRetry()
				--[[ output log disabled ]]
			else
				--[[ output log disabled ]]
				ugcprint("【OpenShop+ScheduleAvatarInitRetry】=== 执行头像初始化重试回调完毕：最终失败 ===")
			end
		end, AVATAR_RETRY_INTERVAL, false) -- 下一次头像初始化重试定时器句柄。
		--[[ output log disabled ]]
		--[[ output log disabled ]]
	end
end
--- 初始化 OpenShop 界面，并在头像平台数据未就绪时执行有上限的延迟重试。
--- @return nil 无返回值
-- 词条、称号和转生各自绑定一个入口。
local function BindPetMenu(owner, name, fn, animate)
	local w = ResolveOpenShopWidget(owner, name)
	if not w or not w.OnClicked then return end
	local bindings = owner._PetMenuBindings
	if bindings[name] then return end
	local ok = pcall(function() w.OnClicked:Add(fn, owner) end)
	if ok then
		bindings[name] = {button = w, fn = fn}
		if animate then
            pcall(UIMotionKit.BindHudButton, owner, w)
            local art = ResolveOpenShopWidget(owner, (name:gsub("^Button_", "Image_")))
            if art then
                local item = {hit=w, icon=art, base=1}
                bindings[name].pressItem = item
                pcall(BindMenuPress, owner, item)
            end
        end
	end
end

function OpenShop:OnMenuPetEntry()
	if self._atlasRequest then self._atlasRequest.open = false end
	return PetMenuRouter.Open(self, "entry", ResolveOpenShopWidget(self, "Button_MenuPetEntry"))
end

function OpenShop:OnMenuTitle()
	if self._atlasRequest then self._atlasRequest.open = false end
	return PetMenuRouter.Open(self, "title", ResolveOpenShopWidget(self, "Button_MenuTitle"))
end

function OpenShop:OnMenuPetReborn()
	if self._atlasRequest then self._atlasRequest.open = false end
	-- 沿用已注册的按钮变量名，图标和页面均为转生。
	return PetMenuRouter.Open(self, "reborn", ResolveOpenShopWidget(self, "Button_MenuPetPolish"))
end

-- 天赋跟随第二排折叠，收起时由折叠按钮汇总红点。
-- 复制既有红点画刷，在相同 Canvas 上创建独立 Image；不移走其它入口的控件。
local function CreateMenuDot(owner, name)
	local icon = ResolveOpenShopWidget(owner, name)
	local sample = ResolveOpenShopWidget(owner, "Image_PetTempleRedDot")
	if not icon or not icon.Slot or not sample or not sample.Brush then return nil end
	local canvas = icon:GetParent()
	if not canvas or not canvas.AddChildToCanvas then return nil end
	local outer = UGCObjectUtility.GetObjectOuter(sample)
	local imageClass = UGCObjectUtility.GetObjectClass(sample)
	if not outer or not imageClass then return nil end
	local dot = UGCObjectUtility.NewObject(outer, imageClass, "")
	if not dot then return nil end
	dot:SetVisibility(ESlateVisibility.Collapsed)
	dot:SetBrush(sample.Brush)
	local ok = pcall(function()
		local pos, size = icon.Slot:GetPosition(), icon.Slot:GetSize()
		local slot = canvas:AddChildToCanvas(dot)
		slot:SetLayout(icon.Slot:GetLayout())
		slot:SetSize({X = MENU_DOT_SIZE, Y = MENU_DOT_SIZE})
		-- 与签到/圣殿相同的右上锚点、(1,0) 对齐和右下角偏移。
		slot:SetPosition({X = pos.X, Y = pos.Y + size.Y - MENU_DOT_INSET})
		slot:SetZOrder(icon.Slot:GetZOrder() + 1)
	end)
	if ok then return dot end
	pcall(function() dot:RemoveFromParent() end)
end

local function SetTalentDotBalance(state, gold)
	state.gold = gold
	local wanted = type(gold) == "number" and gold < math.huge
		and state.price ~= nil and gold >= state.price
	if state.wanted ~= wanted then
		state.wanted = wanted
		state.owner:RefreshCollapseToggleRedDot()
	end
	local show = wanted and state.owner.bMenuExpanded ~= false
	if state.show ~= show then
		local ok = pcall(function()
			state.dot:SetVisibility(show and ESlateVisibility.HitTestInvisible or ESlateVisibility.Collapsed)
		end)
		if ok then state.show = show end
	end
end

local function ReleaseTalentWatch(state)
	local old, handles = state.pawn, state.handles
	state.pawn, state.price, state.handles = nil, nil, {}
	for name, handle in pairs(handles) do
		pcall(UGCAttributeSystem.RemoveGameAttributeChangedDelegate, old, name, handle)
	end
end

-- 金币变化只比较已缓存的最低价；仅换角色或天赋值同步才读八项属性。
local function WatchTalentPawn(state, pawn, gold)
	ReleaseTalentWatch(state)
	if pawn and IsMailDotObjectValid(pawn) then
		state.pawn = pawn
		local handles = state.handles
		local function changed(source, name, value)
			if handles ~= state.handles or source ~= state.pawn then return end
			if name == "Gold" then
				SetTalentDotBalance(state, value)
			else
				local ok, price = pcall(state.rules.GetCheapestUpgrade, pawn)
				state.price = ok and price or nil
				SetTalentDotBalance(state, state.gold)
			end
		end
		for _, name in ipairs(state.keys) do
			local ok, handle = pcall(UGCAttributeSystem.AddGameAttributeChangedDelegate, pawn, name, changed)
			if ok and handle then handles[name] = handle end
		end
		local ok, price = pcall(state.rules.GetCheapestUpgrade, pawn)
		state.price = ok and price or nil
	end
	SetTalentDotBalance(state, gold)
end

function OpenShop:UnbindTalentRedDot()
	local state = self._talentBadge
	if not state then return end
	self._talentBadge = nil
	ReleaseTalentWatch(state)
	pcall(function() state.dot:RemoveFromParent() end)
end

function OpenShop:BindTalentRedDot()
	self:UnbindTalentRedDot()
	local ok, rules = pcall(require, "Script.Blueprint.Prefabs.UI.TianFu.TianFu")
	if not ok or not rules or not rules.GetUpgradeAttributes then return end
	local created, dot = pcall(CreateMenuDot, self, "Image_36")
	if not created or not dot then
		ugcprint("【OpenShop】天赋红点未能创建，不影响主界面点击")
		return
	end
	local keys = rules.GetUpgradeAttributes()
	keys[#keys + 1] = "Gold"
	local state = {owner = self, dot = dot, keys = keys, rules = rules, handles = {}}
	self._talentBadge = state
	-- Pawn 可能晚于 HUD，金币现有绑定会在就绪时接入。
	local ready = pcall(function()
		local pc = UGCGameSystem.GetLocalPlayerController()
		local pawn = pc and UGCGameSystem.GetPlayerPawnByPlayerController(pc) or nil
		local gold = pawn and UGCAttributeSystem.GetGameAttributeValue(pawn, "Gold") or 0
		WatchTalentPawn(state, pawn, gold)
	end)
	if not ready then ReleaseTalentWatch(state) end
end

-- 末排根据可见入口重新排布，角标位置跟随实际槽位。
local function UpdateMenuDot(self, name, wanted)
	local dots = self._systemDots
	if not dots then return end
	local icon = ResolveOpenShopWidget(self, name)
	local dot = dots[name]
	local show = wanted and self.bMenuExpanded ~= false and icon and icon:GetVisibility() == ESlateVisibility.Visible
	if show then
		if not dot then
			dot = CreateMenuDot(self, name)
			if not dot then return end
			dots[name] = dot
		end
		local pos, size = icon.Slot:GetPosition(), icon.Slot:GetSize()
		dot.Slot:SetPosition({X=pos.X, Y=pos.Y + size.Y - MENU_DOT_INSET})
	end
	if dot then dot:SetVisibility(show and ESlateVisibility.HitTestInvisible or ESlateVisibility.Collapsed) end
end

function OpenShop:RefreshSystemDots()
	if not self._systemDots then return end
	local ok, unread = pcall(function()
		return require("Script.Common.Utils.TitleSystem").HasUnread(UGCGameSystem.GetLocalPlayerController())
	end)
	if ok then self._titleRedDotWantShow = unread == true end
	pcall(UpdateMenuDot, self, "Button_MenuPetEntry", self._entryRedDotWantShow)
	pcall(UpdateMenuDot, self, "Button_MenuTitle", self._titleRedDotWantShow)
	pcall(UpdateMenuDot, self, "Button_MenuPetPolish", self._rebornRedDotWantShow)
	self:RefreshCollapseToggleRedDot()
end

local function RequestAtlas(owner, open)
	if _G._OpenShopWidget ~= owner or not UGCObjectUtility.IsObjectValid(owner) then return end
	local pc = STExtraGameplayStatics.GetFirstPlayerController(owner)
	if not pc or not UGCObjectUtility.IsObjectValid(pc) then return end
	local page = owner._atlasPage
	if page and UGCObjectUtility.IsObjectValid(page) and not page.AtlasClosing and page:IsInViewport() then return end
	owner._atlasPage = nil

	-- 预载与点击共用请求，超时后允许下一次点击重试。
	local now = UGCGameSystem.GetTimeSeconds(pc)
	local pending = owner._atlasRequest
	if pending and pending.pc == pc and now - pending.started < 15 then
		if open then pending.open = true end
		return
	end
	local request = {pc = pc, started = now, open = open}
	owner._atlasRequest = request
	local function loaded(cls)
		if _G._OpenShopWidget ~= owner or not UGCObjectUtility.IsObjectValid(owner)
			or owner._atlasRequest ~= request then return end
		owner._atlasRequest = nil
		if not cls then ugcprint("[OpenShop] 地图类加载失败") return end
		owner._atlasClass = cls
		if not request.open or not UGCObjectUtility.IsObjectValid(pc)
			or STExtraGameplayStatics.GetFirstPlayerController(owner) ~= pc then return end
		local widget = UserWidget.NewWidgetObjectBP(pc, cls)
		if widget then
			widget:AddToViewport(1000)
			owner._atlasPage = widget
		end
	end
	local cached = owner._atlasClass
	if cached and UGCObjectUtility.IsObjectValid(cached) then loaded(cached) return end
	local path = UGCGameSystem.GetUGCResourcesFullPath("Asset/UI/ditu.ditu_C")
	local ok, err = pcall(function() UGCObjectUtility.AsyncLoadClass(path, loaded, nil) end)
	if not ok and owner._atlasRequest == request then
		ugcprint("[OpenShop] 地图异步加载异常 "..tostring(err))
		if open then loaded(UE.LoadClass(path)) else owner._atlasRequest = nil end
	end
end

function OpenShop:Construct()
	self._systemDots = {}
	_G._OpenShopWidget = self
	-- 主界面就绪时立即确保默认原生 HUD 布局为 NewUGCWidgetLayoutBlueprint（避免被初始模板覆盖），并做一次 1s 复核。
	pcall(function()
		local guardOk, FullScreenHudGuard = pcall(require, "Script.Common.UI.FullScreenHudGuard")
		local helperOk, WidgetLayoutHelper = pcall(require, "Script.Common.Utils.WidgetLayoutHelper")
		if not (helperOk and WidgetLayoutHelper and WidgetLayoutHelper.EnsureDefaultLayout) then
			return
		end
		if not (guardOk and FullScreenHudGuard and FullScreenHudGuard.IsActive and FullScreenHudGuard.IsActive()) then
			WidgetLayoutHelper.EnsureDefaultLayout("OpenShop:Construct")
		end
		if UGCGameSystem and UGCGameSystem.SetTimer then
			UGCGameSystem.SetTimer(self, function()
				if type(_G) ~= "table" or rawget(_G, "_OpenShopWidget") ~= self then
					return
				end
				if UGCObjectUtility and UGCObjectUtility.IsObjectValid and not UGCObjectUtility.IsObjectValid(self) then
					return
				end
				if guardOk and FullScreenHudGuard and FullScreenHudGuard.IsActive and FullScreenHudGuard.IsActive() then
					return
				end
				WidgetLayoutHelper.EnsureDefaultLayout("OpenShop:ConstructVerify")
			end, 1.0, false)
		end
	end)
	self:InitMotion()
	--[[ output log disabled ]]
	self._AvatarInitAttempt = 1 -- 当前头像初始化尝试次数，从首次立即尝试开始计数。
	local AvatarInitSuccess = self:InitLocalAvatar(self._AvatarInitAttempt) -- 首次头像初始化结果。
	--[[ output log disabled ]]
	if AvatarInitSuccess then
		--[[ output log disabled ]]
	else
		--[[ output log disabled ]]
		self:ScheduleAvatarInitRetry()
	end
	self._PetMenuBindings = self._PetMenuBindings or {}
	self:UniformEntryButtonSizes()
	local oldEntry = ResolveOpenShopWidget(self, "ChenHao")
	if oldEntry then oldEntry:SetVisibility(ESlateVisibility.Collapsed) end
	BindPetMenu(self, "Button_MenuPetEntry", self.OnMenuPetEntry, true)
	BindPetMenu(self, "Button_MenuTitle", self.OnMenuTitle, true)
	BindPetMenu(self, "Button_MenuPetPolish", self.OnMenuPetReborn, true)
	if self.Button_23 and self.Button_23.OnClicked then
		pcall(UIMotionKit.BindHudButton, self, self.Button_23)
		self.Button_23.OnClicked:Remove(self.Button_23_OnClicked, self)
		self.Button_23.OnClicked:Add(self.Button_23_OnClicked, self);
	end
	BindEntryClickByName(self, "Button_PetWheel", "_petWheelBound", self.OnPetWheelClicked)
	BindEntryClickByName(self, "Button_PetTemple", "_petTempleBound", self.OnPetTempleClicked)
	local PlayerController = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器，用于缓存并隐藏区按钮。
	--[[ output log disabled ]]
	if PlayerController then
		--[[ output log disabled ]]
		-- 隐藏所有区按钮，防止盖住OpenShop
		self._SavedEntryBtn = PlayerController.CurrentAreaEntryButtonWidget
		self._SavedStopBtn = PlayerController.CurrentAreaStopButtonWidget
		self._SavedWorkBtn = PlayerController.CurrentWorkingAreaBtn
		-- ugcprint(string.format("【OpenShop+Construct】缓存区按钮: EntryBtn=%s, StopBtn=%s, WorkBtn=%s",
		-- 	tostring(self._SavedEntryBtn), tostring(self._SavedStopBtn), tostring(self._SavedWorkBtn)))
		HideAreaButton(self._SavedEntryBtn, "EntryBtn")
		HideAreaButton(self._SavedStopBtn, "StopBtn")
		HideAreaButton(self._SavedWorkBtn, "WorkBtn")
	else
		--[[ output log disabled ]]
	end
	self:LuaInit();
	self:BindCollapseToggle(); -- 收起/展开按钮绑定（默认展开）
	self:PlayEntryEntrance();
	-- 登记为主界面「当前任务」提示宿主：新手引导未完成时，文字常驻在 NowMisson 上；
	-- 本界面晚于引导创建时会由 Register 立即补显示，已跳过/完成则保持收起。
	TutorialMissionTracker.Register(self)
	-- 同步服务端任务快照及转生资格。
	DailyTaskRedDot.Register(self)
	-- 签到红点：签到活动今日可签时，主界面签到入口图标右下角常驻提示，判定口径与签到界面 Tab 红点一致。
	SignInRedDot.Register(self)
	-- 邮件红点：Button_23（邮箱入口）右下角常驻提示，按官方真实可领取集合判定：
	-- 先订阅 OnMailListUpdateDelegate，再读 GetClaimableMailIDs 初值（未读/已读有附件且未过期才显示），不做轮询。
	self:BindMailRedDot()
	self:BindPetWheelRedDot()
	self:BindPetTempleRedDot()
	self:BindTalentRedDot()
	self:BindPetDexEntry()
    local ok, err = pcall(BindMenuImages, self)
    if not ok then ugcprint("[OpenShop] 无法绑定原生按钮 "..tostring(err)) end
	self:RefreshSystemDots()
	-- 错开商城预载，只加载地图类，点击时才创建页面。
	UGCGameSystem.SetTimer(self, function() RequestAtlas(self, false) end, 1.5, false)
	-- 入场结束后异步预载商城。提前点击时复用同一请求，不自动打开界面。
	UGCGameSystem.SetTimer(self, function()
		if _G._OpenShopWidget ~= self or not UGCObjectUtility.IsObjectValid(self) then return end
		local pc = STExtraGameplayStatics.GetFirstPlayerController(self)
		if pc then require("Script.Common.ShopController").LoadPage(pc) end
	end, 3, false)
end
-- function OpenShop:Tick(MyGeometry, InDeltaTime)
-- end
--- 主界面右侧功能入口错峰入场：淡入 + 上移，逐项递增延迟。
--- 根因：本界面此前完全未接动效，是 PIE 中"看不到 UI 动效"的直接原因。
--- @return nil 无返回值
function OpenShop:PlayEntryEntrance()
    local Entries = {}
    for _, row in ipairs(MENU_ROWS) do
        for _, name in ipairs(row) do
            local w = ResolveOpenShopWidget(self, name)
            if w then Entries[#Entries + 1] = w end
        end
    end
	local Count = UIMotionKit.PlayListStagger(self, Entries)
	ugcprint("【OpenShop+PlayEntryEntrance】数据: 入场项数=" .. tostring(Count))
end
--- 统一主界面右侧入口按钮的视觉尺寸（修正大小不一）。
--- 新版入口槽位已统一为 100×100，不再覆盖 RenderScale。
---@return number 成功统一尺寸的按钮数
function OpenShop:UniformEntryButtonSizes()
    local count = 0
    for row, names in ipairs(MENU_ROWS) do
        for col, name in ipairs(names) do
            local widget = ResolveOpenShopWidget(self, name)
            if widget and widget.Slot then
                PlaceMenuCell(self, name, widget, row, col)
                widget:SetRenderScale({X=1,Y=1})
                widget:SetRenderTranslation({X=0,Y=0})
                if widget.SetRenderTransformPivot then widget:SetRenderTransformPivot({X=.5,Y=.5}) end
                count = count + 1
            end
        end
    end
    return count
end
--- 销毁 OpenShop 界面，并清理头像重试定时器及恢复区按钮。
function OpenShop:Destruct()
	self._atlasRequest, self._atlasClass, self._atlasPage = nil, nil, nil
    for _, item in pairs(self._MenuHits or {}) do
        item.release()
        item.hit.OnPressed:Remove(item.press, self)
        item.hit.OnReleased:Remove(item.release, self)
        item.hit.OnClicked:Remove(item.click, self)
        item.hit:RemoveFromParent()
    end
    self._MenuHits = nil
	for _, dot in pairs(self._systemDots or {}) do
		pcall(function() dot:RemoveFromParent() end)
	end
	self._systemDots, self._titleRedDotWantShow, self._rebornRedDotWantShow = nil, nil, nil
	self._entryRedDotWantShow,self._entryHintCost,self._entryLastGold=nil,nil,nil
	pcall(UIMotionKit.RemoveHudRing, self)
	if _G._OpenShopWidget == self then
		_G._OpenShopWidget = nil
	end
	PetMenuRouter.OwnerRemoved(self)
	for _, binding in pairs(self._PetMenuBindings or {}) do
		local item = binding.pressItem
        if item then
            item.release()
            item.hit.OnPressed:Remove(item.press, self)
            item.hit.OnReleased:Remove(item.release, self)
        end
        pcall(function() binding.button.OnClicked:Remove(binding.fn, self) end)
	end
	self._PetMenuBindings = nil
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	if self._AvatarInitRetryTimer then
		--[[ output log disabled ]]
		UGCGameSystem.ClearTimer(self, self._AvatarInitRetryTimer)
		self._AvatarInitRetryTimer = nil -- 头像初始化重试定时器句柄，销毁时清空以避免 UI 销毁后回调。
		--[[ output log disabled ]]
	else
		--[[ output log disabled ]]
	end
	self._AvatarInitAttempt = nil -- UI 销毁时清空头像初始化尝试次数。
	--[[ output log disabled ]]
	-- 恢复之前隐藏的区按钮
	local PlayerController = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器，用于恢复先前隐藏的区按钮。
	--[[ output log disabled ]]
	if PlayerController then
		--[[ output log disabled ]]
		-- 从缓存恢复入口/停止按钮（仅当PlayerController缓存仍指向同一实例时恢复）
		if self._SavedEntryBtn and PlayerController.CurrentAreaEntryButtonWidget == self._SavedEntryBtn then
			--[[ output log disabled ]]
			ShowAreaButton(self._SavedEntryBtn, "EntryBtn")
		else
			--[[ output log disabled ]]
		end
		if self._SavedStopBtn and PlayerController.CurrentAreaStopButtonWidget == self._SavedStopBtn then
			--[[ output log disabled ]]
			ShowAreaButton(self._SavedStopBtn, "StopBtn")
		else
			--[[ output log disabled ]]
		end
		if self._SavedWorkBtn and PlayerController.CurrentWorkingAreaBtn == self._SavedWorkBtn then
			--[[ output log disabled ]]
			ShowAreaButton(self._SavedWorkBtn, "WorkBtn")
		else
			--[[ output log disabled ]]
		end
	else
		--[[ output log disabled ]]
	end
	self._SavedEntryBtn = nil
	self._SavedStopBtn = nil
	self._SavedWorkBtn = nil
	TutorialMissionTracker.Unregister(self) -- 注销引导提示宿主，避免句柄指向已销毁界面
	DailyTaskRedDot.Unregister(self) -- 解绑任务红点属性委托与重试定时器
	SignInRedDot.Unregister(self) -- 解绑签到红点委托与定时器
	self:UnbindMailRedDot() -- 解绑邮件红点委托，避免官方组件回调已销毁的界面
	if self.Button_23 and self.Button_23.OnClicked then
		pcall(function() self.Button_23.OnClicked:Remove(self.Button_23_OnClicked, self) end)
	end
	self:UnbindPetWheelRedDot() -- 解绑宠物轮盘红点监听
	self:UnbindPetTempleRedDot()
	self:UnbindTalentRedDot() -- 解绑神宠圣殿红点监听
	self:UnbindPetDexEntry() -- 解绑图鉴红点监听
	self._petWheelBound = false
	self._petTempleBound = false
	self._CollapseToggle = nil
	self._mailRedDotWantShow = nil
	self._renWuRedDotWantShow = nil
	self._petTempleRedDotWantShow = nil
	self._petDexRedDotWantShow = nil
	self._petWheelRedDotWantShow = nil
	self._RenWuRedDotVisibility = nil
	UIMotionKit.Release(self) -- 释放本界面动效句柄，避免控件销毁后回调悬挂
	--[[ output log disabled ]]
end

--- 刷新折叠开关按钮（ShouQiZhanKai）的汇总红点（Image_ShouQiRedDot）：
--- 仅当菜单处于折叠态且折叠区内任一入口（天赋/任务/称号/转生/神殿/图鉴/抽奖）存在红点时亮起，展开或全部无红点时熄灭。
function OpenShop:RefreshCollapseToggleRedDot()
	local dot = ResolveOpenShopWidget(self, "Image_ShouQiRedDot")
	if not dot or not IsMailDotObjectValid(dot) then
		return
	end
	local hasAny = (self._talentBadge and self._talentBadge.wanted == true)
		or (self._renWuRedDotWantShow == true)
		or (self._titleRedDotWantShow == true)
		or (self._entryRedDotWantShow == true)
		or (self._rebornRedDotWantShow == true)
		or (self._petTempleRedDotWantShow == true)
		or (self._petDexRedDotWantShow == true)
		or (self._petWheelRedDotWantShow == true)
		or (self._mailRedDotWantShow == true)
	local show = (self.bMenuExpanded == false) and hasAny
	pcall(function()
		dot:SetVisibility(show and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed)
	end)
end

-- 末排复用原本的右上锚点及右对齐槽，将抽奖放在仓库、排行同一列。
-- 子图标与文字随按钮一起动。抽奖红点是单独的 Canvas 槽，按按钮右下角同步。
function OpenShop:AlignLastMenuRow()
    if self.bMenuExpanded == false then return end
    local col = 1
    for _, name in ipairs(MENU_ROWS[3]) do
        local widget = ResolveOpenShopWidget(self, name)
        if widget and widget.Slot then
            local vis = widget:GetVisibility()
            if vis ~= ESlateVisibility.Collapsed and vis ~= ESlateVisibility.Hidden then
                PlaceMenuCell(self, name, widget, 3, col)
                col = col + 1
            end
        end
    end
end

--- 主界面右侧面板收起/展开：控制第 2、3 排入口（含神殿/图鉴/抽奖）与可折叠底框 GKBG 的可见性，
--- 同时联动隐藏或重刷对应独立红点及折叠按钮汇总红点。
---@param bExpanded boolean 是否展开
function OpenShop:SetMenuExpanded(bExpanded)
	self.bMenuExpanded = bExpanded and true or false
	local Visibility = self.bMenuExpanded and ESlateVisibility.Visible or ESlateVisibility.Collapsed
	local WidgetNames = {
		"Image_69", "Image_36", "RenWu", "PaiHangBan",
		"Button_PetTemple", "Button_PetDex", "Button_PetWheel",
		"Button_MenuPetEntry", "Button_MenuTitle", "Button_MenuPetPolish",
		"Button_23", "GKBG",
	}
	for _, WidgetName in ipairs(WidgetNames) do
		local Widget = ResolveOpenShopWidget(self, WidgetName)
		if Widget then
			local OkSet = pcall(function() Widget:SetVisibility(Visibility) end)
			if not OkSet then
				ugcprint("【OpenShop+SetMenuExpanded】设置可见性失败: " .. WidgetName)
			end
		end
	end
	if self.bMenuExpanded then pcall(self.AlignLastMenuRow, self) end
	local RedDot = ResolveOpenShopWidget(self, "Image_RenWuRedDot")
	if RedDot then
		if self.bMenuExpanded then
			local refreshed = DailyTaskRedDot and DailyTaskRedDot.Refresh and DailyTaskRedDot.Refresh() or false
			if not refreshed and self._RenWuRedDotVisibility ~= nil then
				local SavedVisibility = self._RenWuRedDotVisibility
				self._RenWuRedDotVisibility = nil
				pcall(function() RedDot:SetVisibility(SavedVisibility) end)
			else
				self._RenWuRedDotVisibility = nil
			end
		else
			local OkGet, CurrentVisibility = pcall(function() return RedDot:GetVisibility() end)
			if OkGet and CurrentVisibility ~= nil then
				self._RenWuRedDotVisibility = CurrentVisibility
				if self._renWuRedDotWantShow == nil then
					self._renWuRedDotWantShow = (CurrentVisibility == ESlateVisibility.Visible
						or CurrentVisibility == ESlateVisibility.SelfHitTestInvisible
						or CurrentVisibility == ESlateVisibility.HitTestInvisible)
				end
			end
			pcall(function() RedDot:SetVisibility(ESlateVisibility.Collapsed) end)
		end
	end
	if self._talentBadge then SetTalentDotBalance(self._talentBadge, self._talentBadge.gold) end
	SyncMenuHits(self)
	self:RefreshPetTempleRedDot()
	self:RefreshPetDexRedDot()
	self:RefreshPetWheelRedDot()
	if self._mailRedDotWantShow ~= nil then
		self:ApplyMailRedDot(self._mailRedDotWantShow)
	else
		local mailDot = ResolveOpenShopWidget(self, "Image_MailUnreadDot")
		if mailDot and IsMailDotObjectValid(mailDot) and not self.bMenuExpanded then
			pcall(function() mailDot:SetVisibility(ESlateVisibility.Collapsed) end)
		end
	end
	self:RefreshSystemDots()
end

--- 收起/展开按钮点击：切换第 2、3 排的显示。
function OpenShop:ShouQiZhanKai_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	PlayEntryFeedback(self, "ShouQiZhanKai")
	self:SetMenuExpanded(not self.bMenuExpanded)
end

--- 绑定收起/展开按钮，默认展开。
function OpenShop:BindCollapseToggle()
	local Toggle = ResolveOpenShopWidget(self, "ShouQiZhanKai")
	if not Toggle then
		ugcprint("【OpenShop+BindCollapseToggle】未找到收起/展开按钮，跳过绑定")
		self.bMenuExpanded = true
		pcall(self.AlignLastMenuRow, self)
		return
	end
	self._CollapseToggle = Toggle
	local OkBind = pcall(function()
		Toggle.OnMouseButtonDownEvent:Bind(self.ShouQiZhanKai_OnMouseButtonDownEvent, self)
	end)
	if not OkBind then
		ugcprint("【OpenShop+BindCollapseToggle】绑定失败")
	end
	self:SetMenuExpanded(true)
end
-- [Editor Generated Lua] function define Begin:
function OpenShop:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.RenWu.OnMouseButtonDownEvent:Bind(self.Image_62_OnMouseButtonDownEvent, self);
	self.QianDao.OnMouseButtonDownEvent:Bind(self.Image_117_OnMouseButtonDownEvent, self);
	self.ChanKu.OnMouseButtonDownEvent:Bind(self.Image_119_OnMouseButtonDownEvent, self);
	self.BeiBao.OnMouseButtonDownEvent:Bind(self.Image_120_OnMouseButtonDownEvent, self);
	self.DiTu.OnMouseButtonDownEvent:Bind(self.Image_0_OnMouseButtonDownEvent, self);
	self.PaiHangBan.OnMouseButtonDownEvent:Bind(self.PaiHangBan_OnMouseButtonDownEvent, self);
	self.TextBlock_55:BindingProperty("Text", self.TextBlock_55_Text, self);
	self.TextBlock_125:BindingProperty("Text", self.TextBlock_125_Text, self);
	self.TextBlock_79:BindingProperty("Text", self.TextBlock_79_Text, self);
	self.Image_36.OnMouseButtonDownEvent:Bind(self.Image_36_OnMouseButtonDownEvent, self);
	self.TextBlock_0:BindingProperty("Text", self.TextBlock_0_Text, self);
	self.Image_69.OnMouseButtonDownEvent:Bind(self.Image_69_OnMouseButtonDownEvent, self);
	self.Shangcheng.OnMouseButtonDownEvent:Bind(self.Shangcheng_OnMouseButtonDownEvent, self);
	self.HelpBtn.OnMouseButtonDownEvent:Bind(self.HelpBtn_OnMouseButtonDownEvent, self);
	self.TextBlock_177:BindingProperty("Text", self.TextBlock_177_Text, self);
	self.Image_203:BindingProperty("Visibility", self.Image_203_Visibility, self);
	self.Image_380:BindingProperty("Visibility", self.Image_380_Visibility, self);
	self.Image_314:BindingProperty("Visibility", self.Image_314_Visibility, self);
	self.TextBlock_234:BindingProperty("Visibility", self.TextBlock_234_Visibility, self);
	self.TextBlock_234:BindingProperty("Text", self.TextBlock_234_Text, self);
	-- [Editor Generated Lua] BindingProperty End;
	-- [Editor Generated Lua] BindingEvent Begin:
	
	
	
	
	-- [Editor Generated Lua] BindingEvent End;
	
end
function OpenShop:Image_56_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	PlayEntryFeedback(self, "Image_56")
	ShopV2Manager:OpenMainUI();
end
--- 打开任务界面 RenWu_1
function OpenShop:Image_62_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	PlayEntryFeedback(self, "RenWu")
	-- ugcprint("[OpenShop+Image_62_OnMouseButtonDownEvent] === 开始[打开任务界面] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		-- ugcprint("[OpenShop+Image_62_OnMouseButtonDownEvent] 错误: PlayerController为空")
		return nil
	end
	local RWClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/RenWu/RenWu_1.RenWu_1_C'))
	if not RWClass then
		-- ugcprint("[OpenShop+Image_62_OnMouseButtonDownEvent] 错误: 无法加载RenWu_1类")
		return nil
	end
	local RWUI = UserWidget.NewWidgetObjectBP(PlayerController, RWClass)
	if not RWUI then
		-- ugcprint("[OpenShop+Image_62_OnMouseButtonDownEvent] 错误: 无法创建RenWu_1实例")
		return nil
	end
	RWUI:AddToViewport(1000)
	-- ugcprint("[OpenShop+Image_62_OnMouseButtonDownEvent] === [打开任务界面]完毕 ===")
	return nil
end
function OpenShop:Image_117_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	PlayEntryFeedback(self, "QianDao")
	SignInEventManager:OpenMainUI();
end
local WAREHOUSE_CLICK_DEBOUNCE_SEC = 0.35 -- 仓库入口防抖窗口，防止触屏连点或短时间重复弹窗

--- 销毁多余的仓库 UI 实例；保留 KeepWarehouse（可为 nil）。
--- @param List table 有效仓库实例列表
--- @param KeepWarehouse userdata|nil 保留实例
--- @return number RemovedCount 被回收实例数
local function DestroyExtraWarehouseInstances(List, KeepWarehouse)
	local RemovedCount = 0
	for _, Warehouse in ipairs(List) do
		if Warehouse ~= KeepWarehouse then
			pcall(function() UGCWidgetManagerSystem.HideWidget(Warehouse) end)
			pcall(function() UGCWidgetManagerSystem.RemoveFromSlot(Warehouse) end)
			pcall(function() Warehouse:RemoveFromViewport() end)
			pcall(function() UGCWidgetManagerSystem.DestroyWidget(Warehouse) end)
			RemovedCount = RemovedCount + 1
		end
	end
	return RemovedCount
end

function OpenShop:Image_119_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	PlayEntryFeedback(self, "ChanKu")
	-- 重入锁：防止 AddToViewport / Construct 执行期间再次触发创建第二个仓库实例
	if self._isOpeningWarehouse then
		return nil
	end
	-- 短时防抖：防止触屏连点在关闭/打开临界帧反复弹出第二个窗口
	local NowSec = nil
	local TimeOk, CurrentSec = pcall(function()
		return UGCGameSystem.GetTimeSeconds(self)
	end)
	if TimeOk and type(CurrentSec) == "number" then
		NowSec = CurrentSec
	end
	if NowSec and self._lastWarehouseOpenTime and (NowSec - self._lastWarehouseOpenTime) < WAREHOUSE_CLICK_DEBOUNCE_SEC then
		return nil
	end
	if NowSec then
		self._lastWarehouseOpenTime = NowSec
	end

	self._isOpeningWarehouse = true
	local OpenOk, OpenError = pcall(function()
		local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
		if not PlayerController then
			ugcprint("【OpenShop+Image_119_OnMouseButtonDownEvent】错误: PlayerController为空")
			return
		end
		local PetStateUIClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/UI/text1.text1_C'))
		if not PetStateUIClass then
			ugcprint("【OpenShop+Image_119_OnMouseButtonDownEvent】错误: 无法加载text1类")
			return
		end
		-- 只传 false 全量枚举，先在 Lua 侧用 IsWidgetValid 过滤，再只对有效实例查询 IsWidgetAddedToSlot；
		-- 禁止传 true（官方内部会对未 GC 的 text1_C(invalid) 直接调 GetParent 触发 LuaException）。
		local AllWarehouseList = {} -- 全部存活的有效仓库UI实例
		local SlottedWarehouseList = {} -- 已挂到官方挂点的有效仓库UI实例
		local ScanOk, ScanError = pcall(function()
			local AllWidgets = UGCWidgetUtility.GetAllWidgetsOfClass(PetStateUIClass, false)
			if type(AllWidgets) == "table" then
				for _, Widget in ipairs(AllWidgets) do
					if Widget and UIUtils:IsWidgetValid(Widget) then
						AllWarehouseList[#AllWarehouseList + 1] = Widget
						local SlottedOk, IsSlotted = pcall(function()
							return UGCWidgetUtility.IsWidgetAddedToSlot(Widget)
						end)
						if SlottedOk and IsSlotted then
							SlottedWarehouseList[#SlottedWarehouseList + 1] = Widget
						end
					end
				end
			end
		end)
		local ExistingWarehouse = UIUtils.LoadedUIWidgets and UIUtils.LoadedUIWidgets["text1"] or nil
		local ExistingValid = ExistingWarehouse ~= nil and UIUtils:IsWidgetValid(ExistingWarehouse)
		-- 优先保留已挂槽实例；其次保留有效缓存实例或任意有效存活实例，避免“在视口但未挂槽”漏检导致再建第二个
		local KeepWarehouse = nil
		if #SlottedWarehouseList > 0 then
			KeepWarehouse = SlottedWarehouseList[1]
		elseif ExistingValid then
			KeepWarehouse = ExistingWarehouse
		elseif #AllWarehouseList > 0 then
			KeepWarehouse = AllWarehouseList[1]
		end
		ugcprint("【OpenShop+Image_119_OnMouseButtonDownEvent】数据: 仓库UI类扫描, ScanOk=" .. tostring(ScanOk) .. ", AllCount=" .. tostring(#AllWarehouseList) .. ", SlottedCount=" .. tostring(#SlottedWarehouseList) .. ", Keep=" .. tostring(KeepWarehouse ~= nil) .. ", ScanError=" .. tostring(ScanError))
		if KeepWarehouse then
			local RemovedCount = DestroyExtraWarehouseInstances(AllWarehouseList, KeepWarehouse)
			UIUtils.LoadedUIWidgets["text1"] = KeepWarehouse
			local KeepSlottedOk, KeepSlotted = pcall(function()
				return UGCWidgetUtility.IsWidgetAddedToSlot(KeepWarehouse)
			end)
			if not (KeepSlottedOk and KeepSlotted) then
				pcall(function()
					UGCWidgetManagerSystem.AddToSlot(KeepWarehouse, "UI.UISlot.MainUISlot_Low", 0)
				end)
			end
			pcall(function()
				UGCWidgetManagerSystem.ShowWidget(KeepWarehouse)
			end)
			pcall(function()
				KeepWarehouse:SetVisibility(ESlateVisibility.Visible)
			end)
			ugcprint("【OpenShop+Image_119_OnMouseButtonDownEvent】分支: 仓库UI已打开，复用现有实例，不重复创建, RemovedDuplicates=" .. tostring(RemovedCount))
			return
		end
		DestroyExtraWarehouseInstances(AllWarehouseList, nil)
		local PetStateUI = UserWidget.NewWidgetObjectBP(PlayerController, PetStateUIClass)
		if not PetStateUI then
			ugcprint("【OpenShop+Image_119_OnMouseButtonDownEvent】错误: 无法创建text1实例")
			return
		end
		UIUtils.LoadedUIWidgets["text1"] = PetStateUI -- 先登记缓存：AddToViewport 触发的 Construct 即使中途异常，下一次点击也不会再建第二个实例
		local AddOk, AddError = pcall(function()
			PetStateUI:AddToViewport(1000)
		end)
		if not AddOk then
			UIUtils.LoadedUIWidgets["text1"] = nil
			pcall(function() UGCWidgetManagerSystem.RemoveFromSlot(PetStateUI) end)
			pcall(function() PetStateUI:RemoveFromViewport() end)
			pcall(function() UGCWidgetManagerSystem.DestroyWidget(PetStateUI) end)
			ugcprint("【OpenShop+Image_119_OnMouseButtonDownEvent】错误: 仓库UI加入视口失败, Error=" .. tostring(AddError))
			return
		end
	end)
	self._isOpeningWarehouse = false
	if not OpenOk then
		ugcprint("【OpenShop+Image_119_OnMouseButtonDownEvent】错误: 打开仓库异常, Error=" .. tostring(OpenError))
	end
	return nil
end
function OpenShop:Image_120_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	PlayEntryFeedback(self, "BeiBao")
	-- 默认打开背包+装备栏，不自动展开仓库；仓库仍可在背包界面内手动切换
	UGCBackpackSystemV2.OpenBackpackPanelStyle(0, 1)
end
function OpenShop:ProfitImg_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	PlayEntryFeedback(self, "ProfitImg")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	local TimeItemClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/TimeItem.TimeItem_C'))
	if not TimeItemClass then
		-- ugcprint("[OpenShop] 错误: 无法加载TimeItem类")
		return nil
	end
	local TimeItemUI = UserWidget.NewWidgetObjectBP(PlayerController, TimeItemClass)
	if not TimeItemUI then
		-- ugcprint("[OpenShop] 错误: 无法创建TimeItem实例")
		return nil
	end
	TimeItemUI:AddToViewport(1000)
	return nil
end
function OpenShop:Image_0_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	PlayEntryFeedback(self, "DiTu")
	RequestAtlas(self, true)
end
function OpenShop:MonthCard_Text(ReturnValue)
	return "MonthCard";
end
function OpenShop:SeaSonCard_Text(ReturnValue)
	return "SeaSonCard";
end
function OpenShop:WorkDouble_Text(ReturnValue)
	return "WorkDouble";
end
function OpenShop:WorkIncome_Text(ReturnValue)
	return "WorkIncome";
end
--- 打开商店页面 ShanDian_CW
function OpenShop:Shangcheng_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue, legacy)
	if not legacy then PlayEntryFeedback(self, "Shangcheng") end
	-- ugcprint("[OpenShop+Shangcheng_OnMouseButtonDownEvent] === 开始[打开商店宠物页] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		-- ugcprint("[OpenShop+Shangcheng_OnMouseButtonDownEvent] 错误: PlayerController为空")
		return nil
	end
	require("Script.Common.ShopController").LoadPage(PlayerController, "main", self)
	return nil
end
--- 保留旧按钮事件入口，兼容已有蓝图事件引用。
function OpenShop:Button_90_OnClicked()
	return self:Shangcheng_OnMouseButtonDownEvent(nil, nil, nil, true)
end
function OpenShop:PaiHangBan_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	PlayEntryFeedback(self, "PaiHangBan")
    -- ugcprint("【OpenShop+PaiHangBan_OnMouseButtonDownEvent】=== 开始打开排行榜 ===")
    local success, err = pcall(function()
        RankingListManager:OpenRankingList()
        -- ugcprint("【OpenShop+PaiHangBan_OnMouseButtonDownEvent】排行榜已打开")
    end)
    if not success then
        -- ugcprint("【OpenShop+PaiHangBan_OnMouseButtonDownEvent】错误: " .. tostring(err))
    end
    -- ugcprint("【OpenShop+PaiHangBan_OnMouseButtonDownEvent】=== 完毕 ===")
    return nil
end
--- 昵称缓存：TextBlock_55 的 Text 是 UMG 属性绑定，引擎每帧都会回调一次本函数。
--- 旧实现对每次回调都调用 UGCPawnAttrSystem.GetPlayerName：该接口自身每次还会额外打印两条
--- （deprecated 警告 + 入参日志），实测主界面显示期间每帧 2 条、19 秒累计 487 条，
--- 既是纯日志噪音，也是移动端每帧无谓的跨语言调用开销。
--- 这里按「Pawn 对象」缓存结果，只有 Pawn 变化（换角色/重生）时才重新取一次。
local CachedNamePawn = nil -- 上次取到昵称时对应的 PlayerPawn
local CachedPlayerName = "" -- 上次取到的玩家昵称
--- TextBlock_55文本绑定：显示当前玩家昵称（按 Pawn 缓存，避免每帧调用引擎接口）
---@param ReturnValue string 默认返回值
---@return string 玩家昵称
function OpenShop:TextBlock_55_Text(ReturnValue)
	-- ugcprint("【OpenShop+TextBlock_55_Text】=== 开始[玩家昵称] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		-- ugcprint("【OpenShop+TextBlock_55_Text】错误: PlayerController为空")
		-- ugcprint("【OpenShop+TextBlock_55_Text】=== [玩家昵称]完毕(失败) ===")
		return ""
	end
	local PlayerPawn = PlayerController:K2_GetPawn()
	if not PlayerPawn then
		-- ugcprint("【OpenShop+TextBlock_55_Text】错误: PlayerPawn为空")
		-- ugcprint("【OpenShop+TextBlock_55_Text】=== [玩家昵称]完毕(失败) ===")
		return ""
	end
	-- 命中缓存：同一个 Pawn 且已经取到过非空昵称，直接返回，不再调用引擎接口
	if CachedNamePawn == PlayerPawn and CachedPlayerName ~= "" then
		return CachedPlayerName
	end
	local PlayerName = UGCPawnAttrSystem.GetPlayerName(PlayerPawn) or ""
	-- 只有取到有效昵称才写缓存，取到空值时下一帧继续重试，避免把空值永久缓存下来
	if PlayerName ~= "" then
		CachedNamePawn = PlayerPawn
		CachedPlayerName = PlayerName
	end
	-- ugcprint("【OpenShop+TextBlock_55_Text】PlayerName=" .. tostring(PlayerName))
	-- ugcprint("【OpenShop+TextBlock_55_Text】=== [玩家昵称]完毕 ===")
	return PlayerName
end
--- TextBlock_125文本绑定：显示玩家总魅力值（CharmValue）
---@param ReturnValue string 默认返回值
---@return string 战力值文本
function OpenShop:TextBlock_125_Text(ReturnValue)
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		return ""
	end
	local PlayerPawn = PlayerController:K2_GetPawn()
	if not PlayerPawn then
		return ""
	end
	local CPValue = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "CP") or 0  -- 玩家当前战力值，用于主界面展示
	local CPText = CurrencyFormatter.FormatGold(CPValue)  -- 按既有金币单位规则换算后的战力文本
	return CPText
end
--- TextBlock_79文本绑定：显示玩家金币（Gold）
---@param ReturnValue string 默认返回值
---@return string 金币文本
function OpenShop:TextBlock_79_Text(ReturnValue)
	-- ugcprint("【OpenShop+TextBlock_79_Text】=== 开始[获取玩家金币文本] ===")
	local PlayerController = UGCGameSystem.GetLocalPlayerController()
	local badge = self._talentBadge
	if not PlayerController then
		if badge and badge.pawn then WatchTalentPawn(badge, nil, 0) end
		-- ugcprint("【OpenShop+TextBlock_79_Text】数据层: PlayerController=nil")
		-- ugcprint("【OpenShop+TextBlock_79_Text】分支: 玩家控制器为空，返回空字符串")
		-- ugcprint("【OpenShop+TextBlock_79_Text】=== [获取玩家金币文本]完毕 ===")
		return "";
	end
	local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController)
	if not PlayerPawn then
		if badge and badge.pawn then WatchTalentPawn(badge, nil, 0) end
		-- ugcprint("【OpenShop+TextBlock_79_Text】数据层: PlayerController=" .. tostring(PlayerController) .. ", PlayerPawn=nil")
		-- ugcprint("【OpenShop+TextBlock_79_Text】分支: 玩家Pawn为空，返回空字符串")
		-- ugcprint("【OpenShop+TextBlock_79_Text】=== [获取玩家金币文本]完毕 ===")
		return "";
	end
	local gold = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "Gold") or 0
	-- 仅复用本次已读到的 Pawn 和余额；稳定帧不查额外属性、不改控件。
	if badge and badge.pawn ~= PlayerPawn then
		WatchTalentPawn(badge, PlayerPawn, gold)
	elseif badge and badge.gold ~= gold then
		SetTalentDotBalance(badge, gold)
	end
	-- 余额跨过洗练或转生费用时提前向服务端核对，不以客户端余额直接判定可转生。
	local price,rebornPrice,previous=self._entryHintCost,self._rebornHintCost,self._entryLastGold
	if previous~=gold then
		self._entryLastGold=gold
		if previous and ((price and price>0 and (previous>=price)~=(gold>=price))
			or (rebornPrice and rebornPrice>0 and (previous>=rebornPrice)~=(gold>=rebornPrice))) then
			pcall(DailyTaskRedDot.AfterPetChange)
		end
	end
	local goldText = CurrencyFormatter.FormatGold(gold)
	-- ugcprint("【OpenShop+TextBlock_79_Text】数据层: PlayerController=" .. tostring(PlayerController) .. ", PlayerPawn=" .. tostring(PlayerPawn) .. ", gold=" .. tostring(gold) .. ", goldText=" .. tostring(goldText))
	-- ugcprint("【OpenShop+TextBlock_79_Text】=== [获取玩家金币文本]完毕 ===")
	return goldText;
end
--- 打开天赋加点界面 TianFu
local function openTalent(self)
	-- ugcprint("[OpenShop+Image_36_OnMouseButtonDownEvent] === 开始[打开天赋加点界面] ===")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		-- ugcprint("[OpenShop+Image_36_OnMouseButtonDownEvent] 错误: PlayerController为空")
		-- ugcprint("[OpenShop+Image_36_OnMouseButtonDownEvent] === [打开天赋加点界面]完毕(错误) ===")
		return nil
	end
	local TianFuClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/TianFu/TianFu.TianFu_C'))
	if not TianFuClass then
		-- ugcprint("[OpenShop+Image_36_OnMouseButtonDownEvent] 错误: 无法加载TianFu类")
		-- ugcprint("[OpenShop+Image_36_OnMouseButtonDownEvent] === [打开天赋加点界面]完毕(错误) ===")
		return nil
	end
	local TianFuUI = UserWidget.NewWidgetObjectBP(PlayerController, TianFuClass)
	if not TianFuUI then
		-- ugcprint("[OpenShop+Image_36_OnMouseButtonDownEvent] 错误: 无法创建TianFu实例")
		-- ugcprint("[OpenShop+Image_36_OnMouseButtonDownEvent] === [打开天赋加点界面]完毕(错误) ===")
		return nil
	end
	if TianFuUI:AddToViewport(1000)==false then return nil end
	-- ugcprint("[OpenShop+Image_36_OnMouseButtonDownEvent] === [打开天赋加点界面]完毕 ===")
	return TianFuUI
end
function OpenShop:Image_36_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	PlayEntryFeedback(self, "Image_36")
	openTalent(self)
	return nil
end
function OpenShop:TextBlock_0_Text(ReturnValue)
	local PlayerController = UGCGameSystem.GetLocalPlayerController()
	if not PlayerController then
		-- ugcprint("【OpenShop+TextBlock_79_Text】数据层: PlayerController=nil")
		-- ugcprint("【OpenShop+TextBlock_79_Text】分支: 玩家控制器为空，返回空字符串")
		-- ugcprint("【OpenShop+TextBlock_79_Text】=== [获取玩家金币文本]完毕 ===")
		return "";
	end
	local PlayerPawn = UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController)
	if not PlayerPawn then
		-- ugcprint("【OpenShop+TextBlock_79_Text】数据层: PlayerController=" .. tostring(PlayerController) .. ", PlayerPawn=nil")
		-- ugcprint("【OpenShop+TextBlock_79_Text】分支: 玩家Pawn为空，返回空字符串")
		-- ugcprint("【OpenShop+TextBlock_79_Text】=== [获取玩家金币文本]完毕 ===")
		return "";
	end
	local BoostNum = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "BoostNum") or 0
	local BoostNumText = CurrencyFormatter.FormatGold(BoostNum)
	local BoostLimit = UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "BoostLimit") or 0
	local BoostLimitText = CurrencyFormatter.FormatGold(BoostLimit)
	-- ugcprint("【OpenShop+TextBlock_79_Text】数据层: PlayerController=" .. tostring(PlayerController) .. ", PlayerPawn=" .. tostring(PlayerPawn) .. ", gold=" .. tostring(gold) .. ", goldText=" .. tostring(goldText))
	-- ugcprint("【OpenShop+TextBlock_79_Text】=== [获取玩家金币文本]完毕 ===")
	return "今日剩余助力次数："..BoostNumText.." / "..BoostLimitText.."次";
end
function OpenShop:Image_69_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	PlayEntryFeedback(self, "Image_69")
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self) -- 当前玩家控制器
	--[[ output log disabled ]]
	if not PlayerController then
		ugcprint("【OpenShop+Button_0_OnClicked】错误：PlayerController为空，无法创建界面")
		ugcprint("【OpenShop+Button_0_OnClicked】结束：打开失败")
		return nil
	else
		--[[ output log disabled ]]
	end
	local UIClassPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/PlayerAttributeDetail/PlayerAttributeDetailUI.PlayerAttributeDetailUI_C') -- 玩家属性详情界面类路径
	--[[ output log disabled ]]
	local UIClass = UE.LoadClass(UIClassPath) -- 玩家属性详情界面类
	--[[ output log disabled ]]
	if not UIClass then
		ugcprint("【OpenShop+Button_0_OnClicked】错误：无法加载玩家属性详情界面类")
		ugcprint("【OpenShop+Button_0_OnClicked】结束：打开失败")
		return nil
	else
		--[[ output log disabled ]]
	end
	local UI = UserWidget.NewWidgetObjectBP(PlayerController, UIClass) -- 玩家属性详情界面实例
	--[[ output log disabled ]]
	if not UI then
		ugcprint("【OpenShop+Button_0_OnClicked】错误：无法创建玩家属性详情界面实例")
		ugcprint("【OpenShop+Button_0_OnClicked】结束：打开失败")
		return nil
	else
		--[[ output log disabled ]]
	end
	local bAdded, AddError = pcall(function() -- 添加界面到视口并捕获引擎异常
		UI:AddToViewport(1000)
	end)
	ugcprint("【OpenShop+Button_0_OnClicked】AddToViewport结果=" .. tostring(bAdded) .. ", AddError=" .. tostring(AddError))
	if bAdded then
		--[[ output log disabled ]]
	else
		ugcprint("【OpenShop+Button_0_OnClicked】错误：玩家属性详情界面添加到视口失败")
		ugcprint("【OpenShop+Button_0_OnClicked】结束：打开失败")
	end	
	return nil;
end
function OpenShop:HelpBtn_OnMouseButtonDownEvent(MyGeometry, MouseEvent, ReturnValue)
	PlayEntryFeedback(self, "HelpBtn")
	--[[ output log disabled ]]
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		ugcprint("【OpenShop+HelpBtn】错误: PlayerController为空")
		return nil
	end
	local fullPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/Blueprint/Prefabs/UI/HelpUI/MainHelpUI.MainHelpUI_C')
	--[[ output log disabled ]]
	local HelpUIClass = UE.LoadClass(fullPath)
	if not HelpUIClass then
		ugcprint("【OpenShop+HelpBtn】错误: 无法加载MainHelpUI类")
		return nil
	end
	local HelpUI = UserWidget.NewWidgetObjectBP(PlayerController, HelpUIClass)
	if not HelpUI then
		ugcprint("【OpenShop+HelpBtn】错误: 无法创建MainHelpUI实例")
		return nil
	end
	HelpUI:AddToViewport(1000)
	--[[ output log disabled ]]
	return nil
end
--- 返回服务端同步的 DS 剩余时间文本。
---@param ReturnValue FText|nil 引擎传入的绑定返回值，占位参数。
---@return string 服务器剩余时间文本。
function OpenShop:TextBlock_177_Text(ReturnValue)
	local remainingSeconds = tonumber(self.ServerRemainingSeconds) -- 客户端收到的服务端剩余秒数。
	if not remainingSeconds then
		if not self._ServerRemainingTimeWaitLogged then
			--[[ output log disabled ]]
			--[[ output log disabled ]]
			self._ServerRemainingTimeWaitLogged = true -- 等待状态只记录一次，避免绑定刷新刷屏。
		end
		return "服务器剩余时间：获取中";
	end
	remainingSeconds = math.max(math.floor(remainingSeconds), 0) -- 防止客户端显示负数倒计时。
	-- 服务端在剩余60秒时立即结束对局，显示层同步提前一分钟归零，避免玩家看到“还剩1分钟”却被踢出。
	local displayRemainingSeconds = math.max(remainingSeconds - 60, 0) -- 对玩家展示的剩余秒数。
	local remainingDays = math.floor(displayRemainingSeconds / 86400) -- 剩余天数。
	local remainingHours = math.floor((displayRemainingSeconds % 86400) / 3600) -- 剩余小时数。
	local remainingMinutes = math.floor((displayRemainingSeconds % 3600) / 60) -- 剩余分钟数。
	local remainingSecondsOnly = displayRemainingSeconds % 60 -- 剩余秒数。
	local remainingText = nil -- 最终显示文本。
	if remainingDays > 0 then
		remainingText = string.format("服务器剩余时间：%d天 %02d:%02d:%02d", remainingDays, remainingHours, remainingMinutes, remainingSecondsOnly)
	else
		remainingText = string.format("服务器剩余时间：%02d:%02d:%02d", remainingHours, remainingMinutes, remainingSecondsOnly)
	end
	if self._LastServerRemainingText ~= remainingText then
		--[[ output log disabled ]]
		self._LastServerRemainingText = remainingText -- 仅在显示文本变化时记录日志。
	end
	return remainingText;
end
--- 获取当前玩家正在执行的宠物区域行为类型。
--- @return string|nil 当前行为类型，支持 Feed、Clean、Play；无行为时返回 nil
local function GetOpenShopCurrentAreaCareType(WidgetSelf)
	--[[ output log disabled ]]
	local BindingSelf = WidgetSelf -- 当前绑定回调所属控件
	local PlayerController = nil -- 本地玩家控制器
	local CurrentAreaCareType = nil -- 当前区域行为类型
	local HasAuthority = "不可用" -- 当前控制器权限状态，仅用于日志追踪
	local bOk, ErrorMessage = pcall(function()
		PlayerController = UGCGameSystem.GetLocalPlayerController()
		if PlayerController then
			CurrentAreaCareType = PlayerController.CurrentAreaCareType
			if PlayerController.HasAuthority then
				HasAuthority = PlayerController:HasAuthority()
			else
				--[[ output log disabled ]]
			end
		else
			--[[ output log disabled ]]
		end
	end)
	-- ugcprint("【OpenShop+GetOpenShopCurrentAreaCareType】数据: self=" .. tostring(BindingSelf) .. ", PlayerController=" .. tostring(PlayerController) .. ", HasAuthority=" .. tostring(HasAuthority) .. ", CurrentAreaCareType=" .. tostring(CurrentAreaCareType) .. ", bOk=" .. tostring(bOk) .. ", ErrorMessage=" .. tostring(ErrorMessage))
	if not bOk then
		-- ugcprint("【OpenShop+GetOpenShopCurrentAreaCareType】错误: 获取当前区域行为失败, Error=" .. tostring(ErrorMessage))
		CurrentAreaCareType = nil
	else
		--[[ output log disabled ]]
	end
	--[[ output log disabled ]]
	return CurrentAreaCareType
end
--- 返回喂食中图片的可视性；非喂食状态隐藏。
--- @param ReturnValue any 编辑器绑定回调预留参数
--- @return ESlateVisibility 图片可视性
function OpenShop:Image_203_Visibility(ReturnValue)
	--[[ output log disabled ]]
	local CurrentAreaCareType = GetOpenShopCurrentAreaCareType(self) -- 当前区域行为类型
	local Visibility = CurrentAreaCareType == "Feed" and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Hidden -- 喂食状态显示，否则隐藏
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	return Visibility;
end
--- 返回清洗中图片的可视性；非清洗状态隐藏。
--- @param ReturnValue any 编辑器绑定回调预留参数
--- @return ESlateVisibility 图片可视性
function OpenShop:Image_380_Visibility(ReturnValue)
	--[[ output log disabled ]]
	local CurrentAreaCareType = GetOpenShopCurrentAreaCareType(self) -- 当前区域行为类型
	local Visibility = CurrentAreaCareType == "Clean" and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Hidden -- 清洗状态显示，否则隐藏
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	return Visibility;
end
--- 返回娱乐中图片的可视性；非娱乐状态隐藏。
--- @param ReturnValue any 编辑器绑定回调预留参数
--- @return ESlateVisibility 图片可视性
function OpenShop:Image_314_Visibility(ReturnValue)
	--[[ output log disabled ]]
	local CurrentAreaCareType = GetOpenShopCurrentAreaCareType(self) -- 当前区域行为类型
	local Visibility = CurrentAreaCareType == "Play" and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Hidden -- 娱乐状态显示，否则隐藏
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	return Visibility;
end
--- 返回宠物当前行为文本的可视性；任一区域行为中显示，否则隐藏。
--- @param ReturnValue any 编辑器绑定回调预留参数
--- @return ESlateVisibility 文本可视性
function OpenShop:TextBlock_234_Visibility(ReturnValue)
	--[[ output log disabled ]]
	local CurrentAreaCareType = GetOpenShopCurrentAreaCareType(self) -- 当前区域行为类型
	local bIsAreaCareActive = CurrentAreaCareType == "Feed" or CurrentAreaCareType == "Clean" or CurrentAreaCareType == "Play" -- 是否处于有效区域行为
	local Visibility = bIsAreaCareActive and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Hidden -- 有效行为显示，否则隐藏
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	return Visibility;
end
--- 返回宠物当前区域行为文本。
--- @param ReturnValue any 编辑器绑定回调预留参数
--- @return string 宠物当前行为文本
function OpenShop:TextBlock_234_Text(ReturnValue)
	--[[ output log disabled ]]
	local CurrentAreaCareType = GetOpenShopCurrentAreaCareType(self) -- 当前区域行为类型
	local BehaviorText = "" -- 当前行为显示文本
	if CurrentAreaCareType == "Feed" then
		BehaviorText = "宠物喂食中"
		--[[ output log disabled ]]
	elseif CurrentAreaCareType == "Clean" then
		BehaviorText = "宠物清洗中"
		--[[ output log disabled ]]
	elseif CurrentAreaCareType == "Play" then
		local PlayerController = UGCGameSystem.GetLocalPlayerController() -- 当前本地玩家控制器。
		local PlayerPawn = PlayerController and UGCGameSystem.GetPlayerPawnByPlayerController(PlayerController) or nil -- 当前本地玩家Pawn。
		local PetActor = PlayerController and (PlayerController._AreaCarePetActor or PlayerController._currentPetActor) or nil -- 当前娱乐区域宠物Actor。
		local currentMood = PetActor and tonumber(UGCAttributeSystem.GetGameAttributeValue(PetActor, "Mood")) or nil -- 宠物当前心情值。
		local moodMaxAdd = PlayerPawn and tonumber(UGCAttributeSystem.GetGameAttributeValue(PlayerPawn, "PetMoodMaxAdd")) or nil -- 玩家提供的心情上限值。
		local moodMax = moodMaxAdd and moodMaxAdd > 0 and moodMaxAdd or 100 -- 当前宠物心情上限。
		if currentMood and currentMood >= moodMax then
			BehaviorText = "宠物心情已回满"
			--[[ output log disabled ]]
		else
			BehaviorText = "宠物娱乐中"
			--[[ output log disabled ]]
		end
	else
		--[[ output log disabled ]]
	end
	--[[ output log disabled ]]
	--[[ output log disabled ]]
	return BehaviorText;
end
--- 游戏结束事件：结算事件触发后在客户端断开 DS 长连接检测。
--- @param GameResultData table|nil 游戏结算数据
--- @return nil 无返回值
function OpenShop:OnGameEnd(GameResultData)
	local hasAuthority = self and self:HasAuthority() or false -- 当前 UI 所在端是否具有服务端权限
	ugcprint("【OpenShop+OnGameEnd】入口: self=" .. tostring(self) .. ", GameResultData=" .. tostring(GameResultData) .. ", HasAuthority=" .. tostring(hasAuthority))
	if hasAuthority == false then
		local disconnectOk, disconnectError = pcall(function() -- 客户端断开 DS 长连接检测的保护结果及错误信息
			UGCGameSystem.DisconnectClient()
		end)
		if disconnectOk then
			ugcprint("【OpenShop+OnGameEnd】分支: 客户端已完成DisconnectClient调用")
			ugcprint("【OpenShop+OnGameEnd】出口: 游戏结束断连处理成功")
		else
			ugcprint("【OpenShop+OnGameEnd】错误: DisconnectClient调用失败, Error=" .. tostring(disconnectError))
			ugcprint("【OpenShop+OnGameEnd】出口: 游戏结束断连处理失败")
		end
	else
		ugcprint("【OpenShop+OnGameEnd】错误: 服务端不得执行客户端DisconnectClient, self=" .. tostring(self) .. ", HasAuthority=" .. tostring(hasAuthority))
		ugcprint("【OpenShop+OnGameEnd】出口: 异常端结束")
	end
	return nil
end
local function GetMailboxComponent()
	local MailboxGlobal = type(_G) == "table" and rawget(_G, "UGCMailboxComponent") or nil
	local ClientComponent = MailboxGlobal and MailboxGlobal._ClientInstance
	if IsMailDotObjectValid(ClientComponent) then
		return ClientComponent
	end
	local PlayerController = UGCGameSystem.GetLocalPlayerController()
	if not IsMailDotObjectValid(PlayerController) then
		return nil
	end
	local ComponentPath = UGCGameSystem.GetUGCResourcesFullPath('ExtendResource/Mail/OfficialPackage/Asset/Mail/CMPT/UGCMailboxComponent.UGCMailboxComponent_C')
	local ComponentClass = ComponentPath and UE.LoadClass(ComponentPath) or nil
	if not ComponentClass then
		return nil
	end
	local QueryOk, FallbackComponent = pcall(function()
		return PlayerController:GetComponentByClass(ComponentClass)
	end)
	if QueryOk and IsMailDotObjectValid(FallbackComponent) then
		return FallbackComponent
	end
	return nil
end

function OpenShop:Button_23_OnClicked()
	if self._atlasRequest then self._atlasRequest.open = false end
	-- 优先复用 GetMailboxComponent()，失败再回退 GetComponentsByClass
	local mailbox = GetMailboxComponent()
	if not mailbox then
		local playercontroller = UGCGameSystem.GetLocalPlayerController()
		if playercontroller then
			local mailboxclass = UGCObjectUtility.LoadClass(UGCGameSystem.GetUGCResourcesFullPath('ExtendResource/Mail/OfficialPackage/Asset/Mail/CMPT/UGCMailboxComponent.UGCMailboxComponent_C'))
			local components = mailboxclass and UGCActorComponentUtility.GetComponentsByClass(playercontroller, mailboxclass) or nil
			if components and #components > 0 then
				ugcprint("找到 UGCMailboxComponent 组件，数量: " .. tostring(#components))
				mailbox = components[1]
			end
		end
	end
	if not mailbox then
		ugcprint("错误：玩家控制器上没有找到 UGCMailboxComponent 组件")
		return nil
	end
	mailbox:OpenMailUI()
	return nil
end
-- [Editor Generated Lua] function define End;
--- 动效初始化：面板入场缓动 + 交互反馈绑定。
--- 仅做展示层反馈：BindHudButton 仅追加按压反馈（Add）而非覆盖，不影响既有点击逻辑；
--- 面板入场只改渲染属性（缩放/透明度），不触碰任何业务数据。
function OpenShop:InitMotion()
	UIMotionKit.PlayPanelOpen(self, self)
	if self.Button_90 then
		pcall(UIMotionKit.BindHudButton, self, self.Button_90)
	end
end
-- ============================================================================
-- 邮件入口红点（Button_23 右下角，控件名 Image_MailUnreadDot）
--- 项目规则（2026-12-01 用户指令）：按官方 GetClaimableMailIDs 的真实可领取集合判定红点——
--- 有附件、未读或已读、未过期即显示；纯未读无附件、已领取、已过期均隐藏。
--- 初值与 OnMailListUpdateDelegate 列表更新都重新查询同一组件，不读 show_red_dot/unclaimed_count，不轮询。
-- ============================================================================
local MAIL_RED_DOT_WIDGET_NAME = "Image_MailUnreadDot" -- 邮箱入口右下角红点控件（由设计态补齐，运行时按名解析）
--- 读取组件当前真实可领取邮件：复用官方一键领取的 GetClaimableMailIDs（有附件、未读或已读、未过期）。
--- 返回的 ids 是官方 Lua 表，这里只取 #ids，不复制集合也不自行遍历邮件。
---@param Component UObject UGCMailboxComponent 实例
---@return boolean|nil claimable 是否存在可领取邮件；接口缺失或调用失败时返回 nil（只告警，不用错误计数替代）
---@return number count 可领取邮件数（接口缺失/失败时为 0，仅供日志）
local function GetMailClaimableState(Component)
	if not Component then
		return nil, 0
	end
	if type(Component.GetClaimableMailIDs) ~= "function" then
		ugcprint("【OpenShop+GetMailClaimableState】警告: 组件缺少 GetClaimableMailIDs，无法判定可领取邮件")
		return nil, 0
	end
	local Ok, IDs = pcall(Component.GetClaimableMailIDs, Component)
	if not Ok or type(IDs) ~= "table" then
		ugcprint("【OpenShop+GetMailClaimableState】警告: GetClaimableMailIDs 调用失败, Error=" .. tostring(IDs))
		return nil, 0
	end
	local Count = #IDs
	return Count > 0, Count
end
--- 解析红点控件：优先蓝图变量，再按控件名查找（与 DailyTaskRedDot / SignInRedDot 同一解析顺序）。
---@return UWidget|nil Dot 红点控件
function OpenShop:GetMailRedDotWidget()
	local Dot = nil
	local ReadOk, FieldValue = pcall(function()
		return self[MAIL_RED_DOT_WIDGET_NAME]
	end)
	if ReadOk then
		Dot = FieldValue
	end
	if IsMailDotObjectValid(Dot) then
		return Dot
	end
	if self.GetWidgetFromName then
		local QueryOk, Found = pcall(function()
			return self:GetWidgetFromName(MAIL_RED_DOT_WIDGET_NAME)
		end)
		if QueryOk and IsMailDotObjectValid(Found) then
			return Found
		end
	end
	return nil
end
--- 按可领取状态写可见性：显示态 SelfHitTestInvisible 不抢 Button_23 点击，隐藏态 Collapsed。
---@param ShowClaimable boolean|nil 是否存在可领取邮件
---@return boolean applied 是否成功写入（控件缺失或写入异常时返回 false）
---@return string visibility 写后回读的控件可见性（仅用于日志；失败时返回 missing/error/unknown）
function OpenShop:ApplyMailRedDot(ShowClaimable)
	self._mailRedDotWantShow = (ShowClaimable == true)
	local Dot = self:GetMailRedDotWidget()
	if not Dot then
		-- 控件由设计态补齐（合同唯一名 Image_MailUnreadDot）；缺失只跳过并留日志，不算成功，也不影响按钮点击。
		ugcprint("【OpenShop+ApplyMailRedDot】警告: 未找到控件 " .. MAIL_RED_DOT_WIDGET_NAME .. "，跳过红点显示")
		self:RefreshCollapseToggleRedDot()
		return false, "missing"
	end
	local ShouldShow = (self._mailRedDotWantShow == true) and (self.bMenuExpanded ~= false)
	local Visibility = ShouldShow and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed
	local Ok, ErrorMessage = pcall(function()
		Dot:SetVisibility(Visibility)
	end)
	if not Ok then
		ugcprint("【OpenShop+ApplyMailRedDot】错误: 设置红点可见性失败, Error=" .. tostring(ErrorMessage))
		self:RefreshCollapseToggleRedDot()
		return false, "error"
	end
	local ReadOk, Actual = pcall(function()
		return Dot:GetVisibility()
	end)
	self:RefreshCollapseToggleRedDot()
	return true, (ReadOk and tostring(Actual) or "unknown")
end
--- 官方邮件列表更新回调：列表变化（同步/领取/删除）后重新查询同一组件的真实可领取集合。
--- 只认列表事件，不读官方 show_red_dot/unclaimed_count，也不使用回调列表参数自行统计。
---@param _MailList table 官方排序后的邮件列表（不参与判定）
function OpenShop:OnMailListUpdated(_MailList)
	local Claimable, Count = GetMailClaimableState(self._mailRedDotComponent)
	if Claimable == nil then
		return
	end
	local Applied, VisibilityName = self:ApplyMailRedDot(Claimable)
	ugcprint(string.format("【OpenShop+OnMailListUpdated】数据: 触发源=列表更新, ClaimableCount=%d, Claimable=%s, Visibility=%s, Applied=%s",
		Count, tostring(Claimable), VisibilityName, tostring(Applied)))
end
--- 订阅官方邮件列表更新委托并读初值；重复 Construct 先 Remove 再 Add，不会累积监听。
---@return nil
function OpenShop:BindMailRedDot()
	self:UnbindMailRedDot()
	local Component = GetMailboxComponent()
	if not Component then
		-- 组件晚于界面就绪时不做轮询/重试，只留日志；界面重建会重新绑定。
		ugcprint("【OpenShop+BindMailRedDot】警告: 未获取到 UGCMailboxComponent，跳过邮件红点绑定")
		return
	end
	if not Component.OnMailListUpdateDelegate then
		ugcprint("【OpenShop+BindMailRedDot】警告: OnMailListUpdateDelegate 缺失，跳过邮件红点绑定")
		return
	end
	-- 官方 Delegate 的 Add 不保证去重：先 Remove 再 Add。
	local Ok, ErrorMessage = pcall(function()
		Component.OnMailListUpdateDelegate:Remove(self.OnMailListUpdated, self)
		Component.OnMailListUpdateDelegate:Add(self.OnMailListUpdated, self)
	end)
	if not Ok then
		ugcprint("【OpenShop+BindMailRedDot】错误: 绑定 OnMailListUpdateDelegate 失败, Error=" .. tostring(ErrorMessage))
		return
	end
	self._mailRedDotComponent = Component
	-- 先订阅再读初值：同步完成前的列表广播与初值同一口径，不会互相覆盖。
	local Claimable, Count = GetMailClaimableState(Component)
	if Claimable == nil then
		return
	end
	local Applied, VisibilityName = self:ApplyMailRedDot(Claimable)
	ugcprint(string.format("【OpenShop+BindMailRedDot】数据: 已绑定 OnMailListUpdateDelegate, ClaimableCount=%d, Claimable=%s, Visibility=%s, Applied=%s",
		Count, tostring(Claimable), VisibilityName, tostring(Applied)))
end
--- 解绑本界面添加的邮件列表委托（同一组件、同一函数 + self）。
---@return nil
function OpenShop:UnbindMailRedDot()
	local Component = self._mailRedDotComponent
	self._mailRedDotComponent = nil
	if not Component then
		return
	end
	local Ok, ErrorMessage = pcall(function()
		if Component.OnMailListUpdateDelegate then
			Component.OnMailListUpdateDelegate:Remove(self.OnMailListUpdated, self)
		end
	end)
	if not Ok then
		ugcprint("【OpenShop+UnbindMailRedDot】警告: 解绑 OnMailListUpdateDelegate 失败, Error=" .. tostring(ErrorMessage))
	end
end

--- 打开宠物抽奖轮盘 UI（WBP_PetWheel），复用/防重打开。
local function openWheel(self)
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		return nil
	end
	local existing = UIUtils.LoadedUIWidgets and UIUtils.LoadedUIWidgets["WBP_PetWheel"] or nil
	if existing and UIUtils:IsWidgetValid(existing) then
		if existing._isClosing or existing.TaskReturnTicket then return nil end
		pcall(function() existing:SetVisibility(ESlateVisibility.Visible) end)
		if existing.RefreshAll then
			pcall(function() existing:RefreshAll() end)
		end
		return existing
	end
	local WheelClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath("Asset/UI/Wheel/WBP_PetWheel.WBP_PetWheel_C"))
	if not WheelClass then
		ugcprint("【OpenShop+OnPetWheelClicked】错误: 无法加载 WBP_PetWheel 类")
		return nil
	end
	local WheelUI = UserWidget.NewWidgetObjectBP(PlayerController, WheelClass)
	if not WheelUI then
		ugcprint("【OpenShop+OnPetWheelClicked】错误: 无法创建 WBP_PetWheel 实例")
		return nil
	end
	UIUtils.LoadedUIWidgets["WBP_PetWheel"] = WheelUI
	if WheelUI:AddToViewport(1000)==false then
		UIUtils.LoadedUIWidgets["WBP_PetWheel"]=nil
		return nil
	end
	ugcprint("【OpenShop+OnPetWheelClicked】已创建并展示 WBP_PetWheel")
	return WheelUI
end
function OpenShop:OnPetWheelClicked()
	PlayEntryFeedback(self, "Button_PetWheel")
	openWheel(self)
	return nil
end

--- 刷新宠物轮盘红点：每日 1 元首抽可用、有抽奖券(8320013/8320014)或星砂可兑(>=25)时亮起（折叠时同步维护业务红点标记并联动折叠开关红点）。
function OpenShop:RefreshPetWheelRedDot()
	local dot = ResolveOpenShopWidget(self, "Image_PetWheelRedDot")
	local pc = UGCGameSystem.GetLocalPlayerController()
	local showDot = false
	if pc then
		local sync = pc._Phase2SyncSnapshot
		local state = pc._Phase2State
		if type(sync) == "table" and sync.dailyDiscountAvailable == true then
			showDot = true
		elseif type(state) == "table" then
			local okSvc, PetWheelService = pcall(require, "Script.Common.PetWheelService")
			if okSvc and PetWheelService and PetWheelService.IsDailyDiscountAvailable and PetWheelService.IsDailyDiscountAvailable(state) then
				showDot = true
			end
		end
		if not showDot and type(state) == "table" and type(state.SoulWallet) == "table" then
			if (tonumber(state.SoulWallet.LuckyStarSand) or 0) >= 25 then
				showDot = true
			end
		end
		if not showDot and UGCBackpackSystemV2 and UGCBackpackSystemV2.GetItemCountV2 then
			local ok1, c1 = pcall(UGCBackpackSystemV2.GetItemCountV2, pc, 8310108)
			local ok2, c2 = pcall(UGCBackpackSystemV2.GetItemCountV2, pc, 8310109)
			if (ok1 and (tonumber(c1) or 0) > 0) or (ok2 and (tonumber(c2) or 0) > 0) then
				showDot = true
			end
		end
	end
	self._petWheelRedDotWantShow = showDot
	if dot and IsMailDotObjectValid(dot) then
		pcall(function()
			dot:SetVisibility((showDot and self.bMenuExpanded ~= false) and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed)
		end)
	end
	self:RefreshCollapseToggleRedDot()
end

function OpenShop:BindPetWheelRedDot()
	local okEvt, UGCEventSystem = pcall(require, "Script.Common.Utils.UGCEventSystem")
	if okEvt and UGCEventSystem then
		UGCEventSystem:AddListener("Phase2StateSynced", self.RefreshPetWheelRedDot, self)
	end
	self:RefreshPetWheelRedDot()
	local pc = UGCGameSystem.GetLocalPlayerController()
	if pc then
		pcall(function()
			UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_RequestPhase2Sync")
		end)
	end
end

function OpenShop:UnbindPetWheelRedDot()
	local okEvt, UGCEventSystem = pcall(require, "Script.Common.Utils.UGCEventSystem")
	if okEvt and UGCEventSystem then
		UGCEventSystem:RemoveListener("Phase2StateSynced", self.RefreshPetWheelRedDot, self)
	end
end

--- 图鉴入口：绑定点击与红点监听（兼容 UButton/UImage，控件缺失时安全跳过）。
function OpenShop:BindPetDexEntry()
	BindEntryClickByName(self, "Button_PetDex", "_petDexBound", self.OnPetDexClicked)
	PetDexService.RegisterClientListener("OpenShopRedDot", function()
		self:RefreshPetDexRedDot()
	end)
	self:RefreshPetDexRedDot()
	if PetDexService.GetClientState() == nil then
		local pc = UGCGameSystem.GetLocalPlayerController()
		if pc then
			pcall(function()
				UnrealNetwork.CallUnrealRPC(pc, pc, "KHDRPC_Call", "ServerRPC_RequestPhase2Sync")
			end)
		end
	end
end

function OpenShop:UnbindPetDexEntry()
	PetDexService.UnregisterClientListener("OpenShopRedDot")
	self._petDexBound = false
end

--- 刷新图鉴红点：任一羁绊或里程碑可领取即亮（折叠时同步维护业务红点标记并联动折叠开关红点）。
function OpenShop:RefreshPetDexRedDot()
	local dot = ResolveOpenShopWidget(self, "Image_PetDexRedDot")
	local state = PetDexService.GetClientState()
	local show = false
	if state then
		show = PetDexService.HasClaimableReward(state) and true or false
	end
	self._petDexRedDotWantShow = show
	if dot and IsMailDotObjectValid(dot) then
		pcall(function()
			dot:SetVisibility((show and self.bMenuExpanded ~= false) and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed)
		end)
	end
	self:RefreshCollapseToggleRedDot()
end

--- 打开宠物图鉴 UI（WBP_PetDex），复用/防重打开。
local function openDex(self)
	local pc = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not pc then
		return nil
	end
	local existing = UIUtils.LoadedUIWidgets and UIUtils.LoadedUIWidgets["WBP_PetDex"] or nil
	if existing and UIUtils:IsWidgetValid(existing) then
		if existing._isClosing or existing.TaskReturnTicket then return nil end
		if existing.EnsureHudHidden then
			pcall(function() existing:EnsureHudHidden() end)
		end
		pcall(function() existing:SetVisibility(ESlateVisibility.Visible) end)
		if existing.RefreshAll then
			pcall(function() existing:RefreshAll() end)
		end
		return existing
	end
	local Cls = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath("Asset/UI/Dex/WBP_PetDex.WBP_PetDex_C"))
	if not Cls then
		ugcprint("【OpenShop+OnPetDexClicked】错误: 无法加载 WBP_PetDex 类")
		return nil
	end
	local ui = UserWidget.NewWidgetObjectBP(pc, Cls)
	if ui then
		UIUtils.LoadedUIWidgets["WBP_PetDex"] = ui
		if ui:AddToViewport(1000)==false then
			UIUtils.LoadedUIWidgets["WBP_PetDex"]=nil
			return nil
		end
	end
	return ui
end
function OpenShop:OnPetDexClicked(MyGeometry, MouseEvent)
	PlayEntryFeedback(self, "Button_PetDex")
	openDex(self)
	return nil
end

-- 任务中心只跳现有功能，不代点消费。原生菜单事件仍返回 nil。
function OpenShop:OpenTaskTarget(kind,tag)
	if self~=_G._OpenShopWidget or not require("Script.Common.UI.FullScreenHudGuard").IsTaskOwner(tag) then return nil end
	if kind=="wheel" then return openWheel(self) end
	if kind=="dex" then return openDex(self) end
	if kind=="talent" then return openTalent(self) end
	local key=kind=="entry" and "Button_MenuPetEntry" or kind=="reborn" and "Button_MenuPetPolish"
	if key then return PetMenuRouter.Open(self,kind,ResolveOpenShopWidget(self,key),tag) end
end

--- 打开神宠圣殿独立 UI（WBP_PetTemple），单实例防重打开。
function OpenShop:OnPetTempleClicked()
	PlayEntryFeedback(self, "Button_PetTemple")
	local PlayerController = STExtraGameplayStatics.GetFirstPlayerController(self)
	if not PlayerController then
		return nil
	end
	local existing = UIUtils.LoadedUIWidgets and UIUtils.LoadedUIWidgets["WBP_PetTemple"] or nil
	if existing and UIUtils:IsWidgetValid(existing) then
		if existing.EnsureHudHidden then
			pcall(function() existing:EnsureHudHidden() end)
		end
		pcall(function() existing:SetVisibility(ESlateVisibility.Visible) end)
		if existing.PlayEntranceMotion then
			pcall(function() existing:PlayEntranceMotion() end)
		end
		if existing.RefreshAll then
			pcall(function() existing:RefreshAll() end)
		end
		return nil
	end
	local TempleClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath("Asset/UI/Temple/WBP_PetTempleMain.WBP_PetTempleMain_C"))
	if not TempleClass then
		ugcprint("【OpenShop+OnPetTempleClicked】错误: 无法加载 WBP_PetTemple 类")
		return nil
	end
	local TempleUI = UserWidget.NewWidgetObjectBP(PlayerController, TempleClass)
	if not TempleUI then
		ugcprint("【OpenShop+OnPetTempleClicked】错误: 无法创建 WBP_PetTemple 实例")
		return nil
	end
	UIUtils.LoadedUIWidgets["WBP_PetTemple"] = TempleUI
	TempleUI:AddToViewport(1000)
	return nil
end

--- 刷新神宠圣殿红点：存在未满阶圣殿且当前绿洲币余额 ≥ 下一阶价格时亮起（折叠时同步维护业务红点标记并联动折叠开关红点）。
function OpenShop:RefreshPetTempleRedDot()
	local dot = ResolveOpenShopWidget(self, "Image_PetTempleRedDot")
	local pc = UGCGameSystem.GetLocalPlayerController()
	local showDot = false
	if pc then
		local coinBalance = 0
		if UGCCommoditySystem and UGCCommoditySystem.GetTicket then
			local okCoin, c = pcall(UGCCommoditySystem.GetTicket)
			if okCoin and tonumber(c) then
				coinBalance = math.max(0, math.floor(tonumber(c)))
			end
		end
		local okSvc, PetTempleService = pcall(require, "Script.Common.PetTempleService")
		if okSvc and PetTempleService then
			-- 业务层会把缺失数据补成 0 阶；红点只认已同步的合法阶数。
			local synced = pc._Phase2State and pc._Phase2State.TempleLevels
			local levels = PetTempleService.GetTempleLevels(pc)
			for _, def in ipairs(PetTempleService.TEMPLE_DEFINITIONS) do
				local curLv = levels[def.id] or 0
				local raw = type(synced) == "table" and tonumber(synced[def.id] or synced[tostring(def.id)])
				if raw == curLv and curLv < def.maxTier then
					local nextTierCfg = def.tiers[curLv + 1]
					if nextTierCfg and nextTierCfg.price and coinBalance < math.huge and coinBalance >= nextTierCfg.price then
						showDot = true
						break
					end
				end
			end
		end
	end
	self._petTempleRedDotWantShow = showDot
	local visibleNow = (showDot and self.bMenuExpanded ~= false) and true or false
	local prevVisible = (self._petTempleRedDotVisible == true)
	self._petTempleRedDotVisible = visibleNow
	if dot and IsMailDotObjectValid(dot) then
		pcall(function()
			dot:SetVisibility(visibleNow and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed)
		end)
		if visibleNow and not prevVisible and UIMotionKit and UIMotionKit.PlayRedDotPulse then
			pcall(function()
				UIMotionKit.PlayRedDotPulse(self, dot, { RepeatCount = 2 })
			end)
		end
	end
	self:RefreshCollapseToggleRedDot()
end

function OpenShop:BindPetTempleRedDot()
	local okEvt, UGCEventSystem = pcall(require, "Script.Common.Utils.UGCEventSystem")
	if okEvt and UGCEventSystem then
		UGCEventSystem:AddListener("Phase2StateSynced", self.RefreshPetTempleRedDot, self)
		UGCEventSystem:AddListener("TempleUpgraded", self.RefreshPetTempleRedDot, self)
	end
	self:RefreshPetTempleRedDot()
end

function OpenShop:UnbindPetTempleRedDot()
	local okEvt, UGCEventSystem = pcall(require, "Script.Common.Utils.UGCEventSystem")
	if okEvt and UGCEventSystem then
		UGCEventSystem:RemoveListener("Phase2StateSynced", self.RefreshPetTempleRedDot, self)
		UGCEventSystem:RemoveListener("TempleUpgraded", self.RefreshPetTempleRedDot, self)
	end
end

return OpenShop
