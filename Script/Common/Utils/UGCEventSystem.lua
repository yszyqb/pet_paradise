local UGCEventSystem = {
    Events = {}
}

local ipairs = ipairs
local table_insert = table.insert
local table_remove = table.remove
local type = type
local xpcall = xpcall
local tostring = tostring

local function ErrorHandler(err)
    ugcprint("Event System Error: " .. tostring(err) .. "\n" .. debug.traceback())
end

function UGCEventSystem:AddListener(EventType, Func, Object)
    if EventType == nil or Func == nil then
        return
    end
    if type(EventType) ~= "string" then
        --[[ output log disabled ]]
        return
    end
    local EventFuncs = self.Events[EventType]
    if EventFuncs then
        for _, FuncData in ipairs(EventFuncs) do
            if FuncData.Func == Func and FuncData.Object == Object then
                return true
            end
        end
    else
        EventFuncs = {}
        self.Events[EventType] = EventFuncs
    end
    local FuncData = {}
    FuncData.Func = Func
    FuncData.Object = Object
    table_insert(EventFuncs, FuncData)
    --[[ output log disabled ]]
    return true
end

function UGCEventSystem:RemoveListener(EventType, Func, Object)
    if EventType == nil or Func == nil then
        --[[ output log disabled ]]
        return
    end
    local EventFuncs = self.Events[EventType]
    if EventFuncs ~= nil then
        for i = #EventFuncs, 1, -1 do
            local FuncData = EventFuncs[i]
            if FuncData.Func == Func and FuncData.Object == Object then
                table_remove(EventFuncs, i)
                --[[ output log disabled ]]
                
                if #EventFuncs == 0 then
                    self.Events[EventType] = nil
                end
                return true
            end
        end
    end
end

function UGCEventSystem:RemoveAll()
    self.Events = {}
    --[[ output log disabled ]]
end

function UGCEventSystem:SendEvent(EventType, ...)
    if EventType == nil then
        return
    end
    if type(EventType) ~= "string" then
        --[[ output log disabled ]]
        return
    end
    local EventFuncs = self.Events[EventType]
    if EventFuncs ~= nil then
        local EventFuncsCopy = {}
        for i, FuncData in ipairs(EventFuncs) do
            EventFuncsCopy[i] = FuncData
        end
        
        for _, FuncData in ipairs(EventFuncsCopy) do
            if FuncData.Func then
                if FuncData.Object ~= nil then
                    xpcall(FuncData.Func, ErrorHandler, FuncData.Object, ...)
                else
                    xpcall(FuncData.Func, ErrorHandler, ...)
                end
            end
        end
    else
        --[[ output log disabled ]]
    end
end
return UGCEventSystem
