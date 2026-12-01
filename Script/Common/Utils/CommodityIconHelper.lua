-- CommodityIconHelper.lua - 绿洲币商品「二级确认弹窗图标」统一解析
-- 职责：把 Shop 表 Texture 列（硬引用 Texture2D 对象）解析成 UGCCommoditySystem.BuyUGCCommodity2 需要的图标路径字符串。
--
-- 【为什么必须有这个模块】
-- BuyUGCCommodity2(ProductID, Icon, Desc, Count) 的 Icon 是「资产路径字符串」，不是 UObject。
-- 传空串/非法串时官方不会报错，而是静默回落成 UGCObject.ItemSmallIcon ——
-- 于是自定义确认弹窗（直接把 Texture 对象塞进 Brush 的 ResourceObject）和官方二级确认弹窗
-- 会显示两张完全不同的图：
--   Shop.YJTGK「永久托管特权」 → 自定义弹窗=紫卡 TuPian/ShanDian/DaoJu/DJ9，官方弹窗=黄箱 80%（UGCObject 小图标）。
--
-- 【旧实现的坑】
-- 4 个 QueRen 变体统一用 `string.match(tostring(texObj), " ([%S]+) @")` 从对象描述串里抠路径，
-- 这依赖 tostring 必须输出 "ud_object[Texture2D /x/y/z.Z @0x...]" 这一种格式，格式一变就静默拿到 ""。
-- 且失败时没有任何报错，只有官方弹窗默默换成配置图 —— 这就是本次「商品图片不一致」的直接成因。
--
-- 【官方口径参考】
-- ExtendResource/ShopV2/OfficialPackage/Script/Common/Common.lua:271
--   ObjectData.ItemIcon = KismetSystemLibrary.BreakSoftObjectPath(Data["ItemSmallIcon"]);
--   → ShopV2_CommonButton_UIBP.lua:102  UGCCommoditySystem.BuyUGCCommodity2(self.ProductID, ObjectData.ItemIcon, ...)
-- 即官方同样是用「路径字符串」喂 Icon。本项目 Shop 表存的是硬引用对象，因此用引擎的 GetPathName 系列取串。

local CommodityIconHelper = {}

-- 资产路径兜底提取模式：匹配 "/xxx/yyy/zzz.Name" 形式（允许 - 与数字，UGC 资源名常见）
local ASSET_PATH_PATTERN = "([/%w_%-]+/[%w_/%.%-]+%.[%w_]+)"

-- 工程挂载名归一化：
-- 运行时对象路径可能带 UGC 工程 ID 前缀（/5202828664660827002/...），
-- 但客户端日志里唯一被验证能真正加载的形式是工程短名 ——
--   UImage::SetBrushImageReferenceWithColor[/pet_paradise/Asset/PhotoUI/CardOfReward/MonthCard.MonthCard]
--   → 紧接着 UImage::OnAsyncLoadAssetComplete OK ImageSize[128.000000,128.000000]
-- 官方二级确认弹窗若拿到加载不了的路径同样会静默回落配置图，所以这里统一换成短名。
local UGC_PROJECT_ID = "5202828664660827002" -- 本工程 UGC ID（打包后的资产挂载名）
local PROJECT_MOUNT_NAME = "pet_paradise"     -- 本工程短名（编辑器与打包后均可用）

--- 把 UGC 工程 ID 前缀归一化成工程短名；已是短名或其它路径则原样返回
---@param path string 资产路径
---@return string 归一化后的资产路径
local function NormalizeProjectMount(path)
    if type(path) ~= "string" or path == "" then
        return ""
    end
    return (string.gsub(path, "^/" .. UGC_PROJECT_ID .. "/", "/" .. PROJECT_MOUNT_NAME .. "/", 1))
end

-- 取对象路径的候选手段：按可靠性排序，逐个 pcall 尝试，第一个成功且像资产路径的胜出。
-- UE.GetPathName / UE.LuaGetPathName 是官方在脚本开发指南里点名支持的入口；
-- KismetSystemLibrary.GetPathName 与 UObject:GetPathName 作为等价兜底（部分绑定只导出其中一个）。
local PATH_GETTERS = {
    function(target) return UE.GetPathName(target) end,
    function(target) return UE.LuaGetPathName(target) end,
    function(target) return KismetSystemLibrary.GetPathName(target) end,
    function(target) return UKismetSystemLibrary.GetPathName(target) end,
    function(target) return target:GetPathName() end,
}

--- 判断字符串是否是可用的资产路径：必须带目录分隔符，且带 ".AssetName" 后缀
---@param value any 待判断的值
---@return boolean 是否像资产路径
local function LooksLikeAssetPath(value)
    if type(value) ~= "string" or value == "" then
        return false
    end
    if string.find(value, "/", 1, true) == nil then
        return false
    end
    return string.find(value, "%.", 1, false) ~= nil
end

--- 清洗路径字符串：从「对象描述串」里抠出纯资产路径，去掉类型前缀与 @0x 地址尾巴
---@param raw any 原始值（可能是 "Texture2D /x/y/z.Z @0x1234" 这类描述串）
---@return string 资产路径；无法识别时返回 ""
local function SanitizePath(raw)
    if type(raw) ~= "string" or raw == "" then
        return ""
    end
    local text = raw
    -- 描述串里夹着路径时优先按模式抠出来；纯路径本身也能被该模式整体命中
    local extracted = string.match(text, ASSET_PATH_PATTERN)
    if extracted ~= nil then
        text = extracted
    end
    -- 去掉可能残留的空白尾巴（例如 "@0x0000012345..."）
    text = string.match(text, "^%s*(%S+)") or ""
    if LooksLikeAssetPath(text) then
        return text
    end
    return ""
end

--- 从 Texture 对象 / 路径字符串 / 软引用结构解析出可传给 BuyUGCCommodity2 的 Icon 路径
--- 解析顺序：字符串直通 → FSoftObjectPath 结构 → 引擎 GetPathName 系列 → tostring 描述串兜底
---@param texture any Shop 表 Texture 列（Texture2D 对象 / 路径字符串 / 软引用结构）
---@return string iconPath 资产路径；解析失败返回 ""（调用方应传 nil 让官方回落配置图标）
function CommodityIconHelper.ResolveTexturePath(texture)
    if texture == nil then
        return ""
    end

    -- 1) 已经是路径字符串（ShanDian_FL 这类硬编码图标走这里）
    if type(texture) == "string" then
        return NormalizeProjectMount(SanitizePath(texture))
    end

    -- 2) 软引用结构（FSoftObjectPath）：AssetPathName 是主路径，SubPathString 一般留空
    if type(texture) == "table" then
        local assetPath = texture.AssetPathName or texture.Path or ""
        local subPath = texture.SubPathString or ""
        local combined = SanitizePath(assetPath)
        if combined ~= "" and type(subPath) == "string" and subPath ~= "" then
            combined = combined .. subPath
        end
        return NormalizeProjectMount(combined)
    end

    if type(texture) ~= "userdata" then
        return ""
    end

    -- 3) 引擎导出的路径接口：拿到的是运行时对象路径，形态必然可被引擎解析
    for _, getter in ipairs(PATH_GETTERS) do
        local ok, raw = pcall(getter, texture)
        if ok then
            local resolved = SanitizePath(raw)
            if resolved ~= "" then
                return NormalizeProjectMount(resolved)
            end
        end
    end

    -- 4) 最后兜底：对象描述串（旧实现的唯一手段，格式不稳定，仅作保底）
    return NormalizeProjectMount(SanitizePath(tostring(texture)))
end

--- 统一的绿洲币购买入口：负责解析 Icon、打诊断日志、并保证不把空串塞给官方
--- Icon 传空串会让官方画出空图/回落配置；传 nil 才会走官方「使用配置图标」的正规分支。
---@param productID number 商品ID（Shop 表 ItemID）
---@param textureOrPath any Shop 表 Texture 列或已写死的路径字符串
---@param desc string 商品描述
---@param count number|nil 购买数量（默认 1）
---@param logTag string|nil 调用来源标识，用于日志定位（例如 "QueRen"、"ShanDian_FL_Month"）
---@return string iconPath 实际传给官方的图标路径（"" 表示回落官方配置）
function CommodityIconHelper.Buy(productID, textureOrPath, desc, count, logTag)
    local iconPath = CommodityIconHelper.ResolveTexturePath(textureOrPath)
    -- 空串不是合法资产路径：官方会画出空白图标，必须降级成 nil 走配置回落
    local iconArg = iconPath ~= "" and iconPath or nil
    ugcprint("【CommodityIconHelper+Buy】关键数据: 发起绿洲币购买, Tag=" .. tostring(logTag) .. ", ProductID=" .. tostring(productID) .. ", Icon=" .. tostring(iconArg) .. ", Count=" .. tostring(count or 1) .. ", 原始类型=" .. type(textureOrPath))
    if iconArg == nil then
        -- 这里必须显式告警：说明 Shop 表 Texture 没配或解析失败，官方弹窗会显示 UGCObject 小图标，与自定义弹窗不一致
        ugcprint("【CommodityIconHelper+Buy】警告: 商品图标路径解析失败，二级确认弹窗将回落 UGCObject.ItemSmallIcon, Tag=" .. tostring(logTag) .. ", ProductID=" .. tostring(productID) .. ", 原始值=" .. tostring(textureOrPath))
    end
    UGCCommoditySystem.BuyUGCCommodity2(productID, iconArg, desc, count or 1)
    return iconPath
end

return CommodityIconHelper
