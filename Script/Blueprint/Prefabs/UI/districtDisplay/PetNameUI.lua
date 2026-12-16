---@class PetNameUI_C:ObjectPositionWidget
---@field PetName UUTRichTextBlock
--Edit Below--
local UGCEventSystem = require("Script.Common.Utils.UGCEventSystem")
local PetHeadDisplay = require("Script.Common.Utils.PetHeadDisplay")
local PetNameUI = { bInitDoOnce = false, TargetPet = nil }
local LimitedLog = require("Script.Common.Utils.LimitedLog") -- 持续回调日志限次工具

--- 宠物名称 3DUI 最大显示距离（厘米），与区域 3DUI 方案一致
local UI_MAX_SHOW_DISTANCE = 3000

--- 写入 ObjectPositionWidget 显示距离参数（不做手动 SetVisibility 距离裁剪）
--- @param self PetNameUI_C
local function ApplyShowDistanceParams(self)
    -- ugcprint("【PetNameUI+ApplyShowDistanceParams】=== 开始[设置显示距离] ===")
    local ok, err = pcall(function()
        if self.ParamInfo then
            self.ParamInfo.MaxShowDistance = UI_MAX_SHOW_DISTANCE
            self.ParamInfo.BBeOcclusionHide = false
            self.ParamInfo.BOutScreenHide = false
            -- ugcprint("【PetNameUI+ApplyShowDistanceParams】分支: MaxShowDistance="
            --     .. tostring(self.ParamInfo.MaxShowDistance)
            --     .. ", BBeOcclusionHide=false, BOutScreenHide=false")
        else
            -- ugcprint("【PetNameUI+ApplyShowDistanceParams】分支: ParamInfo 为空")
        end
        self.DistanceThreshold = UI_MAX_SHOW_DISTANCE
    end)
    if not ok then
        -- ugcprint("【PetNameUI+ApplyShowDistanceParams】错误: " .. tostring(err))
        -- ugcprint("【PetNameUI+ApplyShowDistanceParams】=== [设置显示距离]完毕：失败 ===")
        return false
    end
    -- ugcprint("【PetNameUI+ApplyShowDistanceParams】=== [设置显示距离]完毕：成功 ===")
    return true
end

--- 从仓库数据刷新宠物名称（业务数据，不改蓝图默认布局）
--- @param self PetNameUI_C
local function RefreshPetNameText(self)
    -- ugcprint("【PetNameUI+RefreshPetNameText】=== 开始[刷新宠物名称] ===")
    local targetPet = self.TargetPet
    if not targetPet then
        local okGet, got = pcall(function()
            return self:GetTargetActor()
        end)
        if okGet then
            targetPet = got
            self.TargetPet = got
        end
    end
    -- ugcprint("【PetNameUI+RefreshPetNameText】数据: targetActor=" .. tostring(targetPet)
    --     .. ", DistanceToPlayer=" .. tostring(self.DistanceToPlayer))

    if not targetPet then
        -- ugcprint("【PetNameUI+RefreshPetNameText】分支: targetPet 为空")
        -- ugcprint("【PetNameUI+RefreshPetNameText】=== [刷新宠物名称]完毕：失败 ===")
        return
    end

    -- 优先使用服务端复制的宠物权威名称；RPC 缓存仅用于复制尚未抵达时的短暂兜底。
    local nameText = targetPet.Name or targetPet._CachedPetName -- 当前可用的宠物显示名称
    if (not nameText or nameText == "") then
        local pc = UGCGameSystem.GetLocalPlayerController()
        if pc and pc.WarehouseData then
            for _, data in ipairs(pc.WarehouseData) do
                if data.PetActor == targetPet then
                    nameText = data.Name or ""
                    break
                end
            end
        end
    end

    local resolvedName = nameText or "" -- 本次最终用于显示的宠物名称
    local richText = PetHeadDisplay.BuildPetNameRichText(targetPet, resolvedName)
    if self.PetName and self._LastRealtimeRichText ~= richText then
        self.PetName:SetText(richText)
        self._LastRealtimeRichText = richText
        -- ugcprint("【PetNameUI+RefreshPetNameText】分支: 名称变化，已设置名称=" .. tostring(resolvedName))
    elseif self.PetName then
        -- ugcprint("【PetNameUI+RefreshPetNameText】分支: 名称未变化，不重复设置文本")
    else
        -- ugcprint("【PetNameUI+RefreshPetNameText】分支: PetName 控件为空，跳过")
    end
    -- ugcprint("【PetNameUI+RefreshPetNameText】=== [刷新宠物名称]完毕：成功 ===")
end

function PetNameUI:Construct()
    self._LastRealtimeRichText = nil
    -- ugcprint("【PetNameUI+Construct】=== 开始[宠物名称3DUI Construct] ===")
    ApplyShowDistanceParams(self)
    pcall(function()
        self:SetRenderTransformPivot({ X = 0.5, Y = 0.5 })
        self:SetRenderScale({ X = 1, Y = 1 }) -- 按实际字号绘制，避免对汉字做二次半缩放
        if self.PetName then
            self.PetName.Justification = 1 -- Center
        end
    end)
    -- ugcprint("【PetNameUI+Construct】=== [宠物名称3DUI Construct]完毕 ===")
end

function PetNameUI:Event_InitParamEnd()
    -- ugcprint("【PetNameUI+Event_InitParamEnd】=== 开始[初始化宠物名称3DUI] ===")
    local ok, err = pcall(function()
        ApplyShowDistanceParams(self)
        self.TargetPet = self:GetTargetActor()
        RefreshPetNameText(self)
        UGCEventSystem:AddListener("PetNameUpdated", self.OnPetNameUpdated, self)
        -- ugcprint("【PetNameUI+Event_InitParamEnd】分支: 已监听 PetNameUpdated")
    end)
    if not ok then
        -- ugcprint("【PetNameUI+Event_InitParamEnd】错误: " .. tostring(err))
    end
    -- ugcprint("【PetNameUI+Event_InitParamEnd】=== [初始化宠物名称3DUI]完毕 ===")
end

function PetNameUI:OnPetNameUpdated(actor, newName)
    -- ugcprint("【PetNameUI+OnPetNameUpdated】=== 开始[事件刷新宠物名称] ===")
    -- ugcprint("【PetNameUI+OnPetNameUpdated】数据: actor=" .. tostring(actor)
    --     .. ", newName=" .. tostring(newName)
    --     .. ", TargetPet=" .. tostring(self.TargetPet))
    local ok, err = pcall(function()
        if self.TargetPet and actor == self.TargetPet and self.PetName then
            local richText = PetHeadDisplay.BuildPetNameRichText(self.TargetPet, newName or "")
            self.PetName:SetText(richText)
            self._LastRealtimeRichText = richText
            -- ugcprint("【PetNameUI+OnPetNameUpdated】分支: 命中目标宠物，已刷新名称")
        else
            -- ugcprint("【PetNameUI+OnPetNameUpdated】分支: 非目标宠物，跳过")
        end
    end)
    if not ok then
        -- ugcprint("【PetNameUI+OnPetNameUpdated】错误: " .. tostring(err))
    end
    -- ugcprint("【PetNameUI+OnPetNameUpdated】=== [事件刷新宠物名称]完毕 ===")
end

function PetNameUI:Tick(MyGeometry, InDeltaTime)
    local logState = tostring(self.TargetPet) .. ":" .. tostring(self.TargetPet and (self.TargetPet.Name or self.TargetPet._CachedPetName)) -- 当前目标宠物及名称状态
    local ugcprint = LimitedLog.CreateStatePrinter(self, "Tick", logState) -- 状态不变最多输出三条，状态变化后重新放行
    -- 每帧实时读取名称数据；距离显隐仍完全由 ParamInfo.MaxShowDistance 控制
    -- ugcprint("【PetNameUI+Tick】=== 开始实时刷新宠物名称 ===")
    -- ugcprint("【PetNameUI+Tick】数据: self=" .. tostring(self)
    --     .. ", TargetPet=" .. tostring(self.TargetPet)
    --     .. ", TargetHasAuthority=" .. tostring(self.TargetPet and self.TargetPet:HasAuthority()))
    local ok, err = pcall(function()
        if not self.TargetPet then
            self.TargetPet = self:GetTargetActor()
            -- ugcprint("【PetNameUI+Tick】分支: 已实时获取目标宠物=" .. tostring(self.TargetPet))
        end
        local targetPet = self.TargetPet -- 当前绑定宠物
        if not targetPet then
            -- ugcprint("【PetNameUI+Tick】分支: 目标宠物为空，当前帧跳过名称刷新")
        else
            local nameText = targetPet.Name or targetPet._CachedPetName -- 优先读取服务端复制的实时名称
            if not nameText or nameText == "" then
                local pc = UGCGameSystem.GetLocalPlayerController() -- 本地玩家控制器
                if pc and pc.WarehouseData then
                    for _, data in ipairs(pc.WarehouseData) do
                        if data.PetActor == targetPet then
                            nameText = data.Name or ""
                            break
                        end
                    end
                    -- ugcprint("【PetNameUI+Tick】分支: 缓存名称为空，已查询仓库名称=" .. tostring(nameText))
                else
                    -- ugcprint("【PetNameUI+Tick】分支: 缓存名称为空且本地仓库数据不可用")
                end
            else
                -- ugcprint("【PetNameUI+Tick】分支: 使用实时缓存名称=" .. tostring(nameText))
            end
            nameText = nameText or ""
            local richText = PetHeadDisplay.BuildPetNameRichText(targetPet, nameText)
            if self._LastRealtimeRichText ~= richText and self.PetName then
                self.PetName:SetText(richText)
                self._LastRealtimeRichText = richText
                -- ugcprint("【PetNameUI+Tick】分支: 实时名称已更新=" .. tostring(nameText))
            else
                -- ugcprint("【PetNameUI+Tick】分支: 名称未变化或 PetName 控件为空")
            end
        end
    end)
    if not ok then
        -- ugcprint("【PetNameUI+Tick】错误: " .. tostring(err))
        -- ugcprint("【PetNameUI+Tick】=== 实时刷新宠物名称完毕：失败 ===")
    else
        -- ugcprint("【PetNameUI+Tick】=== 实时刷新宠物名称完毕：成功 ===")
    end
end

function PetNameUI:Destruct()
    -- ugcprint("【PetNameUI+Destruct】=== 开始[清理宠物名称UI] ===")
    pcall(function()
        UGCEventSystem:RemoveListener("PetNameUpdated", self.OnPetNameUpdated, self)
        self.TargetPet = nil
    end)
    -- ugcprint("【PetNameUI+Destruct】=== [清理宠物名称UI]完毕 ===")
end

return PetNameUI
