---@class UIAnimationManager
---@description UI动画效果管理器，提供多种动画效果
local UIAnimationManager = {
    EffectTypes = {
        Pulse = "Pulse",
        Breathe = "Breathe",
        Shake = "Shake",
        Rotate = "Rotate",
        ColorFlash = "ColorFlash",
        Composite = "Composite",
        TextFadeIn = "TextFadeIn",
        HoverScale = "HoverScale",
        ClickFeedback = "ClickFeedback",
        Glow = "Glow",
        UnlockCelebration = "UnlockCelebration",
        ScaleBounce = "ScaleBounce",
        SlideFade = "SlideFade",
        PanelZoomIn = "PanelZoomIn",
        PanelZoomOut = "PanelZoomOut",
    },
    
    Presets = {
        Default = {
            effectType = "Pulse",
            params = { minScale = 1.0, maxScale = 1.15, speed = 0.008 },
            interval = 0.016,
        },
        Gentle = {
            effectType = "Pulse",
            params = { minScale = 1.0, maxScale = 1.08, speed = 0.004 },
            interval = 0.016,
        },
        Intense = {
            effectType = "Pulse",
            params = { minScale = 1.0, maxScale = 1.25, speed = 0.012 },
            interval = 0.016,
        },
        Breathe = {
            effectType = "Breathe",
            params = { minOpacity = 0.5, maxOpacity = 1.0, speed = 0.01 },
            interval = 0.016,
        },
        Shake = {
            effectType = "Shake",
            params = { amplitude = 3, frequency = 0.1 },
            interval = 0.016,
        },
        Rotate = {
            effectType = "Rotate",
            params = { angle = 5, speed = 0.5 },
            interval = 0.016,
        },
        Attention = {
            effectType = "Composite",
            params = {
                effects = {
                    { effectType = "Pulse", params = { minScale = 1.0, maxScale = 1.12, speed = 0.006 } },
                    { effectType = "Breathe", params = { minOpacity = 0.7, maxOpacity = 1.0, speed = 0.008 } },
                }
            },
            interval = 0.016,
        },
        TextFadeIn = {
            effectType = "TextFadeIn",
            params = { startOpacity = 0, endOpacity = 1, duration = 0.8, stages = 60 },
            interval = 0.016,
        },
        TextFadeInQuick = {
            effectType = "TextFadeIn",
            params = { startOpacity = 0, endOpacity = 1, duration = 0.3, stages = 30 },
            interval = 0.016,
        },
        ButtonHover = {
            effectType = "HoverScale",
            params = { targetScale = 1.08, duration = 0.2, easeType = "Out" },
            interval = 0.016,
        },
        ButtonHoverOut = {
            effectType = "HoverScale",
            params = { targetScale = 1.0, duration = 0.15, easeType = "Out" },
            interval = 0.016,
        },
        ButtonClick = {
            effectType = "ClickFeedback",
            params = { pressScale = 0.95, bounceScale = 1.03, duration = 0.2 },
            interval = 0.016,
        },
        SkillButtonHover = {
            effectType = "Composite",
            params = {
                effects = {
                    { effectType = "HoverScale", params = { targetScale = 1.1, duration = 0.25, easeType = "Out" } },
                    { effectType = "Glow", params = { minOpacity = 0.85, maxOpacity = 1.0, speed = 0.015 } },
                }
            },
            interval = 0.016,
        },
        SkillButtonHoverOut = {
            effectType = "Composite",
            params = {
                effects = {
                    { effectType = "HoverScale", params = { targetScale = 1.0, duration = 0.2, easeType = "Out" } },
                }
            },
            interval = 0.016,
        },
        SkillButtonTouch = {
            effectType = "Composite",
            params = {
                effects = {
                    { effectType = "Pulse", params = { minScale = 1.0, maxScale = 1.03, speed = 0.003 } },
                    { effectType = "Glow", params = { minOpacity = 0.9, maxOpacity = 1.0, speed = 0.005 } },
                }
            },
            interval = 0.03,
        },
        ButtonPress = {
            effectType = "ClickFeedback",
            params = { pressScale = 0.92, bounceScale = 1.05, duration = 0.25 },
            interval = 0.016,
        },
        ButtonGlow = {
            effectType = "Glow",
            params = { minOpacity = 0.7, maxOpacity = 1.0, speed = 0.02 },
            interval = 0.016,
        },
        SkillUnlock = {
            effectType = "UnlockCelebration",
            params = {
                scalePhases = {
                    { scale = 1.2, duration = 0.15 },
                    { scale = 0.95, duration = 0.1 },
                    { scale = 1.1, duration = 0.1 },
                    { scale = 1.0, duration = 0.15 },
                },
                glowIntensity = 0.8,
            },
            interval = 0.016,
        },
        ScaleBounce = {
            effectType = "ScaleBounce",
            params = { targetScale = 1.15, bounceScale = 1.0, duration = 0.3 },
            interval = 0.016,
        },
        AttentionButton = {
            effectType = "Composite",
            params = {
                effects = {
                    { effectType = "Pulse", params = { minScale = 1.0, maxScale = 1.08, speed = 0.005 } },
                    { effectType = "Glow", params = { minOpacity = 0.75, maxOpacity = 1.0, speed = 0.008 } },
                }
            },
            interval = 0.016,
        },
        TipsSlideIn = {
            effectType = "SlideFade",
            params = {
                startTranslation = { X = 0, Y = -30 },
                endTranslation = { X = 0, Y = 0 },
                startOpacity = 0,
                endOpacity = 1,
                duration = 0.18,
                easeType = "Out",
            },
            interval = 0.016,
        },
        TipsSlideOut = {
            effectType = "SlideFade",
            params = {
                startTranslation = { X = 0, Y = 0 },
                endTranslation = { X = 0, Y = -24 },
                startOpacity = 1,
                endOpacity = 0,
                duration = 0.18,
                easeType = "In",
            },
            interval = 0.016,
        },
        PanelOpen = {
            effectType = "PanelZoomIn",
            params = { startScale = 0.5, endScale = 1.0, duration = 0.3, startOpacity = 0, endOpacity = 1 },
            interval = 0.016,
        },
        PanelClose = {
            effectType = "PanelZoomOut",
            params = { startScale = 1.0, endScale = 0.5, duration = 0.2, startOpacity = 1, endOpacity = 0 },
            interval = 0.016,
        },
    },
}

local activeEffects = {}
local effectIdCounter = 0

local EffectStrategies = {}

EffectStrategies.Pulse = {
    InitState = function(params)
        local minScale = params.minScale or 1.0
        return {
            currentScale = minScale,
            scaleDirection = 1,
            minScale = minScale,
            maxScale = params.maxScale or 1.15,
            speed = params.speed or 0.008,
        }
    end,
    
    Update = function(targetWidget, state)
        state.currentScale = state.currentScale + (state.speed * state.scaleDirection)
        
        if state.currentScale >= state.maxScale then
            state.currentScale = state.maxScale
            state.scaleDirection = -1
        elseif state.currentScale <= state.minScale then
            state.currentScale = state.minScale
            state.scaleDirection = 1
        end
        
        targetWidget:SetRenderScale({ X = state.currentScale, Y = state.currentScale })
    end,
    
    Reset = function(targetWidget)
        targetWidget:SetRenderScale({ X = 1.0, Y = 1.0 })
    end,
}

EffectStrategies.Breathe = {
    InitState = function(params)
        local minOpacity = params.minOpacity or 0.5
        return {
            currentOpacity = minOpacity,
            opacityDirection = 1,
            minOpacity = minOpacity,
            maxOpacity = params.maxOpacity or 1.0,
            speed = params.speed or 0.01,
        }
    end,
    
    Update = function(targetWidget, state)
        state.currentOpacity = state.currentOpacity + (state.speed * state.opacityDirection)
        
        if state.currentOpacity >= state.maxOpacity then
            state.currentOpacity = state.maxOpacity
            state.opacityDirection = -1
        elseif state.currentOpacity <= state.minOpacity then
            state.currentOpacity = state.minOpacity
            state.opacityDirection = 1
        end
        
        targetWidget:SetRenderOpacity(state.currentOpacity)
    end,
    
    Reset = function(targetWidget)
        targetWidget:SetRenderOpacity(1.0)
    end,
}

EffectStrategies.Shake = {
    InitState = function(params)
        return {
            time = 0,
            amplitude = params.amplitude or 3,
            frequency = params.frequency or 0.1,
        }
    end,
    
    Update = function(targetWidget, state)
        state.time = state.time + state.frequency
        local offsetX = math.sin(state.time * 10) * state.amplitude
        local offsetY = math.cos(state.time * 15) * (state.amplitude * 0.5)
        
        targetWidget:SetRenderTranslation({ X = offsetX, Y = offsetY })
    end,
    
    Reset = function(targetWidget)
        targetWidget:SetRenderTranslation({ X = 0, Y = 0 })
    end,
}

EffectStrategies.Rotate = {
    InitState = function(params)
        return {
            currentAngle = 0,
            rotateDirection = 1,
            angle = params.angle or 5,
            speed = params.speed or 0.5,
        }
    end,
    
    Update = function(targetWidget, state)
        state.currentAngle = state.currentAngle + (state.speed * state.rotateDirection)
        
        if state.currentAngle >= state.angle then
            state.rotateDirection = -1
        elseif state.currentAngle <= -state.angle then
            state.rotateDirection = 1
        end
        
        targetWidget:SetRenderTransformAngle(state.currentAngle)
    end,
    
    Reset = function(targetWidget)
        targetWidget:SetRenderTransformAngle(0)
    end,
}

EffectStrategies.ColorFlash = {
    InitState = function(params)
        return {
            colorIndex = 1,
            colors = params.colors or {
                { R = 1, G = 1, B = 1, A = 1 },
                { R = 1, G = 0.8, B = 0.8, A = 1 },
            },
            flashTimer = 0,
            flashInterval = params.speed or 0.5,
        }
    end,
    
    Update = function(targetWidget, state, interval)
        state.flashTimer = state.flashTimer + interval
        
        if state.flashTimer >= state.flashInterval then
            state.flashTimer = 0
            state.colorIndex = (state.colorIndex % #state.colors) + 1
            
            local color = state.colors[state.colorIndex]
            targetWidget:SetColorAndOpacity(color)
        end
    end,
    
    Reset = function(targetWidget)
        targetWidget:SetColorAndOpacity({ R = 1, G = 1, B = 1, A = 1 })
    end,
}

EffectStrategies.Composite = {
    InitState = function(params)
        local subEffects = {}
        local effects = params.effects or {}
        
        for i, effectConfig in ipairs(effects) do
            local effectType = effectConfig.effectType
            local strategy = EffectStrategies[effectType]
            
            if strategy then
                table.insert(subEffects, {
                    effectType = effectType,
                    strategy = strategy,
                    state = strategy.InitState(effectConfig.params or {}),
                })
            end
        end
        
        return { subEffects = subEffects }
    end,
    
    Update = function(targetWidget, state, interval)
        for _, subEffect in ipairs(state.subEffects) do
            subEffect.strategy.Update(targetWidget, subEffect.state, interval)
        end
    end,
    
    Reset = function(targetWidget)
    end,
}

EffectStrategies.TextFadeIn = {
    InitState = function(params)
        local stages = params.stages or 60
        local duration = params.duration or 0.8
        local startOpacity = params.startOpacity or 0
        local endOpacity = params.endOpacity or 1
        
        return {
            currentStage = 0,
            stages = stages,
            duration = duration,
            delayPerStage = duration / stages,
            startOpacity = startOpacity,
            endOpacity = endOpacity,
            timers = {},
        }
    end,
    
    Update = function(targetWidget, state, interval)
        state.currentStage = state.currentStage + 1
        
        if state.currentStage <= state.stages then
            local progress = state.currentStage / state.stages
            local opacity = state.startOpacity + (state.endOpacity - state.startOpacity) * progress
            
            if state.currentStage == state.stages then
                opacity = state.endOpacity
            end
            
            targetWidget:SetRenderOpacity(opacity)
        end
    end,
    
    Reset = function(targetWidget)
        targetWidget:SetRenderOpacity(1.0)
    end,
}

EffectStrategies.HoverScale = {
    InitState = function(params)
        return {
            startScale = nil,
            targetScale = params.targetScale or 1.1,
            currentScale = nil,
            duration = params.duration or 0.15,
            elapsed = 0,
            easeType = params.easeType or "Out",
            completed = false,
        }
    end,
    
    Update = function(targetWidget, state, interval)
        if state.completed then return end
        
        if state.startScale == nil then
            state.startScale = 1.0
            state.currentScale = state.startScale
        end
        
        state.elapsed = state.elapsed + interval
        local progress = math.min(state.elapsed / state.duration, 1.0)
        
        local easedProgress
        if state.easeType == "Out" then
            easedProgress = 1 - (1 - progress) * (1 - progress)
        elseif state.easeType == "In" then
            easedProgress = progress * progress
        else
            easedProgress = progress
        end
        
        state.currentScale = state.startScale + (state.targetScale - state.startScale) * easedProgress
        targetWidget:SetRenderScale({ X = state.currentScale, Y = state.currentScale })
        
        if progress >= 1.0 then
            state.completed = true
            targetWidget:SetRenderScale({ X = state.targetScale, Y = state.targetScale })
        end
    end,
    
    Reset = function(targetWidget)
    end,
}

EffectStrategies.ClickFeedback = {
    InitState = function(params)
        return {
            pressScale = params.pressScale or 0.92,
            bounceScale = params.bounceScale or 1.08,
            duration = params.duration or 0.25,
            elapsed = 0,
            phase = 1,
            completed = false,
        }
    end,
    
    Update = function(targetWidget, state, interval)
        if state.completed then return end
        
        state.elapsed = state.elapsed + interval
        local totalDuration = state.duration
        local pressDuration = totalDuration * 0.3
        local bounceDuration = totalDuration * 0.4
        local settleDuration = totalDuration * 0.3
        
        local scale
        if state.elapsed < pressDuration then
            local progress = state.elapsed / pressDuration
            scale = 1.0 + (state.pressScale - 1.0) * progress
        elseif state.elapsed < pressDuration + bounceDuration then
            local progress = (state.elapsed - pressDuration) / bounceDuration
            scale = state.pressScale + (state.bounceScale - state.pressScale) * progress
        else
            local progress = (state.elapsed - pressDuration - bounceDuration) / settleDuration
            progress = math.min(progress, 1.0)
            scale = state.bounceScale + (1.0 - state.bounceScale) * progress
        end
        
        targetWidget:SetRenderScale({ X = scale, Y = scale })
        
        if state.elapsed >= totalDuration then
            state.completed = true
            targetWidget:SetRenderScale({ X = 1.0, Y = 1.0 })
        end
    end,
    
    Reset = function(targetWidget)
        targetWidget:SetRenderScale({ X = 1.0, Y = 1.0 })
    end,
}

EffectStrategies.Glow = {
    InitState = function(params)
        local minOpacity = params.minOpacity or 0.7
        return {
            currentOpacity = minOpacity,
            opacityDirection = 1,
            minOpacity = minOpacity,
            maxOpacity = params.maxOpacity or 1.0,
            speed = params.speed or 0.02,
        }
    end,
    
    Update = function(targetWidget, state, interval)
        state.currentOpacity = state.currentOpacity + (state.speed * state.opacityDirection)
        
        if state.currentOpacity >= state.maxOpacity then
            state.currentOpacity = state.maxOpacity
            state.opacityDirection = -1
        elseif state.currentOpacity <= state.minOpacity then
            state.currentOpacity = state.minOpacity
            state.opacityDirection = 1
        end
        
        targetWidget:SetRenderOpacity(state.currentOpacity)
    end,
    
    Reset = function(targetWidget)
    end,
}

EffectStrategies.UnlockCelebration = {
    InitState = function(params)
        local scalePhases = params.scalePhases or {
            { scale = 1.2, duration = 0.15 },
            { scale = 0.95, duration = 0.1 },
            { scale = 1.1, duration = 0.1 },
            { scale = 1.0, duration = 0.15 },
        }
        
        local totalDuration = 0
        for _, phase in ipairs(scalePhases) do
            totalDuration = totalDuration + phase.duration
        end
        
        return {
            scalePhases = scalePhases,
            currentPhaseIndex = 1,
            phaseElapsed = 0,
            totalElapsed = 0,
            totalDuration = totalDuration,
            startScale = 1.0,
            completed = false,
            glowIntensity = params.glowIntensity or 0.8,
            glowDirection = 1,
            currentGlow = 1.0,
        }
    end,
    
    Update = function(targetWidget, state, interval)
        if state.completed then return end
        
        state.totalElapsed = state.totalElapsed + interval
        state.phaseElapsed = state.phaseElapsed + interval
        
        local currentPhase = state.scalePhases[state.currentPhaseIndex]
        if not currentPhase then
            state.completed = true
            targetWidget:SetRenderScale({ X = 1.0, Y = 1.0 })
            targetWidget:SetRenderOpacity(1.0)
            return
        end
        
        local progress = math.min(state.phaseElapsed / currentPhase.duration, 1.0)
        local easedProgress = 1 - (1 - progress) * (1 - progress)
        
        local targetScale = currentPhase.scale
        local scale = state.startScale + (targetScale - state.startScale) * easedProgress
        targetWidget:SetRenderScale({ X = scale, Y = scale })
        
        state.currentGlow = state.currentGlow + (0.05 * state.glowDirection)
        if state.currentGlow >= 1.0 then
            state.currentGlow = 1.0
            state.glowDirection = -1
        elseif state.currentGlow <= state.glowIntensity then
            state.currentGlow = state.glowIntensity
            state.glowDirection = 1
        end
        targetWidget:SetRenderOpacity(state.currentGlow)
        
        if state.phaseElapsed >= currentPhase.duration then
            state.startScale = currentPhase.scale
            state.phaseElapsed = 0
            state.currentPhaseIndex = state.currentPhaseIndex + 1
        end
        
        if state.totalElapsed >= state.totalDuration then
            state.completed = true
            targetWidget:SetRenderScale({ X = 1.0, Y = 1.0 })
            targetWidget:SetRenderOpacity(1.0)
        end
    end,
    
    Reset = function(targetWidget)
        targetWidget:SetRenderScale({ X = 1.0, Y = 1.0 })
        targetWidget:SetRenderOpacity(1.0)
    end,
}

EffectStrategies.ScaleBounce = {
    InitState = function(params)
        return {
            targetScale = params.targetScale or 1.15,
            bounceScale = params.bounceScale or 1.0,
            duration = params.duration or 0.3,
            elapsed = 0,
            phase = 1,
            completed = false,
        }
    end,
    
    Update = function(targetWidget, state, interval)
        if state.completed then return end
        
        state.elapsed = state.elapsed + interval
        local expandDuration = state.duration * 0.4
        local bounceDuration = state.duration * 0.6
        
        local scale
        if state.elapsed < expandDuration then
            local progress = state.elapsed / expandDuration
            local easedProgress = 1 - (1 - progress) * (1 - progress)
            scale = 1.0 + (state.targetScale - 1.0) * easedProgress
        else
            local progress = (state.elapsed - expandDuration) / bounceDuration
            progress = math.min(progress, 1.0)
            local easedProgress = progress * progress
            scale = state.targetScale + (state.bounceScale - state.targetScale) * easedProgress
        end
        
        targetWidget:SetRenderScale({ X = scale, Y = scale })
        
        if state.elapsed >= state.duration then
            state.completed = true
            targetWidget:SetRenderScale({ X = state.bounceScale, Y = state.bounceScale })
        end
    end,
    
    Reset = function(targetWidget)
        targetWidget:SetRenderScale({ X = 1.0, Y = 1.0 })
    end,
}

EffectStrategies.SlideFade = {
    InitState = function(params)
        local startTranslation = params.startTranslation or { X = 0, Y = 0 }
        local endTranslation = params.endTranslation or { X = 0, Y = 0 }

        return {
            startTranslation = { X = startTranslation.X or 0, Y = startTranslation.Y or 0 },
            endTranslation = { X = endTranslation.X or 0, Y = endTranslation.Y or 0 },
            startOpacity = params.startOpacity or 0,
            endOpacity = params.endOpacity or 1,
            duration = params.duration or 0.2,
            elapsed = 0,
            completed = false,
            easeType = params.easeType or "Out",
        }
    end,

    Update = function(targetWidget, state, interval)
        if state.completed then
            return
        end

        state.elapsed = state.elapsed + interval
        local progress = math.min(state.elapsed / state.duration, 1.0)

        local easedProgress
        if state.easeType == "Out" then
            easedProgress = 1 - (1 - progress) * (1 - progress) * (1 - progress)
        elseif state.easeType == "In" then
            easedProgress = progress * progress * progress
        else
            easedProgress = progress
        end

        local translationX = state.startTranslation.X +
            (state.endTranslation.X - state.startTranslation.X) * easedProgress
        local translationY = state.startTranslation.Y +
            (state.endTranslation.Y - state.startTranslation.Y) * easedProgress
        local opacity = state.startOpacity + (state.endOpacity - state.startOpacity) * progress

        targetWidget:SetRenderTranslation({ X = translationX, Y = translationY })
        targetWidget:SetRenderOpacity(opacity)

        if progress >= 1.0 then
            state.completed = true
            targetWidget:SetRenderTranslation({
                X = state.endTranslation.X,
                Y = state.endTranslation.Y,
            })
            targetWidget:SetRenderOpacity(state.endOpacity)
        end
    end,

    Reset = function(targetWidget)
    end,
}

EffectStrategies.PanelZoomIn = {
    InitState = function(params)
        return {
            startScale = params.startScale or 0.5,
            endScale = params.endScale or 1.0,
            startOpacity = params.startOpacity or 0,
            endOpacity = params.endOpacity or 1,
            duration = params.duration or 0.3,
            elapsed = 0,
            completed = false,
        }
    end,
    
    Update = function(targetWidget, state, interval)
        if state.completed then return end
        
        state.elapsed = state.elapsed + interval
        local progress = math.min(state.elapsed / state.duration, 1.0)
        
        local easedProgress = 1 - (1 - progress) * (1 - progress) * (1 - progress)
        
        local scale = state.startScale + (state.endScale - state.startScale) * easedProgress
        local opacity = state.startOpacity + (state.endOpacity - state.startOpacity) * progress
        
        targetWidget:SetRenderScale({ X = scale, Y = scale })
        targetWidget:SetRenderOpacity(opacity)
        
        if progress >= 1.0 then
            state.completed = true
            targetWidget:SetRenderScale({ X = state.endScale, Y = state.endScale })
            targetWidget:SetRenderOpacity(state.endOpacity)
        end
    end,
    
    Reset = function(targetWidget)
        targetWidget:SetRenderScale({ X = 1.0, Y = 1.0 })
        targetWidget:SetRenderOpacity(1.0)
    end,
}

EffectStrategies.PanelZoomOut = {
    InitState = function(params)
        return {
            startScale = params.startScale or 1.0,
            endScale = params.endScale or 0.5,
            startOpacity = params.startOpacity or 1,
            endOpacity = params.endOpacity or 0,
            duration = params.duration or 0.2,
            elapsed = 0,
            completed = false,
        }
    end,
    
    Update = function(targetWidget, state, interval)
        if state.completed then return end
        
        state.elapsed = state.elapsed + interval
        local progress = math.min(state.elapsed / state.duration, 1.0)
        
        local easedProgress = progress * progress
        
        local scale = state.startScale + (state.endScale - state.startScale) * easedProgress
        local opacity = state.startOpacity + (state.endOpacity - state.startOpacity) * progress
        
        targetWidget:SetRenderScale({ X = scale, Y = scale })
        targetWidget:SetRenderOpacity(opacity)
        
        if progress >= 1.0 then
            state.completed = true
            targetWidget:SetRenderScale({ X = state.endScale, Y = state.endScale })
            targetWidget:SetRenderOpacity(state.endOpacity)
        end
    end,
    
    Reset = function(targetWidget)
    end,
}

local AnimationInstance = {}
AnimationInstance.__index = AnimationInstance

function AnimationInstance:New(ownerWidget, targetWidget, config)
    local instance = setmetatable({}, AnimationInstance)
    
    instance.id = effectIdCounter
    effectIdCounter = effectIdCounter + 1
    
    instance.ownerWidget = ownerWidget
    instance.targetWidget = targetWidget
    instance.config = config or {}
    instance.timer = nil
    instance.isPaused = false
    instance.isRunning = false
    instance.elapsedTime = 0
    instance.loopCount = 0
    
    instance.strategy = nil
    instance.state = nil
    
    instance:InitState()
    
    return instance
end

function AnimationInstance:InitState()
    local effectType = self.config.effectType or "Pulse"
    self.strategy = EffectStrategies[effectType]
    
    if not self.strategy then
        ugcprint("UIAnimationManager:InitState - Unknown effect type: " .. effectType)
        self.strategy = EffectStrategies.Pulse
    end
    
    self.state = self.strategy.InitState(self.config.params or {})
end

function AnimationInstance:Play()
    if self.isRunning then
        return self
    end
    
    self.isRunning = true
    self.isPaused = false
    
    local interval = self.config.interval or 0.016
    local delay = self.config.delay or 0
    
    if delay > 0 then
        UGCGameSystem.SetTimer(self.ownerWidget, function()
            self:StartTimer(interval)
        end, delay, false)
    else
        self:StartTimer(interval)
    end
    
    return self
end

function AnimationInstance:StartTimer(interval)
    self.cachedInterval = interval
    self.timer = UGCGameSystem.SetTimer(self.ownerWidget, function()
        self:Update()
    end, interval, true)
end

function AnimationInstance:Pause()
    self.isPaused = true
    return self
end

function AnimationInstance:Resume()
    self.isPaused = false
    return self
end

function AnimationInstance:Stop()
    if self.timer then
        UGCGameSystem.ClearTimer(self.ownerWidget, self.timer)
        self.timer = nil
    end
    
    self.isRunning = false
    self.isPaused = false
    
    self:ResetTarget()
    
    if self.config.onComplete then
        self.config.onComplete(self)
    end
    
    return self
end

function AnimationInstance:ResetTarget()
    if not self.targetWidget or not self.strategy then return end
    self.strategy.Reset(self.targetWidget)
end

function AnimationInstance:Update()
    if self.isPaused or not self.targetWidget then
        return
    end
    
    local interval = self.cachedInterval or self.config.interval or 0.016
    self.strategy.Update(self.targetWidget, self.state, interval)
    
    self.elapsedTime = self.elapsedTime + interval
    
    if self.state and self.state.completed then
        self:Stop()
        return
    end
    
    local duration = self.config.duration or 0
    if duration > 0 and self.elapsedTime >= duration then
        local maxLoops = self.config.loopCount or -1
        if maxLoops < 0 or self.loopCount < maxLoops - 1 then
            self.loopCount = self.loopCount + 1
            self.elapsedTime = 0
        else
            self:Stop()
        end
    end
end

function AnimationInstance:SetEffect(effectType, params)
    self.config.effectType = effectType
    if params then
        self.config.params = params
    end
    self:InitState()
    return self
end

function AnimationInstance:SetDuration(duration)
    self.config.duration = duration
    return self
end

function AnimationInstance:SetDelay(delay)
    self.config.delay = delay
    return self
end

function AnimationInstance:SetLoopCount(count)
    self.config.loopCount = count
    return self
end

function AnimationInstance:SetOnComplete(callback)
    self.config.onComplete = callback
    return self
end

function AnimationInstance:SetInterval(interval)
    self.config.interval = interval
    return self
end

function UIAnimationManager:Create(ownerWidget, targetWidget, config)
    if not ownerWidget or not targetWidget then
        ugcprint("UIAnimationManager:Create - ownerWidget or targetWidget is nil")
        return nil
    end
    
    local instance = AnimationInstance:New(ownerWidget, targetWidget, config)
    
    local widgetKey = tostring(ownerWidget)
    activeEffects[widgetKey] = activeEffects[widgetKey] or {}
    table.insert(activeEffects[widgetKey], instance)
    
    if config and config.autoPlay ~= false then
        instance:Play()
    end
    
    return instance
end

function UIAnimationManager:Apply(ownerWidget, targetWidget, presetOrConfig)
    if not ownerWidget or not targetWidget then
        ugcprint("UIAnimationManager:Apply - ownerWidget or targetWidget is nil")
        return nil
    end
    
    local config
    if type(presetOrConfig) == "string" then
        config = self.Presets[presetOrConfig] or self.Presets.Default
    else
        config = presetOrConfig or self.Presets.Default
    end
    
    return self:Create(ownerWidget, targetWidget, config)
end

function UIAnimationManager:ApplyToAll(ownerWidget, targetWidgets, presetOrConfig)
    if not ownerWidget or not targetWidgets then
        ugcprint("UIAnimationManager:ApplyToAll - ownerWidget or targetWidgets is nil")
        return {}
    end
    
    local instances = {}
    for _, targetWidget in ipairs(targetWidgets) do
        local instance = self:Apply(ownerWidget, targetWidget, presetOrConfig)
        if instance then
            table.insert(instances, instance)
        end
    end
    
    return instances
end

function UIAnimationManager:ApplyToMultiple(ownerWidget, targetWidgets, presetOrConfig)
    return self:ApplyToAll(ownerWidget, targetWidgets, presetOrConfig)
end

function UIAnimationManager:Stop(ownerWidget, targetWidget)
    local widgetKey = tostring(ownerWidget)
    local effects = activeEffects[widgetKey]
    
    if not effects then return end
    
    for i = #effects, 1, -1 do
        local instance = effects[i]
        if not targetWidget or instance.targetWidget == targetWidget then
            instance:Stop()
            table.remove(effects, i)
        end
    end
end

function UIAnimationManager:StopAll(ownerWidget)
    local widgetKey = tostring(ownerWidget)
    local effects = activeEffects[widgetKey]
    
    if not effects then return end
    
    for _, instance in ipairs(effects) do
        instance:Stop()
    end
    
    activeEffects[widgetKey] = {}
end

function UIAnimationManager:Pause(ownerWidget, targetWidget)
    local widgetKey = tostring(ownerWidget)
    local effects = activeEffects[widgetKey]
    
    if not effects then return end
    
    for _, instance in ipairs(effects) do
        if not targetWidget or instance.targetWidget == targetWidget then
            instance:Pause()
        end
    end
end

function UIAnimationManager:Resume(ownerWidget, targetWidget)
    local widgetKey = tostring(ownerWidget)
    local effects = activeEffects[widgetKey]
    
    if not effects then return end
    
    for _, instance in ipairs(effects) do
        if not targetWidget or instance.targetWidget == targetWidget then
            instance:Resume()
        end
    end
end

function UIAnimationManager:GetActiveEffects(ownerWidget)
    local widgetKey = tostring(ownerWidget)
    return activeEffects[widgetKey] or {}
end

function UIAnimationManager:IsEffectActive(ownerWidget, targetWidget)
    local effects = self:GetActiveEffects(ownerWidget)
    
    for _, instance in ipairs(effects) do
        if instance.targetWidget == targetWidget and instance.isRunning then
            return true
        end
    end
    
    return false
end

function UIAnimationManager:RegisterPreset(name, config)
    if not name or not config then
        ugcprint("UIAnimationManager:RegisterPreset - name or config is nil")
        return false
    end
    
    self.Presets[name] = config
    return true
end

function UIAnimationManager:RegisterEffectType(name, strategy)
    if not name or not strategy then
        ugcprint("UIAnimationManager:RegisterEffectType - name or strategy is nil")
        return false
    end
    
    if not strategy.InitState or not strategy.Update or not strategy.Reset then
        ugcprint("UIAnimationManager:RegisterEffectType - strategy must have InitState, Update, and Reset methods")
        return false
    end
    
    EffectStrategies[name] = strategy
    self.EffectTypes[name] = name
    return true
end

return UIAnimationManager
