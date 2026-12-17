local MenuRegistry = {}

--- 构建GM面板菜单，并将所有项目自定义功能统一收拢到一个顶级分类。
--- @param DebugUI userdata GM调试界面对象
--- @return table GM面板菜单配置
function MenuRegistry.BuildMenu(DebugUI)
    local _ = DebugUI -- 保留框架传入的调试UI对象
    local UGCGMUI = require("client.ingame.ugc.ugc_gmui")

    local customMenu = {
        ["客户端GM调试"] = {
            ["调试说明"] = {
                { UGCGMUI.ItemTypeEnum.Button, { { "GM调试说明" }, { "弹出客户端 GM 调试测试常用说明" } }, "C_ShowGMDebugTips" },
            },
            ["背景音乐"] = {
                { UGCGMUI.ItemTypeEnum.Button, { { "切换背景音乐" }, { "点击切换当前玩家背景音乐开关，循环由Wwise事件配置控制" } }, "C_ToggleBackgroundMusic" },
            },
        },
        ["宠物调试"] = {
            ["生成测试"] = {
                { UGCGMUI.ItemTypeEnum.Button, { { "生成自己的测试宠物" }, { "在当前玩家身边生成一只归属自己的测试宠物" } }, "S_SpawnTestPet" },
            },
            ["经验操作"] = {
                { UGCGMUI.ItemTypeEnum.TextInput, { { "增加宠物经验 [宠物名,经验值]", "云球球,100" }, { "格式: 宠物名,正整数经验增量（如 云球球,100）；走权威 ExpLevelUp 结算，未登记宠物会失败" } }, "S_AddPetExperience" },
            },
            ["宠物Id操作"] = {
                { UGCGMUI.ItemTypeEnum.Button, { { "清空已拥有宠物Id" }, { "清空PlayerController._ownedPetIds数组，方便重复抽取宠物池" } }, "S_ClearOwnedPetIds" },
            },
        },
        ["排行榜调试"] = {
            ["分数操作"] = {
                { UGCGMUI.ItemTypeEnum.TextInput, { { "更新分数 [UID,RankID,Score,累加]" }, { "格式: UID,RankID,Score,IsIncremental(0覆盖/1累加)" }, "10001,1,1000,0" }, "S_RankUpdateScore" },
                { UGCGMUI.ItemTypeEnum.TextInput, { { "重置分数 [UID,RankID]" }, { "将指定玩家在目标排行榜上的分数清零" }, "10001,1" }, "S_RankResetScore" },
                { UGCGMUI.ItemTypeEnum.Button, { { "注入 200 个测试玩家到 1/2/3 榜" }, { "向 1、2、3 号排行榜各追加 200 个固定测试玩家" } }, "S_RankAdd200TestPlayers" },
            },
            ["数据查询"] = {
                { UGCGMUI.ItemTypeEnum.TextInput, { { "查看排名 [UID,RankID,周期]" }, { "格式: UID,RankID,RankingCycles(0当前/1上一期)" }, "10001,1,0" }, "S_RankViewRank" },
                { UGCGMUI.ItemTypeEnum.TextInput, { { "查看配置 [RankID]" }, { "查看排行榜配置和奖励数据" }, "1" }, "S_RankViewConfig" },
                { UGCGMUI.ItemTypeEnum.Button, { { "查询所有激活排行榜" }, { "打印所有已激活排行榜的概要信息" } }, "S_RankQueryAll" },
            },
            ["分页请求"] = {
                { UGCGMUI.ItemTypeEnum.TextInput, { { "分页请求数据 [RankID,Start,Count,周期]" }, { "格式: RankID,StartIdx,Count,RankingCycles" }, "1,1,10,0" }, "S_RankRequestData" },
            },
            ["奖励与清理"] = {
                { UGCGMUI.ItemTypeEnum.TextInput, { { "领取奖励 [UID,RankID]" }, { "为指定玩家领取排行榜结算奖励" }, "10001,1" }, "S_RankClaimAward" },
                { UGCGMUI.ItemTypeEnum.Button, { { "清空所有排行榜数据" }, { "PIE 专用：清空所有玩家的排行榜数据" } }, "S_RankClearAll" },
            },
        },
        ["金币调试"] = {
            ["属性操作"] = {
                { UGCGMUI.ItemTypeEnum.TextInput, { { "设置 Gold [GoldValue]" }, { "格式: GoldValue，覆盖当前玩家的 Gold 值" }, "1000" }, "S_GoldSetValue" },
                { UGCGMUI.ItemTypeEnum.TextInput, { { "增减 Gold [Delta]" }, { "格式: Delta，可正可负，并触发 OnGoldChanged" }, "500" }, "S_GoldAddValue" },
            },
            ["数据查询"] = {
                { UGCGMUI.ItemTypeEnum.TextInput, { { "查询 Gold [UID]" }, { "格式: UID，打印该玩家当前的 Gold 值" }, "10001" }, "S_GoldViewValue" },
                { UGCGMUI.ItemTypeEnum.TextInput, { { "综合测试 [InitialGold,AddGold]" }, { "执行设置 -> 增加 -> 三榜查询的完整流程" }, "1000,500" }, "S_GoldTestAll" },
            },
        },
        ["测试补给"] = {
            ["任务中心"] = {
                { UGCGMUI.ItemTypeEnum.TextInput, { { "设置累计登录天数 [天数]" }, { "仅当前 PIE 测试角色，随正常存档保存。输入 0 全锁，7 全开，不改签到和周常。" }, "7" }, "S_PIETestSetLoginDays" },
            },
            ["道具与称号"] = {
                { UGCGMUI.ItemTypeEnum.Button, { { "查看测试补给" }, { "仅本地 PIE 的授权 GM；当前角色。显示现有数量、初始领取状态。" } }, "S_PIETestSupplyStatus" },
                { UGCGMUI.ItemTypeEnum.Button, { { "初始化测试补给" }, { "道具限一次：神话洗练石100、定魂锁200、转生保级符30、晶石10000。仅 PIE 10002 同时将已有宠物升至100亿级，可再点补升新宠。" } }, "S_PIETestSupplyStart" },
                { UGCGMUI.ItemTypeEnum.Button, { { "洗练 · 补足神话洗练石" }, { "仅补至 100 个，不扣除超出部分" } }, "S_PIETestSupplyWash" },
                { UGCGMUI.ItemTypeEnum.Button, { { "词条 · 补足定魂锁" }, { "仅补至 200 个，不扣除超出部分" } }, "S_PIETestSupplyEntry" },
                { UGCGMUI.ItemTypeEnum.Button, { { "转生 · 补足保级符与晶石" }, { "背包保级符补至 30，材料账本晶石补至 10000" } }, "S_PIETestSupplyReborn" },
                { UGCGMUI.ItemTypeEnum.TextInput, { { "添加指定称号 [名称或 Key]" }, { "输入永久称号全名或 Key，例如 图鉴达人 或 Dex_5。不更换佩戴，不改排行榜。" }, "Dex_5" }, "S_PIETestGrantTitle" },
                { UGCGMUI.ItemTypeEnum.Button, { { "解锁全部称号" }, { "永久称号写入当前测试档，排行榜称号仅本局生效，不改排名或佩戴。" } }, "S_PIETestUnlockAllTitles" },
            },
        },
        ["道具调试"] = {
            ["技能道具发放"] = {
                { UGCGMUI.ItemTypeEnum.Button, { { "发放全部宠物技能道具" }, { "向当前玩家发放基础和高级宠物技能道具各 1 个" } }, "S_GrantAllPetSkillItems" },
                { UGCGMUI.ItemTypeEnum.Button, { { "发放清理道具" }, { "向当前玩家发放 1 个基础清理道具" } }, "S_GrantCleanItem" },
                { UGCGMUI.ItemTypeEnum.Button, { { "发放互动道具" }, { "向当前玩家发放 1 个基础互动道具" } }, "S_GrantInteractItem" },
                { UGCGMUI.ItemTypeEnum.Button, { { "发放喂食道具" }, { "向当前玩家发放 1 个基础喂食道具" } }, "S_GrantFeedItem" },
                { UGCGMUI.ItemTypeEnum.Button, { { "发放高级清理道具" }, { "向当前玩家发放 1 个高级清理道具" } }, "S_GrantAdvancedCleanItem" },
                { UGCGMUI.ItemTypeEnum.Button, { { "发放高级互动道具" }, { "向当前玩家发放 1 个高级互动道具" } }, "S_GrantAdvancedInteractItem" },
                { UGCGMUI.ItemTypeEnum.Button, { { "发放高级喂食道具" }, { "向当前玩家发放 1 个高级喂食道具" } }, "S_GrantAdvancedFeedItem" },
            },
            ["背包槽位测试"] = {
                { UGCGMUI.ItemTypeEnum.Button, { { "打印装备槽位" }, { "调用 GetEquipSlots 打印当前玩家所有装备槽位名称和显示名" } }, "S_PrintEquipSlots" },
            },
            ["背包填满测试"] = {
                { UGCGMUI.ItemTypeEnum.Button, { { "填满背包（默认道具池）" }, { "轮换添加测试道具，直到 IsCellCapacityFull 为 true，输出已占/容量与累计添加数量" } }, "S_FillBackpack" },
                { UGCGMUI.ItemTypeEnum.TextInput, { { "按道具ID填满 [道具ID,多个用逗号分隔]" }, { "先用指定道具占格，其堆叠用尽后自动用默认道具池补齐剩余格子" }, "8310044" }, "S_FillBackpackByItem" },
                { UGCGMUI.ItemTypeEnum.Button, { { "打印背包格子占用" }, { "打印已占格子数、已解锁容量、容量上限与是否已满" } }, "S_PrintBackpackCells" },
            },
        },
        ["天赋调试"] = {
            ["天赋满级"] = {
                { UGCGMUI.ItemTypeEnum.Button, { { "天赋全部升到满级" }, { "将角色8项天赋属性全部升到满级（免金币）" } }, "S_TalentMaxAll" },
            },
        },
        ["属性调试"] = {
            ["属性值操作"] = {
                { UGCGMUI.ItemTypeEnum.TextInput, { { "设置属性 [AttrName,Value]" }, { "格式: 属性名,值（如 Gold,1000  /  MonthlyCard,30  /  DaylityWorkCount,10）" }, "Gold,1000" }, "S_AttrSetValue" },
                { UGCGMUI.ItemTypeEnum.TextInput, { { "增减属性 [AttrName,Delta]" }, { "格式: 属性名,增减量（如 Gold,500  /  Gold,-200  /  MonthlyCard,30）" }, "Gold,500" }, "S_AttrAddValue" },
            },
            ["属性查询"] = {
                { UGCGMUI.ItemTypeEnum.TextInput, { { "查询单个属性 [AttrName]" }, { "格式: 属性名（如 Gold / MonthlyCard / SeasonCard / DaylityWorkCount）" }, "Gold" }, "S_AttrViewValue" },
                { UGCGMUI.ItemTypeEnum.Button, { { "查询所有属性" }, { "打印当前玩家全部常用属性值" } }, "S_AttrViewAll" },
            },
        },
        ["称号调试"] = {
            ["称号属性设置"] = {
                { UGCGMUI.ItemTypeEnum.TextInput, { { "设置称号属性 [AttrName,true/false]" }, { "格式: YueKa,true  /  PaiHangBan,false（支持true/false/1/0）" }, "YueKa,true" }, "S_ChenHaoSetBool" },
            },
            ["称号属性查询"] = {
                { UGCGMUI.ItemTypeEnum.Button, { { "查询所有称号属性" }, { "打印当前玩家ChenHaoShuJu的YueKa和PaiHangBan值" } }, "S_ChenHaoViewAll" },
            },
        },
        ["时间调试"] = {
            ["时间偏移"] = {
                { UGCGMUI.ItemTypeEnum.Button, { { "+1小时" }, { "时间偏移 +3600 秒" } }, "S_AddTimeOffset_1h" },
                { UGCGMUI.ItemTypeEnum.Button, { { "-1小时" }, { "时间偏移 -3600 秒" } }, "S_AddTimeOffset_1h_Back" },
                { UGCGMUI.ItemTypeEnum.Button, { { "+1天" }, { "时间偏移 +86400 秒" } }, "S_AddTimeOffset_1d" },
                { UGCGMUI.ItemTypeEnum.Button, { { "-1天" }, { "时间偏移 -86400 秒" } }, "S_AddTimeOffset_1d_Back" },
                { UGCGMUI.ItemTypeEnum.Button, { { "+7天" }, { "时间偏移 +604800 秒" } }, "S_AddTimeOffset_7d" },
                { UGCGMUI.ItemTypeEnum.Button, { { "-7天" }, { "时间偏移 -604800 秒" } }, "S_AddTimeOffset_7d_Back" },
                { UGCGMUI.ItemTypeEnum.Button, { { "重置" }, { "将时间偏移重置为0，恢复真实服务器时间" } }, "S_ResetTimeOffset" },
                { UGCGMUI.ItemTypeEnum.Button, { { "打印时间" }, { "打印原始服务器时间、偏移量、偏移后时间" } }, "S_PrintTimeInfo" },
            },
        },
        ["数据调试"] = {
            ["存档操作"] = {
                { UGCGMUI.ItemTypeEnum.Button, { { "手动触发离线存档" }, { "服务端执行：保存当前玩家宠物数据+Pawn属性到存档" } }, "S_SavePlayerArchive" },
                { UGCGMUI.ItemTypeEnum.Button, { { "手动触发读档恢复" }, { "完整恢复宠物Actor+玩家属性（调用PetActorDic读档逻辑）" } }, "S_LoadPlayerArchive" },
                { UGCGMUI.ItemTypeEnum.Button, { { "月卡/季卡每日检测" }, { "模拟登录时月卡/季卡跨天检测与奖励发放" } }, "S_CheckMonthlySeasonCard" },
                { UGCGMUI.ItemTypeEnum.Button, { { "清空玩家存档(客户端)" }, { "客户端API清空全部存档数据(含宠物/签到)" } }, "C_ClearPlayerArchiveData" },
                { UGCGMUI.ItemTypeEnum.Button, { { "清空玩家存档(服务端兜底)" }, { "服务端覆盖写入空存档+清零运行时属性" } }, "S_ClearPlayerArchiveData" },
            },
        },
        ["对局结束测试"] = {
            ["踢出玩家测试"] = {
                { UGCGMUI.ItemTypeEnum.Button, { { "模拟剩余60秒收尾" }, { "服务端调用正式 HandleDSCloseNotify 链路，验证存档、客户端断连与 GameOver 是否踢出玩家" } }, "S_TestKickPlayersAtOneMinute" },
                { UGCGMUI.ItemTypeEnum.Button, { { "立即执行GameOver" }, { "服务端直接调用 UGCGameSystem.GameOver，验证官方强制退出 DS 行为" } }, "S_TestGameOverImmediately" },
                { UGCGMUI.ItemTypeEnum.Button, { { "仅断开当前客户端" }, { "客户端调用 UGCGameSystem.DisconnectClient，验证实机客户端断连是否生效" } }, "C_TestDisconnectCurrentClient" },
                { UGCGMUI.ItemTypeEnum.Button, { { "仅返回大厅" }, { "客户端只调用 UGCGameSystem.ReturnToLobby，验证平台返厅流程本身是否可用" } }, "C_TestReturnToLobbyOnly" },
                { UGCGMUI.ItemTypeEnum.Button, { { "断连并返回大厅" }, { "客户端依次调用 DisconnectClient 与 ReturnToLobby，验证客户端能否真正离开对局" } }, "C_TestReturnToLobby" },
            },
        },
        ["关卡调试"] = {
            ["战力测试"] = {
                { UGCGMUI.ItemTypeEnum.TextInput, { { "设置战力 [战力值]" }, { "格式: 战力值，直接触发对应等级的武器更换（100→1级 500→5级 1000→10级）" }, "500" }, "S_SetCombatPower" },
            },
            ["标靶Box"] = {
                { UGCGMUI.ItemTypeEnum.Button, { { "生成SpawnBox管理器" }, { "在玩家当前位置生成SpawnBox管理器（自动管理TargetDummy标靶的生成与重生）" } }, "S_SpawnSpawnBox" },
            },
            ["传送"] = {
                { UGCGMUI.ItemTypeEnum.Button, { { "传送到仓库位置" }, { "传送玩家到仓库/牧场 (22058.3, 34191.2, -812.6)" } }, "S_TeleportToWarehouse" },
            },
        },
        ["游乐设施调试"] = {
            ["木马调试"] = {
                { UGCGMUI.ItemTypeEnum.Button, { { "开启木马流程" }, { "立即加速4s→维持速度(不限时)" } }, "S_StartAllTimers" },
                { UGCGMUI.ItemTypeEnum.Button, { { "关闭木马流程" }, { "减速4s后停止" } }, "S_StopAllTimers" },
                { UGCGMUI.ItemTypeEnum.Button, { { "列出所有木马" }, { "打印所有木马序号、位置和占用状态" } }, "S_ListMumaHorses" },
                { UGCGMUI.ItemTypeEnum.TextInput, { { "吸附到指定木马 [序号]" }, { "启动木马并吸附玩家到指定序号木马，例: 3" }, "3" }, "S_StartMumaByIndex" },
            },
            ["跳楼机调试"] = {
                { UGCGMUI.ItemTypeEnum.Button, { { "完整流程" }, { "上升→悬停→下落→急刹（全程12s）" } }, "S_StartDropTower" },
                { UGCGMUI.ItemTypeEnum.Button, { { "停止并回归" }, { "暂停并平滑回到起始位置" } }, "S_StopDropTower" },
                { UGCGMUI.ItemTypeEnum.Button, { { "返回初始位置" }, { "即时回到Z=420起点" } }, "S_ReturnToOrigin" },
                { UGCGMUI.ItemTypeEnum.Button, { { "传送到跳楼机位置" }, { "设置玩家位置&解除重力" } }, "S_TeleportToDropTower" },
            },
            ["摩天轮调试"] = {
                { UGCGMUI.ItemTypeEnum.Button, { { "启动摩天轮" }, { "加速5s → 匀速巡航（不限时）" } }, "S_StartFerrisWheel" },
                { UGCGMUI.ItemTypeEnum.Button, { { "停止摩天轮" }, { "减速5s后停止" } }, "S_StopFerrisWheel" },
                { UGCGMUI.ItemTypeEnum.Button, { { "重置摩天轮" }, { "立即暂停所有运动，回到初始状态" } }, "S_ResetFerrisWheel" },
            },
        },
        ["离线收益测试"] = {
            ["真实结算测试"] = {
                { UGCGMUI.ItemTypeEnum.TextInput, { { "模拟离线时长 [小时,次数]" }, { "只模拟退出时间，不授予托管时间或永久特权；格式：小时 或 小时,次数。没有打工宠物时自动准备第一只宠物" }, "1,1" }, "S_TestOfflineIncome" },
            },
        },
        ["gm灰度测试"] = {
            ["宠物等级"] = {
                { UGCGMUI.ItemTypeEnum.TextInput, { { "设置宠物等级 [宠物名,等级]", "云球球,50" }, { "升级走与正式升级相同的ExpLevelUp流程，触发打工区域解锁/体型变化/结算；等级无上限" } }, "S_GraySetPetLevel" },
            },
            ["宠物状态"] = {
                { UGCGMUI.ItemTypeEnum.TextInput, { { "设置生命值 [宠物名,数值]" }, { "通过StatusChange走完整逻辑，验证生命影响打工/生病/体型倒退等" }, "云球球,0" }, "S_GraySetPetHP" },
                { UGCGMUI.ItemTypeEnum.TextInput, { { "设置饥饿度 [宠物名,数值]" }, { "通过StatusChange走完整逻辑，验证饥饿影响打工/生病/体型倒退等" }, "云球球,0" }, "S_GraySetPetHunger" },
                { UGCGMUI.ItemTypeEnum.TextInput, { { "设置清洁度 [宠物名,数值]" }, { "通过StatusChange走完整逻辑，验证清洁影响打工/生病/体型倒退等" }, "云球球,0" }, "S_GraySetPetCleanliness" },
                { UGCGMUI.ItemTypeEnum.TextInput, { { "设置心情值 [宠物名,数值]" }, { "通过StatusChange走完整逻辑，验证心情影响打工/完美打工等" }, "云球球,0" }, "S_GraySetPetMood" },
            },
            ["商品发放"] = {
                { UGCGMUI.ItemTypeEnum.TextInput, { { "发放商品 [商品名或ID,数量]" }, { "支持月卡monthcard/季卡seasoncard/豪华礼包luxury/顶级礼包top/改名卡9000046/道具ID；月卡+30天每件，季卡+90天每件" }, "monthcard,1" }, "S_GrayGrantCommodity" },
            },
            ["活动与刷新"] = {
                { UGCGMUI.ItemTypeEnum.TextInput, { { "设置模拟时间 [年月日时分]" }, { "输入具体年月日时分（秒固定为0），如 2026-07-25 14:30" }, "2026-07-25 14:30" }, "S_GraySetDateTime" },
                { UGCGMUI.ItemTypeEnum.TextInput, { { "设置模拟时间为N天后 [天数]" }, { "输入整数天数，正数未来、负数过去，如 3" }, "3" }, "S_GraySetDayOffset" },
            },
            ["签到调试"] = {
                { UGCGMUI.ItemTypeEnum.TextInput, { { "查询签到状态 [EventID或留空]" }, { "留空或0=全部活动；输出本日已签/未签、累计天数/上限、补签数、下次可签时间" }, "0" }, "S_GraySignInQuery" },
                { UGCGMUI.ItemTypeEnum.Button, { { "重置本日签到状态" }, { "无论本日是否已签到，一律重置为【未签到】可直接再次签到；无需输入" } }, "S_GraySignInToggle" },
                { UGCGMUI.ItemTypeEnum.TextInput, { { "设置累计签到天数 [天数]" }, { "直接填写天数，如 7" }, "7" }, "S_GraySignInSetDay" },
                { UGCGMUI.ItemTypeEnum.TextInput, { { "模拟N天后回来签到 [天数]" }, { "直接填写天数，如 1=明天回来签到（按模拟日期刷新签到状态）" }, "1" }, "S_GraySignInDay" },
            },
            ["金币设置"] = {
                { UGCGMUI.ItemTypeEnum.TextInput, { { "设置金币 [数量]" }, { "覆盖当前玩家 Gold 属性，用于验证金币商城各档位购买" }, "100000" }, "S_GraySetGold" },
            },
        },
    }

    local flatCustomMenu = {} -- 展平后的自定义GM二级页签菜单
    for categoryName, subCategories in pairs(customMenu) do -- 遍历原有一级分类和二级子分类
        for subCategoryName, items in pairs(subCategories) do -- 遍历当前分类下的GM控件列表
            local tabName = categoryName .. " / " .. subCategoryName -- 合并后的二级页签名称
            flatCustomMenu[tabName] = items
        end
    end

    return {
        ["自定义GM"] = flatCustomMenu,
    }
end

return MenuRegistry
