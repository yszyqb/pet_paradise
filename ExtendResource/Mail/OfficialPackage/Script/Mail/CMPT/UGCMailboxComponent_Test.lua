---@class UGCMailboxComponent_Test
--- UGCMailboxComponent 的单元测试模块
--- 遵循 TDD（测试驱动开发）标准
--- 使用 AAA 模式：Arrange（准备）、Act（执行）、Assert（断言）
---
--- 运行测试：
---   local Test = UGCGameSystem.UGCRequire("ExtendResource.Mail.OfficialPackage." .. "Script.Mailbox.Blueprint.UGCMailboxComponent_Test")
---   Test.RunAllTests()
---
--- 单独运行某个测试：
---   Test.Test_CalculateMailStats_WithMixedMails()
--Edit Below--

local UGCMailboxComponent_Test = {}

-- 获取被测模块的引用
local UGCMailboxComponent = nil

--- 初始化测试模块，设置被测模块引用
---@param target_module table 被测试的 UGCMailboxComponent 模块
function UGCMailboxComponent_Test.Setup(target_module)
    UGCMailboxComponent = target_module
end

-- ============================================================================
-- 测试框架核心
-- ============================================================================

local test_results = {
    passed = 0,
    failed = 0,
    errors = {},
}

--- 断言相等
---@param expected any
---@param actual any
---@param message string|nil
local function assert_equal(expected, actual, message)
    if expected ~= actual then
        local msg = message or ""
        error(string.format("Assert Equal Failed: expected [%s], got [%s]. %s", 
            tostring(expected), tostring(actual), msg), 2)
    end
end

--- 断言为真
---@param value boolean
---@param message string|nil
local function assert_true(value, message)
    if not value then
        local msg = message or ""
        error(string.format("Assert True Failed: expected true, got [%s]. %s", 
            tostring(value), msg), 2)
    end
end

--- 断言为假
---@param value boolean
---@param message string|nil
local function assert_false(value, message)
    if value then
        local msg = message or ""
        error(string.format("Assert False Failed: expected false, got [%s]. %s", 
            tostring(value), msg), 2)
    end
end

--- 断言为nil
---@param value any
---@param message string|nil
local function assert_nil(value, message)
    if value ~= nil then
        local msg = message or ""
        error(string.format("Assert Nil Failed: expected nil, got [%s]. %s", 
            tostring(value), msg), 2)
    end
end

--- 断言不为nil
---@param value any
---@param message string|nil
local function assert_not_nil(value, message)
    if value == nil then
        local msg = message or ""
        error("Assert Not Nil Failed: expected non-nil value. " .. msg, 2)
    end
end
--- 断言表的长度
---@param expected number
---@param tbl table
---@param message string|nil
local function assert_table_length(expected, tbl, message)
    local actual = #tbl
    if expected ~= actual then
        local msg = message or ""
        error(string.format("Assert Table Length Failed: expected [%d], got [%d]. %s", 
            expected, actual, msg), 2)
    end
end

--- 断言表包含某个值
---@param tbl table
---@param value any
---@param message string|nil
local function assert_table_contains(tbl, value, message)
    for _, v in ipairs(tbl) do
        if v == value then
            return
        end
    end
    local msg = message or ""
    error(string.format("Assert Table Contains Failed: value [%s] not found. %s", 
        tostring(value), msg), 2)
end

--- 运行单个测试
---@param test_name string
---@param test_func function
local function run_test(test_name, test_func)
    local success, err = pcall(test_func)
    if success then
        test_results.passed = test_results.passed + 1
        ugcprint(string.format("[PASS] %s", test_name))
    else
        test_results.failed = test_results.failed + 1
        table.insert(test_results.errors, {name = test_name, error = err})
        ugcprint(string.format("[FAIL] %s: %s", test_name, err))
    end
end

-- ============================================================================
-- Mock 对象和测试辅助
-- ============================================================================

-- 邮件状态常量（与被测模块一致）
local E_UGCMailStatus = {
    Unread = 0,
    Read = 1,
    Claimed = 2,
}

-- 操作失败原因常量
local E_UGCMailOperationFailedReason = {
    NotFound = 0,
    AlreadyClaimed = 1,
    AlreadyRead = 2,
    NotRead = 3,
    NoAttachment = 4,
    Expired = 5,
    Revoked = 6,
    Other = 7,
}

--- 创建Mock邮件对象
---@param id number
---@param status number
---@param has_attachment boolean
---@param send_time number|nil
---@param expire_time number|nil
---@return table
local function create_mock_mail(id, status, has_attachment, send_time, expire_time)
    return {
        ID = id,
        Status = status,
        Attachments = has_attachment and {[1001] = 10, [1002] = 5} or nil,
        SendTime = send_time or os.time(),
        ExpireTime = expire_time or 0,
        Title = "Test Mail " .. id,
        Content = "Test Content " .. id,
    }
end

--- 创建Mock UGCMailboxComponent
---@return table
local function create_mock_component()
    local mock_delegate = {
        Add = function() end,
        Remove = function() end,
        Broadcast = function() end,
    }
    
    local component = {
        current_uid = 12345,
        local_mail_list = {},
        unread_count = 0,
        unclaimed_count = 0,
        has_new_mail = false,
        has_claimable_mail = false,
        mail_ui_ref = nil,
        OnRedDotChangeDelegate = mock_delegate,
        OnMailListUpdateDelegate = mock_delegate,
        OnClaimResultDelegate = mock_delegate,
    }
    
    -- 复制被测模块的方法到mock组件
    if UGCMailboxComponent then
        component.CalculateMailStats = UGCMailboxComponent.CalculateMailStats
        component.UpdateRedDotState = UGCMailboxComponent.UpdateRedDotState
        component.HasRedDot = UGCMailboxComponent.HasRedDot
        component.GetUnreadCount = UGCMailboxComponent.GetUnreadCount
        component.GetUnclaimedCount = UGCMailboxComponent.GetUnclaimedCount
        component.FindMailByID = UGCMailboxComponent.FindMailByID
        component.GetUnreadMailIDs = UGCMailboxComponent.GetUnreadMailIDs
        component.GetClaimableMailIDs = UGCMailboxComponent.GetClaimableMailIDs
        component.GetReadMailIDsWithoutAttachment = UGCMailboxComponent.GetReadMailIDsWithoutAttachment
        component.GetSortedMailList = UGCMailboxComponent.GetSortedMailList
        component.IsMailExpired = UGCMailboxComponent.IsMailExpired
        component.GetExpiringSoonMails = UGCMailboxComponent.GetExpiringSoonMails
        component.FilterMails = UGCMailboxComponent.FilterMails
        component.GetFailedReasonText = UGCMailboxComponent.GetFailedReasonText
        component.UpdateLocalCache = UGCMailboxComponent.UpdateLocalCache
    end
    
    -- Mock掉通知方法
    component.NotifyUIRedDotChange = function() end
    
    return component
end

-- ============================================================================
-- 测试用例：邮件统计计算
-- ============================================================================

--- 测试：空邮件列表时的统计
function UGCMailboxComponent_Test.Test_CalculateMailStats_EmptyList()
    -- Arrange
    local component = create_mock_component()
    component.local_mail_list = {}
    
    -- Act
    component:CalculateMailStats()
    
    -- Assert
    assert_equal(0, component.unread_count, "Empty list should have 0 unread")
    assert_equal(0, component.unclaimed_count, "Empty list should have 0 unclaimed")
end

--- 测试：只有未读邮件的统计
function UGCMailboxComponent_Test.Test_CalculateMailStats_OnlyUnread()
    -- Arrange
    local component = create_mock_component()
    component.local_mail_list = {
        create_mock_mail(1, E_UGCMailStatus.Unread, true),
        create_mock_mail(2, E_UGCMailStatus.Unread, false),
        create_mock_mail(3, E_UGCMailStatus.Unread, true),
    }
    
    -- Act
    component:CalculateMailStats()
    
    -- Assert
    assert_equal(3, component.unread_count, "Should have 3 unread mails")
    assert_equal(0, component.unclaimed_count, "Unread mails should not count as unclaimed")
end

--- 测试：混合状态邮件的统计
function UGCMailboxComponent_Test.Test_CalculateMailStats_WithMixedMails()
    -- Arrange
    local component = create_mock_component()
    component.local_mail_list = {
        create_mock_mail(1, E_UGCMailStatus.Unread, true),
        create_mock_mail(2, E_UGCMailStatus.Unread, false),
        create_mock_mail(3, E_UGCMailStatus.Read, true),      -- 已读有附件，算未领取
        create_mock_mail(4, E_UGCMailStatus.Read, false),     -- 已读无附件，不算未领取
        create_mock_mail(5, E_UGCMailStatus.Claimed, true),   -- 已领取
    }
    
    -- Act
    component:CalculateMailStats()
    
    -- Assert
    assert_equal(2, component.unread_count, "Should have 2 unread mails")
    assert_equal(1, component.unclaimed_count, "Should have 1 unclaimed mail (read with attachment)")
end

--- 测试：全部已领取时的统计
function UGCMailboxComponent_Test.Test_CalculateMailStats_AllClaimed()
    -- Arrange
    local component = create_mock_component()
    component.local_mail_list = {
        create_mock_mail(1, E_UGCMailStatus.Claimed, true),
        create_mock_mail(2, E_UGCMailStatus.Claimed, false),
        create_mock_mail(3, E_UGCMailStatus.Claimed, true),
    }
    
    -- Act
    component:CalculateMailStats()
    
    -- Assert
    assert_equal(0, component.unread_count, "All claimed should have 0 unread")
    assert_equal(0, component.unclaimed_count, "All claimed should have 0 unclaimed")
end

-- ============================================================================
-- 测试用例：红点状态
-- ============================================================================

--- 测试：空邮件列表时无红点
function UGCMailboxComponent_Test.Test_RedDot_EmptyList()
    -- Arrange
    local component = create_mock_component()
    component.local_mail_list = {}
    
    -- Act
    component:CalculateMailStats()
    component:UpdateRedDotState()
    
    -- Assert
    assert_false(component:HasRedDot(), "Empty list should have no red dot")
    assert_false(component.has_new_mail, "Should have no new mail flag")
    assert_false(component.has_claimable_mail, "Should have no claimable mail flag")
end

--- 测试：有未读邮件时显示红点
function UGCMailboxComponent_Test.Test_RedDot_HasUnread()
    -- Arrange
    local component = create_mock_component()
    component.local_mail_list = {
        create_mock_mail(1, E_UGCMailStatus.Unread, false),
    }
    
    -- Act
    component:CalculateMailStats()
    component:UpdateRedDotState()
    
    -- Assert
    assert_true(component:HasRedDot(), "Should have red dot when unread mail exists")
    assert_true(component.has_new_mail, "Should have new mail flag")
end

--- 测试：有可领取邮件时显示红点
function UGCMailboxComponent_Test.Test_RedDot_HasClaimable()
    -- Arrange
    local component = create_mock_component()
    component.local_mail_list = {
        create_mock_mail(1, E_UGCMailStatus.Read, true),  -- 已读有附件
    }
    
    -- Act
    component:CalculateMailStats()
    component:UpdateRedDotState()
    
    -- Assert
    assert_true(component:HasRedDot(), "Should have red dot when claimable mail exists")
    assert_true(component.has_claimable_mail, "Should have claimable mail flag")
end

--- 测试：全部已领取时无红点
function UGCMailboxComponent_Test.Test_RedDot_AllClaimed()
    -- Arrange
    local component = create_mock_component()
    component.local_mail_list = {
        create_mock_mail(1, E_UGCMailStatus.Claimed, true),
        create_mock_mail(2, E_UGCMailStatus.Claimed, false),
    }
    
    -- Act
    component:CalculateMailStats()
    component:UpdateRedDotState()
    
    -- Assert
    assert_false(component:HasRedDot(), "Should have no red dot when all claimed")
end

-- ============================================================================
-- 测试用例：邮件查找
-- ============================================================================

--- 测试：查找存在的邮件
function UGCMailboxComponent_Test.Test_FindMailByID_Found()
    -- Arrange
    local component = create_mock_component()
    local target_mail = create_mock_mail(42, E_UGCMailStatus.Unread, true)
    component.local_mail_list = {
        create_mock_mail(1, E_UGCMailStatus.Unread, false),
        target_mail,
        create_mock_mail(3, E_UGCMailStatus.Read, true),
    }
    
    -- Act
    local result = component:FindMailByID(42)
    
    -- Assert
    assert_not_nil(result, "Should find the mail")
    assert_equal(42, result.ID, "Should return correct mail")
end

--- 测试：查找不存在的邮件
function UGCMailboxComponent_Test.Test_FindMailByID_NotFound()
    -- Arrange
    local component = create_mock_component()
    component.local_mail_list = {
        create_mock_mail(1, E_UGCMailStatus.Unread, false),
        create_mock_mail(2, E_UGCMailStatus.Read, true),
    }
    
    -- Act
    local result = component:FindMailByID(999)
    
    -- Assert
    assert_nil(result, "Should return nil for non-existent mail")
end

--- 测试：空列表查找
function UGCMailboxComponent_Test.Test_FindMailByID_EmptyList()
    -- Arrange
    local component = create_mock_component()
    component.local_mail_list = {}
    
    -- Act
    local result = component:FindMailByID(1)
    
    -- Assert
    assert_nil(result, "Should return nil for empty list")
end

-- ============================================================================
-- 测试用例：获取邮件ID列表
-- ============================================================================

--- 测试：获取未读邮件ID列表
function UGCMailboxComponent_Test.Test_GetUnreadMailIDs()
    -- Arrange
    local component = create_mock_component()
    component.local_mail_list = {
        create_mock_mail(1, E_UGCMailStatus.Unread, false),
        create_mock_mail(2, E_UGCMailStatus.Read, true),
        create_mock_mail(3, E_UGCMailStatus.Unread, true),
        create_mock_mail(4, E_UGCMailStatus.Claimed, false),
    }
    
    -- Act
    local ids = component:GetUnreadMailIDs()
    
    -- Assert
    assert_table_length(2, ids, "Should have 2 unread mail IDs")
    assert_table_contains(ids, 1, "Should contain mail ID 1")
    assert_table_contains(ids, 3, "Should contain mail ID 3")
end

--- 测试：获取可领取邮件ID列表
function UGCMailboxComponent_Test.Test_GetClaimableMailIDs()
    -- Arrange
    local component = create_mock_component()
    component.local_mail_list = {
        create_mock_mail(1, E_UGCMailStatus.Unread, true),     -- 未读有附件，可领取
        create_mock_mail(2, E_UGCMailStatus.Unread, false),    -- 未读无附件，可领取
        create_mock_mail(3, E_UGCMailStatus.Read, true),       -- 已读有附件，可领取
        create_mock_mail(4, E_UGCMailStatus.Read, false),      -- 已读无附件，不可领取
        create_mock_mail(5, E_UGCMailStatus.Claimed, true),    -- 已领取，不可领取
    }
    
    -- Act
    local ids = component:GetClaimableMailIDs()
    
    -- Assert
    assert_table_length(3, ids, "Should have 3 claimable mail IDs")
    assert_table_contains(ids, 1, "Should contain mail ID 1")
    assert_table_contains(ids, 2, "Should contain mail ID 2")
    assert_table_contains(ids, 3, "Should contain mail ID 3")
end

--- 测试：获取可删除邮件ID列表
function UGCMailboxComponent_Test.Test_GetReadMailIDsWithoutAttachment()
    -- Arrange
    local component = create_mock_component()
    component.local_mail_list = {
        create_mock_mail(1, E_UGCMailStatus.Unread, true),     -- 未读，不可删除
        create_mock_mail(2, E_UGCMailStatus.Read, true),       -- 已读有附件，不可删除
        create_mock_mail(3, E_UGCMailStatus.Read, false),      -- 已读无附件，可删除
        create_mock_mail(4, E_UGCMailStatus.Claimed, true),    -- 已领取，可删除
        create_mock_mail(5, E_UGCMailStatus.Claimed, false),   -- 已领取，可删除
    }
    
    -- Act
    local ids = component:GetReadMailIDsWithoutAttachment()
    
    -- Assert
    assert_table_length(3, ids, "Should have 3 deletable mail IDs")
    assert_table_contains(ids, 3, "Should contain mail ID 3")
    assert_table_contains(ids, 4, "Should contain mail ID 4")
    assert_table_contains(ids, 5, "Should contain mail ID 5")
end

--- 测试：空列表时获取各种ID列表
function UGCMailboxComponent_Test.Test_GetMailIDs_EmptyList()
    -- Arrange
    local component = create_mock_component()
    component.local_mail_list = {}
    
    -- Act
    local unread_ids = component:GetUnreadMailIDs()
    local claimable_ids = component:GetClaimableMailIDs()
    local deletable_ids = component:GetReadMailIDsWithoutAttachment()
    
    -- Assert
    assert_table_length(0, unread_ids, "Empty list should have no unread IDs")
    assert_table_length(0, claimable_ids, "Empty list should have no claimable IDs")
    assert_table_length(0, deletable_ids, "Empty list should have no deletable IDs")
end

-- ============================================================================
-- 测试用例：邮件排序
-- ============================================================================

--- 测试：邮件按状态和时间排序
function UGCMailboxComponent_Test.Test_GetSortedMailList_ByStatusAndTime()
    -- Arrange
    local component = create_mock_component()
    local now = os.time()
    component.local_mail_list = {
        create_mock_mail(1, E_UGCMailStatus.Claimed, false, now - 100),
        create_mock_mail(2, E_UGCMailStatus.Unread, false, now - 200),
        create_mock_mail(3, E_UGCMailStatus.Read, false, now - 50),
        create_mock_mail(4, E_UGCMailStatus.Unread, false, now - 10),  -- 最新的未读
    }
    
    -- Act
    local sorted = component:GetSortedMailList()
    
    -- Assert
    assert_table_length(4, sorted, "Sorted list should have 4 items")
    -- 未读邮件应该在前面，按时间倒序
    assert_equal(4, sorted[1].ID, "First should be newest unread (ID 4)")
    assert_equal(2, sorted[2].ID, "Second should be older unread (ID 2)")
    -- 已读邮件
    assert_equal(3, sorted[3].ID, "Third should be read mail (ID 3)")
    -- 已领取邮件
    assert_equal(1, sorted[4].ID, "Fourth should be claimed mail (ID 1)")
end

--- 测试：空列表排序
function UGCMailboxComponent_Test.Test_GetSortedMailList_EmptyList()
    -- Arrange
    local component = create_mock_component()
    component.local_mail_list = {}
    
    -- Act
    local sorted = component:GetSortedMailList()
    
    -- Assert
    assert_table_length(0, sorted, "Empty list should return empty sorted list")
end

--- 测试：相同状态按时间排序
function UGCMailboxComponent_Test.Test_GetSortedMailList_SameStatusByTime()
    -- Arrange
    local component = create_mock_component()
    local now = os.time()
    component.local_mail_list = {
        create_mock_mail(1, E_UGCMailStatus.Unread, false, now - 300),
        create_mock_mail(2, E_UGCMailStatus.Unread, false, now - 100),
        create_mock_mail(3, E_UGCMailStatus.Unread, false, now - 200),
    }
    
    -- Act
    local sorted = component:GetSortedMailList()
    
    -- Assert
    assert_equal(2, sorted[1].ID, "First should be most recent (ID 2)")
    assert_equal(3, sorted[2].ID, "Second should be middle time (ID 3)")
    assert_equal(1, sorted[3].ID, "Third should be oldest (ID 1)")
end

-- ============================================================================
-- 测试用例：邮件过期检测
-- ============================================================================

--- 测试：未过期邮件
function UGCMailboxComponent_Test.Test_IsMailExpired_NotExpired()
    -- Arrange
    local component = create_mock_component()
    local current_time = Common and Common.GetCurrentTime and Common.GetCurrentTime(false) or os.time()
    local future_time = current_time + 3600  -- 1小时后过期
    local mail = create_mock_mail(1, E_UGCMailStatus.Unread, true, nil, future_time)
    
    -- Act
    local is_expired = component:IsMailExpired(mail)
    
    -- Assert
    assert_false(is_expired, "Mail with future expire time should not be expired")
end

--- 测试：已过期邮件
function UGCMailboxComponent_Test.Test_IsMailExpired_Expired()
    -- Arrange
    local component = create_mock_component()
    local current_time = Common and Common.GetCurrentTime and Common.GetCurrentTime(false) or os.time()
    local past_time = current_time - 3600  -- 1小时前已过期
    local mail = create_mock_mail(1, E_UGCMailStatus.Unread, true, nil, past_time)
    
    -- Act
    local is_expired = component:IsMailExpired(mail)
    
    -- Assert
    assert_true(is_expired, "Mail with past expire time should be expired")
end

--- 测试：无过期时间的邮件（永不过期）
function UGCMailboxComponent_Test.Test_IsMailExpired_NoExpireTime()
    -- Arrange
    local component = create_mock_component()
    local mail = create_mock_mail(1, E_UGCMailStatus.Unread, true, nil, 0)
    
    -- Act
    local is_expired = component:IsMailExpired(mail)
    
    -- Assert
    assert_false(is_expired, "Mail with 0 expire time should never expire")
end

--- 测试：获取即将过期的邮件
function UGCMailboxComponent_Test.Test_GetExpiringSoonMails()
    -- Arrange
    local component = create_mock_component()
    local current_time = Common and Common.GetCurrentTime and Common.GetCurrentTime(false) or os.time()
    local hour_12 = 12 * 3600
    local hour_36 = 36 * 3600
    
    component.local_mail_list = {
        create_mock_mail(1, E_UGCMailStatus.Unread, true, nil, current_time + hour_12),    -- 12小时后过期，即将过期
        create_mock_mail(2, E_UGCMailStatus.Read, true, nil, current_time + hour_36),      -- 36小时后过期，不算即将过期
        create_mock_mail(3, E_UGCMailStatus.Claimed, true, nil, current_time + hour_12),   -- 已领取，不算即将过期
        create_mock_mail(4, E_UGCMailStatus.Read, false, nil, 0),                          -- 无过期时间
    }
    
    -- Act
    local expiring = component:GetExpiringSoonMails()
    
    -- Assert
    assert_table_length(1, expiring, "Should have 1 expiring soon mail")
    assert_equal(1, expiring[1].ID, "Should be mail ID 1")
end

-- ============================================================================
-- 测试用例：邮件筛选
-- ============================================================================

--- 测试：筛选未读邮件
function UGCMailboxComponent_Test.Test_FilterMails_Unread()
    -- Arrange
    local component = create_mock_component()
    component.local_mail_list = {
        create_mock_mail(1, E_UGCMailStatus.Unread, true),
        create_mock_mail(2, E_UGCMailStatus.Read, true),
        create_mock_mail(3, E_UGCMailStatus.Unread, false),
        create_mock_mail(4, E_UGCMailStatus.Claimed, false),
    }
    
    -- Act
    local filtered = component:FilterMails("unread")
    
    -- Assert
    assert_table_length(2, filtered, "Should have 2 unread mails")
    assert_equal(1, filtered[1].ID, "Should contain mail ID 1")
    assert_equal(3, filtered[2].ID, "Should contain mail ID 3")
end

--- 测试：筛选已领取邮件
function UGCMailboxComponent_Test.Test_FilterMails_Claimed()
    -- Arrange
    local component = create_mock_component()
    component.local_mail_list = {
        create_mock_mail(1, E_UGCMailStatus.Unread, true),
        create_mock_mail(2, E_UGCMailStatus.Claimed, true),
        create_mock_mail(3, E_UGCMailStatus.Claimed, false),
    }
    
    -- Act
    local filtered = component:FilterMails("claimed")
    
    -- Assert
    assert_table_length(2, filtered, "Should have 2 claimed mails")
end

--- 测试：筛选有附件的邮件
function UGCMailboxComponent_Test.Test_FilterMails_HasAttachment()
    -- Arrange
    local component = create_mock_component()
    component.local_mail_list = {
        create_mock_mail(1, E_UGCMailStatus.Unread, true),
        create_mock_mail(2, E_UGCMailStatus.Read, false),
        create_mock_mail(3, E_UGCMailStatus.Claimed, true),
    }
    
    -- Act
    local filtered = component:FilterMails("has_attachment")
    
    -- Assert
    assert_table_length(2, filtered, "Should have 2 mails with attachment")
end

--- 测试：无效筛选类型
function UGCMailboxComponent_Test.Test_FilterMails_InvalidType()
    -- Arrange
    local component = create_mock_component()
    component.local_mail_list = {
        create_mock_mail(1, E_UGCMailStatus.Unread, true),
        create_mock_mail(2, E_UGCMailStatus.Read, false),
    }
    
    -- Act
    local filtered = component:FilterMails("invalid_type")
    
    -- Assert
    assert_table_length(0, filtered, "Invalid filter type should return empty list")
end

-- ============================================================================
-- 测试用例：失败原因文本
-- ============================================================================

--- 测试：获取各种失败原因文本
function UGCMailboxComponent_Test.Test_GetFailedReasonText_AllReasons()
    -- Arrange
    local component = create_mock_component()
    
    -- Act & Assert
    assert_equal("Mail not found", component:GetFailedReasonText(E_UGCMailOperationFailedReason.NotFound))
    assert_equal("Already claimed", component:GetFailedReasonText(E_UGCMailOperationFailedReason.AlreadyClaimed))
    assert_equal("Already read", component:GetFailedReasonText(E_UGCMailOperationFailedReason.AlreadyRead))
    assert_equal("Mail not read", component:GetFailedReasonText(E_UGCMailOperationFailedReason.NotRead))
    assert_equal("No attachment", component:GetFailedReasonText(E_UGCMailOperationFailedReason.NoAttachment))
    assert_equal("Mail expired", component:GetFailedReasonText(E_UGCMailOperationFailedReason.Expired))
    assert_equal("Mail revoked", component:GetFailedReasonText(E_UGCMailOperationFailedReason.Revoked))
    assert_equal("Other reason", component:GetFailedReasonText(E_UGCMailOperationFailedReason.Other))
end

--- 测试：未知失败原因
function UGCMailboxComponent_Test.Test_GetFailedReasonText_UnknownReason()
    -- Arrange
    local component = create_mock_component()
    
    -- Act
    local text = component:GetFailedReasonText(999)
    
    -- Assert
    assert_equal("Unknown error", text, "Unknown reason should return 'Unknown error'")
end

-- ============================================================================
-- 测试用例：本地缓存更新
-- ============================================================================

--- 测试：更新本地缓存
function UGCMailboxComponent_Test.Test_UpdateLocalCache_Normal()
    -- Arrange
    local component = create_mock_component()
    local mail_list = {
        create_mock_mail(1, E_UGCMailStatus.Unread, true),
        create_mock_mail(2, E_UGCMailStatus.Read, true),
    }
    
    -- Act
    component:UpdateLocalCache(mail_list)
    
    -- Assert
    assert_table_length(2, component.local_mail_list, "Should have 2 mails in cache")
    assert_equal(1, component.unread_count, "Should have 1 unread")
    assert_equal(1, component.unclaimed_count, "Should have 1 unclaimed")
    assert_true(component.has_new_mail, "Should have new mail flag")
    assert_true(component.has_claimable_mail, "Should have claimable mail flag")
end

--- 测试：更新为空列表
function UGCMailboxComponent_Test.Test_UpdateLocalCache_EmptyList()
    -- Arrange
    local component = create_mock_component()
    component.local_mail_list = {create_mock_mail(1, E_UGCMailStatus.Unread, true)}
    component.unread_count = 1
    
    -- Act
    component:UpdateLocalCache({})
    
    -- Assert
    assert_table_length(0, component.local_mail_list, "Should have empty cache")
    assert_equal(0, component.unread_count, "Should have 0 unread")
    assert_equal(0, component.unclaimed_count, "Should have 0 unclaimed")
end

--- 测试：更新为nil
function UGCMailboxComponent_Test.Test_UpdateLocalCache_Nil()
    -- Arrange
    local component = create_mock_component()
    component.local_mail_list = {create_mock_mail(1, E_UGCMailStatus.Unread, true)}
    
    -- Act
    component:UpdateLocalCache(nil)
    
    -- Assert
    assert_table_length(0, component.local_mail_list, "Should handle nil by setting empty table")
end

-- ============================================================================
-- 测试用例：边界条件
-- ============================================================================

--- 测试：大量邮件处理
function UGCMailboxComponent_Test.Test_LargeMailList()
    -- Arrange
    local component = create_mock_component()
    local large_list = {}
    for i = 1, 1000 do
        local status = i % 3  -- 循环使用三种状态
        local has_attachment = (i % 2 == 0)
        table.insert(large_list, create_mock_mail(i, status, has_attachment))
    end
    component.local_mail_list = large_list
    
    -- Act
    component:CalculateMailStats()
    
    -- Assert
    -- 1000个邮件，状态0-1-2循环，每种状态约333个
    assert_true(component.unread_count > 300, "Should have many unread mails")
    assert_true(component.unread_count < 400, "Should not exceed expected unread count")
end

--- 测试：特殊字符邮件ID
function UGCMailboxComponent_Test.Test_SpecialMailIDs()
    -- Arrange
    local component = create_mock_component()
    component.local_mail_list = {
        create_mock_mail(0, E_UGCMailStatus.Unread, true),
        create_mock_mail(-1, E_UGCMailStatus.Unread, true),
        create_mock_mail(2147483647, E_UGCMailStatus.Unread, true),  -- Max int32
    }
    
    -- Act
    local found_zero = component:FindMailByID(0)
    local found_negative = component:FindMailByID(-1)
    local found_max = component:FindMailByID(2147483647)
    
    -- Assert
    assert_not_nil(found_zero, "Should find mail with ID 0")
    assert_not_nil(found_negative, "Should find mail with negative ID")
    assert_not_nil(found_max, "Should find mail with max int ID")
end

-- ============================================================================
-- 运行测试
-- ============================================================================

--- 运行所有测试
function UGCMailboxComponent_Test.RunAllTests()
    ugcprint("============================================")
    ugcprint("UGCMailboxComponent Unit Tests")
    ugcprint("============================================")
    
    test_results.passed = 0
    test_results.failed = 0
    test_results.errors = {}
    
    -- 邮件统计测试
    run_test("Test_CalculateMailStats_EmptyList", UGCMailboxComponent_Test.Test_CalculateMailStats_EmptyList)
    run_test("Test_CalculateMailStats_OnlyUnread", UGCMailboxComponent_Test.Test_CalculateMailStats_OnlyUnread)
    run_test("Test_CalculateMailStats_WithMixedMails", UGCMailboxComponent_Test.Test_CalculateMailStats_WithMixedMails)
    run_test("Test_CalculateMailStats_AllClaimed", UGCMailboxComponent_Test.Test_CalculateMailStats_AllClaimed)
    
    -- 红点状态测试
    run_test("Test_RedDot_EmptyList", UGCMailboxComponent_Test.Test_RedDot_EmptyList)
    run_test("Test_RedDot_HasUnread", UGCMailboxComponent_Test.Test_RedDot_HasUnread)
    run_test("Test_RedDot_HasClaimable", UGCMailboxComponent_Test.Test_RedDot_HasClaimable)
    run_test("Test_RedDot_AllClaimed", UGCMailboxComponent_Test.Test_RedDot_AllClaimed)
    
    -- 邮件查找测试
    run_test("Test_FindMailByID_Found", UGCMailboxComponent_Test.Test_FindMailByID_Found)
    run_test("Test_FindMailByID_NotFound", UGCMailboxComponent_Test.Test_FindMailByID_NotFound)
    run_test("Test_FindMailByID_EmptyList", UGCMailboxComponent_Test.Test_FindMailByID_EmptyList)
    
    -- 获取邮件ID列表测试
    run_test("Test_GetUnreadMailIDs", UGCMailboxComponent_Test.Test_GetUnreadMailIDs)
    run_test("Test_GetClaimableMailIDs", UGCMailboxComponent_Test.Test_GetClaimableMailIDs)
    run_test("Test_GetReadMailIDsWithoutAttachment", UGCMailboxComponent_Test.Test_GetReadMailIDsWithoutAttachment)
    run_test("Test_GetMailIDs_EmptyList", UGCMailboxComponent_Test.Test_GetMailIDs_EmptyList)
    
    -- 邮件排序测试
    run_test("Test_GetSortedMailList_ByStatusAndTime", UGCMailboxComponent_Test.Test_GetSortedMailList_ByStatusAndTime)
    run_test("Test_GetSortedMailList_EmptyList", UGCMailboxComponent_Test.Test_GetSortedMailList_EmptyList)
    run_test("Test_GetSortedMailList_SameStatusByTime", UGCMailboxComponent_Test.Test_GetSortedMailList_SameStatusByTime)
    
    -- 邮件过期测试
    run_test("Test_IsMailExpired_NotExpired", UGCMailboxComponent_Test.Test_IsMailExpired_NotExpired)
    run_test("Test_IsMailExpired_Expired", UGCMailboxComponent_Test.Test_IsMailExpired_Expired)
    run_test("Test_IsMailExpired_NoExpireTime", UGCMailboxComponent_Test.Test_IsMailExpired_NoExpireTime)
    run_test("Test_GetExpiringSoonMails", UGCMailboxComponent_Test.Test_GetExpiringSoonMails)
    
    -- 邮件筛选测试
    run_test("Test_FilterMails_Unread", UGCMailboxComponent_Test.Test_FilterMails_Unread)
    run_test("Test_FilterMails_Claimed", UGCMailboxComponent_Test.Test_FilterMails_Claimed)
    run_test("Test_FilterMails_HasAttachment", UGCMailboxComponent_Test.Test_FilterMails_HasAttachment)
    run_test("Test_FilterMails_InvalidType", UGCMailboxComponent_Test.Test_FilterMails_InvalidType)
    
    -- 失败原因文本测试
    run_test("Test_GetFailedReasonText_AllReasons", UGCMailboxComponent_Test.Test_GetFailedReasonText_AllReasons)
    run_test("Test_GetFailedReasonText_UnknownReason", UGCMailboxComponent_Test.Test_GetFailedReasonText_UnknownReason)
    
    -- 本地缓存更新测试
    run_test("Test_UpdateLocalCache_Normal", UGCMailboxComponent_Test.Test_UpdateLocalCache_Normal)
    run_test("Test_UpdateLocalCache_EmptyList", UGCMailboxComponent_Test.Test_UpdateLocalCache_EmptyList)
    run_test("Test_UpdateLocalCache_Nil", UGCMailboxComponent_Test.Test_UpdateLocalCache_Nil)
    
    -- 边界条件测试
    run_test("Test_LargeMailList", UGCMailboxComponent_Test.Test_LargeMailList)
    run_test("Test_SpecialMailIDs", UGCMailboxComponent_Test.Test_SpecialMailIDs)
    
    -- 输出测试结果
    ugcprint("============================================")
    ugcprint(string.format("Test Results: %d passed, %d failed", test_results.passed, test_results.failed))
    ugcprint("============================================")
    
    if #test_results.errors > 0 then
        ugcprint("\nFailed Tests:")
        for _, err in ipairs(test_results.errors) do
            ugcprint(string.format("  - %s: %s", err.name, err.error))
        end
    end
    
    return test_results.failed == 0
end

--- 运行单个测试分组
---@param group_name string
function UGCMailboxComponent_Test.RunTestGroup(group_name)
    local groups = {
        stats = {
            "Test_CalculateMailStats_EmptyList",
            "Test_CalculateMailStats_OnlyUnread",
            "Test_CalculateMailStats_WithMixedMails",
            "Test_CalculateMailStats_AllClaimed",
        },
        reddot = {
            "Test_RedDot_EmptyList",
            "Test_RedDot_HasUnread",
            "Test_RedDot_HasClaimable",
            "Test_RedDot_AllClaimed",
        },
        find = {
            "Test_FindMailByID_Found",
            "Test_FindMailByID_NotFound",
            "Test_FindMailByID_EmptyList",
        },
        ids = {
            "Test_GetUnreadMailIDs",
            "Test_GetClaimableMailIDs",
            "Test_GetReadMailIDsWithoutAttachment",
            "Test_GetMailIDs_EmptyList",
        },
        sort = {
            "Test_GetSortedMailList_ByStatusAndTime",
            "Test_GetSortedMailList_EmptyList",
            "Test_GetSortedMailList_SameStatusByTime",
        },
        expire = {
            "Test_IsMailExpired_NotExpired",
            "Test_IsMailExpired_Expired",
            "Test_IsMailExpired_NoExpireTime",
            "Test_GetExpiringSoonMails",
        },
        filter = {
            "Test_FilterMails_Unread",
            "Test_FilterMails_Claimed",
            "Test_FilterMails_HasAttachment",
            "Test_FilterMails_InvalidType",
        },
    }
    
    local test_names = groups[group_name]
    if not test_names then
        ugcprint("Unknown test group: " .. group_name)
        return false
    end
    
    test_results.passed = 0
    test_results.failed = 0
    test_results.errors = {}
    
    ugcprint(string.format("Running test group: %s", group_name))
    ugcprint("--------------------------------------------")
    
    for _, name in ipairs(test_names) do
        local test_func = UGCMailboxComponent_Test[name]
        if test_func then
            run_test(name, test_func)
        end
    end
    
    ugcprint("--------------------------------------------")
    ugcprint(string.format("Group Results: %d passed, %d failed", test_results.passed, test_results.failed))
    
    return test_results.failed == 0
end

--- 获取测试结果
---@return table
function UGCMailboxComponent_Test.GetTestResults()
    return test_results
end

return UGCMailboxComponent_Test