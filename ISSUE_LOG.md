# Issue Log

用于记录项目运行、UI、数值和交互问题。每条记录包含现象、原因、修改和验证状态。

## 2026-07-27 MainHelpUI 三个按钮无法打开详情 UI

- 现象：点击 MainHelpUI 的三个帮助按钮没有显示对应详情界面。
- 原因：详情加载函数位于模块级作用域，却使用未传入的 `self` 获取玩家控制器。
- 修改：传入主界面实例；补充按钮绑定、路径、类加载、实例创建、视口和图片加载日志。
- 状态：已修复，Lua 语法检查通过，待 PIE 验证。

## 2026-07-27 宠物打工进度条不增长

- 现象：客户端打工进度缓存在增长，但进度条一直显示 0。
- 原因：实际使用的 `PercentTestUI` 只读取服务端 `WorkingPercent`，忽略了客户端 `_WorkProgress`。
- 修改：服务端同步值和客户端缓存同时存在时取较大值显示。
- 状态：已修复，Lua 语法检查通过，待 PIE 验证。

## 2026-07-27 玩家伤害加成未进入伤害计算

- 现象：玩家属性 `PlayerDamageRateAdd` 未影响攻击伤害。
- 原因：统一伤害计算只使用战力或武器原始伤害，没有读取该属性。
- 修改：增加 `1 + PlayerDamageRateAdd / 100` 伤害乘区。
- 状态：已修复，Lua 语法检查通过，待 PIE 验证。

## 后续记录格式

## YYYY-MM-DD 问题标题

- 现象：
- 原因：
- 修改：
- 状态：

## 2026-07-27 打工宠物随玩家传送

- 现象：宠物处于打工状态时，玩家进入游乐设施或传送流程，打工宠物也被附着并随玩家移动。
- 原因：游乐设施附着入口无条件读取 `PC._currentPetActor`，未校验宠物 `Behavior`。
- 修改：`RidePetSelector.GetSelectedPetActor(PC, true)` 在附着入口仅允许 `Behavior=1` 的跟随宠物；下车分离流程保留默认读取，确保已附着宠物可正常解除。
- 状态：已修改，待 PIE 验证。

## 2026-09-16 四个养护道具恢复量被拉满到上限

- 现象：基础干粮、精致罐头、便捷毛刷、柔顺喷雾使用后将宠物状态恢复到上限 100，而不是配置表的 10/15/10/15 点。
- 原因：`CF_KHDRPC` 的 `RestoreAttributes` 分支统一走 `RestorePetStatusToMax`，按宠物上限拉满，未按配置表点数增量恢复。
- 修改：`BatchUseItemConfig` 四个道具新增 `RestoreValuePerItem`；`CF_KHDRPC` 新增 `AddPetStatusByValue`/`AddPetStatusAndNotify`，按配置点数恢复并截断到上限，未配置点数的道具保持原行为。
- 状态：已修改，语法自检通过，待 PIE 验证。

## 2026-09-16 粪便清理卡无法使用

- 现象：使用粪便清理卡（8310014）无预期效果。
- 原因：`HelpLienCard.OnUseV2` 误调用 `ActivateWorkIncomeCard`，实际激活的是打工收益卡；`BatchUseItemConfig` 还把该卡配成"恢复清洁度"，与 `UGCBattleItem` 描述（24 小时自动清理、不扣金币、不降清洁度）不符。
- 修改：`WorkTimedCardHelper` 新增粪便清理卡限时卡（存档 key `ShitAutoCleanCardEndTime`）与 `IsShitAutoCleanActive` 查询接口；`HelpLienCard` 改为激活该卡；`CF_KHDRPC` 新增对应结算分支。
- 状态：已修改，语法自检通过；自动清理的生效判断仍需在"宠物拉屎"逻辑中接入 `IsShitAutoCleanActive`，该逻辑本轮未定位到。

## 2026-09-16 月卡持续时间减半且每月只发一次奖励

- 现象：打工月卡持续时间错误、每日奖励不到账。
- 原因：`MonthlyCardAndSeasonCard` 与 `PlayerGetMSCard` 同日各扣 1 天；前者条件写成 `NowDateInfo.day == 1`，且发放物品 8310009 与 `PlayerGetMSCard` 的 8310012+8310005 不一致。
- 修改：`MonthlyCardAndSeasonCard` 移除月卡分支，月卡每日奖励与天数扣减统一由 `PlayerGetMSCard` 处理。
- 状态：已修改，语法自检通过，待 PIE 验证。
- **2026-09-17 复盘更正**：该条目的原因描述（两处同日各扣 1 天）属**推断**，未经日志证实。全量日志显示 `MonthlyCardAndSeasonCard:Execute` **从未执行**（0 次打印，且不在 `battlemodulerequire` 加载清单内），故「减半」不是运行期事实。真正残留在月卡购买分支与季卡整条链路上，见下条。

## 2026-09-17 月卡/季卡持续时间错误 + 每日领取奖励不到账（第二轮）

- 现象：打工月卡持续时间错误、月卡每日奖励不到账；打工季卡持续时间错误、季卡每日奖励不到账。
- 原因（两组，均有一手日志证据）：
  1. **购买当天被当作「已消耗日」且用礼品顶替每日奖励**：月卡购买分支 `NewMonthlyCard = NewMonthlyCard - 1`（30→29，日志 `MonthlyCard=29.0`）并发放每月礼包 `8310012+8310005` 顶替当日每日奖励，`MonthlyCardGetTime` 置为今天后 `8310009 全能营养剂` 当日不再发放；季卡购买分支 `NewSeasonalCard = NewSeasonalCard - 1`（90→89，日志 `SeasonalCard=89.0`）且只调 `GrantDailyOfflineIncomeHours`，**漏发当日 `8310013 完美打工卡`**。
  2. **季卡每日逻辑所在的 Action 从未加载**：`MonthlyCardAndSeasonCard.lua` 是季卡天数按天递减与每日权益的唯一实现，但不在 `battlemodulerequire` 加载清单（gamemode 仅加载 ControllerExitGame/ExpLevelUp/PetActorDic/PlayerExitGame/PlayerGetMSCard/PlayerLogin/StatusChange），全量日志 `【MonthlyCardAndSeasonCard+Execute】` 与 `GrantDailyPerfectWorkCard` 均 **0 次** → 季卡天数永不递减（永不到期）、每日完美打工卡与每日离线托管永不发放。
  - 排除项：`LogBasic: Warning: Actor Lua file .../MonthlyCardAndSeasonCard.lua can't find correspond Bluepirint` 对全部 274 个 Lua 文件各打一次，属启动期统一扫描提示，**不能**作为未挂载证据。
- 修改：`PlayerGetMSCard.lua` 5 处 —— ①月卡购买当天改发 `8310009×Count`；②移除月卡购买当天 `-1`；③每月礼包 `8310012/8310005` 收紧为「仅购买当天为每月1日且自然月去重键未命中」；④季卡购买当天改用 `GrantDailyBenefits`（补 `8310013`）并移除 `-1`；⑤`Execute` 末尾新增季卡每日分支（跨日 `-1` → `SaveCardArchivePatch("DailySeasonalCard")` → `GrantDailyBenefits` → `OnSeasonalCardChanged`，带 `GameState` 空值保护与 `pcall`）。`MonthlyCardAndSeasonCard.lua` 页首写入迁移说明（保留仅为兼容，与 `Execute` 靠 `SeasonalCardGetTime` 日期互斥）。`SeasonCardBenefitConfig.lua` 商品描述长度校验由「字节数」改为「UTF-8 字符数」（48 字符的中文文案 = 118 字节，原来每次打开商城都误报「超过 60 字符上限」）。
- 状态：Lua 侧 10 项补丁命中/回读复核通过，`luaparser` AST 全通过，残留检查 0；待 PIE 验证。取证与补丁脚本见备份目录 `D:\知识库\和平精英绿洲起源\备份\pet_paradise\20260917_月卡季卡权益排查\`。
- 本轮已定口径（均已实现，非待办）：①**购买当天不扣天**，30/90 天有效期完整（= 购买日 + 后续 29/89 天）；②**购买当天发当日每日奖励**（月卡 `8310009` ／ 季卡 `8310013` + 离线托管），不再用礼品顶替；③**月卡每月礼包 `8310012/8310005` 只在每月1日发**（依据 `UGCObject.1020.ItemDesc` 只承诺每日营养剂）；④**季卡每日逻辑不再依赖未挂载的 `MonthlyCardAndSeasonCard`**，原脚本保留仅为兼容、不必挂入动作表。
- 顺带更正：MCP 回读确认 `UGCObject` 行 1021 `ItemDesc` **已是**含每日权益的新文案（`打工收益卡+高级托管卡各1；收益永久+50%、经验+60%；每日送完美打工卡1张+离线托管8小时`，48 字符），无需再改；先前依据工程内 `_JsonOutput` JSON 得出的「配置表未同步」结论属**过期快照误导**，已更正。

## 2026-09-16 五人同进对局异常

- 现象：5 名玩家同时进入对局时异常。
- 原因：`UGCGameMode.lua` 硬编码 `TARGET_PLAYER_COUNT = 4`，第 5 人被判为超员，反复触发 `StopPlayerJoin` 与补人申请。
- 修改：`TARGET_PLAYER_COUNT` 改为 5，新增 `MAX_PLAYER_COUNT = 5` 表达上限语义。
- 状态：已修改，语法自检通过，待 PIE 验证。

## 2026-09-16 剩余助力次数退出重进被刷新

- 现象：助力次数用尽后退出重进，次数被恢复为上限。
- 原因：`PlayerExitGame` 的默认值保护把 `<= 0` 一律视为读取失败，`BoostNum` 的合法 0 被旧存档值或默认值 10 覆盖。
- 修改：新增 `PlayerAttributeZeroAllowedMap = { BoostNum = true }` 与 `IsZeroValueAllowed`，三处默认值兜底判断排除允许 0 的属性。
- 状态：已修改，语法自检通过，待 PIE 验证。

## 2026-09-16 配置表文案与实现不一致（等级升级礼包、天赋简介）

- 现象：等级升级礼包背包描述写成"等级经验卡 10000"；天赋 DGSY 简介写成"每一等级宠物打工收益提升%"，缺少数值。
- 原因：`UGCBattleItem` 8310010 描述与 `UGCGiftPack→UGCDrop` 实际发放内容不符；`TianFu` 表 DGSY 的 Introduction 漏写百分比（Lua 侧增量已是 0.05，实际效果正确）。
- 修改：通过 MCP 将 8310010 的 `ItemDetails` 改为"等级经验卡 中 + 打工收益卡 1 张"；TianFu 表 DGSY 的 Introduction 改为"每一等级宠物打工收益提升5%"。均已回读校验。
- 状态：已修改并回读校验通过，待 PIE 验证。

## 2026-09-17 宠物清理卡（8310014）效果未生效且各处名称不一致

- 现象：使用宠物清理卡后无任何可感知效果；同一道具在道具表/掉落表/商店表叫"粪便清理卡"，在金币商店表与 UI 里叫"宠物清理卡"。
- 原因：
  1. `WorkTimedCardHelper.IsShitAutoCleanActive` 上一轮已提供查询接口，但工程内没有任何调用点，卡片激活后不影响任何结算。
  2. `Pet:StatusChange` 的清洁度扣减（含 `CleanTimer` 每 10 秒 -0.1 的自然衰减）未做卡片校验，玩家感知不到"宠物拉屎自动清理、不降清洁度"。
  3. `CF_KHDRPC` 的 `ShitAutoCleanSecondsPerItem` 分支调用 `ActivateShitAutoCleanCard(PlayerPawn)` 未传时长，只能落到默认 24 小时，批量使用时长不随数量累加。
  4. `HelpLienCard.OnUseV2` 硬编码 `24 * 60 * 60`，未取 `BatchUseItemConfig` 的配置值，也没有任何成功/失败提示。
  5. 8310014 的 `ItemHandlePath` 为 `HelpLienCard_C`，`CommonCleaningltemFragment` 并未挂在该道具上（该 Fragment 在 8310017 行），因此 `HelpLienCard.OnUseV2` 是唯一权威入口，不存在重复激活。
- 修改：
  1. `Pet.lua` 新增 `IsPetCleanCardActive`，在 `StatusChange` 服务端分支、上限裁剪之前拦截 `Cleanliness` 的负值变化（含清洁度自然衰减与打工扣减），命中时直接返回 true 并打印跳过日志。
  2. `CF_KHDRPC` 该分支改为 `ActivateShitAutoCleanCard(PlayerPawn, addSeconds)`，`addSeconds = ShitAutoCleanSecondsPerItem * effectUseCount`，并按成败推送统一提示。
  3. `HelpLienCard` 改为从 `BatchUseItemConfig.GetConfig(WorkTimedCardHelper.PET_CLEAN_CARD_NAME)` 取时长，新增 `GetBackpackOwner`/`NotifyUseResult`，使用结果通过 `ClientShowTiShi` 反馈给玩家。
  4. `WorkTimedCardHelper` 新增 `PET_CLEAN_CARD_NAME`/`PET_CLEAN_CARD_ACTIVE_TIP`/`PET_CLEAN_CARD_FAIL_TIP` 三个常量，所有入口禁止另写一份文案。
  5. 文本统一为"宠物清理卡"（旧名只作兼容别名保留）：`UGCBattleItem` 8310014 `ItemName`、`UGCObject` 1011 `ItemName`、`UGCShop` 9000010 `ProductName`、`HelpLienCard` CDO `ItemName` 均通过 MCP 写入并回读；`CoinShop` CWQLK 与 `ShanDian_DJJB` UI 原本已是"宠物清理卡"。
- 状态：Lua 侧 luaparser AST 解析全通过；数据表与蓝图已 MCP 写入并回读为"宠物清理卡"；待 PIE 验证。

## 2026-09-17 四类卡（完美打工卡/经验卡/打工翻倍卡/扫荡卡）跨局丢失兜底从未生效

- 现象：四类卡跨局（退出重进）后数量归零；`BackpackArchiveHelper` 兜底代码已存在但不起作用。
- 根因（DS TagLog 实测，2026-09-17 多次 PIE 均复现）：
  1. `BackpackArchiveHelper.SnapshotBackpack` 用 `UGCBackpackSystemV2.GetAllItemDefineIDsV2(owner)` 枚举背包，但该接口在 Lua 侧返回值**不是 table**，日志为
     `【BackpackArchiveHelper+SnapshotBackpack】错误: 获取物品实例列表失败, Error=userdata: 0x7f62471080a8`。
  2. `type(defineIDs) ~= "table"` 恒真 → 快照恒返回 nil → 存档 `PlayerBackpack` 字段从未写入。
  3. 登录侧因此恒走 `【BackpackArchiveHelper+RestoreBackpackFromArchive】分支: 存档无背包快照，跳过恢复` → 四类卡 100% 丢失。
  4. 官方 API 文档中 `GetAllItemDefineIDsV2` 的 Return 类型为空（未标注），不可假定为 Lua table。
- 修改（仅动 `Script\Common\Utils\BackpackArchiveHelper.lua`，不影响其他道具）：
  1. 新增 `SnapshotAllowlist(owner)`：按白名单固定 ID 逐个调用 `GetItemCountV2`（该接口在 `CF_KHDRPC.ServerReceiveUseItem`、`BackpackCapacityHelper` 中长期稳定可用），不再依赖枚举接口。
  2. 白名单补齐扫荡卡三个 ID：`8310062 / 8310070 / 8310071`（三条 `UGCBattleItem` 行 ItemName 均为"扫荡卡"，ItemHandlePath 均为 `SDK.SDK_C`，原先只覆盖 8310071）。
  3. `PersistMode = "all"` 分支显式报错返回（该分支依赖枚举接口，当前不可用），保留 `off` 与 `allowlist`。
  4. 存档/读档两侧日志补打快照明细（`ItemID=Count;...`），便于回归直接从日志核对。
  5. 道具数量读取失败时不写入该 ID（禁止用 0 覆盖误判为"已用完"）。
- 已知未覆盖风险：
  1. 快照只在 `ControllerExitGame.SaveAllPlayerArchive`（整局幂等一次的最终存档）写入；局中获得卡后若 DS 崩溃/强退未触发 EndPlay，快照停留在上局值 → 本局新增仍会丢。
  2. `MergeBackpackIntoArchive` 在 Pawn 失效时保留旧快照（安全，不会清空）。
  3. 恢复侧最多重试 5 次 × 1 秒，超时跳过但快照保留，下次登录继续补发（非永久丢失）。
  4. `WorkMult:OnUseV2` 传 `PlayerController` 给 `RemoveItemV2`，与全局 `PlayerPawn` 口径不一致（官方签名 `Player` 标注为 `PlayerPawn | PlayerController`，两者皆可）。**「双扣」猜测已证伪**：`UGCBattleItem` 中 8310012/8310013/8310006-8/8310062/8310070/8310071 的 `Consumable` 均为 `False`，官方不自动扣，显式 `RemoveItemV2` 必要且只扣一次；依据官方 Wiki `20101_物品编辑器.md` 第 392-410 行（消耗品模板才由 `SuperClass.OnUseV2` 扣减）。回归时确认一次使用恰扣 1 张。
  5. 完美打工卡效果存宠物属性 `WorkPerfectCard`（到期时间戳），跨局依赖宠物存档，不在本次道具数量修复范围。
- 状态：luaparser AST 解析通过；关键串已从磁盘回读复核；**待重新调试 PIE 验证**。

## 2026-09-21 实机测试五连问题（房间时长/匹配闪退/清理卡不扣除/匿名重置/礼包按钮）

- 备份：`D:\知识库\和平精英绿洲起源\备份\pet_paradise\20260921_bugfix_5issues\`（改前原文件 + API 查证输出）。
- 公共查证：官方 Wiki `272_游戏结束时的逻辑处理.md`（DS 默认有效时长 30 分钟、`GetDSRemainingTime`/`SetDSCloseNotify`/`GameOver`/`DisconnectClient` 用法）；官方 API `UGCGameSystem.md`（`GameOver` 会把玩家强行踢出 DS 返回大厅；`DisconnectClient` 若不调用客户端会弹「无法连接到服务器」）；官方文档全库检索 `换房/换局/ChangeRoom/续房` **0 命中**。

### 1. 房间服务器时间挂满后显示断开链接退出游戏，未换房

- 现象：进入玩法挂机约 30 分钟后客户端提示断开链接并退出游戏，未进入新的房间。
- 原因（项目实测 + 官方依据）：`CF_FWDRPC.ClientDisconnectForGameEnd`（客户端 `UGCGameSystem.DisconnectClient()`）早已实现但**全工程无任何调用点**，`UGCGameState:HandleDSCloseNotify` 只做存档 + `UGCGameSystem.GameOver()`；官方 Wiki 272 第 4 步明确「DS 关闭后需在客户端调用 DisconnectClient，否则客户端会弹出无法连接到服务器的报错」，与实机「断开链接」表现一致。
- 修改：`UGCGameState.HandleDSCloseNotify` 在调用 `GameOver()` 之前，向所有在线控制器下发 `FWDRPC_Call / ClientDisconnectForGameEnd`（带有效性校验与成败日志），复用已有客户端处理器。
- 官方未提供「换房」接口；DS 有效时长由平台控制（默认 30 分钟，可向官方运营申请调整）。本次只保证客户端干净返回大厅，**是否需要在 DS 到期时自动重新匹配属于平台能力，需向官方生态经理确认**。
- 状态：已修改，AST 通过，待 PIE 验证。

### 2. 【偶现】匹配加载后闪退回和平大厅，再次匹配显示「在游戏中」

- 现象：两台设备匹配，加载后闪退回大厅；再次匹配提示已在游戏中。
- 原因（推断，尚未拿到日志证实）：`UGCGameState.BroadcastServerRemainingTime` 旧逻辑为 `remainingSeconds <= 0` 即调用 `HandleDSCloseNotify(0)` → 存档 + `GameOver()`，而 `ReceiveBeginPlay` 在服务端开局第一帧就调用了一次该函数（无 override，直接读 `UGCGameSystem.GetDSRemainingTime()`）。若开局瞬时读到 0（DS 剩余时间信息未就绪），开局阶段就会立刻结束对局并踢人，表现与「加载后闪退回大厅」一致，且偶现符合竞态特征。
- 修改：新增关服判定门槛——轮询来源要求「曾读到过正数剩余时间（证明接口可用）+ 连续两次读到非正数」；官方 `DSCloseNotify` 事件来源（权威信号）不受门槛限制；未达门槛时只同步剩余时间不清服，并打印门槛状态。开局初始化三个门槛字段。
- 待验证：若修复后仍复现，则「再次匹配显示在游戏中」属平台侧匹配状态未释放，需官方核查；取证看 `【UGCGameState+BroadcastServerRemainingTime】` 与 `【UGCGameState+HandleDSCloseNotify】` 日志。
- 状态：已修改，AST 通过，待 PIE/双机验证。

### 3. 宠物清理卡使用不扣除道具，可重复使用

- 现象：使用宠物清理卡后数量不减，可无限重复使用。
- 原因（项目实测 + 官方依据）：8310014 的 `ItemHandlePath` 为 `HelpLienCard_C`，其 `OnUseV2` 只做 `ActivateShitAutoCleanCard`（限时权益续期），**全程没有任何扣除调用**；`UGCBattleItem` 中该行 `Consumable=false`，引擎不会自动扣（与 2026-09-17 已证伪「双扣」的结论同口径），因此必然可无限重复使用。
- 修改（仅 `HelpLienCard.lua`）：新增 `ConsumeCleanCard`（服务端 `HasAuthority` 校验 → 扣除前库存读取 → `UGCBackpackSystemV2.RemoveItemV2` → 扣除后回读确认 `removedCount>=1`）与 `ResolveCleanCardItemID`（取 `DefineID.TypeSpecificID`，异常回退 8310014）；`OnUseV2` 改为**先扣后效**，扣除未确认则不激活并提示失败；激活失败时尽力 `AddItemV2` 补回；新增 `UGC_OnStartUse` 重置 `_CleanCardUseSettled` 标记，保证一次使用恰好结算一次。
- 状态：已修改，AST 通过，待 PIE 验证（回归口径：使用 1 次后数量 -1）。

### 4. 开启新对局时排行榜匿名状态重置为关闭

- 现象：设置匿名上榜 → 退出 → 重进，匿名开关回到关闭。
- 原因（推断 + 代码证据）：匿名配置只存在排行榜模板的全局 Actor（`UGCGamePartSystem.GetGamePartGlobalActor("RankingListManager")`，`GetRankListPrivacyByUID` / `SetRankListPrivacy`）内；该 Actor 随 DS 重建，新对局读回默认值 0（官方模板文档：默认非匿名）。
- 修改：新增 `Script/Common/Utils/RankPrivacyHelper.lua` 做 UID 级持久化——`CaptureIntoArchive` 在 `ControllerExitGame.SaveAllPlayerArchive` 的统一最终存档里把本局实际生效值写入存档字段 `RankListPrivacyState`；`RestoreToGlobalActor` 在 `PlayerLogin:Execute` 读档完成后回填给全局 Actor（未就绪时 1 秒 × 最多 8 次重试，每控制器幂等一次）。
- 未改 `ExtendResource` 官方排行榜包（避免被资源覆盖）；若后续发现客户端侧全局 Actor 与 DS 侧不同步，再评估在官方包内做最小钩子。
- 状态：已修改，AST 通过，待 PIE 验证（回归口径：设置匿名 → 退出 → 重进后仍为匿名）。

### 5. 礼包在背包点击使用无响应，且与「打开礼包」功能重复

- 现象：礼包物品的「使用」按钮点击无响应；「使用」与「打开礼包」重复。
- 原因（代码证据）：`BP_BackpackUIComponentV2_Custom:CheckUse` 只对 `Fragment` 返回 false，`GiftPackage` 仍返回 true，于是礼包同时显示「使用」（无实现）与「打开礼包」（`OnClickGiftButton` → `GiftPackManager:OpenGiftPack`）两个按钮。
- 修改：`CheckUse` 对 `GiftPackage` 返回 false（隐藏使用按钮），只保留「打开礼包」入口，并补分支日志。
- 状态：已修改，AST 通过，待 PIE 验证。

### 本轮改动文件清单

| 文件 | 涉及问题 |
| --- | --- |
| `Script\Blueprint\UGCGameState.lua` | 问题1、问题2 |
| `Script\Blueprint\Prefabs\Items\WorkItems\WorkRewardItem\HelpLienCard.lua` | 问题3 |
| `Script\Common\Utils\RankPrivacyHelper.lua`（新增） | 问题4 |
| `Script\gamemode\ControllerExitGame.lua` | 问题4（存档侧落库钩子） |
| `Script\gamemode\PlayerLogin.lua` | 问题4（登录侧回填钩子） |
| `Script\GamePartCustom\BackpackV2\BP_BackpackUIComponentV2_Custom.lua` | 问题5 |

## 2026-09-21 排行榜匿名开关「开启后关闭弹窗重开又显示关闭」（日志定位 + 工程侧兜底）

- 备份：`D:\知识库\和平精英绿洲起源\备份\pet_paradise\20260921_匿名设置UI状态不保存\`（改前 6 个原文件 + 日志分析输出 + 补丁脚本）。
- 日志会话：DebugID `dkck7pq2hg20cx`（客户端 `2026.09.21-16.28.20`，DS `2026.09.21-16.31.05`）。

### 1. 现象与日志证据（项目实测）

- 现象：匿名开关切到「开启」后，关闭匿名设置弹窗再重新打开，仍显示「关闭」。
- **DS 侧决定性日志**（`DSlog\TagLog\2026.09.21-16.31.05_ds__dkck7pq2hg20cx_taglog.log`）：
  - 第 2518 / 2682 / 2707 / 2905 / 3763 行，5 次全部为
    `[RankingListManagerGamePart] Server_SetRankListPrivacy AreaID is Nil`
  - 第 7234 行（启动阶段）：`[RankingListManagerGamePart] Warning: No rank_module_switch_info`
- **客户端侧**（`Clientlog\LuaLog\...16.28.20_client__dkck7pq2hg20cx_1.log`）：
  - `UnrealNetwork.CallUnrealRPC Server_SetRankListPrivacy` 出现 5 次（16:36:23.871 / 16:36:51.695 / 16:36:57.203 / 16:37:31.623 / 16:40:03.995），与 DS 侧 5 次丢弃一一对应。
  - `UGC_RankingList_Set_Popup_UIBP:Select` 紧随其后打印的 `self.IsNoname`（即本次打开时 `InitUI` 读回的值）除同一次打开内连点两次的情况外**全部为 0**。
- **玩家存档**（`Saved\ArchiveData\pet_paradise\10001.json`）：**不存在** `RankListPrivacyState` 键；DS 日志 `【RankPrivacyHelper+ReadArchiveState】出口: Key=RankListPrivacyState, State=nil` 与之吻合。

### 2. 数据存储链路与断点（官方确认 + 项目实测）

| 层 | 位置 | 状态 |
| --- | --- | --- |
| 引擎内存 | `RankingListManager` GamePart / 全局 Actor，`SetRankListPrivacy(UID, State)` / `GetRankListPrivacyByUID(UID)` | **服务端在 `AreaID` 为 nil 时直接返回，写入被丢弃** |
| 引擎 RPC | 客户端 `RankingListComponent:SetPrivacyState` → `Server_SetRankListPrivacy` | 消息已送达 DS，但被 GamePart 丢弃 |
| 工程存档 | `ControllerExitGame.SaveAllPlayerArchive` → `RankPrivacyHelper.CaptureIntoArchive` | 读的是引擎值，恒为 0，**上一轮落库实为空转** |
| 官方 UI | `UGC_RankingList_Set_Popup_UIBP:InitUI` 每次打开都 `GetSelfPrivacySetting()` | 读引擎值 → 必然渲染成「关闭」 |

- 根因：`AreaID` 由平台/引擎侧提供（Python API 索引中**无任何 AreaID 相关接口**，工程内检索 `AreaID` **0 命中**），本环境未下发 `rank_module_switch_info`，故 GamePart 无法上报也无法给出可读值。
- 社区旁证（`sq-skill` 档案，非官方）：帖 2130「真机测试退出游戏重进后排行榜数据被重置」下有「排行榜有BUG，我在外研线也有这个问题，但是正式服没有」「已反馈给技术团队了，已记录」；帖 2216「排行榜模版中设置玩家隐藏信息是否有用」，官方账号回复「有用，会隐藏」。

### 3. 修改（保留官方链路，叠加工程侧存储）

| 文件 | 修改 |
| --- | --- |
| `Script\Common\Utils\RankPrivacyHelper.lua` | 新增进程内 `LocalStates` 缓存与 `SetLocalState` / `GetLocalState` / `ResolveDisplayState` / `SyncToOwningClient`；`CaptureIntoArchive` 改取「玩家确认过的选择优先」；`RestoreToGlobalActor` 回填后写入缓存并下发客户端 |
| `Script\Blueprint\CF_KHDRPC.lua` | 新增 `ServerRPC_SetRankPrivacyState(self, state)`：权威校验 → 工程侧落缓存 → 仍尝试官方 `WriteToGlobalActor` → **回读核对，未落地时打印错误日志** → 下发客户端 |
| `Script\Blueprint\CF_FWDRPC.lua` | 新增 `ClientSyncRankPrivacyState(self, state)`：服务端 → 客户端同步展示值 |
| `ExtendResource\RankingList\OfficialPackage\Script\RankingList\Arts_UI\UIBP\UGC_RankingList_Set_Popup_UIBP.lua` | 新增 `ResolveDisplayPrivacyState` / `NotifyRankPrivacyChoice`（声明在 `Construct` 之前）；`InitUI` 与 `Select` 改走解析函数；`Confirm` 保留 `SetPrivacyState` 并追加 `NotifyRankPrivacyChoice` |

- **默认假设（已拍板并写入代码注释）**：匿名状态以「玩家最后一次确认的选择」为展示与持久化依据；引擎写入仍照发，未落地时只记错误日志、不伪造平台成功。正式服 `AreaID` 正常时两侧一致，不产生偏差。
- 风险：`UGC_RankingList_Set_Popup_UIBP.lua` 属官方 `ExtendResource` 资源包，**重新下载排行榜模板会被覆盖**（该包此前已因「项6 匿名入口可见性」改过一次）。覆盖后需按备份目录中的补丁脚本重新应用。
- 状态：luaparser AST 通过；关键标记已从磁盘回读计数核对；补丁脚本幂等复跑全部 SKIP；工程内无临时文件残留。**待重新调试 PIE 验证**（预期：开启匿名 → 关闭弹窗 → 重开显示「开启」）。

## 2026-10-09 月卡/季卡在线跨天不扣天、不发奖（在线跨天触发链缺失 + 读档时序加固）

- 现象：玩家保持在线跨到第二天后，商城显示的月卡/季卡剩余天数不变，当日每日奖励（月卡 `8310009` 全能营养剂 / 季卡 `8310013` 完美打工卡 + 离线托管）未发放；对照签到（官方 SignInEvent 模板）可正常刷新领取。
- 原因（静态核查 + PIE DS 日志实证）：
  1. **在线跨天无任何触发点**：月卡/季卡每日检测只存在于 `PlayerGetMSCard:Execute`，触发链为 `UGCPlayerController:ReceiveBeginPlay`（约 630 行）→ `KHDRPC_Call Server_SendLoad` → `CF_KHDRPC.Server_SendLoad`（约 1467 行）→ `SendModeCustomEvent("PlayerMSEvent")` → 关卡触发器「登录领取月卡」（`enableTick=false`）。Lua 侧 `Update` 被注释、无 Timer，因此在线跨零点时不会扣天、不会发奖，必须重进地图才会补触发。签到模板自带服务器侧小时级 Timer（`SignInEventComponent` 的 `Timer.InsertTimer(1, HourRefresh, true)` + `RefreshSignInData`），所以签到正常，两者不是同一套逻辑。
  2. **Execute 缺少读档完成保护（时序竞态）**：属性由 `PetActorDic.LoadPlayerArchive`（PlayerLogin 事件，2 秒计时器后）恢复并置 `Controller._PlayerArchiveLoaded`；`PlayerGetMSCard:Execute` 由 Server_SendLoad 触发、没有 `_PlayerArchiveLoaded` 门禁与重试（PlayerLogin 有 5 次重试）。若 Execute 先于读档完成执行，会读到未恢复的 0 值并跳过当日检测。
  3. 补充风险：`GetCurrentDateInfo`（UTC 日期）与 `GetNextDayTime`（DS 进程本地时区 0 点）不是同一基准；DS 进程时区为 UTC 时每日边界会落在北京时间 08:00（本机 PIE DS 实测为北京时间 0 点，生产 DS 时区待确认）。
- 修改（`Script/gamemode/PlayerGetMSCard.lua`，纯 Lua）：
  1. 新增 `EnsureOnlineDailyCheckTimer`：服务端按玩家控制器注册 60 秒循环定时器（每控制器仅一次，`_MonthlySeasonCardDailyTimerRegistered` 防重），与签到模板同为「服务器侧定时刷新」模式。
  2. 新增 `OnOnlineDailyCheckTick`：读档完成（`_PlayerArchiveLoaded == true`）后按缓存的下一次刷新时间判断到点（`_MonthlySeasonCardNextCheckTime`）；无有效刷新点时按 1 小时兜底全量检查；到点后调用 `PlayerGetMSCard:Execute("OnlineTimer")` 复用既有扣天+补发逻辑（多天补发幂等）。
  3. `Execute` 新增 `TriggerSource` 参数与读档完成门禁：未读档完成时跳过并交由在线定时器重试；入口日志新增 `TriggerSource`/`ArchiveLoaded` 字段（触发器触发时第一个变参是 PlayerKey，非字符串时归一为 Execute）。
  4. 购买月卡/季卡分支新增 `_MonthlySeasonCardNextCheckTime` 缓存刷新，保证购买后定时器能命中下一次刷新点。
  5. 购买结果监听改为全局只注册一次（`buyDelegateRegistered`），避免定时器/GM 反复调用 Execute 造成回调重复注册（旧实现每次 Execute 都 Add 一次）。
- 验证（PIE 实机，2026-10-09 15:10-15:14，DS 日志 `Saved/Logs/pet_paradise/DSlog/FullLog/2026.10.09-15.10.54_ds__dkck7q5uqmp03s_realtime.log`）：
  1. 15:11:39 `【PlayerGetMSCard+Execute】入口: TriggerSource=Execute ... ArchiveLoaded=true` + `【PlayerGetMSCard+EnsureOnlineDailyCheckTimer】数据: 在线跨天检查定时器已注册, 间隔=60秒`。
  2. 15:13:29 发卡后手动检测：月卡 30→29、季卡 90→89，`月卡每日福利已发放...RemainingDays=29`、`季卡每日权益已发放...SeasonalCard=89`。
  3. 15:13:39 模拟在线跨天（NextDayTime=now-60）：`【PlayerGetMSCard+OnOnlineDailyCheckTick】数据: 在线跨天检查到点` → `Execute 入口 TriggerSource=OnlineTimer` → 月卡 29→28、季卡 89→88，`月卡每日福利已发放...RemainingDays=28`、`季卡每日权益已发放...SeasonalCard=88`，在线定时器自动完成扣天与发奖。
  4. luaparser AST 解析通过；写前备份 `D:\知识库\和平精英绿洲起源\备份\pet_paradise\20261009_月卡季卡在线跨天修复\`。
- 状态：已修复并 PIE 验证通过。

### 实机 DS 日志补充取证与加固（2026-10-09 晚，第二轮）

- 新增证据（客服提供的两份实机 DS 日志）：`4e413dfc-...`（22:22:37 起）与 `4e40a946-...`（22:25:23 起），玩家 UID 410000413。
- 两份日志均复现同一时序：
  - `PlayerGetMSCard+Execute`（22:22:45.661 / 22:25:31.991）读到 Pawn `MonthlyCard=0.0`、`SeasonalCard=0`（`SyncMonthlyBoost 入口` 可见），跳过每日检测（无「月卡每日福利已发放」/「季卡每日权益已发放」）；
  - `PetActorDic+LoadPlayerArchive` 的 `loadSuccess=true` 分别在 22:22:46.182 / 22:25:32.512 完成 —— **Execute 早于属性恢复约 0.52 秒**；
  - 存档内实际有 `MonthlyCard=30.0 / SeasonalCard=180.0`、`NextDayTime=1791475200`（= 北京时间 10/9 00:00，已跨天）→ 即"天数不减少、奖励未发放"的直接原因。
  - 附带结论：实机存档 `NextDayTime=1791475200`（北京 0 点）证明生产 DS 的 `os.time` 按北京时间计算，每日边界=北京 0 点（此前"DS 可能为 UTC"的担心可排除）。
- 加固修改（新增，`Script/gamemode/PetActorDic.lua`）：在 `loadSuccess` 分支、离线结算补触发之后，新增「读档完成后立即补触发月卡/季卡每日检测」——懒加载 `Script.gamemode.PlayerGetMSCard` → `PlayerGetMSCard:Execute("ArchiveReady")`（pcall 保护 + 成败日志）。
- 加固后 PIE 验证（DS 日志 `2026.10.09-15.31.12_ds__dkck7q5uqmqg09_realtime.log`）：
  1. 登录路径：15:31:40.083 `loadSuccess=true` → 15:31:40.089 `Execute 入口: TriggerSource=ArchiveReady ... ArchiveLoaded=true` → 15:31:40.096 `读档完成后已补触发月卡/季卡每日检测`（读档完成后 6ms 补检）。
  2. 竞态复现：15:32:22.946 `TriggerSource=SimulateEarly, ArchiveLoaded=false` → `分支: 玩家存档尚未加载完成，跳过本轮每日检测，等待在线定时器重试` → `出口: deferredToOnlineTimer=true`（不发奖）；随后 `TriggerSource=ArchiveReady, ArchiveLoaded=true` → 月卡 29→28、季卡 89→88，每日奖励全部发放。
- 结论：实机 BUG 由「Execute 早于读档完成」竞态触发；现由三层防护覆盖：①Execute 读档门禁（不误判）；②读档完成即补检（立即扣发）；③在线定时器 60 秒兜底。

### 购买翻倍修复（2026-10-09 晚，第三轮）

- 现象：实机购买月卡得到 60 天、季卡得到 180 天（翻倍）。
- 原因（PIE 日志实证）：购买结果监听被注册了两次。触发器的 Action_Lua 实例（`self=userdata`）与 `require` 实例（`self=table`，被 PetActorDic 读档完成钩子调用）是两个独立 Lua 实例，模块级 `buyDelegateRegistered` 标记各自为 false → 两次 `UGCCommoditySystem.BuyUGCCommodityResultDelegate:Add(self.OnBuyMonthOrSeasonCard, self)` → 一次购买触发两次回调 → +30×2 / +90×2。
  - 证据：DS 日志 `2026.10.09-15.31.12_ds__dkck7q5uqmqg09_realtime.log`：15:31:40.089 `TriggerSource=ArchiveReady, self=table: 0x7f534928cb40` 与 15:32:06.448 `TriggerSource=Execute, self=userdata: 0x7f537d63afe8` —— 同局两个独立实例。
  - 备注：旧实现每次 Execute 都 Add（GM 时间命令也走 require 实例），属历史隐患；读档完成钩子使"每局两次注册"成为必然，故实机必现翻倍。
- 修改：`Script/gamemode/PlayerGetMSCard.lua` 注册防重改为进程级全局标记 `_G["__UGC_PlayerGetMSCard_BuyDelegateRegistered"]`（跨模块实例共享），模块级标记保留为快速路径；注册与跳过均打印日志。
- 验证（PIE DS 日志 `2026.10.09-16.54.25_ds__dkck7q5uqmwj1i_realtime.log`）：
  1. 16:54:55.934 `购买结果监听已注册, TriggerSource=ArchiveReady, self=table`；16:55:15.588 `购买结果监听已注册（进程级），跳过重复注册, TriggerSource=Execute, self=userdata` —— 两个实例只注册一次。
  2. 16:57:43 单次广播购买结果委托（月卡 1020×1）→ `月卡购买后剩余天数=30.0` 仅 1 条、`PurchaseMonthlyCard` 存档仅 1 条、`MonthlyCard=30.0`（未翻倍）。
- 状态：已修复并 PIE 验证；实机需更新到含该修复的版本后复测购买（60/180 不会再出现）。

### 登录期双检测路径收敛（2026-10-10，第四轮）

- 现象：实机季卡/月卡每日奖励发放两次。
- 原因：登录期存在两条每日检测路径——①触发器「登录领取月卡」（`PlayerMSEvent` → `Execute`，记 `TriggerLogin`）；②读档完成后补检（`PetActorDic` → `Execute("ArchiveReady")`）。两条路径执行同一套每日扣发逻辑，在设备端时序下可各自判定"已跨天"并各发一次（日志每局可见两次 Execute 入口：`ArchiveReady` 与 `TriggerLogin`）。
- 修改（按需求方指令"只保留读档后检测"）：`Script/gamemode/PlayerGetMSCard.lua` 的 `Execute` 识别触发器路径（第一个变参为 PlayerKey 数字 → `TriggerLogin`），在完成购买监听/在线定时器注册后直接返回，不再执行每日检测；登录期唯一检测点=读档完成后补检（`ArchiveReady`）。GM 手动检测（无参 `Execute`）与在线定时器（`OnlineTimer`）不受影响。
- 验证（PIE DS 日志 `2026.10.10-10.49.15_ds__dkck7q6qb57yyo_realtime.log`）：
  1. 登录自然流程：10:49:35.383 `TriggerSource=ArchiveReady` 执行唯一一次检测（注册监听+定时器）；10:49:52.102 `TriggerSource=TriggerLogin` → `触发器登录路径不再执行每日检测，统一由读档完成后补检处理` + `deferredToArchiveReady=true`。
  2. 跨天单发验证：模拟跨天后 `Execute(10001)`（触发器形态）→ 跳过不发；`Execute("ArchiveReady")` → 月卡 29→28、季卡 89→88（各 1 条发放日志）；再次 `Execute(10001)` → 仍跳过；最终 28/88（只扣 1 天）。
- 状态：已修复并 PIE 验证；在线跨天仍由 60 秒定时器兜底（只在下一个刷新点触发，不与读档检测重复）。

