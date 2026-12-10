-- GrowthTaskSystem.lua - 【D 组·任务】逻辑（v5 策划 18 页）
-- 依赖：WorkAreaSystem.GetMaxUnlocked / GetBaseGold 算动态金币
-- 必须提供：
--   GrowthTaskSystem.GetDailyList(player) / GetWeeklyList(player) / GetGuideList(player)
--   GrowthTaskSystem.OnEvent(player, eventName, count)   -- 各系统上报进度
--   GrowthTaskSystem.Claim(player, taskId)             -- 仅服务端
local GrowthTaskSystem = {}
return GrowthTaskSystem
