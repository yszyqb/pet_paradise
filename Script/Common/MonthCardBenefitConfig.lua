-- 月卡（打工月卡）权益集中配置：商城「商品详情」文案。
-- 与季卡 SeasonCardBenefitConfig 同构：商城购买弹窗通过 GetShopDetailText() 读取，业务脚本不再就地硬编码。
--
-- 硬约束：本文案必须与 Script/gamemode/PlayerGetMSCard.lua 的实际发放口径保持一致——
--   购买礼包 MONTHLY_CARD_PURCHASE_ITEMS = 8310012 打工翻倍卡×1 + 8310005 基础托管卡×1
--   每日奖励 MONTHLY_CARD_DAILY_ITEM_ID = 8310009 全能营养剂×1
-- 文案与发放脱节会让玩家看到未承诺的奖励、或承诺了却不发（2026-10-19 月卡「购买不到账/缺一张翻倍卡」事故即同源问题）。
-- 同时必须与配置表 UGCObject 行 1020 的 ItemDesc 保持同一口径（与季卡 1021 的维护方式一致）。
local MonthCardBenefitConfig = {
    -- 月卡在商城「商品详情」里展示的权益文案。
    --
    -- 硬约束：物品/商品描述不得超过 MaxDetailTextLength(60) 个字符（超限会在商城内截断或校验报错）。
    -- 当前长度 54 字符（UTF-8 中文按字符计，不按字节）。
    ShopDetailText = "打工翻倍卡与基础托管卡各1，打工收益永久 + 20%，经验永久 + 30%;每日可免费领取 1 次全能营养剂",
    -- 商品描述字符数上限（配置表与 UI 共用口径，按 UTF-8 字符数计，不按字节）
    MaxDetailTextLength = 60,
    -- 配置缺失时的兜底文案，必须与 ShopDetailText 同口径且同样不超过上限
    FallbackShopDetailText = "打工翻倍卡与基础托管卡各1，打工收益永久 + 20%，经验永久 + 30%;每日可免费领取 1 次全能营养剂",
}

--- 读取月卡在商城商品详情里展示的权益文案
--- 硬约束：配置值与兜底值都必须 <= MaxDetailTextLength(60) 个字符，超限只告警不改写内容
--- @return string 商品详情文案，配置异常时回退到同口径内置文案，绝不返回空串
function MonthCardBenefitConfig.GetShopDetailText()
    local text = MonthCardBenefitConfig.ShopDetailText
    if type(text) ~= "string" or text == "" then
        text = MonthCardBenefitConfig.FallbackShopDetailText
        ugcprint("【MonthCardBenefitConfig+GetShopDetailText】分支: ShopDetailText 配置缺失，已回退内置文案")
    end
    if type(text) ~= "string" or text == "" then
        -- 兜底本身也被误删时，返回最小可用文案，避免商城调用收到 nil 导致购买弹窗文案为空
        text = "打工翻倍卡与基础托管卡各1，打工收益永久 + 20%，经验永久 + 30%;每日可免费领取 1 次全能营养剂"
    end
    local maxLen = tonumber(MonthCardBenefitConfig.MaxDetailTextLength) or 60 -- 商品描述字符数上限
    local byteLen = #text -- 描述字节数（Lua 的 # 返回字节数，仅用于日志诊断）
    -- 中文文案按字节判断会把 54 字符误判为超限并每次读商城都误报；
    -- 这里用「总字节数 - UTF-8 续接字节数」得到真实字符数，不依赖 utf8 库。
    -- 注意：gsub 的第二个返回值是**续接字节的个数**，不是字符数，必须再相减。
    local contLen = select(2, text:gsub("[\128-\191]", "")) -- UTF-8 续接字节个数（3 字节汉字贡献 2 个）
    local charLen = byteLen - contLen                     -- 描述字符数（= ASCII 字节 + 汉字个数）
    if charLen > maxLen then
        ugcprint(string.format(
            "【MonthCardBenefitConfig+GetShopDetailText】错误: 商品描述超过 %d 字符上限, 实际字符=%d(字节=%d), text=%s",
            maxLen, charLen, byteLen, text))
    end
    return text
end

return MonthCardBenefitConfig
