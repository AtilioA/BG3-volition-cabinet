---@class Helper: MetaClass
Helper = _Class:Create("Helper")
Helper.IsServer = Ext.IsServer()
Helper.IsClient = Ext.IsClient()

VCHelpers = {
    IsServer = Ext.IsServer(),
    IsClient = Ext.IsClient(),
}

-- Helpers with top-level globals, stdlib extensions, or boot-time console/event registrations stay eager.
RequireFiles("Shared/Helpers/", {
    "Printer",
    "Table",
    "Log",
    "Commander",
})

local LAZY_HELPER_PATHS = {
    Appearance = "Shared/Helpers/Appearance.lua",
    Book = "Shared/Helpers/Book.lua",
    Camp = "Shared/Helpers/Camp.lua",
    Character = "Shared/Helpers/Character.lua",
    Color = "Shared/Helpers/Color.lua",
    Config = "Shared/Helpers/Config.lua",
    Dialog = "Shared/Helpers/Dialog.lua",
    Dice = "Shared/Helpers/Dice.lua",
    EventBurst = "Shared/Helpers/EventBurst.lua",
    Feedback = "Shared/Helpers/Feedback.lua",
    File = "Shared/Helpers/File.lua",
    Food = "Shared/Helpers/Food.lua",
    Format = "Shared/Helpers/Format.lua",
    Grid = "Shared/Helpers/Grid.lua",
    Hit = "Shared/Helpers/Hit.lua",
    Inventory = "Shared/Helpers/Inventory.lua",
    Loca = "Shared/Helpers/Loca.lua",
    Lootable = "Shared/Helpers/Lootable.lua",
    MessageBox = "Shared/Helpers/MessageBox.lua",
    ModVars = "Shared/Helpers/ModVars.lua",
    Net = "Shared/Helpers/Net.lua",
    Object = "Shared/Helpers/Object.lua",
    Party = "Shared/Helpers/Party.lua",
    Passive = "Shared/Helpers/Passive.lua",
    Rarity = "Shared/Helpers/Rarity.lua",
    Resource = "Shared/Helpers/Resource.lua",
    SpellBook = "Shared/Helpers/SpellBook.lua",
    SpellCast = "Shared/Helpers/SpellCast.lua",
    SpellStats = "Shared/Helpers/SpellStats.lua",
    Status = "Shared/Helpers/Status.lua",
    String = "Shared/Helpers/String.lua",
    Summon = "Shared/Helpers/Summon.lua",
    Teleporting = "Shared/Helpers/Teleporting.lua",
    Template = "Shared/Helpers/Template.lua",
    Timer = "Shared/Helpers/Timer.lua",
    TreasureTable = "Shared/Helpers/TreasureTable.lua",
    Types = "Shared/Helpers/Types.lua",
    UserVars = "Shared/Helpers/UserVars.lua",
    Ware = "Shared/Helpers/Ware.lua",
}

local VC_MOD_UUID = ModuleUUID
local VC_ENV = _ENV
local loadingHelpers = {}

-- Always load deferred helper files in VolitionCabinet's own mod context and _ENV so cross-mod or console first-access works.
local function loadHelperFile(path)
    if VC_MOD_UUID then return Ext.Utils.Include(VC_MOD_UUID, path, VC_ENV) end
    return Ext.Require(path)
end

setmetatable(VCHelpers, {
    __index = function(tbl, key)
        local path = LAZY_HELPER_PATHS[key]
        if not path or loadingHelpers[key] then return nil end

        loadingHelpers[key] = true
        loadHelperFile(path)
        loadingHelpers[key] = nil

        LAZY_HELPER_PATHS[key] = nil
        return rawget(tbl, key)
    end,
})
