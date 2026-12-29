---@class SignInEventComponent_C:ActorComponent
---@field MainUIPath FSoftClassPath
---@field TestButtonPath FSoftClassPath
---@field ConfigTablePath FSoftObjectPath
---@field ShowTestButton bool
---@field SignInEventData ULuaArrayHelper<FFSignInEventData__pf1599775145>
--Edit Below--

-- PIE.CheckLua 校验阶段 UGCGameSystem.UGCRequire 尚未挂载，顶层直接调用会让本文件校验失败并弹框
if UGCGameSystem and UGCGameSystem.UGCRequire then
    UGCGameSystem.UGCRequire("ExtendResource.SignInEvent.OfficialPackage." .. "Script.SignInEvent.SignInEventManager");
end
-- PIE.CheckLua 校验阶段 UGCGameSystem.UGCRequire 尚未挂载，顶层直接调用会让本文件校验失败并弹框
if UGCGameSystem and UGCGameSystem.UGCRequire then
    UGCGameSystem.UGCRequire("ExtendResource.SignInEvent.OfficialPackage." .. "Script.Common.Common");
end

-- PIE.CheckLua 校验阶段 UGCGameSystem.UGCRequire 尚未挂载，顶层调用会让本文件校验失败并弹框
local Delegate = nil
if UGCGameSystem and UGCGameSystem.UGCRequire then
    Delegate = UGCGameSystem.UGCRequire("common.Delegate");
end
if Delegate == nil then
    -- 校验阶段拿不到真实 Delegate：给最小桩，避免下面顶层的 Delegate.New() 直接崩掉整个文件
    Delegate = { New = function() return {} end };
end
local STExtraGMDelegatesMgr = KismetLibrary.New("/Script/ShadowTrackerExtra.STExtraGMDelegatesMgr");

local SignInEventComponent = 
{
    MainUI = nil;

    LocalEventDatas = {};
    OnConfigDataLoaded = Delegate.New();
    OnUpdateSignInEventDataDelegate = Delegate.New();

    NextRefreshTime = 0;

    VirtualItemManager = nil;
}

function SignInEventComponent:ReceiveBeginPlay()

    local Authority = self:GetOwner():HasAuthority();

    if Authority == true then

        if STExtraGMDelegatesMgr ~= nil then
            self.bLoadData = true;
            STExtraGMDelegatesMgr.GetInstance().OnPlayerPostLoginDelegate:AddInstance(self.RefreshSignInData, self);
        end
        
        self:SetNextHourRefreshTime();
        self.RefreshTimer = Timer.InsertTimer(
            1, 
            function ()
                if self ~= nil then
                    self:HourRefresh(); 
                end
            end,
            true
        );

        self:ReadConfigTable();
    else
        self.InitUIDelegate = ObjectExtend.CreateDelegate(self, self.InitUI, self);
        STExtraBlueprintFunctionLibrary.GetAssetByAssetReferenceAsync(self.MainUIPath, self.InitUIDelegate, false);
        
        Common.LoadObjectWithSoftPathAsync(self.ConfigTablePath, 
            function (Asset)
                if self ~= nil then
                    self:ReadConfigTable();
                end
            end
        );
    end

    SignInEventManager:RegisterComponentClass(GameplayStatics.GetObjectClass(self));
    
    UGCGenericMessageSystem.ListenGlobalMessage(self, UGCGenericMessageSystem.Messages.UGC.GamePart.GamePartLoadedForPlayer, self, self.SetVirtualItemManager);
end

function SignInEventComponent:ReceiveEndPlay()
    
    if self.VirtualItemManager ~= nil then
        if self:GetOwner():HasAuthority() == false then
            self.VirtualItemManager.AddItemResultDelegate:Remove(self.OnAddVirtualItem, self);
        end
    end

    if self.RefreshTimer ~= nil then
        Timer.RemoveTimer(self.RefreshTimer);
        self.RefreshTimer = nil;
    end
end

function SignInEventComponent:CheckEventDurationTime(bRefresh)

    ugcprint("[SignInEventComponent:CheckEventDurationTime] Start check");

    if bRefresh == true then
        ugcprint("[SignInEventComponent:CheckEventDurationTime] Refresh MainUI");
        self:RefreshMainUI(); 
    end

    local CurrentDate = Common.GetCurrentDate();
    local SecToNextMinute = 60 - CurrentDate.sec + 1;
    self.CheckEventDurationTimer = Timer.InsertTimer(SecToNextMinute,
        function ()
            if self ~= nil then
                self:CheckEventDurationTime(true); 
            end
        end,
        false
    );
end

function SignInEventComponent:SetVirtualItemManager()
    
    ugcprint("[SignInEventComponent:SetVirtualItemManager] Start set VirtualItemManager");

    self.VirtualItemManager = UGCBlueprintFunctionLibrary.GetGamePartGlobalActor(UGCGameSystem.GameState, "VirtualItemManager");

    -- if self:GetOwner():HasAuthority() == false then
    --     self.VirtualItemManager.AddItemResultDelegate:Add(self.OnAddVirtualItem, self);
    -- end
end

function SignInEventComponent:RefreshSignInData()
    
    ugcprint("[SignInEventComponent:RefreshSignInData]: Start Refresh");

    local EventData = self:ReadData();
    local CurrentTime = Common.GetCurrentTime();
    local bRefreshed = false;
    local bValueChanged = false;

    -- 月、周、日刷新
    for EventID, Data in pairs(EventData) do  
        local ConfigData = SignInEventManager:GetEventConfigData(EventID);
        if ConfigData.Type ~= ESignInEventType.OneOff and CurrentTime >= Data.NextRefreshTime then
            bValueChanged = bValueChanged or Data.DayNum ~= 0;
            EventData[EventID].DayNum = 0;
            bRefreshed = true;
        end
    
        if CurrentTime >= Data.NextDayTime then
            bValueChanged = bValueChanged or Data.SupplementDayNum ~= 0;
            EventData[EventID].SupplementDayNum = 0;
            bRefreshed = true;
        end
    end

    if bRefreshed == true then
        ugcprint("[SignInEventComponent:RefreshSignInData]: Data Refreshed");
        -- 重置逻辑优化，避免后台过载
        -- self:WriteData(EventData);
        self.CachedEventData = EventData        
        self:SetSignInEventData(EventData);
        
        if bValueChanged == false then
            UnrealNetwork.CallUnrealRPC(self:GetOwner(), self, "RefreshMainUI");
        end
    elseif self.bLoadData == true then
        self:SetSignInEventData(EventData);
        self.bLoadData = false;
    end
end

function SignInEventComponent:InitUI()

    if self.MainUIPath == nil then
        ugcprint("[SignInEventComponent:InitUI] MainUIPath is nil!");
        return;
    end

    local MainUIClass = UE.LoadClass(KismetSystemLibrary.BreakSoftClassPath(self.MainUIPath));
    if MainUIClass == nil then
        ugcprint("[SignInEventComponent:InitUI] MainUIClass is nil!");
        return;
    end

    self.MainUI = UserWidget.NewWidgetObjectBP(self:GetOwner(), MainUIClass);
    self.MainUI:AddToViewport(15000);
    self.MainUI:SetVisibility(ESlateVisibility.Collapsed);

    if self.MainUI.AutoOpen == true then
        self.OnConfigDataLoaded:Add(self.OpenUI, self);
    end

    if self.ShowTestButton == true then
        local ButtonClass = Common.GetClassWithSoftPath(self.TestButtonPath);

        if ButtonClass ~= nil then
            local Button = UserWidget.NewWidgetObjectBP(self:GetOwner(), ButtonClass);
            Button:AddToViewport(10000); 
        end
    end
end

function SignInEventComponent:OpenUI()
    
    if self.MainUI ~= nil then
        pcall(function() require("Script.Common.UI.FullScreenHudGuard").Enter("SignInEvent") end)
        self.MainUI:SetVisibility(ESlateVisibility.SelfHitTestInvisible);
        -- self.MainUI:RefreshContent();
        self.MainUI:Refresh();

        self:CheckEventDurationTime(false);
        self.OnUpdateSignInEventDataDelegate:Add(self.RefreshMainUI, self);

        self.VirtualItemManager.AddItemResultDelegate:Add(self.OnAddVirtualItem, self);
    end
end

function SignInEventComponent:CloseUI()

    if self.MainUI ~= nil then
        pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("SignInEvent") end)
        self.MainUI:SetVisibility(ESlateVisibility.Collapsed);
        
        Timer.RemoveTimer(self.CheckEventDurationTimer);
        self.OnUpdateSignInEventDataDelegate:Remove(self.RefreshMainUI, self);

        self.VirtualItemManager.AddItemResultDelegate:Remove(self.OnAddVirtualItem, self);
    end
end

function SignInEventComponent:RefreshMainUI(bForceOpen)
    if self.MainUI == nil then
        return
    end

    if bForceOpen == true then
        pcall(function() require("Script.Common.UI.FullScreenHudGuard").Enter("SignInEvent") end)
        self.MainUI:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
    end

    if bForceOpen == true or self.MainUI:GetIsVisible() == true then
        self.MainUI:Refresh()
    end
end

function SignInEventComponent:ShowTip(ItemID, Position)
    
    if self.MainUI ~= nil then
        self.MainUI:ShowTip(ItemID, Position);
    end
end

function SignInEventComponent:ShowSupplementPopup(EventID, ItemID, Num)

    if self.MainUI ~= nil then
        self.MainUI:ShowSupplementPopUp(EventID, ItemID, Num);
    end
end

function SignInEventComponent:ShowSupplementTip(Message)
    
    if self.MainUI ~= nil then
        self.MainUI:ShowSupplementTip(Message);
    end
end

function SignInEventComponent:ShowItemGetPopup(ItemID, Num)
    
    if self.MainUI ~= nil then
        self.MainUI:ShowItemGetPopup(ItemID, Num);
    end
end

function SignInEventComponent:SetNextHourRefreshTime()
    
    local CurrentTime = os.date("*t", Common.GetCurrentTime(false));
    self.NextRefreshTime = os.time({year=CurrentTime.year, month=CurrentTime.month, day=CurrentTime.day, hour=CurrentTime.hour});
    self.NextRefreshTime = self.NextRefreshTime + 60 * 60;
end

function SignInEventComponent:HourRefresh()
    
    if self:GetOwner():HasAuthority() == true then
        local CurrentTime = Common.GetCurrentTime(false);
        if CurrentTime >= self.NextRefreshTime then
            self:RefreshSignInData();
            self:SetNextHourRefreshTime();
        end 
    end
end

-- 存档根表归一化：官方档在 PIE 下可能是三层嵌套 {uid={seq={业务键}}} 或两层 {seq={业务键}}，
-- 直接往顶层写业务键会污染结构，导致业务侧读不到 PetData。
-- 逐层下钻：只要「当前层恰好只有一个键、该键是纯数字、其值是 table」就继续下钻一层，最多 3 层。
-- 注意：返回的是 rawPlayerData 内部的引用子表，原地修改后把 rawPlayerData 原样提交即可带上变更。
-- @param rawPlayerData any 存档接口原样返回值
-- @return table|nil 可读写的业务表；非 table 时为 nil
local function ResolveArchiveRoot(rawPlayerData)
    if type(rawPlayerData) ~= "table" then
        return nil
    end
    local current = rawPlayerData -- 当前层
    for depth = 1, 3 do
        -- 已定位到业务根表（含 PetData）就不再下钻，避免把正常档继续往下钻坏
        if current.PetData ~= nil then
            break
        end
        local keyCount = 0 -- 当前层键数量
        local onlyKey = nil -- 当前层唯一的键
        local onlyValue = nil -- 唯一键对应的值
        for key, value in pairs(current) do
            keyCount = keyCount + 1
            onlyKey = key
            onlyValue = value
        end
        if keyCount ~= 1 or type(onlyValue) ~= "table" or not tostring(onlyKey):match("^%d+$") then
            break
        end
        current = onlyValue
    end
    return current
end

function SignInEventComponent:ReadData()
    
    if self:GetOwner():HasAuthority() == false then
        return;
    end

    if self.CachedEventData ~= nil then
        return self.CachedEventData
    end

    local UID = self:GetOwner():GetInt64UID();

    ugcprint(string.format("SignInEventComponent: Begin read UID:%d PlayerData", UID));

    local rawPlayerData = UGCPlayerStateSystem.GetPlayerArchiveData(UID);

    -- 读档失败不再整表覆盖：原逻辑在 nil 时直接 Save {SignInEvent={}}，
    -- 一旦读档接口抖动就会把整档覆盖成只剩签到键，PetData/PlayerAttributes 全部丢失。
    if rawPlayerData == nil then
        ugcprint(string.format("SignInEventComponent:UID:%d PlayerData is nil, skip overwrite, use in-memory default.", UID))
        self.CachedEventData = {}
        return self.CachedEventData
    end

    -- 兼容 PIE 下的嵌套档形态，下钻到真正的业务表再读写
    local PlayerData = ResolveArchiveRoot(rawPlayerData)
    if PlayerData == nil then
        ugcprint(string.format("SignInEventComponent:UID:%d PlayerData is not table, use in-memory default.", UID))
        self.CachedEventData = {}
        return self.CachedEventData
    end

    if PlayerData["SignInEvent"] == nil then
        ugcprint(string.format("SignInEventComponent:UID:%d SignInEvent data is empty, creating new one.", UID))
        
        PlayerData["SignInEvent"] = {};

        -- 提交 Get 的原样返回值：业务表是它的引用子表，修改已生效；
        -- 原样提交可保证存档层级与平台读出的形态完全一致，不额外增删外壳层。
        UGCPlayerStateSystem.SavePlayerArchiveData(UID, rawPlayerData);
    end

    ugcprint(string.format("SignInEventComponent:Read UID:%d PlayerData Success", UID));

    self.CachedEventData = PlayerData["SignInEvent"]

    -- return PlayerData["SignInEvent"];
    return self.CachedEventData
end

function SignInEventComponent:WriteData(Data)
    
    local UID = self:GetOwner():GetInt64UID();
    local rawPlayerData = UGCPlayerStateSystem.GetPlayerArchiveData(UID);

    -- 读档为 nil 或非表时不得直接索引，也不得以单键结构覆盖整档
    local PlayerData = ResolveArchiveRoot(rawPlayerData)
    if PlayerData == nil then
        ugcprint(string.format("SignInEventComponent:UID:%d write skipped, archive unreadable.", UID))
        return
    end

    PlayerData["SignInEvent"] = Data;

    ugcprint(string.format("SignInEventComponent: Begin write UID:%d PlayerData", UID));

    -- 提交 Get 的原样返回值：业务表是它的引用子表，修改已生效，层级形态保持不变
    local bSuccess = UGCPlayerStateSystem.SavePlayerArchiveData(UID, rawPlayerData);
    if bSuccess == true then
        ugcprint(string.format("SignInEventComponent: Write UID:%d PlayerData Success", UID));
        self.CachedEventData = Data
    else
        ugcprint(string.format("SignInEventComponent: Write UID:%d PlayerData Failed", UID));
    end
end

function SignInEventComponent:SetSignInEventData(EventData)
    
    self.SignInEventData:Empty();

    for EventID, Data in pairs(EventData) do
        local EventData = {};
        EventData.EventID = EventID;
        EventData.DayNum = Data.DayNum;
        EventData.SupplementDayNum = Data.SupplementDayNum;
        EventData.NextDayTime = Data.NextDayTime;

        self.SignInEventData:Add(EventData);
    end
end

function SignInEventComponent:GetEventData(EventID)
    
    if self:GetOwner():HasAuthority() == false then   
        if self.LocalEventDatas[EventID] == nil then
            self.LocalEventDatas[EventID] = {};
            self.LocalEventDatas[EventID].DayNum = 0;
            self.LocalEventDatas[EventID].NextDayTime = 0;
            self.LocalEventDatas[EventID].SupplementDayNum = 0;
        end

        return self.LocalEventDatas[EventID];
    else
        local EventData = self:ReadData()[EventID];
        if EventData == nil then
            EventData = {};
            EventData.DayNum = 0;
            EventData.NextDayTime = 0;
            EventData.SupplementDayNum = 0;
        end

        return EventData;
    end
end

function SignInEventComponent:GetEventDayNum(EventID)
    
    if self:GetOwner():HasAuthority() == false then        
        return self.LocalEventDatas[EventID] == nil and 0 or self.LocalEventDatas[EventID].DayNum;
    else
        local EventData = self:ReadData()[EventID];
        return EventData == nil and 0 or EventData.DayNum;
    end
end

function SignInEventComponent:GetEventNextDayTime(EventID)
    
    if self:GetOwner():HasAuthority() == false then        
        return self.LocalEventDatas[EventID] == nil and 0 or self.LocalEventDatas[EventID].NextDayTime;
    else
        local EventData = self:ReadData()[EventID];
        return EventData == nil and 0 or EventData.NextDayTime;
    end
end

function SignInEventComponent:GetEventSupplementDayNum(EventID)
    
    if self:GetOwner():HasAuthority() == false then
        return self.LocalEventDatas[EventID] == nil and 0 or self.LocalEventDatas[EventID].SupplementDayNum;
    else
        local EventData = self:ReadData()[EventID];
        return EventData == nil and 0 or EventData.SupplementDayNum;
    end
end

function SignInEventComponent:OnRep_SignInEventData()
    
    ugcprint("[SignInEventComponent] SignInEventData Replicated!");

    self.LocalEventDatas = {};

    for _, EventData in ipairs(self.SignInEventData) do
        self.LocalEventDatas[EventData.EventID] = {};
        self.LocalEventDatas[EventData.EventID].DayNum = EventData.DayNum;
        self.LocalEventDatas[EventData.EventID].NextDayTime = EventData.NextDayTime;
        self.LocalEventDatas[EventData.EventID].SupplementDayNum = EventData.SupplementDayNum;
    end

    self.OnUpdateSignInEventDataDelegate(self.LocalEventDatas);
end

function SignInEventComponent:GetDailySignInAward(EventID)
    
    UnrealNetwork.CallUnrealRPC(self:GetOwner(), self, "Server_GetDailySignInAward", EventID, self:GetEventData(EventID));
end

function SignInEventComponent:UseSupplement(EventID)
    
    UnrealNetwork.CallUnrealRPC(self:GetOwner(), self, "Server_UseSupplement", EventID, self:GetEventData(EventID));
end

function SignInEventComponent:GetSignInAward(EventID, LocalEventDatas)
    ugcprint("[SignInEventComponent] GetSignInAward");

    if not self:GetOwner():HasAuthority() then
        ugcprint("[SignInEventComponent] GetSignInAward cannot be called on client!")
        return
    end

    local Config = SignInEventManager:GetEventConfigData(EventID);
    if Common.CheckStartEndTime(Config.StartTime, Config.EndTime) == false and Config.EndTime ~= 0 then
        ugcprint("[SignInEventComponent] StartDate or EndDate validation failed!]");
        return;
    end

    local Data = self:ReadData();

    if Data[EventID] ~= nil then
        --校验客户端ds数据一致性
        if Data[EventID].DayNum ~= LocalEventDatas.DayNum
        or Data[EventID].NextDayTime ~= LocalEventDatas.NextDayTime
        or Data[EventID].SupplementDayNum ~= LocalEventDatas.SupplementDayNum then
            ugcprint("[SignInEventComponent:GetSignInAward] LocalEventData does not match with ds EventData")
            return
        end
    else
        Data[EventID] = { DayNum=0, NextDayTime=0, SupplementDayNum = 0, NextRefreshTime = 0};
    end

    --校验是否已到最大累计签到天数
    if Data[EventID].DayNum == #Config.Awards then
        ugcprint("[SignInEventComponent] Reach max DayNum")
        return
    end

    Data[EventID].DayNum = Data[EventID].DayNum + 1;

    if Common.GetCurrentTime() < Data[EventID].NextDayTime then
        Data[EventID].SupplementDayNum = Data[EventID].SupplementDayNum + 1;
    end

    local CurrentDate = Common.GetCurrentDate();
    local NextDayTime = os.time({year=CurrentDate.year, month=CurrentDate.month, day=CurrentDate.day, hour=0}) +  24 * 60 * 60;
    if Config.Type ~= ESignInEventType.OneOff then
        Data[EventID].NextDayTime = NextDayTime
    elseif Data[EventID].DayNum < #Config.Awards then
        --一次性签到未完成时才需要更新NextDayTime
        Data[EventID].NextDayTime = NextDayTime
    else
        Data[EventID].NextDayTime = math.huge
    end

    if Config.Type == ESignInEventType.Monthly then
        local NextMonth = CurrentDate.month % 12 + 1
        local YearIncreasement = NextMonth == 1 and 1 or 0;
        Data[EventID].NextRefreshTime = os.time({year=CurrentDate.year + YearIncreasement, month=NextMonth, day=1, hour=0});
    elseif Config.Type == ESignInEventType.Weekly then
        local WeekDay = CurrentDate.wday - 1;
        WeekDay = WeekDay == 0 and 7 or WeekDay;
        local NextRefreshTime = os.time({year=CurrentDate.year, month=CurrentDate.month, day=CurrentDate.day, hour=0});
        Data[EventID].NextRefreshTime = NextRefreshTime + (8 - WeekDay) * 24 * 60 * 60;
    end

    self:WriteData(Data);
    if Config.Type == ESignInEventType.Monthly and Data[EventID].DayNum == 30 then
        -- 由服务端重新读档核实本次签到已落盘。
        pcall(function() require("Script.Common.Utils.TitleSystem").CheckAchievements(self:GetOwner(),"sign") end)
    end

    -- 同步到客户端
    self:SetSignInEventData(Data);

    local Award = Config.Awards[Data[EventID].DayNum];

    self.VirtualItemManager:AddVirtualItem(self:GetOwner(), Award.ItemID, Award.ItemNum);
end

function SignInEventComponent:Server_GetDailySignInAward(EventID, LocalEventDatas)
    local Data = self:ReadData();
    if Data[EventID] == nil then
        Data[EventID] = { DayNum=0, NextDayTime=0, SupplementDayNum = 0, NextRefreshTime = 0};
    end

    --校验当日是否已经进行签到（使用 Common.GetCurrentTime 以支持 GM 时间偏移）
    if Common.GetCurrentTime(false) < Data[EventID].NextDayTime then
        ugcprint("[SignInEventComponent] Daily award already claimed!")
        return
    end

    self:GetSignInAward(EventID, LocalEventDatas)
end

function SignInEventComponent:Server_UseSupplement(EventID, LocalEventDatas)
    local ConfigData = SignInEventManager:GetEventConfigData(EventID)

    local Data = self:ReadData();
    if Data[EventID] ~= nil then
        --校验客户端ds数据一致性
        if Data[EventID].DayNum ~= LocalEventDatas.DayNum
        or Data[EventID].NextDayTime ~= LocalEventDatas.NextDayTime
        or Data[EventID].SupplementDayNum ~= LocalEventDatas.SupplementDayNum then
            ugcprint("[SignInEventComponent:Server_UseSupplement] LocalEventData does not match with ds EventData")
            return
        end
    else
        Data[EventID] = { DayNum=0, NextDayTime=0, SupplementDayNum = 0, NextRefreshTime = 0};
    end

    if Common.GetCurrentTime() >= Data[EventID].NextDayTime then
        UnrealNetwork.CallUnrealRPC(self:GetOwner(), self, "ShowSupplementTip", "签到已刷新，请重新签到")
        return
    end

    --校验补签天数是否到达上限
    if Data[EventID].SupplementDayNum >= ConfigData.SupplementDay then
        ugcprint("[SignInEventComponent] Reach max daily supplement day num!")
        return
    end

    local SupplementItemNum = self.VirtualItemManager:GetItemNum(ConfigData.SupplementItemID, self:GetOwner());
    if SupplementItemNum >= ConfigData.SupplementItemNum then
        self:Server_RemoveItem(ConfigData.SupplementItemID, ConfigData.SupplementItemNum,
            function (Result)
                if Result.bSucceeded then
                    self:GetSignInAward(EventID, LocalEventDatas); 
                end
            end
        );
    end
end

-- 月度签到奖励表：该表行名是“第一天…第三十天”，pairs 遍历顺序不保证按天，必须按显式天数映射。
local MONTHLY_AWARD_SOFT_PATH = "/pet_paradise/Asset/Data/Table/MonthlyAward.MonthlyAward"

local MONTHLY_DAY_NAMES = {
    "第一天", "第二天", "第三天", "第四天", "第五天", "第六天",
    "第七天", "第八天", "第九天", "第十天", "第十一天", "第十二天",
    "第十三天", "第十四天", "第十五天", "第十六天", "第十七天", "第十八天",
    "第十九天", "第二十天", "第二十一天", "第二十二天", "第二十三天", "第二十四天",
    "第二十五天", "第二十六天", "第二十七天", "第二十八天", "第二十九天", "第三十天",
}

--- 判断奖励表软路径是否为项目月度签到表（仅该表按天序发布）。
--- @param TablePath FSoftObjectPath|string|nil 奖励表软路径
--- @return boolean 是否为月度签到表
local function IsMonthlyAwardTablePath(TablePath)
    if TablePath == nil then
        return false
    end
    if type(TablePath) == "string" then
        return TablePath == MONTHLY_AWARD_SOFT_PATH
    end
    local breakOk, brokenPath = pcall(function()
        return KismetSystemLibrary.BreakSoftObjectPath(TablePath)
    end)
    if not breakOk or type(brokenPath) ~= "string" then
        return false
    end
    return string.gsub(brokenPath, "%s+$", "") == MONTHLY_AWARD_SOFT_PATH
end

--- 按“第一天…第三十天”显式映射构建月度签到奖励；不完整、有重复或越界时拒绝发布。
--- @param Table table|nil 奖励表数据
--- @return table|nil Awards 按天序排列的奖励列表；校验失败返回 nil
function SignInEventComponent:BuildMonthlyAwards(Table)
    if Table == nil then
        ugcprint("[SignInEventComponent:BuildMonthlyAwards] 错误: 月度奖励表为空，拒绝发布")
        return nil
    end

    local rowCount = 0
    for _ in pairs(Table) do
        rowCount = rowCount + 1
    end
    if rowCount ~= #MONTHLY_DAY_NAMES then
        ugcprint("[SignInEventComponent:BuildMonthlyAwards] 错误: 月度奖励行数不完整或越界, RowCount=" .. tostring(rowCount))
        return nil
    end

    local Awards = {}
    for day = 1, #MONTHLY_DAY_NAMES do
        local DayName = MONTHLY_DAY_NAMES[day]
        local Data = Table[DayName]
        if Data == nil then
            ugcprint("[SignInEventComponent:BuildMonthlyAwards] 错误: 缺少天名行, DayName=" .. DayName)
            return nil
        end
        Awards[day] = {
            DayName  = DayName,
            DayIndex = day,
            ItemID   = Data.ItemID,
            ItemNum  = Data.ItemNum,
        }
    end
    return Awards
end

function SignInEventComponent:ReadConfigTable()
    
    if self.ConfigTablePath == nil then
        ugcprint("SignInEventComponent: ConfigTablePath is nil!");
        return;
    end

    local Table = UGCGameSystem.GetTableData(Common.GetDataTablePath(self.ConfigTablePath));

    SignInEventManager.ConfigDatas = {};

    local EventCnt = 0;
    local Cnt = 0;
    if Table then
        for _, Data in pairs(Table) do
        local ConfigData = {};

        ConfigData.EventID           = Data.EventID;
        ConfigData.EventName         = Data.EventName;
        ConfigData.Type              = Data.Type;
        ConfigData.StartTime         = Common.GetTimestampFromDateTime(Data.StartTime);
        ConfigData.EndTime           = Common.GetTimestampFromDateTime(Data.EndTime);
        ConfigData.Desc              = Data.Desc;
        ConfigData.SupplementDay     = Data.SupplementDay;
        ConfigData.SupplementItemID  = Data.SupplementItemID;
        ConfigData.SupplementItemNum = Data.SupplementItemNum;
        ConfigData.Highlight7thDay   = Data.HighLight7thDay;

        -- 每轮捕获本轮奖励表软路径：异步回调与同步读取使用同一个实际引用，不依赖循环变量。
        local AwardTablePath = Data.AwardTablePath;
        Common.LoadObjectWithSoftPathAsync(AwardTablePath,
            function (Asset)
                if self ~= nil then
                    ConfigData.Awards = self:ReadAwardTable(AwardTablePath);
                    Cnt = Cnt + 1;
                    if Cnt == EventCnt then
                        self.OnConfigDataLoaded();
                    end
                end
            end
        )

        SignInEventManager.ConfigDatas[Data.EventID] = ConfigData;
        EventCnt = EventCnt + 1;
    end
    end
end

function SignInEventComponent:ReadAwardTable(TablePath)

    if TablePath == nil then
        ugcprint("SignInEventComponent: AwardTablePath is nil!");
        return nil;
    end

    local Table = UGCGameSystem.GetTableData(Common.GetDataTablePath(TablePath));

    -- 项目月度签到表行名是“第一天…第三十天”，pairs 顺序不可靠，必须按显式天序发布；其余表保持原逻辑。
    if IsMonthlyAwardTablePath(TablePath) then
        return self:BuildMonthlyAwards(Table);
    end

    local AwardDatas = {};
    local Count = 1;
    if Table then
        for DayName, Data in pairs(Table) do
            local Award = {};

            Award.DayName  = DayName;
            Award.DayIndex = Count;
            Award.ItemID   = Data.ItemID;
            Award.ItemNum  = Data.ItemNum;

            table.insert(AwardDatas, Award);
            Count = Count + 1;
        end
    end

    return AwardDatas;
end

function SignInEventComponent:GetAvailableServerRPCs()
    return
        "Server_GetDailySignInAward",
        "Server_ClearData",
        "Server_AddItem",
        "Server_RemoveItem",
        "Server_UseSupplement";
end

function SignInEventComponent:ClearData()
    
    ugcprint("[SignInEventComponent:ClearData] Request clear data");
    UnrealNetwork.CallUnrealRPC(self:GetOwner(), self, "Server_ClearData");
end

function SignInEventComponent:Server_ClearData()
    
    ugcprint("[SignInEventComponent:ClearData] Clear player data");

    local EventData = self:ReadData();

    for EventID, Data in pairs(EventData) do
        EventData[EventID].DayNum = 0;
        EventData[EventID].SupplementDayNum = 0;
        EventData[EventID].NextDayTime = 0;
        EventData[EventID].NextRefreshTime = 0;
    end

    self:WriteData(EventData);
    self:SetSignInEventData(EventData);
end

function SignInEventComponent:AddItem(ItemID, Num)
    
    UnrealNetwork.CallUnrealRPC(self:GetOwner(), self, "Server_AddItem", ItemID, Num);
end

function SignInEventComponent:RemoveItem(ItemID, Num)
    
    UnrealNetwork.CallUnrealRPC(self:GetOwner(), self, "Server_RemoveItem", ItemID, Num);
end

function SignInEventComponent:Server_AddItem(ItemID, Num)
    
    if self.VirtualItemManager == nil then
        return;
    end

    ugcprint(string.format("[SignInEventComponent:Server_AddItem] Add %d %d", ItemID, Num));

    self.VirtualItemManager:AddVirtualItem(self:GetOwner(), ItemID, Num);
end

function SignInEventComponent:Server_RemoveItem(ItemID, Num, Callback)
    
    if self.VirtualItemManager == nil then
        return;
    end

    ugcprint(string.format("[SignInEventComponent:Server_AddItem] Remove %d %d", ItemID, Num));

    self.VirtualItemManager:RemoveItem(self:GetOwner(), ItemID, Num, Callback);
end

function SignInEventComponent:GetItemNum(ItemID)
    
    if self.VirtualItemManager == nil then
        return 0;
    end

    return self.VirtualItemManager:GetItemNum(ItemID);
end

function SignInEventComponent:OnAddVirtualItem(Result)
    
    if Result.bSucceeded == false then
        return;
    end

    if self.MainUI and self.MainUI.SupplementPopUp then
        --避免弱网情况，第二次打开补签弹窗的情况下，第一次补签成功后的重复补签
        self.MainUI.SupplementPopUp:SetVisibility(ESlateVisibility.Collapsed)
    end

    for ItemID, Num in pairs(Result.ItemList) do
        self:ShowItemGetPopup(ItemID, Num);
        return;
    end
end

return SignInEventComponent
