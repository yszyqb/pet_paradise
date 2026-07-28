---@class PetState_C:UUserWidget
---@field Image_200 UImage
---@field Image_271 UImage
---@field Image_335 UImage
---@field Image_425 UImage
---@field ProgressBar_222 UProgressBar
---@field ProgressBar_223 UProgressBar
---@field ProgressBar_224 UProgressBar
---@field ProgressBar_225 UProgressBar
---@field TextBlock_217 UTextBlock
---@field TextBlock_317 UTextBlock
--Edit Below--
local PetState = { bInitDoOnce = false } 


function PetState:Construct()
	self.TextBlock_217:BindingProperty("Text", self.TextBlock_217_Text, self);
	self.ProgressBar_225:BindingProperty("Percent", self.ProgressBar_225_Percent, self);
	self.ProgressBar_222:BindingProperty("Percent", self.ProgressBar_222_Percent, self);
	self.ProgressBar_223:BindingProperty("Percent", self.ProgressBar_223_Percent, self);
	self.ProgressBar_224:BindingProperty("Percent", self.ProgressBar_224_Percent, self);
	self.Image_425:BindingProperty("Brush", self.Image_425_Brush, self);
	self.TextBlock_317:BindingProperty("Text", self.TextBlock_317_Text, self);
	self:LuaInit();
	 local PlayerControllers = UGCGameSystem.GetLocalPlayerController()
	 PetState= PlayerControllers.PetState
end

function PetState:InitData(DataTable)
	 ugcprint("InitData called, ItemID:" .. tostring(DataTable.ItemID))
    local weakSelf = WeakObjectPtr(self)
    local ItemID = DataTable.ItemDefineID.TypeSpecificID
    UGCObjectUtility.AsyncLoadObjectBySoftPath(
        UGCItemSystemV2.GetItemIconTextureV2(ItemID),
        function(LoadedTexture)
            if weakSelf:IsValid() and LoadedTexture then
                weakSelf:Get().Image_425:SetBrushFromTexture(LoadedTexture, true)
            end
        end
    )
	self.TextBlock_217:BindingProperty("Text", self.TextBlock_217_Text, self);
	self.ProgressBar_225:BindingProperty("Percent", self.ProgressBar_225_Percent, self);
	self.ProgressBar_222:BindingProperty("Percent", self.ProgressBar_222_Percent, self);
	self.ProgressBar_223:BindingProperty("Percent", self.ProgressBar_223_Percent, self);
	self.ProgressBar_224:BindingProperty("Percent", self.ProgressBar_224_Percent, self);
	self.Image_425:BindingProperty("Brush", self.Image_425_Brush, self);
	self.TextBlock_317:BindingProperty("Text", self.TextBlock_317_Text, self);
end
-- function PetState:Tick(MyGeometry, InDeltaTime)

-- end

-- function PetState:Destruct()

-- end

-- [Editor Generated Lua] function define Begin:


function PetState:TextBlock_217_Text(ReturnValue)

	return "SDAWS";
end

function PetState:ProgressBar_225_Percent(ReturnValue)

	return 0.5;
end

function PetState:ProgressBar_222_Percent(ReturnValue)
	return 20;
end

function PetState:ProgressBar_223_Percent(ReturnValue)
	return 0.6;
end

function PetState:ProgressBar_224_Percent(ReturnValue)
	return 0.8;
end

-- function PetState:Image_425_Brush(ReturnValue)
    -- local IconPath = UGCGameSystem.GetUGCResourcesFullPath('Asset/PhotoUI/Currency/BackPack_Currency.BackPack_Currency')
    -- local Texture = UGCObjectUtility.LoadObject(IconPath)
    -- return {
    --     ResourceObject = Texture,
    --     ImageSize = { X=100, Y=100 }
    -- }
-- end

function PetState:TextBlock_317_Text(ReturnValue)
	return "SDW";
end

-- [Editor Generated Lua] function define End;

return PetState