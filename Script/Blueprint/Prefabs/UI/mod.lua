---@field HealthPreDeductFillImage FSlateBrush
local MonsterHealthBar = 
{
    bInitDoOnce = false
}

function MonsterHealthBar:PreConstruct(IsDesignTime)
    self:SetShowName(self.IsShowName)
    self:SetShowBlood(self.IsShowBloodNum)
    self:SetBuffItems()
    self:SetBloodText(10, 1000)
    local PersistComponent = UGCPersistEffectSystem.GetPersistBaseComponentByContent(self.OwnerCharacter)
    if PersistComponent then
        GMP.ObjectMessage.BindUObject(PersistComponent,"UGC.PersistEffect.ApplyPersistEffect", self, self.OnPersistEffectChange)  
        GMP.ObjectMessage.BindUObject(PersistComponent,"UGC.PersistEffect.UnApplyPersistEffect", self, self.OnPersistEffectChange)
    end
end

function MonsterHealthBar:OnPersistEffectChange(Effect)
    local Cls = UGCObjectUtility.LoadClass('/Script/ShadowTrackerExtra.PersistEffectBuff')
    if UGCObjectUtility.IsA(Effect, Cls) then
        local PersistComponent = UGCPersistEffectSystem.GetPersistBaseComponentByContent(self.OwnerCharacter)
        self:SetBuffs(PersistComponent)
    end
end

function MonsterHealthBar:Construct()
    self:LuaInit()
    self.bCanEverTick = true

    if self.isShowName then
        self.CanvasPanel_5:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
    else
        self.CanvasPanel_5:SetVisibility(ESlateVisibility.Collapsed)    
    end

    if self.IsShowBloodNum then
        self:SetBloodNumVisibility(ESlateVisibility.SelfHitTestInvisible)
    else
        self:SetBloodNumVisibility(ESlateVisibility.Collapsed)
    end

    self.UGC_ReuseList2_AttrBar.OnAfterNewItem:Add(self.UGC_ReuseList2_AttrBar_OnAfterNewItem, self)
end

function MonsterHealthBar:Destruct()
    GMP.Unbind("UGC.PersistEffect.ApplyPersistEffect", self)
    GMP.Unbind("UGC.PersistEffect.UnApplyPersistEffect", self)
    if UGCTimerUtility.IsLuaTimerExistByName("Monster_Healthbar_timer") then
		UGCTimerUtility.RemoveLuaTimerByName("Monster_Healthbar_timer")
	end
end

function MonsterHealthBar:LuaInit()
    -- logD("MonsterHealthBar:LuaInit")
    if self.bInitDoOnce then
        return
    end
    self.bInitDoOnce = true

    self.DurationEveryPiece = 0.2   -- 每段动画持续时间
    self.LastTimeRatioValue = 1.0   -- 上一次虚条的刻度
    self.NeedTick = false           -- 是否需要Tick
    self.TotalPieceTime = 0.0       -- Tick中已经累计的时间
    self.PreDeductPercent = 1.0     -- 虚条预扣除百分比

    self.CurPercent = 0.0           -- 当前血量 / 最大血量

    self.UGC_ReuseList2_AttrBar:Reload(#self.GameAttributeFillImageMap)
    self:UpdateColor()
end

function MonsterHealthBar:Event_InitParam()
    ---@field SetStateWidgetPanel fun(InScreenPanel:UWidget,OutScreenPanel:UWidget,InArrowWidget:UWidget,InDistanPanel:UWidget,InDistanText:UTextBlock)
    self:SetStateWidgetPanel(self.InScreenPnl, self.OutScreenPnl, self.CanvasPanel_Arrow, nil, nil)
    print("[MonsterHealthBar] Event_InitParam")
end

function MonsterHealthBar:Event_UpdateOutScreen(IsOutScreen)
    self.TextBlock_PlayInfo:SetVisibility(IsOutScreen and ESlateVisibility.Collapsed or ESlateVisibility.SelfHitTestInvisible)
    self.Image_Icon:SetVisibility(IsOutScreen and ESlateVisibility.SelfHitTestInvisible or ESlateVisibility.Collapsed)
    print("[MonsterHealthBar] Event_UpdateOutScreen - Simplified logic")
end

function MonsterHealthBar:Tick(MyGeometry, InDeltaTime)
    -- -- logD("MonsterHealthBar:Tick")
    if not self.NeedTick then
        return
    end

    -- local DebugMsg1 = "MobDTotalPieceTime = " .. tostring(self.TotalPieceTime)
    -- local DebugMsg2 = "MobDeltaTime = " .. tostring(InDeltaTime)

    -- STExtraBlueprintFunctionLibrary.DebugAddOnScreenDebugMessage(10, 5.0, DebugMsg1)
    -- STExtraBlueprintFunctionLibrary.DebugAddOnScreenDebugMessage(11, 5.0, DebugMsg2)

    self.TotalPieceTime = self.TotalPieceTime + InDeltaTime
    self.PreDeductPercent = 1 - self.TotalPieceTime / self.DurationEveryPiece
    self.ProgressBar_LessBloodVFX:SetPercent(self.PreDeductPercent)

    self:OnUpdateAttribute(self.CurPercent)

    if self.TotalPieceTime >= self.DurationEveryPiece then
        self.ProgressBar_LessBloodVFX:SetVisibility(ESlateVisibility.Collapsed)
        self.NeedTick = false
        self.LastTimeRatioValue = self.CurPercent
    end
end

function MonsterHealthBar:UpdateColor()
    local LessAttributeProStyle = CreateStruct("/Script/SlateCore.ProgressBarStyle")

    if not self.HealthPreDeductFillImage then
        -- logD("MonsterHealthBar:UpdateColor - HealthPreDeductFillImage is missing")
        return
    end

    LessAttributeProStyle.FillImage = self.HealthPreDeductFillImage:Copy()
    LessAttributeProStyle.BackgroundImage.DrawAs = ESlateBrushDrawType.NoDrawType

    self.ProgressBar_LessBloodVFX.WidgetStyle = LessAttributeProStyle
end

function MonsterHealthBar:SetBloodNumVisibility(VisibilityState)
    self.TextBlock_CurrentHP:SetVisibility(VisibilityState)
    self.TextBlock_1:SetVisibility(VisibilityState)
    self.TextBlock_TotalHP:SetVisibility(VisibilityState)
end

function MonsterHealthBar:BP_CharacterNameChange(InName)
    self:SetName(InName)
end

function MonsterHealthBar:OnUpdateAttribute(CurrentRatioValue)
    -- logD("MonsterHealthBar:OnUpdateAttribute")
    KismetMathLibrary.Clamp(CurrentRatioValue, 0.0, 1.0)

    if CurrentRatioValue < self.LastTimeRatioValue then
        self.ProgressBar_LessBloodVFX:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
    else
        self.ProgressBar_LessBloodVFX:SetVisibility(ESlateVisibility.Collapsed)    
    end

    local LessenLeftOffset = self.SizeBox_3.WidthOverride * CurrentRatioValue
    local LessenRightOffset = self.SizeBox_3.WidthOverride * (1 - self.LastTimeRatioValue)

    -- logD(string.format("LeftOffset = %s, RightOffset = %s", LessenLeftOffset, LessenRightOffset))

    local Slot = WidgetLayoutLibrary.SlotAsCanvasSlot(self.ProgressBar_LessBloodVFX)
    Slot:SetOffsets({ Left = LessenLeftOffset, Right = LessenRightOffset, Bottom = 0, Top = 0 })
    self.NeedTick = true
end

function MonsterHealthBar:UGC_ReuseList2_AttrBar_OnAfterNewItem(Widget, Idx)
    -- logD("MonsterHealthBar:UGC_ReuseList2_AttrBar_OnAfterNewItem")
    Idx = Idx + 1

    local TempData = self.GameAttributeFillImageMap[Idx]:Copy()
    -- log_tree_dev("MonsterHealthBar:UGC_ReuseList2_AttrBar_OnAfterNewItem", TempData)

    local AttrData = {}
    AttrData.CurrentValue = TempData.CurrentValue:Copy()
    AttrData.TotalValue = TempData.TotalValue:Copy()
    AttrData.FillImage = {}
    AttrData.AttrPreDeductFillImage = TempData.AttrPreDeductFillImage:Copy()
    AttrData.Scale = TempData.Scale:Copy()
	AttrData.HorizontalAlignment = TempData.HorizontalAlignment
	AttrData.Padding_Top = TempData.Padding_Top
	AttrData.Size = { X = self.UGC_ReuseList2_AttrBar.ItemWidth, Y = self.UGC_ReuseList2_AttrBar.ItemHeight }
    AttrData.ShowText = TempData.ShowText
    -- FillImage value SlateBrush
    for k, v in pairs(TempData.FillImage) do
        AttrData.FillImage[k] = v:Copy()
    end

    Widget:OnUpdate({
        Idx = Idx,
        AttrData = AttrData,
        MobCharacter = self.OwnerCharacter,
    })
    UGCTimerUtility.CreateLuaTimer(-1, function()
		local LayoutData = {
			Scale = TempData.Scale:Copy(),
			HorizontalAlignment = TempData.HorizontalAlignment,
			Padding_Top = TempData.Padding_Top,
			Size = { X = self.UGC_ReuseList2_AttrBar.ItemWidth, Y = self.UGC_ReuseList2_AttrBar.ItemHeight },
		}
		self.UGC_ReuseList2_AttrBar:SetScaleAndAlignment(Idx, LayoutData)
	end, false, "Monster_Healthbar_timer")
end

function MonsterHealthBar:BP_CharacterHPChange(InHPCurrent, InHpMax)
    local Cur = math.ceil(tonumber(InHPCurrent) or 0)
    local Total = math.ceil(tonumber(InHpMax) or 0)
    -- logD(string.format("MonsterHealthBar:Event_MobCharacterHPChange, HPCurrent = %s", Cur))
    self:SetBloodText(Cur, Total)
    self:UpdateColor()

    -- 更新虚条
    self.LastTimeRatioValue = (self.LastTimeRatioValue - self.CurPercent) * self.PreDeductPercent + self.CurPercent
    self.NeedTick = true
    self.TotalPieceTime = 0
    self.CurPercent = InHPCurrent / InHpMax
end

function MonsterHealthBar:SetShowName(Show)
    self.IsShowName = Show
    if Show then
        self.TextBlock_PlayInfo:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
    else
        self.TextBlock_PlayInfo:SetVisibility(ESlateVisibility.Collapsed)
    end
end

function MonsterHealthBar:SetShowBlood(Show)
    self.IsShowBloodNum = Show
    if Show then
        self.BloodNumHorizontalBox:SetVisibility(ESlateVisibility.SelfHitTestInvisible)
    else
        self.BloodNumHorizontalBox:SetVisibility(ESlateVisibility.Collapsed)
    end
end

function MonsterHealthBar:SetBloodColor(CurrentBlood)
    self:SetFillImage(self:GetNearKey(CurrentBlood))
end

function MonsterHealthBar:SetFillImage(Fill)
    local Style = CreateStruct("/Script/SlateCore.ProgressBarStyle")
    -- logD(string.format("MonsterHealthBar:SetFillImage, Fill = %s", tostring(Fill)))
    Style.FillImage = self.BloodFillImage:Find(Fill)
    -- logD(string.format("MonsterHealthBar:SetFillImage, R = %s, G = %s, B = %s, A = %s", tostring(Style.FillImage.Tint.R), tostring(Style.FillImage.Tint.G), tostring(Style.FillImage.Tint.B), tostring(Style.FillImage.Tint.A)))
    Style.BackgroundImage = self.BackgroundImage
    self.ProgressBar_HP.WidgetStyle = Style
end

function MonsterHealthBar:SetBloodText(Cur, Total)
    self.TextBlock_CurrentHP:SetText(tostring(Cur))
    self.TextBlock_TotalHP:SetText(tostring(Total))
    -- logD(string.format("MonsterHealthBar:SetBloodText, Cur = %s, Total = %s", tostring(Cur), tostring(Total)))
    self:SetBloodColor(Cur / Total)
    self.ProgressBar_HP:SetPercent(Cur / Total)
end

function MonsterHealthBar:SetBossName(Name)
    self.TextBlock_PlayInfo:SetText(Name)
end

function MonsterHealthBar:SetName(Name)
    self.TextBlock_PlayInfo:SetText(Name)
end

function MonsterHealthBar:SetBuffs(Target)
    for _, Buff in pairs(self.BuffItems) do
        Buff:SetVisibility(ESlateVisibility.Collapsed)
    end
    self:GetAllBuffs(Target)
    local BuffsCount = #self.Buffs
    if BuffsCount > 6 then
        self.Last = 5
    else
        self.Last = BuffsCount - 1
    end
    for i = 0, self.Last do
        self.BuffItems[i]:SetVisibility(ESlateVisibility.HitTestInvisible)
        self.BuffItems[i]:SetBuff(self.Buffs[i])
    end
end

function MonsterHealthBar:SetBuffItems()
    self.BuffItems:Add(self['030_NPC_HealthBar_Buff_01'])
    self.BuffItems:Add(self['030_NPC_HealthBar_Buff_02'])
    self.BuffItems:Add(self['030_NPC_HealthBar_Buff_03'])
    self.BuffItems:Add(self['030_NPC_HealthBar_Buff_04'])
    self.BuffItems:Add(self['030_NPC_HealthBar_Buff_05'])
    self.BuffItems:Add(self['030_NPC_HealthBar_Buff_06'])
end

function MonsterHealthBar:GetAllBuffs(Target)
    self.Buffs:Clear()
    local Cls = UGCObjectUtility.LoadClass('/Script/ShadowTrackerExtra.PersistEffectBuff')
    local Datas = Target:GetPersistEffectDatabyClass(Cls)
    for _, Data in pairs(Datas) do
        if UGCObjectUtility.IsA(Data, Cls) then
            if Data.BuffInfo.UIInfo.bShowUI then
                self.Buffs:Add(Data)
            end
        end
    end
end

function MonsterHealthBar:GetNearKey(Param)
    -- 存储所有键的数组
    local Keys = {}
    -- 遍历表，收集键
    for key, _ in pairs(self.BloodFillImage) do
        table.insert(Keys, key)
    end
    local Diff = 1
    local ResKey = 1
    for _, Key in pairs(Keys) do
        local D = Key - Param
        if D >= 0 and D < Diff then
            ResKey = Key
            Diff = D
        end
    end
    return ResKey
end

return MonsterHealthBar
