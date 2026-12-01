---@class ShopV2Component_C:ActorComponent
---@field ShowTestButton bool
---@field MainUIClassPath FSoftClassPath
---@field TestButtonPath FSoftClassPath
---@field ItemQualityTablePath FSoftObjectPath
--Edit Below--

-- PIE.CheckLua 校验阶段 UGCGameSystem.UGCRequire 尚未挂载，顶层直接调用会让本文件校验失败并弹框
if UGCGameSystem and UGCGameSystem.UGCRequire then
    UGCGameSystem.UGCRequire("ExtendResource.ShopV2.OfficialPackage." .. "Script.ShopV2.ShopV2Manager");
end
-- PIE.CheckLua 校验阶段 UGCGameSystem.UGCRequire 尚未挂载，顶层直接调用会让本文件校验失败并弹框
if UGCGameSystem and UGCGameSystem.UGCRequire then
    UGCGameSystem.UGCRequire("ExtendResource.ShopV2.OfficialPackage." .. "Script.Common.Common");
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

local ShopV2Component = {}

function ShopV2Component:ReceiveBeginPlay()
    
    ShopV2Manager:RegisterComponentClass(GameplayStatics.GetObjectClass(self));

    if KismetSystemLibrary.BreakSoftObjectPath(self.ItemQualityTablePath) ~= "" then
        Common.LoadObjectWithSoftPathAsync(self.ItemQualityTablePath, 
            function (Asset)
                if self ~= nil then
                    self:ReadItemQualityTable();
                end
            end
        );
    end

    if self:GetOwner():HasAuthority() == false then
        self:InitShopUI();
    end
end

function ShopV2Component:ReceiveEndPlay()
    
end

function ShopV2Component:InitShopUI()

    Common.LoadObjectWithSoftPathAsync(self.MainUIClassPath, 
        function (MainUIClass)
            if self == nil or MainUIClass == nil then
                ugcprint("[ShopV2Component:InitShopUI] MainUIClass load failed");
                return;
            end

            local MainUI = UserWidget.NewWidgetObjectBP(self:GetOwner(), MainUIClass);
            MainUI:AddToViewport(10050);
            MainUI:SetVisibility(ESlateVisibility.Collapsed);
        end
    );

    if self.ShowTestButton == true then
        Common.LoadObjectWithSoftPathAsync(self.TestButtonPath, 
            function (ButtonClass)
                if self == nil or ButtonClass == nil then
                    ugcprint("[ShopV2Component:InitShopUI] TestButtonClass load failed");
                    return;
                end
                
                local Button = UserWidget.NewWidgetObjectBP(self:GetOwner(), ButtonClass);
                Button:AddToViewport(10000);
            end
        );
    end
end

function ShopV2Component:ReadItemQualityTable()
    
    ugcprint("[ShopV2Component:ReadItemQualityTable] Start read item quality rank");
    ShopV2Manager.ItemQuality = {};

    if self.ItemQualityTablePath == nil then
        ugcprint("[ShopV2Component:ReadItemQualityTable] ItemQualityTablePath is nil");
        return;
    end

    local Path = Common.GetDataTablePath(self.ItemQualityTablePath);
    if Path == "" then
        ugcprint("[ShopV2Component:ReadItemQualityTable] ItemQualityTablePath is empty");
        return;
    end

    local Table = UGCGameSystem.GetTableData(Common.GetDataTablePath(self.ItemQualityTablePath));
    if Table then
        for _, Data in pairs(Table) do
            ShopV2Manager.ItemQuality[Data.ItemID] = Data.QualityRank;
        end
    else
        ugcprint("[ShopV2Component:ReadItemQualityTable] Table is nil");
    end
end

return ShopV2Component
