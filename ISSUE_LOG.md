# Issue Log

用于记录项目运行、UI、数值和交互问题。每条记录包含现象、原因、修改和验证状态。

## 2026-12-07 签到第7天宠物未发放：月度奖励表天序 + 1036 到账队列

- 现象/范围（管理器条目 `79ce4d8005c94c56ada65c742c405e3a`）：签到第 7 天配置虚拟物品 1036（宠物券），签到后 `records`/`attachments` 为空，宠物未发放。只改签到奖励读取与 1036→宠物转换；不改支付、其他签到时序；未 PIE。
- 根因（前序 reason/deep 只读，本轮未复跑）：
  - `ExtendResource/.../SignInEventComponent.lua` 的 `ReadAwardTable` 用 `pairs(Table)` + `Count` 递增写 `DayIndex`；`MonthlyAward` 行名是“第一天…第三十天”（资产内已确认 30 个中文行名），`pairs` 顺序不可靠，`Awards[7]` 可能取到非第 7 天行。
  - `Script/gamemode/VirtualItem1036ToPet.lua` 只在 Action `Execute` 时临时取 `VirtualItemManager` 并直接 `Add`，读档未完成即 `SpawnPet`；`SpawnPet` 返回值未检查，失败也写 `_ownedPetIds` 并弹成功。
- 修改（4 个 Lua）：
  - `SignInEventComponent.lua`：新增 `MONTHLY_AWARD_SOFT_PATH`/`MONTHLY_DAY_NAMES`/`IsMonthlyAwardTablePath`/`BuildMonthlyAwards`；月度表用 `KismetSystemLibrary.BreakSoftObjectPath` 严格等值识别（仅 `/pet_paradise/Asset/Data/Table/MonthlyAward.MonthlyAward`），按天名显式映射、行数必须 30、缺行拒绝发布；`ReadConfigTable` 每轮 `local AwardTablePath` 供异步回调与读取共用；其余表保留原 `pairs` 逻辑；`:552-559` 先存档再发奖未动。
  - `VirtualItem1036ToPet.lua`（整文件 `write` 重写）：`Bind(PC)` 先监听 `GamePartLoadedForPlayer`（只认 `VirtualItemManager` 且 `PlayerController==PC`）再试现管理器，幂等；委托绑定对象固定 PC；`Execute` 共用 `Bind`；到账仅当前 PC 成功回执 1036 正整数入 `_Pet1036PendingCount`；`FlushPending(PC)` 要求服务端/未退出/`_PlayerArchiveLoaded`/`IsPetArchiveReady()`，防重入按数量发，失败入 `_Pet1036FailedCount` 不自动重试；`Unbind(PC)` 先封口再移除委托与消息监听、记录数量并清内存；`GivePetFromCSCWDPool` 用 `PetDataStrct.Path`/`PetDataArr.PetPath`/`WarehouseData.PetActor.PetPath` + 成功缓存排重，`SpawnPet` 有效 Actor 才算成功，全拥有/空池/nil/异常均失败且不通知。
  - `Script/Blueprint/UGCPlayerController.lua`：`ReceiveBeginPlay` 服务端 `playerUID` 后、登录触发前 `Bind(self)`；`ReceiveEndPlay` `_ArchiveExitStarted=true` 后、`RunExitArchiveFlow` 前 `Unbind(self)`（均 pcall）。
  - `Script/gamemode/PetActorDic.lua`：`:1044` 关键数据日志后、登录奖励阶段前，`loadSuccess` 为真时 pcall `FlushPending(Controller)`；未在 `:974 _PetArchiveReady=true` 处挂载，避免后续监听失败清宠。
- 已验证（工程外 throwaway，未 PIE/未实机）：
  - 环境：Windows temp；`lupa 2.8` / Lua 5.5；`dofile` 加载真实修改后的 `SignInEventComponent.lua` 与 `VirtualItem1036ToPet.lua`，仅对 `UGCGameSystem`/`UnrealNetwork`/`UGCGenericMessageSystem`/`UGCGamePartSystem`/`KismetSystemLibrary`/`Common` 打桩。
  - 最终一次 `ASSERTIONS=50 FAILURES=0`：乱序月度表按 1..30 发布且 `Awards[7]=1036×1`；非目标同名表保持原逻辑、缺行时非目标不拒绝而月度路径拒绝；`ReadConfigTable` 路径捕获后仍 30 天；重复 `Bind`+`Execute` 仅 1 委托 1 监听；读档前入队不发、完整成功后按数量发、中途失败即停并记失败数；三容器+成功缓存排重、全拥有不生成不通知；`SpawnPet` nil 失败不通知不写缓存；`Unbind` 后迟到到账与迟到加载消息均无效；签到先 `WriteData` 再 `AddVirtualItem` 顺序断言。
  - 本机无 luacheck/luac，未执行语法检查；`loadfile` 仅证明工程外 Lua 可解析执行。
- 未验证/风险：引擎真实 `AddItemResultDelegate` 回调时序、`BreakSoftObjectPath` 返回形态、`SpawnPet` 真实返回值与读档/登录竞态均需 PIE/实机确认；内存队列跨退出/崩溃/跨局丢失，不承诺 exactly once、不补发历史奖励。
- 手工复测步骤：GM 时间调到第 6 天并签到 → 第 7 天签到领奖 → 观察是否生成一只 CSCWD 宠物并弹出抽取 UI。失败时提供：玩家 UID、EventID 与 `DayNum`、日志中 `BuildMonthlyAwards`/`1036到账入队`/`FlushPending`/`GivePetFromCSCWDPool` 行、CSCWD 池行数与已拥有列表。
- 状态：代码已修改，工程外离线 harness 通过；**未 PIE/实机**，待用户实测；管理器 `pending_verification`，不标 done。

## 2026-12-04 仓库打开即消失/看不到购买宠物：有效性查询不再改可见性 + 仓库格增量刷新

- 现象/范围（管理器项目 `e79cc741b6db4003a1c952e30c1f5c2f` / 条目 `991355bd39d34cc289e19bb0c25c7bc6`）：打开仓库后界面很快消失，看不到购买的宠物。只处理仓库 UI 的有效性判定与仓库格刷新；不改 OpenShop/购买/存档/WidgetLayout/RenWu，未授权 PIE。
- 根因（上一 reason 只读证据）：
  - `Script/Common/UI/UIUtils.lua:256-277` 旧 `IsWidgetValid` 在 `UE.IsValid` 为 true 后仍执行 `SetVisibility(VISIBILITY.HIDDEN)` 探测；该文件 `VISIBILITY.HIDDEN=1` 实际对应 Collapsed，于是“检查有效性”本身把窗口折叠了。
  - `Script/UI/text1.lua` 的 Buff 每秒定时器（原 `:723-748`）每秒调用一次 `IsWidgetValid(self)`，所以仓库仍挂在 `UI.UISlot.MainUISlot_Low` 上却被反复折叠；`OpenShop.lua:465-516` 复用分支只 `ShowWidget`，下一周期又被折叠，表现为“打开一下就关闭”。
  - `text1:Construct` 原先把仓库格绘制与点击绑定都写在 `Construct` 的一次性循环里：只绑定初始 `#WarehouseData` 个按钮，点击闭包引用旧 `WarehouseData`，且循环变量闭包共享风险；购买新增的宠物不会补绑，复用实例也不会重绘。
- 修改（2 个 Lua 文件）：
  - `Script/Common/UI/UIUtils.lua:256-276`：`IsWidgetValid` 改为纯查询，直接返回 `UE.IsValid` 布尔结果；仅在 `UE.IsValid` 不可用/查询异常时回退已核实的 `UGCObjectUtility.IsObjectValid`，两者都不可用按无效处理。不再 `SetVisibility` 探测，签名不变。
  - `Script/UI/text1.lua`：
    - `:183-253` 新增空槽纹理缓存、条目纹理解析、格子绘制签名与签名比较辅助。
    - `:311-322` 记录初始选中索引与签名；`:341-342` 改为 `BindWarehouseSlots()` + `RefreshWarehouseGrid(true)`。
    - `:350-517` 新增 `BindWarehouseSlots`（27 个按钮只绑定一次，`local Index` 捕获当次索引）、`GetWarehouseCount`（`ULuaArrayHelper:Num()`）、`GetWarehouseEntry`（点击时读当前数据）、`DrawWarehouseSlot`（空槽纹理复用）、`SyncPetStateUI`、`RefreshWarehouseSelection`（选中格移除回落到第一只并同步服务端；同索引数据替换只同步本地展示）、`RefreshWarehouseGrid`（只重绘签名变化格，含新增/移除/同数量替换）。
    - `:519-543` 点击后记录当前选中索引与签名。
    - `:916-921` 现有每秒回调在有效性检查后调用 `RefreshWarehouseGrid(false)`，再刷新 Buff；不重绑、不逐秒重载纹理。
  - 保留原有单实例守卫、`RemoveFromSlot`→清缓存→`HideWidget`→`DestroyWidget` 关闭顺序与定时器清理。
- 已验证（工程外 throwaway Lua 场景，未 PIE/未真机）：
  - 环境：lupa 2.8 / Lua 5.5；实际 `loadfile` 加载修改后的 `UIUtils.lua` 与 `text1.lua`（以及真实 `LimitedLog.lua`），只对 UE/平台依赖做桩（`UE`、`UGCObjectUtility`、`UGCGameSystem`、`UnrealNetwork`、控件/定时器）。
  - 105 条断言全过（`ASSERTIONS=105 FAILURES=0`）：有效/无效控件 `IsWidgetValid` 结果正确且 `SetVisibility` 调用 0 次；首开 1 宠绘制 27 格且空槽纹理只加载一次；无变化周期不加载纹理、不重绘、不重绑、不发 RPC；新增第 2 宠只重绘第 2 格；点击按钮读取当前条目；同数量替换只重绘该格；移除后第 1/2 格正确重绘、选中失效回落索引 1 并发一次选择 RPC；清空后选中展示清空且不发 RPC；空仓库新增后新格可点选；全程按钮绑定总数保持 27、未隐藏/销毁自身、挂点一次。
  - 环境无 `luac`，未执行 `luac -p`；上述 `loadfile` 只证明工程外 Lua 5.5 可解析执行，不等于引擎运行态通过。
- 未验证/风险：PIE/真机下窗口可见性、点击命中、真实 `WarehouseData` 网络复制时序与购买后复用表现均需用户实测；离线桩不能证明引擎 `UE.IsValid`/`Num()` 的真实行为。
- 手工复测步骤：金币买宠入口购买一只 → 仓库保持打开 >3 秒 → 买后复用 1 个周期确认新格出现且可点选 → 同一入口连续点击确认只有一个仓库实例 → 主动关闭再打开确认重建。失败时提供：同局玩家、购买名、时间、`WarehouseData:Num()`、新增条目 `Name`、截图/日志。
- 状态：代码已修改，工程外离线场景通过；**未 PIE/真机**，界面行为待用户实测；管理器 `pending_verification`，不标 done。

## 2026-12-01 排行榜跨月重置后，部分玩家战力榜/魅力榜同时变成 100

- 现象（用户反馈）：月榜跨月（12/1 00:00）重置后，部分玩家的「玩家战力榜」「星宠魅力榜」分数都变成恰好 100，且停在 100 不再恢复。
- 配置事实：`Asset/Data/Table/UGCRankingList.uasset` 中 RankID=4（星宠魅力榜）、RankID=5（玩家战力榜）均为 `MonthlyReset`，`PeopleNum=100`，每月 1 号 0 点清空本期。
- 上报口径（`Script/Blueprint/UGCPlayerController.lua`）：
  - `RefreshTotalCharmValue` → `UpdateScore(4, maxCharm)`，`maxCharm` = 所有宠物 `CharmValue` 最大值；
  - `RefreshPlayerCombatPower` → `UpdateScore(5, totalLevel*10 + totalCharm)`；
  - 两处第 5 参数都是 `false`（**覆盖写**，不是取最大值）。
- 根因（两条并存，都能单独造成 100/100）：
  1. **半初始化数据覆盖月榜**：`OBTimer` 在开局 2 秒无条件调 `RefreshPlayerCombatPower`，此时 `PetDataArr` 可能为空或只完成 `SpawnPet`（`CharmValue` 已写成基础 100、`Level` 尚未写入）。11.30 DS 日志实证：`17:21:42:464` 榜上被覆盖写 0，`17:21:59:034` 宠物就绪后才变 100/110。跨月后本期清空，这次上报就是唯一重建来源，写错后没有任何校正机制。
  2. **`Level=0` 拦不住**：`PetActorDic` 的 `restoredLevel = Pet.Level or 1`、`ControllerExitGame` 的 `Level = srcItem.Level or 1` —— Lua 里 `0` 是真值，`0 or 1` 得 0。0 级宠物被 `GetMinimumCharm(path, 0)` 补成 1 级基础魅力 100，于是 `战力 = 0*10 + 100 = 100`、`魅力 = 100`，**两榜同时 100**（1 级正常值应为 110）。
- 修改（4 个文件、11 处）：
  - `Script/Blueprint/UGCPlayerController.lua`：新增 `IsPetArchiveReady()`（读 `_PetArchiveReady` 标记，运行期赋值，不进类表顶层以免撞蓝图变量）；`RefreshTotalCharmValue` 在 `RegisterPetAttributeChangedListeners()` **之后**加门禁（先保监听注册，再用就绪状态决定是否写属性/上报）；`RefreshPlayerCombatPower` 开头加同一门禁；`OBTimer` 增加 15 秒兜底——读档流程异常未置位时强制置位并补算一次，避免门禁把排行榜永久冻住。
  - `Script/gamemode/PetActorDic.lua`：`restoredLevel` 改为 `math.max(1, math.floor(tonumber(Pet.Level) or 1))`；结构体 `Level = restoredLevel`；读档开始 `Controller._PetArchiveReady = false`（配合 `ResetRuntimePetState` 关闸），读档成功后置 `true` 再注册监听。
  - `Script/gamemode/ControllerExitGame.lua`：存档结构体 `Level` 与属性回读后各 clamp 一次，禁止把 0 级写进存档。
  - `Script/Blueprint/UGCPlayerState.lua`：`SpawnPet` 显式 `SetGameAttributeValue(PetActor, "Level", 1)`，不再依赖属性默认值。
- 已验证：
  1. `luac -p`（Lua 5.1）+ `luaparser` AST：4 个文件全部通过。
  2. 11 处补丁逐项断言命中 1 次并回读命中，改动全部落盘。
  3. 离线冒烟 `smoke_rank100.lua`（工程外）：**PASS=18 FAIL=0**，覆盖 Level 脏值 10 例（含 `0`/`nil`/负数/浮点/字符串）、旧写法无法拦截 0、bug 复现（0 级+金币宠=100/100）、修复后 1 级=110、多宠汇总、空宠、未就绪不上报、已就绪上报、超时兜底补算。
  4. 变异测试：把 clamp 退回 `v or 1` → **9 项 FAIL，退出码 1**，证明冒烟有鉴别力。
- 风险与影响（需关注）：
  - 读档未就绪期间 `CP` / `CharmValue` 不再被写成 0，武器改由读档完成链路配发；若读档流程完全没触发，15 秒兜底会补发。**开局前 15 秒可能处于空手/无 CP 状态**（原逻辑是 2 秒时写 0 并配发最低档武器）。
  - 跨月后**在线挂机**的玩家（0 点时不重登）本期榜仍为空，因为没有任何跨月定时重传；本次只修「写错值」，不新增「跨月补传」。如需彻底处理需另加跨月巡检。
- 状态：代码已改、静态检查与离线冒烟通过；**待 PIE/实机验证**（跨月后重登看两榜是否为 110/真实值而非 100；确认开局武器仍能正常配发）。
- 备份/产物：补丁脚本与冒烟在工程外 `C:/Users/Administrator/.workbuddy/pet_paradise-tmp/`（`patch_rank100.py`、`smoke_rank100.lua`），工程内无 .bak 残留。

## 2026-10-20 新手引导「清洁环节」传送点改为水池北侧平台

- 需求（用户原话）：玩家新手引导清洁环节开始时传送移动到位置改为 (X=21463.474609, Y=37284.859375, Z=557.097046)。
- 定位：唯一入口 `CF_KHDRPC.ServerRPC_TutorialTeleport`，坐标来自 `TUTORIAL_TELEPORT_POSITIONS.Clean`（原值 21579.4/37034.8/623.875061，即 `QLQY_11` 触发盒中心）。
- Z 语义（实测反推）：玩家胶囊 `UGCPlayerPawn_C` 的 `CollisionCylinder` 为 `Radius=40 / HalfHeight=88`；对现有区域逐个下探地面后得到 `Feed 318.397 = 地面 230.397 + 88`、`Play 913.725 ≈ 地面 826.084 + 88`，说明表里的 Z 惯例是 **Actor 中心 = 站立面 + 88**，而需求给的 557.097046 是**站立面**（`Box画刷9` 顶面），和清洗宠物站位同一个语义。
- 修改：
  - `TUTORIAL_TELEPORT_POSITIONS.Clean` 改为需求坐标，并加 `ZIsStandingSurface = true`（只影响 Clean，其余区域 Z 不动）。
  - 新增 `PLAYER_CAPSULE_HALF_HEIGHT = 88`；`ServerRPC_TutorialTeleport` 在标记成立时 `targetZ = 站立面 + 88`，最终传 645.097046，避免胶囊嵌进平台后被物理顶起（与清洗宠物「先沉后跳」同一个坑）。
  - 传送后新增「胶囊底部相对站立面偏差」回读日志，以及 Clean 专用提示日志（说明传送点在触发盒外）。
- 已验证：
  1. `luac -p`（Lua 5.1）+ `luaparser` AST 通过。
  2. 新增离线冒烟 `smoke_tutorial_teleport.lua`（`dofile` 真实文件 + 桩引擎，覆盖 19 项）：Clean 实际传 (21463.474609, 37284.859375, 645.097046)；Feed/Play/Work/SurpriseBox 的 Z 保持原值不被多加 88；日志含 `standSurfaceZ` 与底部核对；未知区域不传送。
  3. 变异测试：去掉 `ZIsStandingSurface` → 4 项 FAIL；坐标退回旧值 → 2 项 FAIL；把判断改成全局恒真 → 4 项 FAIL（退出码 1）。
  4. 既有回归：布局探针 PASS=10、清洗模块冒烟 PASS=63、清洗落位集成冒烟 PASS=23，全部 FAIL=0。
- 已知影响（需策划确认，未擅自改关卡资产）：
  - 新点水平距 `QLQY_11` 触发盒中心约 **276**（盒半长仅 25、Z 579.6~643.6），**传送后不会进入清洁触发盒**，`RefreshCareZoneSkill` 不会授予清洁技能，需玩家向西南走约 250 才能走到「开始清洗」。
  - 新点正下方各碰撞通道的首个实体面在 **486.39**（比给定 Z 低 70.7），东南 30~60 单位处才是 **557.38** 的水池台面；若 PIE 里玩家落地时下坠约 70，说明该点落在台面边缘外，需要给平台补碰撞/移动落点，而不是改代码。
- 状态：代码已改、静态检查与离线冒烟通过；待 PIE 验证（新手引导走到清洁环节 → 看落点是否在平台上、有无下坠、能否走进触发盒出现清洁技能）。
- 备份：`D:\知识库\和平精英绿洲起源\备份\pet_paradise\20261020_引导清洁传送点\`（改前 `CF_KHDRPC.lua.bak` + 冒烟脚本）。

## 2026-10-19 清洗宠物「先沉在水里、做动作时突然被顶上来」（站位 Z 语义错误）

- 现象（用户反馈）：宠物清洁时初始位置明显偏下，开始做动作的瞬间突然往上跳到正常高度。
- 原因（实测定位）：站位表里的 Z 被当成 **Actor 中心**用，但它是 **站立面（水面）高度 557.097046**。
  - 宠物 `PetBase_C` CDO 的 `CollisionCylinder` 实测 `CapsuleRadius=34`、**`CapsuleHalfHeight=88`**；宠物是 Character，落地由胶囊决定，中心应 = 站立面 + 半高×缩放。
  - 旧站位 Z=540.748474 比水面低 16.35，相当于把宠物中心放在水面之下 16.35，胶囊底部在水下约 104，所以视觉是「沉在水里」；
    之后一旦移动/碰撞去穿透把它解算到水面支撑位置，就表现为「做动作时突然往上」。
  - `ShuiChi_StaticWater` Actor 位置 Z=535.197，射线从上方命中其顶面 Z=557.097046（= 需求给的三点 Z），这就是唯一可站立面；
    水池内部无独立碰撞地板（从 -3000 向上探测，首个命中在建筑底板 -227，不在池内）。
- 修改：
  - `Script/Common/Utils/CleanPetSlotManager.lua`：`STAND_Z` → **`STAND_SURFACE_Z = 557.097046`**，注释明确「这是站立面，不是 Actor 中心」。
  - `Script/Blueprint/CF_KHDRPC.lua`（`TeleportCarePetToPlayerSide` 的 Clean 分支）：
    - 传送高度改为 `站立面 + 胶囊世界半高 + 2`，胶囊半高按 `ActorScale3D.Z`（读不到再退回 `GetActorScale3D()`）乘体型缩放，
      避免大体型宠物仍然下陷；
    - 落位后 `StopMovementImmediately` 清残余速度，防止下一帧惯性/重力再拖一截；
    - 回读日志改为输出 `centerDeltaZ`（应约等于半高+2）与 `bottomDeltaZ`，不再把「调用没报错」当成功。
- 验证：
  - `luac -p`（Lua 5.1）+ `luaparser` AST 通过；
  - 布局探针 **PASS=10 FAIL=0**、模块冒烟 **PASS=63 FAIL=0**、集成冒烟 **PASS=23 FAIL=0**（新增「2 倍体型中心 = 站立面 + 88×2 + 2」用例）；
  - 变异测试：把中心直接放在站立面 → **5 项 FAIL**；去掉体型缩放乘法 → **2 项 FAIL**；把模块 Z 退回 540.748474 → 探针/模块冒烟各 **1 项 FAIL**，退出码 1。
- 状态：代码已改，静态与离线冒烟通过；**待 PIE 验证**（进清洗区选宠，确认宠物一出现就在水面高度、动作开始时不再上跳，大体型宠物也不下陷）。
- 备份：`D:\知识库\和平精英绿洲起源\备份\pet_paradise\20261019_清洗站位站立高度修正\`（改前两个 .bak）。

## 2026-10-19 清洗站位改为「内缩 + 剔角 + 不重叠」，并明确超容量处理

- 问题（用户反馈）：上一版站位仍贴边——四角落在候选网格最外圈，实际观感是"缩在很难被看见的角落"；同时未说明宠物数量超过站位容量时怎么办。
- 需求（用户）：四角**不要**进候选放置区，其余站位整体往里缩一点；并明确超量处理。
- 实测取证：
  - 宠物 `PetBase_C` CDO 的 `CollisionCylinder` 半径 **34**（直径 68），据此确定主档最小间距。
  - 场景 `PersistentLevel` 里有一个 **`Character4_2`**（UClass=Character、`SkeletalMesh=None` 的空占位角色，胶囊半径 34、半高 88），位于 (21507.721, 37026.684, 623.875)，正好压在候选点上；宠物若落到该点会卡进看不见的碰撞体，故纳入避让。
- 修改（`Script/Common/Utils/CleanPetSlotManager.lua`）：
  - 站位生成由"固定 4×6 双线性网格"改为"**候选池 + 贪心布点**"：在参数域 91×91 采样，先剔除距边界 < 45 的点（整体内缩）、距任一角点 < 80 的点（四角不放）、距固定障碍 < 障碍半径+宠物半径 的点，再按「离中心最近优先、且与已选点间距达标」逐个挑选。
  - 容量分两档：**主档 21 位**（间距 68.2 ≥ 胶囊直径，覆盖 20 人房间上限）、**次密档 4 位**（间距 56，仅主档占满后启用），共 25 位；分配仍按站位号顺序取空位。
  - 新增 `GetPrimarySlotCount()`；`AcquireSlot` 返回值 `isOverflow` 语义扩展为"已超出主档容量"，日志新增 `Tier=主档/次密档/中心兜底`。
  - 用 `FAR_DISTANCE_SQ = 1e18` 替代 `math.huge`，兼容未暴露 `math.huge` 的受限 Lua 环境。
  - 全部站位占满（第 26 只起）才落区域中心兜底点，不阻塞玩法。
- 验证：
  1. 布局探针（真实模块）：总 25 / 主档 21 / 次密档 4，构建 **19ms**；最近间距主档 **68.21**、全体 **56.40**；到边界最近 **45.08**；到角点最近 **91.40**；避开 `Character4_2` 最近 **68.58**；主档中心距严格单调（0 → 207.4）。**PASS=10 FAIL=0**。
  2. 25 个站位逐点射线：**25/25 全部命中水面 `ShuiChi_StaticWater`**，无落到池外或撞到其他 Actor。
  3. 模块冒烟：**PASS=63 FAIL=0**（新增内缩/剔角/避障/容量分层三段式断言）。
  4. 集成冒烟：**PASS=21 FAIL=0**（真实落位函数 + 真实模块）。
  5. 变异测试：去掉剔角 → 2 项失败；去掉内缩 → 2 项失败；去掉避障 → 2 项失败；反向取位（从外圈往里）→ 4 项失败，退出码 1。
- 状态：代码已改、静态检查与离线验证全通过；待 PIE 实机（4 人以上同时清洗看是否从中心铺开、第 21 只起是否进入次密档、结束后中心位能否立即复用）。
- 备份与测试：`D:\知识库\和平精英绿洲起源\备份\pet_paradise\20261019_清洗站位内缩剔角\`（改前 .bak + 布局探针 + 模块冒烟）。

## 2026-10-19 清洗站位改为「中心优先、逐圈向外」扩散（修正上一版的四角落点）

- 问题：上一版把四个给定坐标直接当成 4 个落点，宠物全部贴在区域边角，与"宠物应集中在中心区域"的预期不符。
- 澄清（用户）：四个角**只是用于划定边界**，宠物应优先集中在中心区域，再逐步向外扩散。
- 实测取证（MCP 只读）：
  - `ShuiChi_StaticWater` 中心 = (21614.900, 37009.000, 535.197)，与四角质心 (21612.635, 37008.285) 仅差 2.3 —— 印证四角是围绕水池中心划的边界。
  - 全区域射线均命中水面 `ShuiChi_StaticWater`，水面高度恒为 **557.097046**，即三点给的 Z 是**水面高度**而非地面高度。
  - 东角 Z=503.916260 是**池内台阶面**高度；`540.748474 - 503.916260 = 36.832214` 正好等于宠物中心相对脚底的偏移，说明用户最初给的落点 540.748474 就是"站在池内台阶上的宠物中心"。
  - 结论：全区域站位 Z 统一取 **540.748474**（= 池内站立面 + 宠物偏移）。
  - 边界非正方形：四边长约 344 / 456 / 338 / 504，是凸四边形，故用**双线性插值**而非矩形近似。
- 新布局算法（`CleanPetSlotManager.lua`）：
  - `BOUNDARY_CORNERS` 只保存四个 XY 边界角（顺序：东 → 东北 → 西南 → 南，首尾相接）。
  - `BuildSlotLocations()` 在归一化参数域 [-1,1]² 上铺 `GRID_COLUMNS=4 × GRID_ROWS=6` 网格，内缩 `EDGE_MARGIN_RATIO=0.24`（避免贴池壁），经双线性映射落到四边形内部——对任意 (u,v) 都保证在凸四边形内，无需越界剔除。
  - 生成后按**到区域中心的世界距离**升序排序，站位号 1 即最靠中心；分配时顺序取第一个空位 ⇒ 天然"中心优先、逐圈向外"。
  - 站位数 24（房间上限 20 人，留 4 个冗余）。
  - `AcquireSlot` 删掉上一版的"就近选位"（参考点=玩家会优先挑边角，与中心优先需求冲突）；`referenceLocation` 参数保留但仅用于日志。
  - 兜底点改为**区域中心**，仅在 24 位全满时使用。
- 实测数据（生成的站位表）：
  - 1 号站位 (21560.185, 37028.060)，距中心 56.05；最外圈 (21841.304, 36988.040)，距中心 229.56。
  - 任意两站位最近距离 **70.177**（> 宠物直径 68，不重叠）；到边界最小余量 **40.491**（不贴墙）。
  - 24 个站位逐个射线验证：**全部命中水面**，无一落在水池外。
- 验证：
  1. `luac -p`（Lua 5.1）通过。
  2. 几何探针 `probe_slot_geometry.lua`：PASS=9 FAIL=0（站位数、边界内、单调排序、中心贴近、两两不重叠、边界余量、Z 统一、兜底=中心）。
  3. 模块冒烟 `smoke_clean_slot_manager.lua`（重写）：**PASS=53 FAIL=0**，新增覆盖「20 只全部散开且两两不重叠」「回收中心后新手优先复用中心位」「第 25 只才兜底」。
  4. 集成冒烟 `smoke_clean_pet_dispatch.lua`（更新）：**PASS=21 FAIL=0**，含「玩家站在角落时宠物仍落中心区」。
  5. 变异测试：去掉排序 → 几何 FAIL=2 / 冒烟 FAIL=4；把取位改成从外圈往里 → 冒烟 FAIL=5，退出码 1，证明断言能抓"退回边角"的回归。
- 状态：代码已改，静态检查与离线冒烟通过；**待 PIE 验证**（多人同时清洗看是否由中心向外铺开、宠物落点是否贴水底不悬空、结束/离场/换宠后中心位能否被优先复用）。
- 备份与测试脚本：`D:\知识库\和平精英绿洲起源\备份\pet_paradise\20261019_清洗中心扩散站位\`

## 2026-10-19 清洗时宠物按四角站位分散（服务端占位管理）

- 需求：①宠物清洁时放到 (X=21639.949219, Y=37030.277344, Z=540.748474)；②改为按四个角落分散——四角坐标 (21727.363281,37269.257812,557.097046)、(21331.408203,37043.273438,557.097046)、(21475.572266,36737.824219,557.097046)、(21916.195312,36982.785156,503.916260)，服务器记录宠物位置做占位管理，开始清洁、结束（含离开游戏）等情况分别记录与回收。
- 定位：全工程唯一改护理宠物位置的入口是 `CF_KHDRPC.TeleportCarePetToPlayerSide`（只被 `ServerRPC_ApplyAreaCare` 调用）；道具清洁（柔顺喷雾/便捷毛刷/清洁卡）只改属性、不动位置。
- 方案：新增 `Script/Common/Utils/CleanPetSlotManager.lua`（服务端唯一占位表，风格对齐 `RideOccupancyManager`）
  - 四角坐标表 `SLOT_LOCATIONS` + 池心兜底点 `OVERFLOW_LOCATION`；以**宠物 Actor 为键**，天然幂等。
  - `AcquireSlot` 就近选空角（参考点=玩家位置，失败退化顺序选位）；四角全满落池心，**不阻塞玩法**。
  - 回收 API：`ReleasePet` / `ReleaseByController` / `ReleaseByUID` / `ReleaseAll` / `GetSnapshot`。
  - 自愈：宠物 Actor 失效立即回收；`Behavior≠5` 且超过 3 秒宽限期回收（宽限期避开「先占位、后写 Behavior」的启动窗口）。
- 接线（生命周期全覆盖，共 6 处 + 1 处失败回滚）：
  1. **开始清洁**：`CF_KHDRPC` Clean 分支申请站位 → `K2_SetActorLocation(bSweep=false)` → 回读 `delta/distance`。
  2. **清洗结束**：`ServerRPC_StopAreaCare`（手动停止/3 秒自动完成/定时器创建失败都走这里）按宠物回收；按宠物未命中时按控制器兜底回收。
  3. **换宠/换区域**：`ServerRPC_ApplyAreaCare` 开头回收上一只宠物站位，并把其 `Behavior` 从 5 回退到 1——否则它会停在角落却仍属清洗态，把已回收的角落视觉占住。
  4. **玩家离场**：`UGCPlayerController:ReceiveEndPlay` 按控制器回收（紧挨 `RideOccupancyManager.RemovePlayerFromAllRides`）。
  5. **宠物销毁**：`Pet:ReceiveEndPlay` 按宠物回收（收回仓库/换宠/离场）。
  6. **地图传送**：`ResetPetsAndCareStateForMapTeleport` 按控制器回收。
  7. **DS 关闭**：`UGCGameState.HandleDSCloseNotify` 全清。
  8. **传送失败**：落位 pcall 失败立即交还站位，避免占着角落却没宠物在那里。
- 验证：
  1. 5 个文件 `luac -p`（Lua 5.1）与 `luaparser` AST 全部通过。
  2. 模块冒烟 `smoke_clean_slot_manager.lua`：加载真实模块、桩掉引擎，**PASS=33 FAIL=0**（四角互不重叠、第 5 只兜底、幂等、释放复用、就近选位、无效宠物拒绝、失效/Behavior 自愈与宽限期、按控制器/UID/全清、快照排序、坐标副本隔离）。
  3. 集成冒烟 `smoke_clean_pet_dispatch.lua`：加载真实模块 + 真实 `TeleportCarePetToPlayerSide`，**PASS=20 FAIL=0**（两个玩家同侧仍分到不同角落、第 5 只落池心、停止后角落复用、Feed 仍为「玩家X+100/Y同/Z同」且不占位、Play 不传送、无权限不传送、重复开始不重复占位）。
  4. 变异验证：忽略占位判定 → FAIL=4；回收改空操作 → FAIL=2（退出码 1），断言确实能抓住回归。
- 状态：代码已改、静态检查与两套离线冒烟通过；**待 PIE 验证**（4 人同时清洗看分散、单停/自动完成/离场/换宠后角落能否复用、宠物落位是否卡地形）。
- 已知边界：
  - 四角全满时第 5 只走池心（与其他兜底宠物可能重叠，仅视觉，不影响属性恢复）。
  - 占位表是内存态，不落存档；DS 重启自然清空。
  - 极端情况（控制器未触发 EndPlay 的异常掉线）依赖引擎 EndPlay + `Behavior≠5` 自愈兜底，不会永久占死角落。
- 备份：`D:\知识库\和平精英绿洲起源\备份\pet_paradise\20261019_清洗固定落点\`（改前 `CF_KHDRPC.lua.bak` + 补丁/冒烟脚本）。


## 2026-10-19 旋转木马带宠游玩时宠物模型不断跳动（服务端/客户端位姿互写）

- 现象：玩家在旋转木马区选宠并开始游玩后，宠物模型持续上下跳动；玩家自身感受不明显。
- 原因（定位，P0+P2）：
  1. 子木马 `bReplicateMovement=true`（编辑器实测 8 匹均为 true），服务端每帧 `K2_SetActorLocation` 写世界坐标 Z 做起伏并被复制；客户端 `ReceiveTick` 又按自己的 `BobTime` 写一次，两端互相覆盖。本体 `SetReplicateMovement(false)` 管不到子 Actor。
  2. 宠物附着后未停跟随行为/未冻结移动组件（摩天轮有、跳楼机有、木马三处内联附着都没有），跟随 BT（槽位在主人身后 1100）与 20Hz 座位锁定（写 `{0,-150,250}`）互相拉扯。
  3. 客户端只有 `ClientAttachMumaPawn`，没有宠物版附着，宠物只能靠 AttachmentReplication 兜底，本地移动组件仍在 Tick。
- 修改：
  - `muma_Blueprint.lua`：抽出 `RebuildHorseList`（相位按实际 8 匹均分，去掉写死的 `HORSE_COUNT=10`）；`ReceiveBeginPlay` 对子木马逐个 `SetReplicateMovement(false)`，列表为空时 1s 后重扫一次；新增 `AttachPetToHorse`（StopBehavior/StopMove + 冻结 CharacterMovement + 附着 + `_RideLocked`）与 `_NotifyClientMumaPetAttach`，三处内联附着统一改走该方法；宠物座位锁定由 20Hz 降为 200ms；`LeavePlayer` 增加缓存宠物兜底引用。
  - `CF_FWDRPC.lua`：新增 `ClientAttachMumaPet`（客户端显式附着并冻结移动组件）；`ClientDetachMumaPawn` 同步分离客户端宠物并恢复移动。
  - `RidePetSelector.lua`：`DetachPet` 解除 `_RideLocked`、恢复 Walking+重力，并重新拉起跟随。
  - `Pet.lua`：`ApplyBehaviorFollowState` 与虚空回收监控增加骑乘守卫（父级丢失时自动解锁）。
- 状态：已修改，4 个文件 luaparser AST 全通过、关键串回读核对一致；待 PIE/真机验证（重点看宠物是否仍跳、下车后能否正常跟随）。
- 备份：`D:\知识库\和平精英绿洲起源\备份\pet_paradise\20261019_木马宠物同步\`（含改前 4 文件与补丁/校验脚本）。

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

## 2026-10-19 月卡购买礼包不到账、季卡后缺一张打工翻倍卡

- 现象：玩家购买打工月卡后奖励不到账；之后购买季卡，「月卡奖励」随季卡一起到账，但仍缺一张打工翻倍卡。
- 原因：
  1. **月卡礼包绑死在「每月1日」**：`PlayerGetMSCard.lua` 只在 `NowDateInfo.day == 1` 且自然月去重键未命中时发放 `8310012 打工翻倍卡 + 8310005 基础托管卡`。非 1 日购买月卡的玩家，整单礼包永远不会到账（购买分支本身也只发 `8310009` 营养剂）。这是「购买后不到账」的直接原因。
  2. **两件物品共用一个成功标记、失败不重试**：旧循环 `monthGiftAddOk = TryAddItem(...) and monthGiftAddOk` 只汇总一个布尔值。单件被背包容量/数量校验拦下时，另一件照常到账，玩家看到「只到一件」；失败项没有任何补发队列，而礼包又只在每月 1 日判定，跨到 2 日即永久缺失 → 对应「缺一张打工翻倍卡」。
  3. **季卡礼包发放嵌在「当日未领取每日权益」分支内**：`if NowTimestamp >= SeasonalCardNextDayTime` 为 false（当天已领过）时，购买季卡的 `8310015 + 8310003` 完全不发；且循环不校验返回值。
- 修改（`Script/gamemode/PlayerGetMSCard.lua`）：
  1. 月卡礼包改为**购买当次立即发放**（`MONTHLY_CARD_PURCHASE_ITEMS = {8310012×1, 8310005×1}`，每购买 1 张发 1 套），删除 `Execute` 与购买分支中所有「每月1日」礼包判定；`MonthlyCardMonthGiftKey` 仅保留存档兼容写回，不再参与判定。
  2. 季卡礼包改为 `SEASON_CARD_PURCHASE_ITEMS = {8310015×1, 8310003×1}`，移出「当日是否已领」分支，每次购买都发。
  3. 新增统一发放入口 `GrantCardPurchaseItems`：逐件独立 `TryAddItem` 并校验到账，失败项写入存档队列 `PendingCardGiftItems`；新增 `FlushPendingCardGifts`，在 `Execute`（登录补检/在线跨天）优先补发，成功后清队列并存档，实现「只到一件」自愈。
- 验证：
  1. `luaparser` AST 解析通过、`luac -p`（Lua 5.1）通过。
  2. 离线冒烟 `smoke_mscard.lua`：加载磁盘真实 `PlayerGetMSCard.lua` + `BackpackCapacityHelper.lua`，桩掉引擎接口，**PASS=20 FAIL=0**（覆盖：非1日购买月卡两件到账、单件失败入队后登录补发、季卡只发自身礼包、当日已领仍发季卡礼包、多份购买按倍数发放）。
  3. 反向验证：把月卡礼包改回「不发」→ FAIL=7；去掉待补发入队 → FAIL=2，断言确实能抓住回归。
- 待确认（不在本次代码改动内）：`UGCObject.1020.ItemDesc` 仍只写「基础收益+20%、经验+30%、每日营养剂」，未提「打工翻倍卡+基础托管卡」；若需玩家在商城看到该礼包，需同步改配置表文案。
- 状态：代码已改、静态检查与离线冒烟通过；待 PIE 实机购买复测（月卡、季卡各 1 次，回读背包数量）。备份与脚本见 `D:\知识库\和平精英绿洲起源\备份\pet_paradise\20261019_月卡季卡发放修复\`。

## 2026-10-19 PIE 弹窗「Ensure condition failed: HintUIClassMap.Contains(HintUIType)」（平台侧，非工程缺陷）

- 现象：PIE 进入对局后弹出引擎 Ensure 对话框，内容为 `HintUIClassMap.Contains(HintUIType)`（`PCWidgetCreateManagerTypes.cpp:19`），提示「程序可继续运行，但可能行为异常」。
- 定位（客户端全量日志 `Saved/Logs/pet_paradise/Clientlog/FullLog/2026.10.19-15.34.08_client__dkfntnfpf9vuo1_1.log` 第 192603 行）：
  1. 脚本栈为 `PCWidgetCreateManager.CreateHintUIs` ← `PCWidgetCreateManager.OnUAEUserWidgetFirstPainted`，即「UI 首次绘制时创建按键提示 HintUI」。
  2. 紧随其后 `FPCHintUIPool::GetHintUI failed: HintUIClassMap missing HintUIType=1`（第 192708 行）；本次会话该值仅出现 1 次。
  3. 触发对象是官方 PC 键位提示 `PC_Ver_HotKeysList_UIBP`（`/Game/BluePrints/PC_Ver/UIBP/item/`），日志同帧有 `GlobalData.OnUAEUserWdigetNativeConstruct` 与该 UIBP 的 `PCKeyHint:BindHintUIRelatedWidget`。
  4. 同期 `PCKeyHint AddToInputActionActorHintUIs pc is invalid` 共 71 次 —— PCKeyHint 模块在 PIE 下拿不到有效 PlayerController，HintUI 池因此以未注册的 `HintUIType=1` 走创建分支。
  5. 唯一的连带失败是 `UPCWidgetCreateManager::MountWidget Invalid input param`（1 次，即该 HintUI 自身）；本工程 3DUI 零报错（`EnsurePetDisplayWidget`/`EnsureHeadDisplayWidget` 均 0 次）。
- 结论：**工程侧无触发点**。`PC_Ver_HotKeysList_UIBP` 与 `PCKeyHint`/`PCWidgetCreateManager` 均为引擎自带资源与 C++ 实现，不在工程 `Asset`/`ExtendResource`/`ReferenceAssetList.txt` 内；工程 Lua 对 `HintUI` 仅有 2 条历史注释（`Pet.lua:807`、`Pet.lua:1435`），无任何相关调用。属编辑器 PIE 下官方 PC 按键提示组件「HintUIClassMap 未注册 1 号类型」的断言。
- 影响：弹窗可点掉、不阻断运行；仅 PC 按键提示不显示，不影响玩法逻辑、移动端玩家与业务 UI。前一次会话（15:31，未进对局、无 UIBP 构造）无此报错，说明只在对局内首次绘制该 UIBP 时出现。
- 处理：工程不做改动；如需消除，向官方反馈并附上述日志行（关键值 `HintUIType=1`）。
- 同日志另见两类独立异常（未在本次处理）：① `LuaExtend_CallFunc: SetVisibility/GetParent Error, expect UWidget, got AN_QXAN_C(invalid) / ChongWuChouQu_C(invalid)`，为本工程 UI 在失效控件上操作（疑似关闭后异步回调未判空）；② `LuaExtend_GetProp` 42 次与 `GetPlayerName` 约 8ms 一次的刷屏。

## 2026-10-19 月卡商城购买弹窗文案不读配置表（界面硬编码）+ 季卡文案字符数校验失效

- 现象：`UGCObject.1020.ItemDesc` 已在编辑器内改为新文案并保存（磁盘 16:10，含「打工翻倍卡+基础托管卡各1」），但商城点「月卡」弹出的购买详情仍显示旧文案「所有打工区域基础收益永久 + 20%，打工经验永久 + 30%每日可免费领取 1 次全能营养剂」。
- 定位：
  1. 购买弹窗由 `UGCCommoditySystem.BuyUGCCommodity2(9000017, ItemIcon, ItemDesc, 1)` 拉起，**详情文案取的是调用方传入的 `ItemDesc` 参数，不读商品表**。
  2. 月卡的 `ItemDesc` 在 `Script/Blueprint/Prefabs/UI/ShanDian/ShanDian_FL.lua:205` 就地硬编码，与表完全脱节；季卡早已改为 `SeasonCardBenefitConfig.GetShopDetailText()`，月卡漏改（同源问题只在季卡侧修过）。
  3. 全工程 `Script` 内无第二处月卡文案，`ItemDesc` 仅 `ShanDian_FL` 两处使用（月卡/季卡各一）。
- 修改：
  1. 新增 `Script/Common/MonthCardBenefitConfig.lua`（与 `SeasonCardBenefitConfig` 同构）：集中维护 `ShopDetailText` / `FallbackShopDetailText` / `MaxDetailTextLength=60`，`GetShopDetailText()` 做空值与超长校验，绝不返回空串。
  2. `ShanDian_FL.lua:205` 改为 `MonthCardBenefitConfig.GetShopDetailText()`，并补一条关键数据日志；顶部 require 同步新增。
  3. 顺带修正两份配置共有的字符数算法缺陷：`select(2, text:gsub("[\128-\191]", ""))` 返回的是**续接字节个数**，不是字符数。季卡 48 字符文案续接字节为 70 > 上限 60，导致**每次打开季卡购买都误报「超过 60 字符上限」**；月卡 54 字符（续接 74）同样误报。现改为 `#text - 续接字节数`，季卡同类误报一并消除。
- 文案口径（与 `UGCObject.1020.ItemDesc` 逐字符一致，54 字符 ≤ 60 上限）：
  `打工翻倍卡与基础托管卡各1，打工收益永久 + 20%，经验永久 + 30%;每日可免费领取 1 次全能营养剂`
- 验证：
  1. 三文件 `luac -p`（Lua 5.1）通过。
  2. 离线冒烟 `smoke_monthcard_text.lua`：**PASS=16 FAIL=0**（取值与表一致、含 4 条权益关键词、字符数=54 不超限、正常路径无错误日志、缺失/空串回退、超长只告警不截断）。
  3. 季卡回归 `smoke_seasoncard_len.lua`：**PASS=3 FAIL=0**（返回文案未变、真实字符 48、不再误报超限）。
  4. `Script` 内旧文案「所有打工区域基础收益」零残留。
- 备注：商品表本身无需再改（已是新文案）；若后台商城列表页另有文案来源，需在管理端同步。
- 备份与脚本：`D:\知识库\和平精英绿洲起源\备份\pet_paradise\20261019_月卡文案修改\`（改前 `ShanDian_FL.lua.bak`、`UGCObject.uasset.bak`，及两份冒烟脚本）。



## 2026-10-20 新手引导改为「主界面常驻任务提示」（OpenShop.NowMisson）

- 需求：引导未完成期间要一直有指引，但不要用原引导弹窗常驻；改用 OpenShop 里的 `NowMisson` 常驻显示；跳过或完成后不再展示。
- 现状：`NowMisson` 是 OpenShop 设计期的一个空 TextBlock（195×40、无换行、`bIsVariable=false`），Lua 从未使用过。
- 修改：
  1. 资产 `Asset/Blueprint/Prefabs/UI/OpenShop.uasset`：`NowMisson` 槽位改为 **520×48**、`AutoWrapText=True`（位置 4,252 不变）。
  2. 新增 `Script/Common/Utils/TutorialMissionTracker.lua`：保存「当前任务」文本与显隐态，向 OpenShop 推送；
     控件用 `GetWidgetFromName("NowMisson")` 解析（非蓝图变量，取不到再退 `WidgetTree.FindWidget`）；
     `Register/Unregister` 由 OpenShop 的 Construct/Destruct 调用，`Finish()` 后本次对局拒绝再写入。
  3. `Script/Common/Utils/NewPlayerTutorial.lua`：新增第 1~7 步的常驻短句表 + `UpdateMissionHint(step)`，在 `ShowMessage` 入口调用
     （弹窗降级成 Tips 或创建失败时同样更新）；`BeginAfterAdopt` 首调 `Reset()`，`Skip` 与「完成」分支调 `Finish()`
     （完成分支必须先 Finish 再 ShowMessage，否则第 8 步会把提示又写回去）。
  4. `Script/Blueprint/Prefabs/UI/OpenShop.lua`：Construct 末尾注册、Destruct 注销；界面晚于引导创建时由 Register 补显示。
- 尺寸依据（实测）：font16 Bold 中文每字约 22 设计像素，376px 只能排 17 字（第 1 步文案会断在「宠物/投喂」之间）；
  520px 下 22 字单行可显示，且 x 方向 4+520=524 不与右侧 `Image_203/Image_314`（x≥560）重叠。
  文案因此压到「前缀5字 + 正文≤14字」。
- 验证：
  1. `luaparser` AST 通过；离线冒烟 `smoke_mission_tracker.lua` **PASS=29 FAIL=0**（含跳过/完成封锁、宿主重建补显示、控件树回退）。
  2. PIE 移动端：`Register` 日志 `applied=true`；`BeginAfterAdopt` 后 `NowMisson` 文本=`当前任务：前往食品区，完成一次宠物投喂`、可见性 3；
     真实事件链推进到第 7 步时文本自动变为 `当前任务：礼盒收益已到账，点击【继续】`（截图确认）；
     `Finish` 后 `SetMission` 返回 false 且主界面任务条消失（截图确认）。
  3. 资产从磁盘 JSON 复核 `Right=520 / Bottom=48 / AutoWrapText=True`，PIE 内 `Slot:GetSize()=520x48`。
- 备注：原引导弹窗保留（「继续」负责传送与推进、「跳过」需可点），常驻条只承担面板关闭后的持续指引。
- 备份与脚本：`D:\知识库\和平精英绿洲起源\备份\pet_paradise\20261020_NowMisson引导\`（改前资产/脚本、前后 JSON、冒烟与截图脚本）。

## 2026-10-20 「领取宠物后卡死」（客户端 D3D11 渲染断言 + 预览模型跨区域残留加固）

- 现象（用户反馈）：领养/领取宠物之后客户端卡死。
- 现场取证（本次 PIE，客户端 `2026.10.20-11.25.57_client__dkfntngkzsj5zq_1.log`、DS `2026.10.20-11.26.36_ds__dkfntngkzsj5zq_realtime.log`）：
  1. 11:27:24 打开 `FirstAdoptPet` → 11:27:40 点领取，抽到「啾咪(chickA)」，`ServerRPC_FirstAdoptPet` 存档 `FirstAdoptPet=false`。
  2. 11:27:42 打开 `ChongWuChouQu` 开蛋动画 → 11:27:50 `Pet3DDisplayManager.SpawnPreviewModel` 生成 3D 预览 Actor 并起 SceneCapture。
  3. 11:27:52 关闭孵化预览（`endReason=ChonWuFuHuaClose`）→ 恢复引导面板。
  4. 11:27:54 引导点「继续」→ `RequestTutorialTeleport(areaName=Feed)` → 11:27:56 落到喂食区 `WSQY_18`。
  5. **11:27:57.401 客户端 `LogD3D11RHI: Error: Bound Layout='FPrimitiveUniformShaderParameters' Shader=''` → 紧随 D3D11Commands.cpp:1825 断言**
     `BufferLayout.GetHash() == Shader->ShaderResourceTable.ResourceTableLayoutHashes[BufferIndex]`，弹出 Assertion 对话框。
  6. 帧号停在 1290 不再增长；DS 侧 11:30:11 打印 `OnNetConnectionLongTimeNoReceived ... DeltaTime=[135.03]`、`LostConnection: LongTimeNoReceived` 并把玩家判掉线 —— 即「卡死」是断言弹框阻塞主循环，**不是 Lua 死循环**。
- 排除项：
  - Lua 侧无异常刷屏型死循环；掉线前最后 5 秒业务日志正常（`AN_WSAN+Construct`、`SetWorkArea`、`RestorePlayerAnimationMode` 均成功）。
  - `AmortizedCleanupArray` 32768→6674 为进图后组件异步清理的收尾，未见异常膨胀。
  - 16 份历史客户端日志中该断言**仅本次出现**（首次），属偶发。
- 关联工程缺陷（同一次会话确认）：
  1. `Pet_C.Player` 变量类型为 `ABP_PlayerPawn_C*`，而工程实际 Pawn 是 `UGCPlayerPawn_C` → `Pet.lua:3823 / 3871 / 2296` 赋值时抛 `LuaExtend_FetchValue` LuaException（**每只宠物 2 次**：BeginPlay 一次 + 5 秒延迟回调一次）。`self.Player` 因此恒为 nil，依赖它的宠物名/打工通知逻辑长期退化到兜底分支。
  2. `OpenShop:TextBlock_55_Text` 是 UMG 属性绑定，引擎每帧回调；旧实现每帧调一次 `UGCPawnAttrSystem.GetPlayerName`，该接口每次还额外打印 2 条日志 —— 实测 19 秒 487 条，属纯噪音与移动端每帧无谓开销。
- 修改：
  1. `Script/Blueprint/Prefabs/UI/OpenShop.lua`：`TextBlock_55_Text` 增加「按 Pawn 缓存昵称」（模块级 `CachedNamePawn / CachedPlayerName`），Pawn 变化才重新取；取到空值不写缓存，下帧继续重试。
  2. `Script/Pet3D/Pet3DDisplayManager.lua`：`DestroyPreviewModel` 与 `SpawnPreviewModel` 的「切模型销毁旧 Actor」两处，均改为**先 `bCaptureEveryFrame=false` / `bCaptureOnMovement=false` 停捕获，再 `DestroyActor`**，消除「销毁同帧 SceneCapture 仍提交一次绘制、以空 Shader 绘制失效网格」的竞态。
  3. `Script/Common/Utils/NewPlayerTutorial.lua`：`RequestTutorialTeleport` 在发传送 RPC **之前**兜底调 `CF_FWDRPC.ClientDestroyPreviewModel`，防止某条关闭路径漏销毁时预览 Actor 滞留旧区域、传送触发流式卸载后仍被 SceneCapture 逐帧绘制。
- 验证：三文件 `luaparser` AST 通过；关键串已从磁盘回读核对（`OpenShop.lua:635-663`、`Pet3DDisplayManager.lua:335-336 / 531-532`、`NewPlayerTutorial.lua:162`）。
- 状态：代码已改，静态校验通过；**待 PIE 复测**（领养→开蛋→关闭→点继续传送，观察是否仍弹 Assertion；同时确认主界面 LuaLog 不再出现 `[UGCPawnAttrSystem.GetPlayerName]` 刷屏）。
- 未处理（需拍板）：`Pet_C.Player` 变量类型改 `UGCPlayerPawn_C` 属资产改动（需重新编译蓝图，若蓝图内有 `ABP_PlayerPawn_C` 转换节点会断链），本轮未动。
- 备份：`D:\知识库\和平精英绿洲起源\备份\pet_paradise\20261020_领取宠物后卡死\`（`OpenShop.lua.bak`、`Pet.lua.bak`、`NewPlayerTutorial.lua.after_preview_clean`）。

## 2026-11-11 「Lua Script Name Conflict」弹框（摩天轮：Lua 类表预初始化撞蓝图变量）

- 现象（用户贴图）：测试地图时连弹 5 个 `Lua Script Name Conflict` 对话框，逐条报
  `The game object [BlueprintGeneratedClass /pet_paradise/Asset/Blueprint/motianlunNew.motianlunNew_C] and its Lua script [.../Script/Blueprint/motianlunNew.lua] both define the same name [bIsRunning / AccumulatedYaw / CurrentSpeed / Phase / PhaseElapsed], which is a naming conflict.`
- 取证（资产 JSON，`UAssetGUI tojson Asset/Blueprint/motianlunNew.uasset`）：
  该蓝图 `VarName` 列表恰好就是这 5 个变量（`AccumulatedYaw` / `CurrentSpeed` / `Phase` / `PhaseElapsed` 为 `CPF_Edit+CPF_BlueprintVisible+CPF_DisableEditOnInstance`，`bIsRunning` 额外带 `CPF_Net`）。
  蓝图资产 mtime = 2026-11-11 10:25（今日被改动/重编），Lua 为 2026-10-19，因此是**蓝图侧新增变量后与 Lua 类表默认值撞名**。
- 根因：`motianlunNew.lua` 第 24-29 行在**类表**上预初始化了这 5 个名字（`motianlunNew.bIsRunning = false` 等）。
  引擎的绑定检查只允许 Lua 复用与「C++ Implement/Native 函数」或「蓝图函数」同名的名字；
  类表键与蓝图**属性（变量）**同名即判定命名冲突，多条各弹一个框。运行期用 `self.XXX = v` 写实例属性不受影响。
- 修改：`Script/Blueprint/motianlunNew.lua` 删除这 5 个类表默认值（保留纯 Lua 字段 `_MotionStarted/PawnAttached/...`），
  5 个变量本来就已在 `ReceiveBeginPlay` 里用 `self.Phase="maintaining"`、`self.CurrentSpeed=MAX_SPEED`、`self.bIsRunning=true` 等逐实例初始化，行为不变。
- 全项目体检：写了扫描器（`local X = {}` 类表 + 顶层 `X.field =` 赋值，再比对同名蓝图资产里是否存在该名串），
  覆盖 228 个类表模块，**除 motianlunNew 外 0 处同类隐患**（用改前备份做对照，扫描器能准确命中这 5 项，非空跑）。
- 验证：`luaparser` AST 通过（950 行）；磁盘回读确认 5 个类表键已无残留；无外部脚本引用 `motianlunNew.<这 5 个名字>`。
- 状态：代码已改，**待 PIE 复测**（重新开图测试，确认不再弹框、摩天轮照常转且 UI 的 Phase/CurrentSpeed 正常）。
- 备份：`D:\知识库\和平精英绿洲起源\备份\pet_paradise\20261111_摩天轮Lua命名冲突\motianlunNew.lua.bak`。

## 2026-11-11 「Ensure condition failed: HintUIClassMap.Contains(HintUIType)」弹框（引擎侧，非工程缺陷）

- 现象（用户贴图）：客户端弹 `Ensure Condition Failed`，提示「应用遇到内部异常，可继续运行」，内容
  `HintUIClassMap.Contains(HintUIType) [PCWidgetCreateManagerTypes.cpp:19]`。
- 现场（`Clientlog/FullLog/2026.11.11-11.08.50_client__dkfntnzl1emzdr_p10001.log:244357`）：
  1. `11:15:15.384` HUD 样式卸载重载：`ASTExtraPlayerController::UnLoadUserWidgetStyle` → `LoadUserWidgetStyle`（官方 HUD，不是我们脚本发起的）。
  2. `11:15:15.423/428` 消耗品栏重建首帧：`UAEUserWidget first paint: ConsumableItem_UIBP_Cur` → `ConsumableItemList_C_0`。
  3. `11:15:15.428` 打印脚本栈 `PCWidgetCreateManager.CreateHintUIs ← OnUAEUserWidgetFirstPainted`（框架 Lua，非工程脚本）。
  4. `11:15:15.455` **Ensure**；随后 `FPCHintUIPool::GetHintUI failed: HintUIClassMap missing HintUIType=1`
     → `PostHintUIGetOrCreate HintUI=None` → `UPCWidgetCreateManager::MountWidget Invalid input param`。
  5. 弹框 `Blocking=false`；进程继续跑到 `11:17:08`（用户手动停 PIE）才结束，**无 Fatal/AccessViolation**。
- 判据：
  - `FPCHintUIPool.HintUIClassMap` 是 `ULuaMapHelper<EHintUIType, UPCHintUI>`（`PCWidgetCreateManagerTypes.lua:13`，标 `<ReadOnly>`），
    由 C++ 在 `InitHintUI()` 里填充，工程侧无写入入口；工程内（含 `Asset/**`、`Script/**`、`ExtendResource/**`）搜
    `HintUI / HintUIClassMap / SkillHintUIConfig` 只命中 `Pet.lua` 的注释，**没有任何代码或资产参与**。
  - 可执行文件里 `EHintUIType` 只有两个枚举名：`EHUT_Common` / `EHUT_LongPress`。本次 `HintUIType=1` 缺失，
    而 0（Common）是正常的（同帧 `PC_Ver_HotKeysList_UIBP` 提示条创建成功），故 1 只能是 **EHUT_LongPress（长按提示）**。
  - 结论：UGC 运行环境没给「长按」这一档注册提示控件类，引擎按 ensure 报出来。**属引擎/官方内容缺口，不是本工程缺陷**。
- 影响：仅「长按」类按键提示条挂不上（`MountWidget Invalid input param`），玩法与其它 UI 不受影响；弹框非阻塞。
- 是否复现：全部历史日志仅此 1 次；11:17 的复测会话里消耗品栏根本没绘制，`GetHintUI failed` 0 次。
- 处置：**不改代码**。若要让长按提示真正生效，需要做一个 `UPCHintUI` 子类（能接 `SetHintUIInfo`/`ShowHintKey`）并在引擎侧注册为
  `EHUT_LongPress`，这是加功能而非修 bug，且注册位不在工程可控范围内；可向官方反馈「UGC 模式 EHUT_LongPress 未注册」。
- 备份：无（未改任何文件）。

## 2026-11-11 新版本兼容性全面排查（编辑器 2026-11-06 构建）

- 版本判据：`Binaries/Win64/ShadowTrackerExtraUGCEditor.exe` mtime = 2026-11-06 10:31，AppVer `10027000d3f5c-`；
  新版本新增了 `UGCResourceDaemon` 静态检查（启动即跑，逐条输出 Warning），并要求 Lua 绑定名不得与蓝图**属性**重名。
- 本次排查覆盖 5 项，结论：

| 检查项 | 结果 |
|---|---|
| 官方 luacheck（`SpeedupSync/luacheck`，PIE 前强制） | **通过**：`output/check.txt` = `All lua file num=479, fileErrNum=0, allErrNum=0`（11:17:25 最新一次）；`FuncName` 33 个禁用函数真实调用 **0** |
| Lua AST 解析 | 479 个 lua（Script + ExtendResource）**0 失败** |
| Lua 类表/函数名 vs 蓝图变量（新版本强制） | motianlunNew 已修；全项目 67 个候选逐个转 JSON 比对 `VarName`，**0 处残留冲突** |
| Lua 绑定清单 `UGCLuaBindFiles.txt` | 485 条，磁盘 lua **0 个未登记**，6 条 `Asset|...` 是目录映射行非脚本，无缺失 |
| 弃用 API | `UGCMobPawnSystem` / `UGCPawnSystem` 项目内使用 **0**（已全用 `UGCGenericCharacterSystem` / `UGCPlayerPawnSystem`） |

- `UGCResourceDaemon` 告警全量盘点（共 461 条，明细见报告）：
  - 废弃 API `UGCWidgetManagerSystem.*` **316 处**（DestroyWidget 131、HideWidget 126、SetWidgetLayout 32、ShowWidget 9、AddToSlot 5、RemoveFromSlot 5、GetSubWidget 3、CreateWidget 1、GetAllWidgetsOfClass 1）。
    官方存根已标 `@deprecated`，替代为 `UGCWidgetUtility.*`，**签名与语义一致**（逐个比对过 HideWidget 文档）。目前仍可用，属未来移除风险。
  - 实参数量与签名不一致 **239 处**：其中 152 处是 `UnrealNetwork.CallUnrealRPC`（末位变参，**误报**）；
    其余多为可选参数缺省（`AddItemV2` 缺 PresetIdx、`GetAllPlayerController` 缺 NotIgnorePureSpectator、`SpawnActor` 缺 Owner、`GetPlayerArchiveData` 缺 ChunkIndex），行为与现状一致。
  - 定义全局变量 33 处；Tick 内打日志 19 处。
- 本轮修复（1 个文件，`Script/Blueprint/Prefabs/Monsters/MonterBase/PetBase.lua`）：
  1. `UGCGameSystem.ClearTimer(SeTimer)` → `ClearTimer(self, self._SeTimer)`（**真 bug**：签名是 `(Object, TimerHandle)`，少传 Object 等于清不掉定时器；全项目仅此 2 处写成 1 参，其余 60+ 处都是 2 参）。
  2. `SeTimer` 全局句柄 → `self._SeTimer`（多实例互踩）。
  3. `UGCPlayerState = ...` 补 `local`（原写法把引擎类名 `UGCPlayerState` 覆盖成实例，后续任何 `UGCPlayerState.X` 静态访问都会出错）。
  - 注：`Pet_C` 继承的是 `BP_UGC_GenericMobPawn_Base_C`，不是 `PetBase_C`，故该文件当前基本处于休眠态，修复属止损。
- 待决策：316 处废弃 API 迁移（纯机械改名，可脚本批量 + AST 校验 + 回读），未执行——涉及 100+ 文件，需先确认是否现在动。
- 明细报告：`D:\知识库\和平精英绿洲起源\备份\pet_paradise\20261111_新版本兼容性排查\新版本兼容性排查报告.md`。

## 2026-11-11 UGCObject 1099 行（改名卡）图标引用失效，阻塞上传验证

- 报错（上传时的「数据表预上传验证」页）：
  `[UGCObject] Row=1099, Col=ItemSmallIcon_n: 引用的资源不存在或路径无效: /Game/UMG/Texture/Lobby_NoAtlas/Supply/008_08_2_Yundonghui_BoxStyle.008_08_2_Yundonghui_BoxStyle`
- 定位：`Row` 是**行名**（不是下标，表共 37 行 1001~1036 + 1099），该行 `ItemName=改名卡`、`ItemDesc=修改宠物名称`。
  全表只有这一行用 `/Game/UMG/...` 这个路径，其余 35 个图标走 `/pet_paradise/...` 或 `/Game/Arts/...`。
- 根因：该贴图在 11-06 新版本包里**已不存在**。证据：编辑器内 `ue.load_object(Texture2D, ...)` 明确报
  `Package does NOT exist on disk`；而 `resolve_asset` 对 `Yundonghui` / `Lobby_NoAtlas` 均检索不到；
  同表其它 `/Game/Arts/...` 贴图能正常加载（说明不是 /Game 整体不可用）。
  日志里的 `LogLinker: 资产"…"版本不匹配` 是加载失败时的连带信息，`/Script/UnrealEd` 等无关资产也有，**不能当作判据**。
- 修复：`Row=1099` 的 `ItemSmallIcon_n` 改为官方标准改名卡道具图标
  `/Game/Arts/UI/TableIcons/ItemIcon/Card/ReNameCard_128.ReNameCard_128`（128px，已验证可加载）。
- 写入手法（踩坑记录）：`data_table_modify_row` 直接传字符串 / 字典 / `ue.FSoftObjectPath` 均报
  `unable to set field 'ItemSmallIcon_n'`；**可用做法**是取 `data_table_find_row` 返回结构体的
  `ItemSmallIcon_n` 活视图 → `s.set_field('AssetPathName', 全路径)` + `s.set_field('SubPathString','')`
  → 再把该结构体作为 value 传给 `data_table_modify_row` → `dt.save_package()`。
- 验收：
  - UAssetGUI 回读磁盘：37 行行名不变，逐单元格 diff **仅 1 处**变化（Row=1099 / ItemSmallIcon_n）。
  - 编辑器内逐个加载 37 行图标：**37/37 成功**。
  - 扩展扫描：全项目 41 张数据表、135 个软引用去重后逐个核对，133 个有效，剩余 2 条是
    `/Script/Engine.Texture`（类型默认值）与空值，**无其它失效引用**。
- 备份：`D:/知识库/和平精英绿洲起源/备份/pet_paradise/20261111_UGCObject失效图标/`（`UGCObject.uasset.bak`、`UGCObject.json.before`）。

## 2026-11-20 月卡/季卡「购买当天重登重复领奖」与「绿洲币不足无提示」

### 问题3：绿洲币不足点购买无反应无提示（已修）

- 定位：`Script/Blueprint/Prefabs/UI/ShanDian/ShanDian_FL.lua`
  `Image_528_OnMouseButtonDownEvent`（月卡 9000017，300 币）/ `Image_582_OnMouseButtonDownEvent`（季卡 9000018，880 币）。
- 根因：不足分支写的是 `if MyTicket < 300 then --[[ output log disabled ]] return nil end` —— 静默 return，
  既无 `TiShi` 也无屏幕提示，玩家感知就是「点了没反应」。日志中该分支打印全部被禁用，与此吻合。
- 修复：改走统一入口 `BackpackCapacityHelper.NotifyTip`，并把单价/文案提为常量：
  `MONTH_CARD_PRICE=300` / `SEASON_CARD_PRICE=880` / `MONTH_CARD_NOT_ENOUGH_TIP` / `SEASON_CARD_NOT_ENOUGH_TIP`；
  `GetTicket` 用 pcall 包裹并初始化为 nil，查询异常时提示 `TICKET_CHECK_FAILED_TIP`，与「余额不足」区分。

### 问题2：买完当天退出重进，月卡/季卡奖励重复发放（已修）

- 日志实证（客户端，`d0f66a27`，购物会话 `d0f70914` 之后）：
  - `18:42:56` 月卡到账 `8310005/8310012`（购买礼包）+ `8310009`（当日营养剂）；`18:43:46` 季卡到账 `8310015/8310013`；`18:43:46` 的 `8310003` 当时未到账（进待补发队列）。
  - `18:49:07.754` 重登瞬间客户端收到 `UGCGameState_C_0:OnMonthlyCardChanged` —— 该 RPC 全项目只有一个发送点
    `PlayerGetMSCard.Execute`，且只在「本次真的发放了每日权益」时发送 ⇒ **服务端在重登时又判了一次「可领」并重放领取弹窗**。
  - `18:49:08` 背包全量同步 27 件（26 件原有 + 补发的 `8310003`），两次重登（18:49 / 18:50）都是 27 件，
    `19:31` 会话 22 件 —— **同一 ID 始终只有 1 个实例**，所以玩家看到的「又发一次」主要是**弹窗重放**，
    实物层面则体现为「离线托管时长」这类累加属性的静默重复（`GrantDailyBenefits` 里的 `OfflineIncomeTime` 无幂等）。
- 根因（三处）：
  1. 幂等只靠存档 `NextDayTime` 时间戳，而发放后的存档写入走 `ControllerExitGame.UpdatePlayerArchive`，
     该方法在「已有存档操作进行中」时会**直接返回 false 拒绝写入**，调用方只打一行日志就作罢 ⇒ 状态没落盘，下次登录重发。
  2. 季卡 `SeasonCardBenefitHelper.GrantDailyBenefits` 用「背包里还有完美打工卡」当幂等，玩家把卡用掉后数量归零，
     同一天重登会被判成「未发放」再补一张；同函数里的离线托管时长是**无条件累加**，没有任何当日保护。
  3. 购买路径与每日路径各写一套 `NextDayTime`，购买当天已发但时间戳没存住时，两条链路都会再发一次。
- 修复：
  - `PlayerGetMSCard.lua` 新增存档字段 `MonthlyCardDailyClaimDate` / `SeasonalCardDailyClaimDate`（值 = `YYYY-MM-DD`），
    作为**第一幂等门槛**（与时间戳解耦）：当日已领 → 直接跳过发放、不弹窗，并把滞后的 `NextDayTime` 修复到下一次刷新点。
  - 新增 `SaveCardArchivePatchWithRetry`（最多 3 次）替代所有发放后的存档写入，覆盖 `UpdatePlayerArchive` 的并发拒绝窗口。
  - 购买回调（月卡/季卡）也写当日标记，同一天连买不再重复发当日奖励。
  - `SeasonCardBenefitHelper.GrantDailyBenefits` 增加 `claimDateStr` 参数：有日期上下文时按「玩家+日期+补发序号」做运行期去重，
    且**不再**用「背包里有卡」拦（否则连续 3 天没登录只会补到 1 张卡）；无日期上下文的旧调用方保留原兜底。
- 验证：新增离线冒烟 `.workbuddy/tmp/smoke_card.lua`（桩件加载真实模块，29 条断言全绿），覆盖：买卡当天首登、
  同日重登、用掉卡后重登、存档首次被拒、跨天、连续 3 天补发、同日再登。同一套用例跑**修改前**代码有 7 条失败，
  其中 `次日托管时长` 期望 2 实得 4（重复累加）、`补发完美打工卡` 期望 3 实得 1，与线上反馈一致。
- 附带口径变化（需产品确认）：完美打工卡不再受「背包已有就不发」限制，改为「每天一份、可累积」；
  这是为了修掉「玩家攒着卡不消耗 → 每日权益永久领不到」的漏发。

## 2026-11-23 绿洲币商品：官方二级确认弹窗图标与自定义弹窗不一致（已修）

### 现象
- 点「道具 → 永久托管特权（Shop.YJTGK / 9000014 / 1000 币）」：
  自定义确认弹窗显示**紫卡** `TuPian/ShanDian/DaoJu/DJ9`，点购买后官方「购买」二级确认弹窗却显示**黄色箱子 80%**。
  描述文字两边一致，只有图标不同。

### 取证
1. `Shop.uasset`（UABT 转 JSON）：`YJTGK` 行 `Texture` 是 **ObjectProperty（硬引用）**，`value=-36` →
   Import[35] `DJ9`，outer `/pet_paradise/TuPian/ShanDian/DaoJu/DJ9`，即紫卡。`ItemID=9000014`、`Price=1000`。
2. 自定义弹窗 `QueRen:Image_130_Brush` 返回 `{ ResourceObject = self._productTexture }`，直接绑对象 → 显示紫卡正确。
3. 官方弹窗图标 = `BuyUGCCommodity2(ProductID, Icon, Desc, Count)` 的 `Icon`；官方文档写明
   `UseUGCCommodity2` 的 Icon「填 nil 则使用 UGCObject.ItemSmallIcon」，`BuyUGCCommodity2` 同源。
   9000014 的 ItemSmallIcon 正是黄色箱子 80% ⇒ **Icon 没生效，官方回落了配置小图标**。
4. 为什么没生效：4 个 QueRen 变体统一写
   `local assetPath = string.match(tostring(texObj), " ([%S]+) @")`，
   依赖 tostring 必须输出 `ud_object[Texture2D /x/y/z.Z @0x...]` 这一种格式。
   格式一变即静默 `or ""`，且无任何报错 → 空串传给官方 → 回落配置图。
   同一行的 `Introduction` 走的是普通字符串列，所以描述正常，只有图标坏 —— 与截图完全吻合。
5. 客户端日志佐证：1,017,270 行里 `@0x` 出现 **0 次**、`ud_object` **0 次**（项目打印虽多被禁用，
   但该正则依赖的格式在日志中无任何痕迹）；而唯一被验证能真正加载的图片形式是
   `UImage::SetBrushImageReferenceWithColor[/pet_paradise/Asset/PhotoUI/CardOfReward/MonthCard.MonthCard]`
   → `UImage::OnAsyncLoadAssetComplete OK ImageSize[128.000000,128.000000]`。

### 修复
- 新增 `Script/Common/Utils/CommodityIconHelper.lua`：
  - `ResolveTexturePath(texture)`：字符串直通 → FSoftObjectPath 结构 → **引擎 GetPathName 系列**
    （`UE.GetPathName` / `UE.LuaGetPathName` / `KismetSystemLibrary.GetPathName` / `UKismetSystemLibrary.GetPathName`
    / `Texture:GetPathName()`，逐个 pcall）→ 最后才回落 `tostring` 描述串（正则放宽为通用资产路径，兼容有无 `@0x`）。
  - 挂载名归一化：把 `/5202828664660827002/...` 换成 `/pet_paradise/...`（后者有实测加载成功证据）。
  - `Buy(productID, textureOrPath, desc, count, tag)`：统一购买入口。**解析失败时传 nil 而不是空串**
    （空串会让官方画空图，nil 才是官方「用配置图标」的正规分支），并打告警日志便于定位。
- 接入点（全部替换掉 `BuyUGCCommodity2` 直调）：
  `QueRen.lua`（Shop 绿洲币商品）、`QueRenCWLZB.lua`（宠物绿洲币购买）、
  `ShanDian_FL.lua`（月卡 9000017 / 季卡 9000018）。
  `QueRenCWJB`（宠物蛋，走服务端 RPC 扣金币）、`QueRenDJJB`（金币商店，走 RPC）不弹官方二级确认，
  但同样把图标解析换成 helper，避免以后接入时再踩。
- `UGCLuaBindFiles.txt` 登记 `Script/Common/Utils/CommodityIconHelper.lua`（按字母序插在
  CleanPetSlotManager 与 CurrencyFormatter 之间）—— 漏登记会导致上传后 require 失败。

### 验证
- `luac -p` 6 个文件全过。
- 新增离线冒烟 `.workbuddy/tmp/smoke_commodity_icon.lua`（21 条断言全绿）：字符串/FSoftObjectPath/userdata 各分支、
  UGC ID 前缀归一化、`@0x` 与无 `@0x` 两种 tostring 格式、无法识别对象返回空、Buy 空路径降级 nil、失败告警日志。

### 同类隐患（本次未改，避免影响存档格式）
- `Script/Blueprint/UGCPlayerState.lua:223` 用同一套 `string.match(tostring(Texture), " ([%S]+) @")` 取宠物纹理路径
  写入存档。若该正则失效，宠物 `TexturePath` 会存成空串。读取方按相对路径使用，
  与本次 Icon 的「完整资产路径」口径不同，改动需同步迁移存档，故本轮不动。

## 2026-11-23（续）iPad 仓库「页面重叠」、开局「装备失败！」、月卡季卡奖励累积口径

### 问题1：iPad 打开仓库页面重叠（已修，根因=两个 text1 实例同时存活）

- 截图取证（`Clipboard_Screenshot.png`，909×633）分区 5 倍放大后逐处比对：
  - 左侧宠物列表是**两列**：屏幕最左一列被裁掉一半（只露出白猫/黄兔的右半边），右侧一列完整；
  - 标题 `LEVEL 2.0` 面板出现**两份**——最左一份被压到屏幕外只露 "LE"/"2"，右侧一份完整；
  - 右上角两个 `X` 关闭按钮**大小不同且互相压住**，右边那个被屏幕边缘裁切。
  - 三处偏移方向不一致（左边缘向左溢、右边缘向右溢）⇒ 不是单一控件裁切，而是**两个整体略不同的实例**叠在一起。
- 蓝图侧排除法：`Asset/UI/text1.uasset` 两棵 WidgetTree（本体 `text1` + CDO `text1_C`）各 87 个控件、关键控件位置完全一致，
  只有一个 `Leve` / 一个 `Close` ⇒ 蓝图里没有重复控件，问题在运行期实例数。
- 设计基准（UABT 读出）：根 `画布面板(CanvasPanel)` → `ScaleBox_0` → `SizeBox_0(1920×1080 固定)` → `CanvasPanel_1`。
  `ScaleBox` 走等比缩放，iPad 4:3 上按宽缩放、上下留边——与截图元素位置吻合（换算 `screen = design×0.473 + (0,61)`），
  说明**分辨率适配本身没问题**，不是 ScaleBox 的锅。
- 根因：构造入口不止一处（`OpenShop.Image_119` 有去重、`Adopt/Cube_Blueprint` 等入口没有），任一处漏清理就会叠两个窗口。
- 修复（`Script/UI/text1.lua`）：
  - 新增模块级 `ActiveInstance` + `RetireOtherWarehouseInstances(self)`，在 `Construct` 最前面统一兜底：
    回收除自己以外的全部 `text1_C` 实例（`HideWidget`→`RemoveFromSlot`→`RemoveFromViewport`→`DestroyWidget`，每步 pcall），
    并把 `UIUtils.LoadedUIWidgets["text1"]` 统一改指当前实例。**最新实例胜出**，避免"新窗口反而不显示"。
  - `Destruct` 改为只清理属于自己的登记（`ActiveInstance == self` / 缓存指向自己），
    否则回收旧实例时会把新实例的缓存清掉，下一次点击又建一个。
  - 全部包 pcall，`UGCObjectUtility` 不存在时自动退回按类扫描，不会阻断 Construct。

### 问题2：完美打工卡与月卡/季卡奖励的累积口径（已按需求确认）

- 需求口径：**完美打工卡每天一份、所有月卡/季卡奖励均可累积**（不因背包已有同类道具而跳过）。
- 现状核对：`PlayerGetMSCard` 每日发放按 `GrantCount`（补发天数）累加，`SeasonCardBenefitHelper.GrantDailyBenefits`
  在传入 `claimDateStr`（日期+补发序号）时**不再**用 `GetItemCountV2 > 0` 拦截；唯一残留的「背包有卡就跳过」
  只在无日期上下文的旧调用方兜底分支里，实际调用点都已带日期，不影响线上。
- `BackpackCapacityHelper.TryAddItem` 只在「背包格子满 / 持久化未完成」时拦截并写待补发队列，不按已有堆叠数拦截 ⇒ 累积成立。

### 问题4：进入游戏弹「装备失败！」（已修两处，仍待回归确认）

- 取证：
  - 项目 `Script/`、`Asset/`（UTF-8 + UTF-16LE 双编码全量扫）、`ExtendResource/` **均无「装备失败」字样**；
    官方 Lua 文档里只有 `UBackpackComponentV2.CanAttachToSlot_Implementation` 的描述提到"可能导致物品装备失败"
    ⇒ 这句提示是**官方原生背包的 toast**，不是项目文案。
  - 截图（`Clipboard_Screenshot-1.jpg`）对应时刻（服务器剩余 00:28:52）日志：玩家正开背包看 `8310003 高级托管卡`，
    日志刷出 `[BackpackUIComponent:CheckEquipItemToSuitableSlot] Type:6, 8310003` →
    `[Equip_WepEquip_UIBP:OnAttachSlotHightLight] Enter` → `ItemCanEquipToSlot is nil` ×6 →
    `LogItemUtilsV2: Warning: [GetAttachAllowSlots:1173] EquipmentObj interface is null` → `Slots is nil`。
    即**官方背包在给非装备类卡片算装备槽位，装备对象为空**，点下去就是原生「装备失败！」。
  - 另一条嫌疑路径：`UGCPlayerController:ApplyWeaponByCombatPower` 在开局 `AddItemV2(8310059)` 后**同帧**
    `EquipItemToAnySlotV2`。官方文档明确「由服务器实际执行，客户端拿到结果前本地数据不会立刻改变」，
    这种同帧硬装备在背包副本未就绪时会被判不可装备。
- 修复 1（`Script/GamePartCustom/BackpackV2/BP_BackpackUIComponentV2_Custom.lua`）：
  新增 `CheckEquipItemToSuitableSlot(DefineID, DataType)` 覆写——碎片/礼包直接不给装备入口；
  其余交给官方 `UGCBackpackSystemV2.CheckCanEquipItemToAnySlotV2`，**只有明确返回 false 才隐藏**；
  接口缺失/抛错/返回非布尔值时保持原行为（true），不误伤武器与护理道具。
- 修复 2（`Script/Blueprint/UGCPlayerController.lua`）：
  新增 `CanEquipItemSafely` 与 `TryEquipWeaponWithRetry`，把「加完同帧硬装备」改成
  「先校验 → 不可装备则 0.25s 后重试（最多 3 次）→ 最后一次强制装备兜底」。
  最后一次不校验，保证任何情况下玩家都有武器，不会因为校验不过而空手。
- 验证：新增离线冒烟 `.workbuddy/tmp/smoke_weapon_equip.lua`（从真实文件切出函数源码 + 桩环境执行，**14 条断言全绿**）：
  可直接装备一次到位、暂不可装备排重试、第二次成功、始终不可装备走强制兜底、校验抛错按可装处理、
  Pawn 无效直接退出、DefineID 为空不抛异常、校验接口缺失时保持旧行为。

### 问题4 复盘（2026-11-24）：真因是「重复装备」，上一轮两处修复方向都不对

- 用户反馈：问题4 未解决，怀疑是初始枪械装备导致。**用户的判断是对的。**
- 决定性证据（`Asset/Data/Table/UGCBattleItem.uasset` 转 JSON 后读行 8310059）：
  ```
  行 8310059  UZI冲锋枪   CanEquip=True  AutoEquipAndDrop=True  Consumable=False  ItemType=1  CustomizedType=ShootWeapon
  ```
  `AutoEquipAndDrop=True` ⇒ `UGCBackpackSystemV2.AddItemV2` 之后**引擎已经自动把武器装进主武器槽**。
  客户端日志佐证：`OnActorChannelOpen[LogicSocket[None]bAutoUse[0] ...ID[Type=[0] TypeSpecificID=[0]]]`
  → 2ms 后 `OnRep_OwnerClientCreateWeaponData[LogicSocket[MainSlot1]bAutoUse[1] ...ID[Type=[1] TypeSpecificID=[8310059] InstanceID=[33]]]`
  → `ASTExtraWeapon WeaponTickOptimizationOnEquipOrUnEquip bEquip[1]`，说明槽位是自动填进去的。
- 因此 `ApplyWeaponByCombatPower` 里 `AddItemV2` 之后那次 `EquipItemToAnySlotV2` 是**对已装备物品的重复装备**，
  官方判定失败 → 弹原生「装备失败！」。开局只发一次枪，所以表现为「进游戏弹一次」。
- 上一轮两处修复的问题：
  1. `TryEquipWeaponWithRetry` 的「校验 → 重试 → 最后一次强制装备」**把失败变成更多次失败**：
     自动装备已占槽时 `CheckCanEquipItemToAnySlotV2` 很可能返回 false，重试 3 次后强制装备，必然失败 → 照样弹。
  2. `BP_BackpackUIComponentV2_Custom:CheckEquipItemToSuitableSlot` 覆写属误判产物：
     物品表里 8310003（高级托管卡）`CanEquip=False`、8310015（打工收益卡）`CanEquip=False`，
     官方本来就不会给它们装备入口；日志里那次调用只是「逐物品询问」，不是弹窗来源。
     而且该覆写在客户端取不到 Pawn 时会把可装备物品的入口藏掉，风险大于收益。
- 本轮修复：
  - `Script/Blueprint/UGCPlayerController.lua`：
    - 删除 `WEAPON_EQUIP_RETRY_INTERVAL` / `WEAPON_EQUIP_MAX_ATTEMPTS` 与 `TryEquipWeaponWithRetry`，
      新增 `WEAPON_EQUIP_FALLBACK_DELAY=1.5` 与 `EnsureWeaponEquipped(PlayerPawn, DefineID)`：
      **先查 `UGCWeaponManagerSystem.GetCurrentWeapon`，手上有武器就直接返回**；
      确实空手且官方判定可装备才提交**一次**，不重试、不强制。
    - `ApplyWeaponByCombatPower`：`AddItemV2` 之后**不再调任何装备接口**，只记录 `CapturedDefineID`；
      1.5s 后的既有回调里，若所有武器槽都空，才调 `EnsureWeaponEquipped` 兜底，避免玩家空手开局。
  - `Script/GamePartCustom/BackpackV2/BP_BackpackUIComponentV2_Custom.lua`：撤回 `CheckEquipItemToSuitableSlot` 覆写，恢复官方行为。
- 验证：离线冒烟 `smoke_weapon_autoequip.lua`（工程外，切真实函数源码 + 桩环境）**15 条断言全绿**：
  静态断言「ApplyWeaponByCombatPower 内不再有非注释的手动装备调用」、已有武器不重复装、空手补装一次、
  官方判定不可装备时不提交（不弹窗）、校验抛错/接口缺失退化、Pawn 无效退出、空 DefineID 不抛、GetCurrentWeapon 抛错不崩。
  反向对照：旧代码第 1242 行 `self:TryEquipWeaponWithRetry(PlayerPawn, defineID, 1)` 会被静态断言抓住。
- 回归看点：进游戏不再弹；日志应出现
  `【UGCPlayerController+ApplyWeaponByCombatPower】分支: 武器由 AutoEquipAndDrop 自动装备，跳过手动装备`
  或（若走过兜底）`【UGCPlayerController+EnsureWeaponEquipped】分支: 手上已有武器，跳过装备`。

## 2026-12-04 教程结束操作按钮消失：终态交接改为百科接管布局（静态/离线验证，未 PIE/实机）

- 现象/范围（管理器项目 `e79cc741b6db4003a1c952e30c1f5c2f` / 条目 `733f66c4a4f547cdb90f765cee84987b`）：完成新手引导后操作按钮消失，多次点击其他功能后恢复。GET 条目时 `status=todo`、`records=[]`、`attachments=[]`；本轮只处理该条目，未授权 PIE，未读策划案，不改奖励/孵化/商城/其他条目。
- 根因（reason 证据）：`NewPlayerTutorial.HideTutorialUI` 隐藏面板时自带 `RestoreDefaultWidgetLayout`；complete/skip 收尾再执行「隐藏（恢复 Default）→ OpenMainHelpUI（Construct 切 ShanDian）→ 恢复 Default → 0.3s ForceRestoreDefault」，异步布局请求完成顺序不可控，最终可能停在 ShanDian 或 Default 覆盖百科；`MainHelpUI:Close/Destruct` 又各恢复一次。WidgetLayout 请求成功不等于引擎已应用。
- 核准的返回目标：只读 `ue_read status` + `ue_py` CDO 读取确认 `UGCPlayerController_C.MainUIClass = MainWidget_C`，`MainWidget_C` 父类 `UserWidgetLayout`，资产路径 `/pet_paradise/Asset/Blueprint/MainWidget.MainWidget_C`；不使用全局枚举，不改资产。
- 代码变更（2 个 Lua 文件）：
  - `Script/Common/Utils/NewPlayerTutorial.lua`：新增 `GAMEPLAY_WIDGET_LAYOUT_PATH` 与教程本地布局 epoch；`ApplyTutorialLayout` 失败重试受 epoch 约束（百科接管或新教程布局动作后失效）；新增 `HideTutorialPanelOnly`，`HideTutorialUI` 保留非终态隐藏的默认恢复；新增 `FinishTutorialHandoff`，complete/skip 终态只隐藏面板，百科确认 `IsInViewport` 后不写布局，百科加载/创建/视口失败单次恢复 MainWidget；`OpenMainHelpUI` 缓存复用必须 `IsInViewport`，不在视口则销毁重建，成功标记 `TutorialOwned/_TutorialOwnerController` 并 bump epoch；删除两处 0.3s `ScheduleLayoutRestore` 与函数。
  - `Script/Blueprint/Prefabs/UI/HelpUI/MainHelpUI.lua`：关闭/销毁共用 `_ReleaseLayoutOnce`，同一实例只恢复一次；教程实例恢复到 MainWidget，普通百科入口仍 `RestoreDefault`；只清 `owner._NewPlayerTutorialHelpUI == self` 的引用，新百科在视口时旧实例不覆盖布局。
- 验证（lupa 2.8 / Lua 5.5，真实两个模块 + 隔离平台桩；未 PIE/未实机）：
  - 两文件 `load` 语法通过；离线断言 A–G 全过（`ALL ASSERTIONS PASSED`）：complete/skip 百科显示后布局写入 0 次且 0 定时器；有效但不在视口缓存销毁重建 1 次、可修复时复用；加载/创建/视口失败各恢复 MainWidget 1 次；0.5s 失败重试在百科接管后失效、未接管时执行 1 次；教程 Close+Destruct 合计恢复 1 次、单独 Destruct 1 次、普通入口 RestoreDefault 1 次；旧实例释放不覆盖新百科；非终态隐藏继续恢复 Default。
- 未验证/边界：未 PIE/实机，按钮可见性、输入命中、真实异步布局完成顺序与关闭百科后的实际主界面仍需用户实测；`IsInViewport` 只证明在视口，不证明用户可见；管理器条目置 `pending_verification`，不标 done。
- 知识库：更新项目开发记录 `2026-12-04_教程结束操作按钮消失修复.md` 与项目索引互链；通用页 `2026-11-25_WidgetLayout请求不等于生效_MainUIClass覆盖与布局根核验.md` 补本轮交接经验（标注逻辑证据，非真机）。
- 状态：代码已修改，离线验证通过；界面行为待用户实测。

## 2026-12-04 购买商品后无获得商品弹窗：官方实收回执 + 独立展示实例（静态/工程外桩，未 PIE）

- 现象/范围（管理器项目 `e79cc741b6db4003a1c952e30c1f5c2f`）：购买商品成功后没有「获得物品」弹窗。只处理该现象：金币商店与官方商城购买成功通知；不新增发货、不改支付、不改专用权益/孵化流程，未授权 PIE。
- 修正：
  - `Script/Blueprint/CF_KHDRPC.lua`：新增商品目录映射与回执发送辅助（`25-98`）；`Server_SendLoad` 每控制器只绑定一次 `VirtualItemManager.AddItemResultDelegate`（`1740-1756`）；金币购买 RPC 保留原校验/容量/扣费与单次 `AddItemV2`，改为消费官方实收返回、缺失才用 `GetItemCountV2` 前后差，失败/不确定不弹，部分到账提示「实收 n/m」（`2430-2485`）；新增 `OnShopPurchaseVirtualItemResult`，只接受 `bSucceeded`、`Source=Buy(1)`、当前 PlayerKey/有效控制器、未 `_ArchiveExitStarted`，遍历 `ItemList` 正整数项并按目录 `Executor=VirtualItem` 转实体ID（`2497-2527`）。
  - `Script/Blueprint/UGCPlayerController.lua`：服务端 `ReceiveEndPlay` 解绑虚拟物品结果委托并清状态（`721-732`）；客户端 `ReceiveEndPlay` 置 `_ShopReceiptClientClosed`、移除独立弹窗并清列表/序号（`696-709`）。
  - `Script/Blueprint/CF_FWDRPC.lua`：新增 `ClientShowShopPurchaseReceipt(itemIDs,counts,sequence)`（`2947-3029`），只接受客户端、本机控制器、未退出；序号丢弃重复/乱序；用 `Mail_ItemGet_UIBP_C` 独立实例 `AddToViewport(1500)`，弹窗可见时按物品合并数量，已关闭则重新开始。
  - `ExtendResource/Mail/OfficialPackage/Script/Mail/Arts_UI/UIBP/Common_Item_BP.lua`：仅对 7 个金币商店实体背包ID走 `UGCItemSystemV2.GetItemIconTextureV2` + 软路径异步加载，加载前 `SetBrush(nil)` 清复用旧图，回调校验 `_item_id`（`18-28`、`156-194`）；其余物品保持原 `UGCObject` 取图。
- 验证（工程外 throwaway Lua 桩，lupa 2.8 / Lua 5.5；未 PIE/未实机）：
  - 四个改动文件 `luaparser.ast.parse` 全部通过；环境无 `luac`，未执行 `luac -p`。
  - 服务端断言通过：虚拟结果 1027×6 → 8310075×6；1016×1 → 8310010×1；`Source=2`、虚拟宠物1036、权益1020/1021、PlayerKey 不匹配、失败结果、`_ArchiveExitStarted`、金币抑制窗口均零回执；金币 RPC 实收 2→弹 2、部分 1/2→弹 1+提示、官方返回 nil 时前后差 2、异常零回执、8310074 原样展示；序号递增。
  - 客户端断言通过：首弹 8310075×3；重复序号丢弃；可见时连买合并为 ×6；关闭后重置为 ×2；非本机PC、关闭标记、服务端权威、非法条目均忽略。
  - 桩脚本位于工程外临时目录，运行后已删除；不冒充运行 UI 实测。
- 未验证/风险：
  - 未 PIE/真机：弹窗层级、按钮命中、合并视觉效果与关闭后重置需用户实测。
  - 真实 `ItemList` 键形态（虚拟ID/实体ID）未有本轮运行日志；实现接受两类白名单键，未知键安全跳过。
  - 金币发放若异步超过 2s 抑制窗口，理论上可能重复弹窗；不保证上游订单 exactly-once。
  - 既有「先扣金币后发货失败」窗口未消除；本批不退款、不补发；虚拟到账不证明实体转包完成。
- 知识库：新增项目页 `蓝图与UI/2026-12-04_购买商品获得弹窗.md`、通用页 `知识/通用/UI与交互/2026-12-04_自定义商城购买回执与获得弹窗.md`，并登记项目索引与通用目录。
- 状态：代码已修改，静态与工程外桩验证通过；无在途写入；管理器条目保持 `pending_verification`，未标 done。
- 修正（2026-12-04，reason 复检后本批受限修复）：
  - 失败方案与原因（保留证据）：第一版用 `SHOP_RECEIPT_GUARD_SECONDS=2` + `_ShopReceiptCoinShopGuard` 在金币 `AddItemV2` 前后设全局抑制，并在 `OnShopPurchaseVirtualItemResult` 入口整段 `return`。该做法把「实体 AddItemV2 会触发合法虚拟 Buy 委托」当事实，但无运行时证据；同时 2 秒窗口会吞掉同一玩家随后合法的绿洲币 `Buy` 回执。已整段删除常量、定时器、设标与提前返回，并删除 `UGCPlayerController.ReceiveEndPlay` 的对应清理。
  - ID 域修正：`GetShopReceiptMap` 改为 `VirtualSet`（仅目录原 `VirtualItemID`）与 `BackpackSet`（仅 `Executor=BackpackItem` 的 7 个实体 `BackpackItemID`）；`BuildShopReceiptItems` 只接受原虚拟 key 与原实收 `Count`，不再转实体、不再乘份数、不再兜底实体 key。官方虚拟回执现直接展示 1016/1027 等虚拟ID；金币实体回执仍展示 8310075 等实体ID，两套编号不互转。客户端协议平行数组不变。
  - 图标：`Common_Item_BP.InitUI` 的金币 7 项分支不再调用未证参数的 `IconImage:SetBrush(nil)`，改用 `SetVisibility(ESlateVisibility.Hidden)` 暂藏；异步回调保留 `UE.IsValid`/`_bDestroying`/`_item_id==reqItemId` 校验后设置纹理并恢复 `SelfHitTestInvisible`；复用行时旧金币回调不覆盖新行。未改 `Destruct` 既有 `SetBrush(nil)`。
  - 验证（工程外一次性 Lua 桩，lupa 2.8 / Lua 5.5；桩从真实文件抽取函数与 37 项目录，不抄函数；未 PIE/未实机）：四改动文件 `luaparser.ast.parse` 通过；A 金币 8310075 实收 1 + 两笔 `Buy{1027=6}` → 3 条回执序号 1/2/3，客户端合并为 8310075×1 + 1027×12，重播末序号不累加；B 金币请求 3 实收 2 → `AddItemV2` 1 次/回执 1 次/提示 2/3，实体 key 的 Buy 与非 Buy 零回执；C `Buy{1016=1}` → 服务端与客户端行均为 1016，`Common_Item_BP` 图标表查询键 1016 且金币图标 API 0 次，复用行旧金币异步回调不覆盖新行；D 失败/非本人/非 Buy/退出/零实收/不确定/客户端关闭均不弹，折叠后新序号从新列表开始。环境无 `luac`，未执行 `luac -p`，不写「luac 通过」。
  - 状态：代码已修改，静态与工程外桩断言通过；**未 PIE/真机**，界面行为待用户实测；管理器记录 status=`pending_verification`，不标 done。

## 2026-12-04 绿洲币购买狐狸无孵化UI：开蛋/结果页旧UI缓存清理（真实函数提取桩，未 PIE）

- 现象/范围（管理器项目 `e79cc741b6db4003a1c952e30c1f5c2f` / 条目 `f122dcaeac0a4ba18ea3724436162ed3`）：用户反馈绿洲币购买狐狸后没有孵化 UI。只处理孵化展示的 UI 缓存生命周期；不改支付/扣券/发宠/售罄位，不改普通商品获得回执，不改 `CF_KHDRPC`/`UGCPlayerController`/队列全局语义，不改全局 `UIUtils.LoadUI`；未授权 PIE。
- 诊断证据边界（保留）：附件日志 `C:/Users/Administrator/AppData/Local/Temp/OMP-f122dcae-hatch/14ef1e1a-ee4e-11f1-8b87-1e388fef815a.log` 第 334649-334658 行出现 `SetVisibility Error, expect UWidget, got ChonWuFuHua_C(invalid)`，栈 `ChongWuChouQu.lua:192 OnTimerComplete -> UIUtils.lua:92-94 LoadUI`；同目录定向证据 `evidence-hatch-chain.txt`。附件不含 9000049/订单/事件标识，不能证明狐狸与同笔支付因果；不能把无 `OnBuyPet`/入口日志当未调用。`UIUtils.lua:89-104` 的 `pcall(SetVisibility)` 对已销毁控件只让引擎打日志不抛错，故 `LoadUI` 会把 invalid 缓存当有效返回；`:256-276` 已记录该行为。绿洲币直购 `OnBuyPet` 成功已发一次孵化通知，不补 RPC；券兑换缺通知不并入本批。
- 代码变更（3 个 Lua 文件，仅缓存生命周期）：
  - `Script/Blueprint/CF_FWDRPC.lua` `StartHatchUI`（763-789）：`LoadUI` 前读取 `UIUtils.LoadedUIWidgets["ChongWuChouQu"]`，按 `UE.IsValid` 三态判定。明确 `false` 且缓存仍指向旧实例→只清该键让原 `LoadUI` 新建；`true`→保持原流程；查询异常→不复用、不销毁未知实例、不叠层新建，`UI=nil` 走既有加载失败收尾（恢复引导 + return false）。保留 eventID 与 ZOrder。
  - `Script/Blueprint/Prefabs/UI/ShanDian/QueRen/ChongWuChouQu.lua` `OnTimerComplete`（192-214）：对 `ChonWuFuHua` 缓存同样三态预检；查询异常时 `previewOpened=false`、不推进 `OnEggTransition`、继续原自身销毁。
  - `Script/Blueprint/Prefabs/UI/ChonWuFuHua/ChonWuFuHua.lua` `Image_0_OnMouseButtonDownEvent`（332-339）：背景关闭在 `FinishHatch` 后、`HideWidget/DestroyWidget` 前按 `cache==self` 清自身键，与关闭按钮（270-310）一致；保留 `Destruct`（228-245）身份保护与 `FinishHatch` 幂等。
- 验证（真实 parse + AST 真实函数提取桩，lupa 2.8 / Lua 5.5；未 PIE/未实机）：
  - 三文件 `luaparser.ast.parse` 通过。
  - 桩用 token 偏移从真实文件抽取 `StartHatchUI`、`OnTimerComplete`、`FinishHatch`、`Destruct`、`Image_0_OnMouseButtonDownEvent` 与两处 `GetHatchQueue`/`ClearOwnUICache`，不手抄实现；仅隔离 UE/UIUtils/队列/教程/控件管理器。
  - 首屏 5 场景全过：无缓存新建；有效缓存不额外建；明确无效只清自身并新建（旧实例 0 次 SetVisibility 探活）；查询异常不 LoadUI、保留缓存、EndHatchSequence 1 次；查询期间缓存被替换不清新实例。
  - 结果页 5 场景全过：无缓存新建并移交 OnEggTransition；有效缓存不建；无效清键新建；查询异常不 LoadUI、缓存保留、不开预览、仍销毁自身；缓存被替换不清新实例。
  - 结果页关闭 3 场景全过：背景关闭清自身缓存且 Complete/Begin/End 各 1 次，晚到 Destruct 不再推进并复位旋转状态；缓存已指向新实例时旧实例背景关闭/Destruct 均不清新缓存；Destruct 自身时清一次。
  - 证据文件：`C:/Users/Administrator/AppData/Local/Temp/OMP-f122dcae-hatch/evidence-hatch-cache-fix.txt`；脚本 `verify_hatch_cache.py`。
- 管理器：PATCH `status=pending_verification`（HTTP 200，updated_at `2026-12-04T06:08:04Z`）；不写 solution 记录（无 PIE/实机结论）。handoff 写入由主控 Main 在本轮收尾处理，本子代理无 manager run 凭据。
- 未验证/残余：
  - 未 PIE/真机：狐狸孵化首屏→结果页、连抽、关闭后重开、真实 invalid 实例的引擎行为均需用户实测。
  - 附件不含狐狸/订单标识，本轮只证明「缓存中 invalid 实例会让 LoadUI 复用」这一已记录缺陷路径，不证明本次狐狸故障全部由该路径造成；若实测仍无 UI，需按新日志证据再诊断。
  - 查询异常分支选择「不复用、不清、不新建」，可能表现为本次孵化失败而不是叠加 UI；该取舍为避免盲建叠层。
- 状态：代码已修改，静态与真实函数桩通过；**未 PIE/真机**，界面行为待用户实测；管理器 `pending_verification`，不标 done。
