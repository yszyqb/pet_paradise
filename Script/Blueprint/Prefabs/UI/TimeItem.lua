---@class TimeItem_C:UUserWidget
---@field CloseBtn UButton
---@field MonthTime UTextBlock
---@field SeanSonCard UTextBlock
---@field TextBlock_32 UTextBlock
---@field WorkIncome UTextBlock
--Edit Below--
local TimeItem = { bInitDoOnce = false, RefreshTimer = nil }

local TimeUtils = require("Script.Common.Utils.TimeUtils")

local function GetCurrentTimeSec()
    return TimeUtils.GetCurrentTimeSec()
end

function TimeItem:Construct()
	self:LuaInit()
	-- ugcprint("[TimeItem+Construct] 开始刷新计时器")
	self:StartRefresh()
end

function TimeItem:Destruct()
	-- ugcprint("[TimeItem+Destruct] 清理计时器")
	self:StopRefresh()
end

function TimeItem:StartRefresh()
	self:StopRefresh()
	-- ugcprint("[TimeItem+StartRefresh] 创建计时器，间隔1秒")
	self.RefreshTimer = UGCGameSystem.SetTimer(self, function()
		-- ugcprint("[TimeItem+TimerTick] 计时器触发")
		self:RefreshDisplay()
	end, 1, true)
	self:RefreshDisplay()
end

function TimeItem:StopRefresh()
	if self.RefreshTimer then
		-- ugcprint("[TimeItem+StopRefresh] 清除计时器")
		UGCGameSystem.ClearTimer(self, self.RefreshTimer)
		self.RefreshTimer = nil
	end
end

function TimeItem:RefreshDisplay()
	
	local playerPawn = UGCGameSystem.GetLocalPlayerPawn()
	if  playerPawn then
		-- ugcprint("playerPawn有效")
		else
			-- ugcprint("playerPawn为nil")
	end

	local nowSec = GetCurrentTimeSec()
	-- ugcprint("[TimeItem] nowSec=" .. tostring(nowSec))
	-- ugcprint("[TimeItem] playerPawn=" .. tostring(playerPawn))
	-- 月卡剩余天数（截止时间戳 - 当前时间）
	
	local monthDay = UGCAttributeSystem.GetGameAttributeValue(playerPawn, "MonthlyCard")
	local monthDeadline = monthDay>0
	-- ugcprint("[TimeItem] MonthlyCardTime=" .. tostring(monthDeadline) .. ", nowSec=" .. tostring(nowSec) .. ", 是否激活=" .. tostring(monthDeadline > nowSec)
	-- .."monthcard:"..UGCAttributeSystem.GetGameAttributeValue(playerPawn, "MonthlyCard"))
	if monthDay > 0 then
		-- local remainingDays = math.ceil((monthDeadline - nowSec) / 86400)
		self.MonthTime:SetText("月卡剩余天数:"..tostring(math.ceil(monthDay)) .. "天")
	else
		self.MonthTime:SetText("未激活")
	end

	-- 季卡剩余天数（截止时间戳 - 当前时间）
	
	local seasonDay = UGCAttributeSystem.GetGameAttributeValue(playerPawn, "SeasonalCard")
	-- ugcprint("[TimeItem] SeasonCardTime=" .. tostring(seasonDay) .. ", nowSec=" .. tostring(nowSec) .. ", 是否激活=" .. tostring(seasonDay > nowSec))
	if seasonDay > 0 then
		self.SeanSonCard:SetText("季卡剩余天数:"..tostring(math.ceil(seasonDay)) .. "天")
	else
		self.SeanSonCard:SetText("未激活")
	end

	-- 打工收益卡剩余秒数（截止时间戳 - 当前时间）
	local incomeDeadline = UGCAttributeSystem.GetGameAttributeValue(playerPawn, "WorkIncomeTime") or 0
	if  incomeDeadline > nowSec then
		local remainingSec = incomeDeadline - nowSec
		local totalMinutes = math.ceil(remainingSec / 60)
		local hours = math.floor(totalMinutes / 60)
		local minutes = totalMinutes % 60
		self.WorkIncome:SetText(string.format("打工收益卡:%d时%d分", hours, minutes))
	else
		self.WorkIncome:SetText("未激活")
	end

	-- 打工翻倍卡剩余次数
	local workDouble = UGCAttributeSystem.GetGameAttributeValue(playerPawn, "WorkDouble") or 0
	-- ugcprint("[TimeItem] WorkDouble=" .. tostring(workDouble))
	if workDouble and workDouble > 0 then
		self.TextBlock_32 :SetText("打工翻倍卡剩余次数:"..tostring(math.ceil(workDouble)) .. "次")
	else
		self.TextBlock_32 :SetText("未激活")
	end
end


-- [Editor Generated Lua] function define Begin:
function TimeItem:LuaInit()
	if self.bInitDoOnce then
		return
	end
	self.bInitDoOnce = true
	self.CloseBtn.OnClicked:Add(self.CloseBtn_OnClicked, self)
end

function TimeItem:CloseBtn_OnClicked()
	self:SetVisibility(ESlateVisibility.Collapsed)
	self:Destruct()
end

-- [Editor Generated Lua] function define End;

return TimeItem
