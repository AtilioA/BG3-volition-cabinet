---@class HelperLog: Helper
VCHelpers.Log = _Class:Create("HelperLog", Helper)

function VCHelpers.Log:LogGameStates()
    ---@param e EsvLuaGameStateChangedEvent|EclLuaGameStateChangedEvent
    Ext.Events.GameStateChanged:Subscribe(function(e)
        VCDebug(1, "%s --> %s", e.FromState, e.ToState)
    end)

    local ExtenderEvents = {
        "ModuleLoadStarted",
        "SessionLoading",
        "SessionLoaded",
        "StatsLoaded",
        --"StatsStructureLoaded",
    }

    for _, event in pairs(ExtenderEvents) do
        Ext.Events[event]:Subscribe(function(e)
            VCDebug(1, "%s fired.", event)
        end)
    end
end

-- bg3-lint: allow BG3-MOVABLE -- Shared code registers the server-only listener.
Ext.RegisterConsoleCommand("ROL", function(_, osiFunction)
    if Ext.IsServer() and Osi[osiFunction] then
        -- bg3-lint: allow BG3-OSIRIS-BEFORE -- Handler only logs the call.
        Ext.Osiris.RegisterListener(osiFunction, Osi[osiFunction].Arities[1], "before", function(...)
            if VCPrinter:IsEnabled(0) then VCDebug(0, "%s: %s", osiFunction, Ext.DumpExport({ ... })) end
        end)
    end
end)

Ext.RegisterConsoleCommand("REL", function(_, extenderEvent)
    Ext.Events[extenderEvent]:Subscribe(function(e)
        VCDump({ extenderEvent, { e } })
    end)
end)
