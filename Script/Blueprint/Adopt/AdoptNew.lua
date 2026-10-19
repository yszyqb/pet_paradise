---@class AdoptNew_C:StaticMeshActor
---@field Box UBoxComponent
---@field StaticMesh UStaticMeshComponent
--Edit Below--
local AdoptNew = {}
local UIUtils = require("Script.Common.UI.UIUtils")

local function GetLocalOverlapController(OtherActor)
    if not OtherActor then
        return nil
    end
    local ok, controller = pcall(function()
        return UGCGameSystem.GetPlayerControllerByPlayerPawn(OtherActor)
    end)
    if not ok or not controller then
        return nil
    end
    local localController = UGCGameSystem.GetLocalPlayerController()
    if localController and controller ~= localController then
        return nil
    end
    return controller
end

function AdoptNew:ReceiveBeginPlay()
    AdoptNew.SuperClass.ReceiveBeginPlay(self)
    self._AdoptUI = nil
end

--[[
function AdoptNew:ReceiveTick(DeltaTime)
    AdoptNew.SuperClass.ReceiveTick(self, DeltaTime)
end
--]]

--[[
function AdoptNew:ReceiveEndPlay()
    AdoptNew.SuperClass.ReceiveEndPlay(self) 
end
--]]

--[[
function AdoptNew:GetReplicatedProperties()
    return
end
--]]

--[[
function AdoptNew:GetAvailableServerRPCs()
    return
end
--]]

-- [Editor Generated Lua] function define Begin:
function AdoptNew:LuaInit()
	if self.bInitDoOnce then
		return;
	end
	self.bInitDoOnce = true;
	-- [Editor Generated Lua] BindingProperty Begin:
	-- [Editor Generated Lua] BindingProperty End;
	
	-- [Editor Generated Lua] BindingEvent Begin:
	self.Box.OnComponentBeginOverlap:Add(self.Box_OnComponentBeginOverlap, self);
	self.Box.OnComponentEndOverlap:Add(self.Box_OnComponentEndOverlap, self);
	-- [Editor Generated Lua] BindingEvent End;
end

function AdoptNew:Box_OnComponentBeginOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex, bFromSweep, SweepResult)
    if self:HasAuthority() == true then
        return nil
    end
    local PlayerController = GetLocalOverlapController(OtherActor)
    if not PlayerController then
        return nil
    end

    if self._AdoptUI and UIUtils:IsWidgetValid(self._AdoptUI) then
        UGCWidgetManagerSystem.ShowWidget(self._AdoptUI)
        return nil
    end

    local PetAdoptUIClass = UE.LoadClass(UGCGameSystem.GetUGCResourcesFullPath("Asset/UI/linyanann.linyanann_C"))
    if not PetAdoptUIClass then
        ugcprint("[AdoptNew+Box_OnComponentBeginOverlap] 错误: 无法加载领养UI类")
        return nil
    end
    local PetAdoptUI = UserWidget.NewWidgetObjectBP(PlayerController, PetAdoptUIClass)
    if not PetAdoptUI then
        ugcprint("[AdoptNew+Box_OnComponentBeginOverlap] 错误: 无法创建领养UI实例")
        return nil
    end
    self._AdoptUI = PetAdoptUI
    PetAdoptUI:AddToViewport(1000)
    return nil;
end

function AdoptNew:Box_OnComponentEndOverlap(OverlappedComponent, OtherActor, OtherComp, OtherBodyIndex)
    if self:HasAuthority() == true then
        return nil
    end
    if self._AdoptUI and UIUtils:IsWidgetValid(self._AdoptUI) then
        UGCWidgetManagerSystem.HideWidget(self._AdoptUI)
    end
    return nil;
end

-- [Editor Generated Lua] function define End;

return AdoptNew
