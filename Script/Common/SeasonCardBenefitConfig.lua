-- 季卡（打工季卡）权益集中配置：离线托管时长与打工专属特效。
-- 所有玩法数值与资源路径只在本表维护，业务脚本通过下方 Get 系列函数读取。
local SeasonCardBenefitConfig = {
    -- 季卡每日发放的完美打工卡物品ID
    DailyPerfectWorkCardItemID = 8310013,
    -- 季卡每日赠送的离线托管时长（小时），按日累加，可与托管卡叠加
    DailyOfflineIncomeHours = 8,
    -- 季卡在商城「商品详情」里展示的权益文案。
    -- 【项1】硬约束：物品/商品描述不得超过 60 个字符（超限会在商城内截断或校验报错）。
    -- 本文案必须与配置表 UGCObject 行 1021 的 ItemDesc 保持同一口径，且必须显式包含每日奖励条目
    -- （每日 1 张完美打工卡 + 每日离线托管时长），否则商城季卡详情会像本轮缺陷一样漏掉每日奖励。
    -- 当前长度 48 字符（上限 60）。
    ShopDetailText = "打工收益卡+高级托管卡各1；收益永久+50%、经验+60%；每日送完美打工卡1张+离线托管8小时",
    -- 商品描述字符数上限（配置表与 UI 共用口径，按 UTF-8 字符数计，不按字节）
    MaxDetailTextLength = 60,
    -- 季卡打工专属特效资源路径（工程内相对路径）
    WorkEffectAssetPath = "Asset/Particles/texiao.texiao",
    -- 专属特效加载失败时的回退粒子路径，保证季卡玩家仍有打工表现
    WorkEffectFallbackAssetPath = "Asset/Particles/Work.Work",
    -- 专属特效是否吸附到宠物脚底（包围盒底部）：true 时用「宠物包围盒底部世界Z - 根组件世界Z」动态补偿 Z。
    -- 2026-09-17 实测改为 false：客户端在 RPC_StartWork 时机读到的 GetActorBounds/K2_GetActorLocation 是无效常量
    -- （不同宠物、不同时段都返回 petWorldZ=-1178.12 / bottomWorldZ=-1558.12，与服务端打工落点 targetZ≈104 相差 1600+cm），
    -- 直接用它算脚底会把特效扔到地下导致完全看不见。
    -- 现主路径：服务端在打工落点对齐后自己算脚底偏移，经 RPC_SetSeasonCardFeetOffset 下发给客户端（见 Pet.lua）；
    -- 本开关为 false 表示「服务端偏移也不可用时」不再退回客户端自算，而是用下方 WorkEffectLocationOffset 固定偏移。
    WorkEffectAttachToFeet = false,
    -- 脚底基础上再抬升的高度（厘米），用于避免特效被地面完全遮挡，0 表示正好贴脚底
    WorkEffectFeetLiftZ = 0,
    -- 专属特效相对宠物根组件的位置偏移（厘米）：Z 仅在「服务端偏移不可用」时作为降级值生效。
    -- Z=-120 取自同工程跟随宠物特效（AlpaceA.lua）的实测挂点值：宠物根组件原点在身体偏上位置，
    -- 0 会把特效留在头顶；-120 可落到宠物下部。服务端偏移正常时该值不参与计算。
    WorkEffectLocationOffset = { X = 0, Y = 0, Z = -90 },
    -- 专属特效相对宠物根组件的旋转偏移（度）
    WorkEffectRotation = { X = 0, Y = 0, Z = 0 },
    -- 专属特效缩放：2026-09-17 用户确认为 2 倍（原始尺寸翻倍），并要求特效落在宠物脚下；
    -- 该值只在本表维护，禁止在业务脚本内硬编码。
    WorkEffectScale = { X = 2, Y = 2, Z = 2 },
}

--- 读取季卡每日发放的完美打工卡物品ID
--- @return number 物品ID，异常时回退 8310013
function SeasonCardBenefitConfig.GetDailyPerfectWorkCardItemID()
    local itemID = tonumber(SeasonCardBenefitConfig.DailyPerfectWorkCardItemID)
    if not itemID or itemID <= 0 then
        return 8310013
    end
    return itemID
end

--- 读取季卡每日赠送的离线托管时长
--- @return number 托管小时数，异常时回退 8
function SeasonCardBenefitConfig.GetDailyOfflineIncomeHours()
    local hours = tonumber(SeasonCardBenefitConfig.DailyOfflineIncomeHours)
    if not hours or hours < 0 then
        return 8
    end
    return hours
end

--- 读取季卡在商城商品详情里展示的权益文案
--- 硬约束：配置值与兜底值都必须 <= MaxDetailTextLength(60) 个字符，超限只告警不改写内容
--- @return string 商品详情文案，配置异常时回退到同口径内置文案，绝不返回空串
function SeasonCardBenefitConfig.GetShopDetailText()
    local text = SeasonCardBenefitConfig.ShopDetailText
    if type(text) ~= "string" or text == "" then
        text = "打工收益卡+高级托管卡各1；收益永久+50%、经验+60%；每日送完美打工卡1张+离线托管8小时"
        ugcprint("【SeasonCardBenefitConfig+GetShopDetailText】分支: ShopDetailText 配置缺失，已回退内置文案")
    end
    local maxLen = tonumber(SeasonCardBenefitConfig.MaxDetailTextLength) or 60 -- 商品描述字符数上限
    local byteLen = #text -- 描述字节数（Lua 的 # 返回字节数，仅用于日志诊断）
    -- 中文文案按字节判断会把 48 字符（118 字节）误判为超限并每次读商城都误报；
    -- 这里用「总字节数 - UTF-8 续接字节数」得到真实字符数，不依赖 utf8 库。
    -- 注意：gsub 的第二个返回值是**续接字节的个数**（本串为 70），不是字符数，必须再相减；
    -- 历史实现直接把 70 当字符数与上限 60 比较，导致每次打开季卡购买都误报「超过 60 字符上限」。
    local contLen = select(2, text:gsub("[\128-\191]", "")) -- UTF-8 续接字节个数（3 字节汉字贡献 2 个）
    local charLen = byteLen - contLen                     -- 描述字符数（= ASCII 字节 + 汉字个数）
    if charLen > maxLen then
        ugcprint(string.format(
            "【SeasonCardBenefitConfig+GetShopDetailText】错误: 商品描述超过 %d 字符上限, 实际字符=%d(字节=%d), text=%s",
            maxLen, charLen, byteLen, text))
    end
    return text
end

--- 读取季卡打工专属特效资源路径
--- @return string 工程内相对资源路径，异常时回退 Work 粒子
function SeasonCardBenefitConfig.GetWorkEffectAssetPath()
    local assetPath = SeasonCardBenefitConfig.WorkEffectAssetPath
    if type(assetPath) ~= "string" or assetPath == "" then
        return "Asset/Particles/Work.Work"
    end
    return assetPath
end

--- 读取季卡打工专属特效的回退资源路径
--- @return string 工程内相对资源路径，异常时回退 Work 粒子
function SeasonCardBenefitConfig.GetWorkEffectFallbackAssetPath()
    local assetPath = SeasonCardBenefitConfig.WorkEffectFallbackAssetPath
    if type(assetPath) ~= "string" or assetPath == "" then
        return "Asset/Particles/Work.Work"
    end
    return assetPath
end

--- 读取季卡打工专属特效是否吸附到宠物脚底
--- @return boolean true=按宠物包围盒底部动态补偿 Z；false=只用固定位置偏移
function SeasonCardBenefitConfig.IsWorkEffectAttachToFeet()
    return SeasonCardBenefitConfig.WorkEffectAttachToFeet ~= false
end

--- 读取季卡打工专属特效在脚底基础上再抬升的高度（厘米）
--- @return number 抬升高度，异常时回退 0
function SeasonCardBenefitConfig.GetWorkEffectFeetLiftZ()
    local liftZ = tonumber(SeasonCardBenefitConfig.WorkEffectFeetLiftZ)
    if not liftZ then
        return 0
    end
    return liftZ
end

--- 读取季卡打工专属特效的挂点参数（位置/旋转/缩放）
--- @return table, table, table 位置偏移、旋转偏移、缩放
function SeasonCardBenefitConfig.GetWorkEffectTransform()
    local location = SeasonCardBenefitConfig.WorkEffectLocationOffset
    local rotation = SeasonCardBenefitConfig.WorkEffectRotation
    local scale = SeasonCardBenefitConfig.WorkEffectScale
    if type(location) ~= "table" then
        location = { X = 0, Y = 0, Z = 0 }
    end
    if type(rotation) ~= "table" then
        rotation = { X = 0, Y = 0, Z = 0 }
    end
    if type(scale) ~= "table" then
        scale = { X = 1, Y = 1, Z = 1 }
    end
    return location, rotation, scale
end

return SeasonCardBenefitConfig
