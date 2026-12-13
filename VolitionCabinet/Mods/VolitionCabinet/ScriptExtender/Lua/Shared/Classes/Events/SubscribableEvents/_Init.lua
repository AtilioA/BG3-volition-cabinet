local BASE_PATH = "Shared/Classes/Events/SubscribableEvents/"

-- Keep event base classes eager for external subclasses; load concrete event modules on first access.
RequireFiles(BASE_PATH, {
    "Extender/_ExtenderEvent",
    "Custom/CustomEvent",
    "Osiris/_OsirisEvent",
})

local VC_MOD_UUID = ModuleUUID
local VC_ENV = _ENV
local loadedPaths = {}
local loadingPaths = {}

-- Always load deferred event files in VolitionCabinet's own mod context and _ENV so cross-mod or console first-access works.
local function loadEventFile(path)
    if VC_MOD_UUID then return Ext.Utils.Include(VC_MOD_UUID, path, VC_ENV) end
    return Ext.Require(path)
end

local function requireEventPath(path)
    if loadedPaths[path] or loadingPaths[path] then return end
    loadingPaths[path] = true
    loadEventFile(path)
    loadingPaths[path] = nil
    loadedPaths[path] = true
end

local LAZY_PARAM_PATHS = {}

local function attachLazyEvents(targetTable, subDir, keyToFile)
    local keyToPath = {}
    for key, file in pairs(keyToFile) do
        local path = BASE_PATH .. subDir .. "/" .. file .. ".lua"
        keyToPath[key] = path
        LAZY_PARAM_PATHS[key] = path
    end

    setmetatable(targetTable, {
        __index = function(tbl, key)
            local path = keyToPath[key]
            if not path then return nil end
            requireEventPath(path)
            keyToPath[key] = nil
            return rawget(tbl, key)
        end,
    })
end

attachLazyEvents(Events.Extender, "Extender", {
    DealDamage = "DealDamage",
    DealtDamage = "DealtDamage",
    Tick = "Tick",
    NetMessage = "NetMessage",
    GameStateChanged = "GameStateChanged",
    DoConsoleCommand = "DoConsoleCommand",
})

attachLazyEvents(Events.Custom, "Custom", {
    GameStarted = "GameStarted",
    VarsLoaded = "VarsLoaded",
})

attachLazyEvents(Events.Osiris, "Osiris", {
    CastedSpell = "CastedSpell",
    Combined = "Combined",
    Equipped = "Equipped",
    ItemMoved = "ItemMoved",
    ObjectTimerFinished = "ObjectTimerFinished",
    RequestCanCombine = "RequestCanCombine",
    Saw = "Saw",
    PreviewingSpell = "StartedPreviewingSpell",
    StatusApplied = "StatusApplied",
    StatusRemoved = "StatusRemoved",
    TemplateAddedTo = "TemplateAddedTo",
    Unequipped = "Unequipped",
    UseFinished = "UseFinished",
    UsedItem = "UsedItem",
    UsingSpell = "UsingSpell",
})

local vcParamsParent = getmetatable(VCParams)
setmetatable(VCParams, {
    __index = function(tbl, key)
        local path = LAZY_PARAM_PATHS[key]
        if path then
            requireEventPath(path)
            LAZY_PARAM_PATHS[key] = nil
            return rawget(tbl, key)
        end
        return vcParamsParent and vcParamsParent[key]
    end,
})
