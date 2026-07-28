---@class PercentTestUI_C:ObjectPositionWidget
---@field ProgressBar_42 UProgressBar
---@field TextBlock_42 UTextBlock
--Edit Below--
local PercentTestUI = { bInitDoOnce = false } 

-- 与宠物名称、称号 3DUI 使用相同的最大显示距离（厘米）
local UI_MAX_SHOW_DISTANCE = 3000

local function ApplyShowDistanceParams(self)
    pcall(function()
        if self.ParamInfo then
            self.ParamInfo.MaxShowDistance = UI_MAX_SHOW_DISTANCE
            self.ParamInfo.BBeOcclusionHide = false
            self.ParamInfo.BOutScreenHide = false
        end
        self.DistanceThreshold = UI_MAX_SHOW_DISTANCE
    end)
end

-- 客户端统一读取服务端同步的 WorkingPercent，本地缓存仅作为属性读取失败时的回退。
-- 按百分比整数变化记录进度，避免绑定属性每帧重复刷日志
local function LogDisplayProgress(self, source, progress, detail)
    -- 当前日志来源（同步属性或本地回退）
    local lastSource = self._LastDisplayProgressSource
    -- 上一次已记录的整数百分比
    local lastPercent = self._LastDisplayProgressPercent
    -- 本次需要记录的整数百分比
    local currentPercent = math.floor(progress * 100 + 0.5)

    if lastSource ~= source or lastPercent ~= currentPercent then
        self._LastDisplayProgressSource = source
        self._LastDisplayProgressPercent = currentPercent
        ugcprint(string.format("【PercentTestUI+GetDisplayProgress】source=%s progress=%.3f percent=%d detail=%s", source, progress, currentPercent, detail or ""))
    end
end

-- 读取打工进度：优先使用服务端同步属性，避免沿用旧的本地缓存
local function GetDisplayProgress(self)
    -- 当前进度条绑定的宠物对象
    local pet = self:GetTargetActor()
    -- 服务端同步的工作进度属性
    local value = nil
    -- 属性读取是否成功
    local readOk = false
    -- 最终用于显示的进度值
    local progress = 0

    if pet then
        readOk, value = pcall(function()
            return UGCAttributeSystem.GetGameAttributeValue(pet, "WorkingPercent")
        end)
        if readOk and value ~= nil then
            progress = math.max(0, math.min(tonumber(value) or 0, 1))
            LogDisplayProgress(self, "WorkingPercent", progress, string.format("raw=%s self=%s pet=%s", tostring(value), tostring(self), tostring(pet)))
            return progress
        end

        -- 只有属性读取失败时才使用本地缓存，避免第二轮打工沿用100%
        if pet._WorkProgress ~= nil then
            progress = math.max(0, math.min(tonumber(pet._WorkProgress) or 0, 1))
            LogDisplayProgress(self, "_WorkProgress", progress, string.format("attributeReadOk=%s value=%s self=%s pet=%s", tostring(readOk), tostring(value), tostring(self), tostring(pet)))
            return progress
        end
        LogDisplayProgress(self, "zero", progress, string.format("attributeReadOk=%s value=%s self=%s pet=%s", tostring(readOk), tostring(value), tostring(self), tostring(pet)))
    else
        LogDisplayProgress(self, "zero", progress, string.format("GetTargetActor=nil self=%s", tostring(self)))
    end
    return progress
end

function PercentTestUI:Construct()
	self:LuaInit();
	ApplyShowDistanceParams(self)
	
end

function PercentTestUI:Event_InitParamEnd()
    -- InitParam 会填充 ParamInfo，初始化后再次写入以确保距离裁剪生效。
    ApplyShowDistanceParams(self)
end


-- function PercentTestUI:Tick(MyGeometry, InDeltaTime)

-- end

-- function PercentTestUI:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:
function PercentTestUI:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	self.ProgressBar_42:BindingProperty("Percent", self.ProgressBar_42_Percent, self);
	self.TextBlock_42:BindingProperty("Text", self.TextBlock_42_Text, self);
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	-- [Editor Generated Lua] BindingEvent End;
end

function PercentTestUI:ProgressBar_42_Percent(ReturnValue)
	return GetDisplayProgress(self)
end

function PercentTestUI:TextBlock_42_Text(ReturnValue)
	return math.floor(GetDisplayProgress(self) * 100 + 0.5) .. "%"
end

-- [Editor Generated Lua] function define End;

return PercentTestUI
