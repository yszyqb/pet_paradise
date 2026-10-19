-- GamePart 公共访问与安全调用工具：集中维护跨模块重复的排行榜 GamePart 查询与 pcall 包装。
local GamePartAccessor = {}

--- 获取排行榜管理 GamePart 的全局 Actor。
--- @return AActor|nil rankingListGlobalActor 排行榜管理全局 Actor；GamePart 未加载时返回 nil。
function GamePartAccessor.GetRankingListGlobalActor()
  if not UGCGamePartSystem or not UGCGamePartSystem.IsGamePartLoaded then
    return nil
  end
  local loadedOk, loaded = pcall(UGCGamePartSystem.IsGamePartLoaded, "RankingListManager")
  if not loadedOk then
    ugcprint("【GamePartAccessor+GetRankingListGlobalActor】错误: IsGamePartLoaded调用失败, Error=" .. tostring(loaded))
    return nil
  end
  if not loaded then
    return nil
  end
  local actorOk, actor = pcall(UGCGamePartSystem.GetGamePartGlobalActor, "RankingListManager")
  if not actorOk then
    ugcprint("【GamePartAccessor+GetRankingListGlobalActor】错误: GetGamePartGlobalActor调用失败, Error=" .. tostring(actor))
    return nil
  end
  return actor
end

--- 安全执行回调函数，并在失败时返回默认值。
--- @param callback function 需要受 pcall 保护的回调函数。
--- @param defaultValue any 回调失败时返回的默认值。
--- @return any result 回调成功时返回执行结果，失败时返回 defaultValue。
--- 说明：该函数会被高频路径复用，不在内部打印日志，由调用方记录失败上下文，避免日志刷屏。
function GamePartAccessor.TryCall(callback, defaultValue)
  local ok, result = pcall(callback)
  if ok then
    return result
  end
  return defaultValue
end

return GamePartAccessor
