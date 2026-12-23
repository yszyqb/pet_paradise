-- 任务中心：策划 18 的唯一配置。只放目标与原始奖励，禁止套用旧二期道具替代。
-- 18!A6:F15 / 20:24 / 28:36 / 40:46；22!15 碎片、22!32/46 存档和领取。
local Config = {}
Config.DayMax, Config.DayFull, Config.WeekMax = 130, 100, 800
Config.Refresh = {daily="每日 0 点刷新", weekly="每周一 0 点刷新", guide="永久有效，直至领完"}
Config.ItemNames = {
    [8310007]="等级经验卡中", [8310009]="全能营养剂", [8310012]="打工翻倍卡",
    [8310014]="宠物清理卡", [8310015]="打工收益卡", [8310074]="便捷毛刷",
    [8310075]="基础干粮", [8310077]="花束", [8320001]="星辉直升丹",
    [8320003]="时空聚宝令", [8320004]="超级时空聚宝令", [8320007]="定魂锁",
    [8320008]="神话洗练石", [8320009]="转生保级符", [8320010]="万能星魂碎片",
    [8320011]="狂暴聚宝香炉", [8320012]="魅力皇冠", [8320020]="幸运星砂",
    [8320031]="SSR新宠自选箱", [8320033]="SSR自选碎片箱碎片",
    [8320042]="神话洗练碎片", [8320045]="转生晶石",
}
-- 04!A7:E15：旧区 5→6 收益本来就倒挂，按区号判定而不是取金币最大值。
-- 10 区起复用 WorkAreaConfig，不把 GetMaxUnlocked 的旧区兜底当作新手实际进度。
Config.LegacyGold = {250,500,1000,2000,4000,1600,3200,6400,12800}
-- 策划编号对应 UGCBattleItem 的同名实物。碎片 8320033 无实物行，独立记账。
Config.PhysicalIds = {
    [8310007]=8310007,[8310009]=8310009,[8310012]=8310012,[8310014]=8310014,
    [8310015]=8310015,[8310074]=8310072,[8310075]=8310075,[8310077]=8310077,
    [8320001]=8310086,[8320003]=8310088,[8320004]=8310089,[8320007]=8310083,
    [8320008]=8310084,[8320009]=8310085,[8320011]=8310092,[8320012]=8310093,
    [8320031]=8310106,[8320041]=8310111,[8320042]=8310112,[8320045]=8310110,
}
Config.BoxShardId=8320033
local function items(...)
    local t, out = {...}, {}
    for i=1,#t,2 do
        local id = t[i]
        local kind = id == 8320020 and "lucky_sand" or id == 8320010 and "universal_shard" or "item"
        out[#out+1] = {id=id,count=t[i+1],name=Config.ItemNames[id],kind=kind}
    end
    return out
end
local function task(id,name,desc,event,target,activity,goldFactor,rewards,altEvent,altTarget)
    return {id=id,name=name,desc=desc,event=event,target=target,activity=activity,
        goldFactor=goldFactor,gold=0,rewards=rewards,altEvent=altEvent,altTarget=altTarget}
end
Config.Daily = {
    task("D_01","每日登录宠物乐园","登录进入主城","login",1,10,5,items(8310075,2)),
    task("D_02","宠物日常护理","完成喂食/清洁/游乐任意 3 次","care",3,15,8,items(8310074,2)),
    task("D_03","勤劳打工人","累计完成任意打工 15 次","work",15,15,10,items(8310012,1)),
    task("D_04","完美执勤官","累计完成完美打工 8 次","perfectWork",8,15,12,items(8320007,1)),
    task("D_05","礼盒狂欢时刻","攻击惊喜礼盒累计 50 次","giftHit",50,10,8,items(8310077,2)),
    task("D_06","同城好邻居","为其他玩家打工宠物助力 3 次","assist",3,15,10,items(8320020,5)),
    task("D_07","天赋精进","升级任意玩家天赋 1 次","talent",1,10,10,items(8310007,1)),
    task("D_08","词条铸炼师","进行宠物词条洗练 3 次","polish",3,15,15,items(8320007,1)),
    task("D_09","游乐场时光","乘坐摩天轮/木马/跳楼机 1 次","ride",1,10,5,items(8310009,1)),
    task("D_10","幸运星愿","参与轮盘抽奖 1 次（含3元首抽）","spin",1,15,0,items(8320020,10,8320042,2)),
}
local function box(name,threshold,goldFactor,rewards,unit)
    local row = task(threshold,name,unit.."活跃度达到 "..threshold,nil,threshold,0,goldFactor,rewards)
    row.threshold=threshold
    return row
end
Config.DailyBoxes = {
    box("青铜日箱",20,15,items(8310009,1),"每日"),
    box("白银日箱",40,0,items(8320007,1,8310012,1,8320020,5),"每日"),
    box("黄金日箱",60,0,items(8320001,1,8310077,3,8320020,10),"每日"),
    box("铂金日箱",80,0,items(8320003,1,8320007,2,8320020,15),"每日"),
    box("钻石日箱",100,0,items(8320008,1,8320010,3,8320020,20),"每日"),
}
Config.Weekly = {
    task("W_01","周度全勤奖","本周累计登录 5 天","login",5,100,0,items(8320009,1,8320020,30)),
    task("W_02","打工劳模","本周累计打工 150 次","work",150,100,100,items(8320003,1)),
    task("W_03","词条工匠","本周累计洗练词条 30 次","polish",30,100,0,items(8320007,5,8320008,1)),
    task("W_04","突破极限","本周完成转生 1 次或累计升级 50 级","reborn",1,100,0,items(8320001,2,8320045,10),"levelsGained",50),
    task("W_05","社交达人","本周累计助力其他玩家 20 次","assist",20,100,0,items(8320020,40,8320012,1)),
    task("W_06","礼盒终结者","本周累计攻击惊喜礼盒 500 次","giftHit",500,100,0,items(8320011,1)),
    task("W_07","收集爱好者","本周点亮新图鉴 1 次或升星 1 次","dexUnlock",1,100,0,items(8320010,10,8320020,30),"starUp",1),
    task("W_08","幸运收藏家","本周参与轮盘抽奖累计 10 次","spin",10,100,0,items(8320008,2,8320020,50)),
}
Config.WeeklyBoxes = {
    box("周箱 1",200,0,items(8320003,1),"每周"),
    box("周箱 2",400,0,items(8320008,2),"每周"),
    box("周箱 3",600,0,items(8320010,15),"每周"),
    box("周箱 4",800,0,items(8320004,1,8320033,10),"每周"),
}
local function goal(desc,event,target,altEvent,altTarget)
    return {name=desc,desc=desc,event=event,target=target,altEvent=altEvent,altTarget=altTarget}
end
local function stage(index,name,goals,gold,rewards)
    local id = "G_0"..index -- 展示与本地存档键，策划给的是天数，不是 RPC 的外部字符串。
    local labels = {}
    for i,sub in ipairs(goals) do
        sub.id=id.."_"..i
        labels[i]=sub.desc
    end
    return {id=id,day=index,name=name,desc=table.concat(labels,"；"),target=#goals,
        subtasks=goals,activity=0,gold=gold,goldFactor=0,rewards=rewards}
end
Config.Guide = {
    stage(1,"初入乐园",{
        goal("拥有 3 只不同宠物","species",3),goal("任意宠达 20 级","petLevel",20),goal("点亮图鉴 1 级","dexLevel",1)
    },50000,items(8310014,2)),
    stage(2,"天赋启蒙",{
        goal("勤劳努力天赋达 5 级","diligence",5),goal("进入 3 级打工区","enterArea3",1),goal("单次打礼盒≥1000金币","giftGold",1000)
    },200000,items(8310015,1,8320020,20)),
    stage(3,"社交助力",{
        goal("助力同城好友 5 次","cityAssist",5),goal("拥有 6 只宠物","pets",6),goal("任意宠达 50 级","petLevel",50)
    },0,items(8320001,2,8320003,1,8320020,30)),
    stage(4,"词条初探",{
        goal("洗练词条 5 次","polish",5),goal("洗出任意蓝+词条","blueAffix",1),goal("4项基础天赋达 10 级","baseTalentMin",10)
    },500000,items(8320007,5,8320008,1)),
    stage(5,"破茧转生",{
        goal("任意宠达 100 级","petLevel",100),goal("完成第 1 次转生","reborn",1),goal("进入 11 区初级打工区","enterArea11",1)
    },0,items(8320009,2,8320001,2,8320020,40)),
    stage(6,"星魂进阶",{
        goal("任意宠达 2 转","petReborn",2),goal("图鉴积分达 120 分","dexPoints",120),goal("体验升星或开2号词条槽","starUp",1,"slot2",1)
    },0,items(8320010,15,8320008,2,8320003,1)),
    stage(7,"神宠加冕",{
        goal("战力 CP 达 20,000","cp",20000),goal("累计完成 7 日指引任意 15 个子任务","guideDone",15)
    },0,items(8320031,1)),
}
Config.Guide[1].autoCareSeconds=86400 -- 体验 24h，并非周卡或月卡
Config.Guide[7].titleKey="Guide_7D"
Config.Guide[7].titleName="乐园开拓者" -- 20!A19:E19 永久
local groups={daily=Config.Daily, weekly=Config.Weekly, dailyBox=Config.DailyBoxes,
    weeklyBox=Config.WeeklyBoxes, guide=Config.Guide}
for key,group in pairs(groups) do
    for _,row in ipairs(group) do row.category=key end
end
return Config
