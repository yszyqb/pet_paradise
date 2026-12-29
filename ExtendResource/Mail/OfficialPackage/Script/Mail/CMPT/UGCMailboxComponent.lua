---@class UGCMailboxComponent_C:ActorComponent
---@field MailUIPath FSoftClassPath
---@field MailEntryUIPath FSoftClassPath
--Edit Below--

UGCGameSystem.UGCRequire("ExtendResource.Mail.OfficialPackage." .. "Script.Common.Common")

local Delegate = UGCGameSystem.UGCRequire("common.Delegate");

-- ============================================================================
-- 【开发者配置区】物品品质等级配置
-- 配置说明：
--   key   = 物品 ItemID（对应 UGCObject 表中的 ItemID）
--   value = 品质等级（0~6），等级对应的颜色由系统自动转换
--           0=无品质, 1=白色, 2=绿色, 3=蓝色, 4=紫色, 5=橙色, 6=红色
-- 使用方式：开发者直接在此表中添加物品ID和对应品质等级即可
-- 未配置的物品默认品质为 1（白色/最低品质）
-- ============================================================================
local ITEM_QUALITY_CONFIG = {
    -- [物品ID] = 品质等级,
    -- 示例：[101001] = 3 表示物品101001的品质为蓝色
    -- [1001] = 1,   -- 白色品质
    -- [1002] = 3,   -- 蓝色品质
    -- [1003] = 5,   -- 橙色质
    [1001] = 5,
    [1002] = 3,
}

-- ============================================================================
-- 邮件系统总开关（安全封装）
-- PIE 模式下默认强制开启，非 PIE 模式调用后端接口判断是否开启
-- 返回 true = 开启，false = 关闭
-- ============================================================================
local function IsMailSystemEnabled()
    -- PIE 模式默认开启
    if UGCGameSystem.IsUGCPIE and UGCGameSystem.IsUGCPIE() then
        return true
    end
    -- 非 PIE 模式：接口存在则调用，不存在则默认开启
    if UGCMailSystem and UGCMailSystem.IsMailSystemEnabled then
        local ok, result = pcall(UGCMailSystem.IsMailSystemEnabled, UGCMailSystem)
        if ok then
            return result == true
        else
            ugcprint("[UGCMailboxComponent] IsMailSystemEnabled pcall failed, default=true. err=" .. tostring(result))
            return true  -- 异常时默认开启
        end
    end
    return true  -- 接口不存在时默认开启
end

---@class UGCMailboxComponent
local UGCMailboxComponent = {
    -- 当前玩家UID
    current_uid = 0,
    
    -- 本地缓存
    local_mail_list = {},           -- 当前玩家的邮件列表
    unread_count = 0,               -- 未读邮件数量
    unclaimed_count = 0,            -- 未领取邮件数量（已读但未领取附件）
    
    -- 红点状态
    has_new_mail = false,           -- 是否有新邮件
    has_claimable_mail = false,     -- 是否有可领取的邮件
    
    -- UI配置
--

    -- UI引用
    mail_ui_ref = nil,              -- 邮件UI引用
    _mail_ui_creating = false,      -- UI是否正在异步创建中
    
    -- UGCObject 表缓存
    _object_datas = nil,            -- UGCObject 表数据缓存，key 为 ItemID
    
    -- 分批同步缓存
    _batch_cache = nil,             -- 分批接收的邮件缓存
    _batch_total = 0,              -- 总批次数
    _batch_received = 0,           -- 已接收的批次数
    
    -- 委托事件
    OnRedDotChangeDelegate = Delegate.New(),        -- 红点状态变化委托
    OnMailListUpdateDelegate = Delegate.New(),      -- 邮件列表更新委托
    OnClaimResultDelegate = Delegate.New(),         -- 领取结果委托
}
--- 读取 UGCObject 表并缓存
---@return table UGCObject 表数据，key 为 ItemID
function UGCMailboxComponent:GetObjectDatas()
    if self._object_datas then
        return self._object_datas
    end
    
    local Table = UGCGameSystem.GetTableData("Data/Table/UGCObject")
    self._object_datas = {}
    
    if Table then
        for _, Data in pairs(Table) do
            local object_data = {}
            object_data.ItemID   = Data["ItemID"]
            object_data.ItemName = Data["ItemName"]
            object_data.ItemDesc = Data["ItemDesc"]
            object_data.ItemIcon = KismetSystemLibrary.BreakSoftObjectPath(Data["ItemSmallIcon"])
            self._object_datas[object_data.ItemID] = object_data
        end
    end
    
    ugcprint(string.format("[UGCMailboxComponent:GetObjectDatas] 加载 UGCObject 表完成，共 %d 条数据", self:_TableCount(self._object_datas)))
    return self._object_datas
end

--- 获取物品图标路径
---@param item_id number 物品 ID
---@return string|nil 图标资源路径
function UGCMailboxComponent:GetItemIconPath(item_id)
    if not item_id then
        return nil
    end
    local object_datas = self:GetObjectDatas()
    local object_data = object_datas and object_datas[item_id]
    return object_data and object_data.ItemIcon
end

--- 计算表元素数量的辅助函数
---@param t table
---@return number
function UGCMailboxComponent:_TableCount(t)
    local count = 0
    if t then
        for _ in pairs(t) do
            count = count + 1
        end
    end
    return count
end

--- 获取当前服务器时间
---@return number
function UGCMailboxComponent:_GetNow()
    if UGCGameSystem and UGCGameSystem.GetServerTimeSec then
        return UGCGameSystem.GetServerTimeSec()
    end
    return os.time()
end

-- ============================================================================
-- 品质接口（基于配置表，开发者修改文件顶部的 ITEM_QUALITY_CONFIG 即可）
-- ============================================================================

--- 获取物品品质贴图路径
--- 根据 ITEM_QUALITY_CONFIG 配置表查询品质等级，再通过系统接口转为贴图路径
---@param ItemID number 物品 ID
---@return string BackgroundPath 品质背景图路径
---@return string BarPath 品质条图路径
function UGCMailboxComponent:GetItemQualityPath(ItemID)
    local Rank = ITEM_QUALITY_CONFIG[ItemID] or 1
    if Rank > 0 then
        if UGCItemSystem and UGCItemSystem.GetQualityTexturePath then
            BackgroundPath = UGCItemSystem.GetQualityTexturePath(Rank) or ""
        end
        if UGCItemSystem and UGCItemSystem.GetQualityBarTexturePath then
            BarPath = UGCItemSystem.GetQualityBarTexturePath(Rank) or ""
        end
    end
    
    return BackgroundPath, BarPath
end

--- 【静态函数】获取物品品质贴图路径end

--- 【静态函数】获取物品品质贴图路径（供 UIBP 子控件直接调用，不需要组件实例）
--- 使用方式: local UGCMailboxCMPT = UGCGameSystem.UGCRequire("ExtendResource.Mail.OfficialPackage." .. "Script.Mail.CMPT.UGCMailboxComponent")
---           local bgPath, barPath = UGCMailboxCMPT.S_GetItemQualityPath(ItemID)
---@param ItemID number 物品 ID
---@return string BackgroundPath 品质背景图路径
---@return string BarPath 品质条图路径
function UGCMailboxComponent.S_GetItemQualityPath(ItemID)
    local BackgroundPath = ""
    local BarPath = ""
    
    local Rank = ITEM_QUALITY_CONFIG[ItemID] or 1
    if Rank > 0 then
        if UGCItemSystem and UGCItemSystem.GetQualityTexturePath then
            BackgroundPath = UGCItemSystem.GetQualityTexturePath(Rank) or ""
        end
        if UGCItemSystem and UGCItemSystem.GetQualityBarTexturePath then
            BarPath = UGCItemSystem.GetQualityBarTexturePath(Rank) or ""
        end
    end
    
    return BackgroundPath, BarPath
end

-- ============================================================================
-- 生命周期
-- ============================================================================

function UGCMailboxComponent:ReceiveBeginPlay()
    UGCMailboxComponent.SuperClass.ReceiveBeginPlay(self)
    
    local PlayerController = self:GetOwner()
    local bIsServer = PlayerController:HasAuthority()

    ugcprint(string.format("[UGCMailboxComponent:ReceiveBeginPlay] bIsServer=%s", tostring(bIsServer)))

    if bIsServer then
        -- 服务端实例：初始化服务端，等待后端推送邮件
        ugcprint("[UGCMailboxComponent:ReceiveBeginPlay] 服务端实例，InitServer")
        self:InitServer()
    else
        -- 客户端实例：初始化客户端，等待服务端通过 RPC 同步邮件数据
        self:InitClient()
    end
end

function UGCMailboxComponent:ReceiveEndPlay()
    UGCMailboxComponent.SuperClass.ReceiveEndPlay(self)
    
    -- 清理全局实例引用
    if UGCMailboxComponent._ClientInstance == self then
        UGCMailboxComponent._ClientInstance = nil
    end
    
    self:Cleanup()
end

-- ============================================================================
-- 初始化与清理
-- ============================================================================

--- 服务器端初始化
function UGCMailboxComponent:InitServer()
    -- 检查是否已绑定，防止 ReceiveBeginPlay 多次触发导致委托累积
    if self._bindings_done then
        ugcprint(string.format("[0622AAA] UGCMailboxComponent:InitServer skipped (already done), self=%s", tostring(self)))
        return
    end

    -- 检查邮件系统总开关（PIE 模式默认开启，非 PIE 通过后端接口判断）
    if not IsMailSystemEnabled() then
        ugcprint("[UGCMailboxComponent:InitServer] 邮件系统已关闭，跳过初始化")
        return
    end

    -- 订阅邮件系统的所有委托（先 Remove 再 Add，防止重复绑定）
    if UGCMailSystem then
        if UGCMailSystem.MailListUpdateDelegate then
            UGCMailSystem.MailListUpdateDelegate:Remove(self.OnMailListUpdate, self)
            local bound = UGCMailSystem.MailListUpdateDelegate:Add(self.OnMailListUpdate, self)
            ugcprint(string.format("[0622AAA] UGCMailboxComponent:InitServer MailListUpdateDelegate bound=%s, self=%s", tostring(bound), tostring(self)))
        end
        if UGCMailSystem.ClaimMailsResultDelegate then
            UGCMailSystem.ClaimMailsResultDelegate:Remove(self.OnClaimResult, self)
            local bound = UGCMailSystem.ClaimMailsResultDelegate:Add(self.OnClaimResult, self)
            ugcprint(string.format("[0622AAA] UGCMailboxComponent:InitServer ClaimMailsResultDelegate bound=%s, self=%s", tostring(bound), tostring(self)))
        end
        if UGCMailSystem.ReadMailsResultDelegate then
            UGCMailSystem.ReadMailsResultDelegate:Remove(self.OnReadResult, self)
            local bound = UGCMailSystem.ReadMailsResultDelegate:Add(self.OnReadResult, self)
            ugcprint(string.format("[0622AAA] UGCMailboxComponent:InitServer ReadMailsResultDelegate bound=%s, self=%s", tostring(bound), tostring(self)))
        end
        if UGCMailSystem.DeleteReadMailsResultDelegate then
            UGCMailSystem.DeleteReadMailsResultDelegate:Remove(self.OnDeleteResult, self)
            local bound = UGCMailSystem.DeleteReadMailsResultDelegate:Add(self.OnDeleteResult, self)
            ugcprint(string.format("[0622AAA] UGCMailboxComponent:InitServer DeleteReadMailsResultDelegate bound=%s, self=%s", tostring(bound), tostring(self)))
        end
    end

    -- 标记已绑定
    self._bindings_done = true

    if UGCGenericMessageSystem then
        UGCGenericMessageSystem.ListenGlobalMessage(self,
            UGCGenericMessageSystem.Messages.UGC.Player.PlayerEnter, nil,
            function(PlayerKey)
                local PlayerController = self:GetOwner()
                local uid = UGCGameSystem.GetUIDByPlayerController(PlayerController)
                ugcprint(string.format("[UGCMailboxComponent:OnPlayerEnter] PlayerKey=%s, uid=%s", tostring(PlayerKey), tostring(uid)))

                if uid and uid ~= 0 then
                    self.current_uid = uid
                    
                    local bIsPIE = UGCGameSystem.IsUGCPIE and UGCGameSystem.IsUGCPIE()
                    ugcprint(string.format("[UGCMailboxComponent:OnPlayerEnter] UID set to %s, now refreshing mail list, bIsPIE=%s", tostring(uid), tostring(bIsPIE)))

                    -- PIE 模式下发送 15 封测试邮件（物品 ID 在 1001~1004 之间轮换，便于验证附件图标是否各自正确）
                    if bIsPIE and UGCMailSystem and UGCMailSystem.PIESendMail then
                        local TEST_ITEM_IDS = { 1001, 1002, 1003, 1004 }
                        local TEST_MAIL_COUNT = 15
                        for i = 1, TEST_MAIL_COUNT do
                            local itemID = TEST_ITEM_IDS[((i - 1) % #TEST_ITEM_IDS) + 1]
                            UGCMailSystem.PIESendMail(
                                uid,
                                "测试邮件_" .. tostring(i),
                                "这是第 " .. tostring(i) .. " 封测试邮件内容",
                                os.time() + 86400 * 7,  -- 7 天后过期
                                { [itemID] = i }  -- 物品 ID 在 1001~1004 之间轮换，数量递增
                            )
                            ugcprint(string.format("[UGCMailboxComponent:OnPlayerEnter] PIE Sent test mail %d/%d to UID=%s, ItemID=%d, Count=%d", i, TEST_MAIL_COUNT, tostring(uid), itemID, i))
                        end
                    end

                    self:RefreshMailList()
                else
                    ugcprint("[UGCMailboxComponent:OnPlayerEnter] WARNING: GetUIDByPlayerController returned invalid uid")
                end
            end
        )
        ugcprint("[UGCMailboxComponent:InitServer] registered PlayerEnter GMP listener")
    else
        ugcprint("[UGCMailboxComponent:InitServer] WARNING: UGCGenericMessageSystem not available")
    end
end

--- 客户端初始化
function UGCMailboxComponent:InitClient()
    -- 设置全局实例，供GM面板等外部代码访问
    UGCMailboxComponent._ClientInstance = self
    ugcprint("[UGCMailboxComponent:InitClient] 设置 _ClientInstance")
    
    -- 【快捷按钮】创建邮箱快捷访问按钮（绕过GM面板）
    self:_CreateQuickAccessButton()
    
    -- 检查是否已经通过 RPC 收到了数据（
    if self.local_mail_list and #self.local_mail_list > 0 then
        ugcprint(string.format("[UGCMailboxComponent:InitClient] 已有 RPC 数据 %d 封，广播给 UI", #self.local_mail_list))
        self:CalculateMailStats()
        self:UpdateRedDotState()
        self.OnMailListUpdateDelegate:Broadcast(self:GetSortedMailList())
    else
        ugcprint("[UGCMailboxComponent:InitClient] 暂无数据，等待服务端通过 RPC 同步邮件数据")
    end
end

--- 【快捷按钮】创建邮箱快捷访问按钮
function UGCMailboxComponent:_CreateQuickAccessButton()
    -- 只在客户端执行
    local bIsClient = not self:GetOwner():HasAuthority()
    if not bIsClient then
        return
    end
    
    -- 如果已存在，先销毁
    if self._quick_access_button and UE.IsValid(self._quick_access_button) then
        self._quick_access_button:RemoveFromParent()
        self._quick_access_button = nil
    end
    
    -- 读取蓝图上的 MailEntryUIPath（FSoftClassPath）
    local EntryUIPath = self.MailEntryUIPath
    local resolvedPath = ""
    if type(EntryUIPath) == "string" then
        resolvedPath = EntryUIPath
    elseif EntryUIPath ~= nil then
        local okName, assetPathName = pcall(function()
            return EntryUIPath.AssetPathName
        end)
        if okName and assetPathName ~= nil then
            resolvedPath = tostring(assetPathName)
        else
            local okPath, assetPath = pcall(function()
                return EntryUIPath.AssetPath
            end)
            if okPath and assetPath ~= nil then
                resolvedPath = tostring(assetPath)
            else
                resolvedPath = tostring(EntryUIPath)
            end
        end
    end
    resolvedPath = resolvedPath:match("^%s*(.-)%s*$") or ""
    if resolvedPath == "" or resolvedPath == "None" then
        ugcprint("[UGCMailboxComponent:_CreateQuickAccessButton] WARNING: MailEntryUIPath is nil or empty")
        return
    end
    
    -- 异步加载并创建UI
    UGCWidgetManagerSystem.CreateWidgetAsync(EntryUIPath, function(Widget)
        if not Widget then
            ugcprint("[UGCMailboxComponent:_CreateQuickAccessButton] ERROR: 无法创建快捷按钮UI")
            return
        end
        
        ugcprint("[UGCMailboxComponent:_CreateQuickAccessButton] 快捷按钮UI创建成功")
        self._quick_access_button = Widget
        
        -- 添加到视口（使用低ZOrder，不遮挡其他UI）
        UGCWidgetManagerSystem.AddToSlot(Widget, "UI.UISlot.MainUISlot_High", 5)
        Widget:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
    end)
end

--- 清理资源
function UGCMailboxComponent:Cleanup()
    
    -- ListenGlobalMessage 使用匿名回调，组件销毁时引擎会自动清理

    -- 取消订阅委托
    if UGCMailSystem then
        if UGCMailSystem.MailListUpdateDelegate then
            UGCMailSystem.MailListUpdateDelegate:Remove(self.OnMailListUpdate, self)
            ugcprint(string.format("[0622AAA] UGCMailboxComponent:Cleanup MailListUpdateDelegate removed, self=%s", tostring(self)))
        end
        if UGCMailSystem.ClaimMailsResultDelegate then
            UGCMailSystem.ClaimMailsResultDelegate:Remove(self.OnClaimResult, self)
            ugcprint(string.format("[0622AAA] UGCMailboxComponent:Cleanup ClaimMailsResultDelegate removed, self=%s", tostring(self)))
        end
        if UGCMailSystem.ReadMailsResultDelegate then
            UGCMailSystem.ReadMailsResultDelegate:Remove(self.OnReadResult, self)
            ugcprint(string.format("[0622AAA] UGCMailboxComponent:Cleanup ReadMailsResultDelegate removed, self=%s", tostring(self)))
        end
        if UGCMailSystem.DeleteReadMailsResultDelegate then
            UGCMailSystem.DeleteReadMailsResultDelegate:Remove(self.OnDeleteResult, self)
            ugcprint(string.format("[0622AAA] UGCMailboxComponent:Cleanup DeleteReadMailsResultDelegate removed, self=%s", tostring(self)))
        end
    end
    
    self.mail_ui_ref = nil
    self._mail_ui_creating = false
    self.local_mail_list = {}
end

--- 异步创建UI完成后回调
---@param Widget UObject
---@deprecated 已废弃，UI 创建逻辑直接内联在 OpenMailUI 中

--- 确保邮件UI已创建（内部辅助函数）
---@deprecated 已废弃，OpenMailUI 改为懒加载，不再需要预加载入口

-- ============================================================================
-- 数据管理
-- ============================================================================

--- 刷新邮件列表
--- 从后端拉取最新邮件数据并同步到客户端
function UGCMailboxComponent:RefreshMailList()
    -- 检查邮件系统总开关（PIE 模式默认开启，非 PIE 通过后端接口判断）
    if not IsMailSystemEnabled() then
        ugcprint("[UGCMailboxComponent:RefreshMailList] 邮件系统已关闭，跳过刷新")
        return
    end

    if not self.current_uid or self.current_uid == 0 then
        ugcprint("[UGCMailboxComponent:RefreshMailList] WARNING: uid is invalid, skip refresh")
        return
    end
    
    local bIsPIE = UGCGameSystem.IsUGCPIE and UGCGameSystem.IsUGCPIE()
    
    if UGCMailSystem and UGCMailSystem.GetMailList then
        local mail_list = UGCMailSystem.GetMailList(self.current_uid)
        ugcprint(string.format("[UGCMailboxComponent:RefreshMailList] uid=%s, GetMailList returned count=%s, bIsPIE=%s",
            tostring(self.current_uid), tostring(mail_list and #mail_list or "nil"), tostring(bIsPIE)))
        if mail_list and bIsPIE then
            for i, mail in ipairs(mail_list) do
                local fields = {}
                for k, v in pairs(mail) do
                    local vStr = tostring(v)
                    if type(v) == "string" and #v > 30 then
                        vStr = string.sub(v, 1, 30) .. "..."
                    end
                    table.insert(fields, string.format("%s=%s(%s)", tostring(k), vStr, type(v)))
                end
                ugcprint(string.format("[RefreshMailList] 邮件[%d] 字段: %s", i, table.concat(fields, ", ")))
            end
        end
        self:UpdateLocalCache(mail_list)
    else
        ugcprint("[UGCMailboxComponent:RefreshMailList] WARNING: UGCMailSystem.GetMailList 不可用")
    end
    
    -- 分帧同步邮件到客户端，避免一次性发送大量数据导致网络超限
    ugcprint(string.format("[UGCMailboxComponent:RefreshMailList] 开始分帧同步 %d 封邮件到客户端", #self.local_mail_list))
    self:SyncFullListInBatches()
end

--- 过滤已过期的邮件（公共方法，服务端/客户端均可调用）
--- ExpireTime > 0 且已超过当前时间的邮件将被自动移除
---@param raw_list UGCMailInfo[] 原始邮件列表
---@return UGCMailInfo[] filtered_list 过滤后的邮件列表
function UGCMailboxComponent:_FilterExpiredMails(raw_list)
    local filtered_list = {}
    local expired_count = 0
    local current_time = self:_GetNow()
    for _, mail in ipairs(raw_list) do
        if mail.ExpireTime and mail.ExpireTime > 0 and current_time > mail.ExpireTime then
            expired_count = expired_count + 1
            ugcprint(string.format("[UGCMailboxComponent:_FilterExpiredMails] 自动移除已过期邮件: ID=%s, Title=%s, ExpireTime=%s",
                tostring(mail.ID), tostring(mail.Title), tostring(mail.ExpireTime)))
        else
            table.insert(filtered_list, mail)
        end
    end
    
    if expired_count > 0 then
        ugcprint(string.format("[UGCMailboxComponent:_FilterExpiredMails] 共过滤 %d 封已过期邮件（过滤前 %d 封）",
            expired_count, #raw_list))
    end
    
    return filtered_list
end

--- 更新本地缓存
---@param mail_list UGCMailInfo[]
function UGCMailboxComponent:UpdateLocalCache(mail_list)
    local raw_list = mail_list or {}

    -- 【排查日志】统计重建前"已领取"状态（复现横跳问题后可移除）
    local old_claimed, old_claimed_ids = 0, {}
    for _, m in ipairs(self.local_mail_list or {}) do
        if m.Status == EUGCMailStatus.Claimed then
            old_claimed = old_claimed + 1
            table.insert(old_claimed_ids, tostring(m.ID))
        end
    end

    -- 过滤已过期的邮件
    local filtered_list = self:_FilterExpiredMails(raw_list)
    
    -- 限制邮件数量上限（最多100封）
    local MAX_MAIL_COUNT = 100
    if #filtered_list > MAX_MAIL_COUNT then
        ugcprint(string.format("[UGCMailboxComponent:UpdateLocalCache] 邮件数量超限：%d > %d，删除最早的邮件", 
            #filtered_list, MAX_MAIL_COUNT))
        
        -- 按 SendTime 排序（从小到大，最早的在前面）
        table.sort(filtered_list, function(a, b)
            return (a.SendTime or 0) < (b.SendTime or 0)
        end)
        
        -- 删除最早的邮件，直到数量 <= 100
        local removed_count = 0
        while #filtered_list > MAX_MAIL_COUNT do
            local removed_mail = table.remove(filtered_list, 1)  -- 删除最早的
            removed_count = removed_count + 1
            ugcprint(string.format("[UGCMailboxComponent:UpdateLocalCache] 删除最早邮件(%d): ID=%s, Title=%s, SendTime=%s", 
                removed_count, tostring(removed_mail.ID), tostring(removed_mail.Title), tostring(removed_mail.SendTime)))
        end
        
        ugcprint(string.format("[UGCMailboxComponent:UpdateLocalCache] 共删除 %d 封最早邮件，剩余 %d 封", 
            removed_count, #filtered_list))
    end
    
    self.local_mail_list = filtered_list

    -- 【排查日志】重建后对比"已领取"数量，不一致说明内核数据/覆盖逻辑有缺失（复现问题后可移除）
    local new_claimed, new_claimed_ids = 0, {}
    for _, m in ipairs(self.local_mail_list) do
        if m.Status == EUGCMailStatus.Claimed then
            new_claimed = new_claimed + 1
            table.insert(new_claimed_ids, tostring(m.ID))
        end
    end
    if old_claimed ~= new_claimed then
        ugcprint(string.format("[MailClaimDebug] UpdateLocalCache 重建前后Claimed不一致: 前=%d[%s] 后=%d[%s]",
            old_claimed, table.concat(old_claimed_ids, ","),
            new_claimed, table.concat(new_claimed_ids, ",")))
    end

    ugcprint(string.format("[UGCMailboxComponent:UpdateLocalCache] 缓存更新，共 %d 封邮件（原始 %d 封），注意：此处不广播委托！",
        #self.local_mail_list, #raw_list))
    
    -- 计算统计数据
    self:CalculateMailStats()
    
    -- 检查红点状态
    self:UpdateRedDotState()
end

--- 计算邮件统计
function UGCMailboxComponent:CalculateMailStats()
    self.unread_count = 0
    self.unclaimed_count = 0
    
    for _, mail in ipairs(self.local_mail_list) do
        if mail.Status == EUGCMailStatus.Unread then
            self.unread_count = self.unread_count + 1
        elseif mail.Status == EUGCMailStatus.Read then
            -- 已读但有附件未领取
            if mail.Attachments and next(mail.Attachments) then
                self.unclaimed_count = self.unclaimed_count + 1
            end
        end
    end
end

-- ============================================================================
-- 红点提醒系统
-- ============================================================================

--- 更新红点状态
function UGCMailboxComponent:UpdateRedDotState()
    local old_has_new_mail = self.has_new_mail
    local old_has_claimable = self.has_claimable_mail
    
    -- 有未读邮件或有可领取的附件
    self.has_new_mail = (self.unread_count > 0)
    self.has_claimable_mail = (self.unclaimed_count > 0)
    
    -- 状态变化时通知UI
    if old_has_new_mail ~= self.has_new_mail or old_has_claimable ~= self.has_claimable_mail then
        self:NotifyUIRedDotChange()
    end
end

--- 通知UI红点变化
function UGCMailboxComponent:NotifyUIRedDotChange()
    local show_red_dot = self.has_new_mail or self.has_claimable_mail
    
    
    -- 触发委托通知
    self.OnRedDotChangeDelegate:Broadcast(show_red_dot, self.unread_count, self.unclaimed_count)
end

--- 获取红点状态（供UI查询）
---@return boolean
function UGCMailboxComponent:HasRedDot()
    return self.has_new_mail or self.has_claimable_mail
end

--- 获取未读邮件数量
---@return number
function UGCMailboxComponent:GetUnreadCount()
    return self.unread_count
end

--- 获取未领取邮件数量
---@return number
function UGCMailboxComponent:GetUnclaimedCount()
    return self.unclaimed_count
end

-- ============================================================================
-- UI交互接口
-- ============================================================================

--- 打开邮件UI
function UGCMailboxComponent:OpenMailUI()
    -- 检查邮件系统总开关（PIE 模式默认开启，非 PIE 通过后端接口判断）
    if not IsMailSystemEnabled() then
        self:ShowTip("邮件系统已关闭")
        return
    end

    -- 已有实例：检查是否还在视口中
    if self.mail_ui_ref and UE.IsValid(self.mail_ui_ref) then
        -- 检查是否已被RemoveFromParent（GetParent为nil说明不在视口中）
        if self.mail_ui_ref:GetParent() == nil then
            -- UI已移除但引用还在，重新添加到视口
            ugcprint("[UGCMailboxComponent:OpenMailUI] UI实例存在但未在视口中，重新添加")
            UGCWidgetManagerSystem.AddToSlot(self.mail_ui_ref, "UI.UISlot.MainUISlot_High", 10)
        end
        
        ugcprint("[UGCMailboxComponent:OpenMailUI] UI已存在，直接显示")
        local sorted_list = self:GetSortedMailList()
        if self.mail_ui_ref.UpdateMailList then
            self.mail_ui_ref:UpdateMailList(sorted_list)
        end
        pcall(function() require("Script.Common.UI.FullScreenHudGuard").Enter("Mail_BP", self.mail_ui_ref) end)
        self.mail_ui_ref:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
        if self.mail_ui_ref.ShowUI then
            self.mail_ui_ref:ShowUI()
        end
        return
    end

    -- 实例无效，清理引用
    if self.mail_ui_ref ~= nil then
        ugcprint("[UGCMailboxComponent:OpenMailUI] UI引用已失效，清理后重新创建")
        self.mail_ui_ref = nil
    end

    -- 防止重复创建
    if self._mail_ui_creating then
        ugcprint("[UGCMailboxComponent:OpenMailUI] UI正在创建中，忽略重复点击")
        return
    end

    ugcprint("[UGCMailboxComponent:OpenMailUI] 异步创建邮箱UI")
    self._mail_ui_creating = true

    -- 使用蓝图上的 MailUIPath（FSoftClassPath）
    local MailUIPath = self.MailUIPath
    if not MailUIPath or MailUIPath == "" then
        ugcprint("[UGCMailboxComponent:OpenMailUI] ERROR: MailUIPath is nil or empty, please set it in blueprint")
        self._mail_ui_creating = false
        return
    end

    -- 直接使用 MailUIPath（CreateWidgetAsync 内部会处理 FSoftClassPath）
    UGCWidgetManagerSystem.CreateWidgetAsync(MailUIPath, function(Widget)
        self._mail_ui_creating = false

        if not Widget then
            ugcprint("[UGCMailboxComponent:OpenMailUI] 错误：无法创建邮箱UI实例")
            return
        end

        ugcprint("[UGCMailboxComponent:OpenMailUI] 邮箱UI创建成功，添加到视口")
        self.mail_ui_ref = Widget
        
        -- 主动设置 Mail_BP 的 MailboxComponent 引用，确保关闭时能通知 Component
        if Widget.SetMailboxComponent then
            Widget:SetMailboxComponent(self)
        else
            -- 直接设置字段（Mail_BP 中使用的字段名是 MailboxComponent）
            Widget.MailboxComponent = self
        end
        
        UGCWidgetManagerSystem.AddToSlot(Widget, "UI.UISlot.MainUISlot_High", 10)

        local sorted_list = self:GetSortedMailList()
        if Widget.UpdateMailList then
            Widget:UpdateMailList(sorted_list)
        end
        Widget:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
        if Widget.ShowUI then
            Widget:ShowUI()
        end

        ugcprint("[UGCMailboxComponent:OpenMailUI] 邮箱UI已打开")
    end)
end

--- 关闭邮件UI
--- 使用 SetVisibility(Collapsed) 复用 Widget，避免 WidgetTree 增长
--- 关闭时主动清理委托和列表，防止 Visual 泄漏
function UGCMailboxComponent:CloseMailUI()
    pcall(function() require("Script.Common.UI.FullScreenHudGuard").Exit("Mail_BP") end)
    if self.mail_ui_ref and UE.IsValid(self.mail_ui_ref) then
        -- 隐藏 Widget（复用，不销毁），避免 WidgetTree 增长
        self.mail_ui_ref:SetVisibility(ESlateVisibility.Collapsed)
        ugcprint(string.format("[0622AAA] UGCMailboxComponent:CloseMailUI done, visibility set to Collapsed, self=%s", tostring(self)))
    else
        ugcprint(string.format("[0622AAA] UGCMailboxComponent:CloseMailUI mail_ui_ref already nil, self=%s", tostring(self)))
    end
end

--- 切换邮件UI显示/隐藏
function UGCMailboxComponent:ToggleMailUI()
    if self.mail_ui_ref and UE.IsValid(self.mail_ui_ref) and self.mail_ui_ref:IsVisible() then
        self:CloseMailUI()
    else
        self:OpenMailUI()
    end
end

--- 获取排序后的邮件列表
--- 此方法会做一次过期兜底过滤：邮件可能在缓存中停留期间过期
---@return UGCMailInfo[]
function UGCMailboxComponent:GetSortedMailList()
    local current_time = self:_GetNow()
    local list = {}
    local removed = false
    
    -- 兜底过滤：移除在缓存停留期间过期的邮件
    for i = #self.local_mail_list, 1, -1 do
        local mail = self.local_mail_list[i]
        if mail.ExpireTime and mail.ExpireTime > 0 and current_time > mail.ExpireTime then
            ugcprint(string.format("[UGCMailboxComponent:GetSortedMailList] 兜底移除已过期邮件: ID=%s, Title=%s",
                tostring(mail.ID), tostring(mail.Title)))
            table.remove(self.local_mail_list, i)
            removed = true
        end
    end
    
    -- 如果有移除，重新计算统计和红点
    if removed then
        self:CalculateMailStats()
        self:UpdateRedDotState()
    end
    
    for _, mail in ipairs(self.local_mail_list) do
        table.insert(list, mail)
    end
    
    -- 排序规则：未读 > 已读未领 > 已领取，时间倒序；同时间按 ID 倒序（次级键，保证顺序稳定）
    table.sort(list, function(a, b)
        if a.Status ~= b.Status then
            return a.Status < b.Status
        end
        if (a.SendTime or 0) ~= (b.SendTime or 0) then
            return (a.SendTime or 0) > (b.SendTime or 0)
        end
        return (a.ID or 0) > (b.ID or 0)
    end)
    
    return list
end

--- 获取单个邮件详情
---@param mail_id number
---@return UGCMailInfo|nil
function UGCMailboxComponent:GetMailDetail(mail_id)
    if UGCMailSystem and UGCMailSystem.GetMailInfo then
        return UGCMailSystem.GetMailInfo(self.current_uid, mail_id)
    end
    return nil
end

--- 获取邮件列表
---@return UGCMailInfo[]
function UGCMailboxComponent:GetMailList()
    return self.local_mail_list
end

-- ============================================================================
-- 邮件操作封装
-- ============================================================================

--- 读取邮件（单个）
---@param mail_id number
function UGCMailboxComponent:ReadMail(mail_id)
    local PlayerController = self:GetOwner()
    local isServer = PlayerController:HasAuthority()

    if not isServer then
        -- 客户端：通过 Server RPC 通知服务端
        UnrealNetwork.CallUnrealRPC(PlayerController, self, "Server_ReadMail", mail_id)
    else
        if UGCMailSystem and UGCMailSystem.ReadMail then
            UGCMailSystem.ReadMail(self.current_uid, {mail_id})
        else
        end
    end
end

--- 批量读取所有未读邮件
function UGCMailboxComponent:ReadAllMails()
    local PlayerController = self:GetOwner()
    local isServer = PlayerController:HasAuthority()


    if not isServer then
        -- 客户端：通过 Server RPC 通知服务端
        UnrealNetwork.CallUnrealRPC(PlayerController, self, "Server_ReadAllMails")
    else

        if UGCMailSystem and UGCMailSystem.ReadMail then
            -- 收集所有未读邮件ID
            local unread_ids = {}
            if self.local_mail_list then
                for _, mail in ipairs(self.local_mail_list) do
                    if mail and mail.Status == EUGCMailStatus.Unread then
                        table.insert(unread_ids, mail.ID)
                    end
                end
            end
            
            if #unread_ids > 0 then
                UGCMailSystem.ReadMail(self.current_uid, unread_ids)
            else
            end
        else
        end
    end
end

--- 领取邮件附件（单个）
---@param mail_id number
function UGCMailboxComponent:ClaimMail(mail_id)
    -- 客户端调用时，通过 Server RPC 转发到服务端执行
    local PlayerController = self:GetOwner()
    if not PlayerController:HasAuthority() then
        ugcprint(string.format("[UGCMailboxComponent:ClaimMail] 客户端转发 Server RPC, mail_id=%s", tostring(mail_id)))
        UnrealNetwork.CallUnrealRPC(PlayerController, self, "Server_ClaimMail", mail_id)
        return
    end

    if UGCMailSystem and UGCMailSystem.ClaimMailAward then
        ugcprint(string.format("[UGCMailboxComponent:ClaimMail] 调用内核API, uid=%s, mail_id=%s", 
            tostring(self.current_uid), tostring(mail_id)))
        UGCMailSystem.ClaimMailAward(self.current_uid, {mail_id})
    else
        ugcprint("[UGCMailboxComponent:ClaimMail] UGCMailSystem.ClaimMailAward 不可用")
    end
end

--- 一键领取所有附件
function UGCMailboxComponent:ClaimAllAttachments()
    -- 客户端调用时，通过 Server RPC 转发到服务端执行
    local PlayerController = self:GetOwner()
    if not PlayerController:HasAuthority() then
        ugcprint("[UGCMailboxComponent:ClaimAllAttachments] 客户端转发 Server RPC")
        UnrealNetwork.CallUnrealRPC(PlayerController, self, "Server_ClaimAllAttachments")
        return
    end

    if not IsMailSystemEnabled() then
        ugcprint("[UGCMailboxComponent:ClaimAllAttachments] 邮件系统已关闭，跳过")
        return
    end

    local claimable_ids = self:GetClaimableMailIDs()
    if #claimable_ids == 0 then
        ugcprint("[UGCMailboxComponent:ClaimAllAttachments] 没有可领取的邮件")
        return
    end

    if UGCMailSystem and UGCMailSystem.ClaimMailAward then
        ugcprint(string.format("[UGCMailboxComponent:ClaimAllAttachments] 调用内核API, uid=%s, count=%d", 
            tostring(self.current_uid), #claimable_ids))
        UGCMailSystem.ClaimMailAward(self.current_uid, claimable_ids)
    else
        ugcprint("[UGCMailboxComponent:ClaimAllAttachments] UGCMailSystem.ClaimMailAward 不可用")
    end
end

--- 删除已读邮件（单个）
---@param mail_id number
function UGCMailboxComponent:DeleteReadMail(mail_id)
    -- 客户端调用时，通过 Server RPC 转发到服务端执行
    local PlayerController = self:GetOwner()
    if not PlayerController:HasAuthority() then
        ugcprint(string.format("[UGCMailboxComponent:DeleteReadMail] 客户端转发 Server RPC, mail_id=%s", tostring(mail_id)))
        UnrealNetwork.CallUnrealRPC(PlayerController, self, "Server_DeleteReadMail", mail_id)
        return
    end

    if not IsMailSystemEnabled() then
        ugcprint("[UGCMailboxComponent:DeleteReadMail] 邮件系统已关闭，跳过")
        return
    end

    if UGCMailSystem and UGCMailSystem.DeleteReadMail then
        ugcprint(string.format("[UGCMailboxComponent:DeleteReadMail] 调用内核API, uid=%s, mail_id=%s", 
            tostring(self.current_uid), tostring(mail_id)))
        UGCMailSystem.DeleteReadMail(self.current_uid, {mail_id})
    else
        ugcprint("[UGCMailboxComponent:DeleteReadMail] UGCMailSystem.DeleteReadMail 不可用")
    end
end

--- 批量删除已读邮件
function UGCMailboxComponent:DeleteAllReadMails()
    -- 客户端调用时，通过 Server RPC 转发到服务端执行
    local PlayerController = self:GetOwner()
    if not PlayerController:HasAuthority() then
        ugcprint("[UGCMailboxComponent:DeleteAllReadMails] 客户端转发 Server RPC")
        UnrealNetwork.CallUnrealRPC(PlayerController, self, "Server_DeleteAllReadMails")
        return
    end
    if not IsMailSystemEnabled() then
        ugcprint("[UGCMailboxComponent:DeleteAllReadMails] 邮件系统已关闭，跳过")
        return
    end

    -- 收集可删除的邮件 
    local delete_ids = {}
    if self.local_mail_list then
        for _, mail in ipairs(self.local_mail_list) do
            if mail then
                local hasAttachment = mail.Attachments and next(mail.Attachments) ~= nil
                local canDelete = (mail.Status == EUGCMailStatus.Claimed) or
                                  (mail.Status == EUGCMailStatus.Read and not hasAttachment)
                if canDelete then
                    table.insert(delete_ids, mail.ID)
                end
            end
        end
    end

    if #delete_ids == 0 then
        ugcprint("[UGCMailboxComponent:DeleteAllReadMails] 没有可删除的邮件")
        return
    end

    if UGCMailSystem and UGCMailSystem.DeleteReadMail then
        ugcprint(string.format("[UGCMailboxComponent:DeleteAllReadMails] 调用内核API, uid=%s, count=%d", 
            tostring(self.current_uid), #delete_ids))
        UGCMailSystem.DeleteReadMail(self.current_uid, delete_ids)
    else
        ugcprint("[UGCMailboxComponent:DeleteAllReadMails] UGCMailSystem.DeleteReadMail 不可用")
    end
end

--- 将附件统一转换为数组格式 {{ItemID=x, Count=y}, ...}
--- 兼容后端 map 格式 {[ItemID]=Count} 和数组格式 {{ItemID=x, Count=y}}
---@param rawAttachments table
---@return table 数组格式附件列表
function UGCMailboxComponent:_ConvertAttachmentsToArray(rawAttachments)
    if not rawAttachments or not next(rawAttachments) then return {} end

    if #rawAttachments > 0 then
        -- 已经是数组格式
        return rawAttachments
    end

    -- map 格式 {[ItemID]=Count}，转换为数组
    local result = {}
    for itemID, count in pairs(rawAttachments) do
        result[#result + 1] = { ItemID = tonumber(itemID) or itemID, Count = tonumber(count) or count }
    end
    return result
end

--- 本地测试：将附件物品加入背包（UGC 测试环境使用）
---@param attachments table 附件列表，每项包含 ItemID 和 Count
function UGCMailboxComponent:_AddAttachmentsToBackpack(attachments)
    ugcprint("[UGCMailboxComponent:_AddAttachmentsToBackpack] 背包逻辑暂时跳过，仅验证 UI")
    if attachments then
        for _, att in ipairs(attachments) do
            ugcprint(string.format("[UGCMailboxComponent:_AddAttachmentsToBackpack] 附件: ItemID=%s Count=%s",
                tostring(att and att.ItemID), tostring(att and att.Count)))
        end
    end
end

-- ============================================================================
-- 工具函数
-- ============================================================================

--- 查找邮件（兼容 number/string 类型）
---@param mail_id number|string
---@return UGCMailInfo|nil
function UGCMailboxComponent:FindMailByID(mail_id)
    local id_str = tostring(mail_id)
    for _, mail in ipairs(self.local_mail_list) do
        if tostring(mail.ID) == id_str then
            return mail
        end
    end
    return nil
end

--- 获取未读邮件ID列表
---@return number[]
function UGCMailboxComponent:GetUnreadMailIDs()
    local ids = {}
    for _, mail in ipairs(self.local_mail_list) do
        if mail.Status == EUGCMailStatus.Unread then
            table.insert(ids, mail.ID)
        end
    end
    return ids
end

--- 获取可领取邮件ID列表（有附件且未领取）
---@return number[]
function UGCMailboxComponent:GetClaimableMailIDs()
    local ids = {}
    for _, mail in ipairs(self.local_mail_list) do
        -- 只有有附件、未领取（未读或已读）、且未过期的邮件才可领取
        local has_attachment = mail.Attachments and next(mail.Attachments)
        local not_claimed = mail.Status == EUGCMailStatus.Unread or mail.Status == EUGCMailStatus.Read
        local not_expired = not self:IsMailExpired(mail)
        if has_attachment and not_claimed and not_expired then
            table.insert(ids, mail.ID)
        end
    end
    return ids
end

--- 获取可删除的邮件ID（已领取或已读且无附件）
---@return number[]
function UGCMailboxComponent:GetReadMailIDsWithoutAttachment()
    local ids = {}
    for _, mail in ipairs(self.local_mail_list) do
            if mail.Status == EUGCMailStatus.Claimed or
               (mail.Status == EUGCMailStatus.Read and (not mail.Attachments or not next(mail.Attachments))) then
            table.insert(ids, mail.ID)
        end
    end
    return ids
end

--- 检查邮件是否过期
---@param mail UGCMailInfo
---@return boolean
function UGCMailboxComponent:IsMailExpired(mail)
    local current_time = self:_GetNow()
    return mail.ExpireTime > 0 and current_time > mail.ExpireTime
end

--- 检查即将过期的邮件（24小时内）
---@return UGCMailInfo[]
function UGCMailboxComponent:GetExpiringSoonMails()
    local expiring_mails = {}
    local warning_time = 24 * 3600  -- 24小时内过期提醒
    local current_time = self:_GetNow()
    
    for _, mail in ipairs(self.local_mail_list) do
        if mail.ExpireTime > 0 and 
            mail.ExpireTime - current_time <= warning_time and
           mail.Status ~= EUGCMailStatus.Claimed then
            table.insert(expiring_mails, mail)
        end
    end
    
    return expiring_mails
end

--- 邮件快速筛选
---@param filter_type string "unread"|"claimed"|"has_attachment"
---@return UGCMailInfo[]
function UGCMailboxComponent:FilterMails(filter_type)
    local result = {}
    for _, mail in ipairs(self.local_mail_list) do
            if filter_type == "unread" and mail.Status == EUGCMailStatus.Unread then
                table.insert(result, mail)
            elseif filter_type == "claimed" and mail.Status == EUGCMailStatus.Claimed then
            table.insert(result, mail)
        elseif filter_type == "has_attachment" and mail.Attachments and next(mail.Attachments) then
            table.insert(result, mail)
        end
    end
    return result
end

--- 按邮件类型筛选（供 UI 使用）
--- UI 的筛选类型: "sys", "friend", "notice", "gift", "safe", "giftshare"
---@param mail_type string 邮件类型
---@return UGCMailInfo[]
function UGCMailboxComponent:GetMailListByType(mail_type)
    if not mail_type then
        return self:GetSortedMailList()
    end
    
    local result = {}
    for _, mail in ipairs(self.local_mail_list) do
        -- 过滤过期邮件
        local not_expired = not self:IsMailExpired(mail)
        if not_expired and self:MailTypeMatches(mail.Type, mail_type) then
            table.insert(result, mail)
        end
    end
    
    -- 排序规则：未读(0) > 已读(1) > 已领取(2)，同状态按时间倒序；同时间按 ID 倒序（次级键，保证顺序稳定）
    table.sort(result, function(a, b)
        if a.Status ~= b.Status then
            return a.Status < b.Status
        end
        if (a.SendTime or 0) ~= (b.SendTime or 0) then
            return (a.SendTime or 0) > (b.SendTime or 0)
        end
        return (a.ID or 0) > (b.ID or 0)
    end)
    
    return result
end

--- 检查邮件类型是否匹配筛选器
---@param mailType string 邮件实际类型
---@param filterType string 筛选类型
---@return boolean
function UGCMailboxComponent:MailTypeMatches(mailType, filterType)
    -- 类型映射（将邮件类型映射到筛选器类型）
    -- 注意：已删除 friend/notice/gift/safe/giftshare 筛选类型（2026.06.23）
    local typeMapping = {
        sys = {"sys", "system", "1"},
    }

    local acceptedTypes = typeMapping[filterType]
    if not acceptedTypes then
        -- 未知筛选类型，显示所有
        return true
    end

    -- 没有 Type 字段的邮件（如 PIE 内置邮件）默认归入系统邮件
    if mailType == nil or mailType == "" then
        return filterType == "sys"
    end

    local mailTypeStr = tostring(mailType):lower()
    for _, t in ipairs(acceptedTypes) do
        if mailTypeStr == t then
            return true
        end
    end

    return false
end

-- ============================================================================
-- 时间计算工具函数（供 UI 层调用）
-- ============================================================================

--- 计算「XX前」显示文本
--- 根据原始发送时间戳和当前时间，计算间隔并返回显示字符串
--- 规则：
---   间隔 < 60秒 → 【N秒前】（最小1秒前）
---   间隔 < 60分钟 → 【N分钟前】
---   间隔 < 24小时 → 【N小时前】
---   间隔 >= 24小时 → 【N天前】
---@param sendTimeRaw number|string|nil 原始发送时间戳（Unix 秒）或已格式化字符串
---@return string 显示文本
function UGCMailboxComponent:CalcSendTimeText(sendTimeRaw)
    if type(sendTimeRaw) == "number" and sendTimeRaw > 0 then
        local current_time = self:_GetNow()
        local diff_seconds = current_time - sendTimeRaw
        
        if diff_seconds < 0 then
            diff_seconds = 0
        end
        
        if diff_seconds < 60 then
            local secs = math.max(1, math.floor(diff_seconds))
            return string.format("%d秒前", secs)
        elseif diff_seconds < 3600 then
            return string.format("%d分钟前", math.floor(diff_seconds / 60))
        elseif diff_seconds < 86400 then
            return string.format("%d小时前", math.floor(diff_seconds / 3600))
        else
            return string.format("%d天前", math.floor(diff_seconds / 86400))
        end
    elseif type(sendTimeRaw) == "string" and sendTimeRaw ~= "" then
        return tostring(sendTimeRaw)
    end
    return ""
end

--- 计算「剩余XX」显示文本
--- 根据原始过期时间戳和当前时间，计算剩余时间并返回显示字符串
--- 规则：
---   天数按零点切天算（不是24小时）
---   剩余 >= 24小时 → 【剩余N天】
---   剩余 < 24小时 且 >= 1小时 → 【剩余N小时】
---   剩余 < 1小时 → 【剩余N分钟】
---   已过期 → 【已过期】
---@param expireTimeRaw number|string|nil 原始过期时间戳（Unix 秒）或已格式化字符串
---@return string 显示文本
function UGCMailboxComponent:CalcLeftTimeText(expireTimeRaw)
    if type(expireTimeRaw) == "number" and expireTimeRaw > 0 then
        local current_time = self:_GetNow()
        local remaining_seconds = expireTimeRaw - current_time
        
        if remaining_seconds <= 0 then
            return "已过期"
        elseif remaining_seconds < 3600 then
            local minutes = math.ceil(remaining_seconds / 60)
            return string.format("剩余%d分钟", minutes)
        elseif remaining_seconds < 86400 then
            local hours = math.ceil(remaining_seconds / 3600)
            return string.format("剩余%d小时", hours)
        else
            -- >= 24 小时：按零点切天计算天数
            local today = os.date("*t", current_time)
            local tomorrow_midnight = os.time({
                year = today.year, month = today.month, day = today.day + 1,
                hour = 0, min = 0, sec = 0
            })
            local seconds_after_midnight = expireTimeRaw - tomorrow_midnight
            if seconds_after_midnight <= 0 then
                local hours = math.ceil(remaining_seconds / 3600)
                return string.format("剩余%d小时", hours)
            else
                local days_from_today_midnight = math.ceil(seconds_after_midnight / 86400)
                return string.format("剩余%d天", days_from_today_midnight)
            end
        end
    elseif type(expireTimeRaw) == "string" and expireTimeRaw ~= "" then
        return "剩余" .. tostring(expireTimeRaw)
    end
    return ""
end

-- ============================================================================
-- 回调处理
-- ============================================================================

--- 邮件列表更新回调（后端推送，服务端执行）
---@param uid number
---@param mail_list UGCMailInfo[]
function UGCMailboxComponent:OnMailListUpdate(uid, mail_list)
    if uid ~= self.current_uid then
        return
    end
    
    -- 检查邮件系统总开关（PIE 模式默认开启，非 PIE 通过后端接口判断）
    if not IsMailSystemEnabled() then
        ugcprint("[UGCMailboxComponent:OnMailListUpdate] 邮件系统已关闭，跳过处理")
        return
    end
    
    ugcprint(string.format("[UGCMailboxComponent:OnMailListUpdate] 后端推送邮件更新，uid=%s, count=%d",
        tostring(uid), mail_list and #mail_list or 0))
    
    -- 只更新本地缓存，不立即同步（避免频繁RPC调用）
    self:UpdateLocalCache(mail_list)
    
    -- 防抖：0.5秒后开始同步完整列表（分帧发送）
    self:DebounceSync()
end

-- ============================================================================
-- 自动分帧同步（防抖 + 分帧发送，避免网络溢出）
-- ============================================================================

--- 防抖：延迟同步（避免后端逐封推送时频繁触发同步）
function UGCMailboxComponent:DebounceSync()
    -- 清除之前的定时器
    if self._debounce_timer then
        Timer.RemoveTimer(self._debounce_timer)
        self._debounce_timer = nil
    end
    
    -- 设置新的定时器（0.5秒后执行一次同步）
    local function OnTimerCallback()
        self._debounce_timer = nil
        ugcprint(string.format("[UGCMailboxComponent:DebounceSync] 防抖结束，开始分帧同步完整列表（%d 封）",
            #self.local_mail_list))
        
        -- 分帧同步完整列表
        self:SyncFullListInBatches()
    end
    
    self._debounce_timer = Timer.InsertTimer(0.5, OnTimerCallback, false)
    
    ugcprint("[UGCMailboxComponent:DebounceSync] 重置防抖定时器（0.5秒后同步）")
end

--- 分帧同步完整邮件列表（避免一帧内发送太多RPC）
function UGCMailboxComponent:SyncFullListInBatches()
    local mail_list = self.local_mail_list
    local total_count = mail_list and #mail_list or 0
    
    -- 即使列表为空，也要通知客户端清空，不能提前 return
    if total_count == 0 then
        ugcprint("[UGCMailboxComponent:SyncFullListInBatches] 邮件列表为空，通知客户端清空")
        self:NotifySyncComplete(0)
        return
    end
    
    local batch_size = 5  -- 每批5封（从20改为5，避免触发网络层MaxRepArraySize限制）
    local batch_count = math.ceil(total_count / batch_size)
    
    ugcprint(string.format("[UGCMailboxComponent:SyncFullListInBatches] 开始分帧同步，总数=%d, 批次数=%d",
        total_count, batch_count))
    
    -- 停止之前的同步（如果有）
    self:StopAutoSync()
    
    -- 保存同步状态
    self._auto_sync_mail_list = mail_list
    self._auto_sync_batch_size = batch_size
    self._auto_sync_current_index = 1
    self._auto_sync_pending = true
    
    -- 立即发送第一批
    self:SendNextBatch()
end

--- 发送下一批邮件
function UGCMailboxComponent:SendNextBatch()
    if not self._auto_sync_pending or not self._auto_sync_mail_list then
        return
    end
    
    local mail_list = self._auto_sync_mail_list
    local batch_size = self._auto_sync_batch_size
    local current_index = self._auto_sync_current_index
    local total_count = #mail_list
    
    if current_index > total_count then
        -- 所有邮件已同步完成
        ugcprint(string.format("[UGCMailboxComponent:SendNextBatch] 分帧同步完成，共 %d 封邮件", total_count))
        self:StopAutoSync()
        
        -- 通知客户端同步完成（更新邮件总数）
        self:NotifySyncComplete(total_count)
        return
    end
    
    -- 计算本批的结束索引
    local end_index = math.min(current_index + batch_size - 1, total_count)
    local batch_list = {}
    for i = current_index, end_index do
        table.insert(batch_list, mail_list[i])
    end
    
    local batch_num = math.ceil(current_index / batch_size)
    local total_batches = math.ceil(total_count / batch_size)
    
    ugcprint(string.format("[UGCMailboxComponent:SendNextBatch] 发送批次 %d/%d, 数量=%d, 索引=%d-%d",
        batch_num, total_batches, #batch_list, current_index, end_index))
    
    -- 发送RPC 到客户端（统一使用全量替换模式）
    local PlayerController = self:GetOwner()
    UnrealNetwork.CallUnrealRPC(PlayerController, self, "Client_SyncMailListBatch", batch_list, batch_num, total_batches)
    
    -- 更新索引
    self._auto_sync_current_index = end_index + 1
    
    -- 如果还有更多邮件，设置定时器继续发送下一批（延迟0.1秒）
    if self._auto_sync_current_index <= total_count then
        local function OnTimerCallback()
            self._auto_sync_timer = nil
            self:SendNextBatch()
        end
        
        self._auto_sync_timer = Timer.InsertTimer(0.1, OnTimerCallback, false)
    else
        -- 所有邮件已同步完成
        ugcprint(string.format("[UGCMailboxComponent:SendNextBatch] 分帧同步完成，共 %d 封邮件", total_count))
        self:StopAutoSync()
        
        -- 通知客户端同步完成（更新邮件总数）
        self:NotifySyncComplete(total_count)
    end
end

--- 停止自动同步
function UGCMailboxComponent:StopAutoSync()
    if self._auto_sync_timer then
        Timer.RemoveTimer(self._auto_sync_timer)
        self._auto_sync_timer = nil
    end
    
    self._auto_sync_pending = false
    self._auto_sync_mail_list = nil
    self._auto_sync_current_index = 1
    
    ugcprint("[UGCMailboxComponent:StopAutoSync] 自动同步已停止")
end

--- 通知客户端同步完成
--- @param total_count number 总邮件数
function UGCMailboxComponent:NotifySyncComplete(total_count)
    local PlayerController = self:GetOwner()
    
    ugcprint(string.format("[UGCMailboxComponent:NotifySyncComplete] 通知客户端同步完成，总邮件数=%d", total_count))
    
    -- 发送RPC 通知客户端同步完成
    UnrealNetwork.CallUnrealRPC(PlayerController, self, "Client_OnSyncComplete", total_count)
end

--- 客户端RPC：同步完成通知
--- @param total_count number 总邮件数
function UGCMailboxComponent:Client_OnSyncComplete(total_count)
    -- Client RPC 只在客户端执行
    if self:GetOwner():HasAuthority() then
        return
    end
    
    ugcprint(string.format("[UGCMailboxComponent:Client_OnSyncComplete] 收到同步完成通知，总邮件数=%d", total_count))
    
    -- total_count=0 时清空本地缓存，确保客户端和后端一致
    if total_count == 0 then
        self.local_mail_list = {}
        self._total_mail_count = 0
        self:CalculateMailStats()
        self:UpdateRedDotState()
        local sorted = self:GetSortedMailList()
        self.OnMailListUpdateDelegate:Broadcast(sorted)
        ugcprint("[UGCMailboxComponent:Client_OnSyncComplete] 邮件列表已清空")
        return
    end
    
    -- 更新邮件总数（用于正确显示 MailNumText）
    self._total_mail_count = total_count
    
    -- 更新统计信息和红点状态
    self:CalculateMailStats()
    self:UpdateRedDotState()
    
    -- 广播委托通知客户端 UI 刷新
    local sorted = self:GetSortedMailList()
    self.OnMailListUpdateDelegate:Broadcast(sorted)
end

--- 领取结果回调
---@param uid number
---@param item_list table
---@param claimed_ids number[]
---@param failed_results table<number, number>
function UGCMailboxComponent:OnClaimResult(uid, item_list, claimed_ids, failed_results)
    if uid ~= self.current_uid then
        return
    end
    
    ugcprint(string.format("[UGCMailboxComponent:OnClaimResult] uid=%s, claimed=%d, failed=%s",
        tostring(uid),
        claimed_ids and #claimed_ids or 0,
        failed_results and next(failed_results) and "YES" or "NO"))
    
    -- 后端确认领取成功的邮件，确保本地状态也是 Claimed
    if claimed_ids then
        for _, id in ipairs(claimed_ids) do
            local mail = self:FindMailByID(id)
            if mail then
                mail.Status = EUGCMailStatus.Claimed
                ugcprint(string.format("[UGCMailboxComponent:OnClaimResult] 后端确认领取成功: mail_id=%s", tostring(id)))
            end
        end
    end

    -- 处理失败情况
    if failed_results and next(failed_results) then
        for id, reason in pairs(failed_results) do
            ugcprint(string.format("[UGCMailboxComponent:OnClaimResult] 后端领取失败: mail_id=%s, reason=%s(%s)",
                tostring(id), tostring(reason), self:GetFailedReasonText(reason)))
            local mail = self:FindMailByID(id)
            if mail then
                if reason == EUGCMailOperationFailedReason.AlreadyClaimed then
                    -- 内核已领取：对齐本地状态为已领取（不回退）
                    mail.Status = EUGCMailStatus.Claimed
                elseif mail.Status == EUGCMailStatus.Claimed then
                    -- 其他原因领取失败，恢复为已读状态
                    mail.Status = EUGCMailStatus.Read
                end
            end
        end
        self:HandleClaimFailed(failed_results)
    end
    
    -- 更新本地统计并同步客户端（不再调 RefreshMailList / GetMailList）
    self:CalculateMailStats()
    self:UpdateRedDotState()
    self:DebounceSync()

    -- 【修复】通过 Client RPC 通知客户端显示奖励弹窗
    -- 注意：不再发送 mail_list（数据量可能超限导致崩溃），客户端根据 claimed_ids 自行更新本地邮件状态
    local PlayerController = self:GetOwner()
    if PlayerController and PlayerController:HasAuthority() then
        -- 服务端：通过 Client RPC 同步领取结果和奖励信息（不发送 mail_list）
        UnrealNetwork.CallUnrealRPC(PlayerController, self, "Client_SyncClaimResult", item_list, claimed_ids)
    else
        -- 客户端不发送RPC
    end
    
    -- 触发委托通知
    self.OnClaimResultDelegate:Broadcast(item_list, claimed_ids, failed_results)
end

--- 阅读结果回调
---@param uid number
---@param read_ids number[]
---@param failed_results table<number, number>
function UGCMailboxComponent:OnReadResult(uid, read_ids, failed_results)
    if uid ~= self.current_uid then
        return
    end

    ugcprint(string.format("[UGCMailboxComponent:OnReadResult] uid=%s, read_count=%d, failed=%s",
        tostring(uid),
        read_ids and #read_ids or 0,
        failed_results and next(failed_results) and "YES" or "NO"))

    if failed_results and next(failed_results) then
        for id, reason in pairs(failed_results) do
            ugcprint(string.format("[UGCMailboxComponent:OnReadResult] 后端阅读失败: mail_id=%s, reason=%s(%s)",
                tostring(id), tostring(reason), self:GetFailedReasonText(reason)))
        end
        self:HandleReadFailed(failed_results)
    end

    -- 无论成功还是失败，都重新拉取邮件列表，以内核数据为准
    self:RefreshMailList()
end

--- 删除结果回调
--- 内核实际传参: (UID, Ret, PlayerMailList, FailedResults)
--- 删除结果回调
--- 内核传参：UID, DeletedMailIDs, FailedResults
---@param uid int @UID
---@param deleted_mail_ids int[] @已删除的邮件ID数组
---@param failed_results table<ID,EUGCMailOperationFailedReason> @失败邮件
function UGCMailboxComponent:OnDeleteResult(uid, deleted_mail_ids, failed_results)
    if uid ~= self.current_uid then
        return
    end
    
    ugcprint(string.format("[UGCMailboxComponent:OnDeleteResult] uid=%s, deleted_count=%d, failed=%s",
        tostring(uid),
        deleted_mail_ids and #deleted_mail_ids or 0,
        failed_results and next(failed_results) and "YES" or "NO"))
    
    -- 打印成功删除的邮件 ID
    if deleted_mail_ids and #deleted_mail_ids > 0 then
        ugcprint(string.format("[UGCMailboxComponent:OnDeleteResult] 删除成功，共 %d 封邮件", #deleted_mail_ids))
        for _, mail_id in ipairs(deleted_mail_ids) do
            ugcprint(string.format("[UGCMailboxComponent:OnDeleteResult]   已删除: mail_id=%s", tostring(mail_id)))
        end
    end
    
    -- 打印失败邮件
    if failed_results and next(failed_results) then
        for id, reason in pairs(failed_results) do
            ugcprint(string.format("[UGCMailboxComponent:OnDeleteResult] 删除失败: mail_id=%s, reason=%s(%s)",
                tostring(id), tostring(reason), self:GetFailedReasonText(reason)))
        end
        self:HandleDeleteFailed(failed_results)
    end
    
    -- 删除操作后刷新列表
    ugcprint("[UGCMailboxComponent:OnDeleteResult] 删除操作完成，刷新邮件列表")
    self:RefreshMailList()
end

-- ============================================================================
-- 错误处理与提示
-- ============================================================================

--- 处理领取失败
---@param failed_results table<number, number>
function UGCMailboxComponent:HandleClaimFailed(failed_results)
    for id, reason in pairs(failed_results) do
        local msg = self:GetFailedReasonText(reason)
        self:ShowTip(string.format("Mail[%d] claim failed: %s", id, msg))
    end
end

--- 处理阅读失败
---@param failed_results table<number, number>
function UGCMailboxComponent:HandleReadFailed(failed_results)
    for id, reason in pairs(failed_results) do
        local msg = self:GetFailedReasonText(reason)
        self:ShowTip(string.format("Mail[%d] read failed: %s", id, msg))
    end
end

--- 处理删除失败
---@param failed_results table<number, number>
function UGCMailboxComponent:HandleDeleteFailed(failed_results)
    for id, reason in pairs(failed_results) do
        local msg = self:GetFailedReasonText(reason)
        self:ShowTip(string.format("Mail[%d] delete failed: %s", id, msg))
    end
end

--- 获取失败原因文本
---@param reason number
---@return string
function UGCMailboxComponent:GetFailedReasonText(reason)
    local texts = {
        [EUGCMailOperationFailedReason.NotFound] = "Mail not found",
        [EUGCMailOperationFailedReason.AlreadyClaimed] = "Already claimed",
        [EUGCMailOperationFailedReason.AlreadyRead] = "Already read",
        [EUGCMailOperationFailedReason.NotRead] = "Mail not read",
        [EUGCMailOperationFailedReason.NoAttachment] = "No attachment",
        [EUGCMailOperationFailedReason.Expired] = "Mail expired",
        [EUGCMailOperationFailedReason.Revoked] = "Mail revoked",
        [EUGCMailOperationFailedReason.Other] = "Other reason",
    }
    return texts[reason] or "Unknown error"
end

--- 显示提示（需对接实际UI系统）
---@param msg string
function UGCMailboxComponent:ShowTip(msg)
    -- TODO: 调用游戏的提示UI
    -- UIManager:ShowTip(msg)
end

--- 显示奖励弹窗
---@param item_list table
function UGCMailboxComponent:ShowRewardPopup(item_list)
    -- TODO: 调用游戏的奖励展示UI
    for item_id, count in pairs(item_list) do
    end
end

-- ============================================================================
-- RPC 声明
-- ============================================================================

function UGCMailboxComponent:GetAvailableServerRPCs()
    return "Server_ReadMail", "Server_ReadAllMails", "Server_ClaimMail", "Server_ClaimAllAttachments", "Server_DeleteReadMail", "Server_DeleteAllReadMails"
end

function UGCMailboxComponent:GetAvailableClientRPCs()
    return "Client_SyncMailList", "Client_SyncClaimResult", "Client_SyncMailListBatch", "Client_OnSyncComplete"
end

--- 服务器RPC：读取邮件
---@param mail_id number
function UGCMailboxComponent:Server_ReadMail(mail_id)
    self:ReadMail(mail_id)
end

--- 服务器RPC：批量读取所有未读邮件
function UGCMailboxComponent:Server_ReadAllMails()
    self:ReadAllMails()
end

--- 服务器RPC：领取邮件
---@param mail_id number
function UGCMailboxComponent:Server_ClaimMail(mail_id)
    self:ClaimMail(mail_id)
end

--- 服务器RPC：一键领取所有附件
function UGCMailboxComponent:Server_ClaimAllAttachments()
    self:ClaimAllAttachments()
end

--- 服务器RPC：删除已读邮件
---@param mail_id number
function UGCMailboxComponent:Server_DeleteReadMail(mail_id)
    self:DeleteReadMail(mail_id)
end

--- 服务器RPC：批量删除已读邮件
function UGCMailboxComponent:Server_DeleteAllReadMails()
    self:DeleteAllReadMails()
end

-- ============================================================================
-- Client RPC（服务端 → 客户端同步数据）
-- ============================================================================

--- 客户端RPC：分批接收服务端同步的邮件列表
---@param batch_list UGCMailInfo[] 当前批次的邮件列表
---@param batch_index number 当前批次索引（从1开始）
---@param batch_total number 总批次数
function UGCMailboxComponent:Client_SyncMailListBatch(batch_list, batch_index, batch_total)
    -- Client RPC 只在客户端执行
    if self:GetOwner():HasAuthority() then
        return
    end
    
    ugcprint(string.format("[UGCMailboxComponent:Client_SyncMailListBatch] 收到批次 %d/%d, 本批 %d 封",
        batch_index, batch_total, batch_list and #batch_list or 0))
    
    -- 补救式客户端初始化：客户端 ReceiveBeginPlay 可能没有触发
    if not self._client_inited then
        self._client_inited = true
        ugcprint("[UGCMailboxComponent:Client_SyncMailListBatch] 首次同步，执行客户端初始化")
        UGCMailboxComponent._ClientInstance = self
    end
    
    -- 初始化批次缓存（第一批时）
    if batch_index == 1 then
        self._batch_cache = {}
        self._batch_received = 0
        self._batch_total = batch_total
        ugcprint(string.format("[UGCMailboxComponent:Client_SyncMailListBatch] 开始接收分批数据，总批次数=%d", batch_total))
    end
    
    -- 将当前批次的邮件添加到缓存
    if batch_list and #batch_list > 0 then
        for _, mail in ipairs(batch_list) do
            table.insert(self._batch_cache, mail)
        end
    end
    
    -- 递增已接收批次计数
    self._batch_received = self._batch_received + 1
    
    ugcprint(string.format("[UGCMailboxComponent:Client_SyncMailListBatch] 进度: %d/%d",
        self._batch_received, self._batch_total))
    
    -- 所有批次接收完成
    if self._batch_received >= self._batch_total then
        ugcprint(string.format("[UGCMailboxComponent:Client_SyncMailListBatch] 所有批次接收完成，共 %d 封邮件", #self._batch_cache))
        
        -- 客户端也做一次过期过滤（防御性）
        local filtered_list = self:_FilterExpiredMails(self._batch_cache)
        
        -- 更新客户端本地缓存
        self.local_mail_list = filtered_list
        self:CalculateMailStats()
        self:UpdateRedDotState()
        
        -- 广播委托通知客户端 UI 刷新
        local sorted = self:GetSortedMailList()
        self.OnMailListUpdateDelegate:Broadcast(sorted)
        
        -- 清空缓存
        self._batch_cache = nil
        self._batch_total = 0
        self._batch_received = 0
    end
end

--- 客户端RPC：接收服务端同步的邮件列表
---@param mail_list UGCMailInfo[] 邮件列表数据
function UGCMailboxComponent:Client_SyncMailList(mail_list)
    -- Client RPC 只在客户端执行
    if self:GetOwner():HasAuthority() then
        return
    end
    ugcprint(string.format("[UGCMailboxComponent:Client_SyncMailList] 收到服务端同步的邮件数据，共 %d 封",
        mail_list and #mail_list or 0))
    
    -- 补救式客户端初始化：客户端 ReceiveBeginPlay 可能没有触发，
    -- 这里做首次初始化（注册全局引用、预加载UI）
    if not self._client_inited then
        self._client_inited = true
        ugcprint("[UGCMailboxComponent:Client_SyncMailList] 首次同步，执行客户端初始化")
        UGCMailboxComponent._ClientInstance = self
        -- UI 改为懒加载：用户第一次调用 OpenMailUI 时才创建
    end
    
    -- 客户端也做一次过期过滤（防御性：服务端可能传来已过期邮件、或传输延迟导致到达时已过期）
    local filtered_list = self:_FilterExpiredMails(mail_list or {})
    
    -- 更新客户端本地缓存
    self.local_mail_list = filtered_list
    self:CalculateMailStats()
    self:UpdateRedDotState()

    -- 广播委托通知客户端 UI 刷新
    local sorted = self:GetSortedMailList()
    self.OnMailListUpdateDelegate:Broadcast(sorted)
end

--- 客户端RPC：接收服务端同步的领取结果
---@param attachments table 附件列表
---@param mail_ids table 邮件ID列表（已领取的邮件ID）
function UGCMailboxComponent:Client_SyncClaimResult(attachments, mail_ids)
    -- Client RPC 只在客户端执行
    if self:GetOwner():HasAuthority() then
        return
    end
    -- 【修复】不再接收 mail_list，改为根据 mail_ids 更新本地邮件状态
    if mail_ids then
        for _, id in ipairs(mail_ids) do
            local mail = self:FindMailByID(id)
            -- 【排查日志】确认 RPC 传回的 ID 是否丢精度/类型异常，以及匹配结果（复现问题后可移除）
            ugcprint(string.format("[MailClaimDebug] ClientSyncClaim id: type=%s, tostring=%s, 匹配=%s",
                type(id), tostring(id), tostring(mail ~= nil)))
            if mail then
                mail.Status = EUGCMailStatus.Claimed
            end
        end
    end
    self:CalculateMailStats()
    self:UpdateRedDotState()
    
    -- 【修复】在客户端显示奖励弹窗
    if attachments and next(attachments) then
        self:ShowRewardPopup(attachments)
    end
    
    -- 广播领取结果委托
    self.OnClaimResultDelegate:Broadcast(attachments, mail_ids, nil)
    -- 广播邮件列表更新委托
    self.OnMailListUpdateDelegate:Broadcast(self:GetSortedMailList())
end

return UGCMailboxComponent