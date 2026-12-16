-- 世界提示：只处理现有控件的显示，不监听触摸、不切换根可见性，不改变 Actor/触发器。
local Plate = {}
local FONT = "/Engine/EngineFonts/Roboto.Roboto"
local signs = {
    Feed   = {"喂食区", "选择一只宠物，恢复饱食度", "FFDA85"},
    Clean  = {"清理区", "选择一只宠物，恢复清洁度", "8EF1D1"},
    Entertainment_MM  = {"旋转木马", "选择一只宠物，恢复心情", "FFD0E0"},
    Entertainment_MTL = {"摩天轮", "选择一只宠物，恢复心情", "A0E6FF"},
    Entertainment_TLJ = {"跳楼机", "选择一只宠物，恢复心情", "DEC5FF"},
    CombatBox = {"惊喜礼盒", "基础金币为伤害值的 10%", "FFCB87"}
}

local function tag(text, size, color)
    return string.format('<font src="%s" size="%d" color="%s" use_shadow="1" shadow_color="102D32F5" shadow_offset="1;1">%s</>',
        FONT, size, color, text)
end

-- 从已注册的教程控件复用 220 × 76 的深青底，不用长条底拉伸拼接。
-- 某些旧运行时不支持动态添加 UImage，失败时只保留原生富文本和阴影。
local function backing(owner, source, x, y, w, h, anchorX)
    if owner._WorldSignBack then return end
    local image
    local ok = pcall(function()
        local canvas = source:GetParent()
        if not canvas or not canvas.AddChildToCanvas then return end
        local name = "Asset/UI/TutorialGuide/T_GuideSkip.T_GuideSkip"
        local texture = UGCObjectUtility.LoadObject(UGCGameSystem.GetUGCResourcesFullPath(name))
        local cls = UGCObjectUtility.LoadClass("/Script/UMG.Image")
        if not texture or not cls then return end
        local tree = UGCObjectUtility.GetObjectOuter(source)
        if not tree then return end
        image = UGCObjectUtility.NewObject(tree, cls, "WorldSignBack")
        if not image then return end
        image:SetVisibility(ESlateVisibility.HitTestInvisible)
        image:SetBrushFromTexture(texture, false)
        image:SetRenderOpacity(0.94)
        local slot = canvas:AddChildToCanvas(image)
        slot:SetAnchors({Minimum={X=anchorX,Y=0}, Maximum={X=anchorX,Y=0}})
        slot:SetAlignment({X=0,Y=0})
        slot:SetPosition({X=x,Y=y})
        slot:SetSize({X=w,Y=h})
        slot:SetZOrder(-1)
        owner._WorldSignBack = image
    end)
    if not ok and image then pcall(function() image:RemoveFromParent() end) end
end

-- 普通区域走 SizeAutoContent；传送门和礼盒是固定画布，按相对中心锚定位。
local function row(label, x, y, w, h, anchorX)
    local slot = label.Slot
    slot:SetAutoSize(false)
    slot:SetAnchors({Minimum={X=anchorX,Y=0},Maximum={X=anchorX,Y=0}})
    slot:SetAlignment({X=0,Y=0})
    slot:SetPosition({X=x,Y=y})
    slot:SetSize({X=w,Y=h})
    slot:SetZOrder(1)
    label.Justification = 1
end

function Plate.Area(owner, key, title, hint)
    local data = signs[key]
    if not data or not title or not hint then return end
    local ax = key == "CombatBox" and 0.5 or 0
    local x = -272 * ax
    title:SetText(tag(data[1], 21, data[3]))
    hint:SetText(tag(data[2], 14, "F5FCF8"))
    row(title, x+10, 11, 252, 39, ax)
    row(hint, x+8, 51, 256, 32, ax)
    backing(owner, title, x, 0, 272, 90, ax)
end

function Plate.Portal(owner, label, text, color)
    if not label then return end
    label:SetText(tag(text, 17, color))
    row(label, -90, 22, 180, 38, 0.5)
    backing(owner, label, -95, 7, 190, 62, 0.5)
end

-- 限制数值只在显示层变化；进度与百分比仍由原始属性绑定供给。
function Plate.Progress(owner)
    local bar, text = owner.ProgressBar_42, owner.TextBlock_42
    if not bar or not text then return end
    bar:SetFillColorAndOpacity({R=0.03,G=0.52,B=0.38,A=1})
    text:SetShadowOffset({X=1,Y=1})
    text:SetShadowColorAndOpacity({R=0.01,G=0.05,B=0.06,A=1})
    local font = text.Font
    font.Size = 13
    text:SetFont(font)
    text.Slot:SetSize({X=120,Y=30})
    text.Slot:SetPosition({X=-60,Y=8})
    text.Slot:SetZOrder(1)
end

return Plate
