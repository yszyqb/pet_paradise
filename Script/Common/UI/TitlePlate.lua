-- 带字称号使用独立的动画清单，和排行榜资格的 Dynamic 字段无关。
local Config = require("Script.Common.Utils.TitleConfig")
local Plate = {}
local animated = {PaiHangBan=true, RankCharm1=true, RankCP1=true, Rebirth_20=true,
    Dex_15=true, Affix_Red4=true, Star_Max1=true, VIP_648=true}
local cache = {}

-- 动图来自牌面的实际逐帧资源；与 TitleConfig.Dynamic 的实时榜资格不同。
function Plate.IsAnimated(key)
    return animated[key] == true
end

function Plate.Bind(image,key)
    if not image or not Config.Has(key) then return nil end
    local state = {image=image,key=key,time=0,frame=-1,animated=animated[key]}
    Plate.Update(state,0)
    return state
end

function Plate.Update(state,dt)
    if not state or (not state.animated and state.frame==0) then return end
    state.time = (state.time + (dt or 0)) % 1.6
    local frame = state.animated and math.floor(state.time*10)%16 or 0
    if frame==state.frame then return end
    local name = string.format("TP_%s_%02d",Config.Get(state.key).PlateKey or state.key,frame)
    local texture = cache[name]
    if not texture or (UE and UE.IsValid and not UE.IsValid(texture)) then
        local path = "Asset/PhotoUI/TitlePlates/"..name.."."..name
        texture = UGCObjectUtility.LoadObject(UGCGameSystem.GetUGCResourcesFullPath(path))
        cache[name] = texture
    end
    if texture then
        state.image:SetBrushFromTexture(texture,false)
        state.image:SetVisibility(ESlateVisibility.HitTestInvisible)
    elseif state.frame<0 then
        state.image:SetVisibility(ESlateVisibility.Collapsed)
    end
    state.frame=frame
end

return Plate
