## UI 动效实现（2026-09-17 起）

- 工程统一动效库：`Script/Common/UI/UIMotionKit.lua`（仅客户端，基于官方 `UGCTweenSystem`）。新增界面动效一律调用它，不得再自建逐帧 Tick 插值；`UIAnimationManager` 视为遗留（仅 `TipsUI` 引用）。
- 令牌/量值集中在库内 `DEFAULT_TOKENS` / `DEFAULT_METRICS`，调用点禁写裸数字；接入 `MotionConfigTable` 时由配置加载器调用 `UIMotionKit.ApplyConfig`。
- 控件销毁（`Destruct` / `RemoveFromViewport`）前必须 `UIMotionKit.Release(self)`，否则句柄悬挂。
- 数值类动效终点必须是服务端权威值，客户端只做展示插值。

## 改工程文件的可靠流程（本机工具行为）

- 编辑/替换工程文件后，必须从磁盘重读核对（统计关键串出现次数），不能只信「编辑成功」的返回；本轮出现过报成功但未落盘的情况。
- 批量或串行多处改动时，改用 Python 补丁脚本：精确串替换 + 每项命中数断言 + 写回后复核；随后跑 `luaparser` AST 解析（本机 Python312 已装）做语法验收。
- 转换 `.uasset` → JSON 必须显式传 `--output`，否则默认写进 `raw/IslandAuctionKing/_JsonOutput` 并清理该目录下的「过期」文件。

- **UIMotionKit 点击链两条硬约束（2026-09-18 Round3 定）**：
  1. 多相位动效必须在**完成回调内串行**创建，禁止同一 Key 同步连发（后一相位的 `KillByKey` 会杀掉前一相位）；
     `BindCompletion` 委托已先把 Group 从 `_UIMotionGroups` 摘除，故串行创建不会自 Kill。
  2. 凡「有明确终值」的链（点击反馈等），创建时必须传 `Terminal = { Widget = ..., Scale = 1.0 }`，
     由 `KillGroup` 在被打断时兜底写回，杜绝控件停在中间缩放值。
- `PlayAttention` 的键已带 `ExtraKey`；调用方传 `{ ExtraKey = "xxx" }` 才能真正隔离不同控件。
- **动效「回到原来大小」一律走基准缩放，禁止写死 1.0（2026-09-18 Round4 定）**：
  蓝图里 UMG 控件的设计时 `RenderTransform.Scale` 常常 != 1.0（TianFu 8 个天赋图实测 1.75），
  复位到 1.0 会把控件压到原尺寸 57% 且永不恢复。
  流程：先 `UIMotionKit.SetBaseScale(控件, 蓝图设计值)` 登记 → 调用
  `PlayButtonTap(..., BaseScale)` / `PlayAttention(..., { BaseScale = ... })` /
  `ResetWidgetRender(控件, BaseScale)` 显式传基准（不依赖绑定时机）。
  查设计值：`UAssetToJsonConverter.exe --mode convert --project <工程根> --output <备份目录>\_JsonOutput`，
  再解析对应 UI 蓝图 JSON 的 `Exports[].Data[].RenderTransform.Scale`。
- **两条动效误用禁忌（2026-09-18 实测）**：① `PlayGuideSpotlight` 的 `Options.MaskWidget` 只能传独立遮罩控件，传面板背景会让整个面板停在 0.6 不透明度（库内不复位）；② `PlayLoadingProgress` 的第一个文本参数会被 `%d%%` 覆盖，业务文本（如「第 1 / 8 步」）禁止传入。

## 区域传送与触发盒（2026-09-18 实测）

- 护理/游乐类区域的 `BoxComponent` 极小：清洗区 `QLQY_11` 半长 (25,25,32)、喂食区 `WSQY_18` (25,25,32)、摩天轮 `YLQY_MoTianLun_8` (25,25,32)，打工区系列只有 (16,16,32)。
- 因此**任何传送坐标都必须落在盒心水平 ±25 以内**，多人分散偏移也必须 < 盒半长（`CF_KHDRPC` 现用 `SPACING=20` + `TUTORIAL_TELEPORT_MAX_OFFSET=20` 钳制）。超出即不触发 `OnComponentBeginOverlap`，区域入口按钮不会出现。
- 改区域坐标前用 MCP 取盒心：`ue_py` 里 `world.all_actors()` → `a.Box.get_world_location()` / `a.Box.BoxExtent`（`ue_py` 为纯查询，无需 PRV plan）。
- 打工区在子关卡 `/pet_paradise/dagongquyu`，编辑器未加载时 `all_actors()` 取不到，需先加载再核对。

## DS 生命周期与会话结束（2026-09-21 定）

- **平台不提供换房/续房接口**：全库检索 `换房/换局/ChangeRoom/续房` 0 命中。DS 默认有效时长 **30 分钟**，由平台控制，只能向官方运营申请调整。
- DS 关闭后客户端**必须**调 `UGCGameSystem.DisconnectClient()`（官方 Wiki `272` 第 4 步），否则弹「无法连接到服务器」。本项目下发链路：`UGCGameState.HandleDSCloseNotify` → `FWDRPC_Call / ClientDisconnectForGameEnd` → `DisconnectClient`。
- `UGCGameSystem.GameOver()` 是**服务端**接口，会把玩家强行踢出 DS 返回大厅；调用顺序必须在 `DisconnectClient` 下发之后。
- **`GetDSRemainingTime()` 开局可能瞬时返回 0**：轮询侧不得直接以「<= 0 即关服」，必须加「曾读到正数 + 连续 N 次非正」门槛；官方 `DSCloseNotify` 事件是权威信号，免门槛。常量 `UGCGameState.DS_ZERO_STREAK_BEFORE_CLOSE`。
- **排行榜模板全局 Actor `RankingListManager` 随 DS 重建**，匿名/隐私等配置归默认 0（默认非匿名）。跨局需要保留的排行榜配置必须自己落存档：本项目走 `Script/Common/Utils/RankPrivacyHelper.lua`（存档键 `RankListPrivacyState`），钩子在 `ControllerExitGame.SaveAllPlayerArchive` 与 `PlayerLogin:Execute`。
- **卡类道具一律 `Consumable=false`**（官方 Wiki `20101` 第 392-410 行：仅 `Consumable=true` 才由 `SuperClass.OnUseV2` 自动扣）。因此任何「使用消耗」都必须显式 `UGCBackpackSystemV2.RemoveItemV2` 并回读确认；「双扣」猜测已两次证伪。
- **礼包类物品**（`CustomType == "GiftPackage"`）在 V2 背包中应隐藏「使用」按钮（`CheckUse` 返回 false），只保留「打开礼包」入口。
- **排行榜匿名写入在缺 `AreaID` 的环境会被服务端丢弃（2026-09-21 实测）**：DS 日志 `[RankingListManagerGamePart] Server_SetRankListPrivacy AreaID is Nil`（启动时伴随 `Warning: No rank_module_switch_info`）。此时引擎 `SetRankListPrivacy` / `GetRankListPrivacyByUID` 恒返回 0，官方 `UGC_RankingList_Set_Popup_UIBP:InitUI` 每次打开都读引擎值 → 必然显示「关闭」。`AreaID` 无任何工程侧/官方 API 可设（官方 API 索引与文档检索 0 命中）。
  - 应对：匿名状态改由工程侧权威（`RankPrivacyHelper.LocalStates` 缓存 + 玩家存档 `RankListPrivacyState`）承担展示与持久化；引擎写入照发，未落地只记错误日志，不伪造平台成功。社区档案帖 2130 称该类问题「外研线有、正式服没有」。
  - **向官方 ExtendResource 脚本注入 `local` 函数时，插入点必须早于第一个调用方**：Lua 局部函数先声明后使用，插到文件末尾会让前面函数体里的引用解析成全局 nil（`attempt to call a nil value`）。
  - `ExtendResource/RankingList/*` 属官方资源包，重新下载模板会覆盖本地补丁；本包已因「项6 匿名入口可见性」与「匿名状态桥接」改过两处。
