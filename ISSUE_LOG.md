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

## 2026-12-03 打工区掉落按当前工作区等级发放

- 现象/范围（管理器项目 `e79cc741b6db4003a1c952e30c1f5c2f` / 条目 `972549dc48484939a6c6ccb3259c4db2`）：用户反馈打工区不掉落该区域等级对应的物品（如经验卡碎片）。修改前条目只有描述，`records=[]`、`attachments=[]`，本轮不扩展到其他条目、不改概率/数量/ID、不修旧 `PetBase` 重复发放。
- 根因（修改前）：`Script/gamemode/WorkGold.lua:Execute` 固定调用 `self:RandomGenerate(1)`，只走 1 级掉落表；`:77` 读取的 `WorkingLevel` 是另一个属性且完全未被使用，不能代表当前打工区等级。打工区等级实际由 `Pet:StartWork` 写入 `self.WorkArea`（`Pet.lua:2612`），3DUI 也按 `TargetWorkArea.Level` 展示。
- 绑定证据：模式编辑器资产 `Asset/Blueprint/UGCLevelDirector.uasset` 导出配置中，“打工金币收益”触发器 `event=["WorkGold"]`，动作 `Action_Lua` 参数 `LuaFile=WorkGold`、`Pet=EventParam WorkGold_Pet`；`Pet.lua:3457` 在每轮结算发送 `SendModeCustomEvent("WorkGold", self)`，事件首参绑定到 `WorkGold.Pet` 成立。
- 修改：仅 `Script/gamemode/WorkGold.lua:77-90`。`Execute` 改为从 `self.Pet.WorkArea.Level` 取当前打工区等级，`tonumber→math.floor→clamp 1..10`；工作区缺失或等级不可解析回落 1 级；移除原无效的 `WorkingLevel` 读取。`WorkRewardConfig`、`RandomGenerate`、背包发放、金币/经验结算与事件签名均未改动。
- 已验证（未启动 PIE、未真机）：
  - 工程外 Lua 5.5 harness 加载真实 `WorkGold.lua` 与 `WorkRewardConfig.lua`，mock 引擎/背包/经验结算，固定骰子（`math.random` 返回下限，使概率判定恒命中），**9 个用例全绿**：1 级 `{8310016×1}`；5 级 `{8310018×1,8310028×1}`；10 级 `{8310025×2,8310028×2}`；`7.9` 归一化为 7 级；`0`/`-3`/`99` 边界 clamp；`"abc"` 与缺失 `WorkArea` 回落 1 级。每个用例均确认 Gold 100→110、`ExpLevelUp.ApplyExperience` 调用 1 次（finalExp=5），金币/经验结算未被中断。
  - 上述必掉列表只是固定骰子下的 mock 结果。真实 `WorkRewardConfig` 对每项独立执行 `math.random(1,100) <= 概率`，命中后取数量：1 级 8310016 10%（1-2 个）；5 级 8310018 3%（1-2 个）+ 8310028 5%（1 个）；10 级 8310025 15%（2 个）+ 8310028 16%（2 个）。因此每轮可能零掉落，碎片不是每轮必出，有限样本零掉落不能直接判失败。
  - `luac` 不在当前 PATH（`command not found`），改用环境现有 Lua 5.5（lupa 2.8）`dofile` 编译并执行真实文件；未冒称 `luac -p` 通过；Lua 5.5 只是工程外测试环境，不等于引擎运行时环境。
- 未验证：PIE/真机；模式编辑器事件绑定只回读了导出配置，未在运行态断点验证；旧 `PetBase` 重复发放未修。
- 状态：代码与最低隔离验证完成，管理器条目保持 `pending_verification`（待用户手测）；管理器记录 `9e603992f6494d28974a7da17c696c94`。知识记录：[打工区掉落按当前工作区等级发放](D:/知识库/和平精英绿洲起源/raw/pet_paradise/开发记录/2026-12-03_打工区掉落等级修复.md)。

## 2026-12-03 新手教程牛来奖励持久化与断线恢复

- 现象/范围（管理器项目 `e79cc741b6db4003a1c952e30c1f5c2f` / 条目 `ccb0f84f15b943cca18f3c2ad7c0d742`）：用户反馈「教程可能漏发牛来」，希望补偿已完成但未拥有的玩家。条目无账号日志/附件/可核实 UID；本轮只修「今后的漏发与断线恢复」，历史资格仍外部待补，不猜名单、不新增空补偿配置、不改既有补偿批次。用户已取消策划案前置，未授权 PIE。（2026-12-03 补充：用户随后明确「已完成教程且当前无牛来都补」，实现与边界见下节。）
- 根因（修改前）：
  - `CF_KHDRPC.ServerRPC_FirstAdoptPet` 未检查 `SpawnPet` 返回值，先把 `FirstAdoptPet=false`；写失败仍开蛋。
  - `ServerRPC_ClaimTutorialReward` 只在当前控制器内恢复资格；成功分支不立即提交宠物、金币与领取结果。
  - `NewPlayerTutorialPetReward.Grant` 只查运行时宠物路径，查重异常当未拥有；生成后立即发动画，`_NewPlayerTutorialPetGranted` 只写不读。
  - 客户端在收到服务端结果前置 `complete/skipped` 并收尾；`FWDRPC_Call` 分发器不返回处理结果。
  - 重登只按 `FirstAdoptPet` 弹首次领养，不重建教程终态与领奖资格；`FirstAdoptPet=false` 不能证明已完成教程。
- 修改：
  - 新增 `Script/Function/NewPlayerTutorialRewardState.lua`：整档键 `NewPlayerTutorialState`，`Stage=adopted/pending/granted`，`PetStatus=none/pending/spawning/granted/review`，`GoldStatus=none/pending/applying/granted/review`，`PetHatch.NotifyState=Pending/Sent`。`Mutate/Write` 复用 `ControllerExitGame.UpdatePlayerArchive(..., true)`，提交后重新读整档校验关键字段；`Claim` 先写待发项再发奖，宠物/金币独立幂等；`RecoverOnLogin` 按状态恢复入口、续结缺项、仅补未发动画，存在未解冻结快照/退出/未读档时拒绝写档。
  - `NewPlayerTutorialPetReward.Grant`：发宠前严格读最新整档并写 `spawning`；已有牛来不生成、不播动画；`SpawnPet` 返回空先核对运行态/整档；生成后快照与 `granted/PetHatch` 同次提交，保存不明只重试保存不再生成；保存前再次确认宠物存在。
  - `CF_KHDRPC.ServerRPC_FirstAdoptPet`：确认 `SpawnPet` 登记成功后才同次提交首宠快照、`FirstAdoptPet=false` 与 `adopted` 状态并开蛋；失败保持首次领养资格并提示。
  - `CF_KHDRPC.ServerRPC_ClaimTutorialReward`：改用 `Claim`，通过 `FWDRPC_Call` 回 `ClientTutorialRewardResult`；成功提示只在持久状态确认后发送。
  - `CF_FWDRPC`：新增 `ClientTutorialRewardResult` / `ClientResumeTutorialAfterAdopt`。
  - `NewPlayerTutorial`：完成/跳过先进入等待回执态，服务端确认后才置完成/跳过并收尾；失败保留重试入口；`ResumeAfterAdopt` 只恢复未结束教程。
  - `PetActorDic.LoadPlayerArchive`：读档恢复新状态；整档与宠物恢复后调用 `RecoverOnLogin`。
  - `ControllerExitGame.MergeControllerData`：最终存档/进度快照同次合并教程状态；无运行态时保留存档原值。
- 已验证（未启动 PIE、未真机）：
  - Lua 5.5 `load` + `luaparser 4.2.0` AST：7 个改动文件全部通过。
  - 服务端隔离探针（真实状态/宠物模块 + 引擎边界桩）：**48 断言全绿**。覆盖完成/跳过重复请求只 1 宠 1 金币 1 动画；已有牛来不重复；宠物保存失败不重发、重试只补保存；`SpawnPet` 返回空但已登记不重发；完全失败本局不重发、重登只补一次；退出/未读档/写入被拒零发放；旧档无新状态 `NotEligible`；adopted/pending/granted 恢复与冻结快照拒绝写档。
  - 客户端状态机探针（真实 `NewPlayerTutorial.lua`）：**15 断言全绿**。覆盖等待回执、重复点击不重发、失败可重试、成功才收尾、恢复入口。
  - 真实 `ControllerExitGame` 集成探针：**10 断言全绿**。覆盖严格写档+回读、退出档含教程状态/FirstAdoptPet/宠物快照、退出开始后拒绝写、旧档不推断、运行态为空时保留归档状态。
  - 验证脚本仅在工程外 `C:/Users/Administrator/.workbuddy/pet_paradise-tmp/`，工程内无新增 `.lua`/`.bak`。
- 未验证：PIE/真机、平台真实落盘、跨 DS durable、真实点击与动画观感；`SpawnPet` 产生未登记 Actor 的极端分支需实机观察。
- 风险/边界：金币在 `applying` 跨会话无法核对时转 `review` 停发，宁可不补也不重复；旧档与历史漏奖仍需经核实 UID 名单，不能按 `FirstAdoptPet=false` 批量补。
- 状态：防漏发部分代码与静态/隔离验证完成；条目在管理器保持 `blocked`，本轮未改管理器状态；补偿口径与实现见下节。知识记录：[教程牛来奖励持久化与断线恢复](D:/知识库/和平精英绿洲起源/raw/pet_paradise/开发记录/2026-12-03_教程牛来奖励持久化与断线恢复.md)。

### 2026-12-03 补充：已完成教程且当前无牛来 → 登录只补宠、不补金币

- 用户口径（已明确，替代上一轮“历史名单外部待补”的阻断）：**所有已确认完成新手教程、且当前没有牛来的玩家都要补牛来**；精确资格是「已完成 + 当前无牛来」，不等于 `FirstAdoptPet=false`。未完成教程（`Stage=adopted`）不补；旧档没有完成标记不能自动当完成。
- 实现（`Script/Function/NewPlayerTutorialRewardState.lua`）：
  - 新增 `RepairMissingPetAfterCompletion`（568）：仅对已持久化完成态 `pending/granted` 生效；先读最新整档与实际持有，已拥有直接返回 `Owned`（零生成/零动画/零写档）；缺失时只调用 `NewPlayerTutorialPetReward.Grant` 复用“spawning→生成→快照+granted 同次保存”，**不触碰 `GoldStatus`、不调用加金**；`PetStatus=review` 保持停发。
  - `RecoverOnLogin` 的 `granted` 分支（696）：先补偿缺宠再补未发动画，返回 `PetCompensated`/`AlreadyGranted`；金币只按原状态幂等，不重发。
  - `pending` 分支（671）：`PetStatus=granted` 但整档/运行态实际无牛来时，降回 `pending` 交由本次 `Claim` 只补宠物；`GoldStatus=granted` 时金币不重加。
  - 冻结退出快照、`_ArchiveExitStarted`、未读档仍在前置拒绝；保存失败只续保存，同局不重复生成。
- 验证（工程外隔离探针，真实加载状态/宠物模块 + 桩引擎/存档，`probe_tutorial_pet_compensation.lua`）：**36 断言全绿**。覆盖 granted 缺宠补 1 只且金币零变化、二次登录零重复、已拥有零写档、pending 缺宠续办不重加金、adopted 不补、旧档无新状态不推断、保存失败同局不重复、退出/冻结拒绝、宠物 review 停发。改动文件 Lua `load` + `luaparser` AST 通过。
- 历史覆盖边界：新状态（本次修复后写入 `NewPlayerTutorialState` 的账号）可自动覆盖；**旧档没有该键的账号无法从 `FirstAdoptPet=false` 证明已完成教程，本轮不自动补**。未新增补偿批次、未改既有 `PlayerCompensationConfig` 批次；若后续提供可靠 UID 证据，可另起 `Kind=Pet, PetID=1053` 的独立 Tag 批次。
- 风险：项目内无主动放生/丢弃宠物功能（`ControllerExitGame.BuildPetDataSnapshot` 防丢守卫注释同述），正常情况下不会出现“卖宠再登录重复补”；若未来增加主动移除功能，需要重新评估该自动补偿口径。
- 未验证：未 PIE、未真机；不证明平台真实落盘与动画观感。

### 2026-12-03 历史资格本机取证：未命中真实完成名单

- 依据用户「所有已完成教程且当前无牛来都补」的授权，实际检索本机可达历史证据，而不是只复述代码边界。
- 范围：管理器项目路径确认的 `…\ShadowTrackerExtra\Saved`；`Logs/pet_paradise/DSlog` 18 会话、`Clientlog` 22 日志、`ArchiveData/pet_paradise` 2 档；覆盖 `2026-12-01 13:46`～`2026-12-02 11:45`。
- 结果：`ServerRPC_ClaimTutorialReward`、`claimReason=complete/skip`、`NewPlayerTutorialRewardState`、`RepairMissingPetAfterCompletion` 均 **0 文件命中**；`TutorialTeleport` 仅 3 会话（传送非完成）；DS 身份只有 `uid=[10001]`（2,714）与 `uid=[20001]`（36），均为 `PIEPlayer_*`；`10001.json` 是 `FirstAdoptPet=false`、无 `NewPlayerTutorialState`、有 3 只测试宠无牛来的歧义档。
- 历史引用可达性：08-28 精确日志路径缺失；10-12 附件不在 Downloads；12-01 实机 3696/3850 原 zip 已不在，知识页仅脱敏 `****2463` 且未记录教程领奖锚点。
- 处置：**未生成名单、未建空批次、未改 `PlayerCompensationConfig.lua`**；既有 `comp-20261202-uid3377034543-work-exp-01` 原样保留。管理器条目保持 `blocked`。完整证据：[历史教程完成资格检索与补偿证据](D:/知识库/和平精英绿洲起源/raw/pet_paradise/日志证据/2026-12-03_历史教程完成资格检索与补偿证据.md)。
- 边界：未命中只代表本机可达范围无证据，不等于线上玩家不存在；下一入口是平台导出/客服核实；未 PIE、未连云、未全盘扫描。

### 2026-12-07 解决旧无状态档阻塞与 `Grant` 快照重试优先级修复（待 PIE 验收）

- 背景（最新 feedback `b1e1797b76834e299c6faf64b70f912e`：「解决阻塞状态原因到待验证状态」）：此前 12-03/12-04 因旧无状态档（`NewPlayerTutorialState=nil`、`FirstAdoptPet=false`、无牛来）缺少外部 UID 名单且现行登录返回 `NoState`，导致条目一直卡在 `blocked`。
- 工程依据：项目内无主动放生/出售宠物功能，牛来不在常规商城/宠物蛋池售卖；`FirstAdoptPet=false` 且 `NewPlayerTutorialState=nil` 且当前无牛来的真实玩家老档在现行逻辑下既未获牛来也已永久失去新手教程入口。
- 修改：
  - `Script/Function/NewPlayerTutorialRewardState.lua`：
    - 新增 `HasPlayerPawn`、`CompletePetOnlyRepair`、`RecoverLegacyNoStateOnLogin`；当 `state == nil` 时在 `RecoverOnLogin` 中严格校验 `_PlayerArchiveLoaded==true`、`_PlayerArchiveTrusted==true`、非退出、无冻结快照/未决存档操作、存在有效 `PlayerPawn`（过滤 `10000` 等无 Pawn OB）、`ReadTrustedPlayerArchive(..., "TutorialLegacyCheck")` 返回 `TrustedArchive`、`archive.NewPlayerTutorialState == nil` 且 `archive.FirstAdoptPet == false`。
    - 旧档已有牛来时静默迁移写入终态（`Stage="granted", PetStatus="granted", GoldStatus="granted", LegacyMigrated=true, LegacyResolution="owned"`），零生成/零动画/零金币。
    - 旧档无牛来时先写 `Stage="pending", PetStatus="pending", GoldStatus="granted", LegacyMigrated=true, LegacyResolution="missing_pet"`，随后复用 `RepairMissingPetAfterCompletion` 补发 1 只牛来并收敛 `Stage="granted"`；全程不补发金币，且 `pending` 续结时当 `LegacyMigrated==true and GoldStatus=="granted"` 复用 `CompletePetOnlyRepair`，不写虚假 `ClaimReason` 也不发含金币提示的 `ClientTutorialRewardResult`。
  - `Script/Function/NewPlayerTutorialPetReward.lua`：`Grant` 中将 `playerController._NewPlayerTutorialPetSpawnPending == true` 的快照重试分支提前到 `runtimeOwned` 判断之前（仅在 `archiveOwned == false` 时触发），并把 `runtimeOwned and not archiveOwned` 改为同步写入 `PetData` 快照后再返回 `already_owned`，修复「`SpawnPet` 成功但快照提交失败后，同局重调 `Grant` 误判已拥有而漏存 `PetData`」的缺陷。
- 已验证（工程外 `C:\Users\Administrator\.gemini\antigravity\brain\98ab73e7-48a3-4602-b999-049d8c5518ca\scratch\test_legacy_tutorial_reward.py`，未 PIE/未真机）：
  - `luaparser 4.2.0` AST：`NewPlayerTutorialRewardState.lua`、`NewPlayerTutorialPetReward.lua`、`ControllerExitGame.lua`、`PetActorDic.lua` 全部通过。
  - `lupa 2.8`（Lua 5.5）加载工程真实 `NewPlayerTutorialRewardState` / `NewPlayerTutorialPetReward` / `ControllerExitGame` / `ExpLevelUp` + 引擎边界桩：**77 断言 0 失败**（`PASS=77 FAIL=0`）。覆盖旧无状态缺宠档补 1 只牛来且零金币、重登零重复、旧档已有牛来静默迁移、新号 `FirstAdoptPet=true/nil` 不误补、OB 无 Pawn 拦截、`UnverifiedBootstrap` 拦截、准备写入失败零生成、快照提交失败同局重试补全 `PetData` 与跨会话续补零金币、新状态 `adopted→complete` 与 `granted` 缺宠回归。
- 未验证：PIE/真机、平台真实落盘与跨 DS 持久化、开蛋展示 UI 视觉观感。
- 状态：代码修改与隔离验证完成，条目推进至 `pending_verification`，待用户 PIE/实机验收。

## 2026-12-01 DS 提前关服保护与每分钟真实进度快照

- 现象/范围（用户授权）：先修三处提前关服风险；运行期快照改为每分钟且每轮实际写档，尽量缩小异常中断的丢档窗口。本轮**不定位**「一小时内无法重连」的根因，也不改变平台房间寿命、重连与存档结构。
- 风险点（修改前）：
  - `UGCGameState` 普通轮询一读到 60 秒窗口就立即保存、通知断连并 `GameOver`；开局瞬时 0 或异常跳变值可误触发收尾。
  - 官方 `DSCloseNotify` 只置永久 `_dsCloseNotifiedByEvent`；此后任意来源读到 ≤60 秒都被当作事件授权，事件载荷缺失时也没有明确的拒绝路径。
  - 快照 120 秒周期 + UID 级 100 秒节流；`Saved` 状态的活跃玩家不再参与快照，t58 应急可能挡掉 t60 计划。
- 修改：
  - `Script/Blueprint/UGCGameState.lua`：关服保护改为 `idle/pending/confirmed` 状态机。普通样本先 `pending`，下一独立普通样本满足「严格递减 + 秒数变化与 `UGCGameSystem.GetTimeSeconds(self)` 时间差一致（±2s）」才 `confirmed`；普通样本至少间隔 1 秒才推进，同帧/短间隔不累计。仅本次官方事件读到 `0<r<=60` 可立即 `confirmed`；事件载荷缺失/无效时回读 `GetDSRemainingTime` 一次，仍无效明确返回。未确认的 0 不踢人，只在该零阶段首次独立样本做一次非最终快照；`confirmed` 后 0 需连续两个独立零样本且 `now >= deadline` 才兜底，正数重试须与 deadline 吻合（±2s），否则撤销重新 `pending`；`>60` 清空 pending/confirmed/deadline/zero 状态。保存硬失败或单玩家异常释放 handling、不发断连不 `GameOver`；`ArchiveNotReady` 仍跳过不阻断。成功保持「保存→断连→GameOver」顺序且只一次。`ReceiveBeginPlay` 初始化全部状态字段，`ReceiveEndPlay` 清理 timer/listener 并重置状态机字段。关键日志含 `Source/Remaining/SampleAt/SampleDelta/Confirmed/Deadline/ZeroStreak/Decision`。
  - `Script/gamemode/ControllerExitGame.lua`：快照周期 120→60；删除 `SnapshotThrottleSeconds`/`SNAPSHOT_MIN_INTERVAL_SECONDS` 跨周期节流；每轮对有效 UID、仍注册、`_PlayerArchiveLoaded`、非 `_ArchiveExitStarted` 玩家重新采集并真实提交一次，同轮 UID 去重。`Saved` 在快照路径允许重新进入本轮 `Saving`，成功后清 nil 恢复最终资格；`Saving/Updating` 仍忙拒绝。新增第三返回码 `Submitted`/`AlreadySaved`/`ExitStarted`/`SaveFailed`；快照仅 `Submitted` 计提交。
  - `Script/Blueprint/UGCPlayerController.lua`：`ReceiveBeginPlay` 初始化 `_ArchiveExitStarted=false`；服务端 `ReceiveEndPlay` 最终保存前置 true。
  - `Script/Function/GameSessionTestService.lua`：`S_TestKickPlayersAtOneMinute` 改为通过现有入口传 `{DSRemainingTime=60}, fromEvent=true`，服务端实例校验；日志输出 `CloseResult`，不再把 pcall 成功写成收尾成功。
- 已验证（2026-12-01，未启动 PIE、未真机）：
  - 语法：4 个文件用 Lua 5.5 `load` 编译通过，`luaparser 4.2.0` AST 全部通过。
  - 隔离行为：系统临时目录真实加载 4 个 Lua 文件，仅桩 `UGCGameSystem`/`UGCPlayerStateSystem`/`UnrealNetwork`/`UGCGenericMessageSystem` 等边界 API，**98 条断言全绿**。覆盖：3400→45→3398 不结束；3400→45→44 间隔 1s 确认并收尾；同帧重复小值/0 不推进；无参事件 + API nil/抛错/NaN/inf 不结束；无参事件 + 回读 60 确认；事件 120 后孤 0 不结束；真实 60 只关一次；确认后未到 deadline 突 0 不踢、deadline 两独立 0 收尾；保存 false/抛错释放 handling 且下次独立样本重试；`ArchiveNotReady` 跳过；GM 保存→通知→结束顺序。快照 t60/t120/t180 每轮不同 payload 各提交一次、t58+t60 两次、同 UID 同轮去重、loaded=false 零提交、遗留 Saved 可提交并重获 final、exitStarted 不解封、Saving 忙不假成功、快照后 final 实际提交、APIfalse/throw 不计成功、API nil 只称提交完成；timer 周期 60 且回调实际提交当轮数据；EndPlay 清理 timer/listener 与 PlayerController 退出标记。
  - 验证脚本仅在系统临时目录，运行后已删除；工程内无新增 `.lua`/`.bak`。
- 未验证：真机/PIE 未运行；平台真正落盘与跨 DS 持久化未验；两个错误样本若恰好伪造「正常递减 + 时间吻合」仍可能被误认；每分钟写频次降低但不等于零丢。
- 状态：代码与隔离验证完成，待真机回归；保持 todo。

## 2026-12-01 网络波动导致存档丢失（未加载禁止写档的覆盖保护）

- 现象（用户反馈）：网络波动后玩家存档丢失（Bug 管理器条目 `380d21f2402e4fa0aeec1484ff17351a`，描述/全记录/附件为空）。
- 范围：本次**不定位** DS 失联根因（客户端 62 分钟 UDP 无响应仅为候选背景），只做「存档未加载不得写档」的覆盖防护；已有 120 秒进度快照保持不动。
- 风险点：
  - `ControllerExitGame.SaveAllPlayerArchive` 在玩家存档尚未加载（含读档中途失败）时仍会整表合并并提交，空档会把真实存档整表覆盖；
  - `UGCGameState:HandleDSCloseNotify` 把这类失败当作普通保存失败，阻止 `GameOver` 并等待重试，进一步放大丢档窗口；
  - `BackpackArchiveHelper` 单项读取失败时用不完整快照整体替换 `PlayerBackpack`，失败项被静默丢弃。
- 修改：
  - `Script/gamemode/ControllerExitGame.lua`：新增 `NormalizeArchivePlayerUID`（nil/空串/0/"0"/不可转数值/非正数判无效）；`SaveAllPlayerArchive` 入口先做 Controller/服务端检查，无效 UID 不读写 UID 状态、属性缓存与存档 API；加载未完成返回 `false, "玩家存档未加载，未提交写档", "ArchiveNotReady"`；已加载但 UID 无效硬失败（不返回第三码）；`Saved` 幂等与 `Saving/Updating` 忙状态判定保持优先；有效 UID 且已加载（含新号首次保存）继续原逻辑。
  - `Script/Common/Utils/BackpackArchiveHelper.lua`：`SnapshotAllowlist` 记录读取失败项 ID 并透传；`MergeBackpackIntoArchive` 改为按项合并——失败项保留存档旧值、读取成功且为 0 删除、成功正数量更新，不再用不完整快照整体替换。
  - `Script/Blueprint/UGCGameState.lua`：关服保存调用捕获第三返回码；`ArchiveNotReady` 只记跳过、不计成功、不加入 `failureMessages`、不阻止结算；真正保存失败仍阻止 `GameOver`；判据与汇总日志改为「无阻断性保存失败」。
- 已验证（2026-12-01，未启动 PIE）：
  - `luac` 不在当前 PATH；改用环境现有 Lua 5.5（Python `lupa 2.8`）`load` 编译，3 个文件全部通过；`luaparser 4.2.0`（托管 venv）AST 解析全部通过。
  - 隔离行为验证（系统临时目录，非工程）：真实加载 3 个 Lua 文件，边界 API 用替身记录调用次数与入参，**76 条断言全绿**。覆盖：未加载/加载失败（含 nil/空串/0/"0" 无效 UID）零提交、零状态、零属性缓存变更；无效 UID + 已加载硬失败；新号首次保存一次成功且 payload 含 `PlayerBackpack`/`PetData`；`Saved` 幂等不重复提交；保存返回 false 与抛异常回滚状态；`Saving` 重入忙状态优先；快照路径不占 `Saved`；背包一项抛错 + 一项返回 nil + 一项成功 0 + 其余正常更新；全部读取失败整表保留；Pawn 失效/关闭兜底不覆盖；关服「A 已加载 + B 未加载」仍 `GameOver`、「C 真正失败」阻止 `GameOver`、混合场景仍阻止。
  - 验证脚本与产物仅存在于系统临时目录，运行后已删除；工程内无新增 `.lua`/`.bak`。
- 未验证：真机/正式环境跨 DS 持久化未验证；DS 失联与本次丢档的根因未定位；PIE 未启动。
- 风险：UID 判定新增「不可转数值/非正数视为无效」，若线上出现非数值 UID 会被拒写（官方 API 要求 number，正常不会出现）；背包白名单以外的旧字段仍按现有规则不保留（与修改前一致）。
- 状态：覆盖保护代码已完成，静态检查与隔离行为验证通过；待真机回归「网络波动/DS 异常后重登存档不减少」。

## 2026-12-01 宠物数据消失（玩家反馈「玩着玩着小青龙没了」）

- 现象（用户反馈）：玩家反馈游戏过程中宠物消失，具体为绿洲币宠物「小青龙」不见了。
- 数据链路（`Script/gamemode/ControllerExitGame.lua` + `Script/gamemode/PetActorDic.lua`）：
  - 宠物持久化只有一份来源：`Controller.PetDataStrct`。存档 `MergeControllerData` **无条件** `mergedData["PetData"] = PetDataSave` 全量覆盖，**没有任何空值/缩水保护**。
  - `PetDataStrct` 只有三个写入方：读档逐只 `Add`、`UGCPlayerState:SpawnPet` 领养/购买 `Add`、`ResetRuntimePetState` 整表清空。
  - `ResetRuntimePetState` 在读档中途失败的分支里会被再次调用（`if runtimeResetStarted then ResetRuntimePetState(Controller)`），把**已恢复的宠物也一起清掉**。
- 根因（三条并存）：
  1. **空存档覆盖（致命）**：只要写档瞬间 `PetDataStrct` 为空/更少（读档还没跑、读档中途失败被清、`PetDataStrct` 未初始化），`PetDataSave` 就是空数组，直接覆盖存档 = 永久删除玩家全部宠物。写档入口有三个：正式退出存档、`SnapshotAllOnlinePlayers` 定时进度快照（`UGCGameState:SnapshotOnlineProgress`，最小间隔 100 秒）、DS 关闭收尾。
  2. **绿洲币宠物永久失联**：`OasisPetPurchaseFlags`（青龙 1 / 白虎 2 / 九尾狐 4）是独立存档字段，购买成功即永久置位。宠物记录被删而标记残留 → 商城显示「已售罄」→ 玩家**再也无法重新购买**，这就是「小青龙没了」不可逆的原因。
  3. **按台数比对的盲区（设计期发现）**：若守卫只比较数量，「丢一只 + 新买一只」数量相同会被判为正常，青龙照样丢。
- 修改（2 个文件、122 行纯新增）：
  - `Script/gamemode/ControllerExitGame.lua`（`MergeControllerData` 写档前）：新增**宠物存档只增不减守卫**。
    - 运行时为 0 只、存档非空 → 整表回退为存档原值，绝不写空；
    - 否则按宠物的 `Path` **取并集**，存档里有、运行时没有的记录一律补回（项目内不存在放生/丢弃功能，多出来的只可能是数据丢失）；
    - 两种情况都打 `警告` 日志，带 `Runtime / Archive / Restored / ArchiveLoaded` 四个数，便于线上取证。
  - `Script/gamemode/PetActorDic.lua`：新增 `OASIS_PET_RECOVERY_CONFIG` + `RecoverMissingOasisPets()`，读档成功后按 `OasisPetPurchaseFlags` 补回已购但记录缺失的绿洲币宠物（三只池各只有一行：QLCWD=小青龙 `QL/QLA.QLA_C`、BHCWD=白虎、HLCWD=九尾狐）。
    - 调用点放在 `Controller._PetArchiveReady = true` **之后**：`SpawnPet` 内部会调 `RefreshTotalCharmValue`，放在门禁之前补回的宠物不会计入战力/魅力。
    - 幂等：补发后 `SpawnPet` 会把记录写进 `PetDataStrct`，下次登录不会重复补发。
- 已验证：
  1. `luac -p`（Lua 5.1）+ `luaparser` AST：两个文件均通过。
  2. 3 处补丁逐项断言命中 1 次并回读命中；`git diff --stat` 显示 122 行全部为新增，0 删除。
  3. 离线冒烟 `smoke_pet_loss.lua`（工程外）：**PASS=16 FAIL=0**，覆盖空运行时回退、半初始化回退、运行时更多保留下、少一只补回、无旧档正常写、同 Path 多只补回、双空写空、等数量不同 Path 不误删、连续两次守卫幂等，以及补发的青龙丢失/还在/未购买/三宠全丢/位标记不串味。
  4. 变异测试：把守卫整体短路成 `return PetDataSave, 0` → **6 项 FAIL、退出码 1**，证明冒烟有鉴别力。
- 风险与影响：
  - 守卫是「只增不减」，因此**线上无法再通过清空运行时数组来删宠物**；要真正删除必须直接改存档（GM 的 `S_ClearPlayerArchiveData` 是先写空存档再清数组，绕过守卫，不受影响）。
  - 已发生过丢失的金币宠无法自动补回（没有购买标记可依），只能靠 GM 补发；**绿洲币三宠会在下次登录自动恢复**。
  - 本修复只覆盖「数据被写掉」这一层。若玩家反馈的是**在线期间场景里看不到但重登后又回来**，那是 Actor 层（掉虚空回收 / 跟随状态）问题，不在本次范围。
- 状态：代码已改、静态检查与离线冒烟通过；**待 PIE/实机验证**（跨月/跨天重登确认宠物数量不减少；已丢青龙的账号重登后自动补回；退出与快照日志出现 `【MergeControllerData】警告` 时确认存档未被写空）。
- 备份/产物：工程外 `C:/Users/Administrator/.workbuddy/pet_paradise-tmp/`（`patch_pet_loss.py`、`patch_pet_loss_v2.py`、`smoke_pet_loss.lua`），工程内无 .bak 残留。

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

## 2026-12-01 点击阻碍：提示层挡住底层按钮（TiShi 穿透与移除点击关闭）

- 现象：提示气泡弹出后，喂食确认框等底层按钮的点击被挡住；连续点击「确认投喂」只有第一次生效，提示还会被第一次点击立即关闭。
- 原因：`Script/Common/UI/UIUtils.lua:94,99` 缓存复用 `TiShi` 时先 `SetVisibility(VISIBLE)`；`TiShi:InitUI` 在 1 秒最短展示窗口内换文案时排队早退，不调用 `ShowTipNow`，根节点保持 `Visible`；`ShowTipNow` 原先只设 `SelfHitTestInvisible`，子树仍参与命中；`Image_51` 全屏透明层还绑定了 `OnMouseButtonDown` 点击关闭。
- 修改：`Script/Blueprint/Prefabs/UI/TiShi.lua`
  - `InitUI` 入口（现 233-236 行）在排队判断之前统一 `self:SetVisibility(ESlateVisibility.HitTestInvisible)`，覆盖首次显示、缓存重开、1 秒内排队三条路径。
  - `ShowTipNow` 删除 `SetVisibility(ESlateVisibility.SelfHitTestInvisible)` 赋值（现 215-217 行仅保留说明注释）。
  - 删除 `Image_51` 的 `OnMouseButtonDown` 绑定（原 141 行）、`Image_51_OnMouseButtonDownEvent`（原 149-161 行）、孤立 `---@field Image_51` 与过时点击注释。
  - 保留文本绑定、1 秒最短展示、2 秒自动关闭、入场/退场动效与最终 `Collapsed`；未改 `UIUtils`、`CF_FWDRPC`、其他弹窗与 `uasset`。
- 验证：
  - Lua 5.5 `loadfile` 解析 `TiShi.lua` 通过；本机无 `luacheck` 可执行文件，未运行 luacheck。
  - 隔离行为脚本 18 项断言全 PASS：首次显示、缓存重开（先置 `Visible`）、1 秒内另一文案排队早退根节点均 `visibility=3`（`HitTestInvisible`）；排队文本 1 秒后补显示且仍为 3；2 秒自动关闭为 `visibility=1`（`Collapsed`）；退场后文本绑定保留；模块无 `Image_51` 点击处理。
  - 12463 `ue_read enum:ESlateVisibility` 反射确认 `HitTestInvisible=3`（`The cursors hit tests will never see this widget.`），`SelfHitTestInvisible=4` 仅自身不穿透子树。
- 状态：已修改，静态与隔离行为验证通过；未启动 PIE（`ue_pie status` 为 `session.state=idle`，PIE 前置未齐），真实点击穿透与确认框连点仍待 PIE/真机验收，管理器条目保持 `todo`。管理器记录：`0528d3fb5bdc442bbabb4172fd1736fa`；知识库记录：[TiShi 提示穿透与点击关闭移除](D:/知识库/和平精英绿洲起源/raw/pet_paradise/开发记录/2026-12-01_TiShi提示穿透与点击关闭移除.md)。

## 2026-12-03 离线打工结算宠物进度未同次持久化（代码风险已修，事故未归因，待验证）

- 输入：玩家反馈房间到时间自动退出后重新游戏，随机两只宠物会重置等级；管理器条目 `a0c57ab32c6f4d63b45a9e386e9f9687`（Bug，real_device，critical，处理前 `todo`、records=[]）。
- 代码路径根因（只读诊断已证实）：
  - `Script/gamemode/PlayerLogin.lua:64-89`（修复前）`PersistOfflineSettlement` 只写 `OfflineIncome.LastSettledExitTime/OfflineIncomeTime/ExitTime`，并按 `PetDataArr` 索引写 `Behavior/WorkCount`；未写 `ExpLevelUp` 刚结算出的权威等级/经验。
  - 同一次登录结算已由 `ExpLevelUp.ApplyExperience` 改运行态，并立即持久化消费退出时间戳；若该次提交早于周期快照，存档保留旧等级/经验但时间戳已消费，下次登录按同时间戳跳过，升级与经验永久丢失。
- 修改：`Script/gamemode/PlayerLogin.lua:64-89`（仅 `PersistOfflineSettlement`）
  - mutation 内先调用真实 `ControllerExitGame.BuildPetDataSnapshot(playerController, archivedPetData)`，按 `ExpLevelUp.GetSnapshotBySlot` 取权威等级/经验/上限，并含按 `Path` 补回旧记录的防丢守卫。
  - 快照返回失败（如 `slot_unbound`）时 `return false`，整次提交拒绝：OfflineIncome 三字段与 ExitTime 都不写，不单独消费时间戳。
  - 成功时把 `archiveData.PetData` 与 OfflineIncome 三字段放入同一次 `SavePlayerArchiveData`；不再依赖后续 TimerSnapshot。
  - `UpdatePlayerArchive` 追加 `strict=true`，防止存档未加载/读取为空时用空表覆盖整档。
  - 未改 `ExpLevelUp`、`ControllerExitGame`、`PetActorDic`、模式结束资产；不回滚运行态等级、不重复加经验、不取 Path 最大等级、不从 Actor 反推。
- 验证（仅静态 + 隔离行为，未 PIE/未实机）：
  - `luac -p Script/gamemode/PlayerLogin.lua` → `SYNTAX_OK`。
  - lupa 2.8（Lua 5.5）加载真实 `ExpLevelUp/ControllerExitGame/PlayerLogin`，仅隔离外围依赖与存档/属性接口，捕捉 `SavePlayerArchiveData` payload。
  - A（BaseWorkExp=100，5 次）→ `L3/E200/M220`；B（BaseWorkExp=10，5 次）→ `L1/E50/M100`；C（非打工）→ `L1/E0/M100` 不变。等级/经验、结算后 `Behavior=2/WorkCount=0` 与 `LastSettledExitTime`、`ExitTime=0`、`OfflineIncomeTime` 在同一条 Save payload；首次结算只提交 1 次。整档其他字段保留。
  - 旧记录 `/Game/LegacyPet`（L7/E5）按 Path 补回同次 payload（`PetCount=4`）。
  - `slot_unbound:1` 时 Save 次数 0，旧档 `LastSettledExitTime=111/ExitTime=222/OfflineIncomeTime=2` 与宠物等级经验均不变；读取为空时 strict 拒绝，Save 次数 0。
  - 输出 `ALL_ASSERTIONS_PASSED`；日志含「宠物权威快照与结算标记同次提交」「拒绝整次持久化」「严格模式：存档读取为空，禁止以空表提交」。
- 未验证：真实编辑器/PIE/实机、平台落盘回执、自然跨局（房间到时自动退出→重开）、真实读档所有槽位绑定覆盖度、strict 在平台存档短时不可读时的用户可见影响。
- 状态：代码已修改，静态与隔离行为验证通过；**未 PIE/实机，管理器条目保持 `pending_verification`，不得标 `done`**。事故根因未用玩家日志/存档证据归因，本条不声称“随机两只宠物重置等级”已闭环。管理器记录：`867efc0dd240436aa620e4da01efe9ab`；知识库：[项目证据](D:/知识库/和平精英绿洲起源/raw/pet_paradise/存档与数据/2026-12-03_离线打工结算宠物进度同次提交.md)、[通用经验](D:/知识库/和平精英绿洲起源/raw/知识/通用/程序与网络/2026-12-03_离线奖励与消费标记同次持久化.md)。

## 2026-12-04 自然跨局宠物存档交接屏障与原始槽映射（静态+隔离验证，未 PIE/实机）

- 输入：管理器条目 `a0c57ab32c6f4d63b45a9e386e9f9687`（Bug，real_device，critical，`pending_verification`，records=2，feedback=0）；deep 定案要求先修“冻结退出批次未确认交接”与“同 Path 个体映射”，再谈事故闭环。
- 定案不变量：同 UID 冻结退出批次未确认交接前，不恢复旧平台档、不进行普通整档写；失败超时不删 pending、不标 Stale 跳过；新代恢复后旧回调不得提交或清新状态。
- 代码变更：
  - `Script/gamemode/ControllerExitGame.lua`
    - 模块顶部新增 `PendingExitArchives`、`ArchiveCommit={Version=1,BatchId=GUID}`、深拷贝/子集深比/读回确认/匿名写档追踪 helper。
    - `UpdatePlayerArchive`（437-545）在 Get/mutator 前对 strict/nonstrict 统一 pending gate；Get 后深拷贝再 mutation；普通写更新批次；写前只投影 PetData 的 slot/Path/同 Path 序号/Level/Experience/EXPMax，写后输出 `api_true/api_nil/api_false/exception/not_attempted(reason)` + `Durable=unverified`。
    - `SaveAllPlayerArchive`（1064-1168）同 gate；存在退出批时直接复用 `CommitFrozenExitArchive`，不重新采集、不改 ExitTime；普通最终保存写新批次。
    - `BuildFinalArchiveData`（1180-1237）存在退出批时复用冻结副本；正常构建深拷贝 Get 表并写入批次。
    - `FreezeExitArchive`（1243-1279）纯 Lua 深拷贝、同批幂等不覆盖、GUID 不可用拒绝冻结；`ClearPendingExitArchive`（1287-1305）严格 UID+batch+原 session token。
    - `CommitFrozenExitArchive`（1400-1510）：false 保留 pending 允许有界重提；nil/true 标 `SubmittedUnverified`；exception 标 `SubmitUnknown` 先读确认不盲重发；Saved 不直接清 pending。
    - `ResolvePendingExitArchiveForUID`（1515-1550）返回确认结果+已确认的同一份平台档，不再标 Stale；`RetryPendingExitArchives`（1552-1590）共用确认/重提，未解批次全部计阻断。
    - `BuildPetDataSnapshot`（629-834）删除“当前下标取权威 + Path 计数补缺”，改为按 `_LoadedPetDataSnapshot` 原始槽输出；数组缺项保留对应原始记录，新宠按固定登记序追加；缺来源/槽冲突/解释不了拓扑返回 `ambiguous_pet_origin` 零提交。
  - `Script/gamemode/ExpLevelUp.lua`：`CreateEntry/RegisterProgress` 增加 `OriginIndex/SessionAdded/RegistrationOrder`；重复登记不重分配；导出 `GetProgressEntries`。
  - `Script/gamemode/PetActorDic.lua`：`LoadPlayerArchive` 先确认冻结批次，失败则每秒最多再 5 次有界重试；迟到回调校验 controller/UID/session/登录代次/预期 batch；成功直接使用确认档；保存 `_LoadedPetDataSnapshot` 原始槽副本；读档登记传 `runtimeSlot` 与原始槽 `i`；登录奖励与教程恢复各只执行一次；登录原始档改为逐宠投影，删除全档递归打印。
  - `Script/Blueprint/UGCPlayerController.lua`：15 秒宠物就绪兜底在 pending 未确认时跳过。
  - `Script/Blueprint/UGCGameState.lua`：DS 收尾把存在 pending 的 `SubmitUnverified/SubmitUnknown/SaveFailed` 交给 `RetryPendingExitArchives` 统一读确认或有界重提，未确认批次阻断 GameOver；无 pending 的硬失败仍即时阻断。
  - `Script/utils/GMModules/DataCommands.lua`：服务端清档在 pending 未确认时零清理零提交。
- 验证（仅静态+隔离，未 PIE/未实机）：
  - 6 个变动文件 Lua 5.5 `load` 语法检查全部通过。
  - 真实 `ExpLevelUp/ControllerExitGame/PetActorDic/DataCommands` + 隔离存档/属性/GUID/计时器桩，11 组场景 41 断言全通过：false→重提→延迟可读；true/nil 不清 pending 不重复提交；exception 只读确认且 batch/字段不符拒绝；重复退出同批幂等、旧回调不清新批；同 Path 缺首保 `[L8,L1]`、缺原始槽副本拒绝；新宠不重复追加且 `.5` 经验保留；nonstrict/周期快照/GM 清档统一挡；legacy/新号正常；确认成功登录尾部只执行一次；Get 缓存对象失败构建不被修改；重试超限保留 pending、只提示一次、不重复提交、timer 有界。
  - 关键日志：`【存档追踪】写前/写后`、`Batch=...`、`api_true/api_nil/api_false/exception(...)/not_attempted(...)`、`Durable=unverified`、`ambiguous_pet_origin:*`。
- 未验证/缺项：
  - `UKismetGuidLibrary.NewGuid/Conv_GuidToString` 有官方 C++ 签名，但项目 Lua 导出与当前构建可用性未在真实编辑器验证；实现为 pcall 探测，不可用时 `FreezeExitArchive` 返回 `batch_unavailable` 并回退普通保存，不用秒级时间戳伪唯一。
  - 未 PIE/实机；平台 `ReadbackVisible` 只证明读回一致，不是 durable/CAS；已排队迟到写 Lua 无法撤回；新 DS 无 pending 时无法找回从未持久化的数据；不宣称全事故闭环。
- 状态：代码已修改，静态与隔离验证通过；管理器条目保持 `pending_verification`。管理器记录：`fc5b3917bfb947f59221535cfb2464ae`（solution，最高 `pending_verification`）；知识库：[项目证据](D:/知识库/和平精英绿洲起源/raw/pet_paradise/存档与数据/2026-12-04_自然跨局宠物存档交接与逐宠证据.md)、[通用经验](D:/知识库/和平精英绿洲起源/raw/知识/通用/程序与网络/2026-12-04_退出冻结存档交接屏障与个体映射.md)。

## 2026-12-04 勘误：两个退出入口未消费 Freeze 失败导致 GUID 缺失零提交（静态+隔离验证，未 PIE/实机）

- 输入：用户精确指出修改前 `Script/Blueprint/UGCPlayerController.lua:688-695` 与 `Script/gamemode/ControllerExitGame.lua:1667-1675` 在 `BuildFinalArchiveData` 成功后无条件调用 `FreezeExitArchive`/`CommitFrozenExitArchive`，完全忽略 Freeze 返回值；GUID 不可用时 Freeze 返回 `batch_unavailable` 且不创建 pending，Commit 再次生成 GUID 失败后零提交。管理器条目 `a0c57ab32c6f4d63b45a9e386e9f9687`（`pending_verification`，records=3，feedback=0）。
- 上一版记录 `fc5b3917bfb947f59221535cfb2464ae` 的错误：只修了 Freeze/Commit 内部协议，未修两个真实退出调用方；Freeze 会覆盖异批 pending；Build/Update/SaveAll 在 GUID 不可用时会保留平台旧档深拷贝继承的 `ArchiveCommit`，借旧批冒充新批。
- 修复（仅两个 Lua 文件）：
  - `Script/gamemode/ControllerExitGame.lua`
    - 新增 `RunExitArchiveFlow`（1551-1617）：Controller EndPlay 与模式退出事件共用；保存调用前在 Controller 上占位 `_ExitArchiveAttempt`，先到入口记录首个 ok/message/code，后到入口只复用，不重新构建/冻结/补写；顺序为构建 → 冻结 → 提交，仅 `batch_unavailable` 且同 UID 无 pending 时允许一次 `SaveAllPlayerArchive` 普通最终保存并明确“未建立冻结保护”；其他构建/冻结错误一律拒绝普通保存。
    - `FreezeExitArchive`（1324-1368）：同批且同原 session 才幂等；异批/异 session 返回 `conflict_existing_pending`，保留原 pending 的 token/batch/data，不覆盖。
    - `BuildFinalArchiveData`（1305-1311）、`UpdatePlayerArchive`（528-533）、`SaveAllPlayerArchive`（1189-1194）：新批 GUID 生成失败时清除从平台旧档继承的 `ArchiveCommit`，普通写与降级提交不带旧批号；pending 提交使用独立深拷贝，原件保持原样。
  - `Script/Blueprint/UGCPlayerController.lua:688`：ReceiveEndPlay 改调 `RunExitArchiveFlow`；`Script/gamemode/ControllerExitGame.lua:1760` 模式退出事件同样改调。
- 验证（未 PIE/未实机）：
  - Lua 5.5 `loadfile` 两文件均 `SYNTAX_OK`。
  - 真实 `ControllerExitGame.lua` + `UGCPlayerController.lua` 入口加载，外围平台/actor/计时/GUID 桩隔离，8 组场景 71 断言全通过（`CHECKS=71, FAILURES=0`）。
  - 模式入口先：原始事件 `RideRemove>Save>DestroyActor>Release`，过滤后 `Save>DestroyActor>Release`，Save 尝试/成功均 1；EndPlay 先：原始事件 `RideRemove>Save>RemoveListeners>ClearCareSkill>DestroyActor>Release`，过滤后同样 `Save>DestroyActor>Release`，Save 尝试/成功均 1；payload 无旧 `ArchiveCommit` 且保留旧档其他字段与宠物等级，第二入口 Save 不增加并复用首结果。
  - Save 返回 false / 抛异常：两个入口各自最多 1 次调用，均不报成功，`IsPlayerArchiveSaved=false`，事件为 `Save>DestroyActor` 且无 Release，第二入口不重试。
  - 已有 pending：同批同原 session Freeze 幂等并保留首快照；异批/异 session 冲突，前后快照均为 `batch=B1,token=1001,marker=first` 不变，异 session 走真实分流零普通保存。
  - 普通 `UpdatePlayerArchive` 与降级 `SaveAllPlayerArchive` 在 GUID 不可用时 payload 均无旧批号；已有 pending 提交 payload 使用冻结批 `B1` 且 pending 原件不变；构建失败零提交。
- 未验证/边界：`UKismetGuidLibrary.NewGuid/Conv_GuidToString` 的游戏 Lua 导出与当前构建可用性仍未在真实编辑器证实；GUID 不可用时降级路径只做一次普通最终保存，**没有冻结快照可读回，不能声称冻结交接屏障生效**；`ReadbackVisible` 非 durable/CAS；未 PIE/未实机，条目保持 `pending_verification`。管理器记录：`f9e97be1787d41ab84362ad57b8155bb`（solution，最高 `pending_verification`）。
- 知识库：[项目证据](D:/知识库/和平精英绿洲起源/raw/pet_paradise/存档与数据/2026-12-04_自然跨局宠物存档交接与逐宠证据.md)、[通用经验](D:/知识库/和平精英绿洲起源/raw/知识/通用/程序与网络/2026-12-04_退出冻结存档交接屏障与个体映射.md)。

## 2026-12-04 读回异常卡死 DS 收尾 handling（真实 GameState 入口隔离验证，未 PIE/实机）

- 输入：用户精确指出 `UGCGameState.lua:322` 先置 `_dsCloseHandling=true`，`:356` 裸调 `RetryPendingExitArchives`，后者 `ControllerExitGame.lua:1665→1410` 裸调 `GetPlayerArchiveData`；读回抛异常跳过解锁，后续倒计时/通知被 handling guard 拒绝。管理器条目 `a0c57ab32c6f4d63b45a9e386e9f9687`（`pending_verification`，records=4，feedback=0，attachments=0）。
- 修复（仅两个 Lua 文件）：
  - `Script/gamemode/ControllerExitGame.lua`
    - `ConfirmPendingExitArchive` 1412-1427：平台 Get 改 pcall；读回异常返回 `false,nil,"readback_exception",true`，不清 pending、不改批次/token/State/Data；正常不匹配仍返回原 detail。
    - `CommitFrozenExitArchive` 1482-1499：pending 确认读回异常返回 `ReadbackError`，不进入 Save 重提。
    - `ResolvePendingExitArchiveForUID` 1647-1673：首轮/重提后确认均区分异常，异常保留 pending 并零提交返回 `false,nil`。
    - `RetryPendingExitArchives` 1688-1712：首轮读回异常跳过 Save 重提；重提后异常保留 pending；未解批次仍计入 `retried`。
  - `Script/Blueprint/UGCGameState.lua`
    - `ExecuteDSCloseFinalSave` 317-339：幂等 guard 后以 pcall 调用收尾体；异常释放 `_dsCloseHandling`、只打印原错误、不通知断连、不 GameOver；成功保留 `_dsCloseHandled`。
    - `_ExecuteDSCloseFinalSaveBody` 344-419：原保存/通知/GameOver 流程不变；失败分支仍自行释放 handling。
- 验证（仅隔离行为，未 PIE/未实机）：
  - lupa 2.8（内嵌 Lua 5.5）`loadfile` 两文件 `SYNTAX_OK`；首次加载真实 `UGCGameState.lua` + `ControllerExitGame.lua` + 真实 `PlayerExitGame/TimeUtils/RideOccupancyManager/ExpLevelUp/NewPlayerTutorialRewardState`，仅隔离平台 Get/Save、RPC、GameOver、取 Pawn、控制器有效性与清洗位边界。
  - A（首轮 Get 抛错，pending=`SubmittedUnverified`）：真实 `ExecuteDSCloseFinalSave` 返回 false，handling=false，GameOver=0/通知=0/Save=0，pending batch/token/State/Data 不变；事件 `Get>Get`，无 Save。
  - B（正常读回不匹配）：返回 false，零 Save/通知/GameOver，pending 不变。
  - C（第二轮精确读回）：pending 清理，通知 1、GameOver 1、Save 0；事件 `Get>Notify:ClientDisconnectForGameEnd>GameOver`。
  - D（第三次调用）：返回 true，通知/GameOver/Save/Get 均 0。
  - E（取 Pawn 抛非读回异常）：返回 false、handling=false、零通知/GameOver/Save，pending 保留。
  - F（pending=`Pending` + Get 抛错）：真实入口零 Save，Retry 不重提，pending 仍 `Pending`。
  - G（pending=`Pending` + 正常不匹配）：Retry 仍提交 1 次再读不匹配，`succeeded=0,retried=1`。
  - H（直接 Resolve/Retry + Get 抛错）：均阻断、零 Save、pending 不变。输出 `ALL_SCENARIOS_OK`。
- 未验证/边界：未 PIE/未实机；平台读回异常的真实错误文本、DS 回执、真实登录 Resolve 未验证；读回异常选择阻断不重提，冻结批仅存内存，DS 立即退出且登录未 Resolve 时仍受“新 DS 无 pending”限制；`ReadbackVisible` 非 durable/CAS。管理器条目保持 `pending_verification`，不标 done。管理器记录：`e119f2013ad04f188480bbc8129e3e19`（solution）。
- 知识库：[项目证据](D:/知识库/和平精英绿洲起源/raw/pet_paradise/存档与数据/2026-12-04_自然跨局宠物存档交接与逐宠证据.md) § 九、[通用经验](D:/知识库/和平精英绿洲起源/raw/知识/通用/程序与网络/2026-12-04_退出冻结存档交接屏障与个体映射.md) § 八。

## 2026-12-04 关服最终目标凭证、批级保存预算与封口门禁（真实模块隔离验证，未 PIE/实机）

- 输入：deep 定案（`FinalizeCloseBatchDesign`）：正常无 pending 也必须建立最终目标；关服以每个应保存会话的目标批取得 `ReadbackVisible` 凭证为准，不以 Save 返回值、`Saved` 或 pending 为空为准；批级预算 5 次含首提、同秒最多 1 次；封口必须早于实际副作用；外部已付款回调待核阻断终局。用户要求本批先完整交付 target/校验/预算/封口/终局，read 信任与收益下一批另行契约。
- 代码变更：
  - `Script/gamemode/ControllerExitGame.lua`
    - 新增 `FinalExitTargets`/`ExternalTransactionBlocks`、`GetDSGameTimeSec`（DS 时钟）、`MAX_BATCH_SAVE_ATTEMPTS=5`、`MIN_BATCH_SAVE_INTERVAL_SECONDS=1`。
    - `ArchiveValueEquals`（69-83）改为严格类型/值递归；新增 `IsPetDataVisible`（122-150）按原槽数量与全部冻结字段比较，空表期望不接受 nil；`IsPendingArchiveVisible`（157-）覆盖 PetData 全字段、OfflineIncome 与顶层业务键。
    - 新增 `TryConfirmAndClear`（1469-）：同一 record、UID/batch/token 精确匹配且非通配，清除成功才回填同一 target 的 `ReadbackVisible`；登录 Resolve/离线 Retry 先确认也写凭证。
    - `SubmitPendingExitArchiveOnce`（1560-）：写前占位 `SaveAttempts/LastSaveAt/InFlight`；false→`RetryableFalse`，nil/true→`SubmittedUnverified`，exception→`SubmitUnknown`；预算尽/同秒/无 DS 时钟不写。
    - 新增 `AdvanceFrozenRecord`（1617-）：读确认→仅 Pending/RetryableFalse 且有预算才提交一次→保存后再读；Get 异常当轮不 Save；同轮令牌防双写。
    - `CommitFrozenExitArchive`/`ResolvePendingExitArchiveForUID`/`RetryPendingExitArchives` 全部委托 Advance。
    - 新增 `EnsureFinalTarget`（1742-）：同代已确认直接复用；上代 target/pending 先推进且只作交接；本代封口→一次构建（内部一次 ExitTime）→一次冻结→首提→保存后读；不可采集记 `TargetUnavailable`；GUID 不可用仅一次普通降级并记 `Unverifiable`，双退出不追加。
    - `SaveAllPlayerArchive`（1115-）门禁换序：封口后普通快照/普通最终写一律拒绝，未封口但同 UID pending 也拒绝，不再由普通入口推进 pending；`UpdatePlayerArchive`（485-）exit 门禁移到 strict/nonstrict 共用 mutator 前。
    - `BuildFinalArchiveData`（1305-）新增 `skipExitTimePrepare/rejectPendingReuse`，建立本代目标禁止复用上代 payload。
    - 新增 `GetFinalTarget`/`AreAllFinalTargetsConfirmed`/`MarkExternalTransactionUnresolved`/`HasExternalTransactionBlock`。
  - `Script/Blueprint/UGCGameState.lua`
    - `_ExecuteDSCloseFinalSaveBody`（349-）：在线已加载/已有目标会话逐玩家 `EnsureFinalTarget`；同轮统一 Retry（roundToken）；`AreAllFinalTargetsConfirmed` 无阻断才 `ReleaseAll`（确认后、通知前、一次）、逐客户端独立 pcall 通知、GameOver 前置 `Attempted`，返回 `Returned`/抛错 `Unknown`，两态不再重放。
    - `ExecuteDSCloseFinalSave`（317-）/`HandleDSCloseNotify`（472-）入口：`_dsEndPlayed` 与终局状态拒绝重入；Unknown 不报成功。
    - `ReceiveBeginPlay`（536-）初始化终局/释放/轮次状态；`ReceiveEndPlay`（765-）保留终局标记并置 `_dsEndPlayed`。
  - 封口门禁：`UGCPlayerController:KHDRPC_Call`（492-）拒绝封口后新游戏 RPC；`OnBuyPet`（750-）封口后标记外部交易待核；`Pet:Timer`（3463-）在进度/WorkGold/WorkCount 前；`WorkGold:Execute`（50-）随机发奖前；`PlayerLogin:Execute`（285-）；`PlayerGetMSCard:Execute`（1142-）/`OnBuyMonthOrSeasonCard`（1388-）/`OnBuyPet`（1510-）；`PetActorDic.LoadPlayerArchive`（422-）与登录轮询 `SchedulePendingArchiveRetry`（330-，含 timer 创建失败释放本代 active）；`DataCommands.S_ClearPlayerArchiveData`（182-）。新代 `ReceiveBeginPlay` 清 `_ExitArchiveAttempt`，不清旧 pending 预算。
- 验证（仅真实模块隔离，未 PIE/未实机）：
  - 9 个改动文件 Lua 5.5 `compile` 全部通过。
  - lupa 2.8 加载真实 `ControllerExitGame/UGCGameState/ExpLevelUp/PlayerExitGame/TimeUtils/NewPlayerTutorialRewardState`，仅隔离平台 Get/Save、RPC、GameOver、GUID、属性、清洗位、UID/Pawn 查询。
  - 核心 16 组场景：正常无 pending `nil`/`true` 首轮 Save=1，旧档期间 Notify=0/GameOver=0/handling=false；同批完整读回后 Notify=1/GameOver=1；重复 GS 与双退出不追加 Save、ExitTime 1000 不变；false 交错同秒 0 次、跨秒总 5 次、预算尽保留 pending、可见后只读确认；Get 异常当轮 0 重提、Save 异常后 0 重提；WorkCount/Behavior/删 Location/数字换字符串/增删槽/空表缺失全部不确认，新增无关键可确认；读中清除 pending 不误确认；A/B 双玩家各自凭证、A 注销不丢、B 注销仍阻断，最终确认后 GameOver=1；跨代上代未确认 TargetUnavailable、旧批可见后新批新凭证；GUID fallback Save=1、Unverifiable、GS 阻断；SaveAll/Update 封口拒绝；GameOver 抛错 Unknown、不重放；首客户端通知抛错第二客户端仍尝试（Notify=2）、GameOver=1。
  - 业务 8 组场景：封口后 WorkGold 金币/属性/背包零变化、Pet:Timer 不推进/不扣工次、PlayerLogin 零属性写入、PetActorDic 迟到读档 `ArchiveExitStarted` 零副作用、KHDRPC 封口后 0 次分发、PlayerGetMSCard 封口 0 属性写入、已付款 OnBuyPet/购卡回调标记外部待核且 GS GameOver=0、成功提示 0。
- 未验证/缺项：
  - 未 PIE/实机；未验证平台真实 nil/旧档/截断档/异常、自然跨局与 DS 硬截止；`ReadbackVisible` 非 durable/CAS。
  - 外部已付款交易仅标记待核并阻断 GameOver，未新增支付账本、未实现补发/退款/订单恢复；该剩余问题需后续专批。
  - 读信任/新号判定（官方 Get/DataSize/ByKey 无 NotFound vs ReadFailed 区分、size0 不证明新号）未在本批实施；已知旧档坏读的 0 副作用策略待下一批契约。
  - `UKismetGuidLibrary` 游戏 Lua 导出仍未在真实编辑器证实；GUID 不可用时只做一次普通降级，不能声称冻结交接生效。
  - 管理器条目 `a0c57ab32c6f4d63b45a9e386e9f9687` 保持 `pending_verification`，本批不写管理器、不标 done。
- 知识库：更新项目页与通用手册“修复版本/回归规格”小节，保留原审计结论与历史。

## 2026-12-04 可信读档reader与已知旧档坏读保护（真实模块隔离验证，未 PIE/实机）

- 输入：deep 定案（`DecideArchiveReadTrust`）与用户本批契约：reader 集中在现有 `ControllerExitGame`，不新增持久化服务；已知旧档本次 nil/异常/非 table/关键结构损坏时 Save=0、mutator=0、奖励/卡/排行副作用=0；legacy 无 `ArchiveCommit`、少可选字段、明确 `PetData={}` 继续有效；未知空读新号分支保留兼容但显式标 `UnverifiedBootstrap`，不宣称平台已确证新号。
- 代码变更（10 个 Lua 文件）：
  - `Script/gamemode/ControllerExitGame.lua`
    - 新增 `ValidateTrustedArchiveShape`、`ReadTrustedPlayerArchive(Controller,purpose,context)`、`IsArchiveReadContextCurrent`（320-579）。reader 返回独立深副本、固定结果码与绑定 UID/当前 Controller/session token/登录代次的 `readContext`；`context` 只接受期望值，不接受调用者 `certified=true` 新号声明。
    - 已知旧档判断来自上次可信读取证据 `_ArchiveTrust.NonEmpty` 或本局 `_PlayerArchiveLoaded` 且 `_LoadedArchiveWasEmpty~=true`；新鲜读取 nil/非 table/异常/非空缺 `PetData`/关键结构损坏一律拒绝，绝不以旧 snapshot 或 `{}` 兜底；明确 `PetData={}` 判为合法老档。
    - `UpdatePlayerArchive`（812-843）、`SaveAllPlayerArchive`（1466-1484）、`BuildFinalArchiveData`（1620-1635）全部改走 reader；strict/nonstrict 不再把已知旧档失败读转 `{}`；mutation 后再校验 `PetData` 仍为表。
    - 冻结确认/退出构建用途 `PendingConfirm`/`ExitBuild` 允许在有 pending/封口时读取以推进，其余普通读取在 pending 未确认前拒绝，避免死锁；该白名单只按用途，不信任调用者新号声明。
  - `Script/gamemode/PetActorDic.lua`：读档改走 reader；`UnverifiedBootstrap` 仅构造 `{PetData={}}` 兼容引导并显式标记；非空缺 `PetData` 阻断；恢复完成才置 `_PlayerArchiveTrusted/_PlayerArchiveTrustedToken/_PlayerArchiveTrustedUID/_LoadedArchiveWasEmpty`，失败清 `_PetArchiveReady` 与运行时快照，奖励在标志之后。
  - `Script/gamemode/PlayerLogin.lua`：`RefreshTimedCardState` 从入口顶部移到 loaded/trusted/当前 UID/session token/登录代次 gate 之后；未可信读档直接拒绝清卡/发奖/属性结算；持久化与通知前再次复核所有者/代次。
  - `Script/Blueprint/UGCPlayerController.lua`：15 秒兜底只在 `_PlayerArchiveTrusted && _PlayerArchiveLoaded && 当前 UID/session token && 未封口 && 无 pending/最终目标` 时置 Ready；否则提示“存档保护中”并保持门禁，不再强开。
  - `Script/Blueprint/UGCPlayerPawn.lua`：属性缓存初始写入与回调均校验当前 Controller、当前 Pawn 身份、注册时 session token 与封口状态；旧 Pawn 不能用同 UID 污染新缓存。
  - `Script/Common/Utils/WorkTimedCardHelper.lua`：限时卡/清理卡读取改走 reader；未知读取不清卡、不写 `WorkIncomeTime=0`，读取码随返回值传播。
  - `Script/Common/Utils/RankPrivacyHelper.lua`：匿名状态回填改走 reader；未知读取不置 `_RankPrivacyRestored`。
  - `Script/Function/NewPlayerTutorialRewardState.lua`：`ReadArchive` 改走 reader；未知空引导保留新号教程兼容并标记未验证，已知旧档坏读返回 `ArchiveReadBlocked:*`。
  - `Script/gamemode/PlayerCompensation.lua`：`ReadArchiveStrict` 改走 reader；两处宠物奖励快照先取全部返回值，`petSnapshotOk=false` 在修改 claim 账本前返回 false，整 mutator 不提交、不写 Done。
  - `Script/gamemode/PlayerGetMSCard.lua`：每日检测、购卡回调、补偿发卡读取改走 reader；已知旧档坏读跳过卡状态/发奖，已付款回调标记待核对。
- 验证（lupa 2.8 / Lua 5.5，真实模块，系统 temp，未 PIE/未实机）：
  - 10 个改动文件 `compile` 全部通过。
  - 测试 1（32 断言）：可信深副本与源不变；已知旧档 nil→`ReadUnavailable`、非 table→`InvalidArchiveType`、缺 `PetData`→`InvalidArchiveStructure`；fresh nil/`{}`→`UnverifiedBootstrap`；legacy 无批次/明确空 `PetData`→`TrustedArchive`；owner 不匹配→`OwnerChanged`；Update 已知旧档 nil 时 mutator=0/Save=0；可信档 Update mutator=1/Save=1 且哨兵保留；BuildFinal 已知旧档 nil 拒绝；pending 普通读拒绝、`PendingConfirm` 允许。
  - 测试 2（21 断言）：SaveAll 已知旧档 nil Save=0；可信档 Save=1；PetActorDic 已知旧档 nil 返回 false 且 loaded/trusted/ready=false、奖励未执行；legacy 明确空 `PetData` 加载成功且 loaded/trusted/ready=true、非 bootstrap；PlayerLogin 未 loaded 不刷卡、未 trusted 拒绝、trusted 后刷卡 1 次。
  - 测试 3（5 断言）：补偿宠物快照强制失败时第三次 Save 不发生、账本保持 Applying 非 Done、`PetData` 未被清空。
  - 测试 4（4 断言）：当前 Pawn 回调写缓存；旧 Pawn/旧 Controller 回调不污染新 UID 缓存。
  - 测试 5（3 断言）：pending 未确认阻断读档；重试定时器创建抛错后本代 `_PendingArchiveRetryActive=false`，不残留 active。
  - 测试 6（4 断言）：限时卡已知旧档坏读不清卡/不写属性；匿名回填不置恢复完成；教程读档返回 `ArchiveReadBlocked`。
- 未验证/外部缺项：
  - 未 PIE/实机；平台真实 nil/旧档/截断档/异常、自然跨局与 DS 硬截止未验证；`ReadbackVisible` 非 durable/CAS。
  - **新 DS 无可信历史且空/nil/size0 无法区分新号 vs 读取失败**：本批保留原未知空新号兼容分支并标 `UnverifiedBootstrap`，没有设置 `certified=true`，也没有扩大为禁所有新玩家；该缺项需平台提供 NotFound/ReadFailed 区分或新号服务端信号，不能宣称“读取已完全安全”。
  - `MonthlyCardAndSeasonCard.lua` 为未挂载兼容入口，未迁移 reader；本批未改管理器、未 PIE、未做真实档。
- 状态：代码已修改，隔离验证通过；管理器条目保持 `pending_verification`，不标 done。

## 2026-12-04 离线收益/在线一次性操作共同协议与教程最新基线（真实模块隔离验证，未 PIE/实机）

- 输入：deep 定案 `DecideRewardPersistence` 与用户本批契约。范围限定“离线纯数据事务 + 教程最新基线”，不是支付/背包原子事务；不新增通用 event store，不扩券/订单/月卡礼包队列，不改 manager。
- 代码变更（契约内 11 个 Lua 文件）：
  - `Script/gamemode/ControllerExitGame.lua`
    - 新增独立 `ArchiveOperations` 与 `PrepareArchiveOperation(Controller,operationID,kind,build,token)`、`AdvanceArchiveOperation(Controller,operationID,token,roundToken)`、`MarkArchiveOperationApplied`、`GetArchiveOperation`、`GetUnresolvedArchiveOperation`、`HasUnresolvedArchiveOperation`、`IsPlayerBusinessBlocked`。
    - 状态机 `Prepared → RetryableFalse / SubmittedUnverified / SubmitUnknown → Confirmed → Applied`；复用批级 5 次总预算、同秒 1 次、DS 游戏时钟；`false` 同 payload 重提，`nil/true/exception` 只读；Get 异常当轮不 Save；确认比较按操作所属字段（离线金币/消费标记/逐宠等级经验次数派生魅力；教程金币/状态），允许合法 successor 改其他字段，不要求永久保留旧 `ArchiveCommit.BatchId`。
    - 在线操作独立索引，不写 `PendingExitArchives`，确认不生成 `FinalExitTarget` 凭证；`UpdatePlayerArchive`/`SaveAllPlayerArchive` 在未决操作期间拒绝普通整写；`EnsureFinalTarget` 先推进已接纳操作再建本代目标；`AreAllFinalTargetsConfirmed` 把未 Applied 操作计入阻断。
  - `Script/gamemode/ExpLevelUp.lua`：从 `SettleEntry` 提取唯一纯计算核心 `ComputeSettlement`；新增 `PreviewExperience`（冻结绝对计划，不改条目/记录/Actor）与 `ApplyExperiencePlan`（按 OriginIndex/Slot 解析，先安装确认魅力与等级高水位，再绝对设置等级/经验/上限/派生 WorkingLevel/Size/Reducing/次数/行为；不调用 `HandlePetLevelCharmGrowth`，重复调用幂等）。
  - `Script/gamemode/PlayerExitGame.lua`：新增 `MergePlayerAttributesWithoutExit`，无 Capture、无 ExitTime 改写，保留属性扩展键，Gold/ExitTime 由调用方显式写入，读取失败不用默认 0 覆盖。
  - `Script/gamemode/PlayerLogin.lua`：离线收益改为共同操作协议。稳定 ID `offline:v1:<精确原 ExitTime 的 %.17g 往返编码>`；Prepare 内基于 trusted 最新档一次构造完整 payload（新金币+完整 PlayerAttributes、精确 PetData、OfflineIncome.ExitTime=0/LastSettledExitTime/剩余托管）与 applyPlan；确认前零金币/工次/经验/派生魅力投影、零完成提示；unknown 重入同 ID 不重算不重提；确认后按冻结绝对结果投影，投影前复核当前 UID/session/Pawn，部分失败保留 Confirmed 只续接；`processing=true` 时服务端只发处理中信号（客户端配套见未决项）。
  - `Script/gamemode/PetActorDic.lua`：登录尾链改 `_LoginRewardsStage` 游标（1 离线 → 2 月卡 → 3 补偿 → 4 教程 → 5 完成）；只有 `PlayerLogin.Execute` 返回 true 且无未决操作才推进，`_LoginRewardsExecuted` 不再提前置位吞失败。
  - `Script/Blueprint/CF_KHDRPC.lua`、`Script/Function/NewPlayerTutorialPetReward.lua`：首次领养/牛来宠物快照移入真正 mutation 内，基于该次 `latestData.PetData` 构建，检查 `snapshot,ok,reason`，失败整次拒绝；不再闭包捕获旧快照覆盖期间新增宠物。首次领养随机选择在 spawn 前写入 `_FirstAdoptSelection`，同会话重试复用同一只，mutation 成功后才清除；失败保留供重试，不重抽。
  - `Script/Function/NewPlayerTutorialRewardState.lua`：教程金币改走共同协议，先写 applying 再 Prepare；`GoldAfter` 与 `GoldStatus=granted` 同档确认后绝对投影，不再运行时 Add 后只写状态；`GrantGold` 优先续接已有冻结操作（即使读回已显示 granted）；`Claim` 在已有未决金币操作时跳过 prepare/finalize 普通整写，避免门禁自挡；历史 `granted/applying/review` 不因无新 journal 重复发。
  - `Script/gamemode/WorkGold.lua`、`Script/Blueprint/Prefabs/Monsters/Pet.lua`、`Script/Blueprint/UGCPlayerController.lua`：打工结算、宠物计时、KHDRPC 分发统一改用 `IsPlayerBusinessBlocked`，兼容在线 pending 与退出封口，不改所有 RPC 架构。
- 越界与回滚（如实记录）：
  - `Script/gamemode/PlayerGetMSCard.lua` 本批 files 未包含；曾追加统一门禁 6 行，已回滚为原封口检查，无本批残留。
  - `Script/Blueprint/CF_FWDRPC.lua` 本批 files 未包含；曾改 `C_ShowOfflineWorkGoldTips` 第 6 参数 processing，已回滚原函数。该客户端配套已由主控另行派发的合规批 `WireOfflinePendingNotice` 完成并停写：其回包证据为真实 handler 6 场景 `ALL_ASSERTIONS_PASSED`，processing=true 仅中性提示、不调用 `RevueUIShow`、不显示 +0；旧 5 参/false 成功行为不变。本批未再改该文件。
- 验证（lupa 2.8 / Lua 5.5，真实模块，系统 temp；未 PIE/真实档/网络修改/manager）：
  - 13 个 Lua 文件 `compile` 全部通过（含回滚前的 CF_FWDRPC/PlayerGetMSCard 编译检查；最终交付以契约内 11 文件为准）。
  - 隔离加载真实 `ControllerExitGame/ExpLevelUp/PlayerExitGame/PlayerLogin/NewPlayerTutorialRewardState/NewPlayerTutorialPetReward/WorkGold`，仅隔离平台 Get/Save、RPC、属性、UID/Pawn、GUID、计时器与表格。
  - 核心矩阵 68 项断言：65 项通过；教程 unknown 3 项（延迟可见后金币未投影、操作未 Applied、finalize Save 数不足）在修复前失败，定位为 `Claim` 在已有未决金币操作时先写 prepare 被门禁挡住、且 `GrantGold` 把 granted 提前返回；修复后教程 unknown 8 项独立复验全过。
  - 关键证据：原 Gold=1000、两宠各 10 次；首次 payload `Gold=1200`、`OfflineIncome.LastSettledExitTime=1000`、`ExitTime=0`、逐宠 `Level=2/Experience=0/WorkCount=0/Behavior=2/CharmValue=200`，`SomeField` 扩展键保留；确认前运行时 Gold=1000、WorkCount=10、Experience=0、CharmValue=100；`nil_old` 重入不新增 Save；`false` 同 payload 重试 Save=2 且只加一次 200；Apply 中途抛错保持 Confirmed，重试后 Gold=1200 不叠加；同 Path 双宠按 OriginIndex 分别 Level=2/Exp=0/Charm=200；在线 pending 使 Update/SaveAll/FinalTarget 被拒且 WorkGold 金币/工次/物品零变化；Save 异常 `SubmitUnknown` 只读、不重提，延迟可见后确认投影；教程 commit `Gold=11000/GoldStatus=granted/GoldAfter=11000`，重入 `already_granted` 0 Save；教程 unknown 续接后同样 11000；教程宠物 mutation 前已有另宠保留、目标追加，快照失败保持 `spawning` 不置 granted。
  - 教程宠物快照 8 项断言全过；payload/WorkGold/Save 异常 16 项断言全过。合并去重后本批共 94 项断言通过。
- 未验证/剩余缺项：
  - **跨代 handoff 未完成（review 确认，需 reason 定案，不自行修）**：`ArchiveOperations` 按 UID 单例保存未 Applied 的旧 token 操作；新 controller 调 `AdvanceArchiveOperation` 会因 token 不匹配返回 `OwnerChanged`，而 `GetUnresolvedArchiveOperation` 仍按 UID 返回该记录，普通写/FinalTarget 被永久阻断。不能采用“按 token 过滤”或“直接 Review 移出阻断”，会丢失未确认/已确认待投影结果；需定最小跨代 handoff（保留记录、允许新 owner 只读确认/投影或显式 handoff 状态）。
  - **1 秒 LastSettled tolerance 仍在**：`PlayerLogin.SETTLED_EXIT_TIME_TOLERANCE_SECONDS=1` 仍用于旧记录尊重，违背“精确 ExitTime 不 1 秒容差合并”；需 reason 定是否改为精确相等或只对旧档标记兼容。
  - **WorkYou/actor=nil 投影缺口**：离线 applyPlan 的 Pets 未包含 WorkYou 冻结字段（payload PetData 无 WorkYou），`ApplyExperiencePlan` 在 actor=nil 时只更新 record 的 Level/Experience/EXPMax/WorkingLevel/Size/Reducing/CharmValue，未更新 record.WorkCount/Behavior；actor 失效时工次/行为不落记录。需 reason 定最小修法。
  - 未 PIE/实机；平台真实 nil/旧档/截断档/异常、自然跨局与 DS 硬截止未验证；`ReadbackVisible` 非 durable/CAS。
  - 新 DS 无可信历史且空/nil/size0 仍无法区分新号 vs 读取失败，保留 `UnverifiedBootstrap` 兼容分支但未 certified；需平台 NotFound/ReadFailed 或新号服务端信号。
  - 支付外部契约仍缺稳定订单 ID/查询/重放/确认语义；本批未新增支付账本、补发或退款。
  - 客户端“离线收益处理中”提示已由独立合规批 `WireOfflinePendingNotice` 完成并停写：真实 handler 6 场景 `ALL_ASSERTIONS_PASSED`，processing=true 仅中性提示、无 Revue/+0，旧 5 参/false 成功行为不变（证据来源：其回包；本批未重复验证客户端）。
  - `Pet:CalculateWorkRates` 仍非纯函数；纯 plan 阶段只刷新倍率缓存，已断言金币/工次/经验/派生魅力零变动。
  - 管理器条目保持 `pending_verification`，本批未写管理器、未标 done。
- 知识库：更新项目页 `2026-12-04_玩家存档弱网断网深度审计与故障注入.md` §十五 与通用手册 `2026-12-04_玩家存档深度排查与故障注入手册.md` §十九；补记上一 reader 批次“6 组 69 断言”范围。
- 状态：代码已修改，契约内隔离验证通过；越界文件已回滚；无在途写入。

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
