# pet_paradise 长期笔记（2026-11-24 压缩版）

> 详细实例与时间线见 `.workbuddy/memory/YYYY-MM-DD.md`。

## 一、改工程文件的铁律

- 🔴 编辑后**必须从磁盘回读核对**（统计关键串次数），不能只信「编辑成功」。
- 多处改动走 Python 补丁脚本：精确串替换 + 每项命中断言 + 写回回读 → 再跑 `luac -p` + `luaparser` AST。
  Python 用托管 venv `C:\Users\Administrator\.workbuddy\binaries\python\envs\default\Scripts\python.exe`（系统 Python 无 luaparser）。
- 🔴🔴 **工程目录内任何位置都不得存放 `.lua` / `.lua.bak` / `*.bak2`（含 `.workbuddy/`）**：编辑器会扫描全工程 .lua 当脚本加载，
  沙箱里 `loadfile`/`io.open` 为 nil → 连弹 Error 框并打乱加载流水线（连带打崩 `ExtendResource/*/Common.lua` 顶层 `UGCRequire`）。
  冒烟/备份一律放工程外 `C:/Users/Administrator/.workbuddy/<project>-tmp/`；`.py` 不受影响。
  另：`UGCLuaBindFiles.txt` 是编辑器**照清单加载**的入口，曾被误写入 12 行 `.workbuddy/tmp/*.lua`，务必别让补丁脚本改它。
- 🔴 **禁止 lua 文件顶层裸调 `UGCGameSystem.UGCRequire(...)`**：`PIE.CheckLua.ExecuteAndContentCheck` 在半初始化环境跑顶层代码，
  该字段尚未挂载 → 每个文件弹一个 Error 框、`CheckUploadLuaFileValidationFailed`(10001)。
  统一写法 `if UGCGameSystem and UGCGameSystem.UGCRequire then ... end`；需句柄的用惰性 `GetXxx()`；
  `local Delegate = ...` 必须给最小桩 `{ New = function() return {} end }`。
- 🔴 写补丁拼接代码后**必须跑 `luac -p`**：曾因 `GUARD` 已含 `then` 又拼 `" then"`，8 个文件 `then then` 语法报错。
- `.uasset` → JSON：`C:\Program Files (x86)\UAssetGUI.exe tojson <uasset> <json> VER_UE4_24`，输出放工程外（必须显式给输出路径）。
  DataTable 行名 = 第一列值（如 ItemID），取 `Table.Data` 遍历，用 `row.get("Name")` 兜底。
- 🔴 **改 UMG 控件树优先用编辑器 Python（ue_py）**，不要手改 JSON：
  `ue.load_object(UGCWidgetBlueprint, 路径)` → 找**两棵树**（本体 + `Default__Xxx_C:WidgetTree`）→ `ue.new_object(Image, tree, 名)` →
  `root.call_function('AddChildToCanvas', ...)` 自动建 slot → 改属性 → `t.set_property('AllWidgets', ...)` → `bp.save_package()`。
  改完 UAssetGUI 重转 JSON 回读。**不要 `compile_blueprint`**（会覆盖外挂 Lua 的 Editor Generated 段）。
- ue_py 属性：`obj.Prop = scalar` 可直写；**UScriptStruct 用活视图** `s = obj.StructProp; s.set_field('X', v)`（再赋回会被 guard 拦成 0）；
  数组用 `obj.set_property('Arr', list)`；`FLinearColor` 字段小写 `r/g/b/a`，`FVector2D` 小写 `x/y`。
- 🔴 **不要自行启动/重启 PIE**；资产改动的视觉验证先问用户。只读查询不受限。

## 二、物品与装备（2026-11-24 新增）

- 🔴 判断「物品加入背包会不会自动装备」→ 查 `Asset/Data/Table/UGCBattleItem.uasset` 的 `AutoEquipAndDrop` 与 `CanEquip` 两列，别猜引擎行为。
  实例：`8310059 UZI` `AutoEquipAndDrop=True` ⇒ `AddItemV2` 后引擎已自动装槽，再调 `EquipItemToAnySlotV2` 就是**重复装备** →
  官方判失败并弹原生「装备失败！」。`8310003/8310015`（卡类）`CanEquip=False`，官方本就不给装备入口。
- 🔴 装备兜底**禁止写「最后一次强制装备」**：装备失败在原生层就是弹窗，强制只会把静默失败变成用户可见报错。
  正确姿势：先 `UGCWeaponManagerSystem.GetCurrentWeapon` 判空，确实空手才提交一次。
- 卡类道具一律 `Consumable=false`，消耗必须显式 `UGCBackpackSystemV2.RemoveItemV2` 并回读；礼包（`CustomType=="GiftPackage"`）`CheckUse` 返回 false。

## 三、UI 动效（UIMotionKit）

- 统一入口 `Script/Common/UI/UIMotionKit.lua`（仅客户端，`UGCTweenSystem`）；禁止自建逐帧 Tick；令牌集中在 `DEFAULT_TOKENS`/`DEFAULT_METRICS`。
- 销毁前必须 `UIMotionKit.Release(self)`；数值动效终点用服务端权威值。
- 多相位动效在**完成回调内串行**创建（同 Key 同步连发会被 `KillByKey` 杀掉）；有终值的链必须传 `Terminal`。
- `PlayAttention` 需 `{ ExtraKey = "..." }` 隔离；「回到原大小」必须走 `SetBaseScale` 的设计基准缩放，禁止写死 1.0。
- 禁忌：`PlayGuideSpotlight.MaskWidget` 只能传独立遮罩；`PlayLoadingProgress` 第一个文本参数会被 `%d%%` 覆盖。
- ⚠️ UMG 属性绑定函数（`TextBlock_xx_Text`）每帧回调，禁止直接调打日志的引擎接口，必须缓存。

## 四、UMG / 主界面控件

- `OpenShop.uasset` 有**两棵 WidgetTree**（本体 + CDO 模板）；JSON 里 `Slot/Content/OuterIndex` 是 **1-based 包索引**（= export 下标 +1）。
- 非蓝图变量控件（如 `NowMisson`、`Image_RenWuRedDot`）→ Lua 走 `GetWidgetFromName(name)`，退化 `WidgetTree.FindWidget`。
- `TextBlock.ColorAndOpacity` 上色：`ca = w.ColorAndOpacity; ca.SpecifiedColor = ue.FLinearColor(...)`（活视图整体赋值）。
- 🔴 **整页/整块「半透明」先查那张背景 Image 的 `ColorAndOpacity` alpha**（2026-12-07 `ditu` 实测：
  `Image_0` 遗留 `a=0.7` → 全屏 70% 不透明盖住一切；`RenderOpacity` 却是 1.0，两者是独立乘数）。
  `ue_py` 修：`w.set_property("ColorAndOpacity", ue.FLinearColor(1,1,1,1))`（FLinearColor 没有 `set_field`）→
  `compile_blueprint` → `save_package` → 重新 load 回读；等于默认值后该属性会从 .uasset 里整条消失，属正常。
- 红点口径 `Script/Common/Utils/DailyTaskRedDot.lua`：`DaylityWorkCount>=10` 或 `DaylityPerfectWorkCount>=5` 且 `<9999999`；
  主界面 `Image_RenWuRedDot` 与任务页 `RenWuLan` 原有条目红点**共存**，共用判定。
  属性委托是**多播**，各模块 `RemoveGameAttributeChangedDelegate` 只解自己的句柄。
- 签到红点 `Script/Common/Utils/SignInRedDot.lua`：控件 `Image_QianDaoRedDot`（Image，贴图同 `RenWu_RedDot`，`Pos(676.5,121.4) 20×20`，默认 Collapsed）；
  判定 = 活动在期内 + `now > NextDayTime` + `DayNum < #Awards`；靠签到组件 `OnUpdateSignInEventDataDelegate`/`OnConfigDataLoaded`
  加 60s 巡检刷新。入口注册在 `OpenShop:Construct` / `Destruct`。
- 引导状态分发 `Script/Common/Utils/TutorialMissionTracker.lua`。
- 同一个 UI 可能有多个创建入口（如仓库 UI 除 `OpenShop.Image_119` 还有 `Adopt/Cube_Blueprint`）→ 防重复实例的守卫放在**控件自身 Construct**。
- 🔴 **主界面布局（WidgetLayout）切换一律走 `Script/Common/Utils/WidgetLayoutHelper.lua`**，禁止再直接调用
  `UGCWidgetManagerSystem.SetWidgetLayout`（全项目 33 处已统一，Helper 负责幂等/重试/强制收敛）。
  官方《和平主界面控件布局》注意事项：同一蓝图只可加载一次、不推荐同时加载多个、切换应先卸载再加载；
  但 `SetWidgetLayout` 是异步加载，**同帧先 Default 再目标会乱序**，所以卸载默认关闭、最终态靠延迟 `ForceRestoreDefault` 收敛。
  「打开时切 ShanDian、关闭时恢复默认」的 UI，恢复必须写在**关闭按钮 + Destruct 两处**（漏一处就偶发停在原生 HUD）。
  注释「教程每显示一步都切一次布局」属于重复加载同一蓝图，已由 Helper 幂等拦截。

## 五、动画 / 卡死 / 3D 预览红线

- 🔴 玩家网格在 AnimationBlueprint 模式下 `PlayAnimation()` 空转：先 `SetAnimationMode(1)` 播完再 `SetAnimationMode(0)`。
- 🔴 禁止对玩家网格 `Stop()` / `SetAnimInstanceClass(cls,true)`（毁 20+ 子实例且不可自愈）；恢复统一走 `CF_FWDRPC.RestorePlayerAnimationMode`。
- 🔴 卡死判据：客户端日志**帧号不再增长** + Assertion 框；仅帧号增长是 Lua 卡顿。配套 DS `OnNetConnectionLongTimeNoReceived`。
- 🔴 `LogD3D11RHI: Bound Layout='FPrimitiveUniformShaderParameters' Shader=''` = 空 Shader 绘制，源于本地 3D 预览 SceneCapture
  在 Actor 销毁/区域卸载后仍逐帧提交 → **销毁前 `bCaptureEveryFrame=false` + `bCaptureOnMovement=false`**，跨区传送前兜底销毁一次。
- 🔴 `Pet_C.Player` 类型与工程 `UGCPlayerPawn_C` 不符，赋值必抛 `LuaExtend_FetchValue`，别依赖。

## 六、区域传送 / 落点

- 护理/游乐区 `BoxComponent` 半长极小（清洗/喂食/摩天轮 25,25,32；打工区 16,16,32）→ 传送坐标必须落在盒心水平 ±25 内。
  打工区在子关卡 `/pet_paradise/dagongquyu`，需先加载才能查 Actor。
- 传送 Z 惯例 = **地面 + 玩家胶囊半高 88**；站立面语义的表项加 `ZIsStandingSurface=true`，`ServerRPC_TutorialTeleport` 自动补 88（不要全局加）。
- 清洗站位 `Script/Common/Utils/CleanPetSlotManager.lua`：25 位贪心布点；宠物 Z = 站立面 + 88×体型缩放，落位要 `StopMovementImmediately`。
- 受限 Lua 用 `FAR_DISTANCE_SQ = 1e18` 代替 `math.huge`。

## 七、DS / 排行榜

- 平台无换房/续房，DS 默认 30 分钟。DS 关闭后客户端必须 `UGCGameSystem.DisconnectClient()`（`HandleDSCloseNotify` → `FWDRPC_Call/ClientDisconnectForGameEnd`）；`GameOver()` 在其后调用。
- `GetDSRemainingTime()` 开局可能瞬时 0 → 轮询要「曾读到正数 + 连续 N 次非正」门槛；`DSCloseNotify` 才是权威信号。
- 排行榜随 DS 重建；跨局保留走 `RankPrivacyHelper`（存档键 `RankListPrivacyState`）。缺 `AreaID` 环境引擎匿名写入恒失败，匿名态由工程侧权威承担。
- 向官方 ExtendResource 注入 `local` 函数必须插在**第一个调用方之前**；重下模板会覆盖补丁（目前 GiftPack/RankingList/ShopV2/SignInEvent/TaskTemplate 共 15 处补丁）。

## 八、Lua ↔ 蓝图命名冲突

- 🔴 Lua 类表顶层**禁止** `Module.VarName = 0` 与蓝图变量同名（引擎逐条弹 `Lua Script Name Conflict`）。
  默认值统一放 `ReceiveBeginPlay` 按实例初始化；运行期 `self.VarName = v` 不受影响。
- 排查：UAssetGUI 出 JSON 取 `Name=="VarName"` 全集，与 Lua 类表键求交集。扫描器正则别漏 `\}`，否则 `{}` 行恒不匹配。

## 九、数据表软引用（上传预校验）

- 上传前 `LogUGCDataTableValidator` 逐表检查软引用，失败弹「数据表预上传验证」并**卡住上传**。报错 `Row=<行名>` 是行名不是行号。
- 🔴 判定资源失效**不要用** `LogLinker: 资产"…"版本不匹配`（无关资产也打）；权威判据是 `ue.load_object(Texture2D, pkg)`，
  失败会写 `Package '…' does NOT exist on disk`；配 `ue.resolve_asset(短名)` 拿 `load_path`（别自己拼）。
- `/Game/...` 资产全在 `Content/Paks/core.pak`（加密），不能靠 find/ls 判断存在性。
- 🔴 写软引用单元格不能用 `data_table_modify_row` 直传字符串（报 `unable to set field`）；走活视图：
  `row = dt.data_table_find_row(name)` → `s = row.<field>` → `s.set_field('AssetPathName', 全路径含 .Name)` + `s.set_field('SubPathString','')`
  → `dt.data_table_modify_row(name, field, s)` → `dt.save_package()`；改完 UAssetGUI 逐单元格 diff。

## 十、原生 HUD / 布局

- 🔴 真正生效的 WidgetLayout = `UGCPlayerController` CDO 的 **`MainUIClass`**（本工程 `/pet_paradise/Asset/Blueprint/MainWidget`）；
  `Asset/UI/NewUGCWidgetLayoutBlueprint` 只是 Lua 切"默认"时的第二套，改它不影响开局 HUD。
- 查法：`UGCObjectToolset.GetProperties({"InstancePath":".../UGCPlayerController.UGCPlayerController_C","PropertyNames":"MainUIClass"})` → `RefPath`。
- 运行期强制折叠：`UUGCBlueprintFunctionLibrary.AddAdvancedCollapsedCount(w,1)` + `w:SetAdvancedCollapsed(true)`。
- **最终口径（2026-11-18 确认）**：主界面顶部**保留**罗盘等原生 HUD（`MainWidget` 静态值 `SelfHitTestInvisible(4)`）；
  **只有进商城**不显示罗盘（商城走 `NewUGCWidgetLayoutBlueprint`，用 `NAVIGATOR_UI_ENABLED=false` + `SetNavigatorVisible(false)` + 每秒巡检）。
  `Script/Blueprint/MainWidget.lua` 不在 `UGCLuaBindFiles.txt`，不能被回调。
- 🔴 不要再用「全局枚举布局实例 + 每帧压可见性 + 屏幕提示」探针（用户 2026-11-18 明确要求删除）；`NativeHudHider.lua` 只留 `FindChild`/`Collapse`。

## 十一、UI 生图 → 网页稿（2026-12-09）

- 🔴🔴🔴 **禁止把生图整张当 `background` 再叠文字**：底图占位字会和网页真字永久重叠，怎么调坐标都对不齐。
  正确流程 = **图标抠成透明 PNG + 文字真字体 + 卡片/面板/按钮用 CSS 按实测几何重画**。
- 本项目 v5 三张成稿在 `C:\Users\Administrator\Desktop\999image\pet_paradise_art2\`（entry / reborn / title，1672×941，奶油纸感单色线稿）。
- 🔴 **v5 网页稿的正确落点 = `C:\Users\Administrator\Desktop\999image\pet_paradise_v5\`**（entry / reborn / title 三页共用
  `assets/shell.css` 皮肤 + `assets/*_data.js` 数据 + `assets/icons` 图标）。**不要另建目录**。
  - 称号页：`title.html` + `assets/title_clean.png`（按 OCR bbox 擦掉稿上文字后的底板）+ `assets/title_ocr.json`。
  - ⚠️ 旧目录 `pet_paradise_title\` 是我早期自建的错误版本，**已废弃，别再引用**。
- 几何必须逐元素实测：本图卡框第 1~2 行 **151×135**、第 3~4 行 **137×107**，按同一尺寸套会让下半屏整体偏 28px。
- 🔴 **定稿图上很可能已经画了真文字**：先用 rapidocr 读出来（title.png 读出 26 块：「称号 / 10 20 / 收集 / 佩戴 /
  打工皇帝 / 商业化 / 永久 / +5% +5% -0.1s / 总加成 +42% +29% +5% -3% +2次 / 当前佩戴」），
  再按这些 bbox 擦字、按同样坐标写真字。**别假设它是空壳**（这次就栽在这）。
- 🔴 **做完必须跑像素校对**（见用户级 MEMORY.md 同名规则）：
  `D:\知识库\和平精英绿洲起源\备份\pet_paradise\tools\shot_compare.py "<URL>" "<定稿图>" "<输出目录>" "--text-json=<ocr.json>"`
  → `shot.png / diff_heat.png / side_by_side.png / report.json`；
  `text_masked_avg_diff < 8` 且 `text_masked_pct_gt30 < 3%` 才算 PASS，不达标继续改。
- 称号页实测（2026-12-10）：`masked_avg 1.75 / masked>30 0.45%` → PASS；对比图在 `pet_paradise_v5\compare_title\`。
